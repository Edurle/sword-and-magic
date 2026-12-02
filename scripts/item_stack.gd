class_name ItemStack
extends RefCounted
## 物品栏里的一格物品: 一个定义 + 数量。装备的数量永远是 1, 消耗品 / 材料可以堆到 max_stack。

var def: ItemDef
var count := 1

func _init(p_def: ItemDef, p_count := 1) -> void:
	def = p_def
	count = p_count
