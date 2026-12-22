extends "res://tests/capture_base.gd"
## 截图的一组: quests。只拍这一组: 命令后面加 -- --part=quests
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 59 ~ 59t. 任务和成就。只重拍这一组的时候在命令后面加 -- --part=quests(调新加的镜头不用等前面的都拍完)。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_quests() -> void:
	var main: Node2D
	var game: Game
	var player: Player
	var d: Dungeon
	main = await _spawn(true)
	game = _game(main)
	player = game.player
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	var c_quests: QuestLog = player.quests
	var c_hud: CanvasLayer = main.get_node("HUD")
	var c_quest_ui: QuestUI = main.get_node("QuestUI")
	var c_neutral := Vector2(1000.0, 150.0)   # 鼠标停的地方: 哪个面板 / 窗口都不在
	var c_town: PlaceMap = game.place as PlaceMap
	var c_south: Place = c_town.place_at(Vector2i(0, 1))
	c_town.jump_to(c_south.cell)
	await _step(130)   # 等地名横幅淡掉
	var c_merchant := _npc_of(c_south, "Merchant")
	player.global_position = c_merchant.global_position + Vector2(-70.0, 50.0)
	player.facing = 1
	await _mouse_move(c_neutral)
	await _step(6)
	await _shot("59_town_quest_npc")
	# 59b / 59c. 说话面板: 接任务; 走开之后面板收起, 追踪栏出来了
	await _press("pick_up")
	await _step(4)
	await _shot("59b_talk_accept")
	await _mouse_click(c_quest_ui.talk_action(0).get_global_rect().get_center())
	await _step(4)
	await _mouse_move(c_neutral)
	player.global_position = c_merchant.global_position + Vector2(-320.0, 30.0)
	await _step(90)   # 等"接了任务"的飘字淡掉, 好看清商人头顶灰色的问号
	await _shot("59c_tracker_progress")
	# 59d ~ 59f. 任务手册的三页
	await _press("toggle_quests")
	await _step(4)
	await _shot("59d_journal_in_progress")
	await _mouse_click(c_quest_ui.tab_button(1).get_global_rect().get_center())
	await _step(2)
	await _shot("59e_journal_available")
	await _mouse_click(c_quest_ui.tab_button(3).get_global_rect().get_center())
	await _step(2)
	await _mouse_click(c_quest_ui.row(3).get_global_rect().get_center())
	await _mouse_move(c_neutral)
	await _step(2)
	await _shot("59f_journal_achievements")
	await _press("toggle_quests")
	# 59g. 地牢里的追踪栏: 接了每日的打碎任务(追踪上), 在普通房里清一遍怪(史莱姆讨伐的目标就够了), 再打碎两个
	c_quests.accept(QuestDB.quest("smash_crates"), player.level)
	c_quests.track("smash_crates", true)
	# (固定种子的布局: 这个房间里有几只怪每次都一样, 59j 那张才对得上)
	d = await _enter_dungeon(main, WorldDB.dungeon("forest_trail"), _layout(WorldDB.dungeon("forest_trail")))
	d.jump_to(_monster_room(d))
	await _step(4)
	_pacify(main)
	_kill_all(main)
	await _step(30)
	if c_quests.count("kill:slime") < 3:
		c_quests.note_all(["kill:", "kill:slime"], 3 - c_quests.count("kill:slime"), player)   # 这个房间里史莱姆不够 3 只
	c_quests.note_all(["break:", "break:barrel"], 2, player)
	await _step(150)   # 等"清空房间"的横幅和经验 / 升级的飘字淡掉
	c_hud.hide_banner()
	_move_to(d, d.room.center + Vector2(0.0, 30.0))
	player.velocity = Vector2.ZERO
	await _step(10)
	await _shot("59g_dungeon_tracker")
	# 59h / 59i. 回商人那儿交任务: 面板里是 Complete; 交了之后走开(面板收起), 头顶飘着"完成了任务"和奖励
	# (回城 = 换了一个地点: 旧的街区连同里面的摆设都释放了, 商人要重新找)
	await game.enter_town()
	await _settle(main)
	c_town = game.place as PlaceMap
	c_south = c_town.place_at(Vector2i(0, 1))
	c_town.jump_to(c_south.cell)
	await _step(150)   # 等回城 / 换街区的地名横幅淡掉
	c_hud.hide_banner()
	c_merchant = _npc_of(c_south, "Merchant")
	player.global_position = c_merchant.global_position + Vector2(-70.0, 50.0)
	player.facing = 1
	await _step(6)
	await _press("pick_up")
	await _step(4)
	await _shot("59h_talk_complete")
	await _mouse_click(c_quest_ui.talk_action(0).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(c_neutral)
	player.global_position = c_merchant.global_position + Vector2(-320.0, 30.0)
	await _step(8)   # 走出了说话的范围: 面板收起, 飘字没被它挡着
	await _shot("59i_turned_in_floats")
	await _step(80)   # 等飘字淡掉
	# 回去把下一个任务接上(面板里留着的那一行)
	player.global_position = c_merchant.global_position + Vector2(-70.0, 50.0)
	await _step(6)
	await _press("pick_up")
	await _step(4)
	if c_quest_ui.talk_open() and c_quest_ui.talk_row_count() > 0 and c_quest_ui.talk_action(0) != null:
		await _mouse_click(c_quest_ui.talk_action(0).get_global_rect().get_center())
		await _step(4)
	await _mouse_move(c_neutral)
	# 站到商人左上一点: 59j 那一串飘字有五句, 最高的一句在 -274, 站得靠左会被左上角的说明面板挡住
	player.global_position = c_merchant.global_position + Vector2(-100.0, 30.0)
	await _step(80)
	# 59j / 59k. 成就: 补够一个还没达成的 -> 成就的飘字(打够 10 只怪; 地牢里那一房间已经打够了的话就是打碎 20 个东西的);
	# 再打够 3 只 Boss -> 又一个, 成就点过了第一档 -> 换称号的横幅
	if c_quests.count("kill:") < 10:
		c_quests.note("kill:", 10 - c_quests.count("kill:"), player)
	else:
		c_quests.note("break:", 20 - c_quests.count("break:"), player)
	await _step(14)
	await _shot("59j_achievement_float")
	await _step(100)
	c_quests.note("kill_rank:boss", 3 - c_quests.count("kill_rank:boss"), player)
	await _step(14)
	await _shot("59k_stage_banner")
	# 59l. 成就那一页: 达成了的是金的, 称号换了一档
	await _step(170)   # 等横幅和飘字淡掉
	c_hud.hide_banner()
	await _press("toggle_quests")
	await _step(4)
	await _mouse_click(c_quest_ui.tab_button(3).get_global_rect().get_center())
	await _step(2)
	await _mouse_click(c_quest_ui.row(3).get_global_rect().get_center())
	await _mouse_move(c_neutral)
	await _step(2)
	await _shot("59l_journal_achievements_unlocked")
	# 59m. 放弃任务的确认框(接着的"去回报"那个主线)
	await _mouse_click(c_quest_ui.tab_button(0).get_global_rect().get_center())
	await _step(2)
	await _mouse_click(c_quest_ui.row(0).get_global_rect().get_center())
	await _step(2)
	await _mouse_click(c_quest_ui.abandon_button().get_global_rect().get_center())
	await _step(4)
	await _shot("59m_abandon_confirm")
	await _mouse_click(c_quest_ui.confirm_yes().get_global_rect().get_center())
	await _step(4)
	# 59n / 59o. 过了等级的主线(地牢里升到了 3 级以上, 刚放弃的那个主线就算过了): 标题旁多出"完成过去的任务"的按钮; 点了它就完成掉
	if player.level < 3:
		player.gain_exp(CharacterDB.exp_to_next(player.level) - player.exp)
		await _step(60)
		c_hud.hide_banner()
	await _mouse_move(c_neutral)
	await _step(2)
	await _shot("59n_past_quests_button")
	await _mouse_click(c_quest_ui.past_button().get_global_rect().get_center())
	await _step(14)
	await _shot("59o_past_quests_done")
	await _press("toggle_quests")
	await _step(80)
	# 59p. 大地图: 等级够了、要完成的任务没完成 -> 锁着, 下面写着差哪个任务(拍完把等级改回来)
	var c_level := player.level
	player.level = 10
	game._rescan_unlocks()
	game.open_world_map("strum")
	await _step(6)
	await _mouse_move(c_neutral)
	await _shot("59p_world_map_quest_lock")
	await _press("toggle_world_map")
	player.level = c_level
	game._rescan_unlocks()
	# 59q ~ 59s. 中文: 任务手册 + 追踪栏(接了废墟那个主线)、和卫兵说话的面板、大地图上的锁因
	c_quests.accept(QuestDB.quest("ruins_sweep"), player.level)
	await _press("switch_language")
	await _step(200)   # 等"Language: ..." 的横幅淡没
	c_hud.hide_banner()
	await _press("toggle_quests")
	await _step(6)
	await _shot("59q_journal_tracker_zh")
	await _press("toggle_quests")
	var c_square: Place = c_town.place_at(Vector2i.ZERO)
	c_town.jump_to(c_square.cell)
	await _step(130)
	c_hud.hide_banner()
	var c_guard := _npc_of(c_square, "Guard")
	player.global_position = c_guard.global_position + Vector2(-60.0, 15.0)   # 广场能走的纵深只到 590 左右: 再往下是南门
	player.facing = 1
	await _step(6)
	await _press("pick_up")
	await _step(4)
	await _mouse_move(c_neutral)
	await _shot("59r_talk_zh")
	game.close_dialog()
	player.level = 10
	game._rescan_unlocks()
	game.open_world_map("strum")
	await _step(6)
	await _mouse_move(c_neutral)
	await _shot("59s_world_map_quest_lock_zh")
	await _press("toggle_world_map")
	player.level = c_level
	game._rescan_unlocks()
	await _press("switch_language")
	# 59t. 完成过去的任务之后头顶的一串飘字: 又升了两级, 后面两个主线都过了等级(手册里点一次都完成掉)。
	# 手册收起来拍: 它开在屏幕正中, 飘字在它后面看不清; 人物站在右边空地上, 这一串也不被左上角的说明面板挡着
	for i in 2:
		player.gain_exp(CharacterDB.exp_to_next(player.level) - player.exp)
	await _step(60 * 2)   # 等升级的飘字淡掉
	c_hud.hide_banner()
	player.global_position = c_guard.global_position + Vector2(60.0, 15.0)
	player.velocity = Vector2.ZERO
	await _press("toggle_quests")
	await _step(4)
	await _step(4)
	await _mouse_click(c_quest_ui.past_button().get_global_rect().get_center())
	await _press("toggle_quests")
	await _mouse_move(c_neutral)
	await _step(12)
	await _shot("59t_past_quests_floats")
	await _drop(main)
