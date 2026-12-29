extends "res://tests/capture_base.gd"
## 两个职业实装预览，以及本地规则编辑、入库复核与收据。
func _snap(id: String) -> void:
	await _mouse_move(Vector2(1224,674))
	await _step(6)
	await _shot("216_"+id)

func _capture_gear_organizer() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	var old_dir := SaveDB.dir
	var old_slot := SaveDB.slot
	var name := Game.new_name
	SaveDB.dir = old_dir.path_join("sort_gallery")
	SaveDB.slot = "1"
	var file := SaveDB.dir.path_join(SharedChest.FILE)
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)
	Game.dev_mode = false
	Game.new_class = "warrioress"
	Game.new_name = "绯烬"
	I18n.set_locale("zh_CN")
	seed(216)
	var main := await _spawn()
	var g := _game(main)
	var p := g.player
	var inv := p.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	main.get_node("Battle").debug_draw = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 216
	var box := SharedChest.new()
	box.load_for(g)
	var blanks := box.add_tab("符文底材",1)
	var stash := box.add_tab("待鉴定",3)
	p.level = 30
	inv.level = 30
	for skill in SkillDB.skills():
		if skill.open_to(p.class_id) and skill.type == SkillDef.Type.ATTACK:
			p.skills.grant(skill.id)
	for key: String in ["trophy_forest_trail","launch_boots"]:
		var gear := ItemStack.new(ItemDB.item(key))
		inv.equipped[gear.def.slot] = gear
	for i in 3:
		for id: String in ["knight_blade","trophy_ashen_plain","training_sword","falcon_ring","iron_sword","fault_focus","swift_boots","wolf_fang_dagger","bell_axe","copper_ring"]:
			var piece := GearDB.generate(ItemDB.item(id),rng)
			if id == "training_sword" and i != 1:
				piece.sockets = ["","","","",""]
			if id == "knight_blade":
				piece.affixes = [{"id":"art_edge","value":1,"locked":false},{"id":"pact_slow","value":20,"locked":false}]
			if id == "falcon_ring":
				piece.favorite = true
			inv.add_stack(piece)
	inv.changed.emit()
	await _step(188)
	await _press("toggle_inventory")
	await _step(5)
	ui._select_tab(0)
	await _snap("inventory")
	var inspect: InsightPanel = ui._insight
	ui._open_insight(ui.slot_view(_ref_of(inv,"knight_blade")))
	await _snap("stats")
	inspect.select_tab(1)
	await _snap("skills")
	inspect.turn(1)
	await _snap("skills_next")
	inspect.select_tab(2)
	await _snap("pact")
	inspect.select_tab(0)
	inspect.choose(2)
	await _snap("alternate")
	inspect.close()
	ui._open_insight(ui.slot_view(_ref_of(inv,"trophy_ashen_plain")))
	inspect.select_tab(2)
	await _snap("links")
	inspect.close()
	ui._open_insight(ui.slot_view(_ref_of(inv,"fault_focus")))
	inspect.select_tab(2)
	await _snap("technique")
	inspect.close()
	ui._open_rules()
	var panel: OrganizePanel = ui._organize
	await _snap("welcome")
	panel._start(0)
	panel.set_field("name","我的收藏")
	panel.add_rule()
	panel.set_field("name","五孔底材")
	panel.set_field("rarity","common")
	panel.set_field("holes",5)
	panel.set_field("action","store")
	panel.set_field("target",blanks)
	panel.add_rule()
	panel.set_field("name","重点关注")
	panel.set_field("watched",true)
	panel.set_field("action","lock")
	panel.add_rule()
	panel.set_field("name","蓝装备用")
	panel.set_field("rarity","uncommon")
	panel.set_field("action","store")
	panel.set_field("target",stash)
	panel._switch("pickup")
	panel._switch("returning")
	panel.select_rule(1)
	await _snap("rules")
	panel.choose("holes")
	await _snap("holes")
	panel.cancel()
	panel.choose("target")
	await _snap("destinations")
	panel.cancel()
	panel.select_rule(2)
	panel.save_rules()
	await _snap("saved")
	panel.preview()
	await _snap("review")
	panel.page(1)
	await _snap("more")
	panel.page(-1)
	I18n.set_locale("en")
	panel.preview()
	await _snap("preview_en")
	I18n.set_locale("zh_CN")
	panel.preview()
	panel.execute()
	await _snap("receipt")
	if not panel._done or panel._plan.stored < 1 or panel._plan.locked < 1:
		push_error("Missing sorting receipt")
	panel.close()
	await _snap("sorted")
	await _drop(main)
	Game.new_class = "sorceress"
	Game.new_name = "星铃"
	seed(216)
	main = await _spawn()
	main.get_node("Battle").debug_draw = false
	p = _game(main).player
	p.level = 30
	p.inventory.level = 30
	p.skills.ranks["thunder_strike"] = 3
	p.skills.runes["thunder_strike"] = "haste"
	p.stars.loan = true
	p.stars.light("echo",p.level)
	p.stars.assign("echo","thunder_strike",p.class_id)
	var weapon := ItemStack.new(ItemDB.item("knight_blade"))
	weapon.affixes = [{"id":"art_edge","value":1,"locked":false},{"id":"pact_slow","value":20,"locked":false}]
	p.inventory.add_stack(weapon)
	p.inventory.add(ItemDB.item("fault_focus"),1)
	await _step(188)
	await _press("toggle_inventory")
	await _step(5)
	ui = main.get_node("ItemUI")
	ui._select_tab(0)
	inspect = ui._insight
	ui._open_insight(ui.slot_view(_ref_of(p.inventory,"knight_blade")))
	inspect.select_tab(1)
	await _snap("thunder")
	I18n.set_locale("en")
	await _snap("thunder_en")
	inspect.select_tab(0)
	await _snap("stats_en")
	I18n.set_locale("zh_CN")
	inspect.close()
	ui._open_insight(ui.slot_view(_ref_of(p.inventory,"fault_focus")))
	inspect.select_tab(2)
	await _snap("class_lock")
	inspect.close()
	ui._open_rules()
	I18n.set_locale("en")
	await _snap("empty_en")
	await _drop(main)
	SaveDB.dir = old_dir
	SaveDB.slot = old_slot
	Game.new_name = name
	I18n.set_locale(lang)
	Game.new_class = job
	Game.dev_mode = dev
