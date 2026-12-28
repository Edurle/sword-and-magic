extends "res://tests/capture_base.gd"
## 同一训练对手展示不同时机和站位，判定与正常地牢共用。
func _capture_attack_tells() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var lang := I18n.current()
	var job := Game.new_class
	Game.new_class = "warrioress"
	seed(188)
	await _lessons()
	Game.new_class = job
	Game.dev_mode = dev
	I18n.set_locale(lang)

func _lessons() -> void:
	var slot := 5
	var main := await _spawn(true)
	var game := _game(main)
	var p := game.player
	var ui := main.get_node("TrainingUI") as TrainingUI
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	I18n.set_locale("zh_CN")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/builds/character_%d.json" % slot))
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
	hall.lend_skills()
	p.attack_speed = 1
	p.cast_speed = 1
	p.accuracy = 100
	p.facing = 1
	p.skills.reset_cooldowns()
	p.mp = p.max_mp
	hall.drill = true
	hall.active = true
	hall.restart()
	await _step(4)
	ui.open(0)
	await _step(3)
	await _shot("188_practice")
	ui.close()
	for i in 7:
		hall.restart()
		var m := hall.room.monsters[0]
		m.ai_enabled = false
		m._cooldown = 0
		m.attack_range = 670
		m.attack = TrainingDB.lesson(hall.cfg.drill[i]).copy_all() if i < 6 else MonsterDB.monster("spindle_cap").skills[0].attack.copy_all()
		m.global_position = p.global_position + Vector2([155,238,230,246,248,233,562][i],0)
		m.accuracy = 500
		m.facing = -1
		await _step(4)
		if not m._use_move(p):
			push_error("Missing lesson %s" % i)
			continue
		await _step([15,22,20,23,29,20,33][i])
		var cue := main.get_node("HUD")._threat_cue as ThreatCue
		if cue.rows.is_empty():
			push_error("Missing marker %s" % i)
		var label: String = ["guard","delay","chain","break","grab","field","shot"][i]
		await _shot("188_" + label)
		if i == 0:
			await _press("defend")
			await _step(2)
			await _shot("188_timing")
		if i == 2:
			await _until(func() -> bool: return m._next_segment == 1,24)
			await _step(5)
			await _shot("188_second")
		if i == 5:
			p.global_position.x += 491
			await _step(4)
			if cue.rows.is_empty() or cue.rows[0].text != "Clear of zone":
				push_error("Unsafe landing")
			await _shot("188_safe")
		if i == 6:
			await _until(func() -> bool: return not cue.rows.is_empty() and cue.rows[0].text == "Guard shot",80)
			if cue.rows.is_empty() or cue.rows[0].text != "Guard shot":
				push_error("Missing approach")
			await _step(5)
			await _shot("188_flight")
	await _drop(main)
