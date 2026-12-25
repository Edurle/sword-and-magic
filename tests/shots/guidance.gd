extends "res://tests/capture_base.gd"

## 在同一存档顺序拍接取、地图、过关、回街区和交付。旧版没有定位入口时走原来的开图操作。
func _capture_guidance() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var game := _game(main)
	var p := game.player
	var log := p.quests
	var map: WorldMapUI = main.get_node("WorldMapUI")
	var q: QuestUI = main.get_node("QuestUI")
	var town := game.place as PlaceMap
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	I18n.set_locale("zh_CN")
	p.set_base_class("warrioress")
	var away := Vector2(1222, 88)
	Input.warp_mouse(_to_window(away))
	var shot := func(key: String) -> void:
		await _mouse_move(away)
		await _step(8)
		await _shot("108_" + key)
	var click := func(control: Control) -> void:
		await _mouse_click(control.get_global_rect().get_center())
		await _step(6)
	var locate := func() -> void:
		if q.has_method("route_button"):
			await click.call(q.call("route_button"))
		else:
			await _press("toggle_quests")
			await _press("toggle_world_map")
	await _step(152)
	await _press("toggle_quests")
	await click.call(q.tab_button(1))
	await shot.call("offer")
	await locate.call()
	await shot.call("giver")
	await _press("toggle_world_map")
	town.jump_to(Vector2i.DOWN)
	p.global_position = _npc_of(town.current, "Merchant").global_position + Vector2(151, 22)
	await _step(158)
	await _press("pick_up")
	await _step(6)
	await click.call(q.talk_action(0))
	await click.call(q.talk_leave_button())
	await _step(158)
	await shot.call("hunt")
	await _press("toggle_world_map")
	await shot.call("world")
	await _mouse_click(map.area_center(WorldDB.area("sylvana")))
	await shot.call("suggest")
	await _press("toggle_world_map")
	log.note("kill:slime", 3, p)
	await _step(14)
	await _press("pick_up")
	await _step(5)
	await click.call(q.talk_action(0))
	await click.call(q.talk_action(0))
	await click.call(q.talk_leave_button())
	await _step(162)
	await _press("toggle_quests")
	await click.call(q.tab_button(0))
	await shot.call("book")
	await locate.call()
	await shot.call("dungeon")
	await _mouse_click(map.marker_center(WorldDB.dungeon("crystal_roots")))
	await shot.call("locked")
	if map.has_method("route_button"):
		await click.call(map.call("route_button"))
	else:
		await _mouse_click(map.marker_center(WorldDB.dungeon("forest_trail")))
	if map.has_method("district_button"):
		await click.call(map.call("district_button"))
	await shot.call("gate")
	await _press("toggle_world_map")
	town.jump_to(Vector2i.ZERO)
	await _step(162)
	await shot.call("next")
	town.jump_to(Vector2i.LEFT)
	await _step(162)
	await shot.call("west")
	# 通关镜头走实际首领房的击杀事件。拍摄时固定站位、用时与掉落随机种子。
	var d := await _enter_dungeon(main, WorldDB.dungeon("forest_trail"), _art_layout())
	d.jump_to(d.layout.boss_cell)
	await _step(2)
	_pacify(main)
	seed(127)
	_kill_all(main)
	await _step(5)
	game.run.cleared_at = game.run.started_at + 89.0
	(main.get_node("ClearUI") as ClearUI).show_results(game.run)
	await _step(156)
	await shot.call("clear")
	await _press("toggle_world_map")
	if map.has_method("route_button"):
		await click.call(map.call("route_button"))
	await shot.call("return")
	await _press("toggle_world_map")
	await _press("back_to_town")
	await _settle(main)
	await _step(160)
	await shot.call("road")
	town = game.place as PlaceMap
	town.jump_to(Vector2i.ZERO)
	p.global_position = _npc_of(town.current, "Guard").global_position + Vector2(155, 26)
	await _step(156)
	await shot.call("find")
	await _press("pick_up")
	await _step(5)
	await shot.call("guard")
	await click.call(q.talk_action(0))
	await _step(162)
	if q.talk_open():
		await _press("ui_cancel")
	p.level = 5
	I18n.set_locale("en")
	log.accept(QuestDB.quest("gel_for_the_smith"), p.level, p.class_id)
	p.inventory.take_items("slime_jelly", p.inventory.count_of("slime_jelly"))
	log.track("gel_for_the_smith", true)
	await _step(130)
	await _press("toggle_quests")
	await _step(5)
	await shot.call("english")
	await locate.call()
	await shot.call("material")
	await _drop(main)
	Game.dev_mode = dev
