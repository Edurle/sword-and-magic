extends "res://tests/harness.gd"
## 测试的主题之一: 多语言。
## 共用的辅助函数在 tests/harness.gd(这个文件继承它); 新加的测试写在这里, 再到 tests/run_tests.gd 的 SUITE 里登记。

# ---------------------------------------------------------------- 多语言
## I18n.t("...") / I18n.f("...") / I18n.n("...") 的第一份原文
var _re_key := RegEx.create_from_string(r'I18n\.[tf]\("((?:[^"\\]|\\.)*)"')

## I18n.n("单数", "复数", ...): 两份原文(要写在同一行)
var _re_plural := RegEx.create_from_string(r'I18n\.n\("((?:[^"\\]|\\.)*)",\s*"((?:[^"\\]|\\.)*)"')

var _re_literal := RegEx.create_from_string(r'"((?:[^"\\]|\\.)*)"')

var _re_word := RegEx.create_from_string(r"[A-Za-z][A-Za-z0-9_]+")

var _re_placeholder := RegEx.create_from_string(r"%[-+ 0#]*[0-9]*(?:\.[0-9]+)?[dfgs%]")

var _re_subscript := RegEx.create_from_string(r'\[\s*"(?:[^"\\]|\\.)*"\s*\]')

var _re_i18n_call := RegEx.create_from_string(r"I18n\.[tfn]\(")

var _re_text_assign := RegEx.create_from_string(r"\.text\s*=\s*")

var _re_reason_emit := RegEx.create_from_string(r"\.emit\(def,\s*")

var _site_res: Array = []   # [调用的名字, 匹配它的 RegEx], 第一次扫描的时候建

## 哪些调用的第几个参数是给人看的文字(漏翻扫描按位置找, 别的参数里的键名 / 颜色值不算)
const TEXT_ARGS := {
	"UiKit.label": [0], "UiKit.button": [0], "show_banner": [0], "_flash_status": [0], "_row": [0, 1],
	"_label": [2], "_title": [1], "draw_string": [2], "draw_string_outline": [2], "FloatingText.spawn": [2], "_band_spawn": [0],
}

## 不用翻译的词: 缩写, 属性的键(ItemDB.STAT_INFO 的键), 几个会出现在 .text = 右边的调用里的字典键, 战斗里的 "CRITICAL" / "Miss"(和 DNF 一样是英文)
const NEUTRAL_WORDS := ["HP", "MP", "SP", "QP", "TP", "EXP", "MAX", "Lv", "CRITICAL", "Miss",
	"atk", "matk", "def", "mdef", "hp", "mp", "str", "int", "vit", "spi", "move_speed", "attack_speed", "cast_speed", "basic", "skill",
	"crit", "mcrit", "crit_dmg", "hit", "evasion",
	"label", "text", "value", "bonus", "color"]

## 只画调试信息的脚本不在扫描范围里
const SKIP_SCRIPTS := ["debug_overlay.gd", "battle_space.gd"]

## 一种语言的复数规则里有几种形式(复数的句子里这种语言要给满这么多种): 表里 ?pluralrule 行写了就用它的,
## 不然用引擎自带的; 引擎也不认识的(源语言 en 不走规则)按英文算, 和引擎的兜底一样
func _nplurals(locale: String, table: Dictionary) -> int:
	var rule: String = table["rules"].get(locale, TranslationServer.get_plural_rules(locale))
	if rule == "":
		return 2
	return int(rule.get_slice("nplurals=", 1).get_slice(";", 0))

## 一句话里的占位符(%d / %s / %.0f / %% ...), 排好序。翻译前后的要一样
func _placeholders(text: String) -> PackedStringArray:
	var found: PackedStringArray = []
	for m in _re_placeholder.search_all(text):
		found.append(m.get_string())
	found.sort()
	return found

## 给模板里的占位符备好参数(按出现的顺序): 都填 n, %s 填它的字符串。复数的句子按数量取出来之后和表里对得上时用
func _fill(template: String, n: int) -> Array:
	var args: Array = []
	for m in _re_placeholder.search_all(template):
		var p: String = m.get_string()
		if not p.ends_with("%"):   # %% 是百分号本身, 不吃参数
			args.append(str(n) if p.ends_with("s") else n)
	return args

## arr 里的字和 texts 一不一样(资源里 Translation.messages 的值是 StringName 的数组; 装在数组里的 String 和 StringName 比相等是 false, 得先都变成 String)
func _same_text(arr: Variant, texts: Array) -> bool:
	if not (arr is Array) or (arr as Array).size() != texts.size():
		return false
	for i in texts.size():
		if str((arr as Array)[i]) != str(texts[i]):
			return false
	return true

func _script_files() -> PackedStringArray:
	var files: PackedStringArray = []
	for file in DirAccess.get_files_at("res://scripts"):
		if file.ends_with(".gd") and not SKIP_SCRIPTS.has(file):
			files.append(file)
	files.sort()
	return files

## data/*.json 里 name / desc / blurb / hint / label / category 的值(配置里给人看的文字; label 是 NPC 的名字, category 是成就的种类)
func _json_text_values() -> PackedStringArray:
	var values: PackedStringArray = []
	var stack: Array = []
	for file in DirAccess.get_files_at("res://data"):
		if file.ends_with(".json"):
			stack.append(JSON.parse_string(FileAccess.get_file_as_string("res://data/" + file)))
	while not stack.is_empty():
		var v = stack.pop_back()
		if v is Dictionary:
			for k in v:
				if k in ["prefixes", "suffixes"] and v[k] is Dictionary:
					for modifier in v[k].values():
						if modifier is String:
							values.append(modifier)
					continue
				if v[k] is String and (k == "name" or k == "desc" or k == "attuned_desc" or k == "blurb" or k == "hint" or k == "label" or k == "category"):
					values.append(v[k])
				else:
					stack.append(v[k])
		elif v is Array:
			stack.append_array(v)
	return values

## line[at] 是一个 "(": 把这个调用的实参按最外层的逗号切开(括号 / 方括号 / 字符串里的逗号不算)。
## 只在这一行里找。返回 {"args": [实参, ...], "end": 右括号之后的位置}
func _split_args(line: String, at: int) -> Dictionary:
	var args: Array = []
	var depth := 1
	var current := ""
	var in_string := false
	var i := at + 1
	while i < line.length():
		var c := line[i]
		if in_string:
			current += c
			if c == "\\":
				current += line[i + 1]
				i += 2
				continue
			if c == '"':
				in_string = false
		elif c == '"':
			in_string = true
			current += c
		elif c == "(" or c == "[" or c == "{":
			depth += 1
			current += c
		elif c == ")" or c == "]" or c == "}":
			depth -= 1
			if depth == 0:
				args.append(current)
				return {"args": args, "end": i + 1}
			current += c
		elif c == "," and depth == 1:
			args.append(current)
			current = ""
		else:
			current += c
		i += 1
	args.append(current)
	return {"args": args, "end": i}

## 去掉一段代码里的 I18n.t(...) / I18n.f(...): 剩下的字面量才是要检查的
func _strip_i18n(code: String) -> String:
	var result := ""
	var from := 0
	var m := _re_i18n_call.search(code, from)
	while m != null:
		result += code.substr(from, m.get_start() - from)
		from = _split_args(code, m.get_end() - 1)["end"]
		m = _re_i18n_call.search(code, from)
	return result + code.substr(from)

## 一段代码(某个文字参数 / .text = 的右边)里没翻译的文字: 去掉 I18n.t(...) 和 ["键"] 之后,
## 剩下的字面量里只能有数字、符号和 NEUTRAL_WORDS 里的词
func _untranslated_in(code: String) -> PackedStringArray:
	var rest := _re_subscript.sub(_strip_i18n(code), "", true)
	var found: PackedStringArray = []
	for m in _re_literal.search_all(rest):
		var literal := m.get_string(1)
		for w in _re_word.search_all(literal):
			if not NEUTRAL_WORDS.has(w.get_string()):
				found.append(literal)
				break
	return found

## 一行代码里没翻译的界面文字: TEXT_ARGS 里那几个调用按位置找, 加上 .text = 的右边和 .emit(def, 原因) 的原因。
## 注释和 push_warning / _fail / print(给开发者看的)不看
func _scan_line(line: String) -> PackedStringArray:
	if line.strip_edges().begins_with("#") or line.find("push_warning") != -1 or line.find("_fail(") != -1 or line.find("print(") != -1:
		return PackedStringArray()
	if _site_res.is_empty():
		for site_name: String in TEXT_ARGS:
			_site_res.append([site_name, RegEx.create_from_string("(?<![A-Za-z0-9_])" + site_name.replace(".", "\\.") + "\\(")])
	var found: PackedStringArray = []
	for site: Array in _site_res:
		var re: RegEx = site[1]
		var from := 0
		var m := re.search(line, from)
		while m != null:
			var args: Array = _split_args(line, m.get_end() - 1)["args"]
			for index: int in TEXT_ARGS[site[0]]:
				if index < args.size():
					found.append_array(_untranslated_in(args[index]))
			from = m.get_end()
			m = re.search(line, from)
	for re: RegEx in [_re_text_assign, _re_reason_emit]:
		var from := 0
		var m := re.search(line, from)
		while m != null:
			found.append_array(_untranslated_in(line.substr(m.get_end())))
			from = m.get_end()
			m = re.search(line, from)
	return found

## 多语言(一): 语言列表、翻译表本身、代码里有没有漏翻、配置里的文字是不是都翻译了
func _test_i18n_tables() -> void:
	var locales := I18n.locales()
	_check(locales == PackedStringArray(["en", "zh_CN"]) and I18n.locale_name("zh_CN") == "简体中文" and I18n.locale_name("en") == "English" and I18n.locale_name("xx") == "xx",
		"I18N: the language list comes from languages.json; each language is named in its own words")
	_check(I18n.errors.is_empty(), "I18N: the language list loads without errors  [%s]" % str(I18n.errors))
	var loaded := TranslationServer.get_loaded_locales()
	var fallback := str(ProjectSettings.get_setting("internationalization/locale/fallback", ""))
	_check(fallback == locales[0] and loaded.has("zh_CN") and not loaded.has("en"),
		"I18N: the first language is the source language (the project's fallback), every other one has imported translation resources  [%s]" % str(loaded))

	# 写坏的语言列表: 每一处都报出来; 清掉重读, 真正的配置照常
	I18n._reset()
	I18n._parse([
		{"id": "zh_CN", "name": "简体中文", "rtl": false},
		{"id": "zh_CN", "name": "写重了"},
		{"id": "fr"},
		"not a language",
		{"id": "en", "name": "English"},
	])
	var broken := I18n.errors.size()
	I18n._reset()
	I18n._parse([{"id": "en", "name": "English"}, {"id": "xx", "name": "No Such"}])
	var no_resource := I18n.errors.size()
	I18n._reset()
	I18n._parse([])
	var empty := I18n.errors.size()
	I18n._reset()
	I18n.ensure_loaded()
	_check(broken == 6 and no_resource == 1 and empty == 1 and I18n.errors.is_empty() and I18n.locales() == PackedStringArray(["en", "zh_CN"]),
		"I18N: a broken language list reports every problem (unknown field, duplicate, no name, not an object, wrong source language, a language without translations, an empty list)  [%d %d %d]" % [broken, no_resource, empty])

	# 读全部翻译表: 表头 = 语言列表; 原文不重复; 每种语言都翻了; 占位符和原文一致; 复数的句子每种语言给满它的种数
	var catalog: Dictionary = {}   # 原文 -> {语言: 翻译, "_file": 哪份表}
	var files: PackedStringArray = []
	for file in DirAccess.get_files_at("res://data/i18n"):
		if file.ends_with(".csv"):
			files.append(file)
	files.sort()
	var header_ok := not files.is_empty()
	var dup_ok := true
	var empty_ok := true
	var placeholders_ok := true
	var forms_ok := true
	var sample := ""
	var forms_sample := ""
	for file in files:
		var table := _read_table("res://data/i18n/" + file)
		if table["locales"] != locales:
			header_ok = false
		for row: Dictionary in table["rows"]:
			var key: String = row[locales[0]]
			if catalog.has(key):
				dup_ok = false
			catalog[key] = row
			row["_file"] = file.get_basename()
			for i in range(1, locales.size()):
				if row.has("forms"):
					# 复数的句子: 形式数要等于这种语言复数规则里的种数(少了引擎会报错、退回英文的复数; 多了永远用不上);
					# 每一式的占位符和单数 / 复数的原文之一一致
					var forms: Array = (row["forms"] as Dictionary).get(locales[i], [])
					var wanted := _nplurals(locales[i], table)
					if forms.size() != wanted:
						forms_ok = false
						forms_sample += "%s: '%s' gives %d forms for %s, its rule has %d; " % [file, key, forms.size(), locales[i], wanted]
					for form: String in forms:
						if _placeholders(form) != _placeholders(key) and _placeholders(form) != _placeholders(row["plural"]):
							placeholders_ok = false
							sample += "%s: '%s' -> '%s'; " % [file, key, form]
				else:
					var text: String = row.get(locales[i], "")
					if text == "":
						empty_ok = false
					if _placeholders(key) != _placeholders(text):
						placeholders_ok = false
						sample += "%s: '%s' -> '%s'; " % [file, key, text]
	_check(header_ok, "I18N: every table in data/i18n/ has the languages as its header, the source language first  [%s]" % str(files))
	_check(dup_ok and catalog.size() > 300, "I18N: no string appears twice across the tables  [%d rows]" % catalog.size())
	_check(empty_ok, "I18N: every string is translated into every language")
	_check(placeholders_ok, "I18N: a translation keeps the placeholders of its string  [%s]" % sample)
	_check(forms_ok, "I18N: a plural string gives every language exactly as many forms as its plural rule has (English 2, Chinese 1)  [%s]" % forms_sample)

	# 导入好的翻译资源和 CSV 一致: 改了 CSV 没有 --import, 或者生成的 .translation 没登记进 project.godot, 这里就不一样
	var before := I18n.current()
	var imported_ok := true
	var bad := ""
	var plural_rows: Array = []
	for key in catalog:
		if (catalog[key] as Dictionary).has("forms"):
			plural_rows.append(key)
	TranslationServer.set_locale("zh_CN")
	for key in catalog:
		if I18n.t(key) != catalog[key]["zh_CN"]:
			imported_ok = false
			if bad == "":
				bad = "'%s' -> '%s' (table says '%s')" % [key, I18n.t(key), catalog[key]["zh_CN"]]
	TranslationServer.set_locale("en")
	for key in catalog:
		if I18n.t(key) != key:
			imported_ok = false
	TranslationServer.set_locale(before)
	_check(imported_ok, "I18N: the imported translation resources match the CSV files, English shows the original  [%s]" % bad)

	# 复数的句子: 导入好的资源里存着表里的各种形式(用了复数的表导入后不压缩, 才拿得到); 按数量取出来的是对的那一式。
	# 中文只有一种形式, 0 / 1 / 2 都是它; 英文 1 是单数, 0 / 2 是复数
	var stored_ok := true
	var picked_ok := true
	var plural_bad := ""
	TranslationServer.set_locale("zh_CN")
	for key in plural_rows:
		var row: Dictionary = catalog[key]
		var forms: Array = (row["forms"] as Dictionary).get("zh_CN", [])
		var res := load("res://data/i18n/%s.zh_CN.translation" % row["_file"]) as Translation
		var stored: Variant = res.messages.get([&"", StringName(key)]) if res != null and res.get_class() == "Translation" else null
		if not _same_text(stored, forms):
			stored_ok = false
			plural_bad += "'%s' stores %s, the table says %s; " % [key, str(stored), str(forms)]
		if not forms.is_empty():
			for n in 3:
				if I18n.n(key, row["plural"], n, _fill(key, n)) != forms[0] % _fill(str(forms[0]), n):
					picked_ok = false
					plural_bad += "'%s' n=%d -> '%s'; " % [key, n, I18n.n(key, row["plural"], n, _fill(key, n))]
	TranslationServer.set_locale("en")
	for key in plural_rows:
		var row: Dictionary = catalog[key]
		for n in 3:
			var source: String = key if n == 1 else row["plural"]
			if I18n.n(key, row["plural"], n, _fill(source, n)) != source % _fill(source, n):
				picked_ok = false
				plural_bad += "'%s' n=%d -> '%s'; " % [key, n, I18n.n(key, row["plural"], n, _fill(source, n))]
	TranslationServer.set_locale(before)
	_check(stored_ok, "I18N: the imported resources store a plural string's forms as the table lists them  [%s]" % plural_bad)
	_check(picked_ok and plural_rows.size() == 16, "I18N: a plural string picks its form by the count - 1 is singular, 0 / 2 are plural in English; Chinese has the one form for all  [%d plural strings, %s]" % [plural_rows.size(), plural_bad])

	# 代码里每个 I18n.t("...") / I18n.f("...") / I18n.n("...") 的原文都在表里; I18n.n 的两份原文是表里的一对; 也没有哪句界面文字忘了过 I18n
	var source := ""
	for file in _script_files():
		source += FileAccess.get_file_as_string("res://scripts/" + file)
	# 对话表按任务和阶段索引。只取现有任务里的台词，孤立配置不能掩盖死行。
	var dialogue := PackedStringArray()
	for q in QuestDB.quests():
		for line: String in RealmArt.find("quest_lines", q.id).values():
			dialogue.append(line)
	var data_texts := _json_text_values()
	# 副本图集的称号随素材存放，同样必须有翻译且能在实际地牢出现。
	var titles: PackedStringArray = []
	for area in WorldDB.areas():
		for dungeon in area.dungeons:
			var boss := RealmArt.enemy(area.id,dungeon.boss,dungeon.id)
			if boss.has("name"):
				titles.append(boss.name)
	data_texts.append_array(titles)
	data_texts.append_array(dialogue)
	var missing: PackedStringArray = []
	var leaked: PackedStringArray = []
	var unpaired: PackedStringArray = []
	var key_count := 0
	var pair_count := 0
	var used_plural := {}
	for file in _script_files():
		var lines := FileAccess.get_file_as_string("res://scripts/" + file).split("\n")
		for n in lines.size():
			if not lines[n].strip_edges().begins_with("#"):   # 注释里的 I18n.t("...") 是文档里的示例
				for m in _re_key.search_all(lines[n]):
					key_count += 1
					if not catalog.has(m.get_string(1)):
						missing.append("%s:%d '%s'" % [file, n + 1, m.get_string(1)])
				for m in _re_plural.search_all(lines[n]):
					pair_count += 1
					var one: String = m.get_string(1)
					used_plural[one] = true
					# 单数那一行要带着这个复数原文(?plural 那一格); 单数、复数各写一行普通的行引擎不当成一组
					if not (catalog.has(one) and (catalog[one] as Dictionary).has("forms") and catalog[one]["plural"] == m.get_string(2)):
						unpaired.append("%s:%d '%s' / '%s'" % [file, n + 1, one, m.get_string(2)])
			for text in _scan_line(lines[n]):
				leaked.append("%s:%d '%s'" % [file, n + 1, text])
	_check(missing.is_empty(), "I18N: every string the code asks I18n to translate is in the tables  [%d keys, %s]" % [key_count, str(missing)])
	_check(unpaired.is_empty() and pair_count == 19 and used_plural.size() == plural_rows.size(),
		"I18n: all 16 plural entries are used and every call matches its singular and plural forms  [%d calls, %d entries, %s]" % [pair_count, used_plural.size(), str(unpaired)])
	_check(leaked.is_empty(), "I18N: no UI string in the scripts skips I18n (every label / button / drawn text / banner / floating text / reason is translated)  [%s]" % str(leaked))

	# 扫描规则自己也要靠得住: 故意漏翻的几句都抓得到, 正常写法(包了 I18n、只有数字和缩写、键名)不会误报
	var planted := [
		'UiKit.label("Forgot this one", UiKit.TEXT)',
		'label.text = "And this %d" % 3',
		'show_banner("Later, " + "alligator")',
		'_row("Based on", "Attack", UiKit.TEXT)',
		'draw_string(font, Vector2(0, 1), I18n.t("x") + " right?", 12)',
		'item_blocked.emit(def, "Requires Lv.%d" % def.level)',
	]
	var clean := [
		'UiKit.label(I18n.t("EQUIPMENT"), UiKit.KEY, 18, box)',
		'_tt_kind.text = "%s · %s" % [I18n.t(ItemDB.rarity_name(def.rarity)), _kind_of(def)]',
		'_row("MP", "%d" % int(def.mp.at(now)), UiKit.TEXT)',
		'_row("SP", I18n.f("%d for the next rank", [def.sp_cost(rank + 1)]), UiKit.TEXT)',
		'_row(line["label"], line["text"], UiKit.GOOD)',
		'draw_string(font, Vector2(0.0, y + ASCENT), I18n.t(r["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, UiKit.HINT)',
		'_stat_labels["move_speed"].text = ItemDB.format_stat("move_speed", float(player.stat_bonuses.get("move_speed", 0.0)))',
		'FloatingText.spawn(fx_layer, pos, "+%d HP" % restored, Color("7cf29a"), 20)',
		'hud.show_banner(I18n.f("Language: %s", [I18n.locale_name(I18n.next_locale())]), UiKit.KEY, 1.5)',
		'# UiKit.label("only a comment", UiKit.TEXT)',
		'push_warning("for the developer %s" % x)',
		'_label(_stats, "lane", I18n.f("Lane   Y%d / %d", [lane, count]), Color("ffd96a"), 22)',
		'_row(I18n.t("Rooms"), I18n.n("%d room", "%d rooms", n, [n]), UiKit.TEXT)',
	]
	var scan_ok := true
	for line: String in planted:
		scan_ok = scan_ok and not _scan_line(line).is_empty()
	for line: String in clean:
		scan_ok = scan_ok and _scan_line(line).is_empty()
	_check(scan_ok, "I18N: the leak scan itself catches untranslated strings and leaves the normal ways of writing alone")

	# 表里没有死掉的行: 每一行的原文都有人用(代码里的 I18n.t / f, 脚本里别的字面量比如属性名表, 或者配置里的 name / desc / blurb / hint)。
	# 键名(空格 / 回车 / Esc)是运行时按按键翻译的(Settings.key_text), 脚本里没有它的字面量: 是个键名就算有人用
	var unused: PackedStringArray = []
	for key in catalog:
		if source.find('"%s"' % key) == -1 and not data_texts.has(key) and OS.find_keycode_from_string(key) == KEY_NONE:
			unused.append(key)
	_check(unused.is_empty(), "I18N: every row of the tables is used somewhere, no dead rows  [%s]" % str(unused))

	# 配置里和城镇里的每一段文字都在表里(它们本身就是键)
	var texts: PackedStringArray = titles.duplicate()
	for r in ItemDB.rarities() + ItemDB.slots() + ItemDB.tabs():
		texts.append(r["name"])
	texts.append_array(PackedStringArray(ItemDB.TYPE_NAMES))
	for key in ItemDB.STAT_INFO:
		texts.append(ItemDB.STAT_INFO[key]["name"])
	for id in ItemDB.ids():
		var def := ItemDB.item(id)
		texts.append(def.display_name)
		if def.desc != "":
			texts.append(def.desc)
	for group in ItemDB.sets():
		texts.append(group.display_name)
		if not group.desc.is_empty():
			texts.append(group.desc)
	texts.append_array(PackedStringArray(SkillDB.TYPE_NAMES))
	for def in SkillDB.skills():
		texts.append(def.display_name)
		texts.append(def.desc)
		if not def.attuned_desc.is_empty():
			texts.append(def.attuned_desc)
		for entry: Dictionary in def.weaves.values():
			texts.append(entry.name)
			texts.append(entry.desc)
			if entry.hit.has("debuff"):
				texts.append(entry.hit.debuff.name)
		for hit in def.hits:
			if hit.has("finish"):
				texts.append(hit.finish.name)
			if hit.has("debuff"):
				texts.append(str(hit["debuff"]["name"]))
	for id in MonsterDB.ids():
		texts.append(MonsterDB.monster(id).display_name)
		for skill in MonsterDB.monster(id).skills:
			if skill.display_name != "":
				texts.append(skill.display_name)   # 招的名字(出招时飘)
	for id in AilmentDB.ids():
		texts.append(AilmentDB.ailment(id).display_name)   # 异常状态的名字(中招时飘 / 状态图标里)
	texts.append_array(PackedStringArray(ItemDB.ELEMENT_NAMES))
	for d in WorldDB.difficulties():
		texts.append(d.display_name)
		if not d.hint.is_empty():
			texts.append(d.hint)
	for a in WorldDB.areas():
		texts.append(a.display_name)
		texts.append(a.blurb)
		for d in a.dungeons:
			texts.append(d.display_name)
			texts.append(d.desc)
	var town := TownDB.start_town()
	texts.append(town.display_name)
	for p in town.places:
		texts.append(p.display_name)
		for prop in p.props:
			if prop.has("label"):
				texts.append(prop["label"])
	for c in JobDB.classes():
		texts.append(c.display_name)
		texts.append(c.desc)
		if c.special != null:
			texts.append(c.special.name)
	for t in TraitDB.traits():
		texts.append(t.display_name)
		if t.desc != "":
			texts.append(t.desc)
	for q in QuestDB.quests():
		texts.append(q.display_name)
		texts.append(q.desc)
	texts.append_array(dialogue)
	texts.append_array(PackedStringArray(QuestDef.KIND_TEXTS))
	for a in AchievementDB.achievements():
		texts.append(a.display_name)
		texts.append(a.desc)
		texts.append(a.category)
	for stage in AchievementDB.stages():
		texts.append(stage.name)
	for id in BreakableDB.ids():
		texts.append(BreakableDB.breakable(id).display_name)   # 可破坏物的名字(任务的目标 / 日志里写)
	var untranslated: PackedStringArray = []
	for text in texts:
		if not catalog.has(text):
			untranslated.append(text)
	_check(not texts.is_empty() and untranslated.is_empty(), "I18N: every name / description in the config and in the town is in the tables  [%d texts, %s]" % [texts.size(), str(untranslated)])

## 多语言(二): 切换语言, 各界面就地跟着换; F2; 记住选择; 开局挑哪种语言
func _test_i18n_switch() -> void:
	_check(I18n.current() == "en" and I18n.t("PLAYER") == "PLAYER", "I18N: the tests run in English")
	_check(not I18n.set_locale("ja") and I18n.current() == "en", "I18N: a language that is not in the list is refused, nothing changes")
	var pick_ok := I18n._pick_locale("zh_CN", "en_US") == "zh_CN" and I18n._pick_locale("", "zh_CN") == "zh_CN" and I18n._pick_locale("", "zh_TW") == "zh_CN" \
		and I18n._pick_locale("", "en_GB") == "en" and I18n._pick_locale("", "ja_JP") == "en" and I18n._pick_locale("xx", "ja_JP") == "en"
	_check(pick_ok, "I18N: at startup the saved language wins, then the one closest to the system's (zh_TW -> zh_CN, en_GB -> en, ja -> English)")

	# 城镇里切到中文: HUD 就地重写
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var hud: CanvasLayer = main.get_node("HUD")
	var items: CanvasLayer = main.get_node("ItemUI")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var character_ui: CanvasLayer = main.get_node("CharacterUI")
	var world_map: CanvasLayer = main.get_node("WorldMapUI")
	_check(hud._player_title.text == "PLAYER" and hud.current_subtitle() == "TOWN  ·  Market Square", "I18N: the HUD starts in English")
	_check(I18n.set_locale("zh_CN") and I18n.current() == "zh_CN" and TranslationServer.get_locale() == "zh_CN", "I18N: switching sets the language everywhere")
	await _step(2)
	var help_has_items := false
	var help_has_f2 := false
	for label in hud._help.get_children():
		if label is Label and not label.is_queued_for_deletion():
			help_has_items = help_has_items or label.text.contains("物品栏")
			help_has_f2 = help_has_f2 or label.text.contains("F2  切换语言")
	_check(hud._player_title.text == "PLAYER" and hud._dungeon_title.text == "地下城" and hud.current_subtitle() == "城镇  ·  集市广场" and hud._rule_label.text.begins_with("命中规则"),
		"I18N: the HUD rewrites its texts in place")
	_check(help_has_items and help_has_f2, "I18N: the help panel is rebuilt in the new language and lists the language key")

	# 开着的窗口跟着换: 标题 / 按钮 / 提示 / 提示框
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _press("toggle_character")
	await _step(4)
	var tabs_ok: bool = items._tab_buttons.size() == 3
	for i in mini(3, items._tab_buttons.size()):
		tabs_ok = tabs_ok and items._tab_buttons[i].text == ["装备", "消耗品", "材料"][i]
	_check(tabs_ok and items._title.text == "装备" and items._sort.text == "整理" and items._hints[0].text == "右键: 穿上 / 使用" and items._hints[1].text == "Shift + 左键: 快速移动",
		"I18N: the inventory window follows the language")
	_check(skills_ui._title.text == "技能" and skills_ui._reset.text == "重置" and skills_ui._hints[0].text.begins_with("点 + / −") and skills_ui._hints[1].text.ends_with("拿下来"),
		"I18N: the skill window follows the language")
	_check(character_ui._title.text == "PLAYER" and character_ui._rows["class"]["value"] == "剑士",
		"I18N: the character window follows the language - its title is the character's name, which is never translated; the Class row is")
	await _mouse_move(items.slot_view(Inventory.Ref.bag("equipment", 0)).get_global_rect().get_center())
	var stat_name: String = items._tt_stats.get_child(0).text if items._tt_stats.get_child_count() > 0 else ""
	_check(items._tt_name.text == "铁剑" and items._tt_kind.text == "高级 · Lv.1 · 武器" and stat_name == "物理攻击力" and items._tt_desc.text == "镇上铁匠铺打的剑, 重心很稳, 手里轻快。" and items._tt_hint.text == "右键穿上  ·  拖出窗口 = 扔掉",
		"I18N: an item's tooltip is translated, names and stats included")
	await _mouse_move(skills_ui.tree_slot("rising_slash").get_global_rect().get_center())
	_check(skills_ui._tt_name.text == "升龙斩" and skills_ui._tt_kind.text == "剑士 · 主动攻击 · Lv.0/10" and skills_ui._tt_desc.text == "自下而上的一击, 把目标挑离地面。 技能格亮起时可提前按键。"
		and _tooltip_rows(skills_ui).get("可接") == "三连斩",
		"I18N: a skill's tooltip is translated")
	_check(ItemDB.slot_name("ring") == "Ring" and items.slot_view(Inventory.Ref.equip("ring")).caption == "Ring" and MonsterDB.monster("slime").display_name == "Slime" and I18n.t("Slime") == "史莱姆",
		"I18N: names in the config stay as written (they are the keys); they are translated when shown")
	var gate: Portal = _district_of_gate(game.place as PlaceMap, "sylvana").portals[0]
	_check(gate.sign_text() == PackedStringArray(["翠郁大陆", "Lv.1 ~ 6  ·  8 个地下城"]), "I18N: a gate's sign is built when it is drawn, so it follows too")

	# 大地图
	await _press("toggle_world_map")
	await _step(2)
	_check(world_map._title.text == "世界地图" and world_map._area_name.text == "翠郁大陆" and world_map._dungeon_name.text == "孢子温室" and world_map._enter.text == "进入地下城" and world_map._level_label.text == "你  ·  Lv.1",
		"I18N: the world map follows the language")
	await _mouse_click(world_map.area_center(WorldDB.area("sylvana")))
	await _step(2)
	await _mouse_click(world_map.chip(1).get_global_rect().get_center())
	_check(world_map.status_text() == "没解锁  ·  先通关「普通」", "I18N: the reason a difficulty is locked is translated")

	# F2: 大地图开着的时候也能换(它不拦这个键)——按真的按键(不是 _press 的动作事件): 大地图放不放行看的是"是不是换语言的键", 按事件的类型拦的话
	# 真的 F2 到不了 main.gd; 开着的窗口、HUD 都跟着换回英文, 横幅报一下新语言
	await _key_tap(KEY_F2)
	_check(I18n.current() == "en" and hud._banner.text == "Language: English" and world_map._title.text == "SYLVANA" and hud._player_title.text == "PLAYER" and hud.current_subtitle() == "TOWN  ·  Market Square"
		and items._tab_buttons[0].text == "Gear" and items._sort.text == "Sort" and skills_ui._title.text == "SKILLS" and character_ui._title.text == "PLAYER" and character_ui._rows["class"]["value"] == "Swordsman",
		"I18N: F2 switches back while the windows and the world map are open; a banner names the new language")
	await _step(60 * 3)
	_check(world_map.status_text() == "", "I18N: the locked-difficulty note expires and the status line is English again")
	await _press("toggle_world_map")
	await _drop(main)

	# 轮换: en -> zh_CN -> en
	main = await _spawn()
	await _press("switch_language")
	var first := I18n.current()
	await _press("switch_language")
	var second := I18n.current()
	_check(first == "zh_CN" and second == "en", "I18N: the language key cycles through the list  [%s -> %s]" % [first, second])

	# 记住选择: 存档文件里记下语言, 重新加载(= 下次开局)直接用它; 没有存档就按系统语言挑
	I18n.set_locale("zh_CN")
	var saved := FileAccess.file_exists(I18n.save_path)
	I18n._reset()
	I18n.ensure_loaded()
	var restored := I18n.current()
	DirAccess.remove_absolute(I18n.save_path)
	I18n._reset()
	I18n.ensure_loaded()
	var by_system := I18n.current()
	I18n.set_locale("en")
	_check(saved and restored == "zh_CN" and by_system == I18n._pick_locale("", OS.get_locale()),
		"I18N: the choice is written to the settings file and used on the next start; with no file the game follows the system language  [%s / %s]" % [restored, by_system])
	await _drop(main)

	# 地牢里: 黑屏过渡上的字、HUD 跟着换; 没有翻译的名字(测试地牢)原样显示; 飘字和学不了技能的原因
	I18n.set_locale("zh_CN")
	main = await _spawn()
	hud = main.get_node("HUD")
	game = _game(main)
	game.fade_time = 0.2   # 用真的黑屏过渡: 过渡设成 0 的话, 黑屏上的字写下后同一帧就被渐显清掉了
	game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))   # 不等它: 渐隐的时候黑屏上已经写着字了
	var fade := _fade_text(main)
	_check(fade == ["Test Dungeon", "地下城  ·  Lv.1  ·  1 个房间"],
		"I18N: the black screen names the place in the current language; a name with no translation stays as written  [%s]" % str(fade))
	await _settle(main)
	player = _player(main)
	_check(_hud_label(main, "sub") == "Lv.1  ·  1 个房间" and _hud_label(main, "lane").begins_with("纵深格") and hud._rule_label.text.begins_with("命中规则") and hud._dungeon_title.text == "地下城",
		"I18N: in a dungeon the HUD follows")
	var inv := player.inventory
	inv.equip_from(_ref_of(inv, "swift_boots"))
	_check(_floating(main, "需要 Lv.6"), "I18N: the reason an item cannot be equipped floats above the player in the current language")
	var book := player.skills
	var broke := SkillBook.new()   # 一点 SP 都没有的技能书
	var reasons: Array = [book.why_not_learn("triple_slash", 1), book.why_not_learn("triple_slash", 5), book.why_not_forget("rising_slash"), book.why_not_learn("focus", 30), broke.why_not_learn("basic_mastery", 1)]
	_check(reasons == ["需要 Lv.5", "需要升龙斩 Lv.3", "还没学", "需要基础精通 Lv.3", "SP 不够"],
		"I18N: why a skill cannot be learned / forgotten is translated  [%s]" % str(reasons))
	_check(WorldDB.dungeon("forest_trail").describe(WorldDB.difficulty(1)) == "Lv.1  ·  6 个房间  ·  冒险" and WorldDB.area("sylvana").describe() == "Lv.1 ~ 6  ·  8 个地下城"
		and ItemDB.describe_effect({"hp_pct": 30}) == "回复最大HP的 30%" and ItemDB.stat_name("atk") == "物理攻击力" and ItemDB.type_name(ItemDB.item("iron_sword")) == "装备"
		and SkillDB.type_name(SkillDB.skill("rising_slash")) == "主动攻击" and SkillDB.value_lines(SkillDB.skill("rising_slash"), 1)[0]["label"] == "伤害",
		"I18N: what the data layer builds (descriptions, effect text, stat names, tooltip rows) comes out in the current language")
	I18n.set_locale("en")
	_check(I18n.current() == "en" and I18n.t("PLAYER") == "PLAYER" and _hud_label(main, "sub") == "Lv.1  ·  1 room" and hud._rule_label.text.begins_with("Hit rule:"),
		"I18N: back to English (the dungeon HUD follows), ready for anything that runs later")
	await _drop(main)
	DirAccess.remove_absolute(I18n.save_path)

## 多语言(三): 可数的话按数量挑形式(I18n.n)。英文(源语言)1 是单数、其余是复数; 中文只有一种形式; 有三种形式的语言(临时注册的一份俄语资源)
## 按引擎自带的规则挑; 写到这几句的地方(HUD 的状态面板、选人界面)跟着对
func _test_i18n_plural() -> void:
	# 英文: 地牢 / 区域的说明
	var probe := GameData.DungeonDef.new("probe", "Probe", 3, 1)
	var one_room := probe.describe() == "Lv.3  ·  1 room"
	probe.room_count = 9
	var many_rooms := probe.describe() == "Lv.3  ·  9 rooms"
	var area := GameData.AreaDef.new("probe", "Probe")
	area.levels = Vector2i(1, 6)
	area.dungeons.append(probe)
	var one_dungeon := area.describe() == "Lv.1 ~ 6  ·  1 dungeon"
	area.dungeons.append(GameData.DungeonDef.new("probe2", "Probe 2", 6, 5))
	var many_dungeons := area.describe() == "Lv.1 ~ 6  ·  2 dungeons" and WorldDB.dungeon("forest_trail").describe() == "Lv.1  ·  6 rooms" and WorldDB.area("sylvana").describe() == "Lv.1 ~ 6  ·  8 dungeons"
	_check(one_room and many_rooms and one_dungeon and many_dungeons, "PLURAL: in English a count of 1 is singular and any other count is plural (rooms, dungeons); the config's own dungeons and areas read the same way")

	# 分格的说明(HUD 的状态面板)
	var main := await _spawn_main()
	var arena: Arena = _room(main).arena
	arena.lane_mode = Arena.LaneMode.FIXED_COUNT
	arena.lane_count = 1
	await _step(2)
	var one_lane := arena.describe_lanes() == "1 lane x 256px (by count)" and _hud_label(main, "lanes") == "1 lane x 256px (by count)"
	arena.lane_count = 3
	await _step(2)
	var many_lanes := arena.describe_lanes() == "3 lanes x 85px (by count)" and _hud_label(main, "lanes") == "3 lanes x 85px (by count)"
	await _drop(main)
	_check(one_lane and many_lanes, "PLURAL: the lane line of the status panel says '1 lane', but '3 lanes'")

	# 选人界面: 通关过几个地牢
	var save := _sample_save()
	save["cleared"] = {"forest_trail": 1}
	SaveDB.write(save)
	var title := await _spawn_title()
	var title_one := title.slot_detail_text().ends_with("1 dungeon cleared")
	save["cleared"] = {}
	SaveDB.write(save)
	title.refresh()
	await _step(2)
	var title_zero := title.slot_detail_text().ends_with("0 dungeons cleared")
	SaveDB.write(_sample_save())
	title.refresh()
	await _step(2)
	var title_two := title.slot_detail_text().ends_with("2 dungeons cleared")
	_check(title_one and title_zero and title_two, "TITLE: the character slot says '1 dungeon cleared', but '0 / 2 dungeons cleared'")

	# 中文只有一种形式: 什么数量都是同一句
	I18n.set_locale("zh_CN")
	probe.room_count = 1
	var zh_one := probe.describe() == "Lv.3  ·  1 个房间" and WorldDB.dungeon("forest_trail").describe() == "Lv.1  ·  6 个房间"
	probe.room_count = 9
	var zh_many := probe.describe() == "Lv.3  ·  9 个房间" and area.describe() == "Lv.1 ~ 6  ·  2 个地下城" and WorldDB.area("sylvana").describe() == "Lv.1 ~ 6  ·  8 个地下城"
	save["cleared"] = {"forest_trail": 1}
	SaveDB.write(save)
	title.refresh()
	await _step(2)
	var zh_title := title.slot_detail_text().ends_with("通关过 1 个地下城")
	I18n.set_locale("en")
	title.queue_free()
	await get_tree().process_frame
	_check(zh_one and zh_many and zh_title, "PLURAL: Chinese has one form for every count (个房间 / 个地下城), on the character select too")

	# 有多种形式的语言按它自己的规则挑: 临时注册一份俄语的资源。引擎的规则: 以 1 结尾但不以 11 结尾是第 1 种,
	# 以 2 ~ 4 结尾(不是 12 ~ 14)是第 2 种, 其余是第 3 种
	var ru := Translation.new()
	ru.locale = "ru"
	ru.add_plural_message("probe apple", ["%d яблоко", "%d яблока", "%d яблок"])
	TranslationServer.add_translation(ru)
	TranslationServer.set_locale("ru")
	var forms: Array = ["%d яблоко", "%d яблока", "%d яблок"]
	var ru_ok := true
	for n in [1, 21, 101, 1001]:
		ru_ok = ru_ok and I18n.n("probe apple", "probe apples", n, [n]) == forms[0] % n
	for n in [2, 3, 4, 22, 24, 102]:
		ru_ok = ru_ok and I18n.n("probe apple", "probe apples", n, [n]) == forms[1] % n
	for n in [0, 5, 11, 14, 25, 100]:
		ru_ok = ru_ok and I18n.n("probe apple", "probe apples", n, [n]) == forms[2] % n
	# 这种语言里没有的话退回英文: 1 是单数, 其余是复数
	ru_ok = ru_ok and I18n.n("probe pear", "probe pears", 1, []) == "probe pear" and I18n.n("probe pear", "probe pears", 3, []) == "probe pears"
	TranslationServer.remove_translation(ru)
	TranslationServer.set_locale("en")
	_check(ru_ok, "PLURAL: a language with several forms gets the one its own rule picks (a Russian resource added at run time: 1 / 21 / 101, 2 ~ 4 / 22 ~ 24 / 102, everything else); a string it lacks falls back to the English singular / plural")
	_wipe_save()
	DirAccess.remove_absolute(I18n.save_path)

## 多语言(四): 数字的写法(I18n.num)。千分位 / 小数点配在语言列表的 numbers 里, 没写的语言按英文的写法; 数字的字形由引擎按 locale 换;
## 写坏的 numbers 报出来、当没写; 金币 / 经验 / 小数的调用点跟着语言走
func _test_i18n_numbers() -> void:
	# 真正的配置: 英文和中文都是千分位 , 小数点 .; 语言列表里没有的语言按英文的写法
	var style_ok := I18n.number_format() == {"group": ",", "decimal": "."} and I18n.number_format("zh_CN") == {"group": ",", "decimal": "."} and I18n.number_format("xx") == {"group": ",", "decimal": "."}
	var whole_ok := I18n.num(0) == "0" and I18n.num(7) == "7" and I18n.num(999) == "999" and I18n.num(1000) == "1,000" and I18n.num(1234) == "1,234" and I18n.num(1000000) == "1,000,000" \
		and I18n.num(1234567) == "1,234,567" and I18n.num(-1500) == "-1,500" and I18n.num(-1234567) == "-1,234,567"
	var decimals_ok := I18n.num(1.4) == "1" and I18n.num(1.6) == "2" and I18n.num(2.5, 1) == "2.5" and I18n.num(2.0, 1) == "2.0" and I18n.num(2.456, 2) == "2.46" \
		and I18n.num(1234.567, 2) == "1,234.57" and I18n.num(1234567.0, 3) == "1,234,567.000" and I18n.num(2.5) == "2" and I18n.num(3.5) == "4"
	var zero_ok := I18n.num(-0.2) == "0" and I18n.num(-0.2, 1) == "-0.2" and I18n.num(-0.004, 2) == "0.00" and I18n.num(-0.006, 2) == "-0.01"
	TranslationServer.set_locale("zh_CN")
	var zh_ok := I18n.num(1234567) == "1,234,567" and I18n.num(1234.5, 1) == "1,234.5"
	TranslationServer.set_locale("en")
	_check(style_ok and whole_ok and decimals_ok and zero_ok and zh_ok,
		"NUMBERS: I18n.num groups the thousands and keeps as many decimals as asked for (exactly half rounds to even, as the engine's % does); English and Chinese both use , and . in languages.json, a language without an entry uses the English way; a value that rounds to zero carries no minus")

	# 别的写法(直接喂一份语言列表): 千分位 . 小数点 , / 千分位是空格; 千分位是空串 = 不分组; 没写 numbers = 英文的写法
	I18n._reset()
	I18n._parse([{"id": "en", "name": "English", "numbers": {"group": ".", "decimal": ","}}, {"id": "zh_CN", "name": "简体中文", "numbers": {"group": " ", "decimal": ","}}])
	I18n._loaded = true   # 用喂进去的这一份, 不去读真正的配置
	var dotted := I18n.errors.is_empty() and I18n.number_format() == {"group": ".", "decimal": ","} and I18n.num(1234567) == "1.234.567" and I18n.num(1234567.5, 1) == "1.234.567,5" \
		and I18n.num(-1234567.25, 2) == "-1.234.567,25" and I18n.num(999) == "999"
	# 问别的语言的写法不用先切过去; 表里没有的语言按英文的写法
	var asked := I18n.number_format("zh_CN") == {"group": " ", "decimal": ","} and I18n.number_format("xx") == {"group": ",", "decimal": "."}
	TranslationServer.set_locale("zh_CN")
	var spaced := I18n.number_format() == {"group": " ", "decimal": ","} and I18n.num(1234567) == "1 234 567" and I18n.num(1000.5, 1) == "1 000,5" \
		and I18n.number_format("en") == {"group": ".", "decimal": ","}
	TranslationServer.set_locale("en")
	_check(dotted and spaced and asked, "NUMBERS: the thousands separator and the decimal point come from the language's numbers entry (dot / comma, a space / comma); number_format asks for any language without switching to it")
	I18n._reset()
	I18n._parse([{"id": "en", "name": "English", "numbers": {"group": ""}}, {"id": "zh_CN", "name": "简体中文"}])
	I18n._loaded = true
	TranslationServer.set_locale("zh_CN")
	var other_default := I18n.errors.is_empty() and I18n.number_format() == {"group": ",", "decimal": "."}
	TranslationServer.set_locale("en")
	_check(I18n.num(1234567) == "1234567" and I18n.num(1234.5, 1) == "1234.5" and I18n.number_format() == {"group": "", "decimal": "."} and other_default,
		"NUMBERS: an empty group means no grouping; a language without numbers uses the English way (its neighbour in the list may still set one)")

	# 写坏的 numbers: 每一处都报出来, 那一项当没写
	I18n._reset()
	I18n._parse([{"id": "en", "name": "English", "numbers": "1.234,56"}, {"id": "zh_CN", "name": "简体中文", "numbers": {"group": ".", "decimal": ".", "thousands": ","}}])
	I18n._loaded = true
	var broken: int = I18n.errors.size()
	var said := str(I18n.errors)
	var recovered := I18n.number_format("en") == {"group": ",", "decimal": "."} and I18n.number_format("zh_CN") == {"group": ",", "decimal": "."}
	I18n._reset()
	I18n._parse([{"id": "en", "name": "English", "numbers": {"group": 5, "decimal": ""}}, {"id": "zh_CN", "name": "简体中文", "numbers": {"decimal": 7}}])
	I18n._loaded = true
	var mistyped: int = I18n.errors.size()
	var defaulted := I18n.number_format("en") == {"group": ",", "decimal": "."} and I18n.number_format("zh_CN") == {"group": ",", "decimal": "."}
	I18n._reset()
	I18n.ensure_loaded()
	_check(broken == 3 and recovered and said.contains("不是一个对象") and said.contains("thousands") and said.contains("同一个字") and mistyped == 3 and defaulted \
		and I18n.errors.is_empty() and I18n.number_format("zh_CN") == {"group": ",", "decimal": "."},
		"NUMBERS: a broken numbers entry is reported (not an object, an unknown field, the same character for both separators, a separator that is not a string or is empty) and that entry falls back to the English way; the real list reloads clean")

	# 数字的字形由引擎按 locale 换(en / zh_CN 不在它的表里, 还是 0 ~ 9): 阿拉伯文是阿拉伯文数字, 千分位 / 小数点照这种语言的写法(没配 = 英文的写法)
	TranslationServer.set_locale("ar")
	var arabic_digit := func(digits: String) -> String: return TranslationServer.format_number(digits, "ar")
	var arabic: bool = I18n.num(1234567.5, 1) == "%s,%s,%s.%s" % [arabic_digit.call("1"), arabic_digit.call("234"), arabic_digit.call("567"), arabic_digit.call("5")] \
		and I18n.num(999) == arabic_digit.call("999") and I18n.num(-1234) == "-" + arabic_digit.call("1") + "," + arabic_digit.call("234")
	TranslationServer.set_locale("zh_CN")
	var same_digits := I18n.num(1234.5, 1) == "1,234.5"
	TranslationServer.set_locale("en")
	_check(arabic and same_digits, "NUMBERS: the shape of the digits is the engine's business (TranslationServer.format_number by the locale) - Arabic gets its own digits around our separators, Chinese keeps 0-9")

	# 调用点跟着写法走: 喂一份"英文千分位 . 小数点 , 简体中文千分位是空格"的列表, 给人物 20 级 1234 点经验(升到 21 级要 1915)、1234 金币, 通关过一个地牢
	I18n._reset()
	I18n._parse([{"id": "en", "name": "English", "numbers": {"group": ".", "decimal": ","}}, {"id": "zh_CN", "name": "简体中文", "numbers": {"group": " ", "decimal": ","}}])
	I18n._loaded = true
	I18n.set_locale("zh_CN")
	var save := _sample_save()
	save["player"]["level"] = 20
	save["player"]["exp"] = 1234
	save["cleared"] = {"forest_trail": 1}
	SaveDB.write(save)
	var title := await _spawn_title()
	var title_ok := title.slot_detail_text() == "EXP 1 234 / 1 915      ·      通关过 1 个地下城"
	title.queue_free()
	await get_tree().process_frame

	var main := await _spawn_saved()
	var game := _game(main)
	var player := _player(main)
	var character_ui: CanvasLayer = main.get_node("CharacterUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	await _press("toggle_character")
	await _step(2)
	var exp_ok: bool = character_ui._exp_label.text == "1 234 / 1 915  ·  64,44%" and items._sell_text(ItemDB.item("worldbreaker")) == "出售价  6 500 G" \
		and character_ui.exp_bar().count_text() == "1 234 / 1 915" and character_ui.exp_bar().percent_text() == "64,44%" and items.gold_text() == "1 234 G"
	await _press("toggle_character")
	await _step(2)

	# 商店的金币、地上的金币堆和捡起来时飘的字
	var shop_ui: ShopUI = main.get_node("ShopUI")
	var town := game.place as PlaceMap
	var south := town.place_at(Vector2i(0, 1))
	town.jump_to(south.cell)
	await _step(2)
	var merchant := _npc_of(south, "Merchant")
	player.global_position = merchant.global_position + Vector2(60.0, 40.0)
	await _step(2)
	game.open_shop("general_store")
	await _step(2)
	var gold_ok := shop_ui.gold_text() == "1 234 G"
	shop_ui.close()

	# 商店里上了七位数的数(喂一家测试用的商店, 店员还是那个商人: 没有店员的商店下一帧就被 Game 关掉): 货单每一行的价钱、
	# 货单的提示框(买 / 卖 / 回购)、状态行、卖东西的确认框、右上角的金币。
	# 卖的页里"每个 / 一共"要出现大数, 得有一种叠堆的东西卖出大价钱(装备不叠堆, 每行只有一个): 把小药的定价临时改成 2000000(每个 500 000 G),
	# 拍完恢复。传说的世界破灭者(每个 6 500 G)卖的时候先弹确认框
	ShopDB._reset()
	ShopDB._parse({"gold": {"name": "Gold", "color": "#ffd96a", "max": 200000000}, "sell_ratio": 0.25, "buyback_max": 24,
		"shops": [{"id": "probe", "name": "Probe Shop", "goods": [{"id": "potion_hp_small", "price": 1234567}, {"id": "potion_hp_large", "price": 2345678}]}]})
	ShopDB._loaded = true
	player.inventory.add_gold(9876543)
	player.inventory.add(ItemDB.item("worldbreaker"), 3)
	game.open_shop("probe", merchant)
	await _step(2)
	var shop_ok := shop_ui.gold_text() == "9 877 777 G" and shop_ui.row(0).price_text() == "1 234 567 G"
	await _mouse_move(shop_ui.row(0).get_global_rect().get_center())
	await _step(2)
	shop_ok = shop_ok and items._tt_price.text == "价格  1 234 567 G"
	await _mouse_click(shop_ui.row(0).get_global_rect().get_center())
	await _step(2)
	shop_ok = shop_ok and shop_ui.status_text() == "买了  -1 234 567 G" and shop_ui.gold_text() == "8 643 210 G"
	var potion := ItemDB.item("potion_hp_small")
	var real_price := potion.price
	potion.price = 2000000
	await _mouse_click(shop_ui.tab_button(1).get_global_rect().get_center())
	await _step(2)
	var stack_row := -1
	for i in shop_ui.row_count():
		if shop_ui.row(i).def != null and shop_ui.row(i).def.id == "potion_hp_small" and shop_ui.row(i).count > 1:
			stack_row = i
			break
	if stack_row >= 0 and shop_ui.row(stack_row).count == 6:
		await _mouse_move(shop_ui.row(stack_row).get_global_rect().get_center())
		await _step(2)
		shop_ok = shop_ok and items._tt_price.text == "出售价  每个 500 000 G（一共 3 000 000 G）"
		await _mouse_click(shop_ui.row(stack_row).get_global_rect().get_center())
		await _step(2)
		shop_ok = shop_ok and shop_ui.status_text() == "卖了  +3 000 000 G"
	else:
		shop_ok = false
	var legend_row := -1
	for i in shop_ui.row_count():
		if shop_ui.row(i).def != null and shop_ui.row(i).def.id == "worldbreaker":
			legend_row = i
			break
	if legend_row >= 0:
		await _mouse_move(shop_ui.row(legend_row).get_global_rect().get_center())
		await _step(2)
		shop_ok = shop_ok and items._tt_price.text == "出售价  6 500 G"
		await _mouse_click(shop_ui.row(legend_row).get_global_rect().get_center())
		await _step(2)
		shop_ok = shop_ok and shop_ui.confirm_hint_text() == "卖掉能得到 6 500 G。之后可以在这家商店回购。"
		await _mouse_click(shop_ui.confirm_yes().get_global_rect().get_center())
		await _step(2)
		shop_ok = shop_ok and shop_ui.status_text() == "卖了  +6 500 G"
	else:
		shop_ok = false
	await _mouse_click(shop_ui.tab_button(2).get_global_rect().get_center())
	await _step(2)
	shop_ok = shop_ok and shop_ui.row_count() == 2 and shop_ui.row(0).price_text() == "6 500 G" and shop_ui.row(1).price_text() == "3 000 000 G"
	await _mouse_move(shop_ui.row(1).get_global_rect().get_center())
	await _step(2)
	shop_ok = shop_ok and items._tt_price.text == "价格  3 000 000 G"
	await _mouse_click(shop_ui.row(1).get_global_rect().get_center())
	await _step(2)
	shop_ok = shop_ok and shop_ui.status_text() == "回购了  -3 000 000 G" and shop_ui.gold_text() == "8 649 710 G"
	shop_ui.close()
	potion.price = real_price
	ShopDB._reset()
	ShopDB.ensure_loaded()
	await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	await _step(2)
	var spot := _at(main, Vector2(600, 464))
	player.global_position = _at(main, Vector2(300, 464))
	await _step(2)
	var pile := GroundGold.place(_room(main).world, _room(main).arena, spot, 1234567)
	await _step(2)
	gold_ok = gold_ok and pile.text() == "1 234 567 G"
	player.global_position = spot + Vector2(30.0, 0.0)
	await _step(2)
	gold_ok = gold_ok and not is_instance_valid(pile) and _floating(main, "+1 234 567 G")

	# 技能提示框里的秒数、大地图的难度倍率、结算画面的经验和金币
	var searing := SkillDB.value_lines(SkillDB.skill("searing_ground"), 1)
	var seconds_ok := false
	var duration_ok := false
	for line: Dictionary in searing:
		if line["label"] == I18n.t("Interval"):
			seconds_ok = line["text"] == "0,5 秒"
		if line["label"] == I18n.t("Duration"):
			duration_ok = line["text"] == "3 秒  (3,1 秒)"
	var clear_ui: ClearUI = main.get_node("ClearUI")
	var run := RunLog.new(_test_dungeon_def(), WorldDB.difficulty(1), 20)
	run.add_exp(45678)
	run.add_gold(1234567)
	clear_ui.show_results(run)
	await _step(2)
	var results_ok: bool = clear_ui.rows()[I18n.t("EXP gained")] == "+45 678" and clear_ui.rows()[I18n.t("Gold")] == "+1 234 567 G"
	clear_ui.hide_results()
	await _drop(main)
	_check(title_ok and exp_ok and gold_ok, "NUMBERS: exp and gold follow the language's way of writing numbers wherever they are shown - the character select, the character window and its exp bar, the sell line of a tooltip, the inventory window's gold tag, the shop's gold, the pile on the ground, '+N G' over a picked-up pile")
	_check(shop_ok, "NUMBERS: in a shop every amount follows the language - a row's price, the tooltip on the Buy / Sell / Buy back pages (each and all), the gold in the window, the status line of buying / selling / buying back, the confirmation before selling")
	_check(seconds_ok and duration_ok and WorldMapUI._mult(1.5) == "1,5" and WorldMapUI._mult(2.0) == "2" and results_ok,
		"NUMBERS: decimals use the language's decimal point (seconds in a skill tooltip, the difficulty multipliers on the world map, the exp percentage); the results screen groups exp and gold")

	# 收尾: 语言回英文, 真正的语言列表重新读一遍; 设置和存档是测试自己的文件, 清掉
	I18n._reset()
	I18n.ensure_loaded()
	I18n.set_locale("en")
	_wipe_save()
	DirAccess.remove_absolute(I18n.save_path)
