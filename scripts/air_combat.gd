class_name AirCombat
extends RefCounted
## 每名玩家、每次离地独立记账。首击沿用职业 air，后两击沿用攻速与普攻加成。
## 跳跃键只追自己打到、仍在同一房间和纵深的浮空目标，一跳一次。横移照常走 Entity._move。
## 只在空中动作的取消点交接。命中停顿、读条、落地、受击、房间变化均不能把预按带到下一招。
signal pursued(target: Monster)
var count := 0
var chased := false
var tracking := false
var remaining := 0.0
var pending := ""
var slot := -1
var _cast := false
var _move: AttackDef
var _target: Monster
var _room: Arena

func _drop_input() -> void:
	pending = ""
	slot = -1

func reset() -> void:
	_drop_input()
	tracking = false
	count = 0
	chased = false
	remaining = 0.0
	_cast = false
	_move = null
	_target = null
	_room = null

func enabled(p: Player) -> bool:
	return p._style != null and not p._style.air_chain.is_empty() and not SkillDB.aerial().is_empty()

func limit(p: Player) -> int:
	return 1 + p._style.air_chain.size() if enabled(p) else 1

func contact(p: Player, target: Entity, move: AttackDef, damage: int) -> void:
	if damage > 0 and target is Monster and target.team != p.team and target.arena == p.arena and not move.branch and move.kind != AttackDef.Kind.FIELD \
			and target.is_airborne() and target.state == Entity.State.HURT and enabled(p):
		_target = target as Monster
		_room = p.arena

func validate(p: Player) -> void:
	if (_room != null and p.arena != _room) or p.is_dead():
		reset()
		return
	if not p.is_airborne():
		count = 0
		chased = false
		_cast = false
	if not p.is_airborne() or p.is_disabled() or p.input_locked:
		_drop_input()
		_move = null
		remaining = 0.0
		if p.input_locked or p.is_disabled():
			_target = null
		return
	if not active(p):
		_drop_input()
		_move = null
	elif slot >= 0 and (p.skills.slot_skill(slot) != pending or not offer(p, SkillDB.skill(pending))):
		_drop_input()
	elif pending == "jump" and not can_chase(p):
		_drop_input()

func can_chase(p: Player) -> bool:
	if chased or not p.is_airborne() or p.is_dead() or p.input_locked or p.is_rooted() or p.is_disabled() or not enabled(p):
		return false
	return _reachable(p)

func _reachable(p: Player) -> bool:
	if not is_instance_valid(_target) or _target.is_queued_for_deletion() or _target.arena != p.arena or p.arena != _room:
		return false
	if _target.state != Entity.State.HURT or not _target.is_airborne() or _target.motion.guarded:
		return false
	var diff := _target.global_position - p.global_position
	var rule := SkillDB.aerial()
	return absf(diff.x) <= rule.reach and absf(diff.y) <= rule.depth

func pursue(p: Player) -> bool:
	if not can_chase(p):
		return false
	if p.state == Entity.State.ATTACK:
		if not ready(p):
			return false
		p.cancel_attack()
		p._enter_state(Entity.State.JUMP)
	_move = null
	chased = true
	remaining = SkillDB.aerial().duration
	p._dash_key = ""
	p.vz = 0.0
	p.velocity = Vector2.ZERO
	pursued.emit(_target)
	return true

## 追到出手距离，已经贴在一起则稍微让开。只改变横向脚点与高度，纵深保持不变。
func track(p: Player, delta: float) -> bool:
	if remaining <= 0.0:
		return false
	if not _reachable(p) or p.is_rooted() or (p.attack_def != null and p.attack_def.plunge):
		remaining = 0.0
		p.velocity = Vector2.ZERO
		return false
	var rule := SkillDB.aerial()
	var gap := _target.global_position.x - p.global_position.x
	if not is_zero_approx(gap):
		p.facing = 1 if gap > 0 else -1
	var step := minf(remaining, delta) * float(rule.speed)
	var travel := clampf(absf(gap) - rule.stop, -0.5 * step, step)
	p.velocity = Vector2(p.facing * travel / delta, 0)
	p.height = move_toward(p.height, _target.height, step)
	p.vz = 0.0
	tracking = true
	remaining = maxf(0.0, remaining - delta)
	return true

func start_basic(p: Player) -> void:
	if not enabled(p):
		p.start_attack(p.air_slash)
		return
	if count >= limit(p):
		return
	var move := p.air_slash if count == 0 else p._timed(p._style.air_chain[count - 1])
	if p.attack_def != null and p.attack_def.air_recoil > 0.0:
		p.velocity = Vector2.ZERO
	if count > 0 or chased:
		p.vz = maxf(p.vz, SkillDB.aerial().boost)
	p._face_input()
	_start(p, move)

func _start(p: Player, move: AttackDef) -> void:
	_move = move
	_room = p.arena
	count += 1
	if p.state == Entity.State.ATTACK:
		p.chain_attack(move)
	else:
		p.start_attack(move)

func can_dive(p: Player) -> bool:
	return p._style != null and p._style.air_heavy != null and (p.axe_rules() != null or count > 0 or _cast)

## 动作已由 SkillDB 按等级建好，绝不修改技能模板和地面版。装备仍在原步骤生效。
func prepare(p: Player, def: SkillDef, move: AttackDef) -> void:
	if not p.is_airborne() or not enabled(p) or not BowRelics.air_allowed(p,def):
		return
	_move = move
	_room = p.arena
	_cast = true
	var form := def.air_form
	if form.is_empty():
		return
	remaining = 0.0
	p.velocity = Vector2.ZERO
	if form.has("lift"):
		move.box.position.y -= form.reach_down
		move.box.size.y += form.reach_down
		move.launch = form.lift
		return
	move.descent = form.slope
	if form.has("fan"):
		move.spread = form.fan
	elif form.has("recoil"):
		move.down = form.slam
		move.air_recoil = form.recoil
	else:
		move.pierce = true
		move.shot_targets = int(form.pierce)

func active(p: Player) -> bool:
	return _move != null and p.is_airborne() and p.state == Entity.State.ATTACK and not p.is_casting() \
		and not p._segments.is_empty() and p._segments[0] == _move and p.arena == _room and not p.input_locked and not p.is_disabled()

func ready(p: Player) -> bool:
	return active(p) and p.hitstop <= 0 and p._next_segment == p._segments.size() and p.attack_time >= p.attack_def.cancel_from

func offer(p: Player, def: SkillDef) -> bool:
	return def != null and p.is_airborne() and BowRelics.air_allowed(p,def) and def.type == SkillDef.Type.ATTACK \
		and not p.is_disabled() and not p.input_locked and not p.is_dead() and p.skills.is_learned(def.id) and p._is_ready(def) \
		and (p.state != Entity.State.ATTACK or (active(p) and p.attack_time + SkillDB.aerial().buffer >= p.attack_def.cancel_from))

func collect(p: Player) -> void:
	if not active(p) or p.attack_time + SkillDB.aerial().buffer < p.attack_def.cancel_from:
		return
	if Input.is_action_just_pressed("attack") and count < limit(p):
		pending = "attack"
		slot = -1
	if Input.is_action_just_pressed("jump") and can_chase(p):
		pending = "jump"
		slot = -1
	if Input.is_action_just_pressed("heavy_attack") and p._can_heavy():
		pending = "heavy_attack"
		slot = -1
	for i in SkillBook.SLOT_COUNT:
		if Input.is_action_just_pressed("skill_%d" % (i+1)):
			var id := p.skills.slot_skill(i)
			if not id.is_empty() and offer(p, SkillDB.skill(id)):
				pending = id
				slot = i

func execute(p: Player) -> bool:
	if pending.is_empty() or not ready(p):
		return false
	var next := pending
	var index := slot
	_drop_input()
	p._recover_press = false
	if index >= 0:
		var def := SkillDB.skill(next)
		if p.skills.slot_skill(index) != next or not offer(p, def):
			return false
		return p._cast_skill(def, true)
	match next:
		"jump": return pursue(p)
		"attack": start_basic(p)
		"heavy_attack":
			if not p._can_heavy():
				return false
			p._start_heavy()
	return true
