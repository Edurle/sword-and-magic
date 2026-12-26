extends "res://tests/harness.gd"
## 持续地面技能的画面跟着判定走。无头测试直接查场地里的节点、帧号和透明度。

func _loops_on_ground(move: AttackDef) -> bool:
	var art := move.visual
	if art.get("kind") != "sheet" or not art.get("loop", false) or int(art.get("frames", 0)) < 2 or float(art.get("fps", 0.0)) <= 0.0:
		return false
	if art.path == "res://assets/fx/arclight/shower.png":
		return true  # 箭雨是竖直落下的，没画地面外沿
	# 地面图集的外沿和落点按原图 (512 × 288) 等比折算，小图也得和实战椭圆对齐。
	var factor: Vector2 = art.frame / Vector2(512, 288) * art.scale
	var radius := Vector2(230, 92) * factor
	var center: Vector2 = art.offset + Vector2(0, 36) * factor
	return art.anchor == "center" and center.length() < 0.1 and radius.distance_to(move.radius) < 0.1

## 查实战读到的每一段，跳过一击即收的范围技。
func _inspect_fields(move: AttackDef, id: String, seen: Dictionary, missing: Array[String]) -> void:
	if move == null:
		return
	for part: AttackDef in [move] + move.segments:
		if part.kind == AttackDef.Kind.FIELD and part.field_time > part.interval:
			seen[id] = true
			if not _loops_on_ground(part):
				missing.append(id)

func _test_field_art() -> void:
	var seen := {}
	var missing: Array[String] = []
	for skill in SkillDB.skills():
		if skill.type == SkillDef.Type.ATTACK and skill.id != "void_rift":
			_inspect_fields(SkillDB.attack(skill, 1), skill.id, seen, missing)
	_check(seen.has_all(["searing_ground", "wind_snare", "canopy_rain", "magnet_core", "thunder_orbit", "flywheel", "sigil_burst"]) and missing.is_empty(),
		"FIELD ART: all recurring player fields have aligned looping sheets, invalid: %s" % str(missing))
	seen.clear()
	missing.clear()
	for id: String in MonsterDB.ids():
		var monster := MonsterDB.monster(id)
		_inspect_fields(monster.attack, id, seen, missing)
		for skill in monster.skills:
			_inspect_fields(skill.attack, id, seen, missing)
	_check(seen.has_all(["spore_slime", "strangler", "mud_king"]) and missing.is_empty(),
		"FIELD ART: recurring monster attacks and skills have aligned looping sheets, invalid: %s" % str(missing))
	var burst := SkillDB.skill("sigil_burst")
	_check(SkillDB.attack(burst, 1).visual.get("path") == "res://assets/fx/arclight/astrolabe.png"
		and _loops_on_ground(SkillDB.attack(burst, 1, 1.0, 1.0, {"ice": 2}))
		and _loops_on_ground(SkillDB.attack(burst, 1, 1.0, 1.0, {"fire": 1, "dark": 1}))
		and _loops_on_ground(SkillDB.attack(burst, 1, 1.0, 1.0, {"light": 1, "dark": 1})),
		"FIELD ART: Sigil Burst uses the astrolabe and all three recurring weaves animate")
	var rift := SkillDB.attack(SkillDB.skill("void_rift"), 1)
	_check(rift.visual.get("kind") == "scene" and rift.visual.get("path") == "res://assets/fx/sorceress/void_rift.tscn",
		"FIELD ART: Void Rift keeps its own scene for beats and release")

	# 朝左放裂地震，转身走开，检查留在原地的震波。
	var main := await _spawn_main()
	await _clear_field(main)
	var arena := _room(main).arena
	var battle: BattleSpace = main.get_node("Battle")
	var player := _player(main)
	player.accuracy = 100.0
	player.global_position = _at(main, Vector2(850.0, 416.0))
	player.facing = -1
	var target := _spawn_monster(main, "slime", Vector2(521.0, 416.0))
	target.max_hp = 5000
	target.hp = 5000
	var outside := _spawn_monster(main, "slime", Vector2(521.0, 570.0))
	var hp := outside.hp
	var hits: Array[float] = []
	battle.hit_landed.connect(func(a: Entity, t: Entity, box: Hitbox, _damage: int) -> void:
		if a == player and t == target and box.carrier is Field:
			hits.append((box.carrier as Field)._time))
	var ground := SkillDB.attack(SkillDB.skill("searing_ground"), 1)
	var field := Field.open(arena, player, ground)
	var at := target.global_position
	var art := field._visual
	var sprite := art.get_child(0) as AnimatedSprite2D if art != null and art.get_child_count() > 0 else null
	_check(ground.visual.get("path") == "res://assets/fx/arclight/quake.png" and sprite != null and field.shows_visual() and not field.draws_placeholder(),
		"FIELD ART: Fault Zone uses the warrior's broken floor, not the monster's glowing hazard")
	_check(ground.fx.get("path") == "res://assets/fx/arclight/quake_impact.png" and Art.is_one_shot(ground.fx)
		and ground.fx.facing and ground.fx.offset == ground.visual.offset + Vector2(ground.reach, 0) and ground.fx.scale == ground.visual.scale,
		"FIELD ART: the initial rock burst faces the cast and lands on the fracture without a fire ring")
	_check(is_equal_approx(float(ground.visual.frames) / ground.visual.fps, ground.interval),
		"FIELD ART: the stones rise and settle once per damage pulse")
	_check(field.get_parent() == arena and field.global_position == at and field.hitboxes.size() == 1 and sprite != null and sprite.frame == 0 and is_equal_approx(art.modulate.a, 1.0),
		"FIELD ART: frame zero and the first hit open at full brightness on the ground 329 px to the left")
	player.global_position += Vector2(90.0, 80.0)
	player.facing = 1
	await _step(23)
	var dim := art.modulate.a if is_instance_valid(art) else 0.0
	_check(is_instance_valid(art) and art.global_position == at and field.global_position == at and hits.size() == 1,
		"FIELD ART: the patch and its art stay put when the caster leaves and turns")
	await _step(9)
	_check(is_instance_valid(art) and dim > 0.0 and art.modulate.a > dim and hits.size() == 2,
		"FIELD ART: the next hit brightens the sheet again after the first flash")

	# 不依赖渲染帧率。跨过第一圈，核对多处帧号，不能停在最后一格。
	var fps := float(ground.visual.get("fps", 0.0))
	var frames := maxi(1, int(ground.visual.get("frames", 0)))
	var after_loop := {}
	var synced := true
	for steps: int in [44, 23, 23, 23, 23]:
		await _step(steps)
		if not is_instance_valid(sprite):
			synced = false
			continue
		var elapsed := floori(field._time * fps)
		synced = synced and sprite.frame == elapsed % frames
		if elapsed >= frames:
			after_loop[sprite.frame] = true
	_check(synced and after_loop.size() > 1, "FIELD ART: sheet frames follow physics time and continue changing after wraparound")
	await _step(9)
	_check(is_instance_valid(art) and art.modulate.a > 0.0 and art.modulate.a < dim * 0.5,
		"FIELD ART: the last few frames fade before the field expires")
	await _step(7)
	var cadence := hits.size() == 6
	for i in hits.size():
		cadence = cadence and absf(hits[i] - i * 0.5) < 0.04
	_check(cadence and outside.hp == hp, "FIELD ART: six half-second hits with no extra strike on expiry or damage outside the ellipse")
	_check(not is_instance_valid(field) and not is_instance_valid(sprite) and battle.hazards.is_empty(),
		"FIELD ART: expiry removes the field, its registration and its sprite")

	var orbit := Field.open(arena, player, SkillDB.attack(SkillDB.skill("thunder_orbit"), 1))
	player.global_position -= Vector2(100.0, 64.0)
	await _step(2)
	_check(orbit.shows_visual() and orbit.global_position == player.global_position and orbit._visual.global_position == player.global_position,
		"FIELD ART: a moving aura follows the caster in both axes")
	orbit.vanish()
	var plain := ground.duplicate() as AttackDef
	plain.visual = {}
	var fallback := Field.open(arena, player, plain)
	_check(fallback.draws_placeholder() and not fallback.shows_visual() and fallback._visual == null,
		"FIELD ART: unconfigured fields keep the procedural fallback")
	await _drop(main)
