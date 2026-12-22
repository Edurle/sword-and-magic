extends "res://tests/capture_base.gd"
## 截图的一组: skill_fx。只拍这一组: 命令后面加 -- --part=fx
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 女巫师特效的场景在哪儿(93 那一组的全家福直接摆它们)
const SORCERESS_FX := "res://assets/fx/sorceress/"

## node 底下挂着的特效场景(SkillFx)里第一处样子是 look 的(没有是 null)
func _fx_find(node: Node, look: String) -> SkillFx:
	if node is SkillFx:
		return node if (node as SkillFx).look == look else null
	for c in node.get_children():
		var found := _fx_find(c, look)
		if found != null:
			return found
	return null

## 93 ~ 93k. 女巫师技能的特效(任务 113 第三轮: 生图 + VFX; 只拍这一段: 命令后面加 -- --part=fx)。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_skill_fx() -> void:
	var lane := 432.0
	var battle: BattleSpace
	var slime: Monster

	# 93. 全家福: 七个场景直接摆在一屏里(左一道闪电占满高度, 上排冲击 / 火球 / 炸开, 下排裂缝 / 冰柱 / 光罩, 人物站在裂缝和冰柱之间比大小)。
	#      一直播的三种先挂上(长好), 一次性的四种按各自的高光时刻错开挂: 拍的那一帧护罩 0.18 秒、冲击 0.13 秒、炸开 0.1 秒、闪电 0.07 秒
	var main := await _sorceress_scene(Vector2(710.0, lane + 128.0))
	await _clear_view(main)
	var place := _game(main).place as Node2D
	var spots := {"thunder": Vector2(130.0, 560.0), "heavy_strike": Vector2(420.0, 150.0), "fireball": Vector2(760.0, 150.0), "fireball_hit": Vector2(1100.0, 150.0),
		"void_rift": Vector2(540.0, 560.0), "ice_pillar": Vector2(890.0, 560.0), "magic_shield": Vector2(1110.0, 560.0)}
	var put := func(file: String) -> void:
		var made: Node2D = (load(SORCERESS_FX + file + ".tscn") as PackedScene).instantiate()
		made.position = spots[file]
		place.add_child(made)
	for file in ["fireball", "ice_pillar", "void_rift"]:
		put.call(file)
	await _step(12)
	put.call("magic_shield")
	await _step(3)
	put.call("heavy_strike")
	await _step(2)
	put.call("fireball_hit")
	await _step(2)
	put.call("thunder")
	await _step(4)
	await _shot("93_fx_lineup")
	await _drop(main)
	# 93b. 重击(重击键 U): 打中的地方炸到最饱满的那一帧(冲击的序列 + 弧光扫过 + 地上的法阵 + 集中线; 近看)
	main = await _sorceress_scene(Vector2(380.0, lane))
	battle = main.get_node("Battle")
	await _clear_view(main)
	slime = _spawn_monster_at(main, "slime", Vector2(500.0, lane + 20.0), 5000)
	slime.facing = -1
	slime.tag.poke()
	await _step(3)
	_pin_random(9301)
	await _tap_action("heavy_attack")
	await _until(func() -> bool: return _fx_count(main, "impact") > 0, 40)
	await _step(3)
	await _shot_zoom("93b_impact_zoom", Rect2(250.0, 110.0, 520.0, 400.0), 2)
	await _drop(main)

	# 93c / 93d / 93e. 火球术(两下普攻接重击键 J J U): 火球在飞; 打中第一只怪炸开——头一下的核 / 后半程的烟
	main = await _sorceress_scene(Vector2(380.0, lane))
	battle = main.get_node("Battle")
	await _clear_view(main)
	slime = _spawn_monster_at(main, "slime", Vector2(650.0, lane + 20.0), 5000)
	slime.facing = -1
	slime.tag.poke()
	await _step(3)
	_pin_random(9302)
	await _tap_action("attack")
	await _tap_action("attack")
	await _tap_action("heavy_attack")
	await _until(func() -> bool: return not battle.hazards.is_empty() and battle.hazards[0] is Projectile, 40)
	await _step(9)
	await _shot_zoom("93c_fireball_zoom", Rect2(330.0, 230.0, 480.0, 260.0), 2)
	await _until(func() -> bool: return _fx_count(main, "explosion") > 0, 60)
	await _step(5)
	await _shot_zoom("93d_explosion_zoom", Rect2(390.0, 150.0, 520.0, 440.0), 2)
	await _step(12)
	await _shot_zoom("93e_explosion_smoke", Rect2(390.0, 150.0, 520.0, 440.0), 2)
	await _drop(main)

	# 93f / 93g. 冰刃(普攻接两下重击键 J U U): 三根冰柱立着(近看最远的那根); 判定都没了之后冰柱碎掉(碎裂序列的第二格——炸开的那一帧; 它留 0.6 秒)
	main = await _sorceress_scene(Vector2(380.0, lane))
	battle = main.get_node("Battle")
	await _clear_view(main)
	for x: float in [490.0, 620.0, 780.0, 980.0]:
		var mark := _spawn_monster_at(main, "slime", Vector2(x, lane + 96.0), 5000)
		mark.facing = -1
		mark.tag.poke()
	await _step(3)
	_pin_random(9303)
	await _tap_action("attack")
	await _tap_action("heavy_attack")
	await _tap_action("heavy_attack")
	await _until(func() -> bool: return _fx_count(main, "pillar") >= 3, 90)
	await _step(10)
	await _shot_zoom("93f_pillar_zoom", Rect2(590.0, 110.0, 430.0, 450.0), 2)
	await _until(func() -> bool: return battle.hazards.is_empty(), 120)
	await _step(4)
	await _shot_zoom("93g_pillar_breaking", Rect2(590.0, 110.0, 430.0, 450.0), 2)
	await _drop(main)

	# 93h. 雷击(→ + 技能键1): 头一道闪电最亮的那一帧(近看; 四道是逐帧跳的, 第 4 个物理帧空一帧——要避开它)
	main = await _sorceress_scene(Vector2(380.0, lane))
	battle = main.get_node("Battle")
	await _clear_view(main)
	slime = _spawn_monster_at(main, "slime", Vector2(710.0, lane + 20.0), 5000)
	slime.facing = -1
	slime.tag.poke()
	await _step(3)
	_pin_random(9304)
	await _tap_action("move_right")
	await _tap_action("skill_1")
	await _until(func() -> bool: return _fx_count(main, "thunder") > 0, 40)
	await _step(1)
	await _shot_zoom("93h_thunder_zoom", Rect2(450.0, 0.0, 520.0, 560.0), 2)
	await _drop(main)

	# 93i / 93j. 空间裂缝(← → → + 技能键1): 每一下打的时候裂缝亮一下、当中斩出一道横闪(等一拍刚落下的那一帧); 区域没了之后它合上
	main = await _sorceress_scene(Vector2(380.0, lane))
	battle = main.get_node("Battle")
	await _clear_view(main)
	for spot: Vector2 in [Vector2(620.0, lane - 50.0), Vector2(880.0, lane + 70.0)]:
		var pulled := _spawn_monster_at(main, "slime", spot, 5000)
		pulled.facing = -1
		pulled.tag.poke()
	await _step(3)
	_pin_random(9305)
	await _tap_action("move_left")
	await _tap_action("move_right")
	await _tap_action("move_right")
	await _tap_action("skill_1")
	var opened := await _until(func() -> bool: return not battle.hazards.is_empty() and battle.hazards[0] is Field, 40)
	var crack := _fx_find(battle.hazards[0], "rift") if opened else null
	await _until(func() -> bool: return crack != null and crack.since_beat() >= 0.0 and crack.since_beat() < 0.07, 45)
	await _shot_zoom("93i_rift_beat", Rect2(520.0, 0.0, 490.0, 500.0), 2)
	await _until(func() -> bool: return battle.hazards.is_empty(), 240)
	await _step(12)
	await _shot_zoom("93j_rift_closing", Rect2(520.0, 0.0, 490.0, 500.0), 2)
	await _drop(main)

	# 93k. 魔法护盾(↓ ↑ + 技能键2): 光罩罩在人物身上(近看)
	main = await _sorceress_scene(Vector2(640.0, lane))
	battle = main.get_node("Battle")
	await _clear_view(main)
	await _step(3)
	_pin_random(9306)
	await _tap_action("move_down")
	await _tap_action("move_up")
	await _tap_action("skill_2")
	await _until(func() -> bool: return _fx_count(main, "shield_ring") > 0, 40)
	await _step(10)
	await _shot_zoom("93k_shield_zoom", Rect2(440.0, 110.0, 400.0, 400.0), 2)
	await _drop(main)
