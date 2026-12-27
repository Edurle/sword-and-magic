extends "res://tests/harness.gd"

## 沿用没有新技能的旧技能书。从学习、存取、装栏一路到真实命中，不能只看表中有这一行。
func _test_skill_hunts() -> void:
	var old_dev := Game.dev_mode
	var original_class := Game.new_class
	var locale := I18n.current()
	Game.dev_mode = false
	var kits := {
		"warrioress": ["bell_cleave", "rampart_crash"],
		"archer": ["gale_nock", "talon_dive"],
		"steamwright": ["turbine_shot", "piston_dump"],
		"sorceress": ["astral_seed", "astral_collapse"]
	}
	var icons := {}
	for job: String in kits:
		Game.new_class = job
		var main := await _spawn_main()
		await _clear_field(main)
		var p := _player(main)
		var book := p.skills
		var kit: Array = kits[job]
		var battle: BattleSpace = main.get_node("Battle")
		var ui: CanvasLayer = main.get_node("SkillUI")
		p.level = 6
		book.add_sp(90)
		book.apply_save(book.to_save())
		var left := book.sp_left()
		for i in kit.size():
			var id: String = kit[i]
			var def := SkillDB.skill(id)
			var level := 4 + 2 * i
			var icon := RealmArt.skill_icon(id, def.icon)
			if icon != null and def.icon == "res://assets/icons/forge/%s.png" % id:
				icons[icon] = true
			var learned := not book.learn(id, level - 1) and book.learn(id, level)
			book.set_slot(i, id)
			left -= 20 + 5 * i
			_check(learned and book.rank(id) == 1 and book.sp_left() == left and def.max_rank == 5 and book.slot_skill(i) == id,
				"HUNT SKILL: unlock with SP at Lv.%d and bind %s" % [level, id])
		book.apply_save(book.to_save())
		_check(book.rank(kit[0]) == 1 and book.rank(kit[1]) == 1 and book.slot_skill(0) == kit[0] and book.slot_skill(1) == kit[1]
			and SkillDB.skill(kit[0]).links.has(kit[1]), "HUNT SKILL: learned pair and route survive reload for " + job)
		var start := _at(main, Vector2(480, 444))
		var first := _spawn_monster(main, "slime", Vector2.ZERO)
		var second := _spawn_monster(main, "slime", Vector2.ZERO)
		first.max_hp = 9000
		second.max_hp = 9000
		var hits: Array[String] = []
		var air: Array[bool] = []
		var pay: Array[Array] = []
		p.drive_landed.connect(func(phase: Player.Phase, value: float, _reserve: bool) -> void:
			pay.append([phase, value]))
		battle.hit_landed.connect(func(a: Entity, target: Entity, h: Hitbox, damage: int) -> void:
			if a == p and damage > 0:
				hits.append(h.def.skill)
				air.append(target.is_airborne()))
		var stage := func(x: int, other: int) -> void:
			p.reset(start)
			p.facing = 1
			book.reset_cooldowns()
			p.accuracy = 100
			p.crit_rate = -100
			p.magic_crit_rate = -100
			first.reset(start + Vector2(x, 0))
			second.reset(start + Vector2(other, 0))
			first.facing = -1
			second.facing = -1
			hits.clear()
			air.clear()
			pay.clear()
		if job == "warrioress":
			stage.call(202, 217)
			await _tap("skill_1")
			await _step(58)
			_check(hits.count("bell_cleave") == 4 and p.special == 20 and first.global_position.x < start.x + 202,
				"HUNT SKILL: two pulled targets, two cuts and one Will reward " + str([hits, p.special, first.global_position.x]))
			stage.call(110, 147)
			p.gain_special(100)
			p._tick_special(2.0)
			await _tap("skill_1")
			await _step(51)
			_check(pay == [[Player.Phase.BLOODTHIRST, 1.0]], "HUNT SKILL: second cut sustains rage once " + str(pay))
			stage.call(248, 414)
			p.gain_special(100)
			await _tap("skill_2")
			await _step(56)
			_check(hits.count("rampart_crash") == 2 and second.poise_limit == 3 and second.break_left() > 0.0, "HUNT SKILL: rage extends the slam and breaks three poise " + str([hits, second.break_left()]))
			stage.call(131, 234)
			p.gain_special(100)
			p._tick_special(8.1)
			await _tap("skill_2")
			_check(p.has_super_armor(), "HUNT SKILL: weakness still permits an armored slam")
			await _step(63)
			_check(hits.count("rampart_crash") == 2 and pay == [[Player.Phase.WEAKENED, 2.0]],
				"HUNT SKILL: slam shortens Weakness once " + str([hits, pay]))
		elif job == "archer":
			stage.call(195, 580)
			_check(not p.try_cast(1) and book.cooldown_left(kit[1]) == 0, "HUNT SKILL: no dive with an empty gauge")
			await _tap("skill_1")
			await _step(34)
			_check(hits == ["gale_nock"] and first.debuff_stats().get("move_speed") == -30 and second.hp == second.max_hp and p.special == 20,
				"HUNT SKILL: only the front foe is pinned and grants Aim " + str([hits, p.special, first.debuff_stats()]))
			await _tap("skill_2")
			await _step(55)
			_check(hits.count("talon_dive") == 2 and p.special == 0 and p.global_position.x > start.x and not air.is_empty() and air.back(),
				"HUNT SKILL: spend Aim, close in and catch the launch " + str([hits, air, p.special]))
		elif job == "steamwright":
			stage.call(116, 262)
			_check(not p.try_cast(1) and book.cooldown_left(kit[1]) == 0, "HUNT SKILL: cannot dump a cold boiler")
			_check(p.cast_gain(SkillDB.skill(kit[0])) == 30, "HUNT SKILL: one turbine shot adds 30 Heat")
			p.gain_special(70)
			await _tap("skill_1")
			await _step(42)
			_check(hits.count("turbine_shot") == 2 and p.is_overheated(), "HUNT SKILL: piercing shot brings 70 Heat to boiling " + str([hits, p.special]))
			await _tap("skill_2")
			_check(not p.is_overheated() and p.special == 0 and p.has_super_armor(), "HUNT SKILL: armored manual vent")
			await _step(22)
			_check(hits.count("piston_dump") == 2 and first.is_airborne() and second.is_airborne(),
				"HUNT SKILL: vent launches both foes ahead " + str(hits))
		else:
			stage.call(326, 555)
			_check(not p.try_cast(1) and book.cooldown_left(kit[1]) == 0, "HUNT SKILL: no collapse with an empty book")
			await _tap("skill_1")
			await _step(61)
			_check(hits.count("astral_seed") == 2 and first.debuff_stats().get("move_speed") == -25 and p.sigil_mix() == {"ice": 1, "light": 1},
				"HUNT SKILL: two slowing pulses and two sigils " + str([hits, first.debuff_stats(), p.sigil_mix()]))
			await _tap("skill_2")
			await _step(64)
			_check(hits.count("astral_collapse") == 6 and second.global_position.x < start.x + 555 and p.sigil_count() == 0,
				"HUNT SKILL: consume the pair to pull both enemies into the final blast " + str([hits, p.sigil_mix(), second.global_position.x]))
		await _press("toggle_skills")
		for language: String in ["en", "zh_CN"]:
			I18n.set_locale(language)
			var fits := true
			for id: String in kit:
				ui.reveal(id)
				await _mouse_move(Vector2(1200, 615))
				ui._show_tooltip(ui.tree_slot(id))
				await _step(2)
				var tip: Rect2 = ui._tooltip.get_global_rect()
				var def := SkillDB.skill(id)
				fits = fits and ui._tooltip.visible and ui._shown(ui.tree_slot(id)) and Rect2(0, 0, 1280, 720).encloses(tip)
				if language == "zh_CN":
					fits = fits and I18n.t(def.display_name) != def.display_name and I18n.t(def.desc) != def.desc
			_check(fits, "HUNT SKILL: localized hints fit " + job + " " + language)
		I18n.set_locale(locale)
		await _drop(main)
	_check(icons.size() == 8, "HUNT SKILL: eight individual skill icons")
	Game.new_class = original_class
	Game.dev_mode = old_dev
