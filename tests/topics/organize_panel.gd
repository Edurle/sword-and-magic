extends "res://tests/harness.gd"
## 真实编辑控件和整批执行走角色的 GearOrganizer。每项测试独立存档，避免写入其它角色的仓库。
var _dir := ""
var _slot := ""

func _begin(tag: String) -> Node2D:
	_dir = SaveDB.dir
	_slot = SaveDB.slot
	SaveDB.dir = _dir.path_join("organizer_ui_"+tag)
	SaveDB.slot = "1"
	for key: String in [SharedChest.TX,SharedChest.FILE,SharedChest.BOX_NEXT,SharedChest.HERO_NEXT]:
		var path := SaveDB.dir.path_join(key)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	var main := await _spawn()
	var inv := _player(main).inventory
	for ref in inv.equipment_refs(true):
		inv._put(ref,null)
	inv.changed.emit()
	return main

func _end(main: Node2D) -> void:
	await _drop(main)
	SaveDB.dir = _dir
	SaveDB.slot = _slot

func _panel(main: Node2D) -> OrganizePanel:
	var layer := CanvasLayer.new()
	layer.layer = 100
	main.add_child(layer)
	var ui := OrganizePanel.new()
	layer.add_child(ui)
	ui.open(_game(main))
	return ui

func _put(inv: Inventory, i: int, id := "iron_sword") -> ItemStack:
	var piece := ItemStack.new(ItemDB.item(id))
	inv._put(Inventory.Ref.bag("equipment",i),piece)
	return piece

func _test_organize_editor() -> void:
	var main := await _begin("editor")
	var p := _player(main)
	var sample := _put(p.inventory,0)
	var ui := _panel(main)
	await _step(2)
	_check(ui.visible and ui._templates[0].visible and not ui._form.visible and not ui._draft.pickup and not ui._draft.returning,
		"ORGANIZE: initial view offers shortcuts but starts without automation")
	await _mouse_click(ui._add.get_global_rect().get_center())
	await _step(2)
	_check(ui._form.visible and ui._selected == 0 and ui._try.disabled and ui._save.disabled,
		"ORGANIZE: real Add button opens the editor but a blank rule cannot run")
	if ui._selected < 0:
		await _end(main)
		return
	ui._title.text = "Weapon"
	ui._title.text_changed.emit("Weapon")
	ui._query.text = "iron sword"
	ui._query.text_changed.emit("iron sword")
	ui.choose("rarity")
	ui._pick(ui._choices.find("uncommon"))
	ui.choose("slot")
	ui._pick(ui._choices.find("weapon"))
	ui.choose("quality")
	ui._cycle(1)
	ui._pick(ui._choices.find(90)-OrganizePanel.OPTIONS)
	ui.choose("holes")
	ui._pick(4)
	ui._flags[0].pressed.emit()
	ui._flags[1].pressed.emit()
	ui._actions[1].pressed.emit()
	var row := ui._current()
	_check(row.name == "Weapon" and row.query == "iron sword" and row.rarity == "uncommon" and row.slot == "weapon"
		and row.quality == 90 and row.holes == 4 and row.watched and row.favorite and row.action == "lock" and not ui._save.disabled,
		"ORGANIZE: text, paged thresholds, watch and favorite conditions edit the same rule")
	ui.choose("slot")
	ui.cancel()
	_check(ui.visible and not ui._dialog.visible and ui._current().slot == "weapon","ORGANIZE: cancel inside the picker keeps the selected constraint")
	ui.add_rule()
	ui.set_field("name"," weapon ")
	ui.set_field("slot","weapon")
	_check(ui._try.disabled and ui._save.disabled,"ORGANIZE: normalized duplicate names disable both actions")
	ui.set_field("name","Reserve")
	ui._enable.pressed.emit()
	ui.shift(-1)
	_check(ui._selected == 0 and ui._draft.rules[0].name == "Reserve" and not ui._draft.rules[0].enabled
		and ui._draft.rules[1] == row,"ORGANIZE: moving a disabled rule preserves its data and selection")
	ui.remove_rule()
	_check(ui._draft.rules.size() == 1 and ui._current() == row and ui._up.disabled and ui._down.disabled,
		"ORGANIZE: deleting one rule leaves the adjacent rule intact")
	ui.set_field("query","")
	ui.set_field("holes",0)
	ui.set_field("quality",0)
	ui.set_field("favorite",false)
	ui.set_field("watched",false)
	ui._auto[0].pressed.emit()
	ui._auto[1].pressed.emit()
	_check(p.organizer.to_save().is_empty() and not sample.favorite,"ORGANIZE: all controls edit a private draft")
	ui.save_rules()
	var saved := p.organizer.settings()
	_check(saved.pickup and saved.returning and saved.rules.size() == 1 and saved.rules[0].action == "lock"
		and not sample.favorite and ui._save.disabled,"ORGANIZE: saving both automatic switches does not process the current inventory")
	for i in GearOrganizer.MAX_RULES:
		ui.add_rule()
		ui.set_field("slot","weapon")
	_check(ui._draft.rules.size() == GearOrganizer.MAX_RULES and ui._page == 3 and ui._next.disabled and ui._add.disabled,
		"ORGANIZE: list stops at its configured limit and follows the new row across pages")
	ui.page(-1)
	_check(ui._selected == 12 and ui._page == 2 and not ui._next.disabled,"ORGANIZE: paging selects the visible range")
	ui.cancel()
	ui.open(_game(main))
	_check(ui._draft == saved and ui._selected == 0,"ORGANIZE: closing discards edits made after the last save")
	await _end(main)

func _test_organize_preview() -> void:
	var main := await _begin("preview")
	var p := _player(main)
	var inv := p.inventory
	for i in 11:
		_put(inv,i)
	var first: ItemStack = inv.bag.equipment[0]
	first.favorite = true
	var white := _put(inv,11,"training_sword")
	var ui := _panel(main)
	ui._start(0)
	ui.set_field("name","Keep")
	ui.add_rule()
	ui.set_field("name","Iron")
	ui.set_field("rarity","uncommon")
	ui.set_field("action","lock")
	ui.preview()
	_check(ui._plan.get("kept") == 1 and ui._plan.get("locked") == 10 and ui._plan.rows[0].piece == first and ui._plan.rows[0].rule == "Keep"
		and ui._plan.rows.size() == 11 and not inv.bag.equipment[1].favorite,"ORGANIZE: first match wins and preview does not lock any gear")
	if ui._plan.is_empty():
		await _end(main)
		return
	ui.page(1)
	_check(ui._page == 1 and ui._later.disabled and not ui._earlier.disabled,"ORGANIZE: all preview rows remain reachable")
	ui.cancel()
	ui.shift(-1)
	ui.preview()
	_check(ui._plan.skipped == 1 and ui._plan.rows[0].action == "skip" and not ui._plan.rows[0].detail.is_empty()
		and ui._plan.rows[0].rule == "Iron","ORGANIZE: a protected first match is explained instead of falling through")
	inv.set_favorite(Inventory.Ref.bag("equipment",2),true)
	ui.sync()
	_check(ui._stale and ui._run.text == I18n.t("Refresh preview"),"ORGANIZE: an inventory change invalidates a visible preview")
	ui.execute()
	_check(not ui._done and not ui._stale and ui._plan.locked == 9 and not inv.bag.equipment[1].favorite,
		"ORGANIZE: refreshing a stale preview cannot silently apply it")
	ui.execute()
	_check(ui._done and inv.bag.equipment[1].favorite and inv.bag.equipment[10].favorite and not white.favorite
		and p.organizer.to_save().is_empty(),"ORGANIZE: one explicit run processes all pages without saving the draft")
	ui.execute()
	_check(not ui.visible,"ORGANIZE: the receipt closes instead of running twice")
	await _end(main)

func _test_organize_town() -> void:
	var main := await _begin("town")
	var game := _game(main)
	var inv := game.player.inventory
	var box := SharedChest.new()
	var opened := box.load_for(game)
	var target := box.add_tab("Workshop",1) if opened else ""
	var blue := _put(inv,0)
	var white := _put(inv,1,"training_sword")
	white.favorite = true
	var ui := _panel(main)
	ui.add_rule()
	ui.set_field("slot","weapon")
	ui.set_field("action","store")
	ui.choose("target")
	ui._pick(ui._choices.find(target))
	_check(target != "" and ui._current().target == target and ui._values[4].text.contains("Workshop"),
		"ORGANIZE: the destination is chosen by stable tab key and displayed by name")
	ui.save_rules()
	ui.preview()
	_check(ui._plan.get("stored") == 1 and ui._plan.skipped == 1 and ui._plan.rows[0].detail == "Workshop"
		and not ui._plan.rows[1].detail.is_empty() and inv.bag.equipment[0] == blue,"ORGANIZE: named destination and protected favorites are visible before any transfer")
	ui.execute()
	var read := SharedChest.new()
	var loaded := read.load_for(game)
	_check(ui._done and loaded and read.inventory.count_of("iron_sword") == 1 and read.tabs.of(Inventory.Ref.bag("equipment",0)) == target
		and inv.bag.equipment[0] == null and inv.bag.equipment[1] == white,"ORGANIZE: confirm in town sends just the unprotected match to the named tab")
	ui.close()
	read.remove_tab(target)
	ui.open(game)
	_check(ui._values[4].text.contains(I18n.t("Target tab unavailable")),"ORGANIZE: deleted tabs do not silently fall back to unfiled")
	ui.close()
	await game.enter_dungeon(_test_dungeon_def(),DungeonLayout.from_cells(SINGLE,START,START))
	await _step(2)
	ui.open(game)
	_check(ui._targets.is_empty() and ui._actions[2].disabled and ui._values[4].disabled,"ORGANIZE: no vault picker outside town")
	ui.set_field("action","lock")
	ui.set_field("action","store")
	white.favorite = false
	ui.preview()
	ui.execute()
	_check(ui._plan.get("locked") == 1 and ui._run.disabled and not white.favorite and not ui._done,
		"ORGANIZE: outside town a non-storage draft can be previewed but never executed")
	await _end(main)
