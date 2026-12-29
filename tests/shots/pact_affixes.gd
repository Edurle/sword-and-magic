extends "res://tests/capture_base.gd"
## 真实掷点。四个职业各试穿一件，再查看技能、锻造和图鉴；定心由项链触发跨部位冲突。
func _capture_pact_affixes() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	I18n.set_locale("zh_CN")
	for role: String in ["sorceress","archer","steamwright","warrioress"]:
		Game.new_class = role
		seed(206)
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
		var spec: Array = {
			"sorceress":["knight_blade",1579,"thunder_strike","pact_life"],
			"archer":["knight_blade",2857,"pin_feather","pact_split"],
			"steamwright":["constellation_chain",678,"steam_bolt","pact_steady"],
			"warrioress":["wolf_fang_dagger",853,"moon_hook","pact_slow"]
		}[role]
		var id: String = spec[2]
		if role == "steamwright":
			var other := _add(inv,_roll("wolf_fang_dagger",111802))
			inv.equip_from(other)
			id = ArtAffixes.target("art_crit",role)
		var piece := _roll(spec[0],spec[1])
		if not piece.affix_stats().has(spec[3]):
			push_error("Missing pact")
			return
		var ref := _add(inv,piece)
		p.skills.grant(id)
		p.skills.set_slot(0,id)
		await _inspect(items,ref,role)
		inv.equip_from(ref)
		await _step(6)
		await _press("toggle_skills")
		await _step(6)
		await _mouse_move(ui.bar_slot(0).get_global_rect().get_center())
		await _step(5)
		await _shot("206_"+role+"_skill")
		await _press("toggle_skills")
		await _step(6)
		if role == "sorceress":
			await _catalog(main,piece)
			await _smith(main,piece)
		if role == "steamwright":
			await _press("toggle_character")
			await _step(6)
			await _shot("206_steady")
			await _press("toggle_character")
		await _drop(main)
	Game.dev_mode = dev
	Game.new_class = job
	I18n.set_locale(lang)

func _roll(id: String, number: int) -> ItemStack:
	var rng := RandomNumberGenerator.new()
	rng.seed = number
	return GearDB.generate(ItemDB.item(id),rng)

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
	await _shot("206_"+key)
	await _press("toggle_inventory")
	await _mouse_move(Vector2(1230,626))
	await _step(6)

func _catalog(main: Node2D, piece: ItemStack) -> void:
	var ui := main.get_node("WorldMapUI") as WorldMapUI
	_game(main).open_world_map()
	await _step(5)
	ui._open_catalog(piece.def.id)
	var c := ui._catalog
	c._search.text = I18n.t("Pact")
	c._filter(piece.def)
	c._tab(1)
	await _step(6)
	await _shot("206_search")
	c._notes.scroll_to_line(8)
	await _step(6)
	await _shot("206_ranges")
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
	await _shot("206_lock")
	I18n.set_locale("en")
	await _step(6)
	await _shot("206_english")
	shop.close()
	I18n.set_locale("zh_CN")
