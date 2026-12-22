extends "res://tests/capture_base.gd"
## 截图的一组: combo。只拍这一组: 命令后面加 -- --part=combo
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 72 ~ 72f. 连击数和暴击的伤害数字(任务 56)。只重拍这一组的时候在命令后面加 -- --part=combo
func _capture_combo() -> void:
	# 72 ~ 72c. 单房间, 面板都开着: 人物朝右对着史莱姆(站在最前面一格里、面板的下面, 伤害数字落得到看得见的地方)连按三下 J(普攻的三段),
	#      第三下打中之后右上角状态面板的底下贴着右边缘挂着 "3 hit"
	var main: Node2D = await _spawn_single()
	var game := _game(main)
	var player: Player = game.player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	var hud: CanvasLayer = main.get_node("HUD")
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(停在快捷栏上会画出悬停的框)
	var slime := _spawn_monster_at(main, "slime", Vector2(715.0, 528.0), 5000)
	player.global_position = Vector2(625.0, 528.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(20)
	for gap in [4, 18]:   # 同 17b / 17c: 第二下缓冲着接到第二段, 第三下接挑击
		Input.action_press("attack")
		await _step(1)
		Input.action_release("attack")
		await _step(gap)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _until(func() -> bool: return battle.combo.count >= 3, 90)   # 第三段的判定打中了
	await _step(10)   # 伤害数字升起来一点: 第三下的还浓, 第一下的已经淡上去了
	await _shot("72_combo_counter")

	# 72b. 中文: 单位是 击
	I18n.set_locale("zh_CN")
	await _step(3)
	await _shot("72b_combo_counter_zh")
	I18n.set_locale("en")
	await _step(2)

	# 72c. 三位数(探针: 直接把连击数记成 128), 看它往左长
	battle.combo.reset()
	battle.combo.add(128)
	await _step(4)
	await _shot("72c_combo_counter_128")
	battle.combo.reset()

	# 72d / 72e. 同一个机位(三块面板收起来, 好看见数字): 普通的一下是 20 号黄字; 暴击变红、放大(32 号), 上面一行 CRITICAL
	hud.set_panels_hidden(true)
	slime.queue_free()   # 被打倒的那只先收走, 这两张里只有食人魔
	await _step(20)
	# 食人魔个子高, 名字和血条在头顶上(离数字远): 数字落在它胸口; 挨打的白光退了一大半、数字还浓的时候拍
	var ogre := _spawn_monster_at(main, "ogre", Vector2(640.0, 528.0), 4000)
	for crit in [false, true]:
		ogre.global_position = Vector2(640.0, 528.0)
		ogre.hp = ogre.max_hp
		player.global_position = Vector2(560.0, 528.0)
		player.velocity = Vector2.ZERO
		player.facing = 1
		player.crit_rate = 100.0 if crit else 0.0
		await _step(10)
		Input.action_press("attack")
		await _step(1)
		Input.action_release("attack")
		await _step(16)   # 第 7 帧命中, 顿帧 4 帧; 再过几帧白光退了一大半、数字升起来还浓(八成)
		await _shot("72e_critical_red" if crit else "72d_hit_normal")
		await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
		await _step(60)
	await _drop(main)

	# 72f. 城镇里(探针: 城镇里没有战斗, 直接记一下): 挂在城镇小地图面板的底下
	main = await _spawn()
	battle = main.get_node("Battle")
	battle.debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(170)   # 等地名横幅淡掉
	battle.combo.add(3)
	await _step(4)
	await _shot("72f_combo_town")
	await _drop(main)
