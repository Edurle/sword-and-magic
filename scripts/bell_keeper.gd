class_name BellKeeper
extends MonsterRite
## 沉钟回廊。三管血依次解锁追锤、引锤破锁和终钟。转阶段只在下一次出手生效，
## 只有实锤打碎冲击范围内的箱桶与悬钟，回响与终钟不会重复触发。
## 终钟回流只助跑，腾空回到钟心可以短暂震退守钟者。
## 不锁血、不取消玩家的连击。落锤锁定后，回响和钟波都沿用同一处世界坐标。

const HAMMER := Vector2(146, 71)
const WAVE := Vector2(532, 244)
const ECHO := 0.92
const PEAL := ECHO + 1.28
const STAGGER := 3.0
const TITLES := ["", "I · Hammer · Dodge on red", "II · Lure the hammer to the lock", "III · Break the lock or jump"]
const GOLD := Color("ffc462")
const RED := Color("ff603b")
const BLUE := Color("73e9ff")

var phase := 1
var lock_point := Vector2.ZERO
var locked := false
var primed := false
var hammer_hit: Hitbox
var _lead: float
var draft: SkyCurrent
var _outside := false

static func try_begin(m: Monster, foe: Entity) -> bool:
	if m.attack == null or absf(foe.global_position.y - m.global_position.y) > 360.0:
		return false
	var old := m.tactics.boss_phase
	var stage := stage_of(m)
	if stage == old and m._clock < m.tactics.rite_ready:
		return false
	var rite := BellKeeper.new()
	rite.phase = stage
	rite._beats = [0.0]
	if stage >= 2:
		rite._beats.append(ECHO)
	if stage == 3:
		rite._beats.append(PEAL)
	# 普通留更长的换线时间，王者也保留足够的锁定后闪避时间。
	var rules := m.tactics.rules
	rite._lead = 0.86 if rules.orders else (1.0 if rules.environment else 1.24)
	var aim := 0.72 if stage == 1 else 1.52
	var move := AttackDef.make({"cast_time":aim + rite._lead, "cast_armor":1,
		"active_from":0.0, "active_to":0.0, "duration":float(rite._beats.back()) + 0.86,
		"damage":maxi(1, m.attack.damage), "knockback":0.0, "stun":0.28, "hitstop":0.0, "pulse_only":true})
	if not rite._begin(m, foe, move, TITLES[stage], 9.5):
		return false
	m.tactics.boss_phase = stage
	m.tactics.counter_hint = "Lock broken · Counter now"
	return true

func _prepare() -> void:
	_aim()
	if phase >= 2:
		lock_point = _place_lock() - global_position

## 在玩家和守钟者之间优先找一个可踩到的铜锁。沿途也得容得下玩家的脚底。
## 被墙角、摆件或陷阱包围时，回退到已经站着的位置，不挤占碰撞或寻路。
func _place_lock() -> Vector2:
	var start := target.global_position
	var side := signf(global_position.x - start.x)
	if is_zero_approx(side):
		side = 1.0
	for stride: Vector2 in [Vector2(side * 212, 0), Vector2(-side * 212, 0), Vector2(0, 114), Vector2(0, -114)]:
		var point := start + stride
		if (point - global_position).length() < 119.0 or unit.tactics._hot(point):
			continue
		var track := target.footprint_at(start).merge(target.footprint_at(point))
		if arena.ground_rect().encloses(track) and battle.first_obstacle(track) == null:
			return point
	return start

func _aim() -> void:
	var pos := target.global_position - global_position
	_shapes = [HitArea.ellipse(pos.x, pos.y, HAMMER.x, HAMMER.y)]

func warnings() -> Array[HitArea]:
	var out: Array[HitArea] = []
	if _next < _beats.size():
		out.append(_shapes[1 if _next == 2 else 0])
		if phase >= 2 and _next < 2:
			out.append(HitArea.ellipse(lock_point.x, lock_point.y, 74, 45))
	return out

func _step_rite() -> void:
	if not locked:
		_aim()
		if _time >= -_lead:
			locked = true
			primed = phase >= 2 and _covers_lock()
			unit._cast_skill.display_name = "Locked · Move away"
	if _time < _beats[_next]:
		return
	var spot := _shapes[0].offset
	match _next:
		0:
			_pulse(_shapes[0], 900)
			hammer_hit = hitboxes.back()
			_flash(spot + Vector2(0,-55), Vector2(1.13, 0.9), "fault")
			_flash(spot, Vector2(1.28,0.64), "echo")
		1:
			if primed:
				# 铜锁吸收回响。这一击不再伤人，也不再产生终钟。
				FxDB.spawn(arena, arena.to_local(global_position + lock_point), "final_hit")
				unit._cooldown = 0.0
				_break_rite(STAGGER, "Lock broken · Staggered")
				return
			_pulse(_shapes[0], 900)
			_flash(spot, Vector2(1.37,0.7), "echo")
			if phase == 3:
				_outside = not _shapes[0].meets_circle(global_position,1,target.global_position,0)
				draft = SkyCurrent.place(self,target.global_position-global_position,spot)
				_shapes.append(HitArea.ellipse(spot.x, spot.y, WAVE.x, WAVE.y))
				var skill := MonsterDef.Skill.new()
				skill.display_name = "Last toll · Return or jump"
				unit.battle.monster_skill.emit(unit, skill)
		2:
			if is_instance_valid(draft):
				draft.queue_free()
			if _outside and target.height > 44.0 and _shapes[0].meets_circle(global_position,1,target.global_position,0):
				unit.tactics.counter_hint = "Wind broken · Counter now"
				_break_rite(1.65,unit.tactics.counter_hint)
				return
			_pulse(_shapes[1], 44, _shapes[0])
			_flash(spot, Vector2(4.0,1.93), "echo")
	_next += 1

func stop() -> void:
	if is_instance_valid(draft):
		draft.queue_free()
	super()

func _covers_lock() -> bool:
	return _shapes[0].meets_circle(Vector2.ZERO, 1, lock_point, 0.0)

func prompt() -> String:
	if _next == 2:
		return "Tailwind · Leap into the eye" if _outside else "Last toll · Return or jump"
	return "Echo · Lock cracking" if primed else "Echo · Stay clear"

func notice_color() -> Color:
	return MINT if primed else MonsterTag.BOSS

func _draw() -> void:
	if is_queued_for_deletion() or _next >= _beats.size() or not is_instance_valid(target):
		return
	if _next == 2:
		_draw_wave()
		return
	var aim := _shapes[0]
	var center := aim.offset
	var captured := phase >= 2 and (primed if locked else _covers_lock())
	var color := BLUE if _next == 1 and primed else (RED if locked else GOLD)
	var progress := _time / ECHO if _next == 1 else (1.0 + _time / _lead if locked else unit.cast_progress())
	# 金色虚线跟随脚点，红色实线钉在地上。锁定后的倒计时从外沿向内收。
	draw_colored_polygon(aim.outline(Vector2.ZERO,1), Color(INK,0.47))
	var scale_in := clampf(1.0 - progress, 0.0, 1.0)
	var rim := aim.outline(Vector2.ZERO,1)
	rim.append(rim[0])
	if locked:
		_rim(aim, color, progress)
		if scale_in > 0.015:
			var inner := HitArea.ellipse(center.x,center.y,HAMMER.x * scale_in,HAMMER.y * scale_in)
			draw_colored_polygon(inner.outline(Vector2.ZERO,1), Color(color,0.34))
			_outline(inner, EDGE, 2.0)
	else:
		draw_polyline(rim, INK, 7.0, true)
		for i in range(0, rim.size() - 1, 2):
			draw_line(rim[i], rim[i + 1], GOLD, 4.0, true)
	for i in 4:
		var v := Vector2.from_angle(i * PI * 0.5)
		_arrow(center + v * HAMMER, v if locked else -v, EDGE)
	if phase >= 2:
		_draw_lock(captured)

func _draw_lock(captured: bool) -> void:
	var metal := MINT if captured else GOLD
	var dir := (lock_point - _shapes[0].offset).normalized()
	if not locked and not captured:
		draw_dashed_line(_shapes[0].offset, lock_point, INK, 8, 12)
		draw_dashed_line(_shapes[0].offset, lock_point, EDGE, 3, 12)
		_arrow(lock_point - dir * 80, dir, MINT)
	# 双层嵌铜底座和八枚铆钉。锁扣在回响前裂开，未命中的锁保持闭合。
	var ring := HitArea.ellipse(lock_point.x,lock_point.y,66,39)
	draw_colored_polygon(ring.outline(Vector2.ZERO,1),Color("392735"))
	_rim(ring,metal,0.72)
	for i in 8:
		var v := Vector2.from_angle(i * PI * 0.25)
		_gem(lock_point + v * ring.size, metal)
	var top := lock_point + Vector2(0,-6)
	draw_arc(top,16.0,PI,TAU - (0.8 if _next == 1 and captured else 0.0),24,metal,7.0,true)
	var plate := Rect2(lock_point - Vector2(24,7),Vector2(48,29))
	draw_rect(plate,metal)
	draw_rect(plate,EDGE,false,2.0)
	draw_circle(lock_point + Vector2(0,3),6.0,INK)
	draw_line(lock_point + Vector2(0,3),lock_point + Vector2(0,16),INK,6)

func _draw_wave() -> void:
	var progress := clampf((_time - ECHO) / (PEAL - ECHO), 0.0, 1.0)
	var wave := _shapes[1]
	var safe := _shapes[0]
	var outer := wave.outline(Vector2.ZERO,1)
	var inner := safe.outline(Vector2.ZERO,1)
	for i in outer.size():
		var j := (i + 1) % outer.size()
		draw_colored_polygon(PackedVector2Array([outer[i],outer[j],inner[j],inner[i]]), Color(INK,0.46))
		if progress > 0.01:
			draw_colored_polygon(PackedVector2Array([inner[i],inner[j],inner[j].lerp(outer[j],progress),inner[i].lerp(outer[i],progress)]),Color(RED,0.43))
	draw_colored_polygon(inner, Color(MINT,0.26))
	_rim(wave, RED, progress)
	_rim(safe, MINT, 0.8)
	for i in 8:
		var v := Vector2.from_angle(i * PI * 0.25)
		_arrow(safe.offset + v * (HAMMER + Vector2(30,29)), -v, MINT)
