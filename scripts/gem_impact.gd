class_name GemImpact
extends RefCounted
## 双珠共鸣作用于星盘改型、职业传奇处理完的本次动作。牵引和增伤只改最后一段原生直击。
## 接力的所有判定共用一份施放记录，只在首次无盾扣血时尝试推进其他绑定技能的冷却。

static func _direct(hit: AttackDef) -> bool:
	return not hit.skill.is_empty() and hit.damage > 0 and hit.kind in [AttackDef.Kind.MELEE,AttackDef.Kind.SHOT] \
		and not hit.branch and not hit.returned and not hit.pulse_only

static func apply(move: AttackDef, bond: Dictionary) -> void:
	if bond.is_empty() or move == null or not _direct(move):
		return
	var cast := {"kind":bond.kind,"value":int(bond.value)}
	var last := move
	for hit: AttackDef in [move]+move.segments:
		if hit.skill != move.skill or not _direct(hit):
			continue
		last = hit
		if bond.kind == "relay":
			hit.bond_cast = cast
	match bond.kind:
		"pull":
			# 沿用内勾的贴身保护与霸体判定。星缚的定身及其他异常保持原样。
			last.launch = 0.0
			last.down = 0.0
			last.hook = true
			last.knockback = float(bond.pull_speed)
			last.stun += cast.value/1000.0
		"burst":
			last.damage = roundi(last.damage*(100.0+cast.value)/100.0)
			var def := SkillDB.skill(move.skill)
			if def != null and def.owner_class == "warrioress":
				last.poise += int(bond.poise)
		_:
			return
	last.bond_cast = cast

## BattleSpace 已排除打在盾上和未扣血的情况。清空共享记录不会改变后续目标受到的牵引与伤害。
static func landed(p: Player, hit: AttackDef) -> void:
	if hit.bond_cast.is_empty() or not _direct(hit):
		return
	var kind: String = hit.bond_cast.kind
	var value: int = hit.bond_cast.value
	hit.bond_cast.clear()
	if kind == "relay":
		var advanced := false
		for skill: String in p.stars.bindings.values():
			var left := p.skills.cooldown_left(skill)
			if skill != hit.skill and left > 0.0:
				p.skills.set_cooldown(skill,p.skills.cooldown_total(skill),maxf(0.0,left-value/1000.0))
				advanced = true
		if not advanced:
			return
	p.bond_triggered.emit(kind,value)
