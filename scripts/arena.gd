@tool
class_name Arena
extends Node2D
## 场地节点: 地面范围 + Y 轴(纵深)分格配置 + 地面绘制。
## 直接放在关卡场景里, 所有参数都能在编辑器调整, 编辑器里也会实时画出分格。
##
## 坐标约定:
##   x       横向(屏幕 x)
##   y       纵深(屏幕 y, 越小越靠里)。整条 y 轴被均分为若干格, 只有处在同一格的实体才会互相命中。
##   height  离地高度(跳跃)。只影响精灵的显示位置与包围盒, 不改变实体所在的格。
##
## 本节点的 position = 地面区域左上角, size = (宽度, 纵深)。不要对它做旋转 / 缩放。

enum LaneMode { FIXED_COUNT, FIXED_HEIGHT }

## 地面尺寸: x = 宽度, y = 纵深
@export var size := Vector2(1152, 256):
	set(value):
		size = value.max(Vector2(1.0, 1.0))
		queue_redraw()

## 分格方式:
##   FIXED_COUNT    按固定格数: 把整条纵深均分为 lane_count 格
##   FIXED_HEIGHT   按固定格高: 每格 lane_height 像素, 格数由纵深自动算出(最后一格可能不足一格)
@export var lane_mode: LaneMode = LaneMode.FIXED_COUNT:
	set(value):
		lane_mode = value
		notify_property_list_changed()
		queue_redraw()

## 按固定格数划分时的格数
@export_range(1, 64) var lane_count := 8:
	set(value):
		lane_count = maxi(value, 1)
		queue_redraw()

## 按固定格高划分时每一格的纵深
@export_range(1.0, 512.0, 1.0, "suffix:px") var lane_height := 32.0:
	set(value):
		lane_height = maxf(value, 1.0)
		queue_redraw()

@export_group("Floor Tiles")
@export_range(8.0, 512.0, 1.0, "suffix:px") var tile_width := 64.0:
	set(value):
		tile_width = maxf(value, 8.0)
		queue_redraw()

@export_range(4.0, 256.0, 1.0, "suffix:px") var tile_height := 32.0:
	set(value):
		tile_height = maxf(value, 4.0)
		queue_redraw()

@export_group("Colors")
## 玩家所在格的高亮
@export var highlight_color := Color(1.0, 0.85, 0.3, 0.17)
@export var tile_color_a := Color("4a5060")
@export var tile_color_b := Color("525868")
@export var lane_line_color := Color(1, 1, 1, 0.16)
@export var label_color := Color(1, 1, 1, 0.7)

var _last_lane := -1

func _enter_tree() -> void:
	add_to_group("arena")

## 检查器里的附加条目:
##  - 只读的"当前生效的格数 / 格高"(两种分格方式下都能直接看到实际生效的值)
##  - 尽力隐藏当前分格方式用不到的那个参数(值仍然会保存)
func _get_property_list() -> Array:
	var hidden := "lane_height" if lane_mode == LaneMode.FIXED_COUNT else "lane_count"
	return [
		{"name": "Effective Lanes", "type": TYPE_NIL, "usage": PROPERTY_USAGE_GROUP},
		{
			"name": "effective_lane_count",
			"type": TYPE_INT,
			"usage": PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY,
			"hint": PROPERTY_HINT_NONE,
			"hint_string": "Lane Count (effective)",
		},
		{
			"name": "effective_lane_height",
			"type": TYPE_FLOAT,
			"usage": PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY,
			"hint": PROPERTY_HINT_NONE,
			"hint_string": "Lane Height (effective), px",
		},
		{"name": hidden, "type": TYPE_NIL, "usage": PROPERTY_USAGE_STORAGE},
	]

func _get(property: StringName) -> Variant:
	match property:
		&"effective_lane_count":
			return get_lane_count()
		&"effective_lane_height":
			return get_lane_height()
	return null

func _ready() -> void:
	queue_redraw()

func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var player: Node2D = get_tree().get_first_node_in_group("player")
	if player == null or not is_instance_valid(player):
		return
	var lane := lane_of(player.global_position.y)
	if lane != _last_lane:
		_last_lane = lane
		queue_redraw()

# ---------------------------------------------------------------- 范围与分格
## 世界坐标下的地面区域
func ground_rect() -> Rect2:
	return Rect2(global_position, size)

func get_lane_height() -> float:
	if lane_mode == LaneMode.FIXED_HEIGHT:
		return lane_height
	return size.y / lane_count

func get_lane_count() -> int:
	if lane_mode == LaneMode.FIXED_HEIGHT:
		return ceili(size.y / lane_height)
	return lane_count

func lane_of(y: float) -> int:
	return clampi(int(floorf((y - global_position.y) / get_lane_height())), 0, get_lane_count() - 1)

func lane_top(lane: int) -> float:
	return global_position.y + lane * get_lane_height()

func lane_bottom(lane: int) -> float:
	return minf(lane_top(lane) + get_lane_height(), ground_rect().end.y)

## 世界坐标下某一格覆盖的区域
func lane_rect(lane: int) -> Rect2:
	return Rect2(global_position.x, lane_top(lane), size.x, lane_bottom(lane) - lane_top(lane))

func clamp_depth(y: float) -> float:
	return clampf(y, global_position.y, ground_rect().end.y - 0.01)

## 核心规则: 两个实体的脚底处在同一个 y 轴格内, 才会进行碰撞检测。
func same_lane(a: Node2D, b: Node2D) -> bool:
	return lane_of(a.global_position.y) == lane_of(b.global_position.y)

## 给 HUD 用的描述
func describe_lanes() -> String:
	var mode := "by count" if lane_mode == LaneMode.FIXED_COUNT else "by size"
	return "%d lanes x %.0fpx (%s)" % [get_lane_count(), get_lane_height(), mode]

# ---------------------------------------------------------------- 绘制
func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var font := ThemeDB.fallback_font
	var in_editor := Engine.is_editor_hint()

	# 后墙(渐变) + 墙裙
	if not in_editor:
		var vp := get_viewport_rect().size
		_gradient_rect(Rect2(-global_position.x, -global_position.y, vp.x, global_position.y), Color("2b3040"), Color("171922"))
		_wall_diamonds()
		draw_rect(Rect2(-global_position.x, -26, vp.x, 26), Color("1f222d"))
		draw_line(Vector2(-global_position.x, -26), Vector2(-global_position.x + vp.x, -26), Color(1, 1, 1, 0.08), 1.0)

	# 地面: 菱形砖(2:1, 斜 45° 观感)。先铺底色, 只画完整落在区域内的砖,
	# 所以 size 不是砖尺寸整数倍时, 边缘会留一圈底色而不会越界。
	draw_rect(r, tile_color_a)
	var half_h := tile_height * 0.5
	var rows := int(floorf(r.size.y / half_h))
	var cols := int(floorf(r.size.x / tile_width))
	for row in rows:
		var cy := r.position.y + half_h + row * half_h
		if row % 2 == 0:
			for col in cols:
				_diamond(Vector2(r.position.x + tile_width * 0.5 + col * tile_width, cy), _tile_color(row, col))
		else:
			# 错开半块的行: 两端各补一个半块砖
			var edge := PackedVector2Array([Vector2(r.position.x, cy - half_h), Vector2(r.position.x + tile_width * 0.5, cy), Vector2(r.position.x, cy + half_h)])
			draw_polygon(edge, PackedColorArray([_tile_color(row, -1)]))
			for col in range(1, cols):
				_diamond(Vector2(r.position.x + col * tile_width, cy), _tile_color(row, col))
			edge = PackedVector2Array([Vector2(r.end.x - tile_width * 0.5, cy), Vector2(r.end.x, cy - half_h), Vector2(r.end.x, cy + half_h)])
			draw_polygon(edge, PackedColorArray([_tile_color(row, cols)]))

	# 纵深分格: 隔格加深 + 分隔线 + 格号
	var count := get_lane_count()
	for lane in count:
		var lr := lane_rect(lane)
		lr.position -= global_position
		if lane % 2 == 1:
			draw_rect(lr, Color(0, 0, 0, 0.12))
		draw_line(lr.position, Vector2(lr.end.x, lr.position.y), lane_line_color, 1.0)
		var label := "Y%d" % lane
		draw_string(font, Vector2(-34, lr.position.y + lr.size.y * 0.5 + 6), label, HORIZONTAL_ALIGNMENT_CENTER, 28, 15, label_color)
		draw_string(font, Vector2(r.end.x + 6, lr.position.y + lr.size.y * 0.5 + 6), label, HORIZONTAL_ALIGNMENT_CENTER, 28, 15, label_color)
	draw_line(Vector2(r.position.x, r.end.y), r.end, lane_line_color, 1.0)
	if in_editor:
		draw_rect(r, Color(1.0, 0.85, 0.3, 0.8), false, 2.0)

	# 玩家所在格高亮
	if not in_editor and _last_lane >= 0:
		var hl := lane_rect(_last_lane)
		hl.position -= global_position
		draw_rect(hl, highlight_color)

	if not in_editor:
		# 墙脚线 + 地台前立面
		draw_line(r.position, Vector2(r.end.x, r.position.y), Color(1, 1, 1, 0.28), 2.0)
		_gradient_rect(Rect2(r.position.x, r.end.y, r.size.x, 64), Color("12141b"), Color("0b0c11"))
		draw_line(Vector2(r.position.x, r.end.y), r.end, Color(1, 0.85, 0.3, 0.35), 2.0)

func _diamond(center: Vector2, color: Color) -> void:
	var hw := tile_width * 0.5
	var hh := tile_height * 0.5
	draw_polygon(PackedVector2Array([
		center + Vector2(-hw, 0), center + Vector2(0, -hh), center + Vector2(hw, 0), center + Vector2(0, hh),
	]), PackedColorArray([color]))

func _tile_color(row: int, col: int) -> Color:
	return tile_color_a if (row + col) % 2 == 0 else tile_color_b

## 后墙上的大块 45° 斜格装饰
func _wall_diamonds() -> void:
	var vp := get_viewport_rect().size
	var w := 256.0
	var h := 128.0
	var row := 0
	var cy := -26.0 - h * 0.5
	while cy > -h:
		var offset := 0.0 if row % 2 == 0 else w * 0.5
		var cx := offset
		while cx < vp.x + w:
			var k := 1.0 - clampf((cy + global_position.y) / global_position.y, 0.0, 1.0)
			var c := Color(1, 1, 1, 0.025 + 0.02 * k)
			draw_line(Vector2(cx - w * 0.5 - global_position.x, cy), Vector2(cx - global_position.x, cy - h * 0.5), c, 1.0)
			draw_line(Vector2(cx - global_position.x, cy - h * 0.5), Vector2(cx + w * 0.5 - global_position.x, cy), c, 1.0)
			cx += w
		cy -= h * 0.5
		row += 1

func _gradient_rect(r: Rect2, top: Color, bottom: Color) -> void:
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), PackedColorArray([top, top, bottom, bottom]))
