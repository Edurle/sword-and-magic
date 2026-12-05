class_name TitleScreen
extends CanvasLayer
## 选人界面(和 DNF 的角色选择一样): 游戏的入口场景(project.godot 的主场景)。
## 一个角色栏: 有角色时写着名字 / 等级 / 经验 / 通关过几个地牢, 下面是 GAME START(进游戏: 那边开局读档)、
## DELETE CHARACTER(先弹确认框——删了就找不回来, DNF 也是)、QUIT; 没有角色时是 CREATE CHARACTER(进游戏: 那边新建人物并存档)、QUIT。
## 按键: ↑ ↓(W S 也行)选, Enter / J 确认, Esc 退出(确认框开着时是取消), F2 换语言; 鼠标也能点。
## 这里只看存档的摘要(SaveDB.summary), 读档 / 新建的规则在 main.tscn 的 Game 里: 进游戏 = 换到那个场景。
## 文字都过 I18n.t / f(见 i18n.gd): 写死的记着是哪几个控件, 换语言的时候 retranslate() 重写一遍。

## 选了"游戏开始" / "创建角色": 要进游戏了(launches 为 true 时接着换场景)
signal play_requested

const KEY := UiKit.KEY
const TEXT := UiKit.TEXT
const HINT := UiKit.HINT
## 进游戏换到哪个场景
const MAIN_SCENE := "res://scenes/main.tscn"
## 这个场景自己(project.godot 的主场景): 游戏里返回角色选择时换回它(Game.return_to_title)
const SCENE := "res://scenes/title.tscn"
## 游戏名在 project.godot 的哪一项
const NAME_SETTING := "application/config/name"
## 按钮多大 / 角色栏那一块多宽
const BUTTON_SIZE := Vector2(260.0, 36.0)
const CARD_WIDTH := 440.0

## 进游戏时换不换场景: 测试里设成 false, 只收 play_requested
var launches := true

var _root: Control
## 游戏名 / "SELECT CHARACTER" / 最下面那行操作提示
var _title: Label
var _heading: Label
var _hint: Label
## 角色栏那一块: 名字、等级、经验 / 通关过几个地牢
var _slot_name: Label
var _slot_level: Label
var _slot_detail: Label
var _start: Button
var _delete: Button
var _quit: Button
## 删除角色的确认框: 铺满屏幕的一层(挡住后面的鼠标)+ 中间的面板
var _confirm: Control
var _confirm_title: Label
var _confirm_line: Label
var _confirm_note: Label
var _confirm_yes: Button
var _confirm_no: Button
var _confirm_hint: Label
## 选中的是现在显示着的按钮里的第几个(有角色时 3 个, 没有角色时没有 DELETE CHARACTER)
var _selected := 0
## 存档的摘要(SaveDB.summary); 空的 = 没有角色
var _summary: Dictionary = {}

func _ready() -> void:
	# 操作提示里的键帽从输入映射读: 先把玩家改过的按键套上(Settings)
	Settings.ensure_loaded()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.10)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)

	_title = UiKit.label("", KEY, 40, box)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	_title.add_theme_constant_override("outline_size", 6)
	_heading = UiKit.label("", HINT, 15, box)
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# 角色栏
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.panel_style())
	card.custom_minimum_size.x = CARD_WIDTH
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(card)
	var card_box := VBoxContainer.new()
	card_box.add_theme_constant_override("separation", 6)
	card.add_child(card_box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	card_box.add_child(head)
	_slot_name = UiKit.label("", TEXT, 18, head)
	_spring(head)
	_slot_level = UiKit.label("", KEY, 18, head)
	_slot_detail = UiKit.label("", HINT, 13, card_box)

	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	box.add_child(buttons)
	_start = _button(buttons)
	_delete = _button(buttons)
	_quit = _button(buttons)

	_hint = UiKit.label("", HINT, 12, box)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_build_confirm()
	refresh()

# ---------------------------------------------------------------- 输入
func _unhandled_input(event: InputEvent) -> void:
	if _confirm.visible:
		# 确认框开着: Enter / J 真的删, Esc 取消; 它的两个按钮鼠标能点
		if event.is_action_pressed("ui_cancel"):
			_close_confirm()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("ui_accept") or event.is_action_pressed("attack"):
			_delete_now()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("move_down") or event.is_action_pressed("ui_down"):
		_move(1)
	elif event.is_action_pressed("move_up") or event.is_action_pressed("ui_up"):
		_move(-1)
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("attack"):
		_activate(_shown()[_selected])
	elif event.is_action_pressed("ui_cancel"):
		_exit_game()
	elif event.is_action_pressed("switch_language"):
		I18n.next_locale()   # 各界面的文字由 I18n 挨个调 retranslate 换掉

## 选中的按钮挪 step 个(转圈)
func _move(step: int) -> void:
	var n := _shown().size()
	if n > 0:
		_selected = wrapi(_selected + step, 0, n)
	_paint()

## 选了一个按钮
func _activate(b: Button) -> void:
	if b == _start:
		play_requested.emit()
		if launches:
			get_tree().change_scene_to_file(MAIN_SCENE)
	elif b == _delete:
		_open_confirm()
	elif b == _quit:
		_exit_game()

func _exit_game() -> void:
	get_tree().quit()

## 鼠标停在一个按钮上: 选中跟着挪过去
func _hover(b: Button) -> void:
	var i := _shown().find(b)
	if i >= 0 and i != _selected:
		_selected = i
		_paint()

# ---------------------------------------------------------------- 删除角色
## 弹确认框
func _open_confirm() -> void:
	_write_confirm()
	_confirm.visible = true

func _close_confirm() -> void:
	_confirm.visible = false

## 真的删了: 存档文件删掉, 角色栏变成空的(创建角色), 选中的回到第一个按钮
func _delete_now() -> void:
	_confirm.visible = false
	SaveDB.erase()
	_selected = 0
	refresh()

## 确认框里的字: 谁、几级, 删了找不回来
func _write_confirm() -> void:
	_confirm_title.text = I18n.t("Delete this character?")
	var lv := int(_summary.get("level", 1))
	_confirm_line.text = "%s  ·  Lv.%d" % [I18n.t("PLAYER"), lv]
	_confirm_note.text = I18n.t("The save file is deleted for good. This cannot be undone.")
	_confirm_yes.text = I18n.t("Delete")
	_confirm_no.text = I18n.t("Cancel")
	_confirm_hint.text = I18n.f("%s  delete      %s  cancel", [SkillDB.action_key("ui_accept"), SkillDB.action_key("ui_cancel")])

# ---------------------------------------------------------------- 刷新
## 重读存档的摘要: 角色栏、按钮(有角色 = 开始 / 删除, 没有角色 = 创建)和它们的字都重写一遍
func refresh() -> void:
	_summary = SaveDB.summary()
	_delete.visible = not _summary.is_empty()
	_selected = clampi(_selected, 0, maxi(_shown().size() - 1, 0))
	_write_texts()
	if _confirm.visible:
		_write_confirm()
	_paint()

## 换了语言(I18n 换了语言之后会在场景树里找有这个方法的节点): 写死的文字重写一遍, 角色栏里的字和确认框里的字也跟着重写
## (确认框没开着也写: 下次弹出来就是新语言)
func retranslate() -> void:
	if _title == null:
		return
	_write_texts()
	_write_confirm()

## 游戏名、标题、角色栏、按钮、操作提示(已翻译)
func _write_texts() -> void:
	_title.text = str(ProjectSettings.get_setting(NAME_SETTING, ""))
	_heading.text = I18n.t("SELECT CHARACTER")
	var has := not _summary.is_empty()
	_start.text = I18n.t("GAME START") if has else I18n.t("CREATE CHARACTER")
	_delete.text = I18n.t("DELETE CHARACTER")
	_quit.text = I18n.t("QUIT")
	if has:
		_slot_name.text = I18n.t("PLAYER")
		_slot_level.text = "Lv.%d" % int(_summary["level"])
		_slot_detail.text = _progress_text()
	else:
		_slot_name.text = I18n.t("EMPTY SLOT")
		_slot_level.text = ""
		_slot_detail.text = I18n.t("Create a character to start playing.")
	_hint.text = I18n.f("%s / %s  select      %s  confirm      %s  quit      %s  language",
		[SkillDB.action_key("move_up"), SkillDB.action_key("move_down"), SkillDB.action_key("ui_accept"), SkillDB.action_key("ui_cancel"), SkillDB.action_key("switch_language")])

## 角色栏里的第二行(已翻译): 经验(满级写 EXP MAX)和通关过几个地牢
func _progress_text() -> String:
	var exp_text := I18n.t("EXP MAX")
	if int(_summary["next"]) > 0:
		exp_text = I18n.f("EXP %s / %s", [I18n.num(int(_summary["exp"])), I18n.num(int(_summary["next"]))])
	return "%s      ·      %s" % [exp_text, I18n.n("%d dungeon cleared", "%d dungeons cleared", int(_summary["cleared"]), [int(_summary["cleared"])])]

## 现在显示着的按钮, 从上到下
func _shown() -> Array[Button]:
	var result: Array[Button] = []
	for b: Button in [_start, _delete, _quit]:
		if b.visible:
			result.append(b)
	return result

## 选中的那个画成金的(字和边), 别的恢复
func _paint() -> void:
	var shown := _shown()
	for i in shown.size():
		_style(shown[i], i == _selected)

# ---------------------------------------------------------------- 读画面上的字(测试 / 截图用)
func slot_name_text() -> String:
	return _slot_name.text

func slot_level_text() -> String:
	return _slot_level.text

func slot_detail_text() -> String:
	return _slot_detail.text

func start_text() -> String:
	return _start.text

func delete_text() -> String:
	return _delete.text

func quit_text() -> String:
	return _quit.text

func hint_text() -> String:
	return _hint.text

func heading_text() -> String:
	return _heading.text

func title_text() -> String:
	return _title.text

## 选中的是显示着的按钮里的第几个
func selected() -> int:
	return _selected

func start_button() -> Button:
	return _start

func delete_button() -> Button:
	return _delete

func quit_button() -> Button:
	return _quit

func confirm_open() -> bool:
	return _confirm.visible

func confirm_title_text() -> String:
	return _confirm_title.text

## 确认框里写着的是谁(名字 · 等级)
func confirm_line_text() -> String:
	return _confirm_line.text

func confirm_note_text() -> String:
	return _confirm_note.text

func confirm_hint_text() -> String:
	return _confirm_hint.text

func confirm_delete() -> Button:
	return _confirm_yes

func confirm_cancel() -> Button:
	return _confirm_no

# ---------------------------------------------------------------- 构建
## 一排按钮: 一样的尺寸、居中; 鼠标停上去就选中它, 点一下等于按它
func _button(parent: Container) -> Button:
	var b := UiKit.button("")
	b.custom_minimum_size = BUTTON_SIZE
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.mouse_entered.connect(_hover.bind(b))
	b.pressed.connect(_activate.bind(b))
	parent.add_child(b)
	return b

## 选中的按钮: 金字 + 金边; 没选中的: 白字 + 淡边
func _style(b: Button, on: bool) -> void:
	b.add_theme_color_override("font_color", KEY if on else TEXT)
	b.add_theme_color_override("font_hover_color", KEY)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.11, 0.16, 0.95)
	sb.set_corner_radius_all(6)
	sb.set_border_width_all(1)
	sb.border_color = KEY if on else Color(1.0, 1.0, 1.0, 0.14)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(state, sb)

func _spring(parent: Container) -> void:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)

## 删除角色的确认框: 铺满屏幕的一层挡住后面的鼠标并压暗, 中间一块面板写着是谁、删了找不回来, Delete / Cancel
func _build_confirm() -> void:
	_confirm = Control.new()
	_confirm.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm.visible = false
	add_child(_confirm)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.7)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm.add_child(center)
	var panel := PanelContainer.new()
	# 这一块不透明: 对话框正好压在角色栏和按钮上, 用半透明的面板后面的字会透过来叠在一起
	var style := UiKit.panel_style()
	style.bg_color.a = 1.0
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	_confirm_title = UiKit.label("", TEXT, 18, box)
	_confirm_line = UiKit.label("", HINT, 14, box)
	_confirm_note = UiKit.label("", UiKit.BAD, 13, box)
	_confirm_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_note.custom_minimum_size = Vector2(320, 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	_confirm_yes = UiKit.button("")
	_confirm_yes.pressed.connect(_delete_now)
	row.add_child(_confirm_yes)
	_confirm_no = UiKit.button("")
	_confirm_no.pressed.connect(_close_confirm)
	row.add_child(_confirm_no)
	_confirm_hint = UiKit.label("", HINT, 12, box)
	_confirm_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
