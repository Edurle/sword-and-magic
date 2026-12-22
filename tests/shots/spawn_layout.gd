extends "res://tests/capture_base.gd"
## 截图的一组: spawn_layout。整套才拍(没有 --part)
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 11g ~ 11i / 15e. 刷怪的进阶: 一个测试用的地牢(起点(0, 0), 右边是 3 x 2 的大房间、上面是一格的精英房、左边是 3 x 2 的 Boss 房——
## 门按锚格算(任务 62), 3 x 2 的大房间挨着两头的门长不宽, 所以 Boss 房挨着起点房: 起点 ↔ 大房间、起点 ↔ 精英房、起点 ↔ Boss 房),
## 每个单元 200 怪物值。大房间里怪按单元分堆(一个单元一堆; 11g / 11h 缩小了拍整个房间, 两个面板先藏起来);
## 远程怪站在自己那一堆的后半边(11i 近看下面一排的一堆, 开着调试绘制); 精英房固定 2 只精英 + 照普通房间取的小怪(15e)
func _capture_spawn_layout() -> void:
	var allow := func(id: String, from := 0.0) -> GameData.SpawnDef:
		var s := GameData.SpawnDef.new()
		s.id = id
		s.from = from
		return s
	var def := GameData.DungeonDef.new("capture_packs", "Capture Packs", 1, 3)
	def.monsters = [allow.call("slime"), allow.call("spore_slime"), allow.call("ogre", 0.35)]
	def.elites = [allow.call("ogre")]
	def.elite_count = Vector2i(2, 2)
	def.monster_budget = 200
	def.boss = "ogre_boss"
	def.boss_minions = [allow.call("slime")]
	var layout := DungeonLayout.from_rooms([
		RoomDef.new(Vector2i.ZERO), RoomDef.new(Vector2i(1, 0), Vector2i(3, 2), RoomDef.Kind.NORMAL, Vector2i.ZERO),
		RoomDef.new(Vector2i(-3, -1), Vector2i(3, 2), RoomDef.Kind.BOSS, Vector2i(2, 0)),
		RoomDef.new(Vector2i(0, -1), Vector2i.ONE, RoomDef.Kind.ELITE),
	], Vector2i.ZERO, Vector2i(-3, -1))
	layout.rng_seed = 3
	var main := await _spawn()
	var game := _game(main)
	var battle := main.get_node("Battle")
	var hud: CanvasLayer = main.get_node("HUD")
	var d := await _enter_dungeon(main, def, layout)
	# 11g. 3 x 2 的大房间: 怪一进来就定住(AI 关掉), 还站在出生的地方 —— 一个单元一堆。镜头缩到正好装下整个房间;
	#      左上 / 右上两个面板先藏起来(不然盖住上面一排单元), 拍完 11h 再放回来
	d.jump_to(Vector2i(2, 0))
	_pacify(main)   # 先定住再推帧: 怪要站在刷出来的那一刻的位置上(推过帧它们已经按随机方向逛开几像素了)
	await _step(2)
	_move_to(d, d.room.center)
	d.camera.zoom = Vector2.ONE / 3.0
	battle.debug_draw = false
	hud.set_panels_hidden(true)   # 三块面板整个收起来(显不显示 HUD 每帧都在定, 不能从这儿直接改 visible)
	await _step(4)
	await _shot("11g_room_packs")
	# 11h. 开着调试绘制: 淡蓝色的框是每一堆的范围
	battle.debug_draw = true
	await _step(1)
	await _shot("11h_room_packs_debug")
	d.camera.zoom = Vector2.ONE
	hud.set_panels_hidden(false)
	# 11i. 近看下面一排里的一堆(上面一排的那几堆在镜头里被两个面板盖着): 有远程的孢子史莱姆的堆里站得最靠下的那一堆。
	# 淡蓝色的框(调试绘制)是这一堆的范围: 远程的孢子史莱姆站在框的上一半(靠后墙), 史莱姆 / 食人魔前后都有。
	# 人物站在这一堆右边的空地上, 镜头跟过来
	var best := -1
	var best_key := Vector3i(-1, -1, -1)
	for i in d.room.packs.size():
		var mine: Rect2 = d.room.packs[i]
		if mine.get_center().y < d.room.center.y:
			continue   # 只看下面一排
		var n := 0
		var ranged := 0
		for k in d.room.pack_of.size():
			if d.room.pack_of[k] == i:
				n += 1
				ranged += 1 if d.room.monsters[k].def.id == "spore_slime" else 0
		var key := Vector3i(ranged, int(mine.get_center().y), n)   # 先比远程怪几只, 再比站得低不低, 最后比怪多不多
		if key > best_key:
			best_key = key
			best = i
	var pack: Rect2 = d.room.packs[best]
	var ground: Rect2 = d.room.arena.ground_rect()
	var stand := Vector2(pack.end.x + 90.0, pack.get_center().y + 40.0)
	stand.x = clampf(stand.x, ground.position.x + 80.0, ground.end.x - 80.0)
	stand.y = clampf(stand.y, ground.position.y + 40.0, ground.end.y - 40.0)
	_move_to(d, d.room.to_global(stand))
	game.player.facing = -1
	await _step(4)
	await _shot("11i_pack_ranged")
	await _drop(main)

	# 15e. 精英房 = 固定 2 只精英(地牢的 elite_count: 2)+ 照普通房间取的小怪(房间的怪物值全给小怪: 200 = 10 只史莱姆)。
	#      两只精英绿名、一直显示, 进房间时报一下名字; 右上角的怪物值比房间的多出两只精英的 100
	var plain := GameData.DungeonDef.new("capture_elite_pair", "Capture Elite Pair", 1, 3)
	plain.monsters = [allow.call("slime")]
	plain.elites = [allow.call("ogre")]
	plain.elite_count = Vector2i(2, 2)
	plain.monster_budget = 200
	main = await _spawn()
	layout.rng_seed = 14   # 这个种子下两只精英都站在房间的下半截, 头顶的绿名不被上面两个面板挡住
	d = await _enter_dungeon(main, plain, layout)
	d.jump_to(Vector2i(0, -1))
	_pacify(main)
	await _step(2)
	main.get_node("Battle").debug_draw = false
	await _step(4)
	await _shot("15e_elite_room_pair")
	await _drop(main)
