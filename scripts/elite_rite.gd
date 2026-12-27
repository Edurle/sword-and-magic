class_name EliteRite
extends Hazard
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
var unit: Monster
var target: Entity
var _effect: String
var _next := 0
var _shapes: Array[HitArea] = []
var _victims := {}
var _time := 0.0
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
	for i in BEATS[mode]:
		if not m.tactics._space(foe, WINDUP[mode] + i * INTERVAL[mode]):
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
	if not m.start_attack(move):
		return false
	var rite := EliteRite.new()
	rite.unit = m
	rite.target = foe
	rite.pattern = mode
	rite._effect = info[2]
	m.facing = 1 if gap.x > 0 else -1
	rite._enter(m.arena, m.arena, m, move)
	rite.facing = 1
	rite._prepare()
	m.tactics.rite = rite
	m.tactics.rite_ready = m._clock + RECYCLE
	m.tactics._impact = m._clock + move.cast_time
	m.tactics._release = m.tactics._impact
	m._cooldown = m.attack_cooldown * float(m.tactics.rules.recovery)
	m._cast_move = move
	m._cast_skill = MonsterDef.Skill.new()
	m._cast_skill.attack = move
	m._cast_skill.display_name = info[1]
	m.battle.monster_skill.emit(m, m._cast_skill)
	return true

func _prepare() -> void:
	_time = -def.cast_time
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

## 给同时出手的队友留出每拍的间隔。顿帧不使后半招比地面预警先一步落下。
func conflicts(delay: float, separation: float) -> bool:
	for i in range(_next, BEATS[pattern]):
		if absf(delay - (i * INTERVAL[pattern] - _time)) < separation:
			return true
	return false

func warnings() -> Array[HitArea]:
	var result: Array[HitArea] = []
	if _next >= BEATS[pattern]:
		return result
	if pattern == Pattern.SPLIT:
		return _shapes.slice(1) if _next == 1 else _shapes.slice(0,1)
	return _shapes.slice(_next)

## 与 Entity._tick_attack 同帧推进，施法者失去行动能力、换房或死亡时由 cancel_attack 立即撤掉。
func advance() -> void:
	if unit.attack_def != def or not unit.tactics._active(unit) or not is_instance_valid(target) or target.is_dead() or target.arena != arena or unit.arena != arena or target.input_locked:
		if unit.attack_def == def and unit.state == Entity.State.ATTACK:
			unit.cancel_attack()
			unit._enter_state(Entity.State.IDLE)
		else:
			stop()
		return
	_time = unit.attack_time - unit.cast_left()
	queue_redraw()
	if _next >= BEATS[pattern]:
		return
	var gap := target.global_position - global_position
	if pattern == Pattern.TETHER and (gap / CHAIN).length_squared() > 1.0:
		_break_rite()
		return
	if pattern == Pattern.HUNT and _shapes.size() < BEATS[pattern] and _time + def.cast_time >= INTERVAL[pattern] * _shapes.size():
		_sample()
	if _time < _next * INTERVAL[pattern]:
		return
	if pattern == Pattern.HALO and (gap / INNER).length_squared() <= 1.0:
		_break_rite()
		return
	_last_shapes = warnings() if pattern == Pattern.SPLIT else _shapes.slice(_next,_next + 1)
	_last = _time
	for shape in _last_shapes:
		_strike(shape)
	_next += 1

func _strike(shape: HitArea) -> void:
	var strike := def.copy_all()
	var rect := shape.world_rect(Vector2.ZERO, 1)
	strike.area = shape
	strike.box = Rect2(rect.position.x, 0, rect.size.x, 42 if pattern == Pattern.SPLIT else 900)
	var hit := Hitbox.new(unit, strike, self)
	hit.once = true
	hit.victims = _victims
	for e in battle.entities:
		if e.arena != arena or e.team == unit.team:
			continue
		if pattern == Pattern.TETHER and e != target:
			hit.victims[e] = true
		if pattern == Pattern.HALO and ((e.global_position - global_position) / INNER).length_squared() <= 1.0:
			hit.victims[e] = true
	hitboxes.append(hit)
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

func _flash(at: Vector2, size: Vector2, effect := "", dir := 1) -> void:
	var fx := FxDB.effect(_effect if effect.is_empty() else effect).duplicate()
	if not fx.is_empty():
		fx.offset = Vector2.ZERO
		fx.scale = size
		ArtFx.spawn(self, at, fx, dir)

func _on_hit(source: Entity, victim: Entity, hit: Hitbox, damage: int) -> void:
	if source == unit and hit.carrier == self and victim == target and damage > 0 and not unit.is_dead():
		var gained := unit.restore_hp(mini(damage, maxi(1, roundi(unit.max_hp * 0.06))))
		if gained > 0:
			battle.entity_healed.emit(unit, gained, unit)

func _break_rite() -> void:
	unit._break_cast()
	unit.cancel_attack()
	unit.velocity = Vector2.ZERO
	unit.hurt_timer = STAGGER
	unit._enter_state(Entity.State.HURT)
	unit.tactics._broken_until = unit._clock + STAGGER
	unit.tactics._recover = unit.tactics._broken_until
	var label := MonsterDef.Skill.new()
	label.display_name = "Reeling"
	battle.monster_skill.emit(unit, label)
	FxDB.spawn(unit.get_parent(), unit.position - Vector2(0,105), "final_hit")

func stop() -> void:
	if unit.tactics != null and unit.tactics.rite == self:
		unit.tactics.rite = null
		unit.tactics._impact = -INF
	vanish()

## 轮廓分别表示伤害、可破招的位置和倒计时。钟环中间的留白按脚点判定。
const INK := Color("391728")
const EDGE := Color("ffe8a4")
const MINT := Color("75ffe2")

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

func _outline(area: HitArea, color: Color, width: float) -> void:
	var pts := area.outline(Vector2.ZERO,1)
	pts.append(pts[0])
	draw_polyline(pts,color,width,true)

func _rim(area: HitArea, color: Color, progress: float) -> void:
	_outline(area,INK,9.0)
	_outline(area,color,5.0)
	_outline(area,Color(EDGE,0.25 + 0.75 * progress),1.8)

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

func _arrow(at: Vector2, dir: Vector2, col: Color) -> void:
	var d := dir * 13.0
	var side := d.orthogonal()
	var points := PackedVector2Array([at - d + side,at,at - d - side])
	draw_polyline(points,INK,9,true)
	draw_polyline(points,col,4,true)

func _gem(at: Vector2, col: Color) -> void:
	var points := PackedVector2Array([at + Vector2(0,-10),at + Vector2(7,0),at + Vector2(0,10),at - Vector2(7,0)])
	draw_colored_polygon(points,col)
	points.append(points[0])
	draw_polyline(points,INK,3,true)
