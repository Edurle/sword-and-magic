class_name AudioDB
extends RefCounted
## 音频配置(data/audio.json)的读取、校验和查询: 默认的背景音乐和按事件名放的音效。只放数据, 不依赖场景节点;
## 放声音的是 autoload Sound(见 sound.gd), 音量在 Settings。
##
## 配置文件的结构:
##   bgm     默认的背景音乐, 按用在哪儿分: title 选人界面 / town 城镇(城镇自己没写 bgm 时用)/ dungeon 地牢(同左)。每一项是一段 music
##   sounds  音效: 事件名 -> 一段 sound。代码里按事件名放(Sound.play("hit")); 别的表里也能自己写一段 sound
##           (技能 / 普攻的段 / 怪物招的 sound、道具 / 可破坏物 / 陷阱 / 奇遇房事件的 sound), 没写才轮到这里的默认事件
##
## 一段 music(背景音乐): 一个路径 / [路径, ...](每次随机挑一个)/ 一个对象:
##   {"files": ["res://assets/audio/bgm/town.ogg"], "volume": 0, "fade": 1.0}
##     files      一个 / 几个音频文件(ogg / wav / mp3, Godot 导入的 AudioStream)
##     volume     可选: 音量的加减(分贝; 不写 0)
##     fade       可选: 换到这一首时交叉淡化几秒(>= 0; 不写 1.0)
##   背景音乐一律循环放(Sound 把流的循环打开)。城镇 / 地牢自己的 bgm 也是这一段 music 的写法, 地牢还能按房间挑(Art.parse_room_choice)
## 一段 sound(音效): 一个路径 / [路径, ...] / 一个对象:
##   {"files": ["res://assets/audio/sfx/hit.wav"], "volume": 0, "pitch": [0.95, 1.05], "gap": 0.05, "bus": "sfx"}
##     pitch      可选: 播放的速度(音调), 一个数或者 [最小, 最大] 每次随机(都 > 0; 不写 1 = 原调)
##     gap        可选: 同一个声音两次之间至少隔几秒(>= 0; 不写 0)。一帧里挨好几下的(打中一下)用它, 不然一帧里响好几声
##     bus        可选: 走哪条总线, sfx(不写时的默认)/ voice
##
## 事件名(代码里 Sound.play 放的; 配置里没写的事件名不放声音, 所以不配就是静音):
##   打斗      hit 打中了一下 / crit 暴击的那一下(替掉 hit)/ miss 没打中 /
##             hurt 人物挨了一下 / die 怪死了 / player_dead 人物倒下 / breakable_hit 打在可破坏物上 / breakable_break 可破坏物碎了 /
##             trap_fire 陷阱弹出来(陷阱自己没写 sound 的时候)/ trap_hit 陷阱伤了人物 / level_up 升级 / healed 回了血(增益技能)
##   动作      swing 挥了一下(普攻 / 跑攻, 这一段自己没写 sound)/ cast 放了技能(技能自己没写 sound)/ cast_fail 技能没放出来 /
##             potion 用了消耗品(道具自己没写 sound 的时候)/ pickup 捡了东西 / gold 捡了金币 / event 用了奇遇房的事件(事件自己没写 sound 的时候)/
##             room_clear 清空了房间 / dungeon_clear 通关 / door 进了地牢 / quest 任务接了 / 交了
##   界面      ui_click 点了按钮(UiKit.button 建的按钮都带)/ ui_error 点了没用的(奇遇房的事件没用成也是它)
## 想加一种: 代码里 Sound.play("名字") 放, 这里加一项(测试会查代码里放过的事件名表里都有)。开 / 关窗口、买卖、穿脱装备、换房间、
##            开 / 关增益这些现在没有声音, 要加的时候照这个来
##
## 校验: 文件不存在 / 读不出音频 / 键写错都记进 errors, 这一段当没写。读配置时按 errors 是否为空检查。

const PATH := "res://data/audio.json"
## 三条总线的名字(设置里音量的名字、配置里 bus 的写法都是它们; Sound 开局把它们建出来)
const BUSES := ["bgm", "sfx", "voice"]
## 一段 music / 一段 sound 各自能写的键(第一项 files 是"写成了对象"的标志)
const MUSIC_KEYS := ["files", "volume", "fade"]
const SOUND_KEYS := ["files", "volume", "pitch", "gap", "bus"]
## 换曲子默认交叉淡化几秒
const DEFAULT_FADE := 1.0

static var _bgm: Dictionary = {}      ## 用在哪儿(title / town / dungeon)-> 一段 music
static var _sounds: Dictionary = {}   ## 事件名 -> 一段 sound
## 路径 -> AudioStream(读不出来是 null)
static var _streams: Dictionary = {}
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
		push_warning("AudioDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_bgm.clear()
	_sounds.clear()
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

## 一个音频文件读进来的流(按路径缓存); 文件不存在 / 读不出音频是 null
static func stream(path: String) -> AudioStream:
	if not _streams.has(path):
		_streams[path] = load(path) as AudioStream if ResourceLoader.exists(path) else null
	return _streams[path]

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	_check_keys(data, ["bgm", "sounds"], "配置文件")
	_bgm.clear()
	_sounds.clear()
	var where := "配置文件的 bgm"
	var list = data.get("bgm", {})
	if list is Dictionary:
		for id in list:
			var music := parse_music(list[id], "%s 的 %s" % [where, str(id)], _fail)
			if not music.is_empty():
				_bgm[str(id)] = music
	else:
		_fail("%s 不是一个对象(用在哪儿 -> 一段 music): '%s'" % [where, str(list)])
	where = "配置文件的 sounds"
	list = data.get("sounds", {})
	if list is Dictionary:
		for id in list:
			var sound := parse_sound(list[id], "%s 的 %s" % [where, str(id)], _fail)
			if not sound.is_empty():
				_sounds[str(id)] = sound
	else:
		_fail("%s 不是一个对象(事件名 -> 一段 sound): '%s'" % [where, str(list)])

## 一段 music(背景音乐; 写法见文件头)整理成 {"files": [路径], "volume": 分贝, "fade": 秒}。写错了由 fail 报, 返回 {} = 当没写。
## 别的表里(城镇 / 地牢的 bgm)也用它
static func parse_music(raw: Variant, where: String, fail: Callable) -> Dictionary:
	return _parse_audio(raw, where, fail, true)

## 一段 sound(音效)整理成 {"files": [路径], "volume": 分贝, "pitch": Vector2(最小, 最大), "gap": 秒, "bus": 总线}。
## 写错了由 fail 报, 返回 {} = 当没写。别的表里(技能 / 怪物招 / 道具 ... 的 sound)也用它
static func parse_sound(raw: Variant, where: String, fail: Callable) -> Dictionary:
	return _parse_audio(raw, where, fail, false)

static func _parse_audio(raw: Variant, where: String, fail: Callable, music: bool) -> Dictionary:
	var keys: Array = MUSIC_KEYS if music else SOUND_KEYS
	var out: Dictionary = {"files": [], "volume": 0.0, "fade": DEFAULT_FADE, "pitch": Vector2.ONE, "gap": 0.0, "bus": "sfx"}
	var files: Variant = raw
	if raw is Dictionary:
		var d: Dictionary = raw
		_check_keys(d, keys, where)
		files = d.get("files", null)
		var volume = d.get("volume", 0.0)
		if _is_number(volume):
			out["volume"] = float(volume)
		else:
			fail.call("%s 的 volume 要是一个数(音量的加减, 分贝): '%s', 当没写" % [where, str(volume)])
		if music:
			var fade = d.get("fade", DEFAULT_FADE)
			if _is_number(fade) and float(fade) >= 0.0:
				out["fade"] = float(fade)
			else:
				fail.call("%s 的 fade 要是 >= 0 的数(换到这一首时交叉淡化几秒): '%s', 先按 %s 算" % [where, str(fade), str(DEFAULT_FADE)])
		else:
			var pitch = d.get("pitch", 1.0)
			if _is_number(pitch) and float(pitch) > 0.0:
				out["pitch"] = Vector2(float(pitch), float(pitch))
			elif pitch is Array and pitch.size() == 2 and _is_number(pitch[0]) and _is_number(pitch[1]) and float(pitch[0]) > 0.0 and float(pitch[1]) >= float(pitch[0]):
				out["pitch"] = Vector2(float(pitch[0]), float(pitch[1]))
			else:
				fail.call("%s 的 pitch 要是大于 0 的数, 或者 [最小, 最大](都 > 0, 每次随机): '%s', 先按原调算" % [where, str(pitch)])
			var gap = d.get("gap", 0.0)
			if _is_number(gap) and float(gap) >= 0.0:
				out["gap"] = float(gap)
			else:
				fail.call("%s 的 gap 要是 >= 0 的数(同一个声音两次之间至少隔几秒): '%s', 当没写" % [where, str(gap)])
			var bus = d.get("bus", "sfx")
			if bus is String and (bus == "sfx" or bus == "voice"):
				out["bus"] = bus
			else:
				fail.call("%s 的 bus 只能是 sfx / voice: '%s', 先按 sfx 算" % [where, str(bus)])
	if not (files is String) and not (files is Array):
		fail.call("%s 要是一段路径 / [路径, ...] / 一个对象(files / volume ...): '%s'" % [where, str(raw)])
		return {}
	var list: Array = [files] if files is String else files
	var paths: Array = []
	for i in list.size():
		var p = list[i]
		if not (p is String) or stream(p) == null:
			fail.call("%s 的第 %d 个文件读不出音频(ogg / wav / mp3, Godot 导入过的): '%s', 这一个不要" % [where, i, str(p)])
		else:
			paths.append(p)
	if paths.is_empty():
		return {}
	out["files"] = paths
	return out

# ---------------------------------------------------------------- 查询
## 用在哪儿的一段背景音乐(audio.json 的 bgm: title / town / dungeon); 没配返回 {}
static func bgm(id: String) -> Dictionary:
	ensure_loaded()
	return _bgm.get(id, {})

## 事件名这一段音效(audio.json 的 sounds); 没配返回 {}(不放声音)
static func sound(id: String) -> Dictionary:
	ensure_loaded()
	return _sounds.get(id, {})

static func has_sound(id: String) -> bool:
	ensure_loaded()
	return _sounds.has(id)

## 配置里的全部事件名(测试 / 文档用)
static func sound_ids() -> Array:
	ensure_loaded()
	return _sounds.keys()
