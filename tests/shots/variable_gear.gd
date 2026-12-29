extends "res://tests/capture_base.gd"
## 固定种子，保留实际生成的两件铁剑和一件五词条传说，避免手写词条与规则不一致。
func _capture_variable_gear() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	Game.new_class = "warrioress"
	I18n.set_locale("zh_CN")
	seed(204)
	var main := await _spawn(true)
	var game := _game(main)
	var p := game.player
	var inv := p.inventory
	var items := main.get_node("ItemUI") as CanvasLayer
	var shop := main.get_node("ShopUI") as ShopUI
	var ui := main.get_node("WorldMapUI") as WorldMapUI
	main.get_node("Battle").debug_draw = false
	inv.add_gold(5200)
	inv.add(ItemDB.item("element_shard"), 48)
	await _step(184)
	var town := game.place as PlaceMap
	var forge := town.place_at(Vector2i(-1, 0))
	town.jump_to(forge.cell)
	await _step(135)
	var smith := _npc_of(forge, "Blacksmith")
	p.global_position = smith.global_position + Vector2(60,45)
	p.facing = -1
	await _step(6)
	game.open_shop("forge")
	await _step(6)
	await _mouse_move(shop.row(0).get_global_rect().get_center())
	await _step(5)
	await _shot("204_shop")
	shop._select_tab(ShopUI.Tab.REROLL)
	await _snap("blanks")
	_choose(shop,inv.stack_at(_ref_of(inv, "iron_sword")))
	await _snap("first")
	seed(821)
	shop._reroll_clicked(1)
	await _snap("opened")
	shop.close()
	await _step(6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 204
	var fast := _example("iron_sword",rng,2,true)
	var plain := _example("iron_sword",rng,1,false)
	var long := _example("moonlit_sabre",rng,5,false)
	for piece in [fast, plain, long]:
		inv.add_stack(piece)
	await _press("toggle_inventory")
	await _step(6)
	await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())
	await _step(5)
	for ref in inv.equipment_refs(true):
		var s := inv.stack_at(ref)
		if s in [fast,plain,long]:
			await _mouse_move(_slot_center(items,ref))
			await _step(6)
			await _shot("204_fast" if s == fast else "204_plain" if s == plain else "204_legend")
	await _press("toggle_inventory")
	await _step(5)
	game.open_shop("forge")
	await _step(5)
	shop._select_tab(ShopUI.Tab.REROLL)
	await _snap("list")
	_choose(shop,long)
	shop._reroll_clicked(1)
	shop._reroll_clicked(3)
	await _snap("locked")
	seed(1204)
	shop._reroll_clicked(6)
	await _snap("changed")
	I18n.set_locale("en")
	await _snap("english")
	I18n.set_locale("zh_CN")
	shop.close()
	await _step(6)
	game.open_world_map()
	await _step(5)
	ui._open_catalog("iron_sword")
	var c := ui._catalog
	c._tab(1)
	await _snap("catalog")
	c._notes.scroll_to_line(11)
	await _snap("pool")
	ui.close()
	await _drop(main)
	Game.dev_mode = dev
	Game.new_class = job
	I18n.set_locale(lang)

func _example(id: String, rng: RandomNumberGenerator, count: int, speed: bool) -> ItemStack:
	for i in 3000:
		var stack := GearDB.generate(ItemDB.item(id), rng)
		if stack.affixes.size() == count and (not speed or stack.affix_stats().get("attack_speed") == 10 and stack.quality >= 101):
			return stack
	push_error("Missing roll for " + id)
	return null

func _choose(shop: ShopUI, stack: ItemStack) -> void:
	for i in shop.row_count():
		if shop.row(i).stack == stack:
			shop._reroll_clicked(i)
			return
	push_error("Gear is not in the forge")

func _snap(id: String) -> void:
	await _mouse_move(Vector2(1220,664))
	await _step(6)
	await _shot("204_"+id)
