extends "res://tests/capture_base.gd"
## 截图的一组: crit_final。只拍这一组: 命令后面加 -- --part=critfinal
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 90 那一组的表(任务 78; 只在内存里, 拍完读回真的): 技能表里的 Second Wind(只回血)换成攻击技能 V Crit(判定段写了 back 按级 20 / +5、aerial 10、dot_crit, 带着灼烧), 占它的格子;
## 怪物表加一种探针 Ambusher(史莱姆的画面; 普攻的判定段写了 back 100——打中背对着自己的目标伤害翻倍); 道具表加一件 Warding Charm(暴击抗性 12, 辅助栏)。
## 返回给中文那几张用的翻译(拍完摘掉)
func _crit_final_tables() -> Translation:
	SkillDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	MonsterDB.ensure_loaded()
	ItemDB.ensure_loaded()
	var sd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var list: Array = []
	for s: Dictionary in sd["skills"]:
		if str(s["id"]) == "second_wind":
			list.append({"id": "v_crit", "name": "V Crit", "type": "attack", "icon": "res://assets/icons/skills/second_wind.png", "desc": "A probe: back attack and aerial bonuses, and its burn can crit.",
				"max_rank": 5, "req_level": 1, "req_sp": 1, "requires": [], "pos": [4, 1], "mp": 5, "cooldown": 3.0, "cast": {"anim": "attack", "duration": 0.5},
				"hits": [{"from": 0.1, "to": 0.2, "box": [5, 0, 241, 137], "damage": [100, 10], "knockback": 0, "hitstop": 0, "stun": 0,
					"back": [20, 5], "aerial": 10, "dot_crit": true, "ailment": {"kind": "burn", "chance": 100, "time": 3, "damage": 40}}]})
			continue
		list.append(s)
	sd["skills"] = list
	SkillDB._reset()
	SkillDB._parse(sd)
	SkillDB._loaded = true
	var md: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	md["monsters"].append({"id": "v_ambusher", "name": "Ambusher", "scene": "res://scenes/slime.tscn", "hp": 300, "cost": 10,
		"attack": {"active_from": 0.1, "active_to": 0.2, "box": [0, 0, 300, 200], "damage": 20, "knockback": 0, "hitstop": 0, "stun": 0, "back": 100}})
	MonsterDB._reset()
	MonsterDB._parse(md)
	MonsterDB._loaded = true
	var items: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ItemDB.PATH))
	items["items"].append({"id": "v_warding_charm", "name": "Warding Charm", "type": "equipment", "slot": "support", "level": 1, "rarity": "rare",
		"icon": "res://assets/icons/scout_badge.png", "monster_drop": false, "stats": {"crit_resist": 12}, "desc": "Critical hits land on you less often.", "price": 600})
	ItemDB._reset()
	ItemDB._parse(items)
	ItemDB._loaded = true
	var zh := Translation.new()
	zh.locale = "zh_CN"
	for pair in [["V Crit", "秘法重击"], ["Warding Charm", "守护符"]]:
		zh.add_message(pair[0], pair[1])
	TranslationServer.add_translation(zh)
	return zh

func _crit_final_scene(learn: bool, play: bool, bare: bool) -> Node2D:
	Game.dev_mode = not play
	var main := await _spawn_single()
	var player := _game(main).player
	await _cast_park(player, CRIT_P)
	player.max_hp = 5000
	player.hp = 5000
	player.hp_regen = 0.0
	if learn:
		player.level = 10
		player.skills.add_sp(200)
		for i in 2:
			var id: String = ["v_crit", "rising_slash"][i]
			player.skills.learn(id, player.level)
			player.skills.set_slot(i, id)
		player.mp = float(player.max_mp)
		Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
		await _step(100)   # 加 SP 的飘字落掉
	main.get_node("Battle").debug_draw = false
	if bare:
		main.get_node("HUD").set_panels_hidden(true)
	_pin_random(7812)   # 定住随机数: 这几张几遍拍得一样
	await _step(2)
	return main

## 90 ~ 90f. 暴击的收尾(任务 78): 判定段的背击 / 浮空的加成、会暴击的持续伤害(提示框里的三样)、暴击抗性这个属性(装备提示框里的一行)、背击真的打出来。
## 只重拍这一组的时候在命令后面加 -- --part=critfinal。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_crit_final() -> void:
	var zh := _crit_final_tables()
	# 鼠标挪到屏幕最底下(同 86 ~ 89 那几组): 鼠标停在怪的包围盒里它的名字会冒出来, 看运气
	Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
	await _step(4)

	# 90. 技能窗口里 V Crit 的提示框: Back attack  +20%  (+25%) / Aerial  +10%  (+10%) 两行, 灼烧那一行的末尾 can crit
	var main := await _crit_final_scene(true, false, false)
	var player := _game(main).player
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("90_crit_skill_tooltip")
	await _drop(main)
	# 90b. 中文的它
	I18n.set_locale("zh_CN")
	main = await _crit_final_scene(true, false, false)
	skills_ui = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("90b_crit_skill_tooltip_zh")
	I18n.set_locale("en")
	await _drop(main)

	# 90c / 90d. 戴着 Warding Charm(暴击抗性 12)的提示框: Critical Resistance  +12%; 中文的它(人物窗口没有加这一行, 数在这儿看)
	main = await _crit_final_scene(true, false, false)
	player = _game(main).player
	_wear(player, "v_warding_charm")
	await _press("toggle_inventory")
	await _step(4)
	var items: CanvasLayer = main.get_node("ItemUI")
	await _mouse_move(items.slot_view(Inventory.Ref.equip("support")).get_global_rect().get_center())
	await _step(2)
	await _shot("90c_crit_resist_charm_tooltip")
	await _drop(main)
	I18n.set_locale("zh_CN")
	main = await _crit_final_scene(true, false, false)
	player = _game(main).player
	_wear(player, "v_warding_charm")
	await _press("toggle_inventory")
	await _step(4)
	items = main.get_node("ItemUI")
	await _mouse_move(items.slot_view(Inventory.Ref.equip("support")).get_global_rect().get_center())
	await _step(2)
	await _shot("90d_crit_resist_charm_tooltip_zh")
	I18n.set_locale("en")
	await _drop(main)

	# 90e / 90f. 背击(真正玩的时候的样子, 近看放大 2 倍): Ambusher 从左边咬一口——90e 人物面对着它: 普通的 -18;
	#      90f 人物背对着它(和它朝向相同): 普攻的判定段写了 back 100, 这一口翻倍 -36
	var near := Rect2(CRIT_P.x - 200.0, CRIT_P.y - 400.0, 420.0, 440.0)
	var struck := [false]   # 这一场里"咬中人物了": 信号把它置起来
	var on_hit := func(_a: Entity, t: Entity, _h: Hitbox, _n: int) -> void: struck[0] = struck[0] or (t is Player)
	for pair: Array in [["90e_back_attack_front", -1], ["90f_back_attack_behind", 1]]:
		main = await _crit_final_scene(false, true, true)
		player = _game(main).player
		player.facing = pair[1]
		struck[0] = false
		main.get_node("Battle").hit_landed.connect(on_hit)
		var foe := _spawn_monster_at(main, "v_ambusher", CRIT_P + Vector2(-160.0, 0.0), 500)
		foe.facing = 1
		foe.start_attack(foe.attack)
		if not await _until(func() -> bool: return struck[0], 90):
			print("%s: 没等到 Ambusher 咬中" % pair[0])
		await _step(13)   # 挨打的白光刚好退干净(0.2 秒), 伤害数字还浓: 数字压在人物的胸口, 退了光才看得清是 18 还是 36
		await _shot_zoom(pair[0], near, 2)
		await _drop(main)

	TranslationServer.remove_translation(zh)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	ItemDB._reset()
	ItemDB.ensure_loaded()
	Game.dev_mode = true
	await _step(2)
