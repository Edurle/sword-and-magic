extends "res://tests/harness.gd"
## 真实训练房、战斗判定、背包和技能操作。每组新建角色，直接推进计时器的检查不依赖上组的场地。
func _trial_room(job := "warrioress") -> Node2D:
	var old := Game.new_class
	Game.new_class = job
	var main := await _spawn()
	Game.new_class = old
	var g := _game(main)
	g.player.level = 30
	g.player.kits.record(g,0,"First")
	g.enter_training()
	return main

func _result(h: TrainingGround, side: int, amount: int) -> void:
	h.bench.begin(h,side)
	h.bench.strike("basic",amount,3)
	h.bench.advance(h,h.bench.seconds)

func _test_bench_rounds() -> void:
	var main := await _trial_room()
	var h := _game(main).place as TrainingGround
	var b := h.bench
	var room := h.room.get_instance_id()
	_check(b.seconds == 15 and b.choices == [0,-1] and b.side == -1 and not b.comparable(),"TRIAL: preselect the saved first setup and a manual opponent")
	_check(b.begin(h,0) and h.room.get_instance_id() != room and b.run == null and b.side == 0,"TRIAL: rebuild the room and arm without counting prep time")
	b.advance(h,120.0)
	_check(b.run == null and not b.begin(h,1) and b.records[0].is_empty(),"TRIAL: no idle result or overlapping run")
	b.strike("basic",150,2)
	b.advance(h,3.0)
	b.strike("heavy",240,5)
	b.advance(h,11.9)
	_check(b.run != null and b.records[0].is_empty() and b.run.total == 390,"TRIAL: do not publish a partial window")
	b.advance(h,0.1)
	var a := b.records[0]
	_check(b.side == -1 and b.run == null and b.status == "A" and a.get("burst") == 150 and a.get("dps") == 26 and a.get("sustain") == 20,"TRIAL: finish after idle time with fixed burst and sustained windows")
	b.strike("heavy",999,10)
	b.paid(3,0,0.0,0)
	b.erode(3,true)
	_check(b.run == null and a.get("total") == 390 and a.get("mana") == 0 and a.get("poise") == 0,"TRIAL: stop counting immediately after the deadline")
	_result(h,1,710)
	_check(b.comparable() and b.status == "B" and b.records[0] == a and b.records[1].get("total") == 710,"TRIAL: the second run keeps the first even when the same setup is used")
	b.advance(h,5.0)
	_check(TrialText.live(b) == "" and b.comparable(),"TRIAL: expiring a HUD cue keeps both results")
	await _drop(main)

func _test_bench_kits() -> void:
	var main := await _trial_room("sorceress")
	var g := _game(main)
	var h := g.place as TrainingGround
	var p := h.p
	var b := h.bench
	h.lend_skills()
	p.skills.set_slot(0,"thunder_strike")
	p.skills.inscribe("thunder_strike","twin")
	p.stars.light("echo",30)
	p.stars.assign("echo","thunder_strike",p.class_id)
	p.stars.jewels.set_stone("pulse","chime",p.stars.lit)
	h.try_on("weapon",ItemDB.item("knight_blade"))
	p.kits.record(g,1,"Borrowed")
	b.choices[1] = 1
	_result(h,0,200)
	_check(p.kits.matches(p,0) and b.records[0].get("name") == "First","TRIAL: applying A brings back original gear and skills")
	_result(h,1,300)
	_check(p.kits.matches(p,1) and p.skills.rune_for("thunder_strike") == "twin" and p.stars.form_for("thunder_strike") == "echo" and p.inventory.equipped.weapon.def.id == "knight_blade","TRIAL: B installs borrowed equipment, skills, rune and star binding")
	var changes := TrialText.changes(b)
	_check(changes.size() >= 6 and changes.any(func(row: Array) -> bool: return row[2].contains(RuneDB.title("twin"))) and changes.any(func(row: Array) -> bool: return row[2] == JewelDB.title("chime")),"TRIAL: the comparison exposes rune and socket changes")
	p.kits.rename(g,1,"Edited")
	p.kits.erase(g,1)
	p.skills.inscribe("thunder_strike","haste")
	p.stars.reset()
	h.restore_gear()
	_check(b.records[1].get("name") == "Borrowed" and TrialText.changes(b) == changes,"TRIAL: live edits, renames and deletion leave the recorded setup intact")
	var room := h.room.get_instance_id()
	_check(not b.begin(h,1) and room == h.room.get_instance_id() and b.comparable(),"TRIAL: a missing loadout cannot restart the room or overwrite its record")
	b.seconds = 17
	_check(not b.begin(h,0) and not b.begin(h,2),"TRIAL: reject unknown lengths and sides")
	b.seconds = 10
	_check(not b.begin(h,-1) and not b.begin(h,2),"TRIAL: reject invalid indices at a valid length")
	await _drop(main)

func _test_bench_interrupt() -> void:
	var main := await _trial_room()
	var h := _game(main).place as TrainingGround
	var b := h.bench
	_result(h,0,340)
	var old := b.records[0].duplicate(true)
	b.begin(h,0)
	b.strike("basic",700,1)
	h.restart()
	_check(b.side < 0 and b.status == "restart" and b.records[0] == old,"TRIAL: an explicit reset keeps the previous complete run")
	b.begin(h,1)
	h.p.inventory.add_gold(1)
	h.p.inventory.equipped.weapon.durability -= 1
	h.p.inventory.changed.emit()
	_check(b.side == 1,"TRIAL: ordinary wear and gold changes are not build changes")
	h.p.inventory.equipped.weapon.plus += 1
	h.p.inventory.changed.emit()
	_check(b.side == -1 and b.status == "edited" and b.records[1].is_empty(),"TRIAL: changing the weapon upgrade while armed cancels the trial")
	b.begin(h,1)
	b.strike("heavy",180,1)
	h.p.stars.light("pulse",30)
	_check(b.side < 0 and b.records[1].is_empty(),"TRIAL: a live star edit interrupts a running trial")
	b.begin(h,1)
	b.strike("heavy",250,1)
	h.target += 1
	b.advance(h,20.0)
	_check(b.side < 0 and b.status == "edited" and b.records[1].is_empty(),"TRIAL: final validation rejects a stale target even without a restart signal")
	b.begin(h,0)
	b.strike("heavy",999,1)
	h.p.die()
	b.advance(h,20.0)
	_check(b.side < 0 and b.status == "death" and b.records[0] == old,"TRIAL: death takes priority over the deadline")
	await _drop(main)

func _test_bench_conditions() -> void:
	var main := await _trial_room()
	var h := _game(main).place as TrainingGround
	var b := h.bench
	b.seconds = 10
	_result(h,0,100)
	_result(h,1,150)
	var first := b.records[0].conditions as Dictionary
	_check(b.comparable() and TrialText.summary(b).contains("+50") and not b.restore(h,0),"TRIAL: matching inputs show a relative damage difference")
	var count := 0
	for key: String in ["seconds","job","level","target","formation","active","drill","volley","armor","durable"]:
		if not first.has(key):
			continue
		b.records[1].conditions[key] = "changed"
		if not b.comparable():
			count += 1
		b.records[1].conditions[key] = first[key]
	_check(count == 10 and not first.has("tier"),"TRIAL: compare all normal room rules without dormant boss settings")
	h.formation = 3
	h.active = true
	h.drill = true
	h.armor = true
	h.durable = false
	b.seconds = 30
	_result(h,1,500)
	_check(not b.comparable() and not TrialText.summary(b).contains("%"),"TRIAL: different duration and formation suppress the percentage")
	_check(b.restore(h,0) and b.seconds == 10 and h.room.monsters.size() == 1 and not h.active and h.durable and not h.armor and not h.drill,"TRIAL: use conditions restores the entire original room")
	_check(not b.comparable() and b.records[1].get("total") == 500,"TRIAL: matching the room does not relabel an old result")
	_result(h,1,0)
	_check(b.side == 1 and b.run == null and not b.restore(h,1),"TRIAL: zero damage cannot start a clock or let another setup interrupt it")
	b.cancel()
	_result(h,1,120)
	_check(b.comparable() and TrialText.summary(b).contains("+20"),"TRIAL: retesting the other side restores comparisons")
	await _drop(main)

func _test_bench_duel() -> void:
	var main := await _trial_room()
	var h := _game(main).place as TrainingGround
	var b := h.bench
	var stage := WorldDB.areas()[0].dungeons[0].id
	h.duel(stage,2,3)
	b.begin(h,0)
	b.strike("basic",428,1)
	b.advance(h,2.6)
	h.boss().die()
	b.advance(h,0.1)
	b.advance(h,20.0)
	var first := b.records[0]
	_check(first.get("defeat") == 2.6 and first.get("duration") == 15 and first.get("dps") == 29,"TRIAL: record the kill time once and keep the original DPS window")
	_check(first.conditions.get("boss_id") == stage and first.conditions.get("tier") == 2 and first.conditions.get("phase") == 3 and not first.conditions.has("formation"),"TRIAL: boss trials use the starting tier and phase instead of dormant formations")
	h.duel(stage,2,1)
	_result(h,1,80)
	_check(not b.comparable() and b.records[1].get("defeat") == -1.0,"TRIAL: different starting phases and a surviving boss remain distinct")
	h.end_duel()
	_check(b.restore(h,0) and h.boss() != null and h.boss_id == stage and h.tier == 2 and h.phase == 3 and h.boss().hp <= h.boss().max_hp/3.0,"TRIAL: restore boss stage, difficulty and initial health from normal practice")
	_result(h,1,160)
	_check(b.comparable() and TrialText.stats(b,h.p).any(func(row: Array) -> bool: return row[1] == 2.6 and row[2] == -1.0),"TRIAL: a kill time and an unfinished boss do not form a time difference")
	await _drop(main)

func _test_bench_poise() -> void:
	var main := await _trial_room()
	var h := _game(main).place as TrainingGround
	var p := h.p
	var b := h.bench
	b.begin(h,1)
	var m := h.room.monsters[0]
	var action := AttackDef.new()
	action.poise = 2
	m.erode_poise(p,action)
	_check(b.run != null and b.run.poise == 2 and b.run.breaks == 0,"TRIAL: use the real partial wear from the monster")
	b.advance(h,0.75)
	m.erode_poise(p,action,7)
	m.erode_poise(p,action)
	_check(b.run.poise == 3 and b.run.breaks == 1 and b.run.first_break == 0.75,"TRIAL: cap overkill at remaining poise and ignore a broken target")
	b.advance(h,15.0)
	_check(b.records[1].get("poise") == 3 and b.records[1].get("breaks") == 1,"TRIAL: the completed record keeps effective wear and breaks")
	h.formation = 3
	b.begin(h,0)
	for foe: Monster in h.room.monsters:
		foe.erode_poise(p,action,2)
	_check(b.run.poise == 15 and b.run.breaks == 5 and b.run.first_break == 0.0,"TRIAL: count five independent targets and allow a first-frame break")
	await _drop(main)

func _test_bench_events() -> void:
	var main := await _trial_room("sorceress")
	var h := _game(main).place as TrainingGround
	var b := h.bench
	var p := h.p
	h.lend_skills()
	p.skills.set_slot(0,"thunder_strike")
	b.begin(h,1)
	var m := h.room.monsters[0]
	h._tick(m,"bleed",null,990)
	h._hit(m,p,Hitbox.new(m,AttackDef.new()),200)
	_check(b.run == null,"TRIAL: unowned ticks and incoming attacks do not start or inflate the sample")
	var before := p.mp
	_check(p.try_cast(0) and b.run != null and b.run.mana == before-p.mp and b.run.mana > 0,"TRIAL: real first cast starts the timer and includes its MP payment")
	b.advance(h,1.0)
	var hp := m.hp
	p.accuracy = 100
	p.crit_rate = -100
	var move := SkillDB.attack(SkillDB.skill("searing_ground"),1)
	move.kind = AttackDef.Kind.MELEE
	move.area = null
	move.box = Rect2(-100,0,650,450)
	move.damage = 100
	var boxes: Array[Hitbox] = [Hitbox.new(p,move)]
	p.battle._resolve(boxes,p.arena,false)
	var hit := hp-m.hp
	_check(hit > 0 and b.run.total == hit and b.run.sources == h.report.sources and b.run.hits == 1,"TRIAL: direct damage shares the practice report attribution exactly once")
	b.advance(h,2.0)
	p.battle.ailment_ticked.emit(m,"bleed",p,131)
	var helper := Summon.new()
	helper.master = p
	h._hit(helper,m,boxes[0],40)
	helper.free()
	_check(b.run.total == hit+171 and b.run.hits == 2 and b.run.burst == hit and b.run.sources.get("dot/bleed") == 131 and b.run.sources.get("summon") == 40,"TRIAL: periodic damage and owned summons partition correctly")
	b.advance(h,12.0)
	_check(b.side < 0 and h.report.total == b.records[1].get("total") and TrialText.sources(b).size() == 3,"TRIAL: three real source rows remain available")
	await _drop(main)

func _test_bench_text() -> void:
	var main := await _trial_room("sorceress")
	var h := _game(main).place as TrainingGround
	var b := h.bench
	b.begin(h,0)
	b.paid(6,3,0.0,1)
	b.advance(h,20.0)
	b.begin(h,1)
	b.strike("basic",11,1)
	b.strike("heavy",71,2)
	b.advance(h,20.0)
	var rows := TrialText.sources(b)
	_check(rows.size() == 2 and rows[0].slice(1,3) == [0,71] and rows[1].slice(1,3) == [0,11],"TRIAL TEXT: sorted union of sources, absent contributions are zero")
	_check(TrialText.summary(b).contains("71") == false and TrialText.summary(b).contains("82") and not TrialText.summary(b).contains("%"),"TRIAL TEXT: zero baseline shows absolute damage, never a fictitious percentage")
	_check(TrialText.change(12,5,0) == "−7" and TrialText.change(3,3,2) == "0" and TrialText.change(-1,1,2) == "—" and TrialText.change(5,12,0) == "+7","TRIAL TEXT: signed B minus A, ties and missing timing")
	var stats := TrialText.stats(b,h.p)
	_check(stats.any(func(r: Array) -> bool: return r[1] == 6 and r[2] == 0) and stats.any(func(r: Array) -> bool: return r[1] == 3 and r[2] == 0) and stats.any(func(r: Array) -> bool: return r[1] == 1 and r[2] == 0),"TRIAL TEXT: recorded mana, blood and sigil outlays appear as separate rows")
	_check(TrialText.changes(b).is_empty(),"TRIAL TEXT: identical loadouts do not invent changes")
	var original := b.records[0].setup as Dictionary
	original.gear.weapon.plus = 6
	original.gear.weapon.broken = true
	original.lines["chime"] = GemTraits.roll(h.p.stars.jewels.rng)
	var edits := TrialText.changes(b)
	_check(edits.size() == 3 and edits[0][1].contains("+6") and edits[1][1] == GemTraits.describe(original.lines.chime[0]),"TRIAL TEXT: compare captured upgrades and both jewel lines even after live changes")
	await _drop(main)

func _click(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(4)

func _test_bench_ui() -> void:
	var dev := Game.dev_mode
	var lang := I18n.current()
	Game.dev_mode = false
	var main := await _trial_room()
	var h := _game(main).place as TrainingGround
	var b := h.bench
	var ui := main.get_node("TrainingUI") as TrainingUI
	await _step(4)
	await _click(ui._compare)
	var page := ui._page as TrialPanel
	_check(page != null and get_tree().paused and ui._tab == 6 and page._starts.size() == 2,"TRIAL UI: live toolbar opens both lanes and pauses practice")
	await _click(page._lengths[0])
	await _click(page._arrows[1])
	_check(b.seconds == 10 and b.choices[0] == -1 and b.side == -1,"TRIAL UI: select duration and wrap back to the manual setup")
	await _click(page._starts[0])
	_check(not get_tree().paused and b.side == 0 and b.run == null and not ui._summary.text.is_empty(),"TRIAL UI: A begins in a fresh waiting room")
	b.strike("heavy",80,1)
	await _click(ui._compare)
	page = ui._page as TrialPanel
	var clock := b.run.elapsed
	await _step(9)
	_check(b.run.elapsed == clock and page._starts[1].disabled and page._manage.disabled and page._lengths[2].disabled,"TRIAL UI: paused inspection cannot advance time or switch the pending lane")
	await _click(page._back)
	b.advance(h,10.0)
	_result(h,1,120)
	await _click(ui._compare)
	page = ui._page as TrialPanel
	await _click(page._sources)
	_check(page._rows.size() == 2 and page._rows[0][2] == 120,"TRIAL UI: inspect recorded sources from both rounds")
	var title := page._sources.text
	await _press("switch_language")
	_check(page._sources.text != title and page._rows.size() == 2 and get_tree().paused,"TRIAL UI: change languages while preserving the breakdown")
	I18n.set_locale(lang)
	await _click(page._changes)
	_check(page._detail == 2 and page._rows.is_empty(),"TRIAL UI: inspect recorded setup differences separately")
	await _click(page._stats)
	await _click(page._next)
	_check(page._page == 1 and page._next.disabled,"TRIAL UI: combat metrics continue on page two")
	await _click(page._lengths[2])
	_check(page._align[0].visible and b.seconds == 30,"TRIAL UI: different time budget offers to align")
	await _click(page._align[0])
	_check(not page._align[0].visible and b.seconds == 10 and b.comparable(),"TRIAL UI: restore a recorded duration without touching either sample")
	await _click(page._starts[1])
	await _click(ui._compare)
	page = ui._page as TrialPanel
	await _click(page._starts[1])
	_check(b.side < 0 and b.records[1].get("total") == 120 and get_tree().paused,"TRIAL UI: cancel a retest and keep the prior result")
	await _click(page._manage)
	var skills := main.get_node("SkillUI") as CanvasLayer
	_check(ui._sheet == null and skills._kits.visible and get_tree().paused,"TRIAL UI: open the existing loadout editor without stacking pause states")
	await _press("ui_cancel")
	await _press("toggle_skills")
	await _drop(main)
	Game.dev_mode = dev

func _test_bench_leave() -> void:
	var main := await _trial_room()
	var g := _game(main)
	var h := g.place as TrainingGround
	var old := h.bench
	var p := g.player
	var town: Dictionary = g.progress().player
	var disk := FileAccess.get_file_as_string(SaveDB.path())
	_result(h,0,30)
	h.lend_skills()
	old.begin(h,1)
	old.paid(7,0,0.0,0)
	_check(g.progress().player == town and FileAccess.get_file_as_string(SaveDB.path()) == disk,"TRIAL: no measurements or trial changes are written to the character")
	g.enter_town()
	await _step(4)
	_check(old.side < 0 and p.to_save() == town and not p.resource_paid.is_connected(old.paid),"TRIAL: leaving mid-trial restores the town character and disconnects spending")
	g.enter_training()
	var next := g.place as TrainingGround
	_check(next.bench != old and next.bench.records == [{},{}] and next.bench.seconds == 15 and next.bench.choices == [0,-1],"TRIAL: re-entry starts a clean session with permanent loadouts only")
	await _drop(main)
