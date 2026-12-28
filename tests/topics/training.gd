extends "res://tests/harness.gd"
## 训练场测试通过城里的真实入口和正式存档链；命中和死亡仍走 BattleSpace / Monster。
func _test_training_config() -> void:
	var raw := TrainingDB.config().duplicate(true)
	_check(TrainingDB.errors.is_empty() and raw.size() == 7 and raw.targets.size() == 6 and raw.drill.size() == 6, "TRAINING: six live opponents and stage load")
	var invalid := 0
	for patch: Dictionary in [{"offset": 0}, {"offset": 444}, {"targets": ["slime","slime"]}, {"targets": ["missing"]},
			{"stage":"missing"}, {"respawn": -1}, {"respawn": 17}, {"endurance":1.5}, {"unused":1}, {"formations":[]}, {"extra":null}]:
		var bad := raw.duplicate(true)
		bad.merge(patch, true)
		TrainingDB._parse(bad)
		if not TrainingDB.errors.is_empty() and TrainingDB.config().is_empty():
			invalid += 1
	_check(invalid == 11, "TRAINING: reject invalid practice data without leaving a partially loaded room")
	var broken := raw.duplicate(true)
	broken.formations[2][1] = [4000, -81]
	broken.formations[1][0] = [200, 600]
	broken.formations[3].pop_back()
	TrainingDB._parse(broken)
	_check(TrainingDB.errors.size() == 3, "TRAINING: every spawn stays within the walkable lane and the promised count")
	TrainingDB._parse(raw)
	_check(TrainingDB.config() == raw and TrainingDB.errors.is_empty(), "TRAINING: recover after bad data")

func _practice() -> Node2D:
	var old := Game.new_class
	Game.new_class = "warrioress"
	var main := await _spawn()
	Game.new_class = old
	return main

func _test_training_room() -> void:
	var main := await _practice()
	var game := _game(main)
	var p := game.player
	game.menu_open = true
	_check(not game.enter_training(), "TRAINING: no entry behind menu")
	game.menu_open = false
	p.level = 12
	_check(game.enter_training() and game.place is TrainingGround, "TRAINING: practice opens from town")
	var hall := game.place as TrainingGround
	_check(not game.enter_training() and not game.can_open_world_map() and not game.can_open_shop() and not game.enter_dungeon(_test_dungeon_def()), "TRAINING: no nesting, commerce or dungeon shortcuts")
	var m := hall.room.monsters[0]
	var home := m.position
	_check(not m.ai_enabled and m.hp == hall.cfg.endurance and m.level == p.level and not m.super_armor and m.arena == p.arena, "TRAINING: level matched, stationary high HP single target")
	await _step(28)
	_check(m.position.is_equal_approx(home) and m.is_inside_tree(), "TRAINING: stationary target does not chase")
	var old := hall.room
	hall.active = true
	hall.armor = true
	hall.durable = false
	hall.target = 2
	hall.formation = 3
	hall.restart()
	_check(not old.is_inside_tree() and not p.battle.entities.has(m) and p.battle.entities.size() == 6, "TRAINING: retired world unregisters every competitor")
	m = hall.room.monsters[0]
	_check(m.def.id == hall.cfg.targets[2] and m.ai_enabled and m.has_super_armor() and m.hp < hall.cfg.endurance, "TRAINING: new opponent, AI, armor and normal health")
	var points := {}
	for foe in hall.room.monsters:
		points[foe.position] = true
	_check(points.size() == 5, "TRAINING: five distinct goals")
	hall.active = false
	hall.formation = 1
	hall.restart()
	_check(hall.room.monsters.size() == 3 and hall.room.monsters[0].position.y == hall.room.monsters[2].position.y, "TRAINING: three targets in one lane")
	hall.formation = 2
	hall.restart()
	_check(hall.room.monsters.size() == 3 and hall.room.monsters[1].position.y != hall.room.monsters[2].position.y, "TRAINING: separate lanes")
	var before := p.to_save().duplicate(true)
	var first := hall.room.monsters[0]
	var prior := first.get_instance_id()
	first.die()
	_check(p.exp == before.exp and p.quests.to_save() == before.quests and p.inventory.to_save() == before.inventory, "TRAINING: death pays no XP, quest counter, gold or item")
	await _step(99)
	_check(is_instance_valid(hall.room.monsters[0]) and hall.room.monsters[0].get_instance_id() != prior and not hall.room.monsters[0].is_dead(), "TRAINING: individual dead opponent returns automatically")
	p.die()
	await _step(100)
	_check(not p.is_dead() and p.hp == p.max_hp and p.mp == p.max_mp and game.place == hall, "TRAINING: player revives in a new round")
	await _press("back_to_town")
	_check(game.place is PlaceMap and p.arena != null and not p.arena.training, "TRAINING: B returns to real town")
	await _drop(main)

func _test_training_sandbox() -> void:
	var main := await _practice()
	var game := _game(main)
	var p := game.player
	p.inventory.add_gold(428)
	p.skills.set_cooldown("searing_ground", 8, 7)
	p.arts.links._ready = 9001
	p.arts.trophies._ready_at["key"] = 9002
	p.arts.ailments._ready["freeze"] = 9003
	p.inventory._cooldowns["key"] = {"start":0,"total":500}
	p.hp -= 20
	p.mp -= 3
	p.gain_shield(0, 10.0, 128)
	p.ailment_immunity = 4.0
	var health := p.hp
	var mana := p.mp
	var before := p.to_save().duplicate(true)
	game.enter_training()
	var hall := game.place as TrainingGround
	_check(not p.shields.has(0) and p.ailment_immunity == 0, "TRAINING: buffs left at the door")
	var disk := FileAccess.get_file_as_string(SaveDB.path())
	_check(SaveDB.read().player.inventory.gold == before.inventory.gold, "TRAINING: pending town inventory saved before trial")
	_check(p.skills.cooldown_left("searing_ground") == 0 and p.arts.links._ready == 0 and p.arts.trophies._ready_at.is_empty() and p.arts.ailments._ready.is_empty() and p.inventory._cooldowns.is_empty(), "TRAINING: fresh skill, equipment and item clocks")
	var def := ItemDB.item("trophy_crystal_roots")
	_check(hall.rack(def.slot).has(def) and not hall.rack("weapon").has(def), "TRAINING: base gear rack grouped by slot including unowned boss loot")
	hall.try_on("weapon", def)
	_check(before.inventory == p.inventory.to_save(), "TRAINING: reject mismatched equipment slot")
	hall.try_on(def.slot, def)
	_check(p.inventory.equipped[def.slot].def == def and p.arts.ailments.active.has("freeze"), "TRAINING: trial item updates actual gear mechanics")
	hall.restore_gear()
	_check(p.inventory.to_save() == before.inventory and not p.arts.ailments.active.has("freeze"), "TRAINING: restore original gear and bag inside the hall")
	hall.try_on(def.slot, def)
	var points := p.skills.sp_left()
	hall.lend_skills()
	var count := p.skills.ranks.size()
	hall.lend_skills()
	_check(count > before.skills.ranks.size() and p.skills.ranks.size() == count and points == p.skills.sp_left(), "TRAINING: borrowed active ranks cost no SP and repeat safely")
	var valid := true
	for id: String in p.skills.ranks:
		valid = valid and SkillDB.skill(id).open_to(p.class_id)
	_check(valid, "TRAINING: lending does not mix professions")
	p.inventory.add_gold(240)
	var trial := game.progress()
	_check(trial.player == before and not game._save_dirty, "TRAINING: autosave and progress use town snapshot")
	trial.player.inventory.gold = 0
	game.save_game()
	_check(game.progress().player == before and FileAccess.get_file_as_string(SaveDB.path()) == disk, "TRAINING: forced save and changing an exported copy do not leak trial state")
	game.enter_town()
	_check(p.shields.has(0) and p.ailment_immunity == 4.0, "TRAINING: shield and protection resume after practice")
	_check(p.to_save() == before and p.hp == health and p.mp == mana, "TRAINING: leaving restores original inventory, skills, stats and vitals")
	_check(p.skills.cooldown_left("searing_ground") > 0 and p.arts.links._ready == 9001 and p.arts.trophies._ready_at.get("key") == 9002 and p.arts.ailments._ready.get("freeze") == 9003 and p.inventory._cooldowns.get("key", {}).get("total") == 500, "TRAINING: prior cooldowns restored on leaving")
	await _step(3)
	_check(FileAccess.get_file_as_string(SaveDB.path()) == disk, "TRAINING: restore signals do not rewrite the original save")
	p.inventory.add_gold(10)
	await _step(3)
	_check(SaveDB.read().player.inventory.gold == before.inventory.gold + 10, "TRAINING: normal town autosave resumes")
	before.inventory.gold += 10
	game.enter_training()
	(game.place as TrainingGround).try_on(def.slot, def)
	game.leaves = false
	game.return_to_title()
	game.quit_game()
	await _drop(main)
	main = await _spawn_saved()
	_check(_game(main).place is PlaceMap and _player(main).inventory.to_save() == before.inventory, "TRAINING: restart after leaving game mid-session loads only real equipment")
	await _drop(main)

func _test_training_damage() -> void:
	var main := await _practice()
	var game := _game(main)
	game.enter_training()
	var hall := game.place as TrainingGround
	var p := hall.p
	p.accuracy = 100
	p.crit_rate = -100
	var foe := hall.room.monsters[0]
	var hp := foe.hp
	var move := SkillDB.attack(SkillDB.skill("searing_ground"), 1)
	move.kind = AttackDef.Kind.MELEE
	move.box = Rect2(-100,0,650,450)
	move.area = null
	move.damage = 100
	var box := Hitbox.new(p,move)
	var boxes: Array[Hitbox] = [box]
	p.battle._resolve(boxes, p.arena, false)
	var r := hall.report
	_check(r.total == hp - foe.hp and r.total > 0 and r.hits == 1, "TRAINING: actual resolved health loss recorded once")
	_check(r.sources.get("skill/searing_ground") == r.total and r.best == 1, "TRAINING: real skill id and peak combo")
	var skill := r.total
	r.advance(2.0)
	p.battle.ailment_ticked.emit(foe, "bleed", p, 15)
	_check(r.total == skill+15 and r.hits == 1 and r.sources.get("dot/bleed") == 15 and r.dps() == roundi((skill+15)/2.0), "TRAINING: DOT contribution counts for damage and time, not direct hits")
	var dps := r.dps()
	r.advance(8.0)
	_check(r.dps() == dps and r.elapsed == 2.0, "TRAINING: stopped hitting, DPS stays put")
	var basic := AttackDef.new()
	var basic_box := Hitbox.new(p, basic)
	hall._hit(p, foe, basic_box, 20)
	basic.heavy = true
	hall._hit(p, foe, basic_box, 22)
	move.branch = true
	hall._hit(p, foe, box, 30)
	var ally := Summon.new()
	ally.master = p
	hall._hit(ally, foe, basic_box, 35)
	ally.free()
	_check(r.sources.get("basic") == 20 and r.sources.get("heavy") == 22 and r.sources.get("branch") == 30 and r.sources.get("summon") == 35, "TRAINING: basic, heavy, secondary and owned summon split")
	_check(r.ordered().size() == 6 and r.elapsed == 10.0 and r.total == skill+122, "TRAINING: source amounts add up including combo gaps")
	hall._hit(foe, p, box, 900)
	hall._hit(foe, foe, box, 500)
	hall._hit(p, foe, box, 0)
	hall._tick(foe, "bleed", null, 90)
	_check(r.total == skill+122 and r.hits == 5, "TRAINING: excludes damage to player, zero hits and unrelated sources")
	p.skills.set_cooldown("searing_ground", 6, 5)
	p.hp -= 2
	p.mp -= 2
	await _press("reset")
	_check(p.skills.cooldown_left("searing_ground") == 0 and p.battle.combo.count == 0 and p.hp == p.max_hp and p.mp == p.max_mp, "TRAINING: R restores health, mana, combo and cooldowns")
	_check(hall.report.total == 0 and hall.previous == r, "TRAINING: R stores the last nonempty comparison")
	hall.restart()
	_check(hall.previous == r and hall.report.sources.is_empty(), "TRAINING: repeated restarts preserve the useful record")
	var next := hall.room.monsters[0]
	hall.restart()
	hall._hit(p, next, box, 20)
	_check(hall.report.total == 0, "TRAINING: late callback from discarded room rejected")
	await _drop(main)

func _test_training_ui() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _practice()
	var game := _game(main)
	var ui := main.get_node("TrainingUI") as TrainingUI
	await _step(4)
	_check(ui._entry.visible and not ui._bar.visible, "TRAINING: regular town shows the entrance")
	await _mouse_click(ui._entry.get_global_rect().get_center())
	await _step(2)
	_check(game.place is TrainingGround and ui._bar.visible and not ui._entry.visible, "TRAINING: click town button for practice toolbar")
	if ui.hall == null:
		await _drop(main)
		Game.dev_mode = dev
		return
	await _mouse_click(Vector2(452, 44))
	_check(get_tree().paused and ui._sheet != null and ui._tab == 0, "TRAINING: settings pause sparring")
	await _mouse_click(_find_button(ui._page, I18n.t("Group of 5")).get_global_rect().get_center())
	await _mouse_click(_find_button(ui._page, I18n.t("Fight back")).get_global_rect().get_center())
	_check(ui.hall.active and ui.hall.formation == 3 and ui.hall.room.monsters.size() == 5, "TRAINING: formation and AI through visible controls")
	await _mouse_click(Vector2(625, 131))
	_check(ui._tab == 1, "TRAINING: wardrobe tab opens")
	var first := ui.hall.rack(ui._slot)[0]
	await _mouse_move(Vector2(320, 295))
	await _step(2)
	_check(ui.items._external == first, "TRAINING: normal equipment tooltip also works when paused")
	await _mouse_click(Vector2(320, 295))
	_check(game.player.inventory.equipped[ui._slot].def == first, "TRAINING: wearable item click")
	await _mouse_click(Vector2(780, 129))
	_check(ui._tab == 2 and ui.items._external == null, "TRAINING: analysis tab clears gear hint")
	await _press("ui_cancel")
	_check(not get_tree().paused and ui._sheet == null and not game.menu_open, "TRAINING: escape returns directly to combat")
	ui.open(0)
	await _step(2)
	await _mouse_click(Vector2(938, 578))
	_check(main.get_node("SkillUI").is_open() and not get_tree().paused, "TRAINING: borrowed skills open the existing assignment window")
	await _press("ui_cancel")
	await _step(2)
	await _press("toggle_inventory")
	await _press("back_to_town")
	_check(ui.items.is_open() and game.place is TrainingGround, "TRAINING: inventory must close before a room change")
	await _press("toggle_inventory")
	await _press("toggle_quests")
	_check(not main.get_node("QuestUI").is_open(), "TRAINING: journal cannot issue practice quests")
	await _mouse_click(Vector2(885, 42))
	await _step(3)
	_check(ui._entry.visible and game.place is PlaceMap and not ui._bar.visible, "TRAINING: town button works after closing assignment window")
	await _drop(main)
	Game.dev_mode = dev

func _test_training_jobs() -> void:
	var main := await _practice()
	var game := _game(main)
	for job in JobDB.base_classes():
		var p := game.player
		p.set_base_class(job.id)
		var before := p.to_save().duplicate(true)
		game.enter_training()
		var hall := game.place as TrainingGround
		hall.lend_skills()
		var ok := true
		for id: String in SkillDB.ids():
			var def := SkillDB.skill(id)
			if def.type in [SkillDef.Type.ATTACK, SkillDef.Type.BUFF]:
				ok = ok and p.skills.is_learned(id) == def.open_to(job.id)
		_check(ok, "TRAINING: %s has every legal active skill only" % job.id)
		var count := 0
		for slot: Dictionary in ItemDB.slots():
			for item in hall.rack(slot.id):
				if item.attune != "" and not JobDB.owns(job.id, item.attune):
					ok = false
				count += 1
		_check(ok and count > 40, "TRAINING: %s has a full compatible trial rack" % job.id)
		game.enter_town()
		_check(p.to_save() == before, "TRAINING: %s exits without a progression change" % job.id)
	await _drop(main)
