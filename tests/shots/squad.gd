extends "res://tests/capture_base.gd"
## 三处都有真实生成的物件组合和敌人。固定摄影站位，暂时停用无关敌人。守卫组射一箭，救援组预置伤员，夹击组往另一侧移动。
func _capture_squad() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var path: Array[Vector2i] = [Vector2i.ZERO, Vector2i.RIGHT, Vector2i(2,0), Vector2i(3,0)]
	for row: Array in [["guard","chainway",2,2,"mirage_slime"], ["heal","crystal_roots",2,3,"bark_cantor"], ["side","quicksand_ruins",2,1,"ogre"]]:
		Game.new_class = "archer" if row[0] == "guard" else "warrioress"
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
		field.clear_environment(d.room.arena)
		for child in d.room.world.get_children():
			if child is Obstacle:
				child.position = Vector2(-1900,-1900)
		var hero := game.player
		hero.reset(d.room.to_global(Vector2(300,462)))
		hero.facing = 1
		var front: Monster
		var shooter: Monster
		for m in d.room.monsters:
			if m.def.id == row[4] and front == null:
				front = m
				m.reset(d.room.to_global(Vector2(998,425) if kind == "heal" else Vector2(666,474)))
			elif m.def.id == "backliner" and shooter == null:
				shooter = m
				m.reset(d.room.to_global(Vector2(654,490) if kind == "heal" else Vector2(992,462)))
			else:
				m.visible = false
				m.reset(d.room.to_global(Vector2(1150,575)))
			m.facing = -1
		_hold_still(main)
		await _step(166)
		seed(168)
		if kind == "heal":
			shooter.hp = maxi(1,roundi(shooter.max_hp * 0.22))
			shooter.tag.poke()
			shooter._cooldown = 3.0
		for m in [shooter,front]:
			m.ai_enabled = true
			m.tactics.observe(hero,2.0)
		var ticks: Array = {
			"guard": [8, 20, 24, 50],
			"heal": [9, 37, 61, 78],
			"side": [14, 45, 69, 99],
		}[kind]
		for frame in 100:
			if kind == "guard" and frame == 7:
				Input.action_press("attack")
			if frame == 10:
				Input.action_release("attack")
			if kind == "side" and frame == 27:
				Input.action_press("move_up")
			if frame == 48:
				Input.action_release("move_up")
			await _step(1)
			if frame in ticks:
				await _shot("168_%s_%d" % [kind, ticks.find(frame)])
		await _drop(main)
	Game.dev_mode = dev
