class_name MonsterSquad
extends RefCounted
## 勇士以上的局部配合。每次直射只分配一个接应者。没有全局名单，失去同伴立即脱离。
## 施救使用实体原有的读条、中断和回血结算。盾挡一发，夹击只在实际走到标出的脚点后才出手。

const CAST := 1.1
const COVER := 1.15
const SIDE := 114.0
const APPROACH := 0.48
const PAUSE := 0.34

var unit: Monster
var claimed := false
var rescued := false
var chant: AttackDef
var patient: Monster
var partner: Monster
var _until := 0.0
var _wait_end := -INF
var _rest := 0.0
var _face := 1
var _mark := Vector2.ZERO
var _blow: AttackDef
var _shatter := 0.0
var _swing: AttackDef
var _lead := 0.0

## 封路先预告落脚点，走到预定位置后切换到真实出招时钟。中断或第一拍放出立即撤下。
func flank() -> AttackDef:
	if engaged() and _blow != null:
		return _blow
	if _swing != null and unit.attack_def == _swing and unit._next_segment == 0:
		return _swing
	return null

func flank_origin() -> Vector2:
	return _mark if engaged() else unit.global_position

func flank_left() -> float:
	if engaged() and _blow != null:
		return maxf(0.0,_until-unit._clock) + _blow.active_from
	return maxf(0.0,_swing.active_from-unit.attack_time) if _swing != null else 0.0


func _init(m: Monster) -> void:
	unit = m

func engaged() -> bool:
	return _until > 0.0

func _friend(m: Monster) -> bool:
	return unit.tactics._active(m) and m != unit and m.tactics.squad != null and m.rank != Monster.Rank.BOSS and m.tactics._visible()

func _can_help() -> bool:
	var ai := unit.tactics
	return unit._clock >= _rest and unit.battle != null and unit.rank != Monster.Rank.BOSS and ai.ready() and ai._rush_dir == 0.0 and not unit.is_confused() and not unit.is_airborne() and not unit.is_rooted()

func _reachable(m: Monster) -> bool:
	return _friend(m) and not m.tactics.squad.rescued and ((m.global_position - unit.global_position) / Vector2(465, 164)).length_squared() <= 1.0

## 只有最危急的那一个得到治疗。同场一次只读一条，打断不消耗伤者的获救次数。
func try_rescue() -> bool:
	if unit.def == null or unit.def.squad != "medic" or unit._cooldown > 0.0 or not _can_help():
		return false
	var pick: Monster
	var lowest := 0.4
	for e in unit.battle.entities:
		var m := e as Monster
		if not _friend(m):
			continue
		if m.tactics.squad.chant != null and m.attack_def == m.tactics.squad.chant:
			return false
		var hp := float(m.hp) / m.max_hp
		if hp <= lowest and _reachable(m):
			pick = m
			lowest = hp
	if pick == null:
		return false
	var move := AttackDef.make({"kind": AttackDef.Kind.BUFF, "heal": 20.0, "cast_time": CAST, "cast_armor": 0, "active_from": 0.0})
	if not unit.start_attack(move):
		return false
	patient = pick
	chant = move
	if pick.tag != null:
		pick.tag.poke()
	if unit.tag != null:
		unit.tag.poke()
	_rest = unit._clock + 10.0
	unit._cooldown = unit.attack_cooldown * float(unit.tactics.rules.recovery)
	unit.facing = 1 if pick.global_position.x > unit.global_position.x else -1
	unit.queue_redraw()
	return true

func rescue_targets() -> Array[Monster]:
	var targets: Array[Monster] = []
	if is_instance_valid(patient) and _reachable(patient) and unit.tactics._active(unit) and not unit.is_confused() and unit.tactics._visible():
		targets.append(patient)
	return targets

## 只接直射玩家的普通单发。引爆桶、扇射和折返弹已经有自己的预警。
func join_shot(foe: Entity) -> bool:
	if unit.def == null or (unit.def.squad != "guard" and not unit.def.ram) or not _can_help() or not unit.walks():
		return false
	if unit._cooldown > 0.0 or unit.tactics._hot(unit.global_position):
		return false
	var wait := false
	for e in unit.battle.entities:
		var m := e as Monster
		if m == null or m.keep_distance <= 0.0 or not _friend(m) or m.is_confused():
			continue
		var ai := m.tactics
		# 射手有时排在前排后面更新。给它一个短暂起手机会，未出招则继续自己的动作。
		if m.state in [Entity.State.IDLE, Entity.State.MOVE] and m._cooldown <= 0 and ai._first <= 0.23 and not is_instance_valid(ai._commander):
			var gap := unit.global_position - m.global_position
			if gap.x * (foe.global_position.x - unit.global_position.x) > 0 and absf(gap.x) < 500 and absf(gap.y) < 155 and m._any_move_reaches(foe):
				wait = true
			continue
		if ai.squad.claimed or ai._target != foe or not ai._aiming() or ai.shot != null or ai._aim.spread > 0.0 or ai._aim.returning:
			continue
		var behind := unit.global_position - m.global_position
		var front := foe.global_position - unit.global_position
		if behind.x * m.facing < 55 or behind.x * m.facing > 500 or front.x * m.facing < 92 or absf(behind.y) > 155:
			continue
		if unit.def.squad == "guard":
			if absf(behind.y) > 69 or absf(front.y) > 94:
				continue
			_until = unit._clock + COVER
		elif not _plan_side(m, foe):
			continue
		partner = m
		_face = m.facing
		ai.squad.claimed = true
		_rest = unit._clock + 5.0
		unit.queue_redraw()
		return true
	if wait and unit._clock >= _wait_end + 2.0:
		_wait_end = unit._clock + 0.25
	return wait and unit._clock < _wait_end

## 在射线旁选一条可走、可落脚的路。用原普攻的范围画出预告，锁定后不追着玩家拐弯。
func _plan_side(m: Monster, foe: Entity) -> bool:
	if unit.attack == null or unit.attack.kind != AttackDef.Kind.MELEE or not unit.attack.segments.is_empty():
		return false
	var attack := unit._timed(unit.attack)
	var span := attack.ground_area().x_span(1)
	var side := 1.0 if unit.global_position.y >= m.global_position.y else -1.0
	var x := foe.global_position.x - m.facing * lerpf(span.x, span.y, 0.62)
	var ai := unit.tactics
	var eta := maxf(PAUSE + APPROACH + attack.active_from, m.tactics._impact - m._clock + float(ai.rules.gap) + 0.09)
	if eta > 1.85 or not ai._space(foe, eta, true):
		return false
	for y: float in [side, -side]:
		var spot := Vector2(x, m.global_position.y + y * SIDE)
		if unit.global_position.distance_to(spot) > 307 or absf(spot.x - unit._clamp_x(spot.x, spot.y)) > 1.0:
			continue
		var clear := true
		for step in range(1, 7):
			if not ai._free(unit.global_position.lerp(spot, step / 6.0)):
				clear = false
				break
		if not clear:
			continue
		_mark = spot
		_blow = attack.copy_all()
		_blow.lunge = 0.0
		_lead = eta
		_until = unit._clock + eta - attack.active_from
		ai._impact = unit._clock + eta
		return true
	return false

func _valid_pair() -> bool:
	var ai := unit.tactics
	if not is_instance_valid(partner) or not _friend(partner) or partner.is_disabled() or partner.is_confused() or not ai._active(unit) or unit.is_disabled() or unit.is_rooted() or unit.is_airborne() or unit.is_confused():
		return false
	var foe := ai._target
	if not is_instance_valid(foe) or foe.is_dead() or foe.arena != unit.arena or foe.input_locked or not ai._visible():
		return false
	if _blow != null:
		return not ai._hot(_mark)
	var gap := unit.global_position - partner.global_position
	return gap.x * _face > 0 and gap.x * _face < 530 and absf(gap.y) <= 90 and (foe.global_position.x - unit.global_position.x) * _face > 0

func _leave() -> void:
	partner = null
	_until = 0.0
	_blow = null
	unit.tactics._impact = -INF
	unit.queue_redraw()

func tick(disrupted: bool) -> void:
	if chant != null:
		if unit.attack_def != chant:
			chant = null
			patient = null
		elif unit.is_casting() and (disrupted or not is_instance_valid(patient) or not _reachable(patient) or not unit.tactics._visible()):
			unit._break_cast()
			unit.cancel_attack()
			if unit.state == Entity.State.ATTACK:
				unit._enter_state(Entity.State.IDLE)
			chant = null
			patient = null
		unit.queue_redraw()
	if engaged():
		if disrupted or not _valid_pair():
			_leave()
			# 玩家绕背或打断射手，前排收势，不能在同一帧反向起手。
			if not disrupted:
				unit.tactics._recover = maxf(unit.tactics._recover, unit._clock + 0.55)
		unit.queue_redraw()
	if _swing != null and (unit.attack_def != _swing or unit._next_segment > 0):
		_swing = null
		unit.queue_redraw()
	if _shatter > 0.0:
		if unit._clock >= _shatter:
			_shatter = 0.0
		unit.queue_redraw()

func advance(foe: Entity, delta: float) -> bool:
	var ai := unit.tactics
	var left := _until - unit._clock
	if left > 0.0:
		var velocity := Vector2.ZERO
		if _blow != null and left <= APPROACH:
			velocity = ((_mark - unit.global_position) / maxf(left, delta)).limit_length(690.0)
		return ai._walk(velocity, _face)
	var blow := _blow
	_leave()
	ai._walk(Vector2.ZERO, _face)
	if blow == null:
		return true
	if unit.global_position.distance_to(_mark) > 6.0 or not ai.permit(foe, blow) or not unit.start_attack(blow):
		ai._recover = unit._clock + 0.55
		return true
	_swing = blow
	ai.committed(foe, blow)
	unit._cooldown = unit.attack_cooldown * float(ai.rules.recovery) + blow.duration
	return true

## 正面且真的碰到举盾者才挡。绕后、地面攻击、近战和两点以上破韧弹按原路径结算。
static func blocked(h: Hitbox, arena: Arena, entities: Array[Entity]) -> bool:
	if h.def.poise >= 2:
		return false
	for e in entities:
		var m := e as Monster
		if m == null or m.arena != arena or m.tactics == null or m.tactics.squad == null:
			continue
		var guard := m.tactics.squad
		if not guard.engaged() or guard._blow != null or h.carrier.facing == guard._face or h.victims.has(m):
			continue
		if h.reaches(m) and guard._valid_pair():
			guard._shatter = m._clock + 0.28
			guard._leave()
			m.tactics._recover = m._clock + 0.42
			return true
	return false

## 在脚底画实际封锁区，在单位身前画盾，救援用带十字的薄荷色连线。
func draw() -> void:
	if engaged() and is_instance_valid(partner):
		if _blow != null:
			_draw_lane(_blow)
		else:
			_draw_guard()
	elif flank() != null:
		_draw_lane(_swing)
	elif _shatter > 0.0:
		_draw_guard()

func _draw_guard() -> void:
	var at := Vector2(_face * (unit.circle_radius() + 37), -90)
	var ink := Color("182646")
	var edge := Color("85faff")
	unit.draw_set_transform(at, 0, Vector2(_face, 1))
	if _shatter > 0.0:
		for i in 6:
			var v := Vector2.from_angle(i * TAU / 6)
			unit.draw_line(v * 24, v * 45, edge, 5, true)
		unit.draw_set_transform(Vector2.ZERO)
		return
	var rim := PackedVector2Array([Vector2(-28,-39),Vector2(0,-52),Vector2(28,-39),Vector2(23,9),Vector2(0,40),Vector2(-23,9),Vector2(-28,-39)])
	unit.draw_colored_polygon(rim,Color("114477cc"))
	unit.draw_polyline(rim, ink, 9.0, true)
	unit.draw_polyline(rim, edge, 4.0, true)
	unit.draw_colored_polygon(PackedVector2Array([Vector2(0,-34),Vector2(12,-8),Vector2(0,18),Vector2(-12,-8)]), Color("ecffff"))
	unit.draw_arc(Vector2(-73,-7), 123, -0.64, 0.64, 32, ink, 9, true)
	unit.draw_arc(Vector2(-73,-7), 123, -0.64, 0.64, 32, edge, 4, true)
	unit.draw_set_transform(Vector2.ZERO)
	var back := partner.global_position - unit.global_position + Vector2(0,-8)
	unit.draw_dashed_line(Vector2.ZERO, back, ink, 6.0, 13)
	unit.draw_dashed_line(Vector2.ZERO, back, edge, 2.5, 13)

func _draw_lane(move: AttackDef) -> void:
	var foot := flank_origin() - unit.global_position
	var shape := move.ground_area().outline(foot, _face)
	var gold := AttackTell.tint(AttackTell.kind(move))
	unit.draw_colored_polygon(shape,Color(gold,0.28))
	shape.append(shape[0])
	var ink := Color("4a1822")
	for width: float in [8.0, 3.0]:
		var color := ink if width > 3 else gold
		unit.draw_polyline(shape, color, width, true)
		if foot.length_squared() > 1.0:
			unit.draw_dashed_line(Vector2.ZERO, foot, color, width, 14)
		for x in [0.36,0.62]:
			var at := foot + Vector2(_face * move.ground_area().x_span(1).y * x, 0)
			unit.draw_polyline(PackedVector2Array([at + Vector2(-17 * _face,-13),at,at + Vector2(-17 * _face,13)]),color,width,true)

## 绘在名牌上层，避免十字被立绘和前景怪物盖住。两端分别朝向同伴。
func draw_heal(tag: MonsterTag) -> void:
	if chant == null or not unit.is_casting() or not is_instance_valid(patient) or patient.tag == null:
		return
	var offset := patient.tag.global_position - tag.global_position
	var side := 1.0 if offset.x > 0.0 else -1.0
	var src := Vector2(side * 73, 47)
	var dst := offset - Vector2(side * 58, -49)
	tag.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE / tag.scale)
	var ink := Color("103134")
	var edge := Color("74ffce")
	var fill := unit.cast_progress()
	tag.draw_line(src,dst,ink,9,true)
	tag.draw_line(src,dst,Color("309277"),5,true)
	tag.draw_line(src,src.lerp(dst,fill),edge,5,true)
	for at: Vector2 in [src,dst]:
		tag.draw_circle(at,25,ink)
		tag.draw_circle(at,22,Color("38a780"),false,3,true)
		tag.draw_arc(at,22,-PI * 0.5,-PI * 0.5 + TAU * fill,40,edge,4,true)
		tag.draw_line(at-Vector2(0,12), at+Vector2(0,12), edge,7,true)
		tag.draw_line(at-Vector2(12,0), at+Vector2(12,0), edge,7,true)
	tag.draw_set_transform(Vector2.ZERO)
