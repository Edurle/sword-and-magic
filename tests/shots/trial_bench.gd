extends "res://tests/capture_base.gd"
## 两组由战士实际施放技能与重击。每轮重建同一站位，按命中事件和扣费结算，图表不预填数据。
func _capture_trial_bench() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	Game.new_class = "warrioress"
	I18n.set_locale("zh_CN")
	seed(202)
	var main := await _spawn(true)
	var g := _game(main)
	var p := g.player
	var ui := main.get_node("TrainingUI") as TrainingUI
	main.get_node("Battle").debug_draw = false
	await _step(185)
	p.level = 30
	g.enter_training()
	await _settle(main)
	var h := ui.hall
	h.formation = 3
	h.armor = true
	h.lend_skills()
	p.skills.set_slot(0,"searing_ground")
	p.skills.set_slot(1,"flame_slash")
	p.skills.inscribe("searing_ground","haste")
	if not p.kits.record(g,0,"裂地震 · 试作"):
		push_error("Could not record A")
	p.skills.inscribe("searing_ground","surge")
	p.skills.set_slot(1,"bridge_breaker")
	h.try_on("weapon",ItemDB.item("knight_blade"))
	if not p.kits.record(g,1,"重斧 · 试作"):
		push_error("Could not record B")
	await _step(6)
	await _snap("entry")
	await _click(ui._compare)
	var page := ui._page as TrialPanel
	await _click(page._lengths[0])
	await _click(page._arrows[1])
	await _click(page._arrows[3])
	await _click(page._arrows[3])
	await _snap("choose")
	for i in 2:
		page = ui._page as TrialPanel
		await _click(page._starts[i])
		if h.bench.side != i:
			push_error("Trial did not start")
			break
		if i == 0:
			await _snap("ready")
		seed(202)
		p.accuracy = 100
		p.crit_rate = -100
		if not p.try_cast(0):
			push_error("Could not cast opening skill")
		await _step(63)
		if i == 0:
			await _snap("live")
		else:
			await _step(6)
		p.try_cast(1)
		await _step(68)
		for j in 4:
			Input.action_press("heavy_attack")
			await _step(43)
			Input.action_release("heavy_attack")
			await _step(22)
			await _press("heavy_attack")
			await _step(53)
			if j == 1:
				p.try_cast(0)
				await _step(54)
		await _step(14)
		if h.bench.records[i].get("total",0) <= 0:
			push_error("No damage recorded")
		await _click(ui._compare)
		await _snap("single" if i == 0 else "summary")
	page = ui._page as TrialPanel
	await _mouse_move(Vector2(246,437))
	await _step(4)
	await _shot("202_hover")
	await _click(page._changes)
	await _snap("changes")
	await _click(page._sources)
	await _snap("sources")
	I18n.set_locale("en")
	await _snap("english")
	I18n.set_locale("zh_CN")
	await _click(page._stats)
	await _click(page._lengths[1])
	await _snap("align")
	await _click(page._align[0])
	await _click(page._starts[1])
	await _step(5)
	await _click(ui._compare)
	page = ui._page as TrialPanel
	await _snap("cancel")
	await _click(page._starts[1])
	await _click(page._back)
	ui.open(0)
	ui._set_choice("formation",0)
	ui.open(6)
	page = ui._page as TrialPanel
	await _click(page._starts[1])
	seed(202)
	p.accuracy = 100
	p.crit_rate = -100
	p.try_cast(0)
	await _step(70)
	p.try_cast(1)
	await _step(70)
	for j in 4:
		Input.action_press("heavy_attack")
		await _step(43)
		Input.action_release("heavy_attack")
		await _step(22)
		await _press("heavy_attack")
		await _step(55)
	await _click(ui._compare)
	if h.bench.comparable():
		push_error("Different formations should suppress the delta")
	await _snap("mismatch")
	ui.close()
	await _drop(main)
	Game.dev_mode = dev
	Game.new_class = job
	I18n.set_locale(lang)

func _click(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(4)

func _snap(id: String) -> void:
	await _mouse_move(Vector2(1220,663))
	await _step(5)
	await _shot("202_"+id)
