class_name SkillFx
extends Node2D
## 女巫师那几个技能的特效(任务 66): assets/fx/sorceress/ 下每个场景的根节点都是它, 一个场景 = 一种样子(look)。都是 Godot 自己的东西做出来的——
## _draw 画的矢量图形(冲击环 / 火球 / 冰晶 / 闪电 / 裂缝)+ 场景里的 CPUParticles2D 粒子(火星 / 冰屑 / 暗尘), 不用外部素材; 颜色跟着女巫师的四个属性
## (火橙红 / 冰青白 / 光金紫 / 暗紫黑)。是占位的特效: 以后换成正式的 = 换场景文件、改配置里的路径。
##
##   - 时间按物理帧走(_physics_process), 画什么样只看活了几秒: 不用随机数, 粒子的种子写死在场景里——截图脚本是 --fixed-fps 60, 两遍拍出来一样
##   - 挂在判定段放出去的东西上(AttackDef.visual → Hazard.mount_visual): 坐标原点 = 摆放的位置, y 向上为负; 朝向是节点的 scale.x 取负(Art.apply_facing)
##   - 两种: 一次性的(impact / explosion / thunder / shield_ring)播完就藏起来, 不用等宿主; 一直播的(fireball / pillar / rift)宿主在它就在,
##     宿主没了放开它(release): 收一下(RELEASE_TIME 秒)再没
##   - 当一段特效放(ArtFx.spawn, 技能的 fx.cast / fx.hit)的只能是一次性的那种: 没人放开它, ArtFx 给的时限到了跟着没

## 宿主放开之后收尾这么久(秒)
const RELEASE_TIME := 0.25
## 几种一直立着的离开宿主之后多留一会儿再没(秒): 冰柱在判定没了之后还立在地上化一阵, 裂缝收得快一点
const RELEASE_TIMES := {"pillar": 0.6, "rift": 0.35}
## 每一种样子自己活几秒(<= 0 = 一直播, 等宿主放开)
const LIFETIMES := {"impact": 0.34, "explosion": 0.5, "thunder": 0.5, "shield_ring": 0.55, "fireball": 0.0, "pillar": 0.0, "rift": 0.0}

## 四个属性的颜色(和女巫师纹章 / 元素技能特效颜色一个路子)
const FIRE := Color("ff7a2a")
const FIRE_HOT := Color("ffd66b")
const FIRE_DEEP := Color("e8401f")
const ICE := Color("8ee6ff")
const ICE_DEEP := Color("3fa9e6")
const ICE_WHITE := Color("f2fcff")
const LIGHT := Color("ffe066")
const LIGHT_VIOLET := Color("b48cff")
const DARK := Color("7a2ee6")
const DARK_DEEP := Color("1a0a2e")
const DARK_EDGE := Color("b06cff")
const DARK_LINE := Color("e9d2ff")
## 闪电折线每一节落点的横向偏移(从上往下, 原点 = 地面上的落点; 不用随机数)
const BOLT_X := [6.0, -10.0, 14.0, -18.0, 9.0, -6.0, 16.0, -4.0, 0.0]
const BOLT_TOP := 760.0                 ## 闪电从多高劈下来

## 这个场景是哪一种样子(场景文件里设)
@export var look := "impact"

var _t := 0.0                          ## 活了几秒
var _released_at := -1.0               ## 宿主放开它的那一刻(-1 = 还没)

func _physics_process(delta: float) -> void:
	_t += delta
	if _released_at >= 0.0:
		queue_redraw()
		if _t - _released_at >= _release_time():
			# 放开之后它挂在一个空了的 ArtNode 下面(见 Hazard.release_visual): 一起放掉
			if get_parent() is ArtNode:
				get_parent().queue_free()
			queue_free()
		return
	var life := float(LIFETIMES.get(look, 0.0))
	if life > 0.0 and _t >= life:
		# 播完了: 藏起来、不走时间, 等宿主没(宿主靠 ArtNode 判断画不画占位, 见 Hazard.shows_visual——它自己没了宿主就回去画占位了)
		visible = false
		set_physics_process(false)
		return
	queue_redraw()

## 宿主要没了(Hazard.release_visual): 一直播的收一下再没, 已经播完的到时间跟着没
func release() -> void:
	if _released_at < 0.0:
		_released_at = _t
		visible = true
		set_physics_process(true)

func _draw() -> void:
	match look:
		"fireball":
			_fireball()
		"explosion":
			_explosion()
		"pillar":
			_pillar()
		"thunder":
			_thunder()
		"rift":
			_rift()
		"shield_ring":
			_shield_ring()
		_:
			_impact()

## 0 ~ 1 的一段进度, 先快后慢
static func _ease_out(t: float) -> float:
	var c := clampf(t, 0.0, 1.0)
	return 1.0 - (1.0 - c) * (1.0 - c)

## 这一种离开宿主之后收多久
func _release_time() -> float:
	return float(RELEASE_TIMES.get(look, RELEASE_TIME))

## 一直播的那种收尾时的 shrink: 没放开是 1, 放开之后从 1 退到 0
func _shrink() -> float:
	if _released_at < 0.0:
		return 1.0
	return 1.0 - _ease_out((_t - _released_at) / _release_time())

## 地上的一个实心椭圆
func _ellipse(at: Vector2, r: Vector2, tint: Color) -> void:
	var pts := PackedVector2Array()
	for i in 44:
		var a := TAU * float(i) / 44.0
		pts.append(at + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_colored_polygon(pts, tint)

## 地上的一个椭圆环
func _ring(r: Vector2, tint: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in 44:
		var a := TAU * float(i) / 44.0
		pts.append(Vector2(cos(a) * r.x, sin(a) * r.y))
	pts.append(pts[0])
	draw_polyline(pts, tint, width, true)

## 从地面上飞出去的碎屑: count 条短线的头在半径 r0 上、尾巴再往外 tail, 越飞越淡
func _shards(r0: float, tail: float, tint: Color, count: int) -> void:
	for i in count:
		var a := TAU * float(i) / float(count) + 0.26
		var dir := Vector2(cos(a), sin(a))
		draw_line(dir * r0, dir * (r0 + tail), tint, 3.0, true)

## 重击: 命中处一圈往外炸的冲击环 + 四散的法力碎屑(一次性的)
func _impact() -> void:
	var e := _ease_out(_t / 0.3)
	var fade := 1.0 - _t / 0.34
	draw_circle(Vector2.ZERO, lerpf(18.0, 64.0, e), Color(1.0, 1.0, 1.0, 0.45 * fade))
	draw_arc(Vector2.ZERO, lerpf(26.0, 170.0, e), 0.0, TAU, 48, Color(LIGHT_VIOLET, fade), lerpf(11.0, 2.0, e), true)
	draw_arc(Vector2.ZERO, lerpf(14.0, 120.0, e), 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.7 * fade), lerpf(5.0, 1.0, e), true)
	_shards(lerpf(24.0, 124.0, e), 6.0 + 34.0 * (1.0 - e), Color(LIGHT_VIOLET, 0.9 * fade), 12)

## 火球术: 飞行物的弹体——一层层的火光包着一个白核, 身后拖一串火星(一直播; 没了的时候缩没)
func _fireball() -> void:
	var k := _shrink()
	var pulse := 1.0 + 0.07 * sin(_t * 42.0)
	# 尾迹: 本地的 -x 是身后(节点朝左的时候 scale.x 取负)。越靠后越小、越淡、越红
	for i in 9:
		var u := float(i) / 8.0
		var at := Vector2(-26.0 - 150.0 * u, sin(_t * 26.0 + float(i) * 0.8) * 6.0 * u)
		draw_circle(at, (15.0 - 11.0 * u) * k, Color(FIRE_HOT.lerp(FIRE_DEEP, u), (0.85 - 0.7 * u) * k))
	draw_circle(Vector2.ZERO, 58.0 * pulse * k, Color(FIRE_DEEP, 0.22 * k))
	draw_circle(Vector2.ZERO, 44.0 * pulse * k, Color(FIRE, 0.6 * k))
	draw_circle(Vector2.ZERO, 30.0 * pulse * k, Color(FIRE_HOT, 0.95 * k))
	draw_circle(Vector2.ZERO, 18.0 * pulse * k, Color(1.0, 1.0, 1.0, k))

## 火球打中: 一团往外炸开的火 + 一圈火环(一次性的; 火星粒子在场景里)
func _explosion() -> void:
	var e := _ease_out(_t / 0.45)
	var fade := 1.0 - _t / 0.5
	draw_circle(Vector2.ZERO, lerpf(30.0, 150.0, e), Color(FIRE_DEEP, 0.5 * fade))
	draw_circle(Vector2.ZERO, lerpf(24.0, 110.0, e), Color(FIRE, 0.7 * fade))
	draw_circle(Vector2.ZERO, lerpf(14.0, 56.0, e), Color(FIRE_HOT, 0.8 * fade))
	draw_arc(Vector2.ZERO, lerpf(30.0, 200.0, e), 0.0, TAU, 48, Color(FIRE_HOT, fade), lerpf(12.0, 2.0, e), true)
	_shards(lerpf(26.0, 150.0, e), 6.0 + 30.0 * (1.0 - e), Color(FIRE_HOT, 0.9 * fade), 14)

## 一根冰晶: 底在 base 上, 半宽 w、高 h; 右半面暗一点、一条白的高光
func _crystal(base: Vector2, w: float, h: float, alpha: float) -> void:
	if h <= 0.0 or w <= 0.0:
		return
	var tip := base + Vector2(0.0, -h)
	var left := base + Vector2(-w, 0.0)
	var right := base + Vector2(w, 0.0)
	draw_colored_polygon(PackedVector2Array([left, tip, base]), Color(ICE, 0.85 * alpha))
	draw_colored_polygon(PackedVector2Array([tip, right, base]), Color(ICE_DEEP, 0.8 * alpha))
	draw_line(base + Vector2(-w * 0.35, -h * 0.18), base + Vector2(-w * 0.06, -h * 0.86), Color(ICE_WHITE, 0.9 * alpha), 3.0, true)
	draw_polyline(PackedVector2Array([left, tip, right]), Color(ICE_WHITE, 0.7 * alpha), 2.0, true)

## 冰刃: 地上一片霜, 当中一根大冰晶、两旁各一根小的(先长出来; 宿主没了化掉)。场景按各自的圆的大小缩放
func _pillar() -> void:
	var grow := _ease_out(_t / 0.14)
	var k := _shrink()
	var h := 300.0 * grow * k
	var w := 62.0 * (0.4 + 0.6 * grow) * (0.5 + 0.5 * k)
	_ellipse(Vector2(0.0, 6.0), Vector2(w * 2.4, w * 0.85), Color(ICE, 0.26 * k))
	_ring(Vector2(w * 2.4, w * 0.85), Color(ICE_WHITE, 0.5 * k), 2.0)
	_crystal(Vector2(-w * 1.05, 2.0), w * 0.42, h * 0.48, k)
	_crystal(Vector2(w * 1.05, 2.0), w * 0.36, h * 0.38, k)
	_crystal(Vector2(0.0, 0.0), w, h, k)

## 雷击: 一道从天上劈下来的闪电(紫色的晕 + 金色的身 + 白色的芯, 两条分叉)+ 落点一圈光环(一次性的)。
## 头两帧最亮, 之后闪两下散掉
func _thunder() -> void:
	var e := _ease_out(_t / 0.4)
	var flash := 1.0
	if _t > 0.1:
		flash = (1.0 - (_t - 0.1) / 0.4) * (0.45 + 0.55 * (1.0 if fmod(_t, 0.08) < 0.04 else 0.0))
	# 落点: 地上的光 + 往外扩的光环
	_ellipse(Vector2.ZERO, Vector2(lerpf(40.0, 110.0, e), lerpf(16.0, 44.0, e)), Color(LIGHT, 0.4 * (1.0 - e)))
	_ring(Vector2(lerpf(30.0, 124.0, e), lerpf(12.0, 50.0, e)), Color(LIGHT, 1.0 - e), lerpf(8.0, 2.0, e))
	var pts := PackedVector2Array()
	pts.append(Vector2(18.0, -BOLT_TOP))
	for i in BOLT_X.size():
		pts.append(Vector2(BOLT_X[i], -BOLT_TOP + BOLT_TOP * float(i + 1) / float(BOLT_X.size())))
	draw_polyline(pts, Color(LIGHT_VIOLET, 0.35 * flash), 30.0, true)
	draw_polyline(pts, Color(LIGHT, 0.8 * flash), 12.0, true)
	draw_polyline(pts, Color(1.0, 1.0, 1.0, flash), 4.0, true)
	# 两条分叉: 从第 3 / 第 6 节往斜下方甩出去
	for fork in [[3, Vector2(72.0, 96.0)], [6, Vector2(-84.0, 74.0)]]:
		var from: Vector2 = pts[fork[0]]
		var out: Vector2 = fork[1]
		var branch := PackedVector2Array([from, from + out * 0.45 + Vector2(out.y * 0.25, 0.0), from + out])
		draw_polyline(branch, Color(LIGHT, 0.7 * flash), 6.0, true)
		draw_polyline(branch, Color(1.0, 1.0, 1.0, 0.8 * flash), 2.0, true)

## 竖着的一片裂缝: 两道弧合成的透镜形(里头是紫黑的, 当中一道亮缝), 绕着它的三道斩击, 从外圈往缝里飞的暗尘(画出来的, 不用随机数);
## 地上一圈暗紫的椭圆 = 吸力的范围(一直播; 没了的时候合上)
func _rift() -> void:
	var k := _shrink()
	var pulse := 1.0 + 0.1 * sin(_t * 7.0)
	var h := 320.0 * (0.35 + 0.65 * k)
	var w := 44.0 * pulse * k
	var mid := Vector2(0.0, -h * 0.5)
	_ellipse(Vector2.ZERO, Vector2(220.0, 88.0), Color(DARK_DEEP, 0.34 * k))
	_ring(Vector2(220.0, 88.0), Color(DARK_EDGE, 0.75 * k), 3.0)
	# 斩击: 绕着缝的中段转的三段弧(压扁成围着缝的一个竖着的圈)
	draw_set_transform(mid, 0.0, Vector2(0.62, 1.0))
	for i in 3:
		var a := _t * 3.4 + TAU * float(i) / 3.0
		draw_arc(Vector2.ZERO, 128.0, a, a + 1.1, 18, Color(DARK_LINE, 0.55 * k), 4.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 暗尘: 从外圈打着旋飞进缝里
	for i in 16:
		var p := fmod(_t * 0.8 + float(i) * 0.618, 1.0)
		var ang := float(i) * 2.39996 + _t * 1.6
		var reach := 250.0 * (1.0 - p) * (0.7 + 0.3 * sin(float(i) * 1.7))
		draw_circle(mid + Vector2(cos(ang) * reach * 0.75, sin(ang) * reach * 0.4), (2.0 + 4.0 * p) * k, Color(DARK_EDGE, p * k))
	# 裂缝: 外圈一道边、透镜形的暗芯、里头一层紫、当中一道亮缝
	var edge := PackedVector2Array()
	var core := PackedVector2Array()
	for i in 25:
		var u := float(i) / 24.0
		edge.append(Vector2(-w * sin(PI * u), -h * (1.0 - u)))
		core.append(Vector2(-w * 0.42 * sin(PI * u), -h * (1.0 - u) * 0.97 - h * 0.015))
	for i in 25:
		var u := 1.0 - float(i) / 24.0
		edge.append(Vector2(w * sin(PI * u), -h * (1.0 - u)))
		core.append(Vector2(w * 0.42 * sin(PI * u), -h * (1.0 - u) * 0.97 - h * 0.015))
	draw_colored_polygon(edge, Color(DARK_DEEP, 0.94 * k))
	var outline := edge.duplicate()
	outline.append(edge[0])
	draw_polyline(outline, Color(DARK_EDGE, 0.8 * k), 5.0, true)
	draw_colored_polygon(core, Color(DARK, 0.75 * k))
	draw_line(Vector2(0.0, -h * 0.96), Vector2(0.0, -h * 0.04), Color(DARK_LINE, 0.95 * k), 3.0, true)

## 魔法护盾: 脚下往外扩的两圈光环 + 八粒往上飘的碎光(一次性的)
func _shield_ring() -> void:
	var e := _ease_out(_t / 0.5)
	var fade := 1.0 - _t / 0.55
	_ring(Vector2(lerpf(40.0, 170.0, e), lerpf(16.0, 68.0, e)), Color(ICE, 0.9 * fade), lerpf(7.0, 2.0, e))
	_ring(Vector2(lerpf(26.0, 120.0, e), lerpf(10.0, 48.0, e)), Color(LIGHT_VIOLET, 0.75 * fade), lerpf(5.0, 1.5, e))
	for i in 8:
		var a := TAU * float(i) / 8.0
		var at := Vector2(cos(a) * lerpf(30.0, 140.0, e), sin(a) * lerpf(12.0, 56.0, e) - 70.0 * e)
		var r := 9.0 * (1.0 - e) + 1.0
		draw_colored_polygon(PackedVector2Array([at + Vector2(0.0, -r), at + Vector2(r, 0.0), at + Vector2(0.0, r), at + Vector2(-r, 0.0)]),
			Color(ICE_WHITE if i % 2 == 0 else LIGHT_VIOLET, fade))
