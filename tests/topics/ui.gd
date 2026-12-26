extends "res://tests/harness.gd"
## 测试的主题之一: 窗口 / 职业和特性的界面 / 设置 / 系统菜单。
## 共用的辅助函数在 tests/harness.gd(这个文件继承它); 新加的测试写在这里, 再到 tests/run_tests.gd 的 SUITE 里登记。

# ---------------------------------------------------------------- 窗口: 拖动、记住、提到最前、面板让位
## 每个窗口的标题是把子: 拖得动、松开贴到最近的角并记进设置文件、始终留在屏幕里、右键回默认; 点到的 / 打开的窗口提到最前,
## 手里拿着物品 / 确认框开着的时候那个界面钉在最前面; 说明 / 状态 / 小地图面板被窗口压到的行收起来; 横幅在面板下面;
## 提示框不压窗口带的最下面。记进设置文件的摆法(重开还在、写坏的当没写、读进来 / 变长之后夹回屏幕里)见 _test_window_settings,
## 技能树的滚动见 _test_skill_tree_scroll
func _test_windows() -> void:
	# 前面的测试开过窗口, 那些场景早就释放了: 登记表里只剩这些已经没有了的条目, 查的时候一个都不算。
	# 这个局面自己摆出来(单独跑 / 并行跑的时候不一定有前面的测试): 先生成一个主场景(挂上七个窗口)、再把它释放掉
	var opened := await _spawn()
	await _drop(opened)
	var dead := 0
	for w in UiWindow._all:
		if not is_instance_valid(w):
			dead += 1
	_check(dead >= 5 and UiWindow.windows().is_empty() and UiWindow.find("skills") == null and UiWindow.open_rects().is_empty() and UiWindow._all.is_empty(),
		"WINDOWS: windows freed with their scenes are not listed any more - the registry only counts live ones, and drops the dead entries as it looks  [%d dead]" % dead)
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var inv := player.inventory
	var hud: CanvasLayer = main.get_node("HUD")
	var items: CanvasLayer = main.get_node("ItemUI")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var ch: CanvasLayer = main.get_node("CharacterUI")
	var shop: ShopUI = main.get_node("ShopUI")
	var clear_ui: ClearUI = main.get_node("ClearUI")
	var skills := UiWindow.find("skills")
	var bag := UiWindow.find("inventory")
	var charac := UiWindow.find("character")
	var shop_w := UiWindow.find("shop")
	var quests_w := UiWindow.find("quests")
	var results := UiWindow.find("results")
	var traits_w := UiWindow.find("traits")
	var covered := false

	# --- 七个窗口都挂上了(大地图不挂); 把手 = 标题那一行: 接鼠标、贴着窗口的上沿、停上去是移动的光标
	_check(skills != null and bag != null and charac != null and shop_w != null and results != null and quests_w != null and traits_w != null and UiWindow.windows().size() == 7
		and skills.base_layer == 1 and charac.base_layer == 1 and results.base_layer == 1 and quests_w.base_layer == 1 and traits_w.base_layer == 1 and bag.base_layer == 2 and shop_w.base_layer == 3
		and UiWindow.top() == null and UiWindow.pinned() == null,
		"WINDOWS: the skill, character, inventory, shop, quest, trait and results windows are draggable windows (the world map is not); nothing is raised or pinned at first")
	shop.open("general_store")
	clear_ui.show_results(RunLog.new(_test_dungeon_def(), null, 1))
	await _press("toggle_skills")
	await _press("toggle_character")
	await _press("toggle_inventory")
	await _press("toggle_quests")
	main.get_node("TraitUI").toggle_window()   # 特性窗口没有按键: 直接开
	await _step(4)
	var handles_ok := true
	for w in UiWindow.windows():
		var win: Rect2 = w.panel.get_global_rect()
		var r: Rect2 = w.handle.get_global_rect()
		handles_ok = handles_ok and w.ui == w.panel.get_parent() and w.panel.is_ancestor_of(w.handle) and w.handle.mouse_filter == Control.MOUSE_FILTER_STOP \
			and is_equal_approx(r.position.y, win.position.y + UiKit.PANEL_TOP) and r.end.y <= win.position.y + 42.0 and r.position.x >= win.position.x and r.end.x <= win.end.x \
			and w.handle.mouse_default_cursor_shape == Control.CURSOR_MOVE and w.is_home()
	_check(handles_ok, "WINDOWS: each window's title row takes the mouse at the top of the window (the node that drags it hangs off that row) and shows a move cursor")
	main.get_node("TraitUI").toggle_window()
	await _press("toggle_quests")   # 任务手册这一段用不到, 关上(下面比的是别的窗口的位置)
	await _step(2)
	# 杂货铺的窗口(13 件货、6 行)从 269 起, 把技能窗口整个盖在下面(它在图层 3, 技能窗口在图层 1): 按在技能窗口的标题上, 收到这一下的是上面的商店窗口
	await _mouse_down(_grab_point("skills"))
	covered = UiWindow.top() == shop_w and not skills.dragging()
	await _mouse_up(_grab_point("skills"))
	_check(covered, "WINDOWS: a press lands on the window drawn on top - the shop window now reaches over the skill window's title, so the shop is the one raised")
	shop.closed_by_game()
	await _step(2)
	# 按在标题上: 窗口开始跟着鼠标, 同时被提到最前面(上一个被提的回到自己的图层)
	await _mouse_move(_grab_point("skills"))
	await _mouse_down(_grab_point("skills"))
	var raised_on_press: bool = skills.dragging() and skills_ui.layer == UiWindow.TOP_LAYER and items.layer == bag.base_layer and ch.layer == charac.base_layer and UiWindow.top() == skills
	await _mouse_up(_grab_point("skills"))
	_check(raised_on_press and not skills.dragging() and skills.is_home(), "WINDOWS: pressing a title starts a drag and raises that window to the front - the window raised before goes back to its own layer")
	clear_ui.hide_results()
	await _press("toggle_character")
	await _press("toggle_inventory")
	await _step(3)

	# --- 默认摆法: 技能窗口的顶在 277(树的视口固定 4 行), 城镇里在说明面板(到 236)的下面——每一行说明都看得见
	var help_full: Rect2 = hud._help.get_parent().get_global_rect()
	var home := _win_rect("skills")
	_check(home.position.is_equal_approx(Vector2(16.0, 277.0)) and is_equal_approx(home.end.y, 720.0 - UiKit.WINDOW_BOTTOM) and is_equal_approx(home.size.x, 348.0)
		and skills.corner() == Vector2i(0, 1) and help_full.end.y < home.position.y and _help_visible(hud) == _help_texts(hud) and is_equal_approx(help_full.end.y, 236.0),
		"WINDOWS: by default the skill window sits at the left above the bottom row, its top at 277, clear of the town's help panel - every help line is on show  [window %s, help %s]"
			% [str(home), str(help_full)])
	await _press("toggle_character")
	await _step(4)
	_check(_win_rect("character").position.is_equal_approx(Vector2(372.0, 76.0)) and is_equal_approx(_win_rect("character").size.y, 540.0) and is_equal_approx(_win_rect("character").end.x, 620.0) and charac.corner() == Vector2i(0, 1)
		and not _win_rect("character").intersects(home), "WINDOWS: ...the character window between it and the inventory window, top at 76 (one row taller since it lists the class, one more since task 67 lists the final cooldown reduction)  [%s]" % str(_win_rect("character")))
	await _press("toggle_character")
	await _press("toggle_inventory")
	await _step(4)
	_check(_win_rect("inventory").position.is_equal_approx(Vector2(622.0, 294.0)) and bag.corner() == Vector2i(1, 1) and not _win_rect("inventory").intersects(home)
		and _win_rect("inventory").position.x - _win_rect("character").end.x > 0.0, "WINDOWS: ...and the inventory window at the bottom right, top at 294 - the three fit in a row without covering each other  [%s]" % str(_win_rect("inventory")))
	await _press("toggle_inventory")
	await _step(2)

	# --- 只是点了一下标题(按下就松开): 窗口不动、不记
	await _mouse_click(_grab_point("skills"))
	_check(skills.is_home() and _win_rect("skills") == home and UiWindow.saved_of("skills").is_empty() and not skills.dragging(), "WINDOWS: clicking a title without moving the mouse leaves the window where it is and remembers nothing")
	# 手只抖了 2 像素(不到 UiWindow.DRAG_MIN)就松开: 也算没拖——窗口不动、不贴角、不记
	var g0: Vector2 = _grab_point("skills")
	await _mouse_move(g0)
	await _mouse_down(g0)
	await _mouse_move(g0 + Vector2(2.0, 1.0))
	await _step(1)
	var still: bool = skills.dragging() and _win_rect("skills") == home   # 按着 = 在拖(哪怕没挪), 窗口还没动
	await _mouse_up(g0 + Vector2(2.0, 1.0))
	await _step(2)
	_check(still and _win_rect("skills") == home and skills.is_home() and UiWindow.saved_of("skills").is_empty(), "WINDOWS: a press that only trembles by a couple of pixels is not a drag either - nothing moves, nothing is anchored or remembered")
	# 标题中间(两段文字中间的弹簧那儿)也归标题这一行: 按下照样是在拖
	var mid: Vector2 = skills.handle.get_global_rect().get_center()
	await _mouse_move(mid)
	await _mouse_down(mid)
	var mid_ok: bool = skills.dragging() and skills_ui.layer == UiWindow.TOP_LAYER
	await _mouse_up(mid)
	_check(mid_ok and skills.is_home(), "WINDOWS: the whole title row is the handle - the gap between its texts takes the press too")

	# --- 拖: 抓着标题挪 (100, -60), 整扇窗口跟着走
	var g: Vector2 = _grab_point("skills")
	await _mouse_move(g)
	await _mouse_down(g)
	await _mouse_move(g + Vector2(100.0, -60.0))
	await _step(1)
	var during := _win_rect("skills")
	_check(skills.dragging() and during.position.is_equal_approx(home.position + Vector2(100.0, -60.0)) and during.size == home.size, "WINDOWS: dragging the title moves the whole window with the mouse  [%s]" % str(during))
	await _mouse_up(g + Vector2(100.0, -60.0))
	await _step(3)
	var moved := _win_rect("skills")
	_check(not skills.dragging() and moved == during and not skills.is_home() and skills.corner() == Vector2i(0, 1) and is_equal_approx(skills_ui._window.anchor_left, 0.0)
		and is_equal_approx(skills_ui._window.anchor_top, 1.0) and skills_ui._window.grow_horizontal == Control.GROW_DIRECTION_END and skills_ui._window.grow_vertical == Control.GROW_DIRECTION_BEGIN,
		"WINDOWS: on release the window anchors itself to the nearest corner of the screen (bottom-left here: its centre is still in the lower half), so that later it grows away from that corner")
	var saved := UiWindow.saved_of("skills")
	_check(saved.size() == 8 and saved[0] == 0.0 and saved[1] == 1.0 and saved[2] == 0.0 and saved[3] == 1.0 and UiWindow.rect_of(saved, Vector2(1280.0, 720.0)).is_equal_approx(moved),
		"WINDOWS: where it was left is written to the settings file - anchors and offsets that add up to the same rectangle  [%s]" % str(saved))
	# 让位: 拖过来的窗口压住了说明面板的最后一行, 那一行收起来, 别的都在
	_check(_help_visible(hud).size() == _help_texts(hud).size() - 1 and not _help_visible(hud).has("1 2 3 4 5 6  quick items      Q E F G H C  cast skills      F1  debug draw      F2  language")
		and _rows_uncovered(hud._help) and hud._help.get_parent().get_global_rect().end.y <= moved.position.y,
		"WINDOWS: a window dragged onto the help panel hides the lines it covers; the other lines stay and the panel shrinks clear of the window")
	await _press("toggle_skills")
	await _step(3)
	_check(not skills_ui.is_open() and _help_visible(hud) == _help_texts(hud) and hud._help.get_parent().get_global_rect().is_equal_approx(help_full), "WINDOWS: closing the window brings every help line back")
	await _press("toggle_skills")
	await _step(3)
	_check(skills_ui.is_open() and _win_rect("skills").position.is_equal_approx(moved.position), "WINDOWS: reopening it finds it where it was dragged to")

	# --- 右键点标题: 回默认的地方, 记着的抹掉
	await _mouse_click(_grab_point("skills"), MOUSE_BUTTON_RIGHT)
	await _step(3)
	_check(skills.is_home() and _win_rect("skills").position.is_equal_approx(home.position) and skills.corner() == Vector2i(0, 1) and UiWindow.saved_of("skills").is_empty()
		and _help_visible(hud) == _help_texts(hud), "WINDOWS: right-clicking the title puts the window back to its default place and drops what was remembered")
	# 拖过之后再只是点一下标题(不挪): 不重新贴角、不记
	await _mouse_click(_grab_point("skills"))
	_check(skills.is_home() and _win_rect("skills").position.is_equal_approx(home.position) and UiWindow.saved_of("skills").is_empty() and skills.corner() == Vector2i(0, 1),
		"WINDOWS: after a drag a plain click on the title anchors nothing and remembers nothing")

	# --- 拖出屏幕: 整扇窗口留在屏幕里
	await _press("toggle_inventory")
	await _step(4)
	var inv_home := _win_rect("inventory")
	await _mouse_move(_grab_point("inventory"))
	await _mouse_down(_grab_point("inventory"))
	await _mouse_move(_grab_point("inventory") + Vector2(-1300.0, -800.0))
	await _step(1)
	var clamped: bool = _win_rect("inventory").position.is_equal_approx(Vector2.ZERO) and _win_rect("inventory").size == inv_home.size
	await _mouse_up(_grab_point("inventory") + Vector2(-1300.0, -800.0))
	await _step(2)
	_check(clamped and _win_rect("inventory").position.is_equal_approx(Vector2.ZERO) and bag.corner() == Vector2i.ZERO and not bag.dragging() and UiWindow.saved_of("inventory").size() == 8,
		"WINDOWS: a window cannot be dragged off the screen - it stops with its top-left at the screen's corner and stays there  [%s]" % str(_win_rect("inventory")))
	await _mouse_click(_grab_point("inventory"), MOUSE_BUTTON_RIGHT)
	await _step(2)
	_check(bag.is_home() and _win_rect("inventory").position.is_equal_approx(inv_home.position) and UiWindow.saved_of("inventory").is_empty(), "WINDOWS: right-click puts the inventory window back to the bottom-right corner")

	# --- 提到最前: 两个窗口叠着的时候, 鼠标按在哪个上哪个就到前面, 这一下也落在它身上。
	#     把技能窗口的标题拖到物品栏窗口自己的标题上: 两个把手叠在同一点, 右键点它是谁的就看谁在上面(右键点标题 = 回默认, 看得出是谁收到的)
	var under: Vector2 = _grab_point("inventory")
	await _drag_window("skills", under - _grab_point("skills"))
	await _step(2)
	var skill_rect := _win_rect("skills")
	_check(skill_rect.intersects(_win_rect("inventory")) and skills_ui.layer == UiWindow.TOP_LAYER and items.layer == bag.base_layer and _grab_point("skills").is_equal_approx(under)
		and _grab_point("inventory").is_equal_approx(under) and skills.corner() == Vector2i(1, 1) and is_equal_approx(skills_ui._window.anchor_left, 1.0)
		and is_equal_approx(skills_ui._window.anchor_right, 1.0) and is_equal_approx(skills_ui._window.anchor_top, 1.0) and is_equal_approx(skills_ui._window.anchor_bottom, 1.0),
		"WINDOWS: a window can be dragged onto another one - the one last touched is on top; released in the lower-right quarter of the screen it anchors to that corner  [skills %s, inventory %s]" % [str(skill_rect), str(_win_rect("inventory"))])
	await _mouse_click(under, MOUSE_BUTTON_RIGHT)
	_check(skills.is_home() and items.hand() == null, "WINDOWS: with the skill window on top, a click where the two overlap goes to the skill window (a right-click on its title sends it home)")
	await _drag_window("skills", under - _grab_point("skills"))
	await _step(2)
	await _mouse_down(inv_home.position + Vector2(600.0, 300.0))   # 物品栏窗口右下角: 没被技能窗口盖住的地方
	await _mouse_up(inv_home.position + Vector2(600.0, 300.0))
	var inv_on_top: bool = items.layer == UiWindow.TOP_LAYER and skills_ui.layer == skills.base_layer and UiWindow.top() == bag
	await _mouse_click(under, MOUSE_BUTTON_RIGHT)
	_check(inv_on_top and not skills.is_home() and bag.is_home() and UiWindow.saved_of("skills").size() == 8 and not UiWindow.saved_of("inventory").is_empty() == false,
		"WINDOWS: pressing the covered window's visible part brings it to the front - now a click where they overlap goes to the inventory (its own title: it is already home), not to the skill window's title underneath")
	skills.go_home()
	await _step(2)
	# 两个窗口在同一个图层里叠着(技能 / 人物属性界面的图层都是 1; 先开一下物品栏把"最前"让给它, 再关掉):
	# 按在技能窗口和人物属性窗口重叠的地方, 画在上面、真正收到这一下的是场景树里排在后面的技能界面——提上去的也得是它
	var was_open: bool = items.is_open()
	if was_open:   # 上一段开着物品栏: 先关掉, 下面的步骤按"关着"算
		await _press("toggle_inventory")
		await _step(2)
	await _press("toggle_character")
	await _step(3)
	await _drag_window("skills", Vector2(300.0, -100.0))
	await _press("toggle_inventory")
	await _step(3)
	var both_base: bool = skills_ui.layer == skills.base_layer and ch.layer == charac.base_layer and items.layer == UiWindow.TOP_LAYER
	await _press("toggle_inventory")
	await _step(3)
	both_base = both_base and skills_ui.layer == skills.base_layer and ch.layer == charac.base_layer
	await _mouse_move(Vector2(500.0, 480.0))
	await _mouse_down(Vector2(500.0, 480.0))
	var later_raised: bool = UiWindow.top() == skills and skills_ui.layer == UiWindow.TOP_LAYER and ch.layer == charac.base_layer
	await _mouse_up(Vector2(500.0, 480.0))
	_check(both_base and _win_rect("skills").intersects(_win_rect("character")) and skills.later_than(charac) and later_raised and not skills.dragging(),
		"WINDOWS: two windows on the same layer overlap - a press where they overlap goes to the one drawn on top (later in the scene tree: the skill window) and raises that one  [skills %s, character %s]" % [str(_win_rect("skills")), str(_win_rect("character"))])
	skills.go_home()
	# 窗口都关着的时候按在它们原来在的地方: 什么也不提(图层不变)
	if skills_ui.is_open():
		await _press("toggle_skills")
	if ch.is_open():
		await _press("toggle_character")
	await _step(3)
	var none_open: bool = not skills_ui.is_open() and not ch.is_open() and not items.is_open()
	var layers0: Array[int] = [skills_ui.layer, ch.layer]
	await _mouse_move(Vector2(500.0, 300.0))
	await _mouse_down(Vector2(500.0, 300.0))
	await _step(1)
	none_open = none_open and skills_ui.layer == layers0[0] and ch.layer == layers0[1]
	await _mouse_up(Vector2(500.0, 300.0))
	_check(none_open, "WINDOWS: a press where a closed window sits raises nothing - only open windows take a press")
	await _press("toggle_skills")   # 后面几段要用开着的技能窗口 / 物品栏窗口
	if was_open:
		await _press("toggle_inventory")
	await _step(3)

	# --- 手里拿着物品: 物品栏界面钉在最前面(它铺满屏幕、接"点到窗口外面"的那一层得在所有窗口上面), 别的窗口提不上去
	var sword := _ref_of(inv, "iron_sword")
	await _mouse_click(items.slot_view(sword).get_global_rect().get_center())
	_check(items.hand() != null and UiWindow.pinned() == bag and items.layer == UiWindow.TOP_LAYER and UiWindow.top() == bag, "WINDOWS: picking up an item pins the inventory UI on top")
	await _mouse_down(_grab_point("skills"))
	await _step(1)
	await _mouse_up(_grab_point("skills"))
	_check(not skills.dragging() and skills_ui.layer == skills.base_layer and skills.is_home() and items.hand() != null and _ground(player.get_parent()).is_empty(),
		"WINDOWS: while an item is held, pressing another window's title neither raises nor drags it - and the item is not dropped")
	await _mouse_click(Vector2(640.0, 80.0), MOUSE_BUTTON_RIGHT)
	_check(items.hand() == null and UiWindow.pinned() == null, "WINDOWS: putting the item back unpins it")
	await _mouse_down(_grab_point("skills"))
	await _step(1)
	var again: bool = skills.dragging() and skills_ui.layer == UiWindow.TOP_LAYER and UiWindow.pinned() == null
	await _mouse_up(_grab_point("skills"))
	_check(again, "WINDOWS: with nothing in hand the same press raises the skill window and starts a drag again")
	skills.go_home()
	# 丢弃确认框开着的时候也一样(确认框的压暗要盖住所有窗口)
	inv.add(ItemDB.item("swift_boots"))
	var boots := Inventory.Ref.bag("equipment", 1)
	for i in Inventory.TAB_GRID.x * Inventory.TAB_GRID.y:
		var s := inv.stack_at(Inventory.Ref.bag("equipment", i))
		if s != null and s.def.id == "swift_boots":
			boots = Inventory.Ref.bag("equipment", i)
	await _mouse_click(items.slot_view(boots).get_global_rect().get_center())
	await _mouse_click(OUTSIDE)
	var confirm_ok: bool = items.confirm_open() and UiWindow.pinned() == bag and items.layer == UiWindow.TOP_LAYER
	await _mouse_down(_grab_point("skills"))
	await _mouse_up(_grab_point("skills"))
	confirm_ok = confirm_ok and not skills.dragging() and skills_ui.layer == skills.base_layer and items.confirm_open()
	items.cancel_confirm()
	_check(confirm_ok and items.hand() == null and UiWindow.pinned() == null, "WINDOWS: with the drop confirmation open the inventory UI stays pinned on top - other windows cannot be raised over it")
	await _press("toggle_inventory")
	await _step(2)
	# 商店的确认框(卖稀有装备先问一句)开着的时候反过来: 商店界面钉在最前面, 开着的物品栏窗口提不上去——
	# 确认框的 Cancel 正好落在物品栏窗口的格子上, 物品栏要是被提上去, 这一下就落在格子上(把东西拿起来), 确认框关不掉
	inv.add(ItemDB.item("swift_boots"))
	shop.open("general_store")
	await _press("toggle_inventory")
	await _step(4)
	shop._select_tab(1)
	await _step(3)
	var listed := {}
	for i in shop.row_count():
		listed[shop.row(i).def.id] = i
	var bi: int = listed.get("swift_boots", -1)
	while bi >= 0 and not shop._scroll.get_global_rect().encloses(shop.row(bi).get_global_rect()):
		await _mouse_wheel(shop._scroll.get_global_rect().get_center())
	var boots_left: int = inv.count_of("swift_boots")
	await _mouse_click(shop.row(bi).get_global_rect().get_center())
	var shop_pin: bool = bi >= 0 and shop.confirm_open() and UiWindow.pinned() == shop_w and shop.layer == UiWindow.TOP_LAYER and items.layer == bag.base_layer \
		and bag.is_home() and items.hand() == null
	await _mouse_down(_grab_point("inventory"))
	await _step(1)
	await _mouse_up(_grab_point("inventory"))
	shop_pin = shop_pin and not bag.dragging() and items.layer == bag.base_layer and bag.is_home() and shop.confirm_open()
	await _mouse_click(shop.confirm_cancel().get_global_rect().get_center())
	_check(shop_pin and not shop.confirm_open() and items.hand() == null and inv.count_of("swift_boots") == boots_left and shop.is_open() and UiWindow.pinned() == null,
		"WINDOWS: with the shop's confirmation open it is the shop UI that is pinned on top - the inventory window under its buttons cannot be raised, so a click on Cancel cancels and picks up nothing")
	# 商店的窗口也拖得动: 抓着标题挪 (40, -30); 右键回默认的地方
	var shop_home: Rect2 = shop.window().get_global_rect()
	await _drag_window("shop", Vector2(40.0, -30.0))
	await _step(2)
	var shop_moved: Rect2 = shop.window().get_global_rect()
	await _mouse_click(_grab_point("shop"), MOUSE_BUTTON_RIGHT)
	await _step(2)
	_check(shop_moved.position.is_equal_approx(shop_home.position + Vector2(40.0, -30.0)) and shop_moved.size == shop_home.size and shop.window().get_global_rect().is_equal_approx(shop_home)
		and UiWindow.saved_of("shop").is_empty(), "WINDOWS: the shop window drags by its title like the others - a right-click puts it back  [moved %s]" % str(shop_moved))
	shop.closed_by_game()
	await _press("toggle_inventory")
	await _step(2)
	# 人物属性窗口标题的中间(名字和等级之间的弹簧)也归标题这一行
	await _press("toggle_character")
	await _step(4)
	mid = charac.handle.get_global_rect().get_center()
	await _mouse_move(mid)
	await _mouse_down(mid)
	mid_ok = charac.dragging()
	await _mouse_up(mid)
	_check(mid_ok and charac.is_home(), "WINDOWS: ...and the character window's title too")
	await _press("toggle_character")
	await _step(3)

	# --- 让位(默认摆法): 人物属性窗口 510 高、顶在 106, 压进说明面板——被它压到的那几行收起来(城镇里的 6 行说明全压到了), 标题和街区那一行还在, 留下的行没有被压着
	await _press("toggle_character")
	await _step(4)
	var vis := _help_visible(hud)
	_check(vis.size() == 2 and vis[0] == "ELMSFORD" and vis[1].begins_with("TOWN") and _rows_uncovered(hud._help)
		and hud._help.get_parent().get_global_rect().end.y <= _win_rect("character").position.y + UiKit.PANEL_BOTTOM and _help_texts(hud).size() == 8 and _help_texts(hud) == PackedStringArray([
			"ELMSFORD", "TOWN  ·  Market Square", "Move      WASD / ↑←↓→ (x2 = dash)        Jump  Space        Attack  J  (x3 = combo)",
			"Command    tap a direction, then J / Space / Q / E: casts the skill, 20% MP back", "World map     N  ->  pick a continent, a dungeon and a difficulty",
			"Travel     street's edge  ->  next district        back-wall gates  ->  that region's map", "I  inventory      K  skills      P  character      L  quests      X  talk      Escape  menu",
			"1 2 3 4 5 6  quick items      Q E F G H C  cast skills      F1  debug draw      F2  language"]),
		"WINDOWS: the character window cannot help covering the help panel - the lines it covers are hidden (all six help lines in town), the title and the district line stay on show  [%s]" % str(vis))
	await _press("toggle_character")
	await _step(3)
	_check(hud._help.get_parent().get_global_rect().is_equal_approx(help_full) and _help_visible(hud).size() == 8, "WINDOWS: closing it brings the whole help panel back")
	# 城镇小地图的面板也一样
	var town_panel_full: Rect2 = hud.town_panel().get_global_rect()
	await _press("toggle_inventory")
	await _step(2)
	await _drag_window("inventory", Vector2(16.0, -294.0))
	await _step(3)
	_check(bag.corner() == Vector2i(1, 0) and not hud.town_panel().visible and not hud.town_map().is_visible_in_tree() and not hud._town_title.is_visible_in_tree()
		and _rows_uncovered(hud._town_panel) and not hud._labels["town_place"].is_visible_in_tree() and hud.town_map().map != null,
		"WINDOWS: a window dragged over the whole town map panel hides all of its rows the same way - and with no row left, the panel itself  [panel %s, window %s]" % [str(hud.town_panel().get_global_rect()), str(_win_rect("inventory"))])
	# 小地图藏着的时候鼠标停在它原来在的地方(现在是那个窗口上面): 不算停在街区上, 焦点不变
	var tm: TownMap = hud.town_map()
	var focus0: Place = tm.focus()
	await _mouse_move(tm.global_position + tm.cell_rect(Vector2i(-1, 0)).get_center())
	await _step(2)
	_check(tm.focus() == focus0 and tm.hovered() == null and not hud.town_panel().visible, "WINDOWS: with the town map hidden under a window the mouse over where it was hovers no district - the focus stays")
	await _mouse_click(_grab_point("inventory"), MOUSE_BUTTON_RIGHT)
	await _step(3)
	_check(hud.town_panel().get_global_rect().is_equal_approx(town_panel_full) and hud.town_map().is_visible_in_tree() and hud._town_title.is_visible_in_tree(), "WINDOWS: moving the window away brings the panel back")

	# --- 提示框不压窗口带的最下面: 停在纸娃娃最下面一排的格子上, 提示框翻到鼠标上面
	await _mouse_move(items.slot_view(Inventory.Ref.equip("belt")).get_global_rect().get_center())
	var tip: Rect2 = items._tooltip.get_global_rect()
	_check(items._tooltip.visible and tip.end.y <= 720.0 - UiKit.WINDOW_BOTTOM and tip.end.y <= items._mouse.y - 17.9 and tip.size.y > 60.0,
		"WINDOWS: a tooltip near the bottom of a window flips above the mouse instead of covering the bottom of the window band  [%s]" % str(tip))
	# 右边放不下翻到左边: 把铁剑挪到装备页第一行最右边那一格(离屏幕右边只有几十像素)再停上去
	inv.transfer(Inventory.Ref.bag("equipment", 0), Inventory.Ref.bag("equipment", 5))
	await _step(2)
	await _mouse_move(items.slot_view(Inventory.Ref.bag("equipment", 5)).get_global_rect().get_center())
	await _step(2)
	var tip_r: Rect2 = items._tooltip.get_global_rect()
	_check(items._tooltip.visible and items._tt_name.text == "Iron Sword" and tip_r.end.x <= 1280.0 and tip_r.end.x <= items._mouse.x - 17.9 and tip_r.size.x > 200.0,
		"WINDOWS: a tooltip that would run off the right edge of the screen flips to the left of the mouse  [tooltip %s, mouse %s, name %s]" % [str(tip_r), str(items._mouse), items._tt_name.text])
	inv.transfer(Inventory.Ref.bag("equipment", 5), Inventory.Ref.bag("equipment", 0))
	await _mouse_move(Vector2(640.0, 150.0))

	# --- 地牢里: 技能窗口还压着说明面板的最后一行(273 ~ 293)、物品栏窗口压着状态面板的底下三行——都让位; 横幅在两块面板的下面
	await _drop(main)
	main = await _spawn_main()
	hud = main.get_node("HUD")
	items = main.get_node("ItemUI")
	skills_ui = main.get_node("SkillUI")
	ch = main.get_node("CharacterUI")
	clear_ui = main.get_node("ClearUI")
	skills = UiWindow.find("skills")
	bag = UiWindow.find("inventory")
	charac = UiWindow.find("character")
	results = UiWindow.find("results")
	var status_full: Rect2 = hud.status_panel().get_global_rect()
	help_full = hud._help.get_parent().get_global_rect()
	_check(_help_texts(hud).size() == 11 and is_equal_approx(help_full.end.y, 305.0) and is_equal_approx(status_full.end.y, 332.0), "WINDOWS: in a dungeon the help panel reaches down to 305 and the status panel to 332 (no window open)")
	await _press("toggle_skills")
	await _step(4)
	vis = _help_visible(hud)
	_check(vis.size() == 10 and not vis.has("R  play again (new layout)        B  back to town        F1  debug draw      F2  language") and vis.has("1 2 3 4 5 6  quick items      Q E F G H C  cast skills      F3  status panel")
		and _rows_uncovered(hud._help) and skills.is_home(), "WINDOWS: the skill window (top 277) still reaches over the dungeon help panel's last line - that one line hides, the other ten stay on show")
	await _press("toggle_inventory")
	await _step(4)
	_check(hud._rule_label.is_visible_in_tree() == false and not hud._labels["monsters"].is_visible_in_tree() and not hud._labels["points"].is_visible_in_tree()
		and hud._labels["room"].is_visible_in_tree() and hud._labels["kind"].is_visible_in_tree() and hud._labels["explored"].is_visible_in_tree() and hud._minimap.is_visible_in_tree()
		and hud._player_title.is_visible_in_tree() and hud._dungeon_title.is_visible_in_tree() and _rows_uncovered(hud._status),
		"WINDOWS: the inventory window (top 294) covers the bottom of the status panel - the hit rule and the last two rows hide; the minimap and the other rows stay")
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _step(4)
	_check(hud._rule_label.is_visible_in_tree() and hud._labels["points"].is_visible_in_tree() and hud.status_panel().get_global_rect().is_equal_approx(status_full)
		and hud._help.get_parent().get_global_rect().is_equal_approx(help_full), "WINDOWS: with the windows closed both panels are whole again")
	# 结算画面弹出来的时候提到最前面: 开着的物品栏 / 人物属性窗口盖不住它
	await _press("toggle_inventory")
	await _press("toggle_character")
	await _step(3)
	clear_ui.show_results(RunLog.new(_test_dungeon_def(), null, 1))
	_check(clear_ui.is_open() and clear_ui.layer == UiWindow.TOP_LAYER and items.layer == bag.base_layer and ch.layer == charac.base_layer and UiWindow.top() == results
		and _win_rect("results").intersects(_win_rect("inventory")) and _win_rect("results").intersects(_win_rect("character")),
		"WINDOWS: the results window pops up in front of the open inventory and character windows (it overlaps both at its place above the bottom row)")
	# 横幅夹在左上角的说明面板和结算画面之间(结算画面要开着才量得出它摆出来的矩形: 没显示过的时候是收起来的), 画在所有窗口的上面、提示框的下面
	_check(hud._banner.get_global_rect().position.y > help_full.end.y and hud._banner.get_global_rect().end.y <= _win_rect("results").position.y
		and is_equal_approx(hud._banner.get_global_rect().position.y, hud.BANNER_TOP) and is_equal_approx(hud._banner.size.y, hud.BANNER_HEIGHT)
		and (hud._banner.get_parent() as CanvasLayer).layer == hud.BANNER_LAYER
		and hud.BANNER_LAYER > UiWindow.TOP_LAYER and hud.BANNER_LAYER < 10,   # 物品栏界面的提示框在 10, 技能界面的在 11
		"WINDOWS: the banner sits between the top-left help panel and the results window - below the one (it used to rest on the panel's bottom edge), clear of the other - on a layer above every window, under the tooltips  [banner %s, help %s, results %s]"
			% [str(hud._banner.get_global_rect()), str(help_full), str(_win_rect("results"))])
	# 结算画面也拖得动(抓着标题); 右键回默认的地方
	var results_home: Rect2 = _win_rect("results")
	await _drag_window("results", Vector2(-30.0, -20.0))
	await _step(2)
	var results_moved: Rect2 = _win_rect("results")
	await _mouse_click(_grab_point("results"), MOUSE_BUTTON_RIGHT)
	await _step(2)
	_check(results_moved.position.is_equal_approx(results_home.position + Vector2(-30.0, -20.0)) and _win_rect("results").is_equal_approx(results_home)
		and UiWindow.saved_of("results").is_empty(), "WINDOWS: the results window drags by its title too - a right-click puts it back  [moved %s]" % str(results_moved))
	# 截图用的开关: 三块面板整个收起来 / 放回来
	clear_ui.hide_results()
	await _press("toggle_inventory")
	await _press("toggle_character")
	await _step(4)
	hud.set_panels_hidden(true)
	var stashed: bool = not hud._help.get_parent().visible and not hud.status_panel().visible
	hud.set_panels_hidden(false)
	_check(stashed and hud._help.get_parent().visible and hud.status_panel().visible and _help_visible(hud).size() == 11, "WINDOWS: set_panels_hidden takes both top panels away for a shot (the zoomed-out room captures) and brings them back")
	await _drop(main)

# ---------------------------------------------------------------- 技能树的滚动
## 技能窗口里露出来的那一块(视口)固定 5 列 x 4 行: 树比它大就滚(滚轮 / 滚动条), 窗口的高度不跟着树的行数长;
## 滚出视口的格子鼠标够不着(引擎裁掉了输入, _slot_at 也不认); reveal() 把一个技能滚进视口
func _test_skill_tree_scroll() -> void:
	var main := await _spawn()
	var player := _player(main)
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(4)
	var scroll: ScrollContainer = skills_ui._tree_scroll
	var tree: Control = skills_ui._tree
	var win: Rect2 = skills_ui._window.get_global_rect()
	player.level = 15
	player.skills.add_sp(35)
	var phantom: SkillSlot = skills_ui.tree_slot("phantom_double")
	var focus: SkillSlot = skills_ui.tree_slot("focus")
	_check(SkillDB.tree_size() == Vector2i(5, 8) and scroll.get_global_rect().size.is_equal_approx(skills_ui.TREE_VIEW) and tree.size.is_equal_approx(Vector2(304.0, 304.0))
		and scroll.get_v_scroll_bar().visible and not scroll.get_h_scroll_bar().visible,
		"SKILL TREE: the 5 x 5 tree the character sees (304 x 304, 16 px between slots; the table as a whole has three more rows for the sorceress's own skills alone - rows 6 to 8) is taller than the window's 320 x 240 viewport - a vertical scrollbar shows, no horizontal one")
	_check(is_equal_approx(win.size.x, 348.0) and win.position.is_equal_approx(Vector2(16.0, 277.0)) and is_equal_approx(win.end.y, 720.0 - UiKit.WINDOW_BOTTOM)
		and is_equal_approx(win.size.y, 339.0), "SKILL TREE: the window stays 348 wide with the scrollbar on show, and 80 px shorter than with all five rows on show  [%s]" % str(win))
	_check(scroll.scroll_vertical == 0 and skills_ui._shown(focus) and not skills_ui._shown(phantom) and phantom.get_global_rect().position.y >= scroll.get_global_rect().end.y
		and skills_ui._slot_at(phantom.get_global_rect().get_center()) == null and skills_ui._slot_at(focus.get_global_rect().get_center()) == focus,
		"SKILL TREE: scrolled to the top, the fifth row is out of the viewport - the mouse cannot hit it; the rows in view can be hit as usual")
	# 滚出视口的格子上真的点不到: 引擎不把鼠标给被裁掉的控件。鼠标停在第 5 行所在的位置(视口外面, 是窗口下面的提示行)不出提示框
	await _mouse_move(phantom.get_global_rect().get_center())
	_check(not skills_ui._tooltip.visible and skills_ui.is_open(), "SKILL TREE: hovering where a scrolled-out slot sits shows no tooltip")
	# 滚轮: 停在格子上面滚(格子自己吃鼠标, 事件冒泡到视口)
	await _mouse_wheel(focus.get_global_rect().get_center())
	_check(scroll.scroll_vertical > 0 and skills_ui._shown(focus), "SKILL TREE: the mouse wheel over the tree scrolls it (%d px)" % scroll.scroll_vertical)
	# 滚到一半、只露出来一截的格子: 露出来的那一截也不接鼠标
	scroll.scroll_vertical = 32
	await _step(2)
	var top_slot: SkillSlot = skills_ui.tree_slot("basic_mastery")
	var strip: Rect2 = top_slot.get_global_rect().intersection(scroll.get_global_rect())
	_check(strip.size.y > 8.0 and strip.size.y < ItemSlot.SIZE and not skills_ui._shown(top_slot) and skills_ui._slot_at(strip.get_center()) == null,
		"SKILL TREE: a slot that is only half scrolled into view does not count as shown either - the strip of it that peeks in takes no clicks  [strip %s]" % str(strip))
	# reveal: 把第 5 行的技能滚进视口(第 5 行比视口放得下的多 64 px); 滚进来之后提示框、+ 都点得到
	skills_ui.reveal("phantom_double")
	await _step(2)
	_check(scroll.scroll_vertical == 64 and skills_ui._shown(phantom) and not skills_ui._shown(skills_ui.tree_slot("basic_mastery"))
		and skills_ui._slot_at(phantom.get_global_rect().get_center()) == phantom and scroll.get_global_rect().encloses(phantom.get_global_rect()),
		"SKILL TREE: reveal() scrolls a skill into the viewport - the fifth row sits 64 px below what the viewport can show; its slots can be hit now")
	await _mouse_move(phantom.get_global_rect().get_center())
	_check(skills_ui._tooltip.visible and skills_ui._tt_name.text == "Phantom Double", "SKILL TREE: hovering a skill scrolled into view shows its tooltip")
	var sp0: int = player.skills.sp_left()
	await _mouse_click(phantom.get_global_rect().position + SkillSlot.PLUS.get_center())
	_check(player.skills.rank("phantom_double") == 1 and player.skills.sp_left() == sp0 - SkillDB.skill("phantom_double").sp_cost(1), "SKILL TREE: clicking + on a skill that was scrolled into view learns it")
	# 滚动之后从树里拖到技能栏: 按格子在屏幕上的位置算
	await _mouse_drag(phantom.get_global_rect().get_center(), skills_ui.bar_slot(3).get_global_rect().get_center())
	_check(player.skills.slot_skill(3) == "phantom_double", "SKILL TREE: dragging a skill from the scrolled tree onto the bar still works")
	# 已经整个露在视口里的不滚; 关了再开还停在滚到的地方
	skills_ui.reveal("phantom_double")
	await _step(2)
	_check(scroll.scroll_vertical == 64, "SKILL TREE: reveal() leaves the viewport alone when the skill is already in view")
	await _press("toggle_skills")
	await _press("toggle_skills")
	await _step(3)
	_check(skills_ui.is_open() and scroll.scroll_vertical == 64 and skills_ui._window.get_global_rect().size.is_equal_approx(Vector2(348.0, 339.0)), "SKILL TREE: closing and reopening the window keeps the tree where it was scrolled to")
	skills_ui.reveal("basic_mastery")
	await _step(2)
	_check(scroll.scroll_vertical == 0 and skills_ui._shown(focus) and not skills_ui._shown(phantom), "SKILL TREE: reveal() scrolls back up for a skill that is scrolled out above the viewport")
	await _drop(main)

# ---------------------------------------------------------------- 记着的窗口位置: 设置文件
## 拖过之后的位置记在设置文件里: 重开一份场景还在; 写坏的条目当没写; 读进来 / 窗口内容变长之后跑到屏幕外面的那一截挪回来;
## 这个文件里别的段(语言选择)和别的条目不动
func _test_window_settings() -> void:
	# 各种写坏的摆法都不收
	var bad := [null, "left", [0, 1, 0, 1, -348, -104, -16, -104, 0], [0, 1, 0, 1, -348, "x", -16, -104], [0, 1, 0, 1, -348, NAN, -16, -104], [0, 1, 0, 1, -348, INF, -16, -104],
		[0, 1, 0, 1, true, -104, -16, -104], [0.5, 1, 0.5, 1, -320, -252, 320, 0], [0, 1, 1, 1, -348, -104, -16, -104], [1, 1, 1, 1, -642, -322]]
	var bad_ok := true
	for p in bad:
		bad_ok = bad_ok and not UiWindow.valid(p)
	var good := PackedFloat32Array([1, 0, 1, 0, -400, 16, -152, 496])
	_check(bad_ok and UiWindow.valid([0, 1, 0, 1, -348.0, -339.0, -16.0, -104.0]) and UiWindow.valid(good) and UiWindow.rect_of(good, Vector2(1280.0, 720.0)).is_equal_approx(Rect2(880.0, 16.0, 248.0, 480.0)),
		"WINDOW SETTINGS: a remembered placement has to be 8 finite numbers anchored to one corner of the screen - anything else is ignored")
	# 文件里记着: 人物属性窗口贴着右上角; 商店窗口贴着左上角、顶在 450(空货单的时候底边在 665; 买页 13 件货占满 6 行, 从 450 往下长就出屏幕了); 结算画面记的地方有一截在屏幕外面;
	# 技能窗口 / 物品栏窗口的条目是写坏的
	var cfg := ConfigFile.new()
	cfg.set_value("locale", "locale", "en")
	cfg.set_value(UiWindow.SECTION, "character", [1, 0, 1, 0, -400, 16, -152, 496])
	cfg.set_value(UiWindow.SECTION, "shop", [0, 0, 0, 0, 16, 450, 476, 665])
	cfg.set_value(UiWindow.SECTION, "results", [0, 0, 0, 0, 1100, 600, 1740, 852])
	cfg.set_value(UiWindow.SECTION, "skills", "nonsense")
	cfg.set_value(UiWindow.SECTION, "inventory", [1, 1, 1, 1, -642, -322])
	cfg.save(UiWindow.save_path)
	var main := await _spawn()
	var inv := _player(main).inventory
	var ch: CanvasLayer = main.get_node("CharacterUI")
	var shop: ShopUI = main.get_node("ShopUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var clear_ui: ClearUI = main.get_node("ClearUI")
	await _press("toggle_character")
	await _press("toggle_skills")
	await _press("toggle_inventory")
	shop.open("general_store")
	shop._select_tab(ShopUI.Tab.BUYBACK)   # 同一帧里换到空的回购页: 窗口还没排过版, 开出来是矮的, 先看它待没待在记下的地方
	clear_ui.show_results(RunLog.new(_test_dungeon_def(), null, 1))
	await _step(6)
	_check(_win_rect("character").is_equal_approx(Rect2(880.0, 16.0, 248.0, 540.0)) and UiWindow.find("character").corner() == Vector2i(1, 0) and not UiWindow.find("character").is_home()
		and ch.is_open(), "WINDOW SETTINGS: a window with a remembered placement opens where it was left - here the character window anchored to the top right  [%s]" % str(_win_rect("character")))
	_check(skills_ui.is_open() and UiWindow.find("skills").is_home() and _win_rect("skills").position.is_equal_approx(Vector2(16.0, 277.0)) and items.is_open()
		and UiWindow.find("inventory").is_home() and _win_rect("inventory").position.is_equal_approx(Vector2(622.0, 294.0)),
		"WINDOW SETTINGS: entries that cannot be used (a string, a list of six numbers) are ignored - those windows open at their default places")
	_check(_win_rect("results").is_equal_approx(Rect2(640.0, 468.0, 640.0, 252.0)) and UiWindow.find("results").corner() == Vector2i.ZERO,
		"WINDOW SETTINGS: a remembered placement that reaches off the screen is pulled back onto it  [%s]" % str(_win_rect("results")))
	clear_ui.hide_results()
	_check(shop.row_count() == 0 and shop.window().get_global_rect().is_equal_approx(Rect2(16.0, 450.0, 460.0, 215.0)) and UiWindow.find("shop").corner() == Vector2i.ZERO,
		"WINDOW SETTINGS: the shop window opens where it was remembered, anchored to the top left  [%s]" % str(shop.window().get_global_rect()))
	# 买页 13 件货占满 6 行: 贴着上边往下长, 从 450 长到底边在 797——出屏幕了, 被挪回屏幕里
	shop._select_tab(0)
	await _step(5)
	_check(shop.row_count() == 13 and shop.window().get_global_rect().is_equal_approx(Rect2(16.0, 373.0, 460.0, 347.0)) and is_equal_approx(shop.window().get_global_rect().end.y, 720.0),
		"WINDOW SETTINGS: grown too tall for its remembered place (13 goods, six rows), the window is shifted back onto the screen  [%s]" % str(shop.window().get_global_rect()))
	var potion := ItemDB.item("potion_hp_small")
	for i in 9:
		inv.add(potion, potion.max_stack)
	shop._select_tab(1)
	await _step(5)
	var r: Rect2 = shop.window().get_global_rect()
	_check(shop.row_count() >= 9 and is_equal_approx(r.size.y, 347.0) and r.position.is_equal_approx(Vector2(16.0, 373.0)) and is_equal_approx(r.end.y, 720.0)
		and UiWindow.find("shop").corner() == Vector2i.ZERO, "WINDOW SETTINGS: anchored to the top, the window grows downward when its list gets longer - and is shifted back so that it stays on the screen  [%s]" % str(r))
	shop.closed_by_game()

	# --- 拖出来的位置写进文件: 挪了技能窗口之后, 语言那一段和别的条目都还在; 重开一份场景, 窗口还在拖到的地方
	await _drag_window("skills", Vector2(184.0, 23.0))
	await _step(3)
	var left := _win_rect("skills")
	var cfg2 := ConfigFile.new()
	cfg2.load(UiWindow.save_path)
	var kept: bool = cfg2.get_value("locale", "locale", "") == "en" and cfg2.get_value(UiWindow.SECTION, "character", []) == [1, 0, 1, 0, -400, 16, -152, 496] \
		and cfg2.get_value(UiWindow.SECTION, "inventory", []) == [1, 1, 1, 1, -642, -322]
	_check(kept and left.position.is_equal_approx(Vector2(200.0, 300.0)) and UiWindow.saved_of("skills").size() == 8, "WINDOW SETTINGS: dragging writes that window's placement to the file and leaves the rest of the file alone")
	I18n.set_locale("zh_CN")
	I18n.set_locale("en")
	_check(UiWindow.saved_of("skills").size() == 8 and UiWindow.saved_of("character").size() == 8, "WINDOW SETTINGS: switching the language (it is remembered in the same file) leaves the window placements alone")
	await _drop(main)
	main = await _spawn()
	skills_ui = main.get_node("SkillUI")
	var hud: CanvasLayer = main.get_node("HUD")
	await _press("toggle_skills")
	await _step(4)
	_check(skills_ui.is_open() and _win_rect("skills").position.is_equal_approx(Vector2(200.0, 300.0)) and UiWindow.find("skills").corner() == Vector2i(0, 1) and not UiWindow.find("skills").is_home()
		and hud._help.get_parent().get_global_rect().end.y < 300.0, "WINDOW SETTINGS: a fresh scene starts with the window where it was dragged to (anchored bottom-left: its centre is in the lower half)")
	await _mouse_click(_grab_point("skills"), MOUSE_BUTTON_RIGHT)
	await _step(3)
	var cfg3 := ConfigFile.new()
	cfg3.load(UiWindow.save_path)
	_check(UiWindow.find("skills").is_home() and _win_rect("skills").position.is_equal_approx(Vector2(16.0, 277.0)) and not cfg3.has_section_key(UiWindow.SECTION, "skills")
		and cfg3.has_section_key(UiWindow.SECTION, "character") and cfg3.get_value("locale", "locale", "") == "en",
		"WINDOW SETTINGS: right-clicking the title drops only that window's entry from the file - the others and the language stay")
	# 人物属性窗口记在 (880, 16), 重开之后还在那儿; 右键点它的标题回默认的地方、抹掉这一条(套过记着的摆法之后, 默认的那一份还在)
	await _press("toggle_character")
	await _step(4)
	var back: bool = _win_rect("character").position.is_equal_approx(Vector2(880.0, 16.0)) and not UiWindow.find("character").is_home()
	await _mouse_click(_grab_point("character"), MOUSE_BUTTON_RIGHT)
	await _step(4)
	var cfg4 := ConfigFile.new()
	cfg4.load(UiWindow.save_path)
	_check(back and _win_rect("character").position.is_equal_approx(Vector2(372.0, 76.0)) and UiWindow.find("character").is_home() and not cfg4.has_section_key(UiWindow.SECTION, "character"),
		"WINDOW SETTINGS: ...the other remembered window is back where it was left too - and right-clicking its title takes it to the default place even then")
	UiWindow.forget("character")
	UiWindow.forget("shop")
	UiWindow.forget("results")
	UiWindow.forget("inventory")
	_check(UiWindow.saved().is_empty(), "WINDOW SETTINGS: forget() clears the entries")
	await _drop(main)

## 抓着 key 这个窗口的标题时按下的那个点: 标题行靠左的地方(右边可能有按钮)
func _grab_point(key: String) -> Vector2:
	return UiWindow.find(key).handle.get_global_rect().position + Vector2(30.0, 12.0)

## 抓着 key 这个窗口的标题拖动 by 这么远(按下 -> 挪过去 -> 松开)
func _drag_window(key: String, by: Vector2) -> void:
	await _mouse_drag(_grab_point(key), _grab_point(key) + by)

## box 里看得见的行都没有被开着的窗口压着(让位的保证: 被压到的行收起来, 留下的整行露在外面; 嵌着的一列也一行一行看)
func _rows_uncovered(box: Node) -> bool:
	var covers := UiWindow.open_rects()
	for child in box.get_children():
		if child is BoxContainer:
			if not _rows_uncovered(child):
				return false
			continue
		var c := child as Control
		if c == null or not c.is_visible_in_tree():
			continue
		for r in covers:
			if c.get_global_rect().intersects(r):
				return false
	return true

# ---------------------------------------------------------------- 职业 / 特性的界面
## 人物窗口(标题是名字、第一行职业)、HUD 的特殊能力条跟着职业换; 技能树只画这个职业看得到的(转职 / 觉醒之后重建), 树里右键锁 / 解锁指令;
## 特性窗口(任务手册标题旁的 Traits 开: 点数、清单、学、重置、Esc 的次序、手里拿着物品点上去); 转职任务在任务手册里的奖励行;
## 头顶的飘字(转职 / 觉醒、升级带的 TP); 换语言
func _test_jobs_ui() -> void:
	Game.new_name = "Ada"   # 选人界面上起的名字: 开局新建的人物带着它
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var hud: CanvasLayer = main.get_node("HUD")
	var character_ui: CanvasLayer = main.get_node("CharacterUI")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var quest_ui: QuestUI = main.get_node("QuestUI")
	var traits_ui: CanvasLayer = main.get_node("TraitUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	var book := player.skills
	var quests := player.quests

	# ---- 人物窗口: 标题是人物的名字(不翻译), 第一行是职业; HUD 的标题也是名字
	var aura = hud.special_bar()
	_check(hud._player_title.text == "Ada" and player.player_name == "Ada" and aura != null and aura.caption == "Battle Aura" and player.class_id == "swordsman",
		"JOB UI: the HUD names the character (the name given at creation) and shows his class's gauge")
	await _press("toggle_character")
	await _step(4)
	var win: Rect2 = character_ui._window.get_global_rect()
	_check(character_ui.is_open() and character_ui._title.text == "Ada" and hud._player_title.text == "Ada" and character_ui._rows["class"]["value"] == "Swordsman" \
		and character_ui._rows["class"]["bonus"] == "" and win.position.y < 100.0 and is_equal_approx(win.position.x, 372.0) and win.end.x <= 628.0,
		"JOB UI: the character window is titled with the character's name; its first row is the class (the window one row taller than before)  [%s]" % str(win))
	# 名字太长: 标题里放不下的后面省略号, 窗口不被它撑宽(还是 248, 不压到旁边的物品栏窗口上); 鼠标停在标题上看全名
	player.player_name = "WWWWWWWWWWWW"
	character_ui.retranslate()
	await _step(2)
	var long_name: Rect2 = character_ui._window.get_global_rect()
	var trimmed: bool = character_ui._title.text == "WWWWWWWWWWWW" and character_ui._title.tooltip_text == "WWWWWWWWWWWW" and character_ui._name_trimmed()
	player.player_name = "Ada Lovelace"
	character_ui.retranslate()
	await _step(2)
	_check(is_equal_approx(long_name.size.x, 248.0) and long_name.end.x <= 620.0 and trimmed and not character_ui._name_trimmed() and character_ui._title.tooltip_text == "" \
		and is_equal_approx(character_ui._window.get_global_rect().size.x, 248.0) and character_ui._title.text == "Ada Lovelace" and character_ui._title.get_global_rect().size.x == 170.0,
		"JOB UI: a name too long for the window's title is trimmed with an ellipsis (the full name in its tooltip) - the window stays 248 wide instead of covering the inventory window; a name that fits has no tooltip  [%s vs %s]"
		% [str(long_name), str(character_ui._window.get_global_rect())])
	player.player_name = "Ada"
	character_ui.retranslate()
	await _step(2)

	# ---- 技能树只画这个职业看得到的
	var seen := PackedStringArray()
	for def in SkillDB.skills_for("swordsman"):
		seen.append(def.id)
	_check(skills_ui.tree_ids() == seen and seen.size() == 19 and not seen.has("saint_edge") and not seen.has("rage_swing") and not seen.has("god_blade") \
		and skills_ui.tree_slot("saint_edge") == null and skills_ui.tree_slot("rising_slash") != null and SkillDB.tree_size(SkillDB.skills_for("swordsman")) == Vector2i(5, 5),
		"JOB UI: the skill tree draws only what the class can see - the other classes' skills have no slot")

	# ---- 特性窗口: 任务手册标题旁的 Traits 开它
	_check(not traits_ui.is_open() and traits_ui.row_count() == 0 and quest_ui.traits_button() != null and quest_ui.traits_button().text == "Traits" \
		and UiWindow.find("traits") != null and UiWindow.find("traits").base_layer == 1 and traits_ui.layer == 1 and items.extra_areas.has(traits_ui.window()),
		"JOB UI: the trait window starts closed; it is a draggable window on layer 1 that counts as a window to the inventory (a held item is not dropped on it)")
	await _press("toggle_quests")
	await _step(2)
	await _mouse_click(quest_ui.traits_button().get_global_rect().get_center())
	await _step(2)
	_check(traits_ui.is_open() and quest_ui.is_open() and not player.input_locked and traits_ui.title_text() == "TRAITS" \
		and is_equal_approx(traits_ui.window().get_global_rect().get_center().x, 640.0) and is_equal_approx(traits_ui.window().get_global_rect().position.y, 90.0) \
		and traits_ui.window().get_global_rect().end.y <= 720.0 - UiKit.WINDOW_BOTTOM and is_equal_approx(traits_ui.window().get_global_rect().size.x, 340.0) and traits_ui.qp_text() == "QP 0" and traits_ui.tp_text() == "TP 0" \
		and traits_ui.note_text() == "QP from quests  ·  TP from level-ups (Lv.10 on)" and traits_ui.hint_text() == "Escape  close      click a row: learn one rank" \
		and traits_ui.reset_button().text == "Reset" and traits_ui.status_text() == "",
		"JOB UI: the Traits button of the quest handbook opens the trait window in the middle of the screen - the points left, where they come from, how to work it")
	_check(traits_ui.row_count() == 7 and traits_ui.row_id(0) == "might" and traits_ui.row_id(1) == "vitae" and traits_ui.row_id(2) == "quick_step" and traits_ui.row_id(3) == "iron_skin" \
		and traits_ui.row_id(4) == "keen_eye" and traits_ui.row_id(5) == "reinforce_rising_slash" and traits_ui.row_id(6) == "reinforce_aura_burst",
		"JOB UI: the list is the trait table's - the QP traits first, then the TP ones")
	_check(traits_ui.row_name_text(0) == "Might" and traits_ui.row_rank_text(0) == "Lv.0/5" and traits_ui.row_effect_text(0) == "Strength +10  (+15)" and traits_ui.row_cost_text(0) == "1 QP" \
		and traits_ui.row_effect_text(1) == "HP MAX +40  (+80)" and traits_ui.row_cost_text(2) == "Lv.3" \
		and traits_ui.row_effect_text(3) == "Physical Defense +30  (+30)  ·  Magic Defense +30  (+30)" and traits_ui.row_effect_text(4) == "Physical Critical Rate +1%  (+2%)" \
		and traits_ui.row_effect_text(5) == "Rising Slash damage  +8%  (+16%)" and traits_ui.row_effect_text(6) == "Aura Burst damage  +10%  (+20%)" and traits_ui.row_cost_text(6) == "2 TP",
		"JOB UI: each row shows the name, the rank, the effect (the next rank in brackets) and the price of the next rank; a reinforcement names its skill")
	_check(traits_ui.row_name_color(0) == UiKit.HINT and traits_ui.row_cost_color(0) == UiKit.BAD and traits_ui.row_cost_color(2) == UiKit.BAD and traits_ui.row_cost_color(4) == UiKit.BAD
		and traits_ui.qp_color() == UiKit.HINT and traits_ui.tp_color() == UiKit.HINT,
		"JOB UI: with no points in hand the rows are grey with the price in red, and so are the QP / TP figures")
	# 点一行学一级
	player.gain_qp(3)
	await _step(2)
	var str0 := player.strength
	_check(traits_ui.qp_text() == "QP 3" and traits_ui.qp_color() == UiKit.KEY and traits_ui.tp_color() == UiKit.HINT and traits_ui.row_name_color(0) == UiKit.KEY
		and traits_ui.row_cost_color(0) == UiKit.KEY and traits_ui.row_cost_color(2) == UiKit.BAD,
		"JOB UI: QP in hand turn the QP figure and the QP rows gold (the TP figure and the row that needs a level stay as they are)")
	await _mouse_click(traits_ui.row_button(0).get_global_rect().get_center())
	await _step(2)
	_check(player.traits.rank("might") == 1 and traits_ui.row_rank_text(0) == "Lv.1/5" and traits_ui.row_effect_text(0) == "Strength +10  (+15)" and traits_ui.qp_text() == "QP 2" \
		and player.strength == str0 + 10 and traits_ui.status_text() == "", "JOB UI: clicking a trait learns one rank - the list, the points and the character's stats follow")
	for i in 3:
		await _mouse_click(traits_ui.row_button(0).get_global_rect().get_center())
		await _step(1)
	_check(player.traits.rank("might") == 3 and traits_ui.qp_text() == "QP 0" and traits_ui.row_rank_text(0) == "Lv.3/5" and traits_ui.row_effect_text(0) == "Strength +20  (+25)" \
		and traits_ui.row_name_color(0) == UiKit.TEXT and traits_ui.row_cost_color(0) == UiKit.BAD and traits_ui.status_text() == "Not enough QP",
		"JOB UI: out of QP the row goes white with its price in red, and the click that fails says why")
	_check(traits_ui.tp_text() == "TP 0" and traits_ui.row_cost_text(4) == "1 TP" and traits_ui.row_cost_color(4) == UiKit.BAD, "JOB UI: at a low level there is no TP yet")
	player.level = 10
	player.leveled_up.emit(10, 1, 0)   # 等级是直接设的: 把升级的信号补发一下(窗口听着它重写)
	await _step(2)
	player.gain_qp(2)
	await _step(2)
	_check(traits_ui.tp_text() == "TP 1" and traits_ui.tp_color() == UiKit.KEY and traits_ui.row_cost_text(4) == "1 TP" and traits_ui.row_cost_color(4) == UiKit.KEY and traits_ui.row_name_color(4) == UiKit.KEY \
		and traits_ui.row_cost_color(6) == UiKit.BAD and traits_ui.row_cost_color(2) == UiKit.KEY and traits_ui.qp_color() == UiKit.KEY,
		"JOB UI: from Lv.10 on a level brings a TP - the TP figure and the TP rows turn gold (the one that costs 2 stays red); QP in hand light the QP side, and the level requirement is met now")
	await _mouse_click(traits_ui.row_button(4).get_global_rect().get_center())
	await _step(2)
	await _mouse_click(traits_ui.row_button(6).get_global_rect().get_center())
	await _step(2)
	_check(player.traits.rank("keen_eye") == 1 and traits_ui.tp_text() == "TP 0" and traits_ui.row_rank_text(4) == "Lv.1/2" \
		and traits_ui.row_effect_text(4) == "Physical Critical Rate +1%  (+2%)" and player.traits.rank("reinforce_aura_burst") == 0 and traits_ui.status_text() == "Not enough TP",
		"JOB UI: a TP trait is learned the same way; one that costs more than is left says so")
	# 到顶了的: 写 MAX
	player.traits.levels["iron_skin"] = 3
	player.traits.changed.emit()
	await _step(2)
	_check(traits_ui.row_cost_text(3) == "MAX" and traits_ui.row_cost_color(3) == UiKit.HINT and traits_ui.row_rank_text(3) == "Lv.3/3", "JOB UI: a trait at its top rank says MAX")
	# 点数逐级涨的: 这一级要几点跟着变(Quick Step 1 / 2 / 3)。等级直接写进账里, 看完撤掉
	player.traits.levels["quick_step"] = 1
	player.traits.changed.emit()
	await _step(2)
	var price2: bool = traits_ui.row_rank_text(2) == "Lv.1/3" and traits_ui.row_cost_text(2) == "2 QP"
	player.traits.levels["quick_step"] = 2
	player.traits.changed.emit()
	await _step(2)
	_check(price2 and traits_ui.row_rank_text(2) == "Lv.2/3" and traits_ui.row_cost_text(2) == "3 QP",
		"JOB UI: a trait whose price rises with the rank shows the next rank's - Quick Step's second rank takes 2 QP, its third 3")
	player.traits.levels.erase("quick_step")
	player.traits.changed.emit()
	await _step(2)
	_check(traits_ui.row_rank_text(2) == "Lv.0/3" and traits_ui.row_cost_text(2) == "1 QP", "JOB UI: ...back at Lv.0 the first rank's price again")

	# ---- 重置: 先确认(确认框开着的时候这个界面钉在最前面); 第一次免费, 之后要金币, 钱不够按钮是灰的
	_check(traits_ui.reset_button().text == "Reset" and not traits_ui.reset_button().disabled, "JOB UI: the first reset is free")
	await _mouse_click(traits_ui.reset_button().get_global_rect().get_center())
	var asked: bool = traits_ui.confirm_open() and traits_ui.confirm_title_text() == "Reset all traits?" \
		and traits_ui.confirm_hint_text() == "Every trait goes back to Lv.0 and all of it comes back as QP and TP.\nThis time it is free." \
		and UiWindow.pinned() == UiWindow.find("traits") and UiWindow.top() == UiWindow.find("traits")
	await _mouse_click(traits_ui.row_button(1).get_global_rect().get_center())   # 确认框铺满屏幕: 点在它上面(后面的特性行上)不算点到那一行
	await _mouse_click(traits_ui.confirm_cancel().get_global_rect().get_center())
	var kept: bool = not traits_ui.confirm_open() and UiWindow.pinned() == null and player.traits.rank("might") == 3 and player.traits.rank("vitae") == 0 and player.traits.resets == 0
	await _mouse_click(traits_ui.reset_button().get_global_rect().get_center())
	await _mouse_click(traits_ui.confirm_yes().get_global_rect().get_center())
	await _step(2)
	_check(asked and kept and player.traits.levels.is_empty() and player.traits.resets == 1 and traits_ui.qp_text() == "QP %d" % player.qp_left() and player.qp_left() >= 4 \
		and traits_ui.tp_text() == "TP 1" and traits_ui.row_rank_text(0) == "Lv.0/5" and traits_ui.status_text() == "All traits reset. Your QP and TP are back." \
		and traits_ui.reset_button().text == "Reset  10,000 G" and traits_ui.reset_button().disabled,
		"JOB UI: Reset asks first (the trait window stays on top of its own dimmer); Cancel keeps everything, confirming puts every rank and point back - the next one costs gold")
	traits_ui._ask_reset()   # 按钮是灰的(钱不够): 鼠标点不动它, 这里再拦一道
	var greyed: bool = traits_ui.reset_button().disabled and not traits_ui.confirm_open()
	player.inventory.add_gold(20000)
	await _step(2)
	_check(not traits_ui.reset_button().disabled and traits_ui.reset_button().text == "Reset  10,000 G", "JOB UI: with enough gold the reset button lights up, naming the price")
	var gold0: int = player.inventory.gold
	player.traits.learn("might", player.tp_total(), player.level)
	await _mouse_click(traits_ui.reset_button().get_global_rect().get_center())
	var priced: bool = traits_ui.confirm_open() and traits_ui.confirm_hint_text().ends_with("This time it costs 10,000 G.")
	# 确认框开着的时候钱没了: 点了 Reset all 也不重置, 窗口下面写原因(不说"重置好了"), 这一次不算重置过
	player.inventory.gold = 5
	await _mouse_click(traits_ui.confirm_yes().get_global_rect().get_center())
	await _step(2)
	var short: bool = not traits_ui.confirm_open() and player.traits.rank("might") == 1 and player.traits.resets == 1 and traits_ui.status_text() == "Not enough gold  (10,000 G)"
	player.inventory.gold = gold0
	player.inventory.gold_changed.emit(0)
	await _step(2)
	await _mouse_click(traits_ui.reset_button().get_global_rect().get_center())
	priced = priced and traits_ui.confirm_open()
	await _mouse_click(traits_ui.confirm_yes().get_global_rect().get_center())
	await _step(2)
	_check(priced and player.traits.levels.is_empty() and player.traits.resets == 2 and player.inventory.gold == gold0 - 10000 and traits_ui.reset_button().text == "Reset  15,000 G",
		"JOB UI: the confirmation names the price; confirming pays it and resets again - the next one costs more (the failed try did not count)")
	_check(greyed and short, "JOB UI: a greyed-out Reset does not even ask; gold that ran out while the confirmation was open makes Reset all fail - the window says why instead of \"reset\"")
	# 确认框开着的时候 Esc 只关确认框, 窗口留着(人物窗口先关掉, 不然 Esc 先轮到它; 办完再开回来)
	await _press("toggle_character")
	player.inventory.add_gold(10000)
	await _step(2)
	await _mouse_click(traits_ui.reset_button().get_global_rect().get_center())
	var asked_again: bool = traits_ui.confirm_open()
	await _press("ui_cancel")
	var esc_confirm: bool = not traits_ui.confirm_open() and traits_ui.is_open() and UiWindow.pinned() == null and player.traits.resets == 2
	await _press("toggle_character")
	await _step(2)
	_check(asked_again and esc_confirm, "JOB UI: Esc with the confirmation open closes only the confirmation - the trait window stays open")
	# 只有 TP 变化的一次升级(11 级): 窗口自己跟着升级重写。10 级那一次成就同时发了 QP(窗口跟着 QP 也重写), 分不出来
	var qp_before: int = player.qp_left()
	player.level = 11
	player.leveled_up.emit(11, 1, 0)
	await _step(2)
	_check(traits_ui.tp_text() == "TP 2" and traits_ui.tp_color() == UiKit.KEY and player.qp_left() == qp_before and traits_ui.qp_text() == "QP %d" % qp_before,
		"JOB UI: a level-up that changes only the TP still rewrites the window by itself (Lv.11: TP 1 -> 2, the QP untouched)")
	for f: Node in main.get_node("FX").get_children():
		f.queue_free()
	await _step(2)

	# ---- Esc 的次序: 人物窗口(第一块起一直开着)→ 特性窗口 → 任务手册; 标题旁的按钮 / Close 开关
	_check(character_ui.is_open() and traits_ui.is_open() and quest_ui.is_open(), "JOB UI: setup - the character, trait and quest windows are all open")
	await _press("ui_cancel")
	var char_first: bool = not character_ui.is_open() and traits_ui.is_open() and quest_ui.is_open()
	await _press("ui_cancel")
	var traits_second: bool = not traits_ui.is_open() and quest_ui.is_open()
	await _press("ui_cancel")
	_check(char_first and traits_second and not quest_ui.is_open() and game.can_open_system_menu(), "JOB UI: Esc closes the character window first, then the trait window, then the quest handbook (the system menu stays shut)")
	await _press("toggle_quests")
	await _step(2)
	await _mouse_click(quest_ui.traits_button().get_global_rect().get_center())
	await _step(2)
	await _mouse_click(traits_ui.close_button().get_global_rect().get_center())
	var closed: bool = not traits_ui.is_open() and quest_ui.is_open()
	await _mouse_click(quest_ui.traits_button().get_global_rect().get_center())
	await _step(2)
	await _mouse_click(quest_ui.traits_button().get_global_rect().get_center())
	var toggled: bool = not traits_ui.is_open() and quest_ui.is_open()
	await _mouse_click(quest_ui.traits_button().get_global_rect().get_center())
	await _step(2)
	_check(closed and toggled and traits_ui.is_open() and UiWindow.top() == UiWindow.find("traits"), "JOB UI: Close shuts the trait window and leaves the quest handbook; the Traits button toggles it, opening it brings it to the front")

	# ---- 手里拿着物品点特性窗口: 不算点到窗口外面, 不扔
	await _press("toggle_inventory")
	await _step(2)
	await _mouse_click(items.slot_view(Inventory.Ref.bag("equipment", 1)).get_global_rect().get_center())
	await _mouse_click(Vector2(traits_ui.window().get_global_rect().position.x + 40.0, traits_ui._hint.get_global_rect().get_center().y))
	var ground: Array[GroundItem] = _ground(player.get_parent())
	_check(items.hand() != null and ground.is_empty(), "JOB UI: holding an item and clicking the trait window does not throw the item away")
	await _mouse_click(Vector2(640.0, 150.0), MOUSE_BUTTON_RIGHT)
	_check(items.hand() == null, "JOB UI: setup - the item is back in its slot")

	# ---- 换语言: 特性窗口和任务手册上的按钮跟着换
	I18n.set_locale("zh_CN")
	await _step(2)
	_check(traits_ui.title_text() == "特性" and traits_ui.note_text() == "QP 是任务给的  ·  TP 是升级给的（10 级起）" and traits_ui.hint_text() == "Esc  关闭      点一行：学一级" \
		and traits_ui.reset_button().text.begins_with("重置") and quest_ui.traits_button().text == "特性" and traits_ui.row_name_text(0) == "强力" and traits_ui.row_effect_text(5) == "升龙斩 伤害  +8%  (+16%)",
		"JOB UI: the trait window follows a language switch - title, buttons, hint, the traits' names and effects")
	I18n.set_locale("en")
	await _step(2)
	_check(traits_ui.title_text() == "TRAITS" and traits_ui.row_name_text(0) == "Might", "JOB UI: ...and back")
	# 开着的确认框也跟着换
	player.inventory.add_gold(20000)
	traits_ui._ask_reset()
	var confirm_en: bool = traits_ui.confirm_open() and traits_ui.confirm_title_text() == "Reset all traits?" and traits_ui.confirm_yes_text() == "Reset all"
	I18n.set_locale("zh_CN")
	await _step(2)
	var confirm_zh: bool = traits_ui.confirm_open() and traits_ui.confirm_title_text() == "重置全部特性？" and traits_ui.confirm_yes_text() == "全部重置" and traits_ui.confirm_cancel().text == "取消"
	I18n.set_locale("en")
	await _step(2)
	_check(confirm_en and confirm_zh and traits_ui.confirm_title_text() == "Reset all traits?" and traits_ui.confirm_yes_text() == "Reset all",
		"JOB UI: a language switch rewrites a confirmation that is open - title and both buttons - and back")
	traits_ui.cancel_confirm()

	# ---- 任务手册里转职的任务: 奖励那一块多一段 "转职为 <职业名>"; 交了之后(已完成那页)不再写
	traits_ui.toggle_window()
	await _step(2)
	await _mouse_click(quest_ui.tab_button(1).get_global_rect().get_center())
	await _step(2)
	quest_ui._selected = "path_of_the_blade"
	quests.changed.emit()
	await _step(2)
	var offer: PackedStringArray = quest_ui.detail_texts()
	_check(quest_ui.tab() == QuestUI.Tab.AVAILABLE and quest_ui.selected() == "path_of_the_blade" and offer.slice(-4) == PackedStringArray(["Rewards", "15 EXP", "1 QP", "Advance to Blade Saint"]),
		"JOB UI: on the Available page an advancement quest's rewards name the class it turns in for  [%s]" % str(offer))
	await _press("toggle_inventory")   # 物品栏窗口开着: 和特性窗口那一块叠着, 先关掉
	await _step(2)

	# ---- 交了转职任务: 头顶"转职为 ..."排在交任务的两句的上面; 人物窗口的职业行、技能树跟着换
	var feet := player.global_position
	quests.accept(QuestDB.quest("path_of_the_blade"), player.level)
	quests.note("clear:forest_trail", 1, player)
	await _step(2)   # 接任务 / 达成成就的提示是前一帧的事: 交任务那一帧只排它自己的几句
	var why: String = quests.complete("path_of_the_blade", player)
	await _step(2)
	var q_line := _floating_node(main, "Quest completed  ·  Path of the Blade")
	var r_line := _floating_node(main, "+15 EXP   +1 QP")
	var adv_line := _floating_node(main, "Advanced  ·  Blade Saint")
	_check(why == "" and player.class_id == "blade_saint" and q_line != null and r_line != null and adv_line != null and is_equal_approx(q_line.position.y - r_line.position.y, 26.0) \
		and is_equal_approx(r_line.position.y - adv_line.position.y, 112.0) and adv_line.color == UiKit.KEY and hud._banner.text != "AWAKENED   ·   Blade Saint",
		"JOB UI: turning in the advancement quest announces the class in gold, clear above the quest's own two lines (no banner for a plain advancement)")
	await _press("toggle_character")   # 人物窗口开着才每帧重写它的行
	await _step(2)
	_check(character_ui._rows["class"]["value"] == "Blade Saint" and character_ui._title.text == "Ada" and skills_ui.tree_ids().has("saint_edge") and not skills_ui.tree_ids().has("rage_swing") \
		and not skills_ui.tree_ids().has("god_blade") and skills_ui.tree_slot("saint_edge") != null and skills_ui.tree_slot("saint_edge").rank == 0 and skills_ui.tree_slot("rising_slash") != null \
		and skills_ui.tree_slot("rising_slash").position == Vector2(SkillDB.skill("rising_slash").pos) * (ItemSlot.SIZE + SkillTree.GAP),
		"JOB UI: the class row and the skill tree follow the new class - its own skill is in the tree now, the other paths' are not, the common ones keep their slots")
	await _press("toggle_character")   # 它压着任务手册的页签: 先关掉
	await _step(2)
	await _mouse_click(quest_ui.tab_button(1).get_global_rect().get_center())
	await _step(2)
	var listed := false
	for i in quest_ui.row_count():
		listed = listed or quest_ui.row(i).title_text() == "The Blade Awakens"
	_check(listed and not quests.available_list(20, "swordsman").has(QuestDB.quest("awakening_blade")),
		"JOB UI: after the advancement the handbook's Available page offers the awakening quest - listed because of the class he is now (a swordsman could not take it)")
	await _mouse_click(quest_ui.tab_button(2).get_global_rect().get_center())
	await _step(2)
	quest_ui._selected = "path_of_the_blade"
	quests.changed.emit()
	await _step(2)
	var done_texts: PackedStringArray = quest_ui.detail_texts()
	_check(quest_ui.tab() == QuestUI.Tab.DONE and done_texts.slice(-3) == PackedStringArray(["Rewards", "15 EXP", "1 QP"]) and not done_texts.has("Advance to Blade Saint"),
		"JOB UI: on the Completed page the quest no longer offers the class it already gave  [%s]" % str(done_texts))

	# ---- 说话的面板里转职的任务按人物现在的职业给: 剑圣只看得到觉醒那一个(狂战士那条路的任务不列); 接的时候带着职业
	var square := (game.place as PlaceMap).place_at(Vector2i.ZERO)   # 导师在开局的那块街区(市场广场), 人物就在这儿
	var instructor := _npc_of(square, "Instructor")
	player.global_position = instructor.global_position + Vector2(60.0, 40.0)
	await _step(2)
	game.open_dialog(instructor)
	await _step(2)
	var offered: bool = quest_ui.talk_open() and quest_ui.npc() == instructor and quest_ui.talk_row_count() == 1 and quest_ui.talk_row(0).title_text() == "The Blade Awakens" \
		and quest_ui.talk_action(0) != null and quest_ui.talk_action(0).text == "Accept"
	await _mouse_click(quest_ui.talk_action(0).get_global_rect().get_center())
	await _step(2)
	_check(offered and quests.active.has("awakening_blade") and quest_ui.talk_status_text() == "Accepted  ·  The Blade Awakens" and quest_ui.talk_row_count() == 1 \
		and quest_ui.talk_action(0) == null and _floating(main, "Quest accepted  ·  The Blade Awakens"),
		"JOB UI: at the instructor the blade saint is offered only the next quest of his own path, and taking it there works for the class he is now (a swordsman's default would refuse it)")
	await _press("ui_cancel")   # 收起说话的面板
	await _step(2)

	# ---- 觉醒: 头顶一句 + 横幅; 天生具备的技能出现在树里(1 级)
	await _press("toggle_character")
	quests.note("kill_rank:boss", 2, player)
	for f: Node in main.get_node("FX").get_children():
		f.queue_free()
	await _step(2)
	why = quests.complete("awakening_blade", player)
	var woke_now := _floating(main, "Awakened  ·  Blade God")   # 飘字先看(它只活 0.75 秒): 横幅是排队的, 下面等它轮到
	# 横幅是排队的(同一帧里成就换档的横幅排在前面也说不定): 等它轮到
	for i in 6:
		if hud._banner.text == "AWAKENED   ·   Blade God":
			break
		await _step(60)
	_check(why == "" and player.class_id == "blade_god" and woke_now != null and hud._banner.text == "AWAKENED   ·   Blade God" and book.rank("god_blade") == 1 \
		and skills_ui.tree_slot("god_blade") != null and skills_ui.tree_slot("god_blade").rank == 1 and skills_ui.tree_slot("god_blade").look == SkillSlot.Look.LEARNED \
		and character_ui._rows["class"]["value"] == "Blade God" and not skills_ui.tree_ids().has("blood_storm"),
		"JOB UI: awakening is announced twice - a line over the head and a banner - and the class's granted skill is in the tree at rank 1")

	# ---- 技能树里右键: 锁 / 解锁指令
	await _press("toggle_quests")
	await _press("toggle_character")
	book.add_sp(200)
	book.learn("rising_slash", player.level)
	await _press("toggle_skills")
	await _step(2)
	var slot: SkillSlot = skills_ui.tree_slot("rising_slash")
	var at := slot.get_global_rect().get_center()
	await _mouse_move(at)
	_check(slot.look == SkillSlot.Look.LEARNED and not slot.command_locked and not book.is_locked("rising_slash") and book.rank("rising_slash") == 1 \
		and skills_ui._tt_hint.text == "Drag onto the skill bar to use it  ·  right-click to lock / unlock its command" \
		and _tooltip_rows(skills_ui)["Command"] == SkillDB.command_text(SkillDB.skill("rising_slash")), "JOB UI: a learned skill with a command starts unlocked; its tooltip says how to lock it")
	await _mouse_click(at, MOUSE_BUTTON_RIGHT)
	await _step(2)
	_check(book.is_locked("rising_slash") and slot.command_locked and _tooltip_rows(skills_ui)["Command"] == "Locked  ·  right-click the skill to unlock",
		"JOB UI: right-clicking it locks the command - a small lock on the slot, a line in the tooltip")
	await _mouse_click(at, MOUSE_BUTTON_RIGHT)
	_check(not book.is_locked("rising_slash") and not slot.command_locked and _tooltip_rows(skills_ui)["Command"] == SkillDB.command_text(SkillDB.skill("rising_slash")),
		"JOB UI: right-clicking again unlocks it")
	var storm: SkillSlot = skills_ui.tree_slot("blade_storm")
	await _mouse_click(storm.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	var unlearned: bool = not book.is_locked("blade_storm") and not storm.command_locked and book.rank("blade_storm") == 0
	book.learn("basic_mastery", player.level)
	await _step(2)
	var passive: SkillSlot = skills_ui.tree_slot("basic_mastery")
	await _mouse_click(passive.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	_check(unlearned and book.rank("basic_mastery") == 1 and not book.is_locked("basic_mastery") and not passive.command_locked and not passive.skill.has_command(),
		"JOB UI: an unlearned skill or one without a command does not lock")
	_check(not skills_ui._can_lock(storm) and not skills_ui._can_lock(passive) and skills_ui._can_lock(slot),
		"JOB UI: the window itself only offers the lock on a learned skill with a command (the skill book refuses the others anyway)")
	I18n.set_locale("zh_CN")
	await _mouse_move(at)
	await _mouse_click(at, MOUSE_BUTTON_RIGHT)
	await _step(2)
	_check(book.is_locked("rising_slash") and _tooltip_rows(skills_ui)["指令"] == "锁着  ·  右键点这个技能解锁", "JOB UI: the tooltip's locked line is translated")
	_check(character_ui._rows["class"]["value"] == "剑神" and character_ui._title.text == "Ada" and player.class_title() == "剑神",
		"JOB UI: the character window's class row is translated too (the player's own name above it is not)")
	I18n.set_locale("en")
	await _step(2)
	book.toggle_lock("rising_slash")
	await _drop(main)

	# ---- 升级带的 TP: 10 级以下没有; 到 10 级在升级那一句的上面多一行; 一次升几级并成一句
	main = await _spawn()
	player = _player(main)
	player.gain_exp(CharacterDB.exp_to_next(1))
	await _step(2)
	_check(player.level == 2 and not _floating(main, "TP +1") and _floating(main, "SP +100"), "JOB UI: levels below 10 bring no TP line")
	for f: Node in main.get_node("FX").get_children():
		f.queue_free()
	await _step(2)
	player.level = 9
	player.gain_exp(CharacterDB.exp_to_next(9))
	await _step(2)
	var tp_line := _floating_node(main, "TP +1")
	var lift := _floating_node(main, "LEVEL UP!  Lv.10")
	_check(player.level == 10 and tp_line != null and lift != null and is_equal_approx(tp_line.position.y, lift.position.y - 26.0) and tp_line.color == UiKit.KEY \
		and tp_line.font_size == 20 and lift.font_size == 24 \
		and _floating(main, "Achievement  ·  Seasoned Adventurer") != null and not _floating(main, "TP +2"),
		"JOB UI: reaching Lv.10 brings a gold TP line in the size of the other notice lines, right above the bigger level-up line")
	for f: Node in main.get_node("FX").get_children():
		f.queue_free()
	await _step(2)
	player.gain_exp(CharacterDB.exp_to_next(10) + CharacterDB.exp_to_next(11))
	await _step(2)
	_check(player.level == 12 and _floating(main, "TP +2") and _floating(main, "LEVEL UP!  x2  ·  Lv.12") and not _floating(main, "TP +1"),
		"JOB UI: several levels in one go merge their TP into one line, like the SP")

	# ---- 转到特殊能力条不一样的职业: HUD 的第三条换成那个职业的
	hud = main.get_node("HUD")
	character_ui = main.get_node("CharacterUI")
	await _press("toggle_character")
	var aura_id: int = hud.special_bar().get_instance_id()
	var old_bar = hud.special_bar()
	var bars_before: int = hud._vitals_box.get_child_count()
	player.special = 30.0
	var hp_growth: int = JobDB.growth("berserker", "hp", player.level)
	var mp_growth: int = JobDB.growth("berserker", "mp", player.level)
	var vit0: int = player.vitality
	var spi0: int = player.spirit
	# 技能窗口开着, 鼠标正停在一个格子上、左键还按着(拖着一半): 转职把树重建, 旧格子上的事一起作废
	player.skills.add_sp(100)
	player.skills.learn("rising_slash", player.level)
	skills_ui = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(2)
	var dragged: SkillSlot = skills_ui.tree_slot("rising_slash")
	var hold := dragged.get_global_rect().get_center()
	await _mouse_move(hold)
	await _mouse_down(hold)
	await _step(2)
	var holding: bool = skills_ui._hovered == dragged and skills_ui._drag == dragged and skills_ui._tooltip.visible and skills_ui._ghost.visible and dragged.held
	_game(main)._save_dirty = false
	player.advance_to("berserker")
	var dirty: bool = _game(main)._save_dirty
	var emptied: bool = player.special == 0.0
	var dropped: bool = skills_ui._hovered == null and skills_ui._drag == null and not skills_ui._tooltip.visible and not skills_ui._ghost.visible
	await _step(4)
	dropped = dropped and skills_ui._drag == null and not skills_ui._tooltip.visible and not skills_ui._ghost.visible and skills_ui.tree_slot("rising_slash") != dragged
	await _mouse_up(hold)
	_check(holding and dropped, "JOB UI: rebuilding the tree drops what was under way on the old slots - the hover, the half-done drag (the ghost goes at once) and the tooltip")
	# 提示框里特殊能力那一行写着这个职业自己的那一条(斗气 -> 血怒)
	await _mouse_move(skills_ui.tree_slot("aura_burst").get_global_rect().get_center())
	await _step(2)
	_check(_tooltip_rows(skills_ui).get("Blood Rage", "") == "50" and not _tooltip_rows(skills_ui).has("Battle Aura"),
		"JOB UI: the tooltip's gauge line is named after the class's own gauge (Blood Rage for a berserker)")
	await _press("toggle_skills")
	var hp_scaled: int = CharacterDB.scaled(CharacterDB.base_stat("hp", player.level) + hp_growth + int(player.stat_bonuses.get("hp", 0)), vit0 + JobDB.growth("berserker", "vit", player.level), "hp")
	var mp_scaled: int = CharacterDB.scaled(CharacterDB.base_stat("mp", player.level) + mp_growth + int(player.stat_bonuses.get("mp", 0)), spi0 + JobDB.growth("berserker", "spi", player.level), "mp")
	_check(player.class_id == "berserker" and aura_id != 0 and hud.special_bar() != null and hud.special_bar().get_instance_id() != aura_id and hud.special_bar().caption == "Blood Rage" \
		and character_ui._rows["class"]["value"] == "Berserker" and _floating(main, "Advanced  ·  Berserker"), "JOB UI: advancing into a class with another gauge swaps the HUD's third bar for that class's")
	_check(bars_before == 3 and hud._vitals_box.get_child_count() == 3 and not is_instance_valid(old_bar) and emptied and player.max_special == 100.0
		and player._special_gain == JobDB.special("berserker").gain and player._special_decay_after == 6.0 and player._special_decay_per_second == 8.0,
		"JOB UI: the old third bar is gone (still three bars in the panel), the gauge starts empty and now fills and drains by the berserker's rules (gains when hurt, 2 a second, drains 8 a second after 6 s)")
	_check(hp_growth > 0 and mp_growth > 0 and player.max_hp == hp_scaled and player.max_mp == mp_scaled and player.spirit == spi0 + JobDB.growth("berserker", "spi", player.level) and dirty,
		"JOB UI: the class's growth counts on the character (Berserker: +8 HP MAX and +5 MP MAX a level, by his level - %d and %d in all) and advancing marks the save dirty  [%d/%d vs %d/%d]"
		% [hp_growth, mp_growth, player.max_hp, player.max_mp, hp_scaled, mp_scaled])
	await _drop(main)

# ---------------------------------------------------------------- 设置: 开关和按键
## project.godot 的 [input] 里自己的动作 -> 绑的键(物理键码), 直接读 ProjectSettings、不经过 InputMap(改过键之后 InputMap 里已经不是 project.godot 的那一套了)。引擎内置的 ui_* 不算
func _project_keys() -> Dictionary:
	var out := {}
	for prop in ProjectSettings.get_property_list():
		var setting := str(prop.name)
		if not setting.begins_with("input/") or setting.begins_with("input/ui_"):
			continue
		var codes := PackedInt32Array()
		for e in ProjectSettings.get_setting(setting)["events"]:
			if e is InputEventKey:
				codes.append((e as InputEventKey).physical_keycode if (e as InputEventKey).physical_keycode != KEY_NONE else (e as InputEventKey).keycode)
		out[setting.trim_prefix("input/")] = codes
	return out

## InputMap 里一个动作现在绑的键
## InputMap 里一个动作现在绑的键: 只看物理键码(project.godot 的键和玩家改的键都按物理键码绑——按的是键的位置, 不跟输入法的布局走)
func _map_keys(action: String) -> PackedInt32Array:
	var codes := PackedInt32Array()
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			codes.append((e as InputEventKey).physical_keycode)
	return codes

## 设置的数据层(Settings): 能改键的动作 = project.godot 里自己的动作, 默认 = 那一套绑定; 改键的规则(两格、冲突交换、每个动作至少留一个键);
## 记在设置文件里(和语言 / 窗口位置是同一个文件, 各写各的段)、写坏的当没写、恢复默认; 键帽的显示名
func _test_settings() -> void:
	Settings.ensure_loaded()
	var own := _project_keys()
	var listed: Array = []
	for entry: Array in Settings.ACTIONS:
		listed.append(entry[0])
	var same := listed.size() == own.size()
	var defaults := true
	var applied := true
	for action in own:
		same = same and listed.has(action)
		var want: PackedInt32Array = (own[action] as PackedInt32Array).duplicate()   # 补空格位: 先复制, 压缩数组是按引用传的
		while want.size() < Settings.SLOTS:
			want.append(KEY_NONE)
		defaults = defaults and own[action].size() <= Settings.SLOTS and Settings.keys_of(action).size() == Settings.SLOTS and Settings.keys_of(action) == want
		applied = applied and _map_keys(action) == own[action] and is_equal_approx(InputMap.action_get_deadzone(action), 0.2)
	_check(same and defaults, "SETTINGS: the actions whose keys can be changed are exactly project.godot's own actions (%d; the built-in ui_* ones are not among them), and each starts with project.godot's keys in its %d slots" % [own.size(), Settings.SLOTS])
	_check(applied, "SETTINGS: those keys are what the InputMap holds, and each action keeps the project's dead zone")
	var labels: Array = []
	for entry: Array in Settings.ACTIONS:
		labels.append(entry[1])
	var en: Array = []
	for row in _read_table("res://data/i18n/ui.csv")["rows"]:
		en.append(row["en"])
	var unique := {}
	for label in labels:
		unique[label] = true
	var named := unique.size() == labels.size()
	for label in labels:
		named = named and en.has(label)
	_check(named and en.has("Space") and en.has("Enter") and en.has("Escape"),
		"SETTINGS: every action has a name of its own in the translation table, and so do the key names that need one (Space / Enter / Escape)")

	# 开关: 默认都开着; 不认识的名字什么都不做
	Settings.set_option("no_such", true)
	var cfg := ConfigFile.new()
	cfg.load(Settings.save_path)
	_check(Settings.option("commands") and Settings.option("confirm_sell") and Settings.option("status_panel") and not Settings.option("no_such") and Settings.keys_of("no_such").is_empty()
		and Settings.primary_key("no_such") == KEY_NONE and Settings.primary_key("ui_cancel") == KEY_ESCAPE and not cfg.has_section_key(Settings.SECTION_OPTIONS, "no_such"),
		"SETTINGS: all three switches (skill commands, confirming rare sales, the dungeon status panel) are on by default; an unknown option / action is off / empty, and writing to it changes nothing")

	# 键的显示名
	var names: Array = [Settings.key_text(KEY_SPACE), Settings.key_text(KEY_ENTER), Settings.key_text(KEY_ESCAPE), Settings.key_text(KEY_UP), Settings.key_text(KEY_LEFT),
		Settings.key_text(KEY_J), Settings.key_text(KEY_F1), Settings.key_text(KEY_NONE), Settings.key_text(1 << 30)]
	var codes_ok: bool = Settings.valid_code(KEY_NONE) and Settings.valid_code(KEY_SPACE) and not Settings.valid_code(1 << 30) and not Settings.valid_code(-1)
	_check(names == ["Space", "Enter", "Escape", "↑", "←", "J", "F1", "", ""] and codes_ok,
		"SETTINGS: a key's display name - Space / Enter / Escape, arrows as arrows, letters and F-keys as they are; nothing for an empty slot or an unknown code (which valid_code tells apart)")
	I18n.set_locale("zh_CN")
	_check(Settings.key_text(KEY_SPACE) == "空格" and Settings.key_text(KEY_ENTER) == "回车" and Settings.key_text(KEY_ESCAPE) == "Esc" and Settings.key_text(KEY_UP) == "↑" and Settings.key_text(KEY_J) == "J",
		"SETTINGS: the names that have a translation follow the language (空格 / 回车 / Esc); arrows and letters need none")
	I18n.set_locale("en")

	# ---- 改键的规则
	# 冲突 = 交换: K 原本是技能窗口仅有的键 -> 技能窗口那一格换成攻击原来的 J; InputMap 当场就换
	var swap: Dictionary = Settings.bind("attack", 0, KEY_K)
	var swap_ok: bool = (swap == {"ok": true, "taken": "toggle_skills"} and Settings.keys_of("attack") == PackedInt32Array([KEY_K, KEY_NONE]) and Settings.keys_of("toggle_skills") == PackedInt32Array([KEY_J, KEY_NONE])
		and _map_keys("attack") == PackedInt32Array([KEY_K]) and _map_keys("toggle_skills") == PackedInt32Array([KEY_J]))
	swap = Settings.bind("attack", 0, KEY_K)
	# 同一个动作的两格对调: "回城"的 B 挪到第二格, 第一格空着
	swap_ok = swap_ok and swap == {"ok": true, "taken": ""} and Settings.keys_of("attack") == PackedInt32Array([KEY_K, KEY_NONE])
	swap = Settings.bind("back_to_town", 1, KEY_B)
	_check(swap_ok and swap == {"ok": true, "taken": ""} and Settings.keys_of("back_to_town") == PackedInt32Array([KEY_NONE, KEY_B]) and _map_keys("back_to_town") == PackedInt32Array([KEY_B])
		and Settings.primary_key("back_to_town") == KEY_B and SkillDB.action_key("back_to_town") == "B",
		"SETTINGS: binding a key another action uses swaps the two (K: Attack <-> Skills) and the InputMap changes at once; binding the key a slot already has changes nothing; a key can move to its action's other slot (the first slot empty, the key cap still reads B)")
	# 每个动作至少留一个键: 最后一个键清不掉; 别的动作仅剩的键不能绑到空格位上
	var kept: bool = not Settings.clear_slot("back_to_town", 1) and Settings.keys_of("back_to_town") == PackedInt32Array([KEY_NONE, KEY_B])
	swap = Settings.bind("attack", 1, KEY_P)
	_check(kept and swap == {"ok": false, "taken": ""} and Settings.keys_of("attack") == PackedInt32Array([KEY_K, KEY_NONE]) and Settings.keys_of("toggle_character") == PackedInt32Array([KEY_P, KEY_NONE])
		and _map_keys("toggle_character") == PackedInt32Array([KEY_P]),
		"SETTINGS: every action keeps at least one key - the last key cannot be cleared, and another action's only key (P: Character) cannot be taken for an empty slot; nothing changes")
	# 别的动作多余的键可以拿走(S 是"往下"的第二格); 自己多余的键可以清掉; 不认识的动作 / 格 / 键码不做
	swap = Settings.bind("reset", 1, KEY_S)
	var spare: bool = (swap == {"ok": true, "taken": "move_down"} and Settings.keys_of("reset") == PackedInt32Array([KEY_R, KEY_S]) and Settings.keys_of("move_down") == PackedInt32Array([KEY_NONE, KEY_DOWN])
		and Settings.primary_key("reset") == KEY_R and SkillDB.action_key("reset") == "R")
	spare = (spare and Settings.clear_slot("move_up", 1) and Settings.keys_of("move_up") == PackedInt32Array([KEY_W, KEY_NONE]) and _map_keys("move_up") == PackedInt32Array([KEY_W])
		and not Settings.clear_slot("move_up", 0) and Settings.keys_of("move_up") == PackedInt32Array([KEY_W, KEY_NONE]) and _map_keys("move_up") == PackedInt32Array([KEY_W])
		and Settings.clear_slot("back_to_town", 0) and Settings.keys_of("back_to_town") == PackedInt32Array([KEY_NONE, KEY_B]))
	_check(spare, "SETTINGS: a spare key of another action can be taken (S: Down's second slot -> Play again's second slot; Down keeps its arrow) and a spare key can be cleared (Up's arrow); clearing an already empty slot simply counts as done")
	swap = Settings.bind("no_such", 0, KEY_U)
	var junk: bool = swap == {"ok": false, "taken": ""}
	swap = Settings.bind("attack", 2, KEY_U)
	junk = junk and swap == {"ok": false, "taken": ""}
	swap = Settings.bind("attack", 0, 1 << 30)
	_check(junk and swap == {"ok": false, "taken": ""} and Settings.keys_of("attack") == PackedInt32Array([KEY_K, KEY_NONE]) and not Settings.clear_slot("no_such", 0) and not Settings.clear_slot("attack", 5)
		and _map_keys("attack") == PackedInt32Array([KEY_K]),
		"SETTINGS: an unknown action, a slot out of range and an unknown key code are refused")
	swap = Settings.bind("attack", 1, KEY_NONE)
	_check(swap == {"ok": false, "taken": ""} and Settings.keys_of("attack") == PackedInt32Array([KEY_K, KEY_NONE]) and Settings.keys_of("back_to_town") == PackedInt32Array([KEY_NONE, KEY_B])
		and Settings.keys_of("move_down") == PackedInt32Array([KEY_NONE, KEY_DOWN]) and Settings.keys_of("move_up") == PackedInt32Array([KEY_W, KEY_NONE]),
		"SETTINGS: binding no key is refused (clearing a slot is clear_slot's business - from here every empty slot of every action would count as a conflict and take the key being replaced)")

	# ---- 记进设置文件: 重新读一遍还在(开关也是); 默认的那一套只记一次, 不会被改过的键换掉
	Settings.set_option("commands", false)
	Settings.set_option("status_panel", false)
	Settings.set_option("background_parallax", false)
	_check(not FileAccess.file_exists(Settings.save_path + ".tmp") and FileAccess.file_exists(Settings.save_path),
		"SETTINGS: the settings file is written through a temporary file that is renamed into place - none is left behind")
	Settings._reset()
	Settings.ensure_loaded()
	cfg = ConfigFile.new()
	var kept_file: bool = (cfg.load(Settings.save_path) == OK and Settings.keys_of("attack") == PackedInt32Array([KEY_K, KEY_NONE]) and Settings.keys_of("reset") == PackedInt32Array([KEY_R, KEY_S])
		and Settings.keys_of("move_up") == PackedInt32Array([KEY_W, KEY_NONE]) and Settings.keys_of("back_to_town") == PackedInt32Array([KEY_NONE, KEY_B]) and not Settings.option("commands") and Settings.option("confirm_sell") and not Settings.option("status_panel")
		and cfg.get_value("keys", "attack") == [KEY_K, 0] and cfg.get_value("options", "commands") == false and cfg.get_value("options", "status_panel") == false and _map_keys("attack") == PackedInt32Array([KEY_K])
		and Settings._defaults["attack"] == PackedInt32Array([KEY_J, KEY_NONE]) and Settings._defaults["move_up"] == PackedInt32Array([KEY_W, KEY_UP]))
	_check(not Settings.option("background_parallax") and Settings.option("hit_shake") and cfg.get_value("options", "background_parallax", true) == false,
		"SETTINGS: disabled background parallax survives a restart independently of hit shake")
	_check(kept_file, "SETTINGS: the keys and switches are written to the settings file and read back after a restart; the remembered defaults stay project.godot's")
	Settings.reset_keys()
	var restored: bool = (Settings.keys_of("attack") == PackedInt32Array([KEY_J, KEY_NONE]) and Settings.keys_of("toggle_skills") == PackedInt32Array([KEY_K, KEY_NONE]) and Settings.keys_of("reset") == PackedInt32Array([KEY_R, KEY_NONE])
		and Settings.keys_of("move_up") == PackedInt32Array([KEY_W, KEY_UP]) and Settings.keys_of("back_to_town") == PackedInt32Array([KEY_B, KEY_NONE]) and _map_keys("attack") == PackedInt32Array([KEY_J]))
	Settings._reset()
	Settings.ensure_loaded()
	_check(restored and Settings.keys_of("attack") == PackedInt32Array([KEY_J, KEY_NONE]) and Settings.keys_of("move_down") == PackedInt32Array([KEY_S, KEY_DOWN]) and _map_keys("reset") == PackedInt32Array([KEY_R]),
		"SETTINGS: reset_keys puts every key back to project.godot's set, and that is what is saved")
	Settings.reset_options()
	cfg = ConfigFile.new()
	_check(Settings.option("commands") and Settings.option("status_panel") and cfg.load(Settings.save_path) == OK and cfg.get_value("options", "commands") == true
		and cfg.get_value("options", "status_panel") == true and Settings.option("background_parallax")
		and cfg.get_value("options", "background_parallax", false) == true, "SETTINGS: reset_options puts the switches back to their defaults (the status panel's too), in the file as well")

	# ---- 和语言 / 窗口位置是同一个文件: 各写各的段, 互不覆盖
	var shared := "user://tests_shared.cfg"
	Settings.save_path = shared
	I18n.save_path = shared
	UiWindow.save_path = shared
	Settings._reset()
	Settings.set_option("confirm_sell", false)
	Settings.bind("attack", 0, KEY_K)
	I18n.set_locale("zh_CN")
	I18n.set_locale("en")
	Settings.save_path = "user://tests_options.cfg"
	I18n.save_path = "user://tests_settings.cfg"
	UiWindow.save_path = "user://tests_window.cfg"
	cfg = ConfigFile.new()
	var together: bool = (cfg.load(shared) == OK and cfg.get_value("options", "confirm_sell") == false and cfg.get_value("keys", "attack") == [KEY_K, KEY_NONE] and cfg.get_value("locale", "locale") == "en"
		and not cfg.has_section("windows"))
	DirAccess.remove_absolute(shared)
	Settings._reset()
	Settings.ensure_loaded()
	_check(together and Settings.option("confirm_sell"), "SETTINGS: the switches, the keys and the language share one settings file, each in its own section, without overwriting each other")

	# ---- 写坏的当没写(不往日志里打警告): 不是布尔的开关; 不是两个合法键码的、两格都空的、两格同一个键的、不是数组的、表里没有的动作
	cfg = ConfigFile.new()
	cfg.set_value("options", "commands", 0)
	cfg.set_value("options", "confirm_sell", false)
	cfg.set_value("options", "status_panel", 1)
	cfg.set_value("options", "no_such", true)
	cfg.set_value("keys", "attack", [KEY_K])
	cfg.set_value("keys", "jump", [KEY_G, "x"])
	cfg.set_value("keys", "reset", [KEY_NONE, KEY_NONE])
	cfg.set_value("keys", "pick_up", [KEY_T, KEY_T])
	cfg.set_value("keys", "toggle_debug", [-5, 1 << 30])
	cfg.set_value("keys", "back_to_town", 5)
	cfg.set_value("keys", "no_such_action", [KEY_U])
	cfg.set_value("keys", "toggle_skills", [KEY_L, KEY_NONE])
	cfg.save(Settings.save_path)
	Settings._reset()
	Settings.ensure_loaded()
	var broken: bool = (Settings.option("commands") and not Settings.option("confirm_sell") and Settings.option("status_panel") and Settings.keys_of("attack") == PackedInt32Array([KEY_J, KEY_NONE]) and Settings.keys_of("jump") == PackedInt32Array([KEY_SPACE, KEY_NONE])
		and Settings.keys_of("reset") == PackedInt32Array([KEY_R, KEY_NONE]) and Settings.keys_of("pick_up") == PackedInt32Array([KEY_X, KEY_NONE]) and Settings.keys_of("toggle_debug") == PackedInt32Array([KEY_F1, KEY_NONE])
		and Settings.keys_of("back_to_town") == PackedInt32Array([KEY_B, KEY_NONE]) and Settings.keys_of("toggle_skills") == PackedInt32Array([KEY_L, KEY_NONE]) and Settings.keys_of("no_such_action").is_empty()
		and _map_keys("toggle_skills") == PackedInt32Array([KEY_L]))
	_check(broken, "SETTINGS: a broken entry in the file is ignored without a warning (its action / switch keeps the default); the well-formed ones still count")
	# 收拾: 回默认, 文件删掉, 按键套回 project.godot 的那一套
	Settings.reset_options()
	Settings.reset_keys()
	Settings._reset()
	_wipe_options()

# ---------------------------------------------------------------- 系统菜单 / 选项窗口
## Esc 开系统菜单(开着别的窗口时先一个一个关它们)、开着的时候人物锁着、别的按键截住(换语言的除外)、鼠标挡住;
## 选项窗口的两页: 开关 / 语言 / 改键的整条流程(点格子 -> 等按键 -> 冲突交换 / 清掉 / 恢复默认), 键帽跟着换(说明面板 / 技能栏 / 快捷栏);
## 返回角色选择 / 退出游戏先确认、先存盘; 大地图和切换地点的时候开不了; 商店里"卖稀有及以上先确认"的开关
func _test_system_menu() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var inv := player.inventory
	var sys: SystemUI = main.get_node("SystemUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var char_ui: CanvasLayer = main.get_node("CharacterUI")
	var hud: CanvasLayer = main.get_node("HUD")
	var battle: BattleSpace = main.get_node("Battle")
	game.leaves = false
	var left := [0]
	var quits := [0]
	game.returning_to_title.connect(func() -> void: left[0] += 1)
	game.quitting.connect(func() -> void: quits[0] += 1)
	# at: 一个按钮中心的界面坐标     centered: 这块面板是不是在屏幕正中     help_has: 说明面板里有没有这一行
	var at := func(control: Control) -> Vector2:
		return control.get_global_rect().get_center()
	var centered := func(rect: Rect2) -> bool:
		return rect.get_center().distance_to(Vector2(640.0, 360.0)) < 1.0
	var help_has := func(text: String) -> bool:
		return _help_texts(hud).has(text)
	_check(not sys.is_open() and not game.menu_open and not player.input_locked and game.can_open_system_menu() and sys.get_index() == main.get_child_count() - 1
		and sys.layer == 15 and sys.layer > UiWindow.TOP_LAYER and sys.layer > hud.BANNER_LAYER and sys.layer < (main.get_node("WorldMapUI") as CanvasLayer).layer,
		"MENU: the system menu comes last in the scene tree (every window gets Esc before it) on a layer of its own (above windows and the banner, below the world map), closed to begin with")

	# Esc 开: 人物锁着(走 / 跳 / 攻击都不动), 别的按键截住(动作事件和真的按键都一样), 换语言的键照旧放过去; 鼠标够不着后面的东西
	player.skills.learn("rising_slash", player.level)
	player.skills.set_slot(0, "rising_slash")
	var debug0: bool = battle.debug_draw
	# 鼠标停在技能栏的格子上(提示框开着)按 Esc: 提示框收掉
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	var skill_tip: bool = skills_ui._tooltip.visible
	await _press("ui_cancel")
	await _step(2)
	var skill_tip_hidden: bool = sys.is_open() and not skills_ui._tooltip.visible
	await _press("ui_cancel")
	await _step(2)
	# 鼠标停在快捷栏的格子上(提示框开着)按 Esc: 也收掉(两处的提示框开着的话会留在压暗层的上面)
	await _mouse_move(items.slot_view(Inventory.Ref.quick(0)).get_global_rect().get_center())
	var tip_shown: bool = items._tooltip.visible
	await _press("ui_cancel")
	await _step(2)
	var opened: bool = sys.is_open() and sys.menu_visible() and not sys.options_visible() and not sys.confirm_visible() and game.menu_open and player.input_locked and not items._tooltip.visible \
		and not skills_ui._tooltip.visible
	var pos := player.global_position
	Input.action_press("move_right")
	await _step(10)
	Input.action_release("move_right")
	await _tap("jump")
	await _tap("attack")
	for action in ["toggle_inventory", "toggle_skills", "toggle_character", "toggle_world_map", "toggle_debug"]:
		await _press(action)
	await _key_tap(KEY_I)
	await _key_tap(KEY_K)
	var swallowed: bool = not items.is_open() and not skills_ui.is_open() and not char_ui.is_open() and not game.world_map_open and battle.debug_draw == debug0 and sys.menu_visible()
	# 先挪开再停回快捷栏的格子上: 鼠标一直停在那儿的话不会再"进入"一次, 考不出压暗的一层挡没挡
	await _mouse_move(Vector2(640.0, 200.0))
	await _mouse_move(items.slot_view(Inventory.Ref.quick(0)).get_global_rect().get_center())
	var no_tooltip: bool = not items._tooltip.visible
	# 真的按键(InputEventKey, 不是 _press 的动作事件): 菜单放不放行看的是"是不是换语言的键", 按事件的类型拦的话真的 F2 到不了 main.gd
	await _key_tap(KEY_F2)
	var zh: bool = I18n.current() == "zh_CN" and sys.menu_title_text() == "系统菜单" and sys.menu_button(1).text == "返回角色选择" and sys.menu_hint_text() == "Esc  返回"
	await _key_tap(KEY_F2)
	_check(tip_shown and skill_tip and skill_tip_hidden and opened and sys.menu_title_text() == "SYSTEM" and sys.menu_button(0).text == "Options" and sys.menu_button(1).text == "Character Select"
		and sys.menu_button(2).text == "Quit Game" and sys.menu_hint_text() == "Escape  back" and centered.call(sys.menu_rect())
		and player.global_position.is_equal_approx(pos) and not player.is_airborne() and player.state != Entity.State.ATTACK,
		"MENU: Esc with no other window open brings up the system menu in the middle of the screen (Options / Character Select / Quit Game), locks the player and hides the tooltips that were showing over the bottom row")
	_check(swallowed and no_tooltip and zh and I18n.current() == "en" and sys.menu_title_text() == "SYSTEM" and sys.is_open(),
		"MENU: while it is open the other hotkeys are swallowed (windows, the world map, the debug draw; action events and real keys alike) and the mouse cannot reach the bottom row; the real F2 key still goes through and the menu follows")
	await _press("ui_cancel")
	await _step(2)
	_check(not sys.is_open() and not game.menu_open and not player.input_locked and player.state != Entity.State.ATTACK, "MENU: the next Esc closes it and hands control back (nothing pressed meanwhile comes out late)")

	# 开着别的窗口: Esc 先一个一个关它们(物品栏 -> 技能 -> 人物), 都关了才轮到系统菜单
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _press("toggle_character")
	var all_open: bool = items.is_open() and skills_ui.is_open() and char_ui.is_open()
	await _press("ui_cancel")
	var one: bool = not items.is_open() and skills_ui.is_open() and char_ui.is_open() and not sys.is_open()
	await _press("ui_cancel")
	var two: bool = not skills_ui.is_open() and char_ui.is_open() and not sys.is_open()
	await _press("ui_cancel")
	var three: bool = not char_ui.is_open() and not sys.is_open()
	await _press("ui_cancel")
	_check(all_open and one and two and three and sys.is_open() and sys.menu_visible(), "MENU: with windows open Esc closes them one by one first (inventory, skills, character); only when none is left does the next Esc open the menu")
	await _press("ui_cancel")

	# 确认框开着的时候 Esc 只关确认框, 不开系统菜单: 扔稀有物品的 / 重置技能的
	await _press("toggle_inventory")
	await _mouse_click(items.slot_view(Inventory.Ref.bag("equipment", 1)).get_global_rect().get_center())
	await _mouse_click(OUTSIDE)
	var asking: bool = items.confirm_open()
	await _press("ui_cancel")
	var still_bag: bool = not items.confirm_open() and items.is_open() and not sys.is_open() and not game.menu_open
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _mouse_click(_find_button(skills_ui, "Reset").get_global_rect().get_center())
	var reset_ask: bool = skills_ui.confirm_open()
	await _press("ui_cancel")
	_check(asking and still_bag and reset_ask and not skills_ui.confirm_open() and skills_ui.is_open() and not sys.is_open() and not game.menu_open,
		"MENU: Esc on a confirmation box (dropping a rare item, resetting the skills) only dismisses that box - it does not open the menu behind it")
	await _press("ui_cancel")

	# ---- 选项窗口: Game 页
	await _press("ui_cancel")
	await _mouse_click(at.call(sys.menu_button(0)))
	var page: bool = sys.is_open() and sys.options_visible() and not sys.menu_visible() and sys.page() == 0 and game.menu_open and player.input_locked
	_check(page and sys.options_rect().size.is_equal_approx(SystemUI.OPTIONS_SIZE) and centered.call(sys.options_rect()) and sys.options_title_text() == "Options"
		and sys.tab_button(0).text == "Game" and sys.tab_button(1).text == "Keys" and sys.back_button().text == "Back" and sys.reset_button().text == "Reset to defaults"
		and sys.status_text() == "",
		"OPTIONS: Options opens the options window in the middle of the screen (title, the Game and Keys tabs, Back, Reset to defaults) and keeps the player locked")
	var langs: Array = []
	for i in I18n.locales().size():
		langs.append(sys.language_button(i).text)
	_check(langs == ["English", "简体中文"] and sys.switch_button("commands").text == "ON" and sys.switch_button("confirm_sell").text == "ON"
		and sys.switch_button("status_panel").text == "ON"
		and sys.description_text("commands") == "Tap a skill's command to cast it: 20% of its MP cost comes back."
		and sys.description_text("confirm_sell") == "The shop asks before selling rare, epic or legendary gear."
		and sys.description_text("status_panel") == "The top-right panel in dungeons. F3 hides it too.",
		"OPTIONS: the Game page - a button per language and the gameplay switches (skill commands, confirming rare sales, the dungeon status panel), all ON, each with a line of explanation")
	var parallax: Button = sys.switch_button("background_parallax")
	var motion_en := sys.option_label_text("Background parallax") == "Background parallax" and parallax.text == "ON" \
		and sys.description_text("background_parallax") == "Turn off to reduce background motion as you move."
	await _mouse_click(at.call(sys.language_button(1)))
	_check(motion_en and parallax.text == "开" and sys.option_label_text("Background parallax") == "背景视差"
		and sys.description_text("background_parallax") == "关闭后可减轻移动时的画面晃动。" and sys.options_rect().size.is_equal_approx(SystemUI.OPTIONS_SIZE)
		and parallax.get_global_rect().end.y < sys.volume_slider("bgm").get_global_rect().position.y,
		"OPTIONS: background parallax starts on with a motion hint in both languages and fits above the volume controls")
	var zh_page: bool = ((I18n.current() == "zh_CN" and sys.options_title_text() == "选项" and sys.back_button().text == "返回" and sys.reset_button().text == "恢复默认")
		and sys.tab_button(1).text == "按键" and sys.switch_button("commands").text == "开" and sys.switch_button("status_panel").text == "开" and sys.description_text("confirm_sell") == "商店卖掉稀有 / 史诗 / 传说装备之前会先问一声。"
		and sys.description_text("status_panel") == "地牢里右上角的面板, 按 F3 也能开关。")
	await _mouse_click(at.call(sys.language_button(0)))
	_check(zh_page and I18n.current() == "en" and sys.options_title_text() == "Options", "OPTIONS: the language buttons switch the language and the whole window follows (back to English afterwards)")
	# 开关: 点一下关、再点一下开, 立刻生效、写进设置文件; 说明面板里讲指令的那一行跟着变
	var cfg := ConfigFile.new()
	await _mouse_click(at.call(parallax))
	var stable: bool = not Settings.option("background_parallax") and parallax.text == "OFF" and Settings.option("hit_shake") \
		and cfg.load(Settings.save_path) == OK and cfg.get_value("options", "background_parallax", true) == false
	await _mouse_click(at.call(parallax))
	_check(stable and Settings.option("background_parallax") and parallax.text == "ON" and cfg.load(Settings.save_path) == OK
		and cfg.get_value("options", "background_parallax", false) == true, "OPTIONS: toggling parallax saves each change without disabling hit shake")
	await _mouse_click(at.call(sys.switch_button("commands")))
	var off: bool = (not Settings.option("commands") and sys.switch_button("commands").text == "OFF" and cfg.load(Settings.save_path) == OK and cfg.get_value("options", "commands") == false
		and help_has.call("Command    commands are off  ·  Escape > Options turns them on"))
	await _mouse_click(at.call(sys.switch_button("commands")))
	_check(off and Settings.option("commands") and sys.switch_button("commands").text == "ON"
		and help_has.call("Command    tap a direction, then J / Space / Q / E: casts the skill, 20% MP back"),
		"OPTIONS: a click turns a switch off and on again - it takes effect at once (the help panel's command line), and is written to the settings file")

	# ---- Keys 页: 每个动作两格键位, 一排三个
	await _mouse_click(at.call(sys.tab_button(1)))
	var caps: bool = (sys.key_button("attack", 0).text == "J" and sys.key_button("attack", 1).text == "—" and sys.key_button("move_up", 0).text == "W" and sys.key_button("move_up", 1).text == "↑"
		and sys.key_button("switch_language", 0).text == "F2" and sys.key_button("jump", 0).text == "Space" and sys.key_label_text("attack") == "Attack" and sys.key_label_text("quick_1") == "Quick item 1"
			and sys.key_button("toggle_status_panel", 0).text == "F3" and sys.key_button("toggle_status_panel", 1).text == "—" and sys.key_label_text("toggle_status_panel") == "Status panel")
	var r_up: Rect2 = sys.key_button("move_up", 0).get_global_rect()
	var r_down: Rect2 = sys.key_button("move_down", 0).get_global_rect()
	var r_right: Rect2 = sys.key_button("move_right", 0).get_global_rect()
	_check(sys.page() == 1 and caps and is_equal_approx(r_up.position.y, r_down.position.y) and r_down.position.x > r_up.position.x
		and r_right.position.y > r_up.position.y and is_equal_approx(r_right.position.x, r_up.position.x)
		and sys.keys_hint_text() == "Click a key to change it  ·  right-click: clear  ·  Escape: cancel",
		"KEYS: the Keys page lists every action by name with its keys (two slots, an empty one shows a dash), three per row in Settings.ACTIONS' order, and says how to change them")
	# 这一页跟着语言换: 动作的名字、空格 / Esc 的键名
	await _press("switch_language")
	var zh_keys: bool = I18n.current() == "zh_CN" and sys.key_label_text("attack") == "攻击" and sys.key_label_text("quick_1") == "快捷栏道具 1" and sys.key_label_text("toggle_status_panel") == "状态面板" and sys.key_button("move_up", 1).text == "↑" \
		and sys.key_button("jump", 0).text == "空格" and sys.keys_hint_text() == "点一下键位 = 改  ·  右键 = 清掉  ·  Esc = 取消"
	await _press("switch_language")
	_check(zh_keys and sys.key_label_text("attack") == "Attack" and sys.keys_hint_text() == "Click a key to change it  ·  right-click: clear  ·  Escape: cancel",
		"KEYS: the Keys page follows the language (the actions' names, Space / Esc as key names, the hint)")
	# 点一格 = 等着按键; Esc 取消这一下(不退回上一页); 单按 Shift 不算; 按 I = 攻击和物品栏的键交换, 这一下按键本身不干别的
	await _mouse_click(at.call(sys.key_button("attack", 0)))
	var waiting: bool = sys.capturing() == {"action": "attack", "slot": 0} and sys.key_button("attack", 0).text == "..." and sys.status_text() == "Press a key for Attack  ·  Escape: cancel"
	await _key_tap(KEY_ESCAPE)
	var cancelled: bool = sys.capturing()["action"] == "" and sys.key_button("attack", 0).text == "J" and sys.status_text() == "" and sys.options_visible() and sys.page() == 1 and game.menu_open
	await _mouse_click(at.call(sys.key_button("attack", 1)))     # 空格位: 取消之后恢复成 —
	await _key_tap(KEY_ESCAPE)
	var empty_again: bool = sys.key_button("attack", 1).text == "—" and sys.status_text() == ""
	await _mouse_click(at.call(sys.key_button("attack", 0)))
	await _key_tap(KEY_SHIFT)
	var modifier: bool = sys.capturing()["action"] == "attack" and sys.key_button("attack", 0).text == "..."
	await _key_tap(KEY_I)
	await _step(2)
	_check(waiting and cancelled and empty_again and modifier and Settings.keys_of("attack") == PackedInt32Array([KEY_I, KEY_NONE]) and Settings.keys_of("toggle_inventory") == PackedInt32Array([KEY_J, KEY_NONE])
		and sys.key_button("attack", 0).text == "I" and sys.key_button("toggle_inventory", 0).text == "J" and sys.status_text() == "Swapped with Inventory"
		and sys.capturing()["action"] == "" and not items.is_open() and player.state != Entity.State.ATTACK,
		"KEYS: clicking a slot waits for a key (Esc cancels, a bare Shift does not count); pressing I binds it to Attack, swapping with Inventory - the key press itself does nothing else")
	# 没人用的键直接绑上
	await _mouse_click(at.call(sys.key_button("skill_1", 0)))
	await _key_tap(KEY_Z)
	await _mouse_click(at.call(sys.key_button("quick_1", 0)))
	await _key_tap(KEY_7)
	await _step(2)
	var quick_caps: Array = []
	for i in Inventory.QUICK_SIZE:
		quick_caps.append(items.slot_view(Inventory.Ref.quick(i)).key_label)
	_check(Settings.keys_of("skill_1") == PackedInt32Array([KEY_Z, KEY_NONE]) and Settings.keys_of("quick_1") == PackedInt32Array([KEY_7, KEY_NONE]) and sys.status_text() == ""
		and SkillDB.action_key("attack") == "I" and SkillDB.action_key("toggle_inventory") == "J" and SkillDB.slot_key(0) == "Z" and skills_ui.bar_slot(0).key_label == "Z"
		and quick_caps == ["7", "2", "3", "4", "5", "6"]
		and help_has.call("Move      WASD / ↑←↓→ (x2 = dash)        Jump  Space        Attack  I  (x3 = combo)")
		and help_has.call("J  inventory      K  skills      P  character      L  quests      X  talk      Escape  menu")
		and help_has.call("7 2 3 4 5 6  quick items      Z E F G H C  cast skills      F1  debug draw      F2  language")
		and help_has.call("Command    tap a direction, then I / Space / Z / E: casts the skill, 20% MP back"),
		"KEYS: a key nobody uses is bound straight away; the key caps follow everywhere - the help panel's lines, the skill bar, the quick bar, SkillDB.action_key")
	# 按下的就是这一格原来的键(Space 在跳跃上): 什么都不变; 这一下按键也不会传给正有焦点的那个按钮(不然又等着按键)
	await _mouse_click(at.call(sys.key_button("jump", 0)))
	await _key_tap(KEY_SPACE)
	_check(sys.capturing()["action"] == "" and Settings.keys_of("jump") == PackedInt32Array([KEY_SPACE, KEY_NONE]) and sys.status_text() == "" and not player.is_airborne(),
		"KEYS: pressing the key the slot already has changes nothing - the key press neither reaches the focused button (it would wait for a key again) nor the player")
	# 换页 / 回系统菜单: 不再等按键, 状态行清空
	await _mouse_click(at.call(sys.key_button("attack", 0)))
	await _mouse_click(at.call(sys.tab_button(0)))
	var tab_ends: bool = sys.capturing()["action"] == "" and sys.status_text() == "" and sys.page() == 0
	await _mouse_click(at.call(sys.tab_button(1)))
	await _mouse_click(at.call(sys.key_button("attack", 0)))
	await _mouse_click(at.call(sys.back_button()))
	var back_ends: bool = sys.capturing()["action"] == "" and sys.menu_visible() and not sys.options_visible()
	await _mouse_click(at.call(sys.menu_button(0)))
	var back_clears: bool = sys.options_visible() and sys.status_text() == ""
	await _press("ui_cancel")
	await _press("ui_cancel")
	_check(tab_ends and back_ends and back_clears and not sys.is_open() and not game.menu_open,
		"OPTIONS: changing the page or going back stops waiting for a key and clears the status line; Back returns to the menu, the next Esc to the game")
	# 用新的键真的玩: J 开物品栏(不再是攻击), I 普攻
	await _key_tap(KEY_J)
	var j_opens: bool = items.is_open() and player.state != Entity.State.ATTACK
	await _key_tap(KEY_I)
	var i_attacks: bool = player.state == Entity.State.ATTACK and player._segments[0].skill == ""
	await _key_tap(KEY_J)
	_check(j_opens and i_attacks and not items.is_open(), "KEYS: the new keys drive the game - J opens the inventory (it no longer attacks), I does the basic attack")
	await _step(45)
	# 别处的键帽也跟着换: 扔东西的确认框里写的是捡东西的键, 大地图的提示里是开大地图的键
	Settings.bind("pick_up", 0, KEY_Y)
	Settings.bind("toggle_world_map", 0, KEY_M)
	Settings.bind("jump", 0, KEY_V)
	await _key_tap(KEY_J)
	await _mouse_click(items.slot_view(Inventory.Ref.bag("equipment", 1)).get_global_rect().get_center())
	await _mouse_click(OUTSIDE)
	var hint_ok: bool = items.confirm_open() and items._confirm_hint.text == "It lands on the ground here. Walk up to it and press Y to pick it up again."
	await _press("ui_cancel")
	await _key_tap(KEY_J)
	_check(hint_ok and not items.is_open() and _world_map(main)._hint.text == "M / Esc  close      click a continent for its map, then a dungeon, then a difficulty"
		and help_has.call("Move      WASD / ↑←↓→ (x2 = dash)        Jump  V        Attack  I  (x3 = combo)")
		and help_has.call("J  inventory      K  skills      P  character      L  quests      Y  talk      Escape  menu")
		and help_has.call("World map     M  ->  pick a continent, a dungeon and a difficulty"),
		"KEYS: the key caps in other places follow too - the drop confirmation names the new pick-up key, the world map's hint the new map key, the help panel's lines")

	# 右键一格 = 清掉; 最后一个键不清, 状态行写原因; 说明面板里方向键跟着少一个
	await _press("ui_cancel")
	await _mouse_click(at.call(sys.menu_button(0)))
	await _mouse_click(at.call(sys.tab_button(1)))
	# 等着按键的时候右键 = 取消这次改键, 不清那一格
	await _mouse_click(at.call(sys.key_button("attack", 0)))
	await _mouse_click(at.call(sys.key_button("move_down", 1)), MOUSE_BUTTON_RIGHT)
	var rc_cancels: bool = sys.capturing()["action"] == "" and Settings.keys_of("move_down") == PackedInt32Array([KEY_S, KEY_DOWN]) and sys.status_text() == ""
	await _mouse_click(at.call(sys.key_button("attack", 0)), MOUSE_BUTTON_RIGHT)
	var last_key: bool = Settings.keys_of("attack") == PackedInt32Array([KEY_I, KEY_NONE]) and sys.status_text() == "Every action keeps at least one key."
	await _mouse_click(at.call(sys.key_button("move_up", 1)), MOUSE_BUTTON_RIGHT)
	_check(rc_cancels and last_key and Settings.keys_of("move_up") == PackedInt32Array([KEY_W, KEY_NONE]) and sys.key_button("move_up", 1).text == "—" and sys.status_text() == ""
		and help_has.call("Move      WASD / ←↓→ (x2 = dash)        Jump  V        Attack  I  (x3 = combo)"),
		"KEYS: right-click clears a slot (the help panel shows the keys that remain) and cancels a key change without clearing; an action's last key is kept and the status line says why")
	# 只重置开关(Settings.reset_options)也刷新界面: 按钮的文字跟着回去
	Settings.set_option("confirm_sell", false)
	Settings.reset_options()
	_check(Settings.option("confirm_sell") and sys.switch_button("confirm_sell").text == "ON", "OPTIONS: resetting just the switches refreshes the window as well (the switch reads ON again)")
	# 恢复默认: 开关和按键都回去; Back / Esc 回到系统菜单, 再一次 Esc 才回到游戏
	Settings.set_option("confirm_sell", false)
	await _mouse_click(at.call(sys.reset_button()))
	var restored: bool = (Settings.keys_of("attack") == PackedInt32Array([KEY_J, KEY_NONE]) and Settings.keys_of("toggle_inventory") == PackedInt32Array([KEY_I, KEY_NONE]) and Settings.keys_of("skill_1") == PackedInt32Array([KEY_Q, KEY_NONE])
		and Settings.keys_of("move_up") == PackedInt32Array([KEY_W, KEY_UP]) and Settings.option("confirm_sell") and sys.switch_button("confirm_sell").text == "ON"
		and sys.status_text() == "Everything is back to the defaults.")
	await _mouse_click(at.call(sys.back_button()))
	var to_menu: bool = sys.menu_visible() and not sys.options_visible() and sys.is_open() and game.menu_open
	await _mouse_click(at.call(sys.menu_button(0)))
	await _press("ui_cancel")
	_check(restored and sys.key_button("attack", 0).text == "J" and help_has.call("Move      WASD / ↑←↓→ (x2 = dash)        Jump  Space        Attack  J  (x3 = combo)")
		and to_menu and sys.menu_visible() and not sys.options_visible() and sys.is_open(),
		"OPTIONS: Reset to defaults puts every key and switch back (the key caps follow); Back and Esc return to the system menu, not to the game")

	# ---- 返回角色选择 / 退出游戏: 先确认; Cancel / Esc 留在菜单里
	await _mouse_click(at.call(sys.menu_button(1)))
	var ask_title: bool = (sys.confirm_visible() and not sys.menu_visible() and sys.confirm_title_text() == "Return to character select?"
		and sys.confirm_note_texts() == PackedStringArray(["Your progress is saved first."])
		and sys.confirm_yes().text == "Character Select" and sys.confirm_no().text == "Cancel" and centered.call(sys.confirm_rect()))
	await _mouse_click(at.call(sys.confirm_no()))
	var stayed: bool = not sys.confirm_visible() and sys.menu_visible() and sys.is_open() and left[0] == 0
	await _mouse_click(at.call(sys.menu_button(1)))
	await _press("ui_cancel")
	var esc_stays: bool = not sys.confirm_visible() and sys.menu_visible() and sys.is_open() and left[0] == 0
	await _mouse_click(at.call(sys.menu_button(2)))
	var ask_quit: bool = sys.confirm_visible() and sys.confirm_title_text() == "Quit the game?" and sys.confirm_note_texts() == PackedStringArray(["Your progress is saved first."]) and sys.confirm_yes().text == "Quit"
	await _mouse_click(at.call(sys.confirm_no()))
	_check(ask_title and stayed and esc_stays and ask_quit and not sys.confirm_visible() and quits[0] == 0, "LEAVE: Character Select and Quit Game ask first (the menu hides behind the smaller box); Cancel or Esc stays in the menu")
	# 确认了: 先存盘(改动的自动存已经落盘, 这儿是它自己写的那一次), 再走; 人物先恢复控制
	inv.add_gold(7)
	await _step(3)
	var writes: int = SaveDB.writes
	var gold_now: int = inv.gold
	await _mouse_click(at.call(sys.menu_button(1)))
	await _mouse_click(at.call(sys.confirm_yes()))
	var saved: bool = (left[0] == 1 and quits[0] == 0 and SaveDB.writes == writes + 1 and int(SaveDB.read()["player"]["inventory"]["gold"]) == gold_now
		and not sys.is_open() and not game.menu_open and not player.input_locked)
	await _press("ui_cancel")
	writes = SaveDB.writes
	await _mouse_click(at.call(sys.menu_button(2)))
	await _mouse_click(at.call(sys.confirm_yes()))
	_check(saved and quits[0] == 1 and left[0] == 1 and SaveDB.writes == writes + 1 and not sys.is_open() and not player.input_locked,
		"LEAVE: confirming saves first (the menu's own write, even though nothing was pending) and then leaves for the character select / quits; the player is unlocked either way")

	# ---- 大地图排在前面: 它开着的时候 Esc 关它, 不开菜单; 菜单开着开不了大地图; 切换地点的时候开不了
	_check(game.open_world_map() and game.world_map_open, "MENU: setup - the world map opens from town")
	await _press("ui_cancel")
	var map_first: bool = not game.world_map_open and not sys.is_open()
	await _press("ui_cancel")
	var refused: bool = sys.is_open() and not game.open_world_map() and not game.world_map_open and not game.open_system_menu()
	await _press("ui_cancel")
	var map_blocks: bool = game.open_world_map() and not game.open_system_menu() and not game.menu_open and game.world_map_open
	await _press("ui_cancel")
	_check(map_first and refused and map_blocks and game.can_open_system_menu() and not game.world_map_open,
		"MENU: Esc closes the world map first without opening the menu; the menu cannot open while it is already open or the world map is showing")
	# 人物锁着输入的时候开不了: 别的原因锁的(换房间), 和切换地点的黑屏期间(这一段用真的过渡)
	player.input_locked = true
	await _press("ui_cancel")
	var no_menu_locked: bool = not sys.is_open() and not game.menu_open and not game.open_system_menu()
	player.input_locked = false
	game.fade_time = 0.2
	game.enter_town()                   # 不等它做完: 趁黑屏还没退按 Esc
	await _step(3)
	var fading: bool = game.transitioning and player.input_locked
	await _press("ui_cancel")
	var no_menu_in_fade: bool = fading and not sys.is_open() and not game.menu_open and not game.open_system_menu()
	await _settle(main, 600)
	game.fade_time = 0.0
	_check(no_menu_locked and no_menu_in_fade and game.can_open_system_menu() and not game.transitioning and game.place is PlaceMap,
		"MENU: the menu cannot open while the player is locked - by a room change, or during a place change's fade (a real fade here)")

	# ---- 商店里"卖稀有及以上先确认"的开关
	var town := game.place as PlaceMap
	var south := town.place_at(Vector2i(0, 1))
	town.jump_to(south.cell)
	await _step(2)
	var merchant := _npc_of(south, "Merchant")
	player.global_position = merchant.global_position + Vector2(60.0, 40.0)
	# 这一段只考菜单和商店: 把任务都算完成过, 商人没有任务上的事了, X 直接开商店(有任务的时候先开说话的面板, 见 _test_quests_ui)
	for q in QuestDB.quests():
		player.quests.done[q.id] = 1
	await _step(2)
	var shop_ui: ShopUI = main.get_node("ShopUI")
	# 菜单开着的时候开不了商店(人物锁着)
	await _press("ui_cancel")
	var no_shop: bool = sys.is_open() and not game.open_shop("general_store") and not shop_ui.is_open()
	await _press("ui_cancel")
	await _press("pick_up")
	await _step(2)
	## 把卖的那一页第 i 行滚进可见范围, 再点它
	var sell_row := func(i: int) -> void:
		var list: Rect2 = shop_ui._scroll.get_global_rect()
		var notches := 0
		while notches < 12 and not list.encloses(shop_ui.row(i).get_global_rect()):
			notches += 1
			await _mouse_wheel(list.get_center(), shop_ui.row(i).get_global_rect().position.y > list.end.y)
		await _mouse_click(shop_ui.row(i).get_global_rect().get_center())
		await _step(1)
	var boots_price := ShopDB.sell_price(ItemDB.item("swift_boots"))
	await _mouse_click(shop_ui.tab_button(1).get_global_rect().get_center())
	await _step(1)
	var listed: Array = []
	for i in shop_ui.row_count():
		listed.append(shop_ui.row(i).def.id)
	var bi := listed.find("swift_boots")
	var boots: int = inv.count_of("swift_boots")
	var gold0: int = inv.gold
	await sell_row.call(bi)
	var asks: bool = (bi >= 0 and boots_price == 130 and shop_ui.confirm_open() and inv.count_of("swift_boots") == boots and inv.gold == gold0
		and shop_ui.hint_text() == "Click: sell the whole stack      rare or better asks first")
	await _mouse_click(shop_ui.confirm_cancel().get_global_rect().get_center())
	await _press("ui_cancel")          # 商店排在菜单前面: 这一下关的是商店
	await _press("ui_cancel")          # 再一下才开菜单
	await _mouse_click(at.call(sys.menu_button(0)))
	await _mouse_click(at.call(sys.tab_button(0)))
	await _mouse_click(at.call(sys.switch_button("confirm_sell")))
	var switched: bool = not Settings.option("confirm_sell") and sys.switch_button("confirm_sell").text == "OFF" and not shop_ui.is_open()
	await _press("ui_cancel")
	await _press("ui_cancel")
	await _press("pick_up")
	await _step(2)
	await _mouse_click(shop_ui.tab_button(1).get_global_rect().get_center())
	await _step(1)
	var short_hint: bool = shop_ui.hint_text() == "Click: sell the whole stack"
	await sell_row.call(bi)
	_check(no_shop and asks and switched and short_hint and not shop_ui.confirm_open() and inv.count_of("swift_boots") == 0 and inv.gold == gold0 + 130 and shop_ui.status_text() == "Sold  +130 G",
		"OPTIONS: the shop cannot open under the menu; it asks before selling rare gear while the switch is on; switched off in the menu (Esc closes the shop first - it is ahead in the line) it sells at once and the hint drops the note")
	await _press("ui_cancel")
	Settings.set_option("confirm_sell", true)

	# ---- 菜单开着的时候换了地点: 菜单还在, 人物照样锁着(流程收尾时解开的输入, 下一帧又锁上)
	await _press("ui_cancel")
	player.input_locked = false
	await _step(2)
	var relocked: bool = player.input_locked
	await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	await _settle(main)
	_check(relocked and sys.is_open() and game.menu_open and player.input_locked and game.place is Dungeon, "MENU: the menu survives a change of place, and the player stays locked for as long as it is open")
	await _drop(main)

	# ---- 地牢里: B / F1 也截住; 返回角色选择多说一句"这一趟不要了"
	# 按键先改好再进游戏: 界面建的时候读的键帽就是改过之后的(快捷栏 / 技能栏的格子、地牢里的说明面板)
	Settings.bind("reset", 0, KEY_T)
	Settings.bind("toggle_debug", 0, KEY_F4)     # F3 从任务 60 起是状态面板的热键, 这里拿 F4 当没人用的键
	Settings.bind("quick_1", 0, KEY_8)
	Settings.bind("skill_1", 0, KEY_Z)
	Settings.bind("toggle_world_map", 0, KEY_M)
	main = await _spawn_main()
	_pacify(main)
	game = _game(main)
	game.leaves = false
	player = game.player
	sys = main.get_node("SystemUI")
	left = [0]
	quits = [0]
	game.returning_to_title.connect(func() -> void: left[0] += 1)
	game.quitting.connect(func() -> void: quits[0] += 1)
	battle = main.get_node("Battle")
	debug0 = battle.debug_draw
	var lines := _help_texts(main.get_node("HUD"))
	var hud_now: CanvasLayer = main.get_node("HUD")
	var items_now = main.get_node("ItemUI")     # 没有类型(ItemUI / SkillUI 没有 class_name)
	var skills_now = main.get_node("SkillUI")
	var built_caps: bool = (lines.has("T  play again (new layout)        B  back to town        F4  debug draw      F2  language")
		and lines.has("Jump         Space        Attack     J        (air attack: J while jumping)")
		and lines.has("I  inventory      K  skills      P  character      L  quests      X  pick up      Escape  menu") and lines.has("8 2 3 4 5 6  quick items      Z E F G H C  cast skills      F3  status panel")
		and items_now.slot_view(Inventory.Ref.quick(0)).key_label == "8" and skills_now.bar_slot(0).key_label == "Z"
		and SkillDB.slot_key(0) == "Z" and _world_map(main)._hint.text == "M / Esc  close      click a continent for its map, then a dungeon, then a difficulty")
	Settings.reset_keys()
	_check(built_caps, "KEYS: with keys changed beforehand the game comes up showing them - the dungeon's help panel (R / B / F1, jump / attack, the windows, the bars), the quick bar, the skill bar, the world map's hint")
	await _press("ui_cancel")
	await _press("back_to_town")
	await _press("toggle_debug")
	await _press("toggle_status_panel")
	var kept_in: bool = sys.is_open() and game.place is Dungeon and battle.debug_draw == debug0 and Settings.option("status_panel") and hud_now.status_panel().visible
	await _mouse_click(at.call(sys.menu_button(1)))
	var run_note: bool = sys.confirm_visible() and sys.confirm_note_texts() == PackedStringArray(["Your progress is saved first.", "The current dungeon run is left behind."])
	await _mouse_click(at.call(sys.confirm_no()))
	await _mouse_click(at.call(sys.menu_button(2)))
	var quit_note: bool = sys.confirm_visible() and sys.confirm_note_texts() == PackedStringArray(["Your progress is saved first."])
	_check(kept_in and run_note and quit_note, "LEAVE: in a dungeon B, F1 and F3 (the status panel's hotkey) are swallowed too; leaving for the character select adds that the current run is left behind, quitting does not")
	await _drop(main)
	# 选人界面的提示也读改过的键
	Settings.bind("move_up", 0, KEY_T)
	var title := await _spawn_title()
	var title_caps: bool = title.hint_text() == "A / D  slot      T / S  select      Enter  confirm      Escape  quit      F2  language"
	title.queue_free()
	await get_tree().process_frame
	Settings.reset_keys()
	_check(title_caps, "KEYS: the character select's hint line reads the rebound keys as well")

# ---------------------------------------------------------------- 状态面板的开关
## 地牢里右上角的状态面板(分格 / 命中统计 / 命中规则 / 小地图——玩家说的"调试面板")可以收起来(任务 60): 设置里的 status_panel 默认开着;
## 热键 toggle_status_panel(默认 F3)只在地牢里有用——翻它、写进设置文件, 下一次开局还是这样; 城镇小地图不归它管;
## 选项窗口 Game 页的开关 / Keys 页的那一行; 收起来的时候连击数挪到右上角; 系统菜单开着时热键被截住; 改键之后说明面板里的键帽跟着换
func _test_status_panel() -> void:
	# ---- 数据层: 默认开着; 热键是能改键的动作之一, 默认 F3
	Settings.ensure_loaded()
	var listed := false
	for entry: Array in Settings.ACTIONS:
		listed = listed or entry == ["toggle_status_panel", "Status panel"]
	_check(Settings.option("status_panel") and Settings.OPTIONS.get("status_panel") == true and listed and Settings.keys_of("toggle_status_panel") == PackedInt32Array([KEY_F3, KEY_NONE])
		and _map_keys("toggle_status_panel") == PackedInt32Array([KEY_F3]) and SkillDB.action_key("toggle_status_panel") == "F3" and InputMap.has_action("toggle_status_panel"),
		"STATUS PANEL: the switch status_panel is on by default, and toggle_status_panel is one of the rebindable actions, bound to F3")
	var cfg := ConfigFile.new()
	_check(cfg.load(Settings.save_path) != OK or not cfg.has_section_key(Settings.SECTION_OPTIONS, "status_panel"),
		"STATUS PANEL: nothing is written to the settings file while the switch keeps its default")

	# ---- 地牢里: 面板开着; 说明面板的快捷栏那一行写着热键, 面板不变宽(最宽的还是 R / B / F1 / F2 那一行)
	var main := await _spawn_main()
	_pacify(main)
	var game := _game(main)
	var hud: CanvasLayer = main.get_node("HUD")
	var sys: SystemUI = main.get_node("SystemUI")
	var battle: BattleSpace = main.get_node("Battle")
	var panel: Control = hud.status_panel()
	var combo: Control = hud.combo_readout()
	var help_rect: Rect2 = hud._help.get_parent().get_global_rect()
	var bars := "1 2 3 4 5 6  quick items      Q E F G H C  cast skills      F3  status panel"
	await _step(2)
	var shown: bool = panel.visible and hud.status_panel_wanted() and panel.get_global_rect().position.is_equal_approx(Vector2(664.0, 16.0)) and is_equal_approx(panel.get_global_rect().size.x, 600.0)
	_check(shown and _help_texts(hud).has(bars) and _help_texts(hud).size() == 11 and is_equal_approx(help_rect.size.x, 572.0),
		"STATUS PANEL: in a dungeon the status panel shows in the top-right corner (600 wide) and the help panel's quick-bar line names the hotkey - the help panel is no wider than before (572)")

	# ---- 热键(动作事件): 收起来、记进设置文件; 说明面板 / 追踪栏不动; 连击数挪到右上角(两块角上的面板都没显示时从 16 起)
	await _press("toggle_status_panel")
	cfg = ConfigFile.new()
	battle.combo.add(3)
	await _step(2)
	var corner: Rect2 = combo.get_global_rect()
	_check(not panel.visible and not hud.status_panel_wanted() and not Settings.option("status_panel") and cfg.load(Settings.save_path) == OK and cfg.get_value("options", "status_panel") == false
		and hud._help.get_parent().visible and _help_visible(hud) == _help_texts(hud) and combo.visible and is_equal_approx(corner.position.y, 16.0) and is_equal_approx(corner.end.x, 1264.0),
		"STATUS PANEL: the hotkey takes the status panel away, writes status_panel = false to the settings file and leaves the help panel whole; the combo count now hangs from the corner itself (16 px from the top and from the right edge)  [%s]" % str(corner))
	battle.combo.reset()

	# ---- 真的按 F3: 回来, 连击数跟着面板回到底下; 热键是"翻", 不是只会关
	await _key_tap(KEY_F3)
	var back: bool = panel.visible and Settings.option("status_panel")
	battle.combo.add(2)
	await _step(2)
	var under: Rect2 = combo.get_global_rect()
	await _key_tap(KEY_F3)
	var gone_again: bool = not panel.visible and not Settings.option("status_panel")
	await _key_tap(KEY_F3)
	cfg = ConfigFile.new()
	_check(back and gone_again and panel.visible and is_equal_approx(under.position.y, panel.get_global_rect().end.y + 8.0) and cfg.load(Settings.save_path) == OK
		and cfg.get_value("options", "status_panel") == true and SkillDB.action_key("toggle_status_panel") == "F3",
		"STATUS PANEL: a real F3 brings the panel back (the combo count hangs under it again); F3 toggles - once more takes it away, once more brings it back, and the file says so")
	battle.combo.reset()

	# ---- 开着物品栏窗口(压着面板底下几行, 面板让位)的时候热键照样管用; 放回来还是让位
	await _press("toggle_inventory")
	await _step(4)
	var yielded: bool = panel.visible and not hud._labels["points"].is_visible_in_tree() and hud._labels["lane"].is_visible_in_tree()
	await _key_tap(KEY_F3)
	var away_under_window: bool = not panel.visible
	await _key_tap(KEY_F3)
	await _step(2)
	_check(yielded and away_under_window and panel.visible and not hud._labels["points"].is_visible_in_tree() and hud._labels["lane"].is_visible_in_tree(),
		"STATUS PANEL: with the inventory window covering the panel's lower rows the hotkey still works - the whole panel goes, and comes back yielding to the window as before")
	await _press("toggle_inventory")
	await _step(3)

	# ---- 城镇里(开关开着进来): 那个角上是城镇小地图, 状态面板不显示; 热键不做事。只按一下就看开关变没变(按两下翻了又翻回去, 看不出它做没做事)
	await game.enter_town()
	await _settle(main)
	var town_on: bool = hud.town_panel().visible and not panel.visible and not hud.status_panel_wanted() and Settings.option("status_panel")
	await _press("toggle_status_panel")
	var on_unchanged: bool = Settings.option("status_panel") and hud.town_panel().visible and not panel.visible
	await _key_tap(KEY_F3)
	_check(town_on and on_unchanged and Settings.option("status_panel") and hud.town_panel().visible and not panel.visible,
		"STATUS PANEL: in town the corner holds the town map, not the status panel (even with its switch on), and the hotkey does nothing there - one press, then a real F3: the switch stays on, the town map keeps showing")

	# ---- 开关关着的时候进城: 城镇小地图照样显示(它不归这个开关管), 热键照样不做事
	await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	await _settle(main)
	await _press("toggle_status_panel")   # 回地牢里按才关得掉
	await game.enter_town()
	await _settle(main)
	var town_off: bool = hud.town_panel().visible and not Settings.option("status_panel")
	await _press("toggle_status_panel")
	var off_unchanged: bool = not Settings.option("status_panel") and hud.town_panel().visible
	await _key_tap(KEY_F3)
	cfg = ConfigFile.new()
	_check(town_off and off_unchanged and not Settings.option("status_panel") and hud.town_panel().visible and cfg.load(Settings.save_path) == OK and cfg.get_value("options", "status_panel") == false,
		"STATUS PANEL: with the switch off the town map still shows in that corner (the switch is not about the town map), and the hotkey still does nothing in town (the file keeps false)")

	# ---- 关着的进地牢: 一开始就没有面板(重读设置文件也是关着的); 热键开回来
	await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	await _settle(main)
	_pacify(main)
	Settings._reset()
	Settings.ensure_loaded()
	var starts_hidden: bool = not panel.visible and not Settings.option("status_panel") and not hud.status_panel_wanted() and not hud.town_panel().visible
	await _key_tap(KEY_F3)
	_check(starts_hidden and panel.visible and hud.status_panel_wanted(),
		"STATUS PANEL: entering a dungeon with the switch off starts without the panel (the file is read back and still says off); the hotkey brings it up")

	# ---- 选项窗口: Game 页的开关 ON 和它的说明(带着热键); 菜单开着的时候热键被截住; 开关点一下 = 关, 当场生效(面板在压暗层后面收起来)、写盘
	await _press("ui_cancel")
	await _mouse_click(sys.menu_button(0).get_global_rect().get_center())
	await _step(2)
	var sw: Button = sys.switch_button("status_panel")
	var on_page: bool = sys.page() == 0 and sw.text == "ON" and sys.description_text("status_panel") == "The top-right panel in dungeons. F3 hides it too." and Settings.option("status_panel")
	var panel_rect: Rect2 = sys.options_rect()
	await _press("toggle_status_panel")
	await _key_tap(KEY_F3)
	var swallowed: bool = Settings.option("status_panel") and sys.is_open() and sys.page() == 0
	await _mouse_click(sw.get_global_rect().get_center())
	await _step(2)
	cfg = ConfigFile.new()
	_check(on_page and swallowed and not Settings.option("status_panel") and sw.text == "OFF" and not panel.visible and cfg.load(Settings.save_path) == OK
		and cfg.get_value("options", "status_panel") == false and panel_rect.size.is_equal_approx(SystemUI.OPTIONS_SIZE) and panel_rect.size.y > 450.0,
		"OPTIONS: the Game page has the third switch (ON, its line names the hotkey); while the menu is open the hotkey is swallowed, a click on the switch turns the panel off at once and is written to the settings file (the window grew for the third switch: %s)" % str(panel_rect.size))

	# ---- 中文(菜单开着的时候按 F2 换的, 不是在中文下新开的场景): 开关 / 说明 / Keys 页的那一行 / 说明面板里的键帽,
	#      还有 Game 页里选项的名字(以前换语言不重写它们: Language / 音量那几行留着英文, 任务 60 顺手修了)
	var en_labels: Array = [sys.option_label_text("Language"), sys.option_label_text("Skill command input"), sys.option_label_text("Confirm selling rare or better"), sys.option_label_text("Status panel"),
		sys.option_label_text("BGM Volume"), sys.option_label_text("SFX Volume"), sys.option_label_text("Voice Volume"), sys.option_label_text("no such")]
	await _press("switch_language")
	await _step(2)
	var zh_labels: Array = [sys.option_label_text("Language"), sys.option_label_text("Skill command input"), sys.option_label_text("Confirm selling rare or better"), sys.option_label_text("Status panel"),
		sys.option_label_text("BGM Volume"), sys.option_label_text("SFX Volume"), sys.option_label_text("Voice Volume")]
	await _mouse_click(sys.tab_button(1).get_global_rect().get_center())
	await _step(3)
	var r_lang: Rect2 = sys.key_button("switch_language", 0).get_global_rect()
	var r_new: Rect2 = sys.key_button("toggle_status_panel", 0).get_global_rect()
	var zh: bool = (I18n.current() == "zh_CN" and sys.switch_button("status_panel").text == "关" and sys.description_text("status_panel") == "地牢里右上角的面板, 按 F3 也能开关。"
		and sys.key_label_text("toggle_status_panel") == "状态面板" and sys.key_label_text("switch_language") == "语言"
		and _help_texts(hud).has("1 2 3 4 5 6  快捷栏道具      Q E F G H C  放技能      F3  状态面板"))
	var keys_page: bool = (sys.page() == 1 and sys.key_button("toggle_status_panel", 0).text == "F3" and sys.key_button("toggle_status_panel", 1).text == "—"
		and is_equal_approx(r_new.position.y, r_lang.position.y) and r_new.position.x > r_lang.end.x and r_new.end.x <= 1280.0)
	await _press("switch_language")
	await _step(2)
	var en_again: bool = I18n.current() == "en" and sys.switch_button("status_panel").text == "OFF" and sys.key_label_text("toggle_status_panel") == "Status panel"
	_check(zh and keys_page and en_again and sys.key_button("toggle_status_panel", 0).text == "F3",
		"STATUS PANEL / KEYS: the switch, its line, the action's name and the help panel's line all follow the language (状态面板, 关); the Keys page lists it next to Language (the tenth row, two slots, F3 and a dash)")
	var zh_label_list: Array = ["语言", "技能指令输入", "出售稀有及以上装备时确认", "状态面板", "背景音乐音量", "音效音量", "配音音量"]
	var en_label_list: Array = ["Language", "Skill command input", "Confirm selling rare or better", "Status panel", "BGM Volume", "SFX Volume", "Voice Volume"]
	_check(en_labels == en_label_list + [""] and zh_labels == zh_label_list and en_labels.size() == 8
		and [sys.option_label_text("Language"), sys.option_label_text("Status panel"), sys.option_label_text("Voice Volume")] == ["Language", "Status panel", "Voice Volume"],
		"OPTIONS: switching the language while the options are open rewrites the Game page's option names too - language, the three switches, the three volumes (they used to stay in the language the scene was built in)")

	# ---- 改键: 点这一格按 T -> 绑上 T(没人用); 关了菜单, 说明面板里 / 选项窗口的说明里的键帽是 T, 按 T 真的开关面板
	await _mouse_click(r_new.get_center())
	await _key_tap(KEY_T)
	await _step(2)
	var rebound: bool = Settings.keys_of("toggle_status_panel") == PackedInt32Array([KEY_T, KEY_NONE]) and sys.status_text() == "" and sys.key_button("toggle_status_panel", 0).text == "T"
	await _press("ui_cancel")
	await _press("ui_cancel")
	await _step(3)
	var help_t: bool = _help_texts(hud).has("1 2 3 4 5 6  quick items      Q E F G H C  cast skills      T  status panel") and not panel.visible
	await _key_tap(KEY_T)
	var t_works: bool = panel.visible and Settings.option("status_panel")
	await _key_tap(KEY_F3)
	_check(rebound and help_t and t_works and panel.visible and Settings.option("status_panel") and SkillDB.action_key("toggle_status_panel") == "T",
		"KEYS: rebinding the hotkey to T works - the help panel's line names T, T toggles the panel and F3 no longer does")

	# ---- 截图脚本临时收起(set_panels_hidden)和这个开关各管各的
	await _key_tap(KEY_T)   # 开关关着
	hud.set_panels_hidden(true)
	hud.set_panels_hidden(false)
	var still_off: bool = not panel.visible and not hud.status_panel_wanted()
	await _key_tap(KEY_T)   # 开关开着
	hud.set_panels_hidden(true)
	var stashed: bool = not panel.visible and not hud.status_panel_wanted()
	hud.set_panels_hidden(false)
	await _step(1)
	_check(still_off and stashed and panel.visible and hud.status_panel_wanted(),
		"STATUS PANEL: the capture script's set_panels_hidden and the switch are independent - putting the panels back does not turn a switched-off panel on, and a switched-on panel goes with the others while they are stashed and comes back with them")

	# ---- 恢复默认: 开关回到开、热键回到 F3
	Settings.set_option("status_panel", false)
	await _press("ui_cancel")
	await _mouse_click(sys.menu_button(0).get_global_rect().get_center())
	await _step(2)
	var desc_t: bool = sys.description_text("status_panel") == "The top-right panel in dungeons. T hides it too."   # 说明里的键帽也从输入映射读(这时热键还是 T)
	await _mouse_click(sys.reset_button().get_global_rect().get_center())
	await _step(2)
	var restored: bool = (desc_t and Settings.option("status_panel") and sys.switch_button("status_panel").text == "ON" and Settings.keys_of("toggle_status_panel") == PackedInt32Array([KEY_F3, KEY_NONE])
		and sys.description_text("status_panel") == "The top-right panel in dungeons. F3 hides it too.")
	await _press("ui_cancel")
	await _press("ui_cancel")
	await _step(3)
	_check(restored and panel.visible and SkillDB.action_key("toggle_status_panel") == "F3" and _help_texts(hud).has(bars),
		"OPTIONS: the switch's line names the rebound hotkey (T); Reset to defaults turns the switch back on and gives the hotkey F3 back (the help panel's line and the switch's line follow); the panel shows again once the menu is closed")
	await _drop(main)

	# ---- 关了游戏再开: 新开的地牢里一开始就没有面板
	Settings.set_option("status_panel", false)
	main = await _spawn_main()
	hud = main.get_node("HUD")
	await _step(2)
	var fresh: bool = not hud.status_panel().visible and not hud.status_panel_wanted() and not Settings.option("status_panel")
	await _drop(main)
	Settings.set_option("status_panel", true)
	cfg = ConfigFile.new()
	_check(fresh and Settings.option("status_panel") and cfg.load(Settings.save_path) == OK and cfg.get_value("options", "status_panel") == true,
		"STATUS PANEL: a new game in a dungeon starts with the panel switched off (the setting is remembered) - and back on writes true to the file")
