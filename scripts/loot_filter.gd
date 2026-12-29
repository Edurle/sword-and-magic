class_name LootFilter
extends RefCounted
## 角色自己的装备关注清单。任一选中项命中就标记，隐藏只对怪物、宝箱掉落的装备生效。
## 保存原始品质、属性、技能 id。未调整的角色不写设置，错误字段回退默认值并解除隐藏。
## 名牌只在换人、职业、语言、设置或首次掉落时重新求值，背包和仓库用同一条 reason。
const DEFAULT := {"hide":false,"rarities":["unique","epic","legendary"],"holes":5,"quality":108,
	"tier":0,"perfect":true,"special":true,"skills":[],"stats":[]}
var _rules := DEFAULT.duplicate(true)
var revision := 0
var _wishes: Array[Dictionary] = []

## 追踪目标与普通过滤选项分开保存，共用修订号，让地面名牌和背包索引一起失效。
func wishes() -> Array[Dictionary]:
	return _wishes.duplicate(true)

func replace_wishes(rows: Array[Dictionary]) -> void:
	if _wishes != rows:
		_wishes = rows.duplicate(true)
		revision += 1

func tracked(stack: ItemStack, job: String) -> String:
	for row in _wishes:
		if row.enabled and GearWish.matches(stack,row,job):
			return row.name
	return ""

static func stat_choices() -> Array[String]:
	GearDB.ensure_loaded()
	var keys: Array[String] = []
	for entry in GearDB._affix_pool:
		if not keys.has(entry.stat):
			keys.append(entry.stat)
	return keys

## 除了职业秘技的四种指向，也关注物品自带的战技和变招。
static func _moves(def: ItemDef, job: String) -> Array:
	if def.attune.is_empty() or not JobDB.owns(job,def.attune):
		return []
	var ids: Array = def.technique.get("skills",[]).duplicate()
	for move: Dictionary in GearMoveDB.moves(def.id):
		if not ids.has(move.skill):
			ids.append(move.skill)
	return ids

static func skill_choices(job: String) -> Array[String]:
	var keys: Array[String] = []
	for stat: String in ArtAffixes.RANKS:
		var id := ArtAffixes.target(stat,job)
		if not id.is_empty() and not keys.has(id):
			keys.append(id)
	for item_id: String in ItemDB.ids():
		for key: String in _moves(ItemDB.item(item_id),job):
			if not keys.has(key):
				keys.append(key)
	return keys

static func _known(key: String, id: Variant, stats: Array[String]) -> bool:
	if not id is String:
		return false
	match key:
		"rarities":
			return ItemDB.has_rarity(id)
		"stats":
			return stats.has(id)
		"skills":
			var skill := SkillDB.skill(id)
			return skill != null and skill.type == SkillDef.Type.ATTACK
	return false

static func sanitize(raw: Variant, errors: PackedStringArray) -> Dictionary:
	if not raw is Dictionary:
		errors.append("掉落筛选设置必须是字典")
		return {}
	if raw.is_empty():
		return {}
	var before := errors.size()
	var out := DEFAULT.duplicate(true)
	for k: Variant in raw:
		if not DEFAULT.has(k):
			errors.append("未知掉落筛选设置 " + str(k))
			continue
		var value: Variant = raw[k]
		if DEFAULT[k] is bool and value is bool:
			out[k] = value
		elif DEFAULT[k] is Array and value is Array:
			var stats: Array[String] = []
			if k == "stats" and not value.is_empty():
				stats = stat_choices()
			out[k] = []
			for id: Variant in value:
				if _known(k,id,stats) and not out[k].has(id):
					out[k].append(id)
				else:
					errors.append("掉落筛选选项无效或重复 " + str(k))
		elif DEFAULT[k] is int and ItemDB.whole_number(value,0) and (value == 0 \
				or (k == "holes" and value >= 3 and value <= 5) \
				or (k == "quality" and value >= ItemStack.QUALITY_MIN and value <= ItemStack.QUALITY_MAX) \
				or (k == "tier" and value <= 3)):
			out[k] = int(value)
		else:
			errors.append("掉落筛选设置无效 " + str(k))
	if errors.size() > before:
		out.hide = false
	return {} if out == DEFAULT else out

func settings() -> Dictionary:
	return _rules.duplicate(true)

func to_save() -> Dictionary:
	return {} if _rules == DEFAULT else settings()

func apply_save(raw: Variant) -> void:
	var data := sanitize(raw,PackedStringArray())
	if data.is_empty():
		data = DEFAULT.duplicate(true)
	if _rules != data:
		_rules = data
		revision += 1

func hiding() -> bool:
	return _rules.hide

static func _skill_tag(id: String) -> String:
	return I18n.f("Skill · %s",[I18n.t(SkillDB.skill(id).display_name)])

## 名牌和格子同时需要颜色和说明。非追踪时保留原筛选逻辑，避免二次扫描目标。
const TRACK_COLOR := Color("80f4da")

func mark(stack: ItemStack, job: String) -> Dictionary:
	if _wishes.is_empty():
		return {"wish":"","reason":reason(stack,job)}
	var wish := tracked(stack,job)
	return {"wish":wish,"reason":_label(stack,job,wish)}

## 追踪优先。普通关注先看玩家点名的技能、词条，再看数值与机制，稀有度放最后。
func reason(stack: ItemStack, job: String) -> String:
	return _label(stack,job,tracked(stack,job))

func _label(stack: ItemStack, job: String, name: String) -> String:
	if stack == null or stack.def == null or stack.def.type != ItemDef.Type.EQUIPMENT:
		return ""
	if not name.is_empty():
		return I18n.f("Wanted · %s",[name])
	var def := stack.def
	if not _rules.skills.is_empty():
		for skill: String in _moves(def,job):
			if _rules.skills.has(skill):
				return _skill_tag(skill)
	var perfect := ""
	var special := ""
	var chosen := ""
	var tier := 0
	for line in stack.affixes:
		var entry := GearDB.affix_entry(str(line.get("id","")))
		if entry.is_empty():
			continue
		var key: String = entry.stat
		if not _rules.skills.is_empty() and ArtAffixes.special(key):
			var skill := ArtAffixes.target(key,job)
			if _rules.skills.has(skill):
				return _skill_tag(skill)
		if chosen.is_empty() and _rules.stats.has(key):
			chosen = key
		if special.is_empty() and _rules.special and GearDB.mechanic(key):
			special = key
		if stack.legacy_roll:
			continue
		if perfect.is_empty() and _rules.perfect and GearDB.affix_perfect(line,def):
			perfect = key
		if _rules.tier > 0 and def.rarity in ["uncommon","rare"] and GearDB.variable(def):
			tier = maxi(tier,GearDB.affix_tier(entry,def,int(line.get("value",0))))
	if not chosen.is_empty():
		return I18n.f("Affix · %s",[ItemDB.stat_name(chosen)])
	if _rules.perfect and stack.epic_roll > 0 and GearDB.signature(def) and stack.epic_roll == EpicMarks.bounds(def).y:
		return I18n.f("Perfect · %s",[EpicMarks.title(def)])
	if _rules.holes > 0 and stack.max_sockets() >= _rules.holes:
		return I18n.f("%d sockets",[stack.max_sockets()])
	if _rules.quality > 0 and stack.quality >= _rules.quality:
		return I18n.f("Stock · %d%%",[stack.quality])
	if not perfect.is_empty():
		return I18n.f("Perfect · %s",[ItemDB.stat_name(perfect)])
	if _rules.tier > 0 and tier >= _rules.tier:
		return I18n.f("Tier %d affix",[tier])
	if not special.is_empty():
		return I18n.f("Special · %s",[ItemDB.stat_name(special)])
	if _rules.rarities.has(def.rarity):
		return I18n.t(ItemDB.rarity_name(def.rarity))
	return ""
