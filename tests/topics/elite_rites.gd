extends "res://tests/harness.gd"
## 真实怪物、物理帧与战斗结算。去掉房内杂物和初始等待，按正常攻击时钟验证判断与落点。
func _duel(main: Node2D, key: String, at: Vector2, id := "ogre") -> Monster:
	var field: BattleSpace = main.get_node("Battle")
	field.clear_environment(_room(main).arena)
	for b in field.obstacles:
		b.queue_free()
	await _clear_breakables(main)
	await _clear_field(main)
	var hero := _player(main)
	hero.reset(_at(main,at))
	hero.accuracy = 100
	var m := _spawn_monster(main,id,Vector2(762,465))
	m.arena = _room(main).arena
	m.rank = Monster.Rank.ELITE
	m.difficulty = WorldDB.difficulty(1)
	m.ai_enabled = true
	m.accuracy = 100
	m.tactics.specialty = key
	m.tactics.observe(hero,2.0)
	return m

func _punch(p: Entity, m: Monster) -> void:
	var hit := AttackDef.make({"damage":2, "knockback":0.0, "stun":0.36, "hitstop":0.0})
	m.take_hit(p,Hitbox.new(p,hit))

func _test_elite_hunt() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var at := Vector2(314,472)
	var m := await _duel(main,"thorn",at,"snare_vine")
	await _step(6)
	var rite := m.tactics.rite
	_check(is_instance_valid(rite) and m.is_casting() and not m.has_super_armor() and m.casting_skill() != null and rite.warnings().size() == 1, "HUNT: a stationary elite shows one interruptible marker and a named cast")
	var origin := p.global_position
	p.global_position.x += 171
	await _step(26)
	_check(is_instance_valid(rite) and rite.warnings().size() == 2 and rite._shapes[0].offset + rite.global_position == origin and rite._shapes[1].offset + rite.global_position == p.global_position, "HUNT: successive marks lock distinct positions without tracking")
	p.global_position.y -= 104
	await _step(24)
	_check(is_instance_valid(rite) and rite.warnings().size() == 3 and p.hp == p.max_hp, "HUNT: the third point is sampled before the first impact")
	p.global_position = origin + Vector2(0,-110)
	await _step(20)
	_check(is_instance_valid(rite) and rite._next == 1 and rite.warnings().size() == 2 and p.hp == p.max_hp, "HUNT: an early sidestep evades the original point")
	p.global_position = origin + Vector2(171,0)
	await _step(26)
	_check(p.hp < p.max_hp and rite != null and rite._next == 2, "HUNT: returning to the second point catches its delayed pulse")
	m = await _duel(main,"storm",at)
	await _step(73)
	var hp := p.hp
	await _step(53)
	_check(hp < p.max_hp and p.hp == hp, "HUNT: three overlapping markers never damage a player three times")
	m = await _duel(main,"storm",at)
	await _step(43)
	_punch(p,m)
	await _step(42)
	_check(m.tactics.rite == null and p.hp == p.max_hp and m.tactics.rite_ready > m._clock, "HUNT: a stagger cancels pending strikes without resetting the cooldown")
	await _drop(main)

func _test_elite_split() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var at := Vector2(402,460)
	for action: String in ["stay","out","back","jump"]:
		var m := await _duel(main,"kiln",at)
		await _step(7)
		var rite := m.tactics.rite
		_check(is_instance_valid(rite) and rite.warnings().size() == 1 and m.has_super_armor(), "SPLIT: the first lane is announced with cast armor")
		_punch(p,m)
		await _step(47)
		if action == "jump":
			Input.action_press("jump")
			await _step(2)
			Input.action_release("jump")
		elif action != "stay":
			p.global_position.y += 112
		await _step(21)
		_check((p.hp < p.max_hp) == (action == "stay") and is_instance_valid(rite) and rite._next == 1 and rite.warnings().size() == 2, "SPLIT: the center hits only grounded players, then both edges light up (%s)" % action)
		var hp := p.hp
		if action == "back" or action == "jump":
			p.global_position = _at(main,at)
		await _step(58)
		_check((p.hp < hp) == (action == "out"), "SPLIT: return to center or jump, do not wait on the flank (%s)" % action)
	var edge := await _duel(main,"sand",Vector2(212,465))
	p.global_position.y = p.arena.ground_rect().position.y + 9
	await _step(7)
	var rite_at_edge := edge.tactics.rite
	var clipped := is_instance_valid(rite_at_edge) and rite_at_edge._shapes.size() == 2
	if clipped:
		for area in rite_at_edge._shapes:
			clipped = clipped and p.arena.ground_rect().encloses(area.world_rect(rite_at_edge.global_position,1))
	_check(clipped, "SPLIT: clip every mark to the room and omit an unreachable flank at the top wall")
	await _drop(main)

func _test_elite_halo() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["inner","outer","far","edge"]:
		var m := await _duel(main,"chime",Vector2(416,465))
		await _step(37)
		_check(m.is_casting() and m.has_super_armor(), "HALO: the windup cannot be interrupted by a stray arrow")
		if route == "inner":
			p.global_position = m.global_position + Vector2(78,27)
		elif route == "far":
			p.global_position.x -= 240
		elif route == "edge":
			p.global_position = m.global_position - Vector2(154,0)
		await _step(59)
		var solved := route in ["inner","edge"]
		_check((p.hp < p.max_hp) == (route == "outer"), "HALO: only the annulus is dangerous (%s)" % route)
		_check((m.state == Entity.State.HURT and m.hurt_timer > 1.2 and not m.tactics.ready()) == solved, "HALO: stepping inside earns a punish window, fleeing does not (%s)" % route)
	var center := await _duel(main,"rime",Vector2(705,465))
	_check(not center.tactics.try_special(p), "HALO: no automatic stagger if the player is already at the center")
	await _drop(main)

func _test_elite_chain() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for action: String in ["break","stay","interrupt","evade"]:
		var m := await _duel(main,"soul",Vector2(503,465))
		m.hp = 47
		await _step(22)
		_check(m.is_casting() and not m.has_super_armor() and p.hp == p.max_hp, "TETHER: a vulnerable channel gives time to sever the link")
		match action:
			"break":
				p.global_position.x -= 181
				await _step(3)
				_check(m.tactics.rite == null and m.hurt_timer > 1.2, "TETHER: crossing the perimeter breaks the link immediately")
			"interrupt": _punch(p,m)
			"evade": m.accuracy = -500
		var hp := m.hp
		await _step(84)
		_check((p.hp < p.max_hp) == (action == "stay"), "TETHER: a miss, interruption or escape removes all damage (%s)" % action)
		_check(m.hp == hp + (6 if action == "stay" else 0), "TETHER: heal only from a real hit and cap recovery at six percent (%s)" % action)
	await _drop(main)

func _test_elite_lifecycle() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for reason: String in ["death","disabled","clear"]:
		var m := await _duel(main,"storm",Vector2(341,450))
		await _step(34)
		_check(is_instance_valid(m.tactics.rite), "RITE: marker active before removal")
		match reason:
			"death": m.die()
			"disabled": m.ai_enabled = false
			"clear": p.input_locked = true
		await _step(46)
		_check(m.tactics.rite == null and p.hp == p.max_hp, "RITE: a cancelled room or defeated caster cannot leave harmful markers (%s)" % reason)
		p.input_locked = false
	var a := await _duel(main,"storm",Vector2(312,460))
	var b := _spawn_monster(main,"ogre",Vector2(901,451))
	b.arena = a.arena
	b.rank = Monster.Rank.ELITE
	b.difficulty = a.difficulty
	b.ai_enabled = true
	b.tactics.specialty = "kiln"
	# 两个落点相差 0.06 秒。仅在副本里缩小出手间隔，排除普通错峰对精英互斥的干扰。
	b.tactics.rules = b.tactics.rules.duplicate()
	b.tactics.rules.gap = 0.01
	b.tactics.observe(p,2.0)
	await _step(8)
	_check(is_instance_valid(a.tactics.rite) and b.tactics.rite == null, "RITE: two elites cannot layer opening techniques")
	var first := a.cast_left()
	a.apply_hitstop(0.25)
	await _step(9)
	_check(is_equal_approx(first,a.cast_left()) and is_instance_valid(a.tactics.rite) and is_equal_approx(-first,a.tactics.rite._time), "RITE: hitstop freezes warning and attack together")
	_check(is_instance_valid(a.tactics.rite) and a.tactics.rite.conflicts(first + 0.84,0.35) and not a.tactics.rite.conflicts(first + 1.9,0.35), "RITE: other attackers must respect the last pulse as well as the first")
	var captain := await _duel(main,"storm",Vector2(314,470))
	captain.difficulty = WorldDB.difficulty(3)
	captain.tactics.specialty = "storm"
	captain.tactics.observe(p,2.0)
	for x in [650,860]:
		var escort := _spawn_monster(main,"slime",Vector2(x,455))
		escort.arena = captain.arena
		escort.ai_enabled = true
		escort.difficulty = captain.difficulty
		escort.tactics.observe(p,2.0)
	await _step(8)
	_check(captain.tactics._links.size() == 2 and captain.tactics.rite == null, "RITE: a King captain orders its squad before using its regional move")
	await _drop(main)
