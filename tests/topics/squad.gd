extends "res://tests/harness.gd"
## 同一场地，按真实难度、技能、战术和物理帧运行；只跳过入场第一击的随机等待。
func _place(main: Node2D, here := Vector2(315,436)) -> void:
	var field: BattleSpace = main.get_node("Battle")
	field.clear_environment(_room(main).arena)
	for b in field.obstacles:
		b.queue_free()
	await _clear_breakables(main)
	await _clear_field(main)
	var hero := _player(main)
	hero.reset(_at(main, here))
	hero.accuracy = 100
	hero.facing = 1

func _add(main: Node2D, id: String, at: Vector2, grade := 2) -> Monster:
	var m := _spawn_monster(main, id, at)
	m.arena = _room(main).arena
	m.difficulty = WorldDB.difficulty(grade)
	m.ai_enabled = true
	m.accuracy = 100
	m.tactics.observe(_player(main), 2.0)
	return m

func _bolt(p: Entity, at: Vector2, strength := 0) -> Projectile:
	var bullet := AttackDef.make({"kind":AttackDef.Kind.SHOT, "box":Rect2(0,10,62,74), "pierce":true, "damage":3, "stun":0.12, "shot_speed":960.0, "range":1050.0, "poise":strength})
	var arrow := Projectile.launch(p.get_parent(),p.arena,p,bullet)
	arrow.global_position = at
	return arrow

func _test_guard_screen() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var field: BattleSpace = main.get_node("Battle")
	for grade in 4:
		await _place(main)
		var archer := _add(main,"backliner",Vector2(945,436),grade)
		var guard := _add(main,"mirage_slime",Vector2(652,436),grade)
		await _step(4)
		var team := guard.tactics.squad
		_check((team != null and team.partner == archer) == (grade >= 2), "SCREEN: a shield answers aimed shots only on the two team difficulties")
		if grade < 2:
			continue
		var peer := _add(main,"blade_slime",Vector2(605,478),grade)
		await _step(3)
		_check(archer.tactics.squad.claimed and not peer.tactics.squad.engaged(), "SCREEN: one shooter calls just one partner")
		peer.queue_free()
		await _step(1)
		var hp := guard.hp
		var start := guard.global_position
		var off := _bolt(p,start - Vector2(46,127))
		field._resolve(off.hitboxes,p.arena,false)
		_check(not off.is_queued_for_deletion() and team.engaged(), "SCREEN: an arrow on a different depth misses the shield")
		off.vanish()
		var arrow := _bolt(p,start - Vector2(46,0))
		field._resolve(arrow.hitboxes,p.arena,false)
		_check(arrow.is_queued_for_deletion() and guard.hp == hp and not team.engaged() and team._shatter > guard._clock, "SCREEN: one frontal projectile, even piercing, is spent on the shield without a body hit")
		var follow := _bolt(p,start - Vector2(46,0))
		field._resolve(follow.hitboxes,p.arena,false)
		_check(guard.hp < hp and not follow.is_queued_for_deletion(), "SCREEN: the next arrow penetrates during the recovery")
	for rear in [true,false]:
		await _place(main)
		_add(main,"backliner",Vector2(945,436))
		var guard := _add(main,"blade_slime",Vector2(642,436))
		await _step(4)
		var hp := guard.hp
		_check(guard.tactics.squad.engaged(), "SCREEN: a coil scout defends its archer")
		p.facing = -1 if rear else 1
		var bolt := _bolt(p,guard.global_position - Vector2(p.facing * 42,0),0 if rear else 2)
		field._resolve(bolt.hitboxes,p.arena,false)
		_check(guard.hp < hp, "SCREEN: a returning back shot or a two-poise shot bypasses the guard")
	await _place(main)
	var ally := _add(main,"backliner",Vector2(945,436))
	var front := _add(main,"mirage_slime",Vector2(652,436))
	await _step(5)
	ally.hurt_timer = 1.0
	ally.cancel_attack()
	ally._enter_state(Entity.State.HURT)
	await _step(2)
	_check(not front.tactics.squad.engaged(), "SCREEN: interrupting the shooter also removes the guard")
	await _place(main)
	front = _add(main,"mirage_slime",Vector2(652,436))
	ally = _add(main,"backliner",Vector2(945,436))
	await _step(4)
	_check(front.tactics.squad.partner == ally, "SCREEN: updating the guard first does not preempt the paired move")
	ally.queue_free()
	await _step(3)
	_check(not front.tactics.squad.engaged(), "SCREEN: removing a partner invalidates cover without leaving a stale reference")
	await _place(main)
	_add(main,"backliner",Vector2(945,436))
	front = _add(main,"mirage_slime",Vector2(652,436))
	await _step(5)
	p.global_position = _at(main,Vector2(760,436))
	await _step(2)
	_check(not front.tactics.squad.engaged() and front.tactics._recover > front._clock + 0.45 and front.state != Entity.State.ATTACK, "SCREEN: crossing behind opens the line and leaves the guard recovering")
	await _drop(main)

func _test_squad_rescue() -> void:
	var main := await _spawn_main()
	var field: BattleSpace = main.get_node("Battle")
	var healed: Array = []
	field.entity_healed.connect(func(m, n, src): healed.append([m,n,src]))
	for grade in 4:
		await _place(main)
		var priest := _add(main,"bark_cantor",Vector2(836,462),grade)
		# 高比例者的绝对血量更少，防止按剩余点数排序也能通过。
		var high := _add(main,"slime",Vector2(764,420),grade)
		var low := _add(main,"ogre",Vector2(680,500),grade)
		high.hp = roundi(high.max_hp * 0.35)
		low.hp = 21
		for m in [high,low]:
			m._cooldown = 4.0
			m.move_speed = 0
		await _step(4)
		var group := priest.tactics.squad
		_check((group != null and group.patient == low and priest.is_casting()) == (grade >= 2), "RESCUE: the chant selects the lowest health ratio on team difficulties")
		if grade < 2:
			continue
		var other := _add(main,"hex_slime",Vector2(889,433),grade)
		await _step(51)
		_check(low.hp == 21 and other.tactics.squad.chant == null, "RESCUE: a single interruptible channel with no early heal")
		other.queue_free()
		await _step(15)
		_check(low.hp == 41 and low.tactics.squad.rescued and not healed.is_empty() and healed.back() == [low,20,priest], "RESCUE: one fifth max HP once, attributed to the caster")
		low.hp = 9
		high.hp = high.max_hp
		await _step(28)
		priest._cooldown = 0
		group._rest = 0.0
		_check(not group.try_rescue(), "RESCUE: even when the medic is ready a patient cannot be healed twice")
	for mode in ["break","drag","dead","room"]:
		await _place(main)
		var priest := _add(main,"hex_slime",Vector2(846,431))
		var weak := _add(main,"ogre",Vector2(681,455))
		weak.hp = 25
		var count := healed.size()
		await _step(14)
		_check(priest.is_casting() and priest.tactics.squad.patient == weak, "RESCUE: lanterns begin a visible rescue")
		match mode:
			"break":
				var hit := _bolt(_player(main),priest.global_position - Vector2(33,0))
				field._resolve(hit.hitboxes,priest.arena,false)
			"drag": weak.global_position = _at(main,Vector2(205,535))
			"dead": weak.queue_free()
			"room": weak.arena = null
		await _step(63)
		_check(healed.size() == count and priest.tactics.squad.chant == null and (not is_instance_valid(weak) or not weak.tactics.squad.rescued), "RESCUE: no heal, retarget or charge spent on interruption, removal or a lost link (%s)" % mode)
	await _place(main)
	var medic := _add(main,"bark_cantor",Vector2(848,431))
	var boss := _add(main,"ogre",Vector2(681,455))
	boss.rank = Monster.Rank.BOSS
	boss.hp = 20
	medic.hp = 1
	_check(not medic.tactics.squad.try_rescue(), "RESCUE: bosses and the caster are not eligible")
	boss.rank = Monster.Rank.NORMAL
	boss.hp = 41
	_check(not medic.tactics.squad.try_rescue(), "RESCUE: above forty percent health no rescue is offered")
	boss.hp = 40
	_check(medic.tactics.squad.try_rescue(), "RESCUE: the forty percent boundary is included")
	await _drop(main)

func _test_side_strike() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for exit: String in ["marked","free","break","opposite"]:
		var reverse := exit == "opposite"
		await _place(main,Vector2(942 if reverse else 315,436))
		var heavy: Monster
		if reverse:
			heavy = _add(main,"ogre",Vector2(570,438))
		var archer := _add(main,"backliner",Vector2(310 if reverse else 945,436))
		if not reverse:
			heavy = _add(main,"ogre",Vector2(685,438))
		var start := heavy.global_position
		var team := heavy.tactics.squad
		await _step(5)
		var mark := team._mark
		var hp := p.hp
		_check(team.partner == archer and mark.y > p.global_position.y + 90 and heavy.global_position == start, "FLANK: a heavy telegraphs a different lane before physically moving")
		_check(heavy.tactics._impact - heavy._clock > archer.tactics._impact - archer._clock + 0.34, "FLANK: melee follows the arrow with the difficulty gap")
		p.global_position.y += -112.0 if exit == "free" else 114.0
		if exit == "break":
			archer.cancel_attack()
			archer.hurt_timer = 1.6
			archer._enter_state(Entity.State.HURT)
			await _step(2)
			_check(not team.engaged() and heavy.tactics._impact < 0.0, "FLANK: breaking the archer releases the reserved attack")
			continue
		await _step(54)
		_check(team._mark == mark and heavy.global_position != start and p.hp == hp, "FLANK: changing depth cannot turn the heavy or cause an early hit")
		await _step(54)
		_check((p.hp < hp) == (exit != "free") and heavy.global_position.distance_to(mark) < 9, "FLANK: only the marked lane takes a real melee hit, in either facing")
	await _place(main)
	_add(main,"backliner",Vector2(945,436))
	var brute := _add(main,"ogre",Vector2(685,438))
	_spawn_breakable(main,"crate",_at(main,Vector2(510,550)))
	_spawn_breakable(main,"crate",_at(main,Vector2(510,322)))
	await _step(5)
	_check(not brute.tactics.squad.engaged(), "FLANK: with both landing points blocked, the pair never starts")
	await _place(main)
	_add(main,"backliner",Vector2(945,436))
	brute = _add(main,"ogre",Vector2(685,438))
	await _step(6)
	var landing := brute.tactics.squad._mark
	_spawn_breakable(main,"crate",landing)
	p.global_position.y = landing.y
	await _step(94)
	_check(not brute.tactics.squad.engaged() and brute.global_position.distance_to(landing) > 10 and p.hp == p.max_hp and brute.tactics._recover > brute._clock, "FLANK: a late obstruction prevents the telegraphed attack from firing remotely")
	await _drop(main)

func _test_tell_flank() -> void:
	var main := await _spawn_main()
	await _place(main)
	var p := _player(main)
	var shooter := _add(main,"backliner",Vector2(945,436))
	var m := _add(main,"ogre",Vector2(685,438))
	m.attack.threat = "break"
	await _step(6)
	var squad := m.tactics.squad
	var cue: ThreatCue = main.get_node("HUD")._threat_cue
	cue.sync(p,p.battle)
	_check(squad.flank() != null and cue.rows.any(func(row: Dictionary) -> bool: return row.text == "Flank lane"), "TELLS: preview flank before approach")
	p.global_position.y = squad._mark.y
	cue.sync(p,p.battle)
	_check(cue.rows.any(func(row: Dictionary) -> bool: return row.text == "Break · Evade" and row.aimed), "TELLS: blocked escape route warns of a real guard break")
	var left := squad.flank_left()
	var started := await _until(func() -> bool: return m.state == Entity.State.ATTACK,110)
	_check(started and squad.flank() != null and squad.flank_left() < left and squad.flank_origin() == m.global_position, "TELLS: hand off approach to actual swing")
	m.apply_hitstop(0.20)
	left = squad.flank_left()
	await _step(5)
	_check(left > 0.0 and is_equal_approx(left,squad.flank_left()), "TELLS: flank keeps time during hitstop")
	m.cancel_attack()
	_check(squad.flank() == null and is_instance_valid(shooter), "TELLS: cancelled swing clears before next frame")
	await _drop(main)
