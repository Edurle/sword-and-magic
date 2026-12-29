class_name LootPanel
extends ColorRect
## 本趟实物的结算台。只有展示时定位背包，只有正在查看的一件试算换装。选择与报价均不改库存。
## 批量处理分为选取、确认、收据三步。返回城镇时重查自动整理后的去向，绝不沿用旧报价。
signal closed
signal inspect(piece: ItemStack)
signal returning

const CARD := Vector2(1136,648)
const PAGE := 6
const LINES := 5
const TEXT := WardrobeTrim.TEXT
const GOLD := WardrobeTrim.GOLD
const LIGHT := WardrobeTrim.LIGHT
const MUTED := WardrobeTrim.MUTED
const EDGE := WardrobeTrim.EDGE
const GREEN := LootFilter.TRACK_COLOR
const BLUE := Color("94d8ff")
const RED := Color("ff9b83")
const MID := HORIZONTAL_ALIGNMENT_CENTER
const END := HORIZONTAL_ALIGNMENT_RIGHT
const ACTIONS := ["lock","store","salvage"]
const INK := [GREEN, BLUE, RED]
const ACTION_NAMES := ["Favorite & lock", "Store in vault", "Salvage gear"]

var report: RunLog
var _game: Game
var _town := false
var _tabs: VaultTabs
var _shelf := ""
var _rows: Array[Dictionary] = []
var _lists: Array = [[],[],[],[]]
var _tab := 0
var _index := 0
var _line_page := 0
var _lines := PackedStringArray()
var _forecast := {}
var _picks := {}
var _plan := {}
var _receipt := {}
var _busy := false
var _error := ""
var _card := Control.new()
var _view := Control.new()
var _review := LootReview.new()
var _close: Button
var _back: Button
var _submit: Button
var _home: Button
var _shelves: Button
var _prev_tab: Button
var _next_tab: Button
var _filters: Array[Button] = []
var _choices: Array[Button] = []
var _prev: Button
var _next: Button
var _up: Button
var _down: Button
var _compare: Button
var _actions: Array[Button] = []

func open(game: Game) -> void:
	if visible or not is_instance_valid(game) or not game.can_open_shop() or game.menu_open:
		return
	var run := game.loot_report()
	if run == null or run.gear.is_empty():
		return
	_game = game
	report = run
	_game.player.reviewing_loot = true
	_town = SharedChest.available(game)
	_shelf = ""
	_tab = 0
	_index = 0
	_error = ""
	_read_tabs()
	show()
	sync()

func close() -> void:
	if not visible or _busy:
		return
	hide()
	if is_instance_valid(_game) and is_instance_valid(_game.player):
		_game.player.reviewing_loot = false
	_game = null
	report = null
	_rows.clear()
	_lists = [[],[],[],[]]
	_picks.clear()
	_plan = {}
	_receipt = {}
	_review.clear_review()
	_tabs = null
	_forecast = {}
	_lines.clear()
	closed.emit()

func cancel() -> void:
	if _plan.is_empty():
		close()
	else:
		back()

func _read_tabs() -> void:
	_tabs = null
	if _town:
		var box := SharedChest.new()
		if box.load_for(_game):
			_tabs = box.tabs
			if not _tabs.has(_shelf):
				_shelf = ""

func _selection() -> Dictionary:
	var list: Array = _lists[_tab]
	return list[_index] if _index >= 0 and _index < list.size() else {}

func _priority(a: Dictionary, b: Dictionary) -> bool:
	return a.number < b.number if a.priority == b.priority else a.priority > b.priority

## 只遍历一次背包。结算按拾取的实例引用关联，旧槽被同名装备占用也不会误判。
func sync() -> void:
	if not visible or _busy:
		return
	if not is_instance_valid(_game) or report != _game.loot_report() or _game.transitioning:
		close()
		return
	if not _plan.is_empty():
		return
	var current: ItemStack = _selection().get("piece")
	var p := _game.player
	var inv := p.inventory
	var slots := {}
	for i in inv.bag.equipment.size():
		var s: ItemStack = inv.bag.equipment[i]
		if s != null:
			slots[s] = i
	_rows.clear()
	for piece in report.gear:
		var row := GearAppraisal.assess(p,piece)
		row.piece = piece
		row.number = _rows.size()
		row.slot = int(slots.get(piece,-1))
		row.worn = inv.equipped.get(piece.def.slot) == piece
		row.available = row.slot >= 0 and not row.worn
		if not row.available:
			_picks.erase(piece)
		row.title = piece.prefix()+GearDB.rolled_name(piece)
		_rows.append(row)
	_rows.sort_custom(_priority)
	_lists = [_rows,[],[],[]]
	for row in _rows:
		if row.notable:
			_lists[1].append(row)
		if row.wish != "":
			_lists[2].append(row)
		if _picks.has(row.piece):
			_lists[3].append(row)
	_index = clampi(_index,0,maxi(0,_lists[_tab].size()-1))
	for i in _lists[_tab].size():
		if _lists[_tab][i].piece == current:
			_index = i
			break
	_focus()

func select_tab(index: int) -> void:
	if index < 0 or index >= _lists.size() or not _plan.is_empty():
		return
	_tab = index
	_index = 0
	_focus()

func _page() -> int:
	return floori(_index/float(PAGE))

func turn(delta: int) -> void:
	select_row((_page()+delta)*PAGE)

func select_row(index: int) -> void:
	if index < 0 or index >= _lists[_tab].size() or not _plan.is_empty():
		return
	_index = index
	_focus()

func _focus() -> void:
	_lines.clear()
	_forecast = {}
	_line_page = 0
	var row := _selection()
	if not row.is_empty():
		var piece: ItemStack = row.piece
		for text: String in GearAppraisal.details(_game.player,piece):
			var para := TextParagraph.new()
			para.width = 536
			para.add_string(text,UiKit.font(),15)
			for i in para.get_line_count():
				var span := para.get_line_range(i)
				_lines.append(text.substr(span.x,span.y-span.x).strip_edges())
		if row.available:
			_forecast = GearInsight.compare(_game.player,piece)
	_refresh()

func _location(row: Dictionary) -> String:
	if row.worn:
		return I18n.t("Equipped")
	if row.available:
		return I18n.f("Bag · Page %d · Slot %d",[floori(row.slot/float(Inventory.PAGE_SIZE))+1,row.slot%Inventory.PAGE_SIZE+1])
	match report.disposition(row.piece):
		"store": return I18n.t("In vault")
		"salvage": return I18n.t("Salvaged")
	return I18n.t("No longer in bag")

func _blocked(row: Dictionary, action: String) -> String:
	if not row.available:
		return _location(row)
	var piece: ItemStack = row.piece
	if action == "lock":
		return I18n.t("Already a favorite") if piece.favorite else ""
	if not _town:
		return I18n.t("Manage storage and salvage in town.")
	if action == "salvage":
		return BatchSalvage.reason(_game.player,piece)
	if _tabs == null:
		return I18n.t("Vault unavailable")
	if not SharedChest.can_receive(_game.player.inventory,piece):
		return I18n.t("Imprint unavailable")
	if BatchSalvage.in_setup(_game.player,piece):
		return I18n.t(BatchSalvage.SETUP)
	return ""

func choose(action: String) -> void:
	var row := _selection()
	if not visible or not _plan.is_empty() or row.is_empty() or action not in ACTIONS:
		return
	var piece: ItemStack = row.piece
	if _picks.get(piece,"") == action:
		_picks.erase(piece)
		_lists[3].erase(row)
		if _tab == 3:
			_index = maxi(0,mini(_index,_lists[3].size()-1))
			_focus()
	elif _blocked(row,action).is_empty():
		if not _picks.has(piece):
			_lists[3].append(row)
		_picks[piece] = action
	_error = ""
	_refresh()

func _shift_shelf(delta: int) -> void:
	if _tabs == null or not _plan.is_empty():
		return
	var choices := [""] + _tabs.order
	_shelf = choices[posmod(choices.find(_shelf)+delta,choices.size())]
	_refresh()

func _shelf_name() -> String:
	return _tabs.title(_shelf) if _tabs != null else ""

func review() -> void:
	if not visible or _busy or _picks.is_empty() or not _plan.is_empty():
		return
	_plan = LootSettlement.quote(_game,report,_picks,_shelf)
	if _plan.is_empty():
		_failed()
		return
	_error = ""
	_review.present(_plan,_shelf_name())
	_refresh()

func back() -> void:
	if _busy or not visible:
		return
	_plan = {}
	_receipt = {}
	_review.clear_review()
	_error = ""
	sync()

func _failed() -> void:
	_plan = {}
	_review.clear_review()
	_error = "Could not process gear. Check the items and try again."
	_read_tabs()
	sync()

func submit(rng: RandomNumberGenerator = null) -> void:
	if not visible or _busy:
		return
	if _plan.is_empty():
		review()
	elif not _receipt.is_empty():
		back()
	else:
		_busy = true
		_receipt = LootSettlement.commit(_game,report,_plan,rng)
		_busy = false
		if _receipt.is_empty():
			_failed()
			return
		_picks.clear()
		_review.present(_plan,_shelf_name(),_receipt)
		_refresh()

func _go_home() -> void:
	if not _town and visible and _plan.is_empty() and _picks.is_empty() and _game.boss_spoils().is_empty():
		returning.emit()

func _inspect() -> void:
	var row := _selection()
	if not row.is_empty() and row.available:
		inspect.emit(row.piece)

func _details(delta: int) -> void:
	_line_page = clampi(_line_page+delta,0,maxi(0,ceili(_lines.size()/float(LINES))-1))
	_refresh()

func retranslate() -> void:
	if visible:
		if _plan.is_empty():
			sync()
		else:
			_review.present(_plan,_shelf_name(),_receipt)
			_refresh()

func _init() -> void:
	hide()
	color = Color("100d1b",0.80)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _button(parent: Control, r: Rect2, cb: Callable, label := "", toggle := false) -> Button:
	var b := UiKit.button(label)
	WardrobeTrim.button(b,toggle)
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.position = r.position
	b.size = r.size
	b.toggle_mode = toggle
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _ready() -> void:
	add_child(_card)
	_card.size = CARD
	_card.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	_card.draw.connect(_draw_frame)
	_card.add_child(_view)
	_view.position = Vector2(28,63)
	_view.size = Vector2(1080,500)
	_view.draw.connect(_draw_sheet)
	_card.add_child(_review)
	_review.position = _view.position
	_close = _button(_card,Rect2(1014,10,97,32),close)
	_back = _button(_card,Rect2(27,587,152,40),back)
	_submit = _button(_card,Rect2(878,587,230,40),submit)
	_home = _button(_card,Rect2(27,587,186,40),_go_home)
	_prev_tab = _button(_card,Rect2(27,587,40,40),_shift_shelf.bind(-1),"‹")
	_shelves = _button(_card,Rect2(70,587,213,40),_shift_shelf.bind(1))
	_next_tab = _button(_card,Rect2(286,587,40,40),_shift_shelf.bind(1),"›")
	for i in 4:
		var b := _button(_view,Rect2(i*117,0,111,35),select_tab.bind(i),"",true)
		b.add_theme_font_size_override("font_size",14)
		_filters.append(b)
	for i in PAGE:
		var b := Button.new()
		b.position = Vector2(0,46+i*68)
		b.size = Vector2(462,63)
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_pick.bind(i))
		b.draw.connect(_draw_choice.bind(b,i))
		_view.add_child(b)
		_choices.append(b)
	_prev = _button(_view,Rect2(0,463,98,34),turn.bind(-1),"‹")
	_next = _button(_view,Rect2(364,463,98,34),turn.bind(1),"›")
	_up = _button(_view,Rect2(922,102,39,27),_details.bind(-1),"‹")
	_down = _button(_view,Rect2(1032,102,39,27),_details.bind(1),"›")
	_compare = _button(_view,Rect2(950,13,121,35),_inspect)
	for i in ACTIONS.size():
		var b := _button(_view,Rect2(498+196*i,455,189,41),choose.bind(ACTIONS[i]),"",true)
		b.add_theme_color_override("font_color",INK[i])
		_actions.append(b)

func _pick(i: int) -> void:
	select_row(_page()*PAGE+i)

func _refresh() -> void:
	var editing := _plan.is_empty()
	var done := not _receipt.is_empty()
	_view.visible = editing
	_review.visible = not editing
	_close.text = I18n.t("Close")
	_back.visible = not editing and not done
	_back.text = I18n.t("Back to loot")
	_submit.disabled = editing and _picks.is_empty()
	_submit.add_theme_color_override("font_color",RED if not editing and not done and _plan.salvaged > 0 else LIGHT)
	if editing:
		_submit.text = I18n.f("Review picks · %d",[_picks.size()])
	elif done:
		_submit.text = I18n.t("Back to loot")
	elif _plan.salvaged > 0:
		_submit.text = I18n.f("Apply & salvage %d",[_plan.salvaged])
	else:
		_submit.text = I18n.t("Apply actions")
	_home.visible = editing and not _town
	_home.text = I18n.t("Manage in town")
	_home.disabled = not _picks.is_empty() or (_home.visible and not _game.boss_spoils().is_empty())
	_shelves.visible = editing and _tabs != null
	_prev_tab.visible = _shelves.visible
	_next_tab.visible = _shelves.visible
	if _shelves.visible:
		_shelves.text = I18n.f("Store in %s",[_shelf_name()])
		_shelves.tooltip_text = _shelves.text
		for b: Button in [_shelves,_prev_tab,_next_tab]:
			b.disabled = _tabs.order.is_empty()
	_card.queue_redraw()
	if not editing:
		return
	var names := ["All loot", "Highlights", "Wish hits", "Picks"]
	for i in _filters.size():
		_filters[i].text = "%s  %d" % [I18n.t(names[i]),_lists[i].size()]
		_filters[i].set_pressed_no_signal(i == _tab)
	var list: Array = _lists[_tab]
	for i in PAGE:
		var j := _page()*PAGE+i
		var b := _choices[i]
		b.visible = j < list.size()
		if b.visible:
			var item: Dictionary = list[j]
			b.tooltip_text = item.title+"   ·   "+_location(item)+"\n"+item.headline
			if item.watch != "" and item.watch != item.headline:
				b.tooltip_text += "\n"+item.watch
			b.queue_redraw()
	_prev.disabled = _page() <= 0
	_next.disabled = (_page()+1)*PAGE >= list.size()
	_up.visible = _lines.size() > LINES
	_down.visible = _up.visible
	_up.disabled = _line_page == 0
	_down.disabled = (_line_page+1)*LINES >= _lines.size()
	var row := _selection()
	_compare.visible = not _forecast.is_empty()
	_compare.text = I18n.t("Compare")
	for i in _actions.size():
		var b := _actions[i]
		b.visible = not row.is_empty() and row.available
		if not b.visible:
			continue
		b.set_pressed_no_signal(_picks.get(row.piece,"") == ACTIONS[i])
		b.text = I18n.t(ACTION_NAMES[i])
		var why := _blocked(row,ACTIONS[i])
		b.disabled = not b.button_pressed and not why.is_empty()
		b.tooltip_text = why if b.disabled else I18n.t("Select again to undo.")
	_view.queue_redraw()

func _notice() -> String:
	if _error != "":
		return I18n.t(_error)
	if not _receipt.is_empty():
		return I18n.t("The original bag slots are shown above.")
	if not _plan.is_empty():
		return I18n.t("Back keeps your selections.")
	if not _town:
		if not _picks.is_empty():
			return I18n.t("Confirm favorites before returning.")
		if _home.disabled:
			return I18n.t("Close to collect the remaining drops first.")
		return I18n.t("Manage storage and salvage in town.")
	if _tabs == null:
		return I18n.t("Vault unavailable")
	return I18n.t("Pick one action per item. Select again to undo.")

func _draw_frame() -> void:
	if not visible or report == null:
		return
	WardrobeTrim._draw_frame(_card,0)
	UiKit.draw_compass(_card,Vector2(35,26),12,GOLD)
	var title := "Gear appraisal" if _plan.is_empty() else ("Loot receipt" if not _receipt.is_empty() else "Review loot")
	BattleTrim.text(_card,Rect2(59,9,300,34),I18n.t(title),21,LIGHT,HORIZONTAL_ALIGNMENT_LEFT)
	var summary := PackedStringArray([I18n.t(report.def.display_name)])
	if report.difficulty != null:
		summary.append(I18n.t(report.difficulty.display_name))
	summary.append(report.time_text())
	summary.append("+%s G" % I18n.num(report.gold))
	BattleTrim.text(_card,Rect2(368,10,617,32),"     ·     ".join(summary),16,TEXT,END)
	_card.draw_line(Vector2(27,573),Vector2(1109,573),EDGE)
	var start := 340 if _shelves.visible else 228
	BattleTrim.text(_card,Rect2(start,586,856-start,40),_notice(),15,RED if _error != "" else MUTED,MID)

func _draw_choice(b: Button, i: int) -> void:
	var index := _page()*PAGE+i
	if index >= _lists[_tab].size():
		return
	var row: Dictionary = _lists[_tab][index]
	var piece: ItemStack = row.piece
	var tint := ItemDB.rarity_color(piece.def.rarity)
	var active := index == _index
	var rim := BattleTrim.bevel(Rect2(Vector2.ZERO,b.size),6)
	b.draw_colored_polygon(rim,Color("483137") if active else Color("272332"))
	BattleTrim.line(b,rim,GOLD if active else Color("534452"),1.4 if active else 1.0)
	var icon := Rect2(9,7,49,49)
	QuestChart.photo(b,RealmArt.item_icon(piece.def),icon,Color.WHITE)
	BattleTrim.line(b,BattleTrim.bevel(icon,5),tint)
	if piece.favorite:
		ItemSlot.draw_favorite(b,Vector2(49,47))
	BattleTrim.text(b,Rect2(71,6,255,24),row.title,17,tint,HORIZONTAL_ALIGNMENT_LEFT)
	var accent := GREEN if row.wish != "" else (LIGHT if row.notable else MUTED)
	BattleTrim.text(b,Rect2(71,33,373,22),row.headline,14,accent,HORIZONTAL_ALIGNMENT_LEFT)
	var op := ACTIONS.find(_picks.get(piece,""))
	var tag := _location(row) if not row.available else ("Lv.%d" % piece.def.level)
	if op >= 0:
		tag = I18n.t(ACTION_NAMES[op])
	BattleTrim.text(b,Rect2(330,6,115,24),tag,14,INK[op] if op >= 0 else MUTED,END)

func _text(x: float, y: float, width: float, message: String, color := TEXT, px := 15, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	BattleTrim.text(_view,Rect2(x,y,width,24),message,px,color,align)

func _draw_sheet() -> void:
	if not visible or report == null:
		return
	var pages := maxi(1,ceili(_lists[_tab].size()/float(PAGE)))
	_text(107,468,248,"%d   /   %d" % [_page()+1,pages],LIGHT,16,MID)
	_view.draw_line(Vector2(480,0),Vector2(480,495),EDGE)
	var row := _selection()
	if row.is_empty():
		UiKit.draw_compass(_view,Vector2(782,204),27,GOLD)
		_text(497,255,580,I18n.t("No gear in this view"),TEXT,19,MID)
		_text(497,296,580,I18n.t("Choose an item from All to see its rolls."),MUTED,15,MID)
		return
	var piece: ItemStack = row.piece
	var def := piece.def
	var tint := ItemDB.rarity_color(def.rarity)
	var box := Rect2(501,2,81,81)
	QuestChart.photo(_view,RealmArt.item_icon(def),box,Color.WHITE)
	BattleTrim.line(_view,BattleTrim.bevel(box,8),tint,1.7)
	_text(601,0,343,row.title,tint,21)
	_text(601,29,335,"Lv.%d    ·    %s    ·    %s" % [def.level,I18n.t(ItemDB.rarity_name(def.rarity)),I18n.t(ItemDB.slot_name(def.slot))],MUTED,14)
	var place := _location(row)
	if piece.favorite:
		place += "   ·   "+I18n.t("Marked as favorite")
	_text(601,57,468,place,BLUE,14)
	_view.draw_line(Vector2(499,93),Vector2(1077,93),EDGE)
	_text(506,104,390,I18n.t("Appraisal details"),LIGHT,17)
	if _lines.size() > LINES:
		_text(963,104,66,"%d / %d" % [_line_page+1,ceili(_lines.size()/float(LINES))],LIGHT,14,MID)
	for i in LINES:
		var pos := _line_page*LINES+i
		if pos >= _lines.size():
			break
		var y := 137+i*27
		_view.draw_circle(Vector2(512,y+12),2.3,GOLD)
		_text(525,y,542,_lines[pos])
	if _forecast.is_empty():
		_text(501,351,565,_location(row),MUTED,17,MID)
		return
	var frame := BattleTrim.bevel(Rect2(498,284,581,116),8)
	_view.draw_colored_polygon(frame,Color("151522"))
	BattleTrim.line(_view,frame,Color("54414b"))
	var changes := I18n.f("Effects  +%d / −%d",[_forecast.gains.size(),_forecast.losses.size()])
	_text(512,293,288,I18n.t("Projected loadout"),LIGHT,16)
	_text(823,293,236,changes,MUTED,14,END)
	if _forecast.skills.is_empty():
		_delta(327,I18n.t("Basic attack · first hit"),_forecast.before.basic,_forecast.after.basic)
	else:
		var skill: Dictionary = _forecast.skills[0]
		_delta(327,skill.name+" · "+I18n.t("First hit"),skill.before,skill.after)
	_delta(361,I18n.t("Physical effective HP"),_forecast.before.physical_ehp,_forecast.after.physical_ehp)
	var hint := I18n.t("Preview only  ·  Your equipment stays unchanged.")
	if not _forecast.notes.is_empty():
		hint = _forecast.notes[0]
	elif not _actions[2].tooltip_text.is_empty() and _actions[2].disabled and _town:
		hint = _actions[2].tooltip_text
	_text(501,413,570,hint,MUTED if _forecast.eligible else RED,14)

func _delta(y: int, label: String, before: int, after: int) -> void:
	_text(512,y,276,label)
	_text(792,y,164,"%s   →   %s" % [I18n.num(before),I18n.num(after)],TEXT,16,END)
	var diff := after-before
	_text(963,y,96,("+" if diff > 0 else "")+I18n.num(diff),GREEN if diff > 0 else (RED if diff < 0 else MUTED),16,END)
