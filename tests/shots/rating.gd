extends "res://tests/capture_base.gd"
## 训练按键实拍。结算在真实地牢用固定技巧序列构造高分与满分样本，不改玩家存档。
func _capture_rating() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var lang := I18n.current()
	var job := Game.new_class
	Game.new_class = "warrioress"
	seed(190)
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
	hall.drill = true
	hall.active = true
	hall.target = 3
	hall.restart()
	var m := hall.room.monsters[0]
	m.ai_enabled = false
	m._cooldown = 0
	m.global_position = p.global_position+Vector2(184,0)
	p.accuracy = 500
	p.crit_rate = -100
	await _step(5)
	m._use_move(p)
	await _step(10)
	await _press("attack")
	await _until(func() -> bool: return p.counter.windows.has(m),30)
	await _step(5)
	if hall.report.rating.latest != "precision":
		push_error("Missing precision points")
	await _shot("190_break")
	await _step(12)
	await _press("attack")
	await _until(func() -> bool: return not p.counter.windows.has(m),38)
	await _step(4)
	if hall.report.rating.score != 27:
		push_error("Missing pursuit or second basic")
	await _shot("190_opening")
	ui.open(5)
	await _step(4)
	await _shot("190_first")
	ui.close()
	hall.active = false
	hall.drill = false
	hall.target = 0
	hall.restart()
	m = hall.room.monsters[0]
	p.skills.set_slot(0,"sky_splitter")
	p.skills.set_slot(1,"moon_hook")
	p.accuracy = 500
	p.crit_rate = -100
	m.global_position = p.global_position+Vector2(296,0)
	await _step(6)
	if not p.try_cast(0) or not await _until(func() -> bool: return p.flow.confirmed,36):
		push_error("Missing launch")
	await _press("jump")
	await _until(func() -> bool: return p.height > 65.0,28)
	await _press("jump")
	await _step(2)
	await _press("attack")
	await _step(4)
	await _press("attack")
	await _until(func() -> bool: return p.aerial.count == 2,28)
	await _step(4)
	await _press("attack")
	await _shot("190_air")
	await _until(func() -> bool: return p.aerial.count == 3,28)
	await _step(6)
	await _press("heavy_attack")
	await _until(func() -> bool: return p.attack_def != null and p.attack_def.plunge and p._next_segment > 0,40)
	await _step(5)
	await _shot("190_dive")
	await _step(31)
	if hall.report.rating.points[2] <= 0 or hall.previous.rating.points[4] <= 0:
		push_error("Missing round card")
	ui.open(5)
	await _step(5)
	await _shot("190_compare")
	var plates := ui._page.get_children().filter(func(c: Node) -> bool: return c is RatingPlaque)
	var top := plates[0] as RatingPlaque
	await _mouse_move(top.global_position+top.section(4).get_center())
	await _step(3)
	if top.selected != 4 or not plates[1].detail().contains("+14"):
		push_error("Missing drill-down")
	await _shot("190_detail")
	await _mouse_move(Vector2(1202,578))
	ui.close()
	I18n.set_locale("en")
	await _step(6)
	ui.open(5)
	await _step(5)
	await _shot("190_english")
	ui.close()
	I18n.set_locale("zh_CN")
	await _press("back_to_town")
	await _settle(main)
	var d := await _enter_dungeon(main,WorldDB.dungeon("forest_trail"),_art_layout())
	d.jump_to(d.layout.boss_cell)
	_pacify(main)
	_hold_still(main)
	p.global_position = d.room.center-Vector2(211,0)
	p.facing = 1
	d.focus_on(d.room.center)
	await _step(159)
	var r := game.run.rating
	for i in 9:
		r.pressure(i+1)
	for key: String in ["guard","riposte","precision","link","follow","switch"]:
		r.earn(key)
	seed(1923)
	_kill_all(main)
	await _step(180)
	var board := main.get_node("ClearUI") as ClearUI
	if not game.run.finished() or not board.is_open() or not board._rating.visible:
		push_error("Missing grade on clear")
	game.run.cleared_at = game.run.started_at + 85 * Engine.physics_ticks_per_second
	board.show_results(game.run)
	await _step(5)
	await _shot("190_result")
	await _mouse_click(board._pick_all.get_global_rect().get_center())
	await _mouse_move(Vector2(1214,618))
	await _step(29)
	if r.score != 83 or game.run.loot.is_empty():
		push_error("Missing loot or changed rating")
	await _shot("190_reward")
	I18n.set_locale("en")
	await _step(7)
	await _shot("190_result_en")
	I18n.set_locale("zh_CN")
	# 另起一张已结算的空白成绩单，复核最高档与列宽。
	var full := RunLog.new(d.def,d.difficulty,p.level)
	for i in 12:
		full.rating.pressure(i+1)
	for key: String in ["guard","riposte","precision","link","pursuit","switch","trap"]:
		full.rating.earn(key)
	full.add_exp(game.run.exp)
	full.add_gold(game.run.gold)
	for id: String in game.run.loot:
		full.add_loot(id,game.run.loot_count(id))
	full.finish()
	full.cleared_at = full.started_at+71*Engine.physics_ticks_per_second
	board.show_results(full)
	await _step(5)
	await _shot("190_top")
	await _drop(main)
