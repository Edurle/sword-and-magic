extends "res://tests/capture_base.gd"
## 跟随出手时钟按键。连击演示从第一击背后切入，截弹由训练对手正常发射。
func _capture_counterplay() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var lang := I18n.current()
	var job := Game.new_class
	Game.new_class = "warrioress"
	seed(189)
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
	p.crit_rate = -100
	hall.active = true
	hall.drill = true
	hall.target = 3
	var cue := main.get_node("HUD")._threat_cue as ThreatCue
	for i in 4:
		hall.restart()
		var m := hall.room.monsters[0]
		m.ai_enabled = false
		m._cooldown = 0
		m.attack = TrainingDB.lesson(hall.cfg.drill[[0,0,3,2][i]]).copy_all()
		m.global_position = p.global_position + Vector2(184,0)
		m.facing = -1
		p.accuracy = 500
		p.crit_rate = -100
		await _step(4)
		m._use_move(p)
		if i == 3:
			p.global_position = m.global_position+Vector2(170,0)
			p.facing = -1
			await _until(func() -> bool: return m._next_segment == 1,50)
			await _step(3)
		elif i > 0:
			await _step(10 if i == 1 else 16)
		await _press("heavy_attack" if i == 2 else "attack")
		await _until(func() -> bool: return p.counter.windows.has(m),39)
		var key: String = ["Interrupted","Counter hit","Armor interrupt","Chain interrupt"][i]
		if not p.counter.windows.has(m) or p.counter.windows[m].key != key:
			push_error("No " + key + " " + str(hall.report.journal.events))
		await _step(5)
		var nameplate: String = ["interrupt","precise","armor","chain"][i]
		await _shot("189_" + nameplate)
		if i == 1:
			await _step(12)
			await _press("attack")
			await _until(func() -> bool: return not p.counter.windows.has(m),38)
			await _step(4)
			await _shot("189_pursuit")
			ui.open(4)
			await _step(3)
			await _shot("189_record")
			ui.close()
	hall.drill = false
	hall.volley = true
	hall.target = 2
	for i in 2:
		hall.restart()
		p.accuracy = 500
		p.facing = 1
		await _step(4)
		if i == 0:
			ui.open(0)
			await _step(3)
			await _shot("189_lesson")
			ui.close()
		await _until(func() -> bool: return not cue.rows.is_empty() and cue.rows[0].text == "Guard or cut",166)
		if i == 0:
			await _step(4)
			await _shot("189_warning")
			await _step(3)
		await _press("attack" if i == 0 else "heavy_attack")
		await _until(func() -> bool: return p.counter.action.get("cut",false),30)
		if not p.counter.action.get("cut",false):
			push_error("Missing intercept " + str(i))
		await _step(6 if i == 0 else 12)
		if i == 0:
			await _shot("189_cut")
		else:
			await _shot("189_return")
			await _until(func() -> bool: return not p.counter.windows.is_empty(),44)
			await _step(5)
			if not hall.report.sources.has("return"):
				push_error("Return did not connect")
			await _shot("189_redirect")
	await _drop(main)
