class_name Minimap
extends Control
## 地城小地图: 不管房间多大, 都画成一个格子, 画在房间占的那几格的正中(位置和真实布局对得上);
## 相通的房间之间连一条线。走过的房间亮起, 当前房间高亮; 和走过的房间相通、但还没去过的显示 "?"。
## 起点房(S)和 Boss 房(B)从一开始就标出来, 和 DNF 一样; 精英房(E)/ 奇遇房(!)发现了(和走过的房间相通)才标出来。

## 一个房间格子在地图上最多画多大(像素)
const CELL_MAX := 36.0
## 没走过的精英房 / 奇遇房: 格子画得暗一些, 字也暗一些
const ELITE_COLOR := Color("4f9c6a")
const EVENT_COLOR := Color("a07cc8")

var dungeon: Dungeon = null

func _process(_delta: float) -> void:
	queue_redraw()

## 这个房间在地图上是否已经"被发现"(走过 / 是 Boss 房 / 和走过的房间相通)
func _known(layout: DungeonLayout, c: Vector2i) -> bool:
	if dungeon.visited.has(c) or c == layout.boss_cell:
		return true
	for n in layout.neighbors(c):
		if dungeon.visited.has(n):
			return true
	return false

## 房间的格子中心在单元坐标里的位置(地图按它排)
static func room_center(def: RoomDef) -> Vector2:
	return Vector2(def.cell) + Vector2(def.size) * 0.5

func _draw() -> void:
	if dungeon == null or dungeon.layout == null:
		return
	var layout := dungeon.layout
	var b := layout.bounds()
	var cs := minf(CELL_MAX, minf(size.x / float(b.size.x), size.y / float(b.size.y)))
	# 整个布局居中
	var origin := (size - Vector2(b.size) * cs) * 0.5 - Vector2(b.position) * cs
	var font := ThemeDB.fallback_font

	# 门: 相通的房间之间连一条线。每扇门只画一次(从 id 小的那边画)
	for c in layout.cells:
		for door in layout.doors_from(c):
			if c < door.to and _known(layout, c) and _known(layout, door.to):
				draw_line(_at(layout.room(c), origin, cs), _at(layout.room(door.to), origin, cs), Color("4c5570"), maxf(3.0, cs * 0.22))

	# 房间: 一个房间一个格子
	for c in layout.cells:
		if not _known(layout, c):
			continue   # 还没发现的房间不画
		var def := layout.room(c)
		var visited: bool = dungeon.visited.has(c)
		var is_current := c == dungeon.cell
		var found := visited or is_current
		var r := Rect2(_at(def, origin, cs) - Vector2(cs, cs) * 0.5, Vector2(cs, cs)).grow(-2.0)
		var fill := Color("262a36")
		var text := ""
		var text_color := Color("c8d0e0")
		match def.kind:
			RoomDef.Kind.BOSS:
				fill = Color("8a3038")
			RoomDef.Kind.ELITE:
				fill = ELITE_COLOR if found else ELITE_COLOR.darkened(0.5)
			RoomDef.Kind.EVENT:
				fill = EVENT_COLOR if found else EVENT_COLOR.darkened(0.5)
			RoomDef.Kind.START, RoomDef.Kind.NORMAL:
				if visited:
					fill = Color("6f7b9c")
		if def.kind != RoomDef.Kind.NORMAL and def.kind != RoomDef.Kind.START:
			text = def.marker()
		elif not visited:
			text = "?"
			text_color = Color("8a93a8")
		elif def.kind == RoomDef.Kind.START:
			text = "S"
		if is_current:
			fill = Color("ffd96a")
			text_color = Color("1b1d26")
		draw_rect(r, fill)
		if is_current:
			draw_rect(r.grow(2.0), Color("fff2c2"), false, 2.0)
		if text != "":
			draw_string(font, r.position + Vector2(0.0, r.size.y * 0.5 + 6.0), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 15, text_color)

## 房间的格子在地图上的位置(像素)
func _at(def: RoomDef, origin: Vector2, cs: float) -> Vector2:
	return origin + room_center(def) * cs
