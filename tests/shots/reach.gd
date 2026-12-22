extends "res://tests/capture_base.gd"
## 截图的一组: reach。只拍这一组: 命令后面加 -- --part=reach
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 87 那一组的一个场景: 单房间、人物站在 REACH_P。play = 真正玩的时候的样子(没有说明面板; 右上角的状态面板照旧); debug = 开着调试绘制
## (受击圆是白圈、陷阱的范围是橙红色的框)
const REACH_P := Vector2(520.0, 480.0)

## 87 那一组的表(任务 75; 只在内存里, 拍完读回真的): 怪物表加一种不写 attack_range 的探针 Prowler(孢子小妖的画面; 按最长的一招算, 它的 attack_range 是 160 + 32 = 192)、
## 职业表加一档基础职业 Bulwark(受击圆 64; 真的职业表 10 档一档都没写)。返回给中文那几张用的翻译(拍完摘掉)
func _reach_tables() -> Translation:
	MonsterDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	JobDB.ensure_loaded()
	var md: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	md["monsters"].append({"id": "v_prowler", "name": "Prowler", "hp": 300, "cost": 10, "move_speed": 240,
		"attack": {"active_from": 0.15, "active_to": 0.25, "box": [0, 0, 160, 80], "damage": 4, "knockback": 0},
		"picture": {"image": "res://assets/monsters/sylvana/sporeling.png", "scale": 0.5}})
	MonsterDB._reset()
	MonsterDB._parse(md)
	MonsterDB._loaded = true
	var jd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JobDB.PATH))
	jd["classes"].append({"id": "v_bulwark", "name": "Bulwark", "hurt_radius": 64})
	JobDB._reset()
	JobDB._loaded = true
	JobDB._parse(jd)
	var zh := Translation.new()
	zh.locale = "zh_CN"
	for pair in [["Bulwark", "壁垒"], ["Prowler", "游猎者"]]:
		zh.add_message(pair[0], pair[1])
	TranslationServer.add_translation(zh)
	return zh

func _reach_scene(play: bool, debug: bool) -> Node2D:
	Game.dev_mode = not play
	var main := await _spawn_single()
	var player := _game(main).player
	await _cast_park(player, REACH_P)
	player.hp_regen = 0.0
	main.get_node("Battle").debug_draw = debug
	_pin_random(7500)   # 定住随机数: 这几张两遍拍得一样
	await _step(2)
	return main

## 87 那一组的尖刺陷阱(陷阱表里带画面的那一种): 摆在人物右边, 伤人的范围的左沿离人物的脚底 off 像素(圆 32: off < 32 就压着边)
func _reach_trap(main: Node2D, off: float) -> Trap:
	return _put_trap(main, "spike_trap", REACH_P + Vector2(off + TrapDB.trap("spike_trap").size.x * 0.5, 0.0))

## 等陷阱弹着、人物挨了那一下、伤害数字冒出来(弹着的第一帧结算, 再走两帧数字最浓)
func _reach_fired(trap: Trap) -> bool:
	var fired := await _until(func() -> bool: return trap.state == Trap.State.FIRE, 260)
	await _step(3)
	return fired

## 87 ~ 87i. 纵轴判定的收尾(任务 75)。只重拍这一组的时候在命令后面加 -- --part=reach。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_reach() -> void:
	var zh := _reach_tables()
	# 鼠标挪到屏幕最底下(同 86 那一组): 鼠标停在怪的包围盒里它的名字会冒出来, 看运气
	Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
	await _step(4)
	var edge := Rect2(REACH_P.x - 200.0, REACH_P.y - 150.0, 460.0, 300.0)

	# 87. 陷阱碰到受击圆就算(说明面板开着 = 开发时的样子, 调试绘制开着): 人物站在尖刺陷阱的边上, 脚底在范围的左沿外 26 像素——
	#      受击圆 32 压着边(白圈和橙红色的框交叉), 陷阱弹着的时候照样挨了一下(任务 75 之前要脚底落在范围里才算)
	var main: Node2D = await _reach_scene(false, true)
	var player: Player = _game(main).player
	var trap := _reach_trap(main, 26.0)
	if not await _reach_fired(trap):
		print("87: 没等到陷阱弹着 ", trap.state)
	await _shot("87_trap_circle")
	# 87b. 近看(放大 2 倍): 白圈(受击圆, 圆心 = 脚底)压进橙红色的框 6 像素
	await _shot_zoom("87b_trap_circle_zoom", edge, 2)
	await _drop(main)

	# 87c. 真正玩的时候的样子(没有说明面板、不开调试绘制): 人物站在铁板边上没踩进去, 尖刺弹着的时候挨了一下
	main = await _reach_scene(true, false)
	player = _game(main).player
	trap = _reach_trap(main, 26.0)
	if not await _reach_fired(trap):
		print("87c: 没等到陷阱弹着 ", trap.state)
	await _shot("87c_trap_circle_play")
	# 87d. 中文的近看(调试绘制里写着陷阱的名字)
	I18n.set_locale("zh_CN")
	main.get_node("Battle").debug_draw = true
	await _step(6)
	await _shot_zoom("87d_trap_circle_zoom_zh", edge, 2)
	I18n.set_locale("en")
	await _drop(main)

	# 87e / 87f. 职业的受击圆(调试绘制开着, 近看放大 2 倍): 同一个地方, 剑士(职业链上没写 hurt_radius: 人物表的 32)/ 探针职业 Bulwark(职业表写了 64: 圆大了一倍)
	main = await _reach_scene(false, true)
	player = _game(main).player
	await _shot_zoom("87e_job_circle_default", edge, 2)
	player.set_base_class("v_bulwark")
	await _step(2)
	await _shot_zoom("87f_job_circle_bulwark", edge, 2)

	# 87g. 圆大了, 怪隔着纵深也打得到(调试绘制开着, 近看): Prowler(不写 attack_range, 按最长的一招算)站在人物右下——横向 150、隔着人物的行 90;
	#      它的普攻纵深只有 +-32, 对着 32 的圆要凑到 64 以内才够得着; 对着 Bulwark 的 64 够到 96——当场出手, 纵深一步没挪。
	#      橙色的轮廓是它这一招在地上的范围, 碰到人物的大白圈; 伤害数字落在人物身上
	var prowler := _ai_spawn(main, "v_prowler", REACH_P + Vector2(150.0, 90.0))
	prowler._cooldown = 0.0
	var struck := await _until(func() -> bool: return prowler.state == Entity.State.ATTACK and prowler.attack_time >= 0.18, 30)
	if not struck:
		print("87g: 没等到它出手 ", prowler.global_position, " ", prowler.state, " ", prowler.attack_range)
	await _step(3)
	await _shot_zoom("87g_job_circle_hit", Rect2(REACH_P.x - 160.0, REACH_P.y - 150.0, 520.0, 360.0), 2)
	await _drop(main)

	# 87h. 真正玩的时候的样子(没有说明面板、不开调试绘制): 同样的一下
	main = await _reach_scene(true, false)
	player = _game(main).player
	player.set_base_class("v_bulwark")
	prowler = _ai_spawn(main, "v_prowler", REACH_P + Vector2(150.0, 90.0))
	prowler._cooldown = 0.0
	struck = await _until(func() -> bool: return prowler.state == Entity.State.ATTACK and prowler.attack_time >= 0.18, 30)
	if not struck:
		print("87h: 没等到它出手 ", prowler.global_position, " ", prowler.state)
	await _step(3)
	await _shot("87h_job_circle_hit_play")
	# 87i. 中文的它
	I18n.set_locale("zh_CN")
	await _step(6)
	await _shot("87i_job_circle_hit_play_zh")
	I18n.set_locale("en")
	await _drop(main)

	TranslationServer.remove_translation(zh)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	JobDB._reset()
	JobDB.ensure_loaded()
	Game.dev_mode = true
	await _step(2)
