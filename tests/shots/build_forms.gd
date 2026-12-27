extends "res://tests/capture_base.gd"
## 原始职业测试档里的装备和快捷键。点击切换流派，再在苗床用同一套技能命中。
func _capture_build_forms() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	for row: Array in [[5, 0, 32, 37], [6, 2, 20, 21], [7, 3, 24, 42], [8, 2, 38, 27]]:
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/builds/character_%d.json" % row[0]))
		var save := SaveDB.sanitize(raw)
		var job: String = save.player["class"]
		var path := BuildDB.paths(job)[row[1]]
		Game.new_class = job
		seed(1730)
		var main := await _spawn(true)
		var p := _game(main).player
		var battle: BattleSpace = main.get_node("Battle")
		battle.debug_draw = false
		var items: CanvasLayer = main.get_node("ItemUI")
		var bar: CanvasLayer = main.get_node("SkillUI")
		I18n.set_locale("zh_CN")
		p.apply_save(save.player)
		bar._refresh()
		var prefix := "133_" + job
		var away := Vector2(1202, 650)
		await _mouse_move(away)
		await _step(165)
		await _press("toggle_inventory")
		await _step(6)
		var panel: BuildPanel = items._builds
		var at := panel.button(row[1]).get_global_rect().get_center()
		await _mouse_move(at)
		await _step(6)
		if p.arts.path != path:
			await _mouse_click(at)
			await _step(6)
		if p.arts.path != path or not panel.tip.visible:
			push_error("Missing active build " + path.id)
		await _shot(prefix + "_panel")
		await _mouse_move(away)
		await _press("toggle_inventory")
		if job == "warrioress":
			var game := _game(main)
			var town := game.place as PlaceMap
			var west: Place = town.place_at(Vector2i(-1, 0))
			town.jump_to(west.cell)
			await _step(135)
			p.global_position = _npc_of(west, "Blacksmith").global_position + Vector2(60, 45)
			await _step(6)
			var shop: ShopUI = main.get_node("ShopUI")
			game.open_shop("forge")
			await _step(6)
			shop._scroll.scroll_vertical = int(shop._scroll.get_v_scroll_bar().max_value)
			await _step(3)
			await _mouse_move(shop.row(11).get_global_rect().get_center())
			await _step(6)
			await _shot("133_pendants")
			await _mouse_move(away)
			game.close_shop()
			await _step(6)
		var d := await _enter_dungeon(main, WorldDB.dungeon("forest_trail"))
		d.jump_to(Vector2i(1, 1))
		_pacify(main)
		_hold_still(main)
		d.focus_on(d.room.center)
		var origin := d.room.center + Vector2(-193, 42)
		p.global_position = origin
		p.facing = 1
		for i in d.room.monsters.size():
			var m := d.room.monsters[i]
			m.max_hp = 8000
			m.reset(origin + Vector2([148, 330, 512][i], [0, -44, 24][i]))
			m.facing = -1
		await _step(154)
		seed(1701)
		p.mp = float(p.max_mp)
		p.accuracy = 100
		p.crit_rate = -100
		p.magic_crit_rate = -100
		p.gain_special(20)
		for i in 2:
			var id: String = path.moves[i].skill
			if not p.try_cast(p.skills.slot_of(id)):
				push_error("Failed to cast " + id)
			await _step(row[2 + i])
			await _shot(prefix + ("_first" if i == 0 else "_last"))
			await _step(70 - row[2 + i])
		# 同一招、同一站位和视野，只换流派。让附着、扇射、回返和推进的区别能直接对照。
		var pair: Array = {
			"warrioress": ["searing_ground", 0, 3, 36],
			"sorceress": ["eclipse_pair", 1, 3, 34],
			"archer": ["whistling_arrow", 0, 3, 21],
			"steamwright": ["stoke", 1, 3, 32],
		}[job]
		for index: int in pair.slice(1, 3):
			await _step(207)
			p.reset(origin)
			p.facing = 1
			p.skills.reset_cooldowns()
			var choice := BuildDB.paths(job)[index]
			p.inventory.equip_build(choice)
			for i in d.room.monsters.size():
				var m := d.room.monsters[i]
				m.reset(origin + Vector2([242, 453, 615][i], [0, -62, 35][i]))
				m.facing = -1
			await _step(4)
			seed(1701)
			p.accuracy = 100
			p.crit_rate = -100
			p.magic_crit_rate = -100
			p.gain_special(20)
			if p.arts.path != choice or not p.try_cast(p.skills.slot_of(pair[0])):
				push_error("No comparison for " + choice.id)
			await _step(pair[3])
			await _shot("133_compare_" + choice.id)
		await _drop(main)
	Game.dev_mode = dev
