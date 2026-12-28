extends "res://tests/capture_base.gd"
## 截图的一组: cast。只拍这一组: 命令后面加 -- --part=cast
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 83 那一组用的表(探针, 只在内存里): 技能表加四个带读条的技能(空着的四格: 第 7 行和第 6 行的右两格), 怪物表给食人魔首领 / 食人魔 / 史莱姆 / 食人花各加一招带读条的。
## 真的配置里还没有带读条的技能 / 招(只做机制), 拍完读回真的。返回给中文那几张用的翻译(探针的名字翻译表里没有, 临时挂上; 拍完摘掉)
func _cast_tables() -> Translation:
	HuntDB.ensure_loaded()   # 收招表必须在下面替换真实技能之前校验。
	SkillDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	MonsterDB.ensure_loaded()
	var sd: Dictionary = preload("res://tests/skill_fixture.gd").with_probe_space()
	sd["skills"].append_array([
		{"id": "v_chant", "name": "Focused Strike", "type": "attack", "desc": "A cut that takes a moment to line up: the bar at the top of the screen has to fill before it lands.",
			"icon": "res://assets/icons/skills/execution.png", "pos": [3, 7], "mp": 10, "cooldown": 6, "speed": "cast", "cast_time": 1.0,
			"cast": {"anim": "attack", "duration": 0.5}, "fx": {"color": "#9fd0ff", "size": 1.2},
			"hits": [{"from": 0.21, "to": 0.3, "box": [11, 0, 285, 340], "damage": 60, "knockback": 329}]},
		{"id": "v_hymn", "name": "Battle Hymn", "type": "buff", "desc": "A slow verse: restores Health and raises Physical Attack for a while.",
			"icon": "res://assets/icons/skills/second_wind.png", "pos": [4, 7], "mp": 15, "cooldown": 10, "cast_time": 1.0, "time": 10, "heal": 20, "stats": {"atk": 10}},
		{"id": "v_plate_chant", "name": "Iron Chant", "type": "attack", "desc": "An armoured cut with a cast time: hits do not break its bar.",
			"icon": "res://assets/icons/skills/iron_body.png", "pos": [4, 6], "mp": 10, "cooldown": 6, "cast_time": 1.0, "armor": true,
			"cast": {"anim": "attack", "duration": 0.5}, "hits": [{"from": 0.21, "to": 0.3, "box": [11, 0, 285, 340], "damage": 60, "knockback": 329}]},
		{"id": "v_soft_hymn", "name": "Open Chant", "type": "buff", "desc": "An armoured verse whose cast can be broken all the same.",
			"icon": "res://assets/icons/skills/focus.png", "pos": [3, 6], "mp": 15, "cooldown": 10, "cast_time": 1.0, "armor": true, "cast_armor": false, "cancel_from": 0,
			"time": 10, "stats": {"atk": 10}},
	])
	SkillDB._reset()
	SkillDB._parse(sd)
	SkillDB._loaded = true
	var md: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	for m: Dictionary in md["monsters"]:
		match str(m["id"]):
			"ogre_boss":
				m["skills"] = [{"name": "Ground Breaker", "duration": 0.8, "cast_time": 2.5, "cooldown": 10,
					"hits": [{"from": 0.3, "to": 0.5, "box": [33, 0, 315, 516], "damage": 30, "knockback": 1042, "launch": 1262, "down": 1.0, "hitstop": 0.08, "stun": 0.35}]}]
			"ogre":
				m["skills"] = [{"name": "Heavy Swing", "duration": 0.7, "cast_time": 2.0, "cooldown": 8,
					"hits": [{"from": 0.26, "to": 0.42, "box": [27, 0, 252, 411], "damage": 18, "knockback": 933, "launch": 1042, "hitstop": 0.08, "stun": 0.35}]}]
			"slime":
				m["skills"] = [{"name": "Slow Bounce", "duration": 0.5, "cast_time": 2.0, "cooldown": 6,
					"hits": [{"from": 0.15, "to": 0.3, "box": [5, 0, 126, 71], "damage": 6, "knockback": 439, "hitstop": 0.05, "stun": 0.25, "lunge": 247}]}]
			"bloom_maw":
				m["skills"].append({"name": "Pollen Burst", "duration": 0.6, "cast_time": 1.5, "cooldown": 7,
					"hits": [{"from": 0.22, "to": 0.34, "box": [25, 0, 250, 280], "damage": 16, "knockback": 500, "hitstop": 0.06, "stun": 0.3}]})
	MonsterDB._reset()
	MonsterDB._parse(md)
	MonsterDB._loaded = true
	var zh := Translation.new()
	zh.locale = "zh_CN"
	for pair: Array in [["Ground Breaker", "裂地一击"], ["Focused Strike", "凝神一击"], ["Iron Chant", "铁咏"], ["Open Chant", "敞开的咏唱"], ["Battle Hymn", "战歌"],
			["A cut that takes a moment to line up: the bar at the top of the screen has to fill before it lands.", "蓄一下力再砍: 屏幕顶上那条读条走完了才落下来。"]]:
		zh.add_message(pair[0], pair[1])
	TranslationServer.add_translation(zh)
	return zh

## 83 那一组的一个场景: 单房间、剑士(Lv.10), 四个带读条的技能放在技能栏的前四格(Focused Strike / Battle Hymn / Iron Chant / Open Chant)。
## play = 真正玩的时候的样子(没有说明面板; 右上角的状态面板照旧)
func _cast_scene(play: bool) -> Node2D:
	Game.dev_mode = not play
	var main := await _spawn_single()
	var player := _game(main).player
	player.level = 10
	player.skills.add_sp(200)
	for i in 4:
		var id: String = ["v_chant", "v_hymn", "v_plate_chant", "v_soft_hymn"][i]
		player.skills.learn(id, player.level)
		player.skills.set_slot(i, id)
	player.crit_rate = 0.0
	main.get_node("Battle").debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(100)   # 加 SP 的飘字落掉
	return main

## 83 ~ 83o. 读条 / 施法条(任务 70)。只重拍这一组的时候在命令后面加 -- --part=cast。每张说的是什么见入口 tests/capture.gd 的文件头。
func _capture_cast() -> void:
	var zh := _cast_tables()
	var main: Node2D = await _cast_scene(false)
	var player: Player = _game(main).player
	var battle: BattleSpace = main.get_node("Battle")

	# 83. 人物在读条(Focused Strike, 读 1 秒; 面板开着 = 开发时的样子): 施法条挂在说明面板的下面——PLAYER  is casting  Focused Strike, 蓝色的条走了一半;
	#      人定格在出招的第一帧, 状态面板的姿势一行写着 (casting), 技能栏那一格盖着冷却
	await _cast_park(player, Vector2(620.0, 480.0))
	await _press("skill_1")
	await _until(func() -> bool: return player.cast_progress() >= 0.5, 90)
	await _shot("83_cast_player")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)

	# 83b / 83c. 食人魔首领(Boss)在读条: 同一条位置上换成它的——名字是橙色的, 条走了一小半, 外面一圈霸体的金(它常驻霸体, 这条打不断); 怪物定格在出招的第一帧。
	#      83c 是条的近看
	var boss := _spawn_monster_at(main, "ogre_boss", Vector2(900.0, 576.0), 5000)
	boss.rank = Monster.Rank.BOSS
	boss.facing = -1
	boss.start_attack(boss.skills[0])
	await _until(func() -> bool: return boss.cast_progress() >= 0.45, 200)
	await _shot("83b_cast_boss")
	await _shot_zoom("83c_cast_bar_zoom", Rect2(110.0, 350.0, 460.0, 92.0), 2)
	await _drop(main)

	# 83d 起: 真正玩的时候的样子(没有说明面板; 状态面板开着, 条摆在屏幕左沿和状态面板之间那一带的正中)
	main = await _cast_scene(true)
	player = _game(main).player
	battle = main.get_node("Battle")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")

	# 83d. 精英(食人魔)在读条: 绿色的条、没有金边(它不霸体, 读条打得断); 右边一只普通史莱姆也在读条——普通怪的读条只有姿势, 不挂条
	var elite := _spawn_monster_at(main, "ogre", Vector2(540.0, 560.0), 5000)
	elite.rank = Monster.Rank.ELITE
	elite.facing = -1
	elite.start_attack(elite.skills[0])
	var slime := _spawn_monster_at(main, "slime", Vector2(940.0, 576.0), 5000)
	slime.facing = -1
	slime.start_attack(slime.skills[0])
	await _cast_park(player, Vector2(260.0, 560.0))
	await _until(func() -> bool: return elite.cast_progress() >= 0.5, 200)
	await _shot("83d_cast_elite_and_normal")

	# 83e. 读条被打断: 人物一刀砍在读条的精英身上——同一条位置上换成红字 Cast interrupted, 条停在断的那一刻(灰的); 精英挨了打
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _until(func() -> bool: return battle.combo.count >= 1, 90)
	await _step(6)
	await _shot("83e_cast_interrupted")
	battle.combo.reset()
	elite.queue_free()
	slime.queue_free()
	await _step(80)   # 伤害数字 / 连击数落掉

	# 83f. 人物的读条被打断: 身旁的食人魔(不出招, 直接给它一下)砍在读条的人物身上——条换成 PLAYER  Cast interrupted;
	#      技能没放出来, 法力值和冷却照扣(技能栏那一格还盖着)
	var foe := _spawn_monster_at(main, "ogre", Vector2(480.0, 560.0), 5000)
	foe.facing = -1
	await _cast_park(player, Vector2(240.0, 560.0))
	await _press("skill_1")
	await _step(40)
	player.take_hit(foe, Hitbox.new(foe, AttackDef.make({"damage": 12, "hitstop": 0.0, "stun": 0.4, "knockback": 400.0})))
	await _step(8)
	await _shot("83f_cast_player_broken")
	await _until(func() -> bool: return player.state == Entity.State.IDLE, 90)

	# 83g. 人物读 Iron Chant(技能自己霸体)的条: 条的外面描着一圈霸体的金——这条打不断
	await _cast_park(player, Vector2(240.0, 560.0))
	await _press("skill_3")
	await _until(func() -> bool: return player.cast_progress() >= 0.5, 90)
	await _shot("83g_cast_player_armoured")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	foe.queue_free()   # 这一刀落在它身上了
	battle.combo.reset()
	await _step(80)

	# 83h / 83i. 一张图的怪(食人花, 这里当 Boss)读条: 姿势是程序动出来的——往后仰着蓄力(左边一只站着的作对照); 83i 是近看(放大 2 倍)
	player.global_position = Vector2(120.0, 560.0)
	var maw := _spawn_monster_at(main, "bloom_maw", Vector2(560.0, 590.0), 5000)
	maw.rank = Monster.Rank.BOSS
	maw.facing = -1
	maw.start_attack(maw.skills[1])   # 表里那一招的后面加的
	var still := _spawn_monster_at(main, "bloom_maw", Vector2(330.0, 410.0), 5000)
	still.facing = -1
	await _until(func() -> bool: return maw.cast_progress() >= 0.6, 200)
	await _shot("83h_cast_picture_pose")
	await _shot_zoom("83i_cast_picture_zoom", Rect2(400.0, 270.0, 270.0, 330.0), 2)
	maw.queue_free()
	still.queue_free()

	# 83j / 83k. 技能提示框的施放时间一行: 1.0 s; 施放速度翻倍是 0.5 s, 括号里是技能表的 1.0 s, 绿字
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("83j_tooltip_cast_time")
	player.cast_speed = 2.0
	# 提示框只在鼠标挪到格子上 / 技能书变了的时候重写: 挪开再停回来
	await _mouse_move(Vector2(640.0, 640.0))
	await _step(2)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("83k_tooltip_cast_time_fast")
	player.cast_speed = 1.0
	await _mouse_move(Vector2(640.0, 640.0))
	await _press("toggle_skills")
	await _step(4)

	# 83l. Boss 在读条: 条在屏幕左沿和状态面板之间那一带的正中, 顶在上沿
	player.reset(Vector2(240.0, 480.0))
	boss = _spawn_monster_at(main, "ogre_boss", Vector2(660.0, 584.0), 5000)
	boss.rank = Monster.Rank.BOSS
	boss.facing = -1
	boss.start_attack(boss.skills[0])
	await _until(func() -> bool: return boss.cast_progress() >= 0.45, 200)
	await _shot("83l_cast_boss_play")
	# 83m. 状态面板也关了(F3): 屏幕正中, 顶在上沿(和 DNF 一样)。Boss 挪到右边去, 它头顶的血条别压着这一条
	boss.global_position = Vector2(1060.0, 584.0)
	await _press("toggle_status_panel")
	await _step(4)
	await _shot("83m_cast_boss_centre")
	await _press("toggle_status_panel")   # 开回来
	boss.global_position = Vector2(660.0, 584.0)
	await _step(4)
	# 83n. 中文: 食人魔首领 正在施放 裂地一击
	I18n.set_locale("zh_CN")
	await _step(4)
	await _shot("83n_cast_boss_zh")
	# 83o. 中文的技能提示框(施放时间 1.0 秒)
	await _mouse_move(Vector2(640.0, 640.0))
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("83o_tooltip_cast_zh")
	await _mouse_move(Vector2(640.0, 640.0))
	await _press("toggle_skills")
	await _step(4)
	await _drop(main)
	I18n.set_locale("en")
	TranslationServer.remove_translation(zh)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	Game.dev_mode = true
	await _step(2)
