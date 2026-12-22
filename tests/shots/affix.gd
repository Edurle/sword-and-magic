extends "res://tests/capture_base.gd"
## 截图的一组: affix。只拍这一组: 命令后面加 -- --part=affix
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

# ---------------------------------------------------------------- 随机词条(任务 85)
## 98 ~ 98m 是装备的随机词条: 怪物掉的随机装备按稀有度带几条(稀有 1 / 神器 2 / 史诗 3 / 传说 4), 铁匠铺多一页"转换"(DNF 的变换封印属性:
## 锁住几条、没锁的随机换)。只拍这一段: 命令后面加 -- --part=affix。带词条的装备是现摆的(词条用固定的种子掷), 真表里只有怪物掉的才带:
## 98 铁匠铺的转换页, 身上一件带词条的都没有(空货单那一句); 98b 物品栏里一件史诗武器(三条, 一条锁着)的提示框——词条的那一块、格子角上的小圆点;
## 98c 转换页的列表(每件几条、锁着几条, 右边是花费); 98d 进到那一件的词条里(头一行回到列表、每条一行——锁着的写 Unlock、没锁的写 Lock、最后是 Reroll 那一行);
## 98e 鼠标停在一条上(提示框); 98f 转换之后(状态行写换了几条、花了多少; 锁着的那条没变); 98g 钱不够(那一行是买不起的样子, 状态行);
## 98h 材料不够; 98i 能锁的条数满了(第三条不写 Lock, 右边是 —); 98j / 98k 中文的转换页和提示框;
## 98l / 98m 地牢里怪物掉的一件史诗(光柱)、捡起来以后物品栏里带着词条(掉落表是现摆的探针, 拍完换回真的)
func _capture_affix() -> void:
	Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
	await _step(4)
	var main: Node2D = await _spawn()
	var game := _game(main)
	var player := game.player
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	# 说明面板自己关(Game.dev_mode = false, _clear_view 两句里的这一句; 别用 set_panels_hidden——它把右上角的城镇小地图也收了):
	# 整套里跑到这儿, 97n / 97o 的 _clear_view 关过它、后面的组换了场景也没放回来(静态的, 换场景不跟着回去), 单拍 --part=affix 的时候它还开着——
	# 靠前面留下的状态, 单拍和整套拍出来就不是一张图(任务 85 头一批单拍的 13 张里 11 张和整套差了整个左上角)
	Game.dev_mode = false
	var items: CanvasLayer = main.get_node("ItemUI")
	var shop_ui: ShopUI = main.get_node("ShopUI")
	var inv := player.inventory
	inv.add_gold(5000)
	await _step(130)   # 等地名横幅淡掉
	var town := game.place as PlaceMap
	var west: Place = town.place_at(Vector2i(-1, 0))
	town.jump_to(west.cell)
	await _step(130)
	var smith := _npc_of(west, "Blacksmith")
	player.global_position = smith.global_position + Vector2(60.0, 45.0)
	player.facing = -1
	await _step(6)
	# 98. 转换页: 身上一件带词条的都没有
	game.open_shop("forge")
	await _step(4)
	await _click_shop_tab(shop_ui, 6)
	await _step(2)
	await _shot("98_affix_shop_empty")
	await _press("ui_cancel")
	await _step(4)
	# 三件带词条的装备: 史诗的武器三条(第三条锁着)、稀有的戒指一条、神器的耳环两条(掷点用固定的种子); 转换要的材料
	var rng := RandomNumberGenerator.new()
	rng.seed = 8501
	for id in ["ember_blade", "falcon_ring", "silver_earring"]:
		inv.add(ItemDB.item(id))
		var ref: Inventory.Ref = _ref_of(inv, id)
		inv.stack_at(ref).affixes = GearDB.roll_affixes(ItemDB.item(id), rng)
	var blade_ref: Inventory.Ref = _ref_of(inv, "ember_blade")
	var blade: ItemStack = inv.stack_at(blade_ref)
	blade.affixes[2]["locked"] = true
	inv.add(ItemDB.item("element_shard"), 20)
	inv.changed.emit()
	await _step(2)
	# 98b. 物品栏里那一件史诗武器: 提示框里词条的那一块(薄荷绿, 锁着的那条后面写一声), 格子左上角的小圆点(旁边没带词条的装备没有)
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())
	await _step(2)
	await _mouse_move(_slot_center(items, blade_ref))
	await _shot("98b_affix_tooltip")
	await _press("toggle_inventory")
	await _step(4)
	# 98c. 转换页的列表: 每件后面写几条、锁着几条, 右边是花费(金币 + 元素碎片; 史诗的贵)
	game.open_shop("forge")
	await _step(4)
	await _click_shop_tab(shop_ui, 6)
	await _step(2)
	await _shot("98c_affix_shop_list")
	# 98d. 点那一件史诗武器: 进到它的词条里——头一行是这一件(点它回到列表), 每条一行, 锁着的写 locked / Unlock, 最后是 Reroll 那一行(2 of 3 lines, 花费)
	await _mouse_click(shop_ui.row(_shop_row_of(shop_ui, "ember_blade")).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(OUTSIDE)
	await _step(2)
	await _shot("98d_affix_shop_lines")
	# 98e. 鼠标停在第一条上: 提示框是这一件的, 词条那一块里锁着的那条带着记号
	await _mouse_move(shop_ui.row(1).get_global_rect().get_center())
	await _shot("98e_affix_line_tooltip")
	# 98f. 点 Reroll 那一行: 没锁的两条各换了一条新的(种子固定), 锁着的那条没变; 状态行写换了几条、花了多少
	await _mouse_move(OUTSIDE)
	seed(8502)
	await _mouse_click(shop_ui.row(shop_ui.row_count() - 1).get_global_rect().get_center())   # 最后那一行 = Reroll
	await _mouse_move(OUTSIDE)
	await _step(4)
	await _shot("98f_affix_rerolled")
	await _until(func() -> bool: return shop_ui._status_time <= 0.0, 400)   # 等状态行没了(它留 2.5 秒)
	# 98g. 钱不够: 金币剩 10——Reroll 那一行是买不起的样子(右边红), 点它: 状态行说金币不够
	await _until(func() -> bool: return shop_ui._status_time <= 0.0, 400)
	inv.gold = 10
	inv.changed.emit()
	await _step(2)   # 货单重画过、排完版, 行的位置才是对的
	await _mouse_click(shop_ui.row(shop_ui.row_count() - 1).get_global_rect().get_center())   # 最后那一行 = Reroll
	await _mouse_move(OUTSIDE)
	await _step(4)
	await _shot("98g_affix_no_gold")
	# 98h. 钱够了、元素碎片一个都没有: 状态行说缺什么
	await _until(func() -> bool: return shop_ui._status_time <= 0.0, 400)
	inv.gold = 5000
	inv.take_items("element_shard", 20)
	inv.changed.emit()
	await _step(2)
	await _mouse_click(shop_ui.row(shop_ui.row_count() - 1).get_global_rect().get_center())
	await _mouse_move(OUTSIDE)
	await _step(4)
	await _shot("98h_affix_no_material")
	# 98i. 再锁一条: 能锁的条数满了(三条最多锁两条), 最后那条的右边是 —(锁不上)
	await _until(func() -> bool: return shop_ui._status_time <= 0.0, 400)
	inv.add(ItemDB.item("element_shard"), 20)
	inv.changed.emit()
	await _step(2)
	await _mouse_click(shop_ui.row(1).get_global_rect().get_center())   # 第一条: 锁上
	await _mouse_move(OUTSIDE)
	await _step(2)
	await _shot("98i_affix_lock_full")
	# 98j / 98k. 中文: 这一件的词条页、物品栏里的提示框
	I18n.set_locale("zh_CN")
	await _step(4)
	await _shot("98j_affix_shop_lines_zh")
	await _press("ui_cancel")
	await _step(4)
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())
	await _step(2)
	await _mouse_move(_slot_center(items, blade_ref))
	await _shot("98k_affix_tooltip_zh")
	I18n.set_locale("en")
	await _step(4)
	await _drop(main)

	# 98l / 98m. 怪物掉的一件史诗: 掉落表换成只掉史诗的探针, 打死一只史莱姆——地上一件带三条词条的武器(史诗的光柱); 捡起来以后物品栏里带着词条
	DropDB._reset()
	DropDB._parse({
		"gold": {"chance": 0.0},
		"gear": {"chance": 1.0, "level_window": 2, "rarities": [{"rarity": "epic", "weight": 1}]},
		"monsters": [{"id": "slime", "gear_chance": 1.0, "drops": []}],
	})
	DropDB._loaded = true
	main = await _spawn_single()
	game = _game(main)
	player = game.player
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	items = main.get_node("ItemUI")
	inv = player.inventory
	player.global_position = (game.place as Node2D).to_global(Vector2(420.0, 416.0))
	player.facing = 1
	var slime := _spawn_monster_at(main, "slime", Vector2(640.0, 416.0), 1)
	await _step(10)
	seed(8503)
	await _clear_view(main)
	slime.take_hit(player, Hitbox.new(player, _lethal_probe()))
	await _step(60)   # 掉出来的东西落地
	await _shot("98l_affix_drop")
	var ground := _ground(main)
	if ground.is_empty():
		push_error("98l: 史诗没有掉出来")
	else:
		for piece in ground:
			if not piece.settled:
				continue
			player.global_position = piece.global_position + Vector2(-40.0, 0.0)
			await _step(6)
			await _press("pick_up")
			await _step(10)
		# 98m. 捡起来的那一件: 物品栏的格子上有小圆点, 提示框里三条词条
		await _press("toggle_inventory")
		await _step(4)
		await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())
		await _step(2)
		var picked: Inventory.Ref = _ref_of(inv, "ember_blade")
		if picked != null:
			await _mouse_move(_slot_center(items, picked))
		await _shot("98m_affix_picked_up")
	DropDB._reset()
	DropDB.ensure_loaded()   # 换回真的掉落表
	await _drop(main)

## 98l 用的必杀的一下(同 _kill_all 的那一下)
func _lethal_probe() -> AttackDef:
	if _lethal == null:
		_lethal = AttackDef.make({"damage": 9999, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	return _lethal
