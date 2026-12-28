class_name CancelFlow
extends RefCounted
## 每次出招重新绑定末段和房间。只有这次地面技能的最后一段直接命中且实际扣血才开放额外收招。
## 预按时不扣资源。近战等到取消点，飞行物另外允许等到预按窗口结束，顿帧和暂停不消耗动作时间。原有指定接技独立于命中。
## target 为 basic / jump / dash / skill/<id>，saved 为实际跳过的后摇秒数。落空时只报告尝试。
signal resolved(source: String, target: String, saved: float, mode: String)
var confirmed := false
var pending := ""
var dash_left := 0.0
var _last: AttackDef
var _arena: Arena
var _expiry := 0.0
var _slot := -1
var _key := ""

func clear() -> void:
	_last = null
	_arena = null
	confirmed = false
	discard()
	dash_left = 0.0

func discard() -> void:
	pending = ""
	_slot = -1
	_key = ""

func begin(actor: Entity, move: AttackDef) -> void:
	clear()
	if move.skill.is_empty() or move.branch or move.plunge or actor.is_airborne() or actor._segments.is_empty():
		return
	var last := actor._segments.back() as AttackDef
	if last.skill != move.skill or last.branch or last.kind not in [AttackDef.Kind.MELEE, AttackDef.Kind.SHOT]:
		return
	if not is_finite(last.cancel_from) or last.cancel_from >= last.duration or SkillDB.confirm_rules().is_empty():
		return
	_last = last
	_arena = actor.arena

func _valid(p: Player) -> bool:
	return _last != null and p.state == Entity.State.ATTACK and not p.is_casting() and not p.input_locked \
		and not p.is_disabled() and not p.is_airborne() and _arena != null and _arena == p.arena \
		and not p._segments.is_empty() and p._segments.back() == _last and p.skills.is_learned(_last.skill) \
		and not SkillDB.confirm_rules().is_empty()

func contact(p: Player, target: Entity, move: AttackDef, damage: int) -> void:
	if damage > 0 and target is Monster and target.team != p.team and target.arena == p.arena \
			and move == _last and p.attack_def == move and p._next_segment == p._segments.size() and _valid(p):
		confirmed = true

func window(p: Player) -> bool:
	return _valid(p) and (confirmed or p.attack_time + SkillDB.confirm_rules().buffer >= _last.cancel_from)

func _eligible(p: Player, def: SkillDef) -> bool:
	return def != null and def.type == SkillDef.Type.ATTACK and def.air != SkillDef.AIR_ONLY and def.id != _last.skill \
		and def.open_to(p.class_id) and p.skills.is_learned(def.id) and p._can_cancel_into(def) and p._is_ready(def)

func offers(p: Player, def: SkillDef) -> bool:
	return confirmed and window(p) and _eligible(p, def)

func queued(p: Player, def: SkillDef) -> bool:
	return _slot >= 0 and def != null and pending == "skill/" + def.id and window(p) \
		and p.skills.slot_skill(_slot) == def.id and _eligible(p, def)

## 每次只保存一个动作，最新合法按键替换旧动作。非法按键不覆盖已排队的技能。
func request(p: Player, action: String, slot := -1, def: SkillDef = null) -> bool:
	if not window(p):
		return false
	if slot >= 0:
		if not _eligible(p, def) or p.skills.slot_skill(slot) != def.id:
			return false
	elif action != "attack":
		if p.is_rooted() or (action != "jump" and p.dash_attack == null):
			return false
	p._queued_skill = null
	p._link_slot = -1
	p._heavy_queued = false
	p._attack_queued = false
	p._pending = {}
	_expiry = p.attack_time + SkillDB.confirm_rules().buffer
	_slot = slot
	_key = action
	if slot >= 0:
		pending = "skill/" + def.id
	elif action == "attack":
		pending = "basic"
	elif action == "jump":
		pending = "jump"
	else:
		pending = "dash"
	return true

func validate(p: Player) -> void:
	if _last == null:
		return
	if p.input_locked or p.state != Entity.State.ATTACK or p.arena != _arena or p.is_disabled() or p.is_airborne():
		clear()
	elif not pending.is_empty():
		if _slot >= 0 and not queued(p, SkillDB.skill(p.skills.slot_skill(_slot))):
			discard()
		elif not window(p):
			discard()

func execute(p: Player, ending := false) -> bool:
	if pending.is_empty() or p.hitstop > 0 or p.attack_time < _last.cancel_from:
		return false
	validate(p)
	if pending.is_empty():
		return false
	if not confirmed and not ending and _last.kind == AttackDef.Kind.SHOT and p.attack_time < _expiry:
		return false
	var source := _last.skill
	var saved := maxf(0.0, _last.duration - p.attack_time)
	var action := pending
	var key := _key
	var slot := _slot
	discard()
	if not confirmed:
		resolved.emit(source, action, 0.0, "miss")
		return false
	p._recover_press = false
	match action:
		"basic":
			p._start_step(0)
		"jump", "dash":
			p.cancel_attack()
			clear()
			p.velocity = Vector2.ZERO
			p._face_input()
			if action == "jump":
				p.jump()
			else:
				p._dash_key = key
				p.facing = p._dash_dir()
				dash_left = SkillDB.confirm_rules().dash
				p._enter_state(Entity.State.MOVE)
				p._sync_dash_anim()
		_:
			if not p._cast_skill(SkillDB.skill(p.skills.slot_skill(slot)), true):
				return false
	resolved.emit(source, action, saved, "hit")
	return true
