extends "res://tests/topics/word_motion.gd"
## 复用白装实穿、触发记录、领域逐帧推进的测试辅助。练习角色和真实角色分别走自己的施法流程。

func _test_heart_anvil() -> void:
	var main := await _word_scene("warrioress","sundering_dusk",["anvil","anvil"])
	var p := _player(main)
	var events := _record_words(p)
	var move := SkillDB.attack(SkillDB.skill("sundering_dusk"),1)
	var last: AttackDef = move.segments.back()
	var branch := AttackDef.make({"skill":move.skill,"damage":100,"branch":true})
	move.segments.append(branch)
	WordMotion.apply(p,move)
	_check(move.damage == 45 and move.launch == 0 and move.segments[0].damage == 55 and last.damage == 94 and last.launch == 650,
		"HEART: the final melee strike alone pays the launch penalty once")
	_check(branch.damage == 100 and branch.launch == 0 and last.finish.get("mark") == "Cracked Plate" and last.poise == 2,
		"HEART: the mark and poise remain intact and secondary hits cannot claim the lift")
	var native := SkillDB.attack(SkillDB.skill("sky_splitter"),1)
	var same := AttackDef.make({"skill":move.skill,"launch":650,"damage":100})
	_check(WordMotion.apply(p,native) == {"anvil":false} and native.launch == 1030 and native.damage == 51
		and WordMotion.apply(p,same) == {"anvil":false} and same.damage == 100, "HEART: a launch at or above the threshold is left alone")
	var weak := AttackDef.make({"skill":move.skill,"launch":480,"damage":100})
	WordMotion.apply(p,weak)
	_check(weak.launch == 650 and weak.damage == 88 and events.size() == 2,
		"HEART: weak launch is raised to a floor without duplicate triggers")
	var frozen := SkillDB.attack(SkillDB.skill("frost_sting"),1)
	var before := frozen.damage
	_check(WordMotion.apply(p,frozen) == {"anvil":false} and frozen.damage == before and frozen.launch == 0
		and events.size() == 2, "HEART: a control ailment cannot be erased by a paid launch")
	await _drop(main)

func _test_heart_raptor() -> void:
	var main := await _word_scene("archer","whistling_arrow",["raptor","pierce"])
	_game(main).enter_training()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var events := _record_words(p)
	var shot := AttackDef.make({"skill":"whistling_arrow","kind":AttackDef.Kind.SHOT,"box":Rect2(-12,4,24,120),
		"area":HitArea.rect(-12,-9,24,18),"damage":100,"aim_gain":7,"knockback":0,"hitstop":0,"stun":0,
		"shot_speed":600,"range":300,"pierce":false,"shot_targets":1})
	var changed := WordMotion.apply(p,shot)
	_check(changed == {"raptor":true,"pierce":false} and shot.returning and shot.pierce and shot.shot_targets == 0 and shot.damage == 80,
		"HEART: returning arrows cross the pack in both directions without being consumed")
	p.accuracy = 500
	p.crit_rate = -500
	p.special = 0
	var foe := hall.room.monsters[0]
	foe.global_position = p.global_position + Vector2(180,0)
	var flight := Projectile.launch(hall.room.world,p.arena,p,shot)
	for dt: float in [0.3,0.4]:
		flight._physics_process(dt)
		p.battle._resolve_hits()
	_check(hall.report.hits == 2 and p.special == 7 and flight.facing == -p.facing, "HEART: two native passes score damage but grant Aim once")
	var original := SkillDB.attack(SkillDB.skill(shot.skill),1)
	BuildMotion.apply(original,{"pattern":"return","range":605},{})
	var power := original.damage
	_check(WordMotion.apply(p,original) == {"raptor":false,"pierce":false} and original.damage == power and original.range == 605
		and events == [{"id":"raptor","skill":shot.skill}], "HEART: existing return pays no second penalty or extra proc")
	await _drop(main)

func _test_heart_ballista() -> void:
	var main := await _word_scene("archer","whistling_arrow",["ballista","fork"])
	var p := _player(main)
	var events := _record_words(p)
	var shot := AttackDef.make({"kind":AttackDef.Kind.SHOT,"skill":"whistling_arrow","damage":100})
	var branch := AttackDef.make({"kind":AttackDef.Kind.SHOT,"skill":shot.skill,"damage":100,"branch":true,"spread":0.22})
	shot.segments = [branch]
	var words := WordMotion.apply(p,shot)
	_check(words == {"fork":true,"ballista":true} and shot.damage == 116 and Projectile.slopes(shot).size() == 1
		and branch.spread == 0.22 and branch.damage == 100, "HEART: split first then concentrate, ignoring secondary volleys")
	p.stat_bonuses.erase("word_fork")
	var direct := SkillDB.attack(SkillDB.skill(shot.skill),1)
	var before := direct.damage
	_check(WordMotion.apply(p,direct) == {"ballista":false} and direct.damage == before and events.size() == 2,
		"HEART: single arrows cannot gain free power or emit another trigger")
	var def := SkillDB.skill("twin_fang")
	var plan := StarText.project(p,def,"",{},null,"fan")
	_check(plan.words == {"ballista":true} and plan.motion.segments.size() == 1 and plan.motion.spread == 0
		and plan.motion.segments[0].spread == 0 and plan.motion.segments[0].finish.get("mark") == "Whistle Mark",
		"HEART: concentrate every rune fan without merging beats or losing mark consumption")
	p.stat_bonuses.pact_split = 60
	var mixed := StarText.project(p,def,"",{})
	_check(mixed.split and mixed.motion.spread == 0 and mixed.motion.damage == roundi(roundi(SkillDB.attack(def,1,p.cast_damage_scale(def)).damage*0.60)*1.38)
		and events.size() == 2, "HEART: a pact fan pays its own cost before concentration and previews never log hits")
	await _drop(main)

func _test_heart_undertow() -> void:
	var main := await _word_scene("sorceress","void_rift",["undertow","ripple"])
	_game(main).enter_training()
	var p := _player(main)
	var events := _record_words(p)
	var zone := SkillDB.attack(SkillDB.skill("void_rift"),1)
	var before := zone.damage
	WordMotion.apply(p,zone)
	_check(zone.interval == 0.375 and zone.field_time == 2.625 and zone.damage == before and _pulse_count(p,zone) == 7,
		"HEART: compress the extended rift by a quarter and keep exactly seven pulses")
	var single := SkillDB.attack(SkillDB.skill("falling_sun"),1)
	var span := single.field_time
	_check(WordMotion.apply(p,single) == {"undertow":false} and single.field_time == span and single.interval == 0.5 and events.size() == 2,
		"HEART: instantaneous fields cannot trigger ripple or undertow")
	for extra in [1,0]:
		if extra == 0:
			p.stat_bonuses.erase("word_ripple")
		var checked := 0
		for id: String in ["wind_snare","sigil_burst","astral_seed","thunder_orbit","magnet_core"]:
			var field := SkillDB.attack(SkillDB.skill(id),1)
			RuneMotion.apply(field,RuneDB.rule("tempo"))
			var native := _pulse_count(p,field.copy_all())
			var interval := field.interval
			WordMotion.apply(p,field,false)
			if native > 0 and is_equal_approx(field.interval,interval*0.75) and _pulse_count(p,field) == native+extra:
				checked += 1
		_check(checked == 5, "HEART: rapid pulse keeps the original tick count plus ripple " + str(extra))
	await _drop(main)

func _test_heart_motion_preview() -> void:
	var main := await _word_scene("warrioress","flame_slash",["anvil"])
	var p := _player(main)
	var events := _record_words(p)
	var def := SkillDB.skill("flame_slash")
	var ui: CanvasLayer = main.get_node("SkillUI")
	ui.toggle_window()
	var slot: SkillSlot = ui.tree_slot(def.id)
	ui._show_tooltip(slot)
	var rows := _tooltip_rows(ui)
	var plan := StarText.project(p,def,"",{})
	_check(plan.motion.launch == 650 and rows.get(RuneWords.title("anvil")) == "Last launch 650  ·  Power −12%"
		and rows.get("Cast power") == StarText.hits(plan.motion), "HEART: anvil preview shows its true power before binding")
	p.stars.light("bind",30)
	p.stars.assign("bind",def.id,p.class_id)
	ui._show_tooltip(slot)
	var bound := StarText.project(p,def,"bind",p.stars.mods(p.stat_bonuses))
	_check(_tooltip_rows(ui).get(RuneWords.title("anvil")) == "Eclipse seal keeps root  ·  No launch" and bound.words == {"anvil":false}
		and bound.motion.launch == 0 and bound.motion.ailment.get("kind") == "root" and events.is_empty(),
		"HEART: eclipse seal suppresses launch and reports why without changing live resources")
	ui.toggle_window()
	_game(main).enter_training()
	_check(p.try_cast(0) and p.attack_def != null and p.attack_def.launch == 0 and p.attack_def.damage == bound.motion.damage
		and p.attack_def.ailment.get("kind") == "root" and events.is_empty(), "HEART: the actual hotbar attack retains binding and pays no second damage penalty")
	p.height = 90.0
	var air := StarText.project(p,SkillDB.skill("moon_hook"),"",{})
	_check(air.words == {"anvil":false} and air.motion.launch == 805 and events.is_empty(), "HEART: airborne hook keeps its stronger lift even in preview")
	await _drop(main)
