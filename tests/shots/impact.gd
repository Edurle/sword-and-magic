extends "res://tests/capture_base.gd"

## 同一对手受轻击、回勾、挑飞、落地；再看横扫三名敌人时的飘字。
func _capture_impact() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	for crowd in [false, true]:
		Game.new_class = "warrioress"
		seed(1730)
		var main := await _spawn(true)
		var p := _game(main).player
		var battle: BattleSpace = main.get_node("Battle")
		battle.debug_draw = false
		I18n.set_locale("zh_CN")
		await _mouse_move(Vector2(1202, 650))
		var d := await _enter_dungeon(main, WorldDB.dungeon("forest_trail"))
		d.jump_to(Vector2i(1, 1))
		_pacify(main)
		d.focus_on(d.room.center)
		var at := d.room.center + Vector2(-184, 46)
		p.global_position = at
		p.facing = 1
		for i in d.room.monsters.size():
			var m := d.room.monsters[i]
			m.max_hp = 5000
			var dx := 146 + i * 44 if crowd or i == 0 else 600 + i * 94
			m.reset(at + Vector2(dx, [0, -32, 34][i]))
			m.facing = -1
		_hold_still(main)
		await _step(155)
		seed(1701)
		p.accuracy = 100
		p.crit_rate = 45 if crowd else -100
		var hits: Array[String] = []
		var events: Array[String] = []
		battle.hit_landed.connect(func(a: Entity, _target: Entity, h: Hitbox, _damage: int) -> void:
			if a == p:
				hits.append(h.def.impact.id)
				if not events.has(h.def.impact.id):
					events.append(h.def.impact.id))
		battle.slam_landed.connect(func(_target: Entity) -> void:
			if not events.has("land"):
				events.append("land"))
		var beats := {16: "attack", 27: "attack", 43: "attack" if crowd else "heavy_attack"}
		var age := 0
		for tick in 157:
			var action: String = beats.get(tick, "")
			if action != "":
				Input.action_press(action)
			var before := events.size()
			await _step(1)
			if action != "":
				Input.action_release(action)
			age = 0 if before != events.size() else age + 1
			if not events.is_empty():
				var last := events.back() as String
				if not crowd and age == (5 if last == "land" else 1):
					await _shot("116_" + last)
				if crowd and last == "finisher" and age == 2:
					await _shot("116_crowd")
		print("strikes ", crowd, " ", hits, " ", events)
		if not hits.has("finisher") or (not crowd and not events.has("land")):
			push_error("Incomplete impact sequence")
		await _drop(main)
	Game.dev_mode = dev
