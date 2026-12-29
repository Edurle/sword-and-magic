class_name BaseTraits
extends RefCounted
## 底材只在白色散件上出现。base_traits.json 以物品 id 绑定效果，power 是品质 100 时的强度。
## 时长与冷却均用毫秒。品质只改变强度，藏词的完整顺序仍然由 RuneWords 解析。
const PATH := "res://data/base_traits.json"
const SLOTS := {
	"aftercut":"weapon", "line":"weapon", "lift":"weapon", "gather":"weapon", "bleed":"weapon", "twin":"weapon",
	"physical":"top", "magic":"bottom", "stride":"shoes", "haste":"shoulder", "mana":"belt",
	"armor":"shoulder", "step":"shoes", "life":"belt", "shelter":"top", "refund":"bracelet",
	"focus":"title", "reserve":"necklace", "tempo":"ring", "clarity":"earring"
}
const TIMED := ["physical", "magic", "stride", "haste", "shelter", "focus", "tempo", "bleed"]
static var errors: Array[String] = []
static var _loaded := false
static var _rules := {}

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_rules = parse(JSON.parse_string(FileAccess.get_file_as_string(PATH)), errors)
	for issue: String in errors:
		push_warning("BaseTraits: " + issue)

static func _valid(row: Dictionary) -> bool:
	for key: String in ["id","name","desc","effect"]:
		if not row.get(key) is String or row[key].strip_edges().is_empty():
			return false
	var def := ItemDB.item(row.id)
	if not WhiteSockets.accepts(def) or SLOTS.get(row.effect) != def.slot:
		return false
	var limits := {"power":2000 if row.effect == "armor" else 100, "cooldown_ms":30000}
	var fields := 4
	if row.effect in TIMED:
		limits.duration_ms = 10000
	if row.effect in BaseAttack.PULSES:
		if not row.get("fx") is String or not FxDB.has(row.fx):
			return false
		limits.merge({"radius":800, "depth":400, "delay_ms":1000})
		fields += 1
	if row.effect in ["lift","gather"]:
		limits.force = 1500
	for key: String in limits:
		if not ItemDB.whole_number(row.get(key),1) or row[key] > limits[key]:
			return false
	return row.size() == fields + limits.size()

static func parse(raw: Variant, issues: Array[String]) -> Dictionary:
	var out := {}
	var names := {}
	if not raw is Array or raw.is_empty():
		issues.append("需要白装底材列表")
		return out
	for row: Variant in raw:
		if not row is Dictionary or not _valid(row) or out.has(row.id) or names.has(row.name):
			issues.append("底材、效果或参数无效或重复，行号 " + str(out.size()+1))
			return {}
		var entry: Dictionary = row.duplicate()
		entry.merge({"duration_ms":0,"delay_ms":0,"radius":0,"depth":0,"force":0,"fx":""})
		out[row.id] = entry
		names[row.name] = true
	return out

static func rule(def: ItemDef) -> Dictionary:
	if not WhiteSockets.accepts(def):
		return {}
	ensure_loaded()
	return _rules.get(def.id,{})

static func title(def: ItemDef) -> String:
	return I18n.t(rule(def).get("name",""))

static func quality(piece: ItemStack) -> int:
	return piece.quality if piece != null and ItemStack.valid_quality(piece.def,piece.quality) else 100

static func value(def: ItemDef, grade: int) -> int:
	var scale := 100 + 2 * (clampi(grade,ItemStack.QUALITY_MIN,ItemStack.QUALITY_MAX) - 100)
	return roundi(int(rule(def).get("power",0)) * scale / 100.0)

static func power(piece: ItemStack) -> int:
	return value(piece.def,quality(piece))

static func _seconds(ms: int) -> String:
	return I18n.num(ms / 1000.0,0 if ms % 1000 == 0 else (1 if ms % 100 == 0 else 2))

static func describe_value(def: ItemDef, strength: int) -> String:
	var row := rule(def)
	if row.is_empty():
		return ""
	var detail := I18n.t(row.desc).format({"pct":str(strength)+"%", "time":_seconds(row.duration_ms), "seconds":_seconds(strength)})
	return I18n.f("%s  ·  %ss CD",[detail,_seconds(row.cooldown_ms)])

static func describe(piece: ItemStack) -> String:
	return describe_value(piece.def,power(piece))

## 只临时替换候选件所在槽，不动背包，不登记发现。品质相同由装备栏顺序决定。
static func winners(gear: Dictionary, candidate: ItemStack = null, holes: Array[String] = []) -> Dictionary:
	var result := {}
	for slot: Dictionary in ItemDB.slots():
		var preview: bool = candidate != null and candidate.def.slot == slot.id
		var piece: ItemStack = candidate if preview else gear.get(slot.id)
		if piece == null or piece.is_broken() or not WhiteSockets.can_open(piece) or rule(piece.def).is_empty():
			continue
		var word := RuneWords.match_id(holes if preview else piece.sockets)
		if word != "" and (not result.has(word) or quality(piece) > quality(result[word])):
			result[word] = piece
	return result

static func bindings(gear: Dictionary) -> Dictionary:
	var result := {}
	var best := winners(gear)
	for word: String in best:
		result[best[word].def.id] = word
	return result

## 冲突时指出胜出者。只解释已经发现的词，试配不泄露尚未收集的顺序。
static func priority(inv: Inventory, piece: ItemStack, holes: Array[String]) -> String:
	var word := RuneWords.match_id(holes)
	var hint := I18n.t("The highest quality wins for each word, then equipment slot order.")
	if word == "" or word not in inv.words or piece.is_broken():
		return hint
	var best: ItemStack = winners(inv.equipped,piece,holes).get(word)
	if best == null:
		return hint
	if best != piece:
		return I18n.f("Priority goes to %s (%d%%).",[I18n.t(best.def.display_name),quality(best)])
	var old: ItemStack = winners(inv.equipped).get(word)
	if old != null and old != piece:
		return I18n.f("Will replace the trait on %s (%d%%).",[I18n.t(old.def.display_name),quality(old)])
	return hint

static func status(inv: Inventory, piece: ItemStack, holes: Array[String]) -> String:
	if not WhiteSockets.can_open(piece) or rule(piece.def).is_empty():
		return ""
	var word := RuneWords.match_id(holes)
	if word.is_empty():
		return I18n.t("Incomplete")
	if piece.is_broken():
		return I18n.t("Repair first")
	if winners(inv.equipped,piece,holes).get(word) != piece:
		return I18n.t("Outranked")
	if inv.equipped.get(piece.def.slot) != piece:
		return I18n.t("Equip to activate")
	return I18n.t("Active") if holes == piece.sockets else I18n.t("Will activate")
