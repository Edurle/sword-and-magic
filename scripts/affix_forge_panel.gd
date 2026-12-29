class_name AffixForgePanel
extends ColorRect
## 铁匠铺的定向加工。蓝装按位置换词、扩行或分步精炼；紫装先查看秘纹匣，再主动选择提炼。
## 候选、费用和结果均按实例请求报价。确认期间锁住选择，每次提交前复核装备、秘纹与方案保护。
signal closed

const CARD := Vector2(1116,644)
const PAGE := 4
const LIGHT := WardrobeTrim.LIGHT
const GOLD := WardrobeTrim.GOLD
const TEXT := WardrobeTrim.TEXT
const MUTED := WardrobeTrim.MUTED
const EDGE := WardrobeTrim.EDGE
const GOOD := Color("99e6c3")
const BAD := Color("ffa68d")
const BLUE := Color("91cdfd")
const PURPLE := Color("d9adff")
var protected_piece := false
var _inv: Inventory
var _ref: Inventory.Ref
var _piece: ItemStack
var _job := ""
var _action := ""
var _index := 0
var _page := 0
var _steps := 1
var _choice := ""
var _stamp := -1
var _ids: Array[String] = []
var _plan := {}
var _locked := {}
var _receipt := {}
var _reason := ""
var _notice := ""
var _busy := false
var _card := Control.new()
var _tabs: Array[Button] = []
var _lines: Array[Button] = []
var _choices: Array[Button] = []
var _prev: Button
var _next: Button
var _less: Button
var _more: Button
var _max_step: Button
var _apply: Button
var _back: Button

func _init() -> void:
	hide()
	color = Color("0e0d19",0.78)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _button(rect: Rect2, callback: Callable, row := false) -> Button:
	var b := UiKit.button("")
	if row:
		for state: String in ["normal","hover","pressed","disabled"]:
			b.add_theme_stylebox_override(state,BattleTrim.empty_panel())
	else:
		WardrobeTrim.button(b)
	b.position = rect.position
	b.size = rect.size
	b.pressed.connect(callback)
	_card.add_child(b)
	return b

func _ready() -> void:
	add_child(_card)
	_card.size = CARD
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	_card.draw.connect(_draw_card)
	for i in 2:
		var tab := _button(Rect2(655+i*220,11,211,31),select_mode.bind(i))
		tab.toggle_mode = true
		_tabs.append(tab)
	for i in 5:
		var row := _button(Rect2(30,186+i*56,481,49),select_line.bind(i),true)
		row.draw.connect(_draw_line_row.bind(row,i))
		_lines.append(row)
	for i in PAGE:
		var pick := _button(Rect2(560,113+i*67,526,60),select_choice.bind(i),true)
		pick.draw.connect(_draw_choice.bind(pick,i))
		_choices.append(pick)
	_prev = _button(Rect2(943,67,40,32),page.bind(-1))
	_next = _button(Rect2(1046,67,40,32),page.bind(1))
	_less = _button(Rect2(627,298,46,39),adjust.bind(-1))
	_more = _button(Rect2(811,298,46,39),adjust.bind(1))
	_max_step = _button(Rect2(876,298,145,39),adjust.bind(0))
	_back = _button(Rect2(748,572,130,42),cancel)
	_apply = _button(Rect2(890,572,196,42),apply)
	_prev.text = "‹"
	_next.text = "›"
	_less.text = "−"
	_more.text = "+"

func open(inv: Inventory, ref: Inventory.Ref, job: String, protected := false) -> void:
	var piece := inv.stack_at(ref)
	if not AffixForge.eligible(piece):
		close()
		return
	_inv = inv
	_ref = ref
	_piece = piece
	_job = job
	protected_piece = protected
	_index = 0
	for i in piece.affixes.size():
		if not piece.affixes[i].get("locked",false):
			_index = i
			break
	_locked = {}
	_receipt = {}
	show()
	select_mode(0 if _blue() else 1)

func close() -> void:
	if not visible:
		return
	hide()
	_piece = null
	_inv = null
	_ref = null
	_plan = {}
	_locked = {}
	_receipt = {}
	closed.emit()

func cancel() -> void:
	if _locked.is_empty():
		close()
	else:
		_locked = {}
		sync()

func _blue() -> bool:
	return _piece.def.rarity == "uncommon"

func _editing() -> bool:
	return visible and not _busy and _locked.is_empty() and _receipt.is_empty()

func select_mode(mode: int) -> void:
	if not _editing() or mode not in [0,1]:
		return
	_action = ["weave","temper"][mode] if _blue() else ["extract","infuse"][mode]
	if _action == "extract":
		for i in _piece.affixes.size():
			if GearDB.mechanic(GearDB.affix_entry(_piece.affixes[i].id).stat):
				_index = i
				break
	select_line(mini(_index,_piece.affixes.size()-1))

func select_line(index: int) -> void:
	if not _editing() or index < 0 or index >= _slots():
		return
	_index = index
	_notice = ""
	_steps = 1
	_choice = ""
	_stamp = -1
	_page = 0
	if _action == "infuse" and not _inv.etchings.is_empty():
		_stamp = 0
		for i in _inv.etchings.size():
			if _problem(i).is_empty():
				_stamp = i
				break
		_page = floori(float(_stamp)/PAGE)
	sync()

func _slots() -> int:
	var n := _piece.affixes.size()
	return n+1 if _action == "weave" and AffixForge._index(_piece,n,true) else n

func _count() -> int:
	return _inv.etchings.size() if _action == "infuse" else _ids.size()

func select_choice(index: int) -> void:
	var pos := _page*PAGE + index
	if not _editing() or index < 0 or index >= PAGE or pos >= _count():
		return
	if _action == "weave":
		_choice = _ids[pos]
	elif _action == "infuse":
		_stamp = pos
	_notice = ""
	sync()

func page(delta: int) -> void:
	if _editing() and _page+delta >= 0 and (_page+delta)*PAGE < _count():
		_page += delta
		select_choice(0)

func _limit() -> int:
	var line := _piece.affixes[_index]
	return GearDB.roll_range(GearDB.affix_entry(line.id),_piece.def).y - int(line.value)

func adjust(delta: int) -> void:
	if _editing() and _action == "temper" and _limit() > 0:
		_steps = _limit() if delta == 0 else clampi(_steps+delta,1,_limit())
		_notice = ""
		sync()

func _problem(stamp: int) -> String:
	if _action == "extract" and protected_piece:
		return "Remove this item from all battle setups before extraction."
	if _action == "infuse" and _inv.etchings.is_empty():
		return "Extract a special affix from a spare purple item first."
	return AffixForge.blocker(_inv,_ref,_piece,_action,_index,_choice,stamp,_steps)

func _quote() -> Dictionary:
	if _action == "extract" and protected_piece:
		return {}
	return AffixForge.quote(_inv,_ref,_piece,_action,_index,_choice,_stamp,_steps)

func apply() -> void:
	if not visible or _busy or _apply.disabled:
		return
	if not _receipt.is_empty():
		if _action == "extract":
			close()
			return
		_receipt = {}
		select_line(_index)
		return
	var review := _locked.is_empty()
	var plan := _plan if review else _locked
	if plan.is_empty() or plan != _quote() or not _inv.can_afford(plan.cost):
		_stale()
		return
	if review:
		_notice = ""
		_locked = plan.duplicate(true)
		sync()
		return
	_busy = true
	var ok := AffixForge.commit(_inv,_ref,_piece,plan)
	_busy = false
	if not visible:
		return
	if not ok:
		_stale()
		return
	_receipt = plan
	_locked = {}
	_notice = ""
	sync()

func _stale() -> void:
	_locked = {}
	_notice = I18n.t("The item or cost changed. Review the new preview.")
	sync()

func sync() -> void:
	if not visible or _busy:
		return
	var done := not _receipt.is_empty()
	if not (done and _action == "extract") and (_inv.stack_at(_ref) != _piece or not AffixForge.eligible(_piece)):
		close()
		return
	if not done:
		_index = mini(_index,_slots()-1)
		_ids.clear()
		if _action == "weave":
			_ids = AffixForge.options(_piece,_index)
			if not _choice in _ids:
				_choice = _ids[0] if not _ids.is_empty() else ""
			_page = maxi(0,floori(float(_ids.find(_choice))/PAGE))
		if _action == "infuse":
			_stamp = mini(maxi(0,_stamp),_inv.etchings.size()-1)
			_page = maxi(0,floori(float(_stamp)/PAGE))
		if _action == "temper":
			_steps = mini(_steps,maxi(1,_limit()))
		_reason = _problem(_stamp)
		_plan = _quote() if _reason.is_empty() else {}
		if not _locked.is_empty() and (_plan != _locked or not _inv.can_afford(_locked.cost)):
			_locked = {}
			_notice = I18n.t("The item or cost changed. Review the new preview.")
	var confirm := not _locked.is_empty()
	var fixed := done or confirm
	var vault := I18n.f("Transfer  ·  %d",[_inv.etchings.size()])
	_tabs[0].text = I18n.t("Weave") if _blue() else I18n.t("Extract etching")
	_tabs[1].text = I18n.t("Refine") if _blue() else vault
	for i in 2:
		_tabs[i].set_pressed_no_signal(i == (0 if _action in ["weave","extract"] else 1))
		_tabs[i].disabled = fixed
	for i in _lines.size():
		_lines[i].visible = i < _slots()
		_lines[i].disabled = fixed
		_lines[i].queue_redraw()
	for i in PAGE:
		_choices[i].visible = not done and _page*PAGE+i < _count()
		_choices[i].disabled = fixed
		_choices[i].queue_redraw()
	_prev.visible = not done and _count() > PAGE
	_next.visible = _prev.visible
	_prev.disabled = fixed or _page == 0
	_next.disabled = fixed or (_page+1)*PAGE >= _count()
	_max_step.text = I18n.t("Max step")
	for b: Button in [_less,_more,_max_step]:
		b.visible = _action == "temper" and not done
		b.disabled = fixed or not b.visible or (_steps <= 1 if b == _less else _steps >= _limit())
	_back.text = I18n.t("Cancel") if confirm else I18n.t("Back")
	_apply.disabled = not done and (_plan.is_empty() or not _inv.can_afford(_plan.cost))
	_apply.text = _label(done,confirm)
	# 销毁与上一步不在同一位置，连续双击不能吃掉原件。
	var destroy := confirm and _action == "extract"
	_apply.position = Vector2(725,307) if destroy else Vector2(890,572)
	_apply.add_theme_color_override("font_color",BAD if destroy else LIGHT)
	_card.queue_redraw()

func _label(done: bool, confirm: bool) -> String:
	if done:
		return I18n.t("Back to forge") if _action == "extract" else I18n.t("Continue working")
	if confirm:
		return I18n.t("Destroy and extract") if _action == "extract" else I18n.t("Confirm payment")
	match _action:
		"extract": return I18n.t("Review extraction")
		"infuse": return I18n.t("Review transfer")
		"temper": return I18n.t("Review refinement")
	return I18n.t("Review new affix") if _index == _piece.affixes.size() else I18n.t("Review weave")

func _box(c: Control, rect: Rect2, fill: Color, edge := EDGE) -> void:
	var outline := BattleTrim.bevel(rect,7)
	c.draw_colored_polygon(outline,fill)
	BattleTrim.line(c,outline,edge)

func _line(x: float, y: float, width: float, value: String, color: Color = TEXT, px := 16, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	BattleTrim.text(_card,Rect2(x,y,width,24),value,px,color,align)

func _accent() -> Color:
	return BLUE if _blue() else PURPLE

func _tier(line: Dictionary, def: ItemDef) -> String:
	var e := GearDB.affix_entry(line.id)
	return "T%d" % GearDB.affix_tier(e,def,line.value)

func _range_text(line: Dictionary) -> String:
	var e := GearDB.affix_entry(line.id)
	var span := GearDB.roll_range(e,_piece.def)
	return "%s – %s" % [I18n.num(span.x),I18n.num(span.y)]

func _row(b: Button, active: bool) -> void:
	var lit := b.is_hovered() and not b.disabled
	var fill := Color("252333") if not lit else Color("373042")
	var edge := Color("554756") if not lit else LIGHT
	_box(b,Rect2(Vector2.ONE,b.size-Vector2(2,2)),fill.lerp(_accent(),0.14) if active else fill,_accent() if active else edge)
	if active:
		UiKit.draw_compass(b,Vector2(8,b.size.y/2),6,_accent())

func _draw_line_row(b: Button, i: int) -> void:
	if _piece == null or i >= _slots():
		return
	_row(b,i == _index)
	if i == _piece.affixes.size():
		BattleTrim.text(b,Rect2(0,0,b.size.x,49),I18n.f("+  Add affix %d",[i+1]),16,GOOD)
		return
	var line := _piece.affixes[i]
	var text := GearDB.affix_line_text(line,_job)
	var locked: bool = line.get("locked",false)
	BattleTrim.text(b,Rect2(16,0,46,49),_tier(line,_piece.def),16,_accent())
	BattleTrim.text(b,Rect2(68,0,361 if locked or not _blue() else 290,49),text,16,MUTED if locked else TEXT,HORIZONTAL_ALIGNMENT_LEFT)
	if locked:
		UiKit.draw_lock(b,Vector2(451,30),GOLD,1.2)
	elif _blue():
		BattleTrim.text(b,Rect2(356,0,108,49),_range_text(line),14,MUTED,HORIZONTAL_ALIGNMENT_RIGHT)
	elif GearDB.mechanic(GearDB.affix_entry(line.id).stat):
		UiKit.draw_compass(b,Vector2(452,24),10,PURPLE)

func _draw_choice(b: Button, i: int) -> void:
	var pos := _page*PAGE+i
	if _piece == null or pos >= _count():
		return
	var blue := _blue()
	_row(b,_ids[pos] == _choice if blue else pos == _stamp)
	var line: Dictionary
	var subtitle: String
	var reason := ""
	var def := _piece.def
	if blue:
		var entry := GearDB.affix_entry(_ids[pos])
		line = {"id":_ids[pos],"value":GearDB.roll_range(entry,def).x}
		subtitle = I18n.f("Blue range  ·  %s",[_range_text(line)])
	else:
		line = _inv.etchings[pos]
		def = ItemDB.item(line.item)
		reason = _problem(pos)
		subtitle = I18n.t(def.display_name)
	var tier := _tier(line,def)
	BattleTrim.text(b,Rect2(17,0,46,60),tier,17,_accent() if reason.is_empty() else MUTED)
	BattleTrim.text(b,Rect2(68,6,437,24),GearDB.affix_line_text(line,_job),16,TEXT,HORIZONTAL_ALIGNMENT_LEFT)
	BattleTrim.text(b,Rect2(68,30,198,22),subtitle,13,MUTED,HORIZONTAL_ALIGNMENT_LEFT)
	var flag := I18n.t("Compatible") if reason.is_empty() else I18n.t(reason)
	if blue:
		flag = GearDB.affix_side(GearDB.affix_entry(line.id))
	BattleTrim.text(b,Rect2(269,30,239,22),flag,13,GOOD if reason.is_empty() else BAD,HORIZONTAL_ALIGNMENT_RIGHT)

func _draw_card() -> void:
	if _piece == null:
		return
	WardrobeTrim._draw_frame(_card,0)
	var tint := _accent()
	var done := not _receipt.is_empty()
	var blue := _blue()
	UiKit.draw_compass(_card,Vector2(35,26),11,tint)
	_line(60,14,410,I18n.t("Blue affix workshop") if blue else I18n.t("Purple etching workshop"),LIGHT,20)
	_card.draw_line(Vector2(535,66),Vector2(535,465),EDGE)
	UiKit.draw_compass(_card,Vector2(535,74),6,GOLD)
	_box(_card,Rect2(30,67,481,76),Color("272333"))
	var tex := RealmArt.item_icon(_piece.def)
	if tex != null:
		_card.draw_texture_rect(tex,Rect2(43,75,60,60),false)
	_line(118,77,373,_piece.prefix()+GearDB.rolled_name(_piece),tint,19)
	var slot := I18n.t(ItemDB.slot_name(_piece.def.slot))
	_line(118,106,374,I18n.f("Lv.%d   ·   %s   ·   %s",[_piece.def.level,slot,I18n.f("Base quality %d%%",[_piece.quality])]),MUTED,14)
	var n := _piece.affixes.size()
	var cap := GearDB.line_range(_piece.def).y
	var caption := I18n.t("Consumed item") if done and _action == "extract" else I18n.t("Item affixes")
	_line(31,153,268,caption,GOLD)
	_line(306,153,201,"%d / %d" % [n,cap],MUTED,15,HORIZONTAL_ALIGNMENT_RIGHT)
	if not blue:
		_draw_tip()
	if done:
		_draw_receipt()
	elif _action == "temper":
		_draw_refinement()
	elif _action == "extract":
		_draw_extraction()
	else:
		_draw_candidates()
	if not done:
		_draw_preview()
	_draw_footer(done)

func _draw_candidates() -> void:
	var blue := _blue()
	var title := I18n.t("Choose a new affix") if blue else I18n.f("Etching case  ·  %d",[_count()])
	_line(561,71,374,title,GOLD,18)
	if _count() > PAGE:
		_line(986,71,57,"%d / %d" % [_page+1,ceili(float(_count())/PAGE)],TEXT,15,HORIZONTAL_ALIGNMENT_CENTER)
	if _count() == 0:
		_box(_card,Rect2(560,113,526,256),Color("191823"))
		UiKit.draw_compass(_card,Vector2(823,190),27,Color(_accent(),0.75))
		var help := I18n.t("Choose another affix on the left.") if blue else I18n.t("Your etching case is empty.")
		_line(575,243,496,help,MUTED,18,HORIZONTAL_ALIGNMENT_CENTER)


func _draw_refinement() -> void:
	_line(561,71,510,I18n.t("Refine one affix"),GOLD,18)
	_box(_card,Rect2(560,113,526,256),Color("191823"))
	var line := _piece.affixes[_index]
	var entry := GearDB.affix_entry(line.id)
	var span := GearDB.roll_range(entry,_piece.def)
	_line(583,138,480,GearDB.affix_line_text(line,_job),LIGHT,22,HORIZONTAL_ALIGNMENT_CENTER)
	_line(583,180,480,I18n.f("Blue range  ·  %s",[_range_text(line)]),MUTED,15,HORIZONTAL_ALIGNMENT_CENTER)
	var width := float(maxi(1,span.y-span.x))
	var value := int(line.value)
	var target := value if _plan.is_empty() else int(_plan.line.value)
	_card.draw_rect(Rect2(604,225,438,10),Color("423c4b"))
	_card.draw_rect(Rect2(604,225,438*(target-span.x)/width,10),GOOD)
	_card.draw_rect(Rect2(604,225,438*(value-span.x)/width,10),BLUE)
	for i in span.y-span.x+1:
		_card.draw_line(Vector2(604+438*i/width,223),Vector2(604+438*i/width,237),Color("191823"),1.5)
	_line(583,248,480,I18n.t("Each step adds 1. Other affixes stay unchanged."),TEXT,15,HORIZONTAL_ALIGNMENT_CENTER)
	_line(678,305,128,"+ %d" % (target-value),GOOD,20,HORIZONTAL_ALIGNMENT_CENTER)

func _draw_extraction() -> void:
	_line(561,71,510,I18n.t("Extract one etching"),GOLD,18)
	_box(_card,Rect2(560,113,526,256),Color("322129"),Color("ae6859"))
	UiKit.draw_compass(_card,Vector2(823,160),19,BAD)
	_line(577,198,492,I18n.t("This destroys the entire item."),BAD,21,HORIZONTAL_ALIGNMENT_CENTER)
	_line(577,244,492,I18n.t("Only the selected special affix and its value survive."),TEXT,15,HORIZONTAL_ALIGNMENT_CENTER)
	_line(577,274,492,I18n.t("All other affixes are lost. This cannot be undone."),TEXT,15,HORIZONTAL_ALIGNMENT_CENTER)
	if _locked.is_empty():
		_line(577,316,492,I18n.f("Etching case  ·  %d",[_inv.etchings.size()]),PURPLE,16,HORIZONTAL_ALIGNMENT_CENTER)

func _draw_tip() -> void:
	var line: Dictionary = _piece.affixes[_index]
	if _action == "infuse" and _stamp >= 0 and _receipt.is_empty():
		line = _inv.etchings[_stamp]
	var entry := GearDB.affix_entry(line.id)
	var stat: String = entry.stat
	var advice := I18n.t("Only special affixes can be extracted.")
	if stat in PactAffixes.KEYS:
		advice = PactText.detail(stat)
	elif stat in SurgeRules.KEYS:
		advice = SurgeText.detail(stat)
	elif ArtAffixes.special(stat):
		advice = ArtText.hint(stat)
	_box(_card,Rect2(30,369,481,89),Color("191823"))
	_line(46,376,450,GearDB.affix_line_text(line,_job),PURPLE,15)
	_line(46,400,450,advice,TEXT,14)
	var names := PackedStringArray()
	for slot: String in entry.slots:
		names.append(I18n.t(ItemDB.slot_name(slot)))
	_line(46,425,450,"  ·  ".join(names),MUTED,13)

func _draw_preview() -> void:
	var confirm := not _locked.is_empty()
	var fill := Color("27212a") if _plan.is_empty() else Color("1d2a2b")
	_box(_card,Rect2(560,386,526,72),Color("372d27") if confirm else fill,GOLD if confirm else EDGE)
	if _plan.is_empty():
		_line(576,409,494,I18n.t(_reason) if not _reason.is_empty() else "—",BAD,16,HORIZONTAL_ALIGNMENT_CENTER)
		return
	var tag := I18n.t("Result")
	if _action == "extract":
		tag = I18n.t("Etching to keep")
	elif _action == "weave" and _index == _piece.affixes.size():
		tag = I18n.t("New affix")
	elif _action != "temper":
		tag = I18n.f("Replaces  ·  %s",[GearDB.affix_line_text(_piece.affixes[_index],_job)])
	_line(578,393,487,tag,MUTED,14)
	_line(578,422,487,_tier(_plan.line,_piece.def)+"   "+GearDB.affix_line_text(_plan.line,_job),LIGHT if confirm else GOOD,18)

func _draw_receipt() -> void:
	_line(561,71,500,I18n.t("Work complete"),GOOD,19)
	_box(_card,Rect2(560,113,526,345),Color("1d292c"))
	UiKit.draw_compass(_card,Vector2(823,188),33,GOOD)
	var label := I18n.t("Etching stored") if _action == "extract" else I18n.t("Affix applied")
	_line(580,250,486,label,GOOD,18,HORIZONTAL_ALIGNMENT_CENTER)
	_line(580,297,486,GearDB.affix_line_text(_receipt.line,_job),LIGHT,21,HORIZONTAL_ALIGNMENT_CENTER)
	var subtitle := I18n.f("Balance  ·  %s G",[I18n.num(_inv.gold)]) if _blue() else I18n.f("Etching case  ·  %d",[_inv.etchings.size()])
	_line(580,377,486,subtitle,MUTED,16,HORIZONTAL_ALIGNMENT_CENTER)

func _draw_footer(done: bool) -> void:
	_card.draw_line(Vector2(30,477),Vector2(1086,477),EDGE)
	var plan := _receipt if done else _plan
	_line(31,502,231,I18n.t("Paid") if done else I18n.t("Workshop cost"),GOLD,16)
	if not plan.is_empty():
		var cost: Dictionary = plan.cost
		_cost(273,173,"G",_inv.gold,cost.gold,done)
		var x := 454
		for id: String in cost.materials:
			_cost(x,206,I18n.t(ItemDB.item(id).display_name),_inv.count_of(id),cost.materials[id],done)
			x += 211
	else:
		_line(275,502,555,"—",MUTED)
	_card.draw_line(Vector2(30,550),Vector2(1086,550),EDGE)
	var warning := not _locked.is_empty() and _action == "extract"
	var shortfall := not done and not plan.is_empty() and not _inv.can_afford(plan.cost)
	var msg := _message(done,shortfall)
	_line(32,580,698,msg,BAD if warning or shortfall else (GOOD if done else TEXT),16)

func _cost(x: int, width: int, title: String, have: int, need: int, done: bool) -> void:
	var values := I18n.num(need) if done else "%s / %s" % [I18n.num(have),I18n.num(need)]
	_line(x,502,width,title+"   "+values,TEXT if done or have >= need else BAD,16)

func _message(done: bool, shortfall: bool) -> String:
	if done:
		return I18n.t("Etching stored") if _action == "extract" else I18n.t("Work complete")
	if not _notice.is_empty():
		return _notice
	if shortfall:
		return I18n.t("Not enough gold or materials.")
	if not _locked.is_empty():
		if _action == "extract":
			return I18n.f("Permanently destroy %s?",[GearDB.rolled_name(_piece)])
		return I18n.t("Check the result and cost. Esc cancels without payment.")
	match _action:
		"extract": return I18n.t("Select a marked affix. The original item will be destroyed.")
		"infuse": return I18n.t("Pick a line and an etching. Transfer spends one copy and keeps its value.")
		"temper": return I18n.t("Select a line and adjust the number of steps. The blue limit still applies.")
	return I18n.t("Replace one line or add a new one. Each new affix starts at its minimum.")
