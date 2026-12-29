class_name DropDB
extends RefCounted
## 怪物掉落的配置(data/drops.json)的读取、校验和掷点。只放数据, 不依赖场景节点。
## 可破坏物(地牢里的木桶 / 罐子, 见 Breakable)碎了掉什么也用这里的表
##
## 配置文件的结构:
##   gear      随机装备的规则(所有怪物共用):
##       chance         掉落表里没写 gear_chance 的怪物, 掉一件随机装备的概率
##       level_window   随机装备的等级和怪物等级最多差几级
##       rarities       各稀有度的权重 [{rarity, weight}], 相对值
##   monsters  每种怪物 / 可破坏物一张掉落表(怪物的在怪物表的 drop_table 里指过来, 可破坏物的在 data/breakables.json 里):
##       {"id": "slime", "gear_chance": 0.1, "gear_rolls": 1, "drops": [{"item": "slime_jelly", "chance": 0.55, "count": [1, 2]}]}
##     id            怪物表(data/monsters.json)里怪物的 drop_table 填的就是它
##     gear_chance   可选, 掉一件随机装备的概率; 不写用 gear.chance
##     gear_rolls    可选, 掷几次随机装备(默认 1); Boss 可以多掷几次
##     掷出来的随机装备按稀有度带几条随机词条(gear.json 的 affix, 任务 85; 见 roll_gear); 指定掉落也走 GearDB.generate 的分级规则，白装掷孔、史诗掷印记和配套数值
##     drops         固定掉落, 每条各自独立掷一次:
##       item         物品的 id(items.json)
##       chance       概率, 0 ~ 1
##       count        可选, 数量: 一个数, 或者 [最少, 最多]; 不写是 1
##   trophies  可选，按首领怪物 id 额外掉一件带随机词条的职业装备。boss = 怪物 id，slot = 部位，
##     jobs = 职业 id 到候选物品 id 数组（等概率选一件，要求 attune 与职业匹配、monster_drop 为 false）。
##     可另写 material = 同时掉一件的材料 id。首领以外的同种怪不会出专属装备。
##   provisions  可选，按怪物 id 分组的补给，monsters = 怪物 id 数组，每种怪只入一组，item = 消耗品 id，
##     chance = 普通怪的掉率，elite = 精英的掉率（默认同普通怪）。职业装备与补给均独立于基础掉落及可破坏物。
##   gold      掉金币的规则(所有怪物共用的默认值):
##       chance         掉一堆金币的概率
##       amount         1 级的怪掉多少: [最少, 最多]
##       per_level      怪物每高一级, 最少和最多各涨多少
##       elite / boss   精英 / Boss 在算完以后再乘的倍率(按 Monster.rank)
##     一张掉落表可以用自己的 gold 覆盖其中任意几项(写了的用它, 没写的用这里的); 顶上不写 gold = 谁都不掉金币,
##     某一种怪不掉金币: 它的表里写 "gold": {"chance": 0.0}。难度给的倍率在 world.json 里(难度的 gold)。
##     金币撒在地上走过去自动捡(见 GroundGold 和 Player._collect_gold)
##
## 概率一律写 0 ~ 1 的小数。想给一种怪物加掉落: 往 monsters 里加一张表(或者往它的 drops 里加一条),
## 再在怪物表里这种怪的 drop_table 填这张表的 id(可破坏物同理, 见 BreakableDB)。
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

## 一种怪物的掉落表
class Table:
	var id := ""
	## 掉一件随机装备的概率(gear_rolls 次里每次各掷一次)
	var gear_chance := 0.0
	var gear_rolls := 1
	## 固定掉落: [{"id": 物品 id, "chance": 概率, "min": 最少几个, "max": 最多几个}]
	var drops: Array[Dictionary] = []
	## 掉金币的规则
	var gold := GoldRule.new()

## 掉金币的规则(配置文件顶上的 gold, 掉落表可以用自己的覆盖几项)
class GoldRule:
	## 掉一堆金币的概率; 0 = 不掉
	var chance := 0.0
	## 1 级的怪掉多少(最少 ~ 最多), 每高一级两头各涨多少
	var min_amount := 0
	var max_amount := 0
	var per_level := 0

	## 怪物等级 level 时这一堆有多少: amount 的范围按等级涨过以后取一个随机的数; 没写金额(最多是 0)是 0
	func amount(level: int, rng: RandomNumberGenerator) -> int:
		if max_amount <= 0:
			return 0
		var extra := per_level * maxi(level - 1, 0)
		return DropDB._randi_range(rng, min_amount + extra, max_amount + extra)

## gold 这一块可以写的键
const GOLD_KEYS := ["chance", "amount", "per_level"]

const PATH := "res://data/drops.json"

static var _tables: Dictionary = {}   ## 掉落表的 id -> Table
static var _trophies: Dictionary = {}   ## 首领 id -> {jobs, material}
static var _provisions: Dictionary = {}   ## 怪物 id -> {item, chance, elite}
static var _gear_chance := 0.0
static var _level_window := 0
## 有权重的稀有度, 档位从低到高: [{"rank": 档位, "upto": 到这一档为止的权重累计}]
static var _weighted: Array[Dictionary] = []
static var _weight_total := 0.0
## 精英 / Boss 的金币倍率(配置文件顶上 gold 的 elite / boss)
static var _gold_elite := 1.0
static var _gold_boss := 1.0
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
	else:
		var data = JSON.parse_string(f.get_as_text())
		if not (data is Dictionary):
			_fail("%s 不是一个 JSON 对象" % PATH)
		else:
			_parse(data)
	for e in errors:
		push_warning("DropDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_tables.clear()
	_trophies.clear()
	_provisions.clear()
	_gear_chance = 0.0
	_level_window = 0
	_weighted.clear()
	_weight_total = 0.0
	_gold_elite = 1.0
	_gold_boss = 1.0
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
	_check_keys(data, ["gear", "gold", "monsters", "trophies", "provisions"], "掉落表")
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

	# 金币: 顶上的 gold 是所有掉落表的默认值(elite / boss 两个倍率只有这里能写); 不写 = 不掉金币
	var gold_raw = data.get("gold", {})
	var gold := _parse_gold(gold_raw, "gold", GoldRule.new(), true)
	_parse_gold_scale(gold_raw, "elite")
	_parse_gold_scale(gold_raw, "boss")

	for v in _list(data, "monsters"):
		if v is Dictionary:
			_parse_table(v, gold)
		else:
			_fail("monsters 里的一项不是一个对象: %s" % str(v))

	if data.has("trophies"):
		for row in _list(data, "trophies"):
			_parse_trophy(row)
	if data.has("provisions"):
		for row in _list(data, "provisions"):
			_parse_provision(row)

## data[key] 必须是一个数组, 否则记一条错误并返回空数组
static func _list(data: Dictionary, key: String) -> Array:
	var v = data.get(key)
	if not (v is Array):
		_fail("缺少 %s(应该是一个数组)" % key)
		return []
	return v

## 顶上 gold 的 elite / boss: 精英 / Boss 的金币倍率
static func _parse_gold_scale(raw, key: String) -> void:
	if not (raw is Dictionary) or not raw.has(key):
		return
	var v = raw[key]
	if not (v is bool) and (v is int or v is float) and is_finite(float(v)) and float(v) > 0.0:
		if key == "elite":
			_gold_elite = float(v)
		else:
			_gold_boss = float(v)
	else:
		_fail("gold.%s 要是一个大于 0 的倍率: '%s'" % [key, str(v)])

## 一块掉金币的规则: 写了的键用 raw 里的, 没写的沿用 base。raw 不是对象时记一条错误并原样返回 base。
## top = 顶上的那一块(比掉落表自己的多能写 elite / boss)
static func _parse_gold(raw, where: String, base: GoldRule, top := false) -> GoldRule:
	if not (raw is Dictionary):
		_fail("%s 不是一个对象" % where)
		return base
	var keys := GOLD_KEYS.duplicate()
	if top:
		keys.append_array(["elite", "boss"])
	_check_keys(raw, keys, where)
	var rule := GoldRule.new()
	rule.chance = base.chance
	rule.min_amount = base.min_amount
	rule.max_amount = base.max_amount
	rule.per_level = base.per_level
	var v = raw.get("chance", base.chance)
	if not (v is bool) and (v is int or v is float) and is_finite(float(v)) and float(v) >= 0.0 and float(v) <= 1.0:
		rule.chance = float(v)
	else:
		_fail("%s 的 chance 要是 0 ~ 1 的概率: '%s'" % [where, str(v)])
	if raw.has("amount"):
		var a = raw["amount"]
		if a is Array and a.size() == 2 and ItemDB.whole_number(a[0], 0) and ItemDB.whole_number(a[1], 0) and int(a[0]) <= int(a[1]):
			rule.min_amount = int(a[0])
			rule.max_amount = int(a[1])
		else:
			_fail("%s 的 amount 要是 [最少, 最多], 两个都是 >= 0 的整数、最少不大于最多: '%s'" % [where, str(a)])
	if raw.has("per_level"):
		if ItemDB.whole_number(raw["per_level"], 0):
			rule.per_level = int(raw["per_level"])
		else:
			_fail("%s 的 per_level 要是一个 >= 0 的整数: '%s'" % [where, str(raw["per_level"])])
	return rule

## 字典里有没有不认识的键(拼错字段名时不会被悄悄忽略)
static func _check_keys(raw: Dictionary, allowed: Array, where: String) -> void:
	for k in raw:
		if not allowed.has(k):
			_fail("%s 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(allowed)])

## base 是所有掉落表共用的那份金币规则(没有就是全 0)
static func _parse_table(raw: Dictionary, base: GoldRule) -> void:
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
	t.gold = _parse_gold(raw.get("gold", {}), "%s 的 gold" % where, base)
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
	if problem == "" and def != null and max_n > def.stack_limit():
		problem = "count 最多 %d 超过了它的堆叠上限 %d" % [max_n, def.stack_limit()]
		max_n = def.stack_limit()
		min_n = mini(min_n, max_n)
	if problem != "":
		_fail("%s 的 %s: '%s'" % [label, problem, str(c)])
	t.drops.append({"id": id, "chance": chance, "min": min_n, "max": max_n})

## 怪物名由 MonsterDB 读完怪物表后反查，避免 DropDB 校验时反过来加载 MonsterDB。
static func _parse_trophy(raw: Variant) -> void:
	if not raw is Dictionary or not raw.get("jobs") is Dictionary or raw.jobs.is_empty():
		_fail("trophies 里每个首领要有非空的 jobs 表")
		return
	var before := errors.size()
	var boss := str(raw.get("boss", ""))
	var slot := str(raw.get("slot", ""))
	var where := "trophies[%s]" % boss
	_check_keys(raw, ["boss", "slot", "jobs", "material"], where)
	if boss.is_empty() or _trophies.has(boss):
		_fail(where + " 的首领缺失或重复")
	var pools := {}
	for job in raw.jobs:
		var ids: Variant = raw.jobs[job]
		if not job is String or not JobDB.has(job) or not ids is Array or ids.is_empty():
			_fail("%s 的职业或候选列表有误：%s" % [where, str(job)])
			continue
		var pool: Array[String] = []
		for id in ids:
			var item := ItemDB.item(id) if id is String and ItemDB.has(id) else null
			if item == null or item.type != ItemDef.Type.EQUIPMENT or item.slot != slot or item.attune != job or item.monster_drop or pool.has(id):
				_fail("%s 的 %s 要填不重复、符合部位且不进通用掉落池的本职业装备：%s" % [where, job, str(id)])
				continue
			pool.append(id)
		pools[job] = pool
	var material := str(raw.get("material", ""))
	if raw.has("material") and (not ItemDB.has(material) or ItemDB.item(material).type != ItemDef.Type.MATERIAL):
		_fail(where + " 的 material 必须是材料")
	if errors.size() == before:
		_trophies[boss] = {"jobs": pools, "material": material}

static func _parse_provision(raw: Variant) -> void:
	if not raw is Dictionary or not raw.get("monsters") is Array or raw.monsters.is_empty():
		_fail("provisions 每组要有非空的 monsters 列表")
		return
	var before := errors.size()
	var item := str(raw.get("item", ""))
	var where := "provisions[%s]" % item
	_check_keys(raw, ["item", "chance", "elite", "monsters"], where)
	if not ItemDB.has(item) or ItemDB.item(item).type != ItemDef.Type.CONSUMABLE:
		_fail(where + " 的 item 必须是消耗品")
	var chance := _chance(raw.get("chance"), where + ".chance")
	var elite := _chance(raw.get("elite", chance), where + ".elite")
	if errors.size() != before:
		return
	for id in raw.monsters:
		if not id is String or id.is_empty() or _provisions.has(id):
			_fail("%s 里怪物缺失或重复：%s" % [where, str(id)])
			continue
		_provisions[id] = {"item": item, "chance": chance, "elite": elite}

## 定向掉落所引用的怪物，供 MonsterDB 校验。
static func hunt_ids() -> Array:
	ensure_loaded()
	return _trophies.keys() + _provisions.keys()

## 地图和结算共用的候选。派生职业优先取自己那一档，没写时取最近的上级，不修改表里的顺序。
static func trophies(monster_id: String, class_id: String) -> Array[String]:
	ensure_loaded()
	if not _trophies.has(monster_id):
		return []
	var jobs: Dictionary = _trophies[monster_id].jobs
	var line := JobDB.line(class_id)
	line.reverse()
	for job in line:
		if jobs.has(job.id):
			return jobs[job.id].duplicate()
	return []

## 仅在确实掉职业装备时连同该材料一起掉落。地图悬停与击杀共用。
static func trophy_material(monster_id: String) -> String:
	ensure_loaded()
	return _trophies[monster_id].material if _trophies.has(monster_id) else ""

static func provisions(monster_id: String) -> Array[String]:
	ensure_loaded()
	if not _provisions.has(monster_id):
		return []
	return [_provisions[monster_id].item]

## 专属装备必掉一件，按稀有度生成词条。只有普通怪和精英的补给吃掉率倍率。
static func roll_hunt(monster_id: String, class_id: String, rank: int, rng: RandomNumberGenerator = null, bonus := 1.0) -> Array[ItemStack]:
	ensure_loaded()
	var out: Array[ItemStack] = []
	if rank == Monster.Rank.BOSS:
		var pool := trophies(monster_id, class_id)
		if not pool.is_empty():
			var gear := GearDB.generate(ItemDB.item(pool[_randi_range(rng, 0, pool.size() - 1)]), rng, true)
			out.append(gear)
			var material := trophy_material(monster_id)
			if not material.is_empty():
				out.append(ItemStack.new(ItemDB.item(material)))
	elif _provisions.has(monster_id):
		var rule: Dictionary = _provisions[monster_id]
		var chance: float = rule.elite if rank == Monster.Rank.ELITE else rule.chance
		if _randf(rng) < minf(1.0, chance * bonus):
			out.append(ItemStack.new(ItemDB.item(rule.item)))
	return out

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
## gear_factor 和 roll_limit 只影响随机装备。负上限表示沿用原表。
static func roll(table_id: String, level: int, rng: RandomNumberGenerator = null, bonus := 1.0, gear_factor := 1.0, roll_limit := -1) -> Array[ItemStack]:
	ensure_loaded()
	var result: Array[ItemStack] = []
	var t: Table = _tables.get(table_id)
	if t == null:
		return result   # 没有这张表: 什么都不掉
	var rolls := t.gear_rolls if roll_limit < 0 else mini(t.gear_rolls, roll_limit)
	for i in rolls:
		if _randf(rng) < minf(1.0, t.gear_chance * bonus * gear_factor):
			var gear := roll_gear(level, rng)
			if gear != null:
				result.append(gear)
	for e in t.drops:
		if _randf(rng) < minf(1.0, float(e["chance"]) * bonus):
			var def := ItemDB.item(str(e["id"]))
			if def != null:
				var count := _randi_range(rng, int(e["min"]), int(e["max"]))
				if GearDB.rolls_on_grant(def):
					for i in count:
						result.append(GearDB.generate(def, rng))
				else:
					result.append(ItemStack.new(def, count))
	return result

## 掷一件随机装备: 先按权重掷稀有度(DNF 的手感: 普通 / 高级常见, 史诗罕见), 再在这个等级能掉的装备里挑一件。
## 池里没有这一档的装备时往下找最近的有货的一档; 一件能掉的装备都没有返回 null。
## 挑中的这一件按稀有度带几条随机词条(任务 85, 见 GearDB 的 affix): 随机装备与定向装备都带，固定掉落(drops)仅散件生成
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
			var def: ItemDef = of_rank[_randi_range(rng, 0, of_rank.size() - 1)]
			return GearDB.generate(def, rng, true)
		rank -= 1
	return null

## 掷金币: 掉落表 table_id 的怪物(等级 level)死的时候掉多少钱。不掉 / 没有这张表是 0。
## scale = 身份和难度给的倍率乘在一起(见 gold_scale 和 GameData.DifficultyDef.gold); bonus = 掉落率的倍率(难度的 drops, 1.0 = 不加)
static func roll_gold(table_id: String, level: int, scale := 1.0, rng: RandomNumberGenerator = null, bonus := 1.0) -> int:
	ensure_loaded()
	var t: Table = _tables.get(table_id)
	if t == null or t.gold.chance <= 0.0 or t.gold.max_amount <= 0:
		return 0
	if _randf(rng) >= minf(1.0, t.gold.chance * bonus):
		return 0
	return maxi(0, roundi(float(t.gold.amount(level, rng)) * scale))

## 身份的金币倍率(配置文件顶上 gold 的 elite / boss): 精英 / Boss 掉得多, 普通怪是 1
static func gold_scale(rank: int) -> float:
	ensure_loaded()
	match rank:
		Monster.Rank.ELITE:
			return _gold_elite
		Monster.Rank.BOSS:
			return _gold_boss
	return 1.0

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
