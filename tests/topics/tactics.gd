extends "res://tests/harness.gd"
## 难度战术只影响敌方决策。把招的属性、站位、时钟固定，追击和出招走实际的物理帧。

func _enemy(main: Node2D, id: String, x: float, y: float, rank: int) -> Monster:
	var m := _spawn_monster(main, id, Vector2(x, y))
	m.ai_enabled = true
	m.arena = _room(main).arena
	var d := GameData.DifficultyDef.new()
	d.tactics = {"first": [0.1, 0.1], "recovery": 1.4 if rank == 0 else 0.9, "limit": 1 if rank == 0 else 2,
		"gap": 0.35, "team": rank > 1, "orders": rank == 3}
	m.difficulty = d
	return m

func _test_tactics() -> void:
	var main := await _spawn_main()
	await _clear_field(main)
	var player := _player(main)
	player.reset(_at(main, Vector2(410, 440)))
	player.facing = 1
	var a := _enemy(main, "slime", 550, 440, 0)
	var b := _enemy(main, "slime", 275, 440, 0)
	await _step(4)
	_check(a.state != Entity.State.ATTACK and b.state != Entity.State.ATTACK and not a.uses_posts() and not b.uses_flank(),
		"TACTICS: normal waits before attacking without taking posts or flanking")
	await _step(4)
	_check(a.state == Entity.State.ATTACK and b.state != Entity.State.ATTACK and is_equal_approx(a._cooldown, a.attack_cooldown * 1.4 + a.attack_def.duration) and is_equal_approx(a.attack_def.duration, a.attack.duration + 0.28),
		"TACTICS: one opening on normal, added lead outside the recovery multiplier")
	a.queue_free()
	await _step(3)
	_check(b.state == Entity.State.ATTACK, "TACTICS: removing an attacker immediately frees the opening")

	await _clear_field(main)
	a = _enemy(main, "slime", 550, 440, 1)
	b = _enemy(main, "slime", 275, 440, 1)
	await _step(8)
	_check(a.state == Entity.State.ATTACK and b.state != Entity.State.ATTACK and not b.uses_posts(),
		"TACTICS: even with two openings, equal impact times must be staggered")
	var shot := AttackDef.make({"kind": AttackDef.Kind.SHOT, "active_from": a.attack.active_from, "shot_speed": 500.0, "box": Rect2(0, 5, 20, 200)})
	b.global_position = player.global_position - Vector2(430, 0)
	_check(b.tactics.permit(player, shot) and not b.tactics.permit(player, b.attack),
		"TACTICS: projectile travel separates impacts that simultaneous melee would stack")

	await _clear_field(main)
	a = _enemy(main, "slime", 661, 440, 2)
	await _step(10)
	_check(a.tactics._rush_dir < 0.0 and a.velocity == Vector2.ZERO, "TACTICS: a vanguard telegraphs its short rush")
	var start := a.global_position
	player.global_position.y += 125.0
	await _step(43)
	_check(start.x - a.global_position.x > 120.0 and absf(start.y - a.global_position.y) < 8.0 and a.state != Entity.State.ATTACK and not a.tactics.ready(),
		"TACTICS: changing depth dodges the committed rush and leaves a punish window")
	player.global_position.y -= 125.0

	await _clear_field(main)
	var rear := _enemy(main, "spore_slime", 573, 440, 2)
	await _step(12)
	_check(rear.velocity == Vector2.ZERO and not rear.uses_posts(), "TACTICS: a threatened shooter reacts before taking its single retreat")
	start = rear.global_position
	await _step(34)
	_check(rear.global_position.x > start.x + 60.0 and absf(start.y - rear.global_position.y) > 35.0,
		"TACTICS: a threatened shooter retreats diagonally while facing the player")
	player.global_position = rear.global_position - Vector2(108.0, 0.0)
	start = rear.global_position
	await _step(24)
	_check(start.distance_to(rear.global_position) < 31.0 and rear.state != Entity.State.ATTACK,
		"TACTICS: chasing the retreat catches the shooter while it rearms")

	await _clear_field(main)
	player.reset(_at(main, Vector2(410, 440)))
	a = _enemy(main, "slime", 754, 440, 2)
	rear = _enemy(main, "spore_slime", 830, 440, 2)
	rear._cooldown = 2.0
	await _step(16)
	_check(rear.tactics._guard == a and rear.velocity.x > 0.0 and a.velocity.x < 0.0, "TACTICS: melee presses forward as the shooter moves behind it")
	a.hurt_timer = 0.4
	a._enter_state(Entity.State.HURT)
	await _step(2)
	_check(rear.tactics._guard == null and rear.tactics._uncovered > rear._clock + 1.0, "TACTICS: disabling the guard leaves the back line exposed")

	await _clear_field(main)
	a = _enemy(main, "slime", 827, 440, 3)
	b = _enemy(main, "slime", 851, 510, 3)
	var leader := _enemy(main, "ogre", 909, 440, 3)
	leader.rank = Monster.Rank.ELITE
	await _step(11)
	_check(leader.tactics._links.size() == 2 and not a.tactics.ready() and not b.tactics.ready(),
		"TACTICS: the king elite marks two allies before releasing a coordinated attack")
	a.queue_free()
	await _step(3)
	_check(leader.state == Entity.State.HURT and leader.hurt_timer > 1.35 and b.tactics._commander == null and leader.tactics._broken_until > leader._clock + 1.35,
		"TACTICS: breaking one link interrupts the order and staggers the leader")
	await _clear_field(main)
	a = _enemy(main, "slime", 760, 440, 3)
	b = _enemy(main, "slime", 865, 475, 3)
	leader = _enemy(main, "ogre", 920, 440, 3)
	leader.rank = Monster.Rank.ELITE
	await _step(82)
	_check(leader.tactics._links.is_empty() and leader.tactics._order_ready > leader._clock + 11.0 and a.tactics.ready() and not b.tactics.ready(),
		"TACTICS: completing a king order releases one ally at a time and locks the next order")
	await _clear_field(main)
	player.reset(_at(main, Vector2(410, 440)))
	b = _enemy(main, "ogre", 970, 540, 2)
	a = _enemy(main, "slime", 680, 440, 2)
	await _step(11)
	_check(b._post != Monster.ON_ROW and a._post == Monster.ON_ROW and a.tactics._rush_dir < 0.0,
		"TACTICS: the nearer fighter gets the direct approach even when the rear guard spawned first")
	await _clear_field(main)
	player.reset(_at(main, Vector2(410, 440)))
	a = _enemy(main, "slime", 920, 440, 2)
	a.ai_enabled = false
	var heavy := AttackDef.make({"damage": 6, "down": 0.4, "launch": 300.0})
	var caught := player.apply_ailment({"kind": "root", "time": 0.12}, a)
	await _step(15)
	var blocked := not a.tactics.permit(player, heavy) and not player.apply_ailment({"kind": "stun", "time": 0.5}, a)
	var lost := player.take_hit(a, Hitbox.new(a, heavy))
	_check(caught and not player.is_rooted() and blocked and lost > 0 and not player.is_airborne() and not player.is_disabled(),
		"TACTICS: the next control hit still deals damage but cannot launch, stun or knock the player down")
	await _step(50)
	_check(a.tactics.permit(player, heavy) and player.apply_ailment({"kind": "root", "time": 0.12}, a),
		"TACTICS: control works again after the 0.8 second grace period")
	await _drop(main)
