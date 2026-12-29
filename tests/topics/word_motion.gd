extends "res://tests/harness.gd"
## 真实白装、职业分段、快捷栏和技能预览。用手动推进的 Field 检验整帧及非整帧的末拍。

func _word_scene(job: String, id: String, words: Array) -> Node2D:
	var old := Game.new_class
	Game.new_class = job
	var main := await _spawn()
	Game.new_class = old
	var p := _player(main)
	p.skills.grant(id)
	p.skills.set_slot(0,id)
	for i in words.size():
		var piece := ItemStack.new(ItemDB.item(["training_sword","leather_coat","cloth_trousers"][i]))
		piece.sockets = RuneWords.order(words[i])
		p.inventory.equipped[piece.def.slot] = piece
	p.inventory.changed.emit()
	return main

func _record_words(p: Player) -> Array:
	var events := []
	p.arts.triggered.connect(func(kind: String, details: Dictionary) -> void:
		if kind == "word":
			events.append(details))
	return events

func _test_word_melee() -> void:
	var main := await _word_scene("warrioress","sundering_dusk",["cleave","crush","cleave"])
	var p := _player(main)
	var events := _record_words(p)
	var slash := SkillDB.attack(SkillDB.skill("sundering_dusk"),1)
	var original := slash.ground_area()
	var art := slash.fx
	var scale: Vector2 = art.get("scale",Vector2.ONE)
	var branch := AttackDef.make({"skill":slash.skill,"damage":123,"branch":true})
	slash.segments.append(branch)
	WordMotion.apply(p,slash)
	var last: AttackDef = slash.segments[1]
	_check(slash.damage == 41 and slash.segments[0].damage == 51 and last.damage == 122 and branch.damage == 123,
		"WORD: one cleave penalty per native hit and crush on the final native melee hit")
	_check(slash.knockback == 60 and last.knockback == 208.75 and slash.poise == 0 and last.poise == 5 and last.finish.get("mark") == "Cracked Plate",
		"WORD: the warrior trades final push for poise and keeps the armor finisher")
	var area := slash.ground_area()
	_check(area.size.is_equal_approx(original.size*1.25) and area.offset.x == original.offset.x
		and is_equal_approx(area.world_rect(Vector2.ZERO,-1).get_center().y,original.world_rect(Vector2.ZERO,-1).get_center().y)
		and slash.fx.scale.is_equal_approx(scale*1.25) and art.scale == scale, "WORD: cleave reaches forward and widens both sides without editing shared art")
	_check(events == [{"id":"cleave","skill":slash.skill},{"id":"crush","skill":slash.skill}], "WORD: equipped duplicates and multiple segments each log one activation per word")
	for flags: Dictionary in [{"skill":""},{"branch":true},{"returned":true},{"damage":0},{"kind":AttackDef.Kind.SUMMON}]:
		var other := AttackDef.make({"skill":slash.skill}.merged(flags,true))
		WordMotion.apply(p,other)
	_check(events.size() == 2, "WORD: no basic, reflected, secondary, harmless or summoned action pays out")
	await _drop(main)

func _test_word_arrows() -> void:
	var main := await _word_scene("archer","whistling_arrow",["pierce","fork"])
	var p := _player(main)
	var events := _record_words(p)
	var def := SkillDB.skill("whistling_arrow")
	var shot := SkillDB.attack(def,1)
	var original := shot.damage
	WordMotion.apply(p,shot)
	_check(shot.pierce and shot.shot_targets == 3 and shot.damage == roundi(original*0.84) and Projectile.slopes(shot) == [0.0,-0.26,0.26],
		"WORD: a stopping arrow can now hit three targets and uses the native three-lane volley")
	var capped := SkillDB.attack(def,1)
	capped.pierce = true
	capped.shot_targets = 4
	BuildMotion.apply(capped,{"pattern":"fan","slope":0.28},{})
	WordMotion.apply(p,capped)
	_check(capped.shot_targets == 6 and capped.damage == original and capped.spread == 0.28,
		"WORD: limited piercing adds targets but a gear fan keeps its angle and full power")
	var unlimited := SkillDB.attack(def,1)
	BuildMotion.apply(unlimited,{"pattern":"return","range":600},{})
	RuneMotion.apply(unlimited,RuneDB.rule("fan"))
	var before := unlimited.damage
	var blocked := WordMotion.apply(p,unlimited)
	_check(unlimited.returning and unlimited.pierce and unlimited.shot_targets == 0 and unlimited.damage == before
		and blocked == {"pierce":false,"fork":false} and events.size() == 3, "WORD: returning fan keeps unlimited piercing without phantom triggers or a second cost")
	p.stat_bonuses.pact_split = 60
	var plan := StarText.project(p,def,"",{})
	_check(plan.split and plan.words.get("fork") == false and plan.motion.spread == PactAffixes.slope() and plan.motion.damage == roundi(SkillDB.attack(def,1,p.cast_damage_scale(def)).damage*0.6),
		"WORD: pact spread wins before the word and the preview charges exactly once")
	await _drop(main)

func _test_word_fields() -> void:
	var main := await _word_scene("sorceress","void_rift",["ripple","vortex","crush"])
	var p := _player(main)
	var zone := SkillDB.attack(SkillDB.skill("void_rift"),1)
	var base := zone.radius
	var art := zone.visual
	var scale: Vector2 = art.get("scale",Vector2.ONE)
	var reach := zone.reach
	var power := zone.damage
	WordMotion.apply(p,zone)
	_check(zone.field_time == 3.5 and zone.interval == 0.5 and zone.damage == power and zone.reach == reach,
		"WORD: the rift lasts a seventh pulse without changing per-pulse power, spacing or placement")
	_check(zone.pull == 1520 and zone.radius.is_equal_approx(base*1.2) and zone.visual.scale.is_equal_approx(scale*1.2) and art.scale == scale,
		"WORD: vortex adds to existing pull and expands private art and collision together")
	var one := SkillDB.attack(SkillDB.skill("falling_sun"),1)
	var time := one.field_time
	_check(WordMotion.apply(p,one) == {"vortex":true} and one.field_time == time, "WORD: no extra pulse on a single impact")
	var spell := SkillDB.attack(SkillDB.skill("thunder_strike"),1)
	WordMotion.apply(p,spell)
	_check(spell.damage == 248 and spell.poise == 0, "WORD: other jobs get a stronger last impact without warrior poise")
	await _drop(main)

func _test_word_volley() -> void:
	var id := "whistling_arrow"
	var main := await _word_scene("archer",id,["fork","pierce"])
	_game(main).enter_training()
	var p := _player(main)
	var chart := p.stars
	chart.jewels.progress.volley = 1
	chart.light("pulse",30)
	chart.jewels.set_stone("pulse","volley",chart.lit)
	chart.light("bind",30)
	chart.assign("bind",id,p.class_id)
	p.special = 30
	var events := _record_words(p)
	var plan := StarText.project(p,SkillDB.skill(id),"bind",chart.mods(p.stat_bonuses))
	_check(events.is_empty() and plan.words == {"pierce":true,"fork":true} and p.special == 30,
		"WORD: a projected class jewel neither logs a cast nor spends Aim")
	_check(p.try_cast(0) and p._segments.size() == 3 and p.special == 10 and p._segments.all(
		func(hit: AttackDef) -> bool: return hit.shot_targets == 3 and Projectile.slopes(hit).size() == 3 and hit.damage == plan.motion.damage),
		"WORD: one hotbar payment for three timed volleys at the projected power")
	_check(events.size() == 2 and p._segments.size() == 3 and p._segments[0].ailment.is_empty() and p._segments[2].ailment.get("kind") == "root",
		"WORD: one event per active word and bind stays on the last arrow")
	await _drop(main)

func _test_word_preview() -> void:
	var main := await _word_scene("archer","whistling_arrow",["pierce","fork"])
	var p := _player(main)
	var events := _record_words(p)
	var def := SkillDB.skill("whistling_arrow")
	var ui: CanvasLayer = main.get_node("SkillUI")
	ui.toggle_window()
	var slot: SkillSlot = ui.tree_slot(def.id)
	ui._show_tooltip(slot)
	var rows := _tooltip_rows(ui)
	var trial := StarText.project(p,def,"",{})
	_check(rows.get("Bodkin") == "Pierce +2 targets" and rows.get("Split Gale") == "Three lanes at 84%" and rows.get("Cast power") == StarText.hits(trial.motion),
		"WORD: skill panel shows the actual word, cost and post-word cast power")
	p.arts._moves[def.id] = {"pattern":"return","range":605}
	p.stat_bonuses.pact_split = 60
	ui._show_tooltip(slot)
	rows = _tooltip_rows(ui)
	_check(rows.get("Bodkin") == "Already pierces all  ·  No effect" and rows.get("Split Gale") == "Already fanned  ·  No effect" and events.is_empty(),
		"WORD: no-effect rows explain existing piercing and spread without emitting combat signals")
	var piece: ItemStack = p.inventory.equipped.top
	piece.sockets[0] = ""
	p.inventory.changed.emit()
	ui._show_tooltip(slot)
	_check(not _tooltip_rows(ui).has("Split Gale"), "WORD: removing a material removes the inactive word from the preview")
	await _drop(main)

func _pulse_count(p: Player, motion: AttackDef) -> int:
	var field := Field.open(p.arena,p,motion)
	var tick := 1.0 / Engine.physics_ticks_per_second
	for i in ceili(motion.field_time/tick)+1:
		field._physics_process(tick)
		if field.is_queued_for_deletion():
			return field.hitboxes.size()
	return -1

func _test_word_pulse() -> void:
	var main := await _word_scene("archer","wind_snare",["ripple"])
	_game(main).enter_training()
	var p := _player(main)
	for id: String in ["wind_snare","sigil_burst","astral_seed","thunder_orbit"]:
		var motion := SkillDB.attack(SkillDB.skill(id),1)
		RuneMotion.apply(motion,RuneDB.rule("tempo"))
		var native := _pulse_count(p,motion.copy_all())
		var period := motion.interval
		WordMotion.apply(p,motion)
		_check(native > 0 and motion.interval == period and _pulse_count(p,motion) == native+1,
			"WORD: exactly one extra field tick under rapid pulse, including fractional frame boundaries " + id)
	await _drop(main)
