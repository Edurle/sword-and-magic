class_name SkyMarks
extends RiteMarks
## 红金表示伤害和倒计时，碧色表示路线与可互动的落点。风弹飞行与风墙开合使用同一剩余时间。
const HOT := Color("ff6847")
const ROSE := Color("ff8abc")
const SUN := Color("ffc64c")
const Task := SkyRite.Task

static func paint(r: SkyRite) -> void:
	var area := r._shapes[0]
	var p := r.goal.offset
	var done := r.primed and r.task != Task.DIVE
	var color := COOL if done else HOT
	if r.task == Task.DIVE and not r.locked:
		color = SUN
	_fill(r,area,color,r.progress())
	if r.task == Task.DIVE:
		_rays(r,area,r.locked,GOLD)
	if r.task == Task.WALL:
		_mirror(r,p)
	elif r.task == Task.RUN:
		_chain(r,area,color)
	elif r.task == Task.FORD:
		_ripples(r,area)
	if r.locked and r.task == Task.DIVE:
		return
	if r.vent != null and r.vent != r.goal:
		_pad(r,r.vent)
		_lift(r,r.vent.offset)
		r.draw_dashed_line(r.vent.offset,p,GOLD,3,9)
	_pad(r,r.goal)
	match r.task:
		Task.CHASE:
			if not done:
				_feather(r,p)
		Task.LIFT:
			_lift(r,p)
		Task.DIVE:
			var flower := r.kind == SkyRite.Kind.GARDENER
			for i in 8:
				var v := Vector2.from_angle(i*PI/4.0)
				_jewel(r,p+v*Vector2(37,20),Vector2(8,11),ROSE if flower else SUN)
			r.draw_circle(p,11,SUN)
		Task.RUN:
			if done:
				_jewel(r,p,Vector2(11,16),COOL)
			else:
				_anchor(r,p)
		Task.FORD:
			for i in 3:
				r.draw_arc(p,11+i*8,-PI+i,1.3+i,22,COOL,4,true)
		Task.CROSS:
			r._arrow(p,r.focus.direction_to(p),GOLD)
		Task.LAND:
			_jewel(r,p,Vector2(16,25),COOL)
			r._arrow(p-Vector2(0,39),Vector2.DOWN,GOLD)

static func _chain(r: SkyRite, area: HitArea, color: Color) -> void:
	var box := area.world_rect(Vector2.ZERO,1)
	var delta := 1.0-r.progress()
	var end := box.position.x + box.size.x*(delta if r.focus.x < 0 else 1.0-delta)
	for edge: float in [box.position.y,box.end.y]:
		for i in 26:
			var link := Vector2(box.position.x+16+i*34,edge)
			if absf(link.x-end) < 23:
				_jewel(r,link,Vector2(13,11),color)
			else:
				var path := PackedVector2Array()
				for k in 13:
					path.append(link+Vector2.from_angle(k*PI/6)*Vector2(17,6 if i%2 == 0 else 3))
				r.draw_polyline(path,INK,6,true)
				r.draw_polyline(path,GOLD,2,true)

static func _ripples(r: SkyRite, area: HitArea) -> void:
	for i in 3:
		var scale := fposmod(r.progress()+float(i)/3,1.0)
		if scale < 0.05:
			continue
		var oval := HitArea.ellipse(area.offset.x,area.offset.y,area.size.x*scale,area.size.y*scale)
		r._outline(oval,Color(COOL,0.58),3)

static func _pad(r: SkyRite, pad: HitArea) -> void:
	r.draw_colored_polygon(pad.outline(Vector2.ZERO,1), Color("164052cb"))
	r._rim(pad,COOL,0.35)
	for i in 4:
		r._gem(pad.offset + Vector2.from_angle(i*PI*0.5)*pad.size, GOLD)

static func _anchor(r: SkyRite, p: Vector2) -> void:
	r.draw_circle(p+Vector2(0,-18),8,GOLD,false,4,true)
	_line(r,p+Vector2(0,-11),p+Vector2(0,19),GOLD)
	_line(r,p+Vector2(-14,-6),p+Vector2(14,-6),GOLD)
	r.draw_arc(p-Vector2(0,7),25,0.36,PI-0.36,24,GOLD,5,true)

static func _lift(r: SkyRite, p: Vector2) -> void:
	for i in 3:
		var tip := p+Vector2((i-1)*24,-31 if i != 1 else -55)
		_line(r,tip,tip+Vector2(0,44),COOL)
		r._arrow(tip,Vector2.UP,GOLD)

static func _feather(r: SkyRite, p: Vector2) -> void:
	var tip := p-Vector2(0,111)
	r.draw_dashed_line(p,tip,COOL,4,9)
	r.draw_circle(tip,34,Color("183048c9"))
	r.draw_circle(tip,34,GOLD,false,3,true)
	var wing := PackedVector2Array([tip+Vector2(-14,17),tip+Vector2(-13,-3),tip+Vector2(19,-26),
		tip+Vector2(13,-3),tip+Vector2(2,1),tip+Vector2(10,2),tip+Vector2(-2,13)])
	r.draw_colored_polygon(wing,COOL)
	_line(r,tip+Vector2(-19,24),tip+Vector2(11,-13),GOLD)

static func _mirror(r: SkyRite, p: Vector2) -> void:
	# 把镜面放在踏板朝向首领的一侧，站上踏板也能看见回弹。
	var base := p
	p += Vector2(103 if p.x < 0 else -103,0)
	_line(r,base,p,COOL)
	var mirror := RealmArt.crop(RealmArt.find("artifacts_zephyr","wind_mirror"))
	if mirror != null:
		r.draw_texture_rect(mirror,Rect2(p-Vector2(69,132),Vector2(138,138)),false)
	else:
		r.draw_circle(p-Vector2(0,63),57,COOL,false,8,true)
	var source := Vector2(0,-144)
	var wall := p-Vector2(0,64)
	var t := clampf((r.remaining()-SkyRite.RETURN)/1.34,0.0,1.0)
	var col := ROSE if r.kind == SkyRite.Kind.GARDENER else SUN
	if r.locked:
		if not r.primed:
			return
		col = COOL
		t = 1.0-r.remaining()/SkyRite.RETURN
	r.draw_dashed_line(source,wall,Color(GOLD,0.72),3,13)
	var seed := wall.lerp(source,t)
	r.draw_circle(seed,24,Color(INK,0.74))
	for i in 5:
		var v := Vector2.from_angle(i*TAU/5.0+t*PI)
		r.draw_circle(seed+v*12,8,col)
	_jewel(r,seed,Vector2(10,15),GOLD)

static func impact(r: SkyRite, success: bool) -> void:
	if success:
		var point := Vector2(0,-118) if r.task == Task.WALL else r.goal.offset
		_spark(r,point,"glint",Vector2.ONE*1.15)
		return
	var fx: String = ["hook","feather","fault","fault","echo","storm","briar","sun"][r.task]
	if r.kind == SkyRite.Kind.GARDENER:
		fx = "briar"
	if r.kind == SkyRite.Kind.EYE:
		fx = "storm"
	var center := r._shapes[0].world_rect(Vector2.ZERO,1).get_center()
	_spark(r,center-Vector2(0,52),fx,Vector2(1.55,1.18))
