class_name JewelCase
extends RefCounted
## 珠宝匣每个角色一份。progress 永久保留，sockets 以星路起点为键。星尘可打磨普通珠宝、锻造传奇。传奇永久收集记为 1，和普通珠宝共用镶孔，至多一颗。
## 普通珠宝按 id 存一组 facets（active 生效、pending 待选、credits 本珠宝的重铸抵扣次数）。
## 两行依次是基础属性、绑定技能词缀。各行只存 key、tier，数值与费用按 GemTraits 读取。随机源独立于战斗与掉落。
## 训练借用满阶全图鉴，可免费试戴和重铸。离开训练按进场存档还原，借用期间不发奖励。
signal changed
const DUST_CAP := 9999999
var rng := RandomNumberGenerator.new()
var facets := {}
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

## 只有实际首领首个通关收据会带词缀。单次通关给几点进度由难度决定，抵扣每次最多发一次。
func earn(id: String, amount: int, boss := false) -> Dictionary:
	if loan or amount <= 0 or not JewelDB.catalog.has(id):
		return {}
	var before := rank(id)
	var add := mini(amount,int(JewelDB.settings.tiers.back())-count(id))
	var overflow := mini(DUST_CAP-dust,amount-add)
	progress[id] = count(id)+add
	dust += overflow
	var receipt := {"id":id,"amount":amount,"rank":rank(id),"before":before,"dust":overflow,"count":count(id)}
	if boss:
		if not facets.has(id):
			var pair := GemTraits.roll(rng,[],-1)
			if GemTraits.valid(pair):
				facets[id] = {"active":pair}
				receipt.lines = pair.duplicate(true)
		else:
			var points := credits(id)
			receipt.credit = 1 if points < DUST_CAP else 0
			facets[id].credits = points + receipt.credit
	changed.emit()
	return receipt

## 只交出副本。打开重铸页、预览技能、退出游戏都不重抽。
func lines(id: String) -> Array:
	return facets.get(id,{}).get("active",[]).duplicate(true)

func candidate(id: String) -> Array:
	return facets.get(id,{}).get("pending",[]).duplicate(true)

func credits(id: String) -> int:
	return int(facets.get(id,{}).get("credits",0))

## 抵扣只对本颗普通珠宝有效，自动免去基础费用。locked 为 -1 全洗，0 保留前缀，1 保留后缀。
func price(id: String, locked := -1) -> int:
	if loan or not facets.has(id):
		return 0
	var base := 0 if credits(id) > 0 else GemTraits.cost()
	return base + (GemTraits.lock_cost() if locked >= 0 else 0)

func can_roll(id: String, locked := -1) -> bool:
	if not JewelDB.catalog.has(id) or count(id) <= 0 or locked not in [-1,0,1]:
		return false
	if GemTraits.cost() <= 0 or GemTraits.lock_cost() <= 0:
		return false
	if not facets.has(id):
		return locked == -1
	return not facets[id].has("pending") and dust >= price(id,locked)

## 先拿到合法的新结果，再做单次扣款。旧档未鉴定的普通珠宝直接获得第一组，之后仅暂存候选。
func roll(id: String, locked := -1) -> bool:
	if not can_roll(id,locked):
		return false
	var pair := GemTraits.roll(rng,lines(id),locked)
	if not GemTraits.valid(pair):
		return false
	if not facets.has(id):
		facets[id] = {"active":pair}
	else:
		dust -= price(id,locked)
		if not loan and credits(id) > 0:
			var left := credits(id)-1
			if left > 0:
				facets[id].credits = left
			else:
				facets[id].erase("credits")
		facets[id].pending = pair
	changed.emit()
	return true

func resolve(id: String, accept: bool) -> bool:
	if not JewelDB.catalog.has(id) or count(id) <= 0 or not facets.get(id,{}).has("pending"):
		return false
	if accept:
		facets[id].active = facets[id].pending
	facets[id].erase("pending")
	changed.emit()
	return true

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
	if progress.is_empty() and dust == 0 and facets.is_empty():
		return {}
	var data := {"progress":progress.duplicate(),"sockets":sockets.duplicate(),"dust":dust}
	if not facets.is_empty():
		data.facets = facets.duplicate(true)
	return data

func apply_save(data: Dictionary) -> void:
	facets = data.get("facets",{}).duplicate(true)
	progress = data.get("progress",{}).duplicate()
	sockets = data.get("sockets",{}).duplicate()
	dust = int(data.get("dust",0))
	loan = false

func sanitize(raw: Variant, lit: Dictionary, errors: PackedStringArray) -> void:
	if raw is Dictionary and raw.is_empty():
		return
	var fields := ["progress","sockets","dust"]
	if raw is Dictionary and raw.has("facets"):
		fields.append("facets")
	if not ConstellationDB._keys(raw,fields) or not raw.progress is Dictionary or not raw.sockets is Dictionary:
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
	_sanitize_facets(raw.get("facets",{}),errors)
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

## 抽取前没有当前词缀就没有合法候选。候选或抵扣损坏时单独丢弃，不能影响已生效词缀与收集进度。
static func _pair(raw: Variant) -> Array:
	if not GemTraits.valid(raw):
		return []
	var pair := []
	for line: Dictionary in raw:
		pair.append({"key":line.key,"tier":int(line.tier)})
	return pair

func _sanitize_facets(raw: Variant, errors: PackedStringArray) -> void:
	if not raw is Dictionary:
		errors.append("珠宝词缀格式错误")
		return
	for id: Variant in raw:
		var entry: Variant = raw[id]
		if not id is String or not JewelDB.catalog.has(id) or not progress.has(id) or not entry is Dictionary:
			errors.append("珠宝词缀归属无效")
			continue
		var active := _pair(entry.get("active"))
		if active.is_empty():
			errors.append("珠宝词缀无效")
			continue
		var clean := {"active":active}
		for key: Variant in entry:
			if key not in ["active","pending","credits"]:
				errors.append("珠宝词缀未知字段")
		if entry.has("pending"):
			var pending := _pair(entry.pending)
			if pending.is_empty() or pending == active:
				errors.append("珠宝重铸候选无效")
			else:
				clean.pending = pending
		if entry.has("credits"):
			if not ItemDB.whole_number(entry.credits,0) or entry.credits > DUST_CAP:
				errors.append("珠宝重铸抵扣无效")
			elif entry.credits > 0:
				clean.credits = int(entry.credits)
		facets[id] = clean
