extends "res://tests/harness.gd"
## 技能接技：真正按下技能键，核对预按、出手、打断和资源。关掉敌方决策，不改变战斗时钟。

func _link_room(job: String, kit: Array) -> Node2D:
	Game.new_class = job
	var main := await _spawn_main()
	_pacify(main)
	var p := _player(main)
	p.level = 6
	p.skills.add_sp(400)
	for i in kit.size():
		var id: String = kit[i]
		if not p.skills.is_learned(id):
			p.skills.learn(id, p.level)
		p.skills.set_slot(i, id)
	_restart(p)
	return main

func _restart(p: Player) -> void:
	p.reset(Vector2(350, 460))
	p.skills.reset_cooldowns()
	p.facing = 1
	p.attack_speed = 1.0
	p.cast_speed = 1.0
	p.mp_regen = 0.0

func _test_skill_links() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _link_room("warrioress", ["moon_hook", "flame_slash", "bridge_breaker", "sundering_dusk"])
	var p := _player(main)
	var slash := SkillDB.skill("flame_slash")
	var slam := SkillDB.skill("bridge_breaker")
	var dusk := SkillDB.skill("sundering_dusk")
	var casts: Array[String] = []
	p.skill_cast.connect(func(def: SkillDef, _rank: int, _heal: int) -> void: casts.append(def.id))
	# 钩月的取消点为 0.25 秒。60 帧时第一帧还差 0.233 秒，第二帧差 0.217 秒。
	_check(not p.can_link(null) and not p.link_queued(null) and not p.can_link(slash), "LINK: no preview outside an attack")
	await _tap("skill_1")
	_check(not p.can_link(slash), "LINK: the first frame is too early")
	await _tap("skill_2")
	_check(not p.link_queued(slash) and p.can_link(slash) and p.can_link(slam) and not p.can_link(dusk),
		"LINK: the window opens 0.22 s before recovery and ignores an earlier press")
	await _tap("skill_4")
	_check(not p.link_queued(dusk) and not p.try_cast(1), "LINK: only listed keys can be buffered, direct calls cannot interrupt")
	await _tap("skill_2")
	_check(p.link_queued(slash) and not p.link_queued(slam) and p.skills.cooldown_left(slash.id) == 0,
		"LINK: a pending key is visible and has no cost or cooldown yet")
	await _tap("skill_3")
	_check(p.link_queued(slam) and not p.link_queued(slash), "LINK: the last eligible key replaces the first")
	# 仅加速下一招。断桥的取消点缩到 0.16 秒，读条结束立即可接，用它区分读条限制与时间窗。
	p.attack_speed = 2.0
	await _step(8)
	_check(p.is_casting() and casts == ["moon_hook"] and is_equal_approx(p.mp, p.max_mp - 26.0)
		and p.skills.cooldown_left(slash.id) == 0, "LINK: the hook ends at the cancel point and starts the full paid windup")
	await _tap("skill_4")
	_check(not p.can_link(dusk) and not p.link_queued(dusk), "LINK: a windup cannot queue another attack")
	await _until(func() -> bool: return p.can_link(dusk), 45)
	_check(casts == ["moon_hook", "bridge_breaker"] and not p.link_queued(dusk), "LINK: a press during the windup does not leak into recovery")
	await _tap("skill_4")
	await _step(24)
	_check(casts == ["moon_hook", "bridge_breaker", "sundering_dusk"] and is_equal_approx(p.mp, p.max_mp - 54.0),
		"LINK: three actions each cast exactly once and spend their normal MP")

	# 已经过了取消点再按，也能接。模拟一段顿帧，按反向键也不能提前取消。
	_restart(p)
	casts.clear()
	await _tap("skill_1")
	await _step(16)
	p.apply_hitstop(0.1)
	Input.action_press("move_left")
	await _tap("skill_2")
	_check(p.hitstop > 0 and p.link_queued(slash) and casts == ["moon_hook"], "LINK: hitstop holds a valid recovery press even with movement")
	await _step(6)
	Input.action_release("move_left")
	_check(p.facing == -1 and casts == ["moon_hook", "flame_slash"] and not p.link_queued(slash),
		"LINK: a late input turns and casts when hitstop ends")
	var foe := _spawn_monster(main, "slime", Vector2(960, 460))
	for reason in ["hit", "lock", "air", "swap", "forget", "reset", "mp", "cooldown"]:
		_restart(p)
		casts.clear()
		await _tap("skill_1")
		await _step(2)
		await _tap("skill_2")
		var pending := p.link_queued(slash)
		match reason:
			"hit": p.take_hit(foe, Hitbox.new(foe, AttackDef.new()))
			"lock": p.input_locked = true
			"air": p.height = 30.0
			"swap": p.skills.swap_slots(1, 2)
			"forget": p.skills.forget(slash.id)
			"reset": p.reset(p.global_position)
			"mp": p.mp = 0.0
			"cooldown": p.skills.start_cooldown(slash)
		var hidden := not p.link_queued(slash)
		await _step(1)
		p.input_locked = false
		p.height = 0.0
		if reason == "swap":
			p.skills.swap_slots(1, 2)
		if reason == "forget":
			p.skills.learn(slash.id, p.level)
		p.mp = float(p.max_mp)
		p.skills.reset_cooldowns()
		await _step(31)
		_check(pending and hidden and casts == ["moon_hook"] and not p.link_queued(slash) and p.skills.cooldown_left(slash.id) == 0.0,
			"LINK: invalidation discards the queued cast permanently on " + reason)
	await _drop(main)

	main = await _link_room("steamwright", ["magnet_core", "rivet_salvo", "pressure_cannon"])
	p = _player(main)
	var cannon := SkillDB.skill("pressure_cannon")
	var shots: Array[String] = []
	p.fx_released.connect(func(_who: Entity, hit: AttackDef) -> void: shots.append(hit.skill))
	await _tap("skill_1")
	_check(p.special == 20 and not p.can_link(cannon), "LINK: a listed cannon with too little heat is unavailable")
	await _tap("skill_3")
	p.special = 40
	await _tap("skill_2")
	await _step(10)
	_check(p.special == 60 and shots == ["magnet_core"] and not p.can_link(cannon), "LINK: the second cast earns heat but has not reached its window yet")
	await _until(func() -> bool: return p.can_link(cannon), 24)
	await _tap("skill_3")
	await _step(34)
	_check(shots == ["magnet_core", "rivet_salvo", "rivet_salvo", "rivet_salvo", "pressure_cannon"]
		and p.special == 0 and p.skills.cooldown_left(cannon.id) > 0, "LINK: three rivets leave before the single discharge spends all heat")
	_restart(p)
	p.special = 80
	await _tap("skill_1")
	await _tap("skill_3")
	_check(p.is_overheated() and not p.can_link(cannon) and not p.link_queued(cannon), "LINK: reaching overheat closes the cannon route")
	await _drop(main)

	main = await _link_room("sorceress", ["falling_sun", "frost_step", "thunder_strike", "sigil_burst"])
	p = _player(main)
	var burst := SkillDB.skill("sigil_burst")
	var refunds: Array[int] = []
	p.mp_refunded.connect(func(amount: int) -> void: refunds.append(amount))
	await _tap("skill_2")
	await _step(6)
	await _command(["move_right"], "skill_1")
	await _step(15)
	_check(p.sigil_mix() == {"ice": 1, "light": 1} and refunds.size() == 1 and p.can_link(burst),
		"LINK: a matching lightning command takes priority over a linked fire slot and refunds MP")
	await _tap("skill_4")
	await _step(16)
	_check(p.sigil_count() == 0 and p.skills.cooldown_left(burst.id) > 0 and refunds.size() == 1,
		"LINK: a paid finisher consumes both sigils without a second refund")
	await _drop(main)
	Game.dev_mode = dev
