class_name BreakableDef
extends RefCounted
## 可破坏物表(data/breakables.json)里的一种, 由 BreakableDB 读进来。只放数据, 不依赖场景节点。
## 画面是占位的形状(shape, 见 Breakable._draw), 数值都在这里: 同一个形状配上别的颜色 / 大小就是另一种可破坏物。

var id := ""
## 被击破时洒落一次的环境机关，普通容器为空。
var spill: TrapDef = null
## 名字(英文原文, 翻译键): 任务的目标里会写"打碎几个什么"。不写 = id
var display_name := ""
## 画成什么样: Breakable.SHAPES 里的一个; 没配画面(下面的 visual)的时候按它程序画
var shape := "pot"
## 画面(任务 44, 配置里的 visual; 见 BreakableDB 的文件头): {"idle": 画面, "hit": 挨过打之后的画面(可选), "break": 碎的时候的特效(可选)}。
## 空 = 按 shape 程序画
var visual: Dictionary = {}
## 打几下碎(>= 1): 通常每段减 1，裂墙和冰柱也受破韧影响, 到 0 就碎。和伤害的大小无关
var hits := 1
## 脚底占地(宽 × 纵深), 只用于地形卡位。受击框 = 占地区域往上长 height 那么高
var size := Vector2(71, 49)
## 身体离地多高(像素): 画面的高度, 也是受击框的高度
var height := 110.0
## 受击圆的半径(像素, 任务 64; 配置里的 hurt_radius): 圆心 = 占地区域的中心(落脚点), 别人的攻击 / 技能在地上的范围(HitArea)碰到它、
## 高度够得着才打得碎(见 Hitbox.reaches)。<= 0 = 没写, 取占地宽度的一半
var hurt_radius := -1.0
## 挡不挡路: true = 没碎的时候和障碍一样卡脚底(登记方式同 Obstacle); false = 只参与画面。碎了都不挡
var blocking := true
## 两个颜色(占位画法的主体 / 描边和配件)
var body := Color("a07a4c")
var accent := Color("3a3f4c")
## 掉落表的 id(data/drops.json 里 monsters 的 id, 和怪物共用那套掉落表); 空 = 不掉东西
var drop_table := ""

## 配没配画面(配了就不再程序画)
func has_visual() -> bool:
	return visual.has("idle")

## 现在该显示的画面(Art.parse 整理过的 visual): 挨过打、配了 hit 的换 hit 那个, 不然 idle。空 = 程序画
func visual_state(damaged: bool) -> Dictionary:
	if damaged and visual.has("hit"):
		return visual["hit"]
	return visual.get("idle", {})
