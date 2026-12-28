extends "res://tests/capture_base.gd"
## 装备联动的试穿、刻印预览和实战反馈。技能演示用战士，角色属性与正式技能不改写。
func _capture_gear_links() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	seed(180)
	var lang := I18n.current()
	var main := await _spawn(true)
	var game := _game(main)
	var p := game.player
	var items: CanvasLayer = main.get_node("ItemUI")
	var shop: ShopUI = main.get_node("ShopUI")
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	I18n.set_locale("zh_CN")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/builds/character_5.json"))
	p.apply_save(SaveDB.sanitize(raw).player)
	_unlock_all(main)
	for achievement in AchievementDB.achievements():
		p.quests.achieved[achievement.id] = true
	var bag := p.inventory
	var away := Vector2(1182,113)
	await _mouse_move(away)
	var town := game.place as PlaceMap
	town.jump_to(Vector2i.LEFT)
	await _step(126)
	p.global_position = _npc_of(town.current,"Blacksmith").global_position + Vector2(168,30)
	p.facing = -1
	var donor := ItemStack.new(ItemDB.item("trophy_ashen_plain"))
	bag.add_stack(donor)
	bag.extract_imprint(_ref_of(bag,donor.def.id),donor)
	var vine := "trophy_forest_trail"
	for id: String in [vine, "launch_boots", "crowd_stride"]:
		bag.add(ItemDB.item(id))
		if not bag.equip_from(_ref_of(bag,id)):
			push_error("Missing link item " + id)
	await _step(8)
	await _press("toggle_inventory")
	await _step(8)
	await _mouse_move(_slot_center(items,Inventory.Ref.equip("bracelet")))
	await _step(8)
	await _shot("180_pair")
	await _mouse_move(away)
	await _press("toggle_inventory")
	await _step(8)
	await _open_shop_by_talk(main)
	var click := func(control: Control) -> void:
		await _mouse_click(control.get_global_rect().get_center())
		await _mouse_move(away)
		await _step(10)
	await click.call(shop.tab_button(ShopUI.Tab.IMPRINT))
	shop._imprint.pick(Inventory.Ref.equip("bracelet"))
	await _step(10)
	await _shot("180_forge")
	await click.call(shop._imprint.next_link)
	await _shot("180_other")
	await click.call(shop._imprint.effects[donor.def.id])
	await _shot("180_power")
	game.close_shop()
	await _step(9)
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
	await _step(58)
	await _shot("180_mark")
	await _step(12)
	if not p.try_cast(p.skills.slot_of("flame_slash")):
		push_error("Missing follow-up")
	await _step(26)
	await _shot("180_lift")
	await _drop(main)
	Game.dev_mode = dev
	I18n.set_locale(lang)
