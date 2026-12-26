extends "res://tests/capture_base.gd"

## 把同一块实物放在前排，分两次从后排和前排看。只改测试站位，保持正常的场地、脚点和出招。
func _capture_sightlines() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	for row: Array in [
		["mill", "thunder_ruins", "hive_logs", "mill_gear", "bog_mauler"],
		["root", "root_labyrinth", "maple_root", "hollow_lamp", "bark_cantor"],
	]:
		seed(149)
		Game.new_class = "warrioress"
		var main := await _spawn(true)
		(main.get_node("Battle") as BattleSpace).debug_draw = false
		I18n.set_locale("zh_CN")
		await _mouse_move(Vector2(1202, 650))
		var path: Array[Vector2i] = [Vector2i.ZERO, Vector2i.RIGHT, Vector2i(2, 0)]
		var layout := DungeonLayout.from_cells(path, path[0], path[2])
		var plan := layout.room(path[1])
		plan.lineup.append(row[4])
		if row[0] == "root":
			plan.lineup.append("root_guard")
		_unlock_all(main)
		var game := _game(main)
		game.player.level = WorldDB.dungeon(row[1]).level
		await game.enter_dungeon(WorldDB.dungeon(row[1]), layout, WorldDB.difficulty(2 if row[0] == "root" else 0))
		await _settle(main)
		var d := _dungeon(main)
		d.jump_to(path[1])
		var room := d.room
		_pacify(main)
		for n in room.world.get_children():
			if n is Obstacle:
				n.position = Vector2(-2000, -2000)
		for i in 2:
			var prop := Obstacle.new()
			prop.size = Vector2(374, 80)
			prop.position = Vector2(198 + 494 * i, 460)
			prop.set_masonry(row[2 + i])
			room.world.add_child(prop)
		var p := game.player
		var m := room.monsters[0]
		p.reset(room.to_global(Vector2(415, 418)))
		p.facing = 1
		m.reset(room.to_global(Vector2(845, 416)))
		m.facing = -1
		if row[0] == "root":
			room.monsters[1].reset(room.to_global(Vector2(636, 503)))
			room.monsters[1].facing = -1
		d.camera.pin(1.0)
		d.focus_on(room.center)
		_hold_still(main)
		await _step(138)
		await _shot("126_%s_behind" % row[0])
		p.reset(room.to_global(Vector2(415, 580)))
		m.reset(room.to_global(Vector2(845, 580)))
		await _step(24)
		await _shot("126_%s_front" % row[0])
		p.reset(room.to_global(Vector2(415, 418)))
		m.reset(room.to_global(Vector2(845, 416)))
		m.tactics.observe(p, 2.0)
		m._use_move(p)
		await _step(28)
		await _shot("126_%s_cast" % row[0])
		await _drop(main)
	I18n.set_locale("en")
	Game.dev_mode = dev
