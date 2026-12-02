extends Node2D
## 演示场景入口: 连接各系统, 处理调试开关、重开和特效。
## 房间的生成与切换在 Dungeon 节点里(Dungeon 下的 Player 会被挪进当前房间的 World)。

@onready var battle: BattleSpace = $Battle
@onready var fx_layer: Node2D = $FX
@onready var overlay: Node2D = $DebugOverlay
@onready var hud: CanvasLayer = $HUD
@onready var dungeon: Dungeon = $Dungeon

func _ready() -> void:
	randomize()
	battle.fx_layer = fx_layer
	battle.hit_landed.connect(_on_hit_landed)
	overlay.battle = battle
	hud.battle = battle
	hud.dungeon = dungeon
	hud.player = dungeon.player
	# died 信号本身带着 entity 参数, 回调直接从参数取, 不要再 bind 一遍
	dungeon.player.died.connect(_on_player_died)
	dungeon.player.attack_active.connect(_on_attack_active)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_debug"):
		battle.debug_draw = not battle.debug_draw
	elif event.is_action_pressed("reset"):
		get_tree().reload_current_scene()

func _on_player_died(player: Entity) -> void:
	# 1.6 秒后在进入这个房间时的位置复活
	await get_tree().create_timer(1.6).timeout
	if is_instance_valid(player):
		player.reset(dungeon.player_entry)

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
	if target.arena != null:
		FloatingText.spawn(fx_layer, pos + Vector2(0, 20), "L%d" % target.arena.lane_of(target.global_position.y), Color(0.8, 0.9, 1.0, 0.8), 12)
