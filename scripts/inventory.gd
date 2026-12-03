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

signal changed
## 想把一件装备穿到部位上, 但人物的等级不够(什么都没变; 界面拿它提示)
signal equip_refused(def: ItemDef)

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
	changed.emit()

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
