extends "res://tests/harness.gd"
## 真正的背包入口和同部位切换。技能与特殊效果按整套试算，翻页只改展示。
func _slot(i: int) -> Inventory.Ref:
	return Inventory.Ref.bag("equipment", i)

func _click(c: Control) -> void:
	await _mouse_click(c.get_global_rect().get_center())
	await _step(2)

func _compare(c: Control) -> void:
	var pos := c.get_global_rect().get_center()
	await _mouse_move(pos)
	var ev := InputEventMouseButton.new()
	ev.position = _to_window(pos)
	ev.global_position = ev.position
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.button_mask = MOUSE_BUTTON_MASK_RIGHT
	ev.pressed = true
	ev.alt_pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	await _mouse_up(pos, MOUSE_BUTTON_RIGHT)
	await _step(2)

func _test_insight_window() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var player := _player(main)
	var inv := player.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	var panel: InsightPanel = ui._insight
	inv.add(ItemDB.item("leather_coat"), 25)
	var blade := ItemStack.new(ItemDB.item("knight_blade"))
	inv._put(_slot(28), blade)
	inv.changed.emit()
	var first := inv.stack_at(_slot(0))
	var equipped := inv.stack_at(Inventory.Ref.equip("weapon"))
	await _press("toggle_inventory")
	await _step(3)
	var view: ItemSlot = ui.slot_view(_slot(0))
	await _mouse_move(view.get_global_rect().get_center())
	_check(ui._tt_insight.is_visible_in_tree() and ui._tt_insight.text.contains("Alt") and ui._comparison.visible, "Insight: the bag keeps its compact comparison and advertises the detail shortcut")
	var before := inv.to_save()
	await _compare(view)
	_check(panel.is_visible_in_tree() and ui._panel_open() and not ui._tooltip.visible and UiWindow.pinned() == UiWindow.find("inventory"),
		"Insight: Alt + right-click opens only the comparison and pins its input layer")
	_check(panel._piece == first and panel._current == equipped and panel._items == [first, blade] and panel._result == GearInsight.compare(player, first),
		"Insight: exact instance compared against the worn weapon, with only same-slot candidates across bag pages")
	_check(InsightPanel.LEFT.size() == 6 and InsightPanel.LEFT.find("basic") == 5 and panel._stat_title("basic") == "Basic attack · first hit"
		and panel._result.get("after", {}).get("basic", 0) > panel._result.get("before", {}).get("basic", 0),
		"Insight: the sixth offense row compares the actual first basic hit, separate from attack power")
	_check(panel._card.get_viewport_rect().encloses(panel._card.get_global_rect()) and panel._tabs[0].button_pressed,
		"Insight: the complete comparison card fits and opens on full stats")
	ui._open_rules()
	ui._open_panel(false)
	ui._on_slot_clicked(view, MOUSE_BUTTON_LEFT, false)
	view.favorite_requested.emit(view)
	_check(ui.hand() == null and not ui._organize.visible and not ui._filter.visible and not first.favorite, "Insight: stale clicks behind the comparison cannot pick gear, lock it or open another overlay")
	await _click(panel._next)
	_check(panel._piece == blade and panel._result == GearInsight.compare(player, blade) and not panel._result.get("eligible",true) and not panel._result.get("notes",[]).is_empty(),
		"Insight: an over-level next candidate still projects its values, with a warning")
	await _click(panel._next)
	_check(panel._piece == first, "Insight: next wraps to the first weapon")
	await _click(panel._prev)
	_check(panel._piece == blade and inv.to_save() == before and inv.stack_at(Inventory.Ref.equip("weapon")) == equipped,
		"Insight: previous wraps back without touching inventory or the equipped instance")
	I18n.set_locale("zh_CN")
	await _step(2)
	_check(panel._tabs[0].text == "全身属性" and panel._result == GearInsight.compare(player, blade) and ui._rules.text == "规则", "Insight: translated labels and notes update in place")
	await _press("ui_cancel")
	_check(not panel.visible and ui.is_open() and UiWindow.pinned() == null, "Insight: escape unpins the inventory and returns to it")
	ui._set_query("knight_blade")
	await _compare(ui._views[0])
	_check(panel._piece == blade and panel._items == [first, blade], "Insight: filtered gear maps to its real item without restricting same-slot alternatives")
	inv.transfer(_slot(28),_slot(36))
	_check(panel.visible and panel._piece == blade, "Insight: a move keeps the selected instance")
	inv._put(_slot(36), ItemStack.new(blade.def))
	inv.changed.emit()
	_check(not panel.visible and UiWindow.pinned() == null, "Insight: replacing that instance with another copy closes the panel")
	await _drop(main)
	I18n.set_locale("en")
	Game.dev_mode = dev

func _test_insight_pages() -> void:
	var main := await _spawn()
	var player := _player(main)
	var inv := player.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	var panel: InsightPanel = ui._insight
	for skill in SkillDB.skills():
		if skill.type == SkillDef.Type.ATTACK and skill.open_to(player.class_id):
			player.skills.grant(skill.id)
	await _press("toggle_inventory")
	await _step(3)
	await _compare(ui._views[0])
	await _click(panel._tabs[1])
	var skills: Array = panel._result.get("skills", [])
	_check(panel._tab == 1 and skills.size() > InsightPanel.PAGE and panel._pages == ceili(float(skills.size()) / InsightPanel.PAGE)
		and panel._less.disabled and panel._more.visible, "Insight: changed skills are paged in order of impact")
	await _click(panel._more)
	_check(panel._page == 1 and not panel._less.disabled and panel._result.get("skills",[]) == skills, "Insight: paging leaves the projection intact")
	panel.turn(900)
	_check(panel._page == panel._pages - 1 and panel._more.disabled, "Insight: skill paging stops at the last page")
	await _click(panel._tabs[2])
	_check(panel._tab == 2 and panel._page == 0 and panel._tabs[2].button_pressed, "Insight: effects start on their own first page")
	var rows: Array[String] = []
	for i in 14:
		rows.append("Grant " + str(i))
	var pages := panel._effect_pages(rows)
	_check(pages.size() == 2 and pages[0].size() == 12 and pages[1].size() == 2 and pages[1][1].text == "Grant 13", "Insight: long effect lists include the final line without truncation")
	var long_text := "Long effect description with bonuses. ".repeat(5).strip_edges()
	var wrapped := panel._effect_pages([long_text])
	var combined := PackedStringArray()
	if not wrapped.is_empty():
		for row in wrapped[0]:
			combined.append(row.text)
	_check(combined.size() > 1 and " ".join(combined) == long_text, "Insight: individual effects wrap without losing words")
	_check(panel._number(5.25,true) == "5.25%" and panel._number(-3.25,true,true) == "-3.25 pp" and panel._number(6,false,true) == "+6"
		and panel._number(0,false,true) == "—" and panel._tint(0) == WardrobeTrim.MUTED, "Insight: percentages and deltas distinguish points, increases and unchanged values")
	await _click(panel._back)
	_check(not panel.visible and ui.is_open(), "Insight: close returns to the bag")
	var ring := ItemStack.new(ItemDB.item("fervor_ring"))
	inv._put(_slot(2), ring)
	inv._put(Inventory.Ref.equip("ring"), null)
	inv.changed.emit()
	await _compare(ui.slot_view(_slot(2)))
	_check(panel.visible and panel._current == null and panel._piece == ring and panel._prev.disabled and panel._next.disabled, "Insight: a lone item in an empty slot compares with no fake current piece")
	await _press("toggle_inventory")
	_check(not panel.visible and ui.is_open(), "Insight: inventory key closes the detail layer first")
	await _drop(main)

func _test_insight_access() -> void:
	var main := await _spawn()
	var ui: CanvasLayer = main.get_node("ItemUI")
	await _press("toggle_inventory")
	await _step(3)
	var rules: Button = ui._rules
	_check(rules.is_visible_in_tree() and not rules.disabled and not rules.get_global_rect().intersects(ui._sort.get_global_rect()) and ui._window.get_global_rect().encloses(rules.get_global_rect()),
		"Bag rules: automatic rules have their own button separate from manual sort")
	await _click(ui._views[0])
	ui._open_rules()
	ui._open_insight(ui._views[0])
	_check(rules.disabled and not ui._organize.visible and not ui._insight.visible, "Bag rules: carrying an item blocks rules and comparison windows")
	await _click(ui._views[0])
	await _click(rules)
	_check(ui._organize.is_visible_in_tree() and UiWindow.pinned() == UiWindow.find("inventory"), "Bag rules: the real button opens the pinned organizer")
	ui._open_insight(ui._views[0])
	_check(not ui._insight.visible, "Bag rules: Alt + right-click cannot enter another layer behind the organizer")
	await _press("ui_cancel")
	_check(not ui._organize.visible and ui.is_open() and UiWindow.pinned() == null, "Bag rules: escape first returns to the inventory")
	await _click(rules)
	ui.toggle_window()
	_check(not ui._organize.visible and not ui.is_open() and UiWindow.pinned() == null, "Bag rules: closing the bag clears the overlay")
	await _drop(main)
