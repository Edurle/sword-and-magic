extends "res://tests/capture_base.gd"
## 截图的一组: ailments、monster_moves、objects、strike。整套才拍(没有 --part)
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 单元数最多的普通房间(不是起点 / Boss / 精英 / 奇遇房): 用来拍"房间越大怪越多"。没有普通房间时返回起点房
func _crowded_room(d: Dungeon) -> Vector2i:
	var best := d.layout.start_cell
	for c in d.layout.cells:
		if d.layout.room(c).kind == RoomDef.Kind.NORMAL and (best == d.layout.start_cell or d.layout.room(c).units() > d.layout.room(best).units()):
			best = c
	return best

## 按下鼠标左键不松开(从物品栏里往外拖东西)
func _mouse_down(pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = _to_window(pos)
	ev.global_position = ev.position
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(ev)
	await _step(1)

## 松开鼠标左键
func _mouse_up(pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = _to_window(pos)
	ev.global_position = ev.position
	ev.button_index = MOUSE_BUTTON_LEFT
	Input.parse_input_event(ev)
	await _step(1)

## 抓着窗口的标题(grab = 标题上的一个点)拖过 by 这么远。先把真实指针挪到抓取点: 合成事件按下之后, 真实指针要是在窗口外面,
## X11 会把它当前的位置当移动事件送进来(每跑一次窗口被摆在屏幕上的地方还不一样), 窗口就跟着它跑了
func _drag_window(grab: Vector2, by: Vector2) -> void:
	Input.warp_mouse(_to_window(grab))
	await _step(3)
	await _mouse_move(grab)
	await _mouse_down(grab)
	await _mouse_move(grab + by)
	await _mouse_up(grab + by)

## 按文字找一个按钮
func _find_button(node: Node, text: String) -> Button:
	if node is Button and node.text == text:
		return node
	for child in node.get_children():
		var found := _find_button(child, text)
		if found != null:
			return found
	return null

## 从开局的广场朝 action 方向走出屏幕边, 镜头滑到一半时截图(关掉调试绘制), 然后等滑动结束
func _slide_shot(main: Node2D, town: PlaceMap, action: String, shot_name: String) -> void:
	var battle: BattleSpace = main.get_node("Battle")
	var player := _game(main).player
	town.jump_to(Vector2i.ZERO)
	await _step(130)
	player.global_position = town.current.to_global(Vector2(1200.0 if action == "move_right" else 80.0, 450.0))
	Input.action_press(action)
	for i in 60:
		await _step(1)
		if town.transitioning:
			break
	await _step(4)
	battle.debug_draw = false
	await _shot(shot_name)
	battle.debug_draw = true
	Input.action_release(action)
	for i in 60:
		if not town.transitioning:
			break
		await _step(1)
	await _step(2)

## 40b ~ 40f. 技能放出去的东西(单房间布局): 飞行物 / 持续区域和它留下的减益 / 召唤物 / 空中技能, 最后一张开着调试绘制
## 17o ~ 17t. 近身判定(普攻 / 技能 / 怪物的招的普通判定段)= 放出去的一个不动的判定区(Strike, 静止的弹幕): 判定窗口一到, 在施放者脚边出现一块
## 按技能特效颜色画的判定区, 活到窗口结束, 期间不跟着人走(前冲 / 下落都不跟); 出招中身体的包围盒冻在出招那一刻, 挥出去的武器不算。
## 单房间布局
func _capture_strike() -> void:
	var lane := 416.0
	# 17o. 人物的第一段普攻打在食人魔身上: 判定区画在人物脚前(不开调试绘制; 挥砍的弧光照旧)
	var main := await _spawn_single()
	var player := _game(main).player
	main.get_node("Battle").debug_draw = false
	_spawn_monster_at(main, "ogre", Vector2(470, lane), 2000)
	player.global_position = Vector2(400, lane)
	player.facing = 1
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(11)   # 判定区放出来、已经命中, 人物在顿帧里
	await _shot("17o_strike")
	await _step(40)
	await _drop(main)

	# 17p. 同一个镜头开着调试绘制: 青色的包围盒是出招那一刻冻住的身体(剑伸到框外去了), 红色 = 判定区
	main = await _spawn_single()
	player = _game(main).player
	_spawn_monster_at(main, "ogre", Vector2(470, lane), 2000)
	player.global_position = Vector2(400, lane)
	player.facing = 1
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(15)   # 命中之后的顿帧里判定区还在; 剑抡到身前, 伸出了包围盒
	await _shot("17p_strike_debug")
	await _step(40)
	await _drop(main)

	# 17q. 跑攻(前冲 420 px/s): 判定区留在起手的地方, 人已经冲到它前头(开着调试绘制)
	main = await _spawn_single()
	player = _game(main).player
	_spawn_monster_at(main, "ogre", Vector2(540, lane), 2000)
	player.global_position = Vector2(400, lane)
	player.facing = 1
	await _step(4)
	await _double_tap("move_right")
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(8)
	Input.action_release("move_right")
	await _shot("17q_strike_dash_debug")
	await _step(70)
	await _drop(main)

	# 17r / 17s. 怪物(食人魔)的普攻也是它: 判定区画在它脚前(17r 清版); 17s 开着调试绘制: 绿色的包围盒是出招那一刻冻住的, 狼牙棒抡到了框外
	for debug in [false, true]:
		main = await _spawn_single()
		player = _game(main).player
		main.get_node("Battle").debug_draw = debug
		player.max_hp = 5000
		player.hp = 5000
		var ogre := _spawn_monster_at(main, "ogre", Vector2(600, lane), 2000)
		player.global_position = Vector2(520, lane)
		player.facing = 1
		await _step(4)
		ogre.facing = -1
		ogre.start_attack(ogre.attack)
		await _step(20)   # 0.26 秒判定区放出来、打中人物, 怪物在顿帧里
		await _shot("17s_strike_monster_debug" if debug else "17r_strike_monster")
		await _step(60)
		await _drop(main)

	# 17t. 空中攻击: 判定区停在放出来那一刻的高度, 人往下落(开着调试绘制; 站在靠前的格子上, 跳起来也不被上面两块面板挡住)
	main = await _spawn_single()
	player = _game(main).player
	player.global_position = Vector2(400, 560)
	player.facing = 1
	await _step(4)
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(21)   # 过了最高点
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(6)
	await _shot("17t_strike_air_debug")
	await _step(70)
	await _drop(main)

func _capture_objects() -> void:
	# 40b. 飞行物(飞刃): 刀已经离手、拖着尾迹飞到半路, 前面一排怪; Q 格子在冷却
	var main := await _spawn_single()
	var player := _game(main).player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	player.level = 30
	player.skills.add_sp(100)
	player.set_base_class("archer")
	await _step(2)
	player.skills.learn("flying_blade", player.level)
	player.skills.set_slot(0, "flying_blade")
	_spawn_monster_at(main, "slime", Vector2(780, 464), 500)
	_spawn_monster_at(main, "ogre", Vector2(840, 520), 500)
	player.global_position = Vector2(420, 464)
	player.facing = 1
	await _step(76)   # 等 "SP +100" 飘走
	_pin_random(4002)
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	# 0.14 秒那一下放出来(第 9 帧), 再飞 8 帧: 刀在人物和怪之间
	await _step(17)
	await _shot("40b_projectile")
	await _step(60)
	await _drop(main)

	# 40c. 持续区域(灼光斩): 人物前面的地上一块烧着的椭圆, 刚结算了第一下: 里面的史莱姆被烫得直闪, 头顶飘着减益的名字
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.level = 30
	player.skills.add_sp(100)
	player.set_base_class("warrioress")
	await _step(2)
	player.skills.learn("searing_ground", player.level)
	player.skills.set_slot(0, "searing_ground")
	_spawn_monster_at(main, "slime", Vector2(545, 470), 500)
	_spawn_monster_at(main, "slime", Vector2(500, 440), 500)
	player.global_position = Vector2(400, 464)
	player.facing = 1
	await _step(76)   # 等 "SP +100" 飘走
	_pin_random(4003)
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(15)   # 0.2 秒那一下开出来并结算(第 12 帧), 再走两帧: 减益的名字刚飘起来
	await _shot("40c_field_debuff")
	await _step(60)
	await _drop(main)

	# 40d. 召唤物(幻影分身): 两只分身站在人物这边, 各自上去打一只怪(右边那只正对着食人魔出手, 左边那只奔史莱姆去); 头顶不挂信息
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.level = 30
	player.skills.add_sp(100)
	player.skills.learn("phantom_double", player.level)
	player.skills.set_slot(0, "phantom_double")
	_spawn_monster_at(main, "ogre", Vector2(720, 464), 3000)
	player.global_position = Vector2(540, 464)
	player.facing = 1
	await _step(76)   # 等 "SP +100" 飘走
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(46)   # 0.2 秒那一下召出来(第 12 帧), 它走到食人魔跟前(两只都是朝着最近的怪去, 所以第二只要等它走开再放)
	_spawn_monster_at(main, "slime", Vector2(400, 464), 500)   # 人物左边: 对第二只分身来说这是最近的
	player.skills._cooldowns.clear()   # 冷却没过, 第二只直接从技能数据里召
	player._release(SkillDB.attack(SkillDB.skill("phantom_double"), 1))
	await _step(16)
	await _shot("40d_summons")
	await _drop(main)

	# 40e. 空中技能(飞刃, hover): 跳到半空放的, 人物停在空中出招, 刀贴着他脚底的高度飞出去
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.level = 30
	player.skills.add_sp(100)
	player.set_base_class("archer")
	await _step(2)
	player.skills.learn("flying_blade", player.level)
	player.skills.set_slot(0, "flying_blade")
	_spawn_monster_at(main, "ogre", Vector2(800, 464), 500)
	player.global_position = Vector2(420, 464)
	player.facing = 1
	await _step(76)   # 等 "SP +100" 飘走
	_pin_random(4005)
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(9)
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(12)   # 放出来(第 9 帧)之后再飞 3 帧: 刀在人物前面一点, 人还悬着
	await _shot("40e_air_cast")
	await _step(90)
	await _drop(main)

	# 40f. 调试绘制: 飞行物的判定框(跟着它走)、持续区域的椭圆(虚线)和它每一下的判定(外接矩形)
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	player.level = 30
	_spawn_monster_at(main, "slime", Vector2(545, 470), 500)
	_spawn_monster_at(main, "slime", Vector2(500, 440), 500)
	player.global_position = Vector2(400, 464)
	player.facing = 1
	await _step(4)
	_pin_random(4006)
	player._release(SkillDB.attack(SkillDB.skill("flying_blade"), 1))
	player._release(SkillDB.attack(SkillDB.skill("searing_ground"), 1))
	await _step(5)
	await _shot("40f_objects_debug")
	await _step(40)
	await _drop(main)

## 40g ~ 40l. 怪物的招(单房间布局): 两段的普攻、首领按距离 / 冷却出的技能(头顶飘技能名)、远程怪吐飞行物、脚下的持续区域和留在人物身上的减益、
## 魔法型的怪留下的减速, 最后一张开着调试绘制(旋风斩的判定框、飞行中的石头、震地的区域)
func _capture_monster_moves() -> void:
	# 人物头顶的飘字从头顶上方 36 px 往上飘: 站在上面几格会被左上 / 右上两个面板挡住, 这几张都摆在最下面两条格上
	var lane := 580.0
	# 40g. 两段的普攻(利刃史莱姆): 一招先后两下, 第二下刚落在人物身上
	var main := await _spawn_single()
	var player := _game(main).player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(660.0, lane)
	var blade := _spawn_monster_at(main, "blade_slime", Vector2(700.0, lane))
	blade.facing = -1
	var strikes := [0]
	player.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: strikes[0] += 1)
	blade.start_attack(blade.attack)
	await _until(func() -> bool: return strikes[0] >= 2, 90)
	await _step(3)
	await _shot("40g_monster_multihit")
	await _step(60)
	await _drop(main)

	# 40h. 首领(战争领主)出旋风斩: 人物在跟前, 别的招压着冷却; 第一下落在人物身上, 头顶飘着技能名。
	# 它太高了(画面 235 px), 技能名飘在屏幕上面两个面板之间那一条里, 所以站在 x = 634、最下面一条格上
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(564.0, 588.0)
	var lord := _spawn_monster_at(main, "ogre_warlord", Vector2(634.0, 588.0))
	lord.rank = Monster.Rank.BOSS
	lord.attack_range = 0.0
	lord._skill_cooldowns = PackedFloat32Array([0.0, 99.0, 99.0])
	strikes = [0]
	player.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: strikes[0] += 1)
	lord.ai_enabled = true
	await _until(func() -> bool: return strikes[0] >= 1, 60)
	await _shot("40h_monster_whirlwind")
	await _step(120)
	await _drop(main)

	# 40i. 远程怪(孢子史莱姆): 人物在 400 px 外, 它吐出一颗孢子弹, 飞到半路
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(400.0, lane)
	var spore := _spawn_monster_at(main, "spore_slime", Vector2(800.0, lane))
	spore.ai_enabled = true
	await _until(func() -> bool: return not battle.hazards.is_empty(), 20)
	await _step(14)
	await _shot("40i_monster_shot")
	await _step(90)
	await _drop(main)

	# 40j. 孢子爆发: 人物贴着它, 它在脚下开一片区域; 人物被孢子缠身(攻击力下降), 头顶飘着减益的名字。
	# 开出来那一下就结算, 减益的名字刚开始往上飘: 早几帧拍, 不然飘到面板后面去了
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(760.0, lane)
	spore = _spawn_monster_at(main, "spore_slime", Vector2(860.0, lane))
	spore._skill_cooldowns = PackedFloat32Array([99.0, 0.0])
	spore.ai_enabled = true
	await _until(func() -> bool: return not battle.hazards.is_empty(), 20)
	await _step(12)
	await _shot("40j_monster_field")
	await _step(60)
	await _drop(main)

	# 40k. 魔法型的怪(咒术史莱姆): 咒术弹打中人物, 留下 4 秒的减速(头顶飘 Hexed)
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(700.0, lane)
	var hex_ := _spawn_monster_at(main, "hex_slime", Vector2(850.0, lane))
	hex_.attack_range = 0.0
	hex_.ai_enabled = true
	await _until(func() -> bool: return player.debuffs.has("Hexed"), 120)
	await _step(4)
	await _shot("40k_monster_hex")
	await _step(60)
	await _drop(main)

	# 40l. 调试绘制: 旋风斩的判定框(怪物身上, 0.15 秒起生效)、飞行中的石头、震地开出来的区域(椭圆)。
	# 人物站远一点: 石头飞到半路(第 11 帧), 还没打着他, 也不在震地区域的里头
	main = await _spawn_single()
	player = _game(main).player
	player.global_position = Vector2(480.0, lane)
	lord = _spawn_monster_at(main, "ogre_warlord", Vector2(760.0, lane))
	lord.facing = -1
	lord._release(lord.skills[2])
	lord._release(lord.skills[1])
	lord.start_attack(lord.skills[0])
	await _step(9)
	await _shot("40l_monster_debug")
	await _step(60)
	await _drop(main)

## 40m ~ 40q / 41b / 44c. 属性强化 / 抗性、异常状态(单房间布局): 怪物头顶的状态图标和名字、人物中了眩晕 / 冰冻 / 束缚 + 灼烧、
## 火属性的技能打在两种带属性的怪身上; 人物属性窗口里的属强 / 属抗 / 异常抗性; 带属强的装备的提示框
func _capture_ailments() -> void:
	# 人物头顶的飘字从头顶上方 36 px 往上飘: 站在上面几格会被左上 / 右上两个面板挡住, 这几张都摆在最下面两条格上
	var lane := 580.0
	# 40m. 怪物头顶的状态图标: 一排五只怪分别带着灼烧 / 中毒 / 出血 / 眩晕 / 束缚 + 减益, 身上染着那一种异常的颜色, 头顶飘着中招的名字;
	#      持续伤害的每一跳飘一个它颜色的小数字(刚掉了一跳); 鼠标停在最后一只上, 图标下面写出名字和还剩几秒
	var main := await _spawn_single()
	var player := _game(main).player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	await _ailment_row(main)
	await _shot("40m_status_icons")
	Input.warp_mouse(_to_window(Vector2(760.0, 540.0)))   # 鼠标挪回去(12b 之后它一直停在这儿)
	await _drop(main)

	# 40n. 人物中了眩晕(余烬史莱姆的烈焰冲撞): 受击硬直过了、人站着动不了, 头顶转着星星、飘着大号的 Stun, 右上角的状态面板写着 stunned,
	#      物品栏上方的状态条上多了一个状态图标(还剩几秒)
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(660.0, lane)
	var ember := _spawn_monster_at(main, "ember_slime", Vector2(620.0, lane))
	ember.facing = 1
	await _step(2)   # 包围盒要等一帧才跟到新位置
	_land_on_player(battle, player, ember, ember.skills[1])
	await _step(24)
	await _shot("40n_player_stunned")
	await _step(90)
	await _drop(main)

	# 40o. 人物被冰冻(霜冻史莱姆的冰冻弹): 动画停在站立的那一帧、染成冰蓝色, 状态面板写着 frozen, 状态条上是冰冻的图标
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(660.0, lane)
	var frost := _spawn_monster_at(main, "frost_slime", Vector2(632.0, lane))
	frost.facing = 1
	await _step(2)   # 包围盒要等一帧才跟到新位置
	_land_on_player(battle, player, frost, frost.skills[0])
	await _step(24)
	await _shot("40o_player_frozen")
	await _step(90)
	await _drop(main)

	# 40p. 人物被束缚 + 灼烧: 余烬史莱姆的普攻留下灼烧(每一跳掉血、飘一个小数字), 霜冻史莱姆的寒冰束缚把人定在原地(紫色, 站着、手能动);
	#      状态面板写着 rooted, 状态条上两个图标(还剩几秒)
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(660.0, lane)
	ember = _spawn_monster_at(main, "ember_slime", Vector2(620.0, lane))
	ember.facing = 1
	await _step(2)   # 包围盒要等一帧才跟到新位置
	_land_on_player(battle, player, ember, ember.attack)
	# 束缚是霜冻史莱姆的招上的: 它站在旁边(场地只有 8 格, 再往后站会被挤回最后一格)
	frost = _spawn_monster_at(main, "frost_slime", Vector2(560.0, 584.0))
	frost.facing = 1
	await _step(20)
	player.apply_ailment({"kind": "root", "chance": 100.0, "time": 2.5}, frost)   # 寒冰束缚是持续区域(没有判定框): 直接上, 补发一次中招的信号
	battle.ailment_applied.emit(player, "root", frost)
	await _step(14)   # 灼烧的第一跳刚掉
	await _shot("40p_player_rooted_burning")
	await _step(90)
	await _drop(main)

	# 40q. 火属性的技能(火焰斩): 26 级的人物穿着加火属强的装备(火属强 25), 一记火焰斩打在抗火的余烬史莱姆和不抗火的霜冻史莱姆身上;
	#      伤害数字、火色的斩击特效, 史莱姆身上还挂着一半几率上的灼烧
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.level = 26
	for id in ["ember_blade", "flame_stone", "relic_band"]:
		_wear(player, id)
	# 两只怪都要和人物同格(脚底的 y 在 528 ~ 591 之间, 格高 64)、都在判定框里(人物前面 5 ~ 230 px); 一前一后(差 52)、一左一右(差 140):
	# 头顶的名字、伤害数字才不叠在一起。人物站在说明面板的右边(人物 288 高, 站在它后面的话头整个被盖住)
	player.global_position = Vector2(640.0, lane)
	player.facing = 1
	ember = _spawn_monster_at(main, "ember_slime", Vector2(750.0, 588.0), 5000)
	frost = _spawn_monster_at(main, "frost_slime", Vector2(890.0, 536.0), 5000)
	await _step(2)
	player.start_attack(SkillDB.attack(SkillDB.skill("flame_slash"), 1))
	await _step(28)   # 判定从 0.16 秒起; 顿帧 3 帧、受击的闪白再退 0.2 秒: 这时候闪白刚过(看得到灼烧的染色), 伤害数字和名字还在
	await _shot("40q_flame_slash")
	await _step(60)
	await _drop(main)

	# 41b. 人物属性窗口里的属强 / 属抗 / 异常抗性(城镇): 26 级, 穿着余烬之刃(火属强 +10)、星蓝宝石(冰属强 +12、火抗 +10)、风火耳环(光属强 +8)、
	#      女巫挂坠(暗属强 +10、光抗 +10)、精炼锁甲(冰抗 +15)、墓穴长裤(暗抗 +10)、遗迹护腕(异常抗性 +20):
	#      主表最后多一行异常抗性, 下面是属强 / 属抗两列(四种属性各一行, 括号里是加成)。窗口比原来高了约 100, 上沿压进左上角的说明面板
	main = await _spawn()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.level = 26
	for id in ["ember_blade", "star_sapphire", "windfire_earring", "witch_pendant", "tempered_chain", "grave_trousers", "relic_band"]:
		_wear(player, id)
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_character")
	await _step(6)
	await _shot("41b_character_elements")
	await _drop(main)

	# 44c. 带属强 / 属抗的装备(星蓝宝石)的提示框: 冰属性强化 +12、火属性抗性 +10
	main = await _spawn()
	main.get_node("Battle").debug_draw = false
	var items: CanvasLayer = main.get_node("ItemUI")
	player = _game(main).player
	player.inventory.add(ItemDB.item("star_sapphire"))
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(items.slot_view(_ref_of(player.inventory, "star_sapphire")).get_global_rect().get_center())
	await _shot("44c_element_gear_tooltip")
	await _drop(main)

## 老镜头(1 ~ 47 等), 原来内联在入口的 _run 里; 中间夹着的几组(_capture_strike 等)也在这个文件里
func _capture_classic() -> void:
	var main: Node2D
	var game: Game
	var d: Dungeon
	var player: Player
	var slime: Monster
	var ogre: Monster
	var battle: BattleSpace
	var town: PlaceMap
	var skills_ui: CanvasLayer
	var character_ui: CanvasLayer
	var world_map: WorldMapUI

	# 1. 开局: 城镇的广场。左右是开放的街道(边上三个箭头), 北门是拱门, 南边下台阶; 右上角是城镇小地图(面板下面写着当前街区的名字)。
	#    鼠标先挪到地面上: 停在小地图上的话它描写着悬停的街区(见 2b)
	main = await _spawn()
	game = _game(main)
	town = game.place as PlaceMap
	battle = main.get_node("Battle")
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(20)   # 等地名的横幅显示出来
	await _shot("1_town_debug")
	# 2. 广场, 关掉调试绘制
	battle.debug_draw = false
	await _step(2)
	await _shot("2_town_square")
	# 2b. 城镇小地图: 鼠标停在西巷的方块上(描一圈白边), 面板下面换成写西巷的名字和里面有什么(通向 Sylvana 的翠门、铁匠开的铁匠铺);
	#     人物还站在广场(金色的方块)。方块里的记号: 上沿朝上的箭头 = 通向区域的门(颜色 = 那个区域在世界地图上的颜色), 下沿的金币 = 开店的 NPC;
	#     方块之间的线 = 走得通(粗的是开放的街道, 细的是门洞 / 台阶)
	var town_hud: CanvasLayer = main.get_node("HUD")
	var town_map: TownMap = town_hud.town_map()
	Input.warp_mouse(_to_window(town_map.global_position + town_map.cell_rect(Vector2i(-1, 0)).get_center()))
	await _step(4)
	await _shot("2b_town_map_hover")
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(2)
	battle.debug_draw = true
	# 3. 西巷(纵深 192): 站在通往 Sylvana 的翠门前
	var west := _district_of_gate(town, "sylvana")
	town.jump_to(west.cell)
	await _step(130)
	game.player.global_position = west.arrival_at_portal("sylvana")
	game.player.facing = -1
	battle.debug_draw = false
	await _step(4)
	await _shot("3_town_west_lane")
	battle.debug_draw = true
	# 4. 北区(纵深 256, 仅次于广场): 雷门——门牌探进左上角的说明面板, 整块往右挪到面板外面(Portal.sign_rect)
	await _shoot_district(main, town.def.place_of_portal("strum").cell, "4_town_north_quarter")
	# 5. 南街(纵深 224, 最浅的一块)
	await _shoot_district(main, Vector2i(0, 1), "5_town_south_street")
	# 6. 换街区途中(去东门, 和广场一样深): 镜头朝行进方向滑动, 两个街区各占半屏, 远山接得上
	await _slide_shot(main, town, "move_right", "6_district_slide")
	# 7. 换街区途中(去西巷, 比广场浅): 交界处两边各自落到自己的地平线
	await _slide_shot(main, town, "move_left", "7_district_slide_depth")
	await _drop(main)

	# 8. 大地图(广场里按 N): 刚开局, 什么都没通关过, 开在世界地图上。左边: 城镇在正中, 七个大陆各一块陆地(名字、等级范围、名字两边按地形画的景物), 地牢不画在这里;
	#    第一个大陆 Sylvana 选着(描金边); 没到等级的其余六个大陆蒙着一层暗色、名字和等级是灰的、等级前面一把锁。
	#    右边: 选中的大陆和它的第一个地牢, 难度只有 Normal 能选, 其余三档锁着
	main = await _spawn()
	game = _game(main)
	battle = main.get_node("Battle")
	battle.debug_draw = false
	world_map = main.get_node("WorldMapUI")
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_world_map")
	await _step(6)
	await _shot("8_world_map")
	# 8b. 点了世界地图上的 Strum: 放大成它的大陆地图(底图上每个地牢一张图片, 左上角多了 World map 按钮), 选中它的第一个地牢;
	#     再点锁着的 Generator Core(大陆要 Lv.10, 它自己还要通关 Cloudpiercer): 选得中, 行和图片都是灰的带锁,
	#     难度块全锁着, Enter 是灰的, 面板下面红字写着各差什么; 鼠标停在 Skyvault Gallery 的图片上(白框)
	await _mouse_click(world_map.area_center(WorldDB.area("strum")))
	await _mouse_click(world_map.marker_center(WorldDB.dungeon("sealed_hall")))
	await _mouse_move(world_map.marker_center(WorldDB.dungeon("tower_summit")))
	await _step(2)
	await _shot("8b_world_map_locked")
	# 8c. 中文的同一张
	I18n.set_locale("zh_CN")
	await _step(4)
	await _shot("8c_world_map_locked_zh")
	I18n.set_locale("en")
	await _step(4)
	await _drop(main)

	# 8d. 升级开出了东西: 从 Lv.9 升到 Lv.10 的那一下, 翠郁大陆里到了等级才开的三个地牢(晶根溶洞 / 静谧之湖要 Lv.3, 毒沼泽地要 Lv.5)和两个大陆
	#     (焦热要 Lv.6, 雷霆要 Lv.10——还要交掉登塔通行证: 任务先都算交过了)一起开了, 头顶一行一行往上叠着报(三句 "<地牢> unlocked"、两句 "<大陆> unlocked" 在 "TP +1" / "LEVEL UP!" 上面)
	main = await _spawn()
	game = _game(main)
	battle = main.get_node("Battle")
	battle.debug_draw = false
	await _step(170)   # 等地名横幅淡掉
	_finish_all_quests(main)
	game.player.level = 9
	game.player.gain_exp(CharacterDB.exp_to_next(9))
	await _step(8)
	await _shot("8d_unlock_floating")
	await _drop(main)

	# 8e. 满级、通关过几个的任务也都完成过的大地图, 放大到 Abyss(世界地图上七个大陆都开着, 见 64d): Forgotten Prison 通关到 King(金框),
	#     鼠标停在 Abyssal Altar 上(白框)
	main = await _spawn()
	game = _game(main)
	battle = main.get_node("Battle")
	battle.debug_draw = false
	world_map = main.get_node("WorldMapUI")
	await _step(170)
	game.player.level = 30
	game.cleared = {"forest_trail": 1, "tower_base": 2, "sealed_hall": 1, "tower_summit": 2, "storm_eye": 1, "sunken_crypt": 4, "witch_lab": 1, "ancient_ruins": 4}
	_finish_all_quests(main)
	await _press("toggle_world_map")
	await _step(2)
	await _mouse_click(world_map.area_center(WorldDB.area("absus")))
	await _mouse_click(world_map.marker_center(WorldDB.dungeon("ancient_ruins")))
	await _mouse_move(world_map.marker_center(WorldDB.dungeon("witch_lab")))
	await _step(2)
	await _shot("8e_world_map_unlocked")
	await _drop(main)

	# 9. 大陆地图(新人物, 放大到 Sylvana): 通关过几档之后。Spore Greenhouse 通关了 Normal, Hive Ruins 通关到 Master(默认选的是新解锁的 Master, King 还锁着),
	#    选中的地牢比人物等级高(等级是红的, 下面提一句); 鼠标停在地图上 Venom Marsh 的图片上(白框; 它要到 Lv.5 才开, 图片上是锁)
	main = await _spawn()
	game = _game(main)
	battle = main.get_node("Battle")
	battle.debug_draw = false
	world_map = main.get_node("WorldMapUI")
	await _step(170)   # 等地名横幅淡掉
	game.cleared["forest_trail"] = 1
	game.cleared["thunder_ruins"] = 2
	game.cleared["sunken_crypt"] = 4
	await _press("toggle_world_map")
	await _step(2)
	await _mouse_click(world_map.area_center(WorldDB.area("sylvana")))
	await _mouse_click(world_map.marker_center(WorldDB.dungeon("thunder_ruins")))
	await _mouse_move(world_map.marker_center(WorldDB.dungeon("poison_marsh")))
	await _step(2)
	await _shot("9_world_map_cleared")

	# 10. 从大地图进地牢: 黑屏, 中间写着要去的地牢和这一档难度。过渡进行到全黑停留的那一段时截图
	await _mouse_click(world_map.enter_button().get_global_rect().get_center())
	await _step(20)
	await _shot("10_travel")
	await _settle(main)
	await _drop(main)

	# 11. 地城起点房: 四周有门(都开着), 右上角是小地图
	main = await _spawn()
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	await _step(6)
	await _shot("11_dungeon_overview")
	await _drop(main)

	# 12~13. 有怪物的房间: 门上锁(红色栅栏 + 锁), 怪物朝玩家过来
	main = await _spawn()
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	d.jump_to(_monster_room(d))
	await _step(70)
	main.get_node("Battle").debug_draw = false
	await _shot("12_locked_room_clean")
	main.get_node("Battle").debug_draw = true
	await _step(1)
	await _shot("13_locked_room_debug")
	await _drop(main)

	# 12b. 怪物头顶的信息(和 DNF 一样): 被打过 / 鼠标停在上面的怪显示"等级 + 名字"和生命条, 没碰过的不显示。
	#      10 级的人物看怪: 同级白名、高 4 级黄名、高 10 级红名、低到经验开始打折灰名; 精英绿名、条更大、一直显示。
	#      最下面那只史莱姆没被打过, 鼠标停在它身上才显示
	main = await _spawn_single()
	game = _game(main)
	player = game.player
	main.get_node("Battle").debug_draw = false
	player.level = 10
	# (食人魔个子高: 脚底要在 y = 520 以下, 头顶的信息才落在左上 / 右上那两块面板的下面)
	player.global_position = Vector2(640.0, 430.0)
	var same_lv := _spawn_monster_at(main, "slime", Vector2(380.0, 400.0), 60)   # 白名, 掉了一截血
	var tough := _spawn_monster_at(main, "ogre", Vector2(470.0, 520.0))          # 黄名(14 级)
	var deadly := _spawn_monster_at(main, "ogre", Vector2(900.0, 575.0))         # 红名(20 级)
	var weak := _spawn_monster_at(main, "slime", Vector2(1060.0, 430.0))         # 灰名(4 级)
	var vip := _spawn_monster_at(main, "ogre", Vector2(250.0, 575.0))            # 精英
	var fresh := _spawn_monster_at(main, "slime", Vector2(760.0, 560.0))         # 没碰过
	same_lv.level = 10
	tough.level = 14
	deadly.level = 20
	weak.level = 4
	vip.rank = Monster.Rank.ELITE
	same_lv.hp = 38
	for m in [same_lv, tough, deadly, weak]:
		m.tag.poke()
	await _step(6)
	Input.warp_mouse(_to_window(Vector2(760.0, 540.0)))   # 鼠标停在没碰过的那只史莱姆身上
	await _step(4)
	await _shot("12b_monster_tags")
	await _step(10)
	await _drop(main)

	# 11b~11d. 大小不一的房间: 最大的那个房间里镜头跟着人走(清版 / 调试绘制, 调试图里看得出格数按房间深度变多),
	# 走过所有房间之后回到起点房的小地图(任务 62: 一格一个房间, 方块紧挨着、相通的直角相连, Boss 房红 / 精英房橙 / 奇遇房紫, 不写字;
	# 近看用 --part=minimap 的 77 那一组), HUD 上写着房间的大小和类型
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	var biggest := d.layout.start_cell
	for c in d.layout.cells:
		if d.layout.room(c).units() > d.layout.room(biggest).units():
			biggest = c
	d.jump_to(biggest)
	await _step(70)
	_pacify(main)
	# 人物站到房间靠前、靠右的地方: 镜头跟过来, 停在房间的边上
	var ground: Rect2 = d.room.arena.ground_rect()
	_move_to(d, ground.position + Vector2(ground.size.x - 200.0, ground.size.y - 60.0))
	battle.debug_draw = false
	await _step(4)
	await _shot("11b_big_room")
	battle.debug_draw = true
	await _step(1)
	await _shot("11c_big_room_debug")
	# 小地图: 每个房间都去过一遍, 再回到起点房
	for c in d.layout.cells:
		d.jump_to(c)
		await _step(2)
	d.jump_to(d.layout.start_cell)
	battle.debug_draw = false
	await _step(4)
	await _shot("11d_minimap_explored")
	await _drop(main)

	# 11e~11f. 按房间大小刷怪: 最大的地牢里单元数最多的普通房间。房间的怪物值 = 100 x 单元数, 所以大房间里的怪比小房间多得多
	# (清版 / 调试绘制: 看得出怪都不挤在门的落点上)
	main = await _spawn()
	game = _game(main)
	battle = main.get_node("Battle")
	var largest := WorldDB.dungeon("ancient_ruins")
	d = await _enter_dungeon(main, largest, _layout(largest))
	d.jump_to(_crowded_room(d))
	await _step(70)
	_pacify(main)
	# 房间比一屏大: 人物站到房间正中, 镜头缩到正好装下整个房间, 怪一起拍全
	_move_to(d, d.room.center)
	d.camera.zoom = Vector2.ONE / float(maxi(d.room.plan.size.x, d.room.plan.size.y))
	battle.debug_draw = false
	await _step(4)
	await _shot("11e_big_room_crowd")
	battle.debug_draw = true
	await _step(1)
	await _shot("11f_big_room_crowd_debug")
	d.camera.zoom = Vector2.ONE
	await _drop(main)

	# 14. 切换房间途中: 镜头朝行进方向滑动, 两个房间各占半屏
	main = await _spawn()
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	game = _game(main)
	player = game.player
	var start := d.layout.start_cell
	var dir := -1
	for cand: int in DungeonLayout.DIRS:
		if dir < 0 and d.layout.has_door(start, cand):
			dir = cand
	# 玩家站在这扇门的落点上, 朝门里走
	player.global_position = d.room.arena.door_arrival(dir)
	Input.action_press(DIR_ACTION[dir])
	for i in 60:
		await _step(1)
		if d.transitioning:
			break
	await _step(4)
	await _shot("14_room_slide")
	Input.action_release(DIR_ACTION[dir])
	await _step(30)
	await _drop(main)

	# 15. Boss 房
	main = await _spawn()
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	d.jump_to(d.layout.boss_cell)
	await _step(40)
	await _shot("15_boss_room")
	# Boss 房 3 x 2(3840 x 1440), 一屏看不全: 镜头缩到一半, 人物站在房间正中
	d.camera.zoom = Vector2(0.5, 0.5)
	_move_to(d, d.room.center)
	await _step(4)
	await _shot("15b_boss_room_whole")
	d.camera.zoom = Vector2.ONE
	# 15c. Boss 的大血条: 出场横幅淡掉之后, 底部一排的上面是 Boss 的生命条(怪物表的 hp_bars = 3 层, 一层一种颜色, 上面几层先掉;
	#      剩 240 / 480: 最下面一层满、中间一层一半、最上面一层空)。Boss 头顶也有它的名字和条
	_pacify(main)
	var boss_mon: Monster = d.room.monsters[0]
	boss_mon.hp = 240
	# 人物站在房间正中, Boss 在人物斜前方的一格: Boss 个子高, 和人物同格的话它的头顶的信息会被右上的面板挡住
	var mid: Vector2 = d.room.center
	boss_mon.global_position = mid + Vector2(-80.0, 165.0)
	_move_to(d, mid + Vector2(-290.0, 0.0))
	_game(main).player.facing = 1
	main.get_node("Battle").debug_draw = false
	await _step(170)   # 等出场横幅淡掉
	await _shot("15c_boss_bar")
	main.get_node("Battle").debug_draw = true
	# 16. 通关: 清空 Boss 房 -> 通关横幅(只报 2 秒多)和结算画面(这一趟的用时 / 经验 / 升了几级 / 捡起来的战利品, 再打一次 / 选择地下城 / 回城)。
	#      用拍掉落用的掉落表(Boss 必掉几样, 见 _capture_drop_tables), 再把地上的东西捡起来, 战利品列表里才有东西
	_capture_drop_tables()
	_kill_all(main)
	await _step(40)   # 等掉落物落地
	_pick_up_loot(main)
	await _step(46)   # 等捡东西时报的名字飘走(横幅还在)
	await _shot("16_dungeon_clear")
	# 16b. 通关以后再开着物品栏窗口: 结算画面压在它上面(弹出来的时候提到最前)
	await _press("toggle_inventory")
	await _mouse_move(Vector2(200.0, 40.0))
	await _step(6)
	await _shot("16b_results_over_windows")
	DropDB._reset()
	DropDB.ensure_loaded()
	await _drop(main)

	# 15d. 精英房: 固定 1 只精英排最前面(绿名、更大的条, 一直显示; thunder_ruins 没写 elite_count), 后面是照普通房间取的小怪(白名),
	#      进房间时屏幕中央报一下精英的名字; 人物砍中它, 底部的大血条跟着它(ELITE / 等级 / 名字 / 现在 / 上限)。
	#      两个精英的精英房见 15e(_capture_spawn_layout)
	main = await _spawn()
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	var elite_cell := d.layout.start_cell
	for c in d.layout.cells:
		if d.layout.room(c).kind == RoomDef.Kind.ELITE:
			elite_cell = c
	d.jump_to(elite_cell)
	await _step(2)
	_pacify(main)
	var elite_mon: Monster = d.room.monsters[0]
	# 两个并排站在靠近后墙的一格上(同 15c): 头顶的名字落在横幅的下面
	var e_top: float = d.room.frame().position.y
	_move_to(d, Vector2(d.room.center.x - 110.0, e_top + 560.0))
	_game(main).player.facing = 1
	elite_mon.global_position = Vector2(d.room.center.x + 10.0, e_top + 560.0)
	main.get_node("Battle").debug_draw = false
	await _step(3)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(14)   # 判定生效, 食人魔挨了一下: 伤害飘字 + 大血条
	await _shot("15d_elite_room")
	await _step(60)
	await _drop(main)

	# 17. 地上的范围碰到受击圆(任务 64 之前是"同格"): 判定框 + 包围盒 + 伤害飘字
	main = await _spawn_single()
	player = _game(main).player
	slime = _spawn_monster(main, "slime", Vector2(470, 416))
	player.global_position = Vector2(400, 416)
	player.facing = 1
	slime.facing = -1
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(10)   # 剑伸出去的那一帧, 判定框生效中, 已经命中
	await _shot("17_same_lane_hit")
	await _drop(main)

	# 17b~17c. 普通攻击连击: 连按 J, 攻击中按下的键缓冲着, 判定一结束就接下一段。
	#     17b 是第二段(反手斩), 17c 是第三段(挑击, 食人魔被挑飞); 左上角的说明里多了连击和指令两行
	main = await _spawn_single()
	player = _game(main).player
	main.get_node("Battle").debug_draw = false
	ogre = _spawn_monster_at(main, "ogre", Vector2(470, 416), 2000)
	player.global_position = Vector2(400, 416)
	player.facing = 1
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(4)
	Input.action_press("attack")   # 第一段还没播完: 缓冲着, 到了 cancel_from(0.22 秒)接第二段
	await _step(1)
	Input.action_release("attack")
	# 第一段第 6 帧命中, 顿帧 4 帧, 第 18 帧接第二段; 再过 7 帧是第二段的判定生效中
	await _step(18)
	await _shot("17b_combo_hit2")
	Input.action_press("attack")   # 同样接着第三段
	await _step(1)
	Input.action_release("attack")
	# 第二段第 34 帧开始, 第 40 帧命中并把食人魔挑飞, 顿帧 5 帧; 到第 56 帧它已经离地四五十像素
	await _step(30)
	await _shot("17c_combo_hit3")
	await _step(60)
	await _drop(main)

	# 17d. 强制取消(DNF 的"强制"): 震地波学了强制(技能树里的 force_shockwave), 普攻第一段还在挥的时候按了技能键,
	#     先缓冲着; 这一段的判定一结束(cancel_from)就作废剩下的动作、同一帧换成震地波。技能栏 Q 格盖着冷却
	main = await _spawn_single()
	player = _game(main).player
	skills_ui = main.get_node("SkillUI")
	main.get_node("Battle").debug_draw = false
	player.level = 30
	player.skills.add_sp(600)   # 升龙斩 3 级 + 三连斩 5 级 + 震地波 3 级 + 强制: 一共 290 SP
	for id in ["rising_slash", "triple_slash", "shockwave"]:
		_learn(player, id, 5 if id == "triple_slash" else 3)
	player.skills.learn("force_shockwave", player.level)
	player.skills.set_slot(0, "shockwave")
	player.mp = float(player.max_mp)
	_spawn_monster_at(main, "ogre", Vector2(480, 416), 2000)
	player.global_position = Vector2(400, 416)
	player.facing = 1
	await _step(76)   # 等 "SP +600" 飘走
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(4)
	Input.action_press("skill_1")   # 第一段还在挥: 缓冲
	await _step(1)
	Input.action_release("skill_1")
	# 第一段第 6 帧命中, 顿帧 4 帧, 第 18 帧接震地波; 震地波的判定在 0.20 ~ 0.32 秒, 第 30 帧打到食人魔, 顿帧 5 帧。第 36 帧拍
	await _step(29)
	await _shot("17d_force_cancel")
	await _step(80)
	await _drop(main)

	# 17e. 霸体: 食人魔首领一直霸体(怪物表的 armor)。连击第三段的挑飞打在它身上: 照样掉血, 但它不飞、不退、不进受击状态,
	#     闪的是黄色(平时闪白), 身上泛着一层黄光。开着调试绘制: 包围盒外面套着一圈黄框
	main = await _spawn_single()
	player = _game(main).player
	# Boss 个子高(头顶的信息在脚底上方约 260 像素): 两个都站在最前面的一格, 信息才落在左上说明面板的下面
	boss_mon = _spawn_monster_at(main, "ogre_boss", Vector2(480, 575), 2000)
	player.global_position = Vector2(400, 575)
	player.facing = 1
	await _step(4)
	player.start_attack(player.basic_combo[2])   # 直接打第三段(挑飞): 0.1 秒后判定生效
	await _step(9)                               # 命中后第 3 帧: 人物顿帧着(挑击的姿势), Boss 正闪着黄
	await _shot("17e_super_armor_boss")
	await _step(80)
	await _drop(main)

	# 17f. 倒地(和 DNF 一样): 连击第三段把食人魔挑飞, 落地之后它躺在地上(倒地动画), 躺够 0.8 秒才起身
	main = await _spawn_single()
	player = _game(main).player
	main.get_node("Battle").debug_draw = false
	ogre = _spawn_monster_at(main, "ogre", Vector2(630, 416), 2000)
	player.global_position = Vector2(560, 416)
	player.facing = 1
	await _step(4)
	player.start_attack(player.basic_combo[2])   # 直接打第三段(挑飞): 飞约 0.5 秒后落地
	await _until(func() -> bool: return ogre.state == Entity.State.DOWN, 120)
	await _step(12)                              # 躺了一小会儿, 顿帧也过去了
	await _shot("17f_knockdown")
	await _step(60)
	await _drop(main)

	# 17g~17h. 人物被打倒 / 起身无敌: 食人魔的棒子把人物挑飞, 落地之后躺在地上, 右上角的状态面板写着 (downed);
	#     躺够了起身, 这期间无敌: 人物半透明地闪、包围盒外面套着白框(调试绘制), 食人魔的棒子正好压在身上也不算命中
	main = await _spawn_single()
	player = _game(main).player
	ogre = _spawn_monster(main, "ogre", Vector2(720, 416))      # 这个房间的障碍在左半边(调试绘制里那两块), 摆在右边
	ogre.facing = -1
	player.global_position = Vector2(640, 416)
	player.facing = 1
	await _step(4)
	ogre.start_attack(ogre.attack)
	await _until(func() -> bool: return player.state == Entity.State.DOWN, 120)
	await _step(10)
	await _shot("17g_player_down")
	# 还有 13 帧起身: 棒子的判定在第 16 ~ 25 帧生效, 人物已经开始起来了(起身一共 24 帧)。人物被推开了, 先把食人魔挪回它面前
	await _until(func() -> bool: return player.hurt_timer <= 0.22, 60)
	ogre.global_position = Vector2(player.global_position.x + 80.0, 416)
	ogre.facing = -1
	ogre.start_attack(ogre.attack)
	await _until(func() -> bool: return player.state == Entity.State.GET_UP, 40)
	await _step(4)
	await _shot("17h_get_up_invincible")
	await _step(60)
	await _drop(main)

	# 17i~17k. 暴击 / Miss / 回避(和 DNF 一样):
	#     17i 暴击: 人物的物理暴击率拉满, 一剑砍在食人魔身上——数字更大更橙, 上面一行 CRITICAL
	#     17j Miss: 幻影史莱姆的回避率拉满, 剑扫过它身上却落空(灰色的 Miss, 状态面板记着 Missed 1; 调试绘制: 灰色的叉 + MISS)
	#     17k 回避: 人物的回避率拉满, 史莱姆咬了个空(绿色的 Miss, dodged 1)
	main = await _spawn_single()
	player = _game(main).player
	main.get_node("Battle").debug_draw = false
	ogre = _spawn_monster_at(main, "ogre", Vector2(470, 480), 2000)   # 站在靠前的一格: 飘字落在说明面板的下面
	player.global_position = Vector2(400, 480)
	player.facing = 1
	player.crit_rate = 100.0
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	# 第 7 帧命中(必是暴击), 顿帧 4 帧; 再过几帧飘字升起来的时候截图
	await _step(11)
	await _shot("17i_critical")
	await _step(40)
	await _drop(main)

	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	slime = _spawn_monster(main, "mirage_slime", Vector2(470, 416))
	slime.evasion = 1000.0
	player.global_position = Vector2(400, 416)
	player.facing = 1
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(11)   # 判定已经碰到它, 落空了
	await _shot("17j_miss")
	await _step(40)
	await _drop(main)

	main = await _spawn_single()
	player = _game(main).player
	main.get_node("Battle").debug_draw = false
	slime = _spawn_monster(main, "slime", Vector2(455, 416))
	slime.facing = -1
	player.global_position = Vector2(400, 416)
	player.evasion = 1000.0
	await _step(4)
	slime.start_attack(slime.attack)
	await _step(9)    # 第 6 帧判定生效: 人物躲开了
	await _shot("17k_dodge")
	await _step(30)
	await _drop(main)

	# 17l~17n. 冲刺 / 跑攻(和 DNF 一样): 地面上双击并按住方向键 = 冲刺, 冲刺中按攻击键 = 跑攻, 按跳跃键 = 前冲跳跃。
	#     17l 冲刺: 人物跑起来(冲刺的循环动画), 右上角的状态面板写着 (dashing), 左上角说明的连击那一行后面写着跑攻(开着调试绘制)
	#     17m 跑攻: 冲刺中按 J, 往前一记斩打在食人魔身上(伤害飘字)
	#     17n 前冲跳跃: 冲刺中按空格, 人在空中(调试绘制: 脚底到身体的连线写着高度), 落地还按着就接着跑
	#       (站在靠前的格子上: 冲刺的姿势 / 飘字落在左上说明面板的下面, 前冲跳跃跳到空中也不被上面两块面板挡住)
	main = await _spawn_single()
	player = _game(main).player
	player.global_position = Vector2(360, 448)
	player.facing = 1
	await _step(4)
	await _double_tap("move_right")
	await _step(7)    # 冲刺中: 大步子的一帧
	await _shot("17l_dash")
	Input.action_release("move_right")
	await _step(4)
	# 17n: 双击起跑之后按空格: 前冲跳跃, 人在空中(离地 95 像素)
	player.global_position = Vector2(700, 576)
	player.facing = 1
	await _step(2)
	await _double_tap("move_right")
	Input.action_press("jump")
	await _step(14)
	Input.action_release("jump")
	await _shot("17n_dash_jump")
	await _step(70)
	await _drop(main)

	# 17m: 跑攻
	main = await _spawn_single()
	player = _game(main).player
	main.get_node("Battle").debug_draw = false
	ogre = _spawn_monster_at(main, "ogre", Vector2(520, 480), 2000)
	player.global_position = Vector2(400, 480)
	player.facing = 1
	await _step(4)
	await _double_tap("move_right")
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	# 跑攻第 6 帧命中, 顿帧 4 帧; 再过几帧剑抡到身前(动作第 2 帧), 飘字刚升起来的时候截图
	await _step(10)
	await _shot("17m_dash_attack")
	await _step(70)
	await _drop(main)

	# 17o ~ 17t. 近身判定 = 放出去的一个不动的判定区(Strike), 出招中身体的包围盒不变
	await _capture_strike()

	# 18. 跳跃躲开低位攻击: 包围盒随精灵升高, 史莱姆的咬击打空
	main = await _spawn_single()
	player = _game(main).player
	slime = _spawn_monster(main, "slime", Vector2(455, 416))
	player.global_position = Vector2(400, 416)
	slime.facing = -1
	await _step(4)
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(9)
	slime.start_attack(slime.attack)
	await _step(7)
	await _shot("18_jump_over_low_attack")
	await _drop(main)

	# 19. 纵深上够不着: 剑扫过食人魔的精灵, 但它的受击圆(半径 60.5)没碰到刀在地上的范围(半格 32) -> 不命中(灰色标记 Y MISS)。
	#     任务 64 之前是"异格穿透"(隔一格就不打); 现在隔着格线 54 像素也打得着(78c), 要隔到 92.5 以外(这里 96)
	main = await _spawn_single()
	player = _game(main).player
	ogre = _spawn_monster(main, "ogre", Vector2(470, 512))   # 隔 96 像素
	player.global_position = Vector2(400, 416)
	player.facing = 1
	ogre.facing = -1
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(10)
	await _shot("19_other_lane_miss")
	await _drop(main)

	# 20. 关闭调试绘制的正常画面, 玩家朝左(检查翻转后包围盒仍然贴着精灵)
	main = await _spawn_single()
	player = _game(main).player
	slime = _spawn_monster(main, "slime", Vector2(760, 480))
	_spawn_monster(main, "ogre", Vector2(900, 560))
	_spawn_monster(main, "ogre", Vector2(1100, 576))
	player.global_position = Vector2(640, 480)
	slime.facing = -1
	main.get_node("Battle").debug_draw = false
	await _step(4)
	Input.action_press("move_left")
	await _step(12)
	Input.action_release("move_left")
	await _shot("20_clean_facing_left")
	main.get_node("Battle").debug_draw = true
	await _step(1)
	await _shot("21_debug_facing_left")
	await _drop(main)

	# 22. 地形卡位: 斜着撞向石块, 纵深那一轴被挡住, 横向那一轴沿边缘继续滑动
	main = await _spawn_single()
	player = _game(main).player
	var block := Obstacle.new()
	block.size = Vector2(96, 48)
	block.block_height = 56.0
	block.position = Vector2(584, 520)
	_dungeon(main).room.world.add_child(block)
	player.global_position = Vector2(620, 470)
	await _step(4)
	Input.action_press("move_right")
	Input.action_press("move_down")
	await _step(14)
	Input.action_release("move_right")
	Input.action_release("move_down")
	await _shot("22_terrain_slide")
	await _drop(main)

	# 23. 分格方式: 按固定格高 64px -> 自动分成 4 格
	main = await _spawn_single()
	main.get_node("Battle").debug_draw = false
	var arena: Arena = _dungeon(main).room.arena
	arena.lane_mode = Arena.LaneMode.FIXED_HEIGHT
	arena.lane_height = 64.0
	await _step(4)
	await _shot("23_lanes_by_size")
	await _drop(main)

	# 24. 城镇, 物品栏关着: 底部一排是 快捷栏(左) | 生命值 / 法力值 / 特殊能力条(中) | 技能栏(右), 第 1 格放着小 HP 药水, 说明里写着 I 和数字键
	main = await _spawn()
	game = _game(main)
	battle = main.get_node("Battle")
	player = game.player
	var items = main.get_node("ItemUI")
	var ui_at := func(ref: Inventory.Ref) -> Vector2:
		return items.slot_view(ref).get_global_rect().get_center()
	battle.debug_draw = false
	await _step(130)   # 等地名横幅淡掉
	await _shot("24_quick_bar")
	# 25. 物品栏开着, 鼠标停在铁剑上: 纸娃娃(部位格围着人物)、物品栏的分页和格子、提示框
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(ui_at.call(Inventory.Ref.bag("equipment", 0)))
	await _shot("25_inventory_tooltip")
	# 26. 左键拿起铁剑, 鼠标移到武器格上还没点: 手里的物品跟着鼠标走, 来源格变暗
	await _mouse_click(ui_at.call(Inventory.Ref.bag("equipment", 0)))
	await _mouse_move(ui_at.call(Inventory.Ref.equip("weapon")))
	await _shot("26_inventory_held")
	await _mouse_click(ui_at.call(Inventory.Ref.bag("equipment", 0)))   # 点回来源格: 收回
	# 27. 消耗品页 + 快捷栏的冷却: 掉了一半血, 按 1 喝药
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())
	player.hp = 50
	await _press("quick_1")
	await _mouse_move(ui_at.call(Inventory.Ref.quick(0)))
	await _shot("27_inventory_consumables")
	await _drop(main)

	# 24b. 底部一排(和 DNF 一样): 快捷栏 | 生命值 / 法力值 / 斗气 | 技能栏。掉了一截血、用掉一截蓝, 斗气攒到 60:
	#      技能栏上放着斗气爆发(要 50 斗气), 攒够了是亮的
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	skills_ui = main.get_node("SkillUI")
	battle.debug_draw = false
	player.level = 20
	player.skills.add_sp(1000)
	for step: Array in [["rising_slash", 3], ["triple_slash", 3], ["charge_strike", 1], ["war_cry", 1], ["aura_burst", 1]]:
		_learn(player, step[0], int(step[1]))
	var in_row := ["rising_slash", "triple_slash", "charge_strike", "war_cry", "aura_burst"]
	for i in in_row.size():
		player.skills.set_slot(i, in_row[i])
	player.hp = int(player.max_hp * 0.55)
	player.mp = float(player.max_mp) * 0.4
	player.gain_special(60.0)
	player.global_position = Vector2(430.0, 500.0)   # 站偏左一点: 24c 里头上的飘字不被提示框盖住
	await _step(130)   # 等地名横幅淡掉
	await _shot("24b_bottom_row")
	# 24c. 斗气只剩 20: 斗气爆发的格子变暗, 按 G 放不出来(头上飘着原因); 鼠标停在它上面, 提示框里写着斗气的消耗
	player.special = 20.0
	await _press("skill_5")
	await _mouse_move(skills_ui.bar_slot(4).get_global_rect().get_center())
	await _shot("24c_special_cost")
	await _drop(main)
	# 24d. 没有特殊能力的职业(职业表里把每一档的 special 去掉): 底部正中只有生命值 / 法力值两条
	var no_special: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JobDB.PATH))
	for job: Dictionary in no_special["classes"]:
		job.erase("special")
	JobDB._reset()
	JobDB._parse(no_special)
	JobDB._loaded = true
	main = await _spawn()
	main.get_node("Battle").debug_draw = false
	await _step(130)
	await _shot("24d_no_special")
	JobDB._reset()
	JobDB.ensure_loaded()
	await _drop(main)

	# 24e. 商店(和 DNF 的 NPC 物品店一样): 南街的商人旁边(头顶亮着 X 键帽)按 X 打开杂货铺 -> "买"的一页: 货物一行一件(图标 / 名字 / 单价),
	#      标题右边是身上的金币; 人物没锁, 说明面板里写着 X 也能开商店
	# 24f. "卖"的一页: 物品栏 / 快捷栏里的东西一行一格(整堆能卖多少, 穿在身上的不列); 货单比窗口长, 用滚轮滚下来一截;
	#      鼠标停在史莱姆果冻上 -> 提示框里是它的说明、在这里的卖价和操作
	# 24g. 卖稀有及以上的东西先问一句(确认框压在窗口上)
	# 24h. "回购"的一页: 刚卖出去的东西按卖出去时的价钱买回来, 状态行还写着上一笔
	# 24i. 西巷的铁匠开的是铁匠铺(货多, 一次只露 6 行)
	# 24j. 从物品栏窗口里把一件东西拖到商店窗口上(还没松开): 松开 = 卖给这家商店
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	items = main.get_node("ItemUI")
	var shop_ui: ShopUI = main.get_node("ShopUI")
	battle.debug_draw = false
	town = game.place as PlaceMap
	var south: Place = town.place_at(Vector2i(0, 1))
	town.jump_to(south.cell)
	await _step(130)   # 等地名横幅淡掉
	var merchant := _npc_of(south, "Merchant")
	player.inventory.add_gold(2345)
	player.inventory.add(ItemDB.item("slime_jelly"), 12)
	player.inventory.add(ItemDB.item("ogre_tusk"), 3)
	player.global_position = merchant.global_position + Vector2(-70.0, 40.0)
	player.facing = 1
	await _step(6)
	await _open_shop_by_talk(main)   # 在店员旁边按 X 开杂货铺
	await _shot("24e_shop_buy")
	await _mouse_click(shop_ui.tab_button(1).get_global_rect().get_center())
	await _step(2)
	var jelly := 0
	for i in shop_ui.row_count():
		if shop_ui.row(i).def.id == "slime_jelly":
			jelly = i
	await _scroll_shop_row(shop_ui, jelly)
	await _step(2)
	await _mouse_move(shop_ui.row(jelly).get_global_rect().get_center())
	await _step(2)
	await _shot("24f_shop_sell")
	# 24k. 鼠标停在货单露出来的最后一行上: 提示框往下放会压到窗口带的底边(616), 翻到鼠标上面
	var last_row := 0
	for i in shop_ui.row_count():
		if shop_ui._scroll.get_global_rect().encloses(shop_ui.row(i).get_global_rect()):
			last_row = i
	await _mouse_move(shop_ui.row(last_row).get_global_rect().get_center())
	await _step(2)
	await _shot("24k_shop_tooltip_above")
	await _mouse_click(shop_ui.row(jelly).get_global_rect().get_center())   # 果冻是普通的: 直接卖掉
	await _step(2)
	var boots := 0
	for i in shop_ui.row_count():
		if shop_ui.row(i).def.id == "swift_boots":
			boots = i
	await _scroll_shop_row(shop_ui, boots)
	await _mouse_click(shop_ui.row(boots).get_global_rect().get_center())   # 稀有的靴子: 先问一句
	await _step(2)
	await _shot("24g_shop_sell_confirm")
	await _mouse_click(shop_ui.confirm_yes().get_global_rect().get_center())
	await _mouse_click(shop_ui.tab_button(2).get_global_rect().get_center())
	await _step(2)
	await _shot("24h_shop_buyback")
	await _mouse_click(shop_ui.tab_button(0).get_global_rect().get_center())
	await _press("toggle_inventory")
	await _step(4)
	# 从物品栏里拿起铁剑(按下不松开), 拖到商店窗口上
	var over: Vector2 = shop_ui.window().get_global_rect().position + Vector2(240.0, 90.0)
	var sword_at: Vector2 = items.slot_view(Inventory.Ref.bag("equipment", 0)).get_global_rect().get_center()
	await _mouse_move(sword_at)
	await _mouse_down(sword_at)
	await _mouse_move(over)
	await _shot("24j_shop_drag")
	await _mouse_up(over)
	await _drop(main)
	# 24i. 西巷: 铁匠开的铁匠铺
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	town = game.place as PlaceMap
	shop_ui = main.get_node("ShopUI")
	battle.debug_draw = false
	var lane: Place = town.place_at(Vector2i(-1, 0))
	town.jump_to(lane.cell)
	await _step(130)   # 等地名横幅淡掉
	var smith := _npc_of(lane, "Blacksmith")
	player.global_position = smith.global_position + Vector2(60.0, 45.0)
	player.facing = -1
	await _step(6)
	await _open_shop_by_talk(main)
	await _shot("24i_forge")
	await _drop(main)

	# 28. 地城里关着物品栏: 右上角是状态面板(分格 / 命中统计 / 命中规则 + 小地图), 底部是那一排
	# 29. 地城里开着物品栏: 和左上角的说明面板、底部的一排互不遮挡(游戏不停, 怪照常过来)
	main = await _spawn()
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	d.jump_to(_monster_room(d))
	await _step(70)
	main.get_node("Battle").debug_draw = false
	await _shot("28_dungeon_quick_bar")
	items = main.get_node("ItemUI")
	await _press("toggle_inventory")
	await _step(4)
	# 上面的 ui_at 还指着上一场(已经释放)的界面, 这里直接量
	await _mouse_move(items.slot_view(Inventory.Ref.equip("top")).get_global_rect().get_center())
	await _shot("29_dungeon_inventory")
	await _drop(main)

	# 30. 掉落: 清空一个有怪物的房间, 掉落物从怪物脚底弹出来、散开, 名字是稀有度的颜色(刚落地不久)
	# 31. 走到一件掉落物旁边: 脚下高亮 + 头顶的 X 键帽
	_capture_drop_tables()
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	d.jump_to(_monster_room(d))
	await _step(70)
	_pacify(main)
	battle.debug_draw = false
	_kill_all(main)
	await _step(12)
	await _shot("30_loot_scatter")
	await _step(45)
	var lying := _ground(main)
	_move_to(d, lying[0].global_position + Vector2(-30.0, 0.0))
	player.facing = 1
	await _step(4)
	await _shot("31_loot_highlight")
	# 30b. 怪物掉的金币: 地上是一小堆金币, 写着多少; 走过去(不用按键)自动捡
	# 30c. 捡起来的那一刻金币堆的位置飘 "+N G"
	await _step(90)   # 上一张站在掉落物旁边时顺手捡过一堆, 等那声 "+N G" 飘走
	var gold_room: Room = _dungeon(main).room
	var piles := _piles(main)
	if piles.is_empty():
		# 怪掉的金币在这几张里还是全局随机数(30d 拍完、30e 之前才固定种子): 一朵都不掉、或者仅有的那一堆又被上一张站在掉落物旁边的人物顺手捡了的时候补摆一堆。
		# 不补的话下面 piles[0] 越界, 协程就地断掉、进程也不退出(要等到超时)
		GroundGold.place(gold_room.world, gold_room.arena, player.global_position + Vector2(80.0, 0.0), 25)
		piles = _piles(main)
	# 站在离堆 240 的地方(堆在哪半边就站它的另一边): 金币是走进拾取范围(Player.PICKUP_RANGE, 192 x 110)自动捡的, 站 80 处的话这 4 帧里就顺手捡了,
	# 30b 拍不到"地上是一小堆金币"(范围是按人物 288 高放大过的, 以前站 80 还在外面——那之后这张一直是捡起来的样子)
	var pile_at: Vector2 = piles[0].landing_point()
	var from_left := pile_at.x >= gold_room.to_global(Vector2(640.0, 0.0)).x
	var step_key := "move_right" if from_left else "move_left"
	_move_to(d, pile_at + Vector2(-240.0 if from_left else 240.0, 0.0))
	player.velocity = Vector2.ZERO
	player.facing = 1 if from_left else -1
	await _step(4)
	await _shot("30b_gold_ground")
	Input.action_press(step_key)
	for i in 60:
		await _step(1)
		if not is_instance_valid(piles[0]) or piles[0].is_queued_for_deletion():
			break
	Input.action_release(step_key)
	await _step(3)
	await _shot("30c_gold_pickup")
	await _drop(main)

	# 30d. 可破坏物(单房间): 木箱 / 罐子 / 木桶 / 石头站成一排, 木箱挨过一下、还没碎(身上一道裂纹); 骨堆不挡路、摊在地上
	# 30e. 人物一招扫过去(判定框比普攻长): 罐子 / 木桶 / 木箱碎了 - 碎片飞起来、掉落从它们脚底弹出来; 石头要 3 下, 挨了一下只剩裂纹
	# 30f. 落定之后: 地上掉的东西(金币堆 / 果冻 / 铁块 / 药水)
	# 30g. 开着调试绘制: 剩下的石头的受击框(粉色, 写着还剩几下)
	# 30h / 30i. 按地牢的配置摆的(forest_trail 的一个普通房间, 缩小镜头看全貌): 和障碍一样让开门口和怪物的堆(30i 开着调试绘制:
	#       粉色的框 = 可破坏物的受击框, 写着还剩几下)
	_capture_drop_tables()
	main = await _spawn_single()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.global_position = _dungeon(main).room.to_global(Vector2(420.0, 416.0))
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(4)
	var crate := _put_breakable(main, "crate", Vector2(480.0, 416.0))
	_put_breakable(main, "pot", Vector2(540.0, 416.0))
	_put_breakable(main, "barrel", Vector2(600.0, 416.0))
	_put_breakable(main, "boulder", Vector2(700.0, 416.0))
	_put_breakable(main, "bone_pile", Vector2(520.0, 520.0))
	_put_breakable(main, "pot", Vector2(610.0, 500.0))
	await _step(2)
	crate.take_hit(player)   # 挨过一下: 只裂不碎
	await _step(8)            # 闪的那一下过去
	await _shot("30d_breakables")
	seed(2024)                # 掉落在哪儿是全局随机数: 从这里起固定下来
	player.start_attack(AttackDef.make({"damage": 1, "duration": 0.5, "active_from": 0.05, "active_to": 0.1, "box": Rect2(0.0, 0.0, 330.0, 60.0),
		"hitstop": 0.06, "stun": 0.0, "knockback": 0.0, "lunge": 0.0}))
	await _step(6)            # 第 3 帧判定: 碎片还在飞、掉落刚弹出来
	await _shot("30e_breakables_smashed")
	await _step(90)
	await _shot("30f_breakables_loot")
	battle.debug_draw = true
	await _step(2)
	await _shot("30g_breakables_debug")
	DropDB._reset()
	DropDB.ensure_loaded()
	await _drop(main)
	# 地牢的配置说摆哪些(forest_trail): 取普通房间里摆得最多的那一间
	main = await _spawn()
	game = _game(main)
	battle = main.get_node("Battle")
	var woods := WorldDB.dungeon("forest_trail")
	d = await _enter_dungeon(main, woods, _layout(woods))
	var best_cell := d.layout.start_cell
	var best_n := -1
	for c in d.layout.cells:
		if d.layout.room(c).kind == RoomDef.Kind.NORMAL:
			d.jump_to(c)
			await _step(2)
			if d.room.breakables.size() > best_n:
				best_n = d.room.breakables.size()
				best_cell = c
	d.jump_to(best_cell)
	_pin_random(7430)   # 任务 74 起怪去站位的路上会撞到地上的可破坏物(右上那只史莱姆顶着陶花盆的角), "卡住就绕一下"往哪边绕是随机的: 从这里起固定下来, 这两张才两遍拍得一样
	await _step(130)   # 等进门时的横幅淡掉
	_pacify(main)
	# 房间可能比一屏大: 人物站到房间正中, 镜头缩到正好装下整个房间(和 11e 一样)
	player = game.player
	_move_to(d, d.room.center)
	d.camera.zoom = Vector2.ONE / float(maxi(d.room.plan.size.x, d.room.plan.size.y))
	battle.debug_draw = false
	await _step(4)
	await _shot("30h_breakables_room")
	battle.debug_draw = true
	await _step(1)
	await _shot("30i_breakables_room_debug")
	d.camera.zoom = Vector2.ONE
	await _drop(main)

	# 32. Boss 房清场: 史诗 / 传说掉落物脚下的光柱(DNF 的"闪光")
	main = await _spawn()
	battle = main.get_node("Battle")
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	d.jump_to(d.layout.boss_cell)
	await _step(40)
	_pacify(main)
	battle.debug_draw = false
	# Boss 挪到人物斜下方再杀: 掉落物散在它脚下, 光柱(往上 210 像素)不会被底部那一排挡住
	d.room.monsters[0].global_position = _game(main).player.global_position + Vector2(-40.0, 190.0)
	_kill_all(main)
	await _step(70)
	main.get_node("HUD").hide_banner()
	main.get_node("ClearUI").hide_results()   # 这一张只看地上的光柱
	await _shot("32_loot_beam")
	DropDB._reset()
	DropDB.ensure_loaded()
	await _drop(main)

	# 33. 丢弃确认框: 物品栏开着, 把疾行之靴(稀有)拖出窗口 -> 先问一句
	# 34. 点 Drop: 靴子落在脚前的地上(名字是稀有的紫色), 走过去高亮 + X 键帽
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	items = main.get_node("ItemUI")
	battle.debug_draw = false
	await _step(130)   # 等地名横幅淡掉
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_click(items.slot_view(Inventory.Ref.bag("equipment", 1)).get_global_rect().get_center())
	await _mouse_click(OUTSIDE)
	await _step(2)
	await _shot("33_drop_confirm")
	await _mouse_click(_find_button(items, "Drop").get_global_rect().get_center())
	await _press("toggle_inventory")   # 关上窗口, 不然会挡住站在下面的玩家
	await _step(45)
	for node in player.get_parent().get_children():
		if node is GroundItem:
			player.global_position = node.global_position + Vector2(-30.0, 0.0)
	await _step(4)
	await _shot("34_town_dropped")
	await _drop(main)

	# 35. 技能窗口(城镇): 开局的 35 SP 学了升龙斩和战吼, 放进技能栏前两格; 鼠标停在升龙斩上:
	#     提示框里是 1 级的数值和括号里 2 级的; 树里能学的(基础精通)闪金边, 等级不够的写着 Lv.5 / Lv.15
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	skills_ui = main.get_node("SkillUI")
	battle.debug_draw = false
	await _step(130)   # 等地名横幅淡掉
	player.skills.learn("rising_slash", 1)
	player.skills.learn("war_cry", 1)
	player.skills.set_slot(0, "rising_slash")
	player.skills.set_slot(1, "war_cry")
	await _press("toggle_skills")
	await _step(6)
	await _mouse_move(skills_ui.tree_slot("rising_slash").get_global_rect().get_center())
	await _shot("35_skill_window_town")
	# 35b. 技能树往下滚: 窗口里只露 4 行(320 x 240 的视口), 第 5 行要滚才看得到(滚动条在右边); 滚进来之后鼠标停在幻影分身上
	player.set_base_class("swordsman")
	await _step(2)
	skills_ui.reveal("phantom_double")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("phantom_double").get_global_rect().get_center())
	await _step(2)
	await _shot("35b_skill_tree_scrolled")
	await _drop(main)

	# 36. 地牢里等级 30、SP 很多: 技能树里学了的亮着(右下角写等级和 + / −)、能学的闪、前置没到的是 "?";
	#     鼠标停在剑术大师上(前置剑刃风暴 5 级到了是灰的, 专注没学标红)。物品栏窗口也开着: 两个窗口互不遮挡
	main = await _spawn()
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	skills_ui = main.get_node("SkillUI")
	player.level = 30
	player.skills.add_sp(1000)   # 下面这些一共要 720 SP: 给少了后面的学不了, 画面就不对了
	for id in ["rising_slash", "triple_slash", "shockwave", "war_cry"]:
		_learn(player, id, 5)
	_learn(player, "basic_mastery", 3)
	_learn(player, "blade_storm", 5)
	var on_bar := ["rising_slash", "triple_slash", "shockwave", "war_cry", "blade_storm"]
	for i in on_bar.size():
		player.skills.set_slot(i, on_bar[i])
	_pacify(main)
	battle.debug_draw = false
	await _step(70)   # 等 "SP +400" 飘走
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _step(6)
	await _mouse_move(skills_ui.tree_slot("blade_master").get_global_rect().get_center())
	await _shot("36_skill_tree_dungeon")
	# 36b. 技能树里的强制技能(震地波学到 3 级就能学): 鼠标停在它上面, 提示框里是它的类型、强制接出的是哪个技能
	player.skills.learn("force_shockwave", player.level)
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("force_shockwave").get_global_rect().get_center())
	await _shot("36b_force_skill")
	# 36c. 提示框里的"击倒"一行: 处刑不挑飞, 直接把目标放倒(挑飞的技能写的是 Launches)
	await _mouse_move(skills_ui.tree_slot("execution").get_global_rect().get_center())
	await _shot("36c_knockdown_tooltip")
	# 36d. 提示框里的"速度"一行: 波动斩写的是 "speed": "cast", 跟施放速度; 别的技能(36c 的处刑)写的是攻击速度
	await _mouse_move(skills_ui.tree_slot("wave_slash").get_global_rect().get_center())
	await _shot("36d_cast_speed_tooltip")
	# 36e. 提示框里的持续区域(灼光斩): 每一下的伤害、持续时间、间隔, 减益一行(名字、属性、持续几秒; 括号里是下一级)
	player.set_base_class("warrioress")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("searing_ground").get_global_rect().get_center())
	await _shot("36e_field_tooltip")
	# 36f. 提示框里的召唤物(幻影分身): 召唤的是谁、存在多久、同时最多几只(没有伤害和击倒)
	player.set_base_class("swordsman")
	await _step(2)
	skills_ui.reveal("phantom_double")   # 第 5 行在视口外面: 先滚进来
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("phantom_double").get_global_rect().get_center())
	await _shot("36f_summon_tooltip")
	# 36g. 空中技能(飞刃)的提示框: 多一行 Usable in the air(hangs in the air while casting)
	player.set_base_class("archer")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("flying_blade").get_global_rect().get_center())
	await _shot("36g_air_tooltip")
	# 36h / 36i. 带属性和异常状态的提示框(火焰斩: 多一行 Element, 打中了一半几率灼烧(几率 / 持续几秒 / 每秒百分之几, 括号里是下一级);
	#      霜刺: 冰冻的几率和持续几秒都随等级涨)
	player.set_base_class("warrioress")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("flame_slash").get_global_rect().get_center())
	await _shot("36h_element_tooltip")
	player.set_base_class("archer")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("frost_sting").get_global_rect().get_center())
	await _shot("36i_freeze_tooltip")
	await _drop(main)

	# 37. 放升龙斩: 橙色的弧光、史莱姆被挑飞、技能栏第 1 格盖着冷却、底部的法力值条少了一截, 斗气(打中 +4、放技能 +6)涨到 10
	main = await _spawn_single()
	game = _game(main)
	player = game.player
	skills_ui = main.get_node("SkillUI")
	main.get_node("Battle").debug_draw = false
	player.skills.learn("rising_slash", 1)
	player.skills.set_slot(0, "rising_slash")
	_spawn_monster_at(main, "slime", Vector2(720, 464), 500)
	_spawn_monster_at(main, "ogre", Vector2(760, 520), 500)
	player.global_position = Vector2(620, 464)
	player.facing = 1
	await _step(6)
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(12)   # 判定生效中: 弧光刚出来, 史莱姆已经被挑起来
	await _shot("37_cast_rising_slash")
	await _step(80)

	# 38. 增益: 战吼刚放完(脚下还有一圈光环), 物品快捷栏上方多出一个增益图标和剩余秒数;
	#     再放狂暴(战吼学到 5 级才学得了): 两个增益图标; 技能窗口开着, 鼠标停在技能栏的狂暴上(两个增益叠着的数值)
	player.level = 30
	player.skills.add_sp(300)
	_learn(player, "war_cry", 5)
	_learn(player, "frenzy", 1)
	player.skills.set_slot(1, "war_cry")
	player.skills.set_slot(2, "frenzy")
	player.mp = float(player.max_mp)
	Input.action_press("skill_2")
	await _step(1)
	Input.action_release("skill_2")
	await _step(13)   # 施放动作(0.4 秒)进行到一半: 光环还在往外扩
	await _shot("38_buff_cast")
	await _step(14)
	Input.action_press("skill_3")
	await _step(1)
	Input.action_release("skill_3")
	await _step(34)
	await _press("toggle_skills")
	await _step(6)
	await _mouse_move(skills_ui.bar_slot(2).get_global_rect().get_center())
	await _shot("38b_buff_tooltip")
	await _press("toggle_skills")
	await _drop(main)

	# 37b. 指令(搓招): 点一下 ↑ 再按 J = 升龙斩(它的指令是 ↑+attack, 技能栏上没放也能放); 左上角的说明里写着怎么搓
	main = await _spawn_single()
	game = _game(main)
	player = game.player
	main.get_node("Battle").debug_draw = false
	player.skills.learn("rising_slash", 1)
	_spawn_monster_at(main, "slime", Vector2(720, 464), 500)
	player.global_position = Vector2(620, 464)
	player.facing = 1
	await _step(6)
	Input.action_press("move_up")
	await _step(1)
	Input.action_release("move_up")
	await _step(1)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(12)   # 同 37: 判定生效中, 史莱姆被挑起来
	await _shot("37b_command_cast")
	await _step(80)
	await _drop(main)

	# 37c. 带霸体的技能(震地波, 技能表的 armor): 施放期间人物也是霸体。身后的史莱姆咬中他一下: 照样掉血, 但闪的是黄色、
	#     不硬直, 技能照常放完(震地波往两侧炸开, 史莱姆被击退)
	main = await _spawn_single()
	player = _game(main).player
	skills_ui = main.get_node("SkillUI")
	main.get_node("Battle").debug_draw = false
	player.level = 30
	player.skills.add_sp(600)
	for id in ["rising_slash", "triple_slash", "shockwave"]:
		_learn(player, id, 5 if id == "triple_slash" else 3)
	player.skills.set_slot(0, "shockwave")
	player.mp = float(player.max_mp)
	slime = _spawn_monster_at(main, "slime", Vector2(352, 416), 500)   # 人物左边, 朝右咬
	player.global_position = Vector2(400, 416)
	player.facing = 1
	await _step(76)   # 等 "SP +600" 飘走
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(3)
	slime.facing = 1
	slime.start_attack(slime.attack)   # 史莱姆的判定 0.1 ~ 0.24 秒: 第 13 帧咬中人物(闪黄, 照常施放); 震地波第 12 帧打到它
	await _step(10)
	await _shot("37c_super_armor_cast")
	await _step(80)
	await _drop(main)

	# 39. 重置确认框: 技能窗口里点了 Reset
	main = await _spawn()
	skills_ui = main.get_node("SkillUI")
	main.get_node("Battle").debug_draw = false
	await _step(130)
	await _press("toggle_skills")
	await _step(6)
	await _mouse_click(_find_button(skills_ui, "Reset").get_global_rect().get_center())
	await _step(2)
	await _shot("39_reset_confirm")
	await _drop(main)

	# 40. 多段技能(剑刃风暴)开着调试绘制: 身前身后一大块判定框(红色), 最后一段生效中, 怪物已经挨了 4 下; Q 格子在冷却
	main = await _spawn_single()
	player = _game(main).player
	player.level = 30
	player.skills.add_sp(800)   # 这几个技能的前置加剑刃风暴一共要 385 SP
	for id in ["rising_slash", "triple_slash", "shockwave"]:
		_learn(player, id, 5)
	_learn(player, "blade_storm", 1)
	player.skills.set_slot(0, "blade_storm")
	_spawn_monster_at(main, "ogre", Vector2(700, 464), 2000)
	player.global_position = Vector2(600, 464)
	player.facing = 1
	await _step(6)
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	# 剑刃风暴 5 段: 0.10 / 0.22 / 0.34 / 0.46 / 0.58 秒起各生效一下, 每命中一下攻击者顿帧 0.05 秒(攻击计时不走)。
	# 按下之后第 57 帧(= 下面的 1 + 56)是第 5 段生效中、顿帧已经过去: 红色判定框画着, 怪物已经挨了 5 下。
	# (段与段之间有 2 ~ 3 帧空档, 取在空档上就看不到判定框)
	await _step(56)
	await _shot("40_blade_storm_debug")
	await _step(90)
	await _drop(main)
	await _capture_objects()
	await _capture_monster_moves()
	await _capture_ailments()

	# 41. 人物属性窗口(城镇): 3 级、经验过半; 穿着带四维的装备(余烬之刃 +8 力量、猎手背心 +3 体力、银耳环 +3 精神)和猎鹰之戒
	#     (暴击 5 / 魔法暴击 3 / 暴击伤害 10 / 命中 4 / 回避 2 / 施放速度 5), 括号里是装备给的加成; 屏幕最底下是经验条(Lv.3, 约 60%)
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	character_ui = main.get_node("CharacterUI")
	battle.debug_draw = false
	player.level = 3
	player.exp = 52
	for id in ["ember_blade", "hunter_vest", "silver_earring", "falcon_ring"]:
		_wear(player, id)
	await _step(170)   # 等地名横幅淡掉(它淡到一半时会透在人物属性窗口后面)
	await _press("toggle_character")
	await _step(6)
	await _shot("41_character_window_town")
	# 41c. 城镇里三个窗口都开着: 人物属性窗口压着左上角说明面板的后几行 -> 这几行收起来, 面板跟着变矮;
	#      技能窗口(上沿 277)和物品栏窗口(上沿 294)都不挨着左上角的面板, 右上角的城镇小地图也没被压到
	await _press("toggle_skills")
	await _press("toggle_inventory")
	await _step(6)
	await _mouse_move(Vector2(800.0, 200.0))
	await _shot("41c_three_windows_town")
	# 41d. 抓着人物属性窗口的标题把它拖到右上角: 压到了城镇小地图的面板 -> 面板里的内容收起来; 松开之后它贴着右上角(内容变长时往下长)
	var grab: Vector2 = UiWindow.find("character").handle.get_global_rect().position + Vector2(30.0, 12.0)
	await _drag_window(grab, Vector2(560.0, -100.0))
	Input.warp_mouse(_to_window(Vector2(800.0, 200.0)))   # 真实指针跟着挪开(别停在窗口的标题上)
	await _mouse_move(Vector2(800.0, 200.0))
	await _step(4)
	await _shot("41d_window_dragged_town")
	# 右键点标题 = 回到默认摆法(记在设置文件里的那一条也抹掉, 不带进后面几张)
	await _mouse_click(UiWindow.find("character").handle.get_global_rect().position + Vector2(30.0, 12.0), MOUSE_BUTTON_RIGHT)
	await _drop(main)

	# 42. 地牢里三个窗口同时开着: 技能窗口(左, 同 36)、人物属性窗口(中: 30 级, 四维按等级长了, 穿着带四维的装备, 狂暴开着 -> 防御一行的负数是红的)、
	#      物品栏(右); 互不遮挡。鼠标停在剑术大师上(提示框盖在最上面)
	main = await _spawn()
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	skills_ui = main.get_node("SkillUI")
	character_ui = main.get_node("CharacterUI")
	player.level = 30
	player.exp = 1234
	player.skills.add_sp(1300)   # 36 那几个技能要 720 SP, 狂暴另要战吼 5 级(已在) + 30
	for id in ["rising_slash", "triple_slash", "shockwave", "war_cry"]:
		_learn(player, id, 5)
	_learn(player, "basic_mastery", 3)
	_learn(player, "blade_storm", 5)
	_learn(player, "frenzy", 1)
	for id in ["zephyr_blade", "sky_cloak", "windfire_earring"]:
		_wear(player, id)
	on_bar = ["rising_slash", "triple_slash", "shockwave", "war_cry", "blade_storm"]
	for i in on_bar.size():
		player.skills.set_slot(i, on_bar[i])
	player.skills.set_slot(5, "frenzy")
	_pacify(main)
	battle.debug_draw = false
	player.mp = float(player.max_mp)
	Input.action_press("skill_6")   # 放狂暴: 8 秒, 防御 -5
	await _step(1)
	Input.action_release("skill_6")
	await _step(70)   # 等施放动作和 "SP +N" 飘字过去
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _press("toggle_character")
	await _step(6)
	await _mouse_move(skills_ui.tree_slot("blade_master").get_global_rect().get_center())
	await _shot("42_three_windows_dungeon")
	# 42b. 抓着技能窗口的标题把它拖到另外两个窗口上面: 按在哪个窗口上哪个就提到最前(它压着另外两个);
	#      它压到了左上角说明面板的后几行和右上角状态面板的左下角 -> 那几行收起来
	await _mouse_move(Vector2(200.0, 40.0))
	var skills_win: UiWindow = UiWindow.find("skills")
	grab = skills_win.handle.get_global_rect().position + Vector2(30.0, 12.0)
	await _drag_window(grab, Vector2(400.0, -120.0))
	Input.warp_mouse(_to_window(Vector2(200.0, 40.0)))
	await _mouse_move(Vector2(200.0, 40.0))
	await _step(4)
	await _shot("42b_window_dragged_dungeon")
	await _mouse_click(skills_win.handle.get_global_rect().position + Vector2(30.0, 12.0), MOUSE_BUTTON_RIGHT)
	await _drop(main)

	# 43. 升级的瞬间: 1 级差 5 点经验, 一剑砍死一只史莱姆(1 级的史莱姆给 5 点经验) -> 2 级: 脚下金色的光环、头顶 LEVEL UP 和 SP +100,
	#     经验条从 Lv.1 跳到 Lv.2 (下一级要 70)
	main = await _spawn_single()
	game = _game(main)
	player = game.player
	main.get_node("Battle").debug_draw = false
	player.exp = CharacterDB.exp_to_next(1) - CharacterDB.monster_exp(5, 1, 1)
	_spawn_monster_at(main, "slime", Vector2(720, 464), 13)
	player.global_position = Vector2(620, 464)
	player.facing = 1
	await _step(6)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	# 普通攻击 0.1 秒(第 6 帧)起判定生效: 这一剑砍中, 史莱姆死了, 经验到手。再过几帧光环扩开、飘字升起来的时候截图
	await _step(11)
	await _shot("43_level_up")
	await _step(60)
	await _drop(main)

	# 44. 装备等级不够: 1 级的人物把鼠标停在 6 级的疾行之靴上, 提示框里红字写明要 6 级、怎么操作
	main = await _spawn()
	main.get_node("Battle").debug_draw = false
	items = main.get_node("ItemUI")
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(items.slot_view(Inventory.Ref.bag("equipment", 1)).get_global_rect().get_center())
	await _shot("44_equip_level_tooltip")
	await _drop(main)

	# 44b. 猎鹰之戒(测试装备, 怪物不掉)的提示框: 施放速度 / 物理暴击率 / 魔法暴击率 / 暴击伤害 / 命中率 / 回避率
	main = await _spawn()
	main.get_node("Battle").debug_draw = false
	items = main.get_node("ItemUI")
	_game(main).player.inventory.add(ItemDB.item("falcon_ring"))
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(items.slot_view(_ref_of(_game(main).player.inventory, "falcon_ring")).get_global_rect().get_center())
	await _shot("44b_crit_ring_tooltip")
	await _drop(main)

	# 45. 从西巷的翠门走进去: 门还开在身后(压暗了), 大地图直接开在它通向的 Sylvana 的大陆地图上(选中它的第一个地牢);
	#     点了还没解锁的 Expert: 选不过去, 面板下面红字写要先通关 Normal
	main = await _spawn()
	game = _game(main)
	main.get_node("Battle").debug_draw = false
	world_map = main.get_node("WorldMapUI")
	town = game.place as PlaceMap
	west = _district_of_gate(town, "sylvana")
	town.jump_to(west.cell)
	await _step(130)
	game.player.global_position = west.arrival_at_portal("sylvana")
	game.player.facing = -1
	await _step(4)
	game.open_world_map("sylvana")
	await _step(4)
	await _mouse_click(world_map.chip(1).get_global_rect().get_center())
	await _shot("45_world_map_from_gate")
	await _drop(main)

	# 46. 大陆地图(Lv.15 的人物, 放大到 Strum): Skyvault Gallery 通关到勇士(图片的下沿星标是紫的), 默认选中的是新解锁的王者(金色的难度块), 选中的是它(金框); 鼠标停在 Generator Core 的图片上(白框)。
	#     它自己要 Lv.15 并通关 Generator Core、大陆要 Lv.10 并完成过通塔的那个任务才开: 等级正好够、前面的通关记录和任务给上(世界地图上再往外的 Nordheim 还锁着)
	main = await _spawn()
	game = _game(main)
	main.get_node("Battle").debug_draw = false
	world_map = main.get_node("WorldMapUI")
	await _step(170)   # 等地名横幅淡掉
	game.player.level = 15
	game.cleared = {"tower_base": 1, "sealed_hall": 1, "tower_summit": 3}
	_finish_all_quests(main)
	await _press("toggle_world_map")
	await _step(2)
	await _mouse_click(world_map.area_center(WorldDB.area("strum")))
	await _mouse_click(world_map.marker_center(WorldDB.dungeon("tower_summit")))
	await _mouse_move(world_map.marker_center(WorldDB.dungeon("sealed_hall")))
	await _step(2)
	await _shot("46_world_map_hover")
	await _drop(main)

	# 47. 王者难度的 Tower Summit(16 个房间): 说明面板里名字下面写着难度; Boss 房(怪物 22 级)。
	#     它在配置里是锁着的(要 Lv.15 并通关 Sealed Hall): 和 _enter_dungeon 一样, 进去的那一下临时给够, 进去就改回来
	main = await _spawn()
	game = _game(main)
	battle = main.get_node("Battle")
	_unlock_all(main)
	await game.enter_dungeon(WorldDB.dungeon("tower_summit"), _layout(WorldDB.dungeon("tower_summit")), WorldDB.difficulty(3))
	game.player.level = 1
	game.cleared = {}
	await _settle(main)
	d = _dungeon(main)
	d.jump_to(d.layout.boss_cell)
	await _step(2)
	_pacify(main)
	battle.debug_draw = false
	await _step(2)
	await _shot("47_dungeon_king")
	await _drop(main)
