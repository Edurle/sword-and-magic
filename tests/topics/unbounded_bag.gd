extends "res://tests/harness.gd"
## 动态背包以实际下标读写。旧表的 max_stack 只标识能否堆叠。
const MAX_N := 9223372036854775807
const LARGE := 9007199254740993

func _test_bag_growth() -> void:
	var inv := Inventory.new()
	var sword := ItemDB.item("iron_sword")
	var cells := []
	for tab in ItemDB.tabs():
		cells.append(inv.cell_count(tab.id))
	_check(cells == [24, 24, 24] and inv.free_index("bad") == -1 and inv.cell_count("bad") == 0,
		"BAG: an unlocked page per tab and no allocation for an unknown tab")
	var seen := []
	var watch := func() -> void: seen.append(inv.cell_count("equipment"))
	inv.changed.connect(watch)
	inv.add(sword, 24)
	_check(inv.free_index("equipment") == 24 and inv.cell_count("equipment") == 48 and inv.free_index("equipment") == 24
		and seen == [24] and inv.cell_count("material") == 24, "BAG: probing the next free slot grows only that tab and sends no notifications")
	var unique := ItemStack.new(sword)
	unique.plus = 7
	unique.durability = 1.5
	var uid := unique.ensure_uid()
	_check(inv.add_stack(unique) == 1 and inv.stack_at(Inventory.Ref.bag("equipment", 24)) == unique and seen == [24, 48],
		"BAG: a picked-up piece crosses the page boundary by identity with one notification")
	inv.changed.disconnect(watch)
	var ok := true
	for i in range(25, 10000):
		if i % 2 == 0:
			ok = inv.add(sword) == 0 and ok
		else:
			ok = inv.add_stack(ItemStack.new(sword)) == 1 and ok
	_check(ok and inv.cell_count("equipment") == 10008 and inv.count_of("iron_sword") == 10000 and inv.free_index("equipment") == 10000
		and inv.equipment_refs(true).back().index == 9999, "BAG: ten thousand sequential grants and pickups retain addressable single-piece slots")
	var far := Inventory.Ref.bag("equipment", 9999)
	var near := Inventory.Ref.bag("equipment", 4)
	var first := inv.take(far)
	var second := inv.take(near)
	_check(inv.free_index("equipment") == 4 and inv.add_stack(first) == 1 and inv.stack_at(near) == first and inv.free_index("equipment") == 9999
		and inv.add_stack(second) == 1 and inv.stack_at(far) == second, "BAG: a lower hole opened later is reused first")
	_check(inv.transfer(Inventory.Ref.bag("equipment", 24), far) and inv.stack_at(far) == unique and inv.stack_at(far).uid == uid
		and inv.stack_at(far).plus == 7 and inv.stack_at(far).durability == 1.5, "BAG: distant swaps preserve exact rolls, wear and preset identity")
	_check(not inv.ensure_index("equipment", -1) and not inv.ensure_index("equipment", 10032) and not inv.ensure_index("equipment", 9999999)
		and inv.cell_count("equipment") == 10008, "BAG: a malformed target never allocates arbitrary empty pages")
	inv.take(near)
	inv.sort_tab("equipment")
	_check(inv.free_index("equipment") == 9999 and inv.bag.equipment.has(unique) and inv.count_of("iron_sword") == 9999,
		"BAG: sorting resets the insertion cursor and retains the unique piece")

func _test_bag_counts() -> void:
	var inv := Inventory.new()
	var potion := ItemDB.item("potion_hp_small")
	var duplicate := ItemStack.new(ItemDB.item("iron_sword"), 2)
	duplicate.ensure_uid()
	_check(inv.add_stack(duplicate) == 0 and inv.count_of("iron_sword") == 0,
		"BAG: a malformed equipment stack cannot duplicate a single preset identity")
	var first := Inventory.Ref.bag("consumable", 0)
	var second := Inventory.Ref.bag("consumable", 1)
	var quick := Inventory.Ref.quick(0)
	_check(potion.stack_limit() == MAX_N and ItemDB.item("iron_sword").stack_limit() == 1
		and inv.add(potion, MAX_N - 2) == 0 and inv.add_stack(ItemStack.new(potion, 5)) == 5
		and inv.stack_at(first).count == MAX_N and inv.stack_at(second).count == 3, "BAG: stack overflow spills only the exact remainder into a second slot")
	var total := inv.count_of(potion.id)
	var split := inv.transfer(first, quick, MAX_N - 1)
	_check(total == MAX_N and split and inv.stack_at(first).count == 1
		and inv.quick[0].count == MAX_N - 1 and inv.count_of(potion.id) == MAX_N, "BAG: huge splits and total counts across bag and quick slots never wrap")
	_check(inv.transfer(second, quick) and inv.quick[0].count == MAX_N and inv.stack_at(second).count == 2
		and not inv.transfer(first, quick) and inv.stack_at(first).count == 1, "BAG: merging onto the bar takes exactly its remaining integer headroom")
	_check(inv.transfer(quick, first) and inv.quick[0].count == 1 and inv.stack_at(first).count == MAX_N,
		"BAG: movement back to the bag leaves an exact remainder too")
	inv.sort_tab("consumable")
	_check(inv.stack_at(first).count == MAX_N and inv.stack_at(second).count == 2 and inv.count_of(potion.id) == MAX_N,
		"BAG: sorting never adds together two counts that overflow")
	_check(inv.take_items(potion.id, MAX_N) == MAX_N and inv.stack_at(quick) == null and inv.stack_at(first).count == 1
		and inv.count_of(potion.id) == 3, "BAG: subtracting a maximal order consumes quick slots first and reveals the true remainder")
	_check(inv.add(potion, MAX_N) == 0 and inv.stack_at(first).count == MAX_N and inv.stack_at(second).count == 3,
		"BAG: another grant fills the first stack then continues in the next")
	var valid := true
	for bad: Variant in [true, null, {}, [], -1, 0, 1.5, 9007199254740992.0, "", "0", "01", "+1", "-1", "3.5", "1e6", "9223372036854775808", "10000000000000000000"]:
		valid = ItemStack.decode_count(bad) == 0 and valid
	_check(valid and ItemStack.decode_count("9223372036854775807") == MAX_N and ItemStack.decode_count(3.0) == 3
		and ItemStack.encode_count(9007199254740991) is int and ItemStack.encode_count(9007199254740992) == "9007199254740992",
		"BAG: accept integral JSON values and canonical decimal strings, reject malformed or imprecise counts")

func _test_bag_trade() -> void:
	var inv := Inventory.new()
	var shop := "general_store"
	var unit := int(ShopDB.shop(shop).goods[0]["price"])
	var potion := ItemDB.item("potion_hp_small")
	var ref := Inventory.Ref.bag("consumable", 0)
	inv.gold = unit * 25001
	_check(inv.buy(shop, 0, MAX_N) == Inventory.Trade.NO_GOLD and inv.gold == unit * 25001 and inv.stack_at(ref) == null,
		"BAG: reject unaffordable purchases before multiplying the requested quantity")
	_check(inv.buy(shop, 0, 25001) == Inventory.Trade.OK and inv.gold == 0 and inv.stack_at(ref).count == 25001
		and Inventory.sale_total(inv.stack_at(ref)) == ShopDB.sell_price(potion) * 25001,
		"BAG: a purchase past the former tab capacity takes exactly the stated price and occupies a single cell")
	inv.add(potion, MAX_N - 25001)
	_check(inv.sell(shop, ref) == Inventory.Trade.OK and inv.gold == ShopDB.gold_max() and inv.stack_at(ref) == null
		and inv.buyback_of(shop)[0].total == ShopDB.gold_max() and inv.buyback_of(shop)[0].count is String and inv.buyback_of(shop)[0].count == str(MAX_N),
		"BAG: sale totals saturate at the wallet cap without overflowing the product or shortening the stack")
	var file := _sample_save()
	file.player.inventory = inv.to_save()
	var restored := Inventory.new()
	restored.apply_save(SaveDB.sanitize(JSON.parse_string(JSON.stringify(file))).player.inventory)
	_check(SaveDB.errors.is_empty() and restored.buy_back(shop, 0) == Inventory.Trade.OK and restored.gold == 0
		and restored.stack_at(ref).count == MAX_N and restored.buyback_of(shop).is_empty(),
		"BAG: after a JSON round trip buy-back restores every item at the recorded total exactly once")
	var main := await _spawn()
	var p := _player(main)
	p.level = 2
	var jelly := ItemDB.item("slime_jelly")
	var gel := QuestDB.quest("gel_for_the_smith")
	p.inventory.take_items(jelly.id, p.inventory.count_of(jelly.id))
	var accepted := p.quests.accept(gel, p.level)
	p.inventory.add(jelly, LARGE)
	_check(accepted and p.quests.is_ready(gel, p) and p.quests.active.has(gel.id) and not p.quests.is_done(gel.id)
		and p.inventory.count_of(jelly.id) == LARGE, "BAG: receiving an oversized material stack marks a manual quest ready without submitting it")
	_check(p.quests.complete(gel.id, p) == "" and p.inventory.count_of(jelly.id) == LARGE - 3 and p.quests.times_done(gel.id) == 1,
		"BAG: manually handing in the collection consumes only the required three materials")
	await _drop(main)

func _test_bag_save() -> void:
	var inv := Inventory.new()
	var piece := ItemStack.new(ItemDB.item("training_sword"))
	piece.ensure_uid()
	piece.socket_capacity = 5
	piece.plus = 3
	inv.add(ItemDB.item("iron_sword"), 73)
	inv.add_stack(piece)
	inv.take(Inventory.Ref.bag("equipment", 26))
	inv.add(ItemDB.item("slime_jelly"), MAX_N)
	inv.add(ItemDB.item("potion_hp_small"), LARGE)
	inv.transfer(Inventory.Ref.bag("consumable", 0), Inventory.Ref.quick(5))
	var file := _sample_save()
	file.player.inventory = inv.to_save()
	var raw: Dictionary = JSON.parse_string(JSON.stringify(file))
	_check(SaveDB.VERSION == 23 and not raw.player.inventory.has("expanded") and raw.player.inventory.quick[5].count is String and raw.player.inventory.quick[5].count == str(LARGE)
		and raw.player.inventory.bag.material[0].count is String and raw.player.inventory.bag.material[0].count == str(MAX_N), "BAG: the v23 writer uses decimal strings beyond exact JSON numbers")
	var clean := SaveDB.sanitize(raw)
	var restored := Inventory.new()
	restored.apply_save(clean.player.inventory)
	_check(SaveDB.errors.is_empty() and restored.to_save() == inv.to_save() and restored.cell_count("equipment") == 96
		and restored.free_index("equipment") == 26 and restored.stack_at(Inventory.Ref.bag("equipment", 73)).max_sockets() == 5,
		"BAG: sparse later pages, folded sockets, equipment identity and large counts survive a save and reload")
	raw.version = 19
	raw.player.inventory.expanded = 1
	raw.player.inventory.bag.equipment.resize(74)
	var upgraded: Dictionary = SaveDB.sanitize(raw).player.inventory
	_check(SaveDB.errors.is_empty() and not upgraded.has("expanded") and upgraded.bag.equipment.size() == 96
		and upgraded.bag.equipment[73].uid == piece.uid and upgraded.bag.equipment[23].id == "iron_sword",
		"BAG: an old unlock count is ignored and a partial page is padded without moving later equipment")
	raw.player.inventory.bag.equipment[72] = {"id":"slime_jelly", "count":4}
	raw.player.inventory.bag.equipment[71].count = str(MAX_N)
	raw.player.inventory.bag.material[0].count = "9223372036854775808"
	raw.player.inventory.quick[5].count = "3.14"
	var fixed: Dictionary = SaveDB.sanitize(raw).player.inventory
	_check(SaveDB.errors.size() == 4 and fixed.bag.equipment[72] == null and fixed.bag.equipment[71].count == 1
		and fixed.bag.material[0].count == 1 and fixed.quick[5].count == 1 and fixed.bag.equipment[73].uid == piece.uid,
		"BAG: category, non-stackable and invalid count checks still apply past the first page, with one report each")
