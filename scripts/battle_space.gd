class_name BattleSpace
extends Node
## 碰撞管理器: 汇总所有实体与地形, 执行碰撞规则。
## 没有使用 Godot 物理引擎, 规则全部在这里显式实现, 方便调试和以后扩展。
##
##   攻击命中: 同格 且 判定框与目标包围盒相交          (_resolve_hits); 死了 / 无敌的(起身期间)目标打不到
##   命中 / 暴击(和 DNF 一样): 碰到了还要掷命中率(100 + 攻方命中率 - 目标回避率 - 等级压制, 见 Entity.hit_chance), 没掷过就是 Miss:
##              什么都不发生, 发 hit_missed; 掷过了再掷暴击(物理 / 魔法分开, 见 Entity.crit_chance), 暴击的伤害 x 1.5 起
##   伤害: 判定框的伤害按攻击者的攻击力放大, 再按目标的防御力减免, 暴击再乘暴击伤害(Hitbox.damage / Entity.damage_taken)
##   地形卡位: 脚底占地区域不能进入障碍的占地区域     (Entity._move 通过 first_obstacle 查询)
##   人物 / 怪物之间不卡位; 异格的实体即使在屏幕上重叠, 攻击也不会命中。
##
## entities / obstacles 是登记表: 实体和障碍进入场景树时登记(Entity / Obstacle 自己调用), 离开场景树时注销。
## 不用每个物理帧重新扫分组: queue_free() 的节点要到下一帧物理步末尾才真正释放, 扫出来的快照会在这段时间里
## 留着已经释放的节点, 调试绘制和地形查询直接遍历列表就会出错(脱离编辑器运行时直接崩溃)。
## 登记表里永远只有活着的节点, 任何时刻都可以直接遍历。

## 打中了: damage = 目标实际掉的 HP(防御已经算进去); 这一下是不是暴击看 hitbox.is_crit(target)
signal hit_landed(attacker: Entity, target: Entity, hitbox: Hitbox, damage: int)
## 没打中(和 DNF 的 Miss 一样): 命中率没掷过, 目标什么都不掉, 只发这一个信号
signal hit_missed(attacker: Entity, target: Entity, hitbox: Hitbox)

@export var debug_draw := true

## 场景树里的全部实体 / 地形障碍
var entities: Array[Entity] = []
var obstacles: Array[Obstacle] = []
var fx_layer: Node2D = null
## 调试: "判定框碰到了却没有命中"的标记 {pos, ttl, text}: 异格穿透的画 "L2 != L4", 命中率没掷过的画 "MISS"
var lane_misses: Array[Dictionary] = []
var lane_miss_count := 0
var hits_dealt := 0
var hits_taken := 0
## 人物打空的次数 / 怪打人物落空的次数(人物躲开的)
var misses_dealt := 0
var misses_dodged := 0

## 在 _enter_tree 而不是 _ready 里加入分组: 所有实体的 _ready 都晚于整棵树的 enter_tree,
## 这样 Entity._ready() 里一定能通过 "battle_space" 分组找到这个节点
func _enter_tree() -> void:
	add_to_group("battle_space")

func _physics_process(_delta: float) -> void:
	_resolve_hits()

func _process(delta: float) -> void:
	for i in range(lane_misses.size() - 1, -1, -1):
		lane_misses[i]["ttl"] -= delta
		if lane_misses[i]["ttl"] <= 0.0:
			lane_misses.remove_at(i)

func register_entity(e: Entity) -> void:
	if not entities.has(e):
		entities.append(e)

func unregister_entity(e: Entity) -> void:
	entities.erase(e)

func register_obstacle(o: Obstacle) -> void:
	if not obstacles.has(o):
		obstacles.append(o)

func unregister_obstacle(o: Obstacle) -> void:
	obstacles.erase(o)

## 地形查询: 返回第一个占地区域与 rect 相交的障碍(没有则返回 null)
func first_obstacle(rect: Rect2) -> Obstacle:
	for obstacle in obstacles:
		if rect.intersects(obstacle.footprint()):
			return obstacle
	return null

## 掷一次"打不打得中"(命中率见 Entity.hit_chance)
func roll_hit(attacker: Entity, target: Entity) -> bool:
	return randf() * 100.0 < attacker.hit_chance(target)

## 攻击命中规则。地城里有多个房间, 分格用的是攻击者所在房间的 Arena。
func _resolve_hits() -> void:
	for attacker in entities:
		if attacker.hitboxes.is_empty():
			continue
		# 攻击者和目标必须处在同一个房间的场地里(不同房间的实体永远在 1280 像素以外, 不会相交)
		var arena := attacker.arena
		if arena == null:
			continue
		for hitbox: Hitbox in attacker.hitboxes:
			var rect := hitbox.world_rect()
			for target in entities:
				# 无敌(起身期间, 和 DNF 的起身无敌一样)和死了的一样: 攻击直接穿过, 这一下对它也不算"打过了"
				if target == attacker or target.team == attacker.team or target.is_dead() or target.is_invincible():
					continue
				if target.arena != arena:
					continue   # 不在同一个房间
				if not rect.intersects(target.bounds):
					continue
				if hitbox.victims.has(target):
					continue
				if not arena.same_lane(attacker, target):
					# 精灵在屏幕上被砍中了, 但不在同一格 -> 不命中
					if debug_draw and not hitbox.lane_miss_noted.has(target):
						hitbox.lane_miss_noted[target] = true
						lane_miss_count += 1
						var overlap := rect.intersection(target.bounds)
						lane_misses.append({
							"pos": overlap.get_center(),
							"ttl": 0.7,
							"text": "L%d != L%d" % [arena.lane_of(attacker.global_position.y), arena.lane_of(target.global_position.y)],
						})
					continue
				# 先记下"这个判定框对这个目标结算过了"再掷: 判定框生效好几帧, 同一个目标只掷一次(多段技能每段是新判定框, 各掷各的)
				hitbox.victims[target] = true
				# 命中判定(和 DNF 一样): 判定框碰到了还要掷命中率。没掷过就穿过去——不掉血、不顿帧、不发 hit_landed / hit_taken
				if not roll_hit(attacker, target):
					if attacker.team == Entity.Team.PLAYER:
						misses_dealt += 1
					else:
						misses_dodged += 1
					if debug_draw:
						lane_misses.append({"pos": hitbox.world_rect().intersection(target.bounds).get_center(), "ttl": 0.7, "text": "MISS"})
					hit_missed.emit(attacker, target, hitbox)
					continue
				if attacker.team == Entity.Team.PLAYER:
					hits_dealt += 1
				else:
					hits_taken += 1
				# 暴击: 物理伤害看攻方的物理暴击率, 魔法伤害看魔法暴击率。记在判定框上, 听 hit_landed / hit_taken 的人自己查
				var crit := randf() * 100.0 < attacker.crit_chance(hitbox)
				if crit:
					hitbox.crits[target] = true
				attacker.apply_hitstop(hitbox.def.hitstop)
				var damage := target.take_hit(attacker, hitbox, crit)
				hit_landed.emit(attacker, target, hitbox, damage)
