@tool
class_name Arena
extends Node2D
## 场地节点: 地面范围 + Y 轴(纵深)分格配置 + 四个方向的门 + 绘制。
## 放在 Room 里使用, 所有参数都能在编辑器调整, 编辑器里也会实时画出分格和门。
##
## 坐标约定:
##   x       横向(屏幕 x)
##   y       纵深(屏幕 y, 越小越靠里)。整条 y 轴被均分为若干格, 只有处在同一格的实体才会互相命中。
##   height  离地高度(跳跃)。只影响精灵的显示位置与包围盒, 不改变实体所在的格。
##
## 本节点的 position = 地面区域左上角, size = (宽度, 纵深)。不要对它做旋转 / 缩放。
##
## 门: 四个方向各有一个门洞, 开在墙的正中, 宽 door_span。有门且没上锁时, 玩家可以走进门洞
## (脚底最多越过地面边缘 door_recess), 越过 door_trigger 之后由 Dungeon 切换到相邻的房间。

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

@export_group("Doors")
## 哪些方向有门(DungeonLayout.Dir: 0 = 左, 1 = 右, 2 = 上, 3 = 下)。
## 地城里由 Dungeon 按布局自动设置; 单独摆一块场地时也可以在这里手工填。
@export var doors: Array[int] = []:
	set(value):
		doors = value
		queue_redraw()

## true = 上锁(房间里还有怪物): 门洞画成红色栅栏, 玩家不能穿过
@export var doors_locked := false:
	set(value):
		doors_locked = value
		queue_redraw()

## 门洞宽度(沿墙方向)
@export_range(16.0, 256.0, 1.0, "suffix:px") var door_span := 64.0:
	set(value):
		door_span = maxf(value, 16.0)
		queue_redraw()

## 门洞向房间外凹进去的深度: 玩家的脚底最多可以越过地面边缘这么远。
## 要比触发线深, 玩家得真的走进门洞一段才会切换房间, 而不是贴着边缘擦过去就算。
@export_range(4.0, 160.0, 1.0, "suffix:px") var door_recess := 72.0:
	set(value):
		door_recess = maxf(value, 4.0)
		door_trigger = minf(door_trigger, door_recess - 2.0)
		queue_redraw()

## 脚底越过地面边缘超过这个距离, 就切换到相邻的房间
@export_range(2.0, 158.0, 1.0, "suffix:px") var door_trigger := 48.0:
	set(value):
		door_trigger = clampf(value, 2.0, door_recess - 2.0)
		queue_redraw()

## 从门进入房间后, 玩家站在离地面边缘多远的地方
@export_range(16.0, 200.0, 1.0, "suffix:px") var door_arrive_inset := 72.0

@export_subgroup("Colors")
@export var door_frame_color := Color("8b93a8")
@export var door_open_color := Color(0.35, 0.78, 1.0, 0.26)
@export var door_locked_color := Color(1.0, 0.3, 0.25, 0.42)
@export var door_arrow_color := Color(0.6, 0.9, 1.0, 0.9)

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

## 玩家所在的格会高亮。地城里有多个房间, 只高亮玩家所在那个房间的场地。
func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var player: Node2D = get_tree().get_first_node_in_group("player")
	if player == null or not is_instance_valid(player) or player.get("arena") != self:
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

## 核心规则: 两个实体的脚底处在同一个 y 轴格内, 才会进行碰撞检测。
func same_lane(a: Node2D, b: Node2D) -> bool:
	return lane_of(a.global_position.y) == lane_of(b.global_position.y)

## 给 HUD 用的描述
func describe_lanes() -> String:
	var mode := "by count" if lane_mode == LaneMode.FIXED_COUNT else "by size"
	return "%d lanes x %.0fpx (%s)" % [get_lane_count(), get_lane_height(), mode]

# ---------------------------------------------------------------- 门
func has_door(dir: int) -> bool:
	return doors.has(dir)

func door_open(dir: int) -> bool:
	return has_door(dir) and not doors_locked

## 门洞中心沿墙方向的世界坐标(左右门返回 y, 上下门返回 x)
func door_center(dir: int) -> float:
	var r := ground_rect()
	if DungeonLayout.is_horizontal(dir):
		return r.position.y + r.size.y * 0.5
	return r.position.x + r.size.x * 0.5

## 门洞范围(沿墙方向的世界坐标): x = 一端, y = 另一端
func door_range(dir: int) -> Vector2:
	return Vector2(door_center(dir) - door_span * 0.5, door_center(dir) + door_span * 0.5)

## 把 coord(左右门用脚底的 y, 上下门用脚底的 x) 限制在门洞范围内, 两端各留 margin
func clamp_to_range(dir: int, coord: float, margin: float) -> float:
	var rg := door_range(dir)
	return clampf(coord, rg.x + margin, rg.y - margin)

## 脚底位置是否落在开着的门洞范围内(coord 同上), 两端各留出 margin(脚底占地区域的半宽)
func door_passes(dir: int, coord: float, margin: float) -> bool:
	if not door_open(dir):
		return false
	var rg := door_range(dir)
	return coord >= rg.x + margin and coord <= rg.y - margin

## 从 dir 方向的门走进房间后, 玩家站的位置(门内侧, 世界坐标)
func door_arrival(dir: int) -> Vector2:
	var r := ground_rect()
	var c := door_center(dir)
	match dir:
		DungeonLayout.Dir.LEFT: return Vector2(r.position.x + door_arrive_inset, c)
		DungeonLayout.Dir.RIGHT: return Vector2(r.end.x - door_arrive_inset, c)
		DungeonLayout.Dir.UP: return Vector2(c, r.position.y + door_arrive_inset)
		DungeonLayout.Dir.DOWN: return Vector2(c, r.end.y - door_arrive_inset)
	return r.get_center()

## 门洞区域(世界坐标): 从地面边缘向房间外凹进 door_recess, 宽 door_span。调试绘制用。
func door_zone(dir: int) -> Rect2:
	var r := ground_rect()
	var rg := door_range(dir)
	match dir:
		DungeonLayout.Dir.LEFT: return Rect2(r.position.x - door_recess, rg.x, door_recess, rg.y - rg.x)
		DungeonLayout.Dir.RIGHT: return Rect2(r.end.x, rg.x, door_recess, rg.y - rg.x)
		DungeonLayout.Dir.UP: return Rect2(rg.x, r.position.y - door_recess, rg.y - rg.x, door_recess)
		DungeonLayout.Dir.DOWN: return Rect2(rg.x, r.end.y, rg.y - rg.x, door_recess)
	return Rect2()

# ---------------------------------------------------------------- 绘制
## 这个房间在屏幕上覆盖的区域, 换算成本节点的局部坐标。
## 约定: 父节点(Room)的原点就是房间的左上角, 一个房间正好一屏; 没有父节点时按世界原点算。
func _view_rect_local() -> Rect2:
	var origin := Vector2.ZERO
	var parent := get_parent() as Node2D
	if parent != null:
		origin = parent.global_position
	return Rect2(origin - global_position, get_viewport_rect().size)

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var font := ThemeDB.fallback_font
	var in_editor := Engine.is_editor_hint()

	# 后墙(渐变) + 墙裙: 铺满这个房间在屏幕上的整个区域
	if not in_editor:
		var view := _view_rect_local()
		_gradient_rect(Rect2(view.position.x, view.position.y, view.size.x, -view.position.y), Color("2b3040"), Color("171922"))
		_wall_diamonds(view.position.y, view.position.x, view.end.x)
		draw_rect(Rect2(view.position.x, -26, view.size.x, 26), Color("1f222d"))
		draw_line(Vector2(view.position.x, -26), Vector2(view.end.x, -26), Color(1, 1, 1, 0.08), 1.0)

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

	_draw_doors()

func _diamond(center: Vector2, color: Color) -> void:
	var hw := tile_width * 0.5
	var hh := tile_height * 0.5
	draw_polygon(PackedVector2Array([
		center + Vector2(-hw, 0), center + Vector2(0, -hh), center + Vector2(hw, 0), center + Vector2(0, hh),
	]), PackedColorArray([color]))

func _tile_color(row: int, col: int) -> Color:
	return tile_color_a if (row + col) % 2 == 0 else tile_color_b

## 后墙上的大块 45° 斜格装饰。top = 后墙上沿(局部坐标), left / right = 这个房间在屏幕上的左右边
func _wall_diamonds(top: float, left: float, right: float) -> void:
	var w := 256.0
	var h := 128.0
	var row := 0
	var cy := -26.0 - h * 0.5
	while cy > top - h:
		var offset := 0.0 if row % 2 == 0 else w * 0.5
		var cx := left + offset
		while cx < right + w:
			# 越靠上越亮一点
			var k := 1.0 - clampf((cy - top) / -top, 0.0, 1.0)
			var c := Color(1, 1, 1, 0.025 + 0.02 * k)
			draw_line(Vector2(cx - w * 0.5, cy), Vector2(cx, cy - h * 0.5), c, 1.0)
			draw_line(Vector2(cx, cy - h * 0.5), Vector2(cx + w * 0.5, cy), c, 1.0)
			cx += w
		cy -= h * 0.5
		row += 1

func _gradient_rect(r: Rect2, top: Color, bottom: Color) -> void:
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), PackedColorArray([top, top, bottom, bottom]))

# ---------------------------------------------------------------- 绘制: 门
func _draw_doors() -> void:
	for dir: int in DungeonLayout.DIRS:
		if has_door(dir):
			_draw_door(dir)

## 门洞中心(沿墙方向)换算到局部坐标: 左右门是 y, 上下门是 x
func _door_center_local(dir: int) -> float:
	if DungeonLayout.is_horizontal(dir):
		return door_center(dir) - global_position.y
	return door_center(dir) - global_position.x

func _draw_door(dir: int) -> void:
	var half := door_span * 0.5
	var c := _door_center_local(dir)
	if dir == DungeonLayout.Dir.DOWN:
		_draw_front_door(c, half)
		return
	# 左 / 右 / 上: 圆顶拱门。左右门的拱立在门洞靠前的一端, 上门的拱开在后墙正中。
	var foot := Vector2(c, 0.0)
	var width := door_span + 24.0
	match dir:
		DungeonLayout.Dir.LEFT:
			foot = Vector2(-34.0, c + half)
			width = 52.0
		DungeonLayout.Dir.RIGHT:
			foot = Vector2(size.x + 34.0, c + half)
			width = 52.0
	var height := 136.0
	_arch(foot, width, height, door_frame_color)
	var inner := foot + Vector2(0.0, -5.0)
	_arch(inner, width - 16.0, height - 10.0, Color("0b0d13"))
	if doors_locked:
		_arch(inner, width - 20.0, height - 14.0, door_locked_color)
		for i in 3:
			var bx := foot.x + float(i - 1) * (width - 24.0) * 0.5
			draw_line(Vector2(bx, foot.y - 3.0), Vector2(bx, foot.y - height + width * 0.5), Color("2a0f13", 0.9), 3.0)
		_draw_lock(foot + Vector2(0.0, -height * 0.45))
	else:
		_arch(inner, width - 20.0, height - 14.0, door_open_color)
		_draw_chevron(foot + Vector2(0.0, -height * 0.5), dir)
	# 门槛: 在地面上标出门洞范围
	var threshold := Color(1, 1, 1, 0.10)
	match dir:
		DungeonLayout.Dir.LEFT: draw_rect(Rect2(0.0, c - half, 22.0, door_span), threshold)
		DungeonLayout.Dir.RIGHT: draw_rect(Rect2(size.x - 22.0, c - half, 22.0, door_span), threshold)
		_: draw_rect(Rect2(c - half, 0.0, door_span, 22.0), threshold)

## 下门: 地台前立面上的一个开口(走下去), 画成带台阶的门洞
func _draw_front_door(c: float, half: float) -> void:
	var w := door_span + 24.0
	var frame := Rect2(c - w * 0.5, size.y, w, 64.0)
	draw_rect(frame, door_frame_color)
	var opening := frame.grow_individual(-8.0, 0.0, -8.0, -6.0)
	draw_rect(opening, Color("0b0d13"))
	for i in 3:
		var y := opening.position.y + opening.size.y * float(i + 1) / 4.0
		draw_line(Vector2(opening.position.x, y), Vector2(opening.end.x, y), Color(1, 1, 1, 0.12), 1.0)
	if doors_locked:
		draw_rect(opening, door_locked_color)
		for i in 3:
			var bx := opening.position.x + opening.size.x * float(i + 1) * 0.25
			draw_line(Vector2(bx, opening.position.y), Vector2(bx, opening.end.y), Color("2a0f13", 0.9), 3.0)
		_draw_lock(opening.get_center() + Vector2(0.0, -4.0))
	else:
		draw_rect(opening, door_open_color)
		_draw_chevron(opening.get_center(), DungeonLayout.Dir.DOWN)
	draw_rect(Rect2(c - half, size.y - 22.0, door_span, 22.0), Color(1, 1, 1, 0.10))

## 圆顶拱门: foot = 底边中心(局部坐标), width = 宽, height = 从底边往上多高
func _arch(foot: Vector2, width: float, height: float, color: Color) -> void:
	var hw := width * 0.5
	draw_rect(Rect2(foot.x - hw, foot.y - height + hw, width, height - hw), color)
	draw_circle(Vector2(foot.x, foot.y - height + hw), hw, color)

func _draw_lock(p: Vector2) -> void:
	var gold := Color("ffd96a")
	draw_rect(Rect2(p.x - 9.0, p.y - 3.0, 18.0, 14.0), Color("1a1206", 0.85))
	draw_rect(Rect2(p.x - 7.0, p.y - 1.0, 14.0, 10.0), gold)
	draw_arc(Vector2(p.x, p.y - 2.0), 6.0, PI, TAU, 14, gold, 2.5)

## 开着的门: 一个指向房间外的箭头
func _draw_chevron(p: Vector2, dir: int) -> void:
	var a: Vector2
	var b: Vector2
	var c: Vector2
	match dir:
		DungeonLayout.Dir.LEFT:
			a = p + Vector2(7, -9)
			b = p + Vector2(-7, 0)
			c = p + Vector2(7, 9)
		DungeonLayout.Dir.RIGHT:
			a = p + Vector2(-7, -9)
			b = p + Vector2(7, 0)
			c = p + Vector2(-7, 9)
		DungeonLayout.Dir.UP:
			a = p + Vector2(-9, 7)
			b = p + Vector2(0, -7)
			c = p + Vector2(9, 7)
		_:
			a = p + Vector2(-9, -7)
			b = p + Vector2(0, 7)
			c = p + Vector2(9, -7)
	draw_polyline(PackedVector2Array([a, b, c]), door_arrow_color, 3.0)
