extends "res://tests/capture_base.gd"
## 三个职业真实按键连段。资源只在首帧前设置，实际能接下一招才输入，不替技能补资源。
func _capture_class_kit() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var routes := [
		["draw", "archer", 130, 0, ["reed_step", "pin_feather", "whistling_arrow", "twin_fang", "hawk_rise", "wind_hunt"], 4, [41,77]],
		["hunt", "archer", 450, 60, ["whistling_arrow", "wild_hunt", "pin_feather", "reed_step", "twin_fang", "wind_snare"], 2, [44,72]],
		["rise", "archer", 148, 10, ["hawk_rise", "wind_hunt", "reed_step", "pin_feather", "whistling_arrow", "twin_fang"], 2, [23,42]],
		["saw", "steamwright", 105, 40, ["stoke", "flywheel", "bleed_step", "arc_welder", "piston_lift", "emergency_brake"], 3, [57,91]],
		["weld", "steamwright", 185, 40, ["arc_welder", "piston_lift", "rivet_salvo", "stoke", "flywheel", "pressure_cannon"], 3, [22,46]],
		["vent", "steamwright", 120, 60, ["stoke", "emergency_brake", "steam_bolt", "bleed_step", "arc_welder", "flywheel"], 3, [34,58]],
		["lance", "sorceress", 119, 0, ["rimefire", "ink_skip", "rune_lance", "eclipse_pair", "sigil_burst", "ember_bolt"], 3, [54,89]],
		["stars", "sorceress", 146, 0, ["rimefire", "eclipse_pair", "sigil_burst", "rune_lance", "ink_skip", "ember_bolt"], 3, [61,97]]
	]
	for row: Array in routes:
		var title: String = row[0]
		Game.new_class = row[1]
		seed(1730)
		var main := await _spawn(true)
		var p := _game(main).player
		var battle: BattleSpace = main.get_node("Battle")
		battle.debug_draw = false
		I18n.set_locale("zh_CN")
		await _mouse_move(Vector2(1202, 650))
		p.level = 6
		p.skills.add_sp(350)
		var kit: Array = row[4]
		for i in SkillBook.SLOT_COUNT:
			p.skills.set_slot(i, "")
		for i in kit.size():
			var id: String = kit[i]
			if not p.skills.is_learned(id):
				p.skills.learn(id, p.level)
			p.skills.set_slot(i, id)
		var d := await _enter_dungeon(main, WorldDB.dungeon("forest_trail"))
		d.jump_to(Vector2i(1, 1))
		_pacify(main)
		_hold_still(main)
		d.focus_on(d.room.center)
		var side := -1 if title in ["hunt", "weld", "lance"] else 1
		var at := d.room.center + Vector2(-(row[2] * 0.57 + 68) * side, 46)
		p.global_position = at
		p.facing = side
		for i in d.room.monsters.size():
			var m := d.room.monsters[i]
			m.max_hp = 8000
			var dx: int = row[2] + 154*i
			if title in ["saw", "vent"]:
				dx = [row[2], -142, 375][i]
			m.reset(at + Vector2(dx * side, [0,-32,22][i]))
			m.facing = -side if dx > 0 else side
		await _step(154)
		seed(1701)
		p.mp = float(p.max_mp)
		p.accuracy = 100
		p.crit_rate = -100
		p.magic_crit_rate = -100
		p.gain_special(row[3])
		var moves := kit.slice(0,row[5])
		var casts: Array[String] = []
		var hits: Array[String] = []
		p.skill_cast.connect(func(def: SkillDef, _rank: int, _heal: int) -> void: casts.append(def.id))
		battle.hit_landed.connect(func(a: Entity, _target: Entity, box: Hitbox, _loss: int) -> void:
			if a == p:
				hits.append(box.def.skill))
		var next := 0
		var cue := 0
		for tick in 166:
			var action := ""
			if next == 0 and tick == 14:
				action = "skill_1"
			elif next > 0 and next == casts.size() and next < moves.size() and p.can_link(SkillDB.skill(moves[next])):
				cue += 1
				if cue == (15 if title == "saw" and next == 2 else 4):
					action = "skill_%d" % (next + 1)
					cue = 0
			if action != "":
				Input.action_press(action)
				next += 1
			await _step(1)
			if action != "":
				Input.action_release(action)
			if tick in row[6]:
				await _shot("131_" + title + str(row[6].find(tick) + 1))
		print("route ", title, " ", casts, " ", hits, " ", p.special, " ", p.sigil_mix())
		if casts != moves or not moves.all(func(id: String) -> bool: return hits.has(id)):
			push_error("Incomplete route " + title)
		await _drop(main)
	Game.dev_mode = dev
