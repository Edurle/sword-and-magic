extends "res://tests/capture_base.gd"
## 真实冒险难度房间。为便于比较，把每间生成的地形挪到同一镜位，角色和敌人留在两侧。
func _capture_terrain() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	for id: String in ["bloomway", "ashen_plain", "tower_base", "frostwhisper_wood", "echo_gorge", "acid_river", "quicksand_ruins"]:
		seed(165)
		Game.new_class = "warrioress"
		var main := await _spawn(true)
		var game := _game(main)
		(main.get_node("Battle") as BattleSpace).debug_draw = false
		I18n.set_locale("zh_CN")
		_unlock_all(main)
		game.player.level = 30
		await _mouse_move(Vector2(1222, 116))
		if id == "tower_base":
			var map: WorldMapUI = main.get_node("WorldMapUI")
			game.cleared[id] = 1
			game.open_world_map("strum")
			map._select_dungeon(WorldDB.dungeon(id))
			await _step(8)
			await _shot("165_map")
			map.close()
		var path: Array[Vector2i] = [Vector2i.ZERO, Vector2i.RIGHT, Vector2i(2, 0)]
		await game.enter_dungeon(WorldDB.dungeon(id), DungeonLayout.from_cells(path, path[0], path[-1]), WorldDB.difficulty(1))
		await _settle(main)
		var d := _dungeon(main)
		d.jump_to(path[1])
		_pacify(main)
		d.focus_on(d.room.center)
		for child in d.room.world.get_children():
			if child is Obstacle:
				child.position = Vector2(-2000, -2000)
		game.player.reset(d.room.to_global(Vector2(327, 492)))
		game.player.facing = 1
		for i in d.room.monsters.size():
			var m := d.room.monsters[i]
			m.reset(d.room.to_global(Vector2(979 + 123 * i, 474 + (i % 2) * 76)))
			m.facing = -1
		_hold_still(main)
		var t := d.room.traps[0] as RegionalTerrain
		var kind := t.def.environment
		t.position = Vector2(650, 510 - t.def.size.y * 0.5)
		await _step(160)
		if kind in ["ice", "sand"]:
			await _shot("165_" + kind)
		else:
			t._enter(Trap.State.WARN)
			if kind in ["relay", "vortex"]:
				t._t = t.def.warn * 0.64
				await _step(2)
				await _shot("165_" + kind + "_warn")
			t._t = t.def.warn - 0.01
			await _step(37 if kind == "relay" else (8 if kind == "steam" else 21))
			await _shot("165_" + kind)
		await _drop(main)
	Game.dev_mode = dev
