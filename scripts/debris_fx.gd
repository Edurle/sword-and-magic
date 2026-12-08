class_name DebrisFx
extends Node2D
## 可破坏物碎了之后炸开的碎片(占位的特效, 和 DNF 的木桶碎裂一样): 几块小片从它站的地方往四面飞出去,
## 受重力落地、停住、淡出。挂在 FX 层(main.gd 听 BattleSpace.breakable_broken 之后放)。
## 节点原点 = 它的落脚点; 碎片的"离地高度"在这里换算成画面上的 y(向上为负)

## 多少块碎片; 飞多久(秒, 后一半时间里淡出)
const PIECES := 10
const LIFE := 0.6
## 重力(像素 / 秒^2); 碎片横向 / 往上的初速度的范围(像素 / 秒)
const GRAVITY := 4389.0
const SPEED_X := Vector2(165.0, 631.0)
const SPEED_UP := Vector2(439.0, 1152.0)

## 碎片的两个颜色(取可破坏物自己的主体 / 配件的颜色)
var color := Color.WHITE
var accent := Color.GRAY
## 碎片从多高开始飞(可破坏物的高度)
var height := 30.0

var _t := 0.0
## 每块碎片: {"p": 现在在哪(节点的坐标, y 是落地的那条线), "up": 离地多高, "v": 速度(x 横向, y 向上),
## "angle": 转到了多少, "spin": 转多快, "size": 多大, "shade": 用哪个颜色}
var _pieces: Array[Dictionary] = []

func _ready() -> void:
	for i in PIECES:
		_pieces.append({
			"p": Vector2(randf_range(-6.0, 6.0), randf_range(-5.0, 5.0)),
			"up": randf_range(height * 0.15, height * 0.9),
			"v": Vector2(randf_range(SPEED_X.x, SPEED_X.y) * (1.0 if randf() < 0.5 else -1.0), randf_range(SPEED_UP.x, SPEED_UP.y)),
			"angle": randf_range(0.0, TAU),
			"spin": randf_range(-9.0, 9.0),
			"size": randf_range(3.0, 7.0),
			"shade": accent if randf() < 0.3 else color,
		})

func _process(delta: float) -> void:
	_t += delta
	if _t >= LIFE:
		queue_free()
		return
	for piece in _pieces:
		if float(piece["up"]) <= 0.0:
			continue   # 落地了: 停住
		var up := float(piece["up"]) + float(piece["v"].y) * delta
		var v: Vector2 = piece["v"]
		v.y -= GRAVITY * delta
		var p: Vector2 = piece["p"]
		p.x += v.x * delta
		piece["up"] = maxf(up, 0.0)
		piece["v"] = v
		piece["p"] = p
		piece["angle"] = float(piece["angle"]) + float(piece["spin"]) * delta
	queue_redraw()

func _draw() -> void:
	var a := clampf(1.0 - (_t - LIFE * 0.5) / (LIFE * 0.5), 0.0, 1.0)
	for piece in _pieces:
		var at: Vector2 = piece["p"] + Vector2(0.0, -float(piece["up"]))
		var s := float(piece["size"])
		draw_set_transform(at, float(piece["angle"]), Vector2.ONE)
		draw_rect(Rect2(-s * 0.5, -s * 0.5, s, s * 0.7), Color(piece["shade"], a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## 在 layer 里 pos(世界坐标) 放一滩碎片
static func spawn(layer: Node2D, pos: Vector2, p_color: Color, p_accent: Color, p_height: float) -> void:
	var fx := DebrisFx.new()
	fx.color = p_color
	fx.accent = p_accent
	fx.height = p_height
	fx.position = pos
	layer.add_child(fx)
