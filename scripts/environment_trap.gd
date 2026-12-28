class_name EnvironmentTrap
extends Trap
## 持续地面和容器共用的环境机关。固定毒池/熔岩池按周期发作，容器只产生一次。
## 悬钟、墙、冰柱破坏后先预警，再冲击附近容器与场景。次生冲击不会再触发重型机关。
## 全部在 BattleSpace 的陷阱阶段结算。脚下碰到椭圆就算，离开不挂额外的持续减益。
## 池面和伤害用同一时钟，预警环合拢才生效。油遇火先走新一段预警才开始烧。

## 只把造成连锁的出手记录传给后继机关。自然地形和敌方主动射击没有玩家来源。
var cause := {}
var pulsing := false
var _once := false
var _secondary := false
var _next := 0.0
var _sheet: AnimatedSprite2D

static func spill(b: Breakable, origin: Dictionary = {}) -> void:
	var t := TrapDB.spawn(b.def.spill.id) as EnvironmentTrap
	if t == null:
		return
	t.cause = origin
	t._once = true
	t._secondary = b.secondary
	t.arena = b.arena
	t.difficulty = b.difficulty
	t.level = b.level
	t.position = b.arena.to_local(b.foot()) - Vector2(0.0, t.def.size.y * 0.5)
	b.arena.add_child(t)

func _ready() -> void:
	super()
	if def.environment == "oil":
		# 先铺油。此时没有冲击波或爆炸声，点燃后才播。
		state = State.FIRE
		_show()
	elif _once:
		_enter(State.WARN)
	# 油迹出现时已经在熔岩或燃油上。
	if def.environment == "oil" and _battle != null:
		for fire in _battle.traps:
			if fire is EnvironmentTrap and fire.arena == arena and fire.state == State.FIRE and not fire.is_queued_for_deletion() and fire.def.environment in ["lava", "burn"]:
				if fire._overlaps(self):
					ignite(fire.cause)
					break

func ground() -> HitArea:
	return HitArea.ellipse(0.0, def.size.y * 0.5, def.size.x * 0.5, def.size.y * 0.5)

## 油面与影响区域的长宽比近似 5:2，按两个半径之和检测边缘重叠。
func _overlaps(other: Trap) -> bool:
	var gap := area().get_center() - other.area().get_center()
	return (gap / ((def.size + other.def.size) * 0.5)).length_squared() <= 1.0

## 火焰或寒气打在油面上。沿用 HitArea 给出的朝向和形状，求与油迹轮廓的交集。
func catches(h: Hitbox) -> bool:
	var at := h.carrier.global_position
	var facing: int = h.carrier.facing
	if not h.ground.world_rect(at, facing).intersects(area(), true):
		return false
	if not h.overlaps_height(Vector2(0, 40)):
		return false
	var oil := ground().outline(global_position, 1)
	var strike := h.ground.outline(at, facing)
	return not Geometry2D.intersect_polygons(oil, strike).is_empty()

func ignite(origin: Dictionary = {}) -> void:
	if def.ignites.is_empty() or is_queued_for_deletion():
		return
	var burning := TrapDB.spawn(def.ignites) as EnvironmentTrap
	if burning == null:
		return
	burning.cause = origin if not origin.is_empty() else cause
	burning._once = true
	burning.arena = arena
	burning.level = level
	burning.difficulty = difficulty
	burning.position = arena.to_local(area().get_center()) - Vector2(0.0, burning.def.size.y * 0.5)
	arena.add_child(burning)
	queue_free()

## 只移除燃油（包括引信），不会熄灭永久熔岩。冰属性判定和碎冰冲击共用。
func quench() -> void:
	if def.environment != "burn" or is_queued_for_deletion():
		return
	queue_free()
	_battle.oil_quenched.emit(area().get_center())

## 第一波最多再带动一座机关或一个爆桶。两波都能打碎罐子，碎冰只会震裂邻近的冰柱。
## 先打碎容器再查油面，保证同一声落钟砸出的油也能着火。新落点下帧才开始走自己的预警。
func _shock() -> void:
	var chained := _secondary
	var footprint := ground()
	for b: Breakable in _battle.breakables.duplicate():
		if b.arena != arena or b.def.spill == null or b.disarmed or not footprint.meets_circle(global_position, 1, b.foot(), b.circle_radius()):
			continue
		var kind := b.def.spill.environment
		if def.environment == "shards" and kind != "shards":
			continue
		if kind in ["poison", "oil"]:
			b.take_hit(null,1,cause)
		elif not chained and (kind == "blast" or kind in TrapDef.COLLAPSES):
			b.secondary = true
			chained = true
			b.take_hit(null,b.left,cause)

func _spread() -> void:
	var kind := def.environment
	if kind == "blast" or kind in TrapDef.COLLAPSES:
		_shock()
	if kind not in ["blast", "bell", "burn", "lava", "shards"]:
		return
	for t: Trap in _battle.traps.duplicate():
		if not t is EnvironmentTrap or t.arena != arena or t.is_queued_for_deletion():
			continue
		if kind == "shards":
			if t.def.environment == "burn" and _overlaps(t):
				t.quench()
		elif t.def.environment == "oil" and _overlaps(t):
			t.ignite(cause)

## 地面碎片可以跳过，落钟从头顶砸下，必须离开范围。
func _touches(e: Entity) -> bool:
	if def.environment in ["shards", "rubble"] and e.is_airborne():
		return false
	return super(e)

## 对怪物按其生命百分比，精英减半、首领减至十分之一。对人物和召唤物按关卡等级与防御。
func damage_on(target: Entity) -> int:
	if target.team == Entity.Team.MONSTER and target is Monster:
		var factor := 1.0
		if target.rank == Monster.Rank.ELITE:
			factor = 0.5
		elif target.rank == Monster.Rank.BOSS:
			factor = 0.1
		return target.reduce_damage(maxi(1, roundi(target.max_hp * def.enemy_hp * factor / 100.0))) if def.enemy_hp > 0.0 else 0
	return super(target)

func tick(delta: float) -> void:
	pulsing = false
	_t += delta
	match state:
		State.ARMED:
			if def.trigger == TrapDef.Trigger.PRESSURE:
				if _pressed():
					_enter(State.WARN)
			elif _t >= def.interval - def.warn - def.active:
				_enter(State.WARN)
		State.WARN:
			if _t >= def.warn - 0.000001:
				_enter(State.FIRE)
				_next = 0.0
				_spread()
		State.FIRE:
			if _t >= def.active - 0.000001:
				if _once:
					queue_free()
					return
				_enter(State.COOLDOWN if def.trigger == TrapDef.Trigger.PRESSURE else State.ARMED)
		State.COOLDOWN:
			if _t >= def.interval:
				_enter(State.ARMED)
	if state == State.FIRE and def.environment != "oil" and _t >= _next - 0.000001:
		pulsing = true
		_next += def.pulse if def.pulse > 0.0 else def.active
	if _sheet != null and state == State.FIRE:
		var spec: Dictionary = def.visual.fire
		var frame := floori(_t * float(spec.fps))
		var count := int(spec.frames)
		_sheet.frame = frame % count if spec.loop else mini(frame, count - 1)
		var fade := clampf((def.active - _t) / 0.18, 0.0, 1.0)
		var light := 1.0 + 0.27 * maxf(0, 1.0 - (_t + def.pulse - _next) / 0.2) if def.pulse > 0.0 else 1.0
		_art.modulate = Color(light, light, light, fade)
	queue_redraw()

func _show() -> void:
	if _art == null:
		return
	_art.position = Vector2(0.0, def.size.y * 0.5)
	_art.visible = state == State.FIRE
	if _art.visible and _art.show_state("fire"):
		_sheet = _art.get_child(0) as AnimatedSprite2D
		if _sheet != null:
			_sheet.pause()

## 双铜箍和四颗铆钉标明这是能借来伤敌的地面机关。红色外环不变，内圈逐渐贴到边缘。
func _draw() -> void:
	if def.environment in TrapDef.COLLAPSES:
		CollapseArt.landing(self)
		return
	var center := Vector2(0.0, def.size.y * 0.5)
	var r := def.size.x * 0.5
	var ink := Color("392334")
	var rim := Color("e2ad5e")
	var tint := Color("a43b82") if def.environment == "poison" else Color("f7642c")
	if def.environment == "oil":
		tint = Color("302343")
	draw_set_transform(center, 0, Vector2(1, def.size.y / def.size.x))
	draw_circle(Vector2.ZERO, r, Color(ink, 0.29))
	draw_circle(Vector2.ZERO, r, ink, false, 7.0, true)
	draw_circle(Vector2.ZERO, r, rim, false, 3.2, true)
	if state == State.WARN:
		var progress := clampf(_t / maxf(0.01, def.warn), 0.0, 1.0)
		draw_circle(Vector2.ZERO, r - 3, Color(tint, 0.35 + progress * 0.26))
		draw_circle(Vector2.ZERO, r, Color("ff4740"), false, 5.0, true)
		draw_circle(Vector2.ZERO, maxf(2.0, progress * r), Color("fff6a7"), false, 4.0, true)
		for i in 12:
			var dir := Vector2.from_angle(i * TAU / 12)
			draw_line(dir * (r - 16), dir * r, Color("fffbd4"), 3)
	elif def.environment == "oil":
		var pts := PackedVector2Array()
		for i in 72:
			var a := TAU * i / 72.0
			pts.append(Vector2.from_angle(a) * r * (0.88 + 0.06 * sin(a * 7 + _t * 2) + 0.05 * cos(a * 5)))
		draw_colored_polygon(pts, Color(tint, 0.87))
		draw_polyline(pts, Color("72d3ca"), 2.5, true)
		for i in 5:
			draw_arc(Vector2.ZERO, r * (0.15 + i * 0.13), i * 2.8 + _t, i * 2.8 + _t + 1.6, 16, Color("cc91e7"), 3, true)
	elif state == State.ARMED:
		draw_circle(Vector2.ZERO, r - 5, Color(tint, 0.17))
		for i in 6:
			var a := i * TAU / 6.0
			draw_arc(Vector2.ZERO, r - 14, a, a + 0.78, 15, tint, 5.0, true)
	draw_set_transform(center, 0)
	for dir: Vector2 in [Vector2.UP, Vector2.LEFT, Vector2.DOWN, Vector2.RIGHT]:
		var at := dir * def.size * 0.5
		draw_circle(at, 6.5, ink)
		draw_circle(at, 4, rim)
	if state == State.WARN or state == State.ARMED:
		draw_circle(Vector2.ZERO, 20, ink)
		draw_circle(Vector2.ZERO, 19, rim, false, 2)
		if state == State.WARN:
			draw_line(Vector2(0, -11), Vector2(0, 2), Color("ffde90"), 5)
			draw_circle(Vector2(0, 10), 3, Color("ffde90"))
		else:
			draw_circle(Vector2.ZERO, 10, tint)
