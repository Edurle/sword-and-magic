extends "res://tests/harness.gd"
## 四职业整表、试配、读档、真实鼠标操作。战斗由 weapon_runes 和 artisan_runes 覆盖。

func _test_job_rune_table() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RuneDB.JOB_FILE))
	RuneDB.ensure_loaded()
	_check(RuneDB.errors.is_empty() and RuneDB.validate_jobs(raw).is_empty() and raw.size() == 12,"CLASS RUNES: load all twelve effects alongside seven common runes")
	var missing := raw.duplicate(true)
	missing.erase("rally")
	_check(RuneDB.validate_jobs(missing) != "" and RuneDB.validate_jobs(null) != "" and RuneDB.validate_jobs(raw.merged({"unknown":{}})) != "","CLASS RUNES: reject unknown and missing rules")
	for bad: Dictionary in [{"rally":{"job":"archer"}},{"reprieve":{"job":3}},{"vent":{"name":" "}},{"spectrum":{"color":"zz"}},{"cycle":{"amount":2}},{"primer":{"amount":0}},{"rebate":{"amount":99}},{"nock":{"amount":2.5}},{"bank":{"power":100}},{"reckoning":{"power":99}},{"kiln":{"mana":12}}]:
		var probe := raw.duplicate(true)
		var id: String = bad.keys()[0]
		probe[id].merge(bad[id],true)
		_check(not RuneDB.validate_jobs(probe).is_empty(),"CLASS RUNES: refuse invalid "+id+" "+str(bad))
	_check(RuneDB.rule("rally").job == "warrioress" and RuneDB.rule("twin").power == 58,"CLASS RUNES: invalid probes never replace live effects")

func _test_job_rune_matrix() -> void:
	var coverage := {}
	var skills := 0
	var bad := []
	for job: String in ["warrioress","archer","steamwright","sorceress"]:
		var total := 0
		var book := SkillBook.new()
		book.set_class(job)
		for def: SkillDef in RuneDB.roster(job):
			book.grant(def.id)
			var options := RuneDB.choices(def)
			var common := RuneDB.common(def)
			if options.slice(0,common.size()) != common:
				bad.append(def.id)
			if options.size() > common.size():
				skills += 1
			for id: String in RuneDB.JOBS:
				var valid := RuneDB.supports(def,id)
				if valid:
					total += 1
					coverage[id] = true
				if valid != options.has(id) or valid != book.inscribe(def.id,id) or (valid and (RuneDB.rule(id).job != job or RuneText.lines(id).size() != 2)):
					bad.append([def.id,id])
		_check(total == {"archer":19,"warrioress":39,"steamwright":23,"sorceress":21}[job],"CLASS RUNES: legal "+job+" combinations "+str(total))
	_check(coverage.size() == 12 and skills == 60 and bad.is_empty(),"CLASS RUNES: all legal choices commit, others fail "+str(bad))
	_check(not RuneDB.supports(SkillDB.skill("searing_ground"),"reckoning") and not RuneDB.supports(SkillDB.skill("heavy_strike"),"spectrum"),"CLASS RUNES: a ground zone has no axe finisher and a neutral strike produces no sigils")
	_check(not RuneDB.supports(SkillDB.skill("pressure_cannon"),"vent") and not RuneDB.supports(SkillDB.skill("piston_lift"),"kiln") and not RuneDB.supports(SkillDB.skill("sunshaft"),"nock"),"CLASS RUNES: respect spender and discharge roles")
	_check(not RuneDB.supports(SkillDB.skill("magic_shield"),"cycle") and not RuneDB.supports(SkillDB.skill("rune_lance"),"primer"),"CLASS RUNES: buffs and single draws cannot burst")

func _test_job_rune_save() -> void:
	var b := SkillBook.new()
	b.set_class("sorceress")
	b.sp_total = 999
	for id: String in ["spark_bolt","thunder_strike","sigil_burst","rune_lance"]:
		b.grant(id)
	b.inscribe("thunder_strike","spectrum")
	b.inscribe("sigil_burst","primer")
	b.inscribe("rune_lance","cycle")
	b.inscribe("spark_bolt","twin")
	var raw := _sample_save()
	raw.player["class"] = b.class_id
	raw.player.skills = b.to_save()
	var clean := _clean_save(raw)
	_check(clean.version == 15 and clean.player.skills.get("runes") == b.runes and b.runes.size() == 4,"CLASS RUNES: a v12 skill book round-trips common and class choices")
	raw.player.skills.runes.thunder_strike = "shortdraw"
	raw.player.skills.runes.sigil_burst = "spectrum"
	clean = _clean_save(raw)
	_check(clean.player.skills.get("runes") == {"spark_bolt":"twin","rune_lance":"cycle"} and SaveDB.errors.size() >= 2,"CLASS RUNES: discard wrong class and wrong action independently")
	b.apply_save(clean.player.skills)
	_check(b.rune_rule(SkillDB.skill("sigil_burst"),"spectrum").is_empty() and b.inscribe("rune_lance","fan") and b.rune_for("rune_lance") == "fan","CLASS RUNES: invalid previews are inert and a common rune replaces the class rune")
	b.set_class("archer")
	b.grant("sunshaft")
	b.inscribe("sunshaft","rebate")
	b.set_class("hawk_eye")
	_check(b.runes == {"sunshaft":"rebate"},"CLASS RUNES: promotion keeps only choices available to that job")

func _test_job_rune_panel() -> void:
	var dev := Game.dev_mode
	var old := Game.new_class
	Game.dev_mode = false
	Game.new_class = "archer"
	var main := await _spawn()
	Game.new_class = old
	var g := _game(main)
	var p := g.player
	p.level = 30
	p.skills.grant("sunshaft")
	p.skills.set_slot(0,"sunshaft")
	var ui: CanvasLayer = main.get_node("SkillUI")
	var page: RunePanel = ui._runes
	var before := p.skills.to_save()
	await _press("toggle_skills")
	await _step(5)
	await _mouse_click(ui._rune_button.get_global_rect().get_center())
	await _step(4)
	_check(page.visible and page.common_count == 5 and page.choices.slice(5) == ["shortdraw","rebate"] and not page.compare_resource,"CLASS RUNES UI: common tab and separate class row")
	await _mouse_click(page.tab(5).get_center()+page.global_position)
	await _step(4)
	_check(page.compare_resource and page.candidate == "shortdraw" and page.current.resource == I18n.f("Spend %d   ·   On hit +%d",[40,0]) and page.preview.resource == I18n.f("Spend %d   ·   On hit +%d",[20,0]) and page.preview.power == "169%" and p.skills.to_save() == before,"CLASS RUNES UI: pricing and damage preview without writing the skill book")
	await _mouse_click(page._apply.get_global_rect().get_center())
	await _step(4)
	await _mouse_click(page.tab(6).get_center()+page.global_position)
	await _step(4)
	_check(page.active == "shortdraw" and page.candidate == "rebate" and page.preview.power == "190%" and page.preview.resource == I18n.f("Spend %d   ·   On hit +%d",[40,20]) and ui._bar_views[0].rune == "shortdraw","CLASS RUNES UI: quote the hit refund separately from the cost")
	await _mouse_click(page._apply.get_global_rect().get_center())
	await _step(4)
	_check(p.skills.runes == {"sunshaft":"rebate"} and page._apply.disabled,"CLASS RUNES UI: replacements use one slot")
	await _press("ui_cancel")
	await _mouse_click(ui._rune_button.get_global_rect().get_center())
	await _step(4)
	_check(page.active == "rebate" and page.candidate == "rebate" and page.compare_resource,"CLASS RUNES UI: reopen on the active class rune")
	await _mouse_click(page._clear.get_global_rect().get_center())
	await _step(4)
	_check(page.active.is_empty() and page._clear.disabled and p.skills.runes.is_empty(),"CLASS RUNES UI: remove and retain the trial")
	await _press("ui_cancel")
	await _drop(main)
	Game.dev_mode = dev
