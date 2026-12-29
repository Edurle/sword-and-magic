extends "res://tests/harness.gd"
## 蚀血石实测直接扣血、星蚀互斥、逐击流血、装备结算和持续伤害的暴击来源。

func _blood_room() -> Node2D:
	var old := Game.new_class
	Game.new_class = "warrioress"
	var main := await _spawn_main()
	Game.new_class = old
	await _clear_field(main)
	var p := _player(main)
	p.reset(_at(main,Vector2(360,461)))
	p.level = CharacterDB.max_level()
	p.stars.loan = true
	p.stars.light("echo",p.level)
	p.stars.assign("echo","sky_splitter",p.class_id)
	p.stars.jewels.set_stone("pulse","gore",p.stars.lit)
	return main

func _blood_foe(main: Node2D) -> Monster:
	var m := _spawn_monster(main,"slime",Vector2(510,461))
	m.arena = _player(main).arena
	m.level = _player(main).level
	m.max_hp = 99999
	m.hp = m.max_hp
	m.ailment_resist = 0
	return m

func _blood_hit(p: Player) -> Hitbox:
	var move := AttackDef.new()
	move.skill = "sky_splitter"
	move.box = Rect2(0,0,300,450)
	move.damage = 100
	move.knockback = 0
	move.hitstop = 0
	move.stun = 0
	return Hitbox.new(p,move)

func _test_gore_hits() -> void:
	var main := await _blood_room()
	var p := _player(main)
	var m := _blood_foe(main)
	p.stars.light("wound",p.level)
	p.accuracy = 500
	p.crit_rate = 500
	p.attack_power = 237
	m.defense = 200
	m.damage_reduction = 10
	var hit := _blood_hit(p)
	var base := m.damage_taken(hit)
	var promised := roundi(base*0.16)
	var labels := []
	p.battle.ailment_applied.connect(func(target: Entity,kind: String,source: Entity) -> void:
		if target == m and source == p:
			labels.append(kind))
	_check(base > 0 and m.damage_taken(hit,true) == base and m.ailments.is_empty(),"GORE: even a guaranteed critical preview is ordinary and side-effect free")
	var boxes: Array[Hitbox] = [hit]
	p.battle._resolve(boxes,p.arena,false)
	_check(not hit.is_crit(m) and m.hp == m.max_hp-base and labels == ["bleed"],"GORE: one direct hit, one bleed event and no critical marker")
	var layer := _layer(m,"bleed")
	_check(layer.get("source") == p and layer.get("left") == 2 and layer.get("wound") == promised and not layer.has("crit"),"GORE: use 16 percent of actual damage, not critical bonus or raw power")
	for i in 4:
		m._tick_ailments(0.5)
	_check(not m.has_ailment("bleed") and m.hp == m.max_hp-base-promised and labels.size() == 1,"GORE: exact payment over four ticks without triggering more hits")
	p.stars.jewels.set_stone("pulse","",p.stars.lit)
	var next := _blood_hit(p)
	var bonus := m.damage_taken(next,true)-m.damage_taken(next)
	m.take_hit(p,next,true)
	_check(bonus > 0 and _layer(m,"bleed").get("wound") == roundi(bonus*1.6),"GORE: unsocket restores regular critical conversion")
	await _drop(main)

func _test_gore_layers() -> void:
	var main := await _blood_room()
	var p := _player(main)
	var m := _blood_foe(main)
	_wear(p,"trophy_thunder_ruins")
	p.stars.light("needle",p.level)
	p.attack_power = 510
	var move := SkillDB.attack(SkillDB.skill("sky_splitter"),1)
	StarMotion.apply(move,"echo",p.stars.mods(p.stat_bonuses))
	var paid := []
	for segment: AttackDef in [move]+move.segments:
		paid.append(m.take_hit(p,Hitbox.new(p,segment)))
	var first := _layer(m,"bleed")
	var second := _layer(m,"bleed",1)
	_check(paid.size() == 3 and not is_same(first,second) and first.get("wound") == roundi(paid[0]*0.18) and _layer(m,"bleed",2).get("wound") == roundi(paid[2]*0.18) and _layer(m,"bleed",3).is_empty(),"GORE: expanding the route yields 18 percent on all three separate echoes")
	m._tick_ailments(0.5)
	var pick := p.arts.ailments.choice(p,m)
	_check(pick.get("kind") == "bleed" and is_same(pick.get("layer"),first),"GORE: bleed trophy recognizes its owner's first layer")
	var hp := m.hp
	var due := roundi(first.get("wound",0)*1.25)
	_check(due > 0 and m.settle_bleed(first,25) and hp-m.hp == due and is_same(second,_layer(m,"bleed")),"GORE: consume remaining damage from just one layer")
	m.apply_ailment({"kind":"bleed","time":2.0,"damage":10.0},p)
	_check(not _layer(m,"bleed").has("wound") and is_same(second,_layer(m,"bleed",1)),"GORE: ordinary bleeds coexist with converted hits")
	await _drop(main)

func _test_gore_filters() -> void:
	var main := await _blood_room()
	var p := _player(main)
	var m := _blood_foe(main)
	p.attack_power = 200
	p.magic_power = 200
	var skipped := 0
	for flag: String in ["basic","unbound","field","branch","returned","pulse_only"]:
		var test := _blood_hit(p)
		match flag:
			"basic": test.def.skill = ""
			"unbound": test.def.skill = "bridge_breaker"
			"field": test.def.kind = AttackDef.Kind.FIELD
			_: test.def.set(flag,true)
		if m.take_hit(p,test,true) == m.damage_taken(test) and not m.has_ailment("bleed"):
			skipped += 1
	_check(skipped == 6,"GORE: unbound, normal and secondary hits lose crit without gaining bleed")
	var hit := _blood_hit(p)
	m.ailment_resist = 200
	_check(m.take_hit(p,hit) > 0 and not m.has_ailment("bleed"),"GORE: resistance can reject the entire bleed")
	m.ailment_resist = 0
	m.ailment_immunity = 2.0
	_check(m.take_hit(p,hit) > 0 and not m.has_ailment("bleed"),"GORE: immunity still applies")
	m.ailment_immunity = 0.0
	m.gain_shield(CharacterDB.Shield.PHYSICAL,2,3)
	_check(m.take_hit(p,hit) > 0 and not m.has_ailment("bleed"),"GORE: shield break is not a clean hit")
	hit.def.kind = AttackDef.Kind.SHOT
	hit.def.magic = true
	m.gain_shield(CharacterDB.Shield.MAGIC,2)
	_check(m.take_hit(p,hit,false,true) > 0 and m.has_ailment("bleed"),"GORE: piercing magic projectile counts as direct")
	var labels := []
	p.battle.ailment_applied.connect(func(_target: Entity,kind: String,_source: Entity) -> void:
		labels.append(kind))
	m.hp = 1
	m.take_hit(p,hit,false,true)
	_check(m.is_dead() and labels.is_empty(),"GORE: lethal shot emits no phantom bleed event")
	await _drop(main)

func _test_gore_dot() -> void:
	var main := await _blood_room()
	var p := _player(main)
	var m := _blood_foe(main)
	var burn := {"kind":"burn","time":2.0,"damage":40.0}
	p.stars.jewels.set_stone("pulse","",p.stars.lit)
	p.magic_crit_rate = 500
	m.apply_ailment(burn,p,true)
	var prior := _layer(m,"burn")
	p.stars.jewels.set_stone("pulse","gore",p.stars.lit)
	p.magic_crit_rate = 500
	m._tick_ailments(0.5)
	_check(prior.has("crit") and m.max_hp-m.hp == prior.get("per_tick"),"GORE: old burning layer cannot crit while equipped")
	m.apply_ailment(burn,p,true)
	_check(not _layer(m,"burn").has("crit"),"GORE: new damage over time cannot snapshot criticals")
	var hit := _blood_hit(p)
	hit.def.magic = true
	hit.def.skill = ""
	p.accuracy = 500
	m.crit_resist = -500
	var boxes: Array[Hitbox] = [hit]
	p.battle._resolve(boxes,p.arena,false)
	_check(hit.victims.has(m) and not hit.is_crit(m) and not m.has_ailment("bleed"),"GORE: burning and negative resistance cannot bypass the critical lock")
	m.magic_crit_rate = 500
	m.magic_power = 100
	p.shields.clear()
	p.apply_ailment(burn,m,true)
	var enemy := _layer(p,"burn")
	var hp := p.hp
	p._tick_ailments(0.5)
	_check(enemy.has("crit") and hp-p.hp > int(enemy.get("per_tick",0)),"GORE: enemy damage over time retains its own criticals")
	await _drop(main)
