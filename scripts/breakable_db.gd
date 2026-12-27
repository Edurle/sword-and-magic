class_name BreakableDB
extends RefCounted
## 可破坏物表(data/breakables.json)的读取、校验、查询和生成。只放数据, 不依赖场景节点。
##
## 可破坏物(和 DNF 地牢里的木桶 / 罐子一样): 地牢房间里的东西, 人物这一边的攻击打中会碎, 碎了可能掉东西。
## 它不是怪物: 没有名字和血条、不计入清房、不被击退。规则在 Breakable(节点)和 BattleSpace(结算), 摆放见 Room。
##
## 配置文件的结构:
##   breakables  每种可破坏物一份, 每个:
##       {"id": "barrel", "shape": "barrel", "hits": 1, "size": [77, 55], "height": 126,
##        "body": "#7a5a36", "accent": "#3a3f4c", "blocking": true, "drop_table": "barrel"}
##     spill       可选: 打碎时在脚下产生的环境机关 id (traps.json，必须有 environment)。
##     id          必填, 不能重复
##     name        可选: 名字(英文原文, 翻译键), 任务的目标里写"打碎几个什么"用; 不写 / 写成空的 = id。
##                 怪物头顶不显示它(它没有名字和血条)
##     shape       可选: 画成什么样, barrel(木桶)/ pot(罐子)/ crate(木箱)/ rock(石头)/ chest(宝箱, 奇遇房的事件用的, 见 EventDB)，或场景机关 bell(悬钟) / spire(冰柱) / wall(裂墙)，见 Breakable.SHAPES;
##                 不写 pot。没配 visual 时按它程序画(占位的画法)
##     visual      可选(任务 44): 画面, 替掉程序画的形状。一个 visual = 只有待机的画面; 或者一个对象分三段:
##                     {"visual": {"idle": "res://assets/breakables/crate.png",
##                                "hit": {"sheet": "res://assets/breakables/crate_hit.png", "frame": [34, 42]},
##                                "break": {"sheet": "res://assets/breakables/crate_break.png", "frame": [34, 42], "fps": 16}}}
##                 idle   待机的画面(写成了对象的必写): 一段 visual(写法见 Art 的文件头: 图 / 序列帧 / Spine / 场景), 底边中点对在占地区域的中心上
##                 hit    可选: 挨过打、还没碎的时候换成它(一段 visual); 不写 = 挨了打还是待机那个
##                 break  可选: 碎的那一下在它站的地方放一次的特效(一段特效, 比 visual 多能写 time / facing, 见 ArtFx); 不写 = data/fx.json 里 break 那一段 /
##                        程序画的碎片(DebrisFx)。受击框还是按 size / height 算, 规则不依赖画面
##     hits        可选: 打几下碎(>= 1 的整数), 不写 1。和伤害的大小无关，裂墙与冰柱还受破韧和击退撞击影响
##     size        可选: 脚底占地 [宽, 纵深](都要 > 0, 像素), 挡路和受击框都用它; 不写 [71, 49]
##     height      可选: 身体离地多高(像素, > 0), 不写 110。受击框 = 占地区域往上长这么高
##     hurt_radius 可选(任务 64): 受击圆的半径(像素, > 0), 圆心 = 占地区域的中心(落脚点)。人物的攻击 / 技能在地上的范围(HitArea)碰到它、
##                 高度够得着才打得碎(见 Hitbox.reaches); 不写 = 占地宽度的一半
##     blocking    可选: true = 没碎的时候挡路(不写就是 true), false = 只参与画面、人走得过去
##     body / accent   可选: 两个颜色(#rrggbb): 主体的颜色 / 描边和配件的颜色
##     drop_table  可选: 掉落表的 id(data/drops.json 里 monsters 的 id, 和怪物共用那套表); 不写 = 不掉东西。
##                 碎了的时候按房间的等级掷, 掉落率和金币吃地牢难度的倍率(见 Breakable._drop_rewards)
##
## 哪个地牢摆哪些可破坏物不在这里: 在地牢自己的配置里(data/world.json 的 breakables / breakable_count, 见 WorldDB)。
## 想加一种可破坏物: 往 breakables 里加一份, 再在地牢的配置里允许它。
## 生成可破坏物用 spawn(id): 不要直接实例化, 数值都在表里。
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

const PATH := "res://data/breakables.json"

## id -> BreakableDef, 按配置里的顺序
static var _defs: Dictionary = {}
## 读取时发现的配置错误
static var errors: PackedStringArray = []
static var _loaded := false

## 第一次用到的时候读配置; 读过了就什么都不做
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	# 校验掉落表要用到掉落配置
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
		push_warning("BreakableDB: " + e)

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

## v 是不是整数(JSON 里的数字读进来都是 float, 所以 int / float 都算; 布尔不算)
static func _whole(v) -> bool:
	return _is_number(v) and float(v) == floorf(float(v))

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
	_check_keys(data, ["breakables"], "配置文件")
	_defs.clear()
	for v in _array(data, "breakables", "配置文件"):
		if not (v is Dictionary):
			_fail("breakables 里的一项不是一个对象: %s" % str(v))
			continue
		var d := _parse_breakable(v)
		if d != null:
			_defs[d.id] = d

## 一种可破坏物。没有 id / id 重复返回 null(这一种不要了); 别的字段写坏了换成能用的值
static func _parse_breakable(raw: Dictionary) -> BreakableDef:
	var id := str(raw.get("id", ""))
	if id == "":
		_fail("breakables 里的一项要有 id: %s" % str(raw))
		return null
	if _defs.has(id):
		_fail("可破坏物 '%s': id 重复了, 这一种不要了" % id)
		return null
	var where := "可破坏物 '%s'" % id
	_check_keys(raw, ["id", "shape", "hits", "size", "height", "blocking", "body", "accent", "drop_table", "name", "visual", "hurt_radius", "spill"], where)
	var d := BreakableDef.new()
	d.id = id
	if raw.has("spill"):
		d.spill = TrapDB.trap(str(raw.spill))
		if d.spill == null or d.spill.environment == "":
			_fail("%s 的 spill 需要一个有效的环境机关" % where)
			d.spill = null
	d.display_name = id
	if raw.has("name"):
		if raw["name"] is String and raw["name"] != "":
			d.display_name = raw["name"]
		else:
			_fail("%s 的 name 要是一段不为空的文字(名字, 英文原文): '%s', 先按 id 算" % [where, str(raw["name"])])
	var shape = raw.get("shape", d.shape)
	if shape is String and Breakable.SHAPES.has(shape):
		d.shape = shape
	else:
		_fail("%s 的 shape 只能是 %s 里的一个: '%s', 先按 %s 算" % [where, str(Breakable.SHAPES), str(shape), d.shape])
	var hits = raw.get("hits", 1)
	if _whole(hits) and int(hits) >= 1:
		d.hits = int(hits)
	else:
		_fail("%s 的 hits 要是一个 >= 1 的整数(打几下碎): '%s', 先按 1 下算" % [where, str(hits)])
	# 下面几个不写 = 用默认值(d 里已经是了): 写了才查。查的小工具只认配置里的写法(JSON 数组 / "#rrggbb"), 默认值是现成的 Vector2 / Color, 不走它们
	var size = _size(raw["size"]) if raw.has("size") else d.size
	if size == null:
		_fail("%s 的 size 要是 [宽, 纵深], 两个都是大于 0 的数(脚底占地, 像素): '%s', 先按 [%d, %d] 算"
			% [where, str(raw["size"]), int(d.size.x), int(d.size.y)])
	else:
		d.size = size
	var height = raw.get("height", d.height)
	if _is_number(height) and float(height) > 0.0:
		d.height = float(height)
	else:
		_fail("%s 的 height 要是一个大于 0 的数(身体离地多高, 像素): '%s', 先按 %d 算" % [where, str(height), int(d.height)])
	if raw.has("hurt_radius"):
		var radius = raw["hurt_radius"]
		if _is_number(radius) and float(radius) > 0.0:
			d.hurt_radius = float(radius)
		else:
			_fail("%s 的 hurt_radius 要是一个大于 0 的数(受击圆的半径, 像素): '%s', 先按占地宽度的一半算" % [where, str(radius)])
	var blocking = raw.get("blocking", true)
	if blocking is bool:
		d.blocking = blocking
	else:
		_fail("%s 的 blocking 要是 true(挡路)/ false(不挡路): '%s', 先按挡路算" % [where, str(blocking)])
	var body = _color(raw["body"]) if raw.has("body") else d.body
	if body == null:
		_fail("%s 的 body 要是一个颜色(#rrggbb): '%s', 先按 #%s 算" % [where, str(raw["body"]), d.body.to_html(false)])
	else:
		d.body = body
	var accent = _color(raw["accent"]) if raw.has("accent") else d.accent
	if accent == null:
		_fail("%s 的 accent 要是一个颜色(#rrggbb): '%s', 先按 #%s 算" % [where, str(raw["accent"]), d.accent.to_html(false)])
	else:
		d.accent = accent
	if raw.has("visual"):
		d.visual = _parse_visual(raw["visual"], "%s 的 visual" % where)
	d.drop_table = str(raw.get("drop_table", ""))
	if d.drop_table != "" and not DropDB.has_table(d.drop_table):
		_fail("%s: 没有掉落表 '%s', 先按不掉东西算" % [where, d.drop_table])
		d.drop_table = ""
	return d

## 画面: 一个 visual(只有待机的), 或者 {"idle", "hit", "break"} 的对象(写法见文件头)。整理成同样键的字典(idle / hit 是 Art.parse 过的 visual,
## break 是 ArtFx.parse 过的特效); 写错了由 _fail 报, 返回 {} = 当没写(按 shape 程序画)
static func _parse_visual(raw: Variant, where: String) -> Dictionary:
	var out: Dictionary = {}
	if raw is Dictionary and (raw.has("idle") or raw.has("hit") or raw.has("break")):
		_check_keys(raw, ["idle", "hit", "break"], where)
		for k in ["idle", "hit"]:
			if raw.has(k):
				var spec := Art.parse(raw[k], "%s 的 %s" % [where, k], _fail)
				if not spec.is_empty():
					out[k] = spec
		if raw.has("break"):
			var fx := ArtFx.parse(raw["break"], "%s 的 break" % where, _fail)
			if not fx.is_empty():
				out["break"] = fx
		if not out.has("idle"):
			_fail("%s: 写成了对象的话要有 idle(待机的画面), 当没写" % where)
			return {}
		return out
	var idle := Art.parse(raw, where, _fail)
	if not idle.is_empty():
		out["idle"] = idle
	return out

# ---------------------------------------------------------------- 查询
## 只查已经读进来的数据, 不去读文件
static func _find(id: String) -> BreakableDef:
	return _defs.get(id)

static func has(id: String) -> bool:
	ensure_loaded()
	return _defs.has(id)

## 按 id 找一种可破坏物; 没有返回 null
static func breakable(id: String) -> BreakableDef:
	ensure_loaded()
	return _find(id)

## 全部种类的 id, 按配置里的顺序
static func ids() -> Array:
	ensure_loaded()
	return _defs.keys()

## 生成一个这种可破坏物(数值 / 颜色 / 占地都套上表里的)。id 不在表里返回 null。
## 要在进场景树之前调用; 房间的等级 / 难度(Room 设置)也在这之后、add_child 之前
static func spawn(id: String) -> Breakable:
	ensure_loaded()
	var def := _find(id)
	if def == null:
		return null
	var b := Breakable.new()
	b.apply_def(def)
	return b
