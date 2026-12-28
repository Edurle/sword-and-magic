class_name TerraMarks
extends RiteMarks
## 荒芜首领预警。赤金危险区、青色落点和镜面轨迹分别绘制，日晷刻度跟随实际充能。
const HOT := Color("ff6743")
const VIOLET := Color("daafff")
const SUN := Color("ffbd39")
const Task = TerraRite.Task

static func paint(r: TerraRite) -> void:
	var t := r.progress()
	if r.task == Task.REPLAY:
		_trail(r)
	if r.task == Task.CUT and not r.locked:
		_clock(r,r._feet(),Vector2(80,43),GOLD,t/0.41)
		return
	for area in r._shapes:
		_fill(r,area,HOT,t)
	match r.task:
		Task.REWIND:
			var bite := r._shapes[0]
			_rays(r,bite,true,GOLD)
			_clock(r,bite.offset,bite.size*0.79,HOT,t)
		Task.CUT,Task.BACK:
			_shade(r,r.focus if r.task == Task.CUT else r.anchor)
		Task.DIAL:
			_clock(r,r.sun.offset,r.sun.size,SUN,minf(1,r.charge/TerraRite.CHARGE))
			_jewel(r,r.sun.offset,Vector2(16,22),SUN)
		Task.WARP:
			if not r.primed:
				_line(r,r.gate.offset,r.goal.offset,VIOLET)
				_portal(r,r.gate.offset,COOL)
		Task.LEAP:
			for i in range(-3,4):
				r._arrow(r.focus+Vector2(i*88,-11),Vector2.UP,GOLD)
				r._arrow(r.focus+Vector2(i*88,10),Vector2.UP,GOLD)
		Task.BEAM,Task.AFTER,Task.PINCER:
			for area in r._shapes:
				var center := area.offset+area.size*0.5
				var dir := center.direction_to(r.goal.offset)
				for i in [1,2,3]:
					r._arrow(center+dir*i*25,dir,GOLD)
	if r.goal == null:
		return
	var area := r.goal
	var at := area.offset
	var col := VIOLET if r.task == Task.WARP and not r.primed else COOL
	r.draw_colored_polygon(area.outline(Vector2.ZERO,1),Color("20334ab5"))
	r._rim(area,col,t)
	_jewel(r,at,Vector2(12,17),col)
	if r.task == Task.WARP and not r.primed:
		_portal(r,at,VIOLET)
	elif r.task == Task.REWIND and not r.locked:
		_rays(r,area,false,GOLD)
	else:
		for s in [-1,1]:
			r._arrow(at+Vector2(s*42,0),Vector2(-s,0),col)

static func _clock(r: TerraRite, at: Vector2, size: Vector2, col: Color, fill: float) -> void:
	r.draw_set_transform(at,0,Vector2(1,size.y/size.x))
	r.draw_circle(Vector2.ZERO,size.x,Color("34133195"))
	r.draw_arc(Vector2.ZERO,size.x,0,TAU,64,INK,11,true)
	r.draw_arc(Vector2.ZERO,size.x,0,TAU,64,col,3,true)
	r.draw_arc(Vector2.ZERO,size.x,-PI*0.5,fill*TAU-PI*0.5,64,GOLD,8,true)
	for i in 12:
		var n := Vector2.from_angle(TAU*i/12.0)
		r.draw_line(n*size.x,n*(size.x-(23 if i%3 == 0 else 11)),GOLD,4,true)
	_line(r,Vector2.ZERO,Vector2.UP.rotated(TAU*fill)*size.x*0.71,col)
	r.draw_set_transform(Vector2.ZERO)

static func _portal(r: TerraRite, at: Vector2, col: Color) -> void:
	r.draw_set_transform(at-Vector2(0,69),0,Vector2(0.64,1))
	r.draw_circle(Vector2.ZERO,72,Color("170d3898"))
	for i in [59,72]:
		r.draw_arc(Vector2.ZERO,i,0,TAU,52,INK,9,true)
		r.draw_arc(Vector2.ZERO,i,0,TAU,52,col,4,true)
	_jewel(r,Vector2(0,-67),Vector2(12,17),col)
	r.draw_set_transform(Vector2.ZERO)

static func _shade(r: TerraRite, at: Vector2) -> void:
	var art := r.unit.illustration
	var tex := RealmArt.crop(art)
	var dir := at.direction_to(r.goal.offset)
	if tex != null:
		var h := 174.0
		var w := h*tex.get_width()/tex.get_height()
		r.draw_set_transform(at-dir*96,0,Vector2(1 if dir.x >= 0 else -1,1))
		r.draw_texture_rect(tex,Rect2(-w*0.5,-h,w,h),false,Color(1.42,0.81,1.70,0.80))
		r.draw_set_transform(Vector2.ZERO)
	for i in 4:
		r._arrow(at-dir*(25+i*29),-dir,GOLD)
	for flip in [-1,1]:
		var blade := PackedVector2Array([at-Vector2(0,10),at-dir*90+dir.orthogonal()*flip*20,at-dir*167,at-dir*86+dir.orthogonal()*flip*34])
		r.draw_colored_polygon(blade,GOLD)

static func _trail(r: TerraRite) -> void:
	if not is_instance_valid(r.echo) or r.primed:
		return
	var trace := r.echo.trace
	var n := r.echo.release if r.locked and r.echo.release >= 0 else trace.size()-1
	for i in range(0,n,6):
		var a := trace[i]
		var b := trace[mini(n,i+6)]
		if a.distance_to(b) > 3:
			_line(r,a,b,VIOLET)
			_jewel(r,a,Vector2(5,8),VIOLET)
	if not r.locked:
		_clock(r,r._feet(),Vector2(79,43),VIOLET,r.progress()/TerraRite.RECORD)

static func impact(r: TerraRite, success: bool) -> void:
	if success:
		_spark(r,Vector2(0,-120),"glint",Vector2.ONE*1.36)
		return
	var fx: String = ["earthfall","gloam","gloam","cut","fault","earthfall","cut","cut","midnight","gloam"][r.task]
	for area in r._shapes:
		var center := area.world_rect(Vector2.ZERO,1).get_center()
		_spark(r,center-Vector2(0,60),fx,Vector2(1.5,1.13))
