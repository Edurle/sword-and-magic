class_name ShopDB
extends RefCounted
## 商店配置(data/shops.json)的读取、校验和查询: 金币的规则(名字 / 颜色 / 上限, 卖给商店能得多少)和商店里卖什么。
## 只放数据, 不依赖场景节点。钱和买卖的规则在 Inventory 里, 商店窗口在 ShopUI 里。
##
## 配置文件的结构:
##   gold        金币: {"name": "Gold", "color": "#ffd96a", "max": 200000000, "image": {"image": "res://assets/drops/gold.png", "scale": 2.74}}
##     name / color   金币的名字(英文原文, 翻译键)和颜色(#rrggbb); 界面上写在钱的旁边
##     max            人物身上最多带多少(和 DNF 一样有上限; 捡金币到了上限就捡不动了, 见 Inventory.add_gold)
##     image          可选(任务 44): 地上的金币堆摆的那张图(底边对着脚底; 按文件的尺寸画, 要缩放写 scale): 一段路径, 或者
##                    {"image": 路径, "scale": 倍数}(写法见 Art 的文件头); 不写 = 程序画的一小堆金币(见 GroundGold)
##   sell_ratio  卖给商店得多少钱 = 道具的定价(items.json 的 price) x 它。0.25 = 定价的四分之一
##   buyback_max 一家商店最多记着几条卖出去的东西(回购用): 超了最旧的挤掉
##   shops       商店, 每家:
##       {"id": "general_store", "name": "General Store", "services": ["repair"], "goods": [{"id": "potion_hp_small"}, {"id": "iron_sword", "price": 100}]}
##     services 可选: 这家商店除了买卖还办的事(界面 ShopUI 多出来的页), 可以写 repair(修理)/ enhance(强化)/ disassemble(分解)/ reroll(转换随机词条, 任务 85)/ imprint(首领刻印),
##               规则在 GearDB; 不写 = 只买卖
##     goods 里一件货: id 是道具的 id(items.json); price 可选, 这家商店卖它的价钱, 不写 = 道具自己的定价。
##     货里只存道具的 id(要用的时候再问 ItemDB, 见 Shop.item): 道具表重新读过以后这里不会指着旧的对象
##   哪个 NPC 开哪家商店写在城镇的配置里(摆设的 shop: {"kind": "npc", ..., "shop": 商店的 id}, 见 TownDB)
##
## 定价为 0 的道具商店不收(卖不了, 也进不了回购), 对应 DNF 里"没有商店出售价格"的东西。
## 想加一家商店: 往 shops 里加一份, 再在城镇的配置里(data/towns.json)给一个 NPC 写上它的 id。
## name 写英文: 英文原文就是翻译键, 别的语言写在 data/i18n/world.csv(见 I18n), 显示的时候才翻译。
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

## 一家商店
class Shop:
	var id := ""
	var display_name := ""
	## 卖的东西, 按配置里的顺序: [{"id": 道具的 id, "price": 这家商店卖它的价钱}]
	var goods: Array[Dictionary] = []
	## 除了买卖还办的事(GearDB.SERVICES 里的几个: repair / enhance / disassemble / reroll / imprint), 按配置里的顺序
	var services: Array[String] = []

	## 这家商店办不办某种服务(GearDB.SERVICES 里的一个)
	func offers(service: String) -> bool:
		return services.has(service)

	## 第 index 件货是什么道具(问 ItemDB); 越界返回 null
	func item(index: int) -> ItemDef:
		if index < 0 or index >= goods.size():
			return null
		return ItemDB.item(str(goods[index]["id"]))

## 配置里没写 gold 时: 金币叫什么 / 什么颜色 / 最多带多少
const DEFAULT_GOLD_NAME := "Gold"
const DEFAULT_GOLD_COLOR := Color("ffd96a")
const DEFAULT_GOLD_MAX := 200000000

const PATH := "res://data/shops.json"

static var _shops: Dictionary = {}          ## id -> Shop
static var _order: Array[String] = []       ## id, 按配置里的顺序
static var _gold_name := DEFAULT_GOLD_NAME
static var _gold_color := DEFAULT_GOLD_COLOR
static var _gold_max := DEFAULT_GOLD_MAX
## 地上的金币堆的图("" = 程序画的)
static var _gold_image := ""
## 金币堆的图怎么画(Art.parse 整理过的: 路径 + scale 等); 空 = 程序画的
static var _gold_visual: Dictionary = {}
## 卖给商店的钱 = 定价 x 它
static var _sell_ratio := 0.0
static var _buyback_max := 1
## 读取时发现的配置错误
static var errors: PackedStringArray = []
static var _loaded := false

## 第一次用到的时候读配置; 读过了就什么都不做
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	# 校验要用到道具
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
		push_warning("ShopDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_shops.clear()
	_order.clear()
	_gold_name = DEFAULT_GOLD_NAME
	_gold_color = DEFAULT_GOLD_COLOR
	_gold_max = DEFAULT_GOLD_MAX
	_gold_image = ""
	_gold_visual = {}
	_sell_ratio = 0.0
	_buyback_max = 1
	errors = PackedStringArray()
	_loaded = false

# ---------------------------------------------------------------- 读取
## 字典里有没有不认识的键(拼错字段名时不会被悄悄忽略)
static func _check_keys(raw: Dictionary, allowed: Array, where: String) -> void:
	for k in raw:
		if not allowed.has(k):
			_fail("%s 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(allowed)])

static func _parse(data: Dictionary) -> void:
	_check_keys(data, ["gold", "sell_ratio", "buyback_max", "shops"], "配置文件")
	var gold = data.get("gold", {})
	if not (gold is Dictionary):
		_fail("gold 不是一个对象")
		gold = {}
	else:
		_check_keys(gold, ["name", "color", "max", "image"], "gold")
		_gold_image = ""
		_gold_visual = {}
		if gold.has("image"):
			_gold_visual = Art.parse(gold["image"], "gold 的 image(地上的金币堆摆的那张图)", _fail)
			if not _gold_visual.is_empty():
				_gold_image = str(_gold_visual["path"])
	_gold_name = str(gold.get("name", DEFAULT_GOLD_NAME))
	if _gold_name == "":
		_fail("gold 的 name 不能是空的")
		_gold_name = DEFAULT_GOLD_NAME
	var hex := str(gold.get("color", DEFAULT_GOLD_COLOR.to_html(false)))
	if Color.html_is_valid(hex):
		_gold_color = Color(hex)
	else:
		_fail("gold 的 color 不是 #rrggbb: '%s'" % hex)
	if ItemDB.whole_number(gold.get("max", DEFAULT_GOLD_MAX), 1):
		_gold_max = int(gold.get("max", DEFAULT_GOLD_MAX))
	else:
		_fail("gold 的 max 要是一个 >= 1 的整数: '%s'" % str(gold.get("max")))
	var ratio = data.get("sell_ratio", 0.0)
	if not (ratio is bool) and (ratio is int or ratio is float) and is_finite(float(ratio)) and float(ratio) >= 0.0 and float(ratio) <= 1.0:
		_sell_ratio = float(ratio)
	else:
		_fail("sell_ratio 要是 0 ~ 1 的数(卖给商店得定价的几成): '%s'" % str(ratio))
	if ItemDB.whole_number(data.get("buyback_max", 1), 1):
		_buyback_max = int(data.get("buyback_max", 1))
	else:
		_fail("buyback_max 要是一个 >= 1 的整数: '%s'" % str(data.get("buyback_max")))
	for v in _list(data, "shops"):
		if v is Dictionary:
			_parse_shop(v)
		else:
			_fail("shops 里的一项不是一个对象: %s" % str(v))

## data[key] 必须是一个数组, 否则记一条错误并返回空数组
static func _list(data: Dictionary, key: String) -> Array:
	var v = data.get(key, [])
	if not (v is Array):
		_fail("缺少 %s(应该是一个数组)" % key)
		return []
	return v

## 一家商店。id 缺了 / 重复了就不要这家; 货写坏一条丢一条
static func _parse_shop(raw: Dictionary) -> void:
	var id := str(raw.get("id", ""))
	var where := "商店 %s" % (id if id != "" else str(raw))
	if id == "":
		_fail("%s: 要有 id" % where)
		return
	if _shops.has(id):
		_fail("%s: id 重复了" % where)
		return
	_check_keys(raw, ["id", "name", "goods", "services"], where)
	var shop := Shop.new()
	shop.id = id
	shop.display_name = str(raw.get("name", id))
	if shop.display_name == "":
		_fail("%s: name 不能是空的" % where)
		shop.display_name = id
	# 别的服务: 不认识的 / 写了两遍的不要(报出来)
	var services = raw.get("services", [])
	if not (services is Array):
		_fail("%s 的 services 不是一个数组" % where)
		services = []
	for s in services:
		var service := str(s)
		if not GearDB.SERVICES.has(service):
			_fail("%s 的 services 只能是 %s 里的: '%s'" % [where, str(GearDB.SERVICES), service])
		elif shop.services.has(service):
			_fail("%s 的 services 里 '%s' 写了两遍" % [where, service])
		else:
			shop.services.append(service)
	var goods = raw.get("goods", [])
	if not (goods is Array):
		_fail("%s 的 goods 不是一个数组" % where)
		goods = []
	var listed := {}
	for g in goods:
		if not (g is Dictionary):
			_fail("%s 的 goods 里的一项不是一个对象: %s" % [where, str(g)])
			continue
		_check_keys(g, ["id", "price"], "%s 的 goods[%s]" % [where, str(g.get("id", ""))])
		var item_id := str(g.get("id", ""))
		var label := "%s 的 goods[%s]" % [where, item_id]
		var def := ItemDB.item(item_id) if ItemDB.has(item_id) else null
		if def == null:
			_fail("%s: 引用了不存在的道具" % label)
			continue
		if listed.has(item_id):
			_fail("%s: 同一家商店里这件东西写了两遍" % label)
			continue
		var price := def.price
		if g.has("price"):
			if ItemDB.whole_number(g["price"], 0):
				price = int(g["price"])
			else:
				_fail("%s 的 price 要是一个 >= 0 的整数: '%s'" % [label, str(g["price"])])
				continue
		listed[item_id] = true
		shop.goods.append({"id": item_id, "price": price})
	if shop.goods.is_empty():
		_fail("%s: 一件货都没有" % where)
		return
	_shops[id] = shop
	_order.append(id)

# ---------------------------------------------------------------- 查询
## 全部商店的 id, 按配置里的顺序
static func ids() -> Array[String]:
	ensure_loaded()
	return _order.duplicate()

## 全部商店, 按配置里的顺序
static func shops() -> Array[Shop]:
	ensure_loaded()
	var result: Array[Shop] = []
	for id in _order:
		result.append(_shops[id])
	return result

static func shop(id: String) -> Shop:
	ensure_loaded()
	return _shops.get(id)

static func has(id: String) -> bool:
	ensure_loaded()
	return _shops.has(id)

## 金币的名字(英文原文, 翻译键)
static func gold_name() -> String:
	ensure_loaded()
	return _gold_name

## 金币的颜色
static func gold_color() -> Color:
	ensure_loaded()
	return _gold_color

## 人物身上最多带多少金币
static func gold_max() -> int:
	ensure_loaded()
	return _gold_max

## 地上的金币堆摆的那张图的路径(配置里 gold 的 image); 没配返回 ""(程序画的)
static func gold_image() -> String:
	ensure_loaded()
	return _gold_image

## 金币堆的图怎么画(Art.parse 整理过的 visual: path / scale / offset ...); 没配返回 {}(程序画的)
static func gold_visual() -> Dictionary:
	ensure_loaded()
	return _gold_visual

## 卖掉一个这种道具商店给多少金币(定价 x sell_ratio, 向下取整); 0 = 商店不收
static func sell_price(def: ItemDef) -> int:
	ensure_loaded()
	return floori(float(def.price) * _sell_ratio) if def != null else 0

## 一家商店最多记着几条能回购的东西
static func buyback_max() -> int:
	ensure_loaded()
	return _buyback_max
