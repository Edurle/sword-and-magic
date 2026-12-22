extends "res://tests/capture_base.gd"
## 截图的一组: panel。只拍这一组: 命令后面加 -- --part=panel
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 75 ~ 75h. 右上角状态面板的开关(任务 60): 地牢里那块面板(分格 / 命中统计 / 命中规则 / 小地图)按 F3 收起来 / 放回来(设置里的 status_panel,
## 记进设置文件), 连击数跟着挪; 选项窗口 Game 页的第三个开关和 Keys 页的那一行。只重拍这一组的时候在命令后面加 -- --part=panel
func _capture_panel() -> void:
	# 75. 默认开着(开发时的样子): 说明面板的快捷栏那一行写着 F3 status panel; 人物朝右对史莱姆连按三下 J(同 72), 连击数挂在状态面板的底下
	var main: Node2D = await _spawn_single()
	var game := _game(main)
	var player: Player = game.player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(停在快捷栏上会画出悬停的框)
	_spawn_monster_at(main, "slime", Vector2(715.0, 528.0), 5000)
	player.global_position = Vector2(625.0, 528.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(20)
	for gap in [4, 18]:   # 同 72: 第二下缓冲着接到第二段, 第三下接挑击
		Input.action_press("attack")
		await _step(1)
		Input.action_release("attack")
		await _step(gap)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _until(func() -> bool: return battle.combo.count >= 3, 90)   # 第三段的判定打中了
	await _step(10)
	await _shot("75_status_panel_on")

	# 75b. 按 F3: 面板整块收起来, 连击数挪到右上角(两块角上的面板都没显示时从 16 起)
	await _press("toggle_status_panel")
	await _step(4)
	await _shot("75b_status_panel_off")

	# 75c / 75d. 真正玩的时候的样子(没有说明面板): 面板开着 / 关着。等伤害数字飘完、连击数归零
	battle.combo.reset()
	await _step(80)
	Game.dev_mode = false
	await _press("toggle_status_panel")   # 开回来
	await _step(4)
	await _shot("75c_status_panel_on_play")
	await _press("toggle_status_panel")
	await _step(4)
	await _shot("75d_status_panel_off_play")
	Game.dev_mode = true
	await _step(2)

	# 75e. 选项窗口的 Game 页: 第三个开关 Status panel 是 OFF(另两个 ON), 下面一行说明写着热键
	var sys: SystemUI = main.get_node("SystemUI")
	await _press("ui_cancel")
	await _step(2)
	await _mouse_click(sys.menu_button(0).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(MENU_IDLE)
	await _shot("75e_options_status_panel_off")
	# 75f. Keys 页: 最后一行是 Language | Status panel(F3, 第二格空着)
	await _mouse_click(sys.tab_button(1).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(MENU_IDLE)
	await _shot("75f_options_keys_status_panel")
	await _press("ui_cancel")
	await _press("ui_cancel")
	await _step(4)

	# 75g. 中文: 面板关着, 说明面板的快捷栏那一行写的是 F3 状态面板
	I18n.set_locale("zh_CN")
	await _step(4)
	await _shot("75g_status_panel_off_zh")
	# 75h. 中文的选项窗口: Game 页(上一次停在 Keys 页, 先点回 Game), 开关是"关"
	await _press("ui_cancel")
	await _step(2)
	await _mouse_click(sys.menu_button(0).get_global_rect().get_center())
	await _step(2)
	await _mouse_click(sys.tab_button(0).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(MENU_IDLE)
	await _shot("75h_options_status_panel_zh")
	I18n.set_locale("en")
	Settings.set_option("status_panel", true)   # 开关回到默认(整套拍到这里也就完了)
	await _drop(main)
