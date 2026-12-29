class_name PactText
extends RefCounted
## 装备、重铸、图鉴和方案记录共用同一句收益和代价。散射写保留值，避免误读成额外加成。
const TINT := Color("ffb288")

## 散射显示换装前后单发保留率，不将它写成增伤百分比。
static func split_change(old: int, delta: int) -> String:
	var next := old + delta
	var start := "%d%%" % old if old > 0 else "—"
	var end := "%d%%" % next if next > 0 else "—"
	return start + " → " + end

static func effect(key: String, amount: String) -> String:
	match key:
		"pact_slow":
			return I18n.f("Skill +%s%% / CD +%d%%", [amount, GearDB.pact_rule("cooldown_pct")])
		"pact_life":
			return I18n.f("Skill +%s%% / −%d%% HP", [amount, GearDB.pact_rule("life_pct")])
		"pact_steady":
			return I18n.f("Direct +%s%% / no crit", [amount])
		"pact_split":
			return I18n.f("3 lanes / %s%% each", [amount])
	return ""

static func line(key: String, amount: String) -> String:
	return ItemDB.stat_name(key) + " · " + effect(key, amount)

static func detail(key: String) -> String:
	match key:
		"pact_slow":
			return I18n.t("Only manual attack skills with a base cooldown.")
		"pact_life":
			return I18n.f("Manual attacks cost %d%% of max HP per cast. Must leave at least 1 HP.", [GearDB.pact_rule("life_pct")])
		"pact_steady":
			return I18n.t("Boosts direct melee and shot hits. Disables all critical hits, including damage over time.")
		"pact_split":
			return I18n.t("Single-lane skill shots fan out. Each target is hit once per pass. Existing fans stay unchanged.")
	return ""

## 只检查换装后的组合，卸下的那件、损坏件及其他角色的装备均不引发冲突提示。
static func notes(stack: ItemStack, p: Player) -> Array[String]:
	var lines: Array[String] = []
	if stack == null or stack.def == null or stack.affixes.is_empty():
		return lines
	var stats := stack.affix_stats()
	for key: String in PactAffixes.KEYS:
		if stats.has(key):
			lines.append(detail(key))
	if not lines.is_empty():
		lines.append(I18n.t("Only the strongest copy of each pact applies."))
	if p != null and not stack.is_broken() and (stats.has("pact_steady") or stats.has("art_crit")):
		var proposed := p.inventory.equipped.duplicate()
		proposed[stack.def.slot] = stack
		var totals := Inventory._totals_for(proposed)
		if totals.has("pact_steady") and totals.has("art_crit"):
			lines.push_front(I18n.t("Evenhanded disables your on-crit technique."))
	return lines

static func search(key: String) -> String:
	return " ".join([I18n.t("Pact"), ItemDB.stat_name(key), I18n.t(GearDB.affix_modifier(key)), detail(key), effect(key,"")])
