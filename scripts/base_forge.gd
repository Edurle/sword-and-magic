class_name BaseForge
extends RefCounted
## data/base_forge.json。打磨以每一点达到的目标品质分段计价，扩孔按新容量计价。
## 封孔只能收起尾部空孔，恢复已开过的孔和移动原有镶材都不收费。报价不占用材料。
const PATH := "res://data/base_forge.json"
const TIERS := {"polish":[100,105,109,110], "expand":[4,5]}
static var _rules := {}
static var _loaded := false
static var errors: Array[String] = []

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var file := FileAccess.open(PATH,FileAccess.READ)
	_rules = parse(JSON.parse_string(file.get_as_text()) if file != null else null,errors)
	for issue in errors:
		push_warning("BaseForge: " + issue)

static func _cost(row: Variant) -> Dictionary:
	if not row is Dictionary or row.size() != 2 or not ItemDB.whole_number(row.get("gold"),1) or row.gold > ShopDB.gold_max() \
			or not row.get("materials") is Dictionary or row.materials.is_empty():
		return {}
	var materials := {}
	for key: Variant in row.materials:
		var def := ItemDB.item(key) if key is String else null
		if def == null or def.type != ItemDef.Type.MATERIAL or not ItemDB.whole_number(row.materials[key],1) \
				or row.materials[key] > def.max_stack * Inventory.TAB_GRID.x * Inventory.TAB_GRID.y:
			return {}
		materials[key] = int(row.materials[key])
	return {"gold":int(row.gold),"materials":materials}

static func parse(raw: Variant, issues: Array[String]) -> Dictionary:
	if not raw is Dictionary or raw.size() != TIERS.size():
		issues.append("加工费用表缺失或包含无效分类")
		return {}
	var result := {}
	for action: String in TIERS:
		if not raw.get(action) is Dictionary or raw[action].size() != TIERS[action].size():
			issues.append("加工费用档位无效 " + action)
			return {}
		result[action] = {}
		for level: int in TIERS[action]:
			var cost := _cost(raw[action].get(str(level)))
			if cost.is_empty():
				issues.append("加工费用无效 %s %d" % [action,level])
				return {}
			result[action][level] = cost
	return result

static func _add(cost: Dictionary, fee: Dictionary) -> void:
	cost.gold += fee.gold
	for id: String in fee.materials:
		cost.materials[id] = int(cost.materials.get(id,0)) + int(fee.materials[id])

static func _eligible(inv: Inventory, ref: Inventory.Ref, piece: ItemStack) -> bool:
	if inv == null or ref == null or ref.container not in [Inventory.Ref.BAG,Inventory.Ref.EQUIP]:
		return false
	return WhiteSockets.can_open(piece) and piece.count == 1 and not piece.is_broken() \
		and inv.stack_at(ref) == piece and inv.accepts(ref,piece.def) \
		and (piece.quality == 0 or ItemStack.valid_quality(piece.def,piece.quality)) \
		and (piece.socket_capacity == 0 or ItemStack.valid_capacity(piece.sockets.size(),piece.socket_capacity))

static func _permutation(before: Array[String], after: Array[String]) -> bool:
	if before.size() != after.size() or before == after:
		return false
	var a := before.duplicate()
	var b := after.duplicate()
	a.sort()
	b.sort()
	return a == b

static func quote(inv: Inventory, ref: Inventory.Ref, piece: ItemStack, action: String, amount: int = 1, order: Array[String] = []) -> Dictionary:
	if not _eligible(inv,ref,piece) or amount < 1 or amount > (5 if action == "polish" else 1):
		return {}
	ensure_loaded()
	if _rules.is_empty():
		return {}
	var quality := BaseTraits.quality(piece)
	var holes := piece.sockets.duplicate()
	var capacity := piece.max_sockets()
	var cost := {"gold":0,"materials":{}}
	match action:
		"polish":
			if not ItemStack.valid_quality(piece.def,quality+amount):
				return {}
			for step in range(quality+1,quality+amount+1):
				for limit: int in TIERS.polish:
					if step <= limit:
						_add(cost,_rules.polish[limit])
						break
			quality += amount
		"expand":
			if holes.size() >= 5:
				return {}
			holes.append("")
			if holes.size() > capacity:
				capacity = holes.size()
				_add(cost,_rules.expand[capacity])
		"seal":
			if holes.size() <= 3 or holes.back() != "":
				return {}
			holes.pop_back()
		"reorder":
			if not _permutation(holes,order):
				return {}
			holes = order.duplicate()
		_: return {}
	# 使用实例与位置而非仅物品 id；输入、原孔序和结果分别拷贝，避免预览界面编辑时相互改写。
	return {"action":action,"amount":amount,"order":order.duplicate(),"quality":quality,
		"holes":holes,"capacity":capacity,"cost":cost,
		"source":[inv.get_instance_id(),ref.key(),piece.get_instance_id(),
			piece.def.id,piece.quality,piece.socket_capacity,piece.sockets.duplicate(),piece.durability]}

static func commit(inv: Inventory, ref: Inventory.Ref, piece: ItemStack, plan: Dictionary) -> bool:
	if not plan.get("action") is String or not plan.get("amount") is int or not plan.get("order") is Array:
		return false
	var order: Array[String] = []
	for id: Variant in plan.order:
		if not id is String:
			return false
		order.append(id)
	var current := quote(inv,ref,piece,plan.action,plan.amount,order)
	if current.is_empty() or current != plan or not inv.can_afford(current.cost):
		return false
	if current.action == "polish":
		piece.quality = current.quality
	piece.sockets = current.holes
	piece.socket_capacity = current.capacity if current.capacity > current.holes.size() else 0
	RuneWords.discover(inv,piece)
	# _pay 会发出金币变化信号并消耗费用字典中的数量。监听者应只看到已加工和扣费的最终结果。
	inv._pay(current.cost.duplicate(true))
	inv.changed.emit()
	return true
