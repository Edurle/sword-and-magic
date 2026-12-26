extends "res://tests/harness.gd"
## 用固定速度的怪物攻击走实际放招、飞行、碰撞。只在单帧要同时判三支、越过折返点时手动推进。

func _test_volley() -> void:
	var main := await _spawn_main()
	await _clear_field(main)
	var room := _room(main)
	var battle: BattleSpace = main.get_node("Battle")
	var player := _player(main)
	var foe := _spawn_monster(main, "slime", Vector2(700, 480))
	foe.arena = room.arena
	foe.tactics = MonsterTactics.new(foe, {})
	foe.accuracy = 500.0
	foe.facing = -1
	var base := foe.global_position
	var dart := AttackDef.make({"kind": AttackDef.Kind.SHOT, "box": Rect2(-12, 4, 24, 120), "area": HitArea.rect(-12, -9, 24, 18),
		"damage": 4, "knockback": 0.0, "stun": 0.0, "hitstop": 0.0, "shot_speed": 600.0, "range": 400.0, "active_from": 0.12})
	var fan := dart.copy_all()
	fan.spread = 0.2
	player.reset(base + Vector2(-300, 60))
	player.hurt_radius = 8
	foe.start_attack(fan)
	foe.tactics.committed(player, fan)
	foe.apply_hitstop(0.25)
	await _step(10)
	var paths := foe.tactics.warning_paths()
	_check(paths.size() == 3 and paths.has(Vector2(-400, 0)) and paths.has(Vector2(-400, -80)) and paths.has(Vector2(-400, 80))
		and battle.hazards.is_empty(), "VOLLEY: a left-facing windup previews the three lanes and holds through hitstop")
	foe.reset(base)
	await _step(22)
	_check(foe.tactics.warning_paths().is_empty() and battle.hazards.is_empty(), "VOLLEY: interrupting the windup cancels all three lanes and their warnings")

	var hits := battle.hits_taken
	foe.facing = -1
	foe.start_attack(fan)
	foe.tactics.committed(player, fan)
	await _step(20)
	var aligned := battle.hazards.size() == 3
	var offsets: Array[float] = []
	for h in battle.hazards:
		var p := h as Projectile
		if p == null:
			aligned = false
			continue
		var delta := p.global_position - base
		aligned = aligned and p.facing == -1 and p.travelled > 80.0 and is_equal_approx(delta.x, -p.travelled)
		offsets.append(snappedf(delta.y / p.travelled, 0.01))
		if not offsets.is_empty() and h != battle.hazards[0]:
			aligned = aligned and is_equal_approx(h.global_position.x, battle.hazards[0].global_position.x)
	offsets.sort()
	_check(aligned and offsets == [-0.2, 0.0, 0.2] and foe.tactics.warning_paths().is_empty(),
		"VOLLEY: all three shots advance at full horizontal speed with the advertised offsets and the preview ends on release")
	await _step(35)
	_check(battle.hits_taken == hits + 1 and battle.hazards.is_empty(), "VOLLEY: a target off the center lane is hit by a side shot")

	# 同一目标贴脸同时碰到三支。一次全闪避后另发一轮，前一轮仍在场。
	player.reset(base)
	player.evasion = 1000.0
	var misses := battle.misses_dodged
	hits = battle.hits_taken
	Projectile.launch(room.world, room.arena, foe, fan)
	battle._resolve_hits()
	player.evasion = 0.0
	battle._resolve_hits()
	_check(battle.misses_dodged == misses + 1 and battle.hits_taken == hits, "VOLLEY: a miss uses the single roll for the entire volley")
	Projectile.launch(room.world, room.arena, foe, fan)
	battle._resolve_hits()
	battle._resolve_hits()
	_check(battle.hits_taken == hits + 1 and battle.hazards.size() == 6, "VOLLEY: overlapping wings hit once at point blank and a new volley gets its own roll")

	await _clear_field(main)
	foe = _spawn_monster(main, "slime", Vector2(400, 480))
	foe.arena = room.arena
	foe.accuracy = 500.0
	foe.facing = 1
	base = foe.global_position
	player.reset(base + Vector2(180, 0))
	var saw := dart.copy_all()
	saw.returning = true
	saw.range = 300.0
	saw.visual = Art.parse("res://assets/fx/glow.png", "volley", _quiet())
	var directions: Array[int] = []
	battle.hit_landed.connect(func(_a: Entity, _t: Entity, box: Hitbox, _damage: int) -> void:
		if box.def.returning:
			directions.append(box.carrier.facing))
	var blade := Projectile.launch(room.world, room.arena, foe, saw)
	foe.global_position = base + Vector2(85, -70)
	await _step(24)
	_check(is_instance_valid(blade) and blade.facing == 1 and blade.global_position.x > player.global_position.x and directions == [1],
		"VOLLEY: the outbound blade pierces a target once")
	await _step(11)
	_check(is_instance_valid(blade) and blade.facing == -1 and blade.global_position.is_equal_approx(base + Vector2(600 - blade.travelled, 0))
		and blade.shows_visual() and (blade._visual.get_child(0) as Sprite2D).flip_h, "VOLLEY: the returning sprite and carrier reverse together on the original line")
	await _step(29)
	_check(not is_instance_valid(blade) and battle.hazards.is_empty() and directions == [1, -1],
		"VOLLEY: the return trip gets exactly one new hit and ends at the launch point even if the caster moves")

	# 左边沿离发射点 118。单帧前进 150，越过的 32 算在回程里。
	var edge := room.arena.ground_rect().position + Vector2(118, 124)
	foe.reset(edge)
	foe.facing = -1
	foe.tactics = MonsterTactics.new(foe, {})
	foe.start_attack(saw)
	foe.tactics.committed(player, saw)
	paths = foe.tactics.warning_paths()
	blade = Projectile.launch(room.world, room.arena, foe, saw)
	blade._physics_process(0.25)
	_check(paths.size() == 1 and paths[0] == Vector2(-118, 0) and blade.facing == 1 and blade.global_position.is_equal_approx(edge - Vector2(86, 0)),
		"VOLLEY: the left boundary shortens both the preview and the flight and preserves the remaining step")
	blade._physics_process(0.15)
	_check(blade.is_queued_for_deletion() and blade.hitboxes.is_empty() and blade.global_position == edge,
		"VOLLEY: the blade stops exactly at the launch point and removes its hitbox")
	foe.reset(edge)
	foe.facing = 1
	var plain := Projectile.launch(room.world, room.arena, foe, dart)
	plain._physics_process(0.25)
	var straight := plain.global_position == edge + Vector2(150, 0) and plain.facing == 1
	plain._physics_process(0.5)
	_check(straight and plain.is_queued_for_deletion() and plain.hitboxes.is_empty() and plain.facing == 1,
		"VOLLEY: unconfigured shots still fly straight and expire at range without returning")
	await _drop(main)
