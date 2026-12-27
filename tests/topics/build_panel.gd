extends "res://tests/harness.gd"
## 背包流派。用实物验两个部位的交换与失败不变性，再从默认界面走悬停、按下、切页和关闭。

func _atomic_pair() -> void:
	var inv := Inventory.new()
	inv.level = 6
	var path := {"support": "fault_focus", "ring": "fault_ring"}
	var focus := ItemStack.new(ItemDB.item("fault_focus"))
	focus.plus = 4
	focus.affixes.append({"id": "vigor", "value": 14, "locked": true})
	var saved := focus.to_save()
	inv.add_stack(focus)
	var original := inv.to_save()
	_check(not inv.equip_build(path) and inv.to_save() == original, "BUILD PANEL: a missing second piece never equips the first")
	# 真实戒指不掉耐久。只在这份背包里放一件会损坏的同名戒指，验证坏件、等级和多件时的顺序。
	var def := ItemDef.new()
	def.type = ItemDef.Type.EQUIPMENT
	def.id = "fault_ring"
	def.slot = "ring"
	def.durability = 10
	def.level = 7
	var ring := ItemStack.new(def)
	inv.add_stack(ring)
	original = inv.to_save()
	_check(not inv.equip_build(path) and inv.to_save() == original, "BUILD PANEL: one high-level piece blocks the entire swap")
	def.level = 2
	ring.durability = 0
	original = inv.to_save()
	_check(not inv.equip_build(path) and inv.to_save() == original, "BUILD PANEL: one broken piece blocks the entire swap")
	var good := ItemStack.new(ItemDB.item("fault_ring"))
	var old_focus := ItemStack.new(ItemDB.item("scout_badge"))
	var old_ring := ItemStack.new(ItemDB.item("copper_ring"))
	inv.equipped.support = old_focus
	inv.equipped.ring = old_ring
	inv.add_stack(good)
	inv.add(ItemDB.item("iron_sword"), inv.open_rows * Inventory.TAB_GRID.x)
	var events: Array[bool] = []
	var capture := func() -> void:
		events.append(inv.equipped.get("support") == focus and inv.equipped.get("ring") == good)
	inv.changed.connect(capture)
	var swapped := inv.equip_build(path)
	inv.changed.disconnect(capture)
	_check(swapped and events == [true] and inv.bag.equipment[0] == old_focus and inv.bag.equipment[1] == ring and inv.bag.equipment[2] == old_ring
		and focus.to_save() == saved, "BUILD PANEL: one completed signal in a full bag, exact instances and affixes kept, broken copy skipped")
	inv.bag.equipment[0] = ItemStack.new(ItemDB.item("fault_focus"))
	original = inv.to_save()
	_check(not inv.equip_build(path) and inv.to_save() == original and inv.equipped.get("support") == focus,
		"BUILD PANEL: reselecting preserves worn gear even with a duplicate in the bag")

func _texts(panel: Control) -> String:
	var lines: PackedStringArray = []
	for label: Label in panel.find_children("*", "Label", true, false):
		lines.append(label.text)
	return "\n".join(lines)

func _test_build_panel() -> void:
	_atomic_pair()
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	var main := await _spawn()
	var player := _player(main)
	var inv := player.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	var panel: BuildPanel = ui._builds
	var paths := BuildDB.paths(player.class_id)
	if paths.size() != 4:
		_check(false, "BUILD PANEL: four paths in the class")
		await _drop(main)
		Game.dev_mode = dev
		return
	await _press("toggle_inventory")
	await _step(3)
	var rect: Rect2 = ui._window.get_global_rect()
	inv.add(ItemDB.item("inkwell_ring"))
	_check(not panel.visible and ui._hints[0].is_visible_in_tree(), "BUILD PANEL: no noise for characters without their own gear")
	inv.add(ItemDB.item(paths[0].support))
	await _step(4)
	var first := panel.button(0)
	if first == null:
		_check(false, "BUILD PANEL: first path available to inspect")
		await _drop(main)
		Game.dev_mode = dev
		return
	var point := first.get_global_rect().get_center()
	await _mouse_move(point)
	await _step(3)
	var info := _texts(panel.tip)
	_check(panel.is_visible_in_tree() and panel.get_child_count() == 4 and first.disabled and panel.tip.visible and rect == ui._window.get_global_rect()
		and info.contains("Missing") and info.contains(WorldDB.dungeon("elder_canopy").display_name) and info.contains("Requires Lv.")
		and not panel.tip.get_global_rect().intersects(rect), "BUILD PANEL: partial set previews the guaranteed source and level without moving or covering the bag")
	inv.add(ItemDB.item(paths[0].ring))
	var before := inv.to_save()
	await _mouse_click(point)
	_check(first.disabled and before == inv.to_save() and not _texts(panel.tip).contains("Missing")
		and _texts(panel.tip).contains(I18n.t(WorldDB.dungeon("thunder_ruins").display_name))
		and _texts(panel.tip).contains(I18n.t(WorldDB.dungeon("poison_marsh").display_name)), "BUILD PANEL: low level cannot equip the completed set")
	player.level = 6
	await _step(3)
	var weapon: ItemStack = inv.equipped.weapon
	await _mouse_click(point)
	await _step(3)
	_check(first.button_pressed and BuildDB.current(inv, player.class_id) == paths[0] and inv.equipped.weapon == weapon
		and _texts(panel.tip).contains("Active build"), "BUILD PANEL: one click equips the pair and updates the active preview")
	inv.add(ItemDB.item(paths[1].support))
	inv.add(ItemDB.item(paths[1].ring))
	var mixed := panel.button(2)
	var mix_point := mixed.get_global_rect().get_center()
	var hand_pos: Vector2 = ui.slot_view(Inventory.Ref.bag("equipment", 0)).get_global_rect().get_center()
	before = inv.to_save()
	await _mouse_click(hand_pos)
	await _mouse_click(mix_point)
	_check(ui.hand() != null and inv.to_save() == before, "BUILD PANEL: held item survives a rejected switch")
	await _mouse_click(hand_pos)
	var guarded := true
	for state in [Entity.State.ATTACK, Entity.State.DEAD, Entity.State.HURT]:
		player.state = state
		mixed.pressed.emit()
		guarded = guarded and inv.to_save() == before
	player.state = Entity.State.IDLE
	await _step(3)
	_check(guarded and not mixed.disabled, "BUILD PANEL: a late attack, death or incapacitation cancels switching and recovers when idle")
	await _mouse_click(mix_point)
	await _step(3)
	var worn: ItemSlot = ui.slot_view(Inventory.Ref.equip("ring"))
	await _mouse_move(worn.get_global_rect().get_center())
	_check(mixed.button_pressed and not first.button_pressed and BuildDB.current(inv, player.class_id) == paths[2] and not panel.tip.visible
		and ui._tooltip.visible and _texts(ui._tt_set).contains(I18n.t(paths[2].name)), "BUILD PANEL: switching to a hybrid also updates the worn ring tooltip")
	inv.expand_rows(1)
	for lang: String in ["en", "zh_CN"]:
		I18n.set_locale(lang)
		var valid := true
		for job: String in ["warrioress", "archer", "steamwright", "sorceress"]:
			player.set_base_class(job)
			var choices := BuildDB.paths(job)
			for choice in choices:
				for id: String in [choice.support, choice.ring]:
					if inv.build_piece(id) == null:
						inv.add(ItemDB.item(id))
			await _step(3)
			for i in choices.size():
				var path := choices[i]
				var b := panel.button(i)
				await _mouse_move(b.get_global_rect().get_center())
				await _step(3)
				var tip := _texts(panel.tip)
				valid = valid and not b.disabled and b.text == I18n.t(path.name) and panel.tip.visible and rect.encloses(b.get_global_rect()) \
					and tip.contains(I18n.t("Hit in order within 5s to refund half the first cooldown.")) and (lang == "en" or b.text != path.name) \
					and Rect2(0, 0, 1280, 616).encloses(panel.tip.get_global_rect()) and not rect.intersects(panel.tip.get_global_rect())
				for j in path.moves.size():
					var move: Dictionary = path.moves[j]
					var title := "%d  ·  %s" % [j + 1, I18n.t(SkillDB.skill(move.skill).display_name)]
					valid = valid and tip.contains(title) and tip.contains(I18n.t(move.desc))
		_check(valid, "BUILD PANEL: all sixteen previews show both moves in the backpack layout - " + lang)
	await _mouse_click(ui._tab_buttons[1].get_global_rect().get_center())
	_check(not panel.visible and not panel.tip.visible and ui._hints[0].is_visible_in_tree(), "BUILD PANEL: supplies restore the original controls")
	await _mouse_click(ui._tab_buttons[0].get_global_rect().get_center())
	await _step(3)
	await _mouse_move(panel.button(1).get_global_rect().get_center())
	ui.hide_tooltip()
	var hidden_for_menu := not panel.tip.visible
	await _mouse_move(panel.button(0).get_global_rect().get_center())
	var restored := panel.tip.visible
	await _press("toggle_inventory")
	_check(hidden_for_menu and restored and not panel.tip.visible and not ui.is_open(), "BUILD PANEL: the menu and closing the inventory both dismiss the preview")
	await _drop(main)
	I18n.set_locale("en")
	Game.dev_mode = dev
