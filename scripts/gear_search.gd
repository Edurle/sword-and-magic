class_name GearSearch
extends RefCounted
## 查询草稿与生效的目标分离。条件逐件验证，绝不把两件装备上的词条合起来。
## 掉落索引按职业延迟建立；每次查询重新判断当前进度和难度，不读写图鉴中跟踪的路线。
const LIMIT := 12
const MAX_NAME := 16
const INVALID := "Check the selected gear and affixes."
const EMPTY := "Choose an item, a skill or at least one condition."
const NAME := "Use a different name for each search."
const LINE := {"stat":"","min":0,"tier":0,"perfect":false}
var _job := ""
var _routes := {}

static func blank() -> Dictionary:
	return {"name":"","enabled":true,"item":"","slot":"","rarity":"","skill":"","rank":0,
		"quality":0,"holes":0,"lines":[]}

static func _shape(v: Variant, example: Dictionary) -> bool:
	if not v is Dictionary or v.size() != example.size():
		return false
	for key: String in example:
		if not v.has(key):
			return false
		if example[key] is int:
			if not ItemDB.whole_number(v[key],0):
				return false
		elif typeof(example[key]) != typeof(v[key]):
			return false
	return true

## 只检查结构和引用。没有可刷底装的组合仍然能搜索已经持有的旧装备。
static func problem(row: Variant, job: String) -> String:
	if not _shape(row,blank()) or row.lines.size() > 3:
		return INVALID
	if row.name.strip_edges().is_empty() or row.name.length() > MAX_NAME or "\n" in row.name or "\r" in row.name:
		return NAME
	if not row.item.is_empty() and not GearGoals.allowed(row.item,job):
		return INVALID
	if row.slot != "" and not ItemDB.has_slot(row.slot) or row.rarity != "" and not ItemDB.has_rarity(row.rarity):
		return INVALID
	if row.holes > 5 or (row.quality > 0 and (row.quality < ItemStack.QUALITY_MIN or row.quality > ItemStack.QUALITY_MAX)):
		return INVALID
	if row.skill != "" and not LootFilter.skill_choices(job).has(row.skill):
		return INVALID
	if row.rank > 2 or (row.rank > 0 and row.skill == ""):
		return INVALID
	if row.lines.is_empty() and row.item == "" and row.slot == "" and row.rarity == "" and row.skill == "" and row.holes == 0 and row.quality == 0:
		return EMPTY
	var used := {}
	if not row.lines.is_empty():
		var keys := LootFilter.stat_choices()
		for line: Variant in row.lines:
			if not _shape(line,LINE) or not keys.has(line.stat) or used.has(line.stat) or line.min > 99999 or line.tier > 3:
				return INVALID
			used[line.stat] = true
	return ""

static func _clean(row: Dictionary) -> Dictionary:
	var out := row.duplicate(true)
	out.name = row.name.strip_edges()
	for k: String in ["holes","rank","quality"]:
		out[k] = int(out[k])
	for line: Dictionary in out.lines:
		line.min = int(line.min)
		line.tier = int(line.tier)
	return out

## 存档按整条舍弃坏条件，不能因忽略某个门槛而扩大追踪范围。
static func sanitize(raw: Variant, job: String, errors: PackedStringArray) -> Array[Dictionary]:
	var valid: Array[Dictionary] = []
	if not raw is Array or raw.size() > LIMIT:
		errors.append("装备追踪清单格式有误")
		return valid
	var names := {}
	for row: Variant in raw:
		if not problem(row,job).is_empty() or names.has(row.name.strip_edges().to_lower()):
			errors.append("装备追踪目标无效或重名")
			continue
		names[row.name.strip_edges().to_lower()] = true
		valid.append(_clean(row))
	return valid

static func validate(rows: Array, job: String) -> String:
	if rows.size() > LIMIT:
		return INVALID
	var names := {}
	for row: Variant in rows:
		var error := problem(row,job)
		if not error.is_empty():
			return error
		var key: String = row.name.strip_edges().to_lower()
		if names.has(key):
			return NAME
		names[key] = true
	return ""

static func save(game: Game, rows: Array) -> bool:
	if not is_instance_valid(game) or game.transitioning or game.place is TrainingGround:
		return false
	var p := game.player
	var errors := PackedStringArray()
	var clean := sanitize(rows,p.class_id,errors)
	if not errors.is_empty():
		return false
	var previous := p.loot_filter.wishes()
	p.loot_filter.replace_wishes(clean)
	if game.save_game():
		return true
	p.loot_filter.replace_wishes(previous)
	return false

func _scan(out: Dictionary, inv: Inventory, job: String, tabs: VaultTabs = null) -> void:
	var bag: Array = inv.bag.equipment
	for i in bag.size():
		var piece: ItemStack = bag[i]
		if piece == null or not GearWish.matches(piece,out.rule,job):
			continue
		var tag := tabs.title(tabs.of(Inventory.Ref.bag("equipment",i))) if tabs != null else ""
		out.owned.append({"piece":piece,"source":"vault" if tabs != null else "bag","index":i,"tag":tag})

func search(game: Game, row: Dictionary) -> Dictionary:
	if not is_instance_valid(game) or not problem(row,game.player.class_id).is_empty():
		return {}
	var p := game.player
	var inv := p.inventory
	var job := p.class_id
	var out := {"rule":_clean(row),"owned":[],"sources":[],"possible":0,"town":SharedChest.available(game),"vault":false}
	_scan(out,inv,job)
	for piece: ItemStack in inv.equipped.values():
		if GearWish.matches(piece,out.rule,job):
			out.owned.append({"piece":piece,"source":"worn","index":-1,"tag":""})
	if out.town:
		var box := SharedChest.new()
		if box.load_for(game):
			out.vault = true
			_scan(out,box.inventory,job,box.tabs)
	if _job != job:
		_job = job
		_routes = GearRoutes.build(job)
	var caps := {}
	for id: String in ItemDB.ids():
		if row.item != "" and row.item != id or not GearGoals.allowed(id,job):
			continue
		var def := ItemDB.item(id)
		if not GearWish.possible(def,out.rule,job):
			continue
		out.possible += 1
		if _routes.has(id):
			out.sources.append(_best(game,def,_routes[id],caps))
	out.sources.sort_custom(_order)
	return out

## 先选能进入的专属关卡，再选已解锁的随机池。每张地图只查一次难度上限。
static func _best(game: Game, def: ItemDef, routes: Array, caps: Dictionary) -> Dictionary:
	var best := {}
	var score := -1
	for route: Dictionary in routes:
		var id: String = route.stage
		if not caps.has(id):
			var d := WorldDB.dungeon(id)
			caps[id] = game.highest_unlocked(d).index if game.dungeon_unlocked(d) else -1
		var tier := -1
		for i in route.tiers.size():
			if not route.tiers[i].is_empty() and (tier < 0 or i <= caps[id]):
				tier = i
		var open: bool = tier <= caps[id]
		var rank := int(open)*2 + int(route.kind != "random")
		if rank > score:
			best = {"def":def,"stage":id,"tier":tier,"reachable":open,"other":routes.size()-1}
			score = rank
			if score == 3:
				break
	return best

static func _order(a: Dictionary, b: Dictionary) -> bool:
	if a.reachable != b.reachable:
		return a.reachable
	if a.def.level != b.def.level:
		return a.def.level < b.def.level
	return a.def.id < b.def.id
