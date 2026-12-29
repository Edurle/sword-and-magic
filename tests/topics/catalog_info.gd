extends "res://tests/harness.gd"
## 图鉴按物品原件展示。直接从数据表、真实背包交易和难度保底核对各行，不需要进战斗。

func _test_catalog_info_gear() -> void:
	var def := ItemDB.item("fault_focus")
	var lines := CatalogInfo.effects(def)
	var text := "\n".join(lines)
	var outfit := ItemDB.item_set(def.set_id)
	_check(lines.front() == I18n.t(def.desc) and text.contains(ItemDB.stat_name("atk") + " +5") and text.contains(I18n.t(outfit.display_name)) and text.contains(I18n.t(outfit.desc)), "CATALOG: base effect precedes stats and the set bonus")
	for move: Dictionary in GearMoveDB.moves(def.id):
		_check(text.contains(I18n.t(SkillDB.skill(move.skill).display_name)) and text.contains(I18n.t(move.desc)), "CATALOG: each altered skill includes its own mechanic")
	var stone := ItemDB.item("steam_guard")
	var notes := CatalogInfo.effects(stone)
	_check(notes.has(I18n.t(GearArts.STONE_HINT)) and notes.count(I18n.t(stone.desc)) == 1, "CATALOG: stone charge explained without repeating the finisher")

func _test_catalog_info_reaction() -> void:
	var def := ItemDB.item("trophy_thunder_ruins")
	var text := "\n".join(CatalogInfo.effects(def))
	var reaction := GearAilmentDB.describe(def.id)
	_check(not reaction.is_empty() and text.contains(reaction) and text.contains(GearLinkDB.suggest(ItemStack.new(def))), "CATALOG: trophies show the ailment and link mechanics of the original drop")

func _test_catalog_info_ranges() -> void:
	var def := ItemDB.item("knight_blade")
	var lines := CatalogInfo.affixes(def, 3, "random")
	_check(lines.size() == GearDB.affix_pool_for(def).size() and lines.has(I18n.t("Prefix") + "  ·  " + ItemDB.stat_name("hp") + " +30–+50") and lines.has(I18n.t("Suffix") + "  ·  " + ItemDB.stat_name("crit") + " +1%–+3%"), "CATALOG: level scaling and percentages in the full weapon pool")
	_check(CatalogInfo.affixes(def, 3, "fixed") == lines and CatalogInfo.affixes(def, 3, "") == lines and not CatalogInfo.affixes(ItemDB.item("iron_sword"), 3, "random").is_empty(), "CATALOG: ordinary fixed, purchased and low-rarity equipment now show affix ranges")

func _test_catalog_info_floor() -> void:
	var def := ItemDB.item("trophy_forest_trail")
	var base := CatalogInfo.affixes(def, 1, "trophy")
	for kind: String in ["relic", "job", "random"]:
		_check(CatalogInfo.affixes(def, 3, kind) == base, "CATALOG: ordinary sources never inherit a targeted floor")
	for kind: String in ["target", "single", "trophy"]:
		var health := ItemDB.stat_name("hp") + " +10–+30 · "
		var medium := CatalogInfo.affixes(def, 2, kind)
		_check(medium.has(health + I18n.f("First affix %s", ["+20–+30"])) and medium.has(ItemDB.stat_name("attack_speed") + " +1%–+2% · " + I18n.f("First affix %s", ["+2%"])), "CATALOG: the first affix floor rounds up at tier two")
		_check(CatalogInfo.affixes(def, 3, kind).has(health + I18n.f("First affix %s", ["+30"])), "CATALOG: highest difficulty caps only the first value")

func _test_catalog_info_sources() -> void:
	var sources := CatalogInfo.outside(ItemDB.item("training_sword"), "warrioress")
	var forge := I18n.f("Shop   %s", [I18n.t(ShopDB.shop("forge").display_name)])
	_check(sources.has(I18n.t("Starting gear")) and sources.has(forge + " · 30 G"), "CATALOG: starter gear may also be purchased")
	_check(CatalogInfo.outside(ItemDB.item("iron_sword"), "warrioress").has(I18n.t("Starting gear")) and CatalogInfo.outside(ItemDB.item("trophy_forest_trail"), "warrioress").is_empty(), "CATALOG: starter bag and dungeon exclusive are not confused")
	_check(CatalogInfo.outside(ItemDB.item("steam_guard"), "steamwright").is_empty(), "CATALOG: dungeon exchange is listed with its route only")

func _test_catalog_info_owned() -> void:
	var inv := Inventory.new()
	var def := ItemDB.item("training_sword")
	inv.apply_starter({"equipped": {"weapon": def.id}})
	inv.add(def, 2)
	_check(CatalogInfo.owned(inv, def.id) == 3, "CATALOG: both equipped and spare copies count")
	inv.sell("forge", inv.equipment_refs(true).front())
	_check(inv.buyback_of("forge").size() == 1 and CatalogInfo.owned(inv, def.id) == 2 and CatalogInfo.owned(inv, "iron_sword") == 0, "CATALOG: sold copies and other item IDs do not count")
