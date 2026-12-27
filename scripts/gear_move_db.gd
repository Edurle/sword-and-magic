class_name GearMoveDB
extends RefCounted
## data/gear_moves.json 按单件装备定义技能变化，技能说明与实际判定读取相同规则。
## spread / 回旋沿用飞行物，冲刺距离按整招算，art 借用另一技能第一段的画面，不继承其属性。
## wave / orbit 的 damage 是相对原招末段的每拍伤害百分比；lift 是挑飞初速，pull 是牵引力度。
const PATH := "res://data/gear_moves.json"
## impact 在首次无盾直击位置引爆一次区域。air_art 指定追空爆震借用的区域视觉。
const RANGES := {
	"impact": {"damage":[1,75]},
	"rush": {"distance":[1,320]},
	"sweep": {"reach":[40,460],"depth":[20,190],"lift":[1,1500]},
	"basin": {"scale":[1.0,2.0]},
	"geyser": {"scale":[1.0,2.0],"lift":[1,1500]},
	"anchor": {"reach":[0,650],"pull":[0,1300]},
	"wave": {"reach":[0,650],"step":[-300,300],"beats":[1,4],"damage":[1,75]},
	"orbit": {},
	"fan": {"slope":[0.05,0.55]},
	"return": {"range":[100,1200]},
}
const OPTIONAL := {"pull":[0,1300],"lift":[0,1500],"range":[100,1200]}
static var air_art := ""
static var _moves := {}
static var _loaded := false
static var errors: PackedStringArray = []

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var file := FileAccess.open(PATH, FileAccess.READ)
	_parse(JSON.parse_string(file.get_as_text()) if file != null else null)
	for problem in errors:
		push_warning("GearMoveDB: " + problem)

static func moves(item_id: String) -> Array:
	ensure_loaded()
	return _moves.get(item_id, [])

## 同一技能的替代形态必须来自互斥部位，不能让装备遍历顺序决定最终效果。
static func _parse(raw: Variant) -> void:
	air_art = ""
	_moves.clear()
	errors.clear()
	if not raw is Dictionary or raw.size() != 2 or not raw.get("items") is Dictionary or not raw.get("air_art") is String:
		errors.append("需要按装备 id 配置的变招表")
		return
	var sample := SkillDB.skill(raw.air_art)
	if sample == null or sample.hits.is_empty() or sample.hits[0].kind != AttackDef.Kind.FIELD or sample.hits[0].get("visual", {}).is_empty():
		errors.append("无效的追空爆震外观")
	else:
		air_art = raw.air_art
	var slots := {}
	for id: String in raw.items:
		var item := ItemDB.item(id)
		var rules: Variant = raw.items[id]
		if item == null or item.attune == "" or item.slot not in ["support","ring","top","belt","earring"] or not rules is Array or rules.is_empty():
			errors.append("未知装备或无效变招 " + id)
			continue
		var seen := {}
		var valid := true
		for rule in rules:
			if not valid_move(rule, item.attune) or seen.has(rule.skill) or slots.get(rule.skill, item.slot) != item.slot:
				errors.append("变招不符或部位冲突 " + id)
				valid = false
				break
			seen[rule.skill] = item.slot
		if valid:
			slots.merge(seen)
			_moves[id] = rules.duplicate(true)

static func valid_move(m: Variant, job: String) -> bool:
	if not m is Dictionary or not m.get("skill") is String or not m.get("desc") is String or m.desc.is_empty() or not m.get("pattern") is String:
		return false
	var skill := SkillDB.skill(m.skill)
	if skill == null or skill.owner_class != job or skill.type != SkillDef.Type.ATTACK or skill.hits.is_empty() or not RANGES.has(m.pattern):
		return false
	var required: Dictionary = RANGES[m.pattern]
	var optional: Array = []
	var kind := AttackDef.Kind.FIELD
	match m.pattern:
		"fan", "return":
			kind = AttackDef.Kind.SHOT
			optional = ["art", "range"]
		"rush", "sweep":
			kind = AttackDef.Kind.MELEE
		"wave", "impact":
			optional = ["art", "pull", "lift"]
			if not m.has("art"):
				return false
		"orbit":
			if m.has("art"):
				required = {"beats":[1,4],"damage":[1,75]}
				optional = ["art", "pull", "lift"]
			else:
				required = {"pull":[0,1300]}
	if m.pattern not in ["wave", "impact"] and not (m.pattern == "orbit" and m.has("art")):
		for hit in skill.hits:
			if hit.kind != kind:
				return false
	if m.has("art"):
		var donor := SkillDB.skill(m.art) if m.art is String else null
		if donor == null or donor.hits.is_empty() or donor.hits[0].kind != kind or donor.hits[0].get("visual", {}).is_empty():
			return false
	for key in required:
		if not m.has(key):
			return false
	for key in m:
		if key == "attuned_desc":
			if not m[key] is String or m[key].is_empty():
				return false
			continue
		if key in ["skill","pattern","desc"]:
			continue
		if not required.has(key) and key not in optional:
			return false
		if key == "art":
			continue
		var limits: Array = required.get(key, OPTIONAL.get(key))
		var n: Variant = m[key]
		if not (n is float or n is int) or not is_finite(n) or n < limits[0] or n > limits[1] or (key == "beats" and n != int(n)):
			return false
	return true
