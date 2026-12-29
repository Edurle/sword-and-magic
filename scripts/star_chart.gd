class_name StarChart
extends Control
## 六条星路共用一张网。点选与绘图公用锚点，金线为已激活，虚线预演下一次点亮或退还。
signal picked(id: String)
const O := Vector2(342,278)
const SKY := Color("0d1021")
const GOLD := Color("ffcf7b")
const MILK := Color("fff1ca")
var book: StarBook
var player: Player
var socket_root := ""
## 实线为当前双珠，虚线为预览。镶孔本身仍画真实收藏。
var bond := {}
var trial := false
var selected := ""
var hover := ""
var _route := []
var _cut := []
var _haze: GradientTexture2D
var _points := {}

func _init() -> void:
	mouse_exited.connect(_leave)
	ConstellationDB.ensure_loaded()
	_points[ConstellationDB.CENTER] = O
	for key: String in ConstellationDB.stars:
		var star: Dictionary = ConstellationDB.stars[key]
		var angle: float = star.sector*60.0-90.0
		var j := int(star.index)
		_points[key] = _point(angle+float([0,-15,15,0,30,0][j]),float([85,151,151,220,214,146][j]))
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0.20),Color.TRANSPARENT])
	ramp.offsets = PackedFloat32Array([0,0.47,1])
	_haze = GradientTexture2D.new()
	_haze.gradient = ramp
	_haze.fill = GradientTexture2D.FILL_RADIAL
	_haze.fill_from = Vector2(0.5,0.5)
	_haze.fill_to = Vector2(0.5,0)
	_haze.width = 192
	_haze.height = 192

func _point(angle: float, radius: float) -> Vector2:
	return (O+Vector2.from_angle(deg_to_rad(angle))*radius*Vector2(1.26,1)).round()

func point(key: String) -> Vector2:
	return _points[key]

func sync(value: StarBook, key: String) -> void:
	book = value
	selected = key
	_route = book.path(key)
	_cut = book.lost(key)
	queue_redraw()

func _leave() -> void:
	hover = ""
	mouse_default_cursor_shape = CURSOR_ARROW
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var found := ""
	for key: String in _points:
		if point(key).distance_to(event.position) <= (32 if _crown(key) else 22):
			found = key
			break
	if found != hover:
		hover = found
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if found != "" else CURSOR_ARROW
		queue_redraw()
	if found != "" and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		picked.emit(found)

func _crown(id: String) -> bool:
	return id == ConstellationDB.CENTER or ConstellationDB.stars[id].index == 3

func _glow(at: Vector2, width: float, color: Color) -> void:
	draw_texture_rect(_haze,Rect2(at-Vector2.ONE*width*0.5,Vector2.ONE*width),false,color)

func _spark(c: Vector2, outer: float, inner: float, points: int, color: Color) -> void:
	var poly := PackedVector2Array()
	for i in points*2:
		poly.append(c+Vector2.from_angle(-PI*0.5+i*PI/points)*(outer if i%2 == 0 else inner))
	draw_colored_polygon(poly,color)

func _sky() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),SKY)
	_glow(O,790,Color("334a766e"))
	_glow(O+Vector2(-176,-66),350,Color("844e8a40"))
	_glow(O+Vector2(150,12),342,Color("24687852"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 12740
	for i in 495:
		var pos := Vector2(rng.randf_range(5,size.x-5),rng.randf_range(6,size.y-6))
		var ink := Color(Color("cde3ff"),rng.randf_range(0.16,0.72))
		if i%24 == 0:
			_spark(pos,3.9,0.9,4,ink)
		else:
			draw_circle(pos,rng.randf_range(0.32,1.18),ink)
	for radius in [56,85,151,215,239,248]:
		var ring := PackedVector2Array()
		for i in 181:
			ring.append(_point(i*2,radius))
		draw_polyline(ring,Color("c5b7b52b"),1,true)
	for i in 144:
		var angle := i*2.5
		draw_line(_point(angle,240),_point(angle,249 if i%6 == 0 else 243),Color("eec78278"),1,true)
	for i in 6:
		var a := i*60.0-90.0
		draw_line(_point(a,30),_point(a,243),Color("d2b87757"),1,true)
		_spark(_point(a+30,248),6,2,4,GOLD)

func _draw() -> void:
	if book == null:
		return
	_sky()
	if socket_root != "":
		var angle: float = ConstellationDB.stars[socket_root].sector*60.0-90.0
		var area := PackedVector2Array([O])
		for i in 31:
			area.append(_point(angle-30+i*2,248))
		draw_colored_polygon(area,Color(ConstellationDB.stars[socket_root].tone,0.14))
	for id: String in ConstellationDB.links:
		for target: String in ConstellationDB.links[id]:
			if id < target:
				_edge(id,target)
	if not bond.is_empty():
		_bond_arc()
	for id: String in ConstellationDB.stars:
		_node(id)
	_core()
	if hover != "" and hover != ConstellationDB.CENTER:
		var c := point(hover)
		var star: Dictionary = ConstellationDB.stars[hover]
		var caption := I18n.t(star.name)
		if star.has("stats"):
			caption += "    " + "    ".join(StarText.stats(star.stats))
		elif star.has("mods"):
			caption += "    " + "    ".join(StarText.mods(star.mods,player))
		var width := 372 if star.has("stats") or star.has("mods") else 160
		var r := Rect2(clampf(c.x-width/2,5,size.x-width-5),c.y+30 if c.y < 70 else c.y-59,width,29)
		var rim := BattleTrim.bevel(r,5)
		draw_colored_polygon(rim,Color("171324"))
		BattleTrim.line(self,rim,GOLD)
		BattleTrim.text(self,r,caption,14,MILK)

## 沿内圈取最短弧，按共鸣档次点出一至三颗星，避开中央的总览和六个可点的镶孔。
func _bond_arc() -> void:
	var a: int = ConstellationDB.stars[bond.roots[0]].sector
	var b: int = ConstellationDB.stars[bond.roots[1]].sector
	var sweep := (b-a if b-a <= 3 else b-a-6)*60
	var tone: Color = BondText.COLORS[bond.kind]
	var start := a*60-90
	var line := PackedVector2Array()
	for i in 61:
		line.append(_point(start+sweep*i/60.0,62))
	draw_polyline(line,Color(tone,0.22),7,true)
	for i in 60:
		if not trial or i%5 < 3:
			draw_line(line[i],line[i+1],tone,2.0,true)
	for i in bond.tier:
		var pos := _point(start+sweep*0.5+(i-(bond.tier-1)*0.5)*11,62)
		_spark(pos,7.5,4,4,SKY)
		_spark(pos,6.2,2.6,4,tone)
	for key: String in bond.roots:
		draw_arc(point(key),23,0,TAU,56,tone,2.0,true)

func _lit(key: String) -> bool:
	return key == ConstellationDB.CENTER or book.lit.has(key)

func _edge(a: String, b: String) -> void:
	var start := point(a)
	var end := point(b)
	var solid := _lit(a) and _lit(b)
	var line := GOLD if solid else Color("636985")
	var preview := (a in _route and (b in _route or _lit(b))) or (b in _route and _lit(a))
	if solid:
		draw_line(start,end,Color("e99c4352"),6,true)
		if a in _cut or b in _cut:
			line = Color("ff9071")
	draw_line(start,end,line,2 if solid else 1.3,true)
	if preview:
		draw_dashed_line(start,end,Color("98efd9"),2.5,5,true)

func _core() -> void:
	_glow(O,144,Color("f4bb6160"))
	for r in [46,40,33]:
		draw_circle(O,r,Color("161a32") if r == 46 else Color("232039"))
		draw_arc(O,r,0,TAU,64,MILK if selected == ConstellationDB.CENTER or hover == ConstellationDB.CENTER else GOLD,1.4,true)
	_spark(O,39,14,8,GOLD)
	_spark(O,26,8,8,Color("693e39"))
	_spark(O,17,6,4,MILK)

## 不同种类用不同轮廓和线图标，未点亮时也能认出三种变招。
func _glyph(kind: String, c: Vector2, r: float, tint: Color) -> void:
	match kind:
		"echo":
			for i in [-1,0,1]:
				var q := c+Vector2(i*r*0.60,0)
				draw_polyline(PackedVector2Array([q+Vector2(4,-r*0.83),q+Vector2(-3,0),q+Vector2(3,0),q+Vector2(-4,r*0.83)]),tint,2.4,true)
		"focus":
			_spark(c,r,r*0.34,4,tint)
			draw_arc(c,r*0.58,0,TAU,24,tint,1.8,true)
		"bind":
			for i in [-1,1]:
				draw_arc(c+Vector2(i*4,0),r*0.62,0,TAU,24,tint,2,true)
			draw_line(c-Vector2(0,r),c+Vector2(0,r),tint,2,true)
		"prism":
			BattleTrim.line(self,PackedVector2Array([c+Vector2(0,-r),c+Vector2(r,9),c+Vector2(-r,9)]),tint,2)
			_spark(c+Vector2(0,2),7,2,4,tint)
		"tempo":
			for i in 3:
				draw_arc(c,r-3*i,0.7+i*2.0,4.2+i*2.0,24,tint,2,true)
		"storm":
			draw_arc(c,r*0.83,0,TAU,32,tint,1.7,true)
			_spark(c,r,r*0.27,6,tint)
		"mods":
			_spark(c,r,4,6,tint)
			draw_circle(c,2,SKY)
		_:
			_spark(c,r,3,4,tint)

## 特殊星用菱形金边和独立符号，与普通的四芒、六芒星区分。
func _seal(key: String,c: Vector2,chosen: bool,active: bool,tone: Color) -> void:
	var points := PackedVector2Array([Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT])
	var outline := PackedVector2Array()
	for v in points:
		outline.append(c+v*21)
	var edge := GOLD if active else tone
	_glow(c,88,Color(edge,0.73 if active or chosen else 0.26))
	draw_colored_polygon(outline,SKY.lerp(edge,0.32 if active else 0.09))
	BattleTrim.line(self,outline,edge,2)
	if chosen or key in _route or key in _cut:
		var rim := PackedVector2Array()
		for v in points:
			rim.append(c+v*25)
		BattleTrim.line(self,rim,MILK if chosen else Color("90efd7") if key in _route else Color("ff9071"),1.6)
	var ink := MILK if active else tone
	match key:
		"blood":
			draw_circle(c+Vector2(0,3),6,ink)
			draw_colored_polygon(PackedVector2Array([c+Vector2(-6,2),c+Vector2(0,-10),c+Vector2(6,2)]),ink)
			draw_circle(c+Vector2(-2,4),2,SKY)
		"ward":
			BattleTrim.line(self,PackedVector2Array([c+Vector2(-7,-6),c+Vector2(0,-8),c+Vector2(7,-6),c+Vector2(6,3),c+Vector2(0,9),c+Vector2(-6,3)]),ink,1.7)
			_spark(c,5,1.8,4,ink)
		"wound":
			for dx in [-4,0,4]:
				var h := 9 if dx == 0 else 5
				draw_line(c+Vector2(dx-3,h),c+Vector2(dx+3,-h),ink,2,true)
		"drift":
			for dy in [-4,3]:
				draw_polyline(PackedVector2Array([c+Vector2(-7,dy+4),c+Vector2(0,dy-2),c+Vector2(7,dy+4)]),ink,2,true)
		"relay":
			for d in [Vector2(-7,4),Vector2(7,4),Vector2(0,-8)]:
				draw_line(c,c+d,ink,1.8,true)
				draw_circle(c+d,2.7,ink)
	if active:
		_spark(c+Vector2(12,-12),6,2,4,GOLD)

func _node(key: String) -> void:
	var star: Dictionary = ConstellationDB.stars[key]
	var c := point(key)
	var active := _lit(key)
	var major := _crown(key)
	var tone: Color = star.tone
	var chosen := selected == key or hover == key
	if star.index == 0 and (socket_root != "" or book.jewels.sockets.has(key)):
		var stone: String = book.jewels.sockets.get(key,"")
		var rim := GOLD if active else tone
		_glow(c,76,Color(rim,0.53))
		draw_circle(c,21,SKY)
		draw_arc(c,20,0,TAU,48,rim,2 if active else 1,true)
		if stone != "":
			JewelPanel.paint(self,stone,c,17)
		else:
			draw_arc(c,16,0,TAU,36,Color(rim,0.52),1,true)
			_spark(c,9,3,4,rim)
		if chosen or socket_root == key or key in _route or key in _cut:
			draw_arc(c,25,0,TAU,48,MILK if chosen or socket_root == key else Color("90efd7") if key in _route else Color("ff9071"),2,true)
		return
	if star.has("rule"):
		_seal(key,c,chosen,active,tone)
		return
	var r := 25.0 if major else 14.0
	var tint := MILK if active else tone
	var edge := GOLD if active else tone if major else Color("747995")
	if chosen or active or major:
		_glow(c,r*4.4,Color(tone,0.75 if chosen else 0.43))
	if major:
		var rim := BattleTrim.bevel(Rect2(c-Vector2.ONE*r,Vector2.ONE*r*2),13)
		draw_colored_polygon(rim,SKY)
		BattleTrim.line(self,rim,edge,2.0)
		var label := Rect2(c.x-65,c.y+27,130,21)
		BattleTrim.text(self,label,I18n.t(star.name),15,MILK if active else tone)
	var radius := r-4 if major else r
	draw_circle(c,radius,SKY.lerp(tone,0.43 if active else 0.08))
	draw_arc(c,radius,0,TAU,32,edge,2.0 if active else 1.1,true)
	var bound: String = book.bindings.get(star.get("form",""),"")
	if bound != "":
		var skill := SkillDB.skill(bound)
		var icon := RealmArt.skill_icon(bound,skill.icon)
		var rect := Rect2(c-Vector2(17,17),Vector2(34,34))
		BattleTrim.picture(self,icon,rect,BattleTrim.bevel(rect,7),Color.WHITE)
	else:
		_glyph(key if major else "mods" if star.has("mods") else "stat",c,r*0.65,tint)
	if chosen or key in _route or key in _cut:
		var ink := MILK if chosen else Color("90efd7") if key in _route else Color("ff9071")
		draw_arc(c,r+4,0,TAU,42,ink,2.0,true)
	if active:
		_spark(c+Vector2(r*0.72,-r*0.72),6,2,4,GOLD)
