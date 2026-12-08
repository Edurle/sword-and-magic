class_name StunStars
extends Node2D
## 眩晕的时候挂在实体头顶转圈的三颗小星星(占位的画面: 以后换成真正的特效)。
## Entity 中了眩晕才建它、眩晕过了把它藏起来(见 Entity._sync_ailment_look); 它自己每帧跟着包围盒的顶边走、转圈

## 绕头顶的椭圆(横半径, 纵半径) / 星星多大 / 离包围盒的顶多远
const ORBIT := Vector2(44.0, 11.0)
const STAR_RADIUS := 8.0
const GAP := 33.0
const COLOR := Color("ffd24a")
## 一秒转几弧度
const SPIN := 6.0

var _time := 0.0

func _process(delta: float) -> void:
	_time += delta
	var body := get_parent() as Entity
	if body == null:
		return
	# 眩晕的实体一定是站在地上的(浮空的不上控制, 见 Entity.can_take_ailment): 不用管离地高度
	position = Vector2(0.0, body.bounds.position.y - body.global_position.y - GAP - ORBIT.y)
	queue_redraw()

func _draw() -> void:
	for i in 3:
		var a := _time * SPIN + TAU * float(i) / 3.0
		var at := Vector2(cos(a) * ORBIT.x, sin(a) * ORBIT.y)
		draw_circle(at, STAR_RADIUS, COLOR)
		draw_circle(at, STAR_RADIUS - 1.25, COLOR.lightened(0.45))
