class_name ShopUI
extends CanvasLayer
## 转换页按本职业显示秘技目标，锁定的词条保留原倍率或等级。
## 商店窗口(和 DNF 的 NPC 物品店 / 铁匠一样): 人物在店员旁边按 X 打开(Game 发 shop_requested)。
## 买卖的三页 + 商店配置了才有的五种服务(Repair / Reinforce / Disassemble / Reroll / Imprint, 见 ShopDB.Shop.services)。
## 普通模式在店招下显示当前报价与库存，按住 Shift 看到整批价格。购买装备可比对穿戴收益；强化预览按当前保护券和步骤显示风险。
## 数据在 ShopDB(商店卖什么、价钱)、GearDB(强化 / 分解 / 修理的规则)和人物的 Inventory(金币、物品栏、回购列表)里;
## 这里只显示它们、调用 Inventory 的方法。规则本身不在界面里。
## 购买预览只用模板和可变范围，回购与服务展示实物。转换页末尾列可首次开词条的旧件，进二级页再付费。
##
##   买(Buy):        商店的货, 一行一件: 图标、名字、单价。左键买 1 个, Shift + 左键一次买 BATCH 个
##   卖(Sell):       物品栏和快捷栏里的东西(穿在身上的不列、商店不收的不列), 一行一格: 整堆能卖多少。左键整堆卖出
##   回购(Buy back): 在这家商店卖出去的东西(最后卖的在前), 一行一条: 卖的时候得了多少。左键按卖出去时的价钱整条买回
##   修理(Repair):   身上和物品栏里磨损了的装备, 一行一件: 现在的耐久 / 上限、修好要多少钱。左键修这一件, Repair all 一键全修(没有要修的灰着);
##                    商店开着的时候装备磨损了(人物还在打)列表跟着重写(接 Inventory.worn)
##   强化(Reinforce): 能强化的装备(到了顶的不列), 一行一件: 强化到几、成功率和花费(金币 + 材料)。
##                   Shift + 左键在有孔白色散件上打开底材加工，不执行强化。加工、镶嵌和手册共用本店的遮罩，退出后仍在强化页。
##                   左键强化一次: 成了 +1, 失败了按那一步的规则降级 / 归 0 / 损坏; 花费成不成都要花(和 DNF 一样)。
##                   可能损坏的那一步先弹确认框。打了红字的装备是增幅(任务 84): 走增幅的那一套(成功率 / 花费 / 后果), 小字里写着 Amplify。
##                   标题旁的 Protection tickets: ON / OFF 开着(身上有券的时候)= 会碎的那一步用着保护券(任务 84): 失败了归 0 不碎、用掉一张券, 成了不消耗;
##                   提示框里写这一步用不用券、身上有几张
##   分解(Disassemble): 物品栏装备页里能拆的装备, 一行一件, 右边写能拆出什么。左键拆成材料; 稀有及以上先弹确认框
##   转换(Reroll):    身上和物品栏里带随机词条的装备(任务 85, 怪物掉的才有), 一行一件, 右边是变换的花费(金币 + 材料)。
##                   列表 Shift + 左键加工已开词条的蓝装(编织 / 精炼)、紫装(提炼 / 移植)。战斗方案引用的原件禁止提炼。
##                   点一件进入它的词条: 头一行是这一件(点它回到列表), 往下一条一行——点一下锁上 / 解开(锁着的变换的时候不换, 能锁几条有上限),
##                   最后是 Reroll 一行: 点一下没锁的每条换一条新的属性(DNF 赛丽亚那儿的"变换封印属性"), 花费照扣
##   刻印(Imprint): 选择身上或背包里的首领件，搭配同部位已收录的能力和条件。改刻、复原、消耗背包实物提取都须二次确认。
##   鼠标停在一行上: 物品栏界面的提示框显示这件东西的说明(强化过的带强化等级 / 耐久); 最下面一行是在这里怎么操作,
##   价钱那一行是它在这里的价钱(强化页是花费 + 成功率 + 失败的后果)。货单比窗口长的时候用鼠标滚轮滚; 换页回到顶上
##
## 规则(和 DNF 一样): 左键确认就成交; 卖 / 分解稀有及以上的东西、强化可能损坏的那一步, 先弹确认框;
## 把物品拖到商店上松开也是卖，刻印页只选中拖来的装备(ItemUI 的 sell_target)。
## 钱不够 / 物品栏放不下 / 材料不够: 什么都不改, 状态行写原因(过一会儿清掉)。
## 不锁人物: 开着的时候照样能走动、开别的窗口。Esc 关; 人物走出店员的范围、换地点、开大地图时 Game 关掉它(shop_closed)。
## 图层 3: 物品栏界面(2)的上面、它的提示框(10)的下面。面板登记在 ItemUI.extra_areas 里: 手里拿着物品点到它上面不算扔。
## 在场景树里排在 ItemUI 后面、WorldMapUI 前面: Esc 先关商店, 再轮到物品栏。
## 窗口能拖(标题那一行是把子, 位置记在设置文件里), 打开 / 被点的时候提到最前, 确认框弹出来的时候也把它提到最前: 见 UiWindow
## 文字都过 I18n.t / I18n.f(见 i18n.gd): 写死的(页名、提示、确认框)记着是哪几个控件, 换语言的时候 retranslate() 重写;
## 商店的名字、物品的名字显示时才翻译

## 几个页: 买卖的三页每家商店都有, 后面几页是商店的服务(shops.json 的 services, 见 SERVICE_TABS)
enum Tab { BUY, SELL, BUYBACK, REPAIR, ENHANCE, DISASSEMBLE, REROLL, IMPRINT }
## 页名(英文原文, 翻译键), 顺序同 Tab
const TAB_KEYS := ["Buy", "Sell", "Buy back", "Repair", "Reinforce", "Disassemble", "Reroll", "Imprint"]
## 每家商店都有的三页
const ALWAYS := [Tab.BUY, Tab.SELL, Tab.BUYBACK]
## 商店的服务(ShopDB.Shop.services 里的写法)是哪一页
const SERVICE_TABS := {"repair": Tab.REPAIR, "enhance": Tab.ENHANCE, "disassemble": Tab.DISASSEMBLE, "reroll": Tab.REROLL, "imprint": Tab.IMPRINT}
## 确认框要办的几种事
const ASK_SELL := "sell"
const ASK_REINFORCE := "reinforce"
const ASK_DISASSEMBLE := "disassemble"

## 窗口多宽
const WIDTH := 460.0
## 货单一次露几行(6 行的时候窗口的顶在城镇说明面板的下面)
const ROWS_SHOWN := 6
## Shift + 左键一次买几个
const BATCH := 10
## 成交 / 失败的提示显示多久(秒)
const STATUS_TIME := 2.5

## 游戏流程(商店开着没有由它管)在 Game 里
var game: Game = null:
	set(value):
		if game != value:
			_close_workshops()
		game = value
		if game != null and is_node_ready():
			_bind()

## 物品栏界面: 借它的提示框显示货物的说明; 手里拿着物品拖到这个窗口上卖东西也从它那里来
var items: CanvasLayer = null

var _window: PanelContainer
var _dock: UiWindow
var _sign: CounterTrim.Sign
var _coins: AtlasTexture
var _summary: Label
var _bulk := false
var _confirm_icon: TextureRect
var _confirm_quote: Label
var _title: Label
var _gold: Label
var _tabs_box: HBoxContainer
## 页的按钮, 按 Tab 的顺序排; _tab_ids[i] 是第 i 个按钮是哪一页(商店没有的页没有按钮)
var _tab_buttons: Array[Button] = []
var _tab_ids: Array[int] = []
var _tab_group := ButtonGroup.new()
var _imprint: ImprintPanel
var _pending_recipe := {}
var _scroll: ScrollContainer
var _rows_box: VBoxContainer
var _rows: Array[GoodsRow] = []
## 每一行对应什么: 买的页里是第几件货, 卖 / 修理 / 强化 / 分解的页里是物品栏 / 快捷栏 / 部位上的哪一格, 回购的页里是第几条(和 _rows 一一对应);
## 转换页的列表里是哪一格, 进到某一件的词条里之后是 {"kind": "back" / "line" + "index" / "go"}
var _targets: Array = []
## 转换页(任务 85)里正看着哪一件的词条; null = 还在列表里。换页 / 关商店 / 这一件没了回到列表
var _reroll_piece: Inventory.Ref = null
var _status: Label
var _status_time := 0.0
var _hint: Label
## 修理页才有的一键全修
var _repair_all: Button
## 强化页才有的"用保护券"开关(任务 84): 按一下翻 use_ticket; 身上一张券都没有的时候是灰的
var _ticket: Button
## 强化的时候用不用保护券(任务 84): 开着 = 这一步有用券的写法、身上又有券就用。只记着这一会儿, 不存盘
var use_ticket := true
var _close: Button
var _browser := HBoxContainer.new()
var _query := LineEdit.new()
var _searched := ""
var _pager := UiKit.label("",WardrobeTrim.GOLD,14)
var _arrows: Array[Button] = []
var _indices := {}
var _offers: Array[Inventory.Ref] = []
var _offers_tab := -1
var _offers_revision := -1
var _browsing := false
var _page := 0
var _end := 0
var _socket_panel := SocketPanel.new()
var _affix_panel := AffixForgePanel.new()
## 分解页独立入口。批量保护由 BatchSalvage 统一校验，单卖和单拆同样不接受收藏件。
var _batch_button: Button
var _salvage_panel := SalvagePanel.new()
## 确认框: 铺满屏幕的一层(挡住后面的鼠标)+ 中间的面板。开着的时候 _pending_kind 是要办的事, _pending 是东西在哪一格,
## _pending_stack 是写着的那一件(确认的时候格子里换了别的东西就不办)
var _confirm: Control
var _confirm_title: Label
var _confirm_name: Label
var _confirm_hint: Label
var _confirm_yes: Button
var _confirm_cancel: Button
var _pending_kind := ""
var _pending: Inventory.Ref = null
var _pending_stack: ItemStack = null
## 确认的这一次强化用不用保护券(任务 84; 确认框开着的时候开关被点过也按记下来的这个办)
var _pending_ticket := false

## 开着的商店; 没开是 null
var shop: ShopDB.Shop = null
var _tab := Tab.BUY

func _ready() -> void:
	_window = PanelContainer.new()
	_window.add_theme_stylebox_override("panel", UiKit.panel_style())
	_window.custom_minimum_size.x = WIDTH if Game.dev_mode else CounterTrim.WIDTH
	if not Game.dev_mode:
		WardrobeTrim.panel(_window)
		_coins = RealmArt.crop(RealmArt.find("loot_icons", "_coins"))
	# 左下角: 左边贴着屏幕边, 底边和别的窗口一样, 往上长。和右下角的物品栏窗口不重叠。
	# 位置能拖, 见 UiWindow
	_window.anchor_top = 1.0
	_window.anchor_bottom = 1.0
	_window.offset_left = 16.0
	_window.offset_bottom = -UiKit.WINDOW_BOTTOM
	_window.grow_horizontal = Control.GROW_DIRECTION_END
	_window.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_window.visible = false
	add_child(_window)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_window.add_child(box)

	# 标题: 商店的名字, 右边是身上带着的金币。这一行是把窗口拖走的把手: 自己接鼠标, 里面的文字和弹簧不接
	var head: HBoxContainer
	_ticket = UiKit.button("")
	_ticket.visible = false
	_ticket.pressed.connect(_on_ticket_pressed)
	if Game.dev_mode:
		head = HBoxContainer.new()
		head.add_theme_constant_override("separation", 10)
		_title = UiKit.label("", UiKit.KEY, 18, head)
		head.add_child(_ticket)
		_spring(head)
		_gold = UiKit.label("", ShopDB.gold_color(), 15, head)
	else:
		_sign = CounterTrim.Sign.new()
		head = _sign
		_title = _sign.title
		_gold = _sign.wallet
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	box.add_child(head)

	# 页的按钮: 开着哪家商店就建哪几个(见 _build_tabs)
	_tabs_box = HBoxContainer.new()
	_tabs_box.add_theme_constant_override("separation", 6)
	box.add_child(_tabs_box)
	_build_tabs([])

	_build_browser(box)
	# 货单
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	if _sign != null:
		CounterTrim.scrollbar(_scroll)
	_rows_box = VBoxContainer.new()
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_box.add_theme_constant_override("separation", 3)
	_scroll.add_child(_rows_box)
	_imprint = ImprintPanel.new()
	_imprint.hide()
	_imprint.requested.connect(_ask_imprint)
	_imprint.inspect.connect(_inspect_imprint)
	_imprint.leave.connect(_hide_tooltip)
	box.add_child(_imprint)

	var notice: Container = box
	if _sign != null:
		notice = HBoxContainer.new()
		notice.custom_minimum_size.y = 28
		box.add_child(notice)
		_summary = UiKit.label("", CounterTrim.MUTED, 13, notice)
		_summary.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status = UiKit.label("", UiKit.GOOD, 13, notice)
	if _sign != null:
		_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		notice.add_child(_ticket)
		WardrobeTrim.button(_ticket)
		_tabs_box.add_theme_constant_override("separation", 4)
	_status.custom_minimum_size = Vector2(0.0, 18.0)   # 没有字的时候也占一行, 窗口不跟着跳
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	box.add_child(foot)
	_hint = UiKit.label("", UiKit.HINT, 12, foot)
	if _sign == null:
		_spring(foot)
	_repair_all = UiKit.button(I18n.t("Repair all"))
	_repair_all.pressed.connect(_on_repair_all)
	_repair_all.visible = false
	foot.add_child(_repair_all)
	_batch_button = UiKit.button(I18n.t("Batch salvage"))
	_batch_button.pressed.connect(_open_salvage)
	_batch_button.hide()
	foot.add_child(_batch_button)
	_close = UiKit.button(I18n.t("Close"))
	_close.pressed.connect(close)
	foot.add_child(_close)
	if _sign != null:
		_hint.clip_text = true
		_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		foot.custom_minimum_size.y = 28
		for button in [_repair_all, _batch_button, _close]:
			WardrobeTrim.button(button)
		_close.custom_minimum_size.x = 70
	_dock = UiWindow.attach(self, _window, head, "shop")

	# 确认框盖在最上面(挡住窗口的鼠标)
	_build_confirm()
	# 与背包共用工坊逻辑。挂在本层最后，避免被商店窗口挡住。
	add_child(_socket_panel)
	_socket_panel.closed.connect(_sync_pin)
	add_child(_affix_panel)
	_affix_panel.closed.connect(_sync_pin)
	add_child(_salvage_panel)
	_salvage_panel.closed.connect(_sync_pin)
	if game != null:
		_bind()

## 接上游戏: 物品栏 / 金币变了就重写一遍; 装备磨了几下(只发 worn, 磨到 0 才发 changed)也重写——商店开着不锁人物, 修理页的耐久 / 价钱要跟着走
func _bind() -> void:
	var inv := game.player.inventory
	if not inv.changed.is_connected(_refresh):
		inv.changed.connect(_refresh)
		inv.gold_changed.connect(_on_gold_changed)
		inv.worn.connect(_refresh)
	if not game.player.kits.changed.is_connected(_sync_affix_panel):
		game.player.kits.changed.connect(_sync_affix_panel)

func _process(delta: float) -> void:
	if visible and _browser.visible and _searched != _query.text:
		_change_page(0)
	if _status_time > 0.0:
		_status_time -= delta
		if _status_time <= 0.0:
			_status.text = ""
			_receipt()
			for row_view in _rows:
				if row_view.hovered:
					_receipt(row_view)
					break

# ---------------------------------------------------------------- 输入
## Esc: 确认框开着先关确认框, 不然关商店(排在 ItemUI 后面, 比物品栏窗口先轮到)
func _unhandled_input(event: InputEvent) -> void:
	if not _window.visible or not event.is_action_pressed("ui_cancel"):
		return
	if _confirm.visible:
		cancel_confirm()
	else:
		close()
	get_viewport().set_input_as_handled()

## 打开 shop_id 这家商店(人物在店员旁边按了 X): 回到"买"的那一页
func open(shop_id: String) -> void:
	var def := ShopDB.shop(shop_id)
	if def == null:
		return
	_close_workshops()
	_bulk = false
	shop = def
	var tabs: Array[int] = []
	tabs.assign(ALWAYS)
	for service in shop.services:
		tabs.append(int(SERVICE_TABS[service]))
	_build_tabs(tabs)
	_query.clear()
	_page = 0
	_tab = Tab.BUY
	_scroll.scroll_vertical = 0
	cancel_confirm()
	_imprint.reset()
	_status.text = ""
	_status_time = 0.0
	_window.visible = true
	_refresh()

## 界面这边要关它(Esc / 关闭按钮): 交给 Game 关, 它关了会发 shop_closed, 这里在 closed_by_game 里收起来
func close() -> void:
	if game != null:
		game.close_shop()
	else:
		closed_by_game()

## Game 关了商店: 它自己关的(界面调了 close)、走出了店员的范围、换地点、开大地图
func closed_by_game() -> void:
	_close_workshops()
	shop = null
	cancel_confirm()
	_imprint.reset()
	_reroll_piece = null
	_window.visible = false
	_clear_rows()
	_hide_tooltip()

func is_open() -> bool:
	return _window.visible

## 现在是哪一页(Tab)
func tab() -> int:
	return _tab

## 物品栏界面判断"鼠标是不是在窗口里面"要用: 手里拿着物品点到这个窗口上, 不算点到窗口外面, 不会扔
func panels() -> Array[Control]:
	return [_window]

## 手里拿着物品在这个窗口上松开了(ItemUI 的拖动): 刻印页只选中，其他页卖给这家商店。稀有及以上先弹确认框(东西还在原来的格子里)。
## 返回 true = 这一下归商店管(手里的东西放下); 窗口没开 / pos 不在窗口里 / 确认框正开着返回 false
func sell_held(ref: Inventory.Ref, pos: Vector2) -> bool:
	if shop == null or not _window.visible or ref == null or _modal_open() or not _window.get_global_rect().has_point(pos):
		return false
	if _tab == Tab.IMPRINT:
		_imprint.pick(ref)
	else:
		_sell(ref)
	return true

# ---------------------------------------------------------------- 读画面上的字(测试 / 截图用)
func title_text() -> String:
	return _title.text

## 身上带着多少金币, 写在标题右边
func gold_text() -> String:
	return _gold.text

## 第 i 页(Tab)的按钮; 这家商店没有这一页返回 null
func tab_button(i: int) -> Button:
	for n in _tab_ids.size():
		if _tab_ids[n] == i:
			return _tab_buttons[n]
	return null

## 这家商店开的哪几页(Tab 的列表, 按顺序)
func tabs() -> Array[int]:
	return _tab_ids.duplicate()

## 货单里第 index 行; 没有返回 null
func row(index: int) -> GoodsRow:
	return _rows[index] if index >= 0 and index < _rows.size() else null

## 货单里真的有几行(不算"没有可卖的"那种一句)
func row_count() -> int:
	return _rows.size()

## 货单为空时写着的那一句; 有行时是空串
func empty_text() -> String:
	if _tab == Tab.IMPRINT:
		return _empty_text() if _imprint.pieces.is_empty() else ""
	var only: Node = _rows_box.get_child(0) if _rows_box.get_child_count() == 1 else null
	if only is CounterTrim.Endmark:
		return only.message
	return only.text if only is Label else ""

## 状态行现在写的字(成交 / 失败的原因; 过一会儿清掉)
func status_text() -> String:
	return _status.text

## 最下面那行操作提示
func hint_text() -> String:
	return _hint.text

## 修理页的一键全修按钮(只有修理页显示)
func repair_all_button() -> Button:
	return _repair_all

## 强化页的"用保护券"开关(只有强化页显示; 任务 84): 文字里 ON / OFF 是现在的状态
func ticket_button() -> Button:
	return _ticket

## 转换页(任务 85)里正看着哪一件的词条; null = 在列表里
func reroll_piece() -> Inventory.Ref:
	return _reroll_piece

func confirm_open() -> bool:
	return _confirm.visible

func confirm_title_text() -> String:
	return _confirm_title.text

## 确认框里写着的那件东西的名字
func confirm_name_text() -> String:
	return _confirm_name.text

func confirm_hint_text() -> String:
	return _confirm_hint.text

func confirm_yes() -> Button:
	return _confirm_yes

func confirm_cancel() -> Button:
	return _confirm_cancel

func close_button() -> Button:
	return _close

func window() -> Control:
	return _window

# ---------------------------------------------------------------- 页
func _build_tabs(tabs: Array) -> void:
	for child in _tabs_box.get_children():
		_tabs_box.remove_child(child)
		child.queue_free()
	_tab_buttons.clear()
	_tab_ids.clear()
	for t in tabs:
		var b := UiKit.button(I18n.t(TAB_KEYS[int(t)]))
		if _sign != null:
			WardrobeTrim.button(b, true)
			b.add_theme_font_size_override("font_size", 13)
		# 铁匠铺八个分页仍须在同一行完整显示英文名。
		if Tab.IMPRINT in tabs:
			if _sign == null:
				b.add_theme_font_size_override("font_size",12)
			for state: String in ["normal","pressed","hover","hover_pressed","disabled"]:
				var skin := b.get_theme_stylebox(state).duplicate() as StyleBox
				skin.content_margin_left = 4
				skin.content_margin_right = 4
				b.add_theme_stylebox_override(state,skin)
		b.toggle_mode = true
		b.button_group = _tab_group
		b.pressed.connect(_select_tab.bind(int(t)))
		_tabs_box.add_child(b)
		_tab_buttons.append(b)
		_tab_ids.append(int(t))

func _select_tab(i: int) -> void:
	if i == _tab or _modal_open():
		return
	if _sign != null or i == Tab.IMPRINT or _tab == Tab.IMPRINT:
		_status_time = 0
		_status.text = ""
	if _tab == Tab.IMPRINT:
		_imprint.reset()
	_query.clear()
	_page = 0
	_tab = i
	_scroll.scroll_vertical = 0
	_reroll_piece = null   # 离开转换页: 下次进来从列表开始
	_hide_tooltip()
	_refresh()

func _on_gold_changed(_delta: int) -> void:
	_refresh()

## 点了一行: 左键确认就成交(和 DNF 一样)
func _on_row_clicked(row_view: GoodsRow, shift: bool) -> void:
	var index := _rows.find(row_view)
	if index < 0 or game == null or _modal_open():
		return
	var inv := game.player.inventory
	match _tab:
		Tab.BUY:
			var count := BATCH if shift else 1
			var paid := int(shop.goods[index]["price"]) * count
			match inv.buy(shop.id, index, count):
				Inventory.Trade.OK:
					_flash(I18n.f("Bought  -%s G", [I18n.num(paid)]), UiKit.GOOD)
				Inventory.Trade.NO_GOLD:
					_flash(I18n.t("Not enough gold"), UiKit.BAD)
				Inventory.Trade.NO_ROOM:
					_flash(I18n.t("Inventory full"), UiKit.BAD)
		Tab.SELL:
			_sell(_targets[index])
		Tab.BUYBACK:
			var entry: Dictionary = inv.buyback_of(shop.id)[index]
			match inv.buy_back(shop.id, index):
				Inventory.Trade.OK:
					_flash(I18n.f("Bought back  -%s G", [I18n.num(int(entry["total"]))]), UiKit.GOOD)
				Inventory.Trade.NO_GOLD:
					_flash(I18n.t("Not enough gold"), UiKit.BAD)
				Inventory.Trade.NO_ROOM:
					_flash(I18n.t("Inventory full"), UiKit.BAD)
		Tab.REPAIR:
			_repair(_targets[index])
		Tab.ENHANCE:
			if shift:
				_work_base(_targets[index], row_view.stack)
			else:
				_reinforce(_targets[index])
		Tab.DISASSEMBLE:
			_disassemble(_targets[index])
		Tab.REROLL:
			if shift and _targets[index] is Inventory.Ref:
				_work_affixes(_targets[index], row_view.stack)
			else:
				_reroll_clicked(index)

# ---------------------------------------------------------------- 卖
## 卖 ref 这一格: 稀有及以上先弹确认框(东西还在原来的格子里, 确认了才卖), 其余直接卖。
## 设置里能把这道确认关掉(和 DNF 一样, Settings 的 confirm_sell): 关着的时候稀有装备也直接卖
func _sell(ref: Inventory.Ref) -> void:
	var stack: ItemStack = game.player.inventory.stack_at(ref) if ref is Inventory.Ref else null
	if stack == null:
		return
	if stack.favorite:
		_flash(I18n.t(BatchSalvage.FAVORITE),UiKit.BAD)
		return
	if Settings.option("confirm_sell") and ItemDB.rarity_rank(stack.def.rarity) >= ItemDB.RANK_RARE:
		_ask(ASK_SELL, ref, stack)
		return
	_sell_now(ref, stack)

## 真的卖了: 东西离开那一格, 状态行写卖了多少
func _sell_now(ref: Inventory.Ref, stack: ItemStack) -> void:
	if stack.favorite or game.player.inventory.stack_at(ref) != stack:
		_flash(I18n.t(BatchSalvage.FAVORITE),UiKit.BAD)
		return
	var got := mini(Inventory.sale_total(stack), ShopDB.gold_max() - game.player.inventory.gold)
	match game.player.inventory.sell(shop.id, ref):
		Inventory.Trade.OK:
			_flash(I18n.f("Sold  +%s G", [I18n.num(got)]), UiKit.GOOD)
		Inventory.Trade.CANNOT_SELL:
			_flash(I18n.t("Not bought by shops"), UiKit.BAD)

func _inventory_busy() -> bool:
	return UiWindow.pinned() != null or (items != null and items.targeting() != null)

## Shift 只进加工。不可加工、手里还有物品或这行已经换件，都不能退回普通强化扣钱。
func _work_base(ref: Inventory.Ref, piece: ItemStack) -> void:
	var inv := game.player.inventory
	if _inventory_busy():
		return
	if inv.stack_at(ref) != piece or not WhiteSockets.can_open(piece):
		_flash(I18n.t("Select common gear with sockets."), UiKit.BAD)
		return
	_hide_tooltip()
	_socket_panel.open(inv, ref)
	_socket_panel.open_forge()
	_sync_pin()

# ---------------------------------------------------------------- 修理 / 强化 / 分解
## 修理页: 修 ref 那一格的装备
func _repair(ref: Inventory.Ref) -> void:
	var inv := game.player.inventory
	var cost := inv.repair_cost(inv.stack_at(ref))
	if cost <= 0:
		return   # 这一件没磨损(列表是旧的): 没什么可修的, 也不报钱不够
	if inv.repair(ref):
		_flash(I18n.f("Repaired  -%s G", [I18n.num(cost)]), UiKit.GOOD)
	else:
		_flash(I18n.t("Not enough gold"), UiKit.BAD)

func _on_repair_all() -> void:
	if game == null or _tab != Tab.REPAIR:
		return
	# repair_all 把"没有要修的"和"钱不够"都返回 0: 先分开, 不然什么都没修的时候报的是钱不够
	if game.player.inventory.repair_costs() <= 0:
		_flash(I18n.t("Nothing to repair"), UiKit.TEXT)
		return
	var paid: int = game.player.inventory.repair_all()
	if paid > 0:
		_flash(I18n.f("Repaired all  -%s G", [I18n.num(paid)]), UiKit.GOOD)
	else:
		_flash(I18n.t("Not enough gold"), UiKit.BAD)

## 这一格装备这一步用不用保护券(任务 84): 开关开着、这一步有用券的写法(会碎的那种)、身上有它这一套(强化 / 增幅)的券
func _ticket_for(stack: ItemStack) -> bool:
	var kind := GearDB.kind_of(stack)
	return use_ticket and GearDB.step_ticket(stack.def.slot, stack.plus, kind) and game.player.inventory.ticket_count(kind) > 0

## 开关按了一下: 翻过来, 货单的提示框按新的状态重写
func _on_ticket_pressed() -> void:
	use_ticket = not use_ticket
	_refresh()

## 强化页: 强化 ref 那一格的装备(增幅的装备是增幅, 任务 84)。按这一件自己那一张表、不用券会损坏的那一步先弹确认框——用着券的时候也问一声(失败了要用掉一张券)
func _reinforce(ref: Inventory.Ref) -> void:
	var stack: ItemStack = game.player.inventory.stack_at(ref)
	if stack == null:
		return
	var ticket := _ticket_for(stack)
	var plain := GearDB.enhance_step(stack.def.slot, stack.plus, false, GearDB.kind_of(stack))
	if not plain.is_empty() and int(plain["fail"]) == GearDB.Fail.BREAK:
		if stack.favorite and not ticket:
			_flash(I18n.t("Remove the favorite first or use a protection ticket."),UiKit.BAD)
			return
		_ask(ASK_REINFORCE, ref, stack, ticket)
		return
	_reinforce_now(ref, ticket)

func _reinforce_now(ref: Inventory.Ref, ticket := false) -> void:
	var inv := game.player.inventory
	var stack: ItemStack = inv.stack_at(ref)
	var amplified := stack != null and stack.amplified()
	if stack != null and stack.favorite and not ticket:
		var step := GearDB.enhance_step(stack.def.slot,stack.plus,false,GearDB.kind_of(stack))
		if not step.is_empty() and step.fail == GearDB.Fail.BREAK:
			_flash(I18n.t("Remove the favorite first or use a protection ticket."),UiKit.BAD)
			return
	var r := inv.enhance(ref, null, ticket)
	match int(r["result"]):
		Inventory.Forge.OK:
			_flash(I18n.f("Amplified  +%d", [int(r["plus"])]) if amplified else I18n.f("Reinforced  +%d", [int(r["plus"])]), UiKit.GOOD)
		Inventory.Forge.FAILED:
			# 用掉了保护券的失败多写一句(任务 84)
			_flash(I18n.f("Amplify failed  +%d  ·  protection ticket used" if amplified else "Reinforce failed  +%d  ·  protection ticket used", [int(r["plus"])]), UiKit.BAD) if bool(r.get("ticket", false)) \
				else _flash(I18n.f("Amplify failed  +%d" if amplified else "Reinforce failed  +%d", [int(r["plus"])]), UiKit.BAD)
		Inventory.Forge.BROKEN:
			_flash(I18n.t("Amplify failed  ·  the item was destroyed" if amplified else "Reinforce failed  ·  the item was destroyed"), UiKit.BAD)
		Inventory.Forge.NO_TICKET:
			_flash(I18n.t("No protection ticket"), UiKit.BAD)
		Inventory.Forge.NO_GOLD:
			_flash(I18n.t("Not enough gold"), UiKit.BAD)
		Inventory.Forge.NO_MATERIAL:
			var lack := _lacking(stack) if stack != null else null
			_flash(I18n.f("Not enough %s", [I18n.t(lack.display_name if lack != null else "")]), UiKit.BAD)

## 分解页: 拆 ref 那一格的装备。稀有及以上先弹确认框
func _disassemble(ref: Inventory.Ref) -> void:
	var stack: ItemStack = game.player.inventory.stack_at(ref)
	if stack == null:
		return
	if stack.favorite:
		_flash(I18n.t(BatchSalvage.FAVORITE),UiKit.BAD)
		return
	if ItemDB.rarity_rank(stack.def.rarity) >= ItemDB.RANK_RARE:
		_ask(ASK_DISASSEMBLE, ref, stack)
		return
	_disassemble_now(ref)

func _disassemble_now(ref: Inventory.Ref) -> void:
	var piece := game.player.inventory.stack_at(ref)
	if piece == null or piece.favorite:
		_flash(I18n.t(BatchSalvage.FAVORITE),UiKit.BAD)
		return
	var r := game.player.inventory.disassemble(ref)
	match int(r["result"]):
		Inventory.Forge.OK:
			_flash(I18n.f("Disassembled  ·  got %s", [_got_text(r["got"])]), UiKit.GOOD)
		Inventory.Forge.NO_ROOM:
			_flash(I18n.t("Not enough room in the inventory"), UiKit.BAD)

# ---------------------------------------------------------------- 随机词条的转换(任务 85)
func _affix_actions(piece: ItemStack) -> String:
	return I18n.t("Weave / Refine" if piece.def.rarity == "uncommon" else "Extract / Transfer")

## 战斗方案只认同一件装备。浏览时不补 uid，也不要求其余装备齐全或方案当前能用。
func _kit_gear(piece: ItemStack) -> bool:
	return BatchSalvage.in_setup(game.player,piece)

func _work_affixes(ref: Inventory.Ref, piece: ItemStack) -> void:
	if _inventory_busy():
		return
	var inv := game.player.inventory
	if inv.stack_at(ref) != piece or not AffixForge.eligible(piece):
		_flash(I18n.t("Choose blue or purple gear with affixes."), UiKit.BAD)
		return
	_hide_tooltip()
	_affix_panel.open(inv, ref, game.player.class_id, _kit_gear(piece))
	_sync_pin()

func _sync_affix_panel() -> void:
	_salvage_panel.sync()
	if not _affix_panel.visible or game == null:
		return
	_affix_panel.protected_piece = _kit_gear(_affix_panel._piece)
	_affix_panel.sync()

## 转换页里点了一行: 列表里点一件 = 进入它的词条; 进到某一件之后点头一行 = 回到列表, 点某一条 = 锁上 / 解开, 点最后那一行 = 转换
func _reroll_clicked(index: int) -> void:
	var target = _targets[index]
	if target is Inventory.Ref:
		_reroll_piece = target
		_scroll.scroll_vertical = 0
		_refresh()
		return
	var inv := game.player.inventory
	var stack: ItemStack = inv.stack_at(_reroll_piece)
	if stack == null:
		_reroll_piece = null   # 这一件没了: 回到列表
		_refresh()
		return
	match str((target as Dictionary).get("kind", "")):
		"back":
			_reroll_piece = null
			_refresh()
		"line":
			var i := int((target as Dictionary)["index"])
			if i < stack.affixes.size():
				inv.set_affix_lock(_reroll_piece, i, not bool(stack.affixes[i].get("locked", false)))
		"go":
			_reroll_now()

## 转换正看着的这一件(Inventory.reroll_affixes): 没锁的每条换一条新的, 锁着的不动; 状态行写换了几条、花了多少 / 为什么没换成
func _reroll_now() -> void:
	var inv := game.player.inventory
	var stack := inv.stack_at(_reroll_piece)
	var cost := GearDB.affix_reroll_cost(stack.def) if stack != null else {"gold": 0, "materials": {}}
	var r := inv.reroll_affixes(_reroll_piece)
	match int(r["result"]):
		Inventory.Forge.OK:
			var n := int(r["changed"])
			_flash(I18n.n("Rerolled  ·  %d line changed  ·  -%s G", "Rerolled  ·  %d lines changed  ·  -%s G", n, [n, I18n.num(int(cost["gold"]))]), UiKit.GOOD)
		Inventory.Forge.NO_GOLD:
			_flash(I18n.t("Not enough gold"), UiKit.BAD)
		Inventory.Forge.NO_MATERIAL:
			var lack := _lacking_of(cost["materials"])
			_flash(I18n.f("Not enough %s", [I18n.t(lack.display_name if lack != null else "")]), UiKit.BAD)
		_:
			_flash(I18n.t("Nothing to reroll"), UiKit.BAD)

## 一件装备的词条写成货单里名字后面的小字: "2 lines  ·  1 locked"(没锁着的不写后半句)
func _lines_text(stack: ItemStack) -> String:
	if GearDB.can_roll_blank(stack):
		return I18n.t("Roll first affixes")
	var text := I18n.n("%d line", "%d lines", stack.affixes.size(), [stack.affixes.size()])
	if stack.quality > 0:
		text += "  ·  " + I18n.f("Base quality %d%%", [stack.quality])
	if stack.locked_affixes() > 0:
		text += "  ·  " + I18n.f("%d locked", [stack.locked_affixes()])
	return text

## 转换页的第二级——选中的这一件的词条: 头一行是这一件(点它回到列表), 往下一条一行(点一下锁上 / 解开; 能锁的条数满了, 还没锁的几行不写 Lock),
## 最后是转换那一行(右边是花费; 付不起 / 没有能换的行是买不起的样子)
func _add_reroll_rows(inv: Inventory, piece: ItemStack) -> void:
	var top := _add_row(piece.def, 1, 0, {"kind": "back"}, piece)
	top.note = _lines_text(piece)
	top.right = I18n.t("Back")
	var first := GearDB.can_roll_blank(piece)
	if first:
		top.note = _roll_range(piece.def)
	var can_lock := piece.locked_affixes() < GearDB.affix_lock_limit(piece)
	for i in piece.affixes.size():
		var line: Dictionary = piece.affixes[i]
		var row_view := _add_row(piece.def, 1, 0, {"kind": "line", "index": i}, piece)
		row_view.icon = false
		row_view.label = GearDB.affix_caption(line, piece.def, game.player.class_id)
		row_view.name_tint = UiKit.KEY if GearDB.affix_perfect(line, piece.def) else UiKit.AFFIX
		var held := bool(line.get("locked", false))
		row_view.note = I18n.t("locked") if held else ""
		row_view.right = (I18n.t("Unlock") if held else I18n.t("Lock")) if held or can_lock else "—"
	var free := piece.affixes.size() - piece.locked_affixes()
	var cost := GearDB.affix_reroll_cost(piece.def)
	var go := _add_row(piece.def, 1, 0, {"kind": "go"}, piece)
	go.icon = false
	go.label = I18n.t("Roll first affixes") if first else I18n.t("Reroll the unlocked lines")
	if _sign != null:
		go.name_tint = BattleTrim.BRIGHT
	if first:
		if ItemStack.can_roll_quality(piece.def):
			go.note = I18n.t("Random base quality may lower base stats.")
			go.note_bad = true
	else:
		go.note = I18n.n("%d of %d line", "%d of %d lines", free, [free, piece.affixes.size()])
	go.right = _cost_text(cost)
	go.too_dear = (not first and free <= 0) or not inv.can_afford(cost)

## 同一份范围用于商店的模板预览和铁匠铺首次开词条，绝不构造随机成品。
func _roll_range(item: ItemDef) -> String:
	var bounds := GearDB.line_range(item)
	var count := str(bounds.x) if bounds.x == bounds.y else "%d–%d" % [bounds.x, bounds.y]
	var parts: PackedStringArray = []
	if ItemStack.can_roll_quality(item):
		parts.append(I18n.f("Base quality %d–%d%%", [ItemStack.QUALITY_MIN, ItemStack.QUALITY_MAX]))
	if WhiteSockets.accepts(item):
		parts.append(I18n.t("3–5 sockets"))
	elif GearDB.signature(item):
		parts.append(EpicMarks.title(item) + "  " + EpicMarks.range_text(item))
	else:
		parts.append(I18n.f("Affixes %s", [count]))
	return "  ·  ".join(parts)

# ---------------------------------------------------------------- 刻印
## 刻印台沿用柜台的确认层。挂起时保存实物、所选搭配和提取提示，不能在确认期间偷换目标。
func _inspect_imprint(stack: ItemStack, hint: String) -> void:
	if _tab == Tab.IMPRINT and not _confirm.visible and items != null:
		items.show_item_tooltip(stack.def,hint,"",stack)

func _ask_imprint(action: String) -> void:
	if shop == null or _tab != Tab.IMPRINT or _confirm.visible or _imprint.selected == null:
		return
	var inv := game.player.inventory
	var stack := _imprint.selected
	var ref := _imprint.ref
	var id := stack.def.id
	var effect := id if action == ImprintPanel.RESTORE else _imprint.effect
	var trigger := id if action == ImprintPanel.RESTORE else _imprint.trigger
	var problem := inv.extract_problem(ref,stack) if action == ImprintPanel.EXTRACT else inv.imprint_problem(ref,stack,effect,trigger)
	if not problem.is_empty():
		_flash(problem, UiKit.BAD)
		return
	_pending_recipe = {"effect":effect, "trigger":trigger, "piece":stack.to_save(), "count":inv.count_of(id), "learned":inv.imprints.has(id)}
	_ask(action,ref,stack)

func _recipe_valid() -> bool:
	if shop == null or _tab != Tab.IMPRINT or _pending_stack == null or _pending == null:
		return false
	var inv := game.player.inventory
	var id := _pending_stack.def.id
	if inv.stack_at(_pending) != _pending_stack or _pending_stack.to_save() != _pending_recipe.piece:
		return false
	if _pending_kind == ImprintPanel.EXTRACT:
		return inv.count_of(id) == _pending_recipe.count and inv.imprints.has(id) == _pending_recipe.learned and inv.extract_problem(_pending,_pending_stack).is_empty()
	return inv.imprint_problem(_pending,_pending_stack,_pending_recipe.effect,_pending_recipe.trigger).is_empty()

func _write_imprint_confirm() -> void:
	var stack := _pending_stack
	var extract := _pending_kind == ImprintPanel.EXTRACT
	_confirm_name.text = stack.prefix() + GearDB.rolled_name(stack)
	_confirm_name.add_theme_color_override("font_color",ItemDB.rarity_color(stack.def.rarity))
	var quote := ""
	var body := ""
	if extract:
		var known: bool = _pending_recipe.learned
		_confirm_title.text = I18n.t("Trade this duplicate?" if known else "Extract the original imprint?")
		_confirm_yes.text = I18n.t("Trade in" if known else "Extract")
		quote = I18n.f("Bag %d", [_pending.index+1])
		if _pending_recipe.count == 1:
			body = I18n.t("This is your last copy.")+"\n"
		body += I18n.t("This item will be destroyed with all upgrades and affixes.")+"\n"
		body += I18n.f("Already recorded. Receive only %d hunt seals." if known else "Record its original effect and trigger and receive %d hunt seals.",[ImprintDB.seals()])
	else:
		var effect: String = _pending_recipe.effect
		var trigger: String = _pending_recipe.trigger
		var price := ImprintDB.price(stack,effect,trigger)
		_confirm_title.text = I18n.t("Restore the original imprint?" if price == 0 else "Apply this imprint?")
		_confirm_yes.text = I18n.t("Restore · Free" if price == 0 else "Imprint")
		quote = I18n.f("Cost  %s",["%s G" % I18n.num(price)])
		body = ImprintDB.describe(effect,trigger)
	_confirm_hint.add_theme_color_override("font_color",Color("ff9982") if extract else WardrobeTrim.TEXT)
	if _confirm_icon == null:
		_confirm_hint.text = quote+"\n"+body
	else:
		_confirm_icon.texture = RealmArt.item_icon(stack.def)
		_confirm_quote.text = quote
		_confirm_hint.text = body

func _imprint_now(action: String, ref: Inventory.Ref, stack: ItemStack, recipe: Dictionary) -> void:
	var inv := game.player.inventory
	if action == ImprintPanel.EXTRACT:
		if inv.extract_imprint(ref,stack):
			_flash(I18n.f("Duplicate traded · +%d hunt seals" if recipe.learned else "Imprint recorded · +%d hunt seals",[ImprintDB.seals()]),UiKit.GOOD)
			return
	elif inv.apply_imprint(ref,stack,recipe.effect,recipe.trigger):
		_flash(I18n.t("Original imprint restored" if action == ImprintPanel.RESTORE else "Imprint applied"),UiKit.GOOD)
		return
	_flash(I18n.t("The item changed. Select it again."),UiKit.BAD)

# ---------------------------------------------------------------- 确认框
## 弹确认框: kind 是要办的哪一种事(ASK_*), ref 是东西在哪一格, stack 是写着的那一件(还在格子里, 确认了才办)。
## 字按事的种类写(见 _write_confirm)
func _ask(kind: String, ref: Inventory.Ref, stack: ItemStack, ticket := false) -> void:
	_hide_tooltip()
	_pending_kind = kind
	_pending = ref
	_pending_stack = stack
	_pending_ticket = ticket
	_write_confirm()
	_confirm.visible = true
	_sync_pin()   # 确认框开着: 这个界面钉在最前面(它的压暗在所有窗口上面)

## 确认框的字(按要办的哪一种事): 标题、东西的名字(稀有度的颜色; 强化过的带等级)、说明、确认按钮
func _write_confirm() -> void:
	var stack := _pending_stack
	if stack == null:
		return
	if not _pending_recipe.is_empty():
		_write_imprint_confirm()
		return
	var def := stack.def
	var clipped := _pending_kind == ASK_SELL and game.player.inventory.gold + Inventory.sale_total(stack) > ShopDB.gold_max()
	if _confirm_icon != null:
		_confirm_icon.texture = RealmArt.item_icon(def)
		var line := ""
		match _pending_kind:
			ASK_REINFORCE:
				var cost := GearDB.enhance_cost(def, stack.plus, GearDB.kind_of(stack))
				line = I18n.f("Cost  %s", [_cost_text(cost)])
			ASK_DISASSEMBLE:
				line = I18n.f("Gives  %s", [_range_text(GearDB.disassemble_outputs(def))])
			_:
				line = I18n.f("Sell price  %s G", [I18n.num(Inventory.sale_total(stack))])
		if clipped:
			line = I18n.f("Gold limit   ·   you receive %s G", [I18n.num(ShopDB.gold_max() - game.player.inventory.gold)])
		_confirm_quote.text = line
	_confirm_name.text = stack.prefix() + GearDB.rolled_name(stack)
	_confirm_name.add_theme_color_override("font_color", ItemDB.rarity_color(def.rarity))
	match _pending_kind:
		ASK_REINFORCE:
			# 增幅的装备问的是增幅(任务 84); 用着保护券的时候说明换成"失败了退回 +0、用掉一张券"
			var amplified := stack.amplified()
			_confirm_title.text = I18n.t("Amplify this item?" if amplified else "Reinforce this item?")
			var rate := roundi(GearDB.enhance_chance(def.slot, stack.plus, def.rarity, GearDB.kind_of(stack)))
			_confirm_hint.text = I18n.f("Success rate %d%%. If it fails, the item drops to +0 and a protection ticket is used up.", [rate]) if _pending_ticket \
				else I18n.f("Success rate %d%%. If it fails, the item is destroyed.", [rate])
			_confirm_yes.text = I18n.t("Amplify" if amplified else "Reinforce")
		ASK_DISASSEMBLE:
			_confirm_title.text = I18n.t("Disassemble this item?")
			_confirm_hint.text = I18n.t("It is taken apart for materials. This cannot be undone.")
			_confirm_yes.text = I18n.t("Disassemble")
		_:
			_confirm_title.text = I18n.t("Sell this item?")
			_confirm_hint.text = I18n.f("You get %s G for it. You can buy it back at this shop.", [I18n.num(Inventory.sale_total(stack))])
			_confirm_yes.text = I18n.t("Sell")

	if _confirm_icon != null:
		if clipped:
			_confirm_hint.text = I18n.t("Excess gold will be lost. Buyback costs the full price.")
		var risk := clipped or _pending_kind == ASK_DISASSEMBLE or (_pending_kind == ASK_REINFORCE and not _pending_ticket)
		_confirm_hint.add_theme_color_override("font_color", Color("ff9982") if risk else WardrobeTrim.TEXT)
		if _pending_kind == ASK_REINFORCE:
			_confirm_name.text += "   →   +%d" % (stack.plus + 1)

## 确认框: 不办了, 东西留在原来的格子里
func cancel_confirm() -> void:
	_confirm.visible = false
	_pending = null
	_pending_kind = ""
	_pending_stack = null
	_pending_ticket = false
	_pending_recipe = {}
	_sync_pin()

## 确认框的确认: 真的办。确认的时候那一格里换了别的东西(比如按数字键把药水喝了、刚被强化过了)就不办
func _confirm_go() -> void:
	var recipe := _pending_recipe
	if not recipe.is_empty() and not _recipe_valid():
		cancel_confirm()
		_flash(I18n.t("The item changed. Select it again."),UiKit.BAD)
		return
	var ref := _pending
	var kind := _pending_kind
	var stack := _pending_stack
	var ticket := _pending_ticket   # 先记下来: cancel_confirm 会把它清掉
	cancel_confirm()
	if ref == null or game == null or shop == null or stack == null:
		return
	if game.player.inventory.stack_at(ref) != stack:
		return
	if not recipe.is_empty():
		_imprint_now(kind,ref,stack,recipe)
		return
	match kind:
		ASK_REINFORCE:
			_reinforce_now(ref, ticket)
		ASK_DISASSEMBLE:
			_disassemble_now(ref)
		ASK_SELL:
			_sell_now(ref, stack)

func _open_salvage() -> void:
	if shop == null or not _window.visible or _tab != Tab.DISASSEMBLE or _modal_open() or _inventory_busy():
		return
	_query.release_focus()
	_hide_tooltip()
	_salvage_panel.open(game)
	_sync_pin()

func _close_workshops() -> void:
	_salvage_panel.close()
	_socket_panel.close()
	_affix_panel.close()

func _modal_open() -> bool:
	return _confirm.visible or _socket_panel.visible or _affix_panel.visible or _salvage_panel.visible

## 确认框或工坊开着的时候这个界面钉在最前面(它的压暗要盖住所有窗口, 别的窗口提不上去), 关了就解开。见 UiWindow.pin
func _sync_pin() -> void:
	UiWindow.pin(UiWindow.find("shop"), _modal_open())

# ---------------------------------------------------------------- 刷新
## 刻印台比货单高。切页后按新内容收紧窗口；若玩家拖过，沿用玩家选择的贴角和偏移。
func _fit_counter() -> void:
	var corner := Vector2(_window.anchor_left, _window.anchor_top)
	var pinned := _window.position + _window.size * corner
	_window.reset_size()
	if _dock.is_home():
		var bottom := 20.0 if _imprint.visible else UiKit.WINDOW_BOTTOM
		pinned.y = _window.get_viewport_rect().size.y - bottom
	_window.position = pinned - _window.size * corner

## 换了页 / 物品栏 / 金币变了: 标题、身上的金币、货单、操作提示都重写一遍(只在开着的时候)
func _refresh() -> void:
	if shop == null or not _window.visible or game == null:
		return
	_socket_panel.sync()
	_sync_affix_panel()
	_gold.text = "%s G" % I18n.num(game.player.inventory.gold)
	if _sign != null:
		_sign.choose(shop.id)
	_title.text = I18n.t(shop.display_name)
	for i in _tab_buttons.size():
		_tab_buttons[i].set_pressed_no_signal(_tab_ids[i] == _tab)
	if not _pending_recipe.is_empty() and not _recipe_valid():
		cancel_confirm()
		_flash(I18n.t("The item changed. Select it again."),UiKit.BAD)
	var was_browsing := _browser.visible
	var page_refs := _page_refs(game.player.inventory)
	var was_imprint := _imprint.visible
	_imprint.visible = _tab == Tab.IMPRINT
	_scroll.visible = not _imprint.visible
	if _imprint.visible:
		_hide_tooltip()
		_clear_rows()
		_imprint.refresh(game.player.inventory,page_refs)
	else:
		_rebuild_rows(page_refs)
	if was_imprint != _imprint.visible or was_browsing != _browser.visible:
		_fit_counter.call_deferred()
	_hint.text = _hint_for(_tab)
	_batch_button.visible = _tab == Tab.DISASSEMBLE
	_batch_button.text = I18n.t("Batch salvage")
	_repair_all.visible = _tab == Tab.REPAIR
	# 用保护券的开关(强化页才有): 身上强化的 / 增幅的券一张都没有的时候是灰的
	_ticket.visible = _tab == Tab.ENHANCE
	if _ticket.visible:
		var held: int = game.player.inventory.ticket_count(GearDB.Kind.ENHANCE) + game.player.inventory.ticket_count(GearDB.Kind.AMPLIFY)
		_ticket.text = I18n.f("Protection tickets: %s", [I18n.t("ON") if use_ticket else I18n.t("OFF")])
		_ticket.disabled = held <= 0
	if _repair_all.visible:
		var total: int = game.player.inventory.repair_costs()
		_repair_all.text = I18n.f("Repair all  -%s G", [I18n.num(total)]) if total > 0 else I18n.t("Repair all")
		_repair_all.disabled = total <= 0   # 没有要修的: 灰着(以前点下去报的是 Not enough gold)

	_receipt()

## 这一页的操作提示(已翻译)。卖的那一页: 设置里开着"卖稀有及以上先确认"才写这一句(Settings 的 confirm_sell);
## 转换页(任务 85)看在哪一级: 列表里 / 某一件的词条里
func _hint_for(tab: int) -> String:
	match tab:
		Tab.IMPRINT:
			return I18n.t("Extraction consumes bag gear. Worn gear can be imprinted.")
		Tab.SELL:
			if Settings.option("confirm_sell"):
				return I18n.t("Click: sell the whole stack      rare or better asks first")
			return I18n.t("Click: sell the whole stack")
		Tab.BUYBACK:
			return I18n.t("Click: buy it back")
		Tab.REPAIR:
			return I18n.t("Click: repair it      Repair all: every worn piece")
		Tab.ENHANCE:
			return I18n.t("Click: reinforce      gold and materials are spent whether it succeeds or fails")
		Tab.DISASSEMBLE:
			return I18n.t("Click: disassemble      rare or better asks first")
		Tab.REROLL:
			if _reroll_piece == null:
				return I18n.t("Click: pick a piece of gear")
			var piece := game.player.inventory.stack_at(_reroll_piece)
			if piece != null and piece.epic_roll > 0:
				return I18n.t("Fixed affixes  ·  Only the two supporting values can be reforged.")
			if piece != null and GearDB.can_roll_blank(piece):
				return I18n.t("Random base quality may lower base stats.") if ItemStack.can_roll_quality(piece.def) else I18n.t("Roll first affixes")
			return I18n.t("Click a line: lock / unlock it      Reroll: the unlocked lines change at random")
	return I18n.f("Click: buy 1      Shift + click: buy %d", [BATCH])

## 货单为空时那一句
func _empty_text() -> String:
	match _tab:
		Tab.IMPRINT:
			return I18n.t("No boss gear yet")
		Tab.SELL:
			return I18n.t("Nothing to sell")
		Tab.BUYBACK:
			return I18n.t("Nothing sold yet")
		Tab.REPAIR:
			return I18n.t("Nothing to repair")
		Tab.ENHANCE:
			return I18n.t("Nothing to reinforce")
		Tab.DISASSEMBLE:
			return I18n.t("Nothing to disassemble")
	return I18n.t("Nothing to reroll")

func _clear_rows() -> void:
	for child in _rows_box.get_children():
		_rows_box.remove_child(child)
		child.queue_free()
	_rows.clear()
	_targets.clear()

## 货单: 按现在这一页把行建出来; 一行都没有时写一句
## 物品服务页只实例化当前一页。先按业务条件筛选，再将搜索结果映射回真实装备对象。
func _build_browser(box: VBoxContainer) -> void:
	_browser.visible = false
	box.add_child(_browser)
	_query.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_query.add_theme_font_override("font",UiKit.font())
	_query.add_theme_font_size_override("font_size",14)
	_query.clear_button_enabled = true
	_query.text_changed.connect(func(_text: String) -> void: _change_page(0))
	_query.text_submitted.connect(func(_text: String) -> void: _query.release_focus())
	_browser.add_child(_query)
	for i in 5:
		if i == 2:
			_pager.custom_minimum_size.x = 72
			_pager.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_browser.add_child(_pager)
			continue
		var button := UiKit.button(["«","‹","","›","»"][i])
		WardrobeTrim.button(button)
		button.custom_minimum_size.x = 35
		button.pressed.connect(_navigate.bind(i))
		_browser.add_child(button)
		_arrows.append(button)

func _navigate(which: int) -> void:
	_change_page([0,_page-1,0,_page+1,_end][which])

func _change_page(page: int) -> void:
	if _modal_open() or not _window.visible:
		return
	_page = clampi(page,0,_end)
	_scroll.scroll_vertical = 0
	_browsing = true
	_refresh()
	_browsing = false

func _eligible(inv: Inventory, stack: ItemStack) -> bool:
	if stack == null:
		return false
	match _tab:
		Tab.SELL: return not stack.favorite and ShopDB.sell_price(stack.def) > 0
		Tab.REPAIR: return inv.repair_cost(stack) > 0
		Tab.ENHANCE:
			return GearDB.can_enhance(stack.def) and stack.plus < GearDB.max_plus(stack.def.slot,GearDB.kind_of(stack))
		Tab.DISASSEMBLE: return not stack.favorite and GearDB.can_disassemble(stack.def) and not WhiteSockets.occupied(stack)
		Tab.IMPRINT: return ImprintDB.is_trophy(stack)
		Tab.REROLL: return (not stack.affixes.is_empty() and not stack.legacy_roll) or GearDB.can_roll_blank(stack)
	return false

func _collect_offers(inv: Inventory) -> Array[Inventory.Ref]:
	var refs: Array[Inventory.Ref] = []
	var blanks: Array[Inventory.Ref] = []
	if _tab == Tab.SELL:
		for t in ItemDB.tabs():
			var tab: String = t.id
			for i in inv.cell_count(tab):
				if _eligible(inv,inv.bag[tab][i]):
					refs.append(Inventory.Ref.bag(tab,i))
		for i in Inventory.QUICK_SIZE:
			if _eligible(inv,inv.quick[i]):
				refs.append(Inventory.Ref.quick(i))
	else:
		for ref in inv.equipment_refs(_tab == Tab.DISASSEMBLE):
			var piece := inv.stack_at(ref)
			if not _eligible(inv,piece):
				continue
			if _tab == Tab.REROLL and piece.affixes.is_empty():
				blanks.append(ref)
			else:
				refs.append(ref)
	refs.append_array(blanks)
	return refs

func _page_refs(inv: Inventory) -> Array[Inventory.Ref]:
	_searched = _query.text
	var refs: Array[Inventory.Ref] = []
	if _tab in [Tab.BUY,Tab.BUYBACK] or (_tab == Tab.REROLL and _reroll_piece != null and _eligible(inv,inv.stack_at(_reroll_piece))):
		_browser.hide()
		return refs
	# 只有翻页 / 改搜索词可复用候选。交易、加工、切换服务和重新开店均重算。
	if _browsing and _offers_tab == _tab and inv.revision == _offers_revision:
		refs = _offers
	else:
		refs = _collect_offers(inv)
		_offers = refs
		_offers_tab = _tab
		_offers_revision = inv.revision
	if refs.size() <= Inventory.PAGE_SIZE and _query.text.is_empty():
		_browser.hide()
		_page = 0
		return refs
	_browser.show()
	_query.placeholder_text = I18n.t("Search shop items")
	if not _query.text.is_empty():
		var allowed := {}
		for tab: String in inv.bag:
			if _tab != Tab.SELL and tab != "equipment":
				continue
			if not _indices.has(tab):
				_indices[tab] = BagIndex.new()
			var index: BagIndex = _indices[tab]
			var matches := {}
			for i in index.find(inv,tab,_query.text,game.player.class_id):
				matches[i] = true
			allowed[tab] = matches
		var visible_refs: Array[Inventory.Ref] = []
		for ref in refs:
			if ref.container == Inventory.Ref.BAG:
				if allowed[ref.tab].has(ref.index):
					visible_refs.append(ref)
			elif (_indices.equipment as BagIndex).matches(inv.stack_at(ref),_query.text):
				visible_refs.append(ref)
		refs = visible_refs
	_end = maxi(0,ceili(float(refs.size())/Inventory.PAGE_SIZE)-1)
	_page = mini(_page,_end)
	_pager.text = "%d / %d" % [_page+1,_end+1]
	for i in _arrows.size():
		_arrows[i].disabled = _page == (0 if i <= 1 else _end)
	return refs.slice(_page*Inventory.PAGE_SIZE,(_page+1)*Inventory.PAGE_SIZE)

func _rebuild_rows(page_refs: Array[Inventory.Ref]) -> void:
	_hide_tooltip()
	_clear_rows()
	var inv := game.player.inventory
	match _tab:
		Tab.BUY:
			for i in shop.goods.size():
				var row_view := _add_row(shop.item(i), 1, int(shop.goods[i]["price"]), i)
				row_view.too_dear = int(shop.goods[i]["price"]) > inv.gold   # 钱不够: 单价写成红的
		Tab.SELL:
			for ref in page_refs:
				_add_sell_row(inv,ref)
		Tab.BUYBACK:
			var list: Array = inv.buyback_of(shop.id)
			for i in list.size():
				var sold := ItemStack.from_save(list[i])
				if sold.def != null:
					_add_row(sold.def, sold.count, int(list[i]["total"]), i, sold)
		Tab.REPAIR:
			for ref in page_refs:
				var stack := inv.stack_at(ref)
				var cost := inv.repair_cost(stack)
				var row_view := _add_row(stack.def, 1, cost, ref, stack)
				row_view.note = "%d/%d" % [stack.durability_shown(), stack.def.durability]
				row_view.note_bad = stack.is_broken()
				row_view.too_dear = cost > inv.gold
		Tab.ENHANCE:
			for ref in page_refs:
				var stack := inv.stack_at(ref)
				var kind := GearDB.kind_of(stack)
				var cost := GearDB.enhance_cost(stack.def, stack.plus, kind)
				var row_view := _add_row(stack.def, 1, 0, ref, stack)
				row_view.note = "→ +%d" % (stack.plus + 1) if kind == GearDB.Kind.ENHANCE else "→ +%d  ·  %s" % [stack.plus + 1, I18n.t("Amplify")]
				row_view.right = "%d%%  ·  %s" % [roundi(GearDB.enhance_chance(stack.def.slot, stack.plus, stack.def.rarity, kind)), _cost_text(cost)]
				row_view.too_dear = not inv.can_afford(cost)
		Tab.DISASSEMBLE:
			for ref in page_refs:
				var stack := inv.stack_at(ref)
				var row_view := _add_row(stack.def, 1, 0, ref, stack)
				row_view.right = "→ " + _range_text(GearDB.disassemble_outputs(stack.def))
		Tab.REROLL:
			# 已有词条的装备优先，尚未开词条的旧件放在后面。
			var piece: ItemStack = inv.stack_at(_reroll_piece) if _reroll_piece != null else null
			if piece != null and (piece.legacy_roll or piece.affixes.is_empty() and not GearDB.can_roll_blank(piece)):
				piece = null
			if piece == null:
				_reroll_piece = null
				for ref in page_refs:
					var stack := inv.stack_at(ref)
					var cost := GearDB.affix_reroll_cost(stack.def)
					var row_view := _add_row(stack.def, 1, 0, ref, stack)
					row_view.note = _lines_text(stack)
					row_view.right = _cost_text(cost)
					row_view.too_dear = not inv.can_afford(cost)
			else:
				_add_reroll_rows(inv, piece)
	if _sign != null:
		for row_view in _rows:
			_prepare_row(row_view)
		var visible_rows := CounterTrim.ROWS - int(_browser.visible)
		_scroll.custom_minimum_size.y = CounterTrim.HEIGHT * visible_rows + 3 * (visible_rows - 1)
		if _rows.size() <= CounterTrim.ROWS - 2:
			var gap := _scroll.custom_minimum_size.y - _rows.size() * (CounterTrim.HEIGHT + 3)
			_rows_box.add_child(CounterTrim.Endmark.new(gap, _empty_text() if _rows.is_empty() else ""))
		return
	# 列表按行数长高, 最多 ROWS_SHOWN 行
	_scroll.custom_minimum_size.y = GoodsRow.HEIGHT * float(mini(ROWS_SHOWN, maxi(_rows.size(), 1))) + 3.0 * float(maxi(mini(_rows.size(), ROWS_SHOWN) - 1, 0))
	if _rows.is_empty():
		UiKit.label(_empty_text(), UiKit.HINT, 13, _rows_box)

## 加工和镶嵌共用同一层返回键，先于商店和背包处理。Shift 沿用鼠标事件带的修饰状态。只重绘报价，不重建滚动列表，也不向存档写入任何东西。
func _input(event: InputEvent) -> void:
	if _salvage_panel.visible:
		if event.is_action_pressed("ui_cancel") or (not _salvage_panel.searching() and event.is_action_pressed("toggle_inventory")):
			_salvage_panel.cancel()
			get_viewport().set_input_as_handled()
		return
	if _query.has_focus() and event.is_action_pressed("ui_cancel"):
		_query.release_focus()
		get_viewport().set_input_as_handled()
		return
	if _socket_panel.visible or _affix_panel.visible:
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("toggle_inventory"):
			if _affix_panel.visible:
				_affix_panel.cancel()
			else:
				_socket_panel.cancel()
			get_viewport().set_input_as_handled()
		return
	if _sign == null or not _window.visible or not event is InputEventWithModifiers:
		return
	if _bulk == event.shift_pressed:
		return
	_bulk = event.shift_pressed
	if _tab == Tab.BUY:
		for row_view in _rows:
			_prepare_row(row_view)
			if row_view.hovered:
				_on_row_hover(row_view, true)

func _prepare_row(row_view: GoodsRow) -> void:
	var inv := game.player.inventory
	var item := row_view.def
	var stack := row_view.stack
	var offer := CounterTrim.Line.new()
	offer.amount = row_view.right_text()
	offer.blocked = row_view.too_dear
	offer.detail_tint = UiKit.BAD if row_view.note_bad else CounterTrim.MUTED
	var cost := {}
	var funds := true
	var equipped: bool = stack != null and inv.equipped.get(item.slot) == stack
	match _tab:
		Tab.BUY, Tab.SELL, Tab.BUYBACK:
			offer.credit = _tab == Tab.SELL
			offer.batch = (BATCH if _bulk else 1) if _tab == Tab.BUY else row_view.count
			offer.total = row_view.price * (offer.batch if _tab == Tab.BUY else 1)
			offer.blocked = not offer.credit and offer.total > inv.gold
			if item.type == ItemDef.Type.EQUIPMENT:
				offer.description = "Lv.%d   ·   %s" % [item.level, I18n.t(ItemDB.slot_name(item.slot))]
				if stack != null and stack.quality > 0:
					offer.description += "  ·  " + I18n.f("Base quality %d%%", [stack.quality])
			elif not item.effect.is_empty():
				offer.description = ItemDB.describe_effect(item.effect)
			else:
				offer.description = ItemDB.type_name(item)
			offer.marker = I18n.f("Owned  %s", [I18n.num(inv.count_of(item.id))]) if _tab == Tab.BUY else "× %d" % row_view.count
			if not offer.credit and inv.room_for(item) < offer.batch:
				offer.marker = I18n.t("Inventory full")
				offer.marker_tint = UiKit.BAD
				offer.blocked = true
		Tab.REPAIR:
			offer.marker = row_view.note
			offer.wear = float(stack.durability_shown()) / maxi(1, item.durability)
			offer.marker_tint = UiKit.BAD if stack.is_broken() else (CounterTrim.AMBER if offer.wear < 0.5 else CounterTrim.SAGE)
			offer.description = I18n.t("Equipped" if equipped else "Inventory")
			if stack.is_broken():
				offer.description += "   ·   " + I18n.t("Broken")
			offer.total = row_view.price
		Tab.ENHANCE:
			var kind := GearDB.kind_of(stack)
			var chance := GearDB.enhance_chance(item.slot, stack.plus, item.rarity, kind)
			var ticket := _ticket_for(stack)
			var step := GearDB.enhance_step(item.slot, stack.plus, ticket, kind)
			offer.upgrade = row_view.note
			offer.marker = I18n.f("Success rate  %d%%", [roundi(chance)])
			offer.marker_tint = CounterTrim.SAGE if chance >= 100 else CounterTrim.AMBER
			match int(step["fail"]):
				GearDB.Fail.BREAK:
					offer.description = I18n.t("Failure destroys this item")
					offer.detail_tint = UiKit.BAD
				GearDB.Fail.RESET:
					offer.description = I18n.t("Failure resets to +0 and uses a ticket" if ticket else "On failure: back to +0")
					offer.detail_tint = CounterTrim.AMBER
				GearDB.Fail.DROP:
					offer.description = I18n.f("On failure   +%d", [maxi(0, stack.plus - int(step["by"]))])
					offer.detail_tint = CounterTrim.AMBER
			# 先保留失败风险，高强化等级的加工入口仍在悬浮说明里。
			if offer.description.is_empty() and WhiteSockets.can_open(stack):
				offer.description = I18n.t("Shift + click: Base workshop")
			var location := I18n.t("Equipped" if equipped else "Inventory")
			offer.description = location if offer.description.is_empty() else location + "  ·  " + offer.description
			cost = GearDB.enhance_cost(item, stack.plus, kind)
		Tab.DISASSEMBLE:
			funds = false
			offer.description = I18n.t("Confirmation required") if ItemDB.rarity_rank(item.rarity) >= ItemDB.RANK_RARE else I18n.t("Click to dismantle now")
			offer.detail_tint = CounterTrim.AMBER if ItemDB.rarity_rank(item.rarity) >= ItemDB.RANK_RARE else CounterTrim.MUTED
		Tab.REROLL:
			offer.description = row_view.note
			if _reroll_piece == null and AffixForge.eligible(stack):
				offer.marker = _affix_actions(stack)
				offer.marker_tint = ItemDB.rarity_color(item.rarity)
			funds = _reroll_piece == null or row_view.service == "go"
			if funds:
				cost = GearDB.affix_reroll_cost(item)
			elif not row_view.icon:
				offer.description = ""
				offer.accent = CounterTrim.SAGE if row_view.note == "" else BattleTrim.GOLD
	if not cost.is_empty():
		offer.total = cost.gold
		offer.materials = _materials_text(cost.materials)
	if funds:
		offer.coins = _coins
		offer.amount = ("+" if offer.credit else "") + I18n.num(offer.total) + " G"
		var balance := mini(ShopDB.gold_max(), inv.gold + offer.total) if offer.credit else inv.gold - offer.total
		offer.balance = I18n.f("Balance after trade  %s G", [I18n.num(balance)]) if balance >= 0 else I18n.f("Short by  %s G", [I18n.num(-balance)])
		if offer.credit and inv.gold + offer.total > ShopDB.gold_max():
			offer.balance = I18n.f("Gold limit   ·   you receive %s G", [I18n.num(balance - inv.gold)])
			offer.blocked = true
		if offer.blocked and not offer.credit and balance >= 0:
			var lack := _lacking_of(cost.materials) if not cost.is_empty() else null
			offer.balance = I18n.f("Not enough %s", [I18n.t(lack.display_name)]) if lack != null else offer.marker
	row_view.offer = offer
	row_view.queue_redraw()

func _receipt(row_view: GoodsRow = null) -> void:
	if _summary == null:
		return
	_summary.visible = _status_time <= 0 and (_rows.size() > 0 or (_tab == Tab.IMPRINT and _imprint.selected != null))
	_status.visible = _status_time > 0
	if not _summary.visible:
		return
	if _tab == Tab.IMPRINT:
		_summary.text = I18n.t("Checks mark recorded gear. Each row starts with the original imprint.")
		_summary.add_theme_color_override("font_color",CounterTrim.MUTED)
		return
	var message := I18n.f("Entries  %d", [_rows.size()])
	var visible_rows := 7 if _tab == Tab.REROLL and _reroll_piece != null else CounterTrim.ROWS
	if _rows.size() > visible_rows:
		message += "     ·     " + I18n.t("Scroll for more")
	if _tab == Tab.REROLL and _reroll_piece == null:
		message += "     ·     " + I18n.t("Shift + click to craft blue or purple gear")
	var color := CounterTrim.MUTED
	if row_view != null and row_view.offer != null and row_view.offer.balance != "":
		message = row_view.offer.balance
		color = UiKit.BAD if row_view.offer.blocked else CounterTrim.SAGE
	_summary.text = message
	_summary.add_theme_color_override("font_color", color)

## 从 GearDB 的逐级表中取强化后的属性，不掷点、不改装备实例。
func _gain_lines(stack: ItemStack) -> PackedStringArray:
	var lines: PackedStringArray = []
	var next := GearDB.enhance_stats(stack.def.slot, stack.plus + 1)
	var current := stack.enhance_stats()
	for key in next:
		var delta := int(next[key]) - int(current.get(key, 0))
		if delta != 0:
			lines.append(I18n.f("On success  %s %s", [ItemDB.stat_name(key), ItemDB.format_stat(key, delta)]))
	return lines

func _add_sell_row(inv: Inventory, ref: Inventory.Ref) -> void:
	var stack := inv.stack_at(ref)
	# 穿在身上的不列; 商店不收的(定价 0)也不列
	if stack == null or ShopDB.sell_price(stack.def) <= 0:
		return
	_add_row(stack.def, stack.count, Inventory.sale_total(stack), ref, stack)

## stack = 这一格(提示框里带着它的强化等级 / 耐久; 商店的货这种新的不传), note = 名字后面的小字, right = 右边自己写的字(不写是价钱)
func _add_row(def: ItemDef, count: int, price: int, target: Variant, stack: ItemStack = null) -> GoodsRow:
	var row_view := GoodsRow.new()
	row_view.def = def
	if _sign != null:
		row_view.custom_minimum_size.y = CounterTrim.HEIGHT
		row_view.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if target is Dictionary:
			row_view.service = target.get("kind", "")
			if row_view.service == "line":
				# 柜台高度 232，两行装备和操作共 88，六个间距 18，五条均分剩余的 126。
				row_view.custom_minimum_size.y = 25 if stack.affixes.size() >= 5 else 32
	row_view.stack = stack
	row_view.count = count
	row_view.price = price
	row_view.clicked.connect(_on_row_clicked)
	row_view.hover_changed.connect(_on_row_hover)
	_rows_box.add_child(row_view)
	_rows.append(row_view)
	_targets.append(target)
	return row_view

func _on_row_hover(row_view: GoodsRow, over: bool) -> void:
	if items == null or _modal_open():
		return
	_receipt(row_view if over else null)
	if not over:
		items.hide_item_tooltip()
		return
	var index := _rows.find(row_view)
	var extra: PackedStringArray = []
	if _tab == Tab.ENHANCE and index >= 0:
		extra = _reinforce_lines(row_view.stack)
		if WhiteSockets.occupied(row_view.stack):
			extra.append(I18n.t("Remove materials before salvage or risky reinforcement."))
	if _tab == Tab.BUY and row_view.stack == null and GearDB.rolls_on_grant(row_view.def):
		extra.append(I18n.t("Base stats shown. Rolls on purchase"))
		extra.append(_roll_range(row_view.def))
	var preview := row_view.stack
	var compare := _sign != null and _tab in [Tab.BUY, Tab.BUYBACK] and row_view.def.type == ItemDef.Type.EQUIPMENT
	if compare and preview == null:
		preview = ItemStack.new(row_view.def)
		# 展示未掷点商品，不能把白装的默认三孔当作本次购买的结果。
		preview.sockets.clear()
	var hint := _hint_for(_tab)
	if _tab == Tab.ENHANCE and WhiteSockets.can_open(preview):
		hint += "\n" + I18n.t("Shift + click: Base workshop")
	if _tab == Tab.REROLL and _reroll_piece == null and AffixForge.eligible(preview):
		hint += "\n" + I18n.f("Shift + click: %s", [_affix_actions(preview)])
	items.show_item_tooltip(row_view.def, hint, _price_text(row_view), preview, extra, compare)

## 这一行在提示框的价钱那一行写什么: 买 = 单价, 卖 = 一个的卖价(和这一堆一共多少), 回购 = 整条的价钱,
## 修理 = 修好要多少, 强化 = 花费(金币 + 材料), 分解 = 能拆出什么, 转换 = 变换的花费
func _price_text(row_view: GoodsRow) -> String:
	if _tab == Tab.BUY and row_view.offer != null and row_view.offer.batch > 1:
		return I18n.f("%d × %s G   =   %s G", [row_view.offer.batch, I18n.num(row_view.price), I18n.num(row_view.offer.total)])
	if _tab == Tab.REPAIR:
		return I18n.f("Repair cost  %s G", [I18n.num(row_view.price)])
	if _tab == Tab.ENHANCE:
		var stack := row_view.stack
		return I18n.f("Cost  %s", [_cost_text(GearDB.enhance_cost(stack.def, stack.plus, GearDB.kind_of(stack)))]) if stack != null else ""
	if _tab == Tab.DISASSEMBLE:
		return I18n.f("Gives  %s", [_range_text(GearDB.disassemble_outputs(row_view.def))])
	if _tab == Tab.REROLL and row_view.stack != null:
		return I18n.f("Cost  %s", [_cost_text(GearDB.affix_reroll_cost(row_view.stack.def))])
	if _tab == Tab.SELL and row_view.count > 1:
		return I18n.f("Sell price  %s G each  (%s G for all)", [I18n.num(row_view.price / row_view.count), I18n.num(row_view.price)])
	if _tab == Tab.SELL:
		return I18n.f("Sell price  %s G", [I18n.num(row_view.price)])
	return I18n.f("Price  %s G", [I18n.num(row_view.price)])

## 强化页的提示框里、说明下面的几行: (增幅的: 红字现在加多少、这一步成了加多少)、成功率和失败的后果(按这一步用不用保护券写, 任务 84)、
## 这一步用不用得上保护券、身上有几张
func _reinforce_lines(stack: ItemStack) -> PackedStringArray:
	var lines: PackedStringArray = []
	if stack == null:
		return lines
	var kind := GearDB.kind_of(stack)
	var ticket := _ticket_for(stack)
	var step := GearDB.enhance_step(stack.def.slot, stack.plus, ticket, kind)
	if step.is_empty():
		return lines
	if kind == GearDB.Kind.AMPLIFY:
		lines.append(I18n.f("Amplify  ·  %s +%d  →  +%d", [ItemDB.stat_name(stack.amplify), int(stack.amplify_stats().get(stack.amplify, 0)),
			int(GearDB.amplify_stats(stack.def.slot, stack.plus + 1, stack.amplify).get(stack.amplify, 0))]))
	if _sign != null:
		lines.append_array(_gain_lines(stack))
	lines.append(I18n.f("Success rate  %d%%", [roundi(GearDB.enhance_chance(stack.def.slot, stack.plus, stack.def.rarity, kind))]))
	match int(step["fail"]):
		GearDB.Fail.DROP:
			var by := int(step["by"])
			lines.append(I18n.n("On failure: down by %d level", "On failure: down by %d levels", by, [by]))
		GearDB.Fail.RESET:
			lines.append(I18n.t("On failure: back to +0"))
		GearDB.Fail.BREAK:
			lines.append(I18n.t("On failure: the item is destroyed"))
	if GearDB.step_ticket(stack.def.slot, stack.plus, kind):
		var held: int = game.player.inventory.ticket_count(kind)
		if ticket:
			lines.append(I18n.f("Protection ticket  ·  used only if it fails  ·  %d in the bag", [held]))
		elif held > 0:
			lines.append(I18n.f("Protection ticket  ·  not used  ·  %d in the bag", [held]))
		else:
			lines.append(I18n.t("Protection ticket  ·  none in the bag"))
	return lines

## 花费写成一行: "120 G + 2 Iron Scrap"(金币按语言的写法, 材料的名字已翻译)
func _cost_text(cost: Dictionary) -> String:
	var text := "%s G" % I18n.num(int(cost["gold"]))
	var parts := _materials_text(cost["materials"])
	return text if parts.is_empty() else text + " + " + parts

func _materials_text(materials: Dictionary) -> String:
	var parts: PackedStringArray = []
	for id in materials:
		var def := ItemDB.item(str(id))
		parts.append("%d %s" % [int(materials[id]), I18n.t(def.display_name) if def != null else str(id)])
	return " + ".join(parts)

## 几条产物写成一行: "2-6 Iron Scrap + 1-2 Elemental Shard"(最少最多一样的只写一个数)
func _range_text(outputs: Array[Dictionary]) -> String:
	var parts: PackedStringArray = []
	for o in outputs:
		var name := I18n.t(ItemDB.item(str(o["id"])).display_name)
		if int(o["min"]) == int(o["max"]):
			parts.append("%d %s" % [int(o["min"]), name])
		else:
			parts.append("%d-%d %s" % [int(o["min"]), int(o["max"]), name])
	return " + ".join(parts)

## 分解出来的东西写成一行: "2 Elemental Shard, 5 Iron Scrap"
func _got_text(got: Dictionary) -> String:
	var parts: PackedStringArray = []
	for id in got:
		parts.append("%d %s" % [int(got[id]), I18n.t(ItemDB.item(str(id)).display_name)])
	return ", ".join(parts)

## 强化到下一级缺的第一种材料(没有缺的是 null)
func _lacking(stack: ItemStack) -> ItemDef:
	var materials: Dictionary = GearDB.enhance_cost(stack.def, stack.plus, GearDB.kind_of(stack))["materials"]
	return _lacking_of(materials)

## 这几种材料里物品栏缺的第一种(没有缺的是 null): 强化 / 增幅的看 _lacking, 变换词条的看这里
func _lacking_of(materials: Dictionary) -> ItemDef:
	var inv := game.player.inventory
	for id in materials:
		if inv.count_of(str(id)) < int(materials[id]):
			return ItemDB.item(str(id))
	return null

func _hide_tooltip() -> void:
	if items != null:
		items.hide_item_tooltip()

## 状态行写一句(成交了是绿的 / 黄的, 失败了是红的), STATUS_TIME 秒之后清掉
func _flash(text: String, color: Color) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", color)
	_status_time = STATUS_TIME
	_receipt()

func _spring(parent: Container) -> void:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)

## 确认框: 铺满屏幕的一层挡住后面的鼠标并压暗, 中间一块面板写着标题、物品名、说明和 确认 / Cancel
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
	panel.add_theme_stylebox_override("panel", UiKit.panel_style())
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_confirm.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	_confirm_title = UiKit.label(I18n.t("Sell this item?"), UiKit.TEXT, 18, box)
	if _sign != null:
		WardrobeTrim.panel(panel)
		_confirm_title.custom_minimum_size.y = 28
		_confirm_title.add_theme_color_override("font_color", BattleTrim.BRIGHT)
		var intro := HBoxContainer.new()
		intro.add_theme_constant_override("separation", 12)
		box.add_child(intro)
		_confirm_icon = WardrobeTrim.badge_box("_bag")
		_confirm_icon.show()
		_confirm_icon.custom_minimum_size = Vector2(55, 55)
		intro.add_child(_confirm_icon)
		var terms := VBoxContainer.new()
		terms.alignment = BoxContainer.ALIGNMENT_CENTER
		intro.add_child(terms)
		_confirm_name = UiKit.label("", UiKit.TEXT, 17, terms)
		_confirm_quote = UiKit.label("", BattleTrim.BRIGHT, 14, terms)
	else:
		_confirm_name = UiKit.label("", UiKit.TEXT, 15, box)
	_confirm_hint = UiKit.label("", UiKit.HINT, 12, box)
	_confirm_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_hint.custom_minimum_size = Vector2(320, 0)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	_confirm_yes = UiKit.button(I18n.t("Sell"))
	_confirm_yes.pressed.connect(_confirm_go)
	buttons.add_child(_confirm_yes)
	_confirm_cancel = UiKit.button(I18n.t("Cancel"))
	_confirm_cancel.pressed.connect(cancel_confirm)
	buttons.add_child(_confirm_cancel)
	if _sign != null:
		_confirm_hint.custom_minimum_size.x = 364
		_confirm_hint.add_theme_font_size_override("font_size", 14)
		for b in [_confirm_yes, _confirm_cancel]:
			WardrobeTrim.button(b)
			b.custom_minimum_size = Vector2(114, 32)
		_confirm_yes.add_theme_color_override("font_color", BattleTrim.BRIGHT)

## 换了语言(I18n 换了语言之后会在场景树里找有这个方法的节点): 重写页名、关闭按钮、确认框里的字, 开着的话内容再写一遍。
## 商店的名字 / 物品的名字 / 操作提示是显示时才翻译的, 跟着 _refresh 换
func retranslate() -> void:
	if _title == null:
		return
	for i in _tab_buttons.size():
		_tab_buttons[i].text = I18n.t(TAB_KEYS[_tab_ids[i]])
	_close.text = I18n.t("Close")
	_confirm_title.text = I18n.t("Sell this item?")
	_confirm_yes.text = I18n.t("Sell")
	_confirm_cancel.text = I18n.t("Cancel")
	_status_time = 0.0
	_status.text = ""
	if _confirm.visible:
		_write_confirm()
	_refresh()


## 货单里的一行: 图标、名字(稀有度的颜色, 强化过的前面带等级)、名字后面的小字、"x几个"(只有 1 个时不写)、右边是价钱或者自己写的字。
## 点一下报上去(带没带 Shift), 鼠标停上去 / 离开也报上去。
## 转换页的第二级(任务 85)借用它排几行字: label 把名字换成别的字(某一条词条 / Reroll), icon 关掉图标(都是同一件装备), name_tint 换名字的颜色
class GoodsRow extends Control:
	signal clicked(row: GoodsRow, shift: bool)
	signal hover_changed(row: GoodsRow, over: bool)

	const HEIGHT := 30.0
	const ICON := 24.0
	## 至少这么宽(窗口的宽 - 面板左右留白 - 滚动条), 刚建出来、容器还没排版的时候也点得到; 排完版会撑满货单
	const WIDTH := 400.0

	var offer: CounterTrim.Line
	var service := ""
	var def: ItemDef = null
	## 这一格东西(强化等级写在名字前; 商店的货这种新的不传)
	var stack: ItemStack = null:
		set(value):
			stack = value
			queue_redraw()
	## 几个(只有 1 个时不写)
	var count := 1
	## 名字换成别的字(不写 = 这一件自己的名字)
	var label := "":
		set(value):
			label = value
			queue_redraw()
	## 画不画图标
	var icon := true:
		set(value):
			icon = value
			queue_redraw()
	## 名字的颜色(透明 = 稀有度的颜色)
	var name_tint := Color.TRANSPARENT:
		set(value):
			name_tint = value
			queue_redraw()
	## 右边的价钱: 买的页里是单价, 卖的页里是这一堆一共能卖多少, 回购的页里是整条的价钱, 修理页是修好要多少
	var price := 0
	## 名字后面的小字(修理页是耐久, 强化页是"→ +4")
	var note := "":
		set(value):
			note = value
			queue_redraw()
	## 名字后面的小字写成红的(磨损了的)
	var note_bad := false:
		set(value):
			note_bad = value
			queue_redraw()
	## 右边自己写的字(强化页的成功率和花费、分解页的产物); 不写是价钱
	var right := "":
		set(value):
			right = value
			queue_redraw()
	## 右边的字是红的(钱不够 / 花不起)
	var too_dear := false:
		set(value):
			too_dear = value
			queue_redraw()
	## 鼠标停在上面
	var hovered := false:
		set(value):
			hovered = value
			queue_redraw()

	var _bg := StyleBoxFlat.new()
	var _frame := StyleBoxFlat.new()

	func _init() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		custom_minimum_size = Vector2(WIDTH, HEIGHT)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(_set_hover.bind(true))
		mouse_exited.connect(_set_hover.bind(false))
		_bg.set_corner_radius_all(5)
		_bg.bg_color = Color(0.10, 0.11, 0.16, 0.95)
		_frame.set_corner_radius_all(5)
		_frame.set_border_width_all(1)

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			clicked.emit(self, mb.shift_pressed)

	func _set_hover(over: bool) -> void:
		hovered = over
		hover_changed.emit(self, over)

	## 画出来的几段字(已翻译): 名字(强化过的前面带等级; 换成了别的字的就是那几个字)、名字后面的小字、"x几个"(只有 1 个是空串)、右边的字。没有东西时都是空串
	func name_text() -> String:
		if def == null:
			return ""
		if label != "":
			return label
		return stack.prefix() + GearDB.rolled_name(stack) if stack != null else I18n.t(def.display_name)

	func note_text() -> String:
		return note if def != null else ""

	func count_text() -> String:
		return "x%d" % count if def != null and count > 1 else ""

	## 右边的字: 自己写的就是它, 不写是价钱
	func right_text() -> String:
		return right if def != null and right != "" else price_text()

	func price_text() -> String:
		return "%s G" % I18n.num(price) if def != null else ""

	func _draw() -> void:
		if offer != null and def != null:
			var title := name_text()
			if offer.batch > 1 and count == 1:
				title += "  ×%d" % offer.batch
			if offer.upgrade != "":
				title += "  " + offer.upgrade
			var tint := name_tint if name_tint.a > 0.0 else ItemDB.rarity_color(def.rarity)
			offer.paint(self, RealmArt.item_icon(def) if icon else null, title, tint, hovered)
			return
		var r := Rect2(Vector2.ZERO, size)
		_bg.bg_color = Color(0.10, 0.11, 0.16, 0.95).lerp(UiKit.KEY, 0.10 if hovered else 0.0)
		draw_style_box(_bg, r)
		_frame.bg_color = Color.TRANSPARENT
		_frame.border_color = Color(1, 1, 1, 0.10 if hovered else 0.0)
		draw_style_box(_frame, r.grow(-0.75))
		if def == null:
			return
		if icon:
			var tex := UiKit.icon(def.icon) if Game.dev_mode else RealmArt.item_icon(def)
			if tex != null:
				var k := minf(ICON / tex.get_width(), ICON / tex.get_height())
				var icon_size := tex.get_size() * k
				draw_texture_rect(tex, Rect2(Vector2(6.0, HEIGHT * 0.5) - icon_size * 0.5, icon_size), false)
		var font := UiKit.font()
		var text := right_text()
		var pw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(font, Vector2(r.size.x - 12.0 - pw, 20.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiKit.BAD if too_dear else ShopDB.gold_color())
		# 名字最多写到右边的字前面(放不下就裁掉尾巴, 别压到右边的字上)
		var room := r.size.x - 12.0 - pw - 8.0 - 38.0
		var name := name_text()
		var w := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		draw_string(font, Vector2(38.0, 20.0), name, HORIZONTAL_ALIGNMENT_LEFT, room, 14, name_tint if name_tint.a > 0.0 else ItemDB.rarity_color(def.rarity))
		# 名字后面的小字(修理页的耐久 / 强化页的"→ +4"); 没有小字的写"x几个"(只有 1 个时不写)
		var extra := note if note != "" else count_text()
		if extra != "" and w + 8.0 < room:
			draw_string(font, Vector2(38.0 + w + 8.0, 20.0), extra, HORIZONTAL_ALIGNMENT_LEFT, room - w - 8.0, 13, UiKit.BAD if note_bad else UiKit.HINT)
