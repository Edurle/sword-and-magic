class_name GearGoals
extends RefCounted
## 一人一份收藏与一条在刷的路线。计数绑定装备、地牢、难度三者，换路线重新开始。
signal changed
signal acquired(id: String)

var stars: Array[String] = []
var target := {}

static func allowed(id: String, job: String) -> bool:
	var def := ItemDB.item(id)
	return def != null and def.type == ItemDef.Type.EQUIPMENT and JobDB.owns(job, def.attune)

func toggle(id: String, job: String) -> void:
	if not allowed(id, job):
		return
	if id in stars:
		stars.erase(id)
	else:
		stars.append(id)
	changed.emit()

func matches(id: String, stage: String, tier: int) -> bool:
	return not target.is_empty() and target.id == id and target.stage == stage and target.tier == tier

func track(id: String, stage: String, tier: int, job: String) -> void:
	if matches(id, stage, tier) or not _valid(id, stage, tier, job):
		return
	target = {"id": id, "stage": stage, "tier": tier, "clears": 0, "picked": 0, "redeemed": 0}
	changed.emit()

func stop() -> void:
	if not target.is_empty():
		target = {}
		changed.emit()

func note_clear(stage: String, tier: int) -> void:
	if not target.is_empty() and target.stage == stage and target.tier == tier:
		_add("clears")

func note_pickup(id: String, stage: String, tier: int, count: int) -> void:
	if count > 0 and matches(id, stage, tier):
		_add("picked", count)
		acquired.emit(id)

## 纹章兑换不区分难度，与直接拾取分开记。
func note_redeem(id: String) -> void:
	if target.get("id") == id:
		_add("redeemed")

func _add(key: String, count := 1) -> void:
	target[key] = mini(999999999, int(target[key]) + count)
	changed.emit()

func to_save() -> Dictionary:
	var out := {}
	if not stars.is_empty():
		out.stars = stars.duplicate()
	if not target.is_empty():
		out.target = target.duplicate()
	return out

func apply_save(clean: Dictionary) -> void:
	stars.assign(clean.get("stars", []))
	target = clean.get("target", {}).duplicate()

static func _valid(id: String, stage: String, tier: int, job: String) -> bool:
	if not allowed(id, job) or WorldDB.dungeon(stage) == null or tier < 0 or tier >= WorldDB.difficulty_count():
		return false
	for route: Dictionary in GearRoutes.build(job, stage).get(id, []):
		if not route.tiers[tier].is_empty():
			return true
	return false

static func sanitize(raw: Variant, job: String, errors: PackedStringArray) -> Dictionary:
	var out := {}
	if not raw is Dictionary:
		errors.append("装备收藏格式错误")
		return out
	var favorites: Array[String] = []
	if raw.get("stars", []) is Array:
		for id in raw.get("stars", []):
			if id is String and allowed(id, job) and id not in favorites:
				favorites.append(id)
			else:
				errors.append("装备收藏条目无效或重复")
	else:
		errors.append("装备收藏列表格式错误")
	if not favorites.is_empty():
		out.stars = favorites
	if not raw.has("target"):
		return out
	var t: Variant = raw.target
	if not t is Dictionary or not t.get("id") is String or not t.get("stage") is String \
			or not ItemDB.whole_number(t.get("tier"), 0) or t.tier >= WorldDB.difficulty_count() \
			or not _valid(t.id, t.stage, int(t.tier), job):
		errors.append("装备追踪来源无效")
		return out
	out.target = {"id": t.id, "stage": t.stage, "tier": int(t.tier)}
	for key in ["clears", "picked", "redeemed"]:
		var v: Variant = t.get(key, 0)
		if not ItemDB.whole_number(v, 0) or v > 999999999:
			errors.append("装备追踪计数无效")
			v = 0
		out.target[key] = int(v)
	return out
