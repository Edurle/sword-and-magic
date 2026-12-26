class_name SystemUI
extends CanvasLayer
## 系统菜单(Esc)和设置窗口(和 DNF 一样)。游戏流程不在这里: 开 / 关菜单由 Game 说了算(Game.menu_open, 人物锁输入), 这里只显示、发请求。
##
##   Esc              没有别的窗口要这一下的时候 Game 说开(Game.open_system_menu -> system_menu_requested -> open)。
##                    开着的时候这里排在输入链的最前面(节点在场景树里排在最后): Esc 逐级退回(确认框 -> 设置窗口 -> 系统菜单 -> 回到游戏),
##                    别的按键都截住, 人物 / 别的界面 / Game 都收不到; 只有换语言的键照旧放过去(和大地图一样)。
##                    改键等着按键的时候连它也截住(那时按键在 _input 里就收下了, 到不了 _unhandled_input)
##   系统菜单         三个按钮, 鼠标点: Options(换成设置窗口)/ Character Select(确认之后 Game.return_to_title: 先存盘再换回选人界面)/
##                    Quit Game(确认之后 Game.quit_game: 先存盘再退出)
##   设置窗口         两页: Game(语言、技能指令输入、出售确认、状态面板、命中震动、背景视差和三条音量)/
##                    Keys(每个动作两格键位: 点一格 = 等着按键, 右键 = 清掉, 改键的规则见 Settings)。改了立刻生效、记进设置文件。Back = 回到系统菜单(和 Esc 一样)
##   音量(任务 44)   背景音乐 / 音效 / 配音各一条滑块(0 ~ 100): 记在 Settings 的 [volume] 里, 拖的时候当场套到总线上(Sound.set_volume),
##                    写盘等松手(Settings.set_volume 的 persist / store_volumes; 关菜单的时候也写一遍)
##   模态             铺满屏幕的一层压暗并挡住鼠标; 别的窗口不关, 开在它后面。打开的时候把物品栏 / 技能界面的提示框收起来(on_open)
## 图层 15(main.tscn): 窗口提到最前(4)、横幅(5)、各处的提示框(10 / 11)和技能的重置确认框(12)的上面, 大地图(20)、黑屏过渡(100)的下面。
## 文字都过 I18n.t / f(见 i18n.gd): retranslate() 把写死的文字重写一遍, 换语言、改设置(也走它, 见 I18n.refresh_texts)都跟着换

## 系统菜单的按钮多大(和选人界面的按钮一样)
const MENU_BUTTON := Vector2(240.0, 36.0)
## 设置窗口两页一样大，切换语言或页签时保持位置不变。
const OPTIONS_SIZE := Vector2(680.0, 580.0)
## Game 页的开关, 从上到下: 设置里的名字(Settings.OPTIONS 的键)-> 这里的名字(英文原文, 翻译键)。下面的说明在 _paint_game_page 里写
const SWITCHES := [["commands", "Skill command input"], ["confirm_sell", "Confirm selling rare or better"], ["status_panel", "Status panel"], ["hit_shake", "Hit shake"], ["background_parallax", "Background parallax"]]
## 设置窗口里选项的名字多宽(一列对齐) / 开关的按钮多宽 / 一个语言的按钮多宽
const LABEL_WIDTH := 250.0
const SWITCH_WIDTH := 72.0
const LANGUAGE_WIDTH := 110.0
## 音量的滑块多宽 / 右边写数的标签多宽
const SLIDER_WIDTH := 216.0
const VALUE_WIDTH := 44.0
## 三条音量的名字(英文原文, 翻译键)
const VOLUME_NAMES := {"bgm": "BGM Volume", "sfx": "SFX Volume", "voice": "Voice Volume"}
## 按键那一页: 一排几个动作、动作的名字多宽、一格键位的按钮多大
const KEY_COLUMNS := 3
const KEY_LABEL_WIDTH := 104.0
const KEY_BUTTON := Vector2(60.0, 0.0)
## 单按这些键不算"按了一个键"(组合键不做, 等真正的键)
const MODIFIERS := [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]
## 要离开的那一种(确认框开着的时候)
const LEAVE_TITLE := "title"
const LEAVE_QUIT := "quit"

var game: Game = null
## 打开系统菜单时要收起来的东西: 物品栏 / 技能界面的提示框(鼠标停在底部那一排的格子上时它开着, 会留在压暗层的上面)。main.gd 接上
var on_open: Array[Callable] = []

## 铺满屏幕的一层: 压暗后面的画面, 挡住鼠标。它看不看得见 = 系统菜单开没开
var _shade: Control
## 系统菜单 / 设置窗口 / 确认框(后两个也在 _shade 里)
var _menu: Control
var _options: Control
var _confirm: Control
var _menu_title: Label
## Options / Character Select / Quit Game
var _menu_buttons: Array[Button] = []
var _menu_hint: Label
var _options_title: Label
var _tab_buttons: Array[Button] = []
var _game_page: Control
var _keys_page: Control
## 每种语言一个按钮(顺序同 I18n.locales)
var _lang_buttons: Array[Button] = []
## 开关的键(SWITCHES)-> 它的按钮 / 它下面那行说明
var _switch_buttons: Dictionary = {}
var _descriptions: Dictionary = {}
## 音量: 总线的名字 -> 滑块 / 写着数的标签
var _sliders: Dictionary = {}
var _slider_values: Dictionary = {}
## Game 页里选项的名字: [Label, 英文原文]。建的时候写的是当时的语言, 换了语言在 _paint_game_page 里重写一遍
## (以前漏了这一步: 游戏里按 F2 换语言, 这些名字还是英文——任务 60 加第三个开关的那张中文截图里看出来的)
var _option_labels: Array = []
## 动作 -> [第 1 格的按钮, 第 2 格的按钮] / 动作 -> 它的名字那一行
var _key_buttons: Dictionary = {}
var _key_labels: Dictionary = {}
var _keys_hint: Label
## 设置窗口最下面的一行: 刚做了什么 / 为什么没做成(过一会儿不自己清, 下一步操作时换掉)
var _status: Label
var _reset: Button
var _back: Button
## 确认框中间那块面板
var _confirm_panel: Control
var _confirm_title: Label
var _confirm_note: Label
var _confirm_note2: Label
var _confirm_yes: Button
var _confirm_no: Button
## 确认框开着的时候要离开的那一种("" = 没开着), 见 LEAVE_*
var _leaving := ""
## 正在等着按键的那一格: 动作名("" = 没在等)和第几格
var _capture_action := ""
var _capture_slot := -1

func _ready() -> void:
	_shade = Control.new()
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_shade.visible = false
	add_child(_shade)
	_dim(_shade, 0.6)
	_build_menu()
	_build_options()
	_build_confirm()
	_refresh_texts()   # 建好就把字写上(之后换语言 / 改设置的时候重写)

# ---------------------------------------------------------------- 输入
## 开着的时候排在输入链的最前面: Esc 逐级退回, 别的按键截住(换语言的键照旧放过去, 和大地图一样)。
## 改键等着按键的时候按键在 _input 里就收下了, 走不到这里。
## 放不放行看的是"是不是换语言的那个键"(is_action_pressed), 不看事件的类型: 真的按键是 InputEventKey, 按类型拦的话 F2 到不了 main.gd
## (测试里 _press 发的是 InputEventAction, 测不出来)
func _unhandled_input(event: InputEvent) -> void:
	if not is_open():
		return
	if event.is_action_pressed("ui_cancel"):
		back()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("switch_language"):
		pass   # 留给 main.gd
	elif event is InputEventKey or event is InputEventAction:
		get_viewport().set_input_as_handled()

## 改键等着按键: 这一下按键是给那一格的, 收下(别的界面的 _unhandled_input 和人物都收不到它——人物本来就锁着)。
## Esc = 取消这次改键; Shift / Ctrl / Alt 单按不算, 等真正的键
func _input(event: InputEvent) -> void:
	if _capture_action == "":
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	get_viewport().set_input_as_handled()
	if key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE:
		_cancel_capture()
		return
	var code := Settings.keycode_of(key)
	if code == KEY_NONE or MODIFIERS.has(code):
		return
	var action := _capture_action
	var slot := _capture_slot
	_end_capture()
	var result := Settings.bind(action, slot, code)
	if result["ok"]:
		if result["taken"] == "":
			_clear_status()
		else:
			_set_status(I18n.f("Swapped with %s", [I18n.t(_label_of(result["taken"]))]))
	else:
		_set_status(I18n.t("Every action keeps at least one key."))

# ---------------------------------------------------------------- 开 / 关 / 退回
## Game 说要打开系统菜单(接 system_menu_requested): 显示压暗的一层和系统菜单。
## 开不开得成由 Game 说了算(没在切换地点 / 大地图没开着 / 它自己没开着), 这里只管显示
func open() -> void:
	_shade.visible = true
	_menu.visible = true
	_options.visible = false
	_confirm.visible = false
	_leaving = ""
	_end_capture()
	_clear_status()
	for hider in on_open:
		hider.call()
	_refresh_texts()

## 关掉系统菜单 / 设置窗口 / 确认框, 人物恢复控制
func close() -> void:
	_end_capture()
	Settings.store_volumes()   # 拖着音量滑块的时候关了菜单, drag_ended 不一定来
	_leaving = ""
	_shade.visible = false
	_confirm.visible = false
	if game != null:
		game.close_system_menu()

## 系统菜单 / 设置窗口 / 确认框开着
func is_open() -> bool:
	return _shade.visible

## Esc 和 Back: 确认框 -> 设置窗口 -> 系统菜单 -> 回到游戏, 退一步
func back() -> void:
	if _leaving != "":
		_close_confirm()
	elif _options.visible:
		_show_menu()
	else:
		close()

## 系统菜单的按钮: Options / Character Select / Quit Game
func _on_menu(index: int) -> void:
	match index:
		0:
			_menu.visible = false
			_options.visible = true
		1:
			_open_confirm(LEAVE_TITLE)
		2:
			_open_confirm(LEAVE_QUIT)

# ---------------------------------------------------------------- 设置窗口
## 换页(0 = Game, 1 = Keys)
func _show_page(page: int) -> void:
	_end_capture()
	_clear_status()
	_game_page.visible = page == 0
	_keys_page.visible = page == 1
	_paint_tabs()

## 从设置窗口回到系统菜单
func _show_menu() -> void:
	_end_capture()
	_clear_status()
	_options.visible = false
	_menu.visible = true

## 开关换了一下: 记进设置(立刻生效, 界面的文字跟着重写, 见 Settings._changed)
func _on_switch(option: String) -> void:
	Settings.set_option(option, not Settings.option(option))

## 选了一种语言
func _on_language(id: String) -> void:
	I18n.set_locale(id)

## 恢复默认: 开关、音量和按键都回默认
func _reset_all() -> void:
	_end_capture()
	Settings.reset_options()
	Settings.reset_keys()
	Sound.apply_volumes()
	_set_status(I18n.t("Everything is back to the defaults."))

## 拖了一条音量(0 ~ 100): 记进设置、当场套到总线上。写盘等松手(拖一步写一次文件太密, 见 _on_volume_drag_ended)
func _on_volume(value: float, bus: String) -> void:
	Settings.set_volume(bus, value, false)
	Sound.set_volume(bus, Settings.volume(bus))

func _on_volume_drag_ended(_changed: bool) -> void:
	Settings.store_volumes()
	_paint_volumes()

## 点了一格键位: 等着按键
func _start_capture(action: String, slot: int) -> void:
	_end_capture()
	_capture_action = action
	_capture_slot = slot
	_paint_key(action, slot)
	_set_status(I18n.f("Press a key for %s  ·  %s: cancel", [I18n.t(_label_of(action)), SkillDB.action_key("ui_cancel")]))

## 一格键位上的鼠标: 右键 = 清掉这一格。它是这个动作仅剩的一个键的时候不清, 状态行写原因
func _on_key_input(event: InputEvent, action: String, slot: int) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_RIGHT:
		return
	if _capture_action != "":
		_cancel_capture()
	elif not Settings.clear_slot(action, slot):
		_set_status(I18n.t("Every action keeps at least one key."))
	else:
		_clear_status()
	(_key_buttons[action][slot] as Button).accept_event()

## 等按键的那一格恢复成键名
func _end_capture() -> void:
	if _capture_action == "":
		return
	var action := _capture_action
	_capture_action = ""
	_paint_key(action, _capture_slot)
	_capture_slot = -1

func _cancel_capture() -> void:
	_end_capture()
	_clear_status()

# ---------------------------------------------------------------- 确认框
## 返回角色选择 / 退出游戏之前先问一声: leaving 是 LEAVE_TITLE / LEAVE_QUIT
func _open_confirm(leaving: String) -> void:
	_leaving = leaving
	_write_confirm()
	# 确认框比系统菜单小: 菜单先藏起来, 不然它的标题和提示从确认框的上下露出来
	_menu.visible = false
	_confirm.visible = true

func _close_confirm() -> void:
	_leaving = ""
	_confirm.visible = false
	_menu.visible = true

## 确认框的 Yes: 回到游戏(解锁人物)再去存盘、换场景 / 退出(Game 的事)
func _confirm_leave() -> void:
	var leaving := _leaving
	close()
	if game == null:
		return
	if leaving == LEAVE_TITLE:
		game.return_to_title()
	else:
		game.quit_game()

func _write_confirm() -> void:
	var title := _leaving == LEAVE_TITLE
	_confirm_title.text = I18n.t("Return to character select?") if title else I18n.t("Quit the game?")
	_confirm_note.text = I18n.t("Your progress is saved first.")
	# 地牢里返回角色选择 = 这一趟不要了(走到哪儿、这一趟的记录不存)
	var dungeon := title and game != null and game.place is Dungeon
	_confirm_note2.text = I18n.t("The current dungeon run is left behind.") if dungeon else ""
	_confirm_note2.visible = dungeon
	_confirm_yes.text = I18n.t("Character Select") if title else I18n.t("Quit")
	_confirm_no.text = I18n.t("Cancel")

# ---------------------------------------------------------------- 文字
## 换了语言 / 按键 / 设置(I18n 换了之后会在场景树里找有这个方法的节点): 写死的文字重写一遍, 键帽和开关跟着现在的设置走
func retranslate() -> void:
	if _menu_title == null:
		return
	_refresh_texts()

## 把系统菜单 / 设置窗口 / 开着的确认框里的字都重写一遍
func _refresh_texts() -> void:
	_menu_title.text = I18n.t("SYSTEM")
	var texts := [I18n.t("Options"), I18n.t("Character Select"), I18n.t("Quit Game")]
	for i in _menu_buttons.size():
		_menu_buttons[i].text = texts[i]
	_menu_hint.text = I18n.f("%s  back", [SkillDB.action_key("ui_cancel")])
	_options_title.text = I18n.t("Options")
	_paint_tabs()
	_paint_game_page()
	_paint_keys()
	_keys_hint.text = I18n.f("Click a key to change it  ·  right-click: clear  ·  %s: cancel", [SkillDB.action_key("ui_cancel")])
	_reset.text = I18n.t("Reset to defaults")
	_back.text = I18n.t("Back")
	if _leaving != "":
		_write_confirm()

## 两个页签: 选中的那个金字
func _paint_tabs() -> void:
	var keys_page := _keys_page.visible
	for i in _tab_buttons.size():
		_tab_buttons[i].text = I18n.t("Keys") if i == 1 else I18n.t("Game")
		_tab_buttons[i].add_theme_color_override("font_color", UiKit.KEY if (i == 1) == keys_page else UiKit.TEXT)

## Game 页: 语言按钮(当前的金字)、开关的 ON / OFF 和它们下面的说明(状态面板那一句带着它的热键, 键帽从输入映射读)
func _paint_game_page() -> void:
	for pair: Array in _option_labels:
		(pair[0] as Label).text = I18n.t(pair[1])
	var locales := I18n.locales()
	for i in _lang_buttons.size():
		_lang_buttons[i].text = I18n.locale_name(locales[i])
		_lang_buttons[i].add_theme_color_override("font_color", UiKit.KEY if locales[i] == I18n.current() else UiKit.TEXT)
	for option: String in _switch_buttons:
		(_switch_buttons[option] as Button).text = I18n.t("ON") if Settings.option(option) else I18n.t("OFF")
	if SkillDB.command_refund() > 0.0:
		(_descriptions["commands"] as Label).text = I18n.f("Tap a skill's command to cast it: %s%% of its MP cost comes back.", [SkillDB.command_refund_text()])
	else:
		(_descriptions["commands"] as Label).text = I18n.t("Tap a skill's command to cast it without using the skill bar.")
	(_descriptions["confirm_sell"] as Label).text = I18n.t("The shop asks before selling rare, epic or legendary gear.")
	(_descriptions["hit_shake"] as Label).text = I18n.t("Brief camera movement on heavy hits and finishers.")
	(_descriptions["background_parallax"] as Label).text = I18n.t("Turn off to reduce background motion as you move.")
	(_descriptions["status_panel"] as Label).text = I18n.f("The top-right panel in dungeons. %s hides it too.", [SkillDB.action_key("toggle_status_panel")])
	_paint_volumes()

## 音量的三条滑块和右边的数(不触发 value_changed)
func _paint_volumes() -> void:
	for bus: String in _sliders:
		var v := Settings.volume(bus)
		(_sliders[bus] as HSlider).set_value_no_signal(v)
		(_slider_values[bus] as Label).text = str(roundi(v))

## Keys 页: 每个动作的名字, 每一格键位写键名(空格位是 —), 正在等着按键的那一格写 ...
func _paint_keys() -> void:
	for entry: Array in Settings.ACTIONS:
		(_key_labels[entry[0]] as Label).text = I18n.t(entry[1])
		var codes := Settings.keys_of(entry[0])
		for slot in Settings.SLOTS:
			if entry[0] == _capture_action and slot == _capture_slot:
				continue
			_paint_key_text(entry[0], slot, Settings.key_text(codes[slot]) if codes[slot] != KEY_NONE else "—")

func _paint_key(action: String, slot: int) -> void:
	if _capture_action == action and _capture_slot == slot:
		_paint_key_text(action, slot, "...")
	else:
		var code := Settings.keys_of(action)[slot]
		_paint_key_text(action, slot, Settings.key_text(code) if code != KEY_NONE else "—")

## 一格键位的字和颜色: 等着按键的那一格是金的
func _paint_key_text(action: String, slot: int, text: String) -> void:
	var b: Button = _key_buttons[action][slot]
	b.text = text
	var waiting := _capture_action == action and _capture_slot == slot
	b.add_theme_color_override("font_color", UiKit.KEY if waiting else UiKit.TEXT)

func _set_status(text: String) -> void:
	_status.text = text

func _clear_status() -> void:
	_status.text = ""

## 动作在设置窗口里的名字(英文原文, 翻译键); 表里没有的动作返回它的名字
static func _label_of(action: String) -> String:
	for entry: Array in Settings.ACTIONS:
		if entry[0] == action:
			return entry[1]
	return action

# ---------------------------------------------------------------- 读画面上的字(测试 / 截图用)
func menu_visible() -> bool:
	return _menu.visible

func options_visible() -> bool:
	return _options.visible

## 现在是哪一页: 0 = Game, 1 = Keys(设置窗口没开着时是 -1)
func page() -> int:
	if not _options.visible:
		return -1
	return 1 if _keys_page.visible else 0

func confirm_visible() -> bool:
	return _confirm.visible

func menu_button(index: int) -> Button:
	return _menu_buttons[index]

func menu_title_text() -> String:
	return _menu_title.text

func menu_hint_text() -> String:
	return _menu_hint.text

func options_title_text() -> String:
	return _options_title.text

func tab_button(index: int) -> Button:
	return _tab_buttons[index]

## 动作 action 在按键那一页里的名字(已翻译)
func key_label_text(action: String) -> String:
	return (_key_labels[action] as Label).text

func language_button(index: int) -> Button:
	return _lang_buttons[index]

## Game 页里选项 key 的名字那一行现在写的什么(已翻译; 没有这个名字时是 "")
func option_label_text(key: String) -> String:
	for pair: Array in _option_labels:
		if pair[1] == key:
			return (pair[0] as Label).text
	return ""

## 开关 option(SWITCHES 里的一个)的那个按钮(ON / OFF)
func switch_button(option: String) -> Button:
	return _switch_buttons[option]

## 开关 option 下面那行说明
## 音量那条滑块现在指着几(0 ~ 100; 测试 / 截图用)
func volume_value(bus: String) -> float:
	return (_sliders[bus] as HSlider).value if _sliders.has(bus) else -1.0

func volume_slider(bus: String) -> HSlider:
	return _sliders.get(bus)

func description_text(option: String) -> String:
	return (_descriptions[option] as Label).text

## 动作 action 第 slot 格键位的按钮
func key_button(action: String, slot: int) -> Button:
	return _key_buttons[action][slot]

func keys_hint_text() -> String:
	return _keys_hint.text

func status_text() -> String:
	return _status.text

func reset_button() -> Button:
	return _reset

func back_button() -> Button:
	return _back

func confirm_title_text() -> String:
	return _confirm_title.text

## 确认框里的两行说明(第二行只在地牢里返回角色选择的时候有), 已翻译
func confirm_note_texts() -> PackedStringArray:
	var texts: PackedStringArray = [_confirm_note.text]
	if _confirm_note2.visible:
		texts.append(_confirm_note2.text)
	return texts

func confirm_yes() -> Button:
	return _confirm_yes

func confirm_no() -> Button:
	return _confirm_no

## 正在等着按键的那一格: {"action": 动作名("" = 没在等), "slot": 第几格}
func capturing() -> Dictionary:
	return {"action": _capture_action, "slot": _capture_slot}

## 系统菜单 / 设置窗口 / 确认框的面板在屏幕上占的矩形
func menu_rect() -> Rect2:
	return _menu.get_global_rect()

func options_rect() -> Rect2:
	return _options.get_global_rect()

func confirm_rect() -> Rect2:
	return _confirm_panel.get_global_rect()

# ---------------------------------------------------------------- 构建
## 压暗的一层
func _dim(parent: Control, alpha: float) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, alpha)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(dim)

## parent 里屏幕正中的一块面板: 满屏幕的居中容器 + 里面的面板。不透明: 这些面板压在别的窗口上面, 半透明的话后面的字会透出来叠在一起
func _centered(parent: Control) -> PanelContainer:
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.panel_style(Color.TRANSPARENT, true))
	center.add_child(panel)
	return panel

func _spring(parent: Container) -> void:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)

## 上下留一段空
func _gap(parent: Container, height: float) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0.0, height)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)

## 横排的开头空出 width 这么宽(不接鼠标)
func _indent(parent: Container, width: float) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(width, 0.0)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)

## 系统菜单: 屏幕正中, 标题 + 三个按钮 + 一行提示
func _build_menu() -> void:
	_menu = _centered(_shade)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_menu.add_child(box)
	_menu_title = UiKit.label("", UiKit.KEY, 18, box)
	_menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i in 3:
		var b := UiKit.button("")
		b.custom_minimum_size = MENU_BUTTON
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(_on_menu.bind(i))
		box.add_child(b)
		_menu_buttons.append(b)
	_menu_hint = UiKit.label("", UiKit.HINT, 12, box)
	_menu_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

## 设置窗口: 屏幕正中、固定大小。标题 + Back,两个页签,一页(Game / Keys),最下面状态行 + Reset to defaults
func _build_options() -> void:
	_options = _centered(_shade)
	_options.custom_minimum_size = OPTIONS_SIZE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_options.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	box.add_child(head)
	_options_title = UiKit.label("", UiKit.KEY, 18, head)
	_spring(head)
	_back = UiKit.button("")
	_back.pressed.connect(back)
	head.add_child(_back)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	box.add_child(tabs)
	for i in 2:
		var t := UiKit.button("")
		t.pressed.connect(_show_page.bind(i))
		tabs.add_child(t)
		_tab_buttons.append(t)
	# 两页一样大(撑满窗口里剩下的一块), 换页只换显示
	_game_page = _page(box)
	_keys_page = _page(box)
	_build_game_page()
	_build_keys_page()
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	box.add_child(foot)
	_status = UiKit.label("", UiKit.HINT, 12, foot)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	_reset = UiKit.button("")
	_reset.pressed.connect(_reset_all)
	foot.add_child(_reset)
	_show_page(0)

## 设置窗口里的一页: 撑满窗口里剩下的一块
func _page(parent: Container) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 4)
	parent.add_child(page)
	return page

## Game 页: 语言(每种语言一个按钮)、五个开关(SWITCHES), 开关下面各一行说明, 再下面三条音量
func _build_game_page() -> void:
	_game_page.add_theme_constant_override("separation", 3)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_game_page.add_child(row)
	_option_label(row, "Language")
	for id in I18n.locales():
		var b := UiKit.button(I18n.locale_name(id))
		b.custom_minimum_size = Vector2(LANGUAGE_WIDTH, 0.0)
		b.pressed.connect(_on_language.bind(id))
		row.add_child(b)
		_lang_buttons.append(b)
	_gap(_game_page, 6.0)
	for entry: Array in SWITCHES:
		var option: String = entry[0]
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		_game_page.add_child(line)
		_option_label(line, entry[1])
		var sw := UiKit.button("")
		sw.custom_minimum_size = Vector2(SWITCH_WIDTH, 0.0)
		sw.pressed.connect(_on_switch.bind(option))
		line.add_child(sw)
		_switch_buttons[option] = sw
		# 说明从开关的按钮下面开始(前面空出选项名字那么宽), 太长了折行
		var under := HBoxContainer.new()
		under.add_theme_constant_override("separation", 6)
		_game_page.add_child(under)
		_indent(under, LABEL_WIDTH)
		var desc := UiKit.label("", UiKit.HINT, 12, under)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_descriptions[option] = desc
		_gap(_game_page, 4.0)
	# 音量(任务 44): 背景音乐 / 音效 / 配音各一条滑块, 右边写着多少(0 ~ 100)
	for bus: String in Settings.BUSES:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		_game_page.add_child(line)
		_option_label(line, VOLUME_NAMES[bus])
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 100.0
		slider.step = 1.0
		slider.custom_minimum_size = Vector2(SLIDER_WIDTH, 0.0)
		slider.focus_mode = Control.FOCUS_NONE   # 不吃方向键(开着菜单的时候别的按键都该截住)
		slider.value_changed.connect(_on_volume.bind(bus))
		slider.drag_ended.connect(_on_volume_drag_ended)
		line.add_child(slider)
		_sliders[bus] = slider
		var value := UiKit.label("", UiKit.TEXT, 14, line)
		value.custom_minimum_size.x = VALUE_WIDTH
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_slider_values[bus] = value
		_gap(_game_page, 6.0)

## Game 页里一个选项的名字(先空着)和它的英文原文(翻译键), 记进 _option_labels: 文字由 _paint_game_page 按现在的语言写(_ready 的末尾、换语言、改设置的时候各写一遍)
func _option_label(parent: Container, key: String) -> Label:
	var label := UiKit.label("", UiKit.TEXT, 14, parent)
	label.custom_minimum_size.x = LABEL_WIDTH
	_option_labels.append([label, key])
	return label

## Keys 页: 能改键的动作排成几列, 每个动作是名字 + 两格键位; 最下面一行写怎么操作
func _build_keys_page() -> void:
	var grid := GridContainer.new()
	grid.columns = KEY_COLUMNS
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 4)
	_keys_page.add_child(grid)
	for entry: Array in Settings.ACTIONS:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 4)
		grid.add_child(cell)
		var name_label := UiKit.label("", UiKit.TEXT, 13, cell)
		name_label.custom_minimum_size.x = KEY_LABEL_WIDTH
		_key_labels[entry[0]] = name_label
		var buttons: Array[Button] = []
		for slot in Settings.SLOTS:
			var b := UiKit.button("")
			b.custom_minimum_size = KEY_BUTTON
			b.add_theme_font_size_override("font_size", 13)
			b.pressed.connect(_start_capture.bind(entry[0], slot))
			b.gui_input.connect(_on_key_input.bind(entry[0], slot))
			cell.add_child(b)
			buttons.append(b)
		_key_buttons[entry[0]] = buttons
	_gap(_keys_page, 6.0)
	_keys_hint = UiKit.label("", UiKit.HINT, 12, _keys_page)

## 确认框: 铺满屏幕的一层压暗并挡住鼠标, 中间一块不透明的面板: 标题、说明、两个按钮
func _build_confirm() -> void:
	_confirm = Control.new()
	_confirm.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm.visible = false
	_shade.add_child(_confirm)
	_dim(_confirm, 0.35)
	var panel := _centered(_confirm)
	_confirm_panel = panel
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	_confirm_title = UiKit.label("", UiKit.TEXT, 18, box)
	_confirm_note = UiKit.label("", UiKit.HINT, 13, box)
	_confirm_note2 = UiKit.label("", UiKit.HINT, 13, box)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	_confirm_yes = UiKit.button("")
	_confirm_yes.pressed.connect(_confirm_leave)
	buttons.add_child(_confirm_yes)
	_confirm_no = UiKit.button("")
	_confirm_no.pressed.connect(_close_confirm)
	buttons.add_child(_confirm_no)
