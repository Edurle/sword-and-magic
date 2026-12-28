class_name MonsterTactics
extends RefCounted
## 冒险起重型怪能被引去撞墙。勇士起可锁定附近爆桶与油迹，仍用本人的招式、判定和冷却。
## 森林、焦热大陆、雷霆大陆、凛冬大陆、苍穹大陆、深渊大陆和荒芜大陆的首领阶段和精英的区域招式共用 MonsterRite 的出手时钟和队友错峰。
## 每只怪单独保存计时和动作，判断同场威胁时读 BattleSpace 的现有实体。
## 按动作状态占位，不把已经打断或切房的单位留在全局队列中。原有的攻击选择、施法、判定、伤害均由 Monster 和 Entity 负责。
## 远程预警只在尚未放出的判定段显示，分路按弹道展开，回旋标明转向位置。
## 只对配置了 tactics 的敌人生效。移动招式使用世界坐标，明显的预警和已锁定的方向随同一计时器结束。

const STEP_TIME := 0.4
const STEP_REST := 0.6
const RUSH_WARN := 0.45
const RUSH_TIME := 0.22
const RUSH_LENGTH := 144.0
const RAM_WARN := 0.74
const RAM_SPEED := 870.0
const RAM_REST := 1.15
const ORDER_TIME := 1.2
const ORDER_RANGE := 660.0

var unit: Monster
var rules: Dictionary
var _first := -1.0
var _awake := false
var _target: Entity
var _impact := -INF
var _release := -INF
var _aim: AttackDef
var _recover := 0.0
var _guard: Monster
var _taking_cover := 0.0
var _uncovered := 0.0
var _step_ready := 0.0
var _notice := 0.0
var _step_until := 0.0
var _step_dir := Vector2.ZERO
var _rush_ready := 0.0
var _rush_start := -INF
var _rush_dir := 0.0
var _ram: Breakable
var _ram_end := Vector2.INF   # 世界坐标。出发后即使障碍被提前击碎，也不再延长冲程。
var shot: SceneryShot
var squad: MonsterSquad
## 房间在身份、等级和区域都确定后赋值。普通怪、小弟和首领留空。
var specialty := ""
## -1 没有阶段机制，0 尚未出手，1 至 3 记录已经进入过的最高阶段。
var boss_phase := -1
var rite: MonsterRite
var rite_ready := 0.0
var _order_ready := 0.0
var _broken_until := 0.0
var break_span := 1.5
var counter_hint := "Off balance · Counter now"
var _order_end := 0.0
var _links: Array[Monster] = []
var _commander: Monster
var _ordered := 0.0

func _init(m: Monster, config: Dictionary) -> void:
	unit = m
	rules = config
	if rules.get("team", false):
		squad = MonsterSquad.new(m)

func _active(m: Monster) -> bool:
	return is_instance_valid(m) and m.ai_enabled and m.tactics != null and m.arena == unit.arena and m.team == unit.team and not m.is_dead() and not m.is_gone() and not m.is_queued_for_deletion()

func _visible() -> bool:
	var camera := unit.get_viewport().get_camera_2d() as CameraRig
	return camera == null or camera.view_rect().has_point(unit.global_position)

func observe(foe: Entity, delta: float) -> void:
	_awake = foe != null and not foe.input_locked and foe.arena == unit.arena and absf(foe.global_position.x - unit.global_position.x) <= unit.aggro_range and _visible()
	if not _awake or foe != _target:
		_first = -1.0
		_notice = 0.0
		_cancel_motion()
		_guard = null
	_target = foe
	if not _awake:
		return
	if rules.team and unit.keep_distance > 0.0 and unit.walks():
		_cover(foe)
	if _first < 0.0:
		# 出生点决定错开多少，不改变出怪和掉落的随机序列。
		var phase := posmod(hash(unit.position), 1000) / 1000.0
		_first = lerpf(rules.first[0], rules.first[1], phase)
	_first = maxf(0.0, _first - delta)

func ready() -> bool:
	return _awake and is_zero_approx(_first) and unit._clock >= _recover and unit._clock >= _ordered and not is_instance_valid(_commander)

## 预估第一段接触目标的时刻。包括读条、前摇、飞行直到前缘碰到脚底圆的时间。后续多段仍按原招演出。
func _eta(foe: Entity, move: AttackDef, plan: SceneryShot = null) -> float:
	var blow := Monster._blow_of(move)
	if blow == null:
		return 0.0
	var seconds := move.cast_time + blow.active_from
	if blow.kind == AttackDef.Kind.SHOT and blow.shot_speed > 0.0:
		var gap := absf(foe.global_position.x - unit.global_position.x) - foe.circle_radius() - blow.ground_area().x_span(1).y
		if plan != null:
			gap = absf(plan.point.x - unit.global_position.x) - blow.ground_area().x_span(1).y
			if plan.target is Breakable:
				gap -= plan.target.circle_radius()
			else:
				gap -= plan.size.x * 0.5
		seconds += maxf(0.0, gap) / blow.shot_speed
	return seconds

func _space(foe: Entity, delay: float, rush := false) -> bool:
	if unit.battle == null:
		return true
	var count := 0
	for e in unit.battle.entities:
		var m := e as Monster
		if m == unit or not _active(m):
			continue
		var peer := m.tactics
		if peer._target != foe:
			continue
		if is_instance_valid(peer.rite) and peer.rite.conflicts(delay, float(rules.gap)):
			return false
		if peer._rush_dir != 0.0:
			if rush:
				return false
			count += 1
		elif m.state == Entity.State.ATTACK or m._clock < peer._impact:
			count += 1
		if count >= int(rules.limit) or absf(peer._impact - m._clock - delay) < float(rules.gap):
			return false
	return true

func permit(foe: Entity, move: AttackDef, plan: SceneryShot = null) -> bool:
	var blow := Monster._blow_of(move)
	if blow == null:
		return true
	if foe.control_protected(unit) and (blow.down_time() > 0.0 or AilmentDB.controls(blow.ailment.get("kind", ""))):
		return false
	return _space(foe, _eta(foe, move, plan))

func committed(foe: Entity, move: AttackDef, plan: SceneryShot = null) -> void:
	var blow := Monster._blow_of(move)
	if blow == null:
		return
	_impact = unit._clock + _eta(foe, move, plan)
	_release = unit._clock + move.cast_time + blow.active_from
	if blow.kind == AttackDef.Kind.SHOT:
		if squad != null:
			squad.claimed = false
		shot = plan
		_aim = blow
		unit.queue_redraw()

func _cancel_motion() -> void:
	_step_until = 0.0
	_ram = null
	_ram_end = Vector2.INF
	if _rush_dir != 0.0:
		_rush_dir = 0.0
		_impact = -INF
		unit.queue_redraw()

func tick() -> void:
	if not unit.ai_enabled:
		_awake = false
		_first = -1.0
	if unit.state != Entity.State.ATTACK:
		if unit._clock < _release:
			_impact = -INF
	if _aim != null:
		# 怪物的钟在顿帧里照走，预警跟尚未放出的那一段，不能按预估的命中时刻收。
		if not _aiming():
			_aim = null
			shot = null
		unit.queue_redraw()
	var disrupted := not _active(unit) or unit.is_disabled() or unit.is_airborne() or unit.is_confused()
	if disrupted or unit.is_rooted():
		_cancel_motion()
		_notice = 0.0
	if squad != null:
		squad.tick(disrupted or unit.is_rooted())
	if not _links.is_empty():
		_tick_order(disrupted or unit.is_rooted() or not is_instance_valid(_target) or _target.is_dead() or _target.arena != unit.arena)

## 同时发现目标时，把正面留给最近的近战，避免生成顺序让贴脸的近战先绕远路。
func yield_lane(foe: Entity) -> bool:
	if not rules.team or unit.battle == null:
		return false
	var dist := unit.global_position.distance_squared_to(foe.global_position)
	for e in unit.battle.entities:
		var m := e as Monster
		if m == unit or not _active(m) or m._post != Monster.NO_POST or not m.uses_posts() or not m.walks() or m.is_disabled():
			continue
		if m.global_position.distance_squared_to(foe.global_position) < dist and absf(m.global_position.x - foe.global_position.x) <= m.aggro_range:
			return true
	return false

## 普通与冒险各自找位置，近到快叠在一起的怪稍微错开脚点。勇士起只让射手借前排的位，不让射手自己绕背。
func steer(foe: Entity, want: Vector2) -> Vector2:
	if not _awake or unit.battle == null:
		# 远程的停下距离有时比半屏还长，不能永远等在画面外。
		if not _visible() and foe.arena == unit.arena:
			return unit.global_position.direction_to(foe.global_position)
		return want
	# 平时走路也会试着绕过看得见的火区。只尝试一步，不寻路穿墙，站在危险里时仍可走出来。
	if rules.get("environment", false) and want != Vector2.ZERO and not unit.battle.traps.is_empty():
		var ahead := unit.move_speed * 0.4
		if _hot(unit.global_position + want.normalized() * ahead):
			var side := unit._dodge_dir(signf(want.x))
			for y: float in [side, -side]:
				var detour := Vector2(0.0, y)
				if y != 0.0 and _free(unit.global_position + detour * ahead):
					return detour
	if not rules.team and want == Vector2.ZERO:
		for e in unit.battle.entities:
			var m := e as Monster
			if m == unit or not _active(m):
				continue
			var diff := unit.global_position - m.global_position
			if absf(diff.x) < 52.0 and absf(diff.y) < 34.0:
				var side := signf(diff.y) if diff.y != 0.0 else (1.0 if m.get_index() < unit.get_index() else -1.0)
				if absf(unit.global_position.y + side * 4.0 - foe.global_position.y) <= Monster.LINE_REACH:
					return Vector2(0.0, side)
	if is_instance_valid(_guard) and _active(_guard) and unit._clock >= _step_ready and unit._clock >= _recover:
		var off := _guard.global_position - foe.global_position
		var spot := _guard.global_position + Vector2(signf(off.x) * 230.0, -signf(off.y) * 35.0)
		spot.y = clampf(spot.y, foe.global_position.y - 42.0, foe.global_position.y + 42.0)
		var gap := spot - unit.global_position
		if gap.x * off.x > 0.0 and absf(gap.x) > 15.0 and _free(spot):
			return gap.normalized()
		if absf(gap.x) <= 15.0 and unit._any_move_reaches(foe):
			return Vector2.ZERO
	return want

func _free(point: Vector2) -> bool:
	if unit.arena != null and not unit.arena.ground_rect().has_point(point):
		return false
	if unit.battle == null:
		return true
	if unit.battle.first_obstacle(unit.footprint_at(point)) != null:
		return false
	return not _hot(point)

func _hot(point: Vector2) -> bool:
	for trap in unit.battle.traps:
		if trap.arena != unit.arena or trap.def == null or trap.def.environment in ["", "oil", "ice", "sand", "wind"]:
			continue
		if trap.state in [Trap.State.WARN, Trap.State.FIRE] and trap.ground().meets_circle(trap.global_position, 1, point, unit.circle_radius()):
			return true
	return false

func _walk(v: Vector2, face: float) -> bool:
	unit.velocity = v
	unit._apply_velocity()
	unit.facing = 1 if face >= 0.0 else -1
	return true

## 号令先找同伴，落单时也能使用区域专招。守卫、冲锋和精英专招不抢同一次出手。
func try_special(foe: Entity) -> bool:
	if (specialty.is_empty() and boss_phase < 0) or not ready() or unit._cooldown > 0.0:
		return false
	if unit.battle == null or unit.arena == null or unit.is_confused() or unit.is_airborne() or unit.is_rooted() or _rush_dir != 0.0 or (squad != null and squad.engaged()):
		return false
	if boss_phase >= 0 and unit.rank == Monster.Rank.BOSS:
		if unit.hunt_dungeon in TerraRite.TRIALS:
			return TerraRite.try_begin(unit, foe)
		if unit.hunt_dungeon in AbyssRite.TRIALS:
			return AbyssRite.try_begin(unit, foe)
		if unit.hunt_dungeon in SkyRite.TRIALS:
			return SkyRite.try_begin(unit, foe)
		if unit.hunt_dungeon in FrostRite.TRIALS:
			return FrostRite.try_begin(unit, foe)
		if unit.hunt_dungeon in StrumRite.TRIALS:
			return StrumRite.try_begin(unit, foe)
		if unit.hunt_dungeon in IgnisRite.TRIALS:
			return IgnisRite.try_begin(unit, foe)
		if unit.def.id in ForestRite.PROFILES:
			return ForestRite.try_begin(unit, foe)
		return BellKeeper.try_begin(unit, foe)
	return unit.rank == Monster.Rank.ELITE and unit._clock >= rite_ready and EliteRite.begin(unit, foe, specialty)

## 固定不走的精英也能号令部下，但不能借号令移动。
func conduct(foe: Entity) -> bool:
	if squad != null and squad.engaged():
		return false
	if not _awake or unit.is_rooted() or not rules.orders or unit.rank != Monster.Rank.ELITE or unit.battle == null:
		return false
	if not _links.is_empty() or (ready() and _rush_dir == 0.0 and _try_order(foe)):
		return _walk(Vector2.ZERO, foe.global_position.x - unit.global_position.x)
	return false

func maneuver(foe: Entity, delta: float) -> bool:
	if not _awake or unit.battle == null or unit.is_airborne():
		return false
	if squad != null and squad.engaged():
		return squad.advance(foe, delta)
	if _ram_end.is_finite():
		return _ram_step(delta)
	if _rush_dir == 0.0 and unit.def != null and unit.def.ram and rules.get("environment", false) and _start_ram(foe):
		return _ram_step(delta)
	if not rules.team:
		return false
	if unit._clock < _step_until and not unit.is_rooted():
		return _walk(_step_dir * unit.move_speed * 2.0, foe.global_position.x - unit.global_position.x)
	if unit._clock < _recover:
		return _walk(Vector2.ZERO, foe.global_position.x - unit.global_position.x)
	if not ready() or unit.is_rooted() or unit.rank == Monster.Rank.BOSS:
		return false
	if _rush_dir == 0.0 and squad != null and squad.join_shot(foe):
		if squad.engaged():
			return squad.advance(foe, delta)
		return _walk(Vector2.ZERO, foe.global_position.x - unit.global_position.x)
	if unit.keep_distance > 0.0:
		return _ranged(foe, delta)
	return _rush(foe, delta)

## 重型怪只在玩家靠近碰撞点时起冲，不预判未来走位。用脚底扫过的整条通道找第一块障碍。
func _start_ram(foe: Entity) -> bool:
	if not ready() or unit.is_rooted() or unit.is_confused() or unit.rank == Monster.Rank.BOSS or unit._cooldown > 0.0 or unit._clock < _rush_ready:
		return false
	var origin := unit.global_position
	var off := foe.global_position - origin
	if absf(off.y) > 62.0 or absf(off.x) < 90.0:
		return false
	var dir := signf(off.x)
	var edge := origin.x + dir * unit.footprint.x * 0.5
	var nearest := 390.0
	var block: Breakable
	for obstacle in unit.battle.obstacles:
		if obstacle.get_parent() != unit.get_parent():
			continue
		var rect := obstacle.footprint()
		if absf(rect.get_center().y - origin.y) >= (rect.size.y + unit.footprint.y) * 0.5:
			continue
		var gap := rect.position.x - edge if dir > 0.0 else edge - rect.end.x
		if gap >= 0.0 and gap < nearest:
			nearest = gap
			block = obstacle as Breakable
	if block == null or block.arena != unit.arena or block.disarmed or not block.brittle() or nearest < 65.0:
		return false
	var radii := block.def.spill.size * 0.5
	if not HitArea.ellipse(0, 0, radii.x, radii.y).meets_circle(block.foot(), 1, foe.global_position, foe.circle_radius()):
		return false
	var eta := RAM_WARN + nearest / RAM_SPEED + block.def.spill.warn
	if not _space(foe, eta, true):
		return false
	_ram = block
	_ram_end = origin + Vector2(dir * (nearest + 2.0), 0)
	_rush_dir = dir
	_rush_start = unit._clock + RAM_WARN
	_rush_ready = unit._clock + 5.0
	_impact = unit._clock + eta
	unit.queue_redraw()
	return true

func _ram_step(delta: float) -> bool:
	if unit._clock < _rush_start:
		return _walk(Vector2.ZERO, _rush_dir)
	var remaining := (_ram_end.x - unit.global_position.x) * _rush_dir
	if remaining <= 0.1 or unit._clock >= _rush_start + 0.65:
		_cancel_motion()
		_recover = unit._clock + 0.65
		return _walk(Vector2.ZERO, unit.facing)
	unit.queue_redraw()
	return _walk(Vector2(_rush_dir * minf(RAM_SPEED, remaining / delta), 0.0), _rush_dir)

## 只认本次选中的实物。受击、定身或撞上别的障碍都不能隔空拆墙。
func ram_contact(block: Breakable) -> bool:
	if not _ram_end.is_finite() or not is_instance_valid(_ram) or block != _ram or unit._clock < _rush_start or unit.is_disabled() or unit.is_rooted():
		return false
	_cancel_motion()
	unit.velocity = Vector2.ZERO
	_recover = unit._clock + RAM_REST
	unit.hurt_timer = RAM_REST
	unit._enter_state(Entity.State.HURT)
	return true

## 射手只找目标同侧的近战。被切断后有一段不能换人或再借位的空档。
func _cover(foe: Entity) -> void:
	if unit._clock < _uncovered:
		return
	var side := signf(unit.global_position.x - foe.global_position.x)
	if _guard != null:
		if is_instance_valid(_guard) and _active(_guard) and not _guard.is_disabled() and (_guard.global_position.x - foe.global_position.x) * side > 0.0 and absf(_guard.global_position.y - unit.global_position.y) < 160.0:
			return
		_guard = null
		_uncovered = unit._clock + 1.5
		return
	var best := 450.0
	for e in unit.battle.entities:
		var m := e as Monster
		if not _active(m) or m.rank == Monster.Rank.BOSS or m.keep_distance > 0.0 or not m.walks() or m.is_disabled():
			continue
		var gap := m.global_position.distance_to(unit.global_position)
		if gap < best and (m.global_position.x - foe.global_position.x) * side > 0.0 and absf(m.global_position.y - unit.global_position.y) < 150.0:
			_guard = m
			_taking_cover = unit._clock + 0.65
			best = gap

func _ranged(foe: Entity, delta: float) -> bool:
	var off := unit.global_position - foe.global_position
	if is_instance_valid(_guard) and unit._clock < _taking_cover and absf(off.x) > 245.0 and unit._clock >= _step_ready:
		var dir := steer(foe, Vector2.ZERO)
		if dir != Vector2.ZERO:
			return _walk(dir * unit.move_speed, -off.x)
	if unit._clock < _step_ready or not MonsterDB.ai_dodge():
		return false
	# 靠近、面向自己或已经露出的招才算威胁。玩家没按的技能、冷却和后续段都不读。
	var threat := clampf(unit.keep_distance * Monster.KEEP_AWAY, 150.0, 245.0)
	var near := absf(off.x) <= threat and absf(off.y) < 115.0
	var danger := near and (foe.facing * off.x >= 0.0 or foe.velocity.x * off.x > 0.0 or absf(off.x) < 110.0)
	if foe.state == Entity.State.ATTACK and foe.attack_def != null:
		danger = danger or foe.attack_def.ground_area().meets_circle(foe.global_position, foe.facing, unit.global_position, unit.circle_radius())
	if not danger:
		_notice = 0.0
		return false
	_notice += delta
	if _notice < 0.25:
		return _walk(Vector2.ZERO, -off.x)
	_notice = 0.0
	_step_ready = unit._clock + 3.0
	var away := signf(off.x) if off.x != 0.0 else float(-unit.facing)
	var side := unit._dodge_dir(away)
	for y: float in [side, -side, 0.0]:
		var dir := Vector2(away, y).normalized()
		var at := unit.global_position + dir * unit.move_speed * 2.0 * STEP_TIME
		if unit.arena != null and absf(unit._clamp_x(at.x, at.y) - at.x) > 4.0:
			continue
		if _free(at):
			_step_dir = dir
			_step_until = unit._clock + STEP_TIME
			_recover = _step_until + STEP_REST
			return _walk(dir * unit.move_speed * 2.0, -off.x)
	return false

## 冲刺只锁定一个方向，实打实地移过去，仍需原招够得到才打。绕开或穿到它身后就有收招空档。
func _rush(foe: Entity, delta: float) -> bool:
	var off := foe.global_position - unit.global_position
	if _rush_dir == 0.0:
		if unit._clock < _rush_ready or unit._cooldown > 0.0 or unit.attack == null or unit.attack.kind != AttackDef.Kind.MELEE:
			return false
		var reach := minf(unit.attack_range, unit.attack.ground_area().x_span(1).y + foe.circle_radius())
		if absf(off.y) > 50.0 or absf(off.x) < maxf(reach, RUSH_LENGTH) + 12.0 or absf(off.x) > reach + RUSH_LENGTH - 12.0:
			return false
		var aim := signf(off.x)
		var eta := RUSH_WARN + RUSH_TIME + _eta(foe, unit.attack)
		if not _free(unit.global_position + Vector2(aim * RUSH_LENGTH, 0.0)) or not _space(foe, eta, true):
			return false
		_rush_dir = aim
		_rush_ready = unit._clock + 4.0
		_rush_start = unit._clock + RUSH_WARN
		_impact = unit._clock + eta
		unit.queue_redraw()
	if unit._clock < _rush_start:
		return _walk(Vector2.ZERO, _rush_dir)
	var left := _rush_start + RUSH_TIME - unit._clock
	if left > 0.00001:
		var speed := _rush_dir * RUSH_LENGTH / RUSH_TIME * minf(1.0, left / delta)
		return _walk(Vector2(speed, 0.0), _rush_dir)
	var aim := _rush_dir
	_cancel_motion()
	_walk(Vector2.ZERO, aim)
	if off.x * aim < 0.0 or not unit._use_move(foe):
		_recover = unit._clock + 0.65
	return true

## 王者精英的号令：选两个近旁可以行动的部下。允许他们靠近，准备期内不出手，完成时远程先手、近战随后。
## 任何一条连线被拉断、部下死亡或号令者被控，立即取消，留下失衡时间。编队不足时照常单打。
func _try_order(foe: Entity) -> bool:
	if unit._clock < _order_ready or unit._cooldown > 0.0:
		return false
	var members: Array[Monster] = []
	for e in unit.battle.entities:
		var m := e as Monster
		if not _active(m) or m == unit or m.rank != Monster.Rank.NORMAL or m.is_disabled() or m.is_rooted() or m.state == Entity.State.ATTACK:
			continue
		if not m.tactics._awake or m.tactics._target != foe or is_instance_valid(m.tactics._commander):
			continue
		if m.tactics.squad != null and m.tactics.squad.engaged():
			continue
		if m.tactics._rush_dir != 0.0 or m._clock < m.tactics._recover or not m._ready_to_strike():
			continue
		if m.global_position.distance_to(unit.global_position) > ORDER_RANGE:
			continue
		members.append(m)
		if members.size() == 2:
			break
	if members.size() < 2:
		return false
	if members[1].keep_distance > members[0].keep_distance:
		members.reverse()
	_links = members
	_order_end = unit._clock + ORDER_TIME
	for m in _links:
		m.tactics._commander = unit
	unit.queue_redraw()
	return true

func _tick_order(broken: bool) -> void:
	for m in _links:
		if not is_instance_valid(m) or not _active(m) or m.is_disabled() or m.is_rooted() or m.global_position.distance_to(unit.global_position) > ORDER_RANGE:
			broken = true
	unit.queue_redraw()
	if not broken and unit._clock < _order_end:
		return
	for i in _links.size():
		var m := _links[i]
		if is_instance_valid(m) and m.tactics != null:
			m.tactics._commander = null
			if not broken:
				m.tactics._ordered = m._clock + i * 0.7
	_links.clear()
	_order_ready = unit._clock + 12.0
	if broken and _active(unit):
		_broken_until = unit._clock + 1.5
		unit.hurt_timer = maxf(1.5, unit.hurt_timer)
		if unit.state in [Entity.State.IDLE, Entity.State.MOVE]:
			unit._enter_state(Entity.State.HURT)
	else:
		_recover = unit._clock + 1.4

func _aiming() -> bool:
	return _aim != null and unit.state == Entity.State.ATTACK and unit.attack_def != null and unit._segments.find(_aim) >= unit._next_segment

## 预警的末端都相对于脚点。中心及上下两路用同一组斜率和场地边界，朝左时只翻横坐标。
func warning_paths() -> PackedVector2Array:
	var ends := PackedVector2Array()
	if not _aiming():
		return ends
	if shot != null:
		if shot.live(unit.arena):
			ends.append(shot.point - unit.global_position)
		return ends
	for slope in Projectile.slopes(_aim):
		var length := _aim.range
		if _aim.spread > 0.0 or _aim.returning:
			length = Projectile.flight_range(unit.arena, unit.global_position, unit.facing, length, slope)
		ends.append(Vector2(unit.facing, slope) * length)
	return ends

func draw_warning() -> void:
	if squad != null:
		squad.draw()
	if _rush_dir != 0.0:
		var end := Vector2(_rush_dir * RUSH_LENGTH, 0.0)
		if _ram_end.is_finite():
			end = _ram_end - unit.global_position
			if is_instance_valid(_ram) and not _ram.is_broken():
				SceneryShot.draw_target(unit, _ram.foot(), _ram.def.spill.size, _ram.def.height, false)
		for width: float in [9.0, 4.0]:
			var color := Color("401324") if width > 4.0 else Color("ffbc68")
			unit.draw_line(Vector2.ZERO, end, color, width, true)
			var heads := 3 if _ram_end.is_finite() and absf(end.x) > 128.0 else 1
			for j in heads:
				var tip := end * (1.0 - j * 0.24)
				for i in [-1, 1]:
					unit.draw_line(tip, tip + Vector2(-24.0 * _rush_dir, i * 12.0), color, width, true)
	if shot != null and _aiming() and shot.live(unit.arena):
		SceneryShot.draw_target(unit, shot.point, shot.size, shot.height, shot.fuel)
	for tip in warning_paths():
		if tip.length_squared() <= 1.0:
			continue
		var dash := 18.0 if _aim.spread == 0.0 and not _aim.returning else 16.0
		unit.draw_dashed_line(Vector2.ZERO, tip, Color("401324"), 8.0, dash)
		unit.draw_dashed_line(Vector2.ZERO, tip, AttackTell.tint(AttackTell.Kind.SHOT) if shot == null else Color("ff9150"), 4.0, dash)
		if _aim.returning and absf(tip.x) >= 54.0:
			# 转弯箭头向内收，贴住场地边沿也不会画进墙里。
			unit.draw_set_transform(tip, 0.0, Vector2(unit.facing, 1))
			var hook := PackedVector2Array([Vector2(-38, -9), Vector2(-14, -9), Vector2(-6, -4), Vector2(-6, 4), Vector2(-14, 9), Vector2(-42, 9)])
			var arrow := PackedVector2Array([Vector2(-32, 1), Vector2(-44, 9), Vector2(-32, 17)])
			for width: float in [7.0, 3.0]:
				var color := Color("592330") if width > 4.0 else Color("ffebad")
				unit.draw_polyline(hook, color, width, true)
				unit.draw_polyline(arrow, color, width, true)
			unit.draw_set_transform(Vector2.ZERO)

## 号令画在名牌层。中心是发令者，两颗金钉是可打断的队员。计时与实际出手共用时钟。
func draw_order(tag: MonsterTag) -> void:
	var broken := unit._clock < _broken_until
	if not broken and _links.is_empty():
		return
	tag.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE / tag.scale)
	var at := Vector2(0, -60)
	var ink := Color("451a25")
	var gold := Color("ffb349")
	var edge := Color("fff5af")
	if broken:
		# 断开的两段铜环在反击窗口内保留。缺口扩大，最后和硬直一起消失。
		var duration := break_span if boss_phase > 0 else 1.5
		var left := clampf((_broken_until - unit._clock) / duration, 0.0, 1.0)
		for side: int in [-1, 1]:
			var center := at + Vector2(side * 6.0, side * 3.0)
			var start := -1.25 if side == 1 else PI - 1.25
			var end := start + 2.5 * left
			tag.draw_arc(center, 20, start, end, 28, ink, 9.0, true)
			tag.draw_arc(center, 20, start, end, 28, gold, 5.0, true)
		var crack := PackedVector2Array([at + Vector2(9, -26), at + Vector2(-5, 2), at + Vector2(5, -2), at + Vector2(-9, 26)])
		tag.draw_polyline(crack, ink, 10.0, true)
		tag.draw_polyline(crack, edge, 5.0, true)
		tag.draw_set_transform(Vector2.ZERO)
		return
	var progress := clampf(1.0 - (_order_end - unit._clock) / ORDER_TIME, 0.0, 1.0)
	for m in _links:
		if not is_instance_valid(m) or m.tag == null:
			continue
		var end := m.tag.global_position - tag.global_position + Vector2(0, -9)
		tag.draw_line(at, end, ink, 6.0, true)
		tag.draw_line(at, end, gold, 3.0, true)
		tag.draw_line(at, at.lerp(end, progress), edge, 2.5, true)
		tag.draw_circle(end, 10, ink, true, -1.0, true)
		tag.draw_circle(end, 8, gold, false, 2.0, true)
		tag.draw_circle(end, 4, edge, true, -1.0, true)
	tag.draw_circle(at, 29, ink, true, -1.0, true)
	tag.draw_circle(at, 27, gold, false, 1.5, true)
	tag.draw_circle(at, 21, Color("a04e33"), false, 5.0, true)
	tag.draw_arc(at, 21, -PI * 0.5, -PI * 0.5 + TAU * progress, 48, edge, 5.0, true)
	tag.draw_colored_polygon(PackedVector2Array([at + Vector2(-14, -7), at + Vector2(-6, -1), at + Vector2(0, -12),
			at + Vector2(6, -1), at + Vector2(14, -7), at + Vector2(10, 7), at + Vector2(-10, 7)]), gold)
	tag.draw_line(at + Vector2(-9, 10), at + Vector2(9, 10), edge, 2.0)
	tag.draw_set_transform(Vector2.ZERO)

## 同一地区可以复用立绘。远程在没有展开名牌时带小箭徽，出手瞄准时亮起。
func draw_archer(tag: MonsterTag) -> void:
	if is_instance_valid(_commander):
		return
	tag.draw_set_transform(Vector2(0, -8), 0.0, Vector2.ONE / tag.scale)
	var aiming := _aiming()
	var edge := Color("fff1b6") if not aiming else Color.WHITE
	tag.draw_circle(Vector2.ZERO, 16, Color("311e30") if not aiming else Color("aa2320"), true, -1.0, true)
	tag.draw_circle(Vector2.ZERO, 15, Color("e8ac65"), false, 2.0, true)
	tag.draw_line(Vector2(8, -8), Vector2(-8, 8), edge, 3.0, true)
	tag.draw_polyline(PackedVector2Array([Vector2(-8, -1), Vector2(-8, 8), Vector2(1, 8)]), edge, 3.0, true)
	tag.draw_polyline(PackedVector2Array([Vector2(1, -9), Vector2(2, -2), Vector2(9, -1)]), edge, 2.5, true)
	tag.draw_set_transform(Vector2.ZERO)
