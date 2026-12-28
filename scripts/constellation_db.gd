class_name ConstellationDB
extends RefCounted
## data/constellations.json。六条星路各五颗星，依次为入口、两条分支、顶星、通往下一路的桥。
## stats 接人物的常规属性。mods 和 convert 只强化已绑定的技能，转换读取施放时的正属性总和。
## initial 为初始星点，之后每 step 级一点，最多 cap。每职业四个可绑定的主动技能。
const FILE := "res://data/constellations.json"
const FORMS := ["echo","focus","bind"]
const MODS := ["flat","power","stun","poise","afflict"]
const CENTER := "origin"
static var errors := PackedStringArray()
static var _loaded := false
static var data := {}
static var stars := {}
static var links := {}

static func ensure_loaded() -> void:
	if _loaded:
		return
	_parse(JSON.parse_string(FileAccess.get_file_as_string(FILE)))
	for error in errors:
		push_warning("ConstellationDB: "+error)

static func _parse(raw: Variant) -> void:
	_loaded = true
	data = {}
	errors.clear()
	stars.clear()
	links.clear()
	var issue := _validate(raw)
	if issue != "":
		errors.append(issue)
		return
	data = raw.duplicate(true)
	links[CENTER] = []
	for i in 6:
		var path: Dictionary = data.paths[i]
		for j in 5:
			var star: Dictionary = path.nodes[j]
			star.tone = Color(path.color)
			star.sector = i
			star.index = j
			star.cost = int(star.get("cost",1))
			stars[star.id] = star
			links[star.id] = []
	for i in 6:
		var nodes: Array = data.paths[i].nodes
		_join(CENTER,nodes[0].id)
		for branch in [1,2]:
			_join(nodes[0].id,nodes[branch].id)
			_join(nodes[branch].id,nodes[3].id)
		_join(nodes[2].id,nodes[4].id)
		_join(nodes[4].id,data.paths[(i+1)%6].nodes[1].id)

static func _join(a: String, b: String) -> void:
	links[a].append(b)
	links[b].append(a)

static func _keys(raw: Variant, keys: Array) -> bool:
	return raw is Dictionary and raw.size() == keys.size() and raw.has_all(keys)

static func _positive(n: Variant, cap := 100) -> bool:
	return ItemDB.whole_number(n,1) and n <= cap

static func _validate(raw: Variant) -> String:
	if not _keys(raw,["initial","step","cap","skills","paths"]) or not _positive(raw.step) or not _positive(raw.initial) or not _positive(raw.cap) or raw.initial > raw.cap:
		return "成长参数错误"
	if not _keys(raw.skills,["warrioress","archer","steamwright","sorceress"]):
		return "基础职业缺失"
	for job: String in raw.skills:
		var ids: Variant = raw.skills[job]
		if not ids is Array or ids.size() != 4:
			return "每个职业需要四个技能"
		for id: Variant in ids:
			var def := SkillDB.skill(id) if id is String else null
			if def == null or not def.open_to(job) or def.type != SkillDef.Type.ATTACK or ids.count(id) != 1:
				return "技能重复或职业不符"
	if not raw.paths is Array or raw.paths.size() != 6:
		return "需要六条星路"
	var seen := {CENTER:true}
	var forms := {}
	for path: Variant in raw.paths:
		if not _keys(path,["nodes","color"]) or not path.color is String or not Color.html_is_valid(path.color) or not path.nodes is Array or path.nodes.size() != 5:
			return "星路格式错误"
		for j in 5:
			var star: Variant = path.nodes[j]
			if not star is Dictionary or not star.get("name") is String or star.name.is_empty() or not star.get("id") is String or star.id.is_empty() or seen.has(star.id) or not _positive(star.get("cost",1),5):
				return "星名、标识或花费错误"
			seen[star.id] = true
			var effects := 0
			for key: Variant in star:
				if key in ["id","cost","name"]:
					continue
				effects += 1
				var effect: Variant = star[key]
				match key:
					"stats","mods":
						if not effect is Dictionary or effect.is_empty():
							return "空属性"
						for name: Variant in effect:
							if not _positive(effect[name],999) or not (ItemDB.STAT_INFO.has(name) if key == "stats" else name in MODS):
								return "属性键或数值无效"
					"form":
						if j != 3 or effect not in FORMS or forms.has(effect):
							return "形态必须是唯一的顶星"
						forms[effect] = true
					"convert":
						if not _keys(effect,["source","step","yield","amount","max"]) or not effect.source is Array or effect.source.is_empty() or effect["yield"] not in MODS:
							return "转化格式错误"
						for name: Variant in effect.source:
							if not ItemDB.STAT_INFO.has(name) or effect.source.count(name) != 1:
								return "转化来源错误"
						if not _positive(effect.step) or not _positive(effect.amount) or not _positive(effect.max) or effect.max < effect.amount:
							return "转化数值错误"
					_:
						return "未知星盘字段"
			if effects != 1:
				return "每颗星只能有一种效果"
	return "" if forms.size() == FORMS.size() else "缺少技能形态"

static func skills(job: String) -> Array:
	ensure_loaded()
	if data.is_empty():
		return []
	var line := JobDB.line(job)
	return data.skills.get(line[0].id,[]) if not line.is_empty() else []

static func budget(level: int, loan := false) -> int:
	ensure_loaded()
	if data.is_empty():
		return 0
	return int(data.cap) if loan else mini(int(data.cap),int(data.initial)+maxi(0,level-1)/int(data.step))

static func next_level(level: int) -> int:
	if budget(level) >= budget(CharacterDB.max_level()):
		return 0
	return (budget(level)-int(data.initial)+1)*int(data.step)+1
