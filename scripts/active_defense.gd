class_name ActiveDefense
extends RefCounted
## 单键防御。原地按住为正面格挡，带方向为短步，被击倒落地时为受身。
## 计时和输入归玩家所有。只有 BattleSpace 确认敌方直接攻击与身体相交后才能打开反击窗口。
## 破防与抓取只能闪避。首领和精英的场地冲击与持续区域一样需要走位。
## 不修改共用的攻击配置，不对陷阱、地面区域或持续伤害生效。防御与受身各自计冷却。
enum Mode { FREE, BLOCK, STEP, ROLL }
signal noted(action: String)
signal perfect(block: bool)
var mode := Mode.FREE
var age := 0.0
var cooldown := 0.0
var reply := 0.0
var recovery := 0.0
var down_age := INF
var cue := ""
var flash := 0.0
var direction := Vector2.ZERO
var _room: Arena
var _buffer := 0.0
var _queued := false
var _attacker: Entity
var _side := 1
var _element := AttackDef.Element.NONE
var _move: AttackDef
var _landed := false
var _lift_jump := false

func reset() -> void:
	mode = Mode.FREE
	age = 0.0
	cooldown = 0.0
	recovery = 0.0
	down_age = INF
	flash = 0.0
	cue = ""
	_buffer = 0.0
	_room = null
	_move = null
	_landed = false
	_lift_jump = false
	_clear_reply()

func _clear_reply() -> void:
	reply = 0.0
	_queued = false
	_attacker = null

func _note(action: String) -> void:
	cue = action
	flash = 0.32
	noted.emit(action)

static func help() -> String:
	var key := SkillDB.action_key("defend")
	return I18n.f("%s guard / recover    Move + %s evade    %s counter", [key, key, SkillDB.action_key("attack")])

static func name_for(p: Player) -> String:
	if p.axe_rules() != null:
		return "Rising counter"
	if p.sigil_rules() != null:
		return "Mirror lance"
	if p.special_gauge() != null and p.special_gauge().overheat != null:
		return "Pressure burst"
	return "Turning shot"

func enabled(p: Player) -> bool:
	return p.arena != null and p._style != null and p._style.riposte != null and not SkillDB.defense_rules().is_empty()

func down(p: Player) -> void:
	down_age = 0.0
	mode = Mode.FREE
	_clear_reply()
	if _buffer > 0.0 and can_recover(p):
		_roll(p, SkillDB.defense_rules())

func can_recover(p: Player) -> bool:
	return enabled(p) and p.state == Entity.State.DOWN and not p.input_locked and not p.is_stunned() \
		and not p.is_rooted() and recovery <= 0 and down_age < SkillDB.defense_rules().tech

func _axis(p: Player) -> Vector2:
	var axis := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	return -axis if p.is_confused() else axis

func _roll(p: Player, rule: Dictionary) -> void:
	mode = Mode.ROLL
	age = 0.0
	recovery = rule.stand
	_buffer = 0.0
	_clear_reply()
	p._clear_combat_input()
	if direction.is_zero_approx():
		direction = Vector2(-p.facing, 0)
	p.knockback = Vector2.ZERO
	p._enter_get_up()
	p.hurt_timer = rule.roll
	p.velocity = direction * rule.speed
	_note("Quick recovery")

func _ready_for_input(p: Player) -> bool:
	if p.state in [Entity.State.IDLE, Entity.State.MOVE]:
		return true
	return p.state == Entity.State.ATTACK and p.attack_def != null and not p.is_casting() \
		and p._next_segment == p._segments.size() and p.attack_time >= p.attack_def.cancel_from \
		and SkillDB.recovery_cancel()

func _begin(p: Player, axis: Vector2, rule: Dictionary) -> void:
	if p.state == Entity.State.ATTACK:
		p.cancel_attack()
	p._clear_combat_input()
	p._set_state_if_changed(Entity.State.IDLE)
	_clear_reply()
	direction = axis
	mode = Mode.BLOCK if axis.is_zero_approx() else Mode.STEP
	age = 0.0
	cooldown = rule.cooldown
	flash = 0.0
	p.velocity = direction * rule.speed

## 返回 true 时本帧的按键已消费，不能同时触发搓招、普通攻击或冲刺。
func input(p: Player, delta: float) -> bool:
	if _room != p.arena or p.is_dead() or not enabled(p):
		reset()
		_room = p.arena
		if p.is_dead() or not enabled(p):
			return false
	var rule := SkillDB.defense_rules()
	var dt := delta if p.hitstop <= 0.0 else 0.0
	age += dt
	flash = maxf(0.0, flash - dt)
	recovery = maxf(0.0, recovery - dt)
	cooldown = maxf(0.0, cooldown - dt)
	reply = maxf(0.0, reply - dt)
	_buffer = maxf(0.0, _buffer - dt)
	if p.input_locked or p.is_stunned():
		mode = Mode.FREE
		_buffer = 0.0
		_clear_reply()
		flash = 0.0
		return false
	var pressed := Input.is_action_just_pressed("defend")
	if p.state == Entity.State.DOWN:
		if pressed and can_recover(p):
			direction = _axis(p)
			_roll(p, rule)
			return true
		down_age += dt
		return false
	if mode == Mode.ROLL and p.state == Entity.State.GET_UP:
		if age < rule.roll:
			p.hurt_timer = rule.roll - age
			p.velocity = direction * rule.speed
			return true
		mode = Mode.FREE
		p.velocity = Vector2.ZERO
		p._enter_state(Entity.State.IDLE)
	if p.is_disabled() or p.is_airborne():
		_clear_reply()
		mode = Mode.FREE
		if pressed and p.state == Entity.State.HURT and p.is_airborne() and p._pending_down > 0 and recovery <= 0:
			direction = _axis(p)
			_buffer = rule.buffer
		return false
	_buffer = 0.0
	if p.state == Entity.State.ATTACK:
		_clear_reply()
		if _landed and p.attack_def == _move and _move != null and _move.launch > 0:
			if Input.is_action_just_pressed("jump") and not p.is_rooted():
				_lift_jump = true
			if _lift_jump and _ready_for_input(p) and p.hitstop <= 0 and not p.is_rooted():
				p.cancel_attack()
				p._clear_combat_input()
				p.jump()
				return true
	if reply > 0 and Input.is_action_just_pressed("attack"):
		_queued = true
	if _queued and reply > 0 and p.hitstop <= 0:
		_strike(p)
		return true
	if mode == Mode.BLOCK and (age >= rule.guard or (age >= rule.parry and not Input.is_action_pressed("defend"))):
		mode = Mode.FREE
	if mode == Mode.STEP and (age >= rule.step or p.is_rooted()):
		mode = Mode.FREE
	if mode != Mode.FREE:
		p.velocity = direction * rule.speed
		return true
	if pressed and cooldown <= 0 and p.hitstop <= 0 and _ready_for_input(p):
		var axis := _axis(p)
		if not axis.is_zero_approx() and p.is_rooted():
			return false
		_begin(p, axis, rule)
		return true
	return false

func _direct(p: Player, box: Hitbox) -> bool:
	return mode in [Mode.BLOCK, Mode.STEP] and not p.is_disabled() and not p.is_dead() and not p.input_locked \
		and p.arena == _room and box.attacker.team != p.team and box.attacker.arena == p.arena \
		and not box.area and not box.def.pulse_only and not box.def.branch and box.def.kind in [AttackDef.Kind.MELEE, AttackDef.Kind.SHOT]

func blocks(p: Player, box: Hitbox) -> bool:
	if mode != Mode.BLOCK or not _direct(p, box) or box.def.bypass_guard() or box.is_back_attack(p):
		return false
	return box.def.kind == AttackDef.Kind.SHOT or (box.carrier.global_position.x - p.global_position.x) * p.facing >= 0

## 只吃掉本次判定。闪避让弹道穿过，正面弹反击散非贯穿弹。普通格挡仍走命中、防御和护盾。
func avoid(p: Player, box: Hitbox) -> bool:
	if not _direct(p, box):
		return false
	var rule := SkillDB.defense_rules()
	if mode == Mode.BLOCK:
		if age >= rule.parry or not blocks(p, box):
			return false
		if box.carrier is Projectile and not box.def.pierce:
			box.carrier.vanish()
	else:
		if age >= rule.evade or p.is_rooted():
			return false
		if age >= rule.perfect:
			if reply <= 0.0:
				_note("Evasion")
			return true
	if reply <= 0.0:
		_attacker = box.attacker
		_side = -box.carrier.facing
		_element = box.best_element_on(p)
		reply = rule.reply
		p.apply_hitstop(rule.pause)
		perfect.emit(mode == Mode.BLOCK)
		_note("Perfect guard" if mode == Mode.BLOCK else "Perfect dodge")
	return true

func mitigated(damage: int) -> int:
	_note("Guarded")
	return ceili(damage * SkillDB.defense_rules().chip)

func _strike(p: Player) -> void:
	mode = Mode.FREE
	p._clear_combat_input()
	p.velocity = Vector2.ZERO
	p.facing = _side
	if is_instance_valid(_attacker) and _attacker.arena == p.arena:
		var gap := _attacker.global_position.x - p.global_position.x
		if not is_zero_approx(gap):
			p.facing = 1 if gap > 0 else -1
	_clear_reply()
	_lift_jump = false
	_move = p._timed(p._style.riposte)
	_landed = false
	if p.sigil_rules() != null:
		if _element == AttackDef.Element.NONE:
			_element = AttackDef.Element.LIGHT
		_move.elements = [_element]
	p.start_attack(_move)
	_note(name_for(p))

## 按出手实例结算一次，穿透多人不重复发放。反击被躲开或完全吸收都没有职业收益。
func landed(p: Player, target: Entity, box: Hitbox, damage: int) -> void:
	if _landed or _move == null or box.def != _move or damage <= 0 or not target is Monster or target.team == p.team:
		return
	_landed = true
	var rule := SkillDB.defense_rules()
	if p.axe_rules() != null:
		p._apply_drive(rule.will, rule.extend, rule.recover)
	elif p.sigil_rules() != null:
		p.gain_sigil(int(_element) - 1)
	elif p.special_gauge() != null and p.special_gauge().overheat != null:
		if p.is_overheated():
			p._overheat_left -= rule.vent
			if p._overheat_left <= 0.0:
				p._end_overheat()
		else:
			p.special = maxf(0.0, p.special - rule.cool)
	else:
		p.gain_special(rule.aim)
