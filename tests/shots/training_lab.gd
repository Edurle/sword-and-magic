extends "res://tests/capture_base.gd"
## 练习场中的首领三阶段、异常收招和装备追踪。
func _capture_training_lab() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	seed(183)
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
	if not game.enter_training():
		push_error("Training entry failed")
		await _drop(main)
		return
	while game.transitioning:
		await _step(1)
	await _step(4)
	var hall := game.place as TrainingGround
	ui.open(3)
	ui._pick_duel("region", 4)
	ui._pick_duel("boss", 1)
	ui._pick_duel("tier", 2)
	ui._pick_duel("phase", 3)
	await _step(8)
	await _shot("183_picker")
	ui._begin_duel()
	await _step(86)
	await _shot("183_keeper")
	ui.open(0)
	await _step(5)
	await _shot("183_duel")
	ui._ordinary()
	ui._set_choice("target", 1)
	ui._set_choice("formation", 3)
	ui.close()
	var def := ItemDB.item("trophy_crystal_roots")
	hall.try_on(def.slot, def)
	await _step(30)
	p.accuracy = 100
	p.crit_rate = -100
	for m in hall.room.monsters:
		m.ailment_resist = 0
	if not p.try_cast(p.skills.slot_of("searing_ground")):
		push_error("Missing practice opener")
	await _step(44)
	await _shot("183_status")
	ui.open(4)
	ui._set_log(2, false)
	await _step(7)
	await _shot("183_layers")
	ui.close()
	await _step(13)
	await _press("heavy_attack")
	await _step(42)
	ui.open(4)
	ui._set_log(0, false)
	await _step(7)
	await _shot("183_chain")
	ui._set_log(1, false)
	await _step(7)
	await _shot("183_gear")
	ui.close()
	await _drop(main)
	Game.dev_mode = dev
	I18n.set_locale(lang)
