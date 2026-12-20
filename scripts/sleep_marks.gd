class_name SleepMarks
extends Node2D
## 睡眠的时候挂在实体头顶往上飘的三个小 z(任务 83; 占位的画面: 拿线段画出来的, 以后换成真正的特效)。
## Entity 中了睡眠才建它、睡眠过了把它藏起来(见 Entity._sync_ailment_look); 它自己每帧跟着包围盒的顶边走,
## 三个 z 一边飘一边长大, 飘到头淡出去、从头再来

## 三个 z 在一轮里各从哪儿起(0 ~ 1) / 一轮飘几秒 / 飘多高 / 头一个 z 的边长(人物看得见的高是 288), 后一个比前一个大多少
const PHASES: Array[float] = [0.0, 0.34, 0.67]
const CYCLE := 1.8
const RISE := 70.0
const SIZE := 16.0
const GROW := 1.5
## 画在包围盒顶边上面多远(固定在右肩上方: 实体的朝向只翻画面 visual, 不翻这个节点)/ 线多粗 / 颜色
const GAP := 8.0
const WIDTH := 4.0
const COLOR := Color("e6dcff")

var _time := 0.0

func _process(delta: float) -> void:
	_time += delta
	var body := get_parent() as Entity
	if body == null:
		return
	# 睡着的实体一定是站在地上的(浮空的不上控制, 见 Entity.can_take_ailment): 不用管离地高度
	position = Vector2(28.0, body.bounds.position.y - body.global_position.y - GAP)
	queue_redraw()

func _draw() -> void:
	for i in PHASES.size():
		var t := fmod(_time / CYCLE + PHASES[i], 1.0)
		var col := COLOR
		col.a = 1.0 if t < 0.7 else (1.0 - t) / 0.3   # 最后三成淡出去
		_z(Vector2(float(i) * 22.0 + t * 16.0, -t * RISE), SIZE * pow(GROW, float(i)) * (0.6 + 0.4 * t), col)

## 一个小 z: 上横 / 斜 / 下横三条线段。at 是左上角, side 是边长
func _z(at: Vector2, side: float, col: Color) -> void:
	draw_line(at, at + Vector2(side, 0.0), col, WIDTH)
	draw_line(at + Vector2(side, 0.0), at + Vector2(0.0, side), col, WIDTH)
	draw_line(at + Vector2(0.0, side), at + Vector2(side, side), col, WIDTH)
