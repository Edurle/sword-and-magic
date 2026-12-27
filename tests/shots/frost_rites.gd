extends "res://tests/capture_base.gd"
## 八个真实首领房以冒险难度拍摄。固定开场血量和站位，只在白骨荒原保留一名护卫，方向和攻击均用实际按键。
func _capture_frost_rites() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var menu := await _spawn()
	var gm := _game(menu)
	I18n.set_locale("zh_CN")
	_unlock_all(menu)
	await _step(170)
	gm.open_world_map("nordheim")
	await _step(7)
	var world_map := menu.get_node("WorldMapUI") as WorldMapUI
	await _mouse_click(world_map.marker_center(WorldDB.dungeon("aurora_summit")))
	await _mouse_move(Vector2(1127,52))
	await _step(8)
	await _shot("174_map")
	await _drop(menu)
	var scenes := [
		["wolf","frostwhisper_wood",2,348,[18,90,271],{23:"move_right",51:"",154:"move_left",182:""}],
		["mine","everfrost_mine",2,383,[20,248,286],{39:"move_down",53:"",148:"move_up",162:"",269:"attack",279:""}],
		["orca","wailing_sea",1,370,[16,83,168],{20:"move_right",47:"",94:"move_left",122:""}],
		["mirror","mirror_lake",1,469,[15,62,168],{26:"attack",36:"",75:"move_left",104:""}],
		["count","coldiron_keep",1,385,[19,75,142],{82:"move_up",97:"move_right",117:""}],
		["wing","ice_rift_gorge",2,369,[36,108,232],{99:"jump",101:"",200:"jump",202:""}],
		["bone","bonefield",1,298,[29,83,116],{95:"attack",105:""}],
		["aurora","aurora_summit",3,304,[57,211,274,363,443],{22:"move_right",50:"",222:"jump",224:"",268:"move_down",282:"",374:"attack",384:"",418:"attack",428:""}],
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
		layout.rng_seed = 174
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
			elif row[0] == "bone" and m == room.monsters[1]:
				m.reset(origin + Vector2(639,456))
				m.facing = -1
			else:
				m.visible = false
				m.reset(origin + Vector2(1300,900))
		_hold_still(main)
		await _step(166)
		seed(174)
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
				await _shot("174_%s_%d" % [row[0],ticks.find(frame)])
		for action in key.split("+",false):
			Input.action_release(action)
		await _drop(main)
	Game.dev_mode = dev
