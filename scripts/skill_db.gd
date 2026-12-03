class_name SkillDB
extends RefCounted
## 技能配置(data/skills.json)的读取、校验和查询。只放数据, 不依赖场景节点。
##
## 配置文件的结构:
##   sp        SP 的规则: {"start": 开局有多少 SP}
##   skills    技能, 每个一份字典(字段见下)。想加一个技能: 往 skills 里加一份, 图标放进 assets/icons/skills/
##             (MP MAX 的基础值和回复在 character.json 里: MP MAX 随等级长)
##
## 按技能等级变化的数值(下面写作 value)一律是: 一个数(每级都一样), 或者 [1 级的值, 每升一级加多少]
##
## 公共字段:
##   id, name, desc   (name / desc 写英文: 英文原文就是翻译键, 别的语言写在 data/i18n/skills.csv, 见 I18n)
##   type       "attack"(主动攻击) / "buff"(主动增益) / "passive"(被动)
##   icon       可选, 不写是 res://assets/icons/skills/<id>.png
##   max_rank   最高几级(>= 1)
##   req_level  学它要的人物等级(>= 1)
##   req_sp     每学一级要的 SP(value)
##   requires   前置技能 [{id, rank}], 全都要满足; 可以不写
##   pos        技能树窗口里的格子 [列, 行], 窗口是 TREE_COLS x TREE_ROWS
## 主动技能(attack / buff):
##   mp         耗多少 MP(value), 不写是 0
##   cooldown   冷却(秒), 不写是 0
##   cast       {anim: 用哪个动画, duration: 整个动作多长(秒)}; 不写、或者只写一项时, 另一项是 attack / 0.4 秒
##   fx         {color: 特效的颜色(#rrggbb), size: 特效的大小}, 可选
## attack:
##   magic      可选, true = 魔法伤害: 伤害按魔法攻击力的百分比算(跟着智力), 目标按魔法防御力减免; 不写是物理伤害
##   lunge      判定生效期间的前冲速度(像素 / 秒), 不写是 0
##   hits       判定段, 至少一段, 时间上不能重叠。每段:
##              {from, to: 判定生效的起止时间(秒, 从动作开始算), box, damage(value, 攻击力的百分比),
##               knockback / launch / hitstop / stun(value, 不写取 AttackDef 的默认值)}
##              box = [向前距离, 离地高度, 向前长度, 高度], 和 AttackDef.box 一个意思
## buff:
##   stats      属性加成 {键: value}, 键见 ItemDB.STAT_INFO; 可以是负的(有代价的增益)
##   time       stats 生效几秒(value, 每一级都要 > 0); 只回血的增益不写
##   heal       可选, 立刻回 HP MAX 的百分之几(value)。stats 和 heal 至少要有一样
## passive:
##   stats      属性加成 {键: value}
##
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

## 技能类型(SkillDef.Type 的顺序): 配置里的写法 / 界面上的叫法(英文原文, 翻译键; 见 type_name) / 提示框里名字的颜色
const TYPE_IDS := ["attack", "buff", "passive"]
const TYPE_NAMES := ["Active Attack", "Active Buff", "Passive"]
const TYPE_COLORS := [Color("ffb347"), Color("8ee6a0"), Color("8ecbff")]
const PATH := "res://data/skills.json"
const ICON_DIR := "res://assets/icons/skills"
## 技能树窗口最多几列 x 几行(界面按它留位置; 配置里的 pos 不能超出)
const TREE_COLS := 5
const TREE_ROWS := 4
## 施放动作 / 挥砍特效的默认值
const DEFAULT_ANIM := "attack"
const DEFAULT_DURATION := 0.4
const DEFAULT_FX := Color(1.0, 0.97, 0.85)
## 判定段里数值的默认值(和 AttackDef 一致)
const DEFAULT_KNOCKBACK := 240.0
const DEFAULT_LAUNCH := 0.0
const DEFAULT_HITSTOP := 0.05
const DEFAULT_STUN := 0.25
## 玩家的动画: cast.anim 要是其中之一
const PLAYER_FRAMES := "res://assets/sprites/player/player_frames.tres"

const COMMON_KEYS := ["id", "name", "type", "icon", "desc", "max_rank", "req_level", "req_sp", "requires", "pos"]
const ACTIVE_KEYS := ["mp", "cooldown", "cast", "fx"]
const HIT_KEYS := ["from", "to", "box", "damage", "knockback", "launch", "hitstop", "stun"]

static var _skills: Dictionary = {}   ## id -> SkillDef(顺序 = 配置里的顺序)
static var _start_sp := 0
## 读取时发现的配置错误
static var errors: PackedStringArray = []
static var _loaded := false

## 第一次用到的时候读配置; 读过了就什么都不做
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	# 属性加成的键要用到道具的属性表
	ItemDB.ensure_loaded()
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		_fail("读不到配置文件 %s" % PATH)
		return
	var data = JSON.parse_string(f.get_as_text())
	if not (data is Dictionary):
		_fail("%s 不是一个 JSON 对象" % PATH)
		return
	_parse(data)
	for e in errors:
		push_warning("SkillDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_skills.clear()
	_start_sp = 0
	errors = PackedStringArray()
	_loaded = false

# ---------------------------------------------------------------- 校验用的小工具
## v 是不是一个 >= min_value 的数(min_value 是 -INF 时只要是个数); 不是就记一条错误并返回 0
static func _number(v, where: String, min_value: float) -> float:
	if v is bool or not (v is int or v is float) or not is_finite(float(v)) or float(v) < min_value:
		_fail("%s 要是一个%s数: '%s'" % [where, "" if min_value == -INF else " >= %s 的" % _pretty(min_value), str(v)])
		return 0.0
	return float(v)

static func _pretty(x: float) -> String:
	return str(int(x)) if x == floorf(x) else str(x)

## v 是不是一个 > 0 的数; 不是就记一条错误
static func _positive(v: float, where: String) -> void:
	if v <= 0.0:
		_fail("%s 要 > 0: '%s'" % [where, _pretty(v)])

## v 是不是一个 >= min_value 的整数; 不是就记一条错误并返回 min_value
static func _whole(v, where: String, min_value: int) -> int:
	if ItemDB.whole_number(v, min_value):
		return int(v)
	_fail("%s 要是一个 >= %d 的整数: '%s'" % [where, min_value, str(v)])
	return min_value

## 一个 value(按等级变化的数值): 数, 或者 [base, step]。strictly = true 时每一级的值都要 > 0, 否则只要 >= min_value
static func _scaled(v, where: String, max_rank: int, min_value: float, strictly := false) -> SkillDef.Scaled:
	var s := SkillDef.Scaled.new()
	var two: bool = v is Array and v.size() == 2 and not (v[0] is bool or v[1] is bool) and (v[0] is int or v[0] is float) and (v[1] is int or v[1] is float)
	if two:
		s.base = _number(v[0], "%s 的 1 级的值" % where, -INF)
		s.step = _number(v[1], "%s 的每级增量" % where, -INF)
	elif v is Array:
		_fail("%s 要是一个数, 或者 [1 级的值, 每级加多少]: '%s'" % [where, str(v)])
	else:
		s.base = _number(v, where, -INF)
	# 线性的: 1 级和最高级都在范围内, 中间就都在
	var first := "%s 在 1 级的值" % where
	var last := "%s 在 %d 级的值" % [where, max_rank]
	var top := s.base + s.step * float(max_rank - 1)
	if strictly:
		_positive(s.base, first)
		if max_rank > 1:
			_positive(top, last)
	else:
		_number(s.base, first, min_value)
		if max_rank > 1:
			_number(top, last, min_value)
	return s

## 字典里有没有不认识的键(拼错字段名时不会被悄悄忽略)
static func _check_keys(raw: Dictionary, allowed: Array, where: String) -> void:
	for k in raw:
		if not allowed.has(k):
			_fail("%s 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(allowed)])

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	_check_keys(data, ["sp", "skills"], "配置文件")
	var sp = data.get("sp", {})
	if not (sp is Dictionary):
		_fail("缺少 sp(SP 的规则, 应该是一个对象)")
		sp = {}
	_check_keys(sp, ["start"], "sp")
	_start_sp = _whole(sp.get("start", 0), "sp.start", 0)

	var frames: SpriteFrames = load(PLAYER_FRAMES)
	var list = data.get("skills", [])
	if not (list is Array):
		_fail("缺少 skills(技能, 应该是一个数组)")
		list = []
	var used_pos := {}
	for v in list:
		if not (v is Dictionary):
			_fail("skills 里的一项不是一个对象: %s" % str(v))
			continue
		var def := _parse_skill(v, frames)
		if def == null:
			continue
		if used_pos.has(def.pos):
			_fail("技能 '%s': pos %s 和技能 '%s' 挤在同一个格子里" % [def.id, str(def.pos), used_pos[def.pos]])
		else:
			used_pos[def.pos] = def.id
		_skills[def.id] = def
	_check_links()
	# 整棵树要有一个 1 级、没有前置的技能, 不然一开始什么都学不了
	var root := false
	for id in _skills:
		var d: SkillDef = _skills[id]
		root = root or (d.requires.is_empty() and d.req_level <= 1)
	if _skills.is_empty():
		_fail("skills 里一个技能都没有")
	elif not root:
		_fail("至少要有一个 req_level 1、没有前置的技能(不然一开始什么都学不了)")

## 读完一个技能; 没有 id / name、id 重复、type 不对时返回 null(后面的字段没法校验)
static func _parse_skill(raw: Dictionary, frames: SpriteFrames) -> SkillDef:
	var def := SkillDef.new()
	def.id = str(raw.get("id", ""))
	def.display_name = str(raw.get("name", ""))
	var where := "技能 '%s'" % (def.id if def.id != "" else str(raw))
	if def.id == "" or def.display_name == "":
		_fail("%s: 要有 id 和 name" % where)
		return null
	if _skills.has(def.id):
		_fail("%s: id 重复了" % where)
		return null
	var type_index := TYPE_IDS.find(str(raw.get("type", "")))
	if type_index < 0:
		_fail("%s: type 只能是 %s: '%s'" % [where, str(TYPE_IDS), str(raw.get("type"))])
		return null
	def.type = type_index as SkillDef.Type
	var keys := COMMON_KEYS + ACTIVE_KEYS
	match def.type:
		SkillDef.Type.ATTACK:
			keys += ["magic", "lunge", "hits"]
		SkillDef.Type.BUFF:
			keys += ["time", "stats", "heal"]
		SkillDef.Type.PASSIVE:
			keys += ["stats"]
	_check_keys(raw, keys, where)

	def.desc = str(raw.get("desc", ""))
	def.icon = str(raw.get("icon", "%s/%s.png" % [ICON_DIR, def.id]))
	if not ResourceLoader.exists(def.icon):
		_fail("%s: 图标不存在: '%s'" % [where, def.icon])
	def.max_rank = _whole(raw.get("max_rank", 1), "%s 的 max_rank" % where, 1)
	def.req_level = _whole(raw.get("req_level", 1), "%s 的 req_level" % where, 1)
	def.req_sp = _scaled(raw.get("req_sp", 0), "%s 的 req_sp" % where, def.max_rank, 0.0)
	_parse_requires(raw.get("requires", []), def, where)
	_parse_pos(raw.get("pos", [0, 0]), def, where)
	match def.type:
		SkillDef.Type.ATTACK:
			_parse_active(raw, def, where, frames)
			_parse_attack(raw, def, where)
		SkillDef.Type.BUFF:
			_parse_active(raw, def, where, frames)
			_parse_buff(raw, def, where)
		SkillDef.Type.PASSIVE:
			def.stats = _parse_stats(raw.get("stats", {}), def.max_rank, where)
	return def

static func _parse_requires(v, def: SkillDef, where: String) -> void:
	if not (v is Array):
		_fail("%s 的 requires 不是一个数组: '%s'" % [where, str(v)])
		return
	for e in v:
		if not (e is Dictionary):
			_fail("%s 的 requires 里的一项不是一个对象: %s" % [where, str(e)])
			continue
		_check_keys(e, ["id", "rank"], "%s 的 requires 里的一项" % where)
		var rid := str(e.get("id", ""))
		if rid == "":
			_fail("%s 的 requires 里的一项没有 id: %s" % [where, str(e)])
			continue
		def.requires.append({"id": rid, "rank": _whole(e.get("rank", 1), "%s 的 requires 里 %s 的 rank" % [where, rid], 1)})

static func _parse_pos(v, def: SkillDef, where: String) -> void:
	var ok: bool = v is Array and v.size() == 2 and ItemDB.whole_number(v[0], 0) and ItemDB.whole_number(v[1], 0)
	if not ok:
		_fail("%s 的 pos 要是 [列, 行] 两个 >= 0 的整数: '%s'" % [where, str(v)])
		return
	def.pos = Vector2i(int(v[0]), int(v[1]))
	if def.pos.x >= TREE_COLS or def.pos.y >= TREE_ROWS:
		_fail("%s 的 pos %s 超出了技能树窗口(%d 列 x %d 行)" % [where, str(def.pos), TREE_COLS, TREE_ROWS])

## 主动技能共有的: 耗蓝、冷却、施放动作、特效
static func _parse_active(raw: Dictionary, def: SkillDef, where: String, frames: SpriteFrames) -> void:
	def.mp = _scaled(raw.get("mp", 0), "%s 的 mp" % where, def.max_rank, 0.0)
	def.cooldown = _number(raw.get("cooldown", 0.0), "%s 的 cooldown" % where, 0.0)
	var cast = raw.get("cast", {})
	if not (cast is Dictionary):
		_fail("%s 的 cast 不是一个对象: '%s'" % [where, str(cast)])
		cast = {}
	_check_keys(cast, ["anim", "duration"], "%s 的 cast" % where)
	def.anim = str(cast.get("anim", DEFAULT_ANIM))
	def.duration = _number(cast.get("duration", DEFAULT_DURATION), "%s 的 cast.duration" % where, -INF)
	_positive(def.duration, "%s 的 cast.duration" % where)
	if frames != null and not frames.has_animation(def.anim):
		_fail("%s 的 cast.anim: 人物没有 '%s' 这个动画" % [where, def.anim])
	var fx = raw.get("fx", {})
	if not (fx is Dictionary):
		_fail("%s 的 fx 不是一个对象: '%s'" % [where, str(fx)])
		fx = {}
	_check_keys(fx, ["color", "size"], "%s 的 fx" % where)
	var hex := str(fx.get("color", "#ffffff"))
	if Color.html_is_valid(hex):
		def.fx_color = Color(hex)
	else:
		_fail("%s 的 fx.color 不是 #rrggbb: '%s'" % [where, hex])
	def.fx_size = _number(fx.get("size", 1.0), "%s 的 fx.size" % where, -INF)
	_positive(def.fx_size, "%s 的 fx.size" % where)

static func _parse_attack(raw: Dictionary, def: SkillDef, where: String) -> void:
	var magic = raw.get("magic", false)
	if magic is bool:
		def.magic = magic
	else:
		_fail("%s 的 magic 只能是 true / false: '%s'" % [where, str(magic)])
	def.lunge = _number(raw.get("lunge", 0.0), "%s 的 lunge" % where, 0.0)
	var hits = raw.get("hits", [])
	if not (hits is Array):
		_fail("%s 的 hits 不是一个数组" % where)
		hits = []
	if hits.is_empty():
		_fail("%s: 攻击技能至少要有一段判定 hits" % where)
	var last_to := 0.0
	for i in hits.size():
		var e = hits[i]
		var label := "%s 的 hits[%d]" % [where, i]
		if not (e is Dictionary):
			_fail("%s 不是一个对象: %s" % [label, str(e)])
			continue
		_check_keys(e, HIT_KEYS, label)
		var from := _number(e.get("from", 0.0), "%s 的 from" % label, 0.0)
		var to := _number(e.get("to", 0.0), "%s 的 to" % label, 0.0)
		if to <= from:
			_fail("%s: to 要大于 from(判定的起止时间)" % label)
			to = from
		if def.duration > 0.0 and to > def.duration:
			_fail("%s: to(%.2f) 超过了动作的时长 cast.duration(%.2f)" % [label, to, def.duration])
		if from < last_to:
			_fail("%s: 和上一段判定在时间上重叠了(上一段到 %.2f 才结束)" % [label, last_to])
		last_to = to
		var box := [0.0, 0.0, 0.0, 0.0]
		var b = e.get("box", [])
		if b is Array and b.size() == 4:
			for k in 4:
				box[k] = _number(b[k], "%s 的 box[%d]" % [label, k], -INF)
			if box[2] <= 0.0 or box[3] <= 0.0:
				_fail("%s 的 box: 向前长度和高度要 > 0: %s" % [label, str(b)])
		else:
			_fail("%s 的 box 要是 [向前距离, 离地高度, 向前长度, 高度] 四个数: '%s'" % [label, str(b)])
		var hit := {
			"from": from,
			"to": to,
			"box": Rect2(box[0], box[1], box[2], box[3]),
			"damage": _scaled(e.get("damage", 0), "%s 的 damage" % label, def.max_rank, 0.0),
			"knockback": _scaled(e.get("knockback", DEFAULT_KNOCKBACK), "%s 的 knockback" % label, def.max_rank, 0.0),
			"launch": _scaled(e.get("launch", DEFAULT_LAUNCH), "%s 的 launch" % label, def.max_rank, 0.0),
			"hitstop": _scaled(e.get("hitstop", DEFAULT_HITSTOP), "%s 的 hitstop" % label, def.max_rank, 0.0),
			"stun": _scaled(e.get("stun", DEFAULT_STUN), "%s 的 stun" % label, def.max_rank, 0.0),
		}
		def.hits.append(hit)

## 属性加成 {键: value}。may_be_empty = true 时可以是空的(只回血的增益)
static func _parse_stats(v, max_rank: int, where: String, may_be_empty := false) -> Dictionary:
	var result := {}
	if not (v is Dictionary):
		_fail("%s 的 stats 不是一个对象: '%s'" % [where, str(v)])
		return result
	if v.is_empty() and not may_be_empty:
		_fail("%s 的 stats 是空的(至少要有一项属性加成)" % where)
	for k in v:
		var key := str(k)
		if not ItemDB.STAT_INFO.has(key):
			_fail("%s 的 stats 里有不认识的属性 '%s'(可以用的是 %s)" % [where, key, str(ItemDB.STAT_INFO.keys())])
			continue
		result[key] = _scaled(v[k], "%s 的 stats.%s" % [where, key], max_rank, -INF)
	return result

## 增益技能: stats(一段时间内生效的属性加成)和 heal(立刻回血)至少要有一样。
## 有 stats 就要写 time(持续几秒, 每一级都要 > 0); 只回血的没有持续时间
static func _parse_buff(raw: Dictionary, def: SkillDef, where: String) -> void:
	var raw_stats = raw.get("stats", {})
	# 写了 stats(哪怕里面全是写错的属性)就只报 stats 里面的错; 没写又是空的才报"两样都没有"
	def.stats = _parse_stats(raw_stats, def.max_rank, where, true)
	if raw.has("heal"):
		def.heals = true
		def.heal = _scaled(raw.get("heal"), "%s 的 heal" % where, def.max_rank, 0.0)
	if def.stats.is_empty() and not def.heals and not (raw_stats is Dictionary and not raw_stats.is_empty()):
		_fail("%s: 增益技能要有 stats(一段时间内的属性加成)或者 heal(回血), 至少要一样" % where)
	if not def.stats.is_empty():
		def.buff_time = _scaled(raw.get("time", 0), "%s 的 time" % where, def.max_rank, 0.0, true)

## 前置关系都读完之后: 引用的技能要存在、不能是自己、等级要求不能倒挂、不能绕成一圈
static func _check_links() -> void:
	for id in _skills:
		var def: SkillDef = _skills[id]
		for r in def.requires:
			var other: SkillDef = _skills.get(r["id"])
			if other == null:
				_fail("技能 '%s' 的前置引用了不存在的技能 '%s'" % [id, r["id"]])
			elif other == def:
				_fail("技能 '%s' 把自己当前置了" % id)
			elif int(r["rank"]) > other.max_rank:
				_fail("技能 '%s' 要求 '%s' 学到 %d 级, 可它最高 %d 级" % [id, other.id, int(r["rank"]), other.max_rank])
			elif other.req_level > def.req_level:
				_fail("技能 '%s' 要 %d 级才能学, 它的前置 '%s' 却要 %d 级" % [id, def.req_level, other.id, other.req_level])
	# 绕成一圈(A 要 B, B 要 A)的技能永远学不了: 从每个技能顺着全部前置走一遍, 走回自己就是有圈
	for id in _skills:
		if _has_cycle(_skills[id], {}):
			_fail("技能 '%s' 的前置绕成了一个圈" % id)

static func _has_cycle(def: SkillDef, path: Dictionary) -> bool:
	if path.has(def.id):
		return true
	path[def.id] = true
	for r in def.requires:
		var other: SkillDef = _skills.get(r["id"])
		# 自己当前置的上面已经报过, 不再算成一个圈
		if other != null and other != def and _has_cycle(other, path):
			return true
	path.erase(def.id)
	return false

# ---------------------------------------------------------------- 查询
static func skill(id: String) -> SkillDef:
	ensure_loaded()
	return _skills.get(id)

static func has(id: String) -> bool:
	ensure_loaded()
	return _skills.has(id)

## 全部技能的 id(配置里的顺序)
static func ids() -> Array:
	ensure_loaded()
	return _skills.keys()

## 全部技能(配置里的顺序)
static func skills() -> Array[SkillDef]:
	ensure_loaded()
	var result: Array[SkillDef] = []
	for id in _skills:
		result.append(_skills[id])
	return result

## 开局有多少 SP
static func start_sp() -> int:
	ensure_loaded()
	return _start_sp

## 技能树实际用到几列 x 几行(至少 1 x 1)
static func tree_size() -> Vector2i:
	var size := Vector2i.ONE
	for def in skills():
		size = size.max(def.pos + Vector2i.ONE)
	return size

## 技能类型的显示名(已翻译)
static func type_name(def: SkillDef) -> String:
	return I18n.t(TYPE_NAMES[def.type])

static func type_color(def: SkillDef) -> Color:
	return TYPE_COLORS[def.type]

## 从 1 级学到 rank 级一共花了多少 SP
static func sp_spent(def: SkillDef, rank: int) -> int:
	return def.req_sp.total(rank)

## rank 级的攻击数据: 第一段(带着动画 / 时长 / 前冲)和后面几段(AttackDef.segments), 由 Entity.start_attack 依次生效。
## damage_scale 乘在每一段的伤害上(技能伤害加成); 魔法技能的每一段标成魔法伤害(AttackDef.magic)
static func attack(def: SkillDef, rank: int, damage_scale := 1.0) -> AttackDef:
	var segments: Array[AttackDef] = []
	for hit in def.hits:
		var a := AttackDef.new()
		a.anim = def.anim
		a.duration = def.duration
		a.lunge = def.lunge
		a.active_from = float(hit["from"])
		a.active_to = float(hit["to"])
		a.box = hit["box"]
		a.damage = roundi((hit["damage"] as SkillDef.Scaled).at(rank) * damage_scale)
		a.knockback = (hit["knockback"] as SkillDef.Scaled).at(rank)
		a.launch = (hit["launch"] as SkillDef.Scaled).at(rank)
		a.hitstop = (hit["hitstop"] as SkillDef.Scaled).at(rank)
		a.stun = (hit["stun"] as SkillDef.Scaled).at(rank)
		a.skill = def.id
		a.magic = def.magic
		a.fx_color = def.fx_color
		a.fx_size = def.fx_size
		segments.append(a)
	var first: AttackDef = segments[0]
	for i in range(1, segments.size()):
		first.segments.append(segments[i])
	return first

## rank 级的增益: {"time": 持续几秒, "stats": 属性加成(键 -> 数值), "heal": 回 HP MAX 的百分之几}
static func buff(def: SkillDef, rank: int) -> Dictionary:
	return {
		"time": def.buff_time.at(rank),
		"stats": passive_stats(def, rank),
		"heal": def.heal.at(rank) if def.heals else 0.0,
	}

## 被动技能(或增益)在 rank 级的属性加成: 键 -> 数值(四舍五入到整数以外的也保留, 用的时候再取整)
static func passive_stats(def: SkillDef, rank: int) -> Dictionary:
	var result := {}
	for key in def.stats:
		result[key] = (def.stats[key] as SkillDef.Scaled).at(rank)
	return result

## 提示框里的数值, 每项 {label, text}(都已翻译): 现在是 rank 级的值, 括号里是下一级。
## 没学的(rank 0)显示 1 级和 2 级; 满级只有当前的值
static func value_lines(def: SkillDef, rank: int) -> Array:
	var lines: Array = []
	var now := maxi(rank, 1)
	if def.type == SkillDef.Type.ATTACK:
		for i in def.hits.size():
			var dmg: SkillDef.Scaled = def.hits[i]["damage"]
			var label := I18n.t("Damage") if def.hits.size() == 1 else I18n.f("Hit %d damage", [i + 1])
			lines.append({"label": label, "text": _pair(dmg, now, def.max_rank, "%d%%")})
	elif def.type == SkillDef.Type.BUFF:
		if not def.stats.is_empty():
			lines.append({"label": I18n.t("Duration"), "text": _pair(def.buff_time, now, def.max_rank, "%.0f s")})
		if def.heals:
			lines.append({"label": I18n.t("Restore"), "text": _pair(def.heal, now, def.max_rank, "%d%% of HP MAX")})
	for key in ItemDB.STAT_INFO:
		if def.stats.has(key):
			lines.append({"label": ItemDB.stat_name(key), "text": _pair_stat(def.stats[key], now, def.max_rank, key)})
	return lines

## 一个数值的 "现在 (下一级)"。fmt 是带一个占位符的显示文字(翻译键; 纯数字的不用翻译)
static func _pair(s: SkillDef.Scaled, now: int, max_rank: int, fmt: String) -> String:
	var text := I18n.f(fmt, [s.at(now)])
	if now < max_rank:
		text += "  (%s)" % I18n.f(fmt, [s.at(now + 1)])
	return text

static func _pair_stat(s: SkillDef.Scaled, now: int, max_rank: int, key: String) -> String:
	var text := ItemDB.format_stat(key, s.at(now))
	if now < max_rank:
		text += "  (%s)" % ItemDB.format_stat(key, s.at(now + 1))
	return text

## 技能栏第 index 格的键帽(从输入映射 skill_N 里读, 改了按键说明也跟着变); 没有这个动作时是空串
static func slot_key(index: int) -> String:
	var action := "skill_%d" % (index + 1)
	if not InputMap.has_action(action):
		return ""
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			return OS.get_keycode_string((e as InputEventKey).physical_keycode)
	return ""
