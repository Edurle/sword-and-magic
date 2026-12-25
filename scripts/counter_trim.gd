class_name CounterTrim
extends RefCounted
## 店铺复用装备窗口的深色金属框。横幅、价格和装备状态只管绘制，成交由 ShopUI 向 Inventory 发请求。

const WIDTH := 568.0
const ROWS := 5
const HEIGHT := 44.0
const MUTED := Color("c0bacb")
const AMBER := Color("ffcd82")
const SAGE := Color("9fe1c7")

## 整条招牌都可拖。图集未配置时仍能显示店名、余额与店主。
class Sign extends HBoxContainer:
	var picture: AtlasTexture
	var keeper: AtlasTexture
	var current := ""
	var title: Label
	var wallet: Label

	func _init() -> void:
		custom_minimum_size.y = 98
		mouse_filter = Control.MOUSE_FILTER_STOP
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var gap := Control.new()
		gap.custom_minimum_size.x = 14
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(gap)
		var box := VBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_theme_constant_override("separation", 5)
		add_child(box)
		title = UiKit.label("", BattleTrim.BRIGHT, 24, box)
		title.add_theme_constant_override("outline_size", 4)
		var coins := HBoxContainer.new()
		coins.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(coins)
		coins.add_child(WardrobeTrim.badge_box("_coins"))
		wallet = UiKit.label("", ShopDB.gold_color(), 16, coins)
		wallet.add_theme_constant_override("outline_size", 4)

	func choose(id: String) -> void:
		if current == id:
			return
		current = id
		var entry := RealmArt.find("counters", id)
		picture = RealmArt.crop(entry)
		keeper = RealmArt.crop(RealmArt.find("props", entry.get("keeper", ""))) if picture == null else null
		queue_redraw()

	func _draw() -> void:
		var area := Rect2(Vector2.ZERO, size)
		var edge := BattleTrim.bevel(area, 8)
		draw_colored_polygon(edge, Color("191620"))
		if picture != null:
			BattleTrim.picture(self, picture, area, edge)
		else:
			var p := Vector2(size.x * 0.73, size.y / 2)
			for radius in [33, 42]:
				draw_arc(p, radius, 0, TAU, 72, Color("c79b56", 0.58), 1, true)
			UiKit.draw_compass(self, p, 41, Color("f4c885", 0.6))
			if keeper != null:
				# 取原立绘上半身，保留店主原有轮廓和用色。
				var crop := keeper.region
				crop.size.y = crop.size.x * 0.60
				var wide := size.y / 0.60
				draw_texture_rect_region(keeper.atlas, Rect2(p.x - wide / 2, 0, wide, size.y), crop)
		BattleTrim.line(self, edge, Color("a77b51"))
		draw_line(Vector2(17, 53), Vector2(143, 53), Color("b48a51"), 1.0)
		UiKit.draw_compass(self, Vector2(144, 53), 4, BattleTrim.BRIGHT)

## 短货单末尾的留白。没有可操作物品时把提示放在纹章正下方。
class Endmark extends Control:
	var message := ""

	func _init(height: float, text: String) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size.y = height
		message = text

	func _draw() -> void:
		var center := size * 0.5 - Vector2(0, 20 if message != "" else 0)
		var radius := minf(34, size.y * 0.26)
		for ring in [radius, radius - 4]:
			draw_arc(center, ring, 0, TAU, 64, Color(BattleTrim.GOLD, 0.38), 1, true)
		UiKit.draw_compass(self, center, radius * 0.84, Color(BattleTrim.GOLD, 0.66))
		UiKit.draw_compass(self, center, radius * 0.40, Color(BattleTrim.BRIGHT, 0.60))
		for side in [-1, 1]:
			draw_line(center + Vector2(side * (radius + 10), 0), center + Vector2(side * 114, 0), Color(BattleTrim.GOLD, 0.42), 1)
			UiKit.draw_compass(self, center + Vector2(side * 121, 0), 4.5, BattleTrim.GOLD)
		if message != "":
			BattleTrim.text(self, Rect2(0, center.y + radius + 14, size.x, 24), message, 16, WardrobeTrim.TEXT)

static func scrollbar(scroll: ScrollContainer) -> void:
	var bar := scroll.get_v_scroll_bar()
	for style in ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]:
		var box := StyleBoxFlat.new()
		box.set_content_margin_all(3)
		box.set_corner_radius_all(3)
		box.bg_color = Color("15131f") if style == "scroll" else (Color("a5784f") if style == "grabber" else BattleTrim.BRIGHT)
		bar.add_theme_stylebox_override(style, box)

## 一格分两行。左边物品与说明，中间数量、耐久或成功率，右边收支与材料。
class Line extends RefCounted:
	var description := ""
	var detail_tint := CounterTrim.MUTED
	var marker := ""
	var marker_tint := CounterTrim.MUTED
	var amount := ""
	var materials := ""
	var wear := -1.0
	var accent := Color.TRANSPARENT
	var credit := false
	var blocked := false
	var coins: AtlasTexture
	var balance := ""
	var batch := 1
	var upgrade := ""
	var total := 0

	func paint(c: Control, tex: Texture2D, title: String, tint: Color, hover: bool) -> void:
		var r := Rect2(Vector2.ZERO, c.size)
		var w := r.size.x
		var mid := r.size.y / 2
		var edge := BattleTrim.bevel(r, 5)
		c.draw_colored_polygon(edge, Color("463340") if hover else Color("2a2635"))
		if hover:
			BattleTrim.line(c, edge, BattleTrim.GOLD, 1.2)
		else:
			c.draw_line(Vector2(8, r.end.y - 1), Vector2(w - 8, r.end.y - 1), Color("463745"))
		var left := 17.0
		if tex != null:
			var icon := Rect2(7, mid - 18, 36, 36)
			var cut := BattleTrim.bevel(icon, 6)
			c.draw_colored_polygon(cut, Color("16141e"))
			BattleTrim.line(c, cut, Color(tint, 0.8))
			var extent := tex.get_size() * (33 / maxf(tex.get_width(), tex.get_height()))
			c.draw_texture_rect(tex, Rect2(icon.get_center() - extent * 0.5, extent), false)
			left = 54.0
		elif accent.a > 0:
			UiKit.draw_compass(c, Vector2(22, mid), 8, accent)
			left = 40.0
		var end := w - 13
		var value_width := 119.0
		if marker == "":
			value_width = clampf(UiKit.font().get_string_size(amount, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 28, 105, 280)
		elif upgrade != "":
			value_width = 132
		var mark_width := 0.0 if marker == "" else 103.0
		var bound := end - value_width - mark_width
		var line_width := bound - left - 6
		BattleTrim.text(c, Rect2(left, 1, line_width, 23 if description != "" else r.size.y - 2), title, 15, tint, HORIZONTAL_ALIGNMENT_LEFT)
		if description != "":
			BattleTrim.text(c, Rect2(left, 23, line_width, 18), description, 12, detail_tint, HORIZONTAL_ALIGNMENT_LEFT)
		if marker != "":
			var cell := Rect2(bound, mid - 12, mark_width, 24)
			if wear >= 0:
				cell.position.y -= 5
				var bar := Rect2(bound + 12, mid + 7, mark_width - 24, 4)
				c.draw_rect(bar, Color("14121a"))
				bar.size.x *= clampf(wear, 0, 1)
				if bar.size.x > 0:
					c.draw_rect(bar, marker_tint)
			BattleTrim.text(c, cell, marker, 14, marker_tint)
		var ink := UiKit.BAD if blocked else (CounterTrim.SAGE if credit else BattleTrim.BRIGHT)
		var value_rect := Rect2(end - value_width, 0, value_width, 24 if materials != "" else r.size.y)
		if coins != null:
			var badge := Rect2(end - 18, value_rect.get_center().y - 9, 18, 18)
			BattleTrim.picture(c, coins, badge, BattleTrim.bevel(badge, 5))
			value_rect.size.x -= 23
		BattleTrim.text(c, value_rect, amount, 15, ink, HORIZONTAL_ALIGNMENT_RIGHT)
		if materials != "":
			BattleTrim.text(c, Rect2(end - value_width - 8, 23, value_width + 8, 18), materials, 12, UiKit.BAD if blocked else CounterTrim.MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
