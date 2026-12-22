extends "res://tests/capture_base.gd"
## 截图的一组: shield_hits。只拍这一组: 命令后面加 -- --part=shieldhits
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 92 那一组的表(任务 80; 只在内存里, 拍完读回真的): 技能表里的 Second Wind(只回血)换成增益技能 Warding(按次数的魔法护盾: 每层挡 3 下、每级多挡 1 下, 2 层; 占它的格子),
## 战吼带一个多层的物理护盾(每层 300 盾值、每级 +40; 2 层、每级多 1 层); 道具表加一瓶 Warding Tonic(增益药水: 魔法护盾挡 3 下、2 层, 30 秒)。
## 返回给中文那几张用的翻译(拍完摘掉)
func _shield_hits_tables() -> Translation:
	SkillDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	ItemDB.ensure_loaded()
	var sd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var list: Array = []
	for s: Dictionary in sd["skills"]:
		if str(s["id"]) == "second_wind":
			list.append({"id": "v_warding", "name": "Warding", "type": "buff", "icon": "res://assets/icons/skills/second_wind.png", "desc": "A probe: a shield that blocks a few hits, in layers.",
				"max_rank": 5, "req_level": 1, "req_sp": 1, "requires": [], "pos": [4, 1], "mp": 5, "cooldown": 12, "time": 20, "shield": {"kind": "magic", "hits": [3, 1], "layers": 2}})
			continue
		if str(s["id"]) == "war_cry":
			s["shield"] = {"kind": "physical", "amount": [300, 40], "layers": [2, 1]}
		list.append(s)
	sd["skills"] = list
	SkillDB._reset()
	SkillDB._parse(sd)
	SkillDB._loaded = true
	var items: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ItemDB.PATH))
	items["items"].append({"id": "v_warding_tonic", "name": "Warding Tonic", "type": "consumable", "rarity": "rare", "icon": "res://assets/icons/tonic_ironhide.png",
		"effect": {"buff": {"time": 30, "shield": {"kind": "magic", "hits": 3, "layers": 2}}}, "cooldown": 30, "desc": "A shield that blocks three hits, twice over.", "price": 300})
	ItemDB._reset()
	ItemDB._parse(items)
	ItemDB._loaded = true
	var zh := Translation.new()
	zh.locale = "zh_CN"
	for pair in [["Warding", "守护"], ["Warding Tonic", "守护药水"],
		["A probe: a shield that blocks a few hits, in layers.", "探针: 按次数挡下的护盾, 分几层。"], ["A shield that blocks three hits, twice over.", "挡三下的护盾, 一共两层。"]]:
		zh.add_message(pair[0], pair[1])
	TranslationServer.add_translation(zh)
	return zh

## 按一下技能栏(action 是 skill_1 这样的动作名), 再走 frames 帧(同 65h 的放法)
func _cast_slot(action: String, frames := 60) -> void:
	Input.action_press(action)
	await _step(1)
	Input.action_release(action)
	await _step(frames)

## 92 那一组的一个场景: 单房间、剑士站在 at、5000 血、不自然回血。learn = 10 级, Warding 学到 2 级放在技能栏第一格、战吼学到 2 级放在第二格(拍提示框 / 放出来的那几张);
## play = 真正玩的时候的样子(没有说明面板); bare = 三块面板整个收起来(头顶的飘字和怪头顶的字才露得出来)。不开调试绘制(这一组拍的不是一个范围)
func _shield_hits_scene(learn: bool, play: bool, bare: bool, at: Vector2) -> Node2D:
	Game.dev_mode = not play
	var main := await _spawn_single()
	var player := _game(main).player
	await _cast_park(player, at)
	player.max_hp = 5000
	player.hp = 5000
	player.hp_regen = 0.0
	if learn:
		player.level = 10
		player.skills.add_sp(200)
		player.skills.learn("v_warding", player.level)
		player.skills.learn("v_warding", player.level)
		player.skills.set_slot(0, "v_warding")
		player.skills.learn("war_cry", player.level)
		player.skills.learn("war_cry", player.level)
		player.skills.set_slot(1, "war_cry")
		player.mp = float(player.max_mp)
		Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
		await _step(100)   # 加 SP 的飘字落掉
	main.get_node("Battle").debug_draw = false
	if bare:
		main.get_node("HUD").set_panels_hidden(true)
	_pin_random(8013)   # 定住随机数: 这几张几遍拍得一样
	await _step(2)
	return main

## 一排带盾的怪(92i / 92j): 一直带着的按次数的魔法护盾(挡 2 下 x 2 层) / 定时的多层物理护盾(400 x 3 层, 先挨了人物一下, 盾值被吃掉一截、飘字散了) /
## 多层的物理护盾 + 按次数的魔法护盾; 鼠标停在最后一只上(图标下面写出名字、还挡几下 / 盾值、层数和还剩几秒)
func _shield_hits_row(main: Node2D) -> void:
	var player := _game(main).player
	var lane := 580.0
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(480.0, 400.0)
	var a: Monster = _spawn_monster_at(main, "slime", Vector2(160.0, lane), 5000)
	a.gain_shield(CharacterDB.Shield.MAGIC, Entity.SHIELD_FOREVER, -1.0, 2, 2)
	var b: Monster = _spawn_monster_at(main, "ogre", Vector2(480.0, lane), 5000)
	b.gain_shield(CharacterDB.Shield.PHYSICAL, 8.0, 400.0, -1, 3)
	b.take_hit(player, Hitbox.new(player, AttackDef.make({"damage": 8, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})))   # 吃掉几格盾值(霸体: 没有受击反应)
	await _step(50)   # 吸收的飘字散掉
	var c: Monster = _spawn_monster_at(main, "frost_slime", Vector2(800.0, lane), 5000)
	c.gain_shield(CharacterDB.Shield.PHYSICAL, Entity.SHIELD_FOREVER, 300.0, -1, 2)
	c.gain_shield(CharacterDB.Shield.MAGIC, 8.0, -1.0, 3, 2)
	Input.warp_mouse(_to_window(Vector2(c.global_position.x, c.global_position.y - 10.0)))
	await _step(6)   # 系统把这次移动送回来要一两帧

## 92 ~ 92j. 按次数的盾 / 多层盾(任务 80): 提示框里的三处(增益技能按级多挡几下、多层的盾值盾、增益药水)、真的挡下来(诅咒史莱姆的魔法攻击打在按次数的魔法护盾上:
## 挡下一下数字少一个、一层用完报一声还剩几层、最后一层用完报破碎; 状态条上的图标左上角写层数)、怪物头顶悬停(次数 / 层数 / 秒数)。
## 只重拍这一组的时候在命令后面加 -- --part=shieldhits。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_shield_hits() -> void:
	var zh := _shield_hits_tables()
	# 鼠标挪到屏幕最底下(同 86 ~ 91 那几组): 鼠标停在怪的包围盒里它的名字会冒出来, 看运气
	Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
	await _step(4)
	var main: Node2D
	var player: Player
	var skills_ui: CanvasLayer
	var items: CanvasLayer
	var battle: BattleSpace
	var at := Vector2(662.0, 580.0)

	# 92. 技能窗口里 Warding(学到 2 级)的提示框: Blocks 4  (5) magic hits  ·  2 layers  ·  ……
	main = await _shield_hits_scene(true, false, false, at)
	skills_ui = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("92_hit_shield_skill_tooltip")
	# 92b. 中文的它(抵挡 4  (5) 次魔法攻击  ·  2 层)
	I18n.set_locale("zh_CN")
	await _step(4)
	await _shot("92b_hit_shield_skill_tooltip_zh")
	I18n.set_locale("en")
	await _step(4)
	await _drop(main)
	# 92c. 战吼(学到 2 级)的提示框: 多层的盾值盾——Absorbs 340  (380) physical damage  ·  3  (4) layers  ·  Super Armor
	main = await _shield_hits_scene(true, false, false, at)
	skills_ui = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.tree_slot("war_cry").get_global_rect().get_center())
	await _step(2)
	await _shot("92c_layered_shield_skill_tooltip")
	await _drop(main)
	# 92d. 物品栏消耗品那一页里 Ward Tonic 的提示框: Use: Magic Shield 3 hits x2 for 30 s
	main = await _shield_hits_scene(true, false, false, at)
	player = _game(main).player
	player.inventory.add(ItemDB.item("v_warding_tonic"))
	await _press("toggle_inventory")
	await _step(4)
	items = main.get_node("ItemUI")
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())   # 消耗品那一页
	await _mouse_move(items.slot_view(_ref_of(player.inventory, "v_warding_tonic")).get_global_rect().get_center())
	await _step(2)
	await _shot("92d_hit_shield_tonic_tooltip")
	await _drop(main)

	# 92e ~ 92h. 放完战吼(多层的物理护盾)和 Warding(按次数的魔法护盾, 2 级: 每层挡 4 下、2 层), 诅咒史莱姆的魔法攻击打在人物身上(真正玩的时候的样子, 面板收起来):
	#      92e 第一下被挡下——HP 不掉, 头顶飘白的 -N, 状态条上魔法护盾的图标被吃掉一截、角上写 3, 左上角写 2(两层); 两个护盾图标的左上角都是层数;
	#      92f 第 4 下把外面一层用完——头顶飘 Magic Shield: a layer broke  ·  1 left, 图标填回满的、角上回到 4、左上角是 1;
	#      92g 第 8 下用完最后一层——头顶飘 Magic Shield broken, 魔法护盾的图标没了(物理护盾的还在); 92h 是 92f 那一刻状态条的近看(放大 4 倍)
	main = await _shield_hits_scene(true, true, true, at)
	player = _game(main).player
	battle = main.get_node("Battle")
	await _cast_slot("skill_2")   # 战吼
	await _cast_slot("skill_1")   # Warding
	var hex := _spawn_monster_at(main, "hex_slime", Vector2(620.0, 580.0), 5000)
	hex.facing = 1
	await _step(4)
	_land_on_player(battle, player, hex, hex.attack)
	await _step(14)   # 挨打那一下的黄色闪光刚退, 吸收的数字还浓
	await _shot("92e_hit_shield_blocks")
	for i in 2:
		_land_on_player(battle, player, hex, hex.attack)
		await _step(50)   # 吸收的数字散掉
	_land_on_player(battle, player, hex, hex.attack)   # 第 4 下: 这一层用完
	await _step(14)
	await _shot("92f_shield_layer_broke")
	var strip: Control = main.get_node("SkillUI")._buff_strip
	await _shot_zoom("92h_shield_strip_zoom", (strip.get_global_rect() as Rect2).grow(6.0), 4)
	for i in 3:
		_land_on_player(battle, player, hex, hex.attack)
		await _step(50)
	_land_on_player(battle, player, hex, hex.attack)   # 第 8 下: 最后一层用完
	await _step(14)
	await _shot("92g_hit_shield_broken")
	await _drop(main)

	# 92i / 92j. 一排带盾的怪(同上), 鼠标停在最后一只上: Magic Shield 3 hits x2 (8 s)  ·  Physical Shield 300 x2; 中文的它
	main = await _shield_hits_scene(false, true, true, at)
	await _shield_hits_row(main)   # 它里面有 await: 不等它就往下走, 它会在人物所在的场景收掉之后还去生成怪
	await _step(20)
	await _shot("92i_monster_hit_shields")
	I18n.set_locale("zh_CN")
	await _step(6)
	await _shot("92j_monster_hit_shields_zh")
	I18n.set_locale("en")
	Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
	await _drop(main)

	TranslationServer.remove_translation(zh)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	ItemDB._reset()
	ItemDB.ensure_loaded()
	Game.dev_mode = true
	await _step(2)
