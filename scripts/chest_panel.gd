class_name ChestPanel
extends ColorRect
## 共享仓库的左右两页只创建固定格子。搜索、关注和分页都保留真实物品下标。
## 先选中再指定整堆或部分数量，成交后清掉选择，避免连续点击移动下一件。
## 上方标签只改变右侧视图。全部标签下存入未分类；物品可以分堆移到其他标签，收藏锁跨角色保留。
signal closed
const CARD := Vector2(1116,688)
const PAGE := 24
const GOLD := WardrobeTrim.GOLD
const TEXT := WardrobeTrim.TEXT
const LIGHT := WardrobeTrim.LIGHT
const MUTED := WardrobeTrim.MUTED
const EDGE := WardrobeTrim.EDGE
const GOOD := Color("99e4c2")
const BAD := Color("ffab93")
const SKY := Color("92d7ff")
var _game: Game
var _store := SharedChest.new()
var _frame := Control.new()
var _bar := VaultBar.new()
var _favorite: Button
var _move: Button
var _lock: Button
var _card := Control.new()
var _tabs: Array[Button] = []
var _pages := [0,0]
var _views: Array[Button] = []
var _nav: Array[Button] = []
var _indices := [BagIndex.new(),BagIndex.new()]
var _results := [[],[]]
var _tab := "equipment"
var _search := LineEdit.new()
var _watch: Button
var _close: Button
var _amount := LineEdit.new()
var _all: Button
var _one: Button
var _submit: Button
var _side := 0
var _selected: Inventory.Ref
var _piece: ItemStack
var _count := 0
var _status := ""
var _tone := MUTED
var _moving := false

var _searched := ""
var _typed := ""

func _process(_delta: float) -> void:
	if not visible:
		return
	# 部分输入法整串提交时不会触发 text_changed。
	if _searched != _search.text:
		_changed("")
	if _typed != _amount.text:
		_validate("")

func _init() -> void:
	hide()
	color = Color("0e0d19",0.79)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _button(rect: Rect2, press: Callable, custom := false) -> Button:
	var b := UiKit.button("")
	if custom:
		for style: String in ["normal","hover","pressed","disabled"]:
			b.add_theme_stylebox_override(style,BattleTrim.empty_panel())
	else:
		WardrobeTrim.button(b)
	b.position = rect.position
	b.size = rect.size
	b.pressed.connect(press)
	_card.add_child(b)
	return b

func _edit(field: LineEdit, rect: Rect2, callback: Callable) -> void:
	field.add_theme_font_override("font",UiKit.font())
	field.add_theme_font_size_override("font_size",16)
	field.add_theme_color_override("font_color",TEXT)
	field.position = rect.position
	field.size = rect.size
	field.text_changed.connect(callback)
	field.text_submitted.connect(func(_v: String) -> void: field.release_focus())
	_card.add_child(field)

func _ready() -> void:
	add_child(_frame)
	_frame.size = CARD
	_frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	_frame.draw.connect(func() -> void: WardrobeTrim._draw_frame(_frame,0))
	_frame.add_child(_card)
	_card.position = Vector2(0,44)
	_card.size = CARD-Vector2(0,44)
	_card.draw.connect(_draw_card)
	_close = _button(Rect2(989,11,100,31),close)
	_close.reparent(_frame,false)
	for i in ItemDB.tabs().size():
		var b := _button(Rect2(28+i*102,65,96,36),select_tab.bind(i))
		b.toggle_mode = true
		_tabs.append(b)
	_watch = _button(Rect2(334,65,104,36),_changed.bind(""))
	_watch.toggle_mode = true
	_favorite = _button(Rect2(444,65,96,36),_changed.bind(""))
	_favorite.toggle_mode = true
	_search.clear_button_enabled = true
	_edit(_search,Rect2(575,65,511,36),_changed)
	for side in 2:
		var x := 30 + side*545
		for i in 4:
			var offsets := [0,43,178,221]
			var nav := _button(Rect2(x+247+offsets[i],117,41,31),turn.bind(side,i))
			nav.text = ["«","‹","›","»"][i]
			_nav.append(nav)
		for i in PAGE:
			var rect := Rect2(x+i%6*86,161+floori(i/6.0)*66,80,61)
			var view := _button(rect,choose.bind(side,i),true)
			view.draw.connect(_draw_item.bind(view,side,i))
			view.gui_input.connect(_wheel.bind(side))
			view.gui_input.connect(_shortcut.bind(side,i))
			_views.append(view)
	_edit(_amount,Rect2(500,572,211,40),_validate)
	_amount.max_length = 19
	_amount.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_one = _button(Rect2(443,572,50,40),_set_amount.bind(false))
	_all = _button(Rect2(719,572,123,40),_set_amount.bind(true))
	_submit = _button(Rect2(860,570,226,44),transfer)
	_submit.add_theme_color_override("font_color",LIGHT)
	_move = _button(Rect2(264,572,166,40),_choose_dest)
	_lock = _button(Rect2(447,572,157,40),_toggle_lock)
	_frame.add_child(_bar)
	_bar.switched.connect(_switch)
	_bar.relocate.connect(_relocate)
	_bar.failed.connect(_failed)

func open(game: Game) -> void:
	if not SharedChest.available(game):
		return
	_game = game
	_store = SharedChest.new()
	_store.load_for(game)
	_bar.bind_box(_store)
	_favorite.set_pressed_no_signal(false)
	_search.clear()
	_watch.set_pressed_no_signal(false)
	show()
	select_tab(0)

func close() -> void:
	if not visible:
		return
	hide()
	_clear()
	_game = null
	_store = SharedChest.new()
	_bar.bind_box(_store)
	_indices = [BagIndex.new(),BagIndex.new()]
	_results = [[],[]]
	closed.emit()

func cancel() -> void:
	if _bar.editing():
		_bar.cancel()
		return
	if _search.has_focus() or _amount.has_focus():
		_search.release_focus()
		_amount.release_focus()
	elif _piece != null:
		_clear()
		sync()
	else:
		close()

func _switch(_key: String) -> void:
	_pages[1] = 0
	if _side == 1:
		_clear()
	else:
		_status = ""
	sync()

func _destination() -> String:
	return VaultTabs.NONE if _bar.active == VaultTabs.ALL else _bar.active

func _failed() -> void:
	_clear()
	_tone = BAD
	_status = I18n.t("Storage unchanged. Check the item or reopen storage.")
	sync()

func _choose_dest() -> void:
	if _side == 1 and _piece != null and not _move.disabled:
		_amount.release_focus()
		_bar.start_move(_store.tabs.of(_selected),GearDB.rolled_name(_piece)+"  × "+str(_number()))

func _relocate(key: String) -> void:
	if _side != 1 or _piece == null or _piece.count != _count or not _store.refile(_selected,_piece,_number(),key):
		_failed()
		return
	_bar.select(key)
	_clear()
	_status = I18n.f("Moved to %s",[_store.tabs.title(key)])
	_tone = GOOD
	sync()

func _shortcut(event: InputEvent, side: int, i: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.ctrl_pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		var ref := _ref(side,i)
		var piece := _inventory(side).stack_at(ref)
		if piece != null and piece.def.type == ItemDef.Type.EQUIPMENT:
			choose(side,i)
			_toggle_lock()
			get_viewport().set_input_as_handled()

func _toggle_lock() -> void:
	if _piece == null or _inventory(_side).stack_at(_selected) != _piece or _piece.def.type != ItemDef.Type.EQUIPMENT:
		return
	_moving = true
	var ok := _store.toggle_favorite(_selected,_piece) if _side == 1 else _game.player.inventory.set_favorite(_selected,not _piece.favorite)
	_moving = false
	if not ok:
		_failed()
		return
	if _favorite.button_pressed and not _piece.favorite:
		_clear()
	sync()

func _clear() -> void:
	_piece = null
	_selected = null
	_status = ""
	_tone = MUTED

func _inventory(side: int) -> Inventory:
	return _game.player.inventory if side == 0 else _store.inventory

func select_tab(index: int) -> void:
	_tab = ItemDB.tabs()[index].id
	if _tab != "equipment":
		_favorite.set_pressed_no_signal(false)
		_watch.set_pressed_no_signal(false)
	_changed("")

func _changed(_value: String) -> void:
	_pages = [0,0]
	_clear()
	sync()

func _last(side: int) -> int:
	return maxi(0,ceili(float(_results[side].size())/PAGE)-1)

func _wheel(event: InputEvent, side: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		turn(side,1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 2)
		get_viewport().set_input_as_handled()

func turn(side: int, step: int) -> void:
	var n: int = [0,_pages[side]-1,_pages[side]+1,_last(side)][step]
	_pages[side] = clampi(n,0,_last(side))
	if _side == side:
		_clear()
	_paint()

func _ref(side: int, i: int) -> Inventory.Ref:
	var pos: int = _pages[side]*PAGE+i
	if pos < 0 or pos >= _results[side].size():
		return null
	return Inventory.Ref.bag(_tab,_results[side][pos])

func choose(side: int, i: int) -> void:
	if not visible or i < 0 or i >= PAGE:
		return
	var ref := _ref(side,i)
	if ref == null:
		return
	_side = side
	_selected = ref
	_piece = _inventory(side).stack_at(ref)
	if _piece == null:
		sync()
		return
	_count = _piece.count
	_status = ""
	_tone = MUTED
	_search.release_focus()
	_set_amount(true)
	_paint()

func _set_amount(full: bool) -> void:
	_amount.text = str(_count) if full else "1"
	_validate("")

func _number() -> int:
	return ItemStack.decode_count(_amount.text)

func _validate(_text: String) -> void:
	_typed = _amount.text
	_move.disabled = not _store.ready or _number() < 1 or _number() > _count
	_submit.disabled = _piece == null or _number() < 1 or _number() > _count or not _store.ready or not SharedChest.can_receive(_game.player.inventory,_piece)
	_amount.add_theme_color_override("font_color",BAD if _submit.disabled else TEXT)
	_card.queue_redraw()

func transfer() -> void:
	if not visible or _moving or _submit.disabled or _piece == null:
		return
	var name := GearDB.rolled_name(_piece)
	var n := _number()
	_moving = true
	var ok := _count == _piece.count and _store.move(_side == 0,_selected,_piece,n,_destination())
	_moving = false
	if not visible:
		return
	_clear()
	if ok:
		_tone = GOOD
		_status = I18n.f("Stored  ·  %s × %s",[name,str(n)]) if _side == 0 else I18n.f("Retrieved  ·  %s × %s",[name,str(n)])
	else:
		_tone = BAD
		_status = I18n.t("Transfer cancelled. Check the item or reopen storage.")
	sync()

func sync() -> void:
	if not visible or _moving:
		return
	if not SharedChest.available(_game):
		close()
		return
	if _piece != null and (_inventory(_side).stack_at(_selected) != _piece or _piece.count != _count):
		_clear()
	_searched = _search.text
	for side in 2:
		var index: BagIndex = _indices[side]
		var player := _game.player
		var hits := index.find(_inventory(side),_tab,_search.text,player.class_id,_watch.button_pressed,player.loot_filter,_favorite.button_pressed)
		_results[side] = hits if side == 0 else _store.tabs.select(_tab,hits,_bar.active)
		_pages[side] = mini(_pages[side],_last(side))
	_paint()

func _paint() -> void:
	for i in _tabs.size():
		_tabs[i].text = I18n.t(ItemDB.tabs()[i].name)
		_tabs[i].set_pressed_no_signal(ItemDB.tabs()[i].id == _tab)
	_close.text = I18n.t("Close")
	_watch.text = I18n.t("Watched gear")
	_watch.disabled = _tab != "equipment"
	_favorite.disabled = _watch.disabled
	_favorite.text = I18n.t("Favorites")
	_bar.refresh()
	_search.placeholder_text = I18n.t("Search both sides  ·  name, slot, affix or skill")
	for side in 2:
		for i in 4:
			_nav[side*4+i].disabled = _pages[side] == (0 if i < 2 else _last(side))
		for i in PAGE:
			var view := _views[side*PAGE+i]
			view.disabled = _ref(side,i) == null
			view.queue_redraw()
	_one.text = "1"
	_all.text = I18n.t("Full stack")
	for control: Control in [_one,_amount,_all]:
		control.visible = _piece != null and _count > 1
	_move.visible = _side == 1 and _piece != null and not _store.tabs.order.is_empty()
	_move.text = I18n.t("Move to tab")
	_lock.visible = _piece != null and _piece.def.type == ItemDef.Type.EQUIPMENT
	_lock.disabled = not _store.ready
	if _lock.visible:
		_lock.text = I18n.t("Unlock favorite") if _piece.favorite else I18n.t("Favorite & lock")
		_lock.tooltip_text = I18n.t("Favorite locked  ·  Ctrl + right-click to unlock") if _piece.favorite else I18n.t("Ctrl + right-click to favorite and lock")
	_submit.clip_text = true
	_submit.text = I18n.t("←  Take item") if _side == 1 else I18n.f("Store in %s",[_store.tabs.title(_destination())])
	_submit.tooltip_text = _submit.text
	_validate("")

func _line(x: float, y: float, width: float, text: String, tint := TEXT, px := 16, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	BattleTrim.text(_card,Rect2(x,y,width,25),text,px,tint,align)

func _draw_card() -> void:
	if _game == null:
		return
	_line(29,-31,476,I18n.t("Shared storage"),LIGHT,20)
	_line(559,-31,407,I18n.t("Town  ·  Available to all characters"),MUTED,14,HORIZONTAL_ALIGNMENT_RIGHT)
	_card.draw_line(Vector2(558,64),Vector2(558,423),EDGE)
	for side in 2:
		var x := 30+side*545
		var title := _game.player.player_name if side == 0 else _store.tabs.title(_bar.active)
		_line(x,120,239,title+"    ·    "+I18n.num(_results[side].size()),SKY if side == 0 else GOLD,18)
		_line(x+334,119,89,"%d / %d" % [_pages[side]+1,_last(side)+1],TEXT,15,HORIZONTAL_ALIGNMENT_CENTER)
	_card.draw_line(Vector2(28,431),Vector2(1088,431),EDGE)
	_card.draw_line(Vector2(28,553),Vector2(1088,553),EDGE)
	if not _store.ready:
		_line(53,477,1010,I18n.t("Storage unavailable. Reopen it to retry. Your items are protected."),BAD,18,HORIZONTAL_ALIGNMENT_CENTER)
	elif _piece != null:
		_details()
	else:
		UiKit.draw_compass(_card,Vector2(558,469),15,GOLD)
		_line(45,500,1026,I18n.t("Select a backpack item to store, or a stored item to take."),MUTED,17,HORIZONTAL_ALIGNMENT_CENTER)
	var note := _status
	var tint := _tone
	if note.is_empty():
		note = I18n.t("Equipped and quick-bar items stay on this character.")
		if _piece != null:
			if not SharedChest.can_receive(_game.player.inventory,_piece):
				note = I18n.t("This character must unlock the imprint before taking this item.")
				tint = BAD
			elif _count > 1:
				note = I18n.f("Available  ·  %s",[str(_count)])
			elif _side == 0 and _in_setup():
				note = I18n.t("A battle setup uses this item. Take it back before switching setups.")
				tint = BAD
			else:
				note = I18n.t("Equipment keeps its rolls, upgrades and sockets.")
	if _move.visible and _piece != null and _count == 1 and tint != BAD:
		note = I18n.f("Filed under %s",[_store.tabs.title(_store.tabs.of(_selected))])
	var w := 222 if _move.visible else 405 if _piece != null else 806
	if _move.visible and tint == BAD:
		_line(616,579,230,note,tint,13)
	else:
		_line(31,579,w,note,tint,15)

func _in_setup() -> bool:
	if _piece.uid != "":
		for i in BattleKits.COUNT:
			var entry: Dictionary = _game.player.kits.entry(i).get("gear",{}).get(_piece.def.slot,{})
			if entry.get("uid") == _piece.uid:
				return true
	return false

func _details() -> void:
	var def := _piece.def
	var icon := RealmArt.item_icon(def)
	if icon != null:
		_card.draw_texture_rect(icon,Rect2(39,456,68,68),false)
	_line(121,445,383,_piece.prefix()+GearDB.rolled_name(_piece),ItemDB.rarity_color(def.rarity).lightened(0.28),18)
	var detail := ItemDB.type_name(def)
	if def.type == ItemDef.Type.EQUIPMENT:
		detail = "Lv.%d   ·   %s" % [def.level,I18n.t(ItemDB.slot_name(def.slot))]
		if _piece.quality > 0:
			detail += "   ·   "+I18n.f("Base quality %d%%",[_piece.quality])
	_line(121,477,378,detail,TEXT,15)
	_line(121,511,378,_game.player.loot_filter.reason(_piece,_game.player.class_id),GOLD,14)
	var lines := PackedStringArray()
	for line in _piece.affixes:
		lines.append(GearDB.affix_line_text(line,_game.player.class_id))
	if not _piece.sockets.is_empty():
		lines.append(I18n.f("%d sockets",[_piece.sockets.size()]))
		for id: String in _piece.sockets:
			lines.append(I18n.t(ItemDB.item(id).display_name) if id != "" else "—")
	if lines.is_empty():
		lines.append(I18n.t(def.desc))
		lines.append(CatalogInfo._stats(def.stats))
	for i in mini(6,lines.size()):
		var col := 1 if i >= 3 else 0
		_line(536+col*278,449+(i%3)*31,264 if lines.size() > 3 else 540,lines[i],TEXT,15)

func _draw_item(b: Button, side: int, i: int) -> void:
	if _game == null:
		return
	var ref := _ref(side,i)
	var stack := _inventory(side).stack_at(ref) if ref != null else null
	var edge := Color("504554")
	var face := Color("191823")
	var chosen := _side == side and ref != null and _selected != null and ref.is_same(_selected)
	if stack != null:
		edge = ItemDB.rarity_color(stack.def.rarity).lerp(EDGE,0.43)
		face = face.lerp(edge,0.17)
	if chosen or b.is_hovered() and stack != null:
		edge = LIGHT if chosen else GOLD
		face = Color("453346")
	var border := BattleTrim.bevel(Rect2(1,1,78,59),6)
	b.draw_colored_polygon(border,face)
	BattleTrim.line(b,border,edge,2.0 if chosen else 1.0)
	if stack == null:
		b.draw_circle(Vector2(40,30),1.5,Color("443d48"))
		return
	var icon := RealmArt.item_icon(stack.def)
	if icon != null:
		b.draw_texture_rect(icon,Rect2(16,6,48,48),false)
	if stack.plus > 0:
		BattleTrim.text(b,Rect2(3,4,42,18),stack.prefix(),12,LIGHT,HORIZONTAL_ALIGNMENT_LEFT)
	if stack.count > 1:
		var n := str(stack.count)
		if n.length() > 8:
			n = n.left(6)+"…"
		BattleTrim.text(b,Rect2(5,38,69,20),n,14,TEXT,HORIZONTAL_ALIGNMENT_RIGHT)
	if not _game.player.loot_filter.reason(stack,_game.player.class_id).is_empty():
		UiKit.draw_compass(b,Vector2(67,13),7,GOLD)
	if stack.favorite:
		ItemSlot.draw_favorite(b,Vector2(67,47))
	if side == 1 and _bar.active == VaultTabs.ALL:
		var key := _store.tabs.of(ref)
		if key != "":
			b.draw_line(Vector2(6,12),Vector2(6,48),VaultTabs.COLORS[_store.tabs.tone(key)],3)
