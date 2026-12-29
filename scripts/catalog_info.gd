class_name CatalogInfo
extends RefCounted
## 散件优先列出本职业的特殊词条及其上限。预览不取随机数。
## 装备图鉴右栏只读原件。沿用背包的战技、反应与属性说明，不生成随机实例，也不套入玩家改刻后的效果。

static func effects(def: ItemDef) -> Array[String]:
	var lines: Array[String] = []
	if def == null or def.type != ItemDef.Type.EQUIPMENT:
		return lines
	if not def.desc.is_empty():
		lines.append(I18n.t(def.desc))
	var moves := GearMoveDB.moves(def.id)
	for move: Dictionary in moves:
		lines.append(I18n.t(SkillDB.skill(move.skill).display_name) + " · " + I18n.t(move.desc))
	if not moves.is_empty():
		lines.append(I18n.t(GearArts.ALTER_HINT))
	# 魔法石的收招与物品说明用的是同一段文字，只补充蓄能条件。
	if not HuntDB.finisher(def.id).is_empty():
		lines.append(I18n.t(GearArts.STONE_HINT))
	for line: String in GearAilmentDB.describe(def.id).split("\n", false):
		lines.append(line)
	if not BossTrophyDB.source(def.id).is_empty():
		var hint := GearLinkDB.suggest(ItemStack.new(def))
		if not hint.is_empty():
			lines.append(hint)
	for shield: CharacterDB.ShieldSpec in def.shields:
		lines.append(I18n.t(CharacterDB.SHIELD_NAMES[shield.kind]) + " · " + CharacterDB.shield_rank_text(shield, 1, 1))
	if not def.attack_elements.is_empty():
		lines.append(I18n.t("Attack Element") + " · " + ItemDB.element_names(def.attack_elements))
	if not def.stats.is_empty():
		lines.append(_stats(def.stats))
	if not def.set_id.is_empty():
		var outfit := ItemDB.item_set(def.set_id)
		lines.append(I18n.f("Set · %s", [I18n.t(outfit.display_name)]))
		for bonus: Dictionary in outfit.bonuses:
			var pieces := int(bonus.pieces)
			lines.append(I18n.n("%d piece: %s", "%d pieces: %s", pieces, [pieces, _stats(bonus.stats)]))
		if not outfit.desc.is_empty():
			lines.append(I18n.t("Set technique") + " · " + I18n.t(outfit.desc))
	return lines

static func _stats(stats: Dictionary) -> String:
	var parts := PackedStringArray()
	for key: String in ItemDB.STAT_INFO:
		if stats.has(key):
			parts.append(ItemDB.stat_name(key) + " " + ItemDB.format_stat(key, stats[key]))
	return " · ".join(parts)

## 定向件只有第一条受难度保底。并列展示完整范围与首条范围，避免把保底误写成所有词条都生效。
static func affixes(def: ItemDef, tier: int, kind: String, job := "") -> Array[String]:
	var lines: Array[String] = []
	if GearDB.affix_lines(def) == 0 or kind in ["", "fixed"] and not GearDB.rolls_on_grant(def):
		return lines
	var special: Array[String] = []
	var boosted := tier >= 2 and kind in ["trophy", "target", "single"]
	for entry: Dictionary in GearDB.affix_pool_for(def):
		var bounds := GearDB.roll_range(entry, def)
		var key := str(entry.stat)
		if key in PactAffixes.KEYS or key in SurgeRules.KEYS:
			var values := "%d–%d" % [bounds.x, bounds.y]
			var trigger := key in SurgeRules.KEYS
			var cost := SurgeText.line(key,values) if trigger else PactText.line(key,values)
			if boosted:
				var floor_value := bounds.y if tier >= 3 else ceili((bounds.x + bounds.y) * 0.5)
				var span := str(bounds.y) if floor_value == bounds.y else "%d–%d" % [floor_value, bounds.y]
				cost += " · " + I18n.f("First affix %s", [span + "%"])
			special.append((I18n.t("Triggered") if trigger else I18n.t("Pact")) + " · " + cost)
			continue
		var line := ArtText.label(key, job) + " " + _range_text(key, bounds.x, bounds.y)
		if GearDB.variable(def):
			line = GearDB.affix_side(entry) + "  ·  " + line
		if boosted and (not GearDB.signature(def) or lines.is_empty()):
			var floor_value := bounds.y if tier >= 3 else ceili((bounds.x + bounds.y) * 0.5)
			line += " · " + I18n.f("First affix %s", [_range_text(key, floor_value, bounds.y)])
		if ArtAffixes.special(key):
			var limit := ArtText.value(key, ArtAffixes.cap(key))
			special.append(line + "  ·  " + I18n.f("Gear cap %s", [limit]))
		else:
			lines.append(line)
	return special + lines

## 在原件的词条页显示底材区间，不为预览掷点。初始件要到铁匠铺付费开启。
static func roll_notes(def: ItemDef, job: String) -> Array[String]:
	var result: Array[String] = []
	if not GearDB.variable(def):
		return result
	var span := GearDB.line_range(def)
	if WhiteSockets.accepts(def):
		result.append_array(WhiteSockets.catalog())
	elif def.rarity == "uncommon":
		result.append(I18n.f("Affixes %d–%d  ·  T1–T2  ·  Basic stats", [span.x, span.y]))
	elif def.rarity == "rare":
		result.append(I18n.f("Affixes %d–%d  ·  T1–T3  ·  At least one technique, pact or trigger", [span.x, span.y]))
	else:
		result.append(I18n.f("Affixes %d–%d  ·  Prefixes & suffixes", [span.x, span.y]))
	if ItemStack.can_roll_quality(def):
		var stats := PackedStringArray()
		for key: String in def.stats:
			if ItemStack.variable_stat(def, key):
				var limits := ItemStack.base_range(def, key)
				stats.append(ItemDB.stat_name(key) + " " + _range_text(key, limits.x, limits.y))
		result.append(I18n.f("Base quality %d–%d%%", [ItemStack.QUALITY_MIN, ItemStack.QUALITY_MAX]) + "  ·  " + "   ".join(stats))
	var extra := outside(def, job)
	if extra.has(I18n.t("Starting gear")):
		extra.erase(I18n.t("Starting gear"))
		result.append(I18n.t("Starter copy  ·  3 sockets") if WhiteSockets.accepts(def) else I18n.t("Starter copy  ·  unrolled") + "  ·  " + I18n.t("Can be rolled at the forge."))
	if not extra.is_empty():
		result.append(I18n.t("Purchase or reward  ·  random stats"))
	return result

static func _range_text(key: String, low: int, high: int) -> String:
	if key in ArtAffixes.TRIGGERS:
		return ArtText.value(key, low) if low == high else I18n.num(low) + "–" + ArtText.value(key, high)
	var value := ItemDB.format_stat(key, low)
	return value if low == high else value + "–" + ItemDB.format_stat(key, high)

## 各种来源可以并存，例如初始武器还能向商店购买。商店按自己的货单计价。
static func outside(def: ItemDef, job: String) -> Array[String]:
	var lines: Array[String] = []
	if def == null or def.type != ItemDef.Type.EQUIPMENT:
		return lines
	var kit := ItemDB.starter()
	if def.id in kit.get("equipped", {}).values() or _contains(kit.get("bag", []), def.id):
		lines.append(I18n.t("Starting gear"))
	for shop in ShopDB.shops():
		for good: Dictionary in shop.goods:
			if good.id == def.id:
				lines.append(I18n.f("Shop   %s", [I18n.t(shop.display_name)]) + " · " + I18n.num(good.price) + " G")
	for quest in QuestDB.quests():
		if not quest.advance.is_empty() and not JobDB.owns(quest.advance, job) and not JobDB.owns(job, quest.advance):
			continue
		if _contains(quest.rewards.get("items", []), def.id):
			lines.append(I18n.f("Quest   %s", [I18n.t(quest.display_name)]))
	for achievement in AchievementDB.achievements():
		if _contains(achievement.rewards.get("items", []), def.id):
			lines.append(I18n.t("Achievement") + " · " + I18n.t(achievement.display_name))
	return lines

static func _contains(items: Array, id: String) -> bool:
	for item: Dictionary in items:
		if item.id == id:
			return true
	return false

## 装备不能上快捷栏。count_of 合计背包与已穿戴部位，不包含商店回购。
static func owned(inv: Inventory, id: String) -> int:
	return inv.count_of(id) if inv != null else 0
