extends "res://tests/capture_base.gd"
## 首领装备在世界地图、物品栏和实战中的显示。技能演示用战士，角色属性与正式技能不改写。
func _capture_trophies() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	seed(178)
	var main := await _spawn(true)
	var game := _game(main)
	var p := game.player
	var items: CanvasLayer = main.get_node("ItemUI")
	var map: WorldMapUI = main.get_node("WorldMapUI")
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	I18n.set_locale("zh_CN")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/builds/character_5.json"))
	p.apply_save(SaveDB.sanitize(raw).player)
	_unlock_all(main)
	for achievement in AchievementDB.achievements():
		p.quests.achieved[achievement.id] = true
	var bag := p.inventory
	var rng := RandomNumberGenerator.new()
	rng.seed = 178
	for id: String in ["abandoned_outpost","eclipse_altar","spacetime_rift"]:
		var gear := BossTrophyDB.item_for(id)
		bag.add_stack(HuntDB.gear(gear,rng,3))
		if not bag.equip_from(_ref_of(bag,gear)):
			push_error("Missing trophy " + id)
	p.skills.learn_free("bell_cleave",p.level)
	p.skills.set_slot(5,"bell_cleave")
	for id: String in ["crystal_roots","thunder_ruins","chainway","eclipse_altar","storm_eye","arc_plain","sunken_crypt","mirage_oasis"]:
		bag.add_stack(HuntDB.gear(BossTrophyDB.item_for(id),rng,2))
	await _mouse_move(Vector2(1222,100))
	await _step(172)
	game.cleared["spacetime_rift"] = 3
	game.open_world_map("terra")
	map._select_dungeon(WorldDB.dungeon("spacetime_rift"))
	await _step(10)
	await _shot("178_rift")
	await _mouse_move(map._trophy_slot.get_global_rect().get_center())
	await _step(8)
	await _shot("178_source")
	await _mouse_move(Vector2(1222,100))
	I18n.set_locale("en")
	map._select_dungeon(WorldDB.dungeon("eclipse_altar"))
	await _step(9)
	await _shot("178_dial_en")
	map.close()
	I18n.set_locale("zh_CN")
	await _press("toggle_inventory")
	await _step(8)
	await _mouse_move(_slot_center(items,Inventory.Ref.equip("ring")))
	await _step(8)
	await _shot("178_fox")
	await _mouse_move(_slot_center(items,Inventory.Ref.equip("necklace")))
	await _step(7)
	await _shot("178_dial")
	await _mouse_move(Vector2(1220,94))
	await _press("toggle_inventory")
	var garden := WorldDB.dungeon("forest_trail")
	var d := await _enter_dungeon(main,garden,FirstChapter.greenhouse(garden))
	d.jump_to(Vector2i(1,1))
	_pacify(main)
	var origin := d.room.center+Vector2(-265,20)
	d.focus_on(d.room.center)
	p.global_position = origin
	p.facing = 1
	for i in d.room.monsters.size():
		var m := d.room.monsters[i]
		m.max_hp = 80000
		m.reset(origin+Vector2([164,310,414][i],[0,-38,32][i]))
		m.facing = -1
	await _step(151)
	p.mp = p.max_mp
	p.accuracy = 100
	p.crit_rate = -100
	seed(1781)
	if not p.try_cast(p.skills.slot_of("searing_ground")):
		push_error("Missing opener")
	await _step(70)
	if not p.try_cast(p.skills.slot_of("flame_slash")):
		push_error("Missing follow-up")
	await _step(24)
	await _shot("178_link")
	await _step(31)
	await _shot("178_replay")
	await _drop(main)
	Game.dev_mode = dev
