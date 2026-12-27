extends "res://tests/capture_base.gd"
## 正常玩家界面，背包用五关首领的实际职业奖励与词条。技能和装备都从对应的快捷栏或纸娃娃悬停。
func _capture_builds() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var scenarios := [
		["warrioress", 1, "searing_ground", ["flame_slash","moon_hook","searing_ground","shoulder_check","axe_wheel","sky_splitter"]],
		["archer", 2, "twin_fang", ["reed_step","pin_feather","whistling_arrow","twin_fang","hawk_rise","wind_hunt"]],
		["steamwright", 6, "emergency_brake", ["steam_bolt","rivet_salvo","arc_welder","stoke","emergency_brake","flywheel"]],
		["sorceress", 5, "rune_lance", ["fire_ball","rune_lance","ink_skip","rimefire","eclipse_pair","sigil_burst"]]
	]
	for row: Array in scenarios:
		var job: String = row[0]
		Game.new_class = job
		seed(1730)
		var main := await _spawn(true)
		var game := _game(main)
		var p := game.player
		var bag := p.inventory
		var items: CanvasLayer = main.get_node("ItemUI")
		var ui: CanvasLayer = main.get_node("SkillUI")
		var map: WorldMapUI = main.get_node("WorldMapUI")
		(main.get_node("Battle") as BattleSpace).debug_draw = false
		var key := "132_" + job
		I18n.set_locale("zh_CN")
		var away := Vector2(1216, 155)
		await _mouse_move(away)
		p.level = 6
		p.skills.add_sp(400)
		var kit: Array = row[3]
		for i in kit.size():
			if not p.skills.is_learned(kit[i]):
				p.skills.learn(kit[i], p.level)
			p.skills.set_slot(i, kit[i])
		var rooms := WorldDB.area("sylvana").dungeons
		await _step(165)
		game.open_world_map("sylvana")
		map._select_dungeon(rooms[row[1]])
		await _step(8)
		if job in ["archer", "sorceress"]:
			for slot in map._loot_row.get_children():
				if slot is ItemSlot:
					await _mouse_move(slot.get_global_rect().get_center())
					break
		await _step(6)
		await _shot(key + "_map")
		map.close()
		await _mouse_move(away)
		var rng := RandomNumberGenerator.new()
		rng.seed = 13748
		var ids: Array[String] = []
		for i in 5:
			var reward := DropDB.roll_hunt(rooms[i].boss, job, Monster.Rank.BOSS, rng)
			ids.append(reward[0].def.id)
			bag.add_stack(reward[0])
		for id in ["ironroot", "windfruit", "spark_salt", "moon_dew"]:
			bag.add(ItemDB.item(id), 2)
		var pair := 3 if job == "steamwright" else 1
		bag.equip_from(_ref_of(bag, ids[0]))
		bag.equip_from(_ref_of(bag, ids[pair]))
		await _press("toggle_inventory")
		await _step(5)
		var ring := _slot_center(items, _ref_of(bag, ids[pair + 1]))
		await _mouse_move(ring)
		await _step(6)
		if job == "archer":
			await _shot(key + "_compare")
		await _mouse_click(ring, MOUSE_BUTTON_RIGHT)
		await _mouse_move(_slot_center(items, Inventory.Ref.equip("ring")))
		await _step(8)
		await _shot(key + "_set")
		if job == "warrioress":
			await _mouse_move(_slot_center(items, _ref_of(bag, ids[3])))
			await _step(6)
			await _shot(key + "_swap")
		await _mouse_move(away)
		await _press("toggle_inventory")
		await _step(6)
		if job == "sorceress":
			p.gain_sigil(0)
			p.gain_sigil(1)
		if not p.arts.linked(row[2]):
			push_error("Missing active gear link " + job)
		await _press("toggle_skills")
		await _step(6)
		await _mouse_move(ui.bar_slot(kit.find(row[2])).get_global_rect().get_center())
		await _step(7)
		await _shot(key + "_skill")
		await _drop(main)
	Game.dev_mode = dev
