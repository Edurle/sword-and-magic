extends "res://tests/capture_base.gd"
## 四职业实测，遍历每个职业三颗传奇，保留一次实际施放的战斗画面。
func _capture_job_relics() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	I18n.set_locale("zh_CN")
	for pair: Array in [["warrioress","flame_slash"],["archer","whistling_arrow"],["steamwright","steam_bolt"],["sorceress","spark_bolt"]]:
		Game.new_class = pair[0]
		seed(196)
		var main := await _spawn(true)
		var g := _game(main)
		var p := g.player
		p.level = 30
		main.get_node("Battle").debug_draw = false
		g.enter_training()
		await _settle(main)
		var hall := g.place as TrainingGround
		hall.lend_skills()
		p.stars.light("echo",30)
		p.stars.assign("echo",pair[1],p.class_id)
		p.skills.set_slot(0,pair[1])
		var ui: CanvasLayer = main.get_node("SkillUI")
		var atlas: ConstellationUI = ui._atlas
		var box := atlas._gems
		await _step(65)
		await _press("toggle_skills")
		await _step(5)
		await _click(ui._sky)
		await _click(atlas._chest)
		await _click(box._switch)
		await _mouse_click(box.global_position+LegendPage.tab(1).get_center())
		await _step(4)
		await _mouse_click(atlas.chart.global_position+atlas.chart.point("pulse"))
		for n in [2,1,0]:
			await _mouse_click(box.global_position+LegendPage.cell(n).get_center())
			await _step(5)
			await _click(box._action)
			if p.stars.jewels.sockets.get("pulse") != box.id or not p.stars.jewels.class_group().has(box.id):
				push_error("Failed to socket "+box.id)
			await _mouse_move(Vector2(1210,668))
			await _step(6)
			await _shot("196_"+box.id)
		await _click(atlas._close)
		await _press("toggle_skills")
		p.accuracy = 500
		p.magic_crit_rate = -100
		p.crit_rate = -100
		hall.room.monsters[0].global_position = p.global_position + Vector2(235,0)
		await _step(6)
		seed(1961)
		if p.has_special():
			p.special = p.max_special
		if not p.try_cast(0):
			push_error("Relic skill failed "+pair[1])
		await _step(17)
		await _shot("196_hit_"+pair[0])
		await _drop(main)
	Game.dev_mode = dev
	Game.new_class = job
	I18n.set_locale(lang)

func _click(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(4)
