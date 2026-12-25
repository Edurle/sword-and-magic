extends "res://tests/capture_base.gd"
## 截图的一组: triggers。只拍这一组: 命令后面加 -- --part=triggers
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 85 那一组用的表(探针, 只在内存里): 怪物表加三种——Berserker(五招各带一种触发条件: Berserk 狂暴——生命低于一半才出、给自己上增益;
## Counter Slash 反击——挨了打的一秒内才出; Sky Spear 对空——目标在空中才出; Ground Pound 追打——目标倒地才出; Void Burst 感应技能——对方放了技能的一秒内才出)、
## Shaman(两招增益段: Mending Chant 给同队回血——同队里有人缺血才出; Ward Drums 给同队上增益)和挨打的配角 Grunt。
## 真的配置里还没有带触发条件的招和增益段(只做机制), 拍完读回真的。返回给中文那一张用的翻译(探针的名字翻译表里没有, 临时挂上; 拍完摘掉)
func _trigger_tables() -> Translation:
	MonsterDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	var md: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	var bite := {"active_from": 0.1, "active_to": 0.2, "box": [5, 0, 126, 71], "damage": 4, "knockback": 200}
	var pound := {"from": 0.1, "to": 0.18, "box": [5, 0, 230, 240], "damage": 40, "knockback": 300}   # 横向够到 235 + 受击圆: 反击 / 追打离人物 250 以内都够得着
	md["monsters"].append_array([
		{"id": "v_berserker", "name": "Berserker", "hp": 900, "cost": 10, "move_speed": 170, "attack_range": 150, "attack": bite.duplicate(true),
			"picture": {"image": "res://assets/monsters/sylvana/marsh_croc.png", "scale": 0.4},   # 个子矮: 头顶的飘字和标签落在面板的下面
			"skills": [
				{"name": "Berserk", "duration": 0.6, "cooldown": 12, "trigger": {"hp_below": 50}, "hits": [{"kind": "buff", "from": 0.2,
					"buff": {"name": "Berserker's Fury", "time": 10.0, "stats": {"atk": 30.0, "attack_speed": 30.0, "move_speed": 30.0}, "armor": true}}]},
				{"name": "Counter Slash", "duration": 0.4, "cooldown": 6, "range": [0, 220], "trigger": {"on_hit": 1.0}, "hits": [pound.duplicate(true)]},
				{"name": "Sky Spear", "duration": 0.4, "cooldown": 6, "range": [0, 220], "trigger": {"foe_airborne": true},
					"hits": [{"from": 0.1, "to": 0.18, "box": [5, 0, 176, 460], "damage": 50, "launch": 900.0}]},
				{"name": "Ground Pound", "duration": 0.5, "cooldown": 6, "range": [0, 220], "trigger": {"foe_down": true}, "hits": [pound.duplicate(true)]},
				{"name": "Void Burst", "duration": 0.5, "cooldown": 6, "range": [0, 900], "trigger": {"foe_cast": 1.0},
					"hits": [{"kind": "field", "from": 0.15, "reach": 260, "time": 2.0, "interval": 0.5, "radius": [260, 104], "damage": 24, "knockback": 0, "hitstop": 0.0}]},
			]},
		{"id": "v_shaman", "name": "Shaman", "hp": 600, "cost": 10, "move_speed": 150, "attack_range": 150, "attack": bite.duplicate(true),
			"picture": {"image": "res://assets/monsters/sylvana/myconid.png", "scale": 0.5},
			"skills": [
				{"name": "Mending Chant", "duration": 0.6, "cooldown": 8, "trigger": {"ally_hp_below": 90},
					"hits": [{"kind": "buff", "from": 0.2, "target": "allies", "radius": [520, 240], "heal": 20}]},
				{"name": "Ward Drums", "duration": 0.6, "cooldown": 12, "hits": [{"kind": "buff", "from": 0.2, "target": "allies", "radius": [520, 240],
					"buff": {"name": "Ward Drums", "time": 12.0, "stats": {"atk": 20.0, "def": 30.0}, "armor": true}}]},
			]},
		{"id": "v_grunt", "name": "Grunt", "hp": 200, "cost": 5, "move_speed": 150, "attack_range": 150, "attack": bite.duplicate(true),
			"picture": {"image": "res://assets/monsters/sylvana/sporeling.png", "scale": 0.5}},
	])
	MonsterDB._reset()
	MonsterDB._parse(md)
	MonsterDB._loaded = true
	var zh := Translation.new()
	zh.locale = "zh_CN"
	for pair: Array in [["Berserker", "狂战士"], ["Shaman", "萨满"], ["Grunt", "小兵"], ["Berserk", "狂暴"], ["Berserker's Fury", "狂怒"], ["Counter Slash", "反击斩"],
			["Sky Spear", "穿云枪"], ["Ground Pound", "震地锤"], ["Void Burst", "虚空爆裂"], ["Mending Chant", "安抚之歌"], ["Ward Drums", "战鼓庇护"]]:
		zh.add_message(pair[0], pair[1])
	TranslationServer.add_translation(zh)
	return zh

## 85 那一组的一个场景: 单房间、剑士(10 级, 技能栏第 1 格放了火焰斩: 85f 里人物放技能, 怪物感应它)。play = 真正玩的时候的样子(没有说明面板; 右上角的状态面板照旧)
func _trigger_scene(play: bool) -> Node2D:
	Game.dev_mode = not play
	var main := await _spawn_single()
	var player := _game(main).player
	player.hp_regen = 0.0   # 挨了打看得出生命值少了一截
	player.level = 10
	player.skills.add_sp(50)
	player.set_base_class("warrioress")
	await _step(2)
	player.skills.learn("flame_slash", player.level)
	player.skills.set_slot(0, "flame_slash")
	player.crit_rate = 0.0
	main.get_node("Battle").debug_draw = false
	await _step(100)   # 加 SP 的飘字落掉
	return main

## 85 那一组的怪: 摆在 local、生命是 max_hp、AI 开着, 当它是这个房间刷出来的(手摆的不登记, 状态面板的怪物数就数不到它)
func _trigger_spawn(main: Node2D, id: String, local: Vector2, max_hp: int) -> Monster:
	var m := _spawn_monster_at(main, id, local, max_hp)
	m.ai_enabled = true
	var room: Room = _dungeon(main).room
	room.monsters.append(m)
	room.pack_of.append(-1)
	return m

## 85 ~ 85i. 怪物的技能的触发条件和增益技能(任务 73)。只重拍这一组的时候在命令后面加 -- --part=triggers。每张说的是什么见入口 tests/capture.gd 的文件头。
func _capture_triggers() -> void:
	var zh := _trigger_tables()
	var main: Node2D = await _trigger_scene(false)
	var player: Player = _game(main).player
	var hp0 := 0

	# 85. 狂暴(面板开着 = 开发时的样子): Berserker 的生命掉到 50% 以下, 自己出了 Berserk——头顶飘技能名(橙色)和增益的名字(绿色),
	#      头顶的信息里挂着增益的图标(攻击 / 攻速 / 移速 +30, 这段时间霸体); 人物站在右边
	await _cast_park(player, Vector2(940.0, 585.0))
	await _mouse_away()
	var berserker := _trigger_spawn(main, "v_berserker", Vector2(420.0, 580.0), 900)
	berserker.hp = 400   # 44%: 过了 hp_below 50 那道线
	await _until(func() -> bool: return berserker.has_buff("Berserker's Fury"), 90)
	await _step(3)
	berserker.set_physics_process(false)   # 姿势和动作停在这一刻
	await _shot("85_trigger_berserk")

	# 85b. 近看(放大 2 倍): 鼠标停在 Berserker 身上——头顶的信息里挂着增益的图标, 下面写名字和还剩几秒
	Input.warp_mouse(_to_window(berserker.global_position + Vector2(0.0, -50.0)))
	await _step(6)
	await _shot_zoom("85b_trigger_berserk_zoom", Rect2(150.0, 270.0, 540.0, 350.0), 2)
	await _mouse_away()
	await _drop(main)

	# 85c 起: 真正玩的时候的样子(没有说明面板; 状态面板开着)

	# 85c. 反击: 人物一刀砍在 Berserker 身上, 它当场回一记 Counter Slash(反击不等两次出手之间的间隔: 它的普攻还在间隔里);
	#      人物挨了这一下(头顶红色的伤害数字、挨打的白光), Berserker 头顶飘技能名, 右上角挂着 1 hit
	main = await _trigger_scene(true)
	player = _game(main).player
	await _cast_park(player, Vector2(240.0, 560.0))
	player.facing = 1
	berserker = _trigger_spawn(main, "v_berserker", Vector2(480.0, 560.0), 900)   # 同一行, 隔 240: 反击的那一招够得着人物, 头顶的名字不压着伤害数字
	berserker._cooldown = 9.0
	await _step(2)
	hp0 = player.hp
	await _press("attack")
	await _until(func() -> bool: return berserker.attack_def == berserker.skills[1] and berserker.attack_time >= 0.12, 90)
	await _until(func() -> bool: return player.hp < hp0, 30)
	await _step(4)
	await _shot("85c_trigger_counter")
	await _drop(main)

	# 85d. 对空: 人物跳起来还在半空, Berserker 出 Sky Spear(判定框 460 高, 够得着空中的人)把他再往上挑——头顶飘技能名, 人物头顶红色的伤害数字
	main = await _trigger_scene(true)
	player = _game(main).player
	await _cast_park(player, Vector2(330.0, 560.0))
	player.facing = 1
	berserker = _trigger_spawn(main, "v_berserker", Vector2(470.0, 560.0), 900)
	berserker._cooldown = 9.0
	await _step(2)
	hp0 = player.hp
	await _press("jump")
	await _until(func() -> bool: return berserker.attack_def == berserker.skills[2] and player.hp < hp0, 90)
	await _step(6)
	await _shot("85d_trigger_antiair")
	await _drop(main)

	# 85e. 追打: 人物躺在地上, Berserker 接一记 Ground Pound——倒地的照样挨打, 伤害数字落在躺着的人物身上
	main = await _trigger_scene(true)
	player = _game(main).player
	await _cast_park(player, Vector2(330.0, 560.0))
	berserker = _trigger_spawn(main, "v_berserker", Vector2(470.0, 560.0), 900)
	berserker._cooldown = 9.0
	player._pending_down = 3.0
	player._enter_down(true)
	hp0 = player.hp
	await _until(func() -> bool: return berserker.attack_def == berserker.skills[3] and player.hp < hp0, 90)
	await _step(6)
	await _shot("85e_trigger_pound")
	await _drop(main)

	# 85f. 感应技能(无色那种): 人物放了火焰斩, 隔着 260 像素的 Berserker 当场出 Void Burst——人物脚边开出一块持续区域(两秒里每半秒砍一下),
	#      人物头顶红色的伤害数字; Berserker 头顶飘技能名
	main = await _trigger_scene(true)
	player = _game(main).player
	await _cast_park(player, Vector2(600.0, 560.0))
	player.facing = 1
	berserker = _trigger_spawn(main, "v_berserker", Vector2(340.0, 575.0), 900)
	berserker._cooldown = 9.0
	await _step(2)
	hp0 = player.hp
	await _press("skill_1")
	await _until(func() -> bool: return berserker.attack_def == berserker.skills[4] and player.hp < hp0, 120)
	await _step(4)
	await _shot("85f_trigger_cube_sense")
	await _drop(main)

	# 85g. 回血: 两只 Grunt 缺着血(一只剩 40%、一只剩 60%), Shaman 出 Mending Chant(触发条件: 同队里有人缺血)——范围里的同队各回 20% 的最大生命:
	#      头顶飘 +N HP; 鼠标停在左边那只身上, 头顶的信息里生命条回到六成
	main = await _trigger_scene(true)
	player = _game(main).player
	await _cast_park(player, Vector2(1100.0, 600.0))
	var shaman := _trigger_spawn(main, "v_shaman", Vector2(400.0, 585.0), 600)
	var grunts: Array[Monster] = [_trigger_spawn(main, "v_grunt", Vector2(170.0, 450.0), 200), _trigger_spawn(main, "v_grunt", Vector2(590.0, 410.0), 300)]   # 左边那只 200 血, 右边那只 300 血
	grunts[0].hp = 80
	grunts[1].hp = 180
	_underling_hold(grunts)   # 站在原地不出手(84 那一组的同一个帮手)
	await _until(func() -> bool: return grunts[1].hp == 240, 90)
	await _step(5)
	shaman.set_physics_process(false)   # 姿势和动作停在这一刻
	Input.warp_mouse(_to_window(grunts[0].global_position + Vector2(0.0, -40.0)))
	await _step(6)
	await _shot("85g_trigger_mending")
	await _drop(main)

	# 85h. 上增益: 三只都满血, Shaman 出 Ward Drums——它和范围里的两只 Grunt 头顶都飘增益的名字(绿色), 各自头顶的信息里挂着增益的图标
	#      (攻击 +20、防御 +30, 这段时间霸体; 身上挂着增益的怪, 头顶的信息不用挨打、不用鼠标停着也显示)
	main = await _trigger_scene(true)
	player = _game(main).player
	await _cast_park(player, Vector2(1100.0, 600.0))
	shaman = _trigger_spawn(main, "v_shaman", Vector2(400.0, 585.0), 600)
	grunts = [_trigger_spawn(main, "v_grunt", Vector2(170.0, 450.0), 200), _trigger_spawn(main, "v_grunt", Vector2(590.0, 410.0), 300)]
	_underling_hold(grunts)
	await _until(func() -> bool: return grunts[1].has_buff("Ward Drums"), 90)
	await _step(8)
	shaman.set_physics_process(false)
	await _mouse_away()
	await _shot("85h_trigger_ward")

	# 85i. 中文的近看(放大 2 倍; 飘字落掉之后): 鼠标停在左边那只 Grunt 身上——头顶挂着增益的图标, 下面写 战鼓庇护 和还剩几秒
	await _step(60)
	I18n.set_locale("zh_CN")
	Input.warp_mouse(_to_window(grunts[0].global_position + Vector2(0.0, -50.0)))
	await _step(6)
	await _shot_zoom("85i_trigger_tag_zoom_zh", Rect2(0.0, 170.0, 300.0, 340.0), 2)
	await _mouse_away()
	await _drop(main)
	I18n.set_locale("en")
	TranslationServer.remove_translation(zh)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	Game.dev_mode = true
	await _step(2)
