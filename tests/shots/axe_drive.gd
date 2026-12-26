extends "res://tests/capture_base.gd"
## 按键演示四种战斗情况。前面三组固定训练目标，最后一组保留首领房原始血量与结算。
func _capture_axe_drive() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	for demo: String in ["open", "wheel", "rest", "boss"]:
		Game.new_class = "warrioress"
		seed(1730)
		var main := await _spawn(true)
		var p := _game(main).player
		var ui: CanvasLayer = main.get_node("SkillUI")
		var battle: BattleSpace = main.get_node("Battle")
		battle.debug_draw = false
		I18n.set_locale("zh_CN")
		await _mouse_move(Vector2(1202, 650))
		p.level = 6
		p.skills.add_sp(350)
		var kit := ["shoulder_check", "flame_slash", "axe_wheel", "sky_splitter", "mountain_fall", "plant_axe"]
		if demo == "rest":
			kit[1] = "parting_cut"
		if demo == "boss":
			kit[1] = "bridge_breaker"
			kit[2] = "sundering_dusk"
		for slot in SkillBook.SLOT_COUNT:
			p.skills.set_slot(slot, "")
		for i in kit.size():
			if not p.skills.is_learned(kit[i]):
				p.skills.learn(kit[i], p.level)
			p.skills.set_slot(i, kit[i])
		var d := await _enter_dungeon(main, WorldDB.dungeon("forest_trail"))
		d.jump_to(d.layout.boss_cell if demo == "boss" else Vector2i(1, 1))
		_pacify(main)
		for prop in d.room.breakables:
			prop.queue_free()
		d.focus_on(d.room.center)
		var at := d.room.center + (Vector2(-245, 76) if demo == "boss" else Vector2(-139, 46))
		p.global_position = at
		p.facing = 1
		var targets := d.room.monsters
		for i in targets.size():
			var m: Monster = targets[i]
			var offset: Vector2
			match demo:
				"open": offset = [Vector2(213, 4), Vector2(265, -46), Vector2(515, 95)][i]
				"wheel": offset = [Vector2(145, 0), Vector2(-151, -24), Vector2(244, 52)][i]
				"rest": offset = [Vector2(134, 15), Vector2(-139, -38), Vector2(395, -75)][i]
				_: offset = Vector2(202, 0) if i == 0 else Vector2(520, -130)
			if demo != "boss":
				m.max_hp = 5000
				m.rank = Monster.Rank.ELITE
			m.reset(at + offset)
			m.facing = -1 if offset.x > 0 else 1
		_hold_still(main)
		await _step(88)
		if demo in ["wheel", "rest"]:
			p.gain_special(100)
			p._tick_special(2.0 if demo == "wheel" else 8.01)
		await _step(43 if demo == "rest" else 68)
		p.accuracy = 100
		p.crit_rate = -100
		var hits: Array[String] = []
		var gains: Array[float] = []
		var deaths: Array[String] = []
		battle.entity_died.connect(func(foe: Entity) -> void:
			if foe is Monster:
				deaths.append(foe.def.id))
		battle.hit_landed.connect(func(a: Entity, _t: Entity, box: Hitbox, _damage: int) -> void:
			if a == p:
				hits.append(box.def.skill))
		p.drive_landed.connect(func(_phase: Player.Phase, n: float, _reserve: bool) -> void: gains.append(n))
		var keys: Dictionary = {
			"open": {15: "skill_1", 22: "skill_2", 52: "heavy_attack", 125: "heavy_attack"},
			"wheel": {16: "skill_3", 79: "skill_4", 88: "skill_5"},
			"rest": {18: "skill_6", 54: "skill_1", 76: "skill_2"},
			"boss": {19: "skill_2", 45: "skill_3"}
		}[demo]
		var shots: Dictionary = {
			"open": {33: "shoulder", 52: "butt"}, "wheel": {47: "wheel", 118: "fall"},
			"rest": {10: "ready", 31: "brace"}, "boss": {10: "guards", 153: "sweep"}
		}[demo]
		for tick in 178:
			if demo == "boss":
				# 固定录制中的命中及掉落掷骰，仍从首领和随从各自的真实表抽取。
				seed(1703 + tick)
			if demo == "boss" and tick == 113:
				main.get_node("ClearUI").hide_results()
			var action: String = keys.get(tick, "")
			if action != "":
				Input.action_press(action)
			if demo == "open" and tick == 105:
				Input.action_release("heavy_attack")
			await _step(1)
			if action != "" and not (demo == "open" and tick == 52):
				Input.action_release(action)
			if shots.has(tick):
				await _shot("130_" + shots[tick])
		print("drive ", demo, " ", hits, " ", gains, " ", deaths)
		if demo == "boss" and (deaths.size() != 2 or hits.size() != 3):
			push_error("Expected the boss hit to clear the untouched guard")
		if demo == "open" and gains != [15.0, 10.0]:
			push_error("Expected a shoulder hit into a close strike")
		if demo == "rest" and (gains.size() != 2 or p.is_weakened()):
			push_error("Expected to recover on the retreating hit")
		if demo == "wheel" and gains != [1.5, 2.0]:
			push_error("Expected extension and banked recovery")
		if demo == "wheel":
			await _press("toggle_skills")
			for id: String in ["mountain_fall", "plant_axe"]:
				await _mouse_move(ui.tree_slot(id).get_global_rect().get_center())
				await _step(5)
				await _shot("130_" + id)
		await _drop(main)
	Game.dev_mode = dev
