class_name ArtisanRunes
extends RefCounted
## 蒸汽师和女巫师的职业符文。适配条件由 RuneDB 校验，伤害由 RuneMotion 统一处理。
## 余温在扣费后结算，其余资源变化等到真正出手。对印与回墨排在技能和传奇珠宝的产印之后。
const OPPOSITE := {
	AttackDef.Element.FIRE: AttackDef.Element.ICE, AttackDef.Element.ICE: AttackDef.Element.FIRE,
	AttackDef.Element.LIGHT: AttackDef.Element.DARK, AttackDef.Element.DARK: AttackDef.Element.LIGHT,
}

## normal 已计入装备与技能自身的升温。散热只取消升温，原有的施放费用照扣。
static func heat(def: SkillDef, rule: Dictionary, normal: float) -> float:
	if def.quench or def.discharge:
		return 0.0
	match rule.get("id", ""):
		"kiln": return normal + float(rule.amount)
		"vent": return 0.0
	return normal

## 装备已有的重启温度高于下限时不补温，也不刷新衰减计时。
static func after_spend(p: Player, rule: Dictionary) -> void:
	if rule.get("id") == "bank":
		p.gain_special(float(rule.amount) - p.special)

## 只改本招的施放门槛。留白页仍按职业原始门槛取走队首纹章。
static func need(p: Player, rule: Dictionary) -> int:
	var normal := p.burst_need()
	return maxi(1, normal - int(rule.amount)) if rule.get("id") == "primer" else normal

## ink 是按下时实际消耗的第一枚属性。镜墨可能从队尾取色，爆发时的组合也不能还原先后。
static func release(p: Player, def: SkillDef, rule: Dictionary, ink: int) -> void:
	match rule.get("id", ""):
		"vent":
			if not p.is_overheated():
				p.spend_special(minf(p.special, float(rule.amount)))
		"spectrum":
			p.gain_sigil(OPPOSITE[def.elements[0]] - 1)
		"cycle":
			if ink != AttackDef.Element.NONE:
				p.gain_sigil(ink - 1)
