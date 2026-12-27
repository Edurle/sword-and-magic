class_name ForestRite
extends MonsterRite
## 翠郁大陆的八个首领。第一管血先教一次，后续增加节拍或要求，所有段共用一份受击记录。
## 每次蓄力沿用普通攻击按等级和难度结算过的伤害。可以直接击杀，没有锁血或转场无敌。

enum Kind { VINES, JAWS, GUST, SCYTHE, PRISM, SONG, BUDS, MIRE }
## 种类、提示、特效、首次前摇与后续节拍的间隔。0 间隔的招式只有一次伤害判定。
const PROFILES := {
	"strangler": [Kind.VINES, "Root chase · Change lanes", "briar", 1.52, 1.05],
	"crimson_jaw": [Kind.JAWS, "Snap jaws · Get behind", "reaping", 1.85, 1.12],
	"longcry": [Kind.GUST, "Wind shear · Jump", "feather", 1.56, 1.24],
	"steelrender": [Kind.SCYTHE, "Scythes · Hit once", "axe_split", 2.1, 0.0],
	"prism_sting": [Kind.PRISM, "Prism · Face away", "polaris", 1.84, 1.26],
	"sunken_song": [Kind.SONG, "Lullaby · Hold still", "echo", 2.16, 0.0],
	"coilroot": [Kind.BUDS, "Root pulse · Step on buds", "briar", 2.15, 0.0],
	"mud_king": [Kind.MIRE, "Mire · Leave the mark", "earthfall", 1.54, 1.11]
}
const CUTS := ["", "Scythes · Hit once", "Scythes · Hit twice", "Scythes · Hit three times"]
const REST := 2.25
const LIFT := 44.0
const BUD := Vector2(74, 42)
const MUD := Vector2(134, 66)
const POND := Vector2(521, 228)

var kind: Kind
var phase := 1
var side := 1
var marks: Array[HitArea] = []
var cleared := 0
var focus := Vector2.ZERO
var quiet := 0.0
var _still := Vector2.ZERO
var _previous := 0.0
var _perfect := true
var _last := -INF
var _impact: Array[HitArea] = []

static func try_begin(m: Monster, foe: Entity) -> bool:
	var gap := foe.global_position - m.global_position
	var stage := stage_of(m)
	if m.attack == null or absf(gap.y) > 312 or absf(gap.x) > 870:
		return false
	if stage == m.tactics.boss_phase and m._clock < m.tactics.rite_ready:
		return false
	var spec: Array = PROFILES[m.def.id]
	if spec[0] == Kind.JAWS and (absf(gap.x) > 518 or absf(gap.y) > 132):
		return false
	var r := ForestRite.new()
	r.phase = stage
	r.kind = spec[0]
	r._effect = spec[2]
	var wind: float = spec[3]
	# 给新手多留反应时间。按需要完成的动作数量增加蓄力时间。
	var extra := 0.32 if not m.tactics.rules.environment else 0.0
	if r.kind == Kind.SCYTHE or r.kind == Kind.BUDS:
		wind += (stage - 1) * 0.64
	var beats := stage if spec[4] > 0.0 else 1
	for i in beats:
		r._beats.append(i * (float(spec[4]) + extra * 0.5))
	if r.kind == Kind.MIRE:
		r._beats.append(r._beats[stage - 1] + 1.46 + extra)
	var move := AttackDef.make({"cast_time":wind + extra, "cast_armor":1,
		"active_from":0.0, "active_to":0.0, "duration":float(r._beats.back()) + 0.78,
		"damage":maxi(1,m.attack.damage), "knockback":0.0, "stun":0.21, "hitstop":0.0,
		"pulse_only":true, "magic":r.kind in [Kind.PRISM,Kind.SONG,Kind.BUDS]})
	var title: String = CUTS[stage] if r.kind == Kind.SCYTHE else spec[1]
	if not r._begin(m, foe, move, title, 10.0):
		return false
	m.tactics.boss_phase = stage
	return true

func _prepare() -> void:
	side = unit.facing
	focus = _feet()
	_still = focus
	_previous = _time
	if kind == Kind.SCYTHE:
		battle.hit_landed.connect(_on_cut)
	if kind == Kind.BUDS:
		_seed_path()
	_set_beat()

func _feet() -> Vector2:
	return target.global_position - global_position

func _field() -> Rect2:
	var ground := arena.ground_rect()
	ground.position -= global_position
	return ground

func _box(rect: Rect2) -> void:
	var area := rect.intersection(_field())
	if area.has_area():
		_shapes.append(HitArea.rect(area.position.x,area.position.y,area.size.x,area.size.y))

func _oval(center: Vector2, radius: Vector2) -> HitArea:
	return HitArea.ellipse(center.x,center.y,radius.x,radius.y)

## 只在换拍时重新取点，玩家随后走开的距离完全有效。地面的轮廓和实际判定共用 _shapes。
func _set_beat() -> void:
	_shapes.clear()
	match kind:
		Kind.VINES:
			var p := _feet()
			_box(Rect2(p - Vector2(376,50),Vector2(752,100)))
		Kind.JAWS:
			var reach := 685.0
			_box(Rect2(0 if side > 0 else -reach, -148, reach, 296))
		Kind.GUST:
			_shapes.append(_oval(focus,Vector2(518,194)))
		Kind.SCYTHE:
			_box(Rect2(focus - Vector2(422,59), Vector2(844,118)))
			_box(Rect2(focus - Vector2(113,218), Vector2(226,436)))
		Kind.PRISM:
			_shapes.append(_oval(focus,Vector2(460,194)))
			var ground := _field().grow(-36)
			var middle := clampf(focus.x, ground.position.x + 211, ground.end.x - 211)
			var x := middle - side * 211
			marks.assign([_oval(Vector2(x,clampf(focus.y,ground.position.y,ground.end.y)),Vector2(53,31))])
		Kind.SONG, Kind.BUDS:
			_shapes.append(_oval(focus, POND))
		Kind.MIRE:
			if flood():
				_shapes.append(_oval(focus, POND))
			else:
				_shapes.append(_oval(_feet(), MUD))

func warnings() -> Array[HitArea]:
	var result := _shapes.duplicate()
	if _next < _beats.size() and (kind != Kind.MIRE or flood()):
		result.append_array(marks.slice(cleared))
	return result

func flood() -> bool:
	return kind == Kind.MIRE and _next == phase

func following() -> bool:
	return _next > 0 and _next < _beats.size()

func prompt() -> String:
	if flood():
		return "Flood · Return to an island"
	if kind == Kind.SCYTHE:
		return CUTS[phase - cleared]
	return PROFILES[unit.def.id][1]

func progress() -> float:
	if _next == 0:
		return unit.cast_progress()
	if _next >= _beats.size():
		return 1.0
	return clampf(inverse_lerp(_beats[_next - 1], _beats[_next], _time), 0.0, 1.0)

func _inside(area: HitArea) -> bool:
	return area.meets_circle(Vector2.ZERO, 1, _feet(), 0.0)

func turned() -> bool:
	return (_feet().x - marks[0].offset.x) * target.facing > 0.0

func silence() -> float:
	return 0.42 + 0.2 * phase

## 嫩芽按可步行的短路径串联，拒绝隔墙、热区、重叠和出界的点。空间不足时减少个数。
func _occupied(point: Vector2) -> bool:
	for mark in marks:
		if ((mark.offset - point) / BUD).length_squared() < 4.0:
			return true
	return false

func _seed_path() -> void:
	var at := target.global_position
	var steps: Array[Vector2] = [Vector2(-side * 183,0),Vector2(0,109),Vector2(0,-109),Vector2(side * 183,0)]
	for i in phase:
		var found := false
		for k in steps.size():
			var offset := steps[(i + k) % steps.size()]
			var point := at + offset
			var route := target.footprint_at(at).merge(target.footprint_at(point))
			if _occupied(point - global_position) or not arena.ground_rect().encloses(route):
				continue
			if battle.first_obstacle(route) != null or unit.tactics._hot(point):
				continue
			at = point
			marks.append(_oval(at - global_position,BUD))
			found = true
			break
		if not found:
			break
	if marks.is_empty():
		marks.append(_oval(focus,BUD))

## 只收本人造成实际伤害的直接命中，持续区域、召唤物和未命中不能替玩家自动破镰。
func _on_cut(source: Entity, victim: Entity, hit: Hitbox, damage: int) -> void:
	if source != target or victim != unit or damage <= 0 or hit.def.kind == AttackDef.Kind.FIELD:
		return
	if unit.attack_def != def or not unit.is_casting() or unit.is_dead() or is_queued_for_deletion():
		return
	cleared += 1
	if cleared >= phase:
		_win()
	else:
		unit._cast_skill.display_name = prompt()
		queue_redraw()

func _win() -> void:
	unit._cooldown = 0.0
	_break_rite(REST, "Off balance · Counter now")

func _tasks() -> bool:
	if kind == Kind.SONG:
		if target.state != Entity.State.IDLE or target.is_airborne() or _still.distance_squared_to(_feet()) > 36.0:
			quiet = 0.0
			_still = _feet()
		else:
			quiet += _time - _previous
		return quiet >= silence()
	if kind == Kind.BUDS and cleared < marks.size() and not target.is_airborne() and _inside(marks[cleared]):
		var spot := marks[cleared].offset
		cleared += 1
		FxDB.spawn(arena,arena.to_local(spot + global_position),"glint")
		return cleared == marks.size()
	return false

func _step_rite() -> void:
	if _tasks():
		_win()
		return
	_previous = _time
	if _time < _beats[_next]:
		return
	var p := _feet()
	var active := _shapes[0]
	var on_mark := active.meets_circle(Vector2.ZERO,1,p,target.circle_radius())
	var counter := false
	var low := false
	match kind:
		Kind.VINES:
			counter = not on_mark and absf(p.y - active.world_rect(Vector2.ZERO,1).get_center().y) > 65.0
		Kind.JAWS:
			counter = p.x * side <= -48 and absf(p.x) <= 327 and absf(p.y) <= 148
			if counter:
				_win()
				return
		Kind.GUST:
			low = true
			counter = on_mark and target.height > LIFT
		Kind.PRISM:
			counter = on_mark and turned()
		Kind.MIRE:
			if flood():
				for pad in marks:
					if _inside(pad) and not target.is_airborne():
						counter = true
						break
			else:
				counter = not on_mark
				marks.append(active)
	_perfect = _perfect and counter
	var last := _next + 1 == _beats.size()
	if _perfect and last:
		ForestMarks.impact(self)
		_win()
		return
	# 离开整片攻击范围也能避伤，但不能获得失衡奖励。
	if not counter:
		for shape in _shapes:
			_pulse(shape, LIFT if low else 900)
	_impact = _shapes.duplicate()
	_last = _time
	ForestMarks.impact(self)
	_next += 1
	if last:
		_shapes.clear()
		return
	side = -side
	_set_beat()

func _draw() -> void:
	if not is_queued_for_deletion() and is_instance_valid(unit) and is_instance_valid(target):
		ForestMarks.paint(self)
