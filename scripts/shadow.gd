extends Node2D
## 脚底的椭圆阴影: 固定画在地面落点上, 跳得越高越小越淡, 用来表达离地高度。
## 作为 Entity 的第一个子节点, 所以会画在精灵之前。

## 上次排队重画时的 (脚底的宽, 离地高度, 精灵的透明度)——影子只随这三样变(见 _draw), 没变就不排, 省得每个实体每帧重画一遍
var _drawn := Vector3.INF

func _process(_delta: float) -> void:
	var e := get_parent() as Entity
	if e == null:
		return
	var key := Vector3(e.bounds.size.x, e.height, e.visual.modulate.a)
	if key == _drawn:
		return
	_drawn = key
	queue_redraw()

func _draw() -> void:
	var e := get_parent() as Entity
	if e == null:
		return
	var w := maxf(e.bounds.size.x * 0.75, 26.0)
	var k := clampf(1.0 - e.height / 240.0, 0.35, 1.0)
	var alpha := 0.38 * k * e.visual.modulate.a
	if alpha <= 0.0:
		return
	var pts := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		pts.append(Vector2(cos(a) * w * 0.5 * k, sin(a) * w * 0.103 * k))
	draw_colored_polygon(pts, Color(0, 0, 0, alpha))
