extends "res://tests/capture_base.gd"
## 截图的一组: dungeon_generation。整套才拍(没有 --part)
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 11j ~ 11l. 地城生成的改进。
## 11j. 3 个房间的地城, 8 x 6 的网格: 以前有一成多退回兜底的长法(起点房 / Boss 房不一定只有一扇门), 现在是
##      起点房 → 中间的房间 → Boss 房, 贴着网格相对的两条边(日志里印着布局)
func _capture_dungeon_generation() -> void:
	var allow := func(id: String, from := 0.0) -> GameData.SpawnDef:
		var s := GameData.SpawnDef.new()
		s.id = id
		s.from = from
		return s
	var small := GameData.DungeonDef.new("capture_small", "Capture Small", 1, 3, Vector2i(8, 6))
	small.monsters = [allow.call("slime"), allow.call("ogre", 0.35)]
	small.boss = "ogre_boss"
	small.boss_minions = [allow.call("slime")]
	var main := await _spawn()
	var d := await _enter_dungeon(main, small, _layout(small))
	await _step(4)
	await _shot("11j_small_dungeon")
	await _drop(main)

	#   S333.    起点(0, 0), 右边是 3 x 3 的大房间(上下都挨着一格的房间), 再往右一格是去 Boss 房的过道
	#    333      门按锚格算(任务 62): 大房间的锚格在左上角, 门是起点房那一扇和上面那一排的中间一扇(过道 / Boss 房 / 精英房是另拍的, 这儿只拍大房间)
	#   E333BBB
	var layout := DungeonLayout.from_rooms([
		RoomDef.new(Vector2i.ZERO), RoomDef.new(Vector2i(1, 0), Vector2i(3, 3), RoomDef.Kind.NORMAL, Vector2i.ZERO), RoomDef.new(Vector2i(5, 2), Vector2i(3, 2), RoomDef.Kind.BOSS),
		RoomDef.new(Vector2i(0, 2), Vector2i.ONE, RoomDef.Kind.ELITE), RoomDef.new(Vector2i(4, 1)), RoomDef.new(Vector2i(4, 2)),
	], Vector2i.ZERO, Vector2i(5, 2))
	for x in range(1, 4):
		layout.add_room(RoomDef.new(Vector2i(x, -1)))
		layout.add_room(RoomDef.new(Vector2i(x, 3)))
	layout.rng_seed = 3
	var def := GameData.DungeonDef.new("capture_big", "Capture Big", 1, 6)
	def.monsters = [allow.call("slime"), allow.call("spore_slime"), allow.call("ogre", 0.35)]
	def.elites = [allow.call("ogre")]
	def.boss = "ogre_boss"
	def.boss_minions = [allow.call("slime")]
	main = await _spawn()
	var game := _game(main)
	var battle := main.get_node("Battle")
	var hud: CanvasLayer = main.get_node("HUD")
	d = await _enter_dungeon(main, def, layout)
	# 11k / 11l. 3 x 3 的大房间: 镜头缩到正好装下整个房间, 左上 / 右上两个面板先藏起来(不然盖住上面一排单元)。
	#      怪一进来就定住(AI 关掉), 还站在出生的地方
	d.jump_to(Vector2i(2, 0))
	_pacify(main)   # 先定住再推帧: 怪要站在刷出来的那一刻的位置上
	await _step(2)
	_move_to(d, d.room.center)
	d.camera.zoom = Vector2.ONE / 3.0
	battle.debug_draw = false
	hud.set_panels_hidden(true)   # 三块面板整个收起来(显不显示 HUD 每帧都在定, 不能从这儿直接改 visible)
	await _step(4)
	await _shot("11k_big_room_obstacles")
	# 11l. 开着调试绘制: 淡紫色的框 = 每扇门内侧的留空(按房间的大小放大), 淡蓝色的框 = 怪物的堆, 橙色 = 障碍
	battle.debug_draw = true
	await _step(1)
	await _shot("11l_big_room_keep_outs")
	print("big room: %d obstacles, %d packs, %d monsters" % [_obstacles_of(d.room), d.room.packs.size(), d.room.monsters.size()])
	await _drop(main)
