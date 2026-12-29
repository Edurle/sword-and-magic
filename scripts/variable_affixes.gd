class_name VariableAffixes
extends RefCounted
## gear.json 的 affix.variable。按稀有度加权掷行数，再从前后缀中交替抽取。
## 字典只保存词条属性对应的修饰名，装备仍按原来的物品 id 查找、装备和兑换。
var lines := {}
var prefixes := {}
var suffixes := {}

func parse(data: Dictionary, fail: Callable) -> void:
	var rules: Variant = data.get("lines", {})
	if rules is Dictionary:
		for key: String in rules:
			var weights: Variant = rules[key]
			if not ItemDB.has_rarity(key) or key == "epic" or not _weights(weights):
				fail.call("affix.variable.lines.%s 需要一组有效的行数权重，史诗不使用散件规则" % key)
				continue
			lines[key] = weights.map(func(n: Variant) -> int: return int(n))
	else:
		fail.call("affix.variable.lines 需要稀有度表")
	for side: String in ["prefixes", "suffixes"]:
		var names: Variant = data.get(side, {})
		if not names is Dictionary:
			fail.call("affix.variable.%s 需要属性与名称表" % side)
			continue
		var dest := prefixes if side == "prefixes" else suffixes
		for stat: String in names:
			if not ItemDB.STAT_INFO.has(stat) or prefixes.has(stat) or not names[stat] is String or names[stat].strip_edges().is_empty():
				fail.call("affix.variable.%s 的 %s 无效或重复" % [side,stat])
				continue
			dest[stat] = names[stat]

## 一到五条，允许前面补零，不能在可抽的区间内留空档。
static func _weights(values: Variant) -> bool:
	if not values is Array or values.is_empty() or values.size() > 5:
		return false
	var started := false
	for weight in values:
		if not ItemDB.whole_number(weight, 0) or weight > 10000 or started and weight == 0:
			return false
		started = started or weight > 0
	return started

func accepts(def: ItemDef) -> bool:
	return def != null and def.type == ItemDef.Type.EQUIPMENT and def.set_id.is_empty() and def.rarity != "epic" and lines.has(def.rarity)

func limits(def: ItemDef) -> Vector2i:
	var weights: Array = lines[def.rarity]
	var minimum := 1
	while weights[minimum - 1] == 0:
		minimum += 1
	return Vector2i(minimum, weights.size())

func count(def: ItemDef, rng: RandomNumberGenerator) -> int:
	var weights: Array = lines[def.rarity]
	var total := 0
	for weight in weights:
		total += int(weight)
	var roll := rng.randi_range(1, total) if rng != null else randi_range(1, total)
	for i in weights.size():
		roll -= int(weights[i])
		if roll <= 0:
			return i + 1
	return weights.size()

## 两行必有一前一后。先数锁定行，再补较少的一侧；候选不足时仍以属性不重复为先。
func balance(pool: Array[Dictionary], taken: Dictionary) -> Array[Dictionary]:
	var diff := 0
	for stat: String in taken:
		diff += 1 if prefixes.has(stat) else -1
	if diff == 0:
		return pool
	var side: Array[Dictionary] = []
	for e in pool:
		if prefixes.has(e.stat) == (diff < 0):
			side.append(e)
	return side if not side.is_empty() else pool

func title(stack: ItemStack) -> String:
	var base := I18n.t(stack.def.display_name)
	if stack.affixes.is_empty() or not accepts(stack.def) or limits(stack.def).y > 2:
		return base
	var parts := PackedStringArray([base])
	for line in stack.affixes:
		var entry := GearDB.affix_entry(str(line.id))
		if entry.is_empty():
			continue
		if prefixes.has(entry.stat):
			parts.insert(0, I18n.t(prefixes[entry.stat]))
		elif suffixes.has(entry.stat):
			parts.append(I18n.t(suffixes[entry.stat]))
	return " · ".join(parts)
