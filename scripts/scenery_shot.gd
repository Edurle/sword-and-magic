class_name SceneryShot
extends RefCounted
## 怪物一次瞄准的快照。只借用现有的单发、不穿透直射招式，保留冷却、攻击高度和弹速。
## 从预警到发射都不跟随玩家。打掉目标会让射击落空，放出后仍可被途中实体拦截。

const WINDUP := 0.76
const MAX_SLOPE := 0.48
var pick: int
var target: Node2D
var point: Vector2
var size: Vector2
var height := 0.0
var fuel := false

func live(arena: Arena) -> bool:
	if not is_instance_valid(target) or target.is_queued_for_deletion() or not target.is_inside_tree():
		return false
	if target is Breakable:
		return target.arena == arena and not target.disarmed and not target.is_broken()
	return target is EnvironmentTrap and target.arena == arena and target.state == Trap.State.FIRE

## 只考虑玩家确实在波及范围内、射手自己在范围外的目标。靠近玩家的优先。
static func choose(m: Monster, foe: Entity) -> SceneryShot:
	if m.battle == null or m.def == null or m.rank == Monster.Rank.BOSS or m._cooldown > 0.0 or m.is_confused() or m.is_airborne():
		return null
	if m.battle.breakables.is_empty() and m.battle.traps.is_empty():
		return null
	for i in m.skills.size():
		var move := m.skills[i]
		if m._skill_cooldowns[i] > 0 or m.def.skills[i].trigger != null or move.kind != AttackDef.Kind.SHOT:
			continue
		if move.pierce or move.returning or move.spread > 0 or not move.segments.is_empty():
			continue
		var hit := Hitbox.new(m, move)
		var elements := hit.elements()
		var fire := AttackDef.Element.FIRE in elements and AttackDef.Element.ICE not in elements
		if not fire and m.keep_distance <= 0.0:
			continue
		var candidates: Array[Node2D] = []
		for b in m.battle.breakables:
			if b.arena != m.arena or b.def.spill == null or b.disarmed or b.is_queued_for_deletion():
				continue
			if b.def.spill.environment == "blast" or (fire and b.def.spill.environment == "oil"):
				candidates.append(b)
		if fire and hit.overlaps_height(Vector2(0, 40)):
			for t in m.battle.traps:
				if t is EnvironmentTrap and t.arena == m.arena and t.def.environment == "oil" and not t.is_queued_for_deletion():
					candidates.append(t)
		var best: SceneryShot
		var distance := INF
		for c in candidates:
			var at: Vector2 = c.foot() if c is Breakable else c.area().get_center()
			var area: Vector2 = c.def.spill.size if c is Breakable else c.def.size
			var gap := at.distance_squared_to(foe.global_position)
			var offset := at - m.global_position
			var reach: Vector2 = m.def.skills[i].range
			if gap >= distance or absf(offset.x) < maxf(245.0, reach.x) or absf(offset.x) > minf(reach.y, move.range) or absf(offset.y) > absf(offset.x) * MAX_SLOPE:
				continue
			if c is Breakable and not hit.overlaps_height(c.body_band()):
				continue
			var zone := HitArea.ellipse(0, 0, area.x / 2, area.y / 2)
			if not zone.meets_circle(at, 1, foe.global_position, foe.circle_radius()) or zone.meets_circle(at, 1, m.global_position, m.circle_radius()):
				continue
			if not _clear_line(m, at) or _reserved(m, c):
				continue
			distance = gap
			best = SceneryShot.new()
			best.pick = i
			best.target = c
			best.point = at
			best.size = area
			best.height = c.def.height if c is Breakable else 0.0
			best.fuel = c is EnvironmentTrap or c.def.spill.environment == "oil"
		if best != null:
			return best
	return null

static func _clear_line(m: Monster, at: Vector2) -> bool:
	var camera := m.get_viewport().get_camera_2d() as CameraRig
	if camera != null and not camera.view_rect().has_point(at):
		return false
	# 横向距离已通过射程检查。把弹道裁到障碍的横向区间，看这段的纵深是否与脚底重叠。
	var origin := m.global_position
	var slope := (at.y - origin.y) / (at.x - origin.x)
	for ob in m.battle.obstacles:
		if ob.get_parent() != m.get_parent():
			continue
		var r := ob.footprint()
		var left := maxf(minf(origin.x, at.x), r.position.x)
		var right := minf(maxf(origin.x, at.x), r.end.x)
		if left > right:
			continue
		var y1 := origin.y + slope * (left - origin.x)
		var y2 := origin.y + slope * (right - origin.x)
		if minf(y1, y2) <= r.end.y and maxf(y1, y2) >= r.position.y:
			return false
	return true

static func _reserved(m: Monster, obj: Node2D) -> bool:
	for other in m.battle.entities:
		if other is Monster and other != m and other.tactics != null and other.tactics.shot != null and other.tactics.shot.target == obj and other.tactics._aiming():
			return true
	for h in m.battle.hazards:
		if h is Projectile and h.scenery != null and h.scenery.target == obj and not h.is_queued_for_deletion():
			return true
	return false

## 分段金圈表示尚未点火的目标，真正触发后由陷阱自己的红圈接管。准星画在容器上方。
static func draw_target(m: Monster, at: Vector2, area: Vector2, lift: float, oil: bool) -> void:
	var center := m.to_local(at)
	var edge := Color("ff963d") if oil else Color("ffe580")
	var dark := Color("521e27")
	m.draw_set_transform(center, 0, Vector2(1, area.y / area.x))
	for i in 12:
		var a := i * TAU / 12.0
		for width: float in [7.5, 3.5]:
			m.draw_arc(Vector2.ZERO, area.x * 0.5, a, a + 0.38, 12, dark if width > 5 else edge, width, true)
	m.draw_set_transform(center - Vector2(0, lift + 32))
	m.draw_circle(Vector2.ZERO, 17, Color("5c1926e0"))
	m.draw_circle(Vector2.ZERO, 16, edge, false, 2.3, true)
	for i in 4:
		var dir := Vector2.from_angle(i * PI / 2)
		m.draw_line(dir * 10, dir * 24, dark, 6, true)
		m.draw_line(dir * 10, dir * 24, Color("fff2af"), 3, true)
	m.draw_circle(Vector2.ZERO, 5, Color("ff6a42"))
	m.draw_set_transform(Vector2.ZERO)
