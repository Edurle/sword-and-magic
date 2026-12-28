extends "res://tests/capture_base.gd"
## 实点通路、三种改型、换职业和训练场实招。截图从空角色开始，不读正式存档。
func _capture_constellations() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	Game.new_class = "sorceress"
	I18n.set_locale("zh_CN")
	seed(192)
	var main := await _spawn(true)
	var game := _game(main)
	var p := game.player
	var ui: CanvasLayer = main.get_node("SkillUI")
	var atlas: ConstellationUI = ui._atlas
	main.get_node("Battle").debug_draw = false
	await _step(192)
	await _press("toggle_skills")
	await _snap("entry")
	await _click(ui._sky)
	await _snap("first")
	await _click(atlas._action)
	await _snap("preset")
	await _click(atlas._close)
	p.level = CharacterDB.max_level()
	p.skills.grant("thunder_strike")
	p.skills.set_slot(0,"thunder_strike")
	for id: String in ["needle","prism","arc","storm"]:
		p.stars.light(id,p.level)
	await _click(ui._sky)
	await _snap("echo")
	await _pick(atlas,"prism")
	await _snap("prism")
	await _click(atlas._summary)
	await _snap("total")
	await _pick(atlas,"focus")
	await _snap("focus")
	await _pick(atlas,"bind")
	await _snap("bind")
	I18n.set_locale("en")
	await _snap("bind_en")
	I18n.set_locale("zh_CN")
	await _click(atlas._close)
	await _press("toggle_skills")
	game.enter_training()
	await _settle(main)
	var hall := game.place as TrainingGround
	hall.lend_skills()
	p.skills.set_slot(0,"thunder_strike")
	await _press("toggle_skills")
	await _step(6)
	await _click(ui._sky)
	await _pick(atlas,"echo")
	await _snap("trial")
	await _click(atlas._close)
	await _press("toggle_skills")
	await _step(6)
	p.accuracy = 500
	p.magic_crit_rate = -100
	hall.room.monsters[0].global_position = p.global_position + Vector2(330,0)
	await _step(4)
	# 开场场景会用到随机数，在这一发施放前固定逐段感电的判定次序。
	seed(1923)
	p.try_cast(0)
	await _step(28)
	await _shot("192_strike")
	await _drop(main)
	for id: String in ["warrioress","archer","steamwright"]:
		Game.new_class = id
		seed(192)
		main = await _spawn(true)
		await _step(165)
		ui = main.get_node("SkillUI")
		atlas = ui._atlas
		await _press("toggle_skills")
		await _step(6)
		await _click(ui._sky)
		await _pick(atlas,"bind" if id == "warrioress" else "focus" if id == "archer" else "echo")
		await _click(atlas._tiles[1 if id == "warrioress" else 2])
		await _snap(id)
		await _click(atlas._close)
		await _drop(main)
	Game.dev_mode = dev
	Game.new_class = job
	I18n.set_locale(lang)

func _pick(atlas: ConstellationUI, id: String) -> void:
	await _mouse_click(atlas.chart.global_position+atlas.chart.point(id))
	await _step(4)

func _snap(id: String) -> void:
	await _mouse_move(Vector2(1210,668))
	await _step(8)
	await _shot("192_"+id)

func _click(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(6)
