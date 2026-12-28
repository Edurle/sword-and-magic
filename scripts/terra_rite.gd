class_name TerraRite
extends MonsterRite
## 荒芜首领。沙漏锁定、交错的残痕与镜像重演都随攻击时钟推进。
## 地面预警就是命中范围。每拍可以单独闪避，整组破解才会得到反击时间。
enum Kind { WORM, DRAGON, CRAB, GIANT, FOX, KNIGHT, MIRAGE, FIRST }
enum Task { REWIND, BEAM, AFTER, PINCER, LEAP, WARP, CUT, BACK, DIAL, REPLAY }
const TRIALS := {
	"quicksand_ruins":Kind.WORM, "bone_sands":Kind.DRAGON, "dry_riverbed":Kind.CRAB,
	"windcarve_spires":Kind.GIANT, "abandoned_outpost":Kind.FOX, "eclipse_altar":Kind.KNIGHT,
	"mirage_oasis":Kind.MIRAGE, "spacetime_rift":Kind.FIRST
}
const PLANS := [
	[Task.REWIND,Task.PINCER,Task.REWIND], [Task.BEAM,Task.AFTER,Task.LEAP,Task.DIAL],
	[Task.PINCER,Task.LEAP,Task.PINCER], [Task.WARP,Task.REWIND,Task.WARP],
	[Task.CUT,Task.BACK,Task.CUT], [Task.DIAL,Task.CUT,Task.DIAL],
	[Task.REPLAY,Task.REWIND,Task.REPLAY], [Task.DIAL,Task.WARP,Task.REPLAY]
]
const SPAN := [2.50,1.86,1.48,2.14,1.92,2.56,2.42,1.64,3.10,4.10]
const PAD := Vector2(66,39)
const LIFT := 50.0
const REST := 2.45
const CHARGE := 0.45
const RECORD := 0.42
const EXPOSE := 0.65

var kind: Kind
var phase := 1
var task: Task
var focus := Vector2.ZERO
var goal: HitArea
var gate: HitArea
var sun: HitArea
var echo: TerraEcho
var anchor := Vector2.ZERO
var locked := false
var primed := false
var charge := 0.0
var _order: Array[Task] = []
var _perfect := true
var _old_time := 0.0
var _vertical := false

static func try_begin(m: Monster, foe: Entity) -> bool:
	var stage := stage_of(m)
	if m.attack == null or (stage == m.tactics.boss_phase and m._clock < m.tactics.rite_ready):
		return false
	var gap := (foe.global_position-m.global_position).abs()
	if gap.x > 752 or gap.y > 286:
		return false
	var r := TerraRite.new()
	r.kind = TRIALS[m.hunt_dungeon]
	r.phase = stage
	var extra := 0.0 if m.tactics.rules.environment else 0.32
	# 骨龙每轮都有一次余光。终章从重演开始逐段前置过门、日晷。
	var first := 3-stage if r.kind == Kind.FIRST else 0
	var count := stage+1 if r.kind == Kind.DRAGON else stage
	for i in count:
		var action: Task = PLANS[r.kind][first+i]
		r._order.append(action)
		r._beats.append(0.0 if i == 0 else r._beats.back()+float(SPAN[action])+extra*0.5)
	r.task = r._order[0]
	var move := AttackDef.make({"cast_time":float(SPAN[r.task])+extra,"cast_armor":1,
		"active_from":0.0,"active_to":0.0,"duration":r._beats.back()+0.78,"pulse_only":true,
		"damage":maxi(1,m.attack.damage),"knockback":0.0,"stun":0.21,"hitstop":0.0,
		"magic":r.kind in [Kind.DRAGON,Kind.KNIGHT,Kind.MIRAGE,Kind.FIRST]})
	if r.kind == Kind.DRAGON:
		move.elements.append(AttackDef.Element.DARK)
	elif r.kind == Kind.KNIGHT:
		move.elements.append(AttackDef.Element.LIGHT)
	if not r._begin(m,foe,move,r.prompt(),11.0):
		return false
	r._refresh()
	m.tactics.boss_phase = stage
	return true

func prompt() -> String:
	match task:
		Task.REWIND:
			return "Bite locked · Return" if locked else "Lure the bite away"
		Task.BEAM: return "Deadlight · Change lanes"
		Task.AFTER: return "Afterglow · Return"
		Task.PINCER: return "Claws · Follow the gap"
		Task.LEAP: return "Low sweep · Jump at impact"
		Task.WARP:
			return "Beyond the gate · Stay" if primed else "Quake · Enter the gate"
		Task.CUT:
			return "Slash · Behind the shade" if locked else "Wait for the shade"
		Task.BACK: return "Backslash · Cross back"
		Task.DIAL:
			return "Eclipse · Return to shade" if primed else "Charge the sun · 2x cooldown"
		Task.REPLAY:
			if not locked:
				return "Mirror · Record an attack"
			if echo.release < 0:
				return "Empty mirror · Move away"
			if echo.left <= 0:
				return "Mirror shattered"
			return "Strike the gold shard" if echo.exposed else "Replay · Wait for gold"
	return ""

func _prepare() -> void:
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

## 优先放在可步行直达的路径上。纵轴贴墙时整条射线或钳口一起转向。
func _pick(length: float, depth := false) -> Vector2:
	var x := Vector2(length if focus.x < 0 else -length,0)
	var y := Vector2(0,141 if _next%2 == 0 else -141)
	var steps := [y,-y,x,-x] if depth else [x,-x,y,-y]
	for step: Vector2 in steps:
		for factor: float in [1.0,0.86,0.79]:
			var p := focus+step*factor
			if p.length() <= 110 or not _clear(focus,p):
				continue
			if task != Task.WARP or _clear(focus,focus.lerp(p,0.5)):
				return p
	return focus

func progress() -> float:
	# 读条结束帧的 cast_progress 已归零，合钳不能在结算时跳回起点。
	if _next == 0 and _time >= 0.0:
		return 1.0
	return super()

func _set_beat() -> void:
	task = _order[_next]
	_old_time = _time
	locked = false
	primed = false
	charge = 0.0
	gate = null
	sun = null
	if task not in [Task.BACK,Task.AFTER]:
		focus = _feet()
	goal = _oval(focus,PAD)
	_shapes.clear()
	match task:
		Task.REWIND:
			_shapes = [_oval(focus,Vector2(137,69))]
		Task.BEAM:
			anchor = _pick(214,true)
			_vertical = anchor.y == focus.y
			goal = _oval(anchor,PAD)
			_shapes = [_beam(focus)]
		Task.AFTER:
			_shapes = [_beam(anchor)]
		Task.PINCER:
			goal = _oval(_pick(226),PAD)
			_vertical = goal.offset.y != focus.y
			_pinch(0.0)
		Task.LEAP:
			_sweep()
		Task.WARP:
			goal = _oval(_pick(292),PAD)
			gate = _oval(focus.lerp(goal.offset,0.5),Vector2(51,36))
			_shapes = [_oval(focus,Vector2(171,69))]
		Task.CUT:
			goal = null
			_shapes = [_oval(focus,Vector2(93,56))]
		Task.BACK:
			locked = true
			_shapes = [_slash(anchor,focus)]
		Task.DIAL:
			sun = _oval(_pick(236),Vector2(92,51))
			_shapes = [_oval(sun.offset,Vector2(133,68))]
		Task.REPLAY:
			goal = null
			echo = TerraEcho.new()
			echo.setup(target,arena,focus)
			add_child(echo)
			echo.record(target)
	# 极窄的死角不放重叠的门、光线或日晷。保持原读条，改为可以原地起跳的横扫。
	if task in [Task.BEAM,Task.AFTER,Task.BACK] and anchor == focus:
		_sweep()
	elif task in [Task.WARP,Task.PINCER] and goal.offset == focus:
		_sweep()
	elif task == Task.DIAL and sun.offset == focus:
		_sweep()
	_refresh()

func _sweep() -> void:
	task = Task.LEAP
	goal = null
	gate = null
	sun = null
	_shapes = [HitArea.rect(focus.x-410,focus.y-106,820,212)]

func _beam(at: Vector2) -> HitArea:
	if _vertical:
		return HitArea.rect(at.x-73,at.y-255,146,510)
	return HitArea.rect(at.x-520,at.y-43,1040,86)

func _pinch(t: float) -> void:
	var center := focus.lerp(goal.offset,minf(1.0,t/0.72))
	if _vertical:
		_shapes = [HitArea.rect(center.x-277,center.y-295,554,215),HitArea.rect(center.x-277,center.y+80,554,215)]
	else:
		_shapes = [HitArea.rect(center.x-467,center.y-105,356,210),HitArea.rect(center.x+111,center.y-105,356,210)]

func _slash(at: Vector2, behind: Vector2) -> HitArea:
	var dir := behind.direction_to(at)
	if dir.y != 0:
		return HitArea.rect(at.x-235,at.y-(47 if dir.y > 0 else 204),470,251)
	return HitArea.rect(at.x-(75 if dir.x > 0 else 385),at.y-91,460,182)

func _refresh() -> void:
	if unit._cast_skill != null and unit.attack_def == def:
		unit._cast_skill.display_name = prompt()
	queue_redraw()

func warnings() -> Array[HitArea]:
	var result := _shapes.duplicate()
	if goal != null:
		result.append(goal)
	if gate != null:
		result.append(gate)
	if task == Task.REPLAY and not locked and is_instance_valid(echo):
		result.append(_oval(_feet(),PAD))
	return result

func notice_color() -> Color:
	return MINT if primed else MonsterTag.BOSS

func _transfer() -> void:
	if primed or not _grounded(gate) or target.state not in [Entity.State.MOVE,Entity.State.IDLE]:
		return
	if target.is_disabled() or target.is_rooted() or goal.offset == focus:
		return
	# 踏入时再检查一次。出口后来被堵住可以普通走位躲开。
	if not _clear(goal.offset,goal.offset):
		return
	_flash(_feet(),Vector2.ONE,"glint")
	target.global_position = to_global(goal.offset)
	target._update_bounds()
	primed = true
	_flash(goal.offset,Vector2.ONE,"glint")

func _replay(t: float) -> void:
	if t < RECORD:
		echo.sample()
		return
	locked = true
	echo.play(clampf(inverse_lerp(RECORD,EXPOSE,t),0.0,1.0))
	if echo.exposed and echo.is_broken():
		primed = true
		_shapes.clear()
	else:
		_shapes = [echo.strike_area]

func _step_rite() -> void:
	var t := progress()
	var delta := _time-_old_time
	_old_time = _time
	match task:
		Task.REWIND:
			if not locked:
				_shapes[0].offset = _feet()
				locked = t >= 0.52
		Task.PINCER:
			_pinch(t)
		Task.WARP:
			_transfer()
		Task.CUT:
			if not locked and t >= 0.41:
				focus = _feet()
				anchor = _pick(203)
				goal = _oval(anchor,PAD)
				if anchor == focus:
					_sweep()
				else:
					_shapes = [_slash(focus,anchor)]
				locked = true
		Task.DIAL:
			if _grounded(sun):
				charge += delta
				if target is Player and (target as Player).skills != null:
					(target as Player).skills.advance_cooldowns_frame()
				primed = charge >= CHARGE
		Task.REPLAY:
			if not is_instance_valid(echo) or echo.is_queued_for_deletion():
				unit.cancel_attack()
				unit._enter_state(Entity.State.IDLE)
				return
			_replay(t)
	if unit._cast_skill != null and unit._cast_skill.display_name != prompt():
		_refresh()
	if _time >= _beats[_next]:
		_resolve(_counter())

func _counter() -> bool:
	if task == Task.REPLAY:
		return primed
	if task == Task.LEAP:
		return target.height > LIFT and _touch(_shapes[0])
	if task in [Task.WARP,Task.DIAL] and not primed:
		return false
	for shape in _shapes:
		if _touch(shape,target.circle_radius()):
			return false
	return _grounded(goal)

func _release_echo() -> void:
	if is_instance_valid(echo):
		echo.finish_recording()
		echo.queue_free()
	echo = null

func _resolve(success: bool) -> void:
	_perfect = _perfect and success
	if not success:
		for area in _shapes:
			_pulse(area,LIFT if task == Task.LEAP else 900.0)
	TerraMarks.impact(self,success)
	_release_echo()
	_next += 1
	if _next < _order.size():
		_set_beat()
		return
	_shapes.clear()
	goal = null
	gate = null
	sun = null
	if _perfect:
		unit._cooldown = 0.0
		unit.tactics.counter_hint = "Time fractured · Counter"
		_break_rite(REST,unit.tactics.counter_hint)
	elif success:
		unit.cancel_attack()
		unit._enter_state(Entity.State.IDLE)

func stop() -> void:
	_release_echo()
	super()

func _draw() -> void:
	if is_queued_for_deletion() or _next >= _order.size() or not is_instance_valid(target):
		return
	TerraMarks.paint(self)
