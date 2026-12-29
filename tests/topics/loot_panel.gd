extends "res://tests/harness.gd"
## 完整的拾取、重试、回城自动整理与战利品页面走查。所有共享箱使用独立目录。
var _dir := ""
var _slot := ""
var _dev := false

func _begin(tag: String) -> Node2D:
	_dir = SaveDB.dir
	_slot = SaveDB.slot
	_dev = Game.dev_mode
	SaveDB.dir = _dir.path_join("haul_"+tag)
	SaveDB.slot = "1"
	for key: String in [SharedChest.TX,SharedChest.FILE,SharedChest.BOX_NEXT,SharedChest.HERO_NEXT]:
		var path := SaveDB.dir.path_join(key)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	Game.dev_mode = false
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
	Game.dev_mode = _dev

func _enter(g: Game) -> void:
	await g.enter_dungeon(WorldDB.dungeon("forest_trail"),DungeonLayout.from_cells(CROSS,START,BOSS),WorldDB.difficulty(0))
	await _step(3)

func _take(g: Game, item: ItemStack, dropped := true) -> void:
	var r := (g.place as Dungeon).room
	g.player._store_drop(GroundItem.place(r.world,r.arena,g.player.global_position,item,dropped))

func _click(b: Control) -> void:
	await _mouse_click(b.get_global_rect().get_center())
	await _step(3)

func _town_report(g: Game) -> RunLog:
	var run := RunLog.new(WorldDB.dungeon("forest_trail"),WorldDB.difficulty(0),g.player.level)
	run.finish()
	g._last_clear = run
	return run

func _put(g: Game, id: String, at: int) -> ItemStack:
	var item := ItemStack.new(ItemDB.item(id))
	g.player.inventory._put(Inventory.Ref.bag("equipment",at),item)
	g.loot_report().remember_gear(item)
	return item

func _test_haul_run() -> void:
	var main := await _begin("run")
	var g := _game(main)
	var ui: CanvasLayer = main.get_node("ItemUI")
	var clear := main.get_node("ClearUI") as ClearUI
	await _enter(g)
	var log := g.run
	var a := ItemStack.new(ItemDB.item("training_sword"))
	var b := ItemStack.new(a.def)
	_take(g,a)
	_take(g,ItemStack.new(a.def),false)
	_take(g,ItemStack.new(ItemDB.item("iron_scrap")))
	ui.open_loot()
	_check(not ui._loot.visible and g.loot_report() == null and log.gear == [a],"HAUL: only equipment from true drops enters an unfinished run, before the clear the report stays closed")
	log.remember_gear(a)
	_check(log.gear.size() == 1 and log.loot_count(a.def.id) == 1,"HAUL: one object is tracked once and manual discards add no loot")
	await _clear_boss_room(main)
	_check(log.finished() and clear.is_open() and clear._appraise.visible and g.loot_report() == log,"HAUL: actual boss clear exposes the current report")
	_take(g,b)
	_check(log.gear == [a,b] and log.loot_count(a.def.id) == 2 and clear._appraise.text.contains("2"),"HAUL: same-name late pickup keeps both instances and updates total")
	clear._on_pick_all()
	_check(g.boss_spoils().is_empty() and log.gear.size() >= 2,"HAUL: collect all brings in the remaining visible drops")
	await _step(5)
	await _click(clear._appraise)
	var panel: LootPanel = ui._loot
	_check(panel.visible and g.player.reviewing_loot and not ui.is_open() and UiWindow.pinned() == UiWindow.find("inventory"),"HAUL: open appraisal directly over clear without opening bag")
	_check(panel.visible and not panel._home.disabled and panel._actions[1].disabled and panel._actions[2].disabled,"HAUL: ready to return, no in-dungeon storage or destruction")
	await _press("reset")
	_check(g.run == log and panel.visible,"HAUL: retry hotkey cannot discard an open selection")
	await _press("ui_cancel")
	_check(not panel.visible and not g.player.reviewing_loot and clear.is_open() and UiWindow.pinned() == null,"HAUL: cancel restores the clear and releases the inventory")
	g.enter_town()
	await _settle(main)
	_check(g.run == null and g.loot_report() == log,"HAUL: town keeps the finished receipt but stops the run counter")
	await _enter(g)
	_check(g.loot_report() == null and g.run != log and g.run.gear.is_empty(),"HAUL: another adventure cannot claim gear from the previous one")
	g.enter_town()
	await _settle(main)
	_check(g.loot_report() == null,"HAUL: abandoning an unfinished dungeon produces no receipt")
	await _end(main)

func _test_haul_return() -> void:
	var main := await _begin("return")
	var g := _game(main)
	var ui: CanvasLayer = main.get_node("ItemUI")
	var panel: LootPanel = ui._loot
	var rule := GearOrganizer.blank()
	rule.name = "Stash"
	rule.rarity = "common"
	rule.action = "store"
	_check(g.player.organizer.save_rules(g,{"rules":[rule],"pickup":false,"returning":true}),"HAUL: automatic return is enabled for commons")
	await _enter(g)
	var fresh := ItemStack.new(ItemDB.item("training_sword"))
	_take(g,fresh)
	g.run.finish()
	var log := g.run
	ui.open_loot()
	panel.choose("lock")
	_check(panel.visible and panel._picks.has(fresh) and panel._home.disabled and not fresh.favorite,"HAUL: unconfirmed favorites stay local and block quick return")
	panel.choose("lock")
	_check(panel._picks.is_empty() and not panel._home.disabled,"HAUL: second selection unmarks the piece")
	panel._go_home()
	await _settle(main)
	_check(g.place is PlaceMap and panel.visible and panel.report == log and not fresh in g.player.inventory.bag.equipment,"HAUL: return opens after the automatic deposit")
	var row := panel._selection()
	_check(not row.get("available",true) and log.disposition(fresh) == "store" and not panel._compare.visible,"HAUL: deposited gear is read-only on arrival")
	_check(not main.get_node("TrainingUI")._entry.visible and UiWindow.open_rects().has(panel.get_global_rect()),"HAUL: training button never covers salvage or receipt")
	panel.close()
	await _step(3)
	_check(main.get_node("TrainingUI")._entry.visible,"HAUL: training button restored after closing")
	_check(g.enter_training(),"HAUL: can enter training after the report")
	await _settle(main)
	g.enter_town()
	await _settle(main)
	_check(g.loot_report() == null,"HAUL: practice replaces instances, old receipt is dropped")
	await _end(main)

func _test_haul_lists() -> void:
	var main := await _begin("lists")
	var g := _game(main)
	var ui: CanvasLayer = main.get_node("ItemUI")
	var panel: LootPanel = ui._loot
	var log := _town_report(g)
	var p := g.player
	var query := GearSearch.blank()
	query.name = "Sought"
	query.item = "iron_sword"
	p.loot_filter.replace_wishes([query])
	var a := _put(g,"training_sword",1)
	var notable := _put(g,"training_sword",2)
	notable.quality = 110
	for i in 12:
		_put(g,"training_sword",i+4)
	# 库存按页增容，不跳页伪造第 82 格。
	for at in [24,48,72]:
		p.inventory.ensure_index("equipment",at)
	var sought := _put(g,"iron_sword",81)
	p.inventory.changed.emit()
	await _press("toggle_inventory")
	await _step(4)
	_check(ui._loot_button.visible,"HAUL: recent loot is accessible from the bag")
	await _click(ui._loot_button)
	_check(panel.visible and panel._rows.size() == 15 and panel._selection().get("piece") == sought,"HAUL: pursuit is first regardless of pickup order")
	_check(panel._lists[1].size() == 2 and panel._lists[2].size() == 1 and panel._lists[3].is_empty(),"HAUL: independent highlights, exact wishes, nothing preselected")
	panel.select_tab(2)
	_check(panel._selection().get("slot") == 81 and not panel._forecast.is_empty() and panel._actions[2].disabled,"HAUL: actual slot, projection and tracked salvage protection")
	panel._inspect()
	_check(ui._insight.visible and ui._insight._piece == sought,"HAUL: compare opens for this instance across bag pages")
	await _press("ui_cancel")
	_check(panel.visible and not ui._insight.visible,"HAUL: escape leaves comparison before the appraisal")
	panel.select_tab(0)
	panel.turn(2)
	_check(panel._page() == 2 and panel._choices[2].visible and not panel._choices[3].visible,"HAUL: last page hides unused entries")
	panel.choose("lock")
	var picked: ItemStack = panel._selection().get("piece")
	panel.select_tab(3)
	_check(picked != null and picked != a and panel._selection().get("piece") == picked and panel._lists[3].size() == 1,"HAUL: pick list preserves object identity across tabs")
	panel.choose("store")
	_check(panel._picks == {picked:"store"},"HAUL: changing the action does not duplicate a piece")
	panel.choose("store")
	_check(panel._selection().is_empty() and panel._submit.disabled and panel._picks.is_empty(),"HAUL: removing the last selection clears details")
	panel.select_tab(2)
	var saved := I18n.current()
	I18n.set_locale("zh_CN")
	_check(panel._compare.text == "对比" and panel._selection().get("piece") == sought,"HAUL: language switch retains selection")
	I18n.set_locale(saved)
	g.player.inventory._put(Inventory.Ref.bag("equipment",81),ItemStack.new(sought.def))
	g.player.inventory.changed.emit()
	_check(panel._selection().get("piece") == sought and not panel._selection().get("available",true) and panel._forecast.is_empty(),"HAUL: replacement with an identical item is not claimed")
	g.player.inventory.equipped.weapon = a
	g.player.inventory._put(Inventory.Ref.bag("equipment",1),null)
	g.player.inventory.changed.emit()
	panel.select_tab(0)
	_check(panel._rows.any(func(r: Dictionary) -> bool: return r.piece == a and r.worn and not r.available),"HAUL: equipped loot remains visible but cannot enter the queue")
	await _press("ui_cancel")
	_check(not panel.visible and ui.is_open() and log == g.loot_report(),"HAUL: going back to the bag preserves the report")
	await _end(main)

func _test_haul_actions() -> void:
	var main := await _begin("actions")
	var g := _game(main)
	var ui: CanvasLayer = main.get_node("ItemUI")
	var panel: LootPanel = ui._loot
	var log := _town_report(g)
	var box := SharedChest.new()
	box.load_for(g)
	var key := box.add_tab("Pool",1)
	var a := _put(g,"training_sword",1)
	var b := _put(g,"training_sword",2)
	var c := _put(g,"training_sword",3)
	var other := ItemStack.new(c.def)
	g.player.inventory.add_stack(other)
	ui.open_loot()
	panel._shift_shelf(1)
	panel.choose("lock")
	panel.select_row(1)
	panel.choose("store")
	panel.select_row(2)
	await _click(panel._actions[2])
	_check(panel._picks == {a:"lock",b:"store",c:"salvage"} and panel._shelf == key,"HAUL: one action per item, salvage control works after returning")
	var inv := g.player.inventory
	var before := inv.to_save()
	panel.submit()
	_check(panel._review.visible and not panel._view.visible and not panel._plan.get("materials",{}).is_empty() and inv.to_save() == before,"HAUL: first submit shows ranges and never consumes the loot")
	panel.cancel()
	_check(panel._plan.is_empty() and panel._picks.size() == 3 and inv.to_save() == before,"HAUL: back from review keeps picks only")
	panel.review()
	c.favorite = true
	panel.submit()
	_check(panel._receipt.is_empty() and not panel._error.is_empty() and not a.favorite and b in inv.bag.equipment and c in inv.bag.equipment,"HAUL: stale review rejects the whole operation")
	c.favorite = false
	inv.changed.emit()
	panel.review()
	panel.submit()
	_check(panel._receipt.get("salvaged") == 1 and a.favorite and not b in inv.bag.equipment and not c in inv.bag.equipment and other in inv.bag.equipment,"HAUL: one confirmation commits the intended three instances only")
	_check(log.disposition(b) == "store" and log.disposition(c) == "salvage" and not panel._receipt.get("got",{}).is_empty(),"HAUL: receipt displays real materials and separate destinations")
	var after := inv.to_save()
	panel.submit()
	_check(panel._plan.is_empty() and panel._picks.is_empty() and inv.to_save() == after and panel._view.visible,"HAUL: returning from receipt cannot charge again")
	panel.select_row(0)
	panel.choose("store")
	panel.close()
	ui.open_loot()
	_check(panel._picks.is_empty() and a in inv.bag.equipment,"HAUL: closing discards unconfirmed choices")
	await _end(main)
