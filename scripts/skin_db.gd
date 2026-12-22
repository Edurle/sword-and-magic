class_name SkinDB
extends RefCounted
## 界面的皮肤(data/ui_skin.json; 任务 44 的"UI 图"): 字体 / 鼠标指针 / 面板和按钮的九宫格底图 / 状态条的填充图 / 选人界面的背景图。
## 只放数据; 套到界面上的是 UiKit(主题 / 字体 / 指针, 见 UiKit.install_skin、panel_style、font、draw_fill)。
##
## 配置文件的结构(都可以不写; 不写的用程序画的默认):
##   font          字体文件(.fnt 位图字体 / .ttf / .otf, Godot 导入过的 FontFile)的路径: 界面上的字都用它。
##                 它里面没有的字(比如位图字体只有英文)退回引擎的默认字体。代码里画字的地方用 UiKit.font() 取
##   font_size     可选: 默认的字号(>= 1 的整数), 不写 14
##   cursor        鼠标指针的图(不要超过 256 x 256); cursor_hotspot 可选: 点在图的哪里 [x, y], 不写 [0, 0](图的左上角)
##   panel         {"image": 九宫格的图, "margin": 四边不动的那一圈多宽(像素, 不写 8)}: 界面上面板的底(UiKit.panel_style);
##                 按稀有度描边的面板(提示框)还是程序画的
##   button        同上: 按钮的底(UiKit.button 建的按钮): 平时比原图暗一点、指上去原样、按下去暗一点、点不动的更暗
##   bars          {"hp": 图, "mp": 图, "exp": 图}: 生命条 / 法力值条 / 经验条的填充图(按条的高矮拉伸、按长度平铺, 见 UiKit.draw_fill);
##                 没写的还是程序画的色块
##   title_bg      选人界面的背景图: 铺满屏幕、按比例裁到盖住; 不写 = 深色
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

const PATH := "res://data/ui_skin.json"
const DEFAULT_FONT_SIZE := 14
const DEFAULT_MARGIN := 8.0
## 九宫格的两种: 面板 / 按钮
const PATCHES := ["panel", "button"]
## 状态条的填充图的键
const BARS := ["hp", "mp", "exp"]

static var _font_path := ""
static var _font_size := DEFAULT_FONT_SIZE
static var _cursor := ""
static var _cursor_hotspot := Vector2.ZERO
## 选人界面的背景图("" = 深色)
static var _title_bg := ""
## 九宫格: 名字 -> {"image", "margin"}
static var _patches: Dictionary = {}
## 状态条的填充图: 名字 -> 路径
static var _bars: Dictionary = {}
static var _font: Font = null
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
		push_warning("SkinDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份别的皮肤之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_font_path = ""
	_font_size = DEFAULT_FONT_SIZE
	_cursor = ""
	_cursor_hotspot = Vector2.ZERO
	_title_bg = ""
	_patches.clear()
	_bars.clear()
	_font = null
	errors = PackedStringArray()
	_loaded = false

## 字典里有没有不认识的键(拼错字段名时不会被悄悄忽略)
static func _check_keys(raw: Dictionary, allowed: Array, where: String) -> void:
	for k in raw:
		if not allowed.has(k):
			_fail("%s 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(allowed)])

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	_check_keys(data, ["font", "font_size", "cursor", "cursor_hotspot", "title_bg", "panel", "button", "bars"], "配置文件")
	_font_path = ""
	if data.has("font"):
		var path := str(data["font"])
		if path != "" and Art.exists(path) and load(path) is Font:
			_font_path = path
		else:
			_fail("font 读不出字体(.fnt / .ttf / .otf, Godot 导入过的): '%s'" % path)
	_font = null
	_font_size = DEFAULT_FONT_SIZE
	if data.has("font_size"):
		var size = data["font_size"]
		if not (size is bool) and (size is int or size is float) and is_finite(float(size)) and float(size) >= 1.0 and float(size) == floorf(float(size)):
			_font_size = int(size)
		else:
			_fail("font_size 要是一个 >= 1 的整数: '%s', 先按 %d 算" % [str(size), DEFAULT_FONT_SIZE])
	_cursor = ""
	if data.has("cursor"):
		var path := str(data["cursor"])
		var tex: Texture2D = Art.texture(path) if path != "" else null
		if tex == null:
			_fail("cursor 读不出图(鼠标指针): '%s'" % path)
		elif tex.get_width() > 256 or tex.get_height() > 256:
			_fail("cursor 的图太大了(%d x %d, 鼠标指针最多 256 x 256): '%s'" % [tex.get_width(), tex.get_height(), path])
		else:
			_cursor = path
	_cursor_hotspot = Vector2.ZERO
	if data.has("cursor_hotspot"):
		var at = Art.vec2_of(data["cursor_hotspot"])
		if at != null:
			_cursor_hotspot = at
		else:
			_fail("cursor_hotspot 要是 [x, y] 两个数(点在指针图的哪里): '%s', 先按 [0, 0] 算" % str(data["cursor_hotspot"]))
	_title_bg = ""
	if data.has("title_bg"):
		var path := str(data["title_bg"])
		if path != "" and Art.texture(path) != null:
			_title_bg = path
		else:
			_fail("title_bg 读不出图(选人界面的背景图): '%s'" % path)
	_patches.clear()
	for name in PATCHES:
		if data.has(name):
			var patch := _parse_patch(data[name], name)
			if not patch.is_empty():
				_patches[name] = patch
	_bars.clear()
	if data.has("bars"):
		var bars = data["bars"]
		if not (bars is Dictionary):
			_fail("bars 不是一个对象({\"hp\": 图, \"mp\": 图, \"exp\": 图}): '%s'" % str(bars))
		else:
			_check_keys(bars, BARS, "bars")
			for name in BARS:
				if bars.has(name):
					var path := str(bars[name])
					if path != "" and Art.texture(path) != null:
						_bars[name] = path
					else:
						_fail("bars 的 %s 读不出图(状态条的填充图): '%s'" % [name, path])

## 一块九宫格: {"image", "margin"}。图读不出来 / 写坏了返回 {}(这块用程序画的)
static func _parse_patch(raw: Variant, name: String) -> Dictionary:
	var where := "配置文件的 %s" % name
	if not (raw is Dictionary):
		_fail("%s 要是一个对象({\"image\": 九宫格的图, \"margin\": 四边不动的那一圈多宽}): '%s', 当没写" % [where, str(raw)])
		return {}
	_check_keys(raw, ["image", "margin"], where)
	var path := str(raw.get("image", ""))
	var tex: Texture2D = Art.texture(path) if path != "" else null
	if tex == null:
		_fail("%s 的 image 读不出图: '%s', 当没写" % [where, path])
		return {}
	var margin := DEFAULT_MARGIN
	if raw.has("margin"):
		var m = raw["margin"]
		if not (m is bool) and (m is int or m is float) and is_finite(float(m)) and float(m) >= 0.0 and float(m) * 2.0 < float(tex.get_width()) and float(m) * 2.0 < float(tex.get_height()):
			margin = float(m)
		else:
			_fail("%s 的 margin 要是一个 >= 0 的数(四边不动的那一圈多宽, 像素), 两圈加起来得比图小: '%s', 先按 %d 算" % [where, str(m), int(DEFAULT_MARGIN)])
	return {"image": path, "margin": margin}

# ---------------------------------------------------------------- 查询
## 皮肤里的字体; 没配返回 null(用引擎默认的, 见 UiKit.font)。它里面没有的字退回引擎的默认字体
static func font() -> Font:
	ensure_loaded()
	if _font == null and _font_path != "":
		_font = load(_font_path) as Font
		if _font != null:
			# 位图字体往往只有英文: 别的字(中文)用引擎默认的字体画
			_font.set("fallbacks", [ThemeDB.fallback_font] as Array[Font])
	return _font

## 默认的字号
static func font_size() -> int:
	ensure_loaded()
	return _font_size

## 鼠标指针的图("" = 用系统的); 点在图的哪里
static func cursor() -> String:
	ensure_loaded()
	return _cursor

static func cursor_hotspot() -> Vector2:
	ensure_loaded()
	return _cursor_hotspot

## 选人界面的背景图("" = 深色)
static func title_bg() -> String:
	ensure_loaded()
	return _title_bg

## 一块九宫格(panel / button): {"image", "margin"}; 没配返回 {}
static func patch(name: String) -> Dictionary:
	ensure_loaded()
	return _patches.get(name, {})

## 一条状态条(hp / mp / exp)的填充图; 没配返回 null
static func bar(name: String) -> Texture2D:
	ensure_loaded()
	return Art.texture(_bars[name]) if _bars.has(name) else null
