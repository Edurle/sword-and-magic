extends "res://tests/capture_base.gd"
## 固定装备和材料，报价、确认与结果一律走工坊。以同一把白装演示所有加工操作。
func _snap(key: String) -> void:
	await _mouse_move(Vector2(1220,641))
	await _step(6)
	await _shot("212_"+key)

func _capture_base_forge() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	Game.new_class = "warrioress"
	I18n.set_locale("zh_CN")
	seed(212)
	var main := await _spawn(true)
	var g := _game(main)
	var p := g.player
	var inv := p.inventory
	var items: CanvasLayer = main.get_node("ItemUI")
	main.get_node("Battle").debug_draw = false
	for achievement in AchievementDB.achievements():
		p.quests.achieved[achievement.id] = true
	p.level = 30
	var piece := ItemStack.new(ItemDB.item("summit_blade"))
	piece.quality = 105
	piece.plus = 4
	piece.sockets = ["ogre_tusk","ogre_tusk","iron_scrap"]
	inv.equipped.weapon = piece
	inv.changed.emit()
	await _step(191)
	await _press("toggle_inventory")
	await _step(5)
	await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())
	await _step(4)
	var weapon := Inventory.Ref.equip("weapon")
	items._on_slot_clicked(items.slot_view(weapon),MOUSE_BUTTON_RIGHT,true)
	var panel: SocketPanel = items._socket_panel
	await _snap("entry")
	panel.open_forge()
	var forge := panel._forge
	forge.select("reorder")
	forge.swap(1)
	await _snap("swap")
	forge.swap(2)
	await _snap("mystery")
	forge.apply()
	forge.apply()
	if "cleave" not in inv.words:
		push_error("Reorder did not discover the word")
	await _snap("found")
	var coat := ItemStack.new(ItemDB.item("leather_coat"))
	coat.sockets = RuneWords.order("cleave")
	coat.quality = 108
	inv.equipped.top = coat
	inv.changed.emit()
	forge.select("polish")
	forge.adjust(5)
	await _snap("short")
	inv.add_gold(8500)
	inv.add(ItemDB.item("iron_scrap"),80)
	inv.add(ItemDB.item("element_shard"),40)
	inv.add(ItemDB.item("soul_essence"),3)
	await _snap("polish")
	forge.apply()
	await _snap("confirm")
	forge.apply()
	await _snap("max")
	if piece.quality != 110:
		push_error("Missing quality")
	forge.select("expand")
	await _snap("extend")
	forge.apply()
	forge.apply()
	forge.select("expand")
	await _snap("fifth")
	forge.apply()
	forge.apply()
	forge.select("reorder")
	forge.swap(2)
	forge.swap(4)
	forge.apply()
	forge.apply()
	forge.select("seal")
	await _snap("blocked")
	forge.select("reorder")
	forge.swap(4)
	forge.swap(2)
	forge.apply()
	forge.apply()
	forge.select("seal")
	forge.apply()
	forge.apply()
	forge.select("seal")
	await _snap("seal")
	forge.apply()
	forge.apply()
	if piece.max_sockets() != 5 or RuneWords.on_piece(piece) != "cleave":
		push_error("Missing saved capacity")
	forge.select("expand")
	await _snap("resume")
	I18n.set_locale("en")
	panel.sync()
	await _snap("english")
	I18n.set_locale("zh_CN")
	forge.cancel()
	await _snap("sealed")
	panel.close()
	await _mouse_move(_slot_center(items,weapon))
	await _step(8)
	await _shot("212_tooltip")
	await _press("toggle_inventory")
	await _mouse_move(Vector2(1220,641))
	var town := g.place as PlaceMap
	var west := town.place_at(Vector2i(-1,0))
	town.jump_to(west.cell)
	await _step(3)
	p.global_position = _npc_of(west,"Blacksmith").global_position + Vector2(70,50)
	await _step(3)
	g.open_shop("forge")
	await _step(4)
	var shop := main.get_node("ShopUI") as ShopUI
	shop._select_tab(ShopUI.Tab.ENHANCE)
	await _step(6)
	await _mouse_move(shop.row(0).get_global_rect().get_center())
	await _step(7)
	await _shot("212_smith")
	shop._on_row_clicked(shop.row(0),true)
	await _snap("counter")
	await _drop(main)
	I18n.set_locale(lang)
	Game.new_class = job
	Game.dev_mode = dev
