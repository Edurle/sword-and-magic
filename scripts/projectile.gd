class_name Projectile
extends Hazard
## 飞行物(技能判定段的 kind = shot 或职业普攻的 shot, 和 DNF 的子弹 / 剑气一样): 朝施放者的朝向直线飞, 地上的范围(HitArea)和判定框都跟着它走——
## 谁的受击圆碰到它、高度又够得着, 谁挨打(任务 64, 见 Hitbox.reaches)。
##
##   - 判定框跟着它走, 每程每个目标只结算一次(没掷中也是); 伤害 / 命中率 / 暴击 / 等级压制按施放者算(Hitbox.attacker)
##   - 职业普攻的 shot_targets 限制贯穿人数，未命中不计。
##   - pierce 不写 = 穿过去(每个目标吃一下, 飞到头才没), false = 第一次命中之后就没
##   - 怪物瞄准机关的单发弹道按锁定点算斜率，不转向，目标消失时不能穿过原落点追人。
##   - 人物放的飞行物也打得碎可破坏物(BattleSpace._resolve_breakable): 不穿透的打中一个就没了, 和打中人一样
##   - spread > 0 的三路每程共用一份目标记录，整发只回一次凝神。侧路的纵深偏移按横向距离算，不随左右朝向颠倒。
##   - returning 的各路在射程或场地边界处沿各自原线折回，去回各判一次，回到发射点消失。
##   - 其余飞满 range(像素), 或者脚底出了场地, 就没了; 放出它的实体被释放 / 挪走了也跟着没(Hazard)
##   - 在空中放出来的飞在空中(离地高度 = 起飞时施放者的), 所以能越过矮的怪、够得着高的
## 分路画蜂刺，回旋画锯刃，shape 为 arrow / rivet 时使用箭矢或铆钉的静态外形，其他画面是占位的: 一个按技能特效颜色画的光点拖着一条尾迹。判定段写了自己的画面(AttackDef.visual, 任务 66)就换上它: 摆在判定框的中心、跟着它飞,
## 没了的时候留在原地自己收尾(SkillFx 的收尾)

var travelled := 0.0
var _box: Hitbox = null

var scenery: SceneryShot
var _slope := 0.0
var _origin := Vector2.ZERO
var _turn := 0.0
var _back := false
var _volley: Dictionary = {}
var _return_volley: Dictionary = {}

## 每前进一个水平像素，脚点沿纵深移动多少。分路时中心先登记，后两路和它共用命中记录。
static func slopes(shot: AttackDef) -> Array[float]:
	var lanes: Array[float] = [0.0]
	if shot.spread > 0.0:
		lanes.append(-shot.spread)
		lanes.append(shot.spread)
	return lanes

## 地面预警与回旋的折返点使用同一段距离。贴近上下边沿的侧路提前截断。
static func flight_range(arena: Arena, origin: Vector2, facing: int, length: float, slope := 0.0) -> float:
	var bounds := arena.ground_rect()
	var side := bounds.end.x - origin.x if facing > 0 else origin.x - bounds.position.x
	if slope != 0.0:
		var edge := bounds.end.y if slope > 0.0 else bounds.position.y
		side = minf(side, (edge - origin.y) / slope)
	return clampf(side, 0.0, length)

## 返回中心一支，三路各自挂在同一 World 下，分别参与纵深排序。每次发射独立，彼此不借用上一轮的记录。
static func launch(world: Node, arena: Arena, caster: Entity, def: AttackDef, plan: SceneryShot = null) -> Projectile:
	var center: Projectile
	for slope in slopes(def):
		var p := Projectile.new()
		p._origin = caster.global_position
		p._slope = slope
		if plan != null:
			p.scenery = plan
			var offset := plan.point - p._origin
			p._slope = offset.y / maxf(absf(offset.x), 1.0)
		if center == null:
			center = p
		else:
			p._volley = center._volley
			p._return_volley = center._return_volley
		if def.returning:
			p._turn = flight_range(arena, p._origin, caster.facing, def.range, p._slope)
		p._enter(world, arena, caster, def)
	return center

## 俯射以实际弹道高度参与 Hitbox 的高度相交。到地面后平飞，纵深和高度互不借位。
func _descend(step: float) -> void:
	height = maxf(0, height - def.descent * step)
	if _visual != null:
		_visual.position.y = _draw_y()
		var slope := -_slope if _back else _slope
		_visual.rotation = atan(slope + (def.descent if height > 0 else 0.0)) * facing

func _ready() -> void:
	_box = Hitbox.new(caster, def, self)
	if def.spread > 0.0:
		# BattleSpace 先登记目标再掷命中。因此贴脸三支重叠时，命中和 Miss 都只算一回。
		_box.victims = _volley
	hitboxes.append(_box)
	mount_visual(Vector2(0.0, _draw_y()))
	if _visual != null and _slope != 0.0:
		_visual.rotation = atan(_slope) * facing
	if def.descent > 0:
		_descend(0.0)
	if battle != null:
		battle.hit_landed.connect(_on_hit_landed)
		battle.breakable_hit.connect(_on_breakable_hit)

func _physics_process(delta: float) -> void:
	if is_queued_for_deletion():
		return
	if scenery != null and (not scenery.live(arena) or travelled >= absf(scenery.point.x - _origin.x)):
		vanish()
		return
	var step := def.shot_speed * delta
	travelled += step
	if def.descent > 0:
		_descend(step)
	queue_redraw()
	if def.returning:
		_fly_back()
		return
	global_position.x += float(facing) * step
	if _slope != 0.0:
		global_position.y = _origin.y + travelled * _slope
	if travelled >= def.range or not arena.ground_rect().has_point(global_position):
		vanish()

## travelled 是去回合计的路程。跨过折返点的余量归回程，施放者随后移动也不会改变终点。
func _fly_back() -> void:
	if travelled >= 2.0 * _turn:
		global_position = _origin
		vanish()
		return
	if not _back and travelled >= _turn:
		_back = true
		facing = -facing
		if _visual != null:
			_visual.set_facing(facing)
			if def.descent > 0.0:
				_descend(0.0)
		# 回程是新的判定段，重置命中、暴击、贯穿人数和音效记录。
		var paid := _box.aim_paid
		var action := _box.action
		_box = Hitbox.new(caster, def, self)
		if def.spread > 0.0:
			_box.victims = _return_volley
		_box.action = action
		_box.aim_paid = paid  # 回程能再伤害，但整次施放只回一次凝神。
		hitboxes[0] = _box
	var offset := travelled - 2.0 * _turn if _back else travelled
	global_position = _origin + Vector2(facing * offset, absf(offset) * _slope)

## 打中了人: 不穿透的到此为止(把自己的判定撤掉, BattleSpace 结算完这一下就不再拿它打别人)
func _on_hit_landed(_attacker: Entity, _target: Entity, hitbox: Hitbox, _damage: int) -> void:
	# 三路到边缘的时间不同。用同一次发射共用的记录辨认同伴，不让其他施放或下一段借用凝神。
	if def.spread > 0.0 and hitbox.aim_paid and (is_same(hitbox.victims, _volley) or is_same(hitbox.victims, _return_volley)):
		_box.aim_paid = true
	_consume(hitbox)

## 打中了可破坏物(见 BattleSpace._resolve_breakable): 不穿透的也到此为止
func _on_breakable_hit(_attacker: Entity, hitbox: Hitbox, _breakable: Breakable) -> void:
	_consume(hitbox)

## 不穿透的: 把自己的判定撤掉、没了。别人的判定框不理
func _consume(hitbox: Hitbox) -> void:
	if hitbox == _box and (not def.pierce or (def.shot_targets > 0 and hitbox.landed_count >= def.shot_targets)):
		hitboxes.erase(hitbox)
		release_visual()
		queue_free()

## 光点画在离节点原点多高(y 向上为负): 判定框的中心。节点原点是脚底, 在空中放出来的要再往上 height——
## 画面和判定框一样高, 不然空中放的刀看着是贴着地面飞的
func _draw_y() -> float:
	return -height - (def.box.position.y + def.box.size.y * 0.5)

func _draw() -> void:
	if not draws_placeholder():
		return
	var c := def.fx_color
	if def.spread > 0.0 or def.returning or def.returned:
		# 脚点阴影与投影高度分开，飞行途中仍能看清所在纵深。
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.23) * def.fx_size)
		draw_circle(Vector2.ZERO, 29.0, Color("2a1329", 0.42), true, -1.0, true)
		draw_circle(Vector2.ZERO, 18.0, Color(c, 0.7), true, -1.0, true)
		draw_set_transform(Vector2(0, _draw_y()), atan(-_slope if _back else _slope) * facing, Vector2(facing, 1) * def.fx_size)
		if def.returning:
			_draw_saw(c)
		else:
			_draw_sting(c)
		return
	if def.shot_shape != "":
		draw_set_transform(Vector2(0, _draw_y()), 0, Vector2(facing, 1))
		var ink := Color("382336")
		var gold := Color("ffe6a2")
		if def.shot_shape == "arrow":
			var width := 10.0 if def.charge_cost > 0 else 6.0
			draw_line(Vector2(-82, 0), Vector2(10, 0), ink, 5, true)
			draw_line(Vector2(-82, 0), Vector2(10, 0), gold, 2, true)
			for side: int in [-1, 1]:
				var vane := PackedVector2Array([Vector2(-80, 0), Vector2(-90, side * width), Vector2(-69, side * width), Vector2(-55, 0)])
				draw_colored_polygon(vane, c)
				draw_polyline(vane, ink, 1.4, true)
			var head := PackedVector2Array([Vector2(29, 0), Vector2(-3, -width), Vector2(3, 0), Vector2(-3, width)])
			draw_colored_polygon(head, c)
			draw_polyline(head + PackedVector2Array([head[0]]), ink, 1.7, true)
			draw_line(Vector2(4, 0), Vector2(24, 0), Color.WHITE, 2, true)
		else:
			draw_line(Vector2(-43, 0), Vector2(-6, 0), Color(c, 0.55), 5, true)
			draw_rect(Rect2(-18, -7, 28, 14), ink)
			draw_rect(Rect2(-16, -5, 24, 10), c)
			draw_rect(Rect2(-18, -8, 6, 16), gold)
			draw_line(Vector2(-13, -3), Vector2(7, -3), Color.WHITE, 2, true)
		return
	draw_line(Vector2(-float(facing) * 46.0, _draw_y()), Vector2(0.0, _draw_y()), Color(c, 0.45), 5.0)
	draw_set_transform(Vector2(0.0, _draw_y()), 0.0, Vector2(1.7, 0.8))
	draw_circle(Vector2.ZERO, 13.0 * def.fx_size, Color(c, 0.9))
	draw_circle(Vector2.ZERO, 6.5 * def.fx_size, Color(1.0, 1.0, 1.0, 0.95))

## 蜂刺的亮面、节纹与细长尾光沿弹道翻转。
func _draw_sting(c: Color) -> void:
	var ink := Color("332131")
	var light := c.lightened(0.72)
	draw_colored_polygon(PackedVector2Array([Vector2(-97, 0), Vector2(-5, -9), Vector2(14, 0), Vector2(-5, 9)]), Color(c, 0.4))
	for side: int in [-1, 1]:
		draw_line(Vector2(-54, side * 7), Vector2(-14, side * 6), light, 1.6, true)
	var body := PackedVector2Array([Vector2(-25, 0), Vector2(-12, -11), Vector2(9, -9), Vector2(36, 0), Vector2(9, 9), Vector2(-12, 11)])
	draw_colored_polygon(body, ink)
	draw_polyline(body + PackedVector2Array([body[0]]), light, 1.6, true)
	draw_colored_polygon(PackedVector2Array([Vector2(-9, -9), Vector2(-2, -8), Vector2(-11, 8), Vector2(-17, 4)]), c)
	draw_colored_polygon(PackedVector2Array([Vector2(6, -7), Vector2(33, 0), Vector2(-2, 7)]), c)
	draw_colored_polygon(PackedVector2Array([Vector2(6, -6), Vector2(33, 0), Vector2(4, 0)]), light)

## 锯齿的相位跟随真实路程。拖尾始终在运动方向后面，折返时同时换向。
func _draw_saw(c: Color) -> void:
	var ink := Color("17333c")
	var light := c.lightened(0.76)
	draw_colored_polygon(PackedVector2Array([Vector2(-105, 0), Vector2(-19, -18), Vector2(0, 0), Vector2(-19, 18)]), Color(c, 0.36))
	for side: int in [-1, 1]:
		draw_line(Vector2(-66, side * 11), Vector2(-15, side * 13), c, 2.0, true)
	var phase := travelled * 0.022
	var edge := PackedVector2Array()
	for i in 8:
		var theta := phase + i * TAU / 8.0
		edge.append(Vector2.from_angle(theta) * 23.0)
		edge.append(Vector2.from_angle(theta + 0.13) * 33.0)
		edge.append(Vector2.from_angle(theta + 0.57) * 26.0)
	draw_colored_polygon(edge, c)
	draw_polyline(edge + PackedVector2Array([edge[0]]), ink, 2.4, true)
	for i in 8:
		var tip := edge[3 * i + 1]
		draw_line(tip * 0.96, edge[3 * i + 2] * 0.94, light, 2.1, true)
	draw_circle(Vector2.ZERO, 20.0, ink, true, -1.0, true)
	draw_circle(Vector2.ZERO, 15.0, c, false, 2.0, true)
	draw_circle(Vector2.ZERO, 8.0, light, true, -1.0, true)
	draw_circle(Vector2.ZERO, 4.0, ink, true, -1.0, true)
