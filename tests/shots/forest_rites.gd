extends "res://tests/capture_base.gd"
## 八个真实首领房以冒险难度拍摄。固定开场血量和站位，隐藏护卫，方向和攻击均用实际按键。
func _capture_forest_rites() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var scenes := [
		["vines","forest_trail",2,404,[41,103,167],{59:"move_down",76:"",116:"move_up",134:""}],
		["jaws","bloomway",3,537,[34,84,122],{22:"move_right",86:""}],
		["gust","elder_canopy",2,339,[51,98,172],{89:"jump",91:"",164:"jump",166:""}],
		["cut","thunder_ruins",2,581,[28,48,143],{36:"attack",44:"",84:"attack",94:""}],
		["prism","crystal_roots",2,438,[87,134,199],{78:"move_left",80:"",151:"move_right",153:""}],
		["song","still_lake",3,388,[31,91,126],{29:"move_right",58:""}],
		["buds","root_labyrinth",3,345,[21,75,118],{35:"move_right",59:"",61:"move_down",77:"",83:"move_left",107:""}],
		["mire","poison_marsh",3,312,[101,241,322],{47:"move_right",77:"",116:"move_right",146:"",180:"move_down",199:"",230:"move_left",260:"",265:"move_up",284:""}],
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
		layout.rng_seed = 171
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
		hero.reset(origin + Vector2(row[3],565 if row[0] == "gust" else 465))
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
		seed(171)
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
				await _shot("171_%s_%d" % [row[0],ticks.find(frame)])
		if not key.is_empty():
			Input.action_release(key)
		await _drop(main)
	Game.dev_mode = dev
