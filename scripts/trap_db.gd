class_name TrapDB
extends RefCounted
## 陷阱表(data/traps.json)的读取、校验、查询和生成(任务 44)。只放数据, 不依赖场景节点; 规则在 Trap(节点)。
## 陷阱(和 DNF 地牢里的地刺一样): 房间里的东西, 到了时候 / 被人物踩上去就弹出来伤人。哪个地牢摆哪些在地牢的配置里
## (data/world.json 的 traps / trap_count, 见 WorldDB), 摆在哪儿由 Room 决定。它不是怪: 不计入清房、不挡路。
##
## 配置文件的结构:
##   traps  每种陷阱一份, 每个:
##       {"id": "spike_trap", "name": "Spike Trap", "trigger": "periodic", "interval": 3.0, "warn": 0.6, "active": 0.5,
##        "size": [197, 71], "damage": 10, "per_level": 2, "stun": 0.4,
##        "visual": {"armed": "res://assets/traps/spike_plate.png", "fire": {"sheet": "res://assets/traps/spikes.png", "frame": [72, 40]}},
##        "sound": "res://assets/audio/sfx/spike.wav"}
##     id         必填, 不能重复
##     name       可选: 名字(英文原文, 翻译键; 只在调试绘制里写着), 不写 = id
##     trigger    可选: periodic(到时候就弹, 默认)/ pressure(人物这一边的实体踩上去才弹)
##     interval   可选: 秒(> 0, 不写 3)。periodic = 一个周期多长; pressure = 弹完之后多久才重新待机
##     warn       可选: 弹出来之前先亮几秒(>= 0, 不写 0.5)。warn + active 不能超过 interval, 超了先把 warn 缩短
##     active     可选: 弹出来伤人持续几秒(> 0, 不写 0.5)。一次弹出里每个目标只伤一下
##     size       必填: 伤人的范围 [宽, 纵深](像素, 都 > 0): 人物这一边的实体脚底的受击圆碰到范围的就算(任务 75, 踩到一点点边也算; 规则在 Trap._touches), 不看格
##     damage     可选: 1 级的地牢里伤多少血(>= 0, 不写 10); 按人物的物理防御减免(200 / (200 + 防御), 同怪打人)
##     per_level  可选: 地牢每比 1 级高一级多伤几点(>= 0, 不写 0); 难度的 damage 倍率照乘
##     launch     可选: 伤了那一下把人击飞多高(> 0 才飞; 飞了落地按默认时间倒地), 不写不飞
##     down       可选: 伤了那一下让人倒地几秒(>= 0, 不写 0 = 不倒)
##     stun       可选: 伤了那一下的硬直几秒(>= 0, 不写 0.3)
##     visual     可选: 画面, 按状态写(armed 待机 / warn 要弹了 / fire 弹着), 每个状态一段 visual(写法见 Art 的文件头):
##                锚点默认是 bottom, 画面的底边中点立在范围的中心上(图要连着前面的地面一起画, 让刺看着是从范围里伸出来的);
##                没写的状态用待机那个, 待机也没写 = 程序画的一块铁板(弹着的时候从里面伸出尖刺)。Spine 也在这里接(见 Art)
##     sound      可选: 弹出来时的音效(一段 sound, 写法见 AudioDB); 不写 = audio.json 里 trap_fire 那一段
##
##     environment 可选: poison / lava / oil / burn / blast，场景破坏 bell / shards / rubble。环境机关对双方起效，交给 EnvironmentTrap。
##                pulse 每跳秒数，0 为一次性爆发。enemy_hp 每跳扣小怪最大生命百分比(0～100)，玩家仍用 damage。
##                地面油迹可写 slow(0～1) 和 ignites(指向 burn)。罐子/桶产生的机关生效一次，用完收掉。
## 常规陷阱伤人的规矩见 Trap: 只伤人物这一边的实体(人物 / 召唤物), 怪不踩陷阱; 不掷命中、不暴击、不算"打中"。
## 生成一种陷阱用 spawn(id): 不要直接实例化。
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

const PATH := "res://data/traps.json"

## id -> TrapDef, 按配置里的顺序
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
		push_warning("TrapDB: " + e)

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

## 一个 >= low 的数; 写坏了记一条错误并返回 fallback。unit 是报错时对它的叫法(秒 / 像素 / 点)
static func _number(v, where: String, low: float, fallback: float, unit: String) -> float:
	if _is_number(v) and float(v) >= low:
		return float(v)
	_fail("%s 要是一个%s的数(%s): '%s', 先按 %s 算" % [where, " > 0" if low > 0.0 else " >= 0", unit, str(v), str(fallback)])
	return fallback

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	_check_keys(data, ["traps"], "配置文件")
	_defs.clear()
	var list = data.get("traps", [])
	if not (list is Array):
		_fail("配置文件的 traps 不是一个数组: '%s'" % str(list))
		return
	for v in list:
		if not (v is Dictionary):
			_fail("traps 里的一项不是一个对象: %s" % str(v))
			continue
		var d := _parse_trap(v)
		if d != null:
			_defs[d.id] = d
	for d: TrapDef in _defs.values():
		if d.ignites != "" and (d.environment != "oil" or not _defs.has(d.ignites) or _defs[d.ignites].environment != "burn"):
			_fail("陷阱 '%s' 的 ignites 只能从油迹指向燃油" % d.id)
			d.ignites = ""

## 一种陷阱。没有 id / id 重复 / 没写范围返回 null(这一种不要了); 别的字段写坏了换成能用的值
static func _parse_trap(raw: Dictionary) -> TrapDef:
	var id := str(raw.get("id", ""))
	if id == "":
		_fail("traps 里的一项要有 id: %s" % str(raw))
		return null
	if _defs.has(id):
		_fail("陷阱 '%s': id 重复了, 这一种不要了" % id)
		return null
	var where := "陷阱 '%s'" % id
	_check_keys(raw, ["id", "name", "trigger", "interval", "warn", "active", "size", "damage", "per_level", "launch", "down", "stun", "visual", "sound", "environment", "hint", "pulse", "enemy_hp", "slow", "ignites"], where)
	var d := TrapDef.new()
	d.id = id
	if raw.has("environment"):
		if not TrapDef.ELEMENTS.has(raw.environment):
			_fail("%s 的 environment 不是有效的环境机关" % where)
			return null
		d.environment = raw.environment
		d.hint = str(raw.get("hint", ""))
		d.pulse = _number(raw.get("pulse", 0), where + " pulse", 0, 0, "秒")
		d.enemy_hp = _number(raw.get("enemy_hp", 0), where + " enemy_hp", 0, 0, "百分比")
		d.slow = _number(raw.get("slow", 0), where + " slow", 0, 0, "比例")
		d.ignites = str(raw.get("ignites", ""))
		if d.enemy_hp > 100.0 or d.slow > 1.0:
			_fail("%s 的 enemy_hp 上限 100、slow 上限 1" % where)
			return null
	var name = raw.get("name", id)
	if name is String and str(name) != "":
		d.display_name = str(name)
	else:
		_fail("%s 的 name 要是一段文字: '%s', 先按 id 算" % [where, str(name)])
		d.display_name = id
	var trigger := str(raw.get("trigger", "periodic"))
	if TrapDef.TRIGGER_NAMES.has(trigger):
		d.trigger = TrapDef.TRIGGER_NAMES.find(trigger) as TrapDef.Trigger
	else:
		_fail("%s 的 trigger 只能是 %s 里的一个: '%s', 先按 periodic 算" % [where, str(TrapDef.TRIGGER_NAMES), trigger])
	var size = raw.get("size")
	if size is Array and size.size() == 2 and _is_number(size[0]) and _is_number(size[1]) and float(size[0]) > 0.0 and float(size[1]) > 0.0:
		d.size = Vector2(float(size[0]), float(size[1]))
	else:
		_fail("%s 的 size 要是 [宽, 纵深], 两个都是大于 0 的数(伤人的范围, 像素; 必写): '%s', 这一种不要了" % [where, str(size)])
		return null
	d.interval = _number(raw.get("interval", d.interval), "%s 的 interval" % where, 0.01, d.interval, "秒")
	d.warn = _number(raw.get("warn", d.warn), "%s 的 warn" % where, 0.0, d.warn, "秒")
	d.active = _number(raw.get("active", d.active), "%s 的 active" % where, 0.01, d.active, "秒")
	if d.warn + d.active > d.interval:
		_fail("%s: warn + active(%.2f + %.2f)超过了 interval(%.2f): 一个周期里弹完还得待机一会儿, 先把 warn 缩到 %.2f" % [where, d.warn, d.active, d.interval, d.interval - d.active])
		d.warn = maxf(0.0, d.interval - d.active)
	if d.environment == "relay" and (d.pulse <= 0 or not is_equal_approx(d.active, d.pulse * 3.0)):
		_fail("%s 的逐格雷轨需要三段等长的放电时间" % where)
		return null
	d.damage = _number(raw.get("damage", d.damage), "%s 的 damage" % where, 0.0, d.damage, "点血")
	d.per_level = _number(raw.get("per_level", d.per_level), "%s 的 per_level" % where, 0.0, d.per_level, "点血")
	d.launch = _number(raw.get("launch", 0.0), "%s 的 launch" % where, 0.0, 0.0, "像素 / 秒")
	d.down = _number(raw.get("down", 0.0), "%s 的 down" % where, 0.0, 0.0, "秒")
	d.stun = _number(raw.get("stun", d.stun), "%s 的 stun" % where, 0.0, d.stun, "秒")
	if raw.has("visual"):
		d.visual = _parse_visual(raw["visual"], where)
	if raw.has("sound"):
		d.sound = AudioDB.parse_sound(raw["sound"], "%s 的 sound" % where, _fail)
	# 伤人那一下只拿击飞 / 倒地 / 硬直: 伤害另算(TrapDef.base_damage), 不击退(人站在刺上被推开反而躲开了)、不顿帧
	d.hit = AttackDef.make({"knockback": 0.0, "launch": d.launch, "down": d.down, "stun": d.stun, "hitstop": 0.0})
	return d

## 按状态的画面: 只认 armed / warn / fire 三个键, 每个一段 visual
static func _parse_visual(raw: Variant, where: String) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		_fail("%s 的 visual 要是一个对象(armed / warn / fire -> 一段 visual): '%s', 当没写" % [where, str(raw)])
		return out
	_check_keys(raw, TrapDef.STATES, "%s 的 visual" % where)
	for k in raw:
		if not TrapDef.STATES.has(str(k)):
			continue   # 不认识的状态上面报过了: 不收(收了会是一个没有画面的画面节点, 陷阱就看不见了)
		var spec := Art.parse(raw[k], "%s 的 visual.%s" % [where, str(k)], _fail)
		if not spec.is_empty():
			out[str(k)] = spec
	return out

# ---------------------------------------------------------------- 查询
## 只查已经读进来的数据, 不去读文件
static func _find(id: String) -> TrapDef:
	return _defs.get(id)

static func has(id: String) -> bool:
	ensure_loaded()
	return _defs.has(id)

## 按 id 找一种陷阱; 没有返回 null
static func trap(id: String) -> TrapDef:
	ensure_loaded()
	return _find(id)

## 全部种类的 id, 按配置里的顺序
static func ids() -> Array:
	ensure_loaded()
	return _defs.keys()

## 生成一个这种陷阱(定义套上了, 等级 / 难度 / 场地由 Room 摆的时候设)。id 不在表里返回 null
static func spawn(id: String) -> Trap:
	ensure_loaded()
	var def := _find(id)
	if def == null:
		return null
	var t: Trap
	if def.environment in TrapDef.TERRAIN:
		t = RegionalTerrain.new()
	elif def.environment != "":
		t = EnvironmentTrap.new()
	else:
		t = Trap.new()
	t.def = def
	return t
