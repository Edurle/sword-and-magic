class_name GearArts
extends RefCounted
## 通用首领散件使用相同的施放记录，独立判断命中条件与冷却。
## 单件变招自由衔接。两种变招命中，返还先手冷却。魔法石独立记录任意两种攻击技能的命中。
## 充能只强化魔法石对应技能的一次出手。换装改变规则或离开房间时作废，不写入存档。
## 装备战技只由当前职业与完好装备推导，不写入存档。单件可混搭，全部部件同时在身才加套装战技。
## items.json 的 technique 指向同职业主动攻击。kind 决定附加规则，value 是增量，开关写 1。
## 数值按技能叠加。施放只改本次攻击实例，不污染技能表、怪物或已经离手的攻击。
## 同次施放的各段共用首次直击、首次追空和第二个不同目标的记录。所有衍生震波都不计入。
signal feedback(text: String)
## 记录只在效果实际发生时发送，内容只含物品、技能和效果的原始标识与数值。界面自行翻译。
signal triggered(kind: String, detail: Dictionary)
const COMBAT_STATS := ["rush_lift", "field_pull", "air_echo", "pack_cd", "field_size",
	"shot_range", "air_mp", "link_mp", "stone_time", "rush_distance"]
var trophies := TrophyArts.new()
## 有效配对由完好装备和当前刻印得出。重选配对不会刷新共享冷却。
var links := GearLinks.new()
## 施加异常与普攻收招独立于首领附伤的接招冷却。
var ailments := GearAilments.new()
var _mods := {}
const WINDOW := 5
const ALTER_HINT := "Hit unshielded foes with two different altered skills within 5s to refund half the first cooldown."
const STONE_HINT := "Hit unshielded foes with any two different attack skills within 5s. One empowered cast. Base charge lasts 5s."
var _moves := {}
var _room: Arena
var _generation := 0
var _serial := 0
var _last_hit := 0
var _first := ""
var _first_until := 0
var _seed := ""
var _seed_until := 0
var _charged_until := 0
var _stone := ""
var _armor: Dictionary = {}
var finisher: Dictionary = {}
var _values := {}
var _sources := {}

func rebuild(inventory: Inventory, job: String, totals: Dictionary = {}) -> void:
	if totals.is_empty():
		totals = inventory.stat_totals()
	var mods := {}
	for key: String in COMBAT_STATS:
		if totals.get(key, 0) > 0:
			mods[key] = int(totals[key])
	_values.clear()
	_sources.clear()
	var counts := {}
	var moves := {}
	for worn: ItemStack in inventory.equipped.values():
		var item := worn.def
		if item.attune == "" or worn.is_broken() or not JobDB.owns(job, item.attune):
			continue
		_add(item.technique, item.display_name, item.desc, item.attune)
		for rule: Dictionary in GearMoveDB.moves(item.id):
			moves[rule.skill] = rule
			if not _sources.has(rule.skill):
				_sources[rule.skill] = []
			_sources[rule.skill].append([item.display_name, rule.desc])
		if item.set_id != "":
			counts[item.set_id] = counts.get(item.set_id, 0) + 1
	for id: String in counts:
		var group := ItemDB.item_set(id)
		if group != null and counts[id] == group.items.size():
			_add(group.technique, group.display_name, group.desc, group.items[0].attune)
	var stone: ItemStack = inventory.equipped.get("magic_stone")
	var id := ""
	if stone != null and not stone.is_broken() and not stone.def.attune.is_empty() and JobDB.owns(job, stone.def.attune):
		id = stone.def.id
	var armor := HuntDB.outfit(inventory.set_counts())
	var pairs_changed := links.rebuild(inventory)
	var ailments_changed := ailments.rebuild(inventory)
	if trophies.rebuild(inventory) or pairs_changed or ailments_changed or id != _stone or armor != _armor or moves != _moves or mods != _mods:
		clear_chain()
		_mods = mods
		_moves = moves
		_armor = armor
		_stone = id
	finisher = HuntDB.finisher(id) if id != "" else {}

func _add(rule: Dictionary, title: String, text: String, owner: String) -> void:
	if rule.is_empty():
		return
	if not accepts(rule, owner):
		push_warning("GearArts: %s 的战技与职业或目标技能不符" % title)
		return
	for id: String in rule.skills:
		if not _values.has(id):
			_values[id] = {}
		if not _sources.has(id):
			_sources[id] = []
		_values[id][rule.kind] = value(id, rule.kind) + rule.value
		_sources[id].append([title, text])

func value(id: String, kind: String) -> int:
	return _values[id].get(kind, 0) if _values.has(id) else 0

## 回报数值也供技能说明使用。出手时存一份，途中更换装备不影响末段。
func drive(skill: SkillDef) -> Dictionary:
	var amounts := skill.drive.duplicate()
	for kind: String in amounts:
		amounts[kind] += value(skill.id, kind)
	return amounts

func linked(id: String) -> bool:
	return _sources.has(id)

func notes(id: String) -> PackedStringArray:
	var lines: PackedStringArray = []
	var previous := ""
	for entry: Array in _sources.get(id, []):
		if entry[0] == previous and not lines.is_empty():
			lines[lines.size() - 1] += " " + I18n.t(entry[1])
		else:
			lines.append(I18n.t(entry[0]) + " · " + I18n.t(entry[1]))
		previous = entry[0]
	return lines

## ItemDB 先于技能表加载。这里在两表就绪后核对职业、目标技能与效果，错误配置整条忽略。
static func accepts(rule: Dictionary, owner: String) -> bool:
	for id: String in rule.skills:
		var skill := SkillDB.skill(id)
		if skill == null or skill.owner_class != owner or skill.type != SkillDef.Type.ATTACK or skill.hits.is_empty():
			return false
		var first: Dictionary = skill.hits[0]
		match rule.kind:
			"will", "extend", "recover":
				if not skill.drive.has(rule.kind):
					return false
			"poise", "rage_guard":
				var gauge := JobDB.special(owner)
				if gauge == null or gauge.bloodthirst == null or skill.hits.back().kind != AttackDef.Kind.MELEE:
					return false
			"air_aim", "aim":
				var gauge := JobDB.special(owner)
				if gauge == null or gauge.gain.get("basic", 0) <= 0 or gauge.bloodthirst != null or skill.hits.size() != 1:
					return false
				if rule.kind == "air_aim":
					if first.kind != AttackDef.Kind.FIELD or not first.pulse_only:
						return false
				elif first.kind not in [AttackDef.Kind.MELEE, AttackDef.Kind.SHOT]:
					return false
			"pierce":
				if not skill.hits.all(func(h: Dictionary) -> bool: return h.kind == AttackDef.Kind.SHOT and not h.pierce):
					return false
			"pull":
				if first.kind != AttackDef.Kind.FIELD:
					return false
			"restart":
				if not skill.quench:
					return false
			"heat":
				var gauge := JobDB.special(owner)
				if gauge == null or gauge.overheat == null or skill.discharge or skill.quench:
					return false
			"newest":
				if not skill.spend_sigil:
					return false
			"echo":
				if not skill.bursts_sigils or not skill.weaves.has("all"):
					return false
			"power", "mana":
				pass
			_:
				return false
	return true

## 只改 SkillDB.attack 创建的新实例。出手时固定本次的多段、特殊状态与命中奖励。
func apply(move: AttackDef, raging: bool) -> void:
	var id := move.skill
	if not linked(id):
		return
	move.aim_gain += value(id, "aim")
	move.air_aim = value(id, "air_aim")
	move.pull += value(id, "pull")
	var last: AttackDef = move if move.segments.is_empty() else move.segments.back()
	last.poise += value(id, "poise")
	for segment: AttackDef in [move] + move.segments:
		if raging and value(id, "rage_guard") > 0:
			segment.super_armor = true
		if value(id, "pierce") > 0:
			segment.pierce = true

func variant(id: String) -> Dictionary:
	return _moves.get(id, {})

func clear_chain() -> void:
	trophies.reset()
	links.reset()
	ailments.reset()
	_generation += 1
	_first = ""
	_seed = ""
	_charged_until = 0
	_room = null

func charge_duration() -> int:
	return WINDOW + int(_mods.get("stone_time", 0))

func charge_window(player: Player) -> float:
	if _charged_until == 0 or not is_instance_valid(_room) or _room != player.arena or player.is_dead():
		return 0.0
	return clampf(float(_charged_until - Engine.get_physics_frames()) / float(charge_duration() * Engine.physics_ticks_per_second), 0.0, 1.0)

## 仍由 Player 核对取消点、空中限制、资源与冷却。
func can_link(move: AttackDef, target: String, player: Player) -> bool:
	if move.skill == target or move.gear_cast.get("generation", -1) != _generation or _room != player.arena:
		return false
	return (_moves.has(move.skill) and _moves.has(target)) or (finisher.get("skill") == target and charge_window(player) > 0.0)

## 星盘和符文查看常态技能的装备改写，不消费临时蓄势，不创建战斗触发记录。
func preview(move: AttackDef) -> void:
	BuildMotion.apply(move,variant(move.skill),{})
	BuildMotion.modify(move,_mods)

func prepare(move: AttackDef, player: Player) -> void:
	if move.skill.is_empty() or move.branch or (trophies.equipped.is_empty() and _mods.is_empty() and finisher.is_empty() and not _moves.has(move.skill)):
		return
	if _room != player.arena:
		clear_chain()
		_room = player.arena
	var charged: bool = finisher.get("skill") == move.skill and charge_window(player) > 0.0
	var rule := finisher if charged else variant(move.skill)
	if charged:
		_charged_until = 0
		triggered.emit("empowered", {"item":_stone, "skill":move.skill})
	_serial += 1
	var mark := {"generation": _generation, "serial": _serial, "used": false, "rush": rule.get("pattern") == "rush", "charged": charged}
	mark.mods = _mods
	mark.impact = rule if rule.get("pattern") == "impact" else {}
	BuildMotion.apply(move, rule, mark)
	BuildMotion.modify(move, _mods)

## 仅接受本房间、当前装备的主动技能。先结算招式自带的异常，再补装备效果。
func inflict(p: Player, move: AttackDef, m: Monster) -> void:
	if not move.branch and _room == p.arena and move.gear_cast.get("generation", -1) == _generation:
		ailments.on_skill(p, move, m)

## 只在有效命中时调用，区分原生附伤开窗和玩家的新技能接招。
func gear_hit(p: Player, move: AttackDef, m: Monster, airborne: bool, broken: bool) -> int:
	if _room != p.arena or links.routes.is_empty():
		return 0
	if move.branch:
		if not move.link_seed.is_empty():
			links.landed(p, move, m, _serial)
		return 0
	if move.gear_cast.get("generation", -1) != _generation:
		return 0
	return links.close(p, move, m, airborne, broken)

## BattleSpace 在结算击飞前取浮空状态，只报告造成伤害的无盾命中。
func contact(player: Player, move: AttackDef, target: Monster = null, airborne := false) -> void:
	var mark := move.gear_cast
	if mark.is_empty() or mark.generation != _generation or _room != player.arena or player.is_dead() or move.branch:
		return
	if target != null:
		trophies.contact(player,move,target,airborne)
		if not mark.used and not mark.impact.is_empty():
			BuildMotion.impact(player, move, target.global_position, mark.impact)
		if airborne and not mark.has("air_paid"):
			mark.air_paid = true
			if _mods.has("air_mp"):
				player.mp = minf(player.max_mp, player.mp + _mods.air_mp)
			if _mods.has("air_echo"):
				triggered.emit("air", {"skill":move.skill})
				GearMoveDB.ensure_loaded()
				BuildMotion.impact(player, move, target.global_position, {"art": GearMoveDB.air_art, "damage": _mods.air_echo})
		if _mods.has("pack_cd") and not mark.has("crowd_paid"):
			if not mark.has("first_victim"):
				mark.first_victim = target.get_instance_id()
			elif mark.first_victim != target.get_instance_id():
				mark.crowd_paid = true
				var saved := refund_cooldown(player.skills, move.skill, _mods.pack_cd)
				if saved > 0.0:
					triggered.emit("pack", {"skill":move.skill, "seconds":saved})
	if mark.used:
		return
	mark.used = true
	if mark.charged:
		# 只结算这次强化出手的首次有效直击。多段、穿透、折返共用标记，派生地裂不额外结算。
		if _armor.is_empty():
			return
		if _armor.cooldown > 0:
			refund_cooldown(player.skills, move.skill, _armor.cooldown)
		if _armor.hp > 0:
			player.recover(ceili(player.max_hp * _armor.hp / 100.0))
		if _armor.mp > 0:
			player.mp = minf(player.max_mp, player.mp + ceili(player.max_mp * _armor.mp / 100.0))
		return
	if mark.serial <= _last_hit:
		return
	_last_hit = mark.serial
	var now := Engine.get_physics_frames()
	var deadline := now + WINDOW * Engine.physics_ticks_per_second
	var charged := false
	if not finisher.is_empty() and _charged_until <= now:
		if _seed_until > now and not _seed.is_empty() and _seed != move.skill:
			_charged_until = now + charge_duration() * Engine.physics_ticks_per_second
			_seed = ""
			charged = true
			triggered.emit("charged", {"item":_stone, "skill":move.skill})
			feedback.emit(I18n.f("%s charged", [I18n.t(ItemDB.item(_stone).display_name)]))
		else:
			_seed = move.skill
			_seed_until = deadline
	if not _moves.has(move.skill):
		return
	if _first.is_empty() or _first == move.skill or _first_until <= now:
		_first = move.skill
		_first_until = deadline
		return
	var opener := _first
	_first = ""
	if _mods.has("link_mp"):
		player.mp = minf(player.max_mp, player.mp + _mods.link_mp)
	var cut := refund_cooldown(player.skills, opener, 50)
	if cut > 0.0:
		triggered.emit("refund", {"skill":opener, "seconds":cut})
	if cut > 0.0 and not charged:
		feedback.emit(I18n.f("%s  −%s s", [I18n.t(SkillDB.skill(opener).display_name), I18n.num(cut, 1)]))

func refund_cooldown(book: SkillBook, skill: String, percent: float) -> float:
	var total := book.cooldown_total(skill)
	var left := book.cooldown_left(skill)
	var cut := minf(left, total * percent / 100.0)
	if cut > 0.0:
		book.set_cooldown(skill, total, left - cut)
	return cut
