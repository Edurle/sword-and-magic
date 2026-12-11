class_name AilmentDef
extends RefCounted
## 异常状态的一种(data/ailments.json 里的一项), 由 AilmentDB 读进来。只放数据, 不依赖场景节点。
##
## 行为有五种(Type): 持续伤害(dot)、眩晕(stun)、冰冻(freeze)、束缚(root)、减速(slow, 霜冻那种: 挂着的时候按 stats 减属性, 任务 66)。
## 规则在 Entity.apply_ailment / _tick_ailments, 这里只有它是哪一种、叫什么、什么颜色、减哪些属性。同一种异常在目标身上同时只挂一份, 不叠加(Entity.apply_ailment)

## 类型(配置里的写法见 AilmentDB.TYPE_IDS)和意思:
##   DOT     持续伤害: 每隔 AilmentDB.interval 秒掉一次血, 每一跳是上的时候按施放者的攻击力算好的一个数
##   STUN    眩晕: 动不了(不能移动 / 跳跃 / 攻击 / 放技能)
##   FREEZE  冰冻: 动不了, 冻成一块冰(动画停住、染成冰蓝色)
##   ROOT    束缚: 走不了(不能移动 / 跳跃 / 冲刺), 能攻击 / 放技能
##   SLOW    减速类: 挂着的时候按 stats 减属性(移速 / 攻速那种), 不掉血、不动不了手; 霸体、浮空的照样上(它不是控制), 见 Entity.ailment_stats
enum Type { DOT, STUN, FREEZE, ROOT, SLOW }

var id := ""
## 名字(英文原文, 翻译键; 显示的时候才翻译): 中招时飘一下、状态图标里的字
var display_name := ""
var type := Type.DOT
## 持续伤害的每秒伤害按魔法攻击力算(不写 = 物理攻击力); 别的类型不用
var magic := false
## 状态图标 / 飘字 / 身上染色的颜色
var color := Color.WHITE
## 减速类挂着的时候给的属性减成: 键(ItemDB.STAT_INFO)-> 数值(一般是负数); 别的类型是空的
var stats: Dictionary = {}

## 是不是控制类(眩晕 / 冰冻 / 束缚): 霸体的、浮空 / 倒地的目标不上(见 Entity.can_take_ailment)
func controls() -> bool:
	return type == Type.STUN or type == Type.FREEZE or type == Type.ROOT

## 是不是动不了(眩晕 / 冰冻): 和受击硬直 / 倒地 / 起身一样算 is_disabled
func stops() -> bool:
	return type == Type.STUN or type == Type.FREEZE

## 被魔法护盾挡着的那一下, 它带的这一种异常上不上得了: 控制类的和减速类的都上不了(魔法护盾下魔法伤害的控制效果、减益都无效), 持续伤害照常(见 Entity.try_ailment)
func warded_blocks() -> bool:
	return controls() or type == Type.SLOW
