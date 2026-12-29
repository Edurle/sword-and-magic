extends "res://tests/harness.gd"
## 连锋在真实的战斗空间累计，按命中记录去重。最后一击的位置、伤害类型和追加段单独检查。

func _prepare() -> Node2D:
	var old := Game.new_class
	Game.new_class = "archer"
	var main := await _spawn_main()
	Game.new_class = old
	await _clear_field(main)
	var p := _player(main)
	var lines: Array[Dictionary] = [{"id":"surge_chain","value":90}]
	p.inventory.equipped.weapon.affixes = lines
	p.inventory.changed.emit()
	p.reset(_at(main,Vector2(360,461)))
	p.facing = 1
	p.accuracy = 500
	p.crit_rate = -500
	p.magic_crit_rate = -500
	return main

func _foe(main: Node2D, x: int, y := 461) -> Monster:
	var m := _spawn_monster(main,"slime",Vector2(x,y))
	m.arena = _room(main).arena
	m.max_hp = 99999
	m.hp = m.max_hp
	m.facing = -1
	m.hurt_radius = 10
	m.defense = 0
	m.magic_defense = 0
	return m

func _slice(p: Player, magic := false) -> Hitbox:
	return Hitbox.new(p,AttackDef.make({"damage":80, "magic":magic, "knockback":0, "stun":0, "hitstop":0,
		"box":Rect2(0,0,260,250), "area":HitArea.rect(0,-40,260,80)}))

func _swing(p: Player, magic := false) -> void:
	var boxes: Array[Hitbox] = [_slice(p,magic)]
	p.battle._resolve(boxes,p.arena,false)

func _test_surge_chain_direct() -> void:
	var main := await _prepare()
	var p := _player(main)
	var a := _foe(main,520)
	var b := _foe(main,610)
	var far := _foe(main,860)
	var edge := _foe(main,520,580)
	var proc := []
	var hits := []
	p.surge_chain.fired.connect(func() -> void: proc.append(p.surge_chain.count))
	p.battle.hit_landed.connect(func(actor: Entity, target: Entity, box: Hitbox, amount: int) -> void:
		if actor == p and box.def.branch:
			hits.append([target,amount,box]))
	for i in 4:
		_swing(p)
	_check(a.hp < a.max_hp and b.hp < b.max_hp and p.surge_chain.count == 4 and proc.is_empty(), "SURGE: four direct sweeps hit two foes each but build only four links")
	_swing(p,true)
	_check(proc == [0] and p.surge_chain.count == 0 and p.surge_chain.left == 0 and hits.is_empty(), "SURGE: the fifth direct hit queues one burst outside the attack loop")
	var center := a.global_position
	a.global_position.x -= 32
	p.attack_elements = [AttackDef.Element.FIRE]
	p.magic_power = 200
	p.attack_power = 500
	var gear: ItemStack = p.inventory.equipped.weapon
	var before := [gear.durability,p.hp,p.mp,p.special]
	p.surge_chain.advance(p,0.01)
	p.battle._resolve_hits()
	p.battle._resolve_hits()
	_check(hits.size() == 2 and hits[0][0] == a and hits[1][0] == b and far.hp == far.max_hp and edge.hp == edge.max_hp, "SURGE: one shock hits each nearby foe once but never reaches other lanes or distant foes")
	var box: Hitbox = hits[0][2] if not hits.is_empty() else null
	_check(box != null and box.carrier.global_position == center and box.def.radius == Vector2(180,80) and not box.def.visual.is_empty(), "SURGE: the impact and its visual stay where the fifth link struck")
	_check(box != null and box.def.damage == 90 and box.def.magic and box.elements().is_empty() and hits[0][1] == 180, "SURGE: the fifth hit chooses the attack stat, not its skill multiplier or weapon element")
	_check(box != null and box.def.affix_hit and box.def.pulse_only and box.area and box.once and box.def.interval > box.def.field_time, "SURGE: a single derived pulse cannot leave a lingering trap")
	_check(before == [gear.durability,p.hp,p.mp,p.special] and proc.size() == 1 and p.surge_chain.count == 0, "SURGE: no extra wear, resource cost, class reward or recursive chain")
	await _drop(main)

func _test_surge_chain_gate() -> void:
	var main := await _prepare()
	var p := _player(main)
	var m := _foe(main,520)
	m.gain_shield(CharacterDB.Shield.PHYSICAL,2,1)
	_swing(p)
	_check(m.hp < m.max_hp and p.surge_chain.count == 0, "SURGE: shield overflow damage does not charge the chain")
	for key: String in ["branch","returned","affix_hit","pulse_only"]:
		var excluded := _slice(p)
		excluded.def.set(key,true)
		p.surge_chain.landed(p,m,excluded)
	var area := _slice(p)
	area.area = true
	p.surge_chain.landed(p,m,area)
	var field := _slice(p)
	field.def.kind = AttackDef.Kind.FIELD
	p.surge_chain.landed(p,m,field)
	_check(p.surge_chain.count == 0 and p.surge_chain.left == 0 and p.surge_chain._pending.is_empty(), "SURGE: no credit for echoes, reflected hits, fields, branches or empty beats")
	var slice := _slice(p)
	p.surge_chain.landed(p,m,slice)
	p.surge_chain.advance(p,1.9)
	p.surge_chain.landed(p,m,slice)
	_check(p.surge_chain.count == 1 and is_equal_approx(p.surge_chain.left,0.1), "SURGE: another target of the same hit cannot refresh the window")
	_swing(p)
	_check(p.surge_chain.count == 2 and p.surge_chain.left == 2.0, "SURGE: a fresh hit extends the deadline by the configured interval")
	for frame in 120:
		p.surge_chain.advance(p,1.0/60.0)
	_check(p.surge_chain.count == 0 and p.surge_chain.left == 0, "SURGE: exactly two seconds without a new link expire the chain")
	await _drop(main)

func _test_surge_chain_volley() -> void:
	var main := await _prepare()
	var p := _player(main)
	var shot := AttackDef.make({"skill":"pin_feather","kind":AttackDef.Kind.SHOT,"box":Rect2(-12,4,24,120),
		"area":HitArea.rect(-12,-9,24,18),"damage":100,"aim_gain":7,"knockback":0,"hitstop":0,"stun":0,
		"shot_speed":600,"range":300,"spread":0.22,"returning":true,"pierce":true})
	var room := _room(main)
	var center := _foe(main,540)
	var flank := _foe(main,540,501)
	Projectile.launch(room.world,room.arena,p,shot)
	var values := []
	for dt: float in [0.3,0.4]:
		for h: Projectile in p.battle.hazards:
			h._physics_process(dt)
		p.battle._resolve_hits()
		values.append(p.surge_chain.count)
	_check(values == [1,2] and center.hp < center.max_hp and flank.hp < flank.max_hp, "SURGE: spread shares one credit per outbound or returning pass")
	_check(p.special == 7, "SURGE: linked arrows still pay Aim once for the entire volley")
	await _drop(main)

func _test_surge_chain_reset() -> void:
	var main := await _prepare()
	var p := _player(main)
	var m := _foe(main,520)
	var gear: ItemStack = p.inventory.equipped.weapon
	_swing(p)
	p.inventory.changed.emit()
	_check(p.surge_chain.count == 1, "SURGE: ordinary stat refresh does not break a chain")
	gear.affixes[0].value = 55
	p.inventory.changed.emit()
	_check(p.surge_chain.count == 0, "SURGE: changing the effective roll discards prior progress")
	for i in 5:
		p.surge_chain.landed(p,m,_slice(p))
	gear.durability = 0
	p.inventory.changed.emit()
	p.surge_chain.advance(p,0.01)
	p.surge_chain.landed(p,m,_slice(p))
	_check(p.surge_chain.count == 0 and p.battle.hazards.is_empty(), "SURGE: a broken weapon cancels a queued burst and cannot build a new one")
	gear.durability = 10
	p.inventory.changed.emit()
	p.surge_chain.landed(p,m,_slice(p))
	p.input_locked = true
	p.surge_chain.advance(p,0.01)
	p.input_locked = false
	_check(p.surge_chain.count == 0, "SURGE: a control lock clears the chain")
	p.surge_chain.landed(p,m,_slice(p))
	var room := p.arena
	p.arena = null
	p.surge_chain.advance(p,0.01)
	p.arena = room
	_check(p.surge_chain.count == 0, "SURGE: leaving the room discards the old counter")
	for i in 6:
		p.surge_chain.landed(p,m,_slice(p))
	p.reset_practice(p.global_position)
	p.surge_chain.advance(p,0.01)
	_check(p.surge_chain.count == 0 and p.battle.hazards.is_empty(), "SURGE: practice reset drops pending damage and progress together")
	await _drop(main)

func _test_surge_chain_cast() -> void:
	var main := await _prepare()
	var p := _player(main)
	_foe(main,520)
	p.skills.grant("pin_feather")
	p.skills.set_slot(0,"pin_feather")
	var gear: ItemStack = p.inventory.equipped.weapon
	gear.affixes[0].value = 55
	p.inventory.changed.emit()
	p.accuracy = 500
	p.crit_rate = -500
	var hits := []
	p.battle.hit_landed.connect(func(a: Entity, _m: Entity, box: Hitbox, _amount: int) -> void:
		if a == p and box.def.affix_hit:
			hits.append([box.def.skill,box.def.damage,box.def.magic]))
	for i in 4:
		_swing(p)
	_check(p.try_cast(0), "SURGE: trigger from an actual projectile skill")
	await _step(62)
	_check(hits == [["pin_feather",55,false]] and p.surge_chain.count == 0, "SURGE: fifth link releases the physical burst exactly once with the equipped minimum roll")
	await _drop(main)
