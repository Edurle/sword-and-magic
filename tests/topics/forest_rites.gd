extends "res://tests/harness.gd"
## 森林首领用真实怪物和攻击时钟。单屏对照只清掉其他怪物和障碍，房间测试再检查地牢与名单。

func _fight(main: Node2D, id: String, stage := 2, grade := 1) -> Monster:
	var field: BattleSpace = main.get_node("Battle")
	field.clear_environment(_room(main).arena)
	for ob in field.obstacles:
		ob.queue_free()
	await _clear_breakables(main)
	await _clear_field(main)
	var p := _player(main)
	p.reset(_at(main,Vector2(391,451)))
	p.accuracy = 100
	p.facing = 1
	var m := _spawn_monster(main,id,Vector2(741,457))
	m.rank = Monster.Rank.BOSS
	m.arena = p.arena
	m.difficulty = WorldDB.difficulty(grade)
	m.tactics.boss_phase = 0
	m.hp = roundi(m.max_hp * (1.1 - stage * 0.30))
	m.accuracy = 100
	m.ai_enabled = true
	m.tactics.observe(p,2.0)
	await _step(9)
	return m

func _broken(m: Monster) -> bool:
	return m.tactics.rite == null and m.state == Entity.State.HURT and m.hurt_timer > 0.0

func _test_forest_vines() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["dodge","stop","stay"]:
		var m := await _fight(main,"strangler")
		var cue := m.tactics.rite as ForestRite
		var origin := p.global_position
		_check(is_instance_valid(cue) and cue.phase == 2 and cue.warnings().size() == 1, "VINES: one telegraph per beat")
		if route != "stay":
			p.global_position.y += 104
		await _step(91)
		var first := p.hp
		_check((first < p.max_hp) == (route == "stay"), "VINES: first band is stationary")
		_check(is_instance_valid(cue) and cue._next == 1 and cue.warnings()[0].meets_circle(cue.global_position,1,p.global_position,0.0), "VINES: sample the next lane at impact")
		if route == "dodge":
			p.global_position = origin
		await _step(64)
		_check((p.hp < first) == (route == "stop") and _broken(m) == (route == "dodge"), "VINES: do not stop after one lane change, one hit at most")
	await _drop(main)

func _test_forest_jaws() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["front","behind","run","mirror"]:
		var m := await _fight(main,"crimson_jaw")
		var cue := m.tactics.rite as ForestRite
		if route == "behind":
			p.global_position = m.global_position + Vector2(120,0)
		elif route != "front":
			p.global_position.x = m.global_position.x + 407
		await _step(108)
		_check((p.hp < p.max_hp) == (route == "front"), "JAWS: only the front is dangerous")
		_check(_broken(m) == (route == "behind"), "JAWS: close flank counters, escaping far away does not")
		if route == "mirror":
			_check(is_instance_valid(cue) and cue.side == 1, "JAWS: turn toward the other side on beat two")
			await _step(68)
			_check(p.hp < p.max_hp, "JAWS: second snap covers the opposite side")
	await _drop(main)

func _test_forest_gust() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["jump","once","out","stay"]:
		var m := await _fight(main,"longcry")
		if route == "out":
			p.global_position.x += 655
		await _step(66)
		if route in ["jump","once","out"]:
			p.jump()
		await _step(30)
		_check((p.hp < p.max_hp) == (route == "stay"), "GUST: a low sweep passes below a jump")
		await _step(46)
		if route in ["jump","out"]:
			p.jump()
		await _step(27)
		_check((p.hp == p.max_hp) == (route in ["jump","out"]), "GUST: the second gust needs a second jump")
		_check(_broken(m) == (route == "jump"), "GUST: a perfect jump sequence earns the counter")
	await _drop(main)

func _test_forest_blades() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"steelrender",3)
	var cue := m.tactics.rite as ForestRite
	_check(is_instance_valid(cue) and cue.warnings().size() == 2 and m.is_casting(), "BLADES: a crossed threat, one windup")
	var strike := AttackDef.make({"damage":2, "active_from":0.0, "active_to":0.08, "box":Rect2(0,0,522,345), "hitstop":0.0})
	var field := AttackDef.make({"kind":AttackDef.Kind.FIELD, "damage":1})
	m.battle.hit_landed.emit(p,m,Hitbox.new(p,field),1)
	m.battle.hit_landed.emit(p,m,Hitbox.new(p,strike),0)
	_check(is_instance_valid(cue) and cue.cleared == 0, "BLADES: field ticks and zero damage do not count")
	for i in 2:
		var hit := await _land_hit(main,p,m,strike)
		_check(hit != null and is_instance_valid(cue) and cue.cleared == i + 1 and m.is_casting(), "BLADES: direct contact removes one notch")
	await _land_hit(main,p,m,strike)
	_check(_broken(m) and p.hp == p.max_hp, "BLADES: three direct attacks break the last bar guard")
	for route: String in ["inside","cross","diagonal"]:
		m = await _fight(main,"steelrender",1)
		if route != "inside":
			p.global_position.x += 210
			if route == "diagonal":
				p.global_position.y += 110
		await _step(126)
		_check((p.hp == p.max_hp) == (route == "diagonal"), "BLADES: leave both arms to avoid the cross without attacking")
	await _drop(main)

func _test_forest_prism() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["turn","once","look"]:
		var m := await _fight(main,"prism_sting")
		var cue := m.tactics.rite as ForestRite
		_check(is_instance_valid(cue) and not cue.turned(), "PRISM: first crystal faces the player")
		if route != "look":
			p.facing = -1
		await _step(112)
		_check((p.hp < p.max_hp) == (route == "look"), "PRISM: only facing away avoids the flash at the same spot")
		_check(is_instance_valid(cue) and cue.marks[0].offset.x < cue.focus.x, "PRISM: the light changes sides")
		if route == "turn":
			p.facing = 1
		await _step(72)
		_check(_broken(m) == (route == "turn") and (p.hp == p.max_hp) == (route == "turn"), "PRISM: turn again for the second flash")
	await _drop(main)

func _test_forest_song() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"sunken_song",3)
	var cue := m.tactics.rite as ForestRite
	await _step(21)
	_check(is_instance_valid(cue) and cue.quiet > 0.33 and not _broken(m), "SONG: wait for a continuous quiet window")
	p.global_position.x += 59
	await _step(15)
	_check(is_instance_valid(cue) and cue.quiet < 0.30, "SONG: movement resets the meter")
	p.start_attack(AttackDef.make({"duration":0.36,"active_to":0.0}))
	await _step(14)
	_check(is_instance_valid(cue) and cue.quiet == 0.0, "SONG: attacking in place is not silence")
	await _step(70)
	_check(_broken(m) and p.hp == p.max_hp, "SONG: cease attacking and hold still to interrupt")
	m = await _fight(main,"sunken_song",1)
	for i in 14:
		p.global_position.x += 32 if i % 2 == 0 else -32
		await _step(10)
	_check(p.hp < p.max_hp and not _broken(m), "SONG: a restless player is caught at the end")
	await _drop(main)

func _test_forest_buds() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"coilroot",3)
	var cue := m.tactics.rite as ForestRite
	var ok := is_instance_valid(cue) and cue.marks.size() == 3
	_check(ok, "BUDS: three sprouts on open ground")
	if ok:
		var points := cue.marks
		_check(points[0].offset.distance_to(points[2].offset) >= 100, "BUDS: never stack the first and last point")
		p.global_position = cue.global_position + points[1].offset
		await _step(3)
		_check(cue.cleared == 0, "BUDS: the wrong order does not count")
		p.jump()
		p.global_position = cue.global_position + points[0].offset
		await _step(11)
		_check(cue.cleared == 0, "BUDS: cannot activate from above")
		await _step(38)
		for i in [1,2]:
			p.global_position = cue.global_position + points[i].offset
			await _step(3)
		_check(_broken(m) and p.hp == p.max_hp, "BUDS: complete the illuminated path to break the cast")
	m = await _fight(main,"coilroot",1)
	await _step(129)
	_check(p.hp < p.max_hp and not _broken(m), "BUDS: an unfinished path erupts")
	m = await _fight(main,"coilroot",3)
	var wall := Obstacle.new()
	_room(main).world.add_child(wall)
	wall.size = Vector2(40,80)
	wall.global_position = p.global_position + Vector2(84,-38)
	cue = m.tactics.rite
	cue.marks.clear()
	cue._seed_path()
	var accessible := cue.marks.size() > 0
	var at := p.global_position
	for pad in cue.marks:
		var to := cue.global_position + pad.offset
		var path := p.footprint_at(at).merge(p.footprint_at(to))
		accessible = accessible and not path.intersects(wall.footprint()) and p.arena.ground_rect().encloses(path)
		at = to
	_check(accessible, "BUDS: every segment clears the wall and keeps the full footprint inside")
	await _drop(main)

func _test_forest_mire() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["return","last","dry","stay"]:
		var m := await _fight(main,"mud_king")
		var cue := m.tactics.rite as ForestRite
		var start := p.global_position
		if route != "stay":
			p.global_position.x += 211
		await _step(94)
		_check(is_instance_valid(cue) and cue.marks.size() == 1 and cue.marks[0].offset + cue.global_position == start, "MIRE: the first impact stays at the original position")
		var hp := p.hp
		if route != "stay":
			p.global_position.x += 211
		await _step(63)
		_check(is_instance_valid(cue) and cue.flood() and cue.warnings().size() == 3 and cue.following(), "MIRE: two old prints become islands before the flood")
		if route == "return" or route == "stay":
			p.global_position = start
		elif route == "last":
			p.global_position.x = start.x + 211
		await _step(90)
		_check((p.hp < hp) == (route == "dry"), "MIRE: only unprotected ground takes the wave, no double damage")
		_check(_broken(m) == (route in ["return","last"]), "MIRE: after dodging both eruptions either island is valid")
	await _drop(main)

func _test_forest_phases() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"strangler",1,0)
	var first := m.cast_left()
	var cue := m.tactics.rite as ForestRite
	_check(is_instance_valid(cue) and cue.phase == 1 and first > 1.60, "FOREST: extra time on Normal")
	m.apply_hitstop(0.25)
	m.hp = roundi(m.max_hp * 0.2)
	await _step(10)
	_check(is_instance_valid(cue) and cue.phase == 1 and is_equal_approx(first,-cue._time), "FOREST: hitstop pauses the tell and a burst cannot swap the move mid-cast")
	m.cancel_attack()
	m._enter_state(Entity.State.IDLE)
	m._cooldown = 0.0
	_check(m.tactics.try_special(p) and m.tactics.boss_phase == 3, "FOREST: a burst can skip straight to the last bar")
	cue = m.tactics.rite
	_check(is_instance_valid(cue) and cue.conflicts(m.cast_left() + 2.42,0.20), "FOREST: guards account for the last beat as well as the first")
	m.hp = m.max_hp
	m.cancel_attack()
	m._enter_state(Entity.State.IDLE)
	m._cooldown = 0.0
	_check(not m.tactics.try_special(p) and MonsterRite.stage_of(m) == 3, "FOREST: no cooldown bypass or phase rewind on healing")
	# 同伴恰好先预约了追根的末拍。必须让出整招，清掉未入树的节点，下次可以重试。
	var guard := _spawn_monster(main,"slime",Vector2(1010,470))
	guard.arena = p.arena
	guard.difficulty = m.difficulty
	guard.ai_enabled = true
	guard.tactics.observe(p,2.0)
	# 隔离普通难度的并发数量限制，仅令末拍时间发生冲突。
	m.tactics.rules = m.tactics.rules.duplicate()
	m.tactics.rules.limit = 2
	guard.tactics._impact = guard._clock + 1.84 + 2.42
	m.tactics.rite_ready = 0.0
	for i in 3:
		_check(not m.tactics.try_special(p) and m.tactics.rite == null and m.tactics.rite_ready == 0.0, "FOREST: respect a reserved beat without entering cooldown")
	guard.tactics._impact = -INF
	_check(m.tactics.try_special(p) and m.tactics.rite != null, "FOREST: a deferred attack can retry cleanly")
	for action: String in ["dead","clear","disable"]:
		m = await _fight(main,"mud_king",3,3)
		cue = m.tactics.rite
		await _step(26)
		match action:
			"dead": m.die()
			"clear": p.input_locked = true
			"disable": m.ai_enabled = false
		await _step(80)
		_check(not is_instance_valid(cue) and p.hp == p.max_hp, "FOREST: remove all pending attacks on " + action)
		p.input_locked = false
	await _drop(main)

## 真实刷怪表和房间构建，不替换名单。固定起点、放开首领的 AI，再验证正式 HUD。
func _test_forest_rooms() -> void:
	var main := await _spawn()
	var game := _game(main)
	var p := game.player
	p.level = CharacterDB.max_level()
	for region in WorldDB.areas():
		for d in region.dungeons:
			game.cleared[d.id] = 1
	var ids := ["forest_trail","bloomway","elder_canopy","thunder_ruins","crystal_roots","still_lake","root_labyrinth","poison_marsh"]
	for i in ids.size():
		var dungeon := WorldDB.dungeon(ids[i])
		var layout := DungeonLayout.generate(dungeon.room_count,dungeon.grid_size,171+i,dungeon.elite_rooms,dungeon.event_rooms)
		var entered := game.enter_dungeon(dungeon,layout,WorldDB.difficulty(i % 4))
		if not entered:
			_check(false, "FOREST: enter " + ids[i])
			continue
		await _step(3)
		_dungeon(main).jump_to(layout.boss_cell)
		_pacify(main)
		var room := _room(main)
		var m := room.monsters[0]
		var assigned := m.rank == Monster.Rank.BOSS and m.tactics.boss_phase == 0
		for member in room.monsters:
			if member != m:
				assigned = assigned and member.tactics.boss_phase < 0
		_check(assigned, "FOREST: only the boss has phase logic in " + ids[i])
		for child in room.world.get_children():
			if child is Obstacle:
				child.position = Vector2(-1900,-1900)
		m.reset(room.center + Vector2(172,0))
		m.hp = roundi(0.48 * m.max_hp)
		p.reset(room.center - Vector2(172,0))
		_dungeon(main).focus_on(room.center)
		await _step(4)
		m.ai_enabled = true
		m.tactics.observe(p,2.0)
		await _step(8)
		var cue := m.tactics.rite as ForestRite
		var bar: CastBar = main.get_node("HUD").cast_bar()
		_check(is_instance_valid(cue) and cue.kind == i and cue.phase == 2 and cue.def.damage == m.attack.damage and bar.caster == m, "FOREST: named regional move with room-scaled damage in " + ids[i])
		if i == 0:
			p.global_position.y += 122
			await _step(111)
			_check(bar.notice and bar.caster == m, "FOREST HUD: second beat has its own progress")
			p.global_position.y -= 122
			await _step(70)
			_check(bar.notice and bar.caster == m and bar.color == MonsterRite.MINT and _broken(m), "FOREST HUD: successful dodge shows the counter timer")
		game.enter_town()
		await _step(3)
	await _drop(main)
