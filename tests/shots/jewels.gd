extends "res://tests/capture_base.gd"
## 同一角色从收集、镶嵌到星路联动，另起一局验证地图和首领奖励。
func _capture_jewels() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	Game.new_class = "sorceress"
	I18n.set_locale("zh_CN")
	seed(194)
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
	await _snap("empty")
	gems.earn("chime",9)
	gems.earn("dew",17)
	gems.earn("amber",4)
	gems.earn("ruby",1)
	await _gem(box,"chime")
	await _snap("preview")
	await _click(box._action)
	await _click(box._polish)
	await _snap("dust")
	await _click(box._polish)
	await _snap("chime")
	await _click(atlas._chest)
	await _snap("echo")
	p.stars.light("ward",30)
	p.stars.light("shade",30)
	await _click(atlas._chest)
	await _gem(box,"amber")
	await _mouse_click(atlas.chart.global_position+atlas.chart.point("shell"))
	await _snap("exchange")
	I18n.set_locale("en")
	await _snap("exchange_en")
	I18n.set_locale("zh_CN")
	await _gem(box,"dew")
	await _click(box._action)
	await _snap("dew")
	await _click(atlas._special)
	await _click(atlas._seals[1])
	await _snap("ward")
	await _click(atlas._close)
	await _press("toggle_skills")
	g.enter_training()
	await _settle(main)
	await _press("toggle_skills")
	await _step(6)
	await _click(ui._sky)
	await _click(atlas._chest)
	await _gem(box,"aero")
	await _mouse_click(atlas.chart.global_position+atlas.chart.point("wind"))
	await _snap("training")
	await _click(atlas._close)
	await _drop(main)
	seed(1947)
	Game.new_class = "sorceress"
	main = await _spawn(true)
	g = _game(main)
	_unlock_all(main)
	g.cleared["forest_trail"] = 3
	main.get_node("Battle").debug_draw = false
	var map := main.get_node("WorldMapUI") as WorldMapUI
	g.player.stars.jewels.earn("dew",8)
	var def := WorldDB.dungeon("forest_trail")
	await _step(205)
	g.open_world_map("sylvana")
	await _step(7)
	map._select_dungeon(def)
	await _click(map.chip(3))
	await _snap("map")
	map.close()
	g.enter_dungeon(def,_art_layout(),WorldDB.difficulty(3))
	await _settle(main)
	var d := g.place as Dungeon
	d.jump_to(d.layout.boss_cell)
	_pacify(main)
	_hold_still(main)
	await _step(168)
	seed(1948)
	g.run.started_at = Engine.get_physics_frames()-4240
	_kill_all(main)
	await _step(181)
	await _snap("results")
	I18n.set_locale("en")
	await _snap("results_en")
	await _drop(main)
	Game.dev_mode = dev
	Game.new_class = job
	I18n.set_locale(lang)

func _gem(box: JewelPanel, key: String) -> void:
	await _mouse_click(box.global_position+JewelPanel.cell(JewelDB.catalog.keys().find(key)).get_center())
	await _step(4)

func _snap(id: String) -> void:
	await _mouse_move(Vector2(1210,668))
	await _step(6)
	await _shot("194_"+id)

func _click(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(4)
