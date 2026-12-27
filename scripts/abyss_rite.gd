class_name AbyssRite
extends MonsterRite
## 深渊首领。每一拍可单独避伤，连续破招可让首领失衡。
## 紫印是自愿承受的侵蚀，只提高这一轮失误时的伤害和完整反击的时长，不写入角色。
## 追猎取实际走过的足迹，凝视、安静和侵蚀均与读条共用战斗时钟。

enum Kind { GUARD, SCALE, WOLF, LIZARD, PRIEST, NEWT, MOLE, WARDEN }
enum Task { GAZE, ACID, HUNT, PRISM, SOUL, LEAP, LISTEN, LOCK }
const TRIALS := {
	"sunken_crypt":Kind.GUARD, "acid_river":Kind.SCALE, "fungal_wood":Kind.WOLF,
	"stalactite_caves":Kind.LIZARD, "witch_lab":Kind.PRIEST, "magma_fissure":Kind.NEWT,
	"blind_mine":Kind.MOLE, "ancient_ruins":Kind.WARDEN
}
const PLANS := [
	[Task.GAZE,Task.HUNT,Task.GAZE], [Task.ACID,Task.ACID,Task.ACID],
	[Task.HUNT,Task.LISTEN,Task.HUNT], [Task.PRISM,Task.GAZE,Task.PRISM],
	[Task.SOUL,Task.GAZE,Task.SOUL], [Task.LEAP,Task.ACID,Task.LEAP],
	[Task.LISTEN,Task.HUNT,Task.LISTEN], [Task.SOUL,Task.HUNT,Task.LOCK]
]
const SPAN := [2.50,2.60,2.85,2.57,3.10,2.26,2.72,3.38]
const REST := 2.20
const PRICE := 0.25
const BONUS := 0.60
const CHARGE := 0.38
const DELAY := 0.56
const LIFT := 54.0
const FIELD := Vector2(441,202)
const PAD := Vector2(74,44)
const CLAW := Vector2(153,76)

var kind: Kind
var phase := 1
var task: Task
var focus := Vector2.ZERO
var goal: HitArea
var seal: AbyssSeal
var offer: HitArea
var debt := 0
var charge := 0.0
var primed := false
var locked := false
var still := 0.0
var trace: Array[Vector2] = []
var _stamps: Array[float] = []
var _order: Array[Task] = []
var _perfect := true
var _start := 0.0
var _old_time := 0.0
var _last := Vector2.ZERO
var _destination := Vector2.ZERO
var _launch := Vector2.ZERO
var _pools: Array[HitArea] = []

static func try_begin(m: Monster, foe: Entity) -> bool:
	var stage := stage_of(m)
	if m.attack == null or (stage == m.tactics.boss_phase and m._clock < m.tactics.rite_ready):
		return false
	var gap := (foe.global_position-m.global_position).abs()
	if gap.x > 752 or gap.y > 286:
		return false
	var r := AbyssRite.new()
	r.kind = TRIALS[m.hunt_dungeon]
	r.phase = stage
	var extra := 0.0 if m.tactics.rules.environment else 0.32
	# 监狱每段以开锁收尾，最后一段先夺魂、再追影。
	var first := 3-stage if r.kind == Kind.WARDEN else 0
	for i in stage:
		var action: Task = PLANS[r.kind][first+i]
		r._order.append(action)
		r._beats.append(0.0 if i == 0 else r._beats.back()+float(SPAN[action])+extra*0.5)
	r.task = r._order[0]
	var move := AttackDef.make({"cast_time":float(SPAN[r.task])+extra,"cast_armor":1,
		"active_from":0.0,"active_to":0.0,"duration":r._beats.back()+0.78,"pulse_only":true,
		"damage":maxi(1,m.attack.damage),"knockback":0.0,"stun":0.21,"hitstop":0.0,
		"magic":r.kind not in [Kind.WOLF,Kind.MOLE]})
	if r.kind == Kind.NEWT:
		move.elements.append(AttackDef.Element.FIRE)
	elif r.kind in [Kind.GUARD,Kind.PRIEST,Kind.WARDEN]:
		move.elements.append(AttackDef.Element.DARK)
	if not r._begin(m,foe,move,r.prompt(),10.6):
		return false
	m.tactics.boss_phase = stage
	return true

func prompt() -> String:
	match task:
		Task.GAZE:
			if primed:
				return "Eye shut · Face the guardian"
			return "Gaze · Turn your back"
		Task.ACID: return "Corrosion · Reach the dry stone"
		Task.HUNT:
			if locked:
				return "Pounce · Stay outside"
			return "Lead your shadow to the lure"
		Task.PRISM:
			if not locked:
				return "Prism · Wait for gold"
			return "Strike the gold prism twice" if is_instance_valid(seal) and seal.left > 1 else "Strike the gold prism"
		Task.SOUL: return "Carry your soul home" if primed else "Chase your stolen soul"
		Task.LEAP: return "Land across the rift" if primed else "Jump across the rift"
		Task.LISTEN: return "Burrow · Stop moving" if locked else "Draw the beast · Move away"
		Task.LOCK:
			if primed:
				return "Step into the breach"
			return "Strike the golden lock" if locked else "Prison · Wait for gold"
	return ""

func _prepare() -> void:
	_old_time = _time
	_set_beat()

func _feet() -> Vector2:
	return target.global_position-global_position

func _oval(p: Vector2, size: Vector2) -> HitArea:
	return HitArea.ellipse(p.x,p.y,size.x,size.y)

func _touch(area: HitArea, radius := 0.0) -> bool:
	return area.meets_circle(Vector2.ZERO,1,_feet(),radius)

func _grounded(area: HitArea) -> bool:
	return not target.is_airborne() and _touch(area)

func _clear(a: Vector2, b: Vector2) -> bool:
	var route := target.footprint_at(to_global(a)).merge(target.footprint_at(to_global(b)))
	var dest := to_global(b)
	return arena.ground_rect().encloses(target.footprint_at(dest)) and is_equal_approx(target._clamp_x(dest.x,dest.y),dest.x) \
			and battle.first_obstacle(route) == null and not unit.tactics._hot(dest)

func _tainted(p: Vector2) -> bool:
	for pool in _pools:
		if pool.meets_circle(Vector2.ZERO,1,p,target.circle_radius()):
			return true
	return false

## 先找能直达的整条路线。绕开前几拍留在地下的酸池。没有位置时不在墙外生成目标。
func _pick(length: float, depth := false) -> Vector2:
	var x := Vector2(length if focus.x < 0 else -length,0)
	var y := Vector2(0,129 if _next%2 == 0 else -129)
	var steps := [y,-y,x,-x] if depth else [x,-x,y,-y]
	if task == Task.ACID:
		steps.append_array([x+y*0.76,x-y*0.76,-x+y*0.76,-x-y*0.76])
	for step: Vector2 in steps:
		for factor: float in [1.0,0.84]:
			var p := focus+step*factor
			if p.length() > 110 and not _tainted(p) and _clear(focus,p):
				return p
	return focus

## 祭印在主路线旁，不能在出生脚下自动加层。贴墙没有旁路时允许放弃这次交易。
func _offer() -> void:
	if kind not in [Kind.SCALE,Kind.PRIEST,Kind.WARDEN] or debt >= 2 or not _perfect:
		return
	var away := Vector2(-172 if focus.x < 0 else 172,0)
	var end := _destination if task == Task.SOUL else (goal.offset if goal != null else focus)
	for step: Vector2 in [away,-away,Vector2(-125,-100),Vector2(125,-100),Vector2(0,110)]:
		var p := focus+step
		if p.length() < 115 or not _clear(focus,p) or _tainted(p):
			continue
		if end != focus and Geometry2D.get_closest_point_to_segment(p,focus,end).distance_to(p) < 96:
			continue
		offer = _oval(p,Vector2(58,36))
		return

func progress() -> float:
	if _next == 0 or _next >= _beats.size():
		return super()
	# 晶体可以提前击碎。下一拍从碎裂时开始预警，仍在队友已预留的时刻收招。
	return clampf(inverse_lerp(_start,_beats[_next],_time),0.0,1.0)

func _set_beat() -> void:
	_start = _time
	task = _order[_next]
	focus = _feet()
	_last = focus
	_destination = focus
	_launch = focus
	locked = false
	primed = false
	still = 0.0
	trace.clear()
	_stamps.clear()
	charge = 0.0
	goal = null
	offer = null
	_shapes = [_oval(focus,FIELD)]
	match task:
		Task.ACID:
			var stone := _pick(255,_next%2 == 1)
			# 三面被障碍封住时，优先退去最早的旧池，不能把净石放进仍会触发的旧池。
			while stone == focus and not _pools.is_empty():
				_pools.pop_front()
				stone = _pick(255,_next%2 == 1)
			goal = _oval(stone,PAD)
			_shapes = [_oval(focus,Vector2(170,80))]
		Task.HUNT:
			goal = _oval(_pick(195),PAD)
			_shapes = [_oval(focus,CLAW)]
		Task.PRISM,Task.LOCK:
			goal = _oval(_pick(164),PAD)
			seal = AbyssSeal.new()
			seal.prison = task == Task.LOCK
			seal.setup(target,arena,goal.offset)
			add_child(seal)
		Task.SOUL:
			_destination = _pick(255)
			goal = _oval(focus,PAD)
		Task.LEAP:
			goal = _oval(_pick(242),PAD)
			_shapes = [HitArea.rect(focus.x-436,focus.y-97,872,194)]
		Task.LISTEN:
			_shapes = [_oval(focus,CLAW)]
	_offer()
	_refresh()

func _refresh() -> void:
	if unit._cast_skill != null and unit.attack_def == def:
		unit._cast_skill.display_name = prompt()
	queue_redraw()

func warnings() -> Array[HitArea]:
	var result := _shapes.duplicate()
	if not result.is_empty():
		result.append_array(_pools)
		if goal != null:
			result.append(goal)
		if offer != null:
			result.append(offer)
	return result

func notice_color() -> Color:
	return MINT if primed else MonsterTag.BOSS

func soul() -> Vector2:
	return focus.lerp(_destination,clampf(progress()*1.54,0.0,1.0))

func _corrode(delta: float) -> void:
	if offer == null:
		return
	if not _grounded(offer) or target.is_disabled():
		charge = 0.0
		return
	charge += delta
	if charge >= CHARGE:
		charge = 0.0
		debt += 1
		_flash(offer.offset,Vector2(0.7,0.54),"gloam")
		if debt == 2:
			offer = null

func _stalk() -> void:
	if locked:
		return
	trace.append(_feet())
	_stamps.append(_time)
	while trace.size() > 1 and _stamps[1] <= _time-DELAY:
		trace.pop_front()
		_stamps.pop_front()
	_shapes[0].offset = trace.front()
	if progress() >= 0.68:
		locked = true
		primed = goal.meets_circle(Vector2.ZERO,1,_shapes[0].offset,0.0)

func _listen(delta: float) -> void:
	var noise := _last.distance_to(_feet()) > 0.5 or target.is_airborne() or target.state == Entity.State.ATTACK
	if not locked:
		if noise:
			_shapes[0].offset = _feet()
		locked = progress() >= 0.49
	elif progress() >= 0.74 and noise:
		# 最后一次响动会重新暴露脚点，不能靠攻击原地等反击。
		_shapes[0].offset = _feet()
		still = 0.0
	else:
		still += delta
	primed = locked and still >= 0.31 and not _touch(_shapes[0],target.circle_radius())

func _step_rite() -> void:
	var delta := _time-_old_time
	_old_time = _time
	_corrode(delta)
	match task:
		Task.GAZE:
			var away := target.facing * _feet().x > 0
			if not primed:
				still = still+delta if away and _grounded(_shapes[0]) else 0.0
				primed = still >= 0.30
		Task.HUNT:
			_stalk()
		Task.PRISM,Task.LOCK:
			if not is_instance_valid(seal) or seal.is_queued_for_deletion():
				unit.cancel_attack()
				unit._enter_state(Entity.State.IDLE)
				return
			if not locked and progress() >= 0.32:
				locked = true
				seal.open(2 if phase == 3 and task == Task.PRISM and _next == 2 else 1)
			if seal.is_broken():
				primed = true
				if task == Task.PRISM:
					_resolve(true)
					return
		Task.SOUL:
			if not primed and progress() >= 0.30 and not target.is_airborne() and soul().distance_to(_feet()) <= 65.0:
				primed = true
				_flash(soul()-Vector2(0,50),Vector2.ONE,"glint")
		Task.LEAP:
			var axis := focus.direction_to(goal.offset)
			var plane := focus.lerp(goal.offset,0.5)
			if not target.is_airborne():
				_launch = _feet()
			elif target.height > LIFT and (_launch-plane).dot(axis) < 0 and (_feet()-plane).dot(axis) >= 0:
				primed = true
		Task.LISTEN:
			_listen(delta)
	_last = _feet()
	if unit._cast_skill != null and unit._cast_skill.display_name != prompt():
		_refresh()
	if _time >= _beats[_next]:
		_resolve(_counter())

func _counter() -> bool:
	match task:
		Task.GAZE: return primed and target.facing*_feet().x < 0 and _grounded(_shapes[0])
		Task.ACID: return _grounded(goal) and not _tainted(_feet())
		Task.HUNT: return primed and not _touch(_shapes[0],target.circle_radius())
		Task.SOUL,Task.LEAP,Task.LOCK: return primed and _grounded(goal)
		Task.LISTEN: return primed
	return false

func _strike(area: HitArea, height_limit: float) -> void:
	_pulse(area,height_limit)
	# _pulse 创建单独的攻击副本，别把倍率写回怪物的基础攻击或下一轮。
	var hit := hitboxes.back() as Hitbox
	hit.def.damage = roundi(def.damage*(1.0+PRICE*debt))

func _release_prop() -> void:
	if is_instance_valid(seal):
		seal.queue_free()
	seal = null

func _resolve(success: bool) -> void:
	_perfect = _perfect and success
	if not success:
		_strike(_shapes[0],LIFT if task == Task.LEAP else 900.0)
		for pool in _pools:
			_strike(pool,44.0)
	AbyssMarks.impact(self,success)
	if task == Task.ACID and kind == Kind.SCALE:
		_pools.append(_shapes[0])
	_release_prop()
	_next += 1
	if _next < _order.size():
		_set_beat()
		return
	_shapes.clear()
	_pools.clear()
	goal = null
	offer = null
	if _perfect:
		unit._cooldown = 0.0
		unit.tactics.counter_hint = "Abyss breached · Counter" if debt == 0 else "Corruption reversed · Long counter"
		_break_rite(REST+BONUS*debt,unit.tactics.counter_hint)
	elif success:
		unit.cancel_attack()
		unit._enter_state(Entity.State.IDLE)

func stop() -> void:
	_release_prop()
	super()

func _draw() -> void:
	if not is_queued_for_deletion() and not _shapes.is_empty() and is_instance_valid(target):
		AbyssMarks.paint(self)
