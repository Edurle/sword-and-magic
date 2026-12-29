extends "res://tests/harness.gd"
## 封孔只记每件装备的原始容量。已用的孔序、符文发现、品质、方案引用都独立读写。

func _folded(id: String, word: String, capacity := 5) -> ItemStack:
	var piece := ItemStack.new(ItemDB.item(id))
	piece.sockets = RuneWords.order(word)
	piece.socket_capacity = capacity
	piece.quality = 103
	piece.ensure_uid()
	return piece

func _test_socket_capacity_state() -> void:
	var fresh := ItemStack.new(ItemDB.item("training_sword"))
	_check(fresh.socket_capacity == 0 and fresh.max_sockets() == 3 and not fresh.to_save().has("socket_capacity"),
		"CAPACITY: fresh pieces gain no hidden holes")
	fresh.sockets = RuneWords.order("crush")
	_check(fresh.max_sockets() == 5 and not fresh.to_save().has("socket_capacity"), "CAPACITY: a natural five needs no extra field")
	var piece := _folded("training_sword", "briar")
	var saved := piece.to_save()
	_check(piece.max_sockets() == 5 and saved.get("socket_capacity") == 5 and saved.sockets == RuneWords.order("briar")
		and RuneWords.on_piece(piece) == "briar", "CAPACITY: two sealed holes neither pad nor change the active word")
	var copy := piece.split(1)
	_check(copy != piece and copy.max_sockets() == 5 and copy.to_save() == saved, "CAPACITY: split keeps identity, capacity and active materials")
	copy.sockets[1] = ""
	_check(RuneWords.on_piece(copy).is_empty() and piece.sockets == saved.sockets and RuneWords.on_piece(piece) == "briar",
		"CAPACITY: copied hole arrays are independent")
	piece.sockets.append("")
	_check(piece.max_sockets() == 5 and piece.to_save().get("socket_capacity") == 5 and saved.sockets.size() == 3,
		"CAPACITY: one restored hole does not consume the second or mutate a saved snapshot")
	piece.sockets.append("")
	_check(piece.max_sockets() == 5 and not piece.to_save().has("socket_capacity"), "CAPACITY: a fully restored item omits the extra field")
	piece.socket_capacity = 4
	_check(piece.max_sockets() == 5 and not piece.to_save().has("socket_capacity"), "CAPACITY: a smaller stale ceiling cannot remove open holes")
	var bad := _folded("iron_sword", "spring")
	_check(bad.max_sockets() == 0 and not bad.to_save().has("socket_capacity"), "CAPACITY: a non-common item cannot carry sealed holes")
	bad = _folded("leather_coat", "cleave")
	bad.legacy_roll = true
	_check(bad.max_sockets() == 0 and not bad.to_save().has("socket_capacity"), "CAPACITY: grandfathered affixes disable processing")
	bad.legacy_roll = false
	bad.sockets[0] = "unknown_ore"
	_check(bad.max_sockets() == 0, "CAPACITY: an invalid material order cannot grant usable capacity")

func _test_socket_capacity_save() -> void:
	var inv := Inventory.new()
	var weapon := _folded("training_sword", "anvil")
	var chest := _folded("leather_coat", "fork")
	var boots := _folded("leather_boots", "spring", 4)
	inv.add_stack(weapon)
	inv.add_stack(chest)
	inv.add_stack(boots)
	inv.equip_from(_ref_of(inv, weapon.def.id))
	var raw := _sample_save()
	raw.player.inventory = inv.to_save()
	_wipe_save()
	var wrote := SaveDB.write(raw)
	var clean := SaveDB.read()
	_wipe_save()
	_check(wrote and clean.get("version") == 22 and SaveDB.errors.is_empty(), "CAPACITY: the v22 disk save is clean")
	if clean.is_empty():
		return
	var restored := Inventory.new()
	restored.apply_save(clean.player.inventory)
	_check(restored.to_save() == inv.to_save() and restored.equipped.weapon.max_sockets() == 5
		and restored.equipped.weapon.sockets == RuneWords.order("anvil"), "CAPACITY: equipped three of five retains its rare material and word")
	var bag_chest := restored.stack_at(_ref_of(restored, chest.def.id))
	var bag_boots := restored.stack_at(_ref_of(restored, boots.def.id))
	_check(bag_chest != null and bag_boots != null and bag_chest.max_sockets() == 5 and bag_chest.sockets.size() == 4
		and bag_boots.max_sockets() == 4 and bag_boots.sockets.size() == 3, "CAPACITY: four of five and three of four survive together")
	var invalid := []
	for value: Variant in [null, false, "5", 0, 2, 3, 4.5, 6, INF, NAN]:
		var entry := weapon.to_save()
		entry.socket_capacity = value
		SaveDB.errors = PackedStringArray()
		var fixed: Dictionary = SaveDB._stack(entry, "capacity")
		if fixed.has("socket_capacity") or fixed.get("sockets") != weapon.sockets or fixed.get("quality") != 103 \
				or SaveDB.errors.size() != 1 or ItemStack.from_save(entry).max_sockets() != 3:
			invalid.append(value)
	_check(invalid.is_empty(), "CAPACITY: reject malformed, excessive and redundant ceilings while keeping item data " + str(invalid))
	var missing := weapon.to_save()
	missing.erase("sockets")
	_check(not SaveDB._stack(missing, "missing").has("socket_capacity") and ItemStack.from_save(missing).max_sockets() == 3,
		"CAPACITY: a ceiling without an active hole array does not manufacture holes")
	var foreign := weapon.to_save()
	foreign.id = "iron_sword"
	_check(not SaveDB._stack(foreign, "foreign").has("socket_capacity"), "CAPACITY: rejected socket arrays cannot leave capacity behind")
	var legacy := weapon.to_save()
	legacy.legacy_roll = true
	legacy.affixes = [{"id":"vigor", "value":28}]
	var old: Dictionary = SaveDB._stack(legacy, "legacy")
	_check(old.get("legacy_roll", false) and not old.has("sockets") and not old.has("socket_capacity") and ItemStack.from_save(old).max_sockets() == 0,
		"CAPACITY: a legacy white item keeps its valid lines without adopting forged capacity")
	SaveDB.sanitize(_sample_save())

func _test_socket_capacity_upgrade() -> void:
	var raw := _sample_save()
	var source: Dictionary = raw.player.inventory
	source.equipped.weapon = _folded("training_sword", "cleave").to_save()
	source.bag.equipment[0] = _folded("leather_coat", "fork").to_save()
	source.buyback.general_store[0] = _folded("leather_boots", "spring", 4).to_save()
	source.buyback.general_store[0].total = 15
	source.quick[0].socket_capacity = 5
	source.words = ["anvil"]
	for version: int in [17, 16, 15, 1]:
		raw.version = version
		var clean := _clean_save(raw)
		var inv: Dictionary = clean.player.inventory
		var removed := true
		for entry: Dictionary in [inv.equipped.weapon, inv.bag.equipment[0], inv.buyback.general_store[0], inv.quick[0]]:
			removed = removed and not entry.has("socket_capacity")
		_check(clean.version == 22 and removed and SaveDB.errors.is_empty(), "CAPACITY: discard injected ceilings throughout v%d inventories" % version)
		_check(inv.get("words", []) == (["anvil"] if version == 17 else []) and inv.equipped.weapon.get("quality", 0) == (103 if version >= 15 else 0),
			"CAPACITY: v%d retains only supported discovery and quality fields" % version)
		_check(inv.equipped.weapon.get("sockets", []) == (RuneWords.order("cleave") if version >= 16 else [])
			and inv.bag.equipment[0].get("sockets", []) == (RuneWords.order("fork") if version >= 16 else [])
			and inv.buyback.general_store[0].get("sockets", []) == (RuneWords.order("spring") if version >= 16 else []),
			"CAPACITY: v%d keeps genuine socket data without granting a larger base" % version)

func _test_socket_capacity_trade() -> void:
	var main := await _spawn()
	var p := _player(main)
	var piece := _folded("leather_boots", "spring", 4)
	var expected := piece.to_save()
	var source := Inventory.new()
	var slot := Inventory.Ref.bag("equipment", 0)
	source.add_stack(piece)
	_check(source.equip_from(slot) and source.unequip(piece.def.slot) and p.inventory.add_stack(source.take(slot)) == 1
		and source.stack_at(slot) == null, "CAPACITY: transfer a folded item after equipping it")
	var ref := _ref_of(p.inventory, piece.def.id)
	_check(ref != null and p.drop_from_inventory(ref), "CAPACITY: toss the transferred piece")
	var dropped := _ground(p.get_parent())
	_check(dropped.size() == 1 and dropped[0].stack.to_save() == expected, "CAPACITY: ground item has the original capacity and materials")
	await _step(50)
	_check(p.try_pick_up() and p.inventory.stack_at(_ref_of(p.inventory, piece.def.id)).to_save() == expected,
		"CAPACITY: picking up the item does not reroll its base")
	var sold := p.inventory.sell("forge", _ref_of(p.inventory, piece.def.id))
	_check(sold == Inventory.Trade.OK and p.inventory.buyback_of("forge")[0].get("socket_capacity") == 4,
		"CAPACITY: the shop stores the original folded capacity")
	var back := Inventory.new()
	back.apply_save(_clean_save(_game(main).progress()).player.inventory)
	var success := back.buy_back("forge", 0) == Inventory.Trade.OK
	var item := back.stack_at(_ref_of(back, piece.def.id))
	_check(success and SaveDB.errors.is_empty() and item != null and item.max_sockets() == 4 and item.to_save() == expected,
		"CAPACITY: buying back after a reload returns the same item with the same ceiling")
	await _drop(main)
