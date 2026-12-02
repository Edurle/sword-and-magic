class_name FloatingText
extends Node2D
## 飘字(伤害数字等), 由 main.gd 创建后挂到 FX 层。

var text := ""
var color := Color.WHITE
var font_size := 18
var life := 0.75

var _t := 0.0
var _vel := Vector2(0.0, -90.0)

func _process(delta: float) -> void:
	_t += delta
	position += _vel * delta
	_vel.y += 160.0 * delta
	if _t >= life:
		queue_free()
	else:
		queue_redraw()

func _draw() -> void:
	var a := clampf(1.0 - _t / life, 0.0, 1.0)
	var font := ThemeDB.fallback_font
	draw_string_outline(font, Vector2(-60, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 120, font_size, 4, Color(0, 0, 0, a))
	draw_string(font, Vector2(-60, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 120, font_size, Color(color, a))

static func spawn(layer: Node2D, pos: Vector2, p_text: String, p_color: Color, p_size := 18) -> void:
	var ft := FloatingText.new()
	ft.text = p_text
	ft.color = p_color
	ft.font_size = p_size
	ft.position = pos
	layer.add_child(ft)
