class_name WishResults
extends Control
## 搜索结果只计算当前页的实物描述。页签各自保存页码，新查询从第一件开始。
## 预览传递实物引用，图鉴传递底装、地牢和难度。这里不回查背包，不替换装备或切换关卡。
signal inspect(piece: ItemStack)
signal locate(id: String, stage: String, tier: int)

const PAGE := 5
const EXTENT := Vector2(1060, 464)
const GOLD := WardrobeTrim.GOLD
const LIGHT := WardrobeTrim.LIGHT
const TEXT := WardrobeTrim.TEXT
const MUTED := WardrobeTrim.MUTED
const GREEN := Color("97e4c0")
const BLUE := Color("a1d6ff")
const WARN := Color("ffb592")
const MID := HORIZONTAL_ALIGNMENT_CENTER
var _report := {}
var _job := ""
var _tab := 0
var _page := 0
var _pages := 1
var _positions := [0, 0]
var _rows: Array[Dictionary] = []
var _tabs: Array[Button] = []
var _actions: Array[Button] = []
var _tips: Array[Control] = []
var _first: Button
var _prev: Button
var _next: Button
var _last: Button
var _notice := ""
var _empty := ""
var _suggestion := ""

func _init() -> void:
	custom_minimum_size = EXTENT
	size = EXTENT
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false

func _button(rect: Rect2, callback: Callable, caption := "") -> Button:
	var b := UiKit.button(caption)
	WardrobeTrim.button(b)
	b.position = rect.position
	b.size = rect.size
	b.pressed.connect(callback)
	add_child(b)
	return b

func _ready() -> void:
	for i in 2:
		var b := _button(Rect2(i*191, 3, 183, 36), select_tab.bind(i))
		b.toggle_mode = true
		_tabs.append(b)
	_first = _button(Rect2(812, 3, 36, 36), func() -> void: turn(-_pages), "«")
	_prev = _button(Rect2(854, 3, 36, 36), turn.bind(-1), "‹")
	_next = _button(Rect2(982, 3, 36, 36), turn.bind(1), "›")
	_last = _button(Rect2(1024, 3, 36, 36), func() -> void: turn(_pages), "»")
	for i in PAGE:
		var hint := Control.new()
		hint.mouse_filter = Control.MOUSE_FILTER_PASS
		hint.position = Vector2(1, 54 + 82*i)
		hint.size = Vector2(1058, 74)
		add_child(hint)
		_tips.append(hint)
		_actions.append(_button(Rect2(919, 73 + 82*i, 125, 36), _activate.bind(i)))
	retranslate()

func present(report: Dictionary, job: String) -> void:
	_report = report
	_job = job
	_positions = [0, 0]
	_tab = 0
	_page = 0
	if is_node_ready():
		retranslate()

## 报告所有权仍归查询方。释放本页所有引用，不清空同一份字典中的外部数据。
func clear_results() -> void:
	present({}, "")

func retranslate() -> void:
	if _tabs.is_empty():
		return
	_first.tooltip_text = I18n.t("First page")
	_prev.tooltip_text = I18n.t("Previous page")
	_next.tooltip_text = I18n.t("Next page")
	_last.tooltip_text = I18n.t("Last page")
	var owned_count: int = _report.get("owned", []).size()
	var source_count: int = _report.get("sources", []).size()
	_tabs[0].text = "%s   ·   %s" % [I18n.t("Owned items"), I18n.num(owned_count)]
	_tabs[1].text = "%s   ·   %s" % [I18n.t("Where to farm"), I18n.num(source_count)]
	_refresh()

func select_tab(index: int) -> void:
	if index not in [0, 1]:
		return
	_tab = index
	_page = _positions[index]
	if is_node_ready():
		_refresh()

func turn(delta: int) -> void:
	var target := clampi(_page + delta, 0, _pages - 1)
	if target != _page:
		_page = target
		_refresh()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		turn(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
		accept_event()

func _refresh() -> void:
	var entries: Array = _report.get("owned" if _tab == 0 else "sources", [])
	_pages = maxi(1, ceili(entries.size()/float(PAGE)))
	_page = mini(_page, _pages - 1)
	_positions[_tab] = _page
	for i in _tabs.size():
		_tabs[i].set_pressed_no_signal(_tab == i)
	_first.disabled = _page == 0
	_prev.disabled = _first.disabled
	_next.disabled = _page + 1 == _pages
	_last.disabled = _next.disabled
	_rows.clear()
	for i in PAGE:
		var b := _actions[i]
		b.hide()
		_tips[i].hide()
		_tips[i].tooltip_text = ""
		var pos := _page * PAGE + i
		if pos >= entries.size():
			continue
		var entry: Dictionary = entries[pos]
		var row := _owned(entry) if _tab == 0 else _source(entry)
		_rows.append(row)
		_tips[i].tooltip_text = row.title + "\n" + row.detail + "\n" + row.place
		if _tab == 0 and entry.source == "vault":
			_tips[i].tooltip_text += "   ·   " + row.tag
		_tips[i].show()
		b.visible = _tab == 1 or entry.source == "bag"
		b.text = I18n.t("Compare") if _tab == 0 else I18n.t("Gear catalog")
	_explain()
	queue_redraw()

func _owned(entry: Dictionary) -> Dictionary:
	var s: ItemStack = entry.piece
	var pos: int = entry.index
	var place := I18n.t("Equipped")
	if entry.source == "bag":
		place = I18n.f("Bag · Page %d · Slot %d", [floori(pos / float(Inventory.PAGE_SIZE)) + 1, pos % Inventory.PAGE_SIZE + 1])
	elif entry.source == "vault":
		place = I18n.f("Chest · Slot %d", [pos + 1])
	var detail := GearWish.describe(s, _report.rule, _job)
	return {"entry":entry, "def":s.def, "title":s.prefix() + GearDB.rolled_name(s), "place":place,
		"detail":detail, "lines":_wrap(detail), "tag":entry.tag if entry.source == "vault" else place}

## 用实际字宽分行。极长描述保留完整悬浮提示，不挤占相邻结果。
func _wrap(text: String) -> PackedStringArray:
	var para := TextParagraph.new()
	para.width = 491
	para.add_string(text, UiKit.font(), 15)
	var lines := PackedStringArray()
	for i in mini(para.get_line_count(), 3):
		var span := para.get_line_range(i)
		var line := text.substr(span.x, span.y - span.x).strip_edges()
		if i == 2 and para.get_line_count() > 3:
			line += "…"
		lines.append(line)
	return lines

func _source(entry: Dictionary) -> Dictionary:
	var def: ItemDef = entry.def
	var stage := WorldDB.dungeon(entry.stage)
	var area := WorldDB.area_of(entry.stage)
	var tier := WorldDB.difficulty(entry.tier)
	return {"entry":entry, "def":def, "title":I18n.t(def.display_name),
		"place":I18n.t(stage.display_name), "area":area.id,
		"detail":I18n.t(area.display_name) + "   ·   " + I18n.t(tier.display_name),
		"status":I18n.t("Available now") if entry.reachable else I18n.t("Locked")}

func _activate(i: int) -> void:
	if not is_visible_in_tree() or i < 0 or i >= _rows.size():
		return
	var entry: Dictionary = _rows[i].entry
	if _tab == 1:
		locate.emit(entry.def.id, entry.stage, entry.tier)
	elif entry.source == "bag":
		inspect.emit(entry.piece)

func _explain() -> void:
	_notice = ""
	_empty = ""
	_suggestion = ""
	if _report.is_empty():
		return
	if _tab == 1:
		_notice = I18n.t("Base drops only. Matching rolls are not guaranteed.")
	elif not _report.town:
		_notice = I18n.t("Bag and worn gear only. Visit town to search storage.")
	elif not _report.vault:
		_notice = I18n.t("Storage unavailable. Showing bag and worn gear only.")
	else:
		_notice = I18n.t("Bag · Worn gear · Shared chest")
	if not _rows.is_empty():
		return
	if _tab == 0:
		_empty = I18n.t("No matching equipment")
		_suggestion = I18n.t("See Where to farm for matching bases.") if not _report.sources.is_empty() else I18n.t("Try fewer affixes or a lower threshold.")
	elif _report.possible == 0:
		_empty = I18n.t("No base can roll this combination.")
		_suggestion = I18n.t("Try fewer affixes or a lower threshold.")
	else:
		_empty = I18n.t("No recorded drops for the matching bases.")
		_suggestion = I18n.t("Check the catalog for other ways to obtain them.")

func _line(x: float, y: float, width: float, value: String, color := TEXT, px := 15, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	BattleTrim.text(self, Rect2(x, y, width, 24), value, px, color, align)

func _draw() -> void:
	if _report.is_empty():
		return
	var warning: bool = _tab == 0 and not _report.vault
	_line(385, 9, 414, _notice, WARN if warning else MUTED, 14, MID)
	_line(891, 9, 90, "%d / %d" % [_page + 1, _pages], LIGHT, 15, MID)
	if _rows.is_empty():
		UiKit.draw_compass(self, Vector2(530, 188), 29, GOLD)
		_line(32, 233, 996, _empty, TEXT, 20, MID)
		_line(32, 270, 996, _suggestion, MUTED, 16, MID)
	for i in _rows.size():
		var y := 54 + i*82
		var row := _rows[i]
		var def: ItemDef = row.def
		var tint := ItemDB.rarity_color(def.rarity)
		var rim := BattleTrim.bevel(Rect2(1, y, 1058, 74), 7)
		draw_colored_polygon(rim, Color("211f2e") if i % 2 == 0 else Color("1a1926"))
		BattleTrim.line(self, rim, Color("514250"))
		var box := Rect2(10, y+9, 56, 56)
		QuestChart.photo(self, RealmArt.item_icon(def), box, Color.WHITE)
		BattleTrim.line(self, BattleTrim.bevel(box, 6), tint, 1.3)
		_line(80, y+10, 300, row.title, tint, 17)
		var info := PackedStringArray(["Lv.%d" % def.level, I18n.t(ItemDB.slot_name(def.slot)), I18n.t(ItemDB.rarity_name(def.rarity))])
		if _tab == 0 and row.entry.source != "worn":
			info.append(row.place)
		_line(80, y+40, 300, "  ·  ".join(info), MUTED, 14)
		draw_line(Vector2(390, y+10), Vector2(390, y+64), WardrobeTrim.EDGE)
		if _tab == 0:
			_draw_owned(row, y)
		else:
			_draw_source(row, y)

func _draw_owned(row: Dictionary, y: int) -> void:
	if row.entry.piece.favorite:
		ItemSlot.draw_favorite(self, Vector2(57, y+55))
	var lines: PackedStringArray = row.lines
	for i in lines.size():
		_line(406, y+25+20*i-10*(lines.size()-1), 496, lines[i], TEXT, 14 if lines.size() == 3 else 15)
	if row.entry.source != "bag":
		_line(915, y+25, 132, row.tag, GREEN if row.entry.source == "worn" else BLUE, 15, MID)

func _draw_source(row: Dictionary, y: int) -> void:
	var area := Rect2(406, y+9, 122, 56)
	var image := RealmArt.crop(RealmArt.room(row.area, "normal", row.entry.stage))
	QuestChart.photo(self, image, area, Color.WHITE)
	BattleTrim.line(self, BattleTrim.bevel(area, 6), WardrobeTrim.EDGE)
	_line(541, y+10, 225, row.place, TEXT, 17)
	_line(541, y+40, 225, row.detail, MUTED, 14)
	var other: int = row.entry.other
	_line(776, y+10 if other > 0 else y+25, 128, row.status, GREEN if row.entry.reachable else WARN, 15, MID)
	if other > 0:
		_line(776, y+40, 128, I18n.f("More routes  ·  %d", [other]), MUTED, 13, MID)
