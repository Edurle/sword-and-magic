class_name BondText
extends RefCounted
## 星图、重铸页、技能提示与训练记录共用名称和实际档位。仅使用传入的试算值或战斗快照。
const TITLES := {"pull":"Inward pull","relay":"Spell relay","burst":"Final blow"}
const SPACING := {"pull":"Adjacent","relay":"One path apart","burst":"Opposite"}
const COLORS := {"pull":Color("82ecd8"),"relay":Color("aeafff"),"burst":Color("ffac72")}
const LEVELS := ["I","II","III"]

static func category(id: String) -> String:
	if LegendDB.has(id):
		return I18n.t("Legends")
	return I18n.t("Rewrite" if JewelDB.catalog[id].has("target") else "Conversion")

static func title(kind: String) -> String:
	return I18n.t(TITLES[kind])

static func label(bond: Dictionary) -> String:
	if bond.is_empty():
		return I18n.t("No bond")
	return title(bond.kind)+" "+LEVELS[bond.tier-1]

static func effect(bond: Dictionary) -> String:
	match bond.kind:
		"pull": return I18n.f("Last hit pulls in  ·  Stagger +%d ms",[bond.value])
		"relay": return I18n.f("Other bound cooldowns −%d ms on hit",[bond.value])
		_: return I18n.f("Final hit damage +%d%%",[bond.value])

static func summary(bond: Dictionary) -> String:
	return label(bond)+"   ·   "+effect(bond)

static func hint(bond: Dictionary, count: int) -> String:
	if count == 0:
		return I18n.t("Bind a skill to Echo, Starfall or Seal to use the bond.")
	if bond.is_empty():
		return I18n.t("Socket two jewels on different paths.")
	match bond.kind:
		"pull": return I18n.t("Replaces launch and knockdown. Armor still applies.")
		"relay":
			if count < 2:
				return I18n.t("Bind a second skill for the cooldown refund.")
			return I18n.t("First unshielded hit only. No refund for the casting skill.")
		_: return I18n.f("Last strike only. Warrior skills also deal +%d poise damage.",[bond.poise])
