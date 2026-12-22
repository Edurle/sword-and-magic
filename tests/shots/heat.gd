extends "res://tests/capture_base.gd"
## 截图的一组: heat。只拍这一组: 命令后面加 -- --part=heat
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 66 ~ 66i. 温度 / 过热(蒸汽师)。只重拍这一组的时候在命令后面加 -- --part=heat。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_heat() -> void:
	# 66. 加成区(90 度): 底部第三条是温度(橙色), 条上两道细线是 50 / 80 的档位分界; 人物一刀砍在史莱姆身上, 伤害数字是 ×1.5 的
	Game.new_name = "Ada"
	Game.new_class = "steamwright"
	var main := await _spawn_single()
	var player := _game(main).player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	player.max_hp = 5000
	player.hp = 5000
	player.skills.add_sp(200)
	_learn(player, "steam_bolt", 1)
	_learn(player, "steam_vent", 1)
	_learn(player, "war_cry", 1)
	player.skills.set_slot(0, "steam_bolt")
	player.skills.set_slot(1, "steam_vent")
	player.skills.set_slot(2, "war_cry")
	player.mp = float(player.max_mp)
	var lane := 500.0
	# 史莱姆的帧停了(不会还手、不会游走): 先站在远处, 砍它之前挪到人物跟前; 它的帧停了包围盒不会自己跟着挪, 每挪一次手动更新一次
	var slime := _spawn_monster_at(main, "slime", Vector2(1150.0, lane), 5000)
	slime.set_physics_process(false)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	player.global_position = Vector2(680.0, lane)
	player.facing = 1
	player.gain_special(90.0)
	await _step(30)
	slime.global_position = Vector2(735.0, lane)
	slime._update_bounds()
	await _step(2)
	var hp0 := slime.hp
	Input.action_press("attack")
	await _until(func() -> bool: return slime.hp < hp0, 30)
	Input.action_release("attack")
	await _step(20)   # 让伤害数字升到史莱姆头顶的名字上面
	await _shot("66_heat_bonus_band")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)
	await _step(40)

	# 66b. 放完这一下温度到了 100: 过热——头顶飘 Overheated, 那条填满、换成过热的红橙色, 左边写 Overheated、右边写还剩几秒,
	#      技能栏三格都暗了, 状态面板的姿势一行写着 (overheated); 蒸汽弹还在飞
	player.special = 80.0
	slime.global_position = Vector2(1000.0, lane)
	slime._update_bounds()
	await _step(2)
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(14)
	await _shot("66b_overheated")

	# 66c. 过热中的普通攻击: 砍在史莱姆身上是 ×2 的伤害
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)
	await _step(30)   # 蒸汽弹飞完
	slime.global_position = Vector2(735.0, lane)
	slime._update_bounds()
	await _step(2)
	player.facing = 1
	hp0 = slime.hp
	Input.action_press("attack")
	await _until(func() -> bool: return slime.hp < hp0, 30)
	Input.action_release("attack")
	await _step(20)
	await _shot("66c_overheated_basic_attack")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)

	# 66d. 过热中按技能键: 放不出来, 头顶红字 Overheated
	await _press("skill_2")
	await _step(4)
	await _shot("66d_overheated_skill_refused")

	# 66e. 过热时间走完: 头顶飘 Cooled down, 那条换回温度的样子(0 / 100), 技能栏亮了
	await _until(func() -> bool: return not player.is_overheated(), 400)
	await _step(6)
	await _shot("66e_cooled_down")
	await _drop(main)

	# 66f / 66g. 选人界面的创建角色: 三张职业卡片, 选中的是蒸汽师, 下面是它的说明(中文的后一张)
	Game.new_class = ""
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	SaveDB.slot = "1"
	var select: TitleScreen = load("res://scenes/title.tscn").instantiate()
	select.launches = false   # 只拍画面, 不真的进游戏
	get_tree().root.add_child(select)
	Input.warp_mouse(_to_window(Vector2(30.0, 700.0)))   # 鼠标别停在按钮上
	await _step(4)
	await _press("ui_accept")
	await _step(4)
	select.name_edit().text = "Aran"
	select.name_edit().caret_column = 4
	await _press("ui_accept")
	await _step(2)
	await _press("move_right")
	await _press("move_right")
	await _step(4)
	await _shot("66f_create_class_steamwright")
	I18n.set_locale("zh_CN")
	select.refresh()
	await _step(4)
	await _shot("66g_create_class_steamwright_zh")
	select.queue_free()
	await get_tree().process_frame
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	SaveDB.slot = "1"
	I18n.set_locale("en")

	# 66h. 技能窗口: 蒸汽师自己的占位技能(蒸汽弹; 它和两条转职路线的技能画在同一个格子里, 蒸汽师只看得到自己的)和它的提示框
	Game.new_name = "Ada"
	Game.new_class = "steamwright"
	main = await _spawn()
	player = _game(main).player
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	_learn(player, "steam_bolt", 1)
	_learn(player, "steam_vent", 1)
	player.skills.set_slot(0, "steam_bolt")
	player.skills.set_slot(1, "steam_vent")
	Input.warp_mouse(_to_window(Vector2(1000.0, 150.0)))   # 鼠标别停在技能栏上
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_skills")
	await _step(4)
	skills_ui.reveal("steam_bolt")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("steam_bolt").get_global_rect().get_center())
	await _step(2)
	await _shot("66h_steam_bolt_tooltip")
	await _drop(main)

	# 66i. 中文的过热(同 66b): 头顶"过热", 那条左边写过热、右边写还剩几秒, 姿势一行"(过热)"
	Game.new_class = "steamwright"
	I18n.set_locale("zh_CN")
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	_learn(player, "steam_bolt", 1)
	_learn(player, "steam_vent", 1)
	_learn(player, "war_cry", 1)
	player.skills.set_slot(0, "steam_bolt")
	player.skills.set_slot(1, "steam_vent")
	player.skills.set_slot(2, "war_cry")
	player.mp = float(player.max_mp)
	player.global_position = Vector2(640.0, lane)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(4)
	player.gain_special(100.0)
	await _step(14)
	await _shot("66i_overheated_zh")
	I18n.set_locale("en")
	await _drop(main)
	Game.new_class = ""
	Game.new_name = ""
