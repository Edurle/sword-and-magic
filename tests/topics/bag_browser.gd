extends "res://tests/harness.gd"
## 实际背包窗口、原生输入框与跨页交互。每项独立准备数据，不直接重排底层物品。
func _gear(i: int) -> Inventory.Ref:
	return Inventory.Ref.bag("equipment", i)

func _click(c: Control, button := MOUSE_BUTTON_LEFT) -> void:
	await _mouse_click(c.get_global_rect().get_center(), button)
	await _step(2)

func _test_bag_pages() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var inv := _game(main).player.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	inv.add(ItemDB.item("training_sword"), 50)
	await _press("toggle_inventory")
	await _step(4)
	var pool: Array = ui._bag_grid.get_children()
	var saved := inv.to_save()
	_check(pool.size() == 24 and ui._page == 0 and ui._pages == 3 and ui._first.disabled and not ui._last.disabled
		and ui._space.text == "Free on page  0" and ui._index._terms.is_empty(), "Bag: a full first page uses 24 slots without indexing the bag")
	_check(Rect2(0,0,1280,616).encloses(ui._window.get_global_rect()) and ui._window.size.x <= 624
		and ui._window.get_global_rect().encloses(ui._chest_button.get_global_rect()) and not ui._search.get_global_rect().intersects(ui._valuable.get_global_rect()),
		"Bag: search and storage controls fit alongside the portrait and above the hotbar")
	await _click(ui._next)
	_check(ui.slot_view(_gear(0)) == null and ui.slot_view(_gear(24)) == pool[0] and ui._page_label.text == "2 / 3",
		"Bag: next reuses the same view under its new real index")
	await _click(ui._last)
	_check(ui._page == 2 and ui._last.disabled and ui._next.disabled and ui._space.text == "Free on page  18"
		and ui.slot_view(_gear(53)) == pool[5], "Bag: last page reports only its own free cells and stops at the end")
	await _click(ui._prev)
	_check(ui._page == 1, "Bag: previous moves back one page")
	await _click(ui._first)
	_check(ui._page == 0 and ui._prev.disabled and ui._bag_grid.get_children() == pool and inv.to_save() == saved,
		"Bag: first returns to the original controls and never changes inventory")
	var pos := (pool[0] as ItemSlot).get_global_rect().get_center()
	await _mouse_move(pos)
	await _mouse_wheel(pos)
	_check(ui._page == 1 and ui.slot_view(_gear(24)) == pool[0] and not ui._tooltip.visible, "Bag: wheel moves down and clears the previous tooltip")
	await _mouse_wheel(pos, false)
	_check(ui._page == 0 and ui.slot_view(_gear(0)) == pool[0], "Bag: wheel moves up to the first page")
	var material := Inventory.Ref.bag("material",0)
	inv._put(material, ItemStack.new(ItemDB.item("slime_jelly"), ItemStack.MAX_COUNT))
	inv.changed.emit()
	await _click(ui._tab_buttons[2])
	await _mouse_move(pos)
	_check(ui._pages == 1 and ui._bag_grid.get_children() == pool and ui.slot_view(material) == pool[0] and ui.slot_view(_gear(0)) == null,
		"Bag: changing category rebinds all 24 slots and resets paging")
	_check(ItemSlot.compact_count(9999) == "9999" and ItemSlot.compact_count(1500000) == "1.5M" and ItemSlot.compact_count(ItemStack.MAX_COUNT) == "9.2Qi"
		and ui._tt_mark.is_visible_in_tree() and ui._tt_mark.text.contains("9223372036854775807"), "Bag: abbreviated stacks keep exact 64-bit quantities on hover")
	I18n.set_locale("zh_CN")
	await _step(3)
	_check(ItemSlot.compact_count(23000) == "2.3万" and ui._chest_button.text == "共享仓库" and ui._filter_button.text == "掉落筛选",
		"Bag: stack units and both actions follow language changes")
	await _drop(main)
	I18n.set_locale("en")
	Game.dev_mode = dev

func _test_bag_search() -> void:
	var main := await _spawn()
	var game := _game(main)
	var inv := game.player.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	inv.add(ItemDB.item("training_sword"), 50)
	var ring := ItemStack.new(ItemDB.item("falcon_ring"))
	inv._put(_gear(53),ring)
	inv.changed.emit()
	await _press("toggle_inventory")
	await _click(ui._search)
	var count := inv.quick[0].count
	await _press("toggle_inventory")
	await _press("quick_1")
	_check(ui.is_open() and ui._search.has_focus() and inv.quick[0].count == count, "Bag search captures inventory and quick-use shortcuts")
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_I
	key.unicode = 105
	Input.parse_input_event(key)
	await _step(2)
	key.pressed = false
	Input.parse_input_event(key)
	await _step(2)
	_check(ui.is_open() and ui._search.text == "i" and ui._matches.size() > 1, "Bag: ordinary shortcut letters are accepted as search text")
	await _press("ui_cancel")
	_check(ui.is_open() and not ui._search.has_focus() and ui._search.text.is_empty(), "Bag: escape dismisses search before the window")
	ui._set_query("training_sword")
	await _click(ui._last)
	_check(ui._page == 2 and ui._matches.size() == 49 and ui.slot_view(_gear(52)) == ui._views[0] and ui.slot_view(_gear(48)) == null,
		"Bag: filtered paging uses real sparse indices, including the final partial page")
	I18n.set_locale("zh_CN")
	await _click(ui._search)
	ui._search.clear()
	get_viewport().push_text_input(I18n.t(ring.def.display_name))
	await _step(4)
	_check(ui._page == 0 and ui._pages == 1 and ui.slot_view(_gear(53)) == ui._views[0] and ui._views[1].stack == null and ui.slot_view(_gear(0)) == null,
		"Bag: committed Chinese text updates the results immediately and resets page position")
	var saved := inv.to_save()
	await _click(ui._views[1])
	_check(ui.hand() == null and inv.to_save() == saved, "Bag: trailing placeholders in search results cannot pick up hidden items")
	await _click(ui._views[0], MOUSE_BUTTON_RIGHT)
	_check(inv.stack_at(Inventory.Ref.equip("ring")) == ring and ui._matches.is_empty() and ui._views[0].stack == null
		and inv.stack_at(_gear(0)).def.id == "iron_sword", "Bag: equip targets the actual filtered ring and removes the stale search hit immediately")
	ui._set_query("")
	_check(ui.slot_view(_gear(0)) == ui._views[0] and ui._pages == 3, "Bag: clear restores the complete category")
	await _press("ui_cancel")
	_check(not ui.is_open(), "Bag: normal escape is restored when search is clear")
	await _drop(main)
	I18n.set_locale("en")

func _test_bag_drag() -> void:
	var main := await _spawn()
	var inv := _game(main).player.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	inv.add(ItemDB.item("training_sword"), 25)
	var first := inv.stack_at(_gear(0))
	var second := inv.stack_at(_gear(24))
	await _press("toggle_inventory")
	await _step(3)
	var pos: Vector2 = ui.slot_view(_gear(0)).get_global_rect().get_center()
	await _mouse_move(pos)
	await _mouse_down(pos)
	await _mouse_wheel(pos)
	_check(ui._page == 1 and ui.hand() != null and ui.hand().is_same(_gear(0)) and not ui._views[0].held,
		"Bag drag: turning the wheel retains the original source, not the recycled view")
	await _mouse_up(pos)
	await _step(2)
	_check(ui.hand() == null and inv.stack_at(_gear(0)) == second and inv.stack_at(_gear(24)) == first,
		"Bag drag: release on the same physical slot on the next page swaps the correct two instances")
	await _click(ui._views[0])
	await _click(ui._first)
	var saved := inv.to_save()
	ui._on_sort()
	_check(ui._sort.disabled and ui.hand() != null and inv.to_save() == saved, "Bag drag: sorting cannot substitute a held item")
	await _click(ui._views[0])
	_check(ui.hand() == null and inv.stack_at(_gear(0)) == first and inv.stack_at(_gear(24)) == second,
		"Bag drag: click to carry and use page buttons to place")
	await _click(ui._views[0])
	var replacement := ItemStack.new(ItemDB.item("knight_blade"))
	inv._put(_gear(0),replacement)
	inv.changed.emit()
	_check(ui.hand() == null and not ui._held_view.visible and UiWindow.pinned() == null, "Bag drag: replacing the held instance cancels the pending move")
	await _click(ui._views[0])
	await _mouse_click(OUTSIDE)
	_check(ui.confirm_open(), "Bag drag: rare equipment still asks before dropping")
	inv._put(_gear(0), first)
	inv.changed.emit()
	ui._confirm_drop()
	_check(not ui.confirm_open() and inv.stack_at(_gear(0)) == first, "Bag drag: stale confirmation cannot drop a replacement from that cell")
	ui._set_query("training_sword")
	await _click(ui._sort)
	_check(ui._matches.size() == 25 and inv.count_of("training_sword") == 26 and inv.bag.equipment.has(first) and inv.bag.equipment.has(second),
		"Bag: sorting a filtered category preserves the underlying instances and rebuilds matches")
	await _drop(main)

func _test_bag_panels() -> void:
	var main := await _spawn()
	var game := _game(main)
	var inv := game.player.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	await _press("toggle_inventory")
	await _click(ui._chest_button)
	_check(ui._chest.is_visible_in_tree() and UiWindow.pinned() == UiWindow.find("inventory"), "Bag: shared chest opens above the inventory in town")
	ui._on_slot_clicked(ui._views[0], MOUSE_BUTTON_LEFT, false)
	ui._open_panel(false)
	_check(ui.hand() == null and not ui._filter.visible and ui._chest.visible, "Bag: storage blocks queued item and filter clicks")
	await _press("ui_cancel")
	_check(not ui._chest.visible and UiWindow.pinned() == null and ui.is_open(), "Bag: escape returns from shared storage to the bag")
	await _click(ui._filter_button)
	_check(ui._filter.visible and UiWindow.pinned() == UiWindow.find("inventory"), "Bag: the loot filter opens on its own layer")
	ui._filter._draft.rarities = ["uncommon"]
	ui._filter.apply()
	await _step(2)
	var sword := inv.stack_at(_gear(0))
	var reason := game.player.loot_filter.reason(sword,game.player.class_id)
	_check(not ui._filter.visible and UiWindow.pinned() == null and not reason.is_empty() and ui._views[0].reason == reason,
		"Bag: applying the loot filter updates the visible corner markers")
	await _click(ui._valuable)
	_check(ui._valuable.button_pressed and ui._matches.has(0) and ui._matches.size() < 4, "Bag: marked-only mode uses this character's active filter")
	await _mouse_move(ui._views[0].get_global_rect().get_center())
	_check(ui._tt_mark.visible and ui._tt_mark.text.contains(reason), "Bag: hovering a marked item names the matching rule")
	await _press("ui_cancel")
	_check(ui.is_open() and not ui._valuable.button_pressed, "Bag: escape clears a marked-only selection first")
	await _click(ui._chest_button)
	game.open_world_map()
	await _step(3)
	_check(not ui._chest.visible and UiWindow.pinned() == null, "Bag: leaving town access releases the storage overlay")
	await _drop(main)
	main = await _spawn_main()
	ui = main.get_node("ItemUI")
	await _press("toggle_inventory")
	await _click(ui._chest_button)
	_check(ui._chest_button.disabled and not ui._chest.visible, "Bag: shared storage cannot be opened from a dungeon")
	await _click(ui._filter_button)
	_check(ui._filter.visible, "Bag: loot rules remain available in combat zones")
	await _press("toggle_inventory")
	_check(not ui._filter.visible and ui.is_open() and UiWindow.pinned() == null, "Bag: inventory key closes the active filter before the bag")
	await _drop(main)
