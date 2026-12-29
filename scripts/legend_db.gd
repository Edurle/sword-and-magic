class_name LegendDB
extends RefCounted
## data/legend_jewels.json 由 JewelDB 读完普通珠宝后加载。pair 是两种前置珠宝，rank 是所需阶数，只扣 dust。
## 每颗传奇的 percent = base + step × 同路点亮数。seconds 是流血时长，cap 是吃满碎盾增伤所需盾值占最大生命的百分比。
## 逆时砂按缩短的冷却 × ratio% 加读条，limit_ms 为速度修正前的最大附加毫秒数。
const FILE := "res://data/legend_jewels.json"
const EXTRA := {"gore":{"seconds":8},"shatter":{"cap":100},"hour":{"ratio":100,"limit_ms":3000}}
static var catalog := {}
static var errors := PackedStringArray()
static var price := 0
static var rank_needed := 0

static func load_recipes(ordinary: Dictionary) -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var issue := validate(raw,ordinary)
	if issue != "":
		errors.append(issue)
		push_warning("LegendDB: "+issue)
		return
	price = int(raw.dust)
	rank_needed = int(raw.rank)
	for stone: Dictionary in raw.stones:
		catalog[stone.id] = stone
	RelicDB.load_recipes(ordinary)

static func has(id: String) -> bool:
	return catalog.has(id) or RelicDB.catalog.has(id)

static func entry(id: String) -> Dictionary:
	return catalog.get(id,RelicDB.catalog.get(id,{}))

static func validate(raw: Variant, ordinary: Dictionary) -> String:
	if not ConstellationDB._keys(raw,["rank","dust","stones"]) or not ConstellationDB._positive(raw.rank,3) or not ConstellationDB._positive(raw.dust,999):
		return "传奇珠宝锻造条件无效"
	if not raw.stones is Array or raw.stones.size() != EXTRA.size():
		return "传奇珠宝数量错误"
	var seen := {}
	for stone: Variant in raw.stones:
		if not stone is Dictionary or not stone.get("id") is String or not EXTRA.has(stone.id) or seen.has(stone.id) or ordinary.has(stone.id):
			return "传奇珠宝标识错误"
		seen[stone.id] = true
		var keys := ["id","name","color","pair","base","step"]
		keys.append_array(EXTRA[stone.id].keys())
		if not ConstellationDB._keys(stone,keys) or not stone.name is String or stone.name.is_empty() or not stone.color is String or not Color.html_is_valid(stone.color):
			return "传奇珠宝字段、名称或颜色无效"
		if not stone.pair is Array or stone.pair.size() != 2 or stone.pair[0] == stone.pair[1]:
			return "传奇珠宝需要两种不同的珠宝"
		for key: Variant in stone.pair:
			if not key is String or not ordinary.has(key):
				return "传奇珠宝前置珠宝无效"
		if not ConstellationDB._positive(stone.base) or not ConstellationDB._positive(stone.step,10):
			return "传奇珠宝基础效果或星点收益无效"
		for key: String in EXTRA[stone.id]:
			if not ConstellationDB._positive(stone[key],EXTRA[stone.id][key]):
				return "传奇珠宝附加参数无效"
	return ""

## 预览与实战共用同一路点数，返回独立快照。
static func effect(id: String, stars: int) -> Dictionary:
	if stars <= 0 or not has(id):
		return {}
	if RelicDB.catalog.has(id):
		return RelicDB.effect(id,stars)
	var data: Dictionary = catalog[id]
	var out := {"percent":int(data.base+stars*data.step)}
	for key: String in EXTRA[id]:
		out[key] = int(data[key])
	return out
