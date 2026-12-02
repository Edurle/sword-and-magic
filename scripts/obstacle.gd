@tool
class_name Obstacle
extends Node2D
## 地形障碍: 在地面平面上占据一块矩形区域(宽 × 纵深), 实体脚底的占地区域不能进入。
## 人物 / 怪物之间不卡位, 只有地形会卡位。
##
## 本节点的 position = 占地区域的左上角, size = (宽度, 纵深)。
## 和实体放在同一个开启 Y 排序的容器里, 就能按纵深正确地遮挡 / 被遮挡。

@export var size := Vector2(96, 40):
	set(value):
		size = value.max(Vector2(2.0, 2.0))
		queue_redraw()

## 方块在屏幕上的视觉高度, 只影响绘制
@export_range(8.0, 400.0, 1.0, "suffix:px") var block_height := 48.0:
	set(value):
		block_height = maxf(value, 8.0)
		queue_redraw()

@export_group("Colors")
@export var top_color := Color("707789")
@export var front_color := Color("414656")
@export var edge_color := Color("1c1f29")

var _battle: BattleSpace = null

## 登记到碰撞管理器, 离开场景树时注销(列表里不会留下已释放的节点, 见 BattleSpace)
func _enter_tree() -> void:
	# 运行时生成的障碍: 这时 BattleSpace 已经在场景树里
	_battle = get_tree().get_first_node_in_group("battle_space") as BattleSpace
	if _battle != null:
		_battle.register_obstacle(self)

## 场景文件里排在 BattleSpace 前面的障碍: 进场景树时还找不到它, 整棵树就绪后再找一次
func _ready() -> void:
	if _battle == null:
		_battle = get_tree().get_first_node_in_group("battle_space") as BattleSpace
		if _battle != null:
			_battle.register_obstacle(self)

func _exit_tree() -> void:
	if _battle != null and is_instance_valid(_battle):
		_battle.unregister_obstacle(self)

## 世界坐标下的占地区域
func footprint() -> Rect2:
	return Rect2(global_position, size)

func _draw() -> void:
	var top := Rect2(Vector2(0.0, -block_height), size)
	var front := Rect2(Vector2(0.0, size.y - block_height), Vector2(size.x, block_height))

	# 前立面: 上浅下深 + 交错砖缝
	var light := front_color.lightened(0.10)
	var dark := front_color.darkened(0.18)
	draw_polygon(PackedVector2Array([front.position, Vector2(front.end.x, front.position.y), front.end, Vector2(front.position.x, front.end.y)]), PackedColorArray([light, light, dark, dark]))
	var rows := maxi(1, int(block_height / 16.0))
	for i in rows:
		var y0 := front.position.y + front.size.y * i / rows
		var y1 := front.position.y + front.size.y * (i + 1) / rows
		if i > 0:
			draw_line(Vector2(0.0, y0), Vector2(size.x, y0), Color(0, 0, 0, 0.18), 1.0)
		var x := 0.0 if i % 2 == 0 else 16.0
		while x < size.x:
			draw_line(Vector2(x, y0), Vector2(x, y1), Color(0, 0, 0, 0.14), 1.0)
			x += 32.0

	# 顶面
	draw_rect(top, top_color)
	draw_rect(top.grow(-3), top_color.lightened(0.08))
	draw_rect(top, edge_color, false, 2.0)
	draw_rect(front, edge_color, false, 2.0)
