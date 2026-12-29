class_name GearAppraisal
extends RefCounted
## 只读实物，不生成样品、不试穿。列表的追踪与关注跟随角色，亮点判定不因关闭过滤器而丢失。
## 优先级只决定浏览顺序，同组内用最重要的一条理由排序，不把其它词条相加当成装备强度。

static func _gear(piece: ItemStack) -> bool:
	return piece != null and piece.def != null and piece.def.type == ItemDef.Type.EQUIPMENT

static func _epic(piece: ItemStack) -> bool:
	return piece.epic_roll > 0 and GearDB.signature(piece.def) and not EpicMarks.title(piece.def).is_empty()

static func _perfect(piece: ItemStack, line: Dictionary) -> bool:
	return not piece.legacy_roll and GearDB.affix_perfect(line, piece.def)

static func _highlight(info: Dictionary, priority: int, text: String, special := true) -> void:
	if special:
		info.special = true
	if priority > info.priority:
		info.priority = priority
		info.headline = text

static func assess(p: Player, piece: ItemStack) -> Dictionary:
	var info := {"wish":"", "watch":"", "notable":false, "priority":0, "headline":"", "special":false}
	if not _gear(piece):
		return info
	var def := piece.def
	var job := p.class_id if p != null else ""
	if p != null:
		var mark := p.loot_filter.mark(piece, job)
		info.wish = mark.wish
		info.watch = mark.reason
	var rarity := I18n.t(ItemDB.rarity_name(def.rarity))
	if def.rarity in LootFilter.DEFAULT.rarities:
		_highlight(info, 10, rarity, false)
	if piece.quality >= LootFilter.DEFAULT.quality and ItemStack.valid_quality(def, piece.quality):
		_highlight(info, 20, I18n.f("Stock · %d%%", [piece.quality]), false)
	var holes := piece.max_sockets()
	if holes >= LootFilter.DEFAULT.holes:
		_highlight(info, 25, I18n.f("%d sockets", [holes]), false)
	var word := RuneWords.on_piece(piece)
	if not word.is_empty():
		_highlight(info, 50, I18n.f("Rune word · %s", [RuneWords.title(word)]))
	if not def.necklace.is_empty():
		_highlight(info, 30, I18n.t("Special gear"))
	var moves := LootFilter._moves(def, job)
	if not moves.is_empty():
		_highlight(info, 35, I18n.f("Skill · %s", [I18n.t(SkillDB.skill(moves[0]).display_name)]))
	if ImprintDB.is_trophy(piece):
		_highlight(info, 45, I18n.t("Boss exclusive"))
	if _epic(piece):
		var title := EpicMarks.title(def)
		if piece.epic_roll == EpicMarks.bounds(def).y:
			_highlight(info, 90, I18n.f("Perfect · %s", [title]))
		else:
			_highlight(info, 65, title)
	for line: Dictionary in piece.affixes:
		var entry := GearDB.affix_entry(str(line.get("id", "")))
		if entry.is_empty():
			continue
		var stat: String = entry.stat
		var mechanic := GearDB.mechanic(stat)
		if _perfect(piece, line):
			_highlight(info, 85 if mechanic else 70, I18n.f("Perfect · %s", [GearWish.stat_title(stat, job)]))
		elif not piece.legacy_roll and def.rarity in ["uncommon", "rare"] and GearDB.variable(def) \
				and GearDB.affix_tier(entry, def, line.value) == 3:
			_highlight(info, 75 if mechanic else 40, "T3 · " + GearWish.stat_title(stat, job))
		elif mechanic:
			_highlight(info, 60, I18n.f("Special · %s", [GearWish.stat_title(stat, job)]))
	if not info.wish.is_empty():
		info.headline = info.watch
		info.priority += 300
	elif not info.watch.is_empty():
		if info.priority <= 10:
			info.headline = info.watch
		info.priority += 200
	elif info.priority > 0:
		info.priority += 100
	else:
		info.headline = rarity + " · " + I18n.t(ItemDB.slot_name(def.slot))
	info.notable = info.priority > 0
	return info

## 沿用正式词条面板的职业映射、等级、真实上限与代价。老词条不拿新制的区间、满值和分档来衡量。
static func details(p: Player, piece: ItemStack) -> Array[String]:
	var out: Array[String] = []
	if not _gear(piece):
		return out
	var def := piece.def
	var job := p.class_id if p != null else ""
	if piece.is_broken():
		out.append(I18n.t("Broken · repair to restore bonuses"))
	if piece.legacy_roll:
		out.append(I18n.t("Legacy affixes  ·  Reforging disabled"))
	if _epic(piece):
		var title := I18n.f("Exclusive · %s  [%s]", [EpicMarks.title(def), EpicMarks.range_text(def)])
		out.append(I18n.f("Perfect · %s", [title]) if piece.epic_roll == EpicMarks.bounds(def).y else title)
		out.append(EpicMarks.describe(def, piece.epic_roll))
	for line: Dictionary in piece.affixes:
		var text := GearDB.affix_caption(line, def, job, piece.legacy_roll)
		if text.is_empty():
			continue
		# 套装沿用旧掉落行数与原始区间，不享受新散件的满值标记。
		if not piece.legacy_roll and not GearDB.rolls_on_grant(def):
			var span := GearDB.roll_range(GearDB.affix_entry(line.id), def)
			text += "  [%s–%s]" % [I18n.num(span.x), I18n.num(span.y)]
		if _perfect(piece, line):
			text = I18n.f("Perfect · %s", [text])
		if line.get("locked", false):
			text += " · " + I18n.t("locked")
		out.append(text)
	if ItemStack.valid_quality(def, piece.quality):
		out.append(I18n.f("Base quality %d%%", [piece.quality]) + "  [%d–%d%%]" % [ItemStack.QUALITY_MIN, ItemStack.QUALITY_MAX])
	if WhiteSockets.can_open(piece):
		out.append_array(WhiteSockets.lines(piece))
		var word := RuneWords.on_piece(piece)
		if not word.is_empty():
			out.append(I18n.f("Rune word · %s", [RuneWords.title(word)]) + " · " + RuneWords.description(word))
		if not BaseTraits.rule(def).is_empty():
			var heading := I18n.f("Gear trait  ·  %s", [BaseTraits.title(def)])
			if p != null and p.inventory != null:
				heading += " · " + BaseTraits.status(p.inventory, piece, piece.sockets)
			out.append(heading)
			out.append(BaseTraits.describe(piece))
	if ImprintDB.is_trophy(piece):
		var effect := ImprintDB.effect_id(piece)
		var trigger := ImprintDB.trigger_id(piece)
		if piece.is_imprinted() and (p == null or p.inventory == null or not ImprintDB.resolve(p.inventory, piece).has("donor")):
			out.append(I18n.t("Imprint unavailable"))
			effect = def.id
			trigger = def.id
		out.append(ImprintDB.describe(effect, trigger))
	if not def.attune.is_empty() and not JobDB.owns(job, def.attune):
		out.append(I18n.t("Other class · technique inactive"))
	else:
		if not def.technique.is_empty() or not def.necklace.is_empty():
			out.append(I18n.t(def.desc))
		for move: Dictionary in GearMoveDB.moves(def.id):
			out.append(I18n.t(SkillDB.skill(move.skill).display_name) + " · " + I18n.t(move.desc))
	if out.is_empty():
		out.append(I18n.t("Starter copy  ·  unrolled") if GearDB.can_roll_blank(piece) else I18n.t(ItemDB.rarity_name(def.rarity)))
	return out
