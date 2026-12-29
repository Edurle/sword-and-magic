class_name RuneText
extends RefCounted
## 读数以角色当前装备与星盘为准，飞行物分路共享命中，因此只列一次倍率。持续区域每段列每拍倍率。
static func lines(id: String) -> PackedStringArray:
	var r := RuneDB.rule(id)
	if r.is_empty():
		return PackedStringArray()
	if r.has("job"):
		return JobRuneText.lines(r)
	var gain := ""
	var cost := I18n.f("Each hit retains %d%% power.",[int(r.power)])
	match id:
		"bloom":
			gain = I18n.f("Expand hit width and depth by %d%%.",[int(r.size)-100])
		"fan":
			gain = I18n.t("Fire in three lanes. Overlapping shots hit once per pass.")
		"twin":
			gain = I18n.t("Split the last strike in two. The final hit keeps its control effects.")
			cost = I18n.f("Each copy deals %d%% of the original final hit.",[int(r.power)])
		"tempo":
			gain = I18n.f("Pulse interval −%d%%. Duration stays the same.",[100-int(r.interval)])
			cost = I18n.f("Repeated pulses retain %d%% power each.",[int(r.power)])
		"pursuit":
			gain = I18n.f("Airborne damage bonus +%d%% against targets already aloft.",[int(r.aerial)])
		"surge":
			gain = I18n.f("Hit power +%d%%.",[int(r.power)-100])
			cost = I18n.f("MP cost +%d%% before Blood pact converts it to HP.",[int(r.mana)-100])
		"haste":
			gain = I18n.f("Cooldown −%d%% before the cap and Reversing sand.",[100-int(r.cooldown)])
	return PackedStringArray([gain,cost])

static func sample(p: Player, def: SkillDef, id: String) -> Dictionary:
	var form := p.stars.form_for(def.id)
	var motion: AttackDef = StarText.project(p,def,form,p.stars.mods(p.stat_bonuses),p.stars,id).motion
	var times := p.skills.timing(def,p.stars,id)
	var life := p.hp_cost(def,id)
	var paid := "%d HP" % life if life else "%d MP" % p.mp_cost(def,id)
	if life > 0 and p.mp_cost(def,id) > 0:
		paid += " + %d MP" % p.mp_cost(def,id)
	var area := motion.ground_area()
	var timing := I18n.f("%s s",[I18n.num(times.cooldown,2)])
	if times.charge > 0.0:
		timing += "   /   "+I18n.f("%s s",[I18n.num((def.cast_time+times.charge)/p._speed_of(def,id),2)])
	var field := motion.kind == AttackDef.Kind.FIELD
	var shot := motion.kind == AttackDef.Kind.SHOT
	var size := area.world_rect(Vector2.ZERO,1).size
	var reach := "%d × %d" % [roundi(size.x),roundi(size.y)]
	if shot:
		var lanes := Projectile.slopes(motion).size()
		reach = I18n.f("1 lane   ·   %d px",[roundi(motion.range)]) if lanes == 1 else I18n.f("%d lanes   ·   %d px",[lanes,roundi(motion.range)])
		if motion.spread > 0.0:
			reach += "   ±"+I18n.num(rad_to_deg(atan(motion.spread)),1)+"°"
	elif field and motion.field_time > motion.interval:
		reach += "    /    "+I18n.f("%s s",[I18n.num(motion.interval,3)])
	var aerial := 1.0+(CharacterDB.aerial_bonus()+motion.aerial)/100.0
	return {"air":I18n.num(aerial,2),"power":StarText.hits(motion),"cost":paid,"timing":timing,"reach":reach,
		"interval":field and motion.field_time > motion.interval,"charge":times.charge > 0.0}
