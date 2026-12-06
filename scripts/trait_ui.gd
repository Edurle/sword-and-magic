extends CanvasLayer
## 特性窗口(和 DNF 的个性技能 / 特性技能一样): 人物学了哪些特性、花 QP / TP 再学一级、重置。
## 点数和等级在人物的 TraitBook(Player.traits)里, 这里只显示它、调用 Player.learn_trait / reset_traits(规则在那边)。
## 没有自己的按键: 任务手册标题旁的 Traits 开 / 关它(QuestUI 发 traits_requested, main.gd 接过来), Esc 关。
##   点一行        学一级(学不了在窗口下面写出原因: 点数不够 / 等级不够 / 到顶了)
##   Reset         全部重置(先确认; 第一次免费, 之后要金币, 按钮上写着这一次的价钱, 钱不够是灰的)
##   拖标题那一行  把窗口拖走(位置记在设置文件里; 右键点标题回默认的地方, 见 UiWindow)
## 不锁人物。Esc 关: 在场景树里排在 CharacterUI 前面(人物窗口开着先关它)、QuestUI 后面。
## 图层 1; 重置的确认框开着的时候这个界面钉在最前面(UiWindow.pin)。窗口登记在 ItemUI.extra_areas 里: 手里拿着物品点上去不算扔。
## 文字都过 I18n.t / I18n.f(见 i18n.gd): 写死的控件记着是哪几个, 换语言的时候 retranslate() 重写一遍; 特性的名字和效果显示时才翻译

## 窗口多宽、顶边离屏幕顶多远(屏幕正中, 和任务手册一样不贴角; 内容长了往下长)
const WIDTH := 340.0
const TOP := 90.0
## 一行多高; 第一行里名字 / 等级 / 这一级要几点各占多宽
const ROW_HEIGHT := 42.0
const NAME_WIDTH := 136.0
const RANK_WIDTH := 48.0
const COST_WIDTH := 44.0
## 一句提示显示多久(秒)
const STATUS_TIME := 2.5

## 玩家的特性在它的 TraitBook 里; 设好之后界面跟着它走
var player: Player = null:
	set(value):
		player = value
		if is_node_ready():
			_bind()

var _window: PanelContainer
## 写死了文字的控件(换语言的时候重写, 见 retranslate): 标题、标题下那一行说明、提示、按钮
var _title: Label
## 标题那一行右边的两个: 还剩多少 QP / TP
var _qp: Label
var _tp: Label
var _note: Label
var _rows_box: VBoxContainer
## 每一行: {"id", "button", "name", "rank", "effect", "cost"}——这项特性的 id、那一行的按钮和它那几个 Label; 顺序同特性表(QP 的在前, TP 的在后)
var _rows: Array[Dictionary] = []
var _status: Label
var _status_time := 0.0
var _hint: Label
var _reset: Button
var _close: Button
## 重置的确认框: 铺满屏幕的一层(挡住后面的鼠标)+ 中间的面板
var _confirm: Control
var _confirm_title: Label
var _confirm_hint: Label
var _confirm_yes: Button
var _confirm_cancel: Button

func _ready() -> void:
	_build_window()
	_build_confirm()
	if player != null:
		_bind()

func _bind() -> void:
	if not player.traits.changed.is_connected(_refresh):
		player.traits.changed.connect(_refresh)
		# TP 按人物等级现算: 升级了点数多了, 窗口重写一遍
		player.leveled_up.connect(_on_leveled_up)
		player.inventory.gold_changed.connect(_sync_reset_button)
	_refresh()

func _process(delta: float) -> void:
	if _status_time > 0.0:
		_status_time -= delta
		if _status_time <= 0.0:
			_status.text = ""

func _on_leveled_up(_to: int, _gained: int, _sp: int) -> void:
	_refresh()

# ---------------------------------------------------------------- 输入
## Esc: 确认框开着先关它, 不然关窗口(在场景树里排在 CharacterUI 前面, 比人物窗口后轮到)
func _unhandled_input(event: InputEvent) -> void:
	if player == null:
		return
	if event.is_action_pressed("ui_cancel"):
		if _confirm.visible:
			cancel_confirm()
		elif _window.visible:
			toggle_window()
		else:
			return
		get_viewport().set_input_as_handled()

## 开 / 关窗口
func toggle_window() -> void:
	_window.visible = not _window.visible
	_status.text = ""
	_status_time = 0.0
	_refresh()

func is_open() -> bool:
	return _window.visible

## 物品栏界面判断"鼠标是不是在窗口里面"要用: 手里拿着物品点到这个窗口上, 不算点到窗口外面, 不会扔
func panels() -> Array[Control]:
	return [_window]

# ---------------------------------------------------------------- 学 / 重置
## 点了一行: 学一级; 学不了在窗口下面写出原因
func _on_learn(id: String) -> void:
	if not player.learn_trait(id):
		_flash(player.traits.why_not_learn(id, player.tp_total(), player.level))

## Reset: 先确认(钱不够按钮是灰的, 这里再拦一道)
func _ask_reset() -> void:
	if _reset.disabled:
		return
	_confirm.visible = true
	_sync_pin()

func cancel_confirm() -> void:
	_confirm.visible = false
	_sync_pin()

func _do_reset() -> void:
	cancel_confirm()
	var why := player.reset_traits()   # 要花钱: 第一次免费, 之后一次比一次贵(见 Player.reset_traits)
	_flash(why if why != "" else I18n.t("All traits reset. Your QP and TP are back."))
	_refresh()

## 标题旁的重置按钮和确认框里的说明写着这一次的价钱(见 TraitDB.reset_cost); 钱不够按钮变灰、点不动。
## 特性书变了(重置过一次, 下一次更贵)、金币变了(带着差了多少)、换语言都走这里
func _sync_reset_button(_delta := 0) -> void:
	if _reset == null or player == null:
		return
	var cost := player.traits.reset_cost()
	_reset.text = I18n.t("Reset") if cost <= 0 else I18n.f("Reset  %s G", [I18n.num(cost)])
	_reset.disabled = cost > player.inventory.gold
	var line := I18n.t("Every trait goes back to Lv.0 and all of it comes back as QP and TP.")
	_confirm_hint.text = line + "\n" + (I18n.t("This time it is free.") if cost <= 0 else I18n.f("This time it costs %s G.", [I18n.num(cost)]))

## 确认框开着的时候这个界面钉在最前面, 关了就解开。见 UiWindow.pin
func _sync_pin() -> void:
	UiWindow.pin(UiWindow.find("traits"), _confirm.visible)

## 窗口下面写一句, STATUS_TIME 秒之后清掉
func _flash(text: String) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", UiKit.BAD)
	_status_time = STATUS_TIME

# ---------------------------------------------------------------- 刷新
## 特性书变了(学了一级 / 得了 QP / 重置过)、升级了、窗口开了: 点数、清单、重置按钮重写一遍(只在开着的时候)
func _refresh() -> void:
	if player == null or not _window.visible:
		return
	var qp := player.qp_left()
	var tp := player.tp_left()
	_qp.text = "QP %d" % qp
	_tp.text = "TP %d" % tp
	_qp.add_theme_color_override("font_color", UiKit.KEY if qp > 0 else UiKit.HINT)
	_tp.add_theme_color_override("font_color", UiKit.KEY if tp > 0 else UiKit.HINT)
	# 清单: QP 的一组在前, TP 的一组在后(各组是特性表里的顺序), 组名(点数的叫法)是一行金字
	for child in _rows_box.get_children():
		_rows_box.remove_child(child)
		child.queue_free()
	_rows.clear()
	for points in [TraitDef.Points.QP, TraitDef.Points.TP]:
		var list := TraitDB.traits_of(points)
		if list.is_empty():
			continue
		UiKit.label(TraitDef.POINTS_TEXTS[points], UiKit.KEY, 13, _rows_box)
		for t in list:
			_add_row(t)
	_sync_reset_button()

## 一项特性一行: 第一行 名字 / 等级 / 这一级要几点 / 加号, 第二行是效果(括号里是下一级)。
## 现在能学的: 名字金色、点数金色、右边一个加号; 学过的(点数花完了)名字白色; 还学不了的灰的, 点数那一格写要几级
func _add_row(t: TraitDef) -> void:
	var traits := player.traits
	var rank := traits.rank(t.id)
	var learnable := traits.why_not_learn(t.id, player.tp_total(), player.level) == ""
	var row := UiKit.button("")
	row.custom_minimum_size = Vector2(0.0, ROW_HEIGHT)
	row.pressed.connect(_on_learn.bind(t.id))
	_rows_box.add_child(row)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 3)
	margin.add_theme_constant_override("margin_left", 8)
	row.add_child(margin)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 0)
	margin.add_child(lines)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 6)
	lines.add_child(top)
	var name_color := UiKit.KEY if learnable else (UiKit.TEXT if rank > 0 else UiKit.HINT)
	var name_label := _cell(top, I18n.t(t.display_name), name_color, 13, NAME_WIDTH)
	var rank_label := _cell(top, "Lv.%d/%d" % [rank, t.max_rank], UiKit.TEXT, 12, RANK_WIDTH)
	var spring := Control.new()
	spring.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spring)
	var cost := ""
	var cost_color := UiKit.BAD
	if rank >= t.max_rank:
		cost = "MAX"
		cost_color = UiKit.HINT
	elif player.level < t.req_level:
		cost = "Lv.%d" % t.req_level
	else:
		cost = "%d %s" % [t.cost_at(rank), t.points_text()]
		if learnable:
			cost_color = UiKit.KEY
	var cost_label := _cell(top, cost, cost_color, 12, COST_WIDTH)
	cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cell(top, "+" if learnable else "", UiKit.KEY, 16, 14.0)
	var effect_label := _cell(lines, TraitDB.effect_text(t, rank), UiKit.HINT if rank == 0 else UiKit.TEXT, 12, 0.0)
	effect_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_rows.append({"id": t.id, "button": row, "name": name_label, "rank": rank_label, "effect": effect_label, "cost": cost_label})

## 一格里的一行字; min_width > 0 的时候至少这么宽(各列对齐)
func _cell(parent: Container, text: String, color: Color, size: int, min_width: float) -> Label:
	var label := UiKit.label(text, color, size, parent)
	label.custom_minimum_size.x = min_width
	return label

## 换了语言(I18n 换了语言之后会在场景树里找有这个方法的节点): 写死的文字重写, 清单再刷一遍(特性名字和效果显示时才翻译)
func retranslate() -> void:
	if _title == null:
		return
	_title.text = I18n.t("TRAITS")
	_note.text = _note_text()
	_hint.text = _hint_text()
	_close.text = I18n.t("Close")
	_confirm_title.text = I18n.t("Reset all traits?")
	_confirm_yes.text = I18n.t("Reset all")
	_confirm_cancel.text = I18n.t("Cancel")
	if _status_time <= 0.0:
		_status.text = ""
	_refresh()

## 标题下面那一行: QP / TP 是哪儿来的(TP 从几级起是 character.json 的 level_up.tp)
func _note_text() -> String:
	return I18n.f("QP from quests  ·  TP from level-ups (Lv.%d on)", [CharacterDB.tp_from_level()])

func _hint_text() -> String:
	return I18n.f("%s  close      click a row: learn one rank", [SkillDB.action_key("ui_cancel")])

# ---------------------------------------------------------------- 读画面上的字(测试 / 截图用)
func title_text() -> String:
	return _title.text

## 标题那一行右边的两个: 还剩多少 QP / TP
func qp_text() -> String:
	return _qp.text

func tp_text() -> String:
	return _tp.text

## 这两个字是什么颜色(有剩的金色, 没剩的灰的)
func qp_color() -> Color:
	return _qp.get_theme_color("font_color")

func tp_color() -> Color:
	return _tp.get_theme_color("font_color")

func note_text() -> String:
	return _note.text

func status_text() -> String:
	return _status.text

func hint_text() -> String:
	return _hint.text

func row_count() -> int:
	return _rows.size()

## 第 index 行是哪一项特性
func row_id(index: int) -> String:
	return str(_rows[index]["id"]) if index >= 0 and index < _rows.size() else ""

func row_name_text(index: int) -> String:
	return (_rows[index]["name"] as Label).text if index >= 0 and index < _rows.size() else ""

func row_rank_text(index: int) -> String:
	return (_rows[index]["rank"] as Label).text if index >= 0 and index < _rows.size() else ""

func row_effect_text(index: int) -> String:
	return (_rows[index]["effect"] as Label).text if index >= 0 and index < _rows.size() else ""

func row_cost_text(index: int) -> String:
	return (_rows[index]["cost"] as Label).text if index >= 0 and index < _rows.size() else ""

## 第 index 行的名字 / 这一级要几点写的是什么颜色(能学的金色, 学过的名字白色, 学不了的灰的、点数红色, 到顶了的 MAX 灰的)
func row_name_color(index: int) -> Color:
	return (_rows[index]["name"] as Label).get_theme_color("font_color") if index >= 0 and index < _rows.size() else Color.WHITE

func row_cost_color(index: int) -> Color:
	return (_rows[index]["cost"] as Label).get_theme_color("font_color") if index >= 0 and index < _rows.size() else Color.WHITE

## 第 index 行(点它学一级)
func row_button(index: int) -> Button:
	return _rows[index]["button"] as Button if index >= 0 and index < _rows.size() else null

func reset_button() -> Button:
	return _reset

func close_button() -> Button:
	return _close

func window() -> Control:
	return _window

func confirm_open() -> bool:
	return _confirm.visible

func confirm_title_text() -> String:
	return _confirm_title.text

func confirm_hint_text() -> String:
	return _confirm_hint.text

func confirm_yes_text() -> String:
	return _confirm_yes.text

func confirm_yes() -> Button:
	return _confirm_yes

func confirm_cancel() -> Button:
	return _confirm_cancel

# ---------------------------------------------------------------- 构建
## 窗口: 屏幕正中、顶边在 TOP(任务手册那种摆法: 不贴角, 内容变长往下长)。位置能拖(标题那一行是把子), 记在设置文件里, 见 UiWindow
func _build_window() -> void:
	_window = PanelContainer.new()
	_window.add_theme_stylebox_override("panel", UiKit.panel_style())
	_window.anchor_left = 0.5
	_window.anchor_right = 0.5
	_window.offset_left = -WIDTH * 0.5
	_window.offset_right = WIDTH * 0.5
	_window.offset_top = TOP
	_window.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_window.grow_vertical = Control.GROW_DIRECTION_END
	_window.visible = false
	add_child(_window)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_window.add_child(box)

	# 标题这一行是把整个窗口拖走的把手(自己接鼠标, 里面的文字和弹簧不接)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	box.add_child(head)
	_title = UiKit.label(I18n.t("TRAITS"), UiKit.KEY, 18, head)
	_spring(head)
	_qp = UiKit.label("", UiKit.KEY, 16, head)
	_tp = UiKit.label("", UiKit.KEY, 16, head)
	_note = UiKit.label(_note_text(), UiKit.HINT, 12, box)
	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override("separation", 2)
	box.add_child(_rows_box)
	_status = UiKit.label("", UiKit.BAD, 13, box)
	_status.custom_minimum_size = Vector2(0.0, 18.0)   # 没有字的时候也占一行, 窗口不跟着跳
	_hint = UiKit.label(_hint_text(), UiKit.HINT, 12, box)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	box.add_child(foot)
	_spring(foot)
	_reset = UiKit.button(I18n.t("Reset"))
	_reset.pressed.connect(_ask_reset)
	foot.add_child(_reset)
	_close = UiKit.button(I18n.t("Close"))
	_close.pressed.connect(toggle_window)
	foot.add_child(_close)
	UiWindow.attach(self, _window, head, "traits")

func _spring(parent: Container) -> void:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)

## 重置的确认框: 铺满屏幕的一层挡住后面的鼠标并压暗, 中间一块面板写着说明和 Reset all / Cancel
func _build_confirm() -> void:
	_confirm = Control.new()
	_confirm.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm.visible = false
	add_child(_confirm)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.45)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm.add_child(dim)
	var panel := PanelContainer.new()
	# 它压在清单上面: 底板要不透明的, 不然后面的字会透上来
	var opaque := UiKit.panel_style()
	opaque.bg_color = Color(0.05, 0.06, 0.1, 1.0)
	panel.add_theme_stylebox_override("panel", opaque)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_confirm.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	_confirm_title = UiKit.label(I18n.t("Reset all traits?"), UiKit.TEXT, 18, box)
	_confirm_hint = UiKit.label("", UiKit.HINT, 12, box)
	_confirm_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_hint.custom_minimum_size = Vector2(320, 0)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	_confirm_yes = UiKit.button(I18n.t("Reset all"))
	_confirm_yes.pressed.connect(_do_reset)
	buttons.add_child(_confirm_yes)
	_confirm_cancel = UiKit.button(I18n.t("Cancel"))
	_confirm_cancel.pressed.connect(cancel_confirm)
	buttons.add_child(_confirm_cancel)
