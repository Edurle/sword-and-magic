extends "res://tests/capture_base.gd"
## 从真实散件池取出两种相配的前后缀，分别拍未学习、学满、穿脱、锁定以及职业检索。
func _capture_art_affixes() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	I18n.set_locale("zh_CN")
	for role: String in ["sorceress","archer","steamwright","warrioress"]:
		Game.new_class = role
		seed(205)
		var main := await _spawn(true)
		var g := _game(main)
		var p := g.player
		var inv := p.inventory
		var items: CanvasLayer = main.get_node("ItemUI")
		var ui: CanvasLayer = main.get_node("SkillUI")
		main.get_node("Battle").debug_draw = false
		for achievement in AchievementDB.achievements():
			p.quests.achieved[achievement.id] = true
		p.level = 30
		p.skills.add_sp(600)
		inv.add_gold(4000)
		inv.add(ItemDB.item("element_shard"),32)
		await _step(190)
		var echo := role in ["sorceress","archer"]
		var rng := RandomNumberGenerator.new()
		rng.seed = 29344 if echo else 40019
		var piece := GearDB.generate(ItemDB.item("iron_sword" if echo else "training_sword"),rng)
		var key := "art_edge" if echo else "art_point"
		var id := ArtAffixes.target(key,role)
		if piece.affix_stats().get(key) != 2 or not piece.affix_stats().has("art_echo" if echo else "art_crit"):
			push_error("Expected a pair of compatible techniques")
			return
		inv.add_stack(piece)
		var ref: Inventory.Ref
		for k in inv.equipment_refs(true):
			if inv.stack_at(k) == piece:
				ref = k
		if role == "sorceress":
			await _inspect(items,ref,"unlearned")
		for i in SkillDB.skill(id).max_rank:
			p.skills.learn(id,p.level)
		p.skills.set_slot(0,id)
		await _inspect(items,ref,role)
		inv.equip_from(ref)
		await _step(6)
		await _press("toggle_skills")
		await _step(6)
		await _mouse_move(ui.bar_slot(0).get_global_rect().get_center())
		await _step(5)
		await _shot("205_"+role+"_skill")
		await _press("toggle_skills")
		await _step(6)
		if role == "sorceress":
			await _catalog(main,piece)
		if role == "steamwright":
			await _smith(main,piece)
		await _drop(main)
	Game.dev_mode = dev
	Game.new_class = job
	I18n.set_locale(lang)

func _inspect(items: CanvasLayer, ref: Inventory.Ref, key: String) -> void:
	await _press("toggle_inventory")
	await _step(6)
	await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())
	await _step(5)
	await _mouse_move(_slot_center(items,ref))
	await _step(6)
	await _shot("205_"+key)
	await _press("toggle_inventory")
	await _mouse_move(Vector2(1230,626))
	await _step(6)

func _catalog(main: Node2D, piece: ItemStack) -> void:
	var ui := main.get_node("WorldMapUI") as WorldMapUI
	_game(main).open_world_map()
	await _step(5)
	ui._open_catalog(piece.def.id)
	var c := ui._catalog
	c._search.text = I18n.t(SkillDB.skill("thunder_strike").display_name)
	c._filter(piece.def)
	c._tab(1)
	await _step(6)
	await _shot("205_search")
	c._notes.scroll_to_line(4)
	await _step(6)
	await _shot("205_ranges")
	ui.close()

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
	await _shot("205_lock")
	I18n.set_locale("en")
	await _step(6)
	await _shot("205_english")
	shop.close()
	I18n.set_locale("zh_CN")
