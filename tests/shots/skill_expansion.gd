extends "res://tests/capture_base.gd"

## 六级角色的四个新招，在苗床用实际快捷键释放。固定血量、站位和资源，保留命中、击退与镜头。
func _capture_skill_expansion() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	# 每项是技能、身前第一名敌人的距离、按键后截取的帧数。
	var kits := {
		"warrioress": [["moon_hook", 221, 13], ["parting_cut", 159, 15], ["bridge_breaker", 185, 33], ["sundering_dusk", 176, 55]],
		"archer": [["wind_snare", 292, 17], ["whistling_arrow", 408, 18], ["canopy_rain", 270, 32], ["sunshaft", 422, 29]],
		"steamwright": [["boiler_ram", 198, 13], ["magnet_core", 233, 18], ["rivet_salvo", 397, 24], ["pressure_cannon", 361, 36]],
	}
	for job: String in kits:
		Game.new_class = job
		seed(1730)
		var main := await _spawn(true)
		var p := _game(main).player
		(main.get_node("Battle") as BattleSpace).debug_draw = false
		I18n.set_locale("zh_CN")
		await _mouse_move(Vector2(1202, 650))
		p.level = 6
		p.skills.add_sp(500)
		var kit: Array = kits[job]
		for n in kit.size():
			var skill: String = kit[n][0]
			p.skills.learn(skill, p.level)
			p.skills.set_slot(n + 1, skill)
		var d := await _enter_dungeon(main, WorldDB.dungeon("forest_trail"))
		d.jump_to(Vector2i(1, 1))
		_pacify(main)
		_hold_still(main)
		d.focus_on(d.room.center)
		for n in kit.size():
			var id: String = kit[n][0]
			var distance: int = kit[n][1]
			var side := -1 if n % 2 else 1
			var at := d.room.center + Vector2((-distance * 0.63 - 48) * side, 35)
			p.global_position = at
			p.facing = side
			p.mp = float(p.max_mp)
			for i in d.room.monsters.size():
				var m := d.room.monsters[i]
				# 单招图不能残留上一镜的裂甲、哨记和灼钉，组合效果由 finishers 组单拍。
				m.reset(at + Vector2((distance + i * 147) * side, [-3, -32, 49][i]))
				m._on_debuffs_changed()
				m.max_hp = 5000
				m.hp = m.max_hp
				m.facing = -side
			await _step(155 if n == 0 else 38)
			seed(1701)
			p.accuracy = 100
			p.crit_rate = -100
			p.special = 0
			p.gain_special(80 if id == "pressure_cannon" else (40 if id == "sunshaft" else 0))
			var action := "skill_%d" % (n + 2)
			await _press(action)
			await _step(kit[n][2])
			await _shot("113_" + id)
			await _step(119)
		await _drop(main)
	Game.dev_mode = dev
