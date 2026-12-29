extends "res://tests/harness.gd"
## 掉落、重铸、存读档和展示共用同一套分级约束。遍历正式装备，不另造通用样品。
func _dice() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 208
	return rng

func _test_grade_pools() -> void:
	var blue := {}
	var violet := {}
	var covered := {}
	var valid := true
	for id: String in ItemDB.ids():
		var def := ItemDB.item(id)
		if not GearDB.variable(def) or def.rarity not in ["common", "uncommon", "rare"]:
			continue
		var pool := GearDB.affix_pool_for(def)
		var span := GearDB.line_range(def)
		covered[def.rarity] = covered.get(def.rarity, 0) + 1
		match def.rarity:
			"common":
				valid = valid and span == Vector2i.ZERO and pool.is_empty()
			"uncommon":
				valid = valid and span == Vector2i(3,5) and pool.size() >= 5
				for e: Dictionary in pool:
					blue[e.id] = true
					valid = valid and not GearDB.mechanic(e.stat)
			"rare":
				valid = valid and span == Vector2i(2,3) and pool.any(func(e: Dictionary) -> bool: return GearDB.mechanic(e.stat))
				for e: Dictionary in pool:
					violet[e.id] = true
	_check(valid and covered == {"common":20, "uncommon":12, "rare":15}, "TIERS: all 47 white, blue and rare bases have the intended pools and budgets")
	_check(blue.size() == 16 and blue.has("windsteel") and blue.has("blue_chime") and violet.has("art_edge") and violet.has("surge_chain") and violet.has("pact_steady"), "TIERS: secondary stats are blue, class skills, triggers and pacts available on purple")
	_check(not blue.keys().any(func(id: String) -> bool: return violet.has(id)), "TIERS: no overlap in the blue and purple pools")

func _test_grade_bands() -> void:
	var def := ItemDB.item("iron_sword")
	var rng := _dice()
	var speed := GearDB.affix_entry("windsteel")
	var all := true
	var levels := {}
	var sizes := {}
	var perfect := false
	for row: Dictionary in GearDB.affix_pool_for(def):
		var limited := GearDB.roll_range(row,def)
		var full := GearDB.affix_range(row,def.level)
		all = all and limited.x == full.x and limited.y < full.y and GearDB.affix_tier(row,def,limited.y) == 2 and GearDB.affix_tier(row,def,limited.y+1) == 3
	_check(all and GearDB.roll_range(speed,def) == Vector2i(4,8), "TIERS: the very first T3 value is excluded from every blue stat")
	for i in 120:
		var piece := HuntDB.gear(def.id,rng,3)
		sizes[piece.affixes.size()] = true
		all = all and GearDB.affix_perfect(piece.affixes[0],def)
		for line in piece.affixes:
			var row := GearDB.affix_entry(line.id)
			var tier := GearDB.affix_tier(row,def,line.value)
			levels[tier] = true
			all = all and GearDB.affix_caption(line,def).contains("T%d · " % tier)
			if line.id == "windsteel" and line.value == 8:
				perfect = GearDB.affix_perfect(line,def)
	_check(all and sizes.has_all([3,4,5]) and sizes.size() == 3 and levels == {1:true,2:true} and perfect, "TIERS: targeted high difficulty and tooltip both cap at real attainable T2 values")
	var copy := GearDB.generate(def,rng)
	copy.affixes[0].locked = true
	var saved := copy.affixes[0].duplicate()
	for i in 80:
		copy.affixes = GearDB.reroll_affixes(copy,rng).lines
		for line in copy.affixes:
			var row := GearDB.affix_entry(line.id)
			all = all and row in GearDB.affix_pool_for(def) and GearDB.affix_tier(row,def,line.value) <= 2
	_check(all and saved == copy.affixes[0], "TIERS: blue reforges obey the same ceiling and preserve the lock")

func _test_grade_mechanic() -> void:
	var rng := _dice()
	var legal := true
	var higher := false
	var natural := true
	var replaces := false
	for id: String in ItemDB.ids():
		var def := ItemDB.item(id)
		if def.rarity != "rare" or not GearDB.variable(def):
			continue
		for i in 20:
			var piece := GearDB.generate(def,rng)
			var present := func(line: Dictionary) -> bool: return GearDB.mechanic(GearDB.affix_entry(line.id).stat)
			natural = natural and piece.affixes.any(present)
			for line in piece.affixes:
				if not present.call(line):
					line.locked = true
				elif GearDB.affix_tier(GearDB.affix_entry(line.id),def,line.value) == 3:
					higher = higher or GearDB.affix_caption(line,def).contains("T3 · ")
			var fresh: Array[Dictionary] = GearDB.reroll_affixes(piece,rng).lines
			legal = legal and fresh.any(present) and fresh.size() == piece.affixes.size()
			for j in piece.affixes.size():
				if piece.affixes[j].get("locked",false):
					legal = legal and piece.affixes[j] == fresh[j]
				else:
					replaces = replaces or fresh[j].id != piece.affixes[j].id
	_check(natural and higher, "TIERS: a mechanic on every new rare including T3 rolls")
	_check(legal and replaces, "TIERS: reroll never loses the last mechanic or spends a locked line")

func _test_grade_epics() -> void:
	var rng := _dice()
	var variation := true
	var identity := true
	var names := {}
	var count := 0
	var fixed := true
	for id: String in ItemDB.ids():
		var def := ItemDB.item(id)
		if def.type != ItemDef.Type.EQUIPMENT or def.rarity != "epic":
			continue
		count += 1
		var name := EpicMarks.title(def)
		var span := EpicMarks.bounds(def)
		names[name] = true
		var template := GearDB.sample(def)
		var seen := {}
		var first := {}
		var second := {}
		identity = identity and GearDB.signature(def) and name != "" and template.epic_roll == span.x and template.affixes.size() == 2
		for i in 12:
			var piece := GearDB.generate(def,rng)
			if piece.affixes.size() != 2 or template.affixes.size() != 2:
				fixed = false
				continue
			fixed = fixed and piece.affixes[0].id == template.affixes[0].id and piece.affixes[1].id == template.affixes[1].id
			fixed = fixed and piece.epic_roll >= span.x and piece.epic_roll <= span.y and piece.quality == 0
			first[piece.affixes[0].value] = true
			second[piece.affixes[1].value] = true
			seen[piece.epic_roll] = true
		variation = variation and seen.size() > 1 and first.size() > 1 and second.size() > 1
	_check(identity and names.size() == 62 and count == 62, "TIERS: each epic has one exclusive title, lower-bound trial and fixed pair")
	_check(fixed and variation, "TIERS: testing all epics confirms three independent variable values and no affix shuffle")
	var old_pairs := GearDB._epic_pairs.duplicate(true)
	var old_errors := GearDB.errors.duplicate()
	GearDB._parse_pairs({"shoes":["haste","haste"], "ring":["vigor","art_crit"], "belt":["frost","mana"], "not_a_slot":[]})
	_check(old_pairs == GearDB._epic_pairs and GearDB.errors.size() == old_errors.size() + 4, "TIERS: bad pairs cannot replace valid ones")
	GearDB.errors = old_errors
	GearDB._epic_pairs = old_pairs

func _test_grade_forge() -> void:
	var piece := HuntDB.gear("trophy_forest_trail",_dice(),3)
	var ref := Inventory.Ref.bag("equipment",0)
	var inv := Inventory.new()
	inv.add_stack(piece)
	inv.add_gold(100000)
	inv.add(ItemDB.item("element_shard"),200)
	var mark := piece.epic_roll
	var rng := _dice()
	var original := piece.affixes[0].value as int
	var ok := inv.set_affix_lock(ref,0,true)
	var values := {}
	for i in 16:
		var result := inv.reroll_affixes(ref,rng)
		ok = ok and result.result == Inventory.Forge.OK and result.changed == 1 and piece.epic_roll == mark
		ok = ok and piece.affixes[0].id == "frost" and piece.affixes[0].value == original and piece.affixes[1].id == "keen"
		values[piece.affixes[1].value] = true
	_check(ok and original == 9 and values.size() > 1, "TIERS: targeted floor applies to first supporting stat, never rerolls mark or locked stat")
	var saved := piece.to_save()
	var raw := _sample_save()
	raw.player.inventory = inv.to_save()
	var clean := _clean_save(raw)
	var next := Inventory.new()
	next.apply_save(clean.player.inventory)
	_check(SaveDB.errors.is_empty() and piece.split(1).to_save() == saved and next.stack_at(ref).to_save() == saved, "TIERS: exact epic power survives copy and JSON")
	inv.equipped.bracelet = next.stack_at(ref)
	var key := EpicMarks.PREFIX + piece.def.id
	_check(inv.stat_totals().get(key) == mark, "TIERS: equipped mark is in combat totals")
	var sword := GearDB.sample(ItemDB.item("ember_blade"))
	inv.equipped.weapon = sword
	sword.durability = 0
	_check(sword.is_broken() and not inv.stat_totals().has(EpicMarks.PREFIX + sword.def.id) and inv.stat_totals().has(key), "TIERS: broken weapon mark is dormant while the undamaged bangle stays active")

func _test_grade_previous() -> void:
	var raw := _sample_save()
	raw.version = 15
	var saved: Dictionary = raw.player.inventory
	saved.bag.equipment[0].quality = 106
	saved.bag.equipment[0].affixes = [{"id":"windsteel","value":10,"locked":true},{"id":"art_edge","value":2}]
	saved.equipped.weapon.affixes = [{"id":"vigor","value":28}]
	saved.buyback.general_store[0] = {"id":"ember_blade","count":1,"total":45,"affixes":[{"id":"vigor","value":29},{"id":"mana","value":14},{"id":"keen","value":3}]}
	var clean := _clean_save(raw)
	var inv := Inventory.new()
	inv.apply_save(clean.player.inventory)
	var ref := Inventory.Ref.bag("equipment",0)
	var blue := inv.stack_at(ref)
	var white: ItemStack = inv.equipped.weapon
	_check(clean.version == 20 and SaveDB.errors.is_empty() and blue.legacy_roll and blue.quality == 106 and blue.affixes[0].value == 10 and blue.affixes[0].locked and blue.affixes[1].id == "art_edge", "TIERS: v15 preserves old special blue lines above the new ceiling")
	_check(white.legacy_roll and white.affix_stats().hp == 28 and white.sockets.is_empty() and not WhiteSockets.can_open(white) and inv.equipped.top.sockets.size() == 3, "TIERS: v15 whites keep rolled lines or receive sockets, never both")
	var original := inv.to_save()
	_check(inv.reroll_affixes(ref).result == Inventory.Forge.CANNOT and inv.to_save() == original and GearDB.reroll_affixes(blue).changed == 0, "TIERS: a legacy piece cannot be silently replaced")
	_check(inv.buy_back("general_store",0) == Inventory.Trade.OK, "TIERS: old buyback is reclaimable")
	var epic := inv.stack_at(Inventory.Ref.bag("equipment",2))
	_check(epic.legacy_roll and epic.affixes.size() == 3 and epic.epic_roll == EpicMarks.bounds(epic.def).x, "TIERS: old epic retains all lines and receives the minimum mark")
	clean.player.inventory = inv.to_save()
	var copy := Inventory.new()
	copy.apply_save(_clean_save(clean).player.inventory)
	_check(SaveDB.errors.is_empty() and copy.to_save() == inv.to_save(), "TIERS: the next save and load preserve every grandfathered roll")

func _test_grade_repair() -> void:
	SaveDB.errors = PackedStringArray()
	var clipped := SaveDB._stack({"id":"iron_sword","affixes":[{"id":"windsteel","value":10},{"id":"art_edge","value":2}],"sockets":["","",""],"epic_roll":9},"x") as Dictionary
	_check(clipped.get("affixes") == [{"id":"windsteel","value":8,"locked":false}] and not clipped.has("sockets") and not clipped.has("epic_roll") and SaveDB.errors.size() == 4, "TIERS: invalid new blue cannot equip a mark, sockets, T3 or a rare technique")
	var wrong := SaveDB._stack({"id":"ember_blade","epic_roll":999,"affixes":[{"id":"keen","value":3},{"id":"haste","value":2}]},"x") as Dictionary
	_check(wrong.epic_roll == 17 and wrong.affixes[0].id == "might" and wrong.affixes[0].value == 2 and wrong.affixes[1].id == "haste" and wrong.affixes[1].value == 2, "TIERS: epic marks and missing lines resolve against their own base")
	var white := SaveDB._stack({"id":"training_sword","sockets":["slime_jelly","bogus","ogre_tusk"],"affixes":[{"id":"vigor","value":10}]},"x") as Dictionary
	_check(white.sockets == ["slime_jelly","","ogre_tusk"] and not white.has("affixes"), "TIERS: keep socket order when rejecting an invalid gem and extra affix")
	var dummy := GearDB.generate(ItemDB.item("iron_sword"),_dice())
	dummy.epic_roll = 50
	_check(EpicMarks.stats(dummy).is_empty(), "TIERS: combat cannot use a mark on another rarity")
	SaveDB.sanitize(_sample_save())

func _test_grade_sockets() -> void:
	var piece := ItemStack.new(ItemDB.item("training_sword"))
	piece.sockets = ["ogre_tusk","slime_jelly","element_shard","slime_jelly","ogre_tusk"]
	var inv := Inventory.new()
	inv.add_stack(piece)
	inv.add_gold(500000)
	inv.add(ItemDB.item("iron_scrap"),300)
	inv.add(ItemDB.item("element_shard"),300)
	var ref := Inventory.Ref.bag("equipment",0)
	for level in GearDB.max_plus("weapon"):
		if GearDB.enhance_step("weapon",level).fail == GearDB.Fail.BREAK:
			piece.plus = level
			break
	var before := inv.to_save()
	var rng := _dice()
	var state := rng.state
	_check(piece.plus > 0 and inv.enhance(ref,rng).result == Inventory.Forge.CANNOT and inv.disassemble(ref,rng).result == Inventory.Forge.CANNOT and rng.state == state and before == inv.to_save(), "TIERS: salvage and break-risk forge refuse occupied sockets before charging or rolling")
	var raw := _sample_save()
	raw.player.inventory = inv.to_save()
	var copy := Inventory.new()
	copy.apply_save(_clean_save(raw).player.inventory)
	var other := copy.stack_at(ref)
	var fork := piece.split(1)
	fork.sockets[0] = ""
	_check(SaveDB.errors.is_empty() and fork.sockets != piece.sockets and piece.sockets == other.sockets and WhiteSockets.patterns(other.sockets).size() == 2, "TIERS: exact five-slot pattern survives a JSON round trip and copy is isolated")
	var floor_item := GroundItem.new()
	floor_item.stack = piece
	_check(floor_item.caption().suffix.contains(I18n.f("%d sockets",[5])), "TIERS: a five socket drop advertises its count")
	floor_item.stack = GearDB.sample(ItemDB.item("ember_blade"))
	_check(floor_item.caption().suffix.contains(EpicMarks.title(floor_item.stack.def)), "TIERS: the exclusive mark appears before pickup")
	floor_item.free()
