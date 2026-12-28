extends "res://tests/harness.gd"
## 控制对练假人的攻势，真实走键位、命中、计时、伤害和职业资源。
func _dojo(job := "warrioress", kit := []) -> Node2D:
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
	hall.room.monsters[0].facing = -1
	hall.room.monsters[0].accuracy = 100
	hall.room.monsters[0].crit_rate = -100
	hall.p.facing = 1
	await _step(3)

func _blow(hall: TrainingGround, extra := {}) -> Hitbox:
	var def := AttackDef.make({"box":Rect2(-30,0,340,315), "damage":41, "stun":0.38, "knockback":210, "hitstop":0.0}.merged(extra,true))
	return Hitbox.new(hall.room.monsters[0], def)

func _hit(hall: TrainingGround, box: Hitbox) -> void:
	hall.p.battle._resolve([box], hall.p.arena, false)

func _test_defend_rules() -> void:
	var d := SkillDB.defense_rules().duplicate()
	_check(d.size() == 20 and d.guard > d.parry and SkillDB.errors.is_empty(), "DEFEND: live rules")
	var n := 0
	for bad: Variant in [null,{},d.merged({"extra":1}),d.merged({"parry":false},true),d.merged({"speed":INF},true),d.merged({"chip":0},true),d.merged({"guard":0.07},true),d.merged({"evade":0.04},true),d.merged({"step":0.11},true),d.merged({"cooldown":0.19},true),d.merged({"stand":0.1},true)]:
		var before := SkillDB.errors.size()
		SkillDB._parse_defense(bad)
		if SkillDB.defense_rules().is_empty() and SkillDB.errors.size() > before:
			n += 1
	_check(n == 11, "DEFEND: reject wrong types, unknown fields, excessive windows and short cooldowns")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(d == SkillDB.defense_rules() and SkillDB.errors.is_empty(), "DEFEND: restore rules")
	_check(Settings.ACTIONS.has(["defend", "Guard / evade / recover"]) and SkillDB.action_key("defend") == "V" and ActiveDefense.help().contains("V"), "DEFEND: key and live prompt")

func _test_defend_block() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var d := p.reversal
	var hp := p.hp
	var taken := p.battle.hits_taken
	Input.action_press("defend")
	await _step(12)
	_check(d.mode == ActiveDefense.Mode.BLOCK and d.age > SkillDB.defense_rules().parry and p.velocity.is_zero_approx(), "DEFEND: held frontal guard")
	var box := _blow(hall, {"launch":910,"down":0.6,"pull":880})
	var full := p.damage_taken(box)
	_hit(hall,box)
	_check(hp-p.hp == ceili(full*0.28) and hp-p.hp > 0 and p.battle.hits_taken == taken+1, "DEFEND: chip after damage calculation %s" % [[full,hp-p.hp]])
	_check(not p.is_disabled() and not p.is_airborne() and p.knockback.is_zero_approx() and d.reply == 0.0, "DEFEND: no launch, drag or free counter on block")
	await _step(34)
	_check(d.mode == ActiveDefense.Mode.FREE and d.cooldown > 0, "DEFEND: guard cannot be held forever")
	Input.action_release("defend")
	await _step(1)
	await _tap("defend")
	_check(d.mode == ActiveDefense.Mode.FREE, "DEFEND: tapping cannot refresh protection")
	await _step(8)
	await _tap("defend")
	_check(d.mode == ActiveDefense.Mode.BLOCK, "DEFEND: available after cooldown")
	var attacker := hall.room.monsters[0]
	attacker.global_position.x = p.global_position.x - 109
	attacker.facing = 1
	hp = p.hp
	_hit(hall,_blow(hall))
	_check(p.hp < hp and p.is_disabled() and d.reply == 0, "DEFEND: back attack bypasses parry")
	await _drop(main)

func _test_defend_perfect() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var d := p.reversal
	var ui := main.get_node("TrainingUI") as TrainingUI
	await _tap("defend")
	var hp := p.hp
	var misses := p.battle.misses_dodged
	var taken := p.battle.hits_taken
	var blow := _blow(hall, {"launch":1000})
	p.gain_shield(CharacterDB.Shield.PHYSICAL,4.0,30)
	var shield := p.shields.duplicate(true)
	_hit(hall,blow)
	_check(d.reply > 0.6 and d.cue == "Perfect guard" and p.hitstop > 0 and p.hp == hp, "DEFEND: perfect guard opens counter")
	_check(p.shields == shield and misses == p.battle.misses_dodged and taken == p.battle.hits_taken and blow.victims.has(p) and blow.landed_count == 0, "DEFEND: no shield drain, extra misses or hits")
	var left := d.reply
	await _tap("attack")
	_check(d.reply == left and p.state != Entity.State.ATTACK and ui._summary.text.contains(I18n.t("Rising counter")), "DEFEND: freeze buffers counter and prompt")
	var started := await _until(func() -> bool: return p.attack_def != null and p.attack_def.riposte, 10)
	_check(started and d.reply == 0 and not p._attack_queued, "DEFEND: attack spends one window")
	await _step(6)
	_check(hall.report.sources.has("riposte") and hall.report.hits == 1 and hall.room.monsters[0].is_airborne() and p.special >= 15, "DEFEND: warrior launch and will %s" % [[p.special,hall.report.sources]])
	await _tap("jump")
	_check(await _until(func() -> bool: return p.is_airborne(),22) and p.aerial.can_chase(p), "DEFEND: confirmed launch leads to aerial pursuit")
	var rows := hall.report.journal.events.filter(func(r: Dictionary) -> bool: return r.kind == "defense")
	_check(rows.size() == 2 and TrainingJournal.describe(rows[0])[1] == I18n.t("Perfect guard") and TrainingJournal.describe(rows[1])[1] == I18n.t("Rising counter"), "DEFEND: journal records actual responses")
	_check(rows.size() == 2 and rows[0].info.get("delay",-1) in range(0,140) and TrainingJournal.describe(rows[0])[2].contains("ms" if I18n.current() != "zh_CN" else "毫秒"), "DEFEND: log measures time from input to contact")
	await _drop(main)

func _test_defend_step() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var d := p.reversal
	var origin := p.global_position
	Input.action_press("move_right")
	await _tap("defend")
	Input.action_release("move_right")
	_check(d.mode == ActiveDefense.Mode.STEP and p.global_position.x > origin.x and p.global_position.y == origin.y, "DEFEND: directional short step")
	var box := _blow(hall)
	var hp := p.hp
	_hit(hall,box)
	_check(hp == p.hp and d.reply > 0 and d.cue == "Perfect dodge", "DEFEND: early dodge grants a reply")
	await _step(19)
	_check(d.mode == ActiveDefense.Mode.FREE and d.reply > 0 and p.global_position.x-origin.x > 175 and p.global_position.x-origin.x < 232, "DEFEND: step ends, reply survives")
	await _tap("attack")
	_check(p.facing == -1 and d.reply == 0 and p.attack_def != null and p.attack_def.riposte, "DEFEND: turn toward attacker after crossing")
	hall.restart()
	await _place(hall)
	Input.action_press("move_left")
	await _tap("defend")
	Input.action_release("move_left")
	await _step(6)
	hp = p.hp
	_hit(hall,_blow(hall))
	_check(hp == p.hp and d.reply == 0 and d.cue == "Evasion", "DEFEND: late dodge avoids without counter")
	await _step(4)
	var last := _blow(hall,{"box":Rect2(-30,0,620,315)})
	_hit(hall,last)
	_check(p.hp < hp and p.is_disabled(), "DEFEND: recovery is vulnerable")
	await _drop(main)

func _reply(hall: TrainingGround) -> bool:
	var p := hall.p
	await _tap("defend")
	_hit(hall, _blow(hall, {"elements":[AttackDef.Element.ICE]}))
	await _tap("attack")
	return await _until(func() -> bool: return p.attack_def != null and p.attack_def.riposte,12)

func _test_defend_jobs() -> void:
	for job: String in ["archer","steamwright","sorceress"]:
		var main := await _dojo(job)
		var hall := _game(main).place as TrainingGround
		hall.formation = 1
		hall.restart()
		await _place(hall)
		var p := hall.p
		var mp := p.mp
		for i in hall.room.monsters.size():
			hall.room.monsters[i].global_position = p.global_position + Vector2(126 + 147*i,0)
		if job == "steamwright":
			p.special = 60
		var start := await _reply(hall)
		var move := p.attack_def
		_check(start and p.mp == mp and p.reversal.reply == 0 and move != p._style.riposte, "DEFEND: free independent riposte " + job)
		await _step(25)
		_check(hall.report.sources.has("riposte") and TrainingReport.title("riposte") == I18n.t("Riposte"), "DEFEND: separate feedback " + job)
		match job:
			"archer":
				_check(move != null and move.pierce and move.shot_targets == 3 and hall.report.hits == 3 and is_equal_approx(p.special,18.0), "DEFEND: three targets, aim once %s" % [[hall.report.hits,p.special]])
			"steamwright":
				_check(move != null and move.knockback >= ImpactDB.config().push and p.special < 40 and p.special > 20, "DEFEND: shove and cool once %s" % p.special)
				hall.restart()
				await _place(hall)
				p.gain_special(p.max_special)
				var heat := p.overheat_left()
				_check(await _reply(hall) and p.is_overheated(), "DEFEND: vent available in overheat")
				await _step(10)
				_check(p.overheat_left() < heat - 1, "DEFEND: reduce overheat time")
			"sorceress":
				_check(move != null and move.magic and move.elements.has(AttackDef.Element.ICE) and p._style.riposte.elements.is_empty(), "DEFEND: mirror the element without changing the template")
				_check(hall.report.hits == 2 and p.sigil_count() == 1 and p.oldest_sigil() == AttackDef.Element.ICE, "DEFEND: one sigil across two foes %s" % [[p.sigil_count(),hall.report.hits]])
		await _drop(main)

func _test_defend_stance() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	p.gain_special(p.max_special)
	await _step(55)
	var rage := p.bloodthirst_left()
	await _reply(hall)
	await _step(8)
	_check(p.bloodthirst_left() > rage+0.2, "DEFEND: prolong bloodthirst")
	hall.restart()
	await _place(hall)
	p.gain_special(p.max_special)
	p._end_bloodthirst()
	var weak := p.weakened_left()
	await _reply(hall)
	await _step(9)
	_check(p.weakened_left() < weak-1, "DEFEND: cut weakness time")
	hall.restart()
	await _place(hall)
	await _reply(hall)
	hall.room.monsters[0].global_position.x += 480
	await _step(34)
	_check(hall.report.hits == 0 and p.special == 0, "DEFEND: missed riposte gives nothing")
	await _drop(main)

func _test_defend_tech() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var d := p.reversal
	_hit(hall,_blow(hall,{"down":0.92}))
	_check(d.can_recover(p) and p.state == Entity.State.DOWN, "DEFEND: knockdown creates tech chance")
	var start := p.global_position
	Input.action_press("move_up")
	await _tap("defend")
	Input.action_release("move_up")
	_check(d.mode == ActiveDefense.Mode.ROLL and p.is_invincible() and d.recovery > 2 and p.knockback.is_zero_approx(), "DEFEND: quick recovery uses get-up protection")
	var hp := p.hp
	_hit(hall, _blow(hall))
	_check(p.hp == hp and d.reply == 0, "DEFEND: recovery does not grant a counter")
	await _step(16)
	_check(p.state == Entity.State.IDLE and not p.is_invincible() and p.global_position.y < start.y - 35 and p.global_position.x == start.x, "DEFEND: free after a bounded lane roll")
	hall.room.monsters[0].global_position = p.global_position + Vector2(118,0)
	_hit(hall,_blow(hall,{"down":0.8}))
	_check(p.state == Entity.State.DOWN and not d.can_recover(p), "DEFEND: independent recovery cooldown")
	hall.restart()
	await _place(hall)
	_hit(hall,_blow(hall,{"down":0.8}))
	await _step(14)
	await _tap("defend")
	_check(p.state == Entity.State.DOWN and d.recovery == 0, "DEFEND: late input keeps original knockdown")
	hall.restart()
	await _place(hall)
	_hit(hall,_blow(hall,{"down":0.75,"launch":940}))
	await _until(func() -> bool: return p.vz < 0 and p.height < 70, 34)
	await _tap("defend")
	_check(await _until(func() -> bool: return d.mode == ActiveDefense.Mode.ROLL, 8) and p.is_invincible() and d.direction.x == -p.facing, "DEFEND: buffered landing rolls backwards by default")
	hall.restart()
	await _place(hall)
	_hit(hall,_blow(hall,{"down":0.75,"launch":940}))
	await _tap("defend")
	await _step(28)
	_check(p.state == Entity.State.DOWN and d.recovery == 0, "DEFEND: early tech expires")
	await _drop(main)

func _test_defend_projectile() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	for action in ["parry","pierce","evade"]:
		hall.restart()
		await _place(hall,148)
		var m := hall.room.monsters[0]
		if action == "evade":
			Input.action_press("move_left")
		await _tap("defend")
		Input.action_release("move_left")
		var move := AttackDef.make({"kind":AttackDef.Kind.SHOT,"shot_speed":1000,"range":950,"box":Rect2(-23,0,46,215),"damage":35,"pierce":action=="pierce"})
		var shot := Projectile.launch(hall.room.world, p.arena, m, move)
		shot.global_position = p.global_position
		var hp := p.hp
		p.battle._resolve(shot.hitboxes,p.arena,false)
		_check(p.hp == hp and p.reversal.reply > 0 and shot.is_queued_for_deletion() == (action == "parry"), "DEFEND: projectile lifetime " + action)
		if action != "parry":
			_check(not shot.hitboxes.is_empty() and shot.hitboxes[0].victims.has(p), "DEFEND: do not test avoided projectile twice " + action)
	await _drop(main)

func _test_defend_exclusions() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var d := p.reversal
	await _tap("defend")
	var hp := p.hp
	_hit(hall,_blow(hall, {"kind":AttackDef.Kind.FIELD}))
	_check(p.hp < hp and d.reply == 0, "DEFEND: fields bypass guard")
	hall.restart()
	await _place(hall)
	await _tap("jump")
	await _tap("defend")
	_check(d.mode == ActiveDefense.Mode.FREE and d.cooldown == 0, "DEFEND: airborne input cannot guard")
	hall.restart()
	await _place(hall)
	await _tap("heavy_attack")
	await _tap("defend")
	_check(p.state == Entity.State.ATTACK and d.mode == ActiveDefense.Mode.FREE, "DEFEND: committed attack cannot be skipped")
	hall.restart()
	await _place(hall)
	await _tap("defend")
	_hit(hall,_blow(hall))
	await _step(51)
	await _tap("attack")
	_check(d.reply == 0 and p.attack_def != null and not p.attack_def.riposte, "DEFEND: unused reaction expires into normal input")
	for reason in ["lock","restart","room","hurt"]:
		hall.restart()
		await _place(hall)
		await _tap("defend")
		_hit(hall,_blow(hall))
		var open := d.reply > 0
		var room := p.arena
		match reason:
			"lock": p.input_locked = true
			"restart": hall.restart()
			"room": p.arena = null
			"hurt": _hit(hall,_blow(hall,{"branch":true}))
		await _step(1)
		_check(open and d.reply == 0 and d.mode == ActiveDefense.Mode.FREE, "DEFEND: revoke after " + reason)
		if reason == "room":
			p.arena = room
		p.input_locked = false
	_game(main).enter_town()
	_check(p.reversal.noted.get_connections().is_empty(), "DEFEND: no training listener after exit")
	await _drop(main)

func _test_defend_input() -> void:
	var old := Settings._keys.duplicate(true)
	var cfg := ConfigFile.new()
	cfg.set_value("keys", "jump", [KEY_V, KEY_NONE])
	Settings._read_keys(cfg)
	_check(Settings.primary_key("jump") == KEY_V and Settings.primary_key("defend") == KEY_SPACE, "DEFEND: preserve legacy binding, take vacant key")
	Settings._keys = old
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var d := p.reversal
	await _tap("attack")
	var opened := await _until(func() -> bool: return p.attack_def != null and p.attack_time >= p.attack_def.cancel_from,30)
	await _tap("defend")
	_check(opened and p.state == Entity.State.IDLE and d.mode == ActiveDefense.Mode.BLOCK and p.attack_def == null, "DEFEND: guard cancels recovery only after contact frames")
	await _step(10)
	_check(d.mode == ActiveDefense.Mode.FREE and d.cooldown > 0.0, "DEFEND: released guard closes after parry window")
	hall.restart()
	await _place(hall)
	var back := _blow(hall)
	hall.room.monsters[0].global_position.y += 159
	await _tap("defend")
	_hit(hall,back)
	_check(d.reply == 0 and back.victims.is_empty(), "DEFEND: lane miss cannot start a counter")
	hall.room.monsters[0].global_position.y = p.global_position.y
	_hit(hall,back)
	var delay := d.reply
	p.hitstop = 0.0
	await _step(2)
	_hit(hall,_blow(hall))
	_check(d.reply > 0 and d.reply < delay and hall.report.journal.events.filter(func(r: Dictionary) -> bool: return r.kind == "defense").size() == 1, "DEFEND: simultaneous attackers never refresh a reply")
	await _drop(main)
