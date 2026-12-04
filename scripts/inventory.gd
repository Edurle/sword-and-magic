class_name Inventory
extends RefCounted
## 玩家的物品(纯数据, 不依赖场景节点): 物品栏(按类型分页)、身上的装备、快捷栏。
## 由 Player 持有一份; 界面(ItemUI)读它、调用这里的方法移动物品, Player 按身上的装备刷新能力。
##
## 规则(和 DNF 一样):
##   - 物品栏按类型分页, 每一页只放对应类型的物品; 装备槽只放部位相符的装备; 快捷栏只放消耗品
##   - 装备等级(level)比人物等级高的装备穿不上(见 level)
##   - 可堆叠的物品放进同一格, 到了堆叠上限另开一格
##   - 两个格子之间(transfer): 目标空着就挪过去, 同一种可堆叠物品就合并, 否则互换(各自都得能放进对方的格子)
##   - 放不下就什么都不改, 返回 false
##   - 任何改动都发 changed, 界面和玩家能力跟着刷新
## 金币(和 DNF 一样不是物品, 是人物身上的一个数 gold): 捡金币 / 卖东西得钱, 买东西花钱, 有上限(见 ShopDB); 改动发 gold_changed
## 买卖(配置在 ShopDB, 都返回一个 Trade 说明成没成): 买要钱够、物品栏放得下这么多, 不然一个都不卖;
##   卖只能卖物品栏 / 快捷栏里的(穿在身上的先脱下来), 一整堆一起卖, 定价 0 的商店不收; 卖出去的记进这家商店的回购列表, 能按卖出去时的价钱买回来
## 存档(SaveDB): to_save 把这里的全部(金币 / 物品栏 / 装备 / 快捷栏 / 回购列表)拼成一段数据, apply_save 套回来。冷却不存

signal changed
## 想把一件装备穿到部位上, 但人物的等级不够(什么都没变; 界面拿它提示)
signal equip_refused(def: ItemDef)
## 金币变了(捡到 / 买卖): delta = 多了多少(负数是花了)
signal gold_changed(delta: int)

## 买卖的结果(界面拿它写提示)
enum Trade { OK, NO_GOLD, NO_ROOM, CANNOT_SELL, NO_SUCH_THING }

## 物品栏每一页几列 x 几行
const TAB_GRID := Vector2i(6, 4)
## 快捷栏有几格
const QUICK_SIZE := 6

## 人物等级: 装备等级比它高的装备穿不上。由 Player 设置(升级的时候跟着改)
var level := 1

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

## 页的 id -> Array[ItemStack](null = 空格)
var bag: Dictionary = {}
## 部位的 id -> ItemStack
var equipped: Dictionary = {}
## 快捷栏, null = 空格
var quick: Array[ItemStack] = []
## 物品 id -> 什么时候可以再用(游戏时间, 秒; 见 _now)
var _cooldowns: Dictionary = {}
## 身上有多少金币; 最多 ShopDB.gold_max()
var gold := 0
## 卖给商店的东西, 按商店记着能回购: 商店 id -> [{"id": 物品 id, "count": 个数, "total": 卖得了多少金币}], 最后卖的在前。
## 一家最多留 ShopDB.buyback_max() 条, 超了最早卖的挤掉
var buyback: Dictionary = {}

func _init() -> void:
	for t in ItemDB.tabs():
		var row: Array[ItemStack] = []
		row.resize(TAB_GRID.x * TAB_GRID.y)
		bag[t["id"]] = row
	quick.resize(QUICK_SIZE)

# ---------------------------------------------------------------- 读写一格
## 这个格子存在吗(页 / 序号 / 部位都是对的)
func is_valid(ref: Ref) -> bool:
	if ref == null:
		return false
	match ref.container:
		Ref.BAG:
			return bag.has(ref.tab) and ref.index >= 0 and ref.index < TAB_GRID.x * TAB_GRID.y
		Ref.EQUIP:
			return ItemDB.has_slot(ref.slot)
	return ref.index >= 0 and ref.index < QUICK_SIZE

## 格子里的物品, 空格返回 null。不存在 / 传了 null 的格子也返回 null
func stack_at(ref: Ref) -> ItemStack:
	if not is_valid(ref):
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
	if not is_valid(ref) or def == null:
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
			var row: Array[ItemStack] = bag[ref.tab]
			row[ref.index] = stack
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
## 否则互换(各自都得能放进对方的格子)。放不下就什么都不改, 返回 false。
func transfer(src: Ref, dst: Ref, amount := -1) -> bool:
	var s := stack_at(src)
	if s == null or dst == null or not is_valid(dst) or src.is_same(dst):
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
			_put(dst, ItemStack.new(s.def, amount))
			s.count -= amount
		else:
			_put(dst, s)
			_put(src, null)
	elif s.def.stacks_with(d.def):
		var n := mini(s.def.max_stack - d.count, amount)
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
func add(def: ItemDef, count := 1) -> int:
	var left := count
	var tab := ItemDB.tab_of(def)
	while left > 0:
		var ref := room_in(tab, def)
		if ref == null:
			break
		var stack := stack_at(ref)
		if stack == null:
			var n := mini(left, def.max_stack)
			_put(ref, ItemStack.new(def, n))
			left -= n
		else:
			var n := mini(left, def.max_stack - stack.count)
			stack.count += n
			left -= n
	if left != count:
		changed.emit()
	return left

## 这一页里能再放进一个 def 的格子: 先找还没堆满的同种物品, 再找空格。没有返回 null
func room_in(tab: String, def: ItemDef) -> Ref:
	if not bag.has(tab) or def == null:
		return null
	var row: Array[ItemStack] = bag[tab]
	for i in row.size():
		if row[i] != null and def.stacks_with(row[i].def) and row[i].count < def.max_stack:
			return Ref.bag(tab, i)
	for i in row.size():
		if row[i] == null:
			return Ref.bag(tab, i)
	return null

## 右键: 把 ref 里的装备穿到它的部位上, 部位上原来有的换回这一格
func equip_from(ref: Ref) -> bool:
	var s := stack_at(ref)
	if s == null or s.def.type != ItemDef.Type.EQUIPMENT:
		return false
	return transfer(ref, Ref.equip(s.def.slot))

## 脱下 slot 这个部位上的装备, 放进物品栏的装备页。物品栏满了就什么都不改, 返回 false
func unequip(slot: String) -> bool:
	var s: ItemStack = equipped.get(slot)
	if s == null:
		return false
	return transfer(Ref.equip(slot), room_in(ItemDB.tab_of(s.def), s.def))

## 用掉这一格里的一个
func consume(ref: Ref) -> void:
	var s := stack_at(ref)
	if s == null:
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
	var n := 0
	for row: Array[ItemStack] in bag.values():
		for s in row:
			if s != null and s.def.id == id:
				n += s.count
	for s in quick:
		if s != null and s.def.id == id:
			n += s.count
	for s: ItemStack in equipped.values():
		if s.def.id == id:
			n += s.count
	return n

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
				quick[i] = ItemStack.new(def, int(quick_list[i].get("count", 1)))
	# 开局带的钱(配置写错的地方 ItemDB 读的时候已经报过了)
	if ItemDB.whole_number(kit.get("gold", 0), 0):
		add_gold(int(kit.get("gold", 0)))
	changed.emit()

# ---------------------------------------------------------------- 存档
## 存档里的那一段(SaveDB 的格式): 金币、物品栏的每一页、身上的装备、快捷栏、回购列表。
## 物品只记道具的 id 和个数(装备没有随机的部分), 空格是 null
func to_save() -> Dictionary:
	var pages := {}
	for tab in bag:
		var stacks: Array = []
		for s: ItemStack in bag[tab]:
			stacks.append(null if s == null else {"id": s.def.id, "count": s.count})
		pages[tab] = stacks
	var worn := {}
	for slot in equipped:
		var s: ItemStack = equipped[slot]
		worn[slot] = {"id": s.def.id, "count": s.count}
	var bar: Array = []
	for s in quick:
		bar.append(null if s == null else {"id": s.def.id, "count": s.count})
	return {"gold": gold, "bag": pages, "equipped": worn, "quick": bar, "buyback": buyback.duplicate(true)}

## 把存档里的那一段套上来(SaveDB 已经校验过: 道具都在, 放的页 / 部位 / 类型都对)。什么都不发:
## 开局套完了由 Player 统一刷新能力
func apply_save(data: Dictionary) -> void:
	gold = int(data.get("gold", 0))
	for tab in bag:
		var row: Array[ItemStack] = bag[tab]
		var saved: Array = data.get("bag", {}).get(tab, [])
		for i in row.size():
			row[i] = _restored(saved[i]) if i < saved.size() else null
	equipped.clear()
	for slot in data.get("equipped", {}):
		equipped[slot] = _restored(data["equipped"][slot])
	var bar: Array = data.get("quick", [])
	for i in quick.size():
		quick[i] = _restored(bar[i]) if i < bar.size() else null
	buyback = (data.get("buyback", {}) as Dictionary).duplicate(true)
	_cooldowns.clear()

static func _restored(stack) -> ItemStack:
	return null if stack == null else ItemStack.new(ItemDB.item(str(stack["id"])), int(stack.get("count", 1)))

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

## 物品栏(这种道具所在的那一页)还能再放几个这种道具: 没堆满的同种物品的余量 + 空格 x 堆叠上限
func room_for(def: ItemDef) -> int:
	var n := 0
	for s: ItemStack in bag[ItemDB.tab_of(def)]:
		if s == null:
			n += def.max_stack
		elif def.stacks_with(s.def):
			n += def.max_stack - s.count
	return n

## 从商店 shop_id 买第 index 件货 count 个(单价 x count 金币)。钱不够(NO_GOLD)/ 物品栏放不下这么多(NO_ROOM)时什么都不改;
## 没有这件货 NO_SUCH_THING
func buy(shop_id: String, index: int, count := 1) -> Trade:
	var shop := ShopDB.shop(shop_id)
	if shop == null or index < 0 or index >= shop.goods.size() or count <= 0:
		return Trade.NO_SUCH_THING
	return _take_in(shop.item(index), count, int(shop.goods[index]["price"]) * count)

## 把商店 shop_id 的回购列表里第 index 条买回来(整条, 按卖出去时的价钱)。钱不够 / 放不下时什么都不改; 没有这一条 NO_SUCH_THING
func buy_back(shop_id: String, index: int) -> Trade:
	var entry := _bought_back(shop_id, index)
	if entry.is_empty():
		return Trade.NO_SUCH_THING
	var def := ItemDB.item(str(entry["id"]))
	if def == null:
		return Trade.NO_SUCH_THING
	# 先把这一条从列表里拿掉再成交: 成交途中(进货、扣钱)界面会跟着信号重画, 那时候列表得已经是成交之后的; 没成交再放回去
	var list: Array = buyback.get(shop_id, [])
	list.remove_at(index)
	var result := _take_in(def, int(entry["count"]), int(entry["total"]))
	if result != Trade.OK:
		list.insert(index, entry)
	return result

## 买东西的共同部分: 钱够、物品栏放得下才成交(扣钱、进货)
func _take_in(def: ItemDef, count: int, total: int) -> Trade:
	if gold < total:
		return Trade.NO_GOLD
	if room_for(def) < count:
		return Trade.NO_ROOM
	add(def, count)
	spend_gold(total)
	return Trade.OK

## 回购列表里的第 index 条: {"id", "count", "total"}; 没有返回空字典
func _bought_back(shop_id: String, index: int) -> Dictionary:
	var list: Array = buyback.get(shop_id, [])
	return list[index] if index >= 0 and index < list.size() and list[index] is Dictionary else {}

## 把 ref 这一格里的东西整堆卖给商店 shop_id, 得 定价 x sell_ratio x 个数(见 ShopDB.sell_price), 记进这家商店的回购列表。
## 只收物品栏 / 快捷栏里的(穿在身上的先脱下来)和商店收的(定价不是 0): 别的什么都不改, 返回 CANNOT_SELL
func sell(shop_id: String, ref: Ref) -> Trade:
	if ShopDB.shop(shop_id) == null:
		return Trade.NO_SUCH_THING
	var stack := stack_at(ref)
	if stack == null or ref.container == Ref.EQUIP:
		return Trade.CANNOT_SELL
	var total := ShopDB.sell_price(stack.def) * stack.count
	if total <= 0:
		return Trade.CANNOT_SELL
	# 先记进回购列表再成交(理由同 buy_back): 东西离开格子、金币到账的时候界面跟着信号重画, 列表得已经记上这一条
	var entry := {"id": stack.def.id, "count": stack.count, "total": total}
	var list: Array = buyback.get(shop_id, [])
	list.push_front(entry)
	while list.size() > ShopDB.buyback_max():
		list.pop_back()
	buyback[shop_id] = list
	take(ref)
	add_gold(total)
	return Trade.OK

## 商店 shop_id 的回购列表(最后卖的在前): [{"id", "count", "total"}]。没卖过是空的
func buyback_of(shop_id: String) -> Array:
	return buyback.get(shop_id, [])

# ---------------------------------------------------------------- 冷却
## 这个道具还要等多久才能再用(秒)。冷却按道具记: 同一种药水, 物品栏里的和快捷栏里的共用一个冷却
func cooldown_left(id: String) -> float:
	return maxf(0.0, float(_cooldowns.get(id, 0.0)) - _now())

func start_cooldown(def: ItemDef) -> void:
	_cooldowns[def.id] = _now() + def.cooldown

## 游戏时间(秒): 按物理帧数算, 无头运行和固定帧率下结果也一样
func _now() -> float:
	return Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)

# ---------------------------------------------------------------- 合计 / 整理
## 身上装备的属性合计: 键 -> 数值(没有加成的键不在里面)
func stat_totals() -> Dictionary:
	var totals := {}
	for s: ItemStack in equipped.values():
		for k in s.def.stats:
			totals[k] = totals.get(k, 0.0) + float(s.def.stats[k])
	return totals

## 整理这一页: 同种物品的堆并到一起, 然后按稀有度从高到低、再按名字, 从左上角排下去
func sort_tab(tab: String) -> void:
	if not bag.has(tab):
		return
	var row: Array[ItemStack] = bag[tab]
	var totals := {}
	for s in row:
		if s != null:
			totals[s.def.id] = int(totals.get(s.def.id, 0)) + s.count
	var defs: Array[ItemDef] = []
	for id in totals:
		defs.append(ItemDB.item(id))
	defs.sort_custom(_sort_order)
	var i := 0
	for def in defs:
		var left: int = totals[def.id]
		while left > 0:
			var n := mini(left, def.max_stack)
			row[i] = ItemStack.new(def, n)
			i += 1
			left -= n
	while i < row.size():
		row[i] = null
		i += 1
	changed.emit()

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
