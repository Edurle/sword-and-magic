extends "res://tests/harness.gd"
## 在真实房间施放，覆盖战意末击、试配时的渴战计时，以及射手同次施放共享的凝神回报。

func _weapon_room(job: String, id: String, rune: String) -> Node2D:
	var old := Game.new_class
	Game.new_class = job
	var main := await _spawn_main()
	Game.new_class = old
	await _clear_field(main)
	var p := _player(main)
	p.stars.loan = true
	p.skills.grant(id)
	p.skills.set_slot(0, id)
	p.skills.inscribe(id, rune)
	p.reset(_at(main, Vector2(360, 461)))
	p.facing = 1
	return main

func _target(main: Node2D, distance: int) -> Monster:
	var p := _player(main)
	var m := _spawn_monster(main, "slime", Vector2.ZERO)
	m.arena = p.arena
	m.max_hp = 9999
	m.reset(p.global_position + Vector2(distance, 0))
	m.facing = -1
	p.accuracy = 500
	p.crit_rate = -500
	return m

func _test_rune_rally() -> void:
	var main := await _weapon_room("warrioress", "flame_slash", "rally")
	var p := _player(main)
	_wear(p, "bell_axe")
	p.stars.light("echo", 30)
	p.stars.assign("echo", "flame_slash", p.class_id)
	var gains := []
	p.drive_landed.connect(func(_phase: Player.Phase, amount: float, _reserve: bool) -> void: gains.append(amount))
	_check(p.try_cast(0) and p.attack_def != null and StarText.hits(p.attack_def) == "12% × 3" and p.special == 0,
		"RALLY: each echo retains 85 percent and casting alone earns no Will")
	_check(p._segments.size() == 3 and p._drive_strike == p._segments.back() and SkillDB.skill("flame_slash").drive.get("will") == 10,
		"RALLY: only the last echo can pay and the original skill is unchanged")
	p.skills.inscribe("flame_slash", "")
	_target(main, 104)
	_target(main, 136)
	await _step(48)
	_check(gains == [35.0] and p.special == 35, "RALLY: two foes share one reward including 10 base, 10 from the axe and 15 from the rune")
	_check(WeaponRunes.drive(p, SkillDB.skill("flame_slash"), {}).get("will") == 20,
		"RALLY: clearing the rune leaves the equipment bonus for the next cast")
	await _drop(main)

func _test_rune_reprieve() -> void:
	var main := await _weapon_room("warrioress", "moon_hook", "")
	var p := _player(main)
	var def := SkillDB.skill("moon_hook")
	p.level = 3
	_wear(p, "fervor_ring")
	p.stars.light("pulse", 30)
	var normal := p.attack_speed
	p.special = p.max_special
	p._tick_special(8.1)
	var trial: AttackDef = StarText.project(p, def, "", {}, null, "reprieve").motion
	_check(trial.speed == normal and trial.damage == 44 and p._speed_of(def) < normal and p.weakened_left() == 5.0,
		"REPRIEVE: a trial keeps the speed bonus and leaves the equipped move slowed")
	var brace := SkillDB.skill("plant_axe")
	_check(p._speed_of(brace) == normal and WeaponRunes.drive(p, brace, RuneDB.rule("reprieve")).get("recover") == 4.25,
		"REPRIEVE: native recovery, ring and rune stack without losing native speed protection")
	var gains := []
	p.drive_landed.connect(func(_phase: Player.Phase, amount: float, _reserve: bool) -> void: gains.append(amount))
	p.skills.inscribe(def.id, "reprieve")
	_target(main, 115)
	_check(p.try_cast(0) and p.attack_def != null and p.attack_def.speed == normal and p.weakened_left() == 5.0,
		"REPRIEVE: grant full speed to a skill with no native drive and wait for contact")
	await _step(38)
	_check(gains == [1.25] and p.weakened_left() < 3.75 and p.is_weakened(),
		"REPRIEVE: a real Moon Hook removes another 1250 ms on contact")
	await _drop(main)

func _test_rune_reckoning() -> void:
	var main := await _weapon_room("warrioress", "sundering_dusk", "reckoning")
	var p := _player(main)
	var def := SkillDB.skill("sundering_dusk")
	_check(StarText.estimate(p, def, "", {})[1] == "45% + 55% + 107%", "RECKONING: ordinary casts keep all three base hits")
	p.special = p.max_special
	p._tick_special(6.5)
	_check(p.try_cast(0) and p.attack_def != null and StarText.hits(p.attack_def) == "45% + 55% + 107%" and p.bloodthirst_left() == 1.5,
		"RECKONING: exactly the price remaining is insufficient and does not end rage")
	p.reset(p.global_position)
	p.skills.reset_cooldowns()
	p.special = p.max_special
	p._tick_special(6.49)
	p.mp = 0
	_check(not p.try_cast(0) and is_equal_approx(p.bloodthirst_left(), 1.51), "RECKONING: an unaffordable cast cannot take time")
	p.mp = p.max_mp
	var probe := SkillDB.attack(def, 1)
	for flags: Dictionary in [{"branch":true}, {"returned":true}, {"skill":"flame_slash"}, {"damage":0}]:
		probe.segments.append(AttackDef.make({"skill":def.id, "damage":100}.merged(flags, true)))
	WeaponRunes.apply(p, def, probe, RuneDB.rule("reckoning"), p.stars, false, "")
	_check(StarText.hits(probe) == "45% + 55% + 155% + 100% × 3 + 0%" and is_equal_approx(p.bloodthirst_left(), 1.51),
		"RECKONING: only the last native damaging hit benefits during a free trial")
	_check(p.try_cast(0) and p.attack_def != null and StarText.hits(p.attack_def) == "45% + 55% + 155%" and is_equal_approx(p.bloodthirst_left(), 0.01),
		"RECKONING: spend 1500 ms once on a live cast even without a target")
	await _drop(main)

func _test_rune_sundown() -> void:
	var main := await _weapon_room("warrioress", "flame_slash", "reckoning")
	var p := _player(main)
	var def := SkillDB.skill("flame_slash")
	p.stars.light("echo", 30)
	p.special = p.max_special
	var projected := p.stars.preview_copy()
	projected.jewels.set_stone("pulse", "sundown", projected.lit)
	_check(StarText.estimate(p, def, "echo", {}, projected)[1] == "39% × 3" and StarText.estimate(p, def, "echo", {})[1] == "14% × 2 + 20%",
		"RECKONING: an unbound Echo trial uses the projected jewel to decide who spends rage")
	_check(StarText.estimate(p, def, "", {}, projected)[1] == "61%" and p.bloodthirst_left() == 8.0 and p.stars.bindings.is_empty(),
		"RECKONING: Sundown leaves unaltered skills alone and trials preserve rage and bindings")
	p.stars.jewels.set_stone("pulse", "sundown", p.stars.lit)
	p.stars.assign("echo", def.id, p.class_id)
	_check(p.try_cast(0) and p.attack_def != null and StarText.hits(p.attack_def) == "39% × 3" and p.weakened_left() == 5 and p._drive_strike == null,
		"RECKONING: only Sundown resolves on the bound cast")
	await _drop(main)

func _test_rune_nock() -> void:
	var main := await _weapon_room("archer", "wind_snare", "nock")
	var p := _player(main)
	_check(p.try_cast(0) and p.attack_def != null and p.attack_def.damage == 12 and p.special == 0,
		"NOCK: a field pays 82 percent per pulse but gains nothing on release")
	p.skills.inscribe("wind_snare", "")
	var foe := _target(main, 361)
	foe.gain_shield(CharacterDB.Shield.PHYSICAL, 3, 1)
	var pulses := []
	p.battle.hit_landed.connect(func(a: Entity, m: Entity, hit: Hitbox, damage: int) -> void:
		if a == p and m == foe and hit.area and damage > 0:
			pulses.append(p.special))
	await _step(90)
	_check(pulses == [0.0, 12.0, 12.0] and p.special == 12,
		"NOCK: shield overflow skips the first pulse and the next grounded hit pays once after removal " + str(pulses))
	p.skills.grant("pin_feather")
	p.skills.set_slot(0, "pin_feather")
	p.skills.inscribe("pin_feather", "nock")
	p.accuracy = 500
	p.special = 0
	_check(p.try_cast(0) and p.attack_def != null and p.attack_def.aim_gain == 10, "NOCK: preserve Woodland Arrow's native Aim")
	await _step(50)
	_check(p.special == 22, "NOCK: native and rune rewards both apply on a grounded hit")
	await _drop(main)

func _test_rune_nock_volley() -> void:
	var main := await _weapon_room("archer", "whistling_arrow", "nock")
	var p := _player(main)
	var def := SkillDB.skill("whistling_arrow")
	p.stars.light("pulse", 30)
	p.stars.light("bind", 30)
	p.stars.assign("bind", def.id, p.class_id)
	p.stars.jewels.set_stone("pulse", "volley", p.stars.lit)
	p.special = 20
	var trial: AttackDef = StarText.project(p, def, "bind", {}).motion
	WeaponRunes.landed(p, trial)
	_check(StarText.hits(trial) == "15% × 3" and p.special == 20, "NOCK: apply after Seal and before Volley without arming the preview")
	_check(p.try_cast(0) and p.special == 0 and p._segments.size() == 3,
		"NOCK: a naturally free skill still pays the full Volley surcharge")
	if p._segments.size() == 3:
		var first := p._segments[0]
		var last := p._segments[2]
		WeaponRunes.landed(p, first.duplicate() as AttackDef)
		first.branch = true
		WeaponRunes.landed(p, first)
		first.branch = false
		first.returned = true
		WeaponRunes.landed(p, first)
		first.returned = false
		_check(p.special == 0, "NOCK: a copy, derived hit and reflected arrow cannot take the payout")
		WeaponRunes.landed(p, last)
		_check(p.special == 12, "NOCK: the last arrow can earn the reward if earlier arrows miss")
		WeaponRunes.landed(p, first)
		WeaponRunes.landed(p, last)
		_check(p.special == 12, "NOCK: all three projectiles share the same reward")
	var fresh := SkillDB.attack(def, 1)
	WeaponRunes.mark(fresh, RuneDB.rule("nock"), 0)
	p.special = p.max_special
	WeaponRunes.landed(p, fresh)
	p.special = 0
	WeaponRunes.landed(p, fresh)
	_check(p.special == 0, "NOCK: even a full gauge consumes the first clean hit")
	await _drop(main)

func _test_rune_shortdraw() -> void:
	var main := await _weapon_room("archer", "twin_fang", "shortdraw")
	var p := _player(main)
	var def := SkillDB.skill("twin_fang")
	var mana := p.mp
	p.special = 9
	_check(p.special_cost_for(def, 1) == 10 and WeaponRunes.cost(p, def, 21, RuneDB.rule("shortdraw")) == 11,
		"SHORT DRAW: round the discounted price up before applying relic costs")
	_check(not p._is_ready(def) and not p.try_cast(0) and p.mp == mana and p.skills.cooldown_left(def.id) == 0,
		"SHORT DRAW: reject insufficient Aim without spending MP or starting cooldown")
	p.special = 10
	_check(p._is_ready(def) and p.try_cast(0) and p.special == 0 and p.attack_def != null and StarText.hits(p.attack_def) == "47% + 65%",
		"SHORT DRAW: exactly half the original Aim is enough for both reduced arrows")
	p.reset(p.global_position)
	p.skills.reset_cooldowns()
	p.stars.light("pulse", 30)
	p.stars.jewels.set_stone("pulse", "skyhunt", p.stars.lit)
	_check(p.special_cost_for(def, 1) == 30, "SHORT DRAW: add the full ground surcharge to the discounted price")
	p.stars.jewels.set_stone("pulse", "deadeye", p.stars.lit)
	p.special = 49.9
	_check(StarText.estimate(p, def, "", {})[1] == "55% + 77%" and p.special == 49.9,
		"SHORT DRAW: the Deadeye trial uses two full steps above 20 Aim")
	_check(p.try_cast(0) and p.special == 0 and p.attack_def != null and StarText.hits(p.attack_def) == "55% + 77%",
		"SHORT DRAW: Deadeye spends the whole gauge without a third step from the discount")
	await _drop(main)

func _test_rune_rebate() -> void:
	var main := await _weapon_room("archer", "twin_fang", "rebate")
	var p := _player(main)
	p.stars.light("pulse", 30)
	p.stars.jewels.set_stone("pulse", "deadeye", p.stars.lit)
	_target(main, 245)
	p.special = 49.9
	_check(p.try_cast(0) and p.special == 0 and p.attack_def != null and StarText.hits(p.attack_def) == "63% + 86%",
		"RETURN FLIGHT: both arrows retain 90 percent before Deadeye and no refund occurs at release")
	await _step(48)
	_check(p.special == 24, "RETURN FLIGHT: refund half of 49 paid Aim rounded down once across both arrows")
	p.reset(p.global_position)
	p.skills.reset_cooldowns()
	p.stars.jewels.set_stone("pulse", "skyhunt", p.stars.lit)
	await _tap("jump")
	_check(p.is_airborne() and p.try_cast(0) and p.special == 0, "RETURN FLIGHT: Skyhunt still lets Twin Fangs fly for free")
	for hit: AttackDef in p._segments:
		WeaponRunes.landed(p, hit)
	_check(p.special == 0, "RETURN FLIGHT: free airborne arrows have no refund")
	var field := SkillDB.attack(SkillDB.skill("wind_hunt"), 1)
	WeaponRunes.mark(field, RuneDB.rule("rebate"), 20)
	WeaponRunes.landed(p, field)
	_check(field.pulse_only and p.special == 10 and WeaponRunes.reward({"id":"rebate", "amount":150}, 3) == 3,
		"RETURN FLIGHT: a single field impact qualifies and the refund cannot exceed payment")
	await _drop(main)
