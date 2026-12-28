class_name QuestRoute
extends RefCounted
## 收集委托按本区真实掉落、首领专属件和当前职业的定向奖励推荐房间。
## 当前委托的下一站。只读任务日志、实际出怪与掉落表和城镇出口。
## 指定通关地牢始终精确定位。其余地点只是建议，不给玩家改追踪、解锁或传送。

var quest: QuestDef
var goal: QuestGoal
var index := -1
var dungeon: GameData.DungeonDef
var area: GameData.AreaDef
var npc := ""
var district: GameData.PlaceDef
var offer := false
var hand_in := false
var suggested := false

static func resolve(game: Game, id: String) -> QuestRoute:
	if id.is_empty():
		return null
	var q := QuestDB.quest(id)
	if q == null:
		return null
	var p := game.player
	var book := p.quests
	var result := QuestRoute.new()
	result.quest = q
	if not book.active.has(id):
		if book.can_accept(q, p.level, p.class_id) != "":
			return null
		result.offer = true
		result.npc = q.giver
	elif book.is_ready(q, p):
		if q.auto:
			return null
		result.hand_in = true
		result.npc = q.turn_in
	else:
		# 前面的目标已满足时继续找。先完成地牢目标，再去找接收人。
		for i in q.goals.size():
			var g := q.goals[i]
			if book.progress_of(q, i, p) >= g.need():
				continue
			if g.type == QuestGoal.Type.TALK:
				result.npc = g.id
			elif g.type == QuestGoal.Type.CLEAR and g.id != "":
				result.dungeon = WorldDB.dungeon(g.id)
			else:
				# 苗床有固定的三只目标。等级再高也不用去别的大陆碰运气。
				result.dungeon = WorldDB.dungeon("forest_trail") if q.id == "slime_hunt" else _recommend(game, g)
				result.suggested = result.dungeon != null
			if result.npc != "" or result.dungeon != null:
				result.goal = g
				result.index = i
				break
	if result.npc != "":
		result.district = TownDB.npc_place(result.npc)
		if result.district == null:
			return null
	elif result.dungeon != null:
		result.area = WorldDB.area_of(result.dungeon.id)
		if result.area != null:
			result.district = TownDB.start_town().place_of_portal(result.area.id)
	else:
		return null
	return result

## 只在匹配的地牢里选：已开放优先，其次不超等级、接近人物当前等级，同分沿用配置顺序。
static func _recommend(game: Game, g: QuestGoal) -> GameData.DungeonDef:
	var best: GameData.DungeonDef
	var lowest := INF
	for region in WorldDB.areas():
		for d in region.dungeons:
			var delta := d.level - game.player.level
			var cost := float(absi(delta)) + (1000.0 if delta > 0 else 0.0)
			if not game.dungeon_unlocked(d):
				cost += 10000.0
			if cost < lowest and matches(g, d, game.player.class_id):
				best = d
				lowest = cost
	return best

static func matches(g: QuestGoal, d: GameData.DungeonDef, job := "") -> bool:
	if d == null:
		return false
	match g.type:
		QuestGoal.Type.CLEAR:
			return g.id == "" or d.id == g.id
		QuestGoal.Type.LEVEL:
			return true
		QuestGoal.Type.BREAK:
			if d.breakable_count.y > 0:
				for entry in d.breakables:
					if g.id == "" or entry.id == g.id:
						return true
		QuestGoal.Type.KILL, QuestGoal.Type.COLLECT, QuestGoal.Type.LOOT:
			if g.type != QuestGoal.Type.KILL and not g.id.is_empty():
				var info := HuntDB.room_info(d.id)
				if not info.is_empty() and g.id in [HuntDB.SEAL, info.supply, info.relic, HuntDB.target(d.id, job)]:
					return true
				if g.id == BossTrophyDB.item_for(d.id) or g.id in DropDB.trophies(d.boss, job) or g.id == DropDB.trophy_material(d.boss):
					return true
			if _source(g, d.boss, Monster.Rank.BOSS, d.id):
				return true
			for entry in d.monsters + d.boss_minions:
				if _source(g, entry.id, Monster.Rank.NORMAL, d.id):
					return true
			if d.elite_rooms > 0:
				for entry in d.elites:
					if _source(g, entry.id, Monster.Rank.ELITE, d.id):
						return true
	return false

static func _source(g: QuestGoal, monster: String, rank: int, room: String) -> bool:
	if monster == "":
		return false
	if g.type == QuestGoal.Type.KILL:
		return (g.id == "" or g.id == monster) and (g.rank < 0 or g.rank == rank)
	var def := MonsterDB.monster(monster)
	if def == null or def.drop_table == "":
		return false
	if g.id in DropDB.provisions(monster):
		return true
	var table := DropDB.table(HuntDB.base_table(room, monster, def.drop_table))
	if table != null:
		for row in table.drops:
			if row.id == g.id and row.chance > 0.0:
				return true
	return false

func target() -> String:
	return I18n.t(dungeon.display_name) if dungeon != null else TownDB.npc_where(npc)

func objective(p: Player) -> String:
	if offer:
		return I18n.f("Meet %s", [TownDB.npc_name(npc)])
	if hand_in:
		return I18n.f("Report to %s", [TownDB.npc_name(npc)])
	return goal.progress_text(p.quests.progress_of(quest, index, p))

func link() -> String:
	if suggested:
		return I18n.f("Suggested · %s", [target()])
	return I18n.f("Locate · %s", [target()])

## 走两边都有出口的街道，包括实际从地牢回来时抵达的门。找不到路时不穿墙画线。
func road(game: Game) -> Array[Vector2i]:
	if district == null:
		return []
	var town := game.place as PlaceMap
	var book := town.def if town != null else TownDB.start_town()
	var start := town.cell if town != null else game._town_arrival_cell(book)
	return path(book, start, district.cell)

static func path(book: GameData.MapDef, start: Vector2i, end: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if book == null or book.place_at(start) == null:
		return result
	var frontier: Array[Vector2i] = [start]
	var prev := {start: start}
	while not frontier.is_empty():
		var here: Vector2i = frontier.pop_front()
		if here == end:
			while here != start:
				result.push_front(here)
				here = prev[here]
			result.push_front(start)
			return result
		for dir: int in DungeonLayout.DIRS:
			var next := DungeonLayout.step(here, dir)
			if not prev.has(next) and book.can_walk(here, dir):
				prev[next] = here
				frontier.append(next)
	return result

static func direction(steps: Array[Vector2i]) -> int:
	if steps.size() > 1:
		for dir: int in DungeonLayout.DIRS:
			if DungeonLayout.step(steps[0], dir) == steps[1]:
				return dir
	return -1

func instruction(game: Game, steps: Array[Vector2i]) -> String:
	if steps.is_empty():
		return I18n.t("No walking route")
	var dir := direction(steps)
	if dir >= 0:
		var town := game.place as PlaceMap
		var book := town.def if town != null else TownDB.start_town()
		var label := I18n.t(book.place_at(steps[1]).display_name)
		return ["←", "→", "↑", "↓"][dir] + "   " + label
	if npc != "":
		return I18n.f("Meet %s", [TownDB.npc_name(npc)])
	return I18n.f("Gate   %s", [I18n.t(area.display_name)])
