extends "res://tests/capture_base.gd"

## 西巷与南街。普通模式、真实店员和鼠标。临时存档摆出高强化、磨损、词条和回购。
func _capture_counters() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var game := _game(main)
	var shop: ShopUI = main.get_node("ShopUI")
	var player := game.player
	var inv := player.inventory
	var town := game.place as PlaceMap
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	I18n.set_locale("zh_CN")
	player.set_base_class("warrioress")
	var away := Vector2(1200, 144)
	Input.warp_mouse(_to_window(away))
	await _step(12)
	var west := town.place_at(Vector2i(-1, 0))
	town.jump_to(west.cell)
	await _step(138)
	player.global_position = _npc_of(west, "Blacksmith").global_position + Vector2(174, 30)
	player.facing = -1
	await _step(8)
	await _open_shop_by_talk(main)
	await _mouse_move(away)
	await _step(6)
	await _shot("106_forge")
	player.level = 26
	inv.add_gold(12300)
	for id in ["ember_blade", "tempered_chain", "horizon_boots", "witch_pendant", "star_sapphire"]:
		_wear(player, id)
	var sword: ItemStack = inv.equipped.weapon
	sword.plus = 12
	sword.durability = 7
	inv.equipped.top.plus = 7
	inv.equipped.top.durability = 0
	inv.equipped.bottom.durability = 16
	inv.equipped.shoulder.plus = 4
	inv.equipped.shoulder.durability = 4
	inv.equipped.shoes.plus = 8
	inv.equipped.shoes.amplify = "str"
	inv.equipped.shoes.durability = 11
	inv.add(ItemDB.item("forge_ticket"), 2)
	inv.add(ItemDB.item("iron_scrap"), 40)
	inv.add(ItemDB.item("soul_essence"), 6)
	inv.add(ItemDB.item("element_shard"), 20)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8501
	var relic := ItemDB.item("moonlit_sabre")
	inv.add(relic)
	var blade := inv.stack_at(_ref_of(inv, relic.id))
	blade.affixes = GearDB.roll_affixes(relic, rng)
	blade.affixes[1]["locked"] = true
	inv.changed.emit()
	await _click_shop_tab(shop, ShopUI.Tab.ENHANCE)
	await _mouse_move(away)
	await _step(6)
	await _shot("106_work")
	var strike := shop.row(_shop_row_of(shop, "ember_blade")).get_global_rect().get_center()
	await _mouse_move(strike)
	await _step(6)
	await _shot("106_gain")
	await _mouse_click(strike)
	await _step(5)
	await _shot("106_guard")
	await _press("ui_cancel")
	await _mouse_click(shop.ticket_button().get_global_rect().get_center())
	await _step(5)
	await _mouse_click(shop.row(_shop_row_of(shop, "ember_blade")).get_global_rect().get_center())
	await _step(5)
	await _shot("106_risk")
	await _press("ui_cancel")
	await _click_shop_tab(shop, ShopUI.Tab.REPAIR)
	await _mouse_move(away)
	await _step(6)
	await _shot("106_repair")
	await _mouse_click(shop.repair_all_button().get_global_rect().get_center())
	await _mouse_move(away)
	await _step(5)
	await _shot("106_mended")
	await _click_shop_tab(shop, ShopUI.Tab.DISASSEMBLE)
	await _mouse_move(away)
	await _step(6)
	await _shot("106_salvage")
	await _mouse_click(shop.row(_shop_row_of(shop, "swift_boots")).get_global_rect().get_center())
	await _step(6)
	await _shot("106_parts")
	await _press("ui_cancel")
	await _click_shop_tab(shop, ShopUI.Tab.REROLL)
	await _mouse_click(shop.row(0).get_global_rect().get_center())
	await _mouse_move(away)
	await _step(6)
	await _shot("106_affix")
	I18n.set_locale("en")
	await _press("toggle_inventory")
	await _click_shop_tab(shop, ShopUI.Tab.ENHANCE)
	await _mouse_move(away)
	await _step(6)
	await _shot("106_en")
	await _press("toggle_inventory")
	await _press("ui_cancel")
	await _drop(main)

	main = await _spawn()
	game = _game(main)
	shop = main.get_node("ShopUI")
	player = game.player
	inv = player.inventory
	town = game.place as PlaceMap
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	I18n.set_locale("zh_CN")
	player.set_base_class("sorceress")
	var south := town.place_at(Vector2i(0, 1))
	town.jump_to(south.cell)
	await _step(142)
	player.global_position = _npc_of(south, "Merchant").global_position + Vector2(151, 38)
	player.facing = -1
	await _step(8)
	await _open_shop_by_talk(main)
	await _mouse_move(away)
	await _step(6)
	await _shot("106_store")
	await _mouse_move(shop.row(0).get_global_rect().get_center())
	await _step(6)
	await _shot("106_potion")
	var motion := InputEventMouseMotion.new()
	motion.position = _to_window(shop.row(0).get_global_rect().get_center())
	motion.global_position = motion.position
	motion.shift_pressed = true
	Input.parse_input_event(motion)
	await _step(5)
	await _shot("106_batch")
	await _mouse_move(away)
	await _click_shop_tab(shop, ShopUI.Tab.SELL)
	await _mouse_move(away)
	await _step(6)
	await _shot("106_sell")
	await _mouse_click(shop.row(_shop_row_of(shop, "iron_sword")).get_global_rect().get_center())
	await _step(4)
	await _click_shop_tab(shop, ShopUI.Tab.BUYBACK)
	await _mouse_move(shop.row(0).get_global_rect().get_center())
	await _step(6)
	await _shot("106_back")
	await _press("ui_cancel")
	var trail := WorldDB.dungeon("forest_trail")
	var trip := GameData.DungeonDef.new(trail.id, trail.display_name, trail.level, trail.room_count, trail.grid_size)
	var rest := GameData.SpawnDef.new()
	rest.id = "rest_stop"
	trip.events.append(rest)
	var layout := DungeonLayout.from_rooms([
		RoomDef.new(Vector2i.ZERO), RoomDef.new(Vector2i.UP, Vector2i(3, 2), RoomDef.Kind.BOSS, Vector2i.ZERO),
		RoomDef.new(Vector2i.RIGHT, Vector2i.ONE, RoomDef.Kind.EVENT)], Vector2i.ZERO, Vector2i.UP)
	var dungeon := await _enter_dungeon(main, trip, layout)
	dungeon.jump_to(Vector2i.RIGHT)
	await _step(170)
	player.global_position = dungeon.room.center + Vector2(196, 48)
	player.velocity = Vector2.ZERO
	player.facing = -1
	await _step(12)
	await _press("pick_up")
	await _mouse_move(away)
	await _step(8)
	await _shot("106_trip")
	await _drop(main)
	I18n.set_locale("en")
	Game.dev_mode = dev
