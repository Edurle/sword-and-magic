class_name JewelDB
extends RefCounted
## data/star_jewels.json。tiers 是累计升阶门槛，amounts 按难度排列，price 是换一点进度的星尘成本。
## 每颗珠宝有独立来源。gain 是每阶的单份收益。转化只读本星路原始属性，其余按同路点亮数计算。
## target 点亮且和镶孔同路时，edits 的各阶值替换对应规则。cadence 为间隔百分比，beats、double 为单段和多段的拆分次数。
const PATH := "res://data/star_jewels.json"
const EDITS := {
	"ward":{"magic":[1,1],"cap":[1,30]}, "relay":{"targets":[1,6],"time_ms":[100,3000]},
	"blood":{"percent":[1,100]}, "wound":{"seconds":[1,8],"percent":[100,300]},
	"drift":{"cadence":[50,100],"percent":[1,100]}, "focus":{"focus_delay_ms":[0,400],"focus":[100,220]},
	"echo":{"beats":[2,5],"double":[2,4],"echo":[1,55],"split":[1,65]}, "bind":{"root_ms":[100,3000],"bind":[1,99]},
}
static var errors := PackedStringArray()
static var _loaded := false
static var settings := {}
static var catalog := {}
static var _stages := {}

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var error := validate(raw)
	if error != "":
		errors.append(error)
		push_warning("JewelDB: "+error)
		return
	settings = raw
	for jewel: Dictionary in raw.jewels:
		catalog[jewel.id] = jewel
		for stage: String in jewel.stages:
			_stages[stage] = jewel.id
	LegendDB.load_recipes(catalog)

static func _nums(values: Variant, size: int, low: int, high: int) -> bool:
	if not values is Array or values.size() != size:
		return false
	for n: Variant in values:
		if not ItemDB.whole_number(n,low) or n > high:
			return false
	return true

static func validate(raw: Variant) -> String:
	if not ConstellationDB._keys(raw,["tiers","amounts","sockets","price","jewels"]) or not _nums(raw.tiers,3,1,1000) or not _nums(raw.amounts,4,1,30):
		return "珠宝配置缺失或数值错误"
	if raw.tiers[0] != 1 or raw.tiers[1] >= raw.tiers[2] or raw.tiers[1] <= 1 or not ConstellationDB._positive(raw.sockets,6) or not ConstellationDB._positive(raw.price):
		return "珠宝升阶、镶孔或星尘价格错误"
	if not raw.jewels is Array or raw.jewels.size() != 14:
		return "珠宝数量错误"
	var seen := {}
	var stages := {}
	for j: Variant in raw.jewels:
		var keys := ["id","name","color","stat","gain","stages"]
		keys.append_array(["target","edits"] if j is Dictionary and j.has("target") else ["from","step"])
		if not ConstellationDB._keys(j,keys) or not j.id is String or j.id.is_empty() or seen.has(j.id) or not j.name is String or j.name.is_empty():
			return "珠宝标识、名称或字段错误"
		seen[j.id] = true
		if not j.color is String or not Color.html_is_valid(j.color) or not ItemDB.STAT_INFO.has(j.stat) or not _nums(j.gain,3,1,100):
			return "珠宝颜色或属性错误"
		if not j.stages is Array or j.stages.size() != 4:
			return "珠宝来源数量错误"
		for stage: Variant in j.stages:
			if not stage is String or stage.is_empty() or stages.has(stage):
				return "首领来源重复或无效"
			stages[stage] = true
		if j.has("target"):
			if not EDITS.has(j.target) or not ConstellationDB._keys(j.edits,EDITS[j.target].keys()):
				return "珠宝改写目标或字段错误"
			for key: String in j.edits:
				var bounds: Array = EDITS[j.target][key]
				if not _nums(j.edits[key],3,bounds[0],bounds[1]):
					return "珠宝改写值越界"
		else:
			if not j.from is Array or j.from.is_empty() or not ConstellationDB._positive(j.step):
				return "珠宝转化比例错误"
			for key: Variant in j.from:
				if not key is String or not ItemDB.STAT_INFO.has(key) or j.from.count(key) > 1 or key == j.stat:
					return "珠宝转化来源错误"
	return ""

static func source(stage_id: String) -> String:
	ensure_loaded()
	return _stages.get(stage_id,"")

static func amount(tier: int) -> int:
	ensure_loaded()
	return int(settings.amounts[tier]) if not settings.is_empty() and tier >= 0 and tier < settings.amounts.size() else 0

static func title(id: String) -> String:
	ensure_loaded()
	var entry: Dictionary = catalog.get(id,LegendDB.catalog.get(id,{}))
	return I18n.t(entry.get("name",""))

static func tone(id: String) -> Color:
	ensure_loaded()
	var entry: Dictionary = catalog.get(id,LegendDB.catalog.get(id,{}))
	return Color(entry.get("color","ffffff"))

static func socket_of(id: String) -> String:
	var star: Dictionary = ConstellationDB.stars.get(id,{})
	return ConstellationDB.data.paths[int(star.sector)].nodes[0].id if not star.is_empty() else ""
