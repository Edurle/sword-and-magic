class_name Counterplay
extends RefCounted
## 主动打断与破绽。以出手序号区分下一招和同一招的后续段，飞行物保留发射时的记录。
## 先读取将命中的那一拍，真正取消敌招并扣血后才开窗。每个目标单独消费，同次出手只回一次职业资源。
signal noted(key: String, at: Vector2, target: String, bonus: int, ms: int)
var windows := {}
var action := {}
var _serial := 0
var _room: Arena

func clear() -> void:
	windows.clear()
	action = {}
	_room = null

func begin(actor: Entity, move: AttackDef) -> void:
	if _room != actor.arena:
		clear()
		_room = actor.arena
	_serial += 1
	action = {} if move.branch else {"id":_serial,"paid":false,"cut":false,
		"air_skill":actor.is_airborne() and not move.skill.is_empty()}

func tick(p: Player, delta: float) -> void:
	if p.arena != _room or p.is_dead() or p.input_locked:
		clear()
		return
	for m in windows.keys():
		if not is_instance_valid(m) or m.is_queued_for_deletion() or m.arena != _room or m.is_dead():
			windows.erase(m)
			continue
		if p.hitstop <= 0 and m.hitstop <= 0:
			windows[m].left -= delta
			if windows[m].left <= 0.0:
				windows.erase(m)

static func direct(p: Player, box: Hitbox) -> bool:
	return not box.action.is_empty() and not box.def.branch and not box.area and not box.def.pulse_only \
		and box.def.kind in [AttackDef.Kind.MELEE,AttackDef.Kind.SHOT] and box.def.damage > 0 \
		and not p.input_locked and not p.is_dead() and p.arena != null and p._style != null

static func strong(move: AttackDef) -> bool:
	return move.heavy or move.riposte or move.impact.get("id","") in ["heavy","finisher"]

## 只破招式自带的霸体。常驻霸体、增益、施法保护、护盾和首领阶段照旧。
static func breakable(m: Monster) -> bool:
	return m.attack_def != null and m.attack_def.super_armor and not m.is_casting() \
		and not m.super_armor and not m._buff_armor and not m.has_shield(CharacterDB.Shield.PHYSICAL) \
		and not m.attack_def.pulse_only and m.rank != Monster.Rank.BOSS and not m.motion.guarded

## 读条、首次出手、两击之间取实际攻击时钟。上一段还在挥击时不把换血算成截断后续。
static func pending(m: Monster) -> float:
	if m.state != Entity.State.ATTACK or m.attack_def == null or m._next_segment >= m._segments.size():
		return INF
	if m._next_segment > 0 and m._lunging:
		return INF
	var next := m._segments[m._next_segment] as AttackDef
	if next.pulse_only and not m.is_casting():
		return INF
	var left := m.cast_left() + next.active_from - m.attack_time
	return left if left > 0.0 else INF

func prepare(p: Player, m: Monster, box: Hitbox, shield: int) -> void:
	if shield >= 0 or m.team == p.team or m.arena != p.arena or not direct(p,box):
		return
	var cfg := SkillDB.counter_rules()
	if cfg.is_empty():
		return
	var bonus := 0
	if windows.has(m) and box.action.id > windows[m].id:
		bonus = windows[m].bonus
	var left := pending(m)
	var key := ""
	if is_finite(left) and not m.motion.guarded:
		if m.has_super_armor():
			if left <= cfg.precise and strong(box.def) and breakable(m):
				key = "Armor interrupt"
		elif m._next_segment > 0:
			key = "Chain interrupt"
		elif left <= cfg.precise:
			key = "Counter hit"
		else:
			key = "Interrupted"
	if key != "" or bonus > 0:
		box.counters[m] = {"key":key, "bonus":bonus, "ms":roundi(left*1000) if is_finite(left) else 0}

func resolve(p: Player, m: Monster, box: Hitbox, damage: int) -> void:
	if damage <= 0 or not box.counters.has(m):
		return
	var note: Dictionary = box.counters[m]
	var cfg := SkillDB.counter_rules()
	if note.bonus > 0:
		windows.erase(m)
		if not box.action.paid:
			box.action.paid = true
			p.reward_counter(cfg,box.best_element_on(m))
		noted.emit("Opening hit",m.global_position,m.display_name,note.bonus,0)
	if note.key == "" or m.is_dead() or m.state == Entity.State.ATTACK:
		return
	note.interrupted = true
	var precise: bool = note.key != "Interrupted"
	if m.rank != Monster.Rank.BOSS and m.state == Entity.State.HURT and not m.is_airborne() and not m.motion.guarded:
		m.hurt_timer = maxf(m.hurt_timer, cfg.stagger if precise else cfg.flinch)
	if precise:
		p.apply_hitstop(cfg.pause)
	_open(m,note.key,precise,note.ms,cfg)
	if m.tactics == null:
		return
	# 只认确实在给这名射手举盾或封路的同伴，其他怪物不受影响。
	for e in p.battle.entities:
		var ally := e as Monster
		if ally == null or ally.arena != p.arena or ally.team != m.team or ally.is_dead() or ally.tactics == null:
			continue
		var squad := ally.tactics.squad
		if squad != null and squad.engaged() and squad.partner == m:
			squad._leave()
			ally.tactics._recover = maxf(ally.tactics._recover,ally._clock+cfg.stagger)
			_open(ally,"Formation broken",true,0,cfg)

func _open(m: Monster, key: String, precise: bool, ms: int, cfg: Dictionary) -> void:
	var amount := roundi(cfg.bonus if precise else cfg.normal)
	var span: float = cfg.window if precise else cfg.brief
	windows[m] = {"left":span,"total":span,"bonus":amount,"id":_serial,"key":key}
	noted.emit(key,m.global_position,m.display_name,amount,ms)

func returned(p: Player, target: Monster) -> void:
	var cfg := SkillDB.counter_rules()
	if not cfg.is_empty() and not target.is_dead() and target.arena == p.arena and target.team != p.team \
			and not p.is_dead() and not p.input_locked and not target.has_super_armor() and target.state == Entity.State.HURT:
		_open(target,"Redirect hit",true,0,cfg)
