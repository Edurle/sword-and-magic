class_name JewelCase
extends RefCounted
## 珠宝匣每个角色一份。progress 永久保留，sockets 以星路起点为键。星尘可打磨普通珠宝、锻造传奇。传奇永久收集记为 1，和普通珠宝共用镶孔，至多一颗。
## 训练借用满阶全图鉴，仅允许试戴。离开训练按进场存档还原，借用期间不发奖励。
signal changed
const DUST_CAP := 9999999
var progress := {}
var sockets := {}
var dust := 0
var loan := false
var job := ""

## 职业专属珠宝只允许对应基础职业和它的进阶职业使用。换职保留收藏，自动卸下不适用的珠宝。
func use_class(id: String) -> void:
	var line := JobDB.line(id)
	job = line[0].id if not line.is_empty() else ""
	for root: String in sockets.keys():
		if not allowed(sockets[root]):
			sockets.erase(root)

func allowed(id: String) -> bool:
	return not RelicDB.catalog.has(id) or RelicDB.catalog[id].job == job

func class_group() -> Dictionary:
	return RelicDB.groups.get(job,{})

func _init() -> void:
	JewelDB.ensure_loaded()

func count(id: String) -> int:
	if loan and not allowed(id):
		return 0
	if LegendDB.has(id):
		return 1 if loan else int(progress.get(id,0))
	if not JewelDB.catalog.has(id):
		return 0
	return int(JewelDB.settings.tiers.back()) if loan else int(progress.get(id,0))

func rank(id: String) -> int:
	var points := count(id)
	var level := 0
	for limit in JewelDB.settings.get("tiers",[]):
		if points >= limit:
			level += 1
	return level

func earn(id: String, amount: int) -> Dictionary:
	if loan or amount <= 0 or not JewelDB.catalog.has(id):
		return {}
	var before := rank(id)
	var add := mini(amount,int(JewelDB.settings.tiers.back())-count(id))
	var overflow := mini(DUST_CAP-dust,amount-add)
	progress[id] = count(id)+add
	dust += overflow
	changed.emit()
	return {"id":id,"amount":amount,"rank":rank(id),"before":before,"dust":overflow,"count":count(id)}

func polish(id: String) -> bool:
	if loan or not JewelDB.catalog.has(id) or rank(id) <= 0 or rank(id) >= JewelDB.settings.tiers.size() or dust < JewelDB.settings.price:
		return false
	dust -= int(JewelDB.settings.price)
	progress[id] += 1
	changed.emit()
	return true

func _ingredients(id: String) -> bool:
	for base: String in LegendDB.entry(id).pair:
		if rank(base) < LegendDB.rank_needed:
			return false
	return true

func can_forge(id: String) -> bool:
	return not loan and allowed(id) and LegendDB.has(id) and count(id) == 0 and dust >= LegendDB.price and _ingredients(id)

func forge(id: String) -> bool:
	if not can_forge(id):
		return false
	dust -= LegendDB.price
	progress[id] = 1
	changed.emit()
	return true

func conflict(root: String, id: String) -> String:
	if LegendDB.has(id):
		for here: String in sockets:
			var other: String = sockets[here]
			if here != root and id != other and LegendDB.has(other):
				return here
	return ""

func can_set(root: String, id: String, lit: Dictionary) -> bool:
	if not lit.has(root) or JewelDB.socket_of(root) != root or sockets.get(root,"") == id:
		return false
	if id == "":
		return sockets.has(root)
	return allowed(id) and count(id) > 0 and conflict(root,id) == "" and (sockets.has(root) or sockets.find_key(id) != null or sockets.size() < JewelDB.settings.sockets)

func set_stone(root: String, id: String, lit: Dictionary) -> bool:
	if not can_set(root,id,lit):
		return false
	sockets.erase(root)
	if id != "":
		sockets.erase(sockets.find_key(id))
		sockets[root] = id
	changed.emit()
	return true

func prune(lit: Dictionary) -> void:
	for root: String in sockets.keys():
		if not lit.has(root):
			sockets.erase(root)

## 核心和同一星路内的点亮节点都生效。只读取原星点，因此不会让两颗转化珠宝互相放大。
static func scale(root: String, jewel: Dictionary, lit: Dictionary) -> int:
	var value := 0
	for id: String in lit:
		if JewelDB.socket_of(id) != root:
			continue
		if not jewel.has("from"):
			value += 1
		else:
			var stats: Dictionary = ConstellationDB.stars[id].get("stats",{})
			for key: String in jewel.from:
				value += int(stats.get(key,0))
	return floori(value/float(jewel.step)) if jewel.has("from") else value

func bonus(lit: Dictionary) -> Dictionary:
	var total := {}
	for root: String in sockets:
		var id: String = sockets[root]
		if LegendDB.has(id):
			continue
		var jewel: Dictionary = JewelDB.catalog[id]
		var value := scale(root,jewel,lit)*int(jewel.gain[rank(id)-1])
		if value > 0:
			total[jewel.stat] = int(total.get(jewel.stat,0))+value
	return total

func edits(target: String, lit: Dictionary) -> Dictionary:
	if sockets.is_empty() or not lit.has(target):
		return {}
	var id: String = sockets.get(JewelDB.socket_of(target),"")
	if not JewelDB.catalog.has(id) or JewelDB.catalog[id].get("target") != target:
		return {}
	var rule: Dictionary = JewelDB.catalog[id].edits
	var index := rank(id)-1
	var result := {}
	for key: String in rule:
		result[key] = int(rule[key][index])
	return result

func to_save() -> Dictionary:
	if progress.is_empty() and dust == 0:
		return {}
	return {"progress":progress.duplicate(),"sockets":sockets.duplicate(),"dust":dust}

func apply_save(data: Dictionary) -> void:
	progress = data.get("progress",{}).duplicate()
	sockets = data.get("sockets",{}).duplicate()
	dust = int(data.get("dust",0))
	loan = false

func sanitize(raw: Variant, lit: Dictionary, errors: PackedStringArray) -> void:
	if raw is Dictionary and raw.is_empty():
		return
	if not ConstellationDB._keys(raw,["progress","sockets","dust"]) or not raw.progress is Dictionary or not raw.sockets is Dictionary:
		errors.append("珠宝匣格式错误")
		return
	var limit := int(JewelDB.settings.tiers.back()) if not JewelDB.settings.is_empty() else 0
	for id: Variant in raw.progress:
		var points: Variant = raw.progress[id]
		if id is String and LegendDB.has(id) and ItemDB.whole_number(points,1) and points == 1:
			progress[id] = 1
		elif id is String and JewelDB.catalog.has(id) and ItemDB.whole_number(points,1) and points <= limit:
			progress[id] = int(points)
		else:
			errors.append("珠宝进度无效")
	# 先收齐普通珠宝，再验证传奇，避免读取顺序影响结果。
	for id: String in LegendDB.catalog.keys()+RelicDB.catalog.keys():
		if progress.has(id) and not _ingredients(id):
			progress.erase(id)
			errors.append("传奇珠宝缺少锻造条件")
	if ItemDB.whole_number(raw.dust,0) and raw.dust <= DUST_CAP:
		dust = int(raw.dust)
	else:
		errors.append("星尘数量无效")
	for root: Variant in raw.sockets:
		var id: Variant = raw.sockets[root]
		if root is String and id is String and progress.has(id) and sockets.find_key(id) == null and can_set(root,id,lit):
			sockets[root] = id
		else:
			errors.append("珠宝镶孔无效")
