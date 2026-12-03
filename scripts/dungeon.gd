class_name Dungeon
extends Node2D
## 地城: 随机生成连通的房间布局, 管理当前房间、门、房间切换和镜头。
## 一个房间正好一屏, 按格子坐标排在世界里(左上角 = cell * ROOM_SIZE), 镜头在房间之间滑动切换。
##
## 规则(和 DNF 一样):
##   - 房间里刷了怪时四扇门上锁, 清空后开门
##   - 走进门洞(脚底越过地面边缘 Arena.door_trigger)后切换到相邻的房间, 玩家出现在对面的门里
##   - 清空过的房间再进去保持清空; 清空 Boss 房 = 通关
##
## 玩家节点由 Game 指定(这个地牢进入场景树之前), 进房间时会被挪进房间的 World 里(参与 Y 排序)。
## 城镇 / 地牢共用同一个玩家和同一个镜头, 都归 Game 管; 离开地牢时 Game 把整个地牢释放掉。

signal room_entered(cell: Vector2i, room: Room)
signal room_cleared(cell: Vector2i, room: Room)
signal dungeon_cleared

## 一个房间在世界里占的大小(= 视口大小)
const ROOM_SIZE := Vector2(1280, 720)

@export_range(1, 64, 1) var room_count := 9
## 房间可能出现的网格范围(格子数 x, y)
@export var grid_size := Vector2i(5, 5)
## 布局种子: 0 = 每次随机; 固定值可以复现同一个地城
@export var rng_seed := 0
## 镜头在两个房间之间滑动的时间(秒)
@export_range(0.0, 2.0, 0.01, "suffix:s") var slide_time := 0.3
@export var room_scene: PackedScene
@export var slime_scene: PackedScene
@export var ogre_scene: PackedScene

## 以下几项在进入场景树之前由 Game 设置
## 玩家和镜头(Game 的)
var player: Player = null
var camera: Camera2D = null
## 这个地牢的定义(名字, 等级 ...); 单独测试布局时可以没有
var def: GameData.DungeonDef = null
## 这个地牢的难度(怪物的等级 / 倍率, 经验和掉落的加成); null = 不按难度加强(测试 / 截图直接进地牢时)
var difficulty: GameData.DifficultyDef = null
## 进入场景树时先按它布置; null = 按 room_count / grid_size / rng_seed 随机生成
var initial_layout: DungeonLayout = null

var layout: DungeonLayout
## 当前房间(切换过程中已经指向新房间)
var room: Room = null
## 当前所在的格子
var cell := Vector2i.ZERO
## 走过的房间 Vector2i -> true
var visited: Dictionary = {}
## 清空过的房间 Vector2i -> true
var cleared: Dictionary = {}
## 玩家进入当前房间时站的位置(死亡后在这里复活)
var player_entry := Vector2.ZERO
## 正在切换房间
var transitioning := false
## 离开的房间里没捡的掉落物, 回到那个房间时原样放回地上: 格子 -> [{"stack": ItemStack, "at": 落点(世界坐标)}]
var _leftovers: Dictionary = {}

## build() 会 +1, 用来让中途被打断的切换协程作废
var _run_id := 0

func _ready() -> void:
	camera.make_current()
	build(initial_layout if initial_layout != null else DungeonLayout.generate(room_count, grid_size, rng_seed if rng_seed != 0 else randi()))

func _physics_process(_delta: float) -> void:
	if room == null or transitioning:
		return
	# 房间清空 -> 开门
	if not cleared.has(cell) and room.live_monster_count() == 0:
		_clear_room()
	# 玩家走进了开着的门洞 -> 切换房间
	var dir := _exit_dir()
	if dir >= 0:
		_travel(dir)

## 按布局重新开始: 释放旧房间, 把玩家放进起点房。地上没捡的东西一并清掉(和 DNF 一样, 重来一次就没了)。
## 可以传 DungeonLayout.generate(...) 的结果, 也可以传 from_cells(...) 手工摆的布局。
func build(p_layout: DungeonLayout) -> void:
	_run_id += 1
	for child in get_children():
		if child is Room:
			child.queue_free()
	room = null
	layout = p_layout
	visited.clear()
	cleared.clear()
	_leftovers.clear()
	transitioning = false
	player.input_locked = false
	cell = layout.start_cell
	visited[cell] = true
	room = _build_room(cell)
	_place_player(room, room.center)
	camera.global_position = room.position + ROOM_SIZE * 0.5
	print("dungeon layout (seed %d):\n%s" % [layout.rng_seed, layout.to_ascii()])
	room_entered.emit(cell, room)

## 直接跳到某个房间(调试 / 截图 / 测试用): 镜头不滑动, 玩家站在这个房间第一扇门的落点上
func jump_to(c: Vector2i) -> void:
	if room == null or transitioning or c == cell or not layout.has_cell(c):
		return
	var old := room
	cell = c
	visited[c] = true
	room = _build_room(c)
	var arrival := room.center
	for dir: int in DungeonLayout.DIRS:
		if layout.has_door(c, dir):
			arrival = room.arena.door_arrival(dir)
			break
	_place_player(room, arrival)
	camera.global_position = room.position + ROOM_SIZE * 0.5
	_stash(old)
	old.queue_free()
	room_entered.emit(cell, room)

# ---------------------------------------------------------------- 切换房间
## 玩家是否走进了某个开着的门(脚底越过了地面边缘的触发线)。返回方向, 没有返回 -1。
func _exit_dir() -> int:
	return room.arena.exit_dir(player.global_position)

func _travel(dir: int) -> void:
	if transitioning or not room.arena.door_open(dir):
		return
	transitioning = true
	player.input_locked = true
	var run := _run_id
	var arena := room.arena
	# 玩家在门洞里偏离门中心的距离带过去, 这边从哪条缝进去, 那边就从哪条缝出来
	var across := player.global_position.y if DungeonLayout.is_horizontal(dir) else player.global_position.x
	var offset := across - arena.door_center(dir)
	var old := room
	cell = layout.step(cell, dir)
	visited[cell] = true
	room = _build_room(cell)
	var arrival := room.arena.door_arrival(DungeonLayout.opposite(dir))
	if DungeonLayout.is_horizontal(dir):
		arrival.y += offset
		player.facing = -1 if dir == DungeonLayout.Dir.LEFT else 1
	else:
		arrival.x += offset
	_place_player(room, arrival)
	await _slide_to(room.position)
	if run != _run_id:
		return   # 滑动途中重新生成了布局
	_stash(old)
	old.queue_free()
	transitioning = false
	player.input_locked = false
	room_entered.emit(cell, room)

## 镜头从当前位置滑到 origin 处的房间
func _slide_to(origin: Vector2) -> void:
	var target := origin + ROOM_SIZE * 0.5
	if slide_time <= 0.0:
		camera.global_position = target
		return
	var tw := create_tween()
	tw.tween_property(camera, "global_position", target, slide_time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await tw.finished

## 把玩家挪进房间(参与 Y 排序), 更新它所在的场地
func _place_player(target: Room, pos: Vector2) -> void:
	if player.get_parent() != target.world:
		player.reparent(target.world)
	player.arena = target.arena
	player.global_position = pos
	player.velocity = Vector2.ZERO
	player.knockback = Vector2.ZERO
	player_entry = pos

func _clear_room() -> void:
	cleared[cell] = true
	room.arena.doors_locked = false
	room_cleared.emit(cell, room)
	if cell == layout.boss_cell:
		dungeon_cleared.emit()

func _build_room(c: Vector2i) -> Room:
	var r: Room = room_scene.instantiate()
	r.position = Vector2(c) * ROOM_SIZE
	r.slime_scene = slime_scene
	r.ogre_scene = ogre_scene
	# 怪物按这个地牢的难度来: 等级 = 推荐等级 + 难度加的几级, 生命 / 攻击再乘难度给的倍率(Room._scale_monster)
	r.level = def.monster_level(difficulty) if def != null else 1
	r.difficulty = difficulty
	add_child(r)
	r.build(layout, c, _content_seed(c), not cleared.has(c))
	_put_back(r)
	return r

## 离开房间之前: 把地上没捡的东西记下来(连落点一起), 房间释放以后还找得回来
func _stash(room: Room) -> void:
	var left: Array[Dictionary] = []
	for item in room.ground_items():
		left.append({"stack": item.stack, "at": item.global_position})
	_leftovers[room.cell] = left

## 进了一个房间之后: 上次离开时留在地上的东西原样放回去
func _put_back(room: Room) -> void:
	var left: Array = _leftovers.get(room.cell, [])
	_leftovers.erase(room.cell)
	for entry: Dictionary in left:
		GroundItem.place(room.world, room.arena, entry["at"], entry["stack"])

## 每个房间的内容由 布局种子 + 格子坐标 决定: 同一个种子下重复生成结果一致
func _content_seed(c: Vector2i) -> int:
	return hash([layout.rng_seed, c.x, c.y])
