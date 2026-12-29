class_name SocketPanel
extends ColorRect
## 背包里的白装镶嵌浮层。选孔、点材料可查看新旧属性，确认前不改背包。
## 当前装备由格子与对象共同标识；整理、出售或换装导致目标变化时自动关闭。
## 底栏展示已生效、即将发现或被替换的符文之语。手册的谜面可带回工坊，确认前不揭示未知效果。
## 基础 / 稀有分页只切换选材视图。稀有材料无库存也能预览，并显示本章两处首领掉落的难度顺序与概率。
## 右栏单列底材特性。预览的孔序独立于装备，底材和普通排列使用同一份候选数据。
signal closed

const GOLD := WardrobeTrim.GOLD
const LIGHT := WardrobeTrim.LIGHT
const TEXT := WardrobeTrim.TEXT
const MUTED := WardrobeTrim.MUTED
const EDGE := WardrobeTrim.EDGE
const GOOD := Color("96e4bb")
const BAD := Color("ffab97")
const CARD := Vector2(1116, 644)
const SPLIT := 620
const RIGHT := SPLIT + 22
var _inv: Inventory
var _ref: Inventory.Ref
var _piece: ItemStack
var _index := 0
var _material := ""
var _card := Control.new()
var _holes: Array[Button] = []
var _choices: Dictionary = {}
var _basic_tab: Button
var _rare_tab: Button
var _rare := false
var _hearts: Array[String] = []
var _source := ""
var _source_word := ""
var _routes: Array[String] = []
var _apply: Button
var _recover: Button
var _close: Button
var _hint := ""
var _book := RuneWordBook.new()
var _forge := BaseForgePanel.new()
var _forge_button: Button
var _base := RuneWordBook.BaseDisplay.new()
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
	_base.position = Vector2(RIGHT, 58)
	_base.size = Vector2(452, 137)
	_card.add_child(_base)
	for i in 5:
		var hole := _button(Rect2(0, 89, 68, 68), select_hole.bind(i), true)
		hole.draw.connect(_draw_hole.bind(hole, i))
		_holes.append(hole)
	_basic_tab = _button(Rect2(337, 169, 125, 32), show_rare.bind(false))
	_rare_tab = _button(Rect2(470, 169, 125, 32), show_rare.bind(true))
	_basic_tab.toggle_mode = true
	_rare_tab.toggle_mode = true
	_hearts = HeartDB.ids()
	var n := 0
	for id: String in WhiteSockets.materials():
		var bounds: Rect2
		if id in _hearts:
			var i := _hearts.find(id)
			var row := floori(i / 4.0)
			var inset := (4 - mini(4, _hearts.size() - row * 4)) * 72.5
			bounds = Rect2(24 + roundi(inset) + i % 4 * 145, 211 + row * 81, 137, 74)
		else:
			bounds = Rect2(25 + n % 2 * 291, 215 + floori(n / 2.0) * 101, 279, 89)
			n += 1
		var choice := _button(bounds, select_material.bind(id), true)
		choice.draw.connect(_draw_choice.bind(choice, id))
		_choices[id] = choice
	_close = _button(Rect2(1004, 12, 90, 29), close)
	_forge_button = _button(Rect2(831, 12, 161, 29), open_forge)
	_forge_button.add_theme_color_override("font_color", LIGHT)
	_recover = _button(Rect2(25, 495, 279, 41), recover_material)
	_apply = _button(Rect2(316, 495, 279, 41), apply_selection)
	_apply.add_theme_color_override("font_color", LIGHT)
	_book_button = _button(Rect2(880, 569, 207, 43), open_book)
	_book_button.add_theme_color_override("font_color", LIGHT)
	_note.position = Vector2(70, 582)
	_note.size = Vector2(793, 42)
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
	_book.find_boss.connect(_show_source)
	add_child(_forge)
	_forge.size = CARD
	_forge.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_forge.go_back.connect(back_to_workshop)
	_forge.finished.connect(_processed)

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
	_rare = false
	_source = _hearts[0] if not _hearts.is_empty() else ""
	_source_word = ""
	_book.hide()
	_forge.dismiss()
	_card.show()
	show()
	select_hole(maxi(0, _piece.sockets.find("")))

func close() -> void:
	if not visible:
		return
	hide()
	_book.hide()
	_forge.dismiss()
	_inv = null
	_ref = null
	_piece = null
	closed.emit()

func cancel() -> void:
	if _forge.visible:
		_forge.cancel()
	elif _book.visible:
		back_to_workshop()
	else:
		close()

func open_forge() -> void:
	if not visible or _inv.stack_at(_ref) != _piece:
		return
	_material = ""
	_discovered = ""
	_book.hide()
	_card.hide()
	_forge.open(_inv,_ref,_piece)

func _processed(found: String) -> void:
	_discovered = found
	_pinned = ""
	_source_word = ""
	_index = maxi(0,_piece.sockets.find(""))

func open_book(id := "") -> void:
	if not visible or RuneWords.ids().is_empty():
		return
	if id == "":
		id = _source_word if _source_word != "" else RuneWords.on_piece(_piece)
		if id == "":
			id = _pinned
	_card.hide()
	_book.open(id, _piece.sockets.size(), _rare)
	sync()

func back_to_workshop() -> void:
	_book.hide()
	_forge.dismiss()
	_card.show()
	sync()

func _pin_clue() -> void:
	_pinned = _book.selected
	_rare = RuneWords.advanced(_pinned) and not _hearts.is_empty()
	_source_word = ""
	_material = ""
	_discovered = ""
	back_to_workshop()

## 从已解锁配方查缺料时只展示掉落，不替玩家预选镶入的孔位或材料。
func _show_source(id: String) -> void:
	if not _book.visible or not _book.known or id not in _hearts:
		return
	_source_word = _book.selected
	_source = id
	_material = ""
	_rare = true
	back_to_workshop()

func show_rare(on := true) -> void:
	if not visible:
		return
	_rare = on and not _hearts.is_empty()
	if _material != "" and (_material in _hearts) != _rare:
		_material = ""
	sync()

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
	_source_word = ""
	_material = ""
	var fitted := _piece.sockets[index]
	if fitted != "":
		_rare = fitted in _hearts
		if _rare:
			_source = fitted
	sync()

func select_material(id: String) -> void:
	if not visible or not _choices.has(id):
		return
	_discovered = ""
	_source_word = ""
	_rare = id in _hearts
	if _rare:
		_source = id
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
	if _inv.stack_at(_ref) != _piece or not WhiteSockets.can_open(_piece) or (not _forge.visible and _index >= _piece.sockets.size()):
		close()
		return
	if _forge.visible:
		_index = mini(_index,_piece.sockets.size()-1)
		_forge.sync()
		return
	_forge_button.text = I18n.t("Base workshop")
	if _book.visible:
		_book.sync(_inv, _ref, _piece)
		return
	var n := _piece.sockets.size()
	for i in _holes.size():
		_holes[i].visible = i < n
		_holes[i].position.x = 276 + (i - (n - 1) * 0.5) * 100
		_holes[i].queue_redraw()
	_basic_tab.text = I18n.t("Basic materials")
	_rare_tab.text = I18n.t("Rare materials")
	_rare_tab.disabled = _hearts.is_empty()
	_basic_tab.set_pressed_no_signal(not _rare)
	_rare_tab.set_pressed_no_signal(_rare)
	_routes.clear()
	if _rare:
		_routes = HeartDB.routes(_source).duplicate()
	for id: String in _choices:
		var choice: Button = _choices[id]
		choice.visible = (id in _hearts) == _rare
		choice.queue_redraw()
	var empty := _piece.sockets[_index] == ""
	_close.text = I18n.t("Close")
	_recover.text = I18n.t("Recover material")
	_apply.text = I18n.t("Fit material") if empty else I18n.t("Replace material")
	var recover_issue := WhiteSockets.problem(_inv, _ref, _piece, _index, "")
	_recover.disabled = recover_issue != ""
	_hint = WhiteSockets.problem(_inv, _ref, _piece, _index, _material) if _material != "" else ("" if empty else recover_issue)
	_apply.disabled = _material == "" or _hint != ""
	var proposed := _proposed()
	_base.sync(_inv, _piece, proposed)
	_update_notice(proposed)
	_card.queue_redraw()

func _proposed() -> Array[String]:
	var holes := _piece.sockets.duplicate()
	if _material != "":
		holes[_index] = _material
	return holes

## 本页不从配方中推断缺少的材料。只能知道整件是否即将形成一种新排列。
func _update_notice(proposed: Array[String]) -> void:
	var count := RuneWords.ids().size()
	_book_button.text = I18n.f("Rune words  ·  %d/%d", [_inv.words.size(), count])
	_book_button.disabled = count == 0
	var current := RuneWords.on_piece(_piece)
	var word := RuneWords.match_id(proposed)
	_accent = GOLD
	if current != "" and current != word and current in _inv.words:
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
	var amount := _inv.count_of(id)
	var stock := TEXT if amount > 0 else BAD
	if id in _hearts:
		_icon(c, def, Rect2(7, 6, 38, 38))
		BattleTrim.text(c, Rect2(47, 4, 85, 23), I18n.t(def.display_name), 14, TEXT)
		BattleTrim.text(c, Rect2(47, 25, 85, 21), "×%d" % amount, 13, stock)
		BattleTrim.text(c, Rect2(6, 45, 125, 24), WhiteSockets.describe(entry), 13, tint)
		if _source == id:
			UiKit.draw_compass(c, Vector2(119, 2), 7, GOLD)
	else:
		_icon(c, def, Rect2(13, 9, 54, 54))
		BattleTrim.text(c, Rect2(9, 58, 62, 24), "×%d" % amount, 14, stock)
		BattleTrim.text(c, Rect2(85, 15, 180, 28), I18n.t(def.display_name), 16, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		BattleTrim.text(c, Rect2(85, 43, 180, 26), WhiteSockets.describe(entry), 14, tint, HORIZONTAL_ALIGNMENT_LEFT)

func _text(x: int, y: int, w: int, value: String, px: int, tint: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	BattleTrim.text(_card, Rect2(x, y, w, 26), value, px, tint, align)

func _draw_card() -> void:
	if not visible:
		return
	var holes := _piece.sockets
	var proposed := _proposed()
	WardrobeTrim._draw_frame(_card, 0)
	_card.draw_line(Vector2(SPLIT, 12), Vector2(SPLIT, 536), EDGE)
	UiKit.draw_compass(_card, Vector2(SPLIT, 48), 8, GOLD)
	var strip := BattleTrim.bevel(Rect2(19, 551, 1078, 77), 9)
	_card.draw_colored_polygon(strip, Color(_accent, 0.085))
	BattleTrim.line(_card, strip, Color(_accent, 0.48))
	UiKit.draw_compass(_card, Vector2(43, 589), 16, _accent)
	UiKit.draw_compass(_card, Vector2(43, 589), 6, WardrobeTrim.SHADE)
	_text(70, 558, 793, _notice, 16, _accent)
	_text(25, 13, 192, I18n.t("Socket workshop"), 19, LIGHT)
	_icon(_card, _piece.def, Rect2(264, 8, 36, 36))
	_text(311, 13, 288, _piece.prefix() + I18n.t(_piece.def.display_name), 16, TEXT)
	var count := I18n.f("Sockets %d/%d", [holes.size() - holes.count(""), holes.size()])
	if _piece.max_sockets() > holes.size():
		count += "  ·  " + I18n.f("%d sealed",[_piece.max_sockets()-holes.size()])
	_text(RIGHT, 13, 180, count, 16, LIGHT)
	_text(26, 57, 418, I18n.t("Select a socket"), 16, GOLD)
	_card.draw_line(Vector2(38, 123), Vector2(582, 123), EDGE, 1.5)
	for x in [38, 582]:
		UiKit.draw_compass(_card, Vector2(x, 123), 6, GOLD)
	_text(26, 172, 298, I18n.t("Choose one material"), 16, GOLD)
	if _rare:
		_draw_sources()
	else:
		_text(26, 431, 568, I18n.t("Materials can be recovered in full."), 14, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	var note := I18n.t("Select a material to preview bonuses.") if _material == "" else I18n.t("Replaced materials return to your bag.")
	if _rare and _material == "":
		note = I18n.t("Select a rare material to see where it drops.")
	if _piece.is_broken():
		note = I18n.t("Socket bonuses inactive until repaired.")
	_text(26, 459, 568, _hint if _hint != "" else note, 14, BAD if _hint != "" or _piece.is_broken() else TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_draw_patterns(proposed)
	_draw_totals(holes, proposed)

func _draw_sources() -> void:
	var plate := BattleTrim.bevel(Rect2(24, 373, 572, 82), 7)
	_card.draw_colored_polygon(plate, WardrobeTrim.SHADE)
	_text(34, 375, 221, I18n.f("Drops  ·  %s", [I18n.t(ItemDB.item(_source).display_name)]), 14, GOLD)
	_text(258, 375, 328, HeartDB.legend(), 13, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in _routes.size():
		var route := _routes[i].rsplit("   ", false, 1)
		var y := 401 + 24 * i
		if route.size() == 2:
			_text(34, y, 382, route[0], 14, TEXT)
			_text(422, y, 164, route[1], 14, LIGHT, HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			_text(34, y, 552, _routes[i], 14, TEXT)

func _draw_patterns(proposed: Array[String]) -> void:
	_text(RIGHT, 199, 161, I18n.t("Patterns"), 16, GOLD)
	_text(RIGHT + 163, 199, 289, I18n.t("Each pattern applies once per item."), 13, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	var active := WhiteSockets.patterns(proposed)
	var y := 232
	for key: String in WhiteSockets.RECIPES:
		var on := key in active
		var row := BattleTrim.bevel(Rect2(RIGHT, y, 452, 31), 6)
		_card.draw_colored_polygon(row, Color("273c3d") if on else WardrobeTrim.SHADE)
		UiKit.draw_compass(_card, Vector2(RIGHT + 15, y + 16), 7, GOOD if on else EDGE)
		_text(RIGHT + 30, y + 2, 65, WhiteSockets.recipe_name(key), 14, GOOD if on else GOLD)
		_text(RIGHT + 100, y + 2, 153, WhiteSockets.recipe_rule(key), 13, TEXT)
		_text(RIGHT + 255, y + 2, 186, WhiteSockets.recipe_bonus(key), 13, GOOD if on else MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 36
	_card.draw_line(Vector2(RIGHT, 344), Vector2(RIGHT + 452, 344), EDGE)

func _draw_totals(holes: Array[String], proposed: Array[String]) -> void:
	var preview := _material != ""
	_text(RIGHT, 348, 452, I18n.t("Bonus preview") if preview else I18n.t("Socket bonuses"), 16, GOLD)
	var current := WhiteSockets.preview(holes)
	var after := WhiteSockets.preview(proposed)
	var y := 376
	for key: String in ItemDB.STAT_INFO:
		if not current.has(key) and not after.has(key):
			continue
		var old := int(current.get(key, 0))
		var new := int(after.get(key, 0))
		var amount := ItemDB.format_stat(key, new)
		if old != new:
			amount = "%s → %s" % [ItemDB.format_stat(key, old), amount]
		_text(RIGHT, y, 239, ItemDB.stat_name(key), 14, TEXT)
		_text(RIGHT + 251, y, 201, amount, 15, MUTED if old == new else (GOOD if new > old else BAD), HORIZONTAL_ALIGNMENT_RIGHT)
		y += 22
	if y == 376:
		_text(RIGHT, 422, 452, I18n.t("Fit a material to gain its bonus."), 14, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
