class_name AttackDef
extends Resource
## 一段攻击判定的数据。现在由配置生成(技能的判定段和人物的基本攻击见 SkillDB, 怪物的攻击见 MonsterDB);
## 以后可以改成由动画帧数据或 Spine 事件驱动。
##
## 一次攻击可以有好几段判定(多段技能): 第一段带着动画 / 时长, 后面几段放在 segments 里,
## 由 Entity.start_attack 按时间依次生效; 普通攻击和怪物的攻击只有一段(segments 是空的)。

@export var anim := "attack"
## 整个攻击动作的时长(秒)
@export var duration := 0.4
## 这一段判定生效的时间窗口(秒, 从攻击开始算)
@export var active_from := 0.1
@export var active_to := 0.2
## 判定框, 相对脚底原点: position.x = 向前距离, position.y = 离地高度(向上为正), size = (向前长度, 高度)
@export var box := Rect2(8, 16, 72, 88)
## 跳跃时判定框是否跟随身体高度(空中攻击为 true, 地面冲击类为 false)
@export var follow_height := true
## 这一段的伤害: 100 攻击力时的数值(见 Hitbox.damage)
@export var damage := 10
## 这一段是不是魔法伤害: 伤害按攻击者的魔法攻击力放大, 目标按魔法防御力减免(见 Hitbox.damage / Entity.damage_taken)
@export var magic := false
@export var knockback := 240.0
## > 0 时把目标击飞到空中
@export var launch := 0.0
## 这一下把目标放倒多久(秒, 见 down_time): 0 = 没写。写了 launch(击飞)又没写 down 的, 落地之后按 DEFAULT_DOWN 倒地
@export var down := 0.0
@export var hitstop := 0.05
## 目标受击硬直时间
@export var stun := 0.25
## 判定生效期间的前冲速度
@export var lunge := 0.0
## 出这一下的时候是不是霸体(配置里的 armor): 打到一半挨打不丢动作、不硬直、不击退(见 Entity.has_super_armor / take_hit)。
## 技能的每一段都带着, 怪物的攻击也可以带
@export var super_armor := false
## 基本攻击连击: 这一段开始后最早什么时候可以接下一段(秒, >= active_to)。只对地面连击的段有意义, 技能和怪物的攻击不用它
@export var cancel_from := 0.0
## 后面几段判定(多段技能)。每一段只看它自己的 active_from / active_to / box / damage ..., 动画和时长沿用第一段的。
## 故意不写成 Array[AttackDef]: 脚本里拿"自己这个类型的数组"当默认值, 脚本和这个数组就互相引用了, 4.7 退出时会报泄漏(4.3 不报)
@export var segments: Array = []
## 这一段来自哪个技能("" = 普通攻击 / 怪物的攻击)
@export var skill := ""
## 挥砍特效的颜色和大小(见 SlashFx)
@export var fx_color := Color(1.0, 0.97, 0.85)
@export var fx_size := 1.0
## 这份动作数据的时间轴按它压缩过(> 1 = 更快), 动画也按它播(Entity._enter_state): 人物的动作按攻速 / 施放速度算,
## 时长、判定的起止都除以了它, 前冲速度乘了它(冲的距离不变)。怪物表里的攻击和没按速度算过的是 1
@export var speed := 1.0

## 被挑飞(launch > 0)、又没写 down 的一下: 目标落地之后倒地这么久(秒)。被挑飞的总要落地躺一会儿(和 DNF 一样)
const DEFAULT_DOWN := 0.8

## 这一下让目标倒地多久(秒): 0 = 不倒地。写了 down 用它; 没写、但是击飞的按 DEFAULT_DOWN(落地之后才倒, 见 Entity.take_hit)
func down_time() -> float:
	if down > 0.0:
		return down
	return DEFAULT_DOWN if launch > 0.0 else 0.0

static func make(props: Dictionary) -> AttackDef:
	var def := AttackDef.new()
	for key in props:
		def.set(key, props[key])
	return def
