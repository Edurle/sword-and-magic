class_name GearCatalog
extends RefCounted
## 图鉴检索也包括本职业能在该部位掷到的秘技和技能名称。
## 图鉴只保留本职业能用的原型。索引按职业建一次，重开时重算持有、可达与本地化文本。
const KINDS := {
	"trophy": "Boss exclusive", "target": "Seal exchange", "single": "Special gear",
	"job": "Class drop", "relic": "Regional relic", "random": "Random pool", "fixed": "Fixed pool",
}
var game: Game
var _job := ""
var _index := {}
var _items: Array[ItemDef] = []
var _terms := {}
var _labels := {}
var results: Array[ItemDef] = []
var item: ItemDef
var sources: Array = []
var source := 0
var tier := 0

func prepare(host: Game) -> void:
	game = host
	var job := host.player.class_id
	if _job != job:
		_job = job
		_index = GearRoutes.build(job)
	_items.clear()
	_terms.clear()
	_labels.clear()
	for id: String in ItemDB.ids():
		if not GearGoals.allowed(id, job):
			continue
		var def := ItemDB.item(id)
		# 正式渠道没有来源的旧样品只为已有持有者或收藏者保留。
		if not _index.has(id) and owned(def) == 0 and id not in game.goals.stars and CatalogInfo.outside(def, job).is_empty():
			continue
		_items.append(def)
		var kind := "random"
		for route: Dictionary in _index.get(id, []):
			kind = route.kind
			if kind != "random":
				break
		_labels[id] = I18n.t(KINDS[kind]) if _index.has(id) else I18n.t("Other sources")
		_terms[id] = " ".join([I18n.t(def.display_name), def.display_name, I18n.t(ItemDB.slot_name(def.slot)),
			I18n.t(ItemDB.rarity_name(def.rarity)), _labels[id], " ".join(CatalogInfo.effects(def)), ArtText.search_terms(def, job), EpicMarks.title(def), EpicMarks.describe(def, EpicMarks.bounds(def).y)]).to_lower()
		if WhiteSockets.accepts(def):
			_terms[id] += " " + I18n.t("Runewords").to_lower() + " " + I18n.t("Gear trait").to_lower()
			_terms[id] += " " + BaseTraits.title(def).to_lower() + " " + BaseTraits.describe_value(def,BaseTraits.value(def,100)).to_lower()
			for word: String in game.player.inventory.words:
				_terms[id] += " " + RuneWords.title(word).to_lower()
	_items.sort_custom(_order)

func _order(a: ItemDef, b: ItemDef) -> bool:
	if a.level != b.level:
		return a.level < b.level
	return ItemDB.rarity_rank(a.rarity) > ItemDB.rarity_rank(b.rarity)

func label(def: ItemDef) -> String:
	return _labels[def.id]

func owned(def: ItemDef) -> int:
	return CatalogInfo.owned(game.player.inventory, def.id)

func filter(query: String, slot: String, mode: int) -> void:
	results.clear()
	var words := query.to_lower().split(" ", false)
	for def in _items:
		if slot != "" and slot != def.slot:
			continue
		if mode == 1 and def.id not in game.goals.stars or mode == 2 and owned(def) > 0 or mode == 3 and def.attune == "":
			continue
		var match_all := true
		for word in words:
			if not _terms[def.id].contains(word):
				match_all = false
				break
		if match_all:
			results.append(def)

func choose(def: ItemDef, stage := "", difficulty := -1) -> void:
	item = def
	sources = _index.get(item.id, []).duplicate() if item != null else []
	sources.sort_custom(_prefer)
	source = 0
	tier = 0
	if sources.is_empty():
		return
	if stage == "" and game.goals.target.get("id") == item.id:
		stage = game.goals.target.stage
		difficulty = game.goals.target.tier
	for i in sources.size():
		if sources[i].stage == stage:
			source = i
			break
	select_route(source, difficulty)

func _prefer(a: Dictionary, b: Dictionary) -> bool:
	var x := reachable(a)
	var y := reachable(b)
	if x != y:
		return x
	return a.kind != "random" and b.kind == "random"

func reachable(row: Dictionary) -> bool:
	var d := WorldDB.dungeon(row.stage)
	if game.dungeon_unlocked(d):
		for i in game.highest_unlocked(d).index + 1:
			if not row.tiers[i].is_empty():
				return true
	return false

## 同一件装备的随机池有等级窗口。首选已开的最高有效档，否则显示最早能掉的一档。
func select_route(index: int, difficulty := -1) -> void:
	source = posmod(index, sources.size())
	var rows: Array = route().tiers
	if difficulty >= 0 and difficulty < rows.size() and not rows[difficulty].is_empty():
		tier = difficulty
		return
	var cap := game.highest_unlocked(dungeon()).index
	for i in range(cap, -1, -1):
		if not rows[i].is_empty():
			tier = i
			return
	for i in rows.size():
		if not rows[i].is_empty():
			tier = i
			return

func route() -> Dictionary:
	return sources[source] if not sources.is_empty() else {}

func dungeon() -> GameData.DungeonDef:
	return WorldDB.dungeon(route().stage) if not sources.is_empty() else null

func active() -> bool:
	return not sources.is_empty() and game.goals.matches(item.id, route().stage, tier)

func toggle_track() -> void:
	if active():
		game.goals.stop()
	elif not sources.is_empty():
		game.goals.track(item.id, route().stage, tier, _job)

static func rate(percent: float) -> String:
	if percent < 0.0:
		return I18n.t("Varies")
	if percent == 0.0:
		return "—"
	if percent < 0.01:
		return "<" + I18n.num(0.01, 2) + "%"
	return I18n.num(percent, 0 if is_equal_approx(roundf(percent), percent) else 2) + "%"

func notes(tab: int) -> Array[String]:
	var lines: Array[String] = []
	if item == null:
		return lines
	if tab == 0:
		return CatalogInfo.effects(item)
	if tab == 1:
		lines = CatalogInfo.affixes(item, tier, route().get("kind", ""), _job)
		if GearDB.signature(item):
			lines.push_front(I18n.t("Fixed affixes  ·  Only the two supporting values can be reforged."))
			lines.push_front(EpicMarks.describe(item, EpicMarks.bounds(item).y))
			lines.push_front(I18n.f("Exclusive · %s  [%s]", [EpicMarks.title(item), EpicMarks.range_text(item)]) + "  ·  " + I18n.t("Max roll"))
			return lines
		if WhiteSockets.accepts(item):
			var known := game.player.inventory.words
			lines.clear()
			if not BaseTraits.rule(item).is_empty():
				lines.append(I18n.f("Gear trait  ·  %s",[BaseTraits.title(item)]) + "  ·  " + I18n.t("Full rune word required"))
				for grade: int in [ItemStack.QUALITY_MIN,ItemStack.QUALITY_MAX]:
					lines.append(I18n.f("Quality %d  ·  %s",[grade,BaseTraits.describe_value(item,BaseTraits.value(item,grade))]))
				lines.append(I18n.t("Triggers on a runeword hit. A transformed skill can trigger it once per cast."))
				lines.append(I18n.t("The highest quality wins for each word, then equipment slot order."))
			lines.append(I18n.f("Runewords found  ·  %d / %d", [known.size(), RuneWords.ids().size()]))
			lines.append(I18n.t("Read clues at the socket workshop. Use every socket from left to right."))
			for id: String in known:
				lines.append(I18n.f("%d sockets", [RuneWords.order(id).size()]) + " · " + RuneWords.title(id) + "  " + RuneWords.description(id))
			lines.append_array(CatalogInfo.roll_notes(item, _job))
			return lines
		if GearDB.variable(item):
			return CatalogInfo.roll_notes(item, _job) + lines
		if lines.is_empty():
			lines.append(I18n.t("No random affixes from this source."))
		else:
			lines.push_front(I18n.f("Random affixes on drop  ·  %d", [GearDB.affix_lines(item)]))
		return lines
	if not sources.is_empty():
		var d := dungeon()
		for rank: String in ["boss", "elite", "normal"]:
			var names := PackedStringArray()
			var units: Dictionary = route().tiers[tier].units.get(rank, {})
			for enemy: String in units:
				var art := RealmArt.enemy(WorldDB.area_of(d.id).id, enemy, d.id)
				var title := I18n.t(art.get("name", MonsterDB.monster(enemy).display_name))
				names.append(title + " " + rate(units[enemy]))
			if not names.is_empty():
				lines.append(rank_name(rank) + "  ·  " + "    /    ".join(names))
		if route().kind == "target":
			lines.append(I18n.t("Salvage for one seal. Exchange rolls fresh affixes."))
	lines.append_array(CatalogInfo.outside(item, _job))
	return lines

static func rank_name(rank: String) -> String:
	if rank == "boss":
		return I18n.t("Boss")
	return I18n.t("Elite foe") if rank == "elite" else I18n.t("Regular foe")
