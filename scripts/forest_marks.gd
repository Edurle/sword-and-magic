class_name ForestMarks
extends RefCounted
## 森林首领地板标记。暗底与实边为判定范围，内侧填色为计时，青色配合独立图形提示反制。
## 只读当前招式，不按绘制帧改变判定、采样目标或推进计时。

const INK := MonsterRite.INK
const GOLD := MonsterRite.EDGE
const MINT := MonsterRite.MINT
const Kind := ForestRite.Kind
const TINT := [Color("fa7949"),Color("ff5b85"),Color("56ccff"),Color("ffa83f"),
	Color("cf85ff"),Color("64cfff"),Color("eb8859"),Color("ef843e")]

static func impact(r: ForestRite) -> void:
	var spot := r._shapes[0].world_rect(Vector2.ZERO,1).get_center()
	match r.kind:
		Kind.VINES:
			var width := r._shapes[0].size.x
			for i in [-1,0,1]:
				_fx(r, spot + Vector2(i * width * 0.317,-53), Vector2(1.1,0.7))
		Kind.JAWS:
			_fx(r,spot - Vector2(0,65),Vector2(1.86,1.07))
		Kind.GUST:
			for i in [-1,0,1]:
				_fx(r,spot + Vector2(276 * i,-39),Vector2(1.25,0.75))
		Kind.SCYTHE:
			_fx(r,r.focus - Vector2(0,69),Vector2(1.62,1.17))
		Kind.PRISM:
			_fx(r,r.marks[0].offset - Vector2(0,58),Vector2(1.19,0.9))
		Kind.SONG:
			_fx(r,spot,Vector2(3.65,1.68))
		Kind.BUDS:
			for bud in r.marks:
				_fx(r,bud.offset - Vector2(0,41),Vector2(1.0,0.69))
		Kind.MIRE:
			_fx(r,spot - Vector2(0,39), Vector2(3.15,1.42) if r.flood() else Vector2(0.82,0.69))

## 破招会立刻撤走判定，已落下的特效在场地上自己播完。
static func _fx(r: ForestRite, pos: Vector2, size: Vector2) -> void:
	var spec := FxDB.effect(r._effect).duplicate()
	if not spec.is_empty():
		spec.offset = Vector2.ZERO
		spec.scale = size
		ArtFx.spawn(r.arena, r.arena.to_local(r.global_position + pos), spec, r.side)

static func paint(r: ForestRite) -> void:
	var elapsed := r._time - r._last
	if elapsed < 0.22:
		for area in r._impact:
			r._outline(area,Color(GOLD,1.0 - elapsed / 0.22),5.0)
	if r._next >= r._beats.size():
		return
	var hot: Color = TINT[r.kind]
	var t := r.progress()
	for area in r._shapes:
		var points := area.outline(Vector2.ZERO,1)
		r.draw_colored_polygon(points,Color(INK,0.38))
		var center := area.world_rect(Vector2.ZERO,1).get_center()
		if t > 0.01:
			for i in points.size():
				points[i] = center.lerp(points[i],t)
			r.draw_colored_polygon(points,Color(hot,0.39))
		r._rim(area,hot,t)
	var shape := r._shapes[0]
	var box := shape.world_rect(Vector2.ZERO,1)
	var mid := box.get_center()
	match r.kind:
		Kind.VINES:
			for i in range(-2,3):
				var x := mid.x + box.size.x * 0.18 * i
				for facing in [-1,1]:
					_leaf(r,Vector2(x + 14 * facing,mid.y), Vector2(26 * facing,-13),7,GOLD)
				r._arrow(Vector2(x,box.position.y + 8),Vector2.UP,GOLD)
				r._arrow(Vector2(x,box.end.y - 8),Vector2.DOWN,GOLD)
		Kind.JAWS:
			for i in 9:
				var x := box.position.x + box.size.x * (i + 0.5) / 9.0
				var fang := 13.0 + t * 25.0
				for edge in [-1,1]:
					var v := Vector2(x, mid.y + edge * box.size.y * 0.5)
					_leaf(r,v,Vector2(0,-edge * fang),11.0,hot)
			for i in 3:
				r._arrow(Vector2(-r.side * (50 + i * 29),0), Vector2(-r.side,0),MINT)
		Kind.GUST:
			for i in range(-2,3):
				var base := mid + Vector2(159 * i,36)
				r._arrow(base,Vector2.UP,MINT)
				r._arrow(base - Vector2(0,16),Vector2.UP,GOLD)
			var sweep := HitArea.ellipse(mid.x,mid.y,shape.size.x * (1.0 - 0.82 * t),shape.size.y * (1.0 - 0.82 * t))
			r._outline(sweep,Color(GOLD,0.87),3.0)
		Kind.SCYTHE:
			for dir in [Vector2(1,1),Vector2(1,-1)]:
				var a: Vector2 = dir * 46.0
				r.draw_line(r.focus - a,r.focus + a,INK,10,true)
				r.draw_line(r.focus - a,r.focus + a,hot,5,true)
			_pips(r,Vector2(0,51),r.phase,r.cleared)
		Kind.PRISM:
			var p := r.marks[0].offset
			var tint := MINT if r.turned() else hot
			r._rim(r.marks[0],tint,t)
			_leaf(r,p + Vector2(0,12),Vector2(0,-94),30,tint)
			for sign_x in [-1,1]:
				var v := Vector2(sign_x,0)
				_leaf(r,p,v * 42 + Vector2(0,-55),13,tint)
				for i in 3:
					r._arrow(p + v * (74 + i * 30),v,tint)
		Kind.SONG:
			var note := r._feet()
			var fill := clampf(r.quiet / r.silence(),0.0,1.0)
			for i in 3:
				var ring := HitArea.ellipse(note.x,note.y,92 + i * 28,44 + i * 13)
				r._outline(ring,Color(MINT if fill * 3 >= i + 0.5 else GOLD,0.85),3)
			_meter(r,note + Vector2(0,84),fill)
		Kind.BUDS:
			for i in r.marks.size():
				var bud := r.marks[i]
				var p := bud.offset
				if i > 0:
					r.draw_dashed_line(r.marks[i-1].offset,p,INK,7,11)
					r.draw_dashed_line(r.marks[i-1].offset,p,GOLD,3,11)
				var tint := MINT if i == r.cleared else GOLD
				if i < r.cleared:
					r._gem(p,MINT)
					continue
				r.draw_colored_polygon(bud.outline(Vector2.ZERO,1),Color(INK,0.78))
				r._rim(bud,tint,1.0)
				_leaf(r,p,Vector2(-32,-13),10,tint)
				_leaf(r,p,Vector2(32,-13),10,tint)
				_pips(r,p + Vector2(0,16),i + 1,0)
		Kind.MIRE:
			if r.flood():
				for pad in r.marks:
					_island(r,pad)
					for i in 4:
						var v := Vector2.from_angle(i * PI * 0.5)
						r._arrow(pad.offset + v * (pad.size + Vector2(17,16)),-v,MINT)
			else:
				for i in 4:
					var v := Vector2.from_angle(i * PI * 0.5)
					r._arrow(mid + v * shape.size,v,GOLD)
	if r._beats.size() > 1:
		_pips(r,Vector2(0,54),r._beats.size(),r._next)

## 青色外缘是安全边界，石纹与芦叶只用作地面装饰。
static func _island(r: ForestRite, pad: HitArea) -> void:
	var p := pad.offset
	var rim := pad.outline(Vector2.ZERO,1)
	r.draw_colored_polygon(rim,Color("20505a"))
	r._rim(pad,MINT,1.0)
	for i in rim.size():
		rim[i] = p.lerp(rim[i],0.84 + 0.06 * sin(i * 1.7))
	r.draw_colored_polygon(rim,Color("80704e"))
	rim.append(rim[0])
	r.draw_polyline(rim,Color("f5d688"),2.0,true)
	for i in range(0,40,5):
		r.draw_line(p.lerp(rim[i],0.53),rim[i + 1],INK,3,true)
	for v: Vector2 in [Vector2(-55,6),Vector2(42,-6)]:
		for i in range(-1,2):
			_leaf(r,p+v, Vector2(i * 18, -32 + abs(i) * 9),5,MINT)
	for v: Vector2 in [Vector2(-62,47),Vector2(59,42),Vector2(5,-54)]:
		r.draw_line(p+v-Vector2(9,0),p+v+Vector2(11,0),MINT,2.5,true)

static func _pips(r: ForestRite, at: Vector2, count: int, done: int) -> void:
	for i in count:
		r._gem(at + Vector2(23 * (i - (count - 1) * 0.5),0),MINT if i < done else GOLD)

static func _meter(r: ForestRite, at: Vector2, t: float) -> void:
	r.draw_rect(Rect2(at - Vector2(69,6),Vector2(138,12)),INK)
	r.draw_rect(Rect2(at - Vector2(66,3),Vector2(t * 132,6)),MINT)

static func _leaf(r: ForestRite, at: Vector2, direction: Vector2, width: float, tint: Color) -> void:
	var wing := direction.orthogonal().normalized() * width
	var middle := at + direction * 0.48
	var tip := at + direction
	r.draw_colored_polygon(PackedVector2Array([at,middle + wing,tip,middle - wing]),tint)
	r.draw_colored_polygon(PackedVector2Array([at,middle + wing,tip]),Color(INK,0.47))
	r.draw_polyline(PackedVector2Array([at,middle + wing,tip,middle - wing,at]),INK,2.5,true)
	r.draw_line(at,tip,GOLD,1.7,true)
