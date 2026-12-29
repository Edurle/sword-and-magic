class_name LootReview
extends Control
## 结算清单只读外层传入的报价和收据。原背包格跟随实物，分解、入库后也不回查当前背包。
## 红色分解项排在前面，组内按原格号排列。两边独立翻页，只为可见的实物生成文字和提示。

const EXTENT := Vector2(1080, 500)
const PAGE := 6
const MATERIAL_PAGE := 4
const GOLD := WardrobeTrim.GOLD
const LIGHT := WardrobeTrim.LIGHT
const TEXT := WardrobeTrim.TEXT
const MUTED := WardrobeTrim.MUTED
const EDGE := WardrobeTrim.EDGE
const GREEN := Color("90e1c0")
const BLUE := Color("94cfff")
const CORAL := Color("ff9988")
const COLORS := {"lock":GREEN, "store":BLUE, "salvage":CORAL}
const MID := HORIZONTAL_ALIGNMENT_CENTER
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT
const YIELDS := Rect2(687, 140, 392, 259)

var _plan := {}
var _receipt := {}
var _shelf := ""
var _pieces: Array[ItemStack] = []
var _amounts := {}
var _actions := {}
var _counts: Array[int] = []
var _rows: Array[Dictionary] = []
var _materials: Array[Dictionary] = []
var _tips: Array[Control] = []
var _page := 0
var _pages := 1
var _mat_page := 0
var _mat_pages := 1
var _first: Button
var _prev: Button
var _next: Button
var _last: Button
var _mat_prev: Button
var _mat_next: Button
var _title := ""
var _destination := ""
var _material_title := ""
var _empty := ""
var _notice := ""
var _warning := ""

func _init() -> void:
	custom_minimum_size = EXTENT
	size = EXTENT
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false

func _button(x: int, y: int, caption: String, callback: Callable) -> Button:
	var b := UiKit.button(caption)
	WardrobeTrim.button(b)
	b.position = Vector2(x, y)
	b.size = Vector2(34, 34)
	b.pressed.connect(callback)
	add_child(b)
	return b

func _ready() -> void:
	_first = _button(430, 4, "«", func() -> void: turn(-_pages))
	_prev = _button(471, 4, "‹", turn.bind(-1))
	_next = _button(590, 4, "›", turn.bind(1))
	_last = _button(631, 4, "»", func() -> void: turn(_pages))
	_mat_prev = _button(924, 150, "‹", turn.bind(-1, true))
	_mat_next = _button(1031, 150, "›", turn.bind(1, true))
	for i in PAGE:
		var hint := Control.new()
		hint.mouse_filter = Control.MOUSE_FILTER_PASS
		hint.position = Vector2(1, 51 + 76*i)
		hint.size = Vector2(665, 68)
		add_child(hint)
		_tips.append(hint)
	retranslate()

func present(plan: Dictionary, shelf: String, receipt: Dictionary = {}) -> void:
	_plan = plan
	_receipt = receipt
	_shelf = shelf
	_pieces.clear()
	_page = 0
	_mat_page = 0
	var picks: Dictionary = plan.get("picks", {})
	var slots: Dictionary = plan.get("slots", {})
	var ordered := picks.keys()
	ordered.sort_custom(func(a: ItemStack, b: ItemStack) -> bool: return slots[a] < slots[b])
	for action: String in ["salvage", "store", "lock"]:
		for piece: ItemStack in ordered:
			if picks[piece] == action:
				_pieces.append(piece)
	_amounts = plan.get("materials", {}) if receipt.is_empty() else receipt.got
	_pages = maxi(1, ceili(_pieces.size() / float(PAGE)))
	_mat_pages = maxi(1, ceili(_amounts.size() / float(MATERIAL_PAGE)))
	if is_node_ready():
		retranslate()

func clear_review() -> void:
	present({}, "")

func retranslate() -> void:
	if _first == null:
		return
	_first.tooltip_text = I18n.t("First page")
	_prev.tooltip_text = I18n.t("Previous page")
	_next.tooltip_text = I18n.t("Next page")
	_last.tooltip_text = I18n.t("Last page")
	_mat_prev.tooltip_text = _prev.tooltip_text
	_mat_next.tooltip_text = _next.tooltip_text
	_actions.clear()
	_counts.clear()
	_title = ""
	_destination = ""
	_material_title = ""
	_empty = ""
	_warning = ""
	_notice = ""
	if not _plan.is_empty():
		_translate_plan()
	_refresh()

func _translate_plan() -> void:
	var done := not _receipt.is_empty()
	_counts = [_plan.locked, _plan.stored, _plan.salvaged]
	_actions = {
		"lock":I18n.t("Favorited") if done else I18n.t("Favorite & lock"),
		"store":I18n.t("In vault") if done else I18n.t("Store in vault"),
		"salvage":I18n.t("Salvaged") if done else I18n.t("Disassemble"),
	}
	_title = I18n.t("Processed gear") if done else I18n.t("Review all selected gear")
	_material_title = I18n.t("Materials received") if done else I18n.t("Materials preview")
	_destination = _shelf if _plan.stored > 0 else ""
	if _amounts.is_empty():
		if _plan.salvaged == 0:
			_empty = I18n.t("No gear was salvaged.") if done else I18n.t("No gear selected for salvage.")
		else:
			_empty = I18n.t("No materials recovered.")
	if done:
		_notice = I18n.t("All listed actions are complete.")
	elif _plan.salvaged > 0:
		_warning = I18n.t("Salvage is permanent")
		_notice = I18n.t("Check the red rows on every page.")
	else:
		_notice = I18n.t("Only the listed gear will change.")

func turn(delta: int, materials := false) -> void:
	if materials:
		_mat_page = clampi(_mat_page + delta, 0, _mat_pages - 1)
	else:
		_page = clampi(_page + delta, 0, _pages - 1)
	if is_node_ready():
		_refresh()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		turn(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1, YIELDS.has_point(event.position))
		accept_event()

func _refresh() -> void:
	_rows.clear()
	_materials.clear()
	_first.disabled = _page == 0
	_prev.disabled = _first.disabled
	_next.disabled = _page == _pages - 1
	_last.disabled = _next.disabled
	_mat_prev.disabled = _mat_page == 0
	_mat_next.disabled = _mat_page == _mat_pages - 1
	for b: Button in [_first, _prev, _next, _last]:
		b.visible = _pages > 1
	_mat_prev.visible = _mat_pages > 1
	_mat_next.visible = _mat_prev.visible
	for i in PAGE:
		var pos := _page * PAGE + i
		var tip := _tips[i]
		tip.tooltip_text = ""
		tip.visible = pos < _pieces.size()
		if tip.visible:
			var row := _describe(_pieces[pos])
			_rows.append(row)
			tip.tooltip_text = row.hint
	var keys := _amounts.keys()
	for i in range(_mat_page * MATERIAL_PAGE, mini((_mat_page + 1) * MATERIAL_PAGE, keys.size())):
		var id: String = keys[i]
		var amount: String
		if _receipt.is_empty():
			var span: Array = _amounts[id]
			amount = I18n.num(span[0]) if span[0] == span[1] else "%s–%s" % [I18n.num(span[0]), I18n.num(span[1])]
		else:
			amount = I18n.num(_amounts[id])
		var def := ItemDB.item(id)
		_materials.append({"def":def, "name":I18n.t(def.display_name), "amount":amount})
	queue_redraw()

func _describe(piece: ItemStack) -> Dictionary:
	var slot: int = _plan.slots[piece]
	var parts := [floori(slot / float(Inventory.PAGE_SIZE)) + 1, slot % Inventory.PAGE_SIZE + 1]
	var place := I18n.f("Bag · Page %d · Slot %d", parts) if _receipt.is_empty() else I18n.f("Original bag · Page %d · Slot %d", parts)
	var title := piece.prefix() + GearDB.rolled_name(piece)
	var action: String = _plan.picks[piece]
	var info := PackedStringArray(["Lv.%d" % piece.def.level, I18n.t(ItemDB.slot_name(piece.def.slot)), I18n.t(ItemDB.rarity_name(piece.def.rarity))])
	if piece.quality > 0:
		info.append("%d%%" % piece.quality)
	var capacity := piece.max_sockets()
	if capacity > 0:
		info.append(I18n.f("%d sockets", [capacity]))
	var detail := "  ·  ".join(info)
	var hint := PackedStringArray([title, place, detail])
	for line: Dictionary in piece.affixes:
		hint.append(GearDB.affix_caption(line, piece.def, "", piece.legacy_roll))
	if piece.epic_roll > 0:
		hint.append(EpicMarks.describe(piece.def, piece.epic_roll))
	return {"piece":piece, "action":action, "title":title, "detail":detail, "place":place, "hint":"\n".join(hint)}

func _line(x: float, y: float, width: float, value: String, color := TEXT, px := 15, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	BattleTrim.text(self, Rect2(x, y, width, 24), value, px, color, align)

func _box(rect: Rect2, fill: Color, edge: Color, cut := 8) -> void:
	var rim := BattleTrim.bevel(rect, cut)
	draw_colored_polygon(rim, fill)
	BattleTrim.line(self, rim, edge)

func _draw() -> void:
	if _plan.is_empty():
		return
	UiKit.draw_compass(self, Vector2(15, 21), 11, GOLD)
	_line(40, 9, 374, "%s   ·   %s" % [_title, I18n.num(_pieces.size())], LIGHT, 20)
	if _pages > 1:
		_line(506, 9, 83, "%d / %d" % [_page + 1, _pages], TEXT, 15, MID)
	for i in _rows.size():
		_draw_gear(_rows[i], i)
	_draw_counts()
	_draw_materials()
	_draw_notice()

func _draw_gear(row: Dictionary, i: int) -> void:
	var y := 51 + 76*i
	var piece: ItemStack = row.piece
	var tint := ItemDB.rarity_color(piece.def.rarity)
	var ink: Color = COLORS[row.action]
	var base := Color("23202f") if i % 2 == 0 else Color("1b1927")
	_box(Rect2(1, y, 665, 68), base.lerp(ink, 0.04), Color("554555"))
	draw_line(Vector2(3, y+10), Vector2(3, y+58), ink, 3)
	var icon := Rect2(14, y+10, 48, 48)
	QuestChart.photo(self, RealmArt.item_icon(piece.def), icon, Color.WHITE)
	BattleTrim.line(self, BattleTrim.bevel(icon, 5), tint)
	_line(77, y+9, 346, row.title, tint, 17)
	_line(77, y+36, 346, row.detail, MUTED, 14)
	draw_line(Vector2(437, y+11), Vector2(437, y+57), EDGE)
	_box(Rect2(472, y+7, 159, 26), Color(ink, 0.10), Color(ink, 0.50), 6)
	_line(477, y+8, 149, _actions[row.action], ink, 15, MID)
	_line(445, y+36, 212, row.place, MUTED, 14, MID)

func _draw_counts() -> void:
	_box(Rect2(687, 1, 392, 125), Color("241f2e"), EDGE)
	var actions := _actions.keys()
	var height := 81 if not _destination.is_empty() else 125
	for i in 3:
		var x := 691 + 128*i
		var tint: Color = COLORS[actions[i]] if _counts[i] > 0 else MUTED
		if i > 0:
			draw_line(Vector2(x, 18), Vector2(x, height - 13), EDGE)
		_line(x+6, height*0.5-28, 116, _actions[actions[i]], tint, 15, MID)
		_line(x+5, height*0.5+6, 118, I18n.num(_counts[i]), tint, 25, MID)
	if not _destination.is_empty():
		draw_line(Vector2(702, 82), Vector2(1064, 82), EDGE)
		_line(707, 92, 96, I18n.t("Vault tab"), MUTED, 15)
		_line(805, 92, 253, _destination, BLUE, 17, RIGHT)

func _draw_materials() -> void:
	_box(YIELDS, Color("1b1926"), EDGE)
	_line(707, 155, 208, _material_title, LIGHT, 18)
	if _mat_pages > 1:
		_line(958, 155, 73, "%d / %d" % [_mat_page + 1, _mat_pages], TEXT, 14, MID)
	draw_line(Vector2(702, 192), Vector2(1064, 192), EDGE)
	if _materials.is_empty():
		UiKit.draw_compass(self, Vector2(883, 269), 18, EDGE)
		_line(707, 306, 352, _empty, MUTED, 16, MID)
	for i in _materials.size():
		var y := 199 + i*48
		var row := _materials[i]
		var pic := RealmArt.item_icon(row.def)
		if pic != null:
			draw_texture_rect(pic, Rect2(707, y+5, 36, 36), false)
		_line(754, y+11, 185, row.name, TEXT, 16)
		_line(944, y+11, 114, row.amount, GREEN if not _receipt.is_empty() else LIGHT, 17, RIGHT)

func _draw_notice() -> void:
	var danger := not _warning.is_empty()
	var tint := CORAL if danger else (LIGHT if _receipt.is_empty() else GREEN)
	_box(Rect2(687, 413, 392, 86), Color(tint, 0.08), Color(tint, 0.55))
	if danger:
		_line(702, 428, 362, _warning, tint, 19, MID)
		_line(702, 460, 362, _notice, TEXT, 15, MID)
	else:
		UiKit.draw_compass(self, Vector2(716, 456), 10, tint)
		_line(739, 444, 322, _notice, tint, 16)
