class_name GearOrganizer
extends RefCounted
## 每个角色保存独立的、有序的装备处理规则。行内条件取交集，同件装备只服从第一条命中规则。
## 自动收藏限战利品入包时，回城仅核对本次出行拾到的实例。手动执行始终重验预览。
## 整理绝不出售、分解、解锁或操作穿戴栏。未通过保护检查的入库规则不会降级到下条规则。
const MAX_RULES := 24
const MAX_NAME := 14
const DEFAULT := {"rules":[],"pickup":false,"returning":false}
const BAD := "Invalid gear rules."
var _settings := DEFAULT.duplicate(true)
var _compiled: Array[Dictionary] = []
var _loot := {}
var _index := BagIndex.new()
var _revision := 0

static func blank() -> Dictionary:
	return {"name":"","enabled":true,"query":"","rarity":"","slot":"","watched":false,
		"favorite":false,"quality":0,"holes":0,"action":"keep","target":""}

static func _shape(v: Variant, sample: Dictionary) -> bool:
	if not v is Dictionary or v.size() != sample.size():
		return false
	for k: String in sample:
		if not v.has(k):
			return false
		if sample[k] is int:
			if not ItemDB.whole_number(v[k],0):
				return false
		elif typeof(v[k]) != typeof(sample[k]):
			return false
	return true

static func _error(data: Variant) -> String:
	if not _shape(data,DEFAULT) or data.rules.size() > MAX_RULES:
		return BAD
	var names := {}
	var template := blank()
	for row: Variant in data.rules:
		if not _shape(row,template):
			return BAD
		var key: String = row.name.strip_edges().to_lower()
		if key.is_empty() or row.name.length() > MAX_NAME or names.has(key) or "\n" in row.name or "\r" in row.name:
			return "Give each rule a different name."
		names[key] = true
		if row.query.length() > 64 or row.action not in ["keep","lock","store"]:
			return BAD
		if row.rarity != "" and not ItemDB.has_rarity(row.rarity):
			return BAD
		if row.slot != "" and not ItemDB.has_slot(row.slot):
			return BAD
		if (row.quality != 0 and (row.quality < ItemStack.QUALITY_MIN or row.quality > ItemStack.QUALITY_MAX)) or row.holes > 5:
			return BAD
		if row.target != "" and ItemStack.decode_count(row.target) <= 0:
			return BAD
		if row.query.replace("　"," ").strip_edges().is_empty() and row.rarity == "" and row.slot == "" and not row.watched and not row.favorite and row.quality == 0 and row.holes == 0:
			return "Choose at least one condition per rule."
	return ""

static func _clean(data: Dictionary) -> Dictionary:
	var saved := data.duplicate(true)
	for row: Dictionary in saved.rules:
		row.name = row.name.strip_edges()
		row.query = row.query.strip_edges()
		row.holes = int(row.holes)
		row.quality = int(row.quality)
		if row.action != "store":
			row.target = ""
	return saved

static func sanitize(raw: Variant, errors: PackedStringArray) -> Dictionary:
	if not _error(raw).is_empty():
		errors.append("装备整理规则不完整，已关闭自动操作")
		return {}
	return _clean(raw)

func problem(data: Dictionary) -> String:
	var msg := _error(data)
	return I18n.t(msg) if not msg.is_empty() else ""

func settings() -> Dictionary:
	return _settings.duplicate(true)

func to_save() -> Dictionary:
	return {} if _settings == DEFAULT else settings()

func apply_save(data: Variant) -> void:
	_loot.clear()
	_set_rules(DEFAULT if not _error(data).is_empty() else data)

func _set_rules(data: Dictionary) -> void:
	_settings = _clean(data)
	_compiled = _compile(_settings)
	_revision += 1

func save_rules(game: Game, data: Dictionary) -> bool:
	if game == null or game.player.organizer != self or game.place is TrainingGround or game.transitioning or not _error(data).is_empty():
		return false
	var old := _settings
	_set_rules(data)
	if not game.save_game():
		_set_rules(old)
		return false
	return true

func targets(game: Game) -> Dictionary:
	var box := SharedChest.new()
	if not box.load_for(game):
		return {}
	var result := {"":box.tabs.title("")}
	for id in box.tabs.order:
		result[id] = box.tabs.title(id)
	return result

static func _compile(data: Dictionary) -> Array[Dictionary]:
	var rules: Array[Dictionary] = []
	for row: Dictionary in data.rules:
		if row.enabled:
			var rule := row.duplicate()
			rule.words = row.query.to_lower().replace("　"," ").split(" ",false)
			rules.append(rule)
	return rules

## 只在便宜条件通过后生成文本和关注理由。每件装备每轮最多各算一次。
func _match(p: Player, item: ItemStack, rules: Array[Dictionary]) -> Dictionary:
	var text := ""
	var watched := -1
	for rule in rules:
		if (rule.rarity != "" and item.def.rarity != rule.rarity) or (rule.slot != "" and item.def.slot != rule.slot):
			continue
		if rule.favorite and not item.favorite or item.quality < rule.quality:
			continue
		if rule.holes > 0 and item.max_sockets() < rule.holes:
			continue
		if rule.watched:
			if watched < 0:
				watched = int(not p.loot_filter.reason(item,p.class_id).is_empty())
			if watched == 0:
				continue
		if not rule.words.is_empty():
			if text == "":
				text = _index.describe(item,p.class_id)
			var hit := true
			for word: String in rule.words:
				if not text.contains(word):
					hit = false
					break
			if not hit:
				continue
		return rule
	return {}

## 锁定必须先于入包信号，避免自动提交任务把这件装备当成消耗品。
func protect_pickup(p: Player, item: ItemStack) -> bool:
	return _settings.pickup and not item.favorite and item.def.type == ItemDef.Type.EQUIPMENT and _match(p,item,_compiled).get("action") == "lock"

func remember(item: ItemStack, dropped: bool) -> void:
	if item.def.type != ItemDef.Type.EQUIPMENT:
		return
	if dropped:
		_loot[item.get_instance_id()] = true
	else:
		_loot.erase(item.get_instance_id())

func _blocked(p: Player, piece: ItemStack, rule: Dictionary, box: SharedChest) -> String:
	if piece.favorite and not rule.favorite:
		return I18n.t("Favorite protected")
	if BatchSalvage.in_setup(p,piece):
		return I18n.t("Used in a battle setup")
	if not SharedChest.can_receive(p.inventory,piece):
		return I18n.t("Imprint unavailable")
	if not box.ready:
		return I18n.t("Storage unavailable")
	if not box.tabs.has(rule.target):
		return I18n.t("Missing destination tab")
	return ""

func _plan(game: Game, data: Dictionary, box: SharedChest, returning: bool) -> Dictionary:
	var p := game.player
	var inv := p.inventory
	var rules := _compiled if returning else _compile(data)
	var out := {"rows":[],"kept":0,"locked":0,"stored":0,"skipped":0,"data":data.duplicate(true),
		"owner":inv.get_instance_id(),"job":p.class_id,"bag":inv.revision,"watch":p.loot_filter.revision,"path":SaveDB.path(),
		"rules_revision":_revision,"warehouse":"","town":SharedChest.available(game)}
	if rules.is_empty():
		return out
	var opened := false
	var bag: Array = inv.bag["equipment"]
	for i in bag.size():
		var piece: ItemStack = bag[i]
		if piece == null or (returning and not _loot.has(piece.get_instance_id())) or inv.equipped.has(piece.def.slot) and inv.equipped[piece.def.slot] == piece:
			continue
		var rule := _match(p,piece,rules)
		if rule.is_empty() or (returning and rule.action != "store"):
			continue
		var action: String = rule.action
		var detail := ""
		if action == "lock" and piece.favorite:
			detail = I18n.t("Already a favorite")
		if action == "store":
			if not opened and out.town:
				opened = true
				if box.load_for(game):
					out.warehouse = box._stamp
			detail = _blocked(p,piece,rule,box) if out.town else I18n.t("Storage in town only")
		if not detail.is_empty():
			action = "skip"
			out.skipped += 1
		elif action == "store":
			detail = box.tabs.title(rule.target)
			out.stored += 1
		elif action == "lock":
			out.locked += 1
		else:
			out.kept += 1
		var row := {"piece":piece,"rule":rule.name,"action":action,"detail":detail,"slot":i,"target":rule.target}
		# 实例引用会跟着原件一起变。手动复核对将要操作的实物保留一份独立快照。
		if not returning and action in ["lock","store"]:
			row.state = piece.to_save()
		out.rows.append(row)
	return out

func preview(game: Game, data: Dictionary) -> Dictionary:
	if game == null or game.player.organizer != self or game.place is TrainingGround or not _error(data).is_empty():
		return {}
	return _plan(game,_clean(data),SharedChest.new(),false)

func execute(game: Game, plan: Dictionary) -> bool:
	if not SharedChest.available(game) or game.player.organizer != self or not _error(plan.get("data")).is_empty():
		return false
	var box := SharedChest.new()
	var latest := _plan(game,plan.data,box,false)
	if latest != plan:
		return false
	return _apply(game,box,latest)

## 把全部上锁和入库作为一次操作保存。写盘失败时回滚收藏标记，入库内部负责还原两个容器。
func _apply(game: Game, box: SharedChest, plan: Dictionary) -> bool:
	if plan.stored + plan.locked == 0:
		return true
	var locks: Array[ItemStack] = []
	var deposits: Array[Dictionary] = []
	for row: Dictionary in plan.rows:
		if row.action == "lock":
			row.piece.favorite = true
			locks.append(row.piece)
		elif row.action == "store":
			deposits.append(row)
	var ok := box.deposit_group(deposits) if not deposits.is_empty() else game.save_game()
	if not ok:
		for item in locks:
			item.favorite = false
		return false
	game.player.inventory.changed.emit()
	return true

## 自动回城只管当趟拾取的装备，手动丢弃或从其他角色取得的物品不登记。
func on_return(game: Game) -> String:
	if not _settings.returning or _loot.is_empty() or not SharedChest.available(game):
		_loot.clear()
		return ""
	var box := SharedChest.new()
	var plan := _plan(game,_settings,box,true)
	_loot.clear()
	if not _apply(game,box,plan):
		return I18n.t("Could not store loot. Gear stayed in your bag.")
	if plan.stored + plan.skipped > 0:
		return I18n.f("Loot sorted · Stored %d · Left in bag %d",[plan.stored,plan.skipped])
	return ""
