class_name FrostMarks
extends RiteMarks
## 冬境招式使用暖红警戒线和薄荷色站位。雪花周围的金环记录刹停时间，
## 追踪类招式的金色刻度显示锁定时刻，冰柱颜色由其自身受击状态决定。
const Task := FrostRite.Task
const HOT := Color("fa675e")
const BLUE := Color("6ddaff")
const ROSE := Color("ffadf8")
const FX := ["frost","glacier","glacier","shock","polaris","reaping","fault","glacier"]

static func impact(r: FrostRite, success: bool) -> void:
	var p := r._shapes[0].world_rect(Vector2.ZERO,1).get_center()
	if r.pillar != null:
		p = r.to_local(r.pillar.foot())
	if success and r.task in [Task.FLAME,Task.BREAK]:
		_spark(r,p-Vector2(0,70),"glacier",Vector2(2.04,1.25))
		for i in [-1,1]:
			_spark(r,p+Vector2(144*i,-28),"frost",Vector2(1.12,0.67))
	elif success:
		_spark(r,r._feet()-Vector2(0,37),"glint",Vector2(1.3,1.3))
	else:
		_spark(r,p-Vector2(0,45),FX[r.task],Vector2(2.2,0.94))

static func _flake(r: FrostRite, p: Vector2, col: Color) -> void:
	for k in 6:
		var axis := Vector2.from_angle(PI*k/3.0)
		_line(r,p,p+axis*36,col)
		for j in [-1,1]:
			_line(r,p+axis*17,p+axis*28+axis.orthogonal()*9*j,col)
	r._gem(p,GOLD)

static func _floe(r: FrostRite, area: HitArea, cracked: bool) -> void:
	var p := area.offset
	var outline := area.outline(Vector2.ZERO,1)
	for i in outline.size():
		outline[i] = p.lerp(outline[i],0.83+sin(i*1.36)*0.05)
	r.draw_colored_polygon(outline,Color("487bab"))
	outline.append(outline[0])
	r.draw_polyline(outline,BLUE,5,true)
	for i in 6:
		var axis := Vector2.from_angle(PI*i/3.0+0.27)*area.size
		var a := p+axis*0.36+axis.orthogonal()*0.12
		_line(r,p,a,HOT if cracked else BLUE)
		_line(r,a,p+axis*0.8,HOT if cracked else BLUE)

static func _cover(r: FrostRite) -> void:
	var p := r.goal.offset
	var ice := r.to_local(r.pillar.foot())
	var d := Vector2(0,53)
	var source := Vector2.ZERO
	var fan := PackedVector2Array([source,ice-d,ice+d])
	r.draw_colored_polygon(fan,Color(HOT,0.34))
	for i in [-1,1]:
		_line(r,source,ice+d*i,GOLD)
		_line(r,ice+d*i,p+d*i,COOL)
	_fill(r,r.goal,COOL,1)
	r._gem(p,COOL)
	_rays(r,r.goal,true,COOL)

static func _shatter(r: FrostRite) -> void:
	var p := r.to_local(r.pillar.foot())
	var open := r.pillar.exposed
	var tint := GOLD if open else BLUE
	var ring := r._oval(p,FrostRite.SHARDS)
	if open:
		# 碎冰只作用于敌兵，使用虚线提示范围。
		for i in 32:
			var v := Vector2.from_angle(i*TAU/32)
			var w := Vector2.from_angle((i+0.56)*TAU/32)
			r.draw_line(p+v*ring.size,p+w*ring.size,COOL,3,true)
	for s in [-1,1]:
		var axis := Vector2(s,0)
		r._arrow(p+axis*66,-axis,tint)
		r._arrow(p+axis*92,-axis,tint)

static func _mirror(r: FrostRite) -> void:
	var p := r.focus
	if not r.locked:
		for i in [-1,1]:
			_jewel(r,p+Vector2(i*93,0),Vector2(16,38),ROSE)
		return
	var axis := Vector2(r.side,0)
	for x in [74,141,208,275]:
		r._arrow(p+axis*x,axis,HOT)
	_jewel(r,p,Vector2(28,63),ROSE)
	if r.primed:
		_fill(r,r.goal,COOL,1)
		r._arrow(r.goal.offset,-axis,COOL)

static func _lance(r: FrostRite, area: HitArea) -> void:
	var tint := HOT if r.locked else GOLD
	var center := area.offset + Vector2(0,area.size.y*0.5)
	var dir := Vector2(-r.side,0)
	for i in range(50,int(area.size.x),68):
		r._arrow(center+Vector2(i,0),dir,tint)
	if r.locked:
		_fill(r,r.goal,COOL,1)
		r._gem(r.goal.offset,COOL)
		r._arrow(r.focus+(r.goal.offset-r.focus)*0.62,(r.goal.offset-r.focus).normalized(),COOL)

static func paint(r: FrostRite) -> void:
	var area := r._shapes[0]
	var t := r.progress()
	_fill(r,area,HOT,t)
	match r.task:
		Task.BRAKE:
			var p := r.goal.offset
			_fill(r,r.goal,COOL,1)
			var tint := GOLD if r.primed else COOL
			_flake(r,p,tint)
			r.draw_arc(p,43,-PI/2,-PI/2+TAU*minf(r.still/FrostRite.STILL,1),36,GOLD,5,true)
			for s in [-1,1]:
				r._arrow(p+Vector2(63*s,0),Vector2(-s,0),tint)
		Task.COVER:
			_cover(r)
		Task.BREAK,Task.FLAME:
			_shatter(r)
		Task.BAIT:
			if not r.locked:
				_fill(r,r.goal,COOL,1)
				_floe(r,r.goal,false)
				_rays(r,r.goal,true,COOL)
			else:
				_floe(r,area,true)
				_rays(r,area,false,GOLD)
		Task.COPY:
			_mirror(r)
		Task.LANCE:
			_lance(r,area)
		Task.LEAP:
			var p := r.focus
			var band := r._oval(p,area.size*(1.0-0.91*t))
			r._outline(band,GOLD,4)
			_fill(r,r.goal,COOL,1)
			_floe(r,r.goal,true)
			for x in [-1,0,1]:
				r._arrow(p+Vector2(x*116,7),Vector2.UP,GOLD)
				r._arrow(p+Vector2(x*116,-14),Vector2.UP,COOL)
	if not r.locked and r.task in [Task.BAIT,Task.FLAME,Task.LANCE]:
		var spot := r.focus+Vector2(0,65)
		if r.pillar != null:
			spot = r.to_local(r.pillar.foot())+Vector2(0,42)
		r.draw_rect(Rect2(spot-Vector2(66,6),Vector2(132,12)),INK)
		r.draw_rect(Rect2(spot-Vector2(63,3),Vector2(126*t/FrostRite.LOCK,6)),GOLD)
	if r._beats.size() > 1:
		for i in r._beats.size():
			r._gem(Vector2((i-(r._beats.size()-1)*0.5)*25,55),COOL if i < r._next else GOLD)
