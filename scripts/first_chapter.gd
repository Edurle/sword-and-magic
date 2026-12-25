class_name FirstChapter
extends RefCounted
## 迟到的影子。既有的四个委托共用一条线，章节进度永远由任务日志推导。
const QUESTS := ["slime_hunt", "trail_report", "ruins_sweep", "tower_pass"]
const STOPS := ["forest_trail", "thunder_ruins", "root_labyrinth"]

static func includes(q: QuestDef) -> bool:
	return q != null and q.kind == QuestDef.Kind.MAIN and q.id in QUESTS

static func next_offer(p: Player) -> QuestDef:
	var log := p.quests
	for id: String in QUESTS:
		if log.is_done(id):
			continue
		var q := QuestDB.quest(id)
		if not includes(q) or log.can_accept(q, p.level, p.class_id) != "":
			return null
		return q
	return null

## 仅编排配置中的温室。允许自由探索，首访先打过温室再接下讨伐时，依然能找到三只史莱姆。
static func use_opening(game: Game, d: GameData.DungeonDef, diff: GameData.DifficultyDef) -> bool:
	if d.opening.is_empty() or d != WorldDB.dungeon(d.id) or (diff != null and diff.index != 0):
		return false
	var log := game.player.quests
	return game.cleared_rank(d.id) == 0 or (log.active.has("slime_hunt") and not log.is_ready(QuestDB.quest("slime_hunt"), game.player))

## 依次往右、右、上、右、右。所有门依然按锚格生成，休息室前后均可返回。
static func greenhouse(d: GameData.DungeonDef) -> DungeonLayout:
	var rooms: Array[RoomDef] = [
		RoomDef.new(Vector2i(0, 1)),
		RoomDef.new(Vector2i(1, 1)),
		RoomDef.new(Vector2i(2, 1)),
		RoomDef.new(Vector2i(2, 0), Vector2i.ONE, RoomDef.Kind.ELITE),
		RoomDef.new(Vector2i(3, 0), Vector2i.ONE, RoomDef.Kind.EVENT),
		RoomDef.new(Vector2i(4, 0), DungeonLayout.BOSS_SIZE, RoomDef.Kind.BOSS, Vector2i.ZERO),
	]
	for i in rooms.size():
		rooms[i].sequence = i
	rooms[1].lineup.assign(d.opening.nursery)
	rooms[2].lineup.assign(d.opening.pump)
	rooms[3].lineup.append(d.opening.elite)
	rooms[4].event_id = d.opening.event
	rooms[5].lineup.append(d.boss)
	rooms[5].lineup.append_array(d.opening.minions)
	var layout := DungeonLayout.from_rooms(rooms, rooms.front().cell, rooms.back().cell)
	layout.rng_seed = 1717
	return layout

static func room_title(index: int) -> String:
	match index:
		0: return I18n.t("Ticket booth")
		1: return I18n.t("Nursery beds")
		2: return I18n.t("Pump room")
		3: return I18n.t("Skyglass garden")
		4: return I18n.t("Duty office")
		5: return I18n.t("The lift shaft")
	return ""

## 提示跟随改键。老存档没学火球或锁了指令时，不引导按失效的连招。
static func _lesson(p: Player) -> String:
	var j := SkillDB.action_key("attack")
	var u := SkillDB.action_key("heavy_attack")
	if JobDB.owns(p.class_id, "archer"):
		return I18n.f("%s ×3 pierces two. Hold %s at 20 Aim.", [j, u])
	if JobDB.owns(p.class_id, "warrioress"):
		return I18n.f("%s ×2 then %s launches. %s in air slams down.", [j, u, u])
	if JobDB.owns(p.class_id, "steamwright"):
		return I18n.f("%s ×2 fires rivets. Step in for the third punch.", [j])
	if JobDB.owns(p.class_id, "sorceress") and Settings.option("commands") and p.skills.is_learned("fire_ball") and not p.skills.is_locked("fire_ball"):
		return I18n.f("Tap %s · %s · %s quickly for Fireball and a sigil.", [j, j, u])
	return ""

static func opening_hint(index: int, cleared: bool, read: bool, p: Player = null) -> String:
	if index == 1 and not cleared and p != null:
		var tip := _lesson(p)
		if not tip.is_empty():
			return tip
	match index:
		0: return I18n.t("Bare footprints cross the ticket counter and vanish into the nursery.")
		1: return I18n.t("The cart can pass. Follow the tracks to the pump room.") if cleared else I18n.t("Three slimes in lily caps. Line them up for a single combo.")
		2: return I18n.t("The wet prints lead up into the garden.") if cleared else I18n.t("Step off the vine's line of attack. Watch for dust from the moth.")
		3: return I18n.t("A brass tag marked 17 lies in the clippings.") if cleared else I18n.t("One old vine guards the gate. Step aside, then strike.")
		4: return I18n.t("Ledger 17. Child returned. Shadow still in transit.") if read else I18n.f("Press %s near the trader for supplies. Strangler waits ahead.", [SkillDB.action_key("pick_up")])
		5: return I18n.t("Take out the moth first, then move clear of the vines.")
	return ""

static func lead(q: QuestDef, p: Player) -> String:
	match q.id:
		"slime_hunt": return I18n.t("A child's shadow followed a flower cart west.")
		"trail_report":
			if p.quests.count("clear:forest_trail") > 0:
				return I18n.t("Show the merchant the brass tag you found.")
			return I18n.t("Ask the merchant where the footprints end.")
		"ruins_sweep": return I18n.t("A bell wire snapped at the old sawmill.")
	return I18n.t("The guard has traced the wire beneath the tree.")

static func finding(id: String, read: bool) -> String:
	match id:
		"forest_trail":
			return I18n.t("Tag 17 matches the ledger. The girl is home. Her shadow is still here.") if read else I18n.t("A tag from the city gates. Why was it buried under the greenhouse?")
		"thunder_ruins": return I18n.t("Three short tugs, one long. The severed wire runs beneath the mother tree.")
		"root_labyrinth": return I18n.t("The roots open. A little shadow takes the hand of the last sleeper.")
	return ""
