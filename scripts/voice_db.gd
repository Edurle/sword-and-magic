class_name VoiceDB
extends RefCounted
## 配音表(data/voices.json)的读取、校验和查询: 台词 id -> 每种语言一个音频文件(角色配音, 多语言)。只放数据; 放的是 Sound.voice。
##
## 配置文件的结构:
##   fallback  可选: 当前语言没有这句台词时退回哪种语言的(语言的代码, 不写 en)
##   volume    可选: 配音整体加减多少分贝(不写 0)
##   voices    台词: id -> {语言的代码: 音频文件}。语言的代码同 data/i18n/languages.json 的 id(en / zh_CN ...)
##
## 台词 id 可以带 "@职业": "level_up@berserker" = 狂战士这一档职业的人物说的, 盖过不带 @ 的 "level_up"。
## 职业是职业表 classes.json 的 id: 按职业链从人物现在的那一档往基础职业找(JobDB.line), 最近的那一档优先; 都没有再用不带 @ 的。
##
## 代码里放的台词 id(配置里没写的就不放):
##   skill.<技能 id>   放这个技能的时候
##   hurt 挨了一下 / dead 倒下 / level_up 升级 / advanced 转职 / awakened 觉醒
##
## 想给一个角色配音: 往 voices 里加台词, 每种语言一个文件; 只给某几档职业的加 "@职业" 的条目。
## 校验: 文件不存在 / 读不出音频 / 语言不认识 / 职业不认识 / 键写错都记进 errors。

const PATH := "res://data/voices.json"
const DEFAULT_FALLBACK := "en"

## 台词的键(id 或者 id@职业)-> {语言的代码: 路径}
static var _voices: Dictionary = {}
static var _fallback := DEFAULT_FALLBACK
static var _volume := 0.0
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
		push_warning("VoiceDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_voices.clear()
	_fallback = DEFAULT_FALLBACK
	_volume = 0.0
	errors = PackedStringArray()
	_loaded = false

static func _is_number(v) -> bool:
	return not (v is bool) and (v is int or v is float) and is_finite(float(v))

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	for k in data:
		if not ["fallback", "volume", "voices"].has(k):
			_fail("配置文件里有不认识的字段 '%s'(可以用的是 ['fallback', 'volume', 'voices'])" % str(k))
	_voices.clear()
	_fallback = str(data.get("fallback", DEFAULT_FALLBACK))
	if not I18n.locales().has(_fallback):
		_fail("fallback '%s' 不是一种语言的代码(见 data/i18n/languages.json), 先按 %s 算" % [_fallback, DEFAULT_FALLBACK])
		_fallback = DEFAULT_FALLBACK
	var volume = data.get("volume", 0.0)
	if _is_number(volume):
		_volume = float(volume)
	else:
		_fail("volume 要是一个数(配音整体加减多少分贝): '%s', 先按 0 算" % str(volume))
	var list = data.get("voices", {})
	if not (list is Dictionary):
		_fail("voices 不是一个对象(台词 id -> {语言的代码: 音频文件}): '%s'" % str(list))
		return
	for id in list:
		_parse_line(str(id), list[id])

## 一句台词: id(可以带 @职业)-> {语言的代码: 路径}。语言的代码不认识 / 文件读不出音频的那几种不要; 一种都不剩这句不要
static func _parse_line(id: String, raw: Variant) -> Dictionary:
	var where := "台词 '%s'" % id
	var line_id := _line_id(id)
	var job := _job_of(id)
	if line_id == "" or (job != "" and not JobDB.has(job)):
		_fail("%s: id 要是 '台词' 或者 '台词@职业'(职业是 classes.json 里的 id), 这一句不要" % where)
		return {}
	if not (raw is Dictionary):
		_fail("%s 要是一个对象(语言的代码 -> 音频文件): '%s'" % [where, str(raw)])
		return {}
	var files: Dictionary = {}
	for locale in raw:
		var code := str(locale)
		var path = raw[locale]
		if not I18n.locales().has(code):
			_fail("%s 的语言 '%s' 不认识(见 data/i18n/languages.json), 这一种不要" % [where, code])
		elif not (path is String) or AudioDB.stream(path) == null:
			_fail("%s 的 %s 读不出音频(ogg / wav / mp3, Godot 导入过的): '%s', 这一种不要" % [where, code, str(path)])
		else:
			files[code] = path
	if files.is_empty():
		return {}
	_voices[id] = files
	return files

## 台词的 id(@ 前面那段); 写坏了是 ""
static func _line_id(id: String) -> String:
	if id.begins_with("@") or id.ends_with("@") or id.contains("@@"):
		return ""
	var at := id.find("@")
	return id if at < 0 else id.substr(0, at)

## 台词是哪一档职业说的(@ 后面那段); 不带 @ 的是 ""
static func _job_of(id: String) -> String:
	var at := id.find("@")
	return "" if at < 0 else id.substr(at + 1)

# ---------------------------------------------------------------- 查询
## 台词 id 在表里的键: class_id 这一档职业的人物说的那一句(职业链上最近的优先), 没有再找不带职业的; 都没有返回 ""
static func key_of(id: String, class_id := "") -> String:
	ensure_loaded()
	if class_id != "":
		for job in JobDB.line(class_id):
			if _voices.has("%s@%s" % [id, job.id]):
				return "%s@%s" % [id, job.id]
	return id if _voices.has(id) else ""

## 有没有这句台词(哪一档职业说的都算)
static func has_line(id: String) -> bool:
	ensure_loaded()
	if _voices.has(id):
		return true
	for k in _voices:
		if str(k).begins_with(id + "@"):
			return true
	return false

## 这句台词在 locale 这种语言里的文件(没有就退回 fallback 那种语言); 没有这句 / 一种都没有返回 ""
static func line(id: String, class_id := "", locale := "") -> String:
	var found := key_of(id, class_id)
	if found == "":
		return ""
	var files: Dictionary = _voices[found]
	if locale != "" and files.has(locale):
		return files[locale]
	return str(files.get(_fallback, ""))

## 配音整体加减多少分贝
static func volume() -> float:
	ensure_loaded()
	return _volume
