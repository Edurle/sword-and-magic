extends "res://tests/harness.gd"
## 通过正式技能栏、结算和输入验证预按、同帧优先级和实战消耗。未命中、换槽等情况不得借用上一次结果。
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

func _test_flow_config() -> void:
	var raw := SkillDB.confirm_rules().duplicate()
	_check(raw.size() == 2 and raw.buffer > 0 and raw.dash > 0 and SkillDB.errors.is_empty(), "FLOW: live configuration")
	var n := 0
	for data: Variant in [null, {}, {"buffer":0.1}, {"buffer":0.15,"dash":0.08,"bad":1}, {"buffer":0.1,"dash":false}, {"buffer":"0.1","dash":0.2}, {"buffer":0.31,"dash":0.1}, {"buffer":0.15,"dash":0}, {"buffer":INF,"dash":0.1}]:
		var prev := SkillDB.errors.size()
		SkillDB._parse_confirm(data)
		if SkillDB.errors.size() > prev and SkillDB.confirm_rules().is_empty():
			n += 1
	_check(n == 9, "FLOW: bad types, keys, bounds, infinity and omissions rejected")
	SkillDB._parse_confirm(raw)
	SkillDB._recovery_cancel = false
	_check(SkillDB.confirm_rules().is_empty(), "FLOW: recovery master switch")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.confirm_rules() == raw and SkillDB.errors.is_empty(), "FLOW: reload after invalid probes")

func _test_flow_jobs() -> void:
	var kits := {"warrioress":["sky_splitter","plant_axe"], "archer":["hawk_rise","pin_feather"],
		"steamwright":["boiler_ram","bleed_step"], "sorceress":["frost_step","ink_skip"]}
	for job: String in kits:
		var main := await _dojo(job, kits[job])
		var hall := _game(main).place as TrainingGround
		var p := hall.p
		var source := SkillDB.skill(kits[job][0])
		var target := SkillDB.skill(kits[job][1])
		var opened := await _hit_open(p)
		var lifted := p.attack_time
		var mp := p.mp
		var cost := p.mp_cost(target)
		_check(opened and not p._link_ready(target) and p.can_link(target) and not p.try_cast(1), "FLOW: confirmed option outside authored routes %s [%s]" % [job, [opened, lifted, p.skills.slot_skill(0), p.skills.slot_skill(1)]])
		await _tap("skill_2")
		_check(p.link_queued(target) and p.mp == mp and p.skills.cooldown_left(target.id) == 0, "FLOW: key held without prepayment %s" % job)
		var started := await _until(func() -> bool: return p.skills.cooldown_left(target.id) > 0, 28)
		var rows := hall.report.journal.transitions()
		_check(started and p.attack_def != null and p.attack_def.skill == target.id and is_equal_approx(mp-p.mp,cost) and not p.flow.confirmed, "FLOW: one paid cast with a fresh confirmation %s" % job)
		_check(rows.size() == 1 and rows[0].info.source == source.id and rows[0].info.target == "skill/" + target.id and rows[0].info.mode == "hit" and rows[0].info.saved > 0, "FLOW: transition recorded once %s" % job)
		await _drop(main)

func _test_flow_buffer() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var ui := main.get_node("TrainingUI") as TrainingUI
	_check(p.try_cast(0), "FLOW: start real launcher")
	await _tap("jump")
	_check(p.flow.pending.is_empty() and not p.is_airborne(), "FLOW: early jump ignored")
	await _until(func() -> bool: return p.flow.window(p), 17)
	_check(not p.flow.confirmed, "FLOW: pre-input starts before active frames")
	await _tap("jump")
	_check(p.flow.pending == "jump" and not p.is_airborne(), "FLOW: pending jump")
	await _until(func() -> bool: return p.flow.confirmed, 12)
	var held := p.attack_time
	p.apply_hitstop(0.12)
	await _step(4)
	_check(p.flow.pending == "jump" and p.attack_time == held and not p.is_airborne() and ui._summary.text.contains(I18n.t("Jump")), "FLOW: hitstop preserves input and clock")
	var at := p.attack_def.cancel_from
	var end := p.attack_def.duration
	var launched := await _until(func() -> bool: return p.is_airborne(), 30)
	var rows := hall.report.journal.transitions()
	_check(launched and p.state == Entity.State.JUMP and p.vz > 0 and hall.room.monsters[0].is_airborne(), "FLOW: jump follows the launched foe")
	_check(rows.size() == 1 and rows[0].info.target == "jump" and absf(rows[0].info.saved - (end-at)*1000) < 18, "FLOW: time saved uses action seconds, ignoring hitstop")
	hall.restart()
	await _place(hall)
	await _hit_open(p)
	await _tap("jump")
	await _tap("attack")
	var basic := await _until(func() -> bool: return p._combo_step == 0, 24)
	_check(basic and not p.is_airborne() and p.attack_def == p.basic_combo[0] and hall.report.journal.transitions()[0].info.target == "basic", "FLOW: latest eligible input restarts basic combo at step one")
	await _drop(main)

func _test_flow_miss() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	await _place(hall, 550)
	p.try_cast(0)
	await _until(func() -> bool: return p.flow.window(p), 16)
	var mp := p.mp
	await _tap("skill_2")
	_check(p.flow.pending == "skill/plant_axe" and not p.flow.confirmed, "FLOW: can anticipate a hit")
	await _step(22)
	var attempts := hall.report.journal.transitions()
	_check(p.skills.cooldown_left("plant_axe") == 0 and mp == p.mp and attempts.size() == 1 and attempts[0].info.mode == "miss" and attempts[0].info.saved == 0, "FLOW: whiff drops anticipation with no cost")
	hall.restart()
	await _place(hall, 550)
	p.try_cast(0)
	await _until(func() -> bool: return p.can_link(SkillDB.skill("sundering_dusk")), 15)
	await _tap("skill_3")
	await _step(20)
	var rows := hall.report.journal.transitions()
	_check(rows.size() == 1 and rows[0].info.mode == "link" and p.skills.cooldown_left("sundering_dusk") > 0, "FLOW: authored links still work on whiff")
	await _drop(main)

func _test_flow_dash() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	await _hit_open(p)
	p.apply_hitstop(0.15)
	await _tap("move_left")
	await _tap("move_left")
	_check(p.flow.pending == "dash" and not p.is_dashing(), "FLOW: double tap during impact held until release")
	var run := await _until(func() -> bool: return p.is_dashing(), 32)
	var start := p.global_position.x
	await _step(3)
	_check(run and p.facing == -1 and p.global_position.x < start and p.flow.dash_left > 0, "FLOW: reverse burst moves even after releasing the second tap")
	await _step(9)
	_check(not p.is_dashing() and p.flow.dash_left == 0 and hall.report.journal.transitions().size() == 1, "FLOW: short dash expires")
	hall.restart()
	await _place(hall)
	await _hit_open(p)
	await _tap("move_right")
	Input.action_press("move_right")
	await _step(22)
	_check(p.is_dashing() and p.facing == 1, "FLOW: holding the second tap keeps running")
	await _tap("attack")
	Input.action_release("move_right")
	_check(p._dash_hit and p.attack_def == p.dash_attack, "FLOW: run flows into the regular dash attack")
	hall.restart()
	await _place(hall)
	await _hit_open(p)
	await _tap("jump")
	var active := p.flow.pending == "jump" and p.apply_ailment({"kind":"root","time":0.9}, p)
	await _step(15)
	var stopped := active and p.flow.pending.is_empty() and not p.is_airborne() and hall.report.journal.transitions().is_empty()
	hall.restart()
	await _place(hall)
	p.apply_ailment({"kind":"root","time":1.0}, p)
	var contact := await _hit_open(p)
	await _tap("jump")
	_check(stopped and contact and p.is_rooted() and p.flow.pending.is_empty(), "FLOW: root interrupts a pending jump and prevents new jump inputs while attacking [%s]" % [[stopped,contact,p.is_rooted(),p.flow.pending]])
	await _drop(main)

func _test_flow_interrupt() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	for cause in ["lock","hurt","mp","slot","cooldown","restart","room"]:
		hall.restart()
		p.skills.set_slot(1, "plant_axe")
		await _place(hall)
		await _hit_open(p)
		await _tap("skill_2")
		var queued := p.flow.pending == "skill/plant_axe"
		var arena := p.arena
		match cause:
			"lock": p.input_locked = true
			"hurt":
				var foe := hall.room.monsters[0]
				p.take_hit(foe, Hitbox.new(foe, AttackDef.make({"damage":2,"stun":0.4})))
			"mp": p.mp = 0
			"slot": p.skills.set_slot(1, "moon_hook")
			"cooldown": p.skills.start_cooldown(SkillDB.skill("plant_axe"))
			"restart": hall.restart()
			"room": p.arena = null
		await _step(1)
		var revoked := p.flow.pending.is_empty()
		p.arena = arena if cause != "restart" else p.arena
		p.input_locked = false
		p.mp = p.max_mp
		p.skills.reset_cooldowns()
		await _step(22)
		_check(queued and revoked and p.skills.cooldown_left("plant_axe") == 0 and hall.report.journal.transitions().is_empty(), "FLOW: revoke stale input after " + cause)
	await _drop(main)

func _test_flow_shot() -> void:
	var main := await _dojo("archer", ["pin_feather","hawk_rise"])
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	await _place(hall,185)
	p.try_cast(0)
	var old := p.attack_def
	await _step(5)
	await _tap("jump")
	_check(p.flow.pending == "jump" and not p.flow.confirmed, "FLOW: projectile waits beyond release for real contact [%s]" % [[p.attack_time, p.flow.pending, p.flow.confirmed]])
	var jump := await _until(func() -> bool: return p.is_airborne(), 18)
	_check(jump and hall.report.hits > 0 and hall.report.journal.transitions()[0].info.mode == "hit", "FLOW: projectile arrival activates buffered jump")
	hall.restart()
	await _place(hall,530)
	p.try_cast(0)
	var m := hall.room.monsters[0]
	await _step(8)
	p._on_hit_landed(p,m,Hitbox.new(p,old),10)
	_check(old != p.attack_def and not p.flow.confirmed, "FLOW: stale projectile from same skill cannot open a new cast")
	p._on_hit_landed(p,m,Hitbox.new(p,p.attack_def),0)
	_check(not p.flow.confirmed, "FLOW: fully absorbed contact grants nothing")
	await _tap("jump")
	await _step(14)
	_check(not p.is_airborne() and p.flow.pending.is_empty() and hall.report.journal.transitions()[0].info.mode == "miss", "FLOW: distant projectile does not auto-jump after expiry")
	await _drop(main)

func _test_flow_final() -> void:
	var main := await _dojo("steamwright", ["stoke","boiler_ram","magnet_core"])
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	p.try_cast(0)
	var start := p.attack_def
	var first := await _until(func() -> bool: return hall.report.hits > 0, 20)
	_check(first and p.attack_def == start and not p.flow.confirmed, "FLOW: first hit of stoke cannot cancel the final hit")
	var last := await _until(func() -> bool: return p.flow.confirmed, 30)
	_check(last and p.attack_def != start and p._next_segment == p._segments.size(), "FLOW: final segment qualifies")
	await _tap("attack")
	var chained := await _until(func() -> bool: return p._combo_step == 0, 23)
	_check(chained and hall.report.hits >= 2, "FLOW: both hits reach the target before the follow-up")
	hall.restart()
	await _place(hall)
	p.try_cast(2)
	await _step(18)
	await _tap("jump")
	await _step(20)
	_check(not p.flow.confirmed and not p.is_airborne() and hall.report.journal.transitions().is_empty(), "FLOW: lingering fields cannot grant a cancel")
	await _drop(main)

func _test_flow_log() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var ui := main.get_node("TrainingUI") as TrainingUI
	await _hit_open(p)
	var skill_ui: CanvasLayer = main.get_node("SkillUI")
	await _step(1)
	_check(skill_ui.bar_slot(1).link_state == SkillSlot.Link.HIT and skill_ui.bar_slot(2).link_state == SkillSlot.Link.OPEN, "FLOW: hit-specific and authored options have different indicators")
	await _tap("skill_2")
	_check(skill_ui.bar_slot(1).link_state == SkillSlot.Link.QUEUED, "FLOW: queued route changes color")
	ui.open(4)
	var elapsed := p.attack_time
	await _step(12)
	_check(p.attack_time == elapsed and p.flow.pending == "skill/plant_axe", "FLOW: reviewing the log does not consume input")
	ui.close()
	await _step(24)
	hall.restart()
	ui.open(4)
	await _step(3)
	await _mouse_click(_find_button(ui._page, I18n.t("Skill cancels")).get_global_rect().get_center())
	await _mouse_click(_find_button(ui._page, I18n.t("Last round")).get_global_rect().get_center())
	var previous := hall.previous.journal.transitions()
	_check(ui._filter == 3 and ui._older and previous.size() == 1 and hall.report.journal.transitions().is_empty(), "FLOW: previous round has an isolated transition log")
	var text := TrainingJournal.describe(previous[0])
	_check(text[0] == I18n.t("Hit cancel") and text[1] == I18n.t(SkillDB.skill("sky_splitter").display_name) and text[2].contains(I18n.num(previous[0].info.saved)), "FLOW: translated source and measured savings")
	ui.close()
	_game(main).enter_town()
	_check(p.flow.resolved.get_connections().is_empty() and not p.flow.confirmed, "FLOW: training observer removed on return")
	await _drop(main)
