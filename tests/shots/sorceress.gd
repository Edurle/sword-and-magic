extends "res://tests/capture_base.gd"
## 截图的一组: sorceress。只拍这一组: 命令后面加 -- --part=sorceress
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 80 ~ 80q. 女巫师的技能(任务 66; 只拍这一段: 命令后面加 -- --part=sorceress; 单房间, 人物是女巫师、六个技能都学了)。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_sorceress() -> void:
	CharacterDB.ensure_loaded()   # 只拍这一段的时候人物表还没读过: 记下的要是真的那一份, 不是空的
	var kept: Dictionary = CharacterDB._element_effects.duplicate(true)
	var lane := 432.0
	var hud: CanvasLayer
	var player: Player
	var battle: BattleSpace
	var slime: Monster

	# 80 / 80b. 技能窗口里火球术 / 空间裂缝的提示框: 属性和属性自带的附加效果(灼烧三样、打灼烧中的目标加暴击率是绿字; 暗的穿透魔法护盾)、范围的档位、
	#      按键写的指令(J + J + U / ← + → + → + Q)、不用学强制的取消
	var main := await _sorceress_scene(Vector2(380.0, lane))
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.bar_slot(1).get_global_rect().get_center())
	await _step(2)
	await _shot("80_fireball_tooltip")
	await _mouse_move(skills_ui.bar_slot(4).get_global_rect().get_center())
	await _step(2)
	await _shot("80b_void_rift_tooltip")
	# 80c. 技能树多出来的第 7 / 8 行(滚到底: 六个新技能都学了、亮着)
	skills_ui.reveal("magic_shield")
	await _mouse_move(Vector2(640.0, 640.0))
	await _step(3)
	await _shot("80c_skill_tree_new_rows")
	# 80d. 魔法护盾的提示框(从技能栏那一格看: 不挡着左边的技能树): 增益的提示框里也有指令(↓ + ↑ + E)
	await _mouse_move(skills_ui.bar_slot(5).get_global_rect().get_center())
	await _step(2)
	await _shot("80d_magic_shield_tooltip")
	await _mouse_move(Vector2(640.0, 640.0))
	await _press("toggle_skills")
	await _step(2)
	# 80e. 选项窗口的 Keys 页: Heavy attack 挨着 Attack(U), 换键点它
	var sys: CanvasLayer = main.get_node("SystemUI")
	await _press("ui_cancel")
	await _mouse_click(sys.menu_button(0).get_global_rect().get_center())
	await _mouse_click(sys.tab_button(1).get_global_rect().get_center())
	await _shot("80e_keys_page_heavy_attack")
	await _press("ui_cancel")
	await _press("ui_cancel")
	await _drop(main)

	# 80f. 重击(按重击键 U): 人物前面一个圆, 打中的怪当场倒地(不击飞), 命中处炸开一圈冲击环 + 法力碎屑(特效场景 heavy_strike)
	main = await _sorceress_scene(Vector2(380.0, lane))
	hud = main.get_node("HUD")
	battle = main.get_node("Battle")
	await _clear_view(main)
	slime = _spawn_monster_at(main, "slime", Vector2(500.0, lane + 20.0), 5000)
	slime.facing = -1
	slime.tag.poke()
	await _step(3)
	await _tap_action("heavy_attack")
	await _until(func() -> bool: return _fx_count(main, "impact") > 0, 40)
	await _step(8)
	await _shot("80f_heavy_strike")
	await _drop(main)

	# 80g / 80h. 火球术(两下普攻接重击键 J J U): 从普攻里接出来, 火球带着自己的画面飞(特效场景 fireball);
	#      打中第一只怪就没, 打中的地方炸开(fireball_hit), 怪被灼烧(这里把几率定成必中): 头顶的状态图标
	_force_effect(AttackDef.Element.FIRE, "burn", 100.0)
	main = await _sorceress_scene(Vector2(380.0, lane))
	hud = main.get_node("HUD")
	battle = main.get_node("Battle")
	await _clear_view(main)
	slime = _spawn_monster_at(main, "slime", Vector2(650.0, lane + 20.0), 5000)
	slime.facing = -1
	slime.tag.poke()
	await _step(3)
	await _tap_action("attack")
	await _tap_action("attack")
	await _tap_action("heavy_attack")
	await _until(func() -> bool: return not battle.hazards.is_empty() and battle.hazards[0] is Projectile, 40)
	await _step(9)
	await _shot("80g_fireball_command")
	await _until(func() -> bool: return battle.hazards.is_empty(), 60)
	await _step(4)
	await _shot("80h_fireball_hit_burn")
	await _drop(main)

	# 80i / 80j. 冰刃(普攻接两下重击键 J U U): 三根冰柱由近及远、由小及大(110 / 240 / 400 像素处, 半径 66 / 88 / 110), 各自罩着的怪挨一下; 80j 是近看
	main = await _sorceress_scene(Vector2(380.0, lane))
	hud = main.get_node("HUD")
	battle = main.get_node("Battle")
	await _clear_view(main)
	for x: float in [490.0, 620.0, 780.0, 980.0]:
		var mark := _spawn_monster_at(main, "slime", Vector2(x, lane + 96.0), 5000)
		mark.facing = -1
		mark.tag.poke()
	await _step(3)
	await _tap_action("attack")
	await _tap_action("heavy_attack")
	await _tap_action("heavy_attack")
	await _until(func() -> bool: return _fx_count(main, "pillar") >= 3, 90)
	await _step(8)
	await _shot("80i_ice_blades")
	await _shot_zoom("80j_ice_blades_zoom", Rect2(330.0, 100.0, 700.0, 430.0), 2)
	await _drop(main)

	# 80k. 雷击(→ + 技能键1): 一道闪电从天上劈在前面 330 像素处(半径 176 的圆里), 落点一圈光环(特效场景 thunder)
	main = await _sorceress_scene(Vector2(380.0, lane))
	hud = main.get_node("HUD")
	battle = main.get_node("Battle")
	await _clear_view(main)
	slime = _spawn_monster_at(main, "slime", Vector2(710.0, lane + 20.0), 5000)
	slime.facing = -1
	slime.tag.poke()
	await _step(3)
	await _tap_action("move_right")
	await _tap_action("skill_1")
	await _until(func() -> bool: return _fx_count(main, "thunder") > 0, 40)
	await _step(3)
	await _shot("80k_thunder_strike")
	await _drop(main)

	# 80l. 空间裂缝(← → → + 技能键1): 前方开一块持续区域(特效场景 void_rift: 地上一道发紫光的裂缝), 每半秒一下、把不霸体的怪往中心吸
	main = await _sorceress_scene(Vector2(380.0, lane))
	hud = main.get_node("HUD")
	battle = main.get_node("Battle")
	await _clear_view(main)
	for spot: Vector2 in [Vector2(620.0, lane - 50.0), Vector2(880.0, lane + 70.0)]:
		var pulled := _spawn_monster_at(main, "slime", spot, 5000)
		pulled.facing = -1
		pulled.tag.poke()
	await _step(3)
	await _tap_action("move_left")
	await _tap_action("move_right")
	await _tap_action("move_right")
	await _tap_action("skill_1")
	await _until(func() -> bool: return not battle.hazards.is_empty() and battle.hazards[0] is Field, 40)
	await _step(42)
	await _shot("80l_void_rift")
	await _drop(main)

	# 80m. 魔法护盾(↓ ↑ + 技能键2): 放的时候脚下一圈光环(特效场景 magic_shield), 人物泛着护盾颜色的光, 底部状态条上多了护盾的图标
	main = await _sorceress_scene(Vector2(640.0, lane))
	hud = main.get_node("HUD")
	battle = main.get_node("Battle")
	await _clear_view(main)
	await _step(3)
	await _tap_action("move_down")
	await _tap_action("move_up")
	await _tap_action("skill_2")
	await _until(func() -> bool: return _fx_count(main, "shield_ring") > 0, 40)
	await _step(9)
	await _shot("80m_magic_shield")
	await _drop(main)

	# 80n. 打灼烧中的目标: 人物的任何一下暴击率 + 火属性的 burn_crit(这里定成 100, 人物自己的暴击率是 0)——普通攻击(物理)打在灼烧的史莱姆身上也是暴击
	CharacterDB._element_effects[ItemDB.ELEMENTS[AttackDef.Element.FIRE - 1]]["burn_crit"] = 100.0
	main = await _sorceress_scene(Vector2(380.0, lane))
	hud = main.get_node("HUD")
	battle = main.get_node("Battle")
	await _clear_view(main)
	player = _game(main).player
	slime = _spawn_monster_at(main, "slime", Vector2(560.0, lane + 20.0), 5000)
	slime.facing = -1
	slime.tag.poke()
	player.crit_rate = 0.0
	player.magic_crit_rate = 0.0
	await _step(2)
	slime.apply_ailment({"kind": "burn", "chance": 100.0, "time": 30.0, "damage": 6.0}, player)
	await _step(14)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(10)
	await _shot("80n_burn_critical_hit")
	await _drop(main)

	# 80o. 霜冻: 冰属性的攻击打中了, 怪染上霜蓝色、移速 / 攻速 -30%(头顶的状态图标)。用的是冰霜弹(冰属性的占位技能), 几率定成必中
	_force_effect(AttackDef.Element.ICE, "frost", 100.0)
	_force_effect(AttackDef.Element.ICE, "freeze", 0.0)
	main = await _sorceress_scene(Vector2(380.0, lane))
	hud = main.get_node("HUD")
	battle = main.get_node("Battle")
	await _clear_view(main)
	player = _game(main).player
	_learn(player, "frost_bolt", 1)
	player.skills.set_slot(0, "frost_bolt")
	slime = _spawn_monster_at(main, "slime", Vector2(560.0, lane + 20.0), 5000)
	slime.facing = -1
	slime.tag.poke()
	await _step(3)
	await _press("skill_1")
	await _until(func() -> bool: return slime.has_ailment("frost"), 90)
	await _step(8)
	await _shot("80o_frost")
	await _drop(main)
	# 前面为了结果一定改过的几率(灼烧 / 霜冻必中、打灼烧的暴击率 100)读回去: 80p 的提示框写的是真的数
	CharacterDB._element_effects = kept.duplicate(true)

	# 80p / 80q. 中文: 火球术的提示框(属性效果 / 范围 / 指令 / 强制那几行); 面板都开着放冰刃(说明面板里指令那一行多了重击键 U)
	I18n.set_locale("zh_CN")
	main = await _sorceress_scene(Vector2(380.0, lane))
	skills_ui = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.bar_slot(1).get_global_rect().get_center())
	await _step(2)
	await _shot("80p_zh_fireball_tooltip")
	await _mouse_move(Vector2(640.0, 640.0))
	await _press("toggle_skills")
	await _step(2)
	await _drop(main)
	main = await _sorceress_scene(Vector2(380.0, lane))
	battle = main.get_node("Battle")
	slime = _spawn_monster_at(main, "slime", Vector2(620.0, lane + 96.0), 5000)
	slime.facing = -1
	slime.tag.poke()
	await _step(3)
	await _tap_action("attack")
	await _tap_action("heavy_attack")
	await _tap_action("heavy_attack")
	await _until(func() -> bool: return _fx_count(main, "pillar") >= 3, 90)
	await _step(8)
	await _shot("80q_zh_ice_blades")
	await _drop(main)
	I18n.set_locale("en")
	CharacterDB._element_effects = kept
	Game.dev_mode = true
	await _step(2)
