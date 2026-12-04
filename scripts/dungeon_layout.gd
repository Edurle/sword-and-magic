class_name DungeonLayout
extends RefCounted
## 地城布局: 单元网格上的一组矩形房间和它们之间的门。纯数据, 不依赖场景节点, 生成算法可以单独测试。
##
## 一个单元 = 一屏(UNIT)。房间占整数个单元, 是矩形, 1 ~ 9 个单元(每边最多 MAX_SIDE 个):
##   - Boss 房固定 BOSS_SIZE(6 个单元, 两行), 奇遇房固定 1 个单元, 其余的房间形状随机(见 SHAPES)
##   - 每个房间用左上角那个单元的格子当 id(RoomDef.cell), cells 里存的就是各个房间的 id
##   - 两个房间共有一条单元边就相通: 公共的那一段(连续的边)正中间开一扇门, 门洞落在两边的地面上。
##     所以一条边上可以有好几扇门, 通向不同的房间
##
## 房间用格子坐标 Vector2i 表示(x 向右, y 向下)。to_ascii() 一个单元一个字符, 同一个房间的字符相同
## (普通房按放进去的顺序编号, S = 起点房, B = Boss 房, E = 精英房, ! = 奇遇房, . = 空):
##   11S.BBB
##   1122BBB
## 这个布局里 1 号房(2 x 2)的右边有两扇门: 上面一扇通起点房, 下面一扇通 2 号房(2 x 1);
## 2 号房的上面挨着起点房, 右边挨着 Boss 房(3 x 2)。
##
## 城镇的街区也用它(每个街区是一个 1 x 1 的房间, 见 GameData.MapDef 和 PlaceMap)。

enum Dir { LEFT, RIGHT, UP, DOWN }

const DIRS := [Dir.LEFT, Dir.RIGHT, Dir.UP, Dir.DOWN]

## 一个单元在世界上占的像素(= 视口大小)
const UNIT := Vector2(1280, 720)
## 一个单元里地面的范围: 左右各留 MARGIN_X, 后墙 WALL_DEPTH, 前立面和它下面 FRONT_DEPTH(一屏的房间地面 1152 x 256)。
## Room 按它铺地面; 门也要开在地面上(_link)
const MARGIN_X := 64.0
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
## 普通房 / 精英房的形状, 按面积从小到大
const SHAPES := [Vector2i(1, 1), Vector2i(1, 2), Vector2i(2, 1), Vector2i(1, 3), Vector2i(3, 1), Vector2i(2, 2), Vector2i(2, 3), Vector2i(3, 2), Vector2i(3, 3)]
## 长不到就退一步重长: 每退一步最多换几个摆法
const BACKTRACK := 4
## 一种开局里最多长几次房间(长不完就换下一个开局, 别在一种开局里一直搜)
const OPENING_NODES := 60
## 整个搜索最多长几次房间(哪种开局都长不完的地城别搜太久: 不然就兜底)
const SEARCH_NODES := 400
## 每一档的开局最多试几个
const OPENINGS := 12
## 随机挑一种开局最多挑几次(不行的开局不算, 见 _sample_opening)
const OPENING_TRIES := 16
## 一间房间最多让"起点和目标之间隔着几个单元"缩短多少(_reach 的原料), x = 它在链的中间的时候, y = 轮到它接目标的时候,
## z = 沿一条轴算。普通房间(最大 3 x 3): 中间的时候从挨着上一间的那一格到最远的那个角 4 步、再加上下一间挨着它的
## 那一步 = 5; 接目标的时候只有 3(目标得贴着它的一整条边); 沿一条轴 3。奇遇房(1 x 1): 中间的时候往前挪 1 格,
## 接目标的时候得紧挨着。留给 Boss 房的位置比这还远的话, 中间的房间是接不上的
const ROOM_REACH := Vector3i((MAX_SIDE - 1) * 2 + 1, MAX_SIDE, MAX_SIDE)
const EVENT_REACH := Vector3i(1, 0, 1)
## 生成过程中留给 Boss 房的单元在 _units 里的记号(不是房间)
const RESERVED := Vector2i(-32768, -32768)
## 普通房在字符图上的记号, 按放进去的顺序循环用
const MARKS := "123456789abcdefghijklmnopqrstuvwxyz"

## 两个房间之间的一扇门。
##   from  这扇门在哪个房间的一条边上(房间的 id); dir = 在 from 的哪条边上; to = 通向哪个房间(它的 id)
##   at    门洞中心沿墙方向的位置, 单元坐标(左右门是 y, 上下门是 x), 按网格算、不按房间算(可以是负的 / 小数)。
##         开在两个房间公共那一段边的正中间, 并且落在两边的地面上(_link)。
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

# 生成过程中的状态(_extend / _grow_free)
## 留给 Boss 房的位置(空矩形 = 没留)。留了的话只有最后一个名额的房间许挨着它(_grow_one 的 must_spot)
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
##      这样的开局随机挑, 不够得着的不要(中间的房间接不上两头, 见 ROOM_REACH / _reach)
##   2. 别的房间从起点房往 Boss 房那边长: 新房间必须挨着已有的房间, 所以一定连通。越空的地方、离 Boss 房
##      越近的地方越容易被选中; 形状从 SHAPES 里随机挑, 放不下就换小一点的。奇遇房固定 1 x 1。
##      只许一个房间挨着起点房(它是尽头); 留给 Boss 房的位置只有最后一个名额的房间可以挨着
##   3. 长不到就退一步重长(_extend): 撤掉上一个房间、换一个摆法再往下长。这个开局怎么都长不完就换下一个开局。
##      最后一个名额的房间必须是离起点房最深的那一间(Boss 房只有它这一扇门): 所以 Boss 房比别的每一间都深,
##      从起点走过去它也是最后才到的那一间。不是的话同样退一步重长
##   4. 对面那条边上的位置试遍了还不行(地城太小、跨不到对面那条边), 再试别处够得着的位置。
##      哪儿都不行就不留位置随便长(_grow_free: 网格很小、很挤的时候, fell_back = true)
##   5. 剩下的房间里随机挑几个当精英房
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
			var o := _sample_opening(want, grid, shape, rng, tier == 0, _reach(is_event, 0, want - 2) + Vector2i.ONE)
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
## 一格"又远一步, 所以传进来的 reach 多 1)。
## 不行的位置不算: 压着起点房的、两个房间的地城里不挨着起点房的、三个房间以上却挨着起点房的(那样起点房 / Boss 房
## 各有两扇门, 两头都不是尽头了)。换了 OPENING_TRIES 个起点房都挑不出来返回 null
static func _sample_opening(want: int, grid: Vector2i, shape: Vector2i, rng: RandomNumberGenerator, across: bool, reach: Vector2i) -> Opening:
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

## 从挨着已有房间的一格出发, 第 first ~ first + count - 1 个名额的房间(is_event: 下标 -> 奇遇房)最多够得着多远的目标:
## x = 两个方向加起来最多让间隔缩短几个单元(斜着走的时候用得上, 松一些), y = 沿一条轴最多几个(贴着对面那条边的开局用得上, 紧)。
## 每间房间按 ROOM_REACH / EVENT_REACH 算, 最后一间按"接目标"那一栏; y 从挨着已有房间的一格算起, 比房间数 × 每间的少 1
static func _reach(is_event: Dictionary, first: int, count: int) -> Vector2i:
	var reach := Vector2i(0, -1)
	for i in range(first, first + count):
		var r := EVENT_REACH if is_event.has(i) else ROOM_REACH
		reach.x += r.y if i == first + count - 1 else r.x
		reach.y += r.z
	return reach

## 从 from 这一格出发, 剩下的名额(见 _reach)够不够得着 target(留给 Boss 房的位置): 两个方向加起来的间隔和每条轴上的
## 间隔都不能超过它够得着的距离
static func _in_reach(from: Vector2i, target: Rect2i, reach: Vector2i) -> bool:
	var gap := _gap_xy(from, target)
	return gap.x + gap.y <= reach.x and gap.x <= reach.y and gap.y <= reach.y

## 按一种开局长一个地城: 从起点房往留给 Boss 房的位置长 want - 2 个房间(_extend), 再把 Boss 房放进留出的位置。
## 长不完返回 null
static func _try_opening(want: int, grid: Vector2i, shape: Vector2i, seed_value: int, o: Opening, is_event: Dictionary, rng: RandomNumberGenerator, budget: Array) -> DungeonLayout:
	var layout := DungeonLayout.new()
	layout.grid_size = grid
	layout.rng_seed = seed_value
	layout.add_room(RoomDef.new(o.start, Vector2i.ONE, RoomDef.Kind.START), false)
	layout.start_cell = o.start
	# 留给 Boss 房的位置只许最后一个名额的房间挨着: 从起点走过去, Boss 房永远是最后才到的那一间
	layout._spot = o.spot
	for y in range(o.spot.position.y, o.spot.end.y):
		for x in range(o.spot.position.x, o.spot.end.x):
			layout._units[Vector2i(x, y)] = RESERVED
	if not layout._extend(rng, want - 2, is_event, budget, [0], OPENING_NODES):
		return null
	layout.add_room(RoomDef.new(o.spot.position, shape, RoomDef.Kind.BOSS))
	layout.boss_cell = o.spot.position
	layout._spot = Rect2i()
	return layout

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

## 不留位置的长法(留着位置的长法哪种开局都长不出来时才用): 正中放一个房间, 别的从它往外长;
## 门最少的房间里挑离正中最远的当起点房; 最后把 Boss 房放到离起点房最远的空位上。
## 哪儿都放不下时, 离起点房最远的那个房间改成 Boss 房(大小不变)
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
			var grown: RoomDef = layout._grow_one(rng, is_event.has(layout.room_count() - 1), false, false, _order(layout._frontier(), rng))
			if grown == null:
				break   # 网格放满了
			layout.add_room(grown)
		layout._pick_start(rng, hub)
		layout._place_boss(rng)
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
## 必须挨着已有的房间, 其中离起点房最远的; 尽量不挨着起点房。哪儿都放不下时把离起点房最远的房间改成 Boss 房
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
			add_room(RoomDef.new(at.position, shape, RoomDef.Kind.BOSS))
			boss_cell = at.position
			return
	# 没有空位了: 离起点房最远的房间改成 Boss 房
	var farthest := farthest_from(start_cell)
	boss_cell = farthest[rng.randi_range(0, farthest.size() - 1)]
	_rooms[boss_cell].kind = RoomDef.Kind.BOSS

## 能长的地方 = 挨着已有房间的空单元(留给 Boss 房的单元不算房间, 光挨着它不算), 越空的地方重复得越多(权重 = 4 - 相邻已有房间的单元数);
## 留了 Boss 房的位置时, 离它越近的重复得越多。_grow_one 按它随机排次序(_order), 每个单元各试一次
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

## 放得下、并且把单元 v 包在里面(靠 v 挨着已有的房间)的 shape 大小的矩形的左上角, 有哪些。
## 按 guard / must_spot 筛: 挨不挨着起点房、留给 Boss 房的位置(见 _grow_one)。
## 先筛这两条(只是算数), 再看放不放得下(要查表)。不用再查新房间挨没挨着已有的房间: v 是能长的地方(_frontier), 本来就挨着
## 已有房间的某个单元, 包着 v 又没压着它的矩形一定和那间房间共着一条单元边(连通是这么来的)
func _origins(v: Vector2i, shape: Vector2i, guard: bool, must_spot: bool) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in range(v.y - shape.y + 1, v.y + 1):
		for x in range(v.x - shape.x + 1, v.x + 1):
			var r := Rect2i(Vector2i(x, y), shape)
			if guard and _shares_edge(r, Rect2i(start_cell, Vector2i.ONE)):
				continue
			if _spot != Rect2i() and _shares_edge(r, _spot) != must_spot:
				continue
			if not _fits(r):
				continue
			result.append(r.position)
	return result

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

## 往外长一个房间: order(_order)里的单元从前往后找一个放得下 shape 大小房间的, 随机挑一个摆法。
## event = 奇遇房(固定 1 x 1); 别的随机挑一个形状, 这个形状一个摆法都没有再从大到小换别的形状。
## guard = 新房间不许挨着起点房(起点房是尽头: 留着位置的长法里, 第一个长出来的房间之外的都这样; 第一个只会挨着它, 那时能长的地方
##   都在它旁边); must_spot = 必须挨着留给 Boss 房的位置(最后一个名额)。
## skip = 这一步已经试过的摆法(退一步重长时不再拿到同一个)。哪儿都放不下(或者剩下的都在 skip 里)返回 null
func _grow_one(rng: RandomNumberGenerator, event: bool, guard: bool, must_spot: bool, order: Array[Vector2i], skip: Array[Rect2i] = []) -> RoomDef:
	var shapes: Array[Vector2i] = []
	if event:
		shapes.append(Vector2i.ONE)
	else:
		var pick: Vector2i = SHAPES[rng.randi_range(0, SHAPES.size() - 1)]
		shapes.append(pick)
		for i in range(SHAPES.size() - 1, -1, -1):
			if not shapes.has(SHAPES[i]):
				shapes.append(SHAPES[i])
	for shape in shapes:
		for v in order:
			var free: Array[Vector2i] = []
			for o in _origins(v, shape, guard, must_spot):
				if not skip.has(Rect2i(o, shape)):
					free.append(o)
			if free.is_empty():
				continue
			var o: Vector2i = free[rng.randi_range(0, free.size() - 1)]
			return RoomDef.new(o, shape, RoomDef.Kind.EVENT if event else RoomDef.Kind.NORMAL)
	return null

## 往外长 remaining 个房间, 长不到就退一步重长: 往下怎么都长不完(或者这儿一个没试过的摆法都没有了)就撤掉刚放的
## 那个房间, 换一个摆法再往下长; 这一步的摆法试遍了(BACKTRACK 个)才再往上退一步。
##   - 留给 Boss 房的位置够不着了(它周围没有空单元, 或者从哪儿出发、剩下的名额都接不上它): 这一步就不用长了
##   - 最后一个名额的房间必须是离起点房最深的那一间: Boss 房只有它这一扇门, 这样 Boss 房比别的每一间都深
## budget = 整个搜索还剩几次"长一个房间"; used = 这种开局里已经长了几次, 到了 limit 这种开局就认输
func _extend(rng: RandomNumberGenerator, remaining: int, is_event: Dictionary, budget: Array, used: Array, limit: int) -> bool:
	if remaining == 0:
		return true
	var pool := _frontier()
	var slot := room_count() - 1   # 现在长的是第几个名额(下标, 同 is_event 的键)
	if not _spot_in_reach(pool, _reach(is_event, slot, remaining)):
		return false
	var order := _order(pool, rng)
	# 最后一个名额: 现有的房间各离起点房多深先算好, 摆法来了只算它自己的
	var last := remaining == 1
	var depth := _depths() if last else {}
	var deepest := 0
	for c in cells:
		deepest = maxi(deepest, int(depth.get(c, 0)))
	var tried: Array[Rect2i] = []
	# 起点房是尽头: 第一个长出来的房间(slot 0)只会挨着它, 之后的都不许
	var guard := slot > 0
	for i in BACKTRACK:
		if budget[0] <= 0 or used[0] >= limit:
			return false
		budget[0] -= 1
		used[0] += 1
		var grown := _grow_one(rng, is_event.has(slot), guard, last, order, tried)
		if grown == null:
			break   # 这儿一个没试过的摆法都没有了
		add_room(grown, false)
		if last:
			# 它的深度 = 挨着它的房间里最浅的那一间 + 1。别的房间只会因为它变得离起点房更近, 不会更远,
			# 所以它不比现在最深的那一间浅就行
			var rect := Rect2i(grown.cell, grown.size)
			var mine := deepest
			for c in cells:
				if c != grown.cell and _shares_edge(rect, _rooms[c].rect()):
					mine = mini(mine, int(depth[c]))
			if mine + 1 >= deepest:
				return true
		elif _extend(rng, remaining - 1, is_event, budget, used, limit):
			return true
		_discard(grown)
		tried.append(Rect2i(grown.cell, grown.size))
	return false

## 每个房间离起点房几步(房间 id -> int), 沿着共边的房间走。门还没有算的时候用(_link 要到最后才跑)
func _depths() -> Dictionary:
	var dist := {start_cell: 0}
	var queue: Array[Vector2i] = [start_cell]
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		for o in cells:
			if not dist.has(o) and _shares_edge(_rooms[c].rect(), _rooms[o].rect()):
				dist[o] = int(dist[c]) + 1
				queue.append(o)
	return dist

## 留给 Boss 房的位置还接得上吗: 它周围还有空单元(不然没有房间挨得了它), 并且 pool(能长的地方)里有一处,
## 从那儿出发剩下的名额够得着它(见 _in_reach)。够不着的话往下长也是白长: 这一步就不长了
func _spot_in_reach(pool: Array[Vector2i], reach: Vector2i) -> bool:
	var open := false
	for x in range(_spot.position.x - 1, _spot.end.x + 1):
		if not _units.has(Vector2i(x, _spot.position.y - 1)) or not _units.has(Vector2i(x, _spot.end.y)):
			open = true
			break
	if not open:
		for y in range(_spot.position.y, _spot.end.y):
			if not _units.has(Vector2i(_spot.position.x - 1, y)) or not _units.has(Vector2i(_spot.end.x, y)):
				open = true
				break
	if not open:
		return false
	for v in pool:
		if _in_reach(v, _spot, reach):
			return true
	return false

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

## 手工摆放的布局: 各个房间的大小 / 类型写在 RoomDef 里(重叠不检查; 网格按需要放大)。连通与否同 from_cells
static func from_rooms(p_rooms: Array, start: Vector2i, boss: Vector2i) -> DungeonLayout:
	var layout := DungeonLayout.new()
	for r: RoomDef in p_rooms:
		layout.grid_size = layout.grid_size.max(r.rect().end)
		layout.add_room(r)
	layout.start_cell = start
	layout.boss_cell = boss
	layout._mark()
	return layout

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

## 按房间占的单元重算所有的门。每一对相邻的边只看一次(每个房间的右边和下边), 两边的房间各记一扇。
## 一条边上的公共部分分成连续的几段(每一段对面是同一个房间), 每一段的正中间一扇门
func _link() -> void:
	_doors.clear()
	for c in cells:
		var list: Array[Door] = []
		_doors[c] = list
	for a in cells:
		var r: RoomDef = _rooms[a]
		for dir: int in [Dir.RIGHT, Dir.DOWN]:
			# run_start = 这一段公共边的第一个单元(-1 = 现在不在一段里), who = 对面的房间。多走一格把最后一段收尾
			var run_start := -1
			var who = Vector2i.ZERO   # Variant: 对面没有房间时是 null
			var n := r.size.y if dir == Dir.RIGHT else r.size.x
			for i in n + 1:
				var id = _units.get(_edge_unit(a, dir, i)) if i < n else null
				if id == RESERVED:
					id = null   # 生成过程中留给 Boss 房的单元: 那里现在还没有房间
				if id != null and id == who and run_start >= 0:
					continue
				if run_start >= 0:
					# 这一段公共边(单元 run_start ~ i)的正中间, 按网格算(a.y / a.x 是房间左上角的格子)。
					# 左右边上的门开在地面上: 一个单元里后墙占 WALL_DEPTH、前立面占 FRONT_DEPTH, 所以往下挪两者的差的一半;
					# 上下边上的门前后对称, 不用挪。两边的地面在这一段上重叠的部分正好是这一带(见文件头)
					var at := float(a.y if dir == Dir.RIGHT else a.x) + float(run_start + i) * 0.5
					if dir == Dir.RIGHT:
						at += (WALL_DEPTH - FRONT_DEPTH) * 0.5 / UNIT.y
					(_doors[a] as Array).append(Door.new(a, who, dir, at))
					(_doors[who] as Array).append(Door.new(who, a, opposite(dir), at))
				run_start = i if id != null else -1
				who = id
	for c in cells:
		(_doors[c] as Array).sort_custom(func(p: Door, q: Door) -> bool:
			return p.dir < q.dir or (p.dir == q.dir and p.at < q.at))

## 房间 a 的 dir 那条边上第 i 个单元对着的外面那个单元(i = 0 ~ 那条边的长度 - 1)
func _edge_unit(a: Vector2i, dir: int, i: int) -> Vector2i:
	var r: RoomDef = _rooms[a]
	if dir == Dir.RIGHT:
		return Vector2i(r.rect().end.x, a.y + i)
	return Vector2i(a.x + i, r.rect().end.y)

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

## c 的 dir 这条边上有几扇门(大房间的同一条边上可以有好几扇)
func door_count(c: Vector2i, dir: int) -> int:
	var n := 0
	for door in doors_from(c):
		if door.dir == dir:
			n += 1
	return n

## c 的 dir 这条边上、离 at(沿墙方向的单元坐标, 按网格算)最近的那扇门; 这条边上没有门返回 null。
## 人物走过门洞的触发线时按脚底在门洞里的位置找: 大房间的同一条边上可能有好几扇门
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

## 用字符画出来(一个单元一个字符, 同一个房间字符相同; 记号见文件头), 调试和测试用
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
