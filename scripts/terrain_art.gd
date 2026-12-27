class_name TerrainArt
extends RefCounted
## 地面机关画在房间本身的地板上。时间、方向、格宽和涡眼半径均取自实际机关，不消耗游戏随机数。
const INK := Color("211928")
const BRASS := Color("d5a160")
const FLASH := Color("fff3b1")
const DANGER := Color("ff6744")
const AIR := Color("affff7")

static func paint(t: RegionalTerrain) -> void:
	var size := t.def.size
	var r := size * 0.5
	var at := Vector2(0, r.y)
	var warn := t.state == Trap.State.WARN
	var progress := clampf(t._t / maxf(0.01, t.def.warn), 0, 1) if warn else 0.0
	var live := t.state == Trap.State.FIRE
	t.draw_set_transform(at)
	match t.def.environment:
		"relay":
			_rail(t, size, progress)
		"wind":
			_wind(t, r, progress, live)
		"steam":
			_grate(t, r, progress, live)
		_:
			t.draw_set_transform(at, 0, Vector2(1, r.y / r.x))
			match t.def.environment:
				"ice":
					_ice(t, r.x)
				"sand":
					_sand(t, r.x)
				"vortex":
					_eye(t, r.x, progress, live)
				"briar":
					_vines(t, r.x, progress, live)
	t.draw_set_transform(Vector2.ZERO)

## 从现有特效序列取一帧。地面和特效都以同一格的触发时刻为准，不挂额外的动画节点。
static func _frame(c: CanvasItem, path: String, cols: int, frame: int, at: Vector2, size: Vector2, tint := Color.WHITE) -> void:
	var tex := Art.texture(path)
	if tex == null:
		return
	var cell := tex.get_size() / Vector2(cols, 2)
	var origin := Vector2(frame % cols, floori(float(frame) / cols)) * cell
	c.draw_texture_rect_region(tex, Rect2(at - size * 0.5, size), Rect2(origin, cell), tint)

## 不规则岸线。地表中央材质不盖住地砖的分缝。
static func _bank(c: CanvasItem, radius: float, base: Color, edge: Color, steps: int) -> void:
	var outer := PackedVector2Array()
	for i in steps:
		var a := i * TAU / steps
		outer.append(Vector2.from_angle(a) * radius * (0.97 + 0.031 * cos(5 * a) + 0.024 * sin(11 * a)))
	c.draw_colored_polygon(outer, base)
	BattleTrim.line(c, outer, Color(INK, 0.77), 7)
	BattleTrim.line(c, outer, edge, 3)

static func _ice(c: RegionalTerrain, r: float) -> void:
	_bank(c, r, Color("478cd4", 0.68), Color("dcfcff"), 24)
	# 折面反光、深蓝冰缝与白色岔线。
	for i in 12:
		var a := TAU * i / 12
		var p := Vector2.from_angle(a) * r * 0.92
		var q := Vector2.from_angle(a + 0.45) * r * 0.89
		var middle := Vector2.from_angle(a + sin(i) * 0.45) * r * (0.4 + 0.18 * cos(5 * a))
		var tip := Vector2.from_angle(a - 0.21) * r * 0.12
		c.draw_colored_polygon(PackedVector2Array([p, q, middle]), Color(AIR, 0.27 + 0.18 * cos(7 * a)))
		if i % 2 == 0:
			var crack := PackedVector2Array([p, middle, tip])
			c.draw_polyline(crack, Color("296bbb"), 5, true)
			c.draw_polyline(crack, AIR, 2, true)
			c.draw_line(middle, q * 0.73, AIR, 2, true)
	_frame(c, "res://assets/fx/arclight/glacier.png", 5, 4, Vector2.ZERO, Vector2.ONE * r * 1.97, Color(1, 1, 1, 0.74))
	for i in 5:
		var pos := Vector2.from_angle(i * 2.37) * r * 0.73
		UiKit.draw_compass(c, pos, 7 + 4 * sin(c._t * 3 + i), Color.WHITE)
	for i in 3:
		var x := r * (i - 1) * 0.51
		c.draw_line(Vector2(x - 42, 27), Vector2(x + 42, -32), Color("e5ffff", 0.62), 6, true)

static func _sand(c: RegionalTerrain, r: float) -> void:
	_bank(c, r, Color("a75023", 0.84), Color("ffe3a2"), 56)
	for i in 7:
		var radius := r * (0.92 - 0.127 * i)
		var shade := Color("db8337").lerp(Color("4a2331"), i / 6.0)
		c.draw_circle(Vector2.ZERO, radius, shade)
		for j in 3:
			var a := j * TAU / 3 + 0.51 * i - c._t * 0.32
			c.draw_arc(Vector2.ZERO, radius - 3, a, a + 1.41, 28, Color("ffd079", 0.82), 4, true)
	c.draw_set_transform(Vector2(0, c.def.size.y / 2))
	for i in 4:
		var angle := i * PI / 2 - c._t * 0.42
		var at := Vector2.from_angle(angle) * c.def.size * 0.34
		_frame(c, "res://assets/fx/arclight/dust.png", 6, 3 + (i * 2 + floori(c._t * 6)) % 7, at, Vector2(132, 89), Color("ffe29d", 0.55))
	c.draw_set_transform(Vector2(0, c.def.size.y / 2), 0, Vector2(1, c.def.size.y / c.def.size.x))
	for i in 31:
		var time := fposmod(c._t * 0.4 + i * 0.618, 1)
		var p := Vector2.from_angle(i * 3.15 - time * 2.1) * r * (1 - time * 0.84)
		var stone := Vector2(5, 8) * (1.25 - time)
		c.draw_colored_polygon(BattleTrim.bevel(Rect2(p, stone), stone.x * 0.35), BRASS if i % 3 == 0 else FLASH)

static func _eye(c: RegionalTerrain, r: float, progress: float, live: bool) -> void:
	var hot := c.state == Trap.State.WARN
	_bank(c, r, Color("131640", 0.84), Color("669399") if not hot else AIR, 64)
	var core := r * RegionalTerrain.CORE
	var time := floori(c._t * 20)
	_frame(c, "res://assets/fx/arclight/induction.png", 8, time % 16, Vector2(0, -r * 0.34), Vector2(r * 2.1, r * 2.57))
	if hot or live:
		c.draw_circle(Vector2.ZERO, core, Color("802344", 0.87) if hot else Color("52fff9", 0.7))
		c.draw_circle(Vector2.ZERO, core, DANGER if hot else FLASH, false, 6, true)
	if hot:
		c.draw_circle(Vector2.ZERO, maxf(1, core * progress), FLASH, false, 5, true)
		for i in 5:
			var v := Vector2.from_angle(i * TAU / 5 + c._t * 1.7)
			var at := v * lerpf(r, core + 8, fposmod(c._t * 1.7, 1))
			c.draw_polyline(PackedVector2Array([at + v.rotated(-0.6) * 14, at, at + v.rotated(0.6) * 14]), FLASH, 4, true)
	if live:
		c.draw_set_transform(Vector2(0, c.def.size.y / 2))
		var fade := clampf((c.def.active - c._t) / 0.15, 0, 1)
		for i in 3:
			var at := Vector2(0, -i * 34 - 5)
			_frame(c, "res://assets/fx/arclight/coil.png", 6, (time + i * 3) % 12, at, Vector2(221 - i * 29, 121), Color(1, 1, 1, fade))
		for i in 20:
			var f := fposmod(c._t * 2.5 + i * 0.62, 1)
			var pos := Vector2(sin(i * 79.7) * (60 + f * 42), -f * 140)
			c.draw_circle(pos, (1.0 - f) * 4, Color(AIR, fade))

static func _vines(c: RegionalTerrain, r: float, progress: float, live: bool) -> void:
	var armed := c.state != Trap.State.COOLDOWN
	_bank(c, r, Color("2f3324", 0.74), DANGER if progress > 0 else Color("98c460"), 39)
	for j in 3:
		var branch := PackedVector2Array()
		for i in 49:
			var a := TAU * i / 48
			var v := Vector2.from_angle(a)
			var p := v * r * (0.72 + 0.14 * sin(4 * a + j * 2.1))
			branch.append(p)
			if i % 4 == 1 and armed:
				c.draw_colored_polygon(PackedVector2Array([p, p + v.rotated(0.6) * 27, p + v.orthogonal() * 15]), Color("d4f473") if j == 1 else Color("75ac3e"))
		c.draw_polyline(branch, Color("527830") if armed else Color("755843"), 9, true)
		c.draw_polyline(branch, Color("efce81"), 2, true)
	if progress > 0:
		c.draw_circle(Vector2.ZERO, maxf(1, r * progress), FLASH, false, 5, true)
	if armed and not live:
		for i in 6:
			var v := Vector2.from_angle(i * TAU / 6)
			c.draw_colored_polygon(PackedVector2Array([Vector2.ZERO, v.rotated(-0.4) * 25, v * 51, v.rotated(0.4) * 25]), Color("ff7355") if i % 2 else Color("ffb652"))
		c.draw_circle(Vector2.ZERO, 12, FLASH)

static func _plate(c: CanvasItem, rect: Rect2, edge: Color) -> void:
	var outline := BattleTrim.bevel(rect.grow(-2), 11)
	c.draw_colored_polygon(outline, Color("252333", 0.91))
	BattleTrim.line(c, outline, INK, 6)
	BattleTrim.line(c, outline, edge, 2)
	BattleTrim.line(c, BattleTrim.bevel(rect.grow(-8), 7), Color(edge, 0.55))
	for p: Vector2 in [rect.position + Vector2(14, 14), rect.end - Vector2(14, 14)]:
		c.draw_circle(p, 4, INK)
		c.draw_circle(p - Vector2(0, 1), 2.7, edge)

static func _grate(c: RegionalTerrain, r: Vector2, progress: float, live: bool) -> void:
	var hot := progress > 0 or live
	_plate(c, Rect2(-r, r * 2), DANGER if hot else BRASS)
	for i in range(-5, 6):
		var x := i * 17.0
		var a := Vector2(x + 9, -r.y + 16)
		var b := Vector2(x - 9, r.y - 16)
		c.draw_line(a, b, Color("110f1a"), 12, true)
		c.draw_line(a, b, Color("f87535") if hot else Color("806052"), 6, true)
		if hot:
			c.draw_line(b, b.lerp(a, progress if not live else 1.0), FLASH, 3, true)
	if not hot:
		return
	for j in 5:
		var u := fposmod(c._t * 2.5 + j * 0.4, 1)
		var base := Vector2((j - 2) * 42, 7)
		var life := clampf((c.def.active - c._t) / 0.17, 0, 1) if live else 0.44 * progress
		if live:
			var top := base - Vector2(0, (105 + 32 * sin(j * 33 + c._t * 13)) * life)
			c.draw_colored_polygon(PackedVector2Array([base - Vector2(4,0),top - Vector2(17,0),top + Vector2(17,0),base + Vector2(4,0)]), Color("fff8db", 0.46 * life))
			c.draw_line(base, top, Color("fff9ea", life), 3, true)
		var mist := base - Vector2(sin(j * 3 + 1) * 13, u * (121 if live else 39) + 54)
		_frame(c, "res://assets/fx/arclight/dust.png", 6, 2 + floori(u * 9), mist, Vector2(145, 155), Color(1.42, 1.56, 1.66, life))

static func _rail(c: RegionalTerrain, size: Vector2, progress: float) -> void:
	var width := size.x / 3
	var live := c.live_cell()
	for i in 3:
		var at := Vector2((i - 1) * width, 0)
		var rect := Rect2(at - Vector2(width, size.y) / 2, Vector2(width, size.y))
		var next := i == live + 1 and (live >= 0 or progress > 0)
		var edge := FLASH if i == live else (DANGER if next else Color("9285c1"))
		_plate(c, rect, edge)
		var power := progress if live < 0 else clampf((c._t - live * c.def.pulse) / c.def.pulse, 0.0, 1.0)
		if next:
			c.draw_rect(rect.grow(-10), Color(DANGER, 0.23 + 0.41 * power))
			c.draw_line(at + Vector2(-45, 32), at + Vector2(-45 + 90 * power, 32), FLASH, 4)
		var glyph := PackedVector2Array([Vector2(3,-23),Vector2(-14,4),Vector2(-2,3),Vector2(-8,22),Vector2(17,-7),Vector2(4,-5),Vector2(13,-23)])
		for j in glyph.size():
			glyph[j] += at
		c.draw_arc(at, 41, 0.35, PI - 0.35, 28, Color(edge, 0.68), 1.5, true)
		c.draw_arc(at, 41, PI + 0.35, TAU - 0.35, 28, Color(edge, 0.68), 1.5, true)
		for side in [-1,1]:
			UiKit.draw_compass(c, at + Vector2(side * 41, 0), 8, edge)
		c.draw_colored_polygon(glyph, FLASH if next or live == i else edge)
		if i < 2:
			var p := at + Vector2(width / 2, 0)
			c.draw_polyline(PackedVector2Array([p - Vector2(7, 10), p + Vector2(6, 0), p + Vector2(-7, 10)]), FLASH, 4, true)
		if live == i:
			c.draw_rect(rect.grow(-9), Color("ae91ff", 0.56 * (1 - power)))
			var frame := 2 + floori(power * 7)
			_frame(c, "res://assets/fx/arclight/dynamo.png", 5, frame, at - Vector2(0, 77), Vector2(280, 337))
			for j in 2:
				var sparks := PackedVector2Array()
				for k in 8:
					var x := (j * 2 - 1) * (17 + k * 3) + 17 * sin(28.7 * k + j + floorf(c._t * 24) * 2 + k * k)
					sparks.append(at + Vector2(x, -k * 21))
				c.draw_polyline(sparks, Color("a062ff", 0.5), 8, true)
				c.draw_polyline(sparks, Color("f2dfff"), 2, true)

static func _wind(c: RegionalTerrain, r: Vector2, progress: float, live: bool) -> void:
	c.draw_set_transform(Vector2(0, r.y), 0, Vector2(c.direction, 1))
	var lit := live or progress > 0
	var rim := AIR if lit else Color("80bec0")
	var path := BattleTrim.bevel(Rect2(-r, r * 2), 23)
	c.draw_colored_polygon(path, Color("113040", 0.69))
	BattleTrim.line(c, path, INK, 5)
	BattleTrim.line(c, path, BRASS, 2)
	BattleTrim.line(c, BattleTrim.bevel(Rect2(-r, r * 2).grow(-6), 20), Color(rim, 0.83), 1)
	_frame(c, "res://assets/fx/arclight/windcage.png", 8, floori(c._t * 20) % 16, Vector2(0, -10), Vector2(r.x * 2, r.y * 3.0), Color(1, 1, 1, 0.67 if lit else 0.27))
	for side in [-1, 1]:
		var centre := Vector2(side * (r.x - 31), 0)
		UiKit.draw_compass(c, centre, 15, BRASS)
		UiKit.draw_compass(c, centre, 8, FLASH)
		for j in 3:
			var point := Vector2(-127 + 10 * j, side * (17 + 7 * j))
			c.draw_polyline(PackedVector2Array([point, point + Vector2(32, -side * 4), point + Vector2(55, -side * 10)]), BRASS, 2, true)
	for i in 3:
		var x := (i - 1) * 58 + 13
		var arrow := PackedVector2Array([Vector2(x-21,-22), Vector2(x+8,0), Vector2(x-21,22), Vector2(x+8,14), Vector2(x+29,0), Vector2(x+8,-14)])
		c.draw_colored_polygon(arrow, AIR if live or progress * 3 > i else Color(rim, 0.68))
		BattleTrim.line(c, arrow, Color("236c7c"), 1.4)
	if live:
		for j in 9:
			var streak := PackedVector2Array()
			var x := fposmod(c._t * 510 + j * 83, 292) - 185
			for i in 14:
				streak.append(Vector2(x + i * 6, cos(j * 10.27 + i * 0.06) * 37 - 9))
			c.draw_polyline(streak, Color(AIR, 0.78), 2, true)
