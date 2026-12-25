extends "res://tests/capture_base.gd"

## 星图师。实机释放四招、四系弹、八种纹章组合。最后一次连续打出四枚属性弹，不预填四色。
func _capture_star_map() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "sorceress"
	seed(1730)
	var main := await _spawn(true)
	var p := _game(main).player
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	I18n.set_locale("zh_CN")
	await _mouse_move(Vector2(1202, 650))
	p.level = 6
	p.skills.add_sp(500)
	var attacks := ["frost_step", "falling_sun", "thunder_orbit", "moon_eater"]
	var bolts := ["ember_bolt", "frost_bolt", "spark_bolt", "shadow_bolt"]
	for id: String in attacks + bolts + ["sigil_burst"]:
		p.skills.learn(id, p.level)
	for i in attacks.size():
		p.skills.set_slot(i, attacks[i])
	p.skills.set_slot(4, "sigil_burst")
	var d := await _enter_dungeon(main, WorldDB.dungeon("forest_trail"))
	d.jump_to(Vector2i(1, 1))
	_pacify(main)
	d.focus_on(d.room.center)
	var ui: CanvasLayer = main.get_node("SkillUI")
	# 镜头、按键索引、距离、采样帧，组合镜头另给初始纹章。
	var moves := [
		["frost_step", 0, 175, 12], ["falling_sun", 1, 334, 22], ["thunder_orbit", 2, 148, 14], ["moon_eater", 3, 366, 29],
		["echo", 4, 165, 17, [0, 0]], ["steam", 4, 182, 17, [0, 1]], ["noon", 4, 156, 18, [0, 2]],
		["coal", 4, 178, 34, [0, 3]], ["glacier", 4, 169, 18, [1, 2]], ["midnight", 4, 182, 17, [1, 3]],
		["plasma", 4, 190, 16, [2, 3]],
		["ember_bolt", 0, 431, 17], ["frost_bolt", 1, 431, 17], ["spark_bolt", 2, 431, 17], ["shadow_bolt", 3, 431, 17],
		["polaris", 4, 217, 18],
	]
	for n in moves.size():
		var move: Array = moves[n]
		var id: String = move[0]
		var slot: int = move[1]
		var distance: int = move[2]
		var side := -1 if n in [1, 3, 6, 9] else 1
		var burst := slot == 4
		var at := d.room.center + Vector2(0 if burst else -distance * 0.66 * side, 32)
		p.global_position = at
		p.facing = side
		if id == "ember_bolt":
			for i in bolts.size():
				p.skills.set_slot(i, bolts[i])
		if id not in bolts.slice(1) and id != "polaris":
			p.mp = float(p.max_mp)
			p.skills.reset_cooldowns()
			p._take_sigils()
		for i in d.room.monsters.size():
			var m := d.room.monsters[i]
			m.max_hp = 5000
			var dx := [distance, -distance, 348][i] as int if burst else distance + i * 145
			m.reset(at + Vector2(dx * side, [-3, -41, 65][i]))
			m.facing = -side if dx > 0 else side
		_hold_still(main)
		await _step(155 if n == 0 else 22)
		if move.size() > 4:
			for element: int in move[4]:
				p.gain_sigil(element)
		seed(1701)
		p.accuracy = 100
		p.magic_crit_rate = -100
		await _step(3)
		if id == "steam":
			await _press("toggle_skills")
			await _mouse_move(ui.bar_slot(4).get_global_rect().get_center())
			await _step(4)
			await _shot("114_book")
			await _press("toggle_skills")
			await _mouse_move(Vector2(1202, 650))
			await _step(4)
		var action := "skill_%d" % (slot + 1)
		await _press(action)
		await _step(move[3])
		await _shot("114_" + id)
		await _step(40 if id in bolts else 126)
	await _drop(main)
	Game.dev_mode = dev
