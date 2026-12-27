class_name AbyssMarks
extends RiteMarks
## 同一组判定绘制危险区、旧酸池、真实残影和可选祭印。预警不改变镜头、亮度或角色可见度。

const Task := AbyssRite.Task
const RED := Color("ff6353")
const LILAC := Color("e596ff")
const ACID := Color("b6ee45")
const AMBER := Color("ffba46")
static var _wolf: Texture2D

static func paint(r: AbyssRite) -> void:
	var area := r._shapes[0]
	var t := r.progress()
	for pool in r._pools:
		_fill(r,pool,ACID,0.62)
		_bubbles(r,pool)
	var tracked := r.task in [Task.HUNT,Task.LISTEN] and not r.locked
	_fill(r,area,AMBER if tracked else RED,t)
	match r.task:
		Task.GAZE:
			var eye := r.focus.lerp(Vector2.ZERO,0.5)
			_eye(r,eye,r.primed)
			var dir := Vector2(signf(r._feet().x),0)
			var at := r._feet()+Vector2(0,24)
			r._arrow(at+dir*47,-dir if r.primed else dir,GOLD)
			r._arrow(at-dir*47,-dir if r.primed else dir,GOLD)
		Task.ACID:
			_bubbles(r,area)
			_pad(r,r.goal)
			for i in 3:
				_jewel(r,r.goal.offset+Vector2((i-1)*22,-2),Vector2(10,17 if i == 1 else 10),COOL)
		Task.HUNT:
			if not r.locked:
				for i in range(0,r.trace.size(),4):
					r.draw_circle(r.trace[i],5,LILAC)
				_pad(r,r.goal)
			var p := area.offset
			_shadow(r,p)
			for i in [-1,0,1]:
				_line(r,p+Vector2(i*18-10,21),p+Vector2(i*18+12,-21),GOLD)
			if r.locked:
				_rays(r,area,true,RED)
		Task.SOUL:
			_pad(r,r.goal)
			var soul := r._feet() if r.primed else r.soul()
			var col := COOL if r.primed else GOLD
			r.draw_dashed_line(r.focus,soul,col,4,13)
			r.draw_circle(soul-Vector2(0,62),30,Color(INK,0.84))
			r.draw_circle(soul-Vector2(0,62),26,col,false,3,true)
			_jewel(r,soul-Vector2(0,62),Vector2(13,24),col)
			r._arrow(soul-Vector2(0,10),Vector2.DOWN,col)
			if not r.primed:
				r.draw_dashed_line(soul,r._destination,GOLD,3,8)
				r._gem(r._destination,GOLD)
		Task.LEAP:
			_pad(r,r.goal)
			var mid := r.focus.lerp(r.goal.offset,0.5)
			var axis := r.focus.direction_to(r.goal.offset)
			for i in range(-3,4):
				var tip := mid+axis.orthogonal()*(i*25)
				_jewel(r,tip,Vector2(12,19),AMBER if not r.primed else COOL)
			r._arrow(mid+axis*47,axis,GOLD)
		Task.LISTEN:
			var col := RED if r.locked else GOLD
			for i in 3:
				var radius := fposmod(3*t+i/3.0,1.0)
				if radius > 0.04:
					r._outline(r._oval(area.offset,area.size*radius),col,3)
			if r.locked:
				_rays(r,area,true,col)
		Task.PRISM,Task.LOCK:
			var col := GOLD if r.locked else LILAC
			if r.primed:
				_pad(r,r.goal)
				_rays(r,r.goal,true,COOL)
			else:
				r._rim(r.goal,col,t)
				if r.task == Task.LOCK:
					_chain(r,r.goal.offset,area,col)
				else:
					_line(r,Vector2(0,-94),r.goal.offset-Vector2(0,70),col)
	if r.offer != null or r.debt > 0:
		_price(r)

## 影狼跟着延迟的足迹追猎，锁定后留下原位剪影。图集缺失时爪痕和判定仍在。
static func _shadow(r: AbyssRite, p: Vector2) -> void:
	if _wolf == null:
		_wolf = RealmArt.crop(RealmArt.enemy("absus","ogre_boss","fungal_wood"))
	if _wolf == null:
		return
	var dir := -1 if p.x > r._feet().x else 1
	var box := Rect2(Vector2(-84,-180),Vector2(168,160))
	r.draw_set_transform(p,0,Vector2(-dir,1))
	r.draw_texture_rect(_wolf,box,false,Color(0.29,0.08,0.42,0.82))
	var eye := Vector2(-54,-85)
	r.draw_line(eye,eye-Vector2(24,0),LILAC,3,true)
	r.draw_circle(eye,5,GOLD)
	r.draw_set_transform(Vector2.ZERO)

static func _pad(r: AbyssRite, pad: HitArea) -> void:
	r.draw_colored_polygon(pad.outline(Vector2.ZERO,1), Color("0e3440de"))
	r._rim(pad,COOL,0.38)
	for i in 4:
		r._gem(pad.offset+Vector2.from_angle(i*PI*0.5)*pad.size,GOLD)

static func _bubbles(r: AbyssRite, pool: HitArea) -> void:
	for i in 11:
		var v := Vector2.from_angle(2.4*i)
		var point := pool.offset+v*pool.size*(0.43+0.13*(i%4))
		var scale := fposmod(r.progress()*2.3+i*0.36,1.0)
		r.draw_circle(point,4+10*scale,Color(ACID,1.0-0.63*scale),false,3,true)

static func _eye(r: AbyssRite, p: Vector2, shut: bool) -> void:
	var col := COOL if shut else LILAC
	var iris := PackedVector2Array()
	for i in 40:
		var a := i*TAU/40
		iris.append(p+Vector2(cos(a)*80,sin(a)*absf(sin(a))*42))
	r.draw_colored_polygon(iris,INK)
	iris.append(iris[0])
	r.draw_polyline(iris,col,4,true)
	for side: int in [-1,1]:
		_jewel(r,p+Vector2(side*83,0),Vector2(12,9),GOLD)
		_jewel(r,p+Vector2(0,side*44),Vector2(7,13),GOLD)
	if shut:
		_line(r,p-Vector2(60,0),p+Vector2(60,0),COOL)
	else:
		r.draw_circle(p,30,LILAC)
		_jewel(r,p,Vector2(10,28),INK)
		r.draw_arc(p,35,-PI*0.5,TAU*r.still/0.30-PI*0.5,32,GOLD,4,true)

static func _chain(r: AbyssRite, p: Vector2, area: HitArea, col: Color) -> void:
	for side in [-1,1]:
		var to := area.offset+Vector2(side*area.size.x,0)
		var start := p-Vector2(0,51)
		_line(r,start,to,col)
		for i in range(1,13):
			var center := start.lerp(to,i/13.0)
			r.draw_circle(center,9,INK)
			r.draw_circle(center,8,col,false,3,true)

static func _price(r: AbyssRite) -> void:
	# 祭印消失后两枚棱钻留在首领脚下，显示当轮交易依然生效。
	var p := Vector2(0,26)
	if r.offer != null:
		p = r.offer.offset
		r.draw_colored_polygon(r.offer.outline(Vector2.ZERO,1), Color("331438eb"))
		r._rim(r.offer,LILAC,r.charge/AbyssRite.CHARGE)
		if r.charge > 0:
			r.draw_arc(p,30,-PI*0.5,TAU*r.charge/AbyssRite.CHARGE-PI*0.5,40,GOLD,4,true)
	for i in 2:
		_jewel(r,p+Vector2(i*29-14,0),Vector2(12,19),LILAC if i < r.debt else INK)
	var title := I18n.t("Corruption · Risk for time")
	if r.debt > 0 or r.charge > 0:
		title = I18n.t("Risk +50% · Counter +1.2s") if r.debt == 2 else I18n.t("Risk +25% · Counter +0.6s")
	var font := UiKit.font()
	var base := p-Vector2(font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x*0.5,45 if r.offer != null else -29)
	r.draw_string_outline(font,base,title,HORIZONTAL_ALIGNMENT_LEFT,-1,17,7,INK)
	r.draw_string(font,base,title,HORIZONTAL_ALIGNMENT_LEFT,-1,17,LILAC)

static func impact(r: AbyssRite, success: bool) -> void:
	if success:
		_spark(r,Vector2(0,-120),"glint",Vector2.ONE*1.36)
		return
	var fx: String = ["gloam","briar","cut","glacier","midnight","blaze","fault","earthfall"][r.task]
	var center := r._shapes[0].world_rect(Vector2.ZERO,1).get_center()
	_spark(r,center-Vector2(0,60),fx,Vector2(1.5,1.13))
