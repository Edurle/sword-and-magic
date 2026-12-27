class_name CollapseArt
extends RefCounted
## 场景机关沿用回廊的钟与墙。金色封扣里的亮点是剩余耐久，落点红圈与判定共用中心、半径和物理时钟。
const INK := Color("271827")
const GOLD := Color("efa952")
const LIGHT := Color("fff4be")
const ICE := Color("90ffff")
const HAZARD := Color("ff5136")

static func intact(b: Breakable) -> void:
	var at := b.size * 0.5
	b.draw_set_transform(at)
	RealmArt.draw_contact(b, Vector2.ZERO, b.size.x, 0.54 if b.def.shape != "bell" else 0.26)
	match b.def.shape:
		"wall":
			_piece(b, "parapet", Rect2(-89, -98, 178, 103))
			_fissure(b, Vector2(3, -78), 76, b.left < 3)
			if b.left == 1:
				_fissure(b, Vector2(-41, -69), 67, true)
			_seal(b, Vector2(0, -34))
		"spire":
			_piece(b, "ice_cluster", Rect2(-76, -204, 152, 213))
			if b.left == 1:
				_fissure(b, Vector2(3, -147), 115, true)
			_seal(b, Vector2(0, -34))
		"bell":
			for i in 48:
				_link(b, Vector2(0, -225 - 14 * i), i % 2, 1.0 - 0.45 * smoothstep(3, 20, i))
			for i in 6:
				_link(b, Vector2(0, -114 + 14 * i), i % 2, 1)
			_bell(b, 0.0, 1)
			_seal(b, Vector2(0, -34))

static func _piece(c: CanvasItem, id: String, rect: Rect2, alpha := 1.0) -> void:
	var art := RealmArt.crop(RealmArt.find("props", id))
	if art != null:
		c.draw_texture_rect(art, rect, false, Color(Color.WHITE, alpha))

static func _link(c: CanvasItem, p: Vector2, edge: int, fade: float) -> void:
	var width := 2.0 if edge else 5.8
	var contour := PackedVector2Array()
	for i in 17:
		contour.append(p + Vector2.from_angle(i * TAU / 16) * Vector2(width, 10))
	c.draw_polyline(contour, Color(INK, fade), 6.0, true)
	c.draw_polyline(contour, Color("b18450", fade), 3.3, true)
	c.draw_polyline(contour.slice(9, 15), Color(LIGHT, fade), 1.5, true)

static func _bell(c: CanvasItem, drop: float, fade: float) -> void:
	_piece(c, "broken_bell", Rect2(-68, -241 + drop * 101, 136, 145), fade)

static func _seal(b: Breakable, p: Vector2) -> void:
	var inset := PackedVector2Array([Vector2(0,-19), Vector2(22,0), Vector2(0,19), Vector2(-22,0), Vector2(0,-19)])
	for i in inset.size():
		inset[i] += p
	b.draw_colored_polygon(inset, INK)
	b.draw_polyline(inset, GOLD, 2.8, true)
	b.draw_polyline(inset.slice(3) + inset.slice(1,2), LIGHT, 1.4, true)
	for i in b.def.hits:
		var x := (i - (b.def.hits - 1) * 0.5) * 10.0
		var point := p + Vector2(x, 0)
		var lamp := PackedVector2Array([point + Vector2(0,-7), point + Vector2(4,0), point + Vector2(0,7), point - Vector2(4,0)])
		b.draw_colored_polygon(lamp, LIGHT if i < b.left else Color("694035"))
		if i < b.left:
			b.draw_circle(point, 7, Color(GOLD, 0.2))

static func _fissure(c: CanvasItem, p: Vector2, h: float, lit: bool) -> void:
	for branch: int in [1, -1]:
		var line := PackedVector2Array()
		for step in 8:
			var v := step / 7.0
			line.append(p + Vector2(branch * (sin(step * 2.1) * 6 + v * 22), v * h))
		c.draw_polyline(line, INK, 4.0, true)
		c.draw_polyline(line, LIGHT if lit else GOLD, 1.7, true)

static func _crystal(c: CanvasItem, base: Vector2, tip: Vector2, w: float, fade := 1.0) -> void:
	var cross := tip.normalized().orthogonal() * w
	var a := base - cross * 0.37
	var b := base + cross * 0.44
	var l := base + tip * 0.68 + cross
	var r := base + tip * 0.74 - cross
	var ridge := base + tip * 0.61 + cross * 0.1
	var top := base + tip
	var body := PackedVector2Array([a,b,l,top,r,a])
	c.draw_colored_polygon(body, Color("2777b6", fade))
	c.draw_polyline(body, Color("203a65", fade), 2.6, true)
	c.draw_colored_polygon(PackedVector2Array([a,r,ridge,base]), Color("44c5ee", fade))
	c.draw_colored_polygon(PackedVector2Array([l,top,ridge]), Color("70e7ff", fade))
	c.draw_colored_polygon(PackedVector2Array([ridge,top,r]), Color("ddfcff", fade))
	c.draw_colored_polygon(PackedVector2Array([l,ridge,base]), Color("4075d6", fade))
	c.draw_colored_polygon(PackedVector2Array([base.lerp(l,0.12),l,l.lerp(ridge,0.4)]), Color("98ffff", fade * 0.67))
	c.draw_polyline(PackedVector2Array([a,r,top,l,ridge,r]), Color(ICE, fade), 1.6, true)
	c.draw_line(top, ridge, Color(Color.WHITE, fade), 1.5, true)

static func landing(t: EnvironmentTrap) -> void:
	var r := t.def.size * 0.5
	var at := Vector2(0, r.y)
	var kind := t.def.environment
	var warn := t.state == Trap.State.WARN
	var ratio := clampf(t._t / maxf(0.01, t.def.warn if warn else t.def.active), 0, 1)
	var tint := ICE if kind == "shards" else GOLD
	var fade := 1.0 if warn else 1.0 - smoothstep(0.53, 1, ratio)
	t.draw_set_transform(at, 0, Vector2(1, r.y / r.x))
	t.draw_circle(Vector2.ZERO, r.x, Color(INK, 0.39 * fade))
	t.draw_circle(Vector2.ZERO, r.x, Color(INK, fade), false, 7, true)
	t.draw_circle(Vector2.ZERO, r.x, Color(HAZARD if warn else tint, fade), false, 4, true)
	if warn:
		var wave := maxf(1, r.x * ratio)
		t.draw_circle(Vector2.ZERO, wave, Color(HAZARD, 0.32))
		t.draw_circle(Vector2.ZERO, wave, LIGHT, false, 3.8, true)
		for i in 12:
			var dir := Vector2.from_angle(TAU * i / 12)
			t.draw_line(dir * (r.x - 16), dir * r.x, LIGHT, 3, true)
	t.draw_set_transform(at)
	if kind == "bell":
		var fall := pow(ratio, 3.0) if warn else 1.0
		if warn:
			for i in 5:
				var x := (i - 2) * 24.0
				var bottom := Vector2(x, -90 + 89 * fall)
				t.draw_line(bottom - Vector2(0, 105 * fall), bottom, Color(LIGHT, fall * 0.8), 2, true)
		_bell(t, fall, fade)
	elif kind == "shards":
		for i in 18:
			var dir := Vector2.from_angle(i * 2.4)
			var site := dir * r * (0.34 + 0.52 * fmod(i * 0.38, 1.0))
			var h := (24 + i % 4 * 8) * (0.16 + ratio * 0.32 if warn else 1.0)
			_crystal(t, site, Vector2(dir.x * h * 0.4, -h), h * 0.24, fade)
	else:
		var rubble := RealmArt.crop(RealmArt.find("props", "rock"))
		if rubble == null:
			return
		for i in 14:
			var dir := Vector2.from_angle(i * 2.4)
			var pos := dir * r * (0.42 + (i % 3) * 0.23)
			if not warn:
				pos.y -= sin(sqrt(ratio) * PI) * (26 + i % 4 * 20)
			var size := Vector2(29 + i % 4 * 6, 18 + i % 4 * 3)
			t.draw_texture_rect(rubble, Rect2(pos - size * 0.5, size), false, Color(Color.WHITE, fade))
	if warn:
		t.draw_circle(Vector2.ZERO, 17, INK)
		t.draw_circle(Vector2.ZERO, 16, GOLD, false, 2, true)
		t.draw_line(Vector2(0,-10), Vector2(0,2), LIGHT, 4, true)
		t.draw_circle(Vector2(0,9), 2.6, LIGHT)
