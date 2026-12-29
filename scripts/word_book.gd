class_name RuneWordBook
extends Control
## 白装镶嵌工坊的符文之语手册。初阶、进阶各有独立的同孔与全部筛选，右侧只读取已发现配方的顺序、效果和材料缺口。
## 切换行、返回及翻阅均不消耗材料。复刻由 SocketPanel 交给 RuneWords 二次校验并结算。
## 缺少稀有材料时可跳到工坊查看掉落，不为未知配方计算材料缺口。
signal find_boss(id: String)
signal changed
signal go_back
signal try_clue
signal copy_word

const GOLD := WardrobeTrim.GOLD
const LIGHT := WardrobeTrim.LIGHT
const TEXT := WardrobeTrim.TEXT
const MUTED := WardrobeTrim.MUTED
const EDGE := WardrobeTrim.EDGE
const GOOD := Color("96e4bb")
const BAD := Color("ffab97")

const MID := 711
var selected := ""
var advanced := false
var same_size := true
var known := false
var sequence: Array[String] = []
var _sizes := {}
var _known: Array[String] = []
var _ids: Array[String] = []
var _rows: Array[Button] = []
var _basic: Button
var _advanced: Button
var _page: Array[String] = []
var _sources: Array[Button] = []
var _source_ids: Array[String] = []
var _same: Button
var _all: Button
var _back: Button
var _action: Button
var _detail: Label
var _base := BaseDisplay.new()
var _equipment := ""
var _status := ""
var _help := ""
var _shortage := false
var _loses_word := false

func _ready() -> void:
	hide()
	_basic = _button(Rect2(21, 61, 129, 32), show_advanced.bind(false))
	_advanced = _button(Rect2(156, 61, 129, 32), show_advanced.bind(true))
	_same = _button(Rect2(21, 100, 129, 32), _filter.bind(true))
	_all = _button(Rect2(156, 100, 129, 32), _filter.bind(false))
	for b: Button in [_basic, _advanced, _same, _all]:
		b.toggle_mode = true
		b.add_theme_font_size_override("font_size", 13)
	_back = _button(Rect2(944, 12, 150, 29), go_back.emit)
	for i in 2:
		_sources.append(_button(Rect2(0, 514, 258, 32), _find_source.bind(i)))
	_action = _button(Rect2(MID - 123, 566, 246, 43), _act)
	_action.add_theme_color_override("font_color", LIGHT)
	for n in range(3, 6):
		for id in RuneWords.ids(n):
			_sizes[id] = n
	for i in maxi(_tier(false).size(), _tier(true).size()):
		var row := _button(Rect2(21, 144 + i * 45, 264, 41), _pick.bind(i))
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			row.add_theme_stylebox_override(state, BattleTrim.empty_panel())
		row.draw.connect(_draw_row.bind(row, i))
		_rows.append(row)
	_base.position = Vector2(718, 260)
	_base.size = Vector2(372, 137)
	add_child(_base)
	_detail = UiKit.label("", TEXT, 15)
	_detail.position = Vector2(346, 297)
	_detail.size = Vector2(342, 94)
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_detail)

func _button(bounds: Rect2, action: Callable) -> Button:
	var b := UiKit.button("")
	WardrobeTrim.button(b)
	b.position = bounds.position
	b.size = bounds.size
	b.pressed.connect(action)
	add_child(b)
	return b

func _find_source(index: int) -> void:
	if known and index < _source_ids.size():
		find_boss.emit(_source_ids[index])

func _tier(high: bool, n := 0) -> Array[String]:
	var result: Array[String] = []
	for id in RuneWords.ids(n):
		if RuneWords.advanced(id) == high:
			result.append(id)
	return result

func show_advanced(on := true) -> void:
	advanced = on
	changed.emit()

func _filter(same: bool) -> void:
	same_size = same
	changed.emit()

func _pick(index: int) -> void:
	selected = _ids[index]
	changed.emit()

func _act() -> void:
	if not visible or _action.disabled:
		return
	if known:
		copy_word.emit()
	else:
		try_clue.emit()

func open(preferred: String, count: int, rare := false) -> void:
	selected = preferred
	advanced = RuneWords.advanced(selected) if selected in _sizes else rare
	if _tier(advanced).is_empty():
		advanced = not advanced
	same_size = _sizes.get(selected, count) == count and not _tier(advanced, count).is_empty()
	show()

func sync(inv: Inventory, ref: Inventory.Ref, piece: ItemStack) -> void:
	var n := piece.sockets.size()
	_page = _tier(advanced)
	var fitting := _tier(advanced, n)
	if fitting.is_empty():
		same_size = false
	_ids = fitting if same_size else _page
	if _ids.is_empty():
		go_back.emit()
		return
	if selected not in _ids:
		selected = _ids.front()
	_known.clear()
	for id in inv.words:
		if id in _page:
			_known.append(id)
	_basic.text = I18n.t("Basic words")
	_advanced.text = I18n.t("Advanced words")
	_basic.disabled = _tier(false).is_empty()
	_advanced.disabled = _tier(true).is_empty()
	_basic.set_pressed_no_signal(not advanced)
	_advanced.set_pressed_no_signal(advanced)
	_source_ids.clear()
	_same.text = I18n.f("%d sockets", [n])
	_same.disabled = fitting.is_empty()
	_all.text = I18n.t("All words")
	_same.set_pressed_no_signal(same_size)
	_all.set_pressed_no_signal(not same_size)
	_back.text = I18n.t("Back to workshop")
	_equipment = "%s  ·  %s" % [I18n.t(piece.def.display_name), I18n.f("%d sockets", [n])]
	for i in _rows.size():
		_rows[i].visible = i < _ids.size()
		_rows[i].queue_redraw()
	_shortage = false
	_loses_word = false
	known = selected in _known
	sequence.clear()
	var fits: bool = _sizes[selected] == n
	_status = I18n.t("Fits this item") if fits else I18n.f("Requires %d sockets. This item has %d.", [_sizes[selected], n])
	_action.disabled = not fits
	if known:
		sequence = RuneWords.order(selected)
		_detail.text = RuneWords.description(selected)
		_action.text = I18n.t("Recreate word")
		_help = I18n.t("Fitted materials count toward the cost. Surplus materials return to the bag.")
		if fits:
			var issue := RuneWords.problem(inv, ref, piece, selected)
			_action.disabled = issue != ""
			if _action.disabled:
				_status = issue
				var missing := RuneWords.shortage(inv, piece, selected)
				if not missing.is_empty():
					_shortage = true
					var parts: Array[String] = []
					for id: String in missing:
						parts.append("%s ×%d" % [I18n.t(ItemDB.item(id).display_name), missing[id]])
						if id in HeartDB.ids():
							_source_ids.append(id)
					_help = I18n.f("Short by  ·  %s", ["  ·  ".join(parts.slice(0, 3))])
					if parts.size() > 3:
						_help += "\n" + "  ·  ".join(parts.slice(3))
			else:
				var current := RuneWords.on_piece(piece)
				if current != "" and current != selected:
					_loses_word = true
					_status = I18n.f("Will deactivate  ·  %s", [RuneWords.title(current)])
	else:
		_detail.text = RuneWords.clue(selected)
		_action.text = I18n.t("Pin clue in workshop")
		_help = I18n.t("Fill every socket from left to right. The right order records the word.")
	_base.sync(inv, piece, sequence if known and fits else piece.sockets)
	for i in _sources.size():
		var link := _sources[i]
		link.visible = i < _source_ids.size()
		if link.visible:
			link.position.x = MID - 129 + (2 * i + 1 - _source_ids.size()) * 134
			link.text = I18n.f("Find drops  ·  %s", [I18n.t(ItemDB.item(_source_ids[i]).display_name)])
	queue_redraw()

func _draw_row(row: Button, i: int) -> void:
	if not visible or i >= _ids.size():
		return
	var id := _ids[i]
	var active := id == selected
	var frame := BattleTrim.bevel(Rect2(Vector2.ZERO, row.size), 6)
	row.draw_colored_polygon(frame, Color("4b3436") if active else WardrobeTrim.SHADE)
	BattleTrim.line(row, frame, LIGHT if active or row.is_hovered() else Color(EDGE, 0.46))
	if id in _known:
		UiKit.draw_compass(row, Vector2(21, 20), 10, GOOD)
	else:
		UiKit.draw_lock(row, Vector2(21, 27), MUTED, 1.3)
	BattleTrim.text(row, Rect2(41, 0, 144, 41), RuneWords.title(id), 16, LIGHT if active else TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	BattleTrim.text(row, Rect2(185, 0, 66, 41), I18n.f("%d sockets", [_sizes[id]]), 13, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)

func _center(y: int, value: String, px: int, tint: Color) -> void:
	BattleTrim.text(self, Rect2(331, y, 760, 28), value, px, tint)

func _draw() -> void:
	if not visible or selected not in _ids:
		return
	WardrobeTrim._draw_frame(self, 306)
	BattleTrim.text(self, Rect2(18, 12, 270, 28), I18n.t("Rune words"), 19, LIGHT)
	BattleTrim.text(self, Rect2(332, 12, 588, 28), _equipment, 15, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	BattleTrim.text(self, Rect2(20, 570, 266, 26), I18n.f("Discovered %d/%d", [_known.size(), _page.size()]), 15, GOLD)
	var step := 258.0 / _page.size()
	for i in _page.size():
		draw_rect(Rect2(26 + i * step, 605, step - 4, 4), GOOD if i < _known.size() else EDGE)
	_center(75, RuneWords.title(selected), 25, LIGHT)
	_center(112, I18n.f("%d sockets", [_sizes[selected]]), 14, MUTED)
	for x in [MID - 213, MID + 213]:
		draw_line(Vector2(x - 38, 89), Vector2(x + 38, 89), EDGE)
		UiKit.draw_compass(self, Vector2(x, 89), 9, GOLD)
	_draw_order()
	var frame := BattleTrim.bevel(Rect2(331, 260, 372, 137), 10)
	draw_colored_polygon(frame, Color("1c2a30") if known else Color("2c232f"))
	BattleTrim.line(self, frame, Color(GOOD if known else GOLD, 0.36))
	BattleTrim.text(self, Rect2(343, 267, 348, 28), I18n.t("Word effect") if known else I18n.t("Unsolved clue"), 16, GOOD if known else GOLD)
	_center(413, _status, 16, BAD if _loses_word else (MUTED if _action.disabled else GOOD))
	var help_lines := _help.split("\n")
	for i in help_lines.size():
		_center((445 if help_lines.size() > 1 else 457) + i * 26, help_lines[i], 14, BAD if _shortage else TEXT)

func _draw_order() -> void:
	var n: int = _sizes[selected]
	draw_line(Vector2(MID - 62 * (n - 1), 185), Vector2(MID + 62 * (n - 1), 185), EDGE, 2)
	for i in n:
		var x := MID + (2 * i - n + 1) * 62
		var rect := Rect2(x - 34, 151, 68, 68)
		var edge := BattleTrim.bevel(rect, 8)
		draw_colored_polygon(edge, WardrobeTrim.SHADE)
		if known:
			var id := sequence[i]
			var def := ItemDB.item(id)
			var tint := Color(WhiteSockets.materials()[id].color)
			BattleTrim.line(self, edge, tint, 1.8)
			var icon := RealmArt.item_icon(def)
			if icon != null:
				draw_texture_rect(icon, rect.grow(-6), false)
			BattleTrim.text(self, Rect2(x - 59, 224, 118, 24), I18n.t(def.display_name), 13, tint)
		else:
			BattleTrim.line(self, edge, EDGE, 1.5)
			UiKit.draw_compass(self, rect.get_center(), 26, Color(GOLD, 0.1))
			BattleTrim.text(self, rect, "?", 25, GOLD)
			BattleTrim.text(self, Rect2(x - 59, 224, 118, 24), str(i + 1), 13, MUTED)

## 工坊和手册使用同一张底材说明。未发现的配方不传入目标孔序。
## 状态取自实际穿戴结算使用的规则，展示不会赋予词条、修改装备或提前记录配方。
class BaseDisplay extends Control:
	var heading := ""
	var quality := ""
	var current := ""
	var forecast := ""
	var state_text := ""
	var priority := ""
	var effect := UiKit.label("", WardrobeTrim.TEXT, 14)
	var _accent := WardrobeTrim.GOLD

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		effect.position = Vector2(15, 32)
		effect.size = Vector2(size.x - 30, 47)
		effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		effect.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		effect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(effect)

	func sync(inv: Inventory, piece: ItemStack, proposed: Array[String]) -> void:
		var title := BaseTraits.title(piece.def)
		visible = not title.is_empty()
		if not visible:
			return
		heading = I18n.f("Gear trait  ·  %s", [title])
		quality = I18n.f("Base quality %d%%", [BaseTraits.quality(piece)])
		effect.text = BaseTraits.describe(piece)
		current = BaseTraits.status(inv, piece, piece.sockets)
		priority = BaseTraits.priority(inv,piece,proposed)
		forecast = current
		state_text = I18n.f("Current · %s", [current])
		_accent = WardrobeTrim.MUTED if piece.is_broken() else WardrobeTrim.GOLD
		if proposed != piece.sockets:
			forecast = BaseTraits.status(inv, piece, proposed)
			state_text = I18n.f("Preview · %s", [forecast]) if current == forecast else "%s → %s" % [current, forecast]
			if current != forecast:
				_accent = Color("ffab97") if RuneWords.match_id(proposed).is_empty() else WardrobeTrim.LIGHT
		queue_redraw()

	func _draw() -> void:
		var frame := BattleTrim.bevel(Rect2(Vector2.ZERO, size), 9)
		draw_colored_polygon(frame, Color("2e2630"))
		BattleTrim.line(self, frame, Color(_accent, 0.55))
		UiKit.draw_compass(self, Vector2(19, 20), 8, _accent)
		BattleTrim.text(self, Rect2(33, 6, size.x - 185, 28), heading, 16, WardrobeTrim.LIGHT, HORIZONTAL_ALIGNMENT_LEFT)
		BattleTrim.text(self, Rect2(size.x - 148, 6, 134, 28), quality, 14, WardrobeTrim.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
		draw_line(Vector2(14, 81), Vector2(size.x - 14, 81), Color(WardrobeTrim.EDGE, 0.65))
		BattleTrim.text(self, Rect2(15, 84, 145, 24), I18n.t("On runeword hit"), 13, WardrobeTrim.MUTED, HORIZONTAL_ALIGNMENT_LEFT)
		BattleTrim.text(self, Rect2(164, 84, size.x - 178, 24), state_text, 14, _accent, HORIZONTAL_ALIGNMENT_RIGHT)
		BattleTrim.text(self, Rect2(15, 109, size.x - 30, 22), priority, 13, WardrobeTrim.MUTED, HORIZONTAL_ALIGNMENT_LEFT)
