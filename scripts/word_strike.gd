class_name WordStrike
extends RefCounted
## 白装符文之语的命中效果。只采集原生直击前的状态，扣血后才结算。
## 触发冷却按词独立，换装不能刷新。坠星锁定命中时的地面坐标，仅以弱引用供底材辨认目标。
const CONTAGIOUS := ["poison", "burn", "bleed"]
const AILMENTS := {"briar":"root", "rime":"freeze", "hail":"frost"}
var _room: Arena
var _ready := {}
var _pending := {}

func clear() -> void:
	_room = null
	_ready.clear()
	_pending.clear()

func _power(p: Player, id: String) -> int:
	if Engine.get_physics_frames() < _ready.get(id,0):
		return 0
	return RuneWords.power(p.stat_bonuses,id)

func _consume(id: String) -> void:
	var seconds := RuneWords.param(id,"cooldown_ms") / 1000.0
	_ready[id] = Engine.get_physics_frames() + ceili(seconds * Engine.physics_ticks_per_second)

static func _note(p: Player, id: String, skill: String, center: Vector2, target: Monster) -> void:
	p.arts.triggered.emit("word",{"id":id,"skill":skill})
	p.base_proc.fire(p,id,skill,center,target)

func before_hit(p: Player, target: Monster, hit: Hitbox, airborne: bool) -> Dictionary:
	var move := hit.def
	if hit.area or move.branch or move.affix_hit or move.returned or move.pulse_only \
			or move.kind not in [AttackDef.Kind.MELEE,AttackDef.Kind.SHOT]:
		return {}
	if not GearAilments._valid(p,target) or target.is_dead():
		return {}
	if p.arena != _room:
		clear()
		_room = p.arena
	# 横扫和分路弹共用命中表。在另一名敌人身上由本段传播的新异常，要等下一段才能作为条件。
	var prior: Dictionary = hit.victims.get(&"word_prior",{}).get(target,target.ailments)
	var powers := {}
	var allowed := ["relay"]
	if airborne and _pending.is_empty():
		allowed.append("comet")
	if target.break_left() > 0:
		allowed.append("rift")
	if not prior.is_empty():
		allowed.append("spring")
		if prior.has("poison") or prior.has("burn") or prior.has("bleed"):
			allowed.append("plague")
		if (prior.has("poison") or prior.has("bleed")) and not prior.has("root"):
			allowed.append("briar")
		if prior.has("frost") and not prior.has("freeze"):
			allowed.append("rime")
		if prior.has("shock") and not prior.has("frost"):
			allowed.append("hail")
	for id: String in allowed:
		var power := _power(p,id)
		if power > 0:
			powers[id] = power
	if powers.is_empty():
		return {}
	var kinds: Array[String] = []
	if powers.has("plague"):
		for key: String in CONTAGIOUS:
			if prior.has(key):
				kinds.append(key)
	return {"powers":powers, "kinds":kinds, "victims":hit.victims,
		"center":target.global_position, "magic":move.magic, "skill":move.skill}

func landed(p: Player, target: Monster, snapshot: Dictionary) -> void:
	if snapshot.is_empty() or _room != p.arena or p.is_dead() or p.input_locked:
		return
	var powers: Dictionary = snapshot.powers
	if powers.has("spring") and p.mp < p.max_mp:
		p.mp = minf(p.max_mp,p.mp + ceili(p.max_mp*powers.spring/100.0))
		_consume("spring")
		_note(p,"spring",snapshot.skill,snapshot.center,target)
	if powers.has("plague"):
		_spread(p,target,snapshot,"plague",snapshot.kinds)
	if powers.has("relay"):
		_spread(p,target,snapshot,"relay",["shock"])
	for id: String in AILMENTS:
		var key: String = AILMENTS[id]
		if not powers.has(id) or target.is_dead() or target.has_ailment(key):
			continue
		# 沿用技能异常的抗性、等级差、霸体与控场保护。抵抗同样消耗尝试，不在一次横扫中反复掷。
		_consume(id)
		if GearAilments._inflict(p,target,key,powers[id]/1000.0):
			_note(p,id,snapshot.skill,snapshot.center,target)
	if powers.has("rift"):
		_consume("rift")
		_burst(p,"rift",snapshot,powers.rift,target)
	if powers.has("comet"):
		_consume("comet")
		_pending = {"victim":weakref(target),"base":p.base_proc.source(p,"comet"),
			"center":snapshot.center,"skill":snapshot.skill,"magic":snapshot.magic,
			"power":powers.comet,"left":RuneWords.param("comet","delay_ms")/1000.0}
		FxDB.spawn(_room,_room.to_local(snapshot.center)-Vector2(0,44),"glint")

func _spread(p: Player, target: Monster, snapshot: Dictionary, id: String, kinds: Array) -> void:
	for key: String in kinds:
		var other := _nearest(p,target,snapshot.center,key,RuneWords.param(id,"range"))
		if other == null:
			continue
		# 只对最近一名合适的目标掷一次抗性。抵抗成功也不换另一种异常或换人再掷。
		_consume(id)
		var prior: Dictionary = snapshot.victims.get_or_add(&"word_prior",{})
		if not prior.has(other):
			prior[other] = other.ailments.duplicate()
		var seconds := RuneWords.param(id,"duration_ms") / 1000.0
		if GearAilments._inflict(p,other,key,seconds,snapshot.powers[id]):
			_note(p,id,snapshot.skill,other.global_position,other)
		return

## 同种异常不覆盖，按异常的物理 / 魔法类型判断护盾。完全免疫者不参与选取。
static func _nearest(p: Player, source: Monster, center: Vector2, key: String, radius: int) -> Monster:
	var best := float(radius*radius)
	var found: Monster
	var def := AilmentDB.ailment(key)
	for e in p.battle.entities:
		var m := e as Monster
		if m == null or m == source or not GearAilments._valid(p,m) or m.is_dead() or m.is_invincible():
			continue
		var distance := m.global_position.distance_squared_to(center)
		if distance > best or (found != null and distance == best) or m.has_ailment(key):
			continue
		if m.shield_against(def.magic) >= 0 or not m.can_take_ailment(def):
			continue
		if AilmentDB.chance({"chance":100.0},p.combat_level(),m.ailment_resist,m.combat_level(),m.is_immune_to(key)) <= 0:
			continue
		best = distance
		found = m
	return found

func advance(p: Player, delta: float) -> void:
	if _room == null and _pending.is_empty():
		return
	if _room == null or p.arena != _room or p.is_dead():
		clear()
		return
	if _pending.is_empty():
		return
	if p.input_locked or RuneWords.power(p.stat_bonuses,"comet") != _pending.power:
		_pending.clear()
		return
	_pending.left -= delta
	if _pending.left <= 0.000001:
		var strike := _pending
		_pending = {}
		_burst(p,"comet",strike,strike.power,strike.victim.get_ref())

## 重击的停顿与震屏沿用技能档。中性爆震只判定一次，不附带触发技能的属性、异常或职业资源。
static func _burst(p: Player, id: String, strike: Dictionary, power: int, target: Monster) -> void:
	var fx := FxDB.effect("brace" if id == "rift" else "noon")
	var duration := float(fx.frames)/float(fx.fps)
	var impact: Dictionary = SkillDB._impacts.get("heavy",{})
	var blast := AttackDef.make({"kind":AttackDef.Kind.FIELD,"skill":strike.skill,"magic":strike.magic,
		"radius":Vector2(RuneWords.param(id,"radius"),RuneWords.param(id,"depth")),
		"branch":true,"affix_hit":true,"pulse_only":true,"damage":power,"impact":impact,
		"hitstop":impact.get("stop",0.0),"knockback":0.0,"stun":0.10,"field_time":duration,"interval":duration+1.0,"visual":fx})
	var field := Field.open(p.arena,p,blast,strike.center)
	var box := Necklace.NeutralHit.new(p,blast,field)
	box.once = true
	box.area = true
	field.hitboxes[0] = box
	if id == "comet" and strike.base != p.base_proc.source(p,id):
		p.arts.triggered.emit("word",{"id":id,"skill":strike.skill})
	else:
		_note(p,id,strike.skill,strike.center,target)
