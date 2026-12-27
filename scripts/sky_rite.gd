class_name SkyRite
extends MonsterRite
## 苍穹首领。先行的风带只改变步速，升流借用实体跳跃，风墙按种子到达的时刻反射。
## 每一拍独立避伤，整套成功才失衡。全轮共用一份命中记录，失误可以继续处理下一拍。

enum Kind { HOOK, TALON, MINER, EWER, GARDENER, EYE, EAGLE }
enum Task { RUN, CHASE, LIFT, LAND, FORD, CROSS, WALL, DIVE }
const TRIALS := {
	"chainway":Kind.HOOK, "birdfolk_ruins":Kind.TALON, "floating_mine":Kind.MINER,
	"skyfall":Kind.EWER, "cloud_garden":Kind.GARDENER, "storm_eye":Kind.EYE, "sunset_terrace":Kind.EAGLE
}
const PLANS := [
	[Task.RUN,Task.RUN,Task.CROSS], [Task.CHASE,Task.CROSS,Task.CHASE],
	[Task.LIFT,Task.LAND,Task.LIFT], [Task.FORD,Task.CROSS,Task.RUN],
	[Task.WALL,Task.DIVE,Task.WALL], [Task.RUN,Task.CHASE,Task.WALL],
	[Task.DIVE,Task.CHASE,Task.DIVE]
]
const SPAN := [1.87,2.13,1.93,1.79,2.14,1.71,2.46,2.70]
const REST := 2.35
const HIGH := 48.0
const UPDRAFT := 955.0
const RETURN := 0.53
const FIELD := Vector2(467,195)
const STEP := Vector2(80,48)

var kind: Kind
var phase := 1
var task: Task
var focus := Vector2.ZERO
var goal: HitArea
var vent: HitArea
var current: SkyCurrent
var locked := false
var primed := false
var lifted := false
var _perfect := true
var _order: Array[Task] = []

static func try_begin(m: Monster, foe: Entity) -> bool:
	var stage := stage_of(m)
	if m.attack == null or (stage == m.tactics.boss_phase and m._clock < m.tactics.rite_ready):
		return false
	var gap := (foe.global_position-m.global_position).abs()
	if gap.x > 752 or gap.y > 286:
		return false
	var r := SkyRite.new()
	r.kind = TRIALS[m.hunt_dungeon]
	r.phase = stage
	var extra := 0.0 if m.tactics.rules.environment else 0.34
	# 璇玑每次都以回风收尾，低血量把前两项连进来。
	var first := 3-stage if r.kind == Kind.EYE else 0
	for i in stage:
		var action: Task = PLANS[r.kind][first+i]
		r._order.append(action)
		r._beats.append(0.0 if i == 0 else r._beats.back()+float(SPAN[action])+extra*0.5)
	r.task = r._order[0]
	var move := AttackDef.make({"cast_time":float(SPAN[r.task])+extra,"cast_armor":1,
		"active_from":0.0,"active_to":0.0,"duration":r._beats.back()+0.78,"pulse_only":true,
		"damage":maxi(1,m.attack.damage),"knockback":0.0,"stun":0.21,"hitstop":0.0,
		"magic":r.kind in [Kind.EWER,Kind.GARDENER,Kind.EYE,Kind.EAGLE]})
	if r.kind == Kind.EAGLE:
		move.elements.append(AttackDef.Element.FIRE)
	if not r._begin(m,foe,move,r.prompt(),10.0):
		return false
	m.tactics.boss_phase = stage
	return true

func prompt() -> String:
	match task:
		Task.RUN: return "Anchor crossed" if primed else "Tailwind · Cross the anchor"
		Task.CHASE: return "Feather caught" if primed else "Ride the vent · Catch the feather"
		Task.LIFT: return "Low shock · Stand on the vent"
		Task.LAND: return "Touch down on the crystal"
		Task.FORD: return "Headwind · Reach the source"
		Task.CROSS: return "Crosswind · Switch lanes"
		Task.WALL:
			if locked:
				return "Reflected · Incoming counter" if primed else "Wall missed · Get clear"
			return "Stand at the wind mirror"
		Task.DIVE:
			if locked:
				return "Dive locked · Dodge now"
			return "Bait the seed onto the flower" if kind == Kind.GARDENER else "Bait the eagle onto the sun"
	return ""

func _prepare() -> void:
	_set_beat()

func _feet() -> Vector2:
	return target.global_position - global_position

func _oval(p: Vector2, size: Vector2) -> HitArea:
	return HitArea.ellipse(p.x,p.y,size.x,size.y)

func _touch(area: HitArea, radius := 0.0) -> bool:
	return area.meets_circle(Vector2.ZERO,1,_feet(),radius)

func _clear(a: Vector2, b: Vector2) -> bool:
	var route := target.footprint_at(to_global(a)).merge(target.footprint_at(to_global(b)))
	return arena.ground_rect().encloses(route) and battle.first_obstacle(route) == null and not unit.tactics._hot(to_global(b))

## 顺风先向首领移动，第二钩反向。纵深优先的机制在贴边时沿另一条轴摆放。
func _pick(distance: float, depth_first := false) -> Vector2:
	var x := Vector2(distance if focus.x <= 0 else -distance,0)
	if _next%2 == 1:
		x = -x
	var y := Vector2(0,119 if _next%2 == 0 else -119)
	var steps := [y,-y,x,-x] if depth_first else [x,-x,y,-y]
	if task == Task.CHASE:
		steps = [x,x*0.78,-x,-x*0.78,y,-y]
	for factor: float in [1.0,0.73]:
		for step: Vector2 in steps:
			var p := focus+step*factor
			if p.length() > 105.0 and _clear(focus,p):
				return p
	return focus

func _set_beat() -> void:
	task = _order[_next]
	focus = _feet()
	locked = false
	primed = false
	lifted = false
	vent = null
	_shapes = [_oval(focus,FIELD)]
	match task:
		Task.RUN,Task.FORD,Task.CROSS:
			goal = _oval(_pick(236,task == Task.CROSS),STEP)
			current = SkyCurrent.place(self,focus,goal.offset,task == Task.FORD)
			if task == Task.RUN:
				_shapes = [HitArea.rect(focus.x-445,focus.y-65,890,130)]
			elif task == Task.CROSS:
				_shapes = [HitArea.rect(focus.x-469,focus.y-46,938,92)]
			else:
				_shapes = [_oval(focus,Vector2(431,153))]
		Task.CHASE:
			goal = _oval(_pick(303),STEP)
			vent = _oval(focus.lerp(goal.offset,0.5),Vector2(46,30))
		Task.LIFT:
			goal = _oval(_pick(203),STEP)
			vent = goal
		Task.LAND:
			goal = _oval(_pick(168,true),STEP)
			_shapes = [_oval(focus,Vector2(155,68))]
		Task.WALL:
			goal = _oval(_pick(185,true),STEP)
			_shapes = [_oval(goal.offset,Vector2(336,160))]
		Task.DIVE:
			goal = _oval(_pick(208),STEP)
			_aim()
	_refresh()

func _aim() -> void:
	_shapes = [_oval(_feet(),Vector2(174,82))]

func _refresh() -> void:
	if unit._cast_skill != null and unit.attack_def == def:
		unit._cast_skill.display_name = prompt()
	queue_redraw()

func warnings() -> Array[HitArea]:
	var result := _shapes.duplicate()
	if goal != null:
		result.append(goal)
	if vent != null and vent != goal:
		result.append(vent)
	return result

func notice_color() -> Color:
	return MINT if primed else MonsterTag.BOSS

func remaining() -> float:
	return _beats[_next]-_time

func _lift() -> void:
	if lifted or not _touch(vent) or target.state not in [Entity.State.IDLE, Entity.State.MOVE]:
		return
	target.jump()
	if target.is_airborne():
		# 压低自动托举的抛物线，避免头部进入首领栏。手动跳跃仍用原高度。
		target.vz = minf(target.vz,UPDRAFT)
		lifted = true
		_flash(vent.offset,Vector2(0.83,0.95),"lift")

func _step_rite() -> void:
	match task:
		Task.CHASE:
			_lift()
			if not primed and target.height > HIGH and _touch(goal):
				primed = true
				_flash(goal.offset-Vector2(0,104),Vector2(0.85,0.85),"feather")
				_refresh()
		Task.LIFT:
			if remaining() <= 0.22:
				_lift()
		Task.WALL:
			if not locked and remaining() <= RETURN:
				locked = true
				primed = _touch(goal) and not target.is_airborne()
				_flash(goal.offset-Vector2(0,60),Vector2.ONE,"brace" if primed else "burst")
				_refresh()
		Task.DIVE:
			if not locked:
				_aim()
				if progress() >= 0.53:
					locked = true
					primed = _touch(goal)
					_refresh()
		Task.RUN:
			if not primed and _touch(goal) and not target.is_airborne():
				primed = true
				_refresh()
	if remaining() <= 0:
		_resolve(_counter())

func _counter() -> bool:
	match task:
		Task.RUN,Task.CHASE,Task.WALL: return primed
		Task.LIFT: return target.height > HIGH and _touch(goal)
		Task.DIVE: return primed and not _touch(_shapes[0],target.circle_radius())
	return _touch(goal) and not target.is_airborne()

func _clear_wind() -> void:
	if is_instance_valid(current):
		current.queue_free()
	current = null

func _resolve(success: bool) -> void:
	_perfect = _perfect and success
	if not success:
		_pulse(_shapes[0],HIGH if task in [Task.CHASE,Task.LIFT] else 900.0)
	SkyMarks.impact(self,success)
	_clear_wind()
	_next += 1
	if _next < _order.size():
		_set_beat()
		return
	_shapes.clear()
	vent = null
	goal = null
	if _perfect:
		unit._cooldown = 0.0
		unit.tactics.counter_hint = "Wind broken · Counter now"
		_break_rite(REST,unit.tactics.counter_hint)
	elif success:
		unit.cancel_attack()
		unit._enter_state(Entity.State.IDLE)

func stop() -> void:
	_clear_wind()
	super()

func _draw() -> void:
	if not is_queued_for_deletion() and not _shapes.is_empty() and is_instance_valid(target):
		SkyMarks.paint(self)
