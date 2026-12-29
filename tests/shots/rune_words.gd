extends "res://tests/capture_base.gd"
## 真实镶嵌、揭晓、退还与复刻流程。每个角色按实际孔序生成战斗效果。
func _capture_rune_words() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	Game.new_class = "warrioress"
	I18n.set_locale("zh_CN")
	seed(209)
	var main := await _spawn(true)
	var g := _game(main)
	var p := g.player
	var inv := p.inventory
	var items: CanvasLayer = main.get_node("ItemUI")
	main.get_node("Battle").debug_draw = false
	for achievement in AchievementDB.achievements():
		p.quests.achieved[achievement.id] = true
	p.level = 30
	for id: String in WhiteSockets.materials():
		inv.add(ItemDB.item(id),12)
	var rng := RandomNumberGenerator.new()
	rng.seed = 209
	var small := _add(inv, _example("training_sword",3,rng))
	var large := _add(inv, _example("leather_coat",5,rng))
	await _step(190)
	await _press("toggle_inventory")
	await _step(6)
	await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())
	await _step(6)
	items._on_slot_clicked(items.slot_view(small), MOUSE_BUTTON_RIGHT, true)
	var panel: SocketPanel = items._socket_panel
	await _snap("workshop")
	panel.open_book("cleave")
	await _snap("clue")
	panel._book._all.pressed.emit()
	await _snap("all")
	panel._book._action.pressed.emit()
	var row := RuneWords.order("cleave")
	for i in 2:
		panel.select_material(row[i])
		panel.apply_selection()
	await _snap("pinned")
	panel.select_material(row[2])
	await _snap("unknown")
	panel.apply_selection()
	await _snap("discovery")
	panel.open_book("cleave")
	await _snap("known")
	panel.back_to_workshop()
	panel.select_hole(1)
	panel.select_material("slime_jelly")
	await _snap("remove")
	panel.apply_selection()
	panel.open_book("cleave")
	await _snap("restore")
	panel.recreate()
	if RuneWords.on_piece(inv.stack_at(small)) != "cleave":
		push_error("Recreate failed")
	panel.close()
	items._on_slot_clicked(items.slot_view(large),MOUSE_BUTTON_RIGHT,true)
	for id in RuneWords.order("comet"):
		panel.select_material(id)
		panel.apply_selection()
	await _snap("comet")
	panel.open_book("comet")
	panel._book._all.pressed.emit()
	await _snap("page")
	I18n.set_locale("en")
	panel.sync()
	await _snap("english")
	I18n.set_locale("zh_CN")
	panel.close()
	await _press("toggle_inventory")
	await _step(6)
	await _inspect(items,large,"item")
	inv.equip_from(small)
	p.skills.grant("moon_hook")
	p.skills.set_slot(0,"moon_hook")
	await _skill(main,"melee")
	var ui := main.get_node("WorldMapUI") as WorldMapUI
	g.open_world_map()
	await _step(6)
	ui._open_catalog("training_sword")
	var c := ui._catalog
	c._search.text = RuneWords.title("comet")
	c._filter(ItemDB.item("training_sword"))
	c._tab(1)
	await _snap("catalog")
	ui.close()
	await _drop(main)
	await _archer()
	Game.dev_mode = dev
	Game.new_class = job
	I18n.set_locale(lang)

func _snap(key: String) -> void:
	await _mouse_move(Vector2(1230,642))
	await _step(6)
	await _shot("209_"+key)

func _skill(main: Node2D, key: String) -> void:
	var ui: CanvasLayer = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(6)
	await _mouse_move(ui.bar_slot(0).get_global_rect().get_center())
	await _step(6)
	await _shot("209_"+key)
	await _press("toggle_skills")
	await _mouse_move(Vector2(1230,626))
	await _step(6)

func _archer() -> void:
	Game.new_class = "archer"
	seed(2092)
	var main := await _spawn(true)
	var g := _game(main)
	var p := g.player
	var inv := p.inventory
	main.get_node("Battle").debug_draw = false
	p.level = 30
	p.skills.grant("whistling_arrow")
	p.skills.set_slot(0,"whistling_arrow")
	var rng := RandomNumberGenerator.new()
	rng.seed = 2094
	var piece := _example("leather_coat",4,rng)
	var ref := _add(inv,piece)
	for id: String in WhiteSockets.materials():
		inv.add(ItemDB.item(id),4)
	for i in 4:
		if not WhiteSockets.change(inv,ref,piece,i,RuneWords.order("fork")[i]):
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
	seed(2095)
	if not p.try_cast(0) or RuneWords.power(p.stat_bonuses,"fork") == 0:
		push_error("Missing fan")
	await _step(22)
	await _shot("209_fan")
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
	await _shot("209_"+key)
	await _press("toggle_inventory")
	await _mouse_move(Vector2(1230,626))
	await _step(6)
