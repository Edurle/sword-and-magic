class_name Minimap
extends Control
## 地城小地图: 走过的房间亮起, 当前房间高亮; 和走过的房间相邻、但还没去过的显示 "?"。
## 起点房(S)和 Boss 房(B)从一开始就标出来, 和 DNF 一样。

## 一个房间格子在地图上最多画多大(像素)
const CELL_MAX := 36.0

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

func _draw() -> void:
	if dungeon == null or dungeon.layout == null:
		return
	var layout := dungeon.layout
	var b := layout.bounds()
	var cs := minf(CELL_MAX, minf(size.x / float(b.size.x), size.y / float(b.size.y)))
	# 整个布局居中
	var origin := (size - Vector2(b.size) * cs) * 0.5 - Vector2(b.position) * cs
	var font := ThemeDB.fallback_font

	# 门: 相邻的房间之间连一条线(向右、向下各画一次)
	for c in layout.cells:
		for dir: int in [DungeonLayout.Dir.RIGHT, DungeonLayout.Dir.DOWN]:
			var n := layout.step(c, dir)
			if layout.has_door(c, dir) and _known(layout, c) and _known(layout, n):
				draw_line(_center(c, origin, cs), _center(n, origin, cs), Color("4c5570"), maxf(3.0, cs * 0.22))

	# 房间
	for c in layout.cells:
		var visited: bool = dungeon.visited.has(c)
		if not _known(layout, c):
			continue   # 还没发现的房间不画
		var r := Rect2(origin + Vector2(c) * cs, Vector2(cs, cs)).grow(-2.0)
		var is_current := c == dungeon.cell
		var fill := Color("262a36")
		var text := ""
		var text_color := Color("c8d0e0")
		if is_current:
			fill = Color("ffd96a")
			text_color = Color("1b1d26")
		elif visited:
			fill = Color("6f7b9c")
		elif c == layout.boss_cell:
			fill = Color("8a3038")
		if c == layout.boss_cell:
			text = "B"
		elif c == layout.start_cell:
			text = "S"
		elif not visited:
			text = "?"
			text_color = Color("8a93a8")
		draw_rect(r, fill)
		if is_current:
			draw_rect(r.grow(2.0), Color("fff2c2"), false, 2.0)
		if text != "":
			draw_string(font, r.position + Vector2(0.0, r.size.y * 0.5 + 6.0), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 15, text_color)

func _center(c: Vector2i, origin: Vector2, cs: float) -> Vector2:
	return origin + (Vector2(c) + Vector2(0.5, 0.5)) * cs
