class_name WardrobeTrim
extends RefCounted
## 装备与人物界面共用的窗框、衣架和表格。所有装饰都不拦截鼠标。
## 角色使用美术表 actors 的静态原画，保留对旧项目和自定义素材的兼容。

const GOLD := BattleTrim.GOLD
const LIGHT := BattleTrim.BRIGHT
const TEXT := Color("f2edde")
const MUTED := Color("bdbaca")
const EDGE := Color("78604a")
const SHADE := Color("171521")

static func panel(c: PanelContainer, split := 0.0) -> void:
	c.add_theme_stylebox_override("panel", BattleTrim.empty_panel(15, 13, 15, 13))
	c.draw.connect(_draw_frame.bind(c, split))

static func _draw_frame(c: Control, split: float) -> void:
	var w := c.size.x
	var h := c.size.y
	if w < 40 or h < 42:
		return
	var bounds := Rect2(Vector2.ZERO, c.size)
	var outline := BattleTrim.bevel(bounds, 13)
	c.draw_colored_polygon(BattleTrim.bevel(bounds.grow(3), 14), Color("0f101c", 0.74))
	c.draw_colored_polygon(outline, Color("1e1b29", 0.975))
	BattleTrim.line(c, outline, GOLD, 1.6)
	BattleTrim.line(c, BattleTrim.bevel(bounds.grow(-4), 11), Color(GOLD, 0.5))
	c.draw_colored_polygon(BattleTrim.bevel(Rect2(6, 6, w - 12, 41), 8), Color("3b2c36"))
	c.draw_line(Vector2(9, 48), Vector2(w - 9, 48), EDGE, 1.0)
	if split > 0.0:
		c.draw_line(Vector2(split, 11), Vector2(split, h - 12), EDGE, 1.0)
		for y in [48.0, h - 18.0]:
			UiKit.draw_compass(c, Vector2(split, y), 8, GOLD)
	for x in [17.0, w - 17.0]:
		for y in [5.0, h - 5.0]:
			UiKit.draw_compass(c, Vector2(x, y), 5.5, LIGHT)
	for y in [0.0, h]:
		var p := Vector2(w * 0.5, y)
		c.draw_line(p - Vector2(30, 0), p + Vector2(30, 0), LIGHT, 1.4)
		UiKit.draw_compass(c, p, 10, SHADE)
		UiKit.draw_compass(c, p, 8, LIGHT)
		UiKit.draw_compass(c, p, 4, BattleTrim.BRONZE)

static func button(b: Button, tab := false) -> void:
	b.add_theme_font_size_override("font_size", 14)
	b.custom_minimum_size.y = 28
	if tab:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for state: String in ["normal", "pressed", "hover", "hover_pressed", "disabled"]:
		var active := state.contains("pressed")
		var hover := state.begins_with("hover")
		var face := StyleBoxFlat.new()
		face.set_content_margin_all(2)
		face.content_margin_left = 8
		face.content_margin_right = 8
		face.bg_color = Color("714831") if active else (Color("443243") if hover else Color("282230"))
		face.border_color = LIGHT if hover else (GOLD if active else EDGE)
		face.set_border_width_all(1)
		face.border_width_bottom = 3 if active else 1
		face.set_corner_radius_all(4)
		face.corner_detail = 1
		b.add_theme_stylebox_override(state, face)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_pressed_color", LIGHT)
	b.add_theme_color_override("font_hover_pressed_color", LIGHT)

## 衣架空位、背包空位、未开放的行和有装备的格子用不同材质。角标在这一层之上。
static func well(c: Control, locked: bool, worn: bool, rarity: Color, over: bool) -> void:
	var r := Rect2(Vector2.ZERO, c.size)
	var edge := BattleTrim.bevel(r.grow(-0.8), 6)
	var full := rarity.a > 0
	var tint := rarity if full else (EDGE if worn else Color("4c4351"))
	c.draw_colored_polygon(edge, Color("151320") if not locked else Color("211f2b"))
	BattleTrim.line(c, edge, LIGHT if over else tint, 1.8 if full or over else 1)
	if full:
		c.draw_colored_polygon(BattleTrim.bevel(r.grow(-2), 5), Color(tint, 0.22))
		c.draw_line(Vector2(8, 2), Vector2(c.size.x - 8, 2), tint.lightened(0.3), 1.1)
	elif locked:
		UiKit.draw_lock(c, c.size * 0.5 + Vector2(0, 7), Color("736577"), 1.5)
	elif worn:
		UiKit.draw_compass(c, c.size * 0.5, 20, Color(GOLD, 0.08))
	elif not over:
		c.draw_circle(c.size * 0.5, 1.3, Color("544653"))

## 中间的拱窗。人物和装饰分开画，换职业时只换纹理。
class Alcove extends Control:
	var preview := TextureRect.new()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(166, 248)
		clip_contents = true
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		add_child(preview)
		preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		preview.offset_left = -25
		preview.offset_right = 25
		preview.offset_top = 10
		preview.offset_bottom = -11

	func _draw() -> void:
		var mid := size.x * 0.5
		var center := Vector2(mid, 104)
		var outline := BattleTrim.bevel(Rect2(Vector2.ZERO, size).grow(-1), 16)
		draw_colored_polygon(outline, Color("191a2b"))
		for i in 24:
			var k := float(i) / 24
			draw_circle(center, 142 - i * 5, Color("242239").lerp(Color("966050"), k * k))
		for i in 32:
			var p := Vector2.from_angle(i * TAU / 32)
			draw_line(center + p * 68, center + p * (82 if i % 4 == 0 else 72), Color("cea372", 0.6), 1.0, true)
		for radius in [65, 68, 81]:
			draw_arc(center, radius, 0, TAU, 90, Color("fac787", 0.50), 1, true)
		UiKit.draw_compass(self, center, 80, Color("ffcb89", 0.15))
		for n in 26:
			var at := Vector2(8.0 + fposmod(n * 97.0, size.x - 16), 10.0 + fposmod(n * 83.0, size.y - 30))
			UiKit.draw_compass(self, at, 4.2 if n % 5 == 0 else 1.8, Color("ffe5a4", 0.66))
		draw_set_transform(Vector2(mid, size.y - 20), 0, Vector2(1, 0.17))
		draw_circle(Vector2.ZERO, 76, Color("15131f", 0.9))
		for radius in [63, 73]:
			draw_arc(Vector2.ZERO, radius, 0, TAU, 80, GOLD, 2, true)
		draw_set_transform(Vector2.ZERO)
		BattleTrim.line(self, outline, EDGE, 1.3)

static func badge_box(key: String) -> TextureRect:
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(24, 24)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = RealmArt.crop(RealmArt.find("loot_icons", key))
	icon.visible = icon.texture != null
	return icon

## 文字在列内缩小，长属性名不会挤进右边的数值。
static func cell(c: Control, r: Rect2, value: String, color: Color, align := HORIZONTAL_ALIGNMENT_RIGHT) -> void:
	if value.is_empty():
		return
	var font := UiKit.font()
	var px := 12
	while px > 9 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > r.size.x:
		px -= 1
	c.draw_string(font, r.position + Vector2(0, roundf((r.size.y + font.get_ascent(px) - font.get_descent(px)) * 0.5)), value, align, r.size.x, px, color)

## 单开时避开城里角色的脸，两扇一起开或开了商店、技能树时回到原来的并排位置。
## 不动玩家拖过的窗口，不写入配置。标题右键回到默认布局后重新参与排列。
static func arrange() -> void:
	var gear := UiWindow.find("inventory")
	var stats := UiWindow.find("character")
	if gear == null or stats == null:
		return
	var solo := true
	for other in UiWindow.windows():
		if other != gear and other != stats and other.panel.visible:
			solo = false
			break
	solo = solo and not (gear.panel.visible and stats.panel.visible)
	if gear.panel.visible and gear.is_home() and not gear.dragging():
		var right := 168 if solo else 16
		var x := gear.panel.get_viewport_rect().size.x - gear.panel.size.x - right
		if gear.panel.position.x != x:
			gear.panel.position.x = maxf(0.0, x)
	if stats.panel.visible and stats.is_home() and not stats.dragging():
		var x := 172.0 if solo else 372.0
		if stats.panel.position.x != x:
			stats.panel.position.x = x
