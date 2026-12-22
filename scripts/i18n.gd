class_name I18n
extends RefCounted
## 多语言: 现在是哪种语言、切换、记住选择, 翻译的入口 t / f / n, 以及数字的写法 num。只放数据和规则, 不依赖场景节点。
## 和各个 DB 一样: 第一次用到的时候才读配置, 写错的地方 push_warning 并记进 errors(测试会检查它为空)。
##
## 规则:
##   - 英文原文就是翻译键。代码里的文字写成 I18n.t("...") / I18n.f("...", [...]) / I18n.n("单数", "复数", 数量, [...]);
##     配置里的 name / desc 不用改, 显示的时候过一遍 I18n.t。别的语言写在 data/i18n/*.csv(Godot 的 CSV 翻译表): 第一列 en 是原文,
##     后面每种语言一列。查找靠引擎的 TranslationServer(翻译资源登记在 project.godot 的 [internationalization]), 这里不读 CSV
##   - 不用引擎对 Label.text 的自动翻译(main.gd 把它关了): 只有显式过 t / f / n 的文字才会翻译, 所以 Label.text 就是屏幕上的字。
##     带数字的句子用 f: 先翻译模板再填数。先 % 再翻译是查不到的(填好数的句子不是键)
##   - 名词跟着数量变的句子用 n(1 room / 2 rooms): 用哪一式由引擎按这种语言的复数规则挑, 表里写成 ?plural 的复数块(见下面)。
##     "标签 + 数"的行(Hits dealt 1)和单位是缩写的(1 s / 1 HP / 1 G)不分单复数, 照旧用 f
##   - 给人看的金额 / 经验 / 带小数的数用 num 写(千分位、小数点按语言), 写好了当 %s 填进模板; 伤害数字、生命值这种不分组的不用
##   - 开局用上次选的语言, 没选过就用系统语言里最接近的一种, 都没有就用第一种(英文)。选过的记在 save_path
##   - 换了语言: 实现了 retranslate() 的节点(各界面)重写一遍写死的文字, 自己画文字的控件全部重画(它们画的时候才翻译)
##
## data/i18n/languages.json 的结构: [{"id": "en", "name": "English", "numbers": {"group": ",", "decimal": "."}}, ...]
##   id      语言的代码: 翻译表里这一列的列名, 也是 TranslationServer 里的 locale
##   name    这种语言自己的叫法(切换语言的时候显示)
##   numbers 数字的写法, 不写 = 英文的写法(千分位 , 小数点 .): group 千分位(空串 = 不分组), decimal 小数点
##   第一种 = 源语言(翻译表 en 列, 也就是键本身), 要和 project.godot 的 internationalization/locale/fallback 一致
##
## 复数的句子(那份表的表头多一列 ?plural; 用了的表导入后不压缩, 是普通的 Translation 而不是 OptimizedTranslation):
##   en,zh_CN,?plural
##   %d room,%d 个房间,%d rooms
##   第一格是单数原文, ?plural 那一格是复数原文, 各语言这一行里是第 1 种形式(只有一种形式的语言写到这里就够了);
##   下面第一格空着的行接着写第 2、3 ... 种形式(按这种语言复数规则的下标), 不需要更多形式的语言那一格留空。
##   规则是引擎自带的(TranslationServer.get_plural_rules, gettext 的 "nplurals=2; plural=(n != 1);"), 表里没有的语言加一行 ?pluralrule 覆盖。
##   每种语言要给满它的种数: 少了引擎会报错、退回英文的复数。别把单数、复数写成两行普通的行: 引擎不把它们当成一组
##
## 想加一种语言: 每个翻译表加一列, languages.json 加一行, 跑一次 godot --headless --path . --import,
## 再把生成的 .translation 登记进 project.godot(无头导入不会自己登记)。新加一个翻译表 *.csv 也是这样。

const DIR := "res://data/i18n"
const LANGUAGES_PATH := DIR + "/languages.json"
## 语言选择记在存档文件的哪一段(以后别的设置也放在这个文件里)
const SECTION := "locale"
## TranslationServer.compare_locales 的分数: 10 = 一样, 越小越不像, 0 = 完全不像。系统语言和哪种都不沾边(0)就不选它
const NO_MATCH := 0
## 数字的写法, 语言列表里没写 numbers 的语言用它(英文的写法)
const DEFAULT_NUMBERS := {"group": ",", "decimal": "."}

## 语言的代码, 顺序和配置一致; 第一种是源语言
static var _ids: PackedStringArray = PackedStringArray()
## 语言的代码 -> 它自己的叫法
static var _names: Dictionary = {}
## 语言的代码 -> 数字的写法({"group": 千分位, "decimal": 小数点})
static var _numbers: Dictionary = {}
## 读取时发现的配置错误
static var errors: PackedStringArray = []
static var _loaded := false
## 设置的存档文件。测试和截图脚本换成它们自己的文件, 不动玩家真正的存档
static var save_path := "user://settings.cfg"

## 第一次用到的时候读配置、定下开局的语言; 读过了就什么都不做
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var data = null
	var f := FileAccess.open(LANGUAGES_PATH, FileAccess.READ)
	if f == null:
		_fail("读不到语言列表 %s" % LANGUAGES_PATH)
	else:
		data = JSON.parse_string(f.get_as_text())
	if data is Array:
		_parse(data)
	else:
		_fail("%s 不是一个 JSON 数组" % LANGUAGES_PATH)
	for e in errors:
		push_warning("I18n: " + e)
	if not _ids.is_empty():
		TranslationServer.set_locale(_pick_locale(_saved_locale(), OS.get_locale()))

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_ids = PackedStringArray()
	_names = {}
	_numbers = {}
	errors = PackedStringArray()
	_loaded = false

static func _parse(list: Array) -> void:
	for v in list:
		if not (v is Dictionary):
			_fail("语言列表里的一项不是一个对象: %s" % str(v))
			continue
		for k in v:
			if k != "id" and k != "name" and k != "numbers":
				_fail("语言 %s 里有不认识的字段 '%s'(可以用的是 id / name / numbers)" % [str(v.get("id", "")), str(k)])
		var id := str(v.get("id", ""))
		var name := str(v.get("name", ""))
		if id == "" or name == "":
			_fail("语言列表里的一项要有 id 和 name: %s" % str(v))
			continue
		if _names.has(id):
			_fail("语言 '%s' 写了两次" % id)
			continue
		_ids.append(id)
		_names[id] = name
		if v.has("numbers"):
			_numbers[id] = _parse_numbers(id, v["numbers"])
	if _ids.is_empty():
		_fail("语言列表里一种语言都没有")
		return
	var fallback := str(ProjectSettings.get_setting("internationalization/locale/fallback", ""))
	if _ids[0] != fallback:
		_fail("第一种语言(%s)是源语言, 要和 project.godot 的 internationalization/locale/fallback(%s) 一致" % [_ids[0], fallback])
	# 除源语言以外的每种都要有导入好的翻译资源
	var loaded := TranslationServer.get_loaded_locales()
	for id in _ids:
		if id != _ids[0] and not loaded.has(id):
			_fail("没有 %s 的翻译资源: data/i18n/*.csv 里没有这一列, 或者生成的 .translation 没有登记进 project.godot" % id)

## 语言列表里一种语言的 numbers: {"group": 千分位, "decimal": 小数点}。写坏的报出来, 那一项当没写
static func _parse_numbers(id: String, raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		_fail("语言 %s 的 numbers 不是一个对象(可以用的是 group / decimal)" % id)
		return DEFAULT_NUMBERS.duplicate()
	for k in raw:
		if k != "group" and k != "decimal":
			_fail("语言 %s 的 numbers 里有不认识的字段 '%s'(可以用的是 group / decimal)" % [id, str(k)])
	var style: Dictionary = DEFAULT_NUMBERS.duplicate()
	if raw.has("group"):
		if raw["group"] is String:
			style["group"] = raw["group"]
		else:
			_fail("语言 %s 的 numbers.group 要是一个字符串(千分位; 空串 = 不分组)" % id)
	if raw.has("decimal"):
		if raw["decimal"] is String and raw["decimal"] != "":
			style["decimal"] = raw["decimal"]
		else:
			_fail("语言 %s 的 numbers.decimal 要是一个非空的字符串(小数点)" % id)
	if style["group"] == style["decimal"]:
		_fail("语言 %s 的 numbers 里千分位和小数点不能是同一个字('%s')" % [id, style["group"]])
		style = DEFAULT_NUMBERS.duplicate()
	return style

# ---------------------------------------------------------------- 翻译
## 翻译一句。text 是英文原文(也是键); 当前语言里没有这一句时返回原文
static func t(text: String) -> String:
	ensure_loaded()
	return TranslationServer.translate(text)

## 翻译一个带占位符的句子, 再把 args 填进去: I18n.f("Lane   Y%d / %d", [lane, count])。
## 翻译表里每一种语言的占位符要和原文一致(测试会检查)
static func f(text: String, args: Array) -> String:
	return t(text) % args

## 翻译一句可数的话, 再把 args 填进去: I18n.n("%d room", "%d rooms", n, [n]) -> "1 room" / "2 rooms"。
## 用单数还是复数(有多个形式的语言是哪一式)由引擎按当前语言的复数规则和 count 挑; 源语言(英文)是 count == 1 用单数, 其余用复数。
## 表里这一句要写成 ?plural 的复数块(见文件头), 别拆成两行。count >= 0(负数引擎会报错)。
## 只有一种形式的语言(中文)两个数量都是同一句: "1 个房间" / "2 个房间"
static func n(text: String, plural: String, count: int, args: Array) -> String:
	ensure_loaded()
	var template := String(TranslationServer.translate_plural(text, plural, count))
	return template % args

## 按当前语言的写法把一个数写成给人看的字: I18n.num(1234567) -> "1,234,567", I18n.num(2.5, 1) -> "2.5"。
## 金币 / 经验这种金额和带小数的数用它(千分位、小数点跟着语言), 写好了当 %s 填进模板; 伤害数字、生命值这种不分组的不用。
## decimals = 留几位小数(不写 0 = 只留整数; 正好一半的时候取偶数, 引擎的 % 就是这样: 2.5 -> "2")。千分位和小数点是语言列表里这种语言的 numbers;
## 数字的字形(阿拉伯文 / 天城文那些)是引擎按 locale 换的(TranslationServer.format_number, en / zh_CN 不换)
static func num(value: float, decimals := 0) -> String:
	ensure_loaded()
	var style: Dictionary = _numbers.get(current(), DEFAULT_NUMBERS)
	# 引擎的 % 不看语言(小数点一定是 .): 先按要的位数取整, 再拆成整数 / 小数两半
	var text := ("%.0f" if decimals <= 0 else "%." + str(decimals) + "f") % value
	var negative := text.begins_with("-") and float(text) != 0.0   # 取整之后是 0 的不留负号(-0.2 -> "0", 不是 "-0")
	var parts := text.lstrip("-").split(".")
	var whole := parts[0]
	var frac: String = parts[1] if parts.size() > 1 else ""
	# 字形只对数字换: format_number 把千分位也当成小数点换掉, 所以要插千分位之前调
	var locale := TranslationServer.get_locale()
	whole = TranslationServer.format_number(whole, locale)
	var out := ""
	var run := 0
	for i in whole.length():   # 从个位往前, 每三位插一个千分位
		if run == 3:
			out = style["group"] + out
			run = 0
		out = whole[whole.length() - 1 - i] + out
		run += 1
	if frac != "":
		out += style["decimal"] + TranslationServer.format_number(frac, locale)
	return ("-" if negative else "") + out

## 一种语言数字的写法({"group": 千分位, "decimal": 小数点}); locale 不写 = 当前语言
static func number_format(locale := "") -> Dictionary:
	ensure_loaded()
	return _numbers.get(current() if locale == "" else locale, DEFAULT_NUMBERS).duplicate()

# ---------------------------------------------------------------- 语言
## 全部语言的代码, 顺序和配置一致(第一种是英文)
static func locales() -> PackedStringArray:
	ensure_loaded()
	return _ids.duplicate()

## 一种语言自己的叫法; 没有这种语言时返回它的代码
static func locale_name(id: String) -> String:
	ensure_loaded()
	return _names.get(id, id)

## 现在用的是哪种语言
static func current() -> String:
	ensure_loaded()
	return TranslationServer.get_locale()

## 换一种语言(语言列表里的代码)并记进存档, 界面上的文字跟着换。
## 不是列表里的语言时返回 false, 什么都不变
static func set_locale(id: String) -> bool:
	ensure_loaded()
	if not _names.has(id):
		return false
	TranslationServer.set_locale(id)
	_save(id)
	refresh_texts()
	return true

## 换成下一种语言(最后一种之后回到第一种), 返回新的语言
static func next_locale() -> String:
	ensure_loaded()
	var next := _ids[0] if _ids.is_empty() else _ids[(maxi(_ids.find(current()), 0) + 1) % _ids.size()]
	set_locale(next)
	return next

## 开局用哪种语言: 上次选的 -> 系统语言里最接近的一种(compare_locales 的分数最高) -> 第一种。
## 繁体系统配到简体中文(好过退回英文), 日文系统哪种都不像, 用英文
static func _pick_locale(saved: String, system: String) -> String:
	if _names.has(saved):
		return saved
	var best := ""
	var best_score := NO_MATCH
	for id in _ids:
		var score := TranslationServer.compare_locales(system, id)
		if score > best_score:
			best = id
			best_score = score
	return best if best != "" else _ids[0]

## 上次选的语言; 没有存档 / 没选过是 ""
static func _saved_locale() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(save_path) != OK:
		return ""
	return str(cfg.get_value(SECTION, "locale", ""))

## 记下选的语言。先读一遍: 这个文件里别的设置留着
static func _save(id: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(save_path)
	cfg.set_value(SECTION, "locale", id)
	Settings.write_config(cfg, save_path)   # 先写临时文件再改名

## 让界面把文字重写一遍: 换了按键之后也走这里(键帽写在文字里, 说明面板 / 技能栏 / 快捷栏 / 讲指令的那一行要跟着换, 见 Settings)。
## 换语言由 set_locale 调
static func refresh_texts() -> void:
	_refresh_tree()

## 换了语言 / 按键之后: 实现了 retranslate() 的节点(各界面)把写死的文字重写一遍, 自己画文字的控件重画一遍。
## 只在切换的时候跑一次
static func _refresh_tree() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	_refresh_node(tree.root)

static func _refresh_node(node: Node) -> void:
	if node.has_method("retranslate"):
		node.retranslate()
	if node is CanvasItem:
		(node as CanvasItem).queue_redraw()
	for child in node.get_children():
		# retranslate 可能已经把一些节点 queue_free 了(比如重写说明面板)
		if is_instance_valid(child) and not child.is_queued_for_deletion():
			_refresh_node(child)
