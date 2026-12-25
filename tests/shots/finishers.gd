extends "res://tests/capture_base.gd"

## 苗床六条实机连段，角色和敌人只在开头摆位。按键走真实快捷栏，起手后不改资源和命中。
func _capture_finishers() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var routes := [
		["axe", "warrioress", 227, ["moon_hook", "bridge_breaker", "sundering_dusk"], 0],
		["draw", "archer", 360, ["whistling_arrow", "flying_blade"], 0],
		["bow", "archer", 365, ["whistling_arrow", "sunshaft", "flying_blade"], 40],
		["cannon", "steamwright", 346, ["steam_bolt", "magnet_core", "rivet_salvo", "pressure_cannon"], 0],
		["thaw", "sorceress", 171, ["frost_step", "falling_sun", "sigil_burst"], 0],
		["sword", "swordsman", 140, ["rising_slash", "triple_slash"], 0],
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
		p.skills.add_sp(500)
		var kit: Array = row[3]
		for i in SkillBook.SLOT_COUNT:
			p.skills.set_slot(i, "")
		for i in kit.size():
			var id: String = kit[i]
			if not p.skills.is_learned(id):
				p.skills.learn(id, p.level)
			if id == "rising_slash":
				p.skills.learn(id, p.level)
				p.skills.learn(id, p.level)
			p.skills.set_slot(i, id)
		var d := await _enter_dungeon(main, WorldDB.dungeon("forest_trail"))
		d.jump_to(Vector2i(1, 1))
		_pacify(main)
		d.focus_on(d.room.center)
		var side := -1 if title in ["draw", "cannon"] else 1
		var at := d.room.center + Vector2(-(row[2] * 0.56 + 64) * side, 35)
		p.global_position = at
		p.facing = side
		for i in d.room.monsters.size():
			var m := d.room.monsters[i]
			m.max_hp = 5000
			m.reset(at + Vector2((row[2] + i * 145) * side, [0, -41, 94][i]))
			m.facing = -side
		_hold_still(main)
		await _step(155)
		seed(1701)
		p.mp = float(p.max_mp)
		p.accuracy = 100
		p.crit_rate = -100
		p.magic_crit_rate = -100
		p.special = 0
		p.gain_special(row[4])
		var moves := kit.slice(0, 2) if title == "bow" else kit
		var hits: Array[String] = []
		var casts: Array[String] = []
		battle.hit_landed.connect(func(a: Entity, target: Entity, h: Hitbox, _damage: int) -> void:
			if a == p and (h.finishes.has(target) or (h.def.aerial > 0 and target.is_airborne())):
				hits.append(h.def.skill))
		p.skill_cast.connect(func(def: SkillDef, _rank: int, _heal: int) -> void: casts.append(def.id))
		var next := 0
		var cue := 0
		var tail := -1
		for tick in 164:
			var action := ""
			if next == 0 and tick == 5:
				action = "skill_1"
			elif next > 0 and next < moves.size() and p.can_link(SkillDB.skill(moves[next])):
				cue += 1
				if title == "bow" and cue == 3:
					await _shot("115_ready")
				if cue == 6:
					action = "skill_%d" % (next + 1)
					cue = 0
			if action != "":
				Input.action_press(action)
				next += 1
			await _step(1)
			if action != "":
				Input.action_release(action)
			if title == "axe" and tick == 16:
				await _shot("115_queued")
			if not hits.is_empty():
				tail += 1
				if tail == 5:
					await _shot("115_" + title)
				if tail >= 43:
					break
		print("route ", title, " ", casts, " ", hits)
		if hits.is_empty() or casts != moves:
			push_error("Incomplete route " + title)
		if title == "bow":
			var ui: CanvasLayer = main.get_node("SkillUI")
			await _press("toggle_skills")
			await _mouse_move(ui.bar_slot(0).get_global_rect().get_center())
			await _step(5)
			await _shot("115_skills")
		await _drop(main)
	Game.dev_mode = dev
