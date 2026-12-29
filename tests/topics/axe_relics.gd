extends "res://tests/harness.gd"
## 按施放、出手、实际命中三个时间点覆盖断暮石、逆鳞和渴血眼。实战蓄斧一次扫中两个目标。

func _with_axe(stone: String) -> Node2D:
	var old := Game.new_class
	Game.new_class = "warrioress"
	var main := await _spawn_main()
	Game.new_class = old
	_pacify(main)
	var p := _player(main)
	p.stars.loan = true
	p.stars.light("pulse", 30)
	p.stars.jewels.set_stone("pulse", stone, p.stars.lit)
	p.reset(_at(main, Vector2(508, 475)))
	p.facing = 1
	return main

func _test_axe_sundown() -> void:
	var main := await _with_axe("sundown")
	var p := _player(main)
	p.stars.light("echo", 30)
	p.stars.assign("echo", "flame_slash", p.class_id)
	p.skills.set_slot(0, "flame_slash")
	p.special = p.max_special
	p._tick_special(2.0)
	var def := SkillDB.skill("flame_slash")
	var preview := SkillDB.attack(def, 1)
	StarMotion.apply(preview, "echo", {})
	AxeRelics.preview(p, def, preview, "echo", p.stars)
	_check(preview.damage == 39 and not AxeRelics.sundown(preview) and p.bloodthirst_left() == 6.0, "SUNDOWN: preview shows burst without paying or marking the copy")
	p.mp = 0
	_check(not p.try_cast(0) and p.bloodthirst_left() == 6.0, "SUNDOWN: a failed cast keeps all remaining rage")
	p.mp = p.max_mp
	var events := []
	p.relic_triggered.connect(func(id: String) -> void: events.append(id))
	_check(p.try_cast(0) and p.weakened_left() == 5.0 and p.special == 0.0, "SUNDOWN: spend rage before contact and start weakness")
	_check(events == ["sundown"] and p._drive_strike == null and p._segments.size() == 3, "SUNDOWN: one sacrifice for three echoes, no drive refund")
	# 42 × 34% 先取整到 14，三颗同路星再放大 180%。破韧只留在最后一段。
	for part: AttackDef in p._segments:
		_check(part.damage == 39 and p.damage_scale(part) == 1.0, "SUNDOWN: every native echo gets the burst after rounding, without weakness")
	if not p._segments.is_empty():
		var last: AttackDef = p._segments.back()
		_check(last.poise == 2, "SUNDOWN: keep the rage shape")
		var copy := last.duplicate() as AttackDef
		copy.branch = true
		_check(p.damage_scale(copy) == 0.5 and p.damage_scale(p.basic_combo[0]) == 0.5, "SUNDOWN: no exemption for follow-ups or the next swing")
	_check(SkillDB.attack(SkillDB.skill("flame_slash"), 1).damage == 42, "SUNDOWN: leave the skill template unchanged")
	await _drop(main)

func _test_axe_sundown_limits() -> void:
	var main := await _with_axe("sundown")
	var p := _player(main)
	p.skills.grant("bridge_breaker")
	p.skills.set_slot(0, "bridge_breaker")
	p.stars.light("echo", 30)
	p.special = p.max_special
	var def := SkillDB.skill("bridge_breaker")
	_check(not AxeRelics.cast(p, def, SkillDB.attack(def, 1)) and p.is_bloodthirsty(), "SUNDOWN: ignore unbound skills")
	p.stars.assign("echo", def.id, p.class_id)
	p._reserved_recovery = 1.0
	_check(p.try_cast(0) and p.is_casting() and p.weakened_left() == 4.0, "SUNDOWN: respect previously reserved recovery, pay before windup")
	var foe := _spawn_monster(main, "slime", Vector2(600, 475))
	# 默认朝向相同会被当作背击，无法证明断暮石确实阻止了正面迎击奖励。
	foe.facing = -p.facing
	var front := Hitbox.new(foe, AttackDef.new())
	p._brace(foe, front)
	_check(p._counter_strike == null, "SUNDOWN: this same charge cannot counter to shorten weakness")
	_check(not AxeRelics.cast(p, def, SkillDB.attack(def, 1)), "SUNDOWN: cannot trigger again in weakness")
	p.attack_def.remove_meta(&"_sundown")
	p._brace(foe, front)
	_check(p._counter_strike != null, "SUNDOWN: the same frontal hit would qualify without the exemption")
	await _drop(main)

func _test_axe_defiance() -> void:
	var main := await _with_axe("defiance")
	var p := _player(main)
	var kit := SkillDB.style(p.class_id)
	var swing := p._timed(kit.heavy)
	p._release(swing)
	_check(swing.damage == 26, "DEFIANCE: ordinary heavies outside weakness")
	p.special = p.max_special
	p._tick_special(8.1)
	p._tick_special(1.0)
	swing = p._timed(kit.heavy)
	swing.branch = true
	p._release(swing)
	p._release(p.basic_combo[0])
	_check(swing.damage == 26 and p.weakened_left() == 4.0, "DEFIANCE: ordinary and derived hits cannot spend weakness")
	swing = p._timed(kit.heavy)
	p._release(swing)
	_check(swing.damage == 70 and p.weakened_left() == 2.0 and p.damage_scale(swing) == 0.5, "DEFIANCE: a miss spends half the remainder and keeps the weakness penalty")
	var blow := p._timed(p.axe_rules().blow)
	p._release(blow)
	var dive := p._timed(kit.air_heavy)
	p._release(dive)
	_check(blow.damage == 151 and dive.damage == 86 and p.weakened_left() == 0.5 and p.weakened_total() == 5.0, "DEFIANCE: charged axe and dive each halve remaining time")
	_check(kit.heavy.damage == 26 and p.axe_rules().blow.damage == 56 and kit.air_heavy.damage == 32, "DEFIANCE: templates stay intact")
	await _drop(main)

func _test_axe_thirst() -> void:
	var main := await _with_axe("thirst")
	var p := _player(main)
	var foe := _spawn_monster(main, "slime", Vector2(600, 475))
	p.special = p.max_special
	p._tick_special(1.0)
	p.hp -= 30
	var before := p.hp
	var base := SkillDB.style(p.class_id).heavy
	var swing := p._timed(base)
	p._release(swing)
	p._on_hit_landed(p, foe, Hitbox.new(p, swing), 0)
	p._on_hit_landed(p, foe, Hitbox.new(p, p.basic_combo[0]), 50)
	var copy := swing.duplicate() as AttackDef
	copy.branch = true
	p._on_hit_landed(p, foe, Hitbox.new(p, copy), 50)
	_check(p.lifesteal() == 0.0 and p.hp == before and p.bloodthirst_left() == 7.0, "THIRST: no healing, no time on release, zero damage, basic or derived hits")
	p._on_hit_landed(p, foe, Hitbox.new(p, swing), 20)
	p._on_hit_landed(p, foe, Hitbox.new(p, swing), 80)
	_check(is_equal_approx(p.bloodthirst_left(), 7.3) and p.hp == before, "THIRST: only the first positive heavy hit restores time")
	p._apply_drive(0.0, 0.6, 0.0)
	swing = p._timed(base)
	p._release(swing)
	p._on_hit_landed(p, foe, Hitbox.new(p, swing), 20)
	_check(p.bloodthirst_left() == 8.0, "THIRST: a new swing restores time up to the normal cap")
	p.stars.jewels.set_stone("pulse", "", p.stars.lit)
	p._drink(50)
	_check(p.lifesteal() == 10.0 and p.hp == before + 5, "THIRST: removing the jewel restores ordinary lifesteal")
	await _drop(main)

func _test_axe_sweep() -> void:
	var main := await _with_axe("thirst")
	var p := _player(main)
	p.special = p.max_special
	p._tick_special(2.0)
	p.attack_speed = 1.0
	p.accuracy = 500
	var hits := []
	var events := []
	p.relic_triggered.connect(func(id: String) -> void: events.append(id))
	p.battle.hit_landed.connect(func(who: Entity, _foe: Entity, hit: Hitbox, loss: int) -> void:
		if who == p and hit.def.heavy and loss > 0:
			hits.append(hit.def.damage))
	for x: int in [120, 160]:
		var foe := _spawn_monster(main, "slime", Vector2.ZERO)
		foe.max_hp = 9000
		foe.reset(p.global_position + Vector2(x, 0))
	Input.action_press("heavy_attack")
	await _step(43)
	_check(p.axe_charge() == 1.0 and events.is_empty(), "THIRST: no time gained while holding the axe")
	Input.action_release("heavy_attack")
	await _step(2)
	_check(hits == [56, 56] and events == ["thirst"], "THIRST: two damaging contacts from one charged swing earn one extension")
	await _drop(main)
