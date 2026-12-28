extends "res://tests/capture_base.gd"
## 八个真实首领房以冒险难度拍摄。固定开场血量和站位，方向和攻击均用实际按键。
func _capture_terra_rites() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var menu := await _spawn()
	var gm := _game(menu)
	I18n.set_locale("zh_CN")
	_unlock_all(menu)
	await _step(170)
	gm.open_world_map("terra")
	await _step(7)
	var world_map := menu.get_node("WorldMapUI") as WorldMapUI
	await _mouse_click(world_map.marker_center(WorldDB.dungeon("spacetime_rift")))
	await _mouse_move(Vector2(1127,52))
	await _step(8)
	await _shot("177_map")
	await _drop(menu)
	var scenes := [
		["worm","quicksand_ruins",1,388,[18,83,161],{22:"move_right",52:"",89:"move_left",119:""}],
		["bone","bone_sands",1,367,[26,158,214],{46:"move_down",73:"",130:"move_up",157:""}],
		["crab","dry_riverbed",2,339,[91,223,260],{36:"move_right",65:"",219:"jump",221:""}],
		["rock","windcarve_spires",1,387,[30,102,166],{56:"move_right",70:""}],
		["fox","abandoned_outpost",2,356,[98,168,259],{81:"move_right",107:"",178:"move_left",204:""}],
		["dial","eclipse_altar",1,349,[33,103,201],{39:"move_right",69:"",117:"move_left",147:""}],
		["oasis","mirage_oasis",1,323,[85,169,261],{9:"move_right",36:"attack",45:"",68:"move_left",91:"",175:"move_right",180:"attack",187:""}],
		["rift","spacetime_rift",3,358,[62,212,396,509,604],{29:"move_right",59:"",110:"move_left",140:"",233:"move_right",247:"",362:"move_left",387:"attack",399:"",419:"move_left",438:"",501:"move_right",505:"attack",513:""}],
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
		layout.rng_seed = 177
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
		seed(177)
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
				await _shot("177_%s_%d" % [row[0],ticks.find(frame)])
		for action in key.split("+",false):
			Input.action_release(action)
		await _drop(main)
	Game.dev_mode = dev
