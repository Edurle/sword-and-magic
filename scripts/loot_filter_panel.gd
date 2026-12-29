class_name LootFilterPanel
extends ColorRect
## 关注条件是并集。预览优先取当前房间的真实战利品，空房则看背包和身上的装备。
## 编辑只改草稿，确认才通知背包保存；取消、关闭不影响当前角色与地面。
signal closed
signal changed

const CARD := Vector2(1088,622)
const PAGE := 15
const LIGHT := WardrobeTrim.LIGHT
const GOLD := WardrobeTrim.GOLD
const TEXT := WardrobeTrim.TEXT
const MUTED := WardrobeTrim.MUTED
const EDGE := WardrobeTrim.EDGE
const LIMITS := ["quality","holes","tier"]
const FLAGS := ["perfect","special"]
const MINIMUM := [ItemStack.QUALITY_MIN,3,1]
const MAXIMUM := [ItemStack.QUALITY_MAX,5,3]
var _card := Control.new()
var _game: Game
var _draft := {}
var _tabs: Array[Button] = []
var _modes: Array[Button] = []
var _rarities: Array[Button] = []
var _limits: Array[Button] = []
var _values: Array[Button] = []
var _flags: Array[Button] = []
var _picks: Array[Button] = []
var _reset: Button
var _clear: Button
var _cancel: Button
var _apply: Button
var _prev: Button
var _next: Button
var _tab := 0
var _page := 0
var _job := ""
var _skills: Array[String] = []
var _stats: Array[String] = []
var _samples: Array[ItemStack] = []
var _matches: Array[Dictionary] = []
var _hits := 0
var _cursor := 0
var _preview_filter := LootFilter.new()
var _others: Array[ItemStack] = []
var _in_room := false

func _init() -> void:
	hide()
	color = Color("100f1b",0.82)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _button(rect: Rect2, callback: Callable, toggle := false) -> Button:
	var b := UiKit.button("")
	WardrobeTrim.button(b)
	b.position = rect.position
	b.size = rect.size
	b.toggle_mode = toggle
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.pressed.connect(callback)
	_card.add_child(b)
	return b

func _ready() -> void:
	add_child(_card)
	_card.size = CARD
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	_card.draw.connect(_draw_card)
	for i in 3:
		_tabs.append(_button(Rect2(448+i*207,10,198,32),select_tab.bind(i),true))
	_clear = _button(Rect2(585,65,145,33),clear_rules)
	var rarities := ItemDB.rarities()
	var w := floorf(707.0/maxi(1,rarities.size()))
	for i in rarities.size():
		var rule: Dictionary = rarities[i]
		var b := _button(Rect2(31+i*w,143,w-8,43),_toggle.bind("rarities",rule.id),true)
		b.add_theme_color_override("font_color",rule.color)
		b.add_theme_color_override("font_pressed_color",Color(rule.color).lightened(0.24))
		_rarities.append(b)
	for i in 3:
		var x := 43 + 237*i
		var less := _button(Rect2(x,255,39,39),adjust.bind(i,-1))
		var value := _button(Rect2(x+45,255,109,39),adjust.bind(i,0),true)
		var more := _button(Rect2(x+160,255,39,39),adjust.bind(i,1))
		less.text = "−"
		more.text = "+"
		value.add_theme_font_size_override("font_size",16)
		_values.append(value)
		_limits.append_array([less,value,more])
	for i in 2:
		_flags.append(_button(Rect2(31+i*355,368,343,47),_flag.bind(FLAGS[i]),true))
		_modes.append(_button(Rect2(785,108+i*49,269,40),_mode.bind(i),true))
	for i in PAGE:
		_picks.append(_button(Rect2(31+237*(i%3),155+59*floori(i/3.0),225,50),_pick.bind(i),true))
	_prev = _button(Rect2(577,466,40,32),page.bind(-1))
	_next = _button(Rect2(690,466,40,32),page.bind(1))
	_prev.text = "‹"
	_next.text = "›"
	_reset = _button(Rect2(31,550,184,43),restore_defaults)
	_cancel = _button(Rect2(747,550,132,43),cancel)
	_apply = _button(Rect2(892,550,162,43),apply)

func open(game: Game) -> void:
	_game = game
	_draft = game.player.loot_filter.settings()
	_preview_filter.replace_wishes(game.player.loot_filter.wishes())
	_stats = LootFilter.stat_choices()
	_job = ""
	_samples.clear()
	for node in game.player.get_parent().get_children():
		if node is GroundItem and node.dropped and not node.is_queued_for_deletion() and node.stack != null \
				and node.stack.def.type == ItemDef.Type.EQUIPMENT:
			_samples.append(node.stack)
	_in_room = not _samples.is_empty()
	if not _in_room:
		var inv := game.player.inventory
		for ref in inv.equipment_refs():
			_samples.append(inv.stack_at(ref))
	show()
	select_tab(0)

func close() -> void:
	if not visible:
		return
	hide()
	_game = null
	_draft = {}
	_samples.clear()
	_matches.clear()
	_cursor = 0
	_others.clear()
	closed.emit()

func cancel() -> void:
	close()

func apply() -> void:
	if not visible:
		return
	_game.player.loot_filter.apply_save(_draft)
	_game.player._update_pick_target()
	changed.emit()
	close()

func restore_defaults() -> void:
	_draft = LootFilter.DEFAULT.duplicate(true)
	sync()

func clear_rules() -> void:
	for key: String in ["rarities","skills","stats"]:
		_draft[key] = []
	for key: String in LIMITS:
		_draft[key] = 0
	for key: String in FLAGS:
		_draft[key] = false
	sync()

func select_tab(index: int) -> void:
	_tab = clampi(index,0,2)
	_page = 0
	sync()

func _mode(which: int) -> void:
	_draft.hide = which == 1
	sync()

func _flag(key: String) -> void:
	_draft[key] = not _draft[key]
	sync()

func _toggle(key: String, id: String) -> void:
	var entries: Array = _draft[key]
	if entries.has(id):
		entries.erase(id)
	else:
		entries.append(id)
		if key == "rarities":
			entries.sort_custom(func(a: String,b: String) -> bool: return ItemDB.rarity_rank(a) < ItemDB.rarity_rank(b))
	sync()

func adjust(index: int, delta: int) -> void:
	var key: String = LIMITS[index]
	var current: int = _draft[key]
	if delta == 0:
		_draft[key] = maxi(1,LootFilter.DEFAULT[key]) if current == 0 else 0
	elif current == 0:
		_draft[key] = MINIMUM[index] if delta > 0 else MAXIMUM[index]
	else:
		_draft[key] = clampi(current+delta,MINIMUM[index],MAXIMUM[index])
	sync()

func _choices() -> Array[String]:
	return _skills if _tab == 1 else _stats

func _group() -> String:
	return "skills" if _tab == 1 else "stats"

func _pick(i: int) -> void:
	var index := _page*PAGE+i
	if index < _choices().size():
		_toggle(_group(),_choices()[index])

func _pages() -> int:
	return maxi(1,ceili(_choices().size()/float(PAGE)))

func page(delta: int) -> void:
	_page = clampi(_page+delta,0,_pages()-1)
	sync()

func retranslate() -> void:
	sync()

func sync() -> void:
	if not visible or _game == null:
		return
	if _job != _game.player.class_id:
		_job = _game.player.class_id
		_skills = LootFilter.skill_choices(_job)
		_page = 0
	var titles := [I18n.t("Watch rules"),I18n.t("Skills"),I18n.t("Watch affixes")]
	for i in _tabs.size():
		_tabs[i].text = titles[i]
		_tabs[i].set_pressed_no_signal(_tab == i)
	_clear.text = I18n.t("Clear rules")
	_reset.text = I18n.t("Reset to defaults")
	_cancel.text = I18n.t("Cancel")
	_apply.text = I18n.t("Apply rules")
	for i in 2:
		_modes[i].text = I18n.t("Highlight matches") if i == 0 else I18n.t("Hide other gear")
		_modes[i].set_pressed_no_signal(bool(_draft.hide) == (i == 1))
		_flags[i].visible = _tab == 0
		_flags[i].text = I18n.t("Perfect rolls") if i == 0 else I18n.t("Special affixes")
		_flags[i].set_pressed_no_signal(_draft[FLAGS[i]])
	for i in _rarities.size():
		var rule: Dictionary = ItemDB.rarities()[i]
		var b := _rarities[i]
		b.visible = _tab == 0
		b.text = I18n.t(rule.name)
		b.set_pressed_no_signal(_draft.rarities.has(rule.id))
	for b in _limits:
		b.visible = _tab == 0
	for i in 3:
		var v: int = _draft[LIMITS[i]]
		_values[i].set_pressed_no_signal(v > 0)
		_values[i].text = I18n.t("No limit set") if v == 0 else ["≥ %d%%","≥ %d","≥ T%d"][i] % v
		_limits[i*3].disabled = v == MINIMUM[i]
		_limits[i*3+2].disabled = v == MAXIMUM[i]
	for i in PAGE:
		var b := _picks[i]
		var idx := i + _page*PAGE
		b.visible = _tab > 0 and idx < _choices().size()
		if not b.visible:
			continue
		var key := _choices()[idx]
		var label := I18n.t(SkillDB.skill(key).display_name) if _tab == 1 else ItemDB.stat_name(key)
		if _tab == 2 and ArtAffixes.special(key):
			var id := ArtAffixes.target(key,_job)
			if not id.is_empty():
				label += " · " + I18n.t(SkillDB.skill(id).display_name)
		b.text = label
		b.tooltip_text = label
		b.set_pressed_no_signal(_draft[_group()].has(key))
	_prev.visible = _tab > 0 and _pages() > 1
	_next.visible = _prev.visible
	_prev.disabled = _page == 0
	_next.disabled = _page == _pages()-1
	_preview()
	_card.queue_redraw()

func _preview() -> void:
	_preview_filter.apply_save(_draft)
	_matches.clear()
	_others.clear()
	_hits = 0
	_cursor = 0
	_preview_batch()

func _process(_delta: float) -> void:
	if visible and _cursor < _samples.size():
		_preview_batch()
		_card.queue_redraw()

# 大背包分帧预览。编辑条件立即丢弃旧进度，提前按应用仍使用最终配置。
func _preview_batch() -> void:
	var end := mini(_samples.size(),_cursor+192)
	while _cursor < end:
		var piece := _samples[_cursor]
		_cursor += 1
		var reason := _preview_filter.reason(piece,_job)
		if not reason.is_empty():
			_hits += 1
			if _matches.size() < 3:
				_matches.append({"piece":piece,"reason":reason})
		elif _others.size() < 3:
			_others.append(piece)
	if _cursor < _samples.size():
		return
	for piece in _others:
		if _matches.size() == 3:
			break
		_matches.append({"piece":piece,"reason":""})

func _line(x: float,y: float,w: float,text: String,px := 16,tint := TEXT,align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	BattleTrim.text(_card,Rect2(x,y,w,24),text,px,tint,align)

func _box(rect: Rect2) -> void:
	var shape := BattleTrim.bevel(rect,7)
	_card.draw_colored_polygon(shape,Color("272432"))
	BattleTrim.line(_card,shape,Color(EDGE,0.67))

func _draw_card() -> void:
	if not visible or _game == null:
		return
	WardrobeTrim._draw_frame(_card,0)
	UiKit.draw_compass(_card,Vector2(34,26),11,GOLD)
	_line(58,14,370,I18n.t("Loot filter"),21,LIGHT)
	_card.draw_line(Vector2(756,65),Vector2(756,510),EDGE)
	_card.draw_line(Vector2(29,526),Vector2(1058,526),EDGE)
	UiKit.draw_compass(_card,Vector2(756,526),7,GOLD)
	if _tab == 0:
		_line(31,71,520,I18n.t("Match any rule"),20,LIGHT)
		_line(31,110,600,I18n.t("Gear rarity"),16,MUTED)
		var titles := [I18n.t("Stock quality"),I18n.t("Minimum sockets"),I18n.t("Affix tier")]
		var limits := ["%d–%d%%" % [ItemStack.QUALITY_MIN,ItemStack.QUALITY_MAX],I18n.t("3–5 sockets"),I18n.t("T1–T3 · Blue and purple")]
		for i in 3:
			var x := 31+i*237
			_box(Rect2(x,207,225,139))
			_line(x+10,220,205,titles[i],17,TEXT,HORIZONTAL_ALIGNMENT_CENTER)
			_line(x+10,304,205,limits[i],14,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
		_line(31,420,343,I18n.t("Includes exclusive epic rolls."),14,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
		_line(386,420,343,I18n.t("Techniques, pacts and triggers."),14,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
		var empty: bool = _draft.hide and not _draft.special and not _draft.perfect and _draft.quality+_draft.holes+_draft.tier == 0 \
			and _draft.skills.is_empty() and _draft.stats.is_empty() and _draft.rarities.is_empty()
		_line(31,470,699,I18n.t("No rules selected. All gear drops will be hidden.") if empty else I18n.t("Tap a value to switch its rule on or off."),15,Color("ffad91") if empty else MUTED,HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_line(31,71,530,I18n.f("Gear skills · %s",[I18n.t(JobDB.def(_job).display_name)]) if _tab == 1 else I18n.t("Watch affixes"),20,LIGHT)
		_line(31,109,697,I18n.t("Matches techniques and skill changes for this class.") if _tab == 1 else I18n.t("Rolled affixes only. Base stats do not count."),15,MUTED)
		if _choices().is_empty():
			_line(31,285,699,I18n.t("No gear skills for this class yet."),16,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
		_line(31,470,500,I18n.f("Watched · %d",[_draft[_group()].size()]),16,LIGHT)
		if _prev.visible:
			_line(618,470,71,"%d / %d" % [_page+1,_pages()],15,GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	_line(785,67,269,I18n.t("Loot display"),18,LIGHT)
	if _draft.hide:
		_line(785,208,269,I18n.t("Hidden gear stays on the ground."),14,MUTED)
		_line(785,230,269,I18n.t("Switch back to pick it up."),14,MUTED)
	else:
		_line(785,214,269,I18n.t("Show all drops and flag matches in gold."),15,MUTED)
	_card.draw_line(Vector2(786,266),Vector2(1054,266),EDGE)
	var count := [_hits,_samples.size()]
	_line(785,279,269,I18n.f("Gear in room · %d/%d",count) if _in_room else I18n.f("Owned gear · %d/%d",count),17,LIGHT)
	if _cursor < _samples.size():
		_line(785,516,269,"%d / %d …" % [_cursor,_samples.size()],14,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
	elif _matches.is_empty():
		_line(785,380,269,I18n.t("No gear to preview"),15,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
	for i in _matches.size():
		var piece: ItemStack = _matches[i].piece
		var reason: String = _matches[i].reason
		var at := 315+i*64
		_box(Rect2(785,at,269,57))
		var icon := RealmArt.item_icon(piece.def)
		if icon != null:
			_card.draw_texture_rect(icon,Rect2(793,at+7,43,43),false)
		_line(844,at+4,200,I18n.t(piece.def.display_name),16,ItemDB.rarity_color(piece.def.rarity))
		_line(844,at+28,200,reason if reason != "" else I18n.t("No matching rule"),14,LIGHT if reason != "" else MUTED)
	_line(231,559,499,I18n.t("Coins, supplies and hand-dropped items are always visible."),14,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
