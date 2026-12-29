class_name BaseAttack
extends RefCounted
## 白装武器的底材追击。触发资格和冷却由 BaseProc 管；只保存触发时的位置、朝向、装备和伤害，
## 不保留怪物节点。出血直接走异常判定，其余在物理帧开头放出独立的一拍，避免在命中循环里递归。
const PULSES := ["aftercut", "line", "lift", "gather", "twin"]
var _pending: Array[Dictionary] = []

func clear() -> void:
	_pending.clear()

func fire(p: Player, rule: Dictionary, power: int, skill: String, center: Vector2, target: Monster, word: String) -> bool:
	if p.is_dead() or p.input_locked or p.arena == null or power <= 0 or word.is_empty():
		return false
	if rule.is_empty() or p.base_proc.active.get(rule.id,"") != word:
		return false
	if rule.effect == "bleed":
		if not is_instance_valid(target) or not GearAilments._valid(p,target) or target.is_dead() \
				or target.has_ailment("bleed") or target.has_shield(CharacterDB.Shield.PHYSICAL):
			return false
		return GearAilments._inflict(p,target,"bleed",rule.duration_ms/1000.0,power)
	if rule.effect not in PULSES or not center.is_finite() or not FxDB.has(rule.fx):
		return false
	var direction := int(signf(center.x-p.global_position.x))
	var delay := int(rule.delay_ms)/1000.0
	_pending.append({"room":p.arena,"piece":p.inventory.equipped.get("weapon"),"word":word,
		"rule":rule,"power":power,"skill":skill,"center":center,"direction":direction if direction != 0 else p.facing,
		"left":delay,"beats":2 if rule.effect == "twin" else 1})
	return true

func advance(p: Player, delta: float) -> void:
	if _pending.is_empty():
		return
	if p.arena == null or p.input_locked or p.is_dead():
		clear()
		return
	for i in range(_pending.size()-1,-1,-1):
		var strike := _pending[i]
		if strike.room != p.arena or p.inventory.equipped.get("weapon") != strike.piece \
				or p.base_proc.active.get(strike.rule.id,"") != strike.word:
			_pending.remove_at(i)
			continue
		strike.left -= delta
		# 余量留给下一拍，避免在非整数帧的间隔上逐拍漂移。
		while strike.left <= 0.000001 and strike.beats > 0:
			_release(p,strike)
			strike.beats -= 1
			strike.left += int(strike.rule.delay_ms)/1000.0
		if strike.beats <= 0:
			_pending.remove_at(i)

## 原图可能含施法者到技能落点的横向偏移。这里已有命中点，局部居中，保留垂直位置。
## 贯穿用单向长条，图与判定都随出手方向翻转；避免改写 FxDB 中共享的原图配置。
static func _release(p: Player, strike: Dictionary) -> void:
	var rule: Dictionary = strike.rule
	var fx := FxDB.effect(rule.fx).duplicate()
	var size := Vector2(rule.radius,rule.depth)
	var duration := Art.length(fx)
	var impact: Dictionary = SkillDB._impacts.get("heavy" if rule.effect in ["lift","twin"] else "light",{})
	var move := AttackDef.make({"kind":AttackDef.Kind.FIELD,"skill":strike.skill,"magic":false,
		"damage":strike.power,"radius":size,"knockback":0.0,"stun":0.08,"impact":impact,
		"hitstop":impact.get("stop",0.0),"branch":true,"affix_hit":true,"pulse_only":true,
		"field_time":duration,"interval":duration+1.0})
	fx.offset = Vector2(0,fx.offset.y)
	match rule.effect:
		"line":
			move.area = HitArea.rect(0,-size.y,size.x,2*size.y)
			fx.offset = Vector2(size.x/2,-size.y)
			fx.scale = Vector2(size.x,2*size.y) / fx.frame
			fx.facing = true
		"lift": move.launch = rule.force
		"gather": move.pull = rule.force
	move.visual = fx
	var field := Field.open(p.arena,p,move,strike.center)
	field.height = 0
	field.facing = strike.direction
	if field._visual != null:
		field._visual.set_facing(field.facing)
	var box := Necklace.NeutralHit.new(p,move,field)
	box.area = true
	box.once = true
	field.hitboxes[0] = box
