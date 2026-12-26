extends "res://tests/capture_base.gd"
## 长按与处决、断桥破甲接蓄力、渴战下两条不同的聚怪路线。敌人的韧性使用身份档位。

func _capture_axe_break() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	for demo: String in ["charge", "plate", "hook", "rush"]:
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
		var side := -1 if demo == "hook" else 1
		var at := d.room.center + Vector2((-260 if demo == "hook" else -185) * side, 46)
		p.global_position = at
		p.facing = side
		for i in d.room.monsters.size():
			var m := d.room.monsters[i]
			var dx: int = [337, 411, 555][i] if demo == "hook" else [137, 244, 461][i]
			m.rank = Monster.Rank.ELITE if demo in ["plate", "rush"] or i == 1 else Monster.Rank.NORMAL
			m.max_hp = 5000
			m.reset(at + Vector2(dx * side, [0, -46, 107][i]))
			m.facing = -side
			m.accuracy = 100
			m.crit_rate = -100
		_hold_still(main)
		await _step(84)
		if demo in ["hook", "rush"]:
			p.gain_special(100)
			p._tick_special(0.5)
		await _step(71)
		seed(1701)
		p.accuracy = 100
		p.crit_rate = -100
		p.mp = float(p.max_mp)
		var hits: Array[String] = []
		var executions: Array[Entity] = []
		var first := d.room.monsters[0]
		battle.hit_landed.connect(func(a: Entity, target: Entity, h: Hitbox, damage: int) -> void:
			if a == p and damage > 0:
				hits.append(h.def.skill if h.def.skill != "" else "heavy")
				if h.finishes.has(target):
					executions.append(target))
		var pursuit := false
		var linked := false
		var next := SkillDB.skill("bridge_breaker" if demo == "rush" else "flame_slash")
		var broken := -1
		var finished := -1
		var hold := 50 if demo == "plate" else 14
		for tick in 196:
			var key := ""
			if tick == 14:
				if demo == "plate":
					key = "skill_3"
				if demo == "hook":
					key = "skill_2"
				if demo == "rush":
					key = "skill_1"
			if demo in ["plate", "charge"]:
				if tick == hold:
					Input.action_press("heavy_attack")
				if tick == hold + 53:
					Input.action_release("heavy_attack")
			elif not linked and p.can_link(next):
				key = "skill_%d" % (kit.find(next.id) + 1)
				linked = true
			if not pursuit and broken >= 0 and tick == broken + 5:
				key = "heavy_attack"
				pursuit = true
			if key != "":
				Input.action_press(key)
			await _step(1)
			if key != "":
				Input.action_release(key)
			if first.break_left() > 0 and broken < 0:
				broken = tick
			if not executions.is_empty() and finished < 0:
				finished = tick
			if demo == "charge":
				if tick == hold + 22:
					await _shot("129_charge")
				if tick == hold + 45:
					await _shot("129_full")
				if broken >= 0 and tick == broken + 11:
					await _shot("129_break")
				if finished >= 0 and tick == finished + 4:
					await _shot("129_execute")
			if demo == "plate" and tick == 51:
				await _shot("129_wear")
			if demo == "hook" and tick == 25:
				await _shot("129_hook")
			if demo == "rush" and broken >= 0 and tick == broken + 5:
				await _shot("129_rage")
		print("axe_break ", demo, " ", hits, " ", broken, " ", finished, " ", executions.size())
		if broken < 0 or not executions.has(first) or finished <= broken:
			push_error("Expected a separate breaking hit and execution in " + demo)
		if demo == "rush":
			var ui: CanvasLayer = main.get_node("SkillUI")
			await _press("toggle_skills")
			await _mouse_move(ui.tree_slot("bridge_breaker").get_global_rect().get_center())
			await _step(6)
			await _shot("129_skill")
		await _drop(main)
	await _chapter_axe(false)
	await _chapter_axe(true)
	Game.dev_mode = dev

## 第一章原始血量。只固定初始站位、出招与掷骰，沿用房间实际生成的精英和首领。
func _chapter_axe(boss: bool) -> void:
	Game.new_class = "warrioress"
	seed(1730)
	var main := await _spawn(true)
	var p := _game(main).player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	I18n.set_locale("zh_CN")
	await _mouse_move(Vector2(1202, 650))
	var d := await _enter_dungeon(main, WorldDB.dungeon("forest_trail"))
	var cell := d.layout.boss_cell
	if not boss:
		for c in d.layout.cells:
			if d.layout.room(c).kind == RoomDef.Kind.ELITE:
				cell = c
	d.jump_to(cell)
	# 隔离容器破碎后随机散落的金币，避免拾取提示遮住处决时刻。
	for item in d.room.breakables:
		item.queue_free()
	_pacify(main)
	d.focus_on(d.room.center)
	var at := d.room.center + Vector2(-212, 100 if boss else 32)
	p.global_position = at
	p.facing = 1
	var m := d.room.monsters[0]
	for i in d.room.monsters.size():
		var foe := d.room.monsters[i]
		foe.global_position = at + (Vector2(255 if boss else 125, 0) if i == 0 else Vector2(360 + 90 * i, -165))
		foe.facing = -1
	_hold_still(main)
	await _step(142)
	p.accuracy = 100
	p.crit_rate = -100
	var record: Array[int] = []
	var finished: Array[bool] = []
	battle.hit_landed.connect(func(a: Entity, target: Entity, h: Hitbox, damage: int) -> void:
		if a == p and target == m:
			record.append(damage)
			if h.finishes.has(m):
				finished.append(true))
	var id := "boss" if boss else "elite"
	print("chapter ", id, " ", p.level, " ", m.def.id, " ", m.max_hp, " rank ", m.rank)
	var broken := -1
	for tick in (304 if boss else 215):
		if tick == 14 or tick == 103 or (tick == 194 and boss):
			Input.action_press("heavy_attack")
		if tick == (59 if boss else 16) or tick == 148 or tick == 239:
			Input.action_release("heavy_attack")
		if broken >= 0 and tick == broken + 8:
			Input.action_press("heavy_attack")
		if broken >= 0 and tick == broken + 10:
			Input.action_release("heavy_attack")
		await _step(1)
		if broken < 0 and is_instance_valid(m) and m.break_left() > 0:
			broken = tick
		if broken >= 0 and tick == broken + 15:
			await _shot("129_" + id)
	print("chapter hits ", id, " ", record, " ", broken, " ", finished)
	if broken < 0 or finished != [true]:
		push_error("Chapter target should survive the break and take one execution: " + id)
	await _drop(main)
