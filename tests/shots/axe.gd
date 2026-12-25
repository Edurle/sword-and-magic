extends "res://tests/capture_base.gd"

## 同一距离、同一帧挨同一只史莱姆的一击。普通重击被截，破阵冲顶住后还能继续出斧。
func _capture_axe() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	for demo: String in ["dive", "normal", "rush", "hook"]:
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
		for slot in SkillBook.SLOT_COUNT:
			p.skills.set_slot(slot, "")
		var kit := ["iron_rush", "moon_hook", "bridge_breaker", "sundering_dusk"]
		for i in kit.size():
			p.skills.learn(kit[i], p.level)
			p.skills.set_slot(i, kit[i])
		var d := await _enter_dungeon(main, WorldDB.dungeon("forest_trail"))
		d.jump_to(Vector2i(1, 1))
		_pacify(main)
		d.focus_on(d.room.center)
		var sign_x := -1 if demo == "hook" else 1
		var at := d.room.center + Vector2((-286 if demo == "dive" else -192) * sign_x, 46)
		p.global_position = at
		p.facing = sign_x
		for i in d.room.monsters.size():
			var m := d.room.monsters[i]
			var dx: int = [235, 368, 515][i] if demo == "dive" else [115, 314, 461][i]
			m.max_hp = 5000
			m.reset(at + Vector2(dx * sign_x, [0, -34, 111][i]))
			m.facing = -sign_x
			m.accuracy = 100
			m.crit_rate = -100
		_hold_still(main)
		await _step(155)
		seed(1701)
		p.accuracy = 100
		p.crit_rate = -100
		p.mp = float(p.max_mp)
		p.special = 0
		var first := d.room.monsters[0]
		var hits: Array[String] = []
		var trades: Array[bool] = []
		battle.hit_landed.connect(func(a: Entity, target: Entity, h: Hitbox, damage: int) -> void:
			if a == p:
				hits.append("slam" if h.def.plunge else h.def.skill)
			if target == p and damage > 0:
				trades.append(p.has_super_armor()))
		var chain := ["moon_hook"] if demo == "hook" else ["bridge_breaker", "sundering_dusk"]
		var next := 0
		var cue := 0
		var age := 0
		var duration: int = {"dive": 108, "normal": 74, "rush": 196, "hook": 98}[demo]
		for tick in duration:
			var key := ""
			if demo == "dive":
				if tick == 16:
					Input.action_press("move_right")
					key = "jump"
				if tick == 33:
					key = "heavy_attack"
				if tick == 34:
					Input.action_release("move_right")
			else:
				if tick == 12:
					first.start_attack(first.attack)
				if tick == 16:
					key = "heavy_attack" if demo == "normal" else "skill_1"
				if next < chain.size() and p.can_link(SkillDB.skill(chain[next])):
					cue += 1
					if cue == 6:
						key = "skill_%d" % (kit.find(chain[next]) + 1)
						cue = 0
						next += 1
			if key != "":
				Input.action_press(key)
			var before := hits.size()
			await _step(1)
			if key != "":
				Input.action_release(key)
			if demo == "dive" and tick == 31:
				await _shot("117_jump")
			if demo == "normal" and tick == 23:
				await _shot("117_interrupted")
			if demo == "rush" and tick == 23:
				await _shot("117_armor")
			if demo == "rush" and tick == 40:
				await _shot("117_sweep")
			age = 0 if before != hits.size() else age + 1
			if demo == "dive" and age == 3 and not hits.is_empty():
				await _shot("117_slam")
			if demo == "hook" and age == 5 and hits.has("moon_hook"):
				await _shot("117_hook")
		print("axe ", demo, " ", hits, " ", trades)
		if demo == "dive" and hits != ["slam", "slam"]:
			push_error("The landing must hit the two aligned enemies once each")
		if demo == "normal" and (trades != [false] or not hits.is_empty()):
			push_error("The opening jab must interrupt the heavy attack")
		if demo in ["rush", "hook"] and (trades != [true] or hits.count("iron_rush") < 2 or not hits.has(chain.back())):
			push_error("Expected damage through armor, both hits and the selected follow-up")
		if demo == "rush":
			var ui: CanvasLayer = main.get_node("SkillUI")
			await _press("toggle_skills")
			await _mouse_move(ui.tree_slot("iron_rush").get_global_rect().get_center())
			await _step(6)
			await _shot("117_skill")
		await _drop(main)
	Game.dev_mode = dev
