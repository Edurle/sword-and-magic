extends "res://tests/harness.gd"
## 转换页的蓝紫装工坊。真实 Shift + 左键与普通左键、方案身份校验和窗口生命周期。
func _piece(id: String) -> ItemStack:
	var rng := RandomNumberGenerator.new()
	rng.seed = 213
	return GearDB.generate(ItemDB.item(id), rng)

func _stock(inv: Inventory) -> void:
	inv.add_gold(5000)
	inv.add(ItemDB.item("iron_scrap"), 60)
	inv.add(ItemDB.item("element_shard"), 60)
	inv.add(ItemDB.item("soul_essence"), 10)

func _counter(main: Node2D) -> ShopUI:
	var game := _game(main)
	var town := game.place as PlaceMap
	town.jump_to(Vector2i.LEFT)
	game.player.global_position = _npc_of(town.current, "Blacksmith").global_position + Vector2(70, 50)
	await _step(5)
	game.open_shop("forge")
	await _step(3)
	var shop: ShopUI = main.get_node("ShopUI")
	await _mouse_click(shop.tab_button(ShopUI.Tab.REROLL).get_global_rect().get_center())
	await _mouse_move(OUTSIDE)
	await _step(3)
	return shop

func _row(shop: ShopUI, piece: ItemStack) -> ShopUI.GoodsRow:
	for i in shop.row_count():
		if shop.row(i).stack == piece:
			return shop.row(i)
	return null

func _shift(shop: ShopUI, piece: ItemStack) -> void:
	var row := _row(shop, piece)
	if row == null:
		return   # 穿透卖掉装备等错误由调用方断言，避免缺行时再触发脚本报错
	shop._scroll.ensure_control_visible(row)
	await _step(2)
	await _mouse_click(row.get_global_rect().get_center(), MOUSE_BUTTON_LEFT, true)
	await _step(2)

func _test_affix_counter() -> void:
	var dev := Game.dev_mode
	var locale := I18n.current()
	Game.dev_mode = false
	I18n.set_locale("zh_CN")
	var main := await _spawn()
	var inv := _game(main).player.inventory
	var items: CanvasLayer = main.get_node("ItemUI")
	var blue := _piece("iron_sword")
	var purple := _piece("falcon_ring")
	inv._put(Inventory.Ref.equip("weapon"), blue)
	inv._put(Inventory.Ref.bag("equipment", 0), purple)
	_stock(inv)
	var shop := await _counter(main)
	var panel := shop._affix_panel
	var before := inv.to_save()
	_check(shop.tabs().size() == 8 and shop._summary.text.contains("Shift + 左键加工蓝装或紫装")
		and _row(shop, blue).offer.marker == "编织 / 精炼" and _row(shop, purple).offer.marker == "提炼 / 移植",
		"Affix counter shows both crafting routes and their shortcut in the existing reroll tab")
	await _mouse_move(_row(shop, blue).get_global_rect().get_center())
	_check(items._tt_hint.text.contains("Shift + 左键 · 编织 / 精炼"), "Worn blue gear names both actions in its tooltip")
	await _shift(shop, blue)
	_check(panel.is_visible_in_tree() and panel._piece == blue and panel._job == _game(main).player.class_id
		and not items._tooltip.visible and shop.reroll_piece() == null and inv.to_save() == before,
		"Shift-click passes the equipped instance and class to the workshop without rolling or charging")
	_check(UiWindow.pinned() == UiWindow.find("shop") and panel.get_parent() == shop and panel.get_index() > shop.window().get_index(),
		"The affix workshop is pinned above the smith")
	panel.select_line(0)
	panel.select_choice(0)
	await _mouse_click(panel._apply.get_global_rect().get_center())
	_check(not panel._locked.is_empty() and before == inv.to_save(), "One click previews the selected weave without committing")
	await _press("ui_cancel")
	_check(panel.visible and panel._locked.is_empty() and before == inv.to_save(), "Escape backs out of the pending weave first")
	await _press("ui_cancel")
	_check(not panel.visible and UiWindow.pinned() == null and shop.is_open() and shop.tab() == ShopUI.Tab.REROLL,
		"Second escape releases the modal and returns to the original tab")
	await _mouse_click(_row(shop, blue).get_global_rect().get_center())
	await _step(3)
	await _mouse_click(shop.row(1).get_global_rect().get_center())
	_check(shop.reroll_piece() != null and blue.locked_affixes() == 1 and not panel.visible,
		"Ordinary left click and the lock control are unchanged")
	await _mouse_click(shop.row(0).get_global_rect().get_center())
	await _mouse_move(OUTSIDE)
	I18n.set_locale("en")
	await _step(5)
	_check(shop._summary.text.contains("Shift + click") and shop.window().size.x <= CounterTrim.WIDTH + 1
		and _row(shop, blue).offer.marker == "Weave / Refine" and _row(shop, purple).offer.marker == "Extract / Transfer",
		"English shortcuts keep the counter within its normal width")
	await _mouse_move(_row(shop, purple).get_global_rect().get_center())
	_check(items._tt_hint.text.contains("Shift + click: Extract / Transfer"), "Purple bag gear has its own English tooltip")
	await _shift(shop, purple)
	_check(panel.visible and panel._piece == purple and not panel.protected_piece, "A purple bag item opens the same workshop")
	await _mouse_click(panel._back.get_global_rect().get_center())
	_check(not panel.visible and UiWindow.pinned() == null and shop.is_open(), "The back button releases only the workshop")
	await _drop(main)
	I18n.set_locale(locale)
	Game.dev_mode = dev

func _test_affix_counter_guard() -> void:
	var main := await _spawn()
	var game := _game(main)
	var inv := game.player.inventory
	var items: CanvasLayer = main.get_node("ItemUI")
	var ref := Inventory.Ref.bag("equipment", 0)
	var blue := _piece("iron_sword")
	var blank := ItemStack.new(blue.def)
	inv._put(ref, blank)
	var shop := await _counter(main)
	var panel := shop._affix_panel
	var saved := inv.to_save()
	await _shift(shop, blank)
	_check(not panel.visible and shop.reroll_piece() == null and inv.to_save() == saved and shop.status_text() == "Choose blue or purple gear with affixes.",
		"Unrolled pieces cannot enter crafting or reroll by mistake")
	inv._put(ref, blue)
	inv.changed.emit()
	var other := _piece("iron_sword")
	inv._put(ref, other)
	shop._on_row_clicked(_row(shop, blue), true)
	_check(not panel.visible and shop.reroll_piece() == null, "Stale row cannot select another item of the same name")
	inv.changed.emit()
	await _step(3)
	await _press("toggle_inventory")
	await _mouse_click(items.slot_view(ref).get_global_rect().get_center())
	shop._on_row_clicked(_row(shop, other), true)
	_check(items.hand() != null and not panel.visible and UiWindow.pinned() == UiWindow.find("inventory"), "Holding an item prevents queued affix clicks taking control")
	await _press("toggle_inventory")
	await _shift(shop, other)
	saved = inv.to_save()
	shop._on_row_hover(_row(shop, other), true)
	shop._on_row_clicked(_row(shop, other), false)
	shop._select_tab(ShopUI.Tab.SELL)
	_check(panel.visible and not items._tooltip.visible and shop.tab() == ShopUI.Tab.REROLL
		and shop.reroll_piece() == null and inv.to_save() == saved, "Queued hover, selection and tab changes cannot pass through crafting")
	_check(not shop.sell_held(ref, shop.window().get_global_rect().get_center()) and inv.stack_at(ref) == other,
		"Dragging onto the covered shop cannot sell the selected piece")
	inv.take(ref)
	_check(not panel.visible and UiWindow.pinned() == null and shop.is_open(), "Removing the selected piece closes the workshop")
	inv._put(ref, other)
	inv.changed.emit()
	await _step(3)
	await _shift(shop, other)
	_check(panel.visible and game.open_shop("general_store") and not panel.visible and UiWindow.pinned() == null,
		"Changing merchant clears the affix workshop")
	game.close_shop()
	shop = await _counter(main)
	await _shift(shop, other)
	_check(panel.visible and game.open_world_map() and not panel.visible and not shop.is_open() and UiWindow.pinned() == null,
		"World map releases the smith and affix workshop together")
	await _drop(main)

func _test_affix_counter_kits() -> void:
	var main := await _spawn()
	var game := _game(main)
	var kits := game.player.kits
	var inv := game.player.inventory
	var ring := _piece("falcon_ring")
	var spare := _piece("falcon_ring")
	var worn := Inventory.Ref.equip("ring")
	var bag := Inventory.Ref.bag("equipment", 0)
	inv._put(worn, ring)
	_stock(inv)
	_check(kits.record(game, 5) and not ring.uid.is_empty(), "The sixth battle kit records the original purple ring")
	inv._put(worn, spare)
	inv._put(bag, ring)
	inv.changed.emit()
	var shop := await _counter(main)
	var panel := shop._affix_panel
	var before := inv.to_save()
	await _shift(shop, spare)
	_check(panel.visible and not panel.protected_piece and spare.uid.is_empty() and inv.to_save() == before,
		"An identical unrecorded copy stays unprotected and browsing does not allocate a UID")
	_check(kits.record(game, 0) and panel.protected_piece, "Recording this item updates protection inside an open workshop")
	_check(kits.erase(game, 0) and not panel.protected_piece and kits.record(game, 0), "A second UID for the same item name must not inherit protection")
	await _press("toggle_inventory")
	_check(not panel.visible and shop.is_open() and UiWindow.pinned() == null, "The inventory key dismisses the workshop first")
	await _shift(shop, ring)
	panel.select_mode(0)   # 提炼页默认定位机制词条，不一定是第一行
	_check(panel._piece == ring and panel.protected_piece and panel._apply.disabled, "A stored original remains protected in the bag despite the second equipped ring")
	_check(kits.erase(game, 0) and panel.protected_piece, "Deleting a different kit cannot free the stored original")
	_check(kits.erase(game, 5) and panel.visible and not panel.protected_piece and not panel._apply.disabled,
		"Removing the last kit reference enables extraction without reopening")
	var wallet := inv.gold
	for i in 2:
		await _mouse_click(panel._apply.get_global_rect().get_center())
	_check(panel.visible and not panel._receipt.is_empty() and inv.etchings.size() == 1 and inv.gold == wallet - 450
		and inv.stack_at(bag) == null and inv.stack_at(worn) == spare and _row(shop, ring) == null,
		"Confirmed extraction updates the counter without hiding the receipt or consuming a matching spare")
	await _mouse_click(panel._back.get_global_rect().get_center())
	_check(not panel.visible and shop.is_open() and UiWindow.pinned() == null, "Leaving an extraction receipt returns to the refreshed list")
	await _drop(main)
