class_name Hitbox
extends RefCounted
## 一次攻击的判定框运行时实例, 挂在放出去的东西身上(Hitbox.carrier: Strike 近身判定 / Projectile 飞行物 / Field 持续区域, 见 Hazard),
## 活多久由那个东西管; 攻击者还是放出它的实体(Hitbox.attacker)。
## 直接拿它算伤害 / 结算一下的(Entity.take_hit、BattleSpace._resolve)不用挂东西: carrier 就是攻击者自己, 判定框跟着它
##
## 打不打得着一个目标(reaches, 任务 64): 两件事都成了才算——
##   1. 这一段在地上的范围(ground, HitArea)和目标的受击圆(圆心 = 脚底, 半径 hurt_radius)重合: 管横向够不够得到、纵深上对不对得着
##   2. 判定的高度范围(height_band)和目标身体的高度范围(Entity.body_band)重合: 管跳起来躲不躲得开低处的攻击、飞行物够不够得着矮的怪。
##      高度各算各的脚底; 持续区域是地上的, 不看高度
## 老规则是"脚底在同一个纵深格里 + 判定框和精灵的包围盒相交", 第 1 条就是它的精确版(格子换成按距离算)

## 这次判定实际触发连招的目标。穿透后排时不能沿用前一名目标的结果。
var finishes: Dictionary = {}
## 主动攻击共享的出手记录和本段逐目标的破绽结算。
var action: Dictionary = {}
var counters: Dictionary = {}
var attacker: Entity
var def: AttackDef
## 判定框挂在谁身上(它的位置 / 朝向 / 离地高度): 默认就是攻击者自己, 放出去的东西是它们自己(近身判定放出去之后不动)
var carrier: Node2D
## true = 持续区域的判定: 地上的范围(它自己的椭圆)碰到谁的受击圆谁挨打, 不看高度; world_rect 是椭圆的外接矩形
var area := false
## true = 结算一轮就撤掉(持续区域每个节拍换一个新的): 这一轮里够得着的目标挨个都结算, 然后撤; 没人 / 全 Miss 的时候留着, 打中了人才撤
## (BattleSpace._resolve)。所以上一拍没人挨打的话, 走进来的当场就挨这一下, 不用等下一个节拍
var once := false
## 已经命中过的实体 -> true(同一个判定框对同一目标只命中一次)
var victims: Dictionary = {}
## 真正命中的人数，不包含未命中和可破坏物。职业普攻按首个命中回复，贯穿箭据此衰减。
var landed_count := 0
## 同一段穿透 / 横扫只响一次，盾完全吸收不占用它。
var impact_sent := false
## 凝神只给首次实际打中无盾敌人的判定。
var aim_paid := false
## 这些目标挨的是暴击(实体 -> true): 命中之后掷的, 听 hit_landed / hit_taken 的人用 is_crit 查
var crits: Dictionary = {}
## 调试用: 已经标记过"纵深上没碰到"的实体
var depth_miss_noted: Dictionary = {}

func _init(owner_entity: Entity, attack: AttackDef, p_carrier: Node2D = null) -> void:
	attacker = owner_entity
	if attacker is Player and attacker.state == Entity.State.ATTACK and not attack.branch:
		action = attacker.counter.action
	def = attack
	carrier = p_carrier if p_carrier != null else owner_entity

## 这一段在地上的范围(HitArea, 见 AttackDef.ground_area): 配置里写了 area 用它, 没写按 box 和默认的纵深拼; 持续区域 = 它的椭圆。
## 摆在 carrier 的脚底上、按它的朝向镜像(见 reaches_at)。这个判定框活着的时候它不变, 所以第一次问到的时候取一次留着(没写的那块每取一次现拼一块)
var _ground: HitArea = null
var ground: HitArea:
	get:
		if _ground == null:
			_ground = def.ground_area()
		return _ground

## 这个判定框打在 target 身上的是不是暴击(还没打中过 = 不是)
func is_crit(target: Entity) -> bool:
	return crits.has(target)

## 这一下带的属性(任务 82): 这一段自己的(AttackDef.elements)+ 出招的人的属性攻击(Entity.attack_elements), 去重、按属性的次序(火 / 冰 / 光 / 暗)。
## 无属性的攻击是空的; 伤害按哪一种算属强见 best_element_on, 属性自带的附加效果几种都掷(BattleSpace._resolve)
func elements() -> Array[AttackDef.Element]:
	var out: Array[AttackDef.Element] = []
	AttackDef.add_elements(out, def.elements)
	if not def.returned:
		AttackDef.add_elements(out, attacker.attack_elements)
	out.sort()
	return out

## 这一下按哪一种属性算属强(任务 82): 带几种属性的取"攻方的属强 - target 对这一种属性的属抗"差值最高的那一种——DNF 的多属性攻击吃最高的属强,
## 属抗也算在里面(对攻方最有利的那一种); 一样高按属性的次序(火 / 冰 / 光 / 暗, 同 DNF 一样默认火)。无属性的 = NONE(Entity.damage_taken 乘的就是它)
func best_element_on(target: Entity) -> AttackDef.Element:
	var best := AttackDef.Element.NONE
	var top := -INF
	for e in elements():
		var gap := attacker.element_stat(e) - target.element_stat(e, true)
		if gap > top:
			top = gap
			best = e
	return best

## 这一下打在 target 身上算不算背击(任务 78): 判定框挂着的那个(carrier: 放出去的近身判定 / 飞行物 / 持续区域; 直接拿来算伤害的时候就是攻击者自己)的朝向
## 和 target 的朝向相同——target 背对着攻击来的方向。只看朝向, 不看站在哪一边
func is_back_attack(target: Entity) -> bool:
	return carrier.facing == target.facing

## 背击的乘数: 是背击的话 1 + (character.json 的 combat.bonus.back + 这一段自己写的 back) / 100, 不是的话 1(Entity.damage_taken 乘在属强的后面、暴击的前面)
func back_mult(target: Entity) -> float:
	if not is_back_attack(target):
		return 1.0
	return 1.0 + (CharacterDB.back_bonus() + def.back) / 100.0

## 浮空的乘数: target 在空中(被挑飞 / 跳起来的, 见 Entity.is_airborne; 倒地躺着的算在地上)的话 1 + (combat.bonus.aerial + 这一段的 aerial) / 100, 不在的话 1
func aerial_mult(target: Entity) -> float:
	if not target.is_airborne():
		return 1.0
	return 1.0 + (CharacterDB.aerial_bonus() + def.aerial) / 100.0

## 这一下攻击的伤害: AttackDef.damage 是 100 攻击力时的数值, 按攻击者的攻击力放大(魔法伤害按魔法攻击力), 再乘攻击者的伤害倍率
## (Entity.damage_scale: 人物的特殊能力条按档位给的, 按打中那一刻的温度算; 怪物是 1)。目标的防御不在这里算(见 Entity.damage_taken)。
## 飞行物 / 持续区域的攻击者也是施放的那个人
func _follow_scale() -> float:
	return def.next_damage / 100.0 if landed_count > 1 else 1.0

func damage() -> int:
	var power := attacker.magic_power if def.magic else attacker.attack_power
	return roundi(def.damage * power / 100.0 * attacker.damage_scale(def) * _follow_scale())

## damage() 里出自攻击者"无视防御的攻击"(Entity.ignore_attack / ignore_magic, 任务 84)的那一段: 同一个式子, 只把攻击力换成无视防御的那一部分; 不超过 damage()。
## 打在目标身上的时候这一段不乘防御的减伤(见 Entity.damage_taken)。攻方没有无视防御的攻击是 0
func ignore_damage() -> int:
	var ignore := attacker.ignore_magic if def.magic else attacker.ignore_attack
	return mini(damage(), roundi(def.damage * ignore / 100.0 * attacker.damage_scale(def) * _follow_scale())) if ignore > 0 else 0

## 世界坐标判定框(def.box 的坐标: 原点 = 挂着它的那个的脚底, x 向前, y 向上(离地高度))——横向的范围和高度那一块, 画在挂它的人那一行纵深上。
## 只给调试绘制和定飘字的位置用(见 hit_point); 命不命中看 reaches。持续区域(area)是椭圆的外接矩形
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

## 判定的高度范围(相对挂着它的那个东西的脚底, 向上为正): box 的 [离地高度, 离地高度 + 高度]; 跟着身体高度走的(follow_height)再加上它离地多高。
## 目标身体的高度范围(Entity.body_band / Breakable.body_band)和它重合才打得着(见 reaches)
func height_band() -> Vector2:
	var base: float = carrier.height if def.follow_height else 0.0
	return Vector2(base + def.box.position.y, base + def.box.position.y + def.box.size.y)

## 高度够不够得着一段身体的高度范围 band(相对它自己的脚底): 两段有重合就算
func overlaps_height(band: Vector2) -> bool:
	if area:
		return true   # 持续区域在地上, 不看高度
	var mine := height_band()
	return mine.x <= band.y and mine.y >= band.x

## 够不够得着一个受击圆: 圆心在 foot、半径 radius(世界坐标), 身体的高度范围是 band(相对它自己的脚底)。
## 地上的范围(ground)要先碰到圆; 别的高度范围还要重合(见文件头)。打不打得着的规则只有这一处, 结算(BattleSpace._resolve / _resolve_breakable)走的也是它
func reaches_at(foot: Vector2, radius: float, band: Vector2) -> bool:
	return ground.meets_circle(carrier.global_position, carrier.facing, foot, radius) and overlaps_height(band)

## 打不打得着 target(见文件头)
func reaches(target: Entity) -> bool:
	return reaches_at(target.global_position, target.circle_radius(), target.body_band())

## 没够得着 target 是不是因为纵深(调试绘制的标记用, 见 BattleSpace._resolve): 横向和高度都够得着, 只是地上的范围没碰到它的受击圆。
## 斜着隔开的时候(横向、纵深都不够)也算纵深; 已经够得着了、持续区域的都是 false
func missed_in_depth(target: Entity) -> bool:
	if area or reaches(target):
		return false
	var span := ground.x_span(carrier.facing)
	var x := carrier.global_position.x
	var r := target.circle_radius()
	if x + span.x > target.global_position.x + r or x + span.y < target.global_position.x - r:
		return false
	return overlaps_height(target.body_band())

## 打在 target 身上的那一点(世界坐标): 伤害数字和"没打中"的标记画在这儿。
## 横向取判定框和它包围盒重合那一段的中点, 高度也一样(不重合就是隔着的那一段的中点)——两个矩形相交的时候就是它们交集的中心。
## 高度各算各的脚底之后, 隔着一截纵深的两个矩形在屏幕上不一定相交(判定框画在出手的人那一行, 目标站在自己那一行)
func hit_point(target: Entity) -> Vector2:
	var r := world_rect()
	var b := target.bounds
	return Vector2(_mid(r.position.x, r.end.x, b.position.x, b.end.x), _mid(r.position.y, r.end.y, b.position.y, b.end.y))

## a 和 b 这两段合在一起的正中间: 重合的时候是重合那一部分的中点, 隔开的时候是隔着的那一段的中点(两种情况是同一个式子)
static func _mid(a0: float, a1: float, b0: float, b1: float) -> float:
	return (maxf(a0, b0) + minf(a1, b1)) * 0.5
