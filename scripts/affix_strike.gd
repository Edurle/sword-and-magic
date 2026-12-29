class_name AffixStrike
extends RefCounted
## 散件回响在技能首段实际放出后计时。暴击追技只认无盾、实际扣血的近战或弹道直击。
## 两者使用触发时的有效等级、原生攻击形态与技能伤害加成，无需重新走施法或接招。
## 延迟结束时从人物此刻的位置和朝向发出。多段追技保留原节奏，换房和训练重置不带过去。
var _pending: Array[Dictionary] = []
var _left := 0.0

func clear() -> void:
	_pending.clear()
	_left = 0.0

## 用新的攻击实例，避免继承原技能的星盘分段、职业回报和装备印记。
static func _copy(p: Player, id: String, percent: int) -> AttackDef:
	var rank := p.skills.effective_rank(id)
	if rank <= 0 or percent <= 0:
		return null
	var def := SkillDB.skill(id)
	if def == null or def.type != SkillDef.Type.ATTACK:
		return null
	var first := SkillDB.attack(def, rank, p.skill_damage_scale(id))
	for part: AttackDef in [first] + first.segments:
		if part.kind not in [AttackDef.Kind.MELEE, AttackDef.Kind.SHOT] or part.damage <= 0:
			return null
		part.damage = maxi(1, roundi(part.damage * percent / 100.0))
		part.branch = true
		part.affix_hit = true
		part.aim_gain = 0
		part.finish = {}
		part.hitstop = 0.0
	return first

## 原招分为多段也只给首段挂一份。读条或前摇被中断时，没有段落放出，也不会启动倒计时。
static func arm(p: Player, first: AttackDef) -> void:
	if not p.stat_bonuses.has("art_echo") or first.branch or first.skill.is_empty():
		return
	if first.skill == ArtAffixes.target("art_echo", p.stars.jewels.job):
		first.affix_echo = _copy(p, first.skill, ArtAffixes.power(p.stat_bonuses, "art_echo"))

func critical(p: Player, hit: Hitbox) -> void:
	var move := hit.def
	if _left > 0.0 or not p.stat_bonuses.has("art_crit") or move.branch or move.returned or hit.area \
			or move.pulse_only or move.kind not in [AttackDef.Kind.MELEE, AttackDef.Kind.SHOT] \
			or hit.action.get("pursued", false) or p.is_dead() or p.input_locked:
		return
	var id := ArtAffixes.target("art_crit", p.stars.jewels.job)
	if id.is_empty() or id == move.skill:
		return
	var follow := _copy(p, id, ArtAffixes.power(p.stat_bonuses, "art_crit"))
	if follow == null:
		return
	if not hit.action.is_empty():
		hit.action.pursued = true
	_left = ArtAffixes.cooldown()
	queue(p, follow)

func queue(p: Player, first: AttackDef) -> void:
	for part: AttackDef in [first] + first.segments:
		_pending.append({"move": part, "arena": p.arena, "left": ArtAffixes.delay() + part.active_from - first.active_from})

func advance(p: Player, delta: float) -> void:
	_left = maxf(0.0, _left - delta)
	if _pending.is_empty():
		return
	for i in range(_pending.size() - 1, -1, -1):
		var step := _pending[i]
		var part: AttackDef = step.move
		if p.arena == null or step.arena != p.arena or p.input_locked or p.is_dead() or not p.skills.is_learned(part.skill):
			_pending.remove_at(i)
			continue
		step.left -= delta
		if step.left <= 0.0:
			_pending.remove_at(i)
			p._release(part)
