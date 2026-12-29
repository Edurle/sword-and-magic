class_name SharedChest
extends RefCounted
## 同一存档目录下所有角色共享一个仓库，仅城镇可操作。角色的金币、快捷栏和成长记录不进仓库。
## 存取时先写完两份新数据，再原子发布提交标记。若途中退出，下一次读写先完成未完成的改名。
## 只在打开时读档；损坏或被别的窗口改动的仓库禁止覆盖。
const FILE := "shared_chest.json"
const TX := "shared_chest.pending"
const HERO_NEXT := "chest_character.next"
const BOX_NEXT := "chest_items.next"
const VERSION := 1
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
	if FileAccess.file_exists(_file(FILE)):
		var parser := JSON.new()
		if _stamp.is_empty() or parser.parse(FileAccess.get_file_as_string(_file(FILE))) != OK:
			return false
		var raw: Variant = parser.data
		if not raw is Dictionary or raw.get("version") != VERSION or not raw.get("bag") is Dictionary:
			return false
		# 与角色背包共用完整的实例校验。坏仓库只报告，不能用一份空仓覆盖它。
		var previous := SaveDB.errors
		SaveDB.errors = PackedStringArray()
		var saved := SaveDB._inventory({"gold":0,"equipped":{},"quick":[],"bag":raw.bag,"imprints":raw.get("imprints",[])})
		var clean := SaveDB.errors.is_empty()
		SaveDB.errors = previous
		if not clean:
			return false
		inventory.apply_save(saved)
	ready = true
	return true

func _commit() -> bool:
	if not SaveDB.slot.is_valid_int() or str(int(SaveDB.slot)) != SaveDB.slot or int(SaveDB.slot) < 1:
		return false
	var data := {"version":VERSION,"bag":inventory.to_save().bag,"imprints":inventory.imprints.keys()}
	if not _stage(BOX_NEXT,JSON.stringify(data)) or not _stage(HERO_NEXT,JSON.stringify(_owner.progress())):
		return false
	if not _stage(TX+".tmp",SaveDB.slot) or not _replace(_file(TX+".tmp"),_file(TX)):
		return false
	# 标记落盘后交易已经生效。未能改名则暂停后续操作，下一次读写时恢复。
	ready = recover()
	_stamp = _stamp_now()
	return true

## 一次存或取一个实物，支持分堆。预览后必须仍是同一格、同一个对象；先完成持久化再通知监听者。
func move(deposit: bool, ref: Inventory.Ref, expected: ItemStack, amount: int) -> bool:
	if not ready or _busy or not available(_owner) or _path != SaveDB.path():
		return false
	if not recover() or _stamp_now() != _stamp:
		ready = false
		return false
	var hero := _owner.player.inventory
	var src := hero if deposit else inventory
	var dst := inventory if deposit else hero
	if ref == null or ref.container != Inventory.Ref.BAG or expected == null or src.stack_at(ref) != expected:
		return false
	if amount <= 0 or amount > expected.count or amount > expected.def.stack_limit() or ref.tab != ItemDB.tab_of(expected.def):
		return false
	# 同一个装备标识不能同时出现在两处，包括回购区。
	if not expected.uid.is_empty() and _contains_uid(dst,expected.uid):
		return false
	if not can_receive(hero,expected):
		return false
	var target := dst.room_in(ref.tab,expected.def)
	if target == null:
		return false
	var dest := dst.stack_at(target)
	if dest != null and amount > expected.def.stack_limit()-dest.count:
		target = Inventory.Ref.bag(ref.tab,dst.free_index(ref.tab))
		if target.index < 0:
			return false
		dest = null
	var before := expected.count
	var moved := expected if amount == before else expected.split(amount)
	_busy = true
	src._take(ref,expected,amount)
	if dest == null:
		dst._put(target,moved)
	else:
		dest.count += amount
	var words := hero.words.duplicate()
	var book := inventory.imprints.duplicate()
	if deposit and moved.is_imprinted():
		for id: String in [moved.imprint_effect,moved.imprint_trigger]:
			if id != "":
				inventory.imprints[id] = true
	if not deposit:
		RuneWords.discover(hero,moved)
	if not _commit():
		hero.words = words
		inventory.imprints = book
		if dest != null:
			dest.count -= amount
		else:
			dst._put(target,null)
		expected.count = before
		src._put(ref,expected)
		_busy = false
		return false
	inventory.changed.emit()
	hero.changed.emit()
	_busy = false
	return true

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
