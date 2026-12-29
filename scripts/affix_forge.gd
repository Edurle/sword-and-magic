class_name AffixForge
extends RefCounted
## 蓝装的编织、精炼与紫装的提炼、移植。data/affix_forge.json 记录每次加工的价格，
## fourth / fifth 为追加第 4 / 5 行的一次性价，temper 为每点价。属性池与数值上下限沿用掉落表。
const PATH := "res://data/affix_forge.json"
const PRICES := ["weave","fourth","fifth","temper","extract","infuse"]
const INVALID := "Choose a valid affix."
const CONFLICT := "Another affix conflicts with this choice."
static var errors: Array[String] = []
static var _loaded := false
static var _rules := {}

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var file := FileAccess.open(PATH,FileAccess.READ)
	_rules = parse(JSON.parse_string(file.get_as_text()) if file != null else null,errors)
	for issue in errors:
		push_warning("AffixForge: " + issue)

static func parse(raw: Variant, issues: Array[String]) -> Dictionary:
	if not raw is Dictionary or raw.size() != PRICES.size():
		issues.append("词条加工费用表不完整")
		return {}
	var result := {}
	for action: String in PRICES:
		var cost := BaseForge._cost(raw.get(action))
		if cost.is_empty():
			issues.append("词条加工费用无效 " + action)
			return {}
		result[action] = cost
	return result

## 只接收现行池中实际存在的词条。破损不影响面板查看，实际交易前必须修好。
static func eligible(piece: ItemStack) -> bool:
	if piece == null or piece.def == null or piece.count != 1 or piece.legacy_roll or piece.affixes.is_empty():
		return false
	var def := piece.def
	if def.rarity not in ["uncommon","rare"] or not GearDB.variable(def) or piece.affixes.size() > GearDB.affix_lines(def):
		return false
	var pool := GearDB.affix_pool_for(def)
	var seen := {}
	for line in piece.affixes:
		if not line.get("id") is String or not ItemDB.whole_number(line.get("value"),1) or not line.get("locked",false) is bool:
			return false
		var entry := GearDB.affix_entry(line.id)
		if not pool.has(entry) or seen.has(entry.stat) or PactAffixes.conflicts(entry.stat,seen):
			return false
		var span := GearDB.roll_range(entry,def)
		if line.value < span.x or line.value > span.y:
			return false
		seen[entry.stat] = true
	return true

static func _index(piece: ItemStack, index: int, append: bool) -> bool:
	var n := piece.affixes.size()
	if index == n and append:
		return n in [3,4] and n < GearDB.affix_lines(piece.def)
	return index >= 0 and index < n

static func _taken(piece: ItemStack, skip := -1) -> Dictionary:
	var taken := {}
	for i in piece.affixes.size():
		if i != skip:
			taken[GearDB.affix_entry(piece.affixes[i].id).stat] = true
	return taken

## 编织必须换属性；已出现过的属性即使有不同词条 id，也不能再次选择。
static func options(piece: ItemStack, index: int) -> Array[String]:
	var ids: Array[String] = []
	if not eligible(piece) or piece.def.rarity != "uncommon" or piece.is_broken() or not _index(piece,index,true):
		return ids
	if index < piece.affixes.size() and piece.affixes[index].get("locked",false):
		return ids
	var taken := _taken(piece)
	for entry in GearDB.affix_pool_for(piece.def):
		if not taken.has(entry.stat) and not PactAffixes.conflicts(entry.stat,taken):
			ids.append(entry.id)
	return ids

static func _infuse_problem(inv: Inventory, piece: ItemStack, index: int, stamp: int) -> String:
	if stamp < 0 or stamp >= inv.etchings.size() or not Inventory.valid_etching(inv.etchings[stamp]):
		return "Choose a valid etching."
	var row := inv.etchings[stamp]
	var entry := GearDB.affix_entry(row.id)
	if not GearDB.affix_pool_for(piece.def).has(entry):
		return "This etching does not fit this slot."
	var limits := GearDB.roll_range(entry,piece.def)
	if row.value < limits.x or row.value > limits.y:
		return "The value is outside this item's range."
	var taken := _taken(piece,index)
	if taken.has(entry.stat) or PactAffixes.conflicts(entry.stat,taken):
		return CONFLICT
	var old := piece.affixes[index]
	if GearDB.affix_entry(old.id).stat == entry.stat and row.value <= old.value:
		return "Use a stronger copy of this affix."
	return ""

## 返回未翻译的原因键，费用不足另由 Inventory.can_afford 判断，便于显示缺口。
static func blocker(inv: Inventory, ref: Inventory.Ref, piece: ItemStack, action: String, index: int, choice: String = "", stamp: int = -1, steps: int = 1) -> String:
	if inv == null or ref == null or ref.container not in [Inventory.Ref.BAG,Inventory.Ref.EQUIP] \
			or not eligible(piece) or inv.stack_at(ref) != piece or not inv.accepts(ref,piece.def):
		return "Select rolled blue or purple gear."
	if piece.is_broken():
		return "Repair this gear first."
	var blue := piece.def.rarity == "uncommon"
	if action not in (["weave","temper"] if blue else ["extract","infuse"]) or steps < 1 \
			or (action != "temper" and steps != 1) or not _index(piece,index,action == "weave"):
		return INVALID
	if action == "extract":
		if ref.container != Inventory.Ref.BAG:
			return "Extract from the bag only."
		if piece.favorite:
			return "Remove from favorites before extraction."
		if piece.locked_affixes() > 0:
			return "Unlock all affixes before extraction."
		if piece.plus != 0 or piece.amplified():
			return "Reinforced or amplified gear cannot be extracted."
		if not GearDB.mechanic(GearDB.affix_entry(piece.affixes[index].id).stat):
			return "Only special affixes can be extracted."
		return ""
	if index < piece.affixes.size() and piece.affixes[index].get("locked",false):
		return "Unlock this affix first."
	match action:
		"weave":
			if choice not in options(piece,index):
				return CONFLICT if GearDB.affix_entry(choice) in GearDB.affix_pool_for(piece.def) else INVALID
		"temper":
			var line := piece.affixes[index]
			var span := GearDB.roll_range(GearDB.affix_entry(line.id),piece.def)
			if steps > span.y - line.value:
				return "This affix is at its blue limit."
		"infuse":
			return _infuse_problem(inv,piece,index,stamp)
	return ""

static func quote(inv: Inventory, ref: Inventory.Ref, piece: ItemStack, action: String, index: int, choice: String = "", stamp: int = -1, steps: int = 1) -> Dictionary:
	if not blocker(inv,ref,piece,action,index,choice,stamp,steps).is_empty():
		return {}
	ensure_loaded()
	if _rules.is_empty():
		return {}
	var price := action
	var line := {"id":choice,"value":0,"locked":false}
	var etching := {}
	if action == "weave":
		line.value = GearDB.roll_range(GearDB.affix_entry(choice),piece.def).x
		if index == piece.affixes.size():
			price = "fourth" if index == 3 else "fifth"
	elif action == "infuse":
		etching = inv.etchings[stamp].duplicate()
		line.id = etching.id
		line.value = int(etching.value)
	else:
		var old := piece.affixes[index]
		line.id = old.id
		line.value = int(old.value)
		if action == "temper":
			line.value += steps
		else:
			etching = {"item":piece.def.id,"id":line.id,"value":line.value}
	var cost: Dictionary = _rules[price].duplicate(true)
	cost.gold *= steps
	for key: String in cost.materials:
		cost.materials[key] *= steps
	return {"action":action,"index":index,"choice":choice,"stamp":stamp,"steps":steps,"line":line,"cost":cost,
		"etching":etching,"count":inv.etchings.size() if action == "infuse" else 0,
		"source":[inv.get_instance_id(),ref.key(),piece.get_instance_id(),piece.to_save(),piece.durability,
			action,index,choice,stamp,steps]}

## 对比交易对象、词条序列、秘纹与费用。收支和物品先全部写完，最后才通知监听者。
static func commit(inv: Inventory, ref: Inventory.Ref, piece: ItemStack, plan: Dictionary) -> bool:
	if not plan.get("action") is String or not plan.get("index") is int or not plan.get("choice") is String \
			or not plan.get("stamp") is int or not plan.get("steps") is int:
		return false
	var current := quote(inv,ref,piece,plan.action,plan.index,plan.choice,plan.stamp,plan.steps)
	if current.is_empty() or current != plan or not inv.can_afford(current.cost):
		return false
	if current.action == "extract":
		if not Inventory.valid_etching(current.etching):
			return false
		inv._put(ref,null)
		inv.etchings.append(current.etching)
	else:
		if current.action == "infuse":
			inv.etchings.remove_at(current.stamp)
		if current.index == piece.affixes.size():
			piece.affixes.append(current.line)
		else:
			piece.affixes[current.index] = current.line
	inv._pay(current.cost.duplicate(true))
	inv.changed.emit()
	return true
