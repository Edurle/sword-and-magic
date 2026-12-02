extends Node2D
## 演示场景入口: 连接各系统, 处理调试开关和特效。
## 游戏流程(城镇 -> 区域 -> 地牢)在 Game 节点里: 玩家、镜头和当前所在的地点都归它管。

@onready var battle: BattleSpace = $Battle
@onready var fx_layer: Node2D = $FX
@onready var overlay: Node2D = $DebugOverlay
@onready var hud: CanvasLayer = $HUD
@onready var game: Game = $Game

func _ready() -> void:
	randomize()
	battle.fx_layer = fx_layer
	battle.hit_landed.connect(_on_hit_landed)
	overlay.battle = battle
	overlay.game = game
	hud.battle = battle
	hud.bind_game(game)
	game.player.attack_active.connect(_on_attack_active)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_debug"):
		battle.debug_draw = not battle.debug_draw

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
