class_name KitSkills
extends RefCounted
## 战斗方案只收技能等级、六格快捷栏、指令锁和符文。SP 总量、重置次数和正在走的冷却属于角色。
## 读档时按保存方案时的职业检查。应用前用当前职业再试装一次，补回后来晋升得到的天生技能。
## 试装用独立的技能书，整套通过后 install 一次替换四项，由调用方统一通知界面和存档。

static func capture(book: SkillBook) -> Dictionary:
	return {
		"ranks": book.ranks.duplicate(), "hotbar": Array(book.hotbar),
		"locked": book.locked.keys(), "runes": book.runes.duplicate(),
	}

static func valid(raw: Variant, job: String) -> bool:
	return _read(raw, job).ok

static func _reject(reason: String = "invalid", id: Variant = "") -> Dictionary:
	return {"ok": false, "reason": reason, "item": id if id is String else "", "changes": 0}

## 先读全体等级再查前置。训练场借出的技能可跳过前置，照查职业、上限和快捷栏等约束。
static func _read(raw: Variant, job: String, book: SkillBook = null, loan: bool = false) -> Dictionary:
	if not JobDB.has(job) or not raw is Dictionary or raw.size() != 4:
		return _reject()
	if not raw.get("ranks") is Dictionary or not raw.get("runes") is Dictionary or not raw.get("locked") is Array:
		return _reject()
	if not raw.get("hotbar") is Array or raw.hotbar.size() != SkillBook.SLOT_COUNT:
		return _reject()
	var target := SkillBook.new()
	target.class_id = job
	for id: Variant in raw.ranks:
		if not id is String or not ItemDB.whole_number(raw.ranks[id], 1):
			return _reject("invalid", id)
		var def := SkillDB.skill(id)
		if def == null or not def.open_to(job) or int(raw.ranks[id]) > def.max_rank:
			return _reject("invalid", id)
		target.ranks[id] = int(raw.ranks[id])
	for tier: JobDef in JobDB.line(job):
		for id: String in SkillDB.granted_skills(tier.id):
			if book == null:
				if not target.is_learned(id):
					return _reject("invalid", id)
			elif not book.is_learned(id):
				return _reject("invalid", id)
			elif not target.is_learned(id):
				target.ranks[id] = 1
	if not loan:
		for id: String in target.ranks:
			if SkillDB.skill(id).granted and target.rank(id) == 1:
				continue
			if not target.requirements_met(id):
				return _reject("invalid", id)
	# 技能栏允许预排还没学的主动技能。同一个技能占两格会被 set_slot 自动挪走，须提前拒绝。
	for i in SkillBook.SLOT_COUNT:
		var id: Variant = raw.hotbar[i]
		if not id is String or (id != "" and (target.slot_of(id) >= 0 or not target.set_slot(i, id))):
			return _reject("invalid", id)
	for id: Variant in raw.locked:
		if not id is String or not target.toggle_lock(id):
			return _reject("invalid", id)
	for id: Variant in raw.runes:
		if not id is String or not raw.runes[id] is String or not target.inscribe(id, raw.runes[id]):
			return _reject("invalid", id)
	return {"ok": true, "reason": "", "item": "", "changes": 0, "target": target}

## 同一招改动多处只算一次。交换两招算两次，空格不计。
static func _changes(book: SkillBook, target: SkillBook) -> int:
	var changed := {}
	for pair: Array in [[book.ranks, target.ranks], [book.locked, target.locked], [book.runes, target.runes]]:
		var before: Dictionary = pair[0]
		var after: Dictionary = pair[1]
		for id: String in before.merged(after):
			if before.get(id) != after.get(id):
				changed[id] = true
	for i in SkillBook.SLOT_COUNT:
		if book.hotbar[i] != target.hotbar[i]:
			changed[book.hotbar[i]] = true
			changed[target.hotbar[i]] = true
	changed.erase("")
	return changed.size()

## 比对也用于训练场的临时方案，不要求当前等级和前置。
static func matches(book: SkillBook, raw: Dictionary) -> bool:
	var result := _read(raw, book.class_id, book, true)
	return result.ok and _changes(book, result.target) == 0

## 旧加点可全额收回，按整份 SP 预算核算。训练场的预算已经含借来的 SP。
static func plan(book: SkillBook, raw: Dictionary, level: int, loan: bool = false) -> Dictionary:
	var result := _read(raw, book.class_id, book, loan)
	if not result.ok:
		return result
	var target: SkillBook = result.target
	var left := book.sp_total
	for id: String in target.ranks:
		var def := SkillDB.skill(id)
		var rank := target.rank(id)
		if not loan and level < def.req_level and not (def.granted and rank == 1):
			return _reject("level", id)
		left -= SkillBook.sp_spent(def, rank)
		if left < 0:
			return _reject("sp", id)
	result.changes = _changes(book, target)
	return result

static func install(book: SkillBook, result: Dictionary) -> void:
	if not result.get("ok", false) or not result.get("target") is SkillBook:
		return
	var target: SkillBook = result.target
	book.ranks = target.ranks.duplicate()
	book.hotbar = target.hotbar.duplicate()
	book.locked = target.locked.duplicate()
	book.runes = target.runes.duplicate()
