extends Node2D
## 演示场景入口: 连接各系统, 处理调试开关和特效。
## 游戏流程(城镇 -> 区域 -> 地牢)在 Game 节点里: 玩家、镜头和当前所在的地点都归它管。
## 物品栏 / 纸娃娃 / 快捷栏的界面在 ItemUI 节点里, 数据在玩家的 Inventory 里。

@onready var battle: BattleSpace = $Battle
@onready var fx_layer: Node2D = $FX
@onready var overlay: Node2D = $DebugOverlay
@onready var hud: CanvasLayer = $HUD
@onready var items: CanvasLayer = $ItemUI
@onready var game: Game = $Game

func _ready() -> void:
	randomize()
	battle.fx_layer = fx_layer
	battle.hit_landed.connect(_on_hit_landed)
	overlay.battle = battle
	overlay.game = game
	hud.battle = battle
	hud.bind_game(game)
	items.player = game.player
	game.player.attack_active.connect(_on_attack_active)
	game.player.item_used.connect(_on_item_used)
	game.player.item_picked.connect(_on_item_picked)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_debug"):
		battle.debug_draw = not battle.debug_draw

func _on_attack_active(entity: Entity, _hitbox: Hitbox) -> void:
	if entity is Player:
		var fx := SlashFx.new()
		fx.facing = entity.facing
		fx.position = entity.global_position + Vector2(0, -entity.height)
		fx_layer.add_child(fx)

func _on_hit_landed(attacker: Entity, target: Entity, hitbox: Hitbox, damage: int) -> void:
	var overlap := hitbox.world_rect().intersection(target.bounds)
	var pos := overlap.get_center() + Vector2(0, -18)
	if attacker is Player:
		FloatingText.spawn(fx_layer, pos, "-%d" % damage, Color("ffd96a"), 20)
	else:
		FloatingText.spawn(fx_layer, pos, "-%d" % damage, Color("ff6b6b"), 20)
	if target.arena != null:
		FloatingText.spawn(fx_layer, pos + Vector2(0, 20), "L%d" % target.arena.lane_of(target.global_position.y), Color(0.8, 0.9, 1.0, 0.8), 12)

## 用了一个消耗品: 头上报一下回了多少
func _on_item_used(_def: ItemDef, restored: int) -> void:
	var player := game.player
	FloatingText.spawn(fx_layer, player.global_position + Vector2(0, -110), "+%d HP" % restored, Color("7cf29a"), 20)

## 捡起了地上的东西: 稀有及以上在头上报物品名(和 DNF 一样, 普通的直接进包);
## 物品栏放不下、有剩下的留在地上时也提示一下
func _on_item_picked(def: ItemDef, _taken: int, left: int) -> void:
	var head := game.player.global_position + Vector2(0, -110)
	if left > 0:
		FloatingText.spawn(fx_layer, head, "Inventory full", UiKit.BAD, 18)
	if ItemDB.rarity_rank(def.rarity) >= ItemDB.RANK_RARE:
		var big := ItemDB.rarity_rank(def.rarity) >= ItemDB.RANK_EPIC
		if left > 0:
			head.y -= 28.0
		FloatingText.spawn(fx_layer, head, def.display_name, ItemDB.rarity_color(def.rarity), 22 if big else 18)
