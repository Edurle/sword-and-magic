extends "res://tests/capture_base.gd"
## 真实沉钟回廊，固定起点和当前血量。暂停其他怪物，只让守钟者自行选择招式，玩家用方向键应对。
func _capture_bell_keeper() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	for row: Array in [
		["first", 1.0, [30,68,102], {51:"move_down",73:""}],
		["lock", 0.56, [17,72,121,150,215], {26:"move_right",54:"",99:"move_right",127:""}],
		["wave", 0.26, [68,160,231,281], {99:"move_down",120:"",242:"move_up",263:""}]
	]:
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
		layout.rng_seed = 170
		await game.enter_dungeon(WorldDB.dungeon("echo_gorge"), layout, WorldDB.difficulty(3))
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
		hero.reset(origin + Vector2(352,456))
		hero.facing = 1
		var keeper: Monster
		for m in room.monsters:
			if m.rank == Monster.Rank.BOSS:
				keeper = m
				m.reset(origin + Vector2(991,478))
				m.facing = -1
				m.hp = roundi(m.max_hp * float(row[1]))
			else:
				m.visible = false
				m.reset(origin + Vector2(1300,900))
		if row[0] == "first":
			var crate := BreakableDB.spawn("crate")
			crate.arena = room.arena
			room.world.add_child(crate)
			crate.global_position = hero.global_position + Vector2(135,0) - crate.size * 0.5
		_hold_still(main)
		await _step(166)
		seed(170)
		keeper.ai_enabled = true
		keeper.tactics.observe(hero,2.0)
		var key := ""
		var ticks: Array = row[2]
		var keys: Dictionary = row[3]
		for frame in range(ticks.back() + 1):
			if keys.has(frame):
				if not key.is_empty():
					Input.action_release(key)
				key = keys[frame]
				if not key.is_empty():
					Input.action_press(key)
			await _step(1)
			if frame in ticks:
				await _shot("170_%s_%d" % [row[0],ticks.find(frame)])
		if not key.is_empty():
			Input.action_release(key)
		await _drop(main)
	Game.dev_mode = dev
