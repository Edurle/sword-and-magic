extends "res://tests/capture_base.gd"
## 截图的一组: sigils。只拍这一组: 命令后面加 -- --part=sigils
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 魔法纹章那一组用的场景(67 ~ 67i): 女巫师 Ada 在单房间的地牢里, 学了自己的五个占位技能和升龙斩(技能栏依次是 火 / 冰 / 光 / 暗 / 强力法术 / 升龙斩),
## 站在 680, 跟前(1000)一只不会还手的史莱姆
func _witch_scene() -> Node2D:
	Game.new_name = "Ada"
	Game.new_class = "sorceress"
	var main := await _spawn_single()
	var player := _game(main).player
	main.get_node("Battle").debug_draw = false
	player.skills.add_sp(200)
	var ids := ["ember_bolt", "frost_bolt", "spark_bolt", "shadow_bolt", "sigil_burst", "rising_slash"]
	for id in ids:
		_learn(player, id, 1)
	for i in ids.size():
		player.skills.set_slot(i, ids[i])
	player.mp = float(player.max_mp)
	var slime := _spawn_monster_at(main, "slime", Vector2(1000.0, 500.0), 5000)
	slime.set_physics_process(false)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	player.global_position = Vector2(680.0, 500.0)
	player.facing = 1
	return main

## 67 ~ 67j. 魔法纹章(女巫师)。只重拍这一组的时候在命令后面加 -- --part=sigils。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_sigils() -> void:
	var main := await _witch_scene()
	var player := _game(main).player
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	_pin_random(6700)   # 冰霜弹(冰)打中史莱姆要掷霜冻 / 冰冻, 见 _pin_random

	# 67. 带着两枚纹章(火 / 光)放冰霜弹: 飞行物在飞, 物品栏上方那一排多了一枚冰的(三个图标: 属性的颜色、名字的第一个字、还剩几秒);
	#     底部只有生命值 / 法力值两条(她没有特殊能力条), 技能栏是她自己的五个占位技能 + 升龙斩
	player.gain_sigil(0)
	player.gain_sigil(2)
	await _step(30)
	Input.action_press("skill_2")
	await _step(1)
	Input.action_release("skill_2")
	await _step(14)
	await _shot("67_sigils_frost_bolt")

	# 67b. 三枚纹章时火弹的提示框: MP 10 (+2)(加价是红字), 多一行 Sigil  Fire
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)
	await _step(50)   # 冰霜弹飞完、冷却过了
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("67b_fire_bolt_tooltip")

	# 67c. 只有一枚时强力法术的提示框: Sigils  Needs 2 sigils · 1 held(红字), 技能栏那一格暗着
	await _mouse_move(Vector2(640.0, 640.0))
	player._sigils.clear()
	player.gain_sigil(0)
	player.mp = float(player.max_mp)
	await _step(2)
	await _mouse_move(skills_ui.bar_slot(4).get_global_rect().get_center())
	await _step(2)
	await _shot("67c_sigil_burst_tooltip_short")

	# 67d. 纹章不够按了强力法术: 放不出来, 头顶红字 Needs 2 sigils
	await _mouse_move(Vector2(640.0, 640.0))
	await _step(2)
	await _press("skill_5")
	await _step(4)
	await _shot("67d_sigil_burst_refused")

	# 67e. 强力法术放出来: 身上的三枚(火 / 冰 / 光)全消耗, 头顶飘 Sigil burst · Fire · Ice · Light, 开着它的持续区域(以人物为中心的椭圆), 那一排空了
	player._sigils.clear()
	player.gain_sigil(0)
	player.gain_sigil(1)
	player.gain_sigil(2)
	player.mp = float(player.max_mp)
	await _step(30)   # 红字淡掉
	Input.action_press("skill_5")
	await _step(1)
	Input.action_release("skill_5")
	await _step(20)
	await _shot("67e_sigil_burst")

	# 67f. 技能窗口滚到第 6 行: 女巫师自己的五个技能(别的人物看得到的那一棵树只有 5 行)和强力法术的提示框(All sigils · 2 held, 绿字)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)
	await _step(70)   # 持续区域没了
	Input.warp_mouse(_to_window(Vector2(1000.0, 150.0)))
	await _press("toggle_skills")
	await _step(4)
	skills_ui.reveal("sigil_burst")
	await _step(2)
	player._sigils.clear()
	player.gain_sigil(0)
	player.gain_sigil(3)
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("sigil_burst").get_global_rect().get_center())
	await _step(2)
	await _shot("67f_skill_tree_row_six")
	await _drop(main)

	# 67g / 67j. 选人界面的创建角色: 四张职业卡片, 选中的是女巫师, 下面是它的说明(中文的后一张)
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
	await _step(4)
	await _shot("67g_create_class_sorceress")
	I18n.set_locale("zh_CN")
	select.refresh()
	await _step(4)
	await _shot("67j_create_class_sorceress_zh")
	select.queue_free()
	await get_tree().process_frame
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	SaveDB.slot = "1"
	I18n.set_locale("en")

	# 67h / 67i. 中文的: 带着两枚纹章(火 / 冰)时火弹的提示框(MP 10 (+2)、纹章 火)和那一排的图标; 两枚火纹章放强力法术(头顶"纹章爆发 · 火 x2")
	I18n.set_locale("zh_CN")
	main = await _witch_scene()
	player = _game(main).player
	skills_ui = main.get_node("SkillUI")
	player.gain_sigil(0)
	player.gain_sigil(1)
	await _step(60)   # 开场得的 SP 飘字淡掉
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("67h_fire_bolt_tooltip_zh")
	await _mouse_move(Vector2(640.0, 640.0))
	player._sigils.clear()
	player.gain_sigil(0)
	player.gain_sigil(0)
	await _step(2)
	Input.action_press("skill_5")
	await _step(1)
	Input.action_release("skill_5")
	await _step(20)
	await _shot("67i_sigil_burst_zh")
	await _drop(main)
	I18n.set_locale("en")
	Game.new_class = ""
	Game.new_name = ""
