class_name RiteMarks
extends RefCounted
## 地面预警共用的轮廓、计时填色、连线和宝石。绘制所用的坐标均相对起手点。

const INK := MonsterRite.INK
const GOLD := MonsterRite.EDGE
const COOL := MonsterRite.MINT

static func _spark(r: MonsterRite, spot: Vector2, fx: String, size: Vector2) -> void:
	var spec := FxDB.effect(fx).duplicate()
	if not spec.is_empty():
		spec.offset = Vector2.ZERO
		spec.scale = size
		ArtFx.spawn(r.arena,r.arena.to_local(r.global_position+spot),spec,r.unit.facing)

static func _fill(r: MonsterRite, area: HitArea, col: Color, t: float) -> void:
	var center := area.world_rect(Vector2.ZERO,1).get_center()
	var points := area.outline(Vector2.ZERO,1)
	r.draw_colored_polygon(points,Color(INK,0.44))
	if t > 0.01:
		for i in points.size():
			points[i] = center.lerp(points[i],t)
		r.draw_colored_polygon(points,Color(col,0.36))
	r._rim(area,col,t)

static func _line(r: MonsterRite, a: Vector2, b: Vector2, col: Color) -> void:
	r.draw_line(a,b,INK,8,true)
	r.draw_line(a,b,col,3,true)

static func _rays(r: MonsterRite, area: HitArea, inward: bool, col: Color) -> void:
	for i in 8:
		var v := Vector2.from_angle(i * PI / 4.0)
		var at := area.offset + v * (area.size + Vector2(15,15))
		r._arrow(at, -v if inward else v, col)

static func _jewel(r: MonsterRite, at: Vector2, size: Vector2, col: Color) -> void:
	var a := Vector2(size.x,0)
	var b := Vector2(0,size.y)
	var points := PackedVector2Array([at-b,at+a,at+b,at-a])
	r.draw_colored_polygon(points,col)
	r.draw_colored_polygon(PackedVector2Array([at+a,at+b,at-a]),Color(INK,0.57))
	r.draw_colored_polygon(PackedVector2Array([at-b,at-a,at]),Color.WHITE)
	points.append(points[0])
	r.draw_polyline(points,INK,4,true)
	r.draw_polyline(points,Color(GOLD,0.9),1.5,true)
