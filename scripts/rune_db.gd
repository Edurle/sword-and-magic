class_name RuneDB
extends RefCounted
## data/skill_runes.json 每个技能最多使用一种符文。power 是每段保留百分比，双击仅改末段。
## size、interval、mana、cooldown 是百分比，slope 是每前进一像素的额外纵深，aerial 是浮空加成百分点。
## 名称使用翻译键。校验整张表，禁止缺失代价、负时间或不认识的机制。失败时不影响原技能。
const FILE := "res://data/skill_runes.json"
## 职业符文共用技能的唯一刻印位。amount 按机制表示点数、百分比、毫秒或纹章枚数。
## 各项规定所属职业和可安全调整的上限。独立校验，损坏时不影响通用表。
const JOB_FILE := "res://data/job_runes.json"
const JOBS := {
	"rally":["warrioress",40],
	"reckoning":["warrioress",4000],
	"reprieve":["warrioress",3000],
	"nock":["archer",30],
	"shortdraw":["archer",99],
	"rebate":["archer",90],
	"kiln":["steamwright",50],
	"vent":["steamwright",50],
	"bank":["steamwright",60],
	"spectrum":["sorceress",1],
	"cycle":["sorceress",1],
	"primer":["sorceress",1],
}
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
	_load(JOB_FILE,true)
	_load(FILE,false)

static func _load(path: String, job: bool) -> void:
	var file := FileAccess.open(path,FileAccess.READ)
	var raw: Variant = JSON.parse_string(file.get_as_text()) if file != null else null
	var issue := validate_jobs(raw) if job else validate(raw)
	if not issue.is_empty():
		errors.append(issue)
		push_warning("RuneDB: "+issue)
		return
	for id: String in raw:
		var entry: Dictionary = raw[id]
		entry.id = id
		entry.tone = Color(entry.color)
		_rules[id] = entry

static func validate_jobs(raw: Variant) -> String:
	if not ConstellationDB._keys(raw,JOBS.keys()):
		return "职业符文表不完整或有未知效果"
	for id: String in JOBS:
		var r: Variant = raw[id]
		if not ConstellationDB._keys(r,["job","name","color","power","amount"]) or not r.job is String or r.job != JOBS[id][0]:
			return "职业符文 %s 的字段或职业不符" % id
		if not r.name is String or r.name.strip_edges().is_empty() or not r.color is String or not Color.html_is_valid(r.color):
			return "职业符文 %s 缺名称或颜色" % id
		if not ItemDB.whole_number(r.amount,1) or r.amount > JOBS[id][1]:
			return "职业符文 %s 的资源变化超出范围" % id
		if not ItemDB.whole_number(r.power,101 if id == "reckoning" else 1) or r.power > (200 if id == "reckoning" else 99):
			return "职业符文 %s 的威力不合规则" % id
	return ""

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
	if JOBS.has(id):
		if def.owner_class != rule(id).job:
			return false
		match id:
			"rally","reckoning","reprieve": return first.kind == AttackDef.Kind.MELEE
			"nock": return not def.costs_special()
			"shortdraw","rebate": return def.costs_special()
			"kiln": return not def.quench and not def.discharge and not def.costs_special()
			"vent": return not def.quench and not def.discharge
			"bank": return def.quench or def.discharge
			"spectrum": return not def.elements.is_empty()
			"cycle": return def.spend_sigil or def.bursts_sigils
			"primer": return def.bursts_sigils
		return false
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

static func common(def: SkillDef) -> Array[String]:
	var result: Array[String] = []
	for id: String in OPTIONS:
		if supports(def,id):
			result.append(id)
	return result

static func choices(def: SkillDef) -> Array[String]:
	var result := common(def)
	for id: String in JOBS:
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
