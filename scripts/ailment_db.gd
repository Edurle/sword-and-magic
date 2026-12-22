class_name AilmentDB
extends RefCounted
## 异常状态的种类表(data/ailments.json)的读取、校验和查询, 外加异常状态的全游戏规则: 发动几率、控制类的持续时间、
## 持续伤害每一跳的伤害。只放数据, 不依赖场景节点。什么时候掷几率、怎么挂在目标身上在 Entity.apply_ailment;
## 打中了之后的结算在 BattleSpace._resolve
##
## 配置文件的结构:
##   interval    可选: 持续伤害每隔几秒跳一下(秒, > 0), 不写是 0.5
##   ailments    每种异常状态一份字典(字段见 AilmentDef):
##     id        种类的 id(技能 / 怪物表判定段的 ailment.kind 指过来)
##     name      英文名(翻译键)
##     type      dot(持续伤害)/ stun(眩晕)/ freeze(冰冻)/ root(束缚)/ slow(减速类, 任务 66: 挂着的时候按 stats 减属性——霜冻)/
##               sleep(睡眠)/ petrify(石化)/ confuse(混乱)/ blind(失明)/ curse(诅咒)/ armor_break(破甲)(后六种是任务 83, 行为见 AilmentDef.Type)
##     magic     可选, true = 持续伤害的每秒伤害按施放者的魔法攻击力算; 不写 = 物理攻击力
##     color     可选, #rrggbb: 状态图标 / 飘字 / 身上染色的颜色; 不写是白色
##     stats     slow / curse 必填, petrify / blind 可选(别的类型不能写): {属性键(ItemDB.STAT_INFO): 数值}, 一般是负数(-30 的 move_speed = 慢 30%)
##     stack     可选(只有 dot 能写): 最多叠几层(整数, >= 0), 不写 1 = 只有一份、不叠加, 0 = 不限(任务 83: 每一层自己的钟、自己的一跳多少)
##     thaw      可选(只有 dot 能写): 和冰冻的联动——它落在冰冻中的目标身上 / 冰冻落在带着它的目标身上, 冰冻解除、它还没跳的伤害加百分之几
##               一次性结算、两种同时消失(>= 0; 不写 = 没有这条联动; 规则见 Entity._settle_thawed
##     regen     可选(只有 sleep 能写): 挂着的时候怪物每秒回最大生命的百分之几(>= 0; 不写 0)
##     defense   armor_break 必填(别的类型不能写): 防御力(物防 / 魔防)降低百分之几(0 ~ 100)
##
## 判定段上写的那一块(技能的 hits 里、怪物表的 hits 里和普攻的单段简写; 字段见 SPEC_KEYS):
##   {"kind": "burn", "chance": 50, "time": 3, "damage": 6, "level": 1}
##   kind     必填: 这一种异常的 id
##   chance   可选: 发动几率(%), 不写是 100(和 DNF 一样, 不写几率的 = 强制触发)
##   time     必填: 持续几秒(> 0)
##   damage   持续伤害必填(> 0): 每秒掉施放者攻击力的百分之几; 控制类不能写
##   level    可选: 异常等级(>= 0); 不写 = 施放者当时的等级
## 技能里的数值按等级线性(value, 见 SkillDB), 怪物表里是普通的数(MonsterDB)
##
## 规则(和 DNF 一样; 几个数在 character.json 的 combat.ailment, 见 CharacterDB):
##   发动几率 = chance x (1 - 目标的异常抗性 / 200) x (1 + (异常等级 - 目标等级) x 2%), 夹在 0 ~ 100;
##   异抗 >= 200、目标比异常等级高 50 级及以上、怪物表里对这一种绝对免疫(immune)的几率是 0(见 chance)
##   控制类的持续时间 x (1 + 等级差 x 1%)(见 duration)
##   持续伤害: 每秒 = damage% x 施放者当时的攻击力, 每一跳按目标的防御和异抗减免(见 tick_damage), 一共 tick_count 跳;
##   写了 stack 的每一种同时挂几层, 各跳各的(见 Entity.apply_ailment); 写了 thaw 的和冰冻不能共存(见 Entity._settle_thawed
##
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

## 类型的写法(AilmentDef.Type 的顺序) / 一种异常里可以写的字段
const TYPE_IDS := ["dot", "stun", "freeze", "root", "slow", "sleep", "petrify", "confuse", "blind", "curse", "armor_break"]
const KEYS := ["id", "name", "type", "magic", "color", "stats", "stack", "thaw", "regen", "defense"]
## 哪几种类型的异常挂着的时候减属性(stats): 这几种必写; 另外石化 / 失明可以写(不写也行); 别的类型写了报一条、不算
const STATS_REQUIRED: Array[AilmentDef.Type] = [AilmentDef.Type.SLOW, AilmentDef.Type.CURSE]
const STATS_OPTIONAL: Array[AilmentDef.Type] = [AilmentDef.Type.PETRIFY, AilmentDef.Type.BLIND]
## 这几种在"要写 stats"的报错里叫什么
const STATS_LABELS := {AilmentDef.Type.SLOW: "减速类", AilmentDef.Type.CURSE: "诅咒", AilmentDef.Type.PETRIFY: "石化", AilmentDef.Type.BLIND: "失明"}
## 判定段上的 ailment 那一块里可以写的字段
const SPEC_KEYS := ["kind", "chance", "time", "damage", "level"]
## 减益(属性减成, Entity.debuffs)自己的状态图标 / 飘字用的颜色: 减益没有自己的颜色, 都是这一种紫
const DEBUFF_COLOR := Color("c07cf0")
const DEFAULT_INTERVAL := 0.5
## 计时的容差(秒): 每帧减 delta 的浮点误差会让正好 0.5 秒的节拍剩下 1e-17 这样的正数
const EPS := 1e-6
const PATH := "res://data/ailments.json"

static var _ailments: Dictionary = {}   ## id -> AilmentDef(顺序 = 配置里的顺序)
static var _interval := DEFAULT_INTERVAL
## 读取时发现的配置错误
static var errors: PackedStringArray = []
static var _loaded := false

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
		push_warning("AilmentDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_ailments.clear()
	_interval = DEFAULT_INTERVAL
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

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	_check_keys(data, ["interval", "ailments"], "配置文件")
	_ailments.clear()
	_interval = _number(data.get("interval", DEFAULT_INTERVAL), "interval", -INF, DEFAULT_INTERVAL)
	if _interval <= 0.0:
		_fail("interval 要 > 0(持续伤害每隔几秒跳一下): '%s'" % str(data.get("interval")))
		_interval = DEFAULT_INTERVAL
	var list = data.get("ailments", [])
	if not (list is Array):
		_fail("缺少 ailments(异常状态, 应该是一个数组)")
		list = []
	for v in list:
		if v is Dictionary:
			_parse_ailment(v)
		else:
			_fail("ailments 里的一项不是一个对象: %s" % str(v))
	if _ailments.is_empty():
		_fail("ailments 里一种异常状态都没有")

## 读完一种异常状态; 没有 id / name、id 重复、type 不对时不收。
## 别的写坏的值换成能用的(魔法攻击力换成物理、颜色换成白色)
static func _parse_ailment(raw: Dictionary) -> void:
	var def := AilmentDef.new()
	def.id = str(raw.get("id", ""))
	var where := "异常状态 '%s'" % (def.id if def.id != "" else str(raw))
	_check_keys(raw, KEYS, where)
	def.display_name = str(raw.get("name", ""))
	if def.id == "" or def.display_name == "":
		_fail("%s: 要有 id 和 name" % where)
		return
	if _ailments.has(def.id):
		_fail("%s: id 重复了" % where)
		return
	var t := TYPE_IDS.find(str(raw.get("type", "")))
	if t < 0:
		_fail("%s: type 只能是 %s: '%s'" % [where, str(TYPE_IDS), str(raw.get("type"))])
		t = 0
	def.type = t as AilmentDef.Type
	def.magic = _flag(raw.get("magic", false), "%s 的 magic" % where)
	var hex := str(raw.get("color", "#ffffff"))
	if Color.html_is_valid(hex):
		def.color = Color(hex)
	else:
		_fail("%s 的 color 不是 #rrggbb: '%s'" % [where, hex])
	# 挂着的时候减属性: 减速类(任务 66) / 诅咒必写 stats、石化 / 失明可选(任务 83), 键要是属性键; 别的类型写了报一条、不算
	if STATS_REQUIRED.has(def.type) or (STATS_OPTIONAL.has(def.type) and raw.has("stats")):
		var stats = raw.get("stats", null)
		if not (stats is Dictionary) or (stats as Dictionary).is_empty():
			_fail("%s: %s(type %s)的异常要写 stats(挂着的时候减哪些属性, 键见 ItemDB.STAT_INFO): '%s'" % [where, STATS_LABELS[def.type], TYPE_IDS[def.type], str(stats)])
		else:
			for key in stats:
				var v = stats[key]
				if not ItemDB.STAT_INFO.has(key):
					_fail("%s 的 stats 里有不认识的属性 '%s'(可以用的是 %s)" % [where, str(key), str(ItemDB.STAT_INFO.keys())])
				elif v is bool or not (v is int or v is float) or not is_finite(float(v)):
					_fail("%s 的 stats.%s 要是一个数: '%s'" % [where, str(key), str(v)])
				else:
					def.stats[str(key)] = float(v)
	elif raw.has("stats"):
		_fail("%s: 只有减速类(type slow) / 诅咒(type curse) / 失明(type blind) / 石化(type petrify)的异常才写 stats: '%s'" % [where, str(raw["stats"])])
	# 任务 83: 叠层 / 和冰冻的联动(只有持续伤害能写)、睡眠回血(只有睡眠能写)、破甲减防(必写)。写错了的各报一条、换成能用的
	var count := _number(raw.get("stack", 1), "%s 的 stack" % where, 0.0, 1.0)
	def.stack = int(count)
	if float(def.stack) != count:
		_fail("%s 的 stack 要是一个整数(最多叠几层): '%s'" % [where, str(raw.get("stack"))])
		def.stack = 1
	if raw.has("stack") and def.type != AilmentDef.Type.DOT:
		_fail("%s: 只有持续伤害(type dot)的异常才写 stack(最多叠几层): '%s'" % [where, str(raw["stack"])])
		def.stack = 1
	def.thaw = _number(raw["thaw"], "%s 的 thaw" % where, 0.0, -1.0) if raw.has("thaw") else -1.0
	if raw.has("thaw") and def.type != AilmentDef.Type.DOT:
		_fail("%s: 只有持续伤害(type dot)的异常才写 thaw(和冰冻的联动): '%s'" % [where, str(raw["thaw"])])
		def.thaw = -1.0
	def.regen = _number(raw.get("regen", 0.0), "%s 的 regen" % where, 0.0, 0.0)
	if raw.has("regen") and def.type != AilmentDef.Type.SLEEP:
		_fail("%s: 只有睡眠(type sleep)的异常才写 regen(挂着的时候回血): '%s'" % [where, str(raw["regen"])])
		def.regen = 0.0
	if raw.has("defense"):
		def.defense = _number(raw["defense"], "%s 的 defense" % where, 0.0, 0.0)
		if def.defense > 100.0:
			_fail("%s 的 defense 不能超过 100(防御力按百分比降低): '%s'" % [where, str(raw["defense"])])
			def.defense = 0.0
		if def.type != AilmentDef.Type.ARMOR_BREAK:
			_fail("%s: 只有破甲(type armor_break)的异常才写 defense(防御力降低百分之几): '%s'" % [where, str(raw["defense"])])
			def.defense = 0.0
	elif def.type == AilmentDef.Type.ARMOR_BREAK:
		_fail("%s: 破甲(type armor_break)的异常要写 defense(防御力降低百分之几, 0 ~ 100)" % where)
	_ailments[def.id] = def

## 判定段上的 ailment 那一块(SkillDB / MonsterDB 各自把数值读进来之后)的共同检查, 毛病一条一条记进 problems(它是个数组, 调用方再记进自己
## DB 的 errors 里)。spec: {"kind", "chance", "time", "damage"(持续伤害必有), "level"(可选)}, 值是 Scaled(技能)或者普通的数(怪物表);
## max_rank 是技能的最高级(怪物表是 1)。
## kind 要是表里的一种, 持续伤害类的 damage 在 1 级和最高级都要 > 0, 不然这一块不收(返回 false); 控制类的不扣血, damage 不用写(写了报一条、不算)
static func check_spec(spec: Dictionary, max_rank: int, label: String, problems: Array) -> bool:
	var where := "%s 的 ailment" % label
	var def := ailment(str(spec["kind"]))
	if def == null:
		problems.append("%s: 异常状态 '%s' 在 ailments.json 里不存在(可以用的是 %s)" % [where, str(spec["kind"]), str(ids())])
		return false
	if def.type == AilmentDef.Type.DOT:
		if not spec.has("damage") or _at(spec["damage"], 1) <= 0.0 or _at(spec["damage"], maxi(max_rank, 1)) <= 0.0:
			problems.append("%s: 持续伤害类('%s')的异常要写 damage(每秒掉施放者攻击力的百分之几, 每一级都要 > 0)" % [where, def.id])
			return false
	elif spec.has("damage"):
		problems.append("%s: 控制类('%s')的异常不扣血, 不用写 damage" % [where, def.id])
		spec.erase("damage")
	return true

## spec 里的一个值在 rank 级上是多少(Scaled 按等级算, 普通的数原样)
static func _at(v, rank: int) -> float:
	return (v as SkillDef.Scaled).at(rank) if v is SkillDef.Scaled else float(v)

# ---------------------------------------------------------------- 查询
static func ailment(id: String) -> AilmentDef:
	ensure_loaded()
	return _ailments.get(id)

static func has(id: String) -> bool:
	ensure_loaded()
	return _ailments.has(id)

## 全部异常状态的 id(配置里的顺序)
static func ids() -> Array:
	ensure_loaded()
	return _ailments.keys()

## 持续伤害每隔几秒跳一下
static func interval() -> float:
	ensure_loaded()
	return _interval

## 这一种是不是控制类(眩晕 / 冰冻 / 束缚 / 睡眠 / 石化 / 混乱); 表里没有的是 false
static func controls(kind: String) -> bool:
	var def := ailment(kind)
	return def != null and def.controls()

# ---------------------------------------------------------------- 规则
## 这一次上的异常是几级的: 判定段写了 level 用它(按等级算过的), 不写 = 施放者当时的等级
static func level_of(spec: Dictionary, source_level: int) -> int:
	return int(spec["level"]) if spec.has("level") else source_level

## 发动几率(%): chance x (1 - 目标的异常抗性 / 200) x (1 + (异常等级 - 目标等级) x 2%), 夹在 0 ~ 100。
## 免疫的(怪物表里对这一种绝对免疫)、抗性到了 200、目标比异常等级高出 50 级及以上的都是 0。
## 200 / 每级 2% / 50 级这几个数在 character.json 的 combat.ailment
static func chance(spec: Dictionary, level: int, target_resist: float, target_level: int, immune: bool) -> float:
	var full := CharacterDB.ailment_immune_resist()
	if immune or target_resist >= full or target_level - level >= CharacterDB.ailment_immune_gap():
		return 0.0
	var k := (1.0 - target_resist / full) * (1.0 + float(level - target_level) * CharacterDB.ailment_chance_per_level() / 100.0)
	return clampf(float(spec["chance"]) * k, 0.0, 100.0)

## 掷一次"上不上"(几率见 chance)
static func roll(spec: Dictionary, level: int, target_resist: float, target_level: int, immune: bool) -> bool:
	return randf() * 100.0 < chance(spec, level, target_resist, target_level, immune)

## 这一次上上去持续几秒: 控制类的按等级差放大 / 缩小(每差一级 level_time%), 别的不变
static func duration(spec: Dictionary, level: int, target_level: int) -> float:
	var time := float(spec["time"])
	if not controls(str(spec["kind"])):
		return time
	return maxf(0.0, time * (1.0 + float(level - target_level) * CharacterDB.ailment_time_per_level() / 100.0))

## 持续 time 秒一共跳几下: floor(time / 间隔), 零头不算。任务 83 起解冻的一次性结算按"还剩几跳"算, 也走它(见 Entity._settle_thawed
static func tick_count(time: float) -> int:
	return maxi(0, floori(time / interval() + EPS))

## 持续伤害每一跳掉多少(上的时候算好, 见 Entity.apply_ailment)。damage_pct = 每秒掉攻击力的百分之几,
## power = 施放者当时的攻击力(物理还是魔法的由调用方按 AilmentDef.magic 挑好), guard = 目标的防御(物防和魔防的平均),
## resist = 目标的异常抗性。每秒 = damage% x 攻击力; 每一跳 = 每秒 x 间隔, 按防御走 200 / (200 + 防御) 的曲线,
## 再 x (1 - 异抗 / 200); 至少 1, 每秒算出来是 0 的不跳(0)。
## 目标的伤害减免(任务 79)不在这里乘: 调用的一方拿这个结果再过一遍 Entity.reduce_damage
## ignore = 攻方攻击力里无视防御的那一部分(任务 84, 见 Entity.ignore_attack): 每秒伤害里出自它的那一段不乘防御的减伤, 其余的照旧减; 0 的时候式子不变
static func tick_damage(damage_pct: float, power: float, guard: float, resist: float, ignore := 0.0) -> int:
	var per_sec := roundi(damage_pct * power / 100.0)
	if per_sec <= 0:
		return 0
	var k := maxf(0.0, 1.0 - resist / CharacterDB.ailment_immune_resist())
	if ignore > 0.0:
		var free := mini(per_sec, roundi(damage_pct * ignore / 100.0))
		return maxi(1, roundi((float(per_sec - free) * 200.0 / (200.0 + guard) + float(free)) * interval() * k))
	return maxi(1, roundi(float(per_sec) * interval() * 200.0 / (200.0 + guard) * k))
