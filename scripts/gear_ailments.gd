class_name GearAilments
extends RefCounted
## 直接攻击技能施加异常。每次施放只有一次机会，每种异常独立冷却，同类装备不叠算。
## 普攻末段或重击引发反应，另两段普攻给感电蓄能。反应只读本人施加且尚未到期的层。
## before_hit 记录受击前的控制（挑飞会直接解冻），landed 只在扣血且未被盾拦住后处理。
var active := {}
var _ready := {}
var _epoch := 0

func rebuild(inv: Inventory) -> bool:
	var worn := GearAilmentDB.loadout(inv)
	if worn == active:
		return false
	active = worn
	return true

func reset() -> void:
	_epoch += 1

func prepare_basic(move: AttackDef, finish: bool) -> void:
	if not active.is_empty():
		move.reaction = {"epoch":_epoch, "finish":finish, "used":false, "charged":{}}

static func _valid(p: Player, foe: Monster) -> bool:
	return is_instance_valid(p) and not p.is_dead() and not p.input_locked and p.arena != null and p.arena == foe.arena and p.team != foe.team and not foe.is_gone()

static func _layer(p: Player, foe: Monster, key: String) -> Dictionary:
	if not foe.ailments.has(key):
		return {}
	for layer: Dictionary in foe.ailments[key].layers:
		if layer.source == p and layer.left > AilmentDB.EPS and not layer.get("spent",false):
			return layer
	return {}

func holds_ice(p: Player, target: Entity) -> bool:
	return active.has("freeze") and target is Monster and not _layer(p,target,"freeze").is_empty()

## 名牌和命中共用选择顺序，优先短暂的冻结；霜冻只有冰冻不在时才能结算。
func choice(p: Player, foe: Monster) -> Dictionary:
	if active.is_empty() or foe.is_dead() or not _valid(p,foe):
		return {}
	for kind: String in GearAilmentDB.ORDER:
		if not active.has(kind):
			continue
		var key := "frost" if kind == "freeze" and not foe.is_frozen() else kind
		var layer := _layer(p, foe, key)
		if layer.is_empty():
			continue
		if layer.has("tick") and (layer.per_tick <= 0 or foe.ticks_left(layer) == 0):
			continue
		if AilmentDB.ailment(key).magic and foe.has_shield(CharacterDB.Shield.MAGIC):
			continue
		return {"kind":kind, "key":key, "layer":layer, "boost":active[kind].boost}
	return {}

func before_hit(p: Player, move: AttackDef, foe: Monster) -> Dictionary:
	var tag := move.reaction
	if move.branch or tag.is_empty() or tag.epoch != _epoch or tag.used or not tag.finish:
		return {}
	return choice(p,foe)

## 优先补未挂的状态；被免疫和抗性挡下同样消耗该次施放，不能靠一片持续区域反复掷。
func on_skill(p: Player, move: AttackDef, foe: Monster) -> void:
	if active.is_empty() or move.gear_cast.get("afflicted",false) or foe.is_dead() or not _valid(p,foe):
		return
	move.gear_cast.afflicted = true
	var now := Engine.get_physics_frames()
	for kind: String in GearAilmentDB.ORDER:
		if not active.has(kind) or not active[kind].source or now < _ready.get(kind,0) or foe.ailments.has(kind):
			continue
		var r := GearAilmentDB.rule(kind)
		var key := kind
		if kind == "freeze" and (not foe.can_take_ailment(AilmentDB.ailment(kind)) or foe.control_protected(p)):
			key = "frost"
			if foe.ailments.has(key):
				continue
		_ready[kind] = now + roundi(r.cooldown * Engine.physics_ticks_per_second)
		if _inflict(p,foe,key,r.time,r.get("damage",0)):
			p.arts.triggered.emit("inflict", {"key":key, "family":kind, "skill":move.skill, "cooldown":r.cooldown})
		return

static func _inflict(p: Player, foe: Monster, key: String, time: float, power := 0.0) -> bool:
	var spec := {"kind":key, "time":time, "chance":100.0}
	if power > 0:
		spec.damage = power
	if not foe.try_ailment(spec,p):
		return false
	p.battle.ailment_applied.emit(foe,key,p)
	return true

func _charge(p: Player, move: AttackDef, foe: Monster) -> void:
	if not active.has("shock") or move.reaction.charged.has(foe.get_instance_id()):
		return
	var layer := _layer(p, foe, "shock")
	if not layer.is_empty() and not foe.has_shield(CharacterDB.Shield.MAGIC):
		var cap := int(GearAilmentDB.rule("shock").charges)
		layer.charge = mini(cap, int(layer.get("charge",0)) + 1)
		move.reaction.charged[foe.get_instance_id()] = true

static func charge(pick: Dictionary) -> int:
	var initial := 1 if pick.boost else 0
	return mini(int(GearAilmentDB.rule("shock").charges),initial + int(pick.layer.get("charge",0)))

## 一次出手只结算首个可用目标。直击致死时仍可从原地点传毒或转咒。
func landed(p: Player, move: AttackDef, foe: Monster, pick: Dictionary) -> void:
	var tag := move.reaction
	if tag.is_empty() or tag.epoch != _epoch or tag.used or move.branch or not _valid(p,foe):
		return
	if not tag.finish:
		_charge(p,move,foe)
		return
	if pick.is_empty() or (foe.is_dead() and pick.kind not in ["poison","curse"]):
		return
	var kind: String = pick.kind
	var r := GearAilmentDB.rule(kind)
	var boost: bool = pick.boost
	match kind:
		"bleed":
			if not foe.settle_bleed(pick.layer, r.bonus):
				return
			if boost and not foe.is_dead():
				_inflict(p,foe,"armor_break",r.break_time)
		"poison":
			if not _pass_on(p,foe,pick,r):
				return
			if boost:
				pick.layer.spent = true
			else:
				foe.consume_layer(kind,pick.layer)
		"curse":
			var sent := _pass_on(p,foe,pick,r)
			var broken := not foe.is_dead() and _inflict(p,foe,"armor_break",r.break_time)
			if not sent and not broken:
				return
			foe.consume_layer(kind,pick.layer)
		"freeze", "shock":
			# 重击本身可能已解冻。只取命中时记录的那一层，不碰本击新上的状态。
			foe.consume_layer(pick.key,pick.layer)
			var cold := kind == "freeze"
			var power: int = int(r.chill_power if pick.key == "frost" else r.power)
			TrophyPulse.begin(p,move,foe,{"effect":"burst" if cold else "track", "item":"",
				"delay":r.delay, "fx":r.fx, "power":power, "lift":r.lift if cold and boost else 0,
				"pull":0, "beats":1 if cold else 1 + charge(pick)})
	tag.used = true
	if kind not in ["freeze","shock"]:
		_flash(foe,r.fx)
	p.arts.triggered.emit("reaction", {"key":kind, "boost":boost})
	p.arts.feedback.emit(GearAilmentDB.title(kind))

static func _flash(foe: Monster, fx: String) -> void:
	FxDB.spawn(foe.arena,foe.arena.to_local(foe.global_position) - Vector2(0,82),fx,1)

## 采用横向与纵深各自的半径，近者先尝试。已带同种异常的敌人不刷新，免疫者不占名额。
static func _pass_on(p: Player, origin: Monster, pick: Dictionary, rule: Dictionary) -> bool:
	var candidates: Array[Monster] = []
	var span := Vector2(rule.reach,rule.depth)
	var kind: String = pick.kind
	for e in p.battle.entities:
		var m := e as Monster
		if m == null or m == origin or not _valid(p,m) or m.is_dead() or m.is_invincible() or m.ailments.has(kind):
			continue
		if ((m.global_position - origin.global_position) / span).length_squared() <= 1.0:
			candidates.append(m)
	candidates.sort_custom(func(a: Monster,b: Monster) -> bool:
		return a.global_position.distance_squared_to(origin.global_position) < b.global_position.distance_squared_to(origin.global_position))
	var sent := 0
	for m in candidates:
		if not _inflict(p,m,kind,pick.layer.left,rule.get("damage",0)):
			continue
		if kind == "poison":
			# 保持原来的跳伤节拍，新目标按其防御重新算伤害。毒雾不能再分裂。
			var layer := _layer(p,m,kind)
			layer.tick = pick.layer.tick
			layer.spent = true
		elif pick.boost:
			_inflict(p,m,"armor_break",rule.break_time)
		_flash(m,rule.fx)
		sent += 1
		if sent >= rule.get("targets",1):
			break
	return sent > 0
