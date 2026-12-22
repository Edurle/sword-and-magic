extends "res://tests/capture_base.gd"
## 截图的一组: jobs。只拍这一组: 命令后面加 -- --part=jobs
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 60 ~ 60o. 职业和特性。只重拍这一组的时候在命令后面加 -- --part=jobs(调新加的镜头不用等前面的都拍完)。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_jobs() -> void:
	# 60 ~ 60e. 选人界面: 一排四个角色栏——前三个有角色(名字 / 职业 / 等级 / 经验 / 通关), 最后一个空着; 选中的是第一个(GAME START 金字金边)。
	# 60b / 60c. 选中的是空的那一栏、按了 Enter: 创建角色——起名(输入框里打着名字)/ 选基础职业(两张职业卡片, 下面是选中的那个的说明);
	# 60d / 60e. 中文的选人界面(名字不翻、职业翻)和创建角色的选职业那一步
	var ada := _capture_save()
	ada["player"]["name"] = "Ada"
	ada["player"]["class"] = "blade_saint"
	var kite := _capture_save()
	kite["player"]["name"] = "Kite"
	kite["player"]["level"] = 3
	kite["player"]["exp"] = 40
	kite["cleared"] = {}
	var robin := _capture_save()
	robin["player"]["name"] = "Robin"
	robin["player"]["class"] = "archer"
	robin["player"]["level"] = 20
	robin["player"]["exp"] = 1234
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	SaveDB.slot = "1"
	SaveDB.write(ada)
	SaveDB.slot = "2"
	SaveDB.write(kite)
	SaveDB.slot = "3"
	SaveDB.write(robin)
	SaveDB.slot = "1"
	var select: TitleScreen = load("res://scenes/title.tscn").instantiate()
	select.launches = false   # 只拍画面, 不真的进游戏
	get_tree().root.add_child(select)
	Input.warp_mouse(_to_window(Vector2(30.0, 700.0)))   # 鼠标别停在按钮上
	await _step(4)
	await _shot("60_title_slots")
	for i in JobDB.slots() - 1:
		await _press("move_right")
	await _press("ui_accept")
	await _step(4)
	select.name_edit().text = "Aran"
	select.name_edit().caret_column = 4
	await _step(4)
	await _shot("60b_create_name")
	await _press("ui_accept")
	await _step(2)
	await _press("move_right")
	await _step(4)
	await _shot("60c_create_class")
	await _press("ui_cancel")
	await _press("ui_cancel")
	I18n.set_locale("zh_CN")
	select.refresh()
	for i in JobDB.slots() - 1:
		await _press("move_left")
	await _step(4)
	await _shot("60d_title_slots_zh")
	for i in JobDB.slots() - 1:
		await _press("move_right")
	await _press("ui_accept")
	await _step(2)
	await _press("ui_accept")
	await _press("move_left")
	await _step(4)
	await _shot("60e_create_class_zh")
	await _press("ui_cancel")
	await _press("ui_cancel")
	select.queue_free()
	await get_tree().process_frame
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	SaveDB.slot = "1"
	I18n.set_locale("en")

	# 60f. 人物窗口: 标题是人物的名字(创建角色的时候起的, 不过翻译), 第一行是职业
	Game.new_name = "Ada"
	var main: Node2D = await _spawn(true)
	var game := _game(main)
	var player := game.player
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	var hud: CanvasLayer = main.get_node("HUD")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var quest_ui: QuestUI = main.get_node("QuestUI")
	var traits_ui: CanvasLayer = main.get_node("TraitUI")
	var quests := player.quests
	var neutral := Vector2(1000.0, 150.0)   # 鼠标停的地方: 哪个窗口都不在
	player.level = 20
	await _step(150)   # 等地名横幅淡掉
	await _press("toggle_character")
	await _step(6)
	await _shot("60f_character_class_row")
	await _press("toggle_character")
	# 60j. 任务手册的可接那一页: 转职任务的奖励里多一段"转职为 <职业名>"; 标题旁多了 Traits
	await _press("toggle_quests")
	await _step(4)
	await _mouse_click(quest_ui.tab_button(1).get_global_rect().get_center())
	await _step(2)
	for i in quest_ui.row_count():
		if quest_ui.row(i).title_text() == "Path of the Blade":
			await _mouse_click(quest_ui.row(i).get_global_rect().get_center())
	await _mouse_move(neutral)
	await _step(4)
	await _shot("60j_quest_advance_reward")
	# 60h. 特性窗口(任务手册标题旁的 Traits 开它; 这里把手册收起来, 不然两个窗口叠在一起): 标题旁是 QP / TP 各剩多少;
	# 一列特性——能学的金字金点数、到顶了的 MAX, 第二行是效果
	await _mouse_click(quest_ui.traits_button().get_global_rect().get_center())
	await _press("toggle_quests")
	await _step(4)
	player.gain_qp(3)
	await _step(2)
	for id in ["might", "might", "iron_skin", "iron_skin", "iron_skin", "keen_eye", "keen_eye"]:
		for i in traits_ui.row_count():
			if traits_ui.row_id(i) == id:
				await _mouse_click(traits_ui.row_button(i).get_global_rect().get_center())
				await _step(2)
	await _mouse_move(neutral)
	await _step(4)
	await _shot("60h_traits_window")
	# 60i. 重置的确认框(第一次免费)
	await _mouse_click(traits_ui.reset_button().get_global_rect().get_center())
	await _step(4)
	await _shot("60i_traits_reset_confirm")
	await _mouse_click(traits_ui.confirm_cancel().get_global_rect().get_center())
	await _step(2)
	traits_ui.toggle_window()
	await _step(4)

	# 60k. 交了转职任务: 头顶的飘字——任务完成、得了什么(经验 / QP)、"转职为 ..."一句一行
	quests.accept(QuestDB.quest("path_of_the_blade"), player.level)
	quests.note("clear:forest_trail", 1, player)
	await _step(100)   # 等"接了任务" / 成就的飘字淡掉: 拍的那一帧只有交任务的几句
	hud.hide_banner()
	quests.complete("path_of_the_blade", player)
	await _step(10)
	await _shot("60k_advanced_floats")
	await _step(100)
	# 60l. 觉醒: 屏幕中央的横幅(和成就换档的横幅一起排着队, 等它轮到再拍)
	quests.accept(QuestDB.quest("awakening_blade"), player.level, player.class_id)
	quests.note("kill_rank:boss", 2, player)
	await _step(100)
	hud.hide_banner()
	quests.complete("awakening_blade", player)
	var want := I18n.f("AWAKENED   ·   %s", [I18n.t(JobDB.def("blade_god").display_name)])
	await _until(func() -> bool: return hud._banner.text == want, 600)
	await _step(12)
	await _shot("60l_awakened_banner")
	await _step(200)
	hud.hide_banner()

	# 60g. 技能树(觉醒之后): 多出来的 Saint Edge 和天生具备的 God Blade(1 级); Charge Strike 的指令锁着——格子左上角一把小锁,
	# 鼠标停在它上面: 提示框里多一行"锁着"(树滚到最下面, 露着第 2 ~ 5 行)
	player.skills.add_sp(400)
	_learn(player, "rising_slash", 3)
	_learn(player, "triple_slash", 3)
	_learn(player, "charge_strike", 1)
	player.skills.toggle_lock("charge_strike")
	await _step(80)   # 等 "SP +400" 的飘字淡掉
	await _press("toggle_skills")
	await _step(4)
	skills_ui.reveal("god_blade")
	await _step(4)
	var strike: SkillSlot = skills_ui.tree_slot("charge_strike")
	await _mouse_move(strike.get_global_rect().get_center())
	await _step(4)
	await _shot("60g_skill_tree_awakened_lock")
	await _mouse_move(OUTSIDE)
	await _press("toggle_skills")
	# 60m. 升级(10 级起每级得一点 TP): 升级那一句的上面多一行 TP +1
	await _step(20)
	player.gain_exp(CharacterDB.exp_to_next(player.level))
	await _step(12)
	await _shot("60m_tp_level_up")
	await _step(100)

	# 60n / 60o. 中文的特性窗口(任务手册开着, 标题旁的按钮)和技能提示框里的"锁着"那一行
	await _press("switch_language")
	await _step(200)   # 等 "Language: ..." 的横幅淡没
	await _press("toggle_quests")
	await _step(4)
	await _mouse_click(quest_ui.traits_button().get_global_rect().get_center())
	await _press("toggle_quests")
	await _step(4)
	await _mouse_move(neutral)
	await _shot("60n_traits_window_zh")
	traits_ui.toggle_window()
	await _press("toggle_skills")
	await _step(4)
	skills_ui.reveal("god_blade")
	await _step(4)
	strike = skills_ui.tree_slot("charge_strike")
	await _mouse_move(strike.get_global_rect().get_center())
	await _step(4)
	await _shot("60o_skill_lock_zh")
	await _press("switch_language")
	await _step(2)
	await _drop(main)
