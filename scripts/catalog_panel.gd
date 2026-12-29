class_name CatalogPanel
extends Control
## 世界地图上层。查阅不改地图选择，只有“定位”会回到选关处。
signal locate(stage: String, tier: int)
signal refreshed
var from_search := false
const PAGE := 7
const GOLD := RunePanel.GOLD
const SEA := RunePanel.GREEN
const TEXT := RunePanel.IVORY
const FAINT := RunePanel.FAINT
const LINE := RunePanel.LINE
const INK := RunePanel.INK
const ROSE := RunePanel.ROSE
const LEFT := HORIZONTAL_ALIGNMENT_LEFT
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT

var book := GearCatalog.new()
var page := 0
var mode := 0
var tab := 0
var _hover := -1
var _search := LineEdit.new()
var _slot := OptionButton.new()
var _modes: Array[Button] = []
var _tabs: Array[Button] = []
var _tiers: Array[Button] = []
var _back: Button
var _resume: Button
var _star: Button
var _track: Button
var _go: Button
var _prev: Button
var _next: Button
var _routes := OptionButton.new()
var _notes := RichTextLabel.new()

func _init() -> void:
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_back = _button(1086, 31, 138, hide)
	_resume = _button(895, 31, 178, _jump)
	_place(_search, Rect2(55, 99, 277, 36))
	_search.clear_button_enabled = true
	_search.max_length = 52
	_search.add_theme_font_size_override("font_size", 16)
	_search.text_changed.connect(func(_q: String): _filter())
	_search.text_submitted.connect(func(_q: String): _search.release_focus())
	WardrobeTrim.button(_slot)
	_slot.fit_to_longest_item = false
	_slot.focus_mode = FOCUS_NONE
	_place(_slot, Rect2(342, 99, 145, 36))
	_slot.item_selected.connect(func(_i: int): _filter())
	for i in 4:
		_modes.append(_button(55 + i * 110, 145, 102, _set_mode.bind(i), true))
	_prev = _button(55, 636, 54, _turn.bind(-1))
	_next = _button(432, 636, 54, _turn.bind(1))
	_star = _button(1098, 109, 112, _favorite)
	for i in 3:
		_tabs.append(_button(546 + i * 150, 184, 142, _tab.bind(i), true))
	_place(_notes, Rect2(551, 234, 661, 141))
	_notes.add_theme_font_override("normal_font", UiKit.font())
	_notes.add_theme_font_size_override("normal_font_size", 16)
	_notes.add_theme_color_override("default_color", TEXT)
	_notes.add_theme_constant_override("line_separation", 4)
	_notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	WardrobeTrim.button(_routes)
	_routes.fit_to_longest_item = false
	_routes.focus_mode = FOCUS_NONE
	_place(_routes, Rect2(1021,184,191,35))
	_routes.item_selected.connect(_route)
	for i in WorldDB.difficulty_count():
		_tiers.append(_button(546 + i * 113, 515, 105, _tier.bind(i), true))
	_track = _button(920, 625, 132, _toggle)
	_go = _button(1064, 625, 145, _locate)
	QuestTrim.primary(_go)

func _place(c: Control, rect: Rect2) -> void:
	c.position = rect.position
	c.size = rect.size
	add_child(c)

func _button(x: int, y: int, width: int, callback: Callable, toggle := false) -> Button:
	var b := UiKit.button("")
	WardrobeTrim.button(b)
	b.toggle_mode = toggle
	b.add_theme_font_size_override("font_size", 15)
	b.pressed.connect(callback)
	_place(b, Rect2(x, y, width, 35))
	return b

func open(host: Game, id := "", stage := "", difficulty := -1) -> void:
	book.prepare(host)
	_translate()
	if id == "":
		id = host.goals.target.get("id", BossTrophyDB.item_for(WorldDB.areas()[0].dungeons[0].id))
	show()
	_reset(id, stage, difficulty)

func _translate() -> void:
	_back.text = I18n.t("Back to results") if from_search else I18n.t("Back to map")
	_resume.text = I18n.t("View tracked gear")
	_search.placeholder_text = I18n.t("Name, skill or effect")
	_slot.clear()
	_slot.add_item(I18n.t("All slots"))
	for entry: Dictionary in ItemDB.slots():
		_slot.add_item(I18n.t(entry.name))
	var filters := [I18n.t("All gear"), I18n.t("Favorites"), I18n.t("Not owned"), I18n.t("Class gear")]
	for i in filters.size():
		_modes[i].text = filters[i]
	var headings := [I18n.t("Gear effects"), I18n.t("Affix ranges"), I18n.t("Sources")]
	for i in headings.size():
		_tabs[i].text = headings[i]
	_prev.text = "‹"
	_next.text = "›"
	_go.text = I18n.t("Locate on map")

func retranslate() -> void:
	if not visible:
		return
	var keep := _slot.selected
	book.prepare(book.game)
	_translate()
	_slot.select(keep)
	_filter(book.item)

func _reset(id: String, stage := "", difficulty := -1) -> void:
	_search.clear()
	_slot.select(0)
	mode = 0
	tab = 0
	_filter(ItemDB.item(id), stage, difficulty)

func _jump() -> void:
	_reset(book.game.goals.target.id)

func _filter(keep: ItemDef = null, stage := "", difficulty := -1) -> void:
	var slot: String = ItemDB.slots()[_slot.selected - 1].id if _slot.selected > 0 else ""
	book.filter(_search.text, slot, mode)
	page = 0
	if keep != null and keep in book.results:
		page = floori(float(book.results.find(keep)) / PAGE)
		book.choose(keep, stage, difficulty)
	else:
		book.choose(null if book.results.is_empty() else book.results[0])
	_sync()

func _turn(step: int) -> void:
	var target := page + step
	if target >= 0 and target * PAGE < book.results.size():
		page = target
		book.choose(book.results[page * PAGE])
		_sync()

func _set_mode(value: int) -> void:
	mode = value
	_filter()

func _tab(value: int) -> void:
	tab = value
	_sync()

func _route(index: int) -> void:
	book.select_route(index)
	_sync()

func _tier(value: int) -> void:
	book.tier = value
	_sync()

func _favorite() -> void:
	book.game.goals.toggle(book.item.id, book.game.player.class_id)
	if mode == 1:
		_filter()
	else:
		_sync()

func _toggle() -> void:
	book.toggle_track()
	_sync()
	refreshed.emit()

func _locate() -> void:
	locate.emit(book.route().stage, book.tier)

func _sync() -> void:
	_hover = -1
	var g := book.game.goals
	var has := book.item != null
	var routes := book.sources.size()
	_resume.visible = not g.target.is_empty()
	_prev.disabled = page == 0
	_next.disabled = (page + 1) * PAGE >= book.results.size()
	for i in _modes.size():
		_modes[i].set_pressed_no_signal(mode == i)
	for i in _tabs.size():
		_tabs[i].visible = has
		_tabs[i].set_pressed_no_signal(tab == i)
	for i in _tiers.size():
		var b := _tiers[i]
		b.visible = routes > 0
		if b.visible:
			var diff := WorldDB.difficulty(i)
			b.text = I18n.t(diff.display_name)
			b.disabled = book.route().tiers[i].is_empty()
			b.tooltip_text = I18n.t("Outside the drop level range") if b.disabled else ""
			b.set_pressed_no_signal(i == book.tier)
	_routes.visible = routes > 1
	_routes.clear()
	if _routes.visible:
		for r: Dictionary in book.sources:
			var stage := WorldDB.dungeon(r.stage)
			var prefix := I18n.t("Available now") if book.reachable(r) else I18n.t("Locked")
			_routes.add_item(prefix + "   ·   " + I18n.t(stage.display_name))
		_routes.select(book.source)
		_routes.text = I18n.f("Route  %d / %d", [book.source + 1, routes])
	_star.visible = has
	_go.visible = routes > 0
	_go.disabled = from_search and not book.game.can_open_world_map()
	_go.tooltip_text = I18n.t("Locate after clearing the dungeon.") if _go.disabled else ""
	_track.visible = routes > 0
	_star.text = I18n.t("Unfavorite") if has and book.item.id in g.stars else I18n.t("Favorite")
	_track.text = I18n.t("Stop tracking") if book.active() else I18n.t("Track route")
	_track.tooltip_text = I18n.t("Changing or stopping a route resets its counters.") if _resume.visible else ""
	_notes.clear()
	var lines := book.notes(tab)
	for i in lines.size():
		_notes.push_color(TEXT if i == 0 else SEA if tab == 1 else FAINT)
		_notes.add_text(lines[i] + "\n")
		_notes.pop()
	_notes.scroll_to_line(0)
	queue_redraw()

func row(index: int) -> Rect2:
	return Rect2(55, 192 + index * 62, 432, 57)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var over := -1
		for i in PAGE:
			if row(i).has_point(event.position):
				over = i
		if over != _hover:
			_hover = over
			queue_redraw()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			for i in PAGE:
				var at := page * PAGE + i
				if row(i).has_point(event.position) and at < book.results.size():
					_search.release_focus()
					book.choose(book.results[at])
					_sync()
					break
		elif event.position.x < 505 and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_turn(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		accept_event()

func _plate(r: Rect2, bg: Color, edge: Color, width := 1.0) -> void:
	var path := BattleTrim.bevel(r, 6)
	draw_colored_polygon(path, bg)
	BattleTrim.line(self, path, edge, width)

func _text(x: float, y: float, w: float, value: String, px: int, ink: Color, align := LEFT) -> void:
	BattleTrim.text(self, Rect2(x, y - 13, w, 26), value, px, ink, align)

func _icon(def: ItemDef, r: Rect2) -> void:
	var tint := ItemDB.rarity_color(def.rarity)
	_plate(r, INK.lerp(tint, 0.16), tint.lightened(0.21), 1.5)
	var art := RealmArt.item_icon(def)
	if art != null:
		draw_texture_rect(art, r.grow(-3), false)

func _draw() -> void:
	if book.game == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("080917", 0.94))
	_plate(Rect2(22, 16, 1236, 688), Color("151525"), WardrobeTrim.GOLD, 1.8)
	_plate(Rect2(38, 83, 466, 602), Color("1e1c30"), LINE)
	_plate(Rect2(522, 83, 718, 602), Color("201d30"), LINE)
	var g := book.game.goals
	_text(53, 48, 205, I18n.t("Gear catalog"), 27, GOLD)
	var summary := I18n.f("%s  ·  Shared & class gear", [I18n.t(JobDB.def(book.game.player.class_id).display_name)])
	if not g.target.is_empty():
		var t := g.target
		summary = I18n.t(ItemDB.item(t.id).display_name) + "    /    " + I18n.f("Clears %d   ·   Picked up %d   ·   Redeemed %d", [t.clears, t.picked, t.redeemed])
	_text(272, 49, 605, summary, 16, SEA if not g.target.is_empty() else FAINT)
	for i in PAGE:
		var at := page * PAGE + i
		if at >= book.results.size():
			break
		var def := book.results[at]
		var r := row(i)
		var selected := def == book.item
		_plate(r, Color("46323a") if selected else Color("322c40") if i == _hover else INK, GOLD if selected else LINE, 1.6 if selected else 1.0)
		_icon(def, Rect2(64, r.position.y + 6, 45, 45))
		var mark := "★  " if def.id in g.stars else ""
		_text(121, r.position.y + 17, 276, mark + I18n.t(def.display_name), 17, ItemDB.rarity_color(def.rarity).lightened(0.37))
		_text(121, r.position.y + 40, 250, I18n.t(ItemDB.slot_name(def.slot)) + "   ·   " + book.label(def), 14, FAINT)
		var count := book.owned(def)
		_text(398, r.position.y + 17, 76, I18n.f("Lv.%d", [def.level]), 14, GOLD, RIGHT)
		if g.target.get("id") == def.id:
			_text(365, r.position.y + 40, 109, I18n.t("Tracking"), 14, SEA, RIGHT)
		elif count > 0:
			_text(368, r.position.y + 40, 106, I18n.f("Owned  %s", [I18n.num(count)]), 14, SEA, RIGHT)
	var n := book.results.size()
	_text(115, 653, 311, I18n.f("%d items   ·   %d / %d", [n, 0 if n == 0 else page + 1, ceili(float(n) / PAGE)]), 16, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	if book.item == null:
		_text(565, 350, 620, I18n.t("No matching gear"), 23, TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		var hint := I18n.t("Favorite gear to find it here.") if mode == 1 and g.stars.is_empty() else I18n.t("Try another slot or clear the search.")
		_text(565, 390, 620, hint, 17, FAINT, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var item := book.item
	_icon(item, Rect2(546, 101, 67, 67))
	_text(631, 116, 453, I18n.t(item.display_name), 23, ItemDB.rarity_color(item.rarity).lightened(0.38))
	var pieces := [I18n.f("Lv.%d", [item.level]), I18n.t(ItemDB.rarity_name(item.rarity)), I18n.t(ItemDB.slot_name(item.slot)), I18n.f("Owned  %s", [I18n.num(book.owned(item))])]
	if item.attune != "":
		pieces.append(I18n.t(JobDB.def(item.attune).display_name))
	_text(631, 151, 453, "   ·   ".join(pieces), 15, FAINT)
	if book.sources.is_empty():
		_text(550, 415, 646, I18n.t("Other sources"), 19, GOLD)
		var lines := CatalogInfo.outside(item, book.game.player.class_id)
		if lines.is_empty():
			lines.append(I18n.t("No known source for this class."))
		for i in mini(6, lines.size()):
			_text(550, 456 + i * 32, 645, lines[i], 16, TEXT)
		return
	_draw_source()

func _draw_source() -> void:
	var route := book.route()
	var d := book.dungeon()
	var area := WorldDB.area_of(d.id)
	var diff := WorldDB.difficulty(book.tier)
	var odds: Dictionary = route.tiers[book.tier]
	var r := Rect2(546, 385, 666, 117)
	var rim := BattleTrim.bevel(r, 6)
	var image := RealmArt.crop(RealmArt.room(area.id, "normal", d.id))
	QuestChart.photo(self, image, r, Color.WHITE)
	var dark := Color("10101e", 0.96)
	var light := Color("10101e", 0.32)
	draw_polygon(rim, PackedColorArray([dark, light, light, light, light, dark, dark, dark]))
	BattleTrim.line(self, rim, WardrobeTrim.GOLD)
	var boss := RealmArt.crop(RealmArt.enemy(area.id, d.boss, d.id))
	if boss != null and odds.boss != 0.0:
		var extent := boss.get_size() * minf(154.0 / boss.get_width(), 111.0 / boss.get_height())
		draw_texture_rect(boss, Rect2(Vector2(1122, 443) - extent * 0.5, extent), false)
	_text(565, 406, 447, I18n.t(GearCatalog.KINDS[route.kind]) + "    /    " + I18n.t(area.display_name), 16, GOLD)
	_text(565, 442, 451, I18n.t(d.display_name), 23, TEXT)
	var rates := PackedStringArray()
	for rank: String in ["normal", "elite", "boss"]:
		if odds[rank] != 0.0:
			rates.append(GearCatalog.rank_name(rank) + " " + GearCatalog.rate(odds[rank]))
	_text(565, 478, 440, "     ·     ".join(rates), 17, SEA)
	_text(997, 532, 213, I18n.f("Monster Lv.%d", [d.monster_level(diff)]), 16, FAINT, RIGHT)
	var notice := I18n.t("Chance per kill. See Sources for individual foes.")
	if route.kind == "target":
		notice = I18n.f("Seals %d/%d", [book.game.player.inventory.count_of(HuntDB.SEAL), HuntDB.price(book.item.id)]) + "    ·    " + I18n.f("Boss +%d", [HuntDB.rates(book.tier).seals]) + "    ·    " + I18n.t("Redeem on an unlocked dungeon.")
	elif book.tier >= 2 and route.kind in ["single", "trophy"]:
		notice = I18n.t("Dropped gear · first affix at maximum." if book.tier >= 3 else "Dropped gear · first affix in upper half.")
	_text(548, 580, 663, notice, 16, SEA if route.kind == "target" else FAINT)
	draw_line(Vector2(546, 607), Vector2(1210, 607), LINE)
	var status := I18n.t("Tracking") if book.active() else I18n.t("Available now")
	var locked := not book.game.dungeon_unlocked(d) or not book.game.is_unlocked(d, diff)
	if not book.game.dungeon_unlocked(d):
		status = WorldMapUI._lock_text(book.game.unlock_state(d))
	elif not book.game.is_unlocked(d, diff):
		status = I18n.f("clear %s first", [I18n.t(WorldDB.difficulty(book.tier - 1).display_name)])
	_text(548, 642, 355, status, 16, ROSE if locked else SEA)
