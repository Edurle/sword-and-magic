extends "res://tests/harness.gd"
## 收藏保护装备实例，不能用同名装备的状态代替。安全加工仍可用，消耗事务失败不得扣款、推进随机数或发通知。

func _favorite_blade() -> ItemStack:
	var piece := ItemStack.new(ItemDB.item("knight_blade"))
	piece.affixes = [{"id":"surge_chain", "value":75, "locked":false}, {"id":"might", "value":7, "locked":false}]
	return piece

func _test_favorite_lock() -> void:
	var inv := Inventory.new()
	inv.level = 30
	var piece := _favorite_blade()
	var twin := _favorite_blade()
	var a := Inventory.Ref.bag("equipment", 0)
	var b := Inventory.Ref.bag("equipment", 1)
	var worn := Inventory.Ref.equip("weapon")
	inv.add_stack(piece)
	inv.add_stack(twin)
	inv.add(ItemDB.item("slime_jelly"))
	inv._put(Inventory.Ref.quick(0), ItemStack.new(ItemDB.item("potion_hp_small")))
	var start := inv.revision
	_check(not inv.set_favorite(null, true) and not inv.set_favorite(worn, true) and not inv.set_favorite(Inventory.Ref.bag("equipment", 100), true)
		and not inv.set_favorite(Inventory.Ref.quick(0), true) and not inv.set_favorite(Inventory.Ref.bag("material", 0), true)
		and not inv.set_favorite(a, false) and inv.revision == start, "FAVORITE: empty, non-equipment and unchanged slots are silent")
	_check(inv.set_favorite(a, true) and not inv.set_favorite(a, true) and piece.favorite and not twin.favorite and inv.revision == start + 1
		and piece.locked_affixes() == 0 and piece.split(1).favorite, "FAVORITE: one item, one notification, and no implicit affix locks")
	_check(inv.set_affix_lock(a, 0, true) and inv.set_favorite(a, false) and piece.locked_affixes() == 1 and inv.set_favorite(a, true)
		and inv.set_affix_lock(a, 0, false) and piece.favorite, "FAVORITE: toggling either lock leaves the other one untouched")
	_check(inv.transfer(a, b) and inv.equip_from(b) and inv.stack_at(worn) == piece and piece.favorite and inv.stack_at(a) == twin
		and inv.set_favorite(worn, false) and inv.set_favorite(worn, true) and inv.unequip("weapon") and inv.stack_at(b) == piece,
		"FAVORITE: same-name swaps, equipment slots and unequipping keep the mark on the exact item")
	var before := inv.to_save()
	var revision := inv.revision
	var rng := RandomNumberGenerator.new()
	rng.seed = 71
	var state := rng.state
	var trade := inv.sell("forge", b)
	var salvage := inv.disassemble(b, rng)
	inv.consume(b)
	_check(trade == Inventory.Trade.CANNOT_SELL and salvage.result == Inventory.Forge.CANNOT and salvage.got.is_empty()
		and inv.to_save() == before and inv.revision == revision and rng.state == state,
		"FAVORITE: sell, salvage and direct consumption cannot remove a protected item or change a wallet, RNG or revision")
	_check(inv.take_items(piece.def.id, 2) == 1 and inv.stack_at(a) == null and inv.stack_at(b) == piece
		and inv.count_of(piece.def.id) == 1 and inv.spendable_count(piece.def.id) == 0, "FAVORITE: material consumption skips the protected twin")
	_check(inv.spendable_count(piece.def.id) == 0 and inv.equip_from(b) and inv.set_favorite(worn, false)
		and inv.spendable_count(piece.def.id) == 0 and inv.count_of(piece.def.id) == 1 and inv.transfer(worn, b) and inv.set_favorite(b, true),
		"FAVORITE: worn equipment is owned but cannot be tendered even after removing the mark")
	_check(inv.set_favorite(b, false) and inv.sell("forge", b) == Inventory.Trade.OK and inv.stack_at(b) == null
		and not inv.buyback_of("forge")[0].has("favorite"), "FAVORITE: explicitly removing the mark restores sale and omits the default value")

func _test_favorite_forge() -> void:
	var inv := Inventory.new()
	inv.gold = 1000000
	for id in ["iron_scrap", "element_shard", "soul_essence"]:
		inv.add(ItemDB.item(id), 1000)
	var ref := Inventory.Ref.bag("equipment", 0)
	var blade := _favorite_blade()
	inv.add_stack(blade)
	var preview := AffixForge.quote(inv, ref, blade, "extract", 0)
	inv.set_favorite(ref, true)
	var before := inv.to_save()
	_check(not preview.is_empty() and AffixForge.quote(inv, ref, blade, "extract", 0).is_empty() and not AffixForge.commit(inv, ref, blade, preview)
		and inv.to_save() == before and inv.etchings.is_empty(), "FAVORITE: purple extraction rechecks the mark even after a valid quote")
	var trophy := ItemStack.new(ItemDB.item("trophy_forest_trail"))
	var trophy_ref := Inventory.Ref.bag("equipment", 1)
	inv.add_stack(trophy)
	inv.set_favorite(trophy_ref, true)
	before = inv.to_save()
	_check(not inv.extract_problem(trophy_ref, trophy).is_empty() and not inv.extract_imprint(trophy_ref, trophy) and inv.to_save() == before
		and inv.imprints.is_empty(), "FAVORITE: a boss piece cannot be consumed to unlock an imprint or generate seals")
	_check(inv.set_favorite(trophy_ref, false) and inv.extract_imprint(trophy_ref, trophy) and inv.imprints.has(trophy.def.id),
		"FAVORITE: unmarked gear still follows the normal imprint rules")
	var sword := ItemStack.new(ItemDB.item("iron_sword"))
	var worn := Inventory.Ref.equip("weapon")
	inv._put(worn, sword)
	inv.set_favorite(worn, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 55
	_check(inv.enhance(worn, rng).result == Inventory.Forge.OK and sword.plus == 1 and sword.favorite,
		"FAVORITE: a safe reinforcement still applies with the mark intact")
	sword.plus = 12
	before = inv.to_save()
	var state := rng.state
	_check(inv.enhance(worn, rng).result == Inventory.Forge.CANNOT and inv.to_save() == before and state == rng.state
		and inv.stack_at(worn) == sword, "FAVORITE: reject a destructive roll before payment or RNG advances")
	_check(inv.enhance(worn, rng, true).result == Inventory.Forge.NO_TICKET and inv.to_save() == before,
		"FAVORITE: a requested safeguard must actually be present")
	inv.add(ItemDB.item("forge_ticket"))
	var guarded := inv.enhance(worn, rng, true)
	_check(guarded.result in [Inventory.Forge.OK, Inventory.Forge.FAILED] and inv.stack_at(worn) == sword and sword.favorite,
		"FAVORITE: a genuine protection ticket permits a non-destructive attempt")
	sword.amplify = "str"
	sword.plus = 10
	before = inv.to_save()
	_check(inv.enhance(worn, rng).result == Inventory.Forge.CANNOT and before == inv.to_save() and sword.favorite,
		"FAVORITE: amplified equipment also blocks a step whose failure destroys it")

func _test_favorite_save() -> void:
	var inv := Inventory.new()
	inv.add(ItemDB.item("iron_sword"), 24)
	var piece := _favorite_blade()
	var identity := piece.ensure_uid()
	inv.add_stack(piece)
	var ref := Inventory.Ref.bag("equipment", 24)
	var worn := Inventory.Ref.equip("weapon")
	var plain := ItemStack.new(ItemDB.item("training_sword"))
	plain.socket_capacity = 5
	inv._put(worn, plain)
	inv.set_favorite(ref, true)
	inv.set_favorite(worn, true)
	inv.add(ItemDB.item("slime_jelly"), 9007199254740993)
	var file := _sample_save()
	file.player.inventory = inv.to_save()
	var raw: Dictionary = file.player.inventory
	_check(SaveDB.VERSION == 22 and raw.bag.equipment[24].get("favorite", false) and raw.equipped.weapon.get("favorite", false)
		and not raw.bag.equipment[0].has("favorite") and not raw.bag.material[0].has("favorite"), "FAVORITE: v22 writes only true marks on equipment")
	_wipe_save()
	var wrote := SaveDB.write(file)
	var clean := SaveDB.read()
	_wipe_save()
	var restored := Inventory.new()
	restored.apply_save(clean.player.inventory)
	_check(wrote and SaveDB.errors.is_empty() and restored.stack_at(ref).favorite and restored.stack_at(worn).favorite
		and restored.stack_at(ref).uid == identity and restored.to_save() == raw,
		"FAVORITE: disk saves retain the exact item beyond the first page, equipped marks and earlier item data")
	var malformed := file.duplicate(true)
	var bad: Dictionary = malformed.player.inventory
	bad.bag.equipment[0].favorite = false
	bad.bag.equipment[24].favorite = 1
	bad.equipped.weapon.favorite = "true"
	bad.bag.material[0].favorite = true
	var fixed: Dictionary = SaveDB.sanitize(malformed).player.inventory
	_check(SaveDB.errors.size() == 3 and not fixed.bag.equipment[0].has("favorite") and not fixed.bag.equipment[24].has("favorite")
		and not fixed.equipped.weapon.has("favorite") and not fixed.bag.material[0].has("favorite") and fixed.bag.equipment[24].uid == identity,
		"FAVORITE: reject foreign types and non-gear flags without deleting equipment, omit explicit false")
	var previous := file.duplicate(true)
	previous.version = 20
	previous.player.inventory.buyback.forge = [{"id":"iron_sword", "count":1, "total":15, "favorite":true}]
	previous.player.inventory.quick[0] = {"id":"potion_hp_small", "count":2, "favorite":true}
	var upgraded: Dictionary = SaveDB.sanitize(previous).player.inventory
	_check(SaveDB.errors.is_empty() and not upgraded.bag.equipment[24].has("favorite") and not upgraded.equipped.weapon.has("favorite")
		and not upgraded.buyback.forge[0].has("favorite") and not upgraded.quick[0].has("favorite")
		and upgraded.equipped.weapon.socket_capacity == 5 and upgraded.bag.material[0].count == "9007199254740993",
		"FAVORITE: the v20 upgrade discards injected flags in every section and preserves folded sockets and huge counts")

func _test_favorite_collection() -> void:
	var main := await _spawn()
	var p := _player(main)
	var inv := p.inventory
	var piece := _favorite_blade()
	inv.add_stack(piece)
	var ref := _ref_of(inv, piece.def.id)
	inv.set_favorite(ref, true)
	var q := QuestDef.new()
	q.id = "tmp_favorite_gear"
	q.giver = "merchant"
	q.display_name = "Equipment collection"
	q.goals.append(QuestDB.parse_goal({"type":"collect", "item":piece.def.id, "count":1}, "test", QuestGoal.QUEST_TYPES))
	q.rewards = QuestDB.parse_rewards({"gold":25}, "test")
	QuestDB._quests.append(q)
	var logbook := p.quests
	var accepted := logbook.accept(q, p.level)
	var gold := inv.gold
	_check(accepted and not logbook.is_ready(q, p) and logbook.progress_of(q, 0, p) == 0 and logbook.complete(q.id, p) != ""
		and inv.stack_at(ref) == piece and inv.gold == gold, "FAVORITE: protected equipment cannot complete a hand-in or grant its reward")
	q.goals[0].keep = true
	_check(logbook.is_ready(q, p) and logbook.progress_of(q, 0, p) == 1, "FAVORITE: possession-only goals still count protected gear")
	q.goals[0].keep = false
	inv.add_stack(_favorite_blade())
	_check(logbook.is_ready(q, p) and inv.spendable_count(piece.def.id) == 1 and inv.count_of(piece.def.id) == 2,
		"FAVORITE: one unmarked duplicate is available for delivery")
	q.goals.append(QuestDB.parse_goal({"type":"collect", "item":piece.def.id, "count":1}, "test", QuestGoal.QUEST_TYPES))
	_check(not logbook.is_ready(q, p) and logbook.progress_of(q, 1, p) == 0 and logbook.complete(q.id, p) != "" and inv.gold == gold and inv.count_of(piece.def.id) == 2,
		"FAVORITE: two consumption lines cannot spend the same unmarked item twice")
	q.goals.pop_back()
	_check(logbook.complete(q.id, p).is_empty() and inv.gold == gold + 25 and inv.count_of(piece.def.id) == 1 and inv.stack_at(ref) == piece
		and piece.favorite, "FAVORITE: manual delivery consumes only the other copy and grants payment once")
	QuestDB._quests.erase(q)
	await _drop(main)
