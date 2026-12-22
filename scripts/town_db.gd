class_name TownDB
extends RefCounted
## 城镇配置(data/towns.json)的读取、校验和查询: 城镇(一张地图: 几个街区)和每个街区里的出口、门、大方块、摆设。
## 只放数据, 不依赖场景节点。区域 / 地牢 / 难度在世界地图的配置里(见 WorldDB); 街区怎么生成、怎么切换见 Place / PlaceMap。
##
## 配置文件的结构:
##   towns  城镇, 每个:
##       {"id": "elmsford", "name": "Elmsford", "start": "market_square",
##        "palette": {"ground_a": "#7a776f", "sky_top": "#4f8fd0"},
##        "places": [{"id": "west_lane", "name": "West Lane", "cell": [-1, 0], "depth": 192, "exits": ["right"],
##                    "portals": ["grand_woods"], "blocks": [...], "props": [...]}]}
##     id / name   城镇的 id 和名字(不写 / 写成空的 = id)。排最前面的城镇是开局和回城的那个(start_town)
##     start       可选, 开局 / 回城时所在的街区的 id; 不写 = 第一个街区
##     bgm         可选, 城镇的背景音乐(一段 music, 写法见 AudioDB 的文件头); 不写 = audio.json 里 town 那一首。街区自己写了的用它自己的
##     portal      可选, 城镇里通向区域的门的画面(一段 visual, 写法见 Art 的文件头; 画面立在门洞的脚线上); 不写 = 程序画的拱门
##                 (区域自己在 world.json 里写的 portal 盖过它)
##     palette     可选, 整张地图的配色, 可以只写一部分(没写的用场地自己的默认颜色)。键(Place.PALETTE_KEYS):
##                 ground_a / ground_b 地面砖的两种颜色, sky_top / sky_horizon 天空, hills_far / hills_near 远山,
##                 front_top / front_bottom 地台前立面; 值是颜色(#rrggbb)
##     places      街区, 至少一块。一块场地正好一屏, 每个:
##       {"id": "west_lane", "name": "West Lane", "cell": [-1, 0], "depth": 192, "spawn": [640, 548],
##        "exits": ["right", {"dir": "up", "style": "door"}], "portals": ["grand_woods"],
##        "blocks": [{"rect": [790, 480, 100, 40], "height": 40, "top": "#4a4f60", "front": "#2c2f3a"}],
##        "props": [{"kind": "npc", "at": [720, 530], "npc": "blacksmith", "label": "Blacksmith", "tint": "#a4453c", "shop": "forge"}]}
##     id / name   街区的 id(一个城镇里不能重)和名字(不写 / 写成空的 = id)
##     bg          可选, 背景图(写法见 Art.parse_backdrop): 一张图, 铺满这一屏, 换掉后墙 / 天空远山、地面砖、前立面(都还可以单独留着);
##                 fit 铺法 / lanes 隔格加深见那里。不写 = 程序画的
##     bgm         可选, 这一块街区的背景音乐(一段 music); 不写 = 城镇的 bgm
##     cell        可选, 在地图上的格子 [x, y](两个整数, 可以是负的; 不写 [0, 0]): 两块场地不能在同一个格子上。
##                 哪两块相邻由格子决定, 走到一块场地的边缘就换到相邻的那块
##     depth       可选, 地面的纵深(像素, 不写 256): 场地都是一屏宽、前沿同高, 纵深各不相同
##     spawn       可选, 开局 / 没有指定落点时人物站在哪儿 [x, y](场地局部坐标, 不写 [640, 548])
##     exits       可选, 边缘上的出口, 通向相邻的街区。每一项是一个方向 "left" / "right" / "up" / "down"
##                 (样式按方向取默认: 左右是开放的边缘——街道通到屏幕边, 上下是门洞), 或者
##                 {"dir": "up", "style": "open"}(开放的边缘)/ {"dir": "left", "style": "door"}(门洞)
##     portals     可选, 后墙脚下的门: 走进去打开世界地图, 选中它通向的区域。每一项是一个区域的 id(WorldDB),
##                 按从左到右的顺序写: 有几扇就在后墙脚下均匀排开, 不用写位置
##     blocks      可选, 大方块(水池, 铁砧 ...), 挡路。rect 占地区域 [x, y, 宽, 纵深]、height 视觉高度、top 顶面的颜色、
##                 front 正面的颜色, 四项都要写; 写了 visual(一段画面, 画面的底边中点对在占地区域底边的中点上)时 top / front 可以不写
##     props       可选, 摆设: house 房子 / stall 摊位 / tree 树 / dead_tree 枯树 / rock 岩石 / pillar 石柱 / barrel 木桶 /
##                 lamp 路灯 / npc NPC / prop(只有画面的装饰 / 建筑)。kind 和 at(落脚点 [x, y])必写; w / d / h(房子 / 摊位的宽和纵深、
##                 房子 / 石柱的高)、wall / roof(房子 / 摊位)、glow(路灯)、label / tint / shop / npc(NPC)按种类可选, 键的含义见 Prop.make。
##                 开店的 NPC 写 shop(商店的 id, 见 ShopDB); 能接 / 交任务的 NPC 写 npc(这个 NPC 的 id, 一个城镇里不能重;
##                 任务表里任务的 giver / turn_in 指它, 见 QuestDB)。
##                 任何一种摆设都能写 visual(一段画面, 写法见 Art 的文件头): 换掉程序画的占位, 占地 / 挡不挡路 / 能不能说话不变;
##                 prop 必写 visual, 还能写 w / d(占地, 不写 110 x 66)/ blocking(挡不挡路, 不写 false), 落脚点同房子(前沿底边的中点)
##                 任务表里任务的 giver / turn_in 指它, 见 QuestDB)
##   坐标都是场地局部坐标: 一块场地正好一屏(1280 x 720), 地面横向铺满整屏, 前沿在 y = 592, 上沿 = 592 - depth,
##   越靠上(y 越小)越远。
##
## 想给城镇加一个街区: 往它的 places 里加一份, 格子挨着已有的街区, 两边都写上对着的出口。
## 想加一个区域: 往 world.json 的 regions 里加一份, 再在某个街区里给它一扇门。
## 想加一家商店: 往 shops.json 里加一份, 再给一个 NPC 写上它的 id。
## 想让一个 NPC 给任务: 给它写上 npc, 再往 quests.json 里加任务(giver 写这个 id)。
## 想加一个城镇: 往 towns 里加一份(游戏现在只用排最前面的那一个)。
## 想换画面 / 加音乐(任务 44): 背景图写街区的 bg, 摆设 / 大方块写 visual, 门写城镇的 portal, 音乐写城镇或街区的 bgm; 没写的照旧。
## name / label 写英文: 英文原文就是翻译键, 别的语言写在 data/i18n/world.csv(见 I18n), 显示的时候才翻译。
##
## 读完一个城镇之后再检查它的出口(只报错): 每个出口的那一边得有街区; 两边的街区都得有对着的出口(只有一边有的话
## 人物走不过去, 见 PlaceMap._travel); 从开局的街区沿着走得通的路要能走到每一个街区。
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

const PATH := "res://data/towns.json"
## 出口的方向在配置里的写法, 和 DungeonLayout.DIRS 一个顺序(LEFT, RIGHT, UP, DOWN)
const DIR_NAMES := ["left", "right", "up", "down"]
## 出口的样式在配置里的写法 -> ExitDef.Style
const STYLES := {"open": GameData.ExitDef.Style.OPEN, "door": GameData.ExitDef.Style.DOOR}
## 摆设里可选的数字字段(房子 / 摊位的宽和纵深、房子 / 石柱的高): 要是大于 0 的数
const SIZE_KEYS := ["w", "d", "h"]
## 摆设里可选的颜色字段(房子 / 摊位的墙和雨棚、NPC 的袍子、路灯的光)
const COLOR_KEYS := ["wall", "roof", "tint", "glow"]
## 摆设里可选的文字字段(NPC 的名字、NPC 开的商店、NPC 的 id)
const TEXT_KEYS := ["label", "shop", "npc"]
## 一个合格的城镇都没有时补上的那个城镇的 id
const FALLBACK_ID := "town"

static var _towns: Array[GameData.MapDef] = []   ## 按配置里的顺序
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
		_towns.append(_plain_town())
	else:
		var data = JSON.parse_string(f.get_as_text())
		if not (data is Dictionary):
			_fail("%s 不是一个 JSON 对象" % PATH)
			_towns.append(_plain_town())
		else:
			_parse(data)
	for e in errors:   # 读不到文件 / 不是对象的也要打出来, 所以不提前 return
		push_warning("TownDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_towns.clear()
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

## raw[key] 的文字; 不写用 fallback, 写的不是文字 / 是空的就记一条错误并返回 fallback(名字是翻译键, 空的不行)
static func _text(raw: Dictionary, key: String, where: String, fallback: String) -> String:
	var v = raw.get(key, fallback)
	if not (v is String):
		_fail("%s 的 %s 要是一段文字: '%s'" % [where, key, str(v)])
		return fallback
	if v == "":
		_fail("%s 的 %s 不能是空的, 先叫它 '%s'" % [where, key, fallback])
		return fallback
	return v

## [x, y] -> Vector2: 两项都要是数; 不是返回 null(不记错误, 由调用的一方报)
static func _point(v) -> Variant:
	if v is Array and v.size() == 2 and _is_number(v[0]) and _is_number(v[1]):
		return Vector2(float(v[0]), float(v[1]))
	return null

## v 是不是整数(JSON 里的数字读进来都是 float, 所以 int / float 都算; 布尔不算)
static func _whole(v) -> bool:
	return _is_number(v) and float(v) == floorf(float(v))

## [x, y] -> Vector2i: 两项都要是整数(可以是负的); 不是返回 null
static func _cell(v) -> Variant:
	if v is Array and v.size() == 2 and _whole(v[0]) and _whole(v[1]):
		return Vector2i(int(v[0]), int(v[1]))
	return null

## [x, y, 宽, 纵深] -> Rect2: 四项都要是数, 宽和纵深大于 0; 不是返回 null
static func _rect(v) -> Variant:
	if not (v is Array) or v.size() != 4:
		return null
	for i in 4:
		if not _is_number(v[i]):
			return null
	if float(v[2]) <= 0.0 or float(v[3]) <= 0.0:
		return null
	return Rect2(float(v[0]), float(v[1]), float(v[2]), float(v[3]))

## "#rrggbb" -> Color; 写的不像颜色返回 null
static func _color(v) -> Variant:
	if v is String and Color.html_is_valid(v):
		return Color(v)
	return null

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	_check_keys(data, ["towns"], "配置文件")
	_towns.clear()
	var list = data.get("towns", [])
	if not (list is Array):
		_fail("towns 不是一个数组(每个城镇一份): '%s'" % str(list))
		list = []
	var ids := {}
	for v in list:
		if not (v is Dictionary):
			_fail("towns 里的一项不是一个对象: %s" % str(v))
			continue
		var t := _parse_town(v, ids)
		if t != null:
			_towns.append(t)
	if _towns.is_empty():
		_fail("towns 里一个合格的城镇都没有: 先按一个只有一块空场地的城镇处理")
		_towns.append(_plain_town())

## 一个城镇和它的街区。id 重复了 / 一个合格的街区都没有返回 null(这个城镇不要了); 别的字段写坏了换成能用的值
static func _parse_town(raw: Dictionary, ids: Dictionary) -> GameData.MapDef:
	var id := str(raw.get("id", ""))
	if id != "" and ids.has(id):
		_fail("城镇 '%s': id 重复了" % id)
		return null
	if id == "":
		id = "%s_%d" % [FALLBACK_ID, _towns.size()]
		_fail("城镇 %s: 要有 id, 先叫它 '%s'" % [str(raw), id])
	ids[id] = true
	var where := "城镇 '%s'" % id
	_check_keys(raw, ["id", "name", "start", "palette", "places", "bgm", "portal"], where)
	var t := GameData.MapDef.new(id, id)
	if raw.has("bgm"):
		t.bgm = AudioDB.parse_music(raw["bgm"], "%s 的 bgm" % where, _fail)
	if raw.has("portal"):
		t.portal = Art.parse(raw["portal"], "%s 的 portal" % where, _fail)
	t.display_name = _text(raw, "name", where, id)
	var palette = raw.get("palette", {})
	if palette is Dictionary:
		t.palette = _parse_palette(palette, where)
	else:
		_fail("%s 的 palette 不是一个对象(配色: 键见 Place.PALETTE_KEYS, 值是 #rrggbb): '%s'" % [where, str(palette)])
	var places := _parse_places(_array(raw, "places", where), where, {})
	if places.is_empty():
		_fail("%s: 一个合格的街区都没有, 这个城镇不要了" % where)
		return null
	# 开局所在的街区: 写了 start 的是那一块(找不到就用第一块并报错), 没写 = 第一块
	var start := places[0]
	var start_id := str(raw.get("start", ""))
	if start_id != "":
		var named := _place_named(places, start_id)
		if named != null:
			start = named
		else:
			_fail("%s 的 start 指向街区 '%s': 这个城镇里没有这块场地, 先用第一块街区 '%s'" % [where, start_id, start.id])
	t.set_places(places, start.cell)
	_check_links(t, where)
	return t

## 配色: 认识的键 -> Color。不认识的键报错、不收; 认识的键写的不是颜色也报错、不收
static func _parse_palette(raw: Dictionary, where: String) -> Dictionary:
	var result: Dictionary = {}
	_check_keys(raw, Place.PALETTE_KEYS, "%s 的 palette" % where)
	for k in raw:
		if not Place.PALETTE_KEYS.has(k):
			continue   # 不认识的键上面已经报过了
		var c = _color(raw[k])
		if c == null:
			_fail("%s 的 palette 里的 %s 要是一个颜色(#rrggbb): '%s'" % [where, str(k), str(raw[k])])
		else:
			result[k] = c
	return result

## 一个城镇的街区: 写坏一块丢一块(没有 id / id 重复 / 和别的场地在同一个格子上)。npc_ids 记着这个城镇里已经用了的 NPC 的 id
static func _parse_places(list: Array, where: String, npc_ids: Dictionary) -> Array[GameData.PlaceDef]:
	var result: Array[GameData.PlaceDef] = []
	var ids := {}
	var cells := {}   # 格子 -> 占着它的街区的 id
	for v in list:
		if not (v is Dictionary):
			_fail("%s 的 places 里的一项不是一个对象: %s" % [where, str(v)])
			continue
		var p := _parse_place(v, where, ids, cells, npc_ids)
		if p != null:
			result.append(p)
			cells[p.cell] = p.id
	return result

## 一个街区。没有 id / id 重复 / 和别的场地在同一个格子上返回 null(这块场地不要了);
## 出口 / 门 / 大方块 / 摆设写坏一条丢一条, 其余的字段写坏了换成默认值
static func _parse_place(raw: Dictionary, town: String, ids: Dictionary, cells: Dictionary, npc_ids: Dictionary) -> GameData.PlaceDef:
	var id := str(raw.get("id", ""))
	if id == "":
		_fail("%s 的 places 里: 街区要有 id: %s" % [town, str(raw)])
		return null
	if ids.has(id):
		_fail("%s 的街区 '%s': id 重复了, 这块场地不要了" % [town, id])
		return null
	ids[id] = true
	var where := "%s 的街区 '%s'" % [town, id]
	_check_keys(raw, ["id", "name", "cell", "depth", "spawn", "exits", "portals", "blocks", "props", "bg", "bgm"], where)
	var p := GameData.PlaceDef.new(id, id)
	if raw.has("bg"):
		p.bg = Art.parse_backdrop(raw["bg"], "%s 的 bg" % where, _fail)
	if raw.has("bgm"):
		p.bgm = AudioDB.parse_music(raw["bgm"], "%s 的 bgm" % where, _fail)
	p.display_name = _text(raw, "name", where, id)
	# 格子: 两个整数, 可以是负的
	var cell = _cell(raw.get("cell", [0, 0]))
	if cell == null:
		_fail("%s 的 cell 要是 [x, y], 两个都是整数(在地图上的格子, 可以是负的): '%s', 先按 [0, 0] 算" % [where, str(raw.get("cell"))])
		cell = Vector2i.ZERO
	if cells.has(cell):
		_fail("%s: 格子 [%d, %d] 上已经有街区 '%s' 了, 这块场地不要了" % [where, cell.x, cell.y, cells[cell]])
		return null
	p.cell = cell
	# 地面的纵深: 场地都是一屏宽、前沿同高, 地面不能伸到屏幕上面去
	var depth = raw.get("depth", GameData.PlaceDef.DEFAULT_DEPTH)
	if _is_number(depth) and float(depth) > 0.0 and float(depth) <= Place.FRONT_Y:
		p.depth = float(depth)
	else:
		_fail("%s 的 depth 要是 0 ~ %d 之间的数(地面的纵深, 像素; 前沿在 y = %d): '%s', 先按 %d 算"
			% [where, int(Place.FRONT_Y), int(Place.FRONT_Y), str(depth), int(GameData.PlaceDef.DEFAULT_DEPTH)])
	if raw.has("spawn"):
		var at = _point(raw["spawn"])
		if at != null:
			p.spawn = at
		else:
			_fail("%s 的 spawn 要是 [x, y] 两个数(开局站在哪儿, 场地局部坐标): '%s', 先按 [%d, %d] 算"
				% [where, str(raw["spawn"]), int(GameData.PlaceDef.DEFAULT_SPAWN.x), int(GameData.PlaceDef.DEFAULT_SPAWN.y)])
	for v in _array(raw, "exits", where):
		var e := _parse_exit(v, where)
		if e == null:
			continue
		if p.exit_in(e.dir) != null:
			_fail("%s 的 exits 里 %s 这个方向写了两遍, 第二个不要" % [where, DIR_NAMES[e.dir]])
		else:
			p.exits.append(e)
	# 门: 区域的 id, 按写的顺序从左到右排开(slot = 它是第几扇)
	for v in _array(raw, "portals", where):
		if not (v is String) or v == "":
			_fail("%s 的 portals 里的一项不是一个区域的 id: %s" % [where, str(v)])
		elif WorldDB.area(v) == null:
			_fail("%s 的门 '%s': world.json 的 regions 里没有这个区域, 这扇门不要" % [where, v])
		else:
			p.portals.append(GameData.PortalDef.new(p.portals.size(), v))
	var blocks := _array(raw, "blocks", where)
	for i in blocks.size():
		var block := _parse_block(blocks[i], "%s 的大方块[%d]" % [where, i])
		if not block.is_empty():
			p.blocks.append(block)
	var props := _array(raw, "props", where)
	for i in props.size():
		var prop := _parse_prop(props[i], "%s 的摆设[%d]" % [where, i], npc_ids)
		if not prop.is_empty():
			p.props.append(prop)
	return p

## 一个出口: 方向的名字(样式按方向取默认), 或者 {"dir": ..., "style": "open" / "door"}。
## 方向写错了这个出口不要(返回 null); 样式写错了按默认
static func _parse_exit(v, where: String) -> GameData.ExitDef:
	var style_name := ""
	if v is Dictionary:
		_check_keys(v, ["dir", "style"], "%s 的一项出口" % where)
		style_name = str(v.get("style", ""))
		v = v.get("dir", "")
	var dir := DIR_NAMES.find(v) if v is String else -1
	if dir < 0:
		_fail("%s 的 exits 里的一项不是方向 left / right / up / down: '%s'" % [where, str(v)])
		return null
	if style_name == "":
		return GameData.ExitDef.new(dir)
	var style: int = STYLES.get(style_name, GameData.ExitDef.DEFAULT)
	if style == GameData.ExitDef.DEFAULT:
		_fail("%s 的 %s 出口的 style 只能是 open(开放的边缘)/ door(门洞): '%s', 先按默认的算" % [where, DIR_NAMES[dir], style_name])
	return GameData.ExitDef.new(dir, style)

## 一个大方块: rect / height / top / front 四项都要写对, 有一项写坏了这个方块不要(返回空的字典)。
## 写了 visual(一段画面)时 top / front 可以不写: 有画面的方块用不上这两种颜色
static func _parse_block(v, where: String) -> Dictionary:
	if not (v is Dictionary):
		_fail("%s 不是一个对象: %s" % [where, str(v)])
		return {}
	_check_keys(v, ["rect", "height", "top", "front", "visual"], where)
	var rect = _rect(v.get("rect"))
	if rect == null:
		_fail("%s 的 rect 要是 [x, y, 宽, 纵深](占地区域, 场地局部坐标), 宽和纵深大于 0: '%s'" % [where, str(v.get("rect"))])
	var height = v.get("height")
	if not (_is_number(height) and float(height) >= 0.0):
		_fail("%s 的 height 要是 >= 0 的数(视觉高度, 像素): '%s'" % [where, str(height)])
		height = null
	var visual := Art.parse(v["visual"], "%s 的 visual" % where, _fail) if v.has("visual") else {}
	var top = _color(v.get("top"))
	if top == null:
		if visual.is_empty() or v.has("top"):
			_fail("%s 的 top 要是一个颜色(#rrggbb): '%s'" % [where, str(v.get("top"))])
		else:
			top = Color("707789")   # 有画面的方块: 顶面的颜色用不上, 给一个占位的
	var front = _color(v.get("front"))
	if front == null:
		if visual.is_empty() or v.has("front"):
			_fail("%s 的 front 要是一个颜色(#rrggbb): '%s'" % [where, str(v.get("front"))])
		else:
			front = Color("414656")
	if rect == null or height == null or top == null or front == null:
		return {}
	var block := {"rect": rect, "height": float(height), "top": top, "front": front}
	if not visual.is_empty():
		block["visual"] = visual
	return block

## 一个摆设(格式见 Prop.make)。kind 不认识 / at 写坏了 / prop 没写画面, 这个摆设不要(返回空的字典);
## 别的可选字段写坏了当没写(Prop.make 用它自己的默认值); 店员开的商店配置里没有时不算店员;
## NPC 的 id 只有 NPC 能写、一个城镇里不能重(npc_ids 记着这个城镇里已经用了的), 写坏了当没写。
## visual(画面)写坏了当没写(照旧程序画); blocking 只有 prop 能写
static func _parse_prop(v, where: String, npc_ids: Dictionary) -> Dictionary:
	if not (v is Dictionary):
		_fail("%s 不是一个对象: %s" % [where, str(v)])
		return {}
	_check_keys(v, Prop.KEYS, where)
	var kind = v.get("kind", "tree")
	if not (kind is String) or not Prop.KIND_NAMES.has(kind):
		_fail("%s: kind 要是 %s 里的一个: '%s'" % [where, str(Prop.KIND_NAMES), str(kind)])
		return {}
	var at = _point(v.get("at"))
	if at == null:
		_fail("%s(%s): at 要是 [x, y] 两个数(落脚点, 场地局部坐标): '%s'" % [where, kind, str(v.get("at"))])
		return {}
	var prop: Dictionary = {"kind": kind, "at": at}
	if v.has("visual"):
		var visual := Art.parse(v["visual"], "%s(%s) 的 visual" % [where, kind], _fail)
		if not visual.is_empty():
			prop["visual"] = visual
	if v.has("blocking"):
		if kind != "prop":
			_fail("%s(%s): 只有 prop 能写 blocking(挡不挡路), 当没写" % [where, kind])
		elif v["blocking"] is bool:
			prop["blocking"] = v["blocking"]
		else:
			_fail("%s(%s): blocking 要是 true(挡路)/ false(不挡), 当没写" % [where, kind])
	if kind == "prop" and not prop.has("visual"):
		_fail("%s(%s): prop 是只有画面的摆设, 要写 visual; 这个摆设不要" % [where, kind])
		return {}
	for k in SIZE_KEYS:
		if v.has(k):
			if _is_number(v[k]) and float(v[k]) > 0.0:
				prop[k] = float(v[k])
			else:
				_fail("%s(%s): %s 要是大于 0 的数: '%s', 当没写" % [where, kind, k, str(v[k])])
	for k in COLOR_KEYS:
		if v.has(k):
			var color = _color(v[k])
			if color == null:
				_fail("%s(%s): %s 要是一个颜色(#rrggbb): '%s', 当没写" % [where, kind, k, str(v[k])])
			else:
				prop[k] = color
	for k in TEXT_KEYS:
		if v.has(k):
			if v[k] is String:
				prop[k] = v[k]
			else:
				_fail("%s(%s): %s 要是一段文字: '%s', 当没写" % [where, kind, k, str(v[k])])
	# 店员: shop 得是 shops.json 里有的商店, 不然这个 NPC 开不了店, 不算店员
	if prop.has("shop") and not ShopDB.has(prop["shop"]):
		_fail("%s(%s): shops.json 里没有商店 '%s', 这个 NPC 不算店员" % [where, kind, prop["shop"]])
		prop.erase("shop")
	if prop.has("npc"):
		if kind != "npc":
			_fail("%s(%s): 只有 NPC 能写 npc(这个 NPC 的 id), 当没写" % [where, kind])
			prop.erase("npc")
		elif not (prop["npc"] is String) or prop["npc"] == "":
			_fail("%s(%s): npc 要是一段不为空的文字(这个 NPC 的 id), 当没写" % [where, kind])
			prop.erase("npc")
		elif npc_ids.has(prop["npc"]):
			_fail("%s(%s): npc '%s' 这个城镇里已经有别的 NPC 用了, 这个 NPC 当没写" % [where, kind, prop["npc"]])
			prop.erase("npc")
		else:
			npc_ids[prop["npc"]] = true
	return prop

## 一个城镇读完之后检查它的出口(只报错): 每个出口的那一边得有街区; 两边的街区都得有对着的出口;
## 从开局的街区沿着走得通的路(MapDef.can_walk)要能走到每一个街区
static func _check_links(t: GameData.MapDef, where: String) -> void:
	for p in t.places:
		for e in p.exits:
			var n := t.place_at(DungeonLayout.step(p.cell, e.dir))
			if n == null:
				_fail("%s 的街区 '%s': %s 这条边上有出口, 但那里没有相邻的街区" % [where, p.id, DIR_NAMES[e.dir]])
			elif not n.has_exit(DungeonLayout.opposite(e.dir)):
				_fail("%s 的街区 '%s': %s 这条边上有出口, 对面的街区 '%s' 却没有 %s 的出口(走不过去)"
					% [where, p.id, DIR_NAMES[e.dir], n.id, DIR_NAMES[DungeonLayout.opposite(e.dir)]])
	var reached := {t.start_cell: true}
	var queue: Array[Vector2i] = [t.start_cell]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for dir: int in DungeonLayout.DIRS:
			var next := DungeonLayout.step(c, dir)
			if not reached.has(next) and t.can_walk(c, dir):
				reached[next] = true
				queue.append(next)
	var lost: PackedStringArray = []
	for p in t.places:
		if not reached.has(p.cell):
			lost.append(p.id)
	if not lost.is_empty():
		_fail("%s: 从开局的街区 '%s' 走不到这些街区(看看它们的格子和两边的出口): %s" % [where, t.place_at(t.start_cell).id, ", ".join(lost)])

## 一个只有一块空场地的城镇(没有出口、门、摆设), 开局就站在这块场地上。名字用翻译表里已有的 TOWN
static func _plain_town() -> GameData.MapDef:
	var t := GameData.MapDef.new(FALLBACK_ID, "TOWN")
	var places: Array[GameData.PlaceDef] = [GameData.PlaceDef.new("square", "TOWN")]
	t.set_places(places, Vector2i.ZERO)
	return t

## places 里 id 是这个的街区, 没有返回 null
static func _place_named(places: Array[GameData.PlaceDef], id: String) -> GameData.PlaceDef:
	for p in places:
		if p.id == id:
			return p
	return null

# ---------------------------------------------------------------- 查询
## 只查已经读进来的数据, 不去读文件
static func _find(id: String) -> GameData.MapDef:
	for t in _towns:
		if t.id == id:
			return t
	return null

## 全部城镇, 按配置里的顺序
static func towns() -> Array[GameData.MapDef]:
	ensure_loaded()
	return _towns

static func has(id: String) -> bool:
	ensure_loaded()
	return _find(id) != null

## 按 id 找城镇; 没有返回 null
static func town(id: String) -> GameData.MapDef:
	ensure_loaded()
	return _find(id)

## 开局和回城的城镇: 排最前面的那一个(配置里一个合格的城镇都没有时是补上的那块空场地, 不会是空的)
static func start_town() -> GameData.MapDef:
	ensure_loaded()
	return _towns[0]

# ---------------------------------------------------------------- NPC
## 只查已经读进来的数据: [id 这个 NPC 的摆设, 它站的街区的定义](所有城镇里找, 按配置里的顺序; 游戏现在只用排最前面的那一个城镇); 没有返回 []
static func _find_npc(id: String) -> Array:
	if id == "":   # 没 npc 的摆设 get 出来也是 "", 不然随便哪个都对得上
		return []
	for t in _towns:
		for p in t.places:
			for prop in p.props:
				if str(prop.get("npc", "")) == id:
					return [prop, p]
	return []

## 有没有一个 NPC 的 id 是这个(towns.json 里 NPC 摆设的 npc)
static func has_npc(id: String) -> bool:
	ensure_loaded()
	return not _find_npc(id).is_empty()

## 这个 NPC 在配置里的名字(label, 英文原文, 翻译键); 没有这个 NPC / 它没写名字返回 ""
static func npc_label(id: String) -> String:
	ensure_loaded()
	var found := _find_npc(id)
	var prop: Variant = found[0] if not found.is_empty() else null
	return str(prop["label"]) if prop != null and prop.has("label") else ""

## 这个 NPC 显示出来的名字(已翻译); 没写名字的显示它的 id
static func npc_name(id: String) -> String:
	var label := npc_label(id)
	return I18n.t(label) if label != "" else id

## id 这个 NPC 站在哪个街区(街区的定义); 没有这个 NPC 返回 null
static func npc_place(id: String) -> GameData.PlaceDef:
	ensure_loaded()
	var found := _find_npc(id)
	return found[1] if not found.is_empty() else null

## "在哪儿找这个 NPC"(已翻译): "Guard  ·  North Quarter"(名字 + 它站的街区; 几个 NPC 可以同名, 靠街区分)。
## 没有这个 NPC / 它站的街区没有名字时只写名字
static func npc_where(id: String) -> String:
	var place := npc_place(id)
	if place == null or place.display_name == "":
		return npc_name(id)
	return "%s  ·  %s" % [npc_name(id), I18n.t(place.display_name)]
