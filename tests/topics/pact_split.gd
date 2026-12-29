extends "res://tests/harness.gd"
## 散射从快捷栏进入真实改型和预览。回旋用固定时刻推进，确保同一帧三路重叠与翼路单独命中。

func _archer(id: String, value: int) -> Node2D:
	var old := Game.new_class
	Game.new_class = "archer"
	var main := await _spawn_main()
	Game.new_class = old
	await _clear_field(main)
	var p := _player(main)
	p.skills.grant(id)
	p.skills.set_slot(0, id)
	var lines: Array[Dictionary] = [{"id":"pact_split","value":value}]
	p.inventory.equipped.weapon.affixes = lines
	p.inventory.changed.emit()
	p.reset(_at(main, Vector2(360,461)))
	p.facing = 1
	return main

func _test_pact_split() -> void:
	var main := await _archer("pin_feather", 55)
	var p := _player(main)
	var def := SkillDB.skill("pin_feather")
	p.stat_bonuses.art_echo = 48
	_check(PactSplit.preview(p,def) == "30%" and SkillDB.attack(def,1).spread == 0.0,
		"SPLIT: preview rounds 54 at 55 percent once and never edits the template")
	_check(p.try_cast(0) and p.attack_def != null and p.attack_def.damage == 30 and is_equal_approx(p.attack_def.spread,0.22),
		"SPLIT: the hotbar fires three lanes at the configured slope and power")
	if p.attack_def != null:
		var echo := p.attack_def.affix_echo
		_check(echo != null and echo.damage == 26 and echo.spread == 0.0 and not PactSplit.apply(p,echo),
			"SPLIT: equipment echoes keep their own native power and single lane")
	var shot := AttackDef.make({"kind":AttackDef.Kind.SHOT,"damage":50})
	_check(not PactSplit.apply(p,shot) and shot.damage == 50, "SPLIT: a basic arrow is never charged")
	shot.skill = def.id
	shot.returned = true
	_check(not PactSplit.apply(p,shot), "SPLIT: a reflected projectile stays single")
	var parts := SkillDB.attack(SkillDB.skill("twin_fang"),1)
	parts.kind = AttackDef.Kind.MELEE
	_check(PactSplit.apply(p,parts) and parts.damage == 59 and parts.spread == 0.0 and parts.segments[0].damage == 45,
		"SPLIT: mixed attacks keep melee damage and apply only to the arrow")
	var other: AttackDef = parts.segments[0]
	other.spread = 0.0
	other.skill = def.id
	_check(not PactSplit.apply(p,parts), "SPLIT: a follow-up with another skill ID does not inherit the pact")
	shot.returned = false
	shot.damage = 0
	_check(not PactSplit.apply(p,shot) and shot.damage == 0, "SPLIT: harmless shots stay harmless")
	var cfg := GearDB._pacts
	GearDB._pacts = {}
	var skipped := not PactSplit.apply(p,SkillDB.attack(def,1))
	GearDB._pacts = cfg
	_check(skipped, "SPLIT: missing slope never lowers power without extra lanes")
	p.stat_bonuses.erase("pact_split")
	_check(not PactSplit.apply(p,SkillDB.attack(def,1)) and PactSplit.preview(p,def).is_empty(),
		"SPLIT: removing the pact restores ordinary shots")
	await _drop(main)

func _test_pact_split_fan() -> void:
	var main := await _archer("pin_feather",70)
	var p := _player(main)
	var def := SkillDB.skill("pin_feather")
	_check(PactSplit.preview(p,def) == "38%" and PactSplit.preview(p,SkillDB.skill("hawk_rise")).is_empty(),
		"SPLIT: top roll applies only to projectiles")
	var plan := StarText.project(p,def,"",{},null,"fan")
	_check(not plan.split and plan.motion.damage == 43 and is_equal_approx(plan.motion.spread,0.26),
		"SPLIT: fan rune preview pays only its own cost and never adds lanes")
	p.arts._moves[def.id] = {"pattern":"fan","slope":0.18}
	_check(PactSplit.preview(p,def).is_empty(), "SPLIT: an equipment fan needs no second split")
	p.arts._moves.clear()
	p.height = 90.0
	p.velocity = Vector2(100,0)
	_check(PactSplit.preview(p,def).is_empty() and p.velocity.x == 100.0,
		"SPLIT: airborne preview sees the native fan without stopping the player")
	_check(p.try_cast(0) and p.attack_def != null and p.attack_def.damage == 54 and is_equal_approx(p.attack_def.spread,0.21),
		"SPLIT: a native air fan keeps its original width and power")
	await _drop(main)

func _test_pact_split_volley() -> void:
	var main := await _archer("whistling_arrow",60)
	var p := _player(main)
	var def := SkillDB.skill("whistling_arrow")
	var chart := p.stars
	chart.jewels.progress.volley = 1
	chart.light("pulse",30)
	chart.jewels.set_stone("pulse","volley",chart.lit)
	chart.light("bind",30)
	chart.assign("bind",def.id,p.class_id)
	p.special = 30
	_check(PactSplit.preview(p,def) == "11% × 3" and p.special == 30,
		"SPLIT: bind and volley resolve before the lane penalty in preview")
	_check(p.try_cast(0) and p.special == 10 and p._segments.size() == 3 and p._segments.all(
		func(hit: AttackDef) -> bool: return hit.damage == 11 and Projectile.slopes(hit).size() == 3),
		"SPLIT: one payment launches three timed volleys at the previewed power")
	if p._segments.size() == 3:
		_check(p._segments[0].ailment.is_empty() and p._segments[2].ailment.get("kind") == "root",
			"SPLIT: only the last beat roots")
	await _drop(main)

func _test_pact_split_return() -> void:
	var main := await _archer("pin_feather",60)
	var p := _player(main)
	p.special = 0
	p.accuracy = 500
	p.crit_rate = -500
	p.attack_power = 200
	var shot := AttackDef.make({"skill":"pin_feather","kind":AttackDef.Kind.SHOT,"box":Rect2(-12,4,24,120),
		"area":HitArea.rect(-12,-9,24,18),"damage":100,"aim_gain":7,"knockback":0,"hitstop":0,"stun":0,
		"shot_speed":600,"range":300})
	BuildMotion.apply(shot,{"pattern":"return","range":300},{})
	_check(PactSplit.apply(p,shot) and shot.damage == 43 and shot.returning, "SPLIT: return and lane split coexist")
	var room := _room(main)
	for y in [461,501]:
		var m := _spawn_monster(main,"slime",Vector2(540,y))
		m.arena = room.arena
		m.max_hp = 99999
		m.hp = m.max_hp
		m.hurt_radius = 50 if y == 461 else 8
	var hits := []
	p.battle.hit_landed.connect(func(_a: Entity, target: Entity, box: Hitbox, _damage: int) -> void:
		if box.def == shot:
			hits.append(target))
	Projectile.launch(room.world,room.arena,p,shot)
	for dt: float in [0.3,0.4]:
		for h: Projectile in p.battle.hazards:
			h._physics_process(dt)
		p.battle._resolve_hits()
	_check(hits.size() == 4 and hits[0] != hits[1] and hits.count(hits[0]) == 2 and hits.count(hits[1]) == 2 and p.special == 7,
		"SPLIT: overlapping lanes and a flank hit once per target each way and pay Aim once")
	await _drop(main)
