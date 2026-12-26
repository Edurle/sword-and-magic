class_name AxeCharge
extends Node2D
## 持斧提示只读攻击时钟。能量往斧刃收拢，满蓄换为金色，给出当前的松键提示。

func _process(_delta: float) -> void:
	var p := get_parent() as Player
	visible = p != null and p.axe_charge() >= 0.18
	if visible:
		queue_redraw()

func _draw() -> void:
	var p := get_parent() as Player
	var amount := p.axe_charge()
	if amount < 0.18:
		return
	var full := amount >= 1.0
	var fire := Color("ff5937") if not full else Color("ffba37")
	var hot := Color("ffce77") if not full else Color("fff6c3")
	var center := Vector2(0, 8)
	# 脚下两条相向收拢的弧线，蓄满时合为一圈，不占预警圈的位置。
	draw_set_transform(center, 0.0, Vector2(1, 0.25))
	for side: int in [-1, 1]:
		var angle := PI * amount * side
		for line in [16.0, 6.0, 2.5]:
			var ink := hot if line < 3 else Color(fire, 0.78 if line < 7 else 0.22)
			draw_arc(Vector2.ZERO, 89, -PI * 0.5, -PI * 0.5 + angle, 42, ink, line, true)
	draw_set_transform(Vector2.ZERO)
	var tip := Vector2(48 * p.facing, -136)
	for i in 10:
		var dir := Vector2.from_angle(i * TAU / 10.0 + amount * 0.55)
		var origin := tip + dir * (112 - amount * 89 + (i % 3) * 12)
		draw_line(origin, origin + dir * (8 + amount * 20), Color(fire, 0.8), 4, true)
		draw_line(origin, origin + dir * 13, hot, 2, true)
	if full:
		for angle in [0.1, PI * 0.5 + 0.1]:
			var ray := Vector2.from_angle(angle)
			var cross := ray.orthogonal() * 6
			draw_colored_polygon(PackedVector2Array([tip - ray * 46, tip + cross, tip + ray * 46, tip - cross]), hot)
	# 文字在脚下，和身后的迎击收益、头顶的扣血错开。
	var key := SkillDB.action_key("heavy_attack")
	var caption := I18n.f("Release %s", [key]) if full else I18n.f("Hold %s", [key])
	var font := UiKit.font()
	var half := maxf(50.0, font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x * 0.5 + 14)
	var rect := Rect2(-half, 32, half * 2, 32)
	draw_colored_polygon(BattleTrim.bevel(rect, 8), Color("241524f2"))
	BattleTrim.line(self, BattleTrim.bevel(rect, 8), fire, 1.8)
	draw_string(font, Vector2(-half, 55), caption, HORIZONTAL_ALIGNMENT_CENTER, half * 2, 20, hot)
