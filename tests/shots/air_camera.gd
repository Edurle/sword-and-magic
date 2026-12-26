extends "res://tests/capture_base.gd"

## 同一间房、同一倍率，前中后三排原地跳。最后一次在木料后跳过冲锋，观察角色头顶和地面预警。
func _capture_air_camera() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	seed(150)
	Game.new_class = "warrioress"
	var main := await _spawn(true)
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	I18n.set_locale("zh_CN")
	await _mouse_move(Vector2(1202, 650))
	var path: Array[Vector2i] = [Vector2i.ZERO, Vector2i.RIGHT, Vector2i(2, 0)]
	var layout := DungeonLayout.from_cells(path, path[0], path[2])
	layout.room(path[1]).lineup.append("bog_mauler")
	_unlock_all(main)
	var game := _game(main)
	game.player.level = WorldDB.dungeon("thunder_ruins").level
	await game.enter_dungeon(WorldDB.dungeon("thunder_ruins"), layout, WorldDB.difficulty(0))
	await _settle(main)
	var d := _dungeon(main)
	d.jump_to(path[1])
	var room := d.room
	_pacify(main)
	for n in room.world.get_children():
		if n is Obstacle:
			n.position = Vector2(-2000, -2000)
	var p := game.player
	var m := room.monsters[0]
	m.reset(room.to_global(Vector2(845, 416)))
	m.facing = -1
	d.camera.pin(1.0)
	d.focus_on(room.center)
	_hold_still(main)
	await _step(138)
	for row: Array in [["front", 574], ["middle", 464], ["back", 352], ["rush", 418]]:
		var lane: String = row[0]
		p.reset(room.to_global(Vector2(415, row[1])))
		p.facing = 1
		if lane == "rush":
			var logs := Obstacle.new()
			logs.size = Vector2(374, 80)
			logs.position = Vector2(198, 460)
			logs.set_masonry("hive_logs")
			room.world.add_child(logs)
		await _step(25)
		if lane == "rush":
			m.tactics.observe(p, 2.0)
			m._use_move(p)
			await _step(34)
		Input.action_press("jump")
		for tick in 74:
			await _step(1)
			if tick == 3:
				Input.action_release("jump")
			if tick in [7, 20]:
				await _shot("127_%s_%02d" % [lane, tick])
	await _drop(main)
	I18n.set_locale("en")
	Game.dev_mode = dev
