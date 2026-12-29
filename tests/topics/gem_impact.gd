extends "res://tests/harness.gd"
## 先验证改型与职业追加段的次序，再用真正的战斗结算检查护盾、贯穿和同一施放的去重。

func _test_bond_pull() -> void:
	var move := SkillDB.attack(SkillDB.skill("sky_splitter"),1)
	StarMotion.apply(move,"echo",{})
	var tail: AttackDef = move.segments.back()
	var original := tail.stun
	var damage := tail.damage
	GemImpact.apply(move,{"kind":"pull","pull_speed":1080,"value":130})
	_check(not move.hook and move.bond_cast.is_empty() and not move.segments[0].hook,"GEM IMPACT: opening echo hits are not hooks")
	_check(tail.hook and tail.knockback == 1080 and tail.launch == 0 and tail.down == 0,"GEM IMPACT: hook replaces the original launch and knockdown")
	_check(is_equal_approx(tail.stun,original+0.13) and tail.damage == damage,"GEM IMPACT: final stagger adds to the existing duration without extra damage")
	var hold := SkillDB.attack(SkillDB.skill("sky_splitter"),1)
	StarMotion.apply(hold,"bind",{})
	var root := hold.ailment.duplicate()
	GemImpact.apply(hold,{"kind":"pull","pull_speed":930,"value":80})
	_check(hold.hook and hold.knockback == 930 and root.get("kind") == "root" and hold.ailment == root,"GEM IMPACT: Seal keeps its root and accepts the configured pull speed")

func _test_bond_burst() -> void:
	var axe := AttackDef.make({"skill":"sky_splitter","damage":55,"poise":2})
	GemImpact.apply(axe,{"kind":"burst","value":12,"poise":1})
	_check(axe.damage == 62 and axe.poise == 3,"GEM IMPACT: round the final multiplier and add to existing axe wear")
	var shot := AttackDef.make({"skill":"whistling_arrow","kind":AttackDef.Kind.SHOT,"damage":100})
	BowRelics._burst(shot,40)
	var burst := {"kind":"burst","value":24,"poise":3}
	GemImpact.apply(shot,burst)
	_check(shot.damage == 40 and shot.segments[0].damage == 40 and shot.segments[1].damage == 50,"GEM IMPACT: only the last Volley arrow benefits after its own scaling")
	_check(shot.segments[1].poise == 0 and shot.bond_cast.is_empty() and shot.segments[0].bond_cast.is_empty(),"GEM IMPACT: no axe wear for arrows or early hit events")
	var echo := SkillDB.attack(SkillDB.skill("thunder_strike"),1)
	StarMotion.apply(echo,"echo",{"echo":{"beats":4,"echo":28}})
	GemImpact.apply(echo,burst)
	_check(StarText.hits(echo) == "56% × 3 + 69%","GEM IMPACT: the finisher scales one hit, not the complete spell")

func _test_bond_limits() -> void:
	var skipped := 0
	for flags: Dictionary in [{"skill":""},{"branch":true},{"returned":true},{"pulse_only":true},{"damage":0},{"kind":AttackDef.Kind.FIELD}]:
		var move := AttackDef.make({"skill":"sky_splitter","damage":80}.merged(flags,true))
		var before := move.damage
		GemImpact.apply(move,{"kind":"burst","value":18,"poise":2})
		GemImpact.apply(move,{"kind":"relay","value":400})
		if move.damage == before and move.poise == 0 and move.bond_cast.is_empty():
			skipped += 1
	_check(skipped == 6,"GEM IMPACT: basic, branch, returned, pulse, zero and field hits never participate")
	var move := AttackDef.make({"skill":"sky_splitter","damage":80})
	var secondary := AttackDef.make({"skill":"sky_splitter","damage":80,"branch":true})
	var other := AttackDef.make({"skill":"flame_slash","damage":80})
	move.segments = [secondary,other]
	GemImpact.apply(move,{})
	_check(move.damage == 80 and move.bond_cast.is_empty(),"GEM IMPACT: no bond leaves the attack alone")
	GemImpact.apply(move,{"kind":"burst","value":18,"poise":2})
	_check(move.damage == 94 and move.poise == 2 and secondary.damage == 80 and other.damage == 80,"GEM IMPACT: extra effects and a different skill cannot take the final bonus")
	_check((move.duplicate() as AttackDef).bond_cast.is_empty(),"GEM IMPACT: derived copies do not inherit the original cast record")

func _impact_room(events: Array) -> Node2D:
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
	p.stars.light("focus",p.level)
	p.stars.assign("focus","bridge_breaker",p.class_id)
	p.stars.light("bind",p.level)
	p.stars.assign("bind","sundering_dusk",p.class_id)
	p.attack_power = 200
	p.accuracy = 500
	p.crit_rate = -500
	p.facing = 1
	p.bond_triggered.connect(func(kind: String,value: int) -> void: events.append([kind,value]))
	return main

func _impact_foe(main: Node2D,x: int) -> Monster:
	var m := _spawn_monster(main,"slime",Vector2(x,461))
	m.arena = _player(main).arena
	m.max_hp = 99999
	m.hp = m.max_hp
	return m

func _swing() -> AttackDef:
	return AttackDef.make({"skill":"sky_splitter","damage":100,"box":Rect2(0,0,400,450),"knockback":0,"hitstop":0.0})

func _resolve_hit(p: Player,move: AttackDef) -> void:
	var boxes: Array[Hitbox] = [Hitbox.new(p,move)]
	p.battle._resolve(boxes,p.arena,false)

func _test_bond_landing() -> void:
	var events := []
	var main := await _impact_room(events)
	var p := _player(main)
	var a := _impact_foe(main,510)
	var b := _impact_foe(main,560)
	var pull := _swing()
	GemImpact.apply(pull,{"kind":"pull","pull_speed":1080,"value":130})
	_resolve_hit(p,pull)
	_check(a.knockback.x < 0 and b.knockback.x < 0 and is_equal_approx(a.hurt_timer,0.38),"GEM IMPACT: hook pulls both enemies toward the caster and adds stagger")
	_check(events == [["pull",130]],"GEM IMPACT: a sweep reports one hook")
	var burst := _swing()
	GemImpact.apply(burst,{"kind":"burst","value":18,"poise":2})
	_resolve_hit(p,burst)
	_check(a.poise_lost() == 2 and b.poise_lost() == 2 and events == [["pull",130],["burst",18]],"GEM IMPACT: every target suffers axe wear but one burst is recorded")
	await _drop(main)

func _test_bond_relay() -> void:
	var events := []
	var main := await _impact_room(events)
	var p := _player(main)
	var a := _impact_foe(main,510)
	var b := _impact_foe(main,560)
	var book := p.skills
	book.set_cooldown("sky_splitter",6,5)
	book.set_cooldown("bridge_breaker",9,4)
	book.set_cooldown("sundering_dusk",12,0.25)
	book.set_cooldown("flame_slash",5,3)
	var move := _swing()
	move.kind = AttackDef.Kind.SHOT
	move.segments = [_swing(),_swing(),_swing()]
	var rule := {"kind":"relay","value":600}
	GemImpact.apply(move,rule)
	p.accuracy = -500
	_resolve_hit(p,move)
	_check(a.hp == a.max_hp and events.is_empty() and book.cooldown_left("bridge_breaker") == 4,"GEM IMPACT: a miss cannot spend the relay")
	p.accuracy = 500
	a.gain_shield(CharacterDB.Shield.PHYSICAL,2,1)
	b.gain_shield(CharacterDB.Shield.PHYSICAL,2,1)
	_resolve_hit(p,move.segments[0])
	_check(a.hp < a.max_hp and b.hp < b.max_hp and events.is_empty() and book.cooldown_left("bridge_breaker") == 4,"GEM IMPACT: shield break overflow is not a clean hit")
	_resolve_hit(p,move.segments[1])
	_check(is_equal_approx(book.cooldown_left("bridge_breaker"),3.4) and book.cooldown_left("sundering_dusk") == 0,"GEM IMPACT: first clean hit advances both bound cooldowns, stopping at zero")
	_check(book.cooldown_total("bridge_breaker") == 9 and book.cooldown_total("sundering_dusk") == 12,"GEM IMPACT: preserve the original cooldown totals")
	_check(book.cooldown_left("sky_splitter") == 5 and book.cooldown_left("flame_slash") == 3,"GEM IMPACT: source and unbound cooldowns are unchanged")
	_resolve_hit(p,move.segments[2])
	_resolve_hit(p,move)
	_check(events == [["relay",600]] and is_equal_approx(book.cooldown_left("bridge_breaker"),3.4),"GEM IMPACT: later hits, extra targets and a returning arrow share one trigger")
	var next := _swing()
	next.segments = [_swing()]
	book.reset_cooldowns()
	GemImpact.apply(next,rule)
	_resolve_hit(p,next)
	book.set_cooldown("bridge_breaker",9,7)
	_resolve_hit(p,next.segments[0])
	_check(events.size() == 1 and book.cooldown_left("bridge_breaker") == 7,"GEM IMPACT: no pending cooldown spends the first contact without reporting a reduction")
	var fresh := _swing()
	GemImpact.apply(fresh,rule)
	_resolve_hit(p,fresh)
	_check(events.size() == 2 and is_equal_approx(book.cooldown_left("bridge_breaker"),6.4),"GEM IMPACT: the next cast gets its own chance")
	await _drop(main)
