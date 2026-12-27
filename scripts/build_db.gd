class_name BuildDB
extends RefCounted
## data/builds.json 里一组完好的辅助装备 + 戒指对应一种打法。两条 moves 依次为起手、追击。
## spread / 回旋沿用飞行物，冲刺距离按整招算，art 借用另一技能第一段的画面，不继承其属性。
## wave / orbit 的 damage 是相对原招末段的每拍伤害百分比；lift 是挑飞初速，pull 是牵引力度。
const PATH := "res://data/builds.json"
const RANGES := {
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
static var _paths: Array[Dictionary] = []
static var _loaded := false
static var errors: PackedStringArray = []

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_parse(JSON.parse_string(FileAccess.get_file_as_string(PATH)))
	for problem in errors:
		push_warning("BuildDB: " + problem)

static func paths(job: String) -> Array[Dictionary]:
	ensure_loaded()
	var result: Array[Dictionary] = []
	for path in _paths:
		if JobDB.owns(job, path.job):
			result.append(path)
	return result

static func current(inventory: Inventory, job: String) -> Dictionary:
	var focus: ItemStack = inventory.equipped.get("support")
	var ring: ItemStack = inventory.equipped.get("ring")
	if focus == null or ring == null or focus.is_broken() or ring.is_broken():
		return {}
	for path in paths(job):
		if focus.def.id == path.support and ring.def.id == path.ring:
			return path
	return {}

static func _parse(raw: Variant) -> void:
	_paths.clear()
	errors.clear()
	if not raw is Dictionary or raw.size() != 1 or not raw.get("paths") is Array:
		errors.append("需要 paths 数组")
		return
	var seen := {}
	for row: Variant in raw.paths:
		if not _pair(row):
			errors.append("无效的装备组合或变招 #%d" % (_paths.size() + errors.size() + 1))
			continue
		var pair: String = row.support + "/" + row.ring
		if seen.has(row.id) or seen.has(pair):
			errors.append("重复的流派 " + row.id)
			continue
		seen[row.id] = true
		seen[pair] = true
		var path: Dictionary = row.duplicate(true)
		path.job = ItemDB.item(row.support).attune
		_paths.append(path)

static func _pair(row: Variant) -> bool:
	if not row is Dictionary or row.size() != 5 or not row.get("moves") is Array or row.moves.size() != 2:
		return false
	for key in ["id", "name", "support", "ring"]:
		if not row.get(key) is String or row[key].is_empty():
			return false
	var a := ItemDB.item(row.support)
	var b := ItemDB.item(row.ring)
	if a == null or b == null or a.slot != "support" or b.slot != "ring" or a.attune == "" or a.attune != b.attune:
		return false
	for move in row.moves:
		if not _valid_move(move, a.attune):
			return false
	return row.moves[0].skill != row.moves[1].skill

static func _valid_move(m: Variant, job: String) -> bool:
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
		"wave":
			optional = ["art", "pull", "lift"]
			if not m.has("art"):
				return false
		"orbit":
			if m.has("art"):
				required = {"beats":[1,4],"damage":[1,75]}
				optional = ["art", "pull", "lift"]
			else:
				required = {"pull":[0,1300]}
	if m.pattern != "wave" and not (m.pattern == "orbit" and m.has("art")):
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
