class_name ObstacleDB
extends RefCounted
## 障碍物表(data/obstacles.json)的读取、校验、查询和生成(任务 44)。只放数据, 不依赖场景节点。
## 地牢的房间用哪几种障碍: 地牢的配置里写 obstacles(允许哪些、权重, 见 WorldDB); 没写的地牢还是随机尺寸的方块(Room._populate)。
##
## 配置文件的结构:
##   obstacles  每种障碍物一份, 每个:
##       {"id": "ruin_pillar", "visual": { "image": "res://assets/obstacles/ruin_pillar.png", "scale": 2.74 }, "size": [197, 110]}
##     id          必填, 不能重复
##     visual      可选: 画面(一段 visual, 写法见 Art 的文件头); 不写 = 程序画的方块(用下面的颜色)。
##                 画面的底边中点对在占地区域底边的中点上, 所以图要按占地的大小画
##     size        必填: 脚底占地 [宽, 纵深](像素; 宽 <= MAX_WIDTH, 纵深 <= MAX_DEPTH——一定留得出绕行的路, 和 Room.MAX_BLOCK_DEPTH 一致)
##     height      可选: 方块在屏幕上的视觉高度(像素, > 0), 不写 132。有画面时用不上
##     top / front 可选: 方块顶面 / 正面的颜色(#rrggbb), 不写是 Obstacle 的默认色。有画面时用不上
##
## 想让一个地牢用图片的障碍: 往 obstacles 里加几种, 再到地牢的配置里写上 obstacles。
## 生成一种障碍物用 spawn(id): 不要直接实例化。
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

const PATH := "res://data/obstacles.json"
## 占地的上限: 宽(再宽一屏的房间摆不下几块)/ 纵深(一定留得出绕行的路; 和 Room.MAX_BLOCK_DEPTH 是同一个数, 测试比对)
const MAX_WIDTH := 700
const MAX_DEPTH := 128

## id -> ObstacleDef, 按配置里的顺序
static var _defs: Dictionary = {}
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
	else:
		var data = JSON.parse_string(f.get_as_text())
		if not (data is Dictionary):
			_fail("%s 不是一个 JSON 对象" % PATH)
		else:
			_parse(data)
	for e in errors:
		push_warning("ObstacleDB: " + e)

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

static func _array(raw: Dictionary, key: String, where: String) -> Array:
	var v = raw.get(key, [])
	if not (v is Array):
		_fail("%s 的 %s 不是一个数组: '%s'" % [where, key, str(v)])
		return []
	return v

## [宽, 纵深] -> Vector2: 两项都要是大于 0 的数; 不是返回 null(不记错误, 由调用的一方报)
static func _size(v) -> Variant:
	if v is Array and v.size() == 2 and _is_number(v[0]) and _is_number(v[1]) and float(v[0]) > 0.0 and float(v[1]) > 0.0:
		return Vector2(float(v[0]), float(v[1]))
	return null

## "#rrggbb" -> Color; 写的不像颜色返回 null
static func _color(v) -> Variant:
	return Color(v) if v is String and Color.html_is_valid(v) else null

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	_check_keys(data, ["obstacles"], "配置文件")
	_defs.clear()
	for v in _array(data, "obstacles", "配置文件"):
		if not (v is Dictionary):
			_fail("obstacles 里的一项不是一个对象: %s" % str(v))
			continue
		var d := _parse_obstacle(v)
		if d != null:
			_defs[d.id] = d

## 一种障碍物。没有 id / id 重复 / 没写占地 / 占地超出上限返回 null(这一种不要了); 别的字段写坏了换成能用的值
static func _parse_obstacle(raw: Dictionary) -> ObstacleDef:
	var id := str(raw.get("id", ""))
	if id == "":
		_fail("obstacles 里的一项要有 id: %s" % str(raw))
		return null
	if _defs.has(id):
		_fail("障碍物 '%s': id 重复了, 这一种不要了" % id)
		return null
	var where := "障碍物 '%s'" % id
	_check_keys(raw, ["id", "visual", "size", "height", "top", "front"], where)
	var d := ObstacleDef.new()
	d.id = id
	var size: Variant = _size(raw.get("size")) if raw.has("size") else null
	if size == null:
		_fail("%s 的 size 要是 [宽, 纵深], 两个都是大于 0 的数(脚底占地, 像素; 必写): '%s', 这一种不要了" % [where, str(raw.get("size"))])
		return null
	if size.x > MAX_WIDTH or size.y > MAX_DEPTH:
		_fail("%s 的 size [%d, %d] 超出上限(宽 <= %d, 纵深 <= %d: 一定留得出绕行的路), 这一种不要了" % [where, int(size.x), int(size.y), MAX_WIDTH, MAX_DEPTH])
		return null
	d.size = size
	if raw.has("visual"):
		d.visual = Art.parse(raw["visual"], "%s 的 visual" % where, _fail)
	var height = raw.get("height", d.height)
	if _is_number(height) and float(height) > 0.0:
		d.height = float(height)
	else:
		_fail("%s 的 height 要是一个大于 0 的数(方块的视觉高度, 像素): '%s', 先按 %d 算" % [where, str(height), int(d.height)])
	# 下面两个不写 = 用默认值(d 里已经是了): 写了才查(查的小工具只认 "#rrggbb")
	var top = _color(raw["top"]) if raw.has("top") else null
	if raw.has("top"):
		if top == null:
			_fail("%s 的 top 要是一个颜色(#rrggbb): '%s', 先按 #%s 算" % [where, str(raw["top"]), d.top.to_html(false)])
		else:
			d.top = top
	var front = _color(raw["front"]) if raw.has("front") else null
	if raw.has("front"):
		if front == null:
			_fail("%s 的 front 要是一个颜色(#rrggbb): '%s', 先按 #%s 算" % [where, str(raw["front"]), d.front.to_html(false)])
		else:
			d.front = front
	return d

# ---------------------------------------------------------------- 查询
## 只查已经读进来的数据, 不去读文件
static func _find(id: String) -> ObstacleDef:
	return _defs.get(id)

static func has(id: String) -> bool:
	ensure_loaded()
	return _defs.has(id)

## 按 id 找一种障碍物; 没有返回 null
static func obstacle(id: String) -> ObstacleDef:
	ensure_loaded()
	return _find(id)

## 全部种类的 id, 按配置里的顺序
static func ids() -> Array:
	ensure_loaded()
	return _defs.keys()

## 生成一个这种障碍物(占地 / 高度 / 颜色 / 画面都套上表里的)。id 不在表里返回 null。要在进场景树之前调用
static func spawn(id: String) -> Obstacle:
	ensure_loaded()
	var def := _find(id)
	if def == null:
		return null
	var ob := Obstacle.new()
	ob.size = def.size
	ob.block_height = def.height
	ob.top_color = def.top
	ob.front_color = def.front
	ob.visual = def.visual
	return ob
