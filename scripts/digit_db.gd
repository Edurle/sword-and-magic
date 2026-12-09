class_name DigitDB
extends RefCounted
## 数字字库(data/digits.json; 任务 59): 伤害数字 / 连击数用的 0 ~ 9 的图——一套数字 = 一个文件夹里的 0.png ~ 9.png。
## 只放数据 + 三个量 / 画的函数(width 量宽、rects 每个字符画在哪、draw 画), 不依赖场景节点: 伤害数字在 FloatingText(见 main.gd), 连击数在 HUD.ComboReadout。
## 和别的画面一样: 没配 / 配坏了退回程序画的(用字体画, 颜色是这一套的 color), 游戏照跑。
##
## 配置文件的结构(都可以不写; 不写的用默认值):
##   sets    一套数字 -> {"dir": 文件夹, "height": 48, "color": "#ffffff", "gap": 0.04, "minus": 图}
##       physical 物理(红)/ magic 魔法(橙)/ shield 被护盾吸收的(白)/ combo 连击数: 代码里按这几个名字取(DigitDB.PHYSICAL ...);
##               还可以加别的名字(代码里按名字取)
##       dir      文件夹, 里面 0.png ~ 9.png。十张图要一样高(宽度可以各不相同): 图按 height 等比缩放, 所以数字要占满图的高, 四周别留宽的空白
##       height   这套数字显示多高(逻辑像素, > 0, 不写 48): 图按它等比缩放
##       color    图没配 / 读不出来的时候用字体画的颜色; 没有负号的图时画的那个横杠也是它(不写白色)
##       minus    负号的图(要和数字一样高, 按同一个比例缩); 不写 = 同一个文件夹里的 minus.png, 也没有就画一个横杠
##       gap      数字和数字之间隔多宽(这套数字高的几成, >= 0, 不写 0.04)
##     十张里少一张 / 读不出 / 高低不齐: 报一条, 这一套的图当没写(数字用字体画, color / height 照用)
##   damage  {"crit_scale": 1.5}      暴击的数字是普通的几倍大(> 0, 不写 1.5)
##   combo   {"unit_height": 28, "pop_time": 0.22, "pop_from": 0.5, "pop_peak": 1.2}
##                                 连击数后面的单位(hit / 击)的图显示多高(> 0)/ 弹一下用几秒(> 0)/ 从几倍大弹起(> 0)/ 弹到几倍大再落回 1(> 1)
##   units   语言 -> 图(连击数后面的单位: "en" -> hit, "zh_CN" -> 击); 当前语言没配的用 en 的, en 也没配就用字体画
## 占位的图是 tools/gen_placeholder_digits.py 生成的(assets/ui/digits/, 测试数据); 换成自己画的 = 换文件 / 改这里的路径。
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

const PATH := "res://data/digits.json"
## 代码里按名字取的几套(配置里还可以加别的)
const PHYSICAL := "physical"
const MAGIC := "magic"
const SHIELD := "shield"
const COMBO := "combo"
const SETS := ["physical", "magic", "shield", "combo"]
const SET_KEYS := ["dir", "height", "color", "gap", "minus"]
const DEFAULT_HEIGHT := 48.0
const DEFAULT_COLOR := Color.WHITE
const DEFAULT_GAP := 0.04
const DEFAULT_CRIT_SCALE := 1.5
const DEFAULT_UNIT_HEIGHT := 26.0
const DEFAULT_POP_TIME := 0.22
const DEFAULT_POP_FROM := 0.5
const DEFAULT_POP_PEAK := 1.2
## 负号的图在文件夹里叫这个名字(配置里没写 minus 的时候找它)
const MINUS_FILE := "minus.png"
## 没有负号的图时画的横杠: 多长 / 多粗 / 描边多粗(都是数字高的几成), 竖直方向画在数字的正中(见 draw)
const MINUS_WIDTH := 0.36
const MINUS_THICK := 0.1
const MINUS_EDGE := 0.03
const MINUS_EDGE_COLOR := Color(0.08, 0.05, 0.02)

## 一套 -> {"color", "height", "gap"}(图读得出来读不出来都有: 读不出来用字体画)
static var _sets: Dictionary = {}
## 一套 -> 十张图的纹理(十张都读得出来、一样高才有这一项)
static var _glyphs: Dictionary = {}
## 一套 -> 负号的纹理(没有这一项 = 画横杠)
static var _minus: Dictionary = {}
static var _crit_scale := DEFAULT_CRIT_SCALE
static var _unit_height := DEFAULT_UNIT_HEIGHT
static var _pop_time := DEFAULT_POP_TIME
static var _pop_from := DEFAULT_POP_FROM
static var _pop_peak := DEFAULT_POP_PEAK
## 语言 -> 连击数后面的单位那张图的路径
static var _units: Dictionary = {}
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
		return
	var data = JSON.parse_string(f.get_as_text())
	if not (data is Dictionary):
		_fail("%s 不是一个 JSON 对象" % PATH)
		return
	_parse(data)
	for e in errors:
		push_warning("DigitDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份别的数字字库之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_sets.clear()
	_glyphs.clear()
	_minus.clear()
	_units.clear()
	_crit_scale = DEFAULT_CRIT_SCALE
	_unit_height = DEFAULT_UNIT_HEIGHT
	_pop_time = DEFAULT_POP_TIME
	_pop_from = DEFAULT_POP_FROM
	_pop_peak = DEFAULT_POP_PEAK
	errors = PackedStringArray()
	_loaded = false

## 字典里有没有不认识的键(拼错字段名时不会被悄悄忽略)
static func _check_keys(raw: Dictionary, allowed: Array, where: String) -> void:
	for k in raw:
		if not allowed.has(k):
			_fail("%s 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(allowed)])

## 一个有限的数(布尔 / 字符串 / 不是数: null)
static func _number(v: Variant) -> Variant:
	return float(v) if v is int or v is float and is_finite(float(v)) else null

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	_check_keys(data, ["sets", "damage", "combo", "units"], "配置文件")
	_sets.clear()
	_glyphs.clear()
	_minus.clear()
	_units.clear()
	_crit_scale = DEFAULT_CRIT_SCALE
	_unit_height = DEFAULT_UNIT_HEIGHT
	_pop_time = DEFAULT_POP_TIME
	_pop_from = DEFAULT_POP_FROM
	_pop_peak = DEFAULT_POP_PEAK
	var sets = data.get("sets", {})
	if not (sets is Dictionary):
		_fail("配置文件的 sets 不是一个对象(一套数字 -> {\"dir\": 文件夹, ...}): '%s'" % str(sets))
	else:
		for id in sets:
			if str(id) == "":
				_fail("sets 里的一项要有名字(代码里按它取): %s" % str(sets[id]))
				continue
			_parse_set(str(id), sets[id])
	if data.has("damage"):
		var damage_block = data["damage"]
		if not (damage_block is Dictionary):
			_fail("配置文件的 damage 不是一个对象({\"crit_scale\": 几倍大}): '%s'" % str(damage_block))
		else:
			var block: Dictionary = damage_block
			_check_keys(block, ["crit_scale"], "配置文件的 damage")
			_crit_scale = _number_field(block, "crit_scale", 0.0, false, "暴击的数字是普通的几倍大", "配置文件的 damage", DEFAULT_CRIT_SCALE)   # > 0
	if data.has("combo"):
		var combo_block = data["combo"]
		if not (combo_block is Dictionary):
			_fail("配置文件的 combo 不是一个对象({\"unit_height\": 多高, \"pop_time\": 几秒, ...}): '%s'" % str(combo_block))
		else:
			var block: Dictionary = combo_block
			_check_keys(block, ["unit_height", "pop_time", "pop_from", "pop_peak"], "配置文件的 combo")
			_unit_height = _number_field(block, "unit_height", 0.0, false, "hit / 击 的图显示多高, 像素", "配置文件的 combo", DEFAULT_UNIT_HEIGHT)   # > 0
			_pop_time = _number_field(block, "pop_time", 0.0, false, "连击数弹一下用几秒", "配置文件的 combo", DEFAULT_POP_TIME)   # > 0
			_pop_from = _number_field(block, "pop_from", 0.0, false, "从几倍大弹起", "配置文件的 combo", DEFAULT_POP_FROM)   # > 0
			_pop_peak = _number_field(block, "pop_peak", 1.0, false, "弹到几倍大再落回 1", "配置文件的 combo", DEFAULT_POP_PEAK)   # > 1
	if data.has("units"):
		var units_block = data["units"]
		if not (units_block is Dictionary):
			_fail("配置文件的 units 不是一个对象(语言 -> 图): '%s'" % str(units_block))
		else:
			var block: Dictionary = units_block
			for locale in block:
				var path := str(block[locale])
				if Art.texture(path) == null:
					_fail("units 的 %s 读不出图(连击数后面的单位): '%s'" % [str(locale), path])
				else:
					_units[str(locale)] = path

## 报错的时候印一个数: 整数不带 .0(48, 不是 48.0), 小数最多留 4 位
static func _num_text(v: float) -> String:
	return str(int(v)) if v == floorf(v) else String.num(v, 4)

## 块里 key 上的一个数: 没写用 fallback; 写了要比 limit 大(inclusive = true 时等于 limit 也行), 写坏了报一条、先用 fallback
static func _number_field(block: Dictionary, key: String, limit: float, inclusive: bool, what: String, where: String, fallback: float) -> float:
	if not block.has(key):
		return fallback
	var v = _number(block[key])
	if v == null or float(v) < limit or (not inclusive and float(v) == limit):
		_fail("%s 的 %s 要是一个 %s %s 的数(%s): '%s', 先按 %s 算" % [where, key, ">=" if inclusive else ">", _num_text(limit), what, str(block[key]), _num_text(fallback)])
		return fallback
	return float(v)

## 一套数字(写法见文件头)。写错了由 _fail 报; 图读不出来的这一套只用字体画(color / height 照用)
static func _parse_set(id: String, raw: Variant) -> void:
	var where := "数字 '%s'" % id
	if not (raw is Dictionary):
		_fail("%s 要是一个对象({\"dir\": 文件夹, \"height\": 多高, ...}, 见 DigitDB 的文件头): '%s', 当没写" % [where, str(raw)])
		return
	var d: Dictionary = raw
	_check_keys(d, SET_KEYS, where)
	var spec := {"color": DEFAULT_COLOR, "height": DEFAULT_HEIGHT, "gap": DEFAULT_GAP}
	if d.has("color"):
		var c = Art.color_of(d["color"])
		if c == null:
			_fail("%s 的 color 写的不像颜色(#rrggbb): '%s', 先按白色算" % [where, str(d["color"])])
		else:
			spec["color"] = c
	spec["height"] = _number_field(d, "height", 0.0, false, "数字显示多高, 像素", where, DEFAULT_HEIGHT)   # > 0
	spec["gap"] = _number_field(d, "gap", 0.0, true, "数字之间隔多宽, 数字高的几成", where, DEFAULT_GAP)   # >= 0
	_sets[id] = spec
	var dir := str(d.get("dir", ""))
	if dir == "":
		return   # 没写文件夹: 这一套只用字体画
	var glyphs: Array[Texture2D] = []
	var missing := false
	var tall := 0
	var uneven := false
	for n in 10:
		var tex := Art.texture(dir.path_join("%d.png" % n))
		if tex == null:
			missing = true
			_fail("%s 的 %d.png 读不出图: '%s'" % [where, n, dir])
			continue
		if tall == 0:
			tall = tex.get_height()
		elif tex.get_height() != tall:
			uneven = true
		glyphs.append(tex)
	if missing:
		return
	if uneven or tall <= 0:
		_fail("%s 的十张图要一样高(按同一个比例缩; 现在不一样), 这一套当没写" % where)
		return
	_glyphs[id] = glyphs
	# 负号: 写了用写的那张(写坏了报一条、画横杠, 不去找文件夹里的); 没写找同一个文件夹里的 minus.png; 都没有 = 画横杠
	var path := ""
	if d.has("minus"):
		path = str(d["minus"])
		if path == "":
			_fail("%s 的 minus 要是负号的图的路径: '', 画一个横杠" % where)
	elif Art.exists(dir.path_join(MINUS_FILE)):
		path = dir.path_join(MINUS_FILE)
	if path != "":
		var tex := Art.texture(path)
		if tex == null:
			_fail("%s 的 minus 读不出图(负号): '%s', 画一个横杠" % [where, path])
		elif tex.get_height() != tall:
			_fail("%s 的 minus 要和数字的图一样高(%d, 现在是 %d), 画一个横杠" % [where, tall, tex.get_height()])
		else:
			_minus[id] = tex

# ---------------------------------------------------------------- 查询
## 配置里有哪几套(名字)
static func ids() -> Array:
	ensure_loaded()
	return _sets.keys()

## 这一套的十张图读得出来(能用图画); 没写 / 图读不出来是 false
static func ready(id: String) -> bool:
	ensure_loaded()
	return _glyphs.has(id)

## 这一套的第 n 个数字(0 ~ 9)的图; 没有是 null
static func glyph(id: String, n: int) -> Texture2D:
	ensure_loaded()
	if not _glyphs.has(id):
		return null
	var glyphs: Array[Texture2D] = _glyphs[id]
	return glyphs[n] if n >= 0 and n < glyphs.size() else null

## 这一套的负号的图; 没有是 null(画横杠, 见 draw)
static func minus(id: String) -> Texture2D:
	ensure_loaded()
	return _minus.get(id)

## 图没配 / 读不出来的时候用字体画的颜色(横杠也用它); 没写 color 是白色
static func color(id: String) -> Color:
	ensure_loaded()
	return _sets.get(id, {}).get("color", DEFAULT_COLOR)

## 这一套数字显示多高(逻辑像素); 不写 48
static func height(id: String) -> float:
	ensure_loaded()
	return _sets.get(id, {}).get("height", DEFAULT_HEIGHT)

## 数字和数字之间隔多宽(数字高的几成); 不写 0.04
static func gap(id: String) -> float:
	ensure_loaded()
	return _sets.get(id, {}).get("gap", DEFAULT_GAP)

## 暴击的数字多高: 这一套的高 x crit_scale(四舍五入到整像素)
static func crit_height(id: String) -> float:
	return roundf(height(id) * crit_scale())

## 暴击的数字是普通的几倍大; 不写 1.5
static func crit_scale() -> float:
	ensure_loaded()
	return _crit_scale

## 连击数后面的单位(hit / 击)的图显示多高; 不写 26
static func unit_height() -> float:
	ensure_loaded()
	return _unit_height

## 连击数弹一下: 用几秒 / 从几倍大弹起 / 弹到几倍大再落回 1
static func pop_time() -> float:
	ensure_loaded()
	return _pop_time

static func pop_from() -> float:
	ensure_loaded()
	return _pop_from

static func pop_peak() -> float:
	ensure_loaded()
	return _pop_peak

## 连击数后面的单位在当前语言下的图(units: en -> hit, zh_CN -> 击); 当前语言没配的用 en 的; 都没配返回 null(用字体画)
static func unit_image() -> Texture2D:
	ensure_loaded()
	var locale := I18n.current()
	if _units.has(locale):
		var tex := Art.texture(str(_units[locale]))
		if tex != null:
			return tex
	return Art.texture(str(_units["en"])) if _units.has("en") else null

# ---------------------------------------------------------------- 量 / 画
## 这串字能不能用 id 这一套的图画: 这一套的图读得出来, 而且字里只有 0 ~ 9 和开头的负号(至少一个数字)。
## 别的字符(小数点 / 字母 / 中间的负号)一律不行, 调的人退回字体画
static func drawable(text: String, id: String) -> bool:
	if text == "" or not ready(id):
		return false
	var digits := 0
	for i in text.length():
		var c := text[i]
		if c >= "0" and c <= "9":
			digits += 1
		elif not (i == 0 and c == "-"):
			return false
	return digits > 0

## 一张图缩到高 h 时画出来多大(等比)
static func _shown(tex: Texture2D, h: float) -> Vector2:
	var k := h / float(maxi(tex.get_height(), 1))
	return Vector2(float(tex.get_width()) * k, float(tex.get_height()) * k)

## 负号那一下画出来多宽(有负号的图按图, 没有是横杠)
static func _minus_width(id: String, h: float) -> float:
	return _shown(minus(id), h).x if minus(id) != null else h * MINUS_WIDTH

## 用 id 这一套的图画的字, 高是 h 的时候多宽(每个数字等比缩到 h 高, 数字之间隔 gap)。
## 画不了(见 drawable)返回 -1
static func width(text: String, id: String, h: float) -> float:
	if not drawable(text, id):
		return -1.0
	var total := 0.0
	for i in text.length():
		if i > 0:
			total += h * gap(id)
		var c := text[i]
		total += _minus_width(id, h) if i == 0 and c == "-" else _shown(glyph(id, int(c)), h).x
	return total

## text 的每个字符画在哪(和 draw 的参数一个意思): 第 i 个是第 i 个字符的矩形——数字 / 负号的图等比缩到高 h, 竖直方向以 at.y 为中线,
## 横向按 align 排在 at.x 上(-1 右沿对着它 / 0 居中 / 1 左沿对着它)。负号没有图的那一格是留给横杠的(多长就是横杠的长度, 高还是 h)
static func rects(text: String, id: String, h: float, at: Vector2, align: int) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not drawable(text, id):
		return out
	var w := width(text, id, h)
	var x := at.x - w * 0.5 if align == 0 else (at.x - w if align < 0 else at.x)
	for i in text.length():
		if i > 0:
			x += h * gap(id)
		var c := text[i]
		var cw := _minus_width(id, h) if i == 0 and c == "-" else _shown(glyph(id, int(c)), h).x
		out.append(Rect2(x, at.y - h * 0.5, cw, h))
		x += cw
	return out

## 把 text 用 id 这一套的图画在 canvas 上(每个字符画在 rects 给的那一块里), alpha 是透明度。
## 负号没有图的时候在它那一格的正中画一个横杠(先描边再填这一套的 color)。画不了(见 drawable)返回 false, 什么都不画
static func draw(canvas: CanvasItem, text: String, id: String, h: float, at: Vector2, align: int, alpha := 1.0) -> bool:
	var boxes := rects(text, id, h, at, align)
	if boxes.is_empty():
		return false
	var tint := Color(1.0, 1.0, 1.0, alpha)
	for i in boxes.size():
		var c := text[i]
		var tex: Texture2D = minus(id) if i == 0 and c == "-" else glyph(id, int(c))
		if tex != null:
			canvas.draw_texture_rect(tex, boxes[i], false, tint)
		else:
			var thick := h * MINUS_THICK
			var bar := Rect2(boxes[i].position.x, at.y - thick * 0.5, boxes[i].size.x, thick)
			canvas.draw_rect(bar.grow(h * MINUS_EDGE), Color(MINUS_EDGE_COLOR, alpha))
			canvas.draw_rect(bar, Color(color(id), alpha))
	return true
