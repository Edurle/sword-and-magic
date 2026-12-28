class_name GearLinks
extends RefCounted
## 只接受原生首领附伤的实击。窗口记在受击者身上，换房和换装使旧攻击及旧窗口失效。
## 共用冷却按人物计，不随装备或房间刷新。每次施放至多接一次，追加的攻击不再开窗。
signal completed(kind: String, reward: String)
var routes: Array[Dictionary] = []
var _epoch := 0
var _ready := 0

func rebuild(inv: Inventory) -> bool:
	var next := GearLinkDB.pairs(inv, null)
	if next == routes:
		return false
	routes = next
	return true

func reset() -> void:
	_epoch += 1

func seed_for(move: AttackDef, item: String) -> Dictionary:
	if move.gear_cast.is_empty() or move.branch or Engine.get_physics_frames() < _ready:
		return {}
	for pair in routes:
		if pair.first == item:
			return {"epoch":_epoch, "item":item, "seen":{}}
	return {}

## 同一附伤的多次震爆、穿透和折返对同一敌人只记第一次。后续技能必须在命中之后才出手。
func landed(p: Player, hit: AttackDef, foe: Monster, serial: int) -> void:
	var stamp := hit.link_seed
	var now := Engine.get_physics_frames()
	if not hit.branch or stamp.get("epoch", -1) != _epoch or now < _ready or not _eligible(p, foe):
		return
	var id := foe.get_instance_id()
	if stamp.seen.has(id):
		return
	stamp.seen[id] = true
	if not _current(p, foe):
		foe.gear_window = {"owner":p, "epoch":_epoch, "sources":{}}
	var sources: Dictionary = foe.gear_window.sources
	sources[stamp.item] = {"skill":hit.skill, "after":serial, "start":p.global_position,
		"until":now + GearLinkDB.window() * Engine.physics_ticks_per_second}

static func _eligible(p: Player, foe: Monster) -> bool:
	return is_instance_valid(p) and not p.is_dead() and not p.input_locked and p.arena != null and foe.arena == p.arena and p.team != foe.team and not foe.is_dead() and not foe.is_gone()

func _current(p: Player, foe: Monster) -> bool:
	var mark := foe.gear_window
	return mark.get("epoch", -1) == _epoch and mark.owner == p and _eligible(p, foe)

## 提示和结算共用优先级。提示时不消耗记录；允许在条件还差浮空或距离时给出准备提示。
func _pick(p: Player, foe: Monster, move: AttackDef, airborne: bool, broken: bool) -> Dictionary:
	if not _current(p, foe):
		return {}
	var now := Engine.get_physics_frames()
	var pending := {}
	for pair in routes:
		var mark: Dictionary = foe.gear_window.sources.get(pair.first, {})
		if mark.is_empty() or mark.until <= now:
			continue
		if move != null and (move.skill == mark.skill or move.gear_cast.serial <= mark.after):
			continue
		var ready := true
		if pair.kind == "hunt":
			ready = airborne or broken
		elif pair.kind == "echo":
			ready = p.global_position.distance_to(mark.start) >= GearLinkDB.step()
		if ready:
			return {"kind":pair.kind, "first":pair.first, "second":pair.second, "mark":mark, "ready":true}
		if move == null and pending.is_empty():
			pending = {"kind":pair.kind, "second":pair.second, "mark":mark, "ready":false}
	return pending

static func prompt(foe: Monster) -> Dictionary:
	var owner: Variant = foe.gear_window.get("owner")
	if not is_instance_valid(owner):
		return {}
	return owner.arts.links._pick(owner, foe, null, foe.is_airborne(), foe.break_left() > 0)

## 返回本次技能额外削韧，交回战斗判定使用当前目标，不能写回共享的 AttackDef。
func close(p: Player, move: AttackDef, foe: Monster, airborne: bool, broken: bool) -> int:
	if move.branch or move.gear_cast.is_empty() or move.gear_cast.get("linked", false) or foe.gear_window.is_empty():
		return 0
	var now := Engine.get_physics_frames()
	if now < _ready:
		return 0
	var choice := _pick(p, foe, move, airborne, broken)
	if choice.is_empty():
		return 0
	var kind: String = choice.kind
	var spec := GearLinkDB.rule(kind)
	move.gear_cast.linked = true
	_ready = now + GearLinkDB.cooldown() * Engine.physics_ticks_per_second
	reset()
	if kind == "flow":
		p.arts.refund_cooldown(p.skills, choice.mark.skill, int(spec.refund))
		FxDB.spawn(p.arena, p.arena.to_local(p.global_position) - Vector2(0,99), spec.fx, p.facing)
	else:
		var hit := spec.duplicate()
		hit.item = choice.second
		hit.effect = {"hunt":"track", "rise":"burst", "echo":"replay"}[kind]
		hit.beats = 2 if kind == "hunt" else 1
		hit.pull = 0
		hit.lift = spec.get("lift", 0)
		TrophyPulse.begin(p, move, foe, hit)
	p.arts.triggered.emit("link", {"key":kind, "item":choice.first, "other":choice.second, "skill":move.skill, "opener":choice.mark.skill})
	completed.emit(kind, p.link_reward(move))
	return 1 if kind == "rise" and move.poise > 0 else 0
