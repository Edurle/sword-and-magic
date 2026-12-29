class_name SharedChest
extends RefCounted
## 同一存档目录下所有角色共享一个仓库，仅城镇可操作。角色的金币、快捷栏和成长记录不进仓库。
## 存取时先写完两份新数据，再原子发布提交标记。若途中退出，下一次读写先完成未完成的改名。
## 只在打开时读档；损坏或被别的窗口改动的仓库禁止覆盖。
## 仓库 v2 新增自定义标签表。v1 整仓进入未分类，标签整理只原子替换仓库文件。
## v3 记录已分配的标签序号，整理规则按编号寻址。批量入库和单件入库共用两份文件的事务。
const FILE := "shared_chest.json"
const TX := "shared_chest.pending"
const HERO_NEXT := "chest_character.next"
const BOX_NEXT := "chest_items.next"
const VERSION := 3
var tabs := VaultTabs.new()
var inventory := Inventory.new()
var _owner: Game
var _path := ""
var _stamp := ""
var ready := false
var _busy := false

static func _file(name: String) -> String:
	return SaveDB.dir.path_join(name)

static func _replace(staged: String, dest: String) -> bool:
	if not FileAccess.file_exists(staged):
		return FileAccess.file_exists(dest)
	return DirAccess.rename_absolute(staged,dest) == OK

static func recover() -> bool:
	var tx := _file(TX)
	if not FileAccess.file_exists(tx):
		return true
	var slot := FileAccess.get_file_as_string(tx)
	if not slot.is_valid_int() or str(int(slot)) != slot or int(slot) < 1:
		return false
	if not _replace(_file(HERO_NEXT),_file("character_%s.json" % slot)):
		return false
	if not _replace(_file(BOX_NEXT),_file(FILE)):
		return false
	return DirAccess.remove_absolute(tx) == OK

static func _stage(name: String, text: String) -> bool:
	var file := FileAccess.open(_file(name),FileAccess.WRITE)
	if file == null:
		return false
	var wrote := file.store_string(text)
	file.flush()
	var clean := file.get_error() == OK
	file.close()
	return wrote and clean

static func _stamp_now() -> String:
	return FileAccess.get_sha256(_file(FILE)) if FileAccess.file_exists(_file(FILE)) else ""

static func available(game: Game) -> bool:
	return is_instance_valid(game) and game.place is PlaceMap and not game.transitioning and not game.world_map_open and not game.menu_open and not game.player.is_dead()

func load_for(game: Game) -> bool:
	ready = false
	if not available(game) or not recover():
		return false
	_owner = game
	_path = SaveDB.path()
	_stamp = _stamp_now()
	inventory = Inventory.new()
	tabs = VaultTabs.new()
	if FileAccess.file_exists(_file(FILE)):
		var parser := JSON.new()
		if _stamp.is_empty() or parser.parse(FileAccess.get_file_as_string(_file(FILE))) != OK:
			return false
		var raw: Variant = parser.data
		if not raw is Dictionary or not ItemDB.whole_number(raw.get("version"),1) or raw.version > VERSION or not raw.get("bag") is Dictionary:
			return false
		# 与角色背包共用完整的实例校验。坏仓库只报告，不能用一份空仓覆盖它。
		if raw.version == 1:
			SaveDB._upgrade_gear(raw,20)
		var previous := SaveDB.errors
		SaveDB.errors = PackedStringArray()
		var saved := SaveDB._inventory({"gold":0,"equipped":{},"quick":[],"bag":raw.bag,"imprints":raw.get("imprints",[])})
		var clean := SaveDB.errors.is_empty()
		SaveDB.errors = previous
		if not clean:
			return false
		inventory.apply_save(saved)
		if raw.version >= 2 and not tabs.restore(raw.get("tabs"),inventory,raw.version >= 3):
			return false
	ready = true
	return true

func _encoded() -> String:
	return JSON.stringify({"version":VERSION,"bag":inventory.to_save().bag,"imprints":inventory.imprints.keys(),"tabs":tabs.to_save()})

func _commit() -> bool:
	if not SaveDB.slot.is_valid_int() or str(int(SaveDB.slot)) != SaveDB.slot or int(SaveDB.slot) < 1:
		return false
	if not _stage(BOX_NEXT,_encoded()) or not _stage(HERO_NEXT,JSON.stringify(_owner.progress())):
		return false
	if not _stage(TX+".tmp",SaveDB.slot) or not _replace(_file(TX+".tmp"),_file(TX)):
		return false
	# 标记落盘后交易已经生效。未能改名则暂停后续操作，下一次读写时恢复。
	ready = recover()
	_stamp = _stamp_now()
	return true

## 单独整理仓库不改人物进度。所有文件变更共用旧版本检查。
func _current() -> bool:
	if not ready or _busy or not available(_owner) or _path != SaveDB.path():
		return false
	if not recover() or _stamp_now() != _stamp:
		ready = false
		return false
	return true

func _save_box() -> bool:
	if not _stage(BOX_NEXT,_encoded()) or not _replace(_file(BOX_NEXT),_file(FILE)):
		return false
	_stamp = _stamp_now()
	return true

func add_tab(label: String, tone: int) -> String:
	if not _current():
		return ""
	var key := tabs.add(label,tone)
	if key == "" or _save_box():
		return key
	tabs.erase(key)
	return ""

func edit_tab(key: String, label: String, tone: int, at: int) -> bool:
	if not _current():
		return false
	var old_name := tabs.title(key)
	var old_tone := tabs.tone(key)
	var old_pos := tabs.order.find(key)
	if not tabs.edit(key,label,tone,at):
		return false
	if _save_box():
		return true
	tabs.edit(key,old_name,old_tone,old_pos)
	return false

func remove_tab(key: String) -> bool:
	if not _current() or key == "" or not tabs.has(key):
		return false
	var previous := tabs._places.duplicate(true)
	var old_name := tabs.title(key)
	var old_tone := tabs.tone(key)
	var old_pos := tabs.order.find(key)
	tabs.erase(key)
	if _save_box():
		return true
	tabs._insert(key,old_name,old_tone)
	tabs.edit(key,old_name,old_tone,old_pos)
	tabs._places = previous
	return false

func toggle_favorite(ref: Inventory.Ref, piece: ItemStack) -> bool:
	if not _current() or piece == null or inventory.stack_at(ref) != piece or piece.def.type != ItemDef.Type.EQUIPMENT:
		return false
	piece.favorite = not piece.favorite
	if not _save_box():
		piece.favorite = not piece.favorite
		return false
	inventory.changed.emit()
	return true

## 一次存或取一个实物，支持分堆。预览后必须仍是同一格、同一个对象；先完成持久化再通知监听者。
func move(deposit: bool, ref: Inventory.Ref, expected: ItemStack, amount: int, shelf := "") -> bool:
	if not _current() or not tabs.has(shelf):
		return false
	var hero := _owner.player.inventory
	var src := hero if deposit else inventory
	var dst := inventory if deposit else hero
	if not _valid_source(src,ref,expected,amount) or not can_receive(hero,expected):
		return false
	if not expected.uid.is_empty() and _contains_uid(dst,expected.uid):
		return false
	return _transfer(src,dst,ref,expected,amount,shelf)

func refile(ref: Inventory.Ref, expected: ItemStack, amount: int, shelf: String) -> bool:
	if not _current() or not tabs.has(shelf) or not _valid_source(inventory,ref,expected,amount) or tabs.of(ref) == shelf:
		return false
	return _transfer(inventory,inventory,ref,expected,amount,shelf)

static func _valid_source(src: Inventory, ref: Inventory.Ref, expected: ItemStack, amount: int) -> bool:
	return ref != null and ref.container == Inventory.Ref.BAG and expected != null and src.stack_at(ref) == expected \
		and amount > 0 and amount <= expected.count and amount <= expected.def.stack_limit() and ref.tab == ItemDB.tab_of(expected.def)

## 同种材料仅在同一个仓库标签下合堆，整件换标签尽量原地改归属。
func _target(dst: Inventory, ref: Inventory.Ref, piece: ItemStack, amount: int, key: String, internal: bool) -> Inventory.Ref:
	if dst != inventory:
		var target := dst.room_in(ref.tab,piece.def)
		if target != null:
			var stack := dst.stack_at(target)
			if stack == null or amount <= piece.def.stack_limit()-stack.count:
				return target
	elif piece.def.stack_limit() > 1:
		var cells: Array = inventory.bag[ref.tab]
		for i in cells.size():
			var other: ItemStack = cells[i]
			if other == null or not piece.def.stacks_with(other.def) or amount > piece.def.stack_limit()-other.count:
				continue
			var into := Inventory.Ref.bag(ref.tab,i)
			if tabs.of(into) == key:
				return into
	if internal and amount == piece.count:
		return ref
	return dst._free_slot(ref.tab)

func _transfer(src: Inventory, dst: Inventory, ref: Inventory.Ref, expected: ItemStack, amount: int, shelf: String) -> bool:
	var internal := src == dst
	var target := _target(dst,ref,expected,amount,shelf,internal)
	if target == null:
		return false
	var original := tabs.of(ref) if src == inventory else ""
	if internal and target.is_same(ref):
		tabs.mark(ref,shelf)
		if not _save_box():
			tabs.mark(ref,original)
			return false
		return true
	var hero := _owner.player.inventory
	var dest := dst.stack_at(target)
	var before := expected.count
	var moved := expected if amount == before else expected.split(amount)
	_busy = true
	src._take(ref,expected,amount)
	if src == inventory and before == amount:
		tabs.mark(ref,"")
	if dest == null:
		dst._put(target,moved)
		if dst == inventory:
			tabs.mark(target,shelf)
	else:
		dest.count += amount
	var words := hero.words.duplicate()
	var book := inventory.imprints.duplicate()
	if src == hero:
		_record_imprint(moved)
	if dst == hero:
		RuneWords.discover(hero,moved)
	var ok := _save_box() if internal else _commit()
	if not ok:
		hero.words = words
		inventory.imprints = book
		if dest != null:
			dest.count -= amount
		else:
			dst._put(target,null)
			if dst == inventory:
				tabs.mark(target,"")
		expected.count = before
		src._put(ref,expected)
		if src == inventory:
			tabs.mark(ref,original)
	else:
		inventory.changed.emit()
		if not internal:
			if src == hero and _owner.loot_report() != null:
				_owner.loot_report().processed(moved,"store")
			hero.changed.emit()
	_busy = false
	return ok

## 整理时一批入库只写一次事务。先按格号和实例核对全部原件，收录刻印和归属一起回滚。
func deposit_group(entries: Array[Dictionary]) -> bool:
	if entries.is_empty() or not _current():
		return false
	var hero := _owner.player.inventory
	var seen := {}
	var uids := {}
	for piece: ItemStack in inventory.bag.equipment:
		if piece != null and not piece.uid.is_empty():
			uids[piece.uid] = true
	for entry in entries:
		var piece: ItemStack = entry.piece
		var src := Inventory.Ref.bag("equipment",entry.slot)
		if not _valid_source(hero,src,piece,1) or seen.has(piece) or not tabs.has(entry.target):
			return false
		if not can_receive(hero,piece) or BatchSalvage.in_setup(_owner.player,piece):
			return false
		seen[piece] = true
		if not piece.uid.is_empty():
			if uids.has(piece.uid):
				return false
			uids[piece.uid] = true
	_busy = true
	var book := inventory.imprints.duplicate()
	var moved: Array[Inventory.Ref] = []
	var size_before := inventory.cell_count("equipment")
	for entry in entries:
		var dst := inventory._free_slot("equipment")
		if dst == null:
			break
		hero._put(Inventory.Ref.bag("equipment",entry.slot),null)
		inventory._put(dst,entry.piece)
		tabs.mark(dst,entry.target)
		_record_imprint(entry.piece)
		moved.append(dst)
	var ok := moved.size() == entries.size() and _commit()
	if not ok:
		inventory.imprints = book
		for i in moved.size():
			var source := Inventory.Ref.bag("equipment",entries[i].slot)
			hero._put(source,entries[i].piece)
			inventory._put(moved[i],null)
			tabs.mark(moved[i],"")
		inventory.bag.equipment.resize(size_before)
		inventory.reindex("equipment")
	else:
		var report := _owner.loot_report()
		if report != null:
			for entry in entries:
				report.processed(entry.piece,"store")
		inventory.changed.emit()
	_busy = false
	return ok

func _record_imprint(piece: ItemStack) -> void:
	if piece.is_imprinted():
		for id: String in [piece.imprint_effect,piece.imprint_trigger]:
			if id != "":
				inventory.imprints[id] = true

## 刻印图鉴按角色解锁。保留原刻印，接收人尚未收录来源时不取出、不抹掉。
static func can_receive(hero: Inventory, piece: ItemStack) -> bool:
	if piece.is_imprinted():
		for id: String in [piece.imprint_effect,piece.imprint_trigger]:
			if id != "" and not ImprintDB.allowed(hero.imprints,piece.def.id,id):
				return false
	return true

static func _contains_uid(inv: Inventory, uid: String) -> bool:
	for ref in inv.equipment_refs():
		if inv.stack_at(ref).uid == uid:
			return true
	for row: Array in inv.buyback.values():
		for saved: Dictionary in row:
			if saved.get("uid","") == uid:
				return true
	return false
