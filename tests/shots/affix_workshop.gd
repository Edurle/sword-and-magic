extends "res://tests/capture_base.gd"
## 在真实铁匠铺展示固定合法样件，走完追加、精炼、提炼和跨部位移植。
func _sample(id: String, attrs: Dictionary) -> ItemStack:
	var piece := ItemStack.new(ItemDB.item(id))
	piece.quality = 103
	for key: String in attrs:
		var entry := GearDB.affix_entry(key)
		var span := GearDB.roll_range(entry,piece.def)
		piece.affixes.append({"id":key,"value":clampi(attrs[key],span.x,span.y),"locked":false})
	return piece

func _blue() -> ItemStack:
	var blue := _sample("iron_sword",{"windsteel":7,"blue_heartwood":0,"blue_rhythm":6})
	blue.affixes[0].locked = true
	return blue

func _donor() -> ItemStack:
	return _sample("knight_blade",{"pact_split":68,"art_crit":45,"sword_dance":4})

func _ring() -> ItemStack:
	return _sample("falcon_ring",{"surge_chain":88,"glint":2})

func _fund(inv: Inventory) -> void:
	inv.add_gold(9600)
	inv.add(ItemDB.item("iron_scrap"),80)
	inv.add(ItemDB.item("element_shard"),60)
	inv.add(ItemDB.item("soul_essence"),8)

func _case(inv: Inventory) -> void:
	for pair: Array in [["art_sweep",2],["surge_chain",83],["art_edge",2],["pact_life",27],["art_crit",39]]:
		inv.etchings.append({"item":"knight_blade","id":pair[0],"value":pair[1]})

func _snap(id: String) -> void:
	await _mouse_move(Vector2(1220,641))
	await _step(6)
	await _shot("213_"+id)

func _capture_affix_workshop() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	Game.new_class = "warrioress"
	I18n.set_locale("zh_CN")
	seed(213)
	var main := await _spawn(true)
	var g := _game(main)
	var p := g.player
	var inv := p.inventory
	main.get_node("Battle").debug_draw = false
	_fund(inv)
	var ring := _ring()
	var source := _donor()
	var blue := _blue()
	inv.add_stack(blue)
	inv.add_stack(source)
	inv.add_stack(ring)
	await _step(190)
	var town := g.place as PlaceMap
	var west := town.place_at(Vector2i(-1,0))
	town.jump_to(west.cell)
	await _step(3)
	p.global_position = _npc_of(west,"Blacksmith").global_position + Vector2(70,50)
	await _step(3)
	g.open_shop("forge")
	await _step(4)
	var shop := main.get_node("ShopUI") as ShopUI
	var panel := shop._affix_panel
	shop._select_tab(ShopUI.Tab.REROLL)
	await _step(6)
	var row := shop.row(_shop_row_of(shop,"iron_sword"))
	await _mouse_move(row.get_global_rect().get_center())
	await _step(7)
	await _shot("213_counter")
	shop._on_row_clicked(row,true)
	await _snap("weave")
	panel.select_line(0)
	await _snap("locked")
	panel.select_line(3)
	panel.page(1)
	await _snap("append")
	panel.apply()
	await _snap("weave_review")
	panel.apply()
	panel.apply()
	panel.select_line(4)
	var gold := inv.gold
	inv.gold = 80
	panel.sync()
	await _snap("short")
	inv.gold = gold
	panel.sync()
	panel.apply()
	panel.apply()
	panel.apply()
	panel.select_mode(1)
	panel.select_line(1)
	panel.adjust(0)
	panel.adjust(-1)
	await _snap("refine")
	I18n.set_locale("en")
	panel.sync()
	await _snap("refine_en")
	I18n.set_locale("zh_CN")
	panel.apply()
	panel.apply()
	await _snap("refined")
	panel.close()
	await _step(6)
	shop._on_row_clicked(shop.row(_shop_row_of(shop,"knight_blade")),true)
	await _snap("empty")
	panel.select_mode(0)
	await _snap("extract")
	panel.apply()
	await _snap("destroy")
	panel.apply()
	await _snap("stored")
	panel.cancel()
	await _step(6)
	_case(inv)
	shop._on_row_clicked(shop.row(_shop_row_of(shop,"falcon_ring")),true)
	panel.select_line(1)
	await _snap("transfer")
	panel.select_choice(1)
	await _snap("mismatch")
	panel.select_choice(2)
	await _snap("conflict")
	panel.page(1)
	panel.select_choice(1)
	await _snap("skill")
	I18n.set_locale("en")
	panel.sync()
	await _snap("transfer_en")
	I18n.set_locale("zh_CN")
	panel.select_line(1)
	panel.apply()
	await _snap("review")
	panel.apply()
	await _snap("complete")
	if ring.affixes[1].id != "pact_split" or inv.etchings.size() != 5 or blue.affixes.size() != 5:
		push_error("Workshop capture did not complete both paths")
	await _drop(main)
	I18n.set_locale(lang)
	Game.new_class = job
	Game.dev_mode = dev
