extends "res://tests/harness.gd"
## 使用真实技能模板和训练场。每次取新实例，防止预览污染下一次施放。

func _test_star_motion_rules() -> void:
	var cfg := StarMotion.rules().duplicate()
	_check(StarMotion.errors.is_empty() and cfg.get("echo_gap_ms") == 90 and cfg.get("focus_poise") == 2, "STAR MOTION: live rules")
	var rejected := 0
	for edit: Dictionary in [{"extra":1},{"focus":100},{"bind":100},{"split":50.5},{"shock_damage":true},{"echo_gap_ms":0},{"root_ms":3001}]:
		StarMotion._parse(cfg.merged(edit, true))
		if StarMotion.rules().is_empty() and not StarMotion.errors.is_empty():
			rejected += 1
	_check(rejected == 7, "STAR MOTION: reject invalid and unexpected fields")
	var move := SkillDB.attack(SkillDB.skill("thunder_strike"), 1)
	StarMotion.apply(move, "echo", {"flat":12})
	StarMotion._parse(cfg)
	_check(move.segments.is_empty() and move.damage == 200 and StarMotion.errors.is_empty(), "STAR MOTION: invalid config cannot partially modify attack")
	for form: String in ["", "unknown"]:
		StarMotion.apply(move, form, {"flat":100,"afflict":90})
	_check(move.damage == 200 and move.ailment.is_empty(), "STAR MOTION: no supports without an assigned form")
	var untouched := 0
	for flag: String in ["branch","returned","pulse_only","field","basic"]:
		var other := SkillDB.attack(SkillDB.skill("twin_fang"), 1)
		match flag:
			"field": other.segments[0].kind = AttackDef.Kind.FIELD
			"basic": other.skill = ""
			_: other.set(flag, true)
		StarMotion.apply(other, "focus", {"flat":100})
		if other.damage == 59 and other.segments.size() == 1 and other.segments[0].damage == 81:
			untouched += 1
	_check(untouched == 5, "STAR MOTION: ignore basic, secondary, reflected, pulse and mixed field actions")

func _test_star_motion_echo() -> void:
	var def := SkillDB.skill("thunder_strike")
	var move := SkillDB.attack(def, 1)
	var area := move.area
	StarMotion.apply(move, "echo", {})
	var hits: Array = [move] + move.segments
	_check(hits.size() == 3 and hits.all(func(a: AttackDef) -> bool: return a.damage == 68), "STAR MOTION: triple thunder at 34 percent")
	_check(hits.all(func(a: AttackDef) -> bool: return a.magic and a.area == area and a.elements == [AttackDef.Element.LIGHT] and not a.visual.is_empty()), "STAR MOTION: thunder keeps range, light magic and art")
	_check(hits.size() == 3 and is_equal_approx(hits[1].active_from, 0.29) and is_equal_approx(hits[2].active_from, 0.38) and is_equal_approx(move.duration, 0.55) and move.cancel_from >= hits[2].active_to, "STAR MOTION: staggered hits fit the original cast")
	_check(hits.size() == 3 and move.knockback == 0 and hits[1].knockback == 0 and hits[2].knockback == 329, "STAR MOTION: push only on the final echo")
	var fast := SkillDB.attack(def, 1, 1.0, 2.0)
	StarMotion.apply(fast, "echo", {"flat":8,"power":25,"stun":80,"poise":1,"afflict":32})
	var parts: Array = [fast] + fast.segments
	_check(parts.size() == 3 and is_equal_approx(parts[2].active_from, 0.19) and parts.all(func(a: AttackDef) -> bool: return a.damage == 93 and a.poise == 1 and is_equal_approx(a.stun, 0.48)), "STAR MOTION: scaled timing, power before per-hit flat and stun in ms")
	_check(parts.all(func(a: AttackDef) -> bool: return a.ailment == {"kind":"shock","time":2.0,"damage":8.0,"chance":32.0}), "STAR MOTION: every direct hit can roll shock")
	var normal := SkillDB.attack(def, 1)
	_check(normal.segments.is_empty() and normal.damage == 200 and normal.ailment.is_empty(), "STAR MOTION: preview cannot mutate the template")
	var salvo := SkillDB.attack(SkillDB.skill("rivet_salvo"), 1)
	StarMotion.apply(salvo, "echo", {})
	var shots: Array = [salvo] + salvo.segments
	_check(shots.size() == 6 and shots[0].damage == 19 and shots[5].damage == 27 and shots[2].active_from == 0.28 and shots[4].active_from == 0.46 and shots[5].debuff.get("name") == "Hot Rivet" and shots[4].debuff.is_empty(), "STAR MOTION: six rivets, original cadence and one debuff")

func _test_star_motion_focus() -> void:
	var move := SkillDB.attack(SkillDB.skill("sundering_dusk"), 1)
	var tail: AttackDef = move.segments.back()
	StarMotion.apply(move, "focus", {"poise":1})
	_check(move.segments.is_empty() and move.damage == 279 and move.poise == 5, "STAR MOTION: sum then round once, bonus poise once")
	_check(move.active_from == tail.active_from and move.active_to == tail.active_to and move.box == tail.box and move.fx == tail.fx and move.impact == tail.impact, "STAR MOTION: heavy cut retains last timing, area and impact")
	_check(move.finish.get("mark") == "Cracked Plate" and move.down == 1.1 and move.knockback == 835, "STAR MOTION: preserve finisher and knockdown")
	var bolt := SkillDB.attack(SkillDB.skill("thunder_strike"), 1)
	StarMotion.apply(bolt, "focus", {})
	_check(bolt.damage == 270 and bolt.segments.is_empty() and bolt.poise == 2, "STAR MOTION: focused thunder")
	var fast := SkillDB.attack(SkillDB.skill("thunder_strike"), 1, 1.0, 2.0)
	StarMotion.apply(fast, "focus", {})
	_check(is_equal_approx(bolt.active_from,0.35) and is_equal_approx(bolt.duration,0.70) and is_equal_approx(fast.active_from,0.175) and is_equal_approx(fast.active_to,bolt.active_to*0.5), "STAR MOTION: single-hit focus pays added windup adjusted for speed")
	var twin := SkillDB.attack(SkillDB.skill("twin_fang"), 1)
	StarMotion.apply(twin, "focus", {"flat":5})
	_check(twin.damage == 194 and twin.kind == AttackDef.Kind.SHOT and not twin.pierce and twin.finish.get("mark") == "Whistle Mark", "STAR MOTION: a single arrow still consumes the mark")
	var lift := SkillDB.attack(SkillDB.skill("sky_splitter"), 1, 1.0, 1.0, {}, true)
	var area := lift.area
	StarMotion.apply(lift, "focus", {})
	_check(lift.area == area and lift.poise == 4 and lift.launch == 1030, "STAR MOTION: rage modifications happen before focus")

func _test_star_motion_bind() -> void:
	var lift := SkillDB.attack(SkillDB.skill("sky_splitter"), 1)
	var ring := {"pattern":"orbit","art":"searing_ground","beats":2,"damage":32,"lift":655}
	BuildMotion.apply(lift, ring, {})
	StarMotion.apply(lift, "bind", {"afflict":100})
	var blast := {"pattern":"impact","art":"magnet_core","damage":39,"pull":990,"lift":630}
	var cannon := SkillDB.attack(SkillDB.skill("pressure_cannon"), 1)
	BuildMotion.apply(cannon, blast, {"impact":blast})
	StarMotion.apply(cannon, "bind", {})
	_check(ring.lift == 655 and lift.afterwave == ring.merged({"lift":0}, true)
			and blast.lift == 630 and cannon.gear_cast.get("impact") == blast.merged({"lift":0}, true),
			"STAR MOTION: bind keeps the orbit and implosion without launching or changing equipment templates")
	_check(lift.damage == 33 and lift.knockback == 0 and lift.launch == 0 and lift.down == 0 and not lift.hook, "STAR MOTION: trade lift and damage for control")
	_check(lift.ailment == {"kind":"root","chance":100.0,"time":1.2} and AilmentDB.controls("root"), "STAR MOTION: root takes priority over shock")
	var move := SkillDB.attack(SkillDB.skill("twin_fang"), 1)
	StarMotion.apply(move, "bind", {"afflict":30})
	_check(move.segments.size() == 1 and move.ailment.get("kind") == "shock" and move.segments[0].ailment.get("kind") == "root" and move.segments[0].finish.get("mark") == "Whistle Mark", "STAR MOTION: only last hit binds, retain original mark")
	var bolt := SkillDB.attack(SkillDB.skill("thunder_strike"), 1)
	var innate := {"kind":"stun","time":0.7,"chance":90.0}
	bolt.ailment = innate
	StarMotion.apply(bolt, "bind", {"afflict":100})
	_check(bolt.damage == 130 and bolt.ailment == innate, "STAR MOTION: preserve intrinsic ailment")

func _distance_of(move: AttackDef) -> float:
	var distance := 0.0
	for hit: AttackDef in [move] + move.segments:
		distance += hit.lunge * (hit.active_to - hit.active_from)
	return distance

func _test_star_motion_gear() -> void:
	var stamp := {"mods":{}}
	var twin := SkillDB.attack(SkillDB.skill("twin_fang"), 1)
	BuildMotion.apply(twin, {"pattern":"return","range":605}, stamp)
	StarMotion.apply(twin, "echo", {})
	var arrows: Array = [twin] + twin.segments
	_check(arrows.size() == 4 and arrows[0].damage == 21 and arrows[3].damage == 30 and arrows.all(func(a: AttackDef) -> bool: return a.returning and a.range == 605 and a.pierce), "STAR MOTION: split after return-shot penalty, keep trajectory")
	_check(arrows.all(func(a: AttackDef) -> bool: return is_same(a.gear_cast, stamp)), "STAR MOTION: one shared gear trigger record")
	var blade := SkillDB.attack(SkillDB.skill("flame_slash"), 1)
	BuildMotion.apply(blade, {"pattern":"wave","art":"flame_slash"}, stamp)
	StarMotion.apply(blade, "echo", {})
	_check(blade.segments.size() == 2 and blade.afterwave.is_empty() and blade.segments[0].afterwave.is_empty() and blade.segments[1].afterwave.get("pattern") == "wave", "STAR MOTION: exactly one equipment wave")
	var distances := []
	for form: String in ["echo","focus"]:
		var rush := SkillDB.attack(SkillDB.skill("sundering_dusk"), 1)
		BuildMotion.apply(rush, {"pattern":"rush","distance":236}, stamp)
		StarMotion.apply(rush, form, {})
		distances.append(roundi(_distance_of(rush)))
	_check(distances == [236,236], "STAR MOTION: do not multiply or lose equipment rush distance")
	var air := SkillDB.attack(SkillDB.skill("arc_welder"), 1)
	air.air_recoil = 160
	air.descent = 0.65
	air.aim_gain = 12
	air.air_aim = 5
	BuildMotion.apply(air, {"pattern":"fan","slope":0.18}, stamp)
	StarMotion.apply(air, "echo", {})
	var parts: Array = [air] + air.segments
	_check(parts.size() == 3 and parts.all(func(a: AttackDef) -> bool: return a.descent == 0.65 and a.air_recoil == 160 and a.spread == 0.18), "STAR MOTION: continuous recoil, aerial trajectory and fan")
	_check(air.aim_gain == 12 and air.air_aim == 5 and air.segments.all(func(a: AttackDef) -> bool: return a.aim_gain == 0 and a.air_aim == 0), "STAR MOTION: no duplicate aim payouts")

func _test_star_motion_live() -> void:
	var old := Game.new_class
	Game.new_class = "sorceress"
	var main := await _spawn()
	Game.new_class = old
	_game(main).enter_training()
	var hall := _game(main).place as TrainingGround
	hall.lend_skills()
	var p := hall.p
	var foe := hall.room.monsters[0]
	var id := "thunder_strike"
	p.skills.set_slot(0, id)
	_check(p.stars.light("echo", p.level) and p.stars.assign("echo", id, p.class_id), "STAR MOTION: assign echo to a real practice skill")
	p.accuracy = 500
	p.magic_crit_rate = -100
	p.mp_regen = 0
	foe.global_position = p.global_position + Vector2(330,0)
	await _step(3)
	var cost := p.mp_cost(SkillDB.skill(id))
	var before := p.mp
	_check(p.try_cast(0) and p._segments.size() == 3, "STAR MOTION: actual cast uses all three segments")
	await _step(60)
	_check(hall.report.hits == 3 and hall.report.rating.best == 1 and hall.report.sources.has("skill/" + id), "STAR MOTION: three damaging hits count as one action")
	_check(is_equal_approx(p.mp, before - cost) and p.sigil_count() == 1 and p.skills.cooldown_left(id) > 0, "STAR MOTION: one MP payment, one sigil and one cooldown")
	hall.restart()
	foe = hall.room.monsters[0]
	var lift := SkillDB.attack(SkillDB.skill("sky_splitter"), 1)
	StarMotion.apply(lift, "bind", {})
	foe.ailment_resist = 0
	foe.super_armor = true
	_check(not foe.try_ailment(lift.ailment, p), "STAR MOTION: armor resists the control")
	foe.super_armor = false
	_check(not foe.try_ailment(lift.ailment, p, true) and foe.try_ailment(lift.ailment, p) and foe.is_rooted(), "STAR MOTION: ward blocks bind, unprotected foe is rooted")
	await _drop(main)
