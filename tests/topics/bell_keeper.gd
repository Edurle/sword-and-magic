extends "res://tests/harness.gd"
## 单屏场地用真实守钟者的怪物定义，锁定时刻前后移动玩家。最后一组由正式回廊生成首领和护卫。

func _duel(main: Node2D, hp: int, grade := 1, start := Vector2(330,455)) -> Monster:
	var field: BattleSpace = main.get_node("Battle")
	field.clear_environment(_room(main).arena)
	for ob in field.obstacles:
		ob.queue_free()
	await _clear_breakables(main)
	await _clear_field(main)
	var p := _player(main)
	p.reset(_at(main,start))
	var m := _spawn_monster(main,"ogre_boss",Vector2(821,470))
	m.arena = p.arena
	m.rank = Monster.Rank.BOSS
	m.difficulty = WorldDB.difficulty(grade)
	m.tactics.boss_phase = 0
	m.ai_enabled = true
	m.accuracy = 100
	m.hp = hp
	m.tactics.observe(p,2.0)
	return m

func _test_bell_phases() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _duel(main,320)
	await _step(10)
	var hammer := m.tactics.rite as BellKeeper
	_check(is_instance_valid(hammer) and hammer.phase == 1 and not hammer.locked and hammer.warnings().size() == 1 and m.has_super_armor(), "BELL: the first bar teaches one armored hammer without a lock")
	p.global_position.x += 137
	m.hp = 181
	await _step(42)
	_check(is_instance_valid(hammer) and hammer.locked and hammer.phase == 1 and hammer.global_position + hammer.warnings()[0].offset == p.global_position, "BELL: follow feet until red, no mid-cast phase switch")
	p.global_position.y += 127
	await _step(60)
	_check(is_instance_valid(hammer) and p.hp == p.max_hp and hammer.warnings().is_empty(), "BELL: a sidestep after lock evades the hammer and there is no echo")
	await _step(55)
	_check(m.tactics.rite == null and m._cooldown > 0.0, "BELL: phase switch respects attack recovery")
	m._cooldown = 0.0
	await _step(6)
	_check(m.tactics.boss_phase == 2 and is_instance_valid(m.tactics.rite), "BELL: a new bar takes priority over the previous special cooldown")
	m.cancel_attack()
	m._enter_state(Entity.State.IDLE)
	m._cooldown = 0.0
	_check(not m.tactics.try_special(p), "BELL: this phase still has a cooldown after interruption")
	m.hp = 83
	_check(m.tactics.try_special(p) and m.tactics.boss_phase == 3, "BELL: low health can start the last toll")
	m.cancel_attack()
	m._enter_state(Entity.State.IDLE)
	m._cooldown = 0.0
	m.tactics.rite_ready = 0.0
	m.hp = m.max_hp
	_check(m.tactics.try_special(p) and m.tactics.boss_phase == 3, "BELL: healing does not rewind the encounter")
	var normal := await _duel(main,150,0)
	await _step(6)
	var easy := normal.cast_total()
	var king := await _duel(main,150,3)
	await _step(6)
	_check(easy > king.cast_total() and king.cast_total() > 2.3, "BELL: extra time on Normal and a readable windup on King")
	await _drop(main)

func _test_bell_lock() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for hp: int in [184,70]:
		var m := await _duel(main,hp)
		await _step(20)
		var cue := m.tactics.rite as BellKeeper
		var valid := is_instance_valid(cue) and cue.warnings().size() == 2
		_check(valid, "LOCK: show both the hammer and the copper lock")
		if not valid:
			continue
		var spot := cue.global_position + cue.lock_point
		_check(spot.distance_to(p.global_position) > 155.0 and m.arena.ground_rect().encloses(p.footprint_at(spot)), "LOCK: reachable but not already underfoot")
		p.global_position = spot
		await _step(80)
		_check(cue.locked and cue.primed and cue.warnings()[0].offset == cue.lock_point, "LOCK: latch the copper lock at the end of the tracking window")
		p.global_position.y += 128
		await _step(60)
		_check(cue.following() and cue.primed and m.state == Entity.State.ATTACK and p.hp == p.max_hp, "LOCK: delayed break, first hit is avoidable and does not disarm the echo")
		p.global_position = spot
		await _step(52)
		_check(m.tactics.rite == null and p.hp == p.max_hp and m.state == Entity.State.HURT and m.hurt_timer > 2.84 and m.hurt_timer <= 3.0, "LOCK: the seal absorbs the echo and starts a three second punish")
		await _step(84)
		_check(p.hp == p.max_hp and not m.tactics.ready() and m.hurt_timer > 1.4, "LOCK: no final wave after a successful break")
		await _step(98)
		_check(m.state == Entity.State.ATTACK and m.attack_def != null and m.tactics.rite == null, "LOCK: ordinary attacks resume after the stagger")
	var edge := await _duel(main,180,1,Vector2(648,470))
	await _step(6)
	var side := edge.tactics.rite as BellKeeper
	_check(is_instance_valid(side) and (side.global_position + side.lock_point).x < p.global_position.x, "LOCK: avoid placing the plate under the keeper")
	# 第一处起点的左边放不下脚底，第二处够宽。两处向右都有墙。
	for x: int in [330,423]:
		var blocked := await _duel(main,180,1,Vector2(x,455))
		var wall := Obstacle.new()
		wall.size = Vector2(45,88)
		_room(main).world.add_child(wall)
		wall.global_position = p.global_position + Vector2(85,-42)
		await _step(6)
		var alt := blocked.tactics.rite as BellKeeper
		var expected := Vector2(0,114) if x == 330 else Vector2(-212,0)
		_check(is_instance_valid(alt) and alt.global_position + alt.lock_point == p.global_position + expected, "LOCK: a full footprint fits along the route to the lock")
	await _drop(main)

func _test_bell_wave() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for action: String in ["stay","early","return","out","jump","far"]:
		var m := await _duel(main,81)
		var origin := p.global_position
		await _step(100)
		var cue := m.tactics.rite as BellKeeper
		_check(is_instance_valid(cue) and cue.locked and not cue.primed and cue.phase == 3, "TOLL: one burst can skip straight to phase three")
		if action != "stay":
			p.global_position.x += 230
		await _step(62)
		var after := p.hp
		_check((after < p.max_hp) == (action == "stay"), "TOLL: only standing in the red mark takes the hammer (%s)" % action)
		if action == "early":
			p.global_position = origin
		await _step(53)
		_check((p.hp < after) == (action == "early") and is_instance_valid(cue) and cue._next == 2 and cue.warnings().size() == 1, "TOLL: echo punishes an early return, one hit per cast (%s)" % action)
		if action == "return":
			p.global_position = origin
		elif action == "far":
			p.global_position.x = origin.x + 680
		elif action == "stay":
			p.global_position.x += 230
		after = p.hp
		await _step(47)
		if action == "jump":
			Input.action_press("jump")
			await _step(2)
			Input.action_release("jump")
		await _step(29)
		_check((p.hp < after) == (action == "out") and m.state != Entity.State.HURT, "TOLL: jump, step inside or flee, but do not wait on the ring (%s)" % action)
	await _drop(main)

func _test_bell_cleanup() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for why: String in ["death","clear","disable","cancel"]:
		var m := await _duel(main,80)
		await _step(66)
		var cue := m.tactics.rite as BellKeeper
		var left := m.cast_left()
		m.apply_hitstop(0.24)
		var at := p.global_position
		p.global_position.x += 36.0
		await _step(10)
		_check(is_instance_valid(cue) and not cue.locked and is_equal_approx(-cue._time,left) and cue.global_position + cue.warnings()[0].offset == at, "BELL: hitstop freezes the marker")
		_check(is_instance_valid(cue) and cue.conflicts(left + 2.2,0.34) and not cue.conflicts(left + 2.8,0.34), "BELL: reserve the late shockwave when guards choose an attack")
		match why:
			"death": m.die()
			"clear": p.input_locked = true
			"disable": m.ai_enabled = false
			"cancel":
				m.cancel_attack()
				m._enter_state(Entity.State.IDLE)
		await _step(116)
		_check(not is_instance_valid(cue) and (not is_instance_valid(m) or m.tactics.rite == null) and p.hp == p.max_hp, "BELL: no orphaned strikes after " + why)
		p.input_locked = false
	await _drop(main)

func _test_bell_room() -> void:
	var main := await _spawn()
	var game := _game(main)
	var path: Array[Vector2i] = [Vector2i.ZERO, Vector2i.RIGHT, Vector2i(2,0)]
	game.player.level = CharacterDB.max_level()
	game.cleared = {"tower_summit":1, "chainway":1}
	var layout := DungeonLayout.from_cells(path,path[0],path[2])
	layout.room(path[2]).lineup = ["ogre_boss","slime","slime"]
	layout.rng_seed = 170
	for id: String in ["chainway","echo_gorge"]:
		if not game.enter_dungeon(WorldDB.dungeon(id), layout, WorldDB.difficulty(1)):
			_check(false, "BELL: enter " + id)
			break
		await _step(3)
		_dungeon(main).jump_to(path[2])
		_pacify(main)
		var room := _room(main)
		var m := room.monsters[0]
		_check(m.rank == Monster.Rank.BOSS and m.tactics.boss_phase == 0 and (id in SkyRite.TRIALS) == (id == "chainway") and room.monsters[1].tactics.boss_phase < 0, "BELL: Echo Gorge and Chainway have separate boss encounters and no guard owns either")
		if id != "echo_gorge":
			game.enter_town()
			await _step(3)
			continue
		for child in room.world.get_children():
			if child is Obstacle:
				child.position = Vector2(-1900,-1900)
		var p := game.player
		p.reset(room.to_global(Vector2(350,455)))
		m.reset(room.to_global(Vector2(820,470)))
		m.hp = roundi(m.max_hp * 0.5)
		await _step(4)
		m.ai_enabled = true
		m.tactics.observe(p,2.0)
		await _step(20)
		var bar: CastBar = main.get_node("HUD").cast_bar()
		var cue := m.tactics.rite as BellKeeper
		_check(is_instance_valid(cue) and bar.caster == m and bar.armored and not bar.notice, "BELL HUD: named cast in the real boss room")
		if not is_instance_valid(cue):
			continue
		p.global_position = cue.global_position + cue.lock_point
		await _step(80)
		p.global_position.y += 118
		await _step(62)
		_check(bar.caster == m and bar.notice and bar.skill == I18n.t("Echo · Lock cracking") and not bar.armored, "BELL HUD: echo prompt after cast bar")
		await _step(58)
		_check(bar.caster == m and bar.notice and bar.progress > 0.8 and bar.skill == I18n.t("Lock broken · Counter now"), "BELL HUD: visible punish timer even with a compact tag")
		p.start_attack(AttackDef.make({"cast_time":0.34, "duration":0.1}))
		await _step(6)
		_check(bar.caster == p and not bar.notice, "BELL HUD: a player cast takes priority")
		await _step(31)
		_check(bar.caster == m and bar.notice and bar.progress < 0.8, "BELL HUD: punish timer resumes at the real time left")
		m.die()
		await _step(5)
		_check(not bar.notice and room.live_monster_count() == 0, "BELL: killing the boss also clears guards and the prompt")
	await _drop(main)

func _test_bell_scenery() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _duel(main,82,1,Vector2(508,465))
	var at := p.global_position
	await _step(100)
	p.global_position.y += 111
	var crate := _spawn_breakable(main,"crate",at + Vector2(120,0))
	var bell := _spawn_breakable(main,"chain_bell",at - Vector2(120,0))
	var chest := _spawn_breakable(main,"old_chest",at)
	var far := _spawn_breakable(main,"barrel",at - Vector2(289,0))
	await _step(58)
	var hanging := false
	for trap in m.battle.traps:
		if trap.arena == m.arena and trap.def.environment == "bell":
			hanging = true
	_check(not is_instance_valid(crate) and not is_instance_valid(bell) and hanging, "HAMMER: the physical blow smashes a sturdy crate and drops a hanging bell")
	_check(is_instance_valid(chest) and chest.left == 2 and is_instance_valid(far), "HAMMER: treasure and out-of-range containers are safe")
	var late := _spawn_breakable(main,"barrel",at + Vector2(100,0))
	await _step(138)
	_check(is_instance_valid(late) and is_instance_valid(far), "HAMMER: echo and wave do not strike props again")
	await _drop(main)
