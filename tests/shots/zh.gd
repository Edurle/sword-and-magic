extends "res://tests/capture_base.gd"
## 截图的一组: zh。整套才拍(没有 --part)
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 48~53. 按 F2 换成简体中文之后的几个场景: 检查中文能显示、没有漏翻的地方。拍完换回英文
func _capture_zh() -> void:
	# 48. 城镇的广场: 按 F2 的那一刻, 屏幕中央的横幅报出新语言; 说明面板 / 状态面板已经是中文
	var main := await _spawn()
	var game := _game(main)
	var town := game.place as PlaceMap
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 鼠标别停在小地图上(前面的截图把它挪到哪儿它就还在哪儿)
	await _step(130)   # 等地名横幅淡掉
	await _press("switch_language")
	await _step(8)
	await _shot("48_zh_town_square")
	# 49. 西巷: 城门上的门牌(区域名 + 等级范围), NPC 头顶的名字; 小地图的面板里是中文的街区名和"城门 / 商店"两行
	var west := _district_of_gate(town, "sylvana")
	town.jump_to(west.cell)
	await _step(130)
	game.player.global_position = west.arrival_at_portal("sylvana")
	game.player.facing = -1
	await _step(4)
	await _shot("49_zh_town_west_lane")
	# 50. 大地图(放大到翠郁大陆): 孢子温室通关过普通, 点了还没解锁的勇士 -> 红字提示
	var world_map: WorldMapUI = main.get_node("WorldMapUI")
	game.cleared["forest_trail"] = 1
	await _press("toggle_world_map")
	await _step(4)
	await _mouse_click(world_map.area_center(WorldDB.area("sylvana")))
	await _step(4)
	await _mouse_click(world_map.chip(2).get_global_rect().get_center())
	await _shot("50_zh_world_map")
	await _drop(main)
	# 51. 地牢: 左上的说明、右上的状态面板(分格 / 命中统计 / 小地图)、左下的命中规则
	main = await _spawn()
	battle = main.get_node("Battle")
	await _enter_dungeon(main, WorldDB.dungeon("forest_trail"), _layout(WorldDB.dungeon("forest_trail")))
	battle.debug_draw = false
	await _step(4)
	await _shot("51_zh_dungeon")
	await _drop(main)
	# 51b. 中文的 Boss 房: 出场横幅、大血条、Boss 头顶的名字和条
	main = await _spawn()
	battle = main.get_node("Battle")
	var d := await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	d.jump_to(d.layout.boss_cell)
	await _step(2)
	_pacify(main)
	battle.debug_draw = false
	d.room.monsters[0].hp = 240
	# Boss 站在人物斜前方的一格(同 15c)
	d.room.monsters[0].global_position = d.room.center + Vector2(-80.0, 165.0)
	game = _game(main)
	_move_to(d, d.room.center + Vector2(-290.0, 0.0))
	game.player.facing = 1
	for m in d.room.monsters.slice(1):
		m.tag.poke()
	await _step(20)
	await _shot("51b_zh_boss_room")
	await _drop(main)
	# 51c. 中文的通关结算画面: 标题 / 用时 / 经验 / 等级 / 战利品(空着的那一句)/ 三个按钮
	main = await _spawn()
	battle = main.get_node("Battle")
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	d.jump_to(d.layout.boss_cell)
	await _step(2)
	_pacify(main)
	battle.debug_draw = false
	_capture_drop_tables()
	_kill_all(main)
	await _step(40)
	_pick_up_loot(main)
	await _step(60)
	await _shot("51c_zh_clear_results")
	DropDB._reset()
	DropDB.ensure_loaded()
	await _drop(main)
	# 51d. 中文的异常状态: 人物中了眩晕(头顶飘着名字、转着星星, 状态面板写着(眩晕), 状态条上的图标和它还剩几秒),
	#      一排怪物带着灼烧 / 中毒 / 出血 / 眩晕 / 束缚 + 减益(鼠标停在最后一只上: 图标下面写着名字和还剩几秒)
	# (不用 _spawn_single: 那是测试地牢, 名字不在翻译表里; 这里用雷鸣废墟的单房间布局, Boss 房里刷出来的怪清掉)
	main = await _spawn()
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), DungeonLayout.from_cells([Vector2i.ZERO], Vector2i.ZERO, Vector2i.ZERO))
	for m in d.room.monsters:
		m.queue_free()
	await _step(4)   # 清空之后会报通关的横幅, 等它出来再收掉
	main.get_node("HUD").hide_banner()
	await _step(2)
	battle = main.get_node("Battle")
	battle.debug_draw = false
	await _ailment_row(main, true)
	await _shot("51d_zh_status_icons")
	Input.warp_mouse(_to_window(Vector2(760.0, 540.0)))   # 鼠标挪回去(12b 之后它一直停在这儿)
	await _step(90)
	await _drop(main)
	# 52. 物品栏, 鼠标停在铁剑上: 纸娃娃里的部位名、分页、提示框(名字 / 稀有度 / 属性 / 说明 / 操作提示)
	main = await _spawn()
	game = _game(main)
	var player := game.player
	var items = main.get_node("ItemUI")
	battle = main.get_node("Battle")
	battle.debug_draw = false
	await _step(130)   # 等地名横幅淡掉
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(items.slot_view(Inventory.Ref.bag("equipment", 0)).get_global_rect().get_center())
	await _shot("52_zh_inventory_tooltip")
	# 53. 技能窗口 + 人物属性窗口(物品栏还开着): 学了升龙斩和战吼, 鼠标停在升龙斩上(提示框)
	_learn(player, "rising_slash", 1)
	_learn(player, "war_cry", 1)
	await _press("toggle_skills")
	await _press("toggle_character")
	await _step(6)
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	await _mouse_move(skills_ui.tree_slot("rising_slash").get_global_rect().get_center())
	await _shot("53_zh_skill_character")
	# 53b / 53c. 中文技能窗口里放出去的东西: 灼光斩(每一下的伤害 / 持续时间 / 间隔 / 减益一行)、幻影分身(召唤的是谁 / 存在多久 / 同时几只)
	player.set_base_class("warrioress")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("searing_ground").get_global_rect().get_center())
	await _shot("53b_zh_field_tooltip")
	player.set_base_class("swordsman")
	await _step(2)
	skills_ui.reveal("phantom_double")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("phantom_double").get_global_rect().get_center())
	await _shot("53c_zh_summon_tooltip")
	# 53d / 53e. 中文技能窗口里带属性和异常状态的提示框(火焰斩: 属性一行、灼烧的几率 / 持续几秒 / 每秒百分之几);
	#      人物属性窗口里的属强 / 属抗 / 异常抗性(26 级, 穿着一身带属强 / 属抗的装备, 括号里是加成)
	player.set_base_class("warrioress")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("flame_slash").get_global_rect().get_center())
	await _shot("53d_zh_element_tooltip")
	await _press("toggle_skills")
	await _press("toggle_inventory")
	player.level = 26
	for id in ["ember_blade", "star_sapphire", "windfire_earring", "witch_pendant", "tempered_chain", "grave_trousers", "relic_band"]:
		_wear(player, id)
	await _step(6)
	await _mouse_move(Vector2(-200.0, -200.0))
	await _shot("53e_zh_character_elements")
	await _drop(main)
	# 52b. 中文的商店: 南街的商人, "卖"的一页, 鼠标停在第一行上(提示框里的卖价和操作提示)
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	town = game.place as PlaceMap
	var south: Place = town.place_at(Vector2i(0, 1))
	town.jump_to(south.cell)
	await _step(130)   # 等地名横幅淡掉
	var merchant := _npc_of(south, "Merchant")
	player.inventory.add_gold(2345)
	player.global_position = merchant.global_position + Vector2(-70.0, 40.0)
	player.facing = 1
	await _step(6)
	await _open_shop_by_talk(main)
	var shop_ui: ShopUI = main.get_node("ShopUI")
	await _mouse_click(shop_ui.tab_button(1).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(shop_ui.row(0).get_global_rect().get_center())
	await _step(2)
	await _shot("52b_zh_shop")
	await _drop(main)
	# 55i ~ 55k. 中文的系统菜单、选项的 Game 页、Keys 页
	main = await _spawn()
	battle = main.get_node("Battle")
	battle.debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(130)   # 等地名横幅淡掉
	var sys: SystemUI = main.get_node("SystemUI")
	await _press("ui_cancel")
	await _step(2)
	await _mouse_move(MENU_IDLE)
	await _shot("55i_zh_system_menu")
	await _mouse_click(sys.menu_button(0).get_global_rect().get_center())
	await _mouse_move(MENU_IDLE)
	await _shot("55j_zh_options_game")
	await _mouse_click(sys.tab_button(1).get_global_rect().get_center())
	await _mouse_move(MENU_IDLE)
	await _shot("55k_zh_options_keys")
	await _drop(main)
	I18n.set_locale("en")

	# 54. 选人界面(游戏的主场景): 有一个角色——等级 / 经验 / 通关过几个地牢, 选中的是 GAME START(金字金边)
	# 54b. 删除角色的确认框(压暗, 写着是谁、删了找不回来); 54c. 没有角色: 空的角色栏, 按钮是 CREATE CHARACTER
	# 54d / 54e. 中文的选人界面和确认框
	SaveDB.write(_capture_save())
	var select: TitleScreen = load("res://scenes/title.tscn").instantiate()
	select.launches = false   # 只拍画面, 不真的进游戏
	get_tree().root.add_child(select)
	Input.warp_mouse(_to_window(Vector2(30.0, 700.0)))   # 鼠标别停在按钮上
	await _step(4)
	await _shot("54_character_select")
	await _press("move_down")
	await _press("ui_accept")
	await _step(2)
	await _shot("54b_delete_character")
	select.queue_free()
	await get_tree().process_frame
	SaveDB.erase()
	select = load("res://scenes/title.tscn").instantiate()
	select.launches = false
	get_tree().root.add_child(select)
	await _step(4)
	await _shot("54c_character_select_empty")
	I18n.set_locale("zh_CN")
	SaveDB.write(_capture_save())
	select.refresh()
	await _step(2)
	await _shot("54d_zh_character_select")
	await _press("move_down")
	await _press("ui_accept")
	await _step(2)
	await _shot("54e_zh_delete_character")
	select.queue_free()
	await get_tree().process_frame
	SaveDB.erase()
	I18n.set_locale("en")

	# 55l. 选人界面: 20 级、1234 点经验(升到 21 级要 1915), 只通关过一个地牢——经验的数带千分位, 通关数是单数(1 dungeon cleared)
	var played := _capture_save()
	played["player"]["level"] = 20
	played["player"]["exp"] = 1234
	played["cleared"] = {"forest_trail": 1}
	SaveDB.write(played)
	select = load("res://scenes/title.tscn").instantiate()
	select.launches = false
	get_tree().root.add_child(select)
	Input.warp_mouse(_to_window(Vector2(30.0, 700.0)))
	await _step(4)
	await _shot("55l_one_dungeon_cleared")
	select.queue_free()
	await get_tree().process_frame
	SaveDB.erase()

	# 55m ~ 55o. 数字的写法跟着语言走: 把简体中文的 numbers 临时换成千分位 . 小数点 , (只是拍这三张, 拍完恢复真正的语言列表)。
	# 55m: 20 级 1234 点经验的人物窗口(经验行)和屏幕底下的经验条; 55n: 鼠标停在灼热之地上(间隔 0,5 秒、
	# 持续时间和减益的"现在 (下一级)"); 55o: 商店窗口右上角的金币(鼠标别停在货单上, 提示框会盖住它)
	I18n._reset()
	I18n._parse([{"id": "en", "name": "English"}, {"id": "zh_CN", "name": "简体中文", "numbers": {"group": ".", "decimal": ","}}])
	I18n._loaded = true
	I18n.set_locale("zh_CN")
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.level = 20
	player.exp = 1234
	player.inventory.add_gold(1234567)
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_character")
	await _step(6)
	await _mouse_move(Vector2(800.0, 150.0))
	await _shot("55m_numbers_zh_character")
	await _press("toggle_character")
	await _press("toggle_skills")
	await _step(6)
	skills_ui = main.get_node("SkillUI")
	player.set_base_class("warrioress")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("searing_ground").get_global_rect().get_center())
	await _shot("55n_numbers_zh_skill_tooltip")
	await _press("toggle_skills")
	await _step(6)
	town = game.place as PlaceMap
	south = town.place_at(Vector2i(0, 1))
	town.jump_to(south.cell)
	await _step(130)
	merchant = _npc_of(south, "Merchant")
	player.global_position = merchant.global_position + Vector2(-70.0, 40.0)
	player.facing = 1
	await _step(6)
	await _open_shop_by_talk(main)
	await _mouse_move(Vector2(900.0, 150.0))
	await _step(2)
	await _shot("55o_numbers_zh_shop")
	await _drop(main)
	# 恢复真正的语言列表, 不把喂进去的那一份留给后面
	I18n._reset()
	I18n.ensure_loaded()
	I18n.set_locale("en")

	# 56 ~ 56c. 自然回复: 人物窗口里多出来的 HP Regen / MP Regen 两行(照 DNF 写成每分钟的数)。56: 城镇里 11 级的人物、没有加成;
	# 56b: 戴上一只只在内存里配的戒指(HP Regen +50%): 数值跟着涨、括号里是绿色的加成; 56c: 中文(单位是 /分钟, 等换语言的横幅没了再拍)。
	# 窗口比任务 35 的时候高了 30(上沿 136 -> 106): 默认摆法下说明面板的 6 行说明全让它压到了, 只剩标题和街区那一行
	main = await _spawn()
	game = _game(main)
	player = game.player
	player.level = 11
	await _step(170)   # 等地名横幅淡掉
	Input.warp_mouse(_to_window(Vector2(800.0, 150.0)))
	await _press("toggle_character")
	await _step(6)
	await _shot("56_regen_rows")
	ItemDB._parse_item({"id": "capture_regen_ring", "name": "Capture Regen Ring", "type": "equipment", "slot": "ring", "level": 1, "rarity": "common", "icon": "res://icon.svg", "stats": {"hp_regen": 50}})
	player.inventory.add(ItemDB.item("capture_regen_ring"))
	for tab in player.inventory.bag:
		for i in player.inventory.bag[tab].size():
			var stack: ItemStack = player.inventory.bag[tab][i]
			if stack != null and stack.def.id == "capture_regen_ring":
				player.inventory.equip_from(Inventory.Ref.bag(tab, i))
	await _step(6)
	await _shot("56b_regen_rows_bonus")
	await _press("switch_language")
	await _step(200)   # 等"Language: ..."的横幅淡没了(显示 1.5 秒 + 淡出), 不然它压在表上
	await _shot("56c_regen_rows_zh")
	await _press("switch_language")
	await _step(2)
	await _press("toggle_character")
	await _step(2)
	ItemDB._items.erase("capture_regen_ring")
	await _drop(main)

	# 57 ~ 57k. 装备的进阶(和 DNF 一样)。57: 物品栏窗口的第 4 行锁着(暗一截、中间一把小锁), 鼠标停在锁着的格子上: 提示框写怎么开; 铁剑强化过, 格子的角上写着 +3;
	# 57b: 停在 +3 的铁剑上: 名字前面带等级, 多出强化的加成和耐久两行; 57c: 套装(斥候套装穿齐 2 件: 提示框里套装那一块, 生效的那一档是绿的, 穿在身上的两件是金字);
	# 57d: 武器磨损了(耐久 0): 提示框里红字写着属性失效, 格子里的图标泛红; 57e: 用了扩充券之后第 4 行开了(头上飘着 Inventory expanded);
	# 57f: 铁匠铺的"修理"页(每行是耐久和修理费, 右下是 Repair all 和总价; 鼠标停在一行上的提示框), 57g: "强化"页(强化过的名字前带等级, 右边是下一级的成功率和花费,
	# 提示框里多出成功率和失败的后果), 57h: 强化可能损坏的那一步先确认(+12 的武器 -> +13, 成功率 25%), 57i: "分解"页(右边写能拆出什么, 提示框的价钱行也是);
	# 57j / 57k: 中文的(物品栏里锁着的行、强化页和它的提示框——失败掉 3 级)
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	items = main.get_node("ItemUI")
	battle.debug_draw = false
	var g_inv := player.inventory
	var g_sword: ItemStack = g_inv.stack_at(Inventory.Ref.bag("equipment", 0))
	g_sword.plus = 3
	g_sword.durability = 17.0
	g_inv.changed.emit()
	await _step(130)   # 等地名横幅淡掉
	var g_slot := func(ref: Inventory.Ref) -> Vector2:
		return items.slot_view(ref).get_global_rect().get_center()
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(g_slot.call(Inventory.Ref.bag("equipment", 18)))
	await _shot("57_inventory_locked")
	await _mouse_move(g_slot.call(Inventory.Ref.bag("equipment", 0)))
	await _shot("57b_gear_tooltip")
	# 57c. 套装: 20 级的人物穿上斥候外套和斥候徽章(徽章要 11 级), 鼠标停在徽章上
	player.level = 20
	g_inv.level = 20
	g_inv.add(ItemDB.item("scout_jacket"))
	g_inv.add(ItemDB.item("scout_badge"))
	g_inv.equip_from(_ref_of(g_inv, "scout_jacket"))
	g_inv.equip_from(_ref_of(g_inv, "scout_badge"))
	await _step(4)
	await _mouse_move(g_slot.call(Inventory.Ref.equip("support")))
	await _shot("57c_set_tooltip")
	# 57d. 武器磨损了
	var g_weapon: ItemStack = g_inv.stack_at(Inventory.Ref.equip("weapon"))
	g_weapon.durability = 0.0
	g_inv.changed.emit()
	await _step(2)
	await _mouse_move(g_slot.call(Inventory.Ref.equip("weapon")))
	await _shot("57d_gear_worn_out")
	g_weapon.durability = 24.0
	g_inv.changed.emit()
	# 57e. 扩充券: 放到快捷栏的第 2 格, 按 2 -> 每一页的第 4 行都开了, 头上飘一句
	await _mouse_move(OUTSIDE)
	g_inv.add(ItemDB.item("bag_ticket"))
	g_inv.transfer(_ref_of(g_inv, "bag_ticket"), Inventory.Ref.quick(1))
	await _step(4)
	await _press("quick_2")
	await _step(10)
	await _shot("57e_inventory_expanded")
	await _press("toggle_inventory")
	# 57f. 铁匠铺: "修理"页。挨了两下、武器磨到 0
	var g_town := game.place as PlaceMap
	var g_west: Place = g_town.place_at(Vector2i(-1, 0))
	g_town.jump_to(g_west.cell)
	await _step(130)   # 等地名横幅淡掉
	var g_smith := _npc_of(g_west, "Blacksmith")
	player.global_position = g_smith.global_position + Vector2(60.0, 45.0)
	player.facing = -1
	await _step(6)
	g_inv.add_gold(5000)
	for i in 2:
		g_inv.wear("hit")
	g_inv.stack_at(Inventory.Ref.equip("weapon")).durability = 0.0
	g_inv.changed.emit()
	await _open_shop_by_talk(main)
	shop_ui = main.get_node("ShopUI")
	await _mouse_click(shop_ui.tab_button(3).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(shop_ui.row(0).get_global_rect().get_center())
	await _step(2)
	await _shot("57f_shop_repair")
	# 57g. "强化"页: 鼠标停在 +3 的铁剑上
	await _mouse_click(shop_ui.tab_button(4).get_global_rect().get_center())
	await _step(2)
	var g_row := 0
	for i in shop_ui.row_count():
		if shop_ui.row(i).def.id == "iron_sword":
			g_row = i
	await _scroll_shop_row(shop_ui, g_row)
	await _mouse_move(shop_ui.row(g_row).get_global_rect().get_center())
	await _step(2)
	await _shot("57g_shop_reinforce")
	# 57h. +12 的武器 -> +13: 可能损坏, 先确认
	g_weapon.plus = 12
	g_inv.add(ItemDB.item("iron_scrap"), 9)
	g_inv.changed.emit()
	await _step(2)
	await _scroll_shop_row(shop_ui, 0)
	await _mouse_click(shop_ui.row(0).get_global_rect().get_center())
	await _step(2)
	await _shot("57h_shop_reinforce_confirm")
	await _mouse_click(shop_ui.confirm_cancel().get_global_rect().get_center())
	# 57i. "分解"页
	await _mouse_move(OUTSIDE)
	await _mouse_click(shop_ui.tab_button(5).get_global_rect().get_center())
	await _step(2)
	for i in shop_ui.row_count():
		if shop_ui.row(i).def.id == "iron_sword":
			g_row = i
	await _scroll_shop_row(shop_ui, g_row)
	await _mouse_move(shop_ui.row(g_row).get_global_rect().get_center())
	await _step(2)
	await _shot("57i_shop_disassemble")
	# 57j / 57k. 中文
	await _press("switch_language")
	await _step(200)   # 等 "Language: ..." 的横幅淡没
	game.close_shop()
	g_inv.open_rows = 3   # 物品栏退回只开着 3 行的样子
	g_inv.changed.emit()
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(g_slot.call(Inventory.Ref.bag("equipment", 18)))
	await _shot("57j_inventory_locked_zh")
	await _press("toggle_inventory")
	g_weapon.plus = 10   # 10 -> 11 失败掉 3 级
	g_inv.changed.emit()
	await _step(4)
	game.open_shop("forge")
	await _step(4)
	await _mouse_click(shop_ui.tab_button(4).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(shop_ui.row(0).get_global_rect().get_center())
	await _step(2)
	await _shot("57k_shop_reinforce_zh")
	await _press("switch_language")
	await _step(2)
	await _drop(main)

	# 58 ~ 58j. 消耗品的效果和花金币重置技能(和 DNF 一样)。58: 杂货铺的买页多了蓝药 / 解异常的药 / 三种药水 / 两本书(13 件货, 一次露 6 行), 鼠标停在小瓶蓝药上;
	# 58b: 滚到下面, 停在力量药水上(提示框里是属性加成和持续几秒); 58c: 物品栏窗口里停在铁皮药水上(防御 + 霸体);
	# 58d: 喝了三种药水和免疫棱镜: 物品栏上面的状态条里三个增益图标 + 免疫的状态图标, 人物泛着霸体的黄光, 人物属性窗口里带着加成;
	# 58e: 回了蓝又用了升龙斩秘籍: 头上飘 +24 MP 和 Learned Rising Slash;
	# 58f: 技能窗口的重置确认框(第一次: This time it is free); 58g: 重置过一次: 按钮写着 Reset  200 G, 身上只有 150 G 所以是灰的, 状态行写着重置成功;
	# 58h: 钱够了之后的确认框(This time it costs 200 G); 58i / 58j: 中文的(杂货铺里免疫棱镜的提示框、重置的确认框)
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	items = main.get_node("ItemUI")
	battle.debug_draw = false
	var c_inv := player.inventory
	skills_ui = main.get_node("SkillUI")
	var c_slot := func(ref: Inventory.Ref) -> Vector2:
		return items.slot_view(ref).get_global_rect().get_center()
	# 58 / 58b. 杂货铺: 先到南街、站到商人身边(离店员远了他的商店会自动关)
	var c_town := game.place as PlaceMap
	var c_south: Place = c_town.place_at(Vector2i(0, 1))
	c_town.jump_to(c_south.cell)
	await _step(130)   # 等地名横幅淡掉
	var c_merchant := _npc_of(c_south, "Merchant")
	player.global_position = c_merchant.global_position + Vector2(60.0, 45.0)
	player.facing = -1
	await _step(6)
	game.open_shop("general_store")
	await _step(4)
	shop_ui = main.get_node("ShopUI")
	await _mouse_move(shop_ui.row(0).get_global_rect().get_center())
	await _step(2)
	await _shot("58_shop_potions")
	await _scroll_shop_row(shop_ui, shop_ui.row_count() - 1)
	await _mouse_move(shop_ui.row(8).get_global_rect().get_center())
	await _step(2)
	await _shot("58b_shop_tonic_tooltip")
	game.close_shop()
	# 58c. 物品栏窗口里停在铁皮药水上
	c_inv.add(ItemDB.item("tonic_ironhide"))
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())
	await _step(2)
	await _mouse_move(c_slot.call(_ref_of(c_inv, "tonic_ironhide")))
	await _step(2)
	await _shot("58c_tonic_tooltip")
	# 58d. 喝三种药水和免疫棱镜
	for id in ["tonic_strength", "tonic_keen", "tonic_ironhide", "prism_immunity"]:
		c_inv.add(ItemDB.item(id))
		player.use_consumable(_ref_of(c_inv, id))
	await _mouse_move(OUTSIDE)
	await _press("toggle_inventory")
	await _press("toggle_character")
	await _step(10)
	await _shot("58d_buff_strip")
	await _press("toggle_character")
	# 58e. 回蓝 + 技能书: 放到快捷栏的第 3 / 4 格(第 1 格是开局的小瓶红药), 先把蓝用到快空
	c_inv.add(ItemDB.item("potion_mp_small"))
	c_inv.transfer(_ref_of(c_inv, "potion_mp_small"), Inventory.Ref.quick(2))
	c_inv.add(ItemDB.item("book_rising"))
	c_inv.transfer(_ref_of(c_inv, "book_rising"), Inventory.Ref.quick(3))
	player.mp = 10.0
	await _step(4)
	await _press("quick_3")
	await _step(14)
	await _press("quick_4")
	await _step(10)
	await _shot("58e_manual_learned")
	# 58f. 重置的确认框: 第一次免费
	await _press("toggle_skills")
	await _step(4)
	await _mouse_click(skills_ui.reset_button().get_global_rect().get_center())
	await _step(4)
	await _shot("58f_skill_reset_free")
	# 58g. 重置过一次: 按钮上写着 200 G, 150 G 不够 -> 灰的; 状态行写着重置成功
	await _mouse_click(skills_ui.confirm_yes().get_global_rect().get_center())
	await _step(4)
	await _shot("58g_skill_reset_price")
	# 58h. 钱够了: 按钮亮了, 确认框里写着这一次花多少
	c_inv.add_gold(100)
	await _step(4)
	await _mouse_click(skills_ui.reset_button().get_global_rect().get_center())
	await _step(4)
	await _shot("58h_skill_reset_confirm_price")
	await _mouse_click(skills_ui.confirm_no().get_global_rect().get_center())
	# 58i / 58j. 中文
	await _press("switch_language")
	await _step(200)   # 等 "Language: ..." 的横幅淡没
	game.open_shop("general_store")
	await _step(4)
	var c_row := 0
	for i in shop_ui.row_count():
		if shop_ui.row(i).def.id == "prism_immunity":
			c_row = i
	await _scroll_shop_row(shop_ui, c_row)
	await _mouse_move(shop_ui.row(c_row).get_global_rect().get_center())
	await _step(2)
	await _shot("58i_shop_prism_zh")
	game.close_shop()
	await _mouse_move(OUTSIDE)
	await _step(2)
	await _mouse_click(skills_ui.reset_button().get_global_rect().get_center())
	await _step(4)
	await _shot("58j_skill_reset_zh")
	await _mouse_click(skills_ui.confirm_no().get_global_rect().get_center())
	await _press("switch_language")
	await _step(2)
	await _drop(main)
