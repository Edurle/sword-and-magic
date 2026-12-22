extends "res://tests/capture_base.gd"
## 截图的一组: shields。只拍这一组: 命令后面加 -- --part=shields
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 65 ~ 65k. 护盾(任务 48 / 54: 盾值固定的吸收盾)。只重拍这一组的时候在命令后面加 -- --part=shields。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_shields() -> void:
	var lane := 580.0
	# 65. 物理护盾(人物直接挂上去的, 盾值 40): 食人魔的狼牙棒打在带着物理护盾的人物身上——不硬直、不击飞, 闪霸体的黄、身上泛黄光;
	#      这一下的伤害全被盾吸收(HP 不掉、没有伤害数字), 头顶飘护盾颜色的 -N; 物品栏上方的状态条上是物理护盾的图标(橙色, 被吃掉一截)和剩下的盾值。
	#      这一组拍头顶的飘字和怪物头顶的图标: 人物 288 高之后它们都在右上面板的后面, 拍场面人物的这几张把三块面板收起来
	var main := await _spawn_single()
	var player := _game(main).player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(760.0, lane)   # 站在食人魔身体的右边(狼牙棒够得着), 头和飘字不被它挡着
	var ogre := _spawn_monster_at(main, "ogre", Vector2(600.0, lane), 5000)
	ogre.facing = 1
	await _step(2)   # 包围盒要等一帧才跟到新位置
	player.gain_shield(CharacterDB.Shield.PHYSICAL, 30.0, 40.0)
	await _step(30)   # 身上的光亮起来
	_land_on_player(battle, player, ogre, ogre.attack)
	await _step(6)
	await _shot("65_physical_shield")
	await _step(40)
	await _drop(main)

	# 65b. 魔法护盾(人物直接挂上去的, 盾值 20): 诅咒史莱姆的魔法攻击打在带着魔法护盾的人物身上——人物并没有霸体, 但这一下不硬直、不击退, 闪霸体的黄,
	#      身上泛魔法护盾那种颜色的光(粉色), 伤害全被盾吸收, 头顶飘护盾颜色的 -N; 状态条上是魔法护盾的图标(粉色, 写着 M)和剩下的盾值
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(662.0, lane)
	var hex := _spawn_monster_at(main, "hex_slime", Vector2(620.0, lane), 5000)
	hex.facing = 1
	await _step(2)
	player.gain_shield(CharacterDB.Shield.MAGIC, 30.0, 20.0)
	await _step(80)
	_land_on_player(battle, player, hex, hex.attack)
	await _step(14)   # 挨打那一下的黄色闪光刚退(0.2 秒), 光正亮到最亮(呼吸的周期 1.26 秒, 从挂上护盾起 1.57 秒): 看得出身上泛的是魔法护盾那种颜色的光, 吸收的数字还在
	await _shot("65b_magic_shield")
	await _step(40)
	await _drop(main)

	# 65c. 怪物身上的护盾(一直有的是怪物表里那种, 这里直接挂上去): 一排三只——一直有的物理护盾(图标填满, 没有秒数)、
	#      定时的魔法护盾(挨过一下, 图标被吃掉一截)、两种都带着 + 束缚; 鼠标停在最后一只上, 图标下面写出名字、盾值和还剩几秒。面板收起来, 中间那只的头顶信息露出来
	main = await _spawn_single()
	battle = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)
	await _shield_row(main)   # 它里面有 await: 不等它就往下走, 它会在人物所在的场景收掉之后还去生成怪(脚本错误, 第三只没生成)
	await _step(26)
	await _shot("65c_monster_shields")
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _drop(main)

	# 65d ~ 65h 的技能 / 道具是探针(真的配置里没有带护盾的技能和药水——只做机制; 拍完读回真的):
	#     战吼带一个物理护盾(盾值按等级涨), 回气换成只有魔法护盾的增益(占它的格子), 多一瓶带魔法护盾的药水
	var probe := _shield_skill_table()
	SkillDB._reset()
	SkillDB._parse(probe)
	SkillDB._loaded = true
	# 65d / 65e / 65f. 技能窗口里的提示框: 带物理护盾的战吼学到 5 级(多一行 Physical Shield, 写着这一级吸收多少、括号里是下一级、霸体)、
	#     只有魔法护盾的增益(持续时间和护盾两行, 没有属性)、中文的后一个
	main = await _spawn()
	player = _game(main).player
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	player.level = 30
	player.skills.add_sp(1000)
	_learn(player, "war_cry", 5)
	_learn(player, "v_ward", 1)
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_skills")
	await _step(6)
	await _mouse_move(skills_ui.tree_slot("war_cry").get_global_rect().get_center())
	await _step(2)
	await _shot("65d_buff_shield_tooltip")
	await _mouse_move(skills_ui.tree_slot("v_ward").get_global_rect().get_center())
	await _step(2)
	await _shot("65e_shield_only_tooltip")
	I18n.set_locale("zh_CN")
	await _step(4)
	await _shot("65f_shield_only_tooltip_zh")
	I18n.set_locale("en")
	await _step(4)
	await _drop(main)

	# 65g. 一瓶带魔法护盾的药水的提示框: Use 一句里是 Magic Shield 和它的盾值、持续几秒
	var items_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ItemDB.PATH))
	items_data["items"].append({"id": "v_ward_tonic", "name": "Ward Tonic", "type": "consumable", "rarity": "rare", "icon": "res://assets/icons/tonic_ironhide.png",
		"effect": {"buff": {"time": 30, "shield": {"kind": "magic", "amount": 300}}}, "cooldown": 30, "desc": "A magic shield for thirty seconds.", "price": 300})
	ItemDB._reset()
	ItemDB._parse(items_data)
	ItemDB._loaded = true
	main = await _spawn()
	player = _game(main).player
	var items: CanvasLayer = main.get_node("ItemUI")
	await _step(170)   # 等地名横幅淡掉
	player.inventory.add(ItemDB.item("v_ward_tonic"))
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())
	await _step(2)
	await _mouse_move(items.slot_view(_ref_of(player.inventory, "v_ward_tonic")).get_global_rect().get_center())
	await _step(2)
	await _shot("65g_shield_tonic_tooltip")
	await _drop(main)

	# 65h. 放完战吼(带物理护盾)和只有魔法护盾的增益: 状态条上两个增益图标 + 两个护盾图标(角上是各自的盾值), 人物泛着霸体的黄光
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.skills.learn("war_cry", player.level)
	player.skills.set_slot(0, "war_cry")
	player.skills.learn("v_ward", player.level)
	player.skills.set_slot(1, "v_ward")
	player.mp = float(player.max_mp)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(10)
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(60)   # 战吼的施放动作播完、脚下的光环散了
	Input.action_press("skill_2")
	await _step(1)
	Input.action_release("skill_2")
	await _step(60)
	await _shot("65h_buff_shields_strip")
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	ItemDB._reset()
	ItemDB.ensure_loaded()

	# 65i. 中文的一排带护盾的怪(同 65c)
	I18n.set_locale("zh_CN")
	main = await _spawn_single()
	battle = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)
	await _shield_row(main)   # 同上: 要等它
	await _step(26)
	await _shot("65i_monster_shields_zh")
	I18n.set_locale("en")
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _drop(main)

	# 65j. 护盾碎了: 人物带着一层魔法护盾和一个只剩 10 点盾值的物理护盾, 食人魔的狼牙棒把物理护盾打碎——
	#      头顶飘 Physical Shield broken(物理护盾的橙色)和这一下被吸收的 -10, 溢出去的伤害是红色的伤害数字;
	#      状态条上物理护盾的图标没了、魔法护盾的还在; 人物身上没了霸体的黄光, 泛魔法护盾的粉色
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(760.0, lane)
	ogre = _spawn_monster_at(main, "ogre", Vector2(600.0, lane), 5000)
	ogre.facing = 1
	await _step(2)
	player.gain_shield(CharacterDB.Shield.MAGIC, 30.0, 300.0)
	player.gain_shield(CharacterDB.Shield.PHYSICAL, 30.0, 10.0)
	await _step(30)
	_land_on_player(battle, player, ogre, ogre.attack)
	await _step(24)   # 挨打那一下的黄色闪光和打中的火花都退了(溢出去的伤害数字压在火花里看不清), 飘字还在
	await _shot("65j_shield_broken")
	await _step(40)
	await _drop(main)

	# 65k. 怪物的盾挨了一下: 一只一直带着物理护盾的史莱姆(盾值 20)挨了人物一下——伤害全被盾吸收(生命条不动), 头顶飘护盾颜色的 -N;
	#      鼠标停在它身上, 生命条下面的图标被吃掉一截, 写着剩下的盾值
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)
	player.global_position = Vector2(400.0, lane)
	player.facing = 1
	var warded := _spawn_monster_at(main, "slime", Vector2(640.0, lane), 5000)
	warded.gain_shield(CharacterDB.Shield.PHYSICAL, Entity.SHIELD_FOREVER, 20.0)
	await _step(4)
	var jab := AttackDef.make({"damage": 12, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 400.0, 80.0)})
	battle._resolve([Hitbox.new(player, jab)], warded.arena, true)
	Input.warp_mouse(_to_window(Vector2(warded.global_position.x, warded.global_position.y - 10.0)))
	await _step(8)   # 系统把这次移动送回来要一两帧; 吸收的飘字还在
	await _shot("65k_monster_shield_hit")
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(20)
	await _drop(main)

## 一排带着护盾的怪(65c / 65i): 只有一直有的物理护盾 / 定时的魔法护盾(先挨了人物一下魔法, 盾值被吃掉一截、飘字散了) / 两种都带着 + 束缚,
## 鼠标停在最后一只上(图标下面写出名字、盾值和还剩几秒)
func _shield_row(main: Node2D) -> void:
	var player := _game(main).player
	var battle: BattleSpace = main.get_node("Battle")
	var lane := 580.0
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(540.0, 400.0)
	var a: Monster = _spawn_monster_at(main, "slime", Vector2(200.0, lane), 5000)   # 一排往左挪 100: 最后一只头顶悬停的那一串字很宽, 挪之前贴着屏幕右沿
	a.gain_shield(CharacterDB.Shield.PHYSICAL, Entity.SHIELD_FOREVER, 200.0)
	var b: Monster = _spawn_monster_at(main, "ogre", Vector2(540.0, lane), 5000)
	b.gain_shield(CharacterDB.Shield.MAGIC, 8.0, 40.0)
	b.take_hit(player, Hitbox.new(player, AttackDef.make({"damage": 8, "magic": true, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})))   # 吃掉几格盾值(魔法那一下: 没有受击反应)
	await _step(50)   # 吸收的飘字散掉
	var c: Monster = _spawn_monster_at(main, "frost_slime", Vector2(880.0, lane), 5000)
	c.gain_shield(CharacterDB.Shield.PHYSICAL, Entity.SHIELD_FOREVER, 200.0)
	c.gain_shield(CharacterDB.Shield.MAGIC, 8.0, 60.0)
	c.apply_ailment({"kind": "root", "chance": 100.0, "time": 8.0}, player)
	battle.ailment_applied.emit(c, "root", player)   # 直接上的不走结算: 补发一次, 头顶飘中招的名字
	await _step(20)
	Input.warp_mouse(_to_window(Vector2(c.global_position.x, c.global_position.y - 10.0)))
	await _step(6)   # 系统把这次移动送回来要一两帧

## 护盾那几张用的临时技能表(探针, 见 _capture_shields): 真的表照抄, 战吼带一个物理护盾(盾值每级 +40), 回气换成只有魔法护盾的增益(盾值 150)。拍完 SkillDB 读回真的
func _shield_skill_table() -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var list: Array = []
	for s: Dictionary in data["skills"]:
		if str(s["id"]) == "second_wind":
			list.append({"id": "v_ward", "name": "Ward", "type": "buff", "desc": "A magic shield for a while.", "icon": "res://assets/icons/skills/second_wind.png",
				"pos": [4, 1], "mp": 5, "time": 8, "shield": {"kind": "magic", "amount": 150}})
			continue
		if str(s["id"]) == "war_cry":
			s["shield"] = {"kind": "physical", "amount": [300, 40]}
		list.append(s)
	data["skills"] = list
	return data
