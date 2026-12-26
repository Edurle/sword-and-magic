extends "res://tests/harness.gd"
## 房内的罐子由真人物的判定打碎。检查同一套战斗结算里的受伤、离开、重叠与引燃。
func _test_environment() -> void:
	var main := await _spawn_main()
	await _clear_field(main)
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var arena := _room(main).arena
	var at := _at(main, Vector2(660, 416))
	var counts := [0, 0, 0]
	var pulses: Array[int] = []
	player._regen_carry = -1000.0
	battle.trap_hit.connect(func(who: Entity, _t: Trap, _n: int) -> void:
		counts[0 if who == player else 1] += 1
		if who != player:
			pulses.append(Engine.get_physics_frames()))
	battle.hit_landed.connect(func(_a: Entity, _b: Entity, _h: Hitbox, _n: int) -> void: counts[2] += 1)
	var jar := _spawn_breakable(main, "poison_jar", at)
	player.global_position = at - Vector2(126, 0)
	player.facing = 1
	_check(jar.def.spill != null and not jar.def.blocking and not battle.obstacles.has(jar), "ENV: spore jars are targetable without closing a lane")
	player.start_attack(_smash_def())
	await _step(23)
	_check(not is_instance_valid(jar) and battle.traps.size() == 1, "ENV: a basic strike spills one pool")
	if battle.traps.is_empty():
		await _drop(main)
		return
	var pool := battle.traps[0] as EnvironmentTrap
	var target := _spawn_monster(main, "slime", Vector2(660, 416))
	target.max_hp = 400
	target.hp = 400
	player.global_position = at
	var hp := player.hp
	_check(pool != null and pool.state == Trap.State.WARN and pool.area().get_center() == at and target.hp == 400 and counts == [0, 0, 0],
		"ENV: the warning at the jar center gives time to leave")
	_check(pool.ground().shape == HitArea.Shape.ELLIPSE and not pool.ground().meets_circle(pool.global_position, 1, at + Vector2(125, 51), 1),
		"ENV: the corners outside the ellipse are safe")
	await _step(37)
	_check(pool.state == Trap.State.FIRE and pool._sheet != null and pool._sheet.frame > 0 and target.hp == 380 and player.hp < hp and counts == [1, 1, 0],
		"ENV: the first pulse hurts both sides without a combo or an attack proc")
	_check(target.state != Entity.State.HURT and player.state != Entity.State.HURT, "ENV: a poison tick does not stun")
	player.global_position = at + Vector2(290, 0)
	await _step(185)
	var cadence := pulses.size() == 5
	for i in range(1, pulses.size()):
		cadence = cadence and pulses[i] - pulses[i - 1] == 36
	_check(not is_instance_valid(pool) and battle.traps.is_empty() and counts == [1, 5, 0] and target.hp == 300 and cadence,
		"ENV: leaving stops damage, five pulses 36 frames apart cost a quarter of normal enemy HP")
	player.global_position = at
	var lava := _spawn_trap(main, "lava_pool")
	var poison := _spawn_trap(main, "poison_pool")
	lava._enter(Trap.State.WARN)
	poison._enter(Trap.State.WARN)
	lava._t = lava.def.warn - 0.12
	poison._t = poison.def.warn - 0.12
	await _step(11)
	_check(target.hp == 275 and counts == [2, 6, 0], "ENV: simultaneous pools only land the stronger tick")
	target.rank = Monster.Rank.ELITE
	_check(lava.damage_on(target) == 13, "ENV: elite victims take half the pool damage")
	target.rank = Monster.Rank.NORMAL
	target.hp = 3
	var dead := [0]
	var kills := player.quests.count("kill:slime")
	var xp := player.exp
	var dungeon := _dungeon(main)
	dungeon.cleared.erase(dungeon.cell)
	dungeon.room.monsters.append(target)
	dungeon.room.pack_of.append(-1)
	dungeon.room.arena.doors_locked = true
	battle.entity_died.connect(func(e: Entity) -> void:
		if e == target:
			dead[0] += 1)
	await _step(36)
	_check(dead[0] == 1 and counts[2] == 0 and player.quests.count("kill:slime") == kills + 1 and player.exp > xp
		and dungeon.cleared.has(dungeon.cell) and not arena.doors_locked and battle.traps.is_empty(),
		"ENV: lethal pool credits quest, XP and room clear once, disarms the floor and adds no hits")
	battle.clear_environment(arena)
	await _step(2)
	_spawn_breakable(main, "oil_barrel", at).take_hit(player)
	await _step(2)
	_check(is_equal_approx(battle.ground_speed(player), 0.8), "ENV: oil slows movement on contact")
	player.global_position -= Vector2(329, 0)
	_check(battle.ground_speed(player) == 1.0, "ENV: stepping off oil instantly restores speed")
	var ground := SkillDB.attack(SkillDB.skill("searing_ground"), 1)
	Field.open(arena, player, ground)
	await _step(3)
	_check(battle.traps.size() == 1 and battle.traps[0].def.environment == "oil", "ENV: the physical axe shock does not ignite oil")
	# 同一范围换成火属性，覆盖原本的点燃行为。
	var flame := SkillDB.attack(SkillDB.skill("searing_ground"), 1)
	flame.elements.assign([AttackDef.Element.FIRE])
	Field.open(arena, player, flame)
	await _step(3)
	_check(battle.traps.size() == 1 and battle.traps[0].def.environment == "burn" and battle.traps[0].state == Trap.State.WARN,
		"ENV: fire damage ignites the oil once with a fresh warning")
	battle.clear_environment(arena)
	await _clear_field(main)
	await _step(1)
	var first := _spawn_breakable(main, "blast_barrel", at)
	var oil := _spawn_breakable(main, "oil_barrel", at - Vector2(138, 0))
	var second := _spawn_breakable(main, "blast_barrel", at + Vector2(148, 0))
	var third := _spawn_breakable(main, "blast_barrel", at + Vector2(295, 0))
	var enemy := _spawn_monster(main, "slime", Vector2(660, 416))
	enemy.max_hp = 100
	enemy.hp = 100
	first.take_hit(player)
	await _step(47)
	_check(enemy.hp == 100 and is_instance_valid(second) and is_instance_valid(oil), "ENV: a lit blast barrel keeps its full fuse")
	await _step(10)
	_check(enemy.hp == 70 and enemy.is_airborne() and not is_instance_valid(second) and not is_instance_valid(oil),
		"ENV: explosion launches common enemies, lights oil and starts the second fuse")
	var pending: Array[String] = []
	for t in battle.traps:
		if t.state == Trap.State.WARN:
			pending.append(t.def.environment)
	_check(pending.has("blast") and pending.has("burn"), "ENV: chain and oil each have their own warning")
	await _step(59)
	_check(is_instance_valid(third) and not third.is_broken(), "ENV: the chain cannot start a third explosion")
	battle.clear_environment(arena)
	if is_instance_valid(third):
		third.take_hit(player)
	await _step(2)
	_check(battle.traps.is_empty(), "ENV: after room clear even intact containers are harmless")
	await _drop(main)
