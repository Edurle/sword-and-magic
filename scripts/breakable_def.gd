class_name BreakableDef
extends RefCounted
## 可破坏物表(data/breakables.json)里的一种, 由 BreakableDB 读进来。只放数据, 不依赖场景节点。
## 画面是占位的形状(shape, 见 Breakable._draw), 数值都在这里: 同一个形状配上别的颜色 / 大小就是另一种可破坏物。

var id := ""
## 名字(英文原文, 翻译键): 任务的目标里会写"打碎几个什么"。不写 = id
var display_name := ""
## 画成什么样: Breakable.SHAPES 里的一个(占位的画法, 以后换成图片 / Spine)
var shape := "pot"
## 打几下碎(>= 1): 每挨一下减 1, 到 0 就碎。和伤害的大小无关
var hits := 1
## 脚底占地(宽 × 纵深), 只用于地形卡位。受击框 = 占地区域往上长 height 那么高
var size := Vector2(26, 18)
## 身体离地多高(像素): 画面的高度, 也是受击框的高度
var height := 40.0
## 挡不挡路: true = 没碎的时候和障碍一样卡脚底(登记方式同 Obstacle); false = 只参与画面。碎了都不挡
var blocking := true
## 两个颜色(占位画法的主体 / 描边和配件)
var body := Color("a07a4c")
var accent := Color("3a3f4c")
## 掉落表的 id(data/drops.json 里 monsters 的 id, 和怪物共用那套掉落表); 空 = 不掉东西
var drop_table := ""
