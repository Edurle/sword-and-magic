class_name CastMark
extends Node2D
## 每一段出手前贴在地板上的实际范围。只读动作计时，不参与攻击判定，不另起计时器。
## 外沿是判定区，内圈合到外沿时生效。青盾可挡，橙色破防，紫色抓取，朱红移出，金绿为友军增益。

var _unit: Monster
var _move: AttackDef
var _shape: HitArea
var _fixed := false
var beat := 0
var span := 0.0
var type: AttackTell.Kind

static func show_move(unit: Monster, move: AttackDef, landing: Vector2) -> CastMark:
	var mark := CastMark.new()
	mark._unit = unit
	mark._move = move
	mark.beat = unit._next_segment
	mark.type = AttackTell.kind(move)
	mark.span = move.active_from + unit.cast_left() - unit.attack_time
	mark._fixed = move.targeted
	if move.kind == AttackDef.Kind.BUFF:
		var radius := move.buff_radius if unit.shares_buff(move) else unit.footprint
		mark._shape = HitArea.ellipse(0, 0, radius.x, radius.y)
	else:
		mark._shape = move.ground_area()
	unit.arena.add_child(mark)
	mark.global_position = landing if mark._fixed else mark._origin()
	return mark

func _origin() -> Vector2:
	return _unit.global_position + Vector2(_unit.facing * _move.reach, 0)

func _physics_process(_delta: float) -> void:
	if not live():
		queue_free()
		return
	if not _fixed:
		global_position = _origin()
	queue_redraw()

func live() -> bool:
	return not is_queued_for_deletion() and is_instance_valid(_unit) and _unit.arena == get_parent() \
		and not _unit.is_queued_for_deletion() and _unit.state == Entity.State.ATTACK and _unit.attack_def != null \
		and beat == _unit._next_segment and beat < _unit._segments.size() and _unit._segments[beat] == _move

func left() -> float:
	return maxf(0.0, _unit.cast_left() + _move.active_from - _unit.attack_time)

func progress() -> float:
	return clampf(1.0 - left() / maxf(0.001, span), 0.0, 1.0)

func aimed_at(p: Player) -> bool:
	if type == AttackTell.Kind.LEAVE:
		return _shape.meets_circle(global_position, _unit.facing, p.global_position, p.circle_radius())
	return type != AttackTell.Kind.SHOT and Hitbox.new(_unit, _move).reaches(p)

func scenery() -> bool:
	return type == AttackTell.Kind.SHOT and _unit.tactics != null and _unit.tactics.shot != null and _unit.tactics._aim == _move

## 预警仍然在地面层。将伤害区的外接矩形交给遮挡层，施法者在障碍前方时也能看见后方的落点。
func danger_rect() -> Rect2:
	if type in [AttackTell.Kind.ALLY, AttackTell.Kind.SHOT] or not live() or not is_visible_in_tree():
		return Rect2()
	return _shape.world_rect(global_position, _unit.facing)

## 直线预警读条从施法者向前铺，不随目标移动。宽度与判定共用，镜像时保持远端不变。
func sweep(fill: float) -> Rect2:
	var box := _shape.world_rect(Vector2.ZERO, _unit.facing)
	var strip := box
	strip.size.x *= fill
	if _unit.facing < 0:
		strip.position.x = box.end.x - strip.size.x
	return strip

func _draw() -> void:
	if not live():
		return
	var fill := progress()
	if type == AttackTell.Kind.SHOT:
		# 实战首发由战术层绘制三路、回旋与射桶。训练和后续箭补上仍未放出的弹道。
		if _unit.tactics == null or _unit.tactics._aim != _move:
			for slope in Projectile.slopes(_move):
				var dist := Projectile.flight_range(_unit.arena,global_position,_unit.facing,_move.range,slope)
				var end := Vector2(_unit.facing,slope) * dist
				if dist > 1.0:
					draw_dashed_line(Vector2.ZERO, end, Color("192439"), 7.0, 16.0)
					draw_dashed_line(Vector2.ZERO, end, AttackTell.tint(type), 3.0, 16.0)
		return
	var ally := type == AttackTell.Kind.ALLY
	var ink := Color("09292b") if ally else Color("23172e")
	var glow := AttackTell.tint(type)
	var rim := glow.lightened(0.75)
	var pts := _shape.outline(Vector2.ZERO, _unit.facing)
	draw_colored_polygon(pts, Color(ink, 0.44))
	pts.append(pts[0])
	var box := _shape.world_rect(Vector2.ZERO, _unit.facing)
	var center := box.get_center()
	var strip := Rect2()
	if _shape.shape == HitArea.Shape.RECT:
		strip = sweep(fill)
		draw_rect(strip, Color(glow, 0.29))
		var front := strip.end.x if _unit.facing > 0 else strip.position.x
		draw_line(Vector2(front, box.position.y), Vector2(front, box.end.y), rim, 3.0, true)
	else:
		var wave := PackedVector2Array()
		for p in pts:
			wave.append(center.lerp(p, 0.18 + fill * 0.82))
		draw_colored_polygon(wave.slice(0, -1), Color(glow, 0.26))
		draw_polyline(wave, Color(ink, 0.76), 5.5, true)
		draw_polyline(wave, rim, 2.6, true)
	# 暗边压住亮地板，彩线在暗处显形。最内一线随出招提亮，外框不随进度缩放。
	draw_polyline(pts, ink, 9.0, true)
	draw_polyline(pts, glow, 5.5, true)
	draw_polyline(pts, Color(rim, 0.34 + 0.66 * fill * fill), 2.0, true)
	if _shape.shape == HitArea.Shape.RECT:
		# 抓取为相向的钩爪，破防为两条斜裂纹，小范围不挤四个箭头。
		if type == AttackTell.Kind.GRAB:
			for side in [-1, 1]:
				var mid := center + Vector2(box.size.x * side * 0.37, 0)
				var d := Vector2(-side * minf(26.0,box.size.x * 0.16),minf(21.0,box.size.y * 0.31))
				var claw := PackedVector2Array([mid + Vector2(d.x,-d.y),mid - Vector2(0,d.y),mid,mid + Vector2(0,d.y),mid + d])
				draw_polyline(claw,ink,9,true)
				draw_polyline(claw,rim,4,true)
			return
		if type == AttackTell.Kind.BREAK:
			for side in [-1, 1]:
				var at := center + Vector2(box.size.x * side * 0.21,0)
				var cut := Vector2(13 * _unit.facing, -box.size.y * 0.36)
				draw_line(at-cut,at+cut,ink,12,true)
				draw_line(at-cut,at+cut,rim,6,true)
			return
		var count := 4 if box.size.x > 220 else 2
		for i in count:
			var at := center + Vector2((float(i) - (count - 1) * 0.5) * box.size.x * 0.84 / count * _unit.facing, 0)
			var dx := Vector2(_unit.facing * minf(15, box.size.x * 0.085), 0)
			var dy := Vector2(0, minf(17, box.size.y * 0.24))
			var arrow := PackedVector2Array([at - dx - dy, at, at - dx + dy])
			draw_polyline(arrow, ink, 9.0, true)
			draw_polyline(arrow, rim if strip.has_point(at) else glow, 5.0, true)
		return
	# 不只靠红绿区分。伤害区四枚箭尖朝内，增益区为十字纹章。
	for i in 4:
		var axis := Vector2.RIGHT.rotated(i * PI * 0.5)
		var cross := axis.orthogonal()
		var at := center + axis * (box.size * 0.5)
		if ally:
			var seal := PackedVector2Array([at - axis * 14, at + cross * 13, at + axis * 14, at - cross * 13])
			draw_colored_polygon(seal, ink)
			seal.append(seal[0])
			draw_polyline(seal, glow, 2.0, true)
			draw_line(at - axis * 7, at + axis * 7, rim, 3.5, true)
			draw_line(at - cross * 7, at + cross * 7, rim, 3.5, true)
		else:
			var tip := PackedVector2Array([at - axis * 17, at + cross * 10 + axis * 4, at - cross * 10 + axis * 4])
			draw_colored_polygon(tip, rim)
			tip.append(tip[0])
			draw_polyline(tip, ink, 2.5, true)
