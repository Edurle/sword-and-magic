class_name Minimap
extends Control
## 地城小地图(画在地牢里右上角状态面板的右列, 见 HUD._build_status_panel): 一个房间一个方块, 方块一样大,
## 按格子紧挨着排(方块之间只留一条缝)。排的是每个房间的锚格(RoomDef.anchor_cell: 房间在小地图上的那一格),
## 和房间真实的大小无关; 门只开在锚格相邻的房间之间, 所以相通的房间边对着边, 连线横平竖直(任务 62: 不出斜线),
## 和城镇小地图(TownMap)一个样子。
## 走过的房间亮起, 当前房间描金边(普通房当前时涂金); 和走过的房间相通、但还没去过的画成暗的; 更远的没发现的不画。
## Boss 房红色(从一开始就标出来, 和 DNF 一样)、精英房橙色、奇遇房紫色(后两种找到了才标)。游玩时首领房带星纹，当前房描金，方块里不写字。

## 一个房间的方块最多画多大(像素), 和城镇小地图一样大(TownMap.CELL_MAX)
const CELL_MAX := 36.0
## 方块之间的缝是方块的几成(紧挨着, 只留一点距离; 城镇小地图是 8 / 36): 连线只在这一段里露出来
const GAP_K := 0.15
## 走过的普通房 / 起点房
const VISITED := Color("e2e6f0")
## 和走过的房间相通、但还没去过的
const UNVISITED := Color("4a5164")
const BOSS_COLOR := Color("d9443c")
const ELITE_COLOR := Color("f0922e")
const EVENT_COLOR := Color("a07cc8")
const CURRENT := Color("ffd96a")
const CURRENT_EDGE := Color("fff2c2")
const LINK := Color("4c5570")
## 连线多粗(同城镇小地图的门洞)
const LINK_WIDTH := 2.5

var dungeon: Dungeon = null

func _process(_delta: float) -> void:
	queue_redraw()

## 这个房间在地图上是否已经"被发现"(走过 / 是 Boss 房 / 和走过的房间相通)
func known(c: Vector2i) -> bool:
	if dungeon.visited.has(c) or c == dungeon.layout.boss_cell:
		return true
	for n in dungeon.layout.neighbors(c):
		if dungeon.visited.has(n):
			return true
	return false

## 方块多大、从哪里画起: {"cell": 方块的边长, "gap": 缝, "pitch": 方块 + 缝, "origin": 左上角那一格的方块的位置, "bounds": 锚格占的格子}。
## 装不下的时候方块跟着缩小; 不用缩的时候(方块最大 CELL_MAX)整个地牢在控件里居中
func layout() -> Dictionary:
	var b: Rect2i = dungeon.layout.map_bounds() if dungeon != null and dungeon.layout != null else Rect2i(0, 0, 1, 1)
	var cols := float(maxi(b.size.x, 1))
	var rows := float(maxi(b.size.y, 1))
	var cs := minf(CELL_MAX, minf(size.x / (cols + (cols - 1.0) * GAP_K), size.y / (rows + (rows - 1.0) * GAP_K)))
	cs = maxf(cs, 1.0)
	var gap := cs * GAP_K
	var origin := (size - Vector2(cols, rows) * cs - Vector2(cols - 1.0, rows - 1.0) * gap) * 0.5
	return {"cell": cs, "gap": gap, "pitch": cs + gap, "origin": origin, "bounds": b}

## 房间 c 的方块(这个控件的坐标): 摆在它的锚格上
func cell_rect(c: Vector2i) -> Rect2:
	var l := layout()
	var b: Rect2i = l["bounds"]
	var at: Vector2 = l["origin"] + (Vector2(dungeon.layout.room(c).anchor_cell()) - Vector2(b.position)) * float(l["pitch"])
	return Rect2(at, Vector2(l["cell"], l["cell"]))

## 房间 c 的方块怎么画(见文件头): {"fill": 涂的颜色, "edge": 描边的颜色(透明的 = 不描)}。
## 当前房间描金边; 普通房当前时涂金, 有自己颜色的(Boss / 精英 / 奇遇)留着不变。没发现的房间不在地图上, 问它是空的
func style_of(c: Vector2i) -> Dictionary:
	if not known(c):
		return {}
	var def := dungeon.layout.room(c)
	var visited: bool = dungeon.visited.has(c)
	var current := c == dungeon.cell
	var fill := VISITED if visited else UNVISITED
	match def.kind:
		RoomDef.Kind.BOSS:
			fill = BOSS_COLOR
		RoomDef.Kind.ELITE:
			fill = ELITE_COLOR if visited else ELITE_COLOR.darkened(0.5)
		RoomDef.Kind.EVENT:
			fill = EVENT_COLOR if visited else EVENT_COLOR.darkened(0.5)
		_:
			if current:
				fill = CURRENT
	return {"fill": fill, "edge": CURRENT_EDGE if current else Color(0.0, 0.0, 0.0, 0.0)}

## 画出来的连线, 每一对房间只算一次: [{"from": 这边的房间, "to": 那头的房间}]。两头都发现了才连。
## 只连锚格相邻的房间(小地图上这两个方块边对着边); 手摆的固定关卡里手工加的门(DungeonLayout.add_door)连的是锚格不相邻的
## 两个房间, 小地图上没有一条 straight 的线可画, 不连
func links() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if dungeon == null or dungeon.layout == null:
		return result
	for c in dungeon.layout.cells:
		for door in dungeon.layout.doors_from(c):
			if c < door.to and dungeon.layout.anchors_touch(c, door.to) and known(c) and known(door.to):
				result.append({"from": c, "to": door.to})
	return result

func _draw() -> void:
	if dungeon == null or dungeon.layout == null:
		return
	# 连线先画, 被方块盖住, 只在方块之间的缝里露出来(相通的房间边对着边, 露出来的是横平竖直的一小段)
	for link in links():
		draw_line(cell_rect(link["from"]).get_center(), cell_rect(link["to"]).get_center(), LINK, LINK_WIDTH)
	for c in dungeon.layout.cells:
		if not known(c):
			continue   # 还没发现的房间不画
		var r := cell_rect(c)
		var style := style_of(c)
		if not Game.dev_mode and r.size.x >= 12.0:
			var is_boss := dungeon.layout.room(c).kind == RoomDef.Kind.BOSS
			var edge := BattleTrim.BRIGHT if is_boss else BattleTrim.GOLD
			var shape := BattleTrim.bevel(r, r.size.x * 0.2)
			var paint: Color = style["fill"]
			draw_colored_polygon(shape, paint.darkened(0.16))
			BattleTrim.line(self, shape, edge, 1.0)
			if is_boss:
				UiKit.draw_compass(self, r.get_center(), r.size.x * 0.40, BattleTrim.BRIGHT)
			elif c == dungeon.cell:
				draw_circle(r.get_center(), r.size.x * 0.14, BattleTrim.INK)
			if c == dungeon.cell:
				BattleTrim.line(self, BattleTrim.bevel(r.grow(1.5), r.size.x * 0.2), CURRENT_EDGE, 1.6)
			continue
		draw_rect(r, style["fill"])
		if (style["edge"] as Color).a > 0.0:
			draw_rect(r.grow(1.5), style["edge"], false, 2.0)
