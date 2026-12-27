class_name BuildPanel
extends GridContainer
## 流派提示同时列出魔法石的第三招或两颗可选魔法石的首个定向来源。
## 普通模式装备页下方的流派选择。按钮只显示本职业的组合，物品由背包按两个部位一起换。
## 与底部操作提示共用一块位置，没拿到本职业配件时保留操作提示。状态来自实物，不另存“当前流派”。

var tip := PanelContainer.new()
var _details := VBoxContainer.new()
var _hints: VBoxContainer
var _blocked: Callable
var _source: Callable
var _hero: Player
var _job := ""
var _level := 0
var _busy := false
var _enabled := false
var _paths: Array[Dictionary] = []
var _pieces: Dictionary[String, ItemStack] = {}
var _over := -1

func _init(layer: CanvasLayer, hints: VBoxContainer, blocked: Callable, source: Callable) -> void:
	_hints = hints
	_blocked = blocked
	_source = source
	columns = 2
	add_theme_constant_override("h_separation", 6)
	add_theme_constant_override("v_separation", 5)
	visibility_changed.connect(hide_preview)
	hide()
	tip.hide()
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face := StyleBoxFlat.new()
	face.bg_color = Color("191622", 0.99)
	face.border_color = WardrobeTrim.GOLD
	face.set_border_width_all(1)
	face.border_width_top = 3
	face.set_corner_radius_all(7)
	face.corner_detail = 1
	face.set_content_margin_all(14)
	tip.add_theme_stylebox_override("panel", face)
	layer.add_child(tip)
	_details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_details.add_theme_constant_override("separation", 5)
	tip.add_child(_details)

func button(index: int) -> Button:
	return get_child(index) as Button if index >= 0 and index < get_child_count() else null

func _add_button(index: int) -> void:
	var b := UiKit.button("")
	WardrobeTrim.button(b, true)
	b.custom_minimum_size.y = 32
	b.clip_text = true
	b.toggle_mode = true
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var face := b.get_theme_stylebox(state) as StyleBoxFlat
		face.content_margin_left = 51
		face.content_margin_right = 4
		if state.contains("pressed"):
			face.bg_color = Color("20454a")
			face.border_color = QuestChart.SEA
			face.border_width_bottom = 2
		elif state == "disabled":
			face.bg_color = WardrobeTrim.SHADE
			face.border_color = Color("49404f")
	b.add_theme_color_override("font_disabled_color", WardrobeTrim.MUTED)
	b.draw.connect(_icons.bind(index))
	b.mouse_entered.connect(_preview.bind(index))
	b.mouse_exited.connect(hide_preview)
	b.pressed.connect(_choose.bind(index))
	add_child(b)

func _icons(index: int) -> void:
	var b := button(index)
	var x := 5
	for id: String in [_paths[index].support, _paths[index].ring]:
		var icon := RealmArt.item_icon(ItemDB.item(id))
		if icon != null:
			var tint := Color.WHITE if _pieces[id] != null else Color(0.65, 0.63, 0.69, 0.45)
			b.draw_texture_rect(icon, Rect2(x, 5, 22, 22), false, tint)
		x += 22

## 只在装备、职业、等级、语言、可操作状态变化时重算。悬停与点击共用同一个选件顺序。
func refresh(hero: Player, enabled: bool, force: bool) -> void:
	var busy := bool(_blocked.call())
	if not force and _job == hero.class_id and _level == hero.inventory.level and _enabled == enabled and _busy == busy:
		return
	_hero = hero
	_enabled = enabled
	_busy = busy
	_level = hero.inventory.level
	_job = hero.class_id
	_paths = BuildDB.paths(_job)
	_pieces.clear()
	var owns := false
	for path in _paths:
		for id: String in [path.support, path.ring]:
			if not _pieces.has(id):
				_pieces[id] = hero.inventory.stack_at(hero.inventory.build_piece(id))
				owns = owns or _pieces[id] != null
	visible = owns and enabled
	_hints.visible = not visible
	if not visible:
		return
	while get_child_count() < _paths.size():
		_add_button(get_child_count())
	var current := BuildDB.current(hero.inventory, _job)
	for i in get_child_count():
		var b := button(i)
		b.visible = i < _paths.size()
		if not b.visible:
			continue
		var path := _paths[i]
		b.text = I18n.t(path.name)
		var px := 14
		while px > 10 and UiKit.font().get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > 95:
			px -= 1
		b.add_theme_font_size_override("font_size", px)
		var active: bool = current.get("id", "") == path.id
		b.set_pressed_no_signal(active)
		b.disabled = not active and (_busy or not _usable(path.support) or not _usable(path.ring))
		b.queue_redraw()
	if _over >= 0:
		_preview(_over)

func _usable(id: String) -> bool:
	var stack := _pieces[id]
	return stack != null and not stack.is_broken() and stack.def.level <= _level

func _choose(index: int) -> void:
	if not is_visible_in_tree() or index >= _paths.size():
		return
	if _hero.class_id == _job and not _blocked.call() and _hero.inventory.equip_build(_paths[index]):
		return   # changed 已刷新背包和流派
	refresh(_hero, _enabled, true)

func hide_preview() -> void:
	_over = -1
	tip.hide()

func _preview(index: int) -> void:
	if index >= _paths.size() or not is_visible_in_tree():
		hide_preview()
		return
	_over = index
	for child in _details.get_children():
		_details.remove_child(child)
		child.queue_free()
	var path := _paths[index]
	var active := button(index).button_pressed
	var title := I18n.f("Active build · %s", [I18n.t(path.name)]) if active else I18n.f("Build · %s", [I18n.t(path.name)])
	UiKit.label(title, QuestChart.SEA if active else WardrobeTrim.LIGHT, 17, _details)
	for id: String in [path.support, path.ring]:
		var def := ItemDB.item(id)
		var stack := _pieces[id]
		var text := I18n.t(def.display_name)
		if stack == null:
			text = I18n.f("Missing · %s", [text]) + str(_source.call(def))
		elif stack.is_broken():
			text += " · " + I18n.t("Broken")
		elif def.level > _level:
			text += " · " + I18n.f("Requires Lv.%d", [def.level])
		else:
			text = stack.prefix() + text
		_line(text, UiKit.GOOD if _usable(id) else UiKit.BAD)
	var moves: Array = path.moves.duplicate()
	if not _hero.arts.finisher.is_empty():
		moves.append(_hero.arts.finisher)
	for i in moves.size():
		var move: Dictionary = moves[i]
		var skill_name := I18n.t(SkillDB.skill(move.skill).display_name)
		var slot := _hero.skills.slot_of(move.skill)
		if slot >= 0:
			skill_name += "   [" + SkillDB.slot_key(slot) + "]"
		else:
			skill_name += "  ·  " + I18n.t("Off hotbar" if _hero.skills.is_learned(move.skill) else "Not learned")
		UiKit.label("%d  ·  %s" % [i + 1, skill_name], WardrobeTrim.LIGHT, 15, _details)
		_line(I18n.t(move.desc), WardrobeTrim.TEXT)
	_line(I18n.t("Hit in order within 5s to refund half the first cooldown."), QuestChart.SEA)
	if moves.size() == 3:
		_line(I18n.t("After both build hits, cast within 5s for a single finisher."), WardrobeTrim.LIGHT)
	else:
		_line(I18n.t("Equip a hunt stone to unlock a third move."), WardrobeTrim.MUTED)
		for stone in HuntDB.stones_for(_job):
			var skill := SkillDB.skill(HuntDB.finisher(stone.id).skill)
			_line(I18n.t(stone.display_name) + " · " + I18n.t(skill.display_name) + str(_source.call(stone)), WardrobeTrim.LIGHT)
	if not active:
		if _busy:
			_line(I18n.t("Cannot switch builds right now"), UiKit.BAD)
		elif not button(index).disabled:
			_line(I18n.t("Click to equip both pieces"), WardrobeTrim.LIGHT)
	tip.show()
	tip.reset_size()

func _line(text: String, color: Color) -> void:
	var line := UiKit.label(text, color, 13, _details)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = 316
