class_name FloatingText
extends Node2D
## 飘字(伤害数字等), 由 main.gd 创建后挂到 FX 层。字以飘字的位置为中心, 框至少 MIN_WIDTH 宽: 字更长时框跟着放宽
## (框比字窄的话两头会被裁掉, 比如 "Not enough Battle Aura")

## 字的框至少多宽(短的字, 比如 "-13", 用不着更宽)
const MIN_WIDTH := 120.0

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
	var w := maxf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x, MIN_WIDTH)
	draw_string_outline(font, Vector2(-w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_CENTER, w, font_size, 4, Color(0, 0, 0, a))
	draw_string(font, Vector2(-w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_CENTER, w, font_size, Color(color, a))

## 放一句飘字到 layer 上, 返回它(调的人还要挪它的位置的时候用, 见 main.gd 的 _band_spawn)
static func spawn(layer: Node2D, pos: Vector2, p_text: String, p_color: Color, p_size := 18) -> FloatingText:
	var ft := FloatingText.new()
	ft.text = p_text
	ft.color = p_color
	ft.font_size = p_size
	ft.position = pos
	layer.add_child(ft)
	return ft
