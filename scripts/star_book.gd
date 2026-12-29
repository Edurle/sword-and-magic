class_name StarBook
extends RefCounted
## 每个角色独立的星盘。点亮走最省星点的路径；退星时重新搜索通往中心的路线，只收回失联部分。
## 普通珠宝仅计入当前词缀，前缀加到角色总属性，后缀在珠宝共鸣之后叠加到改型。
## 星点由等级推导。训练借点不存盘。形态与技能一对一，可先预设尚未学会的技能。
signal changed
var lit := {}
var bindings := {}
## 珠宝匣随角色存档。重置只卸下在用的珠宝，不能删除收集进度。
var jewels := JewelCase.new()
var loan := false:
	set(value):
		loan = value
		jewels.loan = value

func _init() -> void:
	ConstellationDB.ensure_loaded()
	jewels.changed.connect(changed.emit)

func cost(ids: Array) -> int:
	var n := 0
	for id: String in ids:
		n += int(ConstellationDB.stars[id].cost)
	return n

func left(level: int) -> int:
	return ConstellationDB.budget(level,loan)-cost(lit.keys())

## 路径边权是进入下一颗星的花费。已点星都可作为起点，不重复花费。
func path(to: String) -> Array:
	if lit.has(to) or not ConstellationDB.stars.has(to):
		return []
	var open := {ConstellationDB.CENTER:0}
	for id: String in lit:
		open[id] = 0
	var previous := {}
	var visited := {}
	while not open.is_empty():
		var here: String = open.keys()[0]
		for id: String in open:
			if open[id] < open[here]:
				here = id
		if here == to:
			var route := []
			while previous.has(here):
				route.push_front(here)
				here = previous[here]
			return route
		var current: int = open[here]
		open.erase(here)
		visited[here] = true
		for id: String in ConstellationDB.links[here]:
			if visited.has(id) or id == ConstellationDB.CENTER:
				continue
			var price: int = current+ConstellationDB.stars[id].cost
			if price < open.get(id,999):
				open[id] = price
				previous[id] = here
	return []

func light(id: String, level: int) -> bool:
	var route := path(id)
	if route.is_empty() or cost(route) > left(level):
		return false
	for step: String in route:
		lit[step] = true
	changed.emit()
	return true

func lost(id: String) -> Array:
	if not lit.has(id):
		return []
	var queue := [ConstellationDB.CENTER]
	var index := 0
	while index < queue.size():
		var here: String = queue[index]
		index += 1
		for next: String in ConstellationDB.links[here]:
			if next != id and lit.has(next) and next not in queue:
				queue.append(next)
	return lit.keys().filter(func(key: String) -> bool: return key not in queue)

func refund(id: String) -> bool:
	var remove := lost(id)
	if remove.is_empty():
		return false
	for key: String in remove:
		lit.erase(key)
		bindings.erase(ConstellationDB.stars[key].get("form",""))
	jewels.prune(lit)
	changed.emit()
	return true

func reset() -> void:
	lit.clear()
	bindings.clear()
	jewels.sockets.clear()
	changed.emit()

func unlocked(form: String) -> bool:
	for key: String in lit:
		if ConstellationDB.stars[key].get("form") == form:
			return true
	return false

func form_for(skill: String) -> String:
	var form: Variant = bindings.find_key(skill)
	return form if form != null else ""

func assign(form: String, skill: String, job: String) -> bool:
	if not unlocked(form) or (skill != "" and skill not in ConstellationDB.skills(job)):
		return false
	bindings.erase(form)
	if skill != "":
		bindings.erase(form_for(skill))
		bindings[form] = skill
	changed.emit()
	return true

func set_class(job: String) -> void:
	jewels.use_class(job)
	var available := ConstellationDB.skills(job)
	for key: String in bindings.keys():
		if bindings[key] not in available:
			bindings.erase(key)
	changed.emit()

static func _sum(total: Dictionary, add: Dictionary) -> void:
	for key: String in add:
		total[key] = int(total.get(key,0))+int(add[key])

## 双珠按实际镶孔与词缀即时共鸣，绑定技能在职业传奇拆段后结算。预览和训练使用自己的星盘。
func bond() -> Dictionary:
	return GemBond.read(jewels,lit)

## 预览不借用原版的镶嵌状态；训练借用的珠宝可能没有正式收集进度。
func preview_copy() -> StarBook:
	var copy := StarBook.new()
	copy.apply_save(to_save())
	copy.jewels.sockets = jewels.sockets.duplicate()
	copy.jewels.use_class(jewels.job)
	copy.loan = loan
	return copy

## 无需绑定的特殊机制。所有角色共享规则表，角色只保存点亮的节点。
## 传奇不需要绑定到特定星路。只在已点亮的镶孔生效，星路越完整，收益越强。
func legend(id: String) -> Dictionary:
	var root: Variant = jewels.sockets.find_key(id)
	if root == null or not lit.has(root) or not LegendDB.has(id) or not jewels.allowed(id):
		return {}
	return LegendDB.effect(id,JewelCase.scale(root,LegendDB.entry(id),lit))

func rule(id: String) -> Dictionary:
	if not lit.has(id):
		return {}
	var base: Dictionary = ConstellationDB.stars[id].get("rule",{})
	var edits := jewels.edits(id,lit)
	return base if edits.is_empty() else base.merged(edits,true)

func stats() -> Dictionary:
	var total := jewels.bonus(lit)
	GemTraits.add_stats(total,jewels,lit)
	for id: String in lit:
		_sum(total,ConstellationDB.stars[id].get("stats",{}))
	return total

static func amount(rule: Dictionary, bonuses: Dictionary) -> int:
	var base := 0.0
	for key: String in rule.source:
		base += float(bonuses.get(key,0))
	return mini(int(rule.max),floori(maxf(0,base)/rule.step)*int(rule.amount))

## 属性转化只读人物已经合并的装备、特性、星点和增益，不反写属性，不会循环增幅。
func mods(bonuses: Dictionary) -> Dictionary:
	var out := {}
	for id: String in lit:
		var star: Dictionary = ConstellationDB.stars[id]
		_sum(out,star.get("mods",{}))
		if star.has("convert"):
			var rule: Dictionary = star.convert
			var key: String = rule["yield"]
			out[key] = int(out.get(key,0))+amount(rule,bonuses)
	for form: String in ConstellationDB.FORMS:
		var edit := jewels.edits(form,lit)
		if not edit.is_empty():
			out[form] = edit
	GemTraits.add_mods(out,jewels,lit)
	return out

func to_save() -> Dictionary:
	var collection := jewels.to_save()
	if lit.is_empty() and collection.is_empty():
		return {}
	var save := {"lit":lit.keys(),"bindings":bindings.duplicate()}
	if not collection.is_empty():
		save.jewels = collection
	return save

## 读档和面板试算不发 changed。人物会在整份档案就位后统一刷新属性。
func apply_save(raw: Dictionary) -> void:
	lit.clear()
	for id: String in raw.get("lit",[]):
		lit[id] = true
	bindings = raw.get("bindings",{}).duplicate()
	jewels.apply_save(raw.get("jewels",{}))
	loan = false

## 修复只用已有节点。重连退过点的路径不能依赖点亮先后，更不能为了接通而免费补星。
static func sanitize(raw: Variant, level: int, job: String, errors: PackedStringArray) -> Dictionary:
	if raw is Dictionary and raw.is_empty():
		return {}
	if not raw is Dictionary or not raw.get("lit") is Array or not raw.get("bindings") is Dictionary:
		errors.append("星盘格式错误")
		return {}
	var book := StarBook.new()
	book.jewels.use_class(job)
	var pending := {}
	for id: Variant in raw.lit:
		if id is String and ConstellationDB.stars.has(id) and not pending.has(id):
			pending[id] = true
		else:
			errors.append("星盘存在重复或未知节点")
	var budget := ConstellationDB.budget(level)
	var connected := {ConstellationDB.CENTER:true}
	var progress := true
	while progress:
		progress = false
		for id: String in pending.keys():
			var price: int = ConstellationDB.stars[id].cost
			if price <= budget and ConstellationDB.links[id].any(func(k: String) -> bool: return connected.has(k)):
				book.lit[id] = true
				connected[id] = true
				budget -= price
				pending.erase(id)
				progress = true
	if not pending.is_empty():
		errors.append("星盘存在孤立节点或超过等级预算")
	for form: Variant in raw.bindings:
		var skill: Variant = raw.bindings[form]
		if not form is String or not skill is String or skill.is_empty() or book.form_for(skill) != "" or not book.assign(form,skill,job):
			errors.append("星盘技能绑定无效")
	book.jewels.sanitize(raw.get("jewels",{}),book.lit,errors)
	return book.to_save()
