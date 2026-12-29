class_name SocketPanel
extends ColorRect
## 背包里的白装镶嵌浮层。选孔、点材料可查看新旧属性，确认前不改背包。
## 当前装备由格子与对象共同标识；整理、出售或换装导致目标变化时自动关闭。
signal closed

const GOLD := WardrobeTrim.GOLD
const LIGHT := WardrobeTrim.LIGHT
const TEXT := WardrobeTrim.TEXT
const MUTED := WardrobeTrim.MUTED
const EDGE := WardrobeTrim.EDGE
const GOOD := Color("96e4bb")
const BAD := Color("ffab97")
const CARD := Vector2(836, 534)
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
	show()
	select_hole(maxi(0, _piece.sockets.find("")))

func close() -> void:
	if not visible:
		return
	hide()
	_inv = null
	_ref = null
	_piece = null
	closed.emit()

func select_hole(index: int) -> void:
	if not visible or index < 0 or index >= _piece.sockets.size():
		return
	_index = index
	_material = ""
	sync()

func select_material(id: String) -> void:
	if not visible or not _choices.has(id):
		return
	_material = "" if id == _material else id
	sync()

func apply_selection() -> void:
	if visible and _material != "" and WhiteSockets.change(_inv, _ref, _piece, _index, _material) and visible:
		var next := _piece.sockets.find("", _index + 1)
		if next < 0:
			next = _piece.sockets.find("")
		select_hole(next if next >= 0 else _index)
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
	_card.queue_redraw()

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
	WardrobeTrim._draw_frame(_card, 474)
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
