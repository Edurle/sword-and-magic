class_name FxDB
extends RefCounted
## 特效表(data/fx.json)的读取、校验和查询(任务 44): 按名字放的通用特效——打中 / 挥砍 / 放技能 / 升级 / 可破坏物碎了 ...。
## 只放数据, 不依赖场景节点; 放特效的是 main.gd(按事件挑: 自己配了的用自己配的, 没配才轮到这里, 都没有用程序画的占位)。
##
## 配置文件的结构:
##   effects  名字 -> 一段特效(ArtFx.parse 整理过的: 一个 visual——图 / 序列帧 / Spine / 粒子场景——再能写 time / facing, 写法见 ArtFx)
##       {"effects": {"hit": {"sheet": "res://assets/fx/spark.png", "frame": [48, 48], "fps": 20, "facing": true},
##                    "level_up": "res://assets/fx/glow.png"}}
##     序列帧 / Spine 不循环的播完自己没; 图 / 循环的活 time 秒(不写 0.4), 最后淡出; 粒子场景(time 不写 = 等它喷完)
##
## 名字(代码里按事件放的; 配置里没写的名字不放, 退回程序画的占位):
##   swing       人物挥了一下(普攻 / 跑攻的近身判定放出去的时候): 放在人物身上, 跟着朝向翻; 这一段自己写了 fx / 技能写了 fx.cast 的不放
##   cast        放了一个技能(技能自己没写 fx.cast): 放在人物脚底
##   hit / crit  打中了 / 暴击的那一下(这一段自己没写 fx.hit): 放在打中的地方
##   miss        没打中(和 DNF 的 Miss 一样): 放在目标身上
##   die         一个实体死了: 放在它站的地方
##   level_up    升级: 放在人物脚底
##   break       可破坏物碎了(它自己没写 visual.break): 放在它站的地方
##   trap_fire   陷阱弹出来: 放在陷阱范围的中心
##
## 别的表里自己配的比特效表优先: 技能的 fx.cast / fx.hit、判定段(技能的 hits / 普攻的段 / 怪物的招)的 fx、可破坏物 visual 的 break。
## 技能表用 "@名字" 引用这里已经校验过的条目。只允许技能表向这里引用，effects 内不递归引用。
## 想加一种通用特效: 往 effects 里加一项, 代码里 FxDB.spawn(层, 位置, "名字") 放。
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

const PATH := "res://data/fx.json"

## 名字 -> 一段特效
static var _effects: Dictionary = {}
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
		push_warning("FxDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_effects.clear()
	errors = PackedStringArray()
	_loaded = false

## 字典里有没有不认识的键(拼错字段名时不会被悄悄忽略)
static func _check_keys(raw: Dictionary, allowed: Array, where: String) -> void:
	for k in raw:
		if not allowed.has(k):
			_fail("%s 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(allowed)])

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	_check_keys(data, ["effects"], "配置文件")
	_effects.clear()
	var list = data.get("effects", {})
	if not (list is Dictionary):
		_fail("配置文件的 effects 不是一个对象(名字 -> 一段特效): '%s'" % str(list))
		return
	for id in list:
		var where := "特效 '%s'" % str(id)
		if str(id) == "":
			_fail("effects 里的一项要有名字(代码里按它放): %s" % str(list[id]))
			continue
		var spec := ArtFx.parse(list[id], where, _fail)
		if not spec.is_empty():
			_effects[str(id)] = spec

# ---------------------------------------------------------------- 查询 / 放
## 技能表上的特效允许写引用，原有的资源路径和内联特效照常解析。
static func resolve(raw: Variant, where: String, fail: Callable) -> Dictionary:
	if raw is String and raw.begins_with("@"):
		var spec := effect(raw.substr(1))
		if spec.is_empty():
			fail.call("%s 引用了不存在的特效 %s" % [where, raw])
		return spec
	return ArtFx.parse(raw, where, fail)

## 叫这个名字的特效(ArtFx.parse 整理过的); 没配返回 {}
static func effect(id: String) -> Dictionary:
	ensure_loaded()
	return _effects.get(id, {})

static func has(id: String) -> bool:
	ensure_loaded()
	return _effects.has(id)

## 配置里的全部名字(测试 / 文档用)
static func ids() -> Array:
	ensure_loaded()
	return _effects.keys()

## 在 layer 里 pos 处放叫 id 的特效(跟着 facing 左右翻的才翻); 没配这一种返回 null, 什么都不放
static func spawn(layer: Node, pos: Vector2, id: String, facing := 1) -> ArtFx:
	var spec := effect(id)
	if spec.is_empty():
		return null
	return ArtFx.spawn(layer, pos, spec, facing)
