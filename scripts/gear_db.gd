class_name GearDB
extends RefCounted
## 散件秘技沿用原词条的部位、抽取、锁定和持久化。显示名称由当前职业决定。
## 定向装备分解额外返回一枚狩猎纹章，预览、空间检查和实际产出共用同一份列表。
## 装备的进阶规则(data/gear.json)的读取、校验和查询: 耐久怎么磨、修理多少钱、强化(成功率 / 失败的后果 / 花费 / 加什么属性)、增幅(任务 84)、分解的产物。
## 只放数据, 不依赖场景节点。钱和物品的改动在 Inventory 里(enhance / disassemble / repair / wear), 界面在 ShopUI 里。
## 哪个部位会不会磨、最多多少耐久在 items.json 的部位表里(ItemDB.slots), 这里只管一下磨多少。
##
## 配置文件的结构:
##   wear        耐久怎么磨: {"attack": 0.2, "hit": 0.5}。attack = 人物打中一下, 武器磨多少; hit = 人物被打中一下, 身上每件吃这一种的装备磨多少
##   repair      修理: {"base": 2, "per_level": 1, "rarity": {...}}。每修 1 点耐久的单价 = ceil((base + per_level x (装备等级 - 1)) x 稀有度倍率)
##   enhance     强化 / amplify  增幅(任务 84): 写法一模一样, 是两套表(见 Kind)——有红字的装备再强化走增幅的那一套, 加成多一样红字
##     levels    每个部位一张表(没写的部位用 default), 第 n 项 = 从 +(n-1) 强化到 +n:
##               {"chance": 成功率 %, "fail": none / drop / reset / break, "by": 降几级, "ticket": {"fail": ..., "by": ...}}
##               chance 是一个数, 或者按稀有度的表 {"default": 90, "legendary": 80}(没写的稀有度用 default, 连它也没有是 100);
##               fail: none(默认, 什么也不变)/ drop(强化等级降 by 级, 默认 1, 降到 0 为止)/ reset(归 0)/ break(装备损坏, 从物品栏里消失)。
##               ticket 可选(任务 84, 保护券): 用着保护券的时候这一步按它算——fail / by 至少写一样, 没写的照这一步自己的(只写了 by 的 = 失败时降 by 级)。
##               DNF 的保护券是"失败不碎、等级归零", 就是 {"fail": "reset"}; "不降级"是 {"fail": "none"}。没写 ticket 的那一步用不上保护券
##               表的长度 = 这个部位最多强化到几
##     stats     加什么属性, 按部位: {"weapon": {"per_level": {"ignore_atk": 3, "ignore_matk": 3}, "ramp": 0.1}}
##               +n 一共加 per_level x (n + ramp x n(n-1)/2), 四舍五入成整数; 没写的部位不能强化。
##               和 DNF 一样(官网《装备强化》): 武器强化加的是无视防御的物理 / 魔法攻击(ItemDB 的 ignore_atk / ignore_matk), 防具加物防, 首饰加魔防。
##               增幅的这一块只能写四维(str / int / vit / spi): 红字每一级涨多少, 加在装备自己那一种红字上(见 ItemStack.amplify_stats)
##     cost      花费(成了失败了都要花): gold {"base", "per_level", "per_plus"}, materials [{"id": 材料, "base", "per_level", "per_plus", "from"}]
##               每一项 = ceil((base + per_level x (装备等级 - 1)) x (1 + per_plus x (目标等级 - 1)) x 稀有度倍率); from = 从强化到几起才要这种材料
##               rarity  各稀有度的倍率(没写的稀有度是 1)
##     ticket    可选(任务 84): 保护券是哪种道具(一种材料)。人物身上带着、强化的时候要用(Inventory.enhance 的 use_ticket), 这一步有用券的写法就按它算;
##               成了不消耗, 失败了才用掉一张(同 DNF: "只有强化失败时, 保护券才会消失")。某一步写了 ticket、这里没配保护券的报错
##   disassemble 分解: 按稀有度一份产物表 {"rare": [{"id": 材料, "count": [最少, 最多], "per_level": 每高一级两头各涨多少}]}, 每一条各掷一次;
##               没写的稀有度不能分解; 同一种材料写了两条的报出来、第二条不收(个数要写范围写成一条的 count)
##   affix      随机词条(任务 85; DNF 的"魔法封印"——装备掉落时部分属性用魔法封印, 解开有 1 ~ 3 条随机的属性; 105 级以后的"自定义史诗"也是一路):
##     count    稀有度 -> 这一档的装备带几条(>= 0 的整数; 不写的稀有度不带)
##     pool     词条池 [{"id", "stat": 属性(ItemDB.STAT_INFO 的键), "min", "max", "per_level", "weight", "slots", "rarities"}]:
##              数值 = min ~ max 里的一个整数(两头都 >= 1), 装备每高一级两头各加上 per_level(不写 0); weight 是抽中的权重(不写 1, 要 > 0);
##              slots / rarities 可选: 只在这些部位 / 稀有度上出(一个 id 或者它们的数组; 不写 = 都行)
##     repeat   可选, 不写 false: 一件装备上同一种属性不出两条(池子够挑的时候); true = 可以出几条
##     reroll   变换封印属性(商店的服务 reroll, 见 SERVICES; DNF 是赛丽亚那儿的"变换封印属性"——没锁的几条随机换成新的):
##              gold {"base", "per_level"} / materials [{"id", base, per_level}] / rarity {稀有度: 倍率}: 花费 = ceil((base + per_level x (装备等级 - 1)) x 稀有度倍率);
##              locks 稀有度 -> 最多锁几条(不写的稀有度 = 条数 - 1: 至少留一条会变)
##
## 增幅(任务 84; DNF 的增幅 = 强化 + 红字属性): 装备打了红字(ItemStack.amplify, 增幅书给的)之后, 它的强化等级就是增幅等级——再强化走 amplify 的表
## (成功率 / 失败的后果 / 花费 / 保护券), 加成 = 强化的加成(同普通装备的 +n: "增幅时, 保留装备强化时增加的属性")+ 红字(amplify.stats 按等级算, 加在它那一种四维上)。
## 增幅书是消耗品(ItemDB 的 effect 里的 amplify), 用法见 Player.use_amplify_book
##
##   variable 散件规则: lines 每个稀有度的第 n 个权重对应 n 行，prefixes / suffixes 以属性键指定修饰名。
##     pool 追加散件专用词条。购买、奖励及实掉的散件发放时生成，套装仍走原表。
##     common 的空数组只掷品质与孔。uncommon 用限蓝词条（含原有 windsteel），封顶 T2。
##     rare 在普通抽取和重铸完毕后保底秘技、代价、条件中的一条。等级由实际数值决定。
##   affix.epic_pairs 按部位指定两条固定配套属性。印记只按原件 id 取，不在词条池中。
## 词条记在 ItemStack.affixes 上(每条 {"id", "value", "locked"}), 穿着(没磨损)的时候属性算进 Inventory.stat_totals;
## 变换在 Inventory.reroll_affixes(锁着的不动), 界面是商店窗口的转换页(ShopUI.Tab.REROLL); 存档里坏了的由 fix_affixes 整理
##
## 数值都是测试数据, 以后再调。配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

## 强化失败之后的后果
enum Fail { NONE, DROP, RESET, BREAK }
## fail 的写法, 顺序同 Fail
const FAIL_NAMES := ["none", "drop", "reset", "break"]
## 两套表: 强化 / 增幅(任务 84)。有红字的装备走增幅的那一套(见 kind_of); 查询里带 kind 参数的都是它, 不写是强化
enum Kind { ENHANCE, AMPLIFY }
## 两套表在配置里的名字(错误信息里用), 顺序同 Kind
const KIND_NAMES := ["enhance", "amplify"]
## 商店里和装备有关的服务(shops.json 里一家商店的 services): 修理 / 强化 / 分解 / 转换词条(任务 85)
const SERVICES := ["repair", "enhance", "disassemble", "reroll", "imprint"]
## 部位怎么磨损(items.json 的 slots 里的 wear): attack = 打中一下, hit = 被打中一下
const WEAR_KINDS := ["attack", "hit"]
## 按稀有度的表里"别的稀有度"的键, 和它也没有时的数
const DEFAULT_KEY := "default"
const DEFAULT_SCALE := 1.0
const PATH := "res://data/gear.json"

static var _wear: Dictionary = {}              ## "attack" / "hit" -> 每下磨多少
static var _repair: Dictionary = {}            ## {"base", "per_level", "rarity": {稀有度 id: 倍率}}
## 下面六样都是 Kind -> ……(强化一套、增幅一套):
##   _levels      {部位 id / "default": [{"chance": {稀有度 id / "default": 成功率}, "fail": Fail, "by": int, "ticket": {"fail", "by"}(空 = 这一步没有用券的写法)}]}, 第 n 项 = 从 +(n-1) 到 +n
##   _stats       {部位 id -> {"per_level": {属性: 每级加多少}, "ramp": float}}
##   _gold        强化的金币: {"base", "per_level", "per_plus"}
##   _materials   强化的材料: [{"id", "base", "per_level", "per_plus", "from"}]
##   _cost_rarity 强化的稀有度倍率: {稀有度 id: 倍率}
##   _tickets     保护券的道具 id("" = 没有配)
static var _levels: Dictionary = {}
static var _stats: Dictionary = {}
static var _gold: Dictionary = {}
static var _materials: Dictionary = {}
static var _cost_rarity: Dictionary = {}
static var _tickets: Dictionary = {}
static var _disassemble: Dictionary = {}       ## 稀有度 id -> [{"id", "min", "max", "per_level"}]
## 随机词条(任务 85):
##   _affix_count      稀有度 id -> 固定规则的行数，散件另查 variable.lines
##   _affix_pool       词条池, 按配置里的顺序: [{"id", "stat", "min", "max", "per_level", "weight", "slots": Array(空 = 什么部位都行), "rarities": Array(空 = 什么稀有度都行)}]
##   _affix_repeat     一件装备上同一种属性能不能出几条
##   _affix_gold / _affix_materials / _affix_rarity   变换的花费(写法同强化的花费, 没有 per_plus)
##   _affix_locks      稀有度 id -> 最多锁几条(没写的稀有度 = 条数 - 1)
## 代价配置无效时停用整组，避免给玩家发放不需要付出代价的加成。
static var _surges: Dictionary = {}
static var _pacts: Dictionary = {}
static var _variation := VariableAffixes.new()
static var _epic_pairs := {}
static var _affix_count: Dictionary = {}
static var _affix_pool: Array[Dictionary] = []
static var _affix_by_id := {}
static var _affix_repeat := false
static var _affix_gold: Dictionary = {}
static var _affix_materials: Array[Dictionary] = []
static var _affix_rarity: Dictionary = {}
static var _affix_locks: Dictionary = {}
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
	else:
		var data = JSON.parse_string(f.get_as_text())
		if not (data is Dictionary):
			_fail("%s 不是一个 JSON 对象" % PATH)
		else:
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
	_gold.clear()
	_materials.clear()
	_cost_rarity.clear()
	_tickets.clear()
	_disassemble.clear()
	_variation = VariableAffixes.new()
	_pacts.clear()
	_surges.clear()
	_epic_pairs.clear()
	_affix_count.clear()
	_affix_pool.clear()
	_affix_by_id.clear()
	_affix_repeat = false
	_affix_gold.clear()
	_affix_materials.clear()
	_affix_rarity.clear()
	_affix_locks.clear()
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
	_check_keys(data, ["wear", "repair", "enhance", "amplify", "disassemble", "affix"], "配置文件")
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
	# 强化 / 增幅: 两套表, 读法一样
	_parse_forge(data.get("enhance", {}), Kind.ENHANCE)
	_parse_forge(data.get("amplify", {}), Kind.AMPLIFY)
	# 分解
	var dis = data.get("disassemble", {})
	if not (dis is Dictionary):
		_fail("disassemble 不是一个对象")
		dis = {}
	_parse_disassemble(dis)
	# 随机词条
	_parse_affix(data.get("affix", {}))
	for entry in _affix_pool:
		_affix_by_id[entry.id] = entry

## 一套强化 / 增幅的表(文件头的 enhance / amplify): levels / stats / cost / ticket。raw 不是对象时记一条错误, 这一套是空的(什么都不能强化)
static func _parse_forge(raw, kind: int) -> void:
	var name: String = KIND_NAMES[kind]
	_levels[kind] = {}
	_stats[kind] = {}
	_gold[kind] = {}
	_materials[kind] = []
	_cost_rarity[kind] = {}
	_tickets[kind] = ""
	if not (raw is Dictionary):
		if raw != null:
			_fail("%s 不是一个对象" % name)
		return
	_check_keys(raw, ["levels", "stats", "cost", "ticket"], name)
	_parse_levels(raw.get("levels", {}), kind)
	_parse_stats(raw.get("stats", {}), kind)
	_parse_cost(raw.get("cost", {}), kind)
	# 保护券: 一种材料
	var ticket = raw.get("ticket", "")
	if ticket is String:
		if ticket != "":
			var def := ItemDB.item(ticket) if ItemDB.has(ticket) else null
			if def == null or def.type != ItemDef.Type.MATERIAL:
				_fail("%s.ticket: 要是一种材料的道具 id(保护券): '%s'" % [name, ticket])
			else:
				_tickets[kind] = ticket
	elif ticket != null:
		_fail("%s.ticket 要是一个不为空的文字(保护券的道具 id): '%s'" % [name, str(ticket)])
	# 写了"用券"的那一步, 得配了保护券才用得上
	for slot in _levels[kind]:
		var steps: Array = _levels[kind][slot]
		for i in steps.size():
			if not (steps[i]["ticket"] as Dictionary).is_empty() and _tickets[kind] == "":
				_fail("%s.levels.%s 的第 %d 步写了 ticket(用保护券的那一步), 但 %s.ticket 没有配保护券是哪种道具, 这一步的 ticket 当没写" % [name, str(slot), i + 1, name])
				steps[i]["ticket"] = {}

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

## 一张强化 / 增幅的表: 部位 id -> 每一步。一步写坏了表到它前面为止(第 n 项必须是"强化到 +n")
static func _parse_levels(raw, kind: int) -> void:
	var name: String = KIND_NAMES[kind]
	if not (raw is Dictionary):
		_fail("%s.levels 不是一个对象" % name)
		return
	for slot in raw:
		var id := str(slot)
		var where := "%s.levels.%s" % [name, id]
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
			_levels[kind][id] = steps

## fail / by 两个键: 返回 {"fail": Fail, "by": int}(都不写是 none / 1); 写坏了记一条错误、返回空字典。
## 一步自己和它"用券"的那一步(任务 84, ticket)共用
static func _parse_fail(v: Dictionary, where: String) -> Dictionary:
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
	return {"fail": fail, "by": by}

## 一步: {"chance": {稀有度 / default: 成功率}, "fail": Fail, "by": 降几级, "ticket": 用了保护券的那一步 {"fail", "by"}(空 = 没有写)};
## 写坏了返回空字典。ticket 里 fail / by 至少要写一样(都没写等于没有"用券"的写法); 没写的照这一步自己的——
## 只写了 by 的 = 用券失败时降 by 级(drop; "失败不碎、少降几级"), 只写了 fail 的降几级照这一步自己的
static func _parse_step(v, where: String) -> Dictionary:
	if not (v is Dictionary):
		_fail("%s 不是一个对象" % where)
		return {}
	_check_keys(v, ["chance", "fail", "by", "ticket"], where)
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
	var own := _parse_fail(v, where)
	if own.is_empty():
		return {}
	var ticket := {}
	if v.has("ticket"):
		if not (v["ticket"] is Dictionary):
			_fail("%s 的 ticket 不是一个对象(用保护券的那一步: 写 fail / by): '%s'" % [where, str(v["ticket"])])
			return {}
		# fail / by 至少要写一样; 只写了不认识的键的, 上面那几条报过就够了, 不再报"什么都没写"
		var t: Dictionary = v["ticket"]
		var unknown := false
		for k in t:
			if k != "fail" and k != "by":
				_fail("%s 的 ticket 里有不认识的字段 '%s'(可以写的是 fail / by)" % [where, str(k)])
				unknown = true
		if unknown:
			return {}
		if not (t.has("fail") or t.has("by")):
			_fail("%s 的 ticket 里 fail / by 至少要写一样(用保护券的那一步失败的后果; 不想要这一种写法的把 ticket 整个去掉)" % where)
			return {}
		ticket = _parse_fail(t, "%s 的 ticket" % where)
		if ticket.is_empty():
			return {}
		# 没写的照这一步自己的: 只写了 by 的 = 用券失败时降 by 级(drop), 只写了 fail 的降几级照这一步自己的
		if not t.has("fail"):
			ticket["fail"] = Fail.DROP if t.has("by") else own["fail"]
		if not t.has("by"):
			ticket["by"] = own["by"]
	return {"chance": chance, "fail": own["fail"], "by": own["by"], "ticket": ticket}

## 强化 / 增幅的属性表: 部位 id -> {per_level: {属性: 每级加多少}, ramp}。增幅的只能写四维(红字, 任务 84)
static func _parse_stats(raw, kind: int) -> void:
	var name: String = KIND_NAMES[kind]
	if not (raw is Dictionary):
		_fail("%s.stats 不是一个对象" % name)
		return
	for slot in raw:
		var id := str(slot)
		var where := "%s.stats.%s" % [name, id]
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
			if kind == Kind.AMPLIFY and not ItemDB.AMPLIFY_KINDS.has(k):
				_fail("%s 的 per_level 里只能写四维(红字: %s): '%s'" % [where, str(ItemDB.AMPLIFY_KINDS), str(k)])
			elif ItemDB.STAT_INFO.has(k):
				per_level[k] = _number(per[k], "%s 的 per_level.%s" % [where, str(k)], 0.0)
			else:
				_fail("%s 的 per_level 里不认识的属性 '%s'(可以用的是 %s)" % [where, str(k), str(ItemDB.STAT_INFO.keys())])
		if per_level.is_empty():
			continue
		_stats[kind][id] = {"per_level": per_level, "ramp": _number(v.get("ramp", 0.0), "%s 的 ramp" % where, 0.0)}

## 强化 / 增幅的花费: 金币、材料、稀有度倍率
static func _parse_cost(raw, kind: int) -> void:
	var name: String = KIND_NAMES[kind]
	if not (raw is Dictionary):
		if raw != null:
			_fail("%s.cost 不是一个对象" % name)
		return
	_check_keys(raw, ["gold", "materials", "rarity"], "%s.cost" % name)
	_gold[kind] = _rule(raw.get("gold", {}), "%s.cost.gold" % name)
	var list = raw.get("materials", [])
	if not (list is Array):
		_fail("%s.cost.materials 不是一个数组" % name)
		list = []
	for m in list:
		if not (m is Dictionary):
			_fail("%s.cost.materials 里的一项不是一个对象: %s" % [name, str(m)])
			continue
		var item_id := str(m.get("id", ""))
		var where := "%s.cost.materials[%s]" % [name, item_id]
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
		(_materials[kind] as Array).append(rule)
	_cost_rarity[kind] = _scales(raw.get("rarity", {}), "%s.cost.rarity" % name)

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
			if entries.any(func(kept: Dictionary) -> bool: return str(kept["id"]) == item_id):
				_fail("%s: 同一种材料写了两条(个数写成一条的 [最少, 最多])——这一条不收" % label)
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

## 随机词条那一块(文件头的 affix): count / pool / repeat / reroll。整块不写 = 没有装备带词条; raw 不是对象时记一条错误, 这一块是空的
static func _parse_affix(raw) -> void:
	if raw == null:
		return
	if not (raw is Dictionary):
		_fail("affix 不是一个对象(随机词条: count / pool / repeat / reroll)")
		return
	_check_keys(raw, ["count", "pool", "repeat", "reroll", "variable", "epic_pairs"], "affix")
	# 带几条: 稀有度 -> 条数
	var count = raw.get("count", {})
	if not (count is Dictionary):
		_fail("affix.count 不是一个对象(稀有度 -> 这一档的装备带几条)")
		count = {}
	for r in count:
		var id := str(r)
		if not ItemDB.has_rarity(id):
			_fail("affix.count 里没有稀有度 '%s'(可以用的是 %s)" % [id, str(ItemDB.rarities())])
		elif ItemDB.whole_number(count[r], 0):
			_affix_count[id] = int(count[r])
		else:
			_fail("affix.count.%s 要是一个 >= 0 的整数(这一档稀有度的装备带几条随机词条): '%s'" % [id, str(count[r])])
	# 词条池
	var pool = raw.get("pool", [])
	if not (pool is Array):
		_fail("affix.pool 不是一个数组(词条池)")
		pool = []
	for e in pool:
		_parse_affix_entry(e)
	if raw.has("variable"):
		_parse_variable(raw.variable)
	if raw.has("epic_pairs"):
		_parse_pairs(raw.epic_pairs)
	# 一件上同一种属性能不能出几条
	var repeat = raw.get("repeat", false)
	if repeat is bool:
		_affix_repeat = repeat
	else:
		_fail("affix.repeat 只能是 true / false(一件装备上同一种属性能不能出几条): '%s', 当 false" % str(repeat))
	# 配了带几条、池子里却没有这一档能用的词条: 报出来(掷的时候一件也带不上)
	for id in _affix_count:
		if int(_affix_count[id]) > 0 and not _affix_pool.any(func(e: Dictionary) -> bool: return (e["rarities"] as Array).is_empty() or (e["rarities"] as Array).has(id)):
			_fail("affix: %s 的装备带 %d 条随机词条, 词条池里却没有它能用的(哪一条的 rarities 都不含它)" % [str(id), int(_affix_count[id])])
	# 变换
	var reroll = raw.get("reroll", {})
	if not (reroll is Dictionary):
		_fail("affix.reroll 不是一个对象(变换词条的花费 / 最多锁几条)")
		reroll = {}
	else:
		_check_keys(reroll, ["gold", "materials", "rarity", "locks"], "affix.reroll")
	_affix_gold = _two(reroll.get("gold", {}), "affix.reroll.gold")
	var list = reroll.get("materials", [])
	if not (list is Array):
		_fail("affix.reroll.materials 不是一个数组")
		list = []
	for m in list:
		if not (m is Dictionary):
			_fail("affix.reroll.materials 里的一项不是一个对象: %s" % str(m))
			continue
		var item_id := str(m.get("id", ""))
		var where := "affix.reroll.materials[%s]" % item_id
		_check_keys(m, ["id", "base", "per_level"], where)
		var def := ItemDB.item(item_id) if ItemDB.has(item_id) else null
		if def == null or def.type != ItemDef.Type.MATERIAL:
			_fail("%s: 要是一种材料(items.json 里 type 是 material 的道具)" % where)
			continue
		var rule := _two(m, where, false)
		rule["id"] = item_id
		_affix_materials.append(rule)
	_affix_rarity = _scales(reroll.get("rarity", {}), "affix.reroll.rarity")
	var locks = reroll.get("locks", {})
	if not (locks is Dictionary):
		_fail("affix.reroll.locks 不是一个对象(稀有度 -> 最多锁几条)")
		locks = {}
	for r in locks:
		var id := str(r)
		if not ItemDB.has_rarity(id):
			_fail("affix.reroll.locks 里没有稀有度 '%s'(可以用的是 %s)" % [id, str(ItemDB.rarities())])
		elif ItemDB.whole_number(locks[r], 0):
			_affix_locks[id] = int(locks[r])
		else:
			_fail("affix.reroll.locks.%s 要是一个 >= 0 的整数(这一档的装备最多锁几条): '%s'" % [id, str(locks[r])])

## 词条池里的一条 {id, stat, min, max, per_level, weight, slots, rarities}。写坏了报一条、不收
## 额外池使用与原词条相同的校验，不让散件的新属性进入史诗、套装。
static func _parse_variable(data: Variant) -> void:
	if not data is Dictionary:
		_fail("affix.variable 必须是一个对象")
		return
	_check_keys(data, ["lines", "prefixes", "suffixes", "pool", "pacts", "surges"], "affix.variable")
	_variation.parse(data, _fail)
	if data.has("surges"):
		_surges = SurgeRules.parse(data.surges, _fail)
	if data.has("pacts"):
		_pacts = PactAffixes.parse(data.pacts, _fail)
	if not data.get("pool", []) is Array:
		_fail("affix.variable.pool 必须是数组")
		return
	for entry in data.get("pool", []):
		var before := _affix_pool.size()
		_parse_affix_entry(entry)
		if _affix_pool.size() > before:
			var row := _affix_pool.back() as Dictionary
			if row.stat in SurgeRules.KEYS and (_surges.is_empty() or row.per_level != 0 or row.max > 100):
				_fail("%s 需要有效的条件配置和不超过 100 的固定区间" % row.id)
				_affix_pool.pop_back()
				continue
			if row.stat in PactAffixes.KEYS and (_pacts.is_empty() or row.per_level != 0 or row.max >= 100):
				_fail("%s 需要有效的代价配置，固定区间上限须小于 100" % row.id)
				_affix_pool.pop_back()
				continue
			_affix_pool.back()["variable_only"] = true
	for entry in _affix_pool:
		if not _variation.prefixes.has(entry.stat) and not _variation.suffixes.has(entry.stat):
			_fail("affix.variable 需要指定属性 %s 属于前缀还是后缀" % entry.stat)

## 同部位的配套属性固定。独有印记单独按物品 id 取，不进任何随机池。
static func _parse_pairs(raw: Variant) -> void:
	if not raw is Dictionary:
		_fail("affix.epic_pairs 需要部位表")
		return
	for slot: String in raw:
		var pair: Variant = raw[slot]
		if not ItemDB.has_slot(slot) or not pair is Array or pair.size() != 2:
			_fail("affix.epic_pairs.%s 需要合法部位和两条属性" % slot)
			continue
		var selected: Array[Dictionary] = []
		for id: Variant in pair:
			var row := {}
			for candidate in _affix_pool:
				if candidate.id == id:
					row = candidate
					break
			if row.is_empty() or row.get("variable_only", false) or not (row.slots.is_empty() or slot in row.slots) or not (row.rarities.is_empty() or "epic" in row.rarities):
				break
			selected.append(row)
		if selected.size() == 2 and selected[0].stat != selected[1].stat:
			_epic_pairs[slot] = selected
		else:
			_fail("affix.epic_pairs.%s 的词条重复或不适用" % slot)

static func _parse_affix_entry(e) -> void:
	if not (e is Dictionary):
		_fail("affix.pool 里的一项不是一个对象: %s" % str(e))
		return
	var id := str(e.get("id", ""))
	var where := "词条 '%s'" % (id if id != "" else str(e))
	if id == "":
		_fail("%s: 要有 id" % where)
		return
	for other in _affix_pool:
		if str(other["id"]) == id:
			_fail("%s: id 重复了" % where)
			return
	_check_keys(e, ["id", "stat", "min", "max", "per_level", "weight", "slots", "rarities"], where)
	var stat := str(e.get("stat", ""))
	if not ItemDB.STAT_INFO.has(stat):
		_fail("%s 的 stat 要是属性键(ItemDB.STAT_INFO 里的一个): '%s'" % [where, stat])
		return
	if not (ItemDB.whole_number(e.get("min"), 1) and ItemDB.whole_number(e.get("max"), 1) and int(e["min"]) <= int(e["max"])):
		_fail("%s 的 min / max 要是两个 >= 1 的整数、最少不大于最多(数值掷在它们之间): '%s' / '%s'" % [where, str(e.get("min")), str(e.get("max"))])
		return
	var per_level := 0
	if e.has("per_level"):
		if ItemDB.whole_number(e["per_level"], 0):
			per_level = int(e["per_level"])
		else:
			_fail("%s 的 per_level 要是一个 >= 0 的整数(装备每高一级两头各涨多少): '%s'" % [where, str(e["per_level"])])
			return
	var weight := 1.0
	if e.has("weight"):
		var w = e["weight"]
		if not (w is bool) and (w is int or w is float) and is_finite(float(w)) and float(w) > 0.0:
			weight = float(w)
		else:
			_fail("%s 的 weight 要是一个大于 0 的数(抽中的权重, 相对值): '%s'" % [where, str(w)])
			return
	var slots := _affix_filter(e.get("slots", []), "slots", where, ItemDB.has_slot)
	var rarities := _affix_filter(e.get("rarities", []), "rarities", where, ItemDB.has_rarity)
	_affix_pool.append({"id": id, "stat": stat, "min": int(e["min"]), "max": int(e["max"]), "per_level": per_level, "weight": weight, "slots": slots, "rarities": rarities})

## 词条的 slots / rarities 限定: 一个 id 或者它们的数组(不写 / 空的 = 不限)。不认识的 id 报出来、不收; 不是 id 也不是数组报一条、当不限
static func _affix_filter(v, key: String, where: String, known: Callable) -> Array:
	var out: Array = []
	if not (v is Array) and not (v is String):
		_fail("%s 的 %s 要是一个 id 或者它们的数组, 当不限: '%s'" % [where, key, str(v)])
		return out
	var list: Array = v if v is Array else [v]
	for x in list:
		var id := str(x)
		if not known.call(id):
			_fail("%s 的 %s 里没有 '%s', 这一个不收" % [where, key, id])
		elif not out.has(id):
			out.append(id)
	return out

## {"base", "per_level"} 两个数(不写的都是 0): 变换词条的花费。raw 不是对象时记一条错误、按全 0 算; check = 查不认识的键
static func _two(raw, where: String, check := true) -> Dictionary:
	var out := {"base": 0.0, "per_level": 0.0}
	if not (raw is Dictionary):
		if raw != null:
			_fail("%s 不是一个对象" % where)
		return out
	if check:
		_check_keys(raw, ["base", "per_level"], where)
	for key in out:
		out[key] = _number(raw.get(key, 0.0), "%s.%s" % [where, key], 0.0)
	return out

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
	return _scaled(_repair, def.level, 1, def.rarity, _repair["rarity"]) * lost

## 这个部位最多强化到几(它那张表的长度; 没有自己的表用 default 的)。kind = 强化 / 增幅那一张
static func max_plus(slot: String, kind: int = Kind.ENHANCE) -> int:
	ensure_loaded()
	return _steps(slot, kind).size()

## 这件装备能不能强化: 是装备、部位配了强化的属性、那一步还在表里
static func can_enhance(def: ItemDef) -> bool:
	ensure_loaded()
	return def != null and def.type == ItemDef.Type.EQUIPMENT and _stats[Kind.ENHANCE].has(def.slot) and max_plus(def.slot) > 0

## 这件装备能不能增幅(任务 84): 能强化的就行(增幅的加成里带着强化的加成), 增幅的那张表里也得有它这一步
static func can_amplify(def: ItemDef) -> bool:
	ensure_loaded()
	return can_enhance(def) and max_plus(def.slot, Kind.AMPLIFY) > 0

## 这一件走哪一套表(任务 84): 打了红字的是增幅, 别的是强化
static func kind_of(stack: ItemStack) -> int:
	return Kind.AMPLIFY if stack != null and stack.amplified() else Kind.ENHANCE

## 从 plus 强化到 plus + 1 的那一步: {"to": 强化到几, "fail": Fail, "by": 降几级}; 到顶了 / 这个部位没有表是空字典。
## ticket = 用着保护券(任务 84): 这一步有"用券"的写法就按它算, 没有就是它自己。kind = 强化 / 增幅那一张
static func enhance_step(slot: String, plus: int, ticket := false, kind: int = Kind.ENHANCE) -> Dictionary:
	ensure_loaded()
	var steps := _steps(slot, kind)
	if plus < 0 or plus >= steps.size():
		return {}
	var step: Dictionary = steps[plus]
	var fail: int = step["fail"]
	var by: int = step["by"]
	var alt: Dictionary = step["ticket"]
	if ticket and not alt.is_empty():
		fail = int(alt["fail"])
		by = int(alt["by"])
	return {"to": plus + 1, "fail": fail, "by": by}

## 这一步有没有"用券"的写法(任务 84): 写了 ticket 的那一步才用得上保护券
static func step_ticket(slot: String, plus: int, kind: int = Kind.ENHANCE) -> bool:
	ensure_loaded()
	var steps := _steps(slot, kind)
	if plus < 0 or plus >= steps.size():
		return false
	return not (steps[plus]["ticket"] as Dictionary).is_empty()

## 保护券是哪种道具(任务 84; "" = 这一套没有配保护券)
static func ticket_item(kind: int = Kind.ENHANCE) -> String:
	ensure_loaded()
	return str(_tickets[kind])

## 从 plus 强化到 plus + 1 的成功率(0 ~ 100): 按稀有度查那一步的表; 到顶了是 0(用不用保护券都一样)
static func enhance_chance(slot: String, plus: int, rarity: String, kind: int = Kind.ENHANCE) -> float:
	ensure_loaded()
	var steps := _steps(slot, kind)
	if plus < 0 or plus >= steps.size():
		return 0.0
	return _scale(steps[plus]["chance"], rarity)

## 强化到 +n 一共多加的属性(键 -> 整数); 没强化 / 这个部位没配是空的
static func enhance_stats(slot: String, plus: int) -> Dictionary:
	ensure_loaded()
	return _level_stats(Kind.ENHANCE, slot, plus)

## 增幅到 +n 的红字加多少(任务 84): {stat: 整数}, stat 是这一件的红字是哪一种四维(ItemDB.AMPLIFY_KINDS 里的一个);
## 没增幅 / 这个部位没配红字的表 / 表里没写这一种是空的
static func amplify_stats(slot: String, plus: int, stat: String) -> Dictionary:
	var out := {}
	if plus <= 0 or stat == "":
		return out
	var all := _level_stats(Kind.AMPLIFY, slot, plus)
	if all.has(stat):
		out[stat] = all[stat]
	return out

## 一套表里 +n 一共多加的属性: 键 -> 整数; +0 / 这个部位在这套表里没配是空的
static func _level_stats(kind: int, slot: String, plus: int) -> Dictionary:
	ensure_loaded()
	var out := {}
	var table: Dictionary = _stats[kind]
	if plus <= 0 or not table.has(slot):
		return out
	var rule: Dictionary = table[slot]
	# 每一级加 per_level x (1 + ramp x (那一级 - 1)): 加起来是 per_level x (n + ramp x n(n-1)/2)
	var k := float(plus) + float(rule["ramp"]) * float(plus) * float(plus - 1) / 2.0
	for key in rule["per_level"]:
		out[key] = roundi(float(rule["per_level"][key]) * k)
	return out

## 把 def 从 plus 强化到 plus + 1 的花费: {"gold": 金币, "materials": {材料 id: 个数}}。到顶了(按传进来的那一张表算)/ 这件装备不能强化都是 0。
## kind = 强化 / 增幅那一张(增幅的花费是它自己的)
static func enhance_cost(def: ItemDef, plus: int, kind: int = Kind.ENHANCE) -> Dictionary:
	ensure_loaded()
	var out := {"gold": 0, "materials": {}}
	if not can_enhance(def) or enhance_step(def.slot, plus, false, kind).is_empty():
		return out
	out["gold"] = _scaled(_gold[kind], def.level, plus + 1, def.rarity, _cost_rarity[kind])
	for m in _materials[kind]:
		if plus + 1 >= int(m["from"]):
			var n := _scaled(m, def.level, plus + 1, def.rarity, _cost_rarity[kind])
			if n > 0:
				out["materials"][str(m["id"])] = n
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
	if HuntDB.price(def.id) > 0:
		out.append({"id": HuntDB.SEAL, "min": 1, "max": 1})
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
			got[o["id"]] = int(got.get(o["id"], 0)) + n   # 同一种材料出现两条的话加在一起(读表的时候已经报过重复)
	return got

# ---------------------------------------------------------------- 随机词条(任务 85)
## 这一档稀有度的装备带几条随机词条; 没配是 0
static func affix_count(rarity: String) -> int:
	ensure_loaded()
	return int(_affix_count.get(rarity, 0))

## 基础品质与随机前后缀只用于非史诗散件。
static func surge_rule(key: String) -> int:
	ensure_loaded()
	return int(_surges.get(key, 0))

static func pact_rule(key: String) -> int:
	ensure_loaded()
	return int(_pacts.get(key, 0))

static func variable(def: ItemDef) -> bool:
	ensure_loaded()
	return _variation.accepts(def)

static func signature(def: ItemDef) -> bool:
	ensure_loaded()
	return def != null and def.rarity == "epic" and def.type == ItemDef.Type.EQUIPMENT and def.set_id.is_empty() and _epic_pairs.has(def.slot)

static func rolls_on_grant(def: ItemDef) -> bool:
	return variable(def) or signature(def)

static func mechanic(stat: String) -> bool:
	return ArtAffixes.special(stat) or stat in PactAffixes.KEYS or stat in SurgeRules.KEYS

static func line_range(def: ItemDef) -> Vector2i:
	if variable(def):
		return _variation.limits(def)
	var n := affix_count(def.rarity) if def != null and def.type == ItemDef.Type.EQUIPMENT else 0
	return Vector2i(n,n)

## 上限也用于读档校验，避免把同一稀有度合法的多行装备截断。
static func affix_lines(def: ItemDef) -> int:
	return line_range(def).y

static func can_roll_blank(stack: ItemStack) -> bool:
	return stack != null and stack.affixes.is_empty() and stack.quality == 0 and not stack.legacy_roll and variable(stack.def) and not affix_pool_for(stack.def).is_empty()

## 仅在发放新装备时调用。预览、穿脱、回购、拾取、存读档都不重新生成。
## original_roll 表示这一路来源原本就要给套装附加随机词条。
static func generate(def: ItemDef, rng: RandomNumberGenerator = null, original_roll := false) -> ItemStack:
	var stack := ItemStack.new(def)
	if signature(def):
		var span := EpicMarks.bounds(def)
		stack.epic_roll = rng.randi_range(span.x, span.y) if rng != null else randi_range(span.x, span.y)
		stack.affixes = roll_affixes(def, rng)
	elif variable(def):
		stack.roll_quality(rng)
		if WhiteSockets.accepts(def):
			stack.sockets = WhiteSockets.roll(rng)
		else:
			stack.affixes = roll_affixes(def, rng)
	elif original_roll:
		stack.affixes = roll_affixes(def, rng)
	return stack

## 训练架试穿与悬停演示固定属性的下限，不消耗随机数。
static func sample(def: ItemDef) -> ItemStack:
	var piece := ItemStack.new(def)
	if signature(def):
		piece.epic_roll = EpicMarks.bounds(def).x
		for row: Dictionary in affix_pool_for(def):
			piece.affixes.append({"id":row.id, "value":roll_range(row, def).x, "locked":false})
	return piece

static func rolled_name(stack: ItemStack) -> String:
	ensure_loaded()
	if stack == null or stack.def == null:
		return ""
	var id := RuneWords.on_piece(stack)
	var base := _variation.title(stack)
	return base if id.is_empty() else base + " · " + RuneWords.title(id)

static func affix_modifier(key: String) -> String:
	ensure_loaded()
	return _variation.prefixes.get(key, _variation.suffixes.get(key, ""))

static func affix_side(entry: Dictionary) -> String:
	ensure_loaded()
	return I18n.t("Prefix") if _variation.prefixes.has(entry.stat) else I18n.t("Suffix")

static func affix_perfect(line: Dictionary, def: ItemDef) -> bool:
	var e := affix_entry(str(line.get("id", "")))
	if e.is_empty() or not rolls_on_grant(def):
		return false
	var bounds := roll_range(e, def)
	return bounds.y > bounds.x and line.get("value") == bounds.y

static func affix_caption(line: Dictionary, def: ItemDef, job := "", legacy := false) -> String:
	var text := affix_line_text(line, job)
	if text.is_empty() or legacy or not rolls_on_grant(def):
		return text
	var e := affix_entry(str(line.id))
	var bounds := roll_range(e, def)
	if signature(def):
		return "%s  [%d–%d]" % [text, bounds.x, bounds.y]
	if def.rarity in ["uncommon", "rare"]:
		text = "T%d · %s" % [affix_tier(e, def, line.value), text]
	if e.stat in PactAffixes.KEYS or e.stat in SurgeRules.KEYS:
		return "%s  [%d–%d]" % [text, bounds.x, bounds.y]
	var tag := I18n.t("Rare technique") if ArtAffixes.special(e.stat) else affix_side(e)
	return "%s · %s  [%s–%s]" % [tag, text, I18n.num(bounds.x), I18n.num(bounds.y)]

## 词条 id 在池子里的那一条({id, stat, min, max, per_level, weight, slots, rarities}); 没有返回空字典
static func affix_entry(id: String) -> Dictionary:
	ensure_loaded()
	return _affix_by_id.get(id,{})

## def 这一件能抽到的词条: 池子里部位、稀有度都对得上的那几条, 按配置里的顺序。不是装备的是空的
static func affix_pool_for(def: ItemDef) -> Array[Dictionary]:
	if signature(def):
		return _epic_pairs[def.slot].duplicate()
	if variable(def):
		if def.rarity == "common":
			return []
		if def.rarity == "uncommon":
			return _eligible(def).filter(func(e: Dictionary) -> bool: return e.rarities.has("uncommon") and not e.rarities.has("rare") and not mechanic(e.stat))
	return _eligible(def)

## 原部位、品质筛选仍用来校验旧存档，不能据此给新装备生成旧词条。
static func _eligible(def: ItemDef) -> Array[Dictionary]:
	ensure_loaded()
	var out: Array[Dictionary] = []
	if def == null or def.type != ItemDef.Type.EQUIPMENT:
		return out
	for e in _affix_pool:
		var slots: Array = e["slots"]
		if e.get("variable_only", false) and not _variation.accepts(def):
			continue
		var rarities: Array = e["rarities"]
		if (slots.is_empty() or slots.has(def.slot)) and (rarities.is_empty() or rarities.has(def.rarity)):
			out.append(e)
	return out

## 词条 e 在装备等级 level 时的数值范围 [最少, 最多]: 配置的两头各加上 per_level x (等级 - 1)
static func affix_range(e: Dictionary, level: int) -> Vector2i:
	var extra := int(e["per_level"]) * maxi(level - 1, 0)
	return Vector2i(int(e["min"]) + extra, int(e["max"]) + extra)

## 按可取的整数划三档，短区间跳过不存在的档位。蓝装裁掉最高档。
static func affix_tier(e: Dictionary, def: ItemDef, value: int) -> int:
	var span := affix_range(e, def.level)
	var width := span.y - span.x
	if width <= 0:
		return 1
	return 1 + roundi(2.0 * (clampi(value, span.x, span.y) - span.x) / width)

static func roll_range(e: Dictionary, def: ItemDef) -> Vector2i:
	var span := affix_range(e, def.level)
	if variable(def) and def.rarity == "uncommon" and span.x < span.y:
		span.y = span.x + ceili(0.75 * (span.y - span.x)) - 1
	return span

static func _line(e: Dictionary, def: ItemDef, rng: RandomNumberGenerator) -> Dictionary:
	var r := roll_range(e, def)
	var value := rng.randi_range(r.x, r.y) if rng != null else randi_range(r.x, r.y)
	return {"id": str(e.id), "value": value, "locked": false}

## 紫色散件至少一条机制。只在抽完全是基础属性时补位，不碰被锁的行。
static func _ensure_mechanic(def: ItemDef, lines: Array[Dictionary], rng: RandomNumberGenerator) -> void:
	if not variable(def) or def.rarity != "rare":
		return
	var taken := {}
	var index := -1
	for i in lines.size():
		var stat := _stat_of(lines[i].id)
		if mechanic(stat):
			return
		taken[stat] = true
		if not lines[i].get("locked", false):
			index = i
	if index < 0:
		return
	taken.erase(_stat_of(lines[index].id))
	var choices := affix_pool_for(def).filter(func(e: Dictionary) -> bool: return mechanic(e.stat) and not PactAffixes.conflicts(e.stat, taken))
	if not choices.is_empty():
		choices = _variation.balance(choices, taken)
		lines[index] = _line(choices[_weighted_pick(choices, rng)], def, rng)

## 给 def 掷它该带的随机词条: [{"id", "value", "locked": false}], 按先后顺序; 不带词条(没配 / 池子里没有它能用的)是空的。
## 一件上同一种属性不出两条(repeat 开着才允许; 池子不够挑的时候顾不上), 数值是它这个等级的范围里的一个整数。
## rng 不传就用全局的随机数
static func roll_affixes(def: ItemDef, rng: RandomNumberGenerator = null) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var taken := {}
	var n := _variation.count(def, rng) if variable(def) else affix_lines(def)
	if signature(def):
		for row: Dictionary in affix_pool_for(def):
			out.append(_line(row, def, rng))
		return out
	for i in n:
		var line := _draw_affix(def, taken, "", rng)
		if line.is_empty():
			break
		out.append(line)
		taken[_stat_of(str(line["id"]))] = true
	_ensure_mechanic(def, out, rng)
	return out

## 史诗只重掷配套属性的数值，印记与词条种类不变。旧版异构装备不重铸。
## 变换这一件没锁的词条(花钱在 Inventory.reroll_affixes): 锁着的行原样留着, 没锁的每行换一条新的——新的尽量不和别的行、
## 也不和自己原来是同一种属性(池子够的时候)。返回 {"lines": 新的几条(和原来的次序一样), "changed": 换了几条}。
## 换不动的行(这一件现在能用的词条一条都没有——配置改过)留着原来的, 不算换过
static func reroll_affixes(stack: ItemStack, rng: RandomNumberGenerator = null) -> Dictionary:
	if stack.legacy_roll or (signature(stack.def) and stack.affixes.any(func(line: Dictionary) -> bool: return not affix_entry(line.id) in affix_pool_for(stack.def))):
		return {"lines": stack.affixes.duplicate(true), "changed": 0}
	var out: Array[Dictionary] = []
	var changed := 0
	var taken := {}
	for line in stack.affixes:
		if bool(line.get("locked", false)):
			taken[_stat_of(str(line["id"]))] = true   # 锁着的行占着它的属性
	for line in stack.affixes:
		if bool(line.get("locked", false)):
			out.append(line.duplicate())
			continue
		var fresh := _line(affix_entry(line.id), stack.def, rng) if signature(stack.def) else _draw_affix(stack.def, taken, _stat_of(str(line["id"])), rng)
		if fresh.is_empty():
			out.append(line.duplicate())
			continue
		out.append(fresh)
		changed += 1
		taken[_stat_of(str(fresh["id"]))] = true
	_ensure_mechanic(stack.def, out, rng)
	return {"lines": out, "changed": changed}

## 这一件最多能锁几条(变换的时候锁着的不换): 配置的 locks 里它这一档写了的, 没写 = 条数 - 1(至少留一条会变); 夹到 0 ~ 它自己的条数 - 1
static func affix_lock_limit(stack: ItemStack) -> int:
	ensure_loaded()
	var lines := stack.affixes.size()
	if lines <= 1:
		return 0
	return clampi(int(_affix_locks.get(stack.def.rarity, lines - 1)), 0, lines - 1)

## 变换 def 的词条要花多少: {"gold": 金币, "materials": {材料 id: 个数}} = ceil((base + per_level x (等级 - 1)) x 稀有度倍率)。不带词条的装备是 0
static func affix_reroll_cost(def: ItemDef) -> Dictionary:
	ensure_loaded()
	var out := {"gold": 0, "materials": {}}
	if affix_lines(def) <= 0:
		return out
	out["gold"] = _scaled(_affix_gold, def.level, 1, def.rarity, _affix_rarity)
	for m in _affix_materials:
		var n := _scaled(m, def.level, 1, def.rarity, _affix_rarity)
		if n > 0:
			out["materials"][str(m["id"])] = n
	return out

## 一条词条写成一行(已翻译): "Strength +8"; 词条不认识了是空串
static func affix_line_text(line: Dictionary, job := "") -> String:
	var e := affix_entry(str(line.get("id", "")))
	if e.is_empty():
		return ""
	if e.stat in SurgeRules.KEYS:
		return SurgeText.line(e.stat, I18n.num(int(line.get("value",0))))
	if e.stat in PactAffixes.KEYS:
		return PactText.line(e.stat, I18n.num(int(line.get("value", 0))))
	return "%s %s" % [ArtText.label(e.stat, job), ArtText.value(e.stat, int(line.get("value", 0)))]

## 存档里一件装备的词条整理成信得过的(SaveDB 用), 返回 [{"id", "value", "locked"}]:
##   每一条要是一个 {"id", "value"}; 词条要在池子里、这一件的部位 / 稀有度用得上(不认识的丢掉); 数值要是它这个等级范围里的整数
##   (不是整数按最少的算, 越界的夹回来); 比这一档带的条数多的丢掉; 不重复的时候同一种属性留最先的一条; 锁着的比能锁的多, 多出来的解开。
## 有问题的每一样报一条(fail 收), 没有问题的原样留着。raw 不是数组 = 当没有词条
static func fix_affixes(def: ItemDef, raw: Variant, where: String, fail: Callable, legacy := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not (raw is Array):
		fail.call("%s: %s 的词条不是一个列表, 当没有词条" % [where, def.id])
		return out
	var pool := _eligible(def) if legacy else affix_pool_for(def)
	var keep := (3 if def.rarity == "epic" else 2) if legacy else affix_lines(def)
	var seen := {}
	for i in raw.size():
		var what := "%s: %s 的第 %d 条词条" % [where, def.id, i + 1]
		if out.size() >= keep:
			# 按留下了的条数算: 前面丢掉几条坏的不占名额
			fail.call("%s这一档的装备只带 %d 条, 多出来的丢掉" % [what, keep])
			break
		var e = raw[i]
		if not (e is Dictionary):
			fail.call("%s不是一个对象('%s'), 丢掉" % [what, str(e)])
			continue
		var entry := affix_entry(str(e.get("id", "")))
		if entry.is_empty() or not pool.has(entry):
			fail.call("%s('%s')不认识了, 或者这一件的部位 / 稀有度用不上, 丢掉" % [what, str(e.get("id", ""))])
			continue
		var stat := str(entry["stat"])
		if not _affix_repeat and seen.has(stat):
			fail.call("%s和前面的一条是同一种属性('%s'), 丢掉" % [what, stat])
			continue
		var r := affix_range(entry, def.level) if legacy else roll_range(entry, def)
		var value := r.x
		if ItemDB.whole_number(e.get("value"), 1):
			value = int(e["value"])
			if value < r.x or value > r.y:
				fail.call("%s的数值(%d)不在 %d ~ %d 里, 夹回来" % [what, value, r.x, r.y])
				value = clampi(value, r.x, r.y)
		else:
			fail.call("%s的数值('%s')不是一个 >= 1 的整数, 按最少的 %d 算" % [what, str(e.get("value")), r.x])
		var locked: Variant = e.get("locked", false)
		if not (locked is bool):
			fail.call("%s的锁定('%s')不是 true / false, 当没锁" % [what, str(locked)])
			locked = false
		out.append({"id": str(entry["id"]), "value": value, "locked": locked})
		seen[stat] = true
	# 锁着的超过了能锁的条数(同 affix_lock_limit): 排在后面的解开
	var probe := ItemStack.new(def)
	probe.affixes = out
	var limit := affix_lock_limit(probe)
	var held := 0
	for line in out:
		if not bool(line["locked"]):
			continue
		held += 1
		if held > limit:
			line["locked"] = false
			fail.call("%s: %s 锁着 %d 条, 这一档最多锁 %d 条, 多出来的解开" % [where, def.id, held, limit])
	return out

## 抽一条新词条: taken = 这一件上别的行已经是哪种属性(不重复的时候避开), avoid = 还要避开的一种(被换掉的那一条原来的)。
## 避不开的时候让步: 先只避开别的行, 再什么都不避。这一件能用的词条一条都没有返回空字典
static func _draw_affix(def: ItemDef, taken: Dictionary, avoid: String, rng: RandomNumberGenerator) -> Dictionary:
	var pool := affix_pool_for(def)
	if variable(def) and not taken.is_empty():
		pool = pool.filter(func(row: Dictionary) -> bool: return not PactAffixes.conflicts(row.stat, taken))
	if pool.is_empty():
		return {}
	var candidates: Array[Dictionary] = []
	if not _affix_repeat:
		for e in pool:
			if not taken.has(str(e["stat"])) and str(e["stat"]) != avoid:
				candidates.append(e)
		if candidates.is_empty():
			for e in pool:
				if not taken.has(str(e["stat"])):
					candidates.append(e)
	if candidates.is_empty():
		candidates = pool
	if variable(def):
		candidates = _variation.balance(candidates, taken)
	var e := candidates[_weighted_pick(candidates, rng)]
	return _line(e, def, rng)

## 按权重从几条候选里抽一条的下标(权重越大的越容易抽中)
static func _weighted_pick(candidates: Array[Dictionary], rng: RandomNumberGenerator) -> int:
	var total := 0.0
	for e in candidates:
		total += float(e["weight"])
	var x := (rng.randf() if rng != null else randf()) * total
	var upto := 0.0
	for i in candidates.size():
		upto += float(candidates[i]["weight"])
		if x < upto:
			return i
	return candidates.size() - 1

## 词条 id 是哪一种属性(池子里没有的是空串)
static func _stat_of(id: String) -> String:
	var e := affix_entry(id)
	return "" if e.is_empty() else str(e["stat"])

## 这个部位的表(没有自己的用 default 的)
static func _steps(slot: String, kind: int = Kind.ENHANCE) -> Array:
	var table: Dictionary = _levels[kind]
	return table.get(slot, table.get(DEFAULT_KEY, []))

## 一条花费规则在装备等级 level、目标等级 target、稀有度 rarity 下是多少:
## ceil((base + per_level x (等级 - 1)) x (1 + per_plus x (目标等级 - 1)) x 稀有度倍率); rarity 是自己那张表(修理的 / 强化或增幅的 cost.rarity)
static func _scaled(rule: Dictionary, level: int, target: int, rarity: String, table: Dictionary) -> int:
	var n := (float(rule.get("base", 0.0)) + float(rule.get("per_level", 0.0)) * float(maxi(level, 1) - 1)) \
		* (1.0 + float(rule.get("per_plus", 0.0)) * float(maxi(target, 1) - 1)) * _scale(table, rarity)
	# 本该是整数的数可能算成 6.000000000000001(浮点误差), 直接向上取整就成了 7: 先减掉一点点
	return ceili(n - 0.000001)
