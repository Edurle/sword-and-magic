extends "res://tests/harness.gd"
## 普通模式的地图直接查看本职业战利品。用实际地牢、职业与鼠标，核对展示、命中与提示层回收。

func _loot_slot(map: WorldMapUI, id: String) -> ItemSlot:
	for child in map._loot_row.get_children():
		if child is ItemSlot and child.stack != null and child.stack.def != null and child.stack.def.id == id:
			return child
	return null

func _loot_matches(map: WorldMapUI, job: String) -> bool:
	var dungeon := map.selected_dungeon()
	var expected := DropDB.trophies(dungeon.boss, job)
	var gear_count := expected.size()
	for spawn in dungeon.monsters + dungeon.boss_minions + (dungeon.elites if dungeon.elite_rooms > 0 else []):
		for id in DropDB.provisions(spawn.id):
			if not expected.has(id):
				expected.append(id)
	var named := gear_count if gear_count > 0 else expected.size()
	var extra := HuntDB.single(dungeon.id, job)
	if extra != "":
		expected.append(extra)
	var heart := HeartDB.material_for(dungeon.id)
	if heart != "":
		expected.append(heart)
	var ids: Array[String] = []
	var labels: Array[String] = []
	for child in map._loot_row.get_children():
		if child is ItemSlot:
			if child.stack == null or child.stack.def == null or not child.wardrobe_slot or RealmArt.item_icon(child.stack.def) == null:
				return false
			ids.append(child.stack.def.id)
	for label: Label in map._loot_row.find_children("*", "Label", true, false):
		labels.append(label.text)
		var width := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
		if width > label.size.x + 1.0:
			return false
	for i in named:
		if I18n.t(ItemDB.item(expected[i]).display_name) not in labels:
			return false
	var rule := I18n.t("Guaranteed") if gear_count == 1 else I18n.t("One at random")
	if (gear_count > 0 and rule not in labels) or (gear_count == 0 and I18n.t("Boss loot") in labels):
		return false
	var screen := Rect2(0, 0, 1280, 720)
	var bar := map._loot.get_global_rect()
	return ids == expected and map._loot.is_visible_in_tree() and screen.encloses(map._body.get_parent().get_parent().get_global_rect()) \
		and map._body.get_global_rect().encloses(bar) and not map._map.get_global_rect().intersects(bar) \
		and bar.end.x <= map._rewards_line.get_global_rect().position.x and map.enter_button().is_visible_in_tree()

func _test_hunt_map() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	var main := await _spawn()
	var game := _game(main)
	var map := _world_map(main)
	var items: CanvasLayer = main.get_node("ItemUI")
	var dungeons := WorldDB.area("sylvana").dungeons
	game.open_world_map("sylvana")
	await _step(4)
	var piece := _loot_slot(map, "gatebreaker")
	if piece != null:
		await _mouse_move(piece.get_global_rect().get_center())
		await _step(6)
	_check(piece != null and items._tooltip.visible and items._tooltip.scale.x >= 0.84
		and items._tt_desc.text.contains(I18n.t(GearArts.ALTER_HINT)) and items._tt_price.text.contains("18%"),
		"HUNT MAP: first hover shows a readable coat, its two variants and the actual boss chance")
	var axe := _loot_slot(map, "bell_axe")
	if axe != null:
		await _mouse_move(axe.get_global_rect().get_center())
		game.player.inventory.changed.emit()
		await _step(1)
	_check(axe != null and items._tooltip.visible and items._tt_layer.layer > map.layer and items._tt_name.text == ItemDB.item("bell_axe").display_name
		and items._tt_hint.text.contains(MonsterDB.monster("strangler").display_name) and items._comparison.visible and items._tt_price.visible,
		"HUNT MAP: hovering the guaranteed weapon shows its boss, base-stat note and comparison above the map")
	var name_label: Label
	for child in map._loot_row.get_children():
		if child is Label and child.text == ItemDB.item("bell_axe").display_name:
			name_label = child
	if name_label != null:
		await _mouse_move(name_label.get_global_rect().get_center())
	_check(name_label != null and items._tooltip.visible and items._tt_name.text == name_label.text, "HUNT MAP: hovering the name shows the same preview")
	await _mouse_move(map.marker_center(dungeons[0]))
	_check(not items._tooltip.visible and items._tt_layer.layer == 10, "HUNT MAP: leaving releases the borrowed tooltip layer")
	var herb := _loot_slot(map, "ironroot")
	if herb != null:
		await _mouse_move(herb.get_global_rect().get_center())
	_check(herb != null and items._tooltip.visible and items._tt_name.text == ItemDB.item("ironroot").display_name
		and items._tt_hint.text.contains(MonsterDB.monster("sporeling").display_name) and items._tt_hint.text.contains(MonsterDB.monster("spindle_cap").display_name)
		and not items._comparison.visible and not items._tt_price.visible, "HUNT MAP: supplies show all monster sources and no gear comparison")
	await _mouse_click(map.marker_center(dungeons[6]))
	await _step(4)
	_check(map.selected_dungeon() == dungeons[6] and map.enter_button().disabled and _loot_matches(map, "warrioress") and not items._tooltip.visible,
		"HUNT MAP: a locked dungeon still previews both candidate rings and leaves the entry lock intact")
	await _mouse_click(map.back_button().get_global_rect().get_center())
	await _step(3)
	_check(map._overview.is_visible_in_tree() and not map._loot.is_visible_in_tree() and not map.enter_button().is_visible_in_tree(),
		"HUNT MAP: returning to the atlas hides the previous dungeon's loot, redemption and entry")
	await _mouse_click(map.area_center(WorldDB.area("sylvana")))
	await _step(3)
	_check(map.selected_dungeon() == dungeons[6] and map._detail.is_visible_in_tree() and _loot_matches(map, "warrioress"),
		"HUNT MAP: the previous marker and its drops return together")
	for lang: String in ["en", "zh_CN"]:
		I18n.set_locale(lang)
		var ok := true
		for job: String in ["warrioress", "archer", "steamwright", "sorceress"]:
			ok = game.player.set_base_class(job) and ok
			for d in dungeons:
				map._select_dungeon(d)
				await _step(3)
				ok = _loot_matches(map, job) and ok
		_check(ok, "HUNT MAP: all 32 pools match the actual class and boss, unique supplies, uncut labels inside 1280x720 - " + lang)
		for area in WorldDB.areas():
			for d in area.dungeons:
				if area.id == "sylvana":
					continue
				map._select_dungeon(d)
				await _step(3)
				ok = _loot_matches(map, "sorceress") and ok
		_check(ok, "HUNT MAP: supply-only zones include minions and elites and fit the map - " + lang)
	map._select_dungeon(WorldDB.area("ignis").dungeons[0])
	await _step(3)
	_check(_loot_matches(map, "sorceress") and _loot_slot(map, "moon_staff") == null, "HUNT MAP: no stale trophies when only supplies drop")
	var dew := _loot_slot(map, "moon_dew")
	if dew != null:
		await _mouse_move(dew.get_global_rect().get_center())
	_check(dew != null and items._tt_hint.text.contains(I18n.t("Kiln Imp")), "HUNT MAP: a boss minion adds a source absent in ordinary rooms")
	var empty := _make_dungeon("no_hunt", "Test", 1)
	empty.monsters.clear()
	empty.boss_minions.clear()
	empty.elites.clear()
	map._select_dungeon(empty)
	await _step(3)
	_check(not map._loot.is_visible_in_tree() and map._loot_row.get_child_count() == 0 and not map.enter_button().disabled and map._rewards_line.visible,
		"HUNT MAP: legacy dungeons without a target pool or supplies keep the ordinary rewards and entry")
	map._select_dungeon(dungeons[6])
	await _step(3)
	var ring := _loot_slot(map, "orrery_ring")
	if ring != null:
		await _mouse_move(ring.get_global_rect().get_center())
		# 有窗口冷启动时，套装说明先按很窄的行宽排过一次。无头模式有字形缓存，显式复现残留的空白。
		items._tooltip.size.y += 240.0
	await _step(5)
	_check(items._tooltip.size.y <= items._tooltip.get_combined_minimum_size().y + 1.0 and items._tooltip.scale == Vector2.ONE,
		"HUNT MAP: wrapped set tooltip shrinks after layout and fits at native size")
	_check(ring != null and items._tooltip.visible and items._tt_name.text == I18n.t(ItemDB.item("orrery_ring").display_name)
		and items._tt_hint.text.contains(I18n.t(MonsterDB.monster("coilroot").display_name)), "HUNT MAP: translated second candidate has its own tooltip")
	_check(items._tt_extra.visible and items._tt_extra.get_child_count() == 1 and items._tt_extra.get_child(0).text.contains(I18n.t(ItemDB.item("element_shard").display_name)), "HUNT MAP: guaranteed material appears alongside both ring candidates")
	await _press("ui_cancel")
	_check(not map.is_open() and not items._tooltip.visible and items._tt_layer.layer == 10, "HUNT MAP: closing with the mouse over loot releases the tooltip")
	await _drop(main)
	I18n.set_locale("en")
	Game.dev_mode = dev
