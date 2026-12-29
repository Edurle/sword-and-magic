extends "res://tests/capture_base.gd"
## 真实城镇背包与仓库，随后回到单房间对比同一组地面物品。
func _snap(id: String) -> void:
	await _mouse_move(Vector2(1220,641))
	await _step(6)
	await _shot("214_"+id)

func _capture_shared_chest() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	var old_dir := SaveDB.dir
	var old_slot := SaveDB.slot
	SaveDB.dir = old_dir.path_join("chest_gallery")
	SaveDB.slot = "1"
	var file := SaveDB.dir.path_join(SharedChest.FILE)
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)
	Game.dev_mode = false
	Game.new_class = "warrioress"
	I18n.set_locale("zh_CN")
	seed(214)
	var main := await _spawn(true)
	var g := _game(main)
	var p := g.player
	var inv := p.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	main.get_node("Battle").debug_draw = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 214
	for id: String in ItemDB.ids():
		var def := ItemDB.item(id)
		if def.type == ItemDef.Type.EQUIPMENT:
			inv.add_stack(GearDB.generate(def,rng))
	for i in 6:
		inv.add_stack(GearDB.generate(ItemDB.item("falcon_ring"),rng))
	inv.add(ItemDB.item("iron_scrap"),987654321098765432)
	inv.add(ItemDB.item("soul_essence"),530867)
	await _step(190)
	await _press("toggle_inventory")
	await _step(5)
	ui._select_tab(0)
	await _snap("bag")
	ui._go_page(1)
	await _snap("page")
	ui._set_query("紫装 猎鹰")
	await _snap("find")
	ui._set_query("")
	ui._valuable.button_pressed = true
	ui._refresh()
	await _snap("watched")
	ui._valuable.button_pressed = false
	ui._select_tab(2)
	await _snap("materials")
	ui._open_panel(true)
	var box: ChestPanel = ui._chest
	await _snap("storage")
	for i in 7:
		box.choose(0,0)
		box.transfer()
	box.choose(0,2)
	await _snap("deposit")
	box.choose(1,1)
	await _snap("withdraw")
	box.turn(0,3)
	await _snap("last")
	box.select_tab(2)
	box._search.text = "铁"
	box._changed("")
	box.choose(0,0)
	box._amount.text = "123456789012345"
	box._validate("")
	await _snap("split")
	box.transfer()
	await _snap("stored")
	box.choose(1,0)
	box._amount.text = "9999999999999999999"
	box._validate("")
	await _snap("excess")
	box._search.clear()
	box.select_tab(0)
	I18n.set_locale("en")
	box.choose(1,2)
	await _snap("storage_en")
	box.close()
	I18n.set_locale("zh_CN")
	await _step(4)
	ui._open_panel(false)
	var filter: LootFilterPanel = ui._filter
	await _snap("rules")
	filter.select_tab(1)
	filter._toggle("skills","moon_hook")
	await _snap("skills")
	filter.select_tab(2)
	filter._toggle("stats","attack_speed")
	filter._mode(1)
	await _snap("stats")
	filter.select_tab(0)
	await _snap("hide")
	filter.cancel()
	await _step(3)
	await _press("toggle_inventory")
	var town := g.place as PlaceMap
	var west := town.place_at(Vector2i(-1,0))
	town.jump_to(west.cell)
	await _step(3)
	p.global_position = _npc_of(west,"Blacksmith").global_position + Vector2(70,50)
	await _step(3)
	g.open_shop("forge")
	await _step(4)
	var shop := main.get_node("ShopUI") as ShopUI
	shop._select_tab(ShopUI.Tab.REROLL)
	await _snap("forge")
	shop._query.text = "猎鹰"
	await _snap("counter")
	await _drop(main)
	main = await _spawn_single()
	main.get_node("Battle").debug_draw = false
	g = _game(main)
	p = g.player
	var room := (g.place as Dungeon).room
	var center := Vector2(600,470)
	p.reset(center)
	var offsets := [Vector2(-310,20),Vector2(201,-51),Vector2(311,50),Vector2(-180,-93)]
	var names := ["training_sword","falcon_ring","iron_scrap","knight_blade"]
	for i in names.size():
		var def := ItemDB.item(names[i])
		var piece := ItemStack.new(def,132) if i == 2 else GearDB.generate(def,rng)
		GroundItem.place(room.world,room.arena,center+offsets[i],piece,true)
	await _step(45)
	await _snap("ground")
	var rules := p.loot_filter.settings()
	rules.hide = true
	p.loot_filter.apply_save(rules)
	await _snap("filtered")
	await _drop(main)
	SaveDB.dir = old_dir
	SaveDB.slot = old_slot
	I18n.set_locale(lang)
	Game.new_class = job
	Game.dev_mode = dev
