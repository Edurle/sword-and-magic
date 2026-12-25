extends "res://tests/capture_base.gd"

## 同一新角色从南街出发。旧版没有温室首访时，用相同房形对照原出怪表。
func _capture_chapter() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn(true)
	var game := _game(main)
	var p := game.player
	var log := p.quests
	var q: QuestUI = main.get_node("QuestUI")
	var hud: CanvasLayer = main.get_node("HUD")
	var now := hud.has_method("_sync_chapter")
	var map: WorldMapUI = main.get_node("WorldMapUI")
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	I18n.set_locale("zh_CN")
	p.set_base_class("warrioress")
	var away := Vector2(1202, 650)
	Input.warp_mouse(_to_window(away))
	var shot := func(key: String, delay := 8) -> void:
		await _mouse_move(away)
		await _step(delay)
		await _shot("109_" + key)
	var click := func(control: Control) -> void:
		await _mouse_click(control.get_global_rect().get_center())
		await _step(6)
	var visit := func(cell: Vector2i, label: String) -> void:
		var town := game.place as PlaceMap
		town.jump_to(cell)
		p.global_position = _npc_of(town.current, label).global_position + Vector2(150, 23)
		await _step(156)
		await _press("pick_up")
		await _step(6)
	var close := func() -> void:
		if q.talk_open():
			await _press("ui_cancel")
		await _step(6)
	var leave := func() -> void:
		await _press("back_to_town")
		await _settle(main)
	var boss := func(d: Dungeon, key: String) -> void:
		d.jump_to(d.layout.boss_cell)
		_pacify(main)
		_hold_still(main)
		p.global_position = d.room.center - Vector2(196, -24)
		p.facing = 1
		for i in d.room.monsters.size():
			var m := d.room.monsters[i]
			m.global_position = d.room.center + Vector2(108 + i * 200, 12 - i * 48)
			m.facing = -1
		d.focus_on(d.room.center)
		await shot.call(key, 158)
		seed(1717)
		_kill_all(main)
		await _step(5)
		game.run.cleared_at = game.run.started_at + 85 * Engine.physics_ticks_per_second
		(main.get_node("ClearUI") as ClearUI).show_results(game.run)
		await shot.call(key + "_result", 166)
		await leave.call()
	await shot.call("square", 162)
	await visit.call(Vector2i.DOWN, "Merchant")
	await shot.call("flower")
	await click.call(q.talk_action(0))
	await close.call()
	var layout: DungeonLayout
	if not now:
		layout = DungeonLayout.from_rooms([RoomDef.new(Vector2i(0, 1)), RoomDef.new(Vector2i(1, 1)), RoomDef.new(Vector2i(2, 1)), RoomDef.new(Vector2i(2, 0), Vector2i.ONE, RoomDef.Kind.ELITE), RoomDef.new(Vector2i(3, 0), Vector2i.ONE, RoomDef.Kind.EVENT), RoomDef.new(Vector2i(4, 0), DungeonLayout.BOSS_SIZE, RoomDef.Kind.BOSS, Vector2i.ZERO)], Vector2i(0, 1), Vector2i(4, 0))
		layout.rng_seed = 1717
	seed(1717)
	var trail := await _enter_dungeon(main, WorldDB.dungeon("forest_trail"), layout)
	await shot.call("booth", 155)
	for i in range(1, 5):
		trail.jump_to(trail.layout.cells[i])
		_pacify(main)
		_hold_still(main)
		p.global_position = trail.room.center - Vector2(270, -18)
		p.facing = 1
		for j in trail.room.monsters.size():
			var monster := trail.room.monsters[j]
			monster.global_position = trail.room.center + Vector2(24 + j * 170, 32 - j * 44)
			monster.facing = -1
		await shot.call(["", "nursery", "pump", "garden", "office"][i], 156)
		if i == 4:
			if now:
				var card: Control = hud.get("_chapter")
				await click.call(card.get("action"))
			await shot.call("ledger")
		else:
			seed(1717 + i)
			_kill_all(main)
			await _step(154)
			if i == 3:
				await shot.call("tag")
	if not now:
		log.note("kill:slime", 3, p)
	await boss.call(trail, "vine")
	await visit.call(Vector2i.DOWN, "Merchant")
	await click.call(q.talk_action(0))
	await shot.call("match", 26)
	await click.call(q.talk_action(0))
	await close.call()
	await visit.call(Vector2i.ZERO, "Guard")
	await shot.call("report")
	await click.call(q.talk_action(0))
	await shot.call("sawmill", 34)
	await click.call(q.talk_action(0))
	await close.call()
	game.open_quest_map("ruins_sweep")
	await shot.call("ruins", 160)
	map.close()
	seed(1761)
	var hive := await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _art_layout())
	await boss.call(hive, "blade")
	await visit.call(Vector2i.ZERO, "Guard")
	await click.call(q.talk_action(0))
	await shot.call("roll", 34)
	await click.call(q.talk_action(0))
	await close.call()
	game.open_quest_map("tower_pass")
	await shot.call("roots", 163)
	map.close()
	seed(1772)
	var roots := await _enter_dungeon(main, WorldDB.dungeon("root_labyrinth"), _art_layout())
	await boss.call(roots, "coil")
	await visit.call(Vector2i.UP, "Guard")
	await shot.call("girl")
	await click.call(q.talk_action(0))
	await close.call()
	await shot.call("home", 188)
	await _drop(main)
	Game.dev_mode = dev
