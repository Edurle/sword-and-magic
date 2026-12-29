extends "res://tests/harness.gd"
## 铁匠铺强化页的白装入口。真实鼠标覆盖普通强化、逐层返回、切店和装备替换。
func _smith(main: Node2D) -> ShopUI:
	var game := _game(main)
	var town := game.place as PlaceMap
	town.jump_to(Vector2i.LEFT)
	game.player.global_position = _npc_of(town.current, "Blacksmith").global_position + Vector2(70, 50)
	await _step(5)
	game.open_shop("forge")
	await _step(3)
	var shop: ShopUI = main.get_node("ShopUI")
	await _mouse_click(shop.tab_button(ShopUI.Tab.ENHANCE).get_global_rect().get_center())
	await _step(3)
	return shop

func _center(shop: ShopUI, index := 0) -> Vector2:
	shop._scroll.ensure_control_visible(shop.row(index))
	await _step(2)
	return shop.row(index).get_global_rect().get_center()

func _open_base(shop: ShopUI, index := 0) -> void:
	await _mouse_click(await _center(shop, index), MOUSE_BUTTON_LEFT, true)
	await _step(2)

func _test_smith_entry() -> void:
	var dev := Game.dev_mode
	var language := I18n.current()
	Game.dev_mode = false
	I18n.set_locale("zh_CN")
	var main := await _spawn()
	var inv := _game(main).player.inventory
	var items: CanvasLayer = main.get_node("ItemUI")
	var piece := inv.stack_at(Inventory.Ref.equip("weapon"))
	piece.quality = 98
	inv.add(ItemDB.item("iron_scrap"), 2)
	var shop := await _smith(main)
	var panel := shop._socket_panel
	var start := inv.to_save()
	var first := await _center(shop)
	await _mouse_move(first)
	_check(shop.tabs().size() == 8 and shop.row(0).offer.description.contains("Shift + 左键 · 底材加工")
		and items._tt_hint.text.contains("Shift + 左键 · 底材加工"), "Smith lists the shortcut on common gear and its tooltip within eight tabs")
	await _open_base(shop)
	_check(panel._forge.is_visible_in_tree() and panel._piece == piece and not panel._card.visible
		and not items._tooltip.visible and inv.to_save() == start, "Shift-click opens the worn piece directly without a purchase or lingering tooltip")
	_check(UiWindow.pinned() == UiWindow.find("shop") and UiWindow.top() == UiWindow.find("shop")
		and panel.get_parent() == shop and panel.get_index() > shop.window().get_index(), "The smith owns the topmost workshop above the counter")
	await _mouse_click(panel._forge._apply.get_global_rect().get_center())
	_check(not panel._forge._locked.is_empty() and inv.to_save() == start, "The first click reviews the quote without spending")
	await _press("ui_cancel")
	_check(panel._forge.is_visible_in_tree() and panel._forge._locked.is_empty() and inv.to_save() == start, "Escape first cancels the quote only")
	await _press("ui_cancel")
	_check(panel._card.is_visible_in_tree() and not panel._forge.visible and UiWindow.pinned() == UiWindow.find("shop"), "Escape returns to sockets without exposing the counter")
	await _press("ui_cancel")
	_check(not panel.visible and UiWindow.pinned() == null and shop.is_open() and shop.tab() == ShopUI.Tab.ENHANCE
		and inv.to_save() == start, "A third escape returns to reinforcement without payment")
	await _mouse_click(first)
	_check(piece.plus == 1 and inv.gold < start.gold and piece.quality == 98 and not panel.visible, "Plain click still reinforces the same gear")
	await _press("ui_cancel")
	_check(not shop.is_open(), "Normal shop escape is restored after leaving the workshop")
	await _drop(main)
	I18n.set_locale(language)
	Game.dev_mode = dev

func _test_smith_guard() -> void:
	var main := await _spawn()
	var inv := _game(main).player.inventory
	var shop := await _smith(main)
	var panel := shop._socket_panel
	var items: CanvasLayer = main.get_node("ItemUI")
	var bag := Inventory.Ref.bag("equipment", 0)
	var index := shop._targets.find_custom(func(ref: Inventory.Ref) -> bool: return ref.key() == bag.key())
	var saved := inv.to_save()
	await _open_base(shop, index)
	_check(not panel.visible and inv.to_save() == saved and shop.status_text() == "Select common gear with sockets.", "Shift-click never reinforces an ineligible piece")
	var piece := ItemStack.new(ItemDB.item("training_sword"))
	inv._put(bag, ItemStack.new(piece.def))
	inv.changed.emit()
	await _step(3)
	inv._put(bag, piece)
	shop._on_row_clicked(shop.row(index), true)
	_check(not panel.visible and piece.plus == 0, "A stale row does not open the replacement in its slot")
	inv.changed.emit()
	await _step(3)
	await _press("toggle_inventory")
	await _mouse_click(items.slot_view(bag).get_global_rect().get_center())
	await _open_base(shop, index)
	shop._on_row_clicked(shop.row(index), true)   # 持物遮罩拦下鼠标后，迟到的行回调也不能抢走输入
	_check(items.hand() != null and not panel.visible and UiWindow.pinned() == UiWindow.find("inventory"), "Holding an item keeps the bag in charge of the pointer")
	await _press("toggle_inventory")
	await _mouse_move(OUTSIDE)
	await _mouse_move(await _center(shop, index))
	_check(items._tt_hint.text.contains("Shift + click: Base workshop"), "English bag gear tooltip names the workshop action")
	await _open_base(shop, index)
	_check(panel._forge.is_visible_in_tree() and panel._piece == piece and panel._ref.key() == bag.key(), "Shift-click targets the bag copy rather than the matching equipped item")
	saved = inv.to_save()
	await _mouse_click(shop.tab_button(ShopUI.Tab.BUY).get_global_rect().get_center())
	shop._select_tab(ShopUI.Tab.SELL)
	shop._on_row_clicked(shop.row(index), false)
	shop._on_row_hover(shop.row(index), true)
	_check(shop.tab() == ShopUI.Tab.ENHANCE and not items._tooltip.visible and saved == inv.to_save(), "Mouse and queued shop events cannot switch tabs, reinforce or show a tooltip behind the modal")
	_check(not shop.sell_held(bag, shop.window().get_global_rect().get_center()) and inv.stack_at(bag) == piece, "A late drag release cannot sell the active workshop target")
	await _press("toggle_inventory")
	_check(panel._card.is_visible_in_tree() and not items._window.visible and shop.is_open(), "The bag key backs out one level instead of opening another window")
	await _drop(main)

func _test_smith_cleanup() -> void:
	var main := await _spawn()
	var game := _game(main)
	var inv := game.player.inventory
	var shop := await _smith(main)
	var panel := shop._socket_panel
	var weapon := Inventory.Ref.equip("weapon")
	var piece := inv.stack_at(weapon)
	piece.quality = 98
	inv.add(ItemDB.item("iron_scrap"), 2)
	await _open_base(shop)
	inv.add_gold(10)
	_check(panel._forge.is_visible_in_tree() and panel._piece == inv.stack_at(weapon), "A wallet refresh keeps the same workshop open")
	var wallet := inv.gold
	for i in 2:
		await _mouse_click(panel._forge._apply.get_global_rect().get_center())
	_check(shop.row(0).stack == piece and piece.quality == 99 and piece.plus == 0 and inv.gold == wallet - 50
		and inv.count_of("iron_scrap") == 0 and panel._forge.is_visible_in_tree(), "One confirmed polish updates the same counter piece and consumes only its quote")
	var removed := inv.take(weapon)
	_check(not panel.visible and panel._piece == null and UiWindow.pinned() == null and shop.is_open(), "Taking the active item closes its workshop immediately")
	inv._put(weapon, removed)
	inv.changed.emit()
	await _step(3)
	await _open_base(shop)
	_check(panel.visible and game.open_shop("general_store") and not panel.visible and UiWindow.pinned() == null, "Replacing the shop clears its workshop")
	game.close_shop()
	shop = await _smith(main)
	await _open_base(shop)
	_check(panel.visible and game.open_world_map() and not shop.is_open() and not panel.visible
		and panel._forge._piece == null and UiWindow.pinned() == null, "World map transition releases both the smith and its selected target")
	await _drop(main)
