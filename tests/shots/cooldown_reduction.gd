extends "res://tests/capture_base.gd"
## 截图的一组: cooldown_reduction。只拍这一组: 命令后面加 -- --part=cooldown
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 81 那一组用的技能表(探针): 只回血的 Second Wind 换成一个写了 reset 的增益 v_reset(冷却 12 秒; 放成了别的技能的冷却全部重置), 占它的格子。
## 真的配置里没有写了 reset 的技能——只做机制, 拍完读回真的
func _reset_skill_table() -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var list: Array = []
	for s: Dictionary in data["skills"]:
		if str(s["id"]) == "second_wind":
			list.append({"id": "v_reset", "name": "Time Recall", "type": "buff", "desc": "Every other skill is ready again at once.", "icon": "res://assets/icons/skills/second_wind.png",
				"pos": [4, 1], "mp": 5, "time": 5, "stats": {"atk": 5}, "cooldown": 12, "reset": true})
			continue
		list.append(s)
	data["skills"] = list
	return data

## 81 那一组的一个场景: 单房间、剑士, 升龙斩 / 战吼 / Time Recall(冷却 4 / 20 / 12 秒)放在技能栏的前三格, 站在开局的位置上。
## clear = 收起三块面板和说明面板(真正玩的样子: 拍头顶的飘字)
func _cdr_scene(clear: bool) -> Node2D:
	Game.dev_mode = not clear
	var main := await _spawn_single()
	var player := _game(main).player
	player.level = 10
	player.skills.add_sp(200)
	for i in 3:
		var id: String = ["rising_slash", "war_cry", "v_reset"][i]
		player.skills.learn(id, player.level)
		player.skills.set_slot(i, id)
	player.mp = float(player.max_mp)
	main.get_node("Battle").debug_draw = false
	if clear:
		main.get_node("HUD").set_panels_hidden(true)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(100)   # 加 SP 的飘字落掉
	return main

## 81 ~ 81k. 冷却缩减 / 冷却恢复速度 / 重置冷却的道具和技能(任务 67)。只重拍这一组的时候在命令后面加 -- --part=cooldown。每张说的是什么见入口 tests/capture.gd 的文件头。
## 真的配置里还没有带冷却缩减 / 冷却恢复速度的装备、重置冷却的药水和技能(只做机制): 这一组用的都是探针——技能表里的 Time Recall(写了 reset)、
## 多一件 Hourglass Ring(冷却缩减 10 / 冷却恢复速度 25)和一瓶 Clear-Mind Tonic(用了所有技能的冷却重置), 拍完读回真的
func _capture_cooldown_reduction() -> void:
	SkillDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	ItemDB.ensure_loaded()
	SkillDB._reset()
	SkillDB._parse(_reset_skill_table())
	SkillDB._loaded = true
	var items_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ItemDB.PATH))
	items_data["items"].append({"id": "v_hourglass_ring", "name": "Hourglass Ring", "type": "equipment", "slot": "ring", "level": 1, "rarity": "rare",
		"icon": "res://assets/icons/falcon_ring.png", "monster_drop": false, "stats": {"cdr": 10, "cd_recovery": 25}, "desc": "The sand runs the way you want.", "price": 600})
	items_data["items"].append({"id": "v_reset_tonic", "name": "Clear-Mind Tonic", "type": "consumable", "rarity": "rare", "icon": "res://assets/icons/potion_cure.png",
		"effect": {"reset_cooldowns": true}, "cooldown": 30, "desc": "Every skill is ready again at once.", "price": 300})
	ItemDB._reset()
	ItemDB._parse(items_data)
	ItemDB._loaded = true

	# 81. 刚放完战吼(第 2 格, 冷却 20 秒)和升龙斩(第 1 格, 冷却 4 秒)一秒钟: 技能栏的两格盖着冷却的遮罩——遮罩按这一下冷却的总长从满往空退
	#     (升龙斩的退了四分之一, 战吼的才退了一点; 任务 67 之前遮罩不知道总长, 最后一秒之前一直是满的)
	var main := await _cdr_scene(false)
	var player := _game(main).player
	await _press("skill_2")
	await _step(30)   # 战吼的施放动作播完
	await _press("skill_1")
	await _step(56)
	await _shot("81_cooldown_cover_drains")
	# 81b. 身上挂着减益(冷却缩减 -40): 技能提示框的冷却一行写拖长了的 5.6 秒, 括号里是技能表的 4 秒, 红字
	player.apply_debuff({"name": "Time Drag", "time": 300.0, "stats": {"cdr": -40.0}}, null)
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("81b_tooltip_stretched")
	# 81c. 减益没了、戴上 Hourglass Ring(冷却缩减 10 / 冷却恢复速度 25): 冷却 2.9 秒, 括号里是 4 秒, 绿字
	player.debuffs.clear()
	player._on_debuffs_changed()
	_wear(player, "v_hourglass_ring")
	# 提示框只在鼠标挪到格子上 / 技能书变了的时候重写(身上的冷却缩减变了它自己不刷新): 挪开再停回来
	await _mouse_move(Vector2(640.0, 640.0))
	await _step(2)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("81c_tooltip_reduced")
	# 81d. Time Recall 的提示框: 冷却 8.6 秒(12 秒), 多一行 Cooldown Reset
	await _mouse_move(skills_ui.bar_slot(2).get_global_rect().get_center())
	await _step(2)
	await _shot("81d_reset_skill_tooltip")
	# 81e. 人物窗口多出的一行: Final Cooldown Reduction +28%(绿字)
	await _mouse_move(Vector2(640.0, 640.0))
	await _press("toggle_skills")
	await _press("toggle_character")
	await _step(6)
	await _shot("81e_character_window")
	# 81f / 81g. 物品栏里的提示框: 戴在手上的 Hourglass Ring(冷却缩减 +10% / 冷却恢复速度 +25%)、消耗品那一页的 Clear-Mind Tonic(Use: Resets all skill cooldowns)
	await _press("toggle_character")
	await _press("toggle_inventory")
	await _step(4)
	var items: CanvasLayer = main.get_node("ItemUI")
	await _mouse_move(items.slot_view(Inventory.Ref.equip("ring")).get_global_rect().get_center())
	await _step(2)
	await _shot("81f_ring_tooltip")
	player.inventory.add(ItemDB.item("v_reset_tonic"))
	await _step(2)
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())
	await _step(2)
	await _mouse_move(items.slot_view(_ref_of(player.inventory, "v_reset_tonic")).get_global_rect().get_center())
	await _step(2)
	await _shot("81g_reset_tonic_tooltip")
	# 81h / 81i. 中文: 升龙斩的提示框(2.9 秒（4 秒）)、人物窗口(最终冷却缩减 +28%)
	I18n.set_locale("zh_CN")
	await _mouse_move(Vector2(640.0, 640.0))
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("81h_zh_tooltip_reduced")
	await _mouse_move(Vector2(640.0, 640.0))
	await _press("toggle_skills")
	await _press("toggle_character")
	await _step(6)
	await _shot("81i_zh_character_window")
	await _mouse_move(Vector2(640.0, 640.0))
	await _press("toggle_character")
	await _step(2)
	await _drop(main)
	I18n.set_locale("en")

	# 81j. 两个技能都在冷却(技能栏的前两格盖着遮罩), 喝下 Clear-Mind Tonic: 遮罩没了, 头顶飘 Cooldowns reset(面板收起来)
	main = await _cdr_scene(true)
	player = _game(main).player
	player.inventory.add(ItemDB.item("v_reset_tonic"))
	await _press("skill_2")
	await _step(30)
	await _press("skill_1")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _step(10)
	player.use_consumable(_ref_of(player.inventory, "v_reset_tonic"))
	await _step(12)
	await _shot("81j_reset_tonic")
	await _drop(main)

	# 81k. 同样两个技能在冷却, 放 Time Recall(第 3 格): 别的技能的冷却全没了、它自己的冷却开始走(第 3 格盖着遮罩), 头顶飘 Cooldowns reset
	main = await _cdr_scene(true)
	player = _game(main).player
	await _press("skill_2")
	await _step(30)
	await _press("skill_1")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _press("skill_3")
	await _step(14)
	await _shot("81k_reset_skill")
	await _drop(main)
	# 读回真的技能表和道具表
	SkillDB._reset()
	SkillDB.ensure_loaded()
	ItemDB._reset()
	ItemDB.ensure_loaded()
	Game.dev_mode = true
	await _step(2)
