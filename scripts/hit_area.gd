class_name HitArea
extends Resource
## 一段判定在地上的范围(任务 64): 人物 / 怪物的攻击和技能在地面(横向 x 纵深)上占的一块。
## 目标(人物 / 怪物 / 可破坏物)有自己的受击圆(圆心 = 脚底, 半径 hurt_radius), 这一块和那个圆重合才算打得着
## (见 Hitbox.reaches / BattleSpace._resolve)。
## 老规则是"脚底在同一个纵深格(64 px)里才打得着", 那是它的简化: 现在按距离算, 不再看格子——以前同格打得着的都还打得着,
## 隔着格线但挨得近的现在也打得着。
##
## 坐标(相对放出它那一刻施放者的脚底; 朝左时横向镜像): x 向前, y 纵深(向屏幕下方 = 靠前为正)
##
## 三种形状(配置里判定段的 area, 写法见 parse; 人物技能的判定段 / 基本攻击的段、怪物的一招都能写):
##   RECT     矩形  [向前距离, 纵深偏移, 向前长度, 纵深]         刀扫过的一条、直线飞的飞行物
##   CIRCLE   圆    [向前距离, 纵深偏移, 半径]                   以一点为中心炸开的
##   ELLIPSE  椭圆  [向前距离, 纵深偏移, 横向半径, 纵深半径]     持续区域(field)本来就是它: radius / reach
## 不写 area 的近身判定 / 飞行物: 横向照 box 的 [向前距离, 向前长度], 纵深是人物表 combat.area.depth、以脚底为中点
## (AttackDef.ground_area)
##
## 高度不在这里: 判定框 box 的 [离地高度, 高度] 管打多高(Hitbox.height_band), 和目标身体的高度范围重合才打得着。
## 画出来的样子(调试绘制 F1): 地上的范围描一圈橙色, 受击圆描一圈白色(DebugOverlay)
##
## 是个 Resource 而不是 RefCounted: AttackDef 是 Resource, 上头能导出(复制一份攻击数据时带着走, 见 AttackDef.copy_all)的自定义类型只有 Resource——
## 导出成 RefCounted 的子类解析不过。每一块都是定死的数据, 复制 AttackDef 时几份共用同一块, 不改它

enum Shape { RECT, CIRCLE, ELLIPSE }

## 配置里的写法 -> Shape; 每一种后面跟着几个数
const KINDS := ["rect", "circle", "ellipse"]
const COUNTS := [4, 3, 4]
## 圆 / 椭圆的轮廓画成多少段(调试绘制)
const OUTLINE_STEPS := 40
## 求点到椭圆的最短距离时二分几回: 范围是几万, 44 回之后误差比单精度还小
const ELLIPSE_STEPS := 44

var shape := Shape.RECT
## 矩形左上角的偏移 / 圆心、椭圆心的偏移(x 向前, y 纵深)
var offset := Vector2.ZERO
## 矩形: (向前长度, 纵深); 圆: (半径, 半径); 椭圆: (横向半径, 纵深半径)
var size := Vector2.ZERO


static func rect(x: float, y: float, length: float, depth: float) -> HitArea:
	var a := HitArea.new()
	a.shape = Shape.RECT
	a.offset = Vector2(x, y)
	a.size = Vector2(length, depth)
	return a


static func circle(x: float, y: float, radius: float) -> HitArea:
	var a := HitArea.new()
	a.shape = Shape.CIRCLE
	a.offset = Vector2(x, y)
	a.size = Vector2(radius, radius)
	return a


static func ellipse(x: float, y: float, rx: float, ry: float) -> HitArea:
	var a := HitArea.new()
	a.shape = Shape.ELLIPSE
	a.offset = Vector2(x, y)
	a.size = Vector2(rx, ry)
	return a


## 和 b 是不是同一块(形状 / 偏移 / 大小都一样)
func same_as(b: HitArea) -> bool:
	return b != null and shape == b.shape and offset.is_equal_approx(b.offset) and size.is_equal_approx(b.size)


func _to_string() -> String:
	return "%s %s %s" % [KINDS[shape], str(offset), str(size)]


## 配置里的 area: {"rect": [向前距离, 纵深偏移, 向前长度, 纵深]} / {"circle": [向前距离, 纵深偏移, 半径]} /
## {"ellipse": [向前距离, 纵深偏移, 横向半径, 纵深半径]}——只能写一种; 长度 / 纵深 / 半径都要 > 0。
## 没写返回 null(用默认的, 见 AttackDef.ground_area); 写错了记一条错误(fail)、也当没写
static func parse(v, where: String, fail: Callable) -> HitArea:
	if v == null:
		return null
	if not (v is Dictionary) or (v as Dictionary).size() != 1 or not KINDS.has(str((v as Dictionary).keys()[0])):
		fail.call("%s 要写成 {\"rect\": [向前距离, 纵深偏移, 向前长度, 纵深]} / {\"circle\": [..., 半径]} / {\"ellipse\": [..., 横向半径, 纵深半径]} 里的一种: '%s'" % [where, str(v)])
		return null
	var d: Dictionary = v
	var kind := KINDS.find(str(d.keys()[0]))
	var nums = d[d.keys()[0]]
	var count: int = COUNTS[kind]
	var ok: bool = nums is Array and (nums as Array).size() == count
	if ok:
		for k in count:
			var n = nums[k]
			ok = ok and (n is int or n is float) and is_finite(float(n))   # 布尔不是 int / float, 不用单列
	if not ok:
		fail.call("%s 的 %s 要是 %d 个数: '%s'" % [where, KINDS[kind], count, str(nums)])
		return null
	var values: Array[float] = []
	for k in count:
		values.append(float(nums[k]))
	# 前两个是位置, 可正可负; 后面的(长度 / 纵深 / 半径)都要 > 0
	for k in range(2, count):
		if values[k] <= 0.0:
			fail.call("%s 的 %s: 长度 / 纵深 / 半径要 > 0: '%s'" % [where, KINDS[kind], str(nums)])
			return null
	match kind:
		0:
			return rect(values[0], values[1], values[2], values[3])
		1:
			return circle(values[0], values[1], values[2])
		_:
			return ellipse(values[0], values[1], values[2], values[3])


## 这个范围摆在 origin(脚底, 世界坐标)、朝向 facing(1 右 / -1 左)上时, 圆心在 p、半径 r 的圆和它重不重合(碰到就算)
func meets_circle(origin: Vector2, facing: int, p: Vector2, r: float) -> bool:
	var d := p - origin
	d.x *= float(facing)   # 朝左时横向镜像: 换算成"向前"的坐标
	match shape:
		Shape.RECT:
			# 矩形上离圆心最近的那一点到圆心的距离不超过半径
			var near := d.clamp(offset, offset + size)
			return d.distance_squared_to(near) <= r * r
		Shape.CIRCLE:
			return d.distance_to(offset) <= r + size.x
		_:
			return ellipse_distance(d - offset, size.x, size.y) <= r


## 目标的受击圆在不在自己的纵深范围里: 目标的脚底比自己靠前 gap(负 = 靠后)像素、受击圆的半径是 r。
## 只看纵深, 横向够不够得到不在里头——怪物 AI 用它决定"要不要先凑纵深, 还是可以走近了出手"(见 Monster._depth_reaches)
func depth_reaches(gap: float, r: float) -> bool:
	var span := depth_span()
	return span.x <= gap + r and span.y >= gap - r


## 纵深的范围 [靠后的一沿, 靠前的一沿](相对脚底, 向屏幕下方为正)
func depth_span() -> Vector2:
	match shape:
		Shape.RECT:
			return Vector2(offset.y, offset.y + size.y)
		Shape.CIRCLE:
			return Vector2(offset.y - size.x, offset.y + size.x)
		_:
			return Vector2(offset.y - size.y, offset.y + size.y)


## 横向的范围 [近端, 远端](相对脚底, 世界坐标的方向: 朝左时已经镜像过来, 近端照样是小的那个)
func x_span(facing: int) -> Vector2:
	var span := Vector2(offset.x, offset.x + size.x)
	if shape != Shape.RECT:
		span = Vector2(offset.x - size.x, offset.x + size.x)
	return Vector2(-span.y, -span.x) if facing < 0 else span


## 摆在 origin、朝向 facing 上时的轮廓(世界坐标): 矩形是四个角, 圆 / 椭圆是一圈(OUTLINE_STEPS 段)。调试绘制用
func outline(origin: Vector2, facing: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var dir := float(facing)
	if shape == Shape.RECT:
		for corner in [Vector2(offset.x, offset.y), Vector2(offset.x + size.x, offset.y), offset + size, Vector2(offset.x, offset.y + size.y)]:
			pts.append(origin + Vector2(corner.x * dir, corner.y))
		return pts
	for i in OUTLINE_STEPS:
		var a := TAU * float(i) / float(OUTLINE_STEPS)
		pts.append(origin + Vector2((offset.x + cos(a) * size.x) * dir, offset.y + sin(a) * size.y))
	return pts


## 摆在 origin、朝向 facing 上时包住它的矩形(世界坐标)
func world_rect(origin: Vector2, facing: int) -> Rect2:
	var span := x_span(facing)
	var depth := depth_span()
	return Rect2(origin + Vector2(span.x, depth.x), Vector2(span.y - span.x, depth.y - depth.x))


## 点 q 到中心在原点、横向半径 a、纵深半径 b 的椭圆的最短距离(点在椭圆里是 0)。圆和椭圆碰没碰到靠它: 半径 <= 它就是碰到了。
## 解的是"椭圆上离 q 最近的那一点": 它在 (a^2 qx / (a^2 + t), b^2 qy / (b^2 + t)), t 由那一点落在椭圆上定下来——
## 这个方程的左边在 t > -b^2 上是一路变小的, 所以二分它。
## q 的纵坐标是 0 的时候不用解: 椭圆里的已经在下面返回 0 了, 外面的最近点就是横向的那一头 (a, 0)
static func ellipse_distance(q: Vector2, a: float, b: float) -> float:
	var px := absf(q.x)
	var py := absf(q.y)
	if a < b:
		# 下面按 a >= b 推的: 让 a 是大的那个半径, 坐标跟着对调
		var big := a
		a = b
		b = big
		var wide := px
		px = py
		py = wide
	if px * px / (a * a) + py * py / (b * b) <= 1.0:
		return 0.0
	if py == 0.0:
		return px - a
	var qa := a * a
	var qb := b * b
	var low := -qb
	var high := 2.0 * (a * px + b * py) + qa + qb   # 这儿方程的左边一定 < 0(两头都比 1 的一半小)
	for i in ELLIPSE_STEPS:
		var t := (low + high) * 0.5
		var u := qa + t
		var v := qb + t
		var f := qa * px * px / (u * u) + qb * py * py / (v * v) - 1.0
		if f > 0.0:
			low = t
		else:
			high = t
	var t := (low + high) * 0.5
	return Vector2(qa * px / (qa + t) - px, qb * py / (qb + t) - py).length()
