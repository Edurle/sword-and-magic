class_name TitleScreen
extends CanvasLayer
## 选人界面(和 DNF 的角色选择一样): 游戏的入口场景(project.godot 的主场景)。
## 角色栏按两列排，单击选择，双击已有角色直接开始。经验和通关数显示在名单下方。
## 选中了有角色的: GAME START(进游戏: 那边开局读档)、DELETE CHARACTER(先弹确认框——删了就找不回来, DNF 也是)、QUIT;
## 选中了空的: CREATE CHARACTER(起名 → 选基础职业 → 进游戏: 那边新建人物并存档)、QUIT。
## 按键: ← →(A D 也行)换角色栏, ↑ ↓(W S 也行)选按钮, Enter / J 确认, Esc 退出(确认框 / 创建角色开着的时候是取消), F2 换语言; 鼠标也能点。
## 起名那一步例外: 名字框拿着键盘焦点, 别的键都是往名字里打的(J 也是), 只有回车定下名字。
## 这里只看存档的摘要(SaveDB.summary_at), 读档 / 新建的规则在 main.tscn 的 Game 里: 进游戏 = 换到那个场景;
## 创建角色定下的名字和职业经 Game.new_name / new_class 带过去。选中的是第几个角色栏记在 SaveDB.slot(进游戏 / 删除都对着它)。
## 文字都过 I18n.t / f(见 i18n.gd): 写死的记着是哪几个控件, 换语言的时候 retranslate() 重写一遍。人物的名字不过翻译(玩家起的, 原样显示)。

## 选了"游戏开始" / 创建好了角色: 要进游戏了(launches 为 true 时接着换场景)
signal play_requested

## 进游戏换到哪个场景
const MAIN_SCENE := "res://scenes/main.tscn"
## 这个场景自己(project.godot 的主场景): 游戏里返回角色选择时换回它(Game.return_to_title)
const SCENE := "res://scenes/title.tscn"
## 游戏名在 project.godot 的哪一项
const NAME_SETTING := "application/config/name"
## 一屏两列四行。槽位数由职业表决定。
const CARD_SIZE := Vector2(255.0, 82.0)
const CLASS_CARD_SIZE := Vector2(236.0, 46.0)
## 创建角色时一排职业卡片一共这么宽(四张 236 的卡片 + 中间的缝), 卡片之间隔多少。基础职业超过四个卡片就变窄, 一排永远放得下
## (第五个基础职业是女战士, 再多下去按 236 宽会顶到屏幕两边); 头像照旧
const CLASS_ROW_WIDTH := 968.0
const CLASS_CARD_GAP := 8.0
## 职业卡片上头像多大(任务 44): 职业名下面
const PORTRAIT_SIZE := Vector2(90.0, 154.0)

## 创建角色的面板走到哪一步了(没开着 / 起名 / 选职业)
enum Step { NONE, NAME, CLASS }

## 进游戏时换不换场景: 测试里设成 false, 只收 play_requested
var launches := true

var _root: Control
var _stage: Control
var _title: Label
var _subtitle: Label
var _heading: Label
var _hint: Label
var _hero_name: Label
var _count: Label
var _detail: Label
var _cards: Array[Button] = []
var _scroll: ScrollContainer
var _card_name: Array[Label] = []
var _card_level: Array[Label] = []
## 选中的是第几个角色栏; 每一栏存档的摘要(SaveDB.summary_at), 空的 = 没有角色
var _slot := 0
var _summaries: Array = []
var _start: Button
var _delete: Button
var _quit: Button
## 选中的是现在显示着的按钮里的第几个(有角色时 3 个, 没有角色时没有 DELETE CHARACTER)
var _selected := 0
## 存档的摘要: 现在选中的那一栏的
var _summary: Dictionary = {}
## 删除角色的确认框: 铺满屏幕的一层(挡住后面的鼠标)+ 中间的面板
var _confirm: Control
var _confirm_title: Label
var _confirm_line: Label
var _confirm_note: Label
var _confirm_yes: Button
var _confirm_no: Button
var _confirm_hint: Label
## 创建角色的面板: 铺满屏幕的一层 + 中间的面板。第一步起名, 第二步选基础职业
var _create: Control
var _create_title: Label
var _create_step: Step = Step.NONE
var _name_label: Label
var _name: LineEdit
var _name_note: Label
var _class_label: Label
var _class_row: HBoxContainer
var _class_cards: Array[Button] = []
var _class_desc: Label
## 选中的是第几个基础职业
var _chosen := 0
var _create_ok: Button
var _create_back: Button
var _create_cancel: Button
var _create_hint: Label

func _ready() -> void:
	# 操作提示里的键帽从输入映射读: 先把玩家改过的按键套上(Settings)
	Settings.ensure_loaded()
	Sound.play_music(AudioDB.bgm("title"))   # 选人界面的背景音乐(audio.json 的 bgm.title)
	UiKit.install_skin(get_tree())   # 界面的皮肤(字体 / 按钮 / 鼠标指针, data/ui_skin.json)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	# 贴图和人物分层。换档只重画人物，背景仍用皮肤里指定的场景。
	var bg := ColorRect.new()
	bg.color = TitleArt.DARK
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)
	if SkinDB.title_bg() != "":
		var picture := TextureRect.new()
		picture.texture = Art.texture(SkinDB.title_bg())
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picture.set_anchors_preset(Control.PRESET_FULL_RECT)
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_root.add_child(picture)
	_stage = _surface(_root, Rect2(0, 0, 1280, 720))
	_stage.draw.connect(_draw_stage)
	_title = _caption(_root, Rect2(30, 8, 616, 83), TitleArt.LIGHT, 59)
	_title.add_theme_font_override("font", TitleArt.serif())
	_title.add_theme_constant_override("outline_size", 6)
	_title.add_theme_color_override("font_shadow_color", TitleArt.DARK)
	_title.add_theme_constant_override("shadow_offset_y", 4)
	_subtitle = _caption(_root, Rect2(135, 88, 406, 32), TitleArt.LIGHT, 16)
	_subtitle.add_theme_font_override("font", TitleArt.serif())
	_hero_name = _caption(_root, Rect2(28, 576, 620, 55), TitleArt.PAPER, 29)
	_hero_name.add_theme_font_override("font", TitleArt.serif())
	_hero_name.add_theme_constant_override("outline_size", 5)
	_hint = _caption(_root, Rect2(30, 675, 1220, 33), TitleArt.PAPER, 15)

	var panel := _surface(_root, TitleArt.PANEL)
	panel.draw.connect(TitleArt.panel.bind(panel))
	_heading = _caption(panel, Rect2(26, 10, 532, 46), TitleArt.LIGHT, 25)
	_heading.add_theme_font_override("font", TitleArt.serif())
	_count = _caption(panel, Rect2(472, 19, 79, 34), TitleArt.GOLD, 16)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 10)
	# 表里超过八格时仍可向下滚动，键盘跟随所选格。
	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(21, 80)
	_scroll.size = Vector2(560, 370)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(_scroll)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 9)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	_scroll.add_child(margin)
	margin.add_child(grid)
	for i in JobDB.slots():
		_cards.append(_build_slot_card(grid, i))

	_detail = _caption(panel, Rect2(20, 446, 544, 35), TitleArt.PAPER, 15)
	_start = _button(panel, Rect2(47, 492, 490, 54), true)
	_delete = _button(panel, Rect2(47, 554, 237, 33))
	_quit = _button(panel, Rect2(300, 554, 237, 33))

	_build_confirm()
	_build_create()
	refresh()

func _draw_stage() -> void:
	var cast: Array = RealmArt.find("title", "party").get("members", [])
	TitleArt.stage(_stage, str(_summary.get("class", "")), cast)

static func _surface(parent: Control, rect: Rect2) -> Control:
	var area := Control.new()
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.position = rect.position
	area.size = rect.size
	parent.add_child(area)
	return area

static func _caption(parent: Control, rect: Rect2, color: Color, px: int) -> Label:
	var label := UiKit.label("", color, px)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.position = rect.position
	label.size = rect.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_color_override("font_outline_color", Color("110f1a", 0.92))
	label.add_theme_constant_override("outline_size", 3)
	parent.add_child(label)
	return label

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
	if _create.visible:
		_create_input(event)
		return
	if event.is_action_pressed("move_left") or event.is_action_pressed("ui_left"):
		_move_slot(-1)
	elif event.is_action_pressed("move_right") or event.is_action_pressed("ui_right"):
		_move_slot(1)
	elif event.is_action_pressed("move_down") or event.is_action_pressed("ui_down"):
		_move(1)
	elif event.is_action_pressed("move_up") or event.is_action_pressed("ui_up"):
		_move(-1)
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("attack"):
		_activate(_shown()[_selected])
	elif event.is_action_pressed("ui_cancel"):
		_exit_game()
	elif event.is_action_pressed("switch_language"):
		I18n.next_locale()   # 各界面的文字由 I18n 挨个调 retranslate 换掉

## 选中的角色栏挪 step 个(转圈); 只有一个角色栏的时候不动
func _move_slot(step: int) -> void:
	if JobDB.slots() > 1:
		_select_slot(wrapi(_slot + step, 0, JobDB.slots()))

## 选中第 i 个角色栏: 存档的摘要、按钮、选中的按钮都按它来; SaveDB.slot 跟着换(进游戏 / 删除对着它)
func _select_slot(i: int) -> void:
	if i == _slot:
		return
	_slot = i
	SaveDB.slot = str(i + 1)
	_selected = 0
	_show_slot()

## 选中的按钮挪 step 个(转圈)
func _move(step: int) -> void:
	var n := _shown().size()
	if n > 0:
		_selected = wrapi(_selected + step, 0, n)
		_paint()

## 选了一个按钮: 游戏开始(有角色)/ 创建角色(空的), 删除角色, 退出游戏
func _activate(b: Button) -> void:
	if b == _start:
		if _summary.is_empty():
			_open_create()
		else:
			_play()
	elif b == _delete:
		_open_confirm()
	elif b == _quit:
		_exit_game()

## 进游戏
func _play() -> void:
	play_requested.emit()
	if launches:
		get_tree().change_scene_to_file(MAIN_SCENE)

func _exit_game() -> void:
	Sound.quit(get_tree())   # 先把声音停了再退(见 Sound.quit)

## 鼠标停在一个按钮上: 选中跟着挪过去
func _hover(b: Button) -> void:
	var i := _shown().find(b)
	if i >= 0 and i != _selected:
		_selected = i
		_paint()

## 移动鼠标经过别的格子时，不改变实际要进入或删除的角色。
func _press_slot(i: int) -> void:
	if i == _slot:
		_selected = 0
		_paint()
	else:
		_select_slot(i)
	if _summary.is_empty():
		_open_create()

func _slot_input(event: InputEvent, i: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.double_click:
		if i == _slot and not _summary.is_empty() and not _create.visible and not _confirm.visible:
			_cards[i].accept_event()
			_play()

# ---------------------------------------------------------------- 删除角色
## 弹确认框
func _open_confirm() -> void:
	_write_confirm()
	_confirm.visible = true

func _close_confirm() -> void:
	_confirm.visible = false

## 真的删了: 只删除选中的栏位文件, 角色栏变成空的(创建角色), 选中的回到第一个按钮
func _delete_now() -> void:
	_confirm.visible = false
	SaveDB.erase()
	_selected = 0
	refresh()

## 确认框里的字: 谁、几级, 删了找不回来
func _write_confirm() -> void:
	_confirm_title.text = I18n.t("Delete this character?")
	var level := int(_summary.get("level", 1))
	_confirm_line.text = "%s  ·  Lv.%d" % [_character_name(), level]
	_confirm_note.text = I18n.t("The save file is deleted for good. This cannot be undone.")
	_confirm_yes.text = I18n.t("Delete")
	_confirm_no.text = I18n.t("Cancel")
	_confirm_hint.text = I18n.f("%s  delete      %s  cancel", [SkillDB.action_key("ui_accept"), SkillDB.action_key("ui_cancel")])

# ---------------------------------------------------------------- 创建角色
## 打开创建角色的面板: 从起名开始, 名字先空着, 职业从第一个选起
func _open_create() -> void:
	_create_step = Step.NONE
	_chosen = 0
	_name.text = ""
	_create.visible = true
	_set_create_step(Step.NAME)

func _close_create() -> void:
	_create.visible = false
	_create_step = Step.NONE

## 走到某一步(起名 / 选职业): 两步各自的东西显示 / 藏起来, 字重写; 起名的时候键盘焦点在输入框里
func _set_create_step(step: Step) -> void:
	_create_step = step
	var naming := step == Step.NAME
	_name_label.visible = naming
	_name.visible = naming
	_name_note.visible = naming
	_class_label.visible = not naming
	_class_row.visible = not naming
	_class_desc.visible = not naming
	_create_back.visible = not naming
	_write_create()
	_paint_classes()
	if naming:
		_name.call_deferred("grab_focus")   # 面板刚显示出来, 等它排完这一帧再拿焦点

## 创建角色面板里的按键: Esc 取消(起名那一步关掉面板, 选职业那一步退回起名); 起名时只有 Enter 定下名字——
## 输入框拿着焦点, 别的键都是往名字里打的(J 也是); 焦点不在输入框里的时候才轮到这里的 Enter(见 _name_key);
## 选职业时 ← → 挑一个, Enter / J 创建; F2 换语言照旧, 两步都换(名字框不拦 F 键, 面板里的字由 retranslate 跟着换)
func _create_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _create_step == Step.NAME:
			_close_create()
		else:
			_set_create_step(Step.NAME)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("switch_language"):
		I18n.next_locale()   # 和主界面一样: 各界面的文字由 I18n 挨个调 retranslate 换掉, 这个面板也在其中(两步都换)
	elif _create_step == Step.NAME and event.is_action_pressed("ui_accept"):
		_name_done()
		get_viewport().set_input_as_handled()
	elif _create_step == Step.CLASS:
		if event.is_action_pressed("move_left") or event.is_action_pressed("ui_left"):
			_choose(wrapi(_chosen - 1, 0, _class_cards.size()))
		elif event.is_action_pressed("move_right") or event.is_action_pressed("ui_right"):
			_choose(wrapi(_chosen + 1, 0, _class_cards.size()))
		elif event.is_action_pressed("ui_accept") or event.is_action_pressed("attack"):
			_create_now()

## 名字输入框里的 Esc: 它拿着焦点的时候 LineEdit 自己把 Esc 吃掉(当成"结束编辑", 不往下传), 面板就关不上(真实的按键要按三下)——
## 所以在这里就关掉面板, 再把这一下标记成处理过了, 不让输入框接着处理。测试要用真实的按键事件才考得出(InputEventAction 不进输入框)
func _name_key(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _create_step == Step.NAME:
		_close_create()
		_name.accept_event()

## 名字定下了(输入框里按回车, 或者焦点不在输入框里的时候按 Enter): 走到选职业。只在起名那一步算数——回车两条路都走得通, 别走两遍
func _name_done() -> void:
	if _create_step == Step.NAME:
		_set_create_step(Step.CLASS)

## 面板里的 OK / Create: 起名时定下名字, 选职业时建角色
func _create_next() -> void:
	if _create_step == Step.NAME:
		_name_done()
	else:
		_create_now()

## 选职业那一步的 Back: 退回起名
func _create_back_step() -> void:
	if _create_step == Step.CLASS:
		_set_create_step(Step.NAME)

## 选中的职业挪到第 i 个基础职业: 卡片和说明跟着换
func _choose(i: int) -> void:
	if i != _chosen:
		_chosen = i
		_paint_classes()
		_class_desc.text = _class_desc_text()

## 建好了角色: 名字(空的就是默认名, 首尾空白 / 超长的在建人物的时候收拾)和职业交给 Game(它开局新建人物), 然后进游戏
func _create_now() -> void:
	Game.new_name = _name.text
	Game.new_class = JobDB.base_classes()[_chosen].id
	_close_create()
	_play()

# ---------------------------------------------------------------- 刷新
## 重读每一栏存档的摘要: 选中的角色栏(SaveDB.slot 记着的那一栏)、每一栏的字、按钮(有角色 = 开始 / 删除, 没有角色 = 创建)都重写一遍
func refresh() -> void:
	JobDB.ensure_loaded()
	_summaries.clear()
	for i in JobDB.slots():
		_summaries.append(SaveDB.summary_at(str(i + 1)))
	# 选中的是上一次玩的那一栏(SaveDB.slot); 角色栏变少了 / 记的不是数: 第一栏
	_slot = clampi(int(SaveDB.slot) - 1, 0, JobDB.slots() - 1)
	SaveDB.slot = str(_slot + 1)
	_selected = 0
	_write_texts()

## 选中的那一栏定下来之后: 按钮和每一栏的字重写一遍
func _show_slot() -> void:
	_summary = _summaries[_slot]
	var has := not _summary.is_empty()
	_start.text = I18n.t("GAME START") if has else I18n.t("CREATE CHARACTER")
	_delete.text = I18n.t("DELETE CHARACTER")
	_delete.visible = has
	_quit.text = I18n.t("QUIT")
	_selected = clampi(_selected, 0, maxi(_shown().size() - 1, 0))
	_quit.position.x = 300.0 if has else 174.0
	_hero_name.text = _character_name() if has else ""
	_detail.text = slot_detail_at(_slot)
	_count.text = "%d / %d" % [_summaries.size() - _summaries.count({}), _summaries.size()]
	for i in _summaries.size():
		_write_slot(i)
	_stage.queue_redraw()
	if _cards.size() > 8:
		_scroll.ensure_control_visible.call_deferred(_cards[_slot])
	if _confirm.visible:
		_write_confirm()
	_paint()

## 换了语言(I18n 换了语言之后会在场景树里找有这个方法的节点): 写死的文字重写一遍, 角色栏里的字、确认框、创建角色的面板也跟着重写
## (没开着也写: 下次弹出来就是新语言)
func retranslate() -> void:
	if _title == null:
		return
	_write_texts()
	_write_confirm()
	_write_create()

## 游戏名、标题、角色栏、按钮、操作提示(已翻译)
func _write_texts() -> void:
	var game_name := str(ProjectSettings.get_setting(NAME_SETTING, ""))
	if game_name == "Sword and Magic":
		_title.text = I18n.t("Sword and Magic")
	else:
		_title.text = I18n.t(game_name)
	_title.add_theme_font_size_override("font_size", 59 if I18n.current() == "zh_CN" else 47)
	_subtitle.text = game_name.to_upper() if _title.text != game_name else I18n.t("Bell Cloister").to_upper()
	_heading.text = I18n.t("SELECT CHARACTER")
	_show_slot()
	_write_hint()

## 最下面那行操作提示: 只有一个角色栏的时候不写"换角色栏"的那两个键
func _write_hint() -> void:
	var keys := [SkillDB.action_key("move_up"), SkillDB.action_key("move_down"), SkillDB.action_key("ui_accept"), SkillDB.action_key("ui_cancel"), SkillDB.action_key("switch_language")]
	if JobDB.slots() > 1:
		_hint.text = I18n.f("%s / %s  slot      %s / %s  select      %s  confirm      %s  quit      %s  language",
			[SkillDB.action_key("move_left"), SkillDB.action_key("move_right"), keys[0], keys[1], keys[2], keys[3], keys[4]])
	else:
		_hint.text = I18n.f("%s / %s  select      %s  confirm      %s  quit      %s  language", keys)

## 卡片保留名字、职业和等级。名字长时只缩略卡片上的文字，左侧与确认框仍显示全名。
func _write_slot(i: int) -> void:
	var s: Dictionary = _summaries[i]
	_card_name[i].position.y = 25 if s.is_empty() else 11
	_cards[i].tooltip_text = "" if s.is_empty() else I18n.t("Double-click to enter the game.")
	if s.is_empty():
		_card_name[i].text = I18n.t("EMPTY SLOT")
		_card_level[i].text = ""
	else:
		_card_name[i].text = str(s["name"])
		var job := JobDB.def(str(s["class"]))
		_card_level[i].text = "%s  ·  Lv.%d" % [I18n.t(job.display_name) if job != null else str(s["class"]), int(s["level"])]

## 现在选中的这个角色叫什么(没有角色 / 旧的存档没写名字: 默认名)
func _character_name() -> String:
	return str(_summary.get("name", JobDB.default_name()))

## 角色栏里的第三行(已翻译): 经验(满级写 EXP MAX)和通关过几个地牢
func _progress_text(s: Dictionary) -> String:
	var exp_text := I18n.t("EXP MAX")
	if int(s["next"]) > 0:
		exp_text = I18n.f("EXP %s / %s", [I18n.num(int(s["exp"])), I18n.num(int(s["next"]))])
	return "%s      ·      %s" % [exp_text, I18n.n("%d dungeon cleared", "%d dungeons cleared", int(s["cleared"]), [int(s["cleared"])])]

## 键盘选择顺序：主操作、删除（已有角色）、退出
func _shown() -> Array[Button]:
	var result: Array[Button] = []
	for b: Button in [_start, _delete, _quit]:
		if b.visible:
			result.append(b)
	return result

## 下方操作与名单分别高亮，选中空格时没有删除按钮。
func _paint() -> void:
	var shown := _shown()
	for i in shown.size():
		var b := shown[i]
		b.add_theme_color_override("font_color", TitleArt.LIGHT if i == _selected else TitleArt.PAPER)
		b.add_theme_color_override("font_hover_color", TitleArt.LIGHT)
		b.get_child(0).queue_redraw()
	for i in _cards.size():
		var color := TitleArt.DIM if _summaries[i].is_empty() else TitleArt.PAPER
		_card_name[i].add_theme_color_override("font_color", TitleArt.LIGHT if i == _slot else color)
		_cards[i].queue_redraw()

## 创建角色的面板里的字(已翻译), 按走到的那一步写
func _write_create() -> void:
	var naming := _create_step == Step.NAME
	_create_title.text = I18n.t("CREATE CHARACTER") if naming else I18n.t("CHOOSE A CLASS")
	_name_label.text = I18n.t("Character name")
	_name_note.text = I18n.f("Up to %d characters. Leave it empty to be called %s.", [JobDB.name_max(), JobDB.default_name()])
	_name.placeholder_text = JobDB.default_name()
	_class_label.text = I18n.t("Pick the class this character starts as. Later steps are earned in play.")
	_class_desc.text = _class_desc_text()
	_write_class_cards()
	_create_ok.text = I18n.t("OK") if naming else I18n.t("Create")
	_create_back.text = I18n.t("Back")
	_create_cancel.text = I18n.t("Cancel")
	if naming:
		_create_hint.text = I18n.f("%s  confirm      %s  cancel", [SkillDB.action_key("ui_accept"), SkillDB.action_key("ui_cancel")])
	else:
		_create_hint.text = I18n.f("%s / %s  class      %s  create      %s  back",
			[SkillDB.action_key("move_left"), SkillDB.action_key("move_right"), SkillDB.action_key("ui_accept"), SkillDB.action_key("ui_cancel")])

## 选中的那个职业的说明(已翻译)
func _class_desc_text() -> String:
	var list := JobDB.base_classes()
	return I18n.t(list[_chosen].desc) if _chosen < list.size() and list[_chosen].desc != "" else ""

## 职业卡片上的字: 第 i 个是第 i 个基础职业的名字(已翻译)
func _write_class_cards() -> void:
	for i in _class_cards.size():
		_class_cards[i].get_child(0).get_child(0).get_child(0).text = I18n.t(JobDB.base_classes()[i].display_name)

## 选中的职业画成金的, 别的恢复
func _paint_classes() -> void:
	for i in _class_cards.size():
		_card_style(_class_cards[i], i == _chosen)

# ---------------------------------------------------------------- 读画面上的字(测试 / 截图用)
## 选中的角色栏的名字 / 职业和等级 / 经验和通关
func slot_name_text() -> String:
	return _card_name[_slot].text

func slot_level_text() -> String:
	return _card_level[_slot].text

func slot_detail_text() -> String:
	return _detail.text

func slot_count() -> int:
	return _cards.size()

## 选中的是第几个角色栏
func slot() -> int:
	return _slot

func slot_name_at(i: int) -> String:
	return _card_name[i].text

func slot_level_at(i: int) -> String:
	return _card_level[i].text

func slot_detail_at(i: int) -> String:
	if _summaries[i].is_empty():
		return I18n.t("Create a character to start playing.") if i == _slot else ""
	return _progress_text(_summaries[i])

func slot_card(i: int) -> Control:
	return _cards[i]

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

## 创建角色的面板: 开没开、走到哪一步(0 没开 / 1 起名 / 2 选职业)、输入框、职业的卡片和选中的是第几个
func create_open() -> bool:
	return _create.visible

func create_step() -> int:
	return int(_create_step)

func create_title_text() -> String:
	return _create_title.text

func create_hint_text() -> String:
	return _create_hint.text

## 起名的输入框
func name_edit() -> LineEdit:
	return _name

func name_note_text() -> String:
	return _name_note.text

func class_desc_text() -> String:
	return _class_desc.text

func chosen_class() -> int:
	return _chosen

## 第 i 个职业卡片上的字(职业名, 已翻译)
func class_name_at(i: int) -> String:
	return _class_cards[i].get_child(0).get_child(0).get_child(0).text

func class_card_count() -> int:
	return _class_cards.size()

func create_ok_button() -> Button:
	return _create_ok

func create_back_button() -> Button:
	return _create_back

func create_cancel_button() -> Button:
	return _create_cancel

# ---------------------------------------------------------------- 构建
## 按钮文字使用原生 Button。装饰在按钮下层，悬停和按下时一起刷新。
func _button(parent: Control, rect: Rect2, primary := false) -> Button:
	var b := UiKit.button("")
	b.position = rect.position
	b.size = rect.size
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 21 if primary else 14)
	if primary:
		b.add_theme_font_override("font", TitleArt.serif())
	for state: String in ["normal", "hover", "focus", "pressed"]:
		b.add_theme_stylebox_override(state, BattleTrim.empty_panel())
	b.mouse_entered.connect(_hover.bind(b))
	b.pressed.connect(_activate.bind(b))
	parent.add_child(b)
	var art := _surface(b, Rect2(Vector2.ZERO, b.size))
	art.show_behind_parent = true
	art.draw.connect(_draw_action.bind(art, b, primary))
	b.mouse_entered.connect(art.queue_redraw)
	b.mouse_exited.connect(art.queue_redraw)
	b.button_down.connect(art.queue_redraw)
	b.button_up.connect(art.queue_redraw)
	return b

func _draw_action(art: Control, button: Button, primary: bool) -> void:
	TitleArt.action(art, button, primary, _shown()[_selected] == button)

func _build_slot_card(parent: Container, index: int) -> Button:
	var card := UiKit.button("")
	card.custom_minimum_size = CARD_SIZE
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for state: String in ["normal", "hover", "focus", "pressed"]:
		card.add_theme_stylebox_override(state, BattleTrim.empty_panel())
	card.pressed.connect(_press_slot.bind(index))
	card.gui_input.connect(_slot_input.bind(index))
	card.draw.connect(_draw_slot.bind(card, index))
	parent.add_child(card)
	var label := _caption(card, Rect2(81, 11, 135, 31), TitleArt.PAPER, 17)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_card_name.append(label)
	var level := _caption(card, Rect2(81, 41, 165, 27), TitleArt.GOLD, 13)
	level.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_card_level.append(level)
	return card

func _draw_slot(card: Button, index: int) -> void:
	TitleArt.slot(card, index + 1, str(_summaries[index].get("class", "")), index == _slot)

## 创建角色时的职业卡片的样子: 选中的金边粗一圈; 鼠标停上去底色亮一点
func _card_style(card: Button, on: bool) -> void:
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("563323") if on else Color("374158") if state == "hover" else Color("20293d")
		sb.set_corner_radius_all(5)
		sb.set_border_width_all(2 if on else 1)
		sb.border_color = TitleArt.GOLD if on else Color("726450")
		card.add_theme_stylebox_override(state, sb)

## count 个基础职业时一张职业卡片多宽: 不超过四个是 CLASS_CARD_SIZE.x, 再多就变窄到一排放得下(CLASS_ROW_WIDTH)
static func _class_card_width(count: int) -> float:
	if count <= 1:
		return CLASS_CARD_SIZE.x
	return minf(CLASS_CARD_SIZE.x, floorf((CLASS_ROW_WIDTH - CLASS_CARD_GAP * float(count - 1)) / float(count)))

## 创建角色时的一个职业: 一行职业名, 配了头像的(职业表的 portrait, 任务 44)名字下面印头像。
## 职业名永远是卡片里那一竖排的第一个(写文字的地方按它取); width = 卡片多宽(见 _class_card_width)
func _build_class_card(parent: Container, index: int, width: float) -> Button:
	var card := _new_card(parent, Vector2(width, CLASS_CARD_SIZE.y))
	card.pressed.connect(_choose.bind(index))
	card.mouse_entered.connect(_choose.bind(index))
	var box: Container = card.get_child(0).get_child(0)
	var label := UiKit.label("", TitleArt.LIGHT, 18, box)
	label.add_theme_font_override("font", TitleArt.serif())
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var portrait: Texture2D = JobDB.base_classes()[index].portrait
	if portrait != null:
		# 头像印在职业名下面: 卡片跟着长高(职业名那一行的高度 + 头像的), 不然头像画到卡片外面、压住下面选中的职业的说明
		card.custom_minimum_size = Vector2(width, CLASS_CARD_SIZE.y + PORTRAIT_SIZE.y + 4.0)
		var picture := TextureRect.new()
		picture.texture = portrait
		picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picture.custom_minimum_size = PORTRAIT_SIZE
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		box.add_child(picture)
	return card

## 一张职业卡片上的头像(没配 / 配了读不出来是 null; 测试 / 截图用)
func class_portrait(index: int) -> TextureRect:
	if index < 0 or index >= _class_cards.size():
		return null
	for node in _class_cards[index].get_child(0).get_child(0).get_children():
		if node is TextureRect:
			return node
	return null

## 第 index 张职业卡片(测试 / 截图用; 越界是 null)
func class_card(index: int) -> Control:
	return _class_cards[index] if index >= 0 and index < _class_cards.size() else null

## 一张空卡片: 一个按钮(不抢键盘焦点), 里面是一圈留白 + 一竖排。返回卡片, 它里面那一竖排是 卡片.get_child(0).get_child(0)
func _new_card(parent: Container, size: Vector2) -> Button:
	var card := UiKit.button("")
	card.custom_minimum_size = size
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 10)
	card.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(box)
	parent.add_child(card)
	return card

## 铺满屏幕的一层(挡住后面的鼠标并压暗)+ 中间一块不透明的面板(对话框正好压在别的东西上, 半透明的话后面的字会透过来叠在一起)+ 面板里的一竖排。
## 返回 [那一层, 那一竖排]; 层先藏着
func _dialog() -> Array:
	var layer := Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.visible = false
	add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color("060b17", 0.68)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", BattleTrim.empty_panel(34, 13, 34, 21))
	panel.draw.connect(TitleArt.panel.bind(panel))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 13)
	panel.add_child(box)
	return [layer, box]

func _dialog_heading(box: Container) -> Label:
	var heading := UiKit.label("", TitleArt.LIGHT, 24, box)
	heading.add_theme_font_override("font", TitleArt.serif())
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.custom_minimum_size.y = 58
	return heading

func _dialog_button(main := false) -> Button:
	var button := UiKit.button("")
	button.custom_minimum_size = Vector2(134, 40)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_color_override("font_color", TitleArt.PAPER)
	for state: String in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(4)
		style.set_border_width_all(1)
		style.border_color = TitleArt.LIGHT if state == "hover" else TitleArt.GOLD if main else Color("887559")
		var base := Color("8d3426") if main else Color("252e40")
		style.bg_color = base.lightened(0.16) if state == "hover" else base.darkened(0.2) if state == "pressed" else base
		button.add_theme_stylebox_override(state, style)
	return button

## 删除角色的确认框: 中间一块面板写着是谁、删了找不回来, Delete / Cancel
func _build_confirm() -> void:
	var parts := _dialog()
	_confirm = parts[0]
	var box: Container = parts[1]
	_confirm_title = _dialog_heading(box)
	_confirm_line = UiKit.label("", TitleArt.PAPER, 21, box)
	_confirm_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_note = UiKit.label("", UiKit.BAD, 15, box)
	_confirm_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_note.custom_minimum_size = Vector2(390.0, 0.0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	_confirm_yes = _dialog_button(true)
	_confirm_yes.pressed.connect(_delete_now)
	row.add_child(_confirm_yes)
	_confirm_no = _dialog_button()
	_confirm_no.pressed.connect(_close_confirm)
	row.add_child(_confirm_no)
	_confirm_hint = UiKit.label("", TitleArt.DIM, 13, box)
	_confirm_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

## 创建角色的面板: 起名(一行说明 + 输入框 + 一行小字), 选基础职业(一排卡片 + 选中的那个的说明), 最下面 Back / OK / Cancel 和按键提示
func _build_create() -> void:
	var parts := _dialog()
	_create = parts[0]
	var box: Container = parts[1]
	_create_title = _dialog_heading(box)
	# 第一步: 起名
	_name_label = UiKit.label("", TitleArt.PAPER, 16, box)
	_name = LineEdit.new()
	_name.max_length = JobDB.name_max()
	_name.custom_minimum_size = Vector2(416, 46)
	var field := StyleBoxFlat.new()
	field.bg_color = Color("0a1020")
	field.set_corner_radius_all(4)
	field.set_border_width_all(1)
	field.border_color = TitleArt.GOLD
	field.content_margin_left = 14
	field.content_margin_right = 14
	_name.add_theme_stylebox_override("normal", field)
	_name.add_theme_stylebox_override("focus", BattleTrim.empty_panel())
	_name.add_theme_font_size_override("font_size", 18)
	_name.add_theme_color_override("font_color", TitleArt.PAPER)
	_name.text_submitted.connect(func(_text: String) -> void: _name_done())
	_name.gui_input.connect(_name_key)
	box.add_child(_name)
	_name_note = UiKit.label("", TitleArt.DIM, 14, box)
	# 第二步: 选基础职业
	_class_label = UiKit.label("", TitleArt.DIM, 15, box)
	_class_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_class_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_class_label.custom_minimum_size = Vector2(360.0, 0.0)
	_class_row = HBoxContainer.new()
	_class_row.add_theme_constant_override("separation", int(CLASS_CARD_GAP))
	_class_row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_class_row)
	# 基础职业不超过四个, 卡片就是 CLASS_CARD_SIZE 那么宽; 再多就一起变窄, 一排还是 CLASS_ROW_WIDTH 宽
	for i in JobDB.base_classes().size():
		_class_cards.append(_build_class_card(_class_row, i, _class_card_width(JobDB.base_classes().size())))
	_class_desc = UiKit.label("", TitleArt.PAPER, 16, box)
	_class_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_class_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_class_desc.custom_minimum_size = Vector2(480, 75)
	# 最下面: Back, OK / Create, Cancel 和按键提示
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	_create_back = _dialog_button()
	_create_back.pressed.connect(_create_back_step)
	row.add_child(_create_back)
	_create_ok = _dialog_button(true)
	_create_ok.pressed.connect(_create_next)
	row.add_child(_create_ok)
	_create_cancel = _dialog_button()
	_create_cancel.pressed.connect(_close_create)
	row.add_child(_create_cancel)
	_create_hint = UiKit.label("", TitleArt.DIM, 13, box)
	_create_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
