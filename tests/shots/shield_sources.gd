extends "res://tests/capture_base.gd"
## 截图的一组: shield_sources。只拍这一组: 命令后面加 -- --part=shieldsrc
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 94 那一组的表(任务 81; 只在内存里, 拍完读回真的): 技能表里的 Second Wind(只回血)换成被动技能 Stone Skin(物理护盾: 每级 100 / +50, 8 秒、碎了冷却 4 秒, 另带防御; 占它的格子),
## 技能树右下角加一个只带魔法护盾的增益 Ward(100 盾值, 8 秒); 道具表加三件——Stone Coat(上衣: 物理护盾 100, 没有时间限制、没有冷却)、
## Ward Ring(戒指: 魔法护盾 120, 3 秒、冷却 30 秒、挨打才挂——DNF 手游那一种)、Warding Band(戒指: 只有按次数的物理护盾, 2 下 x 2 层);
## 特性表最前面加 Guard(魔法护盾每级 50 / +10、2 层, 6 秒、冷却 9 秒、挨打才挂, 另带力量); 怪物表加 Warden(三个增益技能: 给自己上带 300 x 2 物理护盾的增益 /
## 给周围的同队上带 200 魔法护盾的增益 / 给周围的同队上只带按次数的盾的增益; 不走)和挨打的 Grunt。返回给中文那几张用的翻译(拍完摘掉)
func _shield_source_tables() -> Translation:
	SkillDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	ItemDB.ensure_loaded()
	TraitDB.ensure_loaded()
	DropDB.ensure_loaded()
	MonsterDB.ensure_loaded()
	var sd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var list: Array = []
	for s: Dictionary in sd["skills"]:
		if str(s["id"]) == "second_wind":
			list.append({"id": "v_skin", "name": "Stone Skin", "type": "passive", "icon": "res://assets/icons/skills/second_wind.png",
				"desc": "A probe: a lasting shield from a passive skill.", "max_rank": 3, "req_level": 1, "req_sp": 1, "requires": [], "pos": [4, 1], "stats": {"def": 2},
				"shield": {"kind": "physical", "amount": [100, 50], "time": 8, "cooldown": 4}})
			continue
		list.append(s)
	list.append({"id": "v_ward", "name": "Ward", "type": "buff", "icon": "res://assets/icons/skills/war_cry.png", "desc": "A probe: a buff that brings a shield.",
		"max_rank": 1, "req_level": 1, "req_sp": 1, "requires": [], "pos": [4, 6], "mp": 5, "time": 8, "shield": "magic"})
	sd["skills"] = list
	SkillDB._reset()
	SkillDB._parse(sd)
	SkillDB._loaded = true
	var items: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ItemDB.PATH))
	items["items"].append_array([
		{"id": "v_stone_coat", "name": "Stone Coat", "type": "equipment", "slot": "top", "level": 1, "rarity": "uncommon", "icon": "res://assets/icons/leather_coat.png",
			"desc": "A probe: a coat whose shield stays up for good.", "shield": {"kind": "physical", "amount": 100}},
		{"id": "v_ward_ring", "name": "Ward Ring", "type": "equipment", "slot": "ring", "level": 1, "rarity": "rare", "icon": "res://assets/icons/falcon_ring.png",
			"desc": "A probe: a shield that comes up when its wearer is hit.", "shield": {"kind": "magic", "amount": 120, "time": 3, "cooldown": 30, "on": "hit"}},
		{"id": "v_ward_only", "name": "Warding Band", "type": "equipment", "slot": "ring", "level": 1, "rarity": "rare", "icon": "res://assets/icons/copper_ring.png",
			"desc": "A probe: a ring that carries nothing but a hit shield.", "shield": {"kind": "physical", "hits": 2, "layers": 2}},
	])
	ItemDB._reset()
	ItemDB._parse(items)
	ItemDB._loaded = true
	var td: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TraitDB.PATH))
	td["traits"].push_front({"id": "v_guard", "name": "Guard", "desc": "A probe: a trait that brings a lasting shield.", "points": "qp", "max": 3, "cost": 1,
		"stats": {"str": 2}, "shield": {"kind": "magic", "amount": [50, 10], "layers": 2, "time": 6, "cooldown": 9, "on": "hit"}})
	TraitDB._reset()
	TraitDB._loaded = true
	TraitDB._parse(td)
	var md: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	md["monsters"].append_array([
		{"id": "v_warden", "name": "Warden", "scene": "res://scenes/ogre.tscn", "hp": 600, "cost": 10, "move_speed": 0.0,
			"skills": [
				{"name": "Stone Skin", "duration": 0.4, "cooldown": 1, "hits": [{"kind": "buff", "from": 0.2, "buff": {"name": "Stone Skin", "time": 6.0, "stats": {"def": 20.0}, "armor": true, "shield": {"kind": "physical", "amount": 300, "layers": 2}}}]},
				{"name": "Circle Ward", "duration": 0.4, "cooldown": 1, "hits": [{"kind": "buff", "from": 0.2, "target": "allies", "radius": [160, 60], "buff": {"name": "Circle Ward", "time": 4.0, "stats": {"atk": 10.0}, "shield": {"kind": "magic", "amount": 200}}}]},
			]},
		{"id": "v_grunt", "name": "Grunt", "scene": "res://scenes/slime.tscn", "hp": 200, "cost": 5, "move_speed": 0.0, "attack": {"box": [5, 0, 126, 71], "damage": 10}},
	])
	MonsterDB._reset()
	MonsterDB._parse(md)
	MonsterDB._loaded = true
	var zh := Translation.new()
	zh.locale = "zh_CN"
	for pair in [["Stone Skin", "石肤"], ["Ward", "护佑"], ["Stone Coat", "石肤外衣"], ["Ward Ring", "护佑戒指"], ["Warding Band", "护佑手环"], ["Guard", "守护"],
		["Circle Ward", "环护"], ["Warden", "守卫者"], ["Grunt", "小卒"],
		["A probe: a lasting shield from a passive skill.", "探针: 被动技能给的常驻护盾。"], ["A probe: a buff that brings a shield.", "探针: 带护盾的增益。"],
		["A probe: a coat whose shield stays up for good.", "探针: 护盾一直在的外衣。"], ["A probe: a shield that comes up when its wearer is hit.", "探针: 挨打才挂上的护盾。"],
		["A probe: a ring that carries nothing but a hit shield.", "探针: 只有按次数的盾的戒指。"], ["A probe: a trait that brings a lasting shield.", "探针: 带常驻护盾的特性。"]]:
		zh.add_message(pair[0], pair[1])
	TranslationServer.add_translation(zh)
	return zh

## 94 那一组的一个场景: 单房间、剑士站在 at、5000 血、不自然回血。learn = 10 级, Stone Skin 学到 1 级、特性 Guard 1 级、穿着 Stone Coat;
## ring = 再戴上 Ward Ring(挨打才挂的那种)。play = 真正玩的时候的样子(没有说明面板); bare = 三块面板整个收起来(头顶的飘字和怪头顶的字才露得出来)。
## 不开调试绘制(这一组拍的不是一个范围)
func _shield_source_scene(learn: bool, ring: bool, play: bool, bare: bool, at: Vector2) -> Node2D:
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
		player.skills.learn("v_skin", player.level)
		player.traits.levels["v_guard"] = 1
		player.traits.changed.emit()
		player.inventory.add(ItemDB.item("v_stone_coat"))
		player.inventory.equip_from(_ref_of(player.inventory, "v_stone_coat"))
	if ring:
		player.inventory.add(ItemDB.item("v_ward_ring"))
		player.inventory.equip_from(_ref_of(player.inventory, "v_ward_ring"))
	Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
	await _step(100)   # 加 SP 的飘字落掉
	player.max_hp = 5000   # 穿上 / 学了都会重算能力, 血量按等级回来了: 最后再拨一次
	player.hp = 5000
	main.get_node("Battle").debug_draw = false
	if bare:
		main.get_node("HUD").set_panels_hidden(true)
	_pin_random(8014)   # 定住随机数: 这几张几遍拍得一样
	await _step(2)
	return main

## 94 ~ 94m. 护盾的别的来源(任务 81): 提示框里的四处(被动的 / 装备的三种写法 / 特性窗口的一行)、状态条上的常驻护盾、怪物招里增益段带的护盾(落在谁头上、头顶的信息)、
## 挨打才挂的戒指真的挂上来。只重拍这一组的时候在命令后面加 -- --part=shieldsrc。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_shield_sources() -> void:
	var zh := _shield_source_tables()
	# 鼠标挪到屏幕最底下(同 86 ~ 93 那几组): 鼠标停在怪的包围盒里它的名字会冒出来, 看运气
	Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
	await _step(4)
	var main: Node2D
	var player: Player
	var skills_ui: CanvasLayer
	var items: CanvasLayer
	var strip: Control
	var at := Vector2(662.0, 580.0)

	# 94 / 94b. 技能窗口里被动技能 Stone Skin(1 级)的提示框: Physical Shield  Absorbs 100  (150) physical damage  ·  Super Armor  ·  8 s  ·  cooldown 4 s;
	# 物品栏上面那一排: 大衣的护盾(没有秒数)和它的(秒数在退); 中文的它
	main = await _shield_source_scene(true, false, false, false, at)
	skills_ui = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.tree_slot("v_skin").get_global_rect().get_center())
	await _step(30)   # 它那 8 秒退了几格, 看得出秒数在走
	await _shot("94_kept_shield_passive_tooltip")
	I18n.set_locale("zh_CN")
	await _step(4)
	# 换了语言技能窗口重画一遍, 停在格子上的提示框不一定自己回来(同 80b / 81h 的拍法): 把鼠标挪开再停回去
	await _mouse_move(OUTSIDE)
	await _mouse_move(skills_ui.tree_slot("v_skin").get_global_rect().get_center())
	await _step(6)
	await _shot("94b_kept_shield_passive_tooltip_zh")
	I18n.set_locale("en")
	await _step(4)
	await _drop(main)

	# 94c / 94d / 94e. 物品栏: 穿着的大衣的提示框(属性那一块里多了护盾一行)、背包里 Ward Ring(3 秒 · 冷却 30 秒 · 挨打才挂)、Warding Band(只有按次数的盾);
	# 94f. 状态条的近看(放大 4 倍): 大衣的护盾, 没有秒数(同一种护盾只出一份: Stone Skin 的物理护盾合在这一份里, 取先来的大衣的规矩)
	main = await _shield_source_scene(true, false, false, false, at)
	player = _game(main).player
	player.inventory.add(ItemDB.item("v_ward_ring"))
	player.inventory.add(ItemDB.item("v_ward_only"))
	await _press("toggle_inventory")
	await _step(4)
	items = main.get_node("ItemUI")
	await _mouse_move(items.slot_view(Inventory.Ref.equip("top")).get_global_rect().get_center())
	await _step(2)
	await _shot("94c_kept_shield_coat_tooltip")
	await _mouse_move(items.slot_view(_ref_of(player.inventory, "v_ward_ring")).get_global_rect().get_center())
	await _step(2)
	await _shot("94d_kept_shield_ring_tooltip")
	await _mouse_move(items.slot_view(_ref_of(player.inventory, "v_ward_only")).get_global_rect().get_center())
	await _step(2)
	await _shot("94e_kept_shield_band_tooltip")
	await _mouse_move(Vector2(640.0, 700.0))
	await _step(2)
	strip = main.get_node("SkillUI")._buff_strip
	await _shot_zoom("94f_kept_shield_strip_zoom", (strip.get_global_rect() as Rect2).grow(6.0), 4)
	await _drop(main)

	# 94g. 特性窗口: Guard 那一行——Strength +2  (+2)  ·  Magic Shield  Absorbs 50  (60) magic damage  ·  2 layers  ·  …  ·  6 s  ·  cooldown 9 s  ·  when hit
	main = await _shield_source_scene(true, false, false, false, at)
	var traits_ui: CanvasLayer = main.get_node("TraitUI")
	traits_ui.toggle_window()
	await _step(6)
	await _shot("94g_kept_shield_trait_row")
	traits_ui.toggle_window()
	await _step(4)
	await _drop(main)

	# 94h / 94i / 94j. 怪物的招里增益段带的护盾(真正玩的时候的样子, 面板收起来): Warden 放 Circle Ward——自己和 ellipse 里的 Grunt 头顶飘增益的名字,
	#      头顶的信息写着 Magic Shield 200 (4 s)  ·  Circle Ward 4(中文的后一张); 再放 Stone Skin——自己的 300 x 2 物理护盾(霸体, 身上泛黄光)
	main = await _shield_source_scene(false, false, true, true, at)
	var warden: Monster = _spawn_monster_at(main, "v_warden", Vector2(940.0, 600.0), 5000)
	var grunt: Monster = _spawn_monster_at(main, "v_grunt", Vector2(1000.0, 630.0), 5000)
	await _step(10)
	warden.start_attack(warden.skills[1])
	await _step(22)
	await _shot("94h_monster_buff_shield")
	I18n.set_locale("zh_CN")
	await _step(6)
	await _shot("94i_monster_buff_shield_zh")
	I18n.set_locale("en")
	await _step(4)
	warden.hitstop = 0.0
	warden._skill_cooldowns.fill(0.0)
	warden.start_attack(warden.skills[0])
	await _step(22)
	await _shot("94j_monster_self_buff_shield")
	await _drop(main)

	# 94k / 94l. 戴着 Ward Ring(挨打才挂)的人物挨诅咒史莱姆的魔法攻击: 94k 头一下照常挨(HP 掉、飘伤害数字), 挨完护盾挂上来(状态条上多一枚魔法护盾, 3 秒);
	#      94l 第二下被它挡下(HP 不掉, 头顶飘护盾颜色的 -N)
	main = await _shield_source_scene(false, true, true, true, at)
	player = _game(main).player
	var battle: BattleSpace = main.get_node("Battle")
	var hex := _spawn_monster_at(main, "hex_slime", Vector2(560.0, 580.0), 5000)
	hex.facing = 1
	await _step(4)
	_land_on_player(battle, player, hex, hex.attack)
	await _step(14)   # 挨打那一下的闪光刚退, 数字还浓
	await _shot("94k_kept_shield_ring_comes_up")
	strip = main.get_node("SkillUI")._buff_strip
	await _shot_zoom("94m_kept_shield_ring_strip_zoom", (strip.get_global_rect() as Rect2).grow(6.0), 4)
	_land_on_player(battle, player, hex, hex.attack)
	await _step(14)
	await _shot("94l_kept_shield_ring_blocks")
	await _drop(main)

	TranslationServer.remove_translation(zh)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	ItemDB._reset()
	ItemDB.ensure_loaded()
	TraitDB._reset()
	TraitDB.ensure_loaded()
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	Game.dev_mode = true
	await _step(2)
