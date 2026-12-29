extends "res://tests/capture_base.gd"
## 训练场借出本职业技能，使用技能窗点击选择。各图都取实际角色和当前星盘数值。
func _capture_job_runes() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	I18n.set_locale("zh_CN")
	for role: String in ["warrioress","archer","steamwright","sorceress"]:
		Game.new_class = role
		seed(200)
		var main := await _spawn(true)
		var g := _game(main)
		var p := g.player
		p.level = 30
		main.get_node("Battle").debug_draw = false
		var ui: CanvasLayer = main.get_node("SkillUI")
		var page: RunePanel = ui._runes
		await _step(170)
		g.enter_training()
		await _settle(main)
		(g.place as TrainingGround).lend_skills()
		if role == "warrioress":
			p.gain_special(p.max_special)
			await _step(4)
		if role == "sorceress":
			p.gain_sigil(0)
		await _press("toggle_skills")
		await _step(5)
		await _click(ui._rune_button)
		match role:
			"warrioress":
				await _preview(page,"shoulder_check","rally")
				await _preview(page,"axe_wheel","reckoning")
				await _preview(page,"plant_axe","reprieve")
			"archer":
				await _preview(page,"whistling_arrow","nock")
				await _preview(page,"sunshaft","shortdraw")
				await _click(page._apply)
				await _preview(page,"sunshaft","rebate")
				I18n.set_locale("en")
				await _snap("rebate_en")
				I18n.set_locale("zh_CN")
			"steamwright":
				await _preview(page,"stoke","kiln")
				await _click(page._apply)
				await _preview(page,"stoke","vent")
				await _preview(page,"pressure_cannon","bank")
			"sorceress":
				await _preview(page,"thunder_strike","spectrum")
				await _click(page._apply)
				await _preview(page,"astral_collapse","cycle")
				await _click(page._apply)
				await _preview(page,"astral_collapse","primer")
		await _click(page._back)
		await _press("toggle_skills")
		await _drop(main)
	Game.dev_mode = dev
	Game.new_class = job
	I18n.set_locale(lang)

func _preview(page: RunePanel, id: String, rune: String) -> void:
	await _mouse_click(page.global_position+page.cell(page.roster.find(SkillDB.skill(id))).get_center())
	await _step(3)
	await _mouse_click(page.global_position+page.tab(page.choices.find(rune)).get_center())
	await _step(3)
	if page.selected.id != id or page.candidate != rune or not page.compare_resource:
		push_error("Missing class rune "+rune)
	await _snap(rune)

func _snap(id: String) -> void:
	await _mouse_move(Vector2(1210,668))
	await _step(5)
	await _shot("200_"+id)

func _click(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(4)
