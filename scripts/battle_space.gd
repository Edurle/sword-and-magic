class_name BattleSpace
extends Node
## 碰撞管理器: 汇总所有实体与地形, 执行碰撞规则。
## 没有使用 Godot 物理引擎, 规则全部在这里显式实现, 方便调试和以后扩展。
##
##   攻击命中: 同格 且 判定框与目标包围盒相交          (_resolve_hits); 死了 / 无敌的(起身期间)目标打不到
##   伤害: 判定框的伤害按攻击者的攻击力放大, 再按目标的防御力减免(Hitbox.damage / Entity.damage_taken)
##   地形卡位: 脚底占地区域不能进入障碍的占地区域     (Entity._move 通过 first_obstacle 查询)
##   人物 / 怪物之间不卡位; 异格的实体即使在屏幕上重叠, 攻击也不会命中。
##
## entities / obstacles 是登记表: 实体和障碍进入场景树时登记(Entity / Obstacle 自己调用), 离开场景树时注销。
## 不用每个物理帧重新扫分组: queue_free() 的节点要到下一帧物理步末尾才真正释放, 扫出来的快照会在这段时间里
## 留着已经释放的节点, 调试绘制和地形查询直接遍历列表就会出错(脱离编辑器运行时直接崩溃)。
## 登记表里永远只有活着的节点, 任何时刻都可以直接遍历。

## 打中了: damage = 目标实际掉的 HP(防御已经算进去)
signal hit_landed(attacker: Entity, target: Entity, hitbox: Hitbox, damage: int)

@export var debug_draw := true

## 场景树里的全部实体 / 地形障碍
var entities: Array[Entity] = []
var obstacles: Array[Obstacle] = []
var fx_layer: Node2D = null
## 调试: "判定框穿过了异格实体的精灵但没有命中"的标记 {pos, ttl, text}
var lane_misses: Array[Dictionary] = []
var lane_miss_count := 0
var hits_dealt := 0
var hits_taken := 0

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
				hitbox.victims[target] = true
				if attacker.team == Entity.Team.PLAYER:
					hits_dealt += 1
				else:
					hits_taken += 1
				attacker.apply_hitstop(hitbox.def.hitstop)
				var damage := target.take_hit(attacker, hitbox)
				hit_landed.emit(attacker, target, hitbox, damage)
