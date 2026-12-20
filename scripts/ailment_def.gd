class_name AilmentDef
extends RefCounted
## 异常状态的一种(data/ailments.json 里的一项), 由 AilmentDB 读进来。只放数据, 不依赖场景节点。
##
## 行为有十一种(Type): 持续伤害(dot)、眩晕(stun)、冰冻(freeze)、束缚(root)、减速(slow, 霜冻那种: 挂着的时候按 stats 减属性, 任务 66)、
## 睡眠 / 石化 / 混乱 / 失明 / 诅咒 / 破甲(任务 83, DNF 剩下的那几种典型的异常状态)。
## 规则在 Entity.apply_ailment / _tick_ailments, 这里只有它是哪一种、叫什么、什么颜色、减哪些属性。
## 同一种异常在目标身上可以叠几层(AilmentDef.stack, 任务 83): 每一层自己的钟、自己的一跳多少; 不写 stack 的还是只有一份、不叠加

## 类型(配置里的写法见 AilmentDB.TYPE_IDS)和意思:
##   DOT         持续伤害: 每隔 AilmentDB.interval 秒掉一次血, 每一跳是上的时候按施放者的攻击力算好的一个数
##   STUN        眩晕: 动不了(不能移动 / 跳跃 / 攻击 / 放技能), 头顶转星星
##   FREEZE      冰冻: 动不了, 冻成一块冰(动画停住、染成冰蓝色); 和写了 thaw 的持续伤害不能共存(见 thaw)
##   ROOT        束缚: 走不了(不能移动 / 跳跃 / 冲刺), 能攻击 / 放技能
##   SLOW        减速类: 挂着的时候按 stats 减属性(移速 / 攻速那种), 不掉血、不动不了手; 霸体、浮空的照样上(它不是控制), 见 Entity.ailment_stats
##   SLEEP       睡眠: 动不了, 头顶飘 zzz; 挨了一下就醒(打中 / 没打中都醒, 见 Entity.wake_up); 可以写 regen(挂着的怪每秒回血)
##   PETRIFY     石化: 动不了, 动画停住、染成石头的颜色; 可以写 stats(石化期间受到的伤害少百分之几那种)
##   CONFUSE     混乱: 人物的方向键上下左右颠倒(照样能走能出手), 怪物站着不动、不出招; 算控制(见 controls), 但不作废手里正出着的招
##   BLIND       失明: 人物的视野变黑(只剩身边一圈, 见 Blindfold); 可以写 stats(命中率那种)
##   CURSE       诅咒: 挂着的时候按 stats 减属性(四维那种), 同减速类
##   ARMOR_BREAK 破甲: 挂着的时候防御力(物防 / 魔防)按 defense 百分比降低, 见 Entity.guard_against
enum Type { DOT, STUN, FREEZE, ROOT, SLOW, SLEEP, PETRIFY, CONFUSE, BLIND, CURSE, ARMOR_BREAK }

var id := ""
## 名字(英文原文, 翻译键; 显示的时候才翻译): 中招时飘一下、状态图标里的字
var display_name := ""
var type := Type.DOT
## 持续伤害的每秒伤害按魔法攻击力算(不写 = 物理攻击力); 别的类型不用
var magic := false
## 状态图标 / 飘字 / 身上染色的颜色
var color := Color.WHITE
## 挂着的时候给的属性减成: 键(ItemDB.STAT_INFO)-> 数值(一般是负数); 减速类 / 诅咒必写, 石化 / 失明可选, 别的类型是空的
var stats: Dictionary = {}
## 最多叠几层(只有持续伤害能写): 1 = 只有一份、不叠加(不写也是它); >= 2 = 最多这么多层, 满了顶掉剩的时间最短的那一层; 0 = 不限
var stack := 1
## 和冰冻的联动(只有持续伤害能写; -1 = 没有这条): 它落在冰冻中的目标身上、或者冰冻落在带着它的目标身上, 冰冻解除、它还没跳的伤害
## 加百分之几一次性结算、两种同时消失(和 DNF 2022 年以后的灼伤 x 冰冻一样, 见 Entity._settle_thawed
var thaw := -1.0
## 挂着的时候怪物每秒回最大生命的百分之几(只有睡眠能写; 0 = 不回)
var regen := 0.0
## 防御力降低百分之几(只有破甲能写, 必写; 0 ~ 100)
var defense := 0.0

## 是不是控制类(眩晕 / 冰冻 / 束缚 / 睡眠 / 石化 / 混乱): 霸体的、浮空 / 倒地的目标不上(见 Entity.can_take_ailment),
## 同时只挂一种, 再上一种就换掉原来的; 持续时间按等级差放大 / 缩小
func controls() -> bool:
	return type == Type.STUN or type == Type.FREEZE or type == Type.ROOT or type == Type.SLEEP or type == Type.PETRIFY or type == Type.CONFUSE

## 是不是动不了(眩晕 / 冰冻 / 睡眠 / 石化): 和受击硬直 / 倒地 / 起身一样算 is_disabled。混乱不算(人物照样能动手, 怪物只是不出招)
func stops() -> bool:
	return type == Type.STUN or type == Type.FREEZE or type == Type.SLEEP or type == Type.PETRIFY

## 上上去要不要作废目标手里正出着的招 / 打断读条(动不了的那几种要, 混乱不要: DNF 的混乱不打断动作)
func halts() -> bool:
	return controls() and type != Type.CONFUSE

## 是不是动画停住的那两种(冰冻 / 石化): 停在当前这一帧、染得重
func holds_still() -> bool:
	return type == Type.FREEZE or type == Type.PETRIFY

## 是不是减属性 / 减防御的那种(霜冻 / 失明 / 诅咒 / 破甲): 和减益一个待遇——被魔法护盾挡着的那一下上不了, 霸体、浮空的照样上
func degrades() -> bool:
	return type == Type.SLOW or type == Type.BLIND or type == Type.CURSE or type == Type.ARMOR_BREAK

## 挂着的时候改不改身上的属性(写了 stats 的): 上了 / 没了要重新算能力, 见 Entity._on_ailments_changed
func alters_stats() -> bool:
	return not stats.is_empty()

## 能不能叠层(写了 stack 的持续伤害): >= 2 = 最多 stack 层, 0 = 不限
func stacks() -> bool:
	return type == Type.DOT and stack != 1

## 这一种最多几层(0 = 不限)
func stack_cap() -> int:
	return maxi(stack, 0) if type == Type.DOT else 1

## 被魔法护盾挡着的那一下, 它带的这一种异常上不上得了: 控制类的、减属性 / 减防御的都上不了(魔法护盾下魔法伤害的控制效果、减益都无效), 持续伤害照常(见 Entity.try_ailment)
func warded_blocks() -> bool:
	return controls() or degrades()
