class_name MonsterDB
extends RefCounted
## 怪物表(data/monsters.json)的读取、校验、查询和生成。只放数据, 不依赖场景节点。
##
## 配置文件的结构:
##   monsters  每种怪物一份字典(字段见下)。想加一种怪物: 往 monsters 里加一份;
##             画面另做一个场景(根节点带 Monster 脚本, 里面是影子 / 动画 / 包围盒), scene 不写时用 res://scenes/<id>.tscn
##
##   id, name         name 写英文: 英文原文就是翻译键, 别的语言写在 data/i18n/monsters.csv(见 I18n), 显示的时候才翻译
##   scene            可选: 画面用的场景; 不写是 res://scenes/<id>.tscn
##   ally             可选, true = 这种怪是召唤物: 站在人物这边替人物打, 由技能的 summon 段召出来(data/skills.json, 见 SkillDB / Summon)。
##                    这样的怪不刷在地牢里(地牢的刷怪表里写了报错), 不用写 cost, 场景的根节点带 Summon 脚本
##   hp               1 级时的生命(>= 1)。进了地牢再按地牢的等级和难度加强(见 Room._scale_monster)
##   cost             怪物值(>= 1 的整数): 这种怪占房间多少怪物值。房间的怪物值 = 每个单元的怪物值(地牢的 monster_budget, 不写 100)
##                    x 房间的单元数, 一个房间里刷几只按它算(见 GameData.DungeonDef.roll_room); 越强的怪占得越多。
##                    召唤物(ally)用不上, 可以不写
##   hp_bars          可选: 生命条分几层(>= 1 的整数), 不写是 1。生命很多的大怪一条画不下, 分成几层、一层一种颜色, 上面几层先掉
##                    (画法见 MonsterTag / HUD 的大血条, 每一层填了多少见 Monster.hp_row_fill)
##   move_speed       可选: 移动速度(像素 / 秒, >= 0), 不写是 0(站着不动)
##   armor            可选, true = 一直霸体: 被打中照样掉血, 但动作不停(不硬直、不击退、不击飞, 见 Entity.has_super_armor)。不写是 false
##   footprint        可选: 脚底占地 [宽, 纵深](都要 > 0), 只用于地形卡位; 不写是 [24, 12]
##   attack           可选, 不写 = 这种怪不会攻击:
##       anim             可选: 用哪个动画, 不写是 attack(场景里要有它, 还有 idle / move / hurt / dead / down / get_up)
##       duration         可选: 整个动作多长(秒, > 0), 不写是 0.4
##       active_from / active_to  可选: 判定生效的起止时间(秒, 从动作开始算), 0 <= from < to <= duration; 不写是 0.1 / 0.2
##       box              判定框, 必填: [向前距离, 离地高度, 向前长度, 高度](后两个 > 0), 和技能的判定框一个意思(见 AttackDef.box)
##       damage           可选: 伤害(100 攻击力时的整数, >= 0), 不写是 10
##       knockback / launch / down / hitstop / stun / lunge   可选(>= 0), 不写取 AttackDef 的默认值(down 不写是 0: 击飞的落地后按默认时间倒地,
##                                    不击飞只写 down = 当场放倒, 见 AttackDef.down_time)
##       armor            可选, true = 出这一招的时候霸体(挥到一半挨打不丢动作); 不写是 false
##   attack_range     可选: 与玩家同格且横向距离小于它时出手, 不写是 60
##   aggro_range      可选: 玩家横向距离小于它时追击, 不写是 420
##   attack_cooldown  可选: 两次攻击之间的间隔(秒, >= 0), 不写是 1.2
##   crit / hit / evasion   可选: 暴击率 / 命中率 / 回避率(%), 都不写是 0。怪物的暴击率物理 / 魔法共用, 暴击伤害是配置里的基数
##                    (character.json 的 combat.crit.damage)。命中 / 回避怎么算见 Entity.hit_chance; 怪打人物不吃等级压制
##   scale            可选: 画面放大几倍(> 0)
##   tint             可选: 画面染成什么颜色(#rrggbb)。同一种怪的大号变色版(比如 Boss)不用另做场景
##   drop_table       可选: 掉落表的 id(data/drops.json 里 monsters 的 id); 不写 = 不掉东西
##   exp_table        可选: 经验表的 id(data/character.json 里 monsters 的 id); 不写 = 不给经验
##
## 哪个地牢刷哪种怪不在这里: 在地牢自己的配置里(data/world.json 的 monsters / boss / boss_minions, 见 WorldDB)。
## 生成怪物用 spawn(id); 不要直接实例化场景, 场景里只有画面, 没有数值。
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

## 怪物条目里可以写的字段
const KEYS := ["id", "name", "scene", "ally", "hp", "cost", "hp_bars", "move_speed", "armor", "footprint", "attack", "attack_range", "aggro_range", "attack_cooldown", "crit", "hit", "evasion", "scale", "tint", "drop_table", "exp_table"]
## attack 里可以写的字段(怪物的攻击只有一段判定, 技能用的多段 / 特效那些不开放)
const ATTACK_KEYS := ["anim", "duration", "active_from", "active_to", "box", "damage", "knockback", "launch", "down", "hitstop", "stun", "lunge", "armor"]
## 场景里要有的动画: 站 / 走, 受击 / 死亡 / 倒地 / 起身(Entity 进对应的状态时播); 攻击用的动画看 attack.anim
const IDLE_ANIM := "idle"
const MOVE_ANIM := "move"
const HURT_ANIMS := ["hurt", "dead", "down", "get_up"]
const DEFAULT_ATTACK_ANIM := "attack"
## 不写 footprint 时的占地(Entity 的默认值)
const DEFAULT_FOOTPRINT := Vector2(24, 12)
const PATH := "res://data/monsters.json"

static var _monsters: Dictionary = {}   ## id -> MonsterDef(顺序 = 配置里的顺序)
## 读取时发现的配置错误
static var errors: PackedStringArray = []
static var _loaded := false

## 第一次用到的时候读配置; 读过了就什么都不做
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	# 掉落表 / 经验表的 id 要对着那两份配置校验
	DropDB.ensure_loaded()
	CharacterDB.ensure_loaded()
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
		push_warning("MonsterDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_monsters.clear()
	errors = PackedStringArray()
	_loaded = false

# ---------------------------------------------------------------- 校验用的小工具
static func _pretty(x: float) -> String:
	return str(int(x)) if x == floorf(x) else str(x)

## v 是不是一个数(min_value 是 -INF 时), 或者 >= min_value 的数; 不是就记一条错误并返回 fallback
static func _number(v, where: String, min_value: float, fallback: float) -> float:
	if v is bool or not (v is int or v is float) or not is_finite(float(v)) or float(v) < min_value:
		_fail("%s 要是一个%s数: '%s'" % [where, "" if min_value == -INF else " >= %s 的" % _pretty(min_value), str(v)])
		return fallback
	return float(v)

## v 是不是一个 >= min_value 的整数; 不是就记一条错误并返回 fallback
static func _whole(v, where: String, min_value: int, fallback: int) -> int:
	if ItemDB.whole_number(v, min_value):
		return int(v)
	_fail("%s 要是一个 >= %d 的整数: '%s'" % [where, min_value, str(v)])
	return fallback

static func _positive(v: float, where: String) -> void:
	if v <= 0.0:
		_fail("%s 要 > 0: '%s'" % [where, _pretty(v)])

## v 是不是 true / false; 别的就记一条错误并返回 false
static func _flag(v, where: String) -> bool:
	if v is bool:
		return v
	_fail("%s 只能是 true / false: '%s'" % [where, str(v)])
	return false

## 字典里有没有不认识的键(拼错字段名时不会被悄悄忽略)
static func _check_keys(raw: Dictionary, allowed: Array, where: String) -> void:
	for k in raw:
		if not allowed.has(k):
			_fail("%s 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(allowed)])

## data[key] 必须是一个数组, 否则记一条错误并返回空数组
static func _list(data: Dictionary, key: String) -> Array:
	var v = data.get(key)
	if not (v is Array):
		_fail("缺少 %s(应该是一个数组)" % key)
		return []
	return v

## [x, y] -> Vector2: 两项都要是 > 0 的数; 不是就记一条错误并返回 fallback
static func _size(v, where: String, fallback: Vector2) -> Vector2:
	if v is Array and v.size() == 2 and _is_positive(v[0]) and _is_positive(v[1]):
		return Vector2(float(v[0]), float(v[1]))
	_fail("%s 要是 [x, y], 两个都是 > 0 的数: '%s'" % [where, str(v)])
	return fallback

static func _is_positive(v) -> bool:
	return not (v is bool) and (v is int or v is float) and is_finite(float(v)) and float(v) > 0.0

## "#rrggbb" -> Color; 写的不像颜色就记一条错误并返回 fallback
static func _color(v, where: String, fallback: Color) -> Color:
	if v is String and Color.html_is_valid(v):
		return Color(v)
	_fail("%s 要是一个颜色(#rrggbb): '%s'" % [where, str(v)])
	return fallback

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	_check_keys(data, ["monsters"], "配置文件")
	_monsters.clear()
	for v in _list(data, "monsters"):
		if v is Dictionary:
			_parse_monster(v)
		else:
			_fail("monsters 里的一项不是一个对象: %s" % str(v))
	if _monsters.is_empty():
		_fail("monsters 里一种怪物都没有")

## 读完一种怪物; 没有 id / name、id 重复时不收(后面的字段没法校验)。
## 别的写坏的值换成能用的, 这一种怪物照样收下(游戏还能跑; 错误已经记下了)
static func _parse_monster(raw: Dictionary) -> void:
	var def := MonsterDef.new()
	def.id = str(raw.get("id", ""))
	var where := "怪物 '%s'" % (def.id if def.id != "" else str(raw))
	_check_keys(raw, KEYS, where)
	def.display_name = str(raw.get("name", ""))
	if def.id == "" or def.display_name == "":
		_fail("%s: 要有 id 和 name" % where)
		return
	if _monsters.has(def.id):
		_fail("%s: id 重复了" % where)
		return
	def.scene = str(raw.get("scene", "res://scenes/%s.tscn" % def.id))
	def.ally = _flag(raw.get("ally", false), "%s 的 ally" % where)
	if ItemDB.whole_number(raw.get("hp"), 1):
		def.hp = int(raw["hp"])
	else:
		_fail("%s: 怪物要有 hp(1 级时的生命, 至少是 1): '%s'" % [where, str(raw.get("hp"))])
		def.hp = 1
	if ItemDB.whole_number(raw.get("cost"), 1):
		def.cost = int(raw["cost"])
	elif def.ally:
		def.cost = 1   # 召唤物不刷在房间里, 怪物值用不上
	else:
		_fail("%s: 怪物要有 cost(怪物值, 至少是 1 的整数): '%s'" % [where, str(raw.get("cost"))])
		def.cost = 1
	def.hp_bars = _whole(raw.get("hp_bars", 1), "%s 的 hp_bars" % where, 1, 1)
	def.move_speed = _number(raw.get("move_speed", 0.0), "%s 的 move_speed" % where, 0.0, 0.0)
	def.super_armor = _flag(raw.get("armor", false), "%s 的 armor" % where)
	def.footprint = _size(raw.get("footprint", [DEFAULT_FOOTPRINT.x, DEFAULT_FOOTPRINT.y]), "%s 的 footprint" % where, DEFAULT_FOOTPRINT)
	if raw.has("attack"):
		def.attack = _parse_attack(raw["attack"], where)
	def.attack_range = _number(raw.get("attack_range", def.attack_range), "%s 的 attack_range" % where, 0.0, def.attack_range)
	def.aggro_range = _number(raw.get("aggro_range", def.aggro_range), "%s 的 aggro_range" % where, 0.0, def.aggro_range)
	def.attack_cooldown = _number(raw.get("attack_cooldown", def.attack_cooldown), "%s 的 attack_cooldown" % where, 0.0, def.attack_cooldown)
	def.crit = _number(raw.get("crit", 0.0), "%s 的 crit(暴击率)" % where, 0.0, 0.0)
	def.accuracy = _number(raw.get("hit", 0.0), "%s 的 hit(命中率)" % where, 0.0, 0.0)
	def.evasion = _number(raw.get("evasion", 0.0), "%s 的 evasion(回避率)" % where, 0.0, 0.0)
	def.scale = _number(raw.get("scale", 1.0), "%s 的 scale" % where, -INF, 1.0)
	_positive(def.scale, "%s 的 scale" % where)
	if def.scale <= 0.0:
		def.scale = 1.0
	def.tint = _color(raw.get("tint", "#ffffff"), "%s 的 tint" % where, Color.WHITE)
	def.drop_table = str(raw.get("drop_table", ""))
	if def.drop_table != "" and not DropDB.has_table(def.drop_table):
		_fail("%s: 没有掉落表 '%s'" % [where, def.drop_table])
	def.exp_table = str(raw.get("exp_table", ""))
	if def.exp_table != "" and not CharacterDB.has_monster(def.exp_table):
		_fail("%s: 没有经验表 '%s'" % [where, def.exp_table])
	_check_scene(def)
	_monsters[def.id] = def

## 怪物的攻击(只有一段判定)。写坏了的值换成能用的: 判定窗口空了就只播动作、不出判定
static func _parse_attack(v, where: String) -> AttackDef:
	var label := "%s 的 attack" % where
	if not (v is Dictionary):
		_fail("%s 不是一个对象: '%s'" % [label, str(v)])
		return null
	_check_keys(v, ATTACK_KEYS, label)
	# 默认值都取 AttackDef 自己的, 不在这里另抄一份
	var a := AttackDef.new()
	a.anim = str(v.get("anim", DEFAULT_ATTACK_ANIM))
	a.duration = _number(v.get("duration", a.duration), "%s 的 duration" % label, -INF, a.duration)
	_positive(a.duration, "%s 的 duration" % label)
	if a.duration <= 0.0:
		a.duration = 0.4
	a.active_from = _number(v.get("active_from", a.active_from), "%s 的 active_from" % label, 0.0, a.active_from)
	a.active_to = _number(v.get("active_to", a.active_to), "%s 的 active_to" % label, 0.0, a.active_to)
	if a.active_to <= a.active_from:
		_fail("%s: active_to 要大于 active_from(判定的起止时间)" % label)
		a.active_to = a.active_from
	elif a.active_to > a.duration:
		# 动作播完攻击就结束了, 判定不能比动作还长
		_fail("%s: active_to(%.2f) 超过了动作的时长 duration(%.2f)" % [label, a.active_to, a.duration])
		a.active_to = a.duration
	var b = v.get("box", [])
	var box_ok: bool = b is Array and b.size() == 4
	if box_ok:
		for k in 4:
			box_ok = box_ok and not (b[k] is bool) and (b[k] is int or b[k] is float) and is_finite(float(b[k]))
	if not box_ok:
		# 判定框必须写: 默认的那个人物挥砍的大框套在怪物身上多半不对
		_fail("%s 的 box 要是 [向前距离, 离地高度, 向前长度, 高度] 四个数: '%s'" % [label, str(b)])
	elif float(b[2]) <= 0.0 or float(b[3]) <= 0.0:
		_fail("%s 的 box: 向前长度和高度要 > 0: %s" % [label, str(b)])
	else:
		a.box = Rect2(float(b[0]), float(b[1]), float(b[2]), float(b[3]))
	a.damage = _whole(v.get("damage", a.damage), "%s 的 damage" % label, 0, a.damage)
	for key in ["knockback", "launch", "down", "hitstop", "stun", "lunge"]:
		a.set(key, _number(v.get(key, a.get(key)), "%s 的 %s" % [label, key], 0.0, float(a.get(key))))
	a.super_armor = _flag(v.get("armor", false), "%s 的 armor" % label)
	return a

## 场景读得出来、根节点带 Monster 脚本, 并且有 idle / move、受击 / 死亡 / 倒地 / 起身 和攻击用的动画。
## 读一次场景而已: 实例化一个看一眼就释放, 不加进场景树
static func _check_scene(def: MonsterDef) -> void:
	if not ResourceLoader.exists(def.scene):
		_fail("怪物 '%s': 场景不存在: '%s'" % [def.id, def.scene])
		return
	var packed = load(def.scene)
	if not (packed is PackedScene):
		_fail("怪物 '%s': %s 不是一个场景" % [def.id, def.scene])
		return
	var node := (packed as PackedScene).instantiate()
	if not (node is Monster):
		_fail("怪物 '%s': 场景 %s 的根节点要带 Monster 脚本" % [def.id, def.scene])
	elif def.ally and not (node is Summon):
		_fail("怪物 '%s': 召唤物(ally)的场景 %s 的根节点要带 Summon 脚本(替人物打的才是召唤物)" % [def.id, def.scene])
	else:
		var anim := node.get_node_or_null("Visual/Anim") as AnimatedSprite2D
		if anim != null and anim.sprite_frames != null:
			for animation in [IDLE_ANIM, MOVE_ANIM] + HURT_ANIMS + [def.attack.anim if def.attack != null else DEFAULT_ATTACK_ANIM]:
				if not anim.sprite_frames.has_animation(animation):
					_fail("怪物 '%s': 场景 %s 里没有 '%s' 这个动画" % [def.id, def.scene, animation])
	node.free()

# ---------------------------------------------------------------- 查询
## 按 id 找怪物; 没有返回 null
static func monster(id: String) -> MonsterDef:
	ensure_loaded()
	return _monsters.get(id)

static func has(id: String) -> bool:
	ensure_loaded()
	return _monsters.has(id)

## 全部怪物的 id(配置里的顺序)
static func ids() -> Array:
	ensure_loaded()
	return _monsters.keys()

## 生成一只 id 这种怪: 按 scene 实例化, 再把表里的数据套上去(Monster.apply_def)。
## 是 1 级的数值, 地牢里由 Room 按等级和难度加强。没有这种怪、场景不对时记一条警告并返回 null
static func spawn(id: String) -> Monster:
	ensure_loaded()
	var def: MonsterDef = _monsters.get(id)
	if def == null:
		push_warning("MonsterDB: 怪物表里没有 '%s'" % id)
		return null
	if not ResourceLoader.exists(def.scene):
		push_warning("MonsterDB: 怪物 '%s' 的场景不存在: %s" % [id, def.scene])
		return null
	var node = load(def.scene).instantiate()
	if not (node is Monster):
		push_warning("MonsterDB: 怪物 '%s' 的场景 %s 的根节点要带 Monster 脚本" % [id, def.scene])
		node.free()
		return null
	var m := node as Monster
	m.apply_def(def)
	return m
