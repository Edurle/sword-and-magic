extends "res://tests/harness.gd"
## 白装镶嵌。覆盖概率边界、顺序组合、按实例交易、材料守恒与背包真实鼠标入口。
const TUSK := "ogre_tusk"
const IRON := "iron_scrap"
const JELLY := "slime_jelly"
const SHARD := "element_shard"

func _piece(ids: Array[String]) -> ItemStack:
	var piece := ItemStack.new(ItemDB.item("training_sword"))
	piece.sockets = ids
	return piece

func _test_white_roll() -> void:
	var white := ItemDB.item("training_sword")
	var set_piece := ItemDef.new()
	set_piece.type = ItemDef.Type.EQUIPMENT
	set_piece.rarity = "common"
	set_piece.set_id = "probe"
	_check(WhiteSockets.accepts(white) and not WhiteSockets.accepts(null) and not WhiteSockets.accepts(set_piece)
		and not WhiteSockets.accepts(ItemDB.item(IRON)) and not WhiteSockets.accepts(ItemDB.item("iron_sword")), "Sockets only fit common non-set gear")
	_check(WhiteSockets.materials().size() == 11 and WhiteSockets.errors.is_empty() and WhiteSockets.catalog().size() == 4, "Four basic and seven rare materials and all three patterns load")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(WhiteSockets.PATH))
	var issues: Array[String] = []
	raw.weights[1] -= 1
	_check(WhiteSockets.parse(raw, issues).is_empty() and not issues.is_empty(), "Socket odds must sum to one hundred")
	raw.weights[1] += 1
	raw.materials[TUSK].stat = "unknown"
	_check(WhiteSockets.parse(raw, issues).is_empty(), "Reject unavailable stat keys")
	raw.materials[TUSK].stat = "atk"
	raw.materials["potion_hp_small"] = raw.materials[TUSK]
	raw.materials.erase(TUSK)
	_check(WhiteSockets.parse(raw, issues).is_empty(), "Non-material items are excluded even if listed in the config")
	raw.materials[TUSK] = raw.materials["potion_hp_small"]
	raw.materials.erase("potion_hp_small")
	raw.recipes["unknown"] = raw.recipes.prism
	raw.recipes.erase("prism")
	_check(WhiteSockets.parse(raw, issues).is_empty(), "Unknown pattern keys cannot replace an existing pattern")
	var rng := RandomNumberGenerator.new()
	var mirror := RandomNumberGenerator.new()
	rng.seed = 208
	mirror.seed = 208
	var valid := true
	for i in 2048:
		var roll := mirror.randi_range(1, 100)
		var n := 3 if roll <= 55 else (4 if roll <= 87 else 5)
		var holes := WhiteSockets.roll(rng)
		if holes.size() != n or holes.count("") != n:
			valid = false
	_check(valid, "Seeded socket counts follow the exact 55/32/13 distribution and all start empty")
	issues.clear()
	var reject := func(reason: String) -> void: issues.append(reason)
	_check(WhiteSockets.fix(white, [TUSK, "", IRON], reject) == [TUSK, "", IRON] and issues.is_empty(), "Read a valid socket order without warnings")
	_check(WhiteSockets.fix(white, [JELLY, 3, "potion_hp_small", SHARD], reject) == [JELLY, "", "", SHARD] and issues.size() == 2, "Invalid materials never shift valid sockets")
	_check(WhiteSockets.fix(white, ["", ""], reject).is_empty() and WhiteSockets.fix(white, ["", "", "", "", "", ""], reject).is_empty()
		and WhiteSockets.fix(white, null, reject).is_empty() and WhiteSockets.fix(set_piece, [IRON, IRON, IRON], reject).is_empty(), "Reject impossible slot counts, malformed values and set gear")
	var legacy := _piece([TUSK, IRON, JELLY])
	legacy.legacy_roll = true
	_check(not WhiteSockets.can_open(legacy) and WhiteSockets.stats(legacy).is_empty(), "Old rolled gear cannot double dip into sockets")
	legacy.legacy_roll = false
	legacy.affixes.append({"id": "probe"})
	_check(not WhiteSockets.can_open(legacy), "Even a stray affix blocks sockets")

func _test_white_patterns() -> void:
	var piece := _piece(["", "", "", "", ""])
	_check(not WhiteSockets.occupied(piece) and WhiteSockets.stats(piece).is_empty(), "Blank holes give no bonuses")
	piece.sockets = [TUSK, TUSK, TUSK, TUSK, TUSK]
	_check(WhiteSockets.stats(piece) == {"atk": 10, "basic": 4}, "An unbroken five gives one Chorus and no Mirror")
	piece.sockets = [IRON, TUSK, "", SHARD, IRON]
	_check(WhiteSockets.stats(piece) == {"atk": 2, "matk": 2, "def": 10}, "No pattern can span an empty slot")
	piece.sockets = [IRON, JELLY, "", JELLY, IRON]
	_check(WhiteSockets.patterns(piece.sockets).is_empty(), "Mirror needs a filled center")
	piece.sockets = [TUSK, JELLY, SHARD, JELLY, TUSK]
	_check(WhiteSockets.stats(piece) == {"atk": 4, "matk": 2, "hp": 36, "cd_recovery": 3, "skill": 3}, "An ABCBA pattern pays Prism once and stacks Mirror")
	_check(WhiteSockets.lines(piece).size() == 6, "Tooltip summarizes each distinct material and both patterns")
	piece.sockets = [IRON, TUSK, TUSK, TUSK, IRON]
	_check(WhiteSockets.stats(piece) == {"atk": 6, "def": 10, "basic": 4, "skill": 3}, "ABBBA combines Chorus and Mirror without Prism")
	piece.sockets = [TUSK, TUSK, TUSK, JELLY, IRON]
	_check(WhiteSockets.patterns(piece.sockets) == ["match", "prism"], "Overlapping runs can trigger two distinct patterns on a single piece")
	piece.sockets = [IRON, JELLY, IRON, TUSK, IRON]
	_check(WhiteSockets.patterns(piece.sockets) == ["prism"], "A palindrome must match both inner and outer pairs")
	piece.sockets = [IRON, JELLY, IRON, JELLY, TUSK]
	_check(WhiteSockets.patterns(piece.sockets) == ["prism"], "A mismatched outer pair breaks Mirror")
	piece.durability = 0
	_check(WhiteSockets.stats(piece).is_empty() and WhiteSockets.occupied(piece), "Broken gear loses bonuses without losing its materials")

func _test_white_trade() -> void:
	var inv := Inventory.new()
	var piece := _piece(["", "", ""])
	var ref := Inventory.Ref.bag("equipment", 0)
	inv.add_stack(piece)
	inv.add(ItemDB.item(TUSK), 2)
	inv.add(ItemDB.item(JELLY))
	var changes: Array[int] = []
	inv.changed.connect(func() -> void: changes.append(1))
	_check(not WhiteSockets.change(inv, ref, piece, -1, TUSK) and not WhiteSockets.change(inv, ref, piece, 3, TUSK)
		and not WhiteSockets.change(inv, ref, piece, 1, SHARD) and not WhiteSockets.change(inv, ref, piece, 1, "probe")
		and changes.is_empty(), "Invalid actions leave the bag untouched")
	_check(WhiteSockets.change(inv, ref, piece, 1, TUSK) and inv.count_of(TUSK) == 1 and piece.sockets[1] == TUSK
		and changes.size() == 1, "Inserting consumes exactly one material in one change")
	_check(not WhiteSockets.change(inv, ref, piece, 1, TUSK) and changes.size() == 1, "Identical replacements are a no-op")
	_check(WhiteSockets.change(inv, ref, piece, 1, JELLY) and changes.size() == 2 and inv.count_of(JELLY) == 0 and inv.count_of(TUSK) == 2, "Replacing refunds exactly one old material")
	_check(WhiteSockets.occupied(piece) and inv.disassemble(ref).result == Inventory.Forge.CANNOT and inv.stack_at(ref) == piece,
		"Even one filled slot protects the item against dismantling")
	var saved := inv.to_save()
	var fresh := Inventory.new()
	fresh.apply_save(saved)
	var copy := fresh.stack_at(ref)
	_check(copy.sockets == ["", JELLY, ""] and WhiteSockets.change(fresh, ref, copy, 0, TUSK) and piece.sockets[0] == "", "Socket order survives a save without aliasing either copy")
	_check(inv.sell("forge", ref) == Inventory.Trade.OK and not WhiteSockets.change(inv, ref, piece, 1, "") and inv.count_of(JELLY) == 0, "Sold gear cannot be reached through a stale socket target")
	_check(inv.buy_back("forge", 0) == Inventory.Trade.OK and inv.stack_at(ref).sockets == ["", JELLY, ""]
		and not WhiteSockets.change(inv, ref, piece, 1, ""), "Buyback restores the original order in a new instance")
	var bought := inv.stack_at(ref)
	bought.durability = 0
	_check(not WhiteSockets.change(inv, ref, bought, 0, TUSK) and WhiteSockets.change(inv, ref, bought, 1, "") and inv.count_of(JELLY) == 1,
		"Broken pieces allow recovering materials but cannot receive new ones")
	_check(not WhiteSockets.change(inv, ref, bought, 1, "") and inv.count_of(JELLY) == 1, "No second refund from an empty socket")

func _test_white_space() -> void:
	var inv := Inventory.new()
	var piece := _piece([JELLY, "", ""])
	var ref := Inventory.Ref.bag("equipment", 0)
	inv.add_stack(piece)
	var iron := ItemDB.item(IRON)
	for i in Inventory.PAGE_SIZE - 1:
		inv._put(Inventory.Ref.bag("material", i), ItemStack.new(iron, iron.max_stack))
	inv.add(ItemDB.item(TUSK), 2)
	_check(WhiteSockets.change(inv, ref, piece, 0, "") and inv.cell_count("material") == 48 and inv.count_of(JELLY) == 1
		and inv.count_of(TUSK) == 2, "A refund opens the next page and leaves existing materials intact")
	_check(WhiteSockets.change(inv, ref, piece, 0, TUSK) and inv.count_of(TUSK) == 1 and WhiteSockets.change(inv, ref, piece, 0, "")
		and inv.count_of(TUSK) == 2 and inv.count_of(JELLY) == 1, "Socketing and recovering a tusk conserve both materials across pages")
	inv.take_items(TUSK, 1)
	_check(WhiteSockets.change(inv, ref, piece, 0, TUSK) and inv.count_of(TUSK) == 0 and inv.count_of(JELLY) == 1
		and piece.sockets[0] == TUSK, "A one-item stack can trade its last slot for the refunded material")

func _test_white_panel() -> void:
	var main := await _spawn()
	var p := _game(main).player
	var ui: CanvasLayer = main.get_node("ItemUI")
	var inv := p.inventory
	var worn := Inventory.Ref.equip("weapon")
	var piece := _piece(["", "", "", "", ""])
	inv._put(worn, piece)
	inv.add(ItemDB.item(TUSK))
	await _press("toggle_inventory")
	var panel: SocketPanel = ui._socket_panel
	var atk := int(p.stat_bonuses.get("atk", 0))
	await _mouse_click(ui.slot_view(worn).get_global_rect().get_center(), MOUSE_BUTTON_RIGHT, true)
	_check(panel.visible and inv.stack_at(worn) == piece and not ui._tooltip.visible and UiWindow.pinned() == UiWindow.find("inventory"), "Shift-right-click opens a pinned panel without taking the weapon off")
	await _mouse_click(panel._holes[3].get_global_rect().get_center())
	await _mouse_click(panel._choices[TUSK].get_global_rect().get_center())
	_check(panel._index == 3 and not panel._apply.disabled and piece.sockets[3] == "" and inv.count_of(TUSK) == 1, "Selecting previews a material without spending it")
	await _mouse_click(panel._apply.get_global_rect().get_center())
	_check(piece.sockets[3] == TUSK and p.stat_bonuses.atk == atk + 2 and inv.count_of(TUSK) == 0 and panel._index == 4, "Confirm updates live stats and advances to the next free slot")
	panel.select_material(TUSK)
	_check(panel._apply.disabled and panel._hint != "", "Missing materials can be previewed but not inserted")
	await _press("ui_cancel")
	_check(not panel.visible and ui.is_open() and UiWindow.pinned() == null, "Esc dismisses only the socket panel")
	await _mouse_click(ui.slot_view(worn).get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	var ref := Inventory.Ref.bag("equipment", 4)
	_check(inv.stack_at(ref) == piece and not panel.visible, "Ordinary right-click still unequips")
	await _mouse_click(ui.slot_view(ref).get_global_rect().get_center(), MOUSE_BUTTON_RIGHT, true)
	_check(panel.visible, "A bag item can also open the socket panel")
	await _mouse_click(panel._holes[3].get_global_rect().get_center())
	await _mouse_click(panel._recover.get_global_rect().get_center())
	_check(piece.sockets[3] == "" and inv.count_of(TUSK) == 1 and panel._recover.disabled, "The recover button returns the material to the bag once")
	await _press("toggle_inventory")
	_check(not panel.visible and ui.is_open(), "The inventory hotkey also dismisses the modal first")
	await _mouse_click(ui.slot_view(ref).get_global_rect().get_center(), MOUSE_BUTTON_RIGHT, true)
	inv.take(ref)
	_check(not panel.visible and UiWindow.pinned() == null, "Removing an open target closes the modal and releases the window")
	await _drop(main)
