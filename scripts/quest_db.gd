class_name QuestDB
extends RefCounted
## 任务表(data/quests.json)的读取、校验和查询, 以及任务的全游戏规则里放进配置的那几个数。只放数据, 不依赖场景节点。
## 人物身上的任务日志(接 / 交 / 进度)在 QuestLog(quest_log.gd); 成就在 AchievementDB。
##
## 配置文件的结构:
##   {"max_active": 30, "max_side_active": 20, "past_after": 2, "daily_reset_hour": 6, "track_max": 3,
##    "quests": [ {一个任务}, ... ]}
##     max_active        可选: 同时最多接着几个任务(和 DNF 一样 30), >= 1 的整数
##     max_side_active   可选: 同时接着的非主线任务最多几个(和 DNF 一样 20), >= 1 的整数
##     past_after        可选: 人物的等级比主线任务的等级高出这么多(>=)就算"过了等级": 可以直接完成、
##                       "完成过去的任务"会把它完成掉(见 QuestLog.catch_up)。不写 2
##     daily_reset_hour  可选: 每日任务每天本地时间几点重置, 0 ~ 23 的整数, 不写 6(和 DNF 一样)
##     track_max         可选: 追踪栏最多追踪几个任务, >= 1 的整数, 不写 3
##     quests            任务, 每个:
##       {"id": "slime_hunt", "name": "Slime Hunt", "desc": "…", "kind": "main",
##        "giver": "merchant", "turn_in": "guard", "level": 1, "requires": ["first_errand"],
##        "objectives": [{"type": "kill", "monster": "slime", "count": 3}],
##        "auto": false,
##        "advance": "blade_saint",
##        "rewards": {"exp": 60, "gold": 30, "qp": 1, "items": [{"id": "potion_hp_small", "count": 2}]}}
##     id / name   必写; name 是英文原文, 翻译键(别的话写在 data/i18n/quests.csv)
##     desc        可选: 说明(英文原文, 翻译键)
##     kind        可选: main(主线)/ side(支线)/ daily(每日)/ repeat(重复), 不写 side
##     giver       必写: 给任务的 NPC(towns.json 里那个 NPC 摆设的 npc); 写错了这个任务接不了, 不要了
##     turn_in     可选: 交任务的 NPC; 不写 = giver
##     level       可选: 接任务要求的等级, >= 1 的整数, 不写 1
##     requires    可选: 要先完成的任务的 id 的列表(可以指后面的任务; 不认识的丢掉并报错, 互相等着的成了一圈报错)
##     objectives  必写, 至少一条合格的目标(写法见 QuestGoal 的文件头):
##                   kill(monster / rank)/ collect(item, keep)/ clear(dungeon)/ talk(npc)/ level(level)/ break(breakable)
##     auto        可选: true = 目标够了当场完成并发奖(不写 = 回 turn_in 那个 NPC 那儿交)
##     advance     可选: 交了这个任务转成哪一档职业(职业表 classes.json 的 id): 转职 / 觉醒只走任务(和 DNF 一样), 交成了 Player.advance_to。
##                 写错了当没有。这种任务不能是主线(先按支线算); 它的 level 不能比那一档职业要的等级低(先按那个等级算);
##                 只有现在的职业转得到它的人才接得了(见 QuestLog.can_accept)
##     rewards     可选: exp / gold / qp(>= 0 的整数; qp = 特性点数, 花在个性技能上, 见 TraitDB)、items([{id, count}]); 都不写 = 没有奖励
##                 (成就的 rewards 也是这一套, 没有 advance)
##
## 想加一个任务: 往 quests 里加一份(先给 towns.json 里那个 NPC 写上 npc)。表里现有的任务是测试数据, 不是正式内容。
## 校验时的依赖: 这里 -> TownDB / WorldDB / MonsterDB / ItemDB / BreakableDB / CharacterDB(见下面两段), 再加 JobDB(advance 要是职业表里的 id)。
##
## world.json 的 unlock 里可以写 "quests": [任务 id](完成这些任务才开, 见 WorldDB / Game.unlock_state)。那些 id 在不在, 由这里查
## (不认识的从条件里拿掉、由世界地图报错——留着的话那块区域 / 地牢永远开不了)。任务的目标里要查地牢, 所以读的时候两个方向只有一个:
## 世界地图每读完一份配置就把自己每一条解锁条件交过来(WorldDB._link_unlocks -> _prune -> 这边的 drop_unknown_quests), 这边读完了再对着整个世界地图查一遍(pull_world)。
## 那边交过来的时候这边还没读完(任务列表是空的)就先不查, 等这边读完了一起查; 这边读的时候那边还没读, 就等那边读完再交过来
## 配置写错的地方在读取时 push_warning(quiet = true 时不打), 并记在 errors 里(测试会检查它为空)。

const PATH := "res://data/quests.json"
## 顶上那几个数不写的时候的值
const DEFAULT_MAX_ACTIVE := 30
const DEFAULT_MAX_SIDE_ACTIVE := 20
const DEFAULT_PAST_AFTER := 2
const DEFAULT_DAILY_RESET_HOUR := 6
const DEFAULT_TRACK_MAX := 3

static var _quests: Array[QuestDef] = []   ## 按配置里的顺序
## 读取时发现的配置错误
static var errors: PackedStringArray = []
static var _loaded := false
## 任务读进来了(_parse 走到了末尾; 世界地图交过来一条解锁条件时要不要查看它, 见文件头)
static var _parsed := false
## 读的时候不 push_warning(问题照样记进 errors): 测试里喂坏配置, 不让日志里出现预期之中的警告
static var quiet := false
## 同时最多接着几个任务 / 其中非主线的最多几个
static var max_active := DEFAULT_MAX_ACTIVE
static var max_side_active := DEFAULT_MAX_SIDE_ACTIVE
## 人物的等级比主线任务的等级高出这么多就算过了等级(见 QuestLog.is_past / catch_up)
static var past_after := DEFAULT_PAST_AFTER
## 每日任务每天本地时间几点重置
static var daily_reset_hour := DEFAULT_DAILY_RESET_HOUR
## 追踪栏最多追踪几个任务
static var track_max := DEFAULT_TRACK_MAX

## 第一次用到的时候读配置; 读过了就什么都不做
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	JobDB.ensure_loaded()   # 任务的 advance 要对着职业表查
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		_fail("读不到配置文件 %s" % PATH)
	else:
		var data = JSON.parse_string(f.get_as_text())
		if not (data is Dictionary):
			_fail("%s 不是一个 JSON 对象" % PATH)
		else:
			_parse(data)
	pull_world()
	if not quiet:
		for e in errors:
			push_warning("QuestDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_quests.clear()
	errors = PackedStringArray()
	_loaded = false
	_parsed = false
	max_active = DEFAULT_MAX_ACTIVE
	max_side_active = DEFAULT_MAX_SIDE_ACTIVE
	past_after = DEFAULT_PAST_AFTER
	daily_reset_hour = DEFAULT_DAILY_RESET_HOUR
	track_max = DEFAULT_TRACK_MAX

# ---------------------------------------------------------------- 校验用的小工具
## 字典里有没有不认识的键(拼错字段名时不会被悄悄忽略)
static func _check_keys(raw: Dictionary, allowed: Array, where: String) -> void:
	for k in raw:
		if not allowed.has(k):
			_fail("%s里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(allowed)])

## raw[key] 是不是一个数组; 不是就记一条错误并返回空数组
static func _array(raw: Dictionary, key: String, where: String) -> Array:
	var v = raw.get(key, [])
	if not (v is Array):
		_fail("%s 的 %s 不是一个数组: '%s'" % [where, key, str(v)])
		return []
	return v

## raw[key] 的文字; 写的不是文字 / 是空的就记一条错误并返回 fallback
static func _text(raw: Dictionary, key: String, where: String, fallback: String) -> String:
	var v = raw.get(key, fallback)
	if not (v is String):
		_fail("%s 的 %s 要是一段文字(英文原文, 翻译键): '%s', 先叫它 '%s'" % [where, key, str(v), fallback])
		return fallback
	if v == "":
		_fail("%s 的 %s 不能是空的, 先叫它 '%s'" % [where, key, fallback])
		return fallback
	return v

## 顶上的一个整数: 不写 = fallback; 写了要是 low ~ high 的整数, 不是记一条错误、按 fallback 算
static func _rule(data: Dictionary, key: String, fallback: int, low: int, high := 1000000) -> int:
	if not data.has(key):
		return fallback
	var v = data[key]
	if ItemDB.whole_number(v, low) and int(v) <= high:
		return int(v)
	_fail("配置文件的 %s 要是 %d ~ %d 的整数: '%s', 先按 %d 算" % [key, low, high, str(v), fallback])
	return fallback

## 每一种目标各自的字段(count 另算); 目标里写了不属于自己这一种的字段也报错
const GOAL_FIELDS := {
	QuestGoal.Type.KILL: ["monster", "rank"],
	QuestGoal.Type.COLLECT: ["item", "keep"],
	QuestGoal.Type.CLEAR: ["dungeon"],
	QuestGoal.Type.TALK: ["npc"],
	QuestGoal.Type.LEVEL: ["level"],
	QuestGoal.Type.BREAK: ["breakable"],
	QuestGoal.Type.LOOT: ["item"],
	QuestGoal.Type.QUEST: ["kind"],
}

## types 里每种目标在配置里叫什么(报错的时候列出来)
static func _type_names(types: Array) -> Array:
	var out: Array = []
	for t: int in types:
		out.append(QuestGoal.TYPE_NAMES[t])
	return out

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	_check_keys(data, ["max_active", "max_side_active", "past_after", "daily_reset_hour", "track_max", "quests"], "配置文件")
	_quests.clear()
	max_active = _rule(data, "max_active", DEFAULT_MAX_ACTIVE, 1)
	max_side_active = _rule(data, "max_side_active", DEFAULT_MAX_SIDE_ACTIVE, 1)
	past_after = _rule(data, "past_after", DEFAULT_PAST_AFTER, 1)
	daily_reset_hour = _rule(data, "daily_reset_hour", DEFAULT_DAILY_RESET_HOUR, 0, 23)
	track_max = _rule(data, "track_max", DEFAULT_TRACK_MAX, 1)
	var ids := {}
	for v in _array(data, "quests", "配置文件"):
		if not (v is Dictionary):
			_fail("quests 里的一项不是一个对象: %s" % str(v))
			continue
		var q := _parse_quest(v, ids)
		if q != null:
			_quests.append(q)
	# 全部任务读完之后再查 requires: 它可以指排在后面的任务
	for q in _quests:
		var kept: Array[String] = []
		for id in q.requires:
			if _find(id) != null:
				kept.append(id)
			else:
				_fail("任务 '%s' 的 requires 里有不认识的任务 '%s', 这一条不收" % [q.id, id])
		q.requires = kept
	_check_require_cycles()
	_parsed = true

## 一个任务。没有 id / id 重复 / 给任务的 NPC 不认识 / 一条合格的目标都没有返回 null(这个任务不要了);
## 别的字段写坏了换成能用的值
static func _parse_quest(raw: Dictionary, ids: Dictionary) -> QuestDef:
	var id := str(raw.get("id", ""))
	if id == "":
		_fail("quests 里的一项要有 id: %s" % str(raw))
		return null
	if ids.has(id):
		_fail("任务 '%s': id 重复了, 这个任务不要了" % id)
		return null
	ids[id] = true
	var where := "任务 '%s'" % id
	_check_keys(raw, ["id", "name", "desc", "kind", "giver", "turn_in", "level", "requires", "objectives", "auto", "advance", "rewards"], where + " ")
	var q := QuestDef.new()
	q.id = id
	q.display_name = _text(raw, "name", where, id)
	var desc = raw.get("desc", "")
	if desc is String:
		q.desc = desc
	else:
		_fail("%s 的 desc 要是一段文字(说明, 英文原文): '%s', 当没写" % [where, str(desc)])
	var kind_name = raw.get("kind", "side")
	if kind_name is String and QuestDef.kind_of(kind_name) >= 0:
		q.kind = QuestDef.kind_of(kind_name) as QuestDef.Kind
	else:
		_fail("%s 的 kind 只能是 %s 里的一个: '%s', 先按支线算" % [where, str(QuestDef.KIND_NAMES), str(kind_name)])
	# 给任务的 NPC: 接任务都在它那儿, 写错了这个任务永远接不了, 不要了
	var giver = raw.get("giver", "")
	if giver is String and TownDB.has_npc(giver):
		q.giver = giver
	else:
		_fail("%s 的 giver 要是一个 NPC 的 id(towns.json 里 NPC 摆设的 npc): '%s', 这个任务不要了" % [where, str(giver)])
		return null
	var turn_in = raw.get("turn_in", q.giver)
	if turn_in is String and TownDB.has_npc(turn_in):
		q.turn_in = turn_in
	else:
		_fail("%s 的 turn_in 要是一个 NPC 的 id: '%s', 先按给任务的 NPC 算" % [where, str(turn_in)])
		q.turn_in = q.giver
	var level = raw.get("level", 1)
	if ItemDB.whole_number(level, 1) and int(level) <= CharacterDB.max_level():
		q.level = int(level)
	else:
		_fail("%s 的 level 要是 1 ~ %d 的整数(接任务要求的等级): '%s', 先按 1 算" % [where, CharacterDB.max_level(), str(level)])
	# 交了它转成哪一档职业: 转职 / 觉醒的任务不能是主线("完成过去的任务"会替人转职), 等级不能比那一档职业要的低
	var advance = raw.get("advance", "")
	if advance is String and advance != "":
		if JobDB.has(advance):
			q.advance = advance
		else:
			_fail("%s 的 advance 要是职业表里的 id(交了这个任务转成哪一档): '%s', 当没有" % [where, advance])
	elif raw.has("advance"):
		_fail("%s 的 advance 要是一段文字(职业的 id): '%s', 当没有" % [where, str(advance)])
	if q.advance != "":
		if q.kind == QuestDef.Kind.MAIN:
			_fail("%s 是转职 / 觉醒的任务(advance), 不能是主线(完成过去的任务会替人转职): 先按支线算" % where)
			q.kind = QuestDef.Kind.SIDE
		var wanted: int = JobDB.def(q.advance).level
		if q.level < wanted:
			_fail("%s 转成 '%s'(要 Lv.%d), 可任务的 level 是 %d: 先按 Lv.%d 算" % [where, q.advance, wanted, q.level, wanted])
			q.level = wanted
	var list = raw.get("requires", [])
	if not (list is Array):
		_fail("%s 的 requires 要是一个数组(要先完成的任务的 id): '%s', 当没写" % [where, str(list)])
	else:
		for e in list:
			if e is String and e != "":
				if not q.requires.has(e):
					q.requires.append(e)
			else:
				_fail("%s 的 requires 里的一项要是任务的 id: '%s'" % [where, str(e)])
	var goals := _array(raw, "objectives", where)
	for i in goals.size():
		var g := parse_goal(goals[i], "%s 的目标[%d]" % [where, i], QuestGoal.QUEST_TYPES)
		if g != null:
			q.goals.append(g)
	if q.goals.is_empty():
		_fail("%s: 一条合格的目标都没有, 这个任务不要了" % where)
		return null
	var auto = raw.get("auto", false)
	if auto is bool:
		q.auto = auto
	else:
		_fail("%s 的 auto 要是 true / false(目标够了自动完成): '%s', 先按回 NPC 那儿交算" % [where, str(auto)])
	q.rewards = parse_rewards(raw.get("rewards", null), where)
	return q

## 一个目标(任务的 objectives 里的一项, 或者成就的 goal): 写法见 QuestGoal 的文件头; types 是这里可以用哪几种
## (任务 QuestGoal.QUEST_TYPES, 成就 QuestGoal.ACHIEVEMENT_TYPES)。
## 不是对象 / type 不认识 / 不该在这里用 / 必写的字段写坏了返回 null(这个目标不要了); 别的写坏了换成能用的值
static func parse_goal(v, where: String, types: Array) -> QuestGoal:
	if not (v is Dictionary):
		_fail("%s 不是一个对象: %s" % [where, str(v)])
		return null
	var type_name = v.get("type", "")
	var type := QuestGoal.TYPE_NAMES.find(type_name)   # 不是文字的时候 find 本来就找不到
	if type < 0:
		_fail("%s 的 type 要是 %s 里的一个: '%s'" % [where, str(QuestGoal.TYPE_NAMES), str(type_name)])
		return null
	if not types.has(type):
		_fail("%s: 这里的目标不能是 %s(可以用的是 %s)" % [where, type_name, str(_type_names(types))])
		return null
	var g := QuestGoal.new(type as QuestGoal.Type)
	# talk / level 没有数量可写
	var allowed: Array = ["type"]
	if not (type == QuestGoal.Type.TALK or type == QuestGoal.Type.LEVEL):
		allowed.append("count")
		if v.has("count"):
			var c = v["count"]
			if ItemDB.whole_number(c, 1):
				g.count = int(c)
			else:
				_fail("%s 的 count 要是 >= 1 的整数(要多少): '%s', 先按 1 算" % [where, str(c)])
	allowed.append_array(GOAL_FIELDS[type])
	_check_keys(v, allowed, where + " ")
	match type:
		QuestGoal.Type.KILL:
			var monster = v.get("monster", "")
			var rank = v.get("rank", "")
			var by_monster: bool = monster is String and monster != ""
			var by_rank: bool = rank is String and rank != ""
			if by_monster and by_rank:
				_fail("%s: monster 和 rank 只能写一个(某一种怪 / 某一种身份), 这个目标不要了" % where)
				return null
			if by_monster:
				if MonsterDB.has(monster):
					g.id = monster
				else:
					_fail("%s 的 monster 要是怪物表里的 id: '%s', 这个目标不要了" % [where, monster])
					return null
			elif by_rank:
				var r := QuestGoal.RANKS.find(rank)
				if r < 0:
					_fail("%s 的 rank 只能是 %s 里的一个: '%s', 这个目标不要了" % [where, str(QuestGoal.RANKS), rank])
					return null
				g.rank = r
			elif v.has("monster") or v.has("rank"):
				_fail("%s 的 monster / rank 要是一段文字: '%s' / '%s', 先按任意怪算" % [where, str(v.get("monster")), str(v.get("rank"))])
		QuestGoal.Type.COLLECT:
			var item = v.get("item", "")
			if not (item is String and ItemDB.has(item)):
				_fail("%s 的 item 要是道具表里的 id(收集什么): '%s', 这个目标不要了" % [where, str(item)])
				return null
			g.id = item
			var keep = v.get("keep", false)
			if keep is bool:
				g.keep = keep
			else:
				_fail("%s 的 keep 要是 true / false(交任务的时候东西拿不拿走): '%s', 先按拿走算" % [where, str(keep)])
		QuestGoal.Type.CLEAR:
			var d = v.get("dungeon", "")
			if d is String and d != "":
				if WorldDB.dungeon(d) != null:
					g.id = d
				else:
					_fail("%s 的 dungeon 要是 world.json 里地牢的 id: '%s', 先按任意地牢算" % [where, d])
			elif v.has("dungeon"):
				_fail("%s 的 dungeon 要是一段文字(地牢的 id): '%s', 先按任意地牢算" % [where, str(d)])
		QuestGoal.Type.TALK:
			var npc = v.get("npc", "")
			if npc is String and TownDB.has_npc(npc):
				g.id = npc
			else:
				_fail("%s 的 npc 要是一个 NPC 的 id(towns.json 里 NPC 摆设的 npc): '%s', 这个目标不要了" % [where, str(npc)])
				return null
		QuestGoal.Type.LEVEL:
			var lv = v.get("level", 0)
			if ItemDB.whole_number(lv, 1) and int(lv) <= CharacterDB.max_level():
				g.level = int(lv)
			else:
				_fail("%s 的 level 要是 1 ~ %d 的整数(到几级): '%s', 这个目标不要了" % [where, CharacterDB.max_level(), str(lv)])
				return null
		QuestGoal.Type.BREAK:
			var b = v.get("breakable", "")
			if b is String and b != "":
				if BreakableDB.has(b):
					g.id = b
				else:
					_fail("%s 的 breakable 要是 breakables.json 里的 id: '%s', 先按任意一种算" % [where, b])
			elif v.has("breakable"):
				_fail("%s 的 breakable 要是一段文字(可破坏物的 id): '%s', 先按任意一种算" % [where, str(b)])
		QuestGoal.Type.LOOT:
			var item = v.get("item", "")
			if item is String and item != "":
				if ItemDB.has(item):
					g.id = item
				else:
					_fail("%s 的 item 要是道具表里的 id(捡的是什么): '%s', 先按任意一种算" % [where, item])
			elif v.has("item"):
				_fail("%s 的 item 要是一段文字(道具的 id): '%s', 先按任意一种算" % [where, str(item)])
		QuestGoal.Type.QUEST:
			var kind = v.get("kind", "")
			if kind is String and kind != "":
				if QuestDef.kind_of(kind) >= 0:
					g.id = kind
				else:
					_fail("%s 的 kind 只能是 %s 里的一个(哪一种任务): '%s', 先按任意一种算" % [where, str(QuestDef.KIND_NAMES), kind])
			elif v.has("kind"):
				_fail("%s 的 kind 要是一段文字(任务的种类): '%s', 先按任意一种算" % [where, str(kind)])
	return g

## 奖励(任务的 rewards / 成就的 rewards): {"exp": 经验, "gold": 金币, "qp": 特性点数, "items": [{"id", "count"}]}。
## 不写 / 写坏了的字段当 0 / 不收; items 里 id 不认识的那一条不收
static func parse_rewards(v, where: String) -> Dictionary:
	var out := {"exp": 0, "gold": 0, "qp": 0, "items": []}
	if v == null:
		return out
	if not (v is Dictionary):
		_fail("%s 的 rewards 要是一个对象(exp / gold / qp / items): '%s', 当没有奖励" % [where, str(v)])
		return out
	_check_keys(v, ["exp", "gold", "qp", "items"], "%s 的 rewards " % where)
	for k: String in ["exp", "gold", "qp"]:
		if v.has(k):
			if ItemDB.whole_number(v[k], 0):
				out[k] = int(v[k])
			else:
				_fail("%s 的 rewards.%s 要是 >= 0 的整数: '%s', 当 0" % [where, k, str(v[k])])
	var list = v.get("items", [])
	if not (list is Array):
		_fail("%s 的 rewards.items 要是一个数组({\"id\": 道具, \"count\": 几个}): '%s', 当没有" % [where, str(list)])
		return out
	for i in list.size():
		var e = list[i]
		if not (e is Dictionary):
			_fail("%s 的 rewards.items[%d] 不是一个对象: %s" % [where, i, str(e)])
			continue
		_check_keys(e, ["id", "count"], "%s 的 rewards.items[%d] " % [where, i])
		var id = e.get("id", "")
		if not (id is String and ItemDB.has(id)):
			_fail("%s 的 rewards.items[%d] 的 id 要是道具表里的 id: '%s', 这一条不收" % [where, i, str(id)])
			continue
		var count := 1
		if e.has("count"):
			if ItemDB.whole_number(e["count"], 1):
				count = int(e["count"])
			else:
				_fail("%s 的 rewards.items[%d] 的 count 要是 >= 1 的整数: '%s', 先按 1 算" % [where, i, str(e["count"])])
		out["items"].append({"id": id, "count": count})
	return out

## 奖励写成几段(已翻译): exp / gold 用 I18n.num 写好; 道具是 "名字 x个数"; 特性点数是 "+1 QP"。gained = true 的时候经验 / 金币 / QP 前面带 +
## (交了任务 / 达成了成就, 头顶飘"得了什么"的时候用)。转职的任务多一段 "Advance to <职业名>"(任务手册 / 说话的面板里写, 头顶不飘它)
static func reward_lines(rewards: Dictionary, gained := false, advance := "") -> PackedStringArray:
	var out: PackedStringArray = []
	var exp := int(rewards.get("exp", 0))
	var gold := int(rewards.get("gold", 0))
	var qp := int(rewards.get("qp", 0))
	if exp > 0:
		out.append(I18n.f("+%s EXP", [I18n.num(exp)]) if gained else I18n.f("%s EXP", [I18n.num(exp)]))
	if gold > 0:
		out.append(I18n.f("+%s G", [I18n.num(gold)]) if gained else I18n.f("%s G", [I18n.num(gold)]))
	if qp > 0:
		out.append(I18n.f("+%d QP", [qp]) if gained else I18n.f("%d QP", [qp]))
	var target := JobDB.def(advance)
	if not gained and target != null:
		out.append(I18n.f("Advance to %s", [I18n.t(target.display_name)]))
	for e: Dictionary in rewards.get("items", []):
		var def := ItemDB.item(str(e["id"]))
		out.append(I18n.f("%s x%d", [I18n.t(def.display_name), int(e["count"])]))
	return out

## requires 会不会互相等着: A 要先完成 B, B 又要先完成 A(或者指着它自己), 两个就永远接不了。
## 每个成不了的报一条错误(成了一圈的和指着它自己的)
static func _check_require_cycles() -> void:
	var reachable := {}   # 任务 id -> 接得了(只看 requires, 不看等级)
	var progress := true
	while progress:
		progress = false
		for q in _quests:
			if reachable.has(q.id):
				continue
			var ok := true
			for id in q.requires:
				ok = ok and reachable.has(id)
			if ok:
				reachable[q.id] = true
				progress = true
	for q in _quests:
		if not reachable.has(q.id):
			_fail("任务 '%s' 的 requires 成了一圈: 它要先完成的任务(%s)自己也要等它完成, 永远接不了"
				% [q.id, ", ".join(q.requires)])

## 一份解锁条件里的 quests 里不认识的任务: 从条件里拿掉, 返回它们的 id(报错的是调用的人: 那是 world.json 写错了, 记在世界地图的 errors 里)。
## 这边还没读完(任务列表是空的)就先不查, 返回空的——世界地图交过来的时候可能比这边早(见文件头),
## 这边读完了由 pull_world 对着整个世界地图再查一遍
static func drop_unknown_quests(u: GameData.UnlockDef) -> Array[String]:
	var dropped: Array[String] = []
	if not _parsed or u == null:
		return dropped
	var kept: Array[String] = []
	for id in u.quests:
		if _find(id) != null:
			kept.append(id)
		else:
			dropped.append(id)
	u.quests = kept
	return dropped

## 这边读完了: 世界地图里每一条解锁条件的 quests 都对着任务表查一遍(它读完的时候交过来的那些, 那时这边还没读完)。
## 错记在世界地图的 errors 里, 也打一声警告(它自己读完的那会儿还没查出来)
static func pull_world() -> void:
	for a in WorldDB.areas():
		_pull(a.unlock, "区域 '%s'" % a.id)
		for d in a.dungeons:
			_pull(d.unlock, "地牢 '%s'" % d.id)

static func _pull(u: GameData.UnlockDef, where: String) -> void:
	var before := WorldDB.errors.size()
	WorldDB.check_quests(u, where)
	if not quiet:
		for i in range(before, WorldDB.errors.size()):
			push_warning("WorldDB: " + WorldDB.errors[i])

# ---------------------------------------------------------------- 规则里的数
## now(Unix 秒)在哪个重置日里: 每天本地时间 daily_reset_hour 点换一天。每日任务记下自己是哪个重置日完成的, 比今天的早就又能接了。
## 按这台机器的时区算: 先把 Unix 秒换成本地钟面(引擎的 get_datetime_dict_from_system 给的是本地时间, get_unix_time_from_datetime_dict 却把它当成 UTC,
## 同一时刻两个数一减就是"钟面当成 UTC 的数", 不是 Unix 秒——符号反了的话东八区要到晚上 10 点才换日)。测试里可以喂一个固定的 Unix 秒
static func reset_day(now: float) -> int:
	# 本地钟面比 UTC 快多少秒(东八区 28800)。两次取时间差着不到一秒, 时区都是整分: 归到整分
	var ahead := float(Time.get_unix_time_from_datetime_dict(Time.get_datetime_dict_from_system())) - Time.get_unix_time_from_system()
	ahead = roundf(ahead / 60.0) * 60.0
	return int(floor((now + ahead + float(86400 - daily_reset_hour * 3600)) / 86400.0))

# ---------------------------------------------------------------- 查询
## 只查已经读进来的数据, 不去读文件
static func _find(id: String) -> QuestDef:
	for q in _quests:
		if q.id == id:
			return q
	return null

## 全部任务, 按配置里的顺序
static func quests() -> Array[QuestDef]:
	ensure_loaded()
	return _quests

static func has(id: String) -> bool:
	ensure_loaded()
	return _find(id) != null

## 按 id 找任务; 没有返回 null
static func quest(id: String) -> QuestDef:
	ensure_loaded()
	return _find(id)
