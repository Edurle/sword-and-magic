class_name RingFx
extends Node2D
## 脚下的一圈光环(施放增益技能、或者没有判定的动作时出现): 贴着地面往外扩开, 同时淡出。
## 节点原点 = 脚底落点, 挂在 FX 层。

var color := Color.WHITE
## 扩到多大(横向半径, 像素)
var radius := 214.0
var life := 0.45

var _t := 0.0

func _process(delta: float) -> void:
	_t += delta
	if _t >= life:
		queue_free()
	else:
		queue_redraw()

func _draw() -> void:
	var k := _t / life
	# 光环在纵深上压扁(和影子一个比例), 看起来是贴在地面上的一圈
	var r := radius * (0.35 + 0.65 * k)
	ellipse(Vector2.ZERO, Vector2(r, r * 0.4), Color(color, (1.0 - k) * 0.9), 4.0 * (1.0 - k) + 1.0)
	ellipse(Vector2.ZERO, Vector2(r * 0.72, r * 0.72 * 0.4), Color(color, (1.0 - k) * 0.35), 2.0)

## 空心的椭圆
func ellipse(at: Vector2, radius: Vector2, tint: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in 32:
		var a := TAU * float(i) / 32.0
		pts.append(at + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	pts.append(pts[0])
	draw_polyline(pts, tint, width, true)

## 在 layer 里 pos(世界坐标) 处放一圈
static func spawn(layer: Node2D, pos: Vector2, p_color: Color, p_radius := 214.0) -> void:
	var fx := RingFx.new()
	fx.color = p_color
	fx.radius = p_radius
	fx.position = pos
	layer.add_child(fx)
