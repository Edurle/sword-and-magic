extends "res://tests/harness.gd"
## 碎盾之心按挥出的一击结算。区分剩余盾值、碎层与装备回充，实测蓄斧、落地和发箭。
const PHYS := CharacterDB.Shield.PHYSICAL
const MAGE := CharacterDB.Shield.MAGIC

func _with_heart(job: String) -> Node2D:
	var old := Game.new_class
	Game.new_class = job
	var main := await _spawn_main()
	Game.new_class = old
	_pacify(main)
	var p := _player(main)
	p.stars.loan = true
	p.stars.light("pulse", 30)
	p.stars.jewels.set_stone("pulse", "shatter", p.stars.lit)
	p.reset(_at(main, Vector2(508, 475)))
	p.facing = 1
	p.accuracy = 500
	p.attack_speed = 1.0
	p.shields.clear()
	return main

func _test_legend_layers() -> void:
	var main := await _with_heart("steamwright")
	var p := _player(main)
	var base := SkillDB.style(p.class_id).heavy
	p.max_hp = 1000
	p.hp = 1000
	p.gain_shield(PHYS, 10.0, 50)
	p.gain_shield(MAGE, 10.0, 300, -1, 2)
	p._absorb(true, 250)
	var events := []
	p.ward_spent.connect(func(amount: int, boost: int) -> void: events.append([amount, boost]))
	p.shield_broken.connect(func(_e: Entity, kind: int) -> void: events.append(kind))
	p.shield_layer_broken.connect(func(_e: Entity, kind: int, left: int) -> void: events.append([kind, left]))
	p.shield_absorbed.connect(func(_e: Entity, _k: int, _n: int) -> void: events.append("absorbed"))
	var swing := p._timed(base)
	p._release(swing)
	_check(events == [PHYS, [50, 42]] and swing.damage == 34 and not p.has_shield(PHYS), "HEART: half-cap boost, physical wins a tie on remaining values")
	_check(_shield_stat(p, MAGE, "layers") == 2 and _shield_stat(p, MAGE, "amount") == 50, "HEART: a larger initial shield does not win the tie")
	events.clear()
	p.gain_shield(PHYS, 10.0, 20)
	p._release(p._timed(base))
	_check(events == [[MAGE, 1], [50, 42]] and _shield_stat(p, MAGE, "amount") == 300, "HEART: biggest current layer spent, refill only the next layer")
	events.clear()
	swing = p._timed(base)
	p._release(swing)
	_check(events == [MAGE, [300, 84]] and not p.has_shield(MAGE) and swing.damage == 44, "HEART: full layer paid even at the power cap")
	_check(base.damage == 24 and p.hp == 1000 and _shield_stat(p, PHYS, "amount") == 20, "HEART: no damage to wearer, no mutation of style or second shield")
	await _drop(main)

func _test_legend_exclusions() -> void:
	var main := await _with_heart("warrioress")
	var p := _player(main)
	var base := SkillDB.style(p.class_id).heavy
	var paid := []
	p.ward_spent.connect(func(n: int, pct: int) -> void: paid.append([n, pct]))
	var swing := p._timed(base)
	p._release(swing)
	_check(paid.is_empty() and swing.damage == 26, "HEART: no shield, normal heavy")
	p.gain_shield(PHYS, 5.0, -1.0, 3)
	p._release(p._timed(base))
	_check(paid.is_empty() and _shield_stat(p, PHYS, "hits") == 3, "HEART: hit shields are never spent")
	p.gain_shield(MAGE, 5.0, 120)
	p._release(p.basic_combo[0])
	p._release(SkillDB.attack(SkillDB.skill("flame_slash"), 1))
	swing = p._timed(base)
	swing.branch = true
	p._release(swing)
	_check(paid.is_empty() and _shield_stat(p, MAGE, "amount") == 120, "HEART: basic, skill and derived attacks leave both shields alone")
	p.stars.jewels.set_stone("pulse", "", p.stars.lit)
	p._release(p._timed(base))
	_check(paid.is_empty() and p.has_shield(MAGE), "HEART: unsocketing disables sacrifice immediately")
	await _drop(main)

func _test_legend_axe() -> void:
	var main := await _with_heart("warrioress")
	var p := _player(main)
	var hits := []
	var paid := []
	p.ward_spent.connect(func(n: int, pct: int) -> void: paid.append([n, pct]))
	p.battle.hit_landed.connect(func(who: Entity, _foe: Entity, hit: Hitbox, _loss: int) -> void:
		if who == p and hit.def.heavy:
			hits.append(hit.def.damage))
	for x: int in [120, 160]:
		var foe := _spawn_monster(main, "slime", Vector2.ZERO)
		foe.max_hp = 9000
		foe.reset(p.global_position + Vector2(x, 0))
	p.gain_shield(PHYS, 10.0, 200, -1, 2)
	Input.action_press("heavy_attack")
	await _step(43)
	_check(p.axe_charge() == 1.0 and paid.is_empty() and hits.is_empty(), "HEART: no payment while holding a charged axe")
	Input.action_release("heavy_attack")
	await _step(2)
	_check(hits == [103, 103] and paid == [[200, 84]] and _shield_stat(p, PHYS, "layers") == 1, "HEART: two real targets receive the same charged blow for one layer")
	_check(p.can_pursue() and p.axe_rules().blow.damage == 56, "HEART: keep break pursuit and leave charged template alone")
	await _drop(main)

func _test_legend_launch() -> void:
	var main := await _with_heart("archer")
	var p := _player(main)
	var paid := []
	var shots := []
	p.ward_spent.connect(func(n: int, pct: int) -> void: paid.append([n, pct]))
	p.fx_released.connect(func(_a: Entity, move: AttackDef) -> void: shots.append(move.damage))
	p.gain_shield(MAGE, 10.0, 120)
	p._start_heavy()
	await _step(5)
	p.reset(p.global_position)
	await _step(40)
	_check(paid.is_empty() and shots.is_empty() and p.has_shield(MAGE), "HEART: interruption before release spends nothing")
	p.special = p.max_special
	Input.action_press("heavy_attack")
	await _step(50)
	Input.action_release("heavy_attack")
	_check(shots == [77] and paid == [[120, 84]] and not p.has_shield(MAGE), "HEART: charged arrow pays at launch, even without targets")
	await _drop(main)
	main = await _with_heart("sorceress")
	p = _player(main)
	p.gain_shield(PHYS, 10.0, 140)
	paid.clear()
	p.ward_spent.connect(func(n: int, pct: int) -> void: paid.append([n, pct]))
	var landings := []
	p.attack_active.connect(func(who: Entity, box: Hitbox) -> void:
		if box.def.plunge:
			landings.append([who.height, box.def.damage]))
	await _tap("jump")
	await _tap("attack")
	await _step(3)
	await _tap("heavy_attack")
	var dive := await _until(func() -> bool: return p.attack_def != null and p.attack_def.plunge, 24)
	_check(dive and p.is_airborne() and paid.is_empty(), "HEART: dive does not pay in the air")
	await _until(func() -> bool: return not p.is_airborne() and p._next_segment > 0, 30)
	_check(paid == [[140, 84]] and landings == [[0.0, 42]], "HEART: aerial heavy spends at ground contact")
	await _drop(main)

func _test_legend_recharge() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ItemDB.PATH))
	data.items.append({"id":"probe_ward_ring","name":"Probe Ward Ring","type":"equipment","slot":"ring","level":1,"rarity":"common","icon":"res://icon.svg","shield":{"kind":"magic","amount":100,"cooldown":5}})
	ItemDB._reset()
	ItemDB._parse(data)
	ItemDB._loaded = true
	var main := await _with_heart("steamwright")
	var p := _player(main)
	_wear(p, "probe_ward_ring")
	_check(_shield_stat(p, MAGE, "amount") == 100, "HEART: equipment supplies a real numerical shield")
	p._release(p._timed(SkillDB.style(p.class_id).heavy))
	p._tick_kept_shields(4.5)
	_check(not p.has_shield(MAGE), "HEART: sacrificing the final layer starts equipment cooldown")
	p._tick_kept_shields(0.6)
	_check(_shield_stat(p, MAGE, "amount") == 100, "HEART: equipment replenishes its full shield when ready")
	await _drop(main)
	ItemDB._reset()
	ItemDB.ensure_loaded()
