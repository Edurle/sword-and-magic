class_name RuneWordBook
extends Control
## 白装镶嵌工坊的符文之语手册。左侧按孔数筛选，右侧只读取已发现配方的顺序、效果和材料缺口。
## 切换行、返回及翻阅均不消耗材料。复刻由 SocketPanel 交给 RuneWords 二次校验并结算。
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

var selected := ""
var same_size := true
var known := false
var sequence: Array[String] = []
var _sizes := {}
var _known: Array[String] = []
var _ids: Array[String] = []
var _rows: Array[Button] = []
var _same: Button
var _all: Button
var _back: Button
var _action: Button
var _detail: Label
var _equipment := ""
var _status := ""
var _help := ""
var _shortage := false
var _loses_word := false

func _ready() -> void:
	hide()
	_same = _button(Rect2(21, 68, 116, 33), _filter.bind(true))
	_all = _button(Rect2(143, 68, 116, 33), _filter.bind(false))
	_same.toggle_mode = true
	_all.toggle_mode = true
	_back = _button(Rect2(664, 12, 150, 29), go_back.emit)
	_action = _button(Rect2(435, 534, 245, 43), _act)
	_action.add_theme_color_override("font_color", LIGHT)
	for n in range(3, 6):
		for id in RuneWords.ids(n):
			_sizes[id] = n
	for i in _sizes.size():
		var row := _button(Rect2(21, 114 + i * 46, 238, 41), _pick.bind(i))
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			row.add_theme_stylebox_override(state, BattleTrim.empty_panel())
		row.draw.connect(_draw_row.bind(row, i))
		_rows.append(row)
	_detail = UiKit.label("", TEXT, 16)
	_detail.position = Vector2(327, 304)
	_detail.size = Vector2(462, 80)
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

func open(preferred: String, count: int) -> void:
	selected = preferred
	same_size = _sizes.get(selected, count) == count and not RuneWords.ids(count).is_empty()
	show()

func sync(inv: Inventory, ref: Inventory.Ref, piece: ItemStack) -> void:
	var n := piece.sockets.size()
	_ids = RuneWords.ids(n if same_size else 0)
	if _ids.is_empty():
		go_back.emit()
		return
	if selected not in _ids:
		selected = _ids.front()
	_known = inv.words.duplicate()
	_same.text = I18n.f("%d sockets", [n])
	_same.disabled = RuneWords.ids(n).is_empty()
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
					_help = I18n.f("Short by  ·  %s", ["  ·  ".join(parts)])
			else:
				var current := RuneWords.on_piece(piece)
				if current != "" and current != selected:
					_loses_word = true
					_status = I18n.f("Will deactivate  ·  %s", [RuneWords.title(current)])
	else:
		_detail.text = RuneWords.clue(selected)
		_action.text = I18n.t("Pin clue in workshop")
		_help = I18n.t("Fill every socket from left to right. The right order records the word.")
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
	BattleTrim.text(row, Rect2(41, 0, 120, 41), RuneWords.title(id), 16, LIGHT if active else TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	BattleTrim.text(row, Rect2(160, 0, 66, 41), I18n.f("%d sockets", [_sizes[id]]), 13, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)

func _center(y: int, value: String, px: int, tint: Color) -> void:
	BattleTrim.text(self, Rect2(310, y, 496, 28), value, px, tint)

func _draw() -> void:
	if not visible or selected not in _ids:
		return
	WardrobeTrim._draw_frame(self, 280)
	BattleTrim.text(self, Rect2(18, 12, 245, 28), I18n.t("Rune words"), 19, LIGHT)
	BattleTrim.text(self, Rect2(307, 12, 335, 28), _equipment, 15, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	BattleTrim.text(self, Rect2(20, 544, 240, 26), I18n.f("Discovered %d/%d", [_known.size(), _sizes.size()]), 15, GOLD)
	var step := 232.0 / _sizes.size()
	for i in _sizes.size():
		draw_rect(Rect2(26 + i * step, 578, step - 4, 4), GOOD if i < _known.size() else EDGE)
	_center(75, RuneWords.title(selected), 25, LIGHT)
	_center(112, I18n.f("%d sockets", [_sizes[selected]]), 14, MUTED)
	for x in [383, 733]:
		draw_line(Vector2(x - 38, 89), Vector2(x + 38, 89), EDGE)
		UiKit.draw_compass(self, Vector2(x, 89), 9, GOLD)
	_draw_order()
	var frame := BattleTrim.bevel(Rect2(307, 264, 502, 129), 10)
	draw_colored_polygon(frame, Color("1c2a30") if known else Color("2c232f"))
	BattleTrim.line(self, frame, Color(GOOD if known else GOLD, 0.36))
	_center(276, I18n.t("Word effect") if known else I18n.t("Unsolved clue"), 16, GOOD if known else GOLD)
	_center(427, _status, 16, BAD if _loses_word else (MUTED if _action.disabled else GOOD))
	_center(467, _help, 14, BAD if _shortage else TEXT)

func _draw_order() -> void:
	var n: int = _sizes[selected]
	draw_line(Vector2(558 - 49 * (n - 1), 185), Vector2(558 + 49 * (n - 1), 185), EDGE, 2)
	for i in n:
		var x := 558 + (2 * i - n + 1) * 49
		var rect := Rect2(x - 31, 154, 62, 62)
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
			BattleTrim.text(self, Rect2(x - 46, 220, 92, 24), I18n.t(def.display_name), 13, tint)
		else:
			BattleTrim.line(self, edge, EDGE, 1.5)
			UiKit.draw_compass(self, rect.get_center(), 26, Color(GOLD, 0.1))
			BattleTrim.text(self, rect, "?", 25, GOLD)
			BattleTrim.text(self, Rect2(x - 46, 220, 92, 24), str(i + 1), 13, MUTED)
