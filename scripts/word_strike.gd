class_name WordStrike
extends RefCounted
## 白装符文之语的命中效果。只采集原生直击前的状态，扣血后才结算。
## 触发冷却按词独立，换装不能刷新。坠星锁定命中时的地面坐标，不持有受害者节点。
const CONTAGIOUS := ["poison", "burn", "bleed"]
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

static func _note(p: Player, id: String, skill: String) -> void:
	p.arts.triggered.emit("word",{"id":id,"skill":skill})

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
	var spring := _power(p,"spring") if not target.ailments.is_empty() else 0
	var plague := _power(p,"plague") if not target.ailments.is_empty() else 0
	var comet := _power(p,"comet") if airborne and _pending.is_empty() else 0
	if spring <= 0 and plague <= 0 and comet <= 0:
		return {}
	var kinds: Array[String] = []
	if plague > 0:
		for key: String in CONTAGIOUS:
			if target.has_ailment(key):
				kinds.append(key)
	return {"spring":spring,"plague":plague,"comet":comet,"kinds":kinds,
		"origin":target.global_position,"magic":move.magic,"skill":move.skill}

func landed(p: Player, target: Monster, snapshot: Dictionary) -> void:
	if snapshot.is_empty() or _room != p.arena or p.is_dead() or p.input_locked:
		return
	if snapshot.spring > 0 and p.mp < p.max_mp:
		p.mp = minf(p.max_mp,p.mp + ceili(p.max_mp*snapshot.spring/100.0))
		_consume("spring")
		_note(p,"spring",snapshot.skill)
	for key: String in snapshot.kinds:
		var other := _nearest(p,target,snapshot.origin,key)
		if other == null:
			continue
		# 只对最近一名合适的目标掷一次抗性。抵抗成功也不换另一种异常或换人再掷。
		_consume("plague")
		var seconds := RuneWords.param("plague","duration_ms") / 1000.0
		if GearAilments._inflict(p,other,key,seconds,snapshot.plague):
			_note(p,"plague",snapshot.skill)
		break
	if snapshot.comet > 0:
		_consume("comet")
		_pending = {"center":snapshot.origin,"skill":snapshot.skill,"magic":snapshot.magic,
			"power":snapshot.comet,"left":RuneWords.param("comet","delay_ms")/1000.0}
		FxDB.spawn(_room,_room.to_local(snapshot.origin)-Vector2(0,44),"glint")

## 同种异常不覆盖，按异常的物理 / 魔法类型判断护盾。完全免疫者不参与选取。
static func _nearest(p: Player, source: Monster, center: Vector2, key: String) -> Monster:
	var radius := RuneWords.param("plague","range")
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
		_burst(p,strike)

## 重击的停顿与震屏沿用技能档。中性爆震只判定一次，不附带触发技能的属性、异常或职业资源。
static func _burst(p: Player, strike: Dictionary) -> void:
	var fx := FxDB.effect("noon")
	var duration := float(fx.frames)/float(fx.fps)
	var impact: Dictionary = SkillDB._impacts.get("heavy",{})
	var blast := AttackDef.make({"kind":AttackDef.Kind.FIELD,"skill":strike.skill,"magic":strike.magic,
		"radius":Vector2(RuneWords.param("comet","radius"),RuneWords.param("comet","depth")),
		"branch":true,"affix_hit":true,"pulse_only":true,"damage":strike.power,"impact":impact,
		"hitstop":impact.get("stop",0.0),"knockback":0.0,"stun":0.10,"field_time":duration,"interval":duration+1.0,"visual":fx})
	var field := Field.open(p.arena,p,blast,strike.center)
	var box := Necklace.NeutralHit.new(p,blast,field)
	box.once = true
	box.area = true
	field.hitboxes[0] = box
	_note(p,"comet",strike.skill)
