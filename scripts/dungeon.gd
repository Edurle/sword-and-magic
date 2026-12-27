class_name Dungeon
extends Node2D
## 地城: 随机生成连通的房间布局, 管理当前房间、门、房间切换和镜头。
## 房间占整数个单元(一个单元 = 一屏), 按单元格子排在世界里(左上角 = cell * ROOM_SIZE); 房间有大有小,
## 镜头在大房间里跟着人物走, 过门时在淡出后直接对准下一间的落点。布局见 DungeonLayout。
##
## 镜头(任务 61 的死区, 任务 120 起推拉): 规则在 CameraRig(Game.camera), 这里每帧报三件事——范围(这个房间占的几屏, 画面不出它)、
## 人物的脚底(镜头隔着死区 dead_zone 跟着他, 跳起来跟着往上)、现在是哪一档(_camera_mode: 进房间头 entry_hold 秒是探索, 稍近;
## 怪到了人物跟前是战斗, 多了是围攻, 有 Boss 是 Boss 战; 大房间里后两档拉远，退远降档时通知镜头缓推)。过门时由 cross_door 按落点和死区重新构图。
##
## 规则(和 DNF 一样):
##   - 房间里刷了怪时门上锁, 清空后开门
##   - 向外走到门槛后切换到门那边的房间, 玩家出现在对面那扇门的门里
##   - 清空过的房间再进去保持清空; 清空 Boss 房 = 通关
##
## 玩家节点由 Game 指定(这个地牢进入场景树之前), 进房间时会被挪进房间的 World 里(参与 Y 排序)。
## 城镇 / 地牢共用同一个玩家和同一个镜头, 都归 Game 管; 离开地牢时 Game 把整个地牢释放掉。

signal room_entered(cell: Vector2i, room: Room)
signal room_cleared(cell: Vector2i, room: Room)
signal dungeon_cleared
## 按布局重新开始了(进场景树的时候, 或者 build() 被调用): 清空过的房间、这一趟的记录都从头来。Game 听着它换一份新的 RunLog
signal rebuilt

## 一个单元(一屏)在世界上占的大小(= 视口大小)
const ROOM_SIZE := DungeonLayout.UNIT

@export_range(1, 64, 1) var room_count := 9
## 网格范围(单元数 x, y)。房间占 1 ~ 9 个单元, 所以要比房间数大不少
@export var grid_size := Vector2i(8, 6)
## 几个精英房 / 几个奇遇房(不含起点房和 Boss 房)
@export_range(0, 64, 1) var elite_rooms := 0
@export_range(0, 64, 1) var event_rooms := 0
## 布局种子: 0 = 每次随机; 固定值可以复现同一个地城
@export var rng_seed := 0
## 两个房间之间的转场时间(秒)
@export_range(0.0, 2.0, 0.01, "suffix:s") var slide_time := 0.3
## 镜头的死区(写在 dungeon.tscn): 以镜头中心为原点(y 向下为正)的一块, 人物的脚底落在这块里的时候镜头不动, 走出了才跟(见 CameraRig.follow_target)。
## 镜头放大(x1.2, 探索那一档)的时候整块按倍数缩小——人物在屏幕上的活动范围不变。F1 的调试绘制把它画出来。
##   横向 -240 ~ 240:  人物在屏幕 x = 400 ~ 880 之间走, 画面不横着挪, 离左右两边各留 400
##   竖向 -40 ~ 216:   不对称——人物 288 高、镜头对着脚底: 脚底最多到镜头中心上方 40, 再高头就出屏幕上沿了(没有死区的时候头在屏幕 y = 72,
##                     72 - 40 = 32); 最多到中心下方 216, 脚底落在屏幕 y = 576, 压不着底部那一排界面。
##                     高 256 = 一个单元的地面纵深: 在同一排格子里上下换格, 镜头一点不上下动
## 一屏大的房间里画面被房间夹住、镜头只在正中附近挪得动(推近了才有一点余地), 城镇的街区也是(它们用同一块, 见 PlaceMap)。
## 写成空的(全是 0)= 死区没有了, 一步不差地跟着(任务 61 之前的样子)
@export var dead_zone := Rect2(-240.0, -40.0, 480.0, 256.0)
## 进房间头这么多秒镜头停在探索那一档(稍近), 人物走近怪 / 怪走近人物之后才按跟前的怪推拉(CameraRig.ENGAGE_RANGE)。换房间的那一下
## 有一段"进来的时候稍近、开打了拉远"的节奏, 一屏的房间里怪一进来就都在跟前, 也看得到
@export_range(0.0, 3.0, 0.01, "suffix:s") var entry_hold := 0.5
@export var room_scene: PackedScene

## 以下几项在进入场景树之前由 Game 设置
## 玩家和镜头(Game 的)
var player: Player = null
var camera: CameraRig = null
## 这个地牢的定义(名字, 等级, 刷什么怪 ...); 单独测试布局时可以没有(那样的地牢里没有怪)
var def: GameData.DungeonDef = null
## 这个地牢的难度(怪物的等级 / 倍率, 经验和掉落的加成); null = 不按难度加强(测试 / 截图直接进地牢时)
var difficulty: GameData.DifficultyDef = null
## 进入场景树时先按它布置; null = 按 room_count / grid_size / rng_seed 随机生成
var initial_layout: DungeonLayout = null

var layout: DungeonLayout
## 当前房间(切换过程中已经指向新房间)
var room: Room = null
## 当前所在的房间的 id(左上角的单元格子)
var cell := Vector2i.ZERO
## 走过的房间 Vector2i -> true
var visited: Dictionary = {}
## 清空过的房间 Vector2i -> true
var cleared: Dictionary = {}
## 玩家进入当前房间时站的位置(死亡后在这里复活)
var player_entry := Vector2.ZERO
## 正在切换房间
var transitioning := false
## 进这个房间之后过了几帧(entry_hold 还没走完的时候镜头停在探索那一档, 见 _camera_mode)
var _entered_frames := 0
## 仅供镜头用，按怪物分别记住进入范围的状态。切房、离场、死亡后不延续。
var _camera_near: Dictionary[int, bool] = {}
## 上一帧还在跟前的活怪本帧退远了，和被消灭或移除分开。
var _camera_retreated := false
## 离开的房间里没捡的东西, 回到那个房间时原样放回地上: 格子 -> [{"stack": ItemStack, "at": 落点, "dropped": 是不是怪物掉的}]
## 金币堆记成 {"gold": 多少, "at": 落点}
var _leftovers: Dictionary = {}
## 每个房间刷怪的时候用了多少怪物值(格子 -> 点数): 房间清空以后再进来是重新建的, HUD 上还看得到它当初刷了多少
var _points: Dictionary = {}
## 每个奇遇房里事件的状态(格子 -> 一个字典: {"left": 还能用几次, "opened": 宝箱开过了}): 奇遇房一进来就是清空过的, 再进来别的都不重建,
## 事件得照上一次的样子——_build_room 把这里的字典交给房间, 房间里的东西直接改它(Room._place_event)。重新 build 的时候清掉(新的一趟)
var _event_states: Dictionary = {}

## build() 会 +1, 用来让中途被打断的切换协程作废
var _run_id := 0

func _ready() -> void:
	camera.make_current()
	var seed_value := rng_seed if rng_seed != 0 else randi()
	build(initial_layout if initial_layout != null else DungeonLayout.generate(room_count, grid_size, seed_value, elite_rooms, event_rooms))

func _physics_process(_delta: float) -> void:
	if room == null:
		return
	# 镜头: 画面不出房间(一屏大的房间 = 固定在房间正中); 人物在死区里走动的时候镜头不动; 按跟前的怪推拉
	camera.set_frame(room.frame())
	if transitioning:
		return
	_entered_frames += 1
	camera.follow(dead_zone, player)
	var situation := _camera_mode()
	camera.set_mode(situation, _camera_retreated)
	# 房间清空 -> 开门
	if not cleared.has(cell) and room.live_monster_count() == 0:
		_clear_room()
	# 玩家走进了开着的门洞 -> 切换房间
	var dir := _exit_dir()
	if dir >= 0:
		_travel(dir)

## 让镜头立刻对准 pos(不滑动), 跟着的那个点也挪过去(截图 / 测试用)。平时人物被直接挪到别处的时候镜头不会跟过去——
## 只挪到把他框回死区的边上(见 _physics_process / CameraRig.follow); 过门转场不走这里
func focus_on(pos: Vector2) -> void:
	camera.set_frame(room.frame())
	camera.focus_on(pos)

## 现在是哪一档(见 CameraRig 的文件头): 数人物跟前(进入 ENGAGE_RANGE 后，直到离开 RELEASE_RANGE)活着的怪——召出来的小弟也算——
## 里有没有 Boss、有几只, 交给 CameraRig.mode_of(围攻的缓冲区在那里)。进房间头 entry_hold 秒不算: 停在探索那一档
func _camera_mode() -> int:
	_camera_retreated = false
	if _entered_frames < int(ceil(entry_hold * 60.0)):
		_camera_near.clear()
		return CameraRig.Mode.EXPLORE
	var seen: Dictionary[int, bool] = {}
	var boss := false
	for m in room.monsters:
		if not is_instance_valid(m) or m.is_dead() or m.is_gone():
			continue
		var id := m.get_instance_id()
		var radius := CameraRig.RELEASE_RANGE if _camera_near.has(id) else CameraRig.ENGAGE_RANGE
		if m.global_position.distance_squared_to(player.global_position) <= radius * radius:
			seen[id] = true
			boss = boss or m.rank == Monster.Rank.BOSS
		elif _camera_near.has(id):
			_camera_retreated = true
	_camera_near = seen
	return CameraRig.mode_of(boss, seen.size(), camera.mode)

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
	_points.clear()
	_event_states.clear()
	transitioning = false
	player.input_locked = false
	cell = layout.start_cell
	visited[cell] = true
	room = _build_room(cell)
	_place_player(room, room.center)
	_entered_frames = 0
	focus_on(room.center)   # 镜头对着人物(起点房的正中)
	if Game.dev_mode:   # 开发模式(命令行带 -- --dev)才把布局打到控制台
		print("dungeon layout (seed %d):\n%s" % [layout.rng_seed, layout.to_ascii()])
	room_entered.emit(cell, room)
	rebuilt.emit()

## Boss 房清空过了 = 通关。只有一个房间的地城(起点房同时是 Boss 房, 不刷怪)一进来就是通关的
func is_cleared() -> bool:
	return layout != null and cleared.has(layout.boss_cell)

## 直接跳到某个房间(调试 / 截图 / 测试用): 镜头不滑动, 玩家站在这个房间第一扇门的落点上。
## unit = 这个房间里的任何一个单元格子
func jump_to(unit: Vector2i) -> void:
	var target := layout.room_at(unit) if layout != null else null
	if room == null or transitioning or target == null or target.cell == cell:
		return
	var c := target.cell
	var old := room
	cell = c
	visited[c] = true
	room = _build_room(c)
	var arrival := room.center
	var doors := layout.doors_from(c)
	if not doors.is_empty():
		arrival = room.arena.door_arrival(doors[0].dir, room.door_along(doors[0]))
	_place_player(room, arrival)
	_entered_frames = 0
	focus_on(arrival)
	_stash(old)
	old.queue_free()
	room_entered.emit(cell, room)

# ---------------------------------------------------------------- 切换房间
## 玩家是否走进了某个开着的门(脚底触线且向外走)。返回方向, 没有返回 -1。
func _exit_dir() -> int:
	return room.arena.exit_dir(player.global_position, player.exit_motion())

func _travel(dir: int) -> void:
	if transitioning or not room.arena.door_open(dir):
		return
	# 玩家在门洞里偏离门中心的距离带过去, 这边从哪扇门进去, 那边就从对面那扇门出来。
	# 布局里的门按网格坐标记, 所以先把人物的位置换算成网格坐标, 再找离它最近的那扇
	var horizontal := DungeonLayout.is_horizontal(dir)
	var across := player.global_position.y if horizontal else player.global_position.x
	var origin := room.global_position - Vector2(cell) * ROOM_SIZE   # 网格原点在世界里的位置
	var at := (across - (origin.y if horizontal else origin.x)) / (ROOM_SIZE.y if horizontal else ROOM_SIZE.x)
	var door := layout.door_through(cell, dir, at)
	if door == null:
		return   # 这个方向上没有门(人物走不走出去, 到不了这里)
	var along := room.door_along(door)
	if absf(across - along) > room.arena.door_span * 0.5:
		return   # 人不在那扇门的门洞里(只是位置被挪到了房间外面): 不算从门里走出来
	transitioning = true
	player.input_locked = true
	var run := _run_id
	var offset := across - along
	var old := room
	cell = door.to
	visited[cell] = true
	room = _build_room(cell)
	# 两边的门开在同一段公共边的正中间, 沿墙的位置一样: 对面离 along 最近的那扇就是
	var arrival := room.arena.door_arrival(DungeonLayout.opposite(dir), along)
	if horizontal:
		arrival.y += offset
		player.facing = -1 if dir == DungeonLayout.Dir.LEFT else 1
	else:
		arrival.x += offset
	var leaving := player.departure_image() if slide_time > 0.0 else null
	_place_player(room, arrival)
	_entered_frames = 0
	# 门内切换镜位，输入锁和到达通知仍由场地管理。
	camera.set_frame(room.frame())
	await camera.cross_door(arrival, dead_zone, slide_time)
	if is_instance_valid(leaving):
		leaving.queue_free()
	if run != _run_id:
		return   # 过门途中重新生成了布局
	_stash(old)
	old.queue_free()
	transitioning = false
	player.input_locked = false
	room_entered.emit(cell, room)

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
	if player != null and player.battle != null:
		player.battle.clear_environment(room.arena)
	room.arena.doors_locked = false
	room_cleared.emit(cell, room)
	if cell == layout.boss_cell:
		dungeon_cleared.emit()

func _build_room(c: Vector2i) -> Room:
	var r: Room = room_scene.instantiate()
	r.position = Vector2(c) * ROOM_SIZE
	r.def = def   # 房间按它掷自己的怪物组成(MonsterDB 生成)
	# 怪物按这个地牢的难度来: 等级 = 推荐等级 + 难度加的几级, 生命 / 攻击再乘难度给的倍率(Room._scale_monster)
	r.level = def.monster_level(difficulty) if def != null else 1
	r.difficulty = difficulty
	# 奇遇房的事件状态: 第一次建这个房间的时候给它一个空字典, 一直留到重新 build; 房间里的事件直接改它(见 Room._place_event)
	var plan := layout.room(c)
	if plan != null and plan.kind == RoomDef.Kind.EVENT:
		if not _event_states.has(c):
			_event_states[c] = {}
		r.event_state = _event_states[c]
	add_child(r)
	r.build(layout, c, _content_seed(c), not cleared.has(c))
	_mark_route(r)
	# 清空过的房间重新建的时候不刷怪: 把它当初用的怪物值还给它(HUD 显示用)
	if r.had_monsters:
		_points[c] = r.points_used
	r.points_used = int(_points.get(c, 0))
	_put_back(r)
	return r

## 优先照顾首章手摆房间的顺序。普通地城沿最短路径指向首领，等长时优先未探索的门。
## 在房间创建时算一次，包含支路折返和同一面墙上的不同出口。
func _mark_route(r: Room) -> void:
	if r.cell == layout.boss_cell or cleared.has(layout.boss_cell):
		return
	var distance := layout.distances_from(layout.boss_cell)
	var best := INF
	var chosen: DungeonLayout.Door
	for door in layout.doors_from(r.cell):
		if r.plan != null and r.plan.sequence >= 0 and layout.room(door.to).sequence == r.plan.sequence + 1:
			chosen = door
			break
		var cost := float(distance.get(door.to, INF)) + (0.5 if visited.has(door.to) else 0.0)
		if cost < best:
			chosen = door
			best = cost
	if chosen != null:
		r.arena.guide_index = r.arena.door_index(chosen.dir, r.door_along(chosen))
		r.arena.guide_dir = chosen.dir

## 离开房间之前: 把地上没捡的东西(物品 + 金币)记下来(连落点、是不是怪物掉的一起), 房间释放以后还找得回来。
## 落点记 landing_point: 还在飞的(弹出要 0.6 秒; 门边的怪刚死就走进门洞的话它还在半空)记它将要落到的地方, 不记此刻的位置——
## 放回去的是不飞的样子(ground_drop 的 place), 记半空中的位置的话回来它就悬在那儿了
func _stash(room: Room) -> void:
	var left: Array[Dictionary] = []
	for item in room.ground_items():
		left.append({"stack": item.stack, "at": item.landing_point(), "dropped": item.dropped})
	for pile in room.ground_gold():
		left.append({"gold": pile.amount, "at": pile.landing_point()})
	_leftovers[room.cell] = left

## 进了一个房间之后: 上次离开时留在地上的东西原样放回去(来路不变: 怪物掉的还是怪物掉的)
func _put_back(room: Room) -> void:
	var left: Array = _leftovers.get(room.cell, [])
	_leftovers.erase(room.cell)
	for entry: Dictionary in left:
		if entry.has("gold"):
			GroundGold.place(room.world, room.arena, entry["at"], int(entry["gold"]))
		else:
			GroundItem.place(room.world, room.arena, entry["at"], entry["stack"], bool(entry.get("dropped", false)))

## 每个房间的内容由 布局种子 + 格子坐标 决定: 同一个种子下重复生成结果一致
func _content_seed(c: Vector2i) -> int:
	return hash([layout.rng_seed, c.x, c.y])
