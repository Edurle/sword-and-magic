class_name BaseForgePanel
extends Control
## 白色散件加工页。镶嵌工坊和铁匠铺共用，所有选择只更新试配件。
## 第一次确认锁定费用和目标，第二次才结算。背包变化时重新核对，避免旧报价被误用。
signal go_back
signal finished(found: String)
const GOLD := WardrobeTrim.GOLD
const LIGHT := WardrobeTrim.LIGHT
const TEXT := WardrobeTrim.TEXT
const MUTED := WardrobeTrim.MUTED
const EDGE := WardrobeTrim.EDGE
const GOOD := Color("92e7c7")
const BAD := Color("ffac93")
const MODES := ["polish","expand","reorder"]
var _inv: Inventory
var _ref: Inventory.Ref
var _piece: ItemStack
var _tabs: Dictionary = {}
var _back: Button
var _minus: Button
var _plus: Button
var _more: Button
var _open: Button
var _seal: Button
var _reset: Button
var _apply: Button
var _sockets: Array[Button] = []
var _action := "polish"
var _amount := 1
var _selected := -1
var _order: Array[String] = []
var _original: Array[String] = []
var _locked := {}
var _plan := {}
var _preview: ForgePreview
var _status := ""
var _paid := false
var _busy := false

func _init() -> void:
	hide()

func _button(rect: Rect2, callback: Callable, toggle := false) -> Button:
	var button := UiKit.button("")
	WardrobeTrim.button(button)
	button.position = rect.position
	button.size = rect.size
	button.toggle_mode = toggle
	button.pressed.connect(callback)
	add_child(button)
	return button

func _ready() -> void:
	for i in MODES.size():
		var key: String = MODES[i]
		_tabs[key] = _button(Rect2(217+i*195,10,185,33),select.bind(key),true)
	_back = _button(Rect2(933,10,157,33),cancel)
	_minus = _button(Rect2(121,293,53,41),adjust.bind(-1))
	_plus = _button(Rect2(304,293,53,41),adjust.bind(1))
	_more = _button(Rect2(372,293,104,41),adjust.bind(5))
	_open = _button(Rect2(44,313,244,41),select.bind("expand"),true)
	_seal = _button(Rect2(302,313,244,41),select.bind("seal"),true)
	_reset = _button(Rect2(415,166,137,33),reset_order)
	for i in 5:
		var b := _button(Rect2(0,211,74,74),swap.bind(i))
		for style: String in ["normal","hover","pressed","disabled"]:
			b.add_theme_stylebox_override(style,BattleTrim.empty_panel())
		b.draw.connect(_draw_socket.bind(b,i))
		_sockets.append(b)
	_apply = _button(Rect2(844,568,236,45),apply)
	_apply.add_theme_color_override("font_color",LIGHT)

func open(inv: Inventory, ref: Inventory.Ref, piece: ItemStack) -> void:
	_inv = inv
	_ref = ref
	_piece = piece
	show()
	select("polish" if BaseTraits.quality(piece) < ItemStack.QUALITY_MAX else "expand")

func dismiss() -> void:
	hide()
	_inv = null
	_ref = null
	_piece = null
	_locked.clear()
	_plan.clear()
	_preview = null
	_original.clear()
	_order.clear()

func cancel() -> void:
	if not _locked.is_empty():
		_locked = {}
		sync()
	else:
		go_back.emit()

func select(action: String) -> void:
	if not visible or not _locked.is_empty():
		return
	_action = action
	_amount = 1
	reset_order()

func reset_order() -> void:
	if not visible or not _locked.is_empty():
		return
	_selected = -1
	_order = _piece.sockets.duplicate()
	_original = _order.duplicate()
	_status = ""
	_paid = false
	sync()

func adjust(step: int) -> void:
	if not visible or not _locked.is_empty():
		return
	_amount = clampi(_amount+step,1,maxi(1,_remaining()))
	_status = ""
	_paid = false
	sync()

func _remaining() -> int:
	return mini(5,ItemStack.QUALITY_MAX-BaseTraits.quality(_piece))

func swap(index: int) -> void:
	if _action != "reorder" or not visible or not _locked.is_empty() or index < 0 or index >= _order.size():
		return
	_status = ""
	_paid = false
	if _selected < 0:
		_selected = index
	else:
		var temp := _order[_selected]
		_order[_selected] = _order[index]
		_order[index] = temp
		_selected = -1
	sync()

func _quote() -> Dictionary:
	var holes: Array[String] = []
	if _action == "reorder":
		holes = _order.duplicate()
	return BaseForge.quote(_inv,_ref,_piece,_action,_amount,holes)

func apply() -> void:
	if not visible or _busy or _apply.disabled:
		return
	if _paid:
		if _action == "polish" and _remaining() == 0:
			go_back.emit()
			return
		select(_action)
		return
	if _locked.is_empty():
		if _plan.is_empty() or _plan != _quote() or not _inv.can_afford(_plan.cost):
			sync()
			return
		_locked = _plan.duplicate(true)
		sync()
		return
	var before := _inv.words.duplicate()
	var previous := _locked
	_locked = {}
	_busy = true
	var ok := BaseForge.commit(_inv,_ref,_piece,previous)
	_busy = false
	if not visible:
		return
	if not ok:
		reset_order()
		_status = I18n.t("The item or cost changed. Review the new preview.")
		sync()
		return
	var word := RuneWords.on_piece(_piece)
	var found := word if word != "" and word not in before else ""
	finished.emit(found)
	_paid = true
	_amount = 1
	_original = _piece.sockets.duplicate()
	_order = _original.duplicate()
	_selected = -1
	_status = I18n.t("Work complete")
	if found != "":
		_status = I18n.f("New rune word discovered  ·  %s",[RuneWords.title(found)])
	elif previous.cost.gold > 0:
		_status = I18n.f("Work complete  ·  Spent %s G",[I18n.num(previous.cost.gold)])
	sync()

func sync() -> void:
	if not visible or _busy:
		return
	if _original != _piece.sockets:
		_original = _piece.sockets.duplicate()
		_order = _original.duplicate()
		_selected = -1
	_amount = mini(_amount,maxi(1,_remaining()))
	_plan = {} if _paid else _quote()
	if not _locked.is_empty() and (_locked != _plan or not _inv.can_afford(_locked.cost)):
		_locked = {}
		_status = I18n.t("The item or cost changed. Review the new preview.")
	_preview = ForgePreview.new(_inv,_piece,_plan)
	var confirm := not _locked.is_empty()
	var polish := _action == "polish"
	var reorder := _action == "reorder"
	var holes := not polish and not reorder
	var labels := [I18n.t("Polish"),I18n.t("Socket count"),I18n.t("Reorder")]
	for i in MODES.size():
		var b: Button = _tabs[MODES[i]]
		b.text = labels[i]
		b.disabled = confirm
		b.set_pressed_no_signal(holes if i == 1 else _action == MODES[i])
	_back.text = I18n.t("Cancel") if confirm else I18n.t("Back to workshop")
	_minus.text = "−"
	_plus.text = "+"
	_more.text = I18n.t("Max step")
	for button: Button in [_minus,_plus,_more]:
		button.visible = polish
		button.disabled = confirm or (_amount <= 1 if button == _minus else _amount >= _remaining())
	_open.visible = holes
	_seal.visible = holes
	_open.text = I18n.t("Reopen socket") if _piece.sockets.size() < _piece.max_sockets() else I18n.t("Add socket")
	_open.disabled = confirm or _piece.sockets.size() >= 5
	_open.set_pressed_no_signal(_action == "expand")
	_seal.disabled = confirm or _piece.sockets.size() <= 3
	_seal.text = I18n.t("Seal last socket")
	_seal.set_pressed_no_signal(_action == "seal")
	_reset.visible = reorder
	_reset.disabled = confirm or (_selected < 0 and _order == _piece.sockets)
	_reset.text = I18n.t("Reset")
	for i in _sockets.size():
		var button := _sockets[i]
		button.visible = not polish and i < (_order.size() if reorder else 5)
		button.disabled = not reorder or confirm
		button.position.x = roundf(258 + (i - ((_order.size() if reorder else 5)-1)*0.5)*103)
		button.queue_redraw()
	_apply.disabled = not _paid and (_plan.is_empty() or not _inv.can_afford(_plan.cost) or _selected >= 0)
	_apply.text = I18n.t("Review work")
	if _paid:
		_apply.text = I18n.t("Back to workshop") if polish and _remaining() == 0 else I18n.t("Work again")
	elif confirm:
		_apply.text = I18n.t("Confirm work")
	queue_redraw()

func _box(rect: Rect2, fill: Color, edge: Color = EDGE) -> void:
	var outline := BattleTrim.bevel(rect,9)
	draw_colored_polygon(outline,fill)
	BattleTrim.line(self,outline,edge)

func _line(x: float, y: float, width: float, value: String, color: Color = TEXT, px := 16, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	BattleTrim.text(self,Rect2(x,y,width,26),value,px,color,align)

func _draw() -> void:
	if _piece == null or _preview == null:
		return
	WardrobeTrim._draw_frame(self,0)
	draw_line(Vector2(586,64),Vector2(586,530),EDGE)
	UiKit.draw_compass(self,Vector2(586,68),7,GOLD)
	_line(28,13,176,I18n.t("Base workshop"),LIGHT,19)
	_box(Rect2(30,67,528,82),Color("292432"))
	var tex := RealmArt.item_icon(_piece.def)
	if tex != null:
		draw_texture_rect(tex,Rect2(43,76,64,64),false)
	_line(124,79,405,_piece.prefix()+I18n.t(_piece.def.display_name),LIGHT,19)
	var kind := I18n.t(ItemDB.slot_name(_piece.def.slot))
	var label := I18n.f("Lv.%d   ·   %s   ·   %s",[_piece.def.level,kind,I18n.f("Base quality %d%%",[BaseTraits.quality(_piece)])])
	_line(124,111,405,label,MUTED,14)
	if _action == "polish":
		_draw_polish()
	else:
		_draw_layout()
	_draw_price()
	_draw_result()
	_draw_status()

func _draw_polish() -> void:
	var start := BaseTraits.quality(_piece)
	var end := BaseTraits.quality(_preview.result)
	_line(33,171,250,I18n.t("Quality gain"),GOLD,17)
	var amount := "%d%%   →   %d%%" % [start,end] if start != end else str(start)+"%"
	_line(300,171,250,amount,GOOD if end > start else TEXT,22,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 20:
		var grade := ItemStack.QUALITY_MIN+i+1
		var tint := GOOD if grade > start and grade <= end else (GOLD if grade <= start else Color("484052"))
		draw_rect(Rect2(36+i*26,217,22,15),tint)
	for i in [0,5,10,15,20]:
		_line(12+i*26,234,48,str(ItemStack.QUALITY_MIN+i)+"%",MUTED,13,HORIZONTAL_ALIGNMENT_CENTER)
	var maximum := _remaining() <= 0
	_line(180,300,118,I18n.t("At cap") if maximum else "+%d%%" % _amount,LIGHT,21,HORIZONTAL_ALIGNMENT_CENTER)
	_line(32,354,525,I18n.t("Guaranteed gain. Each point costs more at higher tiers."),MUTED,14,HORIZONTAL_ALIGNMENT_CENTER)

func _draw_layout() -> void:
	var reorder := _action == "reorder"
	_line(33,169,367,I18n.t("Swap two sockets") if reorder else I18n.t("Unlocked sockets"),GOLD,17)
	if not reorder:
		_line(400,169,150,"%d / 5" % _piece.max_sockets(),LIGHT,18,HORIZONTAL_ALIGNMENT_RIGHT)
	draw_line(Vector2(54,248),Vector2(536,248),EDGE,2)
	if reorder:
		for i in _order.size():
			var id := _order[i]
			if id != "":
				_line(_sockets[i].position.x-11,288,96,I18n.t(ItemDB.item(id).display_name),MUTED,13,HORIZONTAL_ALIGNMENT_CENTER)
		_line(32,316,524,I18n.t("Choose another socket to swap.") if _selected >= 0 else I18n.t("Select any two sockets, including empty ones."),LIGHT,16,HORIZONTAL_ALIGNMENT_CENTER)
		_line(32,351,524,I18n.t("Swap as often as you like before confirming."),MUTED,14,HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_line(32,361,524,I18n.t("Sealing and reopening are free. Only an empty end can be sealed."),MUTED,14,HORIZONTAL_ALIGNMENT_CENTER)

func _draw_socket(button: Button, i: int) -> void:
	if not visible or _preview == null or _piece == null:
		return
	var holes := _order if _action == "reorder" else _preview.result.sockets
	var selected := i == _selected or (button.is_hovered() and not button.disabled)
	var tint := LIGHT if selected else EDGE
	var id := holes[i] if i < holes.size() else ""
	if id != "":
		tint = Color(WhiteSockets.materials()[id].color)
	var rect := Rect2(Vector2.ZERO,button.size)
	var edge := BattleTrim.bevel(rect,8)
	button.draw_colored_polygon(edge,WardrobeTrim.SHADE)
	BattleTrim.line(button,edge,tint,2)
	if id != "":
		var tex := RealmArt.item_icon(ItemDB.item(id))
		if tex != null:
			button.draw_texture_rect(tex,rect.grow(-8),false)
	elif i < holes.size():
		BattleTrim.text(button,rect,str(i+1),21,LIGHT if selected else MUTED)
	elif i < _preview.result.max_sockets():
		BattleTrim.text(button,rect,I18n.t("Sealed"),14,MUTED)
	else:
		UiKit.draw_lock(button,rect.get_center(),MUTED,1.5)
	if selected or i >= mini(holes.size(),_piece.sockets.size()) and i < maxi(holes.size(),_piece.sockets.size()):
		BattleTrim.line(button,BattleTrim.bevel(rect.grow(4),8),LIGHT if selected else GOOD,2)

func _draw_price() -> void:
	_box(Rect2(30,398,528,130),Color("191823"))
	_line(47,409,206,I18n.t("Workshop cost"),GOLD)
	if _paid or _plan.is_empty():
		_line(47,451,492,I18n.f("Balance  ·  %s G",[I18n.num(_inv.gold)]) if _paid else "—",GOOD if _paid else MUTED,17,HORIZONTAL_ALIGNMENT_CENTER)
		return
	var cost: Dictionary = _plan.cost
	if cost.gold == 0:
		_line(47,451,492,I18n.t("Free of charge"),GOOD,17,HORIZONTAL_ALIGNMENT_CENTER)
		return
	var price := I18n.f("%s / %s G",[I18n.num(_inv.gold),I18n.num(cost.gold)])
	_line(241,409,297,price,LIGHT if _inv.gold >= cost.gold else BAD,16,HORIZONTAL_ALIGNMENT_RIGHT)
	var x := 45
	for id: String in cost.materials:
		var have := _inv.count_of(id)
		var def := ItemDB.item(id)
		var tex := RealmArt.item_icon(def)
		if tex != null:
			draw_texture_rect(tex,Rect2(x,457,44,44),false)
		_line(x+53,451,102,I18n.t(def.display_name),TEXT,14)
		var need: int = cost.materials[id]
		_line(x+53,477,102,"%s / %s" % [I18n.num(have),I18n.num(need)],GOOD if have >= need else BAD,15)
		x += 169

func _draw_result() -> void:
	_line(614,67,203,I18n.t("Result preview"),GOLD,17)
	_line(837,67,101,I18n.t("Before"),MUTED,15,HORIZONTAL_ALIGNMENT_RIGHT)
	_line(977,67,102,I18n.t("After"),LIGHT,15,HORIZONTAL_ALIGNMENT_RIGHT)
	var y := 106
	for row: Array in _preview.rows:
		var diff: bool = row[1] != row[2]
		if diff:
			draw_rect(Rect2(609,y-2,476,30),Color(GOOD,0.07))
		_line(618,y,210,row[0],TEXT,15)
		_line(834,y,104,row[1],MUTED,16,HORIZONTAL_ALIGNMENT_RIGHT)
		_line(945,y,34,"→" if diff else "·",GOLD if diff else EDGE,16,HORIZONTAL_ALIGNMENT_CENTER)
		_line(982,y,94,row[2],GOOD if diff else TEXT,16,HORIZONTAL_ALIGNMENT_RIGHT)
		y += 31
	_box(Rect2(608,268,480,134),Color("1b292f"),Color(GOOD,0.48))
	_line(623,278,282,I18n.f("Gear trait  ·  %s",[BaseTraits.title(_piece.def)]),GOOD)
	_line(908,278,164,_preview.state,LIGHT,14,HORIZONTAL_ALIGNMENT_RIGHT)
	_line(623,310,448,BaseTraits.describe(_piece),MUTED,15)
	var after := BaseTraits.describe(_preview.result)
	var stronger := BaseTraits.power(_piece) != BaseTraits.power(_preview.result)
	_line(623,338,448,"→  "+after if stronger else I18n.t("Trait strength unchanged"),GOOD if stronger else MUTED,15)
	_line(623,368,448,_preview.priority if _preview.priority != "" else I18n.t("The highest quality wins for each word, then equipment slot order."),MUTED,14)
	_line(614,413,464,I18n.t("Runeword and patterns"),GOLD)
	if _preview.word != _preview.next_word:
		_line(614,443,209,_preview.word_title(false),MUTED,16)
		_line(826,443,27,"→",GOLD)
		_line(859,443,220,_preview.word_title(true),LIGHT,16,HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		_line(614,443,465,_preview.word_title(false),TEXT,16)
	var original := ForgePreview.patterns(_piece)
	var updated := ForgePreview.patterns(_preview.result)
	_line(614,472,465,original,MUTED,14)
	if original != updated:
		_line(614,498,465,"→  "+updated,GOOD,14)
	elif _preview.word == _preview.next_word and _preview.word != "":
		_line(614,498,465,RuneWords.description(_preview.word),GOOD,14)

func _reason() -> String:
	if _piece.is_broken():
		return I18n.t("Repair first")
	if _action == "polish" and _remaining() == 0:
		return I18n.t("Maximum quality reached")
	if _action == "seal":
		if _piece.sockets.size() <= 3:
			return I18n.t("Keep at least three sockets open.")
		if _piece.sockets.back() != "":
			return I18n.t("Empty the last socket first, or move its material to an empty socket.")
	if _action == "expand" and _piece.sockets.size() == 5:
		return I18n.t("All five sockets are open.")
	if _action == "reorder" and (_plan.is_empty() or _selected >= 0):
		return I18n.t("Choose another socket to swap.") if _selected >= 0 else I18n.t("Change the order to see the result.")
	if _plan.is_empty():
		return I18n.t("This item cannot be worked.")
	if not _inv.can_afford(_plan.cost):
		return I18n.t("Not enough gold or materials.")
	return ""

func _draw_status() -> void:
	var reason := _reason()
	var hint := _preview.warning
	var tint := GOLD
	var title := _status
	if _paid:
		tint = GOOD
		hint = I18n.t("The equipped item and inventory have been updated.")
	elif reason != "":
		title = reason
		tint = BAD if _action != "reorder" else GOLD
	elif not _locked.is_empty():
		title = I18n.t("Confirm this change?") if _locked.cost.gold == 0 else I18n.f("Confirm spending %s G and the listed materials?",[I18n.num(_locked.cost.gold)])
		tint = LIGHT
	elif title == "":
		if _action == "polish" and _preview.result.base_stats() == _piece.base_stats() and BaseTraits.power(_preview.result) == BaseTraits.power(_piece):
			title = I18n.t("Only quality and priority change at this step. Rounded values stay the same.")
		else:
			title = I18n.t("Review the changes before committing.")
	if hint != "" and not _paid:
		tint = BAD
	elif _preview.discovery:
		hint = I18n.t("Confirm to reveal the new rune word.")
	elif hint == "":
		hint = I18n.t("Preview only. No gold or materials spent.")
	_box(Rect2(24,550,1066,79),Color(tint,0.07),Color(tint,0.6))
	UiKit.draw_compass(self,Vector2(52,589),14,tint)
	_line(80,562,739,title,tint,17)
	_line(80,594,739,hint,TEXT,14)
