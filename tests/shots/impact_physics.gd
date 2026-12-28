extends "res://tests/capture_base.gd"
## 练习场中的击飞碰撞、墙边反弹、再挑和脱离保护。
func _capture_impact_physics() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	seed(184)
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
	ui.open(0)
	ui._set_choice("formation", TrainingDB.PAIR)
	await _step(7)
	await _shot("184_setup")
	ui.close()
	await _step(8)
	var m := hall.room.monsters[0]
	p.start_attack(SkillDB.attack(SkillDB.skill("plant_axe"),1))
	if not await _until(func() -> bool: return m.motion.collided, 65):
		push_error("Missing front collision")
	await _step(4)
	await _shot("184_crash")
	ui.open(0)
	ui._set_choice("formation", TrainingDB.WALL)
	ui.close()
	await _step(70)
	m = hall.room.monsters[0]
	p.start_attack(SkillDB.attack(SkillDB.skill("plant_axe"),1))
	if not await _until(func() -> bool: return m.motion.bounced, 68):
		push_error("Missing wall bounce")
	await _step(8)
	await _shot("184_wall")
	await _until(func() -> bool: return m.state == Entity.State.DOWN, 42)
	_physics_hit(p, "sky_splitter")
	await _step(10)
	await _shot("184_pickup")
	await _step(6)
	_physics_hit(p, "")
	await _step(7)
	await _shot("184_juggle")
	await _until(func() -> bool: return m.state == Entity.State.DOWN, 52)
	_physics_hit(p, "sky_splitter")
	await _step(6)
	await _shot("184_guard")
	ui.open(4)
	ui._set_log(0, false)
	await _step(6)
	await _shot("184_history")
	ui.close()
	await _drop(main)
	Game.dev_mode = dev
	I18n.set_locale(lang)

func _physics_hit(p: Player, key: String) -> void:
	var move := p.basic_combo[0] if key.is_empty() else SkillDB.attack(SkillDB.skill(key),1)
	var boxes: Array[Hitbox] = [Hitbox.new(p,move)]
	p.battle._resolve(boxes,p.arena,false)
