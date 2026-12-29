extends "res://tests/capture_base.gd"
## 正式角色从材料查询、锻造、镶嵌到蓄力实战；在训练场替换另外两颗传奇。
func _capture_legends() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	Game.new_class = "sorceress"
	I18n.set_locale("zh_CN")
	seed(195)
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
	var box := atlas._gems
	var gems := p.stars.jewels
	await _click(atlas._chest)
	await _click(box._switch)
	await _snap("locked")
	await _mouse_click(box.global_position+LegendPage.ingredient(1).get_center())
	await _snap("source")
	gems.earn("chime",17)
	gems.earn("gale",4)
	await _gem(box,"chime")
	await _click(box._action)
	await _click(box._switch)
	await _rare(box,2)
	p.stars.light("rain",30)
	p.stars.light("shade",30)
	await _mouse_click(atlas.chart.global_position+atlas.chart.point("shell"))
	await _snap("recipe")
	await _click(box._polish)
	await _snap("confirm")
	await _click(box._polish)
	await _click(box._action)
	await _snap("hour")
	I18n.set_locale("en")
	await _snap("hour_en")
	I18n.set_locale("zh_CN")
	await _click(atlas._chest)
	await _snap("timing")
	await _click(atlas._close)
	await _press("toggle_skills")
	g.enter_training()
	await _settle(main)
	var hall := g.place as TrainingGround
	hall.lend_skills()
	p.skills.set_slot(0,"thunder_strike")
	p.accuracy = 500
	p.magic_crit_rate = -100
	var m := hall.room.monsters[0]
	m.global_position = p.global_position + Vector2(330,0)
	await _step(6)
	seed(1954)
	p.try_cast(0)
	await _step(20)
	if not p.is_casting():
		push_error("Legendary jewel did not extend windup")
	await _shot("195_charge")
	await _step(72)
	await _press("toggle_skills")
	await _step(4)
	await _click(ui._sky)
	await _click(atlas._chest)
	await _click(box._switch)
	await _rare(box,1)
	await _snap("limit")
	await _mouse_click(atlas.chart.global_position+atlas.chart.point("shell"))
	await _click(box._action)
	await _snap("shield")
	await _rare(box,0)
	await _click(box._action)
	await _snap("gore")
	await _click(atlas._special)
	await _click(atlas._seals[2])
	await _snap("conflict")
	await _click(atlas._close)
	await _press("toggle_skills")
	p.accuracy = 500
	p.magic_crit_rate = 500
	m = hall.room.monsters[0]
	m.ailment_resist = 0
	m.global_position = p.global_position + Vector2(330,0)
	await _step(6)
	seed(1955)
	p.try_cast(0)
	await _step(33)
	await _shot("195_bleed")
	await _drop(main)
	Game.dev_mode = dev
	Game.new_class = job
	I18n.set_locale(lang)

func _rare(box: JewelPanel, index: int) -> void:
	await _mouse_click(box.global_position+LegendPage.cell(index).get_center())
	await _step(4)

func _gem(box: JewelPanel, key: String) -> void:
	await _mouse_click(box.global_position+JewelPanel.cell(JewelDB.catalog.keys().find(key)).get_center())
	await _step(4)

func _snap(id: String) -> void:
	await _mouse_move(Vector2(1210,668))
	await _step(6)
	await _shot("195_"+id)

func _click(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(4)
