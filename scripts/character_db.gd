class_name CharacterDB
extends RefCounted
## 人物成长的配置(data/character.json)的读取、校验和查询。只放数据, 不依赖场景节点。
##
## 配置文件的结构:
##   max_level              等级上限(>= 1)
##   exp.to_next            经验表: 第 i 项是从 i+1 级升到 i+2 级要的经验(>= 1), 一共 max_level - 1 项
##   exp.gap                怪物等级比人物低多少开始少给经验: {"free": 低这么多级以内给全额,
##                          "per_level": 再每低一级少几成(0 ~ 1), "floor": 最低给几成(0 ~ 1)}
##   level_up               {"sp": 每升一级给多少 SP, "restore": 升级时 HP / MP 回不回满}
##   stats                  人物的基础属性: {键: {"base": 1 级的值, "per_level": 每升一级加多少}}, 键见 STATS
##   mp_regen               每秒回多少 MP
##   divisors               换算公式里的除数: 换算出来的那一项 x (1 + 属性 / 除数), 键见 DERIVED
##   monsters               每种怪的经验 [{id, exp}]: 怪物表(data/monsters.json)里怪物的 exp_table 填的就是它(1 级时的经验)
##   monster_exp_per_level  怪物每高一级, 经验多几成
##
## 能力的算法(见 Player._refresh_stats):
##   四维 = 基础属性(按等级) + 装备 / 被动 / 增益的加成
##   物理攻击 = (基础攻击 + atk) x (1 + 力量 / 除数)       魔法攻击 = (基础魔法攻击 + matk) x (1 + 智力 / 除数)
##   HP MAX   = (基础 HP + hp) x (1 + 体力 / 除数)         MP MAX   = (基础 MP + mp) x (1 + 精神 / 除数)
##   物理防御 = def x (1 + 体力 / 除数)                    魔法防御 = mdef x (1 + 精神 / 除数)
##
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

## 人物的基础属性(配置里 stats 的键): 成长 / 界面 / 四维的加成都用这一套写法。
## 四维的加成和装备属性用同一个键(ItemDB.STAT_INFO)
const STATS := ["hp", "mp", "attack", "magic_attack", "str", "int", "vit", "spi"]
## 换算出来的几项 -> 它跟着哪个属性涨(力量 -> 物理攻击, 体力 -> HP MAX 和物理防御 ...)
const DERIVED := {
	"attack": "str",
	"magic_attack": "int",
	"hp": "vit",
	"mp": "spi",
	"defense": "vit",
	"magic_defense": "spi",
}
## 除数的兜底值: 配置里缺了 / 写坏了用它
const DEFAULT_DIVISOR := 250.0
const PATH := "res://data/character.json"

static var _max_level := 1
## 经验表: 第 i 项 = 从 i+1 级升到 i+2 级要的经验
static var _exp_table: PackedInt32Array = []
static var _gap_free := 0
static var _gap_per_level := 0.0
static var _gap_floor := 0.0
static var _level_sp := 0
static var _level_restore := true
## STATS 里的键 -> {"base": 1 级的值, "per_level": 每升一级加多少}
static var _stats: Dictionary = {}
static var _mp_regen := 0.0
## DERIVED 里的键 -> 除数
static var _divisors: Dictionary = {}
## 怪物经验表的 id -> 1 级时的经验
static var _monsters: Dictionary = {}
static var _monster_exp_per_level := 0.0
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
		return
	var data = JSON.parse_string(f.get_as_text())
	if not (data is Dictionary):
		_fail("%s 不是一个 JSON 对象" % PATH)
		return
	_parse(data)
	for e in errors:
		push_warning("CharacterDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_max_level = 1
	_exp_table = PackedInt32Array()
	_gap_free = 0
	_gap_per_level = 0.0
	_gap_floor = 0.0
	_level_sp = 0
	_level_restore = true
	_stats.clear()
	_mp_regen = 0.0
	_divisors.clear()
	_monsters.clear()
	_monster_exp_per_level = 0.0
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

## v 是不是 0 ~ 1 之间的数; 不是就记一条错误并返回 fallback
static func _fraction(v, where: String, fallback: float) -> float:
	if v is bool or not (v is int or v is float) or not is_finite(float(v)) or float(v) < 0.0 or float(v) > 1.0:
		_fail("%s 要是 0 ~ 1 的数: '%s'" % [where, str(v)])
		return fallback
	return float(v)

## v 是不是一个 >= min_value 的整数; 不是就记一条错误并返回 fallback
static func _whole(v, where: String, min_value: int, fallback: int) -> int:
	if ItemDB.whole_number(v, min_value):
		return int(v)
	_fail("%s 要是一个 >= %d 的整数: '%s'" % [where, min_value, str(v)])
	return fallback

## 字典里有没有不认识的键(拼错字段名时不会被悄悄忽略)
static func _check_keys(raw: Dictionary, allowed: Array, where: String) -> void:
	for k in raw:
		if not allowed.has(k):
			_fail("%s 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(allowed)])

## 某一块配置是不是一个对象; 不是就记一条错误并返回空字典
static func _block(data: Dictionary, key: String) -> Dictionary:
	var v = data.get(key, {})
	if not (v is Dictionary):
		_fail("缺少 %s(应该是一个对象)" % key)
		return {}
	return v

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	_check_keys(data, ["max_level", "exp", "level_up", "stats", "mp_regen", "divisors", "monsters", "monster_exp_per_level"], "配置文件")
	_max_level = _whole(data.get("max_level", 1), "max_level", 1, 1)

	var exp := _block(data, "exp")
	_check_keys(exp, ["to_next", "gap"], "exp")
	var table = exp.get("to_next", [])
	if not (table is Array):
		_fail("缺少 exp.to_next(经验表, 应该是一个数组)")
		table = []
	_exp_table = PackedInt32Array()
	for i in table.size():
		if ItemDB.whole_number(table[i], 1):
			_exp_table.append(int(table[i]))
		else:
			_fail("exp.to_next[%d] 要是一个 >= 1 的整数: '%s'" % [i, str(table[i])])
			_exp_table.append(1)
	if _exp_table.size() != _max_level - 1:
		_fail("exp.to_next 要有 max_level - 1 = %d 项(现在 %d 项): 第 i 项是从 i+1 级升到 i+2 级要的经验" % [_max_level - 1, _exp_table.size()])
		# 多出来的截掉; 不够的补上最后一项的值, 升级才走得下去
		while _exp_table.size() > _max_level - 1:
			_exp_table.remove_at(_exp_table.size() - 1)
		while _exp_table.size() < _max_level - 1:
			_exp_table.append(_exp_table[_exp_table.size() - 1] if not _exp_table.is_empty() else 1)
	var gap := _block(exp, "gap")
	_check_keys(gap, ["free", "per_level", "floor"], "exp.gap")
	_gap_free = _whole(gap.get("free", 0), "exp.gap.free", 0, 0)
	_gap_per_level = _fraction(gap.get("per_level", 0.0), "exp.gap.per_level", 0.0)
	_gap_floor = _fraction(gap.get("floor", 1.0), "exp.gap.floor", 1.0)

	var level_up := _block(data, "level_up")
	_check_keys(level_up, ["sp", "restore"], "level_up")
	_level_sp = _whole(level_up.get("sp", 0), "level_up.sp", 0, 0)
	var restore = level_up.get("restore", true)
	if restore is bool:
		_level_restore = restore
	else:
		_fail("level_up.restore 只能是 true / false: '%s'" % str(restore))

	_stats.clear()
	var stats := _block(data, "stats")
	_check_keys(stats, STATS, "stats")
	for key in STATS:
		var raw = stats.get(key, {})
		if not (raw is Dictionary):
			if stats.has(key):
				_fail("stats.%s 不是一个对象: '%s'" % [key, str(raw)])
			raw = {}
		_check_keys(raw, ["base", "per_level"], "stats.%s" % key)
		_stats[key] = {
			"base": _number(raw.get("base", 0.0), "stats.%s.base" % key, 0.0, 0.0),
			"per_level": _number(raw.get("per_level", 0.0), "stats.%s.per_level" % key, 0.0, 0.0),
		}
	# 人物的攻击力和 HP MAX 不能是 0
	if float(_stats["attack"]["base"]) + float(_stats["attack"]["per_level"]) <= 0.0:
		_fail("stats.attack 的 base 和 per_level 不能都是 0(人物得有攻击力)")
	if float(_stats["hp"]["base"]) + float(_stats["hp"]["per_level"]) <= 0.0:
		_fail("stats.hp 的 base 和 per_level 不能都是 0(人物得有 HP)")
	_mp_regen = _number(data.get("mp_regen", 0.0), "mp_regen", 0.0, 0.0)

	_divisors.clear()
	var divisors := _block(data, "divisors")
	_check_keys(divisors, DERIVED.keys(), "divisors")
	for key in DERIVED:
		var d := _number(divisors.get(key, DEFAULT_DIVISOR), "divisors.%s" % key, -INF, DEFAULT_DIVISOR)
		if d <= 0.0:
			_fail("divisors.%s 要 > 0: '%s'" % [key, str(divisors.get(key))])
			d = DEFAULT_DIVISOR
		_divisors[key] = d

	_monsters.clear()
	var monsters = data.get("monsters", [])
	if not (monsters is Array):
		_fail("缺少 monsters(怪物的经验, 应该是一个数组)")
		monsters = []
	for v in monsters:
		if not (v is Dictionary):
			_fail("monsters 里的一项不是一个对象: %s" % str(v))
			continue
		_check_keys(v, ["id", "exp"], "monsters 里的一项")
		var id := str(v.get("id", ""))
		var where := "怪物经验表 '%s'" % (id if id != "" else str(v))
		if id == "":
			_fail("%s: 要有 id" % where)
			continue
		if _monsters.has(id):
			_fail("%s: id 重复了" % where)
			continue
		_monsters[id] = _number(v.get("exp", 0.0), "%s 的 exp" % where, 0.0, 0.0)
	_monster_exp_per_level = _number(data.get("monster_exp_per_level", 0.0), "monster_exp_per_level", 0.0, 0.0)

# ---------------------------------------------------------------- 查询
## 等级上限
static func max_level() -> int:
	ensure_loaded()
	return _max_level

## 从 level 级升到 level+1 级要多少经验; 已经是最高级(或超出)时是 0
static func exp_to_next(level: int) -> int:
	ensure_loaded()
	if level < 1 or level > _exp_table.size():
		return 0
	return _exp_table[level - 1]

## 等级 level 时某一项基础属性的值(STATS 里的键): 1 级是 base, 每升一级加 per_level, 四舍五入到整数
static func base_stat(key: String, level: int) -> int:
	ensure_loaded()
	var g: Dictionary = _stats.get(key, {"base": 0.0, "per_level": 0.0})
	return roundi(float(g["base"]) + float(g["per_level"]) * float(maxi(level, 1) - 1))

## 每升一级给多少 SP
static func sp_per_level() -> int:
	ensure_loaded()
	return _level_sp

## 升级的时候 HP / MP 回不回满
static func restores_on_level_up() -> bool:
	ensure_loaded()
	return _level_restore

## 每秒回多少 MP
static func mp_regen() -> float:
	ensure_loaded()
	return _mp_regen

## 换算公式里的除数(DERIVED 里的键)
static func divisor(key: String) -> float:
	ensure_loaded()
	return float(_divisors.get(key, DEFAULT_DIVISOR))

## 换算: value x (1 + attribute / 除数), 四舍五入。key 是 DERIVED 里的键(它跟着哪个属性涨见 DERIVED)
static func scaled(value: float, attribute: float, key: String) -> int:
	return roundi(value * (1.0 + attribute / divisor(key)))

## 怪物等级比人物低 gap 级时, 经验打几折
static func exp_factor(gap: int) -> float:
	ensure_loaded()
	if gap <= _gap_free:
		return 1.0
	return maxf(_gap_floor, 1.0 - _gap_per_level * float(gap - _gap_free))

## 怪物经验表 table_id 的怪在 monster_level 级时, 打死它的人(player_level 级)得多少经验。
## 没有这张表的怪不给经验
static func monster_exp(table_id: String, monster_level: int, player_level: int) -> int:
	ensure_loaded()
	if not _monsters.has(table_id):
		return 0
	var value := float(_monsters[table_id]) * (1.0 + _monster_exp_per_level * float(maxi(monster_level, 1) - 1))
	return roundi(value * exp_factor(player_level - monster_level))

static func has_monster(table_id: String) -> bool:
	ensure_loaded()
	return _monsters.has(table_id)
