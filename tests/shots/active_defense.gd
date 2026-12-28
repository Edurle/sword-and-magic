extends "res://tests/capture_base.gd"
## 四职业主动防御。对练靶在固定拍点出招，玩家按正式按键防御和反击。
func _capture_active_defense() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var lang := I18n.current()
	for job: String in ["warrioress", "archer", "steamwright", "sorceress"]:
		Game.new_class = job
		seed(187)
		await _play_defense(job)
	Game.dev_mode = dev
	I18n.set_locale(lang)

func _play_defense(job: String) -> void:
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
	m.global_position = p.global_position + Vector2(188,0)
	m.facing = -1
	m.accuracy = 100
	if job == "steamwright":
		p.special = 65
	await _step(15)
	if job == "archer":
		Input.action_press("move_left")
	await _press("defend")
	Input.action_release("move_left")
	_attack(hall)
	await _step(2)
	if p.reversal.reply == 0:
		push_error("Missing reply " + job)
	if job == "warrioress":
		await _shot("187_parry")
	elif job == "archer":
		await _shot("187_step")
	if job == "archer" or job == "sorceress":
		m.global_position.x = p.global_position.x + 484
	await _press("attack")
	await _until(func() -> bool: return p.attack_def != null and p.attack_def.riposte and p._next_segment > 0, 24)
	await _step(4 if job in ["warrioress","steamwright"] else 8)
	await _shot("187_" + job)
	await _step(46)
	if not hall.report.sources.has("riposte"):
		push_error("Missing counter hit " + job)
	if job == "warrioress":
		m.global_position = p.global_position + Vector2(181,0)
		m.facing = -1
		p.shields.clear()
		_attack(hall, true)
		await _step(3)
		Input.action_press("move_left")
		await _press("defend")
		Input.action_release("move_left")
		await _step(5)
		if p.reversal.mode != ActiveDefense.Mode.ROLL:
			push_error("Missing roll")
		await _shot("187_tech")
		await _step(30)
		ui.open(4)
		await _step(5)
		await _shot("187_log")
		ui.close()
	await _drop(main)

func _attack(hall: TrainingGround, knockdown := false) -> void:
	var move := AttackDef.make({"box":Rect2(-20,0,361,304),"stun":0.36,"damage":60,"knockback":200,
		"down":0.7 if knockdown else 0.0,"elements":[AttackDef.Element.ICE]})
	var m := hall.room.monsters[0]
	hall.p.battle._resolve([Hitbox.new(m,move)],hall.p.arena,false)
