extends "res://tests/harness.gd"
## 战斗方案按实物换装，覆盖标识的生成、坏档、回购、满包互换及试算的原子性。

const SAMPLE_UID := "0123456789abcdef01234567"

func _kit_saved(inv: Inventory) -> Dictionary:
	var raw := _sample_save()
	raw.player.inventory = inv.to_save()
	return _clean_save(raw).get("player", {}).get("inventory", {})

func _test_kit_gear_capture() -> void:
	var inv := Inventory.new()
	var sword := ItemStack.new(ItemDB.item("iron_sword"))
	var ring := ItemStack.new(ItemDB.item("copper_ring"))
	inv.equipped = {"weapon": sword, "ring": ring}
	inv.add(sword.def)
	var changes := []
	inv.changed.connect(func() -> void: changes.append(true))
	var before := inv.to_save()
	_check(not KitGear.matches(inv, {}) and KitGear.plan(inv, {}, 1).get("changes") == 2 and inv.to_save() == before and not sword.to_save().has("uid"),
		"Listing a preset leaves unmarked equipment untouched")
	seed(201)
	var expected := randi()
	seed(201)
	var gear := KitGear.capture(inv)
	_check(randi() == expected and sword.uid.length() == 24 and sword.uid.is_valid_hex_number(false)
		and ring.uid.length() == 24 and ring.uid != sword.uid and not inv.bag.equipment[0].to_save().has("uid"),
		"Only worn pieces get individual 96-bit marks without advancing combat randomness")
	_check(gear == {"weapon": {"id": "iron_sword", "uid": sword.uid}, "ring": {"id": "copper_ring", "uid": ring.uid}}
		and KitGear.valid(gear) and KitGear.matches(inv, gear) and KitGear.capture(inv) == gear and changes.is_empty(),
		"Saving twice keeps the same two references and emits no inventory signal")
	var wrong := gear.duplicate(true)
	wrong.weapon.id = "training_sword"
	_check(not KitGear.matches(inv, wrong), "A mark on a different item definition cannot match the list")
	_check(sword.split(1).uid == sword.uid and ItemStack.new(ItemDB.item("iron_scrap")).ensure_uid().is_empty(),
		"A split preserves the identity of equipment and materials remain unmarked")
	var loaded := Inventory.new()
	loaded.apply_save(_kit_saved(inv))
	_check(SaveDB.errors.is_empty() and KitGear.matches(loaded, gear) and loaded.to_save() == inv.to_save(),
		"Worn identities survive a JSON save and reload")

func _test_kit_gear_validation() -> void:
	var sword := {"id": "iron_sword", "uid": SAMPLE_UID}
	var ring := {"id": "copper_ring", "uid": SAMPLE_UID}
	var inv := Inventory.new()
	_check(KitGear.valid({}) and KitGear.matches(inv, {}) and KitGear.capture(inv).is_empty() and KitGear.valid({"weapon": sword}),
		"An empty preset explicitly leaves all equipment slots vacant")
	for bad: Variant in [null, [], {2: sword}, {"unknown": sword}, {"weapon": null}, {"weapon": []},
			{"ring": sword}, {"weapon": sword, "ring": ring}, {"weapon": {"id": "iron_sword"}},
			{"weapon": {"id": 1, "uid": SAMPLE_UID}}, {"weapon": {"id": "gone", "uid": SAMPLE_UID}},
			{"weapon": {"id": "iron_scrap", "uid": SAMPLE_UID}}, {"weapon": sword.merged({"plus": 12})}]:
		_check(not KitGear.valid(bad), "Reject a malformed or ambiguous equipment preset " + str(bad))
	for bad: Variant in [null, 1, "", SAMPLE_UID.left(23), SAMPLE_UID + "0", SAMPLE_UID.to_upper(), "-" + SAMPLE_UID.left(23), "z" + SAMPLE_UID.left(23)]:
		_check(not KitGear.valid({"weapon": {"id": "iron_sword", "uid": bad}}), "Reject an invalid equipment mark " + str(bad))
	var invalid := KitGear.plan(inv, {"ring": sword}, 1)
	_check(not invalid.get("ok", true) and invalid.get("reason") == "invalid", "Invalid presets fail before searching the bag")
	var raw := _sample_save()
	raw.player.inventory.equipped.weapon.uid = "-"
	raw.player.inventory.bag.material[0].uid = SAMPLE_UID
	var fixed: Dictionary = _clean_save(raw).get("player", {}).get("inventory", {})
	_check(SaveDB.errors.size() == 2 and fixed.get("equipped", {}).get("weapon") == {"id": "training_sword", "count": 1}
		and fixed.bag.material[0] == {"id": "slime_jelly", "count": 3}, "Invalid marks are removed without removing items")

func _test_kit_gear_swap() -> void:
	var inv := Inventory.new()
	inv.level = 8
	var sword := ItemStack.new(ItemDB.item("drop_art_blade"))
	var ring := ItemStack.new(ItemDB.item("copper_ring"))
	var coat := ItemStack.new(ItemDB.item("leather_coat"))
	inv.equipped = {"weapon": sword, "ring": ring, "top": coat}
	var gear := KitGear.capture(inv)
	var last := inv.open_rows * Inventory.TAB_GRID.x - 1
	inv.add(sword.def, last)
	inv.add(ring.def)
	inv.transfer(Inventory.Ref.equip("weapon"), Inventory.Ref.bag("equipment", 3))
	inv.transfer(Inventory.Ref.equip("ring"), Inventory.Ref.bag("equipment", last))
	var other := KitGear.capture(inv)
	var old := inv.equipped.duplicate()
	sword.plus = 4
	sword.amplify = "str"
	sword.durability = 0.0
	sword.affixes = [{"id": "hawk_eye", "value": 3, "locked": true}, {"id": "keen", "value": 2}, {"id": "shadow", "value": 1}]
	var before := inv.to_save()
	var events := []
	inv.changed.connect(func() -> void: events.append(true))
	var preview := KitGear.plan(inv, gear, inv.level)
	_check(preview.get("ok", false) and preview.get("changes") == 2 and preview.get("reason") == ""
		and not KitGear.matches(inv, gear) and KitGear.matches(inv, other) and inv.to_save() == before,
		"Two same-name swaps fit in a full bag and planning leaves all originals in place")
	KitGear.install(inv, preview)
	_check(inv.equipped == {"weapon": sword, "ring": ring, "top": coat} and inv.bag.equipment[3] == old.weapon
		and inv.bag.equipment[last] == old.ring and sword.to_save() == before.bag.equipment[3] and events.is_empty(),
		"Installation moves the exact pieces with their later reinforcement, wear and locked affix")
	_check(KitGear.matches(inv, gear) and KitGear.plan(inv, gear, inv.level).get("changes") == 0,
		"A second application would leave every slot unchanged")
	KitGear.install(inv, KitGear.plan(inv, other, inv.level))
	_check(inv.to_save() == before and events.is_empty(), "Switching back restores the entire bag and every equipped slot")

func _test_kit_gear_space() -> void:
	var inv := Inventory.new()
	var sword := ItemStack.new(ItemDB.item("iron_sword"))
	var ring := ItemStack.new(ItemDB.item("copper_ring"))
	inv.equipped.weapon = sword
	var gear := KitGear.capture(inv)
	inv.transfer(Inventory.Ref.equip("weapon"), Inventory.Ref.bag("equipment", 0))
	inv.equipped.ring = ring
	inv.add(sword.def, inv.open_rows * Inventory.TAB_GRID.x - 1)
	var before := inv.to_save()
	var full := KitGear.plan(inv, {}, 1)
	var unchanged := inv.to_save() == before
	KitGear.install(inv, full)
	_check(full.get("ok", false) and unchanged and inv.equipped.is_empty() and inv.cell_count("equipment") == 48 and inv.bag.equipment[24] == ring,
		"Removing a ring previews without mutation and installs the exact piece on a new page")
	inv.equip_from(Inventory.Ref.bag("equipment", 24))
	var swap := KitGear.plan(inv, gear, 1)
	KitGear.install(inv, swap)
	_check(swap.get("ok", false) and swap.get("changes") == 2 and inv.bag.equipment[0] == ring and inv.equipped == {"weapon": sword},
		"Equipping a weapon frees a bag slot for a different piece in the same operation")
	inv.take(Inventory.Ref.bag("equipment", 2))
	var empty := KitGear.plan(inv, {}, 1)
	KitGear.install(inv, empty)
	_check(empty.get("changes") == 1 and KitGear.matches(inv, {}) and inv.bag.equipment[2] == sword,
		"An empty preset moves all worn gear into open bag slots")

func _test_kit_gear_missing() -> void:
	var inv := Inventory.new()
	inv.level = 6
	var blade := ItemStack.new(ItemDB.item("knight_blade"))
	var ring := ItemStack.new(ItemDB.item("copper_ring"))
	inv.equipped = {"ring": ring, "weapon": blade}
	var gear := KitGear.capture(inv)
	var slot := Inventory.Ref.bag("equipment", 1)
	inv.transfer(Inventory.Ref.equip("ring"), Inventory.Ref.bag("equipment", 0))
	inv.transfer(Inventory.Ref.equip("weapon"), slot)
	var before := inv.to_save()
	var low := KitGear.plan(inv, gear, 5)
	_check(not low.get("ok", true) and low.get("reason") == "level" and low.get("item") == "knight_blade"
		and KitGear.plan(inv, gear, 6).get("ok", false) and inv.to_save() == before,
		"The supplied level gates the weapon without moving the ring that already passed")
	inv.take(slot)
	inv.add(blade.def)
	before = inv.to_save()
	var absent := KitGear.plan(inv, gear, 6)
	_check(not absent.get("ok", true) and absent.get("reason") == "missing" and absent.get("item") == "knight_blade"
		and inv.to_save() == before, "A new copy of the same blade cannot replace the lost original")
	inv.bag.equipment[1] = ItemStack.new(ItemDB.item("iron_sword"))
	inv.bag.equipment[1].uid = blade.uid
	_check(KitGear.plan(inv, gear, 6).get("reason") == "missing", "A matching mark also needs the saved item ID")

func _test_kit_gear_buyback() -> void:
	var inv := Inventory.new()
	var sword := ItemStack.new(ItemDB.item("iron_sword"))
	inv.equipped.weapon = sword
	var gear := KitGear.capture(inv)
	sword.plus = 2
	sword.durability = 11.25
	var slot := Inventory.Ref.bag("equipment", 0)
	inv.transfer(Inventory.Ref.equip("weapon"), slot)
	inv.sell("forge", slot)
	var shop := Inventory.new()
	shop.apply_save(_kit_saved(inv))
	var before := shop.to_save()
	_check(SaveDB.errors.is_empty() and before == inv.to_save() and KitGear.plan(shop, gear, 1).get("reason") == "missing"
		and shop.to_save() == before, "The shop keeps the marked weapon across saves and presets cannot buy it back")
	_check(shop.buy_back("forge", 0) == Inventory.Trade.OK and shop.stack_at(slot) != null and shop.stack_at(slot).to_save() == sword.to_save(),
		"Buying back restores the same mark and all later upgrades")
	var loaded := Inventory.new()
	loaded.apply_save(_kit_saved(shop))
	var original := loaded.stack_at(slot)
	KitGear.install(loaded, KitGear.plan(loaded, gear, 1))
	_check(SaveDB.errors.is_empty() and KitGear.matches(loaded, gear) and loaded.equipped.get("weapon") == original and loaded.stack_at(slot) == null,
		"A second reload keeps the bag identity and makes the old preset usable again")

func _test_kit_gear_duplicates() -> void:
	var inv := Inventory.new()
	var sword := ItemStack.new(ItemDB.item("iron_sword"))
	inv.equipped.weapon = sword
	var gear := KitGear.capture(inv)
	var twin := sword.split(1)
	twin.plus = 3
	inv.add_stack(twin)
	var before := inv.to_save()
	_check(not KitGear.matches(inv, gear) and KitGear.plan(inv, gear, 1).get("reason") == "invalid" and inv.to_save() == before,
		"An ambiguous live identity blocks matching and equipping without mutating either piece")
	var ring := ItemStack.new(ItemDB.item("copper_ring"))
	ring.ensure_uid()
	inv.add_stack(ring)
	inv.buyback.forge = [sword.to_save().merged({"total": 30})]
	var loaded := Inventory.new()
	loaded.apply_save(_kit_saved(inv))
	var page: Array = loaded.bag.equipment
	_check(not SaveDB.errors.is_empty() and loaded.count_of("iron_sword") == 2 and loaded.equipped.weapon.uid.is_empty()
		and page[0].uid.is_empty() and page[0].plus == 3 and page[1].uid == ring.uid
		and loaded.buyback_of("forge") == [{"id": "iron_sword", "count": 1, "total": 30}],
		"Reload clears all three copies of a repeated mark and preserves every item and unrelated mark")
	_check(KitGear.plan(loaded, gear, 1).get("reason") == "missing" and KitGear.capture(loaded) != gear
		and not KitGear.matches(loaded, gear), "Resaving repaired equipment cannot revive a stale reference")
