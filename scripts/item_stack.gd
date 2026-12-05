class_name ItemStack
extends RefCounted
## 物品栏里的一格物品: 一个定义 + 数量, 装备还带着这一件自己的数据(强化等级 / 耐久)。
## 装备的数量永远是 1(一件一格, 实例数据才有地方放), 消耗品 / 材料可以堆到 max_stack。
## 新建的一格是新的: 没强化、满耐久(怪物掉的、商店买的、开局礼包都从这里出)。强化 / 磨损改的是这一格(规则在 Inventory),
## 它离开物品栏(扔在地上、卖进回购列表)再回来数据还在; 存档里不是默认值的才写出来(见 to_save / from_save)

var def: ItemDef
var count := 1
## 强化等级(只有装备有意义; 见 GearDB)
var plus := 0
## 还剩多少耐久(小数, 显示的时候向上取整)。不会磨损的装备(ItemDef.durability 是 0)是 0
var durability := 0.0

func _init(p_def: ItemDef, p_count := 1) -> void:
	def = p_def
	count = p_count
	durability = float(def.durability) if def != null else 0.0

## 从这一格里分出 n 个单独的一格, 带上这一件的数据; 调用的人负责把原格子的数量减掉
func split(n: int) -> ItemStack:
	var s := ItemStack.new(def, n)
	s.plus = plus
	s.durability = durability
	return s

## 这一件会不会磨损(配置了耐久)
func wears() -> bool:
	return def != null and def.durability > 0

## 磨损了: 耐久到了 0。属性、强化的加成、套装的件数都不再算它(见 Inventory.stat_totals); 修好就回来
func is_broken() -> bool:
	return wears() and durability <= 0.0

## 显示的耐久(向上取整): 23.0 是 23, 22.8 也是 23。磨损的时候已经对齐到千分之一了(Inventory.wear), 浮点误差不会到这里
func durability_shown() -> int:
	return ceili(durability) if wears() else 0

## 掉了几点耐久 = 上限 - 显示的耐久(23.8 和 23 算一样): 修理按它收钱
func durability_lost() -> int:
	return int(def.durability) - durability_shown() if wears() else 0

## 名字前面的强化等级: "+3 "; 没强化是空串(名字拼在它后面: 物品栏的格子 / 地上的物品 / 货单 / 提示框)
func prefix() -> String:
	return "+%d " % plus if plus > 0 else ""

## 强化的属性加成(键 -> 数值); 没强化是空的
func enhance_stats() -> Dictionary:
	return GearDB.enhance_stats(def.slot, plus) if def != null and plus > 0 else {}

## 存档 / 回购列表里的一格: {"id", "count"}, 强化过 / 磨损过的再带上 "plus" / "durability"
func to_save() -> Dictionary:
	var out := {"id": def.id, "count": count}
	if plus > 0:
		out["plus"] = plus
	if durability_lost() > 0:
		out["durability"] = durability
	return out

## 从存档的一格拼回来(SaveDB 已经校验过): 不是默认值的才写出来, 没写的就是默认
static func from_save(data: Dictionary) -> ItemStack:
	var s := ItemStack.new(ItemDB.item(str(data.get("id", ""))), int(data.get("count", 1)))
	s.plus = int(data.get("plus", 0))
	if s.wears() and data.has("durability"):
		s.durability = clampf(float(data["durability"]), 0.0, float(s.def.durability))
	return s
