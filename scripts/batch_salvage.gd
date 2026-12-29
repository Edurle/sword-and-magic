class_name BatchSalvage
extends RefCounted
## 批量分解只拆背包内逐件确认的实例。报价按单件配置累加上下限，不掷骰。
## 每次提交都重建报价，检查同一批实物、状态与保护条件；完整通过后逐件正常掷骰，一次通知。
## 战利品结算复用已复核的静默分解步骤，把通知推迟到整批保存成功后。
const UNAVAILABLE := "Not salvageable"
const FAVORITE := "Marked as favorite"
const SOCKETED := "Socketed materials"
const SETUP := "Used in a battle setup"
const FORGED := "Reinforced or amplified"
const IMPRINT := "Carries an imprint"
const LOCKED := "Locked affix"
const WORN := "Currently equipped"
const LEGACY := "Legacy rolls"

static func in_setup(p: Player, piece: ItemStack) -> bool:
	if piece == null or piece.uid.is_empty():
		return false
	for i in BattleKits.COUNT:
		var gear: Dictionary = p.kits.entry(i).get("gear",{})
		var pick: Dictionary = gear.get(piece.def.slot,{})
		if pick.get("uid") == piece.uid and pick.get("id") == piece.def.id:
			return true
	return false

## 保护检查不补 uid，也不改装备。穿戴中的同一实例即使异常出现在背包也不能分解。
static func reason(p: Player, piece: ItemStack) -> String:
	if piece == null or piece.count != 1 or not GearDB.can_disassemble(piece.def):
		return I18n.t(UNAVAILABLE)
	if piece.favorite:
		return I18n.t(FAVORITE)
	if p.inventory.equipped.get(piece.def.slot) == piece:
		return I18n.t(WORN)
	if WhiteSockets.occupied(piece):
		return I18n.t(SOCKETED)
	if piece.plus != 0 or piece.amplified():
		return I18n.t(FORGED)
	if piece.is_imprinted():
		return I18n.t(IMPRINT)
	if piece.locked_affixes() > 0:
		return I18n.t(LOCKED)
	if piece.legacy_roll:
		return I18n.t(LEGACY)
	if in_setup(p,piece):
		return I18n.t(SETUP)
	var watch := p.loot_filter.reason(piece,p.class_id)
	return I18n.f("Watched · %s",[watch]) if not watch.is_empty() else ""

## selected 以背包格下标为键，值是当时点选的 ItemStack，不能只凭位置或物品种类认领。
static func quote(p: Player, selected: Dictionary) -> Dictionary:
	if p == null or p.inventory == null or selected.is_empty():
		return {}
	var inv := p.inventory
	var indices := selected.keys()
	for index: Variant in indices:
		if not index is int or not selected[index] is ItemStack:
			return {}
	indices.sort()
	var seen := {}
	var materials := {}
	var recipes := {}
	var rows := []
	for index: int in indices:
		var piece: ItemStack = selected[index]
		var ref := Inventory.Ref.bag("equipment",index)
		if inv.stack_at(ref) != piece or seen.has(piece) or not reason(p,piece).is_empty():
			return {}
		# 同一轮中同种装备只查询一次产出范围。实物、保护和实际随机产出仍逐件核对。
		if not recipes.has(piece.def):
			var outputs := GearDB.disassemble_outputs(piece.def)
			if outputs.is_empty() or not inv._fits_all(outputs):
				return {}
			recipes[piece.def] = outputs
		var drops: Array = recipes[piece.def]
		seen[piece] = true
		rows.append([index,piece.get_instance_id(),piece.to_save(),piece.durability])
		for drop in drops:
			var span: Array = materials.get(drop.id,[0,0])
			span[0] += int(drop.min)
			span[1] += int(drop.max)
			materials[drop.id] = span
	return {"items":selected.duplicate(),"rows":rows,"materials":materials,"owner":inv.get_instance_id(),
		"count":rows.size(),"filter":p.loot_filter.revision,"job":p.class_id}

static func commit(p: Player, plan: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	if not plan.get("items") is Dictionary:
		return {}
	var current := quote(p,plan.items)
	if current.is_empty() or current != plan:
		return {}
	var result := _apply_quoted(p, current, rng)
	p.inventory.changed.emit()
	return result

## 只接收调用方刚按 quote 重新核验过的报价。调用方负责通知和事务边界。
static func _apply_quoted(p: Player, current: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var got := {}
	for row: Array in current.rows:
		var piece: ItemStack = current.items[row[0]]
		var roll := GearDB.disassemble_roll(piece.def,rng)
		for key: String in roll:
			got[key] = int(got.get(key,0)) + int(roll[key])
	for row: Array in current.rows:
		p.inventory._put(Inventory.Ref.bag("equipment",row[0]),null)
	for key: String in got:
		p.inventory._add_quiet(ItemDB.item(key),got[key])
	return {"count":current.count,"got":got}
