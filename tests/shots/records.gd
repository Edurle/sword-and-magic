extends "res://tests/capture_base.gd"
## 同一关卡两个难度，地图实点追踪。用固定的前次纪录、计时和技巧事件验证通关对比与复刷。
func _capture_records() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var lang := I18n.current()
	I18n.set_locale("zh_CN")
	seed(191)
	var main := await _spawn()
	var game := _game(main)
	var p := game.player
	var map := main.get_node("WorldMapUI") as WorldMapUI
	var clear := main.get_node("ClearUI") as ClearUI
	var battle := main.get_node("Battle") as BattleSpace
	battle.debug_draw = false
	p.set_base_class("warrioress")
	_unlock_all(main)
	var def := WorldDB.dungeon("forest_trail")
	var level := WorldDB.difficulty(0)
	var before := RunLog.new(def,level,p.level)
	game.records.begin(before)
	before.rating.peak = 29
	before.rating.injured = true
	before.rating.earn("opening")
	before.rating.earn("opening")
	before.rating.score = 66
	before.finish()
	before.cleared_at = before.started_at + 5517
	game.records.settle(before)
	await _step(211)
	game.open_world_map("sylvana")
	await _step(7)
	map._select_dungeon(def)
	await _step(5)
	await _snap("entry")
	await _click(map._challenge)
	await _snap("empty")
	await _click(map.chip(0))
	await _snap("history")
	await _mouse_click(map._records.global_position+map._records.area("riposte").get_center())
	await _snap("pinned")
	I18n.set_locale("en")
	await _snap("history_en")
	I18n.set_locale("zh_CN")
	await _click(map._records._back)
	await _snap("ready")
	map.close()
	game.enter_dungeon(def,_art_layout(),level)
	await _settle(main)
	var d := game.place as Dungeon
	d.jump_to(d.layout.boss_cell)
	_pacify(main)
	_hold_still(main)
	p.global_position = d.room.center-Vector2(211,0)
	p.facing = 1
	d.focus_on(d.room.center)
	await _step(165)
	if game.run.tracked != "riposte":
		push_error("Map tracking did not reach the run")
	var r := game.run.rating
	for i in 9:
		r.pressure(i+1)
	for key: String in ["guard","precision","link","follow","switch","riposte"]:
		r.earn(key)
	battle.combo.add(21)
	game.judge.flash = 2.2
	await _snap("progress")
	r.earn("riposte")
	await _snap("complete")
	seed(1923)
	game.run.started_at = Engine.get_physics_frames()-4960
	_kill_all(main)
	await _step(181)
	await _snap("summary")
	await _click(clear._review)
	await _snap("compare")
	I18n.set_locale("en")
	await _snap("compare_en")
	I18n.set_locale("zh_CN")
	await _click(clear._review)
	await _click(clear._pick_all)
	await _step(19)
	await _click(clear._review)
	await _snap("collected")
	await _click(clear._choose)
	await _step(9)
	await _click(map.chip(0))
	await _click(map._challenge)
	await _snap("updated")
	await _drop(main)
	I18n.set_locale(lang)
	Game.dev_mode = dev

func _snap(id: String) -> void:
	await _mouse_move(Vector2(1210,668))
	await _step(8)
	await _shot("191_"+id)

func _click(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(6)
