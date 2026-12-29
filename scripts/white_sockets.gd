class_name WhiteSockets
extends RefCounted
## 白色散件的嵌材系统。data/white_sockets.json 的 weights 依次是三、四、五孔的百分比，
## materials 的键是可嵌入的材料物品 id，recipes 是三种排列奖励。每条只改变一项基础属性。
## 每孔实际持有一份材料，空孔为 ""。不与星盘珠宝、随机词缀或镶嵌物副本共用状态。
const PATH := "res://data/white_sockets.json"
const RECIPES := ["match", "prism", "mirror"]
static var errors: Array[String] = []
static var _rules := {}
static var _loaded := false

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_rules = parse(JSON.parse_string(FileAccess.get_file_as_string(PATH)), errors)
	if not _rules.is_empty():
		_rules.materials.merge(HeartDB.materials())
	for message in errors:
		push_warning("WhiteSockets: " + message)

static func parse(raw: Variant, issues: Array[String]) -> Dictionary:
	if not raw is Dictionary or not raw.get("weights") is Array or raw.weights.size() != 3 \
			or not raw.get("materials") is Dictionary or raw.materials.size() != 4 \
			or not raw.get("recipes") is Dictionary or raw.recipes.size() != RECIPES.size() or raw.size() != 3:
		issues.append("配置应包含三档孔位权重、四种基础材料和三种排列奖励")
		return {}
	var total := 0
	for weight: Variant in raw.weights:
		if not ItemDB.whole_number(weight, 1) or weight > 100:
			issues.append("孔位权重应为正整数百分比")
			return {}
		total += int(weight)
	if total != 100:
		issues.append("孔位权重之和应为 100")
		return {}
	for group: String in ["materials", "recipes"]:
		var material := group == "materials"
		for id: String in raw[group]:
			var entry: Variant = raw[group][id]
			if not entry is Dictionary or entry.size() != (3 if material else 2) \
					or not entry.get("stat") is String or entry.stat not in ItemDB.STAT_INFO \
					or not ItemDB.whole_number(entry.get("value"), 1) or entry.value > 100:
				issues.append("属性或数值无效 " + id)
				return {}
			if material:
				var def := ItemDB.item(id)
				if def == null or def.type != ItemDef.Type.MATERIAL or not entry.get("color") is String or not Color.html_is_valid(entry.color):
					issues.append("无效的镶嵌材料或颜色 " + id)
					return {}
			elif id not in RECIPES:
				issues.append("未知排列 " + id)
				return {}
	return raw

static func accepts(def: ItemDef) -> bool:
	return def != null and def.type == ItemDef.Type.EQUIPMENT and def.rarity == "common" and def.set_id.is_empty()

static func roll(rng: RandomNumberGenerator = null) -> Array[String]:
	ensure_loaded()
	var holes: Array[String] = []
	if _rules.is_empty():
		return holes
	var draw := rng.randi_range(1, 100) if rng != null else randi_range(1, 100)
	var weights: Array = _rules.weights
	holes.resize(3 if draw <= weights[0] else (4 if draw <= weights[0] + weights[1] else 5))
	holes.fill("")
	return holes

## 非法材料只清空该孔，不移动其余孔位，防止读档时顺序改变。
static func fix(def: ItemDef, raw: Variant, fail: Callable) -> Array[String]:
	ensure_loaded()
	var holes: Array[String] = []
	if not accepts(def) or not raw is Array or raw.size() < 3 or raw.size() > 5 or _rules.is_empty():
		fail.call("仅白色散件可带 3 至 5 孔")
		return holes
	for id: Variant in raw:
		if not id is String or (id != "" and not _rules.materials.has(id)):
			fail.call("第 %d 孔材料无效，已清空" % (holes.size() + 1))
			holes.append("")
		else:
			holes.append(id)
	return holes

static func occupied(piece: ItemStack) -> bool:
	return piece != null and piece.sockets.count("") < piece.sockets.size()

static func can_open(piece: ItemStack) -> bool:
	if piece == null or not accepts(piece.def) or piece.legacy_roll or not piece.affixes.is_empty() or piece.sockets.size() < 3 or piece.sockets.size() > 5:
		return false
	ensure_loaded()
	if _rules.is_empty():
		return false
	for id in piece.sockets:
		if id != "" and not _rules.materials.has(id):
			return false
	return true

static func materials() -> Dictionary:
	ensure_loaded()
	return _rules.get("materials", {})

## 不跨空孔。一个排列在同一件装备上最多生效一次；五孔镜像至少要两种材料。
static func patterns(holes: Array[String]) -> Array[String]:
	var found: Array[String] = []
	for i in range(2, holes.size()):
		var a := holes[i - 2]
		var b := holes[i - 1]
		var c := holes[i]
		if a.is_empty() or b.is_empty() or c.is_empty():
			continue
		if a == b and b == c and "match" not in found:
			found.append("match")
		if a != b and b != c and c != a and "prism" not in found:
			found.append("prism")
	if holes.size() == 5 and "" not in holes and holes[0] == holes[4] and holes[1] == holes[3] and holes.count(holes[0]) != 5:
		found.append("mirror")
	return found

static func _add(out: Dictionary, entry: Dictionary) -> void:
	var key: String = entry.stat
	out[key] = int(out.get(key, 0)) + int(entry.value)

static func preview(holes: Array[String]) -> Dictionary:
	ensure_loaded()
	var out := {}
	if _rules.is_empty():
		return out
	for id in holes:
		if id != "":
			_add(out, _rules.materials[id])
	for key in patterns(holes):
		_add(out, _rules.recipes[key])
	return out

static func stats(piece: ItemStack) -> Dictionary:
	return preview(piece.sockets) if occupied(piece) and can_open(piece) and not piece.is_broken() else {}

## 找到将被实际消耗的那一堆；只从材料栏已打开的格子里扣。
static func _source(inv: Inventory, id: String) -> Inventory.Ref:
	var tab := ItemDB.TYPE_IDS[ItemDef.Type.MATERIAL]
	for i in inv._capacity():
		var stack: ItemStack = inv.bag[tab][i]
		if stack != null and stack.count > 0 and stack.def.id == id:
			return Inventory.Ref.bag(tab, i)
	return null

## 操作前校验原格仍是原物。材料页满时允许用最后一份材料腾出的格子接回旧材料。
static func problem(inv: Inventory, ref: Inventory.Ref, piece: ItemStack, index: int, id: String) -> String:
	if inv == null or not can_open(piece) or inv.stack_at(ref) != piece or index < 0 or index >= piece.sockets.size() \
			or (id != "" and not _rules.materials.has(id)):
		return I18n.t("Select a socket on common gear.")
	var old := piece.sockets[index]
	if old == id:
		return I18n.t("Choose a different material.")
	var frees_slot := false
	if id != "":
		if piece.is_broken():
			return I18n.t("Repair this item before inserting a material.")
		var source := _source(inv, id)
		if source == null:
			return I18n.t("You need one of this material.")
		frees_slot = inv.stack_at(source).count == 1
	if old != "" and not frees_slot and inv.room_for(ItemDB.item(old)) < 1:
		return I18n.t("Free a material slot to recover the old piece.")
	return ""

## 预览不写入。提交时重新校验，收支与换孔全部完成后才通知背包和穿戴属性刷新。
static func change(inv: Inventory, ref: Inventory.Ref, piece: ItemStack, index: int, id: String) -> bool:
	if problem(inv, ref, piece, index, id) != "":
		return false
	var old := piece.sockets[index]
	if id != "":
		var source := _source(inv, id)
		inv._take(source, inv.stack_at(source), 1)
	if old != "":
		inv._add_quiet(ItemDB.item(old), 1)
	piece.sockets[index] = id
	RuneWords.discover(inv,piece)
	inv.changed.emit()
	return true

static func describe(entry: Dictionary) -> String:
	return "%s %s" % [ItemDB.stat_name(entry.stat), ItemDB.format_stat(entry.stat, entry.value)]

static func recipe_name(key: String) -> String:
	match key:
		"match": return I18n.t("Chorus")
		"prism": return I18n.t("Prism")
		_: return I18n.t("Mirror")

static func recipe_rule(key: String) -> String:
	match key:
		"match": return I18n.t("3 identical in a row")
		"prism": return I18n.t("3 distinct in a row")
		_: return I18n.t("5 in mirror order, 2+ kinds")

static func recipe_bonus(key: String) -> String:
	return describe(_rules.recipes[key])

static func catalog() -> Array[String]:
	ensure_loaded()
	var out: Array[String] = []
	if _rules.is_empty():
		return out
	out.append(I18n.t("3–5 sockets. Shift + right-click to fit or recover materials."))
	for key: String in RECIPES:
		out.append("%s  ·  %s  ·  %s" % [recipe_name(key), recipe_rule(key), recipe_bonus(key)])
	return out

static func lines(piece: ItemStack) -> Array[String]:
	var out: Array[String] = []
	if not can_open(piece):
		return out
	var holes := piece.sockets
	out.append(I18n.f("Sockets %d/%d", [holes.size() - holes.count(""), holes.size()]))
	if piece.max_sockets() > holes.size():
		out[0] += "  ·  " + I18n.f("%d sealed",[piece.max_sockets()-holes.size()])
	if not occupied(piece):
		return out
	if piece.is_broken():
		out.append(I18n.t("Socket bonuses inactive until repaired."))
	var names: Array[String] = []
	for id in holes:
		if id != "" and id not in names:
			names.append(id)
	for id in names:
		var n := holes.count(id)
		var entry: Dictionary = _rules.materials[id]
		out.append("%s ×%d  ·  %s %s" % [I18n.t(ItemDB.item(id).display_name), n,
			ItemDB.stat_name(entry.stat), ItemDB.format_stat(entry.stat, n * entry.value)])
	for key in patterns(holes):
		out.append("%s  ·  %s" % [recipe_name(key), recipe_bonus(key)])
	return out
