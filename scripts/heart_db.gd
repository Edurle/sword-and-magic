class_name HeartDB
extends RefCounted
## data/socket_hearts.json。每种稀有镶材有两条独占的副本来源。
## rates 每行对应 sources 的同一位置，四列依次为四档难度的独立掉落概率。
## 白装孔位和掉落使用同一套材料。只持有物品，不额外持有来源解锁状态。
const PATH := "res://data/socket_hearts.json"
static var errors: Array[String] = []
static var _loaded := false
static var _book := {}

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var file := FileAccess.open(PATH,FileAccess.READ)
	_book = parse(JSON.parse_string(file.get_as_text()) if file != null else null,errors)
	for issue: String in errors:
		push_warning("HeartDB: " + issue)

static func parse(raw: Variant, issues: Array[String]) -> Dictionary:
	if not raw is Dictionary or raw.size() != 2 or not raw.get("rates") is Array or raw.rates.size() != 2 \
			or not raw.get("materials") is Array or raw.materials.is_empty():
		issues.append("需要两档概率和稀有镶材列表")
		return {}
	for odds: Variant in raw.rates:
		if not odds is Array or odds.size() != 4:
			issues.append("每档应有四种难度的概率")
			return {}
		for n: Variant in odds:
			if not ItemDB.whole_number(n,1) or n > 100:
				issues.append("概率应为 1 至 100 的整数")
				return {}
	var out := {"materials":{},"routes":{},"stages":{}}
	for row: Variant in raw.materials:
		if not _valid(row,out):
			issues.append("镶材、属性或首领来源无效或重复 " + str(row))
			continue
		out.materials[row.id] = {"stat":row.stat,"value":int(row.value),"color":row.color}
		out.routes[row.id] = row.sources.duplicate()
		for i in row.sources.size():
			out.stages[row.sources[i]] = {"id":row.id,"rates":raw.rates[i].duplicate()}
	return out

static func _valid(row: Variant, out: Dictionary) -> bool:
	if not row is Dictionary or row.size() != 5 or not row.get("id") is String or not row.id.begins_with("heart_") \
			or out.materials.has(row.id) or not row.get("stat") is String or row.stat not in ItemDB.STAT_INFO \
			or not ItemDB.whole_number(row.get("value"),1) or row.value > 100 \
			or not row.get("color") is String or not Color.html_is_valid(row.color) \
			or not row.get("sources") is Array or row.sources.size() != 2:
		return false
	var def := ItemDB.item(row.id)
	if def == null or def.type != ItemDef.Type.MATERIAL or def.rarity != "rare":
		return false
	for zone: Variant in row.sources:
		if not zone is String or out.stages.has(zone) or WorldDB.dungeon(zone) == null or WorldDB.dungeon(zone).boss.is_empty():
			return false
	return row.sources[0] != row.sources[1] and WorldDB.area_of(row.sources[0]) == WorldDB.area_of(row.sources[1])

static func materials() -> Dictionary:
	ensure_loaded()
	return _book.get("materials",{})

static func ids() -> Array[String]:
	var result: Array[String] = []
	result.assign(materials().keys())
	return result

static func sources(id: String) -> Array[String]:
	ensure_loaded()
	var result: Array[String] = []
	result.assign(_book.get("routes",{}).get(id,[]))
	return result

static func material_for(stage: String) -> String:
	ensure_loaded()
	return _book.get("stages",{}).get(stage,{}).get("id","")

static func chance(stage: String, tier: int) -> int:
	if tier < 0 or tier >= 4 or material_for(stage).is_empty():
		return 0
	return int(_book.stages[stage].rates[tier])

static func roll(stage: String, monster: String, rank: int, tier: int, rng: RandomNumberGenerator = null) -> ItemStack:
	if rank != Monster.Rank.BOSS:
		return null
	var percent := chance(stage,tier)
	if percent <= 0 or WorldDB.dungeon(stage).boss != monster:
		return null
	var draw := rng.randi_range(1,100) if rng != null else randi_range(1,100)
	return ItemStack.new(ItemDB.item(material_for(stage))) if draw <= percent else null

static func legend() -> String:
	var names: Array[String] = []
	for tier in 4:
		names.append(I18n.t(WorldDB.difficulty(tier).display_name))
	return " / ".join(names)

static func routes(id: String) -> Array[String]:
	var lines: Array[String] = []
	for stage: String in sources(id):
		var d := WorldDB.dungeon(stage)
		var art := RealmArt.enemy(WorldDB.area_of(stage).id,d.boss,stage)
		var boss := I18n.t(art.get("name",MonsterDB.monster(d.boss).display_name))
		var rates: Array[String] = []
		for tier in 4:
			rates.append(str(chance(stage,tier)))
		lines.append("%s · %s   %s%%" % [I18n.t(d.display_name),boss,"/".join(rates)])
	return lines
