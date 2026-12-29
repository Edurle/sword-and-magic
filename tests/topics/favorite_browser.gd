extends "res://tests/harness.gd"
## 收藏的锁随实物，关注按当前角色判定。检查实际鼠标输入、检索结果与丢弃边界。
func _gear(i: int) -> Inventory.Ref:
	return Inventory.Ref.bag("equipment", i)

func _click(c: Control, button := MOUSE_BUTTON_LEFT) -> void:
	await _mouse_click(c.get_global_rect().get_center(), button)
	await _step(2)

func _lock(c: Control) -> void:
	var pos := c.get_global_rect().get_center()
	await _mouse_move(pos)
	var ev := InputEventMouseButton.new()
	ev.position = _to_window(pos)
	ev.global_position = ev.position
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.button_mask = MOUSE_BUTTON_MASK_RIGHT
	ev.pressed = true
	ev.ctrl_pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	await _mouse_up(pos, MOUSE_BUTTON_RIGHT)
	await _step(2)

func _test_favorite_controls() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var player := _game(main).player
	var inv := player.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	var worn := Inventory.Ref.equip("weapon")
	var sword := inv.stack_at(_gear(0))
	var weapon := inv.stack_at(worn)
	var rules := player.loot_filter.settings()
	rules.rarities = ["uncommon"]
	player.loot_filter.apply_save(rules)
	await _press("toggle_inventory")
	await _step(3)
	var view: ItemSlot = ui.slot_view(_gear(0))
	await _mouse_move(view.get_global_rect().get_center())
	_check(ui._tt_favorite.is_visible_in_tree() and ui._tt_favorite.text.contains("Ctrl + right-click") and not view.shows_favorite(),
		"Favorites: discover the shortcut by hovering ordinary equipment")
	await _lock(view)
	_check(sword.favorite and view.shows_favorite() and inv.stack_at(_gear(0)) == sword and inv.stack_at(worn) == weapon and ui.hand() == null,
		"Favorites: Ctrl + right-click in the bag locks the actual item without swapping or picking it up")
	_check(not view.reason.is_empty() and ui._tt_mark.text.contains(view.reason) and ui._tt_favorite.text.contains("unlock") and not ui._tt_hint.text.contains("drop"),
		"Favorites: the lock and the gold mark coexist, with a reason and an unlock hint instead of a drop instruction")
	await _click(view, MOUSE_BUTTON_RIGHT)
	_check(inv.stack_at(worn) == sword and ui.slot_view(worn).shows_favorite() and not view.shows_favorite(),
		"Favorites: a locked sword equips normally and the marker follows it to the doll")
	await _lock(ui.slot_view(worn))
	_check(not sword.favorite and inv.stack_at(worn) == sword and not ui.slot_view(worn).shows_favorite(), "Favorites: unlock equipped gear without taking it off")
	I18n.set_locale("zh_CN")
	await _step(3)
	await _lock(ui.slot_view(worn))
	_check(sword.favorite and ui._tt_favorite.text.contains("右键解锁") and ui._favorite.text == "已收藏" and ui._favorite.tooltip_text.contains("Ctrl"),
		"Favorites: Chinese hover text and the filter button describe the same action")
	await _lock(view)
	_check(weapon.favorite and not ui._socket_panel.visible and ui._tt_hint.text.contains("Shift"), "Favorites: locking white gear keeps the separate socket shortcut")
	var count := inv.quick[0].count
	await _lock(ui._quick_views[0])
	_check(inv.quick[0].count == count and not inv.quick[0].favorite and not ui._tt_favorite.visible, "Favorites: the shortcut never consumes or locks a potion")
	await _click(ui._filter_button)
	view.favorite_requested.emit(view)
	_check(weapon.favorite, "Favorites: a late shortcut cannot change a lock behind an overlay")
	await _press("ui_cancel")
	await _drop(main)
	I18n.set_locale("en")
	Game.dev_mode = dev

func _test_favorite_search() -> void:
	var main := await _spawn()
	var player := _game(main).player
	var inv := player.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	var filter := player.loot_filter
	var rules := filter.settings()
	rules.rarities = ["uncommon"]
	filter.apply_save(rules)
	inv.add(ItemDB.item("training_sword"), 28)
	for i in [0, 28, 30]:
		inv._put(_gear(i), ItemStack.new(ItemDB.item("iron_sword" if i != 28 else "training_sword")))
	inv.set_favorite(_gear(28), true)
	inv.set_favorite(_gear(30), true)
	var index := BagIndex.new()
	_check(index.find(inv,"equipment","",player.class_id,false,null,true) == [28,30]
		and index.find(inv,"equipment","",player.class_id,true,filter,true) == [30]
		and index.find(inv,"equipment","",player.class_id,true,null,true).is_empty(),
		"Favorites: favorite-only needs no loot filter, the intersection does")
	_check(index.find(inv,"equipment","iron_sword",player.class_id,false,filter,true) == [30]
		and index.find(inv,"equipment","iron_sword",player.class_id) == [0,30],
		"Favorites: narrowing the query and then clearing the lock filter cannot poison the full search cache")
	await _press("toggle_inventory")
	await _step(3)
	await _click(ui._favorite)
	_check(ui._matches == [28,30] and ui.slot_view(_gear(28)) == ui._views[0] and ui._views[1].shows_favorite(),
		"Favorites: the filter button exposes sparse real indices on later pages")
	await _click(ui._valuable)
	_check(ui._matches == [30] and ui.slot_view(_gear(30)) == ui._views[0] and not ui._views[1].shows_favorite(),
		"Favorites: marked-only and favorites are independent toggles and reuse clear trailing slots")
	ui._set_query("training_sword")
	_check(ui._matches.is_empty(), "Favorites: typed terms also restrict the intersection")
	ui._set_query("iron_sword")
	await _lock(ui._views[0])
	_check(not inv.stack_at(_gear(30)).favorite and inv.stack_at(_gear(28)).favorite and ui._matches.is_empty() and ui._views[0].stack == null,
		"Favorites: unlocking a filtered result removes only that instance and clears its view")
	await _press("ui_cancel")
	_check(ui.is_open() and not ui._favorite.button_pressed and not ui._valuable.button_pressed and ui._search.text.is_empty() and ui._pages == 2,
		"Favorites: escape first clears all three search constraints")
	await _click(ui._favorite)
	await _click(ui._valuable)
	await _click(ui._tab_buttons[2])
	_check(ui._favorite.disabled and ui._valuable.disabled and not ui._filtering(),
		"Favorites: changing to materials clears and disables both equipment filters")
	await _click(ui._tab_buttons[0])
	_check(not ui._favorite.disabled and not ui._valuable.disabled and not ui._filtering(),
		"Favorites: both filters are available again when the player returns to equipment")
	await _drop(main)

func _test_favorite_drop() -> void:
	var main := await _spawn()
	var player := _game(main).player
	var inv := player.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	var rare := ItemStack.new(ItemDB.item("knight_blade"))
	var ref := _gear(0)
	inv._put(ref, rare)
	inv.changed.emit()
	await _press("toggle_inventory")
	await _step(3)
	var view: ItemSlot = ui.slot_view(ref)
	await _click(view)
	await _mouse_click(OUTSIDE)
	_check(ui.confirm_open(), "Favorites: unlocked rare gear still asks before dropping")
	inv.set_favorite(ref, true)
	_check(not ui.confirm_open() and UiWindow.pinned() == null, "Favorites: locking cancels an older drop prompt and releases its input layer")
	ui._confirm_drop()
	_check(not player.drop_from_inventory(ref) and inv.stack_at(ref) == rare and _ground(player.get_parent()).is_empty(),
		"Favorites: even a direct drop or stale confirmation cannot generate a ground copy")
	await _mouse_drag(view.get_global_rect().get_center(), OUTSIDE)
	_check(not ui.confirm_open() and ui.hand() == null and UiWindow.pinned() == null and inv.stack_at(ref) == rare and ui._hints[1].text.contains("kept"),
		"Favorites: dragging outside keeps the locked item, explains why and leaves no modal")
	var worn := Inventory.Ref.equip("weapon")
	var weapon := inv.stack_at(worn)
	inv.set_favorite(worn, true)
	await _click(ui.slot_view(worn))
	await _mouse_click(OUTSIDE)
	_check(inv.stack_at(worn) == weapon and ui.hand() == null and _ground(player.get_parent()).is_empty(),
		"Favorites: click-to-carry cannot drop a locked worn item either")
	await _mouse_drag(view.get_global_rect().get_center(), ui._views[6].get_global_rect().get_center())
	_check(inv.stack_at(_gear(6)) == rare and rare.favorite and inv.stack_at(ref) == null, "Favorites: locked gear can still be moved inside the bag")
	await _drop(main)
