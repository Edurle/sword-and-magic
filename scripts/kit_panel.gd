class_name KitPanel
extends Control
## 两次确认只用于覆盖与删除。重命名和空格保存共用输入框，选择时不修改人物。
const PAGE := 10
const GOLD := RunePanel.GOLD
const IVORY := RunePanel.IVORY
const GREEN := RunePanel.GREEN
const FAINT := RunePanel.FAINT
const INK := RunePanel.INK
const LINE := RunePanel.LINE
const ROSE := RunePanel.ROSE

var _host: Game
var _p: Player
var _book: BattleKits
var _room := 0
var _pause_at := 0
var _changed := false
var selected := 0
var _hover := -1
var _tip := ""
var _pending := ""
var _note := ""
var _list := false
var _page := 0
var _rows := []
var _view := {}
var _worn := {}
var _plan := {}
var _active: Array[int] = []
var _edit: LineEdit
var _rename: Button
var _apply: Button
var _write: Button
var _erase: Button
var _back: Button
var _toggle: Button
var _prev: Button
var _next: Button

func _init() -> void:
	hide()
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_back = _button(Rect2(1054,53,161,36),close)
	_edit = LineEdit.new()
	_edit.max_length = BattleKits.NAME_LIMIT
	_edit.position = Vector2(396,124)
	_edit.size = Vector2(330,41)
	_edit.add_theme_font_override("font",UiKit.font())
	_edit.add_theme_font_size_override("font_size",18)
	_edit.add_theme_color_override("font_color",IVORY)
	_edit.add_theme_color_override("font_placeholder_color",FAINT)
	_edit.add_theme_stylebox_override("normal",UiKit.panel_style())
	_edit.text_submitted.connect(_submit)
	_edit.text_changed.connect(_typing)
	add_child(_edit)
	_rename = _button(Rect2(735,124,118,41),_save_name)
	_toggle = _button(Rect2(1000,124,198,41),_compare)
	_prev = _button(Rect2(1045,178,42,32),_turn.bind(-1))
	_next = _button(Rect2(1156,178,42,32),_turn.bind(1))
	_prev.text = "‹"
	_next.text = "›"
	_erase = _button(Rect2(396,596,117,42),_remove)
	_write = _button(Rect2(833,596,155,42),_save)
	_apply = _button(Rect2(998,596,200,42),_use)
	QuestTrim.primary(_apply)
	mouse_exited.connect(_leave)

func _button(r: Rect2, action: Callable) -> Button:
	var b := UiKit.button("")
	WardrobeTrim.button(b)
	b.position = r.position
	b.size = r.size
	b.add_theme_font_size_override("font_size",16)
	b.pressed.connect(action)
	add_child(b)
	return b

func open(game: Game) -> void:
	if not BattleKits.allowed(game) or get_tree().paused:
		return
	_host = game
	_p = game.player
	_book = _p.kits
	_pause_at = Engine.get_physics_frames()
	_room = game.place.room.get_instance_id() if game.place is TrainingGround else 0
	_changed = false
	var start := 0
	for i in BattleKits.COUNT:
		if _book.matches(_p,i):
			start = i
			break
		if _book.entry(start).is_empty() and not _book.entry(i).is_empty():
			start = i
	show()
	get_tree().paused = true
	_pick(start)

func close() -> void:
	if not visible:
		return
	hide()
	get_tree().paused = false
	if _host.place is TrainingGround:
		var hall := _host.place as TrainingGround
		hall.resume_round(_room,Engine.get_physics_frames()-_pause_at)
		if _changed:
			hall.restart()

func _exit_tree() -> void:
	if visible:
		get_tree().paused = false

func _input(event: InputEvent) -> void:
	if not visible or event is InputEventMouse:
		return
	if event.is_action_pressed("ui_cancel"):
		if _edit.has_focus() or _pending:
			_pick(selected)
		else:
			close()
	elif _edit.has_focus():
		return
	elif event.is_action_pressed("toggle_skills"):
		close()
	elif event.is_action_pressed("switch_language"):
		I18n.next_locale()
	get_viewport().set_input_as_handled()

func _pick(index: int) -> void:
	selected = index
	_pending = ""
	_note = ""
	_list = false
	_page = 0
	_edit.release_focus()
	var label: String = _book.entry(index).get("name","")
	_edit.text = label
	_leave()
	sync()

func _submit(_value: String) -> void:
	if _book.entry(selected).is_empty():
		_save()
	else:
		_save_name()

func _typing(value: String) -> void:
	_rename.disabled = BattleKits.clean_name(value) == _book.entry(selected).get("name","")
	_note = ""
	queue_redraw()

func _save_name() -> void:
	if _book.rename(_host,selected,_edit.text):
		_pick(selected)

func _remove() -> void:
	if _pending:
		_pick(selected)
	else:
		_pending = "erase"
		sync()

func _save() -> void:
	if not _book.entry(selected).is_empty():
		_edit.release_focus()
		_pending = "write"
		sync()
	else:
		_record(false)

func _record(overwrite: bool) -> void:
	if _book.record(_host,selected,_edit.text,overwrite):
		_pick(selected)
	else:
		_pending = ""
		_note = "Check skill requirements and available points before saving."
		sync()

func _use() -> void:
	if _pending == "erase":
		if _book.erase(_host,selected):
			_pick(selected)
	elif _pending == "write":
		_record(true)
	elif _book.entry(selected).is_empty():
		_save()
	elif _book.apply(_host,selected):
		_changed = true
		_pick(selected)
	else:
		sync()

func _compare() -> void:
	_edit.release_focus()
	_list = not _list
	_page = 0
	_leave()
	sync()

func _turn(delta: int) -> void:
	_page = clampi(_page+delta,0,maxi(0,ceili(_rows.size()/float(PAGE))-1))
	_pages()
	queue_redraw()

func _pages() -> void:
	_prev.visible = _list and _rows.size() > PAGE
	_next.visible = _prev.visible
	_prev.disabled = _page <= 0
	_next.disabled = (_page+1)*PAGE >= _rows.size()

func sync() -> void:
	if not visible:
		return
	_active.clear()
	for i in BattleKits.COUNT:
		if _book.matches(_p,i):
			_active.append(i)
	var kit := _book.entry(selected)
	var empty := kit.is_empty()
	_plan = _book.preview(_host,selected)
	_view = KitDiff.current(_p) if empty else kit.duplicate(true)
	_worn = _p.inventory.equipped if empty else {}
	if _plan.ok:
		_worn = _plan.gear.equipped
		_view.skills = KitSkills.capture(_plan.skills.target)
	_rows = KitDiff.rows(_p,_view,_worn)
	_list = _list and not _rows.is_empty()
	_pages()
	_edit.placeholder_text = I18n.f("Loadout %02d",[selected+1])
	_edit.editable = _pending.is_empty()
	_back.text = I18n.t("Back to skills")
	_rename.text = I18n.t("Rename")
	_rename.visible = not empty and not _pending
	_rename.disabled = BattleKits.clean_name(_edit.text) == kit.get("name","")
	_toggle.visible = not _rows.is_empty() and not _pending
	_toggle.text = I18n.t("Overview") if _list else I18n.f("Compare  ·  %d",[_rows.size()])
	_erase.visible = not empty
	_erase.text = I18n.t("Delete") if not _pending else I18n.t("Cancel")
	_write.visible = not empty and not _pending
	_write.text = I18n.t("Overwrite")
	_apply.disabled = not _pending and not empty and (not _plan.ok or selected in _active)
	if _pending:
		_apply.text = I18n.t("Confirm deletion" if _pending == "erase" else "Confirm overwrite")
	elif empty:
		_apply.text = I18n.t("Save current")
	elif selected in _active:
		_apply.text = I18n.t("In use")
	else:
		_apply.text = I18n.t("Use loadout")
	queue_redraw()

func cell(index: int) -> Rect2:
	return Rect2(71,157+index*81,268,73)

func _leave() -> void:
	_hover = -1
	_tip = ""
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	if event is InputEventMouseButton and event.pressed:
		if _list and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_turn(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
			accept_event()
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			_edit.release_focus()
			for i in BattleKits.COUNT:
				if cell(i).has_point(event.position):
					_pick(i)
					accept_event()
					return
	_leave()
	for i in BattleKits.COUNT:
		if cell(i).has_point(event.position):
			_hover = i
	if not _list:
		for i in ItemDB.slots().size():
			var slot: String = ItemDB.slots()[i].id
			if _gear_rect(i).has_point(event.position) and _view.gear.has(slot):
				_tip = KitDiff.item(_view.gear[slot],_worn.get(slot))

func _plate(r: Rect2, bg: Color, edge: Color, width := 1.0) -> void:
	var rim := BattleTrim.bevel(r,7)
	draw_colored_polygon(rim,bg)
	BattleTrim.line(self,rim,edge,width)

func _text(x: float, y: float, w: float, value: String, px: int, ink: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	BattleTrim.text(self,Rect2(x,y,w,28),value,px,ink,align)

func _draw() -> void:
	if _view.is_empty():
		return
	draw_rect(Rect2(Vector2.ZERO,size),Color("070511de"))
	_plate(Rect2(35,35,1210,650),Color("171420"),GOLD,1.4)
	_plate(Rect2(40,40,1200,640),Color("181729"),Color("776045"))
	_plate(Rect2(56,104,298,555),INK,LINE)
	_plate(Rect2(370,104,852,555),Color("1d1a2e"),LINE)
	_text(69,56,254,I18n.t("Battle loadouts"),25,GOLD)
	if _room:
		_text(333,56,700,I18n.t("Practice only. Leaving restores your town loadouts and gear."),16,ROSE)
	else:
		_text(333,56,700,I18n.t("Switch freely in town. Gear upgrades and jewel rolls stay with you."),16,FAINT)
	_text(81,116,165,_p.class_title(),19,IVORY)
	_text(245,116,80,"Lv."+str(_p.level),17,GOLD,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in BattleKits.COUNT:
		_slot(i)
	if _list:
		_comparison()
	else:
		_summary()
	draw_line(Vector2(396,535),Vector2(1198,535),LINE)
	_text(396,548,802,_message(),17,ROSE if _pending or _note or (not _plan.ok and _plan.reason != "empty") else GREEN)
	if _room and not _pending:
		_text(526,602,290,I18n.t("Switching restarts the round."),14,FAINT)

func _slot(i: int) -> void:
	var r := cell(i)
	var pos := r.position
	var kit := _book.entry(i)
	var tint := GOLD if i == selected else (IVORY if i == _hover else LINE)
	var fill := Color("382c36") if i == selected else (Color("26263c") if i == _hover else Color("1d1d31"))
	_plate(r,fill,tint,1.7 if i == selected else 1.0)
	_text(pos.x+11,pos.y+22,35,"%02d" % (i+1),21,GOLD if i == selected else FAINT)
	var label := I18n.f("Loadout %02d",[i+1]) if kit.get("name","") == "" else str(kit.name)
	if kit.is_empty():
		_text(pos.x+57,pos.y+22,185,I18n.t("Empty slot"),17,FAINT)
		return
	_text(pos.x+56,pos.y+8,197,label,17,IVORY)
	var sub := I18n.f("%d gear  ·  %d runes",[kit.gear.size(),kit.skills.runes.size()])
	if i in _active:
		sub = I18n.t("In use")
	if _book.temporary(i):
		sub += "   ·   "+I18n.t("Trial")
	_text(pos.x+56,pos.y+36,197,sub,14,GREEN if i in _active else FAINT)

func _comparison() -> void:
	_text(400,179,151,I18n.t("Changes"),16,GOLD)
	_text(564,179,200,I18n.t("Equipped now"),16,FAINT)
	_text(898,179,145,I18n.t("After switch"),16,GREEN)
	if _prev.visible:
		_text(1089,180,65,"%d / %d" % [_page+1,ceili(_rows.size()/float(PAGE))],14,IVORY,HORIZONTAL_ALIGNMENT_CENTER)
	for i in mini(PAGE,_rows.size()-_page*PAGE):
		var row: Array = _rows[_page*PAGE+i]
		var y := 214+i*31
		if i%2 == 0:
			draw_rect(Rect2(394,y,805,31),INK)
		_text(404,y,146,row[0],15,IVORY)
		_text(564,y,289,row[1],14,FAINT)
		_text(859,y,27,"→",16,GOLD)
		_text(898,y,292,row[2],14,GREEN)

func _gear_rect(i: int) -> Rect2:
	return Rect2(396+i*62,214,56,54)

func _summary() -> void:
	var data: Dictionary = _view.skills
	var sky: Dictionary = _view.stars
	_text(397,178,239,I18n.f("Equipment  ·  %d",[_view.gear.size()]),17,GOLD)
	_text(642,178,551,_tip if _tip else I18n.t("Hover over gear for its name."),15,IVORY if _tip else FAINT,HORIZONTAL_ALIGNMENT_RIGHT)
	var slots := ItemDB.slots()
	for i in slots.size():
		var r := _gear_rect(i)
		var key: String = slots[i].id
		var pick: Dictionary = _view.gear.get(key,{})
		var stack: ItemStack = _worn.get(key)
		var ink := LINE if pick.is_empty() else GOLD
		_plate(r,INK,ink)
		if not pick.is_empty():
			var icon := RealmArt.item_icon(ItemDB.item(pick.id))
			if icon != null:
				draw_texture_rect(icon,r.grow(-5),false)
			if stack != null and stack.plus > 0:
				_text(r.position.x+1,241,49,"+"+str(stack.plus),14,GOLD,HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			_text(r.position.x,227,56,"—",14,LINE,HORIZONTAL_ALIGNMENT_CENTER)
		_text(r.position.x,267,56,I18n.t(slots[i].name),13,FAINT,HORIZONTAL_ALIGNMENT_CENTER)
	_text(397,301,282,I18n.t("Skill bar & runes"),17,GOLD)
	_text(693,301,499,I18n.f("%d learned  ·  %d inscribed  ·  %d locked",[data.ranks.size(),data.runes.size(),data.locked.size()]),15,FAINT,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in SkillBook.SLOT_COUNT:
		_skill(i,data.hotbar[i],data)
	_text(397,439,290,I18n.f("Stars  ·  %d lit",[sky.lit.size()]),17,GOLD)
	var chart: StarBook = _plan.stars.chart if _plan.ok else _p.stars
	if _plan.ok or _plan.reason == "empty":
		_text(702,439,490,BondText.summary(chart.bond()) if not chart.bond().is_empty() else BondText.label({}),15,GREEN,HORIZONTAL_ALIGNMENT_RIGHT)
	var tags := PackedStringArray()
	for form: String in sky.bindings:
		tags.append(I18n.t(ConstellationDB.stars[form].name)+" → "+KitDiff.skill(sky.bindings[form]))
	_text(398,468,799,"     /     ".join(tags) if tags.size() else I18n.t("No skill bindings"),15,IVORY)
	tags.clear()
	for id: String in sky.sockets.values():
		tags.append(JewelDB.title(id))
	_text(398,494,799,"     /     ".join(tags) if tags.size() else I18n.t("No socketed jewels"),15,FAINT)

func _skill(i: int, id: String, data: Dictionary) -> void:
	var x := 396+135*i
	var rune: String = data.runes.get(id,"")
	_plate(Rect2(x,339,127,91),INK,RuneDB.tone(rune) if rune else LINE)
	_text(x+9,344,23,SkillDB.slot_key(i),15,GOLD)
	if not id.is_empty():
		var icon := RealmArt.skill_icon(id,SkillDB.skill(id).icon)
		if icon != null:
			draw_texture_rect(icon,Rect2(x+42,344,42,42),false)
		if rune:
			RuneGlyph.paint(self,rune,Vector2(x+106,359),0.5)
		_text(x+4,382,119,KitDiff.skill(id)+"  "+str(data.ranks.get(id,0)),14,IVORY,HORIZONTAL_ALIGNMENT_CENTER)
		_text(x+5,402,117,RuneDB.title(rune) if rune else I18n.t("No rune"),13,RuneDB.tone(rune) if rune else FAINT,HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_text(x+24,368,79,"—",18,FAINT,HORIZONTAL_ALIGNMENT_CENTER)

func _message() -> String:
	if _pending == "erase":
		return I18n.t("Delete this loadout? Your equipment and character will stay as they are.")
	if _pending == "write":
		return I18n.t("Replace this loadout with your current equipment, skills and stars?")
	if _note:
		return I18n.t(_note)
	match _plan.reason:
		"empty": return I18n.t("Your current setup is shown. Save it here with an optional name.")
		"sp": return I18n.t("Not enough SP to learn all skills in this loadout.")
		"points": return I18n.t("Not enough star points for these nodes.")
		"jewel": return I18n.f("Jewel required  ·  %s",[JewelDB.title(_plan.item)])
		"level": return I18n.t("Your level is too low for this loadout.")
		"space": return I18n.t("Free up gear slots in your bag before switching.")
		"missing": return I18n.f("Missing the original %s. Recover it or overwrite this loadout.",[I18n.t(ItemDB.item(_plan.item).display_name)])
		"":
			if selected in _active:
				return I18n.t("Your current setup matches this loadout.")
			return I18n.f("%d changes  ·  Your other loadouts stay unchanged.",[_rows.size()])
	return I18n.t("This loadout cannot be used here.")
