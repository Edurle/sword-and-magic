extends "res://tests/harness.gd"
## 三件真实白装走装备汇总，命中走战斗空间。保留先手快照，不靠修改已经打出的技能模拟冷却或落点。
## 固定面板校验毒、出血和坠星的伤害。引疫放在护盾底材，避免疾步的属性刷新重算测试面板。
const PARTS := {"spring":"leather_coat","plague":"cloth_trousers","comet":"iron_bracer"}

func _scene() -> Node2D:
	var old := Game.new_class
	Game.new_class = "archer"
	var main := await _spawn_main()
	Game.new_class = old
	await _clear_field(main)
	var p := _player(main)
	p.inventory.equipped.clear()
	for id: String in PARTS:
		var piece := ItemStack.new(ItemDB.item(PARTS[id]))
		piece.sockets = RuneWords.order(id)
		p.inventory.equipped[piece.def.slot] = piece
	p.inventory.changed.emit()
	p.reset(_at(main,Vector2(360,461)))
	p.facing = 1
	p.accuracy = 500
	p.crit_rate = -500
	p.magic_crit_rate = -500
	p.magic_power = 100
	p.attack_power = 200
	p.mp = 0
	return main

func _foe(main: Node2D, x := 520, y := 461) -> Monster:
	var m := _spawn_monster(main,"slime",Vector2(x,y))
	m.arena = _room(main).arena
	m.max_hp = 99000
	m.hp = m.max_hp
	m.facing = -1
	m.hurt_radius = 10
	m.defense = 0
	m.magic_defense = 0
	m.ailment_resist = 0
	return m

func _hit(p: Player) -> Hitbox:
	return Hitbox.new(p,AttackDef.make({"damage":70,"knockback":0,"stun":0,"hitstop":0,
		"box":Rect2(0,0,190,250),"area":HitArea.rect(0,-40,190,80)}))

func _swing(p: Player, box: Hitbox = null) -> void:
	var boxes: Array[Hitbox] = [_hit(p) if box == null else box]
	p.battle._resolve(boxes,p.arena,false)

func _journal(p: Player) -> TrainingJournal:
	var journal := TrainingJournal.new()
	p.arts.triggered.connect(func(key: String, info: Dictionary) -> void:
		if key == "word":
			journal.proc(p,key,info))
	return journal

func _test_word_strike_gate() -> void:
	var main := await _scene()
	var p := _player(main)
	var m := _foe(main)
	var journal := _journal(p)
	var reserve := _foe(main,700)
	var drop := _hit(p)
	drop.def.ailment = {"kind":"poison","time":3.0,"damage":12,"chance":100.0}
	drop.def.launch = 220
	_swing(p,drop)
	_check(m.has_ailment("poison") and m.is_airborne() and reserve.ailments.is_empty() and journal.gear_count == 0 and p.word_strike._pending.is_empty(), "WORD: a hit cannot spend the poison or launch it just applied")
	m.height = 0
	m.vz = 0
	m._tick_ailments(0.5)
	_check(reserve.ailments.is_empty() and p.mp == 0 and journal.gear.is_empty(),"WORD: periodic damage cannot activate a direct-hit word")
	m.gain_shield(CharacterDB.Shield.PHYSICAL,2,1)
	var hp := m.hp
	_swing(p)
	_check(m.hp < hp and p.mp == 0 and p.word_strike._ready.is_empty(),"WORD: shield overflow never triggers a word")
	for key: String in ["area","branch","returned","pulse_only","affix_hit","field"]:
		var box := _hit(p)
		if key == "area":
			box.area = true
		elif key == "field":
			box.def.kind = AttackDef.Kind.FIELD
		else:
			box.def.set(key,true)
		_check(p.word_strike.before_hit(p,m,box,true).is_empty(),"WORD: skip "+key+" attacks")
	m.cure_ailments()
	m.apply_ailment({"kind":"frost","time":3.0},p)
	p.mp = p.max_mp
	_swing(p)
	_check(journal.gear.is_empty() and not p.word_strike._ready.has("spring"),"WORD: full mana does not consume the spring cooldown")
	p.mp = 0
	_swing(p)
	_swing(p)
	_check(p.mp == ceili(p.max_mp*4/100.0) and journal.gear_count == 1,"WORD: a non-damaging ailment opens one max-MP refund")
	var report := TrainingJournal._gear(journal.gear[0].info) if not journal.gear.is_empty() else []
	_check(report == [RuneWords.title("spring"),RuneWords.description("spring")],"WORD: the training journal resolves the word by id")
	_check(p.word_strike._ready.get("spring") == Engine.get_physics_frames()+ceili(2.5*Engine.physics_ticks_per_second),"WORD: spring has its own 2.5 second timer")
	p.word_strike._ready["spring"] = Engine.get_physics_frames()
	p.mp = p.max_mp-1
	_swing(p)
	_check(p.mp == p.max_mp and journal.gear_count == 2,"WORD: the first ready frame grants mana up to the cap")
	await _drop(main)

func _test_word_strike_spread() -> void:
	var main := await _scene()
	var p := _player(main)
	var m := _foe(main)
	var journal := _journal(p)
	for key: String in ["bleed","burn","poison"]:
		m.apply_ailment({"kind":key,"damage":76,"time":9.0},p)
	_swing(p)
	_check(journal.gear_count == 1 and not p.word_strike._ready.has("plague"),"WORD: no other foe leaves contagion ready while spring pays")
	var far := _foe(main,820)
	var away := _foe(main,580)
	away.arena = null
	var ally := _foe(main,590)
	ally.team = p.team
	var held := _foe(main,600)
	var warded := _foe(main,620)
	var immune := _foe(main,640)
	var nearest := _foe(main,680)
	var outside := _foe(main,941)
	held.apply_ailment({"kind":"poison","damage":39,"time":9.0},p)
	warded.gain_shield(CharacterDB.Shield.MAGIC,2,200)
	immune.ailment_resist = CharacterDB.ailment_immune_resist()
	_swing(p)
	var first := _layer(nearest,"poison")
	_check(first.get("source") == p and first.get("total") == 2.5 and first.get("per_tick") == 9,"WORD: nearest eligible foe receives 18 percent per second for 2.5 seconds")
	_check(not nearest.has_ailment("burn") and not nearest.has_ailment("bleed") and _layer(held,"poison").get("left") == 9.0,"WORD: priority is poison first and existing poison is not overwritten")
	_check(away.ailments.is_empty() and ally.ailments.is_empty() and far.ailments.is_empty() and warded.ailments.is_empty() and immune.ailments.is_empty() and outside.ailments.is_empty(),"WORD: no secondary jumps, shield bypass or immunity bypass")
	_swing(p)
	_check(journal.gear_count == 2 and p.word_strike._ready.get("plague") == Engine.get_physics_frames()+3*Engine.physics_ticks_per_second and far.ailments.is_empty(),"WORD: each word cools independently and spread cannot repeat on the next hit")
	far.apply_ailment({"kind":"poison","time":3,"damage":8},p)
	p.word_strike.clear()
	_swing(p)
	_check(held.has_ailment("burn") and not outside.has_ailment("poison"),"WORD: burn is next when no one in 420 pixels can take poison")
	m.cure_ailments()
	m.apply_ailment({"kind":"bleed","time":4,"damage":44},p)
	p.word_strike.clear()
	m.hp = 1
	_swing(p)
	_check(m.is_dead() and _layer(held,"bleed").get("per_tick") == 18,"WORD: a killing hit still spreads its pre-hit bleed from physical attack")
	await _drop(main)

func _test_word_strike_comet() -> void:
	var main := await _scene()
	var p := _player(main)
	var m := _foe(main)
	var journal := _journal(p)
	var second := _foe(main,540)
	second.height = 40
	var near := _foe(main,680)
	var far := _foe(main,780)
	var higher := _foe(main,520,591)
	var proc := []
	p.battle.hit_landed.connect(func(actor: Entity, target: Entity, box: Hitbox, amount: int) -> void:
		if actor == p and box.def.affix_hit:
			proc.append([box,target,amount]))
	var center := m.global_position
	m.height = 46
	m.apply_ailment({"kind":"poison","damage":14,"time":4},p)
	var shot := _hit(p)
	shot.def.magic = true
	shot.def.skill = "sunshaft"
	shot.def.kind = AttackDef.Kind.SHOT
	_swing(p,shot)
	_check(p.word_strike._pending.get("center") == center and p.word_strike._ready.get("comet") == Engine.get_physics_frames()+3*Engine.physics_ticks_per_second,"WORD: a direct shot on an airborne foe locks its footprint for one comet")
	_check(journal.gear_count == 2 and second.has_ailment("poison") and p.mp > 0,"WORD: the same shot can activate spring and spread without resetting the first comet")
	m.global_position.x += 450
	second.global_position.x += 450
	p.word_strike.advance(p,0.179)
	p.battle._resolve_hits()
	_check(proc.is_empty() and journal.gear_count == 2,"WORD: no early impact during starfall")
	p.word_strike.advance(p,0.001)
	p.battle._resolve_hits()
	p.battle._resolve_hits()
	_check(proc.size() == 1 and proc[0][1] == near and proc[0][2] == 85 and far.hp == far.max_hp and higher.hp == higher.max_hp,"WORD: one magic blast at the original point after 180 ms with lateral and depth limits")
	var burst: Hitbox = proc[0][0] if not proc.is_empty() else null
	_check(burst != null and burst.carrier.global_position == center and burst.def.radius == Vector2(195,88) and not burst.def.visual.is_empty() and burst.def.impact.get("id") == "heavy","WORD: visible heavy impact is aligned with its collision")
	_check(burst != null and burst.once and burst.area and burst.def.branch and burst.def.pulse_only and burst.elements().is_empty() and p.word_strike.before_hit(p,near,burst,true).is_empty(),"WORD: one neutral pulse without another proc")
	var report := TrainingJournal._gear(journal.gear.back().info) if not journal.gear.is_empty() else []
	_check(journal.gear_count == 3 and report == [RuneWords.title("comet")+" · "+I18n.t(SkillDB.skill("sunshaft").display_name),RuneWords.description("comet")],"WORD: a delayed blast reports its original skill in training")
	m.cure_ailments()
	for reason: String in ["room","practice","unequip"]:
		p.word_strike.clear()
		var box := _hit(p)
		p.word_strike.landed(p,m,p.word_strike.before_hit(p,m,box,true))
		var armed := not p.word_strike._pending.is_empty()
		var arena := p.arena
		match reason:
			"room": p.arena = null
			"practice": p.reset_practice(p.global_position)
			"unequip":
				p.inventory.equipped.erase("bracelet")
				p.inventory.changed.emit()
		p.word_strike.advance(p,0.2)
		p.arena = arena
		_check(armed and p.word_strike._pending.is_empty() and journal.gear_count == 3,"WORD: cancel pending impact on "+reason)
	await _drop(main)
