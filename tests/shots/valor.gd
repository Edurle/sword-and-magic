extends "res://tests/capture_base.gd"
## 同一场地，正面迎击分别补战意、延长渴战、缩短虚弱。最后一次在空中预按钩月。

func _capture_valor() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	for demo: String in ["will", "thirst", "recover", "plunge"]:
		Game.new_class = "warrioress"
		seed(1730)
		var main := await _spawn(true)
		var p := _game(main).player
		var battle: BattleSpace = main.get_node("Battle")
		battle.debug_draw = false
		I18n.set_locale("zh_CN")
		await _mouse_move(Vector2(1202, 650))
		p.level = 6
		p.skills.add_sp(300)
		var kit := ["iron_rush", "moon_hook", "bridge_breaker", "parting_cut", "flame_slash"]
		for slot in SkillBook.SLOT_COUNT:
			p.skills.set_slot(slot, "")
		for i in kit.size():
			if not p.skills.is_learned(kit[i]):
				p.skills.learn(kit[i], p.level)
			p.skills.set_slot(i, kit[i])
		var d := await _enter_dungeon(main, WorldDB.dungeon("forest_trail"))
		d.jump_to(Vector2i(1, 1))
		_pacify(main)
		d.focus_on(d.room.center)
		var side := -1 if demo == "thirst" else 1
		var at := d.room.center + Vector2((-274 if demo == "plunge" else -170) * side, 46)
		p.global_position = at
		p.facing = side
		for i in d.room.monsters.size():
			var m := d.room.monsters[i]
			var dx: int = [210, 335, 525][i] if demo == "plunge" else [121, 265, 468][i]
			m.max_hp = 5000
			m.reset(at + Vector2(dx * side, [0, -40, 99][i]))
			m.facing = -side
			m.accuracy = 100
			m.crit_rate = -100
		_hold_still(main)
		await _step(84)
		if demo in ["thirst", "recover"]:
			p.gain_special(100)
			p._tick_special(8.0 if demo == "recover" else 1.0)
		await _step(71)
		seed(1701)
		p.accuracy = 100
		p.crit_rate = -100
		p.mp = float(p.max_mp)
		var hits: Array[String] = []
		var rewards: Array[Array] = []
		p.countered.connect(func(phase: Player.Phase, n: float) -> void: rewards.append([phase, n]))
		battle.hit_landed.connect(func(a: Entity, _m: Entity, h: Hitbox, damage: int) -> void:
			if a == p and damage > 0:
				hits.append("slam" if h.def.plunge else h.def.skill))
		var expected: Array = {"will": [Player.Phase.NONE, 20.0], "thirst": [Player.Phase.BLOODTHIRST, 1.0],
			"recover": [Player.Phase.WEAKENED, 2.0], "plunge": []}[demo]
		var next: int = {"will": 3, "thirst": 4, "recover": 4, "plunge": 5}[demo]
		var follow := SkillDB.skill(kit[next - 1])
		var queued := false
		var age := 0
		var photographed := false
		for tick in 166:
			var key := ""
			if demo == "plunge":
				if tick == 16:
					Input.action_press("move_right")
					key = "jump"
				if tick == 33:
					key = "heavy_attack"
				if tick == 34:
					Input.action_release("move_right")
				if tick == 35:
					key = "skill_2"
			else:
				if tick == 12:
					d.room.monsters[0].start_attack(d.room.monsters[0].attack)
				if tick == 16:
					key = "skill_1" if demo == "will" else "skill_3"
			# 斧背击也能直连跳劈。这组镜头要等钩月起手，再预按第三招。
			if not queued and p.can_link(follow) and not p.attack_def.plunge:
				key = "skill_%d" % next
				queued = true
			if key != "":
				Input.action_press(key)
			var before := hits.size()
			await _step(1)
			if key != "":
				Input.action_release(key)
			age = 0 if before != hits.size() else age + 1
			if demo == "plunge" and age == 3 and not hits.is_empty() and hits.back() == "slam":
				if not p.link_queued(SkillDB.skill("moon_hook")):
					push_error("Plunge lost buffered hook")
				await _shot("128_slam")
			var ready := hits.has("moon_hook") if demo == "plunge" else not rewards.is_empty()
			if ready and not photographed and age == 4:
				await _shot("128_" + demo)
				photographed = true
		print("valor ", demo, " ", hits, " ", rewards)
		if not photographed or not hits.has(follow.id) or rewards != ([] if expected.is_empty() else [expected]):
			push_error("Unexpected trade or follow-up in " + demo)
		if demo == "recover":
			var ui: CanvasLayer = main.get_node("SkillUI")
			await _press("toggle_skills")
			await _mouse_move(ui.tree_slot("bridge_breaker").get_global_rect().get_center())
			await _step(6)
			await _shot("128_skill")
		await _drop(main)
	Game.dev_mode = dev
