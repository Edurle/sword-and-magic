class_name HuntDB
extends RefCounted
## data/hunts.json：每档难度的 rates 给出首领、精英、珍品独立掉率（百分数）和纹章数量。
## regions 用 tables 映射本区套用战斗模板的怪物，targets 逐关填装备或按本职业解析的魔法石组名。
## stones 沿用 GearMoveDB 的变招语法，outfits 是穿齐套装时魔法石强化技能的命中奖励（上限百分数）。
## singles.groups 按部位分池，同池每职业一件或通用一件。区域 singles 指明各关卡独立掉落的池。
## singles.rates 逐难度列出普通、精英、首领概率，独立于保底、定向装备与区域补给。
const PATH := "res://data/hunts.json"
const SEAL := "hunt_seal"
static var errors: PackedStringArray = []
static var _loaded := false
static var _rooms := {}
static var _moves := {}
static var _groups := {}
static var _singles := {}
static var _single_rates: Array = []
static var _prices := {}
static var _outfits := {}
static var _rates: Array = []
static var _supplies := {}

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var file := FileAccess.open(PATH, FileAccess.READ)
	_parse(JSON.parse_string(file.get_as_text()) if file != null else null)
	for problem in errors:
		push_warning("HuntDB: " + problem)

static func _exact(v: Variant, keys: Array) -> bool:
	return v is Dictionary and v.size() == keys.size() and v.has_all(keys)

static func _numbers(v: Variant, keys: Array, minimum := 0) -> bool:
	if not _exact(v, keys):
		return false
	for key in keys:
		if not ItemDB.whole_number(v[key], minimum) or v[key] > 100:
			return false
	return true

static func _item(id: Variant, kind: int) -> bool:
	return id is String and ItemDB.has(id) and ItemDB.item(id).type == kind

static func _parse(raw: Variant) -> void:
	_rooms.clear()
	_moves.clear()
	_groups.clear()
	_singles.clear()
	_single_rates = []
	_prices.clear()
	_outfits.clear()
	_rates.clear()
	errors.clear()
	if not _exact(raw, ["prices","rates","supplies","outfits","stones","regions","singles"]) or not raw.rates is Array \
			or raw.rates.size() != WorldDB.difficulty_count() or not _item(SEAL, ItemDef.Type.MATERIAL) \
			or not _numbers(raw.prices, ["stone","armor"], 2) or not _numbers(raw.supplies, ["normal","elite","boss"]) \
			or not raw.stones is Dictionary or not raw.regions is Dictionary or not raw.outfits is Dictionary:
		errors.append("狩猎配置、纹章、价格或档位错误")
		return
	for rate in raw.rates:
		if not _numbers(rate, ["boss","elite","relic","seals"]) or rate.seals < 1:
			errors.append("难度掉率或纹章数无效")
			return
	_rates = raw.rates.duplicate()
	_supplies = raw.supplies
	for id: String in raw.outfits:
		var bonus: Variant = raw.outfits[id]
		if ItemDB.item_set(id) == null or not _numbers(bonus, ["cooldown","hp","mp"]):
			errors.append("无效的魔法石效果套装 " + id)
			continue
		_outfits[id] = bonus
	for id: String in raw.stones:
		var entry: Variant = raw.stones[id]
		if not _item(id, ItemDef.Type.EQUIPMENT) or not entry is Dictionary or not entry.get("group") is String or entry.group == "":
			errors.append("无效的魔法石 " + id)
			continue
		var stone := ItemDB.item(id)
		var move: Dictionary = entry.duplicate()
		var group: String = move.group
		move.erase("group")
		move.desc = stone.desc
		if stone.slot != "magic_stone" or stone.monster_drop or not GearMoveDB.valid_move(move, stone.attune) \
				or move.skill not in stone.technique.get("skills", []) or _groups.get(group, {}).has(stone.attune):
			errors.append("无效或重复的收招 " + id)
			continue
		if not _groups.has(group):
			_groups[group] = {}
		_groups[group][stone.attune] = id
		_moves[id] = move
		_prices[id] = int(raw.prices.stone)
	_parse_singles(raw.singles)
	for id: String in raw.regions:
		var region: Variant = raw.regions[id]
		if not _exact(region, ["supply","relic","tables","targets","singles"]) or WorldDB.area(id) == null \
				or not _item(region.supply, ItemDef.Type.CONSUMABLE) or not _item(region.relic, ItemDef.Type.EQUIPMENT) \
				or not region.targets is Dictionary or not region.tables is Dictionary \
				or not _exact(region.singles, region.targets.keys()):
			errors.append("未知区域或掉落模板 " + id)
			continue
		var tables := {}
		for monster: String in region.tables:
			var table: Variant = region.tables[monster]
			if not table is String or not DropDB.has_table(table) or MonsterDB.monster(monster) == null:
				errors.append("无效的区域怪物掉落 " + monster)
				continue
			tables[monster] = table
		for room: String in region.targets:
			var key: Variant = region.targets[room]
			if WorldDB.area_of(room) != WorldDB.area(id) or not key is String:
				errors.append("区域与关卡不符 " + room)
				continue
			if not _groups.has(key):
				if not _item(key, ItemDef.Type.EQUIPMENT) or ItemDB.item(key).monster_drop or not _outfits.has(ItemDB.item(key).set_id):
					errors.append("无效的定向奖励 " + room)
					continue
				_prices[key] = int(raw.prices.armor)
			var pool: Variant = region.singles[room]
			if not pool is String or not _singles.has(pool):
				errors.append("无效散件池 " + room)
				pool = ""
			_rooms[room] = {"single": pool, "target": key, "tables": tables, "supply": region.supply, "relic": region.relic}

static func _parse_singles(raw: Variant) -> void:
	if not _exact(raw, ["groups", "rates"]) or not raw.groups is Dictionary or not raw.rates is Array or raw.rates.size() != _rates.size():
		errors.append("散件部位或难度档位错误")
		return
	for row in raw.rates:
		if not _numbers(row, ["normal", "elite", "boss"]):
			errors.append("散件概率错误")
			return
	_single_rates = raw.rates.duplicate()
	for slot: String in raw.groups:
		var ids: Variant = raw.groups[slot]
		var pool := {}
		if ids is Array:
			for id in ids:
				if not _item(id, ItemDef.Type.EQUIPMENT):
					break
				var item := ItemDB.item(id)
				if item.slot != slot or item.monster_drop or not item.set_id.is_empty() or pool.has(item.attune):
					break
				pool[item.attune] = id
		if not ids is Array or pool.is_empty() or pool.size() != ids.size() or (pool.has("") and pool.size() != 1):
			errors.append("无效或重复的散件 " + slot)
			continue
		_singles[slot] = pool

static func single(room: String, job: String) -> String:
	var pool: Dictionary = _singles.get(room_info(room).get("single", ""), {})
	for owner: String in pool:
		if JobDB.owns(job, owner):
			return pool[owner]
	return ""

static func single_rates(tier: int) -> Dictionary:
	ensure_loaded()
	return _single_rates[clampi(tier, 0, _single_rates.size() - 1)] if not _single_rates.is_empty() else {}

static func rates(tier: int) -> Dictionary:
	ensure_loaded()
	return _rates[clampi(tier, 0, _rates.size() - 1)] if not _rates.is_empty() else {}

static func supplies() -> Dictionary:
	ensure_loaded()
	return _supplies

static func outfit(counts: Dictionary) -> Dictionary:
	ensure_loaded()
	for id: String in counts:
		if _outfits.has(id) and counts[id] == ItemDB.item_set(id).items.size():
			return _outfits[id]
	return {}

static func finisher(id: String) -> Dictionary:
	ensure_loaded()
	return _moves.get(id, {})

static func price(id: String) -> int:
	ensure_loaded()
	return _prices.get(id, 0)

static func room_info(room: String) -> Dictionary:
	ensure_loaded()
	return _rooms.get(room, {})

## 复用同一战斗模板的怪物在不同地区有不同身份。战利品和任务导航都按实际身份查询。
static func base_table(room: String, monster: String, fallback: String) -> String:
	if room == "" or fallback == "":
		return fallback
	return room_info(room).get("tables", {}).get(monster, fallback)

static func target(room: String, job: String) -> String:
	var key: String = room_info(room).get("target", "")
	if not _groups.has(key):
		return key
	for owner: String in _groups[key]:
		if JobDB.owns(job, owner):
			return _groups[key][owner]
	return ""

static func gear(id: String, rng: RandomNumberGenerator = null, tier := 0) -> ItemStack:
	var stack := ItemStack.new(ItemDB.item(id))
	stack.affixes = GearDB.roll_affixes(stack.def, rng)
	# 只有战场实掉的定向件保底首条数值。词条种类、锁定、重铸和存档的上下限都不变。
	if tier >= 2 and not stack.affixes.is_empty():
		var first: Dictionary = stack.affixes[0]
		var bounds := GearDB.affix_range(GearDB.affix_entry(first.id), stack.def.level)
		var floor_value := bounds.y if tier >= 3 else ceili((bounds.x + bounds.y) * 0.5)
		first.value = maxi(first.value, floor_value)
	return stack

static func _hit(percent: int, rng: RandomNumberGenerator) -> bool:
	return (rng.randi_range(1, 100) if rng != null else randi_range(1, 100)) <= percent

## 精英也能掉本关目标。纹章和区域珍品只来自真正的首领，召唤物不传关卡。概率按档位给出，不再乘普通掉率。
static func roll(room: String, job: String, rank: int, difficulty: GameData.DifficultyDef, rng: RandomNumberGenerator = null) -> Array[ItemStack]:
	var result: Array[ItemStack] = []
	var info := room_info(room)
	if info.is_empty():
		return result
	var tier := clampi(difficulty.index, 0, _rates.size() - 1) if difficulty != null else 0
	var rate := rates(tier)
	var boss := rank == Monster.Rank.BOSS
	var elite := rank == Monster.Rank.ELITE
	if boss:
		result.append(ItemStack.new(ItemDB.item(SEAL), int(rate.seals)))
		if _hit(rate.relic, rng):
			result.append(gear(info.relic, rng))
	if (boss or elite) and _hit(rate.boss if boss else rate.elite, rng):
		var id := target(room, job)
		if id != "":
			result.append(gear(id, rng, tier))
	if _hit(_supplies.boss if boss else (_supplies.elite if elite else _supplies.normal), rng):
		result.append(ItemStack.new(ItemDB.item(info.supply)))
	var piece := single(room, job)
	if piece != "":
		var odds := single_rates(tier)
		if _hit(odds.boss if boss else (odds.elite if elite else odds.normal), rng):
			result.append(gear(piece, rng, tier))
	return result
