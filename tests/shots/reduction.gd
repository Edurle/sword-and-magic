extends "res://tests/capture_base.gd"
## 截图的一组: reduction。只拍这一组: 命令后面加 -- --part=reduction
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 91 那一组的表(任务 79; 只在内存里, 拍完读回真的): 技能表里的 Second Wind(只回血)换成增益技能 V Guard(增益里写了伤害减免 dmg_reduce 按级 20 / +5), 占它的格子;
## 怪物表加一种探针 Plated(食人魔的画面; 怪物表写了伤害减免 dmg_reduce 30); 道具表加一件 Guard Charm(伤害减免 12, 辅助栏)和一瓶 Guard Potion(增益药水: 伤害减免 15, 30 秒)。
## 返回给中文那几张用的翻译(拍完摘掉)
func _reduction_tables() -> Translation:
	SkillDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	MonsterDB.ensure_loaded()
	ItemDB.ensure_loaded()
	var sd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var list: Array = []
	for s: Dictionary in sd["skills"]:
		if str(s["id"]) == "second_wind":
			list.append({"id": "v_guard", "name": "V Guard", "type": "buff", "icon": "res://assets/icons/skills/second_wind.png", "desc": "A probe: a buff that carries damage reduction.",
				"max_rank": 5, "req_level": 1, "req_sp": 1, "requires": [], "pos": [4, 1], "mp": 5, "cooldown": 12, "time": 5, "stats": {"dmg_reduce": [20, 5]}})
			continue
		list.append(s)
	sd["skills"] = list
	SkillDB._reset()
	SkillDB._parse(sd)
	SkillDB._loaded = true
	var md: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	md["monsters"].append({"id": "v_plated", "name": "Plated", "scene": "res://scenes/ogre.tscn", "hp": 300, "cost": 10, "dmg_reduce": 30})   # 食人魔的画面: 个子高, 数字落在胸口、名字条在头顶上(同 74 那一组)
	MonsterDB._reset()
	MonsterDB._parse(md)
	MonsterDB._loaded = true
	var items: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ItemDB.PATH))
	items["items"].append({"id": "v_guard_charm", "name": "Guard Charm", "type": "equipment", "slot": "support", "level": 1, "rarity": "rare",
		"icon": "res://assets/icons/scout_badge.png", "monster_drop": false, "stats": {"dmg_reduce": 12}, "desc": "Blows land a little softer.", "price": 600})
	items["items"].append({"id": "v_guard_potion", "name": "Guard Potion", "type": "consumable", "rarity": "rare", "icon": "res://assets/icons/tonic_ironhide.png",
		"effect": {"buff": {"time": 30, "stats": {"dmg_reduce": 15}, "armor": false}}, "cooldown": 30, "desc": "For thirty seconds you take less damage.", "price": 300})
	ItemDB._reset()
	ItemDB._parse(items)
	ItemDB._loaded = true
	var zh := Translation.new()
	zh.locale = "zh_CN"
	for pair in [["V Guard", "守护"], ["Guard Charm", "庇护符"], ["Guard Potion", "庇护药水"], ["Plated", "披甲食人魔"],
		["A probe: a buff that carries damage reduction.", "探针: 带伤害减免的增益。"], ["Blows land a little softer.", "打在身上的都轻了一些。"],
		["For thirty seconds you take less damage.", "三十秒里受到的伤害少一些。"]]:
		zh.add_message(pair[0], pair[1])
	TranslationServer.add_translation(zh)
	return zh

## 91 那一组的一个场景: 单房间、剑士站在 CRIT_P(同 90 那一组)、5000 血。learn = 10 级、学了 V Guard 放在技能栏第一格(拍提示框的那几张);
## play = 真正玩的时候的样子(没有说明面板; 右上角的状态面板照旧); bare = 三块面板整个收起来(近看的那两张)。不开调试绘制(这一组拍的不是一个范围)
func _reduction_scene(learn: bool, play: bool, bare: bool) -> Node2D:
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
		player.skills.learn("v_guard", player.level)
		player.skills.set_slot(0, "v_guard")
		player.mp = float(player.max_mp)
		Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
		await _step(100)   # 加 SP 的飘字落掉
	main.get_node("Battle").debug_draw = false
	if bare:
		main.get_node("HUD").set_panels_hidden(true)
	_pin_random(7912)   # 定住随机数: 这几张几遍拍得一样
	await _step(2)
	return main

## 91 ~ 91g. 伤害减免(任务 79): 属性 dmg_reduce 在提示框里的三处(增益技能 / 装备 / 增益药水)、真的打出来(同一刀砍在写了伤害减免的怪身上数字是七成)。
## 只重拍这一组的时候在命令后面加 -- --part=reduction。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_reduction() -> void:
	var zh := _reduction_tables()
	# 鼠标挪到屏幕最底下(同 86 ~ 90 那几组): 鼠标停在怪的包围盒里它的名字会冒出来, 看运气
	Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
	await _step(4)
	var main: Node2D
	var player: Player
	var skills_ui: CanvasLayer
	var items: CanvasLayer

	# 91. 技能窗口里 V Guard 的提示框: Damage Reduction  +20%  (+25%)
	main = await _reduction_scene(true, false, false)
	skills_ui = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("91_reduction_skill_tooltip")
	await _drop(main)
	# 91b. 中文的它
	I18n.set_locale("zh_CN")
	main = await _reduction_scene(true, false, false)
	skills_ui = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("91b_reduction_skill_tooltip_zh")
	I18n.set_locale("en")
	await _drop(main)

	# 91c / 91d. 戴在身上的 Guard Charm(伤害减免 12)的提示框: Damage Reduction  +12%; 中文的它(人物窗口没有加这一行, 数在这儿看)
	for pair: Array in [["91c_reduction_charm_tooltip", "en"], ["91d_reduction_charm_tooltip_zh", "zh_CN"]]:
		I18n.set_locale(pair[1])
		main = await _reduction_scene(true, false, false)
		player = _game(main).player
		_wear(player, "v_guard_charm")
		await _press("toggle_inventory")
		await _step(4)
		items = main.get_node("ItemUI")
		await _mouse_move(items.slot_view(Inventory.Ref.equip("support")).get_global_rect().get_center())
		await _step(2)
		await _shot(pair[0])
		await _drop(main)
	I18n.set_locale("en")

	# 91e. 物品栏消耗品那一页里 Guard Potion(增益药水: 伤害减免 15, 30 秒)的提示框: Use: Damage Reduction +15% for 30 s
	main = await _reduction_scene(true, false, false)
	player = _game(main).player
	player.inventory.add(ItemDB.item("v_guard_potion"))
	await _press("toggle_inventory")
	await _step(4)
	items = main.get_node("ItemUI")
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())   # 消耗品那一页
	await _mouse_move(items.slot_view(_ref_of(player.inventory, "v_guard_potion")).get_global_rect().get_center())
	await _step(2)
	await _shot("91e_reduction_potion_tooltip")
	await _drop(main)

	# 91f / 91g. 同一刀(第一段普攻; 真正玩的时候的样子, 近看放大 2 倍): 91f 砍在普通食人魔身上 -13、91g 砍在 Plated(探针: 食人魔的画面, 怪物表写了伤害减免 30)身上 -9。
	#      食人魔个子高, 数字落在胸口、名字条在头顶上(史莱姆太矮, 数字压在名字条上; 同 74 那一组的挑法)
	var near := Rect2(CRIT_P.x - 200.0, CRIT_P.y - 424.0, 560.0, 464.0)   # 人物 + 右边 100 像素的怪整个身子(举着的那只胳膊也在)和它头顶整条名字(近看放大 2 倍)
	var struck := [false]   # 这一场里"砍中怪了": 信号把它置起来
	var on_hit := func(_a: Entity, t: Entity, _h: Hitbox, _n: int) -> void: struck[0] = struck[0] or (t is Monster)
	for pair: Array in [["91f_hit_plain_ogre", "ogre"], ["91g_hit_plated_ogre", "v_plated"]]:
		main = await _reduction_scene(false, true, true)
		player = _game(main).player
		player.facing = 1
		struck[0] = false
		main.get_node("Battle").hit_landed.connect(on_hit)
		var foe := _spawn_monster_at(main, pair[1], CRIT_P + Vector2(100.0, 0.0), 5000)
		foe.facing = -1
		await _step(4)
		Input.action_press("attack")
		await _step(1)
		Input.action_release("attack")
		if not await _until(func() -> bool: return struck[0], 60):
			print("%s: 没等到砍中" % pair[0])
		await _step(20)   # 砍的那一圈特化和挨打的白光都退干净了、数字还浓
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
