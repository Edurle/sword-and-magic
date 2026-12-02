extends Node2D
## 演示场景入口: 连接各系统, 处理重生、调试开关和命中特效。
## Arena(场地 + 分格配置)、Obstacle(地形) 都是场景里的节点, 不需要在这里注册。

@onready var battle: BattleSpace = $Battle
@onready var world: Node2D = $World
@onready var fx_layer: Node2D = $FX
@onready var player: Player = $World/Player
@onready var overlay: Node2D = $DebugOverlay
@onready var hud: CanvasLayer = $HUD
@onready var arena: Arena = $Arena

## {node, scene, pos}
var _spawn_points: Array[Dictionary] = []

func _ready() -> void:
	randomize()
	battle.fx_layer = fx_layer
	battle.hit_landed.connect(_on_hit_landed)
	for node in world.get_children():
		if node is Entity:
			_register_entity(node)
	overlay.battle = battle
	hud.battle = battle
	hud.player = player

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_debug"):
		battle.debug_draw = not battle.debug_draw
	elif event.is_action_pressed("reset"):
		get_tree().reload_current_scene()

## 记录出生点并连接信号。spawn 是它原来的出生点记录: 重生出来的实体沿用那一条, 不会再多记一条。
func _register_entity(entity: Entity, spawn: Dictionary = {}) -> void:
	if spawn.is_empty():
		spawn = {"node": entity, "scene": entity.scene_file_path, "pos": entity.global_position}
		_spawn_points.append(spawn)
	spawn["node"] = entity
	# died 信号本身带着 entity 参数, 回调直接从参数取, 不要再 bind 一遍(否则参数个数对不上, 回调不会被执行)
	entity.died.connect(_on_entity_died)
	entity.attack_active.connect(_on_attack_active)

func _on_entity_died(entity: Entity) -> void:
	var spawn := _find_spawn(entity)
	if entity is Player:
		await get_tree().create_timer(1.6).timeout
		if is_instance_valid(entity):
			entity.reset(spawn["pos"] if not spawn.is_empty() else arena.global_position + arena.size * 0.5)
		return
	# 怪物: 2 秒后在出生点重新出现
	await get_tree().create_timer(2.0).timeout
	if spawn.is_empty():
		return
	var instance: Entity = load(spawn["scene"]).instantiate()
	instance.position = spawn["pos"]
	world.add_child(instance)
	_register_entity(instance, spawn)

func _find_spawn(entity: Entity) -> Dictionary:
	for spawn in _spawn_points:
		if spawn["node"] == entity:
			return spawn
	return {}

func _on_attack_active(entity: Entity, _hitbox: Hitbox) -> void:
	if entity is Player:
		var fx := SlashFx.new()
		fx.facing = entity.facing
		fx.position = entity.global_position + Vector2(0, -entity.height)
		fx_layer.add_child(fx)

func _on_hit_landed(attacker: Entity, target: Entity, hitbox: Hitbox) -> void:
	var overlap := hitbox.world_rect().intersection(target.bounds)
	var pos := overlap.get_center() + Vector2(0, -18)
	if attacker is Player:
		FloatingText.spawn(fx_layer, pos, "-%d" % hitbox.def.damage, Color("ffd96a"), 20)
	else:
		FloatingText.spawn(fx_layer, pos, "-%d" % hitbox.def.damage, Color("ff6b6b"), 20)
	FloatingText.spawn(fx_layer, pos + Vector2(0, 20), "L%d" % arena.lane_of(target.global_position.y), Color(0.8, 0.9, 1.0, 0.8), 12)
