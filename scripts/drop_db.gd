class_name DropDB
extends RefCounted
## 怪物掉落的配置(data/drops.json)的读取、校验和掷点。只放数据, 不依赖场景节点。
##
## 配置文件的结构:
##   gear      随机装备的规则(所有怪物共用):
##       chance         掉落表里没写 gear_chance 的怪物, 掉一件随机装备的概率
##       level_window   随机装备的等级和怪物等级最多差几级
##       rarities       各稀有度的权重 [{rarity, weight}], 相对值
##   monsters  每种怪物一张掉落表:
##       {"id": "slime", "gear_chance": 0.1, "gear_rolls": 1, "drops": [{"item": "slime_jelly", "chance": 0.55, "count": [1, 2]}]}
##     id            怪物表(data/monsters.json)里怪物的 drop_table 填的就是它
##     gear_chance   可选, 掉一件随机装备的概率; 不写用 gear.chance
##     gear_rolls    可选, 掷几次随机装备(默认 1); Boss 可以多掷几次
##     drops         固定掉落, 每条各自独立掷一次:
##       item         物品的 id(items.json)
##       chance       概率, 0 ~ 1
##       count        可选, 数量: 一个数, 或者 [最少, 最多]; 不写是 1
##
## 概率一律写 0 ~ 1 的小数。想给一种怪物加掉落: 往 monsters 里加一张表(或者往它的 drops 里加一条),
## 再在怪物表里这种怪的 drop_table 填这张表的 id。
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

## 一种怪物的掉落表
class Table:
	var id := ""
	## 掉一件随机装备的概率(gear_rolls 次里每次各掷一次)
	var gear_chance := 0.0
	var gear_rolls := 1
	## 固定掉落: [{"id": 物品 id, "chance": 概率, "min": 最少几个, "max": 最多几个}]
	var drops: Array[Dictionary] = []

const PATH := "res://data/drops.json"

static var _tables: Dictionary = {}   ## 掉落表的 id -> Table
static var _gear_chance := 0.0
static var _level_window := 0
## 有权重的稀有度, 档位从低到高: [{"rank": 档位, "upto": 到这一档为止的权重累计}]
static var _weighted: Array[Dictionary] = []
static var _weight_total := 0.0
## 读取时发现的配置错误
static var errors: PackedStringArray = []
static var _loaded := false

## 第一次用到的时候读配置; 读过了就什么都不做
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	# 校验要用到物品和稀有度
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
		push_warning("DropDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_tables.clear()
	_gear_chance = 0.0
	_level_window = 0
	_weighted.clear()
	_weight_total = 0.0
	errors = PackedStringArray()
	_loaded = false

# ---------------------------------------------------------------- 读取
## v 是不是 0 ~ 1 的概率; 不是就记一条错误并返回 0
static func _chance(v, where: String) -> float:
	if v is bool or not (v is int or v is float) or not is_finite(float(v)) or float(v) < 0.0 or float(v) > 1.0:
		_fail("%s 要是 0 ~ 1 的概率: '%s'" % [where, str(v)])
		return 0.0
	return float(v)

static func _parse(data: Dictionary) -> void:
	var gear = data.get("gear", {})
	if not (gear is Dictionary):
		_fail("缺少 gear(随机装备的规则, 应该是一个对象)")
		gear = {}
	_gear_chance = _chance(gear.get("chance"), "gear.chance")
	if ItemDB.whole_number(gear.get("level_window"), 0):
		_level_window = int(gear["level_window"])
	else:
		_fail("gear.level_window 要是一个 >= 0 的整数: '%s'" % str(gear.get("level_window")))
	var list = gear.get("rarities", [])
	if not (list is Array):
		_fail("缺少 gear.rarities(各稀有度的权重, 应该是一个数组)")
		list = []
	# 先按档位排好, 再算累计的权重
	var weights := {}
	for v in list:
		if not (v is Dictionary):
			_fail("gear.rarities 里的一项不是一个对象: %s" % str(v))
			continue
		var rid := str(v.get("rarity", ""))
		if not ItemDB.has_rarity(rid):
			_fail("gear.rarities 里没有稀有度 '%s'(可以用的是 %s)" % [rid, str(ItemDB.rarities())])
			continue
		var w = v.get("weight")
		if w is bool or not (w is int or w is float) or not is_finite(float(w)) or float(w) < 0.0:
			_fail("gear.rarities 里 %s 的 weight 要是一个 >= 0 的数: '%s'" % [rid, str(w)])
			continue
		weights[rid] = float(w)
	var ranks: Array[int] = []
	for rid in weights:
		var rank := ItemDB.rarity_rank(rid)
		if not ranks.has(rank):
			ranks.append(rank)
	ranks.sort()
	for rank in ranks:
		var w := 0.0
		for rid in weights:
			if ItemDB.rarity_rank(rid) == rank and float(weights[rid]) > 0.0:
				w += float(weights[rid])
		if w > 0.0:
			_weight_total += w
			_weighted.append({"rank": rank, "upto": _weight_total})
	if _weight_total <= 0.0:
		_fail("gear.rarities 里至少要有一档的 weight 大于 0")

	var monsters = data.get("monsters", [])
	if not (monsters is Array):
		_fail("缺少 monsters(掉落表, 应该是一个数组)")
		monsters = []
	for v in monsters:
		if v is Dictionary:
			_parse_table(v)
		else:
			_fail("monsters 里的一项不是一个对象: %s" % str(v))

static func _parse_table(raw: Dictionary) -> void:
	var t := Table.new()
	t.id = str(raw.get("id", ""))
	var where := "掉落表 '%s'" % (t.id if t.id != "" else str(raw))
	if t.id == "":
		_fail("%s: 要有 id" % where)
		return
	if _tables.has(t.id):
		_fail("%s: id 重复了" % where)
		return
	t.gear_chance = _chance(raw.get("gear_chance", _gear_chance), "%s 的 gear_chance" % where)
	if ItemDB.whole_number(raw.get("gear_rolls", 1), 1):
		t.gear_rolls = int(raw.get("gear_rolls", 1))
	else:
		_fail("%s 的 gear_rolls 要是一个 >= 1 的整数: '%s'" % [where, str(raw.get("gear_rolls"))])
	var drops = raw.get("drops", [])
	if not (drops is Array):
		_fail("%s: drops 不是一个数组" % where)
		drops = []
	for e in drops:
		_parse_drop(t, e, where)
	_tables[t.id] = t

static func _parse_drop(t: Table, e, where: String) -> void:
	if not (e is Dictionary):
		_fail("%s: drops 里的一项不是一个对象: %s" % [where, str(e)])
		return
	var id := str(e.get("item", ""))
	var label := "%s 的 drops[%s]" % [where, id]
	var def := ItemDB.item(id) if ItemDB.has(id) else null
	if def == null:
		_fail("%s: 引用了不存在的道具" % label)
	var chance := _chance(e.get("chance"), "%s 的 chance" % label)
	var min_n := 1
	var max_n := 1
	var problem := ""
	var c = e.get("count", 1)
	if c is Array:
		if c.size() == 2 and ItemDB.whole_number(c[0], 1) and ItemDB.whole_number(c[1], 1):
			min_n = int(c[0])
			max_n = int(c[1])
			if min_n > max_n:
				problem = "count 的最少不能大于最多"
				max_n = min_n
		else:
			problem = "count 要是 [最少, 最多], 两个都是 >= 1 的整数"
	elif ItemDB.whole_number(c, 1):
		min_n = int(c)
		max_n = int(c)
	else:
		problem = "count 要是一个 >= 1 的整数, 或者 [最少, 最多]"
	# 一堆不能超过物品的堆叠上限(装备是 1): 超了夹到上限
	if problem == "" and def != null and max_n > def.max_stack:
		problem = "count 最多 %d 超过了它的堆叠上限 %d" % [max_n, def.max_stack]
		max_n = def.max_stack
		min_n = mini(min_n, max_n)
	if problem != "":
		_fail("%s 的 %s: '%s'" % [label, problem, str(c)])
	t.drops.append({"id": id, "chance": chance, "min": min_n, "max": max_n})

# ---------------------------------------------------------------- 查询
static func table(id: String) -> Table:
	ensure_loaded()
	return _tables.get(id)

static func has_table(id: String) -> bool:
	ensure_loaded()
	return _tables.has(id)

## 全部掉落表的 id
static func ids() -> Array:
	ensure_loaded()
	return _tables.keys()

## 随机装备的等级和怪物等级最多差几级(配置里的 gear.level_window)
static func level_window() -> int:
	ensure_loaded()
	return _level_window

## 掉落表里没写 gear_chance 时用的默认概率(配置里的 gear.chance)
static func default_gear_chance() -> float:
	ensure_loaded()
	return _gear_chance

## 随机装备里各稀有度占的比例, 档位从低到高: [{id, chance}]
static func rarity_chances() -> Array:
	ensure_loaded()
	var result: Array = []
	for r in ItemDB.rarities():
		var chance := 0.0
		for w in _weighted:
			if int(w["rank"]) == ItemDB.rarity_rank(r["id"]):
				chance = float(w["upto"])
		result.append({"id": r["id"], "chance": chance})
	# upto 是累计的, 减去前面各档的累计就是这一档的
	var before := 0.0
	for r in result:
		var mine: float = r["chance"] - before
		before = float(r["chance"])
		r["chance"] = mine / _weight_total if _weight_total > 0.0 else 0.0
	return result

## 等级 level 的怪物能掉哪些装备: 全部 monster_drop 的装备里, 等级和它相差不超过 level_window 的。
## 窗口里一件都没有(配置里这个等级附近没有装备)时, 取等级最接近的那一档。按配置里的顺序返回
static func gear_pool(level: int) -> Array[ItemDef]:
	ensure_loaded()
	var gaps := {}
	var best := -1
	for id in ItemDB.ids():
		var def := ItemDB.item(id)
		if def.type != ItemDef.Type.EQUIPMENT or not def.monster_drop:
			continue
		var gap := absi(def.level - level)
		gaps[id] = gap
		best = gap if best < 0 else mini(best, gap)
	var pool: Array[ItemDef] = []
	if best < 0:
		return pool
	# 窗口里有货就用窗口; 一件都没有(best 超出了窗口)就取最接近的那一档
	var limit := _level_window if best <= _level_window else best
	for id in gaps:
		if int(gaps[id]) <= limit:
			pool.append(ItemDB.item(id))
	return pool

# ---------------------------------------------------------------- 掷点
## 掷一次: 掉落表 table_id 的怪物(等级 level)死的时候掉什么。每件东西一组 ItemStack; 什么都不掉就是空的。
## rng 不传就用全局的随机数(游戏里); 测试里传一个固定种子的。
## bonus = 掉落率的倍率(地牢的难度给的, 1.0 = 不加): 随机装备和固定掉落的概率都乘上它, 最大 1
static func roll(table_id: String, level: int, rng: RandomNumberGenerator = null, bonus := 1.0) -> Array[ItemStack]:
	ensure_loaded()
	var result: Array[ItemStack] = []
	var t: Table = _tables.get(table_id)
	if t == null:
		return result   # 没有这张表: 什么都不掉
	for i in t.gear_rolls:
		if _randf(rng) < minf(1.0, t.gear_chance * bonus):
			var gear := roll_gear(level, rng)
			if gear != null:
				result.append(gear)
	for e in t.drops:
		if _randf(rng) < minf(1.0, float(e["chance"]) * bonus):
			var def := ItemDB.item(str(e["id"]))
			if def != null:
				result.append(ItemStack.new(def, _randi_range(rng, int(e["min"]), int(e["max"]))))
	return result

## 掷一件随机装备: 先按权重掷稀有度(DNF 的手感: 普通 / 高级常见, 史诗罕见), 再在这个等级能掉的装备里挑一件。
## 池里没有这一档的装备时往下找最近的有货的一档; 一件能掉的装备都没有返回 null
static func roll_gear(level: int, rng: RandomNumberGenerator = null) -> ItemStack:
	ensure_loaded()
	var pool := gear_pool(level)
	if pool.is_empty():
		return null
	var rank := _roll_rank(rng)
	while rank >= 0:
		var of_rank: Array[ItemDef] = []
		for def in pool:
			if ItemDB.rarity_rank(def.rarity) == rank:
				of_rank.append(def)
		if not of_rank.is_empty():
			return ItemStack.new(of_rank[_randi_range(rng, 0, of_rank.size() - 1)])
		rank -= 1
	return null

## 按权重掷一个稀有度的档位; 一档权重都没有返回 -1
static func _roll_rank(rng: RandomNumberGenerator) -> int:
	if _weighted.is_empty():
		return -1
	var x := _randf(rng) * _weight_total
	for w in _weighted:
		if x < float(w["upto"]):
			return int(w["rank"])
	return int(_weighted.back()["rank"])

static func _randf(rng: RandomNumberGenerator) -> float:
	return rng.randf() if rng != null else randf()

static func _randi_range(rng: RandomNumberGenerator, a: int, b: int) -> int:
	return rng.randi_range(a, b) if rng != null else randi_range(a, b)
