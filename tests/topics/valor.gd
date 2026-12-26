extends "res://tests/harness.gd"
## 迎击先承伤，再等实际的末段判定。跳跃重击通过按键验证震地和追击的先后。

func _test_valor() -> void:
	var issues: Array[String] = []
	var report := func(note: String) -> void: issues.append(note)
	for bad: Variant in [3, {}, {"will": 1, "extend": 1, "recover": 0}, {"will": true, "extend": 1, "recover": 2},
			{"will": 1, "extend": 1, "recover": 1, "typo": 2}]:
		var b := CharacterDB._parse_bloodthirst({"time": 5, "counter": bad}, "will", report)
		_check(b != null and b.counter == null and issues.size() == 1, "VALOR: isolate invalid counter %s" % str(bad))
		issues.clear()
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	var main := await _spawn_main()
	_pacify(main)
	var battle: BattleSpace = main.get_node("Battle")
	var p := _player(main)
	p.level = 6
	p.skills.add_sp(250)
	var kit := ["iron_rush", "moon_hook", "parting_cut", "bridge_breaker"]
	for i in kit.size():
		p.skills.learn(kit[i], p.level)
		p.skills.set_slot(i, kit[i])
	var rush := SkillDB.skill(kit[0])
	var bridge := SkillDB.skill(kit[3])
	var reward := p.counter_for(rush)
	_check(reward != null and reward.will == 20 and reward.extend == 1 and reward.recover == 2
		and reward == p.counter_for(bridge) and p.counter_for(SkillDB.skill(kit[1])) == null,
		"VALOR: only armored moves with a windup or follow-through counter")
	var start := _at(main, Vector2(650, 475))
	var one := _spawn_monster(main, "slime", Vector2.ZERO)
	var two := _spawn_monster(main, "slime", Vector2.ZERO)
	one.max_hp = 5000
	two.max_hp = 5000
	var rewards: Array[Array] = []
	var hits: Array[String] = []
	var jab := AttackDef.make({"damage": 10, "stun": 0.3})
	p.countered.connect(func(phase: Player.Phase, n: float) -> void: rewards.append([phase, n]))
	battle.hit_landed.connect(func(a: Entity, _m: Entity, h: Hitbox, damage: int) -> void:
		if a == p and damage > 0:
			hits.append("slam" if h.def.plunge else h.def.skill))
	var stage := func(side: int) -> void:
		p.reset(start)
		p.facing = side
		p.skills.reset_cooldowns()
		p.accuracy = 100
		p.crit_rate = -100
		p.mp_regen = 0.0
		one.reset(start + Vector2(side * 132, 0))
		two.reset(start + Vector2(side * 179, -24))
		one.facing = -side
		two.facing = -side
		rewards.clear()
		hits.clear()
	var trade := func(m: Monster) -> void:
		var box := Hitbox.new(m, jab)
		battle.hit_landed.emit(m, p, box, p.take_hit(m, box))
	stage.call(1)
	p.try_cast(0)
	trade.call(one)
	trade.call(two)
	await _step(9)
	_check(p.hp < p.max_hp and hits.size() == 2 and rewards.is_empty() and p.special == 0 and p.has_super_armor(),
		"VALOR: actual HP cost through armor and both shoulder hits give no early reward")
	await _step(24)
	_check(hits.size() == 4 and p.special == 20 and rewards == [[Player.Phase.NONE, 20.0]]
		and _floating_newest(main, I18n.f("Counter  ·  Will +%s", ["20"])) != null,
		"VALOR: two trades and a two-target sweep grant Will exactly once (%s / %s)" % [hits, rewards])
	stage.call(-1)
	p.gain_special(90)
	p.try_cast(3)
	trade.call(one)
	two.global_position.y += 170
	var hp := p.hp
	var paid := await _until(func() -> bool: return not rewards.is_empty(), 44)
	_check(paid and rewards == [[Player.Phase.NONE, 10.0]] and p.hp == hp and p.is_bloodthirsty()
		and p.special == 100, "VALOR: left-facing charge crosses the threshold with only ten Will missing")
	for elapsed: float in [0.0, 3.0, 8.5, 11.0]:
		stage.call(1)
		p.gain_special(100)
		p._tick_special(minf(8.0, elapsed))
		if elapsed > 8.0:
			p._tick_special(elapsed - 8.0)
		p.try_cast(3)
		trade.call(one)
		paid = await _until(func() -> bool: return not rewards.is_empty(), 75)
		if elapsed == 0.0:
			_check(paid and p.bloodthirst_left() > 7.95 and p.bloodthirst_left() <= 8.0 and rewards[0][1] < 0.5,
				"VALOR: never extend past the original duration")
		elif elapsed == 3.0:
			_check(paid and rewards == [[Player.Phase.BLOODTHIRST, 1.0]] and p.bloodthirst_left() > 5.5,
				"VALOR: replenish one second of Bloodthirst")
		elif elapsed == 8.5:
			_check(paid and rewards == [[Player.Phase.WEAKENED, 2.0]] and p.weakened_left() < 1.7 and p.weakened_left() > 1.4,
				"VALOR: cut weakness by two seconds")
		else:
			_check(paid and not p.is_weakened() and p.special == 0 and p.attack_speed >= 1.0 and rewards[0][1] < 1.2,
				"VALOR: early recovery refreshes stats without carrying over Will")
	for sample: String in ["rear", "crossed", "field", "shield", "late", "miss", "after_cast", "cancel"]:
		stage.call(1)
		var slot := 3 if sample == "after_cast" else 0
		p.try_cast(slot)
		var incoming := Hitbox.new(one, jab)
		match sample:
			"rear":
				one.facing = p.facing
			"crossed":
				one.global_position.x = start.x - 80
			"field":
				incoming.area = true
				incoming.def = AttackDef.make({"kind": AttackDef.Kind.FIELD, "damage": 8})
			"late":
				await _until(func() -> bool: return p.attack_time > 0.24, 30)
			"after_cast":
				await _until(func() -> bool: return not p.is_casting(), 23)
		battle.hit_landed.emit(one, p, incoming, 0 if sample == "shield" else 4)
		if sample == "miss":
			await _step(9)
			one.global_position.y += 170
			two.global_position.y += 170
		elif sample == "cancel":
			p.reset(start)
			p.skills.reset_cooldowns()
			p.try_cast(0)
		await _step(48)
		_check(p.special == 0 and rewards.is_empty() and not hits.is_empty(),
			"VALOR: no reward for %s (%s / %s)" % [sample, hits, rewards])
	# 弹道朝向决定正反。末段被盾挡住，也不能领奖。
	stage.call(1)
	p.try_cast(3)
	var arrow := Hitbox.new(one, AttackDef.make({"kind": AttackDef.Kind.SHOT, "damage": 8}))
	battle.hit_landed.emit(one, p, arrow, 5)
	battle.hit_landed.emit(p, two, Hitbox.new(p, p.attack_def), 0)
	_check(rewards.is_empty(), "VALOR: no reward on a fully shielded reply")
	await _step(36)
	_check(rewards == [[Player.Phase.NONE, 20.0]], "VALOR: a direct arrow can be countered by a real damaging slam")
	for slot in 3:
		stage.call(-1 if slot == 1 else 1)
		var def := SkillDB.skill(kit[slot])
		var mp := p.mp
		await _tap("jump")
		await _step(17)
		await _tap("heavy_attack")
		_check(p.is_airborne() and p.can_link(def) and not p.can_link(bridge), "VALOR: plunge routes at apex %s" % def.id)
		await _tap("skill_%d" % (slot + 1))
		_check(p.link_queued(def) and p.mp == mp and p.skills.cooldown_left(def.id) == 0.0,
			"VALOR: queue %s without spending early" % def.id)
		var landing := await _until(func() -> bool: return p.hitstop > 0.0, 12)
		_check(landing and p.link_queued(def) and hits == ["slam", "slam"] and p.mp == mp,
			"VALOR: keep the whole slam and its hitstop before %s" % def.id)
		var linked := await _until(func() -> bool: return p.attack_def != null and p.attack_def.skill == def.id, 18)
		_check(linked and not p.is_airborne() and p.mp == mp - p.mp_cost(def) and p.skills.cooldown_left(def.id) > 0,
			"VALOR: %s starts on the ground before normal recovery at its own cost" % def.id)
		await _step(50)
		_check(hits.has(def.id), "VALOR: %s can reach downed targets (%s)" % [def.id, hits])
	stage.call(1)
	await _tap("jump")
	await _step(17)
	await _tap("heavy_attack")
	await _tap("skill_1")
	p.mp = 0
	await _step(42)
	_check(not p.link_queued(rush) and p.skills.cooldown_left(rush.id) == 0 and hits == ["slam", "slam"],
		"VALOR: an unaffordable follow-up does not cast after landing")
	for cause: String in ["change_slot", "interrupt"]:
		stage.call(1)
		await _tap("jump")
		await _step(17)
		await _tap("heavy_attack")
		await _tap("skill_1")
		if cause == "change_slot":
			p.skills.set_slot(0, "")
		else:
			p.take_hit(one, Hitbox.new(one, jab))
		await _step(52)
		_check(not hits.has(rush.id) and p.skills.cooldown_left(rush.id) == 0 and p.mp == p.max_mp,
			"VALOR: discard the queued move after %s" % cause)
		p.skills.set_slot(0, rush.id)
	var ui: CanvasLayer = main.get_node("SkillUI")
	var locale := I18n.current()
	await _press("toggle_skills")
	for language: String in ["zh_CN", "en"]:
		I18n.set_locale(language)
		await _mouse_move(Vector2(1140, 520))
		await _mouse_move(ui.tree_slot(bridge.id).get_global_rect().get_center())
		await _step(5)
		var tip: Rect2 = ui._tooltip.get_global_rect()
		var rows := _tooltip_rows(ui)
		_check(ui._tooltip.visible and ui._tt_name.text == I18n.t(bridge.display_name) and tip.position.y >= 0 and tip.end.y <= 720
			and rows.get(I18n.t("Counter")) == I18n.f("Will +%s", ["20"]),
			"VALOR: full counter tooltip in %s (%s)" % [language, tip])
	I18n.set_locale(locale)
	await _drop(main)
	Game.dev_mode = dev
