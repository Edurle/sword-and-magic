class_name RelicDB
extends RefCounted
## data/job_relics.json 由 LegendDB 在普通珠宝配方就绪后加载。
## job 对应职业链起点。pair 与通用传奇同规则。base + step × 本路星数为百分比，
## thirst 为百分之一秒。spend 为剩余虚弱消耗百分比，cost 为凝神，burn_ms 为消耗的过热毫秒，power 为泄压倍率。
const FILE := "res://data/job_relics.json"
const TYPES := {
	"warrioress":{"sundown":{},"defiance":{"spend":100},"thirst":{}},
	"archer":{"volley":{"cost":60},"deadeye":{"cost":60},"skyhunt":{"cost":60,"air_skill":"twin_fang"}},
	"steamwright":{"redline":{"burn_ms":5000},"condenser":{"power":100},"backfire":{}},
	"sorceress":{"twins":{},"archive":{},"prismink":{}}
}
static var catalog := {}
static var groups := {}
static var errors := PackedStringArray()

static func load_recipes(ordinary: Dictionary) -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var issue := validate(raw,ordinary)
	if issue != "":
		errors.append(issue)
		push_warning("RelicDB: "+issue)
		return
	for item: Dictionary in raw.stones:
		catalog[item.id] = item
		if not groups.has(item.job):
			groups[item.job] = {}
		groups[item.job][item.id] = item

static func validate(raw: Variant, ordinary: Dictionary) -> String:
	if not ConstellationDB._keys(raw,["stones"]) or not raw.stones is Array or raw.stones.size() != TYPES.size()*3:
		return "职业传奇数量错误"
	var seen := {}
	for item: Variant in raw.stones:
		if not item is Dictionary or not item.get("job") is String or not TYPES.has(item.job):
			return "职业传奇归属错误"
		if not item.get("id") is String or not TYPES[item.job].has(item.id) or seen.has(item.id) or ordinary.has(item.id):
			return "职业传奇标识错误"
		seen[item.id] = true
		var extra: Dictionary = TYPES[item.job][item.id]
		var keys := ["id","job","name","pair","color","base","step"]
		keys.append_array(extra.keys())
		if not ConstellationDB._keys(item,keys) or not item.name is String or item.name.is_empty() or not item.color is String or not Color.html_is_valid(item.color):
			return "职业传奇字段错误"
		if not item.pair is Array or item.pair.size() != 2 or item.pair[0] == item.pair[1]:
			return "职业传奇需两种不同的普通珠宝"
		for key: Variant in item.pair:
			if not key is String or not ordinary.has(key):
				return "未知前置珠宝"
		if not ConstellationDB._positive(item.base,200) or not ItemDB.whole_number(item.step,-15) or item.step > 15 or item.step == 0:
			return "职业传奇成长值错误"
		if (item.step < 0) != (item.id == "twins") or item.base + item.step*6 <= 0:
			return "星路加成方向或下限错误"
		for key: String in extra:
			if extra[key] is String:
				if item[key] != extra[key]:
					return "职业传奇技能不匹配"
			elif not ConstellationDB._positive(item[key],extra[key]):
				return "职业传奇参数无效"
	return ""

static func effect(id: String, count: int) -> Dictionary:
	var item: Dictionary = catalog[id]
	var out := {"percent":int(item.base+item.step*count)}
	for key: String in TYPES[item.job][id]:
		out[key] = item[key] if item[key] is String else int(item[key])
	return out
