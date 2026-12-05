class_name QuestGoal
extends RefCounted
## 一个目标: 任务的某一个目标(data/quests.json 里任务的 objectives), 或者一个成就的条件(data/achievements.json 里的 goal)。
## 两种是同一套词汇, 进度都从 QuestLog 的终身计数里来(任务是"接了之后的差", 成就是总数); 只放数据, 不依赖场景节点。
##
##   kill     打死怪: monster 某一种 / rank 某一种身份(normal 普通 / elite 精英 / boss), 都不写 = 任意怪。看计数
##   collect  收集物品(只有任务用): 交任务的时候物品栏里要有 count 个; 交成了拿走(keep = 只看不拿)。不看计数
##   clear    通关地牢: dungeon 某一个, 不写 = 任意。看计数
##   talk     找 npc 说话(送信 / 寻找 NPC 那种, 只有任务用)。看计数
##   level    到了 level 级。不看计数, 看人物现在的等级
##   break    打碎了 count 个可破坏物: breakable 某一种, 不写 = 任意。看计数
##   loot     捡起来 count 件东西(只有成就用): item 某一种, 不写 = 任意。看计数
##   quest    完成了 count 个任务(只有成就用): id 是任务的种类(main / side / daily / repeat), 不写 = 任意。看计数
##
## 配置里写法(每一项是一个对象): {"type": "kill", "monster": "slime", "count": 3}。count 不写 1。
## 够不够一律问 need(): level 的那一种要到它的 level 级, 别的是 count 个
## 界面上一个目标写成"做什么 + 对象 + 进度"(Defeat   Slime   3 / 5): 动词和对象各是 label() / target(), 不拼句子, 数量变了不用换说法

enum Type { KILL, COLLECT, CLEAR, TALK, LEVEL, BREAK, LOOT, QUEST }

## 配置里 type 的写法 -> Type, 一个顺序
const TYPE_NAMES := ["kill", "collect", "clear", "talk", "level", "break", "loot", "quest"]
## kill 的 rank 可以填的身份, 和 Monster.Rank 一个顺序
const RANKS := ["normal", "elite", "boss"]
## 任务的目标可以用哪几种(成就多 loot / quest 两种, 没有 collect / talk)
const QUEST_TYPES := [Type.KILL, Type.COLLECT, Type.CLEAR, Type.TALK, Type.LEVEL, Type.BREAK]
const ACHIEVEMENT_TYPES := [Type.KILL, Type.CLEAR, Type.LEVEL, Type.BREAK, Type.LOOT, Type.QUEST]

var type := Type.KILL
## 要多少(count); talk / level 是 1
var count := 1
## 怪 / 道具 / 地牢 / 可破坏物 / NPC / 任务种类的 id; "" = 任意
var id := ""
## kill 专用: 身份(Monster.Rank); -1 = 不看身份
var rank := -1
## collect 专用: 交任务的时候东西拿不拿走(false = 拿走)
var keep := false
## level 专用: 到了几级
var level := 1

func _init(p_type := Type.KILL) -> void:
	type = p_type

## 到了多少算够: level 是它的 level, 别的是 count(进度拿它比、也拿它封顶)
func need() -> int:
	return level if type == Type.LEVEL else count

## 这个目标看 QuestLog.counters 里的哪一笔; 不看计数的(collect / level)是 ""
func key() -> String:
	match type:
		Type.KILL:
			if id != "":
				return "kill:" + id
			return "kill_rank:" + RANKS[rank] if rank >= 0 else "kill:"
		Type.CLEAR:
			return "clear:" + id
		Type.TALK:
			return "talk:" + id
		Type.BREAK:
			return "break:" + id
		Type.LOOT:
			return "item:" + id if id != "" else "loot:"
		Type.QUEST:
			return "quest:" + id
	return ""

## 目标做什么(英文原文, 翻译键): Defeat / Collect / Clear / Talk to / Reach / Break / Pick up / Complete
func label() -> String:
	match type:
		Type.KILL:
			return "Defeat"
		Type.COLLECT:
			return "Collect"
		Type.CLEAR:
			return "Clear"
		Type.TALK:
			return "Talk to"
		Type.LEVEL:
			return "Reach"
		Type.BREAK:
			return "Break"
		Type.LOOT:
			return "Pick up"
	return "Complete"

## 目标是谁(已翻译): 怪 / 道具 / 地牢 / 可破坏物 / NPC 的名字; 不指某一种的时候是"任意……"的那一句; level 是 "Lv.N"
func target() -> String:
	match type:
		Type.KILL:
			if id != "":
				return I18n.t(MonsterDB.monster(id).display_name)
			if rank >= 0:
				return I18n.t(RANK_TARGETS[rank])
			return I18n.t("any monster")
		Type.COLLECT:
			return I18n.t(ItemDB.item(id).display_name)
		Type.CLEAR:
			return I18n.t(WorldDB.dungeon(id).display_name) if id != "" else I18n.t("any dungeon")
		Type.TALK:
			return TownDB.npc_name(id)
		Type.LEVEL:
			return "Lv.%d" % level
		Type.BREAK:
			return I18n.t(BreakableDB.breakable(id).display_name) if id != "" else I18n.t("any breakable")
		Type.LOOT:
			return I18n.t(ItemDB.item(id).display_name) if id != "" else I18n.t("any item")
	return I18n.t(QuestDef.KIND_TEXTS[QuestDef.kind_of(id)]) if id != "" else I18n.t("any quest")

## kill 只看身份的时候, 对象那一格写什么(英文原文, 翻译键)
const RANK_TARGETS := ["a normal monster", "an elite monster", "a boss"]

## "做什么  对象"(已翻译): "Defeat  Slime" / "Talk to  Guard"。数和进度另外写
func text() -> String:
	return "%s  %s" % [I18n.t(label()), target()]

## 一个目标的进度写成一行(已翻译): "Defeat  Slime   1 / 3"(追踪栏 / 任务窗口的说明里用); now = 现在到了多少
func progress_text(now: int) -> String:
	return "%s   %d / %d" % [text(), now, need()]
