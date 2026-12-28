extends "res://tests/harness.gd"
## 用真实的训练场目标与技能栏，经过输入、释放、结算和落地。
func _dojo(job := "warrioress", kit := ["sky_splitter", "plant_axe", "sundering_dusk", "moon_hook"]) -> Node2D:
	var old := Game.new_class
	Game.new_class = job
	var main := await _spawn()
	Game.new_class = old
	_game(main).enter_training()
	var hall := _game(main).place as TrainingGround
	hall.lend_skills()
	for i in kit.size():
		hall.p.skills.set_slot(i, kit[i])
	await _place(hall)
	return main

func _place(hall: TrainingGround, gap := 128.0) -> void:
	hall.p.attack_speed = 1
	hall.p.cast_speed = 1
	hall.p.accuracy = 100
	hall.p.mp_regen = 0
	hall.p.crit_rate = -100
	hall.room.monsters[0].global_position = hall.p.global_position + Vector2(gap, 0)
	await _step(3)

func _hit_open(p: Player, index := 0) -> bool:
	if not p.try_cast(index):
		return false
	return await _until(func() -> bool: return p.flow.confirmed and p.flow.window(p), 48)

func _launch(p: Player) -> bool:
	if not await _hit_open(p):
		return false
	await _tap("jump")
	return await _until(func() -> bool: return p.is_airborne(), 30)

func _blow(hall: TrainingGround, extra := {}) -> Hitbox:
	var def := AttackDef.make({"box":Rect2(-30,0,340,315), "damage":41, "stun":0.38, "knockback":210, "hitstop":0.0}.merged(extra,true))
	return Hitbox.new(hall.room.monsters[0], def)

func _hit(hall: TrainingGround, box: Hitbox) -> void:
	hall.p.battle._resolve([box], hall.p.arena, false)


func _move(p: Player, opts := {}) -> AttackDef:
	p.cancel_attack()
	p._enter_state(Entity.State.IDLE)
	p.accuracy = 500
	p.crit_rate = -100
	p.facing = 1
	var move := AttackDef.make({"damage":12,"hitstop":0.0,"stun":0.12,"knockback":0.0,"box":Rect2(0,0,440,310)}.merged(opts,true))
	p.start_attack(move)
	return move

func _play(h: TrainingGround, opts := {}) -> Hitbox:
	var box := Hitbox.new(h.p,_move(h.p,opts))
	_hit(h,box)
	return box

func _test_rating_rules() -> void:
	var cfg := RatingDB.rules().duplicate(true)
	_check(not cfg.is_empty() and cfg.weights.size() == 17 and RatingDB.errors.is_empty(),"RATING: live rules")
	var rejected := 0
	for edit: Dictionary in [{"extra":1},{"limit":31},{"interval":0},{"levels":[0,12,12,35,55,80,100]},
			{"levels":[0,10,20,40,60,80,90]},{"repeat":[100,100]},{"repeat":[99,35]},{"chain":[[1,24]]},
			{"chain":[[3,8],[4,7],[7,24]]},{"chain":[[3,22]]},{"weights":cfg.weights.merged({"guard":0},true)},
			{"weights":cfg.weights.merged({"guard":12.5},true)}]:
		RatingDB._parse(cfg.merged(edit,true))
		if not RatingDB.errors.is_empty() and RatingDB.rules().is_empty():
			rejected += 1
	RatingDB._parse(cfg)
	_check(rejected == 12 and RatingDB.errors.is_empty(), "RATING: reject malformed tiers, decay, limits, milestones and weights")
	var r := CombatRating.new()
	_check(r.grade() == "—" and not r.started(), "RATING: no badge for no performance")
	r.pressure(1)
	_check(r.grade() == "D" and r.remaining() == 12, "RATING: initial threshold")
	for i in 6:
		r.earn("guard")
	_check(r.points[3] == 24 and r.score == 24 and r.grade() == "C", "RATING: single category cap")
	var tiers := []
	for n in [0,11,12,29,30,49,50,69,70,84,85,99,100]:
		r.score = n
		tiers.append(r.grade())
	_check(tiers == ["D","D","C","C","B","B","A","A","S","S","SS","SS","SSS"] and r.remaining() == 0, "RATING: exact boundaries")

func _test_rating_variety() -> void:
	var r := CombatRating.new()
	var streak := []
	for count in 12:
		r.pressure(count+1)
		streak.append(r.points[0])
	_check(streak == [0,4,4,8,8,14,14,14,19,19,19,24] and r.best == 12 and r.score == 24, "RATING: longest streak only")
	r.pressure(4)
	_check(r.best == 12 and r.score == 24, "RATING: replaying the same milestones pays nothing")
	var totals := []
	for i in 7:
		r.earn("switch")
		totals.append(r.points[1])
	_check(totals == [7,12,15,17,18,18,18], "RATING: repeat falloff and exhaustion")
	r.earn("link")
	_check(r.gain == 6 and r.latest == "link" and r.points[1] == 24,"RATING: award only remaining points")
	for key in ["follow","pursuit","dive","guard","dodge","precision","opening","return"]:
		r.earn(key)
	_check(r.grade() == "SSS" and r.score == 100 and r.points.reduce(func(a: int,b: int) -> int: return a+b,0) == 100 and r.points[5] == 0, "RATING: full marks without scenery")
	var last := r.latest
	r.earn("trap")
	_check(r.score == 100 and r.points[5] == 0 and r.latest == last and r.advice() == "Top rank reached", "RATING: no phantom points over 100")

func _test_rating_actions() -> void:
	var main := await _dojo()
	var h := _game(main).place as TrainingGround
	h.formation = 1
	h.restart()
	var r := h.report.rating
	var first := _play(h)
	_hit(h,Hitbox.new(h.p,first.def))
	_check(h.report.hits >= 4 and r.best == 1 and r.score == 0, "RATING: one action for multiple segments and targets")
	_play(h,{"branch":true})
	var pulse := Hitbox.new(h.p,_move(h.p))
	pulse.area = true
	h.p.battle.direct_landed.emit(h.p,h.room.monsters[0],pulse,false)
	_check(r.best == 1 and r.score == 0,"RATING: no secondary or ground pulse credit")
	_play(h)
	_check(r.best == 2 and r.points[0] == 4 and r.latest == "chain","RATING: next independent attack connects")
	h.p.hitstop = 1
	h.game.judge.advance(3)
	h.p.hitstop = 0
	_play(h)
	_check(r.best == 3, "RATING: hitstop freezes streak timer")
	h.game.judge.advance(2.41)
	_play(h)
	_check(r.best == 3 and r.score == 4, "RATING: time gap resets active streak only")
	h.restart()
	var foe := h.room.monsters[0]
	foe.gain_shield(CharacterDB.Shield.PHYSICAL,3,100000)
	_play(h)
	_check(h.report.rating.best == 1 and foe.hp == foe.max_hp,"RATING: second target counts when first is shielded")
	h.formation = 0
	h.restart()
	h.room.monsters[0].gain_shield(CharacterDB.Shield.PHYSICAL,3,100000)
	_play(h)
	_check(not h.report.rating.started(),"RATING: hitting a shield gives no points")
	await _drop(main)

func _test_rating_rhythm() -> void:
	var main := await _dojo()
	var h := _game(main).place as TrainingGround
	var p := h.p
	var r := h.report.rating
	_play(h,{"skill":"sky_splitter"})
	_play(h,{"skill":"sky_splitter"})
	_check(r.points[1] == 0, "RATING: repeated skill is not a swap")
	_play(h,{"skill":"plant_axe"})
	_check(r.points[1] == 7 and r.best == 3, "RATING: swap after actual contact")
	p.shields.clear()
	h.room.monsters[0].accuracy = 500
	h.room.monsters[0].facing = -1
	_hit(h,_blow(h))
	_play(h,{"skill":"sky_splitter"})
	_check(r.points[1] == 7 and r.best == 3 and r.points[0] == 4, "RATING: taking damage cuts streak and skill memory")
	h.restart()
	p.flow.resolved.emit("sky_splitter","basic",0.1,"miss")
	_play(h)
	_check(h.report.rating.points[1] == 0, "RATING: whiff cancel cannot earn credit")
	await _drop(main)

func _test_rating_links() -> void:
	var main := await _dojo()
	var h := _game(main).place as TrainingGround
	var p := h.p
	_check(await _hit_open(p),"RATING: real launcher opens cancel")
	await _tap("skill_2")
	_check(h.report.rating.points[1] == 0,"RATING: queued action has no credit")
	var cast := await _until(func() -> bool: return p.attack_def != null and p.attack_def.skill == "plant_axe",42)
	_check(cast and h.report.rating.points[1] == 0,"RATING: no award before follow-up contact")
	h.room.monsters[0].global_position = p.global_position+Vector2(110,0)
	await _step(32)
	_check(h.report.rating.points[1] == 12 and h.report.rating.counts.get("link",0) == 1,"RATING: one confirmed cancel and no duplicate swap")
	await _drop(main)

func _test_rating_air() -> void:
	var main := await _dojo()
	var h := _game(main).place as TrainingGround
	var p := h.p
	var m := h.room.monsters[0]
	_check(await _launch(p) and h.report.rating.points[2] == 0, "RATING: launch does not catch its own target")
	m.global_position.x = p.global_position.x+315
	await _tap("jump")
	await _step(7)
	_check(p.aerial.chased and h.report.rating.points[2] == 0,"RATING: flight alone gives no credit")
	await _tap("attack")
	await _step(9)
	_check(h.report.rating.points[2] == 14 and h.report.rating.counts.get("pursuit",0) == 1,"RATING: real aerial follow through")
	await _drop(main)

func _test_rating_defense() -> void:
	var main := await _dojo()
	var h := _game(main).place as TrainingGround
	var m := h.room.monsters[0]
	m.facing = -1
	m.accuracy = 500
	await _tap("defend")
	_hit(h,_blow(h))
	var r := h.report.rating
	_check(r.score == 12 and h.report.total == 0 and r.counts.has("guard"),"RATING: perfect block recorded without damage")
	_check(r.advice().contains("riposte"),"RATING: relevant next action")
	h.restart()
	_check(h.previous.rating == r and r.sealed and h.report.rating.score == 0,"RATING: defense only round retained")
	h.restart()
	_check(h.previous.rating == r,"RATING: empty restarts preserve previous")
	h.room.monsters[0].facing = -1
	await _step(3)
	await _tap("defend")
	_hit(h,_blow(h))
	await _tap("attack")
	await _step(24)
	_check(h.report.rating.points[3] == 22 and not h.report.rating.advice().contains("riposte"),"RATING: riposte on contact and new advice")
	await _drop(main)

func _test_rating_counters() -> void:
	var main := await _dojo()
	var h := _game(main).place as TrainingGround
	h.formation = 1
	h.restart()
	var r := h.report.rating
	for i in 2:
		var m := h.room.monsters[i]
		m.start_attack(TrainingDB.lesson(h.cfg.drill[0]).copy_all())
		m.attack_time = m.attack_def.active_from-0.10
	_play(h)
	_check(r.points[4] == 14 and r.counts.get("precision",0) == 1,"RATING: simultaneous interrupts pay once")
	_check(r.advice().contains("opening"), "RATING: suggests cashing out")
	_play(h)
	_check(r.points[4] == 23 and r.counts.get("opening",0) == 1 and r.best == 2, "RATING: separate pursuit across group")
	h.restart()
	var source := h.room.monsters[0]
	source.global_position = h.p.global_position+Vector2(601,0)
	source.facing = -1
	var bolt := Projectile.launch(h.room.world,h.p.arena,source,TrainingDB.lesson(h.cfg.intercept,true).copy_all())
	bolt.global_position = h.p.global_position+Vector2(120,0)
	Strike.open(h.room.world,h.p.arena,h.p,_move(h.p,{"heavy":true}))
	ShotClash.resolve(h.p.battle)
	_check(h.report.rating.points[4] == 13 and h.report.rating.latest == "return", "RATING: intercept from a live shot")
	await _drop(main)

func _prop(h: TrainingGround, id: String, at: Vector2) -> Breakable:
	var b := BreakableDB.spawn(id)
	b.arena = h.room.arena
	b.position = h.room.world.to_local(at) - b.size*0.5
	h.room.world.add_child(b)
	return b

func _test_rating_basic() -> void:
	var main := await _dojo()
	var h := _game(main).place as TrainingGround
	var p := h.p
	var m := h.room.monsters[0]
	m.start_attack(TrainingDB.lesson(h.cfg.drill[0]).copy_all())
	m.attack_time = m.attack_def.active_from-0.16
	await _tap("attack")
	await _step(13)
	var r := h.report.rating
	_check(r.score == 14 and r.latest == "precision", "RATING: actual timed first cut")
	await _tap("attack")
	await _until(func() -> bool: return not p.counter.windows.has(m),40)
	_check(p.attack_def != null and p.attack_def.hook and r.best == 2 and r.score == 27,"RATING: pulling second cut still counts as direct attack")
	_check(r.earned.get("precision") == 14 and r.earned.get("opening") == 9 and r.earned.get("chain") == 4,"RATING: live breakdown adds up")
	await _drop(main)

func _test_rating_physics() -> void:
	var main := await _dojo()
	var h := _game(main).place as TrainingGround
	for scenario in [TrainingDB.WALL,TrainingDB.PAIR]:
		h.formation = scenario
		h.restart()
		await _step(4)
		var p := h.p
		var move := SkillDB.attack(SkillDB.skill("plant_axe"),1)
		p.start_attack(move)
		_hit(h,Hitbox.new(p,move))
		await _step(39)
		var key := "wall" if scenario == TrainingDB.WALL else "collision"
		_check(h.report.rating.earned.get(key,0) == (11 if key == "wall" else 12),"RATING: real forced contact %s" % key)
	await _drop(main)

func _test_rating_environment() -> void:
	var main := await _dojo()
	var h := _game(main).place as TrainingGround
	var p := h.p
	var m := h.room.monsters[0]
	var at := p.global_position+Vector2(146,0)
	m.global_position = at
	var bell := _prop(h,"chain_bell",at)
	var barrel := _prop(h,"oil_barrel",at+Vector2(138,0))
	p.start_attack(_smash_def(0.05,0.1,[],128))
	await _step(13)
	p.global_position = at-Vector2(381,0)
	_check(not is_instance_valid(bell) and is_instance_valid(barrel) and h.report.rating.points[5] == 0, "RATING: breaking a prop alone is not a hit")
	await _step(56)
	_check(h.report.rating.points[5] == 15 and m.hp < m.max_hp,"RATING: player bell actually hits monster")
	await _step(79)
	_check(not is_instance_valid(barrel) and h.report.rating.counts.get("trap",0) == 1, "RATING: secondary oil and repeated ticks share first cause")
	await _drop(main)

func _test_rating_attribution() -> void:
	var main := await _dojo()
	var h := _game(main).place as TrainingGround
	var p := h.p
	var m := h.room.monsters[0]
	var trap := EnvironmentTrap.new()
	trap.arena = p.arena
	p.battle.trap_hit.emit(m,trap,20)
	_check(h.report.rating.score == 0,"RATING: natural or enemy trap has no credit")
	trap.cause = {"id":4}
	p.battle.trap_hit.emit(m,trap,0)
	p.battle.trap_hit.emit(p,trap,12)
	_check(h.report.rating.score == 0, "RATING: zero damage and self hit are not tactics")
	trap.free()
	var impact := _play(h,{"knockback":820.0})
	p.battle.forced_contact.emit(m,m.motion.cause,true)
	p.battle.forced_contact.emit(m,impact.action,false)
	_check(h.report.rating.points[5] == 11 and h.report.rating.latest == "wall", "RATING: one environmental bonus per push")
	_play(h,{"knockback":820.0})
	p.battle.forced_contact.emit(m,m.motion.cause,false)
	_check(h.report.rating.points[5] == 23 and h.report.rating.latest == "collision","RATING: independent body collision")
	await _drop(main)

func _test_rating_run() -> void:
	var main := await _spawn()
	var g := _game(main)
	var def := _make_dungeon("t_rating","Rating Dungeon",1,3,Vector2i(6,5))
	var layout := DungeonLayout.from_cells(CROSS,START,BOSS)
	await g.enter_dungeon(def,layout)
	var d := g.place as Dungeon
	var log := g.run
	g.player.reversal.perfect.emit(false)
	_check(g.judge.card == log.rating and log.rating.score == 12,"RATING: run owns active card")
	d.jump_to(BOSS)
	_check(log.rating.score == 12 and g.judge.flash == 0, "RATING: room change keeps score and removes cue")
	g.player.reversal.perfect.emit(true)
	_kill_all(main)
	await _step(4)
	_check(log.finished() and log.rating.sealed and log.rating.score == 24, "RATING: boss clear locks grade")
	log.add_gold(17)
	g.player.reversal.perfect.emit(false)
	log.rating.earn("trap")
	log.rating.pressure(12)
	_check(log.gold >= 17 and log.rating.score == 24 and log.rating.best == 0, "RATING: later loot cannot reopen scoring")
	d.build(layout)
	_check(g.run != log and g.judge.card == g.run.rating and not g.run.rating.started(), "RATING: rebuild starts empty")
	await g.enter_town()
	_check(g.judge.card == null and g.run == null and g.player.battle.direct_landed.get_connections().is_empty()
			and g.player.flow.resolved.get_connections().is_empty(), "RATING: returning to town detaches combat observers")
	await _drop(main)

func _test_rating_ui() -> void:
	var main := await _dojo()
	var g := _game(main)
	var hall := g.place as TrainingGround
	var ui := main.get_node("TrainingUI") as TrainingUI
	var badge: RatingPlaque = main.get_node("HUD")._rating
	var old := I18n.current()
	I18n.set_locale("zh_CN")
	_play(hall)
	_play(hall)
	await _step(3)
	_check(badge.visible and badge.card.score == 4 and ui._rating.text.contains("评价"),"RATING: live grade and translated entry")
	badge.sync(g.judge,Vector2(760,100),[Rect2(560,88,230,130)],false)
	_check(not badge.visible,"RATING: overlapping window takes priority")
	badge.sync(g.judge,Vector2(760,100),[],true)
	_check(not badge.visible, "RATING: hidden panels")
	await _mouse_click(ui._rating.get_global_rect().get_center())
	await _step(2)
	_check(ui._tab == 5 and ui._sheet != null and get_tree().paused, "RATING: opens paused rating comparison")
	if ui._sheet != null:
		var sheets := ui._page.get_children().filter(func(c: Node) -> bool: return c is RatingPlaque)
		_check(sheets.size() == 2 and sheets[0].card == hall.report.rating and sheets[1].card == hall.previous.rating,"RATING: correct two round cards")
		var plaque := sheets[0] as RatingPlaque
		await _mouse_move(plaque.global_position+plaque.section(0).get_center())
		_check(plaque.selected == 0 and sheets[1].selected == 0 and plaque.detail().contains("+4"),"RATING: hover compares actual credit")
		await _mouse_move(plaque.global_position+plaque.section(2).get_center())
		_check(plaque.detail() == I18n.t(RatingPlaque.GUIDES[2]), "RATING: empty category explains a technique")
		ui.close()
	else:
		_check(false,"RATING: missing comparison")
	I18n.set_locale("en")
	await _step(3)
	_check(ui._rating.text.contains("Rating"), "RATING: switch language")
	g.judge.advance(3.0)
	await _step(2)
	_check(not badge.visible, "RATING: cue expires")
	I18n.set_locale(old)
	await _drop(main)

func _test_rating_forms() -> void:
	var kits := {"warrioress":"moon_hook","archer":"pin_feather","steamwright":"arc_welder","sorceress":"rune_lance"}
	for job: String in kits:
		var main := await _dojo(job,[kits[job]])
		var h := _game(main).place as TrainingGround
		var p := h.p
		h.room.monsters[0].global_position.x = p.global_position.x + (158 if job == "warrioress" else 425)
		await _tap("jump")
		await _step(12)
		if job == "sorceress":
			p.gain_sigil(0)
			await _step(2)
		await _tap("skill_1")
		await _step(43)
		var r := h.report.rating
		_check(r.points[2] == 7 and r.counts.get("form",0) == 1 and r.best == 1, "RATING: real aerial skill fired from above %s" % job)
		await _drop(main)
