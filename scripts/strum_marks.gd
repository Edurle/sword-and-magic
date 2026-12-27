class_name StrumMarks
extends RiteMarks
## 紫电是受击范围，青绿标出目标，金色表示接通。正负极也用符号区分。
const Task := StrumRite.Task
const VOLT := Color("ca83ff")
const CORAL := Color("ff674c")
const FX := ["storm","plasma","echo","polaris","dynamo","shock","storm"]

static func impact(r: StrumRite, success: bool) -> void:
	if success:
		_spark(r,Vector2(0,-96),"storm",Vector2(1.24,1.04))
	else:
		for area in r._shapes:
			_spark(r,area.offset-Vector2(0,38),FX[r.task],Vector2(1.82,0.94))

static func _sign(r: StrumRite, area: HitArea, plus: bool, correct: bool) -> void:
	var col := COOL if correct else CORAL
	var p := area.offset
	_fill(r,area,col,1)
	for i in range(1,8):
		var t := fposmod(i/7.0+r.progress()*1.8,1.0)
		var pos := p*t if not correct else p*(1.0-t)
		var dir := p.normalized() if not correct else -p.normalized()
		r._arrow(pos + dir.orthogonal()*sin(t*PI)*35,dir,col)
	_jewel(r,p,Vector2(41,39),col)
	_line(r,p-Vector2(19,0),p+Vector2(19,0),Color.WHITE)
	if plus:
		_line(r,p-Vector2(0,19),p+Vector2(0,19),Color.WHITE)

static func _post(r: StrumRite, p: Vector2, col: Color) -> void:
	_line(r,p,p-Vector2(0,56),GOLD)
	_jewel(r,p-Vector2(0,57),Vector2(12,21),col)
	r._gem(p,GOLD)

static func _wire(r: StrumRite, p: Vector2) -> void:
	var along := (p-r.focus).normalized()
	var side := along.orthogonal()
	var mid := (p+r.focus)*0.5
	if not along.is_zero_approx():
		for k in [-1,1]:
			_post(r,mid+side*111*k,COOL if r.crossed else CORAL)
		for j in [0,37]:
			var prev := mid-side*111-Vector2(0,j)
			for i in range(1,13):
				var to := mid+side*(18.5*i-111)-Vector2(0,j)
				if i < 12:
					to += along*10*sin(i*5.1+floor(r._time*11))
				_line(r,prev,to,COOL if r.crossed else VOLT)
				prev = to
	_fill(r,r.goal,GOLD if r.crossed else COOL,1)
	for k in [-1,1]:
		r._arrow(p+Vector2(0,12*k),Vector2.UP,COOL)

static func _echo(r: StrumRite, t: float) -> void:
	_fill(r,r._shapes[1],VOLT,t)
	for wave in r._shapes:
		for k in [0.32,0.62,0.83]:
			r._outline(r._oval(wave.offset,wave.size*k),Color(GOLD,0.62),2)
	var a := r._shapes[0].outline(Vector2.ZERO,1)
	var b := r._shapes[1].outline(Vector2.ZERO,1)
	for points in Geometry2D.intersect_polygons(a,b):
		r.draw_colored_polygon(points,Color(COOL,0.58))
		points.append(points[0])
		r.draw_polyline(points,INK,10,true)
		r.draw_polyline(points,COOL,5,true)
	r._gem((r._shapes[0].offset+r._shapes[1].offset)*0.5,GOLD)

static func _core(r: StrumRite, p: Vector2) -> void:
	if r.primed:
		_line(r,p,Vector2.ZERO,GOLD)
		for k in [-1,1]:
			r._arrow(Vector2(86*k,6),Vector2(-k,0),GOLD)
		for i in r.strikes:
			_jewel(r,Vector2((i-(r.strikes-1)*0.5)*42,4),Vector2(19,31),GOLD)
		return
	if r.other != null:
		r.draw_dashed_line(p,r.other.offset,GOLD,5,14)
		r._outline(r.other,GOLD,4)
		r._gem(r.other.offset,GOLD)
	_fill(r,r.goal,COOL,1)
	_jewel(r,p,Vector2(21,33),COOL)
	_rays(r,r.goal,true,COOL)

static func paint(r: StrumRite) -> void:
	var area := r._shapes[0]
	var t := r.progress()
	var done := r.primed and r.task in [Task.CABLE,Task.LAND]
	var p := r.goal.offset if r.goal != null else r.focus
	_fill(r,area,COOL if done else VOLT,t)
	match r.task:
		Task.ROD:
			if r.primed:
				_rays(r,area,false,COOL)
			else:
				_fill(r,r.goal,COOL,r.charged/StrumRite.CHARGE)
			_post(r,p,GOLD if r.primed else COOL)
			r.draw_arc(p,37,-PI/2,-PI/2+TAU*minf(1,r.charged/StrumRite.CHARGE),32,GOLD,6,true)
		Task.WIRE:
			_wire(r,p)
		Task.ECHO:
			_echo(r,t)
		Task.POLE:
			if r.other != null:
				_sign(r,r.other,r.positive,false)
			_sign(r,r.goal,not r.positive,true)
		Task.CORE:
			_core(r,p)
		Task.CABLE:
			if not done:
				_rays(r,area,false,COOL)
				_line(r,r.focus,r._feet(),GOLD)
				_jewel(r,r.focus,Vector2(13,21),VOLT)
				r._gem(r._feet(),GOLD)
		Task.LAND:
			_fill(r,r.goal,GOLD if done else COOL,1)
			for i in [-1,0,1]:
				r._arrow(p+Vector2(i*36,9),Vector2.DOWN,COOL)
	if r._beats.size() > 1:
		for i in r._beats.size():
			r._gem(Vector2((i-(r._beats.size()-1)*0.5)*25,55),COOL if i < r._next else GOLD)
