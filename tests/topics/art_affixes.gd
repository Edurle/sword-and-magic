extends "res://tests/harness.gd"
## 职业秘技词缀沿用现有的散件生成、转换和存档格式。按实际穿着比较，不让超额等级变成虚假收益。

func _roll(id: String, roll: int) -> ItemStack:
	var rng := RandomNumberGenerator.new()
	rng.seed = roll
	return GearDB.generate(ItemDB.item(id), rng)

func _test_art_rules() -> void:
	ArtAffixes.ensure_loaded()
	_check(ArtAffixes.errors.is_empty() and ArtAffixes.target("art_edge","sorceress") == "thunder_strike" and ArtAffixes.target("art_echo","warrioress") == "moon_hook", "ART: shared key resolves a distinct action for each base job")
	_check(ArtAffixes.target("art_crit","hawk_eye") == "flying_blade" and ArtAffixes.target("art_echo","hawk_eye") == "pin_feather", "ART: advanced class retains both base techniques")
	_check(ArtAffixes.target("art_crit","bad").is_empty() and ArtAffixes.target("crit","archer").is_empty() and not ArtAffixes.special("skill"), "ART: unknown jobs and ordinary stats have no target")
	_check(ArtAffixes.cooldown() == 2.0 and is_equal_approx(ArtAffixes.delay(),0.18), "ART: data-driven seconds for cooldown and repeat delay")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ArtAffixes.PATH))
	var errors: Array[String] = []
	for key: String in ArtAffixes.FIELDS:
		var probe := data.duplicate(true)
		probe[key] = 0
		var result := ArtAffixes.parse(probe, errors)
		_check(result.is_empty() and errors.size() == 1, "ART: zero is unsafe for " + key)
		errors.clear()
	var bad := data.duplicate(true)
	bad.jobs.warrioress.art_point = "moon_hook"
	bad.jobs.archer.art_edge = "steam_bolt"
	bad.jobs.steamwright.art_finish = "iron_body"
	bad.jobs.erase("sorceress")
	bad.jobs["hawk_eye"] = data.jobs.archer
	bad["unknown"] = true
	var filtered := ArtAffixes.parse(bad, errors)
	_check(errors.size() == 6 and filtered.get("jobs",{}).keys() == ["swordsman"], "ART: reject duplicates, foreign skills, passives, missing roles, advances and unknown keys")

func _test_art_roll() -> void:
	var allowed := true
	var keys := {}
	for id in ItemDB.ids():
		var def := ItemDB.item(id)
		if def.type != ItemDef.Type.EQUIPMENT:
			continue
		var count := 0
		for entry in GearDB.affix_pool_for(def):
			if ArtAffixes.special(entry.stat):
				count += 1
				keys[entry.stat] = true
				allowed = allowed and entry.get("variable_only",false) and entry.weight <= 2.0 and entry.per_level == 0
		allowed = allowed and (count > 0) == (def.rarity in ["rare","unique","legendary"] and def.set_id.is_empty())
	_check(allowed and keys.size() == 6, "ART: only rare, unique and legendary loose gear rolls low-weight techniques")
	var found := {}
	var matching := false
	for i in 300:
		var s := _roll("moonlit_sabre", i)
		var stats := s.affix_stats()
		for key: String in stats:
			if ArtAffixes.special(key):
				found[key] = true
		if stats.has("art_crit") and stats.has("art_point") or stats.has("art_echo") and stats.has("art_edge"):
			matching = true
	_check(matching and found.size() == 6, "ART: rank plus matching trigger can coexist on the same actual drop")
	var pursuit := _roll("wolf_fang_dagger",111802)
	var sword := _roll("wolf_fang_dagger",47780)
	_check(pursuit.affix_stats() == {"art_point":2.0,"art_crit":24.0} and sword.affix_stats() == {"art_edge":2.0,"art_echo":36.0}, "ART: a level-one rare weapon rolls either matching pair")
	_check(GearDB.affix_modifier("art_edge") == "Moonlit" and GearDB.affix_modifier("art_echo") == "of Reprise" and GearDB.rolled_name(sword) == I18n.t(sword.def.display_name), "ART: technique modifiers retain distinct names without renaming the rare base")
	_check(GearDB.affix_range(GearDB.affix_entry("art_edge"),60) == Vector2i(1,2) and GearDB.affix_range(GearDB.affix_entry("art_crit"),60) == Vector2i(24,46) and GearDB.affix_range(GearDB.affix_entry("art_echo"),60) == Vector2i(27,48), "ART: special bounds never scale with base level")

func _test_art_save() -> void:
	var gear := _roll("wolf_fang_dagger",47780)
	var i := -1
	for j in gear.affixes.size():
		if gear.affixes[j].id == "art_echo":
			i = j
	if i >= 0:
		gear.affixes[i].locked = true
	var saved := gear.to_save()
	var clean: Dictionary = SaveDB._stack(saved, "art")
	var copy := ItemStack.from_save(clean)
	_check(i >= 0 and saved == copy.to_save() and copy.locked_affixes() == 1, "ART: persistence uses the existing lock, quality and value fields")
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var held := i >= 0
	var special := false
	for j in 100:
		var result := GearDB.reroll_affixes(copy,rng)
		held = held and result.changed == 1 and result.lines[i] == gear.affixes[i]
		copy.affixes = result.lines
		special = special or (held and copy.affixes[1-i].id in ArtAffixes.RANKS)
	_check(held and special, "ART: reforging around a locked trigger can roll another special rank")
	var issues := []
	var sanitized := GearDB.fix_affixes(gear.def, [{"id":"art_echo","value":999},{"id":"art_edge","value":12}], "art", func(e: String): issues.append(e))
	_check(issues.size() == 2 and sanitized.size() == 2 and sanitized[0].value == 48 and sanitized[1].value == 2, "ART: forged values stop at each roll limit")
	issues.clear()
	var wrong := GearDB.fix_affixes(ItemDB.item("falcon_ring"), [{"id":"art_echo","value":39}], "ring", func(e: String): issues.append(e))
	_check(wrong.is_empty() and issues.size() == 1, "ART: a trigger cannot be copied to an ineligible slot")

func _test_art_totals() -> void:
	var stats := {"art_edge":7, "art_crit":96, "art_echo":96, "art_point":-1}
	_check(ArtAffixes.power(stats,"art_echo") == 80 and ArtAffixes.power(stats,"art_crit") == 75 and ArtAffixes.power(stats,"art_point") == 0, "ART: repeat and pursuit use distinct ceilings and never go negative")
	_check(ArtAffixes.bonus(stats,"archer","pin_feather") == 3 and ArtAffixes.bonus(stats,"archer","moon_hook") == 0 and ArtAffixes.bonus(stats,"archer","") == 0, "ART: class-specific rank is capped and not shared with another job")
	var inv := Inventory.new()
	var weapon := _roll("wolf_fang_dagger",47780)
	var ring := _roll("falcon_ring",752)
	inv.equipped.weapon = weapon
	inv.equipped.ring = ring
	var other := ring.split(1)
	other.affixes[0].value = 2
	_check(inv.stat_totals().get("art_edge") == 3 and not inv.equip_delta(other).has("art_edge"), "ART: gear comparison cannot promise a fourth level")
	ring.affixes[0].value = 2
	_check(inv.stat_totals().get("art_edge") == 3, "ART: whole outfit is capped before reaching the player")
	weapon.durability = 0
	_check(inv.stat_totals().get("art_edge") == 2 and not inv.stat_totals().has("art_echo"), "ART: broken weapons contribute neither trigger nor rank")

func _test_art_text() -> void:
	var job := "sorceress"
	var sword := ItemDB.item("wolf_fang_dagger")
	var lines := CatalogInfo.affixes(sword,3,"single",job)
	var pool := " ".join(lines)
	_check(lines.size() == GearDB.affix_pool_for(sword).size() and pool.contains("Thunder Strike rank +1–+2") and pool.contains("Gear cap +3"), "ART: the catalog names the target, range and maximum")
	_check(pool.contains("Echo · Thunder Strike 27–48%") and pool.contains("First affix 48%") and pool.contains("On crit · Fire Bolt 24–46%"), "ART: triggered damage uses a coefficient and actual first-line guarantee")
	_check(ArtText.label("art_edge","archer") == "Woodland Arrow rank" and ArtText.label("crit","archer") == ItemDB.stat_name("crit"), "ART: only technique labels switch with the viewer")
	var gear := _roll("wolf_fang_dagger",47780)
	var title := " ".join(TrialText._extras(gear.to_save(),job))
	_check(title.contains("Thunder Strike rank +2") and title.contains("Echo · Thunder Strike 36%"), "ART: trial history formats the recorded job, not a generic key")
	_check(ArtText.hint("art_crit").contains("2 s") and ArtText.hint("art_crit").contains("75%") and ArtText.hint("art_echo").contains("80%"), "ART: trigger explanations state cooldown and ceilings")

func _test_art_view() -> void:
	var old := Game.new_class
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "sorceress"
	var main := await _spawn()
	Game.new_class = old
	var g := _game(main)
	var p := g.player
	var items: CanvasLayer = main.get_node("ItemUI")
	var s := _roll("wolf_fang_dagger",47780)
	var inv := p.inventory
	inv.add_stack(s)
	items.show_item_tooltip(s.def,"","",s)
	var ground := GroundItem.new()
	ground.stack = s
	_check(ground.caption().suffix.contains("Rare technique") and ground.caption().name == GearDB.rolled_name(s), "ART: ground tag reveals a special before pickup")
	ground.free()
	var hints := ArtText.notes(s,p)
	_check(hints.size() == 3 and hints[0] == "Requires learning · Thunder Strike" and items._tt_extra.visible, "ART: a shared missing target appears once before its two effects")
	p.skills.grant("thunder_strike")
	_check(ArtText.notes(s,p).size() == 2, "ART: learning immediately removes the warning")
	for slot in inv.equipment_refs(true):
		if inv.stack_at(slot) == s:
			inv.equip_from(slot)
			break
	inv.changed.emit()
	var ui: CanvasLayer = main.get_node("SkillUI")
	ui.toggle_window()
	ui._show_tooltip(ui.tree_slot("thunder_strike"))
	_check(_tooltip_rows(ui).get("Skill echo") == "After 0.18 s · 36% power" and ui._tt_kind.text.ends_with("Lv.3"), "ART: skill page reports effective rank and actual echo strength")
	ui.toggle_window()
	var book := GearCatalog.new()
	book.prepare(g)
	book.filter("Echo Thunder Strike", "weapon", 0)
	_check(s.def in book.results and ItemDB.item("ember_blade") not in book.results, "ART: catalog searches include supported technique names")
	var shop: ShopUI = main.get_node("ShopUI")
	shop.open("forge")
	shop._select_tab(ShopUI.Tab.REROLL)
	for i in shop.row_count():
		if shop.row(i).stack.affix_stats().has("art_echo"):
			shop._reroll_clicked(i)
			break
	var labels := ""
	for i in shop.row_count():
		labels += shop.row(i).label
	_check(labels.contains("Thunder Strike rank +2") and labels.contains("Echo · Thunder Strike 36%"), "ART: smith shows both actual powers before locking")
	await _drop(main)
	Game.dev_mode = dev
