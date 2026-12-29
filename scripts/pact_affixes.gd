class_name PactAffixes
extends RefCounted
## 代价词缀。收益和代价共用一条散件词缀及锁，同类只取最强。攻防数值沿用 v15 的词条格式。
## gear.json 的 affix.variable.pacts 定义额外冷却、生命成本和弹道斜率。配置不完整时不发放代价词缀。
const KEYS := ["pact_slow","pact_life","pact_steady","pact_split"]
const LIMITS := {"cooldown_pct":100,"life_pct":99,"slope_milli":1000}

static func parse(data: Variant, fail: Callable) -> Dictionary:
	if not data is Dictionary:
		fail.call("affix.variable.pacts 应为对象")
		return {}
	var values := {}
	for key in data:
		if key not in LIMITS:
			fail.call("未知代价参数 " + str(key))
			return {}
	for key: String in LIMITS:
		if not ItemDB.whole_number(data.get(key), 1) or data[key] > LIMITS[key]:
			fail.call("代价参数 %s 需要 1 至 %d 的整数" % [key, LIMITS[key]])
			return {}
		values[key] = int(data[key])
	return values

## 只排除同一件装备上必然失效的随机词缀。不同部位允许冲突，交给玩家换装决定。
static func conflicts(key: String, taken: Dictionary) -> bool:
	const CRITS := ["crit", "mcrit", "crit_dmg", "art_crit"]
	if key == "pact_steady":
		for stat: String in CRITS:
			if taken.has(stat):
				return true
		return false
	return taken.has("pact_steady") and key in CRITS

static func slope() -> float:
	return GearDB.pact_rule("slope_milli") / 1000.0

static func _damaging(def: SkillDef) -> bool:
	if def != null and def.type == SkillDef.Type.ATTACK:
		for hit: Dictionary in def.hits:
			if hit.kind != AttackDef.Kind.SUMMON:
				return true
	return false

static func slow(stats: Dictionary, def: SkillDef) -> int:
	if stats.get("pact_slow", 0) <= 0 or not _damaging(def) or def.cooldown <= 0:
		return 0
	return GearDB.pact_rule("cooldown_pct")

static func life(stats: Dictionary, def: SkillDef, max_hp: int) -> int:
	if stats.get("pact_life", 0) <= 0 or not _damaging(def):
		return 0
	return ceili(max_hp * GearDB.pact_rule("life_pct") / 100.0)

static func skill_bonus(stats: Dictionary, def: SkillDef) -> int:
	if def == null or def.type != SkillDef.Type.ATTACK:
		return 0
	var bonus := int(stats.get("pact_slow", 0)) if slow(stats, def) > 0 else 0
	if life(stats, def, 100) > 0:
		bonus += int(stats.pact_life)
	return bonus

## 定心封锁佩戴者所有暴击，包括燃烧附加暴击和已有持续伤害。仅本人的普通、技能直击获得稳定增伤。
static func steady(source: Variant) -> int:
	if is_instance_valid(source) and source is Player:
		return int(source.stat_bonuses.get("pact_steady", 0))
	return 0

static func allows_crit(source: Variant) -> bool:
	return steady(source) == 0 and StarImpact.bloodstone(source).is_empty()

static func direct(hit: Hitbox, damage: int) -> int:
	if hit.area or hit.def.branch or hit.def.returned or hit.def.pulse_only or hit.def.kind not in [AttackDef.Kind.MELEE, AttackDef.Kind.SHOT]:
		return damage
	var percent := steady(hit.attacker)
	return roundi(damage * (100 + percent) / 100.0) if percent > 0 else damage
