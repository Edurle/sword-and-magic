class_name ItemDB
extends RefCounted
## 道具配置(data/items.json)的读取、校验和查询。只放数据, 不依赖场景节点。
##
## 配置文件的结构:
##   rarities  稀有度, 每档 {id, name, color}。颜色用在物品名 / 格子边框 / 提示框上; 排在前面的档位低
##   slots     装备的部位, 每个 {id, name}
##   tabs      物品栏的分页, 每页 {id, name}; id 和物品的类型一一对应(equipment / consumable / material)
##   items     道具, 每个一份字典:
##       {"id": "iron_sword", "name": "Iron Sword", "type": "equipment", "slot": "weapon", "level": 1, "rarity": "uncommon",
##        "icon": "res://assets/icons/iron_sword.png", "stats": {"atk": 22, "attack_speed": 5},
##        "desc": "...", "price": 120}
##     type: "equipment"(装备, 要有 slot / level 和 stats) / "consumable"(消耗品, 要有 effect, 可以有 cooldown) / "material"(材料)
##     level: 装备等级(装备必填, >= 1), 怪物掉的随机装备按它配怪物的等级(见 DropDB)
##     monster_drop: 可选, 默认 true; false 的怪物不会掉(比如称号)
##     max_stack 可选: 不填时装备 1、其它 999
##   starter   开局礼包: {"equipped": {部位 id: 物品 id}, "bag": [{"id": ..., "count": ...}], "quick": [{"id": ..., "count": ...}], "gold": 150}
##             gold 可选, 开局带多少金币(规则见 Inventory)
##
## 想加一个道具: 往 items 里加一份字典, 图标放进 assets/icons/。
## 配置里的 name / desc 写英文: 英文原文就是翻译键, 别的语言写在 data/i18n/items.csv(见 I18n), 显示的时候才翻译。
##   这里返回的文字分两种: display_name / rarity_name / slot_name 这些是配置里的原文(键), 界面显示时过 I18n.t;
##   describe_effect / stat_name / type_name 是拼好的显示文字, 已经按当前语言翻译过。
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

## 属性的键(装备配置里 stats 的键; 技能的被动 / 增益也用同一套)和显示方式: "int" 显示成 +12, "pct" 显示成 +12%。
## atk / matk / def / mdef / hp / mp 是直接的加成; str / int / vit / spi 是四维的加成(力量 / 智力 / 体力 / 精神),
## 再按配置里的公式换算成攻防和 HP MAX / MP MAX。算法见 Player._refresh_stats
## crit / mcrit 是暴击率的加成(物理 / 魔法分开), crit_dmg 加在暴击伤害的基数上(配置的 150%);
## hit 加在自己的命中率上, evasion 是回避率; cast_speed 是施放速度(跟 "speed": "cast" 的技能, 见 SkillDB)
## el_fire / el_ice / el_light / el_dark 是属性强化(火 / 冰 / 光 / 暗, DNF 的属强): 自己打出去的那一种属性的攻击按它放大;
## res_fire / res_ice / res_light / res_dark 是属性抗性: 挨的那一种属性的攻击按它减免(见 Entity.damage_taken);
## ailment_resist 是异常状态抗性(别人给自己上异常状态的几率、持续伤害每一跳的伤害按它减免, 见 AilmentDB.chance)
## hp_regen / mp_regen 是 HP / MP 恢复量的加成(%, 和 DNF 的 HP恢复量 +15% 一样): 每秒的自然回复按它放大(见 Player._refresh_stats)
const STAT_INFO := {
	"atk": {"name": "Physical Attack", "kind": "int"},
	"matk": {"name": "Magic Attack", "kind": "int"},
	"def": {"name": "Physical Defense", "kind": "int"},
	"mdef": {"name": "Magic Defense", "kind": "int"},
	"hp": {"name": "HP MAX", "kind": "int"},
	"mp": {"name": "MP MAX", "kind": "int"},
	"str": {"name": "Strength", "kind": "int"},
	"int": {"name": "Intelligence", "kind": "int"},
	"vit": {"name": "Vitality", "kind": "int"},
	"spi": {"name": "Spirit", "kind": "int"},
	"move_speed": {"name": "Move Speed", "kind": "pct"},
	"attack_speed": {"name": "Attack Speed", "kind": "pct"},
	"cast_speed": {"name": "Casting Speed", "kind": "pct"},
	"basic": {"name": "Basic Attack Damage", "kind": "pct"},
	"skill": {"name": "Skill Damage", "kind": "pct"},
	"crit": {"name": "Physical Critical Rate", "kind": "pct"},
	"mcrit": {"name": "Magic Critical Rate", "kind": "pct"},
	"crit_dmg": {"name": "Critical Damage", "kind": "pct"},
	"hit": {"name": "Hit Rate", "kind": "pct"},
	"evasion": {"name": "Evasion Rate", "kind": "pct"},
	"el_fire": {"name": "Fire Strengthening", "kind": "int"},
	"el_ice": {"name": "Ice Strengthening", "kind": "int"},
	"el_light": {"name": "Light Strengthening", "kind": "int"},
	"el_dark": {"name": "Dark Strengthening", "kind": "int"},
	"res_fire": {"name": "Fire Resistance", "kind": "int"},
	"res_ice": {"name": "Ice Resistance", "kind": "int"},
	"res_light": {"name": "Light Resistance", "kind": "int"},
	"res_dark": {"name": "Dark Resistance", "kind": "int"},
	"ailment_resist": {"name": "Status Ailment Resistance", "kind": "int"},
	"hp_regen": {"name": "HP Regen", "kind": "pct"},
	"mp_regen": {"name": "MP Regen", "kind": "pct"},
}
## 属性(DNF 的火 / 冰 / 光 / 暗)的 id, 顺序和 AttackDef.Element 一致(FIRE 是第 0 个):
## 配置里技能 / 怪物的招的 element、属性键 el_<id>(属强)/ res_<id>(属抗)、怪物表的 res 都用它
const ELEMENTS := ["fire", "ice", "light", "dark"]
## 属性的名字(英文原文, 翻译键; 和 ELEMENTS 一一对应): 技能提示框、人物属性窗口
const ELEMENT_NAMES := ["Fire", "Ice", "Light", "Dark"]
## 属性的颜色(和 ELEMENTS 一一对应): 技能提示框里属性那一行、人物属性窗口里属性的名字
const ELEMENT_COLORS := [Color("ff7a4a"), Color("6ad0ff"), Color("ffe066"), Color("c08cff")]
## 稀有度的档位(排在前面的低), 机制上用到的两个门槛(和 DNF 一样):
## 稀有及以上捡起来 / 丢弃时要提示, 史诗及以上的掉落物在地上有光柱
const RANK_RARE := 2
const RANK_EPIC := 4
## 物品类型(ItemDef.Type 的顺序): 配置里的写法 / 界面上的叫法 / 物品栏对应的页
const TYPE_IDS := ["equipment", "consumable", "material"]
const TYPE_NAMES := ["Equipment", "Consumable", "Material"]
const PATH := "res://data/items.json"
## 消耗品 / 材料不写 max_stack 时的堆叠上限
const DEFAULT_STACK := 999

static var _items: Dictionary = {}     ## id -> ItemDef
static var _rarities: Array = []       ## [{id, name, color: Color}], 档位从低到高
static var _slots: Array = []         ## [{id, name}]
static var _tabs: Array = []          ## [{id, name}]
static var _starter: Dictionary = {}
## 读取时发现的配置错误
static var errors: PackedStringArray = []
static var _loaded := false

## 第一次用到的时候读配置; 读过了就什么都不做
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		_fail("读不到配置文件 %s" % PATH)
		return
	var data = JSON.parse_string(f.get_as_text())
	if not (data is Dictionary):
		_fail("%s 不是一个 JSON 对象" % PATH)
		return
	_parse(data)
	for e in errors:
		push_warning("ItemDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_items.clear()
	_rarities.clear()
	_slots.clear()
	_tabs.clear()
	_starter = {}
	errors = PackedStringArray()
	_loaded = false

## data[key] 必须是一个数组, 否则记一条错误并返回空数组
static func _list(data: Dictionary, key: String) -> Array:
	var v = data.get(key)
	if not (v is Array):
		_fail("缺少 %s(应该是一个数组)" % key)
		return []
	return v

## 数组里的每一项是不是 {id, name}: 合格的转成 {"id", "name"} 两个键的字典, 不合格返回 null
static func _id_name(v, key: String) -> Variant:
	if not (v is Dictionary) or str(v.get("id", "")) == "" or str(v.get("name", "")) == "":
		_fail("%s 里的一项要有 id 和 name: %s" % [key, str(v)])
		return null
	return {"id": str(v["id"]), "name": str(v["name"])}

## v 是不是 >= min_value 的整数(JSON 里的数字读进来都是 float, 所以 int / float 都算; 布尔不算)。
## 配置校验用, DropDB 也用它
static func whole_number(v, min_value: int) -> bool:
	if v is bool or not (v is int or v is float) or not is_finite(float(v)):
		return false
	return float(v) == floorf(float(v)) and int(v) >= min_value

static func _parse(data: Dictionary) -> void:
	var slot_ids := {}
	for v in _list(data, "slots"):
		var s = _id_name(v, "slots")
		if s == null:
			continue
		if slot_ids.has(s["id"]):
			_fail("slots 里的 id '%s' 重复了" % s["id"])
		slot_ids[s["id"]] = s["name"]
		_slots.append(s)

	var rarity_ids := {}
	for v in _list(data, "rarities"):
		var r = _id_name(v, "rarities")
		if r == null:
			continue
		var hex := str(v.get("color", ""))
		if not Color.html_is_valid(hex):
			_fail("稀有度 %s 的 color 不是 #rrggbb: '%s'" % [r["id"], hex])
			hex = "#ffffff"
		r["color"] = Color(hex)
		if rarity_ids.has(r["id"]):
			_fail("rarities 里的 id '%s' 重复了" % r["id"])
		rarity_ids[r["id"]] = true
		_rarities.append(r)

	for v in _list(data, "tabs"):
		var t = _id_name(v, "tabs")
		if t == null:
			continue
		if not TYPE_IDS.has(t["id"]):
			_fail("tabs 里的 id 只能是 %s: '%s'" % [str(TYPE_IDS), t["id"]])
		_tabs.append(t)
	for type_id in TYPE_IDS:
		var found := false
		for t in _tabs:
			found = found or t["id"] == type_id
		if not found:
			_fail("tabs 里缺了 '%s' 这一页" % type_id)

	for v in _list(data, "items"):
		if v is Dictionary:
			_parse_item(v)
		else:
			_fail("items 里的一项不是一个对象: %s" % str(v))

	var st = data.get("starter", {})
	if not (st is Dictionary):
		_fail("starter 不是一个对象")
		return
	_starter = st
	var equipped = st.get("equipped", {})
	if equipped is Dictionary:
		for slot in equipped:
			var def := _find_item(str(equipped[slot]))
			if not slot_ids.has(slot) or def == null or def.type != ItemDef.Type.EQUIPMENT or def.slot != slot:
				_fail("开局礼包: '%s' 这个部位不能穿 '%s'" % [str(slot), str(equipped[slot])])
			elif def.level > 1:
				# 开局是 1 级, 穿戴等级要求见 Inventory.transfer
				_fail("开局礼包: 穿在身上的 '%s' 是 %d 级的装备, 1 级的人物穿不上(只能是 1 级的)" % [def.id, def.level])
	else:
		_fail("starter.equipped 不是一个对象")
	_check_starter_list(st.get("bag", []), "bag", false)
	_check_starter_list(st.get("quick", []), "quick", true)
	if st.has("gold") and not whole_number(st["gold"], 0):
		_fail("开局礼包: gold 要是一个 >= 0 的整数(开局带多少金币): '%s'" % str(st["gold"]))

## 开局礼包的 bag / quick 是不是 [{id, count}]; quick_only = true 时里面只能放消耗品(快捷栏只收消耗品)
static func _check_starter_list(v, key: String, quick_only: bool) -> void:
	if not (v is Array):
		_fail("starter.%s 不是一个数组" % key)
		return
	for e in v:
		if not (e is Dictionary) or _find_item(str(e.get("id", ""))) == null or int(e.get("count", 1)) <= 0:
			_fail("开局礼包: %s 里的一项要是 {id, count}, 并且是存在的道具: %s" % [key, str(e)])
			continue
		var def := _find_item(str(e["id"]))
		if quick_only and def.type != ItemDef.Type.CONSUMABLE:
			_fail("开局礼包: 快捷栏只能放消耗品: '%s'" % def.id)

static func _parse_item(raw: Dictionary) -> void:
	var def := ItemDef.new()
	def.id = str(raw.get("id", ""))
	def.display_name = str(raw.get("name", ""))
	def.rarity = str(raw.get("rarity", ""))
	def.icon = str(raw.get("icon", ""))
	def.desc = str(raw.get("desc", ""))
	def.price = int(raw.get("price", 0))
	def.cooldown = float(raw.get("cooldown", 0.0))
	var where := "道具 '%s'" % (def.id if def.id != "" else str(raw))
	if def.id == "" or def.display_name == "":
		_fail("%s: 要有 id 和 name" % where)
		return
	if _items.has(def.id):
		_fail("%s: id 重复了" % where)
		return
	if _find_rarity(def.rarity) < 0:
		_fail("%s: 没有稀有度 '%s'" % [where, def.rarity])
	if def.icon == "" or not ResourceLoader.exists(def.icon):
		_fail("%s: 图标不存在: '%s'" % [where, def.icon])
	var type_index := TYPE_IDS.find(str(raw.get("type", "")))
	if type_index < 0:
		_fail("%s: type 只能是 %s" % [where, str(TYPE_IDS)])
		return
	def.type = type_index as ItemDef.Type
	match def.type:
		ItemDef.Type.EQUIPMENT:
			def.slot = str(raw.get("slot", ""))
			if _find_slot(def.slot).is_empty():
				_fail("%s: 装备的 slot 要是 slots 里的一个: '%s'" % [where, def.slot])
			if whole_number(raw.get("level"), 1):
				def.level = int(raw["level"])
			else:
				_fail("%s: 装备要有 level(等级, 至少是 1): '%s'" % [where, str(raw.get("level"))])
				def.level = 1
			if raw.get("monster_drop", true) is bool:
				def.monster_drop = raw.get("monster_drop", true)
			else:
				_fail("%s: monster_drop 只能是 true / false: '%s'" % [where, str(raw.get("monster_drop"))])
			var stats = raw.get("stats", {})
			if not (stats is Dictionary):
				_fail("%s: stats 不是一个对象" % where)
			else:
				for k in stats:
					if STAT_INFO.has(k):
						def.stats[k] = float(stats[k])
					else:
						_fail("%s: 不认识的属性 '%s'(可以用的是 %s)" % [where, str(k), str(STAT_INFO.keys())])
		ItemDef.Type.CONSUMABLE:
			var effect = raw.get("effect", {})
			if not (effect is Dictionary) or effect.is_empty():
				_fail("%s: 消耗品要有效果 effect" % where)
			else:
				for k in effect:
					if (k == "hp" or k == "hp_pct") and float(effect[k]) > 0.0:
						def.effect[k] = float(effect[k])
					else:
						_fail("%s: 效果只能是 hp / hp_pct, 并且要大于 0: '%s'" % [where, str(k)])
			if def.cooldown < 0.0:
				_fail("%s: cooldown 不能是负数" % where)
				def.cooldown = 0.0
	var max_stack: int = int(raw.get("max_stack", 1 if def.type == ItemDef.Type.EQUIPMENT else DEFAULT_STACK))
	def.max_stack = max_stack
	if def.max_stack < 1:
		_fail("%s: max_stack 至少是 1" % where)
		def.max_stack = 1
	_items[def.id] = def

# ---------------------------------------------------------------- 查询
## 下划线开头的几个只查已经读进来的数据, 不去读文件: 解析配置的过程中(ensure_loaded 里)也能用

static func _find_item(id: String) -> ItemDef:
	return _items.get(id)

static func _find_rarity(id: String) -> int:
	for i in _rarities.size():
		if _rarities[i]["id"] == id:
			return i
	return -1

## 部位 {id, name}; 没有返回空字典
static func _find_slot(id: String) -> Dictionary:
	for s in _slots:
		if s["id"] == id:
			return s
	return {}

static func item(id: String) -> ItemDef:
	ensure_loaded()
	return _items.get(id)

static func has(id: String) -> bool:
	ensure_loaded()
	return _items.has(id)

## 全部道具的 id
static func ids() -> Array:
	ensure_loaded()
	return _items.keys()

## 全部稀有度, 档位从低到高: [{id, name, color: Color}]
static func rarities() -> Array:
	ensure_loaded()
	return _rarities

## 稀有度的档位(0 最低); 没有这个稀有度时返回 0
static func rarity_rank(id: String) -> int:
	ensure_loaded()
	for i in _rarities.size():
		if _rarities[i]["id"] == id:
			return i
	return 0

static func has_rarity(id: String) -> bool:
	ensure_loaded()
	return _find_rarity(id) >= 0

static func rarity_color(id: String) -> Color:
	ensure_loaded()
	for r in _rarities:
		if r["id"] == id:
			return r["color"]
	return Color.WHITE

static func rarity_name(id: String) -> String:
	ensure_loaded()
	for r in _rarities:
		if r["id"] == id:
			return r["name"]
	return id

## 全部部位, 顺序和配置一致: [{id, name}]
static func slots() -> Array:
	ensure_loaded()
	return _slots

static func has_slot(id: String) -> bool:
	ensure_loaded()
	return not _find_slot(id).is_empty()

## 部位的显示名; 没有这个部位时返回空串
static func slot_name(id: String) -> String:
	ensure_loaded()
	return _find_slot(id).get("name", "")

## 全部物品栏分页: [{id, name}]
static func tabs() -> Array:
	ensure_loaded()
	return _tabs

## 这个道具在物品栏的哪一页
static func tab_of(def: ItemDef) -> String:
	return TYPE_IDS[def.type]

## 开局礼包: {"equipped": {...}, "bag": [...], "quick": [...]}
static func starter() -> Dictionary:
	ensure_loaded()
	return _starter

## 一条属性加成的显示文字: +12 / +5%
## 属性的显示名(已翻译): 道具的提示框、技能的提示框、人物属性窗口都用它
static func stat_name(key: String) -> String:
	ensure_loaded()
	return I18n.t(STAT_INFO[key]["name"])

## 属性 id(ELEMENTS 里的一个)是第几种(0 ~ 3); 不认识的是 -1
static func element_index(id: String) -> int:
	return ELEMENTS.find(id)

## 第 e 种属性(0 ~ 3)的名字, 已翻译
static func element_name(e: int) -> String:
	return I18n.t(ELEMENT_NAMES[e])

## 第 e 种属性(0 ~ 3)的属强 / 属抗在 stats(属性的键 -> 数值)里一共多少点
static func element_stat(stats: Dictionary, e: int, resist := false) -> float:
	return float(stats.get(("res_" if resist else "el_") + str(ELEMENTS[e]), 0.0))

## 道具类型的显示名(已翻译): 装备 / 消耗品 / 材料
static func type_name(def: ItemDef) -> String:
	ensure_loaded()
	return I18n.t(TYPE_NAMES[def.type])

static func format_stat(key: String, value: float) -> String:
	var info: Dictionary = STAT_INFO[key]
	if info["kind"] == "int":
		return "%+d" % roundi(value)
	return "%+d%%" % roundi(value)

## 消耗品效果的显示文字(已翻译): "Restores 30% of HP MAX"
static func describe_effect(effect: Dictionary) -> String:
	var parts: PackedStringArray = []
	if effect.has("hp"):
		parts.append(I18n.f("Restores %d HP", [roundi(effect["hp"])]))
	if effect.has("hp_pct"):
		parts.append(I18n.f("Restores %d%% of HP MAX", [roundi(effect["hp_pct"])]))
	return " · ".join(parts)
