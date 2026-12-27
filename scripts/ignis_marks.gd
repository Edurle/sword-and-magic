class_name IgnisMarks
extends RefCounted
## 炽色实线标危险边界，青色标避险路线，金色标出招时机。所有计时取自同一次攻击。

const INK := MonsterRite.INK
const GOLD := MonsterRite.EDGE
const COOL := MonsterRite.MINT
const HOT := Color("ff6940")
const AMBER := Color("ffb932")
const VIOLET := Color("e897ff")
const Task := IgnisRite.Task

static func impact(r: IgnisRite) -> void:
	var spot := r._shapes[0].world_rect(Vector2.ZERO,1).get_center()
	var fx := r._effect
	var scale := Vector2(1.65,0.94)
	match r.task:
		Task.GAP:
			for y in [-1,1]:
				var base := r.goal.offset + Vector2(503,47 + y * 118)
				for x in [-1,0,1]:
					_spark(r,base+Vector2(x*307,-27),"fire_arc",Vector2(1.06,0.58))
			return
		Task.OUT,Task.IN:
			scale = Vector2(2.35,1.14) if r.task == Task.IN else Vector2(1.15,0.79)
		Task.COVER,Task.DRIFT:
			spot = r.goal.offset
			fx = "steam"
		Task.JUMP:
			for x in [-1,0,1]:
				_spark(r,spot+Vector2(x*280,-49),"fault",Vector2(1.38,0.74))
			return
		Task.MIRROR:
			spot = r.goal.offset
	_spark(r,spot-Vector2(0,48),fx,scale)

static func _spark(r: IgnisRite, spot: Vector2, fx: String, size: Vector2) -> void:
	var spec := FxDB.effect(fx).duplicate()
	if not spec.is_empty():
		spec.offset = Vector2.ZERO
		spec.scale = size
		ArtFx.spawn(r.arena,r.arena.to_local(r.global_position+spot),spec,r.unit.facing)

static func _fill(r: IgnisRite, area: HitArea, col: Color, t: float) -> void:
	var center := area.world_rect(Vector2.ZERO,1).get_center()
	var points := area.outline(Vector2.ZERO,1)
	r.draw_colored_polygon(points,Color(INK,0.44))
	if t > 0.01:
		for i in points.size():
			points[i] = center.lerp(points[i],t)
		r.draw_colored_polygon(points,Color(col,0.36))
	r._rim(area,col,t)

static func _line(r: IgnisRite, a: Vector2, b: Vector2, col: Color) -> void:
	r.draw_line(a,b,INK,8,true)
	r.draw_line(a,b,col,3,true)

static func _rays(r: IgnisRite, area: HitArea, inward: bool, col: Color) -> void:
	for i in 8:
		var v := Vector2.from_angle(i * PI / 4.0)
		var at := area.offset + v * (area.size + Vector2(15,15))
		r._arrow(at, -v if inward else v, col)

static func _jewel(r: IgnisRite, at: Vector2, size: Vector2, col: Color) -> void:
	var a := Vector2(size.x,0)
	var b := Vector2(0,size.y)
	var points := PackedVector2Array([at-b,at+a,at+b,at-a])
	r.draw_colored_polygon(points,col)
	r.draw_colored_polygon(PackedVector2Array([at+a,at+b,at-a]),Color(INK,0.57))
	r.draw_colored_polygon(PackedVector2Array([at-b,at-a,at]),Color.WHITE)
	points.append(points[0])
	r.draw_polyline(points,INK,4,true)
	r.draw_polyline(points,Color(GOLD,0.9),1.5,true)

static func _mirror(r: IgnisRite, area: HitArea, true_glass: bool) -> void:
	var tint := (COOL if r.primed else AMBER) if true_glass else VIOLET
	_fill(r,area,tint,1)
	var p := area.offset
	_jewel(r,p-Vector2(0,32),Vector2(26,48),tint)
	if true_glass:
		for sign_x in [-1,1]:
			var v := Vector2(sign_x,0)
			r._arrow(p + v * 51,-v,tint)
	else:
		_line(r,p-Vector2(28,7),p+Vector2(28,-59),VIOLET)

static func _strike(r: IgnisRite, at: Vector2) -> void:
	var tint := GOLD if r.primed else HOT
	for i in 4:
		var v := Vector2.from_angle(i * PI * 0.5)
		r._arrow(at+v*Vector2(83,52),-v,tint)
	_jewel(r,at,Vector2(28,42) if r.primed else Vector2(17,29),tint)
	if r.primed:
		_line(r,at-Vector2(56,0),at+Vector2(56,0),GOLD)
		for i in [-1,1]:
			r._gem(at+Vector2(43*i,-22),GOLD)

static func paint(r: IgnisRite) -> void:
	var area := r._shapes[0]
	var t := r.progress()
	var center := area.world_rect(Vector2.ZERO,1).get_center()
	var col := VIOLET if r.task == Task.MIRROR else HOT
	if r.task == Task.STRIKE and r.primed:
		col = AMBER
	_fill(r,area,col,t)
	match r.task:
		Task.GAP:
			var mid := r.goal.offset + r.goal.size * 0.5
			_fill(r,r.goal,COOL,1)
			for x in range(-2,3):
				var p := mid + Vector2(x*174,0)
				for y in [-1,1]:
					r._arrow(p+Vector2(0,y*47),Vector2(0,-y),COOL)
				r._gem(p,COOL)
		Task.OUT,Task.IN:
			var core := r.goal if r.task == Task.IN else area
			if r.task == Task.IN:
				_fill(r,core,COOL,1)
			else:
				r._outline(r.goal,Color(COOL,0.85),3)
			for k in [0.28,0.54,0.78]:
				var ring := core.size * float(k)
				r._outline(HitArea.ellipse(center.x,center.y,ring.x,ring.y),Color(GOLD,0.72),2)
			_rays(r,core,r.task == Task.IN,COOL)
		Task.COVER:
			var p := r.goal.offset
			var dir := -p.normalized() if not p.is_zero_approx() else Vector2.RIGHT
			var ore := p + dir*Vector2(102,60)
			for i in [-1,1]:
				var end: Vector2 = p + dir.orthogonal()*Vector2(90,48)*i
				_line(r,Vector2.ZERO,end,AMBER)
			_fill(r,r.goal,COOL,1)
			for i in [-1,1,0]:
				_jewel(r,ore+Vector2(i*27,abs(i)*17-29),Vector2(26,49-abs(i)*21),Color("86beef"))
			r._arrow(p,-dir,COOL)
		Task.LURE:
			if not r.locked:
				_fill(r,r.goal,COOL,1)
				_rays(r,r.goal,true,COOL)
			else:
				_rays(r,area,false,GOLD)
			var p := r.goal.offset
			for i in [-1,1]:
				_line(r,p,p+Vector2(i*24,-i*14),AMBER)
				_line(r,p+Vector2(i*24,-i*14),p+Vector2(i*69,i*7),AMBER)
			r._gem(p,COOL if r.primed else GOLD)
		Task.JUMP:
			var rad := area.size * (1.0-t*0.88)
			r._outline(HitArea.ellipse(center.x,center.y,rad.x,rad.y),GOLD,3)
			for x in range(-2,3):
				var p := center + Vector2(x*165,31)
				r._arrow(p,Vector2.UP,COOL)
				r._arrow(p-Vector2(0,18),Vector2.UP,GOLD)
		Task.STRIKE:
			_strike(r,Vector2(183 * r.unit.facing,23))
		Task.MIRROR:
			if r.decoy != null:
				_mirror(r,r.decoy,false)
			_mirror(r,r.goal,true)
		Task.DRIFT:
			var p := r.goal.offset
			r.draw_dashed_line(r._start,r._end,GOLD,4,14)
			r._gem(r._end,GOLD)
			_fill(r,r.goal,COOL,1)
			# 浮岩用不规则的玄武岩边和熔金裂纹区别于固定掩体，青色外沿仍是脚点判定。
			var rim := r.goal.outline(Vector2.ZERO,1)
			for i in rim.size():
				rim[i] = p.lerp(rim[i],0.84+0.05*sin(i*2.73))
			r.draw_colored_polygon(rim,Color("524046"))
			rim.append(rim[0])
			r.draw_polyline(rim,Color("fab562"),2,true)
			for i in [-1,1]:
				var joint := p+Vector2(38*i,7)
				_line(r,p+Vector2(13*i,-36),joint,AMBER)
				_line(r,joint,p+Vector2(25*i,33),AMBER)
				_line(r,joint,p+Vector2(69*i,-9),GOLD)
			if p.distance_to(r._end) > 10:
				r._arrow(p,(r._end-p).normalized(),GOLD)
			var frac := clampf(r.cooling/(r.def.cast_time+r._beats.back())/IgnisRite.DRIFT_TIME,0,1)
			r.draw_rect(Rect2(p+Vector2(-72,59),Vector2(144,12)),INK)
			r.draw_rect(Rect2(p+Vector2(-69,62),Vector2(138*frac,6)),COOL)
	if r._beats.size() > 1:
		for i in r._beats.size():
			r._gem(Vector2((i - (r._beats.size()-1)*0.5)*25,55),COOL if i<r._next else GOLD)
