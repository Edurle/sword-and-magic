class_name SurgeArea
extends RefCounted
## 背水按本次施放付费后的生命比例判定，不在命中时重新读血量。只增大纵深，保持横向、离地高度和伤害。
## 试配符文和另一本星盘时，预扣候选的血契和舍命费用，不消耗资源。

static func _low(p: Player, remaining: int) -> bool:
	return remaining > 0 and remaining * 100 <= p.max_hp * GearDB.surge_rule("hp_pct")

static func active(p: Player, def: SkillDef, rune_override := "@", chart: StarBook = null) -> bool:
	if p.stat_bonuses.get("surge_area", 0) <= 0 or not PactAffixes._damaging(def):
		return false
	if chart == null or chart == p.stars:
		return _low(p, p.hp - p.hp_cost(def, rune_override))
	var price := PactAffixes.life(p.stat_bonuses, def, p.max_hp)
	var blood := chart.rule("blood")
	if not blood.is_empty() and chart.form_for(def.id) != "":
		price += ceili(p.mana_price(def, rune_override) * blood.percent / 100.0)
	return _low(p, p.hp - price)

## preview 为空时来自已付费的真实施放，其余来自 StarText 的候选试算。
static func apply(p: Player, motion: AttackDef, preview: SkillDef = null, rune_override := "@", chart: StarBook = null) -> bool:
	var percent := int(p.stat_bonuses.get("surge_area", 0))
	if percent <= 0 or motion.skill == "" or motion.branch or motion.returned:
		return false
	var ready := _low(p, p.hp) if preview == null else active(p, preview, rune_override, chart)
	if not ready:
		return false
	var factor := 1.0 + percent / 100.0
	var changed := false
	for hit: AttackDef in [motion] + motion.segments:
		if hit.skill != motion.skill or hit.branch or hit.returned or hit.damage <= 0 or hit.kind == AttackDef.Kind.SUMMON:
			continue
		if hit.kind == AttackDef.Kind.FIELD:
			hit.radius.y *= factor
			hit.visual = BuildMotion._resized(hit.visual, Vector2(1.0, factor))
			hit.fx = BuildMotion._resized(hit.fx, Vector2(1.0, factor))
		else:
			# HitArea 也可能由模板或另一段持有。矩形朝两侧延展，圆以原中心变为纵向椭圆。
			var base := hit.ground_area()
			var depth := base.size.y * factor
			if base.shape == HitArea.Shape.RECT:
				hit.area = HitArea.rect(base.offset.x, base.offset.y + (base.size.y - depth) * 0.5, base.size.x, depth)
			else:
				hit.area = HitArea.ellipse(base.offset.x, base.offset.y, base.size.x, depth)
		changed = true
	return changed
