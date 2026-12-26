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

func _draw() -> void:
	if not is_instance_valid(_unit) or is_queued_for_deletion():
		return
	var fill := progress()
	var ally := _move.kind == AttackDef.Kind.BUFF
	var ink := Color("143e34") if ally else Color("7b1827")
	var glow := Color("7affb4") if ally else Color("ff663c")
	var rim := Color("ffefa5")
	var pts := _shape.outline(Vector2.ZERO, _unit.facing)
	draw_colored_polygon(pts, Color(ink, 0.36))
	pts.append(pts[0])
	draw_polyline(pts, Color(ink, 0.87), 5.5, true)
	draw_polyline(pts, glow.lerp(rim, fill * fill), 2.4, true)
	var box := _shape.world_rect(Vector2.ZERO, _unit.facing)
	if _shape.shape == HitArea.Shape.RECT:
		var strip := box
		strip.size.x *= fill
		if _unit.facing < 0:
			strip.position.x = box.end.x - strip.size.x
		draw_rect(strip, Color(glow, 0.32))
		for i in 4:
			var at := box.get_center() + Vector2((float(i) - 1.5) * box.size.x * 0.21 * _unit.facing, 0)
			var dx := Vector2(_unit.facing * 14, 0)
			var dy := Vector2(0, minf(16, box.size.y * 0.25))
			var arrow := PackedVector2Array([at - dx - dy, at, at - dx + dy])
			draw_polyline(arrow, ink, 7, true)
			draw_polyline(arrow, rim if fill * 4 > i else glow, 3, true)
		return
	var center := box.get_center()
	var wave := PackedVector2Array()
	for p in pts:
		wave.append(center.lerp(p, 0.18 + fill * 0.82))
	draw_colored_polygon(wave.slice(0, -1), Color(glow, 0.21))
	draw_polyline(wave, Color(rim, 0.92), 2.0, true)
	for i in 4:
		var axis := Vector2.RIGHT.rotated(i * PI * 0.5)
		var cross := axis.orthogonal()
		var at := center + axis * (box.size * 0.5)
		var seal := PackedVector2Array([at - axis * 10, at + cross * 6, at + axis * 10, at - cross * 6])
		draw_colored_polygon(seal, ink)
		draw_line(at - axis * 6, at + axis * 6, rim, 3.0, true)
