class_name StrumRite
extends MonsterRite
## 斯特姆。每一拍把机关固定在场地上。连上回路时电弧从机关返回首领，
## 经过的护卫可能眩晕。破招直接看脚点、跨线高度、落地和命中事件，绘制不参与判定。

enum Kind { TOWER, WOLF, BAT, SCORPION, ENGINE, JELLY, GHOST, DRAKE }
enum Task { ROD, WIRE, ECHO, POLE, CORE, CABLE, LAND }
const TRIALS := {
	"tower_base":Kind.TOWER, "arc_plain":Kind.WOLF, "thunder_gorge":Kind.BAT,
	"stormsand_sea":Kind.SCORPION, "sealed_hall":Kind.ENGINE, "rail_graveyard":Kind.JELLY,
	"static_ruins":Kind.GHOST, "tower_summit":Kind.DRAKE
}
const WIND := [2.30,2.12,1.92,2.03,3.08,1.89,2.02]
const FOLLOW := [1.95,1.98,1.50,1.76,3.22,1.54,1.86]
const FIELD := Vector2(482,225)
const PAD := Vector2(91,53)
const REST := 2.25
const LIFT := 44.0
const CHARGE := 0.28
const PULL := 0.22

var kind: Kind
var phase := 1
var task: Task
var focus := Vector2.ZERO
var goal: HitArea
var other: HitArea
var primed := false
var crossed := false
var charged := 0.0
var terminals := 0
var strikes := 0
var positive := true
var _previous := 0.0
var _peak := 0.0
var _last := Vector2.ZERO
var _perfect := true
var _snap := Vector2.ZERO
var _order: Array[Task] = []

static func try_begin(m: Monster, foe: Entity) -> bool:
	var stage := stage_of(m)
	if m.attack == null or (stage == m.tactics.boss_phase and m._clock < m.tactics.rite_ready):
		return false
	var choice: Kind = TRIALS[m.hunt_dungeon]
	var gap := (foe.global_position - m.global_position).abs()
	if gap.x > 778 or gap.y > 306:
		return false
	if choice in [Kind.ENGINE,Kind.DRAKE] and (gap.x > 541 or gap.y > 168):
		return false
	var r := StrumRite.new()
	r.kind = choice
	r.phase = stage
	var extra := 0.0 if m.tactics.rules.environment else 0.32
	r._plan(extra)
	var wind := float(WIND[r.task]) + extra
	if choice == Kind.ENGINE:
		wind += 0.39 * (stage - 1)
	var move := AttackDef.make({"cast_time":wind,"cast_armor":1,"active_from":0.0,"active_to":0.0,
		"duration":r._beats.back()+0.78,"damage":maxi(1,m.attack.damage),"knockback":0.0,
		"stun":0.21,"hitstop":0.0,"pulse_only":true,"magic":choice != Kind.SCORPION})
	if choice not in [Kind.BAT,Kind.SCORPION]:
		move.elements.append(AttackDef.Element.LIGHT)
	if not r._begin(m,foe,move,r.prompt(),10.0):
		return false
	m.tactics.boss_phase = stage
	return true

func _plan(extra: float) -> void:
	if kind == Kind.DRAKE:
		if phase >= 2:
			_order.append(Task.ROD)
		if phase == 3:
			_order.append(Task.WIRE)
		_order.append(Task.CORE)
	else:
		var sequence: Array[Task] = [Task.ROD,Task.WIRE,Task.ECHO,Task.POLE,Task.CORE,Task.CABLE,Task.LAND]
		for i in (1 if kind == Kind.ENGINE else phase):
			_order.append(sequence[kind])
	task = _order[0]
	_beats.append(0.0)
	for i in range(1,_order.size()):
		_beats.append(_beats.back()+float(FOLLOW[_order[i]])+extra*0.5)

func prompt() -> String:
	if primed and task in [Task.CABLE,Task.LAND]:
		return "Discharged · Stay clear"
	match task:
		Task.ROD: return "Rod live · Leave the ring" if primed else "Conductor · Charge the rod"
		Task.WIRE: return "Arc crossed · Hold the gold pad" if crossed else "Arc fence · Jump across"
		Task.ECHO: return "Resonance · Overlap the waves"
		Task.POLE: return "Positive · Find minus" if positive else "Negative · Find plus"
		Task.CORE:
			if terminals == 0:
				return "Circuit · Collect the spark"
			if not primed:
				return "Circuit · Carry it to the socket"
			if kind == Kind.DRAKE:
				return "Ground the storm · Strike now"
			return "Overload · Hit twice" if strikes > 1 else "Overload · Hit the core"
		Task.CABLE: return "Cable · Pull past the rim"
		Task.LAND: return "Static · Jump onto the seal"
	return ""

func _prepare() -> void:
	_previous = _time
	if kind in [Kind.ENGINE,Kind.DRAKE]:
		battle.hit_landed.connect(_on_strike)
	_set_beat()

func _feet() -> Vector2:
	return target.global_position-global_position

func _oval(at: Vector2, size: Vector2) -> HitArea:
	return HitArea.ellipse(at.x,at.y,size.x,size.y)

func _touch(area: HitArea, radius := 0.0) -> bool:
	return area.meets_circle(Vector2.ZERO,1,_feet(),radius)

func _grounded(area: HitArea) -> bool:
	return not target.is_airborne() and _touch(area)

func _clear(a: Vector2, b: Vector2) -> bool:
	var route := target.footprint_at(global_position+a).merge(target.footprint_at(global_position+b))
	return arena.ground_rect().encloses(route) and battle.first_obstacle(route) == null and not unit.tactics._hot(global_position+b)

## 优先走向首领，碰到房间边沿、实体障碍或正在喷发的陷阱时改用另一条通路。
func _pick(distance: float, avoid: HitArea = null) -> Vector2:
	var dx := distance if focus.x < 0 else -distance
	var dy := distance*0.58
	for step: Vector2 in [Vector2(dx,0),Vector2(-dx,0),Vector2(0,dy),Vector2(0,-dy)]:
		var point := focus+step
		if avoid != null and ((avoid.offset-point)/PAD).length_squared() < 4.0:
			continue
		if _clear(focus,point):
			return point
	return focus

func _set_beat() -> void:
	task = _order[_next]
	focus = _feet()
	_last = focus
	_peak = 0.0
	crossed = false
	primed = false
	charged = 0.0
	goal = null
	other = null
	_shapes = [_oval(focus,FIELD)]
	match task:
		Task.ROD:
			goal = _oval(_pick(206.0),PAD)
			_shapes = [_oval(goal.offset,Vector2(150,75))]
		Task.WIRE:
			goal = _oval(_pick(236.0),Vector2(108,62))
		Task.ECHO:
			var center := _pick(176.0)
			var axis := (center-focus).normalized()
			if axis == Vector2.ZERO:
				axis = Vector2.RIGHT
			var offset := axis * Vector2(149,77)
			_shapes = [_oval(center-offset,Vector2(226,118)),_oval(center+offset,Vector2(226,118))]
		Task.POLE:
			positive = _next % 2 == 0
			goal = _oval(_pick(171.0),PAD)
			var alt := _pick(171.0,goal)
			if alt != focus:
				other = _oval(alt,PAD)
				if not positive:
					var swap := other
					other = goal
					goal = swap
		Task.CORE:
			terminals = 0
			strikes = 2 if kind == Kind.ENGINE and phase == 3 else 1
			goal = _oval(_pick(174.0),PAD)
			# 雏雷的前置步骤已在前两拍完成，只需最后一枚电荷。
			if kind == Kind.ENGINE and phase > 1:
				var point := goal.offset.lerp(Vector2.ZERO,0.79)
				if not _clear(goal.offset,point) or ((point-goal.offset)/PAD).length() < 2.05:
					point = focus
				if point != goal.offset:
					other = _oval(point,Vector2(78,45))
		Task.CABLE:
			var reach := _pick(286.0)
			var size := Vector2(217,123)
			if reach == focus:
				size = Vector2(121,67)
			_shapes = [_oval(focus,size)]
		Task.LAND:
			goal = _oval(_pick(175.0),Vector2(103,62))
	_refresh()

func _refresh() -> void:
	if unit._cast_skill != null and unit.attack_def == def:
		unit._cast_skill.display_name = prompt()
	queue_redraw()

func warnings() -> Array[HitArea]:
	var result := _shapes.duplicate()
	if goal != null:
		result.append(goal)
	if other != null:
		result.append(other)
	return result

func _on_strike(source: Entity, victim: Entity, hit: Hitbox, damage: int) -> void:
	if task != Task.CORE or not primed or source != target or victim != unit or damage <= 0:
		return
	if hit.def.kind == AttackDef.Kind.FIELD or unit.attack_def != def or unit.is_dead() or is_queued_for_deletion():
		return
	strikes -= 1
	if strikes == 0:
		_resolve(true)
	else:
		_refresh()

## 线圈和龙心必须先接通，再由玩家本人直接命中。连击的每次有效命中都算。
func _link() -> void:
	if primed or not _grounded(goal):
		return
	terminals += 1
	FxDB.spawn(arena,arena.to_local(global_position+goal.offset),"glint")
	if other != null:
		goal = other
		other = null
	else:
		primed = true
	_refresh()

func _cross_wire() -> void:
	var axis := goal.offset-focus
	if axis.is_zero_approx():
		crossed = crossed or target.height > LIFT
	else:
		var middle := (focus+goal.offset)*0.5
		var before := (_last-middle).dot(axis)
		var now := (_feet()-middle).dot(axis)
		if before < 0.0 and now >= 0.0:
			crossed = target.height > LIFT and absf((_feet()-middle).dot(axis.normalized().orthogonal())) <= 111
		elif now < 0.0:
			crossed = false
	_last = _feet()
	_refresh()

func _step_rite() -> void:
	var dt := _time-_previous
	_previous = _time
	match task:
		Task.ROD:
			if not primed:
				charged = charged + dt if _grounded(goal) else 0.0
				if charged >= CHARGE:
					primed = true
					_refresh()
		Task.WIRE:
			_cross_wire()
		Task.CORE:
			_link()
		Task.CABLE:
			charged = charged+dt if not target.is_airborne() and not _touch(_shapes[0]) else 0.0
			if charged >= PULL and not primed:
				_snap = _feet()
				primed = true
		Task.LAND:
			_peak = maxf(_peak,target.height)
			if not target.is_airborne():
				if _peak > LIFT and _touch(goal):
					primed = true
				_peak = 0.0
	if primed and task in [Task.CABLE,Task.LAND]:
		if _next == _beats.size()-1:
			_resolve(true)
			return
		_refresh()
	if _time >= _beats[_next]:
		_resolve(_counter())

func _counter() -> bool:
	match task:
		Task.ROD: return primed and not _touch(_shapes[0],target.circle_radius())
		Task.WIRE: return crossed and _grounded(goal)
		Task.ECHO: return _grounded(_shapes[0]) and _touch(_shapes[1])
		Task.POLE: return _grounded(goal)
		Task.CABLE,Task.LAND: return primed
	return false

func _resolve(success: bool) -> void:
	_perfect = _perfect and success
	if success:
		var source := _feet() if goal == null else goal.offset
		StrumCurrent.release(self,_snap if task == Task.CABLE else source)
	else:
		for area in _shapes:
			_pulse(area,900.0)
	StrumMarks.impact(self,success)
	_next += 1
	if _next < _order.size():
		_set_beat()
		return
	_shapes.clear()
	goal = null
	other = null
	primed = false
	if success and not _perfect:
		unit.cancel_attack()
		unit._enter_state(Entity.State.IDLE)
	elif _perfect:
		unit._cooldown = 0.0
		_break_rite(REST,"Off balance · Counter now")

func _draw() -> void:
	if not is_queued_for_deletion() and not _shapes.is_empty() and is_instance_valid(target) and is_instance_valid(unit):
		StrumMarks.paint(self)
