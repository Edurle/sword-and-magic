extends "res://tests/capture_base.gd"
## 截图的一组: spine。只拍这一组: 命令后面加 -- --part=spine
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 两份占位的 Spine 骨架(tools/gen_placeholder_spine.py 生成的, 测试数据): 人物的替身 / 史莱姆的替身
const SPINE_HERO := "res://assets/spine/hero/hero.spine-json"

const SPINE_SLIME := "res://assets/spine/slime/slime.spine-json"

## 职业表重读一遍: rows = {职业 id: spine 那一块}。真的配置里没有写 Spine(占位精灵图照旧), 这里临时换上占位的骨架; 别的职业都不写。
## 拍完 _real_tables() 读回真的
func _use_class_spines(rows: Dictionary) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JobDB.PATH))
	for c in data["classes"]:
		c.erase("spine")
		if rows.has(c["id"]):
			c["spine"] = rows[c["id"]]
	JobDB._reset()
	JobDB._loaded = true   # 先标上再解析(和 ensure_loaded 一个顺序): 解析中途的查询不会把真表读回来
	JobDB._parse(data)
	SkillDB._reset()
	SkillDB.ensure_loaded()   # 技能表要对着职业表查人物的攻击动作(见 SkillDB._check_player_bodies)

## 怪物表重读一遍: rows = {怪物 id: spine 那一块}; adds = 追加的几种怪(抄史莱姆那一行改 id / 名字, 并上它里面的 spine / ally / scene,
## no_scene = 不做场景)。拍完 _real_tables() 读回真的
func _use_monster_spines(rows: Dictionary, adds: Array = []) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	var slime_row: Dictionary = {}
	for m in data["monsters"]:
		m.erase("spine")
		if rows.has(m["id"]):
			m["spine"] = rows[m["id"]]
		if m["id"] == "slime":
			slime_row = m
	for add in adds:
		var row: Dictionary = slime_row.duplicate(true)
		row["id"] = add["id"]
		row["name"] = add.get("name", "Spine Slime")
		for key in ["spine", "ally", "scene"]:
			if add.has(key):
				row[key] = add[key]
		if add.get("no_scene", false):
			row.erase("scene")
		data["monsters"].append(row)
	MonsterDB._reset()
	MonsterDB._loaded = true
	MonsterDB._parse(data)

## 上面两个临时改过的表读回真的配置
func _real_tables() -> void:
	JobDB._reset()
	JobDB.ensure_loaded()
	SkillDB._reset()
	SkillDB.ensure_loaded()
	MonsterDB._reset()
	MonsterDB.ensure_loaded()

## 现在这个实体的骨架上, 槽位 slot 挂的是哪张图(没挂是 <none>; 不是 Spine 的实体是 <not spine>)
func _spine_attachment(e: Entity, slot: String) -> String:
	if not e.anim.is_spine():
		return "<not spine>"
	var pose = e._spine._skeleton().call("find_slot", slot).call("get_pose")
	var a = pose.call("get_attachment")
	return str(a.call("get_attachment_name")) if a != null else "<none>"

## 71 ~ 71l. 人物 / 怪物的画面换成 Spine 骨骼动画(任务 53)。只重拍这一组的时候在命令后面加 -- --part=spine。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_spine() -> void:
	if not Art.spine_available():
		print("=== 71 ~ 71l skipped: the Spine runtime is not installed (python3 tools/install_spine.py) ===")
		return
	# 71. 集市广场: 剑士换成占位的骨架(288 高的方块小人, 手里一把剑), 站在生成的摊位 / 榆树 / 路灯中间(守卫右边、右边那个摊位前面)
	_use_class_spines({"swordsman": {"file": SPINE_HERO}})
	Game.new_class = "swordsman"
	var main: Node2D = await _spawn()
	var game := _game(main)
	var player: Player = game.player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	var hud: CanvasLayer = main.get_node("HUD")
	hud.set_panels_hidden(true)
	Input.warp_mouse(_to_window(Vector2(640.0, 150.0)))
	await _step(170)   # 等地名横幅淡掉
	player.global_position = game.place.current.to_global(Vector2(632.0, 592.0))
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(20)
	await _shot("71_town_spine")
	await _drop(main)

	# 71b ~ 71i. 单房间: 剑士(朝右)和史莱姆都是 Spine(史莱姆自己的场景还在, Spine 顶替了里面的精灵图), 右边一只精灵图的食人魔作对照
	#      (它站得远: 下面那几刀的判定框够不着它)
	_use_monster_spines({"slime": {"file": SPINE_SLIME}})
	main = await _spawn_single()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	hud = main.get_node("HUD")
	hud.set_panels_hidden(true)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(停在快捷栏上会画出悬停的框)
	var slime := _spawn_monster_at(main, "slime", Vector2(330.0, 500.0), 5000)
	var ogre := _spawn_monster_at(main, "ogre", Vector2(1120.0, 470.0), 5000)
	ogre.set_physics_process(false)   # 精灵图的食人魔帧停在第一帧(和别的组一样); 两只 Spine 的照常播
	ogre.anim.pause()
	ogre.anim.sprite.frame = 0
	player.global_position = Vector2(680.0, 480.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(30)
	await _shot("71b_spine_characters")

	# 71c. 朝左跑: 骨架本身不翻, 画面的节点 scale.x 取负(受击框围着脚底跟着镜像); 跑步的动作 0.6 秒一圈, 起跑 0.3 秒那一刻步子迈到最大
	player.global_position = Vector2(900.0, 480.0)
	await _step(2)
	Input.action_press("move_left")
	await _step(19)
	await _shot("71c_spine_run_left")
	Input.action_release("move_left")
	await _step(30)
	player.global_position = Vector2(680.0, 480.0)
	player.facing = 1
	await _step(20)

	# 71d. 连击的第三段挥到一半: 动画自己给 weapon 槽位打了换图的帧(这一刻手里是矛, 挥完换回皮肤里的那张)。
	#      攻速把动作的时间轴压缩过, 等到槽位上真的换成了矛再拍
	player.chain_attack(player.basic_combo[2])
	var speared := await _until(func() -> bool: return _spine_attachment(player, "weapon") == "spear", 40)
	await _step(2)
	await _shot("71d_spine_third_hit")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 120)
	await _step(30)
	print("      (71d: 第三段里武器槽位换成矛 %s)" % ("拍到了" if speared else "没等到"))

	# 71e / 71f. 装备的外观(镜头放大 1.5 倍近看; 两只怪先藏起来): 穿上带 spine 的铁剑——{"slot": "weapon", "attachment": "axe"} 手里的图钉成斧;
	#           换成 {"skin": "spear"} 是整套皮肤一起换(武器那一块换成了矛, 举得比剑高)
	var d: Dungeon = _dungeon(main)
	d.camera.zoom = Vector2(1.5, 1.5)
	slime.visible = false
	ogre.visible = false
	player.global_position = Vector2(640.0, 520.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	var iron := ItemDB.item("iron_sword")
	iron.spine = {"slot": "weapon", "attachment": "axe"}
	_wear(player, "iron_sword")
	await _step(20)
	await _shot("71e_spine_weapon_axe")
	iron.spine = {"skin": "spear"}
	player.inventory.unequip("weapon")
	player.inventory.equip_from(_ref_of(player.inventory, "iron_sword"))
	await _step(20)
	await _shot("71f_spine_skin_spear")
	iron.spine = {}
	player.inventory.unequip("weapon")   # 外观清掉了: 重新穿一遍, 骨架回到它自己的样子(手里的剑)
	player.inventory.equip_from(_ref_of(player.inventory, "iron_sword"))
	d.camera.zoom = Vector2.ONE
	slime.visible = true
	ogre.visible = true

	# 71g. 调试绘制(F1): Spine 的实体画出骨架(运行库自带的 debug_bones; 运行库只在场景树开着"显示碰撞形状"时才画, F1 一起开关), 外面是量出来的受击框
	#      (跟着骨架上挂着的图走: 举着矛的那一格比身体高)
	player.global_position = Vector2(680.0, 480.0)
	await _step(20)
	await _press("toggle_debug")
	await _step(2)
	await _shot("71g_spine_debug_bones")

	# 71h. 倒地(调试绘制开着): 人物被挑飞之后落地, 直接躺在 down 这个动作的末尾——骨架的外包矩形躺成又宽又扁的一条,
	#       受击框照旧不比倒下之前矮(青色的框还是站着那么高); 左边的史莱姆挨了同一记挑飞, 躺下压成一片(它的框也拉到站着那么高)
	var launch := AttackDef.new()
	launch.damage = 1
	launch.launch = 900.0
	launch.down = 3.0
	launch.stun = 0.3
	slime.take_hit(player, Hitbox.new(player, launch))
	player._pending_down = 3.0
	player._enter_down(true)
	await _until(func() -> bool: return slime.state == Entity.State.DOWN, 120)
	await _step(2)
	await _shot("71h_spine_down_debug")
	player._enter_get_up()
	await _until(func() -> bool: return player.state == Entity.State.IDLE, 90)
	await _until(func() -> bool: return slime.state == Entity.State.IDLE, 400)
	await _step(170)   # 等史莱姆头顶的名字 / 血条收回去、挨打的那一下白光退净

	# 71i. 冰冻: 画面停在这一帧、染成冰蓝色(染色走的是 Spine 节点画图用的那份材质), 物品栏上面的状态条上是冰冻的图标
	await _press("toggle_debug")
	player.apply_ailment({"kind": "freeze", "chance": 100.0, "time": 3.0, "damage": 0.0}, player)
	await _step(6)
	await _shot("71i_spine_frozen")
	player.cure_ailments("all")
	await _step(4)
	await _drop(main)

	# 71j. 不用做场景的怪: 怪物表里写了 spine、没做场景的, 生成一个光杆节点, 进场景树时自己建画面——
	#       左边是带着场景的史莱姆(Spine 顶替了里面的精灵图), 中间是不做场景的史莱姆(出招的动作对到骨架的 cast 上, 正抻到最高的那一刻),
	#       右边是不做场景的召唤物(站人物这边的那一种, 用的是人物的骨架), 最右是人物(朝左)
	_use_monster_spines({"slime": {"file": SPINE_SLIME}}, [
		{"id": "spine_slime", "spine": {"file": SPINE_SLIME, "anims": {"attack": "cast"}}, "no_scene": true},
		{"id": "spine_clone", "name": "Spine Clone", "spine": {"file": SPINE_HERO}, "no_scene": true, "ally": true},
	])
	main = await _spawn_single()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	hud = main.get_node("HUD")
	hud.set_panels_hidden(true)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	_spawn_monster_at(main, "slime", Vector2(260.0, 500.0), 5000)
	var bare := _spawn_monster_at(main, "spine_slime", Vector2(560.0, 500.0))
	var clone := _spawn_monster_at(main, "spine_clone", Vector2(880.0, 500.0))
	# 召唤物站人物这边、跟着人物、还有存在的时长(真的召出来的时候由 Summon.call_ 给, 见 Player._release; 不给的话它当场就淡掉了)
	clone.team = Entity.Team.PLAYER
	clone.master = player
	clone.life = 600.0
	clone.facing = 1
	player.global_position = Vector2(1070.0, 480.0)
	player.velocity = Vector2.ZERO
	player.facing = -1
	await _step(10)
	bare.start_attack(bare.attack)
	await _step(20)
	await _shot("71j_spine_sceneless_monsters")

	# 71k. 物品栏窗口(上面的面板收起来, 好看见人物): 人物是 Spine 的时候纸娃娃不画(装备格子中间那一块空着; 活的骨架以后再做)
	player.global_position = Vector2(400.0, 520.0)
	player.facing = -1
	Input.warp_mouse(_to_window(Vector2(640.0, 150.0)))
	await _press("toggle_inventory")
	await _step(6)
	await _shot("71k_spine_inventory_doll")
	await _press("toggle_inventory")
	await _step(4)

	# 71l. 转职换骨架: 那一档职业写了自己的骨架就当场换(探针: 给剑神这一档配了史莱姆的骨架, 人物转过去画面跟着换;
	#       剑圣那一档没写, 沿用——转过去的时候画面不动)。等转职的横幅 / 飘字淡掉再拍
	player.level = 99
	player.advance_to("blade_saint")
	JobDB.def("blade_god").spine = Art.parse_body({"file": SPINE_SLIME}, "x", func(_msg: String) -> void: pass, [], AudioDB.has_sound)
	player.advance_to("blade_god")
	await _step(170)
	await _shot("71l_spine_advanced")
	await _drop(main)
	_real_tables()
	Game.new_class = ""
