class_name BattleTrim
extends RefCounted
## 游玩界面的共用绘制。所有坐标均为逻辑像素，键帽与装饰不增加输入节点。
## 头像来自职业表，技能来自静态美术表。剩余时间从对应的技能书 / 物品格读取。

const INK := Color("211823")
const GOLD := Color("dfae62")
const BRIGHT := Color("ffe6a2")
const BRONZE := Color("885230")
const SKILL := 56.0
const SKILL_GAP := 7
const QUICK := 39.0
const QUICK_GAP := 4
const MARGIN := 19.0

static func empty_panel(left := 0.0, top := 0.0, right := 0.0, bottom := 0.0) -> StyleBoxEmpty:
	var style := StyleBoxEmpty.new()
	style.content_margin_left = left
	style.content_margin_right = right
	style.content_margin_top = top
	style.content_margin_bottom = bottom
	return style

static func text(c: CanvasItem, r: Rect2, value: String, px: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var font := UiKit.font()
	while px > 9 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > r.size.x:
		px -= 1
	var baseline := Vector2(r.position.x, roundf(r.get_center().y + (font.get_ascent(px) - font.get_descent(px)) * 0.5))
	c.draw_string_outline(font, baseline, value, align, r.size.x, px, 3, Color("130f18", 0.98))
	c.draw_string(font, baseline, value, align, r.size.x, px, color)

## 倒角框，从上沿左端顺时针。
static func bevel(r: Rect2, cut: float) -> PackedVector2Array:
	var a := r.position
	var b := r.end
	return PackedVector2Array([a + Vector2(cut, 0), Vector2(b.x - cut, a.y),
		Vector2(b.x, a.y + cut), b - Vector2(0, cut), b - Vector2(cut, 0),
		Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut), a + Vector2(0, cut)])

static func line(c: CanvasItem, contour: PackedVector2Array, color: Color, width := 1.0) -> void:
	var loop := contour.duplicate()
	loop.append(loop[0])
	c.draw_polyline(loop, color, width, true)

## AtlasTexture 的 UV 先换回整张纹理的坐标，头像与技能都可以裁成非矩形。
static func picture(c: CanvasItem, tex: Texture2D, r: Rect2, contour: PackedVector2Array, tint := Color.WHITE) -> void:
	if tex == null:
		return
	var image := tex
	var region := Rect2(Vector2.ZERO, tex.get_size())
	if tex is AtlasTexture:
		image = tex.atlas
		region = tex.region
	var uv := PackedVector2Array()
	for p in contour:
		uv.append((region.position + (p - r.position) / r.size * region.size) / image.get_size())
	c.draw_polygon(contour, PackedColorArray([tint]), uv, image)

static func slot(c: Control, active: bool, hover: bool, small: bool) -> PackedVector2Array:
	var r := Rect2(Vector2.ZERO, c.size)
	var cut := 7.0 if small else 10.0
	var edge := bevel(r, cut)
	var inner := bevel(r.grow(-2.5), cut - 1.5)
	c.draw_colored_polygon(bevel(r.grow(1.0), cut), Color("1a111b", 0.90))
	c.draw_colored_polygon(edge, BRONZE if active else Color("644936"))
	c.draw_colored_polygon(inner, Color("221d29") if active else Color("2a2531"))
	line(c, edge, BRIGHT if hover else (GOLD if active else Color("b59463")), 1.6 if active or hover else 1.0)
	c.draw_polyline(PackedVector2Array([edge[7], edge[0], edge[1], edge[2]]), BRIGHT if active or hover else GOLD, 1.5, true)
	line(c, inner, Color("140f16"), 1.4)
	if not active:
		var at := r.get_center()
		if not small:
			UiKit.draw_compass(c, at, 13, Color("92704a", 0.64 if hover else 0.28))
		else:
			c.draw_circle(at, 1.8, Color("a98a5a", 0.58))
	return inner

## 从正上方顺时针扫过底图。最后一秒用小数，秒数显示不受冷却缩减影响。
static func cooldown_label(left: float) -> String:
	if left <= 0:
		return ""
	if left < 1.0:
		return I18n.num(maxf(0.1, ceilf(left * 10.0) / 10.0), 1)
	return str(ceili(left))

static func shade(c: Control, inner: PackedVector2Array, left: float, total: float) -> void:
	if left <= 0.0:
		return
	var k := clampf(left / maxf(total, 0.01), 0.0, 1.0)
	var middle := c.size * 0.5
	var ink := Color("0a0714", 0.78)
	if k >= 0.999:
		c.draw_colored_polygon(inner, ink)
	elif k > 0.001:
		# 扇区末端与倒角边求交，遮罩不会越过金框。
		var end := Vector2.UP.rotated(k * TAU)
		var top := Vector2(middle.x, inner[0].y)
		var previous := top
		var poly := PackedVector2Array([middle, top])
		for i in range(1, 10):
			var p := top if i == 9 else inner[i % 8]
			var angle := TAU if i == 9 else fposmod(Vector2.UP.angle_to(p - middle), TAU)
			if angle >= k * TAU:
				var side := p - previous
				var tip := middle + end * (previous - middle).cross(side) / end.cross(side)
				if not tip.is_equal_approx(previous):
					poly.append(tip)
				c.draw_line(middle, tip, Color(BRIGHT, 0.75), 1.5, true)
				break
			poly.append(p)
			previous = p
		c.draw_colored_polygon(poly, ink)
	text(c, Rect2(Vector2.ZERO, c.size), cooldown_label(left), 19 if c.size.x > 44 else 16, Color.WHITE)

static func key(c: Control, label: String, small: bool, active: bool) -> void:
	if label.is_empty():
		return
	var font := UiKit.font()
	var px := 11 if small else 12
	var w := clampf(ceilf(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x) + 10, 19.0, c.size.x)
	var h := 15.0 if small else 16.0
	var r := Rect2(roundf((c.size.x - w) * 0.5), c.size.y - h * 0.62, w, h)
	var shape := bevel(r, 3.0)
	c.draw_colored_polygon(shape, Color("211721"))
	line(c, shape, GOLD if active else Color("967346"))
	text(c, r, label, px, BRIGHT if active else Color("ead4ab"))

## 紧贴屏幕的金边牌。和技能槽共用倒角，内容区留出内边距。
static func plate(c: Control) -> void:
	var r := Rect2(Vector2.ZERO, c.size)
	if r.size.x < 24 or r.size.y < 24:
		return
	var bound := bevel(r, 10)
	c.draw_colored_polygon(bound, Color("1e1824", 0.86))
	line(c, bound, INK, 3)
	line(c, bound, GOLD, 1.4)
	line(c, bevel(r.grow(-3), 8), Color(GOLD, 0.32))
	for y in [0.0, r.size.y]:
		var mid := Vector2(r.size.x * 0.5, y)
		c.draw_line(mid - Vector2(24, 0), mid + Vector2(24, 0), BRIGHT, 1.5)
		UiKit.draw_compass(c, mid, 7, INK)
		UiKit.draw_compass(c, mid, 6, BRIGHT)

static func gild(panel: PanelContainer) -> void:
	panel.add_theme_stylebox_override("panel", empty_panel(15, 10, 15, 10))
	panel.draw.connect(plate.bind(panel))

static func flourish(c: Control) -> void:
	var y := c.size.y * 0.50
	for sign_x in [-1.0, 1.0]:
		var dx := Vector2(sign_x, 0.0)
		var side := Vector2(0 if sign_x < 0 else c.size.x, y)
		var mid := side + dx * 19
		c.draw_line(side, side + dx * 43, INK, 3.2, true)
		c.draw_line(side, side + dx * 43, GOLD, 1.6, true)
		UiKit.draw_compass(c, mid, 16, INK)
		UiKit.draw_compass(c, mid, 13, BRIGHT)
		UiKit.draw_compass(c, mid, 8, BRONZE)
		c.draw_circle(mid, 2.5, GOLD)

## 头像环盖在状态条的根部。职业变化才换纹理，升级才重画等级。
class Medallion extends Control:
	var face: Texture2D
	var frame: Rect2
	var level := 0:
		set(value):
			if level != value:
				level = value
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		position = Vector2(13, 10)
		size = Vector2(88, 95)
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func choose(id: String) -> void:
		face = null
		var jobs := JobDB.line(id)
		for i in range(jobs.size() - 1, -1, -1):
			if jobs[i].portrait != null:
				face = jobs[i].portrait
				# 只放大章内的取景。原职业头像、人物及选人界面保持原图。
				var focus: Array = RealmArt.find("hud_portraits", jobs[i].id).get("focus", [])
				frame = Rect2(8, 7, 72, 72)
				if focus.size() == 3 and float(focus[2]) > 0.0:
					var side := 72.0 / float(focus[2])
					frame = Rect2(Vector2(44, 43) - Vector2(focus[0], focus[1]) * side, Vector2.ONE * side)
				break
		queue_redraw()

	func _draw() -> void:
		var mid := Vector2(44, 43)
		UiKit.draw_compass(self, mid, 52, INK)
		UiKit.draw_compass(self, mid, 50, GOLD)
		draw_circle(mid, 41.0, INK, true, -1, true)
		draw_circle(mid, 39.5, BRONZE, true, -1, true)
		draw_circle(mid, 37.5, Color("36202c"), true, -1, true)
		var contour := PackedVector2Array()
		for i in 72:
			contour.append(mid + Vector2.from_angle(TAU * i / 72) * 35.8)
		if face == null:
			UiKit.draw_compass(self, mid, 25.0, GOLD)
		else:
			BattleTrim.picture(self, face, frame, contour)
		draw_arc(mid, 40.0, 0, TAU, 80, GOLD, 1.4, true)
		draw_arc(mid, 37.0, 0, TAU, 80, BRIGHT, 1.4, true)
		draw_arc(mid, 39.0, -2.7, -1.1, 36, BRIGHT, 1.6, true)
		var badge := Rect2(20, 74, 48, 17)
		var outline := BattleTrim.bevel(badge, 6)
		draw_colored_polygon(outline, INK)
		BattleTrim.line(self, outline, GOLD, 1.4)
		BattleTrim.text(self, badge, "Lv.%d" % level, 11, BRIGHT)
