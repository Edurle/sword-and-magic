class_name BossTrophyDB
extends RefCounted
## data/boss_trophies.json。每关一个真实首领独有的通用散件。掉率是额外的独立百分比。
## trigger 按无盾技能命中判断。effect 指定出招路径或资源收益。power 为每拍伤害百分比，
## refund 取技能总冷却百分比，heal 和 mana 取对应上限百分比。delay 与 cooldown 都按秒。
const PATH := "res://data/boss_trophies.json"
const TRIGGERS := ["hit","near","far","air","pair","chain","third","finish","wound"]
const ATTACKS := ["burst","track","line","flank","return","orbit","slash","replay","chain"]
const BENEFITS := ["refund","heal","mana","dial","ward"]
const KEYS := ["item","trigger","effect","fx","power","cooldown","delay","beats","pull","lift"]
static var errors: PackedStringArray = []
static var _loaded := false
static var _rules := {}
static var _sources := {}
static var _rates: Array = []

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_parse(JSON.parse_string(FileAccess.get_file_as_string(PATH)))
	for message in errors:
		push_warning("BossTrophyDB: " + message)

static func _number(value: Variant, lower: float, upper: float) -> bool:
	return (value is float or value is int) and value >= lower and value <= upper

static func _valid(room: String, rule: Variant) -> bool:
	if WorldDB.dungeon(room) == null or not rule is Dictionary or rule.size() != KEYS.size() or not rule.has_all(KEYS):
		return false
	if not rule.item is String or not ItemDB.has(rule.item) or _sources.has(rule.item):
		return false
	var piece := ItemDB.item(rule.item)
	if piece.type != ItemDef.Type.EQUIPMENT or piece.monster_drop or piece.attune != "" or piece.set_id != "":
		return false
	if rule.trigger not in TRIGGERS or not rule.fx is String or not FxDB.has(rule.fx):
		return false
	if not _number(rule.cooldown,1,30) or not _number(rule.delay,0,2) or not _number(rule.pull,0,1300) or not _number(rule.lift,0,1300):
		return false
	if not ItemDB.whole_number(rule.beats,1) or rule.beats > 4 or not ItemDB.whole_number(rule.power,1):
		return false
	if rule.effect in BENEFITS:
		var limit := 30 if rule.effect == "refund" else 10
		return rule.power <= limit and rule.beats == 1 and rule.delay == 0 and rule.pull == 0 and rule.lift == 0
	if rule.effect not in ATTACKS or rule.power * rule.beats > 100:
		return false
	if rule.effect == "return" and rule.beats < 2:
		return false
	return rule.effect != "replay" or (rule.beats == 1 and rule.pull == 0 and rule.lift == 0)

static func _parse(data: Variant) -> void:
	_rules.clear()
	_sources.clear()
	errors.clear()
	_rates = []
	if not data is Dictionary or data.size() != 2 or not data.get("rooms") is Dictionary or not data.get("rates") is Array or data.rates.size() != 4:
		errors.append("需要 rooms 与四档 rates")
		return
	for rate in data.rates:
		if not ItemDB.whole_number(rate,0) or rate > 100:
			errors.append("无效的掉落概率")
			return
	_rates = data.rates.duplicate()
	for room: String in data.rooms:
		var rule: Variant = data.rooms[room]
		if not _valid(room,rule):
			errors.append("无效的首领散件或效果 " + room)
			continue
		_sources[rule.item] = room
		_rules[room] = rule.duplicate()

static func item_for(room: String) -> String:
	ensure_loaded()
	return _rules.get(room,{}).get("item","")

static func source(id: String) -> String:
	ensure_loaded()
	return _sources.get(id,"")

static func rule_for(id: String) -> Dictionary:
	return _rules.get(source(id),{})

static func chance(tier: int) -> int:
	ensure_loaded()
	return int(_rates[clampi(tier,0,3)]) if not _rates.is_empty() else 0

## 只有关卡登记的首领在首领位上才参与。定向猎物、纹章与区域珍品仍由 HuntDB 原样结算。
static func roll(room: String, monster: String, rank: int, tier: int, rng: RandomNumberGenerator = null) -> ItemStack:
	if rank != Monster.Rank.BOSS:
		return null
	var id := item_for(room)
	if id.is_empty() or WorldDB.dungeon(room).boss != monster:
		return null
	var draw := rng.randi_range(1,100) if rng != null else randi_range(1,100)
	return HuntDB.gear(id,rng,tier) if draw <= chance(tier) else null
