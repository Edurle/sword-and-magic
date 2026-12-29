class_name PactSplit
extends RefCounted
## 散射在手动技能完成分段后逐段改型。三条路线由 Projectile 共用一次凝神，每程每个目标只中一次。
## spread 已由装备、空战或符文给出的段保留原扇面和威力；星盘叠响与连翎分出的每拍独立计算。
static func apply(p: Player, motion: AttackDef) -> bool:
	var percent := int(p.stat_bonuses.get("pact_split", 0))
	if percent <= 0 or motion.skill.is_empty():
		return false
	var slope := PactAffixes.slope()
	if slope <= 0.0:
		return false
	var changed := false
	for shot: AttackDef in [motion] + motion.segments:
		if shot.kind != AttackDef.Kind.SHOT or shot.damage <= 0 or shot.spread > 0.0:
			continue
		if shot.branch or shot.returned or shot.skill != motion.skill:
			continue
		shot.spread = slope
		shot.damage = maxi(1, roundi(shot.damage * percent / 100.0))
		changed = true
	return changed

## 技能提示复用试算，空串表示本次没有可分裂的段。
static func preview(p: Player, def: SkillDef) -> String:
	if def == null or def.type != SkillDef.Type.ATTACK or not p.stat_bonuses.has("pact_split"):
		return ""
	var plan := StarText.project(p, def, p.stars.form_for(def.id), p.stars.mods(p.stat_bonuses))
	return StarText.hits(plan.motion) if plan.split else ""
