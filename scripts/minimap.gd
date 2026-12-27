class_name Minimap
extends Control
## 锚格和相通规则同 DungeonLayout。走过的房间亮起，相邻的房间压暗，首领常显。
## 地标取当前地牢的场景，金框标出当前位置，青色箭头指向实际开放的引导门。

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
const LINK := Color("c49c69")
## 连线多粗(同城镇小地图的门洞)
const LINK_WIDTH := 2.5

var dungeon: Dungeon = null
var _source: GameData.DungeonDef
var _pictures: Dictionary = {}
var _state: Array = []

func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_delta: float) -> void:
	if dungeon == null or dungeon.layout == null:
		if not _state.is_empty():
			_state.clear()
			queue_redraw()
		return
	var state := [dungeon.layout, dungeon.def, dungeon.cell, dungeon.visited.size(), onward(), size]
	if state != _state:
		_state = state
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
	return _box(c, layout())

func _box(c: Vector2i, l: Dictionary) -> Rect2:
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

## 指引复用场上的门号，同一边有两扇门时也不会选错。锁门时留着地形，暂不亮路。
func onward() -> Vector2i:
	var room := dungeon.room
	if room != null and not dungeon.transitioning and not room.arena.doors_locked and room.arena.guide_dir >= 0:
		for door in dungeon.layout.doors_from(dungeon.cell):
			var i := room.arena.door_index(door.dir, room.door_along(door))
			if room.arena.guided(door.dir, i):
				return door.to
	return dungeon.cell

## 同一个地牢里同类房间交替取左中右三个地标，换地牢时丢掉缓存。没有独立房间图的用区域场景。
func picture(kind: String, column := 1) -> AtlasTexture:
	var def := dungeon.def
	if def != _source:
		_source = def
		_pictures.clear()
	var key := [kind, column]
	if not _pictures.has(key):
		var area := WorldDB.area_of(def.id) if def != null else null
		var scene := RealmArt.room(area.id if area != null else "", kind, def.id if def != null else "")
		var art := QuestChart.landmark(scene, 0.2 + column * 0.3)
		if art == null and def != null:
			art = QuestChart.landmark(RealmArt.find("cards", def.id))
		_pictures[key] = art
	return _pictures[key]

func _draw() -> void:
	if dungeon == null or dungeon.layout == null:
		return
	var l := layout()
	var route := onward()
	for link in links():
		var a := _box(link.from, l).get_center()
		var b := _box(link.to, l).get_center()
		var lead: bool = (link.from == dungeon.cell and link.to == route) or (link.to == dungeon.cell and link.from == route)
		draw_line(a, b, ExitSigns.ROUTE if lead else LINK, LINK_WIDTH, true)
	for c in dungeon.layout.cells:
		if not known(c):
			continue
		var r := _box(c, l)
		var kind := dungeon.layout.room(c).kind
		var here := c == dungeon.cell
		var next := not here and c == route
		var style := style_of(c)
		var hue: Color = style.fill
		var tint := Color.WHITE if here else (Color("c9c9d1") if dungeon.visited.has(c) else Color("626076"))
		var rim := hue if dungeon.visited.has(c) else hue.lightened(0.24)
		if next:
			rim = ExitSigns.ROUTE
			tint = Color("9dc6c5")
		var column := posmod(c.x + c.y, 3) if kind == RoomDef.Kind.NORMAL else 1
		QuestChart.medallion(self, picture(dungeon.layout.room(c).kind_id(), column), r, tint, rim, here)
		if kind in [RoomDef.Kind.BOSS, RoomDef.Kind.ELITE, RoomDef.Kind.EVENT]:
			_badge(r, kind, hue)
		elif here:
			QuestChart.pin(self, r.get_center(), r.size.x * 0.36, CURRENT_EDGE)
	if route != dungeon.cell and dungeon.layout.anchors_touch(dungeon.cell, route):
		QuestChart.arrow(self, _box(dungeon.cell, l).get_center(), _box(route, l).get_center(), clampf(l.cell * 0.13, 1.0, 3.0))

## 红冠、橙双锋、紫晶。形状在小尺寸下也区分房间，当前房间的金框独立保留。
func _badge(r: Rect2, kind: int, hue: Color) -> void:
	var at := r.get_center()
	var k := r.size.x * 0.38
	draw_circle(at, k, hue.darkened(0.32), true, -1, true)
	draw_arc(at, k, 0, TAU, 24, hue.lightened(0.32), 1, true)
	var ink := Color("fff3c9")
	if kind == RoomDef.Kind.BOSS:
		var crown := PackedVector2Array([Vector2(-0.85, -0.51), Vector2(-0.37, -0.12), Vector2(0, -0.75),
			Vector2(0.37, -0.12), Vector2(0.85, -0.51), Vector2(0.56, 0.49), Vector2(-0.56, 0.49)])
		draw_colored_polygon(Transform2D(0.0, Vector2.ONE * k, 0.0, at) * crown, ink)
	elif kind == RoomDef.Kind.ELITE:
		for sign_x in [-1.0, 1.0]:
			var tip := Vector2(sign_x, -1) * k * 0.56
			draw_line(at - tip, at + tip, ink, maxf(1.0, k * 0.27), true)
	else:
		UiKit.draw_compass(self, at, k * 0.85, ink)
