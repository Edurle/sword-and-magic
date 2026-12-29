class_name SteamRelics
extends RefCounted
## 过热计时在通过所有施放门槛之后才可扣除。强制过热仍走职业原有的满温事件。
static func _attack(def: SkillDef) -> bool:
	return def.owner_class == "steamwright" and def.type == SkillDef.Type.ATTACK

static func burn(chart: StarBook, def: SkillDef) -> float:
	if not _attack(def) or def.quench or def.discharge or def.costs_special():
		return 0.0
	return chart.legend("redline").get("burn_ms",0)/1000.0

static func available(p: Player, def: SkillDef) -> bool:
	if not p.is_overheated() or def.quench:
		return p.is_overheated() == def.quench
	var seconds := burn(p.stars,def)
	return seconds > 0 and p.overheat_left() > seconds

static func _apply(chart: StarBook, def: SkillDef, motion: AttackDef, left: float) -> String:
	if not _attack(def):
		return ""
	var id := "condenser" if def.quench else "backfire" if def.discharge else "redline"
	var rule := chart.legend(id)
	if rule.is_empty():
		return ""
	if id == "redline":
		var seconds := burn(chart,def)
		if seconds == 0 or left <= seconds:
			return ""
	var percent := int(rule.get("power",rule.percent))
	for part: AttackDef in [motion]+motion.segments:
		if part.damage > 0:
			part.damage = maxi(1,roundi(part.damage*percent/100.0))
	return id

static func preview(p: Player, def: SkillDef, motion: AttackDef, chart: StarBook) -> void:
	_apply(chart,def,motion,p.overheat_left())

static func cast(p: Player, def: SkillDef, motion: AttackDef, heat_before: float) -> void:
	var id := _apply(p.stars,def,motion,heat_before)
	match id:
		"backfire":
			p.special = p.max_special
		"redline":
			p._overheat_left -= burn(p.stars,def)
		"condenser":
			var seconds := heat_before*int(p.stars.legend(id).percent)/100.0
			for other: SkillDef in SkillDB.skills():
				if not _attack(other) or other.quench:
					continue
				var left := p.skills.cooldown_left(other.id)
				if left > 0:
					p.skills.set_cooldown(other.id,p.skills.cooldown_total(other.id),maxf(0.0,left-seconds))
		_:
			return
	p.relic_triggered.emit(id)
