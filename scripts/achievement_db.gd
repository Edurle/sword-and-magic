class_name AchievementDB
extends RefCounted
## 成就表(data/achievements.json)的读取、校验和查询。只放数据, 不依赖场景节点。
## 成就是"一辈子做到了什么": 条件和任务的目标是同一套词汇(见 QuestGoal; 怎么读在 QuestDB.parse_goal), 看的是人物身上 QuestLog 的终身计数。
## 达成了一个成就给成就点; 所有成就的分加起来到了哪一档(stages)就是哪个称号——达没达成、分数多少在 QuestLog。
## DNF 的成就记在冒险团(账号)上, 这里一个存档一个角色, 先按角色记。
##
## 配置文件的结构:
##   {"stages": [{"points": 0, "name": "Rookie"}, {"points": 30, "name": "Adventurer"}, ...],
##    "achievements": [ {一个成就}, ... ]}
##     stages        称号的档, 按点数升序: points 是到了这么多分就是这一档(第一个要是 0), name 是称号(英文原文, 翻译键)。至少一档
##     achievements  成就, 每个:
##       {"id": "slayer_1", "category": "Battle", "name": "Slayer I", "desc": "Defeat 100 monsters.",
##        "points": 10, "goal": {"type": "kill", "count": 100},
##        "rewards": {"exp": 200, "gold": 100}}
##     id / name / desc / points / goal   必写
##     category   可选: 哪一类(英文原文, 翻译键), 界面上按它分组、按第一次出现的顺序排
##     points     达成了给几个成就点, >= 1 的整数
##     goal       条件, 写法见 QuestGoal 的文件头(成就可以用 kill / clear / level / break / loot / quest 六种)
##     rewards    可选, 写法同任务的(QuestDB.parse_rewards): 达成的时候发
##
## 表里现有的成就是测试数据, 不是正式内容。
## 配置写错的地方在读取时 push_warning(quiet = true 时不打), 并记在 errors 里(测试会检查它为空)。

const PATH := "res://data/achievements.json"

## 称号的一档: 到了 points 这么多成就点就是这一档, 叫 name(英文原文, 翻译键)
class Stage extends RefCounted:
	var points := 0
	var name := ""

static var _list: Array[AchievementDef] = []   ## 按配置里的顺序
static var _stages: Array[Stage] = []          ## 按点数升序
## 读取时发现的配置错误
static var errors: PackedStringArray = []
static var _loaded := false
## 读的时候不 push_warning(问题照样记进 errors): 测试里喂坏配置, 不让日志里出现预期之中的警告
static var quiet := false

## 第一次用到的时候读配置; 读过了就什么都不做
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		_fail("读不到配置文件 %s" % PATH)
	else:
		var data = JSON.parse_string(f.get_as_text())
		if not (data is Dictionary):
			_fail("%s 不是一个 JSON 对象" % PATH)
		else:
			_parse(data)
	if not quiet:
		for e in errors:
			push_warning("AchievementDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_list.clear()
	_stages.clear()
	errors = PackedStringArray()
	_loaded = false

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	for k in data:
		if k != "stages" and k != "achievements":
			_fail("配置文件里有不认识的字段 '%s'(可以用的是 ['stages', 'achievements'])" % str(k))
	_list.clear()
	_stages.clear()
	var raw_stages = data.get("stages", [])
	if not (raw_stages is Array):
		_fail("配置文件的 stages 不是一个数组(称号的档, 按点数升序): '%s'" % str(raw_stages))
		raw_stages = []
	var previous := -1
	for i in raw_stages.size():
		var v = raw_stages[i]
		if not (v is Dictionary):
			_fail("stages[%d] 不是一个对象: %s" % [i, str(v)])
			continue
		for k in (v as Dictionary):
			if k != "points" and k != "name":
				_fail("stages[%d] 里有不认识的字段 '%s'(可以用的是 ['points', 'name'])" % [i, str(k)])
		var points = (v as Dictionary).get("points", null)
		if not ItemDB.whole_number(points, 0):
			_fail("stages[%d] 的 points 要是 >= 0 的整数(到了这么多成就点就是这一档): '%s', 这一档不要了" % [i, str(points)])
			continue
		if int(points) <= previous:
			_fail("stages[%d] 的 points(%d)要比前一档大(按点数升序), 这一档不要了" % [i, int(points)])
			continue
		var s := Stage.new()
		s.points = int(points)
		s.name = QuestDB._text(v, "name", "stages[%d]" % i, "%d" % s.points)
		previous = s.points
		_stages.append(s)
	if _stages.is_empty() or _stages[0].points != 0:
		if not _stages.is_empty():
			_fail("stages 的第一档的 points 要是 0(谁的分都是从 0 起算的): 先补一档 0 点的")
		var first := Stage.new()
		first.name = "Unranked"
		_stages.insert(0, first)
	var ids := {}
	var list = data.get("achievements", [])
	if not (list is Array):
		_fail("配置文件的 achievements 不是一个数组: '%s'" % str(list))
		list = []
	for v in list:
		if not (v is Dictionary):
			_fail("achievements 里的一项不是一个对象: %s" % str(v))
			continue
		var a := _parse_achievement(v, ids)
		if a != null:
			_list.append(a)

## 一个成就。没有 id / id 重复 / 条件不合格返回 null(这个成就不要了); 别的字段写坏了换成能用的值
static func _parse_achievement(raw: Dictionary, ids: Dictionary) -> AchievementDef:
	var id := str(raw.get("id", ""))
	if id == "":
		_fail("achievements 里的一项要有 id: %s" % str(raw))
		return null
	if ids.has(id):
		_fail("成就 '%s': id 重复了, 这个成就不要了" % id)
		return null
	ids[id] = true
	var where := "成就 '%s'" % id
	for k in raw:
		if not ["id", "category", "name", "desc", "points", "goal", "rewards"].has(k):
			_fail("%s 里有不认识的字段 '%s'(可以用的是 ['id', 'category', 'name', 'desc', 'points', 'goal', 'rewards'])" % [where, str(k)])
	var a := AchievementDef.new()
	a.id = id
	a.display_name = QuestDB._text(raw, "name", where, id)
	var category = raw.get("category", "")
	if category is String:
		a.category = category
	else:
		_fail("%s 的 category 要是一段文字(哪一类, 英文原文): '%s', 当没写" % [where, str(category)])
	var desc = raw.get("desc", "")
	if desc is String:
		a.desc = desc
	else:
		_fail("%s 的 desc 要是一段文字(说明, 英文原文): '%s', 当没写" % [where, str(desc)])
	var points = raw.get("points", 0)
	if ItemDB.whole_number(points, 1):
		a.points = int(points)
	else:
		_fail("%s 的 points 要是 >= 1 的整数(达成了给几个成就点): '%s', 先按 1 算" % [where, str(points)])
		a.points = 1
	# 条件和奖励的写法是任务表的, 由它那边查: 查出来的错记在它那边, 挪到这里来(成就表的错归成就表)
	var first := QuestDB.errors.size()
	a.goal = QuestDB.parse_goal(raw.get("goal", null), "%s 的 goal" % where, QuestGoal.ACHIEVEMENT_TYPES)
	a.rewards = QuestDB.parse_rewards(raw.get("rewards", null), where)
	var adopted := QuestDB.errors.slice(first)
	QuestDB.errors = PackedStringArray(QuestDB.errors.slice(0, first))
	for msg in adopted:
		_fail(msg)
	if a.goal == null:
		_fail("%s: 没有合格的条件, 这个成就不要了" % where)
		return null
	return a

# ---------------------------------------------------------------- 查询
## 只查已经读进来的数据, 不去读文件
static func _find(id: String) -> AchievementDef:
	for a in _list:
		if a.id == id:
			return a
	return null

## 全部成就, 按配置里的顺序
static func achievements() -> Array[AchievementDef]:
	ensure_loaded()
	return _list

static func has(id: String) -> bool:
	ensure_loaded()
	return _find(id) != null

## 按 id 找成就; 没有返回 null
static func achievement(id: String) -> AchievementDef:
	ensure_loaded()
	return _find(id)

## 称号的档, 按点数升序(第一档是 0 点)
static func stages() -> Array[Stage]:
	ensure_loaded()
	return _stages

## 有 points 这么多成就点的人是哪一档(stages 里的下标; 最高的那一档够了就一直不变)
static func stage_for(points: int) -> int:
	var best := 0
	for i in stages().size():
		if _stages[i].points <= points:
			best = i
	return best

## 成就分了哪几类(英文原文, 翻译键), 按第一次出现的顺序; 没写 category 的不在里面
static func categories() -> Array[String]:
	var out: Array[String] = []
	for a in achievements():
		if a.category != "" and not out.has(a.category):
			out.append(a.category)
	return out
