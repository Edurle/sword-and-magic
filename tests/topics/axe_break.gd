extends "res://tests/harness.gd"
## 普通按键、两只同排怪、另一排的怪。蓄力和处决都等真正的 Hitbox 结算。

func _test_axe_break() -> void:
	var old_dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	var main := await _spawn_main()
	_pacify(main)
	var p := _player(main)
	var anchor := _at(main, Vector2(508, 475))
	var m := _spawn_monster(main, "slime", Vector2.ZERO)
	var elite := _spawn_monster(main, "slime", Vector2.ZERO)
	var side := _spawn_monster(main, "slime", Vector2.ZERO)
	elite.rank = Monster.Rank.ELITE
	for foe in [m, elite, side]:
		foe.max_hp = 8000
		foe.facing = -1
	p.level = 6
	p.skills.add_sp(250)
	var kit := ["bridge_breaker", "moon_hook", "iron_rush", "flame_slash", "parting_cut"]
	for i in kit.size():
		if not p.skills.is_learned(kit[i]):
			p.skills.learn(kit[i], p.level)
		p.skills.set_slot(i, kit[i])
	var battle: BattleSpace = main.get_node("Battle")
	var hits: Array[AttackDef] = []
	var losses: Array[int] = []
	var finishes: Array[Entity] = []
	var stops: Array[float] = []
	battle.hit_landed.connect(func(a: Entity, target: Entity, box: Hitbox, damage: int) -> void:
		if a == p and target in [m, elite]:
			hits.append(box.def)
			losses.append(damage)
			stops.append(p.hitstop)
			if box.finishes.has(target):
				finishes.append(target))
	var stage := func() -> void:
		p.reset(anchor)
		p.facing = 1
		p.skills.reset_cooldowns()
		p.accuracy = 100
		p.crit_rate = -100
		p.attack_speed = 1.0
		m.reset(anchor + Vector2(122, 0))
		elite.reset(anchor + Vector2(160, 0))
		side.reset(anchor + Vector2(105, 145))
		hits.clear()
		losses.clear()
		stops.clear()
		finishes.clear()
	stage.call()
	var rule := p.axe_rules()
	_check(rule != null and rule.limits == [3, 5, 8] and rule.blow.poise == 3 and rule.finish.bonus == 200
		and SkillDB.style("archer").axe == null, "AXE: separate melee kit and three rank thresholds")
	await _tap("heavy_attack")
	await _step(16)
	_check(hits.is_empty() and p.axe_charge() < 0.0, "AXE: tap keeps the old startup")
	await _step(4)
	_check(hits.size() == 2 and hits[0].damage == 26 and m.poise_lost() == 2 and elite.poise_lost() == 2,
		"AXE: tap chips two pips on each foe")
	var tap := losses[0] if not losses.is_empty() else 0
	stage.call()
	Input.action_press("heavy_attack")
	await _step(29)
	_check(hits.is_empty() and p.axe_charge() > 0.7 and p.axe_charge() < 1.0, "AXE: holding past the tap frame withholds contact")
	Input.action_release("heavy_attack")
	await _step(1)
	_check(hits.size() == 2 and hits[0].damage == 26 and m.poise_lost() == 2, "AXE: early release reuses elapsed startup")
	stage.call()
	var mp := p.mp
	Input.action_press("heavy_attack")
	await _step(43)
	_check(hits.is_empty() and p.axe_charge() == 1.0 and not p.has_super_armor(), "AXE: wait for release at full without armor")
	Input.action_release("heavy_attack")
	await _step(1)
	_check(hits.size() == 2 and hits[0].damage == 56 and stops[0] > 0.11 and p.can_pursue() and p.mp == mp and p.special == 0,
		"AXE: full release is one heavy hit per target, no MP or gauge cost")
	_check(m.break_left() > 2.3 and m.hurt_timer > 0.9 and m.knockback == Vector2.ZERO and finishes.is_empty()
		and elite.poise_lost() == 3 and elite.break_left() == 0.0 and side.hp == side.max_hp,
		"AXE: one normal breaks, one elite still has two pips, other lane untouched")
	await _tap("heavy_attack")
	_check(hits.size() == 2 and p.hitstop > 0.0, "AXE: reserve pursuit during hitstop without cutting the swing")
	await _step(39)
	_check(hits.size() == 4 and finishes == [m] and losses[2] == tap * 3 and losses[3] == tap and stops[2] > 0.11,
		"AXE: same swing executes only the broken foe at triple damage (%s / %s)" % [losses, stops])
	_check(m.break_left() == 0 and m.poise_lost() == 0 and elite.break_left() > 2.0 and p.can_pursue(),
		"AXE: the execution consumes its own opening and the same blow breaks the other target")
	await _tap("heavy_attack")
	await _step(45)
	_check(finishes == [m, elite] and elite.break_left() == 0, "AXE: chain the next execution without double-spending the first mark")
	stage.call()
	Input.action_press("heavy_attack")
	await _step(72)
	Input.action_release("heavy_attack")
	_check(hits.size() == 2 and hits[0].damage == 56 and p.axe_charge() < 0, "AXE: the hold has a finite auto-release")
	await _step(155)
	_check(m.break_left() == 0 and elite.poise_lost() == 3, "AXE: expired opening and partial wear have separate clocks")
	await _step(100)
	_check(elite.poise_lost() == 0, "AXE: partial wear recovers after four seconds")
	for reason: String in ["lock", "hurt"]:
		stage.call()
		Input.action_press("heavy_attack")
		await _step(28)
		if reason == "lock":
			p.input_locked = true
		else:
			p.take_hit(m, Hitbox.new(m, AttackDef.make({"damage": 10, "stun": 0.3})))
		await _step(1)
		p.input_locked = false
		Input.action_release("heavy_attack")
		await _step(55)
		_check(hits.is_empty() and p.axe_charge() < 0, "AXE: discard charge on %s" % reason)
	stage.call()
	m.gain_shield(CharacterDB.Shield.PHYSICAL, 4.0, 1.0)
	Input.action_press("heavy_attack")
	await _step(42)
	Input.action_release("heavy_attack")
	await _step(4)
	_check(m.hp < m.max_hp and not m.has_shield(CharacterDB.Shield.PHYSICAL) and m.poise_lost() == 0 and m.break_left() == 0,
		"AXE: shield overflow deals HP damage without breaking poise")
	stage.call()
	m.rank = Monster.Rank.BOSS
	m.super_armor = true
	m.erode_poise(p, rule.blow)
	m.erode_poise(p, rule.blow)
	_check(m.poise_lost() == 6 and m.break_left() == 0, "AXE: armored boss needs eight pips")
	p.try_cast(0)
	await _step(38)
	_check(m.break_left() > 2 and m.has_super_armor() and m.state != Entity.State.HURT,
		"AXE: boss can be broken but is never forced out of armor")
	await _tap("heavy_attack")
	await _step(42)
	_check(finishes == [m] and m.hp > 0 and m.has_super_armor(), "AXE: execution is a real hit, not an instant boss kill")
	m.rank = Monster.Rank.NORMAL
	m.super_armor = false
	stage.call()
	p.try_cast(0)
	await _step(34)
	_check(p.can_pursue() and elite.poise_lost() == 2 and elite.break_left() == 0, "AXE: final skill hit opens charge before recovery")
	Input.action_press("heavy_attack")
	await _step(50)
	_check(p.axe_charge() == 1.0, "AXE: a held heavy buffered during Bridgebreaker starts charging")
	Input.action_release("heavy_attack")
	await _step(3)
	_check(elite.break_left() > 2.0 and finishes.is_empty(), "AXE: Bridgebreaker into charged cleave breaks an elite")
	stage.call()
	m.global_position.y += 160
	elite.global_position.y += 160
	p.try_cast(0)
	await _step(34)
	await _tap("heavy_attack")
	await _step(30)
	_check(hits.is_empty() and not p.can_pursue() and p.attack_def == null, "AXE: missing a skill grants no early cancel")
	stage.call()
	var ui: CanvasLayer = main.get_node("SkillUI")
	var hook := SkillDB.skill("moon_hook")
	var base := SkillDB.attack(hook, 1)
	m.reset(anchor + Vector2(362, 0))
	p.try_cast(1)
	await _step(38)
	_check(m.hp == m.max_hp and not ui.bar_slot(1).raging, "AXE: outer ring is outside the ordinary hook")
	stage.call()
	m.reset(anchor + Vector2(362, 0))
	p.gain_special(100)
	p.try_cast(1)
	await _step(24)
	_check(m.hp < m.max_hp and m.global_position.x < anchor.x + 330 and m.poise_lost() == 1 and ui.bar_slot(1).raging
		and not ui.bar_slot(4).raging, "AXE: rage hook reaches and drags a distant target, only variants get highlighted")
	_check(SkillDB.attack(hook, 1).area == base.area and SkillDB.attack(hook, 1).fx == base.fx,
		"AXE: normal attack templates survive the empowered cast")
	stage.call()
	p.gain_special(100)
	p.try_cast(2)
	await _step(34)
	_check(hits.size() == 4 and not hits[0].hook and hits[2].hook and elite.poise_lost() == 2,
		"AXE: the enraged rush only pulls on the returning sweep")
	stage.call()
	p.gain_special(100)
	p.try_cast(3)
	await _step(22)
	_check(hits.size() == 2 and m.poise_lost() == 2 and hits[0].fx == FxDB.effect("dusk"), "AXE: empowered starter cleaves for two pips")
	stage.call()
	p.gain_special(100)
	p._tick_special(7.91)
	p.try_cast(0)
	await _step(30)
	_check(p.is_weakened() and m.break_left() > 0 and hits.size() == 2 and hits[0].poise == 3 and not ui.bar_slot(0).raging,
		"AXE: Bridgebreaker keeps its rage form if Bloodthirst ends during the windup")
	await _drop(main)
	# 写坏的范围、窗口、蓄力时刻都要报错，其他职业仍能使用。
	var rows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var axe: Dictionary = rows.basic.styles.warrioress.axe
	axe.limits[1] = -1
	axe.window = 0
	axe.blow.from = 0.1
	for row: Dictionary in rows.skills:
		if row.id == "moon_hook":
			row.hits[0].rage.typo = true
	SkillDB._reset()
	SkillDB._parse(rows)
	_check(not SkillDB._styles.has("warrioress") and SkillDB._styles.has("archer") and _reports(SkillDB.errors, ".axe.limits")
		and _reports(SkillDB.errors, ".axe.window") and _reports(SkillDB.errors, ".axe.blow") and _reports(SkillDB.errors, "typo"),
		"AXE: validate rank thresholds, timers, windup and empowered hit keys")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	Game.dev_mode = old_dev
