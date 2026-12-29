class_name RuneDB
extends RefCounted
## data/skill_runes.json 每个技能最多使用一种符文。power 是每段保留百分比，双击仅改末段。
## size、interval、mana、cooldown 是百分比，slope 是每前进一像素的额外纵深，aerial 是浮空加成百分点。
## 名称使用翻译键。校验整张表，禁止缺失代价、负时间或不认识的机制。失败时不影响原技能。
const FILE := "res://data/skill_runes.json"
const OPTIONS := {
	"bloom":["size",101,175],"fan":["slope",0.05,0.5],"twin":[],
	"tempo":["interval",50,99],"pursuit":["aerial",1,100],
	"surge":["mana",101,200],"haste":["cooldown",50,99],
}
static var errors := PackedStringArray()
static var _loaded := false
static var _rules := {}

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var file := FileAccess.open(FILE,FileAccess.READ)
	var raw: Variant = JSON.parse_string(file.get_as_text()) if file != null else null
	var issue := validate(raw)
	if not issue.is_empty():
		errors.append(issue)
		push_warning("RuneDB: "+issue)
		return
	for id: String in raw:
		var entry: Dictionary = raw[id]
		entry.id = id
		entry.tone = Color(entry.color)
		_rules[id] = entry

static func validate(raw: Variant) -> String:
	if not ConstellationDB._keys(raw,OPTIONS.keys()):
		return "技能符文配置缺失或存在未知机制"
	for id: String in OPTIONS:
		var value: Variant = raw[id]
		var limit: Array = OPTIONS[id]
		var keys := ["name","color","power"]
		if not limit.is_empty():
			keys.append(limit[0])
		if not ConstellationDB._keys(value,keys) or not value.name is String or value.name.strip_edges().is_empty() or not value.color is String or not Color.html_is_valid(value.color):
			return "技能符文 %s 的字段、名称或颜色错误" % id
		var maximum := 150 if id == "surge" else 75 if id == "twin" else 99
		if not ItemDB.whole_number(value.power,101 if id == "surge" else 1) or value.power > maximum:
			return "技能符文 %s 的伤害比例错误" % id
		if not limit.is_empty():
			var n: Variant = value[limit[0]]
			if not (n is float or n is int) or not is_finite(float(n)) or n < limit[1] or n > limit[2] or (id != "fan" and not ItemDB.whole_number(n,1)):
				return "技能符文 %s 的参数超出范围" % id
	return ""

static func rule(id: String) -> Dictionary:
	ensure_loaded()
	return _rules.get(id,{})

static func eligible(def: SkillDef) -> bool:
	return def != null and def.type == SkillDef.Type.ATTACK and not def.hits.is_empty() \
		and not ConstellationDB.skills(def.owner_class).is_empty() \
		and def.hits.all(func(hit: Dictionary) -> bool: return hit.kind in [AttackDef.Kind.MELEE,AttackDef.Kind.SHOT,AttackDef.Kind.FIELD])

static func supports(def: SkillDef, id: String) -> bool:
	if id.is_empty() or rule(id).is_empty() or not eligible(def):
		return false
	var first: Dictionary = def.hits[0]
	match id:
		"bloom": return first.kind != AttackDef.Kind.SHOT
		"fan": return first.kind == AttackDef.Kind.SHOT
		"twin": return def.hits.back().kind != AttackDef.Kind.FIELD
		"tempo":
			for hit: Dictionary in def.hits:
				if hit.kind == AttackDef.Kind.FIELD and hit.time.at(1) > hit.interval:
					return true
			return false
		"haste": return def.cooldown > 0.0
		"surge": return def.mp.at(1) > 0.0
	return true

static func choices(def: SkillDef) -> Array[String]:
	var result: Array[String] = []
	for id: String in OPTIONS:
		if supports(def,id):
			result.append(id)
	return result

static func roster(job: String) -> Array[SkillDef]:
	var result: Array[SkillDef] = []
	for def: SkillDef in SkillDB.skills():
		if def.open_to(job) and eligible(def):
			result.append(def)
	return result

static func title(id: String) -> String:
	var r := rule(id)
	return I18n.t("No rune" if r.is_empty() else r.name)

static func tone(id: String) -> Color:
	return rule(id).get("tone",Color("c5bed5"))
