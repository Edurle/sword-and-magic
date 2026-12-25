extends "res://tests/harness.gd"
## 一段只给一次声音 / 镜头。检查实体真正停了多少帧，以及播放中的刀光和落地信号。

func _test_impacts() -> void:
	SkillDB.ensure_loaded()
	var axe := SkillDB.style("warrioress")
	var combo := SkillDB.attack(SkillDB.skill("sundering_dusk"), 1)
	var field := SkillDB.attack(SkillDB.skill("wind_snare"), 1)
	var arrow := SkillDB.attack(SkillDB.skill("sunshaft"), 1)
	_check(axe != null and axe.ground.size() == 3 and axe.ground[0].impact.get("id") == "light"
		and axe.ground[1].impact.get("id") == "heavy" and axe.ground[2].impact.get("id") == "finisher",
		"IMPACT: basic chain selects three distinct profiles")
	_check(combo.segments.size() == 2 and is_equal_approx(combo.hitstop, 2.0 / 60)
		and combo.segments[0].impact.get("id") == "light" and is_equal_approx(combo.segments[1].hitstop, 7.0 / 60)
		and is_equal_approx(arrow.hitstop, 7.0 / 60) and field.hitstop == 0.0,
		"IMPACT: the last cut and the arrow carry weight, repeated field ticks keep their explicit zero")
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	var main := await _spawn_main()
	_pacify(main)
	var p := _player(main)
	p.global_position = _at(main, Vector2(520, 460))
	p.facing = 1
	p.accuracy = 100
	p.crit_rate = -100
	var m := _spawn_monster(main, "slime", Vector2(672, 460))
	m.max_hp = 5000
	m.hp = m.max_hp
	var layer: Node2D = main.get_node("FX")
	var battle: BattleSpace = main.get_node("Battle")
	var cam := _game(main).camera
	var old := Settings.option("hit_shake")
	Settings.set_option("hit_shake", true)
	await _step(2)
	cam.unpin()
	for i in 3:
		Sound.reset()
		var move := axe.ground[i]
		var frames: int = [2, 4, 7][i]
		var flash: float = [0.36, 0.64, 0.92][i]
		var kick: float = [0.0, 3.0, 7.0][i]
		var sound: String = ["impact_light", "impact_heavy", "impact_finish"][i]
		var spark: String = ["glint", "hit", "final_hit"][i]
		var box := Hitbox.new(p, move)
		p.attack_def = move
		battle.fx_released.emit(p, move)
		var blade := layer.get_child(-1) as ArtFx
		var lost := m.take_hit(p, box, false)
		p.apply_hitstop(move.hitstop)
		p.apply_hitstop(move.hitstop)
		battle.hit_landed.emit(p, m, box, lost)
		var number := layer.get_child(-2) as FloatingText
		var flare := layer.get_child(-1) as ArtFx
		_check(lost > 0 and is_equal_approx(m._flash, flash) and is_equal_approx(m.hitstop, move.hitstop)
			and _heard(sound) and is_equal_approx(cam._kick_pixels, kick) and flare != null and flare._specs.get("") == FxDB.effect(spark),
			"IMPACT: each tier drives the actor, sound, camera and spark together %d" % i)
		_check(number != null and number._priority == (2 if i == 2 else 0) and number.position.y < m.tag.global_position.y
			and number.font_size == 38 and number.position.x >= p.global_position.x + 104,
			"IMPACT: the damage row clears the monster tag and remembers finisher priority %d" % i)
		blade._process(0.016)
		_check(blade._blade != null and blade._blade.frame == 2 and blade._blade.speed_scale == 0.0
			and blade._t == 0.0 and not flare._hold_strike(), "IMPACT: the blade holds at contact while the spark runs %d" % i)
		var dt := 1.0 / 60.0
		for tick in frames - 1:
			p._physics_process(dt)
			m._physics_process(dt)
		var held := p.hitstop > 0.0 and m.hitstop > 0.0
		p._physics_process(dt)
		m._physics_process(dt)
		blade._process(dt)
		_check(held and p.hitstop == 0.0 and m.hitstop == 0.0 and blade._blade.speed_scale == 1.0 and blade._t > 0,
			"IMPACT: both actors and the blade resume after exactly %d ticks even on repeated contact" % frames)
		cam._clear_kick()
		Sound.reset()
		battle.hit_landed.emit(p, m, box, lost)
		_check(not _heard(sound) and cam._kick_pixels == 0, "IMPACT: a second target cannot replay the same strike %d" % i)
	p.attack_def = null
	var remote := ArtFx.spawn(layer, p.global_position, arrow.fx)
	remote.follow_strike(p, arrow)
	_check(remote._blade == null, "IMPACT: a projectile never locks its release sheet")
	var shot := Hitbox.new(p, arrow)
	battle.hit_landed.emit(p, m, shot, 0)
	_check(not shot.impact_sent and not _heard("impact_finish") and cam._kick_pixels == 0.0,
		"IMPACT: fully shielded contact does not spend a piercing shot's cue")
	Settings.set_option("hit_shake", false)
	Settings._reset()
	battle.hit_landed.emit(p, m, shot, 3)
	_check(shot.impact_sent and _heard("impact_finish") and cam._kick_pixels == 0.0 and not Settings.option("hit_shake"),
		"IMPACT: disabling camera motion persists and leaves sound intact")
	Settings.set_option("hit_shake", old)
	cam.pin(1.0)
	# 与真实远程判定相同，freeze = false，不能冻住已在走位的射手。
	m.reset(p.global_position + Vector2(124, 0))
	p.hitstop = 0
	var ranged := Hitbox.new(p, arrow)
	ranged.def = arrow.duplicate()
	ranged.def.box = Rect2(0, 0, 230, 300)
	ranged.def.area = null
	battle._resolve([ranged], m.arena, false)
	_check(ranged.victims.has(m) and m.hitstop > 0 and p.hitstop == 0, "IMPACT: ranged contact only stops the target")
	var falls: Array = []
	battle.slam_landed.connect(func(target: Entity) -> void: falls.append(target))
	m.reset(p.global_position + Vector2(130, 0))
	var rise := SkillDB.attack(SkillDB.skill("rising_slash"), 1)
	Sound.reset()
	m.take_hit(p, Hitbox.new(p, rise), false)
	_check(m.is_airborne() and falls.is_empty() and not _heard("impact_land"), "IMPACT: launch is not landing")
	for tick in 96:
		m._physics_process(1.0 / 60)
		if not falls.is_empty():
			break
	var dust := layer.get_child(-1) as ArtFx
	_check(falls == [m] and m.state == Entity.State.DOWN and _heard("impact_land") and dust != null
		and dust._specs.get("") == FxDB.effect("land") and dust.global_position.distance_to(m.global_position) < 1,
		"IMPACT: one touchdown emits dust and a distinct low thud at the feet")
	m.reset(p.global_position + Vector2(130, 0))
	m.take_hit(p, Hitbox.new(p, rise), false)
	m.reset(m.global_position)
	m._enter_down(true)
	_check(falls == [m], "IMPACT: reset cancels the pending landing")
	await _drop(main)
	Game.dev_mode = dev
	SkillDB._reset()
	var bad := {"frames": 16, "flash": 0.4, "sound": "hit", "fx": "@hit"}
	SkillDB._parse_impacts({"light": bad, "heavy": {"frames": 2, "flash": 1.1, "sound": "hit", "fx": "@hit"},
		"finisher": {"frames": 4, "flash": 1, "sound": "missing", "fx": "@hit"}})
	_check(SkillDB._impacts.is_empty() and SkillDB.errors.size() == 3 and SkillDB._impact({"impact": "other"}, "probe").is_empty()
		and SkillDB.errors.size() == 4, "IMPACT: invalid timing, flash, sound and unknown references are reported and ignored")
	bad.frames = 2.5
	SkillDB._parse_impacts({"light": bad})
	_check(SkillDB._impacts.is_empty(), "IMPACT: a fractional frame count cannot silently disable contact pause")
	SkillDB._reset()
	SkillDB.ensure_loaded()
