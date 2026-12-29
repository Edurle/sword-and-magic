extends "res://tests/harness.gd"
## 全职业适配、角色实际扣费、珠宝先后次序与技能窗真实输入。

func _test_rune_table() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RuneDB.FILE))
	RuneDB.ensure_loaded()
	_check(RuneDB.errors.is_empty() and RuneDB.validate(raw) == "" and raw.size() == 7,"RUNES: all seven recipes load together")
	var missing := raw.duplicate(true)
	missing.erase("haste")
	_check(RuneDB.validate(missing) != "" and RuneDB.validate(raw.merged({"bad":{}})) != "" and RuneDB.validate(null) != "","RUNES: reject absent keys, unknown effects and null tables")
	for bad: Dictionary in [{"twin":{"color":"zzz"}},{"fan":{"name":""}},{"haste":{"cooldown":49}},{"surge":{"mana":100}},{"tempo":{"interval":65.5}},{"twin":{"power":76}},{"bloom":{"power":100}},{"surge":{"power":99}},{"fan":{"slope":INF}},{"pursuit":{"aerial":101}}]:
		var copy := raw.duplicate(true)
		var id: String = bad.keys()[0]
		copy[id].merge(bad[id],true)
		_check(not RuneDB.validate(copy).is_empty(),"RUNES: reject invalid %s override"%id+" "+str(bad))
	_check(RuneDB.rule("missing").is_empty() and RuneDB.choices(null).is_empty() and RuneText.lines("").is_empty(),"RUNES: invalid lookups have no effect")

func _test_rune_options() -> void:
	var count := 0
	var bad := []
	var seen := {}
	for role: String in ["sorceress","warrioress","archer","steamwright"]:
		var roster := RuneDB.roster(role)
		_check(roster.size() == (20 if role == "sorceress" else 14) and roster.size() <= RunePanel.PAGE,"RUNES: show the complete combat roster of "+role+" "+str(roster.size()))
		for def: SkillDef in roster:
			if seen.has(def.id) or def.owner_class != role:
				bad.append(def.id)
			seen[def.id] = true
			var options := RuneDB.choices(def)
			if options.size() != (4 if def.id in ["falling_sun","wind_hunt"] else 5):
				bad.append([def.id,options])
			for id: String in options:
				count += 1
				var move := SkillDB.attack(def,1)
				var old := StarText.hits(move)
				RuneMotion.apply(move,RuneDB.rule(id))
				if StarText.hits(move) == old or RuneText.lines(id).size() != 2:
					bad.append([id,def.id])
	_check(seen.size() == 62 and count == 308 and bad.is_empty(),"RUNES: every offered recipe affects its own attack"+" "+str([count,bad]))
	_check(RuneDB.choices(SkillDB.skill("void_rift")) == ["bloom","tempo","pursuit","surge","haste"] and not RuneDB.supports(SkillDB.skill("wind_hunt"),"tempo"),"RUNES: repeat fields alone take cadence")
	_check(RuneDB.choices(SkillDB.skill("whistling_arrow")) == ["fan","twin","pursuit","surge","haste"] and RuneDB.roster("missing").is_empty(),"RUNES: missiles have lanes, unsupported jobs have no list")

func _mage() -> Node2D:
	var old := Game.new_class
	Game.new_class = "sorceress"
	var main := await _spawn()
	Game.new_class = old
	var p := _game(main).player
	p.level = 30
	p.skills.grant("thunder_strike")
	p.skills.set_slot(0,"thunder_strike")
	return main

func _test_rune_cast() -> void:
	var main := await _mage()
	var g := _game(main)
	var p := g.player
	var def := SkillDB.skill("thunder_strike")
	var book := p.stars
	book.light("echo",30)
	book.assign("echo",def.id,p.class_id)
	book.light("wind",30)
	var c := book.jewels
	c.earn("chime",10)
	c.earn("gale",10)
	c.facets.chime = {"active":[{"key":"hp","tier":2},{"key":"stun","tier":3}]}
	c.facets.gale = {"active":[{"key":"hp","tier":3},{"key":"bind","tier":1}]}
	c.set_stone("pulse","chime",book.lit)
	c.set_stone("wind","gale",book.lit)
	var original := book.to_save()
	var shown := RuneText.sample(p,def,"twin")
	_check(shown.power == "56% × 3 + 32% + 40%" and p.skills.runes.is_empty() and book.to_save() == original,"RUNES: only the last copy receives the tier three bond"+" "+str(shown))
	p.skills.inscribe(def.id,"twin")
	_check(StarText.estimate(p,def,"echo",book.mods(p.stat_bonuses))[1] == shown.power and RuneText.sample(p,def,"").power == "56% × 3 + 69%","RUNES: the atlas uses the live rune and a clear trial does not")
	g.enter_training()
	await _step(5)
	_check(p.try_cast(0) and p._segments.map(func(hit: AttackDef) -> int: return hit.damage) == [56,56,56,32,40],"RUNES: actual five strikes match the panel")
	await _drop(main)

func _test_rune_price() -> void:
	var main := await _mage()
	var g := _game(main)
	var p := g.player
	var def := SkillDB.skill("thunder_strike")
	var other := SkillDB.skill("spark_bolt")
	_check(RuneText.sample(p,def,"surge").cost == "27 MP" and p.mp_cost(def) == 20 and p.mp_cost(other,"surge") == ceili(p.mp_cost(other)*1.35),"RUNES: overcharge quotes a rounded-up price without committing")
	p.skills.inscribe(def.id,"surge")
	g.enter_training()
	await _step(5)
	p.mp = 26.0
	_check(not p.try_cast(0) and p.skills.cooldown_left(def.id) == 0 and p.mp == 26,"RUNES: extra mana is needed up front")
	p.mp = 27.0
	_check(p.try_cast(0) and p.mp == 0 and p._segments.size() == 1 and p._segments[0].damage == 236,"RUNES: paying the adjusted price powers the real hit")
	(g.place as TrainingGround).restart()
	await _step(5)
	p.stars.light("echo",30)
	p.stars.assign("echo",def.id,p.class_id)
	p.stars.light("blood",30)
	_check(RuneText.sample(p,def,"surge").cost == "14 HP" and p.hp_cost(def,"") == 10 and p.mp_cost(def) == 0,"RUNES: blood pact converts the adjusted cost exactly once")
	p.hp = 14
	p.mp = 0
	_check(not p.try_cast(0) and p.hp == 14,"RUNES: overcharge cannot spend the last HP")
	p.hp = 15
	_check(p.try_cast(0) and p.hp == 1 and p.mp == 0,"RUNES: all echoes together cost one HP payment")
	await _drop(main)

func _click(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(4)

func _test_rune_panel() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _mage()
	var g := _game(main)
	var p := g.player
	var ui: CanvasLayer = main.get_node("SkillUI")
	var page: RunePanel = ui._runes
	var lang := I18n.current()
	await _press("toggle_skills")
	await _step(5)
	await _click(ui._rune_button)
	_check(page.visible and _game(main).get_tree().paused and page.selected.id == "thunder_strike" and page.active == "" and page.candidate == "bloom","RUNES UI: the first slotted skill opens in preview")
	await _mouse_click(page.global_position+page.tab(page.choices.find("pursuit")).get_center())
	await _step(4)
	_check(page.current.air != page.preview.air and page.preview.power == "170%" and p.skills.runes.is_empty(),"RUNES UI: changing selection previews the airborne bonus without writing")
	var old := page._apply.text
	await _press("switch_language")
	_check(page._apply.text != old and page.visible and page.candidate == "pursuit","RUNES UI: switching language preserves trial")
	I18n.set_locale(lang)
	await _click(page._apply)
	_check(page.active == "pursuit" and page._apply.disabled and ui._bar_views[0].rune == page.active and p.skills.runes.size() == 1,"RUNES UI: confirm updates both book and hotbar")
	await _mouse_click(page.global_position+page.tab(page.choices.find("twin")).get_center())
	await _step(4)
	await _click(page._apply)
	_check(page.active == "twin" and page.current.power == "116% × 2" and p.skills.runes.size() == 1,"RUNES UI: replace in place")
	await _click(page._clear)
	_check(page.active.is_empty() and page._clear.disabled and p.skills.runes.is_empty() and ui._bar_views[0].rune.is_empty(),"RUNES UI: removal clears the badge")
	await _mouse_click(page.global_position+page.cell(page.roster.find(SkillDB.skill("astral_collapse"))).get_center())
	await _step(4)
	_check(page._apply.disabled and page.selected.id == "astral_collapse" and page.choices.has("tempo"),"RUNES UI: preview a locked skill but forbid inscription")
	await _press("ui_cancel")
	_check(not page.visible and not _game(main).get_tree().paused and ui._window.visible,"RUNES UI: escape returns one level to the skill tree")
	await _press("toggle_skills")
	await _drop(main)
	Game.dev_mode = dev

func _test_rune_equipment() -> void:
	var main := await _mage()
	var g := _game(main)
	var p := g.player
	var def := SkillDB.skill("spark_bolt")
	p.skills.grant(def.id)
	p.skills.set_slot(0,def.id)
	p.skills.inscribe(def.id,"fan")
	g.enter_training()
	await _step(5)
	p.arts._moves[def.id] = {"pattern":"return","range":400}
	p.arts._mods = {"shot_range":25}
	var serial := p.arts._serial
	var sample := RuneText.sample(p,def,"fan")
	var trial: AttackDef = StarText.project(p,def,"",{}).motion
	_check(trial.returning and is_equal_approx(trial.range,500.0) and Projectile.slopes(trial).size() == 3 and sample.reach.contains("500") and sample.reach.contains("°"),"RUNES: preview uses both equipment range and return modifiers")
	_check(serial == p.arts._serial and trial.gear_cast.is_empty(),"RUNES: inspecting a modifier never starts a gear event")
	_check(p.try_cast(0) and p._segments.size() == 1 and p.arts._serial == serial+1,"RUNES: a fan cast starts exactly one gear event")
	if not p._segments.is_empty():
		var shot: AttackDef = p._segments[0]
		_check(shot.damage == trial.damage and shot.returning and is_equal_approx(shot.range,trial.range) and Projectile.slopes(shot) == Projectile.slopes(trial),"RUNES: a modified projectile matches the trial")
	await _drop(main)

func _test_rune_location() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _mage()
	var g := _game(main)
	var p := g.player
	var ui: CanvasLayer = main.get_node("SkillUI")
	var page: RunePanel = ui._runes
	g.enter_training()
	await _step(5)
	var hall := g.place as TrainingGround
	var before := hall.report
	await _press("toggle_skills")
	await _step(4)
	await _click(ui._rune_button)
	await _press("ui_cancel")
	_check(not page.visible and hall.report == before,"RUNES UI: browsing preserves a training round")
	await _click(ui._rune_button)
	await _click(page._apply)
	await _click(page._back)
	_check(not page.visible and hall.report != before and p.skills.rune_for("thunder_strike") == "bloom","RUNES UI: a practice edit starts a fresh round once on close")
	await _press("toggle_skills")
	g.enter_town()
	await _step(4)
	_check(p.skills.runes.is_empty(),"RUNES UI: town restores the original book after a practice edit")
	await g.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE,START,START))
	await _step(4)
	page.open(g)
	_check(g.place is Dungeon and not page.visible and not g.get_tree().paused,"RUNES UI: cannot pause a dungeon for a rune change")
	await _drop(main)
	Game.dev_mode = dev
