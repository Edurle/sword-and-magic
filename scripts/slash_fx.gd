class_name SlashFx
extends Node2D
## 挥砍弧光, 攻击判定生效时出现。

var facing := 1
var radius := 58.0
var center := Vector2(0, -54)
var life := 0.16

var _t := 0.0

func _process(delta: float) -> void:
	_t += delta
	if _t >= life:
		queue_free()
	else:
		queue_redraw()

func _draw() -> void:
	var k := _t / life
	var base := 0.0 if facing > 0 else PI
	var col := Color(1.0, 0.97, 0.85, (1.0 - k) * 0.9)
	draw_arc(center, radius * (0.75 + 0.35 * k), base - 1.15, base + 1.15, 28, col, 6.0 - 4.0 * k, true)
	draw_arc(center, radius * (0.6 + 0.3 * k), base - 0.8, base + 0.8, 20, Color(1, 1, 1, (1.0 - k) * 0.6), 2.0, true)
