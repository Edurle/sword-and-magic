extends "res://tests/harness.gd"
## 使用独立测试存档覆盖仓库标签迁移、同名材料分堆、收藏回读、失败回滚和真实鼠标路径。
var _dir := ""
var _slot := ""

func _begin(tag: String) -> Node2D:
	_dir = SaveDB.dir
	_slot = SaveDB.slot
	SaveDB.dir = _dir.path_join("vault_"+tag)
	SaveDB.slot = "1"
	for key: String in [SharedChest.TX,SharedChest.FILE,SharedChest.BOX_NEXT,SharedChest.HERO_NEXT,"character_2.json"]:
		var path := SaveDB.dir.path_join(key)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	return await _spawn()

func _end(main: Node2D) -> void:
	await _drop(main)
	SaveDB.dir = _dir
	SaveDB.slot = _slot

func _test_vault_layout() -> void:
	var tabs := VaultTabs.new()
	var a := tabs.add("  Forge  ",2)
	var b := tabs.add("法师",3)
	_check(a != "" and b != "" and a != b and tabs.title(a) == "Forge","TABS: names are trimmed and multilingual")
	_check(tabs.add("FORGE",0).is_empty() and tabs.add(" \t ",0).is_empty() and tabs.add("x".repeat(15),1).is_empty(),"TABS: no duplicate, blank or oversized names")
	_check(tabs.add("x",6).is_empty() and not tabs.edit(a,"Unfiled",0,0) and not tabs.erase(""),"TABS: palette and built-in labels are protected")
	var ref := Inventory.Ref.bag("equipment",12)
	tabs.mark(ref,b)
	_check(tabs.edit(b,"装备",5,0) and tabs.of(ref) == b and tabs.order == [b,a] and tabs.tone(b) == 5,"TABS: reorder and rename preserve physical membership")
	var hits: Array[int] = [2,7,12]
	_check(tabs.select("equipment",hits,b) == [12] and tabs.select("equipment",hits,"") == [2,7] and tabs.select("equipment",hits,"*") == hits,"TABS: filter an arbitrary list of real slots")
	_check(tabs.erase(b) and tabs.of(ref) == "" and tabs.order == [a],"TABS: deleting a tab unfiles each item")
	for i in 30:
		tabs.add("Tab %d" % i,i%6)
	_check(tabs.order.size() == 31 and tabs.title(tabs.order.back()) == "Tab 29","TABS: more tabs than visible controls")

func _test_vault_goods() -> void:
	var main := await _begin("goods")
	var g := _game(main)
	var box := SharedChest.new()
	var inv := g.player.inventory
	var big := 9007199254741051
	inv.add(ItemDB.item("iron_scrap"),big)
	var src := _ref_of(inv,"iron_scrap")
	var ore := inv.stack_at(src)
	_check(box.load_for(g),"VAULT: create empty box")
	var a := box.add_tab("熔炉",0)
	var b := box.add_tab("交易",1)
	_check(not box.move(true,src,ore,1,"*") and not box.move(true,src,ore,1,"bad") and ore.count == big,"VAULT: all and missing are not deposit targets")
	var r := Inventory.Ref.bag("material",0)
	var s := Inventory.Ref.bag("material",1)
	var ok := box.move(true,src,ore,big-31,a) and box.move(true,src,ore,29,b)
	var first := box.inventory.stack_at(r)
	var second := box.inventory.stack_at(s)
	_check(ok and first != null and second != null and first.count == big-31 and second.count == 29 and box.tabs.of(r) == a and box.tabs.of(s) == b,"VAULT: same material isolated by tab with exact quantities")
	_check(box.refile(r,first,5,b) and second != null and second.count == 34 and first.count == big-36 and box.tabs.of(r) == a,"VAULT: merge part into an existing destination")
	_check(box.refile(s,second,10,"") and second != null and second.count == 24 and box.tabs.of(s) == b,"VAULT: a split may become unfiled")
	var copy := SharedChest.new()
	_check(copy.load_for(g) and copy.tabs.order == [a,b] and copy.tabs.tone(b) == 1 and copy.tabs.of(s) == b and copy.inventory.count_of(ore.def.id) == big-2,"VAULT: reload original order, colors and exact totals")
	_check(not box.refile(r,first,3,a) and not box.refile(s,first,3,a) and not box.refile(r,first,big,b),"VAULT: reject same tab, incorrect instance or excess quantity")
	_check(box.edit_tab(b,"交易所",4,0) and not copy.remove_tab(b) and not copy.ready,"VAULT: stale label manager cannot overwrite renamed tabs")
	_check(box.remove_tab(b) and box.tabs.of(s) == "" and box.inventory.count_of(ore.def.id) == big-2,"VAULT: removing a tab never consumes its contents")
	_check(box.move(false,s,second,24) and inv.count_of(ore.def.id) == 26 and box.inventory.stack_at(s) == null,"VAULT: taking a stack clears the old slot")
	_check(box.move(true,src,ore,26,a) and first != null and first.count == big-10 and box.inventory.count_of(ore.def.id) == big,"VAULT: quantities conserved after split, move, take and merge")
	await _end(main)

func _test_vault_locks() -> void:
	var main := await _begin("locks")
	var g := _game(main)
	var box := SharedChest.new()
	var inv := g.player.inventory
	var ring := ItemStack.new(ItemDB.item("falcon_ring"))
	ring.ensure_uid()
	ring.plus = 5
	var src := Inventory.Ref.bag("equipment",inv.free_index("equipment"))
	inv._put(src,ring)
	var ok := box.load_for(g) and inv.set_favorite(src,true)
	var tag := box.add_tab("备用",3)
	_check(ok and box.move(true,src,ring,1,tag),"VAULT LOCK: store a favorite without removing protection")
	var ref := Inventory.Ref.bag("equipment",0)
	_check(box.refile(ref,ring,1,"") and box.tabs.of(ref) == "" and box.inventory.stack_at(ref) == ring,"VAULT LOCK: move whole gear without rebuilding the instance")
	_check(box.toggle_favorite(ref,ring) and not ring.favorite and box.toggle_favorite(ref,ring) and ring.favorite,"VAULT LOCK: explicit unlock and relock")
	_check(not box.toggle_favorite(ref,ring.split(1)) and box.refile(ref,ring,1,tag),"VAULT LOCK: a stale view cannot unlock a replacement")
	await _drop(main)
	SaveDB.slot = "2"
	main = await _spawn()
	g = _game(main)
	var loaded := box.load_for(g)
	var item := box.inventory.stack_at(ref)
	_check(loaded and item != null and item.uid == ring.uid and item.plus == 5 and item.favorite and box.tabs.of(ref) == tag,"VAULT LOCK: other hero sees the same locked gear and custom tab")
	_check(box.move(false,ref,item,1) and box.tabs.of(ref) == "" and item.favorite and g.player.inventory.count_of(ring.def.id) == 1,"VAULT LOCK: withdraw preserves the lock and clears membership")
	var taken := _ref_of(g.player.inventory,ring.def.id)
	_check(taken != null and g.player.inventory.disassemble(taken).result == Inventory.Forge.CANNOT and g.player.inventory.stack_at(taken) == item,"VAULT LOCK: still protected after withdrawal")
	await _end(main)

func _test_vault_legacy() -> void:
	var main := await _begin("legacy")
	var g := _game(main)
	var old := Inventory.new()
	old.add(ItemDB.item("iron_scrap"),40)
	old.add(ItemDB.item("iron_sword"),1)
	var legacy := {"version":1,"bag":old.to_save().bag}
	legacy.bag.equipment[0].favorite = true
	SharedChest._stage(SharedChest.FILE,JSON.stringify(legacy))
	var box := SharedChest.new()
	var ref := Inventory.Ref.bag("material",0)
	_check(box.load_for(g) and box.tabs.order.is_empty() and box.tabs.of(ref) == "" and box.inventory.count_of("iron_scrap") == 40 and box.inventory.bag.equipment[0] != null and not box.inventory.bag.equipment[0].favorite,"VAULT OLD: v1 stock starts unfiled")
	var key := box.add_tab("Old",1)
	var ore := box.inventory.stack_at(ref)
	_check(not key.is_empty() and box.refile(ref,ore,40,key),"VAULT OLD: migrate on first edit")
	var staging := SaveDB.dir.path_join(SharedChest.BOX_NEXT)
	DirAccess.make_dir_absolute(staging)
	_check(not box.remove_tab(key) and box.tabs.of(ref) == key and box.tabs.title(key) == "Old","VAULT OLD: failed delete restores all memberships")
	_check(not box.edit_tab(key,"New",2,0) and box.tabs.title(key) == "Old" and box.add_tab("Bad",3) == "" and box.tabs.order.size() == 1,"VAULT OLD: failed edits and creates leave no ghosts")
	_check(not box.refile(ref,ore,19,"") and ore != null and ore.count == 40 and box.tabs.of(ref) == key and box.inventory.count_of("iron_scrap") == 40,"VAULT OLD: failed split restores original totals")
	DirAccess.remove_absolute(staging)
	var path := SaveDB.dir.path_join(SharedChest.FILE)
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var valid := true
	for positions: Dictionary in [{"material":{"0":"999"}},{"material":{"1":key}},{"unknown":{"0":key}},{"material":{"-1":key}}]:
		raw.tabs.places = positions
		var bad := JSON.stringify(raw)
		SharedChest._stage(SharedChest.FILE,bad)
		valid = valid and not box.load_for(g) and not box.ready and box.add_tab("Test",0).is_empty() and FileAccess.get_file_as_string(path) == bad
	_check(valid,"VAULT OLD: malformed memberships remain untouched")
	await _end(main)

func _test_vault_ui() -> void:
	var main := await _begin("ui")
	var g := _game(main)
	var inv := g.player.inventory
	inv.add(ItemDB.item("falcon_ring"),2)
	await _press("toggle_inventory")
	await _step(3)
	var ui: CanvasLayer = main.get_node("ItemUI")
	ui._open_panel(true)
	var panel: ChestPanel = ui._chest
	var bar := panel._bar
	await _step(2)
	await _mouse_click(bar._new.get_global_rect().get_center())
	_check(bar.editing() and bar._ok.disabled,"VAULT UI: open a blank draft")
	get_viewport().push_text_input("收藏")
	await _step(2)
	await _mouse_click(bar._ok.get_global_rect().get_center())
	var a := bar.active
	_check(not bar.editing() and a != "" and a != "*" and panel._store.tabs.title(a) == "收藏","VAULT UI: IME text creates and selects a new tab")
	panel._search.text = "falcon"
	await _step(2)
	await _mouse_click(panel._views[0].get_global_rect().get_center())
	await _mouse_click(panel._lock.get_global_rect().get_center())
	await _mouse_click(panel._submit.get_global_rect().get_center())
	_check(panel._results[0].size() == 1 and panel._results[1] == [0] and panel._store.tabs.of(Inventory.Ref.bag("equipment",0)) == a,"VAULT UI: store directly into a named tab")
	await _mouse_click(panel._favorite.get_global_rect().get_center())
	_check(panel._results[0].is_empty() and panel._results[1] == [0],"VAULT UI: favorites intersect text and tab")
	await _mouse_click(panel._views[24].get_global_rect().get_center())
	await _mouse_click(panel._move.get_global_rect().get_center())
	_check(bar.editing() and bar._targets[1].disabled,"VAULT UI: current move destination disabled")
	await _mouse_click(bar._targets[0].get_global_rect().get_center())
	_check(not bar.editing() and bar.active == "" and panel._results[1] == [0],"VAULT UI: move and follow the item")
	bar.select(a)
	bar.start_edit(false)
	bar._ask_delete()
	panel.cancel()
	_check(bar.editing() and bar._mode == VaultBar.Mode.EDIT and panel._store.tabs.has(a),"VAULT UI: escape from deletion resumes editing")
	bar._ask_delete()
	bar.save_edit()
	_check(not panel._store.tabs.has(a) and bar.active == "" and panel.visible,"VAULT UI: delete confirmed, remain in storage")
	for i in 11:
		panel._store.add_tab("Set %d" % i,i%6)
	bar.select(panel._store.tabs.order[10])
	_check(bar._offset == 7 and bar._right.disabled and bar._buttons[5].text == "Set 10","VAULT UI: reach the last named tab with fixed controls")
	bar._scroll(-1)
	var offset := bar._offset
	bar._pick(2)
	_check(offset == 3 and bar._offset == offset and bar.active == panel._store.tabs.order[3],"VAULT UI: choosing a tab keeps the scrolled strip in place")
	bar.select("")
	panel.choose(1,0)
	panel._choose_dest()
	bar._step(1)
	bar._destination(1)
	_check(bar.active == panel._store.tabs.order[10] and panel._results[1] == [0],"VAULT UI: move to a second-page destination and reveal the stored item")
	panel.close()
	await _press("toggle_inventory")
	await _end(main)
