extends "res://tests/harness.gd"
## 跳跃重击沿用重击键。用真正的按键、地形移动、近战判定验证下落和落地两个阶段。

func _test_axe_dive() -> void:
	var style := SkillDB.style("warrioress")
	var ready := style != null and style.air_heavy != null
	_check(ready and style.air_heavy.heavy and style.air_heavy.plunge and style.air_heavy.land
		and style.air_heavy.kind == AttackDef.Kind.MELEE and not style.air_heavy.super_armor,
		"AXE DIVE: the airborne heavy is a fast, interruptible melee strike")
	if not ready:
		return
	Game.new_class = "warrioress"
	var main := await _spawn()
	await _game(main).enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(CROSS, START, BOSS))
	_pacify(main)
	var p := _player(main)
	var start := _at(main, Vector2(450, 486))
	var target := _spawn_monster(main, "slime", Vector2(560, 486))
	var side := _spawn_monster(main, "slime", Vector2(560, 640))
	target.max_hp = 5000
	side.max_hp = 5000
	var openings: Array[Vector2] = []
	var heights: Array[float] = []
	var hits: Array[Entity] = []
	var battle: BattleSpace = main.get_node("Battle")
	p.attack_active.connect(func(a: Entity, box: Hitbox) -> void:
		if box.def.plunge:
			openings.append(a.global_position)
			heights.append(a.height))
	battle.hit_landed.connect(func(a: Entity, m: Entity, box: Hitbox, _lost: int) -> void:
		if a == p and box.def.plunge:
			hits.append(m))
	# 离地很近、跳到最高处、已经在下落。朝两边打，攻速只改变落地后的挥击。
	for sample: Array in [[2, 0.6, 1], [20, 1.9, -1], [35, 1.0, 1]]:
		openings.clear()
		heights.clear()
		hits.clear()
		p.reset(start)
		p.facing = sample[2]
		p.accuracy = 100
		p.attack_speed = sample[1]
		var to := start + Vector2(116 * p.facing, 0)
		target.reset(to)
		side.reset(to + Vector2(0, 146))
		await _tap("jump")
		await _step(sample[0] - 2)
		var high := p.height
		var mp := p.mp
		var key := "move_right" if p.facing == 1 else "move_left"
		Input.action_press(key)
		Input.action_press("move_down")
		Input.action_press("heavy_attack")
		await _step(1)
		Input.action_release(key)
		Input.action_release("move_down")
		Input.action_release("heavy_attack")
		var descending := p.attack_def != null and p.attack_def.plunge and p.height < high and not p.has_super_armor()
		if sample[0] == 20:
			_check(p.vz <= -AttackDef.LAND_SPEED and is_equal_approx(p.attack_time, 0.0) and openings.is_empty(),
				"AXE DIVE: the apex input reverses vertical speed before the strike clock starts")
		var drift := p.global_position.x
		var touched := await _until(func() -> bool: return not p.is_airborne(), 8)
		var foot := p.global_position
		await _step(1)
		_check(descending and touched and heights == [0.0] and openings == [foot] and foot.y == start.y
			and (foot.x - start.x) * sample[2] > 0 and (sample[0] != 20 or foot.x < drift),
			"AXE DIVE: jump frame %d keeps horizontal travel, locks depth and opens at the actual landing point" % sample[0])
		_check(p.attack_def != null and is_equal_approx(p.attack_def.duration * sample[1], style.air_heavy.duration),
			"AXE DIVE: recovery respects the speed at takeoff (%s)" % sample[1])
		await _step(16)
		_check(hits == [target] and target.hp < target.max_hp and target.state == Entity.State.DOWN
			and side.hp == side.max_hp and heights.size() == 1 and p.special == 0.0 and p.mp == mp,
			"AXE DIVE: one knockdown in range, no lane leak, extra Will or MP cost at frame %d" % sample[0])
	p.reset(start)
	await _tap("jump")
	await _tap("attack")
	_check(p.attack_def == p.air_slash and not p.air_slash.plunge, "AXE DIVE: jump plus normal attack still uses the air slash")
	for stop: String in ["hurt", "locked", "death", "room"]:
		p.reset(start)
		openings.clear()
		await _tap("jump")
		await _step(17)
		await _tap("heavy_attack")
		var diving := p.is_airborne() and p.attack_def != null and p.attack_def.plunge
		match stop:
			"hurt":
				var tap := AttackDef.make({"damage": 1, "stun": 0.2, "hitstop": 0.0})
				p.take_hit(target, Hitbox.new(target, tap))
			"locked":
				p.input_locked = true
				await _step(1)
				p.input_locked = false
			"death":
				p.die()
			"room":
				_dungeon(main).jump_to(Vector2i.RIGHT)
				_pacify(main)
		await _step(14)
		_check(diving and openings.is_empty() and p.attack_def == null, "AXE DIVE: %s cancels pending contact" % stop)
	await _drop(main)
	Game.new_class = "archer"
	main = await _spawn_main()
	_pacify(main)
	p = _player(main)
	await _tap("jump")
	await _tap("heavy_attack")
	_check(p.is_airborne() and p.attack_def == null, "AXE DIVE: an archer cannot fire a ground heavy in the air")
	await _drop(main)
	# 只舍弃配错的一套，别的职业不受牵连。
	var rows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var base: Dictionary = rows.basic.styles.warrioress.air_heavy
	for bad: Dictionary in [{"from": 0.04}, {"shot": {"speed": 1100, "range": 390}}]:
		rows.basic.styles.warrioress.air_heavy = base.merged(bad, true)
		SkillDB._reset()
		SkillDB._parse(rows)
		_check(not SkillDB.errors.is_empty() and not SkillDB._styles.has("warrioress") and SkillDB._styles.has("archer"),
			"AXE DIVE: reject delayed or ranged landing contact without breaking other styles")
	SkillDB._reset()
	SkillDB.ensure_loaded()
