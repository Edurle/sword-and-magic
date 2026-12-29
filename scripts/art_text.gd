class_name ArtText
extends RefCounted
## 秘技文案按查看者职业生成。比较栏显示封顶后的差值，物品行始终显示该件的原始数值。

static func label(key: String, job: String) -> String:
	if key == "pact_split":
		return I18n.t("Scatter · per shot")
	var id := ArtAffixes.target(key, job)
	var skill := SkillDB.skill(id) if id != "" else null
	if skill == null:
		return ItemDB.stat_name(key)
	var name := I18n.t(skill.display_name)
	if key == "art_echo":
		return I18n.f("Echo · %s", [name])
	if key == "art_crit":
		return I18n.f("On crit · %s", [name])
	return I18n.f("%s rank", [name])

static func value(key: String, amount: int) -> String:
	return I18n.num(amount) + "%" if key in ArtAffixes.TRIGGERS else ItemDB.format_stat(key, amount)

static func hint(key: String) -> String:
	var cap := ArtAffixes.cap(key)
	if key == "art_echo":
		return I18n.f("Repeat the base skill once after %s s. Up to %d%% damage.", [I18n.num(ArtAffixes.delay(), 2), cap])
	if key == "art_crit":
		return I18n.f("Other direct hits cast it on an unshielded crit. %s s CD, up to %d%%.", [I18n.num(ArtAffixes.cooldown()), cap])
	return I18n.f("Learned skills can exceed max rank. Gear limit +%d.", [cap])

static func notes(stack: ItemStack, p: Player) -> Array[String]:
	var lines: Array[String] = []
	if p == null or stack == null:
		return lines
	var missing := PackedStringArray()
	var explained := {}
	for line in stack.affixes:
		var key := str(GearDB.affix_entry(line.id).get("stat", ""))
		if not ArtAffixes.special(key):
			continue
		var id := ArtAffixes.target(key, p.class_id)
		var def := SkillDB.skill(id) if id != "" else null
		if def != null and not p.skills.is_learned(id) and not missing.has(I18n.t(def.display_name)):
			missing.append(I18n.t(def.display_name))
		var kind := "level" if key in ArtAffixes.RANKS else key
		if not explained.has(kind):
			explained[kind] = true
			lines.append(hint(key))
	if not missing.is_empty():
		lines.push_front(I18n.f("Requires learning · %s", [" / ".join(missing)]))
	return lines

## 图鉴按当前职业搜技能名、秘技类型或修饰名，不能命中该装备抽不到的属性。
static func search_terms(def: ItemDef, job: String) -> String:
	var terms := PackedStringArray()
	for entry in GearDB.affix_pool_for(def):
		var key: String = entry.stat
		if key in SurgeRules.KEYS:
			terms.append(SurgeText.search(key))
			continue
		if key in PactAffixes.KEYS:
			terms.append(PactText.search(key))
			continue
		if not ArtAffixes.special(key):
			continue
		terms.append(label(key, job))
		terms.append(ItemDB.stat_name(key))
		terms.append(I18n.t("Skill rank") if key in ArtAffixes.RANKS else I18n.t("Rare technique"))
		terms.append(I18n.t(GearDB.affix_modifier(key)))
		var id := ArtAffixes.target(key, job)
		if id != "":
			terms.append(SkillDB.skill(id).display_name)
	return " ".join(terms)
