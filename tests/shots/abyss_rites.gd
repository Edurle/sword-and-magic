extends "res://tests/capture_base.gd"
## 八个真实首领房以冒险难度拍摄。固定开场血量和站位，方向和攻击均用实际按键。
func _capture_abyss_rites() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var menu := await _spawn()
	var gm := _game(menu)
	I18n.set_locale("zh_CN")
	_unlock_all(menu)
	await _step(170)
	gm.open_world_map("absus")
	await _step(7)
	var world_map := menu.get_node("WorldMapUI") as WorldMapUI
	await _mouse_click(world_map.marker_center(WorldDB.dungeon("ancient_ruins")))
	await _mouse_move(Vector2(1127,52))
	await _step(8)
	await _shot("176_map")
	await _drop(menu)
	var scenes := [
		["gaze","sunken_crypt",1,358,[16,69,162],{30:"move_left",34:"",80:"move_right",85:""}],
		["acid","acid_river",1,350,[14,84,169],{14:"move_left",36:"",88:"move_right",143:""}],
		["wolf","fungal_wood",1,379,[35,126,183],{18:"move_right",43:"",88:"move_left",115:""}],
		["prism","stalactite_caves",1,367,[23,76,117],{82:"attack",95:""}],
		["soul","witch_lab",1,388,[42,97,198],{60:"move_right",86:"",105:"move_left",131:""}],
		["leap","magma_fissure",1,332,[21,89,149],{51:"jump+move_right",53:"move_right",82:""}],
		["ear","blind_mine",1,375,[33,114,172],{85:"move_right",117:""}],
		["jail","ancient_ruins",3,355,[39,145,313,432,575],{60:"move_right",86:"",102:"move_left",128:"",211:"move_right",236:"",277:"move_left",302:"",435:"move_right",438:"",446:"attack",457:"",492:"move_right",509:""}],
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
		layout.rng_seed = 176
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
		seed(176)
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
				await _shot("176_%s_%d" % [row[0],ticks.find(frame)])
		for action in key.split("+",false):
			Input.action_release(action)
		await _drop(main)
	Game.dev_mode = dev
