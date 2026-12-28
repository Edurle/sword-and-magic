class_name Settings
extends RefCounted
## 玩家的设置(和 DNF 的游戏设置一样): 几个开关、三条音量和按键绑定。只放数据和规则, 不依赖场景节点。
## 按安装记在设置文件 save_path 里(和语言选择 [locale]、窗口位置 [windows] 是同一个文件), 懒加载: 第一次用到的时候读文件、把按键套上去。
##
## 设置文件的三段:
##   [options]  开关, 一项一个键: commands(技能指令输入, 关了指令对不上号、那几个键退回原本的功能) / confirm_sell(卖稀有及以上的东西先确认) /
##              status_panel(地牢里右上角的状态面板——分格 / 命中统计 / 命中规则 / 小地图那一块, 关了整块收起来; 热键 toggle_status_panel 翻它, 默认 F3);
##              hit_shake(命中震动) / background_parallax(背景视差，关闭时背景跟地面同步移动)。不写 = 默认(OPTIONS, 都是开)
##   [volume]   音量(任务 44), 一条总线一个键: bgm(背景音乐)/ sfx(音效)/ voice(配音), 0 ~ 100; 不写 = 100。
##              套到总线上是 Sound 的事(Settings.set_volume 之后调 Sound.apply_volumes)
##   [keys]     按键, 能改键的动作一项一个: 动作 = [第 1 格的键, 第 2 格的键](物理键码, 0 = 那一格空着); 不写的动作 = 默认
##
## 规则:
##   - 默认的按键 = project.godot 的 [input] 里绑的那一套, 第一次加载的时候从 InputMap 记下来(只记一次, 之后测试 / 玩家改过的不算默认)。
##     玩家改过的套到 InputMap 上(action_erase_events + action_add_event): 之后游戏里读到的都是套完之后的——人物轮询的 Input、
##     界面的 _unhandled_input、SkillDB.action_key 读的键帽
##   - 每个动作 SLOTS 格键位, 至少留一个键: 清掉最后一个键、把别的动作唯一的键换走, 都不做(bind / clear_slot 返回失败)
##   - 冲突 = 交换: 把一个键绑到 A, 它原本在 B 的某一格 -> B 的那一格换成 A 这一格原来的键(A 这一格原来是空的, B 的那一格就空着)。
##     同一个动作的两格对调
##   - 写坏的当没写(设置文件是玩家的, 尺度同存档: 修到能玩, 不往日志里打警告): 不是布尔的开关、不是两个合法键码的 / 两格都空的 / 表里没有的动作
##   - 改了任何一项都写盘(先写临时文件再改名, 见 write_config), 并让界面把文字重写一遍(键帽写在文字里, 走 I18n 换语言的那套 retranslate)
##   - 开关和按键怎么用见各自的说明: commands 在 Player._command_skill, confirm_sell 在 ShopUI._sell, status_panel 在 HUD._yield_to_windows
##     (翻它的热键在 main.gd 的 _unhandled_input, 只在地牢里有用), 按键全在 InputMap 里
##
## 想加一个能改键的按键: project.godot 的 [input] 里加动作, ACTIONS 里加一行(顺序就是设置窗口里按键那一页的顺序), 界面里用 Input.is_action_...。
## 引擎内置的动作(ui_*: Esc / Enter / 上下)不在这里: Esc 一直是系统菜单

## 设置文件。测试和截图脚本换成它们自己的, 不动玩家真正的设置
static var save_path := "user://settings.cfg"
const SECTION_OPTIONS := "options"
const SECTION_KEYS := "keys"
const SECTION_VOLUME := "volume"
## 三条总线的名字: 背景音乐 / 音效 / 配音(音量的键; 音频配置里的 bus、Sound 建的总线都是这些名字)
const BUSES := ["bgm", "sfx", "voice"]
## 音量不写时的值(0 ~ 100)
const DEFAULT_VOLUME := 100.0
## 每个动作有几格键位(和 DNF 的两套键一样: 移动默认是 WASD + 方向键, 其余的只用第一格)
const SLOTS := 2
## 能改键的动作(= project.godot 的 [input] 里自己的动作, 测试会比对)和它们在设置窗口里的名字(英文原文, 翻译键)。
## 从左到右、从上到下就是按键那一页的顺序(设置窗口一排三个)
const ACTIONS := [
	["move_up", "Move up"], ["move_down", "Move down"], ["move_left", "Move left"],
	["move_right", "Move right"], ["attack", "Attack"], ["heavy_attack", "Heavy attack"],
	["jump", "Jump"], ["skill_1", "Skill 1"], ["skill_2", "Skill 2"], ["skill_3", "Skill 3"],
	["skill_4", "Skill 4"], ["skill_5", "Skill 5"], ["skill_6", "Skill 6"],
	["pick_up", "Pick up"], ["quick_1", "Quick item 1"], ["quick_2", "Quick item 2"],
	["quick_3", "Quick item 3"], ["quick_4", "Quick item 4"], ["quick_5", "Quick item 5"],
	["quick_6", "Quick item 6"], ["toggle_inventory", "Inventory"], ["toggle_skills", "Skills"],
	["toggle_character", "Character"], ["toggle_quests", "Quests"], ["toggle_world_map", "World map"], ["back_to_town", "Back to town"],
	["reset", "Play again"], ["toggle_debug", "Debug draw"], ["switch_language", "Language"], ["toggle_status_panel", "Status panel"],
	["defend", "Guard / evade / recover"],
]
## 开关和它们的默认值。status_panel = 地牢里右上角的状态面板开不开(任务 60: 默认开着, 玩家嫌它挡画面可以用热键 / 选项窗口里的开关收起来)
const OPTIONS := {"commands": true, "confirm_sell": true, "status_panel": true, "hit_shake": true, "background_parallax": true}
static var _loaded := false
## 默认的按键(动作 -> 每一格的键码), 第一次加载时记下, 之后不变
static var _defaults: Dictionary = {}
## 现在的按键(动作 -> 每一格的键码)
static var _keys: Dictionary = {}
## 现在的开关(名字 -> true / false)
static var _values: Dictionary = {}
## 现在的音量(总线的名字 -> 0 ~ 100)
static var _volumes: Dictionary = {}

## 第一次用到的时候: 记下默认的按键, 读设置文件, 把按键套到 InputMap 上。读过了就什么都不做
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	if _defaults.is_empty():
		_defaults = _keys_in_map()
	_keys.clear()
	for action in _defaults:
		_keys[action] = (_defaults[action] as PackedInt32Array).duplicate()
	_values.clear()
	for name in OPTIONS:
		_values[name] = OPTIONS[name]
	_volumes.clear()
	for bus in BUSES:
		_volumes[bus] = DEFAULT_VOLUME
	var cfg := ConfigFile.new()
	if cfg.load(save_path) == OK:
		_read_options(cfg)
		_read_volumes(cfg)
		_read_keys(cfg)
	_apply()

## 清空。测试里改过设置之后用它, 下一次查询重新读文件、按键和开关重新从默认起(默认的那一份留着)
static func _reset() -> void:
	_loaded = false

# ---------------------------------------------------------------- 开关
## 名字这个开关开没开(表里没有的名字是 false)
static func option(name: String) -> bool:
	ensure_loaded()
	return bool(_values.get(name, false)) if OPTIONS.has(name) else false

## 把名字这个开关设成 value 并写盘
static func set_option(name: String, value: bool) -> void:
	ensure_loaded()
	if not OPTIONS.has(name):
		return
	var old: bool = _values.get(name, false)
	_values[name] = value
	if old != value:
		_store(SECTION_OPTIONS, name, value)
		_changed()

# ---------------------------------------------------------------- 按键
## action 每一格的键码(按格子的顺序; 空着的是 KEY_NONE)。没有这个动作时是空的
static func keys_of(action: String) -> PackedInt32Array:
	ensure_loaded()
	return (_keys[action] as PackedInt32Array).duplicate() if _keys.has(action) else PackedInt32Array()

## action 第一格的键(空着就是第二格), 技能栏 / 说明里写的是它。能改键的表里没有的动作(引擎内置的 ui_*)现问 InputMap; 没有键是 KEY_NONE
static func primary_key(action: String) -> int:
	ensure_loaded()
	if _keys.has(action):
		var k: PackedInt32Array = _keys[action]
		return int(k[0]) if k[0] != KEY_NONE else int(k[1])
	if InputMap.has_action(action):
		for e in InputMap.action_get_events(action):
			if e is InputEventKey:
				return keycode_of(e as InputEventKey)
	return KEY_NONE

## 一个按键事件绑的是哪个键: 物理键码(按的是键的位置), 没有的话是键码
static func keycode_of(e: InputEventKey) -> int:
	return e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode

## 键码合不合法: KEY_NONE(空格位), 或者写出来是个键名、名字转回去还是这个码(不认识的码 OS.get_keycode_string 不返回空串, 返回乱码)
static func valid_code(code: int) -> bool:
	return code == KEY_NONE or (code > 0 and OS.find_keycode_from_string(OS.get_keycode_string(code)) == code)

## 一个键显示出来的名字: 方向键写成箭头, 别的用键名(表里有的翻译: 空格 / 回车 / Esc; 单字母、数字、F1 ~ F12 不用翻)。KEY_NONE 是 ""
static func key_text(code: int) -> String:
	match code:
		KEY_NONE:
			return ""
		KEY_UP:
			return "↑"
		KEY_DOWN:
			return "↓"
		KEY_LEFT:
			return "←"
		KEY_RIGHT:
			return "→"
	return I18n.t(OS.get_keycode_string(code))

## 把键绑到 action 的第 slot 格(见文件头的规则)。返回 {"ok": 绑上了没有(这一格本来就是它也算绑上), "taken": 被换走键的那个动作}。
## 没绑上的有两种: 这个键在别的动作那儿是仅剩的一个键, 换走它就没键可用; code 是 KEY_NONE(清键是 clear_slot 的事——从这里进来的话
## 每个动作空着的格子都算"冲突", 会被填上换下来的键)。taken 是 "": 没有别的动作用这个键, 或者只是同一个动作的两格对调——
## 界面拿它写状态行
static func bind(action: String, slot: int, code: int) -> Dictionary:
	ensure_loaded()
	if not _keys.has(action) or slot < 0 or slot >= SLOTS or code == KEY_NONE or not valid_code(code):
		return {"ok": false, "taken": ""}
	var mine := keys_of(action)
	if mine[slot] == code:
		return {"ok": true, "taken": ""}
	var old := int(mine[slot])
	# 这个键现在在哪几格: 先都找出来、看换不换得动, 再动手
	var conflicts: Array = []
	for other: String in _keys:
		var k: PackedInt32Array = _keys[other]
		for s in SLOTS:
			if k[s] == code:
				conflicts.append([other, s])
	var taken := ""
	for c in conflicts:
		if c[0] != action and old == KEY_NONE and _count(_keys[c[0]]) <= 1:
			return {"ok": false, "taken": ""}   # 那个动作只剩这一个键了: 换走它就没键可用
		if c[0] != action:
			taken = c[0]
	for c in conflicts:
		if c[0] == action:
			mine[c[1]] = old   # 同一个动作的两格对调: 改在 mine 上, 下面整个存回去
		else:
			var k: PackedInt32Array = (_keys[c[0]] as PackedInt32Array).duplicate()
			k[c[1]] = old
			_keys[c[0]] = k
	mine[slot] = code
	_keys[action] = mine
	_apply()
	_store_keys()
	_changed()
	return {"ok": true, "taken": taken}

## 清掉 action 的第 slot 格(这一格本来就空着也算清掉了)。它只剩这一个键、或者动作 / 格不存在的时候不清, 返回 false
static func clear_slot(action: String, slot: int) -> bool:
	ensure_loaded()
	if not _keys.has(action) or slot < 0 or slot >= SLOTS:
		return false
	var mine := keys_of(action)
	if mine[slot] == KEY_NONE:
		return true
	if _count(mine) <= 1:
		return false
	mine[slot] = KEY_NONE
	_keys[action] = mine
	_apply()
	_store_keys()
	_changed()
	return true

## 按键全部回到默认(project.godot 的那一套)并写盘
static func reset_keys() -> void:
	ensure_loaded()
	_keys.clear()
	for action in _defaults:
		_keys[action] = (_defaults[action] as PackedInt32Array).duplicate()
	_apply()
	_store_keys()
	_changed()

## 开关和音量全部回到默认并写盘
static func reset_options() -> void:
	ensure_loaded()
	var changed := false
	for name in OPTIONS:
		if _values.get(name) != OPTIONS[name]:
			_values[name] = OPTIONS[name]
			_store(SECTION_OPTIONS, name, OPTIONS[name])
			changed = true
	for bus in BUSES:
		if _volumes.get(bus) != DEFAULT_VOLUME:
			_volumes[bus] = DEFAULT_VOLUME
			_store(SECTION_VOLUME, bus, DEFAULT_VOLUME)
			changed = true
	if changed:
		_changed()

# ---------------------------------------------------------------- 音量
## 一条总线(BUSES 里的)的音量, 0 ~ 100
static func volume(bus: String) -> float:
	ensure_loaded()
	return float(_volumes.get(bus, DEFAULT_VOLUME)) if BUSES.has(bus) else DEFAULT_VOLUME

## 把一条总线的音量设成 percent(0 ~ 100, 夹进来)并写盘(persist = false 只记着不写盘: 界面拖滑块的时候每一步都来一次,
## 松手再写, 见 store_volumes)。套到总线上由 Sound.apply_volumes 做(界面改了之后调它)
static func set_volume(bus: String, percent: float, persist := true) -> void:
	ensure_loaded()
	if not BUSES.has(bus):
		return
	percent = clampf(percent, 0.0, 100.0)
	if _volumes.get(bus) == percent:
		return
	_volumes[bus] = percent
	if persist:
		_store(SECTION_VOLUME, bus, percent)
	_changed()

## 把记着的音量写盘(拖滑块松手的时候 / 关系统菜单的时候)
static func store_volumes() -> void:
	for bus: String in _volumes:
		_store(SECTION_VOLUME, bus, _volumes[bus])

## 几格里绑着键
static func _count(k: PackedInt32Array) -> int:
	return SLOTS - k.count(KEY_NONE)

## InputMap 里现在绑的按键(动作 -> 每一格的键码), 一个动作最多记 SLOTS 个
static func _keys_in_map() -> Dictionary:
	var out := {}
	for entry: Array in ACTIONS:
		var codes := PackedInt32Array()
		codes.resize(SLOTS)
		codes.fill(KEY_NONE)
		if InputMap.has_action(entry[0]):
			for e in InputMap.action_get_events(entry[0]):
				if e is InputEventKey and _count(codes) < SLOTS:
					codes[_count(codes)] = keycode_of(e as InputEventKey)   # 下一格空着的
		out[entry[0]] = codes
	return out

## 把现在的按键套到 InputMap 上
static func _apply() -> void:
	for action: String in _keys:
		if not InputMap.has_action(action):
			continue
		InputMap.action_erase_events(action)
		for code in _keys[action]:
			if code != KEY_NONE:
				var e := InputEventKey.new()
				e.physical_keycode = code
				InputMap.action_add_event(action, e)

## 读开关: 不是布尔的不收
static func _read_options(cfg: ConfigFile) -> void:
	if not cfg.has_section(SECTION_OPTIONS):
		return
	for name in OPTIONS:
		var v: Variant = cfg.get_value(SECTION_OPTIONS, name, "")   # 默认值不能是 null: 引擎把它当成"没给默认值", 少一项就报一条 ERROR
		if v is bool:
			_values[name] = v

## 读音量: 不是 0 ~ 100 里的数的不收
static func _read_volumes(cfg: ConfigFile) -> void:
	if not cfg.has_section(SECTION_VOLUME):
		return
	for bus in BUSES:
		var v: Variant = cfg.get_value(SECTION_VOLUME, bus, "")   # 默认值不能是 null(同 _read_options)
		if not (v is bool) and (v is int or v is float) and is_finite(float(v)) and float(v) >= 0.0 and float(v) <= 100.0:
			_volumes[bus] = float(v)

## 读按键: 一项要是"两个合法的键码、两格不是同一个键"(两格都空着也算同一个), 不然这个动作用默认
static func _read_keys(cfg: ConfigFile) -> void:
	if not cfg.has_section(SECTION_KEYS):
		return
	for action: String in _keys:
		var v: Variant = cfg.get_value(SECTION_KEYS, action, "")
		if not (v is Array) or (v as Array).size() != SLOTS:
			continue
		var codes := PackedInt32Array()
		for item in v:
			if not (item is int) or not valid_code(item):
				codes = PackedInt32Array()
				break
			codes.append(item)
		if codes.is_empty() or codes[0] == codes[1]:
			continue
		_keys[action] = codes

	# 旧设置可能已把防御默认键绑给别的动作。保留原操作，优先借用空出来的默认键。
	if not cfg.has_section_key(SECTION_KEYS, "defend"):
		var used := {}
		for action: String in _keys:
			if action != "defend":
				for code in _keys[action]:
					used[code] = true
		if used.has(_defaults.defend[0]):
			var choices := []
			for action: String in _defaults:
				choices.append(_defaults[action][0])
			for code in choices + range(KEY_A, KEY_Z + 1) + range(KEY_0, KEY_9 + 1):
				if code != KEY_NONE and not used.has(code):
					_keys.defend = PackedInt32Array([code, KEY_NONE])
					break

## 把现在的按键全部写进设置文件
static func _store_keys() -> void:
	for action: String in _keys:
		_store(SECTION_KEYS, action, Array(_keys[action]))

## 往设置文件里写一项(先读一遍: 别的段留着)
static func _store(section: String, key: String, value: Variant) -> void:
	var cfg := ConfigFile.new()
	cfg.load(save_path)
	cfg.set_value(section, key, value)
	write_config(cfg, save_path)

## 把设置文件 cfg 写到 path(语言选择 I18n._save、窗口位置 UIWindow._edit 也走这里): 先写临时文件再改名(同 SaveDB.write),
## 写到一半崩了 / 断电了不会留下半截文件、丢掉记着的按键和语言。返回写没写成; 不成就报一条
static func write_config(cfg: ConfigFile, path: String) -> bool:
	var tmp := path + ".tmp"
	var err := cfg.save(tmp)
	if err == OK:
		err = DirAccess.rename_absolute(tmp, path)
	if err != OK:
		push_warning("Settings: 写不了设置文件 %s(%d)" % [path, err])
		return false
	return true

## 改了一项: 界面把文字重写一遍(说明面板 / 技能栏 / 快捷栏里的键帽, 说明面板里讲指令的那一行)
static func _changed() -> void:
	I18n.refresh_texts()
