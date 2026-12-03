class_name Hitbox
extends RefCounted
## 一次攻击的判定框运行时实例, 由 Entity 在攻击的生效窗口内创建、窗口结束后移除。

var attacker: Entity
var def: AttackDef
## 已经命中过的实体 -> true(同一个判定框对同一目标只命中一次)
var victims: Dictionary = {}
## 这些目标挨的是暴击(实体 -> true): 命中之后掷的, 听 hit_landed / hit_taken 的人用 is_crit 查
var crits: Dictionary = {}
## 调试用: 已经标记过"异格穿透"的实体
var lane_miss_noted: Dictionary = {}

func _init(owner_entity: Entity, attack: AttackDef) -> void:
	attacker = owner_entity
	def = attack

## 这个判定框打在 target 身上的是不是暴击(还没打中过 = 不是)
func is_crit(target: Entity) -> bool:
	return crits.has(target)

## 这一下攻击的伤害: AttackDef.damage 是 100 攻击力时的数值, 按攻击者的攻击力放大(魔法伤害按魔法攻击力)。
## 目标的防御不在这里算(见 Entity.damage_taken)
func damage() -> int:
	var power := attacker.magic_power if def.magic else attacker.attack_power
	return roundi(def.damage * power / 100.0)

## 世界坐标判定框。def.box 的坐标: 原点 = 脚底, x 向前, y 向上(离地高度)。
func world_rect() -> Rect2:
	var b := def.box
	var base_y := attacker.global_position.y
	if def.follow_height:
		base_y -= attacker.height
	var left: float
	if attacker.facing > 0:
		left = attacker.global_position.x + b.position.x
	else:
		left = attacker.global_position.x - b.position.x - b.size.x
	var top := base_y - b.position.y - b.size.y
	return Rect2(left, top, b.size.x, b.size.y)
