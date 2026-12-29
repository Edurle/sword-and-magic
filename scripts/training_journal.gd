class_name TrainingJournal
extends RefCounted
## 取消衔接以出招标识和实际省下的动作毫秒数保存，回看时才翻译。
## 受击事件单列，保留当时的离地高度，不混入伤害和连击数。
## 每轮独立的战斗记录。时间从第一条事件开始，用战斗物理时间，不把暂停查看的时间记进连招。
## 只留标识、原文键和数值，不留场地、怪物或已翻译文本。同一拍同一来源的群体伤害合并显示。
const LIMIT := 180
const GEAR_LIMIT := 80
var events: Array[Dictionary] = []
var gear: Array[Dictionary] = []
var gear_count := 0
var clock := 0.0
var streak := 0
var opponent := ""
var stage := ""
var phase := 0
var tier := 0

## 时间条左侧是保留下来的最早记录，点击时优先选中同一时刻最新的一条。
static func nearest(rows: Array[Dictionary], fraction: float) -> int:
	if rows.is_empty():
		return -1
	var aim := lerpf(rows[0].time, rows.back().time, clampf(fraction, 0.0, 1.0))
	var index := rows.size()-1
	for i in range(rows.size()-2, -1, -1):
		if absf(rows[i].time - aim) < absf(rows[index].time - aim):
			index = i
	return index

func advance(delta: float) -> void:
	if not events.is_empty():
		clock += delta

func record(kind: String, info: Dictionary) -> void:
	events.append({"time":clock, "kind":kind, "info":info})
	if events.size() > LIMIT:
		events.pop_front()

func strike(key: String, amount: int, combo: int) -> void:
	var dot := key.begins_with("dot/")
	if not dot:
		streak = combo
	var kind := "tick" if dot else "hit"
	for i in range(events.size()-1, -1, -1):
		var row := events[i]
		if row.time != clock or row.kind == "cast":
			break
		if row.kind == kind and row.info.key == key:
			row.info.damage += amount
			row.info.hits += 1
			row.info.combo = combo
			return
	record(kind, {"key":key, "damage":amount, "hits":1, "combo":combo})

func check_combo(counter: ComboCounter) -> void:
	if streak > 0 and not counter.active():
		record("break", {"combo":streak})
		streak = 0

## 装备记录有自己的上限，持续伤害再密也不会挤掉稀疏的触发。
func proc(p: Player, effect: String, detail: Dictionary) -> void:
	var info := detail.duplicate(true)
	info.effect_type = effect
	if effect in ["inflict", "reaction"]:
		var family: String = info.get("family", info.key)
		var items: Array[String] = []
		for piece: ItemStack in p.inventory.equipped.values():
			var power := GearAilmentDB.power_id(p.inventory, piece)
			if GearAilmentDB.kind_for(power) != family:
				continue
			if power != GearAilmentDB.rule(family).catalyst or info.get("boost", false):
				items.append(piece.def.id)
		info.items = items
	elif effect == "trophy":
		var slot := ItemDB.item(info.item).slot
		var equipped: ItemStack = p.inventory.equipped.get(slot)
		info.trigger = ImprintDB.trigger_id(equipped) if equipped != null else info.item
	record("gear", info)
	gear_count += 1
	gear.append(events.back())
	if gear.size() > GEAR_LIMIT:
		gear.pop_front()

## 读取运行中的层，显示剩余最久一层的时长，与怪物名牌一致。收招机会也走正式判定。
static func statuses(p: Player, m: Monster) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not is_instance_valid(m) or m.arena != p.arena or m.is_dead() or m.is_gone():
		return rows
	var pick := p.arts.ailments.choice(p, m)
	for key: String in m.ailments:
		var layers: Array = m.ailments[key].layers
		if layers.is_empty():
			continue
		var longest: Dictionary = layers.front()
		for layer: Dictionary in layers:
			if layer.left > longest.left:
				longest = layer
		var ready: bool = pick.get("key", "") == key
		var r := {"key":key, "count":layers.size(), "left":longest.left, "total":longest.total,
			"ready":pick.kind if ready else "", "charge":GearAilments.charge(pick) if ready and key == "shock" else -1}
		if ready:
			rows.push_front(r)
		else:
			rows.append(r)
	return rows

static func _item(id: String) -> String:
	return I18n.t(ItemDB.item(id).display_name)

static func _skill(id: String) -> String:
	return I18n.t(SkillDB.skill(id).display_name) if SkillDB.has(id) else ""

static func _ailment(key: String) -> String:
	return I18n.t(AilmentDB.ailment(key).display_name)

static func _gear(info: Dictionary) -> Array:
	var name := _item(info.item) if info.has("item") else ""
	var skill := _skill(info.get("skill", ""))
	match info.effect_type:
		"base":
			return [BaseTraits.title(ItemDB.item(info.item)) + " · " + RuneWords.title(info.word),
				BaseTraits.describe_value(ItemDB.item(info.item),info.power)]
		"word":
			var title := RuneWords.title(info.id)
			return [title if skill.is_empty() else title + " · " + skill, RuneWords.description(info.id)]
		"epic":
			return [name, EpicMarks.describe(ItemDB.item(info.item), int(info.power))]
		"surge":
			var label := I18n.t("Triggered") if skill.is_empty() else skill
			return [label, SurgeText.line(info.key, I18n.num(info.power))]
		"trophy":
			return [name, ImprintDB.trigger_text(info.trigger) + "  ·  " + ImprintDB.effect_text(info.effect)]
		"link":
			return [GearLinkDB.title(info.key), name + "  →  " + _item(info.other) + "    " + _skill(info.opener) + "  →  " + skill]
		"inflict", "reaction":
			var sources := PackedStringArray()
			for id: String in info.items:
				sources.append(_item(id))
			var title := GearAilmentDB.title(info.key) if info.effect_type == "reaction" else I18n.f("Inflict %s", [_ailment(info.key)])
			return [title, " + ".join(sources) + ("    ·    " + skill if skill != "" else "")]
		"charged": return [name, skill + "   ·   " + I18n.t("Stone charged")]
		"empowered": return [name, skill + "   ·   " + I18n.t("Empowered cast")]
		"air": return [I18n.t("Air follow-up"), skill]
		"tremor": return [name, skill + "   ·   " + I18n.t("Extra tremor")]
		"stars": return [name, skill + "   ·   " + I18n.f("Stars  %s/3", [I18n.num(info.count)])]
		"riposte": return [name, skill + "   ·   " + I18n.t("Riposte · Strike now")]
	if name == "":
		name = I18n.t("Group cooldown refund") if info.effect_type == "pack" else I18n.t("Chain cooldown refund")
	return [name, I18n.f("%s  −%s s", [skill, I18n.num(info.seconds, 1)])]

## 依次是类别、来源和结果，直到显示才翻译。
func transitions() -> Array[Dictionary]:
	return events.filter(func(row: Dictionary) -> bool: return row.kind == "cancel")

static func destination(action: String) -> String:
	match action:
		"dash": return I18n.t("Dash cancel")
		"jump": return I18n.t("Jump")
		"basic": return I18n.t("Basic strike")
	return TrainingReport.title(action)

static func describe(row: Dictionary) -> Array:
	var info: Dictionary = row.info
	match row.kind:
		"bond":
			return [I18n.t("Jewel bond"),BondText.title(info.kind),BondText.effect(info)]
		"relic":
			return [I18n.t("Class legends"),JewelDB.title(info.id),RelicText.description(info.id,info.rule)[0]]
		"counter":
			var detail := I18n.t(info.target)
			if info.ms > 0:
				detail += "  −%d ms" % info.ms
			if info.bonus > 0:
				detail += "  +%d%%" % info.bonus
			return [I18n.t("Counterplay"), I18n.t(info.key), detail]
		"defense":
			var delay := I18n.f("Contact after %s ms", [I18n.num(info.delay)]) if info.has("delay") else ""
			return [I18n.t("Active defense"), I18n.t(info.action), delay]
		"air":
			var name := I18n.f("Air combo %d", [info.step]) if info.has("step") else I18n.t(info.action)
			return [I18n.t("Air combat"), name, I18n.t(info.target) if info.target != "" else ""]
		"cast": return [I18n.t("Action"), TrainingReport.title(info.key), ""]
		"cancel":
			var source := _skill(info.source)
			var to := destination(info.target)
			if info.mode == "miss":
				return [I18n.t("No contact"), source, I18n.f("%s  ·  not executed", [to])]
			var kind := I18n.t("Hit cancel") if info.mode == "hit" else I18n.t("Skill link")
			return [kind, source, I18n.f("%s  ·  saved %s ms", [to, I18n.num(info.saved)])]
		"motion": return [I18n.t("Hit reaction"), HitPhysics.title(info.event), I18n.f("%s  ·  %s px", [I18n.t(info.target), I18n.num(info.height)])]
		"boss": return [I18n.t("Boss move"), I18n.t(info.name), ""]
		"break": return [I18n.t("Combo ended"), I18n.f("%s hits", [I18n.num(info.combo)]), ""]
		"status": return [I18n.t("Applied"), _ailment(info.key), I18n.t(info.target)]
		"gear":
			var pair := _gear(info)
			return [I18n.t("Equipment"), pair[0], pair[1]]
	var dot: bool = row.kind == "tick"
	var result := I18n.f("Damage  %s", [I18n.num(info.damage)])
	if info.hits > 1:
		result += "    ·    " + I18n.f("%s hits", [I18n.num(info.hits)])
	if not dot:
		result += "    ·    " + I18n.f("Combo  %s", [I18n.num(info.combo)])
	return [I18n.t("Periodic") if dot else I18n.t("Impact"), TrainingReport.title(info.key), result]
