extends "res://tests/harness.gd"
## 每项使用独立角色和共享箱，实际保存后读取两份文件，不碰玩家进度。
var _dir := ""
var _slot := ""

func _begin(tag: String) -> Node2D:
	_dir = SaveDB.dir
	_slot = SaveDB.slot
	SaveDB.dir = _dir.path_join("loot_settlement_" + tag)
	SaveDB.slot = "1"
	for name: String in [SharedChest.FILE, SharedChest.TX, SharedChest.BOX_NEXT, SharedChest.HERO_NEXT]:
		var path := SaveDB.dir.path_join(name)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
		elif DirAccess.dir_exists_absolute(path):
			DirAccess.remove_absolute(path)
	return await _spawn()

func _end(main: Node2D) -> void:
	await _drop(main)
	SaveDB.dir = _dir
	SaveDB.slot = _slot

func _report(g: Game) -> RunLog:
	var run := RunLog.new(WorldDB.dungeon("forest_trail"), WorldDB.difficulty(0), g.player.level)
	run.finish()
	g._last_clear = run
	return run

func _bag(index: int) -> Inventory.Ref:
	return Inventory.Ref.bag("equipment", index)

func _gear(g: Game, run: RunLog, index: int, id := "training_sword") -> ItemStack:
	var item := ItemStack.new(ItemDB.item(id))
	g.player.inventory._put(_bag(index), item)
	run.remember_gear(item)
	return item

func _test_settlement_scope() -> void:
	var main := await _begin("scope")
	var g := _game(main)
	await g.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	await _step(2)
	var run := g.run
	var inv := g.player.inventory
	var piece := _gear(g, run, 4)
	var picks := {piece:"lock"}
	_check(LootSettlement.quote(g, run, picks).is_empty(), "Settlement: an unfinished run cannot quote loot")
	run.finish()
	var other := _report(g)
	other.remember_gear(piece)
	_check(LootSettlement.quote(g, other, picks).is_empty() and not LootSettlement.quote(g, run, picks).is_empty(),
		"Settlement: only this dungeon's cleared report grants access")
	_check(LootSettlement.quote(g, run, {piece:"store"}).is_empty() and LootSettlement.quote(g, run, {piece:"salvage"}).is_empty(),
		"Settlement: before returning to town only locking is allowed")
	g.transitioning = true
	var block := LootSettlement.quote(g, run, picks).is_empty()
	g.transitioning = false
	g.place.transitioning = true
	_check(block and LootSettlement.quote(g, run, picks).is_empty(), "Settlement: both place and room transitions block the transaction")
	g.place.transitioning = false
	var old := LootSettlement.quote(g, run, picks)
	var done := LootSettlement.commit(g, run, old)
	_check(done.get("locked") == 1 and done.get("stored") == 0 and done.get("salvaged") == 0 and done.get("got") == {}
		and piece.favorite and inv.stack_at(_bag(4)) == piece and SaveDB.read().get("player",{}).get("inventory") == inv.to_save(),
		"Settlement: dungeon lock persists the exact item, without moving or converting it")
	_check(LootSettlement.quote(g, run, picks).is_empty() and LootSettlement.commit(g, run, old).is_empty(),
		"Settlement: an already locked piece cannot be processed a second time")
	await _end(main)

func _test_settlement_mixed() -> void:
	var main := await _begin("mixed")
	var g := _game(main)
	var p := g.player
	var inv := p.inventory
	var run := _report(g)
	var lock := _gear(g, run, 5)
	var store := _gear(g, run, 10)
	store.favorite = true
	store.plus = 3
	var a := _gear(g, run, 12)
	var b := _gear(g, run, 27, "iron_sword")
	var box := SharedChest.new()
	_check(box.load_for(g), "Settlement: isolated shared chest opens in town")
	var key := box.add_tab("Next hero", 1)
	var picks := {lock:"lock", store:"store", a:"salvage", b:"salvage"}
	var before := inv.to_save()
	var offer := BatchSalvage.quote(p, {12:a, 27:b})
	var plan := LootSettlement.quote(g, run, picks, key)
	picks.clear()
	_check(not key.is_empty() and not offer.is_empty() and plan.get("materials") == offer.materials and plan.get("picks",{}).size() == 4
		and plan.get("target") == key and plan.get("slots") == {lock:5, store:10, a:12, b:27} and inv.to_save() == before,
		"Settlement: quote copies pick assignments, preserves real cells and reuses smith material ranges without side effects")
	_check(plan.get("stored") == 1 and plan.get("locked") == 1 and plan.get("salvaged") == 2,
		"Settlement: one mutually exclusive action is counted for each instance")
	var observed := []
	var watch := func() -> void:
		var disk := SaveDB.read()
		observed.append([disk.get("player",{}).get("inventory") == inv.to_save(), run.disposition(a), run.disposition(store)])
	inv.changed.connect(watch)
	var initial_iron := inv.count_of("iron_scrap")
	var initial_shards := inv.count_of("element_shard")
	var out := LootSettlement.commit(g, run, plan)
	inv.changed.disconnect(watch)
	_check(observed == [[true, "salvage", "store"]] and run.disposition(b) == "salvage" and run.disposition(lock) == "",
		"Settlement: exactly one inventory notification follows persistence and both disposition updates")
	_check(out.get("locked") == 1 and out.get("stored") == 1 and out.get("salvaged") == 2 and lock.favorite
		and inv.stack_at(_bag(5)) == lock and inv.stack_at(_bag(10)) == null and inv.stack_at(_bag(12)) == null and inv.stack_at(_bag(27)) == null,
		"Settlement: the exact three removed instances and one surviving favorite match the quote")
	var got: Dictionary = out.get("got", {})
	var valid: bool = got.size() == 2 and inv.count_of("iron_scrap") - initial_iron == got.get("iron_scrap") and inv.count_of("element_shard") - initial_shards == got.get("element_shard")
	for id: String in offer.get("materials", {}):
		var span: Array = offer.materials[id]
		valid = valid and got.get(id, -1) >= span[0] and got.get(id, -1) <= span[1]
	_check(valid, "Settlement: each actual drop lies in the smith range and exactly matches the bag gain")
	_check(box.load_for(g) and box.inventory.stack_at(_bag(0)) != null and box.inventory.stack_at(_bag(0)).to_save() == store.to_save()
		and box.tabs.of(_bag(0)) == key and box.inventory.count_of(store.def.id) == 1, "Settlement: the paired save preserves a favorite's metadata and chosen tab")
	var saved := inv.to_save()
	_check(LootSettlement.commit(g, run, plan).is_empty() and inv.to_save() == saved, "Settlement: replay cannot duplicate items or materials")
	await _end(main)

func _test_settlement_guard() -> void:
	var main := await _begin("guard")
	var g := _game(main)
	var p := g.player
	var inv := p.inventory
	var run := _report(g)
	var piece := _gear(g, run, 4)
	var other := _gear(g, run, 5)
	var foreign := ItemStack.new(piece.def)
	inv._put(_bag(6), foreign)
	_check(LootSettlement.quote(g, run, {}).is_empty() and LootSettlement.quote(g, run, {piece:"sell"}).is_empty()
		and LootSettlement.quote(g, run, {piece:1}).is_empty() and LootSettlement.quote(g, run, {piece:"lock", foreign:"salvage"}).is_empty()
		and LootSettlement.commit(g, run, {"picks":{},"target":1}).is_empty(), "Settlement: malformed, empty and mixed foreign selections are rejected as a whole")
	var worn := inv.stack_at(Inventory.Ref.equip("weapon"))
	run.remember_gear(worn)
	inv._put(_bag(7), worn)
	_check(LootSettlement.quote(g, run, {worn:"lock"}).is_empty(), "Settlement: even a bag alias cannot authorize a worn weapon")
	inv._put(_bag(7), piece)
	_check(LootSettlement.quote(g, run, {piece:"salvage"}).is_empty(), "Settlement: duplicate physical references in two bag slots are refused")
	inv._put(_bag(7), null)
	var unchanged := LootSettlement.quote(g, run, {piece:"lock"})
	inv._put(_bag(4), ItemStack.new(piece.def))
	_check(LootSettlement.commit(g, run, unchanged).is_empty() and not piece.favorite, "Settlement: a same-name replacement cannot fulfill an old selection")
	inv._put(_bag(4), piece)
	piece.quality = 103
	_check(LootSettlement.commit(g, run, unchanged).is_empty(), "Settlement: direct mutations are caught even without an inventory signal")
	piece.quality = 0
	piece.sockets[0] = "iron_scrap"
	_check(LootSettlement.quote(g, run, {piece:"salvage"}).is_empty(), "Settlement: the smith's socket protection is mandatory")
	piece.sockets[0] = ""
	var epic := _gear(g, run, 11, "drop_art_blade")
	_check(not p.loot_filter.reason(epic, p.class_id).is_empty() and LootSettlement.quote(g, run, {piece:"lock", epic:"salvage"}).is_empty()
		and not LootSettlement.quote(g, run, {epic:"lock"}).is_empty(), "Settlement: default epic protection vetoes a mixed salvage offer but still permits locking")
	p.kits._saved["1"] = {"gear":{"weapon":{"uid":piece.ensure_uid(), "id":piece.def.id}}}
	_check(LootSettlement.quote(g, run, {piece:"salvage"}).is_empty() and LootSettlement.quote(g, run, {piece:"store"}).is_empty(),
		"Settlement: battle setup references block both salvage and storage")
	p.kits._saved.clear()
	other.uid = piece.uid
	_check(LootSettlement.quote(g, run, {piece:"store", other:"store"}).is_empty(), "Settlement: duplicate setup identifiers cannot be quoted for one chest")
	other.uid = ""
	var clean := LootSettlement.quote(g, run, {piece:"salvage", other:"lock"})
	var forged := clean.duplicate(true)
	if forged.get("materials", {}).has("iron_scrap"):
		forged.materials.iron_scrap[1] += 1
	_check(LootSettlement.commit(g, run, forged).is_empty() and inv.stack_at(_bag(4)) == piece and not other.favorite,
		"Settlement: a forged salvage yield invalidates the transaction before any action")
	var wish := GearSearch.blank()
	wish.name = "Keep swords"
	wish.item = piece.def.id
	p.loot_filter.replace_wishes([wish])
	_check(not clean.is_empty() and LootSettlement.quote(g, run, {piece:"salvage"}).is_empty() and LootSettlement.commit(g, run, clean).is_empty()
		and not other.favorite, "Settlement: a newly tracked item cancels the entire pending transaction")
	p.loot_filter.replace_wishes([])
	_check(LootSettlement.commit(g, run, clean).is_empty(), "Settlement: even an undone change to the loot filters invalidates review")
	var stale := LootSettlement.quote(g, run, {piece:"lock"})
	inv.changed.emit()
	_check(LootSettlement.commit(g, run, stale).is_empty(), "Settlement: a backpack revision invalidates an old review")
	var box := SharedChest.new()
	box.load_for(g)
	var key := box.add_tab("Vault", 1)
	var plan := LootSettlement.quote(g, run, {piece:"store", other:"lock"}, key)
	var modified := plan.duplicate(true)
	modified.target = ""
	_check(not plan.is_empty() and LootSettlement.commit(g, run, modified).is_empty(), "Settlement: a modified destination cannot silently redirect a deposit")
	box.edit_tab(key, "Edited", 2, 0)
	_check(LootSettlement.commit(g, run, plan).is_empty() and not other.favorite and inv.stack_at(_bag(4)) == piece,
		"Settlement: changing the account chest cancels the stale review")
	box.remove_tab(key)
	_check(LootSettlement.quote(g, run, {piece:"store"}, key).is_empty() and LootSettlement.quote(g, run, {piece:"store"}, VaultTabs.ALL).is_empty(),
		"Settlement: invalid storage destinations never fall back to unfiled")
	var old := LootSettlement.quote(g, run, {piece:"lock"})
	var newer := _report(g)
	newer.remember_gear(piece)
	_check(LootSettlement.commit(g, run, old).is_empty() and LootSettlement.commit(g, newer, old).is_empty(), "Settlement: a newer report invalidates the old token even with the same item")
	await _end(main)

func _test_settlement_rollback() -> void:
	var main := await _begin("rollback")
	var g := _game(main)
	var inv := g.player.inventory
	var run := _report(g)
	var lock := _gear(g, run, 6)
	var store := _gear(g, run, 7)
	var scrap := _gear(g, run, 8)
	var iron := ItemStack.new(ItemDB.item("iron_scrap"), ItemStack.MAX_COUNT - 1)
	inv._put(Inventory.Ref.bag("material", 0), iron)
	for i in range(1, Inventory.PAGE_SIZE):
		inv._put(Inventory.Ref.bag("material", i), ItemStack.new(ItemDB.item("slime_jelly")))
	var before := inv.to_save()
	g.save_game()
	var disk := SaveDB.read()
	var rev := inv.revision
	var plan := LootSettlement.quote(g, run, {lock:"lock", store:"store", scrap:"salvage"})
	var block := SaveDB.dir.path_join(SharedChest.HERO_NEXT)
	_check(DirAccess.make_dir_absolute(block) == OK and not plan.is_empty(), "Settlement: simulate an unwritable character stage in an isolated paired save")
	var failed := LootSettlement.commit(g, run, plan)
	DirAccess.remove_absolute(block)
	_check(failed.is_empty() and inv.revision == rev and not lock.favorite and inv.stack_at(_bag(7)) == store and inv.stack_at(_bag(8)) == scrap
		and run.disposition(scrap) == "" and run.disposition(store) == "", "Settlement: paired failure restores exact instances, dispositions and favorite state without a notification")
	_check(inv.to_save() == before and inv.cell_count("material") == Inventory.PAGE_SIZE and inv.bag.material[0] == iron and iron.count == ItemStack.MAX_COUNT - 1,
		"Settlement: rollback undoes the partial merge into the last int64 slot and the entire overflow page")
	_check(not FileAccess.file_exists(SaveDB.dir.path_join(SharedChest.FILE)) and SaveDB.read() == disk, "Settlement: failed staging publishes neither side")
	var solo := LootSettlement.quote(g, run, {lock:"lock", scrap:"salvage"})
	var marker := SaveDB.dir.path_join(SharedChest.TX)
	var file := FileAccess.open(marker, FileAccess.WRITE)
	file.store_string("invalid")
	file.close()
	g._touch_save()
	var refused := LootSettlement.commit(g, run, solo)
	DirAccess.remove_absolute(marker)
	_check(not solo.is_empty() and refused.is_empty() and inv.to_save() == before and g._save_dirty and inv.revision == rev and run.disposition(scrap) == "",
		"Settlement: a character-only save failure keeps the pending autosave and rolls back all actions")
	var retry := LootSettlement.commit(g, run, solo)
	_check(retry.get("salvaged") == 1 and lock.favorite and inv.cell_count("material") == 2 * Inventory.PAGE_SIZE and inv.bag.material[24] != null
		and inv.bag.material[24].count == retry.get("got",{}).get("iron_scrap",0) - 1 and SaveDB.read().get("player",{}).get("inventory") == inv.to_save(),
		"Settlement: retry creates one valid overflow page with the exact yield and persists all changes")
	await _end(main)
