class_name GearWish
extends RefCounted
## 追踪只比同一件的实物词条，不借基础属性、套装或另一件补条件。是否启用由调用方决定。
## 反查掉落时只检查规则指定的行和可能需要补的职业秘技，不掷装备、不枚举整组词条。

static func _accepts(def: ItemDef, rule: Dictionary) -> bool:
	return def != null and def.type == ItemDef.Type.EQUIPMENT \
		and rule.get("item", "") in ["", def.id] and rule.get("slot", "") in ["", def.slot] \
		and rule.get("rarity", "") in ["", def.rarity]

static func _line(def: ItemDef, entry: Dictionary, value: int, want: Dictionary, legacy: bool) -> bool:
	if value < want.get("min", 0):
		return false
	# 保留旧实物的属性和值，但它们没有新制档位或满值标记。史诗配对行有满值，没有档位。
	var tier := int(want.get("tier", 0))
	if tier > 0 and (legacy or def.rarity not in ["uncommon", "rare"] or not GearDB.variable(def) \
			or GearDB.affix_tier(entry, def, value) < tier):
		return false
	return not want.get("perfect", false) or (not legacy and GearDB.affix_perfect({"id":entry.id, "value":value}, def))

static func _fixed(def: ItemDef, job: String, id: String, rank: int) -> bool:
	return rank == 0 and LootFilter._moves(def, job).has(id)

static func _art(stat: String, value: int, job: String, id: String, rank: int) -> bool:
	return ArtAffixes.target(stat, job) == id and (rank == 0 or (stat in ArtAffixes.RANKS and ArtAffixes.power({stat:value}, stat) >= rank))

static func matches(piece: ItemStack, rule: Dictionary, job: String) -> bool:
	return _match(piece, rule, job, {})

## found 只收录用来证明这件装备达标的行，列表摘要与实际匹配共用判定。
static func _match(piece: ItemStack, rule: Dictionary, job: String, found: Dictionary) -> bool:
	if piece == null or not _accepts(piece.def, rule) or piece.quality < rule.get("quality", 0) \
			or piece.max_sockets() < rule.get("holes", 0):
		return false
	var skill: String = rule.get("skill", "")
	var rank := int(rule.get("rank", 0))
	var pending := not skill.is_empty() and not _fixed(piece.def, job, skill, rank)
	var lines: Array = rule.get("lines", [])
	if lines.is_empty() and not pending:
		return true
	var entries := {}
	for roll: Dictionary in piece.affixes:
		var entry := GearDB.affix_entry(roll.id)
		if not entry.is_empty():
			entries[entry.stat] = roll
	for want: Dictionary in lines:
		var roll: Dictionary = entries.get(want.stat, {})
		if roll.is_empty() or not _line(piece.def, GearDB.affix_entry(roll.id), roll.value, want, piece.legacy_roll):
			return false
		found[want.stat] = roll
		if pending and _art(want.stat, roll.value, job, skill, rank):
			pending = false
	if pending:
		for stat: String in entries:
			if _art(stat, entries[stat].value, job, skill, rank):
				found[stat] = entries[stat]
				return true
	return not pending

## 词条要求都是下界，检查该池实际可抽的最高值即可。技能最多多占一行，追击、回响与等级分别尝试。
static func possible(def: ItemDef, rule: Dictionary, job: String) -> bool:
	if not _accepts(def, rule):
		return false
	var quality := int(rule.get("quality", 0))
	var holes := int(rule.get("holes", 0))
	if quality > 0 and not ItemStack.valid_quality(def, quality):
		return false
	if holes > 0 and (not WhiteSockets.accepts(def) or holes > 5):
		return false
	var skill: String = rule.get("skill", "")
	var rank := int(rule.get("rank", 0))
	var pending := not skill.is_empty() and not _fixed(def, job, skill, rank)
	var lines: Array = rule.get("lines", [])
	if lines.is_empty() and not pending:
		return true
	var limit := GearDB.affix_lines(def)
	if limit == 0 or lines.size() > limit:
		return false
	var required := {}
	for want: Dictionary in lines:
		required[want.stat] = want
	var available := {}
	var arts := {}
	var pool := GearDB.affix_pool_for(def)
	for entry: Dictionary in pool:
		var stat: String = entry.stat
		var wanted := required.has(stat)
		if not wanted and not (pending and ArtAffixes.special(stat)):
			continue
		var value := GearDB.roll_range(entry, def).y
		if wanted and not _line(def, entry, value, required[stat], false):
			continue
		if wanted:
			available[stat] = true
		if pending and _art(stat, value, job, skill, rank):
			arts[stat] = true
	if available.size() != required.size():
		return false
	if not pending:
		return _fits(def, available, pool, limit)
	for stat: String in arts:
		var used := available.duplicate()
		used[stat] = true
		if _fits(def, used, pool, limit):
			return true
	return false

## 散件交替抽前后缀。紫装若还没有机制行，必须留得下一条不冲突、且在可用一侧的机制。
static func _fits(def: ItemDef, used: Dictionary, pool: Array[Dictionary], limit: int) -> bool:
	if used.size() > limit:
		return false
	if not GearDB.variable(def):
		return true
	var side_limit := ceili(limit / 2.0)
	var prefixes := 0
	var mechanic := false
	for stat: String in used:
		if PactAffixes.conflicts(stat, used):
			return false
		if GearDB._variation.prefixes.has(stat):
			prefixes += 1
		mechanic = mechanic or GearDB.mechanic(stat)
	var suffixes := used.size() - prefixes
	if prefixes > side_limit or suffixes > side_limit:
		return false
	if def.rarity != "rare" or mechanic:
		return true
	if used.size() == limit:
		return false
	for entry: Dictionary in pool:
		if GearDB.mechanic(entry.stat) and not PactAffixes.conflicts(entry.stat, used):
			var occupied := prefixes if GearDB._variation.prefixes.has(entry.stat) else suffixes
			if occupied < side_limit:
				return true
	return false

static func stat_title(stat: String, job: String) -> String:
	return ArtText.label(stat, job) if ItemDB.STAT_INFO.has(stat) else ""

static func describe(piece: ItemStack, rule: Dictionary, job: String) -> String:
	var found := {}
	if not _match(piece, rule, job, found):
		return ""
	var parts := PackedStringArray()
	var skill: String = rule.get("skill", "")
	if not skill.is_empty() and _fixed(piece.def, job, skill, int(rule.get("rank", 0))):
		parts.append(I18n.t(SkillDB.skill(skill).display_name))
	for stat: String in found:
		var line: Dictionary = found[stat]
		var amount := ArtText.value(stat, line.value)
		if stat == "pact_split":
			amount = I18n.num(line.value) + "%"
		var text := stat_title(stat, job) + " " + amount
		for want: Dictionary in rule.get("lines", []):
			if want.stat != stat:
				continue
			if want.get("tier", 0) > 0:
				text = "T%d " % GearDB.affix_tier(GearDB.affix_entry(line.id), piece.def, line.value) + text
			if want.get("perfect", false):
				text = I18n.f("Perfect · %s", [text])
		parts.append(text)
	if rule.get("quality", 0) > 0:
		parts.append(I18n.f("Stock · %d%%", [piece.quality]))
	if rule.get("holes", 0) > 0:
		parts.append(I18n.f("%d sockets", [piece.max_sockets()]))
	if parts.is_empty():
		parts.append(I18n.t(ItemDB.rarity_name(piece.def.rarity)))
		parts.append(I18n.t(ItemDB.slot_name(piece.def.slot)))
	return " · ".join(parts)
