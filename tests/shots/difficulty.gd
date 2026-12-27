extends "res://tests/capture_base.gd"

## 四档同一间温室、同一队敌人，只切难度。后三段把关卡生成的机关挪到镜头中间，用实际普攻和地面结算。
func _capture_difficulty() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var scenes := [
		["normal", 0, 195, 80], ["expert", 1, 195, 80],
		["master", 2, 195, 49], ["king", 3, 218, 84],
		["break", 3, 178, 91], ["jar", 1, 187, 113], ["lava", 1, 228, 172], ["oil", 1, 224, 174],
	]
	for row: Array in scenes:
		var demo: String = row[0]
		var grade: int = row[1]
		var duration: int = row[2]
		var terrain := demo in ["jar", "lava", "oil"]
		Game.new_class = "warrioress"
		seed(1703)
		var main := await _spawn(true)
		var game := _game(main)
		var battle: BattleSpace = main.get_node("Battle")
		battle.debug_draw = false
		I18n.set_locale("zh_CN")
		await _mouse_move(Vector2(1202, 650))
		_unlock_all(main)
		var id := "ashen_plain" if demo in ["lava", "oil"] else "forest_trail"
		game.cleared[id] = 4
		var p := game.player
		p.level = 8
		for a in AchievementDB.achievements():
			p.quests.achieved[a.id] = true
		if demo == "king":
			var map: WorldMapUI = main.get_node("WorldMapUI")
			await _press("toggle_world_map")
			await _step(6)
			await _mouse_click(map.area_center(WorldDB.area("sylvana")))
			await _step(8)
			await _shot("120_map")
			await _press("toggle_world_map")
		var path: Array[Vector2i] = [Vector2i.ZERO, Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]
		var layout := DungeonLayout.from_cells(path, path[0], path[3])
		layout.rng_seed = 1 if demo == "oil" else 0
		var cell := path[2 if terrain else 1]
		if not terrain:
			layout.room(cell).kind = RoomDef.Kind.ELITE
			layout.room(cell).lineup = ["ogre", "slime", "backliner"]
		await game.enter_dungeon(WorldDB.dungeon(id), layout, WorldDB.difficulty(grade))
		await _settle(main)
		var d := _dungeon(main)
		d.jump_to(cell)
		_pacify(main)
		d.focus_on(d.room.center)
		for n in d.room.world.get_children():
			if n is Obstacle:
				if n is Breakable and n.def.spill != null:
					n.position = Vector2(703 if n.def.id == "oil_barrel" else 565, 485) - n.size * 0.5
				else:
					n.position = Vector2(-2000, -2000)
		for t in d.room.traps:
			t.position = Vector2(648, 485) - Vector2(0, t.def.size.y * 0.5)
		p.global_position = d.room.to_global(Vector2(404 if terrain else 310, 485))
		p.facing = 1
		var marks := [Vector2(875, 556), Vector2(665, 485), Vector2(1050, 422)]
		if terrain:
			marks = [Vector2(712 if demo == "oil" else 672, 450), Vector2(1020, 544), Vector2(1150, 416)]
		for i in d.room.monsters.size():
			var m := d.room.monsters[i]
			m.reset(d.room.to_global(marks[i] if i < 3 else Vector2(1900, 485)))
			m.facing = -1
		_hold_still(main)
		await _step(155)
		for m in d.room.monsters:
			m.ai_enabled = not terrain
		seed(1124)
		for tick in duration:
			if demo == "break":
				if tick == 68:
					Input.action_press("attack")
				if tick == 69:
					Input.action_release("attack")
			if demo in ["jar", "oil"]:
				if tick == 10:
					Input.action_press("attack")
				if tick == 11:
					Input.action_release("attack")
				if tick == 33:
					Input.action_press("move_left")
				if tick == 51:
					Input.action_release("move_left")
			await _step(1)
			if tick == row[3]:
				await _shot("120_" + demo)
			if demo == "oil" and tick in [6, 77]:
				await _shot("120_barrels" if tick == 6 else "120_blast")
		await _drop(main)
	Game.dev_mode = dev
