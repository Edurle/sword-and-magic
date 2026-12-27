extends "res://tests/harness.gd"
## 用真实地牢的战场逐帧推进落钟、燃油、碎冰与击退。容器本身不提供攻击命中。
func _live(field: BattleSpace, kind: String) -> EnvironmentTrap:
	for t in field.traps:
		if t is EnvironmentTrap and t.def.environment == kind and not t.is_queued_for_deletion():
			return t
	return null

func _test_falling_bell() -> void:
	var main := await _spawn_main()
	await _clear_field(main)
	await _clear_breakables(main)
	var p := _player(main)
	var field: BattleSpace = main.get_node("Battle")
	var at := _at(main, Vector2(560, 456))
	var bell := _spawn_breakable(main, "chain_bell", at)
	var barrel := _spawn_breakable(main, "oil_barrel", at + Vector2(138, 0))
	var target := _spawn_monster(main, "slime", Vector2(560,456))
	target.max_hp = 500
	target.hp = 500
	p.global_position = at - Vector2(144, 0)
	p.facing = 1
	_check(not field.obstacles.has(bell) and field.breakables.has(bell), "BELL: the hanging chain accepts attacks without blocking feet")
	p.start_attack(_smash_def(0.05, 0.1, [], 128))
	await _step(13)
	var bell_hit := _live(field, "bell")
	_check(not is_instance_valid(bell) and bell_hit != null and bell_hit.state == Trap.State.WARN and is_instance_valid(barrel), "BELL: a short strike cuts only the chain, leaving the barrel intact")
	if bell_hit == null:
		await _drop(main)
		return
	var hp := p.hp
	p.global_position = at
	p.height = 140
	_check(bell_hit._touches(p), "BELL: a jump directly under the bell is still exposed")
	p.height = 0
	p.global_position = at - Vector2(317, 0)
	var before := target.hp
	await _step(39)
	_check(is_instance_valid(barrel) and target.hp == before and bell_hit.state == Trap.State.WARN, "BELL: no early shock or ignition during the fall")
	await _step(9)
	var burn := _live(field, "burn")
	_check(target.hp == before - 120 and target.is_airborne() and p.hp == hp, "BELL: leaving the ring avoids the launch while a normal enemy takes 24%")
	_check(not is_instance_valid(barrel) and burn != null and burn.state == Trap.State.WARN and _live(field, "oil") == null, "BELL: the impact spills and ignites fresh oil with its own fuse")
	if burn != null:
		await _step(42)
		_check(burn.state == Trap.State.WARN and target.hp == before - 120, "BELL: the secondary warning lasts its full delay")
		await _step(6)
		_check(burn.state == Trap.State.FIRE and target.hp < before - 120, "BELL: oil only burns after the second warning")
	field.clear_environment(p.arena)
	await _step(1)
	_spawn_breakable(main, "oil_barrel", at).take_hit(p)
	_spawn_breakable(main, "chain_bell", at + Vector2(138, 0)).take_hit(p)
	await _step(57)
	_check(_live(field, "oil") == null and _live(field, "burn") != null, "BELL: reversing the order also ignites pre-spilled oil")
	field.clear_environment(p.arena)
	await _step(1)
	_spawn_breakable(main, "chain_bell", at).take_hit(p)
	var live := _spawn_breakable(main, "blast_barrel", at + Vector2(138, 0))
	await _step(19)
	field.clear_environment(p.arena)
	await _step(60)
	_check(field.traps.is_empty() and is_instance_valid(live) and live.disarmed, "BELL: a clear cancels the fall and disarms the barrel")
	await _drop(main)

func _test_break_walls() -> void:
	var main := await _spawn_main()
	await _clear_field(main)
	await _clear_breakables(main)
	var p := _player(main)
	var field: BattleSpace = main.get_node("Battle")
	var at := _at(main, Vector2(720,456))
	var wall := _spawn_breakable(main, "weak_wall", at)
	var jar := _spawn_breakable(main, "poison_jar", at + Vector2(138,0))
	var enemy := _spawn_monster(main, "slime", Vector2(550,456))
	enemy.max_hp = 1000
	enemy.hp = 1000
	var contact := at - Vector2((wall.size.x + enemy.footprint.x) * 0.5 + 1, 0)
	enemy.global_position = contact
	enemy.velocity.x = 300
	enemy._move(1.0 / 60)
	_check(not wall.is_broken() and field.obstacles.has(wall) and enemy.global_position.x < contact.x + 2, "WALL: walking into the wall stops movement without triggering it")
	p.global_position = at - Vector2((wall.size.x + p.footprint.x) * 0.5 + 1, 0)
	p.knockback.x = 740
	p._move(1.0 / 60)
	_check(wall.left == 3, "WALL: a pushed hero cannot trigger the monster collision")
	p.reset(at - Vector2(340, 0))
	p.facing = 1
	enemy.global_position = contact - Vector2(29,0)
	var heavy := SkillDB.style("warrioress").heavy
	enemy.take_hit(p, Hitbox.new(p, heavy))
	await _step(15)
	var collapse := _live(field, "rubble")
	p.global_position = at
	p.height = 75
	_check(collapse != null and not collapse._touches(p), "WALL: a jumping hero clears the low rubble wave")
	p.height = 0
	p.global_position = at - Vector2(340, 0)
	_check(not is_instance_valid(wall) and field.first_obstacle(Rect2(at - Vector2.ONE, Vector2(2,2))) == null and collapse != null and enemy.knockback.x == 0.0, "WALL: an actual heavy strike sends the enemy through the last gap and breaks a fresh wall")
	var hp := enemy.hp
	_check(is_instance_valid(jar) and _live(field, "poison") == null, "WALL: the adjacent jar waits for falling masonry")
	await _step(34)
	_check(enemy.hp == hp - 180 and not is_instance_valid(jar) and _live(field, "poison") != null, "WALL: the collapse hits the victim and shatters the nearby spore jar")
	field.clear_environment(p.arena)
	await _step(2)
	var prop := _spawn_breakable(main, "weak_wall", at)
	var crate := _spawn_breakable(main, "crate", at)
	p.global_position = at - Vector2(180,0)
	var swing := Hitbox.new(p, heavy)
	field._resolve_breakable(swing, p.arena)
	field._resolve_breakable(swing, p.arena)
	_check(prop.left == 1 and crate.left == 1, "WALL: two poise removes two wall seals once per hitbox, normal crates still take one hit")
	var charged := SkillDB.style("warrioress").axe.blow
	var other := _spawn_breakable(main, "weak_wall", at)
	field._resolve_breakable(Hitbox.new(p, charged), p.arena)
	_check(prop.is_broken() and other.is_broken() and not field.obstacles.has(other), "WALL: charged axe strike breaks a pristine wall and frees its footprint at once")
	await _drop(main)

func _test_ice_reactions() -> void:
	var main := await _spawn_main()
	await _clear_field(main)
	await _clear_breakables(main)
	var p := _player(main)
	var field: BattleSpace = main.get_node("Battle")
	var at := _at(main, Vector2(550,460))
	p.global_position = at - Vector2(146,0)
	p.facing = 1
	var first := _spawn_breakable(main, "ice_pillar", at)
	var second := _spawn_breakable(main, "ice_pillar", at + Vector2(138, 0))
	var third := _spawn_breakable(main, "ice_pillar", at + Vector2(276, 0))
	var hit := _smash_def(0.05,0.1,[],140)
	field._resolve_breakable(Hitbox.new(p, hit), p.arena)
	_check(first.left == 1 and second.left == 2 and field.obstacles.has(first), "ICE: a normal hit cracks the pillar and leaves it solid")
	field._resolve_breakable(Hitbox.new(p, hit), p.arena)
	await _step(37)
	var shard := _live(field, "shards")
	_check(shard != null and shard.state == Trap.State.WARN and is_instance_valid(second), "ICE: a broken pillar warns before reaching its neighbor")
	var hp := p.hp
	p.jump()
	await _step(6)
	_check(p.is_airborne() and p.hp == hp and field.ground_speed(p) == 1 and not is_instance_valid(second), "ICE: jump over the shatter as the second pillar cracks open")
	var stages: Array[int] = []
	for t in field.traps:
		stages.append(t.state)
	_check(stages == [Trap.State.FIRE, Trap.State.WARN], "ICE: two distinct shock timings instead of an instant chain")
	await _step(50)
	p.global_position = at
	_check(is_instance_valid(third) and third.left == 2 and is_equal_approx(field.ground_speed(p), 0.52), "ICE: stop after one secondary shock, overlapping shard beds slow only once")
	await _step(170)
	_check(field.traps.is_empty() and field.ground_speed(p) == 1, "ICE: shard beds expire and release their slow")
	p.global_position = at + Vector2(136,0)
	hit.elements.assign([AttackDef.Element.FIRE])
	field._resolve_breakable(Hitbox.new(p, hit), p.arena)
	_check(is_instance_valid(third) and third.is_broken(), "ICE: a fire strike shatters an intact pillar")
	field.clear_environment(p.arena)
	await _step(1)
	p.reset(at)
	var cooled := [0]
	field.oil_quenched.connect(func(_pos: Vector2) -> void: cooled[0] += 1)
	var cold := _smash_def()
	cold.elements.assign([AttackDef.Element.ICE])
	var frost := Hitbox.new(p, cold)
	var high := _smash_def()
	high.elements.assign([AttackDef.Element.ICE])
	high.box.position.y = 98
	var mixed := _smash_def()
	mixed.elements.assign([AttackDef.Element.FIRE, AttackDef.Element.ICE])
	_spawn_breakable(main, "oil_barrel", at).take_hit(p)
	field._react_oil(Hitbox.new(p, mixed), p.arena)
	_check(_live(field, "oil") != null and _live(field, "burn") == null, "ICE: a mixed hit never lights and quenches the same slick")
	field.clear_environment(p.arena)
	await _step(1)
	for wait in [2, 54]:
		_spawn_breakable(main, "oil_barrel", at).take_hit(p)
		field._react_oil(Hitbox.new(p,hit), p.arena)
		await _step(wait)
		var burn := _live(field, "burn")
		_check(burn != null and burn.state == (Trap.State.WARN if wait == 2 else Trap.State.FIRE), "ICE: a fire attack starts the expected oil phase")
		field._react_oil(Hitbox.new(p, high), p.arena)
		field._react_oil(frost, null)
		_check(_live(field, "burn") != null, "ICE: high strikes and attacks in a different arena leave the fire alone")
		field._resolve([frost], p.arena, false)
		field._react_oil(frost, p.arena)
		await _step(1)
		_check(field.traps.is_empty() and cooled[0] == (1 if wait == 2 else 2), "ICE: the same ground hit extinguishes a fuse or active oil only once")
	var lava := _spawn_trap(main, "lava_pool")
	lava._enter(Trap.State.FIRE)
	_spawn_breakable(main, "oil_barrel", at).take_hit(p)
	_spawn_breakable(main, "ice_pillar", at).take_hit(p, 2)
	await _step(45)
	_check(_live(field, "burn") == null and _live(field, "lava") == lava and cooled[0] == 3, "ICE: a spreading ice shock cools oil but not permanent lava")
	await _drop(main)
