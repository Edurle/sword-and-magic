extends "res://tests/harness.gd"
## 星盘命中与击杀。实测暴击、流血跳数、装备迸血和定身传播，不依赖随机伤害。

func _impact_room(ids: Array) -> Node2D:
	var old := Game.new_class
	Game.new_class = "warrioress"
	var main := await _spawn_main()
	Game.new_class = old
	await _clear_field(main)
	var p := _player(main)
	p.reset(_at(main,Vector2(360,461)))
	p.level = CharacterDB.max_level()
	for id: String in ids:
		p.stars.light(id,p.level)
	p.accuracy = 500
	p.crit_rate = 500
	p.magic_crit_rate = 500
	return main

func _impact_foe(main: Node2D, x := 510) -> Monster:
	var m := _spawn_monster(main,"slime",Vector2(x,461))
	m.arena = _player(main).arena
	m.level = _player(main).level
	m.max_hp = 99999
	m.hp = m.max_hp
	m.ailment_resist = 0
	return m

func _impact_box(p: Player) -> Hitbox:
	var move := AttackDef.new()
	move.skill = "sky_splitter"
	move.box = Rect2(0,0,300,450)
	move.damage = 100
	move.knockback = 0
	move.hitstop = 0
	move.stun = 0
	return Hitbox.new(p,move)

func _test_impact_wound() -> void:
	var main := await _impact_room(["wound"])
	var p := _player(main)
	var m := _impact_foe(main)
	p.attack_power = 101
	p.crit_damage = 33
	m.defense = 200
	m.damage_reduction = 10
	var hit := _impact_box(p)
	var base := m.damage_taken(hit)
	var crit := m.damage_taken(hit,true)
	var total := roundi((crit-base)*1.6)
	var payments := []
	var labels := []
	p.battle.ailment_applied.connect(func(target: Entity,kind: String,source: Entity) -> void:
		if target == m and source == p:
			labels.append(kind))
	p.battle.ailment_ticked.connect(func(target: Entity,kind: String,source: Entity,damage: int) -> void:
		if target == m and source == p and kind == "bleed":
			payments.append(damage))
	_check(crit > base and total > 6 and m.ailments.is_empty(),"STAR IMPACT: damage query is pure")
	var boxes: Array[Hitbox] = [hit]
	p.battle._resolve(boxes,p.arena,false)
	var layer := _layer(m,"bleed")
	_check(hit.is_crit(m) and m.hp == m.max_hp-base and labels == ["bleed"],"STAR IMPACT: direct hit stays critical while bonus becomes bleed")
	_check(layer.get("source") == p and layer.get("left") == 3 and layer.get("wound") == total and not layer.has("crit"),"STAR IMPACT: convert final bonus once after defense and reduction")
	p.crit_damage += 100
	for i in 6:
		m._tick_ailments(0.5)
	_check(payments.size() == 6 and m.max_hp-m.hp == base+total and not m.has_ailment("bleed"),"STAR IMPACT: six ticks pay exact remainder without recursive criticals")
	await _drop(main)

func _test_impact_segments() -> void:
	var main := await _impact_room(["wound"])
	var p := _player(main)
	_wear(p,"trophy_thunder_ruins")
	var m := _impact_foe(main)
	var motion := SkillDB.attack(SkillDB.skill("thunder_strike"),1)
	StarMotion.apply(motion,"echo",{})
	for move: AttackDef in [motion]+motion.segments:
		m.take_hit(p,Hitbox.new(p,move),true)
	var first := _layer(m,"bleed")
	var second := _layer(m,"bleed",1)
	_check(first.get("wound",0) > 0 and not is_same(first,second) and _layer(m,"bleed",2).get("wound") == first.get("wound") and _layer(m,"bleed",3).is_empty(),"STAR IMPACT: three independent layers from magic echo")
	m._tick_ailments(0.5)
	var choice := p.arts.ailments.choice(p,m)
	_check(choice.get("kind") == "bleed" and is_same(choice.get("layer"),first),"STAR IMPACT: trophy recognizes transformed wound as player bleed")
	var hp := m.hp
	var due := roundi(float(first.get("wound",0))*1.25)
	_check(not first.is_empty() and m.settle_bleed(first,25) and m.hp == hp-due and due > 0 and is_same(_layer(m,"bleed"),second),"STAR IMPACT: pay only remaining damage on one bleed layer")
	var bleed := {"kind":"bleed","time":3.0,"damage":10.0}
	m.apply_ailment(bleed,p)
	m.apply_ailment(bleed,p)
	_check(not _layer(m,"bleed").has("wound") and is_same(_layer(m,"bleed",1),second) and _layer(m,"bleed",3).is_empty(),"STAR IMPACT: ordinary bleed refreshes without replacing transformed hits")
	var ordinary := _layer(m,"bleed")
	m.take_hit(p,Hitbox.new(p,motion),true)
	_check(is_same(ordinary,_layer(m,"bleed")) and is_same(second,_layer(m,"bleed",1)) and _layer(m,"bleed",3).get("wound",0) > 0,"STAR IMPACT: a later critical appends without replacing an ordinary bleed")
	await _drop(main)

func _test_impact_safety() -> void:
	var main := await _impact_room([])
	var p := _player(main)
	var m := _impact_foe(main)
	var hit := _impact_box(p)
	_check(m.take_hit(p,hit,true) == m.damage_taken(hit,true) and not m.has_ailment("bleed"),"STAR IMPACT: ordinary critical with no allocation")
	p.stars.light("wound",p.level)
	var skipped := 0
	for flag: String in ["basic","branch","returned","pulse_only","field"]:
		var test := _impact_box(p)
		match flag:
			"basic": test.def.skill = ""
			"field": test.def.kind = AttackDef.Kind.FIELD
			_: test.def.set(flag,true)
		var crit := m.damage_taken(test,true)
		if m.take_hit(p,test,true) == crit and not m.has_ailment("bleed"):
			skipped += 1
	_check(skipped == 5,"STAR IMPACT: basic attack and secondary damage never convert")
	var expected := m.damage_taken(hit,true)
	m.ailment_resist = 200
	_check(m.take_hit(p,hit,true) == expected and not m.has_ailment("bleed"),"STAR IMPACT: full resistance retains critical")
	m.ailment_resist = 0
	m.gain_shield(CharacterDB.Shield.PHYSICAL,2,3)
	_check(m.take_hit(p,hit,true) == expected-3 and not m.has_ailment("bleed"),"STAR IMPACT: shield-breaking blow retains critical")
	_check(m.take_hit(p,hit,false) == m.damage_taken(hit) and not m.has_ailment("bleed"),"STAR IMPACT: normal hit cannot convert")
	await _drop(main)

func _test_impact_relay() -> void:
	var main := await _impact_room(["relay"])
	var p := _player(main)
	var origin := _impact_foe(main)
	var third := _impact_foe(main,795)
	var second := _impact_foe(main,725)
	var first := _impact_foe(main,665)
	var armored := _impact_foe(main,530)
	armored.super_armor = true
	var warded := _impact_foe(main,550)
	warded.gain_shield(CharacterDB.Shield.MAGIC,3)
	var immune := _impact_foe(main,570)
	immune.ailment_resist = 200
	var frozen := _impact_foe(main,590)
	frozen.apply_ailment({"kind":"freeze","time":2.0},p)
	var roots := []
	p.battle.ailment_applied.connect(func(target: Entity,kind: String,source: Entity) -> void:
		if source == p and kind == "root":
			roots.append(target))
	var move := SkillDB.attack(SkillDB.skill("sky_splitter"),1)
	StarMotion.apply(move,"bind",{})
	origin.try_ailment(move.ailment,p)
	origin.hp = 1
	origin.take_hit(p,_impact_box(p))
	_check(origin.is_dead() and roots == [first,second] and not third.is_rooted(),"STAR IMPACT: kill selects two nearest eligible targets in order")
	_check(not armored.is_rooted() and not warded.is_rooted() and not immune.is_rooted() and frozen.is_frozen(),"STAR IMPACT: respect armor, wards, immunity and existing control")
	var layer := _layer(first,"root")
	_check(layer.get("source") == p and is_equal_approx(layer.get("left",0.0),0.9) and layer.get("relayed",false),"STAR IMPACT: propagated root is shorter and marked")
	first.hp = 1
	first.take_hit(p,_impact_box(p))
	_check(not third.is_rooted() and roots.size() == 2,"STAR IMPACT: relayed roots do not propagate")
	await _drop(main)

func _test_impact_sources() -> void:
	var main := await _impact_room(["relay","wound"])
	var p := _player(main)
	var other := _impact_foe(main,660)
	var far := _impact_foe(main,871)
	var victim := _impact_foe(main)
	var root := {"kind":"root","time":1.2}
	victim.hp = 1
	victim.apply_ailment(root,other)
	victim.take_hit(p,_impact_box(p))
	_check(not other.is_rooted(),"STAR IMPACT: foreign root cannot relay")
	victim = _impact_foe(main)
	victim.hp = 1
	victim.apply_ailment(root,p)
	victim.take_hit(other,Hitbox.new(other,_impact_box(p).def))
	_check(not other.is_rooted(),"STAR IMPACT: foreign damage cannot relay")
	victim = _impact_foe(main)
	victim.apply_ailment(root,p)
	victim.die()
	_check(not other.is_rooted(),"STAR IMPACT: forced room cleanup is not a player kill")
	victim = _impact_foe(main)
	var hit := _impact_box(p)
	victim.hp = victim.damage_taken(hit)+1
	victim.apply_ailment(root,p)
	victim.take_hit(p,hit,true)
	_check(victim.hp == 1 and not other.is_rooted(),"STAR IMPACT: missing immediate critical bonus delays the kill")
	victim._tick_ailments(0.5)
	_check(victim.is_dead() and other.is_rooted() and not far.is_rooted(),"STAR IMPACT: player's bleed kill propagates within 360 pixels")
	await _drop(main)
