class_name ItemStack
extends RefCounted
## 物品栏里的一格物品: 一个定义 + 数量, 装备还带着这一件自己的数据(基础品质 / 强化等级 / 耐久 / 红字 / 词条 / 刻印 / 镶孔 / 史诗印记数值)。
## 战斗方案只引用装备的 uid。首次存入方案才分配，换装、强化、卖出回购、读档都保留同一标识。
## 装备的数量永远是 1(一件一格, 实例数据才有地方放), 可堆叠物品按 64 位整数记数。
## 新建的一格用原值，没强化、满耐久、没有红字、没有随机词条。掷品质 / 强化 / 磨损 / 打红字 / 掷词条改的是这一格
## (规则在 Inventory / DropDB), 它离开物品栏(扔在地上、卖进回购列表)再回来数据还在; 存档里不是默认值的才写出来(见 to_save / from_save)

const MAX_COUNT := 9223372036854775807
const SAFE_COUNT := 9007199254740991
const QUALITY_MIN := 90
const QUALITY_MAX := 110
const QUALITY_STATS := ["atk", "matk", "def", "mdef", "hp", "mp", "str", "int", "vit", "spi"]

var def: ItemDef
var count := 1
var uid := ""
## 单件收藏防止整件被消耗。换装、仓库移动和安全加工保留标记，与随机词条锁分开。
var favorite := false
## 同一件的基础属性共用一个品质值。0 表示没掷过，旧装备保留原值，100 则是掷到了原值。
var quality := 0
## 白装的空孔用空串占位。史诗印记由装备定义决定，只存这件的数值。
var sockets: Array[String] = []
## 封孔只收起末尾空孔。容量大于当前孔数才有意义，未封孔时为 0。
var socket_capacity := 0
var epic_roll := 0
var legacy_roll := false
## 强化等级(只有装备有意义; 见 GearDB)
var plus := 0
## 还剩多少耐久(小数, 显示的时候向上取整)。不会磨损的装备(ItemDef.durability 是 0)是 0
var durability := 0.0
## 红字(任务 84, 增幅书打的): 四维的哪一种(ItemDB.AMPLIFY_KINDS 里的一个: str / int / vit / spi); "" = 没有红字。
## 打了红字的装备, 它的强化等级就是增幅等级: 再强化走增幅的表, 加成多一样红字(见 amplified / amplify_stats)
var amplify := ""
## 随机词条(任务 85, DNF 的魔法封印): 每条 {"id": 词条池里的 id(GearDB), "value": 数值, "locked": 变换的时候换不换}。怪物随机装备和定向战利品带词条(DropDB.roll_gear / roll_hunt);
## 穿着(没磨损)的时候属性算进去(见 affix_stats / Inventory.stat_totals), 变换在 Inventory.reroll_affixes
var affixes: Array[Dictionary] = []
## 改刻只存来源装备 id。空串表示本件自带的效果或条件，不能把外来的数据当成可执行规则。
var imprint_effect := ""
var imprint_trigger := ""

func is_imprinted() -> bool:
	return not imprint_effect.is_empty() or not imprint_trigger.is_empty()


func _init(p_def: ItemDef, p_count := 1) -> void:
	def = p_def
	if WhiteSockets.accepts(def):
		sockets = ["", "", ""]
	count = p_count
	durability = float(def.durability) if def != null else 0.0

## 收起的孔不参与材料和符文之语判定。无效的额外容量不能扩孔。
static func valid_capacity(visible: int, value: Variant) -> bool:
	return ItemDB.whole_number(value, visible + 1) and value <= 5

func max_sockets() -> int:
	if not WhiteSockets.can_open(self):
		return 0
	return socket_capacity if valid_capacity(sockets.size(), socket_capacity) else sockets.size()

## 独立的随机字节，不推进战斗和掉落使用的随机序列。
func ensure_uid() -> String:
	if uid.is_empty() and def != null and def.type == ItemDef.Type.EQUIPMENT:
		uid = Crypto.new().generate_random_bytes(12).hex_encode()
	return uid

static func valid_uid(value: Variant) -> bool:
	if not value is String or value.length() != 24:
		return false
	for digit: String in value:
		if not "0123456789abcdef".contains(digit):
			return false
	return true

## 从这一格里分出 n 个单独的一格, 带上这一件的数据; 调用的人负责把原格子的数量减掉
func split(n: int) -> ItemStack:
	var s := ItemStack.new(def, n)
	s.uid = uid
	s.favorite = favorite
	s.quality = quality
	s.sockets = sockets.duplicate()
	s.socket_capacity = socket_capacity
	s.epic_roll = epic_roll
	s.legacy_roll = legacy_roll
	s.plus = plus
	s.durability = durability
	s.amplify = amplify
	s.affixes = affixes.duplicate(true)
	s.imprint_effect = imprint_effect
	s.imprint_trigger = imprint_trigger
	return s

## 这一件会不会磨损(配置了耐久)
func wears() -> bool:
	return def != null and def.durability > 0

## 磨损了: 耐久到了 0。属性、强化的加成、套装的件数都不再算它(见 Inventory.stat_totals); 修好就回来
func is_broken() -> bool:
	return wears() and durability <= 0.0

## 显示的耐久(向上取整): 23.0 是 23, 22.8 也是 23。磨损的时候已经对齐到千分之一了(Inventory.wear), 浮点误差不会到这里
func durability_shown() -> int:
	return ceili(durability) if wears() else 0

## 掉了几点耐久 = 上限 - 显示的耐久(23.8 和 23 算一样): 修理按它收钱
func durability_lost() -> int:
	return int(def.durability) - durability_shown() if wears() else 0

## 名字前面的强化等级: "+3 "; 没强化是空串(名字拼在它后面: 物品栏的格子 / 地上的物品 / 货单 / 提示框)
func prefix() -> String:
	return "+%d " % plus if plus > 0 else ""

## 有没有红字(任务 84): 有的话这一件是增幅的
func amplified() -> bool:
	return amplify != ""

## 只浮动基础正整数。百分比、抗性、攻击属性和改变招式的机制数值原样保留。
static func variable_stat(item: ItemDef, key: String) -> bool:
	return GearDB.variable(item) and key in QUALITY_STATS and ItemDB.whole_number(item.stats.get(key), 1)

static func can_roll_quality(item: ItemDef) -> bool:
	if item != null:
		for key: String in item.stats:
			if variable_stat(item, key):
				return true
	return false

static func valid_quality(item: ItemDef, value: Variant) -> bool:
	return ItemDB.whole_number(value, QUALITY_MIN) and value <= QUALITY_MAX and can_roll_quality(item)

## 没有可浮动属性就不消耗随机数。只在装备生成时调用，背包转移与读档均沿用原品质。
func roll_quality(rng: RandomNumberGenerator = null) -> void:
	if can_roll_quality(def):
		quality = rng.randi_range(QUALITY_MIN, QUALITY_MAX) if rng != null else randi_range(QUALITY_MIN, QUALITY_MAX)

## 按品质百分比四舍五入。个位数的浮动幅度按 10 点计算，保证上下限有差别，最低为 1。
static func _scaled(base: int, grade: int) -> int:
	return maxi(1, roundi(base + maxi(10, base) * (grade - 100) / 100.0))

static func base_range(item: ItemDef, key: String) -> Vector2i:
	var base := roundi(item.stats.get(key, 0)) if item != null else 0
	if not variable_stat(item, key):
		return Vector2i(base, base)
	return Vector2i(_scaled(base, QUALITY_MIN), _scaled(base, QUALITY_MAX))

## 只计算原件的基础属性。强化、增幅和随机词条在 Inventory 中另外累加。
func base_stats() -> Dictionary:
	if def == null:
		return {}
	var stats := def.stats.duplicate()
	if quality >= QUALITY_MIN and quality <= QUALITY_MAX:
		for key: String in stats:
			if variable_stat(def, key):
				stats[key] = _scaled(int(stats[key]), quality)
	return stats

## 强化的属性加成(键 -> 数值; 增幅的装备也带着这一份——"增幅时, 保留装备强化时增加的属性"); 没强化是空的
func enhance_stats() -> Dictionary:
	return GearDB.enhance_stats(def.slot, plus) if def != null and plus > 0 else {}

## 红字的加成(任务 84): {它那一种四维: 数值}, 按增幅等级涨(GearDB.amplify_stats); 没有红字 / 还没增幅 / 这一种表里没写的是空的
func amplify_stats() -> Dictionary:
	return GearDB.amplify_stats(def.slot, plus, amplify) if def != null and amplified() else {}

## 随机词条的属性加成(任务 85): 键 -> 数值(每条 {id, value, locked} 的属性和数值); 没有词条的是空的
func affix_stats() -> Dictionary:
	var out := {}
	for line in affixes:
		var e := GearDB.affix_entry(str(line.get("id", "")))
		if not e.is_empty():
			var key := str(e["stat"])
			out[key] = float(out.get(key, 0.0)) + float(line.get("value", 0))
	return out

## 锁着几条词条(变换的时候换不换, 见 GearDB.reroll_affixes)
func locked_affixes() -> int:
	var n := 0
	for line in affixes:
		if bool(line.get("locked", false)):
			n += 1
	return n

## JSON 数字读回来是浮点数。超出安全区间的数量使用十进制字符串无损传递。
static func encode_count(n: int) -> Variant:
	if n > SAFE_COUNT:
		return str(n)
	return n

## 返回 0 表示非法。先判位数和字面值再转换，防止超长数字变成满堆。
static func decode_count(raw: Variant) -> int:
	if raw is String:
		var value: String = raw
		if value.is_empty() or value.length() > 19 or value[0] not in "123456789" or not value.is_valid_int():
			return 0
		if value.length() == 19 and value > str(MAX_COUNT):
			return 0
		return value.to_int()
	if raw is float and raw > SAFE_COUNT:
		return 0
	return int(raw) if ItemDB.whole_number(raw, 1) else 0

## 存档 / 回购列表里的一格: {"id", "count"}, 强化过 / 磨损过 / 打了红字的再带上 "plus" / "durability" / "amplify";
## 掷过品质的多一项 "quality"。带随机词条的多一项 "affixes": [{"id", "value"}], 锁着的那一条再多 "locked": true
func to_save() -> Dictionary:
	var out := {"id": def.id, "count": encode_count(count)}
	if favorite and def.type == ItemDef.Type.EQUIPMENT:
		out["favorite"] = true
	if valid_quality(def, quality):
		out["quality"] = quality
	if not sockets.is_empty():
		out["sockets"] = sockets.duplicate()
		if max_sockets() > sockets.size():
			out["socket_capacity"] = socket_capacity
	if epic_roll > 0:
		out["epic_roll"] = epic_roll
	if legacy_roll:
		out["legacy_roll"] = true
	if not uid.is_empty():
		out["uid"] = uid
	if not imprint_effect.is_empty():
		out["imprint_effect"] = imprint_effect
	if not imprint_trigger.is_empty():
		out["imprint_trigger"] = imprint_trigger
	if plus > 0:
		out["plus"] = plus
	if durability_lost() > 0:
		out["durability"] = durability
	if amplified():
		out["amplify"] = amplify
	if not affixes.is_empty():
		var lines: Array = []
		for line in affixes:
			var saved := {"id": str(line["id"]), "value": int(line["value"])}
			if bool(line.get("locked", false)):
				saved["locked"] = true
			lines.append(saved)
		out["affixes"] = lines
	return out

## 从存档的一格拼回来(SaveDB 已经校验过): 不是默认值的才写出来, 没写的就是默认
static func from_save(data: Dictionary) -> ItemStack:
	var s := ItemStack.new(ItemDB.item(str(data.get("id", ""))), maxi(1, decode_count(data.get("count", 1))))
	if s.def != null and s.def.type == ItemDef.Type.EQUIPMENT:
		s.favorite = data.get("favorite") is bool and data.favorite
		if valid_uid(data.get("uid")):
			s.uid = data["uid"]
	if valid_quality(s.def, data.get("quality")):
		s.quality = int(data["quality"])
	s.epic_roll = int(data.get("epic_roll", 0))
	s.legacy_roll = bool(data.get("legacy_roll", false))
	if s.legacy_roll:
		s.sockets.clear()
	if data.get("sockets") is Array:
		s.sockets.assign(data["sockets"])
	s.plus = int(data.get("plus", 0))
	if s.wears() and data.has("durability"):
		s.durability = clampf(float(data["durability"]), 0.0, float(s.def.durability))
	s.amplify = str(data.get("amplify", ""))
	s.imprint_effect = str(data.get("imprint_effect", ""))
	s.imprint_trigger = str(data.get("imprint_trigger", ""))
	if data.get("affixes") is Array:
		# 只管形状: 不是对象的、没有 id 的不收(数值 / 能不能用 SaveDB 已经查过), 免得往带类型的数组里塞进别的东西报错
		for line in data["affixes"]:
			if line is Dictionary and line.get("id") is String and str(line["id"]) != "":
				var kept := {"id": str(line["id"]), "value": int(line.get("value", 0))}
				if line.get("locked") is bool and bool(line["locked"]):
					kept["locked"] = true
				s.affixes.append(kept)
	if data.get("sockets") is Array and valid_capacity(s.sockets.size(), data.get("socket_capacity")) and WhiteSockets.can_open(s):
		s.socket_capacity = int(data.socket_capacity)
	return s
