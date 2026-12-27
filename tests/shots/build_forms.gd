extends "res://tests/capture_base.gd"
## 用原始职业测试档里的装备和快捷键，逐件查看，再分别对照同招换装前后。
func _wear_from_bag(bag: Inventory, id: String) -> void:
	var ref := _ref_of(bag, id)
	if ref != null:
		bag.equip_from(ref)
	var worn: ItemStack = bag.equipped.get(ItemDB.item(id).slot)
	if worn == null or worn.def.id != id:
		push_error("Missing piece " + id)

func _capture_build_forms() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	for row: Array in [
		[5, "fault_focus", 32, 37, "searing_ground", "flame_slash"],
		[6, "orrery_ring", 20, 21, "fire_ball", "rune_lance"],
		[7, "quiver_focus", 24, 42, "whistling_arrow", "wind_hunt"],
		[8, "furnace_ring", 38, 27, "flywheel", "steam_bolt"],
	]:
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/builds/character_%d.json" % row[0]))
		var save := SaveDB.sanitize(raw)
		var job: String = save.player["class"]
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
		_wear_from_bag(p.inventory, row[1])
		bar._refresh()
		var prefix := "133_" + job
		var away := Vector2(1202, 650)
		await _mouse_move(away)
		await _step(165)
		await _press("toggle_inventory")
		await _step(6)
		await _mouse_move(_slot_center(items, Inventory.Ref.equip(ItemDB.item(row[1]).slot)))
		await _step(6)
		if not items._tooltip.visible:
			push_error("Missing equipment tooltip " + row[1])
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
			var id: String = row[4 + i]
			if not p.try_cast(p.skills.slot_of(id)):
				push_error("Failed to cast " + id)
			await _step(row[2 + i])
			await _shot(prefix + ("_first" if i == 0 else "_last"))
			await _step(70 - row[2 + i])
		# 同一招、同一站位和视野，只更换影响这个招式的那一件。
		var pair: Array = {
			"warrioress": ["searing_ground", "fault_focus", "fervor_focus", 36],
			"sorceress": ["eclipse_pair", "orrery_ring", "inkwell_ring", 34],
			"archer": ["whistling_arrow", "kestrel_focus", "quiver_focus", 21],
			"steamwright": ["stoke", "furnace_ring", "governor_ring", 32],
		}[job]
		for piece: String in pair.slice(1, 3):
			await _step(207)
			p.reset(origin)
			p.facing = 1
			p.skills.reset_cooldowns()
			_wear_from_bag(p.inventory, piece)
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
			if p.arts.variant(pair[0]).is_empty() or not p.try_cast(p.skills.slot_of(pair[0])):
				push_error("No comparison for " + piece)
			await _step(pair[3])
			await _shot("133_compare_" + piece)
		await _drop(main)
	Game.dev_mode = dev
