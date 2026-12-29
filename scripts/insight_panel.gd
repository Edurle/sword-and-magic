class_name InsightPanel
extends ColorRect
## 纯预览。比较当前穿戴与整包内同一部位的候选，始终按实例定位，绝不试穿后再换回。
## 同部位清单只在打开或背包变动后重建，技能、机制分页不重算。装备离开背包即关窗。
signal closed

const CARD := Vector2(1116, 626)
const PAGE := 6
const LEFT := ["atk", "matk", "crit", "mcrit", "mp", "basic"]
const RIGHT := ["hp", "def", "mdef", "reduction", "physical_ehp", "magic_ehp"]
const PERCENT := ["crit", "mcrit", "reduction"]
const GOLD := WardrobeTrim.GOLD
const LIGHT := WardrobeTrim.LIGHT
const MUTED := WardrobeTrim.MUTED
const TEXT := WardrobeTrim.TEXT
const GOOD := Color("99e6c3")
const BAD := Color("ffa68d")
const BLUE := Color("9dd6ff")
const MID := HORIZONTAL_ALIGNMENT_CENTER
const END := HORIZONTAL_ALIGNMENT_RIGHT

var _player: Player
var _piece: ItemStack
var _current: ItemStack
var _items: Array[ItemStack] = []
var _revision := -1
var _index := 0
var _tab := 0
var _page := 0
var _pages := 1
var _result := {}
var _effects: Array[Array] = []
var _card := Control.new()
var _tabs: Array[Button] = []
var _back: Button
var _prev: Button
var _next: Button
var _less: Button
var _more: Button

func _init() -> void:
	hide()
	color = Color("0e0c19", 0.80)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _button(rect: Rect2, callback: Callable, caption := "") -> Button:
	var b := UiKit.button(caption)
	WardrobeTrim.button(b)
	b.position = rect.position
	b.size = rect.size
	b.pressed.connect(callback)
	_card.add_child(b)
	return b

func _ready() -> void:
	add_child(_card)
	_card.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_card.size = CARD
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_card.draw.connect(_draw_card)
	for i in 3:
		var b := _button(Rect2(360 + i * 194, 11, 186, 31), select_tab.bind(i))
		b.toggle_mode = true
		_tabs.append(b)
	_back = _button(Rect2(988, 11, 103, 31), close)
	_prev = _button(Rect2(943, 69, 37, 29), choose.bind(-1), "‹")
	_next = _button(Rect2(1042, 69, 37, 29), choose.bind(1), "›")
	_less = _button(Rect2(920, 566, 48, 34), turn.bind(-1), "‹")
	_more = _button(Rect2(1043, 566, 48, 34), turn.bind(1), "›")

func open(player: Player, piece: ItemStack) -> void:
	if player == null or piece == null or piece.def == null or piece.def.type != ItemDef.Type.EQUIPMENT:
		close()
		return
	_player = player
	_piece = piece
	_revision = -1
	_tab = 0
	_page = 0
	show()
	sync()

func close() -> void:
	if not visible:
		return
	hide()
	_player = null
	_piece = null
	_current = null
	_items.clear()
	_effects.clear()
	_result = {}
	closed.emit()

func cancel() -> void:
	close()

func sync() -> void:
	if not visible:
		return
	if not is_instance_valid(_player):
		close()
		return
	var inv := _player.inventory
	if _revision != inv.revision:
		_revision = inv.revision
		_items.clear()
		for s: ItemStack in inv.bag.equipment:
			if s != null and s.def.slot == _piece.def.slot:
				_items.append(s)
		_index = _items.find(_piece)
		if _index < 0:
			close()
			return
	_current = inv.equipped.get(_piece.def.slot)
	_result = GearInsight.compare(_player, _piece)
	if _result.is_empty():
		close()
		return
	_effects = [_effect_pages(_result.gains), _effect_pages(_result.losses)]
	_prev.disabled = _items.size() <= 1
	_next.disabled = _prev.disabled
	_prev.tooltip_text = I18n.t("Previous item for this slot")
	_next.tooltip_text = I18n.t("Next item for this slot")
	_less.tooltip_text = I18n.t("Previous page")
	_more.tooltip_text = I18n.t("Next page")
	_tabs[0].text = I18n.t("Full loadout")
	_tabs[1].text = "%s  ·  %d" % [I18n.t("Skill damage"), _result.skills.size()]
	_tabs[2].text = "%s  ·  %d" % [I18n.t("Effect changes"), _result.gains.size() + _result.losses.size()]
	_back.text = I18n.t("Close")
	_refresh_page()

func choose(delta: int) -> void:
	if not visible or _items.size() < 2:
		return
	_index = posmod(_index + delta, _items.size())
	_piece = _items[_index]
	_page = 0
	sync()

func select_tab(index: int) -> void:
	if not visible or index not in [0, 1, 2]:
		return
	_tab = index
	_page = 0
	_refresh_page()

func turn(delta: int) -> void:
	if not visible:
		return
	_page = clampi(_page + delta, 0, _pages - 1)
	_refresh_page()

func _refresh_page() -> void:
	for i in _tabs.size():
		_tabs[i].set_pressed_no_signal(_tab == i)
	_pages = 1
	if _tab == 1:
		_pages = maxi(1, ceili(float(_result.skills.size()) / PAGE))
	elif _tab == 2:
		_pages = maxi(1, maxi(_effects[0].size(), _effects[1].size()))
	_page = mini(_page, _pages - 1)
	_less.visible = _pages > 1
	_more.visible = _pages > 1
	_less.disabled = _page == 0
	_more.disabled = _page == _pages - 1
	_card.queue_redraw()

## 按实际字体折行；同一条机制能放进下一页时不从中间截断。
func _effect_pages(values: Array) -> Array:
	var pages := []
	var rows := []
	for text: String in values:
		var para := TextParagraph.new()
		para.width = 455
		para.add_string(text, UiKit.font(), 15)
		var count := para.get_line_count()
		if not rows.is_empty() and rows.size() + count > 12:
			pages.append(rows)
			rows = []
		for i in count:
			if rows.size() == 12:
				pages.append(rows)
				rows = []
			var span := para.get_line_range(i)
			rows.append({"text": text.substr(span.x, span.y - span.x).strip_edges(), "first": i == 0})
	if not rows.is_empty():
		pages.append(rows)
	return pages

func _line(x: float, y: float, width: float, text: String, tint := TEXT, size_px := 16, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	BattleTrim.text(_card, Rect2(x, y, width, 24), text, size_px, tint, align)

func _frame(rect: Rect2, edge := Color("554658")) -> void:
	var shape := BattleTrim.bevel(rect, 8)
	_card.draw_colored_polygon(shape, Color("181724"))
	BattleTrim.line(_card, shape, edge)
	_card.draw_line(rect.position + Vector2(10, 1), rect.position + Vector2(rect.size.x - 10, 1), Color(edge, 0.55))

func _picture(tex: Texture2D, rect: Rect2, tint: Color) -> void:
	_frame(rect, tint)
	_card.draw_colored_polygon(BattleTrim.bevel(rect.grow(-2), 7), Color(tint, 0.17))
	if tex != null:
		var span := tex.get_size() * ((rect.size.x - 5) / maxf(tex.get_width(), tex.get_height()))
		var area := Rect2(rect.get_center() - span * 0.5, span)
		BattleTrim.picture(_card, tex, area, BattleTrim.bevel(area, 5), Color.WHITE)

func _header(piece: ItemStack, x: int, candidate: bool) -> void:
	var tone := BLUE if candidate else GOLD
	_frame(Rect2(x, 61, 516, 102), tone.darkened(0.38))
	_line(x + 106, 71, 242, I18n.t("In your bag") if candidate else I18n.t("Currently equipped"), tone, 14)
	if candidate:
		_line(981, 71, 61, "%d / %d" % [_index + 1, _items.size()], TEXT, 13, MID)
	if piece == null:
		UiKit.draw_compass(_card, Vector2(x + 54, 112), 29, WardrobeTrim.EDGE)
		_line(x + 106, 102, 390, I18n.t("Nothing equipped"), MUTED)
		return
	var tint := ItemDB.rarity_color(piece.def.rarity)
	_picture(RealmArt.item_icon(piece.def), Rect2(x + 14, 73, 78, 78), tint)
	if piece.favorite:
		ItemSlot.draw_favorite(_card, Vector2(x + 80, 138))
	_line(x + 106, 99, 394, piece.prefix() + GearDB.rolled_name(piece), tint, 19)
	var parts := PackedStringArray(["Lv.%d" % piece.def.level, I18n.t(ItemDB.rarity_name(piece.def.rarity)), I18n.t(ItemDB.slot_name(piece.def.slot))])
	if piece.quality > 0:
		parts.append(I18n.f("Base quality %d%%", [piece.quality]))
	_line(x + 106, 128, 394, "   ·   ".join(parts), MUTED, 14)

func _draw_card() -> void:
	if _result.is_empty():
		return
	WardrobeTrim._draw_frame(_card, 0.0)
	UiKit.draw_compass(_card, Vector2(35, 27), 11, LIGHT)
	_line(57, 15, 290, I18n.t("Gear comparison"), LIGHT, 21)
	_header(_current, 24, false)
	_header(_piece, 576, true)
	_line(541, 99, 34, "→", LIGHT, 21, MID)
	var notices: Array = _result.notes
	if notices.is_empty():
		var ready: bool = _result.eligible
		_line(28, 171, 1060, I18n.t("Preview only  ·  Your equipment stays unchanged.") if ready else I18n.t("Unavailable now  ·  Projected values only."), MUTED if ready else BAD, 14, MID)
	else:
		var w := 1068.0 / notices.size()
		for i in notices.size():
			_line(26 + i*w, 171, w - 6, notices[i], BAD, 15, MID)
	match _tab:
		0:
			_stats(24, LEFT, I18n.t("Offense & mana"), BLUE)
			_stats(576, RIGHT, I18n.t("Survivability"), GOOD)
		1:
			_skills()
		2:
			_effect_column(0, 24, GOOD, I18n.t("Gained effects"))
			_effect_column(1, 576, BAD, I18n.t("Lost effects"))
	if _pages > 1:
		_line(970, 571, 71, "%d / %d" % [_page + 1, _pages], LIGHT, 15, MID)
	var width := 882 if _pages > 1 else 1058
	if _tab == 1:
		_line(30, 560, width, I18n.t("Changed direct attacks only. First frontal hit vs. zero defense and resistance. No crits or conditional effects."), MUTED, 14)
		_line(30, 582, width, I18n.t("Hit checks exclude spread pellets and may miss."), MUTED, 14)
	else:
		_line(30, 571, width, I18n.t("Effective HP vs. same-level neutral hits excludes shields and evasion. No temporary buffs.") if _tab == 0 else I18n.t("Only effects gained or lost by changing this slot are shown."), MUTED, 14)

func _tint(amount: float) -> Color:
	return MUTED if is_zero_approx(amount) else (GOOD if amount > 0.0 else BAD)

func _number(value: float, percent: bool, delta := false) -> String:
	if delta and is_zero_approx(value):
		return "—"
	var formatted := ("+" if delta and value > 0.0 else "") + I18n.num(value, 2 if percent else 0)
	if percent:
		return I18n.f("%s pp", [formatted]) if delta else formatted + "%"
	return formatted

func _stat_title(key: String) -> String:
	match key:
		"basic": return I18n.t("Basic attack · first hit")
		"reduction": return I18n.t("Damage reduction")
		"physical_ehp": return I18n.t("Physical effective HP")
		"magic_ehp": return I18n.t("Magic effective HP")
	return ItemDB.stat_name(key)

func _stats(x: int, keys: Array, title: String, tint: Color) -> void:
	_frame(Rect2(x, 203, 516, 347))
	_line(x+17, 215, 172, title, tint, 17)
	_line(x+189, 215, 98, I18n.t("Before"), MUTED, 14, END)
	_line(x+287, 215, 94, I18n.t("After"), TEXT, 14, END)
	_line(x+389, 215, 110, I18n.t("Change"), LIGHT, 14, END)
	for i in keys.size():
		var key: String = keys[i]
		var y := 257 + 49*i
		var a := float(_result.before[key])
		var b := float(_result.after[key])
		var pct := key in PERCENT
		if i % 2 == 0:
			_card.draw_rect(Rect2(x+6, y-10, 504, 44), Color("242230"))
		_line(x+17, y, 177, _stat_title(key), TEXT, 15)
		_line(x+194, y, 93, _number(a, pct), MUTED, 16, END)
		_line(x+287, y, 94, _number(b, pct), TEXT, 17, END)
		_line(x+389, y, 110, _number(b - a, pct, true), _tint(b - a), 16, END)

func _skills() -> void:
	_frame(Rect2(24, 203, 1068, 347))
	var titles := [I18n.t("First hit"), I18n.t("Before"), I18n.t("After"), I18n.t("Change"), I18n.t("Hit checks"), I18n.t("Skill rank"), I18n.t("Cooldown (s)")]
	var xs := [44, 320, 430, 540, 640, 767, 885, 1076]
	for i in titles.size():
		_line(xs[i], 215, xs[i+1]-xs[i]-10, titles[i], LIGHT if i == 0 else MUTED, 15, HORIZONTAL_ALIGNMENT_LEFT if i == 0 else END)
	if _result.skills.is_empty():
		_line(55, 362, 1006, I18n.t("No projected changes to learned direct attacks."), MUTED, 17, MID)
	for i in PAGE:
		var pos := _page * PAGE + i
		if pos >= _result.skills.size():
			break
		var skill: Dictionary = _result.skills[pos]
		var y := 257 + i * 49
		if i % 2 == 0:
			_card.draw_rect(Rect2(30, y-10, 1056, 44), Color("242230"))
		var def := SkillDB.skill(skill.id)
		if def != null:
			_picture(RealmArt.skill_icon(skill.id, def.icon), Rect2(43, y-6, 36, 36), WardrobeTrim.EDGE)
		_line(91, y, 220, skill.name, TEXT, 16)
		_line(320, y, 100, I18n.num(skill.before), MUTED, 16, END)
		_line(430, y, 100, I18n.num(skill.after), TEXT, 17, END)
		var delta := float(skill.after) - float(skill.before)
		_line(540, y, 90, _number(delta, false, true), _tint(delta), 16, END)
		_transition(640, y, 117, skill.hits_before, skill.hits_after)
		_transition(767, y, 108, skill.rank_before, skill.rank_after)
		_transition(885, y, 181, skill.cd_before, skill.cd_after, true)

func _transition(x: int, y: int, width: int, a: float, b: float, cd := false) -> void:
	var n := 2 if cd else 0
	var text := I18n.num(b, n)
	if not is_equal_approx(a, b):
		text = I18n.num(a, n) + " → " + text
	_line(x, y, width, text, _tint(a-b if cd else b-a), 15, END)

func _effect_column(side: int, x: int, tint: Color, title: String) -> void:
	_frame(Rect2(x, 203, 516, 347))
	_line(x+20, 215, 438, title, tint, 17)
	var count: int = _result.gains.size() if side == 0 else _result.losses.size()
	_line(x+452, 215, 44, str(count), tint, 17, END)
	if _page >= _effects[side].size():
		_line(x+30, 362, 456, I18n.t("No gains on this page.") if side == 0 else I18n.t("No losses on this page."), MUTED, 16, MID)
		return
	var lines: Array = _effects[side][_page]
	for i in lines.size():
		var row: Dictionary = lines[i]
		var y := 252 + i * 24
		if row.first:
			_line(x+11, y, 34, "+" if side == 0 else "−", tint, 17, MID)
		_line(x+45, y, 455, row.text, TEXT, 15)
