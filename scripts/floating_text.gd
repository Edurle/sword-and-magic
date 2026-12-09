class_name FloatingText
extends Node2D
## 飘字(伤害数字等), 由 main.gd 创建后挂到 FX 层。字以飘字的位置为中心, 框至少 MIN_WIDTH 宽: 字更长时框跟着放宽
## (框比字窄的话两头会被裁掉, 比如 "Not enough Battle Aura")
## 伤害数字(任务 59)不写字, 用数字字库的图拼(data/digits.json, 见 DigitDB: 0 ~ 9 一张一张画出来, digits 记着是哪一套、font_size 是数字的高)——
## 这一套没配图、或者字里不只有数字和开头的负号的时候照旧用字体画(颜色是这一套的 color)。生成用 spawn_number

## 字的框至少多宽(短的字, 比如 "-13", 用不着更宽)
const MIN_WIDTH := 240.0

var text := ""
var color := Color.WHITE
## 用字体画的时候是字号; 用数字的图拼的时候是数字显示多高(逻辑像素)
var font_size := 18
var life := 0.75
## 用哪一套数字的图(DigitDB 里的名字, 见文件头); "" = 用字体画
var digits := ""

var _t := 0.0
var _vel := Vector2(0.0, -247.0)

func _process(delta: float) -> void:
	_t += delta
	position += _vel * delta
	_vel.y += 439.0 * delta
	if _t >= life:
		queue_free()
	else:
		queue_redraw()

func _draw() -> void:
	var a := clampf(1.0 - _t / life, 0.0, 1.0)
	if digits != "" and DigitDB.draw(self, text, digits, float(font_size), Vector2.ZERO, 0, a):
		return   # 数字的图: 和字一样以飘字的位置为中心(竖直方向是中线)
	var font := UiKit.font()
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

## 放一个用数字的图拼的飘字(伤害数字 / 被护盾吸收的数字): set 是 DigitDB 里的一套, height 是数字显示多高。
## 这一套没配图的时候它自己退回字体画(颜色是这一套的 color), 调的人不用管
static func spawn_number(layer: Node2D, pos: Vector2, p_text: String, set: String, height: float) -> FloatingText:
	var ft := FloatingText.new()
	ft.text = p_text
	ft.digits = set
	ft.color = DigitDB.color(set)
	ft.font_size = int(height)
	ft.position = pos
	layer.add_child(ft)
	return ft
