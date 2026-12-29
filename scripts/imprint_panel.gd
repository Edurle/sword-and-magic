class_name ImprintPanel
extends HBoxContainer
## 铁匠铺的刻印台。左列按实物选择，右侧从同部位的收录中分别选能力和触发条件。
## 联动只预演替换当前部位后的配合，不把同槽位旧件或未穿戴的藏品当作搭档。
## 暂存搭配只影响预览。提取、改刻、还原都由 ShopUI 再次确认后交给 Inventory。

signal requested(action: String)
signal inspect(stack: ItemStack, hint: String)
signal leave

const EXTRACT := "extract"
const APPLY := "imprint"
const RESTORE := "restore"
var pieces: Array[Button] = []
var effects: Dictionary = {}
var triggers: Dictionary = {}
var selected: ItemStack
var ref: Inventory.Ref
var effect := ""
var trigger := ""
var current: Label
var preview: Label
var link: Label
var next_link: Button
var _links: Array[Dictionary] = []
var _link_index := 0
var apply_button: Button
var restore_button: Button
var extract_button: Button
var native_button: Button
var scroll: ScrollContainer

var _inv: Inventory
var _list: VBoxContainer
var _empty: VBoxContainer
var _empty_title: Label
var _empty_hint: Label
var _side: VBoxContainer
var _detail: VBoxContainer
var _count: Label
var _title: Label
var _effect_title: Label
var _trigger_title: Label
var _effects: HBoxContainer
var _triggers: HBoxContainer
var _result: Label
var _base_effect := ""
var _base_trigger := ""
## 同条件只列一次。优先以原件作为代表，点能力不改变玩家选过的条件。
var _conditions := {}

func _init() -> void:
	custom_minimum_size = Vector2(532,350)
	add_theme_constant_override("separation",12)
	_empty = VBoxContainer.new()
	_empty.alignment = BoxContainer.ALIGNMENT_CENTER
	_empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_empty)
	_empty.add_child(CounterTrim.Endmark.new(115,""))
	_empty_title = UiKit.label("",WardrobeTrim.LIGHT,17,_empty)
	_empty_hint = _wrapped(_empty,CounterTrim.MUTED,58)
	for text: Label in [_empty_title,_empty_hint]:
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_side = VBoxContainer.new()
	_side.custom_minimum_size.x = 174
	add_child(_side)
	_count = UiKit.label("",WardrobeTrim.LIGHT,14,_side)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	CounterTrim.scrollbar(scroll)
	_side.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	extract_button = _action(_side,EXTRACT)
	extract_button.add_theme_color_override("font_color",Color("ffb098"))
	_detail = VBoxContainer.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override("separation",5)
	add_child(_detail)
	_title = UiKit.label("",WardrobeTrim.LIGHT,14,_detail)
	current = _wrapped(_detail,CounterTrim.MUTED,34)
	_effect_title = UiKit.label("",WardrobeTrim.TEXT,14,_detail)
	_effects = HBoxContainer.new()
	_detail.add_child(_effects)
	var line := HBoxContainer.new()
	_detail.add_child(line)
	_trigger_title = UiKit.label("",WardrobeTrim.TEXT,13,line)
	_trigger_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_trigger_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	native_button = UiKit.button("")
	WardrobeTrim.button(native_button)
	native_button.custom_minimum_size.y = 24
	native_button.add_theme_font_size_override("font_size",12)
	native_button.pressed.connect(_native)
	line.add_child(native_button)
	_triggers = HBoxContainer.new()
	_detail.add_child(_triggers)
	var panel := PanelContainer.new()
	var frame := StyleBoxFlat.new()
	frame.set_content_margin_all(7)
	frame.bg_color = WardrobeTrim.SHADE
	frame.border_width_left = 2
	frame.border_color = CounterTrim.SAGE
	frame.set_corner_radius_all(3)
	panel.add_theme_stylebox_override("panel",frame)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.add_child(panel)
	var body := VBoxContainer.new()
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(body)
	_result = UiKit.label("",CounterTrim.SAGE,13,body)
	body.add_theme_constant_override("separation",2)
	preview = _wrapped(body,WardrobeTrim.TEXT,34)
	preview.mouse_filter = Control.MOUSE_FILTER_PASS
	var links := HBoxContainer.new()
	links.custom_minimum_size.y = 23
	body.add_child(links)
	link = UiKit.label("",WardrobeTrim.LIGHT,13,links)
	link.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	link.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	link.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	link.mouse_filter = Control.MOUSE_FILTER_PASS
	next_link = UiKit.button("")
	WardrobeTrim.button(next_link)
	next_link.custom_minimum_size.y = 23
	next_link.add_theme_font_size_override("font_size",12)
	next_link.pressed.connect(_advance_link)
	links.add_child(next_link)
	var actions := HBoxContainer.new()
	_detail.add_child(actions)
	restore_button = _action(actions,RESTORE)
	apply_button = _action(actions,APPLY)
	apply_button.add_theme_color_override("font_color",WardrobeTrim.LIGHT)

static func _wrapped(box: Container, tint: Color, height: int) -> Label:
	var label := UiKit.label("",tint,13,box)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.y = height
	return label

func _action(box: Container, action: String) -> Button:
	var button := UiKit.button("")
	WardrobeTrim.button(button)
	button.custom_minimum_size.y = 31
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(func() -> void: requested.emit(action))
	box.add_child(button)
	return button

func reset() -> void:
	selected = null
	ref = null
	_inv = null
	_links.clear()
	_link_index = 0
	effect = ""
	trigger = ""
	scroll.scroll_vertical = 0
	for box in [_list,_effects,_triggers]:
		_clear(box)
	pieces.clear()
	effects.clear()
	triggers.clear()
	_conditions.clear()

static func _clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()

## 金币、耐久、背包或语言变化后重建列表。按对象身份跟随实物，不能把旧搭配套在换入同格的另一件上。
func refresh(inv: Inventory, visible_refs: Variant = null) -> void:
	_inv = inv
	_clear(_list)
	pieces.clear()
	var first: Inventory.Ref
	var found: Inventory.Ref
	for pos: Inventory.Ref in (inv.equipment_refs() if visible_refs == null else visible_refs):
		var stack := inv.stack_at(pos)
		if not ImprintDB.is_trophy(stack):
			continue
		if first == null:
			first = pos
		if stack == selected:
			found = pos
		_add_piece(pos,stack)
	_empty.visible = first == null
	_side.visible = first != null
	_detail.visible = first != null
	if first == null:
		reset()
		_empty_title.text = I18n.t("No boss gear yet")
		_empty_hint.text = I18n.t("Find boss exclusives on the world map. Extract a spare from your bag to learn its original effect and trigger for this character.")
		return
	_count.text = I18n.f("Gear %d · Recorded %d", [pieces.size(),inv.imprints.size()])
	_select(found if found != null else first)

func _add_piece(pos: Inventory.Ref, stack: ItemStack) -> void:
	var button := UiKit.button("")
	WardrobeTrim.button(button)
	button.toggle_mode = true
	button.custom_minimum_size.y = 45
	var name_text := stack.prefix()+I18n.t(stack.def.display_name)
	var where := I18n.t("Equipped") if pos.container == Inventory.Ref.EQUIP else I18n.f("Bag %d",[pos.index+1])
	var caption := where+" · "+I18n.t(ItemDB.slot_name(stack.def.slot))
	var recorded := _inv.imprints.has(stack.def.id)
	var icon := RealmArt.item_icon(stack.def)
	var tint := ItemDB.rarity_color(stack.def.rarity).lightened(0.25)
	button.draw.connect(func() -> void:
		if icon != null:
			button.draw_texture_rect(icon,Rect2(6,6,33,33),false)
		if recorded:
			button.draw_circle(Vector2(35,34),8,WardrobeTrim.SHADE)
			button.draw_polyline(PackedVector2Array([Vector2(31,34),Vector2(34,37),Vector2(39,31)]),CounterTrim.SAGE,2.0,true)
		BattleTrim.text(button,Rect2(44,4,button.size.x-48,18),name_text,13,tint,HORIZONTAL_ALIGNMENT_LEFT)
		BattleTrim.text(button,Rect2(44,23,button.size.x-48,16),caption,12,CounterTrim.MUTED,HORIZONTAL_ALIGNMENT_LEFT))
	button.set_meta("piece",stack)
	button.pressed.connect(_select.bind(pos))
	button.mouse_entered.connect(func() -> void: inspect.emit(stack,caption))
	button.mouse_exited.connect(func() -> void: leave.emit())
	_list.add_child(button)
	pieces.append(button)

func pick(pos: Inventory.Ref) -> void:
	if _inv == null or not ImprintDB.is_trophy(_inv.stack_at(pos)):
		return
	_select(pos)
	for button in pieces:
		if button.button_pressed:
			scroll.ensure_control_visible(button)
			break

func _select(pos: Inventory.Ref) -> void:
	leave.emit()
	var stack := _inv.stack_at(pos)
	if not ImprintDB.is_trophy(stack):
		return
	ref = pos
	var actual := ImprintDB.effect_id(stack)
	var condition := ImprintDB.trigger_id(stack)
	if selected != stack or actual != _base_effect or condition != _base_trigger:
		effect = actual
		trigger = condition
		_link_index = 0
	selected = stack
	_base_effect = actual
	_base_trigger = condition
	for button in pieces:
		button.set_pressed_no_signal(button.get_meta("piece") == stack)
	_title.text = I18n.f("Current · %s", [stack.prefix()+I18n.t(stack.def.display_name)])
	_title.add_theme_color_override("font_color",ItemDB.rarity_color(stack.def.rarity).lightened(0.32))
	current.text = ImprintDB.describe(actual,condition)
	_clear(_effects)
	_clear(_triggers)
	effects.clear()
	triggers.clear()
	_conditions.clear()
	for id in ImprintDB.choices(_inv,stack):
		effects[id] = _option(_effects,id,true)
		var key := _condition(id)
		if not _conditions.has(key):
			_conditions[key] = id
			triggers[id] = _option(_triggers,id,false)
	if not effects.has(effect):
		effect = stack.def.id
	trigger = _conditions.get(_condition(trigger),stack.def.id)
	_review()

static func _condition(id: String) -> String:
	return BossTrophyDB.rule_for(id).trigger

func _option(row: HBoxContainer, id: String, ability: bool) -> Button:
	var button := UiKit.button("")
	WardrobeTrim.button(button)
	button.toggle_mode = true
	button.custom_minimum_size = Vector2(40,36)
	var def := ItemDB.item(id)
	var image := WardrobeTrim.badge_box("_bag")
	image.texture = RealmArt.item_icon(def)
	image.visible = image.texture != null
	image.size = Vector2(28,28)
	image.position = Vector2(6,4)
	button.add_child(image)
	button.mouse_entered.connect(func() -> void:
		inspect.emit(ItemStack.new(def),I18n.f("Effect · %s",[I18n.t(def.display_name)]) if ability else I18n.f("Trigger · %s",[ImprintDB.trigger_text(id)])))
	button.mouse_exited.connect(func() -> void: leave.emit())
	button.pressed.connect(_choose.bind(id,ability))
	row.add_child(button)
	return button

func _choose(id: String, ability: bool) -> void:
	leave.emit()
	if ability:
		effect = id
		_link_index = 0
	else:
		trigger = id
	_review()

func _native() -> void:
	leave.emit()
	trigger = _conditions[_condition(effect)]
	_review()

func _review() -> void:
	for id: String in effects:
		effects[id].set_pressed_no_signal(id == effect)
	for id: String in triggers:
		triggers[id].set_pressed_no_signal(id == trigger)
	var native := ImprintDB.same_trigger(effect,trigger)
	native_button.text = I18n.t("Use native trigger")
	native_button.disabled = native
	_effect_title.text = I18n.f("Effect · %s",[I18n.t(ItemDB.item(effect).display_name)])
	_trigger_title.text = I18n.f("Trigger · %s",[ImprintDB.trigger_text(trigger)])
	_result.text = I18n.t("Preview · Native timing") if native else I18n.f("Preview · Cooldown +%d s",[ImprintDB.penalty()])
	preview.text = ImprintDB.describe(effect,trigger)
	preview.tooltip_text = GearAilmentDB.describe(effect)
	var kind := GearAilmentDB.kind_for(effect)
	if kind != "":
		_result.text += "  ·  " + GearAilmentDB.title(kind)
	_links = GearLinkDB.pairs(_inv,selected,effect)
	_show_link()
	var problem := _inv.imprint_problem(ref,selected,effect,trigger)
	apply_button.disabled = not problem.is_empty()
	apply_button.tooltip_text = problem
	apply_button.text = I18n.f("Imprint  ·  %s G",[I18n.num(ImprintDB.price(selected,effect,trigger))])
	var own := selected.def.id
	problem = _inv.imprint_problem(ref,selected,own,own)
	restore_button.disabled = not problem.is_empty()
	restore_button.tooltip_text = problem
	restore_button.text = I18n.t("Restore · Free")
	problem = _inv.extract_problem(ref,selected)
	extract_button.disabled = not problem.is_empty()
	extract_button.tooltip_text = problem
	extract_button.text = I18n.f("Trade · +%d seals" if _inv.imprints.has(own) else "Extract · +%d seals",[ImprintDB.seals()])

## 箭头指向接招的装备。显示实际承载这项效果的装备名，避免把刻印来源误当作穿戴中的实物。
static func link_order(pair: Dictionary, owner_id: String) -> String:
	var first := I18n.t("This item") if pair.first == owner_id else I18n.t(ItemDB.item(pair.first).display_name)
	var second := I18n.t("This item") if pair.second == owner_id else I18n.t(ItemDB.item(pair.second).display_name)
	return I18n.f("%s · %s → %s", [GearLinkDB.title(pair.kind),first,second])

func _advance_link() -> void:
	if _links.size() > 1:
		_link_index = (_link_index + 1) % _links.size()
		_show_link()

func _show_link() -> void:
	next_link.visible = _links.size() > 1
	link.add_theme_color_override("font_color",CounterTrim.MUTED if _links.is_empty() else WardrobeTrim.LIGHT)
	if _links.is_empty():
		link.text = GearLinkDB.suggest(selected,effect)
		link.tooltip_text = link.text
		return
	_link_index = mini(_link_index,_links.size()-1)
	var pair := _links[_link_index]
	link.text = link_order(pair,selected.def.id)
	link.tooltip_text = "\n".join([
		link.text,
		GearLinkDB.hint(pair.kind),
		I18n.f("Land a different attack skill on the same foe within %ds of the bonus hit.",[GearLinkDB.window()]),
		I18n.f("Links restore class resources and share a %ds cooldown.",[GearLinkDB.cooldown()])])
	next_link.text = "%d/%d →" % [_link_index+1,_links.size()]
	next_link.tooltip_text = I18n.t("Show next link")
