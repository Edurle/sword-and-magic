extends "res://tests/capture_base.gd"
## 隔离存档演示通关后补捡、同名装备鉴定与混合结算。
func _snap(id: String) -> void:
	await _mouse_move(Vector2(1224,674))
	await _step(6)
	await _shot("218_"+id)

func _capture_loot_panel() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	var old_dir := SaveDB.dir
	var old_slot := SaveDB.slot
	var name := Game.new_name
	SaveDB.dir = old_dir.path_join("loot_gallery")
	SaveDB.slot = "1"
	var file := SaveDB.dir.path_join(SharedChest.FILE)
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)
	Game.dev_mode = false
	Game.new_class = "warrioress"
	Game.new_name = "绯烬"
	I18n.set_locale("zh_CN")
	seed(218)
	var main := await _spawn()
	var g := _game(main)
	var p := g.player
	var inv := p.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	main.get_node("Battle").debug_draw = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 218
	var box := SharedChest.new()
	box.load_for(g)
	var tag := box.add_tab("武器备选",2)
	p.level = 30
	p.skills.ranks["moon_hook"] = 2
	inv.level = p.level
	var rule := GearSearch.blank()
	rule.name = "钩月回响"
	rule.skill = "moon_hook"
	rule.rank = 2
	rule.lines = [{"stat":"art_echo","min":35,"tier":0,"perfect":false}]
	p.loot_filter.replace_wishes([rule])
	inv.equipped["weapon"] = _sword(1,35)
	inv.changed.emit()
	await _step(161)
	g.enter_dungeon(WorldDB.dungeon("forest_trail"),_art_layout(),WorldDB.difficulty(0))
	await _settle(main)
	var d := g.place as Dungeon
	d.jump_to(d.layout.boss_cell)
	_pacify(main)
	_hold_still(main)
	p.global_position = d.room.center-Vector2(211,0)
	d.focus_on(d.room.center)
	await _step(142)
	var pick := _sword(2,45)
	var backup := _sword(1,40)
	var white := ItemStack.new(ItemDB.item("training_sword"))
	white.quality = 109
	white.sockets = ["","","","",""]
	var plain := ItemStack.new(ItemDB.item("training_sword"))
	var iron := ItemStack.new(ItemDB.item("iron_sword"))
	var epic := GearDB.generate(ItemDB.item("drop_art_blade"),rng)
	for item: ItemStack in [pick,backup,white,plain,iron,epic,GearDB.generate(ItemDB.item("falcon_ring"),rng),GearDB.generate(ItemDB.item("swift_boots"),rng)]:
		var source := GroundItem.place(d.room.world,d.room.arena,p.global_position,item,true)
		if not p._store_drop(source):
			push_error("Missing real pickup")
	g.run.started_at = Engine.get_physics_frames()-4380
	seed(218)
	_kill_all(main)
	await _step(170)
	var clear := main.get_node("ClearUI") as ClearUI
	await _snap("clear")
	ui.open_loot()
	await _snap("pending")
	ui.close_loot()
	clear._on_pick_all()
	await _step(15)
	await _snap("collected")
	ui.open_loot()
	var panel: LootPanel = ui._loot
	await _snap("highlights")
	panel.select_tab(2)
	await _snap("tracked")
	panel._inspect()
	await _snap("compare")
	ui._insight.select_tab(1)
	await _snap("skill")
	ui._insight.close()
	panel.select_tab(0)
	_select(panel,epic)
	await _snap("epic")
	_select(panel,white)
	await _snap("stock")
	_select(panel,pick)
	panel.choose("lock")
	await _snap("lock")
	panel.review()
	await _snap("review")
	panel.back()
	panel.choose("lock")
	panel._go_home()
	await _settle(main)
	await _step(130)
	if g.place is Dungeon or not panel.visible:
		push_error("Missing appraisal on return")
	await _snap("home")
	panel._shift_shelf(1)
	_select(panel,plain)
	panel.choose("salvage")
	_select(panel,iron)
	panel.choose("salvage")
	_select(panel,backup)
	panel.choose("store")
	_select(panel,pick)
	panel.choose("lock")
	await _snap("picks")
	panel.select_tab(3)
	await _snap("selected")
	I18n.set_locale("en")
	await _snap("selected_en")
	panel.review()
	await _snap("review_en")
	I18n.set_locale("zh_CN")
	await _snap("mixed")
	panel.submit(rng)
	if panel._receipt.get("salvaged") != 2:
		push_error("Missing mixed receipt")
	await _snap("receipt")
	panel.back()
	panel.select_tab(0)
	_select(panel,backup)
	await _snap("stored")
	_select(panel,plain)
	await _snap("salvaged")
	panel.close()
	await _press("toggle_inventory")
	await _step(4)
	ui._select_tab(0)
	await _snap("bag")
	ui.open_loot()
	panel.select_tab(1)
	await _snap("notable")
	panel.select_tab(3)
	await _snap("empty")
	panel.close()
	I18n.set_locale("en")
	await _snap("bag_en")
	await _drop(main)
	SaveDB.dir = old_dir
	SaveDB.slot = old_slot
	Game.new_name = name
	I18n.set_locale(lang)
	Game.new_class = job
	Game.dev_mode = dev

func _select(panel: LootPanel, piece: ItemStack) -> void:
	var list: Array = panel._lists[panel._tab]
	for i in list.size():
		if list[i].piece == piece:
			panel.select_row(i)
			return
	push_error("Missing original gear")

func _sword(rank: int, echo: int) -> ItemStack:
	var piece := ItemStack.new(ItemDB.item("knight_blade"))
	piece.affixes = [{"id":"art_edge","value":rank,"locked":false},{"id":"hawk_eye","value":3,"locked":false},{"id":"art_echo","value":echo,"locked":false}]
	return piece
