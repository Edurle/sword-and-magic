extends "res://tests/capture_base.gd"
## 八个真实首领房以冒险难度拍摄。固定开场血量和站位，方向和攻击均用实际按键。
func _capture_sky_rites() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var menu := await _spawn()
	var gm := _game(menu)
	I18n.set_locale("zh_CN")
	_unlock_all(menu)
	await _step(170)
	gm.open_world_map("zephyr")
	await _step(7)
	var world_map := menu.get_node("WorldMapUI") as WorldMapUI
	await _mouse_click(world_map.marker_center(WorldDB.dungeon("storm_eye")))
	await _mouse_move(Vector2(1127,52))
	await _step(8)
	await _shot("175_map")
	await _drop(menu)
	var scenes := [
		["hook","chainway",2,343,[18,136,237],{24:"move_right",47:"",138:"move_left",161:""}],
		["bell","echo_gorge",3,338,[110,233,294],{109:"move_right",140:"",258:"jump+move_left",280:""}],
		["talon","birdfolk_ruins",1,321,[16,50,139],{25:"move_right",65:""}],
		["mine","floating_mine",2,356,[21,114,163],{34:"move_right",60:"",154:"move_up",170:""}],
		["ewer","skyfall",1,350,[18,97,140],{25:"move_right",70:""}],
		["garden","cloud_garden",1,431,[79,129,155],{32:"move_down",47:""}],
		["eye","storm_eye",3,341,[16,156,268,364,408],{28:"move_right",50:"",132:"move_left",172:"",270:"move_down",285:""}],
		["eagle","sunset_terrace",1,355,[22,92,174],{32:"move_right",59:"",95:"move_left",130:""}],
	]
	for row: Array in scenes:
		Game.new_class = "warrioress"
		var main := await _spawn(true)
		var game := _game(main)
		var field: BattleSpace = main.get_node("Battle")
		field.debug_draw = false
		I18n.set_locale("zh_CN")
		_unlock_all(main)
		for a in AchievementDB.achievements():
			game.player.quests.achieved[a.id] = true
		await _mouse_move(Vector2(1222,100))
		var layout := _art_layout()
		layout.rng_seed = 175
		await game.enter_dungeon(WorldDB.dungeon(row[1]),layout,WorldDB.difficulty(1))
		await _settle(main)
		var d := _dungeon(main)
		d.jump_to(layout.boss_cell)
		_pacify(main)
		var room := d.room
		var origin := room.to_global(Vector2(1280,0))
		d.focus_on(origin + Vector2(640,360))
		field.clear_environment(room.arena)
		for child in room.world.get_children():
			if child is Obstacle:
				child.position = Vector2(-1900,-1900)
		var hero := game.player
		hero.reset(origin + Vector2(row[3],495))
		hero.facing = 1
		var boss := room.monsters[0]
		for m in room.monsters:
			if m == boss:
				m.reset(origin + Vector2(838,478))
				m.facing = -1
				m.hp = roundi(m.max_hp * (1.1 - 0.3 * int(row[2])))
			else:
				m.visible = false
				m.reset(origin + Vector2(1300,900))
		_hold_still(main)
		await _step(166)
		seed(175)
		boss.ai_enabled = true
		boss.tactics.observe(hero,2.0)
		var key := ""
		var ticks: Array = row[4]
		var keys: Dictionary = row[5]
		for frame in range(ticks.back() + 1):
			if keys.has(frame):
				for action in key.split("+",false):
					Input.action_release(action)
				key = keys[frame]
				for action in key.split("+",false):
					Input.action_press(action)
			await _step(1)
			if frame in ticks:
				await _shot("175_%s_%d" % [row[0],ticks.find(frame)])
		for action in key.split("+",false):
			Input.action_release(action)
		await _drop(main)
	Game.dev_mode = dev
