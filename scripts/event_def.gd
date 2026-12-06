class_name EventDef
extends RefCounted
## 奇遇事件表(data/events.json)里的一种事件, 由 EventDB 读进来。只放数据, 不依赖场景节点。
## 奇遇房里出哪一种由地牢的配置说(GameData.DungeonDef.events, roll_event_room); 怎么用见 RoomEvent(商人 / 治疗 / 赌一把)和 EventChest(宝箱)。
## 行为只有四种(Kind), 名字 / 掉什么 / 卖什么 / 花多少都是这里的数据。

## 事件的种类
enum Kind { CHEST, MERCHANT, HEAL, GAMBLE }
## kind 可以填的值, 和 Kind 一个顺序
const KIND_NAMES := ["chest", "merchant", "heal", "gamble"]

var id := ""
## 名字(英文原文, 翻译键): 进房间的横幅报它、东西的头上写它。不写 = id
var display_name := ""
var kind := Kind.CHEST
## 东西挡不挡路(商人 / 治疗 / 赌一把的; 宝箱看可破坏物自己的 blocking)
var blocking := false
## 宝箱: 可破坏物表里的哪一种(data/breakables.json)。打碎了 = 开了, 掉的东西按它的掉落表
var breakable := ""
## 商人: 开哪家商店(data/shops.json)
var shop := ""
## 治疗: 回最大 HP / MP 的百分之几
var hp := 100.0
var mp := 100.0
## 治疗 / 赌一把: 用一次花多少金币(1 级的地牢里); 赌一把的 per_level: 地牢每比 1 级高一级多花多少
var price := 0
var per_level := 0
## 一趟里能用几次: 治疗不写 1, 赌一把不写 0; 0 = 不限
var uses := 1
## 用了一次放的音效(任务 44; 治疗 / 赌一把用的时候, AudioDB.parse_sound 整理过的); 空 = audio.json 里 event 那一段。宝箱 / 商人的不放
var sound: Dictionary = {}
## 赌一把的结果, 按配置里的顺序, 用的时候按权重抽一条:
## {"weight": 权重, "drop_table": 掉落表的 id} / {"weight": 权重, "damage_pct": 掉最大 HP 的百分之几} / {"weight": 权重}(什么都没有)
var outcomes: Array[Dictionary] = []

## 配置里 kind 的名字 -> 种类; 不认识返回 -1
static func kind_of(p_name: String) -> int:
	return KIND_NAMES.find(p_name)

## 用一次要花多少金币: price + 地牢每比 1 级高一级多花 per_level(只有治疗 / 赌一把有, 别的是 0)
func cost(p_level: int) -> int:
	return price + per_level * maxi(p_level - 1, 0)
