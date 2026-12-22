extends "res://tests/capture_base.gd"
## 截图的一组: resources。只拍这一组: 命令后面加 -- --part=resources
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 63 ~ 63v. 资源接入: 背景图 / 摆设和门的画面 / 障碍物表 / 陷阱 / 可破坏物的画面 / 特效表 / 掉落图和图标 / 选项窗口的音量 / 界面皮肤 / 大地图的底图。
## 只重拍这一组的时候在命令后面加 -- --part=resources。前半用的是配置里真的写着的(城镇北区的背景图和木牌、毒沼泽的背景图、女巫实验室的石柱、
## 尖刺陷阱、补给箱、特效表、炉火之刃的掉落图), 后半有几样真的配置里没写、是探针临时塞进去的(特效表里的 swing、整套皮肤、大地图的底图), 拍完都读回真的。
## 每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_resources() -> void:
	var quiet := func(_m: String) -> void: pass
	# 63 ~ 63d. 这四张把三块面板收起来, 好看清背景图。63. 北区: 这条街自己的背景图(任务 57 生成的; 铺满, 不再画程序画的地面和分格)和一块带画面的木牌(挡路), 人物站在街上
	var main: Node2D = await _spawn()
	var game := _game(main)
	var player: Player = game.player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	var hud: CanvasLayer = main.get_node("HUD")
	hud.set_panels_hidden(true)   # 三块面板整个收起来: 背景图露出来(显不显示 HUD 每帧都在定, 不能从这儿直接改 visible)
	var town: PlaceMap = game.place
	var north := town.def.place_of_portal("strum")
	town.jump_to(north.cell)
	await _step(130)   # 等镜头滑过去、街区名的横幅淡掉
	var place: Place = town.current
	player.global_position = place.to_global(Vector2(640.0, 560.0))   # 开局那一排: 木牌在左前(400, 588), 卫兵在它右边(560, 592)
	player.velocity = Vector2.ZERO
	player.facing = -1
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着。别挪到 (200, 640): 那是快捷栏第 2 格的角上, 这一下移动系统送回来了就在那一格画出悬停的白框、
	# 没送到就不画——同一份代码两遍拍出来不一样(任务 65 查出来的: 63 ~ 63i 有一遍多了框; 基线自己两遍里 76 ~ 78 那 10 张不稳, 也只差它)
	await _step(4)
	await _shot("63_town_backdrop")
	# 63b. 东门通往 Absus 的门: 区域自己配的画面(任务 57 起七个大陆都配了生成的图)
	var east := town.def.place_of_portal("absus")
	town.jump_to(east.cell)
	await _step(130)   # 等镜头滑过去、街区名的横幅淡掉
	place = town.current
	player.global_position = place.arrival_at_portal("absus") + Vector2(60.0, -40.0)   # 站在门跟前偏右一点, 不挡着门洞; 左边是陶罐 / 木桶, 右边是卫兵
	player.facing = 1
	await _step(4)
	await _shot("63b_gate_picture")
	await _drop(main)

	# 63c / 63d. 毒沼泽(配置里写了背景图和配乐): 普通房间是沼泽大厅, Boss 房是另一张
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)   # 同上
	var marsh := WorldDB.dungeon("poison_marsh")
	var d := await _enter_dungeon(main, marsh, _layout(marsh))
	d.jump_to(_monster_room(d))
	await _step(170)
	_pacify(main)
	_move_to(d, d.room.center)
	player.velocity = Vector2.ZERO
	await _step(10)
	await _shot("63c_dungeon_backdrop")
	d.jump_to(d.layout.boss_cell)
	await _step(170)   # 等 Boss 房的出场横幅淡掉
	_pacify(main)
	_move_to(d, d.room.center)
	player.velocity = Vector2.ZERO
	await _step(10)
	await _shot("63d_boss_backdrop")
	await _drop(main)

	# 63e. 女巫实验室: 障碍是障碍物表里的种类——带画面的石柱和程序画的石块。找一个摆着石柱的普通房间
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	var lab := WorldDB.dungeon("witch_lab")
	d = await _enter_dungeon(main, lab, _layout(lab))
	var pillar: Obstacle = null
	for c in d.layout.cells:
		if d.layout.room(c).kind != RoomDef.Kind.NORMAL:
			continue
		d.jump_to(c)
		for node in _dungeon(main).room.world.get_children():
			if node is Obstacle and not (node is Breakable) and not (node as Obstacle).visual.is_empty():
				pillar = node
		if pillar != null:
			break
	if pillar == null:   # 这一趟的普通房间都抽到了石块: 自己摆一根
		d.jump_to(_monster_room(d))
		pillar = ObstacleDB.spawn("ruin_pillar")
		pillar.position = Vector2(604.0, 450.0)
		_dungeon(main).room.world.add_child(pillar)
	await _step(40)
	_pacify(main)
	_move_to(d, pillar.to_global(Vector2(pillar.size.x * 0.5, pillar.size.y)) + Vector2(-96.0, 24.0))
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(10)
	# 石柱抽在了房间的上面一行、让左上 / 右上那两块面板压住了(面板不让位: 这张截图就不看着它了): 挪到人物右下、面板的下面
	var corner := pillar.get_global_transform_with_canvas().origin
	if corner.y - pillar.block_height < 345.0:
		pillar.global_position = player.global_position + Vector2(132.0 - pillar.size.x * 0.5, 110.0 - pillar.size.y)
		await _step(2)
	await _shot("63e_obstacle_table")
	await _drop(main)

	# 63f / 63g. 补给箱(可破坏物表里带画面的): 63f 没挨过(3 帧的图轮着播), 63g 挨了一下(换成裂开的图; 它要两下才碎)
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	var crate := _put_breakable(main, "supply_crate", Vector2(640.0, 500.0))
	player.global_position = Vector2(560.0, 500.0)
	player.facing = 1
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(同 63: 别停在快捷栏的格子上)
	await _step(4)
	await _shot("63f_crate_idle")
	var jab := AttackDef.make({"damage": 1, "duration": 0.4, "active_from": 0.05, "active_to": 0.1, "box": Rect2(10.0, -50.0, 150.0, 90.0), \
		"hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "lunge": 0.0})
	player.start_attack(jab)
	await _until(func() -> bool: return not is_instance_valid(crate) or crate.left < crate.def.hits, 40)
	await _step(16)   # 等挨打的那一下白光没了、动作播完
	await _shot("63g_crate_hit")
	await _drop(main)

	# 63h / 63i. 尖刺陷阱(陷阱表里带画面的: 待机 / 要弹了 / 弹着各一张图)和没有画面、程序画成铁板的针陷阱:
	# 63h 都待机, 63i 尖刺弹着——人物站在上面挨了一下
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	var spikes := _put_trap(main, "spike_trap", Vector2(640.0, 464.0))
	_put_trap(main, "needle_trap", Vector2(820.0, 464.0))
	player.global_position = Vector2(520.0, 480.0)
	player.facing = 1
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(同 63: 别停在快捷栏的格子上)
	await _step(4)
	await _shot("63h_trap_armed")
	player.global_position = spikes.area().get_center() + Vector2(0.0, 6.0)
	await _until(func() -> bool: return spikes.state == Trap.State.FIRE, 240)
	await _step(4)
	await _shot("63i_trap_fire")
	await _drop(main)

	# 63j ~ 63n. 特效表里的五种(配置里写了 hit / crit / miss / die / level_up; 没写的 swing 还是程序画的挥砍), 都在单房间里一剑砍出来
	var strike = func(shot_name: String, id: String, hp: int, at: Vector2, stands: Vector2, crit: float, evade: float, level_up: bool) -> void:
		var one: Node2D = await _spawn_single()
		var who: Player = _game(one).player
		one.get_node("Battle").debug_draw = false
		var target: Monster = _spawn_monster_at(one, id, at, hp)
		target.evasion = evade
		who.global_position = stands
		who.facing = 1
		who.crit_rate = crit
		if level_up:
			who.exp = CharacterDB.exp_to_next(1) - CharacterDB.monster_exp(5, 1, 1)
		await _step(6)
		Input.action_press("attack")
		await _step(1)
		Input.action_release("attack")
		await _step(11)   # 第 6 ~ 7 帧那一下已经落了, 再等几帧飘字升起来
		await _shot(shot_name)
		await _step(40)
		await _drop(one)
	await strike.call("63j_fx_hit", "slime", 500, Vector2(720, 464), Vector2(620, 464), 0.0, 0.0, false)
	await strike.call("63k_fx_crit", "slime", 500, Vector2(720, 464), Vector2(620, 464), 100.0, 0.0, false)
	await strike.call("63l_fx_miss", "mirage_slime", 0, Vector2(470, 416), Vector2(400, 416), 0.0, 1000.0, false)
	await strike.call("63m_fx_die", "slime", 13, Vector2(720, 464), Vector2(620, 464), 0.0, 0.0, false)
	await strike.call("63n_fx_level_up", "slime", 13, Vector2(720, 464), Vector2(620, 464), 0.0, 0.0, true)

	# 63o. 地上的东西: 带掉落图的装备躺在地上是那张图(炉火之刃), 没写的是图标(铁剑), 金币堆也是一张图
	main = await _spawn_single()
	player = _game(main).player
	main.get_node("Battle").debug_draw = false
	var room: Room = _dungeon(main).room
	var spot: Vector2 = room.world.to_local(Vector2(540.0, 500.0))
	GroundItem.place(room.world, room.arena, spot, ItemStack.new(ItemDB.item("drop_art_blade")))
	GroundItem.place(room.world, room.arena, spot + Vector2(110.0, 0.0), ItemStack.new(ItemDB.item("iron_sword")))
	GroundGold.place(room.world, room.arena, spot + Vector2(220.0, 0.0), 25)
	player.global_position = Vector2(400.0, 520.0)
	player.facing = 1
	await _step(50)   # 等弹出来落定
	await _shot("63o_drop_pictures")
	await _drop(main)

	# 63p. 物品栏窗口里停在带掉落图的装备上: 格子里和提示框里的图标是从掉落图上裁出来的一块
	main = await _spawn()
	player = _game(main).player
	var items: CanvasLayer = main.get_node("ItemUI")
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.inventory.add(ItemDB.item("drop_art_blade"))
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(items.slot_view(_ref_of(player.inventory, "drop_art_blade")).get_global_rect().get_center())
	await _step(2)
	await _shot("63p_icon_from_drop")
	await _mouse_move(OUTSIDE)
	await _press("toggle_inventory")
	await _step(2)

	# 63q / 63r. 选项窗口 Game 页下面的三条音量(音乐 / 音效 / 配音): 拖到别的数, 旁边的数跟着变; 63r 中文
	var sys: SystemUI = main.get_node("SystemUI")
	await _press("ui_cancel")
	await _step(2)
	await _mouse_click(sys.menu_button(0).get_global_rect().get_center())
	await _step(2)
	sys.volume_slider("bgm").value = 40.0
	sys.volume_slider("sfx").value = 75.0
	await _step(2)
	await _mouse_move(MENU_IDLE)
	await _shot("63q_options_volume")
	I18n.set_locale("zh_CN")
	await _step(4)
	await _mouse_move(MENU_IDLE)
	await _shot("63r_options_volume_zh")
	I18n.set_locale("en")
	await _step(4)
	Settings.reset_options()
	Sound.apply_volumes()
	await _drop(main)

	# 63s. 特效表里配了 swing 的时候(探针: 真的表里没有): 挥砍不画程序画的弧光, 放表里那一段(跟着朝向翻); 打中那一下还是表里的 hit
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	FxDB._reset()
	FxDB._parse({"effects": {"hit": {"sheet": "res://assets/fx/spark.png", "frame": [48, 48], "fps": 20}, \
		"swing": {"image": "res://assets/fx/glow.png", "time": 0.3, "facing": true}}})
	FxDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var slime: Monster = _spawn_monster_at(main, "slime", Vector2(720, 464), 500)
	player.global_position = Vector2(600, 464)
	player.facing = 1
	await _step(6)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(9)
	await _shot("63s_table_swing")
	await _step(40)
	await _drop(main)
	FxDB._reset()
	FxDB.ensure_loaded()

	# 63t / 63u. 整套皮肤(探针: 真的皮肤表里只写了鼠标和选人界面的背景图): 字体、面板和按钮的九宫格图、三条状态条的填充图。
	# 63t 城镇里开着物品栏窗口, 63u 系统菜单里打开的选项窗口
	SkinDB._reset()
	SkinDB._parse({"font": "res://assets/fonts/placeholder.fnt", "font_size": 18, "cursor": "res://assets/ui/skin/cursor.png", \
		"title_bg": "res://assets/ui/title_bg.png", "panel": {"image": "res://assets/ui/skin/panel.png", "margin": 10}, \
		"button": {"image": "res://assets/ui/skin/button.png"}, \
		"bars": {"hp": "res://assets/ui/skin/hp_fill.png", "mp": "res://assets/ui/skin/mp_fill.png", "exp": "res://assets/ui/skin/exp_fill.png"}})
	SkinDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	main = await _spawn()
	items = main.get_node("ItemUI")
	sys = main.get_node("SystemUI")
	battle = main.get_node("Battle")
	battle.debug_draw = false
	await _step(170)
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(OUTSIDE)
	await _shot("63t_skin")
	await _press("toggle_inventory")
	await _press("ui_cancel")
	await _step(2)
	await _mouse_click(sys.menu_button(0).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(MENU_IDLE)
	await _shot("63u_skin_options")
	await _drop(main)
	SkinDB._reset()
	SkinDB.ensure_loaded()
	UiKit.install_skin(get_tree())

	# 63v. 世界地图的底图(探针: world.json 顶上的 map, 真的配置里没写): 换掉程序画的海, 陆地 / 路 / 名字照旧画在它上面
	main = await _spawn()
	battle = main.get_node("Battle")
	battle.debug_draw = false
	WorldDB._map = Art.parse_backdrop("res://assets/ui/world_map_test.png", "probe", quiet)
	await _step(170)
	await _press("toggle_world_map")
	await _step(6)
	await _shot("63v_world_map_backdrop")
	WorldDB._map = {}
	await _drop(main)
