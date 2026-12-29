class_name VaultBar
extends Control
## 仓库标签条固定显示四个自建标签。浏览仓库、编辑标签和选择移动目标共用一份有序列表。
## 编辑时只是草稿，删除另需确认。移动弹窗只发目标标签，实物与数量由仓库在成交时重新校验。
signal switched(key: String)
signal relocate(key: String)
signal failed
const WIDTH := 4
const CHOICES := 10
const GOLD := WardrobeTrim.GOLD
const TEXT := WardrobeTrim.TEXT
const MUTED := WardrobeTrim.MUTED
const BAD := Color("ffab93")
const EDGE := WardrobeTrim.EDGE
enum Mode { BROWSE, ADD, EDIT, DELETE, MOVE }
var active := VaultTabs.ALL
var _box: SharedChest
var _offset := 0
var _buttons: Array[Button] = []
var _left: Button
var _right: Button
var _new: Button
var _manage: Button
var _shade := ColorRect.new()
var _dialog := Control.new()
var _input := LineEdit.new()
var _ok: Button
var _cancel: Button
var _delete: Button
var _back: Button
var _forth: Button
var _colors: Array[Button] = []
var _targets: Array[Button] = []
var _mode := Mode.BROWSE
var _tone := 0
var _position := 0
var _source := ""
var _moving_name := ""
var _typed := ""
var _warning := ""

func _button(parent: Control, rect: Rect2, callback: Callable) -> Button:
	var b := UiKit.button("")
	WardrobeTrim.button(b)
	b.clip_text = true
	b.position = rect.position
	b.size = rect.size
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in WIDTH+2:
		var x := 28+i*99 if i < 2 else 267+(i-2)*135
		var b := _button(self,Rect2(x,59,92 if i < 2 else 129,36),_pick.bind(i))
		b.toggle_mode = true
		_buttons.append(b)
	_left = _button(self,Rect2(228,59,32,36),_scroll.bind(-1))
	_right = _button(self,Rect2(809,59,32,36),_scroll.bind(1))
	_left.text = "‹"
	_right.text = "›"
	_new = _button(self,Rect2(851,59,115,36),start_edit.bind(true))
	_manage = _button(self,Rect2(973,59,114,36),start_edit.bind(false))
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.color = Color("0e0d19",0.79)
	_shade.hide()
	_shade.add_child(_dialog)
	_dialog.size = Vector2(568,386)
	_dialog.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	_dialog.draw.connect(_draw_dialog)
	_input.add_theme_font_override("font",UiKit.font())
	_input.add_theme_font_size_override("font_size",18)
	_input.position = Vector2(38,104)
	_input.size = Vector2(492,42)
	_input.max_length = VaultTabs.MAX_NAME
	_input.text_changed.connect(func(_v: String) -> void: _validate())
	_input.text_submitted.connect(func(_v: String) -> void: save_edit())
	_dialog.add_child(_input)
	for i in VaultTabs.COLORS.size():
		var b := _button(_dialog,Rect2(38+i*53,171,46,35),choose_color.bind(i))
		b.draw.connect(_swatch.bind(b,i))
		_colors.append(b)
	for i in CHOICES:
		_targets.append(_button(_dialog,Rect2(38+i%2*251,99+floori(i/2.0)*42,241,35),_destination.bind(i)))
	_back = _button(_dialog,Rect2(38,230,42,34),_step.bind(-1))
	_forth = _button(_dialog,Rect2(254,230,42,34),_step.bind(1))
	_back.text = "‹"
	_forth.text = "›"
	_delete = _button(_dialog,Rect2(38,319,141,39),_ask_delete)
	_delete.add_theme_color_override("font_color",BAD)
	_cancel = _button(_dialog,Rect2(250,319,120,39),cancel)
	_ok = _button(_dialog,Rect2(380,319,150,39),save_edit)

func bind_box(box: SharedChest) -> void:
	_box = box
	_offset = 0
	active = VaultTabs.ALL
	_hide_dialog()
	refresh()

func _at(i: int) -> String:
	if i < 2:
		return VaultTabs.ALL if i == 0 else VaultTabs.NONE
	return _box.tabs.order[_offset+i-2]

func refresh() -> void:
	var tabs := _box.tabs
	for i in _buttons.size():
		var b := _buttons[i]
		b.visible = i < 2 or _offset+i-2 < tabs.order.size()
		if not b.visible:
			continue
		var key := _at(i)
		b.text = tabs.title(key)
		b.tooltip_text = b.text
		b.set_pressed_no_signal(active == key)
		var tint: Color = VaultTabs.COLORS[tabs.tone(key)] if i >= 2 else TEXT
		b.add_theme_color_override("font_color",tint)
		b.add_theme_color_override("font_pressed_color",tint.lightened(0.18))
	_left.disabled = _offset == 0
	_right.disabled = _offset+WIDTH >= tabs.order.size()
	_new.text = I18n.t("+ New tab")
	_manage.text = I18n.t("Edit tab")
	_new.disabled = not _box.ready
	_manage.disabled = not _box.ready or active in [VaultTabs.ALL,VaultTabs.NONE]
	queue_redraw()

func _draw() -> void:
	if _box == null:
		return
	if _box.tabs.order.is_empty():
		BattleTrim.text(self,Rect2(272,60,520,35),I18n.t("Create a tab to group gear and supplies."),15,MUTED)
	for i in WIDTH:
		if _buttons[i+2].visible:
			var r := _buttons[i+2].get_rect()
			var tint: Color = VaultTabs.COLORS[_box.tabs.tone(_at(i+2))]
			draw_line(Vector2(r.position.x+7,r.end.y+2),Vector2(r.end.x-7,r.end.y+2),tint,2)

func _scroll(step: int) -> void:
	_offset = clampi(_offset+step*WIDTH,0,maxi(0,_box.tabs.order.size()-WIDTH))
	refresh()

func _pick(i: int) -> void:
	select(_at(i))

func select(key: String) -> void:
	if key != VaultTabs.ALL and not _box.tabs.has(key):
		return
	active = key
	var n := _box.tabs.order.find(active)
	if n >= 0 and (n < _offset or n >= _offset+WIDTH):
		_offset = n - n%WIDTH
	_offset = clampi(_offset,0,maxi(0,_box.tabs.order.size()-WIDTH))
	refresh()
	switched.emit(key)

func editing() -> bool:
	return _mode != Mode.BROWSE

func _hide_dialog() -> void:
	_mode = Mode.BROWSE
	_input.release_focus()
	_shade.hide()

func cancel() -> void:
	if _mode == Mode.DELETE:
		_mode = Mode.EDIT
		_show_dialog()
	else:
		_hide_dialog()

func start_edit(creating: bool) -> void:
	if not _box.ready or (not creating and active in [VaultTabs.ALL,VaultTabs.NONE]):
		return
	_mode = Mode.ADD if creating else Mode.EDIT
	_position = _box.tabs.order.size() if creating else _box.tabs.order.find(active)
	_tone = _position % VaultTabs.COLORS.size() if creating else _box.tabs.tone(active)
	_input.text = "" if creating else _box.tabs.title(active)
	_show_dialog()
	_input.grab_focus()
	_input.select_all()

func _ask_delete() -> void:
	if _mode == Mode.EDIT:
		_mode = Mode.DELETE
		_show_dialog()

func start_move(source: String, item: String) -> void:
	_mode = Mode.MOVE
	_position = 0
	_source = source
	_moving_name = item
	_show_dialog()

func _show_dialog() -> void:
	var moving := _mode == Mode.MOVE
	var typing := _mode in [Mode.ADD,Mode.EDIT]
	_shade.show()
	_input.visible = typing
	_input.placeholder_text = I18n.f("Tab name · up to %d characters",[VaultTabs.MAX_NAME])
	_delete.visible = _mode == Mode.EDIT
	_delete.text = I18n.t("Delete tab")
	_ok.visible = not moving
	_ok.text = I18n.t("Delete tab") if _mode == Mode.DELETE else I18n.t("Create") if _mode == Mode.ADD else I18n.t("Save changes")
	_cancel.text = I18n.t("Cancel")
	_cancel.position.x = 410 if moving else 250
	for b in _colors:
		b.visible = typing
		b.queue_redraw()
	for b in [_back,_forth]:
		b.visible = moving or _mode == Mode.EDIT
		b.position.y = 321 if moving else 230
	_back.disabled = _position == 0
	_forth.disabled = (_position+1)*CHOICES > _box.tabs.order.size() if moving else _position+1 >= _box.tabs.order.size()
	for i in CHOICES:
		var b := _targets[i]
		var pos := _position*CHOICES+i
		b.visible = moving and pos <= _box.tabs.order.size()
		if b.visible:
			var key := _dest_key(pos)
			b.text = _box.tabs.title(key)
			b.tooltip_text = b.text
			b.disabled = key == _source
			b.add_theme_color_override("font_color",TEXT if pos == 0 else VaultTabs.COLORS[_box.tabs.tone(key)])
	_validate()

func _step(direction: int) -> void:
	var end := _box.tabs.order.size()
	if _mode == Mode.MOVE:
		end = floori(end/float(CHOICES))
	else:
		end -= 1
	_position = clampi(_position+direction,0,maxi(0,end))
	_show_dialog()

func _dest_key(pos: int) -> String:
	return "" if pos == 0 else _box.tabs.order[pos-1]

func _destination(i: int) -> void:
	var key := _dest_key(_position*CHOICES+i)
	if _mode == Mode.MOVE and _source != key:
		_hide_dialog()
		relocate.emit(key)

func _swatch(b: Button, i: int) -> void:
	var center := b.size/2
	b.draw_circle(center,10,VaultTabs.COLORS[i])
	if i == _tone:
		b.draw_arc(center,13,0,TAU,32,TEXT,2,true)

func choose_color(i: int) -> void:
	_tone = i
	for b in _colors:
		b.queue_redraw()

func _process(_delta: float) -> void:
	if _input.is_visible_in_tree() and _input.text != _typed:
		_validate()

func _validate() -> void:
	_typed = _input.text
	_warning = ""
	if _mode in [Mode.ADD,Mode.EDIT]:
		var value := _typed.strip_edges()
		if not value.is_empty() and not _box.tabs.valid_name(value,active if _mode == Mode.EDIT else ""):
			_warning = I18n.t("Choose a different tab name.")
		_ok.disabled = value.is_empty() or not _warning.is_empty()
	else:
		_ok.disabled = false
	_dialog.queue_redraw()

func save_edit() -> void:
	if _mode not in [Mode.ADD,Mode.EDIT,Mode.DELETE]:
		return
	_validate()
	if _ok.disabled:
		return
	var result := active
	var ok := false
	match _mode:
		Mode.ADD:
			result = _box.add_tab(_input.text,_tone)
			ok = not result.is_empty()
		Mode.EDIT:
			ok = _box.edit_tab(active,_input.text,_tone,_position)
		Mode.DELETE:
			ok = _box.remove_tab(active)
			result = VaultTabs.NONE
	_hide_dialog()
	if ok:
		select(result)
	else:
		failed.emit()

func _draw_dialog() -> void:
	if not editing():
		return
	WardrobeTrim._draw_frame(_dialog,0)
	var title := I18n.t("Edit tab")
	if _mode == Mode.ADD:
		title = I18n.t("+ New tab")
	elif _mode == Mode.DELETE:
		title = I18n.t("Delete tab")
	elif _mode == Mode.MOVE:
		title = I18n.t("Move to tab")
	BattleTrim.text(_dialog,Rect2(30,10,508,31),title,20,GOLD,HORIZONTAL_ALIGNMENT_LEFT)
	if _mode == Mode.DELETE:
		BattleTrim.text(_dialog,Rect2(38,112,492,43),_box.tabs.title(active),23,TEXT)
		BattleTrim.text(_dialog,Rect2(38,177,492,35),I18n.t("Items move to Unfiled. Nothing will be destroyed."),17,BAD)
	elif _mode == Mode.MOVE:
		BattleTrim.text(_dialog,Rect2(38,56,492,35),_moving_name,17,GOLD)
		var pages := ceili((_box.tabs.order.size()+1)/float(CHOICES))
		BattleTrim.text(_dialog,Rect2(84,322,166,32),"%d / %d" % [_position+1,pages],16,TEXT)
	else:
		BattleTrim.text(_dialog,Rect2(38,63,492,36),I18n.t("Tab name and color"),16,TEXT,HORIZONTAL_ALIGNMENT_LEFT)
		BattleTrim.text(_dialog,Rect2(38,271,492,35),_warning,15,BAD,HORIZONTAL_ALIGNMENT_LEFT)
		if _mode == Mode.EDIT:
			var order_text := I18n.f("Position %d / %d",[_position+1,_box.tabs.order.size()])
			BattleTrim.text(_dialog,Rect2(84,230,166,34),order_text,15,TEXT)
