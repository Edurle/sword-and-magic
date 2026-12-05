class_name ShopUI
extends CanvasLayer
## 商店窗口(和 DNF 的 NPC 物品店一样): 人物在店员旁边按 X 打开(Game 发 shop_requested), 三个页: 买 / 卖 / 回购。
## 数据在 ShopDB(商店卖什么、价钱)和人物的 Inventory(金币、物品栏、回购列表)里; 这里只显示它们、调用 Inventory 的买卖方法。
##
##   买(Buy):        商店的货, 一行一件: 图标、名字、单价。左键买 1 个, Shift + 左键一次买 BATCH 个
##   卖(Sell):       物品栏和快捷栏里的东西(穿在身上的不列、商店不收的不列), 一行一格: 整堆能卖多少。左键整堆卖出
##   回购(Buy back): 在这家商店卖出去的东西(最后卖的在前), 一行一条: 卖的时候得了多少。左键按卖出去时的价钱整条买回
##   鼠标停在一行上: 物品栏界面的提示框显示这件东西的说明; 最下面一行是在这里怎么操作, 价钱那一行是它在这里的价钱
## 货单比窗口长的时候用鼠标滚轮滚; 换页回到顶上
##
## 规则(和 DNF 一样): 左键确认就成交; 卖稀有及以上的东西先弹确认框; 把物品从物品栏窗口拖到这个窗口上松开也是卖(ItemUI 的 sell_target)。
## 钱不够 / 物品栏放不下: 什么都不改, 状态行写原因(过一会儿清掉)。
## 不锁人物: 开着的时候照样能走动、开别的窗口。Esc 关; 人物走出店员的范围、换地点、开大地图时 Game 关掉它(shop_closed)。
## 图层 3: 物品栏界面(2)的上面、它的提示框(10)的下面。面板登记在 ItemUI.extra_areas 里: 手里拿着物品点到它上面不算扔。
## 在场景树里排在 ItemUI 后面、WorldMapUI 前面: Esc 先关商店, 再轮到物品栏。
## 窗口能拖(标题那一行是把子, 位置记在设置文件里), 打开 / 被点的时候提到最前, 确认框弹出来的时候也把它提到最前: 见 UiWindow
## 文字都过 I18n.t / I18n.f(见 i18n.gd): 写死的(页名、提示、确认框)记着是哪几个控件, 换语言的时候 retranslate() 重写;
## 商店的名字、物品的名字显示时才翻译

## 三个页
enum Tab { BUY, SELL, BUYBACK }
## 页名(英文原文, 翻译键), 顺序同 Tab
const TAB_KEYS := ["Buy", "Sell", "Buy back"]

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
		game = value
		if game != null and is_node_ready():
			_bind()

## 物品栏界面: 借它的提示框显示货物的说明; 手里拿着物品拖到这个窗口上卖东西也从它那里来
var items: CanvasLayer = null

var _window: PanelContainer
var _title: Label
var _gold: Label
var _tab_buttons: Array[Button] = []
var _scroll: ScrollContainer
var _rows_box: VBoxContainer
var _rows: Array[GoodsRow] = []
## 每一行对应什么: 买的页里是第几件货, 卖的页里是物品栏 / 快捷栏的哪一格, 回购的页里是第几条(和 _rows 一一对应)
var _targets: Array = []
var _status: Label
var _status_time := 0.0
var _hint: Label
var _close: Button
## 卖稀有及以上的确认框: 铺满屏幕的一层(挡住后面的鼠标)+ 中间的面板; 开着的时候 _pending 是要卖的那一格
var _confirm: Control
var _confirm_title: Label
var _confirm_name: Label
var _confirm_hint: Label
var _confirm_yes: Button
var _confirm_cancel: Button
var _pending: Inventory.Ref = null
## 确认框里写着的那件东西(确认的时候格子里换了别的东西就不卖)
var _pending_id := ""

## 开着的商店; 没开是 null
var shop: ShopDB.Shop = null
var _tab := Tab.BUY

func _ready() -> void:
	_window = PanelContainer.new()
	_window.add_theme_stylebox_override("panel", UiKit.panel_style())
	_window.custom_minimum_size.x = WIDTH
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
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	box.add_child(head)
	_title = UiKit.label("", UiKit.KEY, 18, head)
	_spring(head)
	_gold = UiKit.label("", ShopDB.gold_color(), 15, head)

	# 三个页
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	box.add_child(tabs)
	var group := ButtonGroup.new()
	for i in TAB_KEYS.size():
		var b := UiKit.button(I18n.t(TAB_KEYS[i]))
		b.toggle_mode = true
		b.button_group = group
		b.pressed.connect(_select_tab.bind(i))
		tabs.add_child(b)
		_tab_buttons.append(b)

	# 货单
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	_rows_box = VBoxContainer.new()
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_box.add_theme_constant_override("separation", 3)
	_scroll.add_child(_rows_box)

	_status = UiKit.label("", UiKit.GOOD, 13, box)
	_status.custom_minimum_size = Vector2(0.0, 18.0)   # 没有字的时候也占一行, 窗口不跟着跳
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	box.add_child(foot)
	_hint = UiKit.label("", UiKit.HINT, 12, foot)
	_spring(foot)
	_close = UiKit.button(I18n.t("Close"))
	_close.pressed.connect(close)
	foot.add_child(_close)
	UiWindow.attach(self, _window, head, "shop")

	# 确认框盖在最上面(挡住窗口的鼠标)
	_build_confirm()
	if game != null:
		_bind()

## 接上游戏: 物品栏 / 金币变了就重写一遍
func _bind() -> void:
	var inv := game.player.inventory
	if not inv.changed.is_connected(_refresh):
		inv.changed.connect(_refresh)
		inv.gold_changed.connect(_on_gold_changed)

func _process(delta: float) -> void:
	if _status_time > 0.0:
		_status_time -= delta
		if _status_time <= 0.0:
			_status.text = ""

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
	shop = def
	_tab = Tab.BUY
	_scroll.scroll_vertical = 0
	_pending = null
	_confirm.visible = false
	_sync_pin()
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
	shop = null
	_pending = null
	_confirm.visible = false
	_sync_pin()
	_window.visible = false
	for child in _rows_box.get_children():
		_rows_box.remove_child(child)
		child.queue_free()
	_rows.clear()
	_targets.clear()
	_hide_tooltip()

func is_open() -> bool:
	return _window.visible

## 现在是哪一页(Tab)
func tab() -> int:
	return _tab

## 物品栏界面判断"鼠标是不是在窗口里面"要用: 手里拿着物品点到这个窗口上, 不算点到窗口外面, 不会扔
func panels() -> Array[Control]:
	return [_window]

## 手里拿着物品在这个窗口上松开了(ItemUI 的拖动): 卖给这家商店。稀有及以上先弹确认框(东西还在原来的格子里)。
## 返回 true = 这一下归商店管(手里的东西放下); 窗口没开 / pos 不在窗口里 / 确认框正开着返回 false
func sell_held(ref: Inventory.Ref, pos: Vector2) -> bool:
	if shop == null or not _window.visible or ref == null or _confirm.visible or not _window.get_global_rect().has_point(pos):
		return false
	_sell(ref)
	return true

# ---------------------------------------------------------------- 读画面上的字(测试 / 截图用)
func title_text() -> String:
	return _title.text

## 身上带着多少金币, 写在标题右边
func gold_text() -> String:
	return _gold.text

## 第 i 页的按钮
func tab_button(i: int) -> Button:
	return _tab_buttons[i] if i >= 0 and i < _tab_buttons.size() else null

## 货单里第 index 行; 没有返回 null
func row(index: int) -> GoodsRow:
	return _rows[index] if index >= 0 and index < _rows.size() else null

## 货单里真的有几行(不算"没有可卖的"那种一句)
func row_count() -> int:
	return _rows.size()

## 货单为空时写着的那一句; 有行时是空串
func empty_text() -> String:
	var only: Node = _rows_box.get_child(0) if _rows_box.get_child_count() == 1 else null
	return only.text if only is Label else ""

## 状态行现在写的字(成交 / 失败的原因; 过一会儿清掉)
func status_text() -> String:
	return _status.text

## 最下面那行操作提示
func hint_text() -> String:
	return _hint.text

func confirm_open() -> bool:
	return _confirm.visible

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

# ---------------------------------------------------------------- 买卖
func _select_tab(i: int) -> void:
	if i == _tab:
		return
	_tab = i
	_scroll.scroll_vertical = 0
	_hide_tooltip()
	_refresh()

func _on_gold_changed(_delta: int) -> void:
	_refresh()

## 点了一行: 左键确认就成交(和 DNF 一样)
func _on_row_clicked(row_view: GoodsRow, shift: bool) -> void:
	var index := _rows.find(row_view)
	if index < 0 or game == null:
		return
	var inv := game.player.inventory
	match _tab:
		Tab.BUY:
			var count := BATCH if shift else 1
			var paid := int(shop.goods[index]["price"]) * count
			match inv.buy(shop.id, index, count):
				Inventory.Trade.OK:
					_flash(I18n.f("Bought  -%s G", [UiKit.grouped(paid)]), UiKit.GOOD)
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
					_flash(I18n.f("Bought back  -%s G", [UiKit.grouped(int(entry["total"]))]), UiKit.GOOD)
				Inventory.Trade.NO_GOLD:
					_flash(I18n.t("Not enough gold"), UiKit.BAD)
				Inventory.Trade.NO_ROOM:
					_flash(I18n.t("Inventory full"), UiKit.BAD)

## 卖 ref 这一格: 稀有及以上先弹确认框(东西还在原来的格子里, 确认了才卖), 其余直接卖。
## 设置里能把这道确认关掉(和 DNF 一样, Settings 的 confirm_sell): 关着的时候稀有装备也直接卖
func _sell(ref: Inventory.Ref) -> void:
	var stack: ItemStack = game.player.inventory.stack_at(ref) if ref is Inventory.Ref else null
	if stack == null:
		return
	if Settings.option("confirm_sell") and ItemDB.rarity_rank(stack.def.rarity) >= ItemDB.RANK_RARE:
		_pending = ref
		_pending_id = stack.def.id
		_write_confirm(stack)
		_confirm.visible = true
		_sync_pin()   # 确认框开着: 这个界面钉在最前面(它的压暗在所有窗口上面)
		return
	_sell_now(ref, stack)

## 真的卖了: 东西离开那一格, 状态行写卖了多少
func _sell_now(ref: Inventory.Ref, stack: ItemStack) -> void:
	var got := ShopDB.sell_price(stack.def) * stack.count
	match game.player.inventory.sell(shop.id, ref):
		Inventory.Trade.OK:
			_flash(I18n.f("Sold  +%s G", [UiKit.grouped(got)]), UiKit.GOOD)
		Inventory.Trade.CANNOT_SELL:
			_flash(I18n.t("Not bought by shops"), UiKit.BAD)

## 确认框里的字: 东西的名字(稀有度的颜色)和能卖多少
func _write_confirm(stack: ItemStack) -> void:
	_confirm_name.text = I18n.t(stack.def.display_name)
	_confirm_name.add_theme_color_override("font_color", ItemDB.rarity_color(stack.def.rarity))
	_confirm_hint.text = I18n.f("You get %s G for it. You can buy it back at this shop.", [UiKit.grouped(ShopDB.sell_price(stack.def) * stack.count)])

## 确认框: 不卖了, 东西留在原来的格子里
func cancel_confirm() -> void:
	_confirm.visible = false
	_pending = null
	_pending_id = ""
	_sync_pin()

## 确认框开着的时候这个界面钉在最前面(它的压暗要盖住所有窗口, 别的窗口提不上去), 关了就解开。见 UiWindow.pin
func _sync_pin() -> void:
	UiWindow.pin(UiWindow.find("shop"), _confirm.visible)

## 确认框的 Sell: 真的卖了。确认的时候那一格里换了别的东西(比如按数字键把药水喝了)就不卖
func _confirm_sell() -> void:
	var ref := _pending
	var id := _pending_id
	cancel_confirm()
	if ref == null or game == null or shop == null:
		return
	var stack: ItemStack = game.player.inventory.stack_at(ref)
	if stack == null or stack.def.id != id:
		return
	_sell_now(ref, stack)

# ---------------------------------------------------------------- 刷新
## 换了页 / 物品栏 / 金币变了: 标题、身上的金币、货单、操作提示都重写一遍(只在开着的时候)
func _refresh() -> void:
	if shop == null or not _window.visible or game == null:
		return
	_gold.text = "%s G" % UiKit.grouped(game.player.inventory.gold)
	_title.text = I18n.t(shop.display_name)
	for i in _tab_buttons.size():
		_tab_buttons[i].set_pressed_no_signal(i == _tab)
	_rebuild_rows()
	_hint.text = _hint_for(_tab)

## 这一页的操作提示(已翻译)。卖的那一页: 设置里开着"卖稀有及以上先确认"才写这一句(Settings 的 confirm_sell)
func _hint_for(tab: int) -> String:
	match tab:
		Tab.SELL:
			if Settings.option("confirm_sell"):
				return I18n.t("Click: sell the whole stack      rare or better asks first")
			return I18n.t("Click: sell the whole stack")
		Tab.BUYBACK:
			return I18n.t("Click: buy it back")
	return I18n.f("Click: buy 1      Shift + click: buy %d", [BATCH])

## 货单: 按现在这一页把行建出来; 一行都没有时写一句
func _rebuild_rows() -> void:
	for child in _rows_box.get_children():
		_rows_box.remove_child(child)
		child.queue_free()
	_rows.clear()
	_targets.clear()
	var inv := game.player.inventory
	match _tab:
		Tab.BUY:
			for i in shop.goods.size():
				var row_view := _add_row(shop.item(i), 1, int(shop.goods[i]["price"]), i)
				row_view.too_dear = int(shop.goods[i]["price"]) > inv.gold   # 钱不够: 单价写成红的
		Tab.SELL:
			for t in ItemDB.tabs():
				for index in Inventory.TAB_GRID.x * Inventory.TAB_GRID.y:
					_add_sell_row(inv, Inventory.Ref.bag(t["id"], index))
			for index in Inventory.QUICK_SIZE:
				_add_sell_row(inv, Inventory.Ref.quick(index))
		Tab.BUYBACK:
			var list: Array = inv.buyback_of(shop.id)
			for i in list.size():
				var def := ItemDB.item(str(list[i]["id"]))
				if def != null:
					_add_row(def, int(list[i]["count"]), int(list[i]["total"]), i)
	# 列表按行数长高, 最多 ROWS_SHOWN 行
	_scroll.custom_minimum_size.y = GoodsRow.HEIGHT * float(mini(ROWS_SHOWN, maxi(_rows.size(), 1))) + 3.0 * float(maxi(mini(_rows.size(), ROWS_SHOWN) - 1, 0))
	if _rows.is_empty():
		UiKit.label(I18n.t("Nothing to sell") if _tab == Tab.SELL else I18n.t("Nothing sold yet"), UiKit.HINT, 13, _rows_box)

func _add_sell_row(inv: Inventory, ref: Inventory.Ref) -> void:
	var stack := inv.stack_at(ref)
	# 穿在身上的不列; 商店不收的(定价 0)也不列
	if stack == null or ShopDB.sell_price(stack.def) <= 0:
		return
	_add_row(stack.def, stack.count, ShopDB.sell_price(stack.def) * stack.count, ref)

func _add_row(def: ItemDef, count: int, price: int, target: Variant) -> GoodsRow:
	var row_view := GoodsRow.new()
	row_view.def = def
	row_view.count = count
	row_view.price = price
	row_view.clicked.connect(_on_row_clicked)
	row_view.hover_changed.connect(_on_row_hover)
	_rows_box.add_child(row_view)
	_rows.append(row_view)
	_targets.append(target)
	return row_view

func _on_row_hover(row_view: GoodsRow, over: bool) -> void:
	if over and items != null:
		items.show_item_tooltip(row_view.def, _hint_for(_tab), _price_text(row_view))
	elif not over and items != null:
		items.hide_item_tooltip()

## 这一行在提示框的价钱那一行写什么: 买 = 单价, 卖 = 一个的卖价(和这一堆一共多少), 回购 = 整条的价钱
func _price_text(row_view: GoodsRow) -> String:
	if _tab == Tab.SELL and row_view.count > 1:
		return I18n.f("Sell price  %s G each  (%s G for all)", [UiKit.grouped(row_view.price / row_view.count), UiKit.grouped(row_view.price)])
	if _tab == Tab.SELL:
		return I18n.f("Sell price  %s G", [UiKit.grouped(row_view.price)])
	return I18n.f("Price  %s G", [UiKit.grouped(row_view.price)])

func _hide_tooltip() -> void:
	if items != null:
		items.hide_item_tooltip()

## 状态行写一句(成交了是绿的 / 黄的, 失败了是红的), STATUS_TIME 秒之后清掉
func _flash(text: String, color: Color) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", color)
	_status_time = STATUS_TIME

func _spring(parent: Container) -> void:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)

## 卖东西的确认框: 铺满屏幕的一层挡住后面的鼠标并压暗, 中间一块面板写着物品名和 Sell / Cancel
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
	_confirm_name = UiKit.label("", UiKit.TEXT, 15, box)
	_confirm_hint = UiKit.label("", UiKit.HINT, 12, box)
	_confirm_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_hint.custom_minimum_size = Vector2(320, 0)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	_confirm_yes = UiKit.button(I18n.t("Sell"))
	_confirm_yes.pressed.connect(_confirm_sell)
	buttons.add_child(_confirm_yes)
	_confirm_cancel = UiKit.button(I18n.t("Cancel"))
	_confirm_cancel.pressed.connect(cancel_confirm)
	buttons.add_child(_confirm_cancel)

## 换了语言(I18n 换了语言之后会在场景树里找有这个方法的节点): 重写页名、关闭按钮、确认框里的字, 开着的话内容再写一遍。
## 商店的名字 / 物品的名字 / 操作提示是显示时才翻译的, 跟着 _refresh 换
func retranslate() -> void:
	if _title == null:
		return
	for i in _tab_buttons.size():
		_tab_buttons[i].text = I18n.t(TAB_KEYS[i])
	_close.text = I18n.t("Close")
	_confirm_title.text = I18n.t("Sell this item?")
	_confirm_yes.text = I18n.t("Sell")
	_confirm_cancel.text = I18n.t("Cancel")
	if _confirm.visible and game != null:
		var stack: ItemStack = game.player.inventory.stack_at(_pending) if _pending != null else null
		if stack != null:
			_write_confirm(stack)
	_refresh()


## 货单里的一行: 图标、名字(稀有度的颜色)、几个、右边是价钱。点一下报上去(带没带 Shift), 鼠标停上去 / 离开也报上去
class GoodsRow extends Control:
	signal clicked(row: GoodsRow, shift: bool)
	signal hover_changed(row: GoodsRow, over: bool)

	const HEIGHT := 30.0
	const ICON := 24.0
	## 至少这么宽(窗口的宽 - 面板左右留白 - 滚动条), 刚建出来、容器还没排版的时候也点得到; 排完版会撑满货单
	const WIDTH := 400.0

	var def: ItemDef = null
	## 几个(只有 1 个时不写)
	var count := 1
	## 右边的价钱: 买的页里是单价, 卖的页里是这一堆一共能卖多少, 回购的页里是整条的价钱
	var price := 0
	## 买的页里人物的钱不够买这一个: 价钱写成红的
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

	## 画出来的几段字(已翻译): 名字、"x几个"(只有 1 个是空串)、价钱。没有东西时都是空串
	func name_text() -> String:
		return I18n.t(def.display_name) if def != null else ""

	func count_text() -> String:
		return "x%d" % count if def != null and count > 1 else ""

	func price_text() -> String:
		return "%s G" % UiKit.grouped(price) if def != null else ""

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		_bg.bg_color = Color(0.10, 0.11, 0.16, 0.95).lerp(UiKit.KEY, 0.10 if hovered else 0.0)
		draw_style_box(_bg, r)
		_frame.bg_color = Color.TRANSPARENT
		_frame.border_color = Color(1, 1, 1, 0.10 if hovered else 0.0)
		draw_style_box(_frame, r.grow(-0.75))
		if def == null:
			return
		var tex := UiKit.icon(def.icon)
		if tex != null:
			var k := minf(ICON / tex.get_width(), ICON / tex.get_height())
			var icon_size := tex.get_size() * k
			draw_texture_rect(tex, Rect2(Vector2(6.0, HEIGHT * 0.5) - icon_size * 0.5, icon_size), false)
		var font := ThemeDB.fallback_font
		var name := name_text()
		draw_string(font, Vector2(38.0, 20.0), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ItemDB.rarity_color(def.rarity))
		var extra := count_text()
		if extra != "":
			var w := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			draw_string(font, Vector2(38.0 + w + 8.0, 20.0), extra, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiKit.HINT)
		var text := price_text()
		var pw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(font, Vector2(r.size.x - 12.0 - pw, 20.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiKit.BAD if too_dear else ShopDB.gold_color())
