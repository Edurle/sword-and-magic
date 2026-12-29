extends "res://tests/harness.gd"
## 判定、星盘、装备和职业追加段用实表。飞行与凝神通过战场验证，手动走到同一目标的去程和回程。

func _test_rune_bloom() -> void:
	var rule := RuneDB.rule("bloom")
	var bolt := SkillDB.attack(SkillDB.skill("thunder_strike"), 1)
	var original := bolt.ground_area()
	var probe := original.offset + Vector2(original.size.x * 1.2, 0)
	var art := bolt.visual
	var scale: Vector2 = art.get("scale", Vector2.ONE)
	RuneMotion.apply(bolt, rule)
	_check(bolt.damage == 168 and bolt.area.offset == original.offset and not original.meets_circle(Vector2.ZERO, 1, probe, 1)
		and bolt.area.meets_circle(Vector2.ZERO, 1, probe, 1), "RUNE: wide thunder reaches a real new target without moving the center")
	_check(bolt.visual.get("scale", Vector2.ZERO).is_equal_approx(scale * 1.35) and art.get("scale", Vector2.ONE) == scale
		and SkillDB.attack(SkillDB.skill("thunder_strike"), 1).area.same_as(original), "RUNE: visual and ground area are isolated from future casts")
	var slash := AttackDef.make({"skill":"sky_splitter","lunge":300,"box":Rect2(40,5,180,83)})
	var before := slash.ground_area().world_rect(Vector2.ZERO, -1)
	RuneMotion.apply(slash, rule)
	var after := slash.ground_area().world_rect(Vector2.ZERO, -1)
	_check(after.get_center().is_equal_approx(before.get_center()) and after.size.is_equal_approx(before.size * 1.35)
		and slash.lunge == 300 and slash.box == Rect2(40,5,180,83), "RUNE: implicit left-facing rect grows about its center with unchanged rush and height")
	var field := AttackDef.make({"skill":"searing_ground","kind":AttackDef.Kind.FIELD,"reach":160,"radius":Vector2(100,60),
		"fx":{"offset":Vector2(160,-20),"scale":Vector2(1,2)}})
	RuneMotion.apply(field, rule)
	_check(field.ground_area().same_as(HitArea.ellipse(0,0,135,81)) and field.reach == 160
		and field.fx.offset == Vector2(160,-20) and field.fx.scale.is_equal_approx(Vector2(1.35,2.7)), "RUNE: field radii and art scale agree while the placement is fixed")

func _test_rune_tempo() -> void:
	var field := AttackDef.make({"skill":"searing_ground","kind":AttackDef.Kind.FIELD,"reach":150,"damage":100,
		"field_time":2.0,"interval":0.5,"pulse_only":true})
	var last := field.copy_all()
	last.field_time = last.interval
	field.segments = [last]
	StarMotion.drift(field, {"skills":[field.skill],"cadence":80,"percent":90})
	RuneMotion.apply(field, RuneDB.rule("tempo"))
	_check(field.follow and field.reach == 0 and field.damage == 74 and is_equal_approx(field.interval, 0.26)
		and field.field_time == 2.0, "RUNE: rapid pulse stacks with moving fields and preserves the original lifetime")
	_check(last.interval == 0.5 and last.damage == 100 and not last.follow, "RUNE: a single field impact keeps its power")
	var main := await _spawn_main()
	await _clear_field(main)
	var p := _player(main)
	var zone := Field.open(p.arena, p, field)
	for i in 200:
		zone._physics_process(0.01)
	_check(zone.hitboxes.size() == 8 and zone.is_queued_for_deletion(), "RUNE: actual field ticks on creation and seven more times before expiry")
	await _drop(main)

func _test_rune_power() -> void:
	var bolt := AttackDef.make({"skill":"thunder_strike","damage":100,"aerial":12})
	var target := Entity.new()
	var base := Hitbox.new(target, bolt)
	RuneMotion.apply(bolt, RuneDB.rule("pursuit"))
	_check(bolt.damage == 85 and base.aerial_mult(target) == 1.0, "RUNE: pursuit pays its cost against grounded enemies")
	target.height = 15
	_check(is_equal_approx(base.aerial_mult(target), 1.0 + (CharacterDB.aerial_bonus() + 77) / 100.0),
		"RUNE: pursuit adds to equipment and native aerial bonuses only after lift")
	target.free()
	var spell := AttackDef.make({"skill":"thunder_strike","damage":105})
	for flags: Dictionary in [{"damage":1},{"damage":0},{"branch":true},{"returned":true},{"skill":"sky_splitter"},{"kind":AttackDef.Kind.BUFF}]:
		spell.segments.append(AttackDef.make({"skill":spell.skill,"damage":100}.merged(flags, true)))
	RuneMotion.apply(spell, {})
	RuneMotion.apply(spell, RuneDB.rule("surge"))
	_check(StarText.hits(spell) == "124% + 1% + 0% + 100% × 4", "RUNE: round per native damaging segment and exclude derived, reflected, buff and foreign events")
	var arrows := SkillDB.attack(SkillDB.skill("twin_fang"), 1)
	RuneMotion.apply(arrows, RuneDB.rule("haste"))
	_check(StarText.hits(arrows) == "50% + 68%", "RUNE: quickening applies its power trade independently to each arrow")

func _test_rune_twin() -> void:
	var rule := RuneDB.rule("twin")
	var bolt := SkillDB.attack(SkillDB.skill("thunder_strike"), 1)
	StarMotion.apply(bolt, "echo", {"echo":{"beats":4,"echo":28}})
	RuneMotion.apply(bolt, rule)
	_check(StarText.hits(bolt) == "56% × 3 + 32% × 2", "RUNE: afterstrike splits only the final echo without taxing earlier hits")
	var arrow := SkillDB.attack(SkillDB.skill("twin_fang"), 1)
	var first := arrow.damage
	StarMotion.apply(arrow, "bind", {})
	var old: AttackDef = arrow.segments.back()
	var original := old.damage
	old.aim_gain = 5
	old.air_aim = 3
	old.air_recoil = 180
	old.gear_cast = {"mods":{}}
	var pause := old.hitstop
	var stagger := old.stun
	RuneMotion.apply(arrow, rule)
	var end: AttackDef = arrow.segments.back()
	_check(arrow.damage == roundi(first * 0.65) and arrow.segments.size() == 2 and old.damage == roundi(original * 0.58)
		and end.damage == old.damage, "RUNE: only the last native arrow turns into two equally priced hits")
	_check(old.ailment.is_empty() and end.ailment.get("kind") == "root" and old.finish.is_empty()
		and end.finish.get("mark") == "Whistle Mark", "RUNE: only the final arrow roots and consumes the mark")
	_check(old.aim_gain == 5 and old.air_aim == 3 and end.aim_gain == 0 and end.air_aim == 0 and is_same(old.gear_cast, end.gear_cast)
		and end.air_recoil == 180 and end.stun == stagger and is_equal_approx(old.hitstop + end.hitstop, pause), "RUNE: no duplicate resources, trigger budget or hitstop, continuous air recoil")
	var extra := AttackDef.make({"skill":"sky_splitter","branch":true,"active_from":0.08,"damage":91})
	var focus := AttackDef.make({"skill":"sky_splitter","segments":[extra],"damage":100})
	RuneMotion.apply(focus, rule)
	_check(focus.segments.size() == 2 and focus.segments[0].segments.is_empty() and focus.segments.back() == extra
		and extra.active_from == 0.08 and extra.damage == 91 and extra.cancel_from == 0.0,
		"RUNE: trailing equipment events remain separate and cannot steal the second strike")
	var axe := SkillDB.attack(SkillDB.skill("sundering_dusk"), 1)
	BuildMotion.apply(axe, {"pattern":"rush","distance":236}, {})
	var tail: AttackDef = axe.segments.back()
	var poise := tail.poise
	tail.afterwave = {"pattern":"orbit"}
	RuneMotion.apply(axe, rule)
	var last: AttackDef = axe.segments.back()
	var distance := 0.0
	for part: AttackDef in [axe] + axe.segments:
		distance += part.lunge * (part.active_to - part.active_from)
	_check(is_equal_approx(distance, 236) and tail.poise == 0 and tail.down == 0 and tail.knockback == 0 and tail.afterwave.is_empty()
		and last.poise == poise and last.down > 0 and last.knockback > 0 and last.afterwave.get("pattern") == "orbit",
		"RUNE: keep the whole rush and only one finisher, knockdown, armor break and equipment wave")

func _test_rune_speed() -> void:
	var tick := 1.0 / Engine.physics_ticks_per_second
	var axe := AttackDef.make({"skill":"sky_splitter","lunge":1800,"active_from":0.01,"active_to":0.02,"duration":0.021})
	RuneMotion.apply(axe, RuneDB.rule("twin"))
	var distance := 0.0
	for part: AttackDef in [axe] + axe.segments:
		distance += part.lunge * (part.active_to - part.active_from)
	_check(axe.segments.size() == 1 and axe.active_to >= axe.active_from + tick and axe.active_to <= axe.segments[0].active_from
		and axe.duration >= axe.segments[0].active_to and is_equal_approx(distance, 18), "RUNE: subframe lunges retain displacement across two playable windows")
	var shot := AttackDef.make({"skill":"whistling_arrow","kind":AttackDef.Kind.SHOT,"damage":100,"speed":12.0,
		"duration":0.04,"active_from":0.01,"active_to":0.01,"range":360,"shot_speed":600,"aim_gain":8})
	StarMotion.apply(shot, "echo", {"echo":{"beats":4,"echo":28}})
	RuneMotion.apply(shot, RuneDB.rule("twin"))
	var earliest := shot.active_from
	var spaced := shot.segments.size() == 4
	for part: AttackDef in [shot] + shot.segments:
		spaced = spaced and part.active_from >= earliest - 0.000001
		earliest = part.active_from + tick
	_check(spaced and shot.duration >= earliest, "RUNE: even without Volley, afterstrike separates each arrow by a full tick")
	BowRelics._burst(shot, 40)
	var hits := [shot] + shot.segments
	var gap := 0.0
	var valid := true
	var aim := 0
	for part: AttackDef in hits:
		valid = valid and part.active_from >= gap - 0.000001
		gap = part.active_from + tick
		aim += part.aim_gain
	_check(valid and aim == 8 and hits.size() == 15 and shot.duration >= gap and shot.cancel_from >= gap - tick - 0.000001,
		"RUNE: high speed echo, afterstrike and Volley reserve an entire physics tick per arrow")
	var main := await _spawn_main()
	await _clear_field(main)
	var p := _player(main)
	var fired: Array[int] = []
	p.fx_released.connect(func(_e: Entity, part: AttackDef) -> void: fired.append(part.damage))
	p.start_attack(shot)
	for i in 24:
		if p.attack_def != null:
			p._tick_attack(tick)
	_check(fired.size() == 15 and fired.count(11) == 9 and fired.count(6) == 6 and p.attack_def == null,
		"RUNE: the actual attack loop fires every advertised arrow and finishes")
	await _drop(main)

func _test_rune_fan() -> void:
	var old := Game.new_class
	Game.new_class = "archer"
	var main := await _spawn_main()
	Game.new_class = old
	await _clear_field(main)
	var room := _room(main)
	var p := _player(main)
	p.reset(_at(main, Vector2(360,461)))
	p.facing = 1
	p.special = 0
	p.attack_power = 200
	p.accuracy = 500
	p.crit_rate = -500
	var battle: BattleSpace = main.get_node("Battle")
	var shot := AttackDef.make({"skill":"whistling_arrow","kind":AttackDef.Kind.SHOT,"box":Rect2(-12,4,24,120),
		"area":HitArea.rect(-12,-9,24,18),"damage":100,"aim_gain":7,"knockback":0,"hitstop":0,"stun":0,
		"shot_speed":600,"range":300})
	var wide := shot.copy_all()
	BuildMotion.apply(wide, {"pattern":"fan","slope":0.18}, {})
	RuneMotion.apply(wide, RuneDB.rule("fan"))
	_check(Projectile.slopes(wide).size() == 3 and is_equal_approx(wide.spread, 0.44) and wide.damage == 80,
		"RUNE: equipment fan gains width without multiplying lanes")
	BuildMotion.apply(shot, {"pattern":"return","range":300}, {})
	RuneMotion.apply(shot, RuneDB.rule("fan"))
	for y in [461,508]:
		var m := _spawn_monster(main, "slime", Vector2(540,y))
		m.arena = room.arena
		m.max_hp = 99999
		m.hp = m.max_hp
		m.hurt_radius = 8
	var directions: Array[int] = []
	battle.hit_landed.connect(func(_a: Entity, _t: Entity, box: Hitbox, _damage: int) -> void:
		if box.def == shot:
			directions.append(box.carrier.facing))
	var center := Projectile.launch(room.world, room.arena, p, shot)
	var aligned := true
	for h: Projectile in battle.hazards:
		h._physics_process(0.3)
		aligned = aligned and h.global_position.is_equal_approx(p.global_position + Vector2(180,180 * h._slope))
	battle._resolve_hits()
	_check(shot.damage == 58 and aligned and battle.hazards.size() == 3 and directions == [1,1] and p.special == 7,
		"RUNE: the center and flank strike different enemies with one total focus payout")
	for h: Projectile in battle.hazards:
		h._physics_process(0.4)
		aligned = aligned and h.global_position.is_equal_approx(p.global_position + Vector2(180,180 * h._slope))
	battle._resolve_hits()
	battle._resolve_hits()
	_check(aligned and center.facing == -1 and directions == [1,1,-1,-1] and p.special == 7,
		"RUNE: the wings retrace the same lines and earn new return hits without paying focus again")
	for h: Projectile in battle.hazards:
		h._physics_process(0.31)
	for m in battle.entities:
		if m is Monster:
			m.hurt_radius = 90
	Projectile.launch(room.world, room.arena, p, shot)
	for h: Projectile in battle.hazards:
		h._physics_process(0.3)
	battle._resolve_hits()
	for h: Projectile in battle.hazards:
		h._physics_process(0.4)
	battle._resolve_hits()
	_check(directions == [1,1,-1,-1,1,1,-1,-1] and p.special == 14,
		"RUNE: overlapping wings share one roll per target each way and a fresh shot gets its own payout")
	await _drop(main)
