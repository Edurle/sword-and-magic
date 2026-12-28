extends "res://tests/harness.gd"
## 用真实房间和命中结算验证打断、追击与弹道。边界样本直接固定出手时刻。
func _hall(job := "warrioress") -> Node2D:
	var previous := Game.new_class
	Game.new_class = job
	var main := await _spawn()
	Game.new_class = previous
	_game(main).enter_training()
	await _step(4)
	return main

func _begin(h: TrainingGround, key: int, gap := 145.0) -> Monster:
	var m := h.room.monsters[0]
	m.attack = TrainingDB.lesson(h.cfg.drill[key]).copy_all()
	m.attack_range = 650
	m.global_position = h.p.global_position + Vector2(gap,0)
	m.facing = -1
	m.accuracy = 500
	m.crit_rate = -100
	m._cooldown = 0
	h.p.shields.clear()
	h.p.facing = 1
	m._use_move(h.p)
	return m

func _cue(main: Node2D) -> ThreatCue:
	var hud := main.get_node("HUD")
	var cue: ThreatCue = hud._threat_cue
	cue.sync(_player(main),main.get_node("Battle"))
	return cue

func _text(main: Node2D) -> String:
	var cue := _cue(main)
	return cue.rows[0].text if not cue.rows.is_empty() else ""

func _swing(p: Player, hard := false, branch := false) -> AttackDef:
	p.cancel_attack()
	p._enter_state(Entity.State.IDLE)
	p.accuracy = 500
	p.crit_rate = -100
	p.facing = 1
	var move := AttackDef.make({"damage":40,"heavy":hard,"branch":branch,"hitstop":0.0,"stun":0.12,"knockback":0.0,"box":Rect2(0,0,410,310)})
	p.start_attack(move)
	return move

func _strike(p: Player, hard := false, branch := false) -> Hitbox:
	var box := Hitbox.new(p,_swing(p,hard,branch))
	p.battle._resolve([box],p.arena,false)
	return box

func _note(p: Player, m: Monster) -> Dictionary:
	return p.counter.windows.get(m,{"bonus":0,"left":0.0,"key":""})

func _test_counter_timing() -> void:
	var main := await _hall()
	var h := _game(main).place as TrainingGround
	var p := h.p
	var m := _begin(h,0)
	_strike(p)
	_check(m.state == Entity.State.HURT and m.hurt_timer >= 0.3 and m._warning == null, "COUNTER: actual interrupt removes warning")
	_check(_text(main) == "Interrupted" and _note(p,m).bonus == 15 and is_equal_approx(_note(p,m).left,1.1), "COUNTER: early opening is short")
	h.restart()
	m = _begin(h,0)
	m.attack_time = m.attack_def.active_from-0.10
	_strike(p)
	_check(_text(main) == "Counter hit" and _note(p,m).bonus == 35 and is_equal_approx(_note(p,m).left,1.6), "COUNTER: late opening and badge")
	_check(p.hitstop >= 0.069 and m.hurt_timer >= 0.50, "COUNTER: impact pause and stagger")
	var marks := h.report.journal.events.filter(func(row: Dictionary) -> bool: return row.kind == "counter")
	_check(marks.size() == 1 and marks[0].info.ms == 100 and TrainingJournal.describe(marks[0])[2].contains("+35%"), "COUNTER: timestamp and strength in training log")
	p.counter.tick(p,0.25)
	_check(is_equal_approx(_note(p,m).left,1.6), "COUNTER: pause preserves pursuit")
	p.hitstop = 0
	m.hitstop = 0
	p.counter.tick(p,1.61)
	_check(p.counter.windows.is_empty() and _text(main) == "", "COUNTER: timeout removes opportunity")
	await _drop(main)

func _test_counter_pursuit() -> void:
	var main := await _hall()
	var h := _game(main).place as TrainingGround
	var p := h.p
	var m := _begin(h,0)
	m.attack_time = m.attack_def.active_from-0.10
	var first := _strike(p)
	var follow := Hitbox.new(p,first.def)
	var before := m.hp
	p.battle._resolve([follow],p.arena,false)
	var raw := before-m.hp
	_check(raw > 0 and follow.action == first.action and _note(p,m).bonus == 35 and follow.counters.is_empty(), "COUNTER: extra segment cannot spend own opening")
	_strike(p,false,true)
	_check(_note(p,m).bonus == 35, "COUNTER: secondary cannot cash in")
	m.gain_shield(CharacterDB.Shield.PHYSICAL,2,100000)
	_strike(p)
	_check(_note(p,m).bonus == 35, "COUNTER: absorbed hit cannot spend opening")
	m.shields.clear()
	before = m.hp
	_strike(p)
	_check(p.counter.windows.is_empty() and before-m.hp == roundi(raw*1.35), "COUNTER: different action receives actual multiplier")
	before = m.hp
	_strike(p)
	_check(before-m.hp == raw, "COUNTER: multiplier consumed once")
	await _drop(main)

func _test_counter_armor() -> void:
	var main := await _hall()
	var h := _game(main).place as TrainingGround
	var p := h.p
	for mode in ["light","early","late","passive","boss","shield","buff"]:
		h.restart()
		var m := _begin(h,3)
		if mode != "early":
			m.attack_time = m.attack_def.active_from-0.1
		match mode:
			"passive": m.super_armor = true
			"boss": m.rank = Monster.Rank.BOSS
			"shield": m.gain_shield(CharacterDB.Shield.PHYSICAL,3,10000)
			"buff": m._buff_armor = true
		_strike(p,mode != "light")
		if mode == "late":
			_check(m.state == Entity.State.HURT and _note(p,m).key == "Armor interrupt" and _note(p,m).bonus == 35,"COUNTER: precise heavy interrupts move armor")
		else:
			_check(m.state == Entity.State.ATTACK and _note(p,m).bonus == 0, "COUNTER: protected %s" % mode)
	await _drop(main)

func _test_counter_chain() -> void:
	var main := await _hall()
	var h := _game(main).place as TrainingGround
	for mode in ["active","gap","recovery","branch"]:
		h.restart()
		var m := _begin(h,2)
		m.attack_time = m.attack_def.active_to+0.01
		m._next_segment = 2 if mode == "recovery" else 1
		m._lunging = mode == "active"
		_strike(h.p,false,mode == "branch")
		if mode == "gap":
			_check(m.state != Entity.State.ATTACK and _note(h.p,m).key == "Chain interrupt" and _note(h.p,m).bonus == 35, "COUNTER: stop second slash")
		else:
			_check(_note(h.p,m).bonus == 0, "COUNTER: no free opening for %s" % mode)
	h.restart()
	var foe := _begin(h,0)
	foe.hp = 1
	_strike(h.p)
	_check(foe.is_dead() and h.p.counter.windows.is_empty(), "COUNTER: no mark on lethal contact")
	await _drop(main)

func _test_counter_rewards() -> void:
	for job in ["warrioress","archer","steamwright","sorceress"]:
		var main := await _hall(job)
		var h := _game(main).place as TrainingGround
		var p := h.p
		h.formation = 1
		h.restart()
		var a := _begin(h,0)
		var b := h.room.monsters[1]
		b.global_position = a.global_position + Vector2(100,0)
		b.start_attack(a.attack_def.copy_all())
		_strike(p)
		_check(_note(p,a).bonus == 15 and _note(p,b).bonus == 15,"COUNTER: two openings %s" % job)
		p._special_gain = {} # 排除普攻和每次命中本身的回收。
		p.special = 45
		p._sigils.clear()
		_strike(p)
		_check(p.counter.windows.is_empty(), "COUNTER: both spent %s" % job)
		match job:
			"warrioress": _check(p.special == 55,"COUNTER: one dose of will")
			"archer": _check(p.special == 57,"COUNTER: one dose of focus")
			"steamwright": _check(p.special == 27,"COUNTER: one vent")
			"sorceress": _check(p._sigils.size() == 1 and p.oldest_sigil() == AttackDef.Element.LIGHT,"COUNTER: one light sigil")
		await _drop(main)

func _test_counter_team() -> void:
	var main := await _hall()
	var h := _game(main).place as TrainingGround
	h.formation = 1
	h.restart()
	var m := _begin(h,0)
	var ally := h.room.monsters[2]
	for foe in h.room.monsters:
		foe.tactics = MonsterTactics.new(foe,{"team":true})
	ally.tactics.squad.partner = m
	ally.tactics.squad._until = 4
	_strike(h.p)
	_check(not ally.tactics.squad.engaged() and ally.tactics._recover > ally._clock, "COUNTER: linked escort disengages")
	_check(_note(h.p,ally).key == "Formation broken" and _note(h.p,ally).bonus == 35, "COUNTER: exposes escort")
	_check(not h.p.counter.windows.has(h.room.monsters[1]), "COUNTER: unrelated foe unaffected")
	h.restart()
	_check(h.p.counter.windows.is_empty(), "COUNTER: reset discards openings")
	await _drop(main)

func _bolt(h: TrainingGround, x := 130.0) -> Projectile:
	var m := h.room.monsters[0]
	m.global_position = h.p.global_position+Vector2(550,0)
	m.facing = -1
	var shot := Projectile.launch(h.room.world,h.p.arena,m,TrainingDB.lesson(h.cfg.intercept,true).copy_all())
	shot.global_position = h.p.global_position+Vector2(x,0)
	return shot

func _test_counter_cut() -> void:
	var main := await _hall()
	var h := _game(main).place as TrainingGround
	var p := h.p
	var first := _bolt(h)
	var next := _bolt(h,150)
	_check(_text(main) == "Guard or cut","COUNTER: ordinary shot cue")
	var move := _swing(p)
	Strike.open(h.room.world,p.arena,p,move)
	p.battle._resolve_hits()
	_check(first.hitboxes.is_empty() and not next.hitboxes.is_empty(), "COUNTER: cut one bolt")
	Strike.open(h.room.world,p.arena,p,move)
	p.battle._resolve_hits()
	_check(not next.hitboxes.is_empty(), "COUNTER: shared cut budget")
	_check(p.battle.hazards.all(func(node: Hazard) -> bool: return not node.def.returned), "COUNTER: light cuts without returning")
	_check(h.report.journal.events.any(func(row: Dictionary) -> bool: return row.kind == "counter" and row.info.key == "Shot cut"), "COUNTER: register cut")
	await _drop(main)

func _test_counter_reject() -> void:
	var main := await _hall()
	var h := _game(main).place as TrainingGround
	var p := h.p
	for mode in ["pierce","returning","branch","behind","height","depth","reach","inactive"]:
		h.restart()
		var shot := _bolt(h)
		var move := _swing(p)
		match mode:
			"pierce": shot.def.pierce = true
			"returning": shot.def.returning = true
			"branch": shot.def.branch = true
			"behind": shot.facing = 1
			"height": shot.height = 540
			"depth": shot.global_position.y += 200
			"reach": shot.global_position.x += 480
		if mode != "inactive":
			Strike.open(h.room.world,p.arena,p,move)
		ShotClash.resolve(p.battle)
		_check(not shot.hitboxes.is_empty(), "COUNTER: no interception %s" % mode)
	await _drop(main)

func _test_counter_return() -> void:
	var main := await _hall()
	var h := _game(main).place as TrainingGround
	h.formation = 1
	h.restart()
	var p := h.p
	var mid := h.room.monsters[1]
	mid.global_position = p.global_position+Vector2(305,0)
	var source := h.room.monsters[0]
	var shot := _bolt(h)
	var move := _swing(p,true)
	move.box.size.x = 155
	Strike.open(h.room.world,p.arena,p,move)
	ShotClash.resolve(p.battle)
	var returns := p.battle.hazards.filter(func(node: Hazard) -> bool: return node.def.returned)
	_check(shot.hitboxes.is_empty() and returns.size() == 1 and returns[0].caster == p and returns[0].facing == 1 and returns[0].def.branch,"COUNTER: player owns one reflected shot")
	p.cancel_attack()
	p._enter_state(Entity.State.IDLE)
	await _step(17)
	_check(h.report.sources.has("return") and not h.report.sources.has("branch"),"COUNTER: separate damage source")
	_check(mid.hp < mid.max_hp and source.hp == source.max_hp and p.hp == p.max_hp, "COUNTER: first intervening foe takes hit")
	_check(_note(p,mid).key == "Redirect hit" and _note(p,mid).bonus == 35,"COUNTER: return opens pursuit")
	await _drop(main)

func _test_counter_drill() -> void:
	var main := await _hall()
	var h := _game(main).place as TrainingGround
	var ui := main.get_node("TrainingUI") as TrainingUI
	ui.open(0)
	await _step(3)
	var button := _find_button(ui._page,I18n.t("Intercept shots"))
	_check(is_instance_valid(button),"COUNTER: available in settings")
	if button == null:
		ui.close()
		await _drop(main)
		return
	await _mouse_click(button.get_global_rect().get_center())
	ui.close()
	await _step(4)
	_check(h.volley and h.active and not h.drill and ui._behavior() == 3, "COUNTER: start practice")
	var cue := _cue(main)
	var incoming := await _until(func() -> bool: return not cue.rows.is_empty() and cue.rows[0].text == "Guard or cut",155)
	_check(incoming, "COUNTER: real practice shot")
	await _step(6)
	await _tap("attack")
	await _step(23)
	_check(h.p.hp == h.p.max_hp and h.report.journal.events.any(func(row: Dictionary) -> bool: return row.kind == "counter" and row.info.key == "Shot cut"), "COUNTER: live attack intercepts")
	h.formation = 1
	h.restart()
	var row := h.room.monsters
	_check(not row[0].ai_enabled and not row[1].ai_enabled and row[2].ai_enabled and row[2].global_position.x-row[1].global_position.x > 157, "COUNTER: rear shooter and static front line")
	var raw := h.cfg.duplicate(true)
	TrainingDB._parse(raw.merged({"intercept":"slime"},true))
	_check(not TrainingDB.errors.is_empty(), "COUNTER: reject melee instead of shot")
	TrainingDB._parse(raw)
	await _drop(main)

func _test_counter_config() -> void:
	var raw := SkillDB.counter_rules().duplicate(true)
	var invalid := 0
	for change: Dictionary in [{"normal":36},{"window":0.35},{"stagger":0.2},{"will":0},{"return_damage":1.2},{"extra":1},{"brief":"0.8"},{"precise":0.62}]:
		var before := SkillDB.errors.size()
		SkillDB._parse_counter(raw.merged(change,true))
		if SkillDB.errors.size() > before and SkillDB.counter_rules().is_empty():
			invalid += 1
	_check(invalid == 8, "COUNTER: bounded and ordered counter values")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.counter_rules() == raw and not raw.is_empty(), "COUNTER: rules restored")

func _test_counter_phases() -> void:
	for job in ["warrioress","steamwright","sorceress"]:
		var main := await _hall(job)
		var h := _game(main).place as TrainingGround
		var p := h.p
		for i in 2:
			h.restart()
			_begin(h,0)
			_strike(p)
			if job == "warrioress":
				p._phase = Player.Phase.BLOODTHIRST if i == 0 else Player.Phase.WEAKENED
				p._phase_total = 5
				p._phase_left = 2
			elif job == "steamwright":
				p.special = p.max_special
				p._overheat_left = 2 if i == 0 else 0.5
			else:
				p._sigils.clear()
			var move := _swing(p)
			move.elements = [AttackDef.Element.ICE]
			p.battle._resolve([Hitbox.new(p,move)],p.arena,false)
			match job:
				"warrioress": _check(is_equal_approx(p._phase_left,2.4 if i == 0 else 1.3), "COUNTER: adjust current battle phase %d" % i)
				"steamwright": _check(is_equal_approx(p._overheat_left,1.2 if i == 0 else 0.0), "COUNTER: shorten or finish overheat %d" % i)
				"sorceress": _check(p.oldest_sigil() == AttackDef.Element.ICE, "COUNTER: match element %d" % i)
		await _drop(main)

func _test_counter_live() -> void:
	var main := await _hall()
	var h := _game(main).place as TrainingGround
	var p := h.p
	p.accuracy = 500
	p.attack_speed = 1.0
	var m := _begin(h,2)
	p.global_position = m.global_position + Vector2(150,0)
	p.facing = -1
	await _until(func() -> bool: return m._next_segment == 1,50)
	await _step(3)
	await _tap("attack")
	await _step(8)
	_check(_note(p,m).key == "Chain interrupt" and m._warning == null and p.hp == p.max_hp, "COUNTER: real strike between cuts")
	m.reset(m.global_position)
	_check(not p.counter.windows.has(m), "COUNTER: reused target loses opening on reset")
	h.restart()
	m = _begin(h,3)
	p.accuracy = 500
	await _step(16)
	await _tap("heavy_attack")
	await _step(22)
	_check(_note(p,m).key == "Armor interrupt" and m._warning == null, "COUNTER: live heavy breaks armored windup")
	await _drop(main)

func _test_counter_sources() -> void:
	var main := await _hall("archer")
	var h := _game(main).place as TrainingGround
	var p := h.p
	var m := _begin(h,0)
	var old := Hitbox.new(p,_swing(p))
	_strike(p)
	p.battle._resolve([old],p.arena,false)
	_check(_note(p,m).bonus == 15 and old.counters.is_empty(), "COUNTER: earlier projectile cannot cash in")
	var field := Hitbox.new(p,_swing(p))
	field.area = true
	p.counter.prepare(p,m,field,-1)
	_check(field.counters.is_empty(), "COUNTER: ground field cannot spend opening")
	var arrow := _bolt(h)
	arrow._slope = -0.125
	var shot := TrainingDB.lesson(h.cfg.intercept,true).copy_all()
	shot.riposte = true
	p.cancel_attack()
	p._enter_state(Entity.State.IDLE)
	p.start_attack(shot)
	var reply := Projectile.launch(h.room.world,p.arena,p,shot)
	reply.global_position = arrow.global_position
	ShotClash.resolve(p.battle)
	var returns := p.battle.hazards.filter(func(node: Hazard) -> bool: return node.def.returned)
	_check(reply.hitboxes.is_empty() and arrow.hitboxes.is_empty() and returns.size() == 1 and is_equal_approx(returns[0]._slope,0.125), "COUNTER: ranged riposte reverses lane")
	var other := _bolt(h)
	other.scenery = SceneryShot.new()
	_check(not ShotClash.can_cut(other,p), "COUNTER: preserve scenery attack")
	await _drop(main)
