extends "res://tests/harness.gd"
## 铁匠铺刻印。以背包实物为准，覆盖收录、同部位配对、角色隔离、战斗与存档。

const BRIAR := "trophy_forest_trail"
const FEATHER := "trophy_ashen_plain"
const CUFF := "trophy_quicksand_ruins"
const RING := "trophy_abandoned_outpost"
const TWIN := "trophy_chainway"

func _record_piece(inv: Inventory, id: String) -> bool:
	var piece := ItemStack.new(ItemDB.item(id))
	inv.add_stack(piece)
	return inv.extract_imprint(_ref_of(inv, id), piece)

func _test_imprint_config() -> void:
	_check(ImprintDB.enabled() and ImprintDB.errors.is_empty() and ImprintDB.seals() == 2 and ImprintDB.penalty() == 2, "IMPRINT: costs load from the real file")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ImprintDB.PATH))
	var invalid := true
	for key in raw:
		for value in [0, -1, 0.5, true, null, 1000001]:
			var probe := raw.duplicate()
			probe[key] = value
			ImprintDB._parse(probe)
			invalid = invalid and not ImprintDB.enabled() and not ImprintDB.errors.is_empty()
	var inv := Inventory.new()
	var piece := ItemStack.new(ItemDB.item(CUFF))
	inv.add_stack(piece)
	_check(invalid and not inv.extract_imprint(_ref_of(inv, CUFF), piece), "IMPRINT: invalid costs cannot produce free transactions")
	raw.extra = 2
	ImprintDB._parse(raw)
	_check(not ImprintDB.enabled(), "IMPRINT: unknown settings disable service")
	raw.erase("extra")
	ImprintDB._parse(raw)
	_check(ImprintDB.enabled() and ImprintDB.price(piece, BRIAR, CUFF) == 120 and ImprintDB.price(piece, CUFF, CUFF) == 0, "IMPRINT: only original combination is free")
	_check(ShopDB.shop("forge").offers("imprint") and not ShopDB.shop("general_store").offers("imprint"), "IMPRINT: service limited by shop configuration")

func _test_imprint_pairs() -> void:
	var inv := Inventory.new()
	var ids := PackedStringArray()
	for area in WorldDB.areas():
		for dungeon in area.dungeons:
			var id := BossTrophyDB.item_for(dungeon.id)
			inv.imprints[id] = true
			ids.append(id)
	var total := 0
	var bad := []
	var lang := I18n.current()
	for locale in ["zh_CN", "en"]:
		I18n.set_locale(locale)
		for id in ids:
			if ImprintDB.effect_text(id).is_empty() or ImprintDB.trigger_text(id).is_empty() or ImprintDB.describe(id, id).is_empty():
				bad.append(id)
	I18n.set_locale(lang)
	_check(bad.is_empty() and ids.size() == 56, "IMPRINT: all powers and conditions have text in both languages")
	for host in ids:
		var stack := ItemStack.new(ItemDB.item(host))
		var choices := ImprintDB.choices(inv, stack)
		if choices.size() != 7 or choices[0] != host:
			bad.append(host)
		for effect in choices:
			var base := BossTrophyDB.rule_for(effect)
			for trigger in choices:
				stack.imprint_effect = effect
				stack.imprint_trigger = trigger
				var rule := ImprintDB.resolve(inv, stack)
				var source := BossTrophyDB.rule_for(trigger)
				var cd: float = base.cooldown + (0 if base.trigger == source.trigger else 2)
				if rule.item != host or rule.trigger != source.trigger or rule.cooldown != cd or rule.fx != base.fx or rule.effect != base.effect or rule.power != base.power or ItemDB.item(trigger).slot != stack.def.slot or ItemDB.item(effect).slot != stack.def.slot:
					bad.append([host, effect, trigger])
				total += 1
	_check(total == 2744 and bad.is_empty(), "IMPRINT: all 56 x 7 x 7 sources use the host slot and actual donor values")
	_check(BossTrophyDB.rule_for(BRIAR).trigger == "hit" and BossTrophyDB.rule_for(BRIAR).cooldown == 4 and BossTrophyDB.rule_for(BRIAR).item == BRIAR, "IMPRINT: resolution leaves shared definitions alone")

func _test_imprint_extract() -> void:
	var inv := Inventory.new()
	var seal := ItemDB.item(HuntDB.SEAL)
	inv.add(ItemDB.item(BRIAR), 2)
	var ref := _ref_of(inv, BRIAR)
	var piece := inv.stack_at(ref)
	var twin := Inventory.Ref.bag(ref.tab, ref.index + 1)
	inv.transfer(ref, twin)
	_check(not inv.extract_imprint(ref, piece) and inv.imprints.is_empty(), "EXTRACT: same id in a stale slot cannot stand in")
	piece.affixes.append({"id":"vigor", "value":1, "locked":true})
	_check(not inv.extract_imprint(twin, piece) and inv.stack_at(twin) == piece, "EXTRACT: protect locked affixes")
	piece.affixes.clear()
	inv.equip_from(twin)
	_check(not inv.extract_imprint(Inventory.Ref.equip("bracelet"), piece) and inv.equipped.get("bracelet") == piece, "EXTRACT: never consume equipped gear")
	inv.unequip("bracelet")
	inv.add(seal, 1000000)
	var before := inv.to_save()
	_check(inv.extract_problem(twin,piece).is_empty() and inv.to_save() == before and inv.stack_at(twin) == piece, "EXTRACT: a million seals still leave room for more and the quote changes nothing")
	inv.take_items(HuntDB.SEAL, inv.count_of(HuntDB.SEAL))
	var events := [0]
	inv.changed.connect(func() -> void: events[0] += 1)
	_check(inv.extract_imprint(twin, piece) and events[0] == 1 and inv.stack_at(twin) == null and inv.count_of(HuntDB.SEAL) == 2 and inv.imprints.has(BRIAR), "EXTRACT: first copy records its id and pays two seals in one change")
	_check(not inv.extract_imprint(twin, piece) and events[0] == 1, "EXTRACT: replay cannot grant seals")
	_check(inv.extract_imprint(ref, inv.stack_at(ref)) and inv.count_of(HuntDB.SEAL) == 4 and inv.imprints.size() == 1, "EXTRACT: repeats grant seals without duplicate unlocks")
	_check(not _record_piece(inv, "iron_sword") and not inv.imprints.has("iron_sword"), "EXTRACT: no ordinary gear")

func _test_imprint_apply() -> void:
	var inv := Inventory.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 179
	var cuff := HuntDB.gear(CUFF, rng, 3)
	inv.add_stack(cuff)
	var ref := _ref_of(inv, CUFF)
	inv.add_gold(119)
	_record_piece(inv, BRIAR)
	_record_piece(inv, FEATHER)
	_record_piece(inv, RING)
	_check(not inv.apply_imprint(ref, cuff, BRIAR, FEATHER) and inv.gold == 119 and not cuff.is_imprinted(), "ENGRAVE: require the full amount")
	inv.add_gold(1)
	_check(not inv.apply_imprint(ref, cuff, RING, CUFF) and not inv.apply_imprint(ref, cuff, CUFF, RING), "ENGRAVE: reject wrong slot on either side")
	_check(not inv.apply_imprint(ref, cuff, TWIN, CUFF) and not inv.apply_imprint(ref, cuff, BRIAR, TWIN), "ENGRAVE: require both unlocks")
	_check(not inv.apply_imprint(ref, cuff.split(1), BRIAR, CUFF) and inv.gold == 120, "ENGRAVE: require the actual selected item")
	var original := cuff.to_save()
	_check(inv.apply_imprint(ref, cuff, BRIAR, FEATHER) and inv.gold == 0 and cuff.imprint_effect == BRIAR and cuff.imprint_trigger == FEATHER, "ENGRAVE: independently choose a low-level power and a different trigger")
	var rule := ImprintDB.resolve(inv, cuff)
	_check(rule.trigger == "air" and rule.effect == "burst" and rule.power == 18 and rule.beats == 2 and rule.cooldown == 6 and rule.pull == 960, "ENGRAVE: cross-trigger costs two seconds but retains full effect")
	_check(cuff.split(1).to_save() == cuff.to_save() and not cuff.affixes.is_empty(), "ENGRAVE: copies retain imprints and random rolls")
	_check(inv.apply_imprint(ref, cuff, CUFF, CUFF) and inv.gold == 0 and cuff.to_save() == original, "ENGRAVE: free restore keeps the exact original rolls")
	inv.add_gold(240)
	_record_piece(inv, TWIN)
	_check(inv.apply_imprint(ref, cuff, BRIAR, TWIN) and ImprintDB.resolve(inv, cuff).cooldown == 4, "ENGRAVE: equivalent trigger incurs no cooldown penalty")
	_check(not inv.apply_imprint(ref, cuff, BRIAR, BRIAR) and inv.gold == 120, "ENGRAVE: equivalent result cannot be billed twice")
	_check(inv.extract_imprint(ref, cuff) and inv.imprints.has(CUFF), "ENGRAVE: dismantling a modified item records the base item")

func _test_imprint_save() -> void:
	var raw := _sample_save()
	raw.version = 6
	var old := _clean_save(raw)
	_check(old.version == SaveDB.VERSION and not old.player.inventory.has("imprints") and SaveDB.errors.is_empty(), "IMPRINT SAVE: v6 keeps its gear, no automatic unlocks")
	var inv := Inventory.new()
	inv.add_gold(800)
	_record_piece(inv, BRIAR)
	_record_piece(inv, FEATHER)
	inv.add_stack(GearDB.sample(ItemDB.item(CUFF)))
	var ref := _ref_of(inv, CUFF)
	var stack := inv.stack_at(ref)
	inv.apply_imprint(ref, stack, BRIAR, FEATHER)
	var saved := stack.to_save()
	raw.version = SaveDB.VERSION
	raw.player.inventory = inv.to_save()
	var copy := Inventory.new()
	copy.apply_save(_clean_save(raw).player.inventory)
	_check(SaveDB.errors.is_empty() and copy.stack_at(ref).to_save() == saved and copy.imprints == inv.imprints, "IMPRINT SAVE: bag and collected sources round trip")
	inv.sell("forge", ref)
	raw.player.inventory = inv.to_save()
	copy.apply_save(_clean_save(raw).player.inventory)
	_check(SaveDB.errors.is_empty() and copy.buy_back("forge", 0) == Inventory.Trade.OK and copy.stack_at(ref).to_save() == saved, "IMPRINT SAVE: buyback survives reload")
	copy.level = CharacterDB.max_level()
	if not copy.equip_from(ref):
		_check(false, "IMPRINT SAVE: wearable after buyback")
		return
	raw.player.inventory = copy.to_save()
	inv.apply_save(_clean_save(raw).player.inventory)
	_check(SaveDB.errors.is_empty() and inv.equipped.has("bracelet") and inv.equipped.bracelet.to_save() == saved, "IMPRINT SAVE: worn item retains both sources")
	raw.player.inventory.imprints = [BRIAR, BRIAR, RING, 13, "missing"]
	raw.player.inventory.equipped.bracelet.imprint_trigger = RING
	var fixed := _clean_save(raw)
	_check(SaveDB.errors.size() == 4 and fixed.player.inventory.imprints == [BRIAR, RING] and not fixed.player.inventory.equipped.bracelet.has("imprint_trigger") and fixed.player.inventory.equipped.bracelet.imprint_effect == BRIAR, "IMPRINT SAVE: remove invalid and duplicate ids and cross-slot condition only")
	raw.player.inventory.imprints = []
	raw.player.inventory.equipped.bracelet.imprint_trigger = []
	fixed = _clean_save(raw)
	_check(SaveDB.errors.size() == 2 and ItemStack.from_save(fixed.player.inventory.equipped.bracelet).to_save() == GearDB.sample(ItemDB.item(CUFF)).to_save(), "IMPRINT SAVE: edited saves cannot use uncollected powers")
	inv.apply_save(old.player.inventory)
	_check(inv.imprints.is_empty() and not inv.equipped.has("bracelet"), "IMPRINT SAVE: changing characters clears unlocks")
	SaveDB.errors.clear()

func _test_imprint_combat() -> void:
	var main := await _spawn_main()
	await _clear_field(main)
	var p := _player(main)
	p.reset(_at(main, Vector2(336,461)))
	p.level = CharacterDB.max_level()
	p.accuracy = 100
	p.crit_rate = -100
	var foe := _spawn_monster(main, "slime", Vector2(474,461))
	foe.arena = p.arena
	foe.max_hp = 100000
	foe.hp = foe.max_hp
	var inv := p.inventory
	inv.add_gold(400)
	_record_piece(inv, BRIAR)
	_record_piece(inv, FEATHER)
	inv.add(ItemDB.item(CUFF))
	inv.equip_from(_ref_of(inv, CUFF))
	var ref := Inventory.Ref.equip("bracelet")
	var cuff := inv.stack_at(ref)
	var stats := inv.stat_totals()
	var attack := func(air: bool) -> void:
		var move := SkillDB.attack(SkillDB.skill("rising_slash"), 1)
		p.arts.prepare(move, p)
		p.arts.contact(p, move, foe, air)
	var nodes := func() -> Array:
		return p.battle.hazards.filter(func(h: Hazard) -> bool: return h is TrophyPulse and not h.is_queued_for_deletion())
	_check(inv.apply_imprint(ref, cuff, BRIAR, FEATHER) and inv.stat_totals() == stats and p.arts.trophies.equipped[CUFF].trigger == "air", "IMPRINT HIT: refresh worn power without touching stats")
	attack.call(false)
	_check(nodes.call().is_empty(), "IMPRINT HIT: donor trigger filters grounded contacts")
	attack.call(true)
	_check(nodes.call().size() == 1 and nodes.call()[0]._beats == 2 and nodes.call()[0]._fx == "briar", "IMPRINT HIT: original multi-hit on a different trigger")
	var initial := foe.hp
	await _step(40)
	_check(foe.hp < initial and nodes.call().is_empty(), "IMPRINT HIT: pulses deal real damage and expire")
	inv.add(ItemDB.item(BRIAR))
	inv.equip_from(_ref_of(inv, BRIAR))
	attack.call(false)
	_check(nodes.call().is_empty(), "IMPRINT HIT: swapping in the donor cannot reset cooldown")
	inv.equip_from(_ref_of(inv, CUFF))
	inv.apply_imprint(ref, cuff, CUFF, BRIAR)
	attack.call(false)
	_check(nodes.call().is_empty(), "IMPRINT HIT: the host cannot bypass cooldown by changing power")
	await _step(330)
	attack.call(false)
	_check(nodes.call().size() == 1 and nodes.call()[0]._beats == 1 and nodes.call()[0]._fx == "rage_fault", "IMPRINT HIT: host effect on a borrowed condition after cooldown")
	await _drop(main)

func _imprint_click(button: Button) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(5)

func _test_imprint_counter() -> void:
	var dev := Game.dev_mode
	var language := I18n.current()
	Game.dev_mode = false
	I18n.set_locale("zh_CN")
	var main := await _spawn()
	var game := _game(main)
	var shop: ShopUI = main.get_node("ShopUI")
	var pane := shop._imprint
	var inv := game.player.inventory
	var town := game.place as PlaceMap
	town.jump_to(Vector2i.LEFT)
	game.player.global_position = _npc_of(town.current, "Blacksmith").global_position + Vector2(140, 20)
	game.player.level = CharacterDB.max_level()
	await _step(5)
	game.open_shop("forge")
	await _step(5)
	await _imprint_click(shop.tab_button(ShopUI.Tab.IMPRINT))
	_check(shop.tab() == ShopUI.Tab.IMPRINT and pane.is_visible_in_tree() and pane.pieces.is_empty() and not shop._scroll.visible, "IMPRINT UI: blacksmith empty state replaces stock")
	inv.add_gold(1200)
	inv.add(ItemDB.item(BRIAR))
	inv.add(ItemDB.item(CUFF))
	_record_piece(inv, FEATHER)
	_record_piece(inv, TWIN)
	await _step(8)
	var hud: CanvasLayer = main.get_node("HUD")
	hud.show_banner("ACHIEVEMENT", Color.WHITE, 1.0)
	var initial := inv.to_save()
	await _imprint_click(pane.extract_button)
	_check(shop.confirm_open() and shop.confirm_name_text().contains(I18n.t(ItemDB.item(BRIAR).display_name)) and initial == inv.to_save(), "IMPRINT UI: destructive action names the selected copy")
	_check(not hud._banner.visible and not hud._banner_tween.is_running(), "IMPRINT UI: pause overlapping banners during confirmation")
	await _imprint_click(shop.confirm_cancel())
	_check(not shop.confirm_open() and inv.to_save() == initial, "IMPRINT UI: cancel costs nothing")
	await _imprint_click(pane.extract_button)
	var stack := pane.selected
	stack.plus = 2
	await _imprint_click(shop.confirm_yes())
	_check(not inv.imprints.has(BRIAR) and inv.stack_at(_ref_of(inv, BRIAR)) == stack, "IMPRINT UI: updated item invalidates confirmation")
	inv.changed.emit()
	await _step(4)
	await _imprint_click(pane.extract_button)
	await _imprint_click(shop.confirm_yes())
	_check(inv.imprints.has(BRIAR) and pane.pieces.size() == 1 and pane.selected.def.id == CUFF and pane.effects.size() == 4 and pane.triggers.size() == 3, "IMPRINT UI: refresh choices and deduplicate conditions after extraction")
	if pane.effects.has(BRIAR):
		var cash := inv.gold
		await _imprint_click(pane.effects[BRIAR])
		await _imprint_click(pane.native_button)
		_check(ImprintDB.same_trigger(BRIAR, pane.trigger) and pane.preview.text == ImprintDB.describe(BRIAR, BRIAR), "IMPRINT UI: pick matching native condition in one click")
		await _imprint_click(pane.triggers[FEATHER])
		_check(not pane.apply_button.disabled and inv.gold == cash and pane.preview.text == ImprintDB.describe(BRIAR, FEATHER), "IMPRINT UI: quote before payment")
		await _imprint_click(pane.apply_button)
		await _imprint_click(shop.confirm_yes())
		_check(pane.selected.imprint_effect == BRIAR and pane.selected.imprint_trigger == FEATHER and inv.gold == cash - 120 and pane.apply_button.disabled, "IMPRINT UI: pay once after confirmation")
		var items: CanvasLayer = main.get_node("ItemUI")
		await _mouse_move(pane.pieces[0].get_global_rect().get_center())
		await _step(6)
		_check(items._tooltip.visible and items._tt_desc.text.contains(ImprintDB.describe(BRIAR, FEATHER)), "IMPRINT UI: tooltip reflects the live item")
		I18n.set_locale("en")
		await _step(10)
		_check(pane.current.text == ImprintDB.describe(BRIAR, FEATHER) and Rect2(0,0,1280,720).encloses(shop.window().get_global_rect()), "IMPRINT UI: translated text fits English window")
		await _imprint_click(pane.restore_button)
		await _imprint_click(shop.confirm_yes())
		_check(not pane.selected.is_imprinted() and inv.gold == cash - 120, "IMPRINT UI: free restore")
		await _imprint_click(pane.extract_button)
		game.close_shop()
		await _step(2)
		_check(hud._banner.visible and hud._banner_tween.is_running(), "IMPRINT UI: banner resumes after trade")
		_check(not shop.confirm_open() and not inv.imprints.has(CUFF) and inv.count_of(CUFF) == 1, "IMPRINT UI: closing cannot commit a pending extraction")
	await _drop(main)
	I18n.set_locale(language)
	Game.dev_mode = dev
