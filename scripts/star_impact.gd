class_name StarImpact
extends RefCounted
## 星蚀把已过防御的暴击增量分期给出。蔓星只在本人定身的敌人被本人击杀时触发。
## 两者沿用异常的抗性与免疫、来源、头顶图标和战斗记录。配置来自 StarBook.rule。

static func _valid(p: Player, foe: Monster) -> bool:
	return p.stars != null and not p.is_dead() and p.team != foe.team and p.arena != null \
			and p.arena == foe.arena and not foe.is_gone()

## 只替换近战和射击技能的暴击增量；普通攻击、反射弹、追击、持续区域均保留原暴击。
## 不可施加、穿盾失败或基础伤害就足以击杀时，保留全部直伤。
static func wound(p: Player, foe: Monster, move: AttackDef, base: int, bonus: int, pierce: bool) -> bool:
	if bonus <= 0 or base >= foe.hp or move.skill.is_empty() or move.returned or move.branch or move.pulse_only:
		return false
	if move.kind not in [AttackDef.Kind.MELEE,AttackDef.Kind.SHOT] or not _valid(p,foe):
		return false
	var rule := p.stars.rule("wound")
	if rule.is_empty() or foe.shield_against(move.magic,pierce) >= 0 or AilmentDB.tick_count(rule.seconds) == 0:
		return false
	var total := roundi(bonus * rule.percent / 100.0)
	return total > 0 and foe.try_ailment({"kind":"bleed","time":rule.seconds,"chance":100.0,"wound":total},p)

## 在致命一击清除控制之前检查来源；普通定身可触发，传出的定身不可再传。
## 距离按脚底坐标计算。保留已有控制，免疫、护盾和抵抗成功者不占名额。
static func relay(p: Player, origin: Monster) -> void:
	if not _valid(p,origin) or p.battle == null:
		return
	var rule := p.stars.rule("relay")
	var layers: Array = origin.ailments.get("root",{}).get("layers",[])
	if rule.is_empty() or layers.is_empty():
		return
	var root: Dictionary = layers[0]
	if root.source != p or root.left <= AilmentDB.EPS or root.get("relayed",false):
		return
	var candidates: Array[Monster] = []
	for e in p.battle.entities:
		var m := e as Monster
		if m == null or m == origin or not _valid(p,m) or m.is_dead() or m.is_invincible():
			continue
		if not m.shields.is_empty() or m._control_def() != null:
			continue
		if m.global_position.distance_squared_to(origin.global_position) <= rule.radius * rule.radius:
			candidates.append(m)
	candidates.sort_custom(func(a: Monster,b: Monster) -> bool:
		return a.global_position.distance_squared_to(origin.global_position) < b.global_position.distance_squared_to(origin.global_position))
	var sent := 0
	for m in candidates:
		if m.try_ailment({"kind":"root","time":rule.time_ms / 1000.0,"chance":100.0},p):
			m.ailments.root.layers[0].relayed = true
			p.battle.ailment_applied.emit(m,"root",p)
			sent += 1
			if sent >= rule.targets:
				break
