extends "res://tests/harness.gd"
## 实战快捷栏与无盾直击。只给现有实物设词条，伤害与触发统一经过 BattleSpace。

func _setup(job: String, skill: String, lines: Array[Dictionary]) -> Node2D:
	var old := Game.new_class
	Game.new_class = job
	var main := await _spawn_main()
	Game.new_class = old
	await _clear_field(main)
	var p := _player(main)
	p.skills.grant(skill)
	p.skills.set_slot(0, skill)
	p.inventory.equipped.weapon.affixes = lines
	p.inventory.changed.emit()
	p.reset(_at(main, Vector2(360,461)))
	p.facing = 1
	return main

func _foe(main: Node2D, distance: int, crit := false) -> Monster:
	var p := _player(main)
	var m := _spawn_monster(main, "slime", Vector2.ZERO)
	m.arena = p.arena
	m.max_hp = 50000
	m.reset(p.global_position + Vector2(distance,0))
	m.facing = -1
	p.accuracy = 500
	p.crit_rate = 500 if crit else -500
	p.magic_crit_rate = p.crit_rate
	return m

func _record(p: Player) -> Array:
	var hits := []
	p.battle.hit_landed.connect(func(a: Entity, foe: Entity, box: Hitbox, damage: int) -> void:
		if a == p and damage > 0:
			hits.append([box.def.skill, box.def.damage, box.def.branch, box.is_crit(foe)]))
	return hits

func _test_affix_echo() -> void:
	var main := await _setup("archer", "pin_feather", [{"id":"art_edge","value":2}, {"id":"art_echo","value":48}])
	var p := _player(main)
	_foe(main, 230)
	var hits := _record(p)
	var casts := []
	p.skill_cast.connect(func(def: SkillDef, rank: int, _healed: int) -> void: casts.append([def.id,rank]))
	_check(p.try_cast(0) and p.attack_def != null and p.attack_def.damage == 72 \
		and p.attack_def.affix_echo != null and p.attack_def.affix_echo.aim_gain == 0, "ECHO: +2 levels raise Woodland Arrow to rank 3 and only its native hit carries Aim")
	await _step(18)
	_check(hits == [["pin_feather",72,false,false]], "ECHO: the arrow connects before the echo")
	await _step(53)
	_check(hits == [["pin_feather",72,false,false],["pin_feather",35,true,false]], "ECHO: one delayed arrow uses the effective rank and rounded affix percentage")
	_check(casts == [["pin_feather",3]] and p.special == 10 and p.skills.cooldown_total("pin_feather") == 4, "ECHO: one cast, cooldown and native Aim payment")
	await _drop(main)

func _test_affix_critical() -> void:
	var main := await _setup("warrioress", "moon_hook", [{"id":"art_point","value":2}, {"id":"art_crit","value":46}])
	var p := _player(main)
	p.skills.grant("flame_slash")
	_foe(main, 128, true)
	var hits := _record(p)
	var fees := []
	p.resource_paid.connect(func(cost: int, _hp: int, _sp: float, _sigils: int) -> void: fees.append(cost))
	_check(p.try_cast(0), "PURSUIT: release a different learned melee skill")
	await _step(65)
	_check(hits == [["moon_hook",50,false,true],["flame_slash",26,true,true]], "PURSUIT: the critical hit releases the level-3 Axe Butt as a secondary hit")
	_check(p.skills.cooldown_total("flame_slash") == 0 and fees == [8] and p.special == 0, "PURSUIT: no second mana cost, cooldown or axe resource payout")
	_check(is_equal_approx(p.inventory.equipped.weapon.durability, 23.8), "PURSUIT: the secondary strike does not wear the weapon again")
	_check(p.affix_strike._left > 0 and p.affix_strike._pending.is_empty(), "PURSUIT: a secondary critical cannot queue more hits")
	await _drop(main)

func _test_affix_gate() -> void:
	var main := await _setup("sorceress", "thunder_strike", [{"id":"art_crit","value":40}])
	var p := _player(main)
	p.skills.ranks.erase("ember_bolt")
	var m := _foe(main, 302, true)
	var swing := SkillDB.attack(SkillDB.skill("thunder_strike"),1)
	swing.knockback = 0
	swing.elements.clear()
	var attempt := func() -> void:
		var boxes: Array[Hitbox] = [Hitbox.new(p, swing)]
		p.battle._resolve(boxes, p.arena, false)
	attempt.call()
	_check(m.hp < m.max_hp and p.affix_strike._left == 0, "PURSUIT: a real critical cannot borrow an unlearned spell")
	p.skills.grant("ember_bolt")
	_foe_crit(p, true)
	m.gain_shield(CharacterDB.Shield.MAGIC, 2, 1)
	attempt.call()
	_check(not m.has_shield(CharacterDB.Shield.MAGIC) and p.affix_strike._left == 0, "PURSUIT: shield overflow does not count")
	_foe_crit(p, false)
	attempt.call()
	_check(p.affix_strike._left == 0, "PURSUIT: ordinary direct damage cannot trigger a critical effect")
	_foe_crit(p, true)
	var box := Hitbox.new(p, swing)
	box.area = true
	p.affix_strike.critical(p, box)
	box.area = false
	swing.branch = true
	p.affix_strike.critical(p, box)
	swing.branch = false
	swing.skill = "ember_bolt"
	p.affix_strike.critical(p, box)
	_check(p.affix_strike._pending.is_empty() and p.affix_strike._left == 0, "PURSUIT: reject area ticks, branches and the follow-up skill itself")
	swing.skill = ""
	attempt.call()
	attempt.call()
	_check(p.affix_strike._pending.size() == 1 and p.affix_strike._left == 2.0, "PURSUIT: two critical basic hits share one internal cooldown")
	p.affix_strike.advance(p, 2.1)
	attempt.call()
	_check(p.affix_strike._left == 2.0, "PURSUIT: a new hit works after the cooldown")
	await _drop(main)

func _foe_crit(p: Player, enabled: bool) -> void:
	p.accuracy = 500
	p.magic_crit_rate = 500 if enabled else -500

func _test_affix_rhythm() -> void:
	var main := await _setup("steamwright", "steam_bolt", [{"id":"art_crit","value":40}])
	var p := _player(main)
	p.skills.grant("rivet_salvo")
	p.inventory.equipped.shoes.affixes.append({"id":"art_echo","value":40})
	p.inventory.changed.emit()
	_foe(main, 180, true)
	var hits := _record(p)
	var times := []
	p.fx_released.connect(func(_p: Entity, move: AttackDef) -> void:
		if move.skill == "rivet_salvo":
			times.append(Engine.get_physics_frames()))
	_check(p.try_cast(0), "PURSUIT: trigger echo and pursuit on the same cast")
	await _step(70)
	_check(times.size() == 3 and times[1] - times[0] >= 10 and times[2] - times[1] >= 10, "PURSUIT: retain all three rivets and their native timing")
	_check(hits.size() == 5 and hits[1] == ["steam_bolt",28,true,true] and hits[4] == ["rivet_salvo",21,true,true], "PURSUIT: one echo and one whole salvo deal real damage without recursive triggers")
	_check(p.special == 20, "PURSUIT: the extra bolts never charge heat")
	await _drop(main)

func _test_affix_reset() -> void:
	var main := await _setup("sorceress", "thunder_strike", [{"id":"art_echo","value":40}])
	var p := _player(main)
	_foe(main, 310)
	var hits := _record(p)
	_check(p.try_cast(0), "ECHO: start a lightning cast")
	p.reset_practice(p.global_position)
	await _step(35)
	_check(hits.is_empty(), "ECHO: an interrupted startup emits no echo")
	_foe_crit(p,false)
	_check(p.try_cast(0), "ECHO: begin a new cast after reset")
	await _step(16)
	_check(p.affix_strike._pending.size() == 1 and hits.size() == 1, "ECHO: released lightning has one pending echo")
	p.reset_practice(p.global_position)
	await _step(32)
	_check(hits.size() == 1 and p.affix_strike._pending.is_empty(), "ECHO: no delayed hits leak across practice resets")
	await _drop(main)
