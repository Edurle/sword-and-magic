class_name EventChest
extends Breakable
## 奇遇房里的宝箱(事件表里 kind = chest 的事件, 见 EventDB): 就是一种可破坏物——打碎了 = 开了, 掉的东西按可破坏物自己的掉落表
## (Breakable._drop_rewards: 按房间的等级, 吃地牢难度的倍率)。怎么打、谁能打、怎么掉都在 Breakable 和 BattleSpace 里, 这里不重复。
## 多出来的只有状态, 记在它的事件状态里(和 Dungeon 记着的是同一个字典, Dungeon._event_states): 开了的那一下写 opened, 每挨一下写还剩几下——
## 离开房间以后再进来, 开过的宝箱不再摆、打了一半的还是剩那么多下(Room._place_event)。
## opened 写在碎的那一下、不等离开房间的时候去看节点还在不在: 换房间的滑动途中飞行物还能把它打碎, 那时候房间已经不在眼前了。
## 生成走 EventDB.spawn(id, state), 不要直接实例化。

## 这个事件的状态(和 Dungeon 记着的是同一个字典): {"opened": true} = 开过了; "left" = 还能挨几下(挨过打才有)
var state: Dictionary = {}

func take_hit(attacker: Entity, strength := 1, cause: Dictionary = {}) -> void:
	super(attacker, strength, cause)
	state["left"] = left

func _break(attacker: Entity, cause: Dictionary) -> void:
	state["opened"] = true
	super(attacker,cause)
