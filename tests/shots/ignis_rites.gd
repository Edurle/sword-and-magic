extends "res://tests/capture_base.gd"
## 八个真实首领房以冒险难度拍摄。固定开场血量和站位，隐藏护卫，方向和攻击均用实际按键。
func _capture_ignis_rites() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var menu := await _spawn()
	var gm := _game(menu)
	I18n.set_locale("zh_CN")
	_unlock_all(menu)
	await _step(170)
	gm.open_world_map("ignis")
	await _step(7)
	var world_map := menu.get_node("WorldMapUI") as WorldMapUI
	await _mouse_click(world_map.marker_center(WorldDB.dungeon("caldera")))
	await _mouse_move(Vector2(1127,52))
	await _step(8)
	await _shot("172_map")
	await _drop(menu)
	var scenes := [
		["wing","ashen_plain",2,400,[38,105,190],{42:"move_down",61:"",129:"move_up",148:""}],
		["tree","charred_wood",2,460,[26,131,206],{50:"move_right",87:"",131:"move_left",168:""}],
		["lamp","sulfur_pits",2,378,[45,134,232],{38:"move_right",65:"",149:"move_left",176:""}],
		["anvil","forge_remains",2,582,[36,98,132],{95:"attack",108:""}],
		["shell","lava_rift",2,383,[23,119,245],{27:"move_right",54:"",113:"move_down",136:"",210:"jump",212:""}],
		["glass","obsidian_spires",2,395,[27,85,116],{29:"move_right",56:"",98:"attack",110:""}],
		["raft","boiling_lake",2,406,[31,117,253],{39:"move_right",65:"",171:"move_left",198:""}],
		["dragon","caldera",3,517,[92,234,322,351],{39:"move_down",58:"",199:"jump",201:"",241:"move_up",260:"",266:"move_right",277:"",322:"attack",333:""}],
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
		layout.rng_seed = 172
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
				m.reset(origin + Vector2(838,530 if row[0] == "dragon" else 478))
				m.facing = -1
				m.hp = roundi(m.max_hp * (1.1 - 0.3 * int(row[2])))
			else:
				m.visible = false
				m.reset(origin + Vector2(1300,900))
		_hold_still(main)
		await _step(166)
		seed(172)
		boss.ai_enabled = true
		boss.tactics.observe(hero,2.0)
		var key := ""
		var ticks: Array = row[4]
		var keys: Dictionary = row[5]
		for frame in range(ticks.back() + 1):
			if keys.has(frame):
				if not key.is_empty():
					Input.action_release(key)
				key = keys[frame]
				if not key.is_empty():
					Input.action_press(key)
			await _step(1)
			if frame in ticks:
				await _shot("172_%s_%d" % [row[0],ticks.find(frame)])
		if not key.is_empty():
			Input.action_release(key)
		await _drop(main)
	Game.dev_mode = dev
