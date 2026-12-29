class_name WishEditor
extends Control
## 外层持有追踪草稿。表单直接改同一份字典，不操作存档、背包或追踪开关。
## 条件选择、检索和数值输入都在 730×465 内。弹层确认前不发 edited，换一条草稿会丢弃尚未确认的输入。
signal edited
const SIZE := Vector2(730,465)
const PAGE := 12
const MAX_LINES := 3
const BASE := ["item","slot","rarity","quality","holes","skill","rank"]
const DETAIL := ["stat","min","tier","perfect"]
const SEARCHABLE := ["item","stat","skill","slot"]
const TEXT := WardrobeTrim.TEXT
const MUTED := WardrobeTrim.MUTED
const GOLD := WardrobeTrim.GOLD
const LIGHT := WardrobeTrim.LIGHT
const EDGE := WardrobeTrim.EDGE
const GOOD := Color("97e4c5")
const BAD := Color("ffab93")
const BASE_RECTS := [Rect2(277,25,453,37),Rect2(0,97,170,37),Rect2(181,97,172,37),
	Rect2(364,97,179,37),Rect2(554,97,176,37),Rect2(0,169,464,37),Rect2(475,169,255,37)]
const COLUMNS := [[0,295],[305,133],[448,117],[575,101]]
var _row := {}
var _job := ""
var _form: Control
var _name: LineEdit
var _buttons := {}
var _add: Button
var _lines: Array[Dictionary] = []
var _dialog: ColorRect
var _box: Control
var _search: LineEdit
var _number: LineEdit
var _confirm: Button
var _close: Button
var _clear: Button
var _prev: Button
var _next: Button
var _options: Array[Button] = []
var _steps: Array[Button] = []
var _key := ""
var _index := -1
var _choices: Array = []
var _terms: Array[String] = []
var _hits: Array[int] = []
var _page := 0
var _searched := ""

func _init() -> void:
	custom_minimum_size = SIZE
	size = SIZE

func _button(parent: Control, rect: Rect2, action: Callable, toggle := false) -> Button:
	var b := UiKit.button("")
	WardrobeTrim.button(b)
	b.position = rect.position
	b.size = rect.size
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.toggle_mode = toggle
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _edit(parent: Control, field: LineEdit, rect: Rect2, limit: int) -> void:
	field.add_theme_font_override("font",UiKit.font())
	field.add_theme_font_size_override("font_size",16)
	field.max_length = limit
	field.clear_button_enabled = true
	field.position = rect.position
	field.size = rect.size
	parent.add_child(field)

func _ready() -> void:
	_form = Control.new()
	_name = LineEdit.new()
	_dialog = ColorRect.new()
	_dialog.hide()
	_box = Control.new()
	_search = LineEdit.new()
	_number = LineEdit.new()
	add_child(_form)
	_form.size = SIZE
	_form.draw.connect(_draw_form)
	_edit(_form,_name,Rect2(0,25,266,37),16)
	_name.text_changed.connect(func(value: String) -> void: set_field("name",value))
	_name.text_submitted.connect(func(_v: String) -> void: _name.release_focus())
	for i in BASE.size():
		var key: String = BASE[i]
		var b := _button(_form,BASE_RECTS[i],choose.bind(key))
		b.expand_icon = true
		_buttons[key] = b
	_add = _button(_form,Rect2(585,226,145,35),choose.bind("stat"))
	for i in MAX_LINES:
		var line := {}
		var y := 301+i*55
		for j in DETAIL.size():
			var key: String = DETAIL[j]
			var action := _toggle.bind(i) if key == "perfect" else choose.bind(key,i)
			line[key] = _button(_form,Rect2(COLUMNS[j][0],y,COLUMNS[j][1],43),action,key == "perfect")
		line.erase_button = _button(_form,Rect2(686,y,44,43),remove_line.bind(i))
		line.erase_button.text = "×"
		line.erase_button.add_theme_color_override("font_color",BAD)
		line.erase_button.add_theme_font_size_override("font_size",21)
		_lines.append(line)
	_dialog.size = SIZE
	_dialog.color = Color("0e0c19",0.95)
	_dialog.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dialog)
	_dialog.add_child(_box)
	_box.position = Vector2(5,5)
	_box.size = SIZE-Vector2(10,10)
	_box.draw.connect(_draw_box)
	_close = _button(_box,Rect2(600,10,98,32),_dismiss)
	_edit(_box,_search,Rect2(20,60,402,37),64)
	_search.text_changed.connect(func(_text: String) -> void: _filter())
	_search.text_submitted.connect(func(_text: String) -> void: _search.release_focus())
	_clear = _button(_box,Rect2(544,60,154,37),_reset_choice)
	for i in PAGE:
		var b := _button(_box,Rect2(20+(i%3)*229,110+floori(i/3.0)*63,220,56),_pick.bind(i))
		for state: String in ["normal","hover","pressed","disabled"]:
			b.add_theme_stylebox_override(state,BattleTrim.empty_panel())
		b.draw.connect(_draw_choice.bind(b,i))
		_options.append(b)
	_prev = _button(_box,Rect2(269,368,44,34),page.bind(-1))
	_next = _button(_box,Rect2(407,368,44,34),page.bind(1))
	_prev.text = "‹"
	_next.text = "›"
	_edit(_box,_number,Rect2(224,147,272,54),32)
	_number.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_number.add_theme_font_size_override("font_size",22)
	_number.text_changed.connect(func(_text: String) -> void: _validate_number())
	_number.text_submitted.connect(func(_text: String) -> void: _submit_number())
	for i in 6:
		var delta: int = [-100,-10,-1,1,10,100][i]
		var b := _button(_box,Rect2(79+i*95,225,87,40),_adjust.bind(delta))
		b.text = "%+d" % delta
		_steps.append(b)
	_confirm = _button(_box,Rect2(242,310,236,46),_submit_number)
	_render()

func bind(row: Dictionary, job: String) -> void:
	if not is_same(_row,row) or _job != job:
		blur()
	_row = row
	_job = job
	if is_node_ready():
		_render()
		if _dialog.visible:
			_refresh_options()

func cancel() -> bool:
	if not is_node_ready():
		return false
	if _dialog.visible:
		_dismiss()
		return true
	if _name.has_focus():
		_name.release_focus()
		return true
	return false

func blur() -> void:
	if is_node_ready():
		_dismiss()
		_name.release_focus()

func _dismiss() -> void:
	_search.release_focus()
	_number.release_focus()
	_dialog.hide()
	_choices.clear()
	_terms.clear()
	_hits.clear()

func retranslate() -> void:
	if not is_node_ready():
		return
	_render()
	if _dialog.visible:
		_build_choices()

func _process(_delta: float) -> void:
	if not is_visible_in_tree() or _row.is_empty():
		return
	if _dialog.visible and _search.visible and _searched != _search.text:
		_filter()
	elif _name.has_focus() and _name.text != _row.name:
		set_field("name",_name.text)

func _duplicate(stat: String, index: int) -> bool:
	for i in _row.lines.size():
		if i != index and _row.lines[i].stat == stat:
			return true
	return false

func _valid(key: String, value: Variant, index: int) -> bool:
	match key:
		"name":
			return value is String
		"item":
			return value is String and (value.is_empty() or GearGoals.allowed(value,_job))
		"slot":
			return value is String and (value.is_empty() or ItemDB.has_slot(value))
		"rarity":
			return value is String and (value.is_empty() or ItemDB.has_rarity(value))
		"skill":
			return value is String and (value.is_empty() or value in LootFilter.skill_choices(_job))
		"stat":
			return value is String and value in LootFilter.stat_choices() and not _duplicate(value,index)
		"perfect":
			return value is bool
	if not value is int or value < 0:
		return false
	match key:
		"quality":
			return value == 0 or (value >= ItemStack.QUALITY_MIN and value <= ItemStack.QUALITY_MAX)
		"holes":
			return value <= 5
		"rank":
			return value == 0 or (value <= 2 and not _row.skill.is_empty())
		"tier":
			return value <= 3
		"min":
			return value <= 99999
	return false

## 选择新属性后才创建行。改同一行的属性不丢其余门槛，清技能时同步清等级。
func set_field(key: String, value: Variant, index := -1) -> void:
	if _row.is_empty() or not _valid(key,value,index):
		return
	var add: bool = key == "stat" and (index == -1 or index == _row.lines.size())
	if add:
		if _row.lines.size() >= MAX_LINES:
			return
		_row.lines.append({"stat":value,"min":0,"tier":0,"perfect":false})
	else:
		var target := _row
		if key in DETAIL:
			if index < 0 or index >= _row.lines.size():
				return
			target = _row.lines[index]
		if key == "name":
			value = value.left(16)
		if target[key] == value:
			return
		target[key] = value
		if key == "skill" and value == "":
			_row.rank = 0
	_render()
	edited.emit()

func _toggle(index: int) -> void:
	set_field("perfect",not _row.lines[index].perfect,index)

func remove_line(index: int) -> void:
	if _row.is_empty() or index < 0 or index >= _row.lines.size():
		return
	blur()
	_row.lines.remove_at(index)
	_render()
	edited.emit()

func _render() -> void:
	if _buttons.is_empty():
		return
	_form.visible = not _row.is_empty()
	if _row.is_empty():
		return
	if _name.text != _row.name:
		_name.text = _row.name
	_name.placeholder_text = I18n.t("Name this search")
	for key: String in BASE:
		var b: Button = _buttons[key]
		var value: Variant = _row[key]
		b.disabled = key == "rank" and _row.skill.is_empty()
		b.icon = _icon(key,value)
		b.text = (I18n.t("Choose a skill first") if b.disabled else _label(key,value))+"   ▾"
		b.add_theme_color_override("font_color",LIGHT if value else TEXT)
	_add.text = "+  "+I18n.t("Add affix")
	_add.disabled = _row.lines.size() >= MAX_LINES
	for i in MAX_LINES:
		var line := _lines[i]
		for b: Button in line.values():
			b.visible = i < _row.lines.size()
		if i < _row.lines.size():
			var data: Dictionary = _row.lines[i]
			for key: String in ["stat","min","tier"]:
				var note := _label(key,data[key])
				if key == "min" and data.min > 0 and ItemDB.STAT_INFO.get(data.stat,{}).get("kind","int") != "int":
					note += "%"
				line[key].text = note+"   ▾"
				line[key].tooltip_text = note
			line.perfect.set_pressed_no_signal(data.perfect)
			line.perfect.text = I18n.t("ON") if data.perfect else I18n.t("OFF")
			line.erase_button.tooltip_text = I18n.t("Drop condition")
	_form.queue_redraw()

func choose(key: String, index := -1) -> void:
	if _row.is_empty() or key not in BASE+DETAIL or not is_node_ready():
		return
	if key in DETAIL and (index < 0 or index >= _row.lines.size()):
		if key != "stat" or index != -1 or _row.lines.size() >= MAX_LINES:
			return
	if key == "rank" and _row.skill.is_empty():
		return
	if key == "perfect":
		_toggle(index)
		return
	blur()
	_key = key
	_index = index
	_page = 0
	_search.clear()
	_dialog.show()
	_build_choices()
	if key == "min":
		_number.text = str(_row.lines[index].min)
		_validate_number()
		_number.grab_focus()
		_number.select_all()
	elif _search.visible:
		_search.grab_focus()

func _build_choices() -> void:
	_choices = []
	match _key:
		"item":
			for id: String in ItemDB.ids():
				if GearGoals.allowed(id,_job):
					_choices.append(id)
		"stat":
			_choices.assign(LootFilter.stat_choices())
		"skill":
			_choices.assign(LootFilter.skill_choices(_job))
		"rarity","slot":
			for entry: Dictionary in (ItemDB.slots() if _key == "slot" else ItemDB.rarities()):
				_choices.append(entry.id)
		"holes":
			_choices = [1,2,3,4,5]
		"rank":
			_choices = [1,2]
		"tier":
			_choices = [1,2,3]
		"quality":
			_choices.assign(range(ItemStack.QUALITY_MAX,ItemStack.QUALITY_MIN-1,-1))
	_terms.clear()
	if _key in SEARCHABLE:
		for id: String in _choices:
			var tags := PackedStringArray([id,_label(_key,id)])
			match _key:
				"item":
					var def := ItemDB.item(id)
					tags.append_array([def.display_name,def.slot,I18n.t(ItemDB.slot_name(def.slot)),def.rarity,I18n.t(ItemDB.rarity_name(def.rarity))])
				"skill":
					tags.append(SkillDB.skill(id).display_name)
				"stat":
					tags.append_array([ItemDB.stat_name(id),GearDB.affix_modifier(id),I18n.t(GearDB.affix_modifier(id))])
			_terms.append(" ".join(tags).to_lower())
	_close.text = I18n.t("Cancel")
	_search.placeholder_text = I18n.t("Find an item, skill or affix")
	_search.visible = _key in SEARCHABLE
	_clear.visible = _key != "stat"
	_clear.text = _label(_key,_zero())
	_number.visible = _key == "min"
	_confirm.visible = _number.visible
	_confirm.text = I18n.t("Set minimum")
	for b in _steps:
		b.visible = _number.visible
	_filter()
	if _number.visible:
		_validate_number()

func _zero() -> Variant:
	return 0 if _key in ["quality","holes","rank","tier","min"] else ""

func _reset_choice() -> void:
	_set_choice(_zero())

func _filter() -> void:
	_searched = _search.text
	var terms := _searched.strip_edges().to_lower().replace("　"," ").split(" ",false)
	_hits.clear()
	for i in _choices.size():
		var ok := true
		if not _terms.is_empty():
			for term in terms:
				if not _terms[i].contains(term):
					ok = false
					break
		if ok:
			_hits.append(i)
	_page = 0
	_refresh_options()

func _pages() -> int:
	return maxi(1,ceili(_hits.size()/float(PAGE)))

func page(step: int) -> void:
	_page = clampi(_page+step,0,_pages()-1)
	_refresh_options()

func _refresh_options() -> void:
	_prev.visible = _pages() > 1
	_next.visible = _prev.visible
	_prev.disabled = _page == 0
	_next.disabled = _page+1 == _pages()
	for i in PAGE:
		var pos := _page*PAGE+i
		var b := _options[i]
		b.visible = pos < _hits.size()
		if b.visible:
			var value: Variant = _choices[_hits[pos]]
			b.disabled = _key == "stat" and _duplicate(value,_index)
			b.tooltip_text = I18n.t("Already selected") if b.disabled else _label(_key,value)
			b.queue_redraw()
	_box.queue_redraw()

func _pick(i: int) -> void:
	var pos := _page*PAGE+i
	if _dialog.visible and i >= 0 and i < PAGE and pos < _hits.size() and not _options[i].disabled:
		_set_choice(_choices[_hits[pos]])

func _set_choice(value: Variant) -> void:
	_dismiss()
	set_field(_key,value,_index)

func _amount() -> int:
	var digits := _number.text
	if digits.is_empty() or digits.length() > 5 or not digits.is_valid_int() or not digits[0].is_valid_int():
		return -1
	return int(digits)

func _validate_number() -> void:
	_confirm.disabled = not _valid("min",_amount(),_index)
	_number.add_theme_color_override("font_color",BAD if _confirm.disabled else LIGHT)

func _adjust(delta: int) -> void:
	_number.text = str(clampi(maxi(0,_amount())+delta,0,99999))
	_validate_number()

func _submit_number() -> void:
	_validate_number()
	if not _confirm.disabled:
		_set_choice(_amount())

func _icon(key: String, value: Variant) -> Texture2D:
	if key == "item" and value != "" and ItemDB.item(value) != null:
		return RealmArt.item_icon(ItemDB.item(value))
	if key == "skill" and value != "" and SkillDB.skill(value) != null:
		return UiKit.icon(SkillDB.skill(value).icon)
	return null

func _label(key: String, value: Variant) -> String:
	match key:
		"item":
			return I18n.t("Any equipment") if value == "" else I18n.t(ItemDB.item(value).display_name)
		"slot":
			return I18n.t("Any slot") if value == "" else I18n.t(ItemDB.slot_name(value))
		"rarity":
			return I18n.t("All rarities") if value == "" else I18n.t(ItemDB.rarity_name(value))
		"quality":
			return I18n.t("Any quality") if value == 0 else "≥ %d%%" % value
		"holes":
			return I18n.t("Any socket count") if value == 0 else "≥ %d" % value
		"skill":
			return I18n.t("Any skill") if value == "" else I18n.t(SkillDB.skill(value).display_name)
		"rank":
			return I18n.t("Any link") if value == 0 else I18n.f("Bonus ≥ +%d",[value])
		"stat":
			return I18n.t("Add affix") if value == "" else GearWish.stat_title(value,_job)
		"min":
			return I18n.t("No minimum") if value == 0 else "≥ "+I18n.num(value)
		"tier":
			return I18n.t("Any tier") if value == 0 else "≥ T%d" % value
	return ""

func _heading(key: String) -> String:
	match key:
		"item": return I18n.t("Exact equipment")
		"slot": return I18n.t("Equipment slot")
		"rarity": return I18n.t("Gear rarity")
		"quality": return I18n.t("Minimum base quality")
		"holes": return I18n.t("Minimum sockets")
		"skill": return I18n.t("Linked skill")
		"rank": return I18n.t("Bonus skill levels")
		"stat": return I18n.t("Affix type")
		"min": return I18n.t("Minimum roll")
		"tier": return I18n.t("Minimum tier")
		"perfect": return I18n.t("Perfect only")
	return ""

func _hint() -> String:
	match _key:
		"item": return I18n.t("Available to this class. Separate keywords with spaces.")
		"slot": return I18n.t("Choose a slot. Other conditions still apply.")
		"rarity": return I18n.t("Select one rarity or remove the rarity limit.")
		"quality": return I18n.t("Stock quality must reach the selected percentage.")
		"holes": return I18n.t("Counts opened sockets, including sealed ones.")
		"skill": return I18n.t("Matches techniques, altered skills and skill affixes for this class.")
		"rank": return I18n.t("Any link includes skill changes. A level requirement needs bonus ranks.")
		"stat": return I18n.t("Repeated stats are disabled. These are rolled affixes only.")
		"min": return I18n.t("Enter a whole number from 0 to 99999. Zero removes the minimum.")
		"tier": return I18n.t("T3 excludes blue equipment. Blue rolls stop at T2.")
	return ""

func _draw_form() -> void:
	if _row.is_empty():
		return
	BattleTrim.text(_form,Rect2(1,0,263,22),I18n.t("Search name"),15,MUTED,HORIZONTAL_ALIGNMENT_LEFT)
	for i in BASE.size():
		var rect: Rect2 = BASE_RECTS[i]
		BattleTrim.text(_form,Rect2(rect.position.x+1,rect.position.y-25,rect.size.x-2,22),_heading(BASE[i]),15,MUTED,HORIZONTAL_ALIGNMENT_LEFT)
	_form.draw_line(Vector2(0,218),Vector2(730,218),EDGE)
	UiKit.draw_compass(_form,Vector2(11,244),8,GOLD)
	BattleTrim.text(_form,Rect2(30,231,166,25),I18n.f("Affixes · %d/3",[_row.lines.size()]),18,LIGHT,HORIZONTAL_ALIGNMENT_LEFT)
	BattleTrim.text(_form,Rect2(208,231,360,25),I18n.t("The same item must meet every condition."),14,MUTED,HORIZONTAL_ALIGNMENT_RIGHT)
	if _row.lines.is_empty():
		var rim := BattleTrim.bevel(Rect2(1,279,728,173),10)
		_form.draw_colored_polygon(rim,Color("282435"))
		BattleTrim.line(_form,rim,Color(EDGE,0.75))
		UiKit.draw_compass(_form,Vector2(365,325),16,GOLD)
		BattleTrim.text(_form,Rect2(27,353,676,26),I18n.t("Add up to three different rolled affixes."),17,TEXT)
		BattleTrim.text(_form,Rect2(27,384,676,23),I18n.t("Filters stay active when an exact item is chosen."),14,MUTED)
		return
	for i in DETAIL.size():
		BattleTrim.text(_form,Rect2(COLUMNS[i][0]+1,271,COLUMNS[i][1]-2,24),_heading(DETAIL[i]),14,MUTED,HORIZONTAL_ALIGNMENT_CENTER if i > 0 else HORIZONTAL_ALIGNMENT_LEFT)

func _current() -> Variant:
	if _key in DETAIL:
		return _row.lines[_index][_key] if _index >= 0 and _index < _row.lines.size() else null
	return _row.get(_key)

func _draw_box() -> void:
	if not _dialog.visible or _row.is_empty():
		return
	WardrobeTrim._draw_frame(_box,0)
	UiKit.draw_compass(_box,Vector2(28,26),10,GOLD)
	BattleTrim.text(_box,Rect2(52,11,523,30),_heading(_key),20,LIGHT,HORIZONTAL_ALIGNMENT_LEFT)
	if _search.visible:
		BattleTrim.text(_box,Rect2(431,65,106,26),I18n.f("Results · %d",[_hits.size()]),14,MUTED)
	else:
		var tag := _label("stat",_row.lines[_index].stat) if _key == "min" else _label(_key,_current())
		BattleTrim.text(_box,Rect2(26,65,493,26),tag,17,LIGHT,HORIZONTAL_ALIGNMENT_LEFT)
	if _prev.visible:
		BattleTrim.text(_box,Rect2(314,370,92,31),"%d / %d" % [_page+1,_pages()],16,TEXT)
	if _hits.is_empty() and _key != "min":
		BattleTrim.text(_box,Rect2(26,214,668,29),I18n.t("No matches. Try fewer keywords."),17,MUTED)
	_box.draw_line(Vector2(19,413),Vector2(699,413),EDGE)
	BattleTrim.text(_box,Rect2(24,420,672,23),_hint(),14,MUTED)

func _draw_choice(b: Button, i: int) -> void:
	var pos := _page*PAGE+i
	if not _dialog.visible or pos >= _hits.size():
		return
	var value: Variant = _choices[_hits[pos]]
	var selected: bool = _current() == value
	var rim := BattleTrim.bevel(Rect2(Vector2.ONE,b.size-Vector2(2,2)),6)
	b.draw_colored_polygon(rim,Color("55392b") if selected else Color("282435"))
	BattleTrim.line(b,rim,LIGHT if b.is_hovered() and not b.disabled else (GOLD if selected else EDGE))
	var icon := _icon(_key,value)
	var title := _label(_key,value)
	var tone := LIGHT if selected else TEXT
	if _key == "rarity":
		tone = ItemDB.rarity_color(value)
	if icon != null:
		b.draw_texture_rect(icon,Rect2(8,8,40,40),false)
	if _key == "item":
		var def := ItemDB.item(value)
		var detail := "Lv.%d  ·  %s" % [def.level,I18n.t(ItemDB.slot_name(def.slot))]
		BattleTrim.text(b,Rect2(55,6,157,22),title,15,ItemDB.rarity_color(def.rarity),HORIZONTAL_ALIGNMENT_LEFT)
		BattleTrim.text(b,Rect2(55,28,157,21),detail,13,MUTED,HORIZONTAL_ALIGNMENT_LEFT)
	elif b.disabled:
		BattleTrim.text(b,Rect2(10,6,200,23),title,15,MUTED)
		BattleTrim.text(b,Rect2(10,29,200,19),I18n.t("Already selected"),13,BAD)
	else:
		var x := 54 if icon != null else 8
		BattleTrim.text(b,Rect2(x,10,212-x,36),title,16,tone,HORIZONTAL_ALIGNMENT_LEFT if icon != null else HORIZONTAL_ALIGNMENT_CENTER)
