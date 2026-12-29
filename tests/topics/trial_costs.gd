extends "res://tests/harness.gd"
## 只监听角色实际扣款，开关技能、借用品与回补仍走正式流程。训练页可以逐列累加。
func _payment_room(job: String, id: String, rune := "", jewel := "") -> Node2D:
	var old := Game.new_class
	Game.new_class = job
	var main := await _spawn()
	Game.new_class = old
	var g := _game(main)
	var p := g.player
	p.level = 30
	g.enter_training()
	(g.place as TrainingGround).lend_skills()
	p.skills.set_slot(0, id)
	if rune != "":
		p.skills.inscribe(id, rune)
	if jewel != "":
		p.stars.light("pulse", 30)
		p.stars.jewels.set_stone("pulse", jewel, p.stars.lit)
	await _step(4)
	return main

func _payments(p: Player) -> Dictionary:
	var sums := {"mana":0,"health":0,"gauge":0.0,"sigils":0,"rows":0}
	p.resource_paid.connect(func(mp: int, hp: int, points: float, tokens: int) -> void:
		sums.mana += mp
		sums.health += hp
		sums.gauge += points
		sums.sigils += tokens
		sums.rows += 1)
	return sums

func _test_trial_paid_mana() -> void:
	var main := await _payment_room("sorceress","thunder_strike")
	var p := _game(main).player
	var sums := _payments(p)
	p.mp = 0
	_check(not p.try_cast(0) and sums.rows == 0,"COST: insufficient mana never creates a debit")
	p.mp = 50
	_check(p._cast_skill(SkillDB.skill("thunder_strike"),false,true) and p.mp == 34 and sums.mana == 20 and sums.rows == 1,
		"COST: command refunds do not reduce the original twenty MP payment")
	_check(not p.try_cast(0) and sums.rows == 1 and sums.health == 0 and sums.gauge == 0 and sums.sigils == 0,
		"COST: neither a locked skill nor earning a sigil spends resources")
	await _drop(main)

func _test_trial_paid_blood() -> void:
	var main := await _payment_room("sorceress","thunder_strike","surge")
	var p := _game(main).player
	var sums := _payments(p)
	p.stars.light("blood",30)
	p.stars.light("echo",30)
	p.stars.assign("echo","thunder_strike",p.class_id)
	p.hp = 14
	p.mp = 0
	_check(not p.try_cast(0) and sums.rows == 0,"COST: a refused blood pact and unrelated HP loss cost nothing")
	p.hp = 15
	_check(p.try_cast(0) and p.hp == 1 and sums.health == 14 and sums.mana == 0 and sums.rows == 1,
		"COST: a modified multi-hit spell pays its rune-adjusted blood cost once")
	await _drop(main)

func _test_trial_paid_aim() -> void:
	var main := await _payment_room("archer","twin_fang","shortdraw")
	var p := _game(main).player
	var sums := _payments(p)
	p.special = 9
	_check(not p.try_cast(0) and sums.rows == 0,"COST: failing the Aim check also spares mana")
	p.special = 10
	_check(p.try_cast(0) and sums.gauge == 10.0 and p.special == 0,"COST: Short Draw charges only the discounted Aim")
	p.reset_practice(p.global_position)
	p.stars.light("pulse",30)
	p.stars.jewels.set_stone("pulse","deadeye",p.stars.lit)
	p.special = 49.9
	_check(p.try_cast(0) and is_equal_approx(sums.gauge,59.9) and p.special == 0,"COST: Deadeye spends the fractional remainder too")
	await _drop(main)

func _test_trial_paid_heat() -> void:
	var main := await _payment_room("steamwright","piston_lift","vent")
	var p := _game(main).player
	var sums := _payments(p)
	p.special = 43
	_check(p.try_cast(0) and sums.gauge == 43.0,"COST: Vent charges the base thirty and only the thirteen remaining Heat")
	p.reset_practice(p.global_position)
	p.skills.set_slot(0,"pressure_cannon")
	p.skills.inscribe("pressure_cannon","bank")
	p.special = 88
	_check(p.try_cast(0) and sums.gauge == 131.0 and p.special == 35,"COST: discharge uses actual Heat before the Bank reserve")
	p.reset_practice(p.global_position)
	p.special = p.max_special
	p._tick_special(6)
	_check(not p.is_overheated() and sums.gauge == 131.0,"COST: no spending when Overheat expires naturally")
	p.skills.set_slot(0,"emergency_brake")
	p.skills.inscribe("emergency_brake","bank")
	p.special = p.max_special
	_check(p.try_cast(0) and sums.gauge == 231.0 and p.special == 35,"COST: active quenching spends Heat before reheating")
	await _drop(main)

func _test_trial_paid_sigils() -> void:
	var main := await _payment_room("sorceress","sigil_burst","cycle","archive")
	var p := _game(main).player
	var sums := _payments(p)
	for element: int in [3,1,0,2]:
		p.gain_sigil(element)
	_check(p.try_cast(0) and sums.sigils == 2 and p.sigil_count() == 3,"COST: Archive keeps two sigils while Cycle refunds one of the two paid")
	p._tick_sigils(100.0)
	_check(p.sigil_count() == 0 and sums.sigils == 2,"COST: sigil expiry is free")
	p.reset_practice(p.global_position)
	p.stars.jewels.set_stone("pulse","prismink",p.stars.lit)
	p.skills.set_slot(0,"rune_lance")
	p.skills.inscribe("rune_lance","cycle")
	for element: int in [1,2,1]:
		p.gain_sigil(element)
	_check(p.try_cast(0) and sums.sigils == 4 and p.sigil_count() == 2,"COST: Prism Ink counts both identical colors before the refund")
	p.reset_practice(p.global_position)
	p.stars.light("echo",30)
	p.stars.assign("echo","rune_lance",p.class_id)
	p.stars.jewels.set_stone("pulse","hour",p.stars.lit)
	p.gain_sigil(3)
	var mana := int(sums.mana)
	var cost := p.mp_cost(SkillDB.skill("rune_lance"))
	_check(p.try_cast(0) and p.is_casting() and sums.sigils == 5 and sums.mana == mana + cost,"COST: pay on windup, before the actual release")
	p.apply_ailment({"kind":"stun","time":0.5},(_game(main).place as TrainingGround).room.monsters[0])
	await _step(28)
	_check(not p.is_casting() and sums.sigils == 5 and sums.mana == mana + cost,"COST: an interrupted windup keeps the original payment")
	await _drop(main)

func _test_trial_paid_drive() -> void:
	var main := await _payment_room("warrioress","flame_slash","","sundown")
	var p := _game(main).player
	var sums := _payments(p)
	p.special = p.max_special
	p._tick_special(p.bloodthirst_left()+0.1)
	_check(p.is_weakened() and sums.rows == 0,"COST: the natural transition into weakness spends no active resource")
	p.reset_practice(p.global_position)
	p.stars.light("echo",30)
	p.stars.assign("echo","flame_slash",p.class_id)
	p.special = p.max_special
	_check(p.try_cast(0) and p.is_weakened() and sums.gauge == p.max_special,"COST: Sundown spends the held will once on a deliberate early exit")
	await _drop(main)
