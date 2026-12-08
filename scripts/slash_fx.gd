class_name SlashFx
extends Node2D
## 挥砍弧光, 攻击判定生效时出现。颜色和大小可以指定(技能的特效按配置变色变大; 普通攻击用默认值)。

var facing := 1
var radius := 159.0
var center := Vector2(0, -148)
var life := 0.16
var color := Color(1.0, 0.97, 0.85)
## 放大倍数: 半径和线宽一起放大
var scale_up := 1.0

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
	var r := radius * scale_up
	var col := Color(color, (1.0 - k) * 0.9)
	draw_arc(center, r * (0.75 + 0.35 * k), base - 1.15, base + 1.15, 28, col, (6.0 - 4.0 * k) * scale_up, true)
	draw_arc(center, r * (0.6 + 0.3 * k), base - 0.8, base + 0.8, 20, Color(1, 1, 1, (1.0 - k) * 0.6), 2.0 * scale_up, true)
