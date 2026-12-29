extends "res://tests/harness.gd"
## 随机品质独立于词条、强化与刻印，覆盖图鉴区间、装备比较、回购、旧档和异常字段。

func _test_gear_quality_bounds() -> void:
	var blade := ItemDB.item("knight_blade")
	var stack := ItemStack.new(blade)
	_check(ItemStack.base_range(blade, "atk") == Vector2i(34, 42) and ItemStack.base_range(blade, "str") == Vector2i(5, 7)
			and ItemStack.base_range(blade, "attack_speed") == Vector2i(10, 10), "QUALITY: large stats round, small stats can vary, percentages stay fixed")
	stack.quality = 90
	var low := stack.base_stats()
	stack.quality = 110
	var high := stack.base_stats()
	_check(low.atk == 34 and low.hp == 18 and low.str == 5 and high.atk == 42 and high.hp == 22 and high.str == 7
			and high.attack_speed == 10 and blade.stats.atk == 38, "QUALITY: one grade scales all eligible stats together and leaves the template intact")
	var probe := ItemDef.new()
	probe.type = ItemDef.Type.EQUIPMENT
	probe.rarity = "rare"
	probe.stats = {"def": 1, "mdef": 5, "mp": 0, "spi": -2, "matk": 4.5, "res_ice": 22, "rush_lift": 500}
	var piece := ItemStack.new(probe)
	piece.quality = 90
	var stats := piece.base_stats()
	_check(stats.def == 1 and stats.mdef == 4 and stats.mp == 0 and stats.spi == -2 and stats.matk == 4.5 and stats.res_ice == 22
			and stats.rush_lift == 500 and ItemStack.base_range(probe, "def") == Vector2i(1, 2), "QUALITY: minimum one, no changes to fractional stats, penalties, resists or mechanics")

func _test_gear_quality_rolls() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 24893
	var state := rng.state
	for id: String in ["trophy_forest_trail", "fault_focus", "falcon_ring", "launch_boots", "potion_hp_small"]:
		var fixed := ItemStack.new(ItemDB.item(id))
		fixed.roll_quality(rng)
		_check(fixed.quality == 0 and not fixed.to_save().has("quality") and rng.state == state, "QUALITY: no draw for epic, set or non-scaling item " + id)
	var expected := RandomNumberGenerator.new()
	expected.seed = rng.seed
	for id: String in ["training_sword", "iron_sword", "knight_blade", "bell_axe", "worldbreaker"]:
		var gear := ItemStack.new(ItemDB.item(id))
		gear.roll_quality(rng)
		_check(gear.quality == expected.randi_range(90, 110) and rng.state == expected.state, "QUALITY: exactly one seeded roll per eligible piece " + id)

func _test_gear_quality_sum() -> void:
	var inv := Inventory.new()
	var gear := ItemStack.new(ItemDB.item("knight_blade"))
	gear.quality = 110
	gear.affixes.append({"id": "vigor", "value": 40})
	inv.equipped.weapon = gear
	var totals := inv.stat_totals()
	var other := gear.split(1)
	other.quality = 90
	var delta := inv.equip_delta(other)
	_check(totals.atk == 42 and totals.hp == 62 and totals.str == 7 and totals.attack_speed == 10, "QUALITY: affixes are added after quality and never scaled")
	_check(delta.get("atk") == -8 and delta.get("hp") == -4 and delta.get("str") == -2 and not delta.has("attack_speed") and gear.quality == 110,
			"QUALITY: same item comparison uses each copy's own roll")
	gear.durability = 0.0
	_check(inv.stat_totals().is_empty(), "QUALITY: broken items contribute neither quality nor affixes")

func _test_gear_quality_save() -> void:
	var raw := _sample_save()
	var inventory: Dictionary = raw.player.inventory
	inventory.bag.equipment[0].quality = 100
	inventory.equipped.weapon.quality = 90
	inventory.buyback.general_store[0].quality = 110
	var clean := _clean_save(raw)
	var inv := Inventory.new()
	inv.apply_save(clean.player.inventory)
	_check(clean.version == 22 and SaveDB.errors.is_empty() and inv.bag.equipment[0].quality == 100 and inv.equipped.weapon.quality == 90,
			"QUALITY: v22 JSON preserves ordinary and low rolls in the bag and equipment slots")
	_check(inv.buy_back("general_store", 0) == Inventory.Trade.OK and inv.bag.equipment[2].quality == 110, "QUALITY: reclaimed items keep their original grade")
	var restored: ItemStack = inv.bag.equipment[2]
	_check(restored.split(1).to_save().get("quality") == 110 and restored.base_stats().atk == 9, "QUALITY: a split and subsequent save keep the roll")

func _test_gear_quality_reject() -> void:
	for value: Variant in [89, 111, true, "110", 100.25, null, INF, NAN]:
		var entry: Dictionary = SaveDB._stack({"id": "iron_sword", "quality": value, "durability": 7}, "quality")
		_check(not entry.has("quality") and entry.get("durability") == 7, "QUALITY: invalid grades are removed without changing other data")
	for id: String in ["fault_focus", "trophy_forest_trail", "falcon_ring", "potion_hp_small"]:
		var entry: Dictionary = SaveDB._stack({"id": id, "quality": 110}, "quality")
		_check(not entry.has("quality") and entry.get("id") == id, "QUALITY: ineligible items cannot acquire forged grades " + id)
	SaveDB.sanitize(_sample_save())

func _test_gear_quality_migrate() -> void:
	for version: int in [1, 14]:
		var raw := _sample_save()
		raw.version = version
		raw.player.inventory.bag.equipment[0] = {"id": "knight_blade", "quality": 110, "affixes": [{"id": "vigor", "value": 40}]}
		raw.player.inventory.equipped.weapon.quality = 90
		raw.player.inventory.buyback.general_store[0].quality = 110
		var saved: Dictionary = _clean_save(raw).player.inventory
		var gear := ItemStack.from_save(saved.bag.equipment[0])
		_check(gear.quality == 0 and gear.base_stats().atk == 38 and gear.affix_stats().get("hp") == 40 and not gear.to_save().has("quality"),
				"QUALITY: pre-v15 items keep their original stats and legal affixes")
		_check(not saved.equipped.weapon.has("quality") and not saved.buyback.general_store[0].has("quality") and SaveDB.errors.is_empty(),
				"QUALITY: legacy worn and sold gear ignores forged grades")
