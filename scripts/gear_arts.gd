class_name GearArts
extends RefCounted
## 两招依次命中后，职业魔法石开启一次限时收招。第三招和三件套的命中奖励见 data/hunts.json。
## 装备战技只由当前职业与完好装备推导，不写入存档。单件可混搭，全部部件同时在身才加套装战技。
## items.json 的 technique 指向同职业主动攻击。kind 决定附加规则，value 是增量，开关写 1。
## 数值按技能叠加。施放只改本次攻击实例，不污染技能表、怪物或已经离手的攻击。
signal feedback(text: String)
const WINDOW := 5
var path: Dictionary = {}
var _room: Arena
var _until := 0
var _generation := 0
var _serial := 0
var _armed := 0
var _stone := ""
var _armor: Dictionary = {}
var _third_until := 0
var finisher: Dictionary = {}
var _values := {}
var _sources := {}

func rebuild(inventory: Inventory, job: String) -> void:
	_values.clear()
	_sources.clear()
	var counts := {}
	for worn: ItemStack in inventory.equipped.values():
		var item := worn.def
		if item.attune == "" or worn.is_broken() or not JobDB.owns(job, item.attune):
			continue
		_add(item.technique, item.display_name, item.desc, item.attune)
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
	if id != _stone or armor != _armor:
		clear_chain()
		_armor = armor
		_stone = id
	finisher = HuntDB.finisher(id) if id != "" else {}
	_set_path(BuildDB.current(inventory, job))

func _add(rule: Dictionary, title: String, text: String, owner: String) -> void:
	if rule.is_empty():
		return
	if not accepts(rule, owner):
		push_warning("GearArts: %s 的战技与职业或目标技能不符" % title)
		return
	for id: String in rule.skills:
		if not _values.has(id):
			_values[id] = {}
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

## 两个技能按表中顺序命中。一次起手所有判定共用一次机会；换套、读档和换房均不跨过去。
func _set_path(next: Dictionary) -> void:
	if next.get("id", "") != path.get("id", ""):
		clear_chain()
	path = next
	for move in path.get("moves", []):
		if not _sources.has(move.skill):
			_sources[move.skill] = []
		_sources[move.skill].append([path.name, move.desc])

func clear_chain() -> void:
	_generation += 1
	_until = 0
	_third_until = 0
	_room = null
	_armed = 0

func generation() -> int:
	return _generation

func step(id: String) -> int:
	if path.is_empty():
		return 0
	if id == path.moves[0].skill:
		return 1
	if id == path.moves[1].skill:
		return 2
	return 3 if not finisher.is_empty() and id == finisher.skill else 0

func window(player: Player) -> float:
	if _armed == 0 or not is_instance_valid(_room) or _room != player.arena or player.is_dead():
		return 0.0
	return clampf(float(_until - Engine.get_physics_frames()) / float(WINDOW * Engine.physics_ticks_per_second), 0.0, 1.0)

## 一次成功的一二连击只蓄一次第三招。消耗发生在起手，不按段数、命中敌人数重复计算。
func third_window(player: Player) -> float:
	if _third_until == 0 or player == null or not is_instance_valid(_room) or _room != player.arena or player.is_dead():
		return 0.0
	return clampf(float(_third_until - Engine.get_physics_frames()) / float(WINDOW * Engine.physics_ticks_per_second), 0.0, 1.0)

func prepare(move: AttackDef, player: Player = null) -> void:
	var order := step(move.skill)
	if order == 3:
		if third_window(player) > 0.0:
			_third_until = 0
			BuildMotion.apply(move, finisher, {"generation": _generation, "serial": _serial, "used": false, "rush": false})
		return
	if order == 0:
		return
	var rule: Dictionary = path.moves[order - 1]
	if order == 1:
		_serial += 1
		_third_until = 0
		_armed = 0
	BuildMotion.apply(move, rule, {"generation": _generation, "serial": _serial, "used": false, "rush": rule.pattern == "rush"})

## 由 BattleSpace 在有效命中无盾怪物时调用。后放的起手覆盖旧的；先放的远程追击不能等新起手命中。
func contact(player: Player, move: AttackDef) -> void:
	var mark := move.path_cast
	if mark.is_empty() or mark.used or mark.generation != _generation or mark.serial != _serial or player.is_dead():
		return
	mark.used = true
	var order := step(move.skill)
	if order == 3:
		# 只结算这次强化出手的首次有效直击。多段、穿透、折返共用标记，派生地裂不额外结算。
		if _armor.is_empty():
			return
		if _armor.cooldown > 0:
			var total := player.skills.cooldown_total(move.skill)
			var left := player.skills.cooldown_left(move.skill)
			if left > 0.0:
				player.skills.set_cooldown(move.skill, total, maxf(0.0, left - total * _armor.cooldown / 100.0))
		if _armor.hp > 0:
			player.restore_hp(ceili(player.max_hp * _armor.hp / 100.0))
		if _armor.mp > 0:
			player.mp = minf(player.max_mp, player.mp + ceili(player.max_mp * _armor.mp / 100.0))
	elif order == 1:
		_room = player.arena
		_armed = _serial
		_until = Engine.get_physics_frames() + WINDOW * Engine.physics_ticks_per_second
		feedback.emit(I18n.f("%s · %s ready", [I18n.t(path.name), I18n.t(SkillDB.skill(path.moves[1].skill).display_name)]))
	elif order == 2 and _armed == _serial and window(player) > 0.0:
		_armed = 0
		if not finisher.is_empty():
			_third_until = Engine.get_physics_frames() + WINDOW * Engine.physics_ticks_per_second
			feedback.emit(I18n.f("3 · %s ready", [I18n.t(SkillDB.skill(finisher.skill).display_name)]))
		var opener: String = path.moves[0].skill
		var book := player.skills
		var total := book.cooldown_total(opener)
		var left := book.cooldown_left(opener)
		var cut := minf(left, total * 0.5)
		if cut > 0.0:
			book.set_cooldown(opener, total, left - cut)
			if finisher.is_empty():
				feedback.emit(I18n.f("%s · %s −%s s", [I18n.t(path.name), I18n.t(SkillDB.skill(opener).display_name), I18n.num(cut, 1)]))
