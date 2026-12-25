class_name QuestUI
extends CanvasLayer
## 任务窗口(和 DNF 的任务手册 / 和 NPC 对话时的任务列表一样)。数据在 QuestDB / AchievementDB, 状态在人物的 QuestLog(Player.quests);
## 这里只显示它们、调用 QuestLog 的方法。能不能接 / 交、发奖、成就这些规则不在界面里。
##
## 两种样子, 同一个节点(两个不同时开: 开一个关另一个):
##   任务手册(L 开关; 能拖的窗口, 位置记在设置文件里, 见 UiWindow):
##     四页: 进行中(In progress)/ 可接(Available)/ 已完成(Completed)/ 成就(Achievements)。左边一列清单, 右边是选中的那一个的说明
##     (名字、种类、找谁接 / 找谁交、说明、每个目标的进度、奖励)。进行中的能追踪 / 不追踪(追踪栏在 HUD)、放弃(先确认);
##     标题旁的 Traits: 开 / 关特性窗口(个性技能 / 特性技能, 见 TraitUI; 和 DNF 一样从任务手册进)。
##     标题旁的 Finish past quests: 过了等级的主线一次完成掉(QuestLog.catch_up, 和 DNF 一样)。
##     可接的和已完成的只看: 接 / 交任务要回 NPC 那儿
##   和 NPC 说话(人物在它旁边按 X, Game 发 npc_talk_requested): 普通模式下移到说话人对侧, 列的是这个 NPC 的任务——能交的、能接的在前,
##     接着还没够的在后面。普通模式先选再用底栏操作，开发模式保留每行的按钮。店员另有商店入口。
## 不锁人物: 开着的时候照样走动、开别的窗口。走出 NPC 的范围、换地点、开大地图时 Game 关掉说话的面板(dialog_closed)。
## Esc 关(在场景树里排在 CharacterUI 前面: 人物窗口开着先关它)。面板登记在 ItemUI.extra_areas 里: 手里拿着物品点到它上面不算扔。
## 图层 1; 说话的面板开的时候提到最前(它和物品栏窗口叠着的时候要在上面), 它也压得 HUD 的面板让位(UiWindow.watch_panel)。
## 文字都过 I18n.t / I18n.f / I18n.n(见 i18n.gd): 写死的(页名、按钮、提示、确认框)记着是哪几个控件, 换语言的时候 retranslate() 重写;
## 任务 / 成就的名字和说明显示时才翻译

## 几个页
enum Tab { ACTIVE, AVAILABLE, DONE, ACHIEVEMENTS }
## 页名(英文原文, 翻译键), 顺序同 Tab
const TAB_KEYS := ["In progress", "Available", "Completed", "Achievements"]

## 任务手册多宽、顶边离屏幕顶多远(屏幕正中: 底边留在底部那一排的上面)
const WIDTH := 560.0
const TOP := 90.0
## 清单一列多宽(含滚动条)、一次露几行
const LIST_WIDTH := 252.0
const ROWS_SHOWN := 9
## 说明那一列至少多高(内容短的时候窗口不跟着选中的那一个跳; 更长的把它撑高)、说明至少留几行
const DETAIL_HEIGHT := 260.0
const DESC_LINES := 3
## 和 NPC 说话的面板多宽、清单一回露几行、说明至少多高
const TALK_WIDTH := 520.0
const TALK_ROWS := 4
const TALK_DETAIL_HEIGHT := 150.0
## 一句提示显示多久(秒)
const STATUS_TIME := 2.5

## 按了标题旁的 Traits: 要开 / 关特性窗口(窗口在 TraitUI, 由 main.gd 接过去)
signal traits_requested

## 游戏流程(和谁说着话由它管)在 Game 里
var game: Game = null:
	set(value):
		game = value
		if game != null and is_node_ready():
			_bind()

# ---- 任务手册
var _window: PanelContainer
var _title: Label
## 标题旁的两个按钮: Traits(开特性窗口, 见 TraitUI)、Finish past quests(有过了等级还没完成的主线才显示)
var _traits_button: Button
var _past_button: Button
var _tabs_box: HBoxContainer
## 页的按钮, 按 Tab 的顺序; _tab_ids[i] 是第 i 个按钮是哪一页
var _tab_buttons: Array[Button] = []
var _tab_ids: Array[int] = []
var _tab_group := ButtonGroup.new()
## 成就那页清单上面的一行: 现在的称号、成就点 / 下一档要多少
var _stage: Label
var _scroll: ScrollContainer
var _rows_box: VBoxContainer
var _rows: Array[QuestRow] = []
## 每一行是哪个任务 / 成就(QuestDef / AchievementDef, 和 _rows 一一对应)
var _targets: Array = []
## 选中的那一行是哪个任务 / 成就(id; "" = 清单里的第一行)
var _selected := ""
var _detail: VBoxContainer
var _status: Label
var _status_time := 0.0
var _locate: Button
var _hint: Label
## 说明最下面的两个按钮(只有进行中那一页有); 每次重写说明的时候挪进新的一行里
var _track_button: Button
var _abandon_button: Button
var _close: Button
var _tab := Tab.ACTIVE

# ---- 和 NPC 说话
var _illustrated := false
## 只在普通模式这次手动交付的同步信号里拦住重复飘字。
var handing_in := ""
var receipt: QuestTrim.Receipt
var _speaker: QuestTrim.Speaker
var _primary: Button
var _talk: PanelContainer
var _talk_title: Label
var _talk_close: Button
var _talk_scroll: ScrollContainer
var _talk_rows_box: VBoxContainer
var _talk_rows: Array[QuestRow] = []
## 每一行是哪个任务、右边的按钮是哪一种(QuestRow.Action; 和 _talk_rows 一一对应)
var _talk_quests: Array[QuestDef] = []
var _talk_actions: Array[int] = []
var _talk_selected := ""
var _talk_detail: VBoxContainer
var _talk_status: Label
var _talk_shop: Button
var _talk_leave: Button
## 正在和哪个 NPC 说话; 没开是 null
var _npc: Prop = null

# ---- 放弃的确认框: 铺满屏幕的一层(挡住后面的鼠标)+ 中间的面板
var _skip_ids: Array[String] = []
var _confirm: Control
var _confirm_title: Label
var _confirm_name: Label
var _confirm_hint: Label
var _confirm_yes: Button
var _confirm_cancel: Button
## 要放弃的是哪个任务(确认的时候还接着才办)
var _pending: QuestDef = null

func _ready() -> void:
	_illustrated = not Game.dev_mode
	_build_window()
	_build_talk()
	if _illustrated:
		receipt = QuestTrim.Receipt.new()
		add_child(receipt)
	_build_confirm()
	if game != null:
		_bind()

func _bind() -> void:
	var quests := game.player.quests
	if not quests.changed.is_connected(_refresh):
		quests.changed.connect(_refresh)
		if _illustrated:
			game.player.inventory.changed.connect(_refresh)
		# 可接的任务跟着等级走: 升级了重写一遍
		game.player.leveled_up.connect(_on_leveled_up)
	_sync_past_button()

func _process(delta: float) -> void:
	if receipt != null and receipt.visible:
		receipt.left -= delta
		if receipt.left <= 0 or _window.visible or game == null or game.shop != null or game.world_map_open or not game.place is PlaceMap:
			receipt.hide()
	if _illustrated and _window.visible and _locate.visible:
		var blocked := game.place is Dungeon and not (game.place as Dungeon).is_cleared()
		if blocked != _locate.disabled:
			_sync_location()
	if _status_time > 0.0:
		_status_time -= delta
		if _status_time <= 0.0:
			_status.text = ""
			_talk_status.text = ""
			if _illustrated:
				_talk_status.hide()
	# 面板开着、这个 NPC 已经没有任务上的事了(清单空着): 让 Game 收起它。放在每帧这里、不放在 _refresh_talk 里:
	# 交任务发奖让人物升了级, 任务日志会在交到一半的时候再看一遍, 那一刻这个 NPC "暂时没事", 那时收就错了
	if _talk.visible and game != null and _npc != null and is_instance_valid(_npc) and _talk_rows.is_empty() and game.dialog_npc != null:
		game.close_dialog()

func _on_leveled_up(_to: int, _gained: int, _sp: int) -> void:
	_refresh()

# ---------------------------------------------------------------- 输入
## L: 开 / 关任务手册。Esc: 确认框开着先关它, 说话的面板开着关它, 不然关任务手册(在场景树里排在 CharacterUI 前面, 比人物窗口后轮到)
func _unhandled_input(event: InputEvent) -> void:
	if game == null:
		return
	if event.is_action_pressed("toggle_quests"):
		if _confirm.visible:
			return   # 确认框开着只认 Esc 和它自己的按钮
		toggle_window()
	elif event.is_action_pressed("ui_cancel"):
		if _confirm.visible:
			cancel_confirm()
		elif _talk.visible:
			game.close_dialog()
		elif _window.visible:
			toggle_window()
		else:
			return
		get_viewport().set_input_as_handled()

## 开 / 关任务手册(说话的面板开着就先关它: 两个不同时开)
func toggle_window() -> void:
	_selected = ""
	_set_journal_open(not _window.visible)

func _set_journal_open(open: bool) -> void:
	_window.visible = open
	if open:
		game.close_dialog()
	_status.text = ""
	_status_time = 0.0
	_refresh()

func is_open() -> bool:
	return _window.visible

## 物品栏界面判断"鼠标是不是在窗口里面"要用: 手里拿着物品点到这两个面板上, 不算点到窗口外面, 不会扔
func panels() -> Array[Control]:
	return [_window, _talk]

# ---------------------------------------------------------------- 任务手册
func _build_window() -> void:
	_window = PanelContainer.new()
	_window.add_theme_stylebox_override("panel", UiKit.panel_style())
	# 默认在屏幕正中、顶边在 TOP(结算画面那种摆法: 不贴角, 内容变长往下长); 拖过之后贴到最近的角, 见 UiWindow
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

	# 标题这一行是把窗口拖走的把手(自己接鼠标, 里面的文字和弹簧不接)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	box.add_child(head)
	_title = UiKit.label("", UiKit.KEY, 18, head)
	_spring(head)
	_past_button = UiKit.button("")
	_past_button.pressed.connect(_on_catch_up)
	_past_button.visible = false
	head.add_child(_past_button)
	_traits_button = UiKit.button(I18n.t("Traits"))
	_traits_button.pressed.connect(func() -> void: traits_requested.emit())
	head.add_child(_traits_button)

	_tabs_box = HBoxContainer.new()
	_tabs_box.add_theme_constant_override("separation", 6)
	box.add_child(_tabs_box)
	for i in TAB_KEYS.size():
		var b := UiKit.button(I18n.t(TAB_KEYS[i]))
		b.toggle_mode = true
		b.button_group = _tab_group
		b.pressed.connect(_select_tab.bind(i))
		_tabs_box.add_child(b)
		_tab_buttons.append(b)
		_tab_ids.append(i)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 10)
	box.add_child(columns)
	# 左列: 称号那一行(只有成就那页有)+ 清单(多了就滚)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 4)
	columns.add_child(left)
	_stage = UiKit.label("", UiKit.KEY, 13, left)
	_stage.visible = false
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size.x = LIST_WIDTH
	left.add_child(_scroll)
	_rows_box = VBoxContainer.new()
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_box.add_theme_constant_override("separation", 3)
	_scroll.add_child(_rows_box)
	# 右列: 选中的那一个的说明
	_detail = VBoxContainer.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override("separation", 4)
	_detail.custom_minimum_size = Vector2(0.0, DETAIL_HEIGHT)
	if _illustrated:
		WardrobeTrim.panel(_window)
		_window.custom_minimum_size = QuestTrim.BOOK_SIZE
		_window.offset_left = -QuestTrim.BOOK_SIZE.x / 2
		_window.offset_right = QuestTrim.BOOK_SIZE.x / 2
		_window.offset_top = 116
		columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
		columns.add_theme_constant_override("separation", 20)
		_scroll.custom_minimum_size.x = 292
		_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		CounterTrim.scrollbar(_scroll)
		QuestTrim.scroll_box(columns, _detail)
	else:
		columns.add_child(_detail)
	# 先挂在说明那一列里(不然场景没打开过任务手册就释放的时候, 这两个按钮不在场景树里, 没人释放它); 重写说明的时候再挪进按钮那一行
	_track_button = UiKit.button("")
	_track_button.pressed.connect(_on_track)
	_detail.add_child(_track_button)
	_abandon_button = UiKit.button("")
	_abandon_button.pressed.connect(_ask_abandon)
	_detail.add_child(_abandon_button)

	_status = UiKit.label("", UiKit.GOOD, 13, box)
	_status.custom_minimum_size = Vector2(0.0, 18.0)   # 没有字的时候也占一行, 窗口不跟着跳
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	box.add_child(foot)
	_hint = UiKit.label("", UiKit.HINT, 12, foot)
	_spring(foot)
	if _illustrated:
		_locate = UiKit.button("")
		WardrobeTrim.button(_locate)
		_locate.add_theme_color_override("font_color", QuestChart.SEA)
		_locate.pressed.connect(_locate_selected)
		foot.add_child(_locate)
	_close = UiKit.button(I18n.t("Close"))
	_close.pressed.connect(toggle_window)
	foot.add_child(_close)
	if _illustrated:
		for b: Button in _tab_buttons:
			WardrobeTrim.button(b, true)
		for b: Button in [_track_button, _abandon_button, _close, _traits_button, _past_button]:
			WardrobeTrim.button(b)
			b.custom_minimum_size.x = 94
		_close.custom_minimum_size.x = 110
		_title.add_theme_font_size_override("font_size", 20)
	UiWindow.attach(self, _window, head, "quests")

## 换页: 选中清掉(回到第一行), 清单滚回顶上
func _select_tab(i: int) -> void:
	if i == _tab:
		return
	_tab = i
	_selected = ""
	_scroll.scroll_vertical = 0
	_refresh_journal()

## 标题旁的按钮: 有过了等级还没完成的主线才显示, 写着有几个
func _sync_past_button() -> void:
	if game == null:
		return
	var n: int = game.player.quests.past_quests(game.player).size()
	_past_button.visible = n > 0
	if n > 0:
		_past_button.text = I18n.f("Finish past quests  x%d", [n])

## Finish past quests: 过了等级的主线一个一个完成掉(发奖)。物品栏满了停在那一个, 写原因
func _on_catch_up() -> void:
	if _illustrated:
		_skip_ids = _past_ids()
		if not _skip_ids.is_empty():
			_write_confirm()
			_confirm.show()
			_sync_pin()
		return
	_finish_past()

func _past_ids() -> Array[String]:
	var ids: Array[String] = []
	for quest in game.player.quests.past_quests(game.player):
		ids.append(quest.id)
	return ids

func _finish_past() -> void:
	var n: int = game.player.quests.catch_up(game.player)
	if n > 0:
		_flash(I18n.f("Finished past quests  x%d", [n]), UiKit.GOOD)
	else:
		_flash(I18n.t("Inventory full"), UiKit.BAD)

## 任务日志里有改动 / 升级了: 开着的重写一遍(任务手册、说话的面板), Finish past quests 的按钮跟着变
func _refresh() -> void:
	if game == null:
		return
	_sync_past_button()
	_refresh_journal()
	_refresh_talk()

## 任务手册: 页的按钮、称号那一行、清单、说明、操作提示(只在开着的时候)
func _refresh_journal() -> void:
	if not _window.visible:
		return
	for i in _tab_buttons.size():
		_tab_buttons[i].set_pressed_no_signal(_tab_ids[i] == _tab)
	_title.text = I18n.t("QUESTS")
	var quests := game.player.quests
	_stage.visible = _tab == Tab.ACHIEVEMENTS
	if _stage.visible:
		var stages := AchievementDB.stages()
		var at: int = quests.stage()
		if at + 1 < stages.size():
			var need: int = stages[at + 1].points
			_stage.text = I18n.n("%s   ·   %s / %s point", "%s   ·   %s / %s points", need, [I18n.t(stages[at].name), I18n.num(quests.points), I18n.num(need)])
		else:
			_stage.text = I18n.n("%s   ·   %s point", "%s   ·   %s points", quests.points, [I18n.t(stages[at].name), I18n.num(quests.points)])
	_clear_rows(_rows_box, _rows)
	_targets.clear()
	match _tab:
		Tab.ACTIVE:
			for q in quests.active_list():
				var ready := quests.is_ready(q, game.player)
				_add_row(q, I18n.t("Ready") if ready else I18n.t(QuestDef.KIND_TEXTS[q.kind]), UiKit.GOOD if ready else UiKit.HINT, _goals_text(q))
		Tab.AVAILABLE:
			for q in quests.available_list(game.player.level, game.player.class_id):
				_add_row(q, I18n.f("from  %s", [TownDB.npc_where(q.giver)]), UiKit.HINT, "Lv.%d" % q.level if q.level > 1 else "")
		Tab.DONE:
			for q in quests.completed_list():
				var times := quests.times_done(q.id)
				_add_row(q, "x%d" % times if times > 1 else I18n.t(QuestDef.KIND_TEXTS[q.kind]), UiKit.HINT, "")
		Tab.ACHIEVEMENTS:
			# 没写种类的排最前面(不写小标题), 之后按种类第一次出现的顺序一组一组排
			for a in AchievementDB.achievements():
				if a.category == "":
					_add_achievement_row(a)
			for category in AchievementDB.categories():
				UiKit.label(I18n.t(category), UiKit.KEY, 12, _rows_box)
				for a in AchievementDB.achievements():
					if a.category == category:
						_add_achievement_row(a)
	if not _illustrated:
		_fit_list(_scroll, ROWS_SHOWN, _rows.size())
	if _rows.is_empty():
		UiKit.label(_empty_text(), UiKit.HINT, 13, _rows_box)
	# 选中的那一行没了(交了 / 放弃了 / 换了页)= 选第一行
	if _row_of(_selected) < 0:
		_selected = _targets[0].id if not _targets.is_empty() else ""
	for i in _rows.size():
		_rows[i].selected = _targets[i].id == _selected
	if _tab == Tab.ACHIEVEMENTS:
		_fill_detail(_detail, AchievementDB.achievement(_selected), false)
	else:
		_fill_detail(_detail, QuestDB.quest(_selected), _tab == Tab.ACTIVE)
	var key := SkillDB.action_key("toggle_quests")
	if _tab == Tab.ACTIVE:
		_hint.text = I18n.f("Click: select      Track / Abandon: the selected quest      %s / Esc: close", [key])
	else:
		_hint.text = I18n.f("Click: select      %s / Esc: close", [key])

	if _illustrated:
		_sync_location()
		if _locate.visible:
			_hint.text = I18n.f("Click: select      %s / Esc: close", [key])

func _sync_location() -> void:
	var route := QuestRoute.resolve(game, _selected) if _tab in [Tab.ACTIVE, Tab.AVAILABLE] else null
	_locate.visible = route != null
	if route != null:
		_locate.disabled = game.place is Dungeon and not (game.place as Dungeon).is_cleared()
		_locate.text = I18n.t("Map after clear") if _locate.disabled else route.link()

func route_button() -> Button:
	return _locate

func _locate_selected() -> void:
	if not _confirm.visible and game.open_quest_map(_selected):
		_set_journal_open(false)

## 清单里 id 那一行的下标; 没有返回 -1
func _row_of(id: String) -> int:
	for i in _targets.size():
		if _targets[i].id == id:
			return i
	return -1

## 加一行: 名字(种类的颜色)、名字后面的小字 note、右边的字 right(进度)
func _add_row(item, note: String, note_color: Color, right: String) -> void:
	var row_view := QuestRow.new()
	if _illustrated:
		row_view.illustrated = true
		row_view.custom_minimum_size.y = QuestTrim.ROW
	row_view.title = I18n.t(item.display_name)
	row_view.color = UiKit.quest_color(item.kind)
	row_view.note = note
	row_view.note_color = note_color
	row_view.right = right
	row_view.clicked.connect(_on_row_clicked)
	_rows_box.add_child(row_view)
	_rows.append(row_view)
	_targets.append(item)

## 成就一行: 达成了的是金色的、右边写给了几个成就点; 没达成的灰的、右边写到了多少
func _add_achievement_row(a: AchievementDef) -> void:
	var row_view := QuestRow.new()
	if _illustrated:
		row_view.illustrated = true
		row_view.custom_minimum_size.y = QuestTrim.ROW
	var got: bool = game.player.quests.achieved.has(a.id)
	row_view.title = I18n.t(a.display_name)
	row_view.color = UiKit.KEY if got else UiKit.HINT
	row_view.right = "+%d" % a.points if got else "%d / %d" % [game.player.quests.achievement_progress(a, game.player), a.goal.need()]
	row_view.clicked.connect(_on_row_clicked)
	_rows_box.add_child(row_view)
	_rows.append(row_view)
	_targets.append(a)

## 点了清单里的一行: 选中它, 右边写它的说明
func _on_row_clicked(row_view: QuestRow) -> void:
	var index := _rows.find(row_view)
	if index < 0:
		return
	_selected = _targets[index].id
	_refresh_journal()

## 这一页清空的时候那一句
func _empty_text() -> String:
	match _tab:
		Tab.ACTIVE:
			return I18n.t("No quests in progress")
		Tab.AVAILABLE:
			return I18n.t("No quests available")
		Tab.DONE:
			return I18n.t("No quests completed yet")
	return I18n.t("No achievements")

## 一个任务的目标够了几个 / 一共几个
func _goals_text(q: QuestDef) -> String:
	if _illustrated:
		if game.player.quests.waives_goals(q, game.player):
			return I18n.t("Ready")
		if q.goals.size() == 1:
			return "%d / %d" % [game.player.quests.progress_of(q, 0, game.player), q.goals[0].need()]
	var done := 0
	for i in q.goals.size():
		if game.player.quests.progress_of(q, i, game.player) >= q.goals[i].need():
			done += 1
	return "%d / %d" % [done, q.goals.size()]

## 清单按行数长高, 最多 rows_shown 行
func _fit_list(scroll: ScrollContainer, rows_shown: int, n: int) -> void:
	scroll.custom_minimum_size.y = QuestRow.HEIGHT * float(mini(rows_shown, maxi(n, 1))) + 3.0 * float(maxi(mini(n, rows_shown) - 1, 0))

func _clear_rows(box: VBoxContainer, rows: Array[QuestRow]) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	rows.clear()

# ---- 说明
## 一块说明(任务手册右边的 / 说话的面板下面的): 名字、种类和找谁接 / 交、说明、每个目标的进度、奖励。
## with_buttons = 最下面带 Track / Abandon 两个按钮(任务手册的进行中那页)。item 是 QuestDef 或 AchievementDef; null = 空着
func _fill_detail(box: VBoxContainer, item, with_buttons: bool) -> void:
	# 两个按钮是跟着走的: 先从旧的那一行里拿出来(那一行马上要释放), 寄放在说明这一列里——不能留在场景树外面(场景这时候释放的话它们没人释放);
	# 带按钮的时候再挪进按钮那一行
	for b: Button in [_track_button, _abandon_button]:
		if b.get_parent() != null:
			b.get_parent().remove_child(b)
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	_track_button.visible = false   # 寄放着的时候不显示, 挪进按钮那一行才显示
	_abandon_button.visible = false
	box.add_child(_track_button)
	box.add_child(_abandon_button)
	if game == null or item == null:
		return
	var quests := game.player.quests
	var quest := item as QuestDef
	var ach := item as AchievementDef
	if _illustrated:
		var talking := box == _talk_detail
		QuestTrim.detail(box, game.player, quest, ach, _npc if talking else null, not talking and _tab == Tab.DONE)
	else:
		_plain_detail(box, quest, ach)
	if not with_buttons or quest == null:
		return
	box.remove_child(_track_button)
	box.remove_child(_abandon_button)
	_track_button.visible = true
	_abandon_button.visible = true
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(gap)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	box.add_child(buttons)
	buttons.add_child(_track_button)
	buttons.add_child(_abandon_button)
	var tracked: bool = quests.tracked().has(quest.id)
	_track_button.text = I18n.t("Untrack") if tracked else I18n.t("Track")
	_track_button.disabled = not tracked and quests.tracked().size() >= QuestDB.track_max
	_abandon_button.text = I18n.t("Abandon")

## 开发模式的文字版，方便并排比对原始数据。
func _plain_detail(box: VBoxContainer, quest: QuestDef, ach: AchievementDef) -> void:
	var quests := game.player.quests
	var item: Variant = quest if quest != null else ach
	var rewards: Dictionary = quest.rewards if quest != null else ach.rewards
	var color: Color = UiKit.quest_color(quest.kind) if quest != null else (UiKit.KEY if quests.achieved.has(ach.id) else UiKit.HINT)
	var name_label := UiKit.label(I18n.t(item.display_name), color, 16, box)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # 名字 / 下面那一行长了折行, 不把窗口撑宽
	var line := ""
	if quest != null:
		line = I18n.t(QuestDef.KIND_TEXTS[quest.kind])
		if quest.giver != "":
			line += "  ·  " + I18n.f("from  %s", [TownDB.npc_where(quest.giver)])
		if quest.turn_in != "" and quest.turn_in != quest.giver:
			line += "\n" + I18n.f("turn in  %s", [TownDB.npc_where(quest.turn_in)])
	else:
		line = I18n.t(ach.category) if ach.category != "" else I18n.t("Achievement")
	var where := UiKit.label(line, UiKit.HINT, 13, box)
	where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var desc := UiKit.label(I18n.t(item.desc), UiKit.TEXT, 13, box)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(0.0, UiKit.font().get_height(13) * float(DESC_LINES))
	_spacer(box, 4)
	if quest != null:
		for i in quest.goals.size():
			_objective_line(box, quest.goals[i], quests.progress_of(quest, i, game.player))
	else:
		_objective_line(box, ach.goal, quests.achievement_progress(ach, game.player))
		UiKit.label(QuestTrim.points_text(ach), UiKit.KEY, 13, box)
	# 奖励那一块: 有东西可列才写(没配奖励的成就 / 任务没有这一块)。转职的任务多一段 "Advance to <职业名>"(已经完成了的不再写)
	var advance := quest.advance if quest != null and not quests.is_done(quest.id) else ""
	var reward_lines := QuestDB.reward_lines(rewards, false, advance)
	if not reward_lines.is_empty():
		_spacer(box, 4)
		UiKit.label(I18n.t("Rewards"), UiKit.HINT, 12, box)
		for line_text in reward_lines:
			UiKit.label(line_text, ShopDB.gold_color(), 13, box)

## 一个目标一行(缩进一点): "做什么 对象   现在的 / 要多少", 够了的写成绿的
func _objective_line(parent: Control, g: QuestGoal, now: int) -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	parent.add_child(margin)
	UiKit.label(g.progress_text(now), UiKit.GOOD if now >= g.need() else UiKit.HINT, 13, margin)

## 说明下面的两个按钮(测试 / 截图用)
func track_button() -> Button:
	return _track_button

func abandon_button() -> Button:
	return _abandon_button

## Track / Untrack: 换这个任务追踪没(追踪着的满了追踪不上, 按钮是灰的)
func _on_track() -> void:
	var q := QuestDB.quest(_selected)
	if q != null and game != null:
		game.player.quests.track(q.id, not game.player.quests.tracked().has(q.id))

## Abandon: 先确认
func _ask_abandon() -> void:
	var q := QuestDB.quest(_selected)
	if q == null or game == null or not game.player.quests.active.has(q.id):
		return
	_pending = q
	_write_confirm()
	_confirm.visible = true
	_sync_pin()   # 确认框开着: 这个界面钉在最前面(它的压暗在所有窗口上面)

## 确认框的字
func _write_confirm() -> void:
	if not _skip_ids.is_empty():
		_confirm_title.text = I18n.t("Skip these story quests?")
		_confirm_name.text = I18n.f("Finish past quests  x%d", [_skip_ids.size()])
		_confirm_name.add_theme_color_override("font_color", QuestTrim.GREEN)
		_confirm_hint.text = I18n.t("This grants their rewards and skips the remaining investigation and dialogue. Cancel to keep playing the story.")
		_confirm_yes.text = I18n.t("Skip story")
		_confirm_cancel.text = I18n.t("Cancel")
		return
	if _pending == null:
		return
	_confirm_title.text = I18n.t("Abandon this quest?")
	_confirm_name.text = I18n.t(_pending.display_name)
	_confirm_name.add_theme_color_override("font_color", UiKit.quest_color(_pending.kind))
	_confirm_hint.text = I18n.f("Its progress is lost. You can take it again from %s.", [TownDB.npc_where(_pending.giver)])
	_confirm_yes.text = I18n.t("Abandon")
	_confirm_cancel.text = I18n.t("Cancel")

## 不放弃了
func cancel_confirm() -> void:
	_skip_ids.clear()
	_confirm.visible = false
	_pending = null
	_sync_pin()

## 确认了: 那个任务还接着才放弃(开着的时候已经交了 / 放弃过就不办)
func _confirm_go() -> void:
	if not _skip_ids.is_empty():
		var current := _past_ids() == _skip_ids
		cancel_confirm()
		if current:
			_finish_past()
		return
	var q := _pending
	cancel_confirm()
	if q == null or game == null or not game.player.quests.abandon(q.id):
		return
	_flash(I18n.f("Abandoned  ·  %s", [I18n.t(q.display_name)]), UiKit.BAD)

## 确认框开着的时候这个界面钉在最前面, 关了就解开。见 UiWindow.pin
func _sync_pin() -> void:
	UiWindow.pin(UiWindow.find("quests"), _confirm.visible)

## 状态行写一句, STATUS_TIME 秒之后清掉
func _flash(text: String, color: Color) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", color)
	_status_time = STATUS_TIME

# ---------------------------------------------------------------- 读画面上的字(测试 / 截图用)
func tab() -> int:
	return _tab

## 第 i 页(Tab)的按钮
func tab_button(i: int) -> Button:
	return _tab_buttons[i] if i >= 0 and i < _tab_buttons.size() else null

## 清单里第 index 行; 没有返回 null
func row(index: int) -> QuestRow:
	return _rows[index] if index >= 0 and index < _rows.size() else null

func row_count() -> int:
	return _rows.size()

## 清单为空时写着的那一句; 有行时是空串
func empty_text() -> String:
	var only: Node = _rows_box.get_child(0) if _rows_box.get_child_count() == 1 else null
	return only.text if only is Label else ""

## 选中的是哪个任务 / 成就的 id(清单空着是 "")
func selected() -> String:
	return _selected

## 说明里的几行字(已翻译, 从上到下)
func detail_texts() -> PackedStringArray:
	return _texts_of(_detail)

## 成就那页清单上面的那一行(称号、成就点); 别的页是空串
func stage_text() -> String:
	return _stage.text if _stage.visible else ""

func status_text() -> String:
	return _status.text

## 最下面那行操作提示
func hint_text() -> String:
	return _hint.text

## 标题旁的 Finish past quests
func past_button() -> Button:
	return _past_button

## 标题旁的 Traits(开了特性窗口)
func traits_button() -> Button:
	return _traits_button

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

func confirm_yes() -> Button:
	return _confirm_yes

func confirm_cancel() -> Button:
	return _confirm_cancel

## 一块说明里的几行字(已翻译, 从上到下)
func _texts_of(box: VBoxContainer) -> PackedStringArray:
	var texts: PackedStringArray = []
	if box != null:
		_stack_texts(box, texts)
	return texts

func _stack_texts(node: Node, texts: PackedStringArray) -> void:
	for child in node.get_children():
		if child is Label:
			texts.append((child as Label).text)
		elif child is Container:
			_stack_texts(child, texts)

func _spring(parent: Container) -> void:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)

func _spacer(parent: VBoxContainer, height: float) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)

# ---------------------------------------------------------------- 和 NPC 说话
## 对话面板(不拖、不记位置): 标题是这个 NPC, 清单列它的任务(每行右边是 Complete / Accept), 下面是选中的那一个的说明,
## 最下面是 Shop(它是店员才有)和 Leave
func _build_talk() -> void:
	_talk = PanelContainer.new()
	_talk.add_theme_stylebox_override("panel", UiKit.panel_style())
	_talk.custom_minimum_size.x = TALK_WIDTH
	_talk.anchor_left = 0.5
	_talk.anchor_right = 0.5
	_talk.anchor_top = 0.5
	_talk.anchor_bottom = 0.5
	_talk.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_talk.grow_vertical = Control.GROW_DIRECTION_BOTH
	_talk.visible = false
	add_child(_talk)
	UiWindow.watch_panel(_talk)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_talk.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	box.add_child(head)
	_talk_title = UiKit.label("", UiKit.KEY, 18, head)
	_spring(head)
	_talk_close = UiKit.button(I18n.t("Close"))
	_talk_close.pressed.connect(_leave)
	head.add_child(_talk_close)

	if _illustrated:
		WardrobeTrim.panel(_talk)
		_talk.custom_minimum_size = QuestTrim.TALK_SIZE
		_talk.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_talk.size = QuestTrim.TALK_SIZE
		head.visible = false
		_speaker = QuestTrim.Speaker.new()
		box.add_child(_speaker)
		box.add_theme_constant_override("separation", 8)

	_talk_scroll = ScrollContainer.new()
	_talk_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_talk_scroll)
	_talk_rows_box = VBoxContainer.new()
	_talk_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_talk_rows_box.add_theme_constant_override("separation", 3)
	_talk_scroll.add_child(_talk_rows_box)
	_talk_detail = VBoxContainer.new()
	_talk_detail.add_theme_constant_override("separation", 4)
	_talk_detail.custom_minimum_size = Vector2(0.0, TALK_DETAIL_HEIGHT)
	if _illustrated:
		CounterTrim.scrollbar(_talk_scroll)
		_talk_detail.custom_minimum_size.y = 0
		QuestTrim.scroll_box(box, _talk_detail)
	else:
		box.add_child(_talk_detail)
	_talk_status = UiKit.label("", UiKit.GOOD, 13, box)
	_talk_status.custom_minimum_size = Vector2(0.0, 18.0)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	box.add_child(foot)
	_talk_shop = UiKit.button(I18n.t("Shop"))
	_talk_shop.pressed.connect(_on_talk_shop)
	_talk_shop.visible = false
	foot.add_child(_talk_shop)
	_spring(foot)
	_talk_leave = UiKit.button(I18n.t("Leave"))
	_talk_leave.pressed.connect(_leave)
	foot.add_child(_talk_leave)
	if _illustrated:
		_talk_status.add_theme_font_size_override("font_size", 14)
		_talk_status.hide()
		_talk_status.clip_text = true
		for b: Button in [_talk_shop, _talk_leave]:
			WardrobeTrim.button(b)
			b.custom_minimum_size = Vector2(114, 34)
		foot.move_child(_talk_leave, 0)
		_primary = UiKit.button("")
		QuestTrim.primary(_primary)
		# 双击接取时第二下不能误交材料或接下一个任务。
		_primary.gui_input.connect(_guard_repeat)
		_primary.pressed.connect(_act_on_selection)
		foot.add_child(_primary)

func _guard_repeat(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.double_click:
		_primary.accept_event()

## 先选中看过目标、消耗与报酬，再对这一行操作。进行中可直接翻到手册中对应的一页。
func _act_on_selection() -> void:
	if not _talk.visible or _npc == null or game == null:
		return
	for i in _talk_quests.size():
		if _talk_quests[i].id != _talk_selected:
			continue
		if _talk_actions[i] == QuestRow.Action.NONE:
			_tab = Tab.ACTIVE
			_selected = _talk_selected
			_set_journal_open(true)
			var index := _row_of(_selected)
			if index >= 0:
				_scroll.ensure_control_visible.call_deferred(_rows[index])
		else:
			_on_talk_action(_talk_rows[i])
		return

## 和有任务的 NPC 搭话时收起手册。对话期间固定面板位置，防止玩家移动时按钮换边。
func open_talk(npc: Prop) -> void:
	if _illustrated:
		receipt.hide()
		_talk_status.hide()
	_npc = npc
	_window.visible = false
	cancel_confirm()
	_talk_selected = ""
	_talk_status.text = ""
	_status_time = 0.0
	_write_talk_title()
	if _illustrated:
		var width := get_viewport().get_visible_rect().size.x
		var left := npc.get_global_transform_with_canvas().origin.x >= width * 0.5
		_talk.position = Vector2(16 if left else width - QuestTrim.TALK_SIZE.x - 16, 152)
		_talk_scroll.scroll_vertical = 0
	_talk_shop.visible = npc.is_keeper()
	_talk.visible = true
	UiWindow.raise(UiWindow.find("quests"))   # 和别的窗口叠着的时候它在上面
	_refresh_talk()

func _write_talk_title() -> void:
	if _npc != null:
		_talk_title.text = TownDB.npc_name(_npc.npc) if _npc.npc != "" else I18n.t(_npc.label)
		if _illustrated:
			_speaker.show_person(_npc, _talk_title.text)
			if _npc.is_keeper():
				_talk_shop.text = I18n.t(ShopDB.shop(_npc.shop).display_name)

## Game 关了说话的面板: 人物走出了那个 NPC 的范围、换地点、开大地图, 或者这里让它关的
func closed_by_game() -> void:
	_talk.visible = false
	_npc = null

func talk_open() -> bool:
	return _talk.visible

## 说话的面板开着的时候和谁说话; 没开是 null
func npc() -> Prop:
	return _npc

## 界面这边要收起它(Esc / 关闭 / Leave): 交给 Game 关, 它关了会发 dialog_closed, 这里在 closed_by_game 里收起来
func _leave() -> void:
	if game != null:
		game.close_dialog()

## 它是店员: 收起说话的面板, 开它的商店
func _on_talk_shop() -> void:
	var keeper := _npc
	if game == null or keeper == null:
		return
	game.close_dialog()
	game.open_shop(keeper.shop, keeper)

## 说话的清单: 这个 NPC 的任务——能交的、能接的在前(各按配置里的顺序), 接着还没够的在后面。每行右边是它的按钮
func _refresh_talk() -> void:
	if game == null or not _talk.visible or _npc == null:
		return
	var quests := game.player.quests
	_clear_rows(_talk_rows_box, _talk_rows)
	_talk_quests.clear()
	_talk_actions.clear()
	for q in quests.ready_at(_npc.npc, game.player):
		_add_talk_row(q, QuestRow.Action.COMPLETE)
	var player: Player = game.player
	for q in quests.available_at(_npc.npc, player.level, player.class_id):
		_add_talk_row(q, QuestRow.Action.ACCEPT)
	for q in quests.pending_at(_npc.npc, game.player):
		_add_talk_row(q, QuestRow.Action.NONE)
	if _illustrated:
		_talk_scroll.custom_minimum_size.y = QuestTrim.ROW if _talk_rows.size() < 2 else QuestTrim.ROW * 2 + 3
	else:
		_fit_list(_talk_scroll, TALK_ROWS, _talk_rows.size())
	if _talk_rows.is_empty():
		UiKit.label(I18n.t("Nothing to talk about"), UiKit.HINT, 13, _talk_rows_box)   # 面板还开着(人物直接按的 X): 每帧的 _process 让 Game 收起它
	# 选中的那一行没了(交了 / 接上了)= 选第一行
	var kept := false
	for q in _talk_quests:
		kept = kept or q.id == _talk_selected
	if not kept:
		_talk_selected = _talk_quests[0].id if not _talk_quests.is_empty() else ""
	for i in _talk_rows.size():
		_talk_rows[i].selected = _talk_quests[i].id == _talk_selected
	var chosen: QuestDef = null
	for q in _talk_quests:
		if q.id == _talk_selected:
			chosen = q
	if _illustrated:
		_primary.visible = chosen != null
		if chosen != null:
			var action := _talk_actions[_talk_quests.find(chosen)]
			_primary.text = I18n.t(["Quest journal", "Take quest", "Hand in"][action])
	_fill_detail(_talk_detail, chosen, false)

## 加一行: 能交的金色 + Complete, 能接的按种类的颜色 + Accept, 接着还没够的灰的(右边写目标够了几个)
func _add_talk_row(q: QuestDef, action: int) -> void:
	var row_view := QuestRow.new()
	if _illustrated:
		row_view.illustrated = true
		row_view.custom_minimum_size.y = QuestTrim.ROW
	row_view.title = I18n.t(q.display_name)
	if _illustrated:
		row_view.color = UiKit.quest_color(q.kind)
		row_view.note = I18n.t(QuestDef.KIND_TEXTS[q.kind])
		if action == QuestRow.Action.NONE:
			row_view.right = I18n.t("In progress") + "   " + _goals_text(q)
			row_view.right_color = QuestTrim.MUTED
		elif action == QuestRow.Action.ACCEPT:
			row_view.right = I18n.t("On offer")
		else:
			row_view.right = I18n.t("Ready to hand in")
			row_view.right_color = QuestTrim.GREEN
	elif action == QuestRow.Action.NONE:
		row_view.color = UiKit.HINT
		row_view.right = _goals_text(q)
		row_view.right_color = UiKit.HINT
	else:
		row_view.color = UiKit.KEY if action == QuestRow.Action.COMPLETE else UiKit.quest_color(q.kind)
		row_view.set_action(I18n.t(QuestRow.ACTION_KEYS[action]))
	row_view.clicked.connect(_on_talk_row_clicked)
	row_view.action_pressed.connect(_on_talk_action)
	_talk_rows_box.add_child(row_view)
	_talk_rows.append(row_view)
	_talk_quests.append(q)
	_talk_actions.append(action)

## 点了说话的清单里的一行: 选中它, 下面写它的说明
func _on_talk_row_clicked(row_view: QuestRow) -> void:
	var index := _talk_rows.find(row_view)
	if index >= 0:
		if _illustrated and _talk_selected != _talk_quests[index].id:
			_talk_status.text = ""
			_talk_status.hide()
		_talk_selected = _talk_quests[index].id
		_refresh_talk()

## 点了一行右边的按钮: 能交的交、能接的接。办成了这个 NPC 没有别的事了就收起面板; 没办成(东西不够 / 物品栏满了)面板留着, 写原因
func _on_talk_action(row_view: QuestRow) -> void:
	var index := _talk_rows.find(row_view)
	if index < 0 or game == null or _npc == null:
		return
	var quests := game.player.quests
	var q: QuestDef = _talk_quests[index]
	var name := I18n.t(q.display_name)
	var done := true
	var text := ""
	match _talk_actions[index]:
		QuestRow.Action.ACCEPT:
			done = quests.accept(q, game.player.level, game.player.class_id)
			text = I18n.f("Accepted  ·  %s", [name]) if done else quests.can_accept(q, game.player.level, game.player.class_id)
		QuestRow.Action.COMPLETE:
			if _illustrated:
				handing_in = q.id
				receipt.begin(game.player)
			var failed: String = quests.complete(q.id, game.player)
			handing_in = ""
			done = failed == ""
			text = I18n.f("Completed  ·  %s", [name]) if done else failed
			if _illustrated and done:
				receipt.finish(game.player, q, _talk.position.x < 100)
				text = ""
		_:
			return
	# 接上了 / 交成了、这个 NPC 没有别的事了的: 清单空了, 每帧的 _process 让 Game 收起它(这里不用再单独关一次)
	if _illustrated and not done and text == I18n.t("Inventory full"):
		text = I18n.t("Make room in your bag, then try again.")
	_talk_status.text = text
	if _illustrated:
		_talk_status.visible = text != ""
	_talk_status.add_theme_color_override("font_color", UiKit.GOOD if done else UiKit.BAD)
	_status_time = STATUS_TIME
	_refresh_talk()

func talk_title_text() -> String:
	return _talk_title.text

## 说话的清单里第 index 行; 没有返回 null
func talk_row(index: int) -> QuestRow:
	return _talk_rows[index] if index >= 0 and index < _talk_rows.size() else null

func talk_row_count() -> int:
	return _talk_rows.size()

## 第 index 行的接取或交付按钮，普通模式下只对选中的任务提供。
func talk_action(index: int) -> Button:
	if _illustrated:
		if index < 0 or index >= _talk_rows.size() or not _talk_rows[index].selected or _talk_actions[index] == QuestRow.Action.NONE:
			return null
		return _primary
	return _talk_rows[index].action if index >= 0 and index < _talk_rows.size() else null

## 说话的面板下面那块说明里的几行字
func talk_detail_texts() -> PackedStringArray:
	return _texts_of(_talk_detail)

func talk_status_text() -> String:
	return _talk_status.text

func talk_shop_button() -> Button:
	return _talk_shop

func talk_leave_button() -> Button:
	return _talk_leave

func talk_close_button() -> Button:
	return _talk_close

func talk_window() -> Control:
	return _talk

# ---------------------------------------------------------------- 放弃的确认框
## 确认框: 铺满屏幕的一层挡住后面的鼠标并压暗, 中间一块面板写着标题、任务名、说明和 Abandon / Cancel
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
	# 它压在任务手册的清单和说明上面: 底板要不透明的, 不然后面的字会透上来
	panel.add_theme_stylebox_override("panel", UiKit.panel_style(Color.TRANSPARENT, true))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_confirm.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	_confirm_title = UiKit.label("", UiKit.TEXT, 18, box)
	_confirm_name = UiKit.label("", UiKit.TEXT, 15, box)
	_confirm_hint = UiKit.label("", UiKit.HINT, 12, box)
	_confirm_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_hint.custom_minimum_size = Vector2(320, 0)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	_confirm_yes = UiKit.button("")
	_confirm_yes.pressed.connect(_confirm_go)
	buttons.add_child(_confirm_yes)
	_confirm_cancel = UiKit.button("")
	_confirm_cancel.pressed.connect(cancel_confirm)
	buttons.add_child(_confirm_cancel)
	if _illustrated:
		WardrobeTrim.panel(panel)
		WardrobeTrim.button(_confirm_cancel, true)
		WardrobeTrim.button(_confirm_yes, true)
		_confirm_hint.custom_minimum_size.x = 386
		_confirm_hint.add_theme_font_size_override("font_size", 15)
		_confirm_title.add_theme_color_override("font_color", QuestTrim.LIGHT)
		box.add_theme_constant_override("separation", 16)

## 换了语言(I18n 换了语言之后会在场景树里找有这个方法的节点): 页名、按钮、提示框里的字重写, 开着的话内容再写一遍。
## 任务 / 成就的名字和说明是显示时才翻译的, 跟着 _refresh 换
func retranslate() -> void:
	if _title == null:
		return
	for i in _tab_buttons.size():
		_tab_buttons[i].text = I18n.t(TAB_KEYS[_tab_ids[i]])
	_close.text = I18n.t("Close")
	_traits_button.text = I18n.t("Traits")
	_talk_close.text = I18n.t("Close")
	_talk_shop.text = I18n.t("Shop")
	_talk_leave.text = I18n.t("Leave")
	if _confirm.visible:
		_write_confirm()
	if _illustrated:
		receipt.hide()
		_talk_status.hide()
		_talk_status.text = ""
	_write_talk_title()
	_refresh()


## 清单里的一行: 名字(种类上色)、名字后面的小字(种类 / 能交了 / 上哪儿接)、右边的字(目标够了的进度 / 等级 / 成就点)。
## 和 NPC 说话的清单里右边还有一个按钮(Accept / Complete)。点一下报上去, 带按钮的按钮按下去也报上去; 鼠标停上去 / 离开也报上去
class QuestRow extends Control:
	signal clicked(row: QuestRow)
	signal action_pressed(row: QuestRow)
	signal hover_changed(row: QuestRow, over: bool)

	## 右边的按钮是哪一种: 没有 / Accept / Complete
	enum Action { NONE, ACCEPT, COMPLETE }
	## 每一种按钮上的字(英文原文, 翻译键), 和 Action 一个顺序(第一种用不着)
	const ACTION_KEYS := ["", "Accept", "Complete"]

	const HEIGHT := 30.0
	## 至少这么宽(刚建出来、容器还没排版的时候也点得到; 排完版会撑满清单)
	const WIDTH := 200.0
	## 右边的按钮多宽(和它右边的留白)
	const ACTION_W := 88.0

	var title := "":
		set(value):
			title = value
			queue_redraw()
	var color := UiKit.TEXT:
		set(value):
			color = value
			queue_redraw()
	## 名字后面的小字和它的颜色
	var note := "":
		set(value):
			note = value
			queue_redraw()
	var note_color := UiKit.HINT:
		set(value):
			note_color = value
			queue_redraw()
	## 右边的字和它的颜色
	var right := "":
		set(value):
			right = value
			queue_redraw()
	var right_color := UiKit.KEY:
		set(value):
			right_color = value
			queue_redraw()
	var selected := false:
		set(value):
			if selected != value:
				selected = value
				queue_redraw()
	var hovered := false:
		set(value):
			if hovered != value:
				hovered = value
				queue_redraw()
	## 右边的按钮(和 NPC 说话的清单里); 没有是 null
	var action: Button = null

	var illustrated := false
	var _bg := StyleBoxFlat.new()
	var _frame := StyleBoxFlat.new()

	func _init() -> void:
		custom_minimum_size = Vector2(WIDTH, HEIGHT)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(_set_hover.bind(true))
		mouse_exited.connect(_set_hover.bind(false))
		resized.connect(_layout_action)
		_bg.set_corner_radius_all(5)
		_bg.bg_color = Color(0.10, 0.11, 0.16, 0.95)
		_frame.set_corner_radius_all(5)
		_frame.set_border_width_all(1)

	## 右边的按钮写什么字(已翻译); 第一次调用的时候建按钮
	func set_action(text: String) -> void:
		if action == null:
			action = UiKit.button(text)
			action.add_theme_font_size_override("font_size", 12)
			add_child(action)
			action.pressed.connect(action_pressed.emit.bind(self))
		else:
			action.text = text
		_layout_action()

	func _layout_action() -> void:
		if action == null:
			return
		action.size = action.get_combined_minimum_size()
		action.position = Vector2(size.x - ACTION_W, (size.y - action.size.y) * 0.5)

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			clicked.emit(self)

	func _set_hover(over: bool) -> void:
		hovered = over
		hover_changed.emit(self, over)

	## 画出来的几段字(已翻译): 名字、名字后面的小字、右边的字
	func title_text() -> String:
		return title

	func note_text() -> String:
		return note

	func right_text() -> String:
		return right

	func _draw() -> void:
		if illustrated:
			QuestTrim.row(self, title, note, right, color, note_color, right_color, selected, hovered)
			return
		var r := Rect2(Vector2.ZERO, size)
		_bg.bg_color = Color(0.10, 0.11, 0.16, 0.95).lerp(UiKit.KEY, 0.18 if selected else (0.10 if hovered else 0.0))
		draw_style_box(_bg, r)
		_frame.bg_color = Color.TRANSPARENT
		_frame.border_color = Color(1, 1, 1, 0.18 if selected else (0.10 if hovered else 0.0))
		draw_style_box(_frame, r.grow(-0.75))
		if action != null:
			_layout_action()
		var font := UiKit.font()
		# 字最多写到哪儿: 右边留白, 有按钮的写到按钮前面
		var limit := r.size.x - 8.0
		if action != null:
			limit = action.position.x - 6.0
		if right != "":
			var w := font.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			draw_string(font, Vector2(limit - w, 20.0), right, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, right_color)
			limit -= w + 8.0
		var name_w := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		draw_string(font, Vector2(8.0, 20.0), title, HORIZONTAL_ALIGNMENT_LEFT, limit - 8.0, 14, color)
		# 名字后面的小字(种类 / 上哪儿接 / 完成过几次); 放得下才写
		if note != "" and 8.0 + name_w + 8.0 < limit:
			draw_string(font, Vector2(8.0 + name_w + 8.0, 20.0), note, HORIZONTAL_ALIGNMENT_LEFT, limit - name_w - 16.0, 12, note_color)
