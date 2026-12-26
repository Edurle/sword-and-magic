extends "res://tests/capture_base.gd"

## 裂地震留在原地、巡星雷跟随，怪物禁用 AI 后手动触发技能。范围、节拍、命中、回收全走战斗逻辑。
func _capture_fields() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var routes := [
		["quake", "warrioress", "searing_ground", 329, 222],
		["wind", "archer", "wind_snare", 361, 112],
		["core", "steamwright", "magnet_core", 297, 119],
		["stars", "sorceress", "sigil_burst", 136, 93],
		["orbit", "sorceress", "thunder_orbit", 181, 150],
		["spores", "warrioress", "spore_slime", 245, 152],
		["roots", "warrioress", "strangler", 307, 164],
	]
	for row: Array in routes:
		var demo: String = row[0]
		var id: String = row[2]
		var duration: int = row[4]
		var hostile := demo in ["spores", "roots"]
		Game.new_class = row[1]
		seed(1730)
		var main := await _spawn(true)
		var p := _game(main).player
		var battle: BattleSpace = main.get_node("Battle")
		battle.debug_draw = false
		I18n.set_locale("zh_CN")
		await _mouse_move(Vector2(1202, 650))
		p.level = 8
		if not hostile:
			p.skills.add_sp(500)
			if not p.skills.is_learned(id):
				p.skills.learn(id, p.level)
			p.skills.set_slot(0, id)
		var d := await _enter_dungeon(main, WorldDB.dungeon("forest_trail"))
		d.jump_to(Vector2i(1, 1))
		_pacify(main)
		d.focus_on(d.room.center)
		var at := d.room.center + Vector2(-row[3] * 0.56 - 64, 42)
		p.global_position = at
		p.facing = 1
		var foe: Monster
		for i in d.room.monsters.size():
			var m := d.room.monsters[i]
			m.max_hp = 5000
			m.reset(at + Vector2(row[3] + i * 135 - 54, [0, -37, 96][i]))
			m.facing = -1
			if hostile:
				m.visible = false
				m.global_position = at + Vector2(1040 + i * 133, 0)
		if hostile:
			foe = MonsterDB.spawn(id)
			foe.arena = d.room.arena
			foe.ai_enabled = false
			d.room.world.add_child(foe)
			foe.reset(at + Vector2(row[3], 0))
			foe.facing = -1
			foe.accuracy = 100
		_hold_still(main)
		await _step(155)
		seed(1701)
		p.mp = float(p.max_mp)
		p.accuracy = 100
		p.crit_rate = -100
		p.magic_crit_rate = -100
		if demo == "stars":
			p.gain_sigil(1)
			p.gain_sigil(1)
		for tick in duration:
			if tick == 8:
				if hostile:
					foe.start_attack(foe.skills[1 if demo == "spores" else 0])
				else:
					Input.action_press("skill_1")
			if tick == 44:
				if demo == "quake":
					Input.action_press("move_left")
				if demo == "orbit":
					Input.action_press("move_right")
			await _step(1)
			if tick == 8 and not hostile:
				Input.action_release("skill_1")
			if tick == 60:
				Input.action_release("move_left")
				Input.action_release("move_right")
			if tick == (82 if demo == "orbit" else 54):
				await _shot("119_" + demo)
			if demo == "quake" and tick == 24:
				await _shot("119_impact")
			if demo == "quake" and tick in [138, 210]:
				await _shot("119_late" if tick == 138 else "119_clear")
		await _drop(main)
	Game.dev_mode = dev
