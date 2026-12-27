extends "res://tests/capture_base.gd"
## 冒险难度普通房。把生成的两件机关一起移到镜头中心，保留实际间距。使用战士普攻断链、重斧击退或劈冰。
func _capture_collapses() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	for id: String in ["ashen_plain", "frostwhisper_wood", "bloomway"]:
		Game.new_class = "warrioress"
		var main := await _spawn(true)
		var game := _game(main)
		var field: BattleSpace = main.get_node("Battle")
		field.debug_draw = false
		I18n.set_locale("zh_CN")
		_unlock_all(main)
		game.player.level = 30
		for a in AchievementDB.achievements():
			game.player.quests.achieved[a.id] = true
		await _mouse_move(Vector2(1210, 112))
		var path: Array[Vector2i] = [Vector2i.ZERO, Vector2i.RIGHT, Vector2i(2,0), Vector2i(3,0)]
		var layout := DungeonLayout.from_cells(path, path[0], path[-1])
		layout.rng_seed = 2
		await game.enter_dungeon(WorldDB.dungeon(id), layout, WorldDB.difficulty(1))
		await _settle(main)
		var d := _dungeon(main)
		d.jump_to(path[2])
		_pacify(main)
		d.focus_on(d.room.center)
		var props: Array[Breakable] = []
		for child in d.room.world.get_children():
			if child is Breakable and child.def.spill != null:
				props.append(child)
			elif child is Obstacle:
				child.position = Vector2(-2000,-2000)
		var delta := Vector2(613,505) - props[0].position - 0.5 * props[0].size
		for prop in props:
			prop.position += delta
		var kind := props[0].def.spill.environment
		var wall := kind == "rubble"
		var hero := game.player
		hero.reset(d.room.to_global(Vector2(259 if wall else 389,505)))
		hero.facing = 1
		for i in d.room.monsters.size():
			var m := d.room.monsters[i]
			var pos := Vector2(894 + i * 115, 454 + (i % 2) * 95)
			if i == 0 and wall:
				# 固定血量，使低级敌人能承受第一下重击并撞墙。
				m.max_hp = 1200
				m.hp = 1200
				pos = Vector2(613 - 102 - m.footprint.x / 2,505)
			elif i == 0 and kind == "bell":
				pos = Vector2(767,455)
			if i >= 3:
				m.visible = false
			m.reset(d.room.to_global(pos))
			m.facing = -1
		_hold_still(main)
		await _step(160)
		await _shot("166_" + kind)
		seed(166)   # Main 进树时重新随机化，出手前固定碎片的初速与方向。
		var axe := SkillDB.style("warrioress")
		hero.start_attack(axe.ground[0] if kind == "bell" else axe.heavy)
		var time := 0
		while field.traps.is_empty() and time < 70:
			await _step(1)
			time += 1
		if field.traps.is_empty():
			push_error("没有打出机关 " + kind)
			await _drop(main)
			continue
		var t := field.traps[0]
		var wait := ceili(t.def.warn * 60.0)
		await _step(wait - 9)
		await _shot("166_" + kind + "_warn")
		await _step(16)
		await _shot("166_" + kind + "_hit")
		await _step(50)
		await _shot("166_" + kind + "_chain")
		await _drop(main)
	Game.dev_mode = dev
