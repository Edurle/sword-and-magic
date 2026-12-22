class_name EventDB
extends RefCounted
## 奇遇事件表(data/events.json)的读取、校验、查询和生成。只放数据, 不依赖场景节点。
##
## 奇遇房(和 DNF 的歇脚点 / 藏宝地这类特殊房间一样, RoomDef.Kind.EVENT)里放的东西是一件事件: 地牢的配置说允许哪些、各占多大份
## (data/world.json 里地牢的 events, 见 WorldDB), 一个奇遇房第一次建的时候按权重抽一件摆在房间正中(GameData.DungeonDef.roll_event_room,
## Room._place_event)。它不是怪: 不计入清房, 门不上锁。行为只有四种(EventDef.Kind), 名字 / 掉什么 / 卖什么 / 花多少都是表里的数据:
##   chest     宝箱: 就是一种可破坏物(data/breakables.json), 打碎了 = 开了, 掉的东西按它的掉落表(节点 EventChest)
##   merchant  商人: 人物走到旁边按 X 开一家商店(data/shops.json), 同城镇的店员(见 Game.open_shop)
##   heal      治疗: 按 X 回一部分 HP / MP, 可以收金币, 一趟里能用几次
##   gamble    赌一把: 按 X 花金币按权重抽一个结果(掉落表里的东西 / 受伤 / 什么都没有)
## 规则在 RoomEvent(商人 / 治疗 / 赌一把)和 EventChest(宝箱); 用没用过记在地牢里(Dungeon._event_states), 不进存档。
##
## 配置文件的结构:
##   events  每种事件一份, 每个:
##       {"id": "old_chest", "kind": "chest", "name": "Old Chest", "breakable": "old_chest"}
##       {"id": "rest_stop", "kind": "merchant", "name": "Rest Stop", "shop": "dungeon_supply"}
##       {"id": "healing_spring", "kind": "heal", "name": "Healing Spring", "hp": 100, "mp": 100, "price": 0, "uses": 1}
##       {"id": "lucky_pot", "kind": "gamble", "name": "Lucky Pot", "price": 50, "per_level": 5,
##        "outcomes": [{"weight": 4, "drop_table": "lucky_pot"}, {"weight": 3}, {"weight": 2, "damage_pct": 15}]}
##     id / kind   必填: id 不能重复; kind 是 chest / merchant / heal / gamble 里的一个(EventDef.KIND_NAMES)
##     name        可选: 名字(英文原文, 翻译键), 不写 / 写成空的 = id
##     blocking    可选: 商人 / 治疗 / 赌一把的那个东西挡不挡路(不写不挡); 宝箱看可破坏物自己的 blocking
##     sound       可选(任务 44): 用了一次放的音效(一段 sound, 写法见 AudioDB); 不写 = audio.json 里 event 那一段。宝箱 / 商人的不放
##     chest:      breakable   必填, 可破坏物表里的 id
##     merchant:   shop        必填, 商店的 id(shops.json)
##     heal:       hp / mp     可选: 回最大 HP / MP 的百分之几(0 ~ 100 的数), 不写 100
##                 price       可选: 用一次花多少金币(>= 0 的整数), 不写 0
##                 uses        可选: 一趟里能用几次(>= 0 的整数), 不写 1; 0 = 不限
##     gamble:     price / per_level   可选: 1 级的地牢里花多少金币 / 地牢每比 1 级高一级多花多少(>= 0 的整数), 不写 0
##                 uses        可选: 一趟里能用几次(>= 0 的整数), 不写 0(不限)
##                 outcomes    必填, 至少留得下一条, 用的时候按权重抽一条; 每一条:
##                      weight       可选: 权重(> 0 的数), 不写 1
##                      drop_table   掉落表的 id(data/drops.json): 抽中时表里的东西和金币撒在地上(吃地牢难度的倍率)
##                      damage_pct   掉最大 HP 的百分之几(0 ~ 100 的数), 至少留 1 点。和 drop_table 只能写一个, 都不写 = 什么都没有
##     一种事件里只能写自己这一种用的键(商人的事件里写 hp 之类会当成不认识的字段报错)
##     写坏了: 没有 id / id 重复 / kind 不认识 / 宝箱没指到可破坏物 / 商人没指到商店 / 赌一把一条结果都剩不下 -> 这一种不要了;
##             别的字段写坏了换成能用的值; 结果里写坏的那一条不收
##
## 想加一种事件: 往 events 里加一份, 再在地牢的配置里允许它(data/world.json 的 events)。
## 想加一种新的 kind: EventDef.Kind / KIND_NAMES 加一项, 这里的校验(_keys_for / _parse_event)、节点(RoomEvent 或者一种新的)和
## Game._on_interact_requested 各加一支。
## name 写英文: 英文原文就是翻译键, 别的语言写在 data/i18n/events.csv(见 I18n), 显示的时候才翻译。
## 生成事件在房间里的那个东西用 spawn(id, state): 不要直接实例化。
## state 是这个事件的状态(一趟里还剩几次 / 宝箱还剩几下、开没开): 和 Dungeon._event_states 里的是同一个字典, 生成出来的东西直接改它;
## 先前记下的在这时候套回去(宝箱剩几下)
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

const PATH := "res://data/events.json"
## 每一种事件都能写的键
const COMMON_KEYS := ["id", "kind", "name", "blocking", "sound"]
## 赌一把的一条结果里能写的键
const OUTCOME_KEYS := ["weight", "drop_table", "damage_pct"]

## id -> EventDef, 按配置里的顺序
static var _defs: Dictionary = {}
## 读取时发现的配置错误
static var errors: PackedStringArray = PackedStringArray()
static var _loaded := false

## 第一次用到的时候读配置; 读过了就什么都不做
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	# 校验宝箱 / 商人 / 结果里的掉落表要用到那三份配置
	BreakableDB.ensure_loaded()
	ShopDB.ensure_loaded()
	DropDB.ensure_loaded()
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		_fail("读不到配置文件 %s" % PATH)
	else:
		var data = JSON.parse_string(f.get_as_text())
		if not (data is Dictionary):
			_fail("%s 不是一个 JSON 对象" % PATH)
		else:
			_parse(data)
	for e in errors:
		push_warning("EventDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_defs.clear()
	errors = PackedStringArray()
	_loaded = false

# ---------------------------------------------------------------- 校验用的小工具
static func _is_number(v) -> bool:
	return not (v is bool) and (v is int or v is float) and is_finite(float(v))

## 字典里有没有不认识的键(拼错字段名时不会被悄悄忽略)
static func _check_keys(raw: Dictionary, allowed: Array, where: String) -> void:
	for k in raw:
		if not allowed.has(k):
			_fail("%s 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(allowed)])

## raw[key] 是不是一个数组; 不是就记一条错误并返回空数组
static func _array(raw: Dictionary, key: String, where: String) -> Array:
	var v = raw.get(key, [])
	if not (v is Array):
		_fail("%s 的 %s 不是一个数组: '%s'" % [where, key, str(v)])
		return []
	return v

## v 是不是 >= min_value 的整数(JSON 里的数字读进来都是 float, 所以 int / float 都算; 布尔不算); 不是就记一条错误并返回 fallback
static func _whole(v, where: String, min_value: int, fallback: int) -> int:
	if ItemDB.whole_number(v, min_value):
		return int(v)
	_fail("%s 要是一个 >= %d 的整数: '%s', 先按 %d 算" % [where, min_value, str(v), fallback])
	return fallback

## v 是不是 0 ~ 100 的数(百分比); 不是就记一条错误并返回 fallback
static func _percent(v, where: String, fallback: float) -> float:
	if _is_number(v) and float(v) >= 0.0 and float(v) <= 100.0:
		return float(v)
	_fail("%s 要是 0 ~ 100 的数(百分之几): '%s', 先按 %s 算" % [where, str(v), str(fallback)])
	return fallback

## 一种事件在这一种 kind 之外还能写的键
static func _keys_for(kind: int) -> Array:
	match kind:
		EventDef.Kind.CHEST: return ["breakable"]
		EventDef.Kind.MERCHANT: return ["shop"]
		EventDef.Kind.HEAL: return ["hp", "mp", "price", "uses"]
	return ["price", "per_level", "uses", "outcomes"]

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	_check_keys(data, ["events"], "配置文件")
	_defs.clear()
	for v in _array(data, "events", "配置文件"):
		if not (v is Dictionary):
			_fail("events 里的一项不是一个对象: %s" % str(v))
			continue
		var d := _parse_event(v)
		if d != null:
			_defs[d.id] = d

## 一种事件。没有 id / id 重复 / kind 不认识 / 宝箱没指到可破坏物 / 商人没指到商店 / 赌一把一条结果都剩不下返回 null(这一种不要了);
## 别的字段写坏了换成能用的值
static func _parse_event(raw: Dictionary) -> EventDef:
	var id := str(raw.get("id", ""))
	if id == "":
		_fail("events 里的一项要有 id: %s" % str(raw))
		return null
	if _defs.has(id):
		_fail("事件 '%s': id 重复了, 这一种不要了" % id)
		return null
	var where := "事件 '%s'" % id
	var kind_name = raw.get("kind", "")
	var kind := EventDef.kind_of(kind_name) if kind_name is String else -1
	if kind < 0:
		_fail("%s 的 kind 只能是 %s 里的一个: '%s', 这一种不要了" % [where, str(EventDef.KIND_NAMES), str(kind_name)])
		return null
	_check_keys(raw, COMMON_KEYS + _keys_for(kind), where)
	var d := EventDef.new()
	d.id = id
	d.display_name = id
	d.kind = kind as EventDef.Kind
	d.uses = 1 if kind == EventDef.Kind.HEAL else 0   # 只有治疗一趟一次; 别的不记次数(赌一把每次都要花钱)
	if raw.has("name"):
		if raw["name"] is String and raw["name"] != "":
			d.display_name = raw["name"]
		else:
			_fail("%s 的 name 要是一段不为空的文字(名字, 英文原文): '%s', 先按 id 算" % [where, str(raw["name"])])
	var blocking = raw.get("blocking", false)
	if blocking is bool:
		d.blocking = blocking
	else:
		_fail("%s 的 blocking 要是 true(挡路)/ false(不挡路): '%s', 先按不挡路算" % [where, str(blocking)])
	if raw.has("sound"):
		d.sound = AudioDB.parse_sound(raw["sound"], "%s 的 sound" % where, _fail)
	match kind:
		EventDef.Kind.CHEST:
			d.breakable = str(raw.get("breakable", ""))
			if not BreakableDB.has(d.breakable):
				_fail("%s: 可破坏物表里没有 '%s'(breakable 要是 data/breakables.json 里的 id), 这一种不要了" % [where, d.breakable])
				return null
		EventDef.Kind.MERCHANT:
			d.shop = str(raw.get("shop", ""))
			if not ShopDB.has(d.shop):
				_fail("%s: 没有商店 '%s'(shop 要是 shops.json 里的 id), 这一种不要了" % [where, d.shop])
				return null
		EventDef.Kind.HEAL, EventDef.Kind.GAMBLE:
			d.price = _whole(raw.get("price", 0), "%s 的 price" % where, 0, 0)
			if raw.has("uses"):   # 不写 = 这一种的默认次数(治疗 1, 赌一把不限)
				d.uses = _whole(raw["uses"], "%s 的 uses" % where, 0, d.uses)
			if kind == EventDef.Kind.HEAL:
				d.hp = _percent(raw.get("hp", d.hp), "%s 的 hp" % where, d.hp)
				d.mp = _percent(raw.get("mp", d.mp), "%s 的 mp" % where, d.mp)
			else:
				d.per_level = _whole(raw.get("per_level", 0), "%s 的 per_level" % where, 0, 0)
				d.outcomes = _parse_outcomes(raw.get("outcomes", []), where)
				if d.outcomes.is_empty():
					_fail("%s: 没有一条能用的结果(outcomes 至少要留得下一条), 这一种不要了" % where)
					return null
	return d

## 赌一把的结果: [{weight, drop_table / damage_pct}] -> [{"weight": 权重, ...}]。写坏一条丢一条(不是一个对象 / 不认识的键 / 权重不是正数 /
## 掉落表和伤害写了两个 / 掉落表里没有这一张 / 伤害的百分比越界), 其余的照收; 每一条都带着 weight
static func _parse_outcomes(v, where: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not (v is Array):
		_fail("%s 的 outcomes 不是一个数组: '%s'" % [where, str(v)])
		return result
	for i in v.size():
		var e = v[i]
		if not (e is Dictionary):
			_fail("%s 的 outcomes[%d] 不是一个对象: %s" % [where, i, str(e)])
			continue
		var label := "%s 的 outcomes[%d]" % [where, i]
		_check_keys(e, OUTCOME_KEYS, label)
		var o := {"weight": 1.0}
		if e.has("weight"):
			var w = e["weight"]
			if _is_number(w) and float(w) > 0.0:
				o["weight"] = float(w)
			else:
				_fail("%s 的 weight 要是一个大于 0 的数(抽签的权重): '%s', 先按 1 算" % [label, str(w)])
		var has_drop: bool = e.has("drop_table")
		var has_damage: bool = e.has("damage_pct")
		if has_drop == has_damage:
			if has_drop:
				_fail("%s: drop_table 和 damage_pct 只能写一个, 这一条不收" % label)
				continue
			result.append(o)   # 两个都不写: 什么都没有
			continue
		if has_drop:
			var table := str(e["drop_table"])
			if not DropDB.has_table(table):
				_fail("%s: 没有掉落表 '%s'(drop_table 要是 data/drops.json 里的 id), 这一条不收" % [label, table])
				continue
			o["drop_table"] = table
		else:
			var pct = e["damage_pct"]
			if not (_is_number(pct) and float(pct) >= 0.0 and float(pct) <= 100.0):
				_fail("%s 的 damage_pct 要是 0 ~ 100 的数(掉最大 HP 的百分之几): '%s', 这一条不收" % [label, str(pct)])
				continue
			o["damage_pct"] = float(pct)
		result.append(o)
	return result

# ---------------------------------------------------------------- 查询
## 只查已经读进来的数据, 不去读文件
static func _find(id: String) -> EventDef:
	return _defs.get(id)

static func has(id: String) -> bool:
	ensure_loaded()
	return _defs.has(id)

## 按 id 找一种事件; 没有返回 null
static func event(id: String) -> EventDef:
	ensure_loaded()
	return _find(id)

## 全部事件的 id, 按配置里的顺序
static func ids() -> Array:
	ensure_loaded()
	return _defs.keys()

## 生成一个这种事件在房间里的那个东西: 宝箱是 EventChest(一种可破坏物), 别的是 RoomEvent。id 不在表里返回 null。
## state 是这个事件的状态(一趟里还剩几次 / 宝箱还剩几下、开没开): 和 Dungeon._event_states 里的是同一个字典, 生成出来的东西直接改它,
## 先前记下的(宝箱剩几下)在这里套回去。要在进场景树之前调用; 房间的等级 / 难度 / 场地(Room 设置)也在这之后、add_child 之前
static func spawn(id: String, state: Dictionary = {}) -> Node2D:
	ensure_loaded()
	var def := _find(id)
	if def == null:
		return null
	if def.kind == EventDef.Kind.CHEST:
		var chest := EventChest.new()
		chest.apply_def(BreakableDB.breakable(def.breakable))
		chest.state = state
		chest.left = int(state.get("left", chest.left))
		return chest
	var event := RoomEvent.new()
	event.apply_def(def, state)
	return event
