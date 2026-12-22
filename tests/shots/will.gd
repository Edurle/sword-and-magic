extends "res://tests/capture_base.gd"
## 截图的一组: will。只拍这一组: 命令后面加 -- --part=will
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 人物朝右砍一下连击的第一段, 等它砍在 slime 身上(砍之前把 slime 挪到人物跟前); 返回那一下掉了多少 HP(0 = 没砍中)
func _cut(main: Node2D, player: Player, slime: Monster, lane: float) -> int:
	slime.global_position = Vector2(player.global_position.x + 55.0, lane)
	slime._update_bounds()
	await _step(2)
	var hp0 := slime.hp
	Input.action_press("attack")
	var landed := await _until(func() -> bool: return slime.hp < hp0, 40)
	Input.action_release("attack")
	return hp0 - slime.hp if landed else 0

## 68 ~ 68k. 战意 / 渴战 / 虚弱(女战士)。只重拍这一组的时候在命令后面加 -- --part=will。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_will() -> void:
	# 68. 战意 70: 底部第三条是战意(玫瑰红); 人物一刀砍在史莱姆身上(普通的伤害), 砍中涨了 10
	Game.new_name = "Ada"
	Game.new_class = "warrioress"
	var main := await _spawn_single()
	var player := _game(main).player
	main.get_node("Battle").debug_draw = false
	player.skills.add_sp(60)
	_learn(player, "rising_slash", 1)
	player.skills.set_slot(0, "rising_slash")
	player.crit_rate = -1000.0
	var lane := 500.0
	# 史莱姆的帧停了(不会还手、不会游走): 先站在远处, 砍它之前挪到人物跟前; 它的帧停了包围盒不会自己跟着挪, 每挪一次手动更新一次
	var slime := _spawn_monster_at(main, "slime", Vector2(1150.0, lane), 5000)
	slime.set_physics_process(false)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	player.global_position = Vector2(680.0, lane)
	player.facing = 1
	await _step(30)
	player.gain_special(60.0)
	await _step(20)
	await _cut(main, player, slime, lane)
	await _step(20)   # 让伤害数字升到史莱姆头顶的名字上面
	await _shot("68_will_rising")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _step(40)

	# 68b. 把条打满的那一刀: 当场渴战——头顶飘 Bloodthirst, 那条换成深红、左边写 Bloodthirst 右边写还剩几秒, 姿势一行写着 (bloodthirsty)
	player.gain_special(20.0)   # 70 + 20 = 90: 再砍一下就满
	await _cut(main, player, slime, lane)
	await _step(12)
	await _shot("68b_bloodthirst")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _step(40)

	# 68c. 渴战中再砍一下: ×1.5 的伤害数字, 人物头顶 +N HP(吸血), 技能栏亮着(渴战里技能照常放)
	player.hp = 40
	await _cut(main, player, slime, lane)
	await _step(12)
	await _shot("68c_bloodthirst_lifesteal")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _step(50)   # 吸血的那句和伤害数字淡掉

	# 68d. 渴战中的人物窗口: 攻速 / 移速两行多出渴战的加成(绿字)
	Input.warp_mouse(_to_window(Vector2(1000.0, 150.0)))
	await _press("toggle_character")
	await _step(6)
	await _shot("68d_bloodthirst_character_window")
	await _press("toggle_character")
	await _step(4)

	# 68e. 渴战时间走完: 进虚弱——头顶飘 Weakened, 那条换成灰蓝、从满往空退, 左边写 Weakened 右边写还剩几秒, 姿势一行写着 (weakened)
	await _until(func() -> bool: return not player.is_bloodthirsty(), 600)
	await _step(14)
	await _shot("68e_weakened")

	# 68f. 虚弱中砍一下: ×0.5 的伤害数字, 那条退了一截
	await _cut(main, player, slime, lane)
	await _step(20)
	await _shot("68f_weakened_cut")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 120)

	# 68g. 虚弱时间走完: 头顶飘 Recovered, 那条换回战意的样子(0 / 100)
	await _until(func() -> bool: return not player.is_weakened(), 400)
	await _step(6)
	await _shot("68g_recovered")
	await _drop(main)

	# 68h / 68i. 选人界面的创建角色: 五张职业卡片(卡片变窄了, 一排还是那么宽), 选中的是女战士, 下面是它的说明(中文的后一张)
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
	await _press("move_right")
	await _press("move_right")
	await _step(4)
	await _shot("68h_create_class_warrioress")
	I18n.set_locale("zh_CN")
	select.refresh()
	await _step(4)
	await _shot("68i_create_class_warrioress_zh")
	select.queue_free()
	await get_tree().process_frame
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	SaveDB.slot = "1"
	I18n.set_locale("en")

	# 68j / 68k. 中文的渴战、虚弱(同 68b / 68e)
	Game.new_class = "warrioress"
	I18n.set_locale("zh_CN")
	main = await _spawn_single()
	player = _game(main).player
	main.get_node("Battle").debug_draw = false
	_learn(player, "rising_slash", 1)
	player.skills.set_slot(0, "rising_slash")
	player.global_position = Vector2(680.0, lane)
	player.facing = 1
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(30)
	player.gain_special(1000.0)
	await _step(14)
	await _shot("68j_bloodthirst_zh")
	await _until(func() -> bool: return not player.is_bloodthirsty(), 600)
	await _step(14)
	await _shot("68k_weakened_zh")
	I18n.set_locale("en")
	await _drop(main)
	Game.new_class = ""
	Game.new_name = ""
