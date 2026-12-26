extends "res://tests/capture_base.gd"

## 取同一路段的连续镜头。只在截图房把障碍和怪物移出行走路线，人物用正常移动输入，镜头跟随和地面走正式逻辑。
func _capture_paving() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	for row: Array in [["garden", "forest_trail", 1.0, 190], ["hall", "echo_gorge", 1.0, 266], ["kiln", "ashen_plain", 1.45, 177]]:
		var demo: String = row[0]
		var duration: int = row[3]
		Game.new_class = "warrioress"
		seed(142)
		var main := await _spawn()
		var game := _game(main)
		I18n.set_locale("zh_CN")
		(main.get_node("Battle") as BattleSpace).debug_draw = false
		await _mouse_move(Vector2(1100, 660))
		var d := await _enter_dungeon(main, WorldDB.dungeon(row[1]), _art_layout())
		d.jump_to(Vector2i(0, 1) if demo == "hall" else Vector2i(2, 0))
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
		d.camera.pin(row[2])
		d.focus_on(d.room.to_global(Vector2(640, 360)))
		await _step(176)
		for tick in duration:
			if tick == 10:
				Input.action_press("move_right")
			if tick == (169 if demo == "hall" else duration - 13):
				Input.action_release("move_right")
			if demo == "hall" and tick == 180:
				Input.action_press("move_down")
			if demo == "hall" and tick == 245:
				Input.action_release("move_down")
			await _step(1)
			if tick == 7 or tick == 89 or tick == duration - 3 or (demo == "hall" and tick == 169):
				await _shot("121_%s_%03d" % [demo, tick])
		await _drop(main)
	I18n.set_locale("en")
	Game.dev_mode = dev
