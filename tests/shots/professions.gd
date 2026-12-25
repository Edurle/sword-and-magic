extends "res://tests/capture_base.gd"

## 同一苗床的四个一级角色。调整初始间距、停怪物 AI，箭、命中与资源都由实际按键产生。
func _capture_professions() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	for job: String in ["archer", "warrioress", "steamwright", "sorceress"]:
		Game.new_class = job
		seed(1730)
		var main := await _spawn(true)
		var p := _game(main).player
		(main.get_node("Battle") as BattleSpace).debug_draw = false
		I18n.set_locale("zh_CN")
		await _mouse_move(Vector2(1202, 650))
		var d := await _enter_dungeon(main, WorldDB.dungeon("forest_trail"))
		d.jump_to(Vector2i(1, 1))
		_pacify(main)
		_hold_still(main)
		var distant := job in ["archer", "steamwright"]
		var at := d.room.center + Vector2(-296 if distant else -166, 35)
		p.global_position = at
		p.facing = 1
		for i in d.room.monsters.size():
			var m := d.room.monsters[i]
			m.global_position = at + Vector2((390 if distant else 168) + i * 154, [-3, -29, 49][i])
			m.facing = -1
		d.focus_on(d.room.center)
		await _step(154)
		seed(1701)
		await _press("attack")
		await _step(11 if distant else 7)
		await _shot("110_" + job)
		match job:
			"archer":
				await _step(19)
				await _press("heavy_attack")
				await _step(46)
				Input.action_press("heavy_attack")
				await _step(56)
				Input.action_release("heavy_attack")
			"warrioress":
				await _press("attack")
				await _step(16)
				await _press("heavy_attack")
				await _step(27)
			"steamwright":
				await _press("skill_1")
				await _step(18)
			"sorceress":
				await _press("attack")
				await _press("heavy_attack")
				await _step(19)
		await _shot("110_" + job + "_end")
		await _drop(main)
	Game.dev_mode = dev
