class_name SalvagePanel
extends ColorRect
## 铁匠铺的批量分解。默认只浏览白蓝装，不预勾。搜索、翻页保留勾选，取消某一稀有度时移除相应的勾选。
## 核对页只列出实际要拆的所有实物，锁住结果后再确认。整批结算完成后保留拆过的装备清单和实收材料。
signal closed
const CARD := Vector2(1096,630)
const PAGE := 8
const GOLD := WardrobeTrim.GOLD
const LIGHT := WardrobeTrim.LIGHT
const MUTED := WardrobeTrim.MUTED
const TEXT := WardrobeTrim.TEXT
const EDGE := WardrobeTrim.EDGE
const WARNING := Color("ffad91")
const GOOD := Color("a0ebc6")
var _game: Game
var _card := Control.new()
var _query := LineEdit.new()
var _index := BagIndex.new()
var _filters := {}
var _picked := {}
var _outside := 0
var _results: Array[int] = []
var _blocked := {}
var _plan := {}
var _review := {}
var _receipt := {}
var _page := 0
var _searched := ""
var _revision := -1
var _job := ""
var _busy := false
var _invalid := false
var _chips: Array[Button] = []
var _rows: Array[Button] = []
var _prev: Button
var _next: Button
var _all: Button
var _clear: Button
var _apply: Button
var _back: Button

func _init() -> void:
	hide()
	color = Color("100f19",0.83)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _button(rect: Rect2, callback: Callable, toggle := false) -> Button:
	var b := UiKit.button("")
	WardrobeTrim.button(b)
	b.position = rect.position
	b.size = rect.size
	b.toggle_mode = toggle
	b.clip_text = true
	b.pressed.connect(callback)
	_card.add_child(b)
	return b

func _ready() -> void:
	add_child(_card)
	_card.size = CARD
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	_card.draw.connect(_draw_card)
	var rarities := ItemDB.rarities()
	var width := floorf(707.0/maxi(1,rarities.size()))
	for i in rarities.size():
		var rule: Dictionary = rarities[i]
		var b := _button(Rect2(30+i*width,70,width-7,38),toggle_rarity.bind(rule.id),true)
		b.add_theme_color_override("font_color",rule.color)
		b.add_theme_color_override("font_pressed_color",Color(rule.color).lightened(0.22))
		_chips.append(b)
	_query.position = Vector2(30,121)
	_query.size = Vector2(371,38)
	_query.add_theme_font_override("font",UiKit.font())
	_query.add_theme_font_size_override("font_size",15)
	_query.clear_button_enabled = true
	_query.text_changed.connect(_search)
	_query.text_submitted.connect(func(_text: String) -> void: _query.release_focus())
	_card.add_child(_query)
	_all = _button(Rect2(413,121,162,38),select_all)
	_clear = _button(Rect2(586,121,139,38),clear_selection)
	for i in PAGE:
		var b := _button(Rect2(30+(i%2)*352,178+floori(i/2.0)*73,343,65),pick.bind(i))
		for state: String in ["normal","pressed","hover","disabled"]:
			b.add_theme_stylebox_override(state,BattleTrim.empty_panel())
		b.draw.connect(_draw_row.bind(b,i))
		_rows.append(b)
	_prev = _button(Rect2(556,480,40,34),page.bind(-1))
	_next = _button(Rect2(686,480,40,34),page.bind(1))
	_prev.text = "‹"
	_next.text = "›"
	_back = _button(Rect2(708,557,157,43),cancel)
	_apply = _button(Rect2(875,557,190,43),apply)

func open(game: Game) -> void:
	_game = game
	_filters = {"common":true,"uncommon":true}
	_page = 0
	_query.clear()
	_index.invalidate()
	_invalid = false
	show()
	sync()

func close() -> void:
	if not visible:
		return
	hide()
	_game = null
	_picked.clear()
	_plan = {}
	_review = {}
	_receipt = {}
	_results.clear()
	_blocked.clear()
	_index = BagIndex.new()
	closed.emit()

func _search(_text: String) -> void:
	if _editing():
		_page = 0
		sync()

func searching() -> bool:
	return _query.has_focus()

func cancel() -> void:
	if searching():
		_query.release_focus()
	elif not _review.is_empty():
		_review = {}
		_page = 0
		sync()
	else:
		close()

func _editing() -> bool:
	return visible and not _busy and _review.is_empty() and _receipt.is_empty()

func _process(_delta: float) -> void:
	if visible and (_searched != _query.text or _job != _game.player.class_id or _revision != _game.player.loot_filter.revision):
		_page = 0
		sync()

func retranslate() -> void:
	sync()

func toggle_rarity(id: String) -> void:
	if not _editing():
		return
	if _filters.has(id):
		_filters.erase(id)
		for slot: int in _picked.keys():
			if _picked[slot].def.rarity == id:
				_picked.erase(slot)
	else:
		_filters[id] = true
	_page = 0
	sync()

func _piece(slot: int) -> ItemStack:
	if not _editing():
		return _picked.get(slot)
	return _game.player.inventory.stack_at(Inventory.Ref.bag("equipment",slot))

func pick(i: int) -> void:
	var pos := _page*PAGE+i
	if not _editing() or i < 0 or i >= PAGE or pos >= _results.size():
		return
	var slot := _results[pos]
	if _blocked.has(slot):
		return
	if _picked.has(slot):
		_picked.erase(slot)
	else:
		_picked[slot] = _piece(slot)
	_preview()

func select_all() -> void:
	if not _editing():
		return
	if _searched != _query.text:
		_search(_query.text)
	for slot in _results:
		if not _blocked.has(slot):
			_picked[slot] = _piece(slot)
	_preview()

func clear_selection() -> void:
	if _editing():
		_outside = 0
		_picked.clear()
		_preview()

func _pages() -> int:
	return maxi(1,ceili(_results.size()/float(PAGE)))

func page(step: int) -> void:
	_page = clampi(_page+step,0,_pages()-1)
	_refresh()

func _stale() -> void:
	_outside = 0
	_picked.clear()
	_review = {}
	_plan = {}
	_invalid = true
	_page = 0

func _preview() -> void:
	_invalid = false
	_plan = BatchSalvage.quote(_game.player,_picked)
	if not _picked.is_empty() and _plan.is_empty():
		_stale()
	_refresh()

func apply() -> void:
	if not visible or _busy:
		return
	if not _receipt.is_empty():
		close()
		return
	if _review.is_empty():
		if _plan.is_empty():
			return
		_query.release_focus()
		_review = _plan
		_page = 0
	else:
		_busy = true
		_receipt = BatchSalvage.commit(_game.player,_review)
		_busy = false
		if not visible:
			_receipt = {}
			return
		if _receipt.is_empty():
			_stale()
		_review = {}
	sync()

func sync() -> void:
	if not visible or _busy:
		return
	var p := _game.player
	_job = p.class_id
	_revision = p.loot_filter.revision
	_searched = _query.text
	if _receipt.is_empty() and not _picked.is_empty() and BatchSalvage.quote(p,_picked) != _plan:
		_stale()
	_results.clear()
	if _editing():
		_blocked.clear()
		_outside = _picked.size()
		for slot in _index.find(p.inventory,"equipment",_query.text,_job):
			var piece := _piece(slot)
			if not _filters.has(piece.def.rarity):
				continue
			_results.append(slot)
			if _picked.has(slot):
				_outside -= 1
			var problem := BatchSalvage.reason(p,piece)
			if not problem.is_empty():
				_blocked[slot] = problem
	else:
		_results.assign(_picked.keys())
		_results.sort()
	_page = mini(_page,_pages()-1)
	_refresh()

func _refresh() -> void:
	var edit := _editing()
	var done := not _receipt.is_empty()
	for i in _chips.size():
		var rule: Dictionary = ItemDB.rarities()[i]
		_chips[i].visible = edit
		_chips[i].text = I18n.t(rule.name)
		_chips[i].set_pressed_no_signal(_filters.has(rule.id))
	_query.visible = edit
	_query.placeholder_text = I18n.t("Search shop items")
	_all.visible = edit
	_all.text = I18n.t("Select all results")
	_all.disabled = _results.size() == _blocked.size()
	_clear.visible = edit
	_clear.text = I18n.t("Clear selection")
	_clear.disabled = _picked.is_empty()
	for i in PAGE:
		var pos := i+_page*PAGE
		var b := _rows[i]
		b.visible = pos < _results.size()
		if b.visible:
			b.disabled = not edit or _blocked.has(_results[pos])
			b.queue_redraw()
	_prev.disabled = _page == 0
	_next.disabled = _page == _pages()-1
	_back.visible = not done
	_back.text = I18n.t("Cancel") if edit else I18n.t("Back to selection")
	_apply.disabled = not done and _plan.is_empty()
	_apply.text = I18n.t("Close") if done else (I18n.t("Review salvage") if edit else I18n.f("Salvage %d items",[_picked.size()]))
	_card.queue_redraw()

func _line(x: float,y: float,w: float,text: String,px := 16,tint := TEXT,align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	BattleTrim.text(_card,Rect2(x,y,w,24),text,px,tint,align)

func _draw_row(b: Button, i: int) -> void:
	var pos := i + _page*PAGE
	if not visible or pos >= _results.size():
		return
	var slot := _results[pos]
	var piece := _piece(slot)
	if piece == null:
		return
	var selected := _picked.has(slot)
	var locked := _blocked.has(slot)
	var tint := ItemDB.rarity_color(piece.def.rarity)
	var frame := BattleTrim.bevel(Rect2(Vector2.ONE,b.size-Vector2(2,2)),7)
	b.draw_colored_polygon(frame,Color("4a342c") if selected else Color("272331"))
	BattleTrim.line(b,frame,LIGHT if b.is_hovered() and not b.disabled else (GOLD if selected else EDGE))
	var pic := RealmArt.item_icon(piece.def)
	if pic != null:
		b.draw_texture_rect(pic,Rect2(11,9,46,46),false,Color(1,1,1,0.68 if locked else 1.0))
	BattleTrim.text(b,Rect2(65,7,235,24),piece.prefix()+GearDB.rolled_name(piece),16,tint,HORIZONTAL_ALIGNMENT_LEFT)
	var detail := "Lv.%d  ·  %s" % [piece.def.level,I18n.t(ItemDB.slot_name(piece.def.slot))]
	if piece.quality > 0:
		detail += "  ·  %d%%" % piece.quality
	BattleTrim.text(b,Rect2(65,33,242,23),_blocked.get(slot,detail),14,WARNING if locked else MUTED,HORIZONTAL_ALIGNMENT_LEFT)
	if locked:
		b.draw_line(Vector2(315,33),Vector2(328,33),MUTED,2.0)
	elif selected:
		UiKit.draw_compass(b,Vector2(321,32),10,LIGHT)
	else:
		b.draw_rect(Rect2(313,24,16,16),GOLD,false,1.4)

func _draw_card() -> void:
	if not visible or _game == null:
		return
	WardrobeTrim._draw_frame(_card,0)
	UiKit.draw_compass(_card,Vector2(34,26),11,GOLD)
	_line(58,14,505,I18n.t("Batch salvage"),21,LIGHT)
	var edit := _editing()
	var done := not _receipt.is_empty()
	_card.draw_line(Vector2(752,66),Vector2(752,510),EDGE)
	_card.draw_line(Vector2(29,534),Vector2(1066,534),EDGE)
	UiKit.draw_compass(_card,Vector2(752,534),7,GOLD)
	if edit:
		_line(582,14,481,I18n.t("Protected gear is skipped automatically."),15,MUTED,HORIZONTAL_ALIGNMENT_RIGHT)
		_line(30,485,234,I18n.f("Matched · %d",[_results.size()]),16,TEXT)
		_line(275,485,265,I18n.f("Protected · %d",[_blocked.size()]),16,WARNING if _blocked.size() > 0 else MUTED)
	else:
		_line(31,83,676,I18n.t("All items settled in one batch.") if done else I18n.t("Review all selected gear"),24,GOOD if done else LIGHT)
		if not done:
			_line(31,125,676,I18n.t("All pages included. This cannot be undone."),16,WARNING)
	if _results.is_empty():
		_line(30,295,682,I18n.t("No matching equipment"),17,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
	_line(597,485,88,"%d / %d" % [_page+1,_pages()],16,TEXT,HORIZONTAL_ALIGNMENT_CENTER)
	_line(779,77,284,I18n.f("Salvaged · %d",[_receipt.count]) if done else I18n.f("Selected · %d",[_picked.size()]),22,GOOD if done else LIGHT)
	_line(779,122,284,I18n.t("Materials received") if done else I18n.t("Materials preview"),17,TEXT)
	var amounts: Dictionary = _receipt.got if done else _plan.get("materials",{})
	if amounts.is_empty():
		_line(779,208,284,I18n.t("No materials recovered.") if done else I18n.t("Select gear to preview materials."),15,MUTED)
	var y := 176
	var step := mini(68,floori(332.0/maxi(1,amounts.size())))
	for key: String in amounts:
		var def := ItemDB.item(key)
		var icon := RealmArt.item_icon(def)
		if icon != null:
			_card.draw_texture_rect(icon,Rect2(779,y,38,38),false)
		var amount := I18n.num(amounts[key]) if done else "%s–%s" % [I18n.num(amounts[key][0]),I18n.num(amounts[key][1])]
		_line(826,y-2,236,I18n.t(def.display_name),15,TEXT)
		_line(826,y+20,236,amount,16,GOOD if done else LIGHT)
		y += step
	if _invalid:
		_line(31,567,652,I18n.t("Gear changed. Check your selection again."),16,WARNING)
	elif edit and _outside > 0:
		_line(31,567,660,I18n.f("Selected outside this search · %d. Review includes all selections.",[_outside]),15,WARNING)
	elif edit:
		_line(31,567,652,I18n.t("Select all includes every page of these results."),15,MUTED)
