extends "res://tests/harness.gd"
## 测试的主题之一: 地城 / 小地图 / 城镇 / 世界地图 / 解锁 / 游戏流程 / 奇遇房。
## 共用的辅助函数在 tests/harness.gd(这个文件继承它); 新加的测试写在这里, 再到 tests/run_tests.gd 的 SUITE 里登记。

## 奇遇房的测试布局: 起点房在原点, Boss 房在它上面; 左 / 右 / 下各一个奇遇房(都只挨着起点房)
const EVENT_LEFT := Vector2i(-1, 0)

const EVENT_RIGHT := Vector2i(1, 0)

const EVENT_DOWN := Vector2i(0, 1)

## 把玩家摆到 portal 前面, 朝门里一直走, 直到走进门洞(城镇里的门: 大地图打开; 或走满 max_frames 帧)。返回是否触发了。
func _walk_into_portal(main: Node2D, portal: Portal, max_frames := 60) -> bool:
	var game := _game(main)
	var player := game.player
	player.global_position = Vector2(portal.global_position.x, portal.base_y() + 72.0)
	player.velocity = Vector2.ZERO
	Input.action_press("move_up")
	var started := false
	for i in max_frames:
		await _step(1)
		if game.transitioning or game.world_map_open:
			started = true
			break
	Input.action_release("move_up")
	return started

## 在大地图上点地牢 d 的图片。图片只在它所属大陆的大陆地图上才有: 看世界地图的时候先点那块大陆(放大到它的大陆地图,
## 选中它和它的第一个地牢), 放大看着别的大陆的时候先用左上角的「世界地图」回到世界地图; 然后点 d 的图片
func _click_dungeon(map: WorldMapUI, d: GameData.DungeonDef) -> void:
	var owner: GameData.AreaDef = WorldDB.area_of(d.id)
	if map.zoomed_area() != owner:
		if map.zoomed_area() != null:
			await _mouse_click(map.back_button().get_global_rect().get_center())
			await _step(1)
		await _mouse_click(map.area_center(owner))
		await _step(1)
	await _mouse_click(map.marker_center(d))
	await _step(1)

## 城镇的定义里通向 area_id 这个区域的门一共几扇
func _gates_to(town: GameData.MapDef, area_id: String) -> int:
	var n := 0
	for p in town.places:
		for portal in p.portals:
			if portal.target_id == area_id:
				n += 1
	return n

## 怪物在怪物表里的原始数值 [生命, 攻击](还没有按地牢的等级 / 难度加强)
func _base_stats(m: Monster) -> Vector2i:
	return Vector2i(m.def.hp, m.def.attack.damage)

# ---------------------------------------------------------------- 地城: 门 / 切换 / 上锁 / 通关
func _test_dungeon() -> void:
	var main := await _spawn_main()
	var d := _dungeon(main)
	var player := _player(main)
	d.build(DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(2)
	var arena: Arena = d.room.arena
	_check(d.cell == START and d.layout.room_count() == 5 and d.layout.is_fully_connected(), "START: the dungeon is built from the layout (5 rooms, all connected)")
	_check(arena.doors.size() == 4, "START: the start room has a door in every direction where the layout has a room")
	_check(not arena.doors_locked and d.cleared.has(START), "START: the start room is empty, so its doors are open")
	_check(d.room.live_monster_count() == 0 and not d.room.had_monsters, "START: the start room spawns no monsters")
	_check(player.get_parent() == d.room.world and player.arena == arena and player.can_use_doors, "START: the player lives in the start room's world and may use doors")
	_check(d.camera.is_current() and d.camera.global_position.distance_to(d.room.position + Dungeon.ROOM_SIZE * 0.5) < 0.01, "START: the camera is centred on the start room")
	_check(d.room.monsters.all(func(m: Monster) -> bool: return not m.can_use_doors), "START: monsters may not use doors")

	# 擦着边缘走, 但不在门洞范围里: 不会切换房间(边缘卡位按包围盒算, 脚底可以探出边缘一点)
	player.global_position = _at(main, Vector2(120, 380))
	Input.action_press("move_left")
	await _step(30)
	Input.action_release("move_left")
	_check(d.cell == START and not d.transitioning and player.bounds.position.x >= arena.ground_rect().position.x - 0.01, "DOOR: walking along the left edge outside the door's range does not change room (x=%.1f)" % player.global_position.x)
	player.global_position = _at(main, Vector2(200, 400))
	Input.action_press("move_up")
	await _step(30)
	Input.action_release("move_up")
	_check(d.cell == START and player.global_position.y >= arena.ground_rect().position.y, "DOOR: walking along the back edge outside the door's range does not change room (y=%.1f)" % player.global_position.y)
	# 只贴着墙边纵向走过门洞范围(不往门里推): 不会被门洞粘住, 也不会切换房间
	player.global_position = _at(main, Vector2(150, 360))
	Input.action_press("move_left")
	await _step(16)
	Input.action_release("move_left")
	var x_edge := player.global_position.x
	Input.action_press("move_down")
	await _step(30)
	Input.action_release("move_down")
	_check(d.cell == START and not d.transitioning and player.global_position.y > 500.0 and absf(player.global_position.x - x_edge) < 33.0,
		"DOOR: sliding along the edge through the door's range without pushing into it does not change room (x=%.1f y=%.1f)" % [player.global_position.x, player.global_position.y])

	# 走进左门 -> 左边的房间
	var old_room := d.room
	var went: bool = await _walk_into_door(main, DungeonLayout.Dir.LEFT, Vector2(130, 484))
	_check(went, "TRAVEL: walking into an open door starts a room change")
	_check(d.cell == Vector2i(-1, 0) and d.transitioning and player.input_locked, "TRAVEL: the target is the room behind that door, input is locked while sliding")
	_pacify(main)
	await _step(30)
	var local := d.room.to_local(player.global_position)
	_check(not d.transitioning and not player.input_locked, "TRAVEL: the room change ends after the camera slide")
	_check(local.distance_to(Vector2(1184.0 - 112.0, 484.0)) <= 1.0, "TRAVEL: the player arrives at the opposite door, keeping its offset inside the doorway (%.1f, %.1f)" % [local.x, local.y])
	_check(player.facing == -1, "TRAVEL: the player faces the direction of travel")
	_check(d.visited.has(Vector2i(-1, 0)) and d.visited.size() == 2, "TRAVEL: the new room is marked visited")
	_check(not is_instance_valid(old_room), "TRAVEL: the old room is freed")
	_check(d.camera.global_position.distance_to(d.room.position + Dungeon.ROOM_SIZE * 0.5) < 0.01, "TRAVEL: the camera ends centred on the new room")
	_check(d.room.arena.doors_locked and d.room.live_monster_count() > 0 and not d.cleared.has(d.cell), "LOCK: a room with monsters (%d) starts with locked doors" % d.room.live_monster_count())
	_check(_content_is_valid(d.room), "ROOM: monsters keep clear of obstacles and of the door landing spots")

	# 上锁时走进门: 不切换, 也出不去
	var locked: bool = await _walk_into_door(main, DungeonLayout.Dir.RIGHT, Vector2(1216.0 - 120.0, 464), 40)
	await _step(5)
	_check(not locked and d.cell == Vector2i(-1, 0) and player.bounds.end.x <= d.room.arena.ground_rect().end.x + 0.01, "LOCK: walking into a locked door does nothing (x=%.1f)" % player.global_position.x)
	_check(d.room.arena.doors_locked, "LOCK: the doors stay locked while monsters are alive")

	# 打空 -> 开门
	var cleared_count := [0]
	d.room_cleared.connect(func(_c: Vector2i, _r: Room) -> void: cleared_count[0] += 1)
	_kill_all(main)
	await _step(5)
	_check(cleared_count[0] == 1 and d.cleared.has(d.cell) and not d.room.arena.doors_locked, "CLEAR: clearing the room opens its doors")

	# 走回起点房: 已经清空的房间保持清空
	old_room = d.room
	went = await _walk_into_door(main, DungeonLayout.Dir.RIGHT, Vector2(1216.0 - 120.0, 464))
	_check(went and d.cell == START, "RETURN: the now-open door leads back to the start room")
	await _step(30)
	_check(not d.transitioning and d.room.live_monster_count() == 0 and not d.room.arena.doors_locked, "RETURN: a cleared room stays empty with its doors open")
	_check(not is_instance_valid(old_room) and d.visited.size() == 2, "RETURN: the left room is freed, the visited count is unchanged")

	# 后墙上的门 -> 上面的 Boss 房
	went = await _walk_into_door(main, DungeonLayout.Dir.UP, Vector2(640, 360))
	_pacify(main)
	await _step(30)
	_check(went and d.cell == BOSS, "BOSS: the back door leads to the boss room")
	var boss: Monster = null
	for m in d.room.monsters:
		if m.def.id == "ogre_boss":
			boss = m
	_check(boss != null and boss.max_hp == 320 and boss.attack.damage > 18, "BOSS: the boss room contains the dungeon's boss (a stronger ogre boss)")
	local = d.room.to_local(player.global_position)
	_check(local.distance_to(Vector2(640.0, 592.0 - 112.0)) <= 1.0, "BOSS: the player arrives at the front door of the room above (%.1f, %.1f)" % [local.x, local.y])
	_check(d.room.arena.doors_locked and _content_is_valid(d.room), "BOSS: the boss room is locked until the boss dies, content placed legally")

	# 通关
	var won := [0]
	d.dungeon_cleared.connect(func() -> void: won[0] += 1)
	_kill_all(main)
	await _step(5)
	_check(won[0] == 1 and d.cleared.has(BOSS) and not d.room.arena.doors_locked, "CLEAR: clearing the boss room clears the dungeon")

	# 前立面上的门 -> 下面的房间
	d.jump_to(START)
	await _step(2)
	_check(d.cell == START and d.room.live_monster_count() == 0, "JUMP: jump_to re-enters a cleared room without monsters")
	went = await _walk_into_door(main, DungeonLayout.Dir.DOWN, Vector2(640, 520))
	_pacify(main)
	await _step(30)
	_check(went and d.cell == Vector2i(0, 1), "TRAVEL: the front door leads to the room below")
	local = d.room.to_local(player.global_position)
	_check(local.distance_to(Vector2(640.0, 336.0 + 112.0)) <= 1.0, "TRAVEL: the player arrives at the back door of the room below (%.1f, %.1f)" % [local.x, local.y])
	_check(_content_is_valid(d.room), "ROOM: monsters keep clear of obstacles and of the door landing spots")

	# 怪物不能穿门: 把怪往开着的门里撞
	d.jump_to(START)
	await _step(2)
	var slime := _spawn_monster(main, "slime", Vector2(90, 464))
	slime.knockback = Vector2(-900, 0)
	await _step(30)
	_check(not d.transitioning and d.cell == START and slime.bounds.position.x >= d.room.arena.ground_rect().position.x - 0.01, "DOOR: monsters cannot pass through an open door (x=%.1f)" % slime.global_position.x)
	await _drop(main)

# ---------------------------------------------------------------- 地城小地图(任务 62)
## 任务 62: 地城小地图。一个房间一个一样大的方块, 按锚格紧挨着排(只留一条缝), 相通的房间边对着边, 连线横平竖直;
## Boss 房红、精英房橙、奇遇房紫, 走过的亮、相通但没去过的暗、没发现的不画, 当前房间描金边(普通房当前时涂金); 方块里不写字。
## 无头考不到真画出来的像素, 考的是小地图交出来的数据: 怎么排(layout / cell_rect)、连线(links)、每个方块怎么画(style_of)、谁在地图上(known)
func _test_minimap() -> void:
	var main := await _spawn()
	var game := _game(main)
	var hud := main.get_node("HUD")
	var mm: Minimap = hud._minimap
	var def := _make_dungeon("mm", "Minimap", 1, 9)
	def.elites = [_allow("ogre")]
	var layout := DungeonLayout.generate(9, Vector2i(8, 6), 2024, 1, 1)
	await game.enter_dungeon(def, layout)
	await _settle(main)
	var d := _dungeon(main)
	var start := d.cell
	var boss := layout.boss_cell

	# --- 怎么排: 范围是锚格的外接矩形; 方块一样大、不超过 CELL_MAX, 装不下的缩小; 缝是方块的 GAP_K; 整个地牢在控件里居中
	var l: Dictionary = mm.layout()
	var b: Rect2i = l["bounds"]
	var cs: float = l["cell"]
	var gap: float = l["gap"]
	var pitch: float = l["pitch"]
	var width := float(b.size.x) * cs + float(b.size.x - 1) * gap
	var height := float(b.size.y) * cs + float(b.size.y - 1) * gap
	var origin: Vector2 = l["origin"]
	_check(b == layout.map_bounds() and mm.size == Vector2(220.0, 150.0) and cs > 1.0 and cs <= Minimap.CELL_MAX and is_equal_approx(gap, cs * Minimap.GAP_K)
		and is_equal_approx(pitch, cs + gap) and width <= mm.size.x + 0.01 and height <= mm.size.y + 0.01
		and (is_equal_approx(cs, Minimap.CELL_MAX) or (cs * 1.01 > Minimap.CELL_MAX or width * 1.01 > mm.size.x or height * 1.01 > mm.size.y)),
		"MINIMAP: the map covers the anchors' box; boxes are equal squares as large as CELL_MAX or as large as the control allows, with a gap of GAP_K of a box between neighbours  [box %.1f, gap %.1f, map %.1f x %.1f in %s]" % [cs, gap, width, height, str(mm.size)])
	_check(is_equal_approx(origin.x, (mm.size.x - width) * 0.5) and is_equal_approx(origin.y, (mm.size.y - height) * 0.5),
		"MINIMAP: the whole dungeon sits centred in the control  [origin %s]" % str(origin))
	# 方块 = 锚格上的那一格: 按房间在网格上的真实位置排, 大房间小房间一样大
	var rects_ok := true
	for c in layout.cells:
		var r: Rect2 = mm.cell_rect(c)
		var want: Vector2 = origin + (Vector2(layout.room(c).anchor_cell()) - Vector2(b.position)) * pitch
		rects_ok = rects_ok and r.position.distance_to(want) < 0.01 and is_equal_approx(r.size.x, cs) and is_equal_approx(r.size.y, cs)
	_check(rects_ok, "MINIMAP: every room's box is the square on its own anchor cell - a 3 x 3 room and a 1 x 1 room get the same box")

	# --- 连通: 相通的房间边对着边、只隔一条缝, 连线横平竖直; 不相通的房间方块绝不边对边
	var linked_ok := true
	var apart_ok := true
	for c in layout.cells:
		for o in layout.cells:
			if c >= o:
				continue
			var p: Rect2 = mm.cell_rect(c)
			var q: Rect2 = mm.cell_rect(o)
			var side_by_side := (is_equal_approx(p.position.y, q.position.y) and is_equal_approx(absf(q.position.x - p.position.x), pitch)) \
				or (is_equal_approx(p.position.x, q.position.x) and is_equal_approx(absf(q.position.y - p.position.y), pitch))
			if layout.neighbors(c).has(o):
				linked_ok = linked_ok and side_by_side
			else:
				apart_ok = apart_ok and not side_by_side
	_check(linked_ok and apart_ok, "MINIMAP: connected rooms lie side by side with exactly one gap between them - never corner to corner, never diagonally - and rooms that are not connected never do")
	var links: Array[Dictionary] = mm.links()
	var straight := true
	for link in links:
		var p: Rect2 = mm.cell_rect(link["from"])
		var q: Rect2 = mm.cell_rect(link["to"])
		straight = straight and ((is_equal_approx(p.get_center().y, q.get_center().y)) or is_equal_approx(p.get_center().x, q.get_center().x))
	_check(straight and not links.is_empty(), "MINIMAP: every link runs flat along a row or down a column - box to box, never a slanted line")

	# --- 刚进来: 地图上只有起点房、走得通的几间、Boss 房; 别的没发现
	var seen := {}
	for c in layout.cells:
		if mm.known(c):
			seen[c] = true
	var near_start: Array[Vector2i] = layout.neighbors(start)
	var expected := 1 + near_start.size() + (0 if near_start.has(boss) else 1)
	_check(seen.size() == expected and seen.has(start) and seen.has(boss) and mm.known(boss),
		"MINIMAP: on entering, the map shows the start room, the rooms it connects to and the boss room - %d rooms, nothing further" % expected)
	_check(mm.style_of(start)["fill"] == Minimap.CURRENT and (mm.style_of(start)["edge"] as Color) == Minimap.CURRENT_EDGE,
		"MINIMAP: the room the player is in is gold with a gold rim")
	var hidden_ok := true
	var dark_ok := true
	var boss_ok := false
	var elite_seen := false
	for c in layout.cells:
		if not mm.known(c):
			hidden_ok = hidden_ok and mm.style_of(c).is_empty()
		elif c == boss:
			boss_ok = mm.style_of(c)["fill"] == Minimap.BOSS_COLOR and (mm.style_of(c)["edge"] as Color).a == 0.0
		elif c != start and not d.visited.has(c):
			var want: Color = Minimap.ELITE_COLOR.darkened(0.5) if layout.room(c).kind == RoomDef.Kind.ELITE else Minimap.UNVISITED
			if layout.room(c).kind == RoomDef.Kind.ELITE:
				elite_seen = true
			dark_ok = dark_ok and mm.style_of(c)["fill"] == want and (mm.style_of(c)["edge"] as Color).a == 0.0
	_check(hidden_ok and dark_ok and boss_ok, "MINIMAP: the boss room is red from the start; rooms reached but not entered are dark (a dim orange for an elite room), undiscovered rooms have no style at all")
	var start_links := links.size()
	_check(start_links == near_start.size(), "MINIMAP: on entering only the start room's own connections are drawn  [%d links for %d neighbours]" % [start_links, near_start.size()])

	# --- 走遍: 走过的亮白、精英房橙、奇遇房紫、Boss 房红; 相通的每一对都连上了; 没发现的没有了
	var visited_ok := true
	var doors := 0
	for c in layout.cells:
		doors += layout.doors_from(c).size()
	for c in layout.cells:
		d.jump_to(c)
		await _step(2)
		_pacify(main)
	for c in layout.cells:
		if not mm.known(c):
			visited_ok = false
			continue
		var fill: Color = mm.style_of(c)["fill"]
		match layout.room(c).kind:
			RoomDef.Kind.BOSS:
				visited_ok = visited_ok and fill == Minimap.BOSS_COLOR
			RoomDef.Kind.ELITE:
				visited_ok = visited_ok and fill == Minimap.ELITE_COLOR
			RoomDef.Kind.EVENT:
				visited_ok = visited_ok and fill == Minimap.EVENT_COLOR
			_:
				if c != d.cell:
					visited_ok = visited_ok and fill == Minimap.VISITED
	_check(visited_ok and mm.links().size() * 2 == doors, "MINIMAP: having walked through every room, ordinary rooms are white, the elite room orange, the event room purple, the boss room red, and every connection is drawn")

	# --- 人物在 Boss 房 / 精英房里: 留着自己的颜色, 只加金边; 回到普通房: 涂金
	d.jump_to(boss)
	await _step(2)
	_pacify(main)
	_check(mm.style_of(boss)["fill"] == Minimap.BOSS_COLOR and (mm.style_of(boss)["edge"] as Color) == Minimap.CURRENT_EDGE,
		"MINIMAP: standing in the boss room keeps it red and adds the gold rim - the boss room is never not red")
	var other := start
	for c in layout.cells:
		if layout.room(c).kind == RoomDef.Kind.ELITE:
			other = c
	d.jump_to(other)
	await _step(2)
	_pacify(main)
	_check(mm.style_of(other)["fill"] == Minimap.ELITE_COLOR and (mm.style_of(other)["edge"] as Color) == Minimap.CURRENT_EDGE, "MINIMAP: ...and standing in the elite room keeps it orange")
	d.jump_to(start)
	await _step(2)
	_check(mm.style_of(start)["fill"] == Minimap.CURRENT and (mm.style_of(start)["edge"] as Color) == Minimap.CURRENT_EDGE, "MINIMAP: back in an ordinary room that room is gold")

	# --- 方块里不写字: 只用颜色(Boss 红 / 精英橙 / 奇遇紫), 没有起点 / Boss / 精英 / 奇遇的字母, 没有问号
	var source: String = mm.get_script().source_code
	_check(source.find("draw_string") < 0 and source.find("draw_char") < 0 and source.find("marker()") < 0,
		"MINIMAP: the minimap draws no text - no letters for the start / boss / elite / event rooms, no question marks, colours only")
	# 没发现的房间不画: 无头里量不到画没画, 看 _draw 的源码——每个房间先问 known, 不认识的跳过
	var draw_src := source.substr(source.find("func _draw()"))
	_check(source.find("func _draw()") >= 0 and draw_src.find("if not known(c):") >= 0,
		"MINIMAP: _draw skips the rooms that are not discovered yet (they are asked with known() first)")

	# --- 相通但还没去过的精英房 / 奇遇房: 暗一档的同色, 走进了才亮。手摆的布局: 起点房的右边是精英房、下面是奇遇房, 一进来就看得见
	var near := DungeonLayout.from_rooms([
		RoomDef.new(Vector2i(0, 0), Vector2i.ONE, RoomDef.Kind.START),
		RoomDef.new(Vector2i(1, 0), Vector2i.ONE, RoomDef.Kind.ELITE),
		RoomDef.new(Vector2i(0, 1), Vector2i.ONE, RoomDef.Kind.EVENT),
		RoomDef.new(Vector2i(1, 1), DungeonLayout.BOSS_SIZE, RoomDef.Kind.BOSS, Vector2i(0, 1)),
	], Vector2i(0, 0), Vector2i(1, 1))
	d.build(near)
	await _step(2)
	var dim_ok: bool = mm.known(Vector2i(1, 0)) and not d.visited.has(Vector2i(1, 0)) and mm.style_of(Vector2i(1, 0))["fill"] == Minimap.ELITE_COLOR.darkened(0.5) \
		and mm.known(Vector2i(0, 1)) and mm.style_of(Vector2i(0, 1))["fill"] == Minimap.EVENT_COLOR.darkened(0.5)
	_check(dim_ok, "MINIMAP: an elite / event room you can reach from a visited room but have not entered is dimmed in its own colour  [%s / %s]" % [
		str(mm.style_of(Vector2i(1, 0)).get("fill")), str(mm.style_of(Vector2i(0, 1)).get("fill"))])
	d.jump_to(Vector2i(1, 0))
	await _step(2)
	_check(d.visited.has(Vector2i(1, 0)) and mm.style_of(Vector2i(1, 0))["fill"] == Minimap.ELITE_COLOR and (mm.style_of(Vector2i(1, 0))["edge"] as Color) == Minimap.CURRENT_EDGE,
		"MINIMAP: entering the elite room lights it up to full orange, with the gold rim of the current room  [%s]" % str(mm.style_of(Vector2i(1, 0)).get("fill")))

	# --- 最大的地牢: 装不下, 方块缩小, 还是紧挨着、居中
	var small_box := cs
	d.build(DungeonLayout.generate(25, Vector2i(14, 10), 7, 1, 1))
	await _step(2)
	l = mm.layout()
	b = l["bounds"]
	cs = l["cell"]
	gap = l["gap"]
	width = float(b.size.x) * cs + float(b.size.x - 1) * gap
	height = float(b.size.y) * cs + float(b.size.y - 1) * gap
	origin = l["origin"]
	var tight_ok := cs < small_box and width <= mm.size.x + 0.01 and height <= mm.size.y + 0.01 and is_equal_approx(gap, cs * Minimap.GAP_K) \
		and is_equal_approx(origin.x, (mm.size.x - width) * 0.5) and is_equal_approx(origin.y, (mm.size.y - height) * 0.5)
	var big_ok := true
	for c in d.layout.cells:
		for o in d.layout.cells:
			if c < o and d.layout.neighbors(c).has(o):
				var p: Rect2 = mm.cell_rect(c)
				var q: Rect2 = mm.cell_rect(o)
				big_ok = big_ok and ((is_equal_approx(p.position.y, q.position.y) and is_equal_approx(absf(q.position.x - p.position.x), cs + gap))
					or (is_equal_approx(p.position.x, q.position.x) and is_equal_approx(absf(q.position.y - p.position.y), cs + gap)))
	_check(tight_ok and big_ok, "MINIMAP: a 25-room dungeon shrinks its boxes to fit  [box %.1f instead of %.1f, map %.1f x %.1f]  and connected rooms still lie side by side" % [cs, small_box, width, height])

	# --- 只有一个房间的地牢: 一个方块, 取最大, 正中
	d.build(DungeonLayout.from_cells([Vector2i.ZERO], Vector2i.ZERO, Vector2i.ZERO))
	await _step(2)
	l = mm.layout()
	var one: Rect2 = mm.cell_rect(Vector2i.ZERO)
	_check(l["bounds"] == Rect2i(0, 0, 1, 1) and is_equal_approx(float(l["cell"]), Minimap.CELL_MAX) and one.get_center().distance_to(mm.size * 0.5) < 0.01,
		"MINIMAP: a one-room dungeon is one full-size box in the middle  [%s in %s]" % [str(one), str(mm.size)])

	# --- 手摆的固定关卡里手工加的门(_wide_layout: 下面那间 ↔ 右边那间, 两间的锚格是对角): 走得通, 但两个方块不是边对着边, 小地图上不连这条线
	d.build(_wide_layout())
	await _step(2)
	for c in d.layout.cells:
		d.jump_to(c)
		await _step(2)
		_pacify(main)
	var hand := 0
	var handmade := false
	for link in mm.links():
		hand += 1
		if (link["from"] == Vector2i(1, 2) and link["to"] == Vector2i(3, 1)) or (link["from"] == Vector2i(3, 1) and link["to"] == Vector2i(1, 2)):
			handmade = true
	_check(d.layout.neighbors(Vector2i(1, 2)).has(Vector2i(3, 1)) and not handmade and hand == 2,
		"MINIMAP: a hand-made door between two rooms whose anchors are not neighbours is a way through but gets no link on the map - the map only draws box-to-box connections  [%d links]" % hand)

	# --- 颜色和缝(任务 62 的原文: Boss 房红色、精英房橙色; 方块之间紧挨, 只留一点距离): 颜色按色相钉住, 缝不到方块的四分之一
	_check(Minimap.BOSS_COLOR.h < 0.04 and Minimap.ELITE_COLOR.h > 0.04 and Minimap.ELITE_COLOR.h < 0.13 and Minimap.ELITE_COLOR.s > 0.5,
		"MINIMAP: the boss room is red and elite rooms are orange  [boss hue %.3f, elite hue %.3f]" % [Minimap.BOSS_COLOR.h, Minimap.ELITE_COLOR.h])
	_check(Minimap.GAP_K > 0.0 and Minimap.GAP_K <= 0.25, "MINIMAP: boxes sit close together - the gap is a small fraction of a box  [%.2f]" % Minimap.GAP_K)
	await _drop(main)

# ---------------------------------------------------------------- 人物占画面高度的 40%: 布局和比例
## 2026-12-08 人物看得见的高从 105 改成 288(画面高度的 40%), 街区 / 房间还是一屏、镜头不放大。世界上所有的长度 / 速度 / 距离都按 k = 288 / 105 放大了;
## 重新定的只有格 / 门 / 落点 / 晶门 / 城镇九个街区的摆设。这一段考的是"这一整套数还对得上": 人物真是 40% 高、代码和配置里的尺寸是老的 x k、
## 重新定的那几个数、挂在东西上的图的 scale、门牌在屏幕里、说明面板只在开发时才有
func _test_scale_layout() -> void:
	var k := 288.0 / 105.0
	# v 的每一项和"老的值 x k"差不到 1(配置里取整的差); Rect2 / Vector2 的每一项各自看
	var scaled := func(v: Variant, old: Variant) -> bool:
		if v is Rect2:
			var r: Rect2 = v
			var o: Rect2 = old
			return absf(r.position.x - o.position.x * k) <= 1.0 and absf(r.position.y - o.position.y * k) <= 1.0 \
				and absf(r.size.x - o.size.x * k) <= 1.0 and absf(r.size.y - o.size.y * k) <= 1.0
		if v is Vector2:
			var w: Vector2 = v
			var q: Vector2 = old
			return absf(w.x - q.x * k) <= 1.0 and absf(w.y - q.y * k) <= 1.0
		return absf(float(v) - float(old) * k) <= 1.0
	# 一张表([名字, 现在的值, 老的值])逐行比, 不对的行都报出来
	var same := func(what: String, table: Array) -> void:
		var bad := PackedStringArray()
		for row: Array in table:
			if not scaled.call(row[1], row[2]):
				bad.append("%s = %s (was %s)" % [row[0], str(row[1]), str(row[2])])
		_check(bad.is_empty(), what if bad.is_empty() else what + "  wrong: " + "; ".join(bad))

	# --- 人物的高度 = 画面高度的 40%; 占位的程序画面按它放大
	_check(is_equal_approx(GameData.CHAR_TALL, 288.0) and is_equal_approx(GameData.PLACEHOLDER_SCALE, k),
		"SCALE: the character is 288 tall in field pixels and the placeholder drawings scale by 288 / 105 (%.1f, %.4f)" % [GameData.CHAR_TALL, GameData.PLACEHOLDER_SCALE])
	var main := await _spawn()
	var view: Vector2 = get_viewport().get_visible_rect().size
	_check(view.is_equal_approx(Vector2(1280, 720)) and is_equal_approx(GameData.CHAR_TALL / view.y, 0.4),
		"SCALE: the screen is 1280 x 720, so the character is 40 percent of its height (%.3f)" % (GameData.CHAR_TALL / view.y))
	var sprites_ok := true
	var report := PackedStringArray()
	for row: Array in [["res://scenes/player.tscn", Vector2i(461, 307)], ["res://scenes/summon.tscn", Vector2i(461, 307)],
			["res://scenes/slime.tscn", Vector2i(197, 132)], ["res://scenes/ogre.tscn", Vector2i(527, 483)]]:
		var node: Node2D = load(row[0]).instantiate()
		var anim: AnimatedSprite2D = node.get_node("Visual/Anim")
		var frame: Texture2D = anim.sprite_frames.get_frame_texture("idle", 0)
		# 这一张帧里不透明的部分从上到下有多高; 帧的底边要对着脚底(Anim 的位置 = 负的半个帧高)
		var img := frame.get_image()
		var top := -1
		var bottom := -1
		for y in img.get_height():
			for x in range(0, img.get_width(), 2):
				if img.get_pixel(x, y).a > 0.1:
					top = y if top < 0 else top
					bottom = y
					break
		var visible_h := float(bottom - top + 1)
		var one_ok: bool = img.get_size() == row[1] and anim.position.x == 0.0 and absf(float(img.get_height()) * 0.5 + anim.position.y) <= 0.01
		if row[0].contains("player") or row[0].contains("summon"):
			one_ok = one_ok and absf(visible_h - 288.0) <= 2.0   # 人物(召唤物用的是同一套帧)看得见的高正好 288
		report.append("%s %.0fx%.0f visible %.0f" % [row[0].get_file().get_basename(), img.get_width(), img.get_height(), visible_h])
		sprites_ok = sprites_ok and one_ok
		node.free()
	_check(sprites_ok, "SCALE: the placeholder sprites were drawn again for a 288-tall character - the player's idle frame shows exactly 288 rows from head to toe, the slime's and the ogre's frames are their new sizes, and every frame's bottom edge sits on the feet  [%s]" % " | ".join(report))

	# --- 代码里的默认尺寸 / 速度 / 距离 = 老的值 x k(人物的移速不在这里了: 它从场景挪进了人物表, 任务 61 减半, 见 _test_move_speed)
	var house := Prop.make({"kind": "house", "at": Vector2.ZERO})
	var pillar := Prop.make({"kind": "pillar", "at": Vector2.ZERO})
	var ring := RingFx.new()
	var slash := SlashFx.new()
	var hero: Player = load("res://scenes/player.tscn").instantiate()
	var att := AttackDef.new()
	same.call("SCALE: every default size / speed / distance in the scripts is its old value times k", [
		["Entity.GRAVITY", Entity.GRAVITY, 1700.0], ["Entity.KNOCKBACK_DECAY", Entity.KNOCKBACK_DECAY, 1400.0],
		["player.tscn jump_vz", hero.jump_vz, 620.0],
		["AttackDef.box", att.box, Rect2(8, 16, 72, 88)], ["AttackDef.knockback", att.knockback, 240.0],
		["AttackDef.radius", att.radius, Vector2(80, 32)], ["AttackDef.LAND_SPEED", AttackDef.LAND_SPEED, 1500.0],
		["MonsterDef.attack_range", MonsterDef.new().attack_range, 60.0], ["MonsterDef.aggro_range", MonsterDef.new().aggro_range, 420.0],
		["MonsterDB.DEFAULT_SHOT_SPEED", MonsterDB.DEFAULT_SHOT_SPEED, 300.0], ["MonsterDB.DEFAULT_SHOT_RANGE", MonsterDB.DEFAULT_SHOT_RANGE, 300.0],
		["BreakableDef.size", BreakableDef.new().size, Vector2(26, 18)], ["BreakableDef.height", BreakableDef.new().height, 40.0],
		["TrapDef.size", TrapDef.new().size, Vector2(64, 24)],
		["ObstacleDef.size.x", ObstacleDef.new().size.x, 96.0], ["ObstacleDef.height", ObstacleDef.new().height, 48.0],
		["Player.PICKUP_RANGE", Player.PICKUP_RANGE, Vector2(70, 40)], ["RoomEvent.FOOTPRINT", RoomEvent.FOOTPRINT, Vector2(40, 20)],
		["Prop.TALK_RANGE", Prop.TALK_RANGE, Vector2(100, 80)], ["Prop.PROP_FOOTPRINT", Prop.PROP_FOOTPRINT, Vector2(40, 24)],
		["Prop.FOOTPRINT[TREE]", Prop.FOOTPRINT[Prop.Kind.TREE], Vector2(20, 10)], ["Prop.FOOTPRINT[ROCK]", Prop.FOOTPRINT[Prop.Kind.ROCK], Vector2(44, 24)],
		["Prop.FOOTPRINT[PILLAR]", Prop.FOOTPRINT[Prop.Kind.PILLAR], Vector2(34, 18)], ["Prop.FOOTPRINT[BARREL]", Prop.FOOTPRINT[Prop.Kind.BARREL], Vector2(22, 14)],
		["Prop house default w", house.width, 120.0], ["Prop house default d", house.depth, 56.0], ["Prop house default h", house.height, 130.0],
		["Prop pillar default h", pillar.height, 96.0],
		["RingFx.radius", ring.radius, 78.0], ["SlashFx.radius", slash.radius, 58.0], ["SlashFx.center", slash.center, Vector2(0, -54)],
		["StunStars.ORBIT", StunStars.ORBIT, Vector2(16, 4)], ["StunStars.STAR_RADIUS", StunStars.STAR_RADIUS, 3.0], ["StunStars.GAP", StunStars.GAP, 12.0],
		["DebrisFx.GRAVITY", DebrisFx.GRAVITY, 1600.0], ["DebrisFx.SPEED_X", DebrisFx.SPEED_X, Vector2(60, 230)], ["DebrisFx.SPEED_UP", DebrisFx.SPEED_UP, Vector2(160, 420)],
		["GroundDrop.FLY_HEIGHT", GroundDrop.FLY_HEIGHT, 46.0], ["GroundDrop.BOUNCE_HEIGHT", GroundDrop.BOUNCE_HEIGHT, 9.0],
		["GroundDrop.SCATTER_MIN", GroundDrop.SCATTER_MIN, 55.0], ["GroundDrop.SCATTER_MAX", GroundDrop.SCATTER_MAX, 95.0],
		["GroundDrop.EDGE_MARGIN.x", GroundDrop.EDGE_MARGIN.x, 24.0], ["GroundDrop.CLEAR_SPOT.x", GroundDrop.CLEAR_SPOT.x, 20.0], ["GroundDrop.MIN_GAP", GroundDrop.MIN_GAP, 46.0],
		["GroundItem.ICON", GroundItem.ICON, 28.0], ["GroundItem.TOSS_DISTANCE", GroundItem.TOSS_DISTANCE, 46.0],
		["Summon.FOLLOW_GAP", Summon.FOLLOW_GAP, 90.0], ["Summon.STAND_BACK", Summon.STAND_BACK, Vector2(48, 12)],
		["MonsterTag.BAR_WIDTH", MonsterTag.BAR_WIDTH[Monster.Rank.NORMAL], 64.0], ["MonsterTag.BAR_WIDTH elite", MonsterTag.BAR_WIDTH[Monster.Rank.ELITE], 104.0],
		["MonsterTag.BAR_WIDTH boss", MonsterTag.BAR_WIDTH[Monster.Rank.BOSS], 140.0],
		["MonsterTag.BAR_HEIGHT", MonsterTag.BAR_HEIGHT[Monster.Rank.NORMAL], 4.0], ["MonsterTag.BAR_HEIGHT elite", MonsterTag.BAR_HEIGHT[Monster.Rank.ELITE], 6.0],
		["MonsterTag.BAR_HEIGHT boss", MonsterTag.BAR_HEIGHT[Monster.Rank.BOSS], 8.0],
		["MonsterTag.TEXT_SIZE", MonsterTag.TEXT_SIZE[Monster.Rank.NORMAL], 12.0], ["MonsterTag.TEXT_SIZE elite", MonsterTag.TEXT_SIZE[Monster.Rank.ELITE], 13.0],
		["MonsterTag.TEXT_SIZE boss", MonsterTag.TEXT_SIZE[Monster.Rank.BOSS], 14.0],
		["MonsterTag.CHIP", MonsterTag.CHIP, 12.0], ["MonsterTag.HOVER_PAD", MonsterTag.HOVER_PAD, 8.0], ["MonsterTag.MARGIN", MonsterTag.MARGIN, 6.0],
		["MonsterTag.TEXT_GAP", MonsterTag.TEXT_GAP, 5.0], ["MonsterTag.ROW_STEP", MonsterTag.ROW_STEP, 3.0], ["MonsterTag.CHIP_GAP", MonsterTag.CHIP_GAP, 2.0],
		["MonsterTag.CHIP_TOP", MonsterTag.CHIP_TOP, 3.0],
		["Room.SPAWN_GAPS[0]", Room.SPAWN_GAPS[0], 64.0], ["Room.SPAWN_GAPS[1]", Room.SPAWN_GAPS[1], 48.0], ["Room.PACK_CLEAR", Room.PACK_CLEAR, 16.0],
		["Arena.HILLS_BLEED", Arena.HILLS_BLEED, 64.0],
	])
	house.free()
	pillar.free()
	ring.free()
	slash.free()
	hero.free()
	# 没按 k 放大、重新定的那几个数(各有各的理由, 见 AGENTS.md「人物占画面高度的 40%」): 一屏的地面 / 格 / 门 / 落点 / 门内侧的留空 / 出生点的阶梯
	_check(DungeonLayout.MARGIN_X == 96.0 and DungeonLayout.WALL_DEPTH == 336.0 and DungeonLayout.FRONT_DEPTH == 128.0 and Room.UNIT_GROUND == Vector2(1088, 256)
		and Room.PACK_SPREAD == Vector2(400, 100) and Room.MAX_BLOCK_DEPTH == 128.0 and ObstacleDB.MAX_DEPTH == 128 and ObstacleDB.MAX_WIDTH == 700
		and ObstacleDef.new().size.y == 80.0,
		"LAYOUT: one unit keeps a 1088 x 256 ground with 96 left on either side; packs, block sizes and the obstacle's depth were set again for the taller character")
	# 门内侧的留空和出生点离门的阶梯是按一屏的房间量的, 不按 k 放大: 按老的值 x k(440 x 300 / 400 x 200、466 / 411 / 329)的话四扇门的一屏房间
	# 整个都是留空(障碍 / 可破坏物一个都摆不下), 阶梯一档都够不着(怪全刷在门边上: 60 个种子里 64% 离门不到 150)。
	# 现在这一组: 四扇门的房间 83% 摆得下可破坏物、怪离门都在 150 以外, 单门的房间没障碍的只剩预算掷到 0 的那三分之一
	_check(Room.SIDE_KEEP == Vector2(300, 300) and Room.FRONT_KEEP == Vector2(264, 128) and Room.SPAWN_CLEARANCES == [220.0, 170.0, 120.0, 0.0]
		and Room.SPAWN_MARGIN == Vector2(165, 40),
		"LAYOUT: the keep-out inside each door and the ladder of spawn distances from the doors were measured on a one-screen room instead of being scaled")
	_check(Place.GATE_INSET == 40.0 and Place.EDGE_MARGIN == 48.0 and Place.DOOR_MARGIN == 24.0 and Game.SHOP_RANGE.x > 500.0
		and Portal.WIDTH == 200.0 and Portal.HEIGHT == GameData.CHAR_TALL and Portal.TRIGGER.size == Vector2(200, 48) and Portal.ARRIVE_INSET == 112.0
		and Portal.SIGN_SIZE == Vector2(300, 52) and Prop.BADGE.size == Vector2(16, 16),
		"LAYOUT: the town's gates sit 40 inside the ground with margins 48 / 24, and a portal gate is 200 wide and as tall as the character, with a 300 x 52 sign")

	# --- 配置里的尺寸 = 老的值 x k(抽样: 两种怪、召唤物、三个技能、可破坏物 / 障碍物 / 陷阱);
	#     移速是例外: 任务 61 人物和怪物的移速减了半, 这里按"老的值的一半 x k"比(110 / 75 / 260 的一半)
	var slime := MonsterDB.monster("slime")
	var ogre := MonsterDB.monster("ogre")
	var clone := MonsterDB.monster("shadow_clone")
	var blade := SkillDB.attack(SkillDB.skill("flying_blade"), 1)
	var searing := SkillDB.attack(SkillDB.skill("searing_ground"), 1)
	var rising := SkillDB.attack(SkillDB.skill("rising_slash"), 1)
	same.call("SCALE: the sizes / speeds / distances in the config are their old values times k", [
		["slime.move_speed (halved)", slime.move_speed, 55.0], ["slime.footprint", slime.footprint, Vector2(28, 12)],
		["slime.attack.box", slime.attack.box, Rect2(2, 0, 46, 26)], ["slime.attack.knockback", slime.attack.knockback, 160.0], ["slime.attack.lunge", slime.attack.lunge, 90.0],
		["slime.attack_range", slime.attack_range, 66.0], ["slime.aggro_range", slime.aggro_range, 420.0],
		["ogre.move_speed (halved)", ogre.move_speed, 37.5], ["ogre.footprint", ogre.footprint, Vector2(44, 20)],
		["ogre.attack.box", ogre.attack.box, Rect2(10, 0, 92, 150)], ["ogre.attack.knockback", ogre.attack.knockback, 340.0], ["ogre.attack.launch", ogre.attack.launch, 380.0],
		["ogre.attack_range", ogre.attack_range, 120.0], ["ogre.aggro_range", ogre.aggro_range, 380.0],
		["shadow_clone.move_speed (halved)", clone.move_speed, 130.0], ["shadow_clone.attack.box", clone.attack.box, Rect2(6, 14, 80, 92)],
		["shadow_clone.attack.knockback", clone.attack.knockback, 120.0], ["shadow_clone.attack.lunge", clone.attack.lunge, 50.0], ["shadow_clone.attack_range", clone.attack_range, 70.0],
		["flying_blade.shot_speed", blade.shot_speed, 560.0], ["flying_blade.range", blade.range, 480.0], ["flying_blade.box", blade.box, Rect2(-22, 8, 44, 52)],
		["flying_blade.knockback", blade.knockback, 200.0],
		["searing_ground.radius", searing.radius, Vector2(100, 40)], ["searing_ground.reach", searing.reach, 120.0],
		["rising_slash.box", rising.box, Rect2(4, 0, 104, 124)], ["rising_slash.knockback", rising.knockback, 120.0], ["rising_slash.launch", rising.launch, 460.0],
		["barrel.size", BreakableDB.breakable("barrel").size, Vector2(28, 20)], ["barrel.height", BreakableDB.breakable("barrel").height, 46.0],
		["crate.size", BreakableDB.breakable("crate").size, Vector2(40, 26)], ["crate.height", BreakableDB.breakable("crate").height, 38.0],
		["stone_block.size", ObstacleDB.obstacle("stone_block").size, Vector2(96, 44)], ["stone_block.height", ObstacleDB.obstacle("stone_block").height, 40.0],
		["ruin_pillar.size", ObstacleDB.obstacle("ruin_pillar").size, Vector2(72, 40)],
		["spike_trap.size", TrapDB.trap("spike_trap").size, Vector2(72, 26)], ["needle_trap.size", TrapDB.trap("needle_trap").size, Vector2(56, 24)],
	])
	# 百分比 / 倍率 / 时间不是像素, 一个都不乘(放大配置的脚本按 key 名乘过一次, 把减益里的 move_speed 也乘了: Hexed -30 变成了 -82)
	_check(float(SkillDB.attack(SkillDB.skill("searing_ground"), 1).debuff["stats"]["move_speed"]) == -40.0
		and MonsterDB.monster("hex_slime").skills[0].attack.debuff["stats"] == {"move_speed": -30.0}
		and MonsterDB.monster("ogre_warlord").skills[1].attack.debuff["stats"] == {"move_speed": -25.0}
		and MonsterDB.monster("spore_slime").skills[1].attack.debuff["stats"] == {"atk": -20.0, "matk": -20.0}
		and is_equal_approx(SkillDB.dash_speed(), 1.6) and absf(float(MonsterDB.monster("hex_slime").skills[0].attack.shot_speed) - 260.0 * k) <= 1.0,   # 像素值照乘: 咒术弹 260 -> 713
		"SCALE: percentages, multipliers and times in the config were left alone - only pixel values were scaled (slows stay -40 / -30 / -25 percent, the dash 1.6 x)")

	# --- 挂在东西上的图: 占位的(按 105 高的人物画的)x k = 2.74; 任务 52 生成的三种可破坏物(本来就是 2 倍的图, 原来写 0.5)x 0.5k = 1.37;
	#     任务 57 生成的(城镇的摆设 / 水池 / 七座晶门)是人物 288 高之后出的: 2 倍的图写 0.5
	var stock_ok := true
	var stock_detail := PackedStringArray()
	var stock_specs: Array[Dictionary] = [BreakableDB.breakable("supply_crate").visual, ObstacleDB.obstacle("ruin_pillar").visual,
		TrapDB.trap("spike_trap").visual, ShopDB.gold_visual(), FxDB.effect("hit"), FxDB.effect("miss"), FxDB.effect("trap_fire")]
	for spec: Dictionary in stock_specs:
		for s: float in _visual_scales(spec):
			stock_ok = stock_ok and absf(s - k) <= 0.01
			stock_detail.append("%.2f" % s)
	var old_fx := {"crit": 1.6, "die": 1.3, "level_up": 3.0}
	for id: String in old_fx:
		var list := _visual_scales(FxDB.effect(id))
		stock_ok = stock_ok and list.size() == 1 and absf(float(list[0]) - float(old_fx[id]) * k) <= 0.01
		stock_detail.append("%s %s" % [id, str(list)])
	stock_ok = stock_ok and absf(ItemDB.item("drop_art_blade").drop_scale.x - k) <= 0.01 and absf(ItemDB.item("drop_art_blade").drop_scale.y - k) <= 0.01
	_check(stock_ok, "SCALE: every placeholder picture in the config (breakable, obstacle, trap, gold pile, drop picture, effects) is drawn at 288 / 105%s"
		% ("" if stock_ok else "  wrong: " + " | ".join(stock_detail)))
	var gen_ok := true
	var gen_detail := PackedStringArray()
	for id: String in ["syl_flowerpot", "syl_jar", "syl_crate"]:
		var scales := _visual_scales(BreakableDB.breakable(id).visual)
		gen_ok = gen_ok and not scales.is_empty()
		for s: float in scales:
			gen_ok = gen_ok and absf(s - 0.5 * k) <= 0.01
			gen_detail.append("%s %.2f" % [id, s])
	_check(gen_ok, "SCALE: the three breakables generated in task 52 were drawn for a 105-tall character at scale 0.5, so at 1.37 they keep their size next to the taller character%s"
		% ("" if gen_ok else "  wrong: " + " | ".join(gen_detail)))
	# 任务 57 生成的: 城镇里带画面的摆设和水池(都在 assets/props/town/)、七座大陆的晶门(assets/props/gates/)——一共 56 处, 都是 2 倍的图写 0.5
	var town_ok := true
	var town_detail := PackedStringArray()
	var town_pictured := 0
	for town_def in TownDB.towns():
		for p in town_def.places:
			var specs: Array = []
			for raw: Dictionary in p.props:
				if raw.has("visual"):
					specs.append(raw["visual"])
			for block: Dictionary in p.blocks:
				if block.has("visual"):
					specs.append(block["visual"])
			for v: Dictionary in specs:
				town_pictured += 1
				var scales := _visual_scales(v)
				var s: float = scales[0] if not scales.is_empty() else 1.0
				town_ok = town_ok and absf(s - 0.5) <= 0.01 and str(v.get("path", v.get("image", ""))).contains("/props/town/")
				town_detail.append("%s %.2f" % [p.id, s])
	for a in WorldDB.areas():
		town_pictured += 1
		var scales := _visual_scales(a.portal)
		var s: float = scales[0] if not scales.is_empty() else 1.0
		town_ok = town_ok and absf(s - 0.5) <= 0.01 and str(a.portal.get("path", "")).contains("/props/gates/")
		town_detail.append("gate %s %.2f" % [a.id, s])
	_check(town_ok and town_pictured == 56, "SCALE: the pictures generated in task 57 - the town's props and its pool and the seven continent gates - were drawn for the 288-tall character at scale 0.5 (%d pictures, 56 expected)%s"
		% [town_pictured, "" if town_ok else "  wrong: " + " | ".join(town_detail)])
	await _drop(main)

	# --- 房间: 一屏大的房间 4 条 64 深的格, 四扇门的落点
	main = await _spawn()
	_game(main).enter_dungeon(_make_dungeon("t53", "Lv1", 1, 5), DungeonLayout.from_cells(CROSS, START, BOSS))
	await _settle(main)
	var arena := _room(main).arena
	var arrive := PackedVector2Array()
	for dir: int in DungeonLayout.DIRS:
		arrive.append(arena.door_arrival(dir))
	_check(arena.size == Vector2(1088, 256) and arena.position == Vector2(96, 336) and arena.get_lane_count() == 4 and arena.get_lane_height() == 64.0
		and arena.door_span == 176.0 and arena.door_recess == 176.0 and arena.door_trigger == 112.0 and arena.door_arrive_inset == 112.0,
		"ROOM: a one-screen room has a 1088 x 256 ground of 4 lanes 64 deep and doors 176 wide, and the player lands 112 inside its edge")
	_check(arena.lane_of(336.0) == 0 and arena.lane_of(399.9) == 0 and arena.lane_of(400.0) == 1 and arena.lane_of(464.0) == 2 and arena.lane_of(591.9) == 3,
		"ROOM: lanes are 64 deep - y 336 ~ 399 is the first, 400 the second, 464 the third and 591.9 the fourth")
	_check(arrive[DungeonLayout.Dir.UP].is_equal_approx(Vector2(640, 448)) and arrive[DungeonLayout.Dir.DOWN].is_equal_approx(Vector2(640, 480))
		and arrive[DungeonLayout.Dir.RIGHT].is_equal_approx(Vector2(1072, 464)) and arrive[DungeonLayout.Dir.LEFT].is_equal_approx(Vector2(208, 464)),
		"ROOM: the player lands 112 inside each door of a one-screen room - (640, 448) from above, (640, 480) from below, x 208 / 1072 from the sides  %s" % str(arrive))
	await _drop(main)

	# --- 城镇: 每个街区按条数分 4 格(格深 = 纵深 / 4, 分格线不画); 门洞和人物一样高、门牌在一屏里(说明面板开着 / 收着都在); 集市广场的方块不压上下门洞的中线; 最深的是北区的 256
	main = await _spawn()
	var hud: CanvasLayer = main.get_node("HUD")
	var town := _game(main).place as PlaceMap
	var screen := Rect2(0.0, 0.0, 1280.0, 720.0)
	var gates_ok := true
	var gates_bad := PackedStringArray()
	var depths := {}
	var market: GameData.PlaceDef = null
	var portals_seen := 0
	var saved_help: Rect2 = UiKit.help_rect
	for p: Place in town.places:
		depths[p.def.id] = p.def.depth
		market = p.def if p.def.id == "market_square" else market
		if p.arena.size != Vector2(1280, p.def.depth) or p.arena.get_lane_count() != 4 or not is_equal_approx(p.arena.get_lane_height(), p.def.depth / 4.0):
			gates_ok = false
			gates_bad.append("%s ground %s" % [p.def.id, str(p.arena.size)])
		for portal: Portal in p.portals:
			portals_seen += 1
			# 街区内坐标(镜头对着这个街区的时候就是屏幕坐标): 这个街区不在眼前, 不能问画布变换
			var on_screen := func(r: Rect2) -> Rect2: return Rect2(portal.to_global(r.position) - p.global_position, r.size)
			# 门洞的拱(不含门框)
			var arch: Rect2 = on_screen.call(Rect2(-Portal.WIDTH * 0.5, Portal.SORT_LIFT - Portal.HEIGHT, Portal.WIDTH, Portal.HEIGHT))
			if not screen.encloses(arch):
				gates_ok = false
				gates_bad.append("%s arch %s" % [p.def.id, str(arch)])
			# 门牌: 压到左上角的说明面板时会往右挪, 所以面板收着 / 开着(两块高低不同的)各算一次
			for help_rect: Rect2 in [Rect2(), Rect2(0.0, 0.0, 480.0, 420.0), Rect2(0.0, 0.0, 480.0, 600.0)]:
				UiKit.help_rect = help_rect
				var sign_at: Rect2 = on_screen.call(portal.sign_rect())
				if not screen.encloses(sign_at):
					gates_ok = false
					gates_bad.append("%s sign %s (help %s)" % [p.def.id, str(sign_at), str(help_rect)])
			UiKit.help_rect = saved_help
	_check(gates_ok and portals_seen == 7, "TOWN: every district is split into 4 lanes by count, and all 7 portal gates stand as tall as the character with their signs on screen whether the help panel is there or not%s"
		% ("" if gates_ok else "  wrong: " + "; ".join(gates_bad)))
	var market_rect: Variant = market.blocks[0].get("rect") if not market.blocks.is_empty() else null
	var market_x := float(market_rect[0]) if market_rect is Array else (float(market_rect.position.x) if market_rect is Rect2 else -1.0)
	_check(market_x >= 728.0 and is_equal_approx(float(depths.get("north_quarter", 0.0)), 256.0) and depths.size() >= 3,
		"TOWN: the market square's block stands clear of the centre line the upper and lower doorways land on (x %.0f), the deepest district is the north quarter at 256, and depths differ  %s" % [market_x, str(depths)])

	# --- 说明面板只在开发时才有(真正玩的时候没有)
	var help: Control = hud._help.get_parent()
	# 它的底板是半透明的: 人物 288 高之后, 站在它后面的人和怪的头都在它后面, 不透一点就看不见
	var help_style: StyleBox = help.get_theme_stylebox("panel")
	var help_alpha: float = help_style.bg_color.a if help_style is StyleBoxFlat else float((help_style as StyleBoxTexture).modulate_color.a)
	Game.dev_mode = true
	await _step(1)
	var shown := help.visible and UiKit.help_rect.has_area()
	Game.dev_mode = false
	await _step(1)
	var hidden := not help.visible and not UiKit.help_rect.has_area()
	Game.dev_mode = true
	await _step(1)
	_check(shown and hidden and help.visible and UiKit.help_rect.has_area() and help_alpha > 0.2 and help_alpha <= 0.6,
		"DEV MODE: the help panel in the top-left corner is a development aid only - shown while Game.dev_mode is on, gone (and portal signs stop dodging it) the frame it is off - and see-through (alpha %.2f), so the 288-tall characters standing behind it stay visible" % help_alpha)
	await _drop(main)

# ---------------------------------------------------------------- 移动速度(任务 61: 减半, 人物的基础值在人物表里)
## 人物的基础移速从场景(player.tscn 的 905)挪进了人物表 data/character.json 的 move_speed, 和怪物的移速(monsters.json 每种怪的 move_speed)
## 一起减半。考的是: 人物表读出来是多少、不写 / 写坏了怎么收; 场景里不再写它; 人物实际走多快、减益 / 冲刺叠在减半之后的数上;
## 怪物表里每一种怪的移速、生成的怪按它走
func _test_move_speed() -> void:
	var k := 288.0 / 105.0
	# --- 人物表: 先对着文件(不拿 DB 自己比自己)
	var raw = JSON.parse_string(FileAccess.get_file_as_string(CharacterDB.PATH))
	var file_speed: Variant = raw.get("move_speed") if raw is Dictionary else null
	_check(not (file_speed is bool) and (file_speed is float or file_speed is int) and absf(float(file_speed) - 452.5) < 0.001
		and is_equal_approx(CharacterDB.move_speed(), 452.5) and CharacterDB.errors.is_empty(),
		"MOVE SPEED CONFIG: the character table carries move_speed 452.5 at its top level - half of the 905 the player's scene used to have set (330 x k / 2) - and CharacterDB hands it out  [%s, %.1f]" % [str(file_speed), CharacterDB.move_speed()])
	# 校验: 不写 = 兜底值, 不报错; 写坏了 = 兜底值 + 报一条
	CharacterDB._reset()
	CharacterDB._parse({"move_speed": 300.0})
	CharacterDB._loaded = true
	_check(is_equal_approx(CharacterDB.move_speed(), 300.0) and not _reports(CharacterDB.errors, "move_speed "), "MOVE SPEED CONFIG: a move_speed of its own is read as it is (300)")
	CharacterDB._reset()
	CharacterDB._parse({})
	CharacterDB._loaded = true
	_check(is_equal_approx(CharacterDB.move_speed(), 452.5) and CharacterDB.DEFAULT_MOVE_SPEED == 452.5 and not _reports(CharacterDB.errors, "move_speed "),
		"MOVE SPEED CONFIG: not written = the default 452.5, and nothing to complain about")
	var bad_ok := true
	var bad_detail := PackedStringArray()
	for bad in [0, -100.0, "fast", true, [452.5]]:
		CharacterDB._reset()
		CharacterDB._parse({"move_speed": bad})
		CharacterDB._loaded = true
		var one := is_equal_approx(CharacterDB.move_speed(), CharacterDB.DEFAULT_MOVE_SPEED) and _reports(CharacterDB.errors, "move_speed ")
		bad_ok = bad_ok and one
		bad_detail.append("%s -> %.1f" % [str(bad), CharacterDB.move_speed()])
	_check(bad_ok, "MOVE SPEED CONFIG: written wrong (0 / negative / a string / a bool / a list) = the default 452.5 and one complaint each  %s" % " | ".join(bad_detail))
	CharacterDB._reset()
	CharacterDB._parse({"speed": 300.0})
	CharacterDB._loaded = true
	_check(_reports(CharacterDB.errors, "'speed'"), "MOVE SPEED CONFIG: a misspelt key next to it is still reported")
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	_check(CharacterDB.errors.is_empty() and is_equal_approx(CharacterDB.move_speed(), 452.5), "MOVE SPEED CONFIG: the real table loads again, without errors")

	# --- 怪物表: 老的那几种(写死的表)的移速 = 老的值(人物 105 高的时候)的一半 x k, 逐种对着写死的数;
	# 任务 65 加的 32 种(一张图当画面的)不在这张表里, 只数它们的个数、查移速是正数
	var table_ok_speed := true
	var table := [["slime", 110.0, 151.0], ["mirage_slime", 130.0, 178.5], ["ogre", 75.0, 103.0], ["ogre_boss", 85.0, 116.5], ["shadow_clone", 260.0, 356.5],
		["blade_slime", 120.0, 164.5], ["hex_slime", 100.0, 137.0], ["spore_slime", 125.0, 171.5], ["ogre_warlord", 80.0, 109.5], ["ember_slime", 105.0, 144.0],
		["frost_slime", 95.0, 130.5]]
	var raw_monsters: Variant = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH)).get("monsters")
	var pictured := 0   # 任务 65 的 32 种(一张图当画面的)没有"老的值": 不在表里, 只查它们都有图、移速是正数
	for id in MonsterDB.ids():
		var old := false
		for row: Array in table:
			old = old or row[0] == id
		if not old:
			pictured += 1
			var one_def := MonsterDB.monster(id)
			table_ok_speed = table_ok_speed and one_def != null and not one_def.picture.is_empty() and one_def.move_speed > 0.0
	var table_ok: bool = MonsterDB.ids().size() == table.size() + pictured and MonsterDB.errors.is_empty() and raw_monsters is Array and raw_monsters.size() == table.size() + pictured
	var table_detail := PackedStringArray()
	for row: Array in table:
		var def := MonsterDB.monster(row[0])
		var v := def.move_speed if def != null else -1.0
		var in_file := false
		if raw_monsters is Array:
			for entry: Dictionary in raw_monsters:
				in_file = in_file or (entry.get("id") == row[0] and not (entry.get("move_speed") is bool) and absf(float(entry.get("move_speed", -1.0)) - float(row[2])) < 0.001)
		var one := absf(v - float(row[2])) < 0.001 and absf(v - float(row[1]) * k * 0.5) <= 1.0 and in_file
		table_ok = table_ok and one
		table_detail.append("%s %.1f%s" % [row[0], v, "" if one else " (!)"])
	table_ok = table_ok and table_ok_speed
	_check(table_ok, "MOVE SPEED CONFIG: every old monster in monsters.json walks at half what it did - its old speed (before the character grew to 288) x k / 2, read from the file; the picture kinds added by task 65 (%d of them) walk at a positive speed  %s" % [pictured, " | ".join(table_detail)])

	# --- 人物: 场景里不再写移速, 进场景树的时候读人物表
	var hero: Player = load("res://scenes/player.tscn").instantiate()
	var stock := Entity.new()
	var scene_speed: float = hero.move_speed
	var stock_speed: float = stock.move_speed
	hero.free()
	stock.free()
	var main := await _spawn_main()
	var player := _player(main)
	_pacify(main)
	# 新人物穿着开局礼包里的皮靴(+3% 移速): 加成照旧叠在人物表的数上
	var with_boots := player.move_speed
	_check(scene_speed == stock_speed and absf(scene_speed - 452.5) > 1.0 and is_equal_approx(player._base_move_speed, 452.5) and is_equal_approx(with_boots, 452.5 * 1.03),
		"MOVE SPEED: the player's scene no longer carries a speed (a fresh node comes with the stock %.0f) - the table's 452.5 is the base, with the starter kit's boots (+3%%) on top of it  [base %.1f, speed %.1f]" % [stock_speed, player._base_move_speed, with_boots])
	_check(player.inventory.unequip("shoes") and is_equal_approx(player.move_speed, 452.5), "MOVE SPEED: ...and with the boots off the player walks at exactly the table's 452.5  [%.1f]" % player.move_speed)
	# 走半秒: 走过 226 px(452.5 的一半; 原来 905 的时候是 452)
	player.global_position = _at(main, Vector2(400.0, 464.0))
	await _step(2)
	var x0 := player.global_position.x
	Input.action_press("move_right")
	await _step(30)
	var walked := player.global_position.x - x0
	var v_walk := player.velocity.x
	Input.action_release("move_right")
	await _step(2)
	_check(absf(walked - 452.5 * 0.5) <= 0.5 and absf(v_walk - 452.5) <= 0.01 and player.velocity == Vector2.ZERO,
		"MOVE SPEED: half a second of walking covers 226 px - half a second of 452.5 (it used to cover 452)  [%.1f px, velocity %.1f]" % [walked, v_walk])
	# 冲刺 = 移速 x basic.dash.speed(1.6) = 724(原来 1448)
	player.global_position = _at(main, Vector2(400.0, 464.0))
	await _step(2)
	await _double_tap("move_right")
	_check(player.is_dashing() and is_equal_approx(player.velocity.x, 724.0) and is_equal_approx(player.velocity.x, player.move_speed * SkillDB.dash_speed()),
		"MOVE SPEED: dashing runs at move_speed x basic.dash.speed = 724 px/s (it used to be 1448)  [%.1f]" % player.velocity.x)
	Input.action_release("move_right")
	await _step(2)
	# 减益叠在人物表的数上: -50% 是 226.25
	_check(player.apply_debuff({"name": "Test Slow", "time": 2.0, "stats": {"move_speed": -50.0}}, null) and is_equal_approx(player.move_speed, 226.25),
		"MOVE SPEED: a 50%% slow on the player leaves 226.25 - half of the halved 452.5  [%.2f]" % player.move_speed)
	player.debuffs.clear()
	player._on_debuffs_changed()

	# --- 召唤物(怪物表里 ally 的那一种)没有要打的目标时跟着人物走: 速度是它在怪物表里的(356.5, 原来 713)。
	#     走真的召出来的那条路(player._release -> Summon.call_: 它站在人物这一边), 先清场——场上 AI 关着的怪也是它"最近的怪"。
	#     (第一版直接 MonsterDB.spawn 了一只、也没清场: 那只是怪物那一边的, 把人物当成要打的, 走的是追怪那一条——速度碰巧也是表里的移速,
	#     "跟着人物走"那一句改坏了也量不出: 变异检查里唯一的一处绿)
	await _clear_field(main)
	player._release(SkillDB.attack(SkillDB.skill("phantom_double"), 1))
	var clone: Summon = null
	if not player.summons_of("phantom_double").is_empty():
		clone = player.summons_of("phantom_double")[0]
		clone.global_position = _at(main, Vector2(300.0, 464.0))
		clone.velocity = Vector2.ZERO
	player.global_position = _at(main, Vector2(640.0, 464.0))
	player.velocity = Vector2.ZERO
	await _step(2)
	var follows: bool = clone != null and clone.team == Entity.Team.PLAYER and clone._foe() == null and is_equal_approx(clone.velocity.length(), 356.5) \
		and clone.global_position.x > 300.0 and clone.global_position.x < 330.0 and clone.velocity.x > 0.0
	_check(follows, "MOVE SPEED: a summoned clone with nothing to fight walks after its master at its table speed - 356.5 px/s (it used to be 713)  [velocity %s, x %s]" %
		["%.1f" % clone.velocity.length() if clone != null else "-", "%.1f" % clone.global_position.x if clone != null else "-"])
	if clone != null:
		clone.queue_free()
	await _step(2)
	# 游走(没有目标 / 目标太远的时候): 速度是表里的移速 x wander_speed_scale(0.6)
	var loner := _spawn_monster(main, "slime", Vector2(300.0, 464.0))
	loner._wander_timer = 10.0
	loner._wander_dir = Vector2.RIGHT
	loner._wander(1.0 / 60.0)
	_check(is_equal_approx(loner.velocity.length(), 151.0 * 0.6), "MOVE SPEED: wandering runs at the table's speed x wander_speed_scale - 90.6 px/s for a slime  [velocity %.1f]" % loner.velocity.length())
	loner.queue_free()
	await _step(2)

	# --- 生成的怪按表里的数走: 史莱姆追人物的速度是 151(原来 302), 减益叠在这上面
	var slime := _spawn_monster(main, "slime", Vector2(300.0, 464.0))
	player.global_position = _at(main, Vector2(640.0, 464.0))
	player.velocity = Vector2.ZERO
	await _step(2)
	slime.ai_enabled = true
	var sx := slime.global_position.x
	await _step(10)
	slime.ai_enabled = false
	_check(is_equal_approx(slime.velocity.length(), 151.0) and absf(slime.global_position.x - sx - 151.0 * 10.0 / 60.0) <= 0.5 and slime.global_position.x < player.global_position.x - 150.0,
		"MOVE SPEED: a slime closing in on the player walks at its table speed - 151 px/s, 25 px in ten frames (it used to be 302 / 50)  [%.1f px, velocity %.1f]" % [slime.global_position.x - sx, slime.velocity.length()])
	_check(slime.apply_debuff({"name": "Test Slow", "time": 2.0, "stats": {"move_speed": -50.0}}, player) and is_equal_approx(slime.move_speed, 75.5),
		"MOVE SPEED: a 50%% slow leaves the slime 75.5 - half of the halved 151  [%.2f]" % slime.move_speed)
	await _drop(main)

## 一段画面(读进来之后的样子)的图上真正有内容的那一段有多高(全透明的边不算——小物件落盘时内容贴着画布的下沿, 顶上可能留着一截透明);
## 没有图 / 读不出来是 0
func _ink_height(v: Dictionary) -> float:
	var t: Texture2D = Art.texture(str(v.get("path", ""))) if v.get("kind", "") == "image" else null
	if t == null:
		return 0.0
	var img: Image = t.get_image()
	return float(img.get_used_rect().size.y) if img != null else 0.0

## 一段画面(配置里的 visual 读进来之后的样子, 或者原来的写法)上写的 scale: 一张图 / 一段序列帧的是它自己的; 待机 / 挨打 / 碎那种分几段的, 每一段各一个。没写 scale 的算 1
func _visual_scales(spec: Dictionary) -> Array:
	if spec.is_empty():
		return []
	if spec.has("scale") or not (spec.values()[0] is Dictionary):
		var s: Variant = spec.get("scale", 1.0)
		return [s.x if s is Vector2 else float(s)]
	var out: Array = []
	for part: Variant in spec.values():
		out.append_array(_visual_scales(part))
	return out

# ---------------------------------------------------------------- 场地的内容
## 城镇 / 区域里一块场地的内容是否摆放合法: 挡路的东西都在地面里, 而且不挡门 / 出口的触发区和落点、开局站的位置。
## 开放的边缘整条边都能走, 落点沿着整条边都有可能, 所以靠边的一条都要空着。foot = 玩家脚底占地区域的大小
func _place_is_valid(p: Place, foot: Vector2) -> bool:
	var ground := p.arena.ground_rect()
	var obstacles := _obstacles_under(p.world)
	for ob in obstacles:
		if not ground.encloses(ob.footprint()):
			return false
	# 要保持畅通的位置: 开局站的地方, 每个出口和每扇门的触发区(地面里的那一段)与落点
	var spots: Array[Rect2] = [Rect2(p.def.spawn - foot * 0.5, foot)]
	for e in p.def.exits:
		spots.append(p.arena.door_zone(e.dir).intersection(ground))
		if p.arena.is_open_edge(e.dir):
			# 开放的边缘: 从这条边的一端到另一端的落点连成的一条
			var rg := p.arena.door_range(e.dir)
			var a := p.arrival_from(e.dir, rg.x + Place.EDGE_MARGIN)
			var b := p.arrival_from(e.dir, rg.y - Place.EDGE_MARGIN)
			spots.append(Rect2(a, b - a).abs().grow(foot.x * 0.5))
		else:
			spots.append(Rect2(p.arrival_from(e.dir, p.arena.door_center(e.dir)) - foot * 0.5, foot))
	for portal in p.portals:
		var zone := portal.trigger_rect()
		if not ground.encloses(zone):
			return false
		spots.append(zone)
		spots.append(Rect2(portal.arrival() - foot * 0.5, foot))
	for spot in spots:
		for ob in obstacles:
			if spot.intersects(ob.footprint()):
				return false
	return true

## 一张地图里所有场地上的挡路的东西
func _map_obstacles(m: PlaceMap) -> Array:
	var result: Array = []
	for p in m.places:
		result.append_array(_obstacles_under(p.world))
	return result

## world 下面所有挡路的东西(Prop 里只有 blocking 的才算)
func _obstacles_under(world: Node) -> Array:
	var result: Array = []
	for node in world.get_children():
		var prop := node as Prop
		if node is Obstacle and (prop == null or prop.blocking):
			result.append(node)
	return result

# ---------------------------------------------------------------- 游戏流程: 城镇 -> 大地图 -> 地牢
## 开局在城镇; 按 N, 或者走进城镇后墙脚下通往某个区域的门, 打开世界地图; 在上面选地牢和难度, Enter 进地牢;
## 地牢里 R 再来一次(同一个难度), B 回城。这一段用真实的黑屏过渡(不把 fade_time 设成 0), 顺便检查过渡期间输入是锁着的。
## 街区之间怎么走见 _test_town, 怎么选 / 难度怎么解锁见 _test_world_map
func _test_flow() -> void:
	_wipe_save()   # 用真的黑屏过渡, 所以没走 _spawn: 存档要自己清(开局是新人物)
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	var game := main.get_node("Game") as Game
	get_tree().root.add_child(main)
	await get_tree().process_frame
	var battle: BattleSpace = main.get_node("Battle")
	var player := game.player
	var map := _world_map(main)
	var hud := main.get_node("HUD")
	var areas := WorldDB.areas()
	var first: GameData.AreaDef = areas[0]
	var normal := WorldDB.difficulty(0)
	var expert := WorldDB.difficulty(1)

	# --- 开局: 城镇的开局街区。大地图没开, 黑屏过渡的中途也打不开
	var town := game.place as PlaceMap
	var square := town.current
	_check(town != null and town.def == TownDB.start_town() and game.area == null, "TOWN: the game starts in town")
	_check(game.transitioning and player.input_locked, "TOWN: the first screen fades in from black, input locked meanwhile")
	_check(not game.world_map_open and not map.is_open() and not game.open_world_map(), "MAP: the world map starts closed and cannot be opened during a transition")
	await _settle(main)
	_check(not game.transitioning and not player.input_locked and game.place == town, "TOWN: input is unlocked once the fade is over")
	_check(player.get_parent() == square.world and player.arena == square.arena and player.global_position.distance_to(square.def.spawn) <= 0.01,
		"TOWN: the player walks around in the start district, at its spawn point")
	_check(battle.entities.size() == 1 and battle.entities.has(player), "TOWN: no monsters in town, the player is the only entity")
	_check(battle.obstacles.size() == _map_obstacles(town).size() and battle.obstacles.size() > 0,
		"TOWN: the houses / trees / fountain of every district are registered as terrain (%d)" % battle.obstacles.size())
	var districts_ok := true
	for p in town.places:
		districts_ok = districts_ok and _place_is_valid(p, player.footprint)
	_check(districts_ok, "TOWN: in every district nothing blocks a gate, an exit, its landing spot or the spawn point")
	_check(game.camera.is_current() and game.camera.global_position.distance_to(square.center) < 0.01, "TOWN: the camera is centred on the start district")
	# 门: 每个区域一扇, 在某个街区的后墙脚下, 门牌写着区域的名字, 触发区贴着后墙
	var gates_ok := true
	for a in areas:
		var district := _district_of_gate(town, a.id)
		gates_ok = gates_ok and district != null and district.portals.size() == 1
		if district != null and district.portals.size() == 1:
			var portal := district.portals[0]
			var zone := portal.trigger_rect()
			var top := district.arena.ground_rect().position.y
			gates_ok = gates_ok and portal.target_id == a.id and portal.sign_text() == PackedStringArray([a.display_name, a.describe()])
			# 触发区是门洞脚线上下各一截的窄带(48 高): 脚线在 top + GATE_INSET, 带子从脚线上 36 探到脚线下 12
			gates_ok = gates_ok and zone.position.y >= top and zone.end.y <= top + Place.GATE_INSET + (Portal.TRIGGER.end.y - Portal.SORT_LIFT)
	_check(gates_ok, "TOWN: one gate per area along the back wall of a district, signed with that area")

	# 跳到第一个区域的那扇门所在的街区: 站在门前不动不会触发; 城镇里 R / B 没有用
	var gate_district := _district_of_gate(town, first.id)
	town.jump_to(gate_district.cell)
	await _step(2)
	_check(town.cell == gate_district.cell and game.camera.global_position.distance_to(gate_district.center) < 0.01,
		"TOWN: jump_to moves the player to another district and the camera follows")
	player.global_position = gate_district.portals[0].arrival()
	await _step(10)
	_check(game.place == town and not game.transitioning and not game.world_map_open and town.cell == gate_district.cell, "TOWN: standing in front of a gate does not trigger it")
	await _press("reset")
	await _press("back_to_town")
	await _step(3)
	_check(game.place == town and not game.transitioning, "TOWN: R / B do nothing outside a dungeon")

	# --- 走进这扇门 -> 打开大地图(不切换地点), 选中它通向的区域; 人物停下, 还站在这个街区里
	var went: bool = await _walk_into_portal(main, gate_district.portals[0])
	_check(went and game.world_map_open and player.input_locked and map.is_open(), "GATE: walking into a gate opens the world map, input locked meanwhile")
	_check(game.place == town and not game.transitioning and town.cell == gate_district.cell, "GATE: opening the map is not a change of place: the player is still in that district")
	_check(map.selected_area() == first and map.selected_dungeon() == first.dungeons[0], "GATE: the map opens on the area the gate leads to, its first dungeon selected")
	# N 关掉: 人物恢复控制。还站在门洞里, 不会再触发一次
	await _press("toggle_world_map")
	_check(not map.is_open() and not game.world_map_open and not player.input_locked and game.place == town, "MAP: N closes it and gives the player control back")
	await _step(10)
	_check(game.place == town and not game.world_map_open and not game.transitioning, "GATE: standing in the doorway after closing the map does not open it again")

	# --- 在城镇里随便哪儿按 N 都打得开; 开着的时候人物不能动, 别的窗口也收不到按键
	town.jump_to(square.cell)
	await _step(2)
	await _press("toggle_world_map")
	_check(map.is_open() and game.world_map_open and player.input_locked and game.place == town, "MAP: N opens it anywhere in town")
	var stood := _at(main, Vector2(600, 500))
	player.global_position = stood
	Input.action_press("move_right")
	await _step(10)
	Input.action_release("move_right")
	_check(player.global_position.distance_to(stood) < 0.01, "MAP: the player cannot move while the map is open")
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _press("toggle_character")
	_check(not main.get_node("ItemUI").is_open() and not main.get_node("SkillUI").is_open() and not main.get_node("CharacterUI").is_open(),
		"MAP: I / K / P do not reach the other windows while the map is open")
	await _press("ui_cancel")
	_check(not map.is_open() and not game.world_map_open and not player.input_locked, "MAP: Esc closes it too")

	# --- 在大地图上选一个地牢进去: 点地牢行, 点 Enter -> 黑屏过渡 -> 那个地牢的第一档难度
	await _press("toggle_world_map")
	await _step(2)
	var target: GameData.DungeonDef = first.dungeons[1]
	await _mouse_click(map.row(1).get_global_rect().get_center())
	_check(map.selected_dungeon() == target and map.selected_area() == first and map.selected_difficulty() == normal,
		"MAP: clicking a dungeon row selects it; a dungeon never cleared starts on the lowest difficulty")
	var old_town := town
	await _mouse_click(map.enter_button().get_global_rect().get_center())
	_check(not map.is_open() and game.transitioning and player.input_locked and game.place == old_town,
		"ENTER: Enter dungeon closes the map and starts the transition, input locked while the screen fades out")
	_check(_fade_text(main) == [target.display_name, "DUNGEON  ·  " + target.describe(normal)], "ENTER: the black screen names the dungeon and its difficulty")
	await _settle(main)
	var d := _dungeon(main)
	_check(d != null and d.def == target and d.difficulty == normal, "DUNGEON: Enter leads to that dungeon on the chosen difficulty")
	_check(d.layout.room_count() == target.room_count and d.layout.is_fully_connected() and d.grid_size == target.grid_size,
		"DUNGEON: the layout is generated from the dungeon's definition (%d rooms)" % d.layout.room_count())
	_check(d.player == player and d.camera == game.camera and game.camera.is_current(), "DUNGEON: the dungeon uses the shared player and camera")
	_check(player.get_parent() == d.room.world and player.arena == d.room.arena and d.cell == d.layout.start_cell, "DUNGEON: the player starts in the dungeon's start room")
	_check(not is_instance_valid(old_town) and battle.entities.size() == d.room.monsters.size() + 1, "DUNGEON: the town is freed, the registry holds the player + the start room's monsters (%d)" % battle.entities.size())
	_check(game.area == first and game.current_dungeon == target and not game.world_map_open and not player.input_locked,
		"DUNGEON: the game remembers the area and the dungeon; the map is closed and the player is in control")
	_check(game.camera.global_position.distance_to(d.room.position + Dungeon.ROOM_SIZE * 0.5) < 0.01, "DUNGEON: the camera is centred on the start room")
	_check(hud.current_subtitle() == target.describe(normal), "DUNGEON: the HUD's help panel names the difficulty under the dungeon's name")
	await _press("toggle_world_map")
	_check(not map.is_open() and not game.world_map_open and game.place == d, "DUNGEON: N does not open the map inside a dungeon")

	# --- 通关: 清掉 Boss 房 -> 记下"第一档通关了", 第二档解锁, 在人物头顶报一下
	var won := [0]
	var unlocked: Array[GameData.DifficultyDef] = []
	game.difficulty_unlocked.connect(func(_def: GameData.DungeonDef, diff: GameData.DifficultyDef) -> void: unlocked.append(diff))
	d.dungeon_cleared.connect(func() -> void: won[0] += 1)
	await _clear_boss_room(main)
	_check(won[0] == 1 and game.cleared_rank(target.id) == 1 and unlocked == [expert], "CLEAR: clearing the dungeon on its lowest difficulty records it and unlocks the next one")
	_check(_floating(main, "%s difficulty unlocked" % expert.display_name), "CLEAR: the new difficulty is announced above the player's head")

	# --- R: 再来一次(新的地牢, 同一个定义, 同一个难度)
	var old := d
	await _press("reset")
	_check(game.transitioning, "RETRY: R in a dungeon starts a new run")
	await _settle(main)
	d = _dungeon(main)
	_check(d != null and d != old and d.def == target and d.difficulty == normal and d.layout.room_count() == target.room_count,
		"RETRY: R rebuilds the same dungeon from a new layout, on the same difficulty")
	_check(not is_instance_valid(old) and battle.entities.size() == d.room.monsters.size() + 1 and _all_alive(battle.entities),
		"RETRY: the old dungeon is freed and leaves nothing in the registry")

	# --- B: 回城, 站在城镇里通往这个区域的那扇门前(那扇门所在的街区)
	old = d
	await _press("back_to_town")
	_check(game.transitioning, "RETURN: B in a dungeon starts the trip back to town")
	await _settle(main)
	town = game.place as PlaceMap
	var back := town.current
	_check(town != null and town.def == TownDB.start_town() and town.cell == _district_of_gate(town, first.id).cell,
		"RETURN: B brings the player back to town, into the district the area's gate is in")
	_check(not is_instance_valid(old) and _all_alive(battle.entities) and _all_alive(battle.obstacles), "RETURN: the dungeon is freed and leaves nothing in the registry")
	_check(player.get_parent() == back.world and player.arena == back.arena and player.global_position.distance_to(back.arrival_at_portal(first.id)) <= 0.01,
		"RETURN: the player stands in front of the gate leading to that area")
	_check(battle.entities.size() == 1 and battle.obstacles.size() == _map_obstacles(town).size(), "RETURN: only the player and the town's terrain are left")
	_check(game.camera.global_position.distance_to(back.center) < 0.01 and game.cleared_rank(target.id) == 1, "RETURN: the camera is centred on that district, the clear record survives")
	await _step(20)
	_check(game.place == town and not game.transitioning and not game.world_map_open, "RETURN: standing in front of the gate does not bounce the player back")

	# --- 再按 N: 还记着上次的地牢, 难度默认停在刚解锁的第二档; Enter 进去就是它
	await _press("toggle_world_map")
	_check(map.is_open() and map.selected_dungeon() == target and map.selected_difficulty() == expert,
		"MAP: reopened, the map remembers the dungeon and defaults to the difficulty just unlocked")
	await _mouse_click(map.enter_button().get_global_rect().get_center())
	await _settle(main)
	d = _dungeon(main)
	_check(d != null and d.def == target and d.difficulty == expert and game.area == first, "DUNGEON: Enter goes in on the unlocked difficulty")
	await game.enter_town()
	await _settle(main)
	_check(not is_instance_valid(d) and game.place is PlaceMap and not player.input_locked, "RETURN: enter_town works from a dungeon entered on any difficulty")

	# --- 其它区域的门: 各自打开大地图并选中自己(不算进了那个区域); Esc 关掉之后站在门洞里不会再触发
	var others_ok := true
	for i in range(1, areas.size()):
		var district := _district_of_gate(game.place as PlaceMap, areas[i].id)
		(game.place as PlaceMap).jump_to(district.cell)
		await _step(2)
		var entered: bool = await _walk_into_portal(main, district.portals[0])
		others_ok = others_ok and entered and map.is_open() and map.selected_area() == areas[i] and map.selected_dungeon() == areas[i].dungeons[0]
		others_ok = others_ok and game.area == first and game.place is PlaceMap
		await _press("ui_cancel")
		others_ok = others_ok and not map.is_open() and not game.world_map_open and not player.input_locked
		await _step(10)
		others_ok = others_ok and not map.is_open() and not game.transitioning
	_check(others_ok, "GATES: every other area's gate opens the map on that area; Esc closes it without re-triggering")
	await _drop(main)

# ---------------------------------------------------------------- 多街区的城镇
## 城镇由几个街区组成, 街区之间像地牢的房间一样相通, 但不一定要有门:
##   - 每块场地正好一屏宽, 纵深各不相同(前沿都在同一高度)
##   - 走出开放的边缘 -> 换到相邻的街区, 镜头滑过去; 横向保留纵深, 纵向保留横向位置, 新场地更浅时落点夹在它的地面里
##   - 没有出口的边缘走不出去; 街区一直都在, 换街区不会在登记表里留下东西
## 黑屏过渡和门通向哪里见 _test_flow, 这一段只管街区之间。
func _test_town() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var battle: BattleSpace = main.get_node("Battle")
	var hud := main.get_node("HUD")
	var town := game.place as PlaceMap
	var def := TownDB.start_town()
	var changes: Array = []
	town.place_changed.connect(func(c: Vector2i, _p: Place) -> void: changes.append(c))
	var went := false

	# --- 布局: 连通; 每块一屏宽、前沿同高、纵深按定义各不相同; 出口成对
	_check(town.def == def and def.layout.is_fully_connected(), "DISTRICTS: the town is a connected map of districts (%d)" % def.places.size())
	_check(town.places.size() == def.places.size() and town.places.size() >= 3, "DISTRICTS: every district of the definition is built")
	var geometry_ok := true
	var depths := {}
	for p in town.places:
		var r := p.arena.ground_rect()
		# 前沿按场地局部坐标比(不在第 0 行的场地整体上下错开一屏的整数倍)
		geometry_ok = geometry_ok and r.size.x == Place.SIZE.x and r.end.y == p.position.y + Place.FRONT_Y and r.size.y == p.def.depth
		geometry_ok = geometry_ok and p.position == Vector2(p.cell) * Place.SIZE and p.cell == p.def.cell
		depths[p.def.depth] = true
	_check(geometry_ok, "DISTRICTS: every district is one screen wide with its front edge at the same height, and as deep as defined")
	_check(depths.size() >= 2, "DISTRICTS: the districts differ in depth  %s" % [depths.keys()])
	var exits_ok := true
	var open_edges := 0
	for p in town.places:
		for e in p.def.exits:
			var n := town.place_at(DungeonLayout.step(p.cell, e.dir))
			exits_ok = exits_ok and n != null and n.def.has_exit(DungeonLayout.opposite(e.dir))
			exits_ok = exits_ok and p.arena.has_door(e.dir) and p.arena.door_open(e.dir) and p.arena.is_open_edge(e.dir) == e.is_open()
			if n != null:
				exits_ok = exits_ok and n.arena.is_open_edge(DungeonLayout.opposite(e.dir)) == e.is_open()
		for dir: int in DungeonLayout.DIRS:
			if p.arena.is_open_edge(dir):
				open_edges += 1
	_check(exits_ok, "DISTRICTS: every exit leads to a neighbour with the matching exit back")
	_check(open_edges > 0, "DISTRICTS: %d edges are open streets without a doorway" % open_edges)
	# 远山衔接: 一样深的相邻场地之间互相延伸(镜头滑过去时交界处接得上); 深度不同的不延伸(会盖住对方的地面)
	var east := town.place_at(DungeonLayout.step(town.cell, DungeonLayout.Dir.RIGHT))
	var west := town.place_at(DungeonLayout.step(town.cell, DungeonLayout.Dir.LEFT))
	_check(east.arena.position.y == town.current.arena.position.y and west.arena.position.y > town.current.arena.position.y
		and town.current.arena.hills_bleed_right == Arena.HILLS_BLEED and east.arena.hills_bleed_left == Arena.HILLS_BLEED
		and town.current.arena.hills_bleed_left == 0.0 and west.arena.hills_bleed_right == 0.0,
		"DISTRICTS: the hills run on into the equally deep neighbour, not into the shallower one")

	# --- 开局: 在开局的街区; 登记表里是所有街区的东西
	var start := town.current
	_check(town.cell == def.layout.start_cell and start.def.cell == town.cell and town.visited == {town.cell: true}, "START: the player begins in the town's start district")
	_check(player.get_parent() == start.world and player.arena == start.arena and game.camera.global_position.distance_to(start.center) < 0.01, "START: the player and the camera are in the start district")
	_check(battle.entities.size() == 1 and battle.obstacles.size() == _map_obstacles(town).size(), "START: all the town's terrain is registered, the player is the only entity")
	_check(hud.current_subtitle() == "TOWN  ·  " + start.def.display_name, "START: the HUD names the start district")

	# --- 走出右边的开放边缘 -> 右边那个街区: 落点在左边里侧, 纵深保留; 滑动期间锁输入; 旧的街区还在
	went = await _walk_into_door(main, DungeonLayout.Dir.RIGHT, Vector2(1200, 450))
	_check(went and east != null and town.transitioning and player.input_locked and town.cell == east.cell and town.current == east,
		"SLIDE: walking off the open right edge starts the change to the district on the right, input locked meanwhile")
	_check(east != null and player.get_parent() == east.world and player.arena == east.arena and player.global_position.distance_to(east.to_global(Vector2(112.0, 450.0))) <= 0.01,
		"SLIDE: the player lands just inside the new district's left edge, at the same depth")
	var mid_x := game.camera.global_position.x
	_check(mid_x >= start.center.x - 0.01 and mid_x <= east.center.x, "SLIDE: the camera is on its way to the new district")
	while town.transitioning:
		await get_tree().physics_frame
	await _step(2)
	_check(not town.transitioning and not player.input_locked and game.camera.global_position.distance_to(east.center) < 0.01, "SLIDE: the camera settles on the new district and input is unlocked")
	_check(changes == [east.cell] and town.visited == {start.cell: true, east.cell: true}, "SLIDE: place_changed fired once, both districts count as visited")
	_check(is_instance_valid(start) and _all_alive(battle.obstacles) and battle.obstacles.size() == _map_obstacles(town).size(), "SLIDE: the old district stays alive, nothing in the registry went stale")
	_check(hud.current_subtitle() == "TOWN  ·  " + east.def.display_name, "SLIDE: the HUD names the new district")

	# --- 走回左边 -> 回到开局的街区: 落点在它右边里侧
	went = await _walk_into_door(main, DungeonLayout.Dir.LEFT, Vector2(60, 500))
	_check(went and town.cell == start.cell and player.global_position.distance_to(start.to_global(Vector2(Place.SIZE.x - 112.0, 500.0))) <= 0.01,
		"BACK: walking off the left edge returns to the start district, just inside its right edge")
	while town.transitioning:
		await get_tree().physics_frame
	await _step(2)

	# --- 深度不同: 左边那个街区比广场浅。贴着广场上沿走出去, 落点夹在它的地面里(离上沿 EDGE_MARGIN)
	var west_top := west.arena.ground_rect().position.y
	# 贴着上沿走: 脚底得离地面上沿至少半个占地的纵深(33 / 2)才走得出门洞的范围(door_passes 留了半个脚底的余量), 所以从 +20 走步
	went = await _walk_into_door(main, DungeonLayout.Dir.LEFT, Vector2(60, start.arena.ground_rect().position.y + 20.0))
	_check(went and town.cell == west.cell and player.global_position.distance_to(west.to_global(Vector2(Place.SIZE.x - 112.0, west_top + Place.EDGE_MARGIN))) <= 0.01,
		"DEPTH: arriving in a shallower district, the landing spot is clamped into its ground")
	while town.transitioning:
		await get_tree().physics_frame
	await _step(2)
	_check(west.arena.ground_rect().has_point(player.global_position) and not town.transitioning and not player.input_locked, "DEPTH: the player stands on the shallower district's ground, in control")

	# --- 纵向: 从广场南边的台阶下去 -> 南边的街区, 再从它的北门(拱门)走回来
	var south := town.place_at(DungeonLayout.step(start.cell, DungeonLayout.Dir.DOWN))
	town.jump_to(start.cell)
	await _step(2)
	went = await _walk_into_door(main, DungeonLayout.Dir.DOWN, Vector2(640, 540))
	_check(went and town.cell == south.cell and south.arena.has_door(DungeonLayout.Dir.UP) and not south.arena.is_open_edge(DungeonLayout.Dir.UP),
		"STEPS: walking down the front steps leads to the district below, whose way back is a doorway")
	_check(player.global_position.distance_to(south.arena.ground_rect().position + Vector2(640.0, 112.0)) <= 0.01,
		"STEPS: the player lands just inside that district's back doorway, at the same lateral position")
	while town.transitioning:
		await get_tree().physics_frame
	await _step(2)
	went = await _walk_into_door(main, DungeonLayout.Dir.UP, Vector2(640, 440))
	_check(went and town.cell == start.cell and player.global_position.distance_to(start.to_global(Vector2(640.0, Place.FRONT_Y - 112.0))) <= 0.01,
		"STEPS: walking up through the back doorway returns to the steps of the district above")
	while town.transitioning:
		await get_tree().physics_frame
	await _step(2)

	# --- 没有出口的边缘: 在左边的街区朝左走, 走不出地面
	town.jump_to(west.cell)
	await _step(2)
	went = await _walk_into_door(main, DungeonLayout.Dir.LEFT, Vector2(60, 500))
	_check(not went and town.cell == west.cell and not town.transitioning and west.arena.ground_rect().has_point(player.global_position),
		"CLOSED EDGE: an edge without an exit cannot be walked through")
	await _step(2)

	# --- jump_to: 玩家 / 镜头 / HUD 一起过去
	var north := town.place_at(start.cell + Vector2i(0, -1))
	town.jump_to(north.cell)
	await _step(2)
	_check(town.cell == north.cell and player.get_parent() == north.world and player.global_position.distance_to(north.spawn_point()) <= 0.01
		and game.camera.global_position.distance_to(north.center) < 0.01, "JUMP: jump_to moves the player and the camera to a district")
	_check(town.visited.has(north.cell) and hud.current_subtitle() == "TOWN  ·  " + north.def.display_name, "JUMP: the district counts as visited, the HUD follows")
	await _drop(main)

# ---------------------------------------------------------------- 城镇小地图
## 小地图的连线里有没有 a <-> b 这一条(open = 它该不该是开放的街道)
func _has_link(links: Array, a: Vector2i, b: Vector2i, open: bool) -> bool:
	for l: Dictionary in links:
		if (l["from"] == a and l["to"] == b) or (l["from"] == b and l["to"] == a):
			return l["open"] == open
	return false

## 右上角的城镇小地图(TownMap, 画在 HUD 的面板里): 和地牢的状态面板互斥; 街区的方块按格子摆、连线 = 两边都有出口才走得通、
## 当前的高亮、门 / 商店的记号、鼠标停上去看名字和里面有什么; 换街区 / 换语言 / 换地点的时候跟着换
func _test_town_map() -> void:
	var main := await _spawn()
	var game := _game(main)
	var hud := main.get_node("HUD")
	var town := game.place as PlaceMap
	var town_id := town.get_instance_id()
	var tm: TownMap = hud.town_map()
	var items: CanvasLayer = main.get_node("ItemUI")
	# 鼠标先挪到屏幕外面: 前面的测试停在哪儿它就还在哪儿
	await _mouse_move(Vector2(-200.0, -200.0))
	await _step(2)
	var square := town.place_at(Vector2i.ZERO)
	var square_def: GameData.PlaceDef = TownDB.start_town().place_at(Vector2i.ZERO)
	var west := town.place_at(Vector2i(-1, 0))
	var east := town.place_at(Vector2i(1, 0))
	var north := town.place_at(Vector2i(0, -1))
	var south := town.place_at(Vector2i(0, 1))
	# 四个角上的门坊(任务 47): 每一座只有一扇晶门(通向一座大陆), 靠一条开放的街道接到北区的左边 / 右边、南街的左边 / 右边
	var frost := town.place_at(Vector2i(-1, -1))
	var sky := town.place_at(Vector2i(1, -1))
	var ember := town.place_at(Vector2i(-1, 1))
	var barren := town.place_at(Vector2i(1, 1))
	var square_info := PackedStringArray(["Market Square"])
	var west_info := PackedStringArray(["West Lane", "Gate   Sylvana", "Shop   Forge"])

	# --- 面板: 城镇里右上角是它, 地牢的状态面板藏着; 贴着右上角; 底边在物品栏窗口(顶在 y = 294)的上面; 不压左上角的说明面板
	var panel: Rect2 = hud.town_panel().get_global_rect()
	var help: Rect2 = hud._help.get_parent().get_global_rect()
	_check(hud.town_panel().visible and not hud.status_panel().visible and tm.map == town and tm.focus() == square,
		"TOWN MAP: in town the top-right corner shows the town map panel in place of the dungeon status panel, focused on the player's district")
	_check(is_equal_approx(panel.end.x, 1264.0) and is_equal_approx(panel.position.y, 16.0) and is_equal_approx(panel.size.x, 220.0),
		"TOWN MAP: the panel sits in the top-right corner, 16 px from the right edge and from the top, 220 wide  [%s]" % str(panel))
	_check(panel.end.y <= 282.0 and not panel.intersects(help), "TOWN MAP: the panel ends above the inventory window's top edge (y = 294), clear of the help panel  [bottom %.0f]" % panel.end.y)
	await _press("toggle_inventory")
	var inventory: Rect2 = items._window.get_global_rect()
	_check(items.is_open() and is_equal_approx(inventory.position.y, 294.0) and not panel.intersects(inventory), "TOWN MAP: with the inventory window open the two do not overlap  [panel %s, inventory %s]" % [str(panel), str(inventory)])
	await _press("toggle_inventory")
	await _step(1)
	_check(not items.is_open(), "TOWN MAP: the inventory window is closed again")

	# --- 标题 = 城镇的名字; 小地图下面写当前街区的名字, 再写它里面有什么(广场既没有门也没有商店: 只有名字)
	_check(hud._town_title.text == "ELMSFORD" and hud.town_info_texts() == square_info,
		"TOWN MAP: the panel is titled after the town; under the map it names the current district, which has neither a gate nor a shop  [%s]" % str(hud.town_info_texts()))

	# --- 方块: 一个街区一个, 一样大的正方形, 按格子摆(上下的街区在上下的行里, 左右的在左右); 全在小地图的范围内、互不重叠;
	#      人物只到过广场, 九个街区却都有方块(城镇小地图没有"走过才亮")
	var rs: Rect2 = tm.cell_rect(square.cell)
	var rw: Rect2 = tm.cell_rect(west.cell)
	var boxes_ok := rs.size.is_equal_approx(Vector2(36.0, 36.0)) and town.visited.size() == 1
	var inside := true
	var apart := true
	var rects: Array[Rect2] = []
	for p in town.places:
		var r: Rect2 = tm.cell_rect(p.cell)
		boxes_ok = boxes_ok and r.size.is_equal_approx(rs.size)
		inside = inside and Rect2(Vector2.ZERO, tm.size).encloses(r)
		for other in rects:
			apart = apart and not other.intersects(r)
		rects.append(r)
	_check(boxes_ok and inside and apart and rects.size() == 9, "TOWN MAP: from the start every district (9) has a square box (36 px), all inside the map and none overlapping  [%s]" % str(rects))
	_check(tm.cell_rect(north.cell).end.y <= rs.position.y and tm.cell_rect(south.cell).position.y >= rs.end.y and rw.end.x <= rs.position.x
		and tm.cell_rect(east.cell).position.x >= rs.end.x and is_equal_approx(rw.get_center().y, rs.get_center().y) and is_equal_approx(tm.cell_rect(north.cell).get_center().x, rs.get_center().x),
		"TOWN MAP: the boxes are laid out like the districts themselves - north above the square, south below it, west and east beside it")
	var ward_rects := {frost: tm.cell_rect(frost.cell), sky: tm.cell_rect(sky.cell), ember: tm.cell_rect(ember.cell), barren: tm.cell_rect(barren.cell)}
	# 霜门坊在北区的左边、天门坊在北区的右边(和北区同一行), 烬门坊在南街的左边、荒门坊在南街的右边; 左边一列和西巷对齐, 右边一列和东门对齐
	var corners_ok: bool = ward_rects[frost].end.x <= tm.cell_rect(north.cell).position.x and is_equal_approx(ward_rects[frost].position.y, tm.cell_rect(north.cell).position.y) \
		and ward_rects[sky].position.x >= tm.cell_rect(north.cell).end.x and is_equal_approx(ward_rects[sky].position.y, tm.cell_rect(north.cell).position.y) \
		and ward_rects[ember].end.x <= tm.cell_rect(south.cell).position.x and is_equal_approx(ward_rects[ember].position.y, tm.cell_rect(south.cell).position.y) \
		and ward_rects[barren].position.x >= tm.cell_rect(south.cell).end.x and is_equal_approx(ward_rects[barren].position.y, tm.cell_rect(south.cell).position.y) \
		and is_equal_approx(ward_rects[frost].position.x, rw.position.x) and is_equal_approx(ward_rects[ember].position.x, rw.position.x) \
		and is_equal_approx(ward_rects[sky].position.x, tm.cell_rect(east.cell).position.x) and is_equal_approx(ward_rects[barren].position.x, tm.cell_rect(east.cell).position.x)
	_check(corners_ok, "TOWN MAP: the four gate wards sit in the four corners of the map, in line with the districts beside them")
	# 整个城镇在小地图里居中: 192 宽里放 3 x 36 + 2 x 8 = 124, 两边各留 34; 124 高正好填满
	_check(absf(rw.position.x - 34.0) <= 0.5 and absf(tm.size.x - tm.cell_rect(east.cell).end.x - 34.0) <= 0.5 and absf(tm.cell_rect(north.cell).position.y) <= 0.5
		and absf(tm.size.y - tm.cell_rect(south.cell).end.y) <= 0.5,
		"TOWN MAP: the whole town sits centred in the map (34 px to spare on either side, the rows filling its height)  [left %.0f, right %.0f, map %s]" % [rw.position.x, tm.size.x - tm.cell_rect(east.cell).end.x, str(tm.size)])

	# --- 连线 = 走得通: 两边都有出口才连。广场和四个街区都通(左右是开放的街道 = 粗线, 上下的门洞 / 台阶 = 细线);
	#      每一个方向上"走得通"和"画了连线"说的是同一回事
	var links := tm.links()
	_check(links.size() == 8 and _has_link(links, square.cell, west.cell, true) and _has_link(links, square.cell, east.cell, true)
		and _has_link(links, square.cell, north.cell, false) and _has_link(links, square.cell, south.cell, false)
		and _has_link(links, north.cell, frost.cell, true) and _has_link(links, north.cell, sky.cell, true)
		and _has_link(links, south.cell, ember.cell, true) and _has_link(links, south.cell, barren.cell, true),
		"TOWN MAP: the nine districts are linked the way they can be walked - open streets west and east and on out to the four corner wards, doorways north and south  [%s]" % str(links))
	# 角上的门坊和西巷 / 东门挨着, 却走不过去: 西巷 / 东门没有朝上的出口, 门坊自己也没有朝下的
	var walk_ok := not town.can_walk(west.cell, DungeonLayout.Dir.UP) and not town.can_walk(east.cell, DungeonLayout.Dir.RIGHT) and not town.can_walk(north.cell, DungeonLayout.Dir.UP) \
		and not town.can_walk(frost.cell, DungeonLayout.Dir.DOWN) and not town.can_walk(frost.cell, DungeonLayout.Dir.LEFT) and not town.can_walk(barren.cell, DungeonLayout.Dir.UP)
	for p in town.places:
		for dir: int in DungeonLayout.DIRS:
			var n := town.place_at(DungeonLayout.step(p.cell, dir))
			var both := n != null and p.def.has_exit(dir) and n.def.has_exit(DungeonLayout.opposite(dir))
			walk_ok = walk_ok and town.can_walk(p.cell, dir) == both
			walk_ok = walk_ok and town.can_walk(p.cell, dir) == _has_link(links, p.cell, DungeonLayout.step(p.cell, dir), p.arena.is_open_edge(dir))
	_check(walk_ok, "TOWN MAP: can_walk needs a district on the far side AND exits on both sides, and every walkable pair is drawn as a link (no others)")

	# --- 街区里有什么: 门(和它通向的区域)、商店(和店员开的哪家店); 没有功能的 NPC(卫兵)不算
	var we := tm.entries(west)
	var ee := tm.entries(east)
	var ne := tm.entries(north)
	var se := tm.entries(south)
	_check(we.size() == 2 and we[0]["kind"] == TownMap.EntryKind.GATE and we[0]["area"].id == "sylvana"
		and we[1]["kind"] == TownMap.EntryKind.SHOP and we[1]["shop"].id == "forge" and west.keepers().size() == 1 and west.keepers()[0].label == "Blacksmith",
		"TOWN MAP: West Lane holds the gate to Sylvana and the blacksmith's forge, in that order  [%d]" % we.size())
	var others_ok := tm.entries(square).is_empty() and square.keepers().is_empty()
	others_ok = others_ok and ee.size() == 1 and ee[0]["kind"] == TownMap.EntryKind.GATE and ee[0]["area"].id == "absus"
	others_ok = others_ok and ne.size() == 1 and ne[0]["kind"] == TownMap.EntryKind.GATE and ne[0]["area"].id == "strum"
	others_ok = others_ok and se.size() == 1 and se[0]["kind"] == TownMap.EntryKind.SHOP and se[0]["shop"].display_name == "General Store"
	_check(others_ok, "TOWN MAP: the East Gate and the North Quarter each hold a gate, the South Street the general store, the Market Square nothing (its guard NPC is no keeper)")
	# 四座门坊: 各有正好一扇门(霜 -> 凛冬、天 -> 苍穹、烬 -> 焦热、荒 -> 荒芜), 没有商店(坊里的卫兵不是店员)
	var ward_gates := {frost: "nordheim", sky: "zephyr", ember: "ignis", barren: "terra"}
	var wards_ok := true
	for ward: Place in ward_gates:
		var ward_entries: Array = tm.entries(ward)
		wards_ok = wards_ok and ward_entries.size() == 1 and ward_entries[0]["kind"] == TownMap.EntryKind.GATE and ward_entries[0]["area"].id == ward_gates[ward]
		wards_ok = wards_ok and ward.keepers().is_empty() and ward.portals.size() == 1 and ward.portals[0].target_id == ward_gates[ward]
	_check(wards_ok, "TOWN MAP: each corner ward holds exactly one gate - frost, sky, ember and barren - and nothing else (its guard is no keeper)")
	# 七座大陆每座在城里正好有一扇门(配置里的七个区域各被一扇门指着)
	var gated := {}
	for p in town.places:
		for e in tm.entries(p):
			if e["kind"] == TownMap.EntryKind.GATE:
				gated[(e["area"] as GameData.AreaDef).id] = int(gated.get((e["area"] as GameData.AreaDef).id, 0)) + 1
	var gates_ok := gated.size() == WorldDB.areas().size() and gated.size() == 7
	for a in WorldDB.areas():
		gates_ok = gates_ok and int(gated.get(a.id, 0)) == 1 and _gates_to(town.def, a.id) == 1
	_check(gates_ok, "TOWN MAP: each of the seven continents has exactly one gate in town  %s" % str(gated))
	_check(TownMap.entry_text({"kind": TownMap.EntryKind.GATE, "area": WorldDB.area("sylvana")}) == "Gate   Sylvana"
		and TownMap.entry_text({"kind": TownMap.EntryKind.SHOP, "shop": ShopDB.shop("forge")}) == "Shop   Forge",
		"TOWN MAP: each entry reads as one line - 'Gate   <region>' / 'Shop   <shop>'")

	# --- 记号的位置: 门在方块的上沿(后墙脚下)、商店在下沿, 都在方块里; 横向位置和它在街区里的真实位置成比例
	#      (西巷的门在街区正中, 铁匠站在铁匠铺门口、离左边 900 / 1280 的地方)
	if we.size() == 2:
		var gate_at: Vector2 = tm.marker_at(west, we[0])
		var shop_at: Vector2 = tm.marker_at(west, we[1])
		var gate_x: float = (gate_at.x - rw.position.x) / rw.size.x
		var shop_x: float = (shop_at.x - rw.position.x) / rw.size.x
		_check(absf(gate_at.y - (rw.position.y + 7.0)) <= 0.01 and absf(shop_at.y - (rw.end.y - 7.0)) <= 0.01 and rw.has_point(gate_at) and rw.has_point(shop_at)
			and shop_at.y - gate_at.y >= 20.0,
			"TOWN MAP: the gate's marker sits on the top edge of its box, the shop's on the bottom edge  [gate y %.0f, shop y %.0f, box %s]" % [gate_at.y, shop_at.y, str(rw)])
		_check(absf(gate_x - 0.5) <= 0.01 and absf(shop_x - 900.0 / 1280.0) <= 0.01, "TOWN MAP: a marker is drawn at the same lateral spot as the thing it stands for  [gate %.2f, shop %.3f]" % [gate_x, shop_x])
	else:
		_check(false, "TOWN MAP: West Lane's entries are exactly its gate and its shop, so the markers can be checked  [%d]" % we.size())

	# --- 鼠标停在西巷的方块上: 它成了焦点, 面板下面写它的名字和里面有什么; 人物没动。停在方块之间的缝里 = 没停在街区上:
	#      焦点回到人物所在的街区。鼠标在街区之间挪的时候面板的高度不变
	var h0: float = panel.size.y
	await _mouse_move(tm.global_position + rw.get_center())
	await _step(2)
	_check(tm.hovered() == west and tm.focus() == west and town.cell == square.cell and hud.town_info_texts() == west_info,
		"TOWN MAP: hovering a district's box makes it the map's focus - its name and what it holds are written under the map - without moving the player  [%s]" % str(hud.town_info_texts()))
	# 那几行的颜色: 门的一行用门的颜色, 商店的一行金色
	var rows: Array = hud._town_info.get_children()
	_check(rows.size() == 2 and rows[0].get_theme_color("font_color") == Portal.COLOR and rows[1].get_theme_color("font_color") == UiKit.KEY,
		"TOWN MAP: the gate's line is written in the gate's colour, the shop's line in gold")
	# 重写那几行的时候旧的几行马上挪走, 不等到帧末: 同一帧里数, 容器里只有新的几行(不然这一帧的排版里新旧两套都在, 面板闪一下)
	hud._set_town_info(north)
	hud._set_town_info(west)
	_check(hud._town_info.get_child_count() == 2 and hud.town_info_texts() == west_info, "TOWN MAP: rewriting the lines leaves no stale rows in their container in that same frame")
	var h_west: float = hud.town_panel().size.y
	await _mouse_move(tm.global_position + tm.cell_rect(north.cell).get_center())
	await _step(2)
	_check(tm.hovered() == north and hud.town_info_texts() == PackedStringArray(["North Quarter", "Gate   Strum"])
		and is_equal_approx(h_west, h0) and is_equal_approx(hud.town_panel().size.y, h0),
		"TOWN MAP: hovering another district swaps the text to it, and the panel keeps its height  [%s]" % str(hud.town_info_texts()))
	await _mouse_move(tm.global_position + rs.end + Vector2(4.0, 4.0))
	await _step(2)
	_check(tm.hovered() == null and tm.focus() == square and hud.town_info_texts() == square_info,
		"TOWN MAP: the mouse off every box (in the gap between four) leaves the focus on the player's district")

	# --- 换街区: 鼠标不在小地图上, 人物到了哪个街区, 焦点 / 文字就是哪个街区的
	await _mouse_move(Vector2(-200.0, -200.0))
	town.jump_to(west.cell)
	await _step(2)
	_check(tm.hovered() == null and tm.focus() == west and hud.town_info_texts() == west_info and town.visited.size() == 2, "TOWN MAP: moving to a district makes it the focus while the mouse is off the map")
	town.jump_to(square.cell)
	await _step(2)
	_check(tm.focus() == square and hud.town_info_texts() == square_info, "TOWN MAP: ...and moving back swaps the text back")

	# --- 换语言: 标题 / 街区名 / 那几行都跟着换
	await _mouse_move(tm.global_position + rw.get_center())
	I18n.set_locale("zh_CN")
	await _step(2)
	var zh: bool = hud._town_title.text == "榆渡城" and hud.town_info_texts() == PackedStringArray(["西巷", "城门   翠郁大陆", "商店   铁匠铺"])
	I18n.set_locale("en")
	await _step(2)
	_check(zh and hud.town_info_texts() == west_info, "TOWN MAP: the panel follows a language switch - title, district name and the lines - and back")
	await _mouse_move(Vector2(-200.0, -200.0))
	await _step(2)

	# --- 进地牢: 面板藏起来, 换成状态面板; 回城: 面板回来, 接的是新的城镇(Game 每次换地点都整个换掉 PlaceMap)
	await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	await _step(2)
	_check(not hud.town_panel().visible and hud.status_panel().visible and tm.map == null and tm.focus() == null and tm.links().is_empty(),
		"TOWN MAP: in a dungeon the town map panel hides and the status panel takes the corner back")
	await game.enter_town()
	await _step(2)
	var back := game.place as PlaceMap
	_check(back.get_instance_id() != town_id and hud.town_panel().visible and not hud.status_panel().visible and tm.map == back
		and hud.town_info_texts() == PackedStringArray([back.current.def.display_name]) and back.current.def == square_def,
		"TOWN MAP: back in town the panel returns, bound to the new town  [%s]" % str(hud.town_info_texts()))

	# --- 另摆一张地图: 相邻的街区不一定走得通, 只有一边有出口的不连线, 对角的更不算
	#      a(0,0)  b(1,0)     a -> b: 只有 a 有右边的出口, 走不过去     a <-> c: 两边都有(门洞), 细线
	#      c(0,1)  d(1,1)     d -> b: 只有 d 有上的出口, 走不过去     c <-> d: 两边都有(开放的街道), 粗线
	var a := GameData.PlaceDef.new("probe_a", "A")
	a.exits = [GameData.ExitDef.new(DungeonLayout.Dir.RIGHT), GameData.ExitDef.new(DungeonLayout.Dir.DOWN)]
	var b := GameData.PlaceDef.new("probe_b", "B", Vector2i(1, 0))
	var c := GameData.PlaceDef.new("probe_c", "C", Vector2i(0, 1))
	c.exits = [GameData.ExitDef.new(DungeonLayout.Dir.UP), GameData.ExitDef.new(DungeonLayout.Dir.RIGHT, GameData.ExitDef.Style.OPEN)]
	var d := GameData.PlaceDef.new("probe_d", "D", Vector2i(1, 1))
	d.exits = [GameData.ExitDef.new(DungeonLayout.Dir.UP), GameData.ExitDef.new(DungeonLayout.Dir.LEFT, GameData.ExitDef.Style.OPEN)]
	# 配坏的东西不列: 通向世界地图里没有的区域的门、开着配置里没有的商店的 NPC(算不上店员)
	b.portals = [GameData.PortalDef.new(0, "nowhere")]
	d.props = [{"kind": "npc", "at": Vector2(640.0, 548.0), "label": "Ghost", "shop": "no_such_shop"}]
	var probe_places: Array[GameData.PlaceDef] = [a, b, c, d]
	var custom := GameData.MapDef.new("probe_town", "Probe Town")
	custom.set_places(probe_places, a.cell)
	back.build(custom, a.cell)
	await _step(2)
	var pb := back.place_at(b.cell)
	var pc := back.place_at(c.cell)
	var pd := back.place_at(d.cell)
	var cl := tm.links()
	_check(cl.size() == 2 and _has_link(cl, a.cell, c.cell, false) and _has_link(cl, c.cell, d.cell, true),
		"TOWN MAP: on a map whose districts touch without being walkable, only the pairs joined from both sides are linked  [%s]" % str(cl))
	_check(not back.can_walk(a.cell, DungeonLayout.Dir.RIGHT) and not back.can_walk(b.cell, DungeonLayout.Dir.LEFT) and not back.can_walk(b.cell, DungeonLayout.Dir.DOWN)
		and not back.can_walk(d.cell, DungeonLayout.Dir.UP) and back.can_walk(a.cell, DungeonLayout.Dir.DOWN) and back.can_walk(c.cell, DungeonLayout.Dir.UP)
		and back.can_walk(c.cell, DungeonLayout.Dir.RIGHT) and back.can_walk(d.cell, DungeonLayout.Dir.LEFT),
		"TOWN MAP: an exit with none on the other side leads nowhere - from either end of the pair")
	_check(not back.can_walk(a.cell, DungeonLayout.Dir.LEFT) and not back.can_walk(a.cell, DungeonLayout.Dir.UP) and not back.can_walk(b.cell, DungeonLayout.Dir.RIGHT),
		"TOWN MAP: an edge with no district beyond it cannot be walked through either")
	# 左边那格外还有一个街区: 只看那边的话会去读一个不存在的街区的定义。
	# (规则坏在这里时是一个脚本错误: bool 函数出了错, 调用的一方拿到的还是 false, 这条检查照常过——变异检查按日志里的 SCRIPT ERROR 算红)
	_check(not back.can_walk(Vector2i(-1, 0), DungeonLayout.Dir.RIGHT) and not back.can_walk(Vector2i(5, 5), DungeonLayout.Dir.RIGHT),
		"TOWN MAP: a cell that is no district at all leads nowhere, even with a district beyond it")
	_check(tm.map == back and tm.focus() == back.place_at(a.cell) and hud.town_info_texts() == PackedStringArray(["A"]) and hud._town_title.text == "PROBE TOWN"
		and tm.entries(pb).is_empty() and tm.entries(pd).is_empty() and pb.keepers().is_empty() and pd.keepers().is_empty(),
		"TOWN MAP: the rebuilt map shows its new districts; a gate to a region the world map does not know and an NPC whose shop is not in the config are not listed")
	# 走进 c: 镜头还在滑, 方块的高亮和文字已经是 c 的了
	var went := await _walk_into_door(main, DungeonLayout.Dir.DOWN, Vector2(640.0, 540.0))
	await _step(1)   # 小地图在 _process 里发现换了街区: 等它跑过这一帧(镜头滑完要 0.3 秒)
	_check(went and back.transitioning and tm.focus() == pc and hud.town_info_texts() == PackedStringArray(["C"]),
		"TOWN MAP: stepping into the next district switches the highlight and the text at once, before the camera finishes sliding")
	while back.transitioning:
		await get_tree().physics_frame
	await _step(2)

	# --- 比小地图还大的城镇(4 x 4): 方块跟着缩小((192 - 3 x 8) / 4 和 (124 - 3 x 8) / 4 里小的那个 = 25), 还是全在范围内
	var big_places: Array[GameData.PlaceDef] = []
	for y in 4:
		for x in 4:
			big_places.append(GameData.PlaceDef.new("big_%d_%d" % [x, y], "B", Vector2i(x, y)))
	var big := GameData.MapDef.new("big_town", "Big Town")
	big.set_places(big_places, Vector2i.ZERO)
	back.build(big, Vector2i.ZERO)
	await _step(2)
	var big_ok := is_equal_approx(tm.cell_rect(Vector2i.ZERO).size.x, 25.0) and back.places.size() == 16
	for p in back.places:
		var r: Rect2 = tm.cell_rect(p.cell)
		big_ok = big_ok and r.size.is_equal_approx(Vector2(25.0, 25.0)) and Rect2(Vector2.ZERO, tm.size).encloses(r)
	var last: Rect2 = tm.cell_rect(Vector2i(3, 3))
	_check(big_ok and last.position.x >= 30.0 and last.end.x <= 162.0 and absf(last.end.y - 124.0) <= 0.5,
		"TOWN MAP: a town bigger than the map shrinks its boxes (4 x 4 -> 25 px): 124 tall fills the height, 124 wide sits centred  [last %s, map %s]" % [str(last), str(tm.size)])
	await _drop(main)

# ---------------------------------------------------------------- 城镇的七座晶门
## 按大陆设定重排的城镇(任务 47): 九个街区摆成 3 x 3——集市广场在正中(开局在这儿), 四面是西巷 / 东门 / 北区 / 南街, 四个角上是四座门坊。
## 七座大陆每座正好一扇晶门, 开在哪个街区是设定定下的(西巷 -> 翠郁, 北区 -> 雷霆, 东门 -> 深渊, 霜门坊 -> 凛冬, 天门坊 -> 苍穹,
## 烬门坊 -> 焦热, 荒门坊 -> 荒芜); 每座门坊只有一条开放的街道; 从广场走得通每一个街区; 门跟前站得下人、没被摆设挡着;
## 走进门坊的晶门, 打开的是那座大陆的大陆地图
func _test_town_gates() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var map := _world_map(main)
	var town := game.place as PlaceMap
	var def: GameData.MapDef = town.def
	var square := town.place_at(Vector2i.ZERO)

	# --- 九个街区摆满广场周围的九个格子, 开局在广场
	var cells_ok := def.places.size() == 9 and town.places.size() == 9 and def.start_cell == Vector2i.ZERO and town.cell == Vector2i.ZERO and square.def.id == "market_square"
	for x in range(-1, 2):
		for y in range(-1, 2):
			cells_ok = cells_ok and town.place_at(Vector2i(x, y)) != null
	_check(cells_ok, "TOWN GATES: the town is nine districts filling the 3 x 3 block of cells, the Market Square at its centre where the game starts")

	# --- 七座大陆各在哪个街区开着一扇晶门(大陆设定里"榆渡城的九个街区"那张表); 别的街区没有门
	var ward_of := {"sylvana": "west_lane", "ignis": "ember_gate", "strum": "north_quarter", "nordheim": "frost_gate", "zephyr": "sky_gate", "absus": "east_gate", "terra": "barren_gate"}
	var gates_ok: bool = ward_of.size() == WorldDB.areas().size()
	for a in WorldDB.areas():
		var district := _district_of_gate(town, a.id)
		gates_ok = gates_ok and district != null and district.def.id == ward_of.get(a.id, "") and district.portals.size() == 1 and district.portals[0].target_id == a.id
	var gates := 0
	for p in town.places:
		gates += p.portals.size()
		gates_ok = gates_ok and (p.portals.size() == 1) == ward_of.values().has(p.def.id)
	_check(gates_ok and gates == 7,
		"TOWN GATES: each of the seven continents has exactly one gate, in the district the setting fixes - West Lane to Sylvana, North Quarter to Strum, East Gate to Absus, the frost / sky / ember / barren wards to Nordheim / Zephyr / Ignis / Terra - and no other district has one")

	# --- 四座门坊: 各在一个角上, 只有一条开放的街道, 两头都通, 接到北区 / 南街; 和同一列里挨着它的西巷 / 东门走不通
	#     (那条街没有朝着门坊的出口: 它后墙的正中是它自己的晶门, 门洞也开在那里, 摆不下两个)
	var wards := {"frost_gate": Vector2i(-1, -1), "sky_gate": Vector2i(1, -1), "ember_gate": Vector2i(-1, 1), "barren_gate": Vector2i(1, 1)}
	var wards_ok := true
	var apart := true
	for id: String in wards:
		var ward := town.place_at(wards[id])
		wards_ok = wards_ok and ward.def.id == id and ward.def.exits.size() == 1 and ward.def.exits[0].is_open()
		var way: int = ward.def.exits[0].dir
		var beside: Place = town.place_at(DungeonLayout.step(ward.cell, way))
		wards_ok = wards_ok and beside != null and beside.cell == Vector2i(0, wards[id].y) and town.can_walk(ward.cell, way) and town.can_walk(beside.cell, DungeonLayout.opposite(way))
		var toward: int = DungeonLayout.Dir.DOWN if wards[id].y < 0 else DungeonLayout.Dir.UP
		var away: int = DungeonLayout.opposite(toward)
		apart = apart and town.place_at(Vector2i(wards[id].x, 0)) != null and not town.can_walk(wards[id], toward) and not town.can_walk(Vector2i(wards[id].x, 0), away)
	_check(wards_ok, "TOWN GATES: each corner ward has a single open street, joined from both sides to the North Quarter or the South Street beside it")
	_check(apart, "TOWN GATES: a ward and the lane in the same column touch without being walkable - the lane's back wall holds its own gate")

	# --- 从广场沿着走得通的路走得到每一个街区(TownDB 读配置时也查); 每个街区里人站得下、每扇门跟前没被摆设挡着、门立在街区的后墙正中
	var reach := {square.cell: true}
	var queue: Array[Vector2i] = [square.cell]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for dir: int in DungeonLayout.DIRS:
			if town.can_walk(c, dir):
				var n := DungeonLayout.step(c, dir)
				if not reach.has(n):
					reach[n] = true
					queue.append(n)
	var reach_ok := reach.size() == 9 and TownDB.errors.is_empty()
	for p in town.places:
		reach_ok = reach_ok and _place_is_valid(p, player.footprint)
		for portal in p.portals:
			reach_ok = reach_ok and p.arena.ground_rect().encloses(portal.trigger_rect()) and is_equal_approx(portal.global_position.x, p.center.x)
	_check(reach_ok, "TOWN GATES: every district can be reached from the square along walkable ways; every gate stands at its district's back-wall centre with room to stand before it  [%d reached]" % reach.size())

	# --- 街区按配置里的顺序一个压一个地画: 一个街区排在它正上方那个街区的后面时, 它画在上面——立在这个街区里带画面的摆设顶不能伸出屏幕上沿,
	#     不然会从上面那个街区的画面底边探出来(任务 57 的第一版里荒门坊的大枯树探进了东门)。排在前面的不用管: 上面那个街区连地面一起盖住了它
	#     (集市广场的老榆树探进北区 230 px、西巷的民房探进霜门坊 87 px, 都看不见)。顶 = 落脚点 - 图上有内容的那一段的高 x scale(落盘时透明的边不算)
	var order := {}
	for i in town.places.size():
		order[town.places[i].cell] = i
	var poke_ok := true
	var poke_bad := PackedStringArray()
	for p: Place in town.places:
		var above: Vector2i = p.cell + Vector2i(0, -1)
		if not order.has(above) or int(order[p.cell]) < int(order[above]):
			continue   # 上面没有街区, 或者这个街区排在上面那个的前面(被它的地面盖住了)
		for raw: Dictionary in p.def.props:
			var v: Dictionary = raw.get("visual", {})
			if v.is_empty():
				continue
			var sc: Variant = v.get("scale", 1.0)
			var top: float = float(raw["at"].y) - _ink_height(v) * (sc.y if sc is Vector2 else float(sc))
			poke_ok = poke_ok and _ink_height(v) > 0.0 and top >= 0.0
			if top < 0.0:
				poke_bad.append("%s %s reaches %.0f px past the top" % [p.def.id, str(v.get("path", "")), -top])
	_check(poke_ok, "TOWN GATES: nothing standing in a street that is drawn after the street above it pokes up past the top edge - it would show through that street's floor (three streets are: the South Street, the Ember Gate and the Barren Gate)%s"
		% ("" if poke_ok else "  wrong: " + " | ".join(poke_bad)))

	# --- 门牌躲开左上角的说明面板(HUD 每帧把它占的那一块写在 UiKit.help_rect): 门牌立在门洞的正上方, 压到了面板就整块往右挪到面板的外面,
	#     还在屏幕里。人物 288 高以后门洞跟着高了, 门牌探到屏幕顶上的那一块: 连最浅的西巷(门牌顶在 y = 94)也探进面板(右沿 x = 594,
	#     底沿 y = 236)了——四扇门牌都得挪, 哪几扇要挪按"没挪的门牌压没压到面板"现算, 不按街区写死
	var sign_ok := true
	for id in ["sylvana", "strum", "absus", "nordheim"]:
		var lane := _district_of_gate(town, id)
		town.jump_to(lane.cell)
		await _step(3)
		var portal: Portal = lane.portals[0]
		var local: Rect2 = portal.sign_rect()
		var on_screen: Rect2 = portal.get_global_transform_with_canvas() * local
		# 门洞正上方的那一块(没挪的时候门牌待的地方, 屏幕坐标): 压到了面板就该挪
		var plain: Rect2 = portal.get_global_transform_with_canvas() * Rect2(Vector2(-Portal.SIGN_SIZE.x * 0.5, Portal.SORT_LIFT - Portal.HEIGHT - Portal.SIGN_SIZE.y - 6.0), Portal.SIGN_SIZE)
		var must_slide := UiKit.help_rect.has_area() and plain.intersects(UiKit.help_rect)
		sign_ok = sign_ok and UiKit.help_rect.has_area() and is_equal_approx(local.position.x, -Portal.SIGN_SIZE.x * 0.5) == (not must_slide)
		sign_ok = sign_ok and not on_screen.intersects(UiKit.help_rect) and on_screen.end.x <= get_viewport().get_visible_rect().size.x
	_check(sign_ok, "TOWN GATES: a crystal gate's sign never sits under the top-left help panel - a sign that reaches under it slides to the panel's right and stays on screen")
	var hud: Node = main.get_node("HUD")
	hud.set_panels_hidden(true)
	await _step(1)
	var strum_gate: Portal = _district_of_gate(town, "strum").portals[0]
	var hidden_ok: bool = not UiKit.help_rect.has_area() and is_equal_approx(strum_gate.sign_rect().position.x, -Portal.SIGN_SIZE.x * 0.5)
	hud.set_panels_hidden(false)
	await _step(1)
	_check(hidden_ok and UiKit.help_rect.has_area(), "TOWN GATES: with the help panel hidden nothing is dodged - the sign goes back over its gate; back when the panel is shown again")

	# --- 晶门的颜色: 门洞里的光 / 门牌的边用通向的那个大陆的颜色(世界地图上陆地用的那个)提亮一点, 七扇门各是各的;
	#     配置里没有的区域(测试 / 截图自己拼的门)用默认的那一个
	var tinted := true
	var tints: Array[Color] = []
	for p in town.places:
		for portal in p.portals:
			var area := WorldDB.area(portal.target_id)
			tinted = tinted and area != null and portal.light_color().is_equal_approx(area.color.lightened(Portal.LIGHTEN))
			tinted = tinted and portal.light_color() != area.color
			tints.append(portal.light_color())
	var stray := Portal.new()
	tinted = tinted and stray.light_color() == Portal.COLOR
	stray.target_id = "no_such_continent"
	tinted = tinted and stray.light_color() == Portal.COLOR
	stray.free()
	for i in tints.size():
		for j in range(i + 1, tints.size()):
			tinted = tinted and not tints[i].is_equal_approx(tints[j])
	_check(tinted and tints.size() == 7, "TOWN GATES: every crystal gate takes the colour of the continent it leads to, lightened - seven gates, seven different colours; a gate to no known continent keeps the default")

	# --- 走一遍: 广场 -> 北区 -> (朝西的开放街道) 霜门坊 -> 它的晶门, 打开的是凛冬大陆的大陆地图
	town.jump_to(town.place_at(Vector2i(0, -1)).cell)
	await _step(2)
	var frost := town.place_at(Vector2i(-1, -1))
	var went := await _walk_into_door(main, DungeonLayout.Dir.LEFT, Vector2(60.0, 464.0))
	_check(went and town.cell == frost.cell, "TOWN GATES: the North Quarter's open west end leads into the Frost Gate ward")
	while town.transitioning:
		await get_tree().physics_frame
	await _step(2)
	var entered := await _walk_into_portal(main, frost.portals[0])
	_check(entered and map.is_open() and map.zoomed_area() == WorldDB.area("nordheim") and map.selected_area() == WorldDB.area("nordheim")
		and map.selected_dungeon() == WorldDB.dungeon("frostwhisper_wood"),
		"TOWN GATES: walking into the ward's crystal gate opens the map zoomed into that continent")
	await _press("ui_cancel")
	await _step(1)
	await _drop(main)

# ---------------------------------------------------------------- 地牢的等级
## 地牢定义里的推荐等级会加强房间里的怪物; 1 级的地牢和原来一样。
func _test_monster_level() -> void:
	var main := await _spawn()
	var game := _game(main)
	await game.enter_dungeon(_make_dungeon("t1", "Lv1", 1, 9, Vector2i(4, 4)), DungeonLayout.from_cells(CROSS, START, BOSS))
	var weak := await _monsters_of_a_room(main)
	var weak_ok := not weak.is_empty()
	for m in weak:
		weak_ok = weak_ok and (m.max_hp == 30 or m.max_hp == 100 or m.max_hp == 320) and (m.attack.damage == 6 or m.attack.damage == 18 or m.attack.damage == 24)
	_check(weak_ok, "LEVEL: a Lv.1 dungeon keeps the monsters' base stats")
	await game.enter_dungeon(_make_dungeon("t5", "Lv5", 5, 9, Vector2i(4, 4)), DungeonLayout.from_cells(CROSS, START, BOSS))
	var strong := await _monsters_of_a_room(main)
	var strong_ok := not strong.is_empty()
	var sample := ""
	for m in strong:
		strong_ok = strong_ok and m.max_hp >= 60 and m.attack.damage >= 10
		sample += "%s hp %d dmg %d; " % [m.display_name, m.max_hp, m.attack.damage]
	_check(strong_ok, "LEVEL: a Lv.5 dungeon doubles the monsters' HP and raises their damage  [%s]" % sample)
	# 怪物表里的原数据没有被改: 现在重新生成一只, 还是表里的数值
	var fresh := MonsterDB.spawn("slime")
	var base_ok: bool = fresh.max_hp == 30 and fresh.attack.damage == 6 and MonsterDB.monster("slime").hp == 30
	fresh.free()
	_check(base_ok, "LEVEL: the monster table's own data is untouched")
	await _drop(main)

## 找当前地牢里第一个有怪物的房间(跳过去), 返回房间里的怪物
func _monsters_of_a_room(main: Node2D) -> Array[Monster]:
	var d := _dungeon(main)
	for c in d.layout.cells:
		if c == d.layout.start_cell:
			continue
		d.jump_to(c)
		await _step(2)
		if d.room.live_monster_count() > 0:
			return d.room.monsters
	var none: Array[Monster] = []
	return none

# ---------------------------------------------------------------- 死着换地点
## 死在地牢里的时候换地点(再来一次 / 回城): 过来时立刻满血复活;
## 1.6 秒之后原本的"在进入房间的位置复活"不会再触发一次(不会把玩家拽回去)。
func _test_dead_return() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	# 死了 -> 再来一次: 在新地牢的起点房里复活
	await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	player.die()
	await _step(5)
	_check(player.is_dead(), "DEAD RETURN: the player dies in the dungeon")
	await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	_check(not player.is_dead() and player.hp == player.max_hp and player.global_position.distance_to(_at(main, Vector2(640, 464))) <= 0.01,
		"DEAD RETURN: starting a new run revives the player in its start room")
	player.global_position = _at(main, Vector2(400, 416))
	await _step(110)
	_check(not player.is_dead() and player.global_position.distance_to(_at(main, Vector2(400, 416))) <= 0.01,
		"DEAD RETURN: the delayed respawn does not fire a second time (the player is not pulled back)")
	# 死了 -> 回城
	player.die()
	await _step(5)
	await game.enter_town()
	var town := game.place as PlaceMap
	_check(town != null and not player.is_dead() and player.hp == player.max_hp and player.get_parent() == town.current.world, "DEAD RETURN: arriving in town revives the player")
	await _step(110)
	_check(not player.is_dead() and game.place == town, "DEAD RETURN: nothing else happens afterwards")
	await _drop(main)

# ---------------------------------------------------------------- 世界地图配置
## data/world.json 能读出来, 而且每一项都写得对; 城镇里每个区域正好一扇门; 写错的地方 WorldDB 会报出来
func _test_world_config() -> void:
	WorldDB.ensure_loaded()
	_check(WorldDB.errors.is_empty(), "WORLD CONFIG: world.json loads without errors  %s" % str(WorldDB.errors))
	# 难度: 至少两档, 从 0 往上编号, id 不重复; 越往后越难(等级 / 生命 / 攻击都不比前一档低); 第一档什么都不加
	var diffs := WorldDB.difficulties()
	var count_ok := diffs.size() >= 2 and WorldDB.difficulty_count() == diffs.size()
	var fields_ok := true
	var ids := {}
	for i in diffs.size():
		var d: GameData.DifficultyDef = diffs[i]
		count_ok = count_ok and d == WorldDB.difficulty(i) and d.index == i and not ids.has(d.id)
		ids[d.id] = true
		fields_ok = fields_ok and d.id != "" and d.display_name != "" and d.level_bonus >= 0 and d.hp > 0.0 and d.damage > 0.0 and d.exp > 0.0 and d.drops > 0.0
		if i > 0:
			var prev: GameData.DifficultyDef = diffs[i - 1]
			fields_ok = fields_ok and d.level_bonus >= prev.level_bonus and d.hp >= prev.hp and d.damage >= prev.damage
	_check(count_ok, "WORLD CONFIG: at least two difficulties, numbered from 0 up, with unique ids (%d)" % diffs.size())
	_check(fields_ok, "WORLD CONFIG: every difficulty has a name, and each is at least as hard as the one before it")
	_check(WorldDB.difficulty(-1) == null and WorldDB.difficulty(diffs.size()) == null, "WORLD CONFIG: there is no difficulty outside the list")
	_check(WorldDB.dungeon("forest_trail").elite_rooms == 1 and WorldDB.dungeon("forest_trail").event_rooms == 1 and WorldDB.dungeon("forest_trail").elites.size() == 1
		and WorldDB.dungeon("ancient_ruins").grid_size == Vector2i(14, 10),
		"WORLD CONFIG: elite / event room counts and elite spawns are read from the config, and so is a dungeon's grid")
	var lowest: GameData.DifficultyDef = diffs[0]
	_check(lowest.level_bonus == 0 and lowest.hp == 1.0 and lowest.damage == 1.0 and lowest.exp == 1.0 and lowest.drops == 1.0,
		"WORLD CONFIG: the lowest difficulty leaves the monsters, the exp and the drops as they are")

	# 区域: 画在地图里, 景物是认识的, 至少有一个地牢; 等级范围 = 它的地牢里最低 ~ 最高的等级; 城镇里正好一扇门通向它。
	# 地牢的 id 在所有区域里不能重, 按 id 找得到它和它所属的区域
	var areas := WorldDB.areas()
	var town := TownDB.start_town()
	var same := true
	var regions_ok := areas.size() >= 2
	var dungeon_count := 0
	ids = {}
	for a in areas:
		same = same and WorldDB.area(a.id) == a and a.display_name != ""
		regions_ok = regions_ok and a.at.x >= 0.0 and a.at.x <= 1.0 and a.at.y >= 0.0 and a.at.y <= 1.0 and WorldDB.TERRAINS.has(a.terrain)
		regions_ok = regions_ok and not a.dungeons.is_empty() and _gates_to(town, a.id) == 1
		var lo := -1
		var hi := -1
		for d in a.dungeons:
			dungeon_count += 1
			same = same and WorldDB.dungeon(d.id) == d and WorldDB.area_of(d.id) == a and not ids.has(d.id)
			same = same and d.display_name != "" and d.level >= 1 and d.room_count >= 1 and d.grid_size.x >= 1 and d.grid_size.y >= 1
			same = same and d.elite_rooms >= 0 and d.event_rooms >= 0 and d.elite_rooms + d.event_rooms <= d.room_count - 2
			for sp in d.elites:
				same = same and MonsterDB.has(sp.id)
			ids[d.id] = true
			lo = d.level if lo < 0 else mini(lo, d.level)
			hi = d.level if hi < 0 else maxi(hi, d.level)
		regions_ok = regions_ok and a.levels == Vector2i(lo, hi)
	_check(same and dungeon_count >= 6, "WORLD CONFIG: every area and dungeon is found by its id, dungeon ids are unique across areas, each with a name / level / room count (%d dungeons)" % dungeon_count)
	_check(regions_ok, "WORLD CONFIG: every area sits on the map with a known terrain and at least one dungeon; its level range covers its dungeons; the town has exactly one gate to it")
	var gates_ok := true
	for p in town.places:
		for portal in p.portals:
			gates_ok = gates_ok and WorldDB.area(portal.target_id) != null
	_check(gates_ok, "WORLD CONFIG: every gate in town leads to an area of the config")
	var d0: GameData.DungeonDef = areas[0].dungeons[0]
	_check(d0.monster_level(null) == d0.level and d0.monster_level(diffs[1]) == d0.level + diffs[1].level_bonus,
		"WORLD CONFIG: a dungeon's monster level is its level plus the difficulty's bonus")
	var room_word := "room" if d0.room_count == 1 else "rooms"   # 名词跟着数量变(I18n.n)
	_check(d0.describe() == "Lv.%d  ·  %d %s" % [d0.level, d0.room_count, room_word] and d0.describe(diffs[1]) == "Lv.%d  ·  %d %s  ·  %s" % [d0.level, d0.room_count, room_word, diffs[1].display_name.to_upper()],
		"WORLD CONFIG: a dungeon describes itself, with the difficulty's name when there is one")
	var dungeon_word := "dungeon" if areas[0].dungeons.size() == 1 else "dungeons"
	_check(areas[0].describe() == "Lv.%d ~ %d  ·  %d %s" % [areas[0].levels.x, areas[0].levels.y, areas[0].dungeons.size(), dungeon_word], "WORLD CONFIG: an area describes its level range and dungeon count")

	# --- 大陆地图(任务 47): 七座大陆, 每座八个地牢, 各用自己的景物(terrain 不重); 大陆地图的底图(区域的 map)和地牢的图片(地牢的 picture)
	#     不写或者是一张图; 图片的位置(地牢的 map_at)在地图里, 同一个大陆上的图片互不压着、都在地图里、不压左上角「世界地图」的按钮
	#     (大陆地图 728 x 420, 一张图片 120 x 98, 都是 WorldMapUI / MapView 里的)
	_check(WorldDB.TERRAINS == ["woods", "tower", "marsh", "volcano", "snow", "sky", "abyss", "waste"], "WORLD CONFIG: the eight terrains a continent may be drawn with")
	var map_ok := areas.size() == 7
	var terrains := {}
	for a in areas:
		terrains[a.terrain] = true
		map_ok = map_ok and a.dungeons.size() == 8 and (a.map_bg.is_empty() or str(a.map_bg.kind) == "image")
		var taken: Array[Rect2] = []
		for d in a.dungeons:
			map_ok = map_ok and d.map_at.x >= 0.0 and d.map_at.x <= 1.0 and d.map_at.y >= 0.0 and d.map_at.y <= 1.0 and (d.picture.is_empty() or str(d.picture.kind) == "image")
			var r := Rect2(Vector2(d.map_at.x * WorldMapUI.MAP_SIZE.x, d.map_at.y * WorldMapUI.MAP_SIZE.y) - MapView.CARD * 0.5, MapView.CARD)
			map_ok = map_ok and Rect2(Vector2.ZERO, WorldMapUI.MAP_SIZE).encloses(r) and (r.position.y >= 44.0 or r.position.x >= 110.0)
			for other in taken:
				map_ok = map_ok and not other.intersects(r)
			taken.append(r)
	_check(map_ok and terrains.size() == areas.size(),
		"WORLD CONFIG: seven continents of eight dungeons, each drawn with a terrain of its own; a continent's map picture and a dungeon's picture are single pictures or absent; the pictures sit inside the continent map without overlapping each other or the back button")
	# 不写 map_at 的地牢按它在大陆里排第几个走一条之字形的路(4 列: 第一行从左到右, 第二行从右到左...), 都在地图里、互不相同; 这样摆的 8 张也不互相压着
	var slots: Array[Vector2] = []
	var slot_ok := true
	for i in WorldDB.MAP_COLS * 2:
		var slot := WorldDB.map_slot(i)
		slot_ok = slot_ok and slot.x >= 0.0 and slot.x <= 1.0 and slot.y >= 0.0 and slot.y <= 1.0 and not slots.has(slot)
		slots.append(slot)
	for i in WorldDB.MAP_COLS * 2:
		var r := Rect2(Vector2(slots[i].x * WorldMapUI.MAP_SIZE.x, slots[i].y * WorldMapUI.MAP_SIZE.y) - MapView.CARD * 0.5, MapView.CARD)
		slot_ok = slot_ok and Rect2(Vector2.ZERO, WorldMapUI.MAP_SIZE).encloses(r)
		for j in i:
			var other := Rect2(Vector2(slots[j].x * WorldMapUI.MAP_SIZE.x, slots[j].y * WorldMapUI.MAP_SIZE.y) - MapView.CARD * 0.5, MapView.CARD)
			slot_ok = slot_ok and not other.intersects(r)
	_check(slot_ok and WorldDB.map_slot(0) == Vector2(0.125, 0.3) and WorldDB.map_slot(1) == Vector2(0.375, 0.3) and WorldDB.map_slot(3) == Vector2(0.875, 0.3)
		and WorldDB.map_slot(4) == Vector2(0.875, 0.7) and WorldDB.map_slot(5) == Vector2(0.625, 0.7) and WorldDB.map_slot(7) == Vector2(0.125, 0.7) and WorldDB.map_slot(8) == WorldDB.map_slot(0),
		"WORLD CONFIG: a dungeon without a map position goes down a zig-zag path over the continent map - four columns, the second row running back the other way - the eight slots inside the map and clear of each other")
	# 真的配置里配了图的读得出来: 翠郁大陆配了大陆地图的底图(任务 52 生成的, 1456 x 960)和八个地牢的图片(240 x 136);
	# 别的六个大陆还没配(大陆地图的底图 / 地牢的图片是程序画的)是空的
	var pictures_ok := true
	for a in areas:
		pictures_ok = pictures_ok and (a.map_bg.is_empty() or Art.texture(str(a.map_bg.path)) != null)
		for d in a.dungeons:
			pictures_ok = pictures_ok and (d.picture.is_empty() or Art.texture(str(d.picture.path)) != null)
	var sylvana: GameData.AreaDef = areas[0]
	var map_tex: Texture2D = Art.texture(str(sylvana.map_bg.path)) if not sylvana.map_bg.is_empty() else null
	var drawn_ok := str(sylvana.map_bg.get("path", "")) == "res://assets/world/sylvana/map.png" and map_tex != null and map_tex.get_size() == Vector2(1456, 960)
	for d in sylvana.dungeons:
		var tex: Texture2D = Art.texture(str(d.picture.path)) if not d.picture.is_empty() else null
		drawn_ok = drawn_ok and str(d.picture.get("path", "")) == "res://assets/world/sylvana/%s.png" % d.id and tex != null and tex.get_size() == Vector2(240, 136)
	for i in range(1, areas.size()):
		drawn_ok = drawn_ok and areas[i].map_bg.is_empty()
		for d in areas[i].dungeons:
			drawn_ok = drawn_ok and d.picture.is_empty()
	_check(pictures_ok and drawn_ok,
		"WORLD CONFIG: the continent maps' pictures and the dungeons' pictures of the config can be loaded - Sylvana's map is 1456 x 960 and each of its eight dungeons' pictures 240 x 136 (generated in task 52, kept at the size they were made at); the other continents have none yet and fall back to being drawn procedurally")

	# 不从配置里读、代码里自己拼的地牢 / 大陆(测试 / 固定关卡): 没有图片, 地牢摆在大陆地图的正中
	var own: GameData.DungeonDef = _make_dungeon("probe_map", "Probe", 1)
	var own_area := GameData.AreaDef.new("probe_area", "Probe")
	_check(own.map_at == Vector2(0.5, 0.5) and own.picture.is_empty() and own_area.map_bg.is_empty(),
		"WORLD CONFIG: a dungeon or a continent made in code rather than read from the config has no picture, and the dungeon sits at the centre of the map")

	# 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	WorldDB._reset()
	WorldDB._parse({
		"difficulties": [
			{"id": "normal", "name": "Normal", "color": "#ffffff", "level": 0, "hp": 1.0, "damage": 1.0, "exp": 1.0, "drops": 1.0},
			{"id": "normal", "name": "Twice", "color": "blue", "level": -1, "hp": 0.0, "damage": -2.0, "exp": "x", "drops": true, "extra": 1},
			{"name": "No Id", "color": "#ffffff"},
			"junk",
		],
			"regions": [
				{"id": "woods", "name": "Woods", "at": [0.2, 1.4], "color": "#00ff00", "terrain": "desert", "dungeons": [
					{"id": "trail", "name": "Trail", "level": 1, "rooms": 6, "grid": [4, 3], "monsters": [{"id": "slime"}], "boss": "ogre_boss"},
					{"id": "trail", "name": "Twice", "level": 2, "rooms": 9},
					{"id": "bad_level", "name": "Bad", "level": 0, "rooms": 2.5, "grid": [0, 5], "map_at": "left", "monsters": [{"id": "slime"}], "boss": "ogre_boss",
						"elite_rooms": 2.5, "event_rooms": 8, "elites": "nope"},
				{"name": "No Id"},
				"junk",
			]},
			{"id": "woods", "name": "Twice", "dungeons": [{"id": "crypt", "name": "Crypt", "level": 3}]},
			{"id": "empty", "name": "Empty"},
			42,
		],
	})
	WorldDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := WorldDB.errors
	_check(WorldDB.difficulty_count() == 3 and WorldDB.difficulty(2).id == "difficulty_2" and WorldDB.difficulty(1).level_bonus == 0 and WorldDB.difficulty(1).hp == 1.0,
		"VALIDATION: a broken difficulty still counts, with usable values put in")
	var woods := WorldDB.area("woods")
	var fixed := WorldDB.dungeon("bad_level")
	_check(WorldDB.areas().size() == 2 and woods.at == Vector2(0.2, 1.0) and woods.terrain == "woods" and woods.dungeons.size() == 2
		and WorldDB.area("empty").dungeons.is_empty(),
		"VALIDATION: an area off the map is pulled back onto it, an unknown terrain falls back, an area without dungeons stays empty")
	_check(fixed != null and fixed.level == 1 and fixed.room_count == 9 and fixed.grid_size == WorldDB.DEFAULT_GRID and fixed.map_at == WorldDB.map_slot(1) and WorldDB.dungeon("trail").map_at == WorldDB.map_slot(0)
		and fixed.elite_rooms == 0 and fixed.event_rooms == 7 and fixed.elites.is_empty(),
		"VALIDATION: a dungeon with broken fields is kept, with usable values put in (a broken elite room count is 0, too many event rooms are cut to rooms - 2)")
	_check(WorldDB.dungeon("trail") != null and WorldDB.dungeon("crypt") == null and WorldDB.area_of("trail") == woods and WorldDB.area_of("bad_level") == woods,
		"VALIDATION: a dungeon without an id or with a duplicate one is left out; the others are found by id, together with the area they belong to")
	_check(bad.size() == 25 and str(bad).contains("id 重复") and str(bad).contains("terrain") and str(bad).contains("elite_rooms") and str(bad).contains("不能超过") and str(bad).contains("elites 不是一个数组"),
		"VALIDATION: all %d problems in the broken config are reported (expected 25)  %s" % [bad.size(), str(bad)])
	# --- 任务 47 加的三样: 大陆地图的底图(区域的 map)、地牢的图片在大陆地图上的位置(地牢的 map_at)、地牢的图片(地牢的 picture)。
	#     底图和图片都只能是一张图(要画进界面的 _draw 里); 位置写出地图外的夹回地图里并报一条, 写坏的当没写; 位置写坏了走那条之字形的路
	WorldDB._reset()
	WorldDB._parse({
		"difficulties": [{"id": "normal", "name": "Normal"}],
		"regions": [
			{"id": "isle", "name": "Isle", "map": "res://assets/ui/world_map_test.png", "dungeons": [
				{"id": "d0", "name": "D0", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "picture": "res://assets/backgrounds/town_test.png"},
				{"id": "d1", "name": "D1", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "map_at": [1.4, -0.2]},
				{"id": "d2", "name": "D2", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "map_at": "left", "picture": 7},
				{"id": "d3", "name": "D3", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "picture": {"sheet": "res://assets/fx/spark.png", "frame": [48, 48], "fps": 20}},
			]},
			{"id": "fog", "name": "Fog", "map": {"sheet": "res://assets/fx/spark.png", "frame": [48, 48], "fps": 20}, "dungeons": [
				{"id": "f0", "name": "F0", "monsters": [{"id": "slime"}], "boss": "ogre_boss"},
			]},
			{"id": "lost", "name": "Lost", "map": "res://assets/nowhere.png", "dungeons": [
				{"id": "l0", "name": "L0", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "picture": "res://assets/nowhere.png"},
			]},
		],
	})
	WorldDB._loaded = true
	var extra := WorldDB.errors
	# 读 kind / path 用 get: 这两段要是没读进来就是个空字典, 直接点属性是脚本错误(整套测试从这一行起就断了)
	var isle_map: Dictionary = WorldDB.area("isle").map_bg
	var d0_picture: Dictionary = WorldDB.dungeon("d0").picture
	_check(str(isle_map.get("kind", "")) == "image" and str(isle_map.get("path", "")) == "res://assets/ui/world_map_test.png"
		and str(d0_picture.get("kind", "")) == "image" and str(d0_picture.get("path", "")) == "res://assets/backgrounds/town_test.png",
		"VALIDATION: a continent's map picture and a dungeon's picture are read in as single pictures")
	_check(WorldDB.dungeon("d1").map_at == Vector2(1.0, 0.0) and WorldDB.dungeon("d2").map_at == WorldDB.map_slot(2) and WorldDB.dungeon("f0").map_at == WorldDB.map_slot(0)
		and WorldDB.dungeon("d2").picture.is_empty() and WorldDB.dungeon("d3").picture.is_empty(),
		"VALIDATION: a picture position outside the map is clamped onto it, a broken one falls back to its zig-zag slot (as does one left out); a picture that is not a single picture is dropped")
	_check(WorldDB.area("fog").map_bg.is_empty() and WorldDB.area("lost").map_bg.is_empty() and WorldDB.dungeon("l0").picture.is_empty(),
		"VALIDATION: a continent map that is not a single picture or whose file is missing is dropped (that continent's map is drawn procedurally)")
	var said := str(extra)   # str() 会把消息里的引号写成 \'
	_check(extra.size() == 7 and said.contains("的 map_at 要在 0 ~ 1 之间: [1.4, -0.2]") and said.contains("的 map_at 要是 [x, y] 两个数") and said.contains("的 picture 要是一段路径")
		and said.contains("的 picture: 背景只能是一张图") and said.contains("的 map: 背景只能是一张图") and said.contains("的 map: 画面的路径不存在")
		and said.contains("的 picture: 画面的路径不存在"),
		"VALIDATION: everything wrong with the three new keys is reported (expected 7)  %s" % str(extra))

	# 一档难度都没有: 补一档什么都不加的, 游戏还能跑(记一条错误)
	WorldDB._reset()
	WorldDB._parse({"difficulties": [], "regions": []})
	WorldDB._loaded = true
	_check(WorldDB.difficulty_count() == 1 and WorldDB.difficulty(0).id == WorldDB.FALLBACK_DIFFICULTY and WorldDB.errors.size() == 1,
		"VALIDATION: with no difficulty at all a plain one is put in")
	# 重新读真正的配置
	WorldDB._reset()
	WorldDB.ensure_loaded()
	_check(WorldDB.errors.is_empty() and WorldDB.areas().size() == areas.size() and WorldDB.difficulty_count() == diffs.size(), "VALIDATION: the real config loads again after the broken one")

# ---------------------------------------------------------------- 区域 / 地牢解锁的配置
## 一份解锁条件里的等级(没有条件 = 0)。测试里取它之前不用再判空
func _unlock_level(u: GameData.UnlockDef) -> int:
	return u.level if u != null else 0

## 配置里一个区域 / 地牢的 unlock 和读出来的 UnlockDef 是不是一回事(没写 / 写了空的都是 null; cleared 里重复的只留一个)
func _unlock_matches(raw: Dictionary, u: GameData.UnlockDef) -> bool:
	var block = raw.get("unlock", null)
	if not (block is Dictionary) or (block as Dictionary).is_empty():
		return u == null
	if u == null or u.level != int(block.get("level", 0)):
		return false
	var ids: Array[String] = []
	for id in block.get("cleared", []):
		if not ids.has(str(id)):
			ids.append(str(id))
	return u.cleared == ids

## 区域 / 地牢的解锁条件(world.json 里的 unlock: 到了等级、通关了前面的地牢才开)读出来的值和文件里写的一致;
## 写坏了每一处都报出来; 要通关的地牢互相等着的报出来; 读完坏的再读真的没问题
func _test_unlock_config() -> void:
	WorldDB.ensure_loaded()
	var area_count := WorldDB.areas().size()
	# --- 真正的配置: 没有错误; 每个区域 / 地牢的 unlock 和文件里写的一致(不写死内容: 文件改了这个测试照样成立)。
	#     测试数据把几种写法都用上了: 区域按等级锁的, 地牢只按等级 / 只按通关 / 两样都要求的
	var raw: Dictionary = JSON.parse_string(FileAccess.open(WorldDB.PATH, FileAccess.READ).get_as_text())
	var same := true
	var region_level := 0
	var level_only := 0
	var clear_only := 0
	var both := 0
	for r in raw["regions"]:
		var a: GameData.AreaDef = WorldDB.area(str(r["id"]))
		same = same and a != null and _unlock_matches(r, a.unlock)
		if a != null and a.unlock != null and a.unlock.level > 0:
			region_level += 1
		for rd in r["dungeons"]:
			var d: GameData.DungeonDef = WorldDB.dungeon(str(rd["id"]))
			same = same and d != null and _unlock_matches(rd, d.unlock)
			if d == null or d.unlock == null:
				continue
			var has_level := d.unlock.level > 0
			var has_clear := not d.unlock.cleared.is_empty()
			level_only += 1 if has_level and not has_clear else 0
			clear_only += 1 if has_clear and not has_level else 0
			both += 1 if has_level and has_clear else 0
	_check(WorldDB.errors.is_empty() and same, "UNLOCK CONFIG: world.json loads without errors and every region's / dungeon's unlock matches the file  %s" % str(WorldDB.errors))
	_check(region_level > 0 and level_only > 0 and clear_only > 0 and both > 0,
		"UNLOCK CONFIG: the test data locks a region by level, and has dungeons locked by level only, by clearing only and by both (%d / %d / %d / %d)"
		% [region_level, level_only, clear_only, both])

	# --- 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	WorldDB._reset()
	WorldDB._parse({
		"difficulties": [{"id": "normal", "name": "Normal"}],
		"regions": [
			{"id": "a", "name": "A", "unlock": "nope", "dungeons": [
				# a0 要通关排在它后面的 a1: 顺序无所谓, 不是成圈
				{"id": "a0", "name": "A0", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {"cleared": ["a1"]}},
				{"id": "a1", "name": "A1", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {"level": 3, "extra": 1}},
				{"id": "a2", "name": "A2", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {"level": 2.5, "cleared": "a1"}},
				{"id": "a3", "name": "A3", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {"level": 0, "cleared": ["a1", "nope", 7, "a1"]}},
				{"id": "a4", "name": "A4", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {}},
				{"id": "a5", "name": "A5", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {"level": true}},
			]},
			# 区域要通关它自己里面的地牢: 那个地牢永远开不了; 条件里还混了一个不认识的地牢
			{"id": "b", "name": "B", "unlock": {"cleared": ["b1", "ghost"]}, "dungeons": [
				{"id": "b1", "name": "B1", "monsters": [{"id": "slime"}], "boss": "ogre_boss"},
			]},
			# c1 / c2 互相等着, 两个都开不了; c3 指着前面一个区域里的地牢, 没问题
			{"id": "c", "name": "C", "dungeons": [
				{"id": "c1", "name": "C1", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {"cleared": ["c2"]}},
				{"id": "c2", "name": "C2", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {"cleared": ["c1"]}},
				{"id": "c3", "name": "C3", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {"cleared": ["a1"]}},
			]},
		],
	})
	WorldDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := WorldDB.errors
	var area_a := WorldDB.area("a")
	var area_b := WorldDB.area("b")
	var a0 := WorldDB.dungeon("a0")
	var a1 := WorldDB.dungeon("a1")
	var a2 := WorldDB.dungeon("a2")
	var a3 := WorldDB.dungeon("a3")
	var a4 := WorldDB.dungeon("a4")
	var a5 := WorldDB.dungeon("a5")
	var c3 := WorldDB.dungeon("c3")
	# 一个个先判空再取: 读坏了是这一项干净的红, 不是脚本错误
	var kept := (area_a != null and area_a.unlock == null and a0 != null and a0.unlock != null and a0.unlock.cleared == ["a1"]
		and a1 != null and a1.unlock != null and a1.unlock.level == 3 and a2 != null and a2.unlock == null
		and a3 != null and a3.unlock != null and a3.unlock.level == 0 and a3.unlock.cleared == ["a1"] and a4 != null and a4.unlock == null
		and a5 != null and a5.unlock == null and area_b != null and area_b.unlock != null and area_b.unlock.cleared == ["b1"]
		and c3 != null and c3.unlock != null and c3.unlock.cleared == ["a1"])
	_check(kept, "VALIDATION: a broken unlock counts as not written; an unknown key is reported while the rest is kept; a bad level / id / unknown dungeon is dropped, duplicates merged; a condition may point into an earlier region")
	var parts := ["区域 'a' 的 unlock 要是一个对象", "地牢 'a1' 的 unlock 里有不认识的字段 'extra'", "地牢 'a2' 的 unlock.level 要是一个 >= 1 的整数",
		"地牢 'a2' 的 unlock.cleared 要是一个数组", "地牢 'a3' 的 unlock.level 要是一个 >= 1 的整数", "地牢 'a3' 的 unlock.cleared 里的一项要是地牢的 id: '7'",
		"地牢 'a3' 的 unlock.cleared 里有不认识的地牢 'nope'", "地牢 'a5' 的 unlock.level 要是一个 >= 1 的整数: 'true'",
		"区域 'b' 的 unlock.cleared 里有不认识的地牢 'ghost'",
		"地牢 'b1' 的解锁条件成了一圈", "地牢 'c1' 的解锁条件成了一圈", "地牢 'c2' 的解锁条件成了一圈"]
	_check(bad.size() == parts.size() and _missing(bad, parts) == "",
		"VALIDATION: all %d problems in the broken unlock config are reported (expected %d), each waiting dungeon named  %s" % [bad.size(), parts.size(), str(bad)])
	_check(not _says(bad, "a0"), "VALIDATION: a dungeon that waits for one listed after it is not mistaken for a cycle")

	# --- 两份条件合起来(区域的和地牢的): 等级取高的, 要通关的地牢并起来(前面的在前, 重复的只留一个); 一边是空的也行
	var x := GameData.UnlockDef.new()
	x.level = 3
	x.cleared = ["p", "q"]
	var y := GameData.UnlockDef.new()
	y.level = 5
	y.cleared = ["q", "r"]
	var merged := GameData.UnlockDef.merge(x, y)
	var swapped := GameData.UnlockDef.merge(y, x)
	var only_y := GameData.UnlockDef.merge(null, y)
	var bare := GameData.UnlockDef.new()
	var nothing := GameData.UnlockDef.merge(null, null)
	var only_bare := GameData.UnlockDef.merge(bare, null)
	_check(merged != null and swapped != null and merged != swapped and merged.level == 5 and merged.cleared == ["p", "q", "r"] and swapped.level == 5
		and swapped.cleared == ["q", "r", "p"] and only_y != null and only_y.level == 5 and only_y.cleared == ["q", "r"]
		and only_y != y and only_bare == null and nothing == null and bare.is_empty() and not only_y.is_empty() and x.cleared == ["p", "q"],
		"UNLOCK DEF: merging a region's conditions and a dungeon's takes the higher level and the union of the dungeons in order, without touching either; nothing on one side is fine; empty is null")
	x.cleared = []
	y.level = 0
	_check(not x.is_empty() and not y.is_empty(), "UNLOCK DEF: a condition with only a level, or only a dungeon to clear, is not empty")
	x.level = 0
	y.cleared = []
	_check(x.is_empty() and y.is_empty() and GameData.UnlockDef.merge(x, y) == null, "UNLOCK DEF: empty means neither a level nor a dungeon to clear, and two empty ones merge to null")
	# 重新读真正的配置
	WorldDB._reset()
	WorldDB.ensure_loaded()
	_check(WorldDB.errors.is_empty() and WorldDB.areas().size() == area_count and WorldDB.dungeon("forest_trail").unlock == null,
		"VALIDATION: the real config loads again after the broken one")

## 配置里写的一个值和读出来的值是不是一回事([x, y] -> Vector2, "#rrggbb" -> Color, 数字按 float 比)
func _same_value(raw, value) -> bool:
	if raw is Array:
		return value is Vector2 and value == Vector2(float(raw[0]), float(raw[1]))
	if value is Color:
		return raw is String and value == Color(raw)
	if value is Vector2:
		return false
	if raw is String:
		return value == raw
	if raw is bool:
		return value is bool and value == raw   # 摆设的 blocking(任务 57 起真的配置里写了)
	if raw is float or raw is int:
		return float(raw) == float(value)
	return false

## 配置文件里写的一段画面 / 背景图 / 音乐和读出来的那一份是不是一回事: 按读配置的同一条路再整理一遍, 比(写坏了的两边都是 {})
func _same_art(raw, spec: Dictionary, kind := "visual") -> bool:
	var quiet := func(_msg: String) -> void: pass   # 报错不往外报(真正的错误由各表自己的 errors 那一条查)
	var parsed: Dictionary = Art.parse(raw, "probe", quiet)
	if kind == "backdrop":
		parsed = Art.parse_backdrop(raw, "probe", quiet)
	elif kind == "music":
		parsed = AudioDB.parse_music(raw, "probe", quiet)
	return parsed == spec

## 配置文件里写的一个城镇和读出来的 MapDef 是不是一回事: 每个字段都比(不写的几项按默认值)。是返回 "", 不是返回第一处对不上的地方
func _town_mismatch(raw: Dictionary, t: GameData.MapDef) -> String:
	var label := "town '%s'" % t.id
	if str(raw.get("id", "")) != t.id or str(raw.get("name", raw.get("id", ""))) != t.display_name:
		return label + ": id / name"
	if not _same_art(raw.get("bgm"), t.bgm, "music") or not _same_art(raw.get("portal"), t.portal):
		return label + ": bgm / portal"
	var palette = raw.get("palette", {})
	if not (palette is Dictionary) or palette.size() != t.palette.size():
		return label + ": palette"
	for k in palette:
		if not t.palette.has(k) or t.palette[k] != Color(str(palette[k])):
			return "%s: palette '%s'" % [label, str(k)]
	var raw_places: Array = raw.get("places", [])
	if raw_places.size() != t.places.size():
		return "%s: %d places in the file, %d read" % [label, raw_places.size(), t.places.size()]
	for i in raw_places.size():
		var rp: Dictionary = raw_places[i]
		var p := t.places[i]
		var where := "%s place '%s'" % [label, p.id]
		if str(rp.get("id", "")) != p.id or str(rp.get("name", rp.get("id", ""))) != p.display_name:
			return where + ": id / name"
		var cell: Array = rp.get("cell", [0, 0])
		if p.cell != Vector2i(int(cell[0]), int(cell[1])) or p.depth != float(rp.get("depth", GameData.PlaceDef.DEFAULT_DEPTH)):
			return where + ": cell / depth"
		var spawn := GameData.PlaceDef.DEFAULT_SPAWN
		if rp.has("spawn"):
			spawn = Vector2(float(rp["spawn"][0]), float(rp["spawn"][1]))
		if p.spawn != spawn:
			return where + ": spawn"
		if not _same_art(rp.get("bg"), p.bg, "backdrop") or not _same_art(rp.get("bgm"), p.bgm, "music"):
			return where + ": bg / bgm"
		var raw_exits: Array = rp.get("exits", [])
		if raw_exits.size() != p.exits.size():
			return where + ": exits"
		for j in raw_exits.size():
			var name: String = raw_exits[j] if raw_exits[j] is String else str(raw_exits[j].get("dir", ""))
			var dir := TownDB.DIR_NAMES.find(name)
			if p.exits[j].dir != dir:
				return "%s: exit %d (%s, direction %d read)" % [where, j, name, p.exits[j].dir]
			if raw_exits[j] is String:
				# 只写方向: 样式不存, 按方向取默认(左右是开放的边缘, 上下是门洞)
				if p.exits[j].style != GameData.ExitDef.DEFAULT or p.exits[j].is_open() != DungeonLayout.is_horizontal(dir):
					return "%s: exit %d (%s, style %d read, the default for its direction expected)" % [where, j, name, p.exits[j].style]
			else:
				var style := int(TownDB.STYLES[str(raw_exits[j]["style"])])
				if p.exits[j].style != style:
					return "%s: exit %d (%s, style %d read / %d expected)" % [where, j, name, p.exits[j].style, style]
		var raw_portals: Array = rp.get("portals", [])
		var raw_blocks: Array = rp.get("blocks", [])
		var raw_props: Array = rp.get("props", [])
		if raw_portals.size() != p.portals.size() or raw_blocks.size() != p.blocks.size() or raw_props.size() != p.props.size():
			return "%s: gates / blocks / props (%d / %d / %d in the file, %d / %d / %d read)" % [where, raw_portals.size(), raw_blocks.size(), raw_props.size(), p.portals.size(), p.blocks.size(), p.props.size()]
		for j in raw_portals.size():
			if p.portals[j].target_id != str(raw_portals[j]) or p.portals[j].slot != j:
				return "%s: gate %d" % [where, j]
		for j in raw_blocks.size():
			var rb: Dictionary = raw_blocks[j]
			var b: Dictionary = p.blocks[j]
			# 带画面的方块可以不写 top / front(读的时候补占位的颜色): 没写的和补上的那两个比
			var raw_top: String = str(rb["top"]) if rb.has("top") else "707789"
			var raw_front: String = str(rb["front"]) if rb.has("front") else "414656"
			var block_bad: bool = b.size() != 4 + (1 if rb.has("visual") else 0) or b["rect"] != Rect2(float(rb["rect"][0]), float(rb["rect"][1]), float(rb["rect"][2]), float(rb["rect"][3]))
			block_bad = block_bad or b["height"] != float(rb["height"]) or b["top"] != Color(raw_top) or b["front"] != Color(raw_front)
			block_bad = block_bad or not _same_art(rb.get("visual"), b.get("visual", {}))
			if block_bad:
				return "%s: block %d" % [where, j]
		for j in raw_props.size():
			var keys: Array = raw_props[j].keys()
			keys.sort()
			var prop: Dictionary = p.props[j]
			if prop.size() != keys.size():
				return "%s: prop %d (%d keys in the file, %d read)" % [where, j, keys.size(), prop.size()]
			for k in keys:
				# 画面按读配置的同一条路整理过, 不直接比
				var same_key: bool = _same_art(raw_props[j][k], prop[k]) if k == "visual" else prop.has(k) and _same_value(raw_props[j][k], prop[k])
				if not same_key:
					return "%s: prop %d key '%s' (%s in the file, %s read)" % [where, j, str(k), str(raw_props[j][k]), str(prop.get(k))]
	# 开局所在的街区: 写了 start 的是那一块, 没写 = 第一块
	var start_id := str(raw.get("start", ""))
	if start_id == "" and not raw_places.is_empty():
		start_id = str(raw_places[0].get("id", ""))
	if t.place_at(t.start_cell) == null or t.place_at(t.start_cell).id != start_id:
		return label + ": start"
	return ""

## 城镇的配置(data/towns.json): 城镇和它的街区(格子 / 纵深 / 落点 / 出口 / 门 / 大方块 / 摆设)、配色、开局街区读出来的值;
## 写坏了每一处都报出来、换成能用的值; 出口通不到 / 只有一边有的 / 走不到的布局报错; 一个合格的城镇都没有时补一块空场地;
## 游戏开局 / 世界地图用的就是配置里的城镇
func _test_town_config() -> void:
	# --- 真正的配置: 读进来没有错误; 读出来的每个字段都和文件里写的一致(不写死内容: 文件改了这个测试照样成立)
	TownDB.ensure_loaded()
	var file = JSON.parse_string(FileAccess.get_file_as_string(TownDB.PATH))
	var towns := TownDB.towns()
	# towns() 给的是 TownDB 自己的那份列表(别处 _reset() 会把它清空), 个数要先记下来
	var town_count := towns.size()
	_check(TownDB.errors.is_empty(), "TOWN CONFIG: towns.json loads without errors  %s" % str(TownDB.errors))
	var listed: bool = file is Dictionary and file.get("towns") is Array and (file["towns"] as Array).size() == towns.size() and towns.size() >= 1
	var same := ""
	if listed:
		for i in towns.size():
			same = _town_mismatch(file["towns"][i], towns[i])
			if same != "":
				break
	_check(listed and same == "", "TOWN CONFIG: one town is read for each one in the file, every field matching what it says - names, palette, cells, depth, spawn, exits with their styles, gates, blocks, every key of every prop (%d towns)  [%s]" % [towns.size(), same])
	var start := TownDB.start_town()
	var start_place := start.place_at(start.layout.start_cell)
	_check(TownDB.towns()[0] == start and TownDB.town(start.id) == start and TownDB.has(start.id) and not TownDB.has("no_such_town") and TownDB.town("no_such_town") == null,
		"TOWN CONFIG: the first town of the file is the one the game uses; a town is found by its id")
	var defaults_ok := start_place != null and start.layout.is_fully_connected() and not start.palette.is_empty()
	var gates := 0
	for p in start.places:
		for e in p.exits:
			defaults_ok = defaults_ok and e.is_open() == DungeonLayout.is_horizontal(e.dir)
		for g in p.portals:
			gates += 1
			defaults_ok = defaults_ok and g.slot < p.portals.size() and WorldDB.area(g.target_id) != null
		for prop in p.props:
			if prop.has("shop"):
				defaults_ok = defaults_ok and ShopDB.has(prop["shop"])
	_check(defaults_ok and gates >= 1, "TOWN CONFIG: in the real town a way left / right is an open street and a way up / down a doorway, every gate leads to a region of the world map, every shopkeeper opens a shop of the config (%d gates)" % gates)
	_check(TownDB.DIR_NAMES.size() == 4 and TownDB._parse_exit("left", "probe").dir == DungeonLayout.Dir.LEFT and TownDB._parse_exit("right", "probe").dir == DungeonLayout.Dir.RIGHT
		and TownDB._parse_exit("up", "probe").dir == DungeonLayout.Dir.UP and TownDB._parse_exit("down", "probe").dir == DungeonLayout.Dir.DOWN,
		"TOWN CONFIG: the direction names of the config are the four ways, in the engine's order")

	# --- 允许写的键和代码里真读的键是同一份: Prop.make / Place._apply_palette 的源码里读了哪些键, Prop.KEYS / Place.PALETTE_KEYS 就是哪些
	#      (少一个: 配置里写了这个键会被当成不认识的; 多一个: 写了也没人读)
	var read_keys := {}
	for m in RegEx.create_from_string('\\bp(?:\\.get\\(|\\[)"(\\w+)"').search_all(FileAccess.get_file_as_string("res://scripts/prop.gd")):
		read_keys[m.get_string(1)] = true
	var keys_ok: bool = read_keys.size() == Prop.KEYS.size() and not Prop.KEYS.is_empty()
	for k in Prop.KEYS:
		keys_ok = keys_ok and read_keys.has(k)
	_check(keys_ok, "TOWN CONFIG: the keys a prop may be given are exactly the ones Prop.make reads (%d)" % Prop.KEYS.size())
	var palette_keys := {}
	for m in RegEx.create_from_string('\\bp\\.get\\("(\\w+)"').search_all(FileAccess.get_file_as_string("res://scripts/place.gd")):
		palette_keys[m.get_string(1)] = true
	var palette_ok: bool = palette_keys.size() == Place.PALETTE_KEYS.size()
	for k in Place.PALETTE_KEYS:
		palette_ok = palette_ok and palette_keys.has(k)
	_check(palette_ok, "TOWN CONFIG: the palette keys a map may use are exactly the ones a place reads (%d)" % Place.PALETTE_KEYS.size())
	var kinds_ok := Prop.KIND_NAMES.size() == Prop.Kind.size()
	for i in Prop.KIND_NAMES.size():
		kinds_ok = kinds_ok and Prop.kind_of(Prop.KIND_NAMES[i]) == i
	_check(kinds_ok and Prop.kind_of("sofa") == Prop.Kind.TREE, "TOWN CONFIG: every kind a prop may be named maps to its own Kind (%d); an unknown name is a tree" % Prop.KIND_NAMES.size())
	# 每一个配色键都真的落到场地上
	var probe: Place = load("res://scenes/place.tscn").instantiate()
	probe.def = GameData.PlaceDef.new("probe", "Probe")
	var colors: Dictionary = {}
	for i in Place.PALETTE_KEYS.size():
		colors[Place.PALETTE_KEYS[i]] = Color.from_hsv(float(i) / float(Place.PALETTE_KEYS.size()), 1.0, 1.0)
	probe.palette = colors
	get_tree().root.add_child(probe)
	var ground := probe.arena
	_check(ground.tile_color_a == colors["ground_a"] and ground.tile_color_b == colors["ground_b"] and ground.sky_top == colors["sky_top"] and ground.sky_horizon == colors["sky_horizon"]
		and ground.hills_far == colors["hills_far"] and ground.hills_near == colors["hills_near"] and ground.front_top == colors["front_top"] and ground.front_bottom == colors["front_bottom"],
		"TOWN CONFIG: each palette key of the config reaches its own colour of the place's ground")
	probe.queue_free()
	await get_tree().process_frame

	# --- 游戏开局用的就是配置里的城镇, 世界地图正中写的是它的名字
	var main := await _spawn()
	var game := _game(main)
	_check((game.place as PlaceMap).def == TownDB.start_town() and _world_map(main)._map.town_name == start.display_name,
		"TOWN CONFIG: the game starts in the town of the config, and the world map names it at its centre")
	await _drop(main)

	# --- 配置里可以有几个城镇: 排最前面的那个是开局用的, 别的按 id 取得到; 没给定义的 PlaceMap 按配置里的城镇生成
	var e := _town_errors({"towns": [
		{"id": "first", "places": [{"id": "a", "name": "A", "exits": ["right"]}, {"id": "b", "name": "B", "cell": [1, 0], "exits": ["left"]}]},
		{"id": "second", "name": "Second Town", "start": "b", "places": [{"id": "a", "spawn": [300, 400], "exits": ["down"]}, {"id": "b", "cell": [0, 1], "exits": ["up"]}]},
	]})
	var second := TownDB.town("second")
	_check(e.is_empty() and TownDB.towns().size() == 2 and TownDB.start_town().id == "first" and TownDB.has("second") and second.display_name == "Second Town"
		and second.start_cell == Vector2i(0, 1) and second.place_at(second.start_cell).id == "b" and second.can_walk(Vector2i.ZERO, DungeonLayout.Dir.DOWN)
		and second.place_at(Vector2i.ZERO).spawn == Vector2(300.0, 400.0) and TownDB.towns()[0].place_at(Vector2i.ZERO).id == "a" and TownDB.towns()[0].place_at(Vector2i(0, 1)) == null
		and TownDB.towns()[0].layout.start_cell == Vector2i.ZERO,
		"TOWN CONFIG: a config may hold several towns - the first is the one the game uses, the others are found by id, each with its own start district and spawn spot  [%s]" % str(e))
	var pm: PlaceMap = load("res://scenes/place_map.tscn").instantiate()
	pm.camera = CameraRig.new()   # 镜头是 CameraRig(没钉倍数也行: 这个地图里没有人物, 镜头不会推拉)
	get_tree().root.add_child(pm.camera)
	get_tree().root.add_child(pm)
	await _step(1)
	var by_default: bool = pm.def == TownDB.start_town() and pm.places.size() == 2 and pm.current.def.id == "a"
	pm.build(second, second.layout.start_cell)
	await _step(1)
	_check(by_default and pm.def == second and pm.places.size() == 2 and pm.current.def.id == "b" and pm.can_walk(pm.cell, DungeonLayout.Dir.UP)
		and not pm.can_walk(pm.cell, DungeonLayout.Dir.DOWN) and is_equal_approx(pm.camera.global_position.x, pm.current.center.x),
		"TOWN CONFIG: a place map built without a definition shows the config's town, and any town of the config can be built from its definition")
	# --- 只有一边有的出口: 读的时候报错, 玩的时候也走不过去(同 can_walk 和小地图上的连线)——不然人物走得过去、走不回来
	var one_way := _town_errors({"towns": [{"id": "one_way", "places": [{"id": "a", "name": "A", "exits": ["right"]}, {"id": "b", "name": "B", "cell": [1, 0]}]}]})
	var ow := TownDB.town("one_way")
	pm.build(ow, ow.layout.start_cell)
	await _step(1)
	await pm._travel(DungeonLayout.Dir.RIGHT)
	_check(not one_way.is_empty() and ow != null and ow.layout.start_cell == Vector2i.ZERO and pm.current.def.id == "a" and pm.current.exit_in(DungeonLayout.Dir.RIGHT) != null
		and not pm.can_walk(pm.cell, DungeonLayout.Dir.RIGHT) and pm.cell == Vector2i.ZERO and not pm.transitioning and pm.current.def.id == "a",
		"TOWN TRAVEL: an exit whose far side has no way back is reported when read and is not walked through at run time - the player stays in the district  [%s]" % str(one_way))
	pm.queue_free()
	pm.camera.queue_free()
	await get_tree().process_frame

	# --- 写错的配置会被报出来(直接喂坏数据, 不动真正的配置文件)。城镇这一级: 没有 id / id 重复 / 不认识的键 / start 指向不存在的街区 /
	#      配色不是一个对象 / places 不是一个数组 / 一个合格的街区都没有
	e = _town_errors({
		"surprise": 1,
		"towns": [
			"junk",
			{"name": "No Id", "places": [{"id": "only", "name": 5}], "extra": 1},
			{"id": "no places", "places": "none"},
			{"id": "no place", "places": [{"name": "anonymous"}]},
			{"id": "dup", "places": [{"id": "x"}]},
			{"id": "dup", "places": [{"id": "y"}]},
			{"id": "no palette", "start": "gone", "palette": "blue", "places": [{"id": "first", "exits": ["right"]}, {"id": "second", "cell": [1, 0], "exits": ["left"]}]},
			{"id": "ok", "palette": {"ground_a": "blue", "sky_top": "#112233", "ceiling": "#ffffff"}, "places": [{"id": "first", "exits": ["right"]}, {"id": "second", "cell": [1, 0], "exits": ["left"]}]},
			{"id": "blank", "name": "", "places": [{"id": "p", "name": ""}]},
		],
	})
	var gap := _missing(e, [
		"配置文件 里有不认识的字段 'surprise'", "towns 里的一项不是一个对象", "要有 id, 先叫它 'town_0'", "城镇 'town_0' 里有不认识的字段 'extra'",
		"街区 'only' 的 name 要是一段文字", "城镇 'no places' 的 places 不是一个数组", "城镇 'no places': 一个合格的街区都没有",
		"城镇 'no place' 的 places 里: 街区要有 id", "城镇 'no place': 一个合格的街区都没有", "城镇 'dup': id 重复了",
		"城镇 'no palette' 的 start 指向街区 'gone'", "城镇 'no palette' 的 palette 不是一个对象",
		"城镇 'ok' 的 palette 里的 ground_a 要是一个颜色(#rrggbb): 'blue'", "城镇 'ok' 的 palette 里有不认识的字段 'ceiling'",
		"城镇 'blank' 的 name 不能是空的, 先叫它 'blank'", "街区 'p' 的 name 不能是空的, 先叫它 'p'",
	])
	var ids: Array = []
	for t in TownDB.towns():
		ids.append(t.id)
	var no_id := TownDB.town("town_0")
	_check(e.size() == 16 and gap == "", "VALIDATION: every problem at the town level is reported (expected 16, %d reported)  %s" % [e.size(), gap])
	_check(ids == ["town_0", "dup", "no palette", "ok", "blank"] and no_id != null and no_id.places.size() == 1 and no_id.places[0].display_name == "only" and no_id.places[0].id == "only"
		and TownDB.town("dup").places[0].id == "x" and TownDB.town("no palette").start_cell == Vector2i.ZERO and TownDB.town("no palette").places.size() == 2
		and TownDB.town("no palette").palette.is_empty() and TownDB.town("ok").start_cell == Vector2i.ZERO and TownDB.town("ok").can_walk(Vector2i.ZERO, DungeonLayout.Dir.RIGHT)
		and TownDB.town("ok").palette.size() == 1 and TownDB.town("ok").palette["sky_top"] == Color("112233")
		and TownDB.town("blank").display_name == "blank" and TownDB.town("blank").places[0].display_name == "p",
		"VALIDATION: a town without an id gets a made-up one and a place without a name is named after its id; a duplicate town is dropped, a town without places is not kept, a start that points nowhere falls back to the first place, a palette that is no object gives no colours and a broken one only its good keys, an empty name falls back to the id  [%s]" % str(ids))

	# --- 街区这一级: 没有 id / id 重复 / 格子重复 / cell、depth、spawn 写坏 / 四个列表不是数组 / 不认识的键
	e = _town_errors({"towns": [{"id": "t", "places": [
		"junk",
		{"id": "a", "cell": [0.5, 0], "depth": -1, "spawn": "left", "zzz": 1, "exits": "left", "portals": 5, "blocks": {}, "props": 7},
		{"id": "a", "cell": [2, 0]},
		{"id": "dupcell", "cell": [0, 0]},
		{"id": "deep", "cell": [0, 5], "depth": 700, "spawn": [1, 2, 3]},
	]}]})
	gap = _missing(e, [
		"城镇 't' 的 places 里的一项不是一个对象", "街区 'a' 里有不认识的字段 'zzz'", "街区 'a' 的 cell 要是 [x, y]",
		"街区 'a' 的 depth 要是 0 ~ 592 之间的数", "街区 'a' 的 spawn 要是 [x, y] 两个数", "街区 'a' 的 exits 不是一个数组",
		"街区 'a' 的 portals 不是一个数组", "街区 'a' 的 blocks 不是一个数组", "街区 'a' 的 props 不是一个数组",
		"街区 'a': id 重复了", "街区 'dupcell': 格子 [0, 0] 上已经有街区 'a' 了", "街区 'deep' 的 depth 要是 0 ~ 592 之间的数(地面的纵深, 像素; 前沿在 y = 592): '700', 先按 256 算",
		"街区 'deep' 的 spawn 要是 [x, y] 两个数(开局站在哪儿, 场地局部坐标): '[1, 2, 3]', 先按 [640, 548] 算",
		"城镇 't': 从开局的街区 'a' 走不到这些街区(看看它们的格子和两边的出口): deep",
	])
	var pa := TownDB.town("t").place_at(Vector2i.ZERO)
	_check(e.size() == 14 and gap == "", "VALIDATION: every problem of a place is reported (expected 14 - the last one because the deep place is cut off), %d reported)  %s" % [e.size(), gap])
	_check(TownDB.town("t").places.size() == 2 and TownDB.town("t").place_at(Vector2i(0, 5)) != null and TownDB.town("t").place_at(Vector2i(0, 5)).depth == 256.0
		and TownDB.town("t").place_at(Vector2i(0, 5)).spawn == GameData.PlaceDef.DEFAULT_SPAWN and pa != null and pa.cell == Vector2i.ZERO and pa.depth == GameData.PlaceDef.DEFAULT_DEPTH
		and pa.spawn == GameData.PlaceDef.DEFAULT_SPAWN and pa.exits.is_empty() and pa.portals.is_empty() and pa.blocks.is_empty() and pa.props.is_empty()
		and TownDB.town("t").place_at(Vector2i(2, 0)) == null,
		"VALIDATION: a place with a broken cell / depth / spawn keeps the defaults; one without an id, with a duplicate id or on a taken cell is dropped")

	# --- 出口和门: 方向不认识 / 没有方向 / 同一个方向写两遍 / 样式不认识 / 不认识的键; 门通向不存在的区域 / 不是文字
	e = _town_errors({"towns": [{"id": "t", "places": [
		{"id": "a", "exits": ["sideways", {"dir": "right", "style": "open", "w": 1}, "right", {"dir": "up", "style": "hole"}, {"dir": "down", "style": "door"}, {"dir": "down"}, {"style": "open"}],
			"portals": ["sylvana", "nowhere", 42, "strum"]},
		{"id": "b", "cell": [1, 0], "exits": ["left", {"dir": "up", "style": "open"}]},
	]}]})
	gap = _missing(e, [
		"街区 'b': up 这条边上有出口, 但那里没有相邻的街区",
		"exits 里的一项不是方向 left / right / up / down: 'sideways'", "exits 里的一项不是方向 left / right / up / down: ''",
		"的一项出口 里有不认识的字段 'w'", "exits 里 right 这个方向写了两遍", "exits 里 down 这个方向写了两遍",
		"up 出口的 style 只能是 open(开放的边缘)/ door(门洞): 'hole'",
		"门 'nowhere': world.json 的 regions 里没有这个区域", "portals 里的一项不是一个区域的 id: 42",
		"街区 'a': up 这条边上有出口, 但那里没有相邻的街区", "街区 'a': down 这条边上有出口, 但那里没有相邻的街区",
	])
	var ea := TownDB.town("t").place_at(Vector2i.ZERO).exits
	var ga := TownDB.town("t").place_at(Vector2i.ZERO).portals
	var eb := TownDB.town("t").place_at(Vector2i(1, 0)).exits
	_check(e.size() == 11 and gap == "", "VALIDATION: every problem of an exit or a gate is reported (expected 11, %d reported)  %s" % [e.size(), gap])
	_check(ea.size() == 3 and ea[0].dir == DungeonLayout.Dir.RIGHT and ea[0].style == GameData.ExitDef.Style.OPEN
		and ea[1].dir == DungeonLayout.Dir.UP and ea[1].style == GameData.ExitDef.DEFAULT and ea[2].dir == DungeonLayout.Dir.DOWN and ea[2].style == GameData.ExitDef.Style.DOOR
		and not ea[1].is_open() and not ea[2].is_open()
		and ga.size() == 2 and ga[0].target_id == "sylvana" and ga[0].slot == 0 and ga[1].target_id == "strum" and ga[1].slot == 1
		and eb.size() == 2 and eb[1].dir == DungeonLayout.Dir.UP and eb[1].style == GameData.ExitDef.Style.OPEN and eb[1].is_open(),
		"VALIDATION: an unknown exit or a repeated direction is left out, an unknown style falls back to the default, a written style overrides the direction's default; a gate to a region that does not exist is left out and the rest keep their order")

	# --- 大方块: 不是对象 / rect、height、top、front 写坏 -> 这个方块不要; 不认识的键报错、方块照收
	e = _town_errors({"towns": [{"id": "t", "places": [{"id": "a", "blocks": [
		"junk",
		{"rect": [0, 0, 0, 10], "height": 1, "top": "#ffffff", "front": "#000000"},
		{"rect": [0, 0, 10], "height": 1, "top": "#ffffff", "front": "#000000"},
		{"rect": [0, 0, true, 10], "height": 1, "top": "#ffffff", "front": "#000000"},
		{"rect": [0, 0, 10, 10], "height": -1, "top": "#ffffff", "front": "#000000"},
		{"rect": [0, 0, 10, 10], "height": 1, "top": "blue", "front": "#000000"},
		{"rect": [0, 0, 10, 10], "height": 1, "top": "#ffffff", "front": 7},
		{"rect": [0, 0, 10, 10], "height": 1, "top": "#ffffff", "front": "#000000", "zzz": 1},
		{"rect": [10, 20, 30, 40], "height": 0, "top": "#112233", "front": "#445566"},
	]}]}]})
	gap = _missing(e, [
		"大方块[0] 不是一个对象", "大方块[1] 的 rect 要是 [x, y, 宽, 纵深]", "大方块[2] 的 rect 要是 [x, y, 宽, 纵深]", "大方块[3] 的 rect 要是 [x, y, 宽, 纵深]",
		"大方块[4] 的 height 要是 >= 0 的数", "大方块[5] 的 top 要是一个颜色",
		"大方块[6] 的 front 要是一个颜色", "大方块[7] 里有不认识的字段 'zzz'",
	])
	var blocks := TownDB.town("t").place_at(Vector2i.ZERO).blocks
	var read_ok := blocks.size() == 2
	if read_ok:
		read_ok = blocks[0].size() == 4 and blocks[0]["rect"] == Rect2(0, 0, 10, 10) and blocks[0]["height"] == 1.0 and blocks[0]["top"] == Color.WHITE and blocks[0]["front"] == Color.BLACK
		read_ok = read_ok and blocks[1]["rect"] == Rect2(10, 20, 30, 40) and blocks[1]["height"] == 0.0 and blocks[1]["top"] == Color("112233") and blocks[1]["front"] == Color("445566")
	_check(e.size() == 8 and gap == "", "VALIDATION: every problem of a block is reported (expected 8, %d reported)  %s" % [e.size(), gap])
	_check(read_ok, "VALIDATION: a block with any of its four fields broken is dropped; the others are read as a rect, a height and two colours (height 0 is fine)")

	# --- 摆设: 不是对象 / kind 不认识 / 没有 at -> 这个摆设不要; w、d、h、颜色、label 写坏 -> 当没写; 不认识的键报错、摆设照收;
	#      店员的商店配置里没有 -> 不算店员; kind 不写 = 树
	e = _town_errors({"towns": [{"id": "t", "places": [{"id": "a", "props": [
		"junk",
		{"kind": "sofa", "at": [1, 2]},
		{"kind": "tree"},
		{"kind": "house", "at": "here", "w": 10},
		{"kind": "house", "at": [100, 200], "w": -5, "d": 0, "roof": "red", "h": 12.5, "zzz": 1},
		{"kind": "npc", "at": [5, 6], "label": 7, "shop": "no_such_shop"},
		{"kind": "npc", "at": [5, 6], "label": "Smith", "shop": "forge"},
		{"kind": "lamp", "at": [1, 1], "tint": 3},
		{"kind": "pillar", "at": [1, 1], "h": "tall"},
		{"kind": "tree", "at": [1]},
		{"at": [3, 3]},
	]}]}]})
	gap = _missing(e, [
		"摆设[0] 不是一个对象", "摆设[1]: kind 要是 [", "里的一个: 'sofa'",
		"摆设[2](tree): at 要是 [x, y] 两个数", "摆设[3](house): at 要是 [x, y] 两个数", "摆设[4](house): w 要是大于 0 的数: '-5'",
		"摆设[4](house): d 要是大于 0 的数: '0'", "摆设[4](house): roof 要是一个颜色(#rrggbb): 'red'", "摆设[4] 里有不认识的字段 'zzz'",
		"摆设[5](npc): label 要是一段文字: '7'", "摆设[5](npc): shops.json 里没有商店 'no_such_shop', 这个 NPC 不算店员", "摆设[7](lamp): tint 要是一个颜色(#rrggbb): '3'",
		"摆设[8](pillar): h 要是大于 0 的数: 'tall'", "摆设[9](tree): at 要是 [x, y] 两个数(落脚点, 场地局部坐标): '[1]'",
	])
	var props := TownDB.town("t").place_at(Vector2i.ZERO).props
	var made: Array[Prop] = []
	for prop in props:
		made.append(Prop.make(prop))
	var made_ok: bool = (made.size() == 6 and made[0].kind == Prop.Kind.HOUSE and made[0].position == Vector2(100.0, 200.0) and made[0].height == 12.5
		and made[0].width == 329.0 and made[0].depth == 154.0 and made[0].roof_color == Color("8a3b32") and props[0].size() == 3
		and made[1].kind == Prop.Kind.NPC and made[1].label == "" and made[1].shop == "" and not made[1].is_keeper()
		and made[2].label == "Smith" and made[2].shop == "forge" and made[2].is_keeper()
		and made[3].kind == Prop.Kind.LAMP and not props[3].has("tint") and made[4].kind == Prop.Kind.PILLAR and made[4].height == 263.0
		and made[5].kind == Prop.Kind.TREE and props[5]["kind"] == "tree" and props[5]["at"] == Vector2(3.0, 3.0) and props[5].size() == 2)
	for node in made:
		node.free()   # 没进场景树的节点用完自己释放, 不然进程退出时报泄漏
	_check(e.size() == 13 and gap == "", "VALIDATION: every problem of a prop is reported (expected 13, %d reported)  %s" % [e.size(), gap])
	_check(made_ok, "VALIDATION: a prop with an unknown kind or without a usable spot is dropped; a broken optional field counts as not written (Prop.make's own defaults), a keeper whose shop is missing opens nothing; no kind means a tree")

	# --- 读完之后的检查: 出口那一边没有街区 / 对面没有对着回来的出口(走不过去) / 从开局的街区走不到
	e = _town_errors({"towns": [{"id": "t", "places": [
		{"id": "a", "exits": ["right", "down"]},
		{"id": "b", "cell": [1, 0], "exits": ["left", "up"]},
		{"id": "c", "cell": [0, 1]},
		{"id": "d", "cell": [2, 0]},
	]}]})
	gap = _missing(e, [
		"街区 'a': down 这条边上有出口, 对面的街区 'c' 却没有 up 的出口(走不过去)",
		"街区 'b': up 这条边上有出口, 但那里没有相邻的街区",
		"城镇 't': 从开局的街区 'a' 走不到这些街区(看看它们的格子和两边的出口): c, d",
	])
	_check(e.size() == 3 and gap == "", "VALIDATION: an exit with no place beyond it, an exit the place across does not answer, and places the start cannot reach are all reported (expected 3, %d reported)  %s" % [e.size(), gap])
	_check(TownDB.towns().size() == 1 and TownDB.town("t").places.size() == 4, "VALIDATION: a layout that cannot be walked is reported, its places are still read")

	# --- 一个合格的城镇都没有: 补一个只有一块空场地的城镇, 游戏照样开局
	var none: PackedStringArray = _town_errors({"towns": []})
	var plain := TownDB.start_town()
	_check(none.size() == 1 and _says(none, "towns 里一个合格的城镇都没有") and TownDB.towns().size() == 1 and plain.id == TownDB.FALLBACK_ID and plain.display_name == "TOWN"
		and plain.places.size() == 1 and plain.places[0].cell == Vector2i.ZERO and plain.layout.start_cell == Vector2i.ZERO and plain.palette.is_empty()
		and plain.places[0].id == "square" and plain.places[0].display_name == "TOWN"
		and plain.places[0].exits.is_empty() and plain.places[0].portals.is_empty() and plain.places[0].props.is_empty() and plain.places[0].blocks.is_empty(),
		"VALIDATION: with no town at all one empty district is put in (no ways out, gates or props), starting there")
	none = _town_errors({"towns": "junk"})
	var two: bool = none.size() == 2 and _says(none, "towns 不是一个数组")
	none = _town_errors({"towns": [{"name": "x"}, "junk"]})
	_check(two and none.size() == 4 and _says(none, "要有 id") and _says(none, "一个合格的街区都没有") and _says(none, "不是一个对象") and _says(none, "towns 里一个合格的城镇都没有"),
		"VALIDATION: a towns entry that is no array, a town without places and junk in the list are each reported, on top of having no town (expected 2 and 4)")
	main = await _spawn()
	game = _game(main)
	var plain_map := game.place as PlaceMap
	var hud := main.get_node("HUD")
	await _step(2)
	_check(plain_map.def == TownDB.start_town() and plain_map.places.size() == 1 and not game.transitioning and not game.player.input_locked
		and game.player.get_parent() == plain_map.current.world and is_equal_approx(game.camera.global_position.x, plain_map.current.center.x)
		and hud.town_panel().visible,
		"VALIDATION: even with no town in the config the game starts without a script error, on the one empty district")
	await _drop(main)

	# 重新读真正的配置: 每个查询函数自己会去读(懒加载), 不用先 ensure_loaded
	TownDB._reset()
	var lazy_ok: bool = TownDB.towns().size() == town_count
	TownDB._reset()
	lazy_ok = lazy_ok and TownDB.start_town().id == start.id and TownDB.towns().size() == town_count
	TownDB._reset()
	lazy_ok = lazy_ok and TownDB.town(start.id) != null and TownDB.towns().size() == town_count
	TownDB._reset()
	lazy_ok = lazy_ok and TownDB.has(start.id) and TownDB.towns().size() == town_count and TownDB.errors.is_empty()
	_check(lazy_ok, "VALIDATION: the real config loads again after the broken ones - each query of TownDB loads it on its own")

# ---------------------------------------------------------------- 难度
## 地牢的难度: 怪物的等级 = 推荐等级 + 难度加的几级, 生命 / 攻击先按等级加强、再乘难度的倍率;
## 经验和掉落率乘难度的倍率。不传难度的地牢和原来一样
func _test_difficulty() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var expert := WorldDB.difficulty(1)
	var king := WorldDB.difficulty(WorldDB.difficulty_count() - 1)
	var def := _test_dungeon_def()
	var gained: Array[int] = []
	player.exp_gained.connect(func(amount: int) -> void: gained.append(amount))

	# 不传难度: 不加强; 打死一只史莱姆给的就是怪物表里的经验
	await game.enter_dungeon(def, DungeonLayout.from_cells(CROSS, START, BOSS))
	var d := _dungeon(main)
	_check(d.difficulty == null and d.room.level == 1 and d.room.difficulty == null, "DIFFICULTY: a dungeon entered without a difficulty hands none down to its rooms")
	var plain := await _monsters_with(main, "slime")   # 房间里刷出什么有随机: 找一个有史莱姆的房间
	var plain_ok := not plain.is_empty()
	for m in plain:
		var s := _base_stats(m)
		plain_ok = plain_ok and m.level == 1 and m.difficulty == null and m.max_hp == s.x and m.attack.damage == s.y
	_check(plain_ok, "DIFFICULTY: without a difficulty the monsters keep their base stats")
	var plain_slime: Monster = null
	for m in plain:
		if m.def.id == "slime":
			plain_slime = m
	var plain_exp := CharacterDB.monster_exp(5, 1, player.level)
	plain_slime.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(2)
	_check(gained == [plain_exp], "DIFFICULTY: without a difficulty a slime gives what the monster table says (%d)" % plain_exp)

	# 第二档: 等级 +配置的级数, 生命 / 攻击 = 原值 x 按等级的加强 x 难度的倍率
	await game.enter_dungeon(def, DungeonLayout.from_cells(CROSS, START, BOSS), expert)
	d = _dungeon(main)
	_check(d.difficulty == expert and d.room.level == def.monster_level(expert) and d.room.difficulty == expert,
		"DIFFICULTY: the dungeon hands its difficulty down to the rooms (monster level %d)" % def.monster_level(expert))
	var strong := await _monsters_with(main, "slime")
	var strong_ok := not strong.is_empty()
	var sample := ""
	for m in strong:
		var s := _base_stats(m)
		strong_ok = strong_ok and m.level == def.monster_level(expert) and m.difficulty == expert
		strong_ok = strong_ok and m.max_hp == roundi(float(s.x) * (1.0 + Room.HP_PER_LEVEL * float(m.level - 1)) * expert.hp)
		strong_ok = strong_ok and m.attack.damage == roundi(float(s.y) * (1.0 + Room.DAMAGE_PER_LEVEL * float(m.level - 1)) * expert.damage)
		sample += "%s Lv.%d hp %d dmg %d; " % [m.display_name, m.level, m.max_hp, m.attack.damage]
	_check(strong_ok, "DIFFICULTY: on the 2nd difficulty monsters are higher level, then multiplied by its HP / damage factors  [%s]" % sample)
	var slime: Monster = null
	for m in strong:
		if m.def.id == "slime":
			slime = m
	var slime_level := 1 + expert.level_bonus
	var slime_hp := roundi(30.0 * (1.0 + Room.HP_PER_LEVEL * float(expert.level_bonus)) * expert.hp)
	var slime_damage := roundi(6.0 * (1.0 + Room.DAMAGE_PER_LEVEL * float(expert.level_bonus)) * expert.damage)
	_check(slime != null and slime.level == slime_level and slime.max_hp == slime_hp and slime.attack.damage == slime_damage,
		"DIFFICULTY: a slime in a Lv.1 dungeon on the 2nd difficulty: Lv.%d, %d HP, %d damage" % [slime_level, slime_hp, slime_damage])
	# 经验: 怪物表里的经验按怪物等级算, 再乘难度的倍率
	var expert_exp := roundi(CharacterDB.monster_exp(5, slime_level, player.level) * expert.exp)
	slime.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(2)
	_check(gained == [plain_exp, expert_exp] and expert_exp == roundi(roundi(CharacterDB.monster_exp(5, slime_level, player.level)) * expert.exp),
		"DIFFICULTY: the slime now gives the exp for its level times the difficulty's factor (%d)" % expert_exp)

	# 掉落率: DropDB.roll 的 bonus 把随机装备和固定掉落的概率都乘上去, 最大 1。同一个种子下倍率越大掉得越多, x4 把两个 25% 都顶成必掉
	DropDB._reset()
	DropDB._parse({
		"gear": {"chance": 1.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]},
		"monsters": [{"id": "t_quarter", "gear_chance": 0.25, "drops": [{"item": "slime_jelly", "chance": 0.25}]}],
	})
	DropDB._loaded = true
	var rng := RandomNumberGenerator.new()
	var totals := []
	for bonus in [0.5, 1.0, 4.0]:
		rng.seed = 20241203
		var n := 0
		for i in 200:
			n += DropDB.roll("t_quarter", 1, rng, bonus).size()
		totals.append(n)
	_check(totals[2] == 400 and totals[0] < totals[1] and totals[1] < 400,
		"DIFFICULTY: the drop bonus scales every chance, capped at 1 (stacks out of 200 rolls at x0.5 / x1 / x4: %s)" % str(totals))
	# 怪物死的时候带的是自己所在难度的倍率: drops x4 的地牢里每只史莱姆必掉 装备 + 果冻 两件
	var generous := GameData.DifficultyDef.new()
	generous.drops = 4.0
	await game.enter_dungeon(def, DungeonLayout.from_cells(CROSS, START, BOSS), generous)
	d = _dungeon(main)
	var room_monsters := await _monsters_with(main, "slime")
	var slimes: Array[Monster] = []
	for m in room_monsters:
		if m.def.id == "slime":
			slimes.append(m)
	var before := _ground(d.room.world).size()
	for m in slimes:
		m.drop_table = "t_quarter"
		m.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(3)
	_check(not slimes.is_empty() and _ground(d.room.world).size() == before + slimes.size() * 2,
		"DIFFICULTY: a monster's drops go through its dungeon's difficulty (%d slimes -> %d stacks on the ground)" % [slimes.size(), _ground(d.room.world).size()])
	DropDB._reset()
	DropDB.ensure_loaded()
	_check(DropDB.errors.is_empty(), "DIFFICULTY: the real drop config is back in place")

	# 最高一档: 等级和倍率同样来自配置
	var kdef := _make_dungeon("t3", "Lv3 Top", 3, 9, Vector2i(4, 4))
	await game.enter_dungeon(kdef, DungeonLayout.from_cells(CROSS, START, BOSS), king)
	var top := await _monsters_of_a_room(main)
	var top_ok := not top.is_empty()
	sample = ""
	for m in top:
		var s := _base_stats(m)
		top_ok = top_ok and m.level == kdef.monster_level(king) and m.max_hp == roundi(float(s.x) * (1.0 + Room.HP_PER_LEVEL * float(m.level - 1)) * king.hp)
		top_ok = top_ok and m.attack.damage == roundi(float(s.y) * (1.0 + Room.DAMAGE_PER_LEVEL * float(m.level - 1)) * king.damage)
		sample += "%s Lv.%d hp %d dmg %d; " % [m.display_name, m.level, m.max_hp, m.attack.damage]
	_check(top_ok, "DIFFICULTY: the same on the highest difficulty  [%s]" % sample)
	# 怪物表里的原数据没有被改: 现在重新生成一只, 还是表里的数值
	var fresh := MonsterDB.spawn("slime")
	var base_ok := fresh.max_hp == 30 and fresh.attack.damage == 6 and fresh.difficulty == null
	fresh.free()
	_check(base_ok, "DIFFICULTY: the monster table's own data is untouched")
	await _drop(main)

# ---------------------------------------------------------------- 大地图
## 哪一档难度能进(通关前一档才解锁, 按地牢分别记), 在大地图上怎么选(点地牢标记 / 区域 / 难度块 / 地牢行), 面板上显示什么
func _test_world_map() -> void:
	var main := await _spawn()
	var game := _game(main)
	var map := _world_map(main)
	var player := _player(main)
	var hud := main.get_node("HUD")
	var areas := WorldDB.areas()
	var first: GameData.AreaDef = areas[0]
	var other: GameData.AreaDef = areas[1]
	var target: GameData.DungeonDef = first.dungeons[1]
	var count := WorldDB.difficulty_count()

	# --- 解锁: 一开始只有第一档; 记录是"连续通关到第几档", 各个地牢各记各的
	_check(game.cleared.is_empty() and game.cleared_rank(target.id) == 0 and game.highest_cleared(target) == null, "UNLOCK: a dungeon starts uncleared")
	var open_ok := true
	for i in count:
		open_ok = open_ok and game.is_unlocked(target, WorldDB.difficulty(i)) == (i == 0)
	_check(open_ok and game.highest_unlocked(target) == WorldDB.difficulty(0), "UNLOCK: at first only the lowest difficulty can be entered")
	game.cleared[target.id] = 2
	open_ok = game.is_unlocked(target, WorldDB.difficulty(0)) and game.is_unlocked(target, WorldDB.difficulty(1)) and game.is_unlocked(target, WorldDB.difficulty(2))
	if count > 3:
		open_ok = open_ok and not game.is_unlocked(target, WorldDB.difficulty(3))
	_check(open_ok and game.highest_cleared(target) == WorldDB.difficulty(1) and game.highest_unlocked(target) == WorldDB.difficulty(2)
		and not game.is_unlocked(first.dungeons[0], WorldDB.difficulty(1)),
		"UNLOCK: cleared up to the 2nd difficulty -> the 3rd is open and the 4th is not, and only for that dungeon")
	game.cleared.clear()

	# --- 按 N 打开: 默认选第一个区域、它的第一个地牢、已经解锁的最高一档; 难度块除了第一档都锁着
	await _press("toggle_world_map")
	await _step(2)
	_check(map.is_open() and map.selected_area() == first and map.selected_dungeon() == first.dungeons[0] and map.selected_difficulty() == WorldDB.difficulty(0),
		"MAP: N opens it on the first area, its first dungeon, the lowest difficulty")
	# 头一回打开看的是世界地图(七个大陆围着城镇, 没有地牢的图片), 左上角那个回世界地图的按钮藏着
	_check(map.zoomed_area() == null and map._map.focus == null and not map.back_button().visible,
		"MAP: the first opening shows the world map - no continent zoomed, the back button hidden")
	var listed := false
	for child in hud._help.get_children():
		listed = listed or (child is Label and child.text.contains("N  ->"))
	_check(listed, "MAP: the town's help panel lists the N key")
	var chips_ok := map.chip(0) != null and map.chip(count - 1) != null and map.chip(count) == null
	for i in count:
		chips_ok = chips_ok and map.chip(i).locked == (i > 0) and map.chip(i).level == first.dungeons[0].monster_level(WorldDB.difficulty(i))
	_check(chips_ok, "MAP: one chip per difficulty, each showing its monster level; all but the lowest start locked")
	# 点锁着的难度: 选不过去, 红字写要先通关哪一档
	await _mouse_click(map.chip(1).get_global_rect().get_center())
	_check(map.selected_difficulty() == WorldDB.difficulty(0) and map.status_text() == "Locked  ·  clear %s first" % WorldDB.difficulty(0).display_name,
		"MAP: clicking a locked difficulty keeps the selection and says what to clear first")
	# 地图上点地牢标记 = 选中它(和它所在的区域); 点区域 = 选中它和它的第一个地牢。
	# 锁着的区域 / 地牢也选得中(为了看它还差什么, 见 _test_unlock), 所以"比人物等级高"要挑一个开着的、等级比人物高的地牢
	# 地牢的图片只在它所属大陆的大陆地图上: 点那块大陆放大过去, 再点图片 = 选中它(和它所在的大陆)。锁着的也选得中
	var far: GameData.DungeonDef = other.dungeons[other.dungeons.size() - 1]
	await _click_dungeon(map, far)
	_check(map.selected_area() == other and map.selected_dungeon() == far and map.selected_difficulty() == WorldDB.difficulty(0)
		and map.zoomed_area() == other and map._map.focus == other and map.back_button().visible and map.back_button().text == "World map",
		"MAP: clicking a continent zooms into its map; clicking a dungeon's picture on it selects the dungeon and its continent, locked or not")
	var high: GameData.DungeonDef = null   # 开着的、推荐等级比新人物高的第一个地牢
	for a in areas:
		for d in a.dungeons:
			if high == null and game.dungeon_unlocked(d) and d.level > player.level:
				high = d
	_check(high != null, "MAP: setup - the config has a dungeon that is open to a new character and above its level")
	if high != null:
		await _click_dungeon(map, high)
	_check(map.chip(0).too_high and map.status_text() == "Above your level  ·  you are Lv.%d" % player.level,
		"MAP: a dungeon above the character's level says so (its levels are red)")
	# 左上角的「世界地图」: 回到世界地图, 选中的不动。再点一块大陆 = 放大到它的大陆地图, 选中它和它的第一个地牢
	await _mouse_click(map.back_button().get_global_rect().get_center())
	await _step(1)
	_check(map.zoomed_area() == null and map._map.focus == null and not map.back_button().visible and map.selected_dungeon() == high,
		"MAP: the World map button returns to the world map and leaves the selection alone")
	await _mouse_click(map.area_center(first))
	await _step(1)
	_check(map.selected_area() == first and map.selected_dungeon() == high and map.chip(0).too_high and map.status_text() == "Above your level  ·  you are Lv.%d" % player.level
		and map.zoomed_area() == first and map._map.focus == first and map.back_button().visible,
		"MAP: clicking the continent the selected dungeon is on zooms into its map and keeps that dungeon selected")
	await _mouse_click(map.back_button().get_global_rect().get_center())
	await _step(1)
	await _mouse_click(map.area_center(other))
	await _step(1)
	_check(map.selected_area() == other and map.selected_dungeon() == other.dungeons[0] and map.zoomed_area() == other and map._map.focus == other,
		"MAP: clicking another continent selects it and its first dungeon")
	await _mouse_click(map.back_button().get_global_rect().get_center())
	await _step(1)
	await _mouse_click(map.area_center(first))
	await _step(1)
	_check(map.selected_area() == first and map.selected_dungeon() == first.dungeons[0] and not map.chip(0).too_high and map.status_text() == "",
		"MAP: ...and going back to the first continent selects it and its first dungeon")
	# 地牢行: 每个地牢一行, 通关过的写着最高的一档; N 关了再开, 选中的还在
	var rows_ok := map.row(first.dungeons.size() - 1) != null and map.row(first.dungeons.size()) == null and map.row(1).cleared == null
	game.cleared[target.id] = 1
	await _press("toggle_world_map")
	await _press("toggle_world_map")
	await _step(2)
	rows_ok = rows_ok and map.is_open() and map.selected_dungeon() == first.dungeons[0] and map.row(1).cleared == WorldDB.difficulty(0) and map.row(0).cleared == null
	_check(rows_ok, "MAP: one row per dungeon showing the highest difficulty cleared; N closed and reopened it with the selection kept")

	# --- 选好难度进去: 通关到第二档的地牢默认选第三档; 点能进的难度块换成第二档, Enter 进去
	game.cleared[target.id] = 2
	await _mouse_click(map.row(1).get_global_rect().get_center())
	_check(map.selected_dungeon() == target and map.selected_difficulty() == WorldDB.difficulty(2) and not map.chip(2).locked
		and (count <= 3 or map.chip(3).locked),
		"MAP: selecting a dungeon defaults to its highest unlocked difficulty; the one after stays locked")
	game.cleared[target.id] = 1   # 其实只通关过第一档: 这次去打第二档
	await _mouse_click(map.chip(1).get_global_rect().get_center())
	_check(map.selected_difficulty() == WorldDB.difficulty(1) and map.chip(1).selected and not map.chip(2).selected and map.chip(2).locked,
		"MAP: clicking an unlocked difficulty selects it")
	await _mouse_click(map.enter_button().get_global_rect().get_center())
	await _settle(main)
	var d := _dungeon(main)
	_check(not map.is_open() and d != null and d.def == target and d.difficulty == WorldDB.difficulty(1) and game.area == first,
		"MAP: Enter goes into the selected dungeon on the selected difficulty")

	# --- 通关记录按"这一趟进的难度"记: 第二档通关 -> 第三档解锁, 报一次; 同一档再通关, 记录不涨也不报
	var unlocked: Array[GameData.DifficultyDef] = []
	game.difficulty_unlocked.connect(func(_def: GameData.DungeonDef, diff: GameData.DifficultyDef) -> void: unlocked.append(diff))
	await _clear_boss_room(main)
	_check(game.cleared_rank(target.id) == 2 and unlocked == [WorldDB.difficulty(2)], "CLEAR: clearing the 2nd difficulty records it (cleared through the 2nd), unlocks the 3rd and announces it once")
	await _press("reset")
	await _settle(main)
	d = _dungeon(main)
	_check(d != null and d.difficulty == WorldDB.difficulty(1), "RETRY: R keeps the difficulty the run was on")
	await _clear_boss_room(main)
	_check(game.cleared_rank(target.id) == 2 and unlocked.size() == 1, "CLEAR: clearing the same difficulty again neither raises the record nor announces anything")
	# 最高一档通关: 记录停在最后一档, 后面没有可解锁的, 什么都不报
	game.cleared[target.id] = count - 1
	await game.enter_dungeon(target, null, WorldDB.difficulty(count - 1))
	await _settle(main)
	await _clear_boss_room(main)
	_check(game.cleared_rank(target.id) == count and game.highest_cleared(target) == WorldDB.difficulty(count - 1) and unlocked.size() == 1,
		"CLEAR: clearing the top difficulty fills the record and announces nothing")
	await _drop(main)

## 按几份解锁条件另算一遍现在满不满足: 人物到了里面最高的那个等级, 并且要通关的地牢每一个都通关过。
## cleared 是通关记录(地牢 id -> 通关到第几档)。测试里拿它和 Game 的查询比, 期望值不靠 Game 自己算
func _conditions_met(conds: Array, level: int, cleared: Dictionary) -> bool:
	var need := 0
	for u: GameData.UnlockDef in conds:
		if u == null:
			continue
		need = maxi(need, u.level)
		for id in u.cleared:
			if int(cleared.get(id, 0)) <= 0:
				return false
	return level >= need

## 状态从 before 变成 after(各是 [等级, 通关记录])的时候, 哪些区域 / 地牢是新开的: [区域, 地牢], 按配置里的顺序。
## 区域第一次开的算区域(它里面跟着一起开的地牢不单独算); 区域原来就开着、里面的地牢这时才开的算地牢
func _newly_opened(before: Array, after: Array) -> Array:
	var areas: Array[GameData.AreaDef] = []
	var dungeons: Array[GameData.DungeonDef] = []
	for a in WorldDB.areas():
		var was := _conditions_met([a.unlock], before[0], before[1])
		if not was and _conditions_met([a.unlock], after[0], after[1]):
			areas.append(a)
		elif was:
			for d in a.dungeons:
				if not _conditions_met([a.unlock, d.unlock], before[0], before[1]) and _conditions_met([a.unlock, d.unlock], after[0], after[1]):
					dungeons.append(d)
	return [areas, dungeons]

## d 要通关哪些地牢才开(它自己的条件和它所属区域的), 一路往前追到头(那些地牢自己要的也算): 地牢 id -> 1
func _prerequisites_of(d: GameData.DungeonDef) -> Dictionary:
	var result := {}
	var queue: Array[String] = []
	var owner := WorldDB.area_of(d.id)
	for u: GameData.UnlockDef in [owner.unlock, d.unlock]:
		if u != null:
			queue.append_array(u.cleared)
	while not queue.is_empty():
		var id: String = queue.pop_back()
		if result.has(id):
			continue
		result[id] = 1
		var next := WorldDB.dungeon(id)
		var o := WorldDB.area_of(id)
		for u: GameData.UnlockDef in [o.unlock, next.unlock]:
			if u != null:
				queue.append_array(u.cleared)
	return result

## FX 层里有没有一行字里带着 part 的飘字
func _floating_with(main: Node2D, part: String) -> bool:
	for f in main.get_node("FX").get_children():
		if f is FloatingText and (f as FloatingText).text.contains(part):
			return true
	return false

# ---------------------------------------------------------------- 区域 / 地牢的解锁
## 哪些区域 / 地牢开得开(到了等级、通关了前面的地牢)和配置里的条件一致; 升级 / 通关之后开了的报一声(头顶飘字);
## 锁着的地牢进不去(大地图上的 Enter、直接调 enter_dungeon); 大地图上锁着的样子和写着的原因(英文 / 中文);
## 通往锁着区域的门; 存档不用多存、读档回来不重报
func _test_unlock() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var map := _world_map(main)
	var areas := WorldDB.areas()
	var first: GameData.AreaDef = areas[0]
	var normal := WorldDB.difficulty(0)
	var top := CharacterDB.max_level()
	var everyone := {}   # 每个地牢都通关过的记录
	for a in areas:
		for d in a.dungeons:
			everyone[d.id] = 1
	# 解锁条件里的任务(quests)那一段在任务 / 成就的测试里考(_test_quests_unlock): 这里先把它们都算完成了, 只看等级和通关
	for a in areas:
		for u: GameData.UnlockDef in [a.unlock]:
			if u != null:
				for id in u.quests:
					player.quests.done[id] = 1
		for d in a.dungeons:
			if d.unlock != null:
				for id in d.unlock.quests:
					player.quests.done[id] = 1

	# --- 规则: 几种状态下 Game 说开没开, 和按配置里的条件另算的一致。
	#     新人物有锁着的; 满级 + 全通关的全开着; 1 级就算全通关了, 按等级锁的还锁着
	var audit := func(level: int, cleared: Dictionary) -> Dictionary:   # 数出锁着的区域 / 地牢各几个, 并记下和另算的是不是一致
		player.level = level
		game.cleared = cleared.duplicate()
		var result := {"areas": 0, "dungeons": 0, "same": true}
		for a in areas:
			var open := game.area_unlocked(a)
			result["same"] = result["same"] and open == _conditions_met([a.unlock], level, cleared)
			result["areas"] += 0 if open else 1
			for d in a.dungeons:
				open = game.dungeon_unlocked(d)
				result["same"] = result["same"] and open == _conditions_met([a.unlock, d.unlock], level, cleared)
				result["dungeons"] += 0 if open else 1
		return result
	var half := {}   # 排在双数的地牢都通关过(通关到最高一档)
	var n := 0
	for a in areas:
		for d in a.dungeons:
			n += 1
			if n % 2 == 0:
				half[d.id] = WorldDB.difficulty_count()
	var fresh: Dictionary = audit.call(1, {})
	var half_way: Dictionary = audit.call(top / 2, half)
	var all_open: Dictionary = audit.call(top, everyone)
	var low_clear: Dictionary = audit.call(1, everyone)
	_check(fresh["same"] and half_way["same"] and all_open["same"] and low_clear["same"],
		"UNLOCK: a new character, half cleared at Lv.%d, everything cleared at max level, level 1 with everything cleared: Game agrees with the conditions in the config" % (top / 2))
	_check(fresh["areas"] > 0 and fresh["dungeons"] > 0 and all_open["areas"] == 0 and all_open["dungeons"] == 0,
		"UNLOCK: a new character finds %d locked regions and %d locked dungeons; at max level with everything cleared they are all open" % [fresh["areas"], fresh["dungeons"]])
	_check(low_clear["dungeons"] > 0, "UNLOCK: clearing everything at level 1 still leaves the dungeons locked by level locked (%d)" % low_clear["dungeons"])

	# --- 还差什么: 地牢自己的条件和它所属区域的合起来; 等级已经够了的写 0, 通关过了的不列
	player.level = 1
	game.cleared = {}
	var both: GameData.DungeonDef = null   # 自己的条件里既要等级又要通关别的地牢的地牢
	for a in areas:
		for d in a.dungeons:
			if both == null and d.unlock != null and d.unlock.level > 0 and not d.unlock.cleared.is_empty():
				both = d
	_check(both != null, "UNLOCK: setup - the config has a dungeon that needs both a level and a cleared dungeon")
	if both == null:
		await _drop(main)
		return
	var owner: GameData.AreaDef = WorldDB.area_of(both.id)
	var state: Dictionary = game.unlock_state(both)
	var wants: Array[String] = []
	for u: GameData.UnlockDef in [owner.unlock, both.unlock]:
		if u != null:
			for id in u.cleared:
				if not wants.has(id):
					wants.append(id)
	var missing_ok := (state["missing"] as Array).size() == wants.size()
	for i in wants.size():
		missing_ok = missing_ok and (state["missing"] as Array)[i] == WorldDB.dungeon(wants[i])
	_check(not state["ok"] and state["level"] == maxi(_unlock_level(owner.unlock), _unlock_level(both.unlock)) and missing_ok,
		"UNLOCK: unlock_state lists the level still needed and the dungeons still to clear (the dungeon's own and its region's together)")
	var plain: Dictionary = game.unlock_state(WorldDB.dungeon("forest_trail"))
	_check(plain["ok"] and plain["level"] == 0 and (plain["missing"] as Array).is_empty() and game.unlock_state(_test_dungeon_def())["ok"],
		"UNLOCK: a dungeon without conditions - in the config or not - has nothing left to ask for")
	var none: Dictionary = game.unlock_state(null)
	_check(none.has("ok") and not none["ok"] and none.has("level") and none["level"] == 0, "UNLOCK: no dungeon at all is never open, and asks for nothing")
	player.level = top
	game.cleared = {}
	var level_met: Dictionary = game.unlock_state(both)
	game.cleared = {wants[0]: 1}
	var partial: Dictionary = game.unlock_state(both)
	player.level = 1
	game.cleared = {}
	_check(level_met["level"] == 0 and (level_met["missing"] as Array).size() == wants.size() and not level_met["ok"]
		and (partial["missing"] as Array).size() == maxi(wants.size() - 1, 0) and partial["ok"] == (wants.size() <= 1),
		"UNLOCK: a level that is reached is no longer listed, a dungeon that was cleared drops off the list")

	# --- 升级开出东西: 到了第一个有等级条件的等级, 新开的区域 / 地牢报上去(unlocks_announced), 头顶飘字; 再升一级什么都没开就不报
	var lift := 0   # 最小的 > 1 的等级条件
	for a in areas:
		if a.unlock != null and a.unlock.level > 1:
			lift = mini(lift, a.unlock.level) if lift > 0 else a.unlock.level
		for d in a.dungeons:
			if d.unlock != null and d.unlock.level > 1:
				lift = mini(lift, d.unlock.level) if lift > 0 else d.unlock.level
	_check(lift > 1, "UNLOCK: setup - the test data locks something by a level above 1 (Lv.%d)" % lift)
	# 这一段不手动对快照(直接改等级 / 通关记录不会重算): 第一次升级靠的是开局记下的那一份——一直开着的那几个不算"刚开的"
	player.level = lift - 1
	game.cleared = {}
	var announced: Array = []   # 每一回的 [新开的区域, 新开的地牢]
	game.unlocks_announced.connect(func(a: Array, d: Array) -> void: announced.append([a, d]))
	player.gain_exp(CharacterDB.exp_to_next(lift - 1))
	await _step(2)
	var want: Array = _newly_opened([lift - 1, {}], [lift, {}])
	_check(player.level == lift and announced.size() == 1 and announced[0][0] == want[0] and announced[0][1] == want[1]
		and (not (want[0] as Array).is_empty() or not (want[1] as Array).is_empty()),
		"UNLOCK: the level-up that reaches a locked region / dungeon announces exactly what opened: a region opening for the first time, and dungeons opening in regions that were already open  [%d regions / %d dungeons]"
		% [(want[0] as Array).size(), (want[1] as Array).size()])
	var floated := _floating(main, "LEVEL UP!  Lv.%d" % lift)
	for a in want[0]:
		floated = floated and _floating(main, "%s unlocked" % (a as GameData.AreaDef).display_name)
	for d in want[1]:
		floated = floated and _floating(main, "%s unlocked" % (d as GameData.DungeonDef).display_name)
	# 排布: 升级那一句在最下面(-142), 解锁的报信从它上面一行起(-170): 谁先飘出来的都这样排
	var lift_line := _floating_node(main, "LEVEL UP!  Lv.%d" % lift)
	var first_line: FloatingText = null
	if not (want[0] as Array).is_empty():
		first_line = _floating_node(main, "%s unlocked" % (want[0][0] as GameData.AreaDef).display_name)
	elif not (want[1] as Array).is_empty():
		first_line = _floating_node(main, "%s unlocked" % (want[1][0] as GameData.DungeonDef).display_name)
	var ordered := lift_line != null and first_line != null and is_equal_approx(lift_line.position.y - first_line.position.y, 28.0)
	_check(floated and ordered, "UNLOCK: what opened is announced above the player's head, each by name, next to the level-up text - the level-up line lowest, the unlocked names from one line above it")
	player.gain_exp(CharacterDB.exp_to_next(lift))
	await _step(2)
	var quiet: Array = _newly_opened([lift, {}], [lift + 1, {}])
	var quiet_count: int = 0 if (quiet[0] as Array).is_empty() and (quiet[1] as Array).is_empty() else 1
	_check(player.level == lift + 1 and announced.size() == 1 + quiet_count, "UNLOCK: a level-up that opens nothing announces nothing (one more level here opens %d things)" % [quiet_count])
	# 区域靠等级开的: 升到它的等级, 报的是区域自己, 它里面跟着一起开的地牢不单独报(也不飘字)
	var region_lift := 0   # 区域的等级条件里最小的那个(> 1)
	for a in areas:
		if a.unlock != null and a.unlock.level > 1:
			region_lift = mini(region_lift, a.unlock.level) if region_lift > 0 else a.unlock.level
	_check(region_lift > 1, "UNLOCK: setup - the test data locks a region by a level above 1 (Lv.%d)" % region_lift)
	player.level = region_lift - 1
	game.cleared = {}
	game._rescan_unlocks()
	var told := announced.size()   # 这之前报过几回
	player.gain_exp(CharacterDB.exp_to_next(region_lift - 1))
	await _step(2)
	want = _newly_opened([region_lift - 1, {}], [region_lift, {}])
	_check(player.level == region_lift and not (want[0] as Array).is_empty() and announced.size() == told + 1 and announced[told][0] == want[0] and announced[told][1] == want[1],
		"UNLOCK: the level-up that reaches a locked region's level announces the region itself and nothing else  [%d regions / %d dungeons]" % [(want[0] as Array).size(), (want[1] as Array).size()])
	floated = not (want[0] as Array).is_empty()
	for a in want[0]:
		var opened: GameData.AreaDef = a
		floated = floated and _floating(main, "%s unlocked" % opened.display_name)
		for d in opened.dungeons:
			if game.dungeon_unlocked(d):
				floated = floated and not _floating(main, "%s unlocked" % d.display_name)
	_check(floated, "UNLOCK: the region's name floats above the player's head; the dungeons that opened with it are not announced on their own")

	# --- 通关开出东西: 等级够了(满级), 通关了被别的条件等着的那一个地牢 -> 等着它的开了, 报一声; 同一个再通关一次不报
	player.level = top
	game.cleared = {}
	game._rescan_unlocks()
	var feeder: GameData.DungeonDef = null   # 被别的解锁条件指着的地牢
	for a in areas:
		for u: GameData.UnlockDef in [a.unlock]:
			if feeder == null and u != null and not u.cleared.is_empty():
				feeder = WorldDB.dungeon(u.cleared[0])
		for d in a.dungeons:
			if feeder == null and d.unlock != null and not d.unlock.cleared.is_empty():
				feeder = WorldDB.dungeon(d.unlock.cleared[0])
	_check(feeder != null and game.dungeon_unlocked(feeder), "UNLOCK: setup - a dungeon that other unlock conditions wait for is itself open at max level")
	if feeder == null:
		await _drop(main)
		return
	var count := announced.size()
	await game.enter_dungeon(feeder, DungeonLayout.from_cells(SINGLE, START, START), normal)
	await _step(2)
	_pacify(main)
	_kill_all(main)
	await _step(5)
	want = _newly_opened([top, {}], [top, {feeder.id: 1}])
	_check(game.cleared_rank(feeder.id) == 1 and announced.size() == count + 1 and announced[count][0] == want[0] and announced[count][1] == want[1],
		"UNLOCK: clearing the dungeon others wait for opens them and announces exactly those (%d regions / %d dungeons); ones that still wait for something else are not"
		% [(want[0] as Array).size(), (want[1] as Array).size()])
	floated = not (want[1] as Array).is_empty()
	for d in want[1]:
		floated = floated and _floating(main, "%s unlocked" % (d as GameData.DungeonDef).display_name)
	_check(floated, "UNLOCK: a dungeon that opened is announced above the player's head")
	count = announced.size()
	await _press("reset")
	await _settle(main)
	await _clear_boss_room(main)
	_check(game.cleared_rank(feeder.id) == 1 and announced.size() == count, "UNLOCK: clearing the same dungeon again announces nothing")
	# 区域靠通关开的(等级早就够了): 它往前要的地牢都当作通关过了, 只把最后那一个真的打一遍 -> 区域开了, 报的是区域;
	# 跟着区域一起开的地牢不单独报, 区域里还在等别的地牢的不报
	var late: GameData.AreaDef = null   # 第一个"要通关别的地牢才开"的区域
	for a in areas:
		if late == null and a.unlock != null and not a.unlock.cleared.is_empty():
			late = a
	_check(late != null, "UNLOCK: setup - the test data has a region that waits for a cleared dungeon")
	if late != null:
		var last: GameData.DungeonDef = WorldDB.dungeon(late.unlock.cleared[0])
		var pretend := _prerequisites_of(last)
		player.level = top
		game.cleared = pretend.duplicate()
		game._rescan_unlocks()
		count = announced.size()
		var entered_ok: bool = await game.enter_dungeon(last, DungeonLayout.from_cells(SINGLE, START, START), normal)
		await _step(2)
		_pacify(main)
		_kill_all(main)
		await _step(5)
		var after: Dictionary = pretend.duplicate()
		after[last.id] = 1
		want = _newly_opened([top, pretend], [top, after])
		var named: Array = []
		for a in want[0]:
			named.append((a as GameData.AreaDef).id)
		_check(entered_ok and game.cleared_rank(last.id) == 1 and announced.size() == count + 1 and announced[count][0] == want[0] and announced[count][1] == want[1]
			and (want[0] as Array).has(late) and not game.dungeon_unlocked(WorldDB.dungeon(late.dungeons[1].id) if late.dungeons.size() > 1 else last),
			"UNLOCK: clearing the dungeon a region waits for opens that region and announces it [%s]; dungeons opening with it are not announced on their own, and ones still waiting for their own cleared dungeon stay locked"
			% str(named))
		floated = _floating(main, "%s unlocked" % late.display_name)
		for d in late.dungeons:
			if game.dungeon_unlocked(d):
				floated = floated and not _floating(main, "%s unlocked" % d.display_name)
		_check(floated, "UNLOCK: the region's name floats above the player's head, the dungeons that opened with it do not")

	# --- 锁着的地牢进不去: 直接调 enter_dungeon 也不进; 测试里自己拼的、不在配置里的地牢没有条件, 照旧能进
	await game.enter_town()
	await _settle(main)
	player.level = 1
	game.cleared = {}
	var shut: GameData.DungeonDef = null
	for a in areas:
		for d in a.dungeons:
			if shut == null and not game.dungeon_unlocked(d):
				shut = d
	var last_entered := game.current_dungeon
	var refused: bool = await game.enter_dungeon(shut, DungeonLayout.from_cells(SINGLE, START, START), normal)
	_check(shut != null and not refused and game.place is PlaceMap and not game.transitioning and game.current_dungeon == last_entered,
		"UNLOCK: enter_dungeon refuses a locked dungeon even when called directly: nothing happens (still the last dungeon entered)")
	var own: bool = await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START), normal)
	_check(own and game.place is Dungeon, "UNLOCK: a dungeon of the test's own (not in the config) has no conditions and can be entered")
	await game.enter_town()
	await _settle(main)

	# --- 大地图(新人物): 开在第一个区域的第一个地牢上(测试数据里它不锁着); 地牢列表里锁着的行是灰的
	player.level = 1
	game.cleared = {}
	await _press("toggle_world_map")
	await _step(2)
	var rows_ok := map.is_open() and not map.dungeon_locked() and not map.enter_button().disabled and map.selected_dungeon() == first.dungeons[0]
	var greyed := 0
	for i in first.dungeons.size():
		rows_ok = rows_ok and map.row(i).locked == (not game.dungeon_unlocked(first.dungeons[i]))
		greyed += 1 if map.row(i).locked else 0
	_check(rows_ok and greyed > 0 and greyed < first.dungeons.size(), "MAP: the map opens on an unlocked dungeon; each row of the list shows whether its dungeon is still locked (%d of %d are)" % [greyed, first.dungeons.size()])
	# 只差等级的地牢: 点标记选得中, Enter 是灰的, 难度块全锁着, 面板下面一直红字写着要到几级(不是闪一下的); 直接调 _on_enter 也不进
	var by_level: GameData.DungeonDef = null
	for a in areas:
		for d in a.dungeons:
			var st: Dictionary = game.unlock_state(d)
			if by_level == null and not st["ok"] and st["level"] > 0 and (st["missing"] as Array).is_empty():
				by_level = d
	_check(by_level != null, "MAP: setup - at level 1 the config has a dungeon that only lacks a level")
	if by_level == null:
		await _drop(main)
		return
	var reason := "Locked  ·  reach Lv.%d" % game.unlock_state(by_level)["level"]
	await _click_dungeon(map, by_level)
	_check(map.selected_dungeon() == by_level and map.selected_area() == WorldDB.area_of(by_level.id) and map.dungeon_locked()
		and map.enter_button().disabled and map.status_text() == reason,
		"MAP: clicking a locked dungeon's picture selects it, Enter is disabled and the panel says what level it needs  [%s]" % map.status_text())
	var chips_locked := true
	for i in WorldDB.difficulty_count():
		chips_locked = chips_locked and map.chip(i).locked and not map.chip(i).selected
	_check(chips_locked, "MAP: every difficulty chip is locked while the dungeon itself is locked")
	await _step(200)   # 不是闪一下就换回去的提示: 过了闪的时间还在
	_check(map.status_text() == reason, "MAP: the reason stays (it is not a message that fades)")
	map._on_enter()
	_check(map.is_open() and game.place is PlaceMap and not game.transitioning, "MAP: Enter on a locked dungeon does nothing, even called directly")
	await _mouse_click(map.chip(1).get_global_rect().get_center())   # 难度上也没解锁的第二档: 写的是地牢的原因, 不是"先通关普通"
	_check(map.status_text() == reason, "MAP: clicking a difficulty chip of a locked dungeon repeats the dungeon's reason  [%s]" % map.status_text())
	# 锁着的区域(大陆)也点得中: 回到世界地图点它, 放大到它的大陆地图, 选中它的第一个地牢(跟着区域一起锁着)
	var shut_region: GameData.AreaDef = null
	for a in areas:
		if shut_region == null and not game.area_unlocked(a):
			shut_region = a
	if map.zoomed_area() != null:
		await _mouse_click(map.back_button().get_global_rect().get_center())
		await _step(1)
	await _mouse_click(map.area_center(shut_region))
	await _step(1)
	_check(shut_region != null and map.zoomed_area() == shut_region and map.selected_area() == shut_region and map.selected_dungeon() == shut_region.dungeons[0]
		and map.dungeon_locked() and map.row(0).locked,
		"MAP: a locked region can be selected too, zooming into its map on its first dungeon (which is locked with it)")
	# 两样都差的地牢: 在大陆地图上点它的图片选中它, 地牢列表跟着滚到它那一行(一个大陆 8 个地牢, 列表一次只露 4 行);
	# 列表里露着的另一行点得中(换成那个地牢), 再点它那一行 -> 等级和要通关的地牢都写出来
	var k := owner.dungeons.find(both)
	await _click_dungeon(map, both)
	var list: Rect2 = map._rows_scroll.get_global_rect()
	_check(k >= 0 and map.selected_dungeon() == both and list.encloses(map.row(k).get_global_rect())
		and (k < WorldMapUI.ROWS_SHOWN or map._rows_scroll.scroll_vertical > 0),
		"MAP: picking a dungeon whose row is below the rows on show scrolls the list to it  [row %d, scroll %d]" % [k, map._rows_scroll.scroll_vertical])
	var neighbour: int = maxi(k - 1, 0)
	if neighbour == k:
		neighbour = mini(k + 1, owner.dungeons.size() - 1)
	await _mouse_click(map.row(neighbour).get_global_rect().get_center())
	await _step(1)
	_check(neighbour != k and map.selected_dungeon() == owner.dungeons[neighbour] and list.encloses(map.row(k).get_global_rect()),
		"MAP: a row that is on show can still be clicked, and the list stays where it is")
	await _mouse_click(map.row(k).get_global_rect().get_center())
	await _step(1)
	var names: PackedStringArray = []
	for d in game.unlock_state(both)["missing"]:
		names.append((d as GameData.DungeonDef).display_name)
	_check(k >= 0 and map.selected_dungeon() == both and map.row(k).locked and map.enter_button().disabled
		and map.status_text() == "Locked  ·  reach Lv.%d  ·  clear %s first" % [game.unlock_state(both)["level"], ", ".join(names)],
		"MAP: clicking the row of a dungeon that needs both a level and a cleared dungeon says so  [%s]" % map.status_text())
	# 中文: 同一句原因跟着语言走
	I18n.set_locale("zh_CN")
	await _step(2)
	var names_zh: PackedStringArray = []
	for d in game.unlock_state(both)["missing"]:
		names_zh.append(I18n.t((d as GameData.DungeonDef).display_name))
	_check(map.status_text() == "没解锁  ·  需要达到 Lv.%d  ·  先通关「%s」" % [game.unlock_state(both)["level"], ", ".join(names_zh)],
		"MAP: in Chinese the reason reads the same way  [%s]" % map.status_text())
	await _click_dungeon(map, by_level)
	_check(map.status_text() == "没解锁  ·  需要达到 Lv.%d" % game.unlock_state(by_level)["level"] and map.back_button().text == "世界地图",
		"MAP: in Chinese the level-only reason and the back button too  [%s]" % map.back_button().text)
	I18n.set_locale("en")
	await _step(2)
	_check(map.status_text() == reason, "MAP: back in English the reason follows")

	# --- 等级够了(满级, 什么都没通关过): 只差等级的开了(Enter 能用, 难度块回到各档自己的锁); 只差通关的写着要先通关谁
	await _press("toggle_world_map")
	player.level = top
	await _press("toggle_world_map")
	await _step(2)
	_check(map.zoomed_area() == WorldDB.area_of(by_level.id), "MAP: N reopens the map on the continent that was zoomed")
	await _click_dungeon(map, by_level)
	_check(not map.dungeon_locked() and not map.enter_button().disabled and not map.chip(0).locked and map.chip(1).locked
		and not map.status_text().begins_with("Locked"),
		"MAP: the dungeon that only needed a level is open now: Enter works and the difficulties are back to their own locks  [%s]" % map.status_text())
	var by_clear: GameData.DungeonDef = null   # 等级已经够了、只差通关别的地牢
	for a in areas:
		for d in a.dungeons:
			var st: Dictionary = game.unlock_state(d)
			if by_clear == null and not st["ok"] and st["level"] == 0 and not (st["missing"] as Array).is_empty():
				by_clear = d
	_check(by_clear != null, "MAP: setup - at max level with nothing cleared the config has a dungeon that only lacks a cleared dungeon")
	if by_clear == null:
		await _drop(main)
		return
	await _click_dungeon(map, by_clear)
	var owes: PackedStringArray = []
	for d in game.unlock_state(by_clear)["missing"]:
		owes.append((d as GameData.DungeonDef).display_name)
	_check(map.dungeon_locked() and map.enter_button().disabled and map.status_text() == "Locked  ·  clear %s first" % ", ".join(owes),
		"MAP: a dungeon whose level is reached but that waits for a cleared dungeon names only that dungeon  [%s]" % map.status_text())
	# 通关了它等的地牢之后(等级早就够了): 这一行不再是灰的, Enter 能用, 点进去就是它
	game.cleared = {}
	for d in game.unlock_state(by_clear)["missing"]:
		game.cleared[(d as GameData.DungeonDef).id] = 1
	await _press("toggle_world_map")
	await _press("toggle_world_map")
	await _step(2)
	var k2: int = WorldDB.area_of(by_clear.id).dungeons.find(by_clear)
	_check(map.selected_dungeon() == by_clear and not map.dungeon_locked() and not map.row(k2).locked and not map.enter_button().disabled
		and not map.status_text().begins_with("Locked"), "MAP: once the dungeon it waits for is cleared it is open too, and its row is no longer greyed")
	await _mouse_click(map.enter_button().get_global_rect().get_center())
	await _settle(main)
	_check(game.place is Dungeon and (game.place as Dungeon).def == by_clear, "MAP: Enter now goes into the dungeon that was locked")
	await game.enter_town()
	await _settle(main)

	# --- 城镇里通往锁着区域的门: 照样打开大地图并选中那个区域(看得到它为什么锁着)
	player.level = 1
	game.cleared = {}
	var town := game.place as PlaceMap
	var shut_area: GameData.AreaDef = null
	for a in areas:
		if shut_area == null and not game.area_unlocked(a):
			shut_area = a
	_check(shut_area != null and _district_of_gate(town, shut_area.id) != null, "GATE: setup - at level 1 the config has a locked region, with a gate in town")
	if shut_area != null and _district_of_gate(town, shut_area.id) != null:
		var district := _district_of_gate(town, shut_area.id)
		town.jump_to(district.cell)
		await _step(2)
		var entered: bool = await _walk_into_portal(main, district.portals[0])
		_check(entered and map.is_open() and map.selected_area() == shut_area and map.zoomed_area() == shut_area and map.dungeon_locked() and map.enter_button().disabled
			and map.status_text().begins_with("Locked"),
			"GATE: walking into the gate of a locked region opens the map zoomed into that continent, on its first dungeon, locked with the reason below")
		await _press("ui_cancel")
	else:
		await _press("toggle_world_map")   # 大地图还开着: 关掉, 后面的段落从城镇里开始

	# --- 存档: 开没开不用多存(等级和通关记录本来就在存档里); 读档回来开着的还开着, 也不算"刚开的"(不飘字)
	player.level = lift
	game.cleared = {feeder.id: 1}
	game.save_game()
	var keys: Array = game.progress().keys()
	keys.sort()
	_check(keys == ["cleared", "created", "player", "saved", "version"], "UNLOCK SAVE: the save holds nothing extra for unlocks (the level and the clear record already say it)  %s" % str(keys))
	await _drop(main)
	main = await _spawn_saved()
	game = _game(main)
	player = _player(main)
	await _step(3)
	var restored := player.level == lift and game.cleared_rank(feeder.id) == 1
	for a in areas:
		restored = restored and game.area_unlocked(a) == _conditions_met([a.unlock], lift, {feeder.id: 1})
		for d in a.dungeons:
			restored = restored and game.dungeon_unlocked(d) == _conditions_met([a.unlock, d.unlock], lift, {feeder.id: 1})
	_check(restored and not _floating_with(main, "unlocked"), "UNLOCK SAVE: after loading the save the same regions / dungeons are open, and nothing is announced as newly opened")
	await _drop(main)

# ---------------------------------------------------------------- 大陆地图
## 大地图的两层(任务 47): 世界地图上只有七块大陆(没有地牢的图片), 点一块放大成它的大陆地图——每个地牢一张图片摆在配置的 map_at 上,
## 左上角的「世界地图」回到世界地图; 关了再开还看着那个大陆, 回到世界地图再关就还是世界地图; 换语言按钮 / 提示 / 面板跟着换;
## 地牢列表跟着选中的行滚动(一个大陆 8 个地牢, 一次只露 4 行); 结算画面上开的也是放大着的那个大陆
func _test_continent_map() -> void:
	var main := await _spawn()
	var game := _game(main)
	var map := _world_map(main)
	var view: MapView = map._map
	var areas := WorldDB.areas()
	var first: GameData.AreaDef = areas[0]
	var last: int = first.dungeons.size() - 1

	# --- 头一回打开: 世界地图。每块大陆在自己的位置上点得中; 没有一张地牢的图片; 地牢"标记" = 它所在大陆陆地的中心; 点海面什么都不发生
	await _press("toggle_world_map")
	await _step(2)
	# 地图那一块: 宽是定死的 728, 高跟着右边的面板(至少 420, 面板更高就更高)。下面量的位置都按它现在的大小算
	var origin: Vector2 = view.get_global_rect().position
	var size: Vector2 = view.size
	var world_ok := map.is_open() and map.zoomed_area() == null and view.focus == null and not map.back_button().visible and view.size.is_equal_approx(size)
	for a in areas:
		world_ok = world_ok and view._area_at(Vector2(a.at.x * size.x, a.at.y * size.y)) == a and view.center_of(a) == Vector2(a.at.x * size.x, a.at.y * size.y)
		for d in a.dungeons:
			world_ok = world_ok and view._dungeon_at(Vector2(d.map_at.x * size.x, d.map_at.y * size.y)) == null and map.marker_center(d) == origin + view.center_of(a)
	_check(world_ok and is_equal_approx(size.x, WorldMapUI.MAP_SIZE.x) and size.y >= WorldMapUI.MAP_SIZE.y,
		"MAP: the first opening shows the world map - every continent clickable where the config puts it, no dungeon picture anywhere, a dungeon's marker being only its continent's centre  [map %s]" % str(size))
	await _mouse_click(origin + Vector2(6.0, size.y - 6.0))
	await _step(1)
	_check(map.is_open() and map.zoomed_area() == null and map.selected_dungeon() == first.dungeons[0], "MAP: clicking the sea changes nothing")

	# --- 点一块大陆: 放大到它的大陆地图, 选中它和它的第一个地牢。世界地图上那个位置本来是第 4 个地牢的图片该在的地方, 点下去也只是放大
	await _mouse_click(map.marker_center(first.dungeons[3]))
	await _step(1)
	_check(map.zoomed_area() == first and view.focus == first and map.back_button().visible and map.selected_area() == first and map.selected_dungeon() == first.dungeons[0],
		"MAP: clicking a continent zooms into its map on its first dungeon")
	# 大陆地图上: 每个地牢的图片在配置的 map_at 上、点得中; 大陆点不中了(这张地图上没有陆地); 回世界地图的按钮占着左上角
	var cards_ok := size.is_equal_approx(view.size)
	for a in areas:
		cards_ok = cards_ok and view._area_at(Vector2(a.at.x * size.x, a.at.y * size.y)) == null
	for d in first.dungeons:
		var local := Vector2(d.map_at.x * size.x, d.map_at.y * size.y)
		cards_ok = cards_ok and view.marker_of(d) == local and view._dungeon_at(local) == d and map.marker_center(d) == origin + local
		cards_ok = cards_ok and view.card_rect(d) == Rect2(local - MapView.CARD * 0.5, MapView.CARD) and Rect2(Vector2.ZERO, size).encloses(view.card_rect(d))
		cards_ok = cards_ok and not view.card_rect(d).intersects(map.back_button().get_rect())
	_check(cards_ok, "MAP: zooming leaves the map its size; on a continent's map every dungeon's picture sits where the config puts it and can be clicked, none of them over the back button; no continent can be clicked any more")
	var back: Rect2 = map.back_button().get_global_rect()
	_check(map.back_button().get_parent() == view and back.position.x - origin.x < 20.0 and back.position.y - origin.y < 20.0 and back.end.x < origin.x + 120.0 and back.end.y < origin.y + 50.0,
		"MAP: the World map button sits in the map's top-left corner")
	# 鼠标停在图片上: 描白框(记在 _hover_dungeon 上), 不选中; 挪开就没有了
	await _mouse_move(map.marker_center(first.dungeons[2]))
	await _step(1)
	_check(view._hover_dungeon == first.dungeons[2] and map.selected_dungeon() == first.dungeons[0], "MAP: hovering a picture highlights it without selecting it")
	await _mouse_move(origin + Vector2(4.0, size.y - 4.0))
	await _step(1)
	_check(view._hover_dungeon == null and view._hover_area == null, "MAP: moving off the pictures clears the highlight")

	# --- 关了再开: 还看着那个大陆, 选中的还在; Esc 关
	await _press("ui_cancel")
	await _step(1)
	_check(not map.is_open() and map.zoomed_area() == first, "MAP: Esc closes the map, remembering which continent was zoomed")
	await _press("toggle_world_map")
	await _step(2)
	_check(map.is_open() and map.zoomed_area() == first and view.focus == first and map.selected_dungeon() == first.dungeons[0] and map.back_button().visible,
		"MAP: reopening shows that continent's map again, selection kept, the back button on show")
	# 回到世界地图再关: 再打开是世界地图
	await _mouse_click(map.back_button().get_global_rect().get_center())
	await _step(1)
	await _press("toggle_world_map")
	await _step(1)
	_check(not map.is_open() and map.zoomed_area() == null, "MAP: closed on the world map")
	await _press("toggle_world_map")
	await _step(2)
	_check(map.is_open() and map.zoomed_area() == null and not map.back_button().visible and map.selected_dungeon() == first.dungeons[0],
		"MAP: ...it reopens on the world map, the selection still kept")

	# --- 地牢列表跟着选中的行滚动: 选最后一个滚到底, 选第一个滚回顶上, 已经露着的行不动
	await _mouse_click(map.area_center(first))
	await _step(1)
	var list := func() -> Rect2: return map._rows_scroll.get_global_rect()   # 每次现取: 窗口的位置跟着它自己的高度变
	var window_height := view.size.y
	await _mouse_click(map.marker_center(first.dungeons[last]))
	await _step(2)
	_check(map.selected_dungeon() == first.dungeons[last] and map._rows_scroll.scroll_vertical > 0 and list.call().encloses(map.row(last).get_global_rect())
		and not list.call().encloses(map.row(0).get_global_rect()),
		"MAP: selecting the last dungeon of a continent scrolls its list down to that row  [scroll %d]" % map._rows_scroll.scroll_vertical)
	# 往回选一个只差一点露不出的(第 3 行): 列表往上退到正好露出它, 不是退到顶上
	await _mouse_click(map.marker_center(first.dungeons[2]))
	await _step(2)
	_check(map.selected_dungeon() == first.dungeons[2] and map._rows_scroll.scroll_vertical == int((DungeonRow.HEIGHT + WorldMapUI.ROW_GAP) * 2.0)
		and list.call().encloses(map.row(2).get_global_rect()) and list.call().encloses(map.row(5).get_global_rect())
		and not list.call().encloses(map.row(1).get_global_rect()) and not list.call().encloses(map.row(6).get_global_rect()),
		"MAP: selecting a dungeon just above the rows on show scrolls the list up just far enough to show its row, not to the top  [scroll %d]" % map._rows_scroll.scroll_vertical)
	await _mouse_click(map.marker_center(first.dungeons[0]))
	await _step(2)
	_check(map.selected_dungeon() == first.dungeons[0] and map._rows_scroll.scroll_vertical == 0 and list.call().encloses(map.row(0).get_global_rect()),
		"MAP: selecting the first scrolls back to the top")
	await _mouse_click(map.marker_center(first.dungeons[5]))
	await _step(2)
	var scrolled: int = map._rows_scroll.scroll_vertical
	var just_enough := int((DungeonRow.HEIGHT + WorldMapUI.ROW_GAP) * 5.0 + DungeonRow.HEIGHT - list.call().size.y)   # 第 6 行的底边刚好贴着列表的底
	_check(scrolled == just_enough and list.call().encloses(map.row(5).get_global_rect()) and list.call().encloses(map.row(4).get_global_rect())
		and not list.call().encloses(map.row(6).get_global_rect()),
		"MAP: selecting a dungeon in the middle scrolls just far enough to bring its row's bottom edge level with the list's - not to the top of the list  [scroll %d, wanted %d]" % [scrolled, just_enough])
	await _mouse_click(map.marker_center(first.dungeons[4]))
	await _step(2)
	_check(map.selected_dungeon() == first.dungeons[4] and map._rows_scroll.scroll_vertical == scrolled and list.call().encloses(map.row(4).get_global_rect()),
		"MAP: a row that is on show already does not move the list")
	# 列表的高度 = 露出 4 行(8 个地牢也只露 4 行)
	_check(is_equal_approx(list.call().size.y, DungeonRow.HEIGHT * 4.0 + WorldMapUI.ROW_GAP * 3.0) and map.row(7) != null and map.row(8) == null,
		"MAP: the list shows four rows of a continent's eight, the rest by scrolling  [%.0f]" % list.call().size.y)
	# 选中的地牢换了, 说明有长有短(行数不一样): 两段说明的高度定死成所有地牢里行数最多的那一段, 窗口和左边的地图不跟着变高——图片不跳
	var counts := {}
	for a in areas:
		for d in a.dungeons:
			counts[WorldMapUI._line_count(map._dungeon_desc, I18n.t(d.desc))] = true
	var fixed_height: float = WorldMapUI._line_height(map._dungeon_desc) * float(counts.keys().max())
	var steady := counts.size() >= 2 and is_equal_approx(map._dungeon_desc.custom_minimum_size.y, fixed_height)
	for d in first.dungeons:
		await _mouse_click(map.marker_center(d))
		await _step(1)
		var lines: int = WorldMapUI._line_count(map._dungeon_desc, I18n.t(d.desc))
		steady = steady and map.selected_dungeon() == d and is_equal_approx(view.size.y, window_height) and is_equal_approx(map._dungeon_desc.size.y, fixed_height)
		steady = steady and map._dungeon_desc.get_line_count() == lines and map._dungeon_desc.get_visible_line_count() == lines
	_check(steady, "MAP: descriptions run to different numbers of lines (%s), but the description field keeps the height of the longest: selecting one dungeon after another the window - and the map with it - keeps its height, so the pictures do not jump, and every description shows all its lines  [map %.0f tall]" % [str(counts.keys()), window_height])

	# --- 换语言: 回世界地图的按钮 / 最下面的提示 / 面板上的大陆名和地牢名跟着换, 还放大在同一个大陆上
	await _mouse_click(map.marker_center(first.dungeons[0]))
	await _step(1)
	I18n.set_locale("zh_CN")
	await _step(2)
	# 中文的地牢说明都短(折不成英文那么多行): 说明那块的高度按中文重新量过
	var zh_lines := 1
	for a in areas:
		for d in a.dungeons:
			zh_lines = maxi(zh_lines, WorldMapUI._line_count(map._dungeon_desc, I18n.t(d.desc)))
	_check(zh_lines < counts.keys().max() and is_equal_approx(map._dungeon_desc.custom_minimum_size.y, WorldMapUI._line_height(map._dungeon_desc) * float(zh_lines)),
		"MAP: in Chinese, where every description is shorter, the description field is measured again (%d lines, was %d)  [%.0f]" % [zh_lines, counts.keys().max(), map._dungeon_desc.custom_minimum_size.y])
	_check(map.back_button().text == "世界地图" and map._title.text == "世界地图" and map._hint.text == "N / Esc  关闭      先点一个大陆看它的地图, 再点地牢, 最后选难度"
		and map._area_name.text == "翠郁大陆" and map._dungeon_name.text == "孢子温室" and map.zoomed_area() == first and map._rows_scroll.scroll_vertical == 0,
		"MAP: in Chinese the back button, the title, the hint and the panel follow - still zoomed into the same continent, the list not moved")
	I18n.set_locale("en")
	await _step(2)
	_check(map.back_button().text == "World map" and map._title.text == "WORLD MAP" and map._area_name.text == "SYLVANA" and map._dungeon_name.text == "Spore Greenhouse"
		and is_equal_approx(map._dungeon_desc.custom_minimum_size.y, fixed_height),
		"MAP: back in English they follow back, the description field to the longest English description")
	await _press("ui_cancel")
	await _step(1)

	# --- 在地牢里通关之后, 结算画面上的「选择地下城」: 开的还是放大着的那个大陆, 选中的地牢不动
	var target: GameData.DungeonDef = first.dungeons[0]
	await game.enter_dungeon(target, null, WorldDB.difficulty(0))
	await _settle(main)
	await _clear_boss_room(main)
	var clear_ui: CanvasLayer = main.get_node("ClearUI")
	_check(clear_ui.is_open() and not map.is_open() and map.zoomed_area() == first, "MAP: setup - a dungeon of the first continent is cleared, the map closed but still zoomed into that continent")
	await _mouse_click(clear_ui.choose_button().get_global_rect().get_center())
	await _step(2)
	_check(map.is_open() and map.zoomed_area() == first and map.selected_area() == first and map.selected_dungeon() == target and map.back_button().visible,
		"MAP: Choose dungeon on the results screen opens the map zoomed into the continent that was zoomed, the cleared dungeon still selected")
	await _mouse_click(map.back_button().get_global_rect().get_center())
	await _step(1)
	await _press("ui_cancel")
	await _step(1)
	await _mouse_click(clear_ui.choose_button().get_global_rect().get_center())
	await _step(2)
	_check(map.is_open() and map.zoomed_area() == null and not map.back_button().visible and clear_ui.is_open(), "MAP: back on the world map (Esc), Choose dungeon reopens it on the world map, the results window still underneath")
	await _press("ui_cancel")
	await _step(1)
	await _drop(main)

# ---------------------------------------------------------------- 奇遇房的事件
## 配了事件的测试地牢: events = [{"id": 事件的 id, "weight": 权重(不写 1)}]。怪物和 _test_dungeon_def 一样
func _event_dungeon(id: String, events: Array, level := 1) -> GameData.DungeonDef:
	var def := _make_dungeon(id, id, level)
	for e: Dictionary in events:
		def.events.append(_allow(str(e["id"]), 0.0, float(e.get("weight", 1.0))))
	return def

func _event_layout() -> DungeonLayout:
	return DungeonLayout.from_rooms([
		RoomDef.new(START), RoomDef.new(BOSS, Vector2i.ONE, RoomDef.Kind.BOSS),
		RoomDef.new(EVENT_LEFT, Vector2i.ONE, RoomDef.Kind.EVENT), RoomDef.new(EVENT_RIGHT, Vector2i.ONE, RoomDef.Kind.EVENT),
		RoomDef.new(EVENT_DOWN, Vector2i.ONE, RoomDef.Kind.EVENT),
	], START, BOSS)

## 测试用的事件表(把真正的换掉, 用完调 _restore_events 换回来): 宝箱 / 商人 / 治疗各一种(同真正的), 外加几种摆边界情况的——
## 回最大值的一半、不回蓝、花钱、不限次的治疗; 结果只有一种的赌一把(掉东西 / 受伤 / 什么都没有 / 一趟只能赌一次)、两种结果按权重抽的赌一把。
## 赌一把"掉东西"用的掉落表 t_sure(每样必掉: 两件东西 + 按等级涨的金币)也临时塞进 DropDB
func _use_test_events() -> void:
	EventDB.ensure_loaded()
	WorldDB.ensure_loaded()   # 地牢配置里的 events 是对着事件表校验的: 先让它读真正的那一份, 再把事件表换成测试用的
	var sure := DropDB.Table.new()
	sure.id = "t_sure"
	sure.drops = [{"id": "slime_jelly", "chance": 0.5, "min": 1, "max": 1}, {"id": "potion_hp_small", "chance": 0.5, "min": 1, "max": 1}]   # 各 50%: 难度的掉落倍率 x 10 才是每样都掉
	sure.gold.chance = 1.0
	sure.gold.min_amount = 10
	sure.gold.max_amount = 10
	sure.gold.per_level = 5
	DropDB._tables["t_sure"] = sure
	var dud := DropDB.Table.new()   # 什么都不掉的掉落表
	dud.id = "t_dud"
	DropDB._tables["t_dud"] = dud
	EventDB._reset()
	EventDB._parse({"events": [
		{"id": "t_chest", "kind": "chest", "breakable": "old_chest"},
		{"id": "t_stop", "kind": "merchant", "name": "Rest Stop", "shop": "dungeon_supply", "blocking": true},
		{"id": "t_spring", "kind": "heal", "name": "Healing Spring"},
		{"id": "t_half", "kind": "heal", "hp": 50, "mp": 0, "price": 20, "uses": 0},
		{"id": "t_win", "kind": "gamble", "price": 30, "per_level": 10, "outcomes": [{"drop_table": "t_sure"}]},
		{"id": "t_hurt", "kind": "gamble", "price": 30, "per_level": 10, "outcomes": [{"damage_pct": 15}]},
		{"id": "t_nothing", "kind": "gamble", "price": 30, "outcomes": [{}]},
		{"id": "t_mix", "kind": "gamble", "outcomes": [{"weight": 2.0, "drop_table": "t_sure"}, {"weight": 1.0, "damage_pct": 5.0}]},
		{"id": "t_once", "kind": "gamble", "uses": 1, "outcomes": [{}]},
		{"id": "t_dud", "kind": "gamble", "price": 10, "outcomes": [{"drop_table": "t_dud"}]},
		{"id": "t_free_win", "kind": "gamble", "outcomes": [{"drop_table": "t_sure"}]},
		{"id": "t_mp_half", "kind": "heal", "hp": 0, "mp": 50},
	]})
	EventDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件

## 测试用的事件表用完之后: 把真正的配置读回来
func _restore_events() -> void:
	DropDB._tables.erase("t_sure")
	DropDB._tables.erase("t_dud")
	EventDB._reset()
	EventDB.ensure_loaded()

## 跳到 cell 那个房间(进地牢之后用), 等它建好
func _jump_to_cell(main: Node2D, cell: Vector2i) -> void:
	_dungeon(main).jump_to(cell)
	await _step(2)

## 把人物摆在当前房间事件的东西旁边(右下方 60 / 40, 在互动范围里), 走两帧让头顶的 X 键帽跟上
func _stand_by_event(main: Node2D) -> void:
	var player := _player(main)
	player.global_position = _room(main).center + Vector2(60.0, 40.0)
	player.velocity = Vector2.ZERO
	player.knockback = Vector2.ZERO
	await _step(2)

## 当前房间里的事件在房间正中(宝箱按落脚点, 别的按脚底), 挂在这个房间的 World 里
func _event_at_center(r: Room) -> bool:
	var o := r.event_object
	if o == null:
		return false
	var at: Vector2 = (o as Breakable).foot() if o is Breakable else o.global_position
	return at.distance_to(r.center) < 0.5 and o.get_parent() == r.world

## data/events.json 能读出来、每一项都写得对; 地牢配置里的 events、按权重抽; 写错的地方 EventDB / WorldDB 都报出来并换成能用的
func _test_events_config() -> void:
	EventDB.ensure_loaded()
	WorldDB.ensure_loaded()
	_check(EventDB.errors.is_empty(), "EVENT CONFIG: events.json loads without errors  [%s]" % str(EventDB.errors))
	var ids := EventDB.ids()
	_check(ids == ["buried_chest", "rest_stop", "healing_spring", "lucky_pot"] and EventDB.has("rest_stop") and not EventDB.has("nope") and EventDB.event("nope") == null
		and EventDef.kind_of("heal") == EventDef.Kind.HEAL and EventDef.kind_of("nope") == -1,
		"EVENT CONFIG: the events come in the file's order and are found by id; kinds are named chest / merchant / heal / gamble")
	var chest := EventDB.event("buried_chest")
	var stop := EventDB.event("rest_stop")
	var spring := EventDB.event("healing_spring")
	var pot := EventDB.event("lucky_pot")
	_check(chest != null and chest.display_name == "Buried Chest" and chest.kind == EventDef.Kind.CHEST and chest.breakable == "old_chest" and not chest.blocking
		and BreakableDB.breakable("old_chest").shape == "chest",
		"EVENT CONFIG: a chest names the breakable it is (an Old Chest, drawn as a chest)")
	_check(stop != null and stop.display_name == "Rest Stop" and stop.kind == EventDef.Kind.MERCHANT and stop.shop == "dungeon_supply" and stop.blocking
		and ShopDB.has(stop.shop) and ShopDB.shop(stop.shop).offers("repair"),
		"EVENT CONFIG: a merchant names the shop it opens (one that can repair, like DNF's rest stop) and blocks the way")
	_check(spring != null and spring.display_name == "Healing Spring" and spring.kind == EventDef.Kind.HEAL and spring.hp == 100.0 and spring.mp == 100.0
		and spring.price == 0 and spring.uses == 1 and not spring.blocking,
		"EVENT CONFIG: a healing spring that only says its kind restores all HP and MP, for free, once per run")
	_check(pot != null and pot.display_name == "Lucky Pot" and pot.kind == EventDef.Kind.GAMBLE and pot.price == 30 and pot.per_level == 10 and pot.uses == 0
		and pot.outcomes == [{"weight": 4.0, "drop_table": "lucky_pot"}, {"weight": 3.0}, {"weight": 2.0, "damage_pct": 15.0}]
		and DropDB.has_table("lucky_pot"),
		"EVENT CONFIG: a wager costs gold that grows with the dungeon's level, can be used any number of times, and lists its outcomes with weights")
	_check(pot.cost(1) == 30 and pot.cost(3) == 50 and spring.cost(1) == 0 and chest.cost(9) == 0,
		"EVENT CONFIG: the price of a use is the base price plus so much per level above the first (30 at Lv.1, 50 at Lv.3); the chest and the spring in the config are free")

	# 生成: 宝箱的事件生成一个可破坏物(带着状态: 先前记下的还剩几下也套回去), 别的生成一个 RoomEvent
	var kept := {"opened": false, "left": 1}
	var node: Node2D = EventDB.spawn("buried_chest", kept)
	var made := node as EventChest
	var carries: bool = made != null and made.def == BreakableDB.breakable("old_chest") and made.size == BreakableDB.breakable("old_chest").size and made.left == 1 and made.state == kept
	if node != null:
		node.free()
	var thing: Node2D = EventDB.spawn("rest_stop")
	var stand := thing as RoomEvent
	var built: bool = stand != null and stand.def == stop and stand.blocking and stand.size == RoomEvent.FOOTPRINT and stand.usable() and stand.state.is_empty()
	if thing != null:
		thing.free()
	_check(carries and built and EventDB.spawn("nope") == null,
		"EVENT CONFIG: spawn() builds the chest of a chest event (carrying its breakable and the state handed in, hits left included) or a RoomEvent for the rest; an unknown id gives null")

	# 地牢的配置: 允许哪些事件(带权重); 每个真实的地牢都配了, 指的都在表里
	var trail := WorldDB.dungeon("forest_trail")
	var ruins := WorldDB.dungeon("thunder_ruins")
	var all_ok := true
	var count := 0
	for a in WorldDB.areas():
		for dungeon in a.dungeons:
			count += 1
			all_ok = all_ok and not dungeon.events.is_empty()
			for s in dungeon.events:
				all_ok = all_ok and EventDB.has(s.id) and s.weight > 0.0
	_check(trail != null and trail.events.size() == 2 and trail.events[0].id == "buried_chest" and trail.events[0].weight == 2.0
		and trail.events[1].id == "rest_stop" and trail.events[1].weight == 1.0
		and ruins != null and ruins.events.size() == 3 and ruins.events[2].id == "healing_spring" and all_ok and count == 56,
		"EVENT CONFIG: a dungeon names the events its event rooms may hold (with weights); every dungeon in the real config has some, all of them in the event table (%d dungeons)" % count)

	# 抽: 按权重; 没配事件的地牢抽不出东西
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var weighted := _event_dungeon("weighted", [{"id": "buried_chest", "weight": 3.0}, {"id": "rest_stop"}])
	var chests := 0
	var only_these := true
	for i in 400:
		var id := weighted.roll_event_room(rng)
		chests += 1 if id == "buried_chest" else 0
		only_these = only_these and (id == "buried_chest" or id == "rest_stop")
	_check(chests >= 260 and chests <= 340 and only_these, "EVENT CONFIG: a room draws one of the dungeon's events by weight (3 : 1 over 400 draws gives %d chests)" % chests)
	_check(_make_dungeon("none", "None", 1).roll_event_room(rng) == "" and trail.roll_event_room(rng) in ["buried_chest", "rest_stop"],
		"EVENT CONFIG: a dungeon that names no events draws none; a real dungeon draws only what it names")

	# 写坏的事件表: 每一处各报一条, 没法的不要、别的换成能用的
	EventDB._reset()
	EventDB._parse({"events": [
		{"kind": "heal"},
		{"id": "e_ok"},
		{"id": "e_chest"},
		{"id": "e_chest2", "kind": "chest", "breakable": "nope"},
		{"id": "e_shop", "kind": "merchant", "shop": "nope"},
		{"id": "e_ok2", "kind": "heal", "name": 5, "blocking": "yes", "hp": 150, "mp": -1, "price": -5, "uses": 1.5, "extra": 1},
		{"id": "e_ok3", "kind": "heal", "name": "Fine Spring", "blocking": true, "hp": 50, "mp": 0, "price": 12, "uses": 0},
		{"id": "e_ok3", "kind": "heal"},
		{"id": "e_empty", "kind": "heal", "name": ""},
		{"id": "e_ok4", "kind": "merchant", "shop": "forge", "hp": 10},
		{"id": "e_g1", "kind": "gamble"},
		{"id": "e_g2", "kind": "gamble", "outcomes": "junk"},
		{"id": "e_g3", "kind": "gamble", "outcomes": [
			{"drop_table": "nope"}, {"drop_table": "pot", "damage_pct": 10}, {"damage_pct": 150}, {"weight": 0}, {"weight": -1, "drop_table": "pot"}, "junk", {"bonus": 1},
			{"damage_pct": 5}]},
		{"id": "e_g4", "kind": "gamble", "price": 3.5, "per_level": -2, "uses": -1, "outcomes": [{"weight": 2, "drop_table": "pot"}]},
		"junk",
	], "extra": 1})
	EventDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := EventDB.errors
	_check(EventDB.ids() == ["e_ok2", "e_ok3", "e_empty", "e_ok4", "e_g3", "e_g4"],
		"EVENT VALIDATION: a broken table is reported instead of crashing - events without an id / a kind / a usable chest / shop / outcome are left out (%d kept)" % EventDB.ids().size())
	var want := ["events 里的一项要有 id", "kind 只能是", "可破坏物表里没有 'nope'", "没有商店 'nope'", "e_ok2' 的 name 要是一段不为空的文字", "e_empty' 的 name 要是一段不为空的文字", "e_ok2' 的 blocking 要是",
		"e_ok2' 的 hp 要是 0 ~ 100", "e_ok2' 的 mp 要是 0 ~ 100", "e_ok2' 的 price 要是一个 >= 0 的整数", "e_ok2' 的 uses 要是一个 >= 0 的整数",
		"事件 'e_ok2' 里有不认识的字段 'extra'", "id 重复了", "事件 'e_ok4' 里有不认识的字段 'hp'", "没有一条能用的结果", "outcomes 不是一个数组",
		"没有掉落表 'nope'", "drop_table 和 damage_pct 只能写一个", "damage_pct 要是 0 ~ 100", "outcomes[3] 的 weight 要是一个大于 0 的数", "outcomes[4] 的 weight 要是一个大于 0 的数",
		"outcomes[5] 不是一个对象: junk", "outcomes[6] 里有不认识的字段 'bonus'", "e_g4' 的 price 要是一个 >= 0 的整数", "e_g4' 的 per_level 要是一个 >= 0 的整数",
		"e_g4' 的 uses 要是一个 >= 0 的整数", "events 里的一项不是一个对象: junk", "配置文件 里有不认识的字段 'extra'"]
	var fine := EventDB.event("e_ok3")
	var mended := EventDB.event("e_ok2")
	_check(bad.size() == 30 and _missing(bad, want) == "",
		"EVENT VALIDATION: all 30 problems in the broken table are reported (expected 30)  %s" % _missing(bad, want))
	_check(mended != null and mended.display_name == "e_ok2" and not mended.blocking and mended.hp == 100.0 and mended.mp == 100.0 and mended.price == 0 and mended.uses == 1
		and EventDB.event("e_empty") != null and EventDB.event("e_empty").display_name == "e_empty"
		and fine != null and fine.display_name == "Fine Spring" and fine.blocking and fine.hp == 50.0 and fine.mp == 0.0 and fine.price == 12 and fine.uses == 0 and fine.cost(4) == 12,
		"EVENT VALIDATION: a broken field is put at a usable value (name = id, not blocking, all HP / MP, free, once); what was written right is read as it is")
	_check(EventDB.event("e_g3") != null and EventDB.event("e_g3").outcomes == [{"weight": 1.0}, {"weight": 1.0, "drop_table": "pot"}, {"weight": 1.0}, {"weight": 1.0, "damage_pct": 5.0}]
		and EventDB.event("e_g4") != null and EventDB.event("e_g4").outcomes == [{"weight": 2.0, "drop_table": "pot"}]
		and EventDB.event("e_g4").price == 0 and EventDB.event("e_g4").per_level == 0 and EventDB.event("e_g4").uses == 0,
		"EVENT VALIDATION: in outcomes a broken one is dropped and the rest kept - a broken weight becomes 1, neither drop_table nor damage_pct means nothing; a wager keeps its price fields at 0 when broken")

	# 写坏的地牢配置: events 里指了没有的事件 / 权重写坏了 / 不认识的键 / 不是数组, 每一处报一条(事件表先换回真的)
	EventDB._reset()
	EventDB.ensure_loaded()
	WorldDB._reset()
	WorldDB._parse({"difficulties": [{"id": "normal", "name": "Normal"}], "regions": [{"id": "r", "name": "R", "dungeons": [
		{"id": "d", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "events": [{"id": "buried_chest"}, {"id": "nope"}, {"id": "rest_stop", "weight": 0}, {"id": "healing_spring", "w": 1}, "junk"]},
		{"id": "d2", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "events": "junk"}]}]})
	WorldDB._loaded = true
	var wbad := WorldDB.errors
	var wd := WorldDB.dungeon("d")
	_check(wd != null and wd.events.size() == 3 and wd.events[0].id == "buried_chest" and wd.events[1].id == "rest_stop" and wd.events[1].weight == 1.0
		and wd.events[2].id == "healing_spring" and WorldDB.dungeon("d2") != null and WorldDB.dungeon("d2").events.is_empty()
		and wbad.size() == 5 and _missing(wbad, ["事件表里没有这一种", "weight 要是一个大于 0 的倍率", "里有不认识的字段 'w'", "不是一个对象: junk", "events 不是一个数组"]) == "",
		"EVENT VALIDATION: in a dungeon's events an unknown event is dropped, a broken weight becomes 1 and an unknown key is reported; a list that is not a list gives none  [%d errors] %s"
			% [wbad.size(), str(wbad)])
	# 重新读真正的配置
	WorldDB._reset()
	WorldDB.ensure_loaded()
	_check(WorldDB.errors.is_empty() and EventDB.errors.is_empty() and EventDB.ids() == ids, "EVENT VALIDATION: the real config loads again after the broken ones")

## 奇遇房的事件在场景里: 抽到哪一件、摆在哪儿、哪些房间没有; 宝箱打碎了 = 开了、掉的东西按等级和难度; 商人按 X 开商店(地牢里的商店什么时候关);
## 治疗回了多少、花钱、没效果不消耗; 赌一把的花费按等级涨、三种结果; 按 X 的次序; 用没用过记在地牢里, 出去再回来照它重建, 重新开始清掉
func _test_events_rules() -> void:
	_use_test_events()
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var shop_ui: ShopUI = main.get_node("ShopUI")
	var used: Array = []   # event_used 发出来的 result, 按先后
	game.event_used.connect(func(_e: RoomEvent, result: Dictionary) -> void: used.append(result))
	var generous := GameData.DifficultyDef.new()
	generous.drops = 10.0   # 掉落率 x 10: 表里有的都掉
	generous.gold = 2.0

	# ---- 宝箱: 奇遇房里摆的就是抽到的那一件, 在房间正中; 起点 / Boss 房没有
	await game.enter_dungeon(_event_dungeon("ev_chest", [{"id": "t_chest"}], 3), _event_layout(), generous)
	await _step(2)
	var d := _dungeon(main)
	var quiet: bool = d.room.event_id == "" and d.room.event_object == null and not d.room.event_available()
	await _jump_to_cell(main, EVENT_RIGHT)
	var r := d.room
	var chest := r.event_object as EventChest
	var first_id := chest.get_instance_id() if chest != null else 0
	_check(quiet and r.event_id == "t_chest" and chest != null and _event_at_center(r) and chest.level == 3 and chest.difficulty == generous and chest.arena == r.arena
		and chest.left == 2 and not r.arena.doors_locked and r.monsters.is_empty() and not r.had_monsters and r.breakables.is_empty() and d.cleared.has(EVENT_RIGHT)
		and battle.breakables.has(chest) and battle.obstacles.has(chest) and r.event_available(),
		"EVENT ROOM: an event room holds the one event it drew - a chest standing in the middle of the room, carrying the room's level and difficulty, listed as a breakable and as terrain; the room has no monsters and no ordinary breakables, its doors are open and it counts as cleared; the start room holds no event")
	# 人物一招打了一下(和别的可破坏物一样走 BattleSpace): 没开, 还剩一下; 剩几下记进状态(就是地牢记着的那一个字典)
	player.global_position = chest.foot() - Vector2(200.0, 0.0)
	player.velocity = Vector2.ZERO
	player.knockback = Vector2.ZERO
	player.facing = 1
	await _step(2)
	player.start_attack(_smash_def())
	var cracked: bool = await _until(func() -> bool: return _left_is(chest, 1), 12)
	var saved: Dictionary = r.event_state
	var noted: bool = saved == {"left": 1} and is_same(saved, d._event_states.get(EVENT_RIGHT)) and battle.breakables.has(chest) and battle.obstacles.has(chest)
	await _step(40)
	# 出去再回来: 还是这一间、还是这一种事件, 宝箱按状态重建, 还剩那一下
	await _jump_to_cell(main, START)
	await _jump_to_cell(main, EVENT_RIGHT)
	r = d.room
	chest = r.event_object as EventChest
	_check(cracked and noted and r.event_id == "t_chest" and chest != null and chest.get_instance_id() != first_id and chest.left == 1 and is_same(r.event_state, saved)
		and r.event_available() and battle.breakables.has(chest) and battle.obstacles.has(chest),
		"EVENT CHEST: a chest that took one hit keeps one hit left after leaving the room and coming back (the state lives in the dungeon, the chest is rebuilt from it)")
	# 再来一招: 碎了 = 开了, 掉的东西按宝箱的掉落表、房间的等级和难度(掉落率 x 10 都掉: 三件 + 一件随机装备; 金币 9 ~ 16 按等级涨过、再 x 2), 都算怪物掉的
	# 人物挪到墙边: 金币会撒到离箱子 151 ~ 261 像素的地方, 人物的拾取范围是 192 —— 站在跟前会被走过去自动捡走
	player.global_position = chest.foot() - Vector2(480.0, 0.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(2)
	seed(11)
	player.start_attack(_smash_def(0.05, 0.1, [], 560.0))
	var gone: bool = await _until(func() -> bool: return bool(saved.get("opened", false)), 12)   # 不在 lambda 里读宝箱: 它到帧末就释放了
	await _step(40)
	var loot := _ground(r.world)
	var piles := _piles(r.world)
	var fixed: Array = []
	var gear := 0
	for g in loot:
		if g.stack.def.type == ItemDef.Type.EQUIPMENT:
			gear += 1
		else:
			fixed.append(g.stack.def.id)
	fixed.sort()
	_check(gone and not r.event_available() and loot.size() == 4 and gear == 1 and fixed == ["iron_scrap", "potion_hp_small", "slime_jelly"]
		and piles.size() == 1 and piles[0].amount >= 18 and piles[0].amount <= 32 and battle.breakables.is_empty() and battle.obstacles.is_empty(),
		"EVENT CHEST: the hit that uses up its last point opens it - the chest is gone and its drop table is rolled at the room's level with the difficulty's bonuses (everything drops at x10: three items and a piece of gear; gold 18 ~ 32)")
	_check(loot.all(func(g: GroundItem) -> bool: return g.dropped) and saved == {"left": 0, "opened": true} and is_same(d._event_states[EVENT_RIGHT], saved),
		"EVENT CHEST: what it dropped counts as monster loot (it goes into the run's results when picked up), and the state says the chest is open")
	_sweep_ground(r.world)
	# 开走了: 出去再回来不再摆; 重新开始(地牢按布局重建)清掉
	await _jump_to_cell(main, START)
	await _jump_to_cell(main, EVENT_RIGHT)
	r = d.room
	var chests_left := 0
	for node in r.world.get_children():
		chests_left += 1 if node is EventChest else 0
	_check(r.event_id == "t_chest" and r.event_object == null and chests_left == 0 and not r.event_available(),
		"EVENT CHEST: an opened chest is not put back when the room is entered again")
	d.build(_event_layout())
	await _jump_to_cell(main, EVENT_RIGHT)
	r = d.room
	chest = r.event_object as EventChest
	_check(d._event_states.size() == 1 and r.event_state.is_empty() and chest != null and chest.left == 2 and r.event_available(),
		"EVENT CHEST: a dungeon that starts over forgets what was opened - the chest is back, closed")

	# ---- 一个地牢配了几种事件: 每个奇遇房按自己的种子各抽一件(都是允许的), 都摆在房间正中, 带着房间的等级和难度; Boss 房照旧只有怪
	await game.enter_dungeon(_event_dungeon("ev_mixed", [{"id": "t_chest", "weight": 3.0}, {"id": "t_stop"}, {"id": "t_spring"}, {"id": "t_win"}], 3), _event_layout(), generous)
	await _step(2)
	d = _dungeon(main)
	var drawn := {}
	var mixed_ok := true
	for c: Vector2i in [EVENT_LEFT, EVENT_RIGHT, EVENT_DOWN]:
		await _jump_to_cell(main, c)
		var here := d.room
		var e := EventDB.event(here.event_id)
		var o := here.event_object
		var right_one := (o is EventChest and (o as EventChest).level == 3 and (o as EventChest).difficulty == generous) \
			or (o is RoomEvent and (o as RoomEvent).level == 3 and (o as RoomEvent).difficulty == generous and (o as RoomEvent).def == e)
		mixed_ok = mixed_ok and e != null and right_one and _event_at_center(here) and here.monsters.is_empty() and not here.arena.doors_locked and here.event_available()
		drawn[c] = here.event_id
	# 同一个布局再进一遍: 每个房间抽到的还是那一件
	await game.enter_dungeon(_event_dungeon("ev_mixed", [{"id": "t_chest", "weight": 3.0}, {"id": "t_stop"}, {"id": "t_spring"}, {"id": "t_win"}], 3), _event_layout(), generous)
	await _step(2)
	d = _dungeon(main)
	var again := {}
	for c: Vector2i in [EVENT_LEFT, EVENT_RIGHT, EVENT_DOWN]:
		await _jump_to_cell(main, c)
		again[c] = d.room.event_id
	await _jump_to_cell(main, BOSS)
	_pacify(main)
	var drawn_well := drawn == {EVENT_LEFT: "t_spring", EVENT_RIGHT: "t_stop", EVENT_DOWN: "t_chest"}
	_check(mixed_ok and drawn_well and again == drawn
		and d.room.event_id == "" and d.room.event_object == null and _ids_of(d.room)[0] == "ogre_boss" and not d.room.event_available(),
		"EVENT ROOM: with several events allowed each event room draws its own by its own seed (here a spring, a rest stop and a chest), the same ones on a second visit of the same layout; each in the middle of its room with the room's level; the boss room keeps only its monsters  [%s]" % str(drawn))
	await game.enter_dungeon(_make_dungeon("plain", "Plain", 1), _event_layout())
	await _step(2)
	d = _dungeon(main)
	await _jump_to_cell(main, EVENT_LEFT)
	_check(d.room.event_id == "" and d.room.event_object == null and not d.room.event_available(),
		"EVENT ROOM: a dungeon that names no events keeps its event rooms empty, as before")

	# ---- 商人: 挡路; 人物走到旁边按 X 才有反应(远了没有、也不画 X 键帽): 开它的商店(同城镇的店员, 窗口还是那一个);
	#      Esc 关; 走出范围 / 换房间 / 换地点 / 再打一次都关
	await game.enter_dungeon(_event_dungeon("ev_stop", [{"id": "t_stop"}]), _event_layout())
	await _step(2)
	d = _dungeon(main)
	await _jump_to_cell(main, EVENT_RIGHT)
	r = d.room
	var keeper := r.event_object as RoomEvent
	var away: bool = keeper != null and keeper.def.kind == EventDef.Kind.MERCHANT and keeper.blocking and battle.obstacles.has(keeper) \
		and not keeper.in_range(player.global_position) and player.nearest_event() == null and not keeper.highlighted
	# 范围: 横向 / 纵深各不超过 TALK_RANGE, 正好在边上算在内。房间的纵深(256)比范围浅, 横向比范围窄:
	# 站在房间里纵向总在范围内, 出得去范围的是横向——左右各试一个, 再试正好的边上
	player.global_position = r.center + Vector2(-RoomEvent.TALK_RANGE.x - 20.0, 0.0)
	await _step(2)
	var too_deep: bool = player.nearest_event() == null and not keeper.highlighted
	player.global_position = r.center + Vector2(RoomEvent.TALK_RANGE.x + 20.0, 0.0)
	await _step(2)
	var too_far: bool = player.nearest_event() == null and not keeper.highlighted
	player.global_position = r.center + Vector2(RoomEvent.TALK_RANGE.x, 0.0)
	await _step(2)
	var on_edge: bool = player.nearest_event() == keeper and keeper.highlighted
	await _stand_by_event(main)
	var near: bool = too_deep and too_far and on_edge and player.nearest_event() == keeper and keeper.highlighted and player._event_target == keeper
	await _press("pick_up")
	var opened: bool = game.shop != null and game.shop.id == "dungeon_supply" and game._shop_keeper == keeper and shop_ui.is_open() \
		and shop_ui.title_text() == "Traveling Supplies" and shop_ui.tab() == ShopUI.Tab.BUY and used.is_empty() and not player.input_locked
	await _press("ui_cancel")
	var by_esc: bool = game.shop == null and not shop_ui.is_open() and game._shop_keeper == null   # 商人还活着: 这时和 null 比才考得出"清没清"
	await _press("pick_up")
	var reopened: bool = game.shop != null and shop_ui.is_open() and game._shop_keeper == keeper
	# 商店开着的人物走出门洞去(房间比 SHOP_RANGE 宽不了, 只有门洞里够得着范围外): 站进左边门洞的凹进里, 还没走出去换房
	player.global_position = _room(main).to_global(Vector2(20.0, 464.0))
	await _step(2)
	var by_distance: bool = game.shop == null and not shop_ui.is_open() and game._shop_keeper == null
	await _stand_by_event(main)
	await _press("pick_up")
	var second: bool = game.shop != null and shop_ui.is_open()
	# 商店开着的时候商人跟着房间没了(换了房间): 人物站在哪儿都算不在它的范围里。换房间的那两帧先不让 Game 每帧去查(同切换地点的时候):
	# 旧房间释放了、商店还开着, 这时问它在不在范围里; 恢复了下一帧商店就关
	game.transitioning = true
	_dungeon(main).jump_to(START)
	await _step(2)
	var keeper_gone: bool = not is_instance_valid(keeper) and game.shop != null and shop_ui.is_open() and game._near_keeper() == false
	game.transitioning = false
	await _step(2)
	var by_room: bool = keeper_gone and game.shop == null and not shop_ui.is_open() and game._shop_keeper == null
	_check(away and near and opened and by_esc and reopened and by_distance and second and by_room,
		"EVENT MERCHANT: a merchant blocks the way; standing next to it and pressing X opens its shop in the usual window (Esc closes it); walking out of range or changing rooms closes it too")
	# 再打一次(R): 新的一趟, 窗口关着; 回城也关
	await _jump_to_cell(main, EVENT_RIGHT)
	await _stand_by_event(main)
	await _press("pick_up")
	var third: bool = game.shop != null and game.shop.id == "dungeon_supply"
	await _press("reset")
	await _settle(main)
	var by_retry: bool = game.shop == null and not shop_ui.is_open() and _dungeon(main) != d
	await game.enter_dungeon(_event_dungeon("ev_stop", [{"id": "t_stop"}]), _event_layout())
	await _settle(main)
	d = _dungeon(main)
	await _jump_to_cell(main, EVENT_RIGHT)
	await _stand_by_event(main)
	await _press("pick_up")
	var fourth: bool = game.shop != null and shop_ui.is_open()
	await game.enter_town()
	await _settle(main)
	var by_town: bool = game.shop == null and not shop_ui.is_open()
	_check(third and by_retry and fourth and by_town, "EVENT MERCHANT: playing the dungeon again or going back to town closes the shop")

	# ---- 治疗: 回满 HP / MP, 一趟一次; 用完了暗着、不再是能互动的(按 X 什么都不发生), 直接调 use 也只拿到原因;
	#      出去再回来还是用过的样子
	await game.enter_dungeon(_event_dungeon("ev_spring", [{"id": "t_spring"}]), _event_layout())
	await _step(2)
	d = _dungeon(main)
	await _jump_to_cell(main, EVENT_RIGHT)
	r = d.room
	var spring := r.event_object as RoomEvent
	await _stand_by_event(main)
	player.hp = 10
	player.mp = 1.0
	player._regen_carry = 0.0
	var max_hp: int = player.max_hp
	var max_mp: int = player.max_mp
	# 人物锁着输入的时候(切换地点 / 换房间的途中)就算喊了一声互动也不理, 同城镇里说话: 什么都不改
	player.input_locked = true
	player.interact_requested.emit(spring)
	player.input_locked = false
	var locked_out: bool = used.is_empty() and spring.usable() and player.hp == 10 and player.mp == 1.0
	await _press("pick_up")
	var healed: bool = locked_out and player.hp == max_hp and is_equal_approx(player.mp, float(max_mp)) and used.size() == 1 and used[0].size() == 3 \
		and int(used[0].get("hp", -1)) == max_hp - 10 and int(used[0].get("mp", -1)) >= max_mp - 2 and int(used[0].get("mp", -1)) <= max_mp \
		and int(used[0].get("gold", -1)) == 0 \
		and not spring.usable() and spring.left() == 0 and is_equal_approx(spring.modulate.a, RoomEvent.DIM) and not r.event_available() \
		and not battle.obstacles.has(spring)
	var hp_now: int = player.hp
	await _press("pick_up")
	var spent: bool = used.size() == 1 and player.hp == hp_now and player.nearest_event() == null and not spring.highlighted \
		and spring.use(player) == {"reason": "It is used up."} and player.hp == hp_now and used.size() == 1
	await _jump_to_cell(main, START)
	await _jump_to_cell(main, EVENT_RIGHT)
	var dry := d.room.event_object as RoomEvent
	_check(healed and spent and d.room.event_id == "t_spring" and dry != null and dry != spring and not dry.usable() and dry.left() == 0 and is_equal_approx(dry.modulate.a, RoomEvent.DIM)
		and not d.room.event_available() and d.room.event_state == {"left": 0},
		"EVENT HEAL: a spring restores HP and MP once per run, then dims and no longer answers X (nothing changes, and use() itself only gives the reason); after leaving and coming back it is still the used-up one; while the player's input is locked an interact request is ignored")
	# 回最大值的一半、不回蓝、花 20 金币、不限次: 钱不够什么都不改; 回的是一半不是回满; 一点都回不了不算用
	await game.enter_dungeon(_event_dungeon("ev_half", [{"id": "t_half"}], 2), _event_layout())
	await _step(2)
	d = _dungeon(main)
	await _jump_to_cell(main, EVENT_RIGHT)
	r = d.room
	var half := r.event_object as RoomEvent
	await _stand_by_event(main)
	player.inventory.gold = 0
	player.max_hp = 1000
	player.hp = 100
	player._regen_carry = 0.0
	var n0 := used.size()
	await _press("pick_up")
	var broke: bool = used.size() == n0 + 1 and used[n0] == {"reason": "Not enough gold  (20 G)"} and player.inventory.gold == 0 and player.hp == 100 and half.usable()
	player.inventory.gold = 100
	player.mp = 1.0   # 蓝也缺着: 这个泉写了不回蓝, 一点都不该回
	var mp0: float = player.mp
	await _press("pick_up")
	var half_ok: bool = used.size() == n0 + 2 and used[n0 + 1] == {"hp": 500, "mp": 0, "gold": -20} and player.hp == 600 and absf(player.mp - mp0) < 1.0 \
		and player.inventory.gold == 80 and half.usable() and half.left() == 0 and half.modulate.a == 1.0 and r.event_state.is_empty()
	player.max_hp = 200
	player.hp = 200
	player._regen_carry = 0.0
	await _press("pick_up")
	player._refresh_stats()
	_check(broke and half_ok and used.size() == n0 + 3 and used[n0 + 2] == {"reason": "Nothing to restore."} and player.inventory.gold == 80 and half.usable(),
		"EVENT HEAL: a spring that restores half of HP MAX, no MP, for 20 gold, as often as you like - without the gold nothing happens; with nothing to restore it is not used up either")

	# 只回一半的 MP、不回 HP: 回的是缺的那一半(不是补满), HP 不动
	await game.enter_dungeon(_event_dungeon("ev_mp", [{"id": "t_mp_half"}]), _event_layout())
	await _step(2)
	d = _dungeon(main)
	await _jump_to_cell(main, EVENT_RIGHT)
	r = d.room
	var mp_spring := r.event_object as RoomEvent
	await _stand_by_event(main)
	player.hp = player.max_hp
	player.mp = 1.0
	player._regen_carry = 0.0
	var n9 := used.size()
	var mp_back := roundi(player.max_mp * 0.5)
	await _press("pick_up")
	_check(used.size() == n9 + 1 and mp_back > 0 and mp_back < player.max_mp and used[n9] == {"hp": 0, "mp": mp_back, "gold": 0} and player.hp == player.max_hp
		and absf(player.mp - (1.0 + float(mp_back))) < 1.0 and not mp_spring.usable(),   # 自然回复每帧会再回一点点蓝
		"EVENT HEAL: a spring that restores half of MP MAX and no HP gives exactly the missing half of MP MAX, leaving HP alone")

	# ---- 赌一把: 花费按地牢的等级涨(1 级 30、3 级 50); 钱不够什么都不改
	await game.enter_dungeon(_event_dungeon("ev_win", [{"id": "t_win"}], 3), _event_layout(), generous)
	await _step(2)
	d = _dungeon(main)
	await _jump_to_cell(main, EVENT_RIGHT)
	r = d.room
	var pot := r.event_object as RoomEvent
	await _stand_by_event(main)
	var n1 := used.size()
	player.inventory.gold = 0
	await _press("pick_up")
	var too_dear: bool = used.size() == n1 + 1 and used[n1] == {"reason": "Not enough gold  (50 G)"} and player.inventory.gold == 0 and pot.usable()
	# 抽到掉落表: 东西和金币撒在它脚边(按等级、吃难度的倍率: 金币 20 x 2), 算怪物掉的; 报出来的是赢到的减去花掉的
	player.inventory.gold = 100
	await _press("pick_up")
	var drops := _ground(r.world)
	var winnings := _piles(r.world)
	var won: bool = used.size() == n1 + 2 and used[n1 + 1] == {"loot": 2, "won": 40, "gold": -10} and player.inventory.gold == 50 and drops.size() == 2 \
		and drops.all(func(g: GroundItem) -> bool: return g.dropped) and winnings.size() == 1 and winnings[0].amount == 40 and pot.usable() and pot.left() == 0 \
		and pot.modulate.a == 1.0 and r.event_state.is_empty()
	_check(too_dear and won,
		"EVENT GAMBLE: a wager costs its price plus so much per level of the dungeon (50 at Lv.3) - without the gold nothing changes; a winning draw scatters the drop table's items and gold at its feet (the room's level, the difficulty's bonuses) as monster loot, and reports the gold won less the price paid (-10)")
	_sweep_ground(r.world)
	# 抽到受伤: 掉最大 HP 的 15%, 至少留 1 点(只剩 1 点 = 什么都没有); 钱照样花
	await game.enter_dungeon(_event_dungeon("ev_hurt", [{"id": "t_hurt"}], 3), _event_layout(), generous)
	await _step(2)
	d = _dungeon(main)
	await _jump_to_cell(main, EVENT_RIGHT)
	r = d.room
	pot = r.event_object as RoomEvent
	await _stand_by_event(main)
	player.inventory.gold = 200
	player.hp = player.max_hp
	player._regen_carry = 0.0
	var hp0: int = player.hp
	var n2 := used.size()
	await _press("pick_up")
	var hurt: bool = used.size() == n2 + 1 and used[n2] == {"damage": roundi(hp0 * 0.15), "gold": -50} and player.hp == hp0 - roundi(hp0 * 0.15) and player.inventory.gold == 150
	player.hp = 3
	player._regen_carry = 0.0
	await _press("pick_up")
	var spared: bool = used.size() == n2 + 2 and used[n2 + 1] == {"damage": 2, "gold": -50} and player.hp == 1
	player._regen_carry = 0.0
	await _press("pick_up")
	var nothing_left: bool = used.size() == n2 + 3 and used[n2 + 2] == {"nothing": true, "gold": -50} and player.hp == 1 and player.inventory.gold == 50
	_check(hurt and spared and nothing_left and _ground(r.world).is_empty() and _piles(r.world).is_empty(),
		"EVENT GAMBLE: a losing draw takes 15% of HP MAX off but always leaves 1 HP (at 3 HP it takes 2, at 1 HP nothing happens); the price is paid either way")
	# 什么都没有的结果: 花了钱, 什么都不出; 不限次
	await game.enter_dungeon(_event_dungeon("ev_nothing", [{"id": "t_nothing"}]), _event_layout())
	await _step(2)
	d = _dungeon(main)
	await _jump_to_cell(main, EVENT_RIGHT)
	r = d.room
	pot = r.event_object as RoomEvent
	await _stand_by_event(main)
	player.inventory.gold = 40
	var n3 := used.size()
	await _press("pick_up")
	_check(used.size() == n3 + 1 and used[n3] == {"nothing": true, "gold": -30} and player.inventory.gold == 10 and _ground(r.world).is_empty() and _piles(r.world).is_empty()
		and pot.usable() and r.event_state.is_empty(),
		"EVENT GAMBLE: an outcome that names nothing gives nothing - the price is paid, nothing appears, and it can be used again")
	# 抽到的掉落表一样都没掷中: 也是什么都没有(钱照样花)
	await game.enter_dungeon(_event_dungeon("ev_dud", [{"id": "t_dud"}]), _event_layout())
	await _step(2)
	d = _dungeon(main)
	await _jump_to_cell(main, EVENT_RIGHT)
	r = d.room
	pot = r.event_object as RoomEvent
	await _stand_by_event(main)
	player.inventory.gold = 40
	var n7 := used.size()
	await _press("pick_up")
	_check(used.size() == n7 + 1 and used[n7] == {"nothing": true, "gold": -10} and player.inventory.gold == 30 and _ground(r.world).is_empty()
		and _piles(r.world).is_empty() and pot.usable(),
		"EVENT GAMBLE: a drop table that yields nothing counts as nothing - the price is still paid")
	# 不花钱的赌一把: 报出来的是净赢到的(正数), 钱加上
	await game.enter_dungeon(_event_dungeon("ev_free_win", [{"id": "t_free_win"}], 3), _event_layout(), generous)
	await _step(2)
	d = _dungeon(main)
	await _jump_to_cell(main, EVENT_RIGHT)
	r = d.room
	pot = r.event_object as RoomEvent
	await _stand_by_event(main)
	player.inventory.gold = 100
	var n8 := used.size()
	await _press("pick_up")
	var pot_gold := _piles(r.world)
	_check(used.size() == n8 + 1 and used[n8] == {"loot": 2, "won": 40, "gold": 40} and player.inventory.gold == 100 and pot_gold.size() == 1 and pot_gold[0].amount == 40
		and _ground(r.world).size() == 2,
		"EVENT GAMBLE: a wager with no price reports the gold won as a gain (+40); like any drop it lies on the ground until picked up - nothing is added to the purse")
	_sweep_ground(r.world)
	# 两种结果按权重抽(掉东西 2 : 受伤 1): 抽 300 次, 掉东西的占三分之二上下; 难度的掉落倍率照吃(表里各 50% 的两样, x 10 = 每次都掉两件)
	await game.enter_dungeon(_event_dungeon("ev_mix", [{"id": "t_mix"}], 3), _event_layout(), generous)
	await _step(2)
	d = _dungeon(main)
	await _jump_to_cell(main, EVENT_RIGHT)
	r = d.room
	pot = r.event_object as RoomEvent
	await _stand_by_event(main)
	player.inventory.gold = 10000
	player.hp = player.max_hp
	player._regen_carry = 0.0
	var n6 := used.size()
	var drops_seen := 0
	var hurts_seen := 0
	var thin := false
	seed(41)   # 抽什么是随机的: 固定种子, 这一段可以复现
	for i in 300:
		await _press("pick_up")
		var res: Dictionary = used[used.size() - 1]
		if res.has("loot"):
			drops_seen += 1
			thin = thin or _ground(r.world).size() != 2 or int(res["loot"]) != 2 or int(res["won"]) != 40
			_sweep_ground(r.world)   # 东西就掉在人物脚边: 不收走的话下一次按 X 是捡东西
		else:
			hurts_seen += 1
			thin = thin or not res.has("damage") or player.hp != player.max_hp - roundi(player.max_hp * 0.05)
		player.hp = player.max_hp
		player._regen_carry = 0.0
	_check(used.size() == n6 + 300 and drops_seen >= 170 and drops_seen <= 230 and hurts_seen == 300 - drops_seen and not thin and player.inventory.gold == 10000,
		"EVENT GAMBLE: with several outcomes one is drawn by weight (2 : 1 over 300 draws: %d drops, %d hits); every drop is rolled with the difficulty's bonuses (both half-chance items each time, gold x2); a wager without a price costs nothing" % [drops_seen, hurts_seen])
	# 一趟只能赌一次的: 第二次不再是能互动的, 状态里记着
	await game.enter_dungeon(_event_dungeon("ev_once", [{"id": "t_once"}]), _event_layout())
	await _step(2)
	d = _dungeon(main)
	await _jump_to_cell(main, EVENT_RIGHT)
	r = d.room
	pot = r.event_object as RoomEvent
	await _stand_by_event(main)
	var n4 := used.size()
	await _press("pick_up")
	var once: bool = used.size() == n4 + 1 and used[n4] == {"nothing": true, "gold": 0} and pot.state == {"left": 0} and is_same(pot.state, r.event_state) \
		and not pot.usable() and is_equal_approx(pot.modulate.a, RoomEvent.DIM) and not r.event_available()
	await _press("pick_up")
	_check(once and used.size() == n4 + 1 and player.nearest_event() == null and not pot.highlighted,
		"EVENT GAMBLE: a wager that can be used once per run dims after that one use and no longer answers X")

	# ---- 按 X 的次序: 脚边有东西先捡 -> 旁边有能说话的 NPC 先说话 -> 才轮到事件; X 键帽只画在先的那一个上面
	await game.enter_dungeon(_event_dungeon("ev_order", [{"id": "t_spring"}]), _event_layout())
	await _step(2)
	d = _dungeon(main)
	await _jump_to_cell(main, EVENT_RIGHT)
	r = d.room
	spring = r.event_object as RoomEvent
	var npc: Prop = Prop.make({"kind": "npc", "at": r.to_local(r.center) + Vector2(60.0, 0.0), "label": "Keeper", "shop": "general_store"})   # at 是房间里的坐标
	npc.talkable = true   # 城镇里由 Game 每帧定(看它有没有任务上的事), 地牢里没有这一步: 测试里直接给
	r.world.add_child(npc)
	await _stand_by_event(main)
	var n5 := used.size()
	# 三样都在范围里: 脚边有东西先捡(X 键帽谁的都不画)
	var jelly0: int = player.inventory.count_of("slime_jelly")
	GroundItem.place(r.world, r.arena, player.global_position + Vector2(20.0, 0.0), ItemStack.new(ItemDB.item("slime_jelly")))
	await _step(2)
	var item_near: bool = player.nearest_item() != null and player.nearest_npc() == npc and player.nearest_event() == spring \
		and not npc.highlighted and not spring.highlighted
	await _press("pick_up")
	var item_first: bool = item_near and player.inventory.count_of("slime_jelly") == jelly0 + 1 and game.shop == null and used.size() == n5
	# 东西捡走了: 旁边有能说话的 NPC 先说话(X 键帽画在它头上)
	await _press("pick_up")
	var talk_first: bool = game.shop != null and game.shop.id == "general_store" and game._shop_keeper == npc and used.size() == n5 \
		and npc.highlighted and not spring.highlighted and player.nearest_event() == spring
	await _press("ui_cancel")
	# 挪开一步, NPC 不在范围里了: 才轮到事件(人物缺着血, 治疗有得回)。范围大了: 要挪到横向 300 开外才出得了 NPC 的范围
	player.global_position = r.center + Vector2(-240.0, 40.0)
	player.hp = 10
	player.mp = 1.0
	player._regen_carry = 0.0
	await _step(2)
	var badge_moved: bool = player.nearest_npc() == null and spring.highlighted and not npc.highlighted
	await _press("pick_up")
	var event_last: bool = badge_moved and game.shop == null and used.size() == n5 + 1 and used[n5].size() == 3 and used[n5].has("hp")
	_check(talk_first and item_first and event_last,
		"EVENT ORDER: X does one thing - it picks up what lies at the player's feet, else talks to an NPC in reach, else uses the event in reach; the X key badge is drawn only over the one that comes first")

	await _drop(main)
	_restore_events()

## 奇遇房的事件在界面上: 进奇遇房的横幅(事件没了 / 用完了不报)、人物在旁边时头顶的 X 键帽、用了之后头顶的飘字(回了几句、钱不够、赌一把的几种结果)、换语言
func _test_events_ui() -> void:
	_use_test_events()
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var hud: CanvasLayer = main.get_node("HUD")

	# 横幅: 进奇遇房的时候报事件的名字(紫色, 和小地图上奇遇房的格子一个颜色); 起点房里没有
	await game.enter_dungeon(_event_dungeon("ev_ui", [{"id": "t_stop"}]), _event_layout())
	await _step(2)
	var quiet: bool = not hud._banner.text.begins_with("EVENT")
	await _jump_to_cell(main, EVENT_RIGHT)
	var keeper := _room(main).event_object as RoomEvent
	var far: bool = not keeper.highlighted
	var shown: bool = hud._banner.text == "EVENT   ·   Rest Stop" and hud._banner.modulate.a > 0.9 and hud._banner.get_theme_color("font_color") == Minimap.EVENT_COLOR
	await _stand_by_event(main)
	_check(quiet and shown and far and keeper.highlighted, "EVENT UI: entering an event room announces its event on the banner (in the event rooms' colour); its X key badge shows once the player stands next to it")

	# 治疗: 头顶飘回了几句(HP 一句、MP 一句, 一句压着一句往上叠)
	await game.enter_dungeon(_event_dungeon("ev_ui_spring", [{"id": "t_spring"}]), _event_layout())
	await _step(2)
	await _jump_to_cell(main, EVENT_RIGHT)
	var spring_banner: bool = hud._banner.text == "EVENT   ·   Healing Spring"
	await _stand_by_event(main)
	player.hp = 10
	player.mp = 1.0
	player._regen_carry = 0.0
	var hp_gain: int = player.max_hp - 10
	var mp_gain: int = roundi(player.max_mp - 1.0)
	await _press("pick_up")
	var hp_text := _floating_newest(main, "+%d HP" % hp_gain)
	var mp_text := _floating_newest(main, "+%d MP" % mp_gain)
	_check(spring_banner and hp_text != null and mp_text != null and hp_text.color == Color("7cf29a") and mp_text.color == UiKit.MP_COLOR
		and hp_text.font_size == 20 and mp_text.font_size == 20 and hp_text.position.x == mp_text.position.x and absf(hp_text.position.y - mp_text.position.y - 26.0) < 0.01
		and absf(hp_text.position.y - (player.global_position.y - 110.0)) < 12.0 and mp_text.position.y < hp_text.position.y,
		"EVENT UI: using a spring floats what it restored over the player's head - one line for HP and one for MP, one above the other")
	# 用完了的再进来不报横幅(上一条横幅留着, 不被顶掉)
	hud.show_banner("MARKER")
	await _jump_to_cell(main, START)
	await _jump_to_cell(main, EVENT_RIGHT)
	_check(hud._banner.text == "MARKER" and not _room(main).event_available(), "EVENT UI: entering an event room whose event is used up announces nothing")

	# 赌一把: 钱不够一句红字; 花了钱一句金币色(赢到的减去花掉的); 受伤一句红字; 什么都没有一句灰字
	await game.enter_dungeon(_event_dungeon("ev_ui_win", [{"id": "t_win"}]), _event_layout())
	await _step(2)
	await _jump_to_cell(main, EVENT_RIGHT)
	await _stand_by_event(main)
	player.inventory.gold = 0
	await _press("pick_up")
	var dear := _floating_newest(main, "Not enough gold  (30 G)")
	player.inventory.gold = 100
	await _press("pick_up")
	var paid := _floating_newest(main, "-20 G")
	_check(dear != null and dear.color == UiKit.BAD and dear.font_size == 18 and paid != null and paid.color == ShopDB.gold_color() and paid.font_size == 20,
		"EVENT UI: a wager that cannot be paid for floats the reason in red; one that is paid floats the gold balance in the gold colour")
	_sweep_ground(_room(main).world)
	await game.enter_dungeon(_event_dungeon("ev_ui_gain", [{"id": "t_free_win"}]), _event_layout())
	await _step(2)
	await _jump_to_cell(main, EVENT_RIGHT)
	await _stand_by_event(main)
	player.inventory.gold = 100
	await _press("pick_up")
	var gained := _floating_newest(main, "+10 G")
	_check(gained != null and gained.color == ShopDB.gold_color() and gained.font_size == 20, "EVENT UI: a wager that costs nothing floats the gold won with a plus")
	_sweep_ground(_room(main).world)
	await game.enter_dungeon(_event_dungeon("ev_ui_hurt", [{"id": "t_hurt"}]), _event_layout())
	await _step(2)
	await _jump_to_cell(main, EVENT_RIGHT)
	await _stand_by_event(main)
	player.inventory.gold = 100
	player.hp = player.max_hp
	player._regen_carry = 0.0
	var loss: int = clampi(roundi(player.max_hp * 0.15), 0, player.max_hp - 1)
	await _press("pick_up")
	var hp_lost := _floating_newest(main, "-%d HP" % loss)
	var gold_lost := _floating_newest(main, "-30 G")
	_check(hp_lost != null and hp_lost.color == UiKit.BAD and gold_lost != null and gold_lost.color == ShopDB.gold_color()
		and gold_lost.position.x == hp_lost.position.x and absf(gold_lost.position.y - hp_lost.position.y - 26.0) < 0.01,
		"EVENT UI: a losing draw floats the gold spent and, above it, the HP lost in red")
	await game.enter_dungeon(_event_dungeon("ev_ui_nothing", [{"id": "t_nothing"}]), _event_layout())
	await _step(2)
	await _jump_to_cell(main, EVENT_RIGHT)
	await _stand_by_event(main)
	player.inventory.gold = 100
	await _press("pick_up")
	var nothing := _floating_newest(main, "Nothing happened...")
	_check(nothing != null and nothing.color == UiKit.HINT and nothing.font_size == 20, "EVENT UI: a draw that gives nothing says so in a quiet line above the gold spent")

	# 中文: 横幅和飘字都翻译
	I18n.set_locale("zh_CN")
	await game.enter_dungeon(_event_dungeon("ev_ui_zh", [{"id": "t_stop"}]), _event_layout())
	await _step(2)
	await _jump_to_cell(main, EVENT_RIGHT)
	var zh_banner: bool = hud._banner.text == "奇遇   ·   歇脚点"
	await game.enter_dungeon(_event_dungeon("ev_ui_zh2", [{"id": "t_half"}]), _event_layout())
	await _step(2)
	await _jump_to_cell(main, EVENT_RIGHT)
	await _stand_by_event(main)
	player.max_hp = 1000
	player.hp = 100
	player._regen_carry = 0.0
	player.inventory.gold = 0
	await _press("pick_up")
	var zh_dear := _floating_newest(main, "金币不够(要 20 G)")
	player.inventory.gold = 100
	await _press("pick_up")
	var zh_hp := _floating_newest(main, "+500 HP")
	player._refresh_stats()
	I18n.set_locale("en")
	_check(zh_banner and zh_dear != null and zh_dear.color == UiKit.BAD and zh_hp != null, "EVENT UI: in Chinese the banner and the floating lines are translated")
	await _drop(main)
	_restore_events()
