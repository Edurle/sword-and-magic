extends "res://tests/capture_base.gd"
## 七域静态外观的实机检查。真实 HUD / 关卡 / 怪物，定住 AI 和站位以便比较。
func _capture_realms() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	SaveDB.erase()
	var select: TitleScreen = load("res://scenes/title.tscn").instantiate()
	select.launches = false
	get_tree().root.add_child(select)
	I18n.set_locale("zh_CN")
	select.refresh()
	Input.warp_mouse(_to_window(Vector2(30, 700)))
	await _step(8)
	await _shot("100_title")
	await _press("ui_accept")
	select.name_edit().text_submitted.emit("Aran")
	await _step(4)
	await _shot("100_class")
	select.queue_free()
	await get_tree().process_frame
	var main := await _spawn()
	var game := _game(main)
	I18n.set_locale("zh_CN")
	game.player.set_base_class("warrioress")
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	Input.warp_mouse(_to_window(Vector2(605, 86)))
	await _step(172)
	await _shot("100_market_square")
	await _press("toggle_world_map")
	await _step(6)
	await _shot("100_world")
	var panel: WorldMapUI = main.get_node("WorldMapUI")
	await _mouse_click(panel.area_center(WorldDB.area("sylvana")))
	await _step(6)
	await _shot("100_area")
	await _press("toggle_world_map")
	var town := game.place as PlaceMap
	for cell in [Vector2i(-1,0), Vector2i(1,0), Vector2i(0,-1), Vector2i(0,1), Vector2i(-1,-1), Vector2i(1,-1), Vector2i(-1,1), Vector2i(1,1)]:
		town.jump_to(cell)
		await _step(155)
		await _shot("100_" + town.current.def.id)
	await _drop(main)
	var jobs := ["sorceress", "steamwright", "archer", "sorceress", "warrioress", "sorceress", "archer"]
	var count := 0
	for area: GameData.AreaDef in WorldDB.areas():
		main = await _spawn()
		game = _game(main)
		game.player.set_base_class(jobs[count])
		count += 1
		(main.get_node("Battle") as BattleSpace).debug_draw = false
		var d := await _enter_dungeon(main, area.dungeons[0], _art_layout())
		await _step(165)
		await _shot("102_" + area.id)
		d.jump_to(Vector2i(0, 1))
		_pacify(main)
		_hold_still(main)
		var room := d.room
		game.player.global_position = room.to_global(Vector2(395, 417))
		game.player.facing = 1
		game.camera.focus_on(game.player.global_position)
		for i in room.monsters.size():
			var m: Monster = room.monsters[i]
			var at := Vector2(788, 494)
			if i > 0:
				at = Vector2(1450 + i * 220, 548)
				if i == 1:
					at = Vector2(980, 425)
				elif i == 2:
					at = Vector2(1130, 570)
			m.global_position = room.to_global(at)
			m.facing = -1
		await _step(170)
		await _shot("101_" + area.id)
		await _drop(main)
	I18n.set_locale("en")
	Game.dev_mode = dev

## 回音峡谷实机场景验收。与七域镜头分开，地图仍走正常的地牢入口和房间切换。
func _capture_cloister() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var game := _game(main)
	I18n.set_locale("zh_CN")
	game.player.set_base_class("warrioress")
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	Input.warp_mouse(_to_window(Vector2(44, 50)))
	var d := await _enter_dungeon(main, WorldDB.dungeon("echo_gorge"), _art_layout())
	await _step(165)
	await _shot("103_bridge")
	d.jump_to(Vector2i(0, 1))
	_pacify(main)
	_hold_still(main)
	var room := d.room
	# 分别在左、中、右和前排取景。比较时固定站位，保留本局真实地形、怪物与血条。
	for camera in [["west", 0, 0], ["center", 1280, 0], ["east", 2560, 0], ["floor", 1280, 525]]:
		var origin := Vector2(camera[1], camera[2])
		game.player.global_position = room.to_global(origin + Vector2(406, 519))
		game.player.facing = 1
		var positions := [Vector2(801, 517), Vector2(1042, 429), Vector2(1165, 590)]
		for i in room.monsters.size():
			var m: Monster = room.monsters[i]
			var at := Vector2(128 + (i - 3) * 165, 1020)
			if i < positions.size():
				at = origin + positions[i]
			elif camera[0] == "floor":
				at.y = 390
			m.global_position = room.to_global(at)
			m.facing = -1
		game.camera.focus_on(room.to_global(origin + Vector2(640, 360)))
		await _step(162)
		await _shot("103_" + camera[0])
	d.jump_to(Vector2i.ZERO)
	await _step(165)
	await _shot("103_return")
	await _drop(main)
	I18n.set_locale("en")
	Game.dev_mode = dev
