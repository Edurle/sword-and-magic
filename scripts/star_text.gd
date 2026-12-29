class_name StarText
extends RefCounted
## 已学技能按装备加级后的实战等级和手动施放倍率试算。未学技能仍预览原始 1 级。
## 星盘和技能提示共用文案。预览只构造一份新的攻击实例，不花资源、不写装备触发器。
## 实战与试算都在原技能、星盘、符文和职业分段之后应用散射、符文之语、背水。words 里保留未生效的冲突提示。
const TERMS := {"flat":"Per hit +%d","power":"Power +%d%%","stun":"Stagger +%d ms","poise":"Poise +%d","afflict":"Shock %d%%"}

static func stats(values: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	for key: String in values:
		lines.append(ItemDB.stat_name(key)+" "+ItemDB.format_stat(key,values[key]))
	return lines

static func mods(values: Dictionary, p: Player) -> PackedStringArray:
	var lines := PackedStringArray()
	for key: String in TERMS:
		if values.has(key) and (key != "poise" or p.axe_rules() != null):
			lines.append(I18n.f(TERMS[key],[values[key]]))
	return lines

static func form_text(id: String, skill: SkillDef, p: Player, plan := {}) -> String:
	var cfg := StarMotion.rules()
	if cfg.is_empty():
		return ""
	if plan.has(id):
		cfg = cfg.merged(plan[id],true)
	match id:
		"echo":
			if cfg.has("beats"):
				var many := skill.hits.size() > 1
				return I18n.f("Each hit becomes %d strikes at %d%% power.",[int(cfg.double if many else cfg.beats),int(cfg.split if many else cfg.echo)])
			if skill.hits.size() > 1:
				return I18n.f("Split each hit in two, each at %d%%.",[int(cfg.split)])
			return I18n.f("Three strikes, each at %d%%. On-hit bonuses apply to each.",[int(cfg.echo)])
		"focus":
			var s := I18n.f("One strike at %d%% of the combined power.",[int(cfg.focus)])
			if skill.hits.size() <= 1:
				s = I18n.f("Power %d%%. Base windup +%d ms.",[int(cfg.focus),int(cfg.focus_delay_ms)])
			if p.axe_rules() != null:
				s += "  "+I18n.f(TERMS.poise,[int(cfg.focus_poise)])
			return s
		"bind":
			return I18n.f("Keep %d%% power. Root for %s s on the last hit instead of launching.",[int(cfg.bind),I18n.num(cfg.root_ms/1000.0,1)])
	return ""

static func hits(motion: AttackDef) -> String:
	var all := [motion]+motion.segments
	var parts := PackedStringArray()
	var count := 0
	var value := 0
	for hit: AttackDef in all:
		if count > 0 and value != hit.damage:
			parts.append(_percent(value,count))
			count = 0
		value = hit.damage
		count += 1
	parts.append(_percent(value,count))
	return " + ".join(parts)

static func _percent(value: int, n: int) -> String:
	return "%d%% × %d" % [value,n] if n > 1 else "%d%%" % value

static func preview(p: Player, def: SkillDef, form: String, values: Dictionary, projected: StarBook = null) -> String:
	return "    →    ".join(estimate(p,def,form,values,projected))

## 对照两种词缀时只取改型后的倍率和段数。预览使用独立动作，既不消耗资源也不绑定技能。
static func estimate(p: Player, def: SkillDef, form: String, values: Dictionary, projected: StarBook = null) -> PackedStringArray:
	var plan := project(p,def,form,values,projected)
	return PackedStringArray([plan.base,hits(plan.motion)])

## 符文试配与星盘共用施放次序。使用常态技能，不模拟已经消耗的特殊资源或地牢内的临时蓄势。
static func project(p: Player, def: SkillDef, form: String, values: Dictionary, projected: StarBook = null, rune_override := "@") -> Dictionary:
	var motion := SkillDB.attack(def,maxi(1,p.skills.effective_rank(def.id)),p.cast_damage_scale(def),p._speed_of(def,rune_override),p.sigil_mix(),p.is_bloodthirsty())
	p.arts.apply(motion,p.is_bloodthirsty())
	p.arts.preview(motion)
	# 空中形态自带扇面、穿透上限或挑飞。只读空战条件，不调用会清空速度和滞空时间的 prepare。
	if not def.air_form.is_empty() and p.is_airborne() and p.aerial.enabled(p) and BowRelics.air_allowed(p,def):
		if def.air_form.has("lift"):
			motion.launch = def.air_form.lift
		elif def.air_form.has("fan"):
			motion.spread = def.air_form.fan
		elif def.air_form.has("pierce"):
			motion.pierce = true
			motion.shot_targets = int(def.air_form.pierce)
	var chart := p.stars if projected == null else projected
	var before := hits(motion)
	StarMotion.drift(motion,chart.rule("drift"))
	StarMotion.apply(motion,form,values)
	var rule := p.skills.rune_rule(def,rune_override)
	RuneMotion.inscribe(p,def,motion,rule,chart,false,form)
	match chart.jewels.job:
		"warrioress": AxeRelics.preview(p,def,motion,form,chart)
		"archer": BowRelics.preview(p,def,motion,form,chart)
		"steamwright": SteamRelics.preview(p,def,motion,chart)
		"sorceress": SigilRelics.cast(p,def,motion,SigilRelics.draw_count(p,def),false,chart)
	if form != "" and not StarMotion.rules().is_empty():
		GemImpact.apply(motion,chart.bond())
	var split := PactSplit.apply(p,motion)
	var words := WordMotion.apply(p,motion,false)
	# 试算背水使用候选星盘、符文的生命费用，和实战同样在弹道改型后扩展各段纵深。
	var area := SurgeArea.apply(p,motion,def,rune_override,chart)
	return {"base":before,"motion":motion,"split":split,"words":words,"area":area}

## 形态页、技能提示和传奇页均使用相同的实际倍率和速度修正。
static func legend(p: Player, def: SkillDef, chart: StarBook) -> String:
	var gore := chart.legend("gore")
	if not gore.is_empty():
		return I18n.f("No critical hits  ·  Bleed %d%% over %d s",[int(gore.percent),int(gore.seconds)])
	if chart.legend("hour").is_empty():
		return ""
	var t := p.skills.timing(def,chart)
	var cast: float = (def.cast_time+t.charge)/p._speed_of(def)
	return I18n.f("Cooldown %s s  ·  Cast %s s",[I18n.num(t.cooldown,2),I18n.num(cast,2)])

static func source(rule: Dictionary) -> String:
	match rule["yield"]:
		"flat": return I18n.t("Total elemental resistance")
		"afflict": return I18n.t("Total elemental power")
		_: return I18n.t("Attack and cast speed bonuses")
