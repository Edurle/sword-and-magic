extends "res://tests/harness.gd"
## 先查独立数值，再用实际战斗、地图鼠标和存盘验证。测试存档和真存档隔离。
func _start(book: PersonalRecords, rank := 0, id := "forest_trail") -> RunLog:
	var log := RunLog.new(WorldDB.dungeon(id),WorldDB.difficulty(rank),1)
	book.begin(log)
	return log

func _finish(book: PersonalRecords, log: RunLog, ticks: int, score: int, combo: int) -> void:
	log.rating.score = score
	log.rating.peak = combo
	log.started_at = Engine.get_physics_frames()-ticks
	if log.finish():
		book.settle(log)

func _test_records_comparison() -> void:
	var book := PersonalRecords.new()
	var a := _start(book)
	book.settle(a)
	_check(a.previous.is_empty() and a.result.is_empty() and book.to_save().is_empty(),"RECORD: abandoning a run cannot set records")
	_finish(book,a,6001,63,32)
	_check(a.result == {"time":10002,"score":63,"combo":32} and a.previous.is_empty(),"RECORD: first finish sets three baselines with sub-second time")
	_check(PersonalRecords.clock(10002) == "1:40.02" and PersonalRecords.clock(360101) == "60:01.01","RECORD: time display including minutes and centiseconds")
	var b := _start(book)
	_finish(book,b,6000,67,29)
	var after := book.best(a.def.id,null)
	_check(after.time == 10000 and after.score == 67 and after.combo == 32 and after.clears == 2, "RECORD: independent personal bests, even within a grade")
	_check(PersonalRecords.delta(b,"time") == 2 and PersonalRecords.delta(b,"score") == 4 and PersonalRecords.delta(b,"combo") == -3,"RECORD: faster times and higher scores have positive improvement")
	_check(b.previous.time == 10002 and b.previous.score == 63 and b.result.combo == 29,"RECORD: original and achieved values remain visible")
	var c := _start(book)
	_finish(book,c,6600,30,51)
	after = book.best(a.def.id,null)
	_check(after.time == 10000 and after.score == 67 and after.combo == 51,"RECORD: improving combo never overwrites best time or score")
	var tie := _start(book)
	_finish(book,tie,6000,67,51)
	_check(not PersonalRecords.completed(tie,"time") and not PersonalRecords.completed(tie,"combo") and not PersonalRecords.completed(tie,"score"),"RECORD: equality is not a new record")
	book.settle(tie)
	_check(not tie.finish() and book.best(a.def.id,null).clears == 4,"RECORD: duplicate finish is inert")

func _test_records_tracking() -> void:
	var book := PersonalRecords.new()
	var a := _start(book)
	var id := a.def.id
	book.toggle(id,null,"score")
	book.toggle(id,null,"gold")
	_check(book.tracked(id,null) == "", "RECORD: missing baseline and invalid goal cannot be pinned")
	book.toggle(id,null,"sky")
	_check(book.tracked(id,a.difficulty) == "sky" and _start(book).tracked == "sky" and a.tracked == "", "RECORD: pin applies to subsequent matching attempts")
	_check(_start(book,1).tracked == "" and _start(book,0,"thunder_ruins").tracked == "", "RECORD: tracked objective is local to map and tier")
	_finish(book,a,3000,80,13)
	var b := _start(book,1)
	_check(b.previous.is_empty() and _start(book,0,"thunder_ruins").previous.is_empty(),"RECORD: bests never leak across dungeons or difficulties")
	_finish(book,b,1000,40,9)
	book.toggle(id,null,"time")
	var c := _start(book)
	_check(c.tracked == "time" and c.previous.time == 5000 and b.result.time == 1667,"RECORD: replace the pin and keep each difficulty")
	c.started_at = Engine.get_physics_frames()-2999
	_check(PersonalRecords.completed(c,"time"), "RECORD: on pace")
	c.started_at -= 2
	_check(not PersonalRecords.completed(c,"time"), "RECORD: deadline missed")
	book.toggle(id,null,"time")
	_check(book.tracked(id,null) == "" and c.tracked == "time", "RECORD: unpin without changing the active run")
	var copy := book.to_save()
	copy[id].clear()
	_check(book.best(id,null).get("score",-1) == 80, "RECORD: save snapshots cannot mutate the book")

func _test_records_challenges() -> void:
	var cfg := RatingDB.rules().duplicate(true)
	var bad := 0
	for value: Variant in [null,{},{"riposte":1},{"riposte":2,"bad":2},{"riposte":0,"opening":2},{"riposte":2,"opening":100},{"riposte":1.2,"opening":2}]:
		RatingDB._parse(cfg.merged({"challenges":value},true))
		if not RatingDB.errors.is_empty():
			bad += 1
	RatingDB._parse(cfg)
	_check(bad == 7 and RatingDB.errors.is_empty(),"RECORD: challenge schema and integer boundaries")
	var book := PersonalRecords.new()
	var a := _start(book)
	a.rating.injured = true
	a.rating.score = 100
	for key in ["riposte","opening"]:
		a.rating.earn(key)
	_check(not PersonalRecords.completed(a,"riposte") and not PersonalRecords.completed(a,"opening"),"RECORD: one counter is not two")
	a.rating.earn("riposte")
	a.rating.earn("opening")
	_check(PersonalRecords.completed(a,"riposte") and PersonalRecords.completed(a,"opening") and a.rating.score == 100,"RECORD: counts continue after the score cap")
	_finish(book,a,300,100,4)
	_check(a.medals == ["riposte","opening"] and book.best(a.def.id,null).medals == {"opening":1,"riposte":1},"RECORD: unpinned goals also count, injury disqualifies flawless")
	var b := _start(book)
	b.rating.sky_finish = true
	for i in 5:
		b.rating.earn("opening")
	_finish(book,b,200,87,33)
	_check(b.medals == ["flawless","opening","sky"] and b.previous.medals == {"opening":1,"riposte":1},"RECORD: current medals are distinct from prior victories")
	_check(book.best(a.def.id,null).medals == {"opening":2,"riposte":1,"sky":1,"flawless":1},"RECORD: each medal increments only once per clear")
	RatingDB._parse(cfg.merged({"challenges":{"riposte":3,"opening":1}},true))
	_check(not PersonalRecords.completed(a,"riposte") and PersonalRecords.target("opening") == 1,"RECORD: goals follow configuration")
	RatingDB._parse(cfg)

func _test_records_save() -> void:
	var book := PersonalRecords.new()
	_finish(book,_start(book),600,90,13)
	_finish(book,_start(book,1),720,75,15)
	var raw := _sample_save()
	raw.records = book.to_save()
	var clean := SaveDB.sanitize(JSON.parse_string(JSON.stringify(raw)))
	var id := "forest_trail"
	var normal := WorldDB.difficulty(0).id
	var higher := WorldDB.difficulty(1).id
	_check(SaveDB.VERSION == 12 and SaveDB.errors.is_empty() and clean.get("records",{}) == raw.records, "RECORD: two difficulties round-trip in v9")
	_check(typeof(clean.records[id][normal].time) == TYPE_INT and typeof(clean.records[id][normal].medals.flawless) == TYPE_INT,"RECORD: JSON numbers restored to integers")
	var legacy := raw.duplicate(true)
	legacy.version = 7
	var old := SaveDB.sanitize(legacy)
	_check(not old.has("records") and old.cleared == raw.cleared and old.version == SaveDB.VERSION and SaveDB.errors.is_empty(),"RECORD: v7 preserves progression without inventing records")
	var rejected := 0
	for patch: Dictionary in [{"clears":0},{"score":-1},{"score":101},{"time":0},{"combo":0.5},{"combo":-1},{"score":null},{"medals":1},{"time":2000000001}]:
		var copy := raw.duplicate(true)
		copy.records[id][normal].merge(patch,true)
		var fixed := SaveDB.sanitize(copy)
		if SaveDB.errors.size() == 1 and fixed.records[id].keys() == [higher] and fixed.cleared == raw.cleared:
			rejected += 1
	_check(rejected == 9, "RECORD: discard malformed rows locally")
	var broken := raw.duplicate(true)
	broken.records[id][normal].medals = {"opening":2,"sky":0,"riposte":1.25,"invalid":1,"flawless":1}
	var restored := SaveDB.sanitize(broken)
	_check(SaveDB.errors.size() == 4 and restored.records[id][normal].medals == {"flawless":1}, "RECORD: award counts cannot exceed runs, be fractional, zero or unknown")
	raw.records[id]["unknown"] = {}
	raw.records[id][WorldDB.difficulty(2).id] = raw.records[id][normal]
	raw.records["phantom"] = raw.records[id]
	clean = SaveDB.sanitize(raw)
	_check(SaveDB.errors.size() == 3 and clean.records.size() == 1 and clean.records[id].size() == 2,"RECORD: no nonexistent stages, unearned ranks or invalid tiers")
	raw.records = 9
	_check(not SaveDB.sanitize(raw).has("records") and SaveDB.errors.size() == 1,"RECORD: malformed table dropped safely")
	SaveDB.sanitize(_sample_save())

func _battle_run(main: Node2D) -> Dungeon:
	var game := _game(main)
	game.enter_dungeon(WorldDB.dungeon("forest_trail"),DungeonLayout.from_cells(CROSS,START,BOSS),WorldDB.difficulty(0))
	var d := game.place as Dungeon
	d.jump_to(BOSS)
	_pacify(main)
	await _step(3)
	return d

func _test_records_run() -> void:
	var main := await _spawn()
	var g := _game(main)
	var d := await _battle_run(main)
	var combo := g.player.battle.combo
	var log := g.run
	combo.add(11)
	combo.tick(99)
	combo.add(3)
	_check(log.rating.peak == 11 and combo.count == 3 and log.rating.best == 0,"RECORD: combo peak follows HIT, not the current count or pressure")
	_kill_all(main)
	await _step(5)
	_check(log.finished() and log.result.combo == 11 and log.medals.has("flawless"),"RECORD: real boss room clear seals peak and no damage")
	var before := g.records.to_save()
	combo.add(120)
	g.player.injured.emit()
	log.add_gold(5)
	_check(log.rating.peak == 11 and not log.rating.injured and log.gold >= 5 and before == g.records.to_save(),"RECORD: follow-up combat, injury and loot cannot touch finished results")
	d.build(d.layout)
	_check(combo.count == 0 and g.run.previous.combo == 11 and g.run.rating.peak == 0 and g.run.medals.is_empty(), "RECORD: rebuild resets goals and combo, keeps bests")
	combo.add(37)
	g.enter_town()
	await _step(4)
	_check(g.records.to_save() == before and g.run == null, "RECORD: no abandoned run")
	g.enter_training()
	await _step(5)
	combo.add(90)
	_check(g.judge.card.peak == 90 and g.records.to_save() == before and g.progress().records == before, "RECORD: isolated training")
	g.enter_town()
	await _step(3)
	_check(g.save_game() and SaveDB.read().get("records",{}) == before, "RECORD: saved to the current slot")
	await _drop(main)
	main = await _spawn_saved()
	_check(_game(main).records.to_save() == before and SaveDB.errors.is_empty(), "RECORD: survives a real reload")
	await _drop(main)
	main = await _spawn()
	_check(_game(main).records.to_save().is_empty(),"RECORD: a new character starts empty")
	await _drop(main)

func _test_records_health() -> void:
	var main := await _spawn()
	var g := _game(main)
	var d := await _battle_run(main)
	var p := g.player
	var m := d.room.monsters[0]
	var box := Hitbox.new(m,AttackDef.make({"damage":44,"stun":0.0,"hitstop":0.0}))
	p.gain_shield(CharacterDB.Shield.PHYSICAL,3,2000)
	var was := p.hp
	_check(p.take_hit(m,box) == 0 and p.hp == was and not g.run.rating.injured,"RECORD: full shield absorption keeps flawless")
	p.shields.clear()
	var lost := p.take_hit(m,box)
	p.restore()
	_check(lost > 0 and g.run.rating.injured and p.hp == p.max_hp,"RECORD: damage survives healing")
	d = await _battle_run(main)
	p._take_ailment_damage("bleed",AilmentDB.ailment("bleed"),{"source":d.room.monsters[0]},3)
	_check(g.run.rating.injured,"RECORD: ailment ticks break flawless")
	d = await _battle_run(main)
	var trap := Trap.new()
	trap.def = TrapDef.new()
	trap.def.hit = AttackDef.make({"stun":0.12})
	p.reset(d.player_entry)
	p.shields.clear()
	_check(p.take_trap_hit(trap) > 0 and g.run.rating.injured, "RECORD: actual trap damage breaks flawless")
	trap.free()
	d = await _battle_run(main)
	p.die()
	p.reset(d.player_entry)
	_check(g.run.rating.injured, "RECORD: revival does not recover flawless")
	await _drop(main)

func _test_records_map() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var old := I18n.current()
	I18n.set_locale("zh_CN")
	var main := await _spawn()
	var g := _game(main)
	var map := main.get_node("WorldMapUI") as WorldMapUI
	var id := "forest_trail"
	g.cleared[id] = 1
	_finish(g.records,_start(g.records),4200,36,28)
	g.open_world_map("sylvana")
	map._select_dungeon(WorldDB.dungeon(id))
	await _step(4)
	await _mouse_click(map._challenge.get_global_rect().get_center())
	await _step(3)
	var board := map._records
	_check(board.is_visible_in_tree() and board.previous.is_empty() and map.selected_difficulty().index == 1, "RECORD: default higher difficulty has no history")
	await _mouse_click(map.chip(0).get_global_rect().get_center())
	await _step(2)
	_check(board.previous.get("score") == 36 and board.tier == I18n.t(WorldDB.difficulty(0).display_name), "RECORD: open board follows the difficulty chip")
	await _mouse_click(board.global_position+board.area("combo").get_center())
	_check(board.selected == "combo" and g.records.tracked(id,null) == "combo", "RECORD: select a personal best by click")
	await _mouse_click(board.global_position+board.area("riposte").get_center())
	I18n.set_locale("en")
	await _step(4)
	_check(board.selected == "riposte" and board._back.text == "Back to map" and map.selected_dungeon().id == id, "RECORD: select a challenge without clicking through to map, retranslate")
	await _press("ui_cancel")
	_check(not board.visible and map.is_open() and map._challenge.text.contains("Perfect riposte"), "RECORD: close just the record panel")
	await _mouse_click(map.enter_button().get_global_rect().get_center())
	await _step(8)
	var hud := main.get_node("HUD") as CanvasLayer
	var goal: RecordTracker = hud._goal
	_check(g.run != null and g.run.tracked == "riposte" and goal.visible and goal._value == "0 / 2", "RECORD: map goal shown in the actual dungeon")
	g.run.rating.earn("riposte")
	await _step(4)
	_check(goal._value == "1 / 2","RECORD: pin advances on confirmed hit")
	g.run.rating.earn("riposte")
	await _step(3)
	_check(goal._value == "2 / 2" and goal._tint == RecordBoard.TEAL, "RECORD: completed goal indicated")
	goal.sync(g.run,Vector2(800,82),[Rect2(500,40,350,150)],false)
	_check(not goal.visible, "RECORD: HUD never covers a window")
	g.retry_dungeon()
	await _step(5)
	_check(g.run.tracked == "riposte" and goal.visible and goal._value == "0 / 2","RECORD: retry retains goal and resets progress")
	await _drop(main)
	Game.dev_mode = dev
	I18n.set_locale(old)

func _test_records_result() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var g := _game(main)
	var clear := main.get_node("ClearUI") as ClearUI
	var d := await _battle_run(main)
	_kill_all(main)
	await _step(6)
	_check(clear.is_open() and clear._review.visible and clear._review.text.contains(I18n.t("First record")), "RECORD: first clear only establishes a baseline")
	d = await _battle_run(main)
	g.run.rating.earn("guard")
	g.player.battle.combo.add(14)
	_kill_all(main)
	await _step(7)
	_check(clear._review.text.contains(I18n.f("New best ×%d",[2])) and clear._overview.visible,"RECORD: exactly two bests improved")
	await _mouse_click(clear._review.get_global_rect().get_center())
	await _step(3)
	var board := clear._records
	_check(board.is_visible_in_tree() and not clear._overview.visible and board.run == g.run and board.previous.combo == 0, "RECORD: mouse opens this clear with previous bests")
	_check(board.comparison("score").contains("+12") and board.comparison("combo").contains("+14"), "RECORD: improvement by stat")
	g.run.add_gold(21)
	await _step(2)
	_check(board.visible and board.previous.score == 0 and g.records.best(d.def.id,d.difficulty).clears == 2,"RECORD: no recomputation on pickup")
	await _mouse_click(clear._review.get_global_rect().get_center())
	await _step(4)
	_check(not board.visible and clear._overview.visible and clear._pick_all.is_visible_in_tree(), "RECORD: return to loot")
	await _drop(main)
	Game.dev_mode = dev

func _air_hit(p: Player, m: Monster, plunge: bool) -> void:
	var move := AttackDef.make({"damage":11,"box":Rect2(0,0,120,172)})
	move.plunge = plunge
	var box := Hitbox.new(p,move)
	box.action = {"id":1}
	p.battle.direct_landed.emit(p,m,box,true)

func _test_records_air() -> void:
	var main := await _spawn()
	var g := _game(main)
	var d := await _battle_run(main)
	var p := g.player
	p.set_base_class("warrioress")
	var target := d.room.monsters[0]
	var other := _spawn_monster(main,"slime",Vector2(455,238))
	other.arena = p.arena
	var r := g.run.rating
	p.height = 110
	p.aerial.pursued.emit(target)
	_air_hit(p,target,true)
	_check(not r.sky_finish and not r.chasing, "RECORD: chase without connecting cannot earn the dive")
	_air_hit(p,target,false)
	_check(r.chasing and not r.sky_finish and PersonalRecords.progress(g.run,"sky") == I18n.t("Dive now"),"RECORD: pursuit contact primes a dive")
	_air_hit(p,other,true)
	_check(not r.sky_finish,"RECORD: unrelated target cannot complete the dive")
	p.height = 0
	g.judge.advance(0.1)
	p.height = 100
	_air_hit(p,target,true)
	_check(not r.chasing and not r.sky_finish,"RECORD: landing closes the old chase")
	p.aerial.pursued.emit(target)
	_air_hit(p,target,false)
	p.injured.emit()
	_air_hit(p,target,true)
	_check(not r.sky_finish and not r.chasing,"RECORD: being hurt ends the pursuit window")
	p.aerial.pursued.emit(target)
	_air_hit(p,target,false)
	_air_hit(p,target,true)
	_check(r.sky_finish and not r.chasing and r.points[2] == 24,"RECORD: same aerial chain can complete even after air cap")
	await _drop(main)

func _test_records_empty() -> void:
	var main := await _spawn()
	var g := _game(main)
	g.enter_dungeon(WorldDB.dungeon("forest_trail"),DungeonLayout.from_cells(SINGLE,START,START))
	await _step(4)
	_check(_dungeon(main).is_cleared() and not g.run.finished() and g.records.to_save().is_empty(),"RECORD: empty boss room cannot mint a time or flawless clear")
	g.enter_town()
	await _step(2)
	var d := await _battle_run(main)
	var p := g.player
	var m := d.room.monsters[0]
	p.global_position = m.global_position-Vector2(84,0)
	p.accuracy = 500
	p.facing = 1
	await _tap("attack")
	await _step(25)
	_check(g.run.rating.peak > 0 and g.run.rating.peak == p.battle.combo.count, "RECORD: live basic attack matches the on-screen combo")
	await _drop(main)
