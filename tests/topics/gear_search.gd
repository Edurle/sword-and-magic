extends "res://tests/harness.gd"
## 追踪条件、跨容器搜索、地面提示与图鉴跳转。每项测试独立存档，避免写入其它角色的仓库。
var _dir := ""
var _slot := ""

func _begin(tag: String) -> Node2D:
	_dir = SaveDB.dir
	_slot = SaveDB.slot
	SaveDB.dir = _dir.path_join("search_ui_"+tag)
	SaveDB.slot = "1"
	for key: String in [SharedChest.TX,SharedChest.FILE,SharedChest.BOX_NEXT,SharedChest.HERO_NEXT]:
		var path := SaveDB.dir.path_join(key)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	var old := Game.new_class
	Game.new_class = "warrioress"
	var main := await _spawn()
	Game.new_class = old
	var inv := _player(main).inventory
	for ref in inv.equipment_refs(true):
		inv._put(ref,null)
	inv.changed.emit()
	return main

func _end(main: Node2D) -> void:
	await _drop(main)
	SaveDB.dir = _dir
	SaveDB.slot = _slot

func _rule(name := "Echo") -> Dictionary:
	var row := GearSearch.blank()
	row.name = name
	row.skill = "moon_hook"
	row.rank = 2
	row.lines = [{"stat":"crit","min":2,"tier":0,"perfect":false},{"stat":"art_echo","min":35,"tier":0,"perfect":false}]
	return row

func _sword(rank := 2) -> ItemStack:
	var piece := ItemStack.new(ItemDB.item("knight_blade"))
	piece.affixes = [{"id":"art_edge","value":rank,"locked":false},{"id":"hawk_eye","value":3,"locked":false},{"id":"art_echo","value":40,"locked":false}]
	return piece

func _click(control: Control) -> void:
	await _mouse_click(control.get_global_rect().get_center())
	await _step(2)

func _test_search_save() -> void:
	var main := await _begin("save")
	var g := _game(main)
	var p := g.player
	var filter := p.loot_filter
	_check(filter.wishes().is_empty() and not p.to_save().has("wishes"),"SEARCH: opt-in tracking, no extra save data on a fresh hero")
	var a := _rule("  Echo ")
	var b := _rule("Next")
	b.enabled = false
	var revision := filter.revision
	_check(GearSearch.save(g,[a,b]) and filter.revision > revision,"SEARCH: applying two targets invalidates old loot results")
	var saved := filter.wishes()
	var raw := SaveDB.read()
	_check(saved.size() == 2 and saved[0].name == "Echo" and not saved[1].enabled and raw.player.get("wishes") == saved and SaveDB.errors.is_empty(),"SEARCH: normalized independent named filters survive disk round trip")
	a.lines[0].min = 7
	if not saved.is_empty():
		saved[0].name = "Oops"
	_check(filter.tracked(_sword(),p.class_id) == "Echo","SEARCH: caller cannot edit a saved target by reference")
	var legacy := raw.duplicate(true)
	legacy.version = 22
	_check(not SaveDB.sanitize(legacy).player.has("wishes"),"SEARCH: v22 never imports unsolicited filters")
	var invalid := raw.duplicate(true)
	invalid.player.loot_filter = {"hide":true}
	invalid.player.wishes = [_rule(),{"name":"damaged"}]
	var clean := SaveDB.sanitize(invalid)
	_check(clean.player.get("wishes",[]).size() == 1 and not clean.player.get("loot_filter",{}).get("hide",false) and not SaveDB.errors.is_empty(),"SEARCH: skip one malformed target intact and turn off hiding")
	var duplicate := _rule(" eCHO ")
	_check(not GearSearch.save(g,[_rule(),duplicate]) and filter.wishes().size() == 2,"SEARCH: duplicate names do not replace the active list")
	var too_many := []
	for i in GearSearch.LIMIT+1:
		too_many.append(_rule(str(i)))
	_check(not GearSearch.save(g,too_many) and not GearSearch.save(g,[GearSearch.blank()]),"SEARCH: enforce list and empty filter limits")
	for pair: Array in [["rank",3],["skill","missing"],["rank",1.5],["quality",89],["enabled",1],["holes",6],["slot","invalid"],["item","iron_scrap"],["rarity","pink"]]:
		var draft := _rule()
		draft[pair[0]] = pair[1]
		_check(not GearSearch.save(g,[draft]),"SEARCH: reject bad field "+pair[0])
	for pair: Array in [["tier",4],["min",-1],["min",100000],["perfect",1],["stat","unknown"],["stat","art_echo"]]:
		var draft := _rule()
		draft.lines[0][pair[0]] = pair[1]
		_check(not GearSearch.save(g,[draft]),"SEARCH: reject malformed affix "+pair[0])
	p.apply_save(legacy.player)
	_check(filter.wishes().is_empty(),"SEARCH: loading a new hero drops stale triggers")
	p.apply_save(raw.player)
	_check(filter.tracked(_sword(),p.class_id) == "Echo" and GearSearch.save(g,[]) and not SaveDB.read().player.has("wishes"),"SEARCH: restore then explicitly clear saved targets")
	await _end(main)

func _test_search_sources() -> void:
	var main := await _begin("sources")
	var g := _game(main)
	var p := g.player
	var inv := p.inventory
	var chest := SharedChest.new()
	chest.load_for(g)
	var key := chest.add_tab("Stash",2)
	var stored := _sword()
	inv.add_stack(stored)
	_check(chest.move(true,_ref_of(inv,"knight_blade"),stored,1,key),"SEARCH: real warehouse deposit")
	var bag := _sword()
	inv.add(ItemDB.item("leather_coat"),73)
	inv._put(Inventory.Ref.bag("equipment",73),bag)
	inv._put(Inventory.Ref.bag("equipment",0),_sword(1))
	var worn := _sword()
	inv.equipped.weapon = worn
	inv.changed.emit()
	var search := GearSearch.new()
	var row := _rule()
	row.enabled = false
	var result := search.search(g,row)
	var hits: Array = result.get("owned",[])
	_check(not result.is_empty() and result.town and result.vault and hits.size() == 3,"SEARCH: manual queries also work for paused rules and reject the near miss")
	_check(hits.size() == 3 and hits[0].source == "bag" and hits[0].index == 73 and hits[0].piece == bag and hits[1].source == "worn" and hits[1].piece == worn,"SEARCH: exact instance and real cross-page bag location, worn equipment shown separately")
	_check(hits.size() == 3 and hits[2].source == "vault" and hits[2].tag == "Stash" and hits[2].piece.to_save() == stored.to_save(),"SEARCH: warehouse membership and rolled values are preserved")
	_check(not result.is_empty() and not result.sources.is_empty() and result.possible >= result.sources.size() and g.goals.target.is_empty(),"SEARCH: real drops without editing the pinned route")
	var valid := true
	var locked := false
	var seen := {}
	for source: Dictionary in result.get("sources",[]):
		var key_id: String = source.def.id
		var d := WorldDB.dungeon(source.stage)
		var match_route := false
		for route: Dictionary in search._routes.get(key_id,[]):
			if route.stage == source.stage and source.tier >= 0 and not route.tiers[source.tier].is_empty():
				match_route = true
		var open: bool = g.dungeon_unlocked(d) and source.tier <= g.highest_unlocked(d).index
		valid = valid and match_route and not seen.has(key_id) and source.reachable == open and not (locked and open)
		locked = locked or not open
		seen[key_id] = true
	_check(valid and seen.has("knight_blade"),"SEARCH: each suggested dungeon and difficulty drops that base, unlocked routes first, one row per base")
	row.lines[1].min = 999
	var impossible := search.search(g,row)
	_check(not impossible.is_empty() and impossible.possible == 0 and impossible.sources.is_empty() and impossible.owned.is_empty(),"SEARCH: impossible stats never advertise a farm route")
	var boss := GearSearch.blank()
	boss.name = "Briar"
	boss.item = "trophy_forest_trail"
	var low: Array = search.search(g,boss).sources
	g.cleared["forest_trail"] = 3
	var high: Array = search.search(g,boss).sources
	_check(low.size() == 1 and high.size() == 1 and low[0].stage == "forest_trail" and low[0].tier == 0 and high[0].tier == 3,"SEARCH: use freshly unlocked difficulties even with a cached drop index")
	await _end(main)

func _test_search_drops() -> void:
	var main := await _begin("drop")
	var g := _game(main)
	var p := g.player
	var filter := p.loot_filter
	filter.apply_save({"hide":true,"rarities":[],"quality":0,"holes":0,"special":false,"perfect":false})
	await g.enter_dungeon(_test_dungeon_def(),DungeonLayout.from_cells(SINGLE,START,START))
	await _step(2)
	var r := _room(main)
	var row := _rule()
	var piece := _sword()
	var match_floor := GroundItem.place(r.world,r.arena,p.global_position,piece,true)
	var other := GroundItem.place(r.world,r.arena,p.global_position+Vector2(80,0),_sword(1),true)
	var own := GroundItem.place(r.world,r.arena,p.global_position+Vector2(150,0),_sword(),false)
	var seen := []
	p.wish_picked.connect(func(label: String, def: ItemDef) -> void: seen.append([label,def.id]))
	_check(match_floor.filtered_out(p) and not match_floor.visible and other.filtered_out(p),"SEARCH: initially both swords hidden")
	var disabled := _rule("Paused")
	disabled.enabled = false
	_check(GearSearch.save(g,[disabled,row]) and not match_floor.filtered_out(p) and match_floor.visible and match_floor.wish_name == "Echo" and match_floor.caption().tracked and match_floor.watch_reason.contains("Echo") and match_floor.caption().reason == match_floor.watch_reason,"SEARCH: live targets reveal stationary matching gear and name the first active rule")
	_check(other.filtered_out(p) and not p._store_drop(other) and other.stack != null,"SEARCH: no other item with the same base leaks through")
	_check(p._store_drop(own) and seen.is_empty(),"SEARCH: no pickup notification on discarded gear")
	_check(p._store_drop(match_floor) and seen == [["Echo","knight_blade"]] and piece in p.inventory.bag.equipment,"SEARCH: one named signal only after successful pickup")
	var report := GearSearch.new().search(g,row)
	_check(not report.is_empty() and not report.town and not report.vault and report.owned.size() == 2,"SEARCH: dungeon cannot access shared storage")
	var index := BagIndex.new()
	var results := index.find(p.inventory,"equipment","",p.class_id,true,filter)
	_check(results.size() == 2 and BatchSalvage.reason(p,piece).contains("Echo"),"SEARCH: tracked loot joins marked-only browsing and batch protection")
	filter.apply_save({})
	_check(filter.reason(piece,p.class_id).contains("Echo"),"SEARCH: resetting the broad loot filter preserves saved searches")
	filter.apply_save({"rarities":[],"quality":0,"holes":0,"special":false,"perfect":false})
	_check(GearSearch.save(g,[disabled]) and index.find(p.inventory,"equipment","",p.class_id,true,filter).is_empty(),"SEARCH: paused targets stop matching without an inventory change")
	await _end(main)

func _test_search_editor() -> void:
	var main := await _begin("edit")
	var ui: CanvasLayer = main.get_node("ItemUI")
	var panel: WishPanel = ui._wishes
	var p := _player(main)
	await _press("toggle_inventory")
	await _step(3)
	await _step(3)
	await _click(ui._tracking)
	_check(panel.visible and UiWindow.pinned() == UiWindow.find("inventory") and panel._run.disabled and panel._save.disabled,"SEARCH UI: real inventory button opens an empty protected draft")
	await _click(panel._example)
	_check(not panel._run.disabled and not panel._save.disabled and not panel._draft.is_empty() and panel._draft[0].skill == "moon_hook","SEARCH UI: quick start uses the current class")
	panel._editor.set_field("name","Axe")
	panel.add_rule()
	panel._editor.set_field("name","axe")
	panel._editor.set_field("rarity","rare")
	_check(panel._save.disabled and not panel._run.disabled,"SEARCH UI: duplicate names block saving, not a one-time lookup")
	panel._editor.set_field("name","Backup")
	panel.toggle()
	await _click(panel._save)
	var saved := p.loot_filter.wishes()
	_check(saved.size() == 2 and not saved[1].enabled and panel._save.visible and panel._save.disabled,"SEARCH UI: save enabled and paused rows in one commit")
	for i in 15:
		panel.add_rule()
		panel._editor.set_field("rarity","rare")
	_check(panel._draft.size() == GearSearch.LIMIT and panel._add.disabled and panel._page == 1,"SEARCH UI: bounded target pages, no limit on item count")
	panel.turn(-1)
	_check(panel._selected == 0 and panel._page == 0,"SEARCH UI: pager returns to first row")
	panel._editor.choose("stat")
	await _press("ui_cancel")
	_check(panel.visible and not panel._editor._dialog.visible,"SEARCH UI: first escape closes only the picker")
	await _press("ui_cancel")
	_check(not panel.visible and ui.is_open() and p.loot_filter.wishes() == saved and UiWindow.pinned() == null,"SEARCH UI: closing drops unsaved edits")
	ui._open_wishes()
	panel.remove_rule()
	panel.remove_rule()
	_check(panel._draft.is_empty() and not panel._save.disabled,"SEARCH UI: removing the last row can be saved")
	panel.save_rules()
	_check(p.loot_filter.wishes().is_empty(),"SEARCH UI: clearing all targets removes automatic marks")
	await _end(main)

func _test_search_navigation() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _begin("nav")
	var g := _game(main)
	var ui: CanvasLayer = main.get_node("ItemUI")
	var panel: WishPanel = ui._wishes
	var sword := _sword()
	g.player.inventory.add(ItemDB.item("leather_coat"),50)
	g.player.inventory._put(Inventory.Ref.bag("equipment",50),sword)
	g.player.inventory.changed.emit()
	await _press("toggle_inventory")
	await _step(3)
	ui._set_query("iron_sword")
	await _step(3)
	await _click(ui._tracking)
	panel._editor.set_field("item","knight_blade")
	await _click(panel._run)
	var results := panel._results
	_check(results.visible and results._report.get("owned",[]).size() == 1 and g.player.loot_filter.wishes().is_empty(),"SEARCH UI: preview sees hidden pages without saving or changing bag filters")
	await _click(results._actions[0])
	_check(ui._insight.visible and ui._insight._piece == sword and panel.visible and g.player.inventory.bag.equipment[50] == sword,"SEARCH UI: comparison opens the actual result by identity without equipping")
	await _press("ui_cancel")
	_check(not ui._insight.visible and results.visible and panel.visible,"SEARCH UI: comparison returns to the same results")
	panel.back()
	panel._editor.set_field("item","trophy_forest_trail")
	panel.run_search()
	await _click(results._tabs[1])
	await _click(results._actions[0])
	var book := panel._book
	_check(book != null and book.visible and book.book.item != null and book.book.item.id == "trophy_forest_trail" and book.tab == 2 and book.book.route().stage == "forest_trail" and g.goals.target.is_empty(),"SEARCH UI: selected result opens precise catalog source without pinning it")
	if book != null:
		await _click(book._track)
		_check(g.goals.matches("trophy_forest_trail","forest_trail",0),"SEARCH UI: explicit catalog action pins the selected route")
		await _click(book._go)
		var map := _world_map(main)
		_check(g.world_map_open and map.selected_dungeon().id == "forest_trail" and not ui.is_open() and g.place is PlaceMap,"SEARCH UI: locate opens the map without entering a dungeon")
	await _end(main)
	Game.dev_mode = dev
