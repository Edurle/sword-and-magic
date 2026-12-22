extends "res://tests/capture_base.gd"
## 截图的一组: recovery。只拍这一组: 命令后面加 -- --part=recovery
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 82 那一组的一个场景: 单房间、剑士(Lv.10), Triple Slash 学到 5 级(震地波的前置), 震地波 / 战吼放在技能栏的前两格。
## clear = 收起三块面板和说明面板(真正玩的样子)
func _recovery_scene(clear: bool) -> Node2D:
	Game.dev_mode = not clear
	var main := await _spawn_single()
	var player := _game(main).player
	player.level = 10
	player.skills.add_sp(600)
	# 震地波的前置链: 升龙斩 3 级 -> Triple Slash 5 级 -> 震地波
	var learned := true
	for id in ["rising_slash", "rising_slash", "rising_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "shockwave", "war_cry"]:
		learned = learned and player.skills.learn(id, player.level)
	if not learned:
		push_error("82 那一组: 震地波 / 战吼没学成(前置 / SP / 等级不对), 下面放不出技能")
	player.skills.set_slot(0, "shockwave")
	player.skills.set_slot(1, "war_cry")
	player.crit_rate = 0.0
	main.get_node("Battle").debug_draw = false
	if clear:
		main.get_node("HUD").set_panels_hidden(true)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(120)   # 升级 / 加 SP 的飘字落掉
	return main

## 人物摆回 (420, 464) 朝右, 停下, 技能都就绪
func _recovery_park(player: Player) -> void:
	for action in ["move_left", "move_right", "move_up", "move_down", "attack", "jump"]:
		Input.action_release(action)
	player.global_position = Vector2(420.0, 464.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	player.skills._cooldowns.clear()
	player.mp = float(player.max_mp)
	await _step(4)

## 82 ~ 82g. 后摇取消(任务 68)。只重拍这一组的时候在命令后面加 -- --part=recovery。每张说的是什么见入口 tests/capture.gd 的文件头。
## 后摇取消没有自己的画面(动作过了取消点之后按方向就走、双击就跑), 拍的是那一时刻人物的姿势——同一机位按了方向的 / 没按的各一张作对照
func _capture_recovery() -> void:
	# 82 / 82b. 普攻第一段打在史莱姆身上: 这一下先打中(顿帧 4 帧, 取消点跟着往后挪), 判定完了——按住 → 的人已经在走;
	#      没按方向的同一时刻还在收招。两张各用一个新场景(连击数 / 打中了几下都从头算, 面板上都是 1)
	var main: Node2D
	var player: Player
	for held in [true, false]:
		if not held:
			await _drop(main)
		main = await _recovery_scene(false)
		player = _game(main).player
		var slime := _spawn_monster_at(main, "slime", Vector2(560.0, 464.0), 5000)
		await _recovery_park(player)
		await _step(20)
		Input.action_press("attack")
		await _step(1)
		Input.action_release("attack")
		await _step(1)
		if held:
			Input.action_press("move_right")   # 攻击开始之后才按的
		await _step(19)
		await _shot("82_recovery_walk" if held else "82b_recovery_stay")
		if held:
			Input.action_release("move_right")
		slime.queue_free()
		await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
		await _step(60)   # 伤害数字 / 连击数落掉
		main.get_node("Battle").combo.reset()

	# 82c. 震地波(动作 0.55 秒, 判定 0.2 ~ 0.32 秒): 判定放完了, 按住方向就走——身前的挥砍特效还没散
	await _recovery_park(player)
	await _press("skill_1")
	Input.action_press("move_right")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)   # 0.32 秒一过就走了(动作还有 0.2 秒没收)
	await _step(1)
	await _shot("82c_skill_walk")
	Input.action_release("move_right")
	await _step(30)

	# 82d. 技能的后摇里双击: 取消的那一刻直接起跑(姿势是冲刺, 状态面板写着 dashing)
	await _recovery_park(player)
	await _press("skill_1")
	await _step(13)
	Input.action_press("move_right")
	await _step(1)
	Input.action_release("move_right")
	await _step(1)
	Input.action_press("move_right")   # 第二下, 按住
	await _until(func() -> bool: return player.is_dashing(), 60)
	await _step(3)
	await _shot("82d_skill_dash")
	Input.action_release("move_right")
	await _step(30)
	await _drop(main)

	# 82e. 同一个镜头收起面板(真正玩的时候的样子)
	main = await _recovery_scene(true)
	player = _game(main).player
	await _recovery_park(player)
	await _press("skill_1")
	await _step(13)
	Input.action_press("move_right")
	await _step(1)
	Input.action_release("move_right")
	await _step(1)
	Input.action_press("move_right")
	await _until(func() -> bool: return player.is_dashing(), 60)
	await _step(3)
	await _shot("82e_skill_dash_clean")
	Input.action_release("move_right")
	await _step(30)
	await _drop(main)

	# 82f. 空中攻击(收起面板: 跳到高处人会上面板后面): 上升的后半段砍一下, 判定(0.22 秒)完了按着 ← 就接着在空中挪——
	#      姿势回到跳跃、人离地 250 像素左右(影子在脚底下很远), 往左偏了(空中不能起跑)。站在最前面一排: 最高点的时候头还在画面里
	main = await _recovery_scene(true)
	player = _game(main).player
	await _recovery_park(player)
	player.global_position = Vector2(640.0, 584.0)
	await _step(2)
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(12)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	Input.action_press("move_left")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)
	await _step(2)
	await _shot("82f_air_attack_steered")
	Input.action_release("move_left")
	await _until(func() -> bool: return not player.is_airborne(), 120)
	await _step(10)
	await _drop(main)
	main = await _recovery_scene(false)
	player = _game(main).player

	# 82g. 增益技能(战吼, 动作 0.4 秒)的后摇不能取消: 按着方向也还在施放的动作里(身上已经有战吼的图标)
	await _recovery_park(player)
	await _press("skill_2")
	Input.action_press("move_right")
	await _step(20)
	await _shot("82g_buff_stays")
	Input.action_release("move_right")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)
	await _step(4)
	await _drop(main)
	Game.dev_mode = true
