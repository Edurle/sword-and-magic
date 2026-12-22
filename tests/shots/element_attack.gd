extends "res://tests/capture_base.gd"
## 截图的一组: element_attack。只拍这一组: 命令后面加 -- --part=elattack
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 95 那一组的表(任务 82; 只在内存里, 拍完读回真的): 技能表加三个探针——Twin Edge(火 + 冰两种属性的攻击技能)、Dark Pact(只带属性攻击的增益: 暗, 6 秒)、
## Twin Affinity(只带属性攻击的被动: 火 + 冰); 道具表加三件——Flame Edge(武器: 攻击 +10、属性攻击火)、Sun-Moon Blades(武器: 只带光 + 暗两种属性攻击)、
## Fire Draught(只带属性攻击的增益药水: 火, 10 秒); 特性表最前面加 Fire Affinity(火属强 +10、属性攻击火);
## 怪物表加 Twin Slime(普攻 Frost Splash: 火 + 冰两种属性, 写了 element_effects)。返回给中文那张用的翻译(拍完摘掉)
func _element_attack_tables() -> Translation:
	SkillDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	ItemDB.ensure_loaded()
	TraitDB.ensure_loaded()
	MonsterDB.ensure_loaded()
	var sd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	sd["skills"].append_array([
		{"id": "v_duo", "name": "Twin Edge", "type": "attack", "icon": "res://assets/icons/skills/flame_slash.png", "pos": [3, 6], "element": ["ice", "fire"],
			"desc": "A probe: an attack that carries two elements.", "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 197, 241], "damage": 60}]},
		{"id": "v_pact", "name": "Dark Pact", "type": "buff", "icon": "res://assets/icons/skills/war_cry.png", "pos": [4, 6], "mp": 5, "time": 6, "attack_element": "dark",
			"desc": "A probe: a buff that lends every attack an element."},
		{"id": "v_affinity", "name": "Twin Affinity", "type": "passive", "icon": "res://assets/icons/skills/basic_mastery.png", "pos": [3, 7], "attack_element": ["ice", "fire"],
			"desc": "A probe: a passive that lends every attack two elements."},
	])
	SkillDB._reset()
	SkillDB._parse(sd)
	SkillDB._loaded = true
	var items: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ItemDB.PATH))
	items["items"].append_array([
		{"id": "v_flame_edge", "name": "Flame Edge", "type": "equipment", "slot": "weapon", "level": 1, "rarity": "uncommon", "icon": "res://assets/icons/ember_blade.png",
			"stats": {"atk": 10}, "attack_element": "fire", "desc": "A probe: a blade that lends every attack its fire.", "price": 0},
		{"id": "v_sun_moon", "name": "Sun-Moon Blades", "type": "equipment", "slot": "weapon", "level": 1, "rarity": "uncommon", "icon": "res://assets/icons/iron_sword.png",
			"attack_element": ["dark", "light"], "desc": "A probe: a blade that carries nothing but two elements.", "price": 0},
		{"id": "v_fire_draught", "name": "Fire Draught", "type": "consumable", "rarity": "common", "icon": "res://assets/icons/tonic_strength.png",
			"effect": {"buff": {"time": 10, "attack_element": "fire"}}, "desc": "A probe: a draught that lends every attack its fire for a while.", "price": 0},
	])
	ItemDB._reset()
	ItemDB._parse(items)
	ItemDB._loaded = true
	var td: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TraitDB.PATH))
	td["traits"].push_front({"id": "v_affinity", "name": "Fire Affinity", "desc": "A probe: a trait that lends every attack its fire.", "points": "qp", "max": 1, "cost": 1,
		"stats": {"el_fire": 10}, "attack_element": "fire"})
	TraitDB._reset()
	TraitDB._loaded = true
	TraitDB._parse(td)
	var md: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	md["monsters"].append({"id": "v_twin_slime", "name": "Twin Slime", "scene": "res://scenes/slime.tscn", "hp": 200, "cost": 5, "move_speed": 0.0,
		"attack": {"box": [5, 0, 126, 71], "damage": 10, "element": ["ice", "fire"], "element_effects": true}})
	MonsterDB._reset()
	MonsterDB._parse(md)
	MonsterDB._loaded = true
	var zh := Translation.new()
	zh.locale = "zh_CN"
	for pair in [["Twin Edge", "双刃"], ["Dark Pact", "暗之契约"], ["Twin Affinity", "双属性亲和"], ["Flame Edge", "火焰之刃"], ["Sun-Moon Blades", "日月双刃"], ["Fire Draught", "火蜥蜴药水"],
		["Fire Affinity", "火之亲和"], ["Twin Slime", "双色史莱姆"],
		["A probe: an attack that carries two elements.", "探针: 带两种属性的攻击。"], ["A probe: a buff that lends every attack an element.", "探针: 给所有攻击带上一种属性的增益。"],
		["A probe: a passive that lends every attack two elements.", "探针: 给所有攻击带上两种属性的被动。"], ["A probe: a blade that lends every attack its fire.", "探针: 让所有攻击带着火的刃。"],
		["A probe: a blade that carries nothing but two elements.", "探针: 只带两种属性的刃。"], ["A probe: a draught that lends every attack its fire for a while.", "探针: 一段时间里让所有攻击带着火的药水。"],
		["A probe: a trait that lends every attack its fire.", "探针: 让所有攻击带着火的特性。"]]:
		zh.add_message(pair[0], pair[1])
	TranslationServer.add_translation(zh)
	return zh

## 95 ~ 95l. 属性攻击 / 多属性的攻击(任务 82): 提示框里的几处(带两种属性的技能、增益 / 被动技能的属性攻击、装备的、药水的 Use、特性窗口的一行)和真打的三处
## (普攻带着属性攻击灼烧、两种属性的技能两个都上、怪物的招两种属性都上人物)。只重拍这一组的时候在命令后面加 -- --part=elattack。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_element_attack() -> void:
	CharacterDB.ensure_loaded()   # 只拍这一段的时候人物表还没读过: 记下的要是真的那一份
	var kept: Dictionary = CharacterDB._element_effects.duplicate(true)
	var zh := _element_attack_tables()
	# 鼠标挪到屏幕最底下(同 86 ~ 94 那几组): 鼠标停在怪的包围盒里它的名字会冒出来, 看运气
	Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
	await _step(4)
	var lane := 432.0
	var main: Node2D
	var player: Player
	var skills_ui: CanvasLayer
	var items: CanvasLayer
	var slime: Monster

	# 95 / 95b. 技能窗口里 Twin Edge 的提示框: Element  Fire  ·  Ice(普通的字色)、灼烧三样 + 打灼烧中的目标加暴击率、霜冻 / 冰冻, 纹章那一行 Fire  ·  Ice; 中文的它
	main = await _sorceress_scene(Vector2(380.0, lane))
	player = _game(main).player
	_learn(player, "v_duo", 1)
	_learn(player, "v_pact", 1)
	_learn(player, "v_affinity", 1)
	player.traits.levels["v_affinity"] = 1
	player.traits.changed.emit()
	player._refresh_stats()
	await _step(100)   # 学技能的飘字落掉
	skills_ui = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(4)
	skills_ui.reveal("v_duo")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("v_duo").get_global_rect().get_center())
	await _step(6)
	await _shot("95_element_attack_twin_edge_tooltip")
	I18n.set_locale("zh_CN")
	await _step(4)
	# 换了语言技能窗口重画一遍, 停在格子上的提示框不一定自己回来(同 80b / 94b 的拍法): 把鼠标挪开再停回去
	await _mouse_move(OUTSIDE)
	await _mouse_move(skills_ui.tree_slot("v_duo").get_global_rect().get_center())
	await _step(6)
	await _shot("95b_element_attack_twin_edge_tooltip_zh")
	I18n.set_locale("en")
	await _step(4)
	# 95c / 95d. 增益 Dark Pact 的提示框(Attack Element  Dark、Duration 6 s); 被动 Twin Affinity 的(Attack Element  Fire  ·  Ice)
	await _mouse_move(OUTSIDE)
	skills_ui.reveal("v_pact")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("v_pact").get_global_rect().get_center())
	await _step(6)
	await _shot("95c_element_attack_pact_tooltip")
	skills_ui.reveal("v_affinity")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("v_affinity").get_global_rect().get_center())
	await _step(6)
	await _shot("95d_element_attack_affinity_tooltip")
	await _mouse_move(OUTSIDE)
	await _press("toggle_skills")
	await _step(2)
	await _drop(main)

	# 95e / 95f / 95g. 物品栏: 穿着的 Flame Edge(属性那一块里多了 Attack Element  Fire)、背包里的 Sun-Moon Blades(只有这一行: Light  ·  Dark)、消耗品那一页的 Fire Draught
	#      (Use: Fire Attack for 10 s)
	main = await _sorceress_scene(Vector2(380.0, lane))
	player = _game(main).player
	_wear(player, "v_flame_edge")
	player.inventory.add(ItemDB.item("v_sun_moon"))
	player.inventory.add(ItemDB.item("v_fire_draught"))
	await _press("toggle_inventory")
	await _step(4)
	items = main.get_node("ItemUI")
	await _mouse_move(items.slot_view(Inventory.Ref.equip("weapon")).get_global_rect().get_center())
	await _step(4)
	await _shot("95e_element_attack_flame_edge_tooltip")
	await _mouse_move(items.slot_view(_ref_of(player.inventory, "v_sun_moon")).get_global_rect().get_center())
	await _step(4)
	await _shot("95f_element_attack_sun_moon_tooltip")
	# 先把提示框收掉再点页签: 背包里武器的提示框淡出的那几帧还盖着右上角那一排页签, 点上去被它吃掉、页签没切过去(单拍的三遍里碰上过一回, 95g 就没了)
	await _mouse_move(Vector2(640.0, 700.0))
	await _step(6)
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())   # 消耗品那一页
	await _step(2)
	await _mouse_move(items.slot_view(_ref_of(player.inventory, "v_fire_draught")).get_global_rect().get_center())
	await _step(4)
	await _shot("95g_element_attack_draught_tooltip")
	await _mouse_move(Vector2(640.0, 700.0))
	await _press("toggle_inventory")
	await _step(2)

	# 95h. 特性窗口: Fire Affinity 那一行——Fire Strengthening +10  ·  Fire Attack
	player.traits.levels["v_affinity"] = 1
	player.traits.changed.emit()
	player._refresh_stats()
	var traits_ui: CanvasLayer = main.get_node("TraitUI")
	traits_ui.toggle_window()
	await _step(6)
	await _shot("95h_element_attack_trait_row")
	traits_ui.toggle_window()
	await _step(4)
	await _drop(main)

	# 真打的这几张要结果一定: 灼烧 / 霜冻必中、冰冻不中(拍完把开头记下的那份读回去)
	_force_effect(AttackDef.Element.FIRE, "burn", 100.0)
	_force_effect(AttackDef.Element.ICE, "frost", 100.0)
	_force_effect(AttackDef.Element.ICE, "freeze", 0.0)

	# 95i. 穿着 Flame Edge 的女巫师普通攻击一下: 本来无属性的一下带着火——史莱姆被灼烧(头顶的状态图标、飘上来的 Burn)
	main = await _sorceress_scene(Vector2(560.0, lane))
	player = _game(main).player
	await _clear_view(main)
	_wear(player, "v_flame_edge")
	slime = _spawn_monster_at(main, "slime", Vector2(640.0, lane), 5000)
	slime.facing = -1
	slime.tag.poke()
	await _step(10)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	if not await _until(func() -> bool: return slime.has_ailment("burn"), 60):
		print("95i: 没等到灼烧 ", slime.ailments.keys())
	await _step(6)
	await _shot("95i_element_attack_plain_attack_burns")
	await _drop(main)

	# 95j. 女巫师放 Twin Edge(火 + 冰): 史莱姆同时被灼烧和霜冻——两种的自带效果各掷各的
	main = await _sorceress_scene(Vector2(560.0, lane))
	player = _game(main).player
	await _clear_view(main)
	_learn(player, "v_duo", 1)
	player.skills.set_slot(0, "v_duo")
	slime = _spawn_monster_at(main, "slime", Vector2(660.0, lane), 5000)
	slime.facing = -1
	slime.tag.poke()
	await _step(10)
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	if not await _until(func() -> bool: return slime.has_ailment("burn") and slime.has_ailment("frost"), 60):
		print("95j: 没等到灼烧和霜冻 ", slime.ailments.keys())
	await _step(6)
	await _shot("95j_element_attack_twin_edge_hit")
	await _drop(main)

	# 95k / 95l. 怪物的招带两种属性(写了 element_effects): Twin Slime 的 Frost Splash 打中人物——灼烧和霜冻一起上(头顶飘霜冻的名字, 状态条上两枚图标); 95l 那一刻状态条的近看(放大 4 倍)
	main = await _sorceress_scene(Vector2(662.0, 580.0))
	player = _game(main).player
	await _clear_view(main)
	player.facing = -1
	var twin: Monster = _spawn_monster_at(main, "v_twin_slime", Vector2(560.0, 580.0), 5000)
	twin.facing = 1
	await _step(4)
	# 打在人物身上的"必中"要三样: 几率定成 100 之后 AilmentDB.chance 还要乘 (1 - 异常抗性 / 200) x (1 + (异常等级 - 目标等级) x 2%)——
	# 人物的异常抗性拨成 0、怪的等级拨成和人物一样, 才真的是 100%; 再把随机数定住, 整套和单拍拍得一样
	# (第一批的 95k 整套那一遍就没中灼烧: 这两项把 100% 压到不到 100, 剩下那一截靠随机数)
	player.ailment_resist = 0.0
	twin.level = player.level
	_pin_random(8215)
	_land_on_player(main.get_node("Battle"), player, twin, twin.attack)
	await _step(14)   # 挨打那一下的闪光刚退, 数字还浓
	await _shot("95k_element_attack_monster_twin_move")
	var strip: Control = main.get_node("SkillUI")._buff_strip
	await _shot_zoom("95l_element_attack_status_strip_zoom", (strip.get_global_rect() as Rect2).grow(6.0), 4)
	await _drop(main)

	CharacterDB._element_effects = kept.duplicate(true)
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
