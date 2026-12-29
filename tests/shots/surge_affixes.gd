extends "res://tests/capture_base.gd"
## 榆渡城检查真实掷点、付费前后的纵深预览、锁定与检索。训练场让攻击通过正式无盾命中判定。
func _capture_surge_affixes() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	I18n.set_locale("zh_CN")
	for role: String in ["sorceress","archer","steamwright","warrioress"]:
		Game.new_class = role
		seed(207)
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
			"archer":["knight_blade",2168,"surge_chain"],
			"warrioress":["bell_axe",241,"surge_area"],
			"steamwright":["knight_blade",158,"surge_area"],
			"sorceress":["knight_blade",213,"surge_area"]
		}[role]
		var piece := _roll(spec[0],spec[1])
		if not piece.affix_stats().has(spec[2]):
			push_error("Missing trigger")
			return
		var ref := _add(inv,piece)
		await _inspect(items,ref,role)
		inv.equip_from(ref)
		await _step(6)
		if role == "warrioress":
			p.skills.grant("moon_hook")
			p.skills.set_slot(0,"moon_hook")
			p.hp_regen = 0
			for low: bool in [false,true]:
				if low:
					p.hp = floori(p.max_hp*0.38)
				await _press("toggle_skills")
				await _step(6)
				await _mouse_move(ui.bar_slot(0).get_global_rect().get_center())
				await _step(5)
				await _shot("207_paid" if low else "207_healthy")
				await _press("toggle_skills")
				await _mouse_move(Vector2(1230,626))
				await _step(6)
		if role == "archer":
			await _catalog(main,piece)
			await _smith(main,piece)
		await _drop(main)
	Game.new_class = "archer"
	seed(213)
	await _training()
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
	await _shot("207_"+key)
	await _press("toggle_inventory")
	await _mouse_move(Vector2(1230,626))
	await _step(6)

func _catalog(main: Node2D, piece: ItemStack) -> void:
	var ui := main.get_node("WorldMapUI") as WorldMapUI
	_game(main).open_world_map()
	await _step(5)
	ui._open_catalog(piece.def.id)
	var c := ui._catalog
	c._search.text = I18n.t("Triggered")
	c._filter(piece.def)
	c._tab(1)
	await _step(6)
	await _shot("207_search")
	c._notes.scroll_to_line(12)
	await _step(6)
	await _shot("207_ranges")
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
	await _shot("207_lock")
	I18n.set_locale("en")
	await _step(6)
	await _shot("207_english")
	shop.close()
	I18n.set_locale("zh_CN")


func _training() -> void:
	var slot := 7
	var main := await _spawn(true)
	var game := _game(main)
	var p := game.player
	var ui := main.get_node("TrainingUI") as TrainingUI
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	I18n.set_locale("zh_CN")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/builds/character_%d.json" % slot))
	p.apply_save(SaveDB.sanitize(raw).player)
	_unlock_all(main)
	for achievement in AchievementDB.achievements():
		p.quests.achieved[achievement.id] = true
	await _mouse_move(Vector2(1152, 521))
	await _step(219)
	if not game.enter_training():
		push_error("Training entry failed")
		await _drop(main)
		return
	while game.transitioning:
		await _step(1)
	await _step(4)
	var hall := game.place as TrainingGround
	hall.lend_skills()
	# 三件紫色散件分别触发掠影、连锋和背水。
	var inv := p.inventory
	inv.equipped.weapon = _roll("wolf_fang_dagger",18)
	inv.equipped.necklace = _roll("constellation_chain",879)
	inv.equipped.top = _roll("hunter_vest",8)
	var stats := inv.stat_totals()
	if stats.get("surge_dodge") != 56 or stats.get("surge_chain") != 87 or stats.get("surge_area") != 34:
		push_error("Missing one of the three training triggers")
		return
	inv.changed.emit()
	p.hp_regen = 0
	p.hp = floori(p.max_hp*0.31)
	p.skills.set_slot(0,"pin_feather")
	p.crit_rate = -200
	p.attack_speed = 1
	p.cast_speed = 1
	p.accuracy = 100
	p.facing = 1
	p.skills.reset_cooldowns()
	p.mp = p.max_mp
	var m := hall.room.monsters[0]
	m.global_position = p.global_position + Vector2(188,0)
	m.facing = -1
	m.accuracy = 100
	await _step(15)
	# 三次独立的出手，假人受击时保持站位。以真实闪避获得掠影，职业反击打出第四段。
	for i in 3:
		var box := Hitbox.new(p,AttackDef.make({"box":Rect2(0,0,340,315),"damage":36,"knockback":0,"stun":0,"hitstop":0}))
		p.battle._resolve([box],p.arena,false)
		await _step(7)
	Input.action_press("move_left")
	await _press("defend")
	Input.action_release("move_left")
	_attack(hall)
	await _step(2)
	if p.surge_dodge.left <= 0 or p.surge_chain.count != 3 or p.stat_bonuses.get("surge_area",0) == 0:
		push_error("Missing training conditions")
	await _shot("207_dodge")
	m.global_position.x = p.global_position.x + 484
	await _press("attack")
	await _until(func() -> bool: return p.surge_chain.count == 4, 54)
	await _step(3)
	await _shot("207_reply")
	await _step(27)
	p.facing = 1
	m.global_position = p.global_position + Vector2(420,0)
	if not p.try_cast(0):
		push_error("Expected a cast")
	await _until(func() -> bool: return p.surge_chain.count == 0, 58)
	await _step(6)
	await _shot("207_burst")
	await _step(25)
	ui.open(4)
	ui._set_log(1,false)
	await _step(6)
	await _shot("207_journal")
	ui.close()
	await _drop(main)

func _attack(hall: TrainingGround, knockdown := false) -> void:
	var move := AttackDef.make({"box":Rect2(-20,0,361,304),"stun":0.36,"damage":60,"knockback":200,
		"down":0.7 if knockdown else 0.0,"elements":[AttackDef.Element.ICE]})
	var m := hall.room.monsters[0]
	hall.p.battle._resolve([Hitbox.new(m,move)],hall.p.arena,false)
