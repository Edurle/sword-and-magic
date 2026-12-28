extends "res://tests/capture_base.gd"
## 练习场中的预按、接技、跳跃追击、撤离和训练记录。
func _capture_cancel_flow() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	seed(185)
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
	hall.lend_skills()
	var kit := ["sky_splitter", "plant_axe", "sundering_dusk", "moon_hook", "flame_slash", "parting_cut"]
	for i in kit.size():
		p.skills.set_slot(i,kit[i])
	await _setup_cast(hall)
	await _start_flow(p)
	await _step(1)
	await _shot("185_open")
	await _press("skill_2")
	await _step(1)
	await _shot("185_buffer")
	await _step(21)
	await _shot("185_skill")
	await _step(88)
	await _setup_cast(hall)
	await _start_flow(p)
	await _press("jump")
	await _until(func() -> bool: return p.height > 89, 38)
	await _shot("185_jump")
	await _step(76)
	await _setup_cast(hall)
	await _start_flow(p)
	await _press("move_left")
	await _press("move_left")
	await _until(func() -> bool: return p.is_dashing(), 32)
	await _step(5)
	await _shot("185_dash")
	await _step(70)
	await _setup_cast(hall)
	p.try_cast(3)
	await _step(4)
	await _press("skill_5")
	await _step(96)
	await _setup_cast(hall, 480)
	p.try_cast(0)
	await _until(func() -> bool: return p.flow.window(p), 28)
	await _press("attack")
	await _step(28)
	ui.open(4)
	ui._set_log(3, false)
	await _step(7)
	var rows := hall.report.journal.transitions()
	if rows.size() != 5 or rows[4].info.mode != "miss" or rows[2].info.target != "dash" or rows[1].info.target != "jump":
		push_error("Missing cancel rows")
	await _shot("185_log")
	ui.close()
	await _drop(main)
	Game.dev_mode = dev
	I18n.set_locale(lang)

func _setup_cast(hall: TrainingGround, gap := 208) -> void:
	var p := hall.p
	p.skills.reset_cooldowns()
	p.mp = p.max_mp
	p.accuracy = 100
	p.facing = 1
	p.global_position = hall._start_point()
	hall.room.monsters[0].global_position = p.global_position + Vector2(gap,0)
	await _step(6)

func _start_flow(p: Player) -> void:
	if not p.try_cast(0) or not await _until(func() -> bool: return p.flow.confirmed, 38):
		push_error("Missing last hit")
