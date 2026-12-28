extends "res://tests/capture_base.gd"
## 五颗特殊星、职业预览与同一角色在训练场的实际施放。各回合在出手前重新固定随机序列。
func _capture_special_stars() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	Game.new_class = "sorceress"
	I18n.set_locale("zh_CN")
	seed(193)
	var main := await _spawn(true)
	var g := _game(main)
	var p := g.player
	p.level = 30
	p.skills.grant("thunder_strike")
	p.skills.grant("void_rift")
	p.skills.set_slot(0,"thunder_strike")
	p.skills.set_slot(1,"void_rift")
	p.stars.light("echo",p.level)
	p.stars.assign("echo","thunder_strike",p.class_id)
	var ui: CanvasLayer = main.get_node("SkillUI")
	var atlas: ConstellationUI = ui._atlas
	main.get_node("Battle").debug_draw = false
	await _step(192)
	await _press("toggle_skills")
	await _step(5)
	await _click(ui._sky)
	await _click(atlas._special)
	await _snap("blood")
	await _click(atlas._action)
	await _click(atlas._seals[1])
	await _snap("ward")
	await _click(atlas._seals[2])
	await _click(atlas._action)
	await _snap("wound")
	I18n.set_locale("en")
	await _snap("wound_en")
	I18n.set_locale("zh_CN")
	await _click(atlas._seals[4])
	await _snap("relay")
	await _mouse_click(atlas.chart.global_position+atlas.chart.point("drift"))
	await _snap("drift")
	await _click(atlas._action)
	await _click(atlas._summary)
	await _snap("overview")
	await _mouse_click(atlas.chart.global_position+atlas.chart.point("echo"))
	await _snap("cost")
	await _click(atlas._close)
	await _press("toggle_skills")
	g.enter_training()
	await _settle(main)
	var hall := g.place as TrainingGround
	hall.lend_skills()
	p.skills.set_slot(0,"thunder_strike")
	p.skills.set_slot(1,"void_rift")
	p.accuracy = 500
	p.magic_crit_rate = 500
	var m := hall.room.monsters[0]
	m.ailment_resist = 0
	m.global_position = p.global_position + Vector2(330,0)
	await _step(6)
	seed(1934)
	p.try_cast(0)
	await _step(28)
	await _shot("193_critical")
	hall.restart()
	p.accuracy = 500
	p.magic_crit_rate = -100
	hall.room.monsters[0].global_position = p.global_position + Vector2(385,0)
	await _step(10)
	seed(1935)
	p.try_cast(1)
	await _step(25)
	await _shot("193_rift")
	Input.action_press("move_right")
	await _step(36)
	Input.action_release("move_right")
	await _step(4)
	await _shot("193_walking")
	await _drop(main)
	Game.dev_mode = dev
	Game.new_class = job
	I18n.set_locale(lang)

func _snap(id: String) -> void:
	await _mouse_move(Vector2(1210,668))
	await _step(6)
	await _shot("193_"+id)

func _click(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(4)
