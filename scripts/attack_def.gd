class_name AttackDef
extends Resource
## 一次攻击的数据。现在在代码/场景里配置, 以后可以改成由动画帧数据或 Spine 事件驱动。

@export var anim := "attack"
## 整个攻击动作的时长(秒)
@export var duration := 0.4
## 判定框生效的时间窗口(秒, 从攻击开始算)
@export var active_from := 0.1
@export var active_to := 0.2
## 判定框, 相对脚底原点: position.x = 向前距离, position.y = 离地高度(向上为正), size = (向前长度, 高度)
@export var box := Rect2(8, 16, 72, 88)
## 跳跃时判定框是否跟随身体高度(空中攻击为 true, 地面冲击类为 false)
@export var follow_height := true
@export var damage := 10
@export var knockback := 240.0
## > 0 时把目标击飞到空中
@export var launch := 0.0
@export var hitstop := 0.05
## 目标受击硬直时间
@export var stun := 0.25
## 判定生效期间的前冲速度
@export var lunge := 0.0

static func make(props: Dictionary) -> AttackDef:
	var def := AttackDef.new()
	for key in props:
		def.set(key, props[key])
	return def
