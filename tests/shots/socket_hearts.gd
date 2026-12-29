extends "res://tests/capture_base.gd"
## 真实首领掉落预览、进阶手册解谜、追踪缺料和回旋技能实战。
func _capture_socket_hearts() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	Game.new_class = "warrioress"
	I18n.set_locale("zh_CN")
	seed(210)
	var main := await _spawn(true)
	var g := _game(main)
	var p := g.player
	var inv := p.inventory
	var items: CanvasLayer = main.get_node("ItemUI")
	main.get_node("Battle").debug_draw = false
	for achievement in AchievementDB.achievements():
		p.quests.achieved[achievement.id] = true
	p.level = 30
	var rng := RandomNumberGenerator.new()
	rng.seed = 210
	var large := _add(inv,_example("leather_coat",5,rng))
	await _step(190)
	_unlock_all(main)
	g.cleared["forest_trail"] = 3
	g.open_world_map("sylvana")
	var map := main.get_node("WorldMapUI") as WorldMapUI
	map._select_dungeon(WorldDB.dungeon("forest_trail"))
	map._on_chip_clicked(map.chip(1))
	await _snap("map")
	await _mouse_move(map._loot_row.get_child(-2).get_global_rect().get_center())
	await _step(7)
	await _shot("210_hover")
	await _mouse_move(Vector2(1222,100))
	map._select_dungeon(WorldDB.dungeon("poison_marsh"))
	map._on_chip_clicked(map.chip(3))
	await _snap("finale")
	I18n.set_locale("en")
	map._select_dungeon(WorldDB.dungeon("forest_trail"))
	await _snap("map_en")
	map.close()
	I18n.set_locale("zh_CN")
	await _step(6)
	await _press("toggle_inventory")
	await _step(6)
	await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())
	await _step(4)
	var weapon := Inventory.Ref.equip("weapon")
	items._on_slot_clicked(items.slot_view(weapon),MOUSE_BUTTON_RIGHT,true)
	var panel: SocketPanel = items._socket_panel
	panel.show_rare()
	panel.select_material("heart_briar")
	await _snap("source")
	panel.open_book("briar")
	await _snap("mystery")
	panel._book._all.pressed.emit()
	await _snap("book")
	panel._book._action.pressed.emit()
	inv.add(ItemDB.item("heart_briar"))
	for id in RuneWords.order("briar"):
		panel.select_material(id)
		if id == "heart_briar":
			await _snap("clue")
		panel.apply_selection()
	await _snap("found")
	panel.open_book("briar")
	await _snap("briar")
	panel.close()
	inv.words.append("ballista")
	items._on_slot_clicked(items.slot_view(large),MOUSE_BUTTON_RIGHT,true)
	panel.open_book("ballista")
	await _snap("missing")
	I18n.set_locale("en")
	panel.sync()
	await _snap("missing_en")
	I18n.set_locale("zh_CN")
	panel.sync()
	panel._book._sources[1].pressed.emit()
	await _snap("wind")
	panel.open_book()
	for id: String in WhiteSockets.materials():
		inv.add(ItemDB.item(id),4)
	await _snap("ready")
	panel.recreate()
	if RuneWords.on_piece(inv.stack_at(large)) != "ballista":
		push_error("Missing cross-region recipe")
	panel.show_rare()
	panel.select_material("heart_dust")
	await _snap("replace")
	panel.close()
	await _press("toggle_inventory")
	await _step(6)
	await _inspect(items,large,"item")
	await _drop(main)
	await _archer()
	I18n.set_locale(lang)
	Game.new_class = job
	Game.dev_mode = dev

func _snap(key: String) -> void:
	await _mouse_move(Vector2(1230,642))
	await _step(6)
	await _shot("210_"+key)

func _skill(main: Node2D, key: String) -> void:
	var ui: CanvasLayer = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(6)
	await _mouse_move(ui.bar_slot(0).get_global_rect().get_center())
	await _step(6)
	await _shot("210_"+key)
	await _press("toggle_skills")
	await _mouse_move(Vector2(1230,626))
	await _step(6)

func _archer() -> void:
	Game.new_class = "archer"
	seed(2102)
	var main := await _spawn(true)
	var g := _game(main)
	var p := g.player
	var inv := p.inventory
	main.get_node("Battle").debug_draw = false
	p.level = 30
	p.skills.grant("whistling_arrow")
	p.skills.set_slot(0,"whistling_arrow")
	var rng := RandomNumberGenerator.new()
	rng.seed = 2104
	var piece := _example("leather_coat",4,rng)
	var ref := _add(inv,piece)
	for id: String in WhiteSockets.materials():
		inv.add(ItemDB.item(id),4)
	for i in 4:
		if not WhiteSockets.change(inv,ref,piece,i,RuneWords.order("raptor")[i]):
			push_error("Missing material")
	inv.equip_from(ref)
	await _step(192)
	await _skill(main,"ranged")
	g.enter_training()
	await _settle(main)
	var hall := g.place as TrainingGround
	hall.room.monsters[0].global_position = p.global_position + Vector2(580,0)
	p.facing = 1
	await _step(6)
	seed(2105)
	if not p.try_cast(0) or RuneWords.power(p.stat_bonuses,"raptor") == 0:
		push_error("Missing return")
	await _step(22)
	await _shot("210_shot")
	await _step(42)
	var ui := main.get_node("TrainingUI") as TrainingUI
	ui.open(4)
	ui._set_log(1,false)
	await _snap("journal")
	ui.close()
	await _drop(main)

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
	await _shot("210_"+key)
	await _press("toggle_inventory")
	await _mouse_move(Vector2(1230,626))
	await _step(6)
