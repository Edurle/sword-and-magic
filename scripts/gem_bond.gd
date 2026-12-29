class_name GemBond
extends RefCounted
## 双珠共鸣仅从两枚已镶珠宝和当前词缀推导，不保存状态。按星路序号排序，环首尾相邻。
## data/gem_bonds.json 为三档效果。pull 加末段硬直毫秒，pull_speed 为牵引初速度。
## relay 推进其他改型技能的冷却毫秒，burst 是末段增伤百分数，poise 为战士末段额外削韧。
const FILE := "res://data/gem_bonds.json"
const KINDS := ["pull","relay","burst"]
const LIMITS := {"pull":400,"relay":1500,"burst":50,"poise":6}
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
	if issue != "":
		errors.append(issue)
		push_warning("GemBond: "+issue)
		return
	_rules = raw

static func validate(raw: Variant) -> String:
	if not ConstellationDB._keys(raw,LIMITS.keys()+["pull_speed"]) or not ConstellationDB._positive(raw.pull_speed,1800):
		return "双珠共鸣配置或牵引速度错误"
	for key: String in LIMITS:
		var values: Variant = raw[key]
		if not JewelDB._nums(values,3,1,LIMITS[key]) or values[0] >= values[1] or values[1] >= values[2]:
			return "双珠共鸣 %s 需要依次增强的三档数值" % key
	return ""

static func effect(kind: String, tier: int) -> Dictionary:
	ensure_loaded()
	if _rules.is_empty() or kind not in KINDS or tier < 1 or tier > 3:
		return {}
	var result := {"kind":kind,"tier":tier,"value":int(_rules[kind][tier-1])}
	if kind == "burst":
		result.poise = int(_rules.poise[tier-1])
	elif kind == "pull":
		result.pull_speed = int(_rules.pull_speed)
	return result

## 两枚普通珠宝以「改写 + 转化」和同名词缀各升一档，双同名也只加一档。
## 传奇没有词缀，改看配方关系、普通珠宝是否有任一满档词缀。未鉴定不影响第一项。
static func read(box: JewelCase, lit: Dictionary) -> Dictionary:
	if box.sockets.size() != 2:
		return {}
	var roots := []
	var ids := []
	for path: Dictionary in ConstellationDB.data.get("paths",[]):
		var root: String = path.nodes[0].id
		if not box.sockets.has(root) or not lit.has(root):
			continue
		var id: String = box.sockets[root]
		if not box.allowed(id) or box.count(id) == 0 or id in ids:
			return {}
		roots.append(root)
		ids.append(id)
	if roots.size() != 2 or (LegendDB.has(ids[0]) and LegendDB.has(ids[1])):
		return {}
	var gap: int = ConstellationDB.stars[roots[1]].sector-ConstellationDB.stars[roots[0]].sector
	var kind: String = KINDS[mini(gap,6-gap)-1]
	var rare := LegendDB.has(ids[0]) or LegendDB.has(ids[1])
	var paired := false
	var matched := false
	if rare:
		var i := 0 if LegendDB.has(ids[0]) else 1
		paired = ids[1-i] in LegendDB.entry(ids[i]).pair
		var lines := box.lines(ids[1-i])
		if GemTraits.valid(lines):
			matched = lines[0].tier == GemTraits.TIERS or lines[1].tier == GemTraits.TIERS
	else:
		paired = JewelDB.catalog[ids[0]].has("target") != JewelDB.catalog[ids[1]].has("target")
		var a := box.lines(ids[0])
		var b := box.lines(ids[1])
		if GemTraits.valid(a) and GemTraits.valid(b):
			matched = a[0].key == b[0].key or a[1].key == b[1].key
	var result := effect(kind,1+int(paired)+int(matched))
	if result.is_empty():
		return {}
	result.merge({"roots":roots,"ids":ids,"rare":rare,"paired":paired,"matched":matched})
	return result
