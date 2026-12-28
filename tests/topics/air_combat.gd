extends "res://tests/harness.gd"
## 用真实的训练场目标与技能栏，经过输入、释放、结算和落地。
func _dojo(job := "warrioress", kit := ["sky_splitter", "plant_axe", "sundering_dusk", "moon_hook"]) -> Node2D:
	var old := Game.new_class
	Game.new_class = job
	var main := await _spawn()
	Game.new_class = old
	_game(main).enter_training()
	var hall := _game(main).place as TrainingGround
	hall.lend_skills()
	for i in kit.size():
		hall.p.skills.set_slot(i, kit[i])
	await _place(hall)
	return main

func _place(hall: TrainingGround, gap := 128.0) -> void:
	hall.p.attack_speed = 1
	hall.p.cast_speed = 1
	hall.p.accuracy = 100
	hall.p.mp_regen = 0
	hall.p.crit_rate = -100
	hall.room.monsters[0].global_position = hall.p.global_position + Vector2(gap, 0)
	await _step(3)

func _hit_open(p: Player, index := 0) -> bool:
	if not p.try_cast(index):
		return false
	return await _until(func() -> bool: return p.flow.confirmed and p.flow.window(p), 48)

func _launch(p: Player) -> bool:
	if not await _hit_open(p):
		return false
	await _tap("jump")
	return await _until(func() -> bool: return p.is_airborne(), 30)

func _test_aerial_config() -> void:
	var raw := SkillDB.aerial().duplicate()
	_check(raw.size() == 7 and SkillDB.errors.is_empty(), "AIR: live rules")
	var n := 0
	for data: Variant in [null, {}, {"reach":2}, raw.merged({"bad":1}), raw.merged({"duration":false},true), raw.merged({"buffer":-1},true), raw.merged({"depth":INF},true), raw.merged({"stop":120,"reach":100},true)]:
		var prev := SkillDB.errors.size()
		SkillDB._parse_aerial(data)
		if SkillDB.errors.size() > prev and SkillDB.aerial().is_empty():
			n += 1
	_check(n == 8, "AIR: malformed and inverted ranges disabled")
	var bad := 0
	for pair: Array in [["moon_hook", {"lift":45}], ["pin_feather", {"slope":1,"fan":1}], ["arc_welder", {"slope":1,"recoil":0,"slam":1}], ["rune_lance", {"slope":1,"pierce":2.5}], ["sky_splitter",{}]]:
		var prev := SkillDB.errors.size()
		if SkillDB._air_form(pair[1], SkillDB.skill(pair[0]), "probe").is_empty() and SkillDB.errors.size() > prev:
			bad += 1
	_check(bad == 5, "AIR: form shapes, non-hover skills and fractional pierce rejected")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and SkillDB.aerial() == raw, "AIR: reload clean")

func _test_aerial_combo() -> void:
	for job: String in ["warrioress", "archer", "steamwright", "sorceress"]:
		var main := await _dojo(job, [])
		var hall := _game(main).place as TrainingGround
		await _place(hall, 600)
		var p := hall.p
		await _tap("jump")
		_check(p.aerial.limit(p) == 3 and p._can_heavy() == (job == "warrioress"), "AIR: initial jump " + job)
		await _tap("attack")
		_check(p.aerial.count == 1 and p.attack_def == p.air_slash and p._can_heavy(), "AIR: first swing " + job)
		for step in [2,3]:
			await _step(2)
			await _tap("attack")
			var next := await _until(func() -> bool: return p.aerial.count == step, 24)
			_check(next and p.attack_def.damage == roundi(p._style.air_chain[step-2].damage * p._basic_scale) and p.vz > 0, "AIR: linked %s %d" % [job,step])
		_check(p.attack_def != null and p.attack_def.launch > 0, "AIR: third hit relaunches " + job)
		await _tap("attack")
		_check(p.aerial.count == 3 and p.aerial.pending.is_empty(), "AIR: no fourth attack " + job)
		await _tap("heavy_attack")
		var dive := await _until(func() -> bool: return p.attack_def != null and p.attack_def.plunge, 24)
		_check(dive and p.height > 0 and p.vz < 0 and p._next_segment == 0, "AIR: descending with hit held " + job)
		var landed := await _until(func() -> bool: return not p.is_airborne() and p._next_segment > 0, 30)
		_check(landed and p.aerial.count == 0 and p.attack_def != null and p.attack_def.plunge, "AIR: impact on landing " + job)
		await _step(42)
		_check(p.state == Entity.State.IDLE and p.aerial.pending == "", "AIR: no delayed ground input " + job)
		await _drop(main)

func _test_aerial_pursuit() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var m := hall.room.monsters[0]
	var ui := main.get_node("TrainingUI") as TrainingUI
	_check(await _launch(p) and p.aerial.can_chase(p), "AIR: hit cancel jump locks launched enemy")
	m.global_position.x = p.global_position.x + 315
	await _step(1)
	_check(ui._summary.text.contains(I18n.t("Pursuit")), "AIR: second jump cue")
	var start := p.global_position
	p.facing = -1
	await _tap("jump")
	_check(p.aerial.chased and p.aerial.remaining > 0 and absf(p.global_position.x-start.x) < 70 and p.facing == 1, "AIR: bounded travel and auto face")
	await _step(7)
	var gap := m.global_position.x - p.global_position.x
	_check(absf(gap - SkillDB.aerial().stop) < 12 and p.global_position.y == start.y and absf(p.height - m.height) < 25, "AIR: catches height, holds depth and reach %s" % gap)
	await _tap("jump")
	_check(not p.aerial.can_chase(p) and p.aerial.remaining < 0.06, "AIR: no repeated pursuit")
	await _tap("attack")
	await _step(3)
	await _tap("attack")
	await _until(func() -> bool: return p.aerial.count == 2, 25)
	await _step(4)
	await _tap("attack")
	await _until(func() -> bool: return p.aerial.count == 3, 25)
	await _step(6)
	_check(m.motion.air_hits >= 3 and p.aerial.count == 3, "AIR: three live juggles %s" % [m.motion.air_hits])
	await _tap("heavy_attack")
	await _step(42)
	_check(hall.report.rating.sky_finish, "AIR: live chase and dive fulfill the sky challenge")
	_check(hall.report.sources.has("heavy") and hall.report.hits == 5, "AIR: dive completes five hits on same foe %s" % [hall.report.sources])
	var rows := hall.report.journal.events.filter(func(r: Dictionary) -> bool: return r.kind == "air")
	_check(rows.size() == 5 and TrainingJournal.describe(rows[0])[1] == I18n.t("Pursuit") and TrainingJournal.describe(rows[3])[1] == I18n.f("Air combo %d",[3]) and TrainingJournal.describe(rows[4])[1] == I18n.t("Dive"), "AIR: journal chase, all steps and finisher %s" % rows.size())
	_check(not p.aerial.chased and p.aerial.remaining == 0 and p.aerial.count == 0, "AIR: pursuit refreshes only on landing")
	_game(main).enter_town()
	_check(p.aerial.pursued.get_connections().is_empty(), "AIR: observer disconnected")
	await _drop(main)

func _test_aerial_forms() -> void:
	var kits := {"warrioress":"moon_hook", "archer":"pin_feather", "steamwright":"arc_welder", "sorceress":"rune_lance"}
	for job: String in kits:
		var id: String = kits[job]
		var main := await _dojo(job, [id])
		var hall := _game(main).place as TrainingGround
		var p := hall.p
		var m := hall.room.monsters[0]
		var def := SkillDB.skill(id)
		var ui: CanvasLayer = main.get_node("SkillUI")
		var ground := SkillDB.attack(def, p.skills.rank(id))
		var origin := p.global_position
		m.global_position.x = origin.x + (158 if job == "warrioress" else 425)
		await _tap("jump")
		await _step(12)
		if job == "sorceress":
			_check(not p.aerial.offer(p,def) and not p.try_cast(0), "AIR: no sigil no lance")
			p.gain_sigil(0)
			await _step(2)
		_check(p.aerial.offer(p, def) and ui.bar_slot(0).link_state == SkillSlot.Link.AIR and SkillDB.air_line(def)[0].label == I18n.t("Aerial form"), "AIR: skill ready " + job)
		var mana := p.mp
		var cost := p.mp_cost(def)
		await _tap("skill_1")
		var move := p.attack_def
		_check(move != null and move.skill == id and p._hover and p._can_heavy() and p.mp == mana-cost and p.skills.cooldown_left(id) > 0 and not p.aerial.offer(p,def), "AIR: one cast, shared cost and cooldown " + job)
		if move == null:
			await _drop(main)
			continue
		var altitude := p.height
		await _until(func() -> bool: return p._next_segment == 1, 18)
		_check(p.height == altitude and p.vz == 0, "AIR: holds altitude until release " + job)
		if job == "warrioress":
			_check(move.hook and move.launch == def.air_form.lift and move.box.position.y == ground.box.position.y - def.air_form.reach_down and move.box.end.y == ground.box.end.y, "AIR: hook extends downward only")
		else:
			var shots := p.battle.hazards.filter(func(h: Hazard) -> bool: return h is Projectile and h.def == move)
			_check(shots.size() == (3 if job == "archer" else 1) and move.descent == def.air_form.slope, "AIR: live volley " + job)
			if not shots.is_empty():
				var shot := shots[0] as Projectile
				await _step(3)
				_check(shot.height < altitude and is_equal_approx(shot.height,altitude-shot.travelled*move.descent) and is_equal_approx(shot.global_position.y, origin.y), "AIR: descending collision without depth drift " + job)
			if job == "archer":
				_check(Projectile.slopes(move).has(-def.air_form.fan) and Projectile.slopes(move).has(def.air_form.fan), "AIR: symmetric fan")
			if job == "steamwright":
				_check(p.global_position.x < origin.x and p.velocity.x == -def.air_form.recoil and move.down == def.air_form.slam and p.special > 0, "AIR: recoil, spike and heat")
			if job == "sorceress":
				_check(move.pierce and move.shot_targets == 4 and p.sigil_count() == 0 and AttackDef.Element.FIRE in move.elements, "AIR: spend element for four-target lance")
		await _step(23)
		_check(hall.report.sources.has("skill/" + id) and hall.report.hits == 1, "AIR: actual single hit " + job)
		var rows := hall.report.journal.events.filter(func(row: Dictionary) -> bool: return row.kind == "air")
		_check(rows.size() == 1 and TrainingJournal.describe(rows[0])[2] == I18n.t(def.display_name), "AIR: translated skill journal " + job)
		hall.restart()
		await _place(hall)
		if job == "sorceress":
			p.gain_sigil(0)
		_check(p.try_cast(0) and not p._hover and p.attack_def.air_recoil == 0 and p.attack_def.descent == 0 and p.attack_def.launch == ground.launch and p.attack_def.spread == ground.spread and p.attack_def.shot_targets == ground.shot_targets and p.attack_def.box == ground.box, "AIR: ground move remains unmodified " + job)
		await _drop(main)

func _test_aerial_buffer() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var bar: CanvasLayer = main.get_node("SkillUI")
	var ui := main.get_node("TrainingUI") as TrainingUI
	await _tap("jump")
	await _tap("attack")
	await _step(2)
	var mp := p.mp
	await _tap("skill_1")
	_check(p.aerial.pending.is_empty(), "AIR: grounded skill ignored")
	await _tap("skill_4")
	p.apply_hitstop(0.12)
	var held := p.attack_time
	await _step(4)
	_check(p.aerial.pending == "moon_hook" and p.attack_time == held and p.mp == mp and bar.bar_slot(3).link_state == SkillSlot.Link.QUEUED and ui._summary.text.contains(I18n.t("Moon Hook")), "AIR: queue survives hitstop, gold slot and prompt")
	_check(await _until(func() -> bool: return p.skills.cooldown_left("moon_hook") > 0, 26) and p.mp < mp and p.aerial.pending.is_empty(), "AIR: queued form starts on cancel")
	await _step(6)
	await _tap("attack")
	_check(await _until(func() -> bool: return p.aerial.count == 2, 30) and p.is_airborne(), "AIR: return from form to second swing")
	await _drop(main)

func _test_aerial_guards() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	await _tap("jump")
	await _tap("jump")
	_check(not p.aerial.chased and p.aerial.remaining == 0, "AIR: no free double jump")
	hall.restart()
	await _place(hall)
	await _launch(p)
	var m := hall.room.monsters[0]
	var point := m.global_position
	m.global_position.y = p.global_position.y + SkillDB.aerial().depth + 1
	_check(not p.aerial.can_chase(p), "AIR: refuse cross-lane pursuit")
	m.global_position = p.global_position + Vector2(SkillDB.aerial().reach + 1,0)
	_check(not p.aerial.can_chase(p), "AIR: refuse out of range")
	m.global_position = point
	m.motion.guarded = true
	_check(not p.aerial.can_chase(p), "AIR: honor juggle protection")
	m.motion.guarded = false
	var arena := p.arena
	p.arena = null
	_check(not p.aerial.can_chase(p), "AIR: no cross-room chase")
	p.arena = arena
	m.global_position = p.global_position + Vector2(365,0)
	await _tap("jump")
	var at := p.global_position
	m.motion.guarded = true
	await _step(2)
	_check(p.aerial.chased and p.aerial.remaining == 0 and p.global_position.is_equal_approx(at), "AIR: stop instantly on protection without refund")
	hall.restart()
	await _place(hall)
	_check(p.aerial.count == 0 and not p.aerial.chased and not p.aerial.can_chase(p), "AIR: practice reset")
	await _drop(main)

func _test_aerial_interrupt() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	for cause in ["lock","hurt","mp","slot","cooldown","restart","room","land"]:
		hall.restart()
		p.skills.set_slot(3, "moon_hook")
		await _place(hall,550)
		await _tap("jump")
		await _tap("attack")
		await _step(2)
		await _tap("skill_4")
		var queued := p.aerial.pending == "moon_hook"
		var arena := p.arena
		match cause:
			"lock": p.input_locked = true
			"hurt":
				var foe := hall.room.monsters[0]
				p.take_hit(foe, Hitbox.new(foe, AttackDef.make({"damage":2,"stun":0.4})))
			"mp": p.mp = 0
			"slot": p.skills.set_slot(3, "plant_axe")
			"cooldown": p.skills.start_cooldown(SkillDB.skill("moon_hook"))
			"restart": hall.restart()
			"room": p.arena = null
			"land":
				p.height = 0.1
				p.vz = -200
		await _step(1)
		var revoked := p.aerial.pending.is_empty()
		p.arena = arena if cause != "restart" else p.arena
		p.input_locked = false
		p.mp = p.max_mp
		p.skills.reset_cooldowns()
		await _step(22)
		_check(queued and revoked and p.skills.cooldown_left("moon_hook") == 0 and p.mp == p.max_mp, "AIR: revoke stale input after " + cause)
	await _drop(main)

func _test_aerial_framing() -> void:
	var main := await _dojo()
	var game := _game(main)
	var hall := game.place as TrainingGround
	var p := hall.p
	var camera := game.camera
	var baseline := camera.global_position
	await _tap("jump")
	await _step(17)
	var raised := camera.global_position
	var top := p.global_position.y - p.height - GameData.CHAR_TALL - raised.y + camera.view_half().y
	_check(top >= 100 and raised.x == baseline.x and raised.y < baseline.y, "AIR: head clear of training toolbar, no horizontal drift %s" % [top])
	await _step(50)
	_check(camera.global_position.is_equal_approx(baseline), "AIR: camera settles on original framing")
	hall.restart()
	await _place(hall)
	await _launch(p)
	var m := hall.room.monsters[0]
	m.global_position.x = p.global_position.x + 6
	await _tap("jump")
	await _step(6)
	var gap := m.global_position.x - p.global_position.x
	_check(gap > 80 and gap < 125 and p.facing == 1, "AIR: point-blank chase creates space without crossing %s" % gap)
	await _tap("attack")
	await _step(6)
	_check(m.motion.air_hits == 1 and p.velocity.is_zero_approx(), "AIR: no residual dash velocity, first swing in range")
	await _drop(main)
