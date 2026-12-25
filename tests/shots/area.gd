extends "res://tests/capture_base.gd"
## 截图的一组: area。只拍这一组: 命令后面加 -- --part=area
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 78 ~ 78i. 纵轴判定(任务 64; 只拍这一段: 命令后面加 -- --part=area; 单房间)。打不打得着 = 攻击 / 技能在地上的范围(HitArea: 矩形 / 圆 / 椭圆)碰到目标脚底的受击圆 + 高度重合,
## 原来按纵深格判是它的简化。开着调试绘制: 白色的圆 = 受击圆(圆心 = 脚底), 橙色的轮廓 = 判定在地上的范围(铺在地上), 灰色的叉 + Y MISS = 横向和高度都够得着、只差纵深。
## 78 是第一刀砍在同一行的史莱姆身上(刀的范围: 横向照判定框、纵深半格, 以人物那一行为中点)、78b 是它的近看(放大 2 倍)、
## 78c 是食人魔隔着格线 54 像素(老规则不同格打不着; 现在它的受击圆碰到刀的范围: 打中了)、78d 是关掉调试绘制的同一个画面(白光退了大半);
## 78e / 78f / 78g 是探针技能的三种范围(真的配置里还没有写了 area 的技能——只做机制; 拍完读回真的): 圆(圆心在前面一点, 斜前方 156 像素外的也够得到)、
## 扁矩形(纵深只有 +-8: 隔 64 像素的标 Y MISS)、椭圆(隔着格线的够得到, 出了椭圆够不着);
## 78h 是持续区域(灼烧地面, 三块面板收起来): 脚底出了椭圆、受击圆还碰到一点的也挨打; 78i 是可破坏物的受击圆(木箱隔 70 像素, 刀够得着)
func _capture_area() -> void:
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(同 63: 别停在快捷栏的格子上)
	var lane := 416.0
	# 78 / 78b. 第一刀砍在同一行的史莱姆身上
	var main: Node2D = await _spawn_single()
	var player: Player = _game(main).player
	var battle: BattleSpace = main.get_node("Battle")
	player.global_position = Vector2(400.0, lane)
	player.facing = 1
	var slime: Monster = _spawn_monster_at(main, "slime", Vector2(470.0, lane), 5000)
	slime.facing = -1
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(10)   # 剑伸出去的那一帧, 判定生效中, 已经命中
	await _shot("78_range_and_circles")
	await _shot_zoom("78b_range_zoom", Rect2(300.0, 200.0, 480.0, 330.0), 2)
	await _drop(main)

	# 78c / 78d. 食人魔隔着格线 54 像素(人物在 Y1, 它的脚在 Y2): 它的受击圆(半径 60.5)碰到刀在地上的范围(半格 32) -> 打中了。78d 是关掉调试绘制的同一个画面
	for clean: bool in [false, true]:
		main = await _spawn_single()
		player = _game(main).player
		battle = main.get_node("Battle")
		battle.debug_draw = not clean
		player.global_position = Vector2(400.0, lane)
		player.facing = 1
		var ogre: Monster = _spawn_monster_at(main, "ogre", Vector2(560.0, lane + 54.0), 5000)
		ogre.facing = -1
		await _step(4)
		Input.action_press("attack")
		await _step(1)
		Input.action_release("attack")
		if clean:
			await _step(22)   # 判定框已经没了; 挨打的白光退了一大半、数字还浓
		else:
			await _step(10)
		await _shot("78d_across_line_hit_clean" if clean else "78c_across_line_hit")
		await _drop(main)

	# 78e ~ 78g. 探针技能的三种地上的范围(占三个真的技能的格子, 见 _area_skill_table)
	var probe := _area_skill_table()
	SkillDB._reset()
	SkillDB._parse(probe)
	SkillDB._loaded = true
	# 78e. 圆: 圆心在人物前面 220、半径 200——同一行的和斜前方 156 像素外的都够得到(老规则要同格), 圆心外 280 像素的不挨打
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	player.global_position = Vector2(400.0, lane)
	player.facing = 1
	for spot: Vector2 in [Vector2(560.0, lane), Vector2(560.0, 560.0), Vector2(900.0, lane)]:
		_spawn_monster_at(main, "slime", spot, 5000).facing = -1
	await _cast_probe(player, "p_burst")
	await _shot("78e_circle_skill")
	await _drop(main)
	# 78f. 扁矩形: 纵深只有 +-8, 隔 64 像素的那只横向和高度都够得着、只差纵深 -> Y MISS
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	player.global_position = Vector2(400.0, lane)
	player.facing = 1
	for spot: Vector2 in [Vector2(560.0, lane), Vector2(640.0, lane + 64.0)]:
		_spawn_monster_at(main, "slime", spot, 5000).facing = -1
	await _cast_probe(player, "p_line")
	await _shot("78f_flat_skill")
	await _drop(main)
	# 78g. 椭圆: 中心在前面 200, 横 220 纵 60——同一行的、斜前方(中心左 80 下 74)的够得到, 斜着出了椭圆的(中心右 200 下 84)够不着 -> Y MISS
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	player.global_position = Vector2(400.0, lane)
	player.facing = 1
	for spot: Vector2 in [Vector2(560.0, lane), Vector2(520.0, lane + 74.0), Vector2(800.0, lane + 84.0)]:
		_spawn_monster_at(main, "slime", spot, 5000).facing = -1
	_pin_random(7807)
	await _cast_probe(player, "p_wave")
	await _shot("78g_ellipse_skill")
	await _drop(main)
	# 78h. 持续区域(灼烧地面: 横 274 纵 110 的椭圆, 中心在前面 329): 正中的食人魔、脚底出了椭圆 12 像素的史莱姆(受击圆还碰到一点)都挨打, 出了 55 像素的没事
	#      任务 66 起火属性的攻击有几率灼烧: 这一张只拍判定, 灼烧的几率先定成 0(这个场景的随机数没定住, 掷中掷不中两遍拍出来不一样), 拍完读回去
	var burn_chance := float((CharacterDB.element_effect(AttackDef.Element.FIRE)["ails"][0] as Dictionary)["chance"])
	_force_effect(AttackDef.Element.FIRE, "burn", 0.0)
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	main.get_node("HUD").set_panels_hidden(true)   # 右上角的面板正好盖着食人魔的上半身
	player.level = 20   # 这个技能要 15 级才学得了
	player.global_position = Vector2(400.0, lane)
	player.facing = 1
	_spawn_monster_at(main, "ogre", Vector2(729.0, lane), 5000).facing = -1
	_spawn_monster_at(main, "slime", Vector2(700.0, lane + 122.0), 5000).facing = -1
	_spawn_monster_at(main, "slime", Vector2(620.0, lane + 156.0), 5000).facing = -1
	player.set_base_class("warrioress")
	await _step(2)
	await _cast_probe(player, "searing_ground", 16)
	await _shot("78h_field_circles")
	await _drop(main)
	_force_effect(AttackDef.Element.FIRE, "burn", burn_chance)
	SkillDB._reset()
	SkillDB.ensure_loaded()

	# 78i. 可破坏物一个规矩: 木箱(占地 110 x 71)的受击圆半径是占地宽度的一半 55, 隔 70 像素也挨得到这一刀(半格 32 + 55 = 87 以内)
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	player.global_position = Vector2(400.0, lane)
	player.facing = 1
	_put_breakable(main, "crate", Vector2(600.0, lane + 70.0))
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(10)
	await _shot("78i_breakable_circle")
	await _drop(main)

## 78e ~ 78g 用的探针技能(真的配置里还没有写了 area 的技能——只做机制; 拍完读回真的): 圆 / 扁矩形 / 椭圆三种地上的范围, 各是一个近身判定。
## 占三个真的技能的格子(没有别的技能要求它们): second_wind / frenzy / blade_master
func _area_skill_table() -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var probes := {
		"second_wind": {"id": "p_burst", "name": "Nova", "desc": "A burst around a point ahead.", "icon": "res://assets/icons/skills/aura_burst.png",
			"hits": [{"from": 0.1, "to": 0.2, "box": [20, 0, 400, 300], "area": {"circle": [220, 0, 200]}, "damage": 20, "knockback": 0, "hitstop": 0.0, "stun": 0.2}]},
		"frenzy": {"id": "p_line", "name": "Needle", "desc": "A thrust that only reaches its own row.", "icon": "res://assets/icons/skills/charge_strike.png",
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 60, 400, 200], "area": {"rect": [0, -8, 400, 16]}, "damage": 20, "knockback": 0, "hitstop": 0.0, "stun": 0.2}]},
		"blade_master": {"id": "p_wave", "name": "Crescent", "desc": "A crescent ahead.", "icon": "res://assets/icons/skills/wave_slash.png",
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 420, 300], "area": {"ellipse": [200, 0, 220, 60]}, "damage": 20, "knockback": 0, "hitstop": 0.0, "stun": 0.2}]},
	}
	var list: Array = []
	for s: Dictionary in data["skills"]:
		var id := str(s["id"])
		if probes.has(id):
			var probe: Dictionary = probes[id]
			probe["type"] = "attack"
			probe["pos"] = s["pos"]
			probe["mp"] = 5
			probe["cooldown"] = 1.0
			probe["cast"] = {"anim": "attack_2", "duration": 0.5}
			list.append(probe)
		else:
			list.append(s)
	data["skills"] = list
	return data

## 学一个技能、放进技能栏的第一格、按一下 1 放出来, 再走 frames 帧(判定从 0.1 秒起生效: 默认走到打中了、判定还画着的那几帧)
func _cast_probe(player: Player, id: String, frames := 9) -> void:
	player.skills.learn(id, player.level)
	player.skills.set_slot(0, id)
	player.mp = float(player.max_mp)
	await _step(2)
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(frames)
