extends CanvasLayer
## 稀有秘技按当前职业提示目标、未学习状态和触发条件。
## 普通模式使用双列装备页。原画随职业切换，背包显示本页空位或筛选命中数，悬停比较整套装备的数值加成。
## 装备说明列出单件的变招与触发条件，套装效果单列。首领专属装备另标出产地。
## 散件按实例显示底材品质、实际属性与词条的上下限，金字标出满值。模板和旧件不虚构品质。
## 联动预览只与身上其他部位配对，背包、地图与铁匠铺候选统一按换上后计算。
## 开发模式保留旧布局；购买、穿脱、强化、拖放与快捷栏均使用同一份 Inventory。
## 物品栏的界面: 物品栏窗口(左边纸娃娃, 右边物品栏)、底部的快捷栏、提示框、拿在手里跟着鼠标走的物品、
## 丢弃确认框。
## 数据在玩家的 Inventory 里; 这里只显示它、调用它的方法移动物品。人物能力由 Player 自己按装备刷新。
##
## 操作(和 DNF 一样):
##   Alt + 右键       物品栏装备打开同部位换装试算，筛选、穿戴与锁定状态均不变。
##   Ctrl + 右键      收藏锁定 / 解锁身上或背包装备，锁定后可穿脱和移动，不可丢弃。收藏筛选可叠加关注与搜索。
##   Shift + 右键     点背包或身上的带孔白色散件，打开镶嵌面板；Esc / 物品栏键先关镶嵌。
##   I / Esc          开关物品栏窗口          1 ~ 6   使用快捷栏里的消耗品
##   左键             拿起 / 放下: 手里的物品跟着鼠标走; 再点一格, 空格就放下, 同种物品合并, 不同的话互换;
##                    手里拿着东西时点窗口外面, 或者按下后拖出窗口松开 = 扔到地上(脚前)。
##                    稀有及以上扔之前先弹确认框。拖到开着的商店窗口上松开 = 卖给商店(ItemUI.sell_target, 规则在 ShopUI)
##   右键             物品栏里的装备穿上 / 消耗品用一个 / 装备槽里的脱下来; 手里拿着东西时点窗口外面 = 收回。
##                    增幅书(任务 84)是选目标的: 右键一下进入"选一件装备", 再左键点物品栏装备页 / 纸娃娃上的一件(能打的格子描红框)——
##                    Esc / 右键 / 点到别的格子取消(见 _targeting / _on_slot_clicked / _write_hints)
##   Shift + 左键     快速移动: 物品栏里的装备 -> 部位, 部位 -> 物品栏, 物品栏和快捷栏之间的消耗品
##   整理 Sort        整理当前分类，旁边规则按钮单开自动整理面板。拿着物品或选择目标时禁用
##   拖 EQUIPMENT 标题  把窗口拖走(位置记在设置文件里; 右键点标题回默认的地方, 见 UiWindow)
## 物品栏那一列最下面一行靠右是身上带着的金币(和 DNF 一样金币不是物品, 写在物品栏窗口里)。
## 同一组 24 格按页复用。未检索时直接访问本页，检索后仍指向原来的物品栏格子；滚轮可在拖动时翻页。
## 搜索框交由 LineEdit 处理输入法，Esc 清除检索。关注角标来自掉落过滤器。共享仓库只在城镇开放。
## 强化过的装备角上写强化等级(+3, ItemSlot.plus_text; 增幅的——打了红字的——是红字, 任务 84), 磨损了(耐久 0)的图标泛红; 提示框里装备多写: 强化加的属性、耐久、所属套装
## (现在穿着几件 / 套装效果; 见 _tt_enhance / _tt_durability / _tt_set); 增幅的写"Amplify +n: 强化加的属性 · 红字"(刚打了红字还没增幅的写 Red letter: 哪一种四维);
## 带护盾的装备(任务 81)在属性那一块里每种护盾一行、带属性攻击的(任务 82)多一行(见 _fill_stats);
## 白装 Shift + 右键打开镶嵌工坊。提示框展示本件孔位效果、史诗独有印记与实际词条等级。
## 带随机词条的装备(任务 85)在属性后面多一块、一条一行(自己的颜色, 锁着的后面写一声, 见 _fill_tooltip 里的 _tt_affix), 格子左上角一个小圆点(ItemSlot.shows_affixes)。
## 别的界面借提示框时可以带上自己的一块( extra: 商店里
## 写修理的价钱 / 强化的成功率, 见 show_item_tooltip), 外面那一块变了把它再调一遍就是重写。
## 提示框别的界面也借来用(商店的货单, 见 show_item_tooltip): 跟着鼠标走、不去压窗口带的最下面的操作提示和底部那一排(UiKit.place_tooltip)。
## 窗口开着游戏不停: 键盘照常操作人物。
## 文字都过 I18n.t / I18n.f(见 i18n.gd): 写死的文字记着是哪几个 Label / Button, 换语言的时候 retranslate() 重写一遍;
## 提示框 / 丢弃确认框里的字在重写的时候翻译, 格子里的部位名在重画的时候翻译(ItemSlot)。

signal attributes_requested
signal stage_requested(stage: String, tier: int)

## 格子的大小和间距
const SLOT := ItemSlot.SIZE
const GAP := 4.0
## 纸娃娃的部位: 预览左面一列 / 上面一排 / 右面一列 / 下面一排(各自从上到下 / 从左到右)。
## 配置里的每个部位要正好出现一次(测试会检查)
const DOLL_LEFT := ["support", "top", "bracelet", "weapon"]
const DOLL_TOP := ["shoulder", "title", "necklace"]
const DOLL_RIGHT := ["earring", "magic_stone", "ring"]
const DOLL_BOTTOM := ["belt", "bottom", "shoes"]
## 纸娃娃下面显示的能力
const STAT_ROWS := ["atk", "def", "hp", "move_speed", "attack_speed"]

## 玩家的物品在它的 Inventory 里; 设好之后界面跟着它走
var player: Player = null:
	set(value):
		player = value
		if is_node_ready():
			_bind()

var game: Game
var inventory: Inventory = null
var _index := BagIndex.new()
var _views: Array[ItemSlot] = []
var _matches: Array[int] = []
var _page := 0
var _pages := 1
var _query := ""
var _search := LineEdit.new()
var _valuable: Button
var _favorite: Button
var _kept_time := 0.0
var _first: Button
var _prev: Button
var _next: Button
var _last: Button
var _page_label: Label
var _chest_button: Button
var _filter_button: Button
var _chest := ChestPanel.new()
var _filter := LootFilterPanel.new()
var _rules: Button
var _tracking: Button
var _wishes := WishPanel.new()
var _loot := LootPanel.new()
var _loot_button: Button
var _reopen: RunLog
var _organize := OrganizePanel.new()
var _insight := InsightPanel.new()
var _tt_insight: Label
var _hand_piece: ItemStack
var _target_book: ItemStack
var _confirm_piece: ItemStack
var _tt_mark: Label
var _tt_favorite: Label

## 别的界面上也算"窗口里面"的面板(技能窗口 / 技能栏 / 商店窗口): 手里拿着物品点到它们上面, 不算点到窗口外面, 不会扔
var extra_areas: Array[Control] = []
## 手里拿着物品拖到商店窗口上松开 = 卖给商店(main.gd 接上 ShopUI.sell_held): 传来源格和松开的位置, 返回这一下归不归商店管
var sell_target: Callable = Callable()

var _backdrop: Control
## 提示框所在的图层(在技能界面之上)
var _tt_layer: CanvasLayer
var _window: PanelContainer
var _quick_bar: PanelContainer
var _bag_grid: GridContainer
var _tab_buttons: Array[Button] = []
## 物品栏现在显示第几页(ItemDB.tabs() 的序号)
var _tab := -1
var _doll_preview: TextureRect
var _stat_labels: Dictionary = {}
var _stat_names: Dictionary = {}
var _space: Label
var _attributes: Button
var _preview_class := ""
var _comparison: VBoxContainer
var _compare_title: Label
var _compare_rows: GridContainer
var _compare_icon: TextureRect
var _bag_heading: Label
## 格子: Inventory.Ref.key() -> ItemSlot
var _slots: Dictionary = {}
## 快捷栏的格子(序号 = 第几格)
var _quick_views: Array[ItemSlot] = []
## 拿在手里的物品的来源格; null = 手里没东西
var _hand: Inventory.Ref = null
## 增幅书"选一件装备"(任务 84): _targeting 是那本书在哪一格(右键了它); null = 没在选。
## 选的时候左键点到一件装备 = 把书用在它身上(Player.use_amplify_book), 别的点击 / Esc / 关窗口 / 书没了 = 取消
var _targeting: Inventory.Ref = null
var _held_view: ItemSlot
var _tooltip: PanelContainer
var _hovered: ItemSlot = null
var _mouse := Vector2.ZERO
## 选孔时保持物品栏在最前，避免操作到背后的格子。
var _socket_panel := SocketPanel.new()
## 丢弃确认框: 铺满屏幕的一层(挡住后面的鼠标)+ 中间的面板; 开着的时候 _confirm_ref 是要扔的那一格
var _confirm: Control
var _confirm_name: Label
var _confirm_ref: Inventory.Ref = null
## 写死了文字的控件(换语言的时候重写, 见 retranslate): 窗口标题、分页按钮、整理按钮、两行操作提示、确认框里的字
var _title: Label
var _sort: Button
var _hints: Array[Label] = []
var _confirm_title: Label
var _confirm_hint: Label
var _confirm_yes: Button
var _confirm_cancel: Button
## 物品栏那一列最下面、靠右: 身上带着的金币
var _gold_tag: GoldTag
## 别的界面借提示框时(见 show_item_tooltip)显示着的东西、它的操作提示和价钱那一行; _external == null = 没借出去。
## 借的人可以连这一格一起给(装备的强化等级 / 耐久跟着显示), 和几行额外的说明(商店的强化页写成功率、失败的后果)
var _external: ItemDef = null
var _external_compare := false
var _external_layer := 0
var _external_hint := ""
var _external_price := ""
var _external_stack: ItemStack = null
var _external_extra: PackedStringArray = PackedStringArray()

func _ready() -> void:
	# 铺满屏幕的一层: 手里拿着物品时接住点到窗口外面的鼠标(扔手里的物品)。
	# 手里没东西时它不接鼠标, 否则会挡住图层在它下面的技能界面(见 _refresh)
	_backdrop = Control.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.gui_input.connect(_on_backdrop_input)
	add_child(_backdrop)
	# 提示框单独放一层: 要盖在技能界面(技能栏在底部那一排的右边那一块)的面板上面
	_tt_layer = CanvasLayer.new()
	_tt_layer.layer = 10
	add_child(_tt_layer)
	_build_tooltip()
	_build_quick_bar()
	_build_window()
	# 手里的物品放在提示框那一层里、排在提示框的后面(画在它上面): 拖到开着的商店窗口(图层 3)上面时也看得见手里拿着的是什么
	_held_view = ItemSlot.new()
	_held_view.wardrobe_slot = not Game.dev_mode
	_held_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_held_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_held_view.visible = false
	_tt_layer.add_child(_held_view)
	# 确认框盖在最上面(挡住窗口和快捷栏的鼠标)
	_build_confirm()
	add_child(_socket_panel)
	_socket_panel.closed.connect(_sync_pin)
	add_child(_chest)
	add_child(_filter)
	_chest.closed.connect(_sync_pin)
	_filter.closed.connect(_sync_pin)
	_filter.changed.connect(_filter_changed)
	add_child(_organize)
	_organize.closed.connect(_sync_pin)
	add_child(_wishes)
	_wishes.closed.connect(_sync_pin)
	_wishes.changed.connect(_refresh)
	_wishes.inspect.connect(_compare_wish)
	_wishes.locate.connect(stage_requested.emit)
	add_child(_loot)
	UiWindow.watch_panel(_loot)
	_loot.closed.connect(_sync_pin)
	_loot.inspect.connect(_inspect_loot)
	_loot.returning.connect(_settle_in_town)
	add_child(_insight)
	_insight.closed.connect(_sync_pin)
	if player != null:
		_bind()

func _bind() -> void:
	_close_panels()
	if inventory != null and inventory.changed.is_connected(_contents_changed):
		inventory.changed.disconnect(_contents_changed)
		inventory.gold_changed.disconnect(_on_gold_changed)
		inventory.worn.disconnect(_on_worn)
	inventory = player.inventory if player != null else null
	if inventory != null:
		inventory.changed.connect(_contents_changed)
		inventory.gold_changed.connect(_on_gold_changed)
		inventory.worn.connect(_on_worn)
	_targeting = null
	_target_book = null
	_page = 0
	_search.text = ""
	_valuable.set_pressed_no_signal(false)
	_favorite.set_pressed_no_signal(false)
	_contents_changed()

func _contents_changed() -> void:
	if _loot.visible:
		_loot.sync()
	# 刷新订阅可能早于首次搜索；先丢弃旧位置，不能等其他信号回调。
	_index.invalidate()
	_refresh()

func _filter_changed() -> void:
	if game != null:
		game._touch_save()
	_refresh()

func _panel_open() -> bool:
	return _socket_panel.visible or _chest.visible or _filter.visible or _organize.visible or _insight.visible or _wishes.visible or _loot.visible

func _close_panels() -> void:
	if _socket_panel.visible:
		_socket_panel.close()
	if _chest.visible:
		_chest.close()
	if _filter.visible:
		_filter.close()
	if _organize.visible:
		_organize.close()
	if _insight.visible:
		_insight.close()
	if _wishes.visible:
		_wishes.close()
	if _loot.visible:
		_loot.close()

## 结算入口和背包共用顶层窗口。原来未开背包时不替玩家打开，关掉后仍是通关画面。
func open_loot() -> void:
	if game == null or _hand != null or _targeting != null or _confirm.visible or _panel_open() or UiWindow.pinned() != null:
		return
	if game.loot_report() == null or game.loot_report().gear.is_empty() or not game.can_open_shop() or game.menu_open:
		return
	_search.release_focus()
	hide_tooltip()
	_hovered = null
	_loot.open(game)
	_sync_pin()

func close_loot() -> void:
	if _loot.visible:
		_insight.close()
		_loot.close()

func check_loot(report: RunLog) -> void:
	if _loot.visible and _loot.report != report:
		close_loot()
	if report != null:
		_reopen = null

func _settle_in_town() -> void:
	_reopen = _loot.report
	game.enter_town()

func resume_loot() -> void:
	var previous := _reopen
	_reopen = null
	if previous != null and previous == game.loot_report():
		open_loot()

func _inspect_loot(piece: ItemStack) -> void:
	if _loot.visible and not _insight.visible and piece in inventory.bag.equipment:
		_insight.open(player,piece)

func _in_town() -> bool:
	return SharedChest.available(game)

func _update_actions() -> void:
	var busy := _hand != null or _targeting != null
	_sort.disabled = busy
	_rules.disabled = busy or game == null or game.place is TrainingGround
	_tracking.disabled = _rules.disabled
	var report := game.loot_report() if game != null else null
	_loot_button.visible = report != null and not report.gear.is_empty()
	_loot_button.disabled = busy
	if _wishes.visible and _tracking.disabled:
		_wishes.close()
	if _organize.visible and _rules.disabled:
		_organize.close()
	_filter_button.disabled = busy or game == null
	_chest_button.disabled = busy or not _in_town()
	if _chest.visible and not _in_town():
		_chest.close()

func _prepare_panel() -> bool:
	if not is_open() or _panel_open() or _confirm.visible or _hand != null or _targeting != null or UiWindow.pinned() != null:
		return false
	_search.release_focus()
	hide_tooltip()
	_hovered = null
	return true

func _open_rules() -> void:
	if game != null and not game.place is TrainingGround and _prepare_panel():
		_organize.open(game)
		_sync_pin()

func _open_wishes() -> void:
	if game != null and not game.place is TrainingGround and _prepare_panel():
		_wishes.open(game)
		_sync_pin()

## 结果中的实物可在背包其它分页。只借用对比卡，不改原来的搜索和页码。
func _compare_wish(piece: ItemStack) -> void:
	if _wishes.visible and not _insight.visible and piece != null and piece in inventory.bag.equipment:
		_insight.open(player,piece)
		_sync_pin()

func _open_insight(view: ItemSlot) -> void:
	var ref: Inventory.Ref = view.get_meta("ref")
	var piece := view.stack
	if ref.container != Inventory.Ref.BAG or piece == null or piece.def.type != ItemDef.Type.EQUIPMENT:
		return
	if inventory != null and piece == inventory.stack_at(ref) and _prepare_panel():
		_insight.open(player, piece)
		_sync_pin()

func _open_panel(chest: bool) -> void:
	if game == null or (chest and not _in_town()) or not _prepare_panel():
		return
	if chest:
		_chest.open(game)
	else:
		_filter.open(game)
	_sync_pin()

## 身上的装备磨了一下(打中 / 被打中): 开着的提示框里的耐久那一行重写。格子里不写耐久, 别的不用动
func _on_worn() -> void:
	_socket_panel.sync()
	if _insight.visible:
		_insight.sync()
	if _tooltip.visible and _hovered != null:
		_show_tooltip(_hovered)

## 金币变了(捡到 / 买卖): 窗口里那一行跟着改
func _on_gold_changed(_delta: int) -> void:
	_refresh()

# ---------------------------------------------------------------- 输入
func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse = event.position
	if _loot.visible:
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("toggle_inventory"):
			if _insight.visible:
				_insight.cancel()
			else:
				_loot.cancel()
		if event is InputEventKey or event is InputEventAction or event is InputEventJoypadButton:
			get_viewport().set_input_as_handled()
		return
	if not _window.visible:
		return
	var cancel := event.is_action_pressed("ui_cancel")
	if _panel_open():
		if cancel or (event.is_action_pressed("toggle_inventory") and not get_viewport().gui_get_focus_owner() is LineEdit):
			if _chest.visible:
				_chest.cancel()
			elif _filter.visible:
				_filter.cancel()
			elif _organize.visible:
				_organize.cancel()
			elif _insight.visible:
				_insight.cancel()
			elif _wishes.visible:
				_wishes.cancel()
			else:
				_socket_panel.cancel()
			get_viewport().set_input_as_handled()
		return
	if _confirm.visible:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if _bag_grid.get_global_rect().has_point(_mouse) and UiWindow.top() == UiWindow.find("inventory"):
				_go_page(_page + (1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1))
				get_viewport().set_input_as_handled()
			return
		if not _search.get_global_rect().has_point(_mouse):
			_search.release_focus()
	if cancel and (_search.has_focus() or (_filtering() and _targeting == null and UiWindow.top() == UiWindow.find("inventory"))):
		_search.release_focus()
		_valuable.set_pressed_no_signal(false)
		_favorite.set_pressed_no_signal(false)
		_set_query("")
		get_viewport().set_input_as_handled()
	elif _search.has_focus() and event is InputEventAction:
		if event.is_action_pressed("ui_accept"):
			_search.release_focus()
		get_viewport().set_input_as_handled()

## 原生输入框先处理中文候选、组合键和文字。只截住它没吃掉的游戏按键。
func _shortcut_input(event: InputEvent) -> void:
	if _search.has_focus() and event is InputEventKey:
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if inventory == null:
		return
	if _kept_time > 0.0:
		_kept_time = maxf(0.0, _kept_time - delta)
		if _kept_time == 0.0:
			_write_hints()
	if _window.visible:
		_update_actions()
		# 原生输入法提交及粘贴可直接写入 LineEdit，不一定触发 text_changed。
		if _query != _search.text:
			_set_query(_search.text)
	_held_view.position = _mouse - Vector2(SLOT, SLOT) * 0.5
	if _window.visible and not Game.dev_mode:
		_refresh_doll()
	# 快捷栏上的冷却
	for i in Inventory.QUICK_SIZE:
		var s := inventory.quick[i]
		_quick_views[i].cooldown = inventory.cooldown_left(s.def.id) if s != null else 0.0
	if _tooltip.visible:
		# 地图、商店和背包的说明行都要等容器分配行宽。换行收敛后收回多余空间，再按视口缩放。
		if _tooltip.size.y > _tooltip.get_combined_minimum_size().y + 1.0:
			_tooltip.reset_size()
		_place_tooltip()

func _unhandled_input(event: InputEvent) -> void:
	if inventory == null or _panel_open() or _search.has_focus():
		return
	if confirm_open():
		# 丢弃确认框开着: Esc / I 关掉它, 别的键先不管。这一下不再往下传(排在这后面的是 Game: 没人要的 Esc 在它那儿是开系统菜单)
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("toggle_inventory"):
			cancel_confirm()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("toggle_inventory") or (event.is_action_pressed("ui_cancel") and _window.visible):
		# Esc 一次只关一个窗口: 关掉了物品栏就不再传给别的界面(技能窗口再按一次 Esc 才关)。
		# 增幅书正选着装备的时候 Esc 只是取消选(窗口留着; 任务 84)
		var was_open := _window.visible
		if event.is_action_pressed("ui_cancel") and _targeting != null:
			cancel_targeting()
			get_viewport().set_input_as_handled()
			return
		toggle_window()
		if event.is_action_pressed("ui_cancel") and was_open:
			get_viewport().set_input_as_handled()
	for i in Inventory.QUICK_SIZE:
		if event.is_action_pressed("quick_%d" % (i + 1)):
			player.use_consumable(Inventory.Ref.quick(i))

## 开 / 关物品栏窗口。关的时候手里的物品收回原来的格子、增幅书不选了(任务 84)
func toggle_window() -> void:
	_close_panels()
	_search.release_focus()
	if _window.visible:
		_hand = null
		_tooltip.visible = false
		cancel_confirm()
		cancel_targeting()
	_window.visible = not _window.visible
	_refresh()

func is_open() -> bool:
	return _window.visible

## 底部的快捷栏。增益图标要摆在它左端的上面(main.gd 把它交给 SkillUI.place_buffs_above)
func quick_bar() -> Control:
	return _quick_bar

## 丢弃确认框是否开着
func confirm_open() -> bool:
	return _confirm.visible

## 增幅书是不是正选着装备(任务 84); 是的话返回那本书在哪一格
func targeting() -> Inventory.Ref:
	return _targeting

## 增幅书不选了(任务 84): 窗口最下面两行提示换回来
func cancel_targeting() -> void:
	if _targeting == null:
		return
	_targeting = null
	_target_book = null
	_write_hints()

## 现在手里的物品的来源格, 没有返回 null
func hand() -> Inventory.Ref:
	return _hand

## 某个格子的控件(测试 / 截图用)
func slot_view(ref: Inventory.Ref) -> ItemSlot:
	return _slots.get(ref.key())

## 物品栏窗口右下角那一块金币的数(测试 / 截图用): 多少钱, 按当前语言的写法(I18n.num)
func gold_text() -> String:
	return _gold_tag.text()

## 鼠标(pos, 界面坐标)是不是在物品栏窗口、快捷栏、或者别的界面的面板上(extra_areas)
func _inside_ui(pos: Vector2) -> bool:
	if _window.get_global_rect().has_point(pos) or _quick_bar.get_global_rect().has_point(pos):
		return true
	for c in extra_areas:
		if is_instance_valid(c) and c.is_visible_in_tree() and c.get_global_rect().has_point(pos):
			return true
	return false

## 这一层铺满屏幕、压在别的界面(技能窗口 / 技能栏 / 人物属性窗口)上面, 所以点在那些面板上也是这里收到:
## 它们算"窗口里面"(和拖动松开那条路一样, 见 _on_slot_released), 不扔。增幅书选装备的时候(任务 84)这一层也接着鼠标: 点到外面 = 不选了
func _on_backdrop_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	if _hand == null:
		if _targeting != null:
			if not _inside_ui(mb.position) or mb.button_index != MOUSE_BUTTON_LEFT:
				cancel_targeting()   # 选装备的时候点到窗口外面 / 右键: 不选了(点到别的界面的面板上不管)
				_refresh()
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		if _inside_ui(mb.position):
			return   # 点在别的界面的面板上: 什么都不做
		_drop_held()   # 左键点到窗口外面: 扔到地上
	else:
		_hand = null   # 右键: 收回
	_refresh()

# ---------------------------------------------------------------- 格子上的操作
func _make_slot(ref: Inventory.Ref, caption := "", key_label := "") -> ItemSlot:
	var view := ItemSlot.new()
	view.wardrobe_slot = not Game.dev_mode and ref.container != Inventory.Ref.QUICK
	if not Game.dev_mode:
		view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	view.set_meta("ref", ref)
	view.caption = caption
	view.key_label = key_label
	view.clicked.connect(_on_slot_clicked)
	view.favorite_requested.connect(_toggle_favorite)
	view.insight_requested.connect(_open_insight)
	view.released.connect(_on_slot_released)
	view.hover_changed.connect(_on_slot_hover)
	_slots[ref.key()] = view
	return view

func _toggle_favorite(view: ItemSlot) -> void:
	if not is_open() or _panel_open() or _confirm.visible or _hand != null or _targeting != null:
		return
	var ref: Inventory.Ref = view.get_meta("ref")
	var piece := inventory.stack_at(ref)
	if piece == null or piece != view.stack or piece.def.type != ItemDef.Type.EQUIPMENT:
		return
	inventory.set_favorite(ref, not piece.favorite)

func _on_slot_clicked(view: ItemSlot, mouse_button: MouseButton, shift: bool) -> void:
	var ref: Inventory.Ref = view.get_meta("ref")
	if _panel_open() or _confirm.visible or not inventory.is_open(ref) or view.stack != inventory.stack_at(ref):
		return
	if _targeting != null:
		# 增幅书选装备(任务 84): 左键点到一件能打的装备 = 用在它身上; 点到别的格子 / 右键 = 不选了
		var book := _targeting
		cancel_targeting()
		if mouse_button == MOUSE_BUTTON_LEFT and view.targetable:
			player.use_amplify_book(book, ref)
		_refresh()
		return
	if shift and mouse_button == MOUSE_BUTTON_RIGHT and _hand == null and _window.visible and WhiteSockets.can_open(inventory.stack_at(ref)):
		hide_tooltip()
		_hovered = null
		_socket_panel.open(inventory, ref)
		_sync_pin()
		return
	if mouse_button == MOUSE_BUTTON_LEFT:
		if _hand != null:
			# 手里有东西: 点到哪就往哪放, 点回来源格是收回
			if ref.is_same(_hand):
				_hand = null
			else:
				_place(ref)
		elif shift:
			_quick_move(ref)
		elif view.stack != null:
			_hand = ref
			_hand_piece = view.stack
	else:
		if _hand != null:
			_hand = null
		else:
			_activate(ref)
	_refresh()

## 按下之后直接拖到别的格子上松开 = 放到那个格子上。松开永远是按下的那个格子报的(鼠标被它抓住),
## 所以要看鼠标下面现在是哪个格子; 还在原来的格子上松开不算, 那是"拿在手里等下一步再点"。
## 拖出了窗口和快捷栏(不在任何格子上)松开 = 扔到地上; 开着的商店窗口上松开 = 卖给商店(sell_target)
func _on_slot_released(_view: ItemSlot, mouse_button: MouseButton) -> void:
	if mouse_button != MOUSE_BUTTON_LEFT or _hand == null:
		return
	var target := _slot_at(_mouse)
	if _panel_open() or inventory.stack_at(_hand) != _hand_piece:
		_refresh()
		return
	if target != null:
		# 拖着物品翻页后，原来的控件可能已指向另一页上的同一格位置。
		var dst: Inventory.Ref = target.get_meta("ref")
		if not _hand.is_same(dst):
			_place(dst)
	elif not _inside_ui(_mouse):
		_drop_held()
	elif not _window.get_global_rect().has_point(_mouse) and sell_target.is_valid() and sell_target.call(_hand, _mouse):
		_hand = null   # 商店接手了(卖了, 或者 rare 的在等确认): 手里的东西放下
	_refresh()

## 把手里的物品放到 dst: 能放就放(空格 / 合并 / 互换), 放不下就还拿在手里
func _place(dst: Inventory.Ref) -> void:
	if inventory.transfer(_hand, dst):
		_hand = null

## 把手里的物品扔到地上(和 DNF 一样): 稀有及以上先弹确认框, 其余直接扔到脚前
func _drop_held() -> void:
	var ref := _hand
	_hand = null
	var stack := inventory.stack_at(ref)
	if stack == null or stack != _hand_piece:
		return
	if stack.favorite:
		_kept_time = 1.6
		_write_hints()
		return
	if ItemDB.rarity_rank(stack.def.rarity) >= ItemDB.RANK_RARE:
		_confirm_ref = ref
		_confirm_piece = stack
		_confirm_name.text = I18n.t(stack.def.display_name)
		_confirm_name.add_theme_color_override("font_color", ItemDB.rarity_color(stack.def.rarity))
		_confirm.visible = true   # 钉不钉跟着调用它的地方随后的 _refresh() 同步
	else:
		player.drop_from_inventory(ref)

## 确认框: 不扔了, 东西留在原来的格子里
func cancel_confirm() -> void:
	_confirm.visible = false
	_confirm_ref = null
	_confirm_piece = null
	_sync_pin()

## 这个界面要不要钉在最前面(UiWindow.pin): 手里拿着物品(铺满屏幕的背板要接"点到窗口外面", 得在所有窗口上面)、
## 或者丢弃确认框、白装镶嵌开着的时候要。都没有了就解开
func _sync_pin() -> void:
	UiWindow.pin(UiWindow.find("inventory"), _hand != null or _confirm.visible or _panel_open())

func _confirm_drop() -> void:
	var ref := _confirm_ref
	var expected := _confirm_piece
	cancel_confirm()
	if ref != null and inventory.stack_at(ref) == expected:
		player.drop_from_inventory(ref)
	_refresh()

## 右键: 物品栏 / 快捷栏里的装备穿上, 消耗品用一个; 装备槽里的脱下来。增幅书(任务 84)右键是开始选装备
func _activate(ref: Inventory.Ref) -> void:
	var stack := inventory.stack_at(ref)
	if stack == null:
		return
	match ref.container:
		Inventory.Ref.EQUIP:
			inventory.unequip(ref.slot)
		_:
			match stack.def.type:
				ItemDef.Type.EQUIPMENT:
					inventory.equip_from(ref)
				ItemDef.Type.CONSUMABLE:
					if stack.def.effect.has("amplify"):
						_target_book = stack
						_targeting = ref   # 增幅书: 先选一件装备(快捷栏上按数字键用不了它)
						_tooltip.visible = false
						_write_hints()
					else:
						player.use_consumable(ref)

## Shift + 左键: 装备 <-> 部位, 消耗品 <-> 快捷栏
func _quick_move(ref: Inventory.Ref) -> void:
	var stack := inventory.stack_at(ref)
	if stack == null:
		return
	match ref.container:
		Inventory.Ref.EQUIP:
			inventory.unequip(ref.slot)
		Inventory.Ref.QUICK:
			inventory.transfer(ref, inventory.room_in(ItemDB.tab_of(stack.def), stack.def))
		_:
			match stack.def.type:
				ItemDef.Type.EQUIPMENT:
					inventory.equip_from(ref)
				ItemDef.Type.CONSUMABLE:
					inventory.transfer(ref, _quick_slot_for(stack.def))

## 快捷栏里能再放进一个 def 的格子: 先找没堆满的同种物品, 再找空格。没有返回 null
func _quick_slot_for(def: ItemDef) -> Inventory.Ref:
	for i in Inventory.QUICK_SIZE:
		var s := inventory.quick[i]
		if s == null or (def.stacks_with(s.def) and s.count < def.stack_limit()):
			return Inventory.Ref.quick(i)
	return null

## 鼠标下面(pos, 界面坐标)的那个格子, 没有返回 null。检索尾页的空白不指向真实物品
func _slot_at(pos: Vector2) -> ItemSlot:
	for view: ItemSlot in _slots.values():
		if view.is_visible_in_tree() and view.get_global_rect().has_point(pos):
			return view
	return null

# ---------------------------------------------------------------- 刷新
## 物品栏变了 / 手里的东西变了: 每个格子重画, 纸娃娃下面的能力重写
func _refresh() -> void:
	_socket_panel.sync()
	if inventory == null:
		return
	if _chest.visible:
		_chest.sync()
	if _filter.visible:
		_filter.sync()
	if _insight.visible:
		_insight.sync()
	if _organize.visible:
		_organize.sync()
	if _wishes.visible:
		_wishes.sync()
	if _hand == null or inventory.stack_at(_hand) != _hand_piece:
		_hand = null
		_hand_piece = null
	if _targeting != null and inventory.stack_at(_targeting) != _target_book:
		cancel_targeting()
	if _confirm_ref != null and (inventory.stack_at(_confirm_ref) != _confirm_piece or _confirm_piece.favorite):
		cancel_confirm()
	_update_actions()
	_map_page()
	# 手里拿着物品时铺满屏幕的那一层才接鼠标(扔手里的物品); 没拿着就不挡下面的界面。增幅书选装备的时候也要接(点到外面 = 不选了)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP if (_hand != null or _targeting != null) else Control.MOUSE_FILTER_IGNORE
	_sync_pin()
	var book: ItemStack = inventory.stack_at(_targeting) if _targeting != null else null
	for key in _slots:
		var view: ItemSlot = _slots[key]
		var ref: Inventory.Ref = view.get_meta("ref")
		view.stack = inventory.stack_at(ref)
		view.tracked = false
		if ref.container == Inventory.Ref.BAG and view.stack != null:
			var mark := player.loot_filter.mark(view.stack,player.class_id)
			view.tracked = mark.wish != ""
			view.reason = mark.reason
		else:
			view.reason = ""
		view.held = _hand != null and _hand.key() == key
		# 增幅书选装备(任务 84): 能打的格子描红框
		view.targetable = book != null and view.stack != null and view.stack.def.type == ItemDef.Type.EQUIPMENT and GearDB.can_amplify(view.stack.def) \
			and view.stack.amplify != str(book.def.effect.get("amplify", "")) \
			and (ref.container == Inventory.Ref.EQUIP or ref.tab == ItemDB.TYPE_IDS[ItemDef.Type.EQUIPMENT])
		if view.stack != null:
			view.cooldown_total = view.stack.def.cooldown
	var held := inventory.stack_at(_hand) if _hand != null else null
	_held_view.stack = held
	_held_view.visible = held != null
	_held_view.position = _mouse - Vector2(SLOT, SLOT) * 0.5
	_refresh_doll()
	_gold_tag.amount = inventory.gold
	if _tooltip.visible and _hovered != null:
		_show_tooltip(_hovered)
	elif _tooltip.visible and _external != null:
		show_item_tooltip(_external, _external_hint, _external_price, _external_stack, _external_extra, _external_compare, _external_layer)

## 快速查看的五项能力跟随增益和状态变化。美术只在切换职业时重新选图。
func _refresh_doll() -> void:
	_stat_labels["atk"].text = str(player.attack_power)
	_stat_labels["def"].text = str(player.defense)
	_stat_labels["hp"].text = str(player.max_hp)
	_stat_labels["move_speed"].text = ItemDB.format_stat("move_speed", float(player.stat_bonuses.get("move_speed", 0.0)) + player.speed_bonus("move_speed"))
	_stat_labels["attack_speed"].text = ItemDB.format_stat("attack_speed", float(player.stat_bonuses.get("attack_speed", 0.0)) + player.speed_bonus("attack_speed"))
	if Game.dev_mode:
		_doll_preview.texture = player.anim.preview_texture()
	elif _preview_class != player.class_id:
		_preview_class = player.class_id
		var art := RealmArt.crop(RealmArt.find("actors", _preview_class))
		_doll_preview.texture = art if art != null else player.anim.preview_texture()

## 换了语言(I18n 换了语言之后会在场景树里找有这个方法的节点): 重写窗口标题、分页和按钮、操作提示、确认框里的字,
## 再刷新一遍(格子里的部位名和提示框是重画 / 重写的时候翻译的)
func retranslate() -> void:
	if _title == null:
		return
	_title.text = I18n.t("EQUIPMENT")
	if _bag_heading != null:
		_bag_heading.text = I18n.t("Inventory")
		_attributes.text = _attribute_key()
	for key in _stat_names:
		_stat_names[key].text = ItemDB.stat_name(key)
	var tabs := ItemDB.tabs()
	for i in mini(_tab_buttons.size(), tabs.size()):
		_tab_buttons[i].text = I18n.t(tabs[i]["name"])
	_sort.text = I18n.t("Sort")
	_browser_text()
	_write_hints()
	_confirm_title.text = I18n.t("Drop this item?")
	_confirm_hint.text = _confirm_hint_text()
	_confirm_yes.text = I18n.t("Drop")
	_confirm_cancel.text = I18n.t("Cancel")
	# 提示框里属性的名字那一块是按道具拼过一回就留着的(_tt_def): 换了语言要清掉, 鼠标还停在这一格上的时候下一次填提示框重拼成新的语言
	_tt_def = null
	if _confirm.visible and _confirm_ref != null and inventory != null:
		var stack := inventory.stack_at(_confirm_ref)
		_confirm_name.text = I18n.t(stack.def.display_name) if stack != null else ""
	# 快捷栏格子上的键帽从输入映射读: 玩家改了按键(也走这里重写)跟着换
	for i in Inventory.QUICK_SIZE:
		_quick_views[i].key_label = SkillDB.action_key("quick_%d" % (i + 1))
		_quick_views[i].queue_redraw()
	_refresh()

func _select_tab(i: int) -> void:
	if i == _tab or (_tab >= 0 and _panel_open()):
		return
	_tab = i
	_tab_buttons[i].set_pressed_no_signal(true)
	_favorite.disabled = ItemDB.tabs()[i].id != ItemDB.TYPE_IDS[ItemDef.Type.EQUIPMENT]
	_valuable.disabled = _favorite.disabled
	if _favorite.disabled:
		_favorite.set_pressed_no_signal(false)
		_valuable.set_pressed_no_signal(false)
	_go_page(0)

func _filtering() -> bool:
	return _favorite.button_pressed or _valuable.button_pressed or not _search.text.strip_edges().is_empty()

func _set_query(value: String) -> void:
	_query = value
	if _search.text != value:
		_search.text = value
	_go_page(0)

func _go_page(index: int) -> void:
	if _panel_open():
		return
	_page = maxi(0, index)
	_hovered = null
	_tooltip.visible = false
	_refresh()

func _map_page() -> void:
	var tab: String = ItemDB.tabs()[_tab].id
	var filtered := _filtering()
	_matches.clear()
	if filtered:
		_matches = _index.find(inventory, tab, _search.text, player.class_id, _valuable.button_pressed, player.loot_filter, _favorite.button_pressed)
	var count := _matches.size() if filtered else inventory.cell_count(tab)
	_pages = maxi(1, ceili(float(count) / Inventory.PAGE_SIZE))
	_page = mini(_page, _pages - 1)
	# 先删除旧下标，再登记新下标。筛选后两组位置常有重叠。
	for view in _views:
		_slots.erase((view.get_meta("ref") as Inventory.Ref).key())
	var free := 0
	for i in _views.size():
		var view := _views[i]
		var pos := _page * Inventory.PAGE_SIZE + i
		var real := -1 if pos >= count else (_matches[pos] if filtered else pos)
		var ref := Inventory.Ref.bag(tab, real)
		view.set_meta("ref", ref)
		if real >= 0:
			_slots[ref.key()] = view
			if inventory.stack_at(ref) == null:
				free += 1
		else:
			# 检索结果后没有实际下标的空格只用于保持网格形状。
			view.stack = null
			view.held = false
			view.targetable = false
			view.reason = ""
	_first.disabled = _page == 0
	_prev.disabled = _first.disabled
	_next.disabled = _page + 1 >= _pages
	_last.disabled = _next.disabled
	_page_label.text = "%d / %d" % [_page + 1, _pages]
	_page_label.tooltip_text = _page_label.text
	if _space != null:
		_space.text = I18n.f("Free on page  %d", [free])
		if filtered:
			_space.text = I18n.f("Matches  %d", [count]) if count > 0 else I18n.t("No matches")

func _on_sort() -> void:
	if _hand != null or _targeting != null or _panel_open():
		return
	_page = 0
	inventory.sort_tab(ItemDB.tabs()[_tab]["id"])
	_refresh()

## 窗口最下面两行操作提示(已翻译): 平时是"右键: 穿上 / 使用""Shift + 左键: 快速移动"; 增幅书选装备的时候(任务 84)换成怎么选 / 怎么取消。
## 换过去之后窗口不要跟着变窄(最下面这一行撑着窗口的宽, 一变格子就横着跳): 选装备的两行各至少占平时那一行的地方(按这一刻的字体量平时那两行, 见 _default_hint_width)
func _write_hints() -> void:
	if _targeting != null and inventory != null and inventory.stack_at(_targeting) != null:
		var kind := str(inventory.stack_at(_targeting).def.effect.get("amplify", ""))
		_hints[0].text = I18n.f("Click gear: %s", [ItemDB.stat_name(kind)]) if ItemDB.AMPLIFY_KINDS.has(kind) else I18n.t("Right-click: equip / use")
		_hints[1].text = I18n.t("Esc / right-click: cancel")
		for i in 2:
			_hints[i].custom_minimum_size.x = _default_hint_width(i)
	else:
		for i in 2:
			_hints[i].custom_minimum_size.x = 0.0
		_hints[0].text = I18n.t("Right-click: equip / use")
		_hints[1].text = I18n.t("Locked gear kept") if _kept_time > 0.0 else I18n.t("Shift + click: quick move")

## 平时那两行操作提示的第 i 行用现在的字体写出来多宽
func _default_hint_width(i: int) -> float:
	var text := I18n.t("Right-click: equip / use") if i == 0 else I18n.t("Shift + click: quick move")
	return _hints[i].get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _hints[i].get_theme_font_size("font_size")).x

# ---------------------------------------------------------------- 提示框
func _on_slot_hover(view: ItemSlot, over: bool) -> void:
	if _panel_open() or _confirm.visible:
		return
	if over:
		_show_tooltip(view)
	elif _hovered == view:
		_tooltip.visible = false
		_hovered = null

## 鼠标停在 view 上: 显示这一格的说明。空的装备格显示部位名，其他空格不显示。
func _show_tooltip(view: ItemSlot) -> void:
	_hovered = view
	_tt_layer.layer = 10
	_external = null
	var ref: Inventory.Ref = view.get_meta("ref")
	var stack := view.stack
	if stack == null and ref.container != Inventory.Ref.EQUIP:
		_tooltip.visible = false
		return
	var def := stack.def if stack != null else null
	_fill_tooltip(def, ref.slot if def == null else "", _hint_for(ref, def) if def != null else "", _sell_text(def), stack)

## 给别的界面用(商店的货单): 鼠标停在一件不在物品栏格子里的东西上, 显示它的说明。
## hint = 最下面一行操作提示, price = 价钱那一行(都是拼好、翻译过的字)。
## stack = 它是哪一格(装备带着自己的强化等级 / 耐久; 商店的货、刚做出来的不传 = 新的、满耐久),
## extra = 说明下面多出来的几行(强化页的成功率、失败的后果)。鼠标离开了调 hide_item_tooltip
func show_item_tooltip(def: ItemDef, hint: String, price: String, stack: ItemStack = null, extra: PackedStringArray = PackedStringArray(), compare := false, above_layer := 0) -> void:
	_external_layer = above_layer
	_tt_layer.layer = maxi(10, above_layer + 1)
	_external_compare = compare
	_hovered = null
	_external = def
	_external_hint = hint
	_external_price = price
	_external_stack = stack
	_external_extra = extra
	_fill_tooltip(def, "", hint, price, stack, extra)

## 鼠标离开了借提示框的那一行: 提示框收起来(格子上的提示框归格子自己管, 这里不碰)
func hide_item_tooltip() -> void:
	if _external != null:
		_tt_layer.layer = 10
		_external = null
		_tooltip.visible = false

## 提示框的内容。def == null 时是一个空的装备格: slot 是部位, 显示部位名; hint / price 是最下面两行;
## stack = 这一格(名字前面带强化等级、耐久是它的; 不传 = 新的), extra = 说明下面的几行额外的话(见 show_item_tooltip)
func _fill_tooltip(def: ItemDef, slot: String, hint: String, price: String, stack: ItemStack = null, extra: PackedStringArray = PackedStringArray()) -> void:
	var tint := ItemDB.rarity_color(def.rarity) if def != null else Color(0.62, 0.66, 0.76)
	if Game.dev_mode:
		_tooltip.add_theme_stylebox_override("panel", UiKit.panel_style(Color(tint, 0.8)))
	var quality := stack.quality if stack != null else 0
	if def == null:
		_tt_name.text = I18n.t(ItemDB.slot_name(slot))
		_tt_kind.text = I18n.t("Nothing equipped")
	else:
		# 强化过的名字前面带着等级(和 DNF 一样: +3 Iron Sword)
		_tt_name.text = I18n.t(def.display_name)
		if stack != null:
			var title := stack.prefix() + GearDB.rolled_name(stack)
			if UiKit.font().get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x > 370.0:
				title = stack.prefix() + I18n.t(def.display_name)
			_tt_name.text = title
		_tt_kind.text = "%s · %s" % [I18n.t(ItemDB.rarity_name(def.rarity)), _kind_of(def)]
		if quality > 0:
			_tt_kind.text += " · " + I18n.f("Base quality %d%%", [quality])
	_tt_mark.text = ""
	if stack != null and _hovered != null:
		if stack.count > 1:
			# I18n.num 接受 float，不能精确表示很大的 64 位整数。
			_tt_mark.text = I18n.f("Quantity  %s", [str(stack.count)])
		elif not _hovered.reason.is_empty():
			_tt_mark.text = _hovered.reason if _hovered.tracked else I18n.f("Marked  ·  %s", [_hovered.reason])
	_tt_mark.add_theme_color_override("font_color",LootFilter.TRACK_COLOR if _hovered != null and _hovered.tracked else WardrobeTrim.LIGHT)
	_tt_mark.visible = not _tt_mark.text.is_empty()
	_tt_favorite.visible = stack != null and _hovered != null and stack.def.type == ItemDef.Type.EQUIPMENT
	_tt_insight.visible = _tt_favorite.visible and (_hovered.get_meta("ref") as Inventory.Ref).container == Inventory.Ref.BAG
	if _tt_insight.visible:
		_tt_insight.text = I18n.t("Alt + right-click to compare full loadouts")
	if _tt_favorite.visible:
		_tt_favorite.text = I18n.t("Favorite locked  ·  Ctrl + right-click to unlock") if stack.favorite else I18n.t("Ctrl + right-click to favorite and lock")
	_tt_name.add_theme_color_override("font_color", tint)
	_tt_stats.visible = def != null and (not def.stats.is_empty() or not def.shields.is_empty() or not def.attack_elements.is_empty())
	if _tt_stats.visible and (_tt_def != def or _tt_quality != quality):
		_tt_def = def
		_tt_quality = quality
		_fill_stats(def, stack)
	# 随机词条(任务 85): 这一件带的每条一行, 自己的颜色; 锁着的(变换的时候不换)后面写一声。只有带词条的装备才有这一块
	for child in _tt_affix.get_children():
		_tt_affix.remove_child(child)
		child.queue_free()
	_tt_affix.visible = stack != null and (not stack.affixes.is_empty() or not stack.sockets.is_empty() or stack.epic_roll > 0)
	if def != null and HeartDB.materials().has(def.id):
		_tt_affix.visible = true
		var bonus := WhiteSockets.describe(HeartDB.materials()[def.id])
		UiKit.label(I18n.f("Rare sockets  ·  %s",[bonus]),UiKit.AFFIX,14,_tt_affix)
		UiKit.label(I18n.t("Boss sources"),UiKit.KEY,13,_tt_affix)
		UiKit.label(HeartDB.legend(),UiKit.HINT,12,_tt_affix)
		for line: String in HeartDB.routes(def.id):
			var source := UiKit.label(line,UiKit.TEXT,12,_tt_affix)
			source.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			source.custom_minimum_size.x = 270
	elif _tt_affix.visible:
		if stack.legacy_roll:
			UiKit.label(I18n.t("Legacy affixes  ·  Reforging disabled"), UiKit.HINT, 13, _tt_affix)
		if stack.epic_roll > 0:
			var title := I18n.f("Exclusive · %s  [%s]", [EpicMarks.title(def), EpicMarks.range_text(def)])
			var epic_tint := UiKit.KEY if stack.epic_roll == EpicMarks.bounds(def).y else ItemDB.rarity_color(def.rarity)
			UiKit.label(title, epic_tint, 14, _tt_affix)
			var detail := UiKit.label(EpicMarks.describe(def, stack.epic_roll), UiKit.TEXT, 13, _tt_affix)
			detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			detail.custom_minimum_size.x = 265
		var socket_lines := WhiteSockets.lines(stack)
		for i in socket_lines.size():
			UiKit.label(socket_lines[i], UiKit.KEY if i == 0 else UiKit.AFFIX, 13, _tt_affix)
		if WhiteSockets.can_open(stack) and not BaseTraits.rule(def).is_empty():
			var state := BaseTraits.status(inventory,stack,stack.sockets)
			var heading := I18n.f("Gear trait  ·  %s",[BaseTraits.title(def)]) + "  ·  " + state
			var trait_label := UiKit.label(heading, UiKit.KEY, 13, _tt_affix)
			var bonus := UiKit.label(BaseTraits.describe(stack), UiKit.TEXT, 13, _tt_affix)
			for line: Label in [trait_label,bonus]:
				line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				line.custom_minimum_size.x = 265
		var word := RuneWords.on_piece(stack)
		if not word.is_empty():
			var heading := I18n.t("Runeword  ·  Duplicates do not stack")
			UiKit.label(heading, UiKit.KEY, 13, _tt_affix)
			var effect := UiKit.label(RuneWords.description(word), UiKit.TEXT, 13, _tt_affix)
			effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			effect.custom_minimum_size.x = 265
		var font_size := 13 if GearDB.variable(def) else 14
		for line in stack.affixes:
			var text := GearDB.affix_caption(line, def, player.class_id if player != null else "", stack.legacy_roll)
			var perfect := not stack.legacy_roll and GearDB.affix_perfect(line, def)
			if bool(line.get("locked", false)):
				text += "  ·  " + I18n.t("locked")
			var tint_line := UiKit.AFFIX
			var key := str(GearDB.affix_entry(line.id).get("stat", ""))
			if key in SurgeRules.KEYS:
				tint_line = SurgeText.TINT
			elif key in PactAffixes.KEYS:
				tint_line = PactText.TINT
			elif ArtAffixes.special(key):
				tint_line = Color("d6b2ff")
			UiKit.label(text, UiKit.KEY if perfect else tint_line, font_size, _tt_affix)
	# 强化的加成 / 耐久 / 套装: 装备才有。增幅的装备(打了红字, 任务 84)写 Amplify: 强化的加成 + 红字(这一行是红的, 同 DNF 的红字装备); 刚打了红字还没增幅的只写红字是哪一种
	var bonus: Dictionary = stack.enhance_stats() if stack != null else {}
	var red: Dictionary = stack.amplify_stats() if stack != null else {}
	if stack != null and stack.amplified():
		_tt_enhance.add_theme_color_override("font_color", ItemSlot.RED_LETTER)
		if stack.plus > 0:
			_tt_enhance.text = I18n.f("Amplify +%d: %s", [stack.plus, _stats_text(_merged(bonus, red))])
			_tt_enhance.visible = true
		else:
			_tt_enhance.text = I18n.f("Red letter: %s", [ItemDB.stat_name(stack.amplify)])
			_tt_enhance.visible = true
	else:
		_tt_enhance.add_theme_color_override("font_color", UiKit.KEY)
		_tt_enhance.text = I18n.f("Reinforce +%d: %s", [stack.plus, _stats_text(bonus)]) if not bonus.is_empty() else ""
		_tt_enhance.visible = not bonus.is_empty()
	_tt_durability.visible = def != null and def.durability > 0
	if _tt_durability.visible:
		if stack != null and stack.is_broken():
			_tt_durability.text = I18n.f("Durability  0/%d  ·  worn out, its stats are off", [def.durability])
			_tt_durability.add_theme_color_override("font_color", UiKit.BAD)
		else:
			_tt_durability.text = I18n.f("Durability  %d/%d", [stack.durability_shown() if stack != null else def.durability, def.durability])
			_tt_durability.add_theme_color_override("font_color", UiKit.HINT)
	_fill_set(def)
	_tt_effect.visible = def != null and not def.effect.is_empty()
	if _tt_effect.visible:
		_tt_effect.text = I18n.f("Use: %s", [ItemDB.describe_effect(def.effect)])
	_tt_cooldown.visible = def != null and def.cooldown > 0.0
	if _tt_cooldown.visible:
		var left := inventory.cooldown_left(def.id)
		_tt_cooldown.text = I18n.f("Cooldown  %d s left", [ceili(left)]) if left > 0.0 else I18n.f("Cooldown  %d s", [roundi(def.cooldown)])
	# 穿戴等级: 装备等级比人物高的时候穿不上, 写成红字
	_tt_req.visible = _too_high(def)
	if _tt_req.visible:
		_tt_req.text = I18n.f("Requires character Lv.%d  (you are Lv.%d)", [def.level, player.level])
	_tt_desc.text = I18n.t(def.desc) if def != null else ""
	_tt_desc.visible = def != null and def.desc != ""
	var tone := UiKit.HINT
	if stack != null and stack.is_imprinted() and ImprintDB.is_trophy(stack):
		var effect := ImprintDB.effect_id(stack)
		var trigger := ImprintDB.trigger_id(stack)
		_tt_desc.text = I18n.f("Imprinted · %s", [I18n.t(ItemDB.item(effect).display_name)]) + "\n" + ImprintDB.describe(effect, trigger)
		tone = UiKit.KEY
	if def != null and not def.technique.is_empty():
		var fits := player != null and JobDB.owns(player.class_id, def.attune)
		_tt_kind.text += " · " + I18n.t(JobDB.def(def.attune).display_name)
		var live: bool = fits and stack != null and not stack.is_broken() and inventory.equipped.get(def.slot) == stack
		var label := I18n.t("Active technique") if live else I18n.t("On equip")
		if not fits:
			label = I18n.t("Other class · stats only")
		_tt_desc.text = label + " · " + _tt_desc.text
		var moves := GearMoveDB.moves(def.id)
		for rule: Dictionary in moves:
			_tt_desc.text += "\n" + I18n.t(SkillDB.skill(rule.skill).display_name) + " · " + I18n.t(rule.desc)
		if not moves.is_empty():
			_tt_desc.text += "\n" + I18n.t(GearArts.ALTER_HINT)
		if not HuntDB.finisher(def.id).is_empty():
			_tt_desc.text += "\n" + I18n.t(GearArts.STONE_HINT)
		tone = UiKit.GOOD if live else (UiKit.KEY if fits else UiKit.HINT)
	_tt_desc.add_theme_color_override("font_color", tone)
	for child in _tt_extra.get_children():
		_tt_extra.remove_child(child)
		child.queue_free()
	var source := BossTrophyDB.source(def.id) if def != null and def.type == ItemDef.Type.EQUIPMENT else ""
	var dungeon := WorldDB.dungeon(source) if not source.is_empty() else null
	_tt_extra.visible = def != null and (dungeon != null or not extra.is_empty())
	if dungeon != null:
		UiKit.label(I18n.f("Boss exclusive · %s", [I18n.t(dungeon.display_name)]), WardrobeTrim.LIGHT, 13, _tt_extra)
	if inventory != null and def != null and def.type == ItemDef.Type.EQUIPMENT:
		var candidate := stack if stack != null else ItemStack.new(def)
		_show_gear_link(candidate)
		var reaction := GearAilmentDB.describe(GearAilmentDB.power_id(inventory,candidate))
		if not reaction.is_empty():
			var note := UiKit.label(reaction,CounterTrim.SAGE,12,_tt_extra)
			note.name = "ReactionHint"
			note.custom_minimum_size.x = 314
			note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_tt_extra.show()
	# 特殊行统一换行，避免复合散件把装备比较挤出窗口。
	for group: Array in [[SurgeText.notes(stack),SurgeText.TINT], [PactText.notes(stack,player),PactText.TINT], [ArtText.notes(stack,player),Color("d6b2ff")]]:
		for line: String in group[0]:
			var info := UiKit.label(line,group[1],12,_tt_extra)
			info.custom_minimum_size.x = 314
			info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_tt_extra.show()
	for line in extra:
		UiKit.label(line, UiKit.TEXT, 13, _tt_extra)
	if _comparison != null:
		_compare_icon.texture = RealmArt.item_icon(def) if def != null else null
		_compare_icon.visible = _compare_icon.texture != null
		_compare_gear(stack)
		var style := StyleBoxFlat.new()
		style.bg_color = Color("191622", 0.985)
		style.border_color = tint
		style.set_border_width_all(1)
		style.border_width_top = 3
		style.set_corner_radius_all(7)
		style.corner_detail = 1
		style.set_content_margin_all(13)
		style.shadow_size = 6
		style.shadow_color = Color("100b13", 0.6)
		_tooltip.add_theme_stylebox_override("panel", style)
	_tt_hint.text = hint
	_tt_price.text = price
	if not Game.dev_mode:
		_tt_hint.visible = hint != ""
		_tt_price.visible = price != ""
	_tooltip.visible = true
	_tooltip.reset_size()
	_place_tooltip()

## 只列一条可实际搭配的接招，其他组合在刻印台逐条查看。普通装备没有搭配时不增加说明行。
func _show_gear_link(stack: ItemStack) -> void:
	var pairs := GearLinkDB.pairs(inventory,stack)
	var hint := ""
	if pairs.is_empty():
		if not ImprintDB.is_trophy(stack):
			return
		hint = GearLinkDB.suggest(stack)
	else:
		var pair := pairs[0]
		var state := I18n.t("Linked") if inventory.equipped.get(stack.def.slot) == stack else I18n.t("On equip")
		var order := ImprintPanel.link_order(pair,stack.def.id)
		if pairs.size() > 1:
			order += "  +%d" % (pairs.size()-1)
		var heading := UiKit.label(state + " · " + order, CounterTrim.SAGE, 13, _tt_extra)
		heading.name = "LinkTitle"
		hint = GearLinkDB.hint(pair.kind) + "\n" + I18n.f("Bonus hit → switch skills on that foe within %ds · %ds shared CD", [GearLinkDB.window(),GearLinkDB.cooldown()])
	if not hint.is_empty():
		var detail := UiKit.label(hint, WardrobeTrim.MUTED, 12, _tt_extra)
		detail.name = "LinkHint"
		_tt_extra.show()

## 只比较当前背包里的候选装备。商店借用提示框、查看已穿戴或未开放的格子都不延用上一次的结果。
func _compare_gear(stack: ItemStack) -> void:
	_comparison.hide()
	if stack == null or stack.def.type != ItemDef.Type.EQUIPMENT:
		return
	if _external != null:
		if not _external_compare:
			return
	else:
		if not is_instance_valid(_hovered):
			return
		var ref: Inventory.Ref = _hovered.get_meta("ref")
		if ref.container != Inventory.Ref.BAG:
			return
	for child in _compare_rows.get_children():
		_compare_rows.remove_child(child)
		child.queue_free()
	var before: ItemStack = inventory.equipped.get(stack.def.slot)
	_compare_title.text = I18n.t("Equipment bonuses")
	if before != null:
		_compare_title.text = I18n.f("Change from %s", [before.prefix() + I18n.t(before.def.display_name)])
	var diff := inventory.equip_delta(stack)
	# 两把满词条装备互换时差值可能超过十项，每行放两组，避免整个提示框被迫缩小。
	_compare_rows.columns = 4 if diff.size() > 4 else 2
	if diff.is_empty():
		UiKit.label(I18n.t("Unchanged"), WardrobeTrim.MUTED, 13, _compare_rows)
	for key in diff:
		var change: float = diff[key]
		var name_label := UiKit.label(ArtText.label(key, player.class_id if player != null else ""), WardrobeTrim.TEXT, 13, _compare_rows)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var shown := ItemDB.format_stat(key, change)
		if key == "pact_split":
			shown = PactText.split_change(int(inventory.stat_totals().get(key,0)), int(change))
		var value := UiKit.label(shown, UiKit.GOOD if change > 0 else UiKit.BAD, 14, _compare_rows)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# 比较套装战技时替换同一部位，只显示真正会变更的两条规则。
	if player != null and (not stack.def.technique.is_empty() or (before != null and not before.def.technique.is_empty())):
		var counts := inventory.set_counts()
		var lost := before.def.set_id if before != null and not before.is_broken() else ""
		var next := stack.def.set_id if not stack.is_broken() else ""
		if lost != next:
			_set_change(lost, counts, false)
			_set_change(next, counts, true)
	_comparison.show()

func _set_change(id: String, counts: Dictionary, adding: bool) -> void:
	if id.is_empty():
		return
	var group := ItemDB.item_set(id)
	if group == null or group.technique.is_empty() or group.items.is_empty() or not JobDB.owns(player.class_id, group.items[0].attune):
		return
	if int(counts.get(id, 0)) + int(adding) != group.items.size():
		return
	var color := UiKit.GOOD if adding else UiKit.BAD
	UiKit.label(I18n.t("Activates") if adding else I18n.t("Disables"), color, 13, _compare_rows)
	var title := UiKit.label(I18n.t(group.display_name), color, 13, _compare_rows)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

## 两组属性并在一起(键相同的加起来)
static func _merged(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate()
	for key in b:
		out[key] = float(out.get(key, 0.0)) + float(b[key])
	return out

## 一组属性加成写成一行: "Physical Attack +9 · Magic Attack +9"(键的顺序同 ItemDB.STAT_INFO)
func _stats_text(stats: Dictionary) -> String:
	var parts: PackedStringArray = []
	for key in ItemDB.STAT_INFO:
		if stats.has(key):
			parts.append("%s %s" % [ItemDB.stat_name(key), ItemDB.format_stat(key, float(stats[key]))])
	return " · ".join(parts)

## 提示框里套装的那一块: 这一件属于哪个套装、每一档的效果(身上穿够了件数的是绿字)、套装都有哪几件(穿在身上的金字)。
## 磨损了的部件不算件数(和 DNF 的破武器一样), 所以穿着但磨损了的那件也是灰字
func _fill_set(def: ItemDef) -> void:
	for child in _tt_set.get_children():
		_tt_set.remove_child(child)
		child.queue_free()
	_tt_set.visible = def != null and def.set_id != ""
	if not _tt_set.visible:
		return
	var set := ItemDB.item_set(def.set_id)
	if set == null:
		_tt_set.visible = false
		return
	var worn: Array[String] = []
	if inventory != null:
		for s: ItemStack in inventory.equipped.values():
			if s.def.set_id == def.set_id and not s.is_broken():
				worn.append(s.def.id)
	UiKit.label(I18n.f("Set  ·  %s  (%d/%d)", [I18n.t(set.display_name), worn.size(), set.items.size()]), UiKit.KEY, 14, _tt_set)
	for b in set.bonuses:
		var pieces := int(b["pieces"])
		var line := I18n.n("%d piece: %s", "%d pieces: %s", pieces, [pieces, _stats_text(b["stats"])])
		UiKit.label(line, UiKit.GOOD if worn.size() >= pieces else UiKit.HINT, 13, _tt_set)
	if not set.desc.is_empty():
		var active := player != null and JobDB.owns(player.class_id, def.attune) and worn.size() == set.items.size()
		var line := I18n.t("Set technique") + " · " + I18n.t(set.desc)
		var effect := UiKit.label(line, UiKit.GOOD if active else UiKit.HINT, 13, _tt_set)
		effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		effect.custom_minimum_size.x = 250
	for item in set.items:
		var text := I18n.t(item.display_name)
		if (not set.technique.is_empty() or HuntDB.price(item.id) > 0) and not worn.has(item.id):
			text += _source_text(item)
		UiKit.label(text, UiKit.KEY if worn.has(item.id) else UiKit.HINT, 12, _tt_set)

## 套装缺件优先列出必掉关卡，沿用世界地图的职业掉落表。无需玩家另查攻略。
static func _source_text(item: ItemDef) -> String:
	for area: GameData.AreaDef in WorldDB.areas():
		for room: GameData.DungeonDef in area.dungeons:
			var ids := DropDB.trophies(room.boss, item.attune)
			if (ids.size() == 1 and ids[0] == item.id) or HuntDB.target(room.id, item.attune) == item.id:
				return " · " + I18n.t(room.display_name)
	return ""

## 提示框里价钱那一行(物品栏里的东西): 卖给商店能得多少(见 ShopDB.sell_price); 商店不收的写明
func _sell_text(def: ItemDef) -> String:
	if def == null:
		return ""
	if ShopDB.sell_price(def) <= 0:
		return I18n.t("Not bought by shops")
	return I18n.f("Sell price  %s G", [I18n.num(ShopDB.sell_price(def))])

## 提示框里名字下面的一行里, 道具是哪一类: 装备写等级和部位(和 DNF 一样带"装备等级"), 其它写类型
func _kind_of(def: ItemDef) -> String:
	if def.type == ItemDef.Type.EQUIPMENT:
		return "Lv.%d · %s" % [def.level, I18n.t(ItemDB.slot_name(def.slot))]
	return ItemDB.type_name(def)

## 这件装备人物现在穿不穿得上: 装备等级比人物等级高的穿不上(见 Inventory.transfer); 不是装备 / 穿得上是 false
func _too_high(def: ItemDef) -> bool:
	return def != null and def.type == ItemDef.Type.EQUIPMENT and player.level < def.level

## 这一格怎么操作: 装备槽里的脱下来, 物品栏里的装备穿上(等级不够的写明要几级), 消耗品使用(快捷栏的按数字键);
## 任何东西拖出窗口 = 扔到地上
func _hint_for(ref: Inventory.Ref, def: ItemDef) -> String:
	if def == null:
		return ""
	if def.effect.has("expand"):
		return I18n.t("Your bag expands automatically.")
	var use := ""
	if ref.container == Inventory.Ref.EQUIP:
		use = I18n.t("Right-click to take off")
	else:
		match def.type:
			ItemDef.Type.EQUIPMENT:
				use = I18n.t("Too high a level to equip yet") if _too_high(def) else I18n.t("Right-click to equip")
			ItemDef.Type.CONSUMABLE:
				if def.effect.has("amplify"):
					use = I18n.t("Right-click it then click a piece of gear")   # 增幅书(任务 84): 要先选一件装备, 快捷栏上用不了
				else:
					var view: ItemSlot = _slots[ref.key()]
					if view.key_label != "":
						use = I18n.f("Press %s to use", [view.key_label])
					else:
						use = I18n.t("Right-click to use")
	var piece := inventory.stack_at(ref)
	if WhiteSockets.can_open(piece):
		return I18n.f("%s  ·  Shift + right-click to socket", [use])
	if piece != null and piece.favorite:
		return use
	return I18n.f("%s  ·  drag out of the window to drop", [use])

func _fill_stats(def: ItemDef, stack: ItemStack) -> void:
	var stats := stack.base_stats() if stack != null else def.stats
	for child in _tt_stats.get_children():
		_tt_stats.remove_child(child)
		child.queue_free()
	for key in ItemDB.STAT_INFO:
		if not stats.has(key):
			continue
		var value: float = stats[key]
		var text := ItemDB.format_stat(key, value)
		var color := UiKit.GOOD if value >= 0.0 else UiKit.BAD
		if stack != null and stack.quality > 0:
			var bounds := ItemStack.base_range(def, key)
			if bounds.x < bounds.y:
				text += "  [%s–%s]" % [I18n.num(bounds.x), I18n.num(bounds.y)]
				if value == bounds.y:
					color = UiKit.KEY
		UiKit.label(ItemDB.stat_name(key), UiKit.TEXT, 14, _tt_stats)
		UiKit.label(text, color, 14, _tt_stats)
	# 这一件带的护盾(任务 81): 一种一行, 同技能提示框的那一行——它做什么, 接着写怎么来、待多久(穿上就挂 / 冷却 / 挨打才挂)
	for s: CharacterDB.ShieldSpec in def.shields:
		UiKit.label(I18n.t(CharacterDB.SHIELD_NAMES[s.kind]), UiKit.TEXT, 14, _tt_stats)
		UiKit.label(CharacterDB.shield_rank_text(s, 1, 1), UiKit.GOOD, 14, _tt_stats)
	# 这一件带的属性攻击(任务 82): 一行, 同技能提示框的那一行
	if not def.attack_elements.is_empty():
		UiKit.label(I18n.t("Attack Element"), UiKit.TEXT, 14, _tt_stats)
		UiKit.label(ItemDB.element_names(def.attack_elements), UiKit.GOOD, 14, _tt_stats)

## 丢弃确认框里的说明(已翻译): 捡东西的键从输入映射读(玩家改了按键跟着换)
func _confirm_hint_text() -> String:
	return I18n.f("It lands on the ground here. Walk up to it and press %s to pick it up again.", [SkillDB.action_key("pick_up")])

## 把提示框收起来: 系统菜单打开的时候调(鼠标停在快捷栏的格子上时它开着, 会留在压暗层的上面)。
## 鼠标再动的时候该出来的照旧出来
func hide_tooltip() -> void:
	_tt_layer.layer = 10
	_tooltip.visible = false
	_external = null

## 提示框跟着鼠标, 贴边时翻到另一侧、不去压窗口带的最下面(见 UiKit.place_tooltip)
func _place_tooltip(panel: PanelContainer = null) -> void:
	if panel == null:
		panel = _tooltip
	if Game.dev_mode:
		UiKit.place_tooltip(panel, _mouse)
		return
	# 尽量让开整块装备窗口。换到另一侧时看实际位置，长套装说明缩到视口内。
	var available := get_viewport().get_visible_rect().size - Vector2(0, UiKit.WINDOW_BOTTOM)
	var factor := minf(1.0, minf((available.y - 14) / maxf(1.0, panel.size.y), (available.x - 14) / maxf(1.0, panel.size.x)))
	panel.scale = Vector2.ONE * factor
	var extent := panel.size * factor
	var rect := _window.get_global_rect()
	var at := _mouse + Vector2(20, 12)
	var shop := UiWindow.find("shop") if _external != null else null
	if shop != null and shop.panel.visible:
		var desk := shop.panel.get_global_rect()
		at.y = desk.get_center().y - extent.y * 0.5
		if desk.end.x + extent.x + 20 <= available.x:
			at.x = desk.end.x + 12
		elif desk.position.x >= extent.x + 20:
			at.x = desk.position.x - extent.x - 12
	elif _window.visible and rect.has_point(_mouse) and _external == null:
		at.y = rect.get_center().y - extent.y * 0.5
		if rect.position.x >= extent.x + 20:
			at.x = rect.position.x - extent.x - 12
			var stats := UiWindow.find("character")
			if stats != null and stats.panel.visible:
				var page := stats.panel.get_global_rect()
				if Rect2(at, extent).intersects(page) and page.position.x >= extent.x + 18:
					at.x = page.position.x - extent.x - 10
		elif rect.end.x + extent.x + 20 < available.x:
			at.x = rect.end.x + 12
	if at.x + extent.x + 7 > available.x:
		at.x = _mouse.x - extent.x - 20
	panel.position = at.clamp(Vector2(7, 7), available - extent - Vector2(7, 7)).round()

# ---------------------------------------------------------------- 构建
## 快捷栏: 游玩时贴左下，开发布局保留底部三栏。
func _build_quick_bar() -> void:
	var bar := PanelContainer.new()
	if Game.dev_mode:
		bar.add_theme_stylebox_override("panel", UiKit.panel_style())
		UiKit.place_in_row(bar, UiKit.bottom_row()["items"])
	else:
		bar.add_theme_stylebox_override("panel", BattleTrim.empty_panel())
		bar.anchor_top = 1.0
		bar.anchor_bottom = 1.0
		bar.offset_left = BattleTrim.MARGIN
		bar.offset_right = BattleTrim.MARGIN
		bar.offset_bottom = -UiKit.BOTTOM
		bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(bar)
	_quick_bar = bar
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(UiKit.SLOT_GAP) if Game.dev_mode else BattleTrim.QUICK_GAP)
	bar.add_child(row)
	for i in Inventory.QUICK_SIZE:
		# 左上角的键帽 = 这一格的按键(quick_N, 从输入映射读; 玩家改了按键跟着换, 见 retranslate)
		var view := _make_slot(Inventory.Ref.quick(i), "", SkillDB.action_key("quick_%d" % (i + 1)))
		if not Game.dev_mode:
			view.combat_slot = true
			view.custom_minimum_size = Vector2.ONE * BattleTrim.QUICK
		row.add_child(view)
		_quick_views.append(view)

## 物品栏窗口: 右下角(和 DNF 一样), 顶边在右上角状态面板的下面, 底边在底部那一排的上面。
## 位置能拖(把抓手是左列的 EQUIPMENT 标题, 右边是分页按钮), 记在设置文件里, 见 UiWindow
func _build_window() -> void:
	_window = PanelContainer.new()
	if Game.dev_mode:
		_window.add_theme_stylebox_override("panel", UiKit.panel_style())
	else:
		WardrobeTrim.panel(_window, 293.0)
	_window.anchor_left = 1.0
	_window.anchor_right = 1.0
	_window.anchor_top = 1.0
	_window.anchor_bottom = 1.0
	_window.offset_right = -16.0
	# 窗口底 = 底部那一排的顶再高 12(UiKit.WINDOW_BOTTOM); 顶边在状态面板的下面
	_window.offset_bottom = -UiKit.WINDOW_BOTTOM - (0 if Game.dev_mode else 9)
	_window.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_window.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_window.visible = false
	add_child(_window)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_window.add_child(row)
	row.add_child(_build_doll() if Game.dev_mode else _build_wardrobe())
	row.add_child(_build_bag())
	UiWindow.attach(self, _window, _title, "inventory")

## 左列武器与防具，右列首饰与特殊装备，称号在足下。每个部位沿用原来的格子和引用。
func _build_wardrobe() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	_title = UiKit.label(I18n.t("EQUIPMENT"), WardrobeTrim.LIGHT, 18, box)
	_title.mouse_filter = Control.MOUSE_FILTER_STOP
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.custom_minimum_size.y = 30
	var rack := HBoxContainer.new()
	rack.add_theme_constant_override("separation", 4)
	box.add_child(rack)
	rack.add_child(_slot_column(["weapon", "shoulder", "top", "bottom", "belt", "shoes"]))
	var center := VBoxContainer.new()
	center.add_theme_constant_override("separation", 8)
	rack.add_child(center)
	var alcove := WardrobeTrim.Alcove.new()
	_doll_preview = alcove.preview
	center.add_child(alcove)
	var medal := CenterContainer.new()
	center.add_child(medal)
	medal.add_child(_make_slot(Inventory.Ref.equip("title"), ItemDB.slot_name("title")))
	rack.add_child(_slot_column(["necklace", "bracelet", "ring", "earring", "support", "magic_stone"]))
	var stats := GridContainer.new()
	stats.columns = 4
	stats.add_theme_constant_override("h_separation", 4)
	stats.add_theme_constant_override("v_separation", 1)
	box.add_child(stats)
	for key in STAT_ROWS:
		var label := UiKit.label(ItemDB.stat_name(key), WardrobeTrim.MUTED, 12, stats)
		label.custom_minimum_size.x = 83
		label.add_theme_font_size_override("font_size", 11)
		label.clip_text = true
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_stat_names[key] = label
		var value := UiKit.label("", WardrobeTrim.LIGHT, 13, stats)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.custom_minimum_size.x = 38
		_stat_labels[key] = value
	_attributes = UiKit.button(_attribute_key())
	WardrobeTrim.button(_attributes)
	_attributes.add_theme_font_size_override("font_size", 12)
	_attributes.custom_minimum_size = Vector2(78, 21)
	_attributes.pressed.connect(attributes_requested.emit)
	stats.add_child(_attributes)
	return box

func _attribute_key() -> String:
	return I18n.t("Stats") + "  " + SkillDB.action_key("toggle_character")

func _build_doll() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var tools := _tools(box)
	_title = UiKit.label(I18n.t("EQUIPMENT"), UiKit.KEY, 18, tools)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_actions(tools)
	_title.mouse_filter = Control.MOUSE_FILTER_STOP   # 标题是把窗口拖走的把手: 接鼠标
	var grid := HBoxContainer.new()
	grid.add_theme_constant_override("separation", int(GAP))
	box.add_child(grid)
	grid.add_child(_slot_column(DOLL_LEFT))
	var middle := VBoxContainer.new()
	middle.add_theme_constant_override("separation", int(GAP))
	grid.add_child(middle)
	middle.add_child(_slot_row(DOLL_TOP))
	# 人物预览: 占中间 3 格宽、2 格高, 放当前待机帧
	_doll_preview = TextureRect.new()
	_doll_preview.custom_minimum_size = Vector2(SLOT * 3.0 + GAP * 2.0, SLOT * 2.0 + GAP)
	_doll_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_doll_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_doll_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(_doll_preview)
	middle.add_child(_slot_row(DOLL_BOTTOM))
	grid.add_child(_slot_column(DOLL_RIGHT))
	# 身上的能力
	var stats := GridContainer.new()
	stats.columns = 4
	stats.add_theme_constant_override("h_separation", 10)
	stats.add_theme_constant_override("v_separation", 2)
	box.add_child(stats)
	for key in STAT_ROWS:
		UiKit.label(ItemDB.stat_name(key), UiKit.HINT, 13, stats)
		_stat_labels[key] = UiKit.label("", UiKit.TEXT, 13, stats)
	return box

## 一列部位格。右列比左列少一格, 下面补一块一样高的空白
func _slot_column(ids: Array) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(GAP))
	for id in ids:
		column.add_child(_make_slot(Inventory.Ref.equip(id), ItemDB.slot_name(id)))
	if ids.size() < DOLL_LEFT.size():
		var blank := Control.new()
		blank.custom_minimum_size = Vector2(SLOT, SLOT)
		column.add_child(blank)
	return column

func _slot_row(ids: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(GAP))
	for id in ids:
		row.add_child(_make_slot(Inventory.Ref.equip(id), ItemDB.slot_name(id)))
	return row

## 开发版和正式版共用搜索、翻页及两处入口；开发版将两处入口放到左栏标题旁。
func _tools(parent: Container) -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 4)
	parent.add_child(bar)
	return bar

func _tool(bar: Container, text: String, action: Callable, tab := false) -> Button:
	var b := UiKit.button(text)
	if not Game.dev_mode:
		WardrobeTrim.button(b, tab)
	b.add_theme_font_size_override("font_size", 12 if Game.dev_mode else 13)
	for key in ["normal", "pressed", "hover", "hover_pressed", "disabled"]:
		var skin := b.get_theme_stylebox(key).duplicate() as StyleBox
		skin.content_margin_left = 5
		skin.content_margin_right = 5
		skin.content_margin_top = 2
		skin.content_margin_bottom = 2
		b.add_theme_stylebox_override(key, skin)
	b.custom_minimum_size = Vector2(24, 24 if Game.dev_mode else 27)
	b.pressed.connect(action)
	bar.add_child(b)
	return b

func _add_loot_button(bar: HBoxContainer) -> void:
	_loot_button = _tool(bar, "", open_loot)
	_loot_button.hide()
	_loot_button.add_theme_color_override("font_color",LootFilter.TRACK_COLOR)

func _add_actions(bar: HBoxContainer) -> void:
	_chest_button = _tool(bar, "", _open_panel.bind(true))
	_filter_button = _tool(bar, "", _open_panel.bind(false))
	_tracking = _tool(bar, "", _open_wishes)
	if Game.dev_mode:
		_add_loot_button(bar)
	if not Game.dev_mode:
		_chest_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_filter_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tracking.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _browser_text() -> void:
	_search.placeholder_text = I18n.t("Search this category")
	_valuable.text = I18n.t("Only marked")
	_favorite.text = "" if Game.dev_mode else I18n.t("Favorites")
	_favorite.tooltip_text = I18n.t("Ctrl + right-click to favorite and lock")
	_chest_button.text = I18n.t("Vault")
	_chest_button.tooltip_text = I18n.t("Shared chest")+"  ·  "+I18n.t("Available in town")
	_filter_button.text = I18n.t("Filter")
	_filter_button.tooltip_text = I18n.t("Loot filter")
	_tracking.text = I18n.t("Track")
	_tracking.tooltip_text = I18n.t("Gear search & tracking")
	_loot_button.text = I18n.t("Loot")
	_loot_button.tooltip_text = I18n.t("Gear appraisal")
	_rules.text = I18n.t("Rules")
	_rules.tooltip_text = I18n.t("Automatic sorting rules")
	_first.tooltip_text = I18n.t("First page")
	_prev.tooltip_text = I18n.t("Previous page")
	_next.tooltip_text = I18n.t("Next page")
	_last.tooltip_text = I18n.t("Last page")

func _add_pager(bar: HBoxContainer) -> void:
	_first = _tool(bar, "«", _go_page.bind(0))
	_prev = _tool(bar, "‹", func() -> void: _go_page(_page - 1))
	_page_label = UiKit.label("", WardrobeTrim.LIGHT, 13, bar)
	_page_label.custom_minimum_size.x = 56
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_page_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if not Game.dev_mode:
		_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next = _tool(bar, "›", func() -> void: _go_page(_page + 1))
	_last = _tool(bar, "»", func() -> void: _go_page(_pages - 1))

func _build_bag() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4 if Game.dev_mode else 6)
	if not Game.dev_mode:
		var header := _tools(box)
		header.custom_minimum_size.y = 30
		header.add_child(WardrobeTrim.badge_box("_bag"))
		_bag_heading = UiKit.label(I18n.t("Inventory"), WardrobeTrim.LIGHT, 18, header)
		_bag_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_add_loot_button(header)
		_space = UiKit.label("", WardrobeTrim.MUTED, 13, header)
	var head := _tools(box)
	var group := ButtonGroup.new()
	for i in ItemDB.tabs().size():
		var b := _tool(head, I18n.t(ItemDB.tabs()[i].name), _select_tab.bind(i), true)
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tab_buttons.append(b)
	var query := _tools(box)
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.clear_button_enabled = true
	_search.max_length = 96
	_search.expand_to_text_length = false
	_search.add_theme_font_size_override("font_size", 13)
	for key in ["normal", "focus"]:
		var field := StyleBoxFlat.new()
		field.bg_color = Color("171522")
		field.set_corner_radius_all(4)
		field.set_border_width_all(1)
		field.border_color = WardrobeTrim.GOLD if key == "focus" else WardrobeTrim.EDGE
		field.content_margin_left = 7
		field.content_margin_right = 7
		_search.add_theme_stylebox_override(key, field)
	_search.text_changed.connect(_set_query)
	_search.text_submitted.connect(func(_value: String) -> void: _search.release_focus())
	query.add_child(_search)
	_valuable = _tool(head if Game.dev_mode else query, "", _go_page.bind(0), true)
	_valuable.toggle_mode = true
	_favorite = _tool(head if Game.dev_mode else query, "", _go_page.bind(0), true)
	_favorite.toggle_mode = true
	if Game.dev_mode:
		# 紧凑版的标签栏也要给装备、消耗品、材料三项留出完整宽度。
		head.add_theme_constant_override("separation", 2)
		_favorite.draw.connect(func() -> void: ItemSlot.draw_favorite(_favorite, _favorite.size * 0.5))
		_add_pager(query)
		_rules = _tool(query, "", _open_rules)
	_bag_grid = GridContainer.new()
	_bag_grid.columns = Inventory.TAB_GRID.x
	_bag_grid.add_theme_constant_override("h_separation", int(GAP))
	_bag_grid.add_theme_constant_override("v_separation", int(GAP))
	box.add_child(_bag_grid)
	for i in Inventory.PAGE_SIZE:
		var view := _make_slot(Inventory.Ref.bag(ItemDB.tabs()[0].id, i))
		_views.append(view)
		_bag_grid.add_child(view)
	var foot := _tools(box)
	if Game.dev_mode:
		foot.add_theme_constant_override("separation", 10)
		_sort = UiKit.button(I18n.t("Sort"))
		_sort.pressed.connect(_on_sort)
		foot.add_child(_sort)
	else:
		_add_pager(foot)
		_sort = _tool(foot, I18n.t("Sort"), _on_sort)
		_sort.custom_minimum_size.x = 56
		_rules = _tool(foot, "", _open_rules)
		_rules.custom_minimum_size.x = 58
		foot = _tools(box)
		_add_actions(foot)
	var hints := VBoxContainer.new()
	hints.add_theme_constant_override("separation", 0)
	_hints.append(UiKit.label(I18n.t("Right-click: equip / use"), UiKit.HINT, 12, hints))
	_hints.append(UiKit.label(I18n.t("Shift + click: quick move"), UiKit.HINT, 12, hints))
	if Game.dev_mode:
		foot.add_child(hints)
		var spring := Control.new()
		spring.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		foot.add_child(spring)
	else:
		for hint in _hints:
			hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			hint.add_theme_color_override("font_color", WardrobeTrim.MUTED)
		box.add_child(hints)
	_gold_tag = GoldTag.new()
	foot.add_child(_gold_tag)
	_browser_text()
	_select_tab(0)
	return box

var _tt_name: Label
var _tt_kind: Label
var _tt_stats: GridContainer
## 随机词条(任务 85): 一条一行
var _tt_affix: VBoxContainer
var _tt_enhance: Label
var _tt_durability: Label
var _tt_set: VBoxContainer
var _tt_extra: VBoxContainer
var _tt_effect: Label
var _tt_cooldown: Label
## 装备等级比人物等级高时的那一行红字
var _tt_req: Label
var _tt_desc: Label
var _tt_hint: Label
var _tt_price: Label
## 同一物品定义的不同品质也要重填；切回未购买的模板时品质为 0。
var _tt_def: ItemDef = null
var _tt_quality := 0

func _build_tooltip() -> void:
	_tooltip = PanelContainer.new()
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip.visible = false
	_tt_layer.add_child(_tooltip)
	# 提示框跟着鼠标走, 里面的容器都不能接鼠标(父节点设了忽略, 子节点不受影响, 要各设各的)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 3)
	_tooltip.add_child(box)
	var heading := box
	if not Game.dev_mode:
		var intro := HBoxContainer.new()
		intro.mouse_filter = Control.MOUSE_FILTER_IGNORE
		intro.add_theme_constant_override("separation", 10)
		box.add_child(intro)
		_compare_icon = WardrobeTrim.badge_box("_bag")
		_compare_icon.custom_minimum_size = Vector2(46, 46)
		intro.add_child(_compare_icon)
		heading = VBoxContainer.new()
		heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
		heading.add_theme_constant_override("separation", 0)
		intro.add_child(heading)
	_tt_name = UiKit.label("", UiKit.TEXT, 16, heading)
	_tt_kind = UiKit.label("", UiKit.HINT, 13, heading)
	_tt_mark = UiKit.label("", WardrobeTrim.LIGHT, 13, heading)
	_tt_stats = GridContainer.new()
	_tt_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tt_stats.columns = 2
	_tt_stats.add_theme_constant_override("h_separation", 12)
	_tt_stats.add_theme_constant_override("v_separation", 1)
	box.add_child(_tt_stats)
	# 随机词条一块(一条一行, 带词条的装备才有)、强化的加成 / 耐久各一行, 套装一块(装备才有)
	_tt_affix = VBoxContainer.new()
	_tt_affix.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tt_affix.add_theme_constant_override("separation", 1)
	box.add_child(_tt_affix)
	_tt_enhance = UiKit.label("", UiKit.KEY, 14, box)
	_tt_durability = UiKit.label("", UiKit.HINT, 13, box)
	_tt_set = VBoxContainer.new()
	_tt_set.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tt_set.add_theme_constant_override("separation", 1)
	box.add_child(_tt_set)
	_tt_effect = UiKit.label("", UiKit.TEXT, 14, box)
	_tt_cooldown = UiKit.label("", UiKit.HINT, 12, box)
	_tt_req = UiKit.label("", UiKit.BAD, 12, box)
	_tt_desc = UiKit.label("", UiKit.HINT, 13, box)
	_tt_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tt_desc.custom_minimum_size = Vector2(250, 0)
	if not Game.dev_mode:
		for line: Label in [_tt_enhance, _tt_durability, _tt_req, _tt_effect]:
			line.custom_minimum_size.x = 284
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# 说明下面的几行额外的话(商店的强化页借提示框时给的)
	_tt_extra = VBoxContainer.new()
	_tt_extra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tt_extra.add_theme_constant_override("separation", 2)
	box.add_child(_tt_extra)
	if not Game.dev_mode:
		_comparison = VBoxContainer.new()
		_comparison.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_comparison.add_theme_constant_override("separation", 2)
		box.add_child(_comparison)
		var divider := HSeparator.new()
		divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_comparison.add_child(divider)
		_compare_title = UiKit.label("", WardrobeTrim.LIGHT, 13, _comparison)
		_compare_rows = GridContainer.new()
		_compare_rows.columns = 2
		_compare_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_compare_rows.add_theme_constant_override("h_separation", 10)
		_compare_rows.add_theme_constant_override("v_separation", 0)
		_comparison.add_child(_compare_rows)
	_tt_insight = UiKit.label("", WardrobeTrim.LIGHT, 12, box)
	_tt_favorite = UiKit.label("", Color("81f6df"), 12, box)
	_tt_hint = UiKit.label("", UiKit.KEY, 12, box)
	_tt_price = UiKit.label("", UiKit.HINT, 12, box)

## 丢弃确认框: 铺满屏幕的一层挡住后面的鼠标并压暗, 中间一块面板写着物品名和 Drop / Cancel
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
	if Game.dev_mode:
		panel.add_theme_stylebox_override("panel", UiKit.panel_style())
	else:
		WardrobeTrim.panel(panel)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_confirm.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	_confirm_title = UiKit.label(I18n.t("Drop this item?"), UiKit.TEXT, 18, box)
	_confirm_name = UiKit.label("", UiKit.TEXT, 15, box)
	_confirm_hint = UiKit.label(_confirm_hint_text(), UiKit.HINT, 12, box)
	_confirm_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_hint.custom_minimum_size = Vector2(280, 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	_confirm_yes = UiKit.button(I18n.t("Drop"))
	_confirm_yes.pressed.connect(_confirm_drop)
	row.add_child(_confirm_yes)
	_confirm_cancel = UiKit.button(I18n.t("Cancel"))
	_confirm_cancel.pressed.connect(cancel_confirm)
	row.add_child(_confirm_cancel)
	if not Game.dev_mode:
		WardrobeTrim.button(_confirm_yes)
		WardrobeTrim.button(_confirm_cancel)


## 物品栏窗口最下面靠右的那一块: 身上带着多少金币(一枚金币 + 数, 金币的颜色来自配置)。自己画, 换语言不用管("G" 和 HP 一样不翻译)。
## 定宽: 数再长也不把窗口撑宽(撑宽了会压到旁边的人物属性窗口), 放不下的部分裁掉。不接鼠标
class GoldTag extends Control:
	const WIDTH := 104.0
	const TEXT_SIZE := 13

	var _money: Texture2D
	var amount := 0:
		set(value):
			if value != amount:
				amount = value
				queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(WIDTH, 0.0)
		if not Game.dev_mode:
			texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			_money = RealmArt.crop(RealmArt.find("loot_icons", "_coins"))
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## 画出来的数(测试 / 截图用)
	func text() -> String:
		return "%s G" % I18n.num(amount)

	func _draw() -> void:
		var cy := size.y * 0.5
		var color := ShopDB.gold_color()
		if _money != null:
			draw_texture_rect(_money, Rect2(0, cy - 12, 24, 24), false)
			BattleTrim.text(self, Rect2(25, 0, size.x - 25, size.y), text(), 14, WardrobeTrim.LIGHT, HORIZONTAL_ALIGNMENT_RIGHT)
			return
		draw_circle(Vector2(8.0, cy), 6.0, color.darkened(0.45))
		draw_circle(Vector2(8.0, cy), 4.6, color)
		draw_circle(Vector2(6.6, cy - 1.6), 1.4, color.lightened(0.5))
		draw_string(UiKit.font(), Vector2(18.0, cy + 5.0), text(), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 18.0, TEXT_SIZE, UiKit.KEY)
