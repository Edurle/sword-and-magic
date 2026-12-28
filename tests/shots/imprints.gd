extends "res://tests/capture_base.gd"
## 铁匠铺刻印。实物由正式掉落器生成，实收纹章，改刻、复原和预览都用鼠标。
func _capture_imprints() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var lang := I18n.current()
	Game.dev_mode = false
	seed(179)
	var main := await _spawn(true)
	var game := _game(main)
	var shop: ShopUI = main.get_node("ShopUI")
	var inv := game.player.inventory
	var town := game.place as PlaceMap
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	I18n.set_locale("zh_CN")
	var away := Vector2(1190,138)
	await _mouse_move(away)
	await _step(15)
	town.jump_to(Vector2i.LEFT)
	await _step(126)
	game.player.global_position = _npc_of(town.current, "Blacksmith").global_position + Vector2(174,30)
	game.player.facing = -1
	game.player.level = CharacterDB.max_level()
	inv.add_gold(14320)
	await _step(8)
	await _open_shop_by_talk(main)
	var click := func(control: Control) -> void:
		await _mouse_click(control.get_global_rect().get_center())
		await _mouse_move(away)
		await _step(9)
	await click.call(shop.tab_button(ShopUI.Tab.IMPRINT))
	await _shot("179_empty")
	var rng := RandomNumberGenerator.new()
	rng.seed = 179
	var add := func(room: String) -> ItemStack:
		var gear := HuntDB.gear(BossTrophyDB.item_for(room), rng, 3)
		inv.add_stack(gear)
		return gear
	var donor: ItemStack = add.call("forest_trail")
	for room in ["quicksand_ruins", "abandoned_outpost", "eclipse_altar", "spacetime_rift", "poison_marsh"]:
		add.call(room)
	for room in ["ashen_plain","tower_base","frostwhisper_wood","chainway","sunken_crypt"]:
		var gear: ItemStack = add.call(room)
		if not inv.extract_imprint(_ref_of(inv, gear.def.id), gear):
			push_error("Could not extract " + room)
	await _step(8)
	var panel := shop._imprint
	await click.call(panel.extract_button)
	await _shot("179_extract")
	await click.call(shop.confirm_yes())
	if not inv.imprints.has(donor.def.id):
		push_error("Did not record selected trophy")
		return
	await click.call(panel.effects[donor.def.id])
	await click.call(panel.triggers[BossTrophyDB.item_for("ashen_plain")])
	await _shot("179_mix")
	I18n.set_locale("en")
	await _step(10)
	await _shot("179_english")
	I18n.set_locale("zh_CN")
	await _step(10)
	await click.call(panel.apply_button)
	await _shot("179_quote")
	await click.call(shop.confirm_yes())
	if not panel.selected.is_imprinted():
		push_error("Imprint missing after payment")
	await _mouse_move(panel.pieces[0].get_global_rect().get_center())
	await _step(8)
	await _shot("179_result")
	await click.call(panel.restore_button)
	await _shot("179_restore")
	await click.call(shop.confirm_yes())
	game.close_shop()
	await _drop(main)
	I18n.set_locale(lang)
	Game.dev_mode = dev
