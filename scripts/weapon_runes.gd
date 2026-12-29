class_name WeaponRunes
extends RefCounted
## 战士符文沿用末击战意和阶段上限。射手按技能原价分组，折价后才算传奇，返还只看实付。
## 星盘改型之后修改伤害，职业传奇和共鸣处理完才登记本次施放共用的命中回报。

const AIM := &"_rune_aim"

## 只改传给传奇的门槛。沉弦增伤仍由 BowRelics.cast 按未打折的基础消耗计算。
static func cost(p: Player, def: SkillDef, base: int, rule: Dictionary) -> int:
	if rule.get("id") == "shortdraw" and base > 0:
		base = ceili(base * rule.amount / 100.0)
	return BowRelics.cost(p, def, base)

static func drive(p: Player, def: SkillDef, rule: Dictionary) -> Dictionary:
	var values := p.arts.drive(def)
	match rule.get("id"):
		"rally":
			values.will = values.get("will", 0.0) + rule.amount
		"reprieve":
			values.recover = values.get("recover", 0.0) + rule.amount / 1000.0
	return values

static func recover(def: SkillDef, rule: Dictionary) -> bool:
	return def.drive.has("recover") or rule.get("id") == "reprieve"

## 持续区域与落地单拍也能回凝神。装备派生、反射和别的技能不能代领或抢末击。
static func _native(hit: AttackDef, skill: String) -> bool:
	return hit.skill == skill and not hit.branch and not hit.returned and hit.damage > 0 \
		and hit.kind in [AttackDef.Kind.MELEE, AttackDef.Kind.SHOT, AttackDef.Kind.FIELD]

## 断暮石仅在有改型时消耗渴战。预览既能替换星盘，也能试算还没绑定的形态。
static func can_trade(p: Player, rule: Dictionary, chart: StarBook, form: String) -> bool:
	return rule.get("id") == "reckoning" and p.bloodthirst_left() > rule.amount / 1000.0 \
		and (form.is_empty() or chart.legend("sundown").is_empty())

static func apply(p: Player, def: SkillDef, motion: AttackDef, rule: Dictionary, chart: StarBook, live: bool, form: String) -> void:
	if rule.get("job") not in ["warrioress", "archer"] or motion == null or motion.skill != def.id \
			or motion.branch or motion.returned:
		return
	var last_only: bool = rule.id == "reckoning"
	if last_only and not can_trade(p, rule, chart, form):
		return
	var parts := [motion] + motion.segments
	for i in range(parts.size() - 1, -1, -1):
		var hit: AttackDef = parts[i]
		if not _native(hit, def.id):
			continue
		hit.damage = maxi(1, roundi(hit.damage * rule.power / 100.0))
		if last_only:
			if live:
				p._phase_left -= rule.amount / 1000.0
			return

static func reward(rule: Dictionary, paid: int) -> int:
	match rule.get("id"):
		"nock": return int(rule.amount)
		"rebate": return mini(paid, floori(paid * rule.amount / 100.0))
	return 0

## 每个原生段登记实例 ID。判定框和后续节拍共用攻击实例，复制了元数据的派生攻击没有资格。
static func mark(motion: AttackDef, rule: Dictionary, paid: int) -> void:
	var gain := reward(rule, paid)
	if gain <= 0 or motion == null or motion.skill.is_empty() or motion.branch or motion.returned:
		return
	var cast := {}
	for hit: AttackDef in [motion] + motion.segments:
		if _native(hit, motion.skill):
			cast[hit.get_instance_id()] = gain
			hit.set_meta(AIM, cast)

## BattleSpace 按受击前的护盾排除破盾溢出。满凝神也用掉这次机会。
static func landed(p: Player, hit: AttackDef) -> void:
	if not hit.has_meta(AIM) or hit.branch or hit.returned:
		return
	var cast: Dictionary = hit.get_meta(AIM)
	var gain := int(cast.get(hit.get_instance_id(), 0))
	if gain > 0:
		cast.clear()
		p.gain_special(gain)
