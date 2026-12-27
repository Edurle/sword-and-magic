class_name IgnisRite
extends MonsterRite
## 焦热大陆按地牢区分共用怪物模板的首领。路线、掩体与落点相对起手位置，地面标记只读判定。
## 灰烬平原的风道、裂谷的震波和铸币厂的抢攻在火山口汇合。一整招共用一次受击记录。

enum Kind { WING, TREE, LAMP, ANVIL, SHELL, GLASS, RAFT, DRAGON }
enum Task { GAP, OUT, IN, COVER, STRIKE, LURE, JUMP, MIRROR, DRIFT }
const TRIALS := {
	"ashen_plain": Kind.WING, "charred_wood": Kind.TREE, "sulfur_pits": Kind.LAMP,
	"forge_remains": Kind.ANVIL, "lava_rift": Kind.SHELL, "obsidian_spires": Kind.GLASS,
	"boiling_lake": Kind.RAFT, "caldera": Kind.DRAGON
}
const WINDUP := [1.62, 1.80, 1.98, 2.54, 2.65, 2.42, 2.35, 2.48]
const EFFECTS := ["fire_arc","blaze","flare","fault","earthfall","reaping","boiler","sun"]
const FIELD := Vector2(526,237)
const HEART := Vector2(196,89)
const REST := 2.25
const LIFT := 44.0
const DRIFT_TIME := 0.62

var kind: Kind
var task: Task
var phase := 1
var focus := Vector2.ZERO
var goal: HitArea
var decoy: HitArea
var locked := false
var primed := false
var cooling := 0.0
var _start := Vector2.ZERO
var _end := Vector2.ZERO
var _previous := 0.0
var _perfect := true
var _extra := 0.0
var _order: Array[Task] = []

static func try_begin(m: Monster, foe: Entity) -> bool:
	var gap := (foe.global_position - m.global_position).abs()
	if m.attack == null or gap.x > 790 or gap.y > 277:
		return false
	var stage := stage_of(m)
	if stage == m.tactics.boss_phase and m._clock < m.tactics.rite_ready:
		return false
	var choice: Kind = TRIALS[m.hunt_dungeon]
	if choice in [Kind.ANVIL,Kind.DRAGON] and (gap.x > 515 or gap.y > 152):
		return false
	var r := IgnisRite.new()
	r.phase = stage
	r.kind = choice
	r._effect = EFFECTS[choice]
	r._extra = 0.0 if m.tactics.rules.environment else 0.32
	r._plan()
	var move := AttackDef.make({"cast_time":WINDUP[choice] + r._extra, "cast_armor":1,
		"active_from":0.0, "active_to":0.0, "duration":float(r._beats.back()) + 0.78,
		"damage":maxi(1,m.attack.damage), "knockback":0.0, "stun":0.21, "hitstop":0.0,
		"magic":choice in [Kind.TREE,Kind.LAMP,Kind.RAFT,Kind.DRAGON], "pulse_only":true})
	# 火抗参与热浪减伤，不附加持续灼烧。铁锤、撞角和镜刃依然走物理伤害。
	if choice in [Kind.WING,Kind.TREE,Kind.LAMP,Kind.RAFT,Kind.DRAGON]:
		move.elements.append(AttackDef.Element.FIRE)
	if not r._begin(m,foe,move,r.prompt(),10.0):
		return false
	m.tactics.boss_phase = stage
	return true

func _plan() -> void:
	match kind:
		Kind.WING: _order.assign([Task.GAP,Task.GAP,Task.GAP])
		Kind.TREE: _order.assign([Task.OUT,Task.IN,Task.OUT])
		Kind.LAMP: _order.assign([Task.COVER,Task.COVER,Task.COVER])
		Kind.ANVIL: _order.assign([Task.STRIKE])
		Kind.SHELL: _order.assign([Task.LURE,Task.JUMP,Task.JUMP])
		Kind.GLASS:
			_order.append(Task.MIRROR)
			if phase == 3:
				_order.append(Task.MIRROR)
		Kind.RAFT: _order.assign([Task.DRIFT,Task.DRIFT,Task.DRIFT])
		Kind.DRAGON:
			if phase >= 2:
				_order.append(Task.GAP)
			if phase == 3:
				_order.append(Task.JUMP)
			_order.append(Task.STRIKE)
	_order.resize(mini(phase,_order.size()))
	task = _order[0]
	_beats.append(0.0)
	for i in range(1,_order.size()):
		var delay := 1.35
		match _order[i]:
			Task.COVER: delay = 1.60
			Task.MIRROR: delay = 2.38
			Task.STRIKE: delay = 2.48
			Task.DRIFT: delay = 1.68
		_beats.append(_beats.back() + delay + _extra * 0.5)

func prompt() -> String:
	match task:
		Task.GAP: return "Wings · Find the gap" if kind == Kind.DRAGON else "Fire lanes · Find the gap"
		Task.OUT: return "Growth rings · Move out"
		Task.IN: return "Growth rings · Return"
		Task.COVER: return "Pit lamp · Shelter behind ore"
		Task.STRIKE:
			if kind == Kind.DRAGON:
				return "Heart exposed · Strike now" if primed else "Heart · Wait for gold"
			return "Anvil · Strike now" if primed else "Anvil · Wait for gold"
		Task.LURE: return "Charge locked · Dodge" if locked else "Fissure · Bait the charge"
		Task.JUMP: return "Tremor · Jump"
		Task.MIRROR: return "Shattered · Next mirror" if primed else "Glass · Attack on gold"
		Task.DRIFT: return "Raft · Stay on the crust"
	return ""

func _feet() -> Vector2:
	return target.global_position - global_position

func _oval(center: Vector2, radii: Vector2) -> HitArea:
	return HitArea.ellipse(center.x,center.y,radii.x,radii.y)

func _prepare() -> void:
	focus = _feet()
	_previous = _time
	if kind in [Kind.ANVIL,Kind.DRAGON]:
		battle.hit_landed.connect(_on_strike)
	_set_beat()

## 整个脚底沿直线路径都能通过。优先朝首领方向靠近，墙边允许换向，死角原地保底。
func _reachable(a: Vector2, b: Vector2) -> bool:
	var route := target.footprint_at(global_position+a).merge(target.footprint_at(global_position+b))
	return arena.ground_rect().encloses(route) and battle.first_obstacle(route) == null and not unit.tactics._hot(global_position+b)

func _landing(from: Vector2, depth_only := false) -> Vector2:
	var sign_x := -1 if from.x > 0 else 1
	var sign_y := -1 if global_position.y + from.y > arena.ground_rect().get_center().y else 1
	var steps := [Vector2(0,109 * sign_y), Vector2(0,-109 * sign_y)]
	if not depth_only:
		steps.push_front(Vector2(194 * sign_x,0))
		steps.append(Vector2(-194 * sign_x,0))
	for shift: Vector2 in steps:
		if _reachable(from,from+shift):
			return from + shift
	return from

func _set_beat() -> void:
	task = _order[_next]
	goal = null
	decoy = null
	primed = false
	var p := _feet()
	_shapes = [_oval(focus,FIELD)]
	match task:
		Task.GAP:
			var to := _landing(p,true) if _next % 2 == 0 else Vector2(p.x,focus.y)
			if absf(to.y-p.y) > 166 or not _reachable(p,to):
				to = _landing(p,true)
			_shapes = [HitArea.rect(p.x-503,p.y-235,1006,470)]
			goal = HitArea.rect(p.x-503,to.y-47,1006,94)
		Task.OUT:
			_shapes = [_oval(focus,HEART)]
			goal = _oval(focus,FIELD)
		Task.IN:
			goal = _oval(focus,HEART)
		Task.COVER:
			var to := _landing(p)
			if _next % 2 == 1 and ((focus-p)/FIELD).length() < 0.7 and _reachable(p,focus):
				to = focus
			_shapes = [_oval(p,FIELD)]
			goal = _oval(to,Vector2(99,56))
		Task.STRIKE:
			_shapes = [_oval(Vector2.ZERO,Vector2(570,242))]
		Task.LURE:
			goal = _oval(_landing(p),Vector2(87,49))
			_shapes = [_oval(p,Vector2(168,79))]
		Task.JUMP:
			_shapes = [_oval(p,FIELD)]
		Task.MIRROR:
			_shapes = [_oval(p,FIELD)]
			var to := _landing(p)
			if _next > 0 and _reachable(p,focus) and p.distance_to(focus) > 128 and p.distance_to(focus) < 319:
				to = focus
			goal = _oval(to,Vector2(109,64))
			if phase >= 2:
				var other := 2.0 * p - to
				if not _reachable(p,other):
					other = _landing(p,true)
				if other.distance_to(to) > 140:
					decoy = _oval(other,goal.size)
		Task.DRIFT:
			_start = focus if _next == 0 else _end
			_end = _landing(_start) if _next % 2 == 0 or not _reachable(_start,focus) else focus
			goal = _oval(_start,Vector2(90,52))

func warnings() -> Array[HitArea]:
	var visible_marks := _shapes.duplicate()
	if goal != null:
		visible_marks.append(goal)
	if decoy != null:
		visible_marks.append(decoy)
	return visible_marks

func _touch(area: HitArea, radius := 0.0) -> bool:
	return area.meets_circle(Vector2.ZERO,1,_feet(),radius)

func _grounded() -> bool:
	return not target.is_airborne() and _touch(goal)

func _on_strike(source: Entity, victim: Entity, hit: Hitbox, damage: int) -> void:
	if task != Task.STRIKE or not primed or source != target or victim != unit or damage <= 0:
		return
	if hit.def.kind == AttackDef.Kind.FIELD or unit.attack_def != def or unit.is_dead() or is_queued_for_deletion():
		return
	_finish()

func _finish() -> void:
	if _perfect:
		unit._cooldown = 0.0
		_break_rite(REST,"Off balance · Counter now")
	else:
		# 前面已有失误，仍可打灭龙心避免最后一击，但不给失衡。
		unit.cancel_attack()
		unit._enter_state(Entity.State.IDLE)

func _update_goal() -> bool:
	var left := _beats[_next] - _time
	match task:
		Task.LURE:
			if not locked:
				_shapes[0].offset = _feet()
				if left <= 1.05 + _extra * 0.5:
					primed = _grounded()
					locked = true
					unit._cast_skill.display_name = prompt()
		Task.STRIKE:
			if not primed and left <= 1.53 - phase * 0.16 + _extra * 0.5:
				primed = true
				unit._cast_skill.display_name = prompt()
		Task.MIRROR:
			# 对着镜面出招即可，所有职业都能用普通攻击破镜。
			if not primed and _grounded() and target.state == Entity.State.ATTACK and target.attack_def != null \
					and target.attack_def.kind in [AttackDef.Kind.MELEE,AttackDef.Kind.SHOT]:
				primed = true
				unit._cast_skill.display_name = prompt()
				FxDB.spawn(arena,arena.to_local(goal.offset + global_position),"glint")
				if _next == _order.size() - 1:
					_finish()
					return true
		Task.DRIFT:
			var t := 1.0 + _time / def.cast_time if _next == 0 else progress()
			goal.offset = _start.lerp(_end,smoothstep(0.10,0.93,t))
			if _grounded():
				cooling += _time - _previous
	return false

func _counter() -> bool:
	var in_range := _touch(_shapes[0],target.circle_radius())
	match task:
		Task.GAP,Task.IN,Task.COVER: return _grounded()
		Task.OUT: return not in_range and _touch(goal) and not target.is_airborne()
		Task.LURE: return primed and not in_range
		Task.MIRROR: return primed
		Task.JUMP: return in_range and target.height > LIFT
		Task.DRIFT: return _grounded() and cooling >= DRIFT_TIME * (def.cast_time + _beats[_next])
	return false

func _step_rite() -> void:
	if _update_goal():
		return
	_previous = _time
	if _time < _beats[_next]:
		return
	var counter := _counter()
	_perfect = _perfect and counter
	if not counter and not (task == Task.DRIFT and _grounded()):
		_pulse(_shapes[0], LIFT if task == Task.JUMP else 900.0)
	IgnisMarks.impact(self)
	_next += 1
	if _next < _order.size():
		_set_beat()
		return
	_shapes.clear()
	goal = null
	decoy = null
	primed = false
	if _perfect:
		_finish()

func _draw() -> void:
	if not is_queued_for_deletion() and not _shapes.is_empty() and is_instance_valid(target) and is_instance_valid(unit):
		IgnisMarks.paint(self)
