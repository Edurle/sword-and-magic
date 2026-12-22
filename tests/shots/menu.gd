extends "res://tests/capture_base.gd"
## 截图的一组: menu。整套才拍(没有 --part)
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 55 ~ 55h. 系统菜单(Esc)和选项窗口: 菜单、两页、改键(等着按键 / 冲突交换)、地牢里返回角色选择的确认框、指令放技能回的 MP、改了键之后的键帽。
## 中文的三张(55i ~ 55k)在 _capture_zh 里
func _capture_menu() -> void:
	# 55. 城镇的广场里按 Esc: 系统菜单(压暗, 人物锁着)
	var main := await _spawn()
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 鼠标别停在小地图上
	await _step(130)   # 等地名横幅淡掉
	var sys: SystemUI = main.get_node("SystemUI")
	await _press("ui_cancel")
	await _step(2)
	await _mouse_move(MENU_IDLE)   # 别停在按钮上
	await _shot("55_system_menu")
	# 55b. 选项的 Game 页: 语言(当前的金字)、两个开关和它们下面的说明
	await _mouse_click(sys.menu_button(0).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(MENU_IDLE)
	await _shot("55b_options_game")
	# 55c. Keys 页: 每个动作两格键位, 空格位是 —
	await _mouse_click(sys.tab_button(1).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(MENU_IDLE)
	await _shot("55c_options_keys")
	# 55d. 点了攻击的第一格: 等着按键(那一格写 ..., 状态行写着按哪个键取消)
	await _mouse_click(sys.key_button("attack", 0).get_global_rect().get_center())
	await _mouse_move(MENU_IDLE)
	await _shot("55d_key_capture")
	# 55e. 按 I: 攻击和物品栏的键交换(物品栏那一格换成 J), 状态行写着和谁交换了
	await _key_tap(KEY_I)
	await _step(2)
	await _shot("55e_key_swapped")
	# 55h. 关掉菜单: 说明面板里的键帽跟着换(攻击 I、物品栏 J); 拍完恢复默认, 后面的截图还是默认的键
	await _press("ui_cancel")
	await _press("ui_cancel")
	await _step(4)
	await _shot("55h_rebound_help")
	Settings.reset_keys()
	await _drop(main)
	# 55f. 地牢里返回角色选择: 先确认(多一句"现在这一趟不要了")
	main = await _spawn()
	battle = main.get_node("Battle")
	await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	battle.debug_draw = false
	sys = main.get_node("SystemUI")
	await _step(130)   # 等地名横幅淡掉
	await _press("ui_cancel")
	await _step(2)
	await _mouse_click(sys.menu_button(1).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(MENU_IDLE)
	await _shot("55f_leave_dungeon")
	await _drop(main)
	# 55g. 用指令放技能(点一下 ↑ 再按 J = 升龙斩): 头上飘 +2 MP(3 级的升龙斩要 10 MP, 回 20%)
	main = await _spawn_single()
	var player: Player = _game(main).player
	main.get_node("Battle").debug_draw = false
	player.level = 12
	player.skills.sp_total += 50   # 不走 add_sp: 那样头上会飘一行 SP +50, 压住要拍的 +2 MP
	_learn(player, "rising_slash", 3)
	_spawn_monster_at(main, "slime", Vector2(720, 464), 500)
	player.global_position = Vector2(620, 464)
	player.facing = 1
	player.mp = float(player.max_mp) - 12.0
	await _step(6)
	Input.action_press("move_up")
	await _step(1)
	Input.action_release("move_up")
	await _step(1)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(10)
	await _shot("55g_command_refund")
	await _step(80)
	await _drop(main)
