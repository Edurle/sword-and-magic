extends "res://tests/capture_base.gd"

## 布置固定距离，用真正的技能选择、判定和角色输入。每段只看第一招，避免后续随机出招盖住演示。
func _capture_sylvana() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var scenes := [
		["dust", "forest_trail", "spore_moth", 827, 142, [41, 81]],
		["cap", "forest_trail", "spindle_cap", 922, 204, [26, 78, 149]],
		["thorn", "bloomway", "briar_maw", 886, 151, [35, 80]],
		["fan", "thunder_ruins", "needle_wasp", 975, 148, [32, 81]],
		["ward", "root_labyrinth", "bark_cantor", 929, 136, [38, 83]],
		["rush", "poison_marsh", "bog_mauler", 797, 130, [32, 58]],
	]
	for row: Array in scenes:
		var demo: String = row[0]
		var duration: int = row[4]
		seed(145)
		Game.new_class = "warrioress"
		var main := await _spawn(true)
		(main.get_node("Battle") as BattleSpace).debug_draw = false
		I18n.set_locale("zh_CN")
		await _mouse_move(Vector2(1202, 650))
		var path: Array[Vector2i] = [Vector2i.ZERO, Vector2i(1, 0), Vector2i(2, 0)]
		var layout := DungeonLayout.from_cells(path, path[0], path[2])
		var plan := layout.room(path[1])
		plan.lineup.append(row[2])
		if demo == "ward":
			plan.lineup.append("root_guard")
		_unlock_all(main)
		_game(main).player.level = WorldDB.dungeon(row[1]).level
		await _game(main).enter_dungeon(WorldDB.dungeon(row[1]), layout, WorldDB.difficulty(2 if demo == "ward" else 0))
		await _settle(main)
		var d := _dungeon(main)
		d.jump_to(path[1])
		var room := d.room
		_pacify(main)
		for n in room.world.get_children():
			if n is Obstacle:
				n.position = Vector2(-2000, -2000)
		var p := _game(main).player
		p.reset(room.to_global(Vector2(367 if demo == "rush" else 300, 424 if demo == "rush" else 480)))
		p.facing = 1
		var m := room.monsters[0]
		m.reset(room.to_global(Vector2(row[3], 424 if demo == "rush" else 480)))
		m.facing = -1
		if demo == "ward":
			room.monsters[1].reset(room.to_global(Vector2(673, 539)))
			room.monsters[1].facing = -1
		d.camera.pin(1.0)
		d.focus_on(room.center)
		_hold_still(main)
		await _step(138)
		for tick in duration:
			if tick == 6:
				m.tactics.observe(p, 2.0)
				m._use_move(p)
			if tick == 24 and demo in ["dust", "thorn", "cap", "fan"]:
				Input.action_press("move_down")
			if tick == (35 if demo == "fan" else 52):
				Input.action_release("move_down")
			if demo == "rush" and tick == 38:
				Input.action_press("jump")
			if demo == "rush" and tick == 42:
				Input.action_release("jump")
			await _step(1)
			if tick in row[5]:
				await _shot("123_%s_%03d" % [demo, tick])
		await _drop(main)
	I18n.set_locale("en")
	Game.dev_mode = dev
