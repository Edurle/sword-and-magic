class_name StatusIcons
extends RefCounted
## 身上的状态(异常状态 / 减益, 见 Entity.statuses)在界面上的图标: 一个方块, 边框和按剩余时间缩短的填充是这一种状态的颜色,
## 中间写着名字的第一个字(还没有图标美术, 以后换成真正的图标)。
## 怪物头顶(MonsterTag)和人物的状态条(SkillUI.BuffStrip)共用这一个画法

## 在 r 里画一个状态 s({"name", "color", "left", "total", "control"}): 填充从下往上按剩余时间缩短; 控制类的边框粗一点(一眼看得出动不了)
static func draw(canvas: CanvasItem, r: Rect2, s: Dictionary) -> void:
	var color: Color = s["color"]
	canvas.draw_rect(r, Color(0.07, 0.08, 0.12, 0.95))
	var inner := r.size.y - 4.0
	var k := clampf(float(s["left"]) / maxf(float(s["total"]), 0.01), 0.0, 1.0)
	if k > 0.0:
		canvas.draw_rect(Rect2(r.position.x + 2.0, r.end.y - 2.0 - inner * k, r.size.x - 4.0, inner * k), Color(color, 0.8))
	var width := 2.0 if bool(s["control"]) else 1.0
	canvas.draw_rect(r.grow(-width * 0.5), color, false, width)
	var font := ThemeDB.fallback_font
	var size := maxi(8, int(r.size.y - 6.0))
	var letter := I18n.t(str(s["name"])).left(1)
	var w := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := Vector2(r.get_center().x - w * 0.5, r.get_center().y + float(size) * 0.36)
	canvas.draw_string_outline(font, baseline, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, Color(0, 0, 0, 0.9))
	canvas.draw_string(font, baseline, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, size, UiKit.TEXT)
