class_name SocketPanel
extends ColorRect
## 背包里的白装镶嵌浮层。选孔、点材料可查看新旧属性，确认前不改背包。
## 当前装备由格子与对象共同标识；整理、出售或换装导致目标变化时自动关闭。
## 底栏展示已生效、即将发现或被替换的符文之语。手册的谜面可带回工坊，确认前不揭示未知效果。
signal closed

const GOLD := WardrobeTrim.GOLD
const LIGHT := WardrobeTrim.LIGHT
const TEXT := WardrobeTrim.TEXT
const MUTED := WardrobeTrim.MUTED
const EDGE := WardrobeTrim.EDGE
const GOOD := Color("96e4bb")
const BAD := Color("ffab97")
const CARD := Vector2(836, 610)
var _inv: Inventory
var _ref: Inventory.Ref
var _piece: ItemStack
var _index := 0
var _material := ""
var _card := Control.new()
var _holes: Array[Button] = []
var _choices: Dictionary = {}
var _apply: Button
var _recover: Button
var _close: Button
var _hint := ""
var _book := RuneWordBook.new()
var _book_button: Button
var _notice := ""
var _note := UiKit.label("", TEXT, 14)
var _accent := GOLD
var _pinned := ""
var _discovered := ""

func _init() -> void:
	hide()
	color = Color("0e0d19", 0.72)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	add_child(_card)
	_card.size = CARD
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_card.draw.connect(_draw_card)
	for i in 5:
		var hole := _button(Rect2(0, 94, 68, 68), select_hole.bind(i), true)
		hole.draw.connect(_draw_hole.bind(hole, i))
		_holes.append(hole)
	var n := 0
	for id: String in WhiteSockets.materials():
		var choice := _button(Rect2(26 + n % 2 * 216, 227 + floori(n / 2.0) * 86, 205, 76), select_material.bind(id), true)
		choice.draw.connect(_draw_choice.bind(choice, id))
		_choices[id] = choice
		n += 1
	_close = _button(Rect2(724, 12, 90, 29), close)
	_recover = _button(Rect2(27, 462, 202, 41), recover_material)
	_apply = _button(Rect2(242, 462, 205, 41), apply_selection)
	_apply.add_theme_color_override("font_color", LIGHT)
	_book_button = _button(Rect2(616, 538, 191, 43), open_book)
	_book_button.add_theme_color_override("font_color", LIGHT)
	_note.position = Vector2(70, 551)
	_note.size = Vector2(533, 42)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_note)
	add_child(_book)
	_book.size = CARD
	_book.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_book.changed.connect(sync)
	_book.go_back.connect(back_to_workshop)
	_book.try_clue.connect(_pin_clue)
	_book.copy_word.connect(recreate)

func _button(bounds: Rect2, action: Callable, custom := false) -> Button:
	var b := UiKit.button("")
	if custom:
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			b.add_theme_stylebox_override(state, BattleTrim.empty_panel())
	else:
		WardrobeTrim.button(b)
	b.position = bounds.position
	b.size = bounds.size
	b.pressed.connect(action)
	_card.add_child(b)
	return b

func open(inv: Inventory, ref: Inventory.Ref) -> void:
	var piece := inv.stack_at(ref)
	if not WhiteSockets.can_open(piece):
		return
	_inv = inv
	_ref = ref
	_piece = piece
	_pinned = ""
	_book.hide()
	_card.show()
	show()
	select_hole(maxi(0, _piece.sockets.find("")))

func close() -> void:
	if not visible:
		return
	hide()
	_book.hide()
	_inv = null
	_ref = null
	_piece = null
	closed.emit()

func cancel() -> void:
	if _book.visible:
		back_to_workshop()
	else:
		close()

func open_book(id := "") -> void:
	if not visible or RuneWords.ids().is_empty():
		return
	if id == "":
		id = RuneWords.on_piece(_piece)
		if id == "":
			id = _pinned
	_card.hide()
	_book.open(id, _piece.sockets.size())
	sync()

func back_to_workshop() -> void:
	_book.hide()
	_card.show()
	sync()

func _pin_clue() -> void:
	_pinned = _book.selected
	_material = ""
	_discovered = ""
	back_to_workshop()

func recreate() -> void:
	if not visible or not _book.visible or not _book.known:
		return
	if RuneWords.recreate(_inv, _ref, _piece, _book.selected) and visible:
		_pinned = ""
		select_hole(0)
		back_to_workshop()
	else:
		sync()

func select_hole(index: int) -> void:
	if not visible or index < 0 or index >= _piece.sockets.size():
		return
	_discovered = ""
	_index = index
	_material = ""
	sync()

func select_material(id: String) -> void:
	if not visible or not _choices.has(id):
		return
	_discovered = ""
	_material = "" if id == _material else id
	sync()

func apply_selection() -> void:
	if not visible or _material == "":
		return
	var before := _inv.words.duplicate()
	if WhiteSockets.change(_inv, _ref, _piece, _index, _material) and visible:
		var next := _piece.sockets.find("", _index + 1)
		if next < 0:
			next = _piece.sockets.find("")
		select_hole(next if next >= 0 else _index)
		var word := RuneWords.on_piece(_piece)
		if word != "" and word in _inv.words and word not in before:
			_discovered = word
			if word == _pinned:
				_pinned = ""
			sync()
	else:
		sync()

func recover_material() -> void:
	if visible:
		WhiteSockets.change(_inv, _ref, _piece, _index, "")
		select_hole(_index)

func sync() -> void:
	if not visible:
		return
	if _inv.stack_at(_ref) != _piece or not WhiteSockets.can_open(_piece) or _index >= _piece.sockets.size():
		close()
		return
	if _book.visible:
		_book.sync(_inv, _ref, _piece)
		return
	var n := _piece.sockets.size()
	for i in _holes.size():
		_holes[i].visible = i < n
		_holes[i].position.x = 203 + (i - (n - 1) * 0.5) * 84
		_holes[i].queue_redraw()
	for choice: Button in _choices.values():
		choice.queue_redraw()
	var empty := _piece.sockets[_index] == ""
	_close.text = I18n.t("Close")
	_recover.text = I18n.t("Recover material")
	_apply.text = I18n.t("Fit material") if empty else I18n.t("Replace material")
	var recover_issue := WhiteSockets.problem(_inv, _ref, _piece, _index, "")
	_recover.disabled = recover_issue != ""
	_hint = WhiteSockets.problem(_inv, _ref, _piece, _index, _material) if _material != "" else ("" if empty else recover_issue)
	_apply.disabled = _material == "" or _hint != ""
	_update_notice()
	_card.queue_redraw()

## 本页不从配方中推断缺少的材料。只能知道整件是否即将形成一种新排列。
func _update_notice() -> void:
	var count := RuneWords.ids().size()
	_book_button.text = I18n.f("Rune words  ·  %d/%d", [_inv.words.size(), count])
	_book_button.disabled = count == 0
	var current := RuneWords.on_piece(_piece)
	var proposed := _piece.sockets.duplicate()
	if _material != "":
		proposed[_index] = _material
	var word := RuneWords.match_id(proposed)
	_accent = GOLD
	if current != "" and current != word:
		_accent = BAD
		_notice = I18n.f("Will deactivate  ·  %s", [RuneWords.title(current)])
		if word != "" and word in _inv.words:
			_note.text = I18n.f("Will activate  ·  %s", [RuneWords.title(word)])
		elif word != "":
			_note.text = I18n.t("Confirm to discover a new rune word.")
		else:
			_note.text = I18n.t("The word stays in your book. Restore its order to reactivate it.")
	elif word != "" and word not in _inv.words:
		_notice = I18n.t("A hidden word awaits")
		_note.text = I18n.t("Confirm to discover a new rune word.")
	elif word != "":
		_accent = GOOD
		var title := RuneWords.title(word)
		if _piece.is_broken():
			_notice = I18n.f("Dormant until repaired  ·  %s", [title])
			_accent = MUTED
		elif word == _discovered:
			_notice = I18n.f("New rune word discovered  ·  %s", [title])
			_accent = LIGHT
		elif word != current:
			_notice = I18n.f("Will activate  ·  %s", [title])
		else:
			_notice = I18n.f("Active  ·  %s", [title])
		_note.text = RuneWords.description(word)
		if _pinned != "" and word == current and _material == "" and _discovered == "":
			_notice += "    ·    " + I18n.f("Pinned clue  ·  %s", [RuneWords.title(_pinned)])
			_note.text = RuneWords.clue(_pinned)
	elif _pinned != "":
		_notice = I18n.f("Pinned clue  ·  %s", [RuneWords.title(_pinned)])
		_note.text = RuneWords.clue(_pinned)
	else:
		_notice = I18n.t("Hidden in the order")
		_note.text = I18n.t("Open Rune words for clues. Fill every socket in the right order to reveal an effect.")

func _icon(c: Control, def: ItemDef, bounds: Rect2) -> void:
	var tex := RealmArt.item_icon(def)
	if tex != null:
		c.draw_texture_rect(tex, bounds, false)

func _draw_hole(c: Button, i: int) -> void:
	if not visible or i >= _piece.sockets.size():
		return
	var id := _piece.sockets[i]
	var tint := Color(WhiteSockets.materials()[id].color) if id != "" else Color.TRANSPARENT
	WardrobeTrim.well(c, false, true, tint, c.is_hovered() or i == _index)
	if id != "":
		_icon(c, ItemDB.item(id), Rect2(8, 7, 52, 52))
	else:
		BattleTrim.text(c, Rect2(0, 0, 68, 68), str(i + 1), 19, LIGHT if i == _index else MUTED)
	if i == _index:
		BattleTrim.line(c, BattleTrim.bevel(Rect2(Vector2.ZERO, c.size).grow(4), 9), GOLD, 1.6)
		UiKit.draw_compass(c, Vector2(34, 72), 6, LIGHT)

func _draw_choice(c: Button, id: String) -> void:
	if not visible:
		return
	var entry: Dictionary = WhiteSockets.materials()[id]
	var selected := id == _material
	var tint := Color(entry.color)
	var frame := BattleTrim.bevel(Rect2(Vector2.ZERO, c.size), 8)
	c.draw_colored_polygon(frame, Color(tint, 0.2 if selected else 0.06))
	BattleTrim.line(c, frame, LIGHT if selected or c.is_hovered() else Color(tint, 0.55), 2 if selected else 1)
	c.draw_line(Vector2(9, 0), Vector2(53, 0), tint, 2)
	var def := ItemDB.item(id)
	_icon(c, def, Rect2(9, 9, 44, 44))
	var amount := _inv.count_of(id)
	BattleTrim.text(c, Rect2(2, 47, 60, 24), "×%d" % amount, 14, TEXT if amount > 0 else BAD)
	BattleTrim.text(c, Rect2(61, 10, 135, 28), I18n.t(def.display_name), 16, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	BattleTrim.text(c, Rect2(61, 36, 135, 26), WhiteSockets.describe(entry), 14, tint, HORIZONTAL_ALIGNMENT_LEFT)

func _text(x: int, y: int, w: int, value: String, px: int, tint: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	BattleTrim.text(_card, Rect2(x, y, w, 26), value, px, tint, align)

func _draw_card() -> void:
	if not visible:
		return
	var holes := _piece.sockets
	var proposed := holes.duplicate()
	if _material != "":
		proposed[_index] = _material
	WardrobeTrim._draw_frame(_card, 0)
	_card.draw_line(Vector2(474, 12), Vector2(474, 505), EDGE)
	UiKit.draw_compass(_card, Vector2(474, 48), 8, GOLD)
	var strip := BattleTrim.bevel(Rect2(19, 520, 798, 77), 9)
	_card.draw_colored_polygon(strip, Color(_accent, 0.085))
	BattleTrim.line(_card, strip, Color(_accent, 0.48))
	UiKit.draw_compass(_card, Vector2(43, 558), 16, _accent)
	UiKit.draw_compass(_card, Vector2(43, 558), 6, WardrobeTrim.SHADE)
	_text(70, 527, 533, _notice, 16, _accent)
	_text(25, 13, 192, I18n.t("Socket workshop"), 19, LIGHT)
	_icon(_card, _piece.def, Rect2(221, 8, 36, 36))
	_text(266, 13, 197, _piece.prefix() + I18n.t(_piece.def.display_name), 16, TEXT)
	_text(498, 13, 209, I18n.f("Sockets %d/%d", [holes.size() - holes.count(""), holes.size()]), 16, LIGHT)
	_text(26, 57, 418, I18n.t("Select a socket"), 16, GOLD)
	_card.draw_line(Vector2(38, 128), Vector2(436, 128), EDGE, 1.5)
	for x in [38, 436]:
		UiKit.draw_compass(_card, Vector2(x, 128), 6, GOLD)
	_text(26, 190, 419, I18n.t("Choose one material"), 16, GOLD)
	_text(26, 397, 421, I18n.t("Materials can be recovered in full."), 14, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	var note := I18n.t("Select a material to preview bonuses.") if _material == "" else I18n.t("Replaced materials return to your bag.")
	if _piece.is_broken():
		note = I18n.t("Socket bonuses inactive until repaired.")
	_text(26, 422, 421, _hint if _hint != "" else note, 14, BAD if _hint != "" or _piece.is_broken() else TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_draw_patterns(proposed)
	_draw_totals(holes, proposed)

func _draw_patterns(proposed: Array[String]) -> void:
	_text(498, 57, 166, I18n.t("Patterns"), 16, GOLD)
	var active := WhiteSockets.patterns(proposed)
	var y := 91
	for key: String in WhiteSockets.RECIPES:
		var on := key in active
		var row := BattleTrim.bevel(Rect2(496, y, 317, 53), 6)
		_card.draw_colored_polygon(row, Color("273c3d") if on else WardrobeTrim.SHADE)
		UiKit.draw_compass(_card, Vector2(513, y + 26), 8, GOOD if on else EDGE)
		_text(531, y + 1, 79, WhiteSockets.recipe_name(key), 15, GOOD if on else GOLD)
		_text(612, y + 1, 189, WhiteSockets.recipe_rule(key), 13, TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
		_text(531, y + 24, 267, WhiteSockets.recipe_bonus(key), 14, GOOD if on else MUTED)
		y += 59
	_text(498, 268, 311, I18n.t("Each pattern applies once per item."), 13, MUTED)
	_card.draw_line(Vector2(496, 302), Vector2(811, 302), EDGE)

func _draw_totals(holes: Array[String], proposed: Array[String]) -> void:
	var preview := _material != ""
	_text(498, 309, 312, I18n.t("Bonus preview") if preview else I18n.t("Socket bonuses"), 16, GOLD)
	var current := WhiteSockets.preview(holes)
	var after := WhiteSockets.preview(proposed)
	var y := 341
	for key: String in ItemDB.STAT_INFO:
		if not current.has(key) and not after.has(key):
			continue
		var old := int(current.get(key, 0))
		var new := int(after.get(key, 0))
		var amount := ItemDB.format_stat(key, new)
		if old != new:
			amount = "%s → %s" % [ItemDB.format_stat(key, old), amount]
		_text(498, y, 172, ItemDB.stat_name(key), 14, TEXT)
		_text(677, y, 132, amount, 15, MUTED if old == new else (GOOD if new > old else BAD), HORIZONTAL_ALIGNMENT_RIGHT)
		y += 24
	if y == 341:
		_text(498, 369, 312, I18n.t("Fit a material to gain its bonus."), 14, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
