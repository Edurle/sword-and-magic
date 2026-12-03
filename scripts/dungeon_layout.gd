class_name DungeonLayout
extends RefCounted
## 地城布局: 网格上的一组房间和它们之间的门。上下左右相邻的两个房间之间自动有门。
## 纯数据, 不依赖场景节点, 生成算法可以单独测试。
##
## 房间用格子坐标 Vector2i 表示(x 向右, y 向下)。S = 起点房, B = Boss 房, # = 普通房, . = 空:
##   ┌───┬───┬───┐
##   │ S │ # │ . │
##   ├───┼───┼───┤        to_ascii() 会输出这种图
##   │ . │ # │ B │
##   └───┴───┴───┘

enum Dir { LEFT, RIGHT, UP, DOWN }

const DIRS := [Dir.LEFT, Dir.RIGHT, Dir.UP, Dir.DOWN]

var grid_size := Vector2i(5, 5)
var cells: Array[Vector2i] = []
var start_cell := Vector2i.ZERO
var boss_cell := Vector2i.ZERO
var rng_seed := 0

var _has := {}

# ---------------------------------------------------------------- 生成
## 随机生成一个布局。
## 从中心开始向外"生长": 每个新房间都挨着一个已有房间, 所以所有房间一定连通。
## 候选格里相邻已有房间更少的权重更高, 布局会向外伸展而不是缩成一团。
## 起点房优先选只有一扇门的尽头, Boss 房取离起点最远的房间。
static func generate(room_count: int, p_grid_size: Vector2i, seed_value: int) -> DungeonLayout:
	var layout := DungeonLayout.new()
	layout.grid_size = p_grid_size.max(Vector2i.ONE)
	layout.rng_seed = seed_value
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var grid := layout.grid_size
	layout.add_cell(Vector2i(grid.x / 2, grid.y / 2))
	while layout.cells.size() < room_count:
		# 候选格 = 挨着已有房间的空格。权重 = 4 - 相邻已有房间数, 越空的地方越容易被选中
		var pool: Array[Vector2i] = []
		for c in layout.cells:
			for dir: int in DIRS:
				var n := step(c, dir)
				if not layout.in_grid(n) or layout.has_cell(n) or pool.has(n):
					continue
				for i in maxi(1, 4 - layout.neighbor_count(n)):
					pool.append(n)
		if pool.is_empty():
			break   # 网格放满了
		layout.add_cell(pool[rng.randi_range(0, pool.size() - 1)])
	# 起点房: 优先选只有一扇门的房间(尽头), 让地城有纵深
	var ends: Array[Vector2i] = []
	for c in layout.cells:
		if layout.neighbor_count(c) <= 1:
			ends.append(c)
	if ends.is_empty():
		ends = layout.cells.duplicate()
	layout.start_cell = ends[rng.randi_range(0, ends.size() - 1)]
	# Boss 房: 离起点最远的房间(并列时随机挑一个)
	var far := layout.farthest_from(layout.start_cell)
	layout.boss_cell = far[rng.randi_range(0, far.size() - 1)]
	return layout

## 手工摆放的布局: 格子必须彼此连通(这里不检查, 可以用 is_fully_connected() 确认)。用来做固定关卡或测试。
static func from_cells(p_cells: Array, start: Vector2i, boss: Vector2i) -> DungeonLayout:
	var layout := DungeonLayout.new()
	for c in p_cells:
		layout.add_cell(c)
	layout.start_cell = start
	layout.boss_cell = boss
	return layout

func add_cell(c: Vector2i) -> void:
	if has_cell(c):
		return
	cells.append(c)
	_has[c] = true

func has_cell(c: Vector2i) -> bool:
	return _has.has(c)

func in_grid(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < grid_size.x and c.y < grid_size.y

func room_count() -> int:
	return cells.size()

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

## c 在 dir 方向上是否有门(那个格子里有房间)
func has_door(c: Vector2i, dir: int) -> bool:
	return has_cell(step(c, dir))

## 与 c 相通(有门)的房间
func neighbors(c: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for dir: int in DIRS:
		if has_door(c, dir):
			result.append(step(c, dir))
	return result

func neighbor_count(c: Vector2i) -> int:
	var n := 0
	for dir: int in DIRS:
		if has_door(c, dir):
			n += 1
	return n

# ---------------------------------------------------------------- 连通性
## 从 from 出发, 沿着门走到每个房间各需要几步(Vector2i -> int)。走不到的房间不会出现在结果里。
func distances_from(from: Vector2i) -> Dictionary:
	var dist := {from: 0}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		for dir: int in DIRS:
			var n := step(c, dir)
			if has_cell(n) and not dist.has(n):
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
## 布局占据的格子范围(含端点)
func bounds() -> Rect2i:
	var b := Rect2i(cells[0], Vector2i.ONE)
	for c in cells:
		b = b.expand(c).expand(c + Vector2i.ONE)
	return b

## 用字符画出来(起点 S, Boss B, 普通房 #), 调试和测试用
func to_ascii() -> String:
	var b := bounds()
	var lines := PackedStringArray()
	for y in range(b.position.y, b.end.y):
		var line := ""
		for x in range(b.position.x, b.end.x):
			var c := Vector2i(x, y)
			if c == start_cell:
				line += "S"
			elif c == boss_cell:
				line += "B"
			elif has_cell(c):
				line += "#"
			else:
				line += "."
		lines.append(line)
	return "\n".join(lines)
