class_name QuestDef
extends RefCounted
## 任务表(data/quests.json)里的一个任务, 由 QuestDB 读进来。只放数据, 不依赖场景节点。
## 人物接没接、进度多少、完成过几次在人物身上的 QuestLog(quest_log.gd)。
##
##   kind       种类: 主线 / 支线 / 每日 / 重复。主线和支线一次性, 完成过就不能再接; 每日的每天重置一次(几点在 QuestDB.daily_reset_hour);
##              重复的交了马上能再接。主线另外有两条规矩: 接上就追踪; 人物的等级过了它的等级一定距离之后可以直接完成(QuestDB.past_after)
##   giver      给任务的 NPC(towns.json 里 NPC 摆设的 npc); turn_in 交任务的 NPC, 不写 = 给任务的那个
##   level      接任务要求的等级; requires 要先完成的任务
##   goals      目标, 都够了才能交(auto 的当场自动完成)
##   advance    可选: 交了这个任务转成哪一档职业(职业表 classes.json 的 id; 转职 / 觉醒只走任务, 见 QuestLog.complete / Player.advance_to)。
##              这种任务不能是主线("完成过去的任务"不该替人转职), 只有现在的职业能转到它的人才接得了(QuestLog.can_accept)
##   rewards    奖励: {"exp": 经验, "gold": 金币, "qp": 特性点数(个性技能用, 见 Player.gain_qp), "items": [{"id": 道具, "count": 几个}]}
##              (见 QuestDB.parse_rewards)

## 种类: 主线 / 支线 / 每日 / 重复
enum Kind { MAIN, SIDE, DAILY, REPEAT }
## 配置里 kind 的写法 -> Kind, 一个顺序
const KIND_NAMES := ["main", "side", "daily", "repeat"]
## 每一种叫什么(英文原文, 翻译键)
const KIND_TEXTS := ["Main quest", "Side quest", "Daily quest", "Repeatable quest"]

var id := ""
var display_name := ""
var desc := ""
var kind := Kind.SIDE
## 给任务的 NPC / 交任务的 NPC(towns.json 里 NPC 摆设的 npc)
var giver := ""
var turn_in := ""
## 接任务要求的等级
var level := 1
## 要先完成的任务(任务 id, 按配置里的顺序)
var requires: Array[String] = []
var goals: Array[QuestGoal] = []
## 目标够了就自动完成、发奖(不用回 NPC 那儿交)
var auto := false
## 交了这个任务转成哪一档职业(职业表的 id); "" = 普通的任务
var advance := ""
## 奖励: exp / gold / qp 是整数(不写 0), items 是 [{"id", "count"}] 的列表(不写空的)
var rewards: Dictionary = {}

## kind 的名字(配置里的写法)-> 种类; 不认识返回 -1
static func kind_of(p_name: String) -> int:
	return KIND_NAMES.find(p_name)

## 一次性的任务(主线 / 支线): 完成过就不能再接
func is_once() -> bool:
	return kind == Kind.MAIN or kind == Kind.SIDE
