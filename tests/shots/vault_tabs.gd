extends "res://tests/capture_base.gd"
## 收藏、标签整理与分解均用隔离仓库中的实物，经游戏本身的面板提交。
func _snap(id: String) -> void:
	await _mouse_move(Vector2(1224,674))
	await _step(6)
	await _shot("215_"+id)

func _make_tab(bar: VaultBar, title: String, color_index: int) -> String:
	bar.start_edit(true)
	bar._input.text = title
	bar.choose_color(color_index)
	bar.save_edit()
	return bar.active

func _capture_vault_tabs() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	var old_dir := SaveDB.dir
	var old_slot := SaveDB.slot
	var name := Game.new_name
	SaveDB.dir = old_dir.path_join("vault_gallery")
	SaveDB.slot = "1"
	var file := SaveDB.dir.path_join(SharedChest.FILE)
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)
	Game.dev_mode = false
	Game.new_class = "warrioress"
	Game.new_name = "绯烬"
	I18n.set_locale("zh_CN")
	seed(215)
	var main := await _spawn(true)
	var g := _game(main)
	var p := g.player
	var inv := p.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	main.get_node("Battle").debug_draw = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 215
	for i in 3:
		for id: String in ["falcon_ring","knight_blade","swift_boots","iron_sword","training_sword","wolf_fang_dagger","bell_axe","copper_ring"]:
			inv.add_stack(GearDB.generate(ItemDB.item(id),rng))
	for id: String in ["iron_sword","training_sword","swift_boots","iron_sword"]:
		inv.add(ItemDB.item(id),8)
	inv.add(ItemDB.item("iron_scrap"),230684)
	inv.add(ItemDB.item("soul_essence"),1201)
	for i in [0,3,6,8,12,19,25]:
		inv.set_favorite(Inventory.Ref.bag("equipment",i),true)
	await _step(188)
	await _press("toggle_inventory")
	await _step(5)
	ui._select_tab(0)
	await _snap("inventory")
	await _mouse_move(ui._views[0].get_global_rect().get_center())
	await _step(13)
	await _shot("215_tooltip")
	ui._favorite.button_pressed = true
	ui._go_page(0)
	await _snap("locked")
	ui._valuable.button_pressed = true
	ui._go_page(0)
	await _snap("both")
	ui._open_panel(true)
	var box: ChestPanel = ui._chest
	var bar := box._bar
	await _snap("empty")
	var axe := _make_tab(bar,"战士备用",3)
	for i in 7:
		box.choose(0,0)
		box.transfer()
	var other := _make_tab(bar,"射手 · 追击",2)
	for i in 4:
		box.choose(0,0)
		box.transfer()
	_make_tab(bar,"待加工",0)
	for i in 3:
		box.choose(0,0)
		box.transfer()
	bar.start_edit(true)
	bar._input.text = "法师研究"
	bar._input.release_focus()
	bar.choose_color(4)
	await _snap("create")
	bar.save_edit()
	bar.select(axe)
	box.choose(1,0)
	await _snap("tab")
	bar.select(VaultTabs.ALL)
	box.choose(1,1)
	await _snap("storage")
	box._favorite.button_pressed = true
	box._changed("")
	await _snap("stored_locks")
	box._favorite.button_pressed = false
	box._changed("")
	bar.select(axe)
	bar.start_edit(false)
	bar._input.text = "重斧 · 破韧"
	bar._input.release_focus()
	bar.choose_color(5)
	bar._step(1)
	await _snap("edit")
	bar.save_edit()
	box.choose(1,2)
	box._choose_dest()
	await _snap("move")
	bar._destination(1)
	await _snap("moved")
	bar.select(other)
	bar.start_edit(false)
	bar._ask_delete()
	await _snap("delete")
	bar.save_edit()
	await _snap("unfiled")
	box.select_tab(2)
	box._search.text = "废铁"
	box._changed("")
	box.choose(0,0)
	box.transfer()
	box.choose(1,0)
	box._amount.text = "8000"
	box._validate("")
	box._choose_dest()
	await _snap("partial")
	bar._destination(1)
	box._search.clear()
	box.select_tab(0)
	I18n.set_locale("en")
	bar.select(axe)
	box.choose(1,0)
	await _snap("tab_en")
	box.close()
	I18n.set_locale("zh_CN")
	await _step(4)
	await _press("toggle_inventory")
	var town := g.place as PlaceMap
	var west := town.place_at(Vector2i(-1,0))
	town.jump_to(west.cell)
	await _step(3)
	p.global_position = _npc_of(west,"Blacksmith").global_position+Vector2(70,50)
	await _step(3)
	g.open_shop("forge")
	await _step(5)
	var shop := main.get_node("ShopUI") as ShopUI
	shop._select_tab(ShopUI.Tab.DISASSEMBLE)
	await _snap("smith")
	shop._batch_button.pressed.emit()
	var panel := shop._salvage_panel
	await _snap("batch")
	panel.toggle_rarity("rare")
	await _snap("protected")
	panel._query.text = "铁剑"
	await _step(3)
	panel.select_all()
	await _snap("search")
	panel._query.text = "疾行"
	await _snap("outside")
	panel._query.clear()
	await _step(3)
	panel.select_all()
	panel.page(1)
	await _snap("select")
	panel.apply()
	await _snap("review")
	I18n.set_locale("en")
	await _snap("review_en")
	I18n.set_locale("zh_CN")
	seed(215)
	panel.apply()
	await _snap("receipt")
	if panel._receipt.get("count",0) < 10 or bar.editing():
		push_error("Incomplete salvage or storage capture")
	await _drop(main)
	SaveDB.dir = old_dir
	SaveDB.slot = old_slot
	Game.new_name = name
	I18n.set_locale(lang)
	Game.new_class = job
	Game.dev_mode = dev
