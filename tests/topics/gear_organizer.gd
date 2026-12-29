extends "res://tests/harness.gd"
## 独立目录验证规则、标签、掉落和成对提交。
var _dir := ""
var _slot := ""

func _begin(tag: String) -> Node2D:
	_dir = SaveDB.dir
	_slot = SaveDB.slot
	SaveDB.dir = _dir.path_join("organize_"+tag)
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

func _put(p: Player, index: int, id := "training_sword") -> ItemStack:
	var piece := ItemStack.new(ItemDB.item(id))
	p.inventory._put(Inventory.Ref.bag("equipment",index),piece)
	return piece

func _clear(p: Player) -> void:
	var inv := p.inventory
	for ref in inv.equipment_refs(true):
		inv._put(ref,null)
	inv.changed.emit()

func _setup(p: Player, item: ItemStack) -> void:
	p.kits._saved["1"] = {"gear":{item.def.slot:{"uid":item.ensure_uid(),"id":item.def.id}}}

func _rule(label: String, action: String, fields: Dictionary) -> Dictionary:
	var row := GearOrganizer.blank()
	row.name = label
	row.action = action
	row.merge(fields,true)
	return row

func _rules(rows: Array, live := false) -> Dictionary:
	return {"rules":rows,"pickup":live,"returning":live}

func _test_organizer_rules() -> void:
	var main := await _begin("match")
	var g := _game(main)
	var p := g.player
	_clear(p)
	var o := p.organizer
	var piece := _put(p,1)
	piece.quality = 109
	piece.sockets = ["","","","",""]
	_put(p,2,"iron_sword")
	var filter := _rule("Lock","lock",{"query":"TRAINING　sword","watched":true,"slot":piece.def.slot,
		"rarity":piece.def.rarity,"holes":5,"quality":109})
	var data := _rules([_rule("Off","store",{"slot":piece.def.slot,"enabled":false}),
		filter,_rule("Protect","keep",{"slot":piece.def.slot}),_rule("All","store",{"slot":piece.def.slot})])
	var plan := o.preview(g,data)
	_check(plan.locked == 1 and plan.stored == 0 and plan.kept == 1 and plan.rows[0].rule == "Lock" and plan.rows[1].rule == "Protect" and not piece.favorite,"SORT: first enabled hit wins and the draft is read only")
	for pair: Array in [["quality",110],["query","training mismatch"],["favorite",true],["slot","shoulder"],["rarity","rare"]]:
		var alt := data.duplicate(true)
		alt.rules[1][pair[0]] = pair[1]
		_check(o.preview(g,alt).get("locked",-1) == 0,"SORT: require every selected filter including "+pair[0])
	piece.sockets.resize(4)
	_check(o.preview(g,data).locked == 0,"SORT: socket threshold is inclusive and excludes fewer slots")
	piece.sockets.append("")
	var watch := p.loot_filter.settings()
	watch.quality = 0
	watch.holes = 0
	p.loot_filter.apply_save(watch)
	_check(o.preview(g,data).locked == 0 and not o.execute(g,plan),"SORT: use the live watch list and reject old decisions")
	p.loot_filter.apply_save({})
	p.inventory.changed.emit()
	_check(not o.execute(g,plan) and not piece.favorite,"SORT: a bag revision invalidates approval")
	plan = o.preview(g,data)
	piece.plus = 1
	_check(not o.execute(g,plan) and not piece.favorite,"SORT: a reused reference cannot approve a changed item")
	piece.plus = 0
	SaveDB.slot = "2"
	_check(not o.execute(g,plan),"SORT: approvals are bound to the save slot")
	SaveDB.slot = "1"
	_check(o.execute(g,plan) and piece.favorite and not o.execute(g,plan),"SORT: manual lock is applied once")
	await _end(main)

func _test_organizer_store() -> void:
	var main := await _begin("store")
	var g := _game(main)
	var p := g.player
	_clear(p)
	var inv := p.inventory
	var o := p.organizer
	var favorite := _put(p,0)
	favorite.favorite = true
	var reserved := _put(p,1)
	_setup(p,reserved)
	var first := _put(p,2)
	first.plus = 3
	var second := _put(p,7)
	var sword := _put(p,9,"iron_sword")
	inv.changed.emit()
	var box := SharedChest.new()
	_check(box.load_for(g),"SORT: fresh warehouse")
	var key := box.add_tab("Blades",1)
	var data := _rules([_rule("Seal","lock",{"query":"iron_sword"}),
		_rule("Collect","store",{"rarity":"common","target":key})])
	var plan := o.preview(g,data)
	_check(plan.skipped == 2 and plan.stored == 2 and plan.locked == 1 and plan.rows.size() == 5 and plan.rows[0].action == "skip" and plan.rows[1].action == "skip","SORT: both favorites and saved setups are protected by default")
	_check(box.edit_tab(key,"Steel",0,0) and not o.execute(g,plan),"SORT: another tab edit cancels stale approval")
	plan = o.preview(g,data)
	_check(plan.rows.size() > 2 and plan.rows[2].detail == "Steel","SORT: renamed tab resolves by stable id")
	var calls := [0]
	inv.changed.connect(func() -> void: calls[0] += 1)
	_check(o.execute(g,plan) and calls[0] == 1 and sword.favorite,"SORT: mixed actions issue one inventory notification")
	_check(inv.bag.equipment[0] == favorite and inv.bag.equipment[1] == reserved and inv.bag.equipment[2] == null and inv.bag.equipment[7] == null and first not in inv.bag.equipment and second not in inv.bag.equipment,"SORT: only approved originals moved")
	_check(box.load_for(g) and box.inventory.count_of("training_sword") == 2 and box.inventory.bag.equipment[0] != null and box.inventory.bag.equipment[0].plus == 3 and box.tabs.of(Inventory.Ref.bag("equipment",1)) == key,"SORT: batch restores metadata and tab assignments from disk")
	var disk := SaveDB.read()
	_check(disk.get("player",{}).get("inventory") == inv.to_save(),"SORT: committed character and shared box agree")
	var explicit := _rules([_rule("Marked","store",{"favorite":true,"target":key})])
	_check(o.execute(g,o.preview(g,explicit)) and box.load_for(g) \
		and box.inventory.bag.equipment[2] != null and box.inventory.bag.equipment[2].favorite \
		and box.inventory.bag.equipment[3] != null and box.inventory.bag.equipment[3].favorite,"SORT: explicit favorite deposits preserve locks")
	await _end(main)

func _test_organizer_failure() -> void:
	var main := await _begin("rollback")
	var g := _game(main)
	var p := g.player
	_clear(p)
	var sword := _put(p,0,"iron_sword")
	var first := _put(p,4)
	var second := _put(p,6)
	var box := SharedChest.new()
	box.load_for(g)
	var key := box.add_tab("New",0)
	var data := _rules([_rule("Seal","lock",{"query":"iron_sword"}),_rule("Stash","store",{"slot":first.def.slot,"target":key})])
	var o := p.organizer
	var plan := o.preview(g,data)
	var block := SaveDB.dir.path_join(SharedChest.HERO_NEXT)
	var rev := p.inventory.revision
	var old := SaveDB.read()
	_check(DirAccess.make_dir_absolute(block) == OK,"SORT: isolate a failed second stage")
	var failed := not o.execute(g,plan)
	DirAccess.remove_absolute(block)
	_check(failed and not sword.favorite and p.inventory.bag.equipment[4] == first and p.inventory.bag.equipment[6] == second and p.inventory.revision == rev,"SORT: failed batch rolls back locks, exact bag slots and notifications")
	_check(box.load_for(g) and box.inventory.count_of("training_sword") == 0 and SaveDB.read() == old,"SORT: uncommitted stage changes neither disk file")
	_check(box.remove_tab(key) and box.load_for(g) and box.add_tab("New",0) != key,"SORT: even after reload a deleted id cannot be reused")
	var now := o.preview(g,data)
	_check(now.skipped == 2 and now.stored == 0 and now.rows.size() > 1 and now.rows[1].detail == I18n.t("Missing destination tab"),"SORT: deleted destination never redirects to a different tab")
	await _end(main)

func _test_organizer_save() -> void:
	var main := await _begin("saved")
	var g := _game(main)
	var o := g.player.organizer
	var data := _rules([_rule(" First ","store",{"query":"sword","target":"42"})],true)
	_check(o.to_save().is_empty() and o.save_rules(g,data),"SORT: automation defaults off, opt in per character")
	var loaded := SaveDB.read()
	var saved := o.settings()
	_check(saved.rules[0].name == "First" and loaded.get("player",{}).get("organizer") == saved,"SORT: rules and options survive a JSON round trip")
	saved.rules[0].name = "New"
	_check(o.settings().rules[0].name == "First","SORT: edits never mutate live settings")
	var old := loaded.duplicate(true)
	old.version = 21
	_check(not SaveDB.sanitize(old).player.has("organizer"),"SORT: v21 characters do not inherit rules")
	var bad := [_rules([_rule("Empty","store",{})]),_rules([saved.rules[0],saved.rules[0]]),{"rules":[]}]
	for pair: Array in [["action","sell"],["quality",111],["holes",1.25],["enabled",1],["slot","bad"],["target","0"],["rarity","bad"]]:
		var invalid := saved.duplicate(true)
		invalid.rules[0][pair[0]] = pair[1]
		bad.append(invalid)
	for invalid: Dictionary in bad:
		var errors := PackedStringArray()
		_check(GearOrganizer.sanitize(invalid,errors).is_empty() and not errors.is_empty() and not o.save_rules(g,invalid),"SORT: reject malformed condition or action")
	o.apply_save({"rules":[],"pickup":1})
	_check(o.to_save().is_empty(),"SORT: malformed import clears both automatic triggers")
	var box := SharedChest.new()
	box.load_for(g)
	var id := box.add_tab("Blue",1)
	var v2 := box.tabs.to_save()
	v2.erase("last_id")
	var tabs := VaultTabs.new()
	_check(tabs.restore(v2,box.inventory) and tabs.has(id) and tabs.add("White",1) != id,"SORT: v2 tab files derive a safe counter")
	v2.last_id = "0"
	_check(not tabs.restore(v2,box.inventory,true),"SORT: v3 rejects counters that could retarget old rules")
	await _end(main)

func _test_organizer_journey() -> void:
	var main := await _begin("travel")
	var g := _game(main)
	var p := g.player
	_clear(p)
	var previous := _put(p,0)
	var o := p.organizer
	var data := _rules([_rule("Seal","lock",{"query":"iron_sword"}),_rule("Send","store",{"rarity":"common"})],true)
	_check(not o.protect_pickup(p,ItemStack.new(ItemDB.item("iron_sword"))),"SORT: a new hero has no pickup action")
	_check(o.save_rules(g,data),"SORT: enable both trip triggers")
	await g.enter_dungeon(_test_dungeon_def(),DungeonLayout.from_cells(SINGLE,START,START))
	await _step(2)
	var room := _room(main)
	var marked := ItemStack.new(ItemDB.item("iron_sword"))
	var fresh := ItemStack.new(ItemDB.item("training_sword"))
	var own := ItemStack.new(previous.def)
	o.remember(own,true)
	var seen := [false]
	p.inventory.changed.connect(func() -> void:
		if marked in p.inventory.bag.equipment:
			seen[0] = marked.favorite)
	for piece: ItemStack in [marked,fresh,own]:
		var ground := GroundItem.place(room.world,room.arena,p.global_position,piece,piece != own)
		_check(p._store_drop(ground),"SORT: collect equipment through the real pickup path")
	_check(seen[0] and marked.favorite and fresh in p.inventory.bag.equipment,"SORT: pickup locks precede inventory signals, deposits wait for town")
	var notes := []
	g.gear_sorted.connect(func(message: String) -> void: notes.append(message))
	g.enter_town()
	await _step(2)
	var box := SharedChest.new()
	_check(box.load_for(g) and box.inventory.count_of("training_sword") == 1 and notes.size() == 1,"SORT: dungeon return stores once and announces the result")
	_check(previous in p.inventory.bag.equipment and own in p.inventory.bag.equipment and marked in p.inventory.bag.equipment and not fresh in p.inventory.bag.equipment,"SORT: old gear, personal discards and pickup locks stay in the bag")
	_check(o.on_return(g).is_empty(),"SORT: another return never reuses a previous trip")
	await _end(main)
