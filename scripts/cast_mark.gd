class_name CastMark
extends Node2D
## 读条时贴在地板上的范围。只读动作计时，不参与攻击判定，不另起计时器。
## 外沿是判定区，内圈合到外沿时生效。金绿表示友军增益，朱红表示伤害。

var _unit: Monster
var _move: AttackDef
var _shape: HitArea
var _fixed := false

static func show_move(unit: Monster, move: AttackDef, landing: Vector2) -> CastMark:
	var mark := CastMark.new()
	mark._unit = unit
	mark._move = move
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
	if not is_instance_valid(_unit) or _unit.attack_def != _move or _unit.arena != get_parent():
		queue_free()
		return
	if not _fixed:
		global_position = _origin()
	queue_redraw()

func progress() -> float:
	var duration := _move.cast_time + _move.active_from
	return clampf(1.0 - (_unit.cast_left() + _move.active_from - _unit.attack_time) / duration, 0.0, 1.0)

## 预警仍然在地面层。将伤害区的外接矩形交给遮挡层，施法者在障碍前方时也能看见后方的落点。
func danger_rect() -> Rect2:
	if _move.kind == AttackDef.Kind.BUFF or is_queued_for_deletion() or not is_visible_in_tree():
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
	if not is_instance_valid(_unit) or is_queued_for_deletion():
		return
	var fill := progress()
	var ally := _move.kind == AttackDef.Kind.BUFF
	var ink := Color("09292b") if ally else Color("401324")
	var glow := Color("46f4bd") if ally else Color("ff5033")
	var rim := Color("e1ffd8") if ally else Color("ffedac")
	var pts := _shape.outline(Vector2.ZERO, _unit.facing)
	draw_colored_polygon(pts, Color(ink, 0.44))
	pts.append(pts[0])
	var box := _shape.world_rect(Vector2.ZERO, _unit.facing)
	var center := box.get_center()
	var strip := Rect2()
	if _shape.shape == HitArea.Shape.RECT:
		strip = sweep(fill)
		draw_rect(strip, Color(glow, 0.42))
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
		for i in 4:
			var at := center + Vector2((float(i) - 1.5) * box.size.x * 0.21 * _unit.facing, 0)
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
