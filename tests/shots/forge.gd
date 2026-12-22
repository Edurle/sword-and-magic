extends "res://tests/capture_base.gd"
## 截图的一组: forge。只拍这一组: 命令后面加 -- --part=forge
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 97 ~ 97r. 强化的进阶(任务 84): 无视防御的攻击、保护券、增幅(红字)。只重拍这一组的时候在命令后面加 -- --part=forge。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_forge() -> void:
	Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
	await _step(4)
	var main: Node2D = await _spawn()
	var game := _game(main)
	var player := game.player
	var battle: BattleSpace = main.get_node("Battle")
	var items: CanvasLayer = main.get_node("ItemUI")
	var shop_ui: ShopUI = main.get_node("ShopUI")
	battle.debug_draw = false
	var inv := player.inventory
	var sword: ItemStack = inv.stack_at(_ref_of(inv, "iron_sword"))
	sword.plus = 3
	sword.durability = 17.0
	inv.add_gold(5000)
	inv.changed.emit()
	await _step(130)   # 等地名横幅淡掉
	# 掷出来一定败的种子(界面强化用的是全局的随机数): 确认之后马上掷, 中间不等帧
	var fail_seed := 0
	for k in range(1, 20000):
		seed(k)
		if randf() > 0.999:
			fail_seed = k
			break

	# 97. +3 的铁剑: 强化加的是无视防御的物理 / 魔法攻击(和 DNF 一样, 官网《装备强化》)
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(_slot_center(items, _ref_of(inv, "iron_sword")))
	await _shot("97_forge_tooltip_ignore_defense")
	await _step(30)
	# 97b. 增幅书(消耗品页)的提示框: 用了给一件装备打上红字(力量), 不是右键直接用——先选装备
	inv.add(ItemDB.item("amp_book"), 2)
	inv.changed.emit()
	await _mouse_move(OUTSIDE)
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())
	await _step(4)
	await _mouse_move(_slot_center(items, _ref_of(inv, "amp_book")))
	await _shot("97b_forge_amplify_book_tooltip")
	# 97c. 右键增幅书 = 选装备: 能打的格子描一圈红框(穿着的几件 + 装备页里的), 最下面两行提示换成怎么选 / 怎么取消; 换到装备页, 红框还在
	await _mouse_click(_slot_center(items, _ref_of(inv, "amp_book")), MOUSE_BUTTON_RIGHT)
	await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())
	await _mouse_move(OUTSIDE)
	await _step(4)
	await _shot("97c_forge_amplify_book_picking")
	# 97d. 左键点在铁剑上: 红字打上了——角上的 +3 是红的, 提示框写 Amplify +3: 强化的加成 · 力量 +7(这一行是红的)
	await _mouse_move(_slot_center(items, _ref_of(inv, "iron_sword")))
	await _mouse_click(_slot_center(items, _ref_of(inv, "iron_sword")))
	await _step(6)
	await _mouse_move(OUTSIDE)
	await _mouse_move(_slot_center(items, _ref_of(inv, "iron_sword")))
	await _shot("97d_forge_amplified_tooltip")
	# 97e. 刚打了红字还没增幅的戒指(物品栏里又放了一个): 角上一个红点, 提示框只写红字是哪一种; 旁边铁剑的 +3 是红的
	inv.add(ItemDB.item("copper_ring"))
	var red_ring := Inventory.Ref.bag("equipment", 0)
	for ref in inv.equipment_refs(true):
		if inv.stack_at(ref).def.id == "copper_ring":
			red_ring = ref
	inv.stack_at(red_ring).amplify = "int"
	inv.changed.emit()
	await _step(2)
	await _mouse_move(OUTSIDE)
	await _mouse_move(_slot_center(items, red_ring))
	await _shot("97e_forge_red_letter_only")

	# 97f. 铁匠铺的强化页: 标题旁的保护券开关(身上有两张强化保护券: ON), 鼠标停在 +12 的武器上——用了券: 失败退回 +0、用掉一张券
	await _mouse_move(OUTSIDE)
	await _press("toggle_inventory")
	var town := game.place as PlaceMap
	var west: Place = town.place_at(Vector2i(-1, 0))
	town.jump_to(west.cell)
	await _step(130)   # 等地名横幅淡掉
	var smith := _npc_of(west, "Blacksmith")
	player.global_position = smith.global_position + Vector2(60.0, 45.0)
	player.facing = -1
	await _step(6)
	var weapon: ItemStack = inv.stack_at(Inventory.Ref.equip("weapon"))
	weapon.plus = 12
	inv.add(ItemDB.item("iron_scrap"), 9)
	inv.add(ItemDB.item("forge_ticket"), 2)
	inv.add(ItemDB.item("amp_ticket"), 1)
	inv.add(ItemDB.item("soul_essence"), 5)
	inv.changed.emit()
	game.open_shop("forge")
	await _step(4)
	await _click_shop_tab(shop_ui, 4)
	await _scroll_shop_row(shop_ui, 0)
	await _mouse_move(shop_ui.row(0).get_global_rect().get_center())
	await _shot("97f_forge_ticket_switch_tooltip")
	# 97g. 点这一行: 会碎的那一步先确认——用着券, 写的是失败了退回 +0、用掉一张券
	await _mouse_click(shop_ui.row(0).get_global_rect().get_center())
	await _step(4)
	await _shot("97g_forge_ticket_confirm")
	# 97h. 确认, 掷一定败: 武器回到 +0(没碎), 用掉一张券, 状态行写着用掉了保护券
	seed(fail_seed)
	shop_ui._confirm_go()
	await _mouse_move(OUTSIDE)
	await _step(4)
	await _shot("97h_forge_ticket_failed")
	# 97i. 开关关掉(OFF): 这一步又是"失败了装备被破坏", 提示框写着没用券、物品栏里有两张
	weapon.plus = 12
	inv.changed.emit()
	await _mouse_move(OUTSIDE)
	await _mouse_click(shop_ui.ticket_button().get_global_rect().get_center())
	await _mouse_move(shop_ui.row(0).get_global_rect().get_center())
	await _shot("97i_forge_ticket_off")
	await _mouse_move(OUTSIDE)
	await _mouse_click(shop_ui.ticket_button().get_global_rect().get_center())   # 开回去
	await _until(func() -> bool: return shop_ui._status_time <= 0.0, 400)   # 等上一张的状态行没了(它留 2.5 秒)
	weapon.plus = 0
	inv.changed.emit()
	await _step(2)   # 货单重画过、排完版, 行的位置才是对的(刚建出来的行还没排: 位置先按默认的算)
	# 97j. 打了红字的铁剑在强化页上是增幅: 小字里写着 Amplify, 花费是增幅的(金币 + 矛盾的结晶体); 提示框: 红字现在加多少 -> 下一级加多少
	var row := _shop_row_of(shop_ui, "iron_sword")
	await _scroll_shop_row(shop_ui, row)
	await _mouse_move(shop_ui.row(row).get_global_rect().get_center())
	await _shot("97j_forge_amplify_row")
	# 97k. 增幅到会碎的那一步(+10 -> +11): 提示框里是用券的那一步(退回 +0)和身上那张增幅保护券
	sword.plus = 10
	inv.changed.emit()
	await _step(2)
	await _scroll_shop_row(shop_ui, row)
	await _mouse_move(shop_ui.row(row).get_global_rect().get_center())
	await _shot("97k_forge_amplify_ticket_tooltip")
	# 97l / 97m. 确认框问的是 Amplify(成功率 40%, 失败退回 +0、用掉一张券); 确认, 掷一定败——铁剑回到 +0, 增幅保护券用掉了
	await _mouse_click(shop_ui.row(row).get_global_rect().get_center())
	await _step(4)
	await _shot("97l_forge_amplify_confirm")
	seed(fail_seed)
	shop_ui._confirm_go()
	await _mouse_move(OUTSIDE)
	await _step(4)
	await _shot("97m_forge_amplify_failed")
	await _drop(main)

	# 97n / 97o. 无视防御的攻击, 真打的样子(三块面板收起来): 打一只防御 3000 的食人魔(200 防御减一半, 3000 只剩十六分之一)。
	# 97n 拿普通的训练剑: 一下只掉 1 点; 97o 换上 +10 的铁剑(强化加的 44 点攻击无视防御): 那 44 点整个算 + 剩下那一点
	main = await _spawn_single()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	inv = player.inventory
	await _clear_view(main)
	player.level = 10
	player.global_position = (game.place as Node2D).to_global(Vector2(420.0, 416.0))
	player.facing = 1
	var wall := _spawn_monster_at(main, "ogre", Vector2(760.0, 416.0), 500000)
	wall.defense = 3000.0
	wall.facing = -1
	var probe := AttackDef.make({"damage": 100, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 400.0, 240.0)})
	await _step(30)
	_pin_random(8400)
	battle._resolve([Hitbox.new(player, probe)], player.arena, true)
	await _step(12)
	await _shot("97n_forge_ignore_defense_plain")
	weapon = inv.stack_at(Inventory.Ref.equip("weapon"))
	weapon.plus = 0
	inv.equip_from(_ref_of(inv, "iron_sword"))
	inv.stack_at(Inventory.Ref.equip("weapon")).plus = 10
	inv.changed.emit()
	await _step(4)
	_pin_random(8401)
	battle._resolve([Hitbox.new(player, probe)], player.arena, true)
	await _step(12)
	await _shot("97o_forge_ignore_defense_plus10")
	await _drop(main)

	# 97p ~ 97r. 中文: 增幅的装备的提示框(增幅 +3: …… · 力量 +7)、增幅书选装备时的两行提示、强化页的开关和增幅的那一行
	main = await _spawn()
	game = _game(main)
	player = game.player
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	items = main.get_node("ItemUI")
	shop_ui = main.get_node("ShopUI")
	inv = player.inventory
	sword = inv.stack_at(_ref_of(inv, "iron_sword"))
	sword.plus = 3
	sword.amplify = "str"
	inv.add(ItemDB.item("amp_book"))
	inv.add_gold(5000)
	inv.changed.emit()
	I18n.set_locale("zh_CN")
	await _step(130)   # 等地名横幅淡掉
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(_slot_center(items, _ref_of(inv, "iron_sword")))
	await _shot("97p_forge_amplified_tooltip_zh")
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())
	await _mouse_move(_slot_center(items, _ref_of(inv, "amp_book")))
	await _mouse_click(_slot_center(items, _ref_of(inv, "amp_book")), MOUSE_BUTTON_RIGHT)
	await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())
	await _mouse_move(OUTSIDE)
	await _step(4)
	await _shot("97q_forge_amplify_picking_zh")
	await _press("ui_cancel")
	await _press("toggle_inventory")
	town = game.place as PlaceMap
	west = town.place_at(Vector2i(-1, 0))
	town.jump_to(west.cell)
	await _step(130)   # 等地名横幅淡掉
	smith = _npc_of(west, "Blacksmith")
	player.global_position = smith.global_position + Vector2(60.0, 45.0)
	player.facing = -1
	await _step(6)
	inv.add(ItemDB.item("forge_ticket"), 2)
	inv.add(ItemDB.item("amp_ticket"), 1)
	inv.add(ItemDB.item("soul_essence"), 5)
	inv.changed.emit()
	game.open_shop("forge")
	await _step(4)
	await _click_shop_tab(shop_ui, 4)
	row = _shop_row_of(shop_ui, "iron_sword")
	await _scroll_shop_row(shop_ui, row)
	await _mouse_move(shop_ui.row(row).get_global_rect().get_center())
	await _shot("97r_forge_amplify_row_zh")
	I18n.set_locale("en")
	await _step(4)
	await _drop(main)
