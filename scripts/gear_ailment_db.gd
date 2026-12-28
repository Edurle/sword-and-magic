class_name GearAilmentDB
extends RefCounted
## data/gear_ailments.json 按异常类型登记开启收招的装备。sources 为提供异常的首领能力，
## catalyst 为强化收招的装备。两者可独立使用，跟随刻印的能力来源，不跟随触发条件。
## time / cooldown / delay / break_time 用秒，damage 为每跳攻击百分比，power 为收招段百分比。
## reach 和 depth 是扩散椭圆的半轴（像素）。同一种能力只登记一次。

const PATH := "res://data/gear_ailments.json"
const ORDER := ["freeze", "bleed", "shock", "poison", "curse"]
const LIMITS := {
	"bleed":{"damage":30, "bonus":100, "break_time":5},
	"poison":{"damage":30, "reach":900, "depth":300, "targets":5},
	"freeze":{"power":100, "chill_power":100, "delay":1, "lift":1200},
	"curse":{"reach":900, "depth":300, "break_time":5},
	"shock":{"damage":30, "power":50, "delay":1, "charges":3},
}
static var errors: PackedStringArray = []
static var _loaded := false
static var _rules := {}
static var _items := {}

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var file := FileAccess.open(PATH, FileAccess.READ)
	_parse(JSON.parse_string(file.get_as_text()) if file != null else null)
	for problem in errors:
		push_warning("GearAilmentDB: " + problem)

static func _parse(raw: Variant) -> void:
	errors.clear()
	_rules.clear()
	_items.clear()
	if not raw is Dictionary or not raw.has_all(ORDER) or raw.size() != ORDER.size():
		errors.append("异常联动缺少规则或存在未知项")
		return
	for kind: String in ORDER:
		var row: Variant = raw[kind]
		if not row is Dictionary or not _valid(kind, row):
			errors.append("异常联动参数、装备或特效无效 " + kind)
			continue
		_rules[kind] = row.duplicate(true)
		for id: String in row.sources + [row.catalyst]:
			_items[id] = kind

static func _valid(kind: String, row: Dictionary) -> bool:
	var limits := {"time":12, "cooldown":20}
	limits.merge(LIMITS[kind])
	if not row.has_all(["sources","catalyst","fx"]) or row.size() != limits.size() + 3 or not row.has_all(limits.keys()):
		return false
	if not row.fx is String or not FxDB.has(row.fx) or not row.sources is Array or row.sources.is_empty():
		return false
	if not AilmentDB.has(kind) or (kind == "freeze" and not AilmentDB.has("frost")) or (limits.has("break_time") and not AilmentDB.has("armor_break")):
		return false
	for key: String in limits:
		var v: Variant = row[key]
		if not (v is int or v is float) or not is_finite(v) or v <= 0 or v > limits[key]:
			return false
		if key not in ["time","delay","break_time"] and not ItemDB.whole_number(v,1):
			return false
	if row.cooldown < row.time or (kind == "freeze" and row.chill_power > row.power):
		return false
	var used := {}
	for id: Variant in [row.catalyst] + row.sources:
		if not id is String or not ItemDB.has(id) or used.has(id) or _items.has(id):
			return false
		var def := ItemDB.item(id)
		if def.type != ItemDef.Type.EQUIPMENT or (id != row.catalyst and BossTrophyDB.rule_for(id).is_empty()):
			return false
		used[id] = true
		if id != row.catalyst and def.slot == ItemDB.item(row.catalyst).slot:
			return false
	return true

static func rule(kind: String) -> Dictionary:
	ensure_loaded()
	return _rules.get(kind, {})

static func kind_for(id: String) -> String:
	ensure_loaded()
	return _items.get(id, "")

static func power_id(inv: Inventory, stack: ItemStack) -> String:
	if stack == null or stack.def == null or stack.is_broken():
		return ""
	if inv == null:
		return stack.def.id
	return ImprintDB.resolve(inv,stack).get("donor",stack.def.id)

static func loadout(inv: Inventory) -> Dictionary:
	var active := {}
	for piece: ItemStack in inv.equipped.values():
		var id := power_id(inv, piece)
		var kind := kind_for(id)
		if kind == "":
			continue
		if not active.has(kind):
			active[kind] = {"source":false, "boost":false}
		active[kind]["boost" if rule(kind).catalyst == id else "source"] = true
	return active

static func title(kind: String) -> String:
	match kind:
		"bleed": return I18n.t("Rupture")
		"poison": return I18n.t("Poison bloom")
		"freeze": return I18n.t("Icebreak")
		"curse": return I18n.t("Pass the curse")
		"shock": return I18n.t("Arc burst")
	return ""

static func effect(kind: String) -> String:
	var r := rule(kind)
	match kind:
		"bleed": return I18n.f("Collect remaining bleed damage +%d%%.",[int(r.bonus)])
		"poison": return I18n.f("Pass remaining poison to up to %d foes.",[int(r.targets)])
		"freeze": return I18n.f("Shatter freeze or frost for %d%% or %d%% area damage.",[int(r.power),int(r.chill_power)])
		"curse": return I18n.f("Break armor for %ss. Pass remaining curse to a foe.",[I18n.num(r.break_time,1)])
		"shock": return I18n.f("Basic hits charge up to %d extra bolts. Each deals %d%%.",[int(r.charges),int(r.power)])
	return ""

static func boost(kind: String) -> String:
	match kind:
		"bleed": return I18n.f("Rupture also breaks armor for %ss.",[I18n.num(rule(kind).break_time,1)])
		"poison": return I18n.t("Keep poison on the original foe after spreading.")
		"freeze": return I18n.t("The ice blast also launches nearby foes.")
		"curse": return I18n.t("The new curse target also loses armor.")
		"shock": return I18n.t("Arc burst starts with one extra charge.")
	return ""

static func describe(id: String) -> String:
	var kind := kind_for(id)
	if kind.is_empty():
		return ""
	var r := rule(kind)
	var lines := PackedStringArray()
	if id == r.catalyst:
		lines.append(I18n.f("%s · %s", [title(kind),boost(kind)]))
		lines.append(I18n.f("Source example · %s",[I18n.t(ItemDB.item(r.sources[0]).display_name)]))
	else:
		lines.append(I18n.f("%s · Skill hit inflicts %s for %ss · %ds CD", [title(kind),I18n.t(AilmentDB.ailment(kind).display_name),I18n.num(r.time,1),int(r.cooldown)]))
		lines.append(I18n.f("With %s · %s", [I18n.t(ItemDB.item(r.catalyst).display_name),boost(kind)]))
	lines.append(I18n.t("Basic finisher or heavy hit") + " · " + effect(kind))
	return "\n".join(lines)
