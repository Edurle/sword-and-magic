class_name OrganizePanel
extends ColorRect
## 自上而下编辑整理规则，行内条件取交集。所有编辑都在草稿内，保存只改设置，预览和执行不代为保存。
## 预览逐件列出匹配结果，执行只提交这一份报价。仓库目的地按标签键保存，不用显示名猜测已删除的标签。
signal closed

const CARD := Vector2(1120,672)
const LIST := 6
const PAGE := 7
const OPTIONS := 15
const FIELDS := ["rarity","slot","quality","holes","target"]
const ACTIONS := ["keep","lock","store"]
const FLAGS := ["watched","favorite"]
const AUTO := ["pickup","returning"]
const LIGHT := WardrobeTrim.LIGHT
const GOLD := WardrobeTrim.GOLD
const EDGE := WardrobeTrim.EDGE
const MUTED := WardrobeTrim.MUTED
const TEXT := WardrobeTrim.TEXT
const GOOD := Color("97e4c5")
const BAD := Color("ffac8e")
const BLUE := Color("97ceff")

var _game: Game
var _org: GearOrganizer
var _draft := {}
var _targets := {}
var _selected := -1
var _page := 0
var _plan := {}
var _done := false
var _stale := false
var _busy := false
var _revision := -1
var _message := ""
var _error := false
var _card := Control.new()
var _edit := Control.new()
var _form := Control.new()
var _preview := Control.new()
var _dialog := ColorRect.new()
var _picker := Control.new()
var _key := ""
var _choices: Array = []
var _offset := 0
var _picks: Array[Button] = []
var _left: Button
var _right: Button
var _cancel: Button
var _close: Button
var _add: Button
var _rules: Array[Button] = []
var _up: Button
var _down: Button
var _prev: Button
var _next: Button
var _templates: Array[Button] = []
var _title := LineEdit.new()
var _query := LineEdit.new()
var _enable: Button
var _remove: Button
var _values: Array[Button] = []
var _flags: Array[Button] = []
var _actions: Array[Button] = []
var _auto: Array[Button] = []
var _save: Button
var _try: Button
var _back: Button
var _run: Button
var _earlier: Button
var _later: Button

func _init() -> void:
	hide()
	color = Color("11101d",0.82)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _button(parent: Control, rect: Rect2, callback: Callable, toggle := false) -> Button:
	var b := UiKit.button("")
	WardrobeTrim.button(b)
	b.position = rect.position
	b.size = rect.size
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.toggle_mode = toggle
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _field(field: LineEdit, key: String, rect: Rect2, limit: int) -> void:
	field.add_theme_font_override("font",UiKit.font())
	field.add_theme_font_size_override("font_size",15)
	field.max_length = limit
	field.clear_button_enabled = true
	field.position = rect.position
	field.size = rect.size
	field.text_changed.connect(func(value: String) -> void: set_field(key,value))
	field.text_submitted.connect(func(_v: String) -> void: field.release_focus())
	_form.add_child(field)

func _ready() -> void:
	add_child(_card)
	_card.size = CARD
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	_card.draw.connect(_draw_card)
	for layer: Control in [_edit,_form,_preview]:
		layer.size = CARD
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card.add_child(layer)
	_close = _button(_card,Rect2(1004,10,91,32),close)
	_add = _button(_edit,Rect2(234,66,140,34),add_rule)
	for i in LIST:
		var b := _button(_edit,Rect2(28,112+i*59,346,53),select_rule.bind(i,true))
		for state: String in ["normal","pressed","hover","disabled"]:
			b.add_theme_stylebox_override(state,BattleTrim.empty_panel())
		b.draw.connect(_draw_rule.bind(b,i))
		_rules.append(b)
	_up = _button(_edit,Rect2(28,479,78,32),shift.bind(-1))
	_down = _button(_edit,Rect2(112,479,78,32),shift.bind(1))
	_prev = _button(_edit,Rect2(237,479,35,32),page.bind(-1))
	_next = _button(_edit,Rect2(339,479,35,32),page.bind(1))
	for i in 3:
		_templates.append(_button(_edit,Rect2(454,200+i*80,592,59),_start.bind(i)))
	_enable = _button(_form,Rect2(883,65,108,33),_toggle.bind("enabled"),true)
	_remove = _button(_form,Rect2(1000,65,89,33),remove_rule)
	_field(_title,"name",Rect2(425,134,212,38),GearOrganizer.MAX_NAME)
	_field(_query,"query",Rect2(650,134,439,38),64)
	for i in FIELDS.size():
		var x := 425+(i%2)*338
		var y := 212+floori(i/2.0)*73
		var rect := Rect2(x,y,326,37) if i < 4 else Rect2(617,458,472,38)
		_values.append(_button(_form,rect,choose.bind(FIELDS[i])))
	for i in 2:
		_flags.append(_button(_form,Rect2(425+i*338,337,326,36),_toggle.bind(FLAGS[i]),true))
		_auto.append(_button(_edit,Rect2(28+i*275,538,265,36),_switch.bind(AUTO[i]),true))
	for i in 3:
		_actions.append(_button(_form,Rect2(425+i*225,410,214,38),set_field.bind("action",ACTIONS[i]),true))
	_save = _button(_edit,Rect2(740,607,161,40),save_rules)
	_try = _button(_edit,Rect2(912,607,177,40),preview)
	_earlier = _button(_preview,Rect2(948,543,36,33),page.bind(-1))
	_later = _button(_preview,Rect2(1053,543,36,33),page.bind(1))
	_back = _button(_preview,Rect2(720,607,169,40),cancel)
	_run = _button(_preview,Rect2(899,607,190,40),execute)
	_dialog.color = Color("0a0914",0.7)
	_dialog.size = CARD
	_card.add_child(_dialog)
	_dialog.add_child(_picker)
	_picker.size = Vector2(852,506)
	_picker.position = (CARD-_picker.size)*0.5
	_picker.draw.connect(_draw_picker)
	for i in OPTIONS:
		_picks.append(_button(_picker,Rect2(27+(i%3)*269,71+floori(i/3.0)*69,259,57),_pick.bind(i),true))
	_left = _button(_picker,Rect2(27,438,43,37),_cycle.bind(-1))
	_right = _button(_picker,Rect2(152,438,43,37),_cycle.bind(1))
	_cancel = _button(_picker,Rect2(689,438,134,37),_dialog.hide)
	for b in [_prev,_earlier,_left]:
		b.text = "‹"
	for b in [_next,_later,_right]:
		b.text = "›"
	_dialog.hide()

func open(game: Game) -> void:
	_game = game
	_org = game.player.organizer
	_draft = _org.settings()
	_targets = _org.targets(game)
	_message = ""
	_selected = -1 if _draft.rules.is_empty() else 0
	_page = 0
	show()
	sync()

func close() -> void:
	if not visible:
		return
	hide()
	_dialog.hide()
	_draft = {}
	_plan = {}
	_done = false
	_stale = false
	_game = null
	_org = null
	closed.emit()

func cancel() -> void:
	if _dialog.visible:
		_dialog.hide()
	elif _title.has_focus() or _query.has_focus():
		_blur()
	elif not _plan.is_empty():
		_plan = {}
		_done = false
		_stale = false
		_page = floori(maxi(_selected,0)/float(LIST))
		sync()
	else:
		close()

func _blur() -> void:
	_title.release_focus()
	_query.release_focus()

func _editing() -> bool:
	return visible and not _busy and _plan.is_empty() and not _dialog.visible

func _current() -> Dictionary:
	return _draft.rules[_selected] if _selected >= 0 and _selected < _draft.rules.size() else {}

func select_rule(index: int, local := false) -> void:
	if local:
		index += _page*LIST
	if not _editing() or index < 0 or index >= _draft.rules.size():
		return
	_blur()
	_message = ""
	_selected = index
	_page = floori(index/float(LIST))
	sync()

func add_rule() -> void:
	if not _editing() or _draft.rules.size() >= GearOrganizer.MAX_RULES:
		return
	var row := GearOrganizer.blank()
	var names := {}
	for previous: Dictionary in _draft.rules:
		names[str(previous.name).strip_edges().to_lower()] = true
	for i in range(1,GearOrganizer.MAX_RULES+1):
		row.name = I18n.f("Rule %d",[i])
		if not names.has(row.name.to_lower()):
			break
	_draft.rules.append(row)
	select_rule(_draft.rules.size()-1)

func _start(index: int) -> void:
	if not _editing() or not _draft.rules.is_empty() or (index == 2 and _targets.is_empty()):
		return
	add_rule()
	match index:
		0:
			set_field("favorite",true)
		1:
			set_field("watched",true)
			set_field("action","lock")
		2:
			set_field("holes",5)
			set_field("action","store")

func remove_rule() -> void:
	if not _editing() or _selected < 0:
		return
	_blur()
	_draft.rules.remove_at(_selected)
	_message = ""
	_selected = mini(_selected,_draft.rules.size()-1)
	_page = floori(maxi(0,_selected)/float(LIST))
	sync()

func shift(delta: int) -> void:
	var target := _selected+delta
	if not _editing() or _selected < 0 or target < 0 or target >= _draft.rules.size():
		return
	var old := _current()
	_draft.rules.remove_at(_selected)
	_draft.rules.insert(target,old)
	select_rule(target)

func _toggle(key: String) -> void:
	set_field(key,not _current()[key])

func _switch(key: String) -> void:
	if not _editing():
		return
	_draft[key] = not _draft[key]
	_message = ""
	sync()

func set_field(key: String, value: Variant) -> void:
	if not _editing() or not _current().has(key):
		return
	if (key == "action" and value == "store" and _targets.is_empty()) or (key == "target" and not _targets.has(value)):
		return
	_current()[key] = value
	if key == "action" and value != "store":
		_current().target = ""
	_message = ""
	sync()

func _pages() -> int:
	return maxi(1,ceili(_draft.rules.size()/float(LIST)) if _plan.is_empty() else ceili(_plan.rows.size()/float(PAGE)))

func page(delta: int) -> void:
	if _dialog.visible:
		return
	var target := clampi(_page+delta,0,_pages()-1)
	if _plan.is_empty():
		if target != _page:
			select_rule(target*LIST)
	else:
		_page = target
		sync()

func choose(key: String) -> void:
	if not _editing() or _current().is_empty() or key not in FIELDS:
		return
	_blur()
	_key = key
	_choices = []
	match key:
		"rarity","slot":
			_choices.append("")
			var source := ItemDB.slots() if key == "slot" else ItemDB.rarities()
			for entry: Dictionary in source:
				_choices.append(entry.id)
		"quality":
			_choices.append(0)
			_choices.append_array(range(ItemStack.QUALITY_MAX,ItemStack.QUALITY_MIN-1,-1))
		"holes":
			_choices = [0,1,2,3,4,5]
		"target":
			_choices = _targets.keys()
	if _choices.is_empty():
		return
	_offset = floori(maxi(0,_choices.find(_current()[key]))/float(OPTIONS))
	_dialog.show()
	_cycle(0)

func _cycle(delta: int) -> void:
	var last := ceili(_choices.size()/float(OPTIONS))-1
	_offset = clampi(_offset+delta,0,last)
	for i in OPTIONS:
		var b := _picks[i]
		var pos := _offset*OPTIONS+i
		b.visible = pos < _choices.size()
		if b.visible:
			b.text = _display(_key,_choices[pos])
			b.set_pressed_no_signal(_current()[_key] == _choices[pos])
	_left.visible = last > 0
	_right.visible = last > 0
	_left.disabled = _offset == 0
	_right.disabled = _offset == last
	_cancel.text = I18n.t("Cancel")
	_picker.queue_redraw()

func _pick(index: int) -> void:
	var pos := _offset*OPTIONS+index
	if not _dialog.visible or pos < 0 or pos >= _choices.size():
		return
	_dialog.hide()
	set_field(_key,_choices[pos])

func save_rules() -> void:
	if not _editing() or not _org.problem(_draft).is_empty():
		return
	_blur()
	_busy = true
	var success := _org.save_rules(_game,_draft)
	_busy = false
	if not visible:
		return
	if success:
		_draft = _org.settings()
	_message = "Saved. Equipment unchanged." if success else "Rules could not be saved."
	_error = not success
	sync()

func preview() -> void:
	if not visible or _busy or _dialog.visible or not _org.problem(_draft).is_empty():
		return
	_blur()
	_plan = _org.preview(_game,_draft)
	_revision = _game.player.inventory.revision
	_stale = false
	_done = false
	_message = "Check the rules and try again." if _plan.is_empty() else ""
	_error = true
	_page = 0
	sync()

func execute() -> void:
	if not visible or _busy or _plan.is_empty():
		return
	if _done:
		close()
		return
	if _stale or _revision != _game.player.inventory.revision:
		_targets = _org.targets(_game)
		preview()
		return
	if not SharedChest.available(_game) or _plan.locked+_plan.stored == 0:
		return
	_busy = true
	var ok := _org.execute(_game,_plan)
	_busy = false
	if visible:
		_done = ok
		_stale = not ok
		sync()

func retranslate() -> void:
	if visible:
		_targets = _org.targets(_game)
		if not _plan.is_empty() and not _done:
			_stale = true
		sync()

func sync() -> void:
	if not visible or _busy:
		return
	var editing := _plan.is_empty()
	_edit.visible = editing
	_form.visible = editing and _selected >= 0
	_preview.visible = not editing
	_close.text = I18n.t("Close")
	if editing:
		_sync_list()
		if _form.visible:
			_sync_form()
		if _dialog.visible:
			_cycle(0)
	else:
		if not _done and _game.player.inventory.revision != _revision:
			_stale = true
		_earlier.disabled = _page == 0
		_later.disabled = _page >= _pages()-1
		_back.text = I18n.t("Back to rules")
		_run.text = I18n.t("Close") if _done else (I18n.t("Refresh preview") if _stale else I18n.t("Confirm & run once"))
		_run.disabled = not _done and not _stale and (not SharedChest.available(_game) or _plan.stored+_plan.locked == 0)
	_card.queue_redraw()

func _sync_list() -> void:
	_add.text = "+  " + I18n.t("Add rule")
	_add.disabled = _draft.rules.size() >= GearOrganizer.MAX_RULES
	for i in LIST:
		_rules[i].visible = _page*LIST+i < _draft.rules.size()
		_rules[i].queue_redraw()
	_up.text = "↑  "+I18n.t("Raise")
	_down.text = "↓  "+I18n.t("Lower")
	_up.disabled = _selected <= 0
	_down.disabled = _selected < 0 or _selected+1 >= _draft.rules.size()
	_prev.disabled = _page == 0
	_next.disabled = _page+1 >= _pages()
	for i in 2:
		var enabled: bool = _draft[AUTO[i]]
		_auto[i].text = (I18n.t("Auto-lock on pickup") if i == 0 else I18n.t("Auto-store on return")) + "  ·  " + _on(enabled)
		_auto[i].set_pressed_no_signal(enabled)
	var tags := [I18n.t("Favorite items"),I18n.t("Gear watched by your loot filter"),I18n.t("Five or more sockets")]
	for i in 3:
		_templates[i].visible = _selected < 0
		_templates[i].text = "%s    →    %s" % [tags[i],_action(ACTIONS[i])]
		_templates[i].disabled = i == 2 and _targets.is_empty()
	_save.text = I18n.t("Save rules")
	_try.text = I18n.t("Preview bag")
	var valid := _org.problem(_draft).is_empty()
	_save.disabled = not valid or _draft == _org.settings()
	_try.disabled = not valid or _draft.rules.is_empty()

func _sync_form() -> void:
	var rule := _current()
	if _title.text != rule.name:
		_title.text = rule.name
	if _query.text != rule.query:
		_query.text = rule.query
	_title.placeholder_text = I18n.t("Name your rule")
	_query.placeholder_text = I18n.t("Name, skill or affix · spaces mean AND")
	_enable.set_pressed_no_signal(rule.enabled)
	_enable.text = I18n.t("Enabled") if rule.enabled else I18n.t("Paused")
	_remove.text = I18n.t("Delete")
	for i in FIELDS.size():
		var key: String = FIELDS[i]
		var b := _values[i]
		b.visible = key != "target" or rule.action == "store"
		b.disabled = key == "target" and _targets.is_empty()
		b.text = _display(key,rule[key]) + "   ▾"
	for i in 2:
		_flags[i].text = (I18n.t("Watched only") if i == 0 else I18n.t("Favorites only")) + "  ·  " + _on(rule[FLAGS[i]])
		_flags[i].set_pressed_no_signal(rule[FLAGS[i]])
	for i in 3:
		_actions[i].text = _action(ACTIONS[i])
		_actions[i].set_pressed_no_signal(rule.action == ACTIONS[i])
		_actions[i].disabled = i == 2 and _targets.is_empty()

func _on(active: bool) -> String:
	return I18n.t("ON") if active else I18n.t("OFF")

func _action(key: String) -> String:
	match key:
		"keep":
			return I18n.t("Keep in bag")
		"lock":
			return I18n.t("Favorite & lock")
		"store":
			return I18n.t("Store in vault")
	return I18n.t("Skipped")

func _tone(key: String) -> Color:
	match key:
		"keep":
			return TEXT
		"lock":
			return LIGHT
		"store":
			return BLUE
	return BAD

func _heading(key: String) -> String:
	match key:
		"rarity":
			return I18n.t("Gear rarity")
		"slot":
			return I18n.t("Equipment slot")
		"quality":
			return I18n.t("Minimum base quality")
		"holes":
			return I18n.t("Minimum sockets")
	return I18n.t("Destination tab")

func _display(key: String, value: Variant) -> String:
	match key:
		"rarity":
			return I18n.t("All rarities") if value == "" else I18n.t(ItemDB.rarity_name(value))
		"slot":
			return I18n.t("Any slot") if value == "" else I18n.t(ItemDB.slot_name(value))
		"quality":
			return I18n.t("Any quality") if value == 0 else "≥ %d%%" % value
		"holes":
			return I18n.t("Any socket count") if value == 0 else I18n.f("At least %d sockets",[value])
	return _targets.get(value,I18n.t("Target tab unavailable"))

func _summary(row: Dictionary) -> String:
	var parts := PackedStringArray()
	for key: String in ["rarity","slot","quality","holes"]:
		if row[key]:
			parts.append(_display(key,row[key]))
	if row.watched:
		parts.append(I18n.t("Watched only"))
	if row.favorite:
		parts.append(I18n.t("Favorites only"))
	if not row.query.strip_edges().is_empty():
		parts.append(row.query)
	return " · ".join(parts) if not parts.is_empty() else I18n.t("No conditions")

func _line(x: float,y: float,w: float,text: String,px := 15,tint := TEXT,align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	BattleTrim.text(_card,Rect2(x,y,w,24),text,px,tint,align)

func _draw_rule(b: Button, i: int) -> void:
	var idx := _page*LIST+i
	if not visible or not _plan.is_empty() or idx >= _draft.rules.size():
		return
	var row: Dictionary = _draft.rules[idx]
	var frame := BattleTrim.bevel(Rect2(Vector2.ONE,b.size-Vector2(2,2)),6)
	b.draw_colored_polygon(frame,Color("523731") if idx == _selected else Color("282435"))
	BattleTrim.line(b,frame,LIGHT if b.is_hovered() else (GOLD if idx == _selected else EDGE))
	BattleTrim.text(b,Rect2(5,13,36,26),"%02d" % (idx+1),18,LIGHT if row.enabled else MUTED)
	b.draw_line(Vector2(44,9),Vector2(44,44),EDGE)
	BattleTrim.text(b,Rect2(55,4,156,22),row.name,16,TEXT if row.enabled else MUTED,HORIZONTAL_ALIGNMENT_LEFT)
	var tag := _action(row.action) if row.enabled else I18n.t("Paused")
	BattleTrim.text(b,Rect2(214,4,118,22),tag,14,_tone(row.action) if row.enabled else MUTED,HORIZONTAL_ALIGNMENT_RIGHT)
	BattleTrim.text(b,Rect2(55,26,278,21),_summary(row).left(45),14,MUTED,HORIZONTAL_ALIGNMENT_LEFT)

func _draw_picker() -> void:
	if not _dialog.visible:
		return
	WardrobeTrim._draw_frame(_picker,0)
	BattleTrim.text(_picker,Rect2(28,12,793,28),_heading(_key),20,LIGHT,HORIZONTAL_ALIGNMENT_LEFT)
	if _left.visible:
		BattleTrim.text(_picker,Rect2(72,438,78,37),"%d / %d" % [_offset+1,ceili(_choices.size()/float(OPTIONS))],16,TEXT)

func _draw_card() -> void:
	if not visible or _game == null:
		return
	WardrobeTrim._draw_frame(_card,0)
	UiKit.draw_compass(_card,Vector2(34,26),11,GOLD)
	var title := I18n.t("Equipment organizer") if _plan.is_empty() else (I18n.t("Equipment organized") if _done else I18n.t("Review & run"))
	_line(57,14,365,title,20,LIGHT)
	_line(426,14,549,I18n.t("No automatic sale or salvage. Battle setups stay in the bag."),14,MUTED,HORIZONTAL_ALIGNMENT_RIGHT)
	_card.draw_line(Vector2(28,592),Vector2(1089,592),EDGE)
	if _plan.is_empty():
		_draw_editor()
	else:
		_draw_preview()

func _draw_editor() -> void:
	_card.draw_line(Vector2(400,68),Vector2(400,509),EDGE)
	_card.draw_line(Vector2(28,524),Vector2(1089,524),EDGE)
	UiKit.draw_compass(_card,Vector2(400,524),7,GOLD)
	_line(28,71,193,I18n.f("Rule priority · %d/%d",[_draft.rules.size(),GearOrganizer.MAX_RULES]),16,LIGHT)
	_line(273,483,66,"%d / %d" % [_page+1,_pages()],15,TEXT,HORIZONTAL_ALIGNMENT_CENTER)
	if _selected < 0:
		UiKit.draw_compass(_card,Vector2(201,226),25,GOLD)
		_line(29,267,345,I18n.t("No rules yet"),19,LIGHT,HORIZONTAL_ALIGNMENT_CENTER)
		_line(29,297,345,I18n.t("First match wins."),15,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
		_line(453,126,591,I18n.t("Start with a shortcut"),22,LIGHT,HORIZONTAL_ALIGNMENT_CENTER)
		if _targets.is_empty():
			_line(454,433,592,I18n.t("Choose a destination in town."),14,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_line(425,69,445,I18n.t("Match every condition below."),18,LIGHT)
		_line(425,107,204,I18n.t("Rule name"),14,MUTED)
		_line(650,107,423,I18n.t("Search conditions"),14,MUTED)
		for i in 4:
			_line(425+(i%2)*338,185+floori(i/2.0)*73,326,_heading(FIELDS[i]),14,MUTED)
		_line(425,382,563,I18n.t("If matched"),16,LIGHT)
		var row := _current()
		if row.action == "store":
			_line(425,465,178,_heading("target"),15,MUTED)
			var note := I18n.t("Favorite gear requires the Favorites only condition for storage.") if not _targets.is_empty() else I18n.t("Choose a destination in town.")
			_line(425,497,664,note,14,MUTED)
		else:
			var note := I18n.t("Gear stays in the bag and later rules are skipped.") if row.action == "keep" else I18n.t("Locks the item against accidental sale and salvage.")
			_line(425,466,664,note,15,MUTED)
	_line(601,532,485,I18n.t("Auto actions use saved rules only."),14,LIGHT)
	_line(601,555,485,I18n.t("Return stores loot from this run only."),14,MUTED)
	var message := _org.problem(_draft)
	var tone := BAD
	if message.is_empty() and _message != "":
		message = I18n.t(_message)
		tone = BAD if _error else GOOD
	if message.is_empty():
		message = I18n.t("First match wins.")
		tone = MUTED
		if _draft != _org.settings():
			message = I18n.t("Unsaved changes") + "   ·   " + message
			tone = LIGHT
	_line(28,615,673,message,16,tone)

func _draw_preview() -> void:
	var titles := [I18n.t("Kept in bag"),I18n.t("Favorite & lock"),I18n.t("Stored"),I18n.t("Skipped")]
	var counts := [_plan.kept,_plan.locked,_plan.stored,_plan.skipped]
	for i in 4:
		var x := 29+i*269
		var frame := BattleTrim.bevel(Rect2(x,66,255,56),7)
		_card.draw_colored_polygon(frame,Color("282435"))
		BattleTrim.line(_card,frame,EDGE)
		_line(x+16,82,164,titles[i],16,MUTED)
		_line(x+184,82,54,I18n.num(counts[i]),21,[TEXT,LIGHT,BLUE,BAD][i],HORIZONTAL_ALIGNMENT_RIGHT)
	_line(34,136,292,I18n.f("Matched gear · %d",[_plan.rows.size()]),15,LIGHT)
	_line(349,136,193,I18n.t("Matched rule"),15,LIGHT)
	_line(552,136,157,I18n.t("Planned action"),15,LIGHT)
	_line(729,136,359,I18n.t("Destination or reason"),15,LIGHT)
	for i in PAGE:
		var pos := _page*PAGE+i
		if pos >= _plan.rows.size():
			break
		var row: Dictionary = _plan.rows[pos]
		var item: ItemStack = row.piece
		var y := 169+i*50
		if i%2 == 0:
			_card.draw_rect(Rect2(29,y,1060,48),Color("292435"))
		var tex := RealmArt.item_icon(item.def)
		if tex != null:
			_card.draw_texture_rect(tex,Rect2(37,y+4,40,40),false)
		_line(87,y+12,241,item.prefix()+GearDB.rolled_name(item),16,ItemDB.rarity_color(item.def.rarity))
		_line(349,y+12,193,row.rule,15,TEXT)
		_line(552,y+12,159,_action(row.action),15,_tone(row.action))
		_line(729,y+12,349,row.detail,14,BAD if row.action == "skip" else MUTED)
	if _plan.rows.is_empty():
		_line(32,304,1055,I18n.t("No equipment matches these rules."),18,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
	_line(29,548,840,I18n.t("All bagged equipment. Worn items are excluded."),15,MUTED)
	_line(984,547,69,"%d / %d" % [_page+1,_pages()],15,TEXT,HORIZONTAL_ALIGNMENT_CENTER)
	var message := I18n.t("Apply the draft once. Saved rules are unchanged.")
	if _done:
		message = I18n.t("Changes applied. Your saved rules are unchanged.")
	elif _stale:
		message = I18n.t("Preview is out of date. Refresh and check again.")
	elif not SharedChest.available(_game):
		message = I18n.t("Return to town to run this preview.")
	_line(28,615,671,message,15,GOOD if _done else (BAD if _stale else MUTED))
