class_name RuneWords
extends RefCounted
## data/rune_words.json。配方只按单件白色散件从左到右的完整孔序解析。
## 存档记录角色已经发现的 id，不保存战斗数值。换装、磨损与技能预览都读实际装备。
const PATH := "res://data/rune_words.json"
const PREFIX := "word_"
## 受支持的战斗行为、所需孔数和参数上限。数据不得指定额外的脚本或属性。
const LIMITS := {
	"cleave":[3, 80, {"loss":99}],
	"pierce":[3, 5, {}],
	"spring":[3, 15, {"cooldown_ms":30000}],
	"fork":[4, 100, {"slope":80}],
	"ripple":[4, 3, {}],
	"plague":[4, 80, {"cooldown_ms":30000, "range":1200, "duration_ms":8000}],
	"comet":[5, 250, {"cooldown_ms":30000, "delay_ms":1200, "radius":600, "depth":300}],
	"vortex":[5, 80, {"pull":1200}],
	"crush":[5, 80, {"poise":10, "loss":100}],
	"briar":[3, 3000, {"cooldown_ms": 30000}],
	"anvil":[3, 1500, {"loss": 99}],
	"relay":[3, 90, {"duration_ms": 8000, "range": 1200, "cooldown_ms": 30000}],
	"rime":[4, 2500, {"cooldown_ms": 30000}],
	"raptor":[4, 100, {}],
	"hail":[4, 7000, {"cooldown_ms": 30000}],
	"undertow":[5, 50, {}],
	"rift":[5, 250, {"radius": 600, "depth": 300, "cooldown_ms": 30000}],
	"ballista":[5, 100, {}]
}
static var errors: Array[String] = []
static var _loaded := false
static var _rules := {}

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var file := FileAccess.open(PATH,FileAccess.READ)
	_rules = parse(JSON.parse_string(file.get_as_text()) if file != null else null,errors)
	for issue: String in errors:
		push_warning("RuneWords: " + issue)

static func _valid(row: Variant) -> bool:
	if not row is Dictionary or row.size() != 7 or not row.has_all(["id","name","order","hint","desc","power","params"]):
		return false
	for key: String in ["id","name","hint","desc"]:
		if not row[key] is String or row[key].strip_edges().is_empty():
			return false
	if not LIMITS.has(row.id) or not row.order is Array or not row.params is Dictionary:
		return false
	var limits: Array = LIMITS[row.id]
	if row.order.size() != limits[0] or row.params.size() != limits[2].size() or not ItemDB.whole_number(row.power,1) or row.power > limits[1]:
		return false
	for id: Variant in row.order:
		if not id is String or not WhiteSockets.materials().has(id):
			return false
	for key: String in limits[2]:
		if not ItemDB.whole_number(row.params.get(key),1) or row.params[key] > limits[2][key]:
			return false
	return true

static func parse(raw: Variant, issues: Array[String]) -> Dictionary:
	var out := {}
	if not raw is Array:
		issues.append("配方表需要数组")
		return out
	var names := {}
	var orders := {}
	for row: Variant in raw:
		if not _valid(row):
			issues.append("无效的配方、材料、孔数或战斗参数 " + str(row))
			continue
		var signature := ",".join(row.order)
		if out.has(row.id) or names.has(row.name) or orders.has(signature):
			issues.append("配方 id、名称或孔序重复 " + row.id)
			continue
		names[row.name] = true
		orders[signature] = true
		out[row.id] = row.duplicate(true)
	return out

static func ids(size := 0) -> Array[String]:
	ensure_loaded()
	var out: Array[String] = []
	for id: String in _rules:
		if size == 0 or _rules[id].order.size() == size:
			out.append(id)
	return out

static func advanced(id: String) -> bool:
	ensure_loaded()
	if not _rules.has(id):
		return false
	for material: String in _rules[id].order:
		if HeartDB.materials().has(material):
			return true
	return false

static func order(id: String) -> Array[String]:
	ensure_loaded()
	var result: Array[String] = []
	if _rules.has(id):
		result.assign(_rules[id].order)
	return result

static func match_id(holes: Array[String]) -> String:
	if holes.size() < 3 or "" in holes:
		return ""
	ensure_loaded()
	for id: String in _rules:
		if holes == _rules[id].order:
			return id
	return ""

static func title(id: String) -> String:
	ensure_loaded()
	return I18n.t(_rules[id].name) if _rules.has(id) else ""

static func clue(id: String) -> String:
	ensure_loaded()
	return I18n.t(_rules[id].hint) if _rules.has(id) else ""

static func _seconds(ms: int) -> String:
	var digits := 0 if ms % 1000 == 0 else (1 if ms % 100 == 0 else (2 if ms % 10 == 0 else 3))
	return I18n.num(ms / 1000.0,digits)

static func description(id: String) -> String:
	ensure_loaded()
	if not _rules.has(id):
		return ""
	var row: Dictionary = _rules[id]
	var power_text := I18n.num(row.power)
	var values := {"power":power_text, "power_pct":power_text + "%"}
	if row.desc.contains("{seconds}"):
		values.seconds = _seconds(int(row.power))
	for key: String in row.params:
		var value := int(row.params[key])
		if key.ends_with("_ms"):
			values[key] = _seconds(value)
		else:
			values[key] = I18n.num(value)
	return I18n.t(row.desc).format(values)

static func param(id: String, key: String) -> int:
	ensure_loaded()
	return int(_rules[id].params.get(key,0)) if _rules.has(id) else 0

static func power(stats: Dictionary, id: String) -> int:
	if stats.get(PREFIX + id,0) <= 0:
		return 0
	ensure_loaded()
	return int(_rules[id].power) if _rules.has(id) else 0

static func on_piece(piece: ItemStack) -> String:
	return match_id(piece.sockets) if WhiteSockets.occupied(piece) and WhiteSockets.can_open(piece) else ""

static func stats(piece: ItemStack) -> Dictionary:
	var id := on_piece(piece)
	if id == "" or piece.is_broken():
		return {}
	return {PREFIX + id:int(_rules[id].power)}

static func discover(inv: Inventory, piece: ItemStack) -> void:
	var id := on_piece(piece)
	if id != "" and id not in inv.words:
		inv.words.append(id)

static func shortage(inv: Inventory, piece: ItemStack, id: String) -> Dictionary:
	var lack := {}
	if inv == null or piece == null or id not in inv.words:
		return lack
	var target := order(id)
	for key: String in target:
		var due := target.count(key) - piece.sockets.count(key) - inv.count_of(key)
		if due > 0:
			lack[key] = due
	return lack

## 同种材料先在装备内部移位。其余按最小堆先用，尽量为退还材料腾出格子。
## 在真正扣除前检查整页能否接收所有退料，失败和预览都不写回。
static func _plan(inv: Inventory, ref: Inventory.Ref, piece: ItemStack, id: String) -> Dictionary:
	if inv == null or not WhiteSockets.can_open(piece) or inv.stack_at(ref) != piece:
		return {"error":I18n.t("Select a socket on common gear.")}
	var target := order(id)
	if target.is_empty() or id not in inv.words:
		return {"error":I18n.t("Discover this word by hand first.")}
	if target.size() != piece.sockets.size():
		return {"error":I18n.f("Requires exactly %d sockets.",[target.size()])}
	if piece.is_broken():
		return {"error":I18n.t("Repair this item before inserting a material.")}
	if target == piece.sockets:
		return {"error":I18n.t("Already inscribed.")}
	var tab := ItemDB.TYPE_IDS[ItemDef.Type.MATERIAL]
	var row: Array[ItemStack] = inv.bag[tab]
	var free := 0
	var room := {}
	var stacks := {}
	for i in inv._capacity():
		var s := row[i]
		if s == null:
			free += 1
		else:
			var key := s.def.id
			room[key] = int(room.get(key,0)) + s.def.max_stack - s.count
			if not stacks.has(key):
				stacks[key] = []
			stacks[key].append(i)
	var take := {}
	var give := {}
	for key: String in WhiteSockets.materials():
		var need := target.count(key) - piece.sockets.count(key)
		if need < 0:
			give[key] = -need
			var overflow := maxi(0,-need - int(room.get(key,0)))
			free -= ceili(float(overflow) / ItemDB.item(key).max_stack)
		elif need > 0:
			var slots: Array = stacks.get(key,[])
			slots.sort_custom(func(a: int, b: int) -> bool: return row[a].count < row[b].count)
			for index: int in slots:
				var n := mini(need,row[index].count)
				take[index] = n
				need -= n
				if n == row[index].count:
					free += 1
				if need == 0:
					break
			if need > 0:
				return {"error":I18n.t("Missing materials.")}
	if free < 0:
		return {"error":I18n.t("Make room for all recovered materials.")}
	return {"target":target,"take":take,"give":give}

static func problem(inv: Inventory, ref: Inventory.Ref, piece: ItemStack, id: String) -> String:
	return _plan(inv,ref,piece,id).get("error","")

static func recreate(inv: Inventory, ref: Inventory.Ref, piece: ItemStack, id: String) -> bool:
	var plan := _plan(inv,ref,piece,id)
	if plan.has("error"):
		return false
	for i: int in plan.take:
		var slot := Inventory.Ref.bag(ItemDB.TYPE_IDS[ItemDef.Type.MATERIAL],i)
		inv._take(slot,inv.stack_at(slot),plan.take[i])
	for key: String in plan.give:
		inv._add_quiet(ItemDB.item(key),plan.give[key])
	piece.sockets = plan.target
	inv.changed.emit()
	return true
