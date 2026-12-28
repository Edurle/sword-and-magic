extends "res://tests/capture_base.gd"
## 训练入口、换装、怪物和对照表。用相同技能的两次实战生成报告。
func _capture_training() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	seed(182)
	var lang := I18n.current()
	var main := await _spawn(true)
	var game := _game(main)
	var p := game.player
	var ui := main.get_node("TrainingUI") as TrainingUI
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	I18n.set_locale("zh_CN")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/builds/character_5.json"))
	p.apply_save(SaveDB.sanitize(raw).player)
	_unlock_all(main)
	for achievement in AchievementDB.achievements():
		p.quests.achieved[achievement.id] = true
	await _mouse_move(Vector2(1152, 521))
	await _step(219)
	await _shot("182_town")
	if not game.enter_training():
		push_error("Training entry failed")
		await _drop(main)
		return
	while game.transitioning:
		await _step(1)
	await _step(4)
	var hall := game.place as TrainingGround
	ui.open(0)
	ui._set_choice("target", 1)
	ui._set_choice("formation", 3)
	await _step(6)
	await _shot("182_setup")
	ui.close()
	await _step(55)
	var shot := func() -> void:
		p.accuracy = 100
		p.crit_rate = -100
		for m in hall.room.monsters:
			m.ailment_resist = 0
		if not p.try_cast(p.skills.slot_of("searing_ground")):
			push_error("Missing practice opener")
		await _step(57)
		await _press("heavy_attack")
		await _step(26)
	await shot.call()
	await _step(80)
	ui.open(1)
	var def := ItemDB.item("trophy_crystal_roots")
	ui._select(def.slot, floori(hall.rack(def.slot).find(def) / float(TrainingUI.PAGE)))
	ui._wear(def)
	await _step(8)
	await _shot("182_rack")
	ui.close()
	await _step(8)
	await shot.call()
	await _shot("182_fight")
	await _step(7)
	await _step(80)
	ui.open(2)
	await _step(6)
	await _shot("182_report")
	ui.close()
	await _step(8)
	ui.open(0)
	ui._set_choice("target", 4)
	ui._set_choice("formation", 2)
	ui._set_choice("active", 1)
	ui.close()
	await _step(48)
	await _shot("182_spar")
	await _drop(main)
	Game.dev_mode = dev
	I18n.set_locale(lang)
