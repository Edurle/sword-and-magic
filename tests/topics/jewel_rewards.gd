extends "res://tests/harness.gd"
## 从正式角色开始，走房间首领死亡、地牢通关、结算、读档和地图难度切换的实际流程。

func _adventurer(job: String) -> Node2D:
	var old := Game.new_class
	Game.new_class = job
	var main := await _spawn()
	Game.new_class = old
	return main

func _challenge(main: Node2D, tier := 0, cell := BOSS) -> Dungeon:
	var g := _game(main)
	g.enter_dungeon(WorldDB.dungeon("forest_trail"), DungeonLayout.from_cells(CROSS, START, BOSS), WorldDB.difficulty(tier))
	var d := _dungeon(main)
	d.jump_to(cell)
	_pacify(main)
	await _step(3)
	return d

func _test_jewel_boss() -> void:
	var main := await _adventurer("warrioress")
	var g := _game(main)
	var inv := g.player.inventory
	var sword := ItemDB.item("iron_sword")
	inv.add(sword,Inventory.PAGE_SIZE)
	var d := await _challenge(main)
	var gems := g.player.stars.jewels
	var id := JewelDB.source(d.def.id)
	_check(inv.room_for(sword) > 0 and inv.count_of(sword.id) >= Inventory.PAGE_SIZE and gems.count(id) == 0 and g.run.jewel.is_empty(), "JEWEL: first page occupied, nothing awarded on entry")
	_kill_all(main)
	_check(gems.count(id) == 0, "JEWEL: death alone waits for the room to clear")
	await _step(6)
	_check(g.run.finished() and g.run.jewel.get("id") == id and gems.count(id) == 1 and gems.rank(id) == 1, "JEWEL: filling the first page cannot block the first jewel")
	_check(g.run.exp > 0 and not g.run.loot.has(id), "JEWEL: regular XP stays separate from the direct grant")
	g.collect_boss_spoils()
	g._on_dungeon_cleared()
	await _step(3)
	_check(gems.count(id) == 1 and g.run.jewel.get("before") == 0, "JEWEL: collecting loot and duplicate clear cannot mint a second reward")
	g.enter_town()
	await _step(4)
	g.save_game()
	await _drop(main)
	main = await _spawn_saved()
	_check(_game(main).player.stars.jewels.count(id) == 1 and _game(main).run == null, "JEWEL: permanent count survives a reload, the receipt does not")
	await _drop(main)

func _test_jewel_tiers() -> void:
	var main := await _adventurer("archer")
	var g := _game(main)
	var gems := g.player.stars.jewels
	var id := JewelDB.source("forest_trail")
	for tier in 4:
		var d := await _challenge(main, tier)
		d.room.monsters[0].die()
		await _step(5)
		var earned := g.run.jewel
		_check(earned.get("id") == id and earned.get("amount") == tier + 1 and earned.get("dust") == 0, "JEWEL: guaranteed amount follows difficulty %d" % tier)
		_check(gems.count(id) == [1,3,6,10][tier] and gems.rank(id) == [1,1,2,3][tier], "JEWEL: progression after difficulty %d" % tier)
	var last := await _challenge(main, 3)
	last.room.monsters[0].die()
	await _step(5)
	_check(gems.count(id) == 10 and gems.dust == 4 and g.run.jewel.get("dust") == 4, "JEWEL: a repeat clear beyond max rank converts one for one")
	await _drop(main)

func _test_jewel_sources() -> void:
	var main := await _adventurer("steamwright")
	var g := _game(main)
	var stage := WorldDB.dungeon("forest_trail")
	g.enter_training()
	var hall := g.place as TrainingGround
	var dummy := hall.room.monsters[0]
	dummy.rank = Monster.Rank.BOSS
	dummy.hunt_dungeon = stage.id
	dummy.die()
	await _step(4)
	_check(g.run == null and g.player.stars.jewels.progress.is_empty() and g.player.stars.jewels.dust == 0, "JEWEL: practice targets cannot grant permanent jewels or dust")
	g.enter_town()
	await _step(4)
	g.enter_dungeon(stage, DungeonLayout.from_cells(SINGLE, START, START))
	await _step(4)
	_check(_dungeon(main).is_cleared() and g.run.jewel.is_empty(), "JEWEL: no award for empty boss cells")
	var d := await _challenge(main, 0, Vector2i.RIGHT)
	_kill_all(main)
	await _step(5)
	_check(d.cleared.has(Vector2i.RIGHT) and not d.is_cleared() and g.run.jewel.is_empty(), "JEWEL: a normal room is not a boss clear")
	for reason: String in ["rank", "stage", "boss", "abandoned", "class"]:
		d = await _challenge(main)
		var m := d.room.monsters[0]
		match reason:
			"rank": m.rank = Monster.Rank.NORMAL
			"stage": m.hunt_dungeon = "bloomway"
			"boss": m.def = MonsterDB.monster(WorldDB.dungeon("bloomway").boss)
			"class": g.player.set_base_class("swordsman")
		m.die()
		if reason == "abandoned":
			g.enter_town()
		await _step(5)
		_check((g.run == null or (g.run.finished() and g.run.jewel.is_empty())) and g.player.stars.jewels.progress.is_empty(), "JEWEL: reject invalid source " + reason)
	await _drop(main)

func _test_jewel_results() -> void:
	var dev := Game.dev_mode
	var lang := I18n.current()
	Game.dev_mode = false
	var main := await _adventurer("sorceress")
	var clear := main.get_node("ClearUI") as ClearUI
	var g := _game(main)
	var gems := g.player.stars.jewels
	var id := JewelDB.source("forest_trail")
	gems.earn(id, 8)
	var d := await _challenge(main, 3)
	d.room.monsters[0].die()
	await _step(6)
	var row := clear._jewel_line
	for locale: String in ["en","zh_CN"]:
		I18n.set_locale(locale)
		await _step(4)
		_check(row.is_visible_in_tree() and row.text.contains(I18n.f("To jewel case  ·  %s ×%d", [JewelDB.title(id), 4])), "JEWEL: translated direct deposit " + locale)
		_check(row.text.contains(I18n.f("Rank up · %d → %d", [2, 3])) and row.text.contains(I18n.f("Overflow · Stardust +%d", [2])), "JEWEL: rank up and partial overflow shown together " + locale)
		_check(clear._window.get_global_rect().encloses(row.get_global_rect()) and Rect2(0,0,1280,720).encloses(clear._window.get_global_rect()), "JEWEL: results stay on screen " + locale)
	clear._toggle_review()
	_check(not row.is_visible_in_tree(), "JEWEL: receipt belongs to the loot overview")
	clear._toggle_review()
	g.run.add_gold(2)
	await _step(3)
	_check(row.is_visible_in_tree() and gems.dust == 2, "JEWEL: live updates and retranslation cannot grant extra dust")
	await _drop(main)
	I18n.set_locale(lang)
	Game.dev_mode = dev

func _test_jewel_map() -> void:
	var dev := Game.dev_mode
	var lang := I18n.current()
	Game.dev_mode = false
	var main := await _adventurer("warrioress")
	var g := _game(main)
	var map := _world_map(main)
	g.player.level = CharacterDB.max_level()
	g.cleared["forest_trail"] = 3
	g.open_world_map("sylvana")
	await _step(6)
	var row := map._jewel_line
	for locale: String in ["en","zh_CN"]:
		I18n.set_locale(locale)
		var valid := true
		for area in WorldDB.areas():
			for stage in area.dungeons:
				map._select_dungeon(stage)
				await _step(3)
				valid = valid and row.is_visible_in_tree() and row.text.contains(JewelDB.title(JewelDB.source(stage.id)))
				valid = valid and map._detail.get_global_rect().encloses(row.get_global_rect()) and not row.get_global_rect().intersects(map._status.get_global_rect())
		_check(valid, "JEWEL: all 56 previews fit between rewards and status " + locale)
		map._select_dungeon(WorldDB.dungeon("forest_trail"))
		for tier in 4:
			map._on_chip_clicked(map.chip(tier))
			await _step(3)
			_check(row.text == I18n.f("Guaranteed jewel  ·  %s ×%d", [JewelDB.title(JewelDB.source("forest_trail")), tier + 1]), "JEWEL: map shows guaranteed amount %d in %s" % [tier + 1,locale])
	await _drop(main)
	I18n.set_locale(lang)
	Game.dev_mode = dev
