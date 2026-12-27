extends "res://tests/capture_base.gd"
## 八个真实首领房以冒险难度拍摄。固定开场血量和站位，只在静电废墟保留一名护卫，方向和攻击均用实际按键。
func _capture_strum_rites() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var menu := await _spawn()
	var gm := _game(menu)
	I18n.set_locale("zh_CN")
	_unlock_all(menu)
	await _step(170)
	gm.open_world_map("strum")
	await _step(7)
	var world_map := menu.get_node("WorldMapUI") as WorldMapUI
	await _mouse_click(world_map.marker_center(WorldDB.dungeon("tower_summit")))
	await _mouse_move(Vector2(1127,52))
	await _step(8)
	await _shot("173_map")
	await _drop(menu)
	var scenes := [
		["rod","tower_base",2,392,[16,66,264],{20:"move_right",43:"",78:"move_left",104:"",165:"move_right",188:"",210:"move_left",236:""}],
		["wire","arc_plain",1,363,[16,62,139],{30:"jump+move_right",61:""}],
		["echo","thunder_gorge",1,435,[18,82,123],{31:"move_right",55:""}],
		["pole","stormsand_sea",2,387,[18,144,236],{37:"move_right",60:"",160:"move_left",183:""}],
		["core","sealed_hall",2,408,[12,44,126],{23:"move_right",65:"",102:"attack",113:""}],
		["rail","rail_graveyard",2,386,[17,49,175],{22:"move_right",59:"",120:"move_left",157:""}],
		["land","static_ruins",1,326,[18,62,86],{30:"jump+move_right",53:""}],
		["storm","tower_summit",3,360,[86,214,313,363],{21:"move_right",43:"",80:"move_left",102:"",165:"jump+move_right",196:"",271:"move_right",289:"",345:"attack",356:""}],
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
		layout.rng_seed = 173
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
			elif row[0] == "land" and m == room.monsters[1]:
				m.reset(origin + Vector2(635,454))
				m.facing = -1
			else:
				m.visible = false
				m.reset(origin + Vector2(1300,900))
		_hold_still(main)
		await _step(166)
		seed(173)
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
				await _shot("173_%s_%d" % [row[0],ticks.find(frame)])
		for action in key.split("+",false):
			Input.action_release(action)
		await _drop(main)
	Game.dev_mode = dev
