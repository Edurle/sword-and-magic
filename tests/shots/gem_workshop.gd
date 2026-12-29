extends "res://tests/capture_base.gd"
## 通过实际输入拍摄普通珠宝的鉴定、锁定、二选一、训练试铸和首领抵扣。
func _capture_gem_workshop() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	Game.new_class = "sorceress"
	I18n.set_locale("zh_CN")
	seed(197)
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
	gems.earn("chime",10)
	gems.earn("dew",18)
	gems.earn("abyss",3,true)
	gems.earn("ruby",1,true)
	gems.earn("aero",4,true)
	gems.earn("briar",8,true)
	gems.rng.seed = 1974
	await _gem(box,"chime")
	await _click(box._action)
	var page := box.workshop
	await _click(box._forge)
	await _snap("old")
	await _click(page._roll)
	await _snap("identified")
	await _click(page._back)
	await _snap("case")
	gems.earn("chime",3,true)
	await _click(box._forge)
	await _click(page._locks[0])
	await _snap("lock")
	await _click(page._roll)
	await _snap("confirm")
	await _click(page._roll)
	if not page._take.visible:
		push_error("Expected two options")
	await _snap("compare")
	I18n.set_locale("en")
	await _snap("compare_en")
	I18n.set_locale("zh_CN")
	await _click(page._back)
	await _snap("pending")
	await _click(box._forge)
	await _click(page._take)
	await _snap("taken")
	await _click(page._roll)
	await _click(page._roll)
	await _snap("both")
	await _click(page._keep)
	await _click(page._back)
	await _click(atlas._chest)
	await _snap("echo")
	await _click(atlas._close)
	await _press("toggle_skills")
	g.enter_training()
	await _settle(main)
	await _press("toggle_skills")
	await _step(6)
	await _click(ui._sky)
	await _click(atlas._chest)
	await _gem(box,"rime")
	await _click(box._forge)
	await _click(page._roll)
	await _click(page._locks[1])
	await _snap("trial")
	await _click(atlas._close)
	await _drop(main)
	Game.new_class = "sorceress"
	seed(1978)
	main = await _spawn(true)
	g = _game(main)
	_unlock_all(main)
	main.get_node("Battle").debug_draw = false
	g.player.stars.jewels.earn("dew",10,true)
	var def := WorldDB.dungeon("forest_trail")
	await _step(205)
	g.enter_dungeon(def,_art_layout(),WorldDB.difficulty(3))
	await _settle(main)
	var d := g.place as Dungeon
	d.jump_to(d.layout.boss_cell)
	_pacify(main)
	_hold_still(main)
	await _step(168)
	seed(1979)
	g.run.started_at = Engine.get_physics_frames()-4240
	_kill_all(main)
	await _step(181)
	await _snap("credit")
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
	await _shot("197_"+id)

func _click(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(4)
