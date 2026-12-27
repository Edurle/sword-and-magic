class_name FrostRite
extends MonsterRite
## 凛冬首领的步法、薄冰和冰柱共用出招时钟。冰柱只接收真实的攻击判定。
## 完整应对才获得失衡窗口。绕出范围可以单纯避伤。每轮每人最多中一次。

enum Kind { WOLF, FOREMAN, ORCA, MIRROR, COUNT, WING, MOTHER, AURORA }
enum Task { BRAKE, COVER, BREAK, BAIT, COPY, LANCE, LEAP, FLAME }
const TRIALS := {
	"frostwhisper_wood":Kind.WOLF, "everfrost_mine":Kind.FOREMAN, "wailing_sea":Kind.ORCA,
	"mirror_lake":Kind.MIRROR, "coldiron_keep":Kind.COUNT, "ice_rift_gorge":Kind.WING,
	"bonefield":Kind.MOTHER, "aurora_summit":Kind.AURORA
}
const WIND := [2.30,2.12,2.20,2.65,2.68,2.20,1.94,2.64]
const FIELD := Vector2(505,229)
const STEP := Vector2(90,54)
const REST := 2.25
const LIFT := 56.0
const STILL := 0.18
const LOCK := 0.45
const SHARDS := Vector2(308,148)

var kind: Kind
var phase := 1
var task: Task
var focus := Vector2.ZERO
var goal: HitArea
var pillar: FrostPillar
var sheet: RegionalTerrain
var locked := false
var primed := false
var still := 0.0
var side := 1
var _order: Array[Task] = []
var _previous := 0.0
var _start := 0.0
var _last := Vector2.ZERO
var _watch: AttackDef
var _perfect := true

static func try_begin(m: Monster, foe: Entity) -> bool:
	var stage := stage_of(m)
	if m.attack == null or (stage == m.tactics.boss_phase and m._clock < m.tactics.rite_ready):
		return false
	var gap := (foe.global_position-m.global_position).abs()
	if gap.x > 752 or gap.y > 286:
		return false
	var r := FrostRite.new()
	r.kind = TRIALS[m.hunt_dungeon]
	r.phase = stage
	var extra := 0.0 if m.tactics.rules.environment else 0.32
	r._plan(extra)
	var move := AttackDef.make({"cast_time":float(WIND[r.task])+extra,"cast_armor":1,
		"active_from":0.0,"active_to":0.0,"duration":r._beats.back()+0.78,"pulse_only":true,
		"damage":maxi(1,m.attack.damage),"knockback":0.0,"stun":0.21,"hitstop":0.0,
		"magic":r.kind not in [Kind.ORCA,Kind.COUNT,Kind.WING]})
	if r.kind not in [Kind.ORCA,Kind.COUNT]:
		move.elements.append(AttackDef.Element.ICE)
	if not r._begin(m,foe,move,r.prompt(),10.0):
		return false
	m.tactics.boss_phase = stage
	return true

func _plan(extra: float) -> void:
	if kind in [Kind.FOREMAN,Kind.AURORA]:
		if kind == Kind.AURORA and phase >= 2:
			_order.append(Task.BRAKE)
		if kind == Kind.AURORA and phase >= 3:
			_order.append(Task.LEAP)
		if kind == Kind.FOREMAN and phase >= 2:
			_order.append(Task.COVER)
		_order.append(Task.COVER)
		_order.append(Task.BREAK)
	else:
		var moves: Array[Task] = [Task.BRAKE,Task.COVER,Task.BAIT,Task.COPY,Task.LANCE,Task.LEAP,Task.FLAME]
		for i in phase:
			_order.append(moves[kind])
	task = _order[0]
	_beats.append(0.0)
	for i in range(1,_order.size()):
		var delay := float(WIND[_order[i]]) - 0.26 + extra*0.5
		if _order[i] == Task.BREAK and phase == 3:
			delay += 0.69
		_beats.append(_beats.back()+delay)

func prompt() -> String:
	match task:
		Task.BRAKE: return "Foothold · Stay still" if primed else "Whiteout · Brake on the flake"
		Task.COVER: return "Shelter behind the ice"
		Task.BREAK: return "Shatter · Strike twice" if is_instance_valid(pillar) and pillar.left > 1 else "Shatter the golden pillar"
		Task.BAIT: return "Breach locked · Get out" if locked else "Breach · Bait on the floe"
		Task.COPY:
			if primed:
				return "Reflection · Slip behind"
			return "Mirror sealed · Dodge" if locked else "Mirror · Launch an attack"
		Task.LANCE: return "Lance set · Take the flank" if locked else "Lance · Wait for the lock"
		Task.LEAP: return "Ice bridge · Jump at impact"
		Task.FLAME: return "Smash the frozen flame" if locked else "Frozen flame · Wait for gold"
	return ""

func _prepare() -> void:
	_previous = _time
	_set_beat()

func _feet() -> Vector2:
	return target.global_position - global_position

func _oval(p: Vector2, size: Vector2) -> HitArea:
	return HitArea.ellipse(p.x,p.y,size.x,size.y)

func _touch(area: HitArea, radius := 0.0) -> bool:
	return area.meets_circle(Vector2.ZERO,1,_feet(),radius)

func _grounded(area: HitArea) -> bool:
	return not target.is_airborne() and _touch(area)

func _clear(a: Vector2, b: Vector2) -> bool:
	var route := target.footprint_at(to_global(a)).merge(target.footprint_at(to_global(b)))
	return arena.ground_rect().encloses(route) and battle.first_obstacle(route) == null and not unit.tactics._hot(to_global(b))

## 保留整条通路的脚底宽度。掩体优先错开纵深，人物贴身时引导向后撤。
func _pick(dx: float, dy: float, depth_first := false) -> Vector2:
	var x := Vector2(side*dx,0)
	var y := Vector2(0,dy if _next%2 == 0 else -dy)
	var steps := [y,-y,-x,x] if depth_first else [x,-x,y,-y]
	if task == Task.COPY:
		steps = [x,x*0.79,y,-y,y*0.60,-y*0.60,x*0.58]
	else:
		steps.append_array([y*0.82,-y*0.82])
	for step: Vector2 in steps:
		var p := focus+step
		if task in [Task.BRAKE,Task.COVER] and absf(p.x) < 166:
			continue
		if task == Task.FLAME and absf(p.x) < 120:
			continue
		if _clear(focus,p):
			return p
	return focus

func _new_pillar(p: Vector2) -> void:
	pillar = FrostPillar.new()
	pillar.setup(target,arena,p)
	add_child(pillar)

## 提前打碎冰核时，下一轮预警即刻开始，但不提前落下，保留护卫的错峰时间。
func progress() -> float:
	if _next == 0 or _next >= _beats.size():
		return super()
	return clampf(inverse_lerp(_start,_beats[_next],_time),0.0,1.0)

func _set_beat() -> void:
	_start = _time
	task = _order[_next]
	focus = _feet()
	_last = focus
	side = 1 if focus.x < 0 else -1
	primed = false
	locked = false
	still = 0.0
	goal = null
	_shapes = [_oval(focus,FIELD)]
	match task:
		Task.BRAKE:
			goal = _oval(_pick(216,128),STEP)
			sheet = TrapDB.spawn("glaze_ice") as RegionalTerrain
			sheet.arena = arena
			sheet.position = focus.lerp(goal.offset,0.5) - Vector2(0,sheet.def.size.y*0.5)
			add_child(sheet)
			sheet.show_behind_parent = true
		Task.COVER:
			goal = _oval(_pick(208,107,true),STEP)
			var p := goal.offset
			var toward := 1 if p.x < 0 else -1
			_new_pillar(p+Vector2(135*toward,clampf(-p.y*0.28,-34,34)))
		Task.BREAK:
			pillar.open(2 if phase == 3 else 1)
			_shapes = [_oval(pillar.position+pillar.size*0.5,FIELD)]
		Task.BAIT:
			goal = _oval(_pick(202,122),STEP)
		Task.COPY:
			_watch = target.attack_def
		Task.LANCE:
			_aim_lance()
		Task.LEAP:
			goal = _oval(focus,Vector2(215,65))
		Task.FLAME:
			var p := _pick(151,92)
			_new_pillar(p)
	_refresh()

func _refresh() -> void:
	if unit._cast_skill != null and unit.attack_def == def:
		unit._cast_skill.display_name = prompt()
	queue_redraw()

func warnings() -> Array[HitArea]:
	var result := _shapes.duplicate()
	if goal != null:
		result.append(goal)
	return result

func _aim_lance() -> void:
	focus = _feet()
	_shapes = [HitArea.rect(minf(focus.x,0)-210,focus.y-45,absf(focus.x)+420,90)]

func _lock_lance() -> void:
	var dx := side*minf(150,absf(focus.x))
	for step: Vector2 in [Vector2(dx,-117),Vector2(dx,117),Vector2(0,-116),Vector2(0,116),Vector2(0,-91),Vector2(0,91)]:
		if _clear(focus,focus+step):
			goal = _oval(focus+step,Vector2(114,37))
			return
	# 两侧都被实体堵住时可沿枪路撤到枪尖之外。
	var p := focus-Vector2(side*329,0)
	goal = _oval(p if _clear(focus,p) else _pick(176,92),STEP)

## 镜刃记住新出招的位置和朝向。举刀之前已有的攻击或持续场不能自动引镜。
func _reflect() -> void:
	var move := target.attack_def
	var copied := move != null and move != _watch and move.kind in [AttackDef.Kind.MELEE,AttackDef.Kind.SHOT]
	_watch = move
	if not copied and progress() < 0.58:
		return
	locked = true
	primed = copied
	focus = _feet()
	side = target.facing
	_shapes = [_oval(focus+Vector2(104*side,0),Vector2(244,111))]
	if copied:
		goal = _oval(_pick(-265,172),Vector2(76,43))
	_refresh()

func _lost_pillar() -> bool:
	return task in [Task.COVER,Task.BREAK,Task.FLAME] and (not is_instance_valid(pillar) or pillar.is_queued_for_deletion())

func _step_rite() -> void:
	if _lost_pillar():
		unit.cancel_attack()
		unit._enter_state(Entity.State.IDLE)
		return
	var dt := _time-_previous
	_previous = _time
	match task:
		Task.BRAKE:
			var slow := _last.distance_to(_feet()) <= 62.0*dt
			still = still+dt if _grounded(goal) and slow else 0.0
			_last = _feet()
			primed = still >= STILL
			_refresh()
		Task.BAIT:
			if not locked and progress() >= LOCK:
				locked = true
				primed = _grounded(goal)
				_shapes = [_oval(_feet(),Vector2(155,79))]
				goal = null
				_refresh()
		Task.COPY:
			if not locked:
				_reflect()
		Task.LANCE:
			if not locked:
				_aim_lance()
				if progress() >= LOCK:
					locked = true
					_lock_lance()
					_refresh()
		Task.FLAME:
			if not locked and progress() >= LOCK:
				locked = true
				pillar.open(1)
				_refresh()
		Task.BREAK:
			_refresh()
	if task in [Task.BREAK,Task.FLAME] and pillar.is_broken():
		_resolve(true)
		return
	if _time >= _beats[_next]:
		_resolve(_counter())

func _counter() -> bool:
	match task:
		Task.BRAKE: return primed
		Task.COVER: return _grounded(goal)
		Task.BAIT: return primed and not _touch(_shapes[0],target.circle_radius())
		Task.COPY: return primed and _grounded(goal)
		Task.LANCE: return locked and _grounded(goal)
		Task.LEAP: return _touch(goal) and target.height > LIFT
	return false

func _clear_props(keep := false) -> void:
	if is_instance_valid(sheet):
		sheet.queue_free()
		sheet = null
	if not keep and is_instance_valid(pillar):
		pillar.queue_free()
		pillar = null

func _resolve(success: bool) -> void:
	_perfect = _perfect and success
	if not success:
		_pulse(_shapes[0],LIFT if task == Task.LEAP else 900.0)
	elif task in [Task.BREAK,Task.FLAME]:
		pillar.scatter(unit,SHARDS)
	FrostMarks.impact(self,success)
	_clear_props(task == Task.COVER and _order[_next+1] == Task.BREAK)
	_next += 1
	if _next < _order.size():
		_set_beat()
		return
	_shapes.clear()
	goal = null
	if _perfect:
		unit._cooldown = 0.0
		unit.tactics.counter_hint = "Shards · Counter now"
		_break_rite(REST,unit.tactics.counter_hint)
	elif success:
		unit.cancel_attack()
		unit._enter_state(Entity.State.IDLE)

func stop() -> void:
	_clear_props()
	super()

func _draw() -> void:
	if not is_queued_for_deletion() and not _shapes.is_empty() and is_instance_valid(unit) and is_instance_valid(target) and not _lost_pillar():
		FrostMarks.paint(self)
