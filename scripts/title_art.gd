class_name TitleArt
extends RefCounted
## 选角页的静态绘制。沿用战斗界面的金属镶边和职业图集，所有坐标按 1280 × 720 设计。
## 左侧人物按脚底对齐，右侧名单和弹窗使用真实按钮。这里只负责绘制，不碰存档和焦点。

const GOLD := Color("dfa956")
const LIGHT := Color("ffebba")
const PAPER := Color("f6ebd3")
const DIM := Color("b4bdcc")
const DARK := Color("101525")
const CENTER := 338.0
const PANEL := Rect2(650, 35, 584, 608)

## 标题优先用系统宋体，缺字沿用游戏的字体。
static var _serif: SystemFont

static func serif() -> Font:
	if _serif == null:
		_serif = SystemFont.new()
		_serif.font_names = PackedStringArray(["Noto Serif CJK SC", "Source Han Serif SC", "Songti SC", "STSong", "SimSun", "Georgia", "DejaVu Serif"])
		_serif.font_weight = 800
		_serif.fallbacks = [UiKit.font()]
	return _serif

static func _wash(c: CanvasItem, r: Rect2, top: Color, bottom: Color) -> void:
	c.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top, bottom, bottom]))

static func _enamel(c: CanvasItem, shape: PackedVector2Array, color: Color) -> void:
	var top := color.lightened(0.075)
	var bottom := color.darkened(0.27)
	c.draw_polygon(shape, PackedColorArray([top, top, color, bottom, bottom, bottom, bottom, color]))

static func _jewel(c: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	var pts := PackedVector2Array([at + Vector2.UP * radius, at + Vector2.RIGHT * radius,
		at + Vector2.DOWN * radius, at + Vector2.LEFT * radius])
	c.draw_colored_polygon(pts, color.darkened(0.39))
	c.draw_colored_polygon(PackedVector2Array([pts[0], pts[1], at, pts[3]]), color)
	BattleTrim.line(c, pts, LIGHT, 0.85)

static func _filigree(c: CanvasItem, center: Vector2, gap: float, width: float) -> void:
	for dir: int in [-1, 1]:
		var side := Vector2.RIGHT * dir
		var a := center + side * gap
		c.draw_line(a, center + side * width, Color(GOLD, 0.85), 1.3, true)
		c.draw_line(a + side * 12 + Vector2.DOWN * 4, center + side * (width - 9), Color(GOLD, 0.54), 0.9, true)
		_jewel(c, a, 4.0, GOLD)

static func panel(c: Control) -> void:
	var rect := Rect2(Vector2.ZERO, c.size)
	c.draw_colored_polygon(BattleTrim.bevel(Rect2(rect.position + Vector2(-3, 1), rect.size + Vector2(6, 6)), 21), Color("100916", 0.5))
	var edge := BattleTrim.bevel(rect, 18)
	c.draw_colored_polygon(edge, Color("0f1422", 0.97))
	_wash(c, Rect2(12, 3, c.size.x - 24, 86), Color("414260", 0.43), Color("252838", 0.0))
	BattleTrim.line(c, edge, GOLD, 2.2)
	BattleTrim.line(c, BattleTrim.bevel(rect.grow(-5), 16), Color(GOLD, 0.55))
	for corner: Vector2 in [rect.position, Vector2(rect.end.x, 0), Vector2(0, rect.end.y), rect.end]:
		var sign_xy := (rect.get_center() - corner).sign()
		var p := corner + sign_xy * 12
		_jewel(c, p, 6.5, GOLD)
		for offset: Vector2 in [Vector2(36, 0), Vector2(0, 36)]:
			c.draw_line(p, p + sign_xy * offset, GOLD, 1.2, true)
	_filigree(c, Vector2(c.size.x * 0.5, 63), 10, c.size.x * 0.5 - 32)
	_jewel(c, Vector2(c.size.x * 0.5, 63), 5.5, GOLD)

## 进阶职业沿职业链借用基础职业立绘，配置不全时仍能用文字建角与进游戏。
static func actor(id: String) -> Dictionary:
	var line := JobDB.line(id)
	for i in range(line.size() - 1, -1, -1):
		var entry := RealmArt.find("actors", line[i].id)
		if not entry.is_empty():
			return entry
	return {}

static func _figure(c: Control, id: String, foot: Vector2, height: float, rear: bool) -> void:
	var entry := actor(id)
	var tex := RealmArt.crop(entry)
	if tex == null:
		return
	var art_size := tex.get_size()
	var scale := height / art_size.y
	var pivot := float(entry.get("pivot_x", art_size.x * 0.5))
	var bounds := Rect2(foot - Vector2(pivot * scale, height), art_size * scale)
	RealmArt.draw_contact(c, foot, height * 0.52, 0.72)
	c.draw_texture_rect(tex, bounds, false, Color("f5f1fb") if rear else Color.WHITE)

static func stage(c: Control, selected: String, party: Array) -> void:
	var shade := Color("0d101d")
	_wash(c, Rect2(0, 0, 1280, 245), Color(shade, 0.9), Color(shade, 0))
	_wash(c, Rect2(0, 419, 1280, 301), Color(shade, 0), Color(shade, 0.94))
	# 一圈刻线落在地砖上，人物大小与站位无关。
	var has := selected != ""
	var floor_y := 554.0 if has else 594.0
	c.draw_set_transform(Vector2(CENTER, floor_y), 0, Vector2(1, 0.18))
	for r in [230, 236, 261]:
		c.draw_arc(Vector2.ZERO, r, 0, TAU, 150, Color(LIGHT, 0.73), 2.8, true)
	for i in 64:
		var dir := Vector2.from_angle(TAU * i / 64)
		c.draw_line(dir * 239, dir * (258 if i % 4 == 0 else 248), LIGHT, 2, true)
	c.draw_set_transform(Vector2.ZERO)
	if has:
		_figure(c, selected, Vector2(CENTER, floor_y), 418, false)
	else:
		for member: Dictionary in party:
			_figure(c, member.id, Vector2(member.x, member.y), member.height, member.y < floor_y)
	_filigree(c, Vector2(CENTER, 105), 125, 248)
	if has:
		_filigree(c, Vector2(CENTER, 636), 12, 186)
		_jewel(c, Vector2(CENTER, 636), 5, GOLD)
	_wash(c, Rect2(0, 662, 1280, 58), Color(shade, 0), shade)
	c.draw_line(Vector2(92, 670), Vector2(1188, 670), Color(GOLD, 0.58), 1.0)
	_jewel(c, Vector2(92, 670), 3.5, GOLD)
	_jewel(c, Vector2(1188, 670), 3.5, GOLD)

static func _face(c: Button, pos: Vector2, id: String) -> void:
	var jobs := JobDB.line(id)
	for i in range(jobs.size() - 1, -1, -1):
		var job := jobs[i]
		if job.portrait == null:
			continue
		var crop: Array = RealmArt.find("hud_portraits", job.id).get("focus", [])
		var frame := Rect2(pos - Vector2.ONE * 30, Vector2.ONE * 60)
		if crop.size() == 3 and float(crop[2]) > 0:
			var side := 58.0 / float(crop[2])
			frame = Rect2(pos - Vector2(crop[0], crop[1]) * side, Vector2.ONE * side)
		var circle := PackedVector2Array()
		for j in 60:
			circle.append(pos + Vector2.from_angle(TAU * j / 60) * 29)
		c.draw_circle(pos, 30, Color("392739"))
		BattleTrim.picture(c, job.portrait, frame, circle)
		c.draw_arc(pos, 30.5, 0, TAU, 64, GOLD, 1.6, true)
		c.draw_arc(pos, 28.5, -3.4, -0.9, 32, LIGHT, 1, true)
		return
	UiKit.draw_compass(c, pos, 20, GOLD)

static func slot(c: Button, number: int, id: String, selected: bool) -> void:
	var empty := id == ""
	var over := c.is_hovered()
	var fill := Color("171e2d") if empty else Color("273249")
	var rim := Color("444457") if empty else Color("907553")
	if selected:
		fill = Color("703b28")
		rim = Color("ffcf71")
	elif over:
		fill = Color("36445b")
		rim = GOLD
	var rect := Rect2(Vector2.ZERO, c.size)
	var outline := BattleTrim.bevel(rect, 9)
	_enamel(c, outline, fill)
	BattleTrim.line(c, outline, rim, 2.0 if selected else 1.0)
	if selected:
		BattleTrim.line(c, BattleTrim.bevel(rect.grow(-4), 7), Color(GOLD, 0.55))
		_jewel(c, Vector2(0, c.size.y * 0.5), 6, GOLD)
	var mid := Vector2(43, c.size.y * 0.5)
	if empty:
		var tone := GOLD if selected or over else Color("8893aa")
		c.draw_set_transform(mid, PI / 4.0)
		BattleTrim.line(c, BattleTrim.bevel(Rect2(-15, -15, 30, 30), 4), Color(tone, 0.56), 1.3)
		c.draw_set_transform(Vector2.ZERO)
		for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
			c.draw_line(mid - axis * 8, mid + axis * 8, tone, 2.2, true)
	else:
		_face(c, mid, id)
	BattleTrim.text(c, Rect2(c.size.x - 37, 8, 28, 18), "%02d" % number, 12, LIGHT if selected else DIM)

static func action(c: Control, button: Button, primary: bool, selected: bool) -> void:
	var rect := Rect2(Vector2.ZERO, c.size)
	var active := selected or button.is_hovered()
	var edge := LIGHT if active else GOLD
	var fill := Color("73302b") if primary else Color("252b3c")
	if button.is_pressed():
		fill = fill.darkened(0.3)
	elif active:
		fill = Color("b3422c") if primary else Color("3c4254")
	var bevel := BattleTrim.bevel(rect, 15 if primary else 7)
	_enamel(c, bevel, fill)
	BattleTrim.line(c, bevel, edge if primary or active else Color("726450"), 2 if active else 1.0)
	if primary:
		BattleTrim.line(c, BattleTrim.bevel(rect.grow(-4), 12), Color(GOLD, 0.8))
		var mid := rect.get_center()
		for sign_x: int in [-1, 1]:
			var x := mid.x + sign_x * (mid.x - 32)
			UiKit.draw_compass(c, Vector2(x, mid.y), 11, GOLD)
			_jewel(c, Vector2(x, mid.y), 4.5, LIGHT)
