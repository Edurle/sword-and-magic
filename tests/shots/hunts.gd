extends "res://tests/capture_base.gd"
## 从世界地图追踪关卡，展示单件魔法石的充能条件、实战窗口和同屏战利品。
func _capture_hunts() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	seed(161)
	var main := await _spawn(true)
	var game := _game(main)
	var p := game.player
	var items: CanvasLayer = main.get_node("ItemUI")
	var bar: CanvasLayer = main.get_node("SkillUI")
	var map: WorldMapUI = main.get_node("WorldMapUI")
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	I18n.set_locale("zh_CN")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/builds/character_5.json"))
	p.apply_save(SaveDB.sanitize(raw).player)
	var bag := p.inventory
	p.skills.learn_free("bell_cleave", p.level)
	p.skills.set_slot(5, "bell_cleave")
	bag.unequip("support")
	bag.unequip("ring")
	bag.add(ItemDB.item(HuntDB.SEAL), 9)
	bag.add(ItemDB.item("war_echo"))
	bag.equip_from(_ref_of(bag, "war_echo"))
	bar._refresh()
	game.cleared["thunder_ruins"] = 3
	await _mouse_move(Vector2(1200, 125))
	await _step(165)
	game.open_world_map("sylvana")
	map._select_dungeon(WorldDB.dungeon("thunder_ruins"))
	await _step(12)
	await _shot("161_hunt")
	await _mouse_move(map._hunt_row.get_child(0).get_global_rect().get_center())
	await _step(6)
	await _shot("161_target")
	map.close()
	await _press("toggle_inventory")
	await _step(6)
	await _mouse_move(_slot_center(items, Inventory.Ref.equip("magic_stone")))
	await _step(6)
	await _shot("161_build")
	await _mouse_move(Vector2(1200, 125))
	await _press("toggle_inventory")
	var garden := WorldDB.dungeon("forest_trail")
	var d := await _enter_dungeon(main, garden, FirstChapter.greenhouse(garden))
	d.jump_to(Vector2i(1, 1))
	_pacify(main)
	_hold_still(main)
	d.focus_on(d.room.center)
	var origin := d.room.center + Vector2(-193, 42)
	p.global_position = origin
	p.facing = 1
	for i in d.room.monsters.size():
		var m := d.room.monsters[i]
		m.max_hp = 8000
		m.reset(origin + Vector2([148, 330, 512][i], [0, -44, 24][i]))
		m.facing = -1
	await _step(154)
	seed(1701)
	p.mp = float(p.max_mp)
	p.accuracy = 100
	p.crit_rate = -100
	for id: String in ["searing_ground","flame_slash","bell_cleave"]:
		if not p.try_cast(p.skills.slot_of(id)):
			push_error("Failed to cast " + id)
		await _step(70 if id != "bell_cleave" else 39)
		if id == "flame_slash":
			await _shot("161_ready")
	await _shot("161_third")
	await _step(152)
	for m in d.room.monsters:
		m.hide()
	p.global_position = origin
	var point := origin + Vector2(67, 15)
	var ids := ["war_echo", "dawn_boots", "grove_tea", "hunt_seal", "bell_axe", "iron_scrap"]
	for i in ids.size():
		var stack := ItemStack.new(ItemDB.item(ids[i]), [1, 1, 1, 3, 1, 8][i])
		GroundItem.place(d.room.world, d.room.arena, point + [Vector2.ZERO, Vector2(70, 31), Vector2(89, -41), Vector2(44, -21), Vector2(165, 2), Vector2(280, 61)][i], stack, true)
	GroundGold.place(d.room.world, d.room.arena, point + Vector2(319, -32), 327)
	await _step(90)
	await _shot("161_drops")
	# 此张不摆放任何物品。真实首领死亡、清场、抛物与落地均走战斗结算。
	d.jump_to(d.layout.boss_cell)
	_pacify(main)
	var center := d.room.center
	p.global_position = center + Vector2(-212, 35)
	d.focus_on(center)
	var boss := d.room.monsters[0]
	boss.reset(center + Vector2(92, 32))
	await _step(75)
	seed(617)
	boss.take_hit(p, Hitbox.new(p, AttackDef.make({"damage": 99999, "stun": 0.0, "knockback": 0.0})))
	boss.die()
	await _step(96)
	if d.room.ground_items().is_empty():
		push_error("Missing actual boss loot")
	await _shot("161_boss")
	var results: ClearUI = main.get_node("ClearUI")
	await _mouse_click(results._pick_all.get_global_rect().get_center())
	await _mouse_away()
	await _step(8)
	if p.inventory.count_of(HuntDB.SEAL) != 10 or not game.boss_spoils().is_empty():
		push_error("Pending loot was not claimed")
	await _shot("161_claim")
	await _drop(main)
	# 单独开一个空档，现有槽位不受影响。展示实际从关卡池中生成的单件物品和词条。
	Game.new_class = "warrioress"
	main = await _spawn(true)
	game = _game(main)
	p = game.player
	p.level = 6
	bag = p.inventory
	items = main.get_node("ItemUI")
	map = main.get_node("WorldMapUI")
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 163
	for room in WorldDB.area("sylvana").dungeons:
		var piece := HuntDB.single(room.id, p.class_id)
		if piece.is_empty():
			push_error("No single in " + room.id)
			return
		bag.add_stack(HuntDB.gear(piece, rng, 2))
	await _mouse_away()
	await _step(165)
	game.open_world_map("sylvana")
	map._select_dungeon(WorldDB.dungeon("forest_trail"))
	await _step(9)
	await _mouse_move(map._loot_row.get_child(-1).get_global_rect().get_center())
	await _step(6)
	await _shot("163_source")
	map.close()
	await _press("toggle_inventory")
	await _step(6)
	await _mouse_move(_slot_center(items, _ref_of(bag, "gatebreaker")))
	await _step(6)
	await _shot("163_coat")
	await _mouse_move(_slot_center(items, _ref_of(bag, "sky_chime")))
	await _step(6)
	await _shot("163_chime")
	await _drop(main)
	Game.dev_mode = dev
