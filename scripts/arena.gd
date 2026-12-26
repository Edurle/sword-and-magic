@tool
class_name Arena
extends Node2D
## 场地节点: 地面范围 + Y 轴(纵深)分格配置 + 四个方向的门 + 绘制。
## 放在 Room 里使用, 所有参数都能在编辑器调整, 编辑器里也会实时画出分格和门。
##
## 坐标约定:
##   x       横向(屏幕 x)
##   y       纵深(屏幕 y, 越小越靠里)。整条 y 轴被均分为若干格(分格线 / 格号是给人和调试绘制看的参照; 任务 64 起打不打得着不看格子,
##           看攻击在地上的范围和目标的受击圆碰没碰到, 见 HitArea)
##   height  离地高度(跳跃)。只影响精灵的显示位置与包围盒, 不改变实体脚底的位置
##
## 本节点的 position = 地面区域左上角, size = (宽度, 纵深)。不要对它做旋转 / 缩放。
##
## 门: 每个方向可以有一到几扇门洞, 宽 door_span。默认一个方向一扇, 开在墙的正中; 地牢的大房间一条边上
## 可以有好几扇, 各开在一段公共边的正中(door_centers, 由 Room 按布局设置)。
## 有门且没上锁时, 玩家可以走进门洞(脚底最多越过地面边缘 door_recess), 越过 door_trigger 之后由 exit_dir() 报告出来:
## 地城里由 Dungeon 切换到相邻的房间, 城镇里由 PlaceMap 换到相邻的街区。
## 城镇的街区之间(街道通到屏幕边)用的是开放的边缘(open_edges): 整条边都能走过去, 不画门洞, 只画一串指向外面的箭头。
##
## 放在 Room 里是地牢的石墙; 放在 Place 里(城镇的街区)是户外(outdoor): 后面画天空和远山, 不画分格线。
## 背景图(任务 44, 配置里的 bg: 城镇写 在街区的 bg 上、地牢写在地牢的 bg 上, 由 Place / Room 设进来): 有一张图就把它铺在场地
## 在屏幕上的整个区域(frame)的最底下, 它换掉了哪几块(bg.parts: sky 后墙 / 天空、ground 地面砖、front 前立面)就不再程序画;
## 门、墙脚线、分隔线照旧画在上面。没配 = 全是程序画的
## 多层视差(任务 120): 背景可以写好几层(bg.layers, 每层带 depth 远近, 见 Art.parse_backdrop), 镜头挪开 / 推近的时候各层挪得 / 放大得不一样
## (见 CameraRig.layer_offset); 程序画的只有户外的远山分两层远近(HILL_*_DEPTH), 远山上蒙一层空气透视(HAZE)——占位的样子别的地方不动
## (地牢的后墙还是一面墙: 渐变、斜格、墙裙都钉在世界里)。镜头跳起来往上跟的时候
## 画面越过场地的上沿最多 CameraRig.TOP_BLEED: 露出来的那一块, 背景图把它最上面一行像素拉出去接着画(Art.draw_layer), 程序画的墙 / 天空铺过去
## 地面的纵深可以每块场地不同(Place 按定义设置 size.y); 没有出口的左右边缘在户外会画一道矮墙(背景图换掉了天空那一块的
## 不画: 画面自己画到了屏幕边, 那道程序画的灰条压在上面很难看, 见 draws_edge_wall)。
## 后墙 / 天空铺满 frame(这个房间在屏幕上占的整块区域): 占好几个单元的大房间也只在最里面那面画后墙。

enum LaneMode { FIXED_COUNT, FIXED_HEIGHT }

## 程序画的远山分两层远近(视差; 0 = 钉在屏幕上, 1 = 钉在世界里, 见 CameraRig.layer_offset)
const HILL_FAR_DEPTH := 0.3
const HILL_NEAR_DEPTH := 0.6
## 远山的空气透视: 靠近地平线的那一段蒙上一层天空的颜色, 最浓这么浓(0 ~ 1)
const HAZE := 0.55

## 户外的远山向两侧最多多画这么宽: 山影多边形的两头要落回地平线, 不多画一截的话相邻两块(同样深的)场地
## 交界处会各落下一次, 出现一个缺口。只往同样深的场地那边延伸(PlaceMap 设置), 更浅的那边延伸过去会盖住人家的地面。
const HILLS_BLEED := 176.0

## 地面尺寸: x = 宽度, y = 纵深
@export var size := Vector2(1088, 256):
	set(value):
		size = value.max(Vector2(1.0, 1.0))
		_floor_dirty = true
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
@export_range(1, 64) var lane_count := 4:
	set(value):
		lane_count = maxi(value, 1)
		queue_redraw()

## 按固定格高划分时每一格的纵深
@export_range(1.0, 512.0, 1.0, "suffix:px") var lane_height := 64.0:
	set(value):
		lane_height = maxf(value, 1.0)
		queue_redraw()

@export_group("Floor Tiles")
@export_range(8.0, 512.0, 1.0, "suffix:px") var tile_width := 160.0:
	set(value):
		tile_width = maxf(value, 8.0)
		queue_redraw()

@export_range(4.0, 256.0, 1.0, "suffix:px") var tile_height := 80.0:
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

## 开放的边缘(DungeonLayout.Dir): 整条边都能走过去, 不画门洞, 只在边上画一个指向外面的箭头。
## 城镇的街区之间就是这样相连的(街道一直通到屏幕边)。doors 里也要有这个方向。
@export var open_edges: Array[int] = []:
	set(value):
		open_edges = value
		queue_redraw()

## 一条边上各扇门洞的中心(沿墙方向的世界坐标): 方向 -> Array[float](按位置排好)。
## 某个方向不在这里 = 那个方向只有一扇门, 开在墙的正中(手工摆的场地 / 城镇的街区)。用 add_door() 设置
var door_centers: Dictionary = {}:
	set(value):
		door_centers = value
		queue_redraw()

## 这块场地所在的房间在屏幕上占的整块区域(世界坐标): 后墙 / 天空 / 墙裙铺满它。
## 空 = 一屏(父节点的原点 + 视口大小)。占好几个单元的大房间由 Room 设置
var frame := Rect2():
	set(value):
		frame = value
		_floor_dirty = true
		queue_redraw()

## 门洞宽度(沿墙方向)
@export_range(16.0, 512.0, 1.0, "suffix:px") var door_span := 176.0:
	set(value):
		door_span = maxf(value, 16.0)
		queue_redraw()

## 门洞向房间外凹进去的深度: 玩家的脚底最多可以越过地面边缘这么远。
## 要比触发线深, 玩家得真的走进门洞一段才会切换房间, 而不是贴着边缘擦过去就算。
@export_range(4.0, 320.0, 1.0, "suffix:px") var door_recess := 176.0:
	set(value):
		door_recess = maxf(value, 4.0)
		door_trigger = minf(door_trigger, door_recess - 2.0)
		queue_redraw()

## 脚底越过地面边缘超过这个距离, 就切换到相邻的房间
@export_range(2.0, 318.0, 1.0, "suffix:px") var door_trigger := 112.0:
	set(value):
		door_trigger = clampf(value, 2.0, door_recess - 2.0)
		queue_redraw()

## 从门进入房间后, 玩家站在离地面边缘多远的地方
@export_range(16.0, 320.0, 1.0, "suffix:px") var door_arrive_inset := 112.0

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
## 地台前立面(地面下沿往下的那一块)的上 / 下颜色
@export var front_top := Color("12141b")
@export var front_bottom := Color("0b0c11")

@export_group("Outdoor")
## 户外(城镇的街区): 后面画天空和远山, 不画纵深分格线和玩家所在格的高亮。false = 地牢的石墙。
@export var outdoor := false:
	set(value):
		outdoor = value
		_floor_dirty = true
		queue_redraw()
@export var sky_top := Color("4f8fd0")
@export var sky_horizon := Color("f1dcb8")
@export var hills_far := Color("a9b8a8")
@export var hills_near := Color("7c9478")
## 没有出口的左右边缘上那道矮墙的宽 / 高出地面多少(只在地面上沿看得出来那一段)。画不画见 draws_edge_wall
@export_range(0.0, 64.0, 1.0, "suffix:px") var edge_wall_width := 36.0
@export_range(0.0, 64.0, 1.0, "suffix:px") var edge_wall_rise := 20.0
## 远山向左 / 右多画多宽, 由 PlaceMap 按左右相邻的场地设置(见 HILLS_BLEED)
var hills_bleed_left := 0.0
var hills_bleed_right := 0.0

## 静态场景。视差背景按相机取景，瓦片在场景切换后铺一次，脚下的格子不跟着滑动。
var _floor_dirty := true
var _floor: StageFloor
var _scroll: StageScroll
var _parallax := true

var painting: Dictionary = {}:
	set(value):
		painting = value
		_floor_dirty = true
		queue_redraw()

## 背景图(Art.parse_backdrop 整理过的: 一张图的 visual + fit 铺法 / parts 换掉了哪几块 / lanes 隔格加深还画不画 + layers 几层各带 depth); 空 = 程序画
var bg: Dictionary = {}:
	set(value):
		bg = value
		_floor_dirty = true
		queue_redraw()

var _last_lane := -1
var _panorama_screen := Rect2()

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

## 视图抬高时的上沿补画高度。CanvasItem 会复用上次的绘制，落地或回弹完也要刷新。
var _last_lift := 0.0

## 切换到手写多层背景、测试底图或程序占位时，撤下上一套地砖。门标由父节点画在砖上方。
func _use_stage() -> bool:
	return not painting.is_empty() and bg.get("layers", []).size() <= 1 and (not outdoor or not bg.is_empty())

func _refresh_floor() -> void:
	_floor_dirty = false
	if _scroll != null:
		_scroll.hide()
		_scroll.queue_free()
		_scroll = null
	if _floor != null:
		_floor.queue_free()
		_floor.hide()
		_floor = null
	if _use_stage() and painting.has("floor"):
		var floor_map := StageFloor.new()
		if floor_map.build(painting, _view_rect_local()):
			_floor = floor_map
			add_child(_floor)
			if painting.has("scroll"):
				var wall := StageScroll.new()
				if wall.build(painting, _view_rect_local()):
					_scroll = wall
					add_child(wall)
					_update_scroll(_camera_rect())
				else:
					wall.free()
		else:
			floor_map.free()
	queue_redraw()

## 视差选项在原地切换时也要立即生效，不必等玩家走出镜头死区。
func _update_scroll(screen: Rect2) -> void:
	_panorama_screen = screen
	_parallax = Settings.option("background_parallax")
	_scroll.follow(_panorama_screen, _visible_rect_local(), _parallax)

## 玩家所在的格会高亮。地城里有多个房间, 只高亮玩家所在那个房间的场地。
func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if _floor_dirty:
		_refresh_floor()
	if _scroll != null:
		var screen := _camera_rect()
		if screen.position.x != _panorama_screen.position.x or screen.size != _panorama_screen.size or _parallax != Settings.option("background_parallax"):
			_update_scroll(screen)
	elif painting.get("panorama", false):
		var screen := _camera_rect()
		if screen != _panorama_screen:
			_panorama_screen = screen
			queue_redraw()
	if outdoor:
		return
	var camera := get_viewport().get_camera_2d() as CameraRig
	var lift := camera.applied_lift() if camera != null else 0.0
	if lift != _last_lift:
		_last_lift = lift
		if _scroll != null:
			_update_scroll(_camera_rect())
		queue_redraw()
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

## 给 HUD 用的描述(已翻译)
func describe_lanes() -> String:
	var mode := I18n.t("by count") if lane_mode == LaneMode.FIXED_COUNT else I18n.t("by size")
	return I18n.n("%d lane x %.0fpx (%s)", "%d lanes x %.0fpx (%s)", get_lane_count(), [get_lane_count(), get_lane_height(), mode])

# ---------------------------------------------------------------- 门
func has_door(dir: int) -> bool:
	return doors.has(dir)

## 这个方向的边缘是不是开放的(整条边都能走, 没有门洞)
func is_open_edge(dir: int) -> bool:
	return open_edges.has(dir) and doors.has(dir)

func door_open(dir: int) -> bool:
	return has_door(dir) and not doors_locked

## 在 dir 这条边上放一扇门: doors 里加上这个方向。at = 门洞中心沿墙方向的世界坐标(左右门是 y, 上下门是 x),
## 不传 = 开在墙的正中。同一条边上可以放好几扇(at 从小到大排好)
func add_door(dir: int, at := INF) -> void:
	if not doors.has(dir):
		doors.append(dir)
	if at == INF:
		return
	var list: Array = door_centers.get(dir, [])
	list.append(at)
	list.sort()
	door_centers[dir] = list
	queue_redraw()

## 撤掉所有的门
func clear_doors() -> void:
	doors = []
	door_centers = {}
	queue_redraw()

## 这条边上有几扇门
func door_count(dir: int) -> int:
	var list: Array = door_centers.get(dir, [])
	if not list.is_empty():
		return list.size()
	return 1 if doors.has(dir) else 0

## 门洞中心沿墙方向的世界坐标(左右门返回 y, 上下门返回 x)。index = 这条边上第几扇(按位置排), 不传 = 第一扇
func door_center(dir: int, index := 0) -> float:
	var list: Array = door_centers.get(dir, [])
	if not list.is_empty():
		return float(list[clampi(index, 0, list.size() - 1)])
	var r := ground_rect()
	if DungeonLayout.is_horizontal(dir):
		return r.position.y + r.size.y * 0.5
	return r.position.x + r.size.x * 0.5

## dir 这条边上离 along(沿墙方向的世界坐标)最近的是第几扇门; 这条边上没有门返回 -1
func door_index(dir: int, along: float) -> int:
	var n := door_count(dir)
	if n <= 0:
		return -1
	var best := 0
	var best_d := INF
	for i in n:
		var d := absf(door_center(dir, i) - along)
		if d < best_d:
			best_d = d
			best = i
	return best

## 第 index 扇门洞的范围(沿墙方向的世界坐标): x = 一端, y = 另一端。
## 开放的边缘 = 整条边(地面从上沿到下沿 / 从左边到右边)
func door_range(dir: int, index := 0) -> Vector2:
	if is_open_edge(dir):
		var r := ground_rect()
		if DungeonLayout.is_horizontal(dir):
			return Vector2(r.position.y, r.end.y)
		return Vector2(r.position.x, r.end.x)
	var c := door_center(dir, index)
	return Vector2(c - door_span * 0.5, c + door_span * 0.5)

## 把 coord(左右门用脚底的 y, 上下门用脚底的 x) 限制在离它最近的那扇门洞的范围内, 两端各留 margin。
## 一条边上有好几扇门时, 人贴在哪扇门旁边就被限制在那扇门里
func clamp_to_range(dir: int, coord: float, margin: float) -> float:
	var rg := door_range(dir, door_index(dir, coord))
	return clampf(coord, rg.x + margin, rg.y - margin)

## 脚底位置是否落在某个开着的门洞范围内(coord 同上), 两端各留出 margin(脚底占地区域的半宽)
func door_passes(dir: int, coord: float, margin: float) -> bool:
	if not door_open(dir):
		return false
	for i in door_count(dir):
		var rg := door_range(dir, i)
		if coord >= rg.x + margin and coord <= rg.y - margin:
			return true
	return false

## 从 dir 方向的门走进房间后, 玩家站的位置(门内侧, 世界坐标)。
## across = 进门时沿墙方向的位置(左右门是 y, 上下门是 x): 从离它最近的那扇门进来; 不传 = 第一扇
func door_arrival(dir: int, across := INF) -> Vector2:
	var r := ground_rect()
	var c := door_center(dir, door_index(dir, across) if across != INF else 0)
	match dir:
		DungeonLayout.Dir.LEFT: return Vector2(r.position.x + door_arrive_inset, c)
		DungeonLayout.Dir.RIGHT: return Vector2(r.end.x - door_arrive_inset, c)
		DungeonLayout.Dir.UP: return Vector2(c, r.position.y + door_arrive_inset)
		DungeonLayout.Dir.DOWN: return Vector2(c, r.end.y - door_arrive_inset)
	return r.get_center()

## 脚底位置是否走出了某个开着的门(越过了地面边缘 door_trigger)。返回方向(DungeonLayout.Dir), 没有返回 -1。
func exit_dir(feet: Vector2) -> int:
	var r := ground_rect()
	var t := door_trigger
	if feet.x < r.position.x - t and door_open(DungeonLayout.Dir.LEFT):
		return DungeonLayout.Dir.LEFT
	if feet.x > r.end.x + t and door_open(DungeonLayout.Dir.RIGHT):
		return DungeonLayout.Dir.RIGHT
	if feet.y < r.position.y - t and door_open(DungeonLayout.Dir.UP):
		return DungeonLayout.Dir.UP
	if feet.y > r.end.y + t and door_open(DungeonLayout.Dir.DOWN):
		return DungeonLayout.Dir.DOWN
	return -1

## 第 index 扇门洞的区域(世界坐标): 从地面边缘向房间外凹进 door_recess, 宽 door_span。调试绘制用。
func door_zone(dir: int, index := 0) -> Rect2:
	var r := ground_rect()
	var rg := door_range(dir, index)
	match dir:
		DungeonLayout.Dir.LEFT: return Rect2(r.position.x - door_recess, rg.x, door_recess, rg.y - rg.x)
		DungeonLayout.Dir.RIGHT: return Rect2(r.end.x, rg.x, door_recess, rg.y - rg.x)
		DungeonLayout.Dir.UP: return Rect2(rg.x, r.position.y - door_recess, rg.y - rg.x, door_recess)
		DungeonLayout.Dir.DOWN: return Rect2(rg.x, r.end.y, rg.y - rg.x, door_recess)
	return Rect2()

# ---------------------------------------------------------------- 绘制
## 镜头实际可见的一段。长卷的横向取景与整间房间的 frame 分开。
func _camera_rect() -> Rect2:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return _view_rect_local()
	var extent := get_viewport_rect().size / cam.zoom
	return Rect2(cam.get_screen_center_position() - global_position - extent * 0.5, extent)

## 这个房间在屏幕上覆盖的区域, 换算成本节点的局部坐标。
## 约定: 父节点(Room)的原点就是房间的左上角, 一个房间正好一屏; 没有父节点时按世界原点算。
## frame 不空时按它来(占好几个单元的大房间)
func _view_rect_local() -> Rect2:
	if frame != Rect2():
		return Rect2(frame.position - global_position, frame.size)
	var origin := Vector2.ZERO
	var parent := get_parent() as Node2D
	if parent != null:
		origin = parent.global_position
	return Rect2(origin - global_position, get_viewport_rect().size)

## 现在画面上看得见的这一块(局部坐标): _view_rect_local, 再加上镜头往上跟的时候越过这块场地的上沿露出来的那一块(镜头这会儿跟了多少,
## CameraRig.applied_lift, 最多一个人物高)。按镜头跟的量算、不按画面的上沿算: 镜头没跟的场地(相邻的街区, 场景树里排在后面、画在这一块的上面;
## 外面把倍数改小了、画面伸到上沿以外的那些镜头)只画自己那一屏——多画的话它的背景图把自己最上面一行拉出去, 盖住这一块的下半屏。
## 编辑器里 / 没有镜头 = 只有场地那一块
func _visible_rect_local() -> Rect2:
	var r := _view_rect_local()
	var cam := get_viewport().get_camera_2d() as CameraRig
	if cam == null or Engine.is_editor_hint():
		return r
	var top := r.position.y + global_position.y - clampf(cam.applied_lift(), 0.0, CameraRig.TOP_BLEED)
	return Rect2(Vector2(r.position.x, top - global_position.y), Vector2(r.size.x, r.end.y - (top - global_position.y)))

## 背景的一层(depth 这么远)的摆法: 镜头从场地正中挪开 / 推近之后, 这一层在本地坐标里挪多少(off)、放大几倍(s, 绕场地正中)、
## 没挪没放大的时候要盖住 visible 的哪一块(cover, 局部坐标)。没有镜头 / 编辑器里 = 不挪不放大。见 CameraRig.layer_offset / layer_scale / layer_cover
func _layer(depth: float, visible: Rect2) -> Dictionary:
	var anchor := _view_rect_local().get_center()
	var cam := get_viewport().get_camera_2d() as CameraRig
	var off := Vector2.ZERO
	var s := 1.0
	if cam != null and not Engine.is_editor_hint() and depth != 1.0:
		off = CameraRig.layer_offset(depth, cam.global_position, anchor + global_position)
		s = CameraRig.layer_scale(depth, cam.zoom.x)
	var cover := CameraRig.layer_cover(Rect2(visible.position + global_position, visible.size), off, s, anchor + global_position)
	return {"off": off, "s": s, "anchor": anchor, "cover": Rect2(cover.position - global_position, cover.size)}

## 接下来画的东西落在这一层上(挪 off、绕 anchor 放大 s); 画完用 _unset_layer 还原
func _set_layer(layer: Dictionary) -> void:
	var s: float = layer.s
	draw_set_transform((layer.anchor as Vector2) * (1.0 - s) + (layer.off as Vector2), 0.0, Vector2(s, s))

func _unset_layer() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## 背景图换掉了 part(sky / ground / front)这一块没有: 配了背景图、并且 part 在它的 parts 里
func _bg_replaces(part: String) -> bool:
	return not bg.is_empty() and (bg.parts as Array).has(part)

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var font := ThemeDB.fallback_font
	var in_editor := Engine.is_editor_hint()

	if not in_editor:
		var view := _visible_rect_local()
		if _use_stage():
			if _scroll != null or RealmArt.draw_stage(self, painting, _view_rect_local(), view, _panorama_screen, _floor != null):
				_draw_waymarks()
				return
		# 背景图铺在最底下(没有就什么都不画): 一层或者好几层, 各按自己的远近挪 / 放大, 铺满画面上看得以的这一块
		if not bg.is_empty():
			_draw_backdrop(view)
		# 地面以上到屏幕顶上这一块: 地牢是后墙(渐变)+ 墙裙, 户外是天空 + 远山。都铺满这个房间在屏幕上的整个区域
		if _bg_replaces("sky"):
			pass   # 背景图换掉了
		elif outdoor:
			_sky_and_hills(view)
		else:
			_dungeon_wall(view)

	# 地面: 菱形砖(2:1, 斜 45° 观感)。先铺底色, 只画完整落在区域内的砖,
	# 所以 size 不是砖尺寸整数倍时, 边缘会留一圈底色而不会越界。
	if not _bg_replaces("ground"):
		_draw_tiles(r)

	# 纵深分格: 隔格加深 + 分隔线 + 格号(户外没有怪物, 不画)。隔格加深背景图可以关掉(bg.lanes); 分隔线是"同格才命中"的提示, 一直画
	if not outdoor:
		var count := get_lane_count()
		for lane in count:
			var lr := lane_rect(lane)
			lr.position -= global_position
			if lane % 2 == 1 and (bg.is_empty() or bool(bg.lanes)):
				draw_rect(lr, Color(0, 0, 0, 0.12))
			draw_line(lr.position, Vector2(lr.end.x, lr.position.y), lane_line_color, 1.0)
			var label := "Y%d" % lane
			draw_string(font, Vector2(-72, lr.position.y + lr.size.y * 0.5 + 7), label, HORIZONTAL_ALIGNMENT_CENTER, 60, 20, label_color)
			draw_string(font, Vector2(r.end.x + 12, lr.position.y + lr.size.y * 0.5 + 7), label, HORIZONTAL_ALIGNMENT_CENTER, 60, 20, label_color)
	draw_line(Vector2(r.position.x, r.end.y), r.end, lane_line_color, 1.0)
	if in_editor:
		draw_rect(r, Color(1.0, 0.85, 0.3, 0.8), false, 2.0)

	# 玩家所在格高亮
	if not in_editor and not outdoor and _last_lane >= 0:
		var hl := lane_rect(_last_lane)
		hl.position -= global_position
		draw_rect(hl, highlight_color)

	if not in_editor:
		# 墙脚线 + 地台前立面
		draw_line(r.position, Vector2(r.end.x, r.position.y), Color(1, 1, 1, 0.28), 2.0)
		if not _bg_replaces("front"):
			_gradient_rect(Rect2(r.position.x, r.end.y, r.size.x, 64), front_top, front_bottom)
			draw_line(Vector2(r.position.x, r.end.y), r.end, Color(1, 0.85, 0.3, 0.35), 2.0)

	_draw_doors()

## 背景图(任务 44 / 120): 从最底下那一层画到最前面(bg.layers; 只有一层的就是原来那一张), 每一层按自己的远近挪 / 放大(见 _layer),
## 横着一块一块接着铺、上下露出来的用它自己最上 / 最下面一行接着画(Art.draw_layer), 铺满 visible
func _draw_backdrop(visible: Rect2) -> void:
	var ground := _view_rect_local()   # 一层都是按"这一块场地"画的
	for spec: Dictionary in bg.layers:
		var layer := _layer(float(spec.depth), visible)
		_set_layer(layer)
		Art.draw_layer(self, spec, ground, layer.cover, str(bg.fit))
		_unset_layer()

## 户外: 天空 + 远处两层山影(越近颜色越深), 远山上还蒙着一层空气透视。天空铺满看得见的那一块; 山影各自是一层视差层, 起伏按世界坐标算——
## 相邻的两块场地画的是同一条曲线, 镜头滑过去的时候交界处接得上
func _sky_and_hills(visible: Rect2) -> void:
	# 天空: 顶上深, 靠近地平线(y = 0, 后墙脚)亮
	_gradient_rect(Rect2(visible.position.x, visible.position.y, visible.size.x, -visible.position.y), sky_top, sky_horizon)
	var far := _layer(HILL_FAR_DEPTH, visible)
	_set_layer(far)
	var left: float = far.cover.position.x - hills_bleed_left
	var right: float = far.cover.end.x + hills_bleed_right
	# 这一层挪过 / 放大过之后, 地平线(世界里的 y = 0)落在它自己坐标里的哪儿: 山脚要围到那儿(往上挪了的话在 y = 0 的下面)
	_hills(left, right, 241.0, 1180.0, 0.4, hills_far, global_position.x, _layer_horizon(far))
	# 空气透视: 远山靠近地平线的那一段蒙上天空的颜色(山脊那里透明, 地平线最浓)。只蒙远山: 近山是清楚的
	_gradient_rect(Rect2(left, -241.0, right - left, 241.0 + maxf(_layer_horizon(far), -241.0)), Color(sky_horizon, 0.0), Color(sky_horizon, HAZE))
	_unset_layer()
	var near := _layer(HILL_NEAR_DEPTH, visible)
	_set_layer(near)
	_hills(near.cover.position.x - hills_bleed_left, near.cover.end.x + hills_bleed_right, 126.0, 795.0, 2.1, hills_near, global_position.x, _layer_horizon(near))
	_unset_layer()

## 地平线(世界里的 y = 0)落在这一层自己坐标里的 y(_layer 的那一套换算倒过来)
func _layer_horizon(layer: Dictionary) -> float:
	var anchor: Vector2 = layer.anchor
	return anchor.y + (0.0 - anchor.y - (layer.off as Vector2).y) / float(layer.s)

## 地牢的后墙(钉在世界里, 没有视差): 渐变 + 斜格 + 墙脚的墙裙。渐变 / 斜格按后墙自己的那一块画(上沿 = 场地的上沿), 镜头往上跟的时候
## 露在场地上面的那一块(visible 更往上)用墙顶的颜色接着画、斜格也画上去——墙的样子不随镜头变
func _dungeon_wall(visible: Rect2) -> void:
	var wall := _view_rect_local()
	_gradient_rect(Rect2(visible.position.x, wall.position.y, visible.size.x, -wall.position.y), Color("2b3040"), Color("171922"))
	_wall_diamonds(wall.position.y, visible.position.x, visible.end.x, visible.position.y)
	if visible.position.y < wall.position.y:
		draw_rect(Rect2(visible.position.x, visible.position.y, visible.size.x, wall.position.y - visible.position.y), Color("2b3040"))
	draw_rect(Rect2(visible.position.x, -56, visible.size.x, 56), Color("1f222d"))
	draw_line(Vector2(visible.position.x, -56), Vector2(visible.end.x, -56), Color(1, 1, 1, 0.08), 2.0)

## 地面的菱形砖(2:1, 斜 45° 观感)。先铺底色, 只画完整落在区域内的砖, 所以 size 不是砖尺寸整数倍时, 边缘会留一圈底色而不会越界
func _draw_tiles(r: Rect2) -> void:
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

func _diamond(center: Vector2, color: Color) -> void:
	var hw := tile_width * 0.5
	var hh := tile_height * 0.5
	draw_polygon(PackedVector2Array([
		center + Vector2(-hw, 0), center + Vector2(0, -hh), center + Vector2(hw, 0), center + Vector2(0, hh),
	]), PackedColorArray([color]))

func _tile_color(row: int, col: int) -> Color:
	return tile_color_a if (row + col) % 2 == 0 else tile_color_b

## 后墙上的大块 45° 斜格装饰。top = 后墙上沿(局部坐标), left / right = 这个房间在屏幕上的左右边; from = 往上画到哪儿为止(镜头越过场地上沿的时候
## 比后墙的上沿还高, 默认到后墙的上沿)。越靠上越亮一点按后墙的上沿算(from 更高不改样子)
func _wall_diamonds(top: float, left: float, right: float, from := INF) -> void:
	var w := 700.0
	var h := 350.0
	var row := 0
	var cy := -56.0 - h * 0.5
	while cy > minf(from, top) - h:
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

## 户外的远山: 一条起伏的曲线围到后墙脚(y = 0, 这一层是视差层、往上挪了的时候围到更下面的 bottom, 不然山脚下露出天空)。
## amplitude = 最高的地方离后墙脚多高, wavelength = 起伏一轮多宽, phase = 从哪里开始起伏(两层错开)。
## origin_x = 这块场地在世界里的横向位置: 起伏按世界坐标算, 相邻的两块场地远山接得上
func _hills(left: float, right: float, amplitude: float, wavelength: float, phase: float, color: Color, origin_x := 0.0, bottom := 0.0) -> void:
	var pts := PackedVector2Array([Vector2(left, bottom)])
	var x := left
	while x < right:
		var wx := x + origin_x
		var ridge := 0.55 + 0.30 * sin(wx / wavelength * TAU + phase) + 0.15 * sin(wx / (wavelength * 0.37) * TAU + phase * 2.0)
		pts.append(Vector2(x, -amplitude * ridge))
		x += 32.0
	pts.append(Vector2(right, bottom))
	draw_polygon(pts, PackedColorArray([color]))

# ---------------------------------------------------------------- 绘制: 门
## 新画面只在真正有出口的地方显示金色路标。封门时换成红锁，保留原有触发范围。
var guide_dir := -1:
	set(value):
		if guide_dir != value:
			guide_dir = value
			queue_redraw()

func _draw_waymarks() -> void:
	for dir: int in DungeonLayout.DIRS:
		if not has_door(dir):
			continue
		for i in door_count(dir):
			var c := _door_center_local(dir, i)
			var p := Vector2(c, -20)
			var along := Vector2.RIGHT
			if DungeonLayout.is_horizontal(dir):
				p = Vector2(30 if dir == DungeonLayout.Dir.LEFT else size.x - 30, c)
				along = Vector2.DOWN
			elif dir == DungeonLayout.Dir.DOWN:
				p.y = size.y + 12
			var ink := Color("271b22", 0.86)
			var gold := Color("ff9e82") if doors_locked else Color("ffdf96")
			var guided := dir == guide_dir and not doors_locked
			if guided:
				ink = Color("0c4147")
				gold = QuestChart.SEA
			var span := along * door_span * (0.26 if doors_locked else 0.46)
			draw_line(p - span, p + span, ink, 3, true)
			draw_line(p - span, p + span, gold, 1, true)
			var radius := 15.0 if doors_locked else 21.0
			var rim := PackedVector2Array([p + Vector2.UP * radius, p + Vector2.RIGHT * radius, p + Vector2.DOWN * radius, p + Vector2.LEFT * radius, p + Vector2.UP * radius])
			if guided:
				draw_polyline(rim, Color(QuestChart.SEA, 0.4), 9, true)
			draw_colored_polygon(rim.slice(0, 4), ink)
			draw_polyline(rim, gold, 1.5, true)
			if doors_locked:
				UiKit.draw_lock(self, p + Vector2(0, 2), gold)
			else:
				draw_set_transform(p, 0.0, Vector2.ONE * 0.37)
				_draw_chevron(Vector2.ZERO, dir, gold)
				draw_set_transform(Vector2.ZERO)

func _draw_doors() -> void:
	for dir: int in DungeonLayout.DIRS:
		if has_door(dir):
			if is_open_edge(dir):
				_draw_open_edge(dir)
			else:
				for i in door_count(dir):
					_draw_door(dir, i)
		elif draws_edge_wall(dir):
			_draw_edge_wall(dir)

## 没有出口的左右边缘上那道程序画的矮墙在这块场地上画不画: 户外 + 这条边上没有门 + 背景图没有换掉天空那一块。
## 背景图换掉了天空(画的画面一直画到屏幕边, 任务 57 起九个街区都是)就不画: 画面里那一头本来就是墙 / 房子, 再压一道灰条很难看;
## 背景图只换地面的(地牢的房间那种 parts)照旧画
func draws_edge_wall(dir: int) -> bool:
	return outdoor and DungeonLayout.is_horizontal(dir) and not has_door(dir) and not _bg_replaces("sky")

## 开放的边缘: 不画门洞, 地面一直铺到屏幕边。边上淡淡的一道亮边, 三个一串指向外面的箭头(靠近边缘的那个淡一些)。
func _draw_open_edge(dir: int) -> void:
	var c := size * 0.5
	var band := 40.0
	var gap := 28.0
	var tips: Array[Vector2] = []
	for i in 3:
		var d := band + 16.0 + gap * float(i)
		match dir:
			DungeonLayout.Dir.LEFT: tips.append(Vector2(d, c.y))
			DungeonLayout.Dir.RIGHT: tips.append(Vector2(size.x - d, c.y))
			DungeonLayout.Dir.UP: tips.append(Vector2(c.x, d))
			_: tips.append(Vector2(c.x, size.y - d))
		_draw_chevron(tips[i], dir, Color(door_arrow_color, 0.45 + 0.275 * float(i)))
	match dir:
		DungeonLayout.Dir.LEFT:
			draw_rect(Rect2(0.0, 0.0, band, size.y), Color(1, 1, 1, 0.05))
		DungeonLayout.Dir.RIGHT:
			draw_rect(Rect2(size.x - band, 0.0, band, size.y), Color(1, 1, 1, 0.05))
		DungeonLayout.Dir.UP:
			draw_rect(Rect2(0.0, 0.0, size.x, band), Color(1, 1, 1, 0.05))
		DungeonLayout.Dir.DOWN:
			draw_rect(Rect2(0.0, size.y - band, size.x, band), Color(1, 1, 1, 0.05))

## 封闭的左右边缘(没有出口): 贴着屏幕边画一道矮墙。
## 玩家本来就不能走出地面, 有了它看起来就不是撞上隐形墙。
func _draw_edge_wall(dir: int) -> void:
	var w := edge_wall_width
	if w <= 0.0:
		return
	var x := 0.0 if dir == DungeonLayout.Dir.LEFT else size.x - w
	var body := front_top.lightened(0.55)
	var h := size.y + edge_wall_rise
	draw_rect(Rect2(x, -edge_wall_rise, w, h), body)
	# 墙头(顶面)比墙身亮一点
	draw_rect(Rect2(x, -edge_wall_rise, w, 10.0), body.lightened(0.25))
	draw_rect(Rect2(x, -edge_wall_rise, w, h), body.darkened(0.45), false, 3.0)

## 第 index 扇门洞的中心(沿墙方向)换算到局部坐标: 左右门是 y, 上下门是 x
func _door_center_local(dir: int, index: int) -> float:
	if DungeonLayout.is_horizontal(dir):
		return door_center(dir, index) - global_position.y
	return door_center(dir, index) - global_position.x

func _draw_door(dir: int, index: int) -> void:
	var half := door_span * 0.5
	var c := _door_center_local(dir, index)
	if dir == DungeonLayout.Dir.DOWN:
		_draw_front_door(c, half)
		return
	# 左 / 右 / 上: 圆顶拱门。左右门的拱立在门洞靠前的一端, 上门的拱开在后墙正中。
	var foot := Vector2(c, 0.0)
	var width := door_span + 24.0
	var arch_w := 120.0   # 左右门的拱立在房间留白的那条带上(左右各 DungeonLayout.MARGIN_X 宽)
	match dir:
		DungeonLayout.Dir.LEFT:
			foot = Vector2(36.0 - DungeonLayout.MARGIN_X, c + half)
			width = arch_w
		DungeonLayout.Dir.RIGHT:
			foot = Vector2(size.x + DungeonLayout.MARGIN_X - 36.0, c + half)
			width = arch_w
	var height := 288.0   # 拱门和人物一样高, 顶在 y = 48(后墙脚下是 y = 336)
	_arch(foot, width, height, door_frame_color)
	var inner := foot + Vector2(0.0, -12.0)
	_arch(inner, width - 40.0, height - 24.0, Color("0b0d13"))
	if doors_locked:
		_arch(inner, width - 56.0, height - 34.0, door_locked_color)
		for i in 3:
			var bx := foot.x + float(i - 1) * (width - 60.0) * 0.5
			draw_line(Vector2(bx, foot.y - 8.0), Vector2(bx, foot.y - height + width * 0.5), Color("2a0f13", 0.9), 8.0)
		_draw_lock(foot + Vector2(0.0, -height * 0.45))
	else:
		_arch(inner, width - 56.0, height - 34.0, door_open_color)
		_draw_chevron(foot + Vector2(0.0, -height * 0.5), dir, door_arrow_color)
	# 门槛: 在地面上标出门洞范围
	var threshold := Color(1, 1, 1, 0.10)
	match dir:
		DungeonLayout.Dir.LEFT: draw_rect(Rect2(0.0, c - half, 44.0, door_span), threshold)
		DungeonLayout.Dir.RIGHT: draw_rect(Rect2(size.x - 44.0, c - half, 44.0, door_span), threshold)
		_: draw_rect(Rect2(c - half, 0.0, door_span, 44.0), threshold)

## 下门: 地台前立面上的一个开口(走下去), 画成带台阶的门洞
func _draw_front_door(c: float, half: float) -> void:
	var w := door_span + 24.0
	var frame := Rect2(c - w * 0.5, size.y, w, 88.0)
	draw_rect(frame, door_frame_color)
	var opening := frame.grow_individual(-20.0, 0.0, -20.0, -16.0)
	draw_rect(opening, Color("0b0d13"))
	for i in 3:
		var y := opening.position.y + opening.size.y * float(i + 1) / 4.0
		draw_line(Vector2(opening.position.x, y), Vector2(opening.end.x, y), Color(1, 1, 1, 0.12), 1.0)
	if doors_locked:
		draw_rect(opening, door_locked_color)
		for i in 3:
			var bx := opening.position.x + opening.size.x * float(i + 1) * 0.25
			draw_line(Vector2(bx, opening.position.y), Vector2(bx, opening.end.y), Color("2a0f13", 0.9), 8.0)
		_draw_lock(opening.get_center() + Vector2(0.0, -8.0))
	else:
		draw_rect(opening, door_open_color)
		_draw_chevron(opening.get_center(), DungeonLayout.Dir.DOWN, door_arrow_color)
	draw_rect(Rect2(c - half, size.y - 44.0, door_span, 44.0), Color(1, 1, 1, 0.10))

## 圆顶拱门: foot = 底边中心(局部坐标), width = 宽, height = 从底边往上多高
func _arch(foot: Vector2, width: float, height: float, color: Color) -> void:
	var hw := width * 0.5
	draw_rect(Rect2(foot.x - hw, foot.y - height + hw, width, height - hw), color)
	draw_circle(Vector2(foot.x, foot.y - height + hw), hw, color)

func _draw_lock(p: Vector2) -> void:
	var gold := Color("ffd96a")
	draw_rect(Rect2(p.x - 24.0, p.y - 8.0, 48.0, 38.0), Color("1a1206", 0.85))
	draw_rect(Rect2(p.x - 19.0, p.y - 3.0, 38.0, 27.0), gold)
	draw_arc(Vector2(p.x, p.y - 5.0), 16.0, PI, TAU, 14, gold, 7.0)

## 开着的门: 一个指向房间外的箭头
func _draw_chevron(p: Vector2, dir: int, color: Color) -> void:
	var a: Vector2
	var b: Vector2
	var c: Vector2
	match dir:
		DungeonLayout.Dir.LEFT:
			a = p + Vector2(18, -24)
			b = p + Vector2(-18, 0)
			c = p + Vector2(18, 24)
		DungeonLayout.Dir.RIGHT:
			a = p + Vector2(-18, -24)
			b = p + Vector2(18, 0)
			c = p + Vector2(-18, 24)
		DungeonLayout.Dir.UP:
			a = p + Vector2(-24, 18)
			b = p + Vector2(0, -18)
			c = p + Vector2(24, 18)
		_:
			a = p + Vector2(-24, -18)
			b = p + Vector2(0, 18)
			c = p + Vector2(24, -18)
	draw_polyline(PackedVector2Array([a, b, c]), color, 7.0)
