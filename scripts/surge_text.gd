class_name SurgeText
extends RefCounted
## 条件词缀，所有界面复用同一个触发门槛，装备行保留原始掷点。
const TINT := Color("82e6cf")

static func line(key: String, power: String) -> String:
	var title := ItemDB.stat_name(key) + " · "
	match key:
		"surge_dodge":
			return title + I18n.f("Perfect dodge → hit +%s%%",[power])
		"surge_area":
			return title + I18n.f("HP ≤%d%% → depth +%s%%",[GearDB.surge_rule("hp_pct"),power])
		"surge_chain":
			return title + I18n.f("%d hits → burst %s%%",[GearDB.surge_rule("hits"),power])
	return ""

static func detail(key: String) -> String:
	match key:
		"surge_dodge":
			return I18n.f("After a perfect dodge, empower the next unshielded direct hit within %s s. Misses keep it.",[seconds("dodge_ms")])
		"surge_area":
			return I18n.t("Checks HP after payment. Widens attacks and fields along the depth axis without extending forward reach.")
		"surge_chain":
			return I18n.f("Chain unshielded direct hits within %s s of each other. One count per strike. The last hit sets burst location and damage type.",[seconds("chain_ms")])
	return ""

static func seconds(rule: String) -> String:
	var ms := GearDB.surge_rule(rule)
	return I18n.num(ms / 1000.0,0 if ms % 1000 == 0 else 3)

static func notes(stack: ItemStack) -> Array[String]:
	var lines: Array[String] = []
	if stack == null or stack.affixes.is_empty():
		return lines
	var stats := stack.affix_stats()
	for key: String in SurgeRules.KEYS:
		if stats.has(key):
			lines.append(detail(key))
	if not lines.is_empty():
		lines.append(I18n.t("Only the strongest copy of each trigger applies."))
	return lines

static func search(key: String) -> String:
	return " ".join([I18n.t("Triggered"),line(key,""),I18n.t(GearDB.affix_modifier(key)),detail(key)])
