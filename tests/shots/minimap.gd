extends "res://tests/capture_base.gd"
## 截图的一组: minimap。只拍这一组: 命令后面加 -- --part=minimap
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 77 ~ 77g. 地城小地图(任务 62; 只拍这一段: 命令后面加 -- --part=minimap)。一个房间一个一样大的方块, 按格子紧挨着排,
## 相通的房间边对着边(连线横平竖直, 不出斜线); Boss 房红、精英房橙、奇遇房紫, 走过的白、相通但没去过的暗、没发现的不画,
## 当前房间描金边(普通房当前时涂金); 方块里不写字。用的都是 thunder_ruins(9 个房间, 种子 2024):
## 77 是刚进地牢(地图上只有起点房、走得通的几间和 Boss 房)、77b 是走了一半(从起点数深度到一半的房间都走过)、
## 77c 是全都走过、77d 是近看 77c 的小地图(放大 3 倍)、77e 是人物站在 Boss 房里(红底金边, 近看)、
## 77f 是 25 个房间的 ancient_ruins 全都走过(方块缩小才装得下, 近看)、77g 是真正玩的时候的样子(没有说明面板; 走了一半)
func _capture_minimap() -> void:
	var thunder := WorldDB.dungeon("thunder_ruins")
	var main: Node2D = await _spawn()
	var hud: CanvasLayer = main.get_node("HUD")
	main.get_node("Battle").debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(同 63: 别停在快捷栏的格子上)
	var d := await _enter_dungeon(main, thunder, _layout(thunder))
	await _step(170)   # 等地牢名的横幅淡掉
	_pacify(main)
	await _shot("77_minimap_start")
	# 走了一半: 从起点房数, 深度不超过一半的房间都走过(每个房间都进去一趟), 人物最后站在半道上的那间里
	var depth: Dictionary = d.layout.distances_from(d.layout.start_cell)
	var deepest := 0
	for c in d.layout.cells:
		deepest = maxi(deepest, int(depth.get(c, 0)))
	var order: Array[Vector2i] = []
	order.assign(d.layout.cells)
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return int(depth.get(a, 0)) < int(depth.get(b, 0)))
	var halfway: Array[Vector2i] = []
	for c in order:
		if int(depth.get(c, 0)) <= deepest / 2:
			halfway.append(c)
	for c in halfway:
		d.jump_to(c)
		await _step(2)
		_pacify(main)
	d.jump_to(halfway[halfway.size() - 1])
	await _step(170)   # 等进房间的横幅淡掉
	_pacify(main)
	await _shot("77b_minimap_halfway")
	for c in order:
		d.jump_to(c)
		await _step(2)
		_pacify(main)
	d.jump_to(d.layout.start_cell)
	await _step(170)
	_pacify(main)
	await _shot("77c_minimap_explored")
	await _shot_zoom("77d_minimap_zoom", (hud._dungeon_column.get_global_rect() as Rect2).grow(12.0), 3)
	# 人物在 Boss 房里: 红底金边
	d.jump_to(d.layout.boss_cell)
	await _step(170)
	_pacify(main)
	await _shot_zoom("77e_minimap_boss_room", (hud._dungeon_column.get_global_rect() as Rect2).grow(12.0), 3)
	await _drop(main)

	# 25 个房间的地牢: 方块缩小才装得下
	var ruins := WorldDB.dungeon("ancient_ruins")
	main = await _spawn()
	hud = main.get_node("HUD")
	main.get_node("Battle").debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(同 63: 别停在快捷栏的格子上)
	d = await _enter_dungeon(main, ruins, _layout(ruins))
	await _step(170)
	for c in d.layout.cells:
		d.jump_to(c)
		await _step(2)
		_pacify(main)
	d.jump_to(d.layout.start_cell)
	await _step(170)
	_pacify(main)
	await _shot_zoom("77f_minimap_big_dungeon", (hud._dungeon_column.get_global_rect() as Rect2).grow(12.0), 3)
	await _drop(main)

	# 真正玩的时候的样子: 没有说明面板; 走了一半
	Game.dev_mode = false
	main = await _spawn()
	hud = main.get_node("HUD")
	main.get_node("Battle").debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(同 63: 别停在快捷栏的格子上)
	d = await _enter_dungeon(main, thunder, _layout(thunder))
	await _step(170)
	depth = d.layout.distances_from(d.layout.start_cell)
	deepest = 0
	for c in d.layout.cells:
		deepest = maxi(deepest, int(depth.get(c, 0)))
	for c in order:
		if int(depth.get(c, 0)) <= deepest / 2:
			d.jump_to(c)
			await _step(2)
			_pacify(main)
	d.jump_to(d.layout.start_cell)
	await _step(170)
	_pacify(main)
	await _shot("77g_minimap_play")
	await _drop(main)
	Game.dev_mode = true
