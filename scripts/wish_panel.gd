class_name WishPanel
extends ColorRect
## 物品栏里的高级搜索。查一次用当前草稿；只有点保存才会更改自动标记。
signal closed
signal changed
signal inspect(piece: ItemStack)
signal locate(stage: String, tier: int)

const CARD := Vector2(1120,650)
const PAGE := 6
const GOLD := WardrobeTrim.GOLD
const LIGHT := WardrobeTrim.LIGHT
const TEXT := WardrobeTrim.TEXT
const EDGE := WardrobeTrim.EDGE
const MUTED := WardrobeTrim.MUTED
const GOOD := Color("97e4c5")
const BAD := Color("ffac8e")
var _game: Game
var _job := ""
var _rev := -1
var _draft: Array[Dictionary] = []
var _saved: Array[Dictionary] = []
var _selected := -1
var _page := 0
var _search := GearSearch.new()
var _card := Control.new()
var _list := Control.new()
var _rows: Array[Button] = []
var _editor := WishEditor.new()
var _results := WishResults.new()
var _book: CatalogPanel
var _close: Button
var _add: Button
var _prev: Button
var _next: Button
var _enable: Button
var _delete: Button
var _example: Button
var _save: Button
var _run: Button
var _back: Button
var _status := ""
var _error := false
var _busy := false

func _init() -> void:
	hide()
	color = Color("11101d",0.82)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _button(parent: Control, rect: Rect2, callback: Callable, toggle := false) -> Button:
	var b := UiKit.button("")
	WardrobeTrim.button(b)
	b.position = rect.position
	b.size = rect.size
	b.toggle_mode = toggle
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _ready() -> void:
	add_child(_card)
	_card.size = CARD
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	_card.draw.connect(_draw_card)
	_card.add_child(_list)
	_list.size = Vector2(346,548)
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_close = _button(_card,Rect2(1004,10,92,32),close)
	_add = _button(_list,Rect2(206,69,120,36),add_rule)
	for i in PAGE:
		var b := Button.new()
		b.position = Vector2(25,117+i*54)
		b.size = Vector2(301,50)
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_local.bind(i))
		b.draw.connect(_draw_row.bind(b,i))
		_list.add_child(b)
		_rows.append(b)
	_prev = _button(_list,Rect2(25,449,66,34),turn.bind(-1))
	_next = _button(_list,Rect2(260,449,66,34),turn.bind(1))
	_enable = _button(_list,Rect2(25,494,180,36),toggle,true)
	_delete = _button(_list,Rect2(212,494,114,36),remove_rule)
	_card.add_child(_editor)
	_editor.position = Vector2(364,70)
	_editor.edited.connect(_edit)
	_card.add_child(_results)
	_results.position = Vector2(30,68)
	_results.inspect.connect(_inspect)
	_results.locate.connect(_catalog)
	_example = _button(_card,Rect2(28,593,207,38),example)
	_back = _button(_card,Rect2(28,593,203,38),back)
	_save = _button(_card,Rect2(728,593,171,38),save_rules)
	_run = _button(_card,Rect2(909,593,185,38),run_search)
	_prev.text = "‹"
	_next.text = "›"

func open(game: Game) -> void:
	if not is_instance_valid(game) or game.place is TrainingGround:
		return
	_game = game
	_job = game.player.class_id
	_saved = game.player.loot_filter.wishes()
	_draft = _saved.duplicate(true)
	_selected = -1
	_page = 0
	_status = ""
	_error = false
	_results.hide()
	show()
	if _draft.is_empty():
		add_rule()
	else:
		select_rule(0)

func close() -> void:
	if not visible:
		return
	if _book != null:
		_book.hide()
	_editor.blur()
	_results.hide()
	_results.clear_results()
	hide()
	_draft = []
	_saved = []
	_game = null
	closed.emit()

func cancel() -> void:
	if _book != null and _book.visible:
		_book.hide()
	elif _results.visible:
		back()
	elif not _editor.visible or not _editor.cancel():
		close()

func _local(i: int) -> void:
	select_rule(_page*PAGE+i)

func select_rule(index: int) -> void:
	if not visible or _results.visible or index < 0 or index >= _draft.size():
		return
	_editor.blur()
	_selected = index
	_page = floori(index/float(PAGE))
	_editor.bind(_draft[index],_job)
	_edit()

func turn(delta: int) -> void:
	select_rule((_page+delta)*PAGE)

func add_rule() -> void:
	if not visible or _results.visible or _draft.size() >= GearSearch.LIMIT:
		return
	var row := GearSearch.blank()
	var names := {}
	for r in _draft:
		names[r.name.strip_edges().to_lower()] = true
	for n in range(1,GearSearch.LIMIT+1):
		row.name = I18n.f("Target %d",[n])
		if not names.has(row.name.to_lower()):
			break
	_draft.append(row)
	select_rule(_draft.size()-1)

func remove_rule() -> void:
	if _selected < 0 or _results.visible:
		return
	_editor.blur()
	_draft.remove_at(_selected)
	if _draft.is_empty():
		_selected = -1
		_page = 0
		_edit()
	else:
		select_rule(mini(_selected,_draft.size()-1))

func toggle() -> void:
	if _selected >= 0 and not _results.visible:
		var row := _draft[_selected]
		row.enabled = not row.enabled
		_edit()

func example() -> void:
	if not _example.visible or _selected < 0:
		return
	var row := _draft[_selected]
	var skill := ArtAffixes.target("art_edge",_job)
	if not skill.is_empty():
		row.skill = skill
		row.rank = 1
	else:
		row.holes = 5
	_editor.bind(row,_job)
	_edit()

func _edit() -> void:
	_status = ""
	_error = false
	sync()

func save_rules() -> void:
	if not visible or _busy or _draft == _saved or not GearSearch.validate(_draft,_job).is_empty():
		return
	_editor.blur()
	_busy = true
	var ok := GearSearch.save(_game,_draft)
	_busy = false
	if not visible:
		return
	if ok:
		_saved = _game.player.loot_filter.wishes()
		_draft = _saved.duplicate(true)
		if _selected >= 0:
			_editor.bind(_draft[_selected],_job)
		changed.emit()
	_status = "Tracking saved. Enabled targets are marked." if ok else "Could not save. Previous targets kept."
	_error = not ok
	sync()

func run_search() -> void:
	if not visible or _busy or _selected < 0:
		return
	_editor.blur()
	var result := _search.search(_game,_draft[_selected])
	if result.is_empty():
		return
	_rev = _game.player.inventory.revision
	_results.show()
	_results.present(result,_job)
	_status = ""
	sync()

func back() -> void:
	_results.hide()
	_results.clear_results()
	_edit()

func _inspect(piece: ItemStack) -> void:
	if visible and _results.visible and piece != null and piece in _game.player.inventory.bag.equipment:
		inspect.emit(piece)

func _catalog(id: String, stage: String, tier: int) -> void:
	if not visible or not _results.visible or not GearGoals.allowed(id,_job):
		return
	if _book == null:
		_book = CatalogPanel.new()
		_book.from_search = true
		_book.locate.connect(_locate)
		add_child(_book)
	_book.open(_game,id,stage,tier)
	_book._tab(2)

func _locate(stage: String, tier: int) -> void:
	if visible and _game.can_open_world_map():
		locate.emit(stage,tier)

func retranslate() -> void:
	if visible:
		if _results.visible:
			run_search()
		else:
			sync()

func sync() -> void:
	if not visible or _busy:
		return
	if _job != _game.player.class_id:
		close()
		return
	var found := _results.visible
	if found and _rev != _game.player.inventory.revision:
		run_search()
		return
	var chosen := _selected >= 0
	_list.visible = not found
	_editor.visible = not found and chosen
	_back.visible = found
	_back.text = I18n.t("Edit conditions")
	_close.text = I18n.t("Close")
	_add.text = "+  " + I18n.t("New target")
	_add.disabled = _draft.size() >= GearSearch.LIMIT
	_enable.disabled = not chosen
	var active: bool = chosen and _draft[_selected].enabled
	_enable.set_pressed_no_signal(active)
	_enable.text = I18n.t("Tracking on") if active else I18n.t("Tracking off")
	_delete.disabled = not chosen
	_delete.text = I18n.t("Delete")
	_prev.disabled = _page == 0
	_next.disabled = (_page+1)*PAGE >= _draft.size()
	var issue := GearSearch.problem(_draft[_selected],_job) if chosen else GearSearch.EMPTY
	_example.visible = not found and chosen and issue == GearSearch.EMPTY
	_example.text = I18n.t("Try an example")
	_save.text = I18n.t("Save targets")
	_save.disabled = _draft == _saved or not GearSearch.validate(_draft,_job).is_empty()
	_run.text = I18n.t("Search gear") if not found else I18n.t("Refresh matches")
	_run.disabled = not issue.is_empty()
	for i in PAGE:
		_rows[i].visible = _page*PAGE+i < _draft.size()
		_rows[i].queue_redraw()
	_card.queue_redraw()

func _draw_row(b: Button, i: int) -> void:
	var index := _page*PAGE+i
	if not visible or index >= _draft.size():
		return
	var row := _draft[index]
	var frame := BattleTrim.bevel(Rect2(Vector2.ONE,b.size-Vector2(2,2)),6)
	b.draw_colored_polygon(frame,Color("523731") if index == _selected else Color("282435"))
	BattleTrim.line(b,frame,LIGHT if b.is_hovered() else (GOLD if index == _selected else EDGE))
	var state := I18n.t("Enabled") if row.enabled else I18n.t("Paused")
	var ink := GOOD if row.enabled else MUTED
	if not GearSearch.problem(row,_job).is_empty():
		state = I18n.t("Needs filters")
		ink = BAD
	BattleTrim.text(b,Rect2(13,3,189,23),row.name,16,TEXT,HORIZONTAL_ALIGNMENT_LEFT)
	BattleTrim.text(b,Rect2(199,3,89,23),state,14,ink,HORIZONTAL_ALIGNMENT_RIGHT)
	var parts := PackedStringArray()
	if row.item != "":
		parts.append(I18n.t(ItemDB.item(row.item).display_name))
	else:
		if row.rarity != "":
			parts.append(I18n.t(ItemDB.rarity_name(row.rarity)))
		if row.slot != "":
			parts.append(I18n.t(ItemDB.slot_name(row.slot)))
	if row.skill != "":
		parts.append(I18n.t(SkillDB.skill(row.skill).display_name)+(" +%d" % row.rank if row.rank > 0 else ""))
	if row.quality:
		parts.append("≥ %d%%" % row.quality)
	if row.holes:
		parts.append(I18n.f("At least %d sockets",[row.holes]))
	for line: Dictionary in row.lines:
		parts.append(GearWish.stat_title(line.stat,_job))
	BattleTrim.text(b,Rect2(13,25,275,20)," · ".join(parts),14,MUTED,HORIZONTAL_ALIGNMENT_LEFT)

func _text(x: int, y: int, width: int, value: String, ink := TEXT, px := 15, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	BattleTrim.text(_card,Rect2(x,y,width,26),value,px,ink,align)

func _draw_card() -> void:
	if not visible:
		return
	WardrobeTrim._draw_frame(_card,0)
	UiKit.draw_compass(_card,Vector2(34,26),11,GOLD)
	var found := _results.visible
	_text(57,13,455,I18n.t("Gear search & tracking"),LIGHT,21)
	var title := I18n.f("Matches · %s",[_draft[_selected].name]) if found else I18n.t("Search now or save targets for future drops.")
	_text(512,13,472,title,TEXT,15,HORIZONTAL_ALIGNMENT_RIGHT)
	if not found:
		_card.draw_line(Vector2(345,68),Vector2(345,532),EDGE)
		_text(25,74,171,I18n.f("Targets · %d/%d",[_draft.size(),GearSearch.LIMIT]),LIGHT,17)
		_text(103,453,144,"%d / %d" % [_page+1,maxi(1,ceili(_draft.size()/float(PAGE)))],TEXT,15,HORIZONTAL_ALIGNMENT_CENTER)
		if _selected < 0:
			_text(380,270,685,I18n.t("Add a target or save to stop tracking all gear."),MUTED,17,HORIZONTAL_ALIGNMENT_CENTER)
	_card.draw_line(Vector2(26,548),Vector2(1094,548),EDGE)
	var tip := I18n.t("Saving marks matching drops even if hidden. Searching alone will not change your filters.")
	if found:
		tip = I18n.t("Compare bag items or open the catalog to choose a dungeon and difficulty.")
	_text(28,555,1060,tip,MUTED,15)
	var offset := 247 if found or _example.visible else 28
	var error := GearSearch.validate(_draft,_job)
	var message := I18n.t("Unsaved changes") if _draft != _saved else I18n.t("Tracking is up to date.")
	var ink := LIGHT if _draft != _saved else GOOD
	if not _status.is_empty():
		message = I18n.t(_status)
		ink = BAD if _error else GOOD
	elif not error.is_empty():
		message = I18n.t(error)
		ink = BAD if error != GearSearch.EMPTY else LIGHT
	_text(offset,599,715-offset,message,ink)
