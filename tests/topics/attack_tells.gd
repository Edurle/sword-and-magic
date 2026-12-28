extends "res://tests/harness.gd"
## 前摇、显示与碰撞同源。训练场用真实招式，时间靠物理帧推进。
func _hall() -> Node2D:
	var previous := Game.new_class
	Game.new_class = "warrioress"
	var main := await _spawn()
	Game.new_class = previous
	_game(main).enter_training()
	await _step(4)
	return main

func _begin(h: TrainingGround, key: int, gap := 186.0) -> Monster:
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

func _test_tell_config() -> void:
	MonsterDB.ensure_loaded()
	var raw := TrainingDB.config().duplicate(true)
	var order := []
	for key: String in raw.drill:
		var a := TrainingDB.lesson(key)
		order.append([AttackTell.kind(a),a.threat,a.segments.size()])
	_check(MonsterDB.errors.is_empty() and order == [[0,"",0],[0,"delay",0],[0,"",1],[1,"break",0],[2,"grab",0],[3,"",0]], "TELLS: live training rotation and melee profiles")
	_check(TrainingDB.lesson("lily_snake/Coil").bypass_guard() and TrainingDB.lesson("bog_mauler/Silt Rush").bypass_guard(), "TELLS: coil and silt rush bypass block")
	var bad := 0
	for v: Variant in [[],123,[1],["none"],["slime/nope"],["backliner/Line Shot"],["slime/a/b"]]:
		TrainingDB._parse(raw.merged({"drill":v},true))
		if not TrainingDB.errors.is_empty() and TrainingDB.config().is_empty():
			bad += 1
	TrainingDB._parse(raw)
	_check(bad == 7 and TrainingDB.errors.is_empty(), "TELLS: validate references and lesson shapes")
	var n := 0
	for patch: Dictionary in [{"threat":true},{"threat":"other"},{"threat":"grab","hits":[{"kind":"shot","from":0.1,"speed":500,"range":600,"box":[0,0,24,120],"damage":10}]}]:
		var def := {"duration":0.6,"hits":[{"from":0.14,"to":0.26,"box":[12,0,135,180],"damage":20}]}
		var before := MonsterDB.errors.size()
		var move := MonsterDB._parse_move(def.merged(patch,true),"test",MonsterDB.ATTACK_KEYS)
		if move != null and move.threat == "" and MonsterDB.errors.size() > before:
			n += 1
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(n == 3 and MonsterDB.errors.is_empty(), "TELLS: unknown tags and non-melee grabs fail closed")
	_check(not AttackTell.preview(AttackDef.make({"pulse_only":true}),0) and not AttackTell.preview(AttackDef.make({"kind":AttackDef.Kind.SUMMON}),0), "TELLS: special scripts and summons do not create a generic strike")
	_check(AttackTell.kind(AttackDef.make({"pulse_only":true})) == AttackTell.Kind.LEAVE and AttackTell.kind(AttackDef.make({"kind":AttackDef.Kind.BUFF})) == AttackTell.Kind.ALLY, "TELLS: separate rites from friendly buffs")

func _test_tell_timing() -> void:
	var raw := TrainingDB.config()
	var expected := [0.38,0.86,0.49,0.70,0.78,0.68]
	for i in expected.size():
		var base := TrainingDB.lesson(raw.drill[i])
		var early := base.active_from
		var a := AttackTell.prepare(base)
		_check(is_equal_approx(a.active_from,expected[i]) and is_equal_approx(base.active_from,early) and a != base and is_equal_approx(a.duration-a.active_from,base.duration-early), "TELLS: readable lead without mutating recovery %d" % i)
	var pair := TrainingDB.lesson(raw.drill[2])
	var chain := AttackTell.prepare(pair)
	var last := chain.segments[0] as AttackDef
	_check(last != pair.segments[0] and is_equal_approx(last.active_from-chain.active_from,0.2) and is_equal_approx(last.active_to-last.active_from,0.1) and is_equal_approx(last.duration,chain.duration), "TELLS: multi-hit spacing and contact frames survive")
	var slow := pair.copy_all()
	slow.speed = 0.5
	_check(is_equal_approx(AttackTell.prepare(slow).active_from,0.98), "TELLS: slow also extends tell")
	var dart := AttackDef.make({"kind":AttackDef.Kind.SHOT,"active_from":0.11,"cast_time":0.15})
	_check(is_equal_approx(AttackTell.prepare(dart).active_from,0.25), "TELLS: windup includes cast and projectile release")
	dart.cast_time = 0.62
	_check(AttackTell.prepare(dart) == dart, "TELLS: existing longer casts do not double charge")

func _test_tell_chain() -> void:
	var main := await _hall()
	var h := _game(main).place as TrainingGround
	var m := _begin(h,2)
	var mark := m._warning
	_check(is_instance_valid(mark) and mark.live() and is_zero_approx(mark.progress()) and mark.beat == 0 and mark.aimed_at(h.p), "TELLS: start on the true first strike area")
	if not is_instance_valid(mark):
		await _drop(main)
		return
	h.p.facing = -1
	_check(_text(main) == "Turn to guard", "TELLS: back facing guard warning")
	h.p.facing = 1
	_check(_text(main) == "Guard front", "TELLS: frontal guard warning")
	await _step(9)
	var progress := mark.progress()
	m.apply_hitstop(0.25)
	await _step(8)
	_check(progress > 0.1 and is_equal_approx(mark.progress(),progress), "TELLS: hitstop freezes the advance")
	h.p.global_position.x -= 400
	_check(_text(main) == "Out of reach", "TELLS: exit a real melee area")
	var second := await _until(func() -> bool: return m._next_segment == 1,55)
	var next := m._warning
	_check(second and is_instance_valid(next) and next.beat == 1 and next.live() and next._move == m._segments[1] and next._move != m.attack_def, "TELLS: advance to next hit at release")
	if is_instance_valid(next):
		_check(next.span > 0.18 and next.span <= 0.21 and next.progress() < 0.11, "TELLS: second clock starts at previous release")
		await _step(5)
		_check(next.progress() > 0.3 and next.progress() < 0.62, "TELLS: second beat uses remaining interval")
	await _step(12)
	_check(m._warning == null and _cue(main).rows.is_empty(), "TELLS: remove last marker immediately")
	await _drop(main)

func _test_tell_zone() -> void:
	var main := await _hall()
	var h := _game(main).place as TrainingGround
	var m := _begin(h,5,235)
	var mark := m._warning
	_check(is_instance_valid(mark) and mark.live() and _text(main) == "Leave zone", "TELLS: non-casting field warning")
	if not is_instance_valid(mark):
		await _drop(main)
		return
	var center := mark.global_position
	_check(center == m.global_position-Vector2(200,0) and mark.danger_rect().size == Vector2(720,288), "TELLS: use exact facing and offset")
	h.p.global_position = center + Vector2(362,0)
	_check(mark.aimed_at(h.p), "TELLS: feet center outside still accounts for radius")
	h.p.global_position = center + Vector2(470,0)
	_check(not mark.aimed_at(h.p) and _text(main) == "Clear of zone", "TELLS: outside the whole zone")
	var hp := h.p.hp
	await _step(44)
	var actual := false
	for hazard in h.p.battle.hazards:
		if hazard is Field and hazard.global_position == center:
			actual = true
	_check(actual and h.p.hp == hp and m._warning == null, "TELLS: field opens on forecast and safe hero is untouched %s" % [[center,actual,hp,h.p.hp,h.p.global_position]])
	h.restart()
	m = _begin(h,1)
	m.take_hit(h.p,Hitbox.new(h.p,AttackDef.make({"damage":1,"stun":0.5})))
	if m.has_super_armor():
		m.cancel_attack()
	_check(m._warning == null and _cue(main).rows.is_empty(), "TELLS: cancellation removes the prompt")
	await _drop(main)

func _test_tell_answers() -> void:
	var main := await _hall()
	var h := _game(main).place as TrainingGround
	var p := h.p
	for job in ["delay","break","grab","step_break","step_grab","rite","step_rite"]:
		h.restart()
		var m := h.room.monsters[0]
		m.accuracy = 500
		m.crit_rate = -100
		m.global_position = p.global_position + Vector2(215,0)
		p.shields.clear()
		await _step(3)
		var step: bool = job.begins_with("step_")
		var tag: String = job.trim_prefix("step_")
		var move := AttackDef.make({"threat":tag if tag != "rite" else "","pulse_only":tag == "rite",
			"damage":49,"hitstop":0.0,"stun":0.35,"box":Rect2(5,0,383,302),"knockback":0.0})
		if step:
			Input.action_press("move_right")
		await _tap("defend")
		Input.action_release("move_right")
		var hp := p.hp
		var box := Hitbox.new(m,move)
		p.battle._resolve([box],p.arena,false)
		var blocked: bool = tag == "delay" or (step and tag != "rite")
		_check((p.hp == hp) == blocked and (p.reversal.reply > 0.0) == blocked,"TELLS: resolve %s" % job)
		if tag == "grab":
			_check((p.knockback.x > 0) != step,"TELLS: only a landed grab pulls inward %s" % job)
	await _drop(main)

func _test_tell_arrows() -> void:
	var main := await _hall()
	var h := _game(main).place as TrainingGround
	var p := h.p
	var m := h.room.monsters[0]
	m.global_position = p.global_position + Vector2(522,0)
	m.attack = MonsterDB.monster("spindle_cap").skills[0].attack.copy_all()
	m.attack_range = 625
	m._cooldown = 0
	m._use_move(p)
	_check(_text(main) == "Shot · Watch" and m._warning != null and not m._warning.danger_rect().has_area(), "TELLS: release is not contact")
	var released := await _until(func() -> bool: return not p.battle.hazards.is_empty(),70)
	var shot := p.battle.hazards[0] as Projectile if released else null
	_check(shot != null and _cue(main).rows.is_empty() and m._warning == null, "TELLS: no early guard at launch")
	if shot == null:
		await _drop(main)
		return
	shot.global_position = p.global_position + Vector2(190,0)
	var eta := ThreatCue.incoming(shot,p)
	_check(eta > 0.1 and eta < 0.38 and _text(main) == "Guard shot", "TELLS: predict contact by leading edge")
	shot.global_position.y += 130
	_check(ThreatCue.incoming(shot,p) == INF, "TELLS: miss across depth")
	shot.global_position.y = p.global_position.y
	shot._slope = 1.0
	_check(ThreatCue.incoming(shot,p) == INF, "TELLS: oblique shot departing lane")
	shot._slope = 0.0
	shot.height = 900
	_check(ThreatCue.incoming(shot,p) == INF, "TELLS: miss above player")
	shot.height = 0
	shot._turn = 19
	_check(ThreatCue.incoming(shot,p) == INF, "TELLS: stop at turn before impact")
	shot._turn = 500
	shot._back = true
	shot.facing = 1
	shot.travelled = 623
	shot.global_position.x = p.global_position.x-177
	_check(ThreatCue.incoming(shot,p) < INF and _text(main) == "Turn to guard", "TELLS: project returning blade from reverse side")
	if not shot.hitboxes.is_empty():
		shot.hitboxes[0].victims[p] = true
	_check(ThreatCue.incoming(shot,p) == INF,"TELLS: do not warn twice for one pass")
	await _drop(main)

func _test_tell_drill() -> void:
	var main := await _hall()
	var h := _game(main).place as TrainingGround
	var ui := main.get_node("TrainingUI") as TrainingUI
	ui.open(0)
	await _step(3)
	var button := _find_button(ui._page,I18n.t("Read attacks"))
	_check(is_instance_valid(button),"TELLS: visible practice entry")
	if button == null:
		ui.close()
		await _drop(main)
		return
	await _mouse_click(button.get_global_rect().get_center())
	ui.close()
	await _step(5)
	_check(h.drill and h.active and h._lesson == 0 and ui._behavior() == 2,"TELLS: start drill from settings")
	var stages := []
	var m := h.room.monsters[0]
	m.attack_started.connect(func(_actor: Entity, a: AttackDef) -> void: stages.append([a.threat,a.kind,a.segments.size()]))
	m.accuracy = 500
	for i in 7:
		m.global_position = h.p.global_position + Vector2(150,0)
		m._cooldown = 0
		var ready := await _until(func() -> bool: return m.state == Entity.State.ATTACK,30)
		if not ready:
			break
		m.cancel_attack()
		m._enter_state(Entity.State.IDLE)
	_check(stages == [["",0,0],["delay",0,0],["",0,1],["break",0,0],["grab",0,0],["",2,0],["",0,0]], "TELLS: six real attacks then repeat")
	h.formation = 1
	h.restart()
	_check(h._lesson == 0 and h.room.monsters[0].ai_enabled and not h.room.monsters[1].ai_enabled and not h.room.monsters[2].ai_enabled,"TELLS: only the lead attacks in a group")
	h.target = 2
	ui.open(0)
	ui._set_choice("active",1)
	ui.close()
	_check(not h.drill and h.active and h.room.monsters[1].ai_enabled and not h.room.monsters[0].skills.is_empty(),"TELLS: restore original group and loadout")
	await _drop(main)

func _test_tell_priority() -> void:
	var main := await _hall()
	var h := _game(main).place as TrainingGround
	h.formation = 1
	h.restart()
	await _step(4)
	for i in 3:
		var m := h.room.monsters[i]
		m.attack = TrainingDB.lesson(h.cfg.drill[[1,3,2][i]]).copy_all()
		m.global_position = h.p.global_position + Vector2(154+41*i,0)
		m.attack_range = 325
		m._cooldown = 0
		m._use_move(h.p)
	var cues := _cue(main)
	_check(cues.rows.size() == 2 and cues.rows[0].text == "Guard front" and cues.rows[1].text == "Break · Evade","TELLS: limit labels and prioritize soonest")
	h.p.input_locked = true
	_check(_cue(main).rows.is_empty() and not cues.visible,"TELLS: hide during room transition")
	h.p.input_locked = false
	h.restart()
	_check(_cue(main).rows.is_empty(),"TELLS: no old room cues")
	await _drop(main)

func _test_tell_real() -> void:
	var main := await _hall()
	var h := _game(main).place as TrainingGround
	var p := h.p
	for key in [0,1,3,4]:
		h.restart()
		await _step(3)
		var m := _begin(h,key,150)
		var hp := p.hp
		var aim := await _until(func() -> bool: return is_instance_valid(m._warning) and m._warning.left() <= 0.083,65)
		_check(aim and p.hp == hp and m._next_segment == 0,"TELLS: held before visible cue %d" % key)
		if key > 1:
			Input.action_press("move_right")
		await _tap("defend")
		Input.action_release("move_right")
		var cue := _cue(main)
		var spot := Rect2(cue._reserved.position,Vector2(154,38))
		var a := cue.place(spot,Rect2())
		var b := cue.place(spot,a)
		_check(cue._reserved.has_area() and not a.intersects(b) and not a.intersects(cue._reserved) and not b.intersects(cue._reserved), "TELLS: reserve hero controls %d" % key)
		await _step(7)
		_check(p.hp == hp and p.reversal.reply > 0.0 and p.reversal.cue == ("Perfect guard" if key <= 1 else "Perfect dodge"),"TELLS: answer real attack on cue %d" % key)
	await _drop(main)

func _test_tell_rite() -> void:
	var main := await _spawn_main()
	var battle: BattleSpace = main.get_node("Battle")
	battle.clear_environment(_room(main).arena)
	for b in battle.obstacles:
		b.queue_free()
	await _clear_breakables(main)
	await _clear_field(main)
	var p := _player(main)
	p.reset(_at(main,Vector2(314,472)))
	var m := _spawn_monster(main,"snare_vine",Vector2(762,465))
	m.arena = _room(main).arena
	m.rank = Monster.Rank.ELITE
	m.difficulty = WorldDB.difficulty(1)
	m.ai_enabled = true
	m.accuracy = 500
	m.tactics.specialty = "thorn"
	m.tactics.observe(p,2.0)
	await _step(6)
	var rite := m.tactics.rite
	var cue := _cue(main)
	_check(is_instance_valid(rite) and cue.rows.size() == 1 and _text(main) == "Move to safety" and cue.rows[0].total == 3 and m._warning == null, "TELLS: one cue for three scripted elite beats")
	if is_instance_valid(rite):
		await _step(66)
		cue = _cue(main)
		_check(not cue.rows.is_empty() and cue.rows[0].beat == 1 and is_equal_approx(cue.rows[0].fill,rite.progress()),"TELLS: elite follows the actual pulse clock")
		m.cancel_attack()
		_check(_cue(main).rows.is_empty(), "TELLS: elite interruption clears warning")
	await _drop(main)
