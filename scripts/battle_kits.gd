class_name BattleKits
extends RefCounted
## 角色方案只记配置和装备引用。城镇保存进 v13，训练改动用覆盖层，绝不向存档导出借用内容。
## 校验三个部分全部通过才允许一次应用，最后通知各面板，避免观察到半套配置。
signal changed
const COUNT := 6
const NAME_LIMIT := 14
var _saved := {}
var _practice := {}
var _rack := {}

static func clean_name(value: String) -> String:
	var result := ""
	for ch: String in value:
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127:
			result += ch
	return result.strip_edges().left(NAME_LIMIT).strip_edges()

static func _valid(raw: Variant, job: String) -> bool:
	if not ConstellationDB._keys(raw,["name","job","gear","skills","stars"]):
		return false
	return raw.name is String and raw.job is String and JobDB.has(raw.job) and JobDB.owns(job,raw.job) \
		and KitGear.valid(raw.gear) and KitSkills.valid(raw.skills,raw.job) and KitChart.valid(raw.stars,raw.job)

## 无法使用的装备引用可以留待回购。结构损坏只丢弃该格，不能借此向背包添加物品。
static func sanitize(raw: Variant, job: String, issues: PackedStringArray) -> Dictionary:
	var entries := {}
	if not raw is Dictionary:
		issues.append("战斗方案格式无效")
		return entries
	for key: Variant in raw:
		if not key is String or not key in ["1","2","3","4","5","6"] or not _valid(raw[key],job):
			issues.append("跳过无效的战斗方案 "+str(key))
			continue
		var entry: Dictionary = raw[key].duplicate(true)
		entry.name = clean_name(entry.name)
		for id: String in entry.skills.ranks:
			entry.skills.ranks[id] = int(entry.skills.ranks[id])
		entries[key] = entry
	return entries

func to_save() -> Dictionary:
	return _saved.duplicate(true)

func apply_save(raw: Dictionary) -> void:
	_saved = raw.duplicate(true)
	_practice.clear()
	_rack.clear()

func keep_class(job: String) -> void:
	for key: String in _saved.keys():
		if not JobDB.owns(job,_saved[key].job):
			_saved.erase(key)

static func allowed(g: Game) -> bool:
	return g != null and not g.transitioning and g.player != null and (g.place is PlaceMap or g.place is TrainingGround)

func _can(g: Game, index: int) -> bool:
	return index >= 0 and index < COUNT and allowed(g) and g.player.kits == self

func entry(index: int) -> Dictionary:
	var key := str(index+1)
	return _practice.get(key,_saved.get(key,{}))

func temporary(index: int) -> bool:
	return _practice.has(str(index+1))

func matches(p: Player, index: int) -> bool:
	var kit := entry(index)
	return not kit.is_empty() and JobDB.owns(p.class_id,kit.job) and KitGear.matches(p.inventory,kit.gear) \
		and KitSkills.matches(p.skills,kit.skills) and KitChart.matches(p.stars,kit.stars)

func record(g: Game, index: int, label := "", overwrite := false) -> bool:
	if not _can(g,index) or (not entry(index).is_empty() and not overwrite):
		return false
	var p := g.player
	var key := str(index+1)
	var loan := g.place is TrainingGround
	var skills := KitSkills.capture(p.skills)
	var stars := KitChart.capture(p.stars)
	if not KitSkills.plan(p.skills,skills,p.level,loan).ok or not KitChart.plan(p.stars,stars,p.class_id,p.level).ok:
		return false
	var kit := {"name":clean_name(label),"job":p.class_id,"skills":skills,"stars":stars,"gear":KitGear.capture(p.inventory)}
	if loan:
		_practice[key] = kit
		# 试衣架会直接替换装备。仅本轮保留当时的物品引用，不把借用品写入永久方案。
		_rack[key] = {"bag":p.inventory.bag[KitGear.TAB].duplicate(),"worn":p.inventory.equipped.duplicate()}
	else:
		_saved[key] = kit
	changed.emit()
	return true

func rename(g: Game, index: int, label: String) -> bool:
	if not _can(g,index) or entry(index).is_empty():
		return false
	var key := str(index+1)
	var name := clean_name(label)
	if g.place is TrainingGround:
		_practice[key] = entry(index).merged({"name":name},true)
	else:
		_saved[key].name = name
	changed.emit()
	return true

func erase(g: Game, index: int) -> bool:
	if not _can(g,index) or entry(index).is_empty():
		return false
	var key := str(index+1)
	if g.place is TrainingGround:
		_practice[key] = {}
		_rack.erase(key)
	else:
		_saved.erase(key)
	changed.emit()
	return true

## 训练场的原装可能已经被试穿替掉。校验永久方案时以入场背包为准，不能从实际角色借出第二份。
func _source(g: Game, key: String) -> Inventory:
	if not g.place is TrainingGround:
		return g.player.inventory
	var inv := Inventory.new()
	inv.level = g.player.level
	if _rack.has(key):
		inv.bag[KitGear.TAB].assign(_rack[key].bag)
		inv.equipped = _rack[key].worn.duplicate()
		inv.reindex(KitGear.TAB)
	else:
		inv.apply_save((g.place as TrainingGround).origin.player.inventory)
	return inv

func preview(g: Game, index: int) -> Dictionary:
	if not _can(g,index):
		return {"ok":false,"reason":"place","item":""}
	var kit := entry(index)
	if kit.is_empty():
		return {"ok":false,"reason":"empty","item":""}
	var p := g.player
	if not JobDB.owns(p.class_id,kit.job):
		return {"ok":false,"reason":"invalid","item":""}
	var loan := g.place is TrainingGround
	var source := _source(g,str(index+1))
	var gear := KitGear.plan(source,kit.gear,CharacterDB.max_level() if loan else p.level)
	var skills := KitSkills.plan(p.skills,kit.skills,p.level,loan)
	var stars := KitChart.plan(p.stars,kit.stars,p.class_id,p.level)
	for part: Dictionary in [gear,skills,stars]:
		if not part.ok:
			return {"ok":false,"reason":part.reason,"item":part.item}
	return {"ok":true,"reason":"","item":"","gear":gear,"skills":skills,"stars":stars,"source":source}

func apply(g: Game, index: int) -> bool:
	# 确认时重算，不信任显示阶段的物品地址、技能条件或星点余额。
	var plan := preview(g,index)
	if not plan.ok or matches(g.player,index):
		return false
	var p := g.player
	var source: Inventory = plan.source
	KitGear.install(source,plan.gear)
	if source != p.inventory:
		p.inventory.equipped.assign(source.equipped)
		p.inventory.bag[KitGear.TAB].assign(source.bag[KitGear.TAB])
		p.inventory.reindex(KitGear.TAB)
	KitSkills.install(p.skills,plan.skills)
	KitChart.install(p.stars,plan.stars)
	p.inventory.changed.emit()
	p.skills.changed.emit()
	p.stars.changed.emit()
	changed.emit()
	return true
