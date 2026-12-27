class_name StrumCurrent
extends Node2D
## 回流时按当下的机关与首领脚点结算一次。残留电光在场地内淡出，不持有首领或目标。
const SPAN := 0.38
var _end := Vector2.ZERO
var _life := SPAN

static func release(r: StrumRite, source: Vector2) -> void:
	var a := r.to_global(source)
	var b := r.unit.global_position
	if a.is_equal_approx(b):
		return
	for e in r.battle.entities:
		var m := e as Monster
		if m == null or m == r.unit or m.arena != r.arena or m.team != r.unit.team or m.rank == Monster.Rank.BOSS or m.is_dead():
			continue
		var foot := m.global_position
		var near := Geometry2D.get_closest_point_to_segment(foot,a,b)
		if foot.distance_to(near) <= 45.0 + m.circle_radius():
			m.try_ailment({"kind":"stun","time":0.82,"chance":100.0,"level":m.combat_level()},r.target,m.has_shield(CharacterDB.Shield.MAGIC))
	var spark := StrumCurrent.new()
	spark.position = r.arena.to_local(a)
	spark._end = r.arena.to_local(b)-spark.position
	r.arena.add_child(spark)

func _process(dt: float) -> void:
	_life -= dt
	if _life <= 0.0:
		queue_free()
	else:
		modulate.a = clampf(_life*5.0,0,1)
		queue_redraw()

func _draw() -> void:
	var n := maxi(5,ceili(_end.length()/17.0))
	var normal := _end.normalized().orthogonal()
	var tick := floorf(_life*23)
	for side: int in [-1,1]:
		var pts := PackedVector2Array([Vector2.ZERO])
		for i in range(1,n):
			var t := float(i)/n
			var noise := sin(i*4.7+side*1.9+tick*2.5) + 0.6*sin(i*1.4-tick*side)
			var bend := sin(t*PI)*(14.0*side+noise*13.0)
			pts.append(_end*t+normal*bend)
		pts.append(_end)
		draw_polyline(pts,Color(Color("1caee8"),0.25),16,true)
		draw_polyline(pts,MonsterRite.MINT,5,true)
		draw_polyline(pts,Color.WHITE,2,true)
		for i in range(2,n,6):
			var root := pts[i]
			var joint := root+normal*side*17+_end/n
			draw_polyline(PackedVector2Array([root,joint,joint-_end/n*0.7,joint+normal*side*12]),MonsterRite.MINT,2,true)
