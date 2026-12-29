extends "res://tests/capture_base.gd"
## 正式技能窗、临时训练、配置前后和实际散射。与实战一样使用职业技能和镶孔。
func _capture_skill_runes() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	I18n.set_locale("zh_CN")
	for role: String in ["sorceress","warrioress","steamwright","archer"]:
		Game.new_class = role
		seed(199)
		var main := await _spawn(true)
		var g := _game(main)
		var p := g.player
		p.level = 30
		var id: String = {"sorceress":"thunder_strike","warrioress":"axe_wheel","steamwright":"magnet_core","archer":"whistling_arrow"}[role]
		p.skills.grant(id)
		p.skills.set_slot(0,id)
		main.get_node("Battle").debug_draw = false
		var ui: CanvasLayer = main.get_node("SkillUI")
		var page: RunePanel = ui._runes
		if role == "sorceress":
			var book := p.stars
			book.light("echo",30)
			book.assign("echo",id,p.class_id)
			book.light("wind",30)
			book.light("blood",30)
			var c := book.jewels
			c.earn("chime",10)
			c.earn("gale",10)
			c.facets.chime = {"active":[{"key":"hp","tier":2},{"key":"stun","tier":3}]}
			c.facets.gale = {"active":[{"key":"hp","tier":3},{"key":"bind","tier":1}]}
			c.set_stone("pulse","chime",book.lit)
			c.set_stone("wind","gale",book.lit)
			for skill: String in ["void_rift","spark_bolt","ice_blades","thunder_orbit"]:
				p.skills.grant(skill)
			p.skills.inscribe("ice_blades","bloom")
			p.skills.inscribe("spark_bolt","fan")
		await _step(192)
		if role == "steamwright":
			g.enter_training()
			await _settle(main)
			(g.place as TrainingGround).lend_skills()
			p.skills.set_slot(0,id)
		await _press("toggle_skills")
		await _step(5)
		if role == "sorceress":
			await _snap("skills")
		await _click(ui._rune_button)
		if not page.visible or page.selected.id != id:
			push_error("Wrong opening selection for "+role)
			return
		match role:
			"sorceress":
				await _choose(page,"twin")
				await _snap("twin")
				I18n.set_locale("en")
				await _snap("twin_en")
				I18n.set_locale("zh_CN")
				await _click(page._apply)
				await _snap("applied")
				await _choose(page,"surge")
				await _snap("surge")
				await _skill(page,"void_rift")
				await _choose(page,"tempo")
				await _snap("tempo")
				await _skill(page,"astral_collapse")
				await _snap("locked")
			"warrioress":
				await _snap("bloom")
				await _choose(page,"pursuit")
				await _snap("pursuit")
			"steamwright":
				await _choose(page,"haste")
				await _snap("haste")
			"archer":
				await _snap("fan")
				await _click(page._apply)
		await _click(page._back)
		await _press("toggle_skills")
		if role == "sorceress":
			await _mouse_move(ui._bar_views[0].get_global_rect().get_center())
			await _step(15)
			await _shot("199_tip")
		if role == "archer":
			g.enter_training()
			await _settle(main)
			var hall := g.place as TrainingGround
			hall.room.monsters[0].global_position = p.global_position + Vector2(580,0)
			p.facing = 1
			await _step(6)
			seed(1994)
			if p.skills.rune_for(id) != "fan" or not p.try_cast(0):
				push_error("Failed to cast Fan shot")
			await _step(22)
			await _shot("199_arrows")
		await _drop(main)
	Game.dev_mode = dev
	Game.new_class = job
	I18n.set_locale(lang)

func _skill(page: RunePanel, id: String) -> void:
	await _mouse_click(page.global_position+page.cell(page.roster.find(SkillDB.skill(id))).get_center())
	await _step(4)

func _choose(page: RunePanel, id: String) -> void:
	await _mouse_click(page.global_position+page.tab(page.choices.find(id)).get_center())
	await _step(4)

func _snap(id: String) -> void:
	await _mouse_move(Vector2(1210,668))
	await _step(6)
	await _shot("199_"+id)

func _click(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(4)
