extends "res://tests/capture_base.gd"
## 截图的一组: framing(任务 120: 大角色 + 动态镜头 + 多层视差)。只拍这一组: 命令后面加 -- --part=framing
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行
##
## 99 ~ 99o. 镜头按局面推拉(任务 120), 三块面板和说明面板都收起来(真正玩的时候的样子)。整套截图里镜头钉在 zoom 1(tests/capture.gd 开头,
## CameraRig.test_mode), 这一组拍的就是推拉: 每开一局解开(_live):
## 99 是城镇里探索的那一档(x1.2, 人物占画面高度的 48%), 人物站在街心; 99b 是人物走到街区的右边: 镜头在街区里往右挪了一点, 画面不出街区;
## 99c 是走进一个有怪的房间(地牢 73 那一组也是这样进的房间): 头 0.5 秒镜头停在稍近的那一档(x1.2), 99d 是开打了: 拉回 x1.0(人物 40%);
## 99e 是 3 x 2 的大房间里人物跟前 8 只怪: 围攻(x0.9, 人物 36%), 99f 是跟前有 Boss: Boss 战(x0.85, 人物 34%),
## 99g 是同一个画面开着调试绘制(洋红的虚线框 = 死区, 上面写着 boss x0.85; 洋红的横线 = 画面最多越过房间上沿的地方);
## 99h 是在一屏的房间里跳到最高点: 镜头跟着往上, 99i 是贴着后墙跳: 画面越过房间上沿, 背景图 / 后墙最上面一行接着画上去;
## 99j 是人物打死精英的那一下(击杀特写: 慢动作, 镜头推到 x1.3 对着人物和它中间的那一点), 99k 是必杀技特写(x1.6, 人物 64%; 这里是直接调镜头的
## closeup——真表里还没有标了 camera 的技能);
## 99l / 99m 是多层视差的程序画法(城镇的一个街区不配背景图: 天空 + 远山 + 空气透视 + 近山, 远山 0.3、近山 0.6): 人物在街区左边 / 右边各一张,
## 镜头挪开之后远山挪得少、近山挪得多; 99n / 99o 是地牢的大房间(3 x 2)里配了背景图(毒沼泽地牢真表里 default 那一张, 内存里的探针):
## 比一屏大的房间背景图横着一块一块接着铺, 镜头在房间的左端 / 右端各一张(后墙 / 地面的程序画法没动: 那是一面墙, 不分远近)
## 死区那一组(76 ~ 76e)在 tests/shots/camera.gd。

## 三间一屏的房: 起点房(不刷怪) → 刷史莱姆的房间 → Boss 房(不进去: 刷怪的那间不能是 Boss 房, 没配 Boss 的话一进门就通关、出横幅)
func _entry_rooms() -> DungeonLayout:
	return DungeonLayout.from_rooms([RoomDef.new(Vector2i.ZERO), RoomDef.new(Vector2i(1, 0)), RoomDef.new(Vector2i(2, 0))], Vector2i.ZERO, Vector2i(2, 0))

## 手工摆的大房间(同测试的 _wide_layout): 3 x 2 的起点房 + 右边 1 x 2、下面 2 x 1 的房间
func _big_rooms() -> DungeonLayout:
	var layout := DungeonLayout.from_rooms([
		RoomDef.new(Vector2i(0, 0), Vector2i(3, 2), RoomDef.Kind.NORMAL, Vector2i(2, 1)),
		RoomDef.new(Vector2i(3, 1), Vector2i(1, 2), RoomDef.Kind.NORMAL),
		RoomDef.new(Vector2i(1, 2), Vector2i(2, 1), RoomDef.Kind.NORMAL, Vector2i(1, 0)),
	], Vector2i(0, 0), Vector2i(3, 1))
	layout.add_door(Vector2i(1, 2), DungeonLayout.Dir.RIGHT, Vector2i(3, 1), 2.0 + 464.0 / 720.0)
	return layout

## 当前房间的局部坐标 -> 世界坐标(底座里没有, 这一组自己带一个)
func _at(main: Node2D, local: Vector2) -> Vector2:
	return (_dungeon(main).room as Node2D).to_global(local)

## 这一组拍的是推拉: 整套截图里镜头钉在 zoom 1(CameraRig.test_mode), 每开一局解开, 让它按真正的规矩走
func _live(main: Node2D) -> void:
	(_game(main).camera as CameraRig).unpin()

## 人物摆到当前房间的 local 处, 朝右, 按住 action 走到开始换房间为止(松开)。返回有没有走进门
func _walk_into(main: Node2D, action: String, local: Vector2) -> bool:
	var player := _game(main).player
	player.global_position = _at(main, local)
	player.velocity = Vector2.ZERO
	player.facing = 1
	Input.action_press(action)
	var started := false
	for i in 120:
		await _step(1)
		var d := _dungeon(main)
		if d.transitioning:
			started = true
			break
	Input.action_release(action)
	return started

func _capture_framing() -> void:
	Game.dev_mode = false
	var town_test := "res://assets/backgrounds/town/market_square.png"

	# --- 城镇: 探索的那一档(x1.2)
	var main: Node2D = await _spawn()
	_live(main)
	var game := _game(main)
	var rig := game.camera
	var town := game.place as PlaceMap
	var player := game.player
	await _clear_view(main)
	await _step(60)   # 等街区名的横幅淡掉、镜头推完
	player.global_position = town.current.to_global(Vector2(640.0, 520.0))
	rig.focus_on(player.global_position)
	await _step(10)
	await _shot("99_town_explore")
	player.global_position = town.current.to_global(Vector2(1180.0, 520.0))
	await _step(6)
	await _shot("99b_town_explore_edge")

	# --- 多层视差(程序画的): 这个街区不要背景图 = 天空 + 远山 + 近山。人物在街区两边各拍一张
	var square := town.current
	var kept: Dictionary = square.arena.bg
	square.arena.bg = {}
	player.global_position = square.to_global(Vector2(160.0, 520.0))
	rig.focus_on(player.global_position)
	await _step(8)
	await _shot("99l_parallax_town_left")
	player.global_position = square.to_global(Vector2(1120.0, 520.0))
	await _step(6)
	await _shot("99m_parallax_town_right")
	square.arena.bg = kept
	await _drop(main)

	# --- 走进有怪的房间: 头 0.5 秒稍近(x1.2), 开打了拉回 x1.0
	main = await _spawn()
	_live(main)
	game = _game(main)
	rig = game.camera
	player = game.player
	var def := GameData.DungeonDef.new("capture_framing", "Framing", 1, 2, Vector2i(5, 5))
	var spawn := GameData.SpawnDef.new()
	spawn.id = "slime"
	def.monsters = [spawn]
	var d := await _enter_dungeon(main, def, _entry_rooms())
	await _clear_view(main)
	main.get_node("HUD").hide_banner()
	await _step(20)
	var went := await _walk_into(main, "move_right", Vector2(900.0, 464.0))
	await _step(20)   # 滑动 0.3 秒走完
	_pacify(main)
	_hold_still(main)
	await _step(4)
	await _shot("99c_room_entry_close")
	await _step(45)   # 进房间头 0.5 秒过完, 推拉 0.4 秒也推完
	_hold_still(main)
	await _shot("99d_room_fight")
	await _drop(main)

	# --- 大房间(3 x 2): 围攻 x0.9、Boss 战 x0.85
	main = await _spawn()
	_live(main)
	game = _game(main)
	rig = game.camera
	player = game.player
	d = await _enter_dungeon(main, GameData.DungeonDef.new("capture_framing_big", "Framing Big", 1, 3, Vector2i(5, 5)), _big_rooms())
	await _clear_view(main)
	main.get_node("HUD").hide_banner()
	await _step(60)
	var room := d.room
	var centre := room.center
	player.global_position = centre
	rig.focus_on(centre)
	var spots := [Vector2(-330, -60), Vector2(-190, 50), Vector2(-90, -70), Vector2(110, 60), Vector2(230, -50), Vector2(350, 40), Vector2(-450, 30), Vector2(470, -30)]
	for i in spots.size():
		var m := _spawn_monster(main, "slime" if i != 6 else "ogre", centre + (spots[i] as Vector2))
		m.facing = -1 if (spots[i] as Vector2).x > 0.0 else 1
		room.monsters.append(m)
	_pacify(main)
	_hold_still(main)
	await _step(45)
	await _shot("99e_swarm")
	var boss := _spawn_monster(main, "ogre_boss", centre + Vector2(420.0, -40.0))
	boss.rank = Monster.Rank.BOSS
	boss.facing = -1
	room.monsters.append(boss)
	_pacify(main)
	_hold_still(main)
	await _step(45)
	await _shot("99f_boss")
	main.get_node("Battle").debug_draw = true
	await _step(2)
	await _shot("99g_boss_debug")
	main.get_node("Battle").debug_draw = false
	await _drop(main)

	# --- 地牢的大房间里配了背景图(毒沼泽地牢真表里 default 那张 marsh_hall; 布局和摆怪都是探针, 不刷怪): 横着一块一块接着铺, 镜头在房间的左端 / 右端
	main = await _spawn()
	_live(main)
	game = _game(main)
	rig = game.camera
	player = game.player
	var hall := GameData.DungeonDef.new("capture_framing_hall", "Framing Hall", 1, 3, Vector2i(5, 5))
	hall.bg = WorldDB.dungeon("poison_marsh").bg
	d = await _enter_dungeon(main, hall, _big_rooms())
	await _clear_view(main)
	main.get_node("HUD").hide_banner()
	await _step(60)
	room = d.room
	centre = room.center
	player.global_position = centre + Vector2(-1200.0, 40.0)
	rig.focus_on(player.global_position)
	await _step(CameraRig.ZOOM_TIME * 60.0 + 2.0)
	await _shot("99n_dungeon_backdrop_left")
	player.global_position = centre + Vector2(1200.0, 40.0)
	rig.focus_on(player.global_position)
	await _step(4)
	await _shot("99o_dungeon_backdrop_right")
	await _drop(main)

	# --- 一屏的房间里跳起来: 镜头往上跟(战斗那一档 x1, 跟前有一只怪); 贴着后墙跳, 画面越过房间上沿
	main = await _spawn_single()
	_live(main)
	game = _game(main)
	rig = game.camera
	player = game.player
	d = _dungeon(main)
	room = d.room
	await _clear_view(main)
	var foe := _spawn_monster(main, "slime", Vector2(900.0, 464.0))
	room.monsters.append(foe)
	_pacify(main)
	_hold_still(main)
	await _step(45)
	player.global_position = _at(main, Vector2(560.0, 464.0))
	rig.focus_on(player.global_position)
	await _step(6)
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(19)
	await _shot("99h_jump_follow")
	await _step(70)
	player.global_position = _at(main, Vector2(560.0, 356.0))
	rig.focus_on(player.global_position)
	await _step(6)
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(19)
	await _shot("99i_jump_back_wall")
	await _step(70)

	# --- 击杀特写: 人物这一边打死一只精英
	rig.kill_cam = true
	player.global_position = _at(main, Vector2(560.0, 464.0))
	rig.focus_on(player.global_position)
	var elite := _spawn_monster(main, "ogre", Vector2(700.0, 464.0))
	elite.rank = Monster.Rank.ELITE
	room.monsters.append(elite)
	_pacify(main)
	_hold_still(main)
	await _step(6)
	_pin_random(1201)
	Strike.open(room.world, room.arena, player, AttackDef.make({"damage": 9999, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0}))
	await _step(18)   # 慢动作里推到 x1.3, 停在击杀特写的中段
	await _shot("99j_kill_cam")
	await _step(90)
	rig.kill_cam = false

	# --- 必杀技特写(x1.6): 直接调镜头的 closeup(真表里还没有标了 camera 的技能)
	rig.closeup(1.2)
	await _step(45)
	await _shot("99k_ultimate")
	await _step(60)
	await _drop(main)
	Game.dev_mode = true
