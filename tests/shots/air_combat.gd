extends "res://tests/capture_base.gd"
## 空中连段、追身、下砸与三种俯射弹道。
func _capture_air_combat() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var lang := I18n.current()
	for job: String in ["warrioress", "archer", "steamwright", "sorceress"]:
		Game.new_class = job
		seed(186)
		await _play_air(job)
	Game.dev_mode = dev
	I18n.set_locale(lang)

func _play_air(job: String) -> void:
	var slot: int = {"warrioress":5,"archer":7,"steamwright":8,"sorceress":6}[job]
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
	var m := hall.room.monsters[0]
	if job == "warrioress":
		p.skills.set_slot(0, "sky_splitter")
		p.skills.set_slot(1, "moon_hook")
		m.global_position = p.global_position + Vector2(296,0)
		await _step(6)
		if not p.try_cast(0) or not await _until(func() -> bool: return p.flow.confirmed, 36):
			push_error("Missing launch")
		await _press("jump")
		await _until(func() -> bool: return p.height > 65.0, 28)
		await _shot("186_chase")
		await _press("jump")
		await _step(2)
		await _press("attack")
		await _step(4)
		await _press("attack")
		await _until(func() -> bool: return p.aerial.count == 2, 28)
		await _step(4)
		await _press("attack")
		await _shot("186_combo")
		await _until(func() -> bool: return p.aerial.count == 3, 28)
		await _step(6)
		await _press("heavy_attack")
		await _until(func() -> bool: return p.attack_def != null and p.attack_def.plunge and p._next_segment > 0, 40)
		await _step(3)
		await _shot("186_dive")
		await _step(32)
		ui.open(4)
		await _step(6)
		if not hall.report.journal.events.any(func(r: Dictionary) -> bool: return r.kind == "air" and r.info.get("step",0) == 3):
			push_error("Missing third strike")
		await _shot("186_log")
		ui.close()
	else:
		var id: String = {"archer":"pin_feather","steamwright":"arc_welder","sorceress":"rune_lance"}[job]
		p.skills.set_slot(0, id)
		m.global_position = p.global_position + Vector2(523,0)
		if job == "sorceress":
			p.gain_sigil(1)
		await _step(10)
		await _press("jump")
		await _step(9)
		await _press("skill_1")
		if not await _until(func() -> bool: return p._next_segment > 0, 25):
			push_error("Missing form " + id)
		await _step(11)
		await _shot("186_" + job)
	await _drop(main)
