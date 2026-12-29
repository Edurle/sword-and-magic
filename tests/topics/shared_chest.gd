extends "res://tests/harness.gd"
## 单独的存档目录，模拟不同人物进城、断电、重放、坏仓及超大堆叠。测试不依赖其他角色档。
var _directory := ""
var _slot := ""

func _begin(tag: String) -> Node2D:
	_directory = SaveDB.dir
	_slot = SaveDB.slot
	SaveDB.dir = _directory.path_join("chest_"+tag)
	SaveDB.slot = "1"
	for path in [SharedChest.TX,SharedChest.FILE,SharedChest.BOX_NEXT,SharedChest.HERO_NEXT,"character_2.json"]:
		var file := SaveDB.dir.path_join(path)
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	return await _spawn()

func _end(main: Node2D) -> void:
	await _drop(main)
	SaveDB.dir = _directory
	SaveDB.slot = _slot

func _rare() -> ItemStack:
	var rng := RandomNumberGenerator.new()
	rng.seed = 214
	var piece := GearDB.generate(ItemDB.item("falcon_ring"),rng)
	piece.plus = 4
	piece.ensure_uid()
	piece.affixes[0].locked = true
	return piece

func _test_shared_slots() -> void:
	var main := await _begin("roles")
	var game := _game(main)
	var box := SharedChest.new()
	var inv := game.player.inventory
	var ring := _rare()
	var before := ring.to_save()
	var ref := Inventory.Ref.bag("equipment",inv.free_index("equipment"))
	inv._put(ref,ring)
	var settings := game.player.loot_filter.settings()
	settings.hide = true
	settings.stats = ["attack_speed"]
	game.player.loot_filter.apply_save(settings)
	_check(box.load_for(game) and box.move(true,ref,ring,1), "CHEST: deposit an upgraded locked item")
	_check(inv.stack_at(ref) == null and not box.move(true,ref,ring,1) and box.inventory.count_of(ring.def.id) == 1,"CHEST: stale deposit cannot copy a piece")
	var data := SaveDB.read()
	_check(SaveDB.errors.is_empty() and data.player.get("loot_filter",{}).get("hide",false) and data.player.inventory.bag.equipment[ref.index] == null,"CHEST: the same durable commit includes the hero and custom rules")
	await _drop(main)
	SaveDB.slot = "2"
	main = await _spawn()
	game = _game(main)
	inv = game.player.inventory
	_check(not game.player.loot_filter.hiding() and box.load_for(game),"CHEST: another character has independent rules and the same storage")
	var from := Inventory.Ref.bag("equipment",0)
	var stored := box.inventory.stack_at(from)
	_check(stored != null and stored.to_save() == before and box.move(false,from,stored,1),"CHEST: uid, rolls, locks and reinforcement survive a character switch")
	_check(inv.count_of(ring.def.id) == 1 and box.inventory.count_of(ring.def.id) == 0 and not box.move(false,from,stored,1),"CHEST: each original can be withdrawn only once")
	await _drop(main)
	main = await _spawn_saved()
	inv = _player(main).inventory
	var got := inv.stack_at(_ref_of(inv,ring.def.id))
	_check(got != null and got.to_save() == before and SaveDB.errors.is_empty(),"CHEST: the recipient still owns that exact item after reload")
	await _drop(main)
	SaveDB.slot = "1"
	main = await _spawn_saved()
	_check(_player(main).inventory.count_of(ring.def.id) == 0 and _player(main).loot_filter.hiding() and box.load_for(_game(main)) and box.inventory.stack_at(from) == null,"CHEST: the donor stays empty on return and retains their own filter")
	await _end(main)

func _test_shared_amounts() -> void:
	var main := await _begin("amount")
	var g := _game(main)
	var inv := g.player.inventory
	var box := SharedChest.new()
	var n := 9007199254741031
	var ore := ItemDB.item("iron_scrap")
	inv.add(ore,n)
	var ref := _ref_of(inv,ore.id)
	var original := inv.stack_at(ref)
	_check(box.load_for(g) and not box.move(true,ref,original,-1) and not box.move(true,ref,original,n+1) and not box.move(true,ref,original.split(n),1),"CHEST: reject invalid quantities and another copy of the same type")
	_check(not box.move(true,Inventory.Ref.equip("weapon"),inv.equipped.weapon,1) and original.count == n,"CHEST: cannot take an equipped piece")
	_check(box.move(true,ref,original,n-50) and inv.count_of(ore.id) == 50 and box.inventory.count_of(ore.id) == n-50,"CHEST: exact split above JSON double precision")
	var stale := SharedChest.new()
	_check(stale.load_for(g) and stale.inventory.count_of(ore.id) == n-50 and box.move(true,ref,original,25),"CHEST: a second deposit merges in the stored stack")
	var saved := Inventory.Ref.bag("material",0)
	_check(not stale.move(false,saved,stale.inventory.stack_at(saved),2) and not stale.ready and inv.count_of(ore.id) == 25,"CHEST: stale views cannot overwrite a newer revision")
	_check(box.load_for(g) and box.move(false,saved,box.inventory.stack_at(saved),n-25) and inv.count_of(ore.id) == n and inv.stack_at(ref) == original,"CHEST: exact merge across a save boundary keeps the recipient stack")
	var read := Inventory.new()
	read.apply_save(SaveDB.read().player.inventory)
	_check(read.count_of(ore.id) == n and SaveDB.errors.is_empty(),"CHEST: the character file also keeps the last decimal digit")
	await g.enter_dungeon(_test_dungeon_def(),DungeonLayout.from_cells(SINGLE,START,START))
	_check(not box.move(true,ref,original,1) and not box.load_for(g) and original.count == n,"CHEST: an old town window cannot transfer inside a dungeon")
	await _end(main)

func _test_shared_recovery() -> void:
	var main := await _begin("atomic")
	var g := _game(main)
	var box := SharedChest.new()
	var inv := g.player.inventory
	var ring := _rare()
	var src := Inventory.Ref.bag("equipment",inv.free_index("equipment"))
	inv._put(src,ring)
	var staging := SaveDB.dir.path_join(SharedChest.HERO_NEXT)
	DirAccess.make_dir_absolute(staging)
	_check(box.load_for(g) and not box.move(true,src,ring,1) and inv.stack_at(src) == ring and box.inventory.count_of(ring.def.id) == 0,"JOURNAL: failure staging the hero rolls both sides back")
	DirAccess.remove_absolute(staging)
	_check(box.move(true,src,ring,1) and not FileAccess.file_exists(SaveDB.dir.path_join(SharedChest.TX)),"JOURNAL: retry finalizes both files and clears the pending marker")
	var path := SaveDB.dir.path_join(SharedChest.FILE)
	var saved := FileAccess.get_file_as_string(path)
	# 模拟角色文件已经改名、仓库仍待改名。读第二角色时也要先完成第一角色的事务。
	DirAccess.rename_absolute(path,SaveDB.dir.path_join(SharedChest.BOX_NEXT))
	SharedChest._stage(SharedChest.TX,"1")
	SaveDB.slot = "2"
	SaveDB.read()
	_check(FileAccess.get_file_as_string(path) == saved and not FileAccess.file_exists(SaveDB.dir.path_join(SharedChest.TX)),"JOURNAL: complete another slot's interrupted transaction before a read")
	SaveDB.slot = "1"
	var bad := "{broken"
	SharedChest._stage(SharedChest.FILE,bad)
	_check(not box.load_for(g) and not box.ready and FileAccess.get_file_as_string(path) == bad,"JOURNAL: never replace corrupt storage with an empty inventory")
	SharedChest._stage(SharedChest.FILE,saved)
	_check(box.load_for(g) and box.inventory.count_of(ring.def.id) == 1,"JOURNAL: storage remains usable after recovery")
	SaveDB.erase()
	_check(box.load_for(g) and box.inventory.count_of(ring.def.id) == 1 and not SaveDB.exists(),"JOURNAL: removing a character leaves shared items intact")
	await _end(main)

func _test_bag_index() -> void:
	var inv := Inventory.new()
	var index := BagIndex.new()
	var job := "warrioress"
	var original := I18n.current()
	var key := "equipment"
	inv.add(ItemDB.item("iron_sword"),5000)
	# 单独放一把没有词条的 +4 铁剑，避免戒指的词条值本身命中 +4。
	inv.bag.equipment[318].plus = 4
	var piece := _rare()
	inv._put(Inventory.Ref.bag(key,5000),piece)
	_check(index.find(inv,key,"Iron SwoRD",job).size() == 5000 and index.find(inv,key,"iron sword ring",job).is_empty(),"FIND: multi-word intersection is case-insensitive across thousands of pieces")
	_check(index.find(inv,key,"falcon ring",job) == [5000] and index.find(inv,key,"+4",job) == [318,5000],"FIND: keeps physical indexes for name and enhancement")
	var filter := LootFilter.new()
	_check(index.find(inv,key,"",job,true,filter) == [5000],"FIND: watched-only shares the drop rules")
	filter.apply_save({"rarities":["uncommon"]})
	_check(index.find(inv,key,"iron",job,true,filter).size() == 5000,"FIND: changed rules invalidate prior watch decisions")
	I18n.set_locale("zh_CN")
	_check(index.find(inv,key,"紫装 猎鹰",job) == [5000] and index.find(inv,key,"蓝装 铁剑",job).size() == 5000,"FIND: switching language replaces previously indexed terms")
	var line := GearDB.affix_line_text(piece.affixes[0],job)
	_check(index.find(inv,key,line,job).has(5000),"FIND: actual affixes are searchable")
	inv.transfer(Inventory.Ref.bag(key,5000),Inventory.Ref.bag(key,0))
	_check(index.find(inv,key,"猎鹰",job) == [0],"FIND: after a swap even an identical query points at the actual slot")
	inv.take(Inventory.Ref.bag(key,0))
	_check(index.find(inv,key,"猎鹰",job).is_empty() and index.find(inv,"bogus","",job).is_empty(),"FIND: removals and invalid categories have no stale hits")
	I18n.set_locale(original)

func _test_shared_controls() -> void:
	var main := await _begin("controls")
	var g := _game(main)
	var inv := g.player.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	var original := inv.count_of("iron_sword")
	inv.add(ItemDB.item("iron_sword"),55)
	inv.add(ItemDB.item("iron_scrap"),150000)
	await _press("toggle_inventory")
	await _step(3)
	ui._open_panel(true)
	var panel: ChestPanel = ui._chest
	_check(panel.visible and panel._views.size() == 48 and panel._last(0) == 2,"STORE UI: fixed controls serve both sides of a three-page bag")
	panel.turn(0,3)
	panel.choose(0,1)
	_check(panel._selected != null and panel._selected.index >= 48 and not panel._submit.disabled,"STORE UI: last page selects a real slot")
	panel.transfer()
	_check(panel._submit.disabled and inv.count_of("iron_sword") == original+54 and panel._store.inventory.count_of("iron_sword") == 1,"STORE UI: the next piece cannot be submitted accidentally")
	panel.select_tab(2)
	panel._search.text = "iron_scrap"
	panel._changed("")
	panel.choose(0,0)
	panel._amount.text = "9999999999999999999"
	await _step(1)
	_check(panel._submit.disabled,"STORE UI: oversized pasted counts are not rounded or truncated into a transfer")
	panel._amount.text = "150001"
	panel._validate("")
	_check(panel._submit.disabled,"STORE UI: block excess transfers")
	panel._amount.text = "479"
	panel._validate("")
	panel.transfer()
	_check(inv.count_of("iron_scrap") == 149521 and panel._results[1] == [0],"STORE UI: both search results update after a partial deposit")
	panel.choose(1,0)
	panel._set_amount(true)
	panel.transfer()
	_check(inv.count_of("iron_scrap") == 150000 and panel._results[1].is_empty(),"STORE UI: the full-stack button merges without a cap")
	panel.close()
	await _press("toggle_inventory")
	await _end(main)

func _test_large_counter() -> void:
	var main := await _begin("counter")
	var g := _game(main)
	var inv := g.player.inventory
	inv.add(ItemDB.item("iron_sword"),1200)
	var piece := _rare()
	inv.add_stack(piece)
	var town := g.place as PlaceMap
	var west := town.place_at(Vector2i(-1,0))
	town.jump_to(west.cell)
	g.player.global_position = _npc_of(west,"Blacksmith").global_position + Vector2(70,50)
	await _step(3)
	g.open_shop("forge")
	var shop := main.get_node("ShopUI") as ShopUI
	shop._select_tab(ShopUI.Tab.SELL)
	_check(shop._browser.visible and shop.row_count() == Inventory.PAGE_SIZE and shop._end >= 50,"COUNTER: a thousand items still allocate just one page of goods")
	shop._navigate(4)
	_check(shop._page == shop._end and shop.row_count() <= Inventory.PAGE_SIZE,"COUNTER: final page reaches later items")
	shop._query.text = "falcon"
	shop._change_page(0)
	_check(shop.row_count() == 1 and shop.row(0).stack == piece,"COUNTER: search returns the actual matching sale item")
	var from := Inventory.Ref.bag("equipment",1200)
	var to := Inventory.Ref.bag("equipment",0)
	inv.transfer(from,to)
	_check(shop.row_count() == 1 and shop.row(0).stack == piece,"COUNTER: live search follows a moved ring in the same update")
	shop._select_tab(ShopUI.Tab.REROLL)
	_check(shop._query.text.is_empty() and shop.row(0).stack == piece and shop.row_count() == Inventory.PAGE_SIZE,"COUNTER: a new service resets the search and sorts rolled gear first")
	await _end(main)
