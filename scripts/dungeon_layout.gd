class_name DungeonLayout
extends RefCounted
## 地城布局: 单元网格上的一组矩形房间和它们之间的门。纯数据, 不依赖场景节点, 生成算法可以单独测试。
##
## 房间怎么连(任务 62): 每个房间有一个锚格(RoomDef.anchor_cell), 门只开在锚格相邻(上下左右)的两个房间之间。
## 把每个房间画成它锚格上的一个方块就是小地图(map_bounds, Minimap): 一格一个房间, 相通的房间边对着边, 连线横平竖直。
##   - 一个单元 = 一屏(UNIT)。房间占整数个单元, 是矩形, 1 ~ 9 个(每边最多 MAX_SIDE 个):
##     Boss 房固定 BOSS_SIZE(6 个单元, 两行), 奇遇房 / 起点房固定 1 个单元, 其余的形状随机(见 SHAPES)
##   - 每个房间用左上角那个单元的格子当 id(RoomDef.cell), cells 里存的就是各个房间的 id
##   - 生成是两步(generate): 先长一张一格一个房间的图(和 DNF 的房间图一样), 再让房间从锚格往没有门的方向长成矩形。
##     房间不能越过邻居的锚格(越过去就得压到它), 所以走廊里的房间是窄长的, 拐角 / 尽头的房间才长得成大房间
##   - 门开在两个房间公共边的正中间, 门洞落在两边的地面上; 一个方向最多一扇。两个房间贴着但锚格不相邻 = 中间是墙, 走不过去
##
## 房间用格子坐标 Vector2i 表示(x 向右, y 向下)。to_ascii() 一个单元一个字符, 同一个房间的字符相同
## (普通房按放进去的顺序编号, S = 起点房, B = Boss 房, E = 精英房, ! = 奇遇房, . = 空)。
## 下面是 generate(9 个房间, 8 x 6 的网格, 种子 11, 1 个精英房, 1 个奇遇房)的一份结果, 右边是它的小地图(锚格):
##   S1EE....        S#E.
##   .1222...        ..#.
##   3334555.        ..###
##   3334!BBB        ....!B
##   ...4.BBB
## 1 号房(1 x 2)夹在起点房和精英房之间, 锚格的左右都是门, 只能往下长; 3 号房在拐角上, 长成了 3 x 2。
## 3 号房的上边挨着 1 号房的下半截, 但两个锚格 (2, 2) 和 (1, 0) 不相邻: 那里是墙, 走不过去
##
## 城镇的街区也用它(每个街区是一个 1 x 1 的房间, 见 GameData.MapDef 和 PlaceMap)。

enum Dir { LEFT, RIGHT, UP, DOWN }

const DIRS := [Dir.LEFT, Dir.RIGHT, Dir.UP, Dir.DOWN]

## 一个单元在世界上占的像素(= 视口大小)
const UNIT := Vector2(1280, 720)
## 一个单元里地面的范围: 左右各留 MARGIN_X, 后墙 WALL_DEPTH, 前立面和它下面 FRONT_DEPTH(一屏的房间地面 1088 x 256)。
## Room 按它铺地面; 门也要开在地面上(_link)
const MARGIN_X := 96.0
const WALL_DEPTH := 336.0
const FRONT_DEPTH := 128.0
## 一个房间几个单元
const MIN_UNITS := 1
const MAX_UNITS := 9
## 房间每边最多几个单元(再长了要走好多屏才到门)
const MAX_SIDE := 3
## Boss 房: 6 个单元, 两行(3 宽 x 2 深)
const BOSS_SIZE := Vector2i(3, 2)
## 网格连 3 x 2 都放不下时依次退让的形状
const BOSS_FALLBACK := [Vector2i(2, 3), Vector2i(2, 2), Vector2i(2, 1), Vector2i(1, 2), Vector2i(1, 1)]
## 房间从锚格长成矩形时挑的形状, 按面积从小到大
const SHAPES := [Vector2i(1, 1), Vector2i(1, 2), Vector2i(2, 1), Vector2i(1, 3), Vector2i(3, 1), Vector2i(2, 2), Vector2i(2, 3), Vector2i(3, 2), Vector2i(3, 3)]
## 退一步重长时, 一步最多换几个格子试
const BACKTRACK := 4
## 一种开局里最多长几次格子(含退一步重长的; 长不完就换下一个开局, 别在一种开局里一直搜)。25 个房间的地城主路 + 分支
## 一共才长 23 个格子, 60 够退好几步
const OPENING_NODES := 60
## 整个搜索最多长几次格子(哪种开局都长不完的地城别搜太久: 不然就兜底)
const SEARCH_NODES := 400
## 每一档的开局最多试几个
const OPENINGS := 12
## 随机挑一种开局最多挑几次(不行的开局不算, 见 _sample_opening)
const OPENING_TRIES := 16
## 主路挑下一格的权重(_walk), 按这一格离留给 Boss 房的位置的最短距离和现在这一格比: 挨着它的(主路的尽头) / 近一步的 /
## 不远不近的(横着绕) / 远一步的。横着绕的、远一步的也有, 主路才拐弯——房间图不只是一条直线, 拐角处才长得成大房间
const WALK_TO_END := 5
const WALK_NEAR := 4
const WALK_SIDE := 2
const WALK_AWAY := 1
## 生成过程中留给 Boss 房的单元在 _units 里的记号(不是房间)
const RESERVED := Vector2i(-32768, -32768)
## 普通房在字符图上的记号, 按放进去的顺序循环用
const MARKS := "123456789abcdefghijklmnopqrstuvwxyz"

## 两个房间之间的一扇门。
##   from  这扇门在哪个房间的一条边上(房间的 id); dir = 在 from 的哪条边上; to = 通向哪个房间(它的 id)。
##         to 的锚格和 from 的锚格相邻(手工加的门除外, 见 add_door)
##   at    门洞中心沿墙方向的位置, 单元坐标(左右门是 y, 上下门是 x), 按网格算、不按房间算(可以是负的 / 小数)。
##         开在两个房间公共边的正中间, 并且落在两边的地面上(_link)。
##         两边的房间各记一扇, 位置相同, 所以从这边进去、从那边出来是对齐的(along_world 换算成像素)
class Door:
	var from := Vector2i.ZERO
	var to := Vector2i.ZERO
	var dir: int = DungeonLayout.Dir.LEFT
	var at := 0.0

	func _init(p_from: Vector2i, p_to: Vector2i, p_dir: int, p_at: float) -> void:
		from = p_from
		to = p_to
		dir = p_dir
		at = p_at

	## 门洞中心沿墙方向的位置: 单元坐标 -> 像素(相对网格的原点; 左右门是 y, 上下门是 x)
	func along_world() -> float:
		return DungeonLayout.along_world(dir, at)

var grid_size := Vector2i(5, 5)
## 各个房间的 id(左上角的格子), 顺序 = 放进去的顺序
var cells: Array[Vector2i] = []
var start_cell := Vector2i.ZERO
var boss_cell := Vector2i.ZERO
var rng_seed := 0

## 房间的 id -> RoomDef
var _rooms: Dictionary = {}
## 单元格子 -> 占着它的房间的 id
var _units: Dictionary = {}
## 房间的 id -> Array[Door](按方向、位置排好)
var _doors: Dictionary = {}

# 生成过程中的状态(_pave / _grow_free)
## 留给 Boss 房的位置(空矩形 = 没留)。留了的话只许主路的尽头挨着它(Boss 房只有这一个邻居)
var _spot := Rect2i()

## 生成的时候留着位置的长法没成(网格太小 / 太挤), 用的是 _grow_free。只读
var fell_back := false

# ---------------------------------------------------------------- 生成
## 生成时的一种开局: 起点房放在哪, 留给 Boss 房的位置在哪
class Opening:
	var start := Vector2i.ZERO
	var spot := Rect2i()

## 随机生成一个布局: room_count 个房间(含起点房和 Boss 房), elite_rooms 个精英房, event_rooms 个奇遇房。
##   1. 开局: 起点房(1 x 1)贴着网格的一条边, 留给 Boss 房的位置贴着对面那条边(3 x 2), 地城从这一头走到那一头。
##      这样的开局随机挑, 不够得着的不要(中间的格子接不上两头, 见 _reach / _in_reach)
##   2. 先长格子(_pave), 每个房间一格, 锚格相邻的才相通:
##      先铺一条主路(_walk): 从起点房一格一格走到留给 Boss 房的位置旁, 偏向朝它走, 也横着绕——所以有拐弯;
##      剩下的名额当分支(_branch)从已有的格子往外长, 深度不超过主路的尽头。只许主路的尽头挨着起点房 / Boss 房的位置(两头都是尽头),
##      这样 Boss 房比别的每一间都深, 从起点走过去它也是最后才到的那一间
##   3. 这个开局长不完(主路走不到 / 分支放不下)就退一步换一格重长, 试遍了换下一个开局。
##   4. 对面那条边上的位置试遍了还不行(地城太小、跨不到对面那条边), 再试别处够得着的位置。
##      哪儿都不行就不留位置随便长(_grow_free: 网格很小、很挤的时候, fell_back = true)
##   5. 房间从锚格长成矩形(_grow_rooms): 形状从 SHAPES 里挑, 大的权重高、放不下的不挑。起点房 / 奇遇房一格不动,
##      Boss 房是留给它的那一块(锚格挨着最后一个房间)
##   6. 按锚格算门(_link), 剩下的房间里随机挑几个当精英房
## 网格放满了会提前停下(房间数不到 room_count)。网格放不下 3 x 2 时 Boss 房用小一点的形状(BOSS_FALLBACK)。
## 只有一个房间的地城: 它既是起点也是 Boss 房。elite_rooms / event_rooms 超出能放的个数时有多少放多少。
static func generate(room_count: int, p_grid_size: Vector2i, seed_value: int, elite_rooms := 0, event_rooms := 0) -> DungeonLayout:
	var want := maxi(1, room_count)
	var grid := p_grid_size.max(Vector2i.ONE)
	var layout := _search(want, grid, seed_value, elite_rooms, event_rooms)
	if layout == null:
		layout = _grow_free(want, grid, seed_value, elite_rooms, event_rooms)
		layout.fell_back = true
	layout.rng_seed = seed_value
	return layout

## 挑 count 个"第几个长出来的房间"当奇遇房: 下标从 first 起一共 slots 个名额, 随机挑(返回下标的集合)
static func _event_order(rng: RandomNumberGenerator, first: int, slots: int, count: int) -> Dictionary:
	var order: Array[int] = []
	for i in slots:
		order.append(first + i)
	for i in mini(count, order.size()):
		var j := rng.randi_range(i, order.size() - 1)
		var tmp := order[i]
		order[i] = order[j]
		order[j] = tmp
	var picked := {}
	for i in mini(count, order.size()):
		picked[order[i]] = true
	return picked

## 留着位置的长法(见 generate): 逐个开局试, 直到长出一个"Boss 房比别的每一间都深"的地城。都试遍了返回 null
static func _search(want: int, grid: Vector2i, seed_value: int, elite_rooms: int, event_rooms: int) -> DungeonLayout:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var shape := _boss_shape_in(grid)
	# 只有一个房间: 贴着随机一条边放 Boss 房
	if want == 1:
		var spots: Array[Vector2i] = []
		for side: int in DIRS:
			for p in _edge_spots(grid, side, shape):
				if not spots.has(p):
					spots.append(p)
		var at: Vector2i = spots[rng.randi_range(0, spots.size() - 1)]
		var one := DungeonLayout.new()
		one.grid_size = grid
		one.rng_seed = seed_value
		one.add_room(RoomDef.new(at, shape, RoomDef.Kind.BOSS))
		one.start_cell = at
		one.boss_cell = at
		return one
	var is_event := _event_order(rng, 0, want - 2, event_rooms)
	var budget := [SEARCH_NODES]   # 整个搜索还剩几次"长一个房间"
	# 第一档: Boss 房的位置贴着对面那条边; 都不行再试别处够得着的位置
	for tier in 2:
		for i in OPENINGS:
			var o := _sample_opening(want, grid, shape, rng, tier == 0, _reach(want - 2) + 1)
			if o == null:
				break
			var layout := _try_opening(want, grid, shape, seed_value, o, is_event, rng, budget)
			if layout != null:
				layout._pick_elites(rng, elite_rooms)
				return layout
			if budget[0] <= 0:
				break
	return null

## 随机挑一种开局。across = true: 起点房贴着网格随机一条边, 留给 Boss 房的位置贴着对面那条边(只有两个房间的地城:
## 同一条边上、挨着起点房); across = false: 起点房照旧贴边, 留给 Boss 房的位置在网格里别的地方随机挑。
## 先随机挑一个起点房, 再在它的位置里随机挑一个够得着的(剩下的名额接得上, 见 _reach / _in_reach; 起点房比"挨着已有房间的
## 一格"又远一步, 所以传进来的 reach 多 1: reach = 剩下的名额数)。
## 不行的位置不算: 压着起点房的、两个房间的地城里不挨着起点房的、三个房间以上却挨着起点房的(那样起点房 / Boss 房
## 各有两扇门, 两头都不是尽头了)。换了 OPENING_TRIES 个起点房都挑不出来返回 null
static func _sample_opening(want: int, grid: Vector2i, shape: Vector2i, rng: RandomNumberGenerator, across: bool, reach: int) -> Opening:
	for attempt in OPENING_TRIES:
		var side := rng.randi_range(0, 3)
		var starts := _edge_cells(grid, side)
		var start := starts[rng.randi_range(0, starts.size() - 1)]
		var spots := _edge_spots(grid, side if want == 2 else opposite(side), shape) if across else _all_spots(grid, shape)
		var ok: Array[Vector2i] = []
		for p in spots:
			var spot := Rect2i(p, shape)
			if spot.has_point(start) or not _in_reach(start, spot, reach) or (_gap(start, spot) == 0) != (want == 2):
				continue
			if not across and _across(grid, start, spot):
				continue   # 贴着对面那条边的在第一档里
			ok.append(p)
		if ok.is_empty():
			continue
		var o := Opening.new()
		o.start = start
		o.spot = Rect2i(ok[rng.randi_range(0, ok.size() - 1)], shape)
		return o
	return null

## 从挨着已有房间的一格出发, 剩下的 count 个名额最多够得着多远的目标(留给 Boss 房的位置)。长格子的时候每个房间都是一格:
## 中间的格子让间隔缩短 1, 最后一间得紧挨着目标——所以 count 个名额最多跨过 count - 1 个空单元
static func _reach(count: int) -> int:
	return maxi(0, count - 1)

## 从 from 这一格出发, 剩下的名额(见 _reach)够不够得着 target(留给 Boss 房的位置): 两个方向加起来的间隔(几个空单元,
## 四个方向一样算)不超过它够得着的距离
static func _in_reach(from: Vector2i, target: Rect2i, reach: int) -> bool:
	return _gap(from, target) <= reach

## 按一种开局长一个地城: 从起点房往留给 Boss 房的位置长 want - 2 个格子(_pave: 一条主路 + 分支), 把 Boss 房放进
## 留出的位置(它的锚格挨着主路的尽头), 再让房间从锚格长成矩形(_grow_rooms)、按锚格算门。长不完返回 null
static func _try_opening(want: int, grid: Vector2i, shape: Vector2i, seed_value: int, o: Opening, is_event: Dictionary, rng: RandomNumberGenerator, budget: Array) -> DungeonLayout:
	var layout := DungeonLayout.new()
	layout.grid_size = grid
	layout.rng_seed = seed_value
	layout.add_room(RoomDef.new(o.start, Vector2i.ONE, RoomDef.Kind.START), false)
	layout.start_cell = o.start
	# 留给 Boss 房的位置只许主路的尽头挨着: 从起点走过去, Boss 房永远是最后才到的那一间
	layout._spot = o.spot
	for y in range(o.spot.position.y, o.spot.end.y):
		for x in range(o.spot.position.x, o.spot.end.x):
			layout._units[Vector2i(x, y)] = RESERVED
	# 这时每个房间都是一格, 房间的 id 就是它的锚格
	var ends: Array[Vector2i] = [o.start]
	if not layout._pave(rng, want - 2, is_event, budget, [0], OPENING_NODES, ends):
		return null
	var boss := RoomDef.new(o.spot.position, shape, RoomDef.Kind.BOSS, _anchor_toward(o.spot, ends[0]))
	layout.add_room(boss, false)
	layout.boss_cell = o.spot.position
	layout._spot = Rect2i()
	layout._grow_rooms(rng)
	layout._rekey()
	layout._link()
	return layout

## 留给 Boss 房的那一块(spot)里, 挨着格子 beside 的那个单元相对 spot 左上角的偏移(beside 在 spot 的外面、和它共边)
static func _anchor_toward(spot: Rect2i, beside: Vector2i) -> Vector2i:
	var at := beside
	if at.x < spot.position.x:
		at.x = spot.position.x
	elif at.x >= spot.end.x:
		at.x = spot.end.x - 1
	if at.y < spot.position.y:
		at.y = spot.position.y
	elif at.y >= spot.end.y:
		at.y = spot.end.y - 1
	return at - spot.position

## 贴着网格 side 这条边的格子(角上的格子两条边都有)
static func _edge_cells(grid: Vector2i, side: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	match side:
		Dir.UP:
			for x in grid.x:
				result.append(Vector2i(x, 0))
		Dir.DOWN:
			for x in grid.x:
				result.append(Vector2i(x, grid.y - 1))
		Dir.LEFT:
			for y in grid.y:
				result.append(Vector2i(0, y))
		_:
			for y in grid.y:
				result.append(Vector2i(grid.x - 1, y))
	return result

## 网格里 shape 大小的房间放得下的所有位置(左上角的格子)
static func _all_spots(grid: Vector2i, shape: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in grid.y - shape.y + 1:
		for x in grid.x - shape.x + 1:
			result.append(Vector2i(x, y))
	return result

## 贴着网格 side 这条边放一个 shape 大小的房间, 它的左上角可以放在哪些格子(放不下是空的)
static func _edge_spots(grid: Vector2i, side: int, shape: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var free := grid - shape   # 左上角能放的范围
	if free.x < 0 or free.y < 0:
		return result
	match side:
		Dir.UP:
			for x in free.x + 1:
				result.append(Vector2i(x, 0))
		Dir.DOWN:
			for x in free.x + 1:
				result.append(Vector2i(x, free.y))
		Dir.LEFT:
			for y in free.y + 1:
				result.append(Vector2i(0, y))
		_:
			for y in free.y + 1:
				result.append(Vector2i(free.x, y))
	return result

## 起点房在网格的一条边上、rect 贴着对面那条边(角上的起点房: 对面两条边都算)
static func _across(grid: Vector2i, start: Vector2i, rect: Rect2i) -> bool:
	return (start.x == 0 and rect.end.x == grid.x) or (start.x == grid.x - 1 and rect.position.x == 0) \
		or (start.y == 0 and rect.end.y == grid.y) or (start.y == grid.y - 1 and rect.position.y == 0)

## 不留位置的长法(留着位置的长法哪种开局都长不出来时才用): 正中放一个房间, 别的格子从它往外长;
## 门最少的房间里挑离正中最远的当起点房; 最后把 Boss 房放到离起点房最远的空位上(锚格挨着离起点房最远的那间)。
## 哪儿都放不下时, 离起点房最远的那个房间改成 Boss 房(大小不变)。放完房间再从锚格长成矩形(_grow_rooms)
static func _grow_free(want: int, grid: Vector2i, seed_value: int, elite_rooms: int, event_rooms: int) -> DungeonLayout:
	var layout := DungeonLayout.new()
	layout.grid_size = grid
	layout.rng_seed = seed_value
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var hub := (grid - Vector2i.ONE) / 2
	if want > 1:
		layout.add_room(RoomDef.new(hub))
		var is_event := _event_order(rng, 0, want - 2, event_rooms)
		while layout.room_count() < want - 1:
			var grown: RoomDef = layout._grow_one(rng, is_event.has(layout.room_count() - 1), _order(layout._frontier(), rng))
			if grown == null:
				break   # 网格放满了
			layout.add_room(grown)
		# 这时每个房间都是一格, 门就是格子之间的相邻
		layout._pick_start(rng, hub)
		layout._place_boss(rng)
		layout._grow_rooms(rng)
		layout._rekey()
		layout._link()
	else:
		layout.add_room(RoomDef.new(hub, _boss_shape_in(grid), RoomDef.Kind.BOSS))
		layout.start_cell = hub
		layout.boss_cell = hub
	layout._pick_elites(rng, elite_rooms)
	return layout

## 网格放得下的 Boss 房的形状: 先 3 x 2, 再往小的退让
static func _boss_shape_in(grid: Vector2i) -> Vector2i:
	for shape: Vector2i in [BOSS_SIZE] + BOSS_FALLBACK:
		if shape.x <= grid.x and shape.y <= grid.y:
			return shape
	return Vector2i.ONE

## 把 Boss 房放到一个空位上(不检查是不是已经有 Boss 房了): 形状先 3 x 2, 这种放不下再退让;
## 必须挨着已有的房间(这时都是一格), 其中离起点房最远的; 尽量不挨着起点房。哪儿都放不下时把离起点房最远的房间改成 Boss 房。
## Boss 房的锚格是这块空位里挨着"离起点房最远的那间"的单元: 门只开在它们两个之间, 别的房间贴着它也是墙
func _place_boss(rng: RandomNumberGenerator) -> void:
	var from_start := distances_from(start_cell)
	for shape: Vector2i in [BOSS_SIZE] + BOSS_FALLBACK:
		if shape.x > grid_size.x or shape.y > grid_size.y:
			continue
		var best := -1
		var pool: Array[Rect2i] = []
		var beside: Array[Rect2i] = []   # 挨着起点房的
		for y in grid_size.y - shape.y + 1:
			for x in grid_size.x - shape.x + 1:
				var r := Rect2i(Vector2i(x, y), shape)
				if not _fits(r):
					continue
				var near := _touching(r)
				if near.is_empty():
					continue
				var far := -1
				for c in near:
					far = maxi(far, int(from_start.get(c, 0)))
				if near.has(start_cell):
					beside.append(r)
					continue
				if far > best:
					best = far
					pool.clear()
				if far == best:
					pool.append(r)
		if pool.is_empty():
			pool = beside
		if not pool.is_empty():
			var at: Rect2i = pool[rng.randi_range(0, pool.size() - 1)]
			var who := Vector2i.ZERO
			var far := -1
			for c in _touching(at):
				if int(from_start.get(c, 0)) > far:
					far = int(from_start.get(c, 0))
					who = c
			add_room(RoomDef.new(at.position, shape, RoomDef.Kind.BOSS, _anchor_toward(at, who)))
			boss_cell = at.position
			return
	# 没有空位了: 离起点房最远的房间改成 Boss 房
	var farthest := farthest_from(start_cell)
	boss_cell = farthest[rng.randi_range(0, farthest.size() - 1)]
	_rooms[boss_cell].kind = RoomDef.Kind.BOSS

## 能长的地方 = 挨着已有房间的空单元(留给 Boss 房的单元不算房间, 光挨着它不算), 越空的地方重复得越多(权重 = 4 - 相邻已有房间的单元数);
## 留了 Boss 房的位置时, 离它越近的重复得越多。_branch / _grow_one 按它随机排次序(_order), 每个单元各出现一次
func _frontier() -> Array[Vector2i]:
	var pool: Array[Vector2i] = []
	for y in grid_size.y:
		for x in grid_size.x:
			var c := Vector2i(x, y)
			if _units.has(c):
				continue
			var n := 0
			for dir: int in DIRS:
				if _rooms.has(_units.get(step(c, dir))):
					n += 1
			if n == 0:
				continue   # 不挨着已有房间的不算(留给 Boss 房的单元不算房间)
			var w := 4 - n
			if _spot != Rect2i():
				w *= 3 + 6 / (1 + _gap(c, _spot))
			for i in w:
				pool.append(c)
	return pool

## 单元 c 和矩形 r 隔着几个单元(挨着是 0)
static func _gap(c: Vector2i, r: Rect2i) -> int:
	var gap := _gap_xy(c, r)
	return gap.x + gap.y

## 单元 c 和矩形 r 在 x / y 两个方向上各隔着几个单元(挨着是 0)
static func _gap_xy(c: Vector2i, r: Rect2i) -> Vector2i:
	return Vector2i(maxi(0, maxi(r.position.x - c.x - 1, c.x - r.end.x)), maxi(0, maxi(r.position.y - c.y - 1, c.y - r.end.y)))

## 两个矩形是不是共着一条单元边(隔着一条边相邻; 只挨着角不算)
static func _shares_edge(a: Rect2i, b: Rect2i) -> bool:
	var across_x := a.position.x < b.end.x and b.position.x < a.end.x
	var across_y := a.position.y < b.end.y and b.position.y < a.end.y
	return (across_x and (a.end.y == b.position.y or b.end.y == a.position.y)) \
		or (across_y and (a.end.x == b.position.x or b.end.x == a.position.x))

## 和 rect 共着一条边的房间(id)
func _touching(rect: Rect2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for c in cells:
		if _shares_edge(_rooms[c].rect(), rect):
			result.append(c)
	return result

## rect 这块地方是不是在网格里、没被占着
func _fits(rect: Rect2i) -> bool:
	if not in_grid(rect.position) or not in_grid(rect.end - Vector2i.ONE):
		return false
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if _units.has(Vector2i(x, y)):
				return false
	return true

## pool(能长的地方, _frontier: 同一个单元重复几次就是权重几)里的单元各出现一次, 按权重随机排个次序:
## 重复得越多的越容易排在前面
static func _order(pool: Array[Vector2i], rng: RandomNumberGenerator) -> Array[Vector2i]:
	var mix: Array[Vector2i] = []
	mix.assign(pool)
	for i in range(mix.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := mix[i]
		mix[i] = mix[j]
		mix[j] = tmp
	var seen := {}
	var result: Array[Vector2i] = []
	for v in mix:
		if not seen.has(v):
			seen[v] = true
			result.append(v)
	return result

## 往外长一个格子(不留位置的长法用): order(_order)里的单元从前往后找一个放得下的。event = 奇遇房。
## 哪儿都放不下返回 null
func _grow_one(rng: RandomNumberGenerator, event: bool, order: Array[Vector2i]) -> RoomDef:
	for v in order:
		if _fits(Rect2i(v, Vector2i.ONE)):
			return RoomDef.new(v, Vector2i.ONE, RoomDef.Kind.EVENT if event else RoomDef.Kind.NORMAL)
	return null

## 第二步: 房间从锚格长成矩形。起点房 / 奇遇房 / Boss 房不动; 别的每个房间在放得下的形状里挑一个——大的权重是它的单元数
## (放不下大的时候自然换成小的); 摆法随机。矩形要包着锚格、在网格里、不压别的房间; 按放进来的顺序一个一个长, 先长的先占地方。
## 长完房间的 id(左上角)变了, 由 _rekey 换掉; 门在这之后才算(_link)
func _grow_rooms(rng: RandomNumberGenerator) -> void:
	for c in cells:
		var r: RoomDef = _rooms[c]
		if r.kind == RoomDef.Kind.START or r.kind == RoomDef.Kind.EVENT or r.kind == RoomDef.Kind.BOSS:
			continue
		var shapes: Array[Vector2i] = []
		var weight := 0
		for shape in SHAPES:
			if _grows(c, shape).size() > 0:
				weight += shape.x * shape.y
				shapes.append(shape)
		if shapes.is_empty():
			continue
		var pick := rng.randi_range(1, weight)
		var shape: Vector2i = shapes[0]
		for s in shapes:
			pick -= s.x * s.y
			if pick <= 0:
				shape = s
				break
		var free := _grows(c, shape)
		_settle(c, free[rng.randi_range(0, free.size() - 1)], shape)

## 房间 c 从锚格长成 shape 大小的矩形, 左上角可以放在哪些格子(放得下的摆法, 见 _fits_growth)
func _grows(c: Vector2i, shape: Vector2i) -> Array[Vector2i]:
	var free: Array[Vector2i] = []
	var r: RoomDef = _rooms[c]
	for y in range(r.cell.y - shape.y + 1, r.cell.y + 1):
		for x in range(r.cell.x - shape.x + 1, r.cell.x + 1):
			if _fits_growth(Rect2i(Vector2i(x, y), shape), c):
				free.append(Vector2i(x, y))
	return free

## 房间 c(这时是一格, 就是它的锚格)长成左上角在 at 的 shape 大小的矩形: 换掉它占的单元, 改大小; 锚格在网格上的位置不变
func _settle(c: Vector2i, at: Vector2i, shape: Vector2i) -> void:
	var r: RoomDef = _rooms[c]
	for y in range(c.y, c.y + r.size.y):
		for x in range(c.x, c.x + r.size.x):
			_units.erase(Vector2i(x, y))
	r.anchor += r.cell - at
	r.cell = at
	r.size = shape
	for y in range(at.y, at.y + shape.y):
		for x in range(at.x, at.x + shape.x):
			_units[Vector2i(x, y)] = c

## rect 这块地方是不是在网格里, 没被别的房间占着(房间 c 自己的单元不算: 它是在自己原来的那一格上往外长)
func _fits_growth(rect: Rect2i, c: Vector2i) -> bool:
	if not in_grid(rect.position) or not in_grid(rect.end - Vector2i.ONE):
		return false
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var who = _units.get(Vector2i(x, y))
			if who != null and who != c:
				return false
	return true

## 房间都长完之后重新登记一遍: 房间的 id 换成它现在左上角的格子(cells 还是放进去的顺序, _units 里记的也换成新的 id);
## 这之前算的门都不作数了。起点房 / Boss 房不长大(_grow_rooms 跳过它们), 它们的 id 不变
func _rekey() -> void:
	var ordered: Array[Vector2i] = []
	var rooms := {}
	var units := {}
	for c in cells:
		var r: RoomDef = _rooms[c]
		ordered.append(r.cell)
		rooms[r.cell] = r
		for y in range(r.cell.y, r.rect().end.y):
			for x in range(r.cell.x, r.rect().end.x):
				units[Vector2i(x, y)] = r.cell
	cells = ordered
	_rooms = rooms
	_units = units
	_doors.clear()

## 长格子的第一步(留着位置的长法): 先从起点房往留给 Boss 房的位置铺一条主路(_walk), 剩下的名额当分支长出去(_branch)。
## 长完把主路的尽头(挨着 spot 的那一格)写进 ends[0]。长不完返回 false。
## budget = 整个搜索还剩几次"长一个格子"; used = 这种开局里已经长了几次(含退一步重长的), 到了 limit 这种开局就认输
func _pave(rng: RandomNumberGenerator, slots: int, is_event: Dictionary, budget: Array, used: Array, limit: int, ends: Array) -> bool:
	if slots == 0:
		return true   # 只有两个房间: 起点房自己就挨着 spot(见 _sample_opening)
	var path: Array[Vector2i] = []
	if not _walk(rng, start_cell, path, slots, is_event, _dist_to_spot(), budget, used, limit, {}):
		return false
	ends[0] = path[path.size() - 1]
	return _branch(rng, slots - path.size(), path.size(), is_event, ends[0], budget, used, limit)

## 每个空格子离"挨着 spot 的空单元"最少几步(反向数过来; 走不到的不在里面)。主路照它挑下一格(_walk)
func _dist_to_spot() -> Dictionary:
	var dist := {}
	var queue: Array[Vector2i] = []
	for x in range(_spot.position.x - 1, _spot.end.x + 1):
		for y in range(_spot.position.y - 1, _spot.end.y + 1):
			var v := Vector2i(x, y)
			if in_grid(v) and not _units.has(v) and _shares_edge(Rect2i(v, Vector2i.ONE), _spot):
				dist[v] = 0
				queue.append(v)
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		for dir: int in DIRS:
			var n := step(c, dir)
			if in_grid(n) and not _units.has(n) and not dist.has(n):
				dist[n] = int(dist[c]) + 1
				queue.append(n)
	return dist

## 主路: 从 cur 往留给 Boss 房的位置走, 一格一格接到 path 的后面, 走到挨着 spot 的空单元(dist = 0)为止。
##   - 下一格是空的、不是起点房; 主路绕回来也不挨起点房(它是尽头, 只有第一格挨着它); 照它离 spot 的最短距离,
##     剩下的名额(含这一格)走得到——名额不够也是这一条挡住
##   - 离 spot 近的容易被挑中, 横着绕的 / 远一步的也有(WALK_*), 所以主路拐弯
##   - 这一步最多试 BACKTRACK 个格子, 都走不通就退一格换。走到头了(挨着 spot 的第一格)还得比别的每一间都深(_end_holds:
##     主路绕回来贴着自己、抄了近路的话不算数)——不的话接着退。Boss 房只有它这一个邻居: 别的挨着 spot 的格子都走不到头
##     (走到了却不算数的那一格也撤掉), 分支又不挨着 spot(_branch)
## tried = 每一格已经试过的下一格; budget / used 见 _pave; 名额是奇遇房的照 is_event
func _walk(rng: RandomNumberGenerator, cur: Vector2i, path: Array[Vector2i], slots: int, is_event: Dictionary, dist: Dictionary, budget: Array, used: Array, limit: int, tried: Dictionary) -> bool:
	var here: Dictionary = tried.get(cur, {})
	var mine := int(dist.get(cur, -1))   # 起点房是房间, 不在 dist 里
	var pool: Array[Vector2i] = []
	for dir: int in DIRS:
		var v := step(cur, dir)
		if not in_grid(v) or _units.has(v) or here.has(v):
			continue
		if not path.is_empty() and _shares_edge(Rect2i(v, Vector2i.ONE), Rect2i(start_cell, Vector2i.ONE)):
			continue
		var to: int = dist.get(v, -1)
		if to < 0 or to > slots - (path.size() + 1):
			continue
		var w := WALK_AWAY
		if to == 0:
			w = WALK_TO_END
		elif mine < 0 or to < mine:
			w = WALK_NEAR
		elif to == mine:
			w = WALK_SIDE
		for i in w:
			pool.append(v)
	if pool.is_empty():
		return false
	for v in _order(pool, rng).slice(0, BACKTRACK):
		if budget[0] <= 0 or used[0] >= limit:
			return false
		budget[0] -= 1
		used[0] += 1
		here[v] = true
		var room := RoomDef.new(v, Vector2i.ONE, RoomDef.Kind.EVENT if is_event.has(path.size()) else RoomDef.Kind.NORMAL)
		add_room(room, false)
		path.append(v)
		if int(dist[v]) == 0:
			if _end_holds(v):
				return true
		elif _walk(rng, v, path, slots, is_event, dist, budget, used, limit, tried):
			return true
		path.pop_back()
		_discard(room)
	tried[cur] = here
	return false

## 主路的尽头 end 合不合规矩: 从起点房走到每一间都不比走到它远(Boss 房只挨着它, 在它后面再深一层——所以 Boss 房比每一间都深)。
## 深度按锚格相邻算(_depths)。分支每放一格也照它看(_branch)
func _end_holds(end: Vector2i) -> bool:
	var depth := _depths()
	if not depth.has(end):
		return false
	for c in cells:
		if c != end and int(depth.get(c, 0)) > int(depth[end]):
			return false
	return true

## 分支: 剩下的名额从已有的格子往外长。新格子不挨着起点房(它是尽头)、不挨着 spot(Boss 房的锚格只挨着主路的尽头这一个房间;
## 它朝外的格子都挨着 spot); 放下去之后尽头还得比别的每一间都深(_end_holds): 新格子给主路抄了近路、尽头变浅了就不放, 换一格。
## 挑的时候先剪掉一定不行的: 自己就比尽头深的新格子(深度 = 挨着的房间里最浅的那间 + 1)——这只是省工夫, 抄近路的情形放下去才看得出。
## 一步最多试 BACKTRACK 个格子, 都放不下就退一步换一格再长。名额是奇遇房的照 is_event(下标从 slot 起)
func _branch(rng: RandomNumberGenerator, remaining: int, slot: int, is_event: Dictionary, end: Vector2i, budget: Array, used: Array, limit: int) -> bool:
	if remaining == 0:
		return true
	var depth := _depths()
	var top := int(depth.get(end, 0))
	var picks: Array[Vector2i] = []
	for v in _frontier():
		if _shares_edge(Rect2i(v, Vector2i.ONE), Rect2i(start_cell, Vector2i.ONE)) or _shares_edge(Rect2i(v, Vector2i.ONE), _spot):
			continue
		var mine := -1
		for dir: int in DIRS:
			var id = _units.get(step(v, dir))
			if _rooms.has(id):
				mine = int(depth[id]) if mine < 0 else mini(mine, int(depth[id]))
		if mine + 1 <= top:
			picks.append(v)
	for v in _order(picks, rng).slice(0, BACKTRACK):
		if budget[0] <= 0 or used[0] >= limit:
			return false
		budget[0] -= 1
		used[0] += 1
		var room := RoomDef.new(v, Vector2i.ONE, RoomDef.Kind.EVENT if is_event.has(slot) else RoomDef.Kind.NORMAL)
		add_room(room, false)
		if _end_holds(end) and _branch(rng, remaining - 1, slot + 1, is_event, end, budget, used, limit):
			return true
		_discard(room)
	return false

## 每个房间离起点房几步(房间 id -> int), 沿着锚格相邻的房间走。门还没有算的时候用(_link 要到最后才跑)
func _depths() -> Dictionary:
	var dist := {start_cell: 0}
	var queue: Array[Vector2i] = [start_cell]
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		for o in cells:
			if not dist.has(o) and anchors_touch(c, o):
				dist[o] = int(dist[c]) + 1
				queue.append(o)
	return dist

## 两个房间的锚格是不是相邻(上下左右)。走得通 = 小地图上相连 = 锚格相邻, 是同一件事; 手工加的门除外(add_door)
func anchors_touch(a: Vector2i, b: Vector2i) -> bool:
	var d: Vector2i = _rooms[a].anchor_cell() - _rooms[b].anchor_cell()
	return absi(d.x) + absi(d.y) == 1

## 起点房(不留位置的长法用): 普通房里挑门最少的(尽头), 其中离 from 最远的(并列时随机)。
## 没有普通房(只有奇遇房)时不动
func _pick_start(rng: RandomNumberGenerator, from: Vector2i) -> void:
	var dist := distances_from(from)
	var best: Array = []
	var tied: Array[Vector2i] = []
	for c in cells:
		if _rooms[c].kind != RoomDef.Kind.NORMAL:
			continue
		var key := [neighbor_count(c), -int(dist.get(c, 0))]
		if best.is_empty() or key < best:
			best = key
			tied.clear()
		if key == best:
			tied.append(c)
	if tied.is_empty():
		return
	start_cell = tied[rng.randi_range(0, tied.size() - 1)]
	_rooms[start_cell].kind = RoomDef.Kind.START

## 精英房: 普通房里随机挑 count 个(起点房 / Boss 房 / 奇遇房不算)
func _pick_elites(rng: RandomNumberGenerator, count: int) -> void:
	var pool: Array[Vector2i] = []
	for c in cells:
		if _rooms[c].kind == RoomDef.Kind.NORMAL:
			pool.append(c)
	for i in mini(count, pool.size()):
		var j := rng.randi_range(i, pool.size() - 1)
		var tmp := pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
		_rooms[pool[i]].kind = RoomDef.Kind.ELITE

# ---------------------------------------------------------------- 手工摆放
## 手工摆放的布局: 每个格子一个 1 x 1 的房间, 格子之间彼此连通(这里不检查, 可以用 is_fully_connected() 确认)。
## 用来做固定关卡或测试; 城镇的街区也是这么摆的
static func from_cells(p_cells: Array, start: Vector2i, boss: Vector2i) -> DungeonLayout:
	var layout := DungeonLayout.new()
	for c in p_cells:
		layout.add_cell(c)
	layout.start_cell = start
	layout.boss_cell = boss
	layout._mark()
	return layout

## 手工摆放的布局: 各个房间的大小 / 类型写在 RoomDef 里(重叠不检查; 网格按需要放大)。连通与否同 from_cells。
## 门按锚格算(同生成的布局): 一格的房间锚格就是它自己; 大房间的锚格不写是最居中的那个单元, 要它通向谁就在 RoomDef 的第四个参数里写
static func from_rooms(p_rooms: Array, start: Vector2i, boss: Vector2i) -> DungeonLayout:
	var layout := DungeonLayout.new()
	for r: RoomDef in p_rooms:
		layout.grid_size = layout.grid_size.max(r.rect().end)
		layout.add_room(r, false)
	layout.start_cell = start
	layout.boss_cell = boss
	layout._mark()
	layout._link()
	return layout

## 手工加一扇门(手摆的固定关卡用): 门洞在房间 from 的 dir 那条边上、沿墙的位置是 at(单元坐标, 按网格算), 通向 to。
## 生成的布局每个方向最多一扇门、只连锚格相邻的房间; 固定关卡想要一条边上的好几扇门(通向不同的房间)就在这里加。
## 两边各记一扇(位置相同); 这扇门不要求两间的锚格相邻
func add_door(from: Vector2i, dir: int, to: Vector2i, at: float) -> void:
	for c in [from, to]:
		if not _doors.has(c):
			_doors[c] = []
	(_doors[from] as Array).append(Door.new(from, to, dir, at))
	(_doors[to] as Array).append(Door.new(to, from, opposite(dir), at))
	for c in [from, to]:
		(_doors[c] as Array).sort_custom(func(p: Door, q: Door) -> bool:
			return p.dir < q.dir or (p.dir == q.dir and p.at < q.at))

## 放一个房间: 在网格里、不压别的房间, 由调用的一方保证。放进去之后门重新算一遍
## (link = false 时先不算: 生成的时候逐个试摆法, 长完了再算)
func add_room(def: RoomDef, link := true) -> void:
	if _rooms.has(def.cell):
		return
	cells.append(def.cell)
	_rooms[def.cell] = def
	for y in range(def.cell.y, def.rect().end.y):
		for x in range(def.cell.x, def.rect().end.x):
			_units[Vector2i(x, y)] = def.cell
	if link:
		_link()

## 撤掉最后放进去的那个房间(生成的时候退一步重长用; 那时门还没有算)
func _discard(def: RoomDef) -> void:
	cells.erase(def.cell)
	_rooms.erase(def.cell)
	for y in range(def.cell.y, def.rect().end.y):
		for x in range(def.cell.x, def.rect().end.x):
			_units.erase(Vector2i(x, y))

## 在格子 c 上放一个 1 x 1 的房间; 那里已经有房间了就什么都不做
func add_cell(c: Vector2i) -> void:
	if has_cell(c):
		return
	add_room(RoomDef.new(c))

## 按起点 / Boss 房的 id 给房间标上类型(两个是同一个房间时算 Boss 房, 它也是起点这件事看 start_cell)。
## 别的房间的类型(精英房 / 奇遇房)不动
func _mark() -> void:
	for c in cells:
		if c == boss_cell:
			_rooms[c].kind = RoomDef.Kind.BOSS
		elif c == start_cell:
			_rooms[c].kind = RoomDef.Kind.START

## 按锚格重算所有的门(手工加的门一并清掉)。每一对锚格相邻的房间只看一次(从锚格往右、往下找), 开一扇:
## 位置 = 两个房间公共边的正中间。公共边一定含锚格那一行 / 列——两个房间都包着自己的锚格, 谁也不能越过对方的锚格
## (越过去就得压到它)——所以门洞在两边的地面上: 左右边上的门往下挪后墙和前立面差的一半, 上下边上的门前后对称, 不用挪。
## 两边的房间各记一扇, 位置相同。锚格那一头是别的房间、但不是它的锚格的(两个房间贴着), 中间是墙, 不开门
func _link() -> void:
	_doors.clear()
	for c in cells:
		_doors[c] = []
	for a in cells:
		var r: RoomDef = _rooms[a]
		var anchor := r.anchor_cell()
		for dir: int in [Dir.RIGHT, Dir.DOWN]:
			var beyond := step(anchor, dir)   # 锚格那一头外面的格子
			var id = _units.get(beyond)
			if not _rooms.has(id):
				continue   # 空的 / 自己伸出去的那部分 / 留给 Boss 房的单元: 不是别的房间的锚格
			var other: RoomDef = _rooms[id]
			if other.anchor_cell() != beyond:
				continue   # 贴着的是别人的房间, 但不是它的锚格: 中间是墙
			var horizontal := dir == Dir.RIGHT
			var lo := maxi(r.cell.y, other.cell.y) if horizontal else maxi(r.cell.x, other.cell.x)
			var hi := mini(r.rect().end.y, other.rect().end.y) if horizontal else mini(r.rect().end.x, other.rect().end.x)
			var at := float(lo + hi) * 0.5
			if horizontal:
				at += (WALL_DEPTH - FRONT_DEPTH) * 0.5 / UNIT.y
			(_doors[a] as Array).append(Door.new(a, id, dir, at))
			(_doors[id] as Array).append(Door.new(id, a, opposite(dir), at))
	for c in cells:
		(_doors[c] as Array).sort_custom(func(p: Door, q: Door) -> bool:
			return p.dir < q.dir or (p.dir == q.dir and p.at < q.at))

func has_cell(c: Vector2i) -> bool:
	return _units.has(c)

func in_grid(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < grid_size.x and c.y < grid_size.y

func room_count() -> int:
	return cells.size()

## 一共占了几个单元
func unit_count() -> int:
	return _units.size()

# ---------------------------------------------------------------- 房间
## c 是不是一个房间的 id
func has_room(c: Vector2i) -> bool:
	return _rooms.has(c)

## id 是 c 的那个房间; 没有返回 null
func room(c: Vector2i) -> RoomDef:
	return _rooms.get(c)

## 占着单元格子 c 的房间(房间里的任何一个格子都行); 没有返回 null
func room_at(c: Vector2i) -> RoomDef:
	var id = _units.get(c)
	return _rooms.get(id) if id != null else null

func is_start(c: Vector2i) -> bool:
	return c == start_cell

func is_boss(c: Vector2i) -> bool:
	return c == boss_cell

# ---------------------------------------------------------------- 方向与门
## 格子 c 朝 dir 方向走一步之后的格子
static func step(c: Vector2i, dir: int) -> Vector2i:
	match dir:
		Dir.LEFT: return c + Vector2i(-1, 0)
		Dir.RIGHT: return c + Vector2i(1, 0)
		Dir.UP: return c + Vector2i(0, -1)
		Dir.DOWN: return c + Vector2i(0, 1)
	return c

static func opposite(dir: int) -> int:
	match dir:
		Dir.LEFT: return Dir.RIGHT
		Dir.RIGHT: return Dir.LEFT
		Dir.UP: return Dir.DOWN
		Dir.DOWN: return Dir.UP
	return dir

## 左右门沿 x 走(门洞在左右边缘), 上下门沿 y 走(门洞在前后边缘)
static func is_horizontal(dir: int) -> bool:
	return dir == Dir.LEFT or dir == Dir.RIGHT

## 门洞中心沿墙方向的位置: 单元坐标 -> 像素(相对网格的原点; 左右门是 y, 上下门是 x)
static func along_world(dir: int, at: float) -> float:
	return at * (UNIT.y if is_horizontal(dir) else UNIT.x)

## c 的所有的门(按方向、位置排好)
func doors_from(c: Vector2i) -> Array[Door]:
	var result: Array[Door] = []
	result.assign(_doors.get(c, []))
	return result

## c 在 dir 方向上有没有门
func has_door(c: Vector2i, dir: int) -> bool:
	for door: Door in _doors.get(c, []):
		if door.dir == dir:
			return true
	return false

## 从 c 走得通的房间(有门通到的), 每个房间只算一次
func neighbors(c: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for door in doors_from(c):
		if not result.has(door.to):
			result.append(door.to)
	return result

## c 有几扇门
func neighbor_count(c: Vector2i) -> int:
	return doors_from(c).size()

## c 的 dir 这条边上有几扇门(生成的布局一个方向最多一扇; 手工加的门 add_door 可以有好多扇)
func door_count(c: Vector2i, dir: int) -> int:
	var n := 0
	for door in doors_from(c):
		if door.dir == dir:
			n += 1
	return n

## c 的 dir 这条边上、离 at(沿墙方向的单元坐标, 按网格算)最近的那扇门; 这条边上没有门返回 null。
## 人物走过门洞的触发线时按脚底在门洞里的位置找: 手工加了好几扇门的固定关卡里, 同一条边上可能有好几扇
func door_through(c: Vector2i, dir: int, at: float) -> Door:
	var best: Door = null
	var best_d := INF
	for door in doors_from(c):
		if door.dir != dir:
			continue
		var d := absf(door.at - at)
		if d < best_d:
			best_d = d
			best = door
	return best

# ---------------------------------------------------------------- 连通性
## 从 from 出发, 沿着门走到每个房间各需要几步(Vector2i -> int)。走不到的房间不会出现在结果里。
func distances_from(from: Vector2i) -> Dictionary:
	var dist := {from: 0}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		for n in neighbors(c):
			if not dist.has(n):
				dist[n] = int(dist[c]) + 1
				queue.append(n)
	return dist

## cell 离起点房有多深: 到起点房的距离 ÷ 到 Boss 房的距离。Boss 房是 1, 越靠近起点房越接近 0, 起点房自己是 0。
## 地牢怪物配置里的 from 按它算(GameData.SpawnDef)。cell 不在布局里时是 0
func depth_of(cell: Vector2i) -> float:
	var dist := distances_from(start_cell)
	return float(dist.get(cell, 0)) / maxf(1.0, float(dist.get(boss_cell, 1)))

## 离 from 最远的房间(可能并列)
func farthest_from(from: Vector2i) -> Array[Vector2i]:
	var dist := distances_from(from)
	var result: Array[Vector2i] = []
	var best := -1
	for c in cells:
		if not dist.has(c):
			continue
		var d := int(dist[c])
		if d > best:
			best = d
			result.clear()
		if d == best:
			result.append(c)
	return result

## 所有房间是否连通: 从起点房能走到每一个房间
## (不要叫 is_connected, 那会和 Object.is_connected(signal, callable) 重名)
func is_fully_connected() -> bool:
	return cells.is_empty() or distances_from(start_cell).size() == cells.size()

# ---------------------------------------------------------------- 调试
## 布局占据的格子范围(含端点); 没有房间时是空的
func bounds() -> Rect2i:
	if cells.is_empty():
		return Rect2i()
	var b: Rect2i = _rooms[cells[0]].rect()
	for c in cells:
		b = b.merge(_rooms[c].rect())
	return b

## 小地图的范围: 各个房间的锚格占的格子范围(含端点, 按房间在网格上的真实位置); 没有房间时是空的。
## 每个锚格画一个方块就是小地图(Minimap): 一格一个房间, 锚格相邻的房间边对着边
func map_bounds() -> Rect2i:
	if cells.is_empty():
		return Rect2i()
	var b := Rect2i(_rooms[cells[0]].anchor_cell(), Vector2i.ONE)
	for c in cells:
		b = b.merge(Rect2i(_rooms[c].anchor_cell(), Vector2i.ONE))
	return b

## 用字符画出来(一个单元一个字符, 同一个房间字符相同; 记号见文件头), 调试和测试用。
## 这是房间真实占的单元(大房间是好几个字符), 不是小地图(小地图一格一个房间, 见 map_bounds)
func to_ascii() -> String:
	if cells.is_empty():
		return ""
	var marks := {}
	var n := 0
	for c in cells:
		var r: RoomDef = _rooms[c]
		if r.kind == RoomDef.Kind.NORMAL:
			marks[c] = MARKS[n % MARKS.length()]
			n += 1
		else:
			marks[c] = r.marker()
	var b := bounds()
	var lines := PackedStringArray()
	for y in range(b.position.y, b.end.y):
		var line := ""
		for x in range(b.position.x, b.end.x):
			var id = _units.get(Vector2i(x, y))
			line += marks[id] if id != null else "."
		lines.append(line)
	return "\n".join(lines)
