extends "res://tests/harness.gd"
## 装备说明只依赖当前物品，单件就能生效，换件不碰另一个部位或快捷栏。
func _test_build_panel() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	var main := await _spawn()
	var p := _player(main)
	var inv := p.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	await _press("toggle_inventory")
	await _step(3)
	var rect: Rect2 = ui._window.get_global_rect()
	var before: Array = ui._window.find_children("*", "Button", true, false)
	p.level = 8
	inv.expand_rows(2)
	GearMoveDB.ensure_loaded()
	var ids := GearMoveDB._moves.keys() + ["war_echo", "hunt_guard", "steam_echo", "moon_guard"]
	for id: String in ["fault_focus", "fervor_ring", "fault_ring"]:
		inv.add(ItemDB.item(id))
	await _step(4)
	_check(ui._hints[0].is_visible_in_tree() and rect == ui._window.get_global_rect() and before == ui._window.find_children("*", "Button", true, false), "GEAR UI: acquiring items adds no preset controls and keeps hints visible")
	for lang: String in ["en", "zh_CN"]:
		I18n.set_locale(lang)
		for id: String in ids:
			var item := ItemDB.item(id)
			var temporary := _ref_of(inv, id) == null
			if temporary:
				inv.add(item)
			p.set_base_class(item.attune)
			await _step(2)
			var ref := _ref_of(inv, id)
			if ref == null:
				_check(false, "GEAR UI: missing " + id)
				continue
			await _mouse_move(ui.slot_view(ref).get_global_rect().get_center())
			await _step(4)
			var info: String = ui._tt_desc.text
			var moves := GearMoveDB.moves(id)
			var valid := info.contains(I18n.t(GearArts.STONE_HINT if moves.is_empty() else GearArts.ALTER_HINT))
			for m in moves:
				valid = valid and (lang == "en" or I18n.t(m.desc) != m.desc) and info.contains(I18n.t(m.desc)) and info.contains(I18n.t(SkillDB.skill(m.skill).display_name))
			var tip: Rect2 = ui._tooltip.get_global_rect()
			_check(valid and ui._tooltip.visible and Rect2(0, 0, 1280, 720).encloses(tip), "GEAR UI: single item tooltip " + id + " " + lang + " " + str(tip))
			if temporary:
				await _mouse_move(Vector2(5, 5))
				inv.take(ref)
	p.set_base_class("warrioress")
	var weapon: ItemStack = inv.equipped.weapon
	for id: String in ["fault_focus", "fervor_ring", "fault_ring"]:
		var ref := _ref_of(inv, id)
		await _mouse_click(ui.slot_view(ref).get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
		await _step(3)
		var slot := ItemDB.item(id).slot
		var worn: ItemStack = inv.equipped.get(slot)
		_check(worn != null and worn.def.id == id and inv.equipped.weapon == weapon and inv.equipped.support.def.id == "fault_focus" and p.arts._moves.size() == (2 if slot == "support" else 4), "GEAR UI: equip independently " + id)
	await _mouse_click(ui._tab_buttons[1].get_global_rect().get_center())
	_check(ui._hints[0].is_visible_in_tree(), "GEAR UI: supplies keep regular controls")
	await _press("toggle_inventory")
	_check(not ui._tooltip.visible and not ui.is_open(), "GEAR UI: closing bag dismisses tooltip")
	await _drop(main)
	I18n.set_locale("en")
	Game.dev_mode = dev
