class_name KitGear
extends RefCounted
## 战斗方案只记 {部位: {id, uid}}，没记的部位要空着。同名、同属性的另一件也不能顶替。
## 只有保存时的 capture 会补标识。列表核对与换装试算都只读，计划只供本次操作立即使用。
## 用原件排好身上和背包的最终位置后再一起安装。通知和刷新由整套方案统一处理。

const TAB: String = ItemDB.TYPE_IDS[ItemDef.Type.EQUIPMENT]

static func capture(inv: Inventory) -> Dictionary:
	var gear := {}
	for slot in inv.equipped:
		var stack: ItemStack = inv.equipped[slot]
		gear[str(slot)] = {"id": stack.def.id, "uid": stack.ensure_uid()}
	return gear

static func valid(gear: Variant) -> bool:
	if not gear is Dictionary:
		return false
	var seen := {}
	for slot in gear:
		var pick: Variant = gear[slot]
		if not slot is String or not ItemDB.has_slot(slot) or not pick is Dictionary or pick.size() != 2:
			return false
		if not pick.get("id") is String or not ItemStack.valid_uid(pick.get("uid")) or seen.has(pick.uid):
			return false
		var def := ItemDB.item(pick.id)
		if def == null or def.type != ItemDef.Type.EQUIPMENT or def.slot != slot:
			return false
		seen[pick.uid] = true
	return true

## SaveDB 整理完格子后再查重。所有重号都清掉，不能让旧方案误认其中任意一件。
static func clear_duplicates(saved: Dictionary) -> bool:
	var entries: Array = saved.equipped.values()
	entries.append_array(saved.bag.get(TAB, []))
	for list in saved.buyback.values():
		entries.append_array(list)
	var first := {}
	var repeated := false
	for entry in entries:
		if entry == null or not entry.has("uid"):
			continue
		var uid: String = entry.uid
		if first.has(uid):
			first[uid].erase("uid")
			entry.erase("uid")
			repeated = true
		else:
			first[uid] = entry
	return repeated

## 只认身上及已开放的装备格，回购中的装备仍算缺失。运行时遇到重号也拒绝选择。
static func _locations(inv: Inventory) -> Dictionary:
	var locations := {}
	for ref in inv.equipment_refs():
		var uid := inv.stack_at(ref).uid
		if not uid.is_empty():
			locations[uid] = null if locations.has(uid) else ref
	return locations

static func matches(inv: Inventory, gear: Dictionary) -> bool:
	if inv.equipped.size() != gear.size() or not valid(gear):
		return false
	var locations := _locations(inv)
	for slot in gear:
		var ref: Inventory.Ref = locations.get(gear[slot].uid)
		if ref == null or ref.slot != slot or inv.stack_at(ref).def.id != gear[slot].id:
			return false
	return true

static func _failed(reason: String, item: String = "") -> Dictionary:
	return {"ok": false, "reason": reason, "item": item, "changes": 0}

static func plan(inv: Inventory, gear: Dictionary, level: int) -> Dictionary:
	if not valid(gear):
		return _failed("invalid")
	var locations := _locations(inv)
	var bag: Array[ItemStack] = inv.bag[TAB].duplicate()
	var equipped := {}
	var changes := 0
	# 同部位互换，换下的直接放进换入件原来的格子。穿进空部位时会腾出一格。
	for slot in gear:
		var pick: Dictionary = gear[slot]
		var ref: Inventory.Ref = locations.get(pick.uid)
		if ref == null:
			return _failed("invalid" if locations.has(pick.uid) else "missing", pick.id)
		var stack := inv.stack_at(ref)
		if stack.def.id != pick.id:
			return _failed("missing", pick.id)
		if stack.def.level > level:
			return _failed("level", pick.id)
		equipped[slot] = stack
		if ref.container == Inventory.Ref.BAG:
			bag[ref.index] = inv.equipped.get(slot)
			changes += 1
	# 只卸不换的最后摆放，可以用上刚腾出的空位。
	for slot in inv.equipped:
		if gear.has(slot):
			continue
		var index := bag.find(null)
		if not inv.is_open(Inventory.Ref.bag(TAB, index)):
			return _failed("space", inv.equipped[slot].def.id)
		bag[index] = inv.equipped[slot]
		changes += 1
	return {"ok": true, "reason": "", "item": "", "changes": changes, "bag": bag, "equipped": equipped}

static func install(inv: Inventory, preview: Dictionary) -> void:
	if not preview.get("ok", false) or preview.changes == 0:
		return
	inv.bag[TAB].assign(preview.bag)
	inv.equipped.assign(preview.equipped)
