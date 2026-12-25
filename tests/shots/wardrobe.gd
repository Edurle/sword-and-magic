extends "res://tests/capture_base.gd"

## 普通模式在广场换装。只改拍摄专用的临时存档，复用正常的鼠标和面板入口。
func _capture_wardrobe() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var player := _game(main).player
	var items: CanvasLayer = main.get_node("ItemUI")
	var inv := player.inventory
	I18n.set_locale("zh_CN")
	player.set_base_class("warrioress")
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	var away := Vector2(170, 115)
	Input.warp_mouse(_to_window(away))
	await _step(166)
	await _press("toggle_inventory")
	await _step(6)
	await _shot("105_first")
	var gear := _ref_of(inv, "iron_sword")
	await _mouse_move(_slot_center(items, gear))
	await _step(6)
	await _shot("105_compare")
	await _mouse_click(_slot_center(items, gear), MOUSE_BUTTON_RIGHT)
	await _mouse_move(away)
	await _step(5)
	await _shot("105_worn")
	player.level = 26
	player.exp = 276
	for id in ["ember_blade", "star_sapphire", "windfire_earring", "witch_pendant", "tempered_chain", "grave_trousers", "relic_band", "stone_pauldron", "bone_belt", "horizon_boots", "scout_badge", "steel_bracer"]:
		_wear(player, id)
	inv.equip_from(_ref_of(inv, "novice_medal"))
	for id in ["moonlit_sabre", "scout_jacket", "witchking_staff", "soul_lantern", "raptor_pauldron", "flame_stone", "eternal_earring", "skybreaker", "ruby_ring"]:
		inv.add(ItemDB.item(id))
	for id in ["potion_hp_large", "potion_mp_small", "potion_mp_large", "potion_antidote", "tonic_strength", "book_rising", "amp_book", "potion_cure", "bag_ticket", "prism_immunity", "slime_jelly", "ogre_tusk", "iron_scrap", "element_shard", "soul_essence"]:
		inv.add(ItemDB.item(id), 3)
	var sabre := inv.stack_at(_ref_of(inv, "moonlit_sabre"))
	sabre.plus = 3
	inv.add_gold(54321)
	inv.changed.emit()
	await _step(12)
	await _shot("105_gear")
	await _mouse_move(_slot_center(items, _ref_of(inv, "moonlit_sabre")))
	await _step(6)
	await _shot("105_sabre")
	await _mouse_move(away)
	await _press("toggle_character")
	await _step(6)
	await _shot("105_both")
	await _press("toggle_inventory")
	await _step(5)
	await _shot("105_stats")
	await _press("toggle_character")
	player.set_base_class("sorceress")
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())
	await _mouse_move(away)
	await _step(6)
	await _shot("105_magic")
	player.set_base_class("steamwright")
	await _mouse_click(items._tab_buttons[2].get_global_rect().get_center())
	await _mouse_move(away)
	await _step(6)
	await _shot("105_parts")
	player.set_base_class("archer")
	I18n.set_locale("en")
	await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())
	await _mouse_move(away)
	await _press("toggle_character")
	await _step(7)
	await _shot("105_en")
	await _mouse_move(_slot_center(items, _ref_of(inv, "scout_jacket")))
	await _step(6)
	await _shot("105_set")
	await _drop(main)
	Game.dev_mode = dev
