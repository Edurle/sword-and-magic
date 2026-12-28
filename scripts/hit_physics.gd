class_name HitPhysics
extends RefCounted
## 一只怪一段受击过程。只在人物方真正打出受击反应后记账。回到自由状态、死亡或复位即清空。
## 击中判定和伤害仍走 BattleSpace。改变的是受击者自己的速度，绝不改共用的 AttackDef。
## 一段受击最多扫地再挑一次、撞墙一次、撞人一次。触发保护后仍可受伤，停止续硬直和托空。
enum Event { LAUNCH, JUGGLE, PICKUP, SLAM, WALL, CRASH, GUARD }
var hits := 0
var air_hits := 0
var elapsed := 0.0
var guarded := false
var picked := false
var bounced := false
var collided := false
var pushing := false
## 触发推撞的出手记录。一次攻击扫到多人时，撞墙、撞人、撞碎场景只发一份环境分。
var cause := {}

static func title(event: Event) -> String:
	match event:
		Event.LAUNCH: return I18n.t("Launch")
		Event.JUGGLE: return I18n.t("Air follow-up")
		Event.PICKUP: return I18n.t("Ground pickup")
		Event.SLAM: return I18n.t("Spike down")
		Event.WALL: return I18n.t("Wall bounce")
		Event.CRASH: return I18n.t("Body collision")
	return I18n.t("Combo protection")

func tracking(m: Monster) -> bool:
	return hits > 0 and (m.is_airborne() or m.state == Entity.State.DOWN or guarded)

func clear() -> void:
	cause = {}
	hits = 0
	air_hits = 0
	elapsed = 0.0
	guarded = false
	picked = false
	bounced = false
	collided = false
	pushing = false

func _note(m: Monster, event: Event) -> void:
	if is_instance_valid(m.battle):
		m.battle.hit_motion.emit(m, event)

func _protect(m: Monster, cfg: Dictionary) -> void:
	guarded = true
	pushing = false
	m.knockback = Vector2.ZERO
	m.hurt_timer = minf(m.hurt_timer, cfg.recovery)
	if m.is_airborne():
		m.vz = minf(m.vz, -cfg.slam)
		m._pending_down = cfg.recovery
	_note(m, Event.GUARD)

## 顿帧也走表，否则密集的多段攻击会停住保护计时。
func advance(m: Monster, delta: float) -> void:
	if hits == 0:
		return
	if m.state not in [Entity.State.HURT, Entity.State.DOWN]:
		clear()
		return
	elapsed += delta
	var cfg := ImpactDB.config()
	if not guarded and not cfg.is_empty() and elapsed >= cfg.max_seconds:
		_protect(m, cfg)

func strike(m: Monster, move: AttackDef, dir: float, cfg: Dictionary) -> void:
	var down := m.state == Entity.State.DOWN
	var air := m.is_airborne()
	var direct := not move.hook and not move.branch and move.kind != AttackDef.Kind.FIELD
	var catch_air := air and (move.launch > 0 or direct)
	if hits >= cfg.max_hits or (catch_air and air_hits >= cfg.max_air_hits) or (down and picked and move.launch > 0):
		_protect(m, cfg)
		m._flash_hit(Color.WHITE)
		return
	hits += 1
	pushing = direct and move.knockback >= cfg.push and (not down or move.launch > 0)
	m.apply_hitstop(move.hitstop)
	m._being_struck(move, dir)
	if down and move.launch > 0:
		picked = true
		m.vz *= cfg.pickup
		_note(m, Event.PICKUP)
	elif catch_air:
		var scale := pow(float(cfg.falloff), air_hits)
		air_hits += 1
		if move.down > 0 and move.launch <= 0:
			m.vz = -cfg.slam
			m._slam_pending = true
			_note(m, Event.SLAM)
		else:
			# 普通追击接住下坠，不截断原先上升的惯性。再挑按自己的力度计算，越接越低。
			var lift := move.launch * scale * float(cfg.falloff) if move.launch > 0 else maxf(m.vz, cfg.lift * scale)
			var cap := sqrt(2.0 * Entity.GRAVITY * maxf(0.0, cfg.ceiling - m.height))
			m.vz = minf(lift, cap)
			if not move.hook:
				m.knockback.x *= scale
			_note(m, Event.JUGGLE)
	elif move.launch > 0:
		_note(m, Event.LAUNCH)

## 在实际移动的这一小段上找最先接触的身体，越过实体和墙在同帧发生时先结算身体。
func travel(m: Monster, start: Vector2, speed: float, wall: bool) -> void:
	var cfg := ImpactDB.config()
	if cfg.is_empty() or absf(speed) < cfg.contact or m.knockback.x * speed < 0:
		pushing = false
		return
	if m.is_dead() or m.has_super_armor() or m.is_stunned() or m.battle == null:
		pushing = false
		return
	if not collided and (m.global_position.x - start.x) * speed > 0:
		var other := m.battle.first_body(m, start)
		if other != null:
			collided = true
			pushing = false
			var push := AttackDef.make({"stun": cfg.stagger, "knockback": absf(speed) * cfg.transfer})
			other._being_struck(push, signf(speed))
			other.apply_hitstop(cfg.pause)
			m.knockback.x *= 1.0 - cfg.transfer
			m.apply_hitstop(cfg.pause)
			m.battle.forced_contact.emit(m,cause,false)
			_note(other, Event.CRASH)
			return
	if not wall or bounced:
		return
	pushing = false
	bounced = true
	m.knockback.x = -speed * cfg.rebound
	m.vz = minf(cfg.bounce_lift, sqrt(2.0 * Entity.GRAVITY * maxf(0.0, cfg.ceiling - m.height)))
	m.height = maxf(m.height, 0.01)
	var down := m.hurt_timer if m.state == Entity.State.DOWN else m._pending_down
	m._pending_down = down if down > 0 else AttackDef.DEFAULT_DOWN
	m._slam_pending = true
	m._enter_state(Entity.State.HURT)
	m.apply_hitstop(cfg.pause)
	m.battle.forced_contact.emit(m,cause,true)
	_note(m, Event.WALL)
