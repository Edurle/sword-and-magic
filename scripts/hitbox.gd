class_name Hitbox
extends RefCounted
## 一次攻击的判定框运行时实例, 挂在放出去的东西身上(Hitbox.carrier: Strike 近身判定 / Projectile 飞行物 / Field 持续区域, 见 Hazard),
## 活多久由那个东西管; 攻击者还是放出它的实体(Hitbox.attacker)。
## 直接拿它算伤害 / 结算一下的(Entity.take_hit、BattleSpace._resolve)不用挂东西: carrier 就是攻击者自己, 判定框跟着它

var attacker: Entity
var def: AttackDef
## 判定框挂在谁身上(它的位置 / 朝向 / 离地高度): 默认就是攻击者自己, 放出去的东西是它们自己(近身判定放出去之后不动)
var carrier: Node2D
## true = 持续区域的判定: 脚底落在椭圆里的目标都算(不看同不同格), world_rect 是椭圆的外接矩形
var area := false
## true = 结算一次就撤掉(持续区域每个节拍换一个新的: 新进来的目标到下一个节拍才挨打)
var once := false
## 已经命中过的实体 -> true(同一个判定框对同一目标只命中一次)
var victims: Dictionary = {}
## 这些目标挨的是暴击(实体 -> true): 命中之后掷的, 听 hit_landed / hit_taken 的人用 is_crit 查
var crits: Dictionary = {}
## 调试用: 已经标记过"异格穿透"的实体
var lane_miss_noted: Dictionary = {}

func _init(owner_entity: Entity, attack: AttackDef, p_carrier: Node2D = null) -> void:
	attacker = owner_entity
	def = attack
	carrier = p_carrier if p_carrier != null else owner_entity

## 这个判定框打在 target 身上的是不是暴击(还没打中过 = 不是)
func is_crit(target: Entity) -> bool:
	return crits.has(target)

## 这一下攻击的伤害: AttackDef.damage 是 100 攻击力时的数值, 按攻击者的攻击力放大(魔法伤害按魔法攻击力), 再乘攻击者的伤害倍率
## (Entity.damage_scale: 人物的特殊能力条按档位给的, 按打中那一刻的温度算; 怪物是 1)。目标的防御不在这里算(见 Entity.damage_taken)。
## 飞行物 / 持续区域的攻击者也是施放的那个人
func damage() -> int:
	var power := attacker.magic_power if def.magic else attacker.attack_power
	return roundi(def.damage * power / 100.0 * attacker.damage_scale(def))

## 世界坐标判定框。def.box 的坐标: 原点 = 挂着它的那个的脚底, x 向前, y 向上(离地高度)。
## 持续区域(area)是椭圆的外接矩形: 只给调试绘制和飘字定位置用, 命不命中看 in_area
func world_rect() -> Rect2:
	if area:
		return Rect2(carrier.global_position - def.radius, def.radius * 2.0)
	var b := def.box
	var base_y := carrier.global_position.y
	if def.follow_height:
		base_y -= carrier.height
	var left: float
	if carrier.facing > 0:
		left = carrier.global_position.x + b.position.x
	else:
		left = carrier.global_position.x - b.position.x - b.size.x
	var top := base_y - b.position.y - b.size.y
	return Rect2(left, top, b.size.x, b.size.y)

## 持续区域的判定: 脚底(ground_position)在不在椭圆里
func in_area(ground_position: Vector2) -> bool:
	var d := (ground_position - carrier.global_position) / def.radius
	return d.x * d.x + d.y * d.y <= 1.0
