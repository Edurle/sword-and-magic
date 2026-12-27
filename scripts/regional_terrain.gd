class_name RegionalTerrain
extends EnvironmentTrap
## 地面机关的预警和生效共用物理时钟。空中越过、起身无敌都不会踩中。
## 足迹只保存在这块地面上，换房或清场和机关一起丢弃。

const SINK_TIME := 1.35
const CORE := 0.47
var direction := 1
var _trace: Dictionary[int, float] = {}

func _ready() -> void:
	super()
	if def.environment in ["ice", "sand"]:
		state = State.FIRE   # 常驻材质，不播放陷阱触发音效

func tick(delta: float) -> void:
	if def.environment in ["ice", "sand"]:
		_t += delta
		queue_redraw()
		return
	var before := state
	super(delta)
	if def.environment == "wind":
		pulsing = false
		if before == State.FIRE and state == State.ARMED:
			direction = -direction

## 压力藤网也能靠怪物踩响。预警开始后离开仍会触发，适合诱敌。
func _pressed() -> bool:
	if _battle == null:
		return false
	for e in _battle.entities:
		if e.arena == arena and _touches(e):
			return true
	return false

func _touches(e: Entity) -> bool:
	if e.is_airborne() or e.is_invincible() or e.is_dead() or (e is Monster and e.is_gone()):
		return false
	return super(e)

## 以实际结算过的脉冲确定格子，帧边界和画面一致。
func live_cell() -> int:
	if def.environment != "relay" or state != State.FIRE:
		return -1
	return clampi(roundi(_next / def.pulse) - 1, 0, 2)

func ground() -> HitArea:
	var s := def.size
	match def.environment:
		"relay":
			if state == State.FIRE:
				return HitArea.rect(-s.x / 2 + live_cell() * s.x / 3, 0, s.x / 3, s.y)
			return HitArea.rect(-s.x / 2, 0, s.x, s.y)
		"wind", "steam":
			return HitArea.rect(-s.x / 2, 0, s.x, s.y)
		"vortex":
			if state == State.FIRE:
				return HitArea.ellipse(0, s.y / 2, s.x * CORE / 2, s.y * CORE / 2)
	return super()

func sunk(e: Entity) -> float:
	return _trace.get(e.get_instance_id(), 0.0)

func adjust_walk(e: Entity, walk: Vector2, delta: float) -> Vector2:
	var kind := def.environment
	if kind not in ["ice", "sand", "wind", "vortex"]:
		return walk
	var key := e.get_instance_id()
	if not _touches(e):
		_trace.erase(key)
		return walk
	match kind:
		"ice":
			# 只让横移惯性延续一小段，保留纵向闪躲。出招、定身和受击都能刹停。
			if e.state not in [Entity.State.IDLE, Entity.State.MOVE] or e.is_rooted() or e.is_stunned():
				_trace.erase(key)
				return walk
			var prior: float = _trace.get(key, walk.x)
			walk.x = move_toward(prior, walk.x, 1580.0 * delta)
			_trace[key] = walk.x
		"sand":
			_trace[key] = minf(1.0, sunk(e) + delta / SINK_TIME)
		"wind":
			if state == State.FIRE and not e.has_super_armor():
				walk.x += direction * 165.0
		"vortex":
			if state == State.WARN and def.warn > 0 and delta > 0 and not e.has_super_armor():
				var toward := area().get_center() - e.global_position
				var speed := lerpf(62, 135, clampf(_t / def.warn, 0, 1))
				walk += toward.limit_length(speed * delta) / delta
	return walk

func _draw() -> void:
	TerrainArt.paint(self)
