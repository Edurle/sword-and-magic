class_name BattleSpace
extends Node
## 碰撞管理器: 汇总所有实体与地形, 执行碰撞规则。
## 没有使用 Godot 物理引擎, 规则全部在这里显式实现, 方便调试和以后扩展。
##
##   攻击命中: 同格 且 判定框与目标包围盒相交          (_resolve_hits)
##   地形卡位: 脚底占地区域不能进入障碍的占地区域     (Entity._move 通过 first_obstacle 查询)
##   人物 / 怪物之间不卡位; 异格的实体即使在屏幕上重叠, 攻击也不会命中。

signal hit_landed(attacker: Entity, target: Entity, hitbox: Hitbox)

@export var debug_draw := true

var entities: Array[Entity] = []
var obstacles: Array[Obstacle] = []
var arena: Arena = null
var fx_layer: Node2D = null
## 调试: "判定框穿过了异格实体的精灵但没有命中"的标记 {pos, ttl, text}
var lane_misses: Array[Dictionary] = []
var lane_miss_count := 0
var hits_dealt := 0
var hits_taken := 0

## 在 _enter_tree 而不是 _ready 里注册: 所有实体的 _ready 都晚于整棵树的 enter_tree,
## 这样 Entity._ready() 里一定能找到这个节点
func _enter_tree() -> void:
	add_to_group("battle_space")

func _ready() -> void:
	arena = get_tree().get_first_node_in_group("arena") as Arena

func _physics_process(_delta: float) -> void:
	gather()
	_resolve_hits()

func _process(delta: float) -> void:
	for i in range(lane_misses.size() - 1, -1, -1):
		lane_misses[i]["ttl"] -= delta
		if lane_misses[i]["ttl"] <= 0.0:
			lane_misses.remove_at(i)

func gather() -> void:
	entities.clear()
	obstacles.clear()
	for node in get_tree().get_nodes_in_group("entities"):
		if node is Entity:
			entities.append(node)
	for node in get_tree().get_nodes_in_group("obstacles"):
		if node is Obstacle:
			obstacles.append(node)

## 地形查询: 返回第一个占地区域与 rect 相交的障碍(没有则返回 null)
func first_obstacle(rect: Rect2) -> Obstacle:
	for obstacle in obstacles:
		if rect.intersects(obstacle.footprint()):
			return obstacle
	return null

func _resolve_hits() -> void:
	if arena == null:
		return
	for attacker in entities:
		if attacker.hitboxes.is_empty():
			continue
		for hitbox: Hitbox in attacker.hitboxes:
			var rect := hitbox.world_rect()
			for target in entities:
				if target == attacker or target.team == attacker.team or target.is_dead():
					continue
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
				target.take_hit(attacker, hitbox)
				hit_landed.emit(attacker, target, hitbox)
