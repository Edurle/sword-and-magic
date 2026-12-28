extends "res://tests/harness.gd"
## 所有首领沿用关卡生成逻辑。记录测试覆盖正式命中、跨轮隔离、技能和装备触发的实际生效点。
const RING := "trophy_crystal_roots"
const VINE := "trophy_forest_trail"

func _start_lab() -> Node2D:
	var job := Game.new_class
	Game.new_class = "warrioress"
	var main := await _spawn()
	Game.new_class = job
	_game(main).enter_training()
	return main

func _test_lab_duels() -> void:
	var main := await _start_lab()
	var hall := _game(main).place as TrainingGround
	var visited := 0
	for area in WorldDB.areas():
		var failures := []
		for stage in area.dungeons:
			for phase in range(1,4):
				var tier := visited % WorldDB.difficulty_count()
				var d := WorldDB.difficulty(tier)
				var started := hall.duel(stage.id, tier, phase)
				var m := hall.boss()
				if not started or m == null or m.tactics == null or m.rank != Monster.Rank.BOSS or m.hunt_dungeon != stage.id or m.def.id != stage.boss or m.illustration != RealmArt.enemy(area.id, stage.boss, stage.id):
					failures.append(stage.id + " identity")
					continue
				if m.level != stage.monster_level(d) or m.difficulty != d or hall.room.arena.training == false or hall.room.plan.kind != RoomDef.Kind.BOSS or hall.room.monsters.size() != 1:
					failures.append(stage.id + " room")
				if m.hp != floori(m.max_hp * (4 - phase) / 3.0) or MonsterRite.stage_of(m) != phase:
					failures.append(stage.id + " health")
				m.tactics.observe(hall.p, 3.0)
				if not m.tactics.try_special(hall.p) or m.tactics.boss_phase != phase or not is_instance_valid(m.tactics.rite):
					failures.append(stage.id + " opening " + str(phase))
				visited += 1
				await _step(1)
		_check(failures.is_empty(), "LAB: %s has all three openings, regional art and difficulty scaling %s" % [area.id, failures])
	_check(visited == 168, "LAB: 56 encounters, three entry health bars, four rotating difficulties")
	await _drop(main)

func _test_lab_reset() -> void:
	var main := await _start_lab()
	var game := _game(main)
	var hall := game.place as TrainingGround
	var p := hall.p
	var before := p.to_save().duplicate(true)
	var cleared := game.cleared.duplicate(true)
	var old := hall.room
	_check(not hall.duel("missing",0,1) and not hall.duel("echo_gorge", -1,1) and not hall.duel("echo_gorge", 4,1) and not hall.duel("echo_gorge", 1,4) and not hall.duel("echo_gorge", 1,0) and hall.room == old, "LAB: invalid inputs do not change a live room")
	hall.formation = 3
	hall.target = 1
	hall.armor = true
	hall.duel("echo_gorge", 2, 3)
	var first := hall.boss()
	_check(first != null and first.ai_enabled and hall.room.monsters.size() == 1 and first.hp != hall.cfg.endurance, "LAB: solo boss overrides normal targets")
	await _step(85)
	_check(first.tactics.rite is BellKeeper and first.tactics.boss_phase == 3 and hall.report.journal.events.any(func(e: Dictionary) -> bool: return e.kind == "boss"), "LAB: real third bell cue and move log play without attack input")
	var hp := first.max_hp
	await _press("reset")
	var fresh := hall.boss()
	_check(fresh != null and fresh.max_hp == hp and MonsterRite.stage_of(fresh) == 3 and fresh.difficulty.index == 2 and p.battle.hazards.is_empty(), "LAB: R keeps challenge and removes last mechanic")
	var attack := AttackDef.new()
	hall._hit(p, fresh, Hitbox.new(p,attack), 7)
	var history := hall.report.journal
	fresh.die()
	await _step(103)
	_check(hall.boss() == null and hall.room.live_monster_count() == 0 and hall.report.total == 7, "LAB: victory keeps the result and does not spawn a dummy")
	_check(hall.room.ground_gold().is_empty() and hall.room.ground_items().is_empty() and p.to_save() == before and game.cleared == cleared and game.run == null, "LAB: no trophy, progress, XP, loot or quest credit")
	hall.restart()
	_check(hall.previous.journal == history and history.stage == "echo_gorge" and history.phase == 3 and history.tier == 2, "LAB: previous record identifies the actual challenge")
	hall.end_duel()
	_check(hall.boss() == null and hall.boss_id.is_empty() and hall.room.monsters.size() == 5 and hall.room.monsters[0].super_armor and hall.room.monsters[0].def.id == hall.cfg.targets[1], "LAB: return to prior regular formation")
	game.enter_town()
	_check(game.place is PlaceMap and p.to_save() == before and p.arts.triggered.get_connections().is_empty(), "LAB: release training observers on exit")
	await _drop(main)

func _test_lab_clock() -> void:
	var main := await _start_lab()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var j := hall.report.journal
	await _step(16)
	_check(j.events.is_empty() and j.clock == 0, "LAB: no idle lead-in or phantom events")
	var move := AttackDef.new()
	p.attack_started.emit(p, move)
	_check(j.events.size() == 1 and j.events[0].info.key == "basic" and j.events[0].time == 0, "LAB: first action recorded even on whiff")
	move.skill = "searing_ground"
	p.attack_started.emit(p, move)
	p.skill_cast.emit(SkillDB.skill(move.skill), 1, 0)
	_check(j.events.size() == 2 and j.events[1].info.key == "skill/searing_ground", "LAB: skill cast logged exactly once")
	var foe := hall.room.monsters[0]
	p.battle.combo.add()
	var box := Hitbox.new(p, move)
	p.battle.hit_landed.emit(p, foe, box, 7)
	p.battle.combo.add()
	p.battle.hit_landed.emit(p, foe, box, 11)
	p.battle.hit_landed.emit(foe, p, box, 95)
	_check(j.events.size() == 3 and j.events.back().info == {"key":"skill/searing_ground","damage":18,"hits":2,"combo":2}, "LAB: simultaneous outgoing hits share one row with exact amount and combo")
	await _step(4)
	p.battle.hit_landed.emit(p, foe, box, 1)
	p.battle.ailment_ticked.emit(foe, "bleed", p, 4)
	_check(j.events.size() == 5 and j.events.back().kind == "tick" and j.events.back().time > 0 and j.streak == 2, "LAB: later hits and DOT separate without inflating streak")
	var time := j.clock
	var ui := main.get_node("TrainingUI") as TrainingUI
	ui.open(4)
	await _step(8)
	_check(j.clock == time, "LAB: examining the log freezes its clock")
	ui.close()
	await _step(ceili(CharacterDB.combo_timeout() * 60) + 6)
	_check(j.events.size() == 6 and j.events.back().kind == "break" and j.events.back().info.combo == 2, "LAB: real combo expiry creates one boundary")
	hall.restart()
	p.attack_started.emit(p, AttackDef.new())
	hall.restart()
	_check(hall.previous.journal == j and hall.report.journal.events.is_empty() and j.events.size() == 6, "LAB: empty retries clear whiffs and retain last damaging round")
	for i in 100:
		j.proc(p, "stars", {"count":i})
	for i in 220:
		j.advance(0.1)
		j.strike("basic", 1, i)
	_check(j.events.size() == TrainingJournal.LIMIT and j.events.front().info.combo == 40, "LAB: long timeline bounded to recent 180 entries")
	_check(j.gear_count == 100 and j.gear.size() == TrainingJournal.GEAR_LIMIT and j.gear.front().info.count == 20, "LAB: newest 80 gear triggers survive sustained damage")
	await _drop(main)

func _equip(hall: TrainingGround, id: String) -> void:
	var def := ItemDB.item(id)
	hall.try_on(def.slot, def)
	hall.p.accuracy = 100
	hall.p.crit_rate = -100
	for m in hall.room.monsters:
		m.ailment_resist = 0

func _strike(p: Player, key := "searing_ground") -> void:
	var move: AttackDef
	if key == "heavy":
		move = p._timed(SkillDB.style(p.class_id).heavy)
	else:
		move = SkillDB.attack(SkillDB.skill(key), 1)
		p.arts.prepare(move, p)
		p.necklace.begin(p, SkillDB.skill(key), move)
	move.kind = AttackDef.Kind.MELEE
	move.damage = 80
	move.box = Rect2(-110, 0, 720, 500)
	move.area = null
	move.knockback = 0
	move.launch = 0
	move.stun = 0
	move.hitstop = 0
	move.magic = false
	var boxes: Array[Hitbox] = [Hitbox.new(p,move)]
	p.battle._resolve(boxes, p.arena, false)

func _procs(j: TrainingJournal, effect: String) -> Array:
	return j.gear.filter(func(e: Dictionary) -> bool: return e.info.effect_type == effect)

func _test_lab_ailments() -> void:
	var main := await _start_lab()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	_equip(hall, RING)
	var m := hall.room.monsters[0]
	var j := hall.report.journal
	_strike(p)
	var rows := TrainingJournal.statuses(p, m)
	_check(hall.watched() == m and rows.size() == 1 and rows[0].key == "freeze" and rows[0].count == 1 and rows[0].ready == "freeze", "LAB: actual reaction choice is first on watched target")
	var casts := _procs(j, "inflict")
	_check(casts.size() == 1 and casts[0].info.items == [RING] and casts[0].info.skill == "searing_ground" and _procs(j, "trophy").is_empty(), "LAB: successful freeze, no far trigger at close range")
	_check(j.events.any(func(e: Dictionary) -> bool: return e.kind == "status" and e.info.key == "freeze"), "LAB: status application logged independently of damage")
	var ui := main.get_node("TrainingUI") as TrainingUI
	await _step(12)
	var left := TrainingJournal.statuses(p, m)
	_check(ui._live.visible and not left.is_empty() and left[0].left < rows[0].left and left[0].left > 0 and left[0].total == rows[0].total, "LAB: countdown tracks actual remaining layer")
	_strike(p, "heavy")
	_check(TrainingJournal.statuses(p, m).is_empty() and hall.watched() == null and _procs(j, "reaction").size() == 1, "LAB: completed icebreak clears the live indicator")
	await _step(11)
	_check(not ui._live.visible and _procs(j, "reaction").size() == 1 and _procs(j, "inflict").size() == 1, "LAB: secondary bursts do not duplicate reactions")
	hall.armor = true
	_equip(hall, RING)
	_strike(p)
	var chilled := TrainingJournal.statuses(p, hall.watched())
	_check(chilled.size() == 1 and chilled[0].key == "frost" and chilled[0].ready == "freeze", "LAB: armor converts ice to chill, retains finisher")
	hall.armor = false
	hall.restore_gear()
	_equip(hall, "trophy_sealed_hall")
	_strike(p)
	var charged := TrainingJournal.statuses(p, hall.watched())
	_check(charged.size() == 1 and charged[0].key == "shock" and charged[0].charge == 0, "LAB: shock starts at zero charge")
	var foe := hall.room.monsters[0]
	p._start_step(0)
	var swing := p.attack_def
	p.cancel_attack()
	p.state = Entity.State.IDLE
	swing.box = Rect2(-90,0,325,500)
	swing.area = null
	var boxes: Array[Hitbox] = [Hitbox.new(p, swing)]
	p.battle._resolve(boxes, p.arena, false)
	charged = TrainingJournal.statuses(p, foe)
	_check(charged.size() == 1 and charged[0].charge == 1, "LAB: one attack increments the actual charge count")
	hall.restart()
	_check(TrainingJournal.statuses(p, foe).is_empty() and hall.watched() == null, "LAB: retired target no longer watched")
	await _drop(main)

func _test_lab_equipment() -> void:
	var main := await _start_lab()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	hall.formation = 1
	_equip(hall, RING)
	var j := hall.report.journal
	_strike(p)
	var procs := _procs(j, "trophy")
	_check(procs.size() == 1 and procs[0].info.item == RING and procs[0].info.effect == RING and procs[0].info.cooldown > 0, "LAB: multi-target hit pays one trophy and keeps source and cooldown")
	_strike(p)
	_check(_procs(j, "trophy").size() == 1 and _procs(j, "inflict").size() == 1, "LAB: cooldown prevents repeated procs")
	var translations := true
	var original := I18n.current()
	for row in j.gear:
		I18n.set_locale("en")
		var english := TrainingJournal.describe(row)
		I18n.set_locale("zh_CN")
		var chinese := TrainingJournal.describe(row)
		translations = translations and english != chinese and not chinese[2].is_empty()
	I18n.set_locale(original)
	_check(translations, "LAB: previous gear events translate at display time")
	hall.restore_gear()
	hall.formation = 0
	_equip(hall, VINE)
	_equip(hall, "launch_boots")
	j = hall.report.journal
	_strike(p)
	await _step(18)
	_check(_procs(j, "link").is_empty(), "LAB: equipment opener alone is not a completed link")
	_strike(p, "flame_slash")
	var links := _procs(j, "link")
	_check(links.size() == 1 and links[0].info.item == VINE and links[0].info.other == "launch_boots" and links[0].info.opener == "searing_ground" and links[0].info.skill == "flame_slash", "LAB: confirmed gear link retains both items and both skills")
	hall.restore_gear()
	_equip(hall, "tremor_chain")
	_strike(p)
	_strike(p)
	var chain := _procs(hall.report.journal, "tremor")
	_check(chain.size() == 1 and chain[0].info.item == "tremor_chain", "LAB: necklace proc respects its cooldown")
	hall.restore_gear()
	hall.formation = 1
	_equip(hall, "trophy_forge_remains")
	var inv := p.inventory
	var donor := ItemStack.new(ItemDB.item(RING))
	inv.add_stack(donor)
	inv.extract_imprint(_ref_of(inv,RING), donor)
	inv.add_gold(800)
	var pos := Inventory.Ref.equip("ring")
	var item := inv.stack_at(pos)
	inv.apply_imprint(pos, item, RING, RING)
	p.accuracy = 100
	_strike(p)
	var imprinted := _procs(hall.report.journal, "trophy")
	_check(imprinted.size() == 1 and imprinted[0].info.item == item.def.id and imprinted[0].info.trigger == RING and imprinted[0].info.effect == RING, "LAB: imprint host, trigger and actual effect kept distinct")
	await _drop(main)

func _test_lab_controls() -> void:
	var old := Game.dev_mode
	Game.dev_mode = false
	var main := await _start_lab()
	var ui := main.get_node("TrainingUI") as TrainingUI
	var hall := ui.hall
	await _step(5)
	await _mouse_click(Vector2(658, 43))
	_check(ui._tab == 3 and get_tree().paused, "LAB: boss picker accessible in regular mode")
	await _mouse_click(Vector2(752, 201))
	await _mouse_click(Vector2(499, 270))
	await _mouse_click(Vector2(784, 430))
	await _mouse_click(Vector2(931, 478))
	_check(ui._region == 4 and ui._duel == 1 and ui._tier == 2 and ui._phase == 3 and hall.boss_id == "", "LAB: picker previews a selection without restarting")
	await _mouse_click(Vector2(903, 579))
	await _step(3)
	_check(hall.boss_id == "echo_gorge" and hall.tier == 2 and hall.phase == 3 and ui._hp.visible and not get_tree().paused, "LAB: click starts chosen boss with in-bar HP")
	await _mouse_click(Vector2(730, 44))
	_check(ui._tab == 4 and ui._sheet != null, "LAB: toolbar opens the timeline")
	await _mouse_click(Vector2(430, 206))
	_check(ui._filter == 1, "LAB: gear-only filter")
	await _mouse_click(Vector2(986, 201))
	_check(ui._older, "LAB: previous round filter")
	await _mouse_click(Vector2(556, 199))
	_check(ui._filter == 2 and not ui._older, "LAB: live statuses always show this round")
	await _mouse_click(Vector2(837, 132))
	await _mouse_click(Vector2(317, 576))
	_check(hall.boss_id.is_empty() and ui._tab == 0, "LAB: switch back to stationary practice")
	await _press("ui_cancel")
	_check(not get_tree().paused and not _game(main).menu_open, "LAB: escape from lab resumes practice")
	await _drop(main)
	Game.dev_mode = old

func _test_lab_review() -> void:
	var main := await _start_lab()
	var ui := main.get_node("TrainingUI") as TrainingUI
	var hall := ui.hall
	var p := hall.p
	var j := hall.report.journal
	var foe := hall.room.monsters[0]
	p.skills.set_cooldown("searing_ground", 8, 6)
	var now := Engine.get_physics_frames()
	p.arts.links._ready = now + 60
	p.arts.ailments._ready["freeze"] = now + 75
	p.arts.trophies._ready_at[RING] = now + 45
	foe.gear_window = {"sources":{RING:{"until":now+120}}}
	p.necklace._stars.append({"at":now, "id":"searing_ground"})
	for i in 18:
		j.record("cast", {"key":"basic"})
		j.advance(0.1)
	_check(TrainingJournal.nearest(j.events, 0.49) == 8 and TrainingJournal.nearest(j.events, -2) == 0 and TrainingJournal.nearest(j.events, 5) == 17, "LAB: seek chooses closest event and clamps range")
	ui.open(4)
	await _step(16)
	await _mouse_click(Vector2(239,558))
	_check(ui._detail == 2, "LAB: click left side of strip to inspect opening")
	await _mouse_click(Vector2(1044,558))
	_check(ui._detail == 0, "LAB: click right edge for newest hits")
	await _step(70)
	ui.close()
	var frame := Engine.get_physics_frames()
	_check(is_equal_approx(p.skills.cooldown_left("searing_ground"), 6.0) and p.arts.links._ready == frame+60, "LAB: inspection cannot consume skill cooldown or link window")
	_check(p.arts.ailments._ready.freeze == frame+75 and p.arts.trophies._ready_at[RING] == frame+45, "LAB: inspecting combat freezes reaction and trophy cooldowns")
	_check(foe.gear_window.sources[RING].until == frame+120 and p.necklace._stars[0].at == frame, "LAB: per-target follow-up and necklace window survive inspection")
	ui.open(4)
	await _step(3)
	hall.restart()
	ui.close()
	_check(p.arts.links._ready == 0 and p.skills._cooldowns.is_empty(), "LAB: discarding the paused room cannot transfer old timers")
	await _drop(main)
