class_name MonsterRite
extends Hazard
## 多段地面招式共用怪物的攻击时钟、队友错峰和受击记录。落点相对起手位置，朝向固定向右。
## 成功起手后才挂在场地上，怪物取消动作时同步摘除。具体的预警和每一拍的效果由子类决定。

var unit: Monster
var target: Entity
var _effect: String
var _next := 0
var _shapes: Array[HitArea] = []
var _victims := {}
var _time := 0.0
var _beats: Array[float] = []

## 只有首领使用。保持已进入过的最低血量阶段，连续爆发可以跳过一整管血。
static func stage_of(m: Monster) -> int:
	var bar := 1
	if 3 * m.hp <= m.max_hp:
		bar = 3
	elif 3 * m.hp <= 2 * m.max_hp:
		bar = 2
	return maxi(m.tactics.boss_phase, bar)

func _begin(m: Monster, foe: Entity, move: AttackDef, title: String, cooldown: float) -> bool:
	# 同伴占用出手时段时，招式还没入树。等本帧调用退栈后再销毁自己。
	for beat in _beats:
		if not m.tactics._space(foe, move.cast_time + beat):
			queue_free()
			return false
	if not m.start_attack(move):
		queue_free()
		return false
	unit = m
	target = foe
	m.facing = 1 if foe.global_position.x > m.global_position.x else -1
	_enter(m.arena, m.arena, m, move)
	facing = 1
	_time = -move.cast_time
	_prepare()
	m.tactics.rite = self
	m.tactics.rite_ready = m._clock + cooldown
	m.tactics._impact = m._clock + move.cast_time
	m.tactics._release = m.tactics._impact
	m._cooldown = m.attack_cooldown * float(m.tactics.rules.recovery)
	m._cast_move = move
	m._cast_skill = MonsterDef.Skill.new()
	m._cast_skill.attack = move
	m._cast_skill.display_name = title
	m.battle.monster_skill.emit(m, m._cast_skill)
	return true

func _prepare() -> void:
	pass

func warnings() -> Array[HitArea]:
	return []

## 给同时出手的队友留出每拍的间隔。顿帧不使后半招比地面预警先一步落下。
func conflicts(delay: float, separation: float) -> bool:
	for i in range(_next, _beats.size()):
		if absf(delay - (_beats[i] - _time)) < separation:
			return true
	return false

## 与 Entity._tick_attack 同帧推进，施法者失去行动能力、换房或死亡时由 cancel_attack 立即撤掉。
func advance() -> void:
	if unit.attack_def != def or not unit.tactics._active(unit) or not is_instance_valid(target) or target.is_dead() or target.arena != arena or unit.arena != arena or target.input_locked:
		if unit.attack_def == def and unit.state == Entity.State.ATTACK:
			unit.cancel_attack()
			unit._enter_state(Entity.State.IDLE)
		else:
			stop()
		return
	var elapsed := unit.attack_time - unit.cast_left()
	if elapsed == _time:   # 顿帧也要暂停追踪脚点
		return
	_time = elapsed
	queue_redraw()
	if _next < _beats.size():
		_step_rite()

func following() -> bool:
	return _next > 0 and _next < _beats.size()

func progress() -> float:
	if _next == 0:
		return unit.cast_progress()
	if _next >= _beats.size():
		return 1.0
	return clampf(inverse_lerp(_beats[_next - 1], _beats[_next], _time), 0.0, 1.0)

func prompt() -> String:
	return ""

func notice_color() -> Color:
	return MonsterTag.BOSS

func _step_rite() -> void:
	pass

## 后一拍共用已经命中的目标，避开前一拍的角色仍需判断后续落点。内圈按脚点豁免。
func _pulse(shape: HitArea, height_limit: float, safe: HitArea = null, single := false) -> void:
	var strike := def.copy_all()
	var rect := shape.world_rect(Vector2.ZERO, 1)
	strike.area = shape
	strike.box = Rect2(rect.position.x, 0, rect.size.x, height_limit)
	var hit := Hitbox.new(unit, strike, self)
	hit.once = true
	hit.victims = _victims
	if single or safe != null:
		for e in battle.entities:
			if e.arena != arena or e.team == unit.team:
				continue
			if (single and e != target) or (safe != null and safe.meets_circle(global_position, 1, e.global_position, 0.0)):
				hit.victims[e] = true
	hitboxes.append(hit)

func _flash(at: Vector2, size: Vector2, effect := "", dir := 1) -> void:
	var fx := FxDB.effect(_effect if effect.is_empty() else effect).duplicate()
	if not fx.is_empty():
		fx.offset = Vector2.ZERO
		fx.scale = size
		ArtFx.spawn(self, at, fx, dir)

func _break_rite(seconds: float, title := "Reeling") -> void:
	unit._break_cast()
	unit.cancel_attack()
	unit.velocity = Vector2.ZERO
	unit.hurt_timer = seconds
	unit._enter_state(Entity.State.HURT)
	unit.tactics.break_span = seconds
	unit.tactics._broken_until = unit._clock + seconds
	unit.tactics._recover = unit.tactics._broken_until
	var label := MonsterDef.Skill.new()
	label.display_name = title
	battle.monster_skill.emit(unit, label)
	FxDB.spawn(unit.get_parent(), unit.position - Vector2(0,105), "final_hit")

func stop() -> void:
	if unit.tactics != null and unit.tactics.rite == self:
		unit.tactics.rite = null
		unit.tactics._impact = -INF
	vanish()

## 轮廓分别表示伤害、可破招的位置和倒计时。
const INK := Color("391728")
const EDGE := Color("ffe8a4")
const MINT := Color("75ffe2")

func _outline(area: HitArea, color: Color, width: float) -> void:
	var pts := area.outline(Vector2.ZERO,1)
	pts.append(pts[0])
	draw_polyline(pts,color,width,true)

func _rim(area: HitArea, color: Color, progress: float) -> void:
	_outline(area,INK,9.0)
	_outline(area,color,5.0)
	_outline(area,Color(EDGE,0.25 + 0.75 * progress),1.8)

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
