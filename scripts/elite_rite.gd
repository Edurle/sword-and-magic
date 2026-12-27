class_name EliteRite
extends MonsterRite
## 区域精英的蓄力、预警与实击共用怪物的攻击时钟。每个落点只结算一拍，整招共用命中记录。
## 只在真实精英房的冒险及更高难度启用。位置用世界坐标锁定，图形与判定都从同一份 HitArea 读取。

enum Pattern { HUNT, SPLIT, HALO, TETHER }
const PROFILES := {
	"thorn": [Pattern.HUNT, "Thorn Hunt · Keep moving", "briar"],
	"storm": [Pattern.HUNT, "Storm Hunt · Keep moving", "storm"],
	"kiln": [Pattern.SPLIT, "Kiln Split · Cross back", "flare"],
	"sand": [Pattern.SPLIT, "Sand Split · Cross back", "earthfall"],
	"chime": [Pattern.HALO, "Hollow Chime · Step inside", "echo"],
	"rime": [Pattern.HALO, "Rime Halo · Step inside", "glacier"],
	"soul": [Pattern.TETHER, "Soul Tether · Break away", "gloam"],
}
const WINDUP := [1.12, 1.18, 1.48, 1.6]
const INTERVAL := [0.42, 0.94, 0.0, 0.0]
const BEATS := [3, 2, 1, 1]
const INNER := Vector2(154, 82)
const OUTER := Vector2(493, 213)
const CHAIN := Vector2(398, 164)
const BAND := 68.0
const STAGGER := 1.45
const RECYCLE := 9.0

var pattern: Pattern
var _last := -INF
var _last_shapes: Array[HitArea] = []

static func profile(region: String, species: String) -> String:
	if region == "sylvana":
		match species:
			"canopy_ape", "marsh_croc": return "sand"
			"root_guard", "scythe_mantis": return "chime"
			"lake_wraith": return "soul"
			_: return "thorn"
	return {"ignis":"kiln", "strum":"storm", "nordheim":"rime", "zephyr":"chime", "absus":"soul", "terra":"sand"}.get(region, "")

static func begin(m: Monster, foe: Entity, key: String) -> bool:
	var info: Array = PROFILES[key]
	var mode: int = info[0]
	var gap := foe.global_position - m.global_position
	if mode == Pattern.HALO and ((gap / OUTER).length_squared() > 1.0 or (gap / INNER).length_squared() <= 1.0):
		return false
	if mode == Pattern.TETHER and (gap / CHAIN).length() > 0.8:
		return false
	if absf(gap.x) > 870.0 or absf(gap.y) > 295.0:
		return false
	for h in m.battle.hazards:
		if h is EliteRite and h.arena == m.arena and not h.is_queued_for_deletion():
			return false
	if m.attack == null and m.skills.is_empty():
		return false
	var base := m.attack if m.attack != null else m.skills[0]
	var armored := mode in [Pattern.SPLIT, Pattern.HALO]
	# 这个动作只管施法与收招，空的近战窗口不会额外打出一拳。落点使用已经按房间缩放的攻击力。
	var move := AttackDef.make({"cast_time":WINDUP[mode], "cast_armor":1 if armored else 0,
		"active_from":0.0, "active_to":0.0, "duration":(BEATS[mode] - 1) * INTERVAL[mode] + 0.64,
		"damage":maxi(1,base.damage), "knockback":0.0, "stun":0.16, "hitstop":0.0, "pulse_only":true,
		"magic":mode == Pattern.TETHER or mode == Pattern.HUNT})
	var rite := EliteRite.new()
	rite.pattern = mode
	rite._effect = info[2]
	for i in BEATS[mode]:
		rite._beats.append(i * INTERVAL[mode])
	return rite._begin(m, foe, move, info[1], RECYCLE)

func _prepare() -> void:
	var p := target.global_position - global_position
	match pattern:
		Pattern.HUNT:
			_sample()
		Pattern.SPLIT:
			# 先打正中，第一次落地后才预告两翼。中间留出角色受击圆两边的余量。
			var floor_box := arena.ground_rect()
			floor_box.position -= global_position
			for lane: Rect2 in [Rect2(p.x - 348, p.y - BAND, 696, BAND * 2),
					Rect2(p.x - 348, p.y - BAND - 133, 696, 133), Rect2(p.x - 348, p.y + BAND, 696, 133)]:
				var rect := lane.intersection(floor_box)
				if rect.has_area():
					_shapes.append(HitArea.rect(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
		Pattern.HALO:
			_shapes.append(HitArea.ellipse(0, 0, OUTER.x, OUTER.y))
		Pattern.TETHER:
			_shapes.append(HitArea.ellipse(0, 0, CHAIN.x, CHAIN.y))
			battle.hit_landed.connect(_on_hit)

func _sample() -> void:
	var p := target.global_position - global_position
	_shapes.append(HitArea.ellipse(p.x, p.y, 112, 52))

func warnings() -> Array[HitArea]:
	var result: Array[HitArea] = []
	if _next >= BEATS[pattern]:
		return result
	if pattern == Pattern.SPLIT:
		return _shapes.slice(1) if _next == 1 else _shapes.slice(0,1)
	return _shapes.slice(_next)

func _step_rite() -> void:
	var gap := target.global_position - global_position
	if pattern == Pattern.TETHER and (gap / CHAIN).length_squared() > 1.0:
		_break_rite(STAGGER)
		return
	if pattern == Pattern.HUNT and _shapes.size() < BEATS[pattern] and _time + def.cast_time >= INTERVAL[pattern] * _shapes.size():
		_sample()
	if _time < _beats[_next]:
		return
	if pattern == Pattern.HALO and (gap / INNER).length_squared() <= 1.0:
		_break_rite(STAGGER)
		return
	_last_shapes = warnings() if pattern == Pattern.SPLIT else _shapes.slice(_next,_next + 1)
	_last = _time
	for shape in _last_shapes:
		_strike(shape)
	_next += 1

func _strike(shape: HitArea) -> void:
	var safe := HitArea.ellipse(0, 0, INNER.x, INNER.y) if pattern == Pattern.HALO else null
	_pulse(shape, 42 if pattern == Pattern.SPLIT else 900, safe, pattern == Pattern.TETHER)
	var rect := shape.world_rect(Vector2.ZERO, 1)
	var center := rect.get_center()
	match pattern:
		Pattern.SPLIT:
			var width := rect.size.x / 696.0
			var shift := -1.0 if center.y < _shapes[0].offset.y else 1.0
			_flash(center + Vector2(0,-38),Vector2(1.46 * width,0.68),"sear" if _effect == "flare" else "fault")
			_flash(center + Vector2(-210 * width,-46),Vector2(0.81 * width,0.56))
			_flash(center + Vector2(221 * width,-30),Vector2(0.69 * width,0.42),_effect,int(-shift))
		Pattern.HALO:
			_flash(center,Vector2(3.12,1.48))
		Pattern.TETHER:
			_flash(target.global_position - global_position - Vector2(0,89),Vector2(1.52,1.52))
		_:
			_flash(center - Vector2(0,55),Vector2(1.0,0.86))

func _on_hit(source: Entity, victim: Entity, hit: Hitbox, damage: int) -> void:
	if source == unit and hit.carrier == self and victim == target and damage > 0 and not unit.is_dead():
		var gained := unit.restore_hp(mini(damage, maxi(1, roundi(unit.max_hp * 0.06))))
		if gained > 0:
			battle.entity_healed.emit(unit, gained, unit)

func _draw() -> void:
	if is_queued_for_deletion() or not is_instance_valid(unit) or not is_instance_valid(target):
		return
	var hot := Color("ff6945")
	if _effect in ["storm", "glacier"]:
		hot = Color("84bcff")
	elif pattern == Pattern.TETHER:
		hot = Color("df88ff")
	if _time - _last < 0.26:
		var fade := 1.0 - (_time - _last) / 0.26
		for area in _last_shapes:
			_outline(area, Color(EDGE,fade), 8.0 * fade + 1.0)
	# 同一点连锁时优先显示最近一拍，不让后一个倒计时盖住先到的伤害。
	var pending := warnings()
	pending.reverse()
	for area in pending:
		var idx := _shapes.find(area) if pattern == Pattern.HUNT else _next
		if pattern == Pattern.HUNT and _overlaps_earlier(idx):
			continue
		var time_left: float = INTERVAL[pattern] * idx - _time
		var total: float = INTERVAL[pattern] if pattern == Pattern.SPLIT and _next == 1 else def.cast_time
		var progress := clampf(1.0 - time_left / total,0.0,1.0)
		if pattern == Pattern.HALO:
			_halo(area, hot, progress)
		elif pattern == Pattern.TETHER:
			_chain(area, hot, progress)
		else:
			var box := area.world_rect(Vector2.ZERO,1)
			var center := box.get_center()
			var points := area.outline(Vector2.ZERO,1)
			draw_colored_polygon(points, Color(INK,0.45))
			for j in points.size():
				points[j] = center.lerp(points[j],progress)
			if progress > 0.02:
				draw_colored_polygon(points,Color(hot,0.39))
			_rim(area, hot, progress)
			if pattern == Pattern.HUNT:
				for j in 4:
					var v := Vector2.from_angle(j * PI * 0.5)
					var at := center + v * area.size
					_arrow(at,-v,EDGE)
				for n in idx + 1:
					_gem(center + Vector2((n - idx * 0.5) * 19,0),EDGE)
			else:
				var dir := 1.0 if _next == 0 else -signf(center.y - _shapes[0].world_rect(Vector2.ZERO,1).get_center().y)
				for n in range(-2,3):
					var x := n * box.size.x * 0.18
					var dy := minf(35, box.size.y * 0.4)
					_arrow(center + Vector2(x, dy * dir),Vector2(0,dir),EDGE)
					if _next == 0:
						_arrow(center + Vector2(x,-dy),Vector2.UP,EDGE)

func _overlaps_earlier(idx: int) -> bool:
	for i in range(_next,idx):
		if _shapes[idx].offset.distance_squared_to(_shapes[i].offset) < 4.0:
			return true
	return false

func _halo(area: HitArea, hot: Color, progress: float) -> void:
	var core := HitArea.ellipse(0,0,INNER.x,INNER.y)
	var out := area.outline(Vector2.ZERO,1)
	var inside := core.outline(Vector2.ZERO,1)
	for i in out.size():
		var j := (i + 1) % out.size()
		draw_colored_polygon(PackedVector2Array([out[i],out[j],inside[j],inside[i]]),Color(INK,0.44))
		if progress > 0.01:
			draw_colored_polygon(PackedVector2Array([out[i],out[j],out[j].lerp(inside[j],progress),out[i].lerp(inside[i],progress)]),Color(hot,0.36))
	draw_colored_polygon(inside,Color(MINT,0.18))
	_rim(area,hot,progress)
	_rim(core,MINT,0.16)
	for i in 8:
		var v := Vector2.from_angle(i * TAU / 8)
		_arrow(v * (INNER + Vector2(35,25)), -v,MINT)
		_gem(v * OUTER,EDGE)

func _chain(area: HitArea, hot: Color, progress: float) -> void:
	_rim(area,hot,progress)
	var end := target.global_position - global_position
	var dir := end.normalized()
	for i in 8:
		var v := Vector2.from_angle(i * TAU / 8)
		_arrow(v * CHAIN, v, MINT)
	draw_line(Vector2.ZERO,end,INK,13,true)
	draw_line(Vector2.ZERO,end,hot,7,true)
	draw_line(Vector2.ZERO,end * progress,EDGE,5,true)
	for i in range(1, int(end.length() / 26.0)):
		var at := dir * i * 26.0
		_gem(at,EDGE if at.length() < end.length() * progress else hot)
	var mark := HitArea.ellipse(end.x,end.y,65,29)
	_rim(mark,hot,progress)
	var line := (end / CHAIN).normalized() * CHAIN
	if end.length() > 2:
		draw_dashed_line(end,line,INK,7,12)
		draw_dashed_line(end,line,MINT,3,12)
