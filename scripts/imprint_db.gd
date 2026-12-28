class_name ImprintDB
extends RefCounted
## 铁匠铺的首领刻印。data/imprints.json 只定义改刻金币 gold、每次提取所得纹章 seals、
## 换触发条件增加的冷却秒数 penalty。收录与消耗归 Inventory，每件装备仅保存来源 id。
## 同部位的首领件可以分别提供效果和触发条件，原件始终可选。派生规则不改共享掉落表。
const PATH := "res://data/imprints.json"
static var errors: PackedStringArray = []
static var _loaded := false
static var _costs := {}

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var file := FileAccess.open(PATH, FileAccess.READ)
	_parse(JSON.parse_string(file.get_as_text()) if file != null else null)
	for error in errors:
		push_warning("ImprintDB: " + error)

static func _parse(raw: Variant) -> void:
	_costs = {}
	errors.clear()
	var bounds := {"gold": 1000000, "seals": 99, "penalty": 30}
	if not raw is Dictionary or raw.size() != bounds.size() or not raw.has_all(bounds.keys()):
		errors.append("刻印配置需要 gold、seals、penalty 三项")
		return
	for key: String in bounds:
		if not ItemDB.whole_number(raw[key], 1) or raw[key] > bounds[key]:
			errors.append("刻印配置超出范围 " + key)
	if errors.is_empty():
		_costs = raw.duplicate()

static func enabled() -> bool:
	ensure_loaded()
	return not _costs.is_empty()

static func seals() -> int:
	ensure_loaded()
	return int(_costs.get("seals", 0))

static func penalty() -> int:
	ensure_loaded()
	return int(_costs.get("penalty", 0))

static func is_trophy(stack: ItemStack) -> bool:
	return stack != null and stack.def != null and not BossTrophyDB.source(stack.def.id).is_empty()

static func allowed(book: Dictionary, host: String, source: String) -> bool:
	if BossTrophyDB.source(host).is_empty():
		return false
	return host == source or (book.has(source) and not BossTrophyDB.source(source).is_empty() and ItemDB.item(host).slot == ItemDB.item(source).slot)

static func choices(inv: Inventory, stack: ItemStack) -> PackedStringArray:
	var ids := PackedStringArray()
	if is_trophy(stack):
		var host := stack.def.id
		ids.append(host)
		for id: String in inv.imprints:
			if id != host and allowed(inv.imprints, host, id):
				ids.append(id)
	return ids

static func effect_id(stack: ItemStack) -> String:
	return stack.def.id if stack.imprint_effect.is_empty() else stack.imprint_effect

static func trigger_id(stack: ItemStack) -> String:
	return stack.def.id if stack.imprint_trigger.is_empty() else stack.imprint_trigger

static func same_trigger(a: String, b: String) -> bool:
	return BossTrophyDB.rule_for(a).get("trigger", "") == BossTrophyDB.rule_for(b).get("trigger", "")

static func price(stack: ItemStack, effect: String, trigger: String) -> int:
	ensure_loaded()
	if stack.def.id == effect and same_trigger(stack.def.id, trigger):
		return 0
	return int(_costs.get("gold", 0))

static func cooldown(effect: String, trigger: String) -> float:
	var base := float(BossTrophyDB.rule_for(effect).get("cooldown", 0))
	return base if same_trigger(effect, trigger) else base + penalty()

static func resolve(inv: Inventory, stack: ItemStack) -> Dictionary:
	var host := stack.def.id
	var native := BossTrophyDB.rule_for(host)
	if native.is_empty() or not stack.is_imprinted() or not enabled():
		return native
	var effect := effect_id(stack)
	var trigger := trigger_id(stack)
	if not allowed(inv.imprints, host, effect) or not allowed(inv.imprints, host, trigger):
		return native
	var rule := BossTrophyDB.rule_for(effect).duplicate()
	rule.item = host
	rule.donor = effect
	rule.trigger = BossTrophyDB.rule_for(trigger).trigger
	rule.cooldown = cooldown(effect, trigger)
	return rule

## 条件与效果分别按正式规则生成，不从已翻译的整句拆字段。
static func trigger_text(id: String) -> String:
	match BossTrophyDB.rule_for(id).get("trigger", ""):
		"hit": return I18n.t("Skill hit")
		"finish": return I18n.t("Skill kill")
		"air": return I18n.t("Hit an airborne foe")
		"pair": return I18n.t("Hit two foes in one cast")
		"far": return I18n.t("Hit at 300+ px")
		"chain": return I18n.t("Two skills hit in 5s")
		"near": return I18n.t("Hit within 200 px")
		"third": return I18n.t("Every third cast that hits")
		"wound": return I18n.t("Leave a foe alive at ≤50% HP")
	return ""

static func effect_text(id: String) -> String:
	var rule := BossTrophyDB.rule_for(id)
	if rule.is_empty():
		return ""
	var power := int(rule.power)
	var action := ""
	match rule.effect:
		"ward": return I18n.f("Block one physical hit for %ds", [power])
		"mana": return I18n.f("Restore %d%% MP", [power])
		"heal": return I18n.f("Restore %d%% HP", [power])
		"refund": return I18n.f("Refund %d%% of skill cooldown", [power])
		"dial": return I18n.f("Double cooldown recovery inside dial for %ds", [power])
		"replay": return I18n.f("Replay hit after %ss at %d%% power", [I18n.num(rule.delay, 2), power])
		"slash": action = I18n.f("Twin cuts after %ss", [I18n.num(rule.delay, 2)])
		"line": action = I18n.t("Advancing blasts")
		"burst": action = I18n.t("Stationary blast")
		"flank": action = I18n.t("Strike adjacent lanes")
		"track": action = I18n.t("Homing strike")
		"chain": action = I18n.t("Arc to nearby foes")
		"return": action = I18n.t("Wave back to origin")
		"orbit": action = I18n.t("Pulse around you")
	action += " %d%%" % power
	if rule.beats > 1:
		action += " ×%d" % int(rule.beats)
	if rule.pull > 0:
		action += " + " + I18n.t("Pull inward")
	if rule.lift > 0:
		action += " + " + I18n.t("Launch foes")
	return action

static func describe(effect: String, trigger: String) -> String:
	if BossTrophyDB.source(effect).is_empty() or BossTrophyDB.source(trigger).is_empty():
		return ""
	var seconds := cooldown(effect, trigger)
	var cd := I18n.f("%ss cooldown", [I18n.num(seconds, 0 if is_equal_approx(seconds, roundf(seconds)) else 2)])
	return " · ".join([trigger_text(trigger), effect_text(effect), cd])
