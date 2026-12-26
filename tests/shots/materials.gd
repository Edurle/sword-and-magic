extends "res://tests/capture_base.gd"

## 三种地砖用同一路径、同一机位比对。只在截图房移开障碍、隐藏怪物，横移走正式输入和跟随镜头。
func _capture_materials() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	for row: Array in [["ice", "frostwhisper_wood"], ["forge", "ashen_plain"], ["grove", "forest_trail"]]:
		var demo: String = row[0]
		var duration := 168
		Game.new_class = "warrioress"
		seed(144)
		var main := await _spawn()
		var game := _game(main)
		I18n.set_locale("zh_CN")
		(main.get_node("Battle") as BattleSpace).debug_draw = false
		await _mouse_move(Vector2(1100, 660))
		var d := await _enter_dungeon(main, WorldDB.dungeon(row[1]), _art_layout())
		d.jump_to(Vector2i(2, 0))
		_pacify(main)
		_hold_still(main)
		for n in d.room.world.get_children():
			if n is Obstacle:
				n.position = Vector2(-2300, -1400)
			elif n is Monster:
				n.visible = false
		var p := game.player
		p.global_position = d.room.to_global(Vector2(726, 512))
		p.facing = 1
		d.camera.pin(1.0)
		d.focus_on(d.room.to_global(Vector2(640, 360)))
		await _step(176)
		for tick in duration:
			if tick == 10:
				Input.action_press("move_right")
			if tick == duration - 10:
				Input.action_release("move_right")
			await _step(1)
			if tick == 7 or tick == 82 or tick == 165:
				await _shot("122_%s_%03d" % [demo, tick])
		# 前方留出一段空地，看清脚下与相邻地砖的接边。
		d.camera.pin(1.45)
		d.focus_on(p.global_position + Vector2(105, -100))
		await _step(24)
		await _shot("122_%s_close" % demo)
		await _drop(main)
	I18n.set_locale("en")
	Game.dev_mode = dev
