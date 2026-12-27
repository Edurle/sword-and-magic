extends "res://tests/capture_base.gd"
## 三处都有真实生成的物件组合和敌人。固定摄影站位，暂时停用无关敌人。锁定后只给玩家走位输入。
func _capture_scenery_tactics() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var path: Array[Vector2i] = [Vector2i.ZERO, Vector2i.RIGHT, Vector2i(2,0), Vector2i(3,0)]
	for row: Array in [["ram","quicksand_ruins",1,2,"ogre"], ["aim","tower_base",2,1,"backliner"], ["oil","ashen_plain",2,17,"ember_slime"]]:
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
		layout.rng_seed = row[3]
		await game.enter_dungeon(WorldDB.dungeon(row[1]), layout, WorldDB.difficulty(row[2]))
		await _settle(main)
		var d := _dungeon(main)
		d.jump_to(path[2])
		_pacify(main)
		d.focus_on(d.room.center)
		var kind: String = row[0]
		var ram := kind == "ram"
		var at := Vector2(775,492) if ram else Vector2(550,510)
		var props: Array[Breakable] = []
		for child in d.room.world.get_children():
			if child is Breakable and child.def.spill != null:
				props.append(child)
			elif child is Obstacle:
				child.position = Vector2(-1900,-1900)
		var shift := at - props[0].position - 0.5 * props[0].size
		for b in props:
			b.position += shift
		var hero := game.player
		hero.reset(d.room.to_global(at - Vector2(145,13)))
		hero.facing = -1 if ram else 1
		var attacker: Monster
		for m in d.room.monsters:
			if m.def.id == row[4] and attacker == null:
				attacker = m
				m.reset(d.room.to_global(Vector2(347,492) if ram else Vector2(1024,426)))
				m.facing = 1 if ram else -1
			else:
				m.visible = false
				m.reset(d.room.to_global(Vector2(1150,575)))
		_hold_still(main)
		await _step(166)
		seed(167)
		if kind == "oil":
			props[0].take_hit(hero)
			await _step(40)
		attacker.ai_enabled = true
		attacker.tactics.observe(hero,2.0)
		var ticks: Array = {
			"ram": [17, 56, 73, 101],
			"aim": [17, 63, 91, 132],
			"oil": [17, 54, 91, 144],
		}[kind]
		for frame in 145:
			if frame == 24:
				Input.action_press("move_up")
				if ram:
					Input.action_press("move_left")
			if frame == 50:
				Input.action_release("move_up")
			if ram and frame == 67:
				Input.action_release("move_left")
			await _step(1)
			if frame in ticks:
				await _shot("167_%s_%d" % [kind, ticks.find(frame)])
		await _drop(main)
	Game.dev_mode = dev
