class_name JobDB
extends RefCounted
## 职业表(data/classes.json)的读取、校验和查询。只放数据, 不依赖场景节点。
## 人物现在是什么职业、转职 / 觉醒的规则在 Player(class_id / advance_to); 技能属于哪个职业写在技能表(skills.json 的 class), 这里不认识技能。
##
## 配置文件的结构:
##   {"slots": 4, "name": {"max": 12, "default": "PLAYER"}, "classes": [ {一档职业}, ... ]}
##     slots        可选: 选人界面有几个角色栏, >= 1 的整数, 不写 1
##     name         可选: 角色的名字。max = 最长几个字(>= 1 的整数, 不写 12); default = 新人物不写名字时叫什么(不写 "PLAYER")
##     classes      职业, 每一档一份:
##       {"id": "swordsman", "name": "Swordsman", "desc": "…", "special": {…}}
##       {"id": "blade_saint", "name": "Blade Saint", "from": "swordsman", "level": 5, "desc": "…", "stats": {"str": 4}}
##       {"id": "blade_god", "name": "Blade God", "from": "blade_saint", "level": 10, "awaken": true}
##     id / name   必写; name 是英文原文, 翻译键(别的话写在 data/i18n/classes.csv)
##     desc        可选: 说明(英文原文, 翻译键)
##     from        可选: 上一档是谁。不写 = 基础职业(创建角色时选的那种); 别的档靠它分成几条路(转职有几条, 觉醒只有一条)
##     level       可选: 进到这一档要的人物等级, >= 1 的整数, 不写 1
##     awaken      可选, true = 这一档是觉醒(转职之后的进阶: 名字换一个, 技能表里标了 granted 的技能天生具备), 不写 false
##     portrait    可选(任务 44): 这一档的头像(创建角色时选基础职业的卡片上印的, 基础职业才用得上); 不写 = 卡片上只有名字
##     stats       可选: 属性成长, {键: 每升一级多长多少}, 键同人物表的 stats(CharacterDB.STATS), 值 >= 0。
##                 按人物等级算、不看几级转的职(和 DNF 第三季之后一样); 没写的键沿用上一档的, 基础职业没写就是 0
##     special     可选: 这一档的特殊能力条(原来在人物表里的那一块, 格式见 CharacterDB.parse_special)。不写沿用上一档的;
##                 基础职业也可以有, 也可以一直没有(那样 HUD 不显示那一条、也不能放要消耗它的技能)
##     sigils      可选: 这一档的魔法纹章(女巫师的机制, 格式见 Sigils)。不写沿用上一档的; 职业链上一直没有 = 这个职业没有魔法纹章
##                 (放出带属性的技能不得纹章、MP 消耗照旧)
##     spine      可选(任务 53): 这一档的人物的 Spine 骨骼动画, 一份骨架上切动作(写法见 Art 的文件头: file / atlas / anims / loop / ...)。
##                 不写沿用上一档的(转职 / 觉醒换了一副身板就在那一档写); 职业链上一直没有 = 占位精灵图。
##                 骨架里要有 idle / move / jump / fall、受击 / 死亡 / 倒地 / 起身, 和这个职业的人物用得上的攻击动作(基本攻击 + 学得了的技能的施放动作, SkillDB 查)
##     hurt_radius 可选(任务 75): 这一档的人物的受击圆的半径(像素, > 0), 圆心 = 脚底——别人的攻击 / 技能在地上的范围(技能表 / 怪物表的 area)碰到它才打得着,
##                 陷阱也是碰到它才算踩上(规则在 Hitbox.reaches / Trap)。体型不同的职业写不同的数(人高马大的圆大一点、容易被扫到)。
##                 不写沿用上一档的; 职业链上一直没有 = 人物表的 combat.area.hurt_radius(CharacterDB)。写坏了报一条、当没写。
##                 转职 / 觉醒换了圆的当场换(Player._sync_hurt_radius)
##
## 想加一档职业: 往 classes 里加一份(是它的下一档的那些职业各用 from 指过来)。表里现有的职业是测试数据, 不是正式内容。
## 校验时的依赖: 这里 -> CharacterDB(属性的键、特殊能力条那一块的规则)/ Art + AudioDB(骨架里的事件 sfx:<音效名>)。技能表 / 任务表指向这里(技能的 class / granted / burst、任务的 advance), 这里不反过来认识它们。
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

const PATH := "res://data/classes.json"
const DEFAULT_SLOTS := 1
const DEFAULT_NAME_MAX := 12
const DEFAULT_NAME := "PLAYER"
## sigils 那一块里可以写的字段
const SIGIL_KEYS := ["time", "cost_per", "max", "burst_min"]
## 人物的骨架里一定要有的动作(状态机进对应的状态时播; 攻击用的动作按职业在 SkillDB 里查, 见 _check_player_bodies)
const BODY_ACTIONS := ["idle", "move", "jump", "fall", "hurt", "dead", "down", "get_up"]

## 魔法纹章(职业表里一档职业的 sigils, 女巫师的机制; 和 DNF 的职业专属状态一个意思)。规则在 Player(gain_sigil / _tick_sigils / mp_cost / _cast_skill), 这里只有数据:
## 放出一个带属性的技能就得一枚这种属性的纹章, 每枚存在 time 秒; 身上每有一枚, 之后放的技能 MP 消耗就多 cost_per%;
## 强力法术(技能表里写 "burst": true 的)把纹章全消耗掉, 至少要攒够 burst_min 枚才放得出
class Sigils:
	## 每一枚存在几秒(各走各的钟, 先得的先没)
	var time := 0.0
	## 每一枚让之后放的技能的 MP 消耗多百分之几
	var cost_per := 0.0
	## 同时最多攒几枚; 0 = 不限
	var max := 0
	## 强力法术至少攒了几枚才放得出
	var burst_min := 1

	## 身上留着 count 枚的时候, 一个技能要多少 MP: 技能自己的消耗 base 每枚多 cost_per%(四舍五入)
	func mp_cost(base: float, count: int) -> int:
		return roundi(base * (1.0 + cost_per * float(count) / 100.0))

	## 还能不能再攒一枚(攒满了上限的不要)
	func room_for(count: int) -> bool:
		return max <= 0 or count < max

	## 强力法术放不放得出(纹章够不够 burst_min)
	func can_burst(count: int) -> bool:
		return count >= burst_min

## 按配置里的顺序
static var _classes: Array[JobDef] = []
## 读取时发现的配置错误
static var errors: PackedStringArray = []
static var _loaded := false
static var _slots := DEFAULT_SLOTS
static var _name_max := DEFAULT_NAME_MAX
static var _default_name := DEFAULT_NAME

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
	for e in errors:
		push_warning("JobDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_classes = []
	errors = PackedStringArray()
	_loaded = false
	_slots = DEFAULT_SLOTS
	_name_max = DEFAULT_NAME_MAX
	_default_name = DEFAULT_NAME

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	_slots = DEFAULT_SLOTS
	_name_max = DEFAULT_NAME_MAX
	_default_name = DEFAULT_NAME
	_classes = []
	if not ItemDB.whole_number(data.get("slots", 1), 1):
		_fail("slots 要是一个 >= 1 的整数(选人界面有几个角色栏): '%s'" % str(data["slots"]))
	else:
		_slots = int(data["slots"]) if data.has("slots") else DEFAULT_SLOTS
	if data.has("name"):
		var name = data["name"]
		if name is Dictionary:
			for k in name:
				if not ["max", "default"].has(k):
					_fail("name 里有不认识的字段 '%s'(可以用的是 max / default)" % str(k))
			if ItemDB.whole_number(name.get("max", DEFAULT_NAME_MAX), 1):
				_name_max = int(name["max"]) if name.has("max") else DEFAULT_NAME_MAX
			else:
				_fail("name.max 要是一个 >= 1 的整数(名字最长几个字): '%s'" % str(name.get("max")))
			var fallback = name.get("default", "PLAYER")
			if fallback is String and fallback != "":
				_default_name = fallback
			else:
				_fail("name.default 要是一段不为空的文字(新人物不写名字时叫什么): '%s'" % str(fallback))
		else:
			_fail("name 要是一个对象 {max, default}: '%s'" % str(name))
	var list = data.get("classes", [])
	if not (list is Array):
		_fail("classes 要是一个数组: '%s'" % str(list))
		list = []
	var top := ["slots", "name", "classes"]
	for k in data:
		if not top.has(k):
			_fail("配置文件里有不认识的字段 '%s'(可以用的是 %s)" % [str(k), str(top)])
	# 先都读进来(每一份自己校验), 再查 from 指的在对不在、有没有成圈
	for i in list.size():
		var raw = list[i]
		if not (raw is Dictionary):
			_fail("classes[%d] 不是一个对象: '%s', 不要了" % [i, str(raw)])
			continue
		var d := _parse_class(raw, "classes[%d]" % i)
		if d != null:
			if _find(d.id) != null:
				_fail("%s 的 id '%s' 和前面的一档重了, 这一档不要了" % ["classes[%d]" % i, d.id])
			else:
				_classes.append(d)
	if _classes.is_empty():
		_fail("classes 里一档职业都没有")
		return
	# 顺着 from 往上走要走到一个基础职业: 中途断了(不在表里 / 刚被去掉的)、转回自己这一串上的, 这一档也不要了——去掉一档从头再看,
	# 挂在它下面的那些跟着断掉
	var again := true
	while again:
		again = false
		for d in _classes:
			if d.from == "":
				continue
			var cur := d
			var steps := 0
			var broken := ""
			while cur.from != "":
				var up := _find(cur.from)
				if up == null:
					broken = "职业 '%s' 的 from '%s' 不在表里" % [cur.id, cur.from]
					break
				steps += 1
				if steps > _classes.size():
					broken = "职业 '%s' 的 from 转了一圈又回到自己这一串上" % d.id
					break
				cur = up
			if broken != "":
				_fail("%s, '%s' 这一档不要了" % [broken, d.id])
				_classes.erase(d)
				again = true
				break
	# (这里只看 _classes, 不走会读文件的查询: 测试里往 _parse 喂一份改过的表的时候 _loaded 还是 false)
	var any_base := false
	for d in _classes:
		any_base = any_base or d.from == ""
	if not any_base:
		_fail("职业表里没有基础职业(不写 from 的那种, 创建角色时选的)")

## 一档职业(raw 是配置里的那一份)。id / name 不合格、from / level / stats 写坏了的报出来; 整份不合格的返回 null
static func _parse_class(raw: Dictionary, where: String) -> JobDef:
	_check_keys(raw, ["id", "name", "desc", "from", "level", "awaken", "stats", "special", "sigils", "portrait", "spine", "hurt_radius"], where)
	var d := JobDef.new()
	var id = raw.get("id", "")
	if id is String and id != "":
		d.id = id
	else:
		_fail("%s 的 id 要是一段不为空的文字, 这一档不要了" % where)
		return null
	var name = raw.get("name", "")
	if name is String and name != "":
		d.display_name = name
	else:
		_fail("%s '%s' 的 name 要是一段不为空的文字(写英文)" % [where, d.id])
	var desc = raw.get("desc", "")
	if desc is String:
		d.desc = desc
	else:
		_fail("%s '%s' 的 desc 要是一段文字: '%s', 当没有" % [where, d.id, str(desc)])
	var from = raw.get("from", "")
	if from is String:
		d.from = from
	else:
		_fail("%s '%s' 的 from 要是一段文字(上一档的 id): '%s', 当基础职业" % [where, d.id, str(from)])
	if ItemDB.whole_number(raw.get("level", 1), 1):
		d.level = int(raw["level"]) if raw.has("level") else 1
	else:
		_fail("%s '%s' 的 level 要是一个 >= 1 的整数: '%s', 先按 1 算" % [where, d.id, str(raw.get("level"))])
		d.level = 1
	var awaken = raw.get("awaken", false)
	if awaken is bool:
		d.awaken = awaken
	else:
		_fail("%s '%s' 的 awaken 只能是 true / false: '%s'" % [where, d.id, str(awaken)])
	if raw.has("stats"):
		var stats = raw["stats"]
		if stats is Dictionary:
			for k in stats:
				var key := str(k)
				if not CharacterDB.STATS.has(key):
					_fail("%s '%s' 的 stats 里有不认识的键 '%s'(可以用的是 %s)" % [where, d.id, key, str(CharacterDB.STATS)])
					continue
				if not (stats[k] is int or stats[k] is float) or not is_finite(float(stats[k])) or float(stats[k]) < 0.0:
					_fail("%s '%s' 的 stats.%s 要是一个 >= 0 的数(每升一级多长多少): '%s', 当 0" % [where, d.id, key, str(stats[k])])
				else:
					d.growth[key] = float(stats[k])
		else:
			_fail("%s '%s' 的 stats 要是一个对象 {键: 每级的量}: '%s', 当没有" % [where, d.id, str(stats)])
	if raw.has("special"):
		d.special = CharacterDB.parse_special(raw["special"], "%s '%s' 的 special" % [where, d.id], _fail)
	if raw.has("sigils"):
		d.sigils = parse_sigils(raw["sigils"], "%s '%s' 的 sigils" % [where, d.id], _fail)
	if raw.has("spine"):
		d.spine = Art.parse_body(raw["spine"], "%s '%s' 的 spine" % [where, d.id], _fail, BODY_ACTIONS, AudioDB.has_sound)
	if raw.has("hurt_radius"):
		# 受击圆的半径(任务 75): 写坏了的当没写(沿用上一档的), 只报一条
		var radius = raw["hurt_radius"]
		if _num(radius) and float(radius) > 0.0:
			d.hurt_radius = float(radius)
		else:
			_fail("%s '%s' 的 hurt_radius 要是一个大于 0 的数(受击圆的半径, 像素): '%s', 当没写" % [where, d.id, str(radius)])
	if raw.has("portrait"):
		var path := str(raw["portrait"])
		if path != "" and Art.exists(path) and load(path) is Texture2D:
			d.portrait = load(path) as Texture2D
		else:
			_fail("%s '%s' 的 portrait 读不出图(创建角色时卡片上的头像): '%s', 当没配" % [where, d.id, path])
	return d

## 字典里有没有不认识的键(拼错字段名时不会被悄悄忽略)
static func _check_keys(raw: Dictionary, allowed: Array, where: String) -> void:
	for k in raw:
		if not allowed.has(k):
			_fail("%s 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(allowed)])

## 是不是一个有限的数(true / false 不算)
static func _num(v) -> bool:
	return (v is int or v is float) and is_finite(float(v))

## 魔法纹章那一块(职业表里一档职业的 sigils, 见 Sigils; 报错的时候写 where)。
## 发现的配置问题交给 fail(一条文字)去报——记进这个表的 errors。
## 不是一个对象 / time 写坏了的整块不要(返回 null = 没有魔法纹章): 一枚存在多久是它的头一项; 别的值写坏了换成能用的
## (cost_per 换成 0 = 不加价, max / burst_min 当没写)
static func parse_sigils(v, where: String, fail: Callable) -> Sigils:
	if not (v is Dictionary):
		fail.call("%s 不是一个对象 {time, cost_per, max, burst_min}: '%s'" % [where, str(v)])
		return null
	for k in v:
		if not SIGIL_KEYS.has(k):
			fail.call("%s 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(SIGIL_KEYS)])
	var time = v.get("time", 0.0)
	if not _num(time) or float(time) <= 0.0:
		fail.call("%s.time 要是一个 > 0 的数(一枚魔法纹章存在几秒): '%s'" % [where, str(time)])
		return null
	var s := Sigils.new()
	s.time = float(time)
	var per = v.get("cost_per", 0.0)
	if _num(per) and float(per) >= 0.0:
		s.cost_per = float(per)
	else:
		fail.call("%s.cost_per 要是一个 >= 0 的数(每枚魔法纹章让技能的 MP 消耗多百分之几): '%s'" % [where, str(per)])
	if v.has("max"):
		if ItemDB.whole_number(v["max"], 1):
			s.max = int(v["max"])
		else:
			fail.call("%s.max 要是一个 >= 1 的整数(同时最多攒几枚魔法纹章; 不写 = 不限): '%s'" % [where, str(v["max"])])
	if v.has("burst_min"):
		if ItemDB.whole_number(v["burst_min"], 1):
			s.burst_min = int(v["burst_min"])
		else:
			fail.call("%s.burst_min 要是一个 >= 1 的整数(强力法术至少攒了几枚才放得出; 不写 1): '%s'" % [where, str(v["burst_min"])])
	if s.max > 0 and s.burst_min > s.max:
		fail.call("%s.burst_min(%d) 比 max(%d) 还大: 强力法术永远攒不够, 先按 max 算" % [where, s.burst_min, s.max])
		s.burst_min = s.max
	return s

## 只查已经读进来的数据, 不去读文件
static func _find(id: String) -> JobDef:
	for d in _classes:
		if d.id == id:
			return d
	return null

# ---------------------------------------------------------------- 查询
## 全部的职业, 按配置里的顺序
static func classes() -> Array[JobDef]:
	ensure_loaded()
	return _classes

## id 这一档; 没有返回 null
static func def(id: String) -> JobDef:
	ensure_loaded()
	return _find(id)

static func has(id: String) -> bool:
	return def(id) != null

## 基础职业(创建角色时选的那种), 按配置里的顺序
static func base_classes() -> Array[JobDef]:
	var out: Array[JobDef] = []
	for d in classes():
		if d.is_base():
			out.append(d)
	return out

## 新人物没指定职业时的那一档: 排最前面的基础职业(表里一档都没有时是 "")
static func default_class() -> String:
	var bases := base_classes()
	return bases[0].id if not bases.is_empty() else ""

## 从基础职业到 id 这一档的一串(含头尾); 没有这个职业返回空的
static func line(id: String) -> Array[JobDef]:
	ensure_loaded()
	var out: Array[JobDef] = []
	var cur := _find(id)   # 顺着链往上只查已经读进来的, 不用 def(那会再问一次读没读过)
	var guard := 0
	while cur != null and guard <= _classes.size():
		out.push_front(cur)
		cur = _find(cur.from)
		guard += 1
	return out

## id 的下一档有哪些(from 是它的那些), 按配置里的顺序
static func next(id: String) -> Array[JobDef]:
	var out: Array[JobDef] = []
	for d in classes():
		if d.from == id and d.id != "":
			out.append(d)
	return out

## id 是第几档(基础职业 1, 转职 2, 觉醒 3 …); 没有这个职业是 0
static func stage(id: String) -> int:
	return line(id).size()

## owner 这个职业在不在 class_id 的职业链上(owner 是 "" = 谁都算: 通用的东西)
static func owns(class_id: String, owner: String) -> bool:
	if owner == "":
		return true
	for d in line(class_id):
		if d.id == owner:
			return true
	return false

## class_id 的人物到了 level 级时, 属性 key 比人物表的基础值多多少: 职业链上最近的一档写的每级的量 x (level - 1), 四舍五入。
## 看的是现在的等级, 不看几级转的职
static func growth(class_id: String, key: String, level: int) -> int:
	var per := 0.0
	for d in line(class_id):
		if d.growth.has(key):
			per = float(d.growth[key])
	return roundi(per * float(maxi(level, 1) - 1))

## class_id 的特殊能力条: 职业链上最近的一档写的那一块; 一直没有返回 null(没有特殊能力)
static func special(class_id: String) -> CharacterDB.Special:
	var found: CharacterDB.Special = null
	for d in line(class_id):
		if d.special != null:
			found = d.special
	return found

## class_id 的魔法纹章(见 Sigils): 职业链上最近的一档写的那一块; 一直没有返回 null(这个职业没有魔法纹章)
static func sigils(class_id: String) -> Sigils:
	var found: Sigils = null
	for d in line(class_id):
		if d.sigils != null:
			found = d.sigils
	return found

## class_id 的人物的 Spine 骨架(任务 53; Art.parse_body 整理过的): 职业链上最近的一档写的那一块; 一直没有返回 {}(占位精灵图)
static func body(class_id: String) -> Dictionary:
	var found: Dictionary = {}
	for d in line(class_id):
		if not d.spine.is_empty():
			found = d.spine
	return found

## class_id 的人物的受击圆的半径(像素, 任务 75): 职业链上最近的一档写的那一个; 一直没有 = 人物表的 combat.area.hurt_radius。
## 人物在 _ready / 换职业的时候读进来(Player._sync_hurt_radius); 怪物的出招条件、陷阱、别人的攻击碰不碰得到都读人物的 circle_radius()
static func hurt_radius(class_id: String) -> float:
	var found := -1.0
	for d in line(class_id):
		if d.hurt_radius > 0.0:
			found = d.hurt_radius
	return found if found > 0.0 else CharacterDB.hurt_radius()

## class_id 的人物现在能不能转成 target: "" = 能, 否则是原因(已翻译)
static func can_advance(class_id: String, level: int, target: String) -> String:
	var t := def(target)
	if t == null:
		return I18n.t("No such class")
	if target == class_id or owns(class_id, target):
		return I18n.f("Already %s", [I18n.t(t.display_name)])
	if t.from != class_id:
		return I18n.t("Not the next step of your class")
	if level < t.level:
		return I18n.f("Requires Lv.%d", [t.level])
	return ""

## 选人界面有几个角色栏
static func slots() -> int:
	ensure_loaded()
	return _slots

## 角色的名字最长几个字
static func name_max() -> int:
	ensure_loaded()
	return _name_max

## 新人物不写名字时叫什么
static func default_name() -> String:
	ensure_loaded()
	return _default_name

## 名字合不合规矩(去掉首尾空白、超长的截掉之后不为空): 返回整理好的名字, "" = 不能用
static func clean_name(raw: String) -> String:
	var name := raw.strip_edges().left(name_max())
	return name
