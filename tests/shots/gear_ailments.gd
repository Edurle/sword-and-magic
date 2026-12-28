extends "res://tests/capture_base.gd"
## 装备异常的说明、收招窗口和实战反馈。技能演示用战士，角色属性与正式技能不改写。
func _capture_gear_ailments() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	seed(181)
	var lang := I18n.current()
	var main := await _spawn(true)
	var game := _game(main)
	var p := game.player
	var items: CanvasLayer = main.get_node("ItemUI")
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	I18n.set_locale("zh_CN")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/builds/character_5.json"))
	p.apply_save(SaveDB.sanitize(raw).player)
	_unlock_all(main)
	for achievement in AchievementDB.achievements():
		p.quests.achieved[achievement.id] = true
	var bag := p.inventory
	var away := Vector2(1180,103)
	await _mouse_move(away)
	var wear := func(id: String) -> void:
		bag.add(ItemDB.item(id))
		if not bag.equip_from(_ref_of(bag,id)):
			push_error("Missing equipment " + id)
	wear.call("trophy_crystal_roots")
	wear.call("trophy_wailing_sea")
	await _step(120)
	await _press("toggle_inventory")
	await _step(9)
	await _mouse_move(_slot_center(items,Inventory.Ref.equip("ring")))
	await _step(9)
	await _shot("181_item")
	await _mouse_move(away)
	await _press("toggle_inventory")
	await _step(10)
	var garden := WorldDB.dungeon("forest_trail")
	var d := await _enter_dungeon(main,garden,FirstChapter.greenhouse(garden))
	d.jump_to(Vector2i(1,1))
	_pacify(main)
	var origin := d.room.center + Vector2(-265,20)
	d.focus_on(d.room.center)
	await _step(147)
	var time := [0]
	p.arts.feedback.connect(func(msg: String) -> void: print("reaction ", msg, " at ", Engine.get_physics_frames()-time[0]))
	var prime := func(key: String) -> void:
		p.reset(origin)
		p.facing = 1
		p.mp = p.max_mp
		p.skills.reset_cooldowns()
		p.accuracy = 100
		p.crit_rate = -100
		for i in d.room.monsters.size():
			var m := d.room.monsters[i]
			m.max_hp = 80000
			m.reset(origin+Vector2([168,416,575][i],[0,-42,32][i]))
			m.facing = -1
			m.ailment_resist = 0
		await _step(8)
		if not p.try_cast(p.skills.slot_of("searing_ground")):
			push_error("Missing opener")
		await _step(57)
		print("opener ", key, " ", d.room.monsters[0].ailments.keys())
	await prime.call("freeze")
	await _shot("181_frozen")
	time[0] = Engine.get_physics_frames()
	await _press("heavy_attack")
	await _step(33)
	await _shot("181_shards")
	await _step(110)
	bag.unequip("shoulder")
	bag.unequip("ring")
	wear.call("trophy_poison_marsh")
	wear.call("crowd_stride")
	await prime.call("poison")
	time[0] = Engine.get_physics_frames()
	await _press("heavy_attack")
	await _step(33)
	await _shot("181_poison")
	await _step(116)
	bag.unequip("support")
	bag.unequip("bottom")
	wear.call("trophy_sealed_hall")
	wear.call("sky_chime")
	await prime.call("shock")
	await _press("attack")
	await _step(16)
	await _shot("181_charge")
	await _step(17)
	time[0] = Engine.get_physics_frames()
	await _press("heavy_attack")
	await _step(46)
	await _shot("181_arcs")
	await _step(118)
	bag.unequip("ring")
	bag.unequip("bracelet")
	wear.call("trophy_still_lake")
	wear.call("tidal_mantle")
	await prime.call("curse")
	time[0] = Engine.get_physics_frames()
	await _press("heavy_attack")
	await _step(30)
	await _shot("181_curse")
	await _step(110)
	bag.unequip("necklace")
	bag.unequip("shoulder")
	wear.call("trophy_thunder_ruins")
	wear.call("launch_boots")
	await prime.call("bleed")
	time[0] = Engine.get_physics_frames()
	await _press("heavy_attack")
	await _step(31)
	await _shot("181_rupture")
	await _drop(main)
	Game.dev_mode = dev
	I18n.set_locale(lang)
