class_name PlaceMap
extends Node2D
## 一张地图: 若干块连通的场地(Place), 按格子坐标排在世界里(左上角 = cell * Place.SIZE), 每块正好一屏。
## 管理当前所在的场地、场地之间的切换和镜头; 之于 Place, 相当于 Dungeon 之于 Room。现在只有城镇用它。
##
## 规则:
##   - 所有场地在 build() 时一次建好, 一直留着(屏幕外的 Godot 会自动剔除绘制)
##   - 玩家向外走到场地的门槛-> 换到相邻的场地，短暂淡出再显现，
##     玩家出现在对面那条边的里面; 横向换场地保留脚底的纵深, 纵向换场地保留脚底的横向位置。
##     对面的场地上没有对着的出口的走不过去(同 can_walk / 小地图上的连线; 读城镇配置的时候已经报过——TownDB)
##   - 后墙脚下的门(Portal)打开世界地图, 由 Game 处理
##
## 镜头(任务 120): 规则在 CameraRig(Game.camera), 这里每帧报三件事——范围(当前这块场地那一屏, 画面不出它)、人物的脚底
## (镜头隔着死区 DEAD_ZONE 跟着他, 和地牢同一个跟法; 街区只有一屏, 推近之后镜头只在正中附近挪得动)、哪一档(城镇里一直是探索, 镜头推到 x1.2:
## 人物占画面高度的 48%)。换街区时淡出，重新构图后显现，默认共用 0.3 秒。
##
## 玩家节点和镜头由 Game 指定(这张地图进入场景树之前), 进场地时玩家会被挪进场地的 World 里(参与 Y 排序)。

signal place_changed(cell: Vector2i, place: Place)

@export var place_scene: PackedScene
## 相邻场地之间的转场时间(秒)
@export_range(0.0, 2.0, 0.01, "suffix:s") var slide_time := 0.3
## 镜头的死区: 和地牢的(dungeon.tscn 的 dead_zone)是同一块, 见那边的说明和 CameraRig
const DEAD_ZONE := Rect2(-240.0, -40.0, 480.0, 256.0)

## 以下几项在进入场景树之前由 Game 设置
var def: GameData.MapDef = null
## 开局所在的场地
var start_cell := Vector2i.ZERO
## 玩家和镜头(Game 的)
var player: Player = null
var camera: CameraRig = null

var layout: DungeonLayout
var places: Array[Place] = []
## 当前所在的场地(切换过程中已经指向新场地)
var current: Place = null
## 当前所在的格子
var cell := Vector2i.ZERO
## 走过的场地 Vector2i -> true
var visited: Dictionary = {}
## 正在切换场地
var transitioning := false

var _by_cell: Dictionary = {}
## build() 会 +1, 用来让中途被打断的转场协程作废
var _run_id := 0

func _ready() -> void:
	camera.make_current()
	build(def if def != null else TownDB.start_town(), start_cell)

func _physics_process(_delta: float) -> void:
	if current == null or transitioning or player == null:
		return
	# 镜头: 隔着死区跟着人物, 画面不出这块场地, 探索那一档
	camera.set_frame(Rect2(current.position, Place.SIZE))
	camera.follow(DEAD_ZONE, player)
	camera.set_mode(CameraRig.Mode.EXPLORE)
	# input_locked: 切换地点的黑屏期间(Game 锁的)也不检查
	if player.input_locked:
		return
	# 玩家走出了某个出口 -> 换到相邻的场地
	var dir := current.exit_dir(player.global_position, player.exit_motion())
	if dir < 0 or current.exit_in(dir) == null:
		return
	_travel(dir)

## 按定义生成整张地图, 玩家站在 start 那块场地的开局位置。可以传自己摆的 MapDef(测试 / 固定关卡用)。
func build(p_def: GameData.MapDef, start: Vector2i) -> void:
	_run_id += 1
	for p in places:
		# 立刻移出场景树(不是只 queue_free): 里面的东西马上从 BattleSpace 注销
		remove_child(p)
		p.queue_free()
	def = p_def
	layout = def.layout
	places.clear()
	_by_cell.clear()
	visited.clear()
	transitioning = false
	if player != null:
		player.input_locked = false
	for place_def in def.places:
		var p: Place = place_scene.instantiate()
		p.def = place_def
		p.palette = def.palette
		p.gate_visual = def.portal
		add_child(p)
		places.append(p)
		_by_cell[place_def.cell] = p
	_check_exits()
	_link_hills()
	_enter(start)
	if player != null:
		_place_player(current, current.spawn_point())
	camera.set_frame(Rect2(current.position, Place.SIZE))
	camera.focus_on(player.global_position if player != null else current.center)
	place_changed.emit(cell, current)

func place_at(c: Vector2i) -> Place:
	return _by_cell.get(c)

## 把 c 设为当前场地(不动玩家)
func _enter(c: Vector2i) -> void:
	cell = c
	visited[c] = true
	current = place_at(c)

## 数据检查: 每个出口的那个方向上得有相邻的场地
func _check_exits() -> void:
	for p in places:
		for e in p.def.exits:
			if not layout.has_cell(DungeonLayout.step(p.cell, e.dir)):
				push_warning("PlaceMap: %s 的 %s 这条边上有出口, 但那里没有相邻的场地" % [p.def.id, e.dir])

## 从 c 这块场地朝 dir 走, 走不走得到相邻的场地: 那边得有场地, 而且**两边**的场地上都有这个方向的出口。
## 布局上的相邻只看格子(DungeonLayout.from_cells), 出口是每块场地自己配的(PlaceDef.exits): 只有一边有出口的走不过去。
## 规则在 GameData.MapDef.can_walk(读城镇配置时也按它检查连通); 小地图按它连线(TownMap)
func can_walk(c: Vector2i, dir: int) -> bool:
	return def != null and def.can_walk(c, dir)

## 远山衔接: 左右相邻的场地一样深时, 山影往那边多画一截, 镜头滑过去时交界处接得上(Arena.HILLS_BLEED)。
## 深度不同的话两边各自在自己的屏幕边落到地平线, 不延伸(更浅的那边延伸过去会盖住更深那边的地面)。
func _link_hills() -> void:
	for p in places:
		p.arena.hills_bleed_left = _hills_bleed(p, DungeonLayout.Dir.LEFT)
		p.arena.hills_bleed_right = _hills_bleed(p, DungeonLayout.Dir.RIGHT)

func _hills_bleed(p: Place, dir: int) -> float:
	var n := place_at(DungeonLayout.step(p.cell, dir))
	if n == null or n.arena.position.y != p.arena.position.y:
		return 0.0
	return Arena.HILLS_BLEED

# ---------------------------------------------------------------- 切换场地
func _travel(dir: int) -> void:
	var next := DungeonLayout.step(cell, dir)
	if transitioning or not can_walk(cell, dir):   # 那边得有场地, 而且两边的场地上都有这个方向的出口(见 can_walk)
		return
	transitioning = true
	player.input_locked = true
	var run := _run_id
	# 横向换场地保留脚底的纵深, 纵向换场地保留脚底的横向位置; 落点由新场地那条边的范围和它的地面决定
	var across := player.global_position.y if DungeonLayout.is_horizontal(dir) else player.global_position.x
	_enter(next)
	var leaving := player.departure_image() if slide_time > 0.0 else null
	_place_player(current, current.arrival_from(DungeonLayout.opposite(dir), across))
	if DungeonLayout.is_horizontal(dir):
		player.facing = -1 if dir == DungeonLayout.Dir.LEFT else 1
	# 门内切换镜位，输入锁和到达通知仍由场地管理。
	camera.set_frame(Rect2(current.position, Place.SIZE))
	await camera.cross_door(player.global_position, DEAD_ZONE, slide_time)
	if is_instance_valid(leaving):
		leaving.queue_free()
	if run != _run_id:
		return   # 过门途中重新生成了地图
	transitioning = false
	player.input_locked = false
	place_changed.emit(cell, current)

## 把玩家挪进场地(参与 Y 排序), 更新它所在的场地
func _place_player(target: Place, pos: Vector2) -> void:
	if player.get_parent() != target.world:
		player.reparent(target.world)
	player.arena = target.arena
	player.global_position = pos
	player.velocity = Vector2.ZERO
	player.knockback = Vector2.ZERO

## 直接跳到某块场地(调试 / 截图 / 测试用): 镜头不滑动, 玩家站在这块场地的开局位置
func jump_to(c: Vector2i) -> void:
	if current == null or transitioning or c == cell or not layout.has_cell(c):
		return
	_enter(c)
	_place_player(current, current.spawn_point())
	camera.set_frame(Rect2(current.position, Place.SIZE))
	camera.focus_on(player.global_position)
	place_changed.emit(cell, current)
