class_name TrainingUI
extends CanvasLayer
## 城里只露入口。练习中的小表不遮脚下，展开设置和回看时暂停对练，物品说明复用背包提示框。
const GOLD := WardrobeTrim.LIGHT
const SEA := Color("83e4d5")
const DIM := WardrobeTrim.MUTED
const PAPER := WardrobeTrim.TEXT
const PAGE := 12
const ROWS := 6
var game: Game
var hall: TrainingGround
var items: CanvasLayer
var _entry: Button
var _bar: Control
var _summary: Label
var _value: Label
var _counts: Label
var _sheet: ColorRect
var _page: Control
var _tab := 0
var _slot := "weapon"
var _index := 0
var _detail := 0
var _locale := ""

func bind_game(host: Game, bag: CanvasLayer) -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	game = host
	items = bag
	game.transition_started.connect(close)
	game.place_changed.connect(_arrive)
	_arrive(game.place)

func _arrive(place: Node) -> void:
	hall = place as TrainingGround
	_tab = 0
	_index = 0
	_slot = str(ItemDB.slots()[0].id)
	_build()

func _build() -> void:
	_locale = I18n.current()
	if _entry != null:
		_entry.queue_free()
		_bar.queue_free()
	_entry = _button(self, Rect2(1038, 560, 148, 42), I18n.t("Training Hall"), game.enter_training)
	_entry.name = "Practice"
	_entry.add_theme_font_size_override("font_size", 17)
	_entry.add_theme_color_override("font_color", GOLD)
	_bar = Control.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	_entry.hide()
	_bar.hide()
	if hall == null:
		return
	_panel(_bar, Rect2(388, 14, 554, 86))
	var names := _tabs()
	for i in names.size():
		_button(_bar, Rect2(402 + 106*i, 25, 100, 34), names[i], open.bind(i))
	_button(_bar, Rect2(720, 25, 105, 34), SkillDB.action_key("reset") + "  " + I18n.t("Reset"), hall.restart)
	_button(_bar, Rect2(831, 25, 97, 34), SkillDB.action_key("back_to_town") + "  " + I18n.t("Back to town"), game.enter_town)
	_summary = _label(_bar, Rect2(400, 62, 530, 24), "", DIM)
	_panel(_bar, Rect2(965, 14, 298, 86))
	_value = _label(_bar, Rect2(975, 23, 278, 33), "", GOLD, 20)
	_counts = _label(_bar, Rect2(975, 58, 278, 27), "", SEA)
	_refresh()

func _process(_delta: float) -> void:
	if hall == null and not game.place is PlaceMap:
		return
	if _locale != I18n.current():
		_build()
	var free := _sheet == null and not game.transitioning and not game.world_map_open and not game.menu_open and game.shop == null and game.dialog_npc == null and UiWindow.open_rects().is_empty()
	_entry.visible = free and game.place is PlaceMap and game.can_open_shop()
	_bar.visible = free and hall != null
	if _bar.visible:
		_refresh()
	if _sheet != null and items._external != null:
		items._place_tooltip()

func _refresh() -> void:
	var r := hall.report
	_summary.text = "   ·   ".join([_monster_name(hall.target), _formations()[hall.formation], _modes()[int(hall.active)], I18n.t("Practice changes are reverted on exit.")])
	_value.text = I18n.f("Damage  %s", [I18n.num(r.total)])
	_counts.text = I18n.f("%s DPS   ·   Best combo  %s", [I18n.num(r.dps()), I18n.num(r.best)])

func _input(event: InputEvent) -> void:
	if hall == null:
		return
	if _sheet == null:
		# 关好背包或技能编辑窗口再重置、退出，别让拿在手上的临时物品跨场地。
		var leaving := event.is_action_pressed("back_to_town") or event.is_action_pressed("reset")
		if event.is_action_pressed("toggle_quests") or (leaving and not UiWindow.open_rects().is_empty()):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse:
		items._mouse = event.position
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func _exit_tree() -> void:
	if _sheet != null:
		get_tree().paused = false

func close() -> void:
	if _sheet != null:
		items.hide_item_tooltip()
		_sheet.queue_free()
		_sheet = null
		_page = null
		get_tree().paused = false

func open(tab: int) -> void:
	if hall == null or game.transitioning or game.menu_open:
		return
	_tab = tab
	_detail = 0
	if _sheet == null:
		if get_tree().paused:
			return
		_sheet = ColorRect.new()
		_sheet.color = Color(0.06, 0.04, 0.12, 0.65)
		_sheet.size = Vector2(1280, 720)
		add_child(_sheet)
		get_tree().paused = true
	_redraw()

func _redraw() -> void:
	items.hide_item_tooltip()
	if _page != null:
		_page.hide()
		_page.queue_free()
	_page = Control.new()
	_page.position = Vector2(191, 92)
	_page.size = Vector2(898, 536)
	_sheet.add_child(_page)
	_panel(_page, Rect2(Vector2.ZERO, _page.size))
	_label(_page, Rect2(35, 18, 188, 42), I18n.t("Training Hall"), GOLD, 23, HORIZONTAL_ALIGNMENT_LEFT)
	var tabs := _tabs()
	for i in tabs.size():
		_button(_page, Rect2(242 + 141*i, 22, 132, 36), tabs[i], open.bind(i), i == _tab)
	_button(_page, Rect2(763, 22, 103, 36), I18n.t("Close"), close)
	_line(75)
	match _tab:
		0: _settings()
		1: _rack()
		2: _details()

func _tabs() -> Array:
	return [I18n.t("Practice setup"), I18n.t("Try gear"), I18n.t("Breakdown")]

func _monster_name(i: int) -> String:
	var id: String = hall.cfg.targets[i]
	return I18n.t(RealmArt.enemy(hall.room._art_area, id, "").get("name", MonsterDB.monster(id).display_name))

func _formations() -> Array:
	return [I18n.t("Single foe"), I18n.t("Row of 3"), I18n.t("Staggered 3"), I18n.t("Group of 5")]

func _modes() -> Array:
	return [I18n.t("Stand still"), I18n.t("Fight back")]

func _settings() -> void:
	var names := []
	for i in hall.cfg.targets.size():
		names.append(_monster_name(i))
	_choices(97, I18n.t("Opponent"), names, hall.target, "target")
	_choices(195, I18n.t("Formation"), _formations(), hall.formation, "formation")
	_choices(247, I18n.t("Behavior"), _modes(), int(hall.active), "active")
	_choices(299, I18n.t("Hit reaction"), [I18n.t("Can flinch"), I18n.t("Super armor")], int(hall.armor), "armor")
	_choices(351, I18n.t("Target HP"), [I18n.t("Normal HP"), I18n.f("%s HP", [I18n.num(hall.cfg.endurance)])], int(hall.durable), "durable")
	_line(413)
	_label(_page, Rect2(35, 423, 828, 32), I18n.f("Lv.%s foes respawn in %ss. Changes restart practice. No loot or XP.", [I18n.num(hall.p.level), I18n.num(hall.cfg.respawn, 1)]), DIM, 15)
	_label(_page, Rect2(35, 465, 540, 39), I18n.t("Borrow all unlearned active skills at Lv.1 until you leave."), SEA, 15, HORIZONTAL_ALIGNMENT_LEFT)
	_button(_page, Rect2(624, 465, 239, 39), I18n.t("Borrow skills and assign"), _lend)

func _lend() -> void:
	hall.lend_skills()
	close()
	get_parent().skills_ui.toggle_window()

func _choices(y: int, title: String, options: Array, selected: int, key: String) -> void:
	_label(_page, Rect2(37, y, 138, 38), title, GOLD, 17, HORIZONTAL_ALIGNMENT_LEFT)
	var cols := mini(4, options.size())
	var w := floori(688.0 / cols)
	for i in options.size():
		var area := Rect2(183 + i%cols*w, y + floori(float(i)/cols)*46, w-8, 38)
		_button(_page, area, options[i], _set_choice.bind(key, i), i == selected)

func _set_choice(key: String, i: int) -> void:
	if int(hall.get(key)) == i:
		return
	if key in ["formation", "target"]:
		hall.set(key, i)
	else:
		hall.set(key, bool(i))
	hall.restart()
	_redraw()

func _rack() -> void:
	var slots := ItemDB.slots()
	for i in slots.size():
		var id: String = slots[i].id
		var area := Rect2(34 + i%7*120, 92 + floori(i/7.0)*37, 112, 32)
		_button(_page, area, I18n.t(ItemDB.slot_name(id)), _select.bind(id, 0), _slot == id)
	var gear := hall.rack(_slot)
	var current: ItemStack = hall.p.inventory.equipped.get(_slot)
	var pages := maxi(1, ceili(float(gear.size()) / PAGE))
	for i in mini(PAGE, gear.size() - _index*PAGE):
		var def := gear[_index*PAGE + i]
		var area := Rect2(34 + i%3*280, 181 + floori(i/3.0)*55, 272, 48)
		var worn := current != null and current.def == def
		var b := _button(_page, area, I18n.t(def.display_name), _wear.bind(def), worn)
		b.icon = RealmArt.item_icon(def)
		b.expand_icon = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.mouse_entered.connect(_inspect.bind(def))
		b.mouse_exited.connect(items.hide_item_tooltip)
	if gear.is_empty():
		_label(_page, Rect2(36, 249, 826, 54), I18n.t("No compatible gear in this slot."), DIM)
	_button(_page, Rect2(34, 411, 191, 36), I18n.t("Restore inventory"), _restore)
	_pager(410, _index, pages, _select.bind(_slot, _index-1), _select.bind(_slot, _index+1))
	_line(462)
	_label(_page, Rect2(36, 475, 826, 34), I18n.t("Hover for effects. Click to try base gear at any level. Your original inventory returns on exit."), SEA, 15)

func _select(id: String, page: int) -> void:
	_slot = id
	_index = page
	_redraw()

func _inspect(def: ItemDef) -> void:
	items.show_item_tooltip(def, "", "", ItemStack.new(def), PackedStringArray(), false, layer)

func _wear(def: ItemDef) -> void:
	hall.try_on(_slot, def)
	_redraw()

func _restore() -> void:
	hall.restore_gear()
	_redraw()

func _details() -> void:
	var r := hall.report
	var prev := hall.previous
	var titles := [I18n.t("Total damage"), I18n.t("Damage / sec"), I18n.t("Direct hits"), I18n.t("Best combo"), I18n.t("Seconds")]
	for i in titles.size():
		_label(_page, Rect2(176 + 136*i, 89, 136, 24), titles[i], DIM)
	_metrics(117, I18n.t("This round"), r, GOLD)
	_metrics(154, I18n.t("Last round"), prev, SEA)
	_line(200)
	_label(_page, Rect2(36, 210, 826, 26), I18n.t("Damage sources"), GOLD, 16, HORIZONTAL_ALIGNMENT_LEFT)
	var keys := r.ordered()
	for key: String in prev.ordered():
		if not r.sources.has(key):
			keys.append(key)
	var pages := maxi(1, ceili(float(keys.size()) / ROWS))
	if pages > 1:
		_pager(205, _detail, pages, _show_detail.bind(_detail-1), _show_detail.bind(_detail+1))
	if keys.is_empty():
		_label(_page, Rect2(36, 302, 826, 58), I18n.t("Strike a foe to record damage. Reset to keep the result for comparison."), PAPER, 17)
	for i in mini(ROWS, keys.size()-_detail*ROWS):
		var key: String = keys[_detail*ROWS + i]
		var damage := int(r.sources.get(key, 0))
		var old := int(prev.sources.get(key, 0))
		var y := 249 + 34*i
		var share := float(damage) / maxi(1, r.total)
		_label(_page, Rect2(36, y, 182, 26), TrainingReport.title(key), PAPER, 15, HORIZONTAL_ALIGNMENT_LEFT)
		_strip(Rect2(222, y+9, 296, 9), Color("3e3643"))
		_strip(Rect2(222, y+9, share*296, 9), WardrobeTrim.GOLD)
		_label(_page, Rect2(522, y, 84, 26), I18n.num(share*100, 1) + "%", DIM)
		_label(_page, Rect2(606, y, 112, 26), I18n.num(damage), GOLD, 15, HORIZONTAL_ALIGNMENT_RIGHT)
		_label(_page, Rect2(733, y, 127, 26), I18n.num(old), SEA, 15, HORIZONTAL_ALIGNMENT_RIGHT)
	_line(462)
	_label(_page, Rect2(36, 475, 826, 34), I18n.t("DPS spans first to last hit, minimum 1s. Gold is current damage. Green is the last nonempty round."), DIM, 14)

func _metrics(y: int, title: String, r: TrainingReport, color: Color) -> void:
	_label(_page, Rect2(36, y, 135, 32), title, color, 16, HORIZONTAL_ALIGNMENT_LEFT)
	var stats := [r.total, r.dps(), r.hits, r.best, r.elapsed]
	for i in stats.size():
		_label(_page, Rect2(176 + 136*i, y, 136, 32), I18n.num(stats[i], 1 if i == 4 else 0), color, 19)

func _show_detail(page: int) -> void:
	_detail = page
	_redraw()

func _pager(y: int, page: int, pages: int, back: Callable, forward: Callable) -> void:
	_button(_page, Rect2(648, y, 54, 36), "‹", back).disabled = page == 0
	_label(_page, Rect2(704, y, 104, 36), "%d  /  %d" % [page+1, pages], GOLD, 16)
	_button(_page, Rect2(810, y, 54, 36), "›", forward).disabled = page+1 == pages

func _panel(parent: Node, rect: Rect2) -> void:
	var c := PanelContainer.new()
	c.position = rect.position
	c.size = rect.size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	WardrobeTrim.panel(c)
	parent.add_child(c)

func _line(y: int) -> void:
	_strip(Rect2(33, y, 832, 1), WardrobeTrim.EDGE)

func _strip(rect: Rect2, tint: Color) -> void:
	var c := ColorRect.new()
	c.color = tint
	c.position = rect.position
	c.size = rect.size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(c)

func _label(parent: Node, rect: Rect2, value: String, color: Color, px := 14, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := UiKit.label(value, color, px)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = rect.position
	l.size = rect.size
	parent.add_child(l)
	return l

func _button(parent: Node, rect: Rect2, value: String, action: Callable, selected := false) -> Button:
	var b := UiKit.button(value)
	WardrobeTrim.button(b)
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.position = rect.position
	b.size = rect.size
	if selected:
		b.add_theme_stylebox_override("normal", b.get_theme_stylebox("pressed"))
		b.add_theme_color_override("font_color", GOLD)
	b.pressed.connect(action)
	parent.add_child(b)
	return b
