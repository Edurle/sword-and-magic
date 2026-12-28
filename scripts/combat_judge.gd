class_name CombatJudge
extends RefCounted
## 同一套判定服务地牢和训练场。只读实战事件，评分不改伤害、掉落、连击计数或资源。
## Hitbox.action 是一次主动出手共享的字典。每项技巧只在真正成功时记一次，换目标和回程不刷新。
var card: CombatRating
var flash := 0.0
var _p: Player
var _battle: BattleSpace
var _length := 0
var _left := 0.0
var _skill := ""
var _chasing := 0
var _air_target := 0

func bind(p: Player, battle: BattleSpace) -> void:
	_p = p
	_battle = battle

func _listen(enable: bool) -> void:
	for pair: Array in [[_p.reversal.perfect,_perfect], [_p.counter.noted,_counter],
			[_p.flow.resolved,_link], [_p.aerial.pursued,_pursuit],
			[_battle.combo.advanced,_hits], [_p.injured,_injured], [_p.died,_died],
			[_battle.direct_landed,_landed], [_battle.forced_contact,_collision],
			[_battle.hit_landed,_damage], [_battle.trap_hit,_trap]]:
		var event: Signal = pair[0]
		if enable:
			event.connect(pair[1])
		else:
			event.disconnect(pair[1])

func begin(next: CombatRating) -> void:
	# 地牢重开、训练重置只换成绩单。进出战斗时才挂接或移除监听。
	if (card == null) != (next == null) and _battle != null:
		_listen(next != null)
	if card != null:
		card.sealed = true
	card = next
	reset_chain()

func reset_chain() -> void:
	_left = 0.0
	_length = 0
	_skill = ""
	_chasing = 0
	_end_chase()
	flash = 0.0

func _end_chase() -> void:
	_air_target = 0
	if card != null and not card.sealed:
		card.chasing = false

func _hits(total: int) -> void:
	if not card.sealed:
		card.peak = maxi(card.peak,total)

func _injured() -> void:
	if not card.sealed:
		card.injured = true
		_chasing = 0
		_end_chase()

func _died(_entity: Entity) -> void:
	_injured()

func _live() -> bool:
	return card != null and not card.sealed and not _p.is_dead() and not _p.input_locked \
		and _p.arena != null and not RatingDB.rules().is_empty()

func advance(delta: float) -> void:
	if card == null or card.sealed:
		return
	if _p.is_dead():
		reset_chain()
		return
	if not _p.is_airborne():
		_chasing = 0
		if _air_target != 0 and (_p.attack_def == null or not _p.attack_def.plunge):
			_end_chase()
	if _p.hitstop > 0.0:
		return
	flash = maxf(0.0,flash-delta)
	if _left > 0.0:
		_left = maxf(0.0,_left-delta)
		if _left == 0.0:
			_length = 0
			_skill = ""

func _award(key: String, action: Dictionary = {}) -> void:
	if not _live():
		return
	if not action.is_empty():
		var tag := "rated_%d" % RatingDB.GROUPS[key]
		if action.has(tag):
			return
		action[tag] = true
	var before := card.score
	card.earn(key)
	if card.score > before:
		flash = 2.2

func _damage(_attacker: Entity, target: Entity, _box: Hitbox, lost: int) -> void:
	if target == _p and lost > 0:
		reset_chain()

func _perfect(block: bool) -> void:
	_award("guard" if block else "dodge")

func _counter(key: String, _pos: Vector2, _target: String, _bonus: int, _ms: int) -> void:
	# 截弹本身已限制每次出手一发。怪群打断与追击在逐目标命中之后单独结算。
	if key == "Shot cut" or key == "Shot returned":
		_award("cut" if key == "Shot cut" else "return")

func _link(source: String, dest: String, _saved: float, mode: String) -> void:
	if not _live() or mode not in ["link","hit"] or source.is_empty() or dest in ["dash","jump"]:
		return
	var action := _p.counter.action
	if not action.is_empty():
		action.linked = dest.trim_prefix("skill/")

func _pursuit(target: Monster) -> void:
	if _live() and target.arena == _p.arena:
		_chasing = target.get_instance_id()

func _landed(p: Player, m: Monster, box: Hitbox, airborne: bool) -> void:
	if p != _p or not _live() or m.arena != p.arena or m.team == p.team or not Counterplay.direct(p,box):
		return
	var a := box.action
	var move := box.def
	if not a.has("contact"):
		a.contact = true
		_length += 1
		_left = RatingDB.rules().interval
		var before := card.score
		card.pressure(_length)
		if card.score > before:
			flash = 2.2
		if a.has("linked") and a.linked == ("basic" if move.skill.is_empty() else move.skill):
			_award("link",a)
		elif not _skill.is_empty() and not move.skill.is_empty() and move.skill != _skill:
			_award("switch",a)
		_skill = move.skill
		if move.riposte:
			_award("riposte",a)
	if move.plunge:
		if _air_target == m.get_instance_id():
			card.sky_finish = true
			_end_chase()
		_award("dive",a)
	elif airborne:
		var chase := _chasing == m.get_instance_id() and p.is_airborne()
		_award("pursuit" if chase else "follow",a)
		if chase:
			_air_target = _chasing
			card.chasing = true
			_chasing = 0
	elif a.get("air_skill",false):
		_award("form",a)
	if box.counters.has(m):
		var result: Dictionary = box.counters[m]
		if result.get("interrupted",false):
			_award("stop" if result.key == "Interrupted" else "precision",a)
		elif result.bonus > 0:
			_award("opening",a)

func _collision(m: Monster, action: Dictionary, wall: bool) -> void:
	if not action.is_empty() and m.arena == _p.arena and m.team != _p.team:
		_award("wall" if wall else "collision",action)

func _trap(target: Entity, trap: Trap, damage: int) -> void:
	if damage <= 0:
		return
	if target == _p:
		reset_chain()
	elif target is Monster and target.team != _p.team and target.arena == _p.arena and trap is EnvironmentTrap \
			and trap.arena == _p.arena and not trap.cause.is_empty():
		_award("trap",trap.cause)
