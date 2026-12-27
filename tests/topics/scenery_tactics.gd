extends "res://tests/harness.gd"
## 目标、敌人、机关都在真实战场。只缩短首次索敌等待，不改技能模板与机关时钟。
func _scene(main: Node2D, at: Vector2) -> void:
	var field: BattleSpace = main.get_node("Battle")
	field.clear_environment(_room(main).arena)
	for b in field.obstacles:
		b.queue_free()
	await _clear_breakables(main)
	await _clear_field(main)
	_player(main).reset(_at(main, at))

func _actor(main: Node2D, id: String, at: Vector2, grade: int) -> Monster:
	var m := _spawn_monster(main, id, at)
	m.arena = _room(main).arena
	m.difficulty = WorldDB.difficulty(grade)
	m.ai_enabled = true
	m.tactics.observe(_player(main), 2.0)
	return m

func _burn(field: BattleSpace, kind: String) -> EnvironmentTrap:
	for t in field.traps:
		if t is EnvironmentTrap and t.def.environment == kind and not t.is_queued_for_deletion():
			return t
	return null

func _test_monster_ram() -> void:
	var main := await _spawn_main()
	var field: BattleSpace = main.get_node("Battle")
	var p := _player(main)
	var point := _at(main, Vector2(740, 454))
	for grade in 4:
		await _scene(main, Vector2(614,454))
		var wall := _spawn_breakable(main, "weak_wall", point)
		var brute := _actor(main, "ogre", Vector2(340,454), grade)
		var start := brute.global_position
		var hp := brute.hp
		var broken := p.quests.count("break:weak_wall")
		await _step(5)
		_check(brute.tactics._ram_end.is_finite() == (grade > 0), "RAM: only the three environmental difficulties opt into wall charges")
		if grade == 0:
			continue
		var mark := brute.tactics._ram_end
		p.global_position = point + Vector2(130,130)
		await _step(31)
		_check(brute.tactics._ram_end == mark and brute.global_position == start and is_instance_valid(wall), "RAM: the full warning stays at the wall after the player leaves")
		await _step(19)
		_check(brute.global_position.x > start.x + 70 and brute.global_position.y == start.y and is_instance_valid(wall), "RAM: moves on the announced lane before contact")
		await _step(14)
		_check(not is_instance_valid(wall) and brute.state == Entity.State.HURT and brute.hp == hp and _burn(field,"rubble") != null and p.quests.count("break:weak_wall") == broken, "RAM: real collision shatters the wall, staggers the attacker and never awards a player break")
		await _step(39)
		_check(brute.hp < hp and p.hp == p.max_hp and not brute.tactics.ready(), "RAM: the attacker takes the collapse while the sidestepping hero has a punish window")
	await _scene(main, Vector2(614,454))
	var intact := _spawn_breakable(main, "ice_pillar", point)
	var light := _actor(main, "slime", Vector2(340,454), 2)
	await _step(5)
	_check(not light.tactics._ram_end.is_finite(), "RAM: ordinary melee cannot ram a pillar")
	light.queue_free()
	await _step(1)
	var heavy := _actor(main, "ogre", Vector2(340,454), 2)
	# 木箱离冲锋者也超过最小起跑距离，不能靠距离过近排除。
	var crate := _spawn_breakable(main, "crate", point - Vector2(170,0))
	_check(not heavy.tactics._start_ram(p), "RAM: a closer solid object blocks the charge")
	crate.queue_free()
	await _step(3)
	_check(heavy.tactics._ram_end.is_finite(), "RAM: an ice pillar becomes a valid target when the lane clears")
	heavy.hurt_timer = 1.6
	heavy._enter_state(Entity.State.HURT)
	await _step(74)
	_check(not heavy.tactics._ram_end.is_finite() and is_instance_valid(intact) and intact.left == 2, "RAM: interrupting the tell prevents remote breakage")
	await _scene(main, Vector2(614,454))
	var gone := _spawn_breakable(main, "weak_wall", point)
	heavy = _actor(main, "ogre", Vector2(340,454), 2)
	await _step(12)
	var end := heavy.tactics._ram_end
	gone.disarmed = true
	gone.take_hit(p, 3)
	await _step(66)
	_check(end.is_finite() and heavy.global_position.distance_to(end) < 2 and _burn(field,"rubble") == null, "RAM: taking the wall away never extends a committed charge")
	await _drop(main)

func _test_barrel_aim() -> void:
	var main := await _spawn_main()
	var field: BattleSpace = main.get_node("Battle")
	var p := _player(main)
	var point := _at(main, Vector2(760,515))
	var origin := Vector2(245,402)
	for grade in 4:
		await _scene(main, Vector2(885,515))
		var barrel := _spawn_breakable(main, "blast_barrel", point)
		var rear := _actor(main,"backliner", origin, grade)
		var cast := rear.skills[0].cast_time
		var quest := p.quests.count("break:blast_barrel")
		await _step(4)
		var plan := rear.tactics.shot
		_check((plan != null) == (grade >= 2), "AIM: proactive targeting starts on Master")
		if grade < 2:
			continue
		var path := rear.tactics.warning_paths()
		_check(plan != null and plan.target == barrel and path.size() == 1 and (rear.global_position + path[0]).distance_to(point) < 1 and rear.skills[0].cast_time == cast, "AIM: aim at the actual off-lane barrel without mutating the skill")
		var peer := _actor(main,"backliner", origin + Vector2(3,15), grade)
		_check(SceneryShot.choose(peer,p) == null, "AIM: a second shooter cannot reserve a marked barrel")
		peer.queue_free()
		p.global_position = _at(main,Vector2(940,394))
		await _step(34)
		_check(rear.tactics.warning_paths() == path and field.hazards.is_empty(), "AIM: player movement cannot redirect the pre-release warning")
		await _step(20)
		var flown := false
		for h in field.hazards:
			if h is Projectile and h.scenery == plan:
				flown = h.global_position.y > rear.global_position.y and absf((h.global_position - rear.global_position).cross(path[0].normalized())) < 1.0
		_check(flown and is_instance_valid(barrel), "AIM: real projectile follows the preview and the fuse waits for contact")
		await _step(28)
		var blast := _burn(field,"blast")
		_check(not is_instance_valid(barrel) and blast != null and blast.state == Trap.State.WARN and field.hazards.is_empty() and p.quests.count("break:blast_barrel") == quest, "AIM: contact consumes the shot and starts one full fuse with no player quest credit")
		await _step(52)
		_check(p.hp == p.max_hp, "AIM: leaving the marked explosion is safe")
	await _scene(main,Vector2(870,510))
	var marked := _spawn_breakable(main, "blast_barrel", point)
	var shooter := _actor(main,"backliner",origin,2)
	var box := _spawn_breakable(main,"crate",_at(main,Vector2(505,458)))
	_check(SceneryShot.choose(shooter,p) == null, "AIM: no special shot through a solid crate")
	box.queue_free()
	await _step(4)
	shooter.cancel_attack()
	shooter.hurt_timer = 1.5
	shooter._enter_state(Entity.State.HURT)
	await _step(88)
	_check(is_instance_valid(marked) and shooter.tactics.shot == null and field.hazards.is_empty(), "AIM: an interrupted windup never releases a shot")
	await _scene(main,Vector2(870,510))
	var prop := _spawn_breakable(main, "blast_barrel", point)
	shooter = _actor(main,"backliner",origin,2)
	shooter._skill_cooldowns[0] = 1.0
	_check(SceneryShot.choose(shooter,p) == null, "AIM: hazard targeting honors the original skill cooldown")
	shooter._skill_cooldowns[0] = 0.0
	await _step(10)
	field.clear_environment(p.arena)
	await _step(85)
	_check(is_instance_valid(prop) and field.traps.is_empty() and field.hazards.is_empty(), "AIM: disarming on clear invalidates a locked shot")
	await _drop(main)

func _test_monster_oil() -> void:
	var main := await _spawn_main()
	var field: BattleSpace = main.get_node("Battle")
	var p := _player(main)
	var point := _at(main, Vector2(545,490))
	for spilled in [false,true]:
		await _scene(main, Vector2(424,490))
		var barrel := _spawn_breakable(main,"oil_barrel",point)
		if spilled:
			barrel.take_hit(p)
			await _step(1)
		var neutral := _actor(main,"backliner",Vector2(1040,400),2)
		_check(SceneryShot.choose(neutral,p) == null, "OIL AI: ordinary archers cannot light fuel")
		neutral.queue_free()
		await _step(1)
		var fire := _actor(main,"ember_slime",Vector2(1040,400),2)
		await _step(5)
		var plan := fire.tactics.shot
		_check(plan != null and plan.fuel and plan.point == point and fire.facing == -1 and (plan.target is EnvironmentTrap) == spilled, "OIL AI: a fire caster targets sealed or spilled oil to its left")
		p.global_position = _at(main,Vector2(319,409))
		await _step(41)
		_check(_burn(field,"burn") == null, "OIL AI: no ignition during the warning")
		await _step(34)
		var oil := _burn(field,"burn")
		_check(oil != null and oil.state == Trap.State.WARN and not is_instance_valid(barrel) and _burn(field,"oil") == null, "OIL AI: fire contact lights the oil only once and leaves time to escape")
		await _step(48)
		_check(is_instance_valid(oil) and oil.state == Trap.State.FIRE and p.hp == p.max_hp, "OIL AI: the fire stays at the baited position")
	# 固定触油的那一帧，让脚底与判定框完全重合，验证先点火、后判人的次序。
	await _scene(main, Vector2(545,490))
	_spawn_breakable(main,"oil_barrel",point).take_hit(p)
	await _step(1)
	var caster := _actor(main,"ember_slime",Vector2(1040,400),2)
	caster.accuracy = 100
	await _step(54)
	var bolt: Projectile
	for h in field.hazards:
		if h is Projectile and h.scenery != null:
			bolt = h
	if bolt != null:
		bolt.global_position = point
		field._resolve(bolt.hitboxes,p.arena,false)
	_check(bolt != null and bolt.is_queued_for_deletion() and _burn(field,"burn") != null and p.hp == p.max_hp, "OIL AI: contact with the selected slick consumes the bolt before a simultaneous body hit")
	await _drop(main)

func _test_intercept() -> void:
	var main := await _spawn_main()
	var field: BattleSpace = main.get_node("Battle")
	var p := _player(main)
	var point := _at(main, Vector2(760,515))
	await _scene(main,Vector2(885,515))
	var barrel := _spawn_breakable(main, "blast_barrel", point)
	var archer := _actor(main,"backliner",Vector2(245,402),2)
	archer.accuracy = 100
	await _step(6)
	_check(archer.tactics.shot != null, "INTERCEPT: archer begins by aiming at the barrel")
	p.global_position = archer.global_position.lerp(point,0.48)
	var hp := p.hp
	await _step(83)
	_check(p.hp < hp and is_instance_valid(barrel) and field.hazards.is_empty() and _burn(field,"blast") == null, "INTERCEPT: a body on the diagonal consumes the nonpiercing shot before the fuse")
	await _scene(main,Vector2(885,515))
	barrel = _spawn_breakable(main, "blast_barrel", point)
	archer = _actor(main,"backliner",Vector2(245,402),2)
	var far := _spawn_breakable(main,"blast_barrel",point + Vector2(98,0))
	far.disarmed = true
	await _step(54)
	_check(field.hazards.size() == 1, "INTERCEPT: a locked shot remains in flight")
	barrel.take_hit(p)
	await _step(34)
	_check(field.hazards.is_empty() and is_instance_valid(far) and p.hp == p.max_hp and field.traps.size() == 1, "INTERCEPT: losing the target in flight never retargets, pierces or double-triggers")
	await _scene(main,Vector2(885,515))
	barrel = _spawn_breakable(main,"blast_barrel",point)
	archer = _actor(main,"backliner",Vector2(245,402),3)
	p.global_position = _at(main,Vector2(1060,410))
	_check(SceneryShot.choose(archer,p) == null, "INTERCEPT: do not waste a shot when no enemy stands inside the blast radius")
	p.global_position = point
	barrel.arena = null
	_check(SceneryShot.choose(archer,p) == null, "INTERCEPT: a nearby prop in another arena is never selected")
	barrel.arena = p.arena
	archer.global_position = point - Vector2(130,0)
	_check(SceneryShot.choose(archer,p) == null, "INTERCEPT: do not deliberately ignite a barrel next to the shooter")
	await _drop(main)
