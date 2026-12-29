extends "res://tests/capture_base.gd"
## 固定序列寻找真实散件，在镶嵌工坊、装备栏、猎册、铁匠铺展示。
func _capture_gear_grades() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	Game.new_class = "warrioress"
	I18n.set_locale("zh_CN")
	seed(208)
	var main := await _spawn(true)
	var g := _game(main)
	var p := g.player
	var inv := p.inventory
	var items: CanvasLayer = main.get_node("ItemUI")
	main.get_node("Battle").debug_draw = false
	for achievement in AchievementDB.achievements():
		p.quests.achieved[achievement.id] = true
	p.level = 30
	inv.add_gold(6500)
	for id: String in ["element_shard", "ogre_tusk", "iron_scrap", "slime_jelly"]:
		inv.add(ItemDB.item(id), 24)
	var rng := RandomNumberGenerator.new()
	rng.seed = 208
	var white := _example("training_sword", 5, rng)
	var blue := _example("iron_sword", 5, rng)
	var purple := _example("knight_blade", 3, rng)
	var gold := _example("trophy_forest_trail", 2, rng)
	var first := _add(inv, white)
	var second := _add(inv, blue)
	var third := _add(inv, purple)
	var fourth := _add(inv, gold)
	var fifth := _add(inv, _example("trophy_forest_trail", 2, rng))
	var sixth := _add(inv, _example("ember_blade", 2, rng))
	await _step(190)
	await _inspect(items,first,"blank")
	await _press("toggle_inventory")
	await _step(6)
	await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())
	await _step(5)
	items._on_slot_clicked(items.slot_view(first), MOUSE_BUTTON_RIGHT, true)
	var panel: SocketPanel = items._socket_panel
	for id: String in ["ogre_tusk", "slime_jelly", "element_shard", "slime_jelly"]:
		panel.select_material(id)
		panel.apply_selection()
	panel.select_material("ogre_tusk")
	await _mouse_move(Vector2(1200,660))
	await _step(8)
	await _shot("208_socket")
	panel.apply_selection()
	await _step(6)
	await _shot("208_mirror")
	panel.close()
	await _press("toggle_inventory")
	await _step(6)
	await _inspect(items,first,"result")
	await _inspect(items,second,"blue")
	await _inspect(items,third,"purple")
	await _inspect(items,fourth,"mark")
	await _inspect(items,fifth,"second")
	await _inspect(items,sixth,"blade")
	for piece: ItemStack in [white,blue,purple,gold]:
		await _catalog(main,piece)
	await _smith(main,gold)
	await _drop(main)
	Game.dev_mode = dev
	Game.new_class = job
	I18n.set_locale(lang)

func _example(id: String, n: int, rng: RandomNumberGenerator) -> ItemStack:
	for i in 500:
		var piece := GearDB.generate(ItemDB.item(id), rng)
		if piece.affixes.size() + piece.sockets.size() == n:
			return piece
	push_error("Missing sample " + id)
	return null

func _add(inv: Inventory, piece: ItemStack) -> Inventory.Ref:
	inv.add_stack(piece)
	for k in inv.equipment_refs(true):
		if inv.stack_at(k) == piece:
			return k
	return null

func _inspect(items: CanvasLayer, ref: Inventory.Ref, key: String) -> void:
	await _press("toggle_inventory")
	await _step(6)
	await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())
	await _step(5)
	await _mouse_move(_slot_center(items,ref))
	await _step(6)
	await _shot("208_"+key)
	await _press("toggle_inventory")
	await _mouse_move(Vector2(1230,626))
	await _step(6)

func _catalog(main: Node2D, piece: ItemStack) -> void:
	var ui := main.get_node("WorldMapUI") as WorldMapUI
	_game(main).open_world_map()
	await _step(5)
	ui._open_catalog(piece.def.id)
	var c := ui._catalog
	if piece.epic_roll > 0:
		c._search.text = EpicMarks.title(piece.def)
	c._filter(piece.def)
	c._tab(1)
	await _step(7)
	await _shot("208_book_" + piece.def.rarity)
	ui.close()
	await _step(5)

func _smith(main: Node2D, piece: ItemStack) -> void:
	var shop := main.get_node("ShopUI") as ShopUI
	var g := _game(main)
	var town := g.place as PlaceMap
	var forge := town.place_at(Vector2i(-1,0))
	town.jump_to(forge.cell)
	await _step(132)
	g.player.global_position = _npc_of(forge,"Blacksmith").global_position + Vector2(60,45)
	g.player.facing = -1
	await _step(6)
	g.open_shop("forge")
	shop._select_tab(ShopUI.Tab.REROLL)
	for i in shop.row_count():
		if shop.row(i).stack == piece:
			shop._reroll_clicked(i)
			break
	shop._reroll_clicked(1)
	await _mouse_move(Vector2(1230,626))
	await _step(6)
	await _shot("208_lock")
	I18n.set_locale("en")
	await _step(6)
	await _shot("208_english")
	shop.close()
	I18n.set_locale("zh_CN")
