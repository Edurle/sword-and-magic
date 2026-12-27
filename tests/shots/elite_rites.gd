extends "res://tests/capture_base.gd"
## 真实精英房，固定脚点并暂停无关单位。动作由精英决策产生，只给玩家方向键输入。
func _capture_elite_rites() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var path: Array[Vector2i] = [Vector2i.ZERO, Vector2i.RIGHT, Vector2i(2,0), Vector2i(3,0)]
	var scenes := [
		["thorn","forest_trail",[19,58,74]],
		["storm","tower_base",[31,68,99]],
		["kiln","ashen_plain",[41,78,134]],
		["sand","quicksand_ruins",[50,90,136]],
		["chime","chainway",[32,69,98]],
		["rime","frostwhisper_wood",[36,77,96]],
		["soul","sunken_crypt",[22,52,81]],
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
		var layout := DungeonLayout.from_cells(path, path[0], path[3])
		layout.rng_seed = 169
		layout.room(path[2]).kind = RoomDef.Kind.ELITE
		await game.enter_dungeon(WorldDB.dungeon(row[1]), layout, WorldDB.difficulty(1))
		await _settle(main)
		var d := _dungeon(main)
		d.jump_to(path[2])
		_pacify(main)
		d.focus_on(d.room.center)
		var kind: String = row[0]
		field.clear_environment(d.room.arena)
		for child in d.room.world.get_children():
			if child is Obstacle:
				child.position = Vector2(-1900,-1900)
		var hero := game.player
		var initial := Vector2(309,472)
		var source := Vector2(982,470)
		var keys := {}
		match kind:
			"thorn","storm":
				keys = {7:"move_right", 57:"move_down", 75:""}
			"kiln","sand":
				initial.x = 431
				keys = {37:"move_up",57:"",84:"move_down",104:""}
			"chime":
				source.x = 750
				initial.x = 367
				keys = {23:"move_right",55:""}
			"rime":
				source.x = 750
				initial.x = 395
			"soul":
				source.x = 799
				initial.x = 521
				keys = {44:"move_left",80:""}
		hero.reset(d.room.to_global(initial))
		hero.facing = 1
		var leader: Monster
		for m in d.room.monsters:
			if m.rank == Monster.Rank.ELITE and leader == null:
				leader = m
				m.reset(d.room.to_global(source))
				m.facing = -1
			else:
				m.visible = false
				m.reset(d.room.to_global(Vector2(1150,575)))
		_hold_still(main)
		await _step(166)
		seed(169)
		leader.ai_enabled = true
		leader.tactics.observe(hero,2.0)
		var key := ""
		var ticks: Array = row[2]
		for frame in range(ticks.back() + 1):
			if keys.has(frame):
				if not key.is_empty():
					Input.action_release(key)
				key = keys[frame]
				if not key.is_empty():
					Input.action_press(key)
			await _step(1)
			if frame in ticks:
				await _shot("169_%s_%d" % [kind,ticks.find(frame)])
		if not key.is_empty():
			Input.action_release(key)
		await _drop(main)
	Game.dev_mode = dev
