extends "res://tests/harness.gd"
## 实物与模板共用同一提示框。连续查看同名装备时不能把上一件的底材、词条带给下一件。

func _texts(box: Node) -> String:
	var lines: PackedStringArray = []
	for child in box.get_children():
		if child is Label:
			lines.append(child.text)
	return "\n".join(lines)

func _test_variable_tooltip() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var items: CanvasLayer = main.get_node("ItemUI")
	var sword := ItemDB.item("iron_sword")
	var low := ItemStack.new(sword)
	low.quality = 90
	low.affixes = [{"id": "blue_footing", "value": 1}]
	var high := ItemStack.new(sword)
	high.quality = 110
	high.plus = 2
	high.affixes = [{"id": "blue_footing", "value": 3}]
	items.show_item_tooltip(sword, "", "", low)
	var low_stats := _texts(items._tt_stats)
	var low_tint: Color = items._tt_affix.get_child(0).get_theme_color("font_color")
	items.show_item_tooltip(sword, "", "", high, PackedStringArray(), true)
	var caption := GearDB.affix_caption(high.affixes[0], sword)
	_check(low_stats.contains("+20  [20–24]") and _texts(items._tt_stats).contains("+24  [20–24]") \
		and items._tt_kind.text.contains("110%") and items._tt_name.text == "+2 " + GearDB.rolled_name(high), "same-id items refresh base ranges, quality and the reinforced rolled title")
	_check(_texts(items._tt_affix) == caption and caption.contains(GearDB.affix_line_text(high.affixes[0])) \
		and low_tint == UiKit.AFFIX and items._tt_affix.get_child(0).get_theme_color("font_color") == UiKit.KEY \
		and items._comparison.visible, "only a perfect affix is gold and the real item remains comparable")
	items.show_item_tooltip(sword, "", "", ItemStack.new(sword))
	_check(_texts(items._tt_stats).contains("+22") and not _texts(items._tt_stats).contains("[") \
		and not items._tt_kind.text.contains("%") and not items._tt_affix.visible, "a legacy copy reverts to its unscaled base without inherited affixes or quality")
	await _drop(main)
	Game.dev_mode = dev

func _test_variable_counter() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var shop: ShopUI = main.get_node("ShopUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	var inv := _player(main).inventory
	shop.open("forge")
	var before := inv.to_save()
	shop._on_row_hover(shop.row(0), true)
	var preview := _texts(items._tt_extra)
	_check(preview.contains("90–110%") and preview.contains("3–5 sockets") and preview.contains("on purchase") \
		and items._comparison.visible and not items._tt_affix.visible and before == inv.to_save(), "stock shows purchase ranges and compares base stats without a free roll")
	var ref := _ref_of(inv, "iron_sword")
	var piece := inv.stack_at(ref)
	piece.quality = 106
	piece.affixes = [{"id": "blue_footing", "value": 2}]
	inv.sell("forge", ref)
	shop._select_tab(ShopUI.Tab.BUYBACK)
	var floor_item := GroundItem.new()
	floor_item.stack = piece
	var rolled := GearDB.rolled_name(piece)
	_check(rolled != I18n.t(piece.def.display_name) and shop.row(0).name_text() == rolled and floor_item.caption().name == rolled, "modifier names agree on the floor and at the shop")
	floor_item.free()
	shop._on_row_hover(shop.row(0), true)
	_check(items._tt_kind.text.contains("106%") and _texts(items._tt_affix) == GearDB.affix_caption(piece.affixes[0], piece.def) \
		and not _texts(items._tt_extra).contains("on purchase") and items._comparison.visible, "buyback uses the sold instance and does not promise another roll")
	await _drop(main)
	Game.dev_mode = dev

func _test_variable_reroll() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var shop: ShopUI = main.get_node("ShopUI")
	var inv := _player(main).inventory
	inv.add_gold(2000)
	inv.add(ItemDB.item("element_shard"), 12)
	inv.add(ItemDB.item("moonlit_sabre"))
	var blade := inv.stack_at(_ref_of(inv, "moonlit_sabre"))
	blade.quality = 102
	blade.affixes = [{"id": "keen", "value": 3, "locked": true}, {"id": "mana", "value": 11}, \
		{"id": "vigor", "value": 12}, {"id": "might", "value": 4}, {"id": "wisdom", "value": 3}]
	shop.open("forge")
	shop._select_tab(ShopUI.Tab.REROLL)
	shop._reroll_clicked(0)
	await _step(5)
	_check(shop.row_count() == 7 and shop.row(0).stack == blade and shop.row(0).note.contains("102%") \
		and shop.row(1).name_text() == GearDB.affix_caption(blade.affixes[0], blade.def) and shop.row(1).name_tint == UiKit.KEY \
		and shop.row(1).right_text() == "Unlock" and shop._scroll.get_global_rect().encloses(shop.row(6).get_global_rect()), "five lines, locked perfect roll and action fit together at the forge")
	shop._reroll_clicked(0)
	var first := inv.stack_at(_ref_of(inv, "iron_sword"))
	for i in shop.row_count():
		if shop.row(i).stack == first:
			shop._reroll_clicked(i)
			break
	var cost := GearDB.affix_reroll_cost(first.def)
	var gold := inv.gold
	_check(shop.row_count() == 2 and shop.row(0).note.contains("90–110%") and shop.row(1).label == "Roll first affixes" \
		and shop.hint_text().contains("may lower") and shop.row(1).note == shop.hint_text() and shop.row(1).note_bad \
		and not shop.row(1).too_dear and first.quality == 0, "blank item shows ranges and risk before its paid first roll")
	if shop.row_count() == 2:
		shop._reroll_clicked(1)
	_check(inv.gold == gold - int(cost.gold) and first.quality > 0 and not first.affixes.is_empty() \
		and shop.row_count() == first.affixes.size() + 2 and shop.row(0).stack == first, "first roll spends one fee and opens the same piece for normal rerolls")
	await _drop(main)
	Game.dev_mode = dev
