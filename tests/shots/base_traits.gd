extends "res://tests/capture_base.gd"
## 同一条符文之语在武器、防具和首饰上的实际差异。由工坊完成最后一孔，实际技能打入训练记录。
func _piece(id: String, grade: int, holes: Array[String]) -> ItemStack:
	var piece := ItemStack.new(ItemDB.item(id))
	piece.quality = grade
	piece.sockets = holes
	return piece

func _snap(key: String) -> void:
	await _mouse_move(Vector2(1226,645))
	await _step(6)
	await _shot("211_"+key)

func _capture_base_traits() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	Game.new_class = "warrioress"
	I18n.set_locale("zh_CN")
	seed(211)
	var main := await _spawn(true)
	var g := _game(main)
	var p := g.player
	var inv := p.inventory
	main.get_node("Battle").debug_draw = false
	for achievement in AchievementDB.achievements():
		p.quests.achieved[achievement.id] = true
	p.level = 30
	p.skills.grant("sundering_dusk")
	p.skills.set_slot(0,"sundering_dusk")
	inv.equipped.weapon = _piece("summit_blade",108,["ogre_tusk","iron_scrap",""])
	inv.equipped.top = _piece("leather_coat",93,["","",""])
	inv.equipped.ring = _piece("plain_ring",110,["","",""])
	for id: String in WhiteSockets.materials():
		inv.add(ItemDB.item(id),5)
	inv.changed.emit()
	await _step(192)
	await _press("toggle_inventory")
	await _step(6)
	var items: CanvasLayer = main.get_node("ItemUI")
	await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())
	await _step(4)
	var weapon := Inventory.Ref.equip("weapon")
	items._on_slot_clicked(items.slot_view(weapon),MOUSE_BUTTON_RIGHT,true)
	var panel: SocketPanel = items._socket_panel
	panel.select_material("ogre_tusk")
	await _snap("preview")
	panel.apply_selection()
	await _snap("weapon")
	panel.select_hole(1)
	panel.select_material("slime_jelly")
	await _snap("remove")
	panel.open_book("cleave")
	await _snap("blade_book")
	panel.close()
	await _mouse_move(_slot_center(items,weapon))
	await _step(8)
	await _shot("211_tooltip")
	await _mouse_move(Vector2(1226,645))
	panel.open(inv,Inventory.Ref.equip("top"))
	panel.open_book("cleave")
	await _snap("armor_book")
	panel.recreate()
	await _snap("armor")
	panel.close()
	panel.open(inv,Inventory.Ref.equip("ring"))
	panel.open_book("cleave")
	await _snap("ring_book")
	I18n.set_locale("en")
	panel.sync()
	await _snap("book_en")
	I18n.set_locale("zh_CN")
	panel.sync()
	panel.recreate()
	await _snap("ring")
	I18n.set_locale("en")
	panel.sync()
	await _snap("ring_en")
	I18n.set_locale("zh_CN")
	panel.close()
	await _press("toggle_inventory")
	await _step(6)
	_unlock_all(main)
	g.open_world_map()
	var ui := main.get_node("WorldMapUI") as WorldMapUI
	await _step(5)
	await _mouse_click(ui._catalog_button.get_global_rect().get_center())
	await _step(5)
	var c := ui._catalog
	for id: String in ["plain_chain","plain_earring","hunting_sword"]:
		c._reset(id)
		c._tab(1)
		await _snap(id)
	ui.close()
	await _step(6)
	g.enter_training()
	await _settle(main)
	var hall := g.place as TrainingGround
	hall.room.monsters[0].global_position = p.global_position + Vector2(146,0)
	p.facing = 1
	await _step(6)
	seed(2111)
	if not p.try_cast(0) or not p.base_proc.active.has("plain_ring"):
		push_error("Missing active trait")
	await _step(66)
	var training := main.get_node("TrainingUI") as TrainingUI
	training.open(4)
	training._set_log(1,false)
	await _snap("journal")
	training.close()
	await _drop(main)
	I18n.set_locale(lang)
	Game.new_class = job
	Game.dev_mode = dev
