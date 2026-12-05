class_name AchievementDef
extends RefCounted
## 成就表(data/achievements.json)里的一个成就, 由 AchievementDB 读进来。只放数据, 不依赖场景节点。
## 成就是"一辈子做到了什么"(打死过多少怪、通关过多少次……): 条件 goal 和任务的目标是同一套词汇(见 QuestGoal), 看的是 QuestLog 里的终身计数;
## 达成了给成就点(points), 所有成就的分加起来到了哪一档(AchievementDB.stages)就是哪个称号。达没达成、分数在 QuestLog

var id := ""
## 哪一类(英文原文, 翻译键; 界面上按它分组)
var category := ""
var display_name := ""
var desc := ""
var points := 0
var goal: QuestGoal = null
## 奖励, 写法同任务的(QuestDB.parse_rewards)
var rewards: Dictionary = {}
