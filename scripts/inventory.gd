class_name Inventory
extends RefCounted
## 同名代价和条件词缀各自只取最大值。换装比较与战斗共用这一结果。
## 装备秘技叠加封顶后再比较属性，耐久耗尽的单件不参与。
## 兑换定向目标先核对角色、关卡、纹章和空格，扣款及写入物品后只发一次 changed。
## 铁匠铺刻印只从背包提取，改刻也允许已穿戴的首领装备。按实物身份校验并在同一角色内收录。
## 玩家的物品(纯数据, 不依赖场景节点): 物品栏(按类型分页)、身上的装备、快捷栏。
## 由 Player 持有一份; 界面(ItemUI)读它、调用这里的方法移动物品, Player 按身上的装备刷新能力。
##
## equip_delta 只读试穿前后的装备加成之差，与实际装备走同一套统计。不会转移物品或触发信号。
## 规则(和 DNF 一样):
##   - 物品栏按类型分页, 每一页只放对应类型的物品; 装备槽只放部位相符的装备; 快捷栏只放消耗品
##   - 装备等级(level)比人物等级高的装备穿不上(见 level)
##   - 可堆叠的物品放进同一格, 超出 64 位整数范围的余量另开一格; 装备一件一格, 强化等级 / 耐久记在这一格上(见 ItemStack)
##   - 两个格子之间(transfer): 目标空着就挪过去, 同一种可堆叠物品就合并, 否则互换(各自都得能放进对方的格子)
##   - 放不下就什么都不改, 返回 false
##   - 任何改动都发 changed, 界面和玩家能力跟着刷新
##   - 物品栏按类别独立扩页，实际索引跨页连续，旧扩容券不再生效。
## 金币(和 DNF 一样不是物品, 是人物身上的一个数 gold): 捡金币 / 卖东西得钱, 买东西花钱, 有上限(见 ShopDB); 改动发 gold_changed
## 买卖(配置在 ShopDB, 都返回一个 Trade 说明成没成): 买要钱够、物品栏放得下这么多, 不然一个都不卖;
##   卖只能卖物品栏 / 快捷栏里的(穿在身上的先脱下来), 一整堆一起卖, 定价 0 的商店不收; 卖出去的记进这家商店的回购列表, 能按卖出去时的价钱买回来
##   (强化过 / 磨损过的装备卖出去再买回来还是原样: 回购列表记着它的实例数据)
## 装备的进阶(和 DNF 一样, 规则在 GearDB, 界面是商店窗口的三个页):
##   - 耐久: 打中一下武器磨、被打中一下防具磨(部位的 wear, 见 wear); 磨到 0 = 磨损, 属性、强化的加成、套装的件数都不算它(stat_totals);
##     修好要花钱(repair / repair_all)
##   - 强化: enhance(成了 +1, 失败按那一步的规则降级 / 归 0 / 损坏; 花费成不成都要花); 可以用保护券(任务 84: 会碎的那一步用着券就按"用券"的写法算,
##     成了不消耗、失败了才用掉一张); 打了红字的装备(增幅书给的, 见 give_amplify / Player.use_amplify_book)走增幅的那一套表, 加成多一样红字
##   - 白装符文之语按单件的完整孔序生效，同名取一次；words 只记录该角色已解开的配方。
##   - 已镶材料的白装禁止分解和可能碎装的强化。取下材料后恢复。白装孔序与史诗印记一并计入穿戴和比较。
##   - 分解: disassemble(按稀有度拆成材料; 放不下最多次数就不拆)
##   - 随机词条(任务 85, DNF 的魔法封印): 怪物掉的随机装备按稀有度带几条(DropDB.roll_gear), 属性并进 stat_totals;
##     变换(reroll_affixes)把没锁的行换成新的、锁着的不动, 花金币 + 材料; 锁 / 解锁是 set_affix_lock(能锁几条有上限)
##   - 套装: 穿着同一个套装、没磨损的部件到了几件, 那一档的属性生效(累加)
## 存档(SaveDB): to_save 把这里的全部(金币 / 物品栏 / 装备 / 快捷栏 / 回购列表 / 开了几行)拼成一段数据, apply_save 套回来。冷却不存

signal changed
## 必须先于 UI 的 changed 监听者更新。正在刷新搜索结果时即可看见新版本。
var revision := 0

func _touch_revision() -> void:
	revision += 1
## 想把一件装备穿到部位上, 但人物的等级不够(什么都没变; 界面拿它提示)
signal equip_refused(def: ItemDef)
## 金币变了(捡到 / 买卖): delta = 多了多少(负数是花了)
signal gold_changed(delta: int)
## 身上的装备磨了一下(打中 / 被打中, 见 wear): 耐久是要存盘的数据, Game 听它记一笔要存; 开着的提示框里的耐久那一行跟着重写。
## 只是磨了几下不发 changed(格子里的东西没挪、人物的属性没变)
signal worn
## 身上一件装备刚磨到 0(磨损了): 界面拿它飘一句。属性从此不算它了, changed 跟着发(人物重算属性)
signal gear_worn_out(stack: ItemStack)

## 买卖的结果(界面拿它写提示)
enum Trade { OK, NO_GOLD, NO_ROOM, CANNOT_SELL, NO_SUCH_THING }
## 强化 / 分解的结果(NO_TICKET: 要用保护券, 身上没有——任务 84)
enum Forge { OK, FAILED, BROKEN, NO_GOLD, NO_MATERIAL, NO_ROOM, CANNOT, NO_TICKET }

## 一屏的格子数，扩页时保留所有已有位置。
const TAB_GRID := Vector2i(6, 4)
const PAGE_SIZE := TAB_GRID.x * TAB_GRID.y
## 快捷栏有几格
const QUICK_SIZE := 6

## 人物等级: 装备等级比它高的装备穿不上。由 Player 设置(升级的时候跟着改)
var level := 1
## 保留旧接口，容量按物品类型独立计算。
var open_rows := TAB_GRID.y

## 指代一个格子: 物品栏(哪一页 / 第几格)、装备槽(哪个部位)、快捷栏(第几格)。
## 用 key() 比较; 物品栏的序号从左到右、从上到下数。
class Ref:
	const BAG := "bag"
	const EQUIP := "equip"
	const QUICK := "quick"

	var container := ""
	## 物品栏: 哪一页
	var tab := ""
	## 物品栏 / 快捷栏: 第几格
	var index := -1
	## 装备槽: 哪个部位
	var slot := ""

	static func bag(p_tab: String, p_index: int) -> Ref:
		var r := Ref.new()
		r.container = BAG
		r.tab = p_tab
		r.index = p_index
		return r

	static func equip(p_slot: String) -> Ref:
		var r := Ref.new()
		r.container = EQUIP
		r.slot = p_slot
		return r

	static func quick(p_index: int) -> Ref:
		var r := Ref.new()
		r.container = QUICK
		r.index = p_index
		return r

	## 唯一对应一个格子的文字, 用来比较 / 当字典的键: "bag:consumable:3" / "equip:weapon" / "quick:2"
	func key() -> String:
		match container:
			BAG:
				return "%s:%s:%d" % [container, tab, index]
			EQUIP:
				return "%s:%s" % [container, slot]
		return "%s:%d" % [container, index]

	func is_same(other: Ref) -> bool:
		return other != null and key() == other.key()

	func _to_string() -> String:
		return key()

## 每类按整屏分配，null 表示空格。首空游标前的格子均已占用。
var bag: Dictionary = {}
var _first_free := {}
## 部位的 id -> ItemStack
var equipped: Dictionary = {}
## 快捷栏, null = 空格
var quick: Array[ItemStack] = []
## 物品 id -> {"start": 哪一帧开始走的(帧数, 见 _now), "total": 一共多长(秒)}
var _cooldowns: Dictionary = {}
## 身上有多少金币; 最多 ShopDB.gold_max()
var gold := 0
## 卖给商店的东西, 按商店记着能回购: 商店 id -> [{"id": 物品 id, "count": 个数, "total": 卖得了多少金币, "plus" / "durability" / "amplify" / "affixes": 装备自己的数据(不是默认值才有)}],
## 最后卖的在前。一家最多留 ShopDB.buyback_max() 条, 超了最早卖的挤掉
var buyback: Dictionary = {}
## 当前角色在铁匠铺提取过的首领装备 id。每种只收录一次。
var imprints: Dictionary = {}
## 本角色发现的白装符文之语，按首次发现次序保存，不直接提供属性。
var words: Array[String] = []
## 紫装秘纹按提取顺序逐枚保存。同款可重复，使用时只移走对应的一枚。
var etchings: Array[Dictionary] = []

func _init() -> void:
	changed.connect(_touch_revision)
	for t in ItemDB.tabs():
		var row: Array[ItemStack] = []
		row.resize(PAGE_SIZE)
		bag[t["id"]] = row
	quick.resize(QUICK_SIZE)

# ---------------------------------------------------------------- 读写一格
static func page_cells(n: int) -> int:
	return maxi(1, ceili(float(n) / PAGE_SIZE)) * PAGE_SIZE

func cell_count(tab: String) -> int:
	return bag[tab].size() if bag.has(tab) else 0

## 只允许在已分配范围或其后紧接的一屏写入，不能用异常索引强制超量分配。
func ensure_index(tab: String, index: int) -> bool:
	if not bag.has(tab) or index < 0 or index >= cell_count(tab) + PAGE_SIZE:
		return false
	var row: Array[ItemStack] = bag[tab]
	return index < row.size() or row.resize(row.size() + PAGE_SIZE) == OK

## 只在整体替换一类物品（方案、排序、读档）后重置。日常放入和取出只更新游标。
func reindex(tab: String) -> void:
	_first_free.erase(tab)

func free_index(tab: String) -> int:
	if not bag.has(tab):
		return -1
	var row: Array[ItemStack] = bag[tab]
	var cursor := mini(row.size(), int(_first_free.get(tab, 0)))
	var index := row.find(null, cursor) if cursor < row.size() else -1
	if index < 0:
		index = row.size()
		if not ensure_index(tab, index):
			return -1
	_first_free[tab] = index
	return index

func is_valid(ref: Ref) -> bool:
	if ref == null:
		return false
	match ref.container:
		Ref.BAG:
			return ref.index >= 0 and ref.index < cell_count(ref.tab)
		Ref.EQUIP:
			return ItemDB.has_slot(ref.slot)
	return ref.container == Ref.QUICK and ref.index >= 0 and ref.index < QUICK_SIZE

func is_open(ref: Ref) -> bool:
	return is_valid(ref)

## 旧调用需要一屏的大小。遍历物品使用 cell_count(tab)。
func _capacity() -> int:
	return PAGE_SIZE

## 格子里的物品，空格返回 null。不存在 / 传了 null 的格子也返回 null
func stack_at(ref: Ref) -> ItemStack:
	if not is_open(ref):
		return null
	match ref.container:
		Ref.BAG:
			var row: Array[ItemStack] = bag[ref.tab]
			return row[ref.index]
		Ref.EQUIP:
			return equipped.get(ref.slot)
	return quick[ref.index]

## 这个格子收不收这种物品
func accepts(ref: Ref, def: ItemDef) -> bool:
	if not is_open(ref) or def == null:
		return false
	match ref.container:
		Ref.BAG:
			return ItemDB.tab_of(def) == ref.tab
		Ref.EQUIP:
			return def.type == ItemDef.Type.EQUIPMENT and def.slot == ref.slot
	return def.type == ItemDef.Type.CONSUMABLE

func _put(ref: Ref, stack: ItemStack) -> void:
	match ref.container:
		Ref.BAG:
			if not ensure_index(ref.tab, ref.index):
				return
			var row: Array[ItemStack] = bag[ref.tab]
			row[ref.index] = stack
			if stack == null and ref.index < int(_first_free.get(ref.tab, 0)):
				_first_free[ref.tab] = ref.index
		Ref.EQUIP:
			if stack == null:
				equipped.erase(ref.slot)
			else:
				equipped[ref.slot] = stack
		_:
			quick[ref.index] = stack

## 从 stack 里拿走 n 个; 拿光了这一格就空了
func _take(ref: Ref, stack: ItemStack, n: int) -> void:
	if stack.count > n:
		stack.count -= n
	else:
		_put(ref, null)

# ---------------------------------------------------------------- 移动
## 把 src 里的东西挪到 dst: 目标空着就挪过去(挪 amount 个, 默认全部); 同一种可堆叠物品就合并;
## 否则互换(各自都得能放进对方的格子)。非法地址或类型不符时不修改物品，返回 false。
func transfer(src: Ref, dst: Ref, amount := -1) -> bool:
	var s := stack_at(src)
	if s == null or dst == null or src.is_same(dst):
		return false
	# 穿戴等级: 装备等级比人物高的穿不上(脱下来不受限), 报一声让界面提示
	if dst.container == Ref.EQUIP and s.def.type == ItemDef.Type.EQUIPMENT and s.def.slot == dst.slot and s.def.level > level:
		equip_refused.emit(s.def)
		return false
	if amount <= 0 or amount > s.count:
		amount = s.count
	var d := stack_at(dst)
	if d == null:
		if not accepts(dst, s.def):
			return false
		if amount < s.count:
			_put(dst, s.split(amount))
			s.count -= amount
		else:
			_put(dst, s)
			_put(src, null)
	elif s.def.stacks_with(d.def):
		var n := mini(s.def.stack_limit() - d.count, amount)
		if n <= 0:
			return false
		d.count += n
		_take(src, s, n)
	elif amount == s.count and accepts(src, d.def) and accepts(dst, s.def):
		_put(src, d)
		_put(dst, s)
	else:
		return false
	changed.emit()
	return true

## 往物品栏里放 count 个(按类型进对应的那一页): 先并进已有的堆, 再用空格。返回放不下的个数。
## roll_gear 用于购买、任务奖品。初始装备保留原值。地上那一格要原样进物品栏的走 add_stack。
func add(def: ItemDef, count := 1, roll_gear := false) -> int:
	var left := _add_quiet(def, count, roll_gear)
	if left != count:
		changed.emit()
	return left

## 非堆叠品逐件生成。可堆叠品先并入现有格子，整型余量用尽才另开一格。
func _add_quiet(def: ItemDef, count: int, roll_gear := false) -> int:
	if def == null or count <= 0:
		return count
	var left := count
	var tab := ItemDB.tab_of(def)
	while left > 0:
		var ref := room_in(tab, def)
		if ref == null:
			break
		var stack := stack_at(ref)
		if stack == null:
			var n := mini(left, def.stack_limit())
			_put(ref, GearDB.generate(def) if roll_gear and GearDB.rolls_on_grant(def) else ItemStack.new(def, n))
			left -= n
		else:
			var n := mini(left, def.stack_limit() - stack.count)
			stack.count += n
			left -= n
	return left

## 整件转手时保留原对象和实例属性。只在同种物品合堆后需要放置余量时才拆分。
func add_stack(stack: ItemStack) -> int:
	if stack == null or stack.def == null or stack.count <= 0 or stack.count > stack.def.stack_limit():
		return 0
	var tab := ItemDB.tab_of(stack.def)
	var left := stack.count
	while left > 0:
		var ref := room_in(tab, stack.def)
		if ref == null:
			break
		var existing := stack_at(ref)
		if existing == null:
			var n := mini(left, stack.def.stack_limit())
			_put(ref, stack if n == stack.count else stack.split(n))
			left -= n
		else:
			var n := mini(left, stack.def.stack_limit() - existing.count)
			existing.count += n
			left -= n
	var taken := stack.count - left
	if taken > 0:
		RuneWords.discover(self, stack)
		changed.emit()
	return taken

func room_in(tab: String, def: ItemDef) -> Ref:
	if not bag.has(tab) or def == null or ItemDB.tab_of(def) != tab:
		return null
	if def.stack_limit() > 1:
		var row: Array[ItemStack] = bag[tab]
		for i in row.size():
			if row[i] != null and def.stacks_with(row[i].def) and row[i].count < def.stack_limit():
				return Ref.bag(tab, i)
	return _free_slot(tab)

func _free_slot(tab: String) -> Ref:
	var i := free_index(tab)
	return Ref.bag(tab, i) if i >= 0 else null

## 右键: 把 ref 里的装备穿到它的部位上, 部位上原来有的换回这一格
func equip_from(ref: Ref) -> bool:
	var s := stack_at(ref)
	if s == null or s.def.type != ItemDef.Type.EQUIPMENT:
		return false
	return transfer(ref, Ref.equip(s.def.slot))

## 脱下 slot 这个部位上的装备, 放进物品栏的装备页。需要时自动扩页
func unequip(slot: String) -> bool:
	var s: ItemStack = equipped.get(slot)
	if s == null:
		return false
	return transfer(Ref.equip(slot), room_in(ItemDB.tab_of(s.def), s.def))

## 收藏属于这件装备。仅保护消耗，换装和仓库转移不受影响。
func set_favorite(ref: Ref, value: bool) -> bool:
	var s := stack_at(ref)
	if s == null or ref.container not in [Ref.BAG, Ref.EQUIP] or s.def.type != ItemDef.Type.EQUIPMENT or s.favorite == value:
		return false
	s.favorite = value
	changed.emit()
	return true

## 用掉这一格里的一个
func consume(ref: Ref) -> void:
	var s := stack_at(ref)
	if s == null or s.favorite:
		return
	_take(ref, s, 1)
	changed.emit()

## 把这一格里的东西整个拿出来(扔到地上用)。空格返回 null
func take(ref: Ref) -> ItemStack:
	var s := stack_at(ref)
	if s != null:
		_put(ref, null)
		changed.emit()
	return s

## 物品栏 + 快捷栏 + 身上一共有几个这种物品
func count_of(id: String) -> int:
	return _count_items(id, false)

## 实际可交付的数量必须与 take_items 一致。收藏和穿着的装备仍算持有。
func spendable_count(id: String) -> int:
	return _count_items(id, true)

func _count_items(id: String, spendable_only: bool) -> int:
	var n := 0
	var def := ItemDB.item(id)
	var rows: Array = [bag[ItemDB.tab_of(def)]] if def != null and bag.has(ItemDB.tab_of(def)) else bag.values()
	rows.append(quick)
	if not spendable_only:
		rows.append(equipped.values())
	for row: Array in rows:
		for s: ItemStack in row:
			if s != null and s.def.id == id and not (spendable_only and s.favorite):
				n += mini(s.count, ItemStack.MAX_COUNT - n)
	return n

## 从物品栏 / 快捷栏里拿走 count 个 id 这种东西(先拿快捷栏里的; 身上穿着的不动): 任务收材料用。
## 返回实际拿走几个——不够的话有多少拿多少(要拿够先看 spendable_count)
func take_items(id: String, count: int) -> int:
	var left := count
	var taken := 0
	for i in quick.size():
		var s: ItemStack = quick[i]
		if s == null or s.favorite or s.def.id != id or left <= 0:
			continue
		var n := mini(left, s.count)
		_take(Ref.quick(i), s, n)
		left -= n
		taken += n
	for tab in bag:
		var row: Array[ItemStack] = bag[tab]
		for i in row.size():
			var s: ItemStack = row[i]
			if s == null or s.favorite or s.def.id != id or left <= 0:
				continue
			var n := mini(left, s.count)
			_take(Ref.bag(tab, i), s, n)
			left -= n
			taken += n
	if taken > 0:
		changed.emit()
	return taken

## 身上的装备和物品栏装备页里的装备, 各在哪一格: 身上的在前(部位的顺序同配置), 物品栏里的按格子的顺序。
## bag_only = 只要物品栏里的(分解只收物品栏里的东西)。商店的修理 / 强化 / 分解页拿它列货单
func equipment_refs(bag_only := false) -> Array[Ref]:
	var out: Array[Ref] = []
	if not bag_only:
		for slot in ItemDB.slots():
			if equipped.has(slot["id"]):
				out.append(Ref.equip(slot["id"]))
	var tab := ItemDB.TYPE_IDS[ItemDef.Type.EQUIPMENT]
	for i in cell_count(tab):
		if (bag[tab] as Array[ItemStack])[i] != null:
			out.append(Ref.bag(tab, i))
	return out


# ---------------------------------------------------------------- 开局礼包
## 按开局礼包(配置 items.json 的 starter)发东西: 穿在身上的、放进物品栏的、放进快捷栏的。
## 配置写错的地方 ItemDB 读的时候已经报过了, 这里找不到的就跳过
func apply_starter(kit: Dictionary) -> void:
	var worn = kit.get("equipped", {})
	if worn is Dictionary:
		for slot in worn:
			var def := ItemDB.item(str(worn[slot]))
			if def != null and ItemDB.has_slot(slot):
				equipped[slot] = ItemStack.new(def)
	var bag_list = kit.get("bag", [])
	if bag_list is Array:
		for entry in bag_list:
			if entry is Dictionary:
				var def := ItemDB.item(str(entry.get("id", "")))
				if def != null:
					add(def, int(entry.get("count", 1)))
	var quick_list = kit.get("quick", [])
	if quick_list is Array:
		for i in mini(quick_list.size(), QUICK_SIZE):
			var def := ItemDB.item(str(quick_list[i].get("id", "")))
			if def != null and def.type == ItemDef.Type.CONSUMABLE:
				quick[i] = ItemStack.new(def, mini(int(quick_list[i].get("count", 1)), def.stack_limit()))   # 一格最多一堆的上限(写多了 ItemDB 已经报过)
	# 开局带的钱(配置写错的地方 ItemDB 读的时候已经报过了)
	if ItemDB.whole_number(kit.get("gold", 0), 0):
		add_gold(int(kit.get("gold", 0)))
	changed.emit()

# ---------------------------------------------------------------- 存档
## 按来源散件的实际词条池和数值区间核验。不接受普通属性、额外标记或其他部位的秘纹。
static func valid_etching(row: Variant) -> bool:
	if not row is Dictionary or row.size() != 3 or not row.get("item") is String or not row.get("id") is String:
		return false
	var def := ItemDB.item(row.item)
	if def == null or def.rarity != "rare" or not GearDB.variable(def):
		return false
	for entry: Dictionary in GearDB.affix_pool_for(def):
		if entry.id == row.id and GearDB.mechanic(entry.stat):
			var span := GearDB.roll_range(entry, def)
			return ItemDB.whole_number(row.get("value"), span.x) and row.value <= span.y
	return false

## 逐行修复并复制。每次从 JSON 读入都把整数值归一为 int，坏行不影响前后两枚同款秘纹。
static func parse_etchings(raw: Variant, errors := PackedStringArray()) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not raw is Array:
		errors.append("紫装秘纹应为列表")
		return out
	for i in raw.size():
		var row: Variant = raw[i]
		if not valid_etching(row):
			errors.append("第 %d 枚紫装秘纹无效，已丢弃" % (i + 1))
			continue
		out.append({"item":row.item, "id":row.id, "value":int(row.value)})
	return out

## 存档里的那一段(SaveDB 的格式): 金币、物品栏的每一页、身上的装备、快捷栏、回购列表、紫装秘纹。
## 物品格只记道具的 id 和个数, 装备自己的数据(强化 / 磨损 / 红字 / 随机词条, 不是默认值的)再带着(ItemStack.to_save), 空格是 null
func to_save() -> Dictionary:
	var pages := {}
	for tab in bag:
		var stacks: Array = []
		for s: ItemStack in bag[tab]:
			stacks.append(null if s == null else s.to_save())
		pages[tab] = stacks
	var worn := {}
	for slot in equipped:
		worn[slot] = (equipped[slot] as ItemStack).to_save()
	var bar: Array = []
	for s in quick:
		bar.append(null if s == null else s.to_save())
	var out := {"gold": gold, "bag": pages, "equipped": worn, "quick": bar, "buyback": buyback.duplicate(true)}
	if not words.is_empty():
		out.words = words.duplicate()
	if not imprints.is_empty():
		out.imprints = imprints.keys()
	if not etchings.is_empty():
		out.etchings = etchings.duplicate(true)
	return out

## 把存档里的那一段套上来(SaveDB 已经校验过: 道具都在, 放的页 / 部位 / 类型都对)。什么都不发:
## 开局套完了由 Player 统一刷新能力
func apply_save(data: Dictionary) -> void:
	etchings = parse_etchings(data.get("etchings", []))
	words.clear()
	for id: Variant in data.get("words", []):
		if id is String and id in RuneWords.ids() and id not in words:
			words.append(id)
	imprints.clear()
	for id in data.get("imprints", []):
		imprints[id] = true
	gold = int(data.get("gold", 0))
	open_rows = TAB_GRID.y
	for tab in bag:
		var row: Array[ItemStack] = bag[tab]
		var saved: Array = data.get("bag", {}).get(tab, [])
		row.resize(page_cells(saved.size()))
		reindex(tab)
		for i in row.size():
			row[i] = ItemStack.from_save(saved[i]) if i < saved.size() and saved[i] != null else null
	equipped.clear()
	for slot in data.get("equipped", {}):
		equipped[slot] = ItemStack.from_save(data["equipped"][slot])
	var bar: Array = data.get("quick", [])
	for i in quick.size():
		quick[i] = ItemStack.from_save(bar[i]) if i < bar.size() and bar[i] != null else null
	buyback = (data.get("buyback", {}) as Dictionary).duplicate(true)
	# 旧存档可能在系统开放前已经拼好。仅认领角色实际持有的成品。
	for ref in equipment_refs():
		RuneWords.discover(self,stack_at(ref))
	_cooldowns.clear()

# ---------------------------------------------------------------- 金币 / 买卖
## 得到 amount 金币(捡到 / 卖东西), 夹到上限里。返回实际加了多少; 没加(0 个 / 已经满了)就什么都不发
func add_gold(amount: int) -> int:
	if amount <= 0 or gold >= ShopDB.gold_max():
		return 0
	var delta := mini(amount, ShopDB.gold_max() - gold)
	gold += delta
	gold_changed.emit(delta)
	return delta

## 花掉 amount 金币。不够就什么都不改、返回 false
func spend_gold(amount: int) -> bool:
	if amount < 0 or gold < amount:
		return false
	if amount > 0:
		gold -= amount
		gold_changed.emit(-amount)
	return true

## 数量接口最多返回一个 64 位整数。背包按需扩页，询价与预览不分配格子。
func room_for(def: ItemDef) -> int:
	return ItemStack.MAX_COUNT if def != null and bag.has(ItemDB.tab_of(def)) else 0

func _fits_all(outputs: Array[Dictionary]) -> bool:
	for o in outputs:
		if room_for(ItemDB.item(str(o["id"]))) <= 0:
			return false
	return true

## 从商店 shop_id 买第 index 件货 count 个(单价 x count 金币)。钱不够(NO_GOLD)/ 物品栏放不下这么多(NO_ROOM)时什么都不改;
## 没有这件货 NO_SUCH_THING。买到的都是新的(没强化、满耐久)
func buy(shop_id: String, index: int, count := 1) -> Trade:
	var shop := ShopDB.shop(shop_id)
	if shop == null or index < 0 or index >= shop.goods.size() or count <= 0:
		return Trade.NO_SUCH_THING
	var def := shop.item(index)
	if def == null:
		return Trade.NO_SUCH_THING
	var unit := int(shop.goods[index]["price"])
	@warning_ignore("integer_division")
	if unit > 0 and count > gold / unit:
		return Trade.NO_GOLD
	var total := unit * count
	if room_for(def) < count:
		return Trade.NO_ROOM
	_add_quiet(def, count, true)
	spend_gold(total)
	changed.emit()
	return Trade.OK

## 把商店 shop_id 的回购列表里第 index 条买回来(整条, 按卖出去时的价钱, 还是卖出去时的那一件)。钱不够 / 放不下时什么都不改; 没有这一条 NO_SUCH_THING
func buy_back(shop_id: String, index: int) -> Trade:
	var entry := _bought_back(shop_id, index)
	if entry.is_empty():
		return Trade.NO_SUCH_THING
	var stack := ItemStack.from_save(entry)
	if stack.def == null:
		return Trade.NO_SUCH_THING
	# 先把这一条从列表里拿掉再成交: 成交途中(进货、扣钱)界面会跟着信号重画, 那时候列表得已经是成交之后的; 没成交再放回去
	var list: Array = buyback.get(shop_id, [])
	list.remove_at(index)
	var total := int(entry["total"])
	if gold < total or room_for(stack.def) < stack.count:
		list.insert(index, entry)
		return Trade.NO_GOLD if gold < total else Trade.NO_ROOM
	add_stack(stack)
	spend_gold(total)
	return Trade.OK

## 回购列表里的第 index 条: {"id", "count", "total"}; 没有返回空字典
func _bought_back(shop_id: String, index: int) -> Dictionary:
	var list: Array = buyback.get(shop_id, [])
	return list[index] if index >= 0 and index < list.size() and list[index] is Dictionary else {}

## 回购价不超过钱包上限。乘法前先判断，极大堆叠也不会溢出。
static func sale_total(stack: ItemStack) -> int:
	if stack == null or stack.count <= 0:
		return 0
	var unit := ShopDB.sell_price(stack.def)
	var cap := ShopDB.gold_max()
	@warning_ignore("integer_division")
	if unit > 0 and stack.count > cap / unit:
		return cap
	return unit * stack.count

## 把 ref 这一格里的东西整堆卖给商店 shop_id, 得 定价 x sell_ratio x 个数(见 ShopDB.sell_price), 记进这家商店的回购列表。
## 只收物品栏 / 快捷栏里的(穿在身上的先脱下来)和商店收的(定价不是 0): 别的什么都不改, 返回 CANNOT_SELL
func sell(shop_id: String, ref: Ref) -> Trade:
	if ShopDB.shop(shop_id) == null:
		return Trade.NO_SUCH_THING
	var stack := stack_at(ref)
	if stack == null or stack.favorite or ref.container == Ref.EQUIP:
		return Trade.CANNOT_SELL
	var total := sale_total(stack)
	if total <= 0:
		return Trade.CANNOT_SELL
	# 先记进回购列表再成交(理由同 buy_back): 东西离开格子、金币到账的时候界面跟着信号重画, 列表得已经记上这一条
	var entry := stack.to_save()
	entry["total"] = total
	var list: Array = buyback.get(shop_id, [])
	list.push_front(entry)
	while list.size() > ShopDB.buyback_max():
		list.pop_back()
	buyback[shop_id] = list
	take(ref)
	add_gold(total)
	return Trade.OK

## 商店 shop_id 的回购列表(最后卖的在前): [{"id", "count", "total", "plus"?, "durability"?, "amplify"?, "affixes"?}]。没卖过是空的
func buyback_of(shop_id: String) -> Array:
	return buyback.get(shop_id, [])

# ---------------------------------------------------------------- 冷却
## 这个道具还要等多久才能再用(秒)。冷却按道具记: 同一种药水, 物品栏里的和快捷栏里的共用一个冷却
func cooldown_left(id: String) -> float:
	if not _cooldowns.has(id):
		return 0.0
	return maxf(0.0, float(_cooldowns[id]["total"]) - _since(float(_cooldowns[id]["start"])))

func start_cooldown(def: ItemDef) -> void:
	_cooldowns[def.id] = {"start": _now(), "total": def.cooldown}

## 游戏时间: 第几个物理帧(整数, 存成 float)。按物理帧数算, 无头运行和固定帧率下结果也一样。
## 时刻按帧数记、相减之后才除成秒(_since), 不各自舍入(见 Player._now)
func _now() -> float:
	return float(Engine.get_physics_frames())

## 从 t0(帧数)到现在过了几秒
func _since(t0: float) -> float:
	return (_now() - t0) / float(Engine.physics_ticks_per_second)

# ---------------------------------------------------------------- 合计 / 整理
## 身上装备的属性合计: 键 -> 数值(没有加成的键不在里面)。装备自己的 + 强化的加成 + 红字 + 随机词条 + 生效的套装效果;
## 磨损了(耐久 0)的装备几样都不算
func stat_totals() -> Dictionary:
	return _totals_for(equipped)

## 只替换对应槽位的引用，装备本身不复制、不改写。算的是装备提供的加成，未套用人物成长公式。
func equip_delta(candidate: ItemStack) -> Dictionary:
	if candidate == null or candidate.def == null or candidate.def.type != ItemDef.Type.EQUIPMENT:
		return {}
	var proposed := equipped.duplicate()
	proposed[candidate.def.slot] = candidate
	var before := stat_totals()
	var after := _totals_for(proposed)
	var result := {}
	for key in ItemDB.STAT_INFO:
		var diff := float(after.get(key, 0.0)) - float(before.get(key, 0.0))
		if not is_zero_approx(diff):
			result[key] = diff
	return result

static func _totals_for(gear: Dictionary) -> Dictionary:
	var totals := {}
	var counts := _sets_for(gear)
	for id in counts:
		var set := ItemDB.item_set(id)
		if set != null:
			for bonus in set.active(int(counts[id])):
				_add_stats(totals, bonus["stats"])
	for s: ItemStack in gear.values():
		if s.is_broken():
			continue
		_add_stats(totals, s.base_stats())
		_add_stats(totals, s.enhance_stats())
		_add_stats(totals, s.amplify_stats())   # 红字(任务 84): 增幅的装备多出来的那一样四维
		_add_stats(totals, s.affix_stats())   # 随机词条(任务 85)
		_add_stats(totals, WhiteSockets.stats(s))
		_add_stats(totals, RuneWords.stats(s))
		_add_stats(totals, EpicMarks.stats(s))
	# 换装比较和人物实战都使用封顶后的秘技，溢出部分不能虚报提升。
	for key: String in totals:
		if ArtAffixes.special(key):
			totals[key] = ArtAffixes.power(totals, key)
	return totals

## 身上穿着的、没磨损的装备带的属性攻击(任务 82)并在一起, 去重、按属性的次序: 人物的攻击都带上这些属性(见 Player._collect_attack_elements)
func attack_elements() -> Array[AttackDef.Element]:
	var out: Array[AttackDef.Element] = []
	for s: ItemStack in equipped.values():
		if not s.is_broken():
			AttackDef.add_elements(out, s.def.attack_elements)
	out.sort()
	return out

## 身上穿着的、没磨损的各个套装各有几件: 套装 id -> 件数
func set_counts() -> Dictionary:
	return _sets_for(equipped)

static func _sets_for(gear: Dictionary) -> Dictionary:
	var counts := {}
	for s: ItemStack in gear.values():
		if s.def.set_id != "" and not s.is_broken():
			counts[s.def.set_id] = int(counts.get(s.def.set_id, 0)) + 1
	return counts

static func _add_stats(totals: Dictionary, add: Dictionary) -> void:
	for key in add:
		if key in PactAffixes.KEYS or key in SurgeRules.KEYS or key.begins_with(RuneWords.PREFIX):
			totals[key] = maxf(float(totals.get(key, 0.0)), float(add[key]))
		else:
			totals[key] = float(totals.get(key, 0.0)) + float(add[key])

## 整理这一页: 可堆叠的同种物品并到一起, 然后按稀有度从高到低、再按名字, 从左上角排下去。
## 装备一件一格, 整件地挪(强化等级 / 耐久跟着这一格走); 同一种里强化高的排在前面
func sort_tab(tab: String) -> void:
	if not bag.has(tab):
		return
	var row: Array[ItemStack] = bag[tab]
	var whole: Array[ItemStack] = []
	var stacks := {}
	for item in row:
		if item == null:
			continue
		if item.def.stack_limit() == 1:
			whole.append(item)
			continue
		var list: Array = stacks.get_or_add(item.def.id, [])
		var left := item.count
		if not list.is_empty():
			var last: ItemStack = list.back()
			var merged := mini(left, item.def.stack_limit() - last.count)
			last.count += merged
			left -= merged
		if left > 0:
			list.append(ItemStack.new(item.def, left))
	var defs: Array[ItemDef] = []
	for id in stacks:
		defs.append(ItemDB.item(id))
	defs.sort_custom(_sort_order)
	whole.sort_custom(_sort_stacks)
	var out: Array[ItemStack] = []
	for def in defs:
		out.append_array(stacks[def.id])
	out.append_array(whole)
	for i in row.size():
		row[i] = out[i] if i < out.size() else null
	reindex(tab)
	changed.emit()

## 整件挪的那几格谁先谁后: 先按道具(_sort_order), 同一种里强化高的在前、耐久多的在前
static func _sort_stacks(a: ItemStack, b: ItemStack) -> bool:
	if _sort_order(a.def, b.def):
		return true
	if _sort_order(b.def, a.def):
		return false
	if a.plus != b.plus:
		return a.plus > b.plus
	return a.durability > b.durability

static func _sort_order(a: ItemDef, b: ItemDef) -> bool:
	var ra := ItemDB.rarity_rank(a.rarity)
	var rb := ItemDB.rarity_rank(b.rarity)
	if ra != rb:
		return ra > rb
	# 同一档里按名字排: 用当前语言的名字, 中文下就是中文的顺序
	var name_a := I18n.t(a.display_name)
	var name_b := I18n.t(b.display_name)
	if name_a != name_b:
		return name_a < name_b
	return a.id < b.id

# ---------------------------------------------------------------- 耐久
## 人物打中了一下(kind = "attack")/ 被打中了一下("hit"): 身上会这样磨的装备(部位的 wear, 见 ItemDB)各磨掉 GearDB.wear_amount(kind)。
## 已经磨损的不再磨。磨了发 worn; 刚磨到 0 的发 gear_worn_out, 最后再发一次 changed(它的属性从此不算了)
func wear(kind: String) -> void:
	var amount := GearDB.wear_amount(kind)
	if amount <= 0.0:
		return
	var touched := false
	var broke := false
	for s: ItemStack in equipped.values():
		if s.def.wear != kind or not s.wears() or s.is_broken():
			continue
		# 对齐到千分之一: 24 - 5 x 0.2 这种会算出 23.000000000000004, 显示 / 算修理费的时候当成 24
		s.durability = maxf(0.0, snappedf(s.durability - amount, 0.001))
		touched = true
		if s.is_broken():
			gear_worn_out.emit(s)
			broke = true
	if touched:
		worn.emit()
	if broke:
		changed.emit()

## 把这一件修到满耐久要多少金币(掉了几点 x 单价, 见 GearDB.repair_cost); 不磨损 / 没磨损是 0
func repair_cost(stack: ItemStack) -> int:
	return GearDB.repair_cost(stack.def, stack.durability_lost()) if stack != null else 0

## 身上和物品栏里磨损的装备一共要多少修理费
func repair_costs() -> int:
	var total := 0
	for ref in equipment_refs():
		total += repair_cost(stack_at(ref))
	return total

## 把 ref 那一格的装备修到满耐久, 花修理费。没磨损 / 钱不够就什么都不改, 返回 false
func repair(ref: Ref) -> bool:
	var s := stack_at(ref)
	var cost := repair_cost(s)
	if s == null or cost <= 0 or gold < cost:
		return false
	s.durability = float(s.def.durability)
	spend_gold(cost)
	changed.emit()
	return true

## 把身上和物品栏里磨损的装备都修好(商店的 Repair all)。没有要修的 / 钱不够全都修就什么都不改, 返回 0; 要不然返回花了多少
func repair_all() -> int:
	var total := repair_costs()
	if total <= 0 or gold < total:
		return 0
	var worn: Array[ItemStack] = []
	for ref in equipment_refs():
		var s := stack_at(ref)
		if repair_cost(s) > 0:
			worn.append(s)
	for s in worn:
		s.durability = float(s.def.durability)
	spend_gold(total)
	changed.emit()
	return total

# ---------------------------------------------------------------- 强化 / 增幅 / 分解
## 把 ref 那一格的装备强化一级(规则见 GearDB): 花费(金币 + 材料)成了失败了都要花。花不起(NO_GOLD / NO_MATERIAL)、
## 不是装备 / 这个部位不能强化 / 已经到顶了(CANNOT)什么都不改。rng 不传就用全局的随机数。
## 打了红字的装备是增幅(任务 84): 走增幅的那一套表(成功率 / 失败的后果 / 花费), 成了也是等级 +1。
## use_ticket = 用保护券(任务 84): 这一步有"用券"的写法(会碎的那几步)就按它算, 要身上有一张(NO_TICKET, 什么都不动);
## **成了不消耗, 失败了才用掉一张**(同 DNF)。没有"用券"的写法的那一步券用不上(照不用券的算, 也不消耗)。
## 返回 {"result": Forge, "plus": 现在强化到几(碎了是 -1), "chance": 这一下的成功率(0 ~ 100), "ticket": 这一次是不是用掉了一张保护券}
func enhance(ref: Ref, rng: RandomNumberGenerator = null, use_ticket := false) -> Dictionary:
	var s := stack_at(ref)
	if s == null or s.def.type != ItemDef.Type.EQUIPMENT:
		return {"result": Forge.CANNOT, "plus": -1, "chance": 0.0, "ticket": false}
	var kind := GearDB.kind_of(s)
	var step := GearDB.enhance_step(s.def.slot, s.plus, use_ticket, kind)
	if not GearDB.can_enhance(s.def) or step.is_empty() or (step.fail == GearDB.Fail.BREAK and (s.favorite or WhiteSockets.occupied(s))):
		return {"result": Forge.CANNOT, "plus": s.plus, "chance": 0.0, "ticket": false}
	var chance := GearDB.enhance_chance(s.def.slot, s.plus, s.def.rarity, kind)
	var cost := GearDB.enhance_cost(s.def, s.plus, kind)
	# 保护券(任务 84): 这一步有"用券"的写法、又要用, 身上得有一张——成败都先记下是哪一种, 失败了才拿走
	var ticket := ""
	if use_ticket and GearDB.step_ticket(s.def.slot, s.plus, kind):
		ticket = GearDB.ticket_item(kind)
		if ticket == "" or count_of(ticket) < 1:
			return {"result": Forge.NO_TICKET, "plus": s.plus, "chance": chance, "ticket": false}
	if gold < int(cost["gold"]):
		return {"result": Forge.NO_GOLD, "plus": s.plus, "chance": chance, "ticket": false}
	if not _has_materials(cost["materials"]):
		return {"result": Forge.NO_MATERIAL, "plus": s.plus, "chance": chance, "ticket": false}
	_pay(cost)
	var roll := rng.randf() * 100.0 if rng != null else randf() * 100.0
	if roll < chance:
		s.plus += 1
		changed.emit()
		return {"result": Forge.OK, "plus": s.plus, "chance": chance, "ticket": false}
	var after := -1
	if int(step["fail"]) == GearDB.Fail.BREAK:
		_put(ref, null)   # 损坏了: 装备没了
	else:
		if int(step["fail"]) == GearDB.Fail.RESET:
			s.plus = 0
		elif int(step["fail"]) == GearDB.Fail.DROP:
			s.plus = maxi(0, s.plus - int(step["by"]))
		after = s.plus
	if ticket != "":
		take_items(ticket, 1)   # 失败了: 保护券用掉一张(它会发 changed, 界面重画的时候等级已经是降过的了)
	changed.emit()
	return {"result": Forge.BROKEN if after < 0 else Forge.FAILED, "plus": after, "chance": chance, "ticket": ticket != ""}

## 给 ref 那一格的装备打上红字(任务 84; 增幅书的效果, 书的消耗在 Player.use_amplify_book): kind 是四维的哪一种(ItemDB.AMPLIFY_KINDS 里的一个)。
## 要是装备、这个部位能增幅(能强化的都行)、它还没有红字或者红字是别的属性(同一种再打不算, 不白白用掉书); 不满足什么都不改, 返回 false。
## 打上了发 changed: 穿在身上的话人物重算能力(红字的属性按增幅等级算, +0 的时候是 0)
func give_amplify(ref: Ref, kind: String) -> bool:
	var s := stack_at(ref)
	if s == null or s.def.type != ItemDef.Type.EQUIPMENT or not GearDB.can_amplify(s.def) or not ItemDB.AMPLIFY_KINDS.has(kind) or s.amplify == kind:
		return false
	s.amplify = kind
	changed.emit()
	return true

## 这一套(强化 / 增幅)的保护券人物身上带着几张
func ticket_count(kind: int) -> int:
	var id := GearDB.ticket_item(kind)
	return count_of(id) if id != "" else 0

## 把 ref 那一格物品栏里的装备拆成材料(按稀有度的产物表, 见 GearDB): 只收物品栏装备页里的(身上的先脱下来)、配了产物表的,
## 别的什么都不改(CANNOT)。物品栏放不下每一种产物"最多个数"时不拆(NO_ROOM; 几种产物合起来算, 见 _fits_all)。
## 返回 {"result": Forge, "got": {材料 id: 个数}}
func disassemble(ref: Ref, rng: RandomNumberGenerator = null) -> Dictionary:
	var s := stack_at(ref)
	if s == null or s.def.type != ItemDef.Type.EQUIPMENT or ref.container != Ref.BAG or s.favorite or not GearDB.can_disassemble(s.def) or WhiteSockets.occupied(s):
		return {"result": Forge.CANNOT, "got": {}}
	if not _fits_all(GearDB.disassemble_outputs(s.def)):
		return {"result": Forge.NO_ROOM, "got": {}}
	var got := GearDB.disassemble_roll(s.def, rng)
	_put(ref, null)
	for id in got:
		_add_quiet(ItemDB.item(str(id)), int(got[id]))
	changed.emit()
	return {"result": Forge.OK, "got": got}

## 铁匠铺刻印。提交时重查部位、当前实例、已收录来源及价格。所有数据写完后再通知界面。
func _imprint_target(ref: Ref, expected: ItemStack) -> String:
	if not ImprintDB.enabled():
		return I18n.t("Imprinting is unavailable.")
	if not is_open(ref) or stack_at(ref) != expected or not ImprintDB.is_trophy(expected):
		return I18n.t("Select the same boss item again.")
	return ""

func extract_problem(ref: Ref, expected: ItemStack) -> String:
	var problem := _imprint_target(ref, expected)
	if not problem.is_empty():
		return problem
	if ref.container != Ref.BAG:
		return I18n.t("Unequip before extraction.")
	if expected.favorite:
		return I18n.t("Remove from favorites before extraction.")
	if expected.locked_affixes() > 0:
		return I18n.t("Unlock all affixes before extraction.")
	var seal := ItemDB.item(HuntDB.SEAL)
	if seal == null or room_for(seal) < ImprintDB.seals():
		return I18n.t("Make room for Hunt Seals.")
	return ""

func extract_imprint(ref: Ref, expected: ItemStack) -> bool:
	if not extract_problem(ref, expected).is_empty():
		return false
	_put(ref, null)
	imprints[expected.def.id] = true
	_add_quiet(ItemDB.item(HuntDB.SEAL), ImprintDB.seals())
	changed.emit()
	return true

func imprint_problem(ref: Ref, expected: ItemStack, effect: String, trigger: String) -> String:
	var problem := _imprint_target(ref, expected)
	if not problem.is_empty():
		return problem
	var id := expected.def.id
	if not ImprintDB.allowed(imprints, id, effect) or not ImprintDB.allowed(imprints, id, trigger):
		return I18n.t("Use collected powers for this slot.")
	if effect == ImprintDB.effect_id(expected) and ImprintDB.same_trigger(trigger, ImprintDB.trigger_id(expected)):
		return I18n.t("This combination is already active.")
	if gold < ImprintDB.price(expected, effect, trigger):
		return I18n.t("Insufficient gold to imprint.")
	return ""

func apply_imprint(ref: Ref, expected: ItemStack, effect: String, trigger: String) -> bool:
	if not imprint_problem(ref, expected, effect, trigger).is_empty():
		return false
	var cost := ImprintDB.price(expected, effect, trigger)
	var id := expected.def.id
	expected.imprint_effect = "" if effect == id else effect
	expected.imprint_trigger = "" if ImprintDB.same_trigger(id, trigger) else trigger
	spend_gold(cost)
	changed.emit()
	return true

## 兑换时重查当前关卡与职业，先预留装备格。扣款、写入实际带词条的装备后只通知一次。
func redeem_hunt(game: Game, dungeon: GameData.DungeonDef, id: String) -> bool:
	if game.player.inventory != self or dungeon == null or WorldDB.dungeon(dungeon.id) != dungeon or not game.dungeon_unlocked(dungeon):
		return false
	var cost := HuntDB.price(id)
	if cost <= 0 or HuntDB.target(dungeon.id, game.player.class_id) != id or count_of(HuntDB.SEAL) < cost:
		return false
	var dest := _free_slot(ItemDB.tab_of(ItemDB.item(id)))
	if dest == null:
		return false
	var reward := HuntDB.gear(id)
	_pay({"gold": 0, "materials": {HuntDB.SEAL: cost}})
	_put(dest, reward)
	game.goals.note_redeem(id)
	changed.emit()
	return true

## 一份强化的花费(金币 + 材料, 见 GearDB.enhance_cost)现在付不付得起
func can_afford(cost: Dictionary) -> bool:
	return gold >= int(cost["gold"]) and _has_materials(cost["materials"])

## 要的材料物品栏里够不够(材料只能在物品栏里)
func _has_materials(materials: Dictionary) -> bool:
	for id in materials:
		if count_of(str(id)) < int(materials[id]):
			return false
	return true

## 付强化的花费: 扣金币(发 gold_changed)、从物品栏里拿走材料。调用的人先查过够不够
func _pay(cost: Dictionary) -> void:
	var tab := ItemDB.TYPE_IDS[ItemDef.Type.MATERIAL]
	var materials: Dictionary = cost["materials"]
	for i in cell_count(tab):
		var s: ItemStack = bag[tab][i]
		if s == null or not materials.has(s.def.id) or int(materials[s.def.id]) <= 0:
			continue
		var n := mini(s.count, int(materials[s.def.id]))
		materials[s.def.id] = int(materials[s.def.id]) - n
		_take(Ref.bag(tab, i), s, n)
	spend_gold(int(cost["gold"]))

# ---------------------------------------------------------------- 随机词条的变换(任务 85)
## 变换 ref 那一格装备的随机词条(DNF 的"变换封印属性"): 没锁的行各换一条新的、锁着的不动(规则见 GearDB.reroll_affixes), 花费(金币 + 材料)照扣。
## 不是装备 / 不能开词条 / 全锁着 / 一条也换不动(CANNOT)、钱不够(NO_GOLD)、材料不够(NO_MATERIAL)什么都不改。rng 不传就用全局的随机数。
## 返回 {"result": Forge, "changed": 换了几条}
func reroll_affixes(ref: Ref, rng: RandomNumberGenerator = null) -> Dictionary:
	var s := stack_at(ref)
	var first := GearDB.can_roll_blank(s)
	if not first and (s == null or s.def.type != ItemDef.Type.EQUIPMENT or s.legacy_roll or s.locked_affixes() >= s.affixes.size()):
		return {"result": Forge.CANNOT, "changed": 0}
	var cost := GearDB.affix_reroll_cost(s.def)
	if gold < int(cost["gold"]):
		return {"result": Forge.NO_GOLD, "changed": 0}
	if not _has_materials(cost["materials"]):
		return {"result": Forge.NO_MATERIAL, "changed": 0}
	# 首次开词条只替换底材品质与词条，保留 uid、强化、耐久、红字和刻印。
	var rolled: Dictionary
	if first:
		var fresh := GearDB.generate(s.def, rng)
		rolled = {"lines": fresh.affixes, "changed": fresh.affixes.size(), "quality": fresh.quality}
	else:
		rolled = GearDB.reroll_affixes(s, rng)
	if int(rolled["changed"]) <= 0:
		return {"result": Forge.CANNOT, "changed": 0}   # 池子里没有它能用的词条了: 一条也换不动, 不收钱
	_pay(cost)
	if first:
		s.quality = rolled.quality
	s.affixes.clear()
	(s.affixes as Array).assign(rolled["lines"])
	changed.emit()
	return {"result": Forge.OK, "changed": int(rolled["changed"])}

## 把 ref 那一格装备的第 index 条词条锁上(locked = true)/ 解开: 变换的时候锁着的行不换。能锁的条数有上限(GearDB.affix_lock_limit)。
## 没有这一格 / 这一条 / 已经是要的那个状态 / 锁满了返回 false, 什么都不改
func set_affix_lock(ref: Ref, index: int, locked: bool) -> bool:
	var s := stack_at(ref)
	if s == null or index < 0 or index >= s.affixes.size() or bool(s.affixes[index].get("locked", false)) == locked:
		return false
	if locked and (s.legacy_roll or s.locked_affixes() >= GearDB.affix_lock_limit(s)):
		return false
	s.affixes[index]["locked"] = locked
	changed.emit()
	return true

## 变换 ref 那一格装备的词条要花多少(见 GearDB.affix_reroll_cost); 没有这一格 / 不带词条是 0
func affix_reroll_cost(ref: Ref) -> Dictionary:
	return GearDB.affix_reroll_cost(stack_at(ref).def) if stack_at(ref) != null else {"gold": 0, "materials": {}}

## 旧版扩展券不再消耗。保留调用接口供已有道具效果查询。
func can_expand() -> bool:
	return false

func expand_rows(_n: int) -> bool:
	return false
