class_name GearLinkDB
extends RefCounted
## data/gear_links.json 控制接招窗口、共享冷却（秒）、移步距离（像素）以及联动奖励。
## 首件取实装后的攻击型首领能力，后件可为其他部位的刻印或具有对应战斗属性的散件。
## 预览只替换候选的部位，不改背包或战斗记录。升空与移步优先于无条件的上挑、回流。
const PATH := "res://data/gear_links.json"
const ORDER := ["hunt", "echo", "rise", "flow"]
const PURSUIT := ["track", "chain", "line", "slash"]
static var errors: PackedStringArray = []
static var _loaded := false
static var _data := {}

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var file := FileAccess.open(PATH, FileAccess.READ)
	_parse(JSON.parse_string(file.get_as_text()) if file != null else null)
	for issue in errors:
		push_warning("GearLinkDB: " + issue)

static func _valid(raw: Variant, bounds: Dictionary) -> bool:
	if not raw is Dictionary or raw.size() != bounds.size() or not raw.has_all(bounds.keys()):
		return false
	for key: String in bounds:
		var value: Variant = raw[key]
		if key == "fx":
			if not value is String or not FxDB.has(value):
				return false
		elif not (value is float or value is int) or not is_finite(value) or value <= 0 or value > bounds[key]:
			return false
		elif key not in ["delay", "extend", "recover"] and not ItemDB.whole_number(value, 1):
			return false
	return true

static func _parse(raw: Variant) -> void:
	errors.clear()
	_data = {}
	var keys := ["window", "cooldown", "step", "rise", "hunt", "echo", "flow", "resources"]
	if not raw is Dictionary or raw.size() != keys.size() or not raw.has_all(keys):
		errors.append("联动缺少规则或有未知项")
		return
	if not _valid({"window":raw.window, "cooldown":raw.cooldown, "step":raw.step}, {"window":10, "cooldown":30, "step":600}) or raw.cooldown < raw.window:
		errors.append("联动时间或移动距离无效")
	if not _valid(raw.rise, {"power":100, "lift":1300, "delay":2, "fx":0}) or not _valid(raw.hunt, {"power":50, "delay":2, "fx":0}) or not _valid(raw.echo, {"power":100, "delay":2, "fx":0}):
		errors.append("联动攻击参数无效")
	if not _valid(raw.flow, {"refund":50, "fx":0}) or not _valid(raw.resources, {"will":30, "extend":2, "recover":2, "aim":30, "heat":30, "steady":99, "mana":20}):
		errors.append("联动回复参数无效")
	if errors.is_empty():
		_data = raw.duplicate(true)

static func window() -> int:
	ensure_loaded()
	return int(_data.get("window", 0))

static func cooldown() -> int:
	ensure_loaded()
	return int(_data.get("cooldown", 0))

static func step() -> int:
	ensure_loaded()
	return int(_data.get("step", 0))

static func rule(kind: String) -> Dictionary:
	ensure_loaded()
	return _data.get(kind, {})

## 不把改刻的提供者当成穿戴的另一件装备。相同用途的第二件不能重复结算。
static func _parts(inv: Inventory, trial: ItemStack, effect: String) -> Dictionary:
	var worn := inv.equipped.duplicate()
	if trial != null and trial.def != null:
		worn[trial.def.slot] = trial
	var parts := {}
	for s: ItemStack in worn.values():
		if s.is_broken():
			continue
		var id := s.def.id
		var ability := BossTrophyDB.rule_for(effect) if s == trial and effect != "" else ImprintDB.resolve(inv, s)
		var mode: String = ability.get("effect", "")
		var stats := s.def.stats
		var traits := []
		if ability.get("pull", 0) > 0:
			traits.append("gather")
		if ability.get("lift", 0) > 0 or stats.get("rush_lift", 0) > 0:
			traits.append("lift")
		if mode in PURSUIT or stats.get("air_echo", 0) > 0:
			traits.append("pursuit")
		if mode == "replay":
			traits.append("replay")
		if mode in BossTrophyDB.BENEFITS or stats.get("pack_cd", 0) > 0:
			traits.append("supply")
		if mode in BossTrophyDB.ATTACKS:
			traits.append("attack")
		if not traits.is_empty():
			parts[id] = traits
	return parts

static func _matches(kind: String, a: Array, b: Array) -> bool:
	match kind:
		"rise": return "gather" in a and "lift" in b
		"hunt": return "lift" in a and "pursuit" in b
		"echo": return "pursuit" in a and "replay" in b
		"flow": return "supply" in b
	return false

static func pairs(inv: Inventory, stack: ItemStack, effect: String = "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if inv == null or window() == 0 or (stack != null and (stack.def == null or stack.is_broken())):
		return result
	var parts := _parts(inv, stack, effect)
	var ids := parts.keys()
	ids.sort()
	for kind: String in ORDER:
		for first: String in ids:
			if "attack" not in parts[first]:
				continue
			for second: String in ids:
				if first == second or (stack != null and first != stack.def.id and second != stack.def.id):
					continue
				if _matches(kind, parts[first], parts[second]):
					result.append({"kind":kind, "first":first, "second":second})
	return result

static func title(kind: String) -> String:
	match kind:
		"rise": return I18n.t("Lift strike")
		"hunt": return I18n.t("Sky pursuit")
		"echo": return I18n.t("Step echo")
		"flow": return I18n.t("Reflow")
	return ""

static func hint(kind: String) -> String:
	match kind:
		"rise": return I18n.f("Launch nearby foes for %d%%. Poise hits wear 1 more.", [int(rule("rise").power)])
		"hunt": return I18n.f("Chase an airborne or broken foe twice for %d%% each.", [int(rule("hunt").power)])
		"echo": return I18n.f("Move %d px to echo the new skill at %d%% power.", [step(),int(rule("echo").power)])
		"flow": return I18n.f("Switch skills to refund %d%% of the opener cooldown.", [int(rule("flow").refund)])
	return ""

static func suggest(stack: ItemStack, effect: String = "") -> String:
	if not ImprintDB.is_trophy(stack) or stack.is_broken() or window() == 0:
		return ""
	var ability := BossTrophyDB.rule_for(effect if effect != "" else ImprintDB.effect_id(stack))
	if ability.get("pull", 0) > 0:
		return I18n.t("Pair with launch gear for a lift strike.")
	if ability.get("lift", 0) > 0:
		return I18n.t("Pair with homing or twin cuts for pursuit.")
	if ability.get("effect") in PURSUIT:
		return I18n.t("Pair with replay gear to echo a moving attack.")
	if ability.get("effect") in BossTrophyDB.BENEFITS:
		return I18n.t("Pair with an offensive boss item to refund cooldown.")
	if ability.get("effect") == "replay":
		return I18n.t("Pair with twin cuts or homing to echo after moving.")
	return I18n.t("Pair with ward or recovery gear to refund cooldown.")
