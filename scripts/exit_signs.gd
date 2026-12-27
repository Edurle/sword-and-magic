class_name ExitSigns
extends Control
## 地面门槛在 Arena 上绘制。指路牌在角色上方、菜单下方，不受场景遮挡和镜头缩放影响。
const DARK := Color("251928")
const ROUTE := Color("8dfbeb")
const GOLD := Color("ffda8c")
const CLOSED := Color("ff9374")
var _hud: CanvasLayer

func _init(hud: CanvasLayer) -> void:
	_hud = hud
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## 局部 +X 指向门外。两枚端钉之间恰好对应全部通行宽度。
static func threshold(canvas: CanvasItem, half: float, locked: bool, guided: bool) -> void:
	var color := CLOSED if locked else (ROUTE if guided else GOLD)
	var line := Vector2(0, half)
	var shade := Color("281327", 0.87)
	if not locked:
		for i in 8:
			var width := 5.0 + 7.0 * i
			var start := Vector2(-width, half - i * 2.0)
			var end := Vector2(-width, -half + i * 2.0)
			canvas.draw_line(start, end, Color(color, 0.40 - i * 0.055), 7.0)
	canvas.draw_line(-line, line, shade, 7.0 if not locked else 4.0, true)
	canvas.draw_line(-line, line, color, 2 if not locked else 1, true)
	for side in [-1, 1]:
		var at: Vector2 = line * side
		var spike := PackedVector2Array([at + Vector2(9, 0), at + Vector2(0, 7), at - Vector2(29, 0), at - Vector2(0, 7)])
		canvas.draw_colored_polygon(spike, DARK)
		BattleTrim.line(canvas, spike, color, 1.5)
		canvas.draw_circle(at, 3.0, color)
	if locked:
		var plaque := BattleTrim.bevel(Rect2(-15,-15,30,30), 7)
		canvas.draw_colored_polygon(plaque, DARK)
		BattleTrim.line(canvas, plaque, color, 1.5)
	else:
		var base := BattleTrim.bevel(Rect2(-42,-26,44,52), 12)
		canvas.draw_colored_polygon(base, Color("184849") if guided else Color("392a31"))
		BattleTrim.line(canvas, base, color, 2)
		_arrows(canvas, color, 14.0, -8.0)

static func _arrows(c: CanvasItem, color: Color, radius: float, x: float) -> void:
	for i in 2:
		var tip := Vector2(x - i * radius * 0.95, 0)
		var v := PackedVector2Array([tip - Vector2(radius * 0.68, radius), tip, tip + Vector2(-radius * 0.68, radius)])
		c.draw_polyline(v, DARK, radius * 0.55, true)
		c.draw_polyline(v, color, radius * 0.28, true)

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var game: Game = _hud.game
	if game == null or not is_instance_valid(_hud.player) or _hud.panels_hidden or game.transitioning or game.menu_open or game.world_map_open:
		return
	var d := game.place as Dungeon
	if d != null and not d.transitioning:
		var room := d.room
		if room == null or room.arena.doors_locked:
			return
		for door in d.layout.doors_from(d.cell):
			var i := room.arena.door_index(door.dir, room.door_along(door))
			var label := "Back" if d.visited.has(door.to) else "Side route"
			if room.arena.guided(door.dir, i):
				label = "Onward"
			if door.to == d.layout.boss_cell and not d.is_cleared():
				label = "Boss room"
			_sign(room.arena, door.dir, i, I18n.t(label))
	var town := game.place as PlaceMap
	if town != null and not town.transitioning and town.current != null:
		for e in town.current.def.exits:
			var next := town.place_at(DungeonLayout.step(town.cell, e.dir))
			if next != null:
				_sign(town.current.arena, e.dir, 0, I18n.t(next.def.display_name))

## 超出视口时只保留主路，箭头指向屏幕外的实际门口。可见时箭头指向通行方向。
static func position_for(at: Vector2, normal: Vector2, guided: bool, view: Vector2, half_span: float, width: float, player_box: Rect2) -> Dictionary:
	var off := not Rect2(Vector2.ZERO, view).has_point(at)
	if off and not guided:
		return {}
	var center := at
	var arrow := normal
	if off:
		arrow = (at - view * 0.5).normalized()
	else:
		if normal.x != 0:
			center.y -= half_span + 24
		else:
			center.y += normal.y * 27
	center.x = clampf(center.x, 12 + width * 0.5, view.x - 12 - width * 0.5)
	center.y = clampf(center.y, 116, view.y - (132 if off else 114))
	if center.x < 240 or center.x > view.x - 240:
		center.y = maxf(center.y, 260)
	# 中门常正对城镇出生点，门牌避让头脸。侧门离墙较近，优先向场内让。
	var safe := player_box.grow_individual(width * 0.5 + 10, 21, width * 0.5 + 10, 21)
	if safe.has_point(center):
		var left := safe.position.x
		var right := safe.end.x
		var choose_right := normal.x < 0 or (normal.x == 0 and center.x < view.x * 0.5 + 1)
		if left < width * 0.5 + 10 or (choose_right and right < view.x - width * 0.5 - 10):
			center.x = right
		else:
			center.x = left
	return {"point": center.round(), "arrow": arrow, "off": off}

func _sign(arena: Arena, dir: int, index: int, label: String) -> void:
	var guided := arena.guided(dir, index)
	var normal := Vector2(DungeonLayout.step(Vector2i.ZERO, dir))
	var camera := arena.get_canvas_transform()
	var at := camera * arena.door_anchor(dir, index)
	var span := arena.door_range(dir, index)
	var half := (span.y - span.x) * camera.get_scale().y * 0.5
	var width := clampf(ceilf(UiKit.font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x) + 46, 82, 178)
	var feet: Vector2 = camera * _hud.player.global_position
	var figure := Rect2(feet - Vector2(65, GameData.CHAR_TALL) * camera.get_scale(), Vector2(130, GameData.CHAR_TALL + 10) * camera.get_scale())
	var layout := position_for(at, normal, guided, get_viewport_rect().size, half, width, figure)
	if layout.is_empty():
		return
	var center: Vector2 = layout.point
	var color := ROUTE if guided else GOLD
	var box := Rect2(center - Vector2(width * 0.5, 16), Vector2(width, 32))
	var rim := BattleTrim.bevel(box, 7)
	BattleTrim.line(self, rim, Color(DARK, 0.78), 5)
	draw_colored_polygon(rim, Color("113d42") if guided else Color("281e28"))
	BattleTrim.line(self, rim, color, 1.5)
	var arrow: Vector2 = layout.arrow
	var side := 1 if arrow.x > 0.5 else -1
	draw_set_transform(center + Vector2((width * 0.5 - 17) * side, 0), arrow.angle())
	_arrows(self, color, 7.5, 6)
	draw_set_transform(Vector2.ZERO)
	var text_box := Rect2(box.position + Vector2(8 if side == 1 else 30, 0), box.size - Vector2(38,0))
	BattleTrim.text(self, text_box, label, 17, color)
