class_name BaseSupport
extends RefCounted
## 白装底材的防具、首饰与勋章收益。冷却与触发资格由 BaseProc 管理。
## 回复与护盾沿用史诗印记的结算；返还按实际施放时的冷却快照计算。
static func fire(p: Player, rule: Dictionary, power: int, skill: String) -> bool:
	if power <= 0 or rule.is_empty() or p.is_dead():
		return false
	var effect: String = rule.effect
	var seconds := int(rule.get("duration_ms", 0)) / 1000.0
	match effect:
		"life":
			return not p.recover(ceili(p.max_hp * power / 100.0)).is_empty()
		"mana":
			if p.mp >= p.max_mp:
				return false
			p.mp = minf(p.max_mp, p.mp + ceili(p.max_mp * power / 100.0))
			return true
		"physical", "magic", "shelter":
			var kind := CharacterDB.Shield.MAGIC if effect == "magic" else CharacterDB.Shield.PHYSICAL
			if effect == "shelter" and p.has_shield(kind):
				kind = CharacterDB.Shield.MAGIC
			if p.has_shield(kind) or seconds <= 0:
				return false
			p.gain_shield(kind, seconds, ceili(p.max_hp * power / 100.0))
			return true
		"step":
			# 格挡和短步共用这一项，不碰倒地受身和反击窗口。
			var saved := float(SkillDB.defense_rules().get("cooldown", 0.0)) * power / 100.0
			if p.reversal.cooldown <= 0 or saved <= 0:
				return false
			p.reversal.cooldown = maxf(0.0, p.reversal.cooldown - saved)
			return true
		"refund", "reserve", "clarity":
			var target := skill if effect == "refund" else _other(p.skills, skill, effect == "reserve")
			return not target.is_empty() and p.arts.refund_cooldown(p.skills, target, power) > 0.0
		"stride":
			return _buff(p, rule, seconds, {"move_speed":power})
		"haste":
			return _buff(p, rule, seconds, {"attack_speed":power, "cast_speed":power})
		"armor":
			return _buff(p, rule, power / 1000.0, {})
		"focus":
			return PactAffixes.allows_crit(p) and _buff(p, rule, seconds, {"crit":power, "mcrit":power})
		"tempo":
			return _buff(p, rule, seconds, {"cd_recovery":power})
	return false

## 只在已装栏且仍在冷却的其他技能中比较剩余时间。并列时保留靠前的格子。
static func _other(book: SkillBook, skill: String, longest: bool) -> String:
	var best := ""
	var time := 0.0
	for id: String in book.hotbar:
		if id.is_empty() or id == skill:
			continue
		var left := book.cooldown_left(id)
		if left > 0.0 and (best.is_empty() or (left > time if longest else left < time)):
			best = id
			time = left
	return best

static func _buff(p: Player, rule: Dictionary, seconds: float, stats: Dictionary) -> bool:
	var key: String = "base/" + rule.id
	var word: String = p.base_proc.active.get(rule.id, "")
	if word.is_empty() or seconds <= 0 or p._buffs.get(key, {}).get("left", 0.0) >= seconds:
		return false
	p._buffs[key] = {
		"left":seconds, "total":seconds, "stats":stats, "armor":rule.effect == "armor",
		"icon":ItemDB.item(rule.id).icon, "name":rule.name, "base_id":rule.id, "base_word":word,
	}
	p._refresh_stats()
	return p._buffs.has(key)

## 由 Player._refresh_stats 在汇总属性之前调用。换词、卸下或磨损失效时，只收走该底材的计时增益。
static func trim(p: Player, active: Dictionary) -> void:
	for key: String in p._buffs.keys():
		var buff: Dictionary = p._buffs[key]
		if buff.has("base_id") and active.get(buff.base_id) != buff.base_word:
			p._buffs.erase(key)
