class_name KitChart
extends RefCounted
## 战斗方案只存点亮的节点、形态绑定和镶孔。按人物当前的珠宝匣试算，收藏、词缀与材料始终归人物。
## valid 校验布局，plan 再看本次能否支付星点、是否有珠宝。install 只接受刚通过的试算，由人物统一刷新。

static func capture(stars: StarBook) -> Dictionary:
	return {"lit":stars.lit.keys(),"bindings":stars.bindings.duplicate(),"sockets":stars.jewels.sockets.duplicate()}

static func _shape(raw: Variant) -> bool:
	return ConstellationDB._keys(raw,["lit","bindings","sockets"]) and raw.lit is Array and raw.bindings is Dictionary and raw.sockets is Dictionary

static func matches(stars: StarBook, raw: Dictionary) -> bool:
	if not _shape(raw) or raw.lit.size() != stars.lit.size() or raw.bindings != stars.bindings or raw.sockets != stars.jewels.sockets:
		return false
	for id: String in stars.lit:
		if id not in raw.lit:
			return false
	return true

## 退星之后仍可通过桥接回中心。只沿方案现有的星路找，不能替它补点或依赖保存顺序。
static func _connected(lit: Dictionary) -> bool:
	if lit.is_empty():
		return true
	var reached := [ConstellationDB.CENTER]
	var index := 0
	while index < reached.size():
		for id: String in ConstellationDB.links[reached[index]]:
			if lit.has(id) and id not in reached:
				reached.append(id)
		index += 1
	return reached.size() == lit.size()+1

## 只传入私有副本。先借全图鉴复用镶嵌规则，重复的珠宝或技能须在自动挪位之前拒绝。
static func _layout(chart: StarBook, raw: Variant, job: String) -> bool:
	if not _shape(raw) or not JobDB.has(job):
		return false
	chart.reset()
	chart.jewels.use_class(job)
	chart.loan = true
	for id: Variant in raw.lit:
		if not id is String or not ConstellationDB.stars.has(id) or chart.lit.has(id):
			return false
		chart.lit[id] = true
	if not _connected(chart.lit):
		return false
	for form: Variant in raw.bindings:
		var skill: Variant = raw.bindings[form]
		if not form is String or not skill is String or skill.is_empty() or chart.form_for(skill) != "" or not chart.assign(form,skill,job):
			return false
	for root: Variant in raw.sockets:
		var stone: Variant = raw.sockets[root]
		if not root is String or not stone is String or chart.jewels.sockets.find_key(stone) != null or not chart.jewels.set_stone(root,stone,chart.lit):
			return false
	return true

static func valid(raw: Variant, job: String) -> bool:
	return _layout(StarBook.new(),raw,job)

## 每个点亮或退回的节点、改动的绑定或镶孔各算一处，原位替换只算一次。
static func _changes(before: Dictionary, after: Dictionary) -> int:
	var changed := 0
	for key: String in before.merged(after):
		if before.get(key) != after.get(key):
			changed += 1
	return changed

static func plan(stars: StarBook, raw: Dictionary, job: String, level: int) -> Dictionary:
	var chart := stars.preview_copy()
	var result := {"ok":false,"reason":"invalid","item":"","changes":0}
	if not _layout(chart,raw,job):
		return result
	chart.loan = stars.loan
	result.changes = _changes(stars.lit,chart.lit) + _changes(stars.bindings,chart.bindings) + _changes(stars.jewels.sockets,chart.jewels.sockets)
	if chart.left(level) < 0:
		result.reason = "points"
		return result
	for stone: String in chart.jewels.sockets.values():
		if chart.jewels.count(stone) <= 0:
			result.reason = "jewel"
			result.item = stone
			return result
	result.ok = true
	result.reason = ""
	result.chart = chart
	return result

static func install(stars: StarBook, result: Dictionary) -> void:
	if not result.get("ok",false) or not result.get("chart") is StarBook:
		return
	var chart: StarBook = result.chart
	stars.lit = chart.lit.duplicate()
	stars.bindings = chart.bindings.duplicate()
	stars.jewels.sockets = chart.jewels.sockets.duplicate()
