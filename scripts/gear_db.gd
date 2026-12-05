class_name GearDB
extends RefCounted
## 装备的进阶规则(data/gear.json)的读取、校验和查询: 耐久怎么磨、修理多少钱、强化(成功率 / 失败的后果 / 花费 / 加什么属性)、分解的产物。
## 只放数据, 不依赖场景节点。钱和物品的改动在 Inventory 里(enhance / disassemble / repair / wear), 界面在 ShopUI 里。
## 哪个部位会不会磨、最多多少耐久在 items.json 的部位表里(ItemDB.slots), 这里只管一下磨多少。
##
## 配置文件的结构:
##   wear        耐久怎么磨: {"attack": 0.2, "hit": 0.5}。attack = 人物打中一下, 武器磨多少; hit = 人物被打中一下, 身上每件吃这一种的装备磨多少
##   repair      修理: {"base": 2, "per_level": 1, "rarity": {...}}。每修 1 点耐久的单价 = ceil((base + per_level x (装备等级 - 1)) x 稀有度倍率)
##   enhance     强化:
##     levels    每个部位一张表(没写的部位用 default), 第 n 项 = 从 +(n-1) 强化到 +n:
##               {"chance": 成功率 %, "fail": none / drop / reset / break, "by": 降几级}
##               chance 是一个数, 或者按稀有度的表 {"default": 90, "legendary": 80}(没写的稀有度用 default, 连它也没有是 100);
##               fail: none(默认, 什么也不变)/ drop(强化等级降 by 级, 默认 1, 降到 0 为止)/ reset(归 0)/ break(装备损坏, 从物品栏里消失)。
##               表的长度 = 这个部位最多强化到几
##     stats     强化加什么属性, 按部位: {"weapon": {"per_level": {"atk": 3, "matk": 3}, "ramp": 0.1}}
##               +n 一共加 per_level x (n + ramp x n(n-1)/2), 四舍五入成整数; 没写的部位不能强化
##     cost      花费(成了失败了都要花): gold {"base", "per_level", "per_plus"}, materials [{"id": 材料, "base", "per_level", "per_plus", "from"}]
##               每一项 = ceil((base + per_level x (装备等级 - 1)) x (1 + per_plus x (目标等级 - 1)) x 稀有度倍率); from = 从强化到几起才要这种材料
##               rarity  各稀有度的倍率(没写的稀有度是 1)
##   disassemble 分解: 按稀有度一份产物表 {"rare": [{"id": 材料, "count": [最少, 最多], "per_level": 每高一级两头各涨多少}]}, 每一条各掷一次;
##               没写的稀有度不能分解
##
## 数值都是测试数据, 以后再调。配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

## 强化失败之后的后果
enum Fail { NONE, DROP, RESET, BREAK }
## fail 的写法, 顺序同 Fail
const FAIL_NAMES := ["none", "drop", "reset", "break"]
## 商店里和装备有关的服务(shops.json 里一家商店的 services): 修理 / 强化 / 分解
const SERVICES := ["repair", "enhance", "disassemble"]
## 部位怎么磨损(items.json 的 slots 里的 wear): attack = 打中一下, hit = 被打中一下
const WEAR_KINDS := ["attack", "hit"]
## 按稀有度的表里"别的稀有度"的键, 和它也没有时的数
const DEFAULT_KEY := "default"
const DEFAULT_SCALE := 1.0
const PATH := "res://data/gear.json"

static var _wear: Dictionary = {}              ## "attack" / "hit" -> 每下磨多少
static var _repair: Dictionary = {}            ## {"base", "per_level", "rarity": {稀有度 id: 倍率}}
## 部位 id / "default" -> [{"chance": {稀有度 id / "default": 成功率}, "fail": Fail, "by": int}], 第 n 项 = 从 +(n-1) 到 +n
static var _levels: Dictionary = {}
static var _stats: Dictionary = {}             ## 部位 id -> {"per_level": {属性: 每级加多少}, "ramp": float}
static var _gold: Dictionary = {}              ## 强化的金币: {"base", "per_level", "per_plus"}
static var _materials: Array[Dictionary] = []  ## 强化的材料: [{"id", "base", "per_level", "per_plus", "from"}]
static var _cost_rarity: Dictionary = {}       ## 强化的稀有度倍率: 稀有度 id -> 倍率
static var _disassemble: Dictionary = {}       ## 稀有度 id -> [{"id", "min", "max", "per_level"}]
## 读取时发现的配置错误
static var errors: PackedStringArray = []
static var _loaded := false

## 第一次用到的时候读配置; 读过了就什么都不做
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	# 校验稀有度 / 部位 / 材料要用到道具表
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
		push_warning("GearDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_wear.clear()
	_repair = {}
	_levels.clear()
	_stats.clear()
	_gold = {}
	_materials.clear()
	_cost_rarity.clear()
	_disassemble.clear()
	errors = PackedStringArray()
	_loaded = false

# ---------------------------------------------------------------- 读取
## 字典里有没有不认识的键(拼错字段名时不会被悄悄忽略)
static func _check_keys(raw: Dictionary, allowed: Array, where: String) -> void:
	for k in raw:
		if not allowed.has(k):
			_fail("%s 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(allowed)])

## v 是不是 >= low 的数(布尔不算): 是就返回它, 不是记一条错误并返回 0
static func _number(v, where: String, low: float) -> float:
	if v is bool or not (v is int or v is float) or not is_finite(float(v)) or float(v) < low:
		_fail("%s 要是一个 >= %s 的数: '%s'" % [where, String.num(low, 1), str(v)])
		return 0.0
	return float(v)

## 按稀有度的倍率表 {"稀有度 id / default": 倍率}; raw 不是对象时记一条错误并返回空的
static func _scales(raw, where: String) -> Dictionary:
	var out := {}
	if raw == null:
		return out
	if not (raw is Dictionary):
		_fail("%s 不是一个对象" % where)
		return out
	for k in raw:
		var id := str(k)
		if id != DEFAULT_KEY and not ItemDB.has_rarity(id):
			_fail("%s 里没有稀有度 '%s'(可以用的是 %s)" % [where, id, str(ItemDB.rarities())])
			continue
		out[id] = _number(raw[k], "%s.%s" % [where, id], 0.0)
	return out

static func _scale(table: Dictionary, rarity: String) -> float:
	return float(table.get(rarity, table.get(DEFAULT_KEY, DEFAULT_SCALE)))

static func _parse(data: Dictionary) -> void:
	_check_keys(data, ["wear", "repair", "enhance", "disassemble"], "配置文件")
	# 磨损
	var wear = data.get("wear", {})
	if not (wear is Dictionary):
		_fail("wear 不是一个对象")
		wear = {}
	else:
		_check_keys(wear, WEAR_KINDS, "wear")
	for kind in WEAR_KINDS:
		_wear[kind] = _number(wear.get(kind, 0.0), "wear.%s" % kind, 0.0)
	# 修理
	var repair = data.get("repair", {})
	if not (repair is Dictionary):
		_fail("repair 不是一个对象")
		repair = {}
	else:
		_check_keys(repair, ["base", "per_level", "rarity"], "repair")
	_repair = {
		"base": _number(repair.get("base", 0.0), "repair.base", 0.0),
		"per_level": _number(repair.get("per_level", 0.0), "repair.per_level", 0.0),
		"rarity": _scales(repair.get("rarity", {}), "repair.rarity"),
	}
	# 强化
	var enhance = data.get("enhance", {})
	if not (enhance is Dictionary):
		_fail("enhance 不是一个对象")
		enhance = {}
	else:
		_check_keys(enhance, ["levels", "stats", "cost"], "enhance")
	_parse_levels(enhance.get("levels", {}))
	_parse_stats(enhance.get("stats", {}))
	_parse_cost(enhance.get("cost", {}))
	# 分解
	var dis = data.get("disassemble", {})
	if not (dis is Dictionary):
		_fail("disassemble 不是一个对象")
		dis = {}
	_parse_disassemble(dis)

## 花费的一条规则 {base, per_level, per_plus}(不写的都是 0)。raw 不是对象时记一条错误、按全 0 算。
## check = 查不认识的键(材料那几条自己先查过一遍, 那里还有 id / from)
static func _rule(raw, where: String, check := true) -> Dictionary:
	var out := {"base": 0.0, "per_level": 0.0, "per_plus": 0.0}
	if not (raw is Dictionary):
		if raw != null:
			_fail("%s 不是一个对象" % where)
		return out
	if check:
		_check_keys(raw, ["base", "per_level", "per_plus"], where)
	for key in out:
		out[key] = _number(raw.get(key, 0.0), "%s.%s" % [where, key], 0.0)
	return out

## 一张强化的表: 部位 id -> 每一步。一步写坏了表到它前面为止(第 n 项必须是"强化到 +n")
static func _parse_levels(raw) -> void:
	if not (raw is Dictionary):
		_fail("enhance.levels 不是一个对象")
		return
	for slot in raw:
		var id := str(slot)
		var where := "enhance.levels.%s" % id
		if id != DEFAULT_KEY and not ItemDB.has_slot(id):
			_fail("%s: 没有这个部位(可以用的是 %s)" % [where, str(ItemDB.slots())])
			continue
		var list = raw[slot]
		if not (list is Array) or list.is_empty():
			_fail("%s 要是一个不为空的数组(第 n 项是从 +(n-1) 强化到 +n 的那一步)" % where)
			continue
		var steps: Array[Dictionary] = []
		for i in list.size():
			var step := _parse_step(list[i], "%s 的第 %d 步" % [where, i + 1])
			if step.is_empty():
				break
			steps.append(step)
		if not steps.is_empty():
			_levels[id] = steps

## 一步: {"chance": {稀有度 / default: 成功率}, "fail": Fail, "by": 降几级}; 写坏了返回空字典
static func _parse_step(v, where: String) -> Dictionary:
	if not (v is Dictionary):
		_fail("%s 不是一个对象" % where)
		return {}
	_check_keys(v, ["chance", "fail", "by"], where)
	var chance := {}
	if v.get("chance") is Dictionary:
		var raw: Dictionary = v["chance"]
		for k in raw:
			var id := str(k)
			if id != DEFAULT_KEY and not ItemDB.has_rarity(id):
				_fail("%s 的 chance 里没有稀有度 '%s'(可以用的是 %s)" % [where, id, str(ItemDB.rarities())])
				continue
			chance[id] = minf(100.0, _number(raw[k], "%s 的 chance.%s" % [where, id], 0.0))
	else:
		chance[DEFAULT_KEY] = minf(100.0, _number(v.get("chance", 100.0), "%s 的 chance" % where, 0.0))
	var fail := Fail.NONE
	if v.has("fail"):
		var index := FAIL_NAMES.find(str(v["fail"]))
		if index < 0:
			_fail("%s 的 fail 只能是 %s 的一种: '%s'" % [where, str(FAIL_NAMES), str(v["fail"])])
			return {}
		fail = index as Fail
	var by := 1
	if v.has("by"):
		if ItemDB.whole_number(v["by"], 1):
			by = int(v["by"])
		else:
			_fail("%s 的 by 要是一个 >= 1 的整数(失败时降几级): '%s'" % [where, str(v["by"])])
			return {}
	return {"chance": chance, "fail": fail, "by": by}

## 强化的属性表: 部位 id -> {per_level: {属性: 每级加多少}, ramp}
static func _parse_stats(raw) -> void:
	if not (raw is Dictionary):
		_fail("enhance.stats 不是一个对象")
		return
	for slot in raw:
		var id := str(slot)
		var where := "enhance.stats.%s" % id
		if not ItemDB.has_slot(id):
			_fail("%s: 没有这个部位(可以用的是 %s)" % [where, str(ItemDB.slots())])
			continue
		var v = raw[slot]
		if not (v is Dictionary):
			_fail("%s 不是一个对象" % where)
			continue
		_check_keys(v, ["per_level", "ramp"], where)
		var per = v.get("per_level", {})
		if not (per is Dictionary) or per.is_empty():
			_fail("%s 的 per_level 要是一个不为空的对象(每强化一级加多少属性)" % where)
			continue
		var per_level := {}
		for k in per:
			if ItemDB.STAT_INFO.has(k):
				per_level[k] = _number(per[k], "%s 的 per_level.%s" % [where, str(k)], 0.0)
			else:
				_fail("%s 的 per_level 里不认识的属性 '%s'(可以用的是 %s)" % [where, str(k), str(ItemDB.STAT_INFO.keys())])
		if per_level.is_empty():
			continue
		_stats[id] = {"per_level": per_level, "ramp": _number(v.get("ramp", 0.0), "%s 的 ramp" % where, 0.0)}

## 强化的花费: 金币、材料、稀有度倍率
static func _parse_cost(raw) -> void:
	if not (raw is Dictionary):
		if raw != null:
			_fail("enhance.cost 不是一个对象")
		return
	_check_keys(raw, ["gold", "materials", "rarity"], "enhance.cost")
	_gold = _rule(raw.get("gold", {}), "enhance.cost.gold")
	var list = raw.get("materials", [])
	if not (list is Array):
		_fail("enhance.cost.materials 不是一个数组")
		list = []
	for m in list:
		if not (m is Dictionary):
			_fail("enhance.cost.materials 里的一项不是一个对象: %s" % str(m))
			continue
		var item_id := str(m.get("id", ""))
		var where := "enhance.cost.materials[%s]" % item_id
		_check_keys(m, ["id", "base", "per_level", "per_plus", "from"], where)
		var def := ItemDB.item(item_id) if ItemDB.has(item_id) else null
		if def == null or def.type != ItemDef.Type.MATERIAL:
			_fail("%s: 要是一种材料(items.json 里 type 是 material 的道具)" % where)
			continue
		var rule := _rule(m, where, false)
		var from := 1
		if m.has("from"):
			if ItemDB.whole_number(m["from"], 1):
				from = int(m["from"])
			else:
				_fail("%s 的 from 要是一个 >= 1 的整数(从强化到几起才要它): '%s'" % [where, str(m["from"])])
		rule["id"] = item_id
		rule["from"] = from
		_materials.append(rule)
	_cost_rarity = _scales(raw.get("rarity", {}), "enhance.cost.rarity")

## 分解的产物表: 稀有度 id -> [{"id", "min", "max", "per_level"}]
static func _parse_disassemble(raw) -> void:
	for rarity in raw:
		var id := str(rarity)
		var where := "disassemble.%s" % id
		if not ItemDB.has_rarity(id):
			_fail("%s: 没有这个稀有度(可以用的是 %s)" % [where, str(ItemDB.rarities())])
			continue
		var list = raw[rarity]
		if not (list is Array) or list.is_empty():
			_fail("%s 要是一个不为空的数组(每一条 {id, count: [最少, 最多], per_level})" % where)
			continue
		var entries: Array[Dictionary] = []
		for e in list:
			if not (e is Dictionary):
				_fail("%s 里的一项不是一个对象: %s" % [where, str(e)])
				continue
			var item_id := str(e.get("id", ""))
			var label := "%s 的 %s" % [where, item_id]
			_check_keys(e, ["id", "count", "per_level"], label)
			var def := ItemDB.item(item_id) if ItemDB.has(item_id) else null
			if def == null or def.type != ItemDef.Type.MATERIAL:
				_fail("%s: 要是一种材料(items.json 里 type 是 material 的道具)" % label)
				continue
			var c = e.get("count", 1)
			var low := -1
			var high := -1
			if c is Array and c.size() == 2 and ItemDB.whole_number(c[0], 0) and ItemDB.whole_number(c[1], 0) and int(c[0]) <= int(c[1]):
				low = int(c[0])
				high = int(c[1])
			elif ItemDB.whole_number(c, 0):
				low = int(c)
				high = low
			else:
				_fail("%s 的 count 要是 [最少, 最多](两个都是 >= 0 的整数、最少不大于最多)或者一个数: '%s'" % [label, str(c)])
				continue
			var per_level := 0
			if e.has("per_level"):
				if ItemDB.whole_number(e["per_level"], 0):
					per_level = int(e["per_level"])
				else:
					_fail("%s 的 per_level 要是一个 >= 0 的整数: '%s'" % [label, str(e["per_level"])])
			entries.append({"id": item_id, "min": low, "max": high, "per_level": per_level})
		if not entries.is_empty():
			_disassemble[id] = entries

# ---------------------------------------------------------------- 查询
## 打中一下("attack")/ 被打中一下("hit")磨多少耐久; 没配是 0
static func wear_amount(kind: String) -> float:
	ensure_loaded()
	return float(_wear.get(kind, 0.0))

## 修好 def 上掉的 lost 点耐久要多少金币(每点的单价 x 点数, 见文件头); 没掉 / 不会磨损是 0
static func repair_cost(def: ItemDef, lost: int) -> int:
	ensure_loaded()
	if def == null or def.durability <= 0 or lost <= 0:
		return 0
	return _scaled(_repair, def.level, 1, def.rarity) * lost

## 这个部位最多强化到几(它那张表的长度; 没有自己的表用 default 的)
static func max_plus(slot: String) -> int:
	ensure_loaded()
	return _steps(slot).size()

## 这件装备能不能强化: 是装备、部位配了强化的属性、那一步还在表里
static func can_enhance(def: ItemDef) -> bool:
	ensure_loaded()
	return def != null and def.type == ItemDef.Type.EQUIPMENT and _stats.has(def.slot) and max_plus(def.slot) > 0

## 从 plus 强化到 plus + 1 的那一步: {"to": 强化到几, "fail": Fail, "by": 降几级}; 到顶了 / 这个部位没有表是空字典
static func enhance_step(slot: String, plus: int) -> Dictionary:
	ensure_loaded()
	var steps := _steps(slot)
	if plus < 0 or plus >= steps.size():
		return {}
	var step: Dictionary = steps[plus]
	return {"to": plus + 1, "fail": step["fail"], "by": step["by"]}

## 从 plus 强化到 plus + 1 的成功率(0 ~ 100): 按稀有度查那一步的表; 到顶了是 0
static func enhance_chance(slot: String, plus: int, rarity: String) -> float:
	ensure_loaded()
	var steps := _steps(slot)
	if plus < 0 or plus >= steps.size():
		return 0.0
	return _scale(steps[plus]["chance"], rarity)

## 强化到 +n 一共多加的属性(键 -> 整数); 没强化 / 这个部位没配是空的
static func enhance_stats(slot: String, plus: int) -> Dictionary:
	ensure_loaded()
	var out := {}
	if plus <= 0 or not _stats.has(slot):
		return out
	var rule: Dictionary = _stats[slot]
	# 每一级加 per_level x (1 + ramp x (那一级 - 1)): 加起来是 per_level x (n + ramp x n(n-1)/2)
	var k := float(plus) + float(rule["ramp"]) * float(plus) * float(plus - 1) / 2.0
	for key in rule["per_level"]:
		out[key] = roundi(float(rule["per_level"][key]) * k)
	return out

## 把 def 从 plus 强化到 plus + 1 的花费: {"gold": 金币, "materials": {材料 id: 个数}}。到顶了 / 这件装备不能强化都是 0
static func enhance_cost(def: ItemDef, plus: int) -> Dictionary:
	ensure_loaded()
	var out := {"gold": 0, "materials": {}}
	if not can_enhance(def) or enhance_step(def.slot, plus).is_empty():
		return out
	out["gold"] = _scaled(_gold, def.level, plus + 1, def.rarity)
	for m in _materials:
		if plus + 1 >= int(m["from"]):
			var n := _scaled(m, def.level, plus + 1, def.rarity)
			if n > 0:
				out["materials"][m["id"]] = n
	return out

## 这件装备能不能分解: 是装备、它的稀有度配了产物表
static func can_disassemble(def: ItemDef) -> bool:
	ensure_loaded()
	return def != null and def.type == ItemDef.Type.EQUIPMENT and _disassemble.has(def.rarity)

## def 拆了能出什么(按它的等级涨过以后): [{"id", "min", "max"}], 顺序同配置; 不能分解是空的
static func disassemble_outputs(def: ItemDef) -> Array[Dictionary]:
	ensure_loaded()
	var out: Array[Dictionary] = []
	if not can_disassemble(def):
		return out
	# 装备每高一级, 两头各涨 per_level
	var extra := 0
	for e in _disassemble[def.rarity]:
		extra = int(e["per_level"]) * maxi(def.level - 1, 0)
		out.append({"id": str(e["id"]), "min": int(e["min"]) + extra, "max": int(e["max"]) + extra})
	return out

## 掷一次 def 分解出来的东西: {材料 id: 个数}(每一条各掷一次, 掷到 0 的不列)。rng 不传就用全局的随机数
static func disassemble_roll(def: ItemDef, rng: RandomNumberGenerator = null) -> Dictionary:
	var got := {}
	for o in disassemble_outputs(def):
		var n: int = rng.randi_range(int(o["min"]), int(o["max"])) if rng != null else randi_range(int(o["min"]), int(o["max"]))
		if n > 0:
			got[o["id"]] = n
	return got

## 这个部位的表(没有自己的用 default 的)
static func _steps(slot: String) -> Array:
	return _levels.get(slot, _levels.get(DEFAULT_KEY, []))

## 一条花费规则在装备等级 level、目标等级 target、稀有度 rarity 下是多少:
## ceil((base + per_level x (等级 - 1)) x (1 + per_plus x (目标等级 - 1)) x 稀有度倍率); 修理的 rarity 是自己那张表, 强化的用 cost.rarity
static func _scaled(rule: Dictionary, level: int, target: int, rarity: String) -> int:
	var table: Dictionary = rule.get("rarity", _cost_rarity)
	var n := (float(rule.get("base", 0.0)) + float(rule.get("per_level", 0.0)) * float(maxi(level, 1) - 1)) \
		* (1.0 + float(rule.get("per_plus", 0.0)) * float(maxi(target, 1) - 1)) * _scale(table, rarity)
	# 本该是整数的数可能算成 6.000000000000001(浮点误差), 直接向上取整就成了 7: 先减掉一点点
	return ceili(n - 0.000001)
