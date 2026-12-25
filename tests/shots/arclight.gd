extends "res://tests/capture_base.gd"

## 真实普攻和首格技能，两个方向。固定站位、关闭敌人 AI 和随机暴击，只有最后一击指定暴击。
func _capture_arclight() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	for job: String in ["warrioress", "archer", "steamwright", "sorceress", "swordsman"]:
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
		d.focus_on(d.room.center)
		for special in [false, true]:
			var side := -1 if special else 1
			var distant := job in ["archer", "steamwright"]
			var at := d.room.center + Vector2((-275 if distant else -126) * side, 35)
			p.global_position = at
			p.facing = side
			for i in d.room.monsters.size():
				var m := d.room.monsters[i]
				m.global_position = at + Vector2(((390 if distant else 168) + i * 171) * side, [-3, -34, 48][i])
				m.facing = -side
			await _step(155 if not special else 30)
			seed(1701)
			p.accuracy = 100
			p.crit_rate = 100 if special and job == "swordsman" else -100
			await _press("skill_1" if special else "attack")
			var frames := 8
			if special:
				frames = {"warrioress": 14, "archer": 17, "steamwright": 11, "sorceress": 12, "swordsman": 12}[job]
			await _step(frames)
			await _shot("112_" + job + ("_skill" if special else ""))
			if special and distant:
				await _step(10 if job == "steamwright" else 7)
				await _shot("112_" + job + "_hit")
			await _step(67)
		await _drop(main)
	Game.dev_mode = dev
