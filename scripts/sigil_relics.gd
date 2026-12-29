class_name SigilRelics
extends RefCounted
## 女巫师传奇珠宝。生成遵守原有上限，消耗只移除选中的纹章，不重建保留项的计时。
## 爆发按队首组合取材，单印法术沿用装备选色。伤害在装备与星盘改型后逐段结算。

## 双生墨按原技能最终费用加价，读条被打断时不额外产印。
static func price(p: Player, def: SkillDef, amount: int) -> int:
	if def.elements.is_empty():
		return amount
	var rule := p.stars.legend("twins")
	return amount if rule.is_empty() else ceili(amount * (100 + int(rule.percent)) / 100.0)

## 原有各色优先写入，剩下的空位才补印。多色技能只报告一次触发。
static func extra(p: Player, def: SkillDef) -> void:
	if def.elements.is_empty() or p.stars.legend("twins").is_empty():
		return
	var before := p.sigil_count()
	for e in def.elements:
		p.gain_sigil(e - 1)
	if p.sigil_count() > before:
		p.relic_triggered.emit("twins")

## 本次爆发实际读走的队首长度。未达施放门槛时预览只显示已有的纹章。
static func keep(p: Player) -> int:
	var count := p.sigil_count()
	return count if p.stars.legend("archive").is_empty() else mini(count, p.burst_need())

## 逆序取下标，消耗时可以直接删除。预览和实战共享取色后的同一选择规则。
static func _indices(p: Player, def: SkillDef, element: AttackDef.Element) -> Array[int]:
	var result: Array[int] = []
	if not def.spend_sigil or element == AttackDef.Element.NONE:
		return result
	if p.stars.legend("prismink").is_empty():
		result.append(p._draw_index(def))
	else:
		for i in range(p.sigil_count() - 1, -1, -1):
			if p._sigils[i].element == element - 1:
				result.append(i)
	return result

static func draw_count(p: Player, def: SkillDef) -> int:
	return _indices(p, def, p.draw_sigil(def)).size()

static func spend(p: Player, def: SkillDef, element: AttackDef.Element) -> int:
	var indices := _indices(p, def, element)
	for i in indices:
		p._sigils.remove_at(i)
	return indices.size()

## 仅改施放快照。预览传入独立的动作并关闭通知，不消耗纹章。
static func cast(p: Player, def: SkillDef, motion: AttackDef, spent: int, notify := true, projected: StarBook = null) -> void:
	if not def.bursts_sigils and not (def.spend_sigil and spent > 1):
		return
	var id := "archive" if def.bursts_sigils else "prismink"
	var rule := (p.stars if projected == null else projected).legend(id)
	if rule.is_empty():
		return
	var percent := int(rule.percent)
	if def.spend_sigil:
		percent = 100 + (spent - 1) * percent
	for part: AttackDef in [motion] + motion.segments:
		if part.damage > 0:
			part.damage = maxi(1, roundi(part.damage * percent / 100.0))
	if notify:
		p.relic_triggered.emit(id)
