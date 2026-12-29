class_name GearInsight
extends RefCounted
## 只把候选件穿到两个离线人物中的一个。不接场景、背包信号或随机掉落流程，不借用实战状态。
## 基准为常驻属性、职业资源清空、地面正面非暴击。仅估算首个能造成直接伤害的判定，不把弹数乘成单体伤害。
## 有效生命按防御和常驻伤害减免估算，不折入护盾、回避、临时增益、敌方穿透、元素和受击取整。

static func compare(p: Player, piece: ItemStack) -> Dictionary:
	if p == null or p.inventory == null or p.skills == null or p.traits == null or p.stars == null or p.class_id.is_empty():
		return {}
	if piece == null or piece.def == null or piece.def.type != ItemDef.Type.EQUIPMENT or not ItemDB.has_slot(piece.def.slot):
		return {}
	var notes: Array[String] = []
	var eligible := piece.def.level <= p.level
	if not eligible:
		notes.append(I18n.f("Preview only · requires Lv.%d", [piece.def.level]))
	if piece.is_broken():
		notes.append(I18n.t("Broken · repair to restore bonuses"))
	if not piece.def.attune.is_empty() and not JobDB.owns(p.class_id, piece.def.attune):
		notes.append(I18n.t("Other class · technique inactive"))
	var target := Entity.new()
	target.facing = -1
	var now := _snapshot(p, null, target)
	var next := _snapshot(p, piece, target)
	target.free()
	return {"eligible":eligible, "notes":notes, "before":now.panel, "after":next.panel,
		"skills":_changes(now.skills, next.skills), "gains":_added(next.rules, now.rules), "losses":_added(now.rules, next.rules)}

## 用正式的技能书、职业、特性和星盘刷新整套装备。复制装备实例以隔离冷却、磨损、锁定和待确认的交易。
static func _snapshot(p: Player, candidate: ItemStack, target: Entity) -> Dictionary:
	var trial := Player.new()
	trial.class_id = p.class_id
	trial.level = p.level
	trial.inventory = Inventory.new()
	trial.inventory.level = p.level
	trial.inventory.imprints = p.inventory.imprints.duplicate()
	for slot: String in p.inventory.equipped:
		var item: ItemStack = p.inventory.equipped[slot]
		trial.inventory.equipped[slot] = item.split(1)
	if candidate != null:
		trial.inventory.equipped[candidate.def.slot] = candidate.split(1)
	trial.stars = p.stars.preview_copy()
	trial.skills = SkillBook.new()
	trial.skills.class_id = p.class_id
	trial.skills.stars = trial.stars
	trial.skills.apply_save(p.skills.to_save())
	trial.traits = TraitBook.new()
	trial.traits.class_id = p.class_id
	trial.traits.apply_save(p.traits.to_save())
	trial._sync_gauge()
	trial._refresh_stats()
	var result := {"panel":_panel(trial, target), "skills":_skills(trial, target), "rules":_rules(trial)}
	trial.free()
	return result

static func _panel(p: Player, target: Entity) -> Dictionary:
	# 与 Entity._hit_damage 的 200 / (200 + 防御) 和 Entity.taken_scale 互为倒数。
	var hp := p.max_hp / Entity.taken_scale(p.damage_reduction)
	var crit := PactAffixes.allows_crit(p)
	var basic := target.damage_taken(Hitbox.new(p, p.basic_combo[0])) if not p.basic_combo.is_empty() else 0
	return {"basic":basic, "atk":p.attack_power, "matk":p.magic_power, "hp":p.max_hp, "mp":p.max_mp, "def":p.defense, "mdef":p.magic_defense,
		"physical_ehp":roundi(hp * (200.0 + p.defense) / 200.0), "magic_ehp":roundi(hp * (200.0 + p.magic_defense) / 200.0),
		"crit":clampf(p.crit_rate, 0.0, 100.0) if crit else 0.0, "mcrit":clampf(p.magic_crit_rate, 0.0, 100.0) if crit else 0.0,
		"reduction":minf(CharacterDB.reduction_cap(), p.damage_reduction)}

## 和技能界面共用改型顺序。只统计近战和弹道直击，保留相同倍率下的段数、等级与冷却变化。
static func _skills(p: Player, target: Entity) -> Dictionary:
	var out := {}
	var mods := p.stars.mods(p.stat_bonuses)
	for id: String in p.skills.ranks:
		var def := SkillDB.skill(id)
		if def == null or def.type != SkillDef.Type.ATTACK or p.skills.rank(id) <= 0:
			continue
		var motion: AttackDef = StarText.project(p, def, p.stars.form_for(id), mods).motion
		var damage := 0
		var hits := 0
		for hit: AttackDef in [motion] + motion.segments:
			if hit.kind not in [AttackDef.Kind.MELEE, AttackDef.Kind.SHOT] or hit.damage <= 0 or hit.branch or hit.pulse_only:
				continue
			if hits == 0:
				damage = target.damage_taken(Hitbox.new(p, hit))
			hits += 1
		if hits > 0:
			out[id] = {"damage":damage, "hits":hits, "rank":p.skills.effective_rank(id), "cd":p.skills.cooldown_time(def)}
	return out

static func _changes(old: Dictionary, current: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id: String in old:
		if not current.has(id) or old[id] == current[id]:
			continue
		var a: Dictionary = old[id]
		var b: Dictionary = current[id]
		result.append({"id":id, "name":I18n.t(SkillDB.skill(id).display_name), "before":a.damage, "after":b.damage,
			"hits_before":a.hits, "hits_after":b.hits, "rank_before":a.rank, "rank_after":b.rank, "cd_before":a.cd, "cd_after":b.cd})
	result.sort_custom(_priority)
	return result

static func _priority(a: Dictionary, b: Dictionary) -> bool:
	var special_a: bool = a.hits_before != a.hits_after or a.rank_before != a.rank_after
	var special_b: bool = b.hits_before != b.hits_after or b.rank_before != b.rank_after
	if special_a != special_b:
		return special_a
	var da := absi(a.after - a.before)
	var db := absi(b.after - b.before)
	return da > db if da != db else a.id < b.id

static func _added(now: Dictionary, old: Dictionary) -> Array[String]:
	var added: Array[String] = []
	for text: String in now:
		if not old.has(text):
			added.append(text)
	return added

static func _name(id: String) -> String:
	return I18n.t(ItemDB.item(id).display_name)

## 比较实际生效的套装档位、职业战技、首领联动与改刻结果。同种不叠加的属性取整套装备的最终值。
static func _rules(p: Player) -> Dictionary:
	var rules := {}
	var counts := p.inventory.set_counts()
	for id: String in counts:
		var group := ItemDB.item_set(id)
		if group == null:
			continue
		for bonus in group.active(counts[id]):
			var tier := I18n.f("%s · %d-piece bonus", [I18n.t(group.display_name), int(bonus.pieces)])
			for key: String in bonus.stats:
				tier += " · " + ItemDB.stat_name(key) + " " + ItemDB.format_stat(key, bonus.stats[key])
			rules[tier] = true
		if counts[id] == group.items.size() and not group.technique.is_empty() and JobDB.owns(p.class_id, group.items[0].attune):
			rules[I18n.t(group.desc)] = true
	for pair: Dictionary in p.arts.links.routes:
		rules[GearLinkDB.title(pair.kind) + " · " + _name(pair.first) + " → " + _name(pair.second)] = true
	for kind: String in p.arts.ailments.active:
		var state: Dictionary = p.arts.ailments.active[kind]
		var title := GearAilmentDB.title(kind)
		var effect := GearAilmentDB.rule(kind)
		rules[I18n.f("Reaction · %s", [title]) + " · " + I18n.t("Basic finisher or heavy hit") + " · " + GearAilmentDB.effect(kind)] = true
		if state.source:
			rules[I18n.f("%s · Skill hit inflicts %s for %ss · %ds CD", [title, I18n.t(AilmentDB.ailment(kind).display_name), I18n.num(effect.time, 1), int(effect.cooldown)])] = true
		if state.boost:
			rules[GearAilmentDB.boost(kind)] = true
	for host: String in p.arts.trophies.equipped:
		var rule: Dictionary = p.arts.trophies.equipped[host]
		var item: ItemStack = p.inventory.equipped[ItemDB.item(host).slot]
		var trigger := ImprintDB.trigger_id(item) if rule.has("donor") else host
		rules[ImprintDB.describe(rule.get("donor", host), trigger)] = true
	for piece: ItemStack in p.inventory.equipped.values():
		if piece.is_broken():
			continue
		var def := piece.def
		if not def.attune.is_empty() and JobDB.owns(p.class_id, def.attune):
			for move: Dictionary in GearMoveDB.moves(def.id):
				if p.arts.variant(move.skill) == move:
					rules[I18n.t(SkillDB.skill(move.skill).display_name) + " · " + I18n.t(move.desc)] = true
			if not def.technique.is_empty():
				rules[I18n.t(def.desc)] = true
		if not def.necklace.is_empty():
			rules[I18n.t(def.desc)] = true
		if p.base_proc.active.has(def.id):
			rules[BaseTraits.title(def) + " · " + RuneWords.title(p.base_proc.active[def.id]) + " · " + BaseTraits.describe(piece)] = true
		if not EpicMarks.stats(piece).is_empty():
			rules[EpicMarks.title(def) + " · " + EpicMarks.describe(def, piece.epic_roll)] = true
	for id: String in RuneWords.ids():
		if RuneWords.power(p.stat_bonuses, id) > 0:
			rules[I18n.f("Rune word · %s", [RuneWords.title(id)]) + " · " + RuneWords.description(id)] = true
	for key: String in GearArts.COMBAT_STATS:
		if p.stat_bonuses.get(key, 0) > 0:
			rules[ItemDB.stat_name(key) + " " + ItemDB.format_stat(key, p.stat_bonuses[key])] = true
	for key: String in p.stat_bonuses:
		if not GearDB.mechanic(key) or not ItemDB.STAT_INFO.has(key) or p.stat_bonuses[key] <= 0:
			continue
		var amount := int(p.stat_bonuses[key])
		if key in PactAffixes.KEYS:
			rules[PactText.line(key, I18n.num(amount))] = true
		elif key in SurgeRules.KEYS:
			rules[SurgeText.line(key, I18n.num(amount))] = true
		else:
			var skill := ArtAffixes.target(key, p.class_id)
			if not skill.is_empty():
				var text := ArtText.label(key, p.class_id) + " " + ArtText.value(key, amount)
				rules[text if p.skills.is_learned(skill) else I18n.f("Requires learning · %s", [text])] = true
	for element: int in p.attack_elements:
		rules[I18n.f("Elemental attack · %s", [ItemDB.element_name(element - 1)])] = true
	return rules
