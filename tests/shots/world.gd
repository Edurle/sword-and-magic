extends "res://tests/capture_base.gd"
## 截图的一组: world。只拍这一组: 命令后面加 -- --part=world
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 64 ~ 64n. 大陆地图和城镇的九个街区。只重拍这一组的时候在命令后面加 -- --part=world。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_world() -> void:
	# 64. 新人物的大地图: 点了世界地图上的 Sylvana, 放大成它的大陆地图。底是按大陆的颜色程序铺的一块, 一条虚线的路按顺序串起 8 个地牢,
	#     每个地牢一张程序画的占位图片(没配图的样子: 左上角推荐等级, 下面一条名字), 左上角多了 World map; 第一个地牢选着(金框),
	#     其余的没到等级: 图片上是锁、边框是暗的。右边: 大陆的名字 / 等级范围 / 一句介绍, 地牢的列表(一次露 4 行, 多的滚动), 选中的地牢和难度
	var main: Node2D = await _spawn()
	var game := _game(main)
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	var world_map: WorldMapUI = main.get_node("WorldMapUI")
	Input.warp_mouse(_to_window(Vector2(640.0, 690.0)))   # 鼠标别停在小地图上
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_world_map")
	await _step(6)
	await _mouse_click(world_map.area_center(WorldDB.area("sylvana")))
	await _step(6)
	await _shot("64_continent_map")
	# 64b. 点了还没到等级的大陆(Ignis 要 Lv.6): 照样放大, 每张图片上都是锁, 列表每一行都是灰的, 难度块全锁着、Enter 是灰的, 下面红字写还差几级
	await _mouse_click(world_map.back_button().get_global_rect().get_center())
	await _mouse_click(world_map.area_center(WorldDB.area("ignis")))
	await _step(6)
	await _shot("64b_continent_map_locked")
	await _drop(main)

	# 64c / 64d. 满级的人物看 Strum 的大陆地图: 通关过的地牢, 图片的边框是已经通关的最高一档难度的颜色(Normal 灰白 / Expert 蓝 / Master 紫 / King 金), 列表里也一样;
	#     在地图上点了最后一个地牢(Skyvault Gallery)的图片: 列表一次只露 4 行, 它那一行滚到看得见(滚动条跟着下去); 鼠标停在 Static Ruins 上(白框)。
	#     点了左上角的 World map: 回到世界地图, 选中的大陆还选着(陆地描金边); 等级 / 任务 / 通关记录都给上, 七个大陆都开着(没有暗色和锁)
	main = await _spawn()
	game = _game(main)
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	world_map = main.get_node("WorldMapUI")
	await _step(170)
	game.player.level = 30
	game.cleared = {"tower_base": 4, "arc_plain": 3, "thunder_gorge": 2, "stormsand_sea": 1, "sealed_hall": 4, "rail_graveyard": 3, "static_ruins": 2}
	_finish_all_quests(main)
	game._rescan_unlocks()
	await _press("toggle_world_map")
	await _step(2)
	await _mouse_click(world_map.area_center(WorldDB.area("strum")))
	await _mouse_click(world_map.marker_center(WorldDB.dungeon("tower_summit")))
	await _mouse_move(world_map.marker_center(WorldDB.dungeon("static_ruins")))
	await _step(4)
	await _shot("64c_continent_map_cleared")
	game.cleared["tower_summit"] = 1
	game.cleared["storm_eye"] = 1
	game.cleared["ancient_ruins"] = 1
	game._rescan_unlocks()
	await _mouse_click(world_map.back_button().get_global_rect().get_center())
	await _mouse_move(world_map.back_button().get_global_rect().position + Vector2(4.0, 440.0))   # 海面上: 哪块陆地都不停
	await _step(4)
	await _shot("64d_world_map_all_open")
	await _drop(main)

	# 64e. 从霜门坊的霜门走进去(Lv.15, Generator Core 通关过: Nordheim 开着): 门还开在身后(压暗了), 大地图直接开在 Nordheim 的大陆地图上、选中它的第一个地牢
	main = await _spawn()
	game = _game(main)
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	var town := game.place as PlaceMap
	var frost := _district_of_gate(town, "nordheim")
	town.jump_to(frost.cell)
	await _step(130)
	game.player.level = 15
	game.cleared = {"sealed_hall": 1}
	_finish_all_quests(main)
	game.player.global_position = frost.arrival_at_portal("nordheim")
	game.player.facing = -1
	await _step(4)
	game.open_world_map("nordheim")
	await _step(6)
	await _shot("64e_continent_map_from_gate")
	await _drop(main)

	# 64f / 64g. 探针(真的配置里没写、拍完读回真的): 配了图的样子, 满级的人物看 Sylvana 的大陆地图。
	#     64f: 区域的 map(大陆地图的底图)——换掉程序铺的那一块, 虚线的路和地牢的图片照旧画在上面;
	#     64g: 再给每个地牢配 picture(图片; 这里拿道具的图标顶替, 真的要另画)——换掉程序画的占位
	main = await _spawn()
	game = _game(main)
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	world_map = main.get_node("WorldMapUI")
	await _step(170)
	game.player.level = 30
	_finish_all_quests(main)
	game._rescan_unlocks()
	var quiet := func(_m: String) -> void: pass
	var sylvana := WorldDB.area("sylvana")
	var real_map: Dictionary = sylvana.map_bg   # 翠郁大陆真的配了底图和图片(任务 52): 探针拍完要读回它们, 不是清空
	var real_pictures := {}
	for d in sylvana.dungeons:
		real_pictures[d.id] = d.picture
	sylvana.map_bg = Art.parse_backdrop("res://assets/backgrounds/marsh_hall.png", "probe", quiet)
	await _press("toggle_world_map")
	await _step(2)
	await _mouse_click(world_map.area_center(sylvana))
	await _step(6)
	await _shot("64f_continent_map_backdrop")
	var pictures := {"forest_trail": "slime_jelly", "bloomway": "potion_cure", "elder_canopy": "hunting_sword", "thunder_ruins": "ogre_tusk",
		"crystal_roots": "element_shard", "still_lake": "potion_mp_large", "root_labyrinth": "barkskin_belt", "poison_marsh": "potion_antidote"}
	for d in sylvana.dungeons:
		d.picture = Art.parse_backdrop("res://assets/icons/%s.png" % pictures[d.id], "probe", quiet)
	await _step(6)
	await _shot("64g_continent_map_pictures")
	sylvana.map_bg = real_map
	for d in sylvana.dungeons:
		d.picture = real_pictures[d.id]
	await _drop(main)

	# 64h. 城镇小地图: 九个街区——广场在正中(金色的方块: 人物在这儿), 四条街通向四方, 四个角上是四座门坊; 鼠标停在左上角的霜门坊上(白边),
	#      面板下面写着它的名字和通向的大陆。方块里只画有用的记号: 上沿朝上的箭头 = 通向大陆的晶门(颜色 = 那个大陆的颜色), 下沿的金币 = 开店的 NPC;
	#      线 = 走得通(粗的是开放的街道, 细的是门洞)
	main = await _spawn()
	game = _game(main)
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	town = game.place as PlaceMap
	var town_hud: CanvasLayer = main.get_node("HUD")
	var town_map: TownMap = town_hud.town_map()
	Input.warp_mouse(_to_window(Vector2(640.0, 660.0)))
	await _step(170)   # 等地名横幅淡掉
	Input.warp_mouse(_to_window(town_map.global_position + town_map.cell_rect(Vector2i(-1, -1)).get_center()))
	await _step(4)
	await _shot("64h_town_map_nine")
	Input.warp_mouse(_to_window(Vector2(640.0, 660.0)))   # 鼠标别停在小地图上
	# 64i. 东门(和广场一样深): 通向 Absus 的晶门(生成的画面, 任务 57), 门洞里的光是大陆的颜色; 门牌往右挪开说明面板
	await _shoot_district(main, town.def.place_of_portal("absus").cell, "64i_town_east_gate")
	# 64j ~ 64m. 四个角上的门坊(纵深 224): 霜门(蓝)/ 天门(浅蓝)/ 烬门(红)/ 荒门(黄), 门洞里的光和门牌的边是通向的那个大陆的颜色; 门牌往右挪开说明面板
	for ward: Array in [["nordheim", "64j_town_frost_gate"], ["zephyr", "64k_town_sky_gate"], ["ignis", "64l_town_ember_gate"], ["terra", "64m_town_barren_gate"]]:
		await _shoot_district(main, town.def.place_of_portal(str(ward[0])).cell, str(ward[1]))
	# 64n. 中文的城镇小地图(人物回到广场, 鼠标停在霜门坊上)
	town.jump_to(Vector2i.ZERO)
	await _step(130)
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	I18n.set_locale("zh_CN")
	await _step(4)
	Input.warp_mouse(_to_window(town_map.global_position + town_map.cell_rect(Vector2i(-1, -1)).get_center()))
	await _step(4)
	await _shot("64n_town_map_zh")
	I18n.set_locale("en")
	await _step(4)
	await _drop(main)
