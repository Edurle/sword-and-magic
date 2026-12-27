extends "res://tests/capture_base.gd"
## 截图的一组: art。只拍这一组: 命令后面加 -- --part=art
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 69 ~ 69k. 生成的美术(任务 52 的试验)。只重拍这一组的时候在命令后面加 -- --part=art。都是配置里真的写着的。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_art() -> void:
	# 69. 集市广场: 任务 57 重出的背景图(墙脚线在 47% 那条线上、前立面在 82%; 门洞 / 台阶 / 人物 / 水池照旧画在上面)和带着生成画面的榆树 / 摊位 / 水池 / 路灯 / 菜篮子。
	#     三块面板收起来, 好看清背景图(任务 52 那一版是两个摊位 / 两棵榆树 / 两盏路灯)
	var main: Node2D = await _spawn()
	var game := _game(main)
	var player: Player = game.player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)
	Input.warp_mouse(_to_window(Vector2(640.0, 150.0)))   # 天上, 底下哪个格子也没停着(停在快捷栏上会画出悬停的框)
	await _step(170)   # 等地名横幅淡掉
	player.global_position = Vector2(610.0, 486.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(4)
	await _shot("69_town_square_art")
	# 69b. 西巷: 这条街的第一间民房带着生成的画面(任务 57 重出的; 占地 / 挡路不变); 人物站在民房和翠门之间
	var town: PlaceMap = game.place
	town.jump_to(Vector2i(-1, 0))
	await _step(130)
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	var lane: Place = town.current
	player.global_position = lane.to_global(Vector2(500.0, 500.0))   # 民房的占地到 x 460, 翠门的触发区从 x 540 起: 站在两者之间
	player.velocity = Vector2.ZERO
	player.facing = -1
	await _step(4)
	await _shot("69b_west_lane_house")
	await _drop(main)

	# 69c / 69d. 满级的人物看翠郁大陆的大陆地图(生成的底图 + 八张生成的图片): 通关过的下沿星标是已经通关的最高一档难度的颜色, 没通关过的没有星标;
	#     点了虫巢废墟的图片(列表滚到看得见), 鼠标停在静谧之湖上(白框)。69d 是中文的
	main = await _spawn()
	game = _game(main)
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	var world_map: WorldMapUI = main.get_node("WorldMapUI")
	await _step(170)
	game.player.level = 30
	game.cleared = {"forest_trail": 4, "bloomway": 3, "elder_canopy": 2, "thunder_ruins": 1, "crystal_roots": 4, "still_lake": 3, "root_labyrinth": 2}
	_finish_all_quests(main)
	game._rescan_unlocks()
	await _press("toggle_world_map")
	await _step(2)
	await _mouse_click(world_map.area_center(WorldDB.area("sylvana")))
	await _mouse_click(world_map.marker_center(WorldDB.dungeon("thunder_ruins")))
	await _mouse_move(world_map.marker_center(WorldDB.dungeon("still_lake")))
	await _step(4)
	await _shot("69c_continent_map_art")
	I18n.set_locale("zh_CN")
	await _step(4)
	await _shot("69d_continent_map_art_zh")
	I18n.set_locale("en")
	await _step(4)
	await _drop(main)

	# 69e ~ 69i. 孢子温室(手摆的布局: 起点房和一间普通房是一屏大, 一间普通房两屏宽, Boss 房 3 x 2)。一屏大的房间用生成的背景图。
	#     房间里自己掷出来的可破坏物收掉, 摆上这个大陆的三种: 陶花盆 / 玻璃培养罐 / 缠藤的木箱(两个, 一个挨打用)
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	var greenhouse := WorldDB.dungeon("forest_trail")
	var d := await _enter_dungeon(main, greenhouse, _art_layout())
	d.jump_to(Vector2i(1, 0))
	_pacify(main)        # 先定住再推帧: 怪要站在刷出来的那一刻的位置上
	_hold_still(main)    # 待机的动画停在第一帧: 两遍拍出来才一样
	await _step(170)   # 等换房间的横幅淡掉
	var world: Node2D = d.room.world
	for node in world.get_children():
		if node is Breakable:
			node.queue_free()
	await _step(1)
	_put_breakable(main, "syl_flowerpot", Vector2(596.0, 446.0))     # 人物左边(这一间掷出来的障碍物在左下和右中, 让开)
	_put_breakable(main, "syl_jar", Vector2(520.0, 398.0))
	_put_breakable(main, "syl_crate", Vector2(1040.0, 410.0))
	var crate: Breakable = _put_breakable(main, "syl_crate", Vector2(1010.0, 500.0))
	player.global_position = d.room.to_global(Vector2(680.0, 480.0))
	player.velocity = Vector2.ZERO
	player.facing = 1
	Input.warp_mouse(_to_window(Vector2(620.0, 420.0)))   # 两块面板之间的空地上, 什么都不悬停
	await _step(6)
	await _shot("69e_greenhouse_room")
	# 69f. 同一间房, 三块面板收起来
	main.get_node("HUD").set_panels_hidden(true)
	await _step(4)
	await _shot("69f_greenhouse_room_clear")
	main.get_node("HUD").set_panels_hidden(false)
	# 69g ~ 69i. 木箱的三个样子, 镜头放大 3 倍近看: 一屏大的房间镜头对着房间正中, 放大后看得见的是正中的 427 x 240。面板收起来。
	#     69e 摆的那几个收掉(花盆就站在这一拳的判定框里, 会被顺手打碎、撒一地金币); 怪(AI 关着)挪到左边镜头外面——收掉的话这一间就算清空了,
	#     会弹出 ROOM CLEARED 的横幅; 左边一个没挨过打的木箱作对照, 人物右边那个挨两下(这一拳的判定框够不着左边那个)
	main.get_node("HUD").set_panels_hidden(true)
	d.camera.zoom = Vector2(3.0, 3.0)
	for node in world.get_children():
		if node is Breakable:
			node.queue_free()
	var out_of_view: Array[Vector2] = [Vector2(150.0, 440.0), Vector2(100.0, 560.0), Vector2(40.0, 520.0)]
	for i in range(d.room.monsters.size()):
		(d.room.monsters[i] as Node2D).global_position = d.room.to_global(out_of_view[i % out_of_view.size()])
	await _step(1)
	_put_breakable(main, "syl_crate", Vector2(500.0, 430.0))
	crate = _put_breakable(main, "syl_crate", Vector2(720.0, 436.0))
	player.global_position = d.room.to_global(Vector2(580.0, 436.0))
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(8)
	await _shot("69g_crate_idle_art")
	# 69h. 挨了一下: 换成挨过打的图(木板裂开、掉了一块), 旁边那个没挨过
	var jab := AttackDef.make({"damage": 1, "duration": 0.4, "active_from": 0.05, "active_to": 0.1, "box": Rect2(10.0, -50.0, 150.0, 90.0), \
		"hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "lunge": 0.0})
	player.start_attack(jab)
	var hit := await _until(func() -> bool: return crate.left < crate.def.hits, 40)
	await _step(22)   # 等挨打的那一下白光没了、动作播完
	await _shot("69h_crate_hit_art")
	# 69i. 第二下打碎: 碎的特效(一张图, 半秒)在它站的地方放一次。等它没了要隔着弱引用等: lambda 捕获的节点被释放之后再调用它会报错。
	#     掉出来的东西收掉: 撒在哪儿是随机的, 留着两遍拍出来不一样
	var left: WeakRef = weakref(crate)
	player.start_attack(jab)
	var broke := await _until(func() -> bool: return left.get_ref() == null, 40)
	for node in world.get_children():
		if node is GroundDrop:    # 东西和金币堆都是 GroundDrop
			node.queue_free()
	await _step(5)
	await _shot("69i_crate_break_art")
	if not hit or not broke:
		push_error("69h / 69i: the crate was not hit / not broken (hit %s, broke %s)" % [hit, broke])
	await _drop(main)

	# 69j. 毒沼泽一屏大的房间: 生成的背景图(后墙是雾里的枯树林, 下面是木板路和前立面)
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)
	var marsh := WorldDB.dungeon("poison_marsh")
	d = await _enter_dungeon(main, marsh, _art_layout())
	d.jump_to(Vector2i(1, 0))
	_pacify(main)
	_hold_still(main)
	await _step(170)
	player.global_position = d.room.to_global(Vector2(640.0, 480.0))
	player.velocity = Vector2.ZERO
	await _step(10)
	await _shot("69j_marsh_room_art")
	await _drop(main)

	# 69k. 孢子温室两屏宽的房间: 这种大小还没有背景图(任务 52 只出了一屏大的那一张), 还是程序画的地面和后墙
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)
	d = await _enter_dungeon(main, WorldDB.dungeon("forest_trail"), _art_layout())
	d.jump_to(Vector2i(2, 0))
	_pacify(main)
	_hold_still(main)
	await _step(170)
	_move_to(d, d.room.to_global(Vector2(1280.0, 480.0)))
	player.velocity = Vector2.ZERO
	await _step(10)
	await _shot("69k_greenhouse_wide_room")
	await _drop(main)
