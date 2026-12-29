extends "res://tests/capture_base.gd"
## 隔离存档演示跨容器检索、真实掉落路由、同名装备不同词条的提示。
func _snap(id: String) -> void:
	await _mouse_move(Vector2(1224,674))
	await _step(6)
	await _shot("217_"+id)

func _capture_gear_search() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	var old_dir := SaveDB.dir
	var old_slot := SaveDB.slot
	var name := Game.new_name
	SaveDB.dir = old_dir.path_join("wish_gallery")
	SaveDB.slot = "1"
	var file := SaveDB.dir.path_join(SharedChest.FILE)
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)
	Game.dev_mode = false
	Game.new_class = "warrioress"
	Game.new_name = "绯烬"
	I18n.set_locale("zh_CN")
	seed(217)
	var main := await _spawn()
	var g := _game(main)
	var p := g.player
	var inv := p.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	main.get_node("Battle").debug_draw = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 217
	var box := SharedChest.new()
	box.load_for(g)
	var tag := box.add_tab("武器备选",2)
	p.level = 30
	p.skills.ranks["moon_hook"] = 2
	inv.level = p.level
	for i in 3:
		var sword := _sword(2,35+5*i)
		sword.quality = 102+i*3
		if i == 0:
			inv.equipped["weapon"] = sword
		else:
			inv.add_stack(sword)
			if i == 1:
				var from := Inventory.Ref.bag("equipment",inv.bag.equipment.find(sword))
				if not box.move(true,from,sword,1,tag):
					push_error("Missing sample in storage")
	for i in 3:
		for id: String in ["falcon_ring","knight_blade","swift_boots","iron_sword","training_sword","wolf_fang_dagger","bell_axe","copper_ring"]:
			inv.add_stack(GearDB.generate(ItemDB.item(id),rng))
	inv.changed.emit()
	await _step(184)
	await _press("toggle_inventory")
	await _step(5)
	ui._select_tab(0)
	await _snap("inventory")
	ui._open_wishes()
	var panel: WishPanel = ui._wishes
	var form := panel._editor
	var results := panel._results
	await _snap("start")
	panel.example()
	await _snap("example")
	form.set_field("name","钩月回响")
	form.set_field("rank",2)
	form.set_field("stat","crit")
	form.set_field("min",2,0)
	form.set_field("stat","art_echo")
	form.set_field("min",35,1)
	panel.add_rule()
	form.set_field("name","五孔底材")
	form.set_field("holes",5)
	form.set_field("rarity","common")
	panel.add_rule()
	form.set_field("name","高品质武器")
	form.set_field("slot","weapon")
	form.set_field("quality",100)
	panel.toggle()
	panel.select_rule(0)
	await _snap("criteria")
	form.choose("stat")
	await _snap("stats")
	panel.cancel()
	form.choose("item")
	form._search.text = "骑士"
	form._search.text_changed.emit("骑士")
	form._search.release_focus()
	await _snap("item")
	panel.cancel()
	form.choose("skill")
	await _snap("skills")
	panel.cancel()
	form.choose("min",1)
	form._number.release_focus()
	await _snap("minimum")
	panel.cancel()
	panel.save_rules()
	await _snap("saved")
	panel.run_search()
	await _snap("owned")
	if results._report.get("owned",[]).size() != 3 or results._report.get("sources",[]).is_empty():
		push_error("Incomplete search fixture")
	else:
		results._activate(0)
		await _snap("compare")
		ui._insight.select_tab(1)
		await _snap("damage")
		ui._insight.close()
		results.select_tab(1)
		await _snap("sources")
		results._activate(0)
		await _snap("catalog")
		panel.cancel()
	panel.back()
	panel.select_rule(2)
	panel.run_search()
	await _snap("many")
	results.turn(1)
	await _snap("page")
	results.select_tab(1)
	await _snap("routes")
	panel.back()
	panel.select_rule(0)
	form.set_field("min",999,1)
	panel.run_search()
	results.select_tab(1)
	await _snap("impossible")
	panel.back()
	form.set_field("min",35,1)
	I18n.set_locale("en")
	await _snap("editor_en")
	panel.run_search()
	await _snap("owned_en")
	results.select_tab(1)
	await _snap("sources_en")
	var target := p.loot_filter.wishes().duplicate(true)
	await _drop(main)
	I18n.set_locale("zh_CN")
	Game.new_class = "warrioress"
	main = await _spawn()
	var garden := WorldDB.dungeon("forest_trail")
	var d := await _enter_dungeon(main,garden,FirstChapter.greenhouse(garden))
	_pacify(main)
	d.focus_on(d.room.center)
	main.get_node("HUD").hide_banner()
	main.get_node("Battle").debug_draw = false
	g = _game(main)
	p = g.player
	p.loot_filter.replace_wishes(target)
	var room := (g.place as Dungeon).room
	var center := room.center
	p.reset(center)
	var blank := ItemStack.new(ItemDB.item("training_sword"))
	blank.sockets = ["","","","",""]
	for i in 4:
		var gear: ItemStack = [_sword(2,40),_sword(1,42),blank,ItemStack.new(ItemDB.item("iron_sword"))][i]
		var offset: Vector2 = [Vector2(-285,-41),Vector2(140,-76),Vector2(331,51),Vector2(-133,88)][i]
		GroundItem.place(room.world,room.arena,center+offset,gear,true)
	await _step(147)
	var ground := 0
	for node in room.world.get_children():
		if node is GroundItem and node.dropped and not node.wish_name.is_empty():
			ground += 1
	if ground != 2:
		push_error("Expected two tracked drops: %d" % ground)
	await _snap("ground")
	p.loot_filter.apply_save({"hide":true,"rarities":[],"quality":0,"perfect":false,"special":false,"holes":0})
	await _snap("only")
	await _press("toggle_inventory")
	ui = main.get_node("ItemUI")
	await _step(5)
	ui._open_wishes()
	ui._wishes.run_search()
	await _snap("dungeon")
	await _drop(main)
	SaveDB.dir = old_dir
	SaveDB.slot = old_slot
	Game.new_name = name
	I18n.set_locale(lang)
	Game.new_class = job
	Game.dev_mode = dev

func _sword(rank: int, echo: int) -> ItemStack:
	var piece := ItemStack.new(ItemDB.item("knight_blade"))
	piece.affixes = [{"id":"art_edge","value":rank,"locked":false},{"id":"hawk_eye","value":3,"locked":false},{"id":"art_echo","value":echo,"locked":false}]
	return piece
