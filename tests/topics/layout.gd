extends "res://tests/harness.gd"
## 测试的主题之一: 布局生成 / 房间 / 分格 / 地形 / 命中规则 / 地上的范围 / 镜头。
## 共用的辅助函数在 tests/harness.gd(这个文件继承它); 新加的测试写在这里, 再到 tests/run_tests.gd 的 SUITE 里登记。

func _count_monsters(world: Node) -> int:
	var n := 0
	for node in world.get_children():
		if node is Monster:
			n += 1
	return n

# ---------------------------------------------------------------- 布局生成(纯数据)
func _test_layout() -> void:
	var connected := true
	var count_ok := true
	var cells_ok := true
	var shapes_ok := true
	var ends_ok := true
	var boss_ok := true
	var kinds_ok := true
	var doors_ok := true
	var no_fallback := true
	var edges_ok := true
	var deepest_ok := true
	var map_ok := true
	var ties := 0
	var dir_seen := {}
	var total := 0
	var elites := 2
	var events := 2
	for seed_value in range(1, 301):
		for spec in [[9, Vector2i(8, 6)], [16, Vector2i(10, 8)], [25, Vector2i(14, 10)]]:
			var L := DungeonLayout.generate(spec[0], spec[1], seed_value, elites, events)
			total += 1
			if not L.is_fully_connected():
				connected = false
			if L.room_count() != spec[0]:
				count_ok = false
			if L.fell_back:
				no_fallback = false
			var seen := {}
			var units := 0
			var n_elite := 0
			var n_event := 0
			for c in L.cells:
				if seen.has(c) or not L.in_grid(c):
					cells_ok = false
				seen[c] = true
				var r := L.room(c)
				units += r.units()
				# 都是矩形(这里只能是矩形), 1 ~ 9 个单元, 每边最多 3 个, 整个落在网格里
				if r.cell != c or r.units() < 1 or r.units() > 9 or r.size.x > 3 or r.size.y > 3 or r.size.x < 1 or r.size.y < 1:
					shapes_ok = false
				if not L.in_grid(r.rect().position) or not L.in_grid(r.rect().end - Vector2i.ONE):
					shapes_ok = false
				if r.kind == RoomDef.Kind.ELITE:
					n_elite += 1
				if r.kind == RoomDef.Kind.EVENT:
					n_event += 1
					if r.size != Vector2i.ONE:
						shapes_ok = false
				if L.room_at(c) != r or L.has_room(c) != true:
					cells_ok = false
				# 每一扇门对面都有回程的门, 开在同一段公共边的正中间、两边的地面都够得着
				for door in L.doors_from(c):
					var back: DungeonLayout.Door = null
					for other in L.doors_from(door.to):
						if other.dir == DungeonLayout.opposite(door.dir) and other.to == c and is_equal_approx(other.at, door.at):
							back = other
					if back == null or not _door_on_ground(L, door):
						doors_ok = false
					# 任务 62: 锚格在自己房间里; 一个方向最多一扇门; 门只连锚格相邻的房间、开在两间的边上和公共边的正中; 锚格相邻的一定有门
					if L.room_at(r.anchor_cell()) != r:
						map_ok = false
					for dir: int in DungeonLayout.DIRS:
						if L.door_count(c, dir) > 1:
							map_ok = false
					for gate in L.doors_from(c):
						if not L.anchors_touch(c, gate.to) or not _door_on_rim(L, gate) or not _door_centred(L, gate):
							map_ok = false
					for o in L.cells:
						if o != c and L.anchors_touch(c, o) and not L.neighbors(c).has(o):
							map_ok = false
			# 单元不重叠: 各个房间的单元数加起来 = 占掉的单元数
			if units != L.unit_count():
				cells_ok = false
			# 起点房和 Boss 房都是尽头: 各只有一扇门; Boss 房固定 3 x 2
			if L.start_cell == L.boss_cell or L.neighbor_count(L.start_cell) != 1 or L.neighbor_count(L.boss_cell) != 1:
				ends_ok = false
			# (实现坏了的时候起点房 / Boss 房可能不在布局里: 先判空, 要的是一项红不是脚本错误)
			var boss := L.room(L.boss_cell)
			var start_room := L.room(L.start_cell)
			if boss == null or start_room == null:
				boss_ok = false
			elif boss.size != DungeonLayout.BOSS_SIZE or boss.kind != RoomDef.Kind.BOSS or start_room.kind != RoomDef.Kind.START:
				boss_ok = false
			# 精英房 / 奇遇房的个数: 要多少有多少(房间够多), 奇遇房都是一格
			if n_elite != elites or n_event != events:
				kinds_ok = false
			# Boss 房比别的每一间都深(旁边的分支再深也深不过它)。它的邻居(最后一个名额的房间)和别的房间并列是可以的:
			# Boss 房比它再深一步。这样的地城很常见, 挑最后一个名额的时候别把并列的也否了
			# (实现坏了的时候可能有房间连不上: distances_from 里没有它, 先判有再取, 要的是一项红不是脚本错误)
			var depth: Dictionary = L.distances_from(L.start_cell)
			var near_boss: Array[Vector2i] = L.neighbors(L.boss_cell)
			if not depth.has(L.boss_cell) or near_boss.size() != 1:
				deepest_ok = false
			else:
				var last: Vector2i = near_boss[0]
				var others := 0
				for c in L.cells:
					if c == L.boss_cell:
						continue
					if not depth.has(c) or int(depth[c]) >= int(depth[L.boss_cell]):
						deepest_ok = false
					if c != last:
						others = maxi(others, int(depth.get(c, 0)))
				if int(depth[last]) == others:
					ties += 1
			# 起点房贴着网格的一条边, Boss 房贴着对面那条边
			var s := L.start_cell
			var b := boss.rect() if boss != null else Rect2i()
			var on_top := s.y == 0
			var on_bottom := s.y == L.grid_size.y - 1
			var on_left := s.x == 0
			var on_right := s.x == L.grid_size.x - 1
			var across := (on_top and b.end.y == L.grid_size.y) or (on_bottom and b.position.y == 0) \
				or (on_left and b.end.x == L.grid_size.x) or (on_right and b.position.x == 0)
			if not across:
				edges_ok = false
			# (实现坏了的时候起点房可能没有门: 先判空, 要的是一项红不是脚本错误)
			var out: Array[DungeonLayout.Door] = L.doors_from(L.start_cell)
			if not out.is_empty():
				dir_seen[out[0].dir] = true
	_check(connected, "LAYOUT: %d random layouts (9 / 16 / 25 rooms) are all connected - every room reachable from the start" % total)
	_check(count_ok and no_fallback, "LAYOUT: the requested room count is produced when the grid has room for it (no fallback to free growth)")
	_check(cells_ok, "LAYOUT: no duplicate ids, every room inside the grid, no two rooms share a unit")
	_check(shapes_ok, "LAYOUT: every room is a rectangle of 1 ~ 9 units with sides of at most 3; event rooms are 1 x 1")
	_check(ends_ok and boss_ok, "LAYOUT: the start room and the boss room are both dead ends (one door each); the boss room is 3 x 2")
	_check(kinds_ok, "LAYOUT: as many elite / event rooms as requested are marked")
	_check(doors_ok, "LAYOUT: every door has its counterpart on the other side, at the same spot, over both rooms' ground")
	_check(map_ok, "LAYOUT: rooms connect by their anchor cells - at most one door per side, only between rooms whose anchors are adjacent (and every such pair has its door), each door on the rim of both rooms and in the middle of their shared edge")
	_check(edges_ok, "LAYOUT: the start room sits on one edge of the grid and the boss room on the opposite edge")
	_check(deepest_ok, "LAYOUT: the boss room is deeper than every other room in every layout (side branches never run past it)")
	_check(dir_seen.size() == 4, "LAYOUT: random layouts leave the start room in all four directions (%d seen)" % dir_seen.size())
	_check(ties >= 200, "LAYOUT: the boss room's neighbour may tie in depth with another room (the boss is one step deeper still) - such layouts are common, so the last slot only has to be no shallower than the deepest room  [%d of %d tie]" % [ties, total])
	_test_layout_search()
	# 超出的个数有多少放多少: 5 个房间的地城(起点 / Boss 之外只有 3 个普通房)放不下 3 + 3
	var few := DungeonLayout.generate(5, Vector2i(7, 6), 9, 3, 3)
	var few_kinds := 0
	for c in few.cells:
		if few.room(c).kind == RoomDef.Kind.ELITE or few.room(c).kind == RoomDef.Kind.EVENT:
			few_kinds += 1
	_check(few.room_count() == 5 and few_kinds == 3, "LAYOUT: a 5-room dungeon has room for only three elite / event rooms when six are asked for (%d)" % few_kinds)
	# 确定性
	var a := DungeonLayout.generate(9, Vector2i(8, 6), 42, 1, 1)
	var b := DungeonLayout.generate(9, Vector2i(8, 6), 42, 1, 1)
	_check(a.to_ascii() == b.to_ascii() and a.start_cell == b.start_cell and a.boss_cell == b.boss_cell, "LAYOUT: the same seed reproduces the same layout")
	_check(DungeonLayout.generate(9, Vector2i(8, 6), 42).to_ascii() != DungeonLayout.generate(9, Vector2i(8, 6), 43).to_ascii(), "LAYOUT: different seeds give different layouts")
	# 网格太小: 放不下就提前停下, 仍然连通(不走留位置的长法, fell_back)
	var small := DungeonLayout.generate(9, Vector2i(2, 2), 5)
	_check(small.room_count() < 9 and small.is_fully_connected() and small.fell_back, "LAYOUT: a grid too small for the room count stops when full (%d rooms) and stays connected" % small.room_count())
	var two := DungeonLayout.generate(2, Vector2i(6, 4), 5)
	_check(two.room_count() == 2 and not two.fell_back and two.neighbors(two.start_cell).has(two.boss_cell) and two.room(two.boss_cell).size == DungeonLayout.BOSS_SIZE, "LAYOUT: a 2-room dungeon is the start room next to a 3 x 2 boss room")
	# 单房间: 既是起点也是 Boss 房(3 x 2), 没有门
	var one := DungeonLayout.generate(1, Vector2i(5, 5), 3)
	_check(one.room_count() == 1 and one.start_cell == one.boss_cell and one.room(one.boss_cell).kind == RoomDef.Kind.BOSS and one.room(one.boss_cell).size == DungeonLayout.BOSS_SIZE and one.neighbors(one.start_cell).is_empty(), "LAYOUT: a single-room dungeon is a 3 x 2 boss room with no doors")
	# 手工布局(一格一个房间)
	var hand := DungeonLayout.from_cells([Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)], Vector2i(0, 0), Vector2i(1, 1))
	_check(hand.is_fully_connected() and hand.neighbors(Vector2i(1, 0)).size() == 2 and hand.has_door(Vector2i(0, 0), DungeonLayout.Dir.RIGHT) and not hand.has_door(Vector2i(0, 0), DungeonLayout.Dir.LEFT), "LAYOUT: from_cells builds a hand-made layout with doors by adjacency")
	_check(not DungeonLayout.from_cells([Vector2i(0, 0), Vector2i(2, 0)], Vector2i(0, 0), Vector2i(2, 0)).is_fully_connected(), "LAYOUT: a disconnected hand-made layout is reported as not connected")
	var dist: Dictionary = hand.distances_from(Vector2i(0, 0))
	_check(dist[Vector2i(1, 0)] == 1 and dist[Vector2i(1, 1)] == 2 and dist.size() == 3, "LAYOUT: distances follow the doors")
	# 手工摆不同大小的房间(_patch_layout):
	#   SSS 1
	#   .2BB
	var big := _patch_layout()
	var pa := big.room(Vector2i(0, 0))
	_check(pa.size == Vector2i(3, 1) and pa.units() == 3 and pa.marker() == "S" and pa.kind_name() == "START" and big.room_at(Vector2i(2, 0)) == pa and big.room_at(Vector2i(1, 2)) == null, "LAYOUT: from_rooms keeps each room's size; room_at finds the room from any of its units")
	_check(big.unit_count() == 7 and big.room_count() == 4 and big.bounds() == Rect2i(0, 0, 4, 2) and big.to_ascii() == "SSS1\n.2BB", "LAYOUT: unit_count / room_count / bounds / to_ascii for rooms of different sizes  [%s]" % big.to_ascii().replace("\n", " / "))
	# 门按锚格算(任务 62): 每个房间的锚格是它最居中的那个单元——起点房 (1, 0)、右上那一格 (3, 0)、下面那格 (1, 1)、Boss 房 (2, 1)。
	# 起点房的锚格下面是那格 1 x 1: 一扇门(x = 1.5); 那格的右边是 Boss 房的锚格: 一扇门; 别的都贴着但锚格不相邻: 中间是墙, 没有门
	# (右上那一格挨着起点房的右上角和 Boss 房的右边, Boss 房挨着起点房的下边——都走不通)
	_check(big.door_count(Vector2i(0, 0), DungeonLayout.Dir.DOWN) == 1 and big.door_count(Vector2i(0, 0), DungeonLayout.Dir.RIGHT) == 0
		and big.door_count(Vector2i(3, 0), DungeonLayout.Dir.LEFT) == 0 and big.door_count(Vector2i(2, 1), DungeonLayout.Dir.UP) == 0 and big.neighbor_count(Vector2i(0, 0)) == 1,
		"LAYOUT: doors follow the anchor cells - the 3 x 1 room's anchor sits above the 1 x 1 room (one door), while the rooms merely touching its corner and its front get no door at all")
	_check(big.door_through(Vector2i(0, 0), DungeonLayout.Dir.DOWN, 1.6) != null and big.door_through(Vector2i(0, 0), DungeonLayout.Dir.DOWN, 1.6).to == Vector2i(1, 1)
		and big.door_through(Vector2i(0, 0), DungeonLayout.Dir.UP, 0.5) == null and big.door_through(Vector2i(0, 0), DungeonLayout.Dir.RIGHT, 0.5) == null,
		"LAYOUT: door_through picks the door on that side nearest to a position; a side with no door gives null")
	var side: DungeonLayout.Door = big.door_through(Vector2i(1, 1), DungeonLayout.Dir.RIGHT, 1.5)
	var down: DungeonLayout.Door = big.door_through(Vector2i(3, 0), DungeonLayout.Dir.DOWN, 3.0)
	_check(side != null and is_equal_approx(side.at, 1.0 + 464.0 / 720.0) and side.to == Vector2i(2, 1) and down == null,
		"LAYOUT: a door sits in the middle of the two rooms' shared edge (y = 464 within a unit row on a left / right side); a room touching another one's side without its anchor there gets no door")
	var before: Dictionary = big.distances_from(Vector2i(0, 0))
	_check(not big.is_fully_connected() and big.neighbors(Vector2i(1, 1)).has(Vector2i(2, 1)) and before.size() == 3 and before[Vector2i(2, 1)] == 2,
		"LAYOUT: before the hand-made door the top-right room is cut off - touching is not enough, only anchor neighbours connect")
	# 手工加的门(固定关卡用): 右上那一格和起点房贴着但走不通, 加一扇右门就通了; 两边各记一扇、位置相同
	big.add_door(Vector2i(0, 0), DungeonLayout.Dir.RIGHT, Vector2i(3, 0), 464.0 / 720.0)
	var right: DungeonLayout.Door = big.door_through(Vector2i(0, 0), DungeonLayout.Dir.RIGHT, 0.5)
	var back: DungeonLayout.Door = big.door_through(Vector2i(3, 0), DungeonLayout.Dir.LEFT, 0.5)
	_check(big.door_count(Vector2i(0, 0), DungeonLayout.Dir.RIGHT) == 1 and big.door_count(Vector2i(0, 0), DungeonLayout.Dir.DOWN) == 1 and right != null and back != null
		and right.to == Vector2i(3, 0) and back.to == Vector2i(0, 0) and is_equal_approx(right.at, back.at) and is_equal_approx(right.at, 464.0 / 720.0)
		and big.neighbor_count(Vector2i(0, 0)) == 2 and big.is_fully_connected() and int(big.distances_from(Vector2i(0, 0))[Vector2i(3, 0)]) == 1,
		"LAYOUT: add_door puts in a hand-made door between two rooms whose anchors are not neighbours - both rooms record it at the same spot, it counts as a way through and the dungeon is connected")
	print("seed 42:\n", DungeonLayout.generate(9, Vector2i(8, 6), 42, 1, 1).to_ascii())

## 任务 62: 房间怎么连——按锚格。门只开在锚格相邻的两个房间之间(小地图上一格一个房间, 相通的边对着边), 房间从锚格长成矩形。
## 纯数据, 不开场景。考的是: 锚格(不写时取居中的单元 / 第四个参数 / anchor_cell)、Boss 房的锚格(_anchor_toward)、anchors_touch、
## map_bounds、贴着但走不通的房间; 生成出来的布局(度数限制房间能长多大、主路拐弯、大房间、贴着走不通的确实有);
## 网格太小时兜底的布局守同样的规矩; world.json 里每个地牢按自己的房间数和网格生成都健全
func _test_map_layout() -> void:
	# --- 锚格
	_check(RoomDef.centre_offset(Vector2i.ONE) == Vector2i.ZERO and RoomDef.centre_offset(Vector2i(3, 2)) == Vector2i(1, 0)
		and RoomDef.centre_offset(Vector2i(2, 1)) == Vector2i.ZERO and RoomDef.centre_offset(Vector2i(3, 3)) == Vector2i(1, 1),
		"MAP LAYOUT: a room without an anchor takes its most central unit (on an even side the left / top one)")
	var room := RoomDef.new(Vector2i(4, 7), Vector2i(3, 2))
	var pinned := RoomDef.new(Vector2i(4, 7), Vector2i(3, 2), RoomDef.Kind.NORMAL, Vector2i(2, 1))
	_check(room.anchor == Vector2i(1, 0) and room.anchor_cell() == Vector2i(5, 7) and pinned.anchor == Vector2i(2, 1) and pinned.anchor_cell() == Vector2i(6, 8),
		"MAP LAYOUT: anchor_cell is the room's corner plus its anchor - the middle by default, or wherever the fourth argument puts it")
	var spot := Rect2i(Vector2i(1, 3), Vector2i(3, 2))
	_check(DungeonLayout._anchor_toward(spot, Vector2i(0, 4)) == Vector2i(0, 1) and DungeonLayout._anchor_toward(spot, Vector2i(2, 2)) == Vector2i(1, 0)
		and DungeonLayout._anchor_toward(spot, Vector2i(2, 5)) == Vector2i(1, 1) and DungeonLayout._anchor_toward(spot, Vector2i(4, 3)) == Vector2i(2, 0),
		"MAP LAYOUT: the boss room's anchor is the unit of its reserved block that faces the main road's last cell - on the left, top, bottom or right of the block")

	# --- 贴着但走不通(手摆):   AAA B      起点 3 x 3, 锚格在右上角; B、C 各一格, 排在它的右边
	#                          AAA        起点 ↔ B、B ↔ C 相通; C 贴着起点的右边, 但起点的锚格不在那儿: 中间是墙
	#                          AAA C      小地图(一格一个房间):   S B
	#                                                           C
	var corner := DungeonLayout.from_rooms([
		RoomDef.new(Vector2i(0, 0), Vector2i(3, 3), RoomDef.Kind.START, Vector2i(2, 0)),
		RoomDef.new(Vector2i(3, 0), Vector2i.ONE, RoomDef.Kind.NORMAL),
		RoomDef.new(Vector2i(3, 1), Vector2i.ONE, RoomDef.Kind.BOSS),
	], Vector2i(0, 0), Vector2i(3, 1))
	var out: Array[DungeonLayout.Door] = corner.doors_from(Vector2i(0, 0))
	_check(corner.neighbors(Vector2i(0, 0)) == [Vector2i(3, 0)] and corner.neighbors(Vector2i(3, 1)) == [Vector2i(3, 0)] and out.size() == 1
		and out[0].dir == DungeonLayout.Dir.RIGHT and out[0].to == Vector2i(3, 0) and is_equal_approx(out[0].at, 464.0 / 720.0),
		"MAP LAYOUT: a 3 x 3 room with its anchor in the top-right corner connects to the one-cell room beside that corner (one door, y = 464) and not to the room touching its right side further down")
	_check(corner.is_fully_connected() and not corner.anchors_touch(Vector2i(0, 0), Vector2i(3, 1)) and corner.anchors_touch(Vector2i(0, 0), Vector2i(3, 0))
		and corner.map_bounds() == Rect2i(2, 0, 2, 2),
		"MAP LAYOUT: anchors_touch tells connected rooms apart from rooms that merely touch; map_bounds is the box of the anchors whatever the rooms' sizes")
	_check(DungeonLayout.from_rooms([RoomDef.new(Vector2i.ZERO)], Vector2i.ZERO, Vector2i.ZERO).map_bounds() == Rect2i(0, 0, 1, 1) and DungeonLayout.new().map_bounds() == Rect2i(),
		"MAP LAYOUT: one room makes a 1 x 1 map, no rooms an empty one")

	# --- 生成出来的布局: 度数限制房间能长多大(四面都有门的只能是一格, 左右都有门的宽 1, 上下都有门的高 1); 主路拐弯(拐角的房间:
	#    一个邻居横着、一个竖着); 4 个单元以上的大房间(不算 Boss 房); 贴着但走不通的房间对确实有
	var size_ok := true
	var rim_ok := true
	var centred_ok := true
	var touching := 0
	var corners := 0
	var big := 0
	var grown := 0
	var shapes := {}
	for seed_value in range(1, 101):
		for spec in [[9, Vector2i(8, 6)], [16, Vector2i(10, 8)], [25, Vector2i(14, 10)]]:
			var L := DungeonLayout.generate(spec[0], spec[1], seed_value, 1, 1)
			for c in L.cells:
				var r := L.room(c)
				var left := L.has_door(c, DungeonLayout.Dir.LEFT)
				var right := L.has_door(c, DungeonLayout.Dir.RIGHT)
				var up := L.has_door(c, DungeonLayout.Dir.UP)
				var down := L.has_door(c, DungeonLayout.Dir.DOWN)
				if (left and right and r.size.x != 1) or (up and down and r.size.y != 1) or (left and right and up and down and r.size != Vector2i.ONE):
					size_ok = false
				for door in L.doors_from(c):
					rim_ok = rim_ok and _door_on_rim(L, door)
					centred_ok = centred_ok and _door_centred(L, door)
				for o in L.cells:
					if o > c and DungeonLayout._shares_edge(r.rect(), L.room(o).rect()) and not L.neighbors(c).has(o):
						touching += 1
				if r.kind == RoomDef.Kind.NORMAL or r.kind == RoomDef.Kind.ELITE:
					grown += 1
					shapes[r.size] = true
					if r.units() >= 4:
						big += 1
					if L.neighbor_count(c) == 2 and ((left or right) and (up or down)):
						corners += 1
	_check(size_ok, "MAP LAYOUT: a room can only grow away from its doors - rooms with doors on both sides are one unit wide / deep, a room with doors on all four sides is 1 x 1")
	_check(rim_ok and centred_ok, "MAP LAYOUT: every door lies on the rim of both rooms (neither room grows past its neighbour's anchor) and in the middle of the edge they share")
	_check(touching > 0 and corners > 0 and big > 0 and shapes.size() == DungeonLayout.SHAPES.size(),
		"MAP LAYOUT: generated dungeons have rooms that touch without connecting (%d pairs), corner rooms where the main road turns (%d) and big rooms of 4+ units (%d of %d ordinary rooms), in all nine shapes" % [touching, corners, big, grown])

	# --- 手工加的门按方向、位置排好: 同一条边上先加位置大的、后加位置小的, 从两头的房间读出来都是从小到大
	var sorted := _wide_layout()
	sorted.add_door(Vector2i(1, 2), DungeonLayout.Dir.RIGHT, Vector2i(3, 1), 2.9)
	sorted.add_door(Vector2i(1, 2), DungeonLayout.Dir.RIGHT, Vector2i(3, 1), 2.1)
	var order_ok := true
	var order_text := ""
	for c in [Vector2i(1, 2), Vector2i(3, 1)]:
		var sorted_doors := sorted.doors_from(c)
		order_ok = order_ok and sorted_doors.size() == 4
		order_text += "%s: " % c
		for i in sorted_doors.size():
			if i > 0:
				order_ok = order_ok and (sorted_doors[i - 1].dir < sorted_doors[i].dir or (sorted_doors[i - 1].dir == sorted_doors[i].dir and sorted_doors[i - 1].at <= sorted_doors[i].at))
			order_text += "%d@%.2f " % [sorted_doors[i].dir, sorted_doors[i].at]
	_check(order_ok, "MAP LAYOUT: hand-made doors stay sorted by direction and position on both sides  [%s]" % order_text)

	# --- 网格太小的时候兜底长出来的布局守同样的规矩; 起点 / Boss 房 / 精英房也都有一份(房间的个数不够就少放)
	var free_ok := true
	var free_n := 0
	for g in [[2, 2], [3, 3], [4, 3], [5, 4]]:
		for seed_value in range(1, 21):
			var L := DungeonLayout.generate(9, Vector2i(g[0], g[1]), seed_value, 1, 1)
			if L.fell_back:
				free_n += 1
			if L.room_count() >= 2 and (L.room(L.boss_cell) == null or L.room(L.boss_cell).kind != RoomDef.Kind.BOSS or L.room(L.start_cell).kind != RoomDef.Kind.START \
					or not L.is_fully_connected()):
				free_ok = false
			var kinds := {}
			for c in L.cells:
				kinds[L.room(c).kind] = int(kinds.get(L.room(c).kind, 0)) + 1
			if int(kinds.get(RoomDef.Kind.BOSS, 0)) != 1 or int(kinds.get(RoomDef.Kind.START, 0)) != 1 \
					or int(kinds.get(RoomDef.Kind.ELITE, 0)) != mini(1, L.room_count() - 2 - int(kinds.get(RoomDef.Kind.EVENT, 0))):
				free_ok = false
			for c in L.cells:
				if L.room_at(L.room(c).anchor_cell()) != L.room(c):
					free_ok = false
				for door in L.doors_from(c):
					if not L.anchors_touch(c, door.to) or not _door_on_ground(L, door) or not _door_on_rim(L, door) or not _door_centred(L, door):
						free_ok = false
				for dir: int in DungeonLayout.DIRS:
					if L.door_count(c, dir) > 1:
						free_ok = false
				for o in L.cells:
					if o != c and L.anchors_touch(c, o) and not L.neighbors(c).has(o):
						free_ok = false
	_check(free_n > 0 and free_ok, "MAP LAYOUT: layouts grown without a reserved boss room (%d of 80, grids of 2 x 2 ~ 5 x 4) follow the same rules - doors only between anchor neighbours, at most one per side, on the rim, in the middle of the shared edge - and still have one start room, one boss room and as many elite rooms as fit" % free_n)

	# --- 配置里每个地牢按自己的房间数 / 网格 / 精英房数 / 奇遇房数生成: 都是健全的(不兜底)
	WorldDB.ensure_loaded()
	var config_ok := true
	var why := ""
	var config_n := 0
	for a in WorldDB.areas():
		for d in a.dungeons:
			config_n += 1
			for seed_value in range(1, 11):
				var L := DungeonLayout.generate(d.room_count, d.grid_size, seed_value, d.elite_rooms, d.event_rooms)
				if L.fell_back or not _layout_is_sound(L, d.room_count, d.elite_rooms, d.event_rooms):
					config_ok = false
					why += "%s(seed %d) " % [d.id, seed_value]
	_check(config_n >= 50 and config_ok, "MAP LAYOUT: every dungeon in world.json (%d) generates soundly from its own room count, grid and elite / event rooms, 10 seeds each  [%s]" % [config_n, why])

## 这扇门是不是开在两边的房间的边上: 两个房间谁也没越过对方的锚格(越过去就得压到它)——所以从一间走进门洞就是另一间
func _door_on_rim(L: DungeonLayout, door: DungeonLayout.Door) -> bool:
	var a: Rect2i = L.room(door.from).rect()
	var b: Rect2i = L.room(door.to).rect()
	var from: Vector2i = L.room(door.from).anchor_cell()
	var to: Vector2i = L.room(door.to).anchor_cell()
	match door.dir:
		DungeonLayout.Dir.RIGHT:
			return a.end.x == to.x and b.position.x == to.x and to == from + Vector2i.RIGHT
		DungeonLayout.Dir.LEFT:
			return a.position.x == to.x + 1 and b.end.x == to.x + 1 and to == from + Vector2i.LEFT
		DungeonLayout.Dir.DOWN:
			return a.end.y == to.y and b.position.y == to.y and to == from + Vector2i.DOWN
		DungeonLayout.Dir.UP:
			return a.position.y == to.y + 1 and b.end.y == to.y + 1 and to == from + Vector2i.UP
	return false

## 这扇门是不是开在两个房间公共边的正中间(左右门在地面上, 所以往下挪后墙和前立面差的一半)
func _door_centred(L: DungeonLayout, door: DungeonLayout.Door) -> bool:
	var a: Rect2i = L.room(door.from).rect()
	var b: Rect2i = L.room(door.to).rect()
	if DungeonLayout.is_horizontal(door.dir):
		var lo := maxi(a.position.y, b.position.y)
		var hi := mini(a.end.y, b.end.y)
		return lo < hi and is_equal_approx(door.at, float(lo + hi) * 0.5 + (DungeonLayout.WALL_DEPTH - DungeonLayout.FRONT_DEPTH) * 0.5 / DungeonLayout.UNIT.y)
	var lo := maxi(a.position.x, b.position.x)
	var hi := mini(a.end.x, b.end.x)
	return lo < hi and is_equal_approx(door.at, float(lo + hi) * 0.5)

## 生成的布局是不是一个"正常"的地城(没兜底的时候每次都得是): 房间数够、连通、起点房和 Boss 房各只有一扇门、
## Boss 房是网格放得下的形状、Boss 房比别的每一间都深、奇遇房都是一格、精英房 / 奇遇房有多少放多少
func _layout_is_sound(L: DungeonLayout, want: int, elites: int, events: int) -> bool:
	# 起点房和 Boss 房之外的房间里放奇遇房, 剩下的普通房里放精英房: 个数不够就有多少放多少
	var want_events := mini(events, want - 2)
	var want_elites := mini(elites, want - 2 - want_events)
	if L.room_count() != want or not L.is_fully_connected():
		return false
	if L.neighbor_count(L.start_cell) != 1 or L.neighbor_count(L.boss_cell) != 1:
		return false
	if L.room(L.boss_cell).size != DungeonLayout._boss_shape_in(L.grid_size) or L.room(L.boss_cell).kind != RoomDef.Kind.BOSS:
		return false
	if L.room(L.start_cell).kind != RoomDef.Kind.START:
		return false
	var depth: Dictionary = L.distances_from(L.start_cell)
	var n_elite := 0
	var n_event := 0
	for c in L.cells:
		if c != L.boss_cell and int(depth[c]) >= int(depth[L.boss_cell]):
			return false
		match L.room(c).kind:
			RoomDef.Kind.ELITE:
				n_elite += 1
			RoomDef.Kind.EVENT:
				n_event += 1
				if L.room(c).size != Vector2i.ONE:
					return false
	return n_elite == want_elites and n_event == want_events

## 一批生成的布局: 兜底的有几个、不正常的有几个(没兜底的逐个按 _layout_is_sound 查)、最慢的一个用了几毫秒
func _audit_layouts(rooms: int, grid: Vector2i, elites: int, events: int, seeds: int) -> Array:
	var fell := 0
	var bad: Array[int] = []
	var worst_ms := 0
	for seed_value in range(1, seeds + 1):
		var t := Time.get_ticks_usec()
		var L := DungeonLayout.generate(rooms, grid, seed_value, elites, events)
		worst_ms = maxi(worst_ms, (Time.get_ticks_usec() - t) / 1000)
		if L.fell_back:
			fell += 1
		elif not _layout_is_sound(L, rooms, elites, events):
			bad.append(seed_value)
	return [fell, bad, worst_ms]

## 小地城不再兜底(长不到就退一步重长; 对面那条边跨不到就试别处够得着的位置), Boss 房比别的每一间都深;
## 网格连地城都装不下的时候照旧兜底。纯数据, 不开场景
func _test_layout_search() -> void:
	# 2 ~ 9 个房间的地城在 5 x 5 ~ 8 x 6 的网格里, 带一个精英房和一个奇遇房(和测试数据一样): 40 个种子一个都不兜底,
	# 每个都是正常的地城。以前 8 x 6 里 3 个房间的地城有 16% 兜底、5 x 5 里 9 个房间的地城有一多半兜底
	var specs := [[5, 5], [6, 5], [7, 6], [8, 6]]
	var fell := 0
	var bad: Array[String] = []
	var worst := 0
	for rooms in range(2, 10):
		for g in specs:
			var a: Array = _audit_layouts(rooms, Vector2i(g[0], g[1]), 1, 1, 40)
			fell += a[0]
			worst = maxi(worst, a[2])
			if not (a[1] as Array).is_empty():
				bad.append("%dr %dx%d seeds %s" % [rooms, g[0], g[1], a[1]])
	_check(fell == 0 and bad.is_empty(), "LAYOUT SEARCH: dungeons of 2 ~ 9 rooms in 5 x 5 ~ 8 x 6 grids never fall back over 40 seeds each, and every one is sound (one door on each end, the boss room deepest)  [fell back %d, unsound %s, slowest %d ms]" % [fell, bad, worst])
	# 不带精英房 / 奇遇房(房间都是随机的大小): 5 个房间以内的一样一个都不兜底; 9 个房间的在 5 x 5 里偶尔还兜底(网格太挤), 但很少
	var few_fell := 0
	var few_bad := true
	for rooms in [2, 3, 4, 5, 7]:
		for g in specs:
			var a: Array = _audit_layouts(rooms, Vector2i(g[0], g[1]), 0, 0, 20)
			if rooms < 7:
				few_fell += a[0]
			few_bad = few_bad and (a[1] as Array).is_empty()
	var tight: Array = _audit_layouts(9, Vector2i(5, 5), 0, 0, 40)
	_check(few_fell == 0 and few_bad and tight[0] <= 3 and (tight[1] as Array).is_empty(), "LAYOUT SEARCH: without elite / event rooms small dungeons never fall back either; nine rooms in a 5 x 5 grid (nine big rooms in 25 units) still give way now and then but rarely  [nine rooms: %d of 40 fell back]" % tight[0])
	# 地城太小、跨不到对面那条边: 3 ~ 4 个房间的地城在 10 x 8 / 14 x 10 里以前必然兜底(中间的房间够不着对面那条边),
	# 现在把留给 Boss 房的位置挪到够得着的地方, 一样是正常的地城
	var tiny_fell := 0
	var tiny_bad: Array[String] = []
	for rooms in [3, 4]:
		for g in [[10, 8], [14, 10]]:
			for e in [0, 1]:
				var a: Array = _audit_layouts(rooms, Vector2i(g[0], g[1]), e, e, 12)
				tiny_fell += a[0]
				if not (a[1] as Array).is_empty():
					tiny_bad.append("%dr %dx%d e%d seeds %s" % [rooms, g[0], g[1], e, a[1]])
	_check(tiny_fell == 0 and tiny_bad.is_empty(), "LAYOUT SEARCH: 3 ~ 4 room dungeons in 10 x 8 / 14 x 10 grids are generated without falling back - the boss room is reserved somewhere the rooms can reach  [fell back %d, unsound %s]" % [tiny_fell, tiny_bad])
	# 随机挑的都是真的随机: 3 个房间的地城在 8 x 6 里 200 个种子有 60 多种不同的布局(留给 Boss 房的位置总挑第一个是 15 种、
	# 起点房总挑第一个是 6 种); 9 个房间的地城里普通房的大小 9 种都有, 挑到大的放不下才换小的, 所以 3 x 3 的反而比 1 x 1 的少
	# (总挑最大的: 3 x 3 占三成、1 x 1 占 3%)
	var seen := {}
	for seed_value in range(1, 201):
		var L := DungeonLayout.generate(3, Vector2i(8, 6), seed_value, 1, 1)
		seen["%s|S%s|B%s" % [L.to_ascii(), L.start_cell, L.boss_cell]] = true
	_check(seen.size() >= 40, "LAYOUT SEARCH: different seeds give different dungeons - three rooms in an 8 x 6 grid come in %d different layouts over 200 seeds" % seen.size())
	var sizes := {}
	for seed_value in range(1, 201):
		var L := DungeonLayout.generate(9, Vector2i(8, 6), seed_value, 1, 1)
		for c in L.cells:
			var r := L.room(c)
			if r.kind == RoomDef.Kind.NORMAL or r.kind == RoomDef.Kind.ELITE:
				sizes[r.size] = int(sizes.get(r.size, 0)) + 1
	_check(sizes.size() == DungeonLayout.SHAPES.size() and int(sizes[Vector2i(3, 3)]) < int(sizes[Vector2i.ONE]),
		"LAYOUT SEARCH: room shapes are picked at random and only shrink when they do not fit - all nine sizes show up, and 3 x 3 rooms are fewer than 1 x 1 ones  [3 x 3: %d, 1 x 1: %d of %d]" % [
		int(sizes.get(Vector2i(3, 3), 0)), int(sizes.get(Vector2i.ONE, 0)), sizes.values().reduce(func(a: int, b: int) -> int: return a + b, 0)])
	# 能长的地方按权重随机排次序(_order): 池子里一个单元重复几次就是权重几。a 重复 3 次、b 1 次: 每次各出现一次, 1000 次里 a 排在前面
	# 的占七成五左右(不打乱就是 100%)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var a := Vector2i(1, 1)
	var b := Vector2i(2, 2)
	var pool: Array[Vector2i] = [a, a, a, b]
	var first := 0
	var once_ok := true
	for i in 1000:
		var order := DungeonLayout._order(pool, rng)
		once_ok = once_ok and order.size() == 2 and order.has(a) and order.has(b)
		if not order.is_empty() and order[0] == a:
			first += 1
	_check(once_ok and first >= 650 and first <= 850, "LAYOUT SEARCH: _order shuffles the frontier by weight - each cell once, a cell repeated three times against one leads the order about three times in four  [%d of 1000]" % first)
	# 够得着的距离(_reach: 从挨着已有房间的一格出发, 剩下的名额最多够得着多远 = 隔着几个空单元)。
	# 长格子的时候每个房间都是一格(任务 62): 中间的格子让间隔缩短 1, 最后那一格得紧挨着目标——count 个名额最多跨过 count - 1 个空单元
	var reach_ok := DungeonLayout._reach(0) == 0 and DungeonLayout._reach(1) == 0 and DungeonLayout._reach(2) == 1 \
		and DungeonLayout._reach(3) == 2 and DungeonLayout._reach(8) == 7
	_check(reach_ok, "LAYOUT REACH: how far the remaining cells can reach - every cell closes one unit of gap and the last one has to land beside the target, so n cells cross n - 1 empty units at most  [%s / %s / %s]" % [
		DungeonLayout._reach(1), DungeonLayout._reach(3), DungeonLayout._reach(8)])
	# _in_reach 按它判(下面写的都是目标和 (0, 0) 之间隔着的空单元数): 一个名额只够得着紧挨着自己的目标(间隔 (0, 0)), 隔着一个空单元的够不着;
	# 两个名额够得着间隔 (1, 0) / (0, 1) 的, 够不着 (1, 1) 的(两个方向加起来 2 个)、(3, 0) 的; 四个名额够得着 (2, 1)、(3, 0),
	# 够不着 (2, 2)、(4, 0)。间隔在四个方向上都一样算
	var from := Vector2i.ZERO
	var one := DungeonLayout._reach(1)
	var two := DungeonLayout._reach(2)
	var four := DungeonLayout._reach(4)
	_check(DungeonLayout._in_reach(from, Rect2i(Vector2i(-1, 0), Vector2i.ONE), one) and DungeonLayout._in_reach(from, Rect2i(Vector2i(0, -1), Vector2i.ONE), one) \
		and not DungeonLayout._in_reach(from, Rect2i(Vector2i(0, 2), Vector2i.ONE), one) and not DungeonLayout._in_reach(from, Rect2i(Vector2i(-2, 0), Vector2i.ONE), one) \
		and DungeonLayout._in_reach(from, Rect2i(Vector2i(2, 0), Vector2i.ONE), two) and DungeonLayout._in_reach(from, Rect2i(Vector2i(0, -2), Vector2i.ONE), two) \
		and not DungeonLayout._in_reach(from, Rect2i(Vector2i(2, 2), Vector2i.ONE), two) and not DungeonLayout._in_reach(from, Rect2i(Vector2i(4, 0), Vector2i.ONE), two) \
		and DungeonLayout._in_reach(from, Rect2i(Vector2i(3, 2), Vector2i.ONE), four) and DungeonLayout._in_reach(from, Rect2i(Vector2i(-4, 0), Vector2i.ONE), four) \
		and not DungeonLayout._in_reach(from, Rect2i(Vector2i(3, 3), Vector2i.ONE), four) and not DungeonLayout._in_reach(from, Rect2i(Vector2i(5, 0), Vector2i.ONE), four),
		"LAYOUT REACH: _in_reach bounds the total gap, the same way in all four directions (one cell only lands beside the target; two reach a gap of (1, 0) or (0, 1) but not (1, 1) or (3, 0); four reach (2, 1) and (3, 0) but not (2, 2) or (4, 0))")
	# 网格连地城都装不下: 照旧兜底(连 3 x 2 的 Boss 房都留不出位置来)
	var stuck := 0
	for g in [[2, 2], [3, 3], [2, 5]]:
		for seed_value in range(1, 11):
			if DungeonLayout.generate(9, Vector2i(g[0], g[1]), seed_value, 1, 1).fell_back:
				stuck += 1
	_check(stuck == 30, "LAYOUT SEARCH: a grid far too small for the room count still falls back to free growth (%d of 30)" % stuck)

## 这扇门是不是开在两边的地面上: 在 from 的那条边之内, 离两头的距离够一个单元的留白
func _door_on_ground(L: DungeonLayout, door: DungeonLayout.Door) -> bool:
	var a: Rect2i = L.room(door.from).rect()
	var b: Rect2i = L.room(door.to).rect()
	var horizontal := DungeonLayout.is_horizontal(door.dir)
	var lo := maxi(a.position.y, b.position.y) if horizontal else maxi(a.position.x, b.position.x)
	var hi := mini(a.end.y, b.end.y) if horizontal else mini(a.end.x, b.end.x)
	var span := DungeonLayout.UNIT.y if horizontal else DungeonLayout.UNIT.x
	var px := door.at * span
	# 左右门: 上下留 WALL_DEPTH / FRONT_DEPTH; 上下门: 左右留 MARGIN_X
	var top := DungeonLayout.WALL_DEPTH if horizontal else DungeonLayout.MARGIN_X
	var bottom := DungeonLayout.FRONT_DEPTH if horizontal else DungeonLayout.MARGIN_X
	return px >= lo * span + top - 0.01 and px <= hi * span - bottom + 0.01

# ---------------------------------------------------------------- 分格配置
func _test_lanes() -> void:
	var main := await _spawn_main()
	var arena: Arena = _room(main).arena
	var player := _player(main)
	var slime := _spawn_monster(main, "slime", Vector2(520, 416))
	# 按固定格数
	arena.lane_mode = Arena.LaneMode.FIXED_COUNT
	arena.lane_count = 8
	_check(arena.get_lane_count() == 8 and is_equal_approx(arena.get_lane_height(), 32.0), "FIXED_COUNT 8: 8 lanes x 32px  [%s]" % arena.describe_lanes())
	arena.lane_count = 4
	_check(arena.get_lane_count() == 4 and is_equal_approx(arena.get_lane_height(), 64.0), "FIXED_COUNT 4: 4 lanes x 64px  [%s]" % arena.describe_lanes())
	_check(arena.lane_of(336.0) == 0 and arena.lane_of(399.9) == 0 and arena.lane_of(400.0) == 1 and arena.lane_of(591.9) == 3, "FIXED_COUNT 4: lane boundaries follow")
	player.global_position = _at(main, Vector2(240, 396.0))
	slime.global_position = _at(main, Vector2(520, 404.0))
	_check(arena.lane_of(player.global_position.y) != arena.lane_of(slime.global_position.y), "lane_of uses the configured lanes (different lanes on either side of the y 400 boundary)")
	slime.global_position = _at(main, Vector2(520, 398.0))
	_check(arena.lane_of(player.global_position.y) == arena.lane_of(slime.global_position.y), "lane_of uses the configured lanes (same lane)")
	# 按固定格高
	arena.lane_mode = Arena.LaneMode.FIXED_HEIGHT
	arena.lane_height = 40.0
	_check(arena.get_lane_count() == 7 and is_equal_approx(arena.get_lane_height(), 40.0), "FIXED_HEIGHT 40px: 7 lanes, last one partial  [%s]" % arena.describe_lanes())
	_check(arena.lane_of(336.0) == 0 and arena.lane_of(375.9) == 0 and arena.lane_of(376.0) == 1 and arena.lane_of(416.0) == 2, "FIXED_HEIGHT: lane boundaries every 40px")
	_check(arena.lane_of(576.0) == 6 and arena.lane_of(591.9) == 6, "FIXED_HEIGHT: the last partial lane covers y 576~592")
	_check(is_equal_approx(arena.lane_rect(6).size.y, 16.0), "FIXED_HEIGHT: last lane is 16px deep")
	_check(arena.lane_of(1000.0) == 6 and arena.lane_of(-100.0) == 0, "out of range is clamped")
	arena.lane_height = 32.0
	_check(arena.get_lane_count() == 8, "FIXED_HEIGHT 32px: 8 lanes")
	# 恢复默认配置
	arena.lane_mode = Arena.LaneMode.FIXED_COUNT
	arena.lane_count = 8
	await _drop(main)

# ---------------------------------------------------------------- 精灵包围盒
func _test_bounds() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	player.global_position = _at(main, Vector2(400, 416))
	player.anim.pause()
	player.anim.sprite.frame = 0   # 精灵图的帧(SpriteAnim.sprite): 人物是精灵图, 直接看它的帧
	await _step(2)
	var b := player.bounds
	var foot := player.global_position
	_check(absf(b.end.y - foot.y) <= 1.0, "bbox bottom sits on the ground point (bottom=%.1f foot=%.1f)" % [b.end.y, foot.y])
	_check(b.size.y > 164.0 and b.size.y < 302.0, "bbox height follows the sprite (%.1f px)" % b.size.y)
	var left_gap := foot.x - b.position.x
	var right_gap := b.end.x - foot.x
	_check(absf(left_gap - right_gap) > 2.0, "idle frame is asymmetric (sword on the front side)")
	player.facing = -1
	await _step(2)
	var b2 := player.bounds
	_check(absf((foot.x - b2.position.x) - right_gap) <= 1.0 and absf((b2.end.x - foot.x) - left_gap) <= 1.0,
		"flip_h mirrors the bbox around the feet (before %.1f/%.1f, after %.1f/%.1f)" % [left_gap, right_gap, b2.end.x - foot.x, foot.x - b2.position.x])
	_check(absf(b2.size.x - b.size.x) <= 1.0, "mirrored bbox keeps the same size")
	# 攻击帧: 剑伸出去, 画面自己的框变宽了, 包围盒也不变——出招那一刻冻住的是身体(近战的判定区是另外放出去的 Strike, 不算包围盒)
	player.facing = 1
	await _step(2)
	var at_feet := func(r: Rect2) -> Rect2:   # 包围盒相对脚底(前冲会带着脚底往前走)
		return Rect2(r.position - player.global_position, r.size)
	var before: Rect2 = at_feet.call(player.bounds)
	player.start_attack(player.basic_combo[0])
	var drift := 0.0
	var live := before
	for i in 14:   # 0.1 ~ 0.22 秒是第一段的判定窗口
		await _step(1)
		var now: Rect2 = at_feet.call(player.bounds)
		for d in [now.position.x - before.position.x, now.end.x - before.end.x, now.position.y - before.position.y, now.end.y - before.end.y]:
			drift = maxf(drift, absf(d))
		live = at_feet.call(player.bounds_provider.get_world_rect())   # 画面自己的紧密框(没冻住的话包围盒会是它)
	_check(player.state == Entity.State.ATTACK and live.end.x > before.end.x + 15.0 and drift <= 0.01,
		"ATTACK: swinging does not change the bbox - it stays the body it was when the attack began, even while the sprite's own box reaches %.0f px further (moved %.1f px)" % [live.end.x - before.end.x, drift])
	await _step(20)   # 0.42 秒的动作播完, 回到站立
	player.anim.pause()
	player.anim.sprite.frame = 1   # 站立的第 2 帧: 身子高 1 像素——站立 4 帧里有 2 帧和出招前那帧形状一样, 得停在一帧不一样的上量
	await _step(1)
	var after: Rect2 = at_feet.call(player.bounds)
	var sprite_now: Rect2 = at_feet.call(player.bounds_provider.get_world_rect())
	_check(player.state != Entity.State.ATTACK and sprite_now != before and after == sprite_now,
		"ATTACK: once the attack is over the bbox follows the sprite again (idle frame 2: %s; still frozen would be %s)" % [sprite_now, before])

	# 连击接下一段的时候转身: 冻住的那块跟着镜像, 不重新量(那时候画面已经是攻击动作了)
	player.start_attack(player.basic_combo[0])
	await _step(8)
	var body_r: Rect2 = at_feet.call(player.bounds)
	player.facing = -1
	player.chain_attack(player.basic_combo[1])
	await _step(1)
	var body_l: Rect2 = at_feet.call(player.bounds)
	_check(player.state == Entity.State.ATTACK and is_equal_approx(body_l.position.x, -body_r.end.x) and is_equal_approx(body_l.end.x, -body_r.position.x)
		and body_l.size == body_r.size,
		"ATTACK: turning around while chaining mirrors the frozen body with the player (%.1f..%.1f -> %.1f..%.1f from the feet)" % [body_r.position.x, body_r.end.x, body_l.position.x, body_l.end.x])
	await _step(30)   # 第二段播完
	player.facing = -1
	await _step(2)
	var left_before: Rect2 = at_feet.call(player.bounds)
	player.start_attack(player.basic_combo[0])
	var left_drift := 0.0
	for i in 10:
		await _step(1)
		var now_l: Rect2 = at_feet.call(player.bounds)
		left_drift = maxf(left_drift, maxf(absf(now_l.position.x - left_before.position.x), absf(now_l.end.x - left_before.end.x)))
	_check(player.state == Entity.State.ATTACK and left_drift <= 0.01,
		"ATTACK: attacking facing left the bbox stays put too (%.1f..%.1f from the feet; moved %.1f px)" % [left_before.position.x, left_before.end.x, left_drift])
	await _drop(main)

# ---------------------------------------------------------------- 地形卡位
func _test_terrain() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var world: Node2D = _room(main).world
	var arena: Arena = _room(main).arena
	var battle: BattleSpace = main.get_node("Battle")
	# 人物与怪物之间不卡位: 同格直接穿过
	var slime := _spawn_monster(main, "slime", Vector2(560, 416))
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	await _step(2)
	Input.action_press("move_right")
	await _step(90)
	Input.action_release("move_right")
	_check(player.global_position.x > slime.global_position.x + 60.0, "PLAYER vs MONSTER: walks straight through a same-lane slime (x=%.1f vs %.1f)" % [player.global_position.x, slime.global_position.x])
	_check(absf(slime.global_position.x - 560.0) < 0.01, "PLAYER vs MONSTER: the slime is not pushed")
	# 地形卡位
	var obstacle := Obstacle.new()
	obstacle.size = Vector2(219, 176)
	obstacle.position = _at(main, Vector2(600, 384))
	world.add_child(obstacle)
	await _step(1)
	_check(battle.obstacles.has(obstacle), "obstacle is registered")
	player.global_position = _at(main, Vector2(400, 416))
	await _step(2)
	Input.action_press("move_right")
	await _step(60)
	Input.action_release("move_right")
	_check(absf((player.global_position.x + player.footprint.x * 0.5) - 600.0) <= 1.0, "TERRAIN: stops at the obstacle's left edge (footprint right=%.1f, obstacle left=600)" % (player.global_position.x + player.footprint.x * 0.5))
	_check(not player.footprint_at(player.global_position).intersects(obstacle.footprint()), "TERRAIN: footprint stays outside the obstacle")
	# 斜着撞上去: 被挡住的那一轴停下, 另一轴继续 -> 沿边缘滑动并绕过拐角
	player.global_position = _at(main, Vector2(640, 360))
	await _step(2)
	var clean := true
	Input.action_press("move_right")
	Input.action_press("move_down")
	# 帧数是按移速 905 量的(8 帧 / 32 帧); 任务 61 移速减半之后翻倍, 走过的路和原来一样
	for i in 16:
		await _step(1)
		if player.footprint_at(player.global_position).intersects(obstacle.footprint()):
			clean = false
	# 纵深那一轴已经贴在障碍后边缘停住, 横向那一轴还在继续走
	_check(clean and absf(player.global_position.y - 367.0) <= 1.0 and player.global_position.x > 695.0 and player.global_position.x < 852.5,
		"TERRAIN: slides along the obstacle's back edge (x=%.1f y=%.1f)" % [player.global_position.x, player.global_position.y])
	for i in 64:
		await _step(1)
		if player.footprint_at(player.global_position).intersects(obstacle.footprint()):
			clean = false
	Input.action_release("move_right")
	Input.action_release("move_down")
	_check(clean, "TERRAIN: footprint never enters the obstacle while sliding")
	_check(player.global_position.x > 852.0 and player.global_position.y > 384.0, "TERRAIN: rounds the corner and keeps going (x=%.1f y=%.1f)" % [player.global_position.x, player.global_position.y])
	# 场地边界也是地形: 包围盒不会跑出地面区域(单房间布局没有门, 四边都是墙)
	Input.action_press("move_left")
	await _step(150)
	Input.action_release("move_left")
	var r := arena.ground_rect()
	_check(player.bounds.position.x >= r.position.x - 0.01, "TERRAIN: arena border stops the player (bbox left=%.1f, arena left=%.1f)" % [player.bounds.position.x, r.position.x])
	# 一开始就站在障碍里(出生点 / 被击退进来): 允许移动出去, 不会卡死
	player.global_position = _at(main, Vector2(640, 416))
	await _step(2)
	Input.action_press("move_up")
	await _step(40)
	Input.action_release("move_up")
	_check(player.global_position.y <= 336.01, "TERRAIN: can walk out when starting inside an obstacle (y=%.1f)" % player.global_position.y)
	await _drop(main)

# ---------------------------------------------------------------- 命中规则(任务 64: 地上的范围 + 受击圆 + 高度)
func _test_hit_rule() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var slime := _spawn_monster(main, "slime", Vector2(470, 416))
	var ogre := _spawn_monster(main, "ogre", Vector2(1200, 416))
	var battle: BattleSpace = main.get_node("Battle")
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	await _step(2)
	var hp0: int = slime.hp
	await _tap_attack()
	_check(slime.hp == hp0 - _damage(player, slime, player.basic_combo[0]), "SAME SPOT: slash hits the slime (hp %d -> %d)" % [hp0, slime.hp])
	_check(battle.hits_dealt == 1, "hit counted once")
	await _step(30)
	slime.hp = hp0
	slime.global_position = _at(main, Vector2(1200, 416))   # 史莱姆挪开
	# 食人魔隔着格线、但只隔 54 像素(人物在 Y1, 它的脚在 Y2): 老规则不同格打不着, 现在看受击圆——人物的纵深范围够得着它
	var ogre_hp: int = ogre.hp
	ogre.global_position = _at(main, Vector2(470, 470))
	ogre.facing = -1
	await _step(2)
	await _tap_attack()
	_check(ogre.hp == ogre_hp - _damage(player, ogre, player.basic_combo[0]) and slime.hp == hp0,
		"ACROSS THE LANE LINE: the ogre 54 px nearer, in the next lane, is still inside the slash's depth range (ogre %d->%d, slime %d->%d)" % [ogre_hp, ogre.hp, hp0, slime.hp])
	await _step(30)
	ogre_hp = ogre.hp
	# 再往下挪到纵深范围之外(96 像素: 它的受击圆 60.5 + 刀的半格 32 = 92.5 以内都够得着): 身体很高, 横向和高度都够得着, 只有纵深够不着 -> 从它身上穿过去, 记一个标记
	var misses0: int = battle.depth_miss_count
	ogre.global_position = _at(main, Vector2(470, 512))
	await _step(2)
	await _tap_attack()
	_check(ogre.hp == ogre_hp and slime.hp == hp0, "OUT OF DEPTH: the slash passes through the ogre's sprite without hitting (ogre %d->%d, slime %d->%d)" % [ogre_hp, ogre.hp, hp0, slime.hp])
	_check(battle.depth_miss_count == misses0 + 1, "the depth miss was recorded for debugging (%d -> %d)" % [misses0, battle.depth_miss_count])
	_check(battle.depth_misses.size() == 1 and battle.depth_misses[0]["text"] == "Y MISS" and battle.misses_dealt == 0,
		"...and it is not an accuracy miss: the marker says Y MISS and nothing was rolled")
	await _drop(main)

## 按一下攻击键, 走 frames 帧(第一段判定的窗口开着的那几帧)
func _tap_attack(frames := 30) -> void:
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(frames)

## 两块地上的范围是不是同一块。左边那块没读进来(规则被改坏时解析返回 null)算 false: 直接写 .same_as 是空引用, 测试会就地断掉
func _same_area(a: HitArea, b: HitArea) -> bool:
	return a != null and a.same_as(b)

# ---------------------------------------------------------------- 地上的范围(HitArea): 几何、配置里的写法和校验(任务 64)
## 不进场景: 矩形 / 圆 / 椭圆和一个圆碰没碰到(碰到就算)、按朝向镜像、纵深 / 横向的范围、轮廓; 点到椭圆的最短距离和"在椭圆上取点找最近的"比
func _test_hit_area_math() -> void:
	var o := Vector2(1000.0, 2000.0)
	var rect := HitArea.rect(20.0, -32.0, 200.0, 64.0)   # 向前 20 ~ 220, 纵深 -32 ~ 32(以脚底为中点)
	_check(rect.meets_circle(o, 1, o + Vector2(120.0, 0.0), 32.0) and rect.meets_circle(o, 1, o + Vector2(240.0, 0.0), 20.0) and rect.meets_circle(o, 1, o + Vector2(252.0, 0.0), 32.0)
		and not rect.meets_circle(o, 1, o + Vector2(252.5, 0.0), 32.0) and not rect.meets_circle(o, 1, o + Vector2(260.0, 0.0), 32.0) and not rect.meets_circle(o, 1, o + Vector2(10.0, 0.0), 5.0),
		"AREA RECT: a circle centred inside the rectangle, one reaching its far edge and one exactly touching it (gap = radius) meet; one half a pixel further out, or one stopping short of the near edge, does not")
	_check(rect.meets_circle(o, 1, o + Vector2(120.0, 64.0), 32.0) and not rect.meets_circle(o, 1, o + Vector2(120.0, 64.5), 32.0)
		and rect.meets_circle(o, 1, o + Vector2(120.0, -64.0), 32.0) and not rect.meets_circle(o, 1, o + Vector2(120.0, -64.5), 32.0),
		"AREA RECT: the same along depth - the rectangle reaches 32 px either side of the caster's line, so a circle 64 px down or up touches it and one at 64.5 does not")
	_check(rect.meets_circle(o, 1, o + Vector2(240.0, 50.0), 32.0) and not rect.meets_circle(o, 1, o + Vector2(260.0, 60.0), 32.0),
		"AREA RECT: off a corner it is the distance to the corner that counts - 27 px away meets, 49 px away does not")
	_check(rect.meets_circle(o, -1, o + Vector2(-120.0, 0.0), 32.0) and not rect.meets_circle(o, -1, o + Vector2(120.0, 0.0), 32.0)
		and rect.x_span(1) == Vector2(20.0, 220.0) and rect.x_span(-1) == Vector2(-220.0, -20.0) and rect.depth_span() == Vector2(-32.0, 32.0)
		and rect.world_rect(o, 1) == Rect2(o + Vector2(20.0, -32.0), Vector2(200.0, 64.0)) and rect.world_rect(o, -1) == Rect2(o + Vector2(-220.0, -32.0), Vector2(200.0, 64.0)),
		"AREA RECT: facing left the rectangle is mirrored - it lies to the caster's left; x_span and world_rect hand back the mirrored side")
	var corners := rect.outline(o, 1)
	_check(corners.size() == 4 and corners[0] == o + Vector2(20.0, -32.0) and corners[2] == o + Vector2(220.0, 32.0) and rect.outline(o, -1)[2] == o + Vector2(-220.0, 32.0),
		"AREA RECT: the outline is the four corners, mirrored with the facing")

	var circ := HitArea.circle(100.0, 10.0, 60.0)
	_check(circ.meets_circle(o, 1, o + Vector2(100.0, 10.0), 1.0) and circ.meets_circle(o, 1, o + Vector2(100.0, 100.0), 30.0) and not circ.meets_circle(o, 1, o + Vector2(100.0, 100.5), 30.0)
		and circ.meets_circle(o, 1, o + Vector2(20.0, 10.0), 20.0) and not circ.meets_circle(o, 1, o + Vector2(20.0, 10.0), 19.5) and not circ.meets_circle(o, -1, o + Vector2(100.0, 10.0), 32.0),
		"AREA CIRCLE: centre to centre against the sum of the radii - exactly the sum meets, half a pixel more does not; facing the other way the circle lies behind")
	_check(circ.x_span(1) == Vector2(40.0, 160.0) and circ.x_span(-1) == Vector2(-160.0, -40.0) and circ.depth_span() == Vector2(-50.0, 70.0)
		and circ.world_rect(o, 1) == Rect2(o + Vector2(40.0, -50.0), Vector2(120.0, 120.0)) and circ.outline(o, 1).size() == HitArea.OUTLINE_STEPS
		and circ.outline(o, 1)[0] == o + Vector2(160.0, 10.0) and circ.outline(o, -1)[0] == o + Vector2(-160.0, 10.0),
		"AREA CIRCLE: spans, bounding rect and outline (a ring of segments starting at the widest point, mirrored with the facing)")

	var oval := HitArea.ellipse(0.0, 0.0, 300.0, 100.0)
	_check(oval.meets_circle(o, 1, o, 1.0) and oval.meets_circle(o, 1, o + Vector2(330.0, 0.0), 30.05) and not oval.meets_circle(o, 1, o + Vector2(330.0, 0.0), 29.95)
		and oval.meets_circle(o, 1, o + Vector2(0.0, 130.0), 30.05) and not oval.meets_circle(o, 1, o + Vector2(0.0, 130.0), 29.95)
		and oval.meets_circle(o, 1, o + Vector2(0.0, -130.0), 30.05) and oval.meets_circle(o, 1, o + Vector2(250.0, 100.0), 43.0) and not oval.meets_circle(o, 1, o + Vector2(250.0, 100.0), 38.0),
		"AREA ELLIPSE: 300 wide and 100 deep - a circle within 30 px of its wide end or of either deep end meets, one just short of 30 does not; a point inside the ellipse is 0 from it")
	_check(oval.depth_span() == Vector2(-100.0, 100.0) and oval.x_span(1) == Vector2(-300.0, 300.0) and oval.x_span(-1) == Vector2(-300.0, 300.0)
		and oval.world_rect(o, -1) == Rect2(o + Vector2(-300.0, -100.0), Vector2(600.0, 200.0)) and oval.outline(o, 1).size() == HitArea.OUTLINE_STEPS
		and oval.outline(o, 1)[10] == o + Vector2(0.0, 100.0),
		"AREA ELLIPSE: spans, bounding rect and outline (a quarter of the way round is its deep end; a centred ellipse is the same either way round)")

	# 中心不在脚底上的椭圆(圆心在前面 100、纵深 +20, 横 50 纵 30): 范围跟着中心走
	var off := HitArea.ellipse(100.0, 20.0, 50.0, 30.0)
	_check(off.meets_circle(o, 1, o + Vector2(100.0, 20.0), 1.0) and off.meets_circle(o, 1, o + Vector2(180.0, 20.0), 30.0) and not off.meets_circle(o, 1, o + Vector2(180.5, 20.0), 30.0)
		and off.meets_circle(o, 1, o + Vector2(20.0, 20.0), 30.0) and not off.meets_circle(o, 1, o + Vector2(20.0, 20.0), 29.5) and off.meets_circle(o, -1, o + Vector2(-100.0, 20.0), 1.0)
		and off.depth_span() == Vector2(-10.0, 50.0) and off.x_span(1) == Vector2(50.0, 150.0) and off.x_span(-1) == Vector2(-150.0, -50.0),
		"AREA OFFSET: a shape need not sit on the caster's feet - an ellipse centred 100 ahead and 20 px nearer follows its centre (a circle 30 from either wide end meets it, one 30.5 away does not; mirrored when facing left)")

	# 点到椭圆的最短距离: 和"在椭圆上取四千个点、找最近的"对得上。取的点在椭圆上, 量出来的只会比真的多一点(离椭圆 1 像素以外的点差不到 0.03);
	# 横着的 / 竖着的(半径对调) / 正圆的都试
	var ring := PackedVector2Array()
	for i in 4000:
		var a := TAU * float(i) / 4000.0
		ring.append(Vector2(cos(a), sin(a)))
	var worst := 0.0
	var sane := true
	var inside := 0
	var outside := 0
	var compared := 0
	for rx: float in [300.0, 80.0, 120.0]:
		for ry: float in [100.0, 250.0, 120.0]:
			var on_rim := PackedVector2Array()
			for u in ring:
				on_rim.append(u * Vector2(rx, ry))
			for k in 30:
				var q := Vector2(cos(float(k) * 1.7) * (rx + 160.0) * (0.25 + float(k % 7) * 0.15), sin(float(k) * 2.3) * (ry + 160.0) * (0.3 + float(k % 5) * 0.17))
				var got := HitArea.ellipse_distance(q, rx, ry)
				if q.x * q.x / (rx * rx) + q.y * q.y / (ry * ry) <= 1.0:
					inside += 1
					sane = sane and got == 0.0
					continue
				outside += 1
				sane = sane and got > 0.0
				if got < 1.0:
					continue   # 紧挨着椭圆的点: 取样的误差在这里偏大, 不比
				var best := INF
				for u in on_rim:
					best = minf(best, q.distance_to(u))
				compared += 1
				sane = sane and got - best < 0.001   # 单精度量 200 多长的距离, 末尾差得开几万分之一
				worst = maxf(worst, best - got)
	_check(sane and worst < 0.05 and inside > 0 and outside > 0 and compared > 150,
		"ELLIPSE DISTANCE: never more than the nearest of 4000 points taken on the ellipse and never more than %.3f less (wider than tall, taller than wide, a circle; %d points inside read 0, %d outside, %d compared)" % [worst, inside, outside, compared])
	_check(is_equal_approx(HitArea.ellipse_distance(Vector2(330.0, 0.0), 300.0, 100.0), 30.0) and is_equal_approx(HitArea.ellipse_distance(Vector2(400.0, 0.0), 300.0, 100.0), 100.0)
		and HitArea.ellipse_distance(Vector2(5.0, -3.0), 300.0, 100.0) == 0.0 and is_equal_approx(HitArea.ellipse_distance(Vector2(0.0, 130.0), 300.0, 100.0), 30.0)
		and is_equal_approx(HitArea.ellipse_distance(Vector2(300.0, 400.0), 50.0, 50.0), 450.0) and is_equal_approx(HitArea.ellipse_distance(Vector2(0.0, 330.0), 100.0, 300.0), 30.0)
		and HitArea.ellipse_distance(Vector2(-30.0, 140.0), 300.0, 100.0) == HitArea.ellipse_distance(Vector2(30.0, 140.0), 300.0, 100.0)
		and HitArea.ellipse_distance(Vector2(140.0, -30.0), 100.0, 300.0) == HitArea.ellipse_distance(Vector2(-30.0, 140.0), 300.0, 100.0),
		"ELLIPSE DISTANCE: out along the long axis the nearest point is the wide end (30 away at 330, 100 at 400); a point inside reads 0; off the end of the short axis it is the deep end (30 away at 130); a circle is plain; a tall ellipse and a negative coordinate give the same by symmetry")
	_check(rect.depth_reaches(60.0, 32.0) and not rect.depth_reaches(64.5, 32.0) and rect.depth_reaches(-60.0, 32.0) and circ.depth_reaches(90.0, 20.0) and not circ.depth_reaches(90.5, 20.0)
		and oval.depth_reaches(129.0, 30.0) and not oval.depth_reaches(130.5, 30.0) and HitArea.rect(0.0, 20.0, 100.0, 40.0).depth_span() == Vector2(20.0, 60.0),
		"DEPTH: depth_reaches asks only whether a hurt circle so many px down the depth axis lies within the shape's depth span (a rectangle -32..32, a circle its radius either side of its centre, an ellipse its deep radius)")

	# 配置里的写法
	var errs: Array = []
	var r2 := HitArea.parse({"rect": [20, -32, 200, 64]}, "probe", _collect(errs))
	var c2 := HitArea.parse({"circle": [100, 10, 60]}, "probe", _collect(errs))
	var e2 := HitArea.parse({"ellipse": [0, 0, 300, 100]}, "probe", _collect(errs))
	var f2 := HitArea.parse({"rect": [1.5, -2.25, 10, 0.5]}, "probe", _collect(errs))
	_check(HitArea.parse(null, "probe", _collect(errs)) == null and _same_area(r2, rect) and _same_area(c2, circ) and _same_area(e2, oval)
		and _same_area(f2, HitArea.rect(1.5, -2.25, 10.0, 0.5)) and errs.is_empty(),
		"AREA PARSE: nothing written is null (the default applies); a rect / circle / ellipse array reads as that shape, offsets may be fractions or negative")
	var bad: Array = [5, "rect", [], {"rect": [1, 2, 3]}, {"rect": [1, 2, 3, 4, 5]}, {"circle": [1, 2]}, {"ellipse": [1, 2, 3]}, {"rect": [1, "2", 3, 4]}, {"circle": [1, true, 10]},
		{"rect": [1, 2, 0, 4]}, {"rect": [1, 2, 3, -4]}, {"circle": [1, 2, 0]}, {"ellipse": [1, 2, 3, 0]}, {"hexagon": [1, 2, 3]}, {"rect": [1, 2, 3, 4], "circle": [1, 2, 3]}, {}, {"rect": [1, 2, 3, INF]}]
	errs.clear()
	var dropped := true
	for raw: Variant in bad:
		dropped = dropped and HitArea.parse(raw, "probe", _collect(errs)) == null
	var msgs := PackedStringArray(errs)
	_check(dropped and errs.size() == bad.size() and _reports(msgs, "probe 要写成") and _reports(msgs, "probe 的 rect 要是 4 个数") and _reports(msgs, "probe 的 circle 要是 3 个数")
		and _reports(msgs, "probe 的 rect: 长度 / 纵深 / 半径要 > 0") and _reports(msgs, "probe 的 ellipse: 长度 / 纵深 / 半径要 > 0"),
		"AREA VALIDATION: a number, a string, an array, the wrong count of numbers, a string or a boolean among them, a length / depth / radius of 0 or less, an unknown shape, two shapes at once, an empty object and a non-finite number are each reported once and read as not written (%d messages)" % errs.size())
	_check(not rect.same_as(circ) and not circ.same_as(oval) and not rect.same_as(HitArea.rect(20.0, -32.0, 200.0, 63.0)) and not rect.same_as(null)
		and HitArea.circle(100.0, 10.0, 60.0).same_as(circ) and HitArea.ellipse(0.0, 0.0, 300.0, 100.0).same_as(oval)
		and not HitArea.rect(0.0, 0.0, 100.0, 100.0).same_as(HitArea.circle(0.0, 0.0, 100.0)) and not HitArea.ellipse(0.0, 0.0, 100.0, 100.0).same_as(HitArea.circle(0.0, 0.0, 100.0)),
		"AREA: same_as needs the same shape, offset and size (a square-cornered rect, a circle and a round ellipse of the same extent are three different shapes)")

# ---------------------------------------------------------------- 地上的范围的配置(任务 64): 人物表 combat.area, 技能表 / 怪物表 / 可破坏物表里的写法和校验
func _test_hit_area_config() -> void:
	CharacterDB.ensure_loaded()
	SkillDB.ensure_loaded()
	MonsterDB.ensure_loaded()
	BreakableDB.ensure_loaded()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CharacterDB.PATH))
	var combat: Dictionary = data["combat"]
	var area: Dictionary = combat["area"]
	_check(CharacterDB.errors.is_empty() and is_equal_approx(CharacterDB.hurt_radius(), 32.0) and is_equal_approx(CharacterDB.hit_depth(), 64.0)
		and area.size() == 2 and is_equal_approx(float(area["hurt_radius"]), 32.0) and is_equal_approx(float(area["depth"]), 64.0),
		"AREA CONFIG: combat.area in character.json is hurt radius 32 and default depth 64 - half a lane of body plus a lane of reach is exactly the old same-lane rule  %s" % str(CharacterDB.errors))
	# 把人物表喂给 CharacterDB: 先清掉、标上"读过了"(解析中途的查询不会把真表读回来), 再解析
	var feed := func() -> void:
		CharacterDB._reset()
		CharacterDB._loaded = true
		CharacterDB._parse(data)
	var radius_ok := true
	for bad: Variant in [0, -5, "wide", true]:
		combat["area"] = {"hurt_radius": bad, "depth": 64}
		feed.call()
		radius_ok = radius_ok and CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "combat.area.hurt_radius") and CharacterDB.hurt_radius() == 32.0 and CharacterDB.hit_depth() == 64.0
	var depth_ok := true
	for bad: Variant in [0, -1, "deep", false]:
		combat["area"] = {"hurt_radius": 40.0, "depth": bad}
		feed.call()
		depth_ok = depth_ok and CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "combat.area.depth") and CharacterDB.hurt_radius() == 40.0 and CharacterDB.hit_depth() == 64.0
	_check(radius_ok and depth_ok, "AREA VALIDATION (character): a zero / negative / non-numeric / boolean hurt radius or depth is each reported once and falls back to 32 / 64, the other number keeping what was written")
	combat["area"] = {"hurt_radius": 40.5, "depth": 100.0, "luck": 1}
	feed.call()
	var unknown := CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "combat.area 里有不认识的字段 'luck'") and CharacterDB.hurt_radius() == 40.5 and CharacterDB.hit_depth() == 100.0
	var plain := AttackDef.make({"box": Rect2(16.0, 38.0, 219.0, 252.0)})
	var deeper := plain.ground_area().same_as(HitArea.rect(16.0, -50.0, 219.0, 100.0))
	# 不先清空、直接再读一遍(解析自己会把两个数换回默认的; 报错列表是手清的——_parse 不清它)
	combat.erase("area")
	CharacterDB.errors = PackedStringArray()
	CharacterDB._parse(data)
	var left_out := CharacterDB.errors.is_empty() and CharacterDB.hurt_radius() == 32.0 and CharacterDB.hit_depth() == 64.0
	# 清空(_reset)也换回去
	combat["area"] = {"hurt_radius": 40.5, "depth": 100.0}
	CharacterDB._parse(data)
	CharacterDB._reset()
	CharacterDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var reset_ok := CharacterDB.hurt_radius() == 32.0 and CharacterDB.hit_depth() == 64.0
	combat["area"] = 64
	CharacterDB.errors = PackedStringArray()
	CharacterDB._parse(data)
	var not_object := CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "缺少 area(应该是一个对象)") and CharacterDB.hurt_radius() == 32.0 and CharacterDB.hit_depth() == 64.0
	var whole: Variant = data["combat"]
	# 整个 combat 不是一个对象 / 干脆不写: 后面没有再赋值的地方, 两个数靠 _parse_combat 开头那两句换回默认的——
	# 先让它们是别的数(40.5 / 100)再去掉, 才看得出那两句在不在
	combat["area"] = {"hurt_radius": 40.5, "depth": 100.0}
	CharacterDB._parse(data)
	data["combat"] = 64
	CharacterDB.errors = PackedStringArray()
	CharacterDB._parse(data)
	var combat_number := CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "combat 不是一个对象") and CharacterDB.hurt_radius() == 32.0 and CharacterDB.hit_depth() == 64.0
	data.erase("combat")
	CharacterDB.errors = PackedStringArray()
	CharacterDB._parse(data)
	var no_combat := CharacterDB.errors.is_empty() and CharacterDB.hurt_radius() == 32.0 and CharacterDB.hit_depth() == 64.0
	data["combat"] = whole
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	_check(unknown and deeper and left_out and reset_ok and not_object and combat_number and no_combat,
		"AREA VALIDATION (character): an unknown field in combat.area is reported and the two numbers kept; the default depth is read when a hitbox asks (100 in the file makes the default rectangle 100 deep); leaving the block out - right after other values - reads as 32 / 64 again, and so does the whole combat block being a bare number or missing altogether (nothing later in the parser hands the two numbers back, so it has to happen at the top), or clearing the tables outright; a bare number in the area's place is reported  [%s %s %s %s %s %s %s]" % [str(unknown), str(deeper), str(left_out), str(reset_ok), str(not_object), str(combat_number), str(no_combat)])

	_check(plain.area == null and plain.ground_area().same_as(HitArea.rect(16.0, -32.0, 219.0, 64.0)) and AttackDef.new().ground_area().same_as(HitArea.rect(22.0, -32.0, 197.0, 64.0))
		and SkillDB.attack(SkillDB.skill("rising_slash"), 1).area == null and SkillDB.attack(SkillDB.skill("rising_slash"), 1).ground_area().same_as(HitArea.rect(11.0, -32.0, 285.0, 64.0))
		and SkillDB.attack(SkillDB.skill("searing_ground"), 1).ground_area().same_as(HitArea.ellipse(0.0, 0.0, 274.0, 110.0)) and SkillDB.attack(SkillDB.skill("searing_ground"), 1).reach == 329.0,
		"AREA DEFAULT: a hit segment with no area of its own takes a rectangle as wide as its box, one default-depth lane deep and centred on the caster's line; a field's area is its own ellipse, centred on the field, which stands reach ahead")

	# ---- 技能表: 基本攻击的段 / 判定段(近身 / 飞行物)都能写 area; 写坏了的当没写; 持续区域不能再写
	SkillDB._reset()
	SkillDB._parse({"basic": {"ground": [{"box": [0, 0, 50, 60], "area": {"circle": [50, 0, 60]}}], "air": {"box": [0, 0, 50, 60], "area": {"rect": [0, -20, 200, 40]}},
		"dash": {"attack": {"box": [0, 0, 50, 60], "area": {"ellipse": [0, 0, 80, 30]}}}}, "skills": [
		{"id": "a_rect", "name": "A Rect", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "max_rank": 2,
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "area": {"rect": [-10, -24, 120, 48]}, "damage": 10}]},
		{"id": "a_circle", "name": "A Circle", "type": "attack", "icon": "res://icon.svg", "pos": [1, 0], "max_rank": 2,
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "area": {"circle": [0, 0, 150]}, "damage": 10}]},
		{"id": "a_shot", "name": "A Shot", "type": "attack", "icon": "res://icon.svg", "pos": [2, 0],
			"hits": [{"kind": "shot", "from": 0.1, "speed": 300, "range": 300, "box": [0, 0, 50, 60], "area": {"circle": [0, 0, 25]}, "damage": 10}]},
		{"id": "a_none", "name": "A None", "type": "attack", "icon": "res://icon.svg", "pos": [3, 0],
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10}]},
		{"id": "a_bad", "name": "A Bad", "type": "attack", "icon": "res://icon.svg", "pos": [4, 0],
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "area": "big", "damage": 10},
				{"kind": "field", "from": 0.3, "time": 2, "radius": [100, 40], "area": {"circle": [0, 0, 50]}, "damage": 10}]}]})
	SkillDB._loaded = true
	var sbad := SkillDB.errors
	_check(sbad.size() == 2 and _reports(sbad, "a_bad' 的 hits[0] 的 area 要写成") and _reports(sbad, "a_bad' 的 hits[1]: 持续区域的范围就是它自己的 radius / reach"),
		"AREA VALIDATION (skills): an area that is not one shape and an area written on a field are each reported once  %s" % str(sbad))
	var s_steps := SkillDB.basic_steps()
	var s_air := SkillDB.basic_air()
	var s_dash := SkillDB.basic_dash()
	var s_rect := SkillDB.attack(SkillDB.skill("a_rect"), 1)
	var s_rect2 := SkillDB.attack(SkillDB.skill("a_rect"), 2)
	var s_circle := SkillDB.attack(SkillDB.skill("a_circle"), 1)
	var s_shot := SkillDB.attack(SkillDB.skill("a_shot"), 1)
	var s_none := SkillDB.attack(SkillDB.skill("a_none"), 1)
	var s_bad := SkillDB.attack(SkillDB.skill("a_bad"), 1)
	_check(_same_area(s_steps[0].area, HitArea.circle(50.0, 0.0, 60.0)) and _same_area(s_air.area, HitArea.rect(0.0, -20.0, 200.0, 40.0))
		and _same_area(s_dash.area, HitArea.ellipse(0.0, 0.0, 80.0, 30.0)) and _same_area(s_rect.area, HitArea.rect(-10.0, -24.0, 120.0, 48.0))
		and _same_area(s_rect2.area, HitArea.rect(-10.0, -24.0, 120.0, 48.0)) and _same_area(s_circle.area, HitArea.circle(0.0, 0.0, 150.0))
		and _same_area(s_shot.area, HitArea.circle(0.0, 0.0, 25.0)) and s_none.area == null and _same_area(s_none.ground_area(), HitArea.rect(0.0, -32.0, 50.0, 64.0))
		and s_bad.area == null and s_bad.box == Rect2(0, 0, 50, 60),
		"AREA PARSE (skills): basic steps (ground / air / dash) and hit segments (melee / shot) read a rect, a circle or an ellipse, the same at every rank; one left out or written wrong is null - the default rectangle - and the box is still read")

	# ---- 怪物表: hurt_radius 和判定段的 area(普攻的单段简写 / hits 里都行); 写坏了的当没写
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "t_fat", "scene": "res://scenes/slime.tscn", "name": "T Fat", "hp": 10, "cost": 10, "hurt_radius": 120, "footprint": [90, 40],
			"attack": {"box": [0, 0, 50, 60], "area": {"circle": [60, 0, 40]}},
			"skills": [{"name": "T Skill", "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "area": {"rect": [10, -12, 150, 24]}},
				{"kind": "shot", "from": 0.3, "speed": 300, "range": 300, "box": [0, 0, 50, 60], "area": {"ellipse": [0, 0, 30, 10]}}]}]},
		{"id": "t_zero", "scene": "res://scenes/slime.tscn", "name": "T Zero", "hp": 10, "cost": 10, "hurt_radius": 0},
		{"id": "t_text", "scene": "res://scenes/slime.tscn", "name": "T Text", "hp": 10, "cost": 10, "hurt_radius": "wide"},
		{"id": "t_bad", "scene": "res://scenes/slime.tscn", "name": "T Bad", "hp": 10, "cost": 10,
			"attack": {"box": [0, 0, 50, 60], "area": {"rect": [1, 2, 3]}},
			"skills": [{"name": "T Field", "hits": [{"kind": "field", "from": 0.1, "time": 2, "radius": [100, 40], "area": {"circle": [0, 0, 50]}}]}]},
		{"id": "t_both", "scene": "res://scenes/slime.tscn", "name": "T Both", "hp": 10, "cost": 10,
			"attack": {"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60]}], "area": {"circle": [0, 0, 30]}}}]})
	MonsterDB._loaded = true
	var mbad := MonsterDB.errors
	var fat := MonsterDB.monster("t_fat")
	var fat_copy := fat.attack.copy_all()
	var fat_one: Monster = MonsterDB.spawn("t_fat")
	var zero_one: Monster = MonsterDB.spawn("t_zero")
	_check(mbad.size() == 5 and _reports(mbad, "t_zero' 的 hurt_radius 要是一个大于 0 的数") and _reports(mbad, "t_text' 的 hurt_radius 要是一个大于 0 的数") and _reports(mbad, "t_bad' 的 attack 的 area 的 rect 要是 4 个数")
		and _reports(mbad, "t_bad' 的 skills[0] 的 hits[0]: 持续区域的范围就是它自己的 radius / reach") and _reports(mbad, "t_both' 的 attack: 写了 hits(多段判定)就不能再写单段的 area"),
		"AREA VALIDATION (monsters): a zero and a non-numeric hurt_radius, a rect with three numbers, an area on a field and an area written next to hits on one move are each reported once (a bad radius gets no second message for then being below zero)  %s" % str(mbad))
	var spawned_ok := is_equal_approx(fat_one.circle_radius(), 120.0) and is_equal_approx(zero_one.circle_radius(), 33.0)
	fat_one.free()
	zero_one.free()
	var f_skill := fat.skills[0].attack
	var f_zero := MonsterDB.monster("t_zero")
	var f_bad := MonsterDB.monster("t_bad")
	_check(fat.hurt_radius == 120.0 and _same_area(fat.attack.area, HitArea.circle(60.0, 0.0, 40.0)) and _same_area(fat_copy.area, HitArea.circle(60.0, 0.0, 40.0))
		and _same_area(f_skill.area, HitArea.rect(10.0, -12.0, 150.0, 24.0)) and _same_area(f_skill.segments[0].area, HitArea.ellipse(0.0, 0.0, 30.0, 10.0))
		and f_zero.hurt_radius == -1.0 and f_bad.attack.area == null and f_bad.skills[0].attack.area == null and f_bad.attack.box == Rect2(0, 0, 50, 60) and spawned_ok,
		"AREA PARSE (monsters): hurt_radius and an area on a basic attack (single-step shorthand) or on hit segments (melee / shot) are read, and survive the copy every spawn makes; a broken one reads as not written; a spawned monster carries its radius - the written one, else half its footprint's width")

	# ---- 可破坏物表: hurt_radius 可选
	BreakableDB._reset()
	BreakableDB._parse({"breakables": [{"id": "t_barrel", "shape": "barrel", "hits": 1, "hurt_radius": 20}, {"id": "t_pot", "shape": "pot", "hits": 1},
		{"id": "t_zero", "shape": "pot", "hits": 1, "hurt_radius": 0}, {"id": "t_text", "shape": "pot", "hits": 1, "hurt_radius": "wide"}]})
	BreakableDB._loaded = true
	var barrel: Breakable = BreakableDB.spawn("t_barrel")
	var pot: Breakable = BreakableDB.spawn("t_pot")
	var radii_ok := is_equal_approx(barrel.circle_radius(), 20.0) and is_equal_approx(pot.circle_radius(), 35.5) and barrel.body_band() == Vector2(-24.5, 134.5)
	barrel.free()
	pot.free()
	_check(BreakableDB.errors.size() == 2 and _reports(BreakableDB.errors, "t_zero' 的 hurt_radius 要是一个大于 0 的数") and _reports(BreakableDB.errors, "t_text' 的 hurt_radius 要是一个大于 0 的数")
		and radii_ok, "HURT RADIUS (breakables): a written hurt_radius is used, one left out is half the footprint's width (the default 71 -> 35.5); zero and non-numeric ones are each reported once")

	# 重新读真正的配置(怪物表先读: 技能表读完要查召唤物在不在怪物表里)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	SkillDB._reset()
	SkillDB.ensure_loaded()
	BreakableDB._reset()
	BreakableDB.ensure_loaded()
	var crate: Breakable = BreakableDB.spawn("crate")
	var boulder: Breakable = BreakableDB.spawn("boulder")
	var real_ok := is_equal_approx(crate.circle_radius(), 55.0) and is_equal_approx(boulder.circle_radius(), 77.0) and MonsterDB.monster("slime").hurt_radius == -1.0
	crate.free()
	boulder.free()
	_check(SkillDB.errors.is_empty() and MonsterDB.errors.is_empty() and BreakableDB.errors.is_empty() and CharacterDB.errors.is_empty() and real_ok,
		"AREA CONFIG: the real tables load again after the test ones - no monster or breakable writes a hurt_radius yet, so they go by their footprints (crate 110 -> 55, boulder 154 -> 77)  %s %s" % [str(SkillDB.errors), str(MonsterDB.errors)])

# ---------------------------------------------------------------- 纵轴判定的规则(任务 64): 地上的范围碰到受击圆 + 高度重合
## 在地牢里: 受击圆的半径从哪儿来; 不写的范围和写了的(圆 / 矩形 / 椭圆)打起来的差别、按朝向镜像; 高度各算各的脚底(老规则拿屏幕上的矩形直接相交,
## 纵深差混在了高度里); 持续区域碰到圆就算、不看高度; 可破坏物; "纵深够不着"的标记(只在开着调试绘制的时候记); 飘字的位置
func _test_hit_area_rules() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var arena: Arena = _room(main).arena
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var slime := _spawn_monster(main, "slime", Vector2(900.0, lane))
	var ogre := _spawn_monster(main, "ogre", Vector2(1150.0, lane))
	for m: Monster in [slime, ogre]:
		m.max_hp = 5000
		m.hp = 5000
	await _step(2)
	battle.debug_draw = true
	## 把一只怪挪到离人物 (dx, dy) 的地方, 包围盒当场跟着挪
	var place := func(m: Entity, dx: float, dy: float) -> void:
		m.global_position = player.global_position + Vector2(dx, dy)
		m.knockback = Vector2.ZERO
		m.velocity = Vector2.ZERO
		m._sync_visual()
		m._update_bounds()
	## 替人物拿 def 结算一下, 返回 target 掉没掉血
	var lands := func(def: AttackDef, target: Entity) -> bool:
		var before: int = target.hp
		battle._resolve([Hitbox.new(player, def)], arena, false)
		return target.hp < before

	# ---- 受击圆: 圆心 = 脚底。半径: 人物读人物表的 combat.area.hurt_radius; 怪物写了 hurt_radius 的用它, 没写取占地宽度的一半; 召唤物跟着自己那一行
	_check(is_equal_approx(player.circle_radius(), CharacterDB.hurt_radius()) and is_equal_approx(player.circle_radius(), 32.0)
		and slime.hurt_radius == -1.0 and is_equal_approx(slime.circle_radius(), 38.5) and is_equal_approx(ogre.circle_radius(), 60.5),
		"HURT CIRCLE: the player takes combat.area.hurt_radius (32); a monster that writes no hurt_radius takes half its footprint's width - slime 77 -> 38.5, ogre 121 -> 60.5")
	slime.hurt_radius = 90.0
	_check(is_equal_approx(slime.circle_radius(), 90.0), "HURT CIRCLE: a hurt_radius of its own is used as written")
	slime.hurt_radius = -1.0
	var clone: Summon = Summon.call_(_room(main).world, arena, player, SkillDB.attack(SkillDB.skill("phantom_double"), 1))
	_check(clone != null and is_equal_approx(clone.circle_radius(), 33.0) and clone.hurt_radius == MonsterDB.monster("shadow_clone").hurt_radius and MonsterDB.monster("shadow_clone").hurt_radius == -1.0,
		"HURT CIRCLE: a summon goes by its own row like any monster - the shadow clone writes neither, so half the default footprint (66 -> 33)")
	if clone != null:
		clone.free()

	# ---- 不写 area: 矩形, 横向照 box(这里 0 ~ 600), 纵深一格、以人物的那一行为中点。加上受击圆: 史莱姆够到 70.5, 食人魔够到 92.5
	var wide := AttackDef.make({"damage": 7, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 600.0, 400.0)})
	place.call(slime, 300.0, 0.0)
	var a1: bool = lands.call(wide, slime)
	place.call(slime, 300.0, 70.0)
	var a2: bool = lands.call(wide, slime)
	var r1: bool = Hitbox.new(player, wide).reaches(slime)
	place.call(slime, 300.0, 71.5)
	var a3: bool = lands.call(wide, slime)
	var r3: bool = Hitbox.new(player, wide).reaches(slime)
	place.call(slime, 300.0, -71.5)
	var a4: bool = lands.call(wide, slime)
	place.call(ogre, 300.0, 92.0)
	var a5: bool = lands.call(wide, ogre)
	var r2: bool = Hitbox.new(player, wide).reaches(ogre)
	place.call(ogre, 300.0, 93.5)
	var a6: bool = lands.call(wide, ogre)
	var r4: bool = Hitbox.new(player, wide).reaches(ogre)
	place.call(ogre, 659.0, 0.0)
	var a7: bool = lands.call(wide, ogre)
	place.call(ogre, 663.0, 0.0)
	var a8: bool = lands.call(wide, ogre)
	place.call(ogre, -70.0, 0.0)
	var a9: bool = lands.call(wide, ogre)
	_check(a1 and a2 and not a3 and not a4 and a5 and not a6 and a7 and not a8 and not a9 and r1 and not r3 and r2 and not r4,
		"DEFAULT RANGE: Hitbox.reaches goes by each target's own circle (the slime 70 px off yes, 71.5 no; the ogre 92 yes, 93.5 no); a box 600 wide with no area is a rectangle 600 ahead and one lane deep - it reaches a slime up to 70.5 px off in depth and an ogre up to 92.5 (half a lane each way plus their own circles), and sideways only up to the circle's rim; nothing behind the caster  [%s %s %s %s %s %s %s %s %s %s %s %s %s]" % [a1, a2, a3, a4, a5, a6, a7, a8, a9, r1, r3, r2, r4])

	# ---- 圆: 圆心在前面 200、半径 100(近的那一沿伸到人物前面 100, 所以站在人物侧前方的也够得到); 矩形: 扁的, 纵深只有 +-8; 椭圆: 中心在前面 200, 横 250 纵 50
	var round := AttackDef.make({"damage": 7, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 600.0, 400.0), "area": HitArea.circle(200.0, 0.0, 100.0)})
	var flat := AttackDef.make({"damage": 7, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 600.0, 400.0), "area": HitArea.rect(0.0, -8.0, 600.0, 16.0)})
	var oval := AttackDef.make({"damage": 7, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 600.0, 400.0), "area": HitArea.ellipse(200.0, 0.0, 250.0, 50.0)})
	place.call(slime, 300.0, 0.0)
	var b1: bool = lands.call(round, slime)
	place.call(slime, 338.0, 0.0)
	var b2: bool = lands.call(round, slime)
	place.call(slime, 339.5, 0.0)
	var b3: bool = lands.call(round, slime)
	place.call(slime, 200.0, 138.0)
	var b4: bool = lands.call(round, slime)
	place.call(slime, 200.0, 139.5)
	var b5: bool = lands.call(round, slime)
	place.call(slime, 90.0, 0.0)
	var b6: bool = lands.call(round, slime)
	place.call(slime, -70.0, 0.0)
	var b7: bool = lands.call(round, slime)
	_check(b1 and b2 and not b3 and b4 and not b5 and b6 and not b7,
		"CIRCLE AREA: a circle 200 ahead with radius 100 meets the slime's circle up to 138.5 from its centre (100 + 38.5) on every side, so it reaches back to 61.5 ahead of the caster but not 70 behind him  [%s %s %s %s %s %s %s]" % [b1, b2, b3, b4, b5, b6, b7])
	place.call(slime, 300.0, 46.0)
	var c1: bool = lands.call(flat, slime)
	place.call(slime, 300.0, 47.5)
	var c2: bool = lands.call(flat, slime)
	_check(c1 and not c2, "RECT AREA: a rectangle only 16 deep (8 either side of the caster's line) reaches a slime up to 46.5 px off in depth and no further  [%s %s]" % [c1, c2])
	place.call(slime, 220.0, 0.0)
	var d1: bool = lands.call(oval, slime)
	place.call(slime, 450.0, 0.0)
	var d2: bool = lands.call(oval, slime)
	place.call(slime, 490.0, 0.0)
	var d3: bool = lands.call(oval, slime)
	place.call(slime, 250.0, 80.0)
	var d4: bool = lands.call(oval, slime)
	place.call(slime, 250.0, 96.0)
	var d5: bool = lands.call(oval, slime)
	_check(d1 and d2 and not d3 and d4 and not d5,
		"ELLIPSE AREA: an ellipse 250 wide and 50 deep centred 200 ahead reaches its wide end, not 40 beyond it, and beside its centre some 30 px below the rim, not 46  [%s %s %s %s %s]" % [d1, d2, d3, d4, d5])
	player.facing = -1
	place.call(slime, -200.0, 0.0)
	var e1: bool = lands.call(round, slime)
	place.call(slime, 200.0, 0.0)
	var e2: bool = lands.call(round, slime)
	player.facing = 1
	_check(e1 and not e2, "FACING: facing left the circle lies 200 to the caster's left  [%s %s]" % [e1, e2])

	# ---- 高度各算各的脚底: 判定的 [离地高度, 高度] 要和目标身体的高度(相对它自己的脚底)重合。
	# 老规则拿屏幕上的两个矩形直接相交, 纵深差混在了高度里: 靠前 50 像素(画在下面 50 像素)的史莱姆出的矮刀, 够不到站在地上的这个人
	await _step(3)
	place.call(slime, 300.0, 50.0)
	place.call(ogre, 500.0, 0.0)
	var sb := slime.body_band()
	var low := AttackDef.make({"damage": 7, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 600.0, 40.0)})
	var high := AttackDef.make({"damage": 7, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, sb.y + 20.0, 600.0, 150.0)})
	var f1: bool = lands.call(low, slime)
	var f2: bool = lands.call(high, slime)
	var f3: bool = lands.call(low, ogre)
	var f4: bool = lands.call(high, ogre)
	var slime_low := AttackDef.make({"damage": 7, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(-600.0, 0.0, 1200.0, 40.0)})
	var hp0 := player.hp
	var ogre_hp0 := ogre.hp
	battle._resolve([Hitbox.new(slime, slime_low)], arena, false)
	var cut_lands: bool = player.hp < hp0
	var ogre_safe := ogre.hp == ogre_hp0   # 食人魔也在这一刀的范围里: 怪物的招不打怪
	player.hp = hp0
	_check(absf(sb.x) < 0.01 and absf(sb.y - slime.bounds.size.y) < 0.01 and f1 and not f2 and f3 and f4 and cut_lands and ogre_safe,
		"HEIGHT: a body's band is its bounding box, feet at the bottom (the slime: 0 ~ 81); heights count from each one's own feet - a cut 0 ~ 40 above the caster's feet reaches the slime 50 px nearer in depth, and the slime's own low cut reaches the player standing there (the old screen-space overlap missed both); a blow starting 20 px above the slime's head reaches only the tall ogre; the slime's own strike, wide enough to cover the ogre too, never touches it  [band %s %s %s %s %s %s %s]" % [str(sb), f1, f2, f3, f4, cut_lands, ogre_safe])
	# 人物跳到 80 以上, 这一刀就够不着他了(身体从离地 80 起算)
	player.height = 80.0
	player._sync_visual()
	player._update_bounds()
	var band := player.body_band()
	battle._resolve([Hitbox.new(slime, slime_low)], arena, false)
	var airborne := player.hp == hp0 and band.x >= 79.0
	player.height = 0.0
	player.vz = 0.0
	player._sync_visual()
	player._update_bounds()
	_check(airborne, "HEIGHT: with the player lifted 80 px off the ground the same cut passes under him  [band %s]" % str(band))
	await _step(3)
	# 贴着就算重合: 判定的高度范围的下沿正好和史莱姆的头顶平齐; 人物离地 40 的时候, 0 ~ 40 的那一刀正好够到他的脚底
	place.call(slime, 300.0, 50.0)
	place.call(ogre, 700.0, 0.0)
	var at_head := AttackDef.make({"damage": 7, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, sb.y, 600.0, 60.0)})
	var j1: bool = lands.call(at_head, slime)
	player.height = 40.0
	player._sync_visual()
	player._update_bounds()
	battle._resolve([Hitbox.new(slime, slime_low)], arena, false)
	var j2 := player.hp < hp0
	player.hp = hp0
	player.height = 0.0
	player.vz = 0.0
	player._sync_visual()
	player._update_bounds()
	_check(j1 and j2, "HEIGHT: touching counts as overlapping - a blow whose bottom edge is level with the slime's head reaches it, and the low cut reaches the player lifted exactly 40 px  [%s %s]" % [j1, j2])
	# 出招的人自己跳起来, 判定跟着抬高(follow_height): 人物离地 140 的时候, 0 ~ 40 的那一刀(离地 140 ~ 180)从史莱姆(高 81)的头顶上过去; 站在地上就够得到
	place.call(slime, 300.0, 50.0)
	player.height = 140.0
	player._sync_visual()
	player._update_bounds()
	var k1: bool = not lands.call(low, slime)
	player.height = 0.0
	player.vz = 0.0
	player._sync_visual()
	player._update_bounds()
	var k2: bool = lands.call(low, slime)
	_check(k1 and k2, "HEIGHT: a strike follows its owner off the ground (follow_height) - lifted 140 px the player's low cut passes over the slime's head; standing, it connects  [%s %s]" % [k1, k2])
	await _step(3)

	# ---- 持续区域只看地上: 受击圆碰到椭圆就挨打, 不看高度(飞在半空照样); 脚底出了椭圆、圆还碰到一点的也挨打; 圆整个在外面的不挨打
	var patch := AttackDef.make({"kind": AttackDef.Kind.FIELD, "damage": 7, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "field_time": 2.0, "interval": 0.5,
		"radius": Vector2(200.0, 60.0), "reach": 300.0})
	var far := _spawn_monster(main, "slime", Vector2(900.0, lane + 130.0))
	far.max_hp = 5000
	far.hp = 5000
	place.call(ogre, 300.0, 0.0)
	place.call(slime, 300.0, 90.0)
	place.call(far, 300.0, 130.0)
	ogre.height = 500.0
	ogre._sync_visual()
	ogre._update_bounds()
	var o_hp := ogre.hp
	var s_hp := slime.hp
	var f_hp := far.hp
	Field.open(arena, player, patch)   # 中心在人物前面 300, 横 200 纵 60
	await _step(1)
	_check(ogre.hp < o_hp and ogre.height > 480.0 and slime.hp < s_hp and far.hp == f_hp,
		"FIELD: a patch 200 x 60 ticks the ogre flying 500 px up and the slime whose feet are 30 px outside its deep rim (its circle still touches), and not one 70 px outside it  [%d %d %d]" % [o_hp - ogre.hp, s_hp - slime.hp, f_hp - far.hp])
	for h in battle.hazards:
		h.queue_free()
	ogre.height = 0.0
	ogre.vz = 0.0
	far.free()
	await _step(2)

	# ---- 可破坏物一个规矩: 圆心 = 占地区域的中心, 半径 = 占地宽度的一半; 身体的高度 = 占地区域往上长 def.height
	var crate := _spawn_breakable(main, "crate", _at(main, Vector2(600.0, lane + 70.0)))   # 占地 110 x 71, 高 104, 能挨 2 下
	var sweep := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(-300.0, 0.0, 600.0, 60.0)})   # 纵深 +-32: 加上圆的 55 够到 87
	_check(is_equal_approx(crate.circle_radius(), 55.0) and crate.body_band() == Vector2(-35.5, 139.5) and crate.hurt_box().size == Vector2(110.0, 175.0)
		and crate.foot().distance_to(_at(main, Vector2(600.0, lane + 70.0))) < 0.01 and crate.foot().distance_to(crate.footprint().get_center()) < 0.01,
		"BREAKABLE: a crate's hurt circle is centred on its landing spot, the middle of its footprint, and is 55 in radius; its body spans 35.5 below its centre to 139.5 above (setup)")
	var twice := Hitbox.new(player, sweep)
	battle._resolve([twice], arena, false)
	var g1 := _left_is(crate, 1)
	battle._resolve([twice], arena, false)   # 同一个判定框再结算一遍: 对同一个可破坏物只算一下
	var g3 := _left_is(crate, 1)
	var over := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(-300.0, 150.0, 600.0, 60.0)})
	battle._resolve([Hitbox.new(player, over)], arena, false)
	var g2 := _left_is(crate, 1)
	var clip := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(-300.0, 100.0, 600.0, 60.0)})
	battle._resolve([Hitbox.new(player, clip)], arena, false)
	_check(g1 and g3 and g2 and _is_smashed(crate),
		"BREAKABLE: the crate 70 px off in depth takes the low sweep (87 within reach) once however often that hitbox is resolved again; a blow 150 ~ 210 up passes over the 139.5-tall crate; one 100 ~ 160 up clips its top and breaks it  [%s %s %s]" % [g1, g3, g2])
	await _step(2)
	# 隔 100 像素的罐子: 默认的范围够不着(100 - 35.5 = 64.5, 超出半格 32); 圆的范围(圆心在脚底、半径 120)碰得到它的受击圆
	var pot := _spawn_breakable(main, "pot", _at(main, Vector2(400.0, lane + 100.0)))   # 正前方偏下 100
	var burst := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(-300.0, 0.0, 600.0, 400.0), "area": HitArea.circle(0.0, 0.0, 120.0)})
	battle._resolve([Hitbox.new(player, sweep)], arena, false)
	var p1 := _left_is(pot, 1)
	battle._resolve([Hitbox.new(player, burst)], arena, false)
	_check(p1 and _is_smashed(pot), "BREAKABLE: a pot 100 px off in depth is out of the default range but inside a circular one (radius 120): the sweep misses it, the burst breaks it  [%s]" % p1)
	await _step(2)

	# ---- "纵深够不着": 横向和高度都够得着、只差纵深的才记标记(开着调试绘制的时候; 命中率没掷过是另一回事); 一个判定框对一个目标只记一次
	var jab := AttackDef.make({"damage": 7, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 300.0, 300.0)})
	place.call(slime, 100.0, 112.0)
	var misses0 := battle.depth_miss_count
	var marks0 := battle.depth_misses.size()
	var dealt0 := battle.misses_dealt
	var s_hp2 := slime.hp
	var box := Hitbox.new(player, jab)
	var h1 := not box.reaches(slime) and box.missed_in_depth(slime) and not box.depth_miss_noted.has(slime)
	battle._resolve([box], arena, false)
	var h2: bool = (battle.depth_miss_count == misses0 + 1 and battle.depth_misses.size() == marks0 + 1 and str(battle.depth_misses[marks0]["text"]) == "Y MISS" and battle.misses_dealt == dealt0 and slime.hp == s_hp2
			and (battle.depth_misses[marks0]["pos"] as Vector2).distance_to(box.hit_point(slime)) < 0.01)
	battle._resolve([box], arena, false)
	var h3 := battle.depth_miss_count == misses0 + 1
	battle.debug_draw = false
	battle._resolve([Hitbox.new(player, jab)], arena, false)
	var h6 := battle.depth_miss_count == misses0 + 1 and battle.depth_misses.size() == marks0 + 1
	battle.debug_draw = true
	place.call(slime, 500.0, 112.0)
	var far_box := Hitbox.new(player, jab)
	var h4 := not far_box.reaches(slime) and not far_box.missed_in_depth(slime)
	place.call(slime, 100.0, 60.0)
	var h5 := Hitbox.new(player, jab).reaches(slime) and not Hitbox.new(player, jab).missed_in_depth(slime)
	place.call(slime, 300.0, 50.0)
	var over_head := Hitbox.new(player, high)
	var h7 := not over_head.reaches(slime) and not over_head.missed_in_depth(slime)
	await _step(1)   # 状态面板那一行是每帧重写的
	var h8 := _hud_label(main, "miss") == "Attacks out of depth range  %d" % (misses0 + 1)
	_check(h1 and h2 and h3 and h6 and h7 and h8, "DEPTH MISS: a box whose width and height both reach the slime, 112 px down the depth axis, misses in depth; with debug drawing on, resolving it records one Y MISS marker at the hit point, rolls nothing for accuracy, and marks that target once; with it off nothing is recorded; one that falls short in height only is not a depth miss; the status panel counts it  [%s %s %s %s %s %s]" % [h1, h2, h3, h6, h7, h8])
	_check(h4 and h5, "DEPTH MISS: out of reach sideways as well it is not a depth miss, and a slime within reach is not one either  [%s %s]" % [h4, h5])

	# ---- 飘字的位置: 判定框和包围盒相交时是它们交集的中心(和以前一样); 不相交(判定在它头顶上面)时隔着那一段的中点
	place.call(slime, 100.0, 0.0)
	var meet := Hitbox.new(player, jab)
	var overlap := meet.world_rect().intersection(slime.bounds)
	var top := Hitbox.new(player, AttackDef.make({"damage": 7, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 400.0, 300.0, 100.0)}))
	var i1: bool = meet.world_rect().intersects(slime.bounds) and meet.hit_point(slime).distance_to(overlap.get_center()) < 0.01
	var i2: bool = (not top.world_rect().intersects(slime.bounds) and absf(top.hit_point(slime).y - (top.world_rect().end.y + slime.bounds.position.y) * 0.5) < 0.01
		and absf(top.hit_point(slime).x - overlap.get_center().x) < 0.01)
	_check(i1 and i2, "HIT POINT: the number lands at the centre of the box / bbox overlap as before; when the box floats clear above the sprite it lands halfway across the gap  [%s %s]" % [i1, i2])
	# ---- 伤害数字 / Miss 落在 hit_point 往上 18 的地方(食人魔挪开: 这一刀只打史莱姆, 数字只有那一个)
	place.call(ogre, 900.0, 0.0)
	slime.hp = 5000
	# 上一组探针留下的数字会参与避让。这里单独检查无遮挡时的锚点。
	for node in main.get_node("FX").get_children():
		if node is FloatingText:
			node.queue_free()
	var want := _damage(player, slime, jab)
	var spot := Hitbox.new(player, jab).hit_point(slime) + Vector2(0, -18)
	battle._resolve([Hitbox.new(player, jab)], arena, false)
	var number := _floating_newest(main, "-%d" % want)
	var evasion := slime.evasion
	slime.evasion = 1.0e9
	battle._resolve([Hitbox.new(player, jab)], arena, false)
	var miss := _floating_newest(main, "Miss")
	slime.evasion = evasion
	var marks := battle.depth_misses
	var miss_mark := marks.size() > 0 and str(marks[marks.size() - 1]["text"]) == "MISS" and (marks[marks.size() - 1]["pos"] as Vector2).distance_to(spot + Vector2(0, 18)) < 0.01
	_check(number != null and miss != null and number.position.distance_to(spot - Vector2(0, 86)) < 0.01 and miss.position.distance_to(spot) < 0.01 and miss_mark,
			"FLOATING TEXT: the number clears the impact by 86 px, Miss stays at the original marker  [%s %s %s]" % [str(number.position if number != null else Vector2.INF), str(miss.position if miss != null else Vector2.INF), miss_mark])
	await _drop(main)

# ---------------------------------------------------------------- 怪物 AI 的纵深(任务 64): 目标的受击圆在自己的招的纵深范围里才出手, 不在就先凑纵深(原来是"同格"); 每一招按自己的范围算
func _test_monster_depth() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var world: Node2D = _room(main).world
	var arena: Arena = _room(main).arena
	var lane := 416.0
	## 人物挪回 (400, lane) 站好: 挨过打会被击退, 下面几段都按它站在这儿算
	var park := func() -> void:
		player.global_position = _at(main, Vector2(400.0, lane))
		player.knockback = Vector2.ZERO
		player.velocity = Vector2.ZERO
		player._enter_state(Entity.State.IDLE)
	park.call()
	player.facing = 1
	await _step(2)

	# ---- 普攻不写 area: 半格 32 + 人物的受击圆 32 够到 64。隔着格线 54 像素的史莱姆纵深上一步都不用挪(老规则要先走进人物的格):
	#      横向走到这一招真够得着(判定段向前 5 + 126, 加人物的受击圆 32 = 163 以内)就出招。起点 170 在 attack_range 181 里, 可这一招的判定段够不到那儿
	var slime := _spawn_monster(main, "slime", Vector2(570.0, lane + 54.0))
	var y0 := slime.global_position.y
	slime.ai_enabled = true
	var struck := await _until(func() -> bool: return slime.state == Entity.State.ATTACK, 40)
	var reach_x := slime.attack.box.position.x + slime.attack.box.size.x + player.circle_radius()
	var dx_struck: float = absf(slime.global_position.x - player.global_position.x)
	_check(struck and absf(slime.global_position.y - y0) < 0.01 and slime.facing == -1 and dx_struck <= reach_x + 0.5,
		"MONSTER DEPTH: a slime 54 px off the player's line - across the lane line - does not line up in depth at all: it closes the last few px sideways, until its basic attack's range (131 ahead + the player's hurt circle 32) touches the player, and swings (%.1f px away; it set out 170 px off, inside attack_range but out of the move's reach)  [%s]" % [dx_struck, struck])
	await _until(func() -> bool: return slime.state != Entity.State.ATTACK, 90)

	# ---- 差 80(超出 64): 先凑纵深, 走到够得着的那一帧就出招——离人物的那一行还差 60 来像素, 不必走到同一格
	slime.global_position = _at(main, Vector2(570.0, lane + 80.0))
	slime._cooldown = 0.0
	slime.velocity = Vector2.ZERO
	var step := slime.move_speed / 60.0 * 0.7071   # 斜着走, 每帧纵深上走这么多
	var lined := true
	for i in 60:
		await _step(1)
		if slime.state == Entity.State.ATTACK:
			break
		lined = lined and slime.global_position.y >= lane + 64.0 - step - 0.5
	_check(slime.state == Entity.State.ATTACK and lined and slime.global_position.y <= lane + 64.0 + 0.5 and slime.global_position.y >= lane + 64.0 - step - 0.5,
		"MONSTER DEPTH: 80 px off it closes in depth first and swings the moment the circle is within reach - about 62 px short of the player's line, not on it (%.1f)" % (slime.global_position.y - lane))

	# ---- 每一招按自己的范围算: 隔 70 像素、横向 100。扁的那一招(纵深 +-8)和普攻(半格 32)够不着, 圆的那一招(圆心在前 100、半径 40)碰得到人物的受击圆——只剩它能出
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [{"id": "t_picker", "scene": "res://scenes/slime.tscn", "name": "T Picker", "hp": 30, "cost": 10, "attack_range": 300, "move_speed": 200,   # 给了移速才考得出"该站着等的时候不往前挤"(不写是站着不动)
		"attack": {"box": [0, 0, 200, 80]},
		"skills": [{"name": "Flat", "cooldown": 0, "range": [0, 400], "weight": 5, "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 200, 80], "area": {"rect": [0, -8, 200, 16]}, "damage": 3}]},
			{"name": "Round", "cooldown": 0, "range": [0, 400], "weight": 5, "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 200, 80], "area": {"circle": [100, 0, 40]}, "damage": 3}]}]},
		{"id": "t_basic", "scene": "res://scenes/slime.tscn", "name": "T Basic", "hp": 30, "cost": 10, "attack_range": 181, "move_speed": 75, "attack": {"box": [5, 0, 126, 71]}}]})
	MonsterDB._loaded = true
	slime.queue_free()
	park.call()
	await _step(1)
	var picker := MonsterDB.spawn("t_picker") as Monster
	picker.position = _at(main, Vector2(500.0, lane + 70.0))
	picker.ai_enabled = false
	world.add_child(picker)
	await _step(2)
	var r := player.circle_radius()
	var k1 := (MonsterDB.errors.is_empty() and picker._depth_reaches(player) and not picker.attack.ground_area().depth_reaches(70.0, r) and not picker.skills[0].ground_area().depth_reaches(70.0, r)
		and picker.skills[1].ground_area().depth_reaches(70.0, r))
	var only_round := true
	var seen: Dictionary = {}
	for i in 200:
		only_round = only_round and picker._pick_move(100.0, player) == 1
		seen[picker._pick_move(100.0)] = true
	var k2 := only_round and seen.size() == 3 and seen.has(Monster.BASIC) and seen.has(0) and seen.has(1)
	var moves: Array = []
	battle.monster_skill.connect(func(m: Monster, s: MonsterDef.Skill) -> void: moves.append([m, s]))
	picker.ai_enabled = true
	await _step(4)
	var k3: bool = moves.size() == 1 and moves[0][0] == picker and (moves[0][1] as MonsterDef.Skill).display_name == "Round" and absf(picker.global_position.y - (lane + 70.0)) < 0.01
	_check(k1 and k2 and k3,
		"MONSTER DEPTH: each move goes by its own area - 70 px off and 100 ahead, the basic attack (32 deep) and the flat skill (8 deep) cannot reach the player and are left out, the round one (a circle 100 ahead, 40 in radius) can, so that is the one it uses without moving in depth; asked without a target every move stays in the pool  [%s %s %s]" % [k1, k2, k3])

	# ---- 某一招够得着它的受击圆、横向也进了站位的距离(attack_range 300 的 7 成半 = 225), 但两次出手之间的间隔还没到: 站着等, 不往人物身上挤。
	#      一只靠技能(圆的那一招: 站在 (500, +70) 圆碰得到, 普攻在这儿够不着), 一只只有普攻(和史莱姆同一个普攻: 向前 131 + 32 = 163, 站在 120 远)。
	#      任务 74 起两只一起追的时候后来的一只去偏掉的站位、不贴着人物的行(见 _test_ai_posts), 所以这里一只一只地考: 考谁的时候只有它在追
	await _until(func() -> bool: return picker.state != Entity.State.ATTACK, 90)
	park.call()
	picker._cooldown = 5.0
	picker.global_position = _at(main, Vector2(500.0, lane + 70.0))
	picker.velocity = Vector2.ZERO
	var waiter := MonsterDB.spawn("t_basic") as Monster   # 和真的史莱姆同一个普攻: 向前 5 + 126
	waiter.position = _at(main, Vector2(520.0, lane))
	waiter.ai_enabled = false
	world.add_child(waiter)
	await _step(12)
	var k4 := picker.global_position.distance_to(_at(main, Vector2(500.0, lane + 70.0))) < 0.01 and picker.state != Entity.State.ATTACK
	picker.ai_enabled = false
	waiter._cooldown = 5.0
	waiter.ai_enabled = true
	await _step(12)
	var k5 := waiter.global_position.distance_to(_at(main, Vector2(520.0, lane))) < 0.01 and waiter.state != Entity.State.ATTACK
	_check(k4 and k5, "MONSTER DEPTH: lined up, sideways inside its standing distance and its move able to reach, with the pause between moves still running, it stands and waits instead of crowding the player - the same for a monster whose only move is its basic attack  [%s %s]" % [k4, k5])
	waiter.queue_free()
	await _step(1)

	# ---- 出招的时候把目标交给 _pick_move(够不着的招进不了候选): 连着出 24 回。候选里要是混进了别的招(权重 1 / 5 / 5),
	# 24 回都抽到圆的那一招的可能不到千万分之一——只出一回的话有 5 / 11 是它, 考不出这一条
	park.call()   # 还站在只有圆的那一招够得着的地方
	var only_round_used := true
	for i in 24:
		picker._cooldown = 0.0
		picker._skill_cooldowns.fill(0.0)
		picker.cancel_attack()
		picker._enter_state(Entity.State.IDLE)
		moves.clear()
		only_round_used = only_round_used and picker._use_move(player) and moves.size() == 1 and (moves[0][1] as MonsterDef.Skill).display_name == "Round"
	picker.cancel_attack()
	picker._enter_state(Entity.State.IDLE)
	moves.clear()
	_check(only_round_used, "MONSTER DEPTH: attacking hands the target to the pick - 24 attacks in a row are all the one move that reaches the player  [%s]" % only_round_used)

	# ---- 什么招都没有的怪: 纵深上走到人物的受击圆碰到自己的就算凑齐了(32 以内); 站在那儿之后也是站着不动
	var meek := MonsterDB.spawn("t_picker") as Monster
	meek.attack = null
	meek.skills.clear()
	meek.position = _at(main, Vector2(570.0, lane + 40.0))
	meek.ai_enabled = false
	world.add_child(meek)
	await _step(2)
	var m1 := not meek._depth_reaches(player)
	meek.global_position = _at(main, Vector2(570.0, lane + 30.0))
	var m2 := meek._depth_reaches(player)
	meek.ai_enabled = true
	await _step(8)
	var m3 := meek.global_position.distance_to(_at(main, Vector2(570.0, lane + 30.0))) < 0.01
	_check(m1 and m2 and m3, "MONSTER DEPTH: a monster with no move at all is 'lined up' once it stands within the player's hurt circle (40 px off no, 30 px off yes), and then it just stands there  [%s %s %s]" % [m1, m2, m3])
	picker.queue_free()
	meek.queue_free()

	# ---- 近身的招横向也要真够得着才出: 判定段向前 100 + 人物的受击圆 32 = 132 以内。attack_range 配的是 300(站位的距离是它的 7 成半 = 225)——
	#      起点横向 200: 在 attack_range 里、也在站位的距离里, 可这一招够不着, 所以接着走近, 到 132 以内才出招; 左右两边各一只(范围按"朝着它"摆)。
	#      反过来: 招够得着、人还在站位的距离之外(attack_range 150 的 7 成半 = 112.5, 招向前 200 + 32 = 232 够得着 130 远的)——照样马上出, 不先走近
	#      飞行物不看横向: 放出去之后自己会飞, 横向由 range 管——判定段只有 50 长的飞行物, 隔 200 照样出; 纵深还是要够得着, 而且按它自己的范围算:
	#      普攻(纵深 +-32)够得着隔 50 的, 判定段写成了 +-8 的飞行物(够到 40)够不着——这时只出普攻; 隔 30 两样都够得着。
	#      隔 110(超出 64)的远程怪(不写移速 = 站着不动, 永远凑不齐)一直不放
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "t_short", "scene": "res://scenes/slime.tscn", "name": "T Short", "hp": 30, "cost": 10, "attack_range": 300, "move_speed": 240, "attack": {"box": [0, 0, 100, 80]}},
		{"id": "t_long", "scene": "res://scenes/slime.tscn", "name": "T Long", "hp": 30, "cost": 10, "attack_range": 150, "move_speed": 240, "attack": {"box": [0, 0, 200, 80]}},
		{"id": "t_archer", "scene": "res://scenes/slime.tscn", "name": "T Archer", "hp": 30, "cost": 10, "attack_range": 300, "keep_distance": 600,
			"skills": [{"name": "Far Bolt", "cooldown": 0, "range": [0, 500], "weight": 5, "hits": [{"kind": "shot", "from": 0.1, "speed": 600, "range": 600, "box": [0, 0, 50, 60], "damage": 3}]}]},
		{"id": "t_mixed", "scene": "res://scenes/slime.tscn", "name": "T Mixed", "hp": 30, "cost": 10, "attack_range": 300,
			"attack": {"box": [0, 0, 200, 80]},
			"skills": [{"name": "Narrow Bolt", "cooldown": 0, "range": [0, 500], "weight": 5, "hits": [{"kind": "shot", "from": 0.1, "speed": 600, "range": 600, "box": [0, 0, 50, 60], "area": {"rect": [0, -8, 50, 16]}, "damage": 3}]}]}]})
	MonsterDB._loaded = true
	park.call()
	await _step(1)
	var long_arm := MonsterDB.spawn("t_long") as Monster
	long_arm.position = _at(main, Vector2(530.0, lane))
	world.add_child(long_arm)
	await _step(2)
	var l1 := long_arm.state == Entity.State.ATTACK and long_arm.global_position.distance_to(_at(main, Vector2(530.0, lane))) < 0.01
	long_arm.queue_free()
	var mixed := MonsterDB.spawn("t_mixed") as Monster
	mixed.position = _at(main, Vector2(600.0, lane + 50.0))
	mixed.ai_enabled = false
	world.add_child(mixed)
	await _step(2)
	var only_basic := true
	var pool_far: Dictionary = {}
	var pool_near: Dictionary = {}
	for i in 200:
		only_basic = only_basic and mixed._pick_move(200.0, player) == Monster.BASIC
		pool_far[mixed._pick_move(200.0)] = true
	mixed.global_position = _at(main, Vector2(600.0, lane + 30.0))
	for i in 200:
		pool_near[mixed._pick_move(200.0, player)] = true
	var l2 := only_basic and pool_far.size() == 2 and pool_near.size() == 2
	_check(l1, "MONSTER REACH: a move that reaches past the standing distance is used at once - 130 px off, outside hold (112) but inside the move's reach (232), the monster swings without taking a step  [%s]" % l1)
	_check(l2, "MONSTER REACH: a shot's depth is judged by its own area - a bolt only 16 deep reaches 40 px of depth, so 50 px off only the basic attack (64) is picked; 30 px off both are; asked without a target both stay in the pool  [%s]" % l2)
	mixed.queue_free()
	park.call()
	await _step(1)
	var right := MonsterDB.spawn("t_short") as Monster
	var left := MonsterDB.spawn("t_short") as Monster
	var archer := MonsterDB.spawn("t_archer") as Monster
	var far := MonsterDB.spawn("t_archer") as Monster
	for pair: Array in [[right, Vector2(600.0, lane)], [left, Vector2(200.0, lane)], [archer, Vector2(600.0, lane + 40.0)], [far, Vector2(600.0, lane + 110.0)]]:
		(pair[0] as Monster).position = _at(main, pair[1])
		world.add_child(pair[0])
	await _step(1)
	var n0 := right.state != Entity.State.ATTACK and left.state != Entity.State.ATTACK and right.velocity.x != 0.0 and left.velocity.x != 0.0
	var first_dx := {}
	for i in 90:
		await _step(1)
		for m: Monster in [right, left]:
			if m.state == Entity.State.ATTACK and not first_dx.has(m):
				first_dx[m] = absf(m.global_position.x - player.global_position.x)
	var n1 := first_dx.has(right) and first_dx.has(left) and (first_dx[right] as float) <= 132.5 and (first_dx[left] as float) <= 132.5
	var n2 := right.facing == -1 and left.facing == 1
	var n3 := archer.global_position.distance_to(_at(main, Vector2(600.0, lane + 40.0))) < 0.01 and (archer.state == Entity.State.ATTACK or archer._cooldown > 0.0)
	_check(n0 and n1 and n2, "MONSTER REACH: a melee move is used only once its range touches the target's hurt circle - 200 px off, inside attack_range (300) and inside the standing distance (225), the monsters keep closing in and swing at 132 or less, from either side (range laid out towards the target)  [%s %s %s]" % [n0, n1, n2])
	var n4 := far.state != Entity.State.ATTACK and far._cooldown <= 0.0
	_check(n3 and n4, "MONSTER REACH: a shot is not held back by that - it flies on its own, so sideways only its range counts: a 50-long bolt is fired from 200 px off; in depth it still has to reach - an archer 110 px off the player's line, unable to walk, never fires  [%s %s]" % [n3, n4])
	for m: Monster in [right, left, archer, far]:
		m.queue_free()
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and MonsterDB.monster("slime") != null, "MONSTER DEPTH: the real monster table loads again after the test one  %s" % str(MonsterDB.errors))
	await _drop(main)

# ---------------------------------------------------------------- 纵轴判定的界面(任务 64): 状态面板的命中规则那一行、纵深够不着的计数, 中英文
func _test_hit_area_ui() -> void:
	var main := await _spawn_main()
	var hud: CanvasLayer = main.get_node("HUD")
	_check(hud._rule_label.text == "Hit rule:   range meets hurt circle  +  heights overlap\njumping raises the bbox, so low attacks miss\ncharacters never block each other, only terrain does"
		and _hud_label(main, "miss") == "Attacks out of depth range  0" and _hud_label(main, "lane").begins_with("Lane   Y"),
		"HIT RULE UI: the status panel states the rule - a range meeting the hurt circle plus overlapping heights - and counts the attacks that fell short in depth; the lane readout stays as a reference")
	I18n.set_locale("zh_CN")
	await _step(2)   # 那一行计数是每帧重写的
	_check(hud._rule_label.text == "命中规则:   地面上的范围碰到受击圆  +  高度重合\n跳跃会抬高包围盒, 低位攻击因此落空\n角色之间不卡位, 只有地形卡位" and _hud_label(main, "miss").begins_with("纵深够不着"),
		"HIT RULE UI: the same in Chinese")
	I18n.set_locale("en")
	await _drop(main)

# ---------------------------------------------------------------- 跳跃
func _test_jump() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var slime := _spawn_monster(main, "slime", Vector2(455, 416))
	var ogre := _spawn_monster(main, "ogre", Vector2(1200, 416))
	var arena: Arena = _room(main).arena
	player.global_position = _at(main, Vector2(400, 416))
	slime.global_position = _at(main, Vector2(455, 416))
	slime.facing = -1
	ogre.global_position = _at(main, Vector2(1200, 416))   # 先挪开
	await _step(2)
	var hp0: int = player.hp
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(10)
	_check(player.is_airborne() and player.height > 30.0, "player is airborne (height=%.0f)" % player.height)
	_check(player.bounds.end.y <= player.global_position.y - player.height + 1.0 and player.bounds.end.y >= player.global_position.y - player.height - 20.0,
		"bbox rises with the sprite while jumping (bbox bottom=%.1f, feet-visual=%.1f)" % [player.bounds.end.y, player.global_position.y - player.height])
	_check(arena.lane_of(player.global_position.y) == 1, "jumping does not change the lane")
	slime.start_attack(slime.attack)
	await _step(30)
	_check(player.hp == hp0, "LOW ATTACK misses an airborne player (hp=%d)" % player.hp)
	await _step(60)
	_check(not player.is_airborne(), "player landed")
	slime.global_position = _at(main, Vector2(455, player.global_position.y))
	slime.facing = -1
	slime.start_attack(slime.attack)
	await _step(30)
	_check(player.hp == hp0 - _damage(slime, player, slime.attack), "LOW ATTACK hits a grounded player (hp=%d)" % player.hp)
	# 食人魔的高位攻击: 跳起来也躲不掉
	player.hp = hp0
	player.knockback = Vector2.ZERO
	player.global_position = _at(main, Vector2(400, 416))
	player.velocity = Vector2.ZERO
	slime.global_position = _at(main, Vector2(1200, 416))   # 史莱姆挪开
	ogre.global_position = _at(main, Vector2(500, 416))
	ogre.facing = -1
	await _step(2)
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(10)
	ogre.start_attack(ogre.attack)
	await _step(22)
	_check(player.is_airborne(), "player is still in the air when the smash lands (height=%.0f)" % player.height)
	_check(player.hp == hp0 - _damage(ogre, player, ogre.attack), "TALL ATTACK still hits an airborne player (hp=%d)" % player.hp)
	# 空中攻击: 低空时向下砍能打到地面的矮怪
	await _drop(main)
	main = await _spawn_main()
	player = _player(main)
	slime = _spawn_monster(main, "slime", Vector2(450, 416))
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	await _step(2)
	hp0 = slime.hp
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(3)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(20)
	_check(slime.hp == hp0 - _damage(player, slime, player.air_slash), "AIR ATTACK hits a short slime while low in the air (hp %d -> %d)" % [hp0, slime.hp])
	_check(slime.is_airborne(), "air slash launches the slime")
	await _drop(main)

# ---------------------------------------------------------------- 死亡与复活
## 地城里打空的房间保持清空: 怪物死了不再重生; 玩家死后在进入房间时的位置复活。
func _test_death_respawn() -> void:
	var main := await _spawn_main()
	var d := _dungeon(main)
	var player := _player(main)
	var world: Node2D = d.room.world
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	var slime := _spawn_monster(main, "slime", Vector2(470, 416))
	await _step(2)
	# 打死史莱姆
	var deaths := [0]
	slime.died.connect(func(_entity: Entity) -> void: deaths[0] += 1)
	slime.hp = 1
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(20)
	_check(slime.is_dead() and deaths[0] == 1, "DEATH: the slime dies and 'died' fires once (hp=%d)" % slime.hp)
	await _step(150)
	_check(not is_instance_valid(slime), "DEATH: the dead slime node is freed")
	_check(_count_monsters(world) == 0, "DUNGEON: a cleared room stays cleared - the monster does not respawn")
	# 玩家死亡 -> 1.6 秒后在进入这个房间时的位置(起点房中央)满血复活
	var player_deaths := [0]
	player.died.connect(func(_entity: Entity) -> void: player_deaths[0] += 1)
	var biter := _spawn_monster(main, "slime", Vector2(455, 416))
	biter.facing = -1
	# 带着增益死: 复活之后增益没了(同读档, 见 Player 的文件头)
	var ward := SkillDef.Scaled.new()
	ward.base = 10.0
	player._apply_buff(_test_buff("respawn_ward", {"atk": ward}), 1)
	var buffed := player.buffs().has("respawn_ward")
	player.hp = 1
	player.mp = 5.0
	await _step(2)
	biter.start_attack(biter.attack)
	await _step(30)
	_check(player.is_dead() and player_deaths[0] == 1, "DEATH: the player dies and 'died' fires once (hp=%d)" % player.hp)
	await _step(110)
	_check(not player.is_dead() and player.hp == player.max_hp and player.mp == float(player.max_mp),
		"RESPAWN: the player revives with full HP and MP 1.6s later, like a coin in DNF (hp=%d, mp=%.1f)" % [player.hp, player.mp])
	_check(buffed and player.buffs().is_empty(), "RESPAWN: a buff that was on when the player died is gone after the revive, the same as when a save is loaded")
	_check(player.global_position.distance_to(_at(main, Vector2(640, 464))) < 0.01,
		"RESPAWN: the player revives where it entered the room, i.e. the room centre (%.1f, %.1f)" % [player.global_position.x, player.global_position.y])
	await _drop(main)

# ---------------------------------------------------------------- 大小不一的房间
## 手工摆的不同大小的房间(纯数据的测试用):
##   SSS 1     起点 3 x 1, 右边一格, 下面一格 + 2 x 1 的 Boss 房
##   .2BB
func _patch_layout() -> DungeonLayout:
	return DungeonLayout.from_rooms([
		RoomDef.new(Vector2i(0, 0), Vector2i(3, 1)),
		RoomDef.new(Vector2i(3, 0), Vector2i.ONE),
		RoomDef.new(Vector2i(1, 1), Vector2i.ONE),
		RoomDef.new(Vector2i(2, 1), Vector2i(2, 1)),
	], Vector2i(0, 0), Vector2i(2, 1))

## 大小不一的房间: 地面按单元数拼起来、格高不变、镜头跟着人走但画面不出房间、一条边上的好几扇门各自通向不同的房间;
## 精英房 / 奇遇房在场景里的样子(HUD 上的类型、刷不刷怪、门锁不锁)
func _test_room_sizes() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	await game.enter_dungeon(_make_dungeon("wide", "Wide", 1, 3), _wide_layout())
	await _step(2)
	var d := _dungeon(main)
	var a := d.room
	var arena: Arena = a.arena
	var unit := DungeonLayout.UNIT
	var inset: float = arena.door_arrive_inset
	_check(d.cell == Vector2i(0, 0) and a.plan != null and a.plan.size == Vector2i(3, 2) and a.units() == 6 and a.plan.kind == RoomDef.Kind.START,
		"ROOM SIZE: the start room is the 3 x 2 room of the layout (6 units)")
	# 地面 = 3 个单元宽 x 2 个单元深, 四周的留白和一屏的房间一样; 格高不变(每格 32 px)
	_check(arena.position == Vector2(Room.MARGIN_X, Room.WALL_DEPTH) and arena.size == Vector2(unit.x * 3.0, unit.y * 2.0) - Vector2(Room.MARGIN_X * 2.0, Room.WALL_DEPTH + Room.FRONT_DEPTH) and is_equal_approx(arena.size.y, 976.0),
		"ROOM SIZE: the ground of a 3 x 2 room spans the merged units minus the usual margins (%s x %s)" % [arena.size.x, arena.size.y])
	_check(arena.lane_mode == Arena.LaneMode.FIXED_HEIGHT and is_equal_approx(arena.get_lane_height(), 64.0) and arena.get_lane_count() == 16 and arena.lane_of(336.0) == 0 and arena.lane_of(1311.9) == 15,
		"ROOM SIZE: the lane height stays 64 px, so a room two units deep has %d lanes" % arena.get_lane_count())
	_check(a.frame() == Rect2(Vector2.ZERO, unit * Vector2(3, 2)) and arena.frame == a.frame() and a.center == arena.position + arena.size * 0.5,
		"ROOM SIZE: the room's frame is the whole 3 x 2 block of screen units, and the arena's back wall covers it")
	# 门: 右边一扇(y = 1184)、下面一扇(x = 2560), 都开在地面上
	_check(arena.doors.size() == 2 and arena.door_count(DungeonLayout.Dir.RIGHT) == 1 and arena.door_count(DungeonLayout.Dir.DOWN) == 1
		and arena.door_count(DungeonLayout.Dir.LEFT) == 0 and arena.door_count(DungeonLayout.Dir.UP) == 0,
		"ROOM SIZE: a 3 x 2 room has the two doors of the layout, one on its right side and one on its front")
	_check(is_equal_approx(arena.door_center(DungeonLayout.Dir.RIGHT), 1184.0) and is_equal_approx(arena.door_center(DungeonLayout.Dir.DOWN), 2560.0)
		and is_equal_approx(arena.door_arrival(DungeonLayout.Dir.RIGHT).distance_to(Vector2(unit.x * 3.0 - Room.MARGIN_X - inset, 1184.0)), 0.0),
		"ROOM SIZE: the doors sit where the shared edge segments are (y = 1184, x = 2560), not at the unit's middle")
	_check(not arena.doors_locked, "ROOM SIZE: the start room's doors are open")
	# 镜头: 一屏大的房间固定在正中; 大房间里跟着人走(隔着死区: 镜头只挪到把人物框回死区的边上, 任务 61), 画面不出房间
	var camera: CameraRig = d.camera
	_check(camera.global_position.distance_to(a.center) < 0.01 and d.camera.focus.distance_to(player.global_position) < 0.01, "CAMERA: the camera starts on the player in the middle of the big room")
	var inside := true
	var follows := true
	for p in [Vector2(100.0, 400.0), Vector2(900.0, 700.0), Vector2(3700.0, 1250.0), Vector2(2000.0, 1290.0)]:
		player.global_position = p
		await _step(1)
		var view := Rect2(camera.global_position - Dungeon.ROOM_SIZE * 0.5, Dungeon.ROOM_SIZE)
		inside = inside and view.position.x >= a.frame().position.x - 0.01 and view.position.y >= a.frame().position.y - 0.01 \
			and view.end.x <= a.frame().end.x + 0.01 and view.end.y <= a.frame().end.y + 0.01
		# 镜头中心 = 它跟着的那个点(夹在房间的范围里), 人物被框在死区里
		follows = follows and camera.global_position.distance_to(CameraRig.clamp_center(a.frame(), d.camera.focus, Dungeon.ROOM_SIZE * 0.5)) < 0.01 and d.dead_zone.grow(0.01).has_point(player.global_position - d.camera.focus)
	_check(follows and camera.global_position == Vector2(2240.0, 1074.0), "CAMERA: in a big room the camera follows the player through its dead zone - stopped here with the player 240 px to the left of and 216 px below its centre - but never leaves the room's frame (%.1f, %.1f)" % [camera.global_position.x, camera.global_position.y])
	_check(inside, "CAMERA: the view never leaves the room (the camera is clamped to the room's frame)")
	_check(CameraRig.clamp_center(Rect2(Vector2.ZERO, unit), Vector2(900.0, 100.0), Dungeon.ROOM_SIZE * 0.5) == unit * 0.5, "CAMERA: a one-screen room keeps the camera fixed at its centre")
	_check(is_equal_approx(CameraRig.clamp_center(a.frame(), Vector2(10.0, 10.0), Dungeon.ROOM_SIZE * 0.5).x, unit.x * 0.5), "CAMERA: clamped to the room's edge, the camera sits half a screen inside it")
	# 人物只是被挪到了房间外面(不在任何门洞里): 不算走出房门, 不换房间
	player.global_position = Vector2(2000.0, 1400.0)
	await _step(1)
	_check(d.cell == Vector2i(0, 0) and not d.transitioning and player.input_locked == false, "DOOR: standing outside the room but not in a doorway does not change rooms")
	player.global_position = a.center
	await _step(1)

	# 走进右门 -> Boss 房(1 x 2): 从它左边两扇门里靠上的那扇进来
	var went: bool = await _walk_into_door(main, DungeonLayout.Dir.RIGHT, Vector2(unit.x * 3.0 - Room.MARGIN_X - 120.0, 1197.0))
	_check(went and d.cell == Vector2i(3, 1), "ROOM SIZE: walking into the 3 x 2 room's right door leads to the room behind that door")
	_pacify(main)
	await _step(30)
	var b := d.room
	var local := b.to_local(player.global_position)
	_check(not d.transitioning and local.distance_to(Vector2(Room.MARGIN_X + inset, 1197.0 - unit.y)) <= 1.0,
		"ROOM SIZE: the player arrives through the matching door of the 1 x 2 room, keeping the offset (%.1f, %.1f)" % [local.x, local.y])
	_check(b.plan != null and b.plan.size == Vector2i(1, 2) and b.frame() == Rect2(Vector2(3, 1) * unit, Vector2(1, 2) * unit)
		and b.arena.size == Vector2(unit.x - Room.MARGIN_X * 2.0, unit.y * 2.0 - Room.WALL_DEPTH - Room.FRONT_DEPTH),
		"ROOM SIZE: the boss room is 1 x 2: one screen wide, two units deep")
	_check(b.arena.door_count(DungeonLayout.Dir.LEFT) == 2 and is_equal_approx(b.arena.door_center(DungeonLayout.Dir.LEFT, 0), 1184.0) and is_equal_approx(b.arena.door_center(DungeonLayout.Dir.LEFT, 1), 1904.0),
		"ROOM SIZE: the 1 x 2 room has two doors on its left side, one per room next to it")
	_check(b.arena.door_index(DungeonLayout.Dir.LEFT, 1200.0) == 0 and b.arena.door_index(DungeonLayout.Dir.LEFT, 1894.0) == 1 and b.arena.door_index(DungeonLayout.Dir.UP, 0.0) == -1
		and not b.arena.door_passes(DungeonLayout.Dir.LEFT, 1894.0, 20.0) and not b.arena.door_passes(DungeonLayout.Dir.LEFT, 1544.0, 20.0),
		"ROOM SIZE: door_index picks the door on that side nearest to a position; the boss room's locked doors let nobody through")
	d.room.arena.doors_locked = false
	_check(b.arena.door_passes(DungeonLayout.Dir.LEFT, 1894.0, 20.0) and not b.arena.door_passes(DungeonLayout.Dir.LEFT, 1544.0, 20.0)
		and is_equal_approx(b.arena.clamp_to_range(DungeonLayout.Dir.LEFT, 2000.0, 24.0), 1968.0) and is_equal_approx(b.arena.clamp_to_range(DungeonLayout.Dir.LEFT, 1190.0, 24.0), 1190.0),
		"ROOM SIZE: once open, each doorway passes and clamps on its own (the player is held in the doorway they are standing in)")
	d.room.arena.doors_locked = true
	_check(b.arena.doors_locked and b.live_monster_count() > 0 and _ids_of(b).count("ogre_boss") == 1, "ROOM SIZE: the boss room holds the dungeon's boss behind locked doors")

	_check(camera.global_position.distance_to(Vector2(unit.x * 3.5, 1197.0)) < 0.01, "CAMERA: in a room one screen wide the camera only moves up and down (%.1f, %.1f)" % [camera.global_position.x, camera.global_position.y])
	_check(_hud_label(main, "kind") == "1 x 2      BOSS", "ROOM SIZE: the HUD shows the room's size and kind  [%s]" % _hud_label(main, "kind"))

	# jump_to 认房间里的任何一个格子; 镜头不滑动
	d.jump_to(Vector2i(2, 1))
	await _step(2)
	_check(d.cell == Vector2i(0, 0) and _room(main).units() == 6 and camera.global_position == Vector2(unit.x * 3.0 - unit.x * 0.5, unit.y * 2.0 - unit.y * 0.5),
		"ROOM SIZE: jump_to accepts any unit of a big room and puts the camera on its first door's landing spot")
	# 起点房的下门 -> 下面的 2 x 1 房间; 从它右边的门进 Boss 房左边的第二扇门
	went = await _walk_into_door(main, DungeonLayout.Dir.DOWN, Vector2(2572.0, 1250.0))
	_pacify(main)
	await _step(30)
	_check(went and d.cell == Vector2i(1, 2) and d.room.plan != null and d.room.plan.size == Vector2i(2, 1) and d.room.units() == 2, "ROOM SIZE: the 3 x 2 room's front door leads down into the 2 x 1 room")
	local = d.room.to_local(player.global_position)
	_check(local.distance_to(Vector2(2560.0 + 12.0 - unit.x, Room.WALL_DEPTH + inset)) <= 1.0,
		"ROOM SIZE: the player arrives at the 2 x 1 room's back door, keeping the offset (%.1f, %.1f)" % [local.x, local.y])
	# 这个房间里有怪, 门锁着: 清空以后才走得出去
	_kill_all(main)
	await _step(5)
	_check(not d.room.arena.doors_locked, "ROOM SIZE: clearing the 2 x 1 room opens its doors")
	# (_walk_into_door 的坐标是世界坐标: 这个房间在 (1280, 1440), 右门在 x = 3840 - 64、y = 1904)
	went = await _walk_into_door(main, DungeonLayout.Dir.RIGHT, Vector2(unit.x * 3.0 - Room.MARGIN_X - 120.0, 1904.0))
	_pacify(main)
	await _step(30)
	_check(went and d.cell == Vector2i(3, 1), "ROOM SIZE: the 2 x 1 room's right door leads into the boss room's second left door")
	local = d.room.to_local(player.global_position)
	_check(local.distance_to(Vector2(Room.MARGIN_X + inset, 1904.0 - unit.y)) <= 1.0, "ROOM SIZE: the player comes out of that second door (%.1f, %.1f)" % [local.x, local.y])
	_check(_content_is_valid(d.room), "ROOM SIZE: in the big rooms the monsters keep clear of the obstacles and of every door's landing spot")

	# 精英房 / 奇遇房: 按配置生成一个地牢, 逐个房间看
	var def := _make_dungeon("kinds", "Kinds", 1, 6)
	def.elites = [_allow("ogre")]
	def.elite_rooms = 1
	def.event_rooms = 1
	d.def = def
	d.build(DungeonLayout.generate(6, Vector2i(7, 6), 2024, 1, 1))
	await _step(2)
	var kinds := {}
	var elite_ok := true
	var event_ok := true
	var obstacle_ok := true
	var polite_ok := true
	for c in d.layout.cells:
		var room_def := d.layout.room(c)
		kinds[room_def.kind] = true
		d.jump_to(c)
		await _step(2)
		_pacify(main)
		var r := d.room
		obstacle_ok = obstacle_ok and _obstacles_in(r).size() <= Room._obstacle_budget(r.arena.size)
		polite_ok = polite_ok and _obstacles_are_polite(r)
		match room_def.kind:
			RoomDef.Kind.ELITE:
				# 精英房 = 固定 1 只精英(elite_count 不写 1; 这里的精英是食人魔, 排在最前面、是精英身份)+ 照普通房间取的小怪(普通身份)。
				# HUD 上"用了的怪物值"比房间的怪物值多出精英的那 50
				var lead_ok := r.monsters.size() >= 2 and r.monsters[0].rank == Monster.Rank.ELITE and r.monsters[0].def.id == "ogre" \
					and r.monsters.slice(1).all(func(m: Monster) -> bool: return m.rank == Monster.Rank.NORMAL) and r.arena.doors_locked and _content_is_valid(r) \
					and r.points_used == 50 + _cost_of(_ids_of(r).slice(1)) and _hud_label(main, "points") == "Points  %d / %d" % [r.points_used, r.points_budget()]
				elite_ok = lead_ok and _hud_label(main, "kind").ends_with("      ELITE")
			RoomDef.Kind.EVENT:
				event_ok = _hud_label(main, "kind").ends_with("      EVENT") and r.plan.size == Vector2i.ONE and r.monsters.is_empty() and _obstacles_in(r).is_empty() \
					and not r.arena.doors_locked and not r.had_monsters and d.cleared.has(c)
	_check(kinds.size() == 5, "ROOM KINDS: a generated dungeon has all five kinds of room (start, boss, elite, event, normal)")
	_check(elite_ok, "ROOM KINDS: an elite room leads with its fixed elite (one ogre) and fills up with normal monsters, behind locked doors; the HUD names it ELITE and shows the points spent (the elite's on top of the room's)")
	_check(event_ok, "ROOM KINDS: an event room is 1 x 1, holds no monsters or obstacles, its doors are open from the start, and the HUD names it EVENT")
	_check(obstacle_ok and polite_ok, "ROOM SIZE: no room holds more obstacles than its ground's budget (the one-screen room's density), and every obstacle keeps clear of the door keep-outs and of the monster packs")
	await _drop(main)

# ---------------------------------------------------------------- 镜头的死区(任务 61)
## 地牢里比一屏大的房间里镜头跟着人走, 但隔着一块死区(Dungeon.dead_zone): 人物的脚底在以"镜头跟着的点"为中心的这块里走动时镜头不动,
## 走出了才跟——只挪到把人物框回死区的边上。考的是跟法的算式、游戏里横竖两头、头不出屏幕 / 画面不出房间、镜头被房间夹住的时候、
## 换房间 / jump_to / 重新生成之后对到落点、focus_on、死区是空的 / 换了大小、一屏大的房间和城镇里不动。
## 死区画不画(F1)无头考不到, 只靠截图
func _test_camera_dead_zone() -> void:
	var zone := Rect2(-240.0, -40.0, 480.0, 256.0)
	var half := Dungeon.ROOM_SIZE * 0.5
	# --- 算式(不依赖场景): focus 是镜头跟着的点, zone 是人物的脚底相对它的活动范围, 第三个参数是脚底的位置
	var f0 := Vector2(100.0, 100.0)
	_check(CameraRig.follow_target(f0, Vector2(300.0, 200.0), zone) == f0, "DEAD ZONE: inside the zone (the player's feet 200 px right of and 100 px below the focus) the focus stays put")
	_check(CameraRig.follow_target(f0, Vector2(340.0, 140.0), zone) == f0, "DEAD ZONE: standing right on the edge still counts as inside")
	_check(CameraRig.follow_target(f0, Vector2(500.0, 100.0), zone) == Vector2(260.0, 100.0), "DEAD ZONE: walking out on the right, the focus follows until it is 240 px left of the player")
	_check(CameraRig.follow_target(f0, Vector2(-200.0, 100.0), zone) == Vector2(40.0, 100.0), "DEAD ZONE: ...on the left, until it is 240 px right of him")
	_check(CameraRig.follow_target(f0, Vector2(100.0, 400.0), zone) == Vector2(100.0, 184.0), "DEAD ZONE: ...downwards, until it is 216 px above his feet")
	_check(CameraRig.follow_target(f0, Vector2(100.0, 40.0), zone) == Vector2(100.0, 80.0), "DEAD ZONE: ...upwards only 40 px below his feet - a 288-tall character's head has to stay on screen")
	_check(CameraRig.follow_target(f0, Vector2(600.0, 500.0), zone) == Vector2(360.0, 284.0), "DEAD ZONE: ...and out on both axes at once, each axis on its own")
	_check(CameraRig.follow_target(f0, Vector2(900.0, 900.0), Rect2()) == Vector2(900.0, 900.0), "DEAD ZONE: an empty zone is no dead zone - the focus sits on the player, as before task 61")
	_check(CameraRig.follow_target(f0, Vector2(100.0, 316.0), zone) == f0, "DEAD ZONE: ...216 px below the focus is the zone's bottom edge (still inside)")
	_check(CameraRig.follow_target(f0, Vector2(900.0, 900.0), Rect2(-240.0, -40.0, -480.0, -256.0)) == Vector2(1140.0, 940.0), "DEAD ZONE: a zone whose size is written negative is the same box, read from its far corner (the focus 240 px right of and 40 px below the player)")
	_check(CameraRig.follow_target(f0, Vector2(300.0, 200.0), Rect2(-100.0, -50.0, 200.0, 100.0)) == Vector2(200.0, 150.0), "DEAD ZONE: another zone size is honoured (200 x 100 here)")
	_check(CameraRig.clamp_center(Rect2(Vector2.ZERO, Dungeon.ROOM_SIZE * Vector2(3, 2)), f0, Dungeon.ROOM_SIZE * 0.5) == half
		and CameraRig.clamp_center(Rect2(Vector2.ZERO, Dungeon.ROOM_SIZE), Vector2(900.0, 100.0), Dungeon.ROOM_SIZE * 0.5) == half,
		"DEAD ZONE: the view itself is still clamped to the room - the focus cannot pull it within half a screen of the frame's edge")

	# --- 游戏里: 3 x 2 的起点房(横竖都比一屏大)
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	await game.enter_dungeon(_make_dungeon("dz", "Dead Zone", 1, 3), _wide_layout())
	await _step(2)
	var d := _dungeon(main)
	var a := d.room
	var camera: CameraRig = d.camera
	_check(d.dead_zone == zone and camera.global_position == a.center and d.camera.focus == player.global_position and player.global_position == a.center,
		"DEAD ZONE: setup - the scene carries the 480 x 256 zone, and in a 3 x 2 room the camera and its focus start on the player in the middle")
	_check(int(floor(200.0 / (player.move_speed / 60.0))) > 10 and player.move_speed < 600.0, "DEAD ZONE: setup - walking 200 px takes more than ten frames, so the steps below are measured over real movement")
	var c0 := camera.global_position
	var px := player.move_speed / 60.0   # 每帧走多远
	# 横向: 死区里走 200, 镜头一点不动
	await _walk(main, "move_right", int(floor(200.0 / px)))
	_check(camera.global_position.distance_to(c0) < 0.01 and d.camera.focus.distance_to(c0) < 0.01 and player.global_position.x > c0.x + 190.0,
		"DEAD ZONE: walking 200 px to the right - inside the zone - the camera does not move at all (the player is now %.0f px right of its centre)" % (player.global_position.x - c0.x))
	# 再走 300, 出了死区的右边: 镜头跟着, 镜头中心一直在人物左边 240
	await _walk(main, "move_right", int(ceil(300.0 / px)))
	_check(absf(camera.global_position.x - (player.global_position.x - 240.0)) <= 0.01 and camera.global_position.y == c0.y and camera.global_position.x > c0.x + 200.0,
		"DEAD ZONE: walking on past the zone's edge the camera follows, keeping exactly 240 px between its centre and the player (%.0f px walked, the camera moved %.0f)" % [player.global_position.x - c0.x, camera.global_position.x - c0.x])
	# 掉头: 往回 150 还在死区里, 镜头不动; 再往回 400 出了左边, 镜头在人物右边 240
	var c2 := camera.global_position
	await _walk(main, "move_left", int(floor(150.0 / px)))
	_check(camera.global_position.distance_to(c2) < 0.01 and player.global_position.x < c2.x + 140.0, "DEAD ZONE: turning round, the camera stays put while the player is back inside the zone")
	await _walk(main, "move_left", int(ceil(400.0 / px)))
	_check(absf(camera.global_position.x - (player.global_position.x + 240.0)) <= 0.01 and camera.global_position.x < c2.x - 50.0 and camera.global_position.y == c0.y,
		"DEAD ZONE: ...and follows again once he crosses the zone's other edge, now 240 px behind him (%.0f px walked back in all)" % (c2.x + 240.0 - player.global_position.x))
	# 竖向: 往下 200(同一排格子里上下换格)镜头不动; 再往下 150 才跟, 镜头中心在脚底上方 216
	var c3 := camera.global_position
	await _walk(main, "move_down", int(floor(200.0 / px)))
	_check(camera.global_position.distance_to(c3) < 0.01 and player.global_position.y > c3.y + 190.0, "DEAD ZONE: walking 200 px down - changing lanes within the band - the camera does not move either")
	await _walk(main, "move_down", int(ceil(150.0 / px)))
	_check(absf(camera.global_position.y - (player.global_position.y - 216.0)) <= 0.01 and camera.global_position.x == c3.x,
		"DEAD ZONE: further down than that it follows, 216 px above the player's feet (his feet sit 576 px down the screen)")
	# 往回走: 从死区的下沿走回上沿(256 = 死区的高, 一个单元的地面纵深)之前镜头不动; 过了上沿才跟, 镜头中心在脚底下方最多 40
	var c4 := camera.global_position
	await _walk(main, "move_up", int(floor(240.0 / px)))
	_check(camera.global_position.distance_to(c4) < 0.01, "DEAD ZONE: walking back up 240 px the camera still does not move - the zone is a whole unit's ground deep")
	await _walk(main, "move_up", int(ceil(60.0 / px)))
	_check(absf(camera.global_position.y - (player.global_position.y + 40.0)) <= 0.01 and camera.global_position.x == c4.x,
		"DEAD ZONE: past the zone's top edge it follows, never more than 40 px below the feet")
	# 什么样的人物位置头都不出屏幕, 画面不出房间: 把人物直接挪到房间地面的一圈位置上(镜头只挪到把他框回死区的边上)
	var heads_ok := true
	var views_ok := true
	var framed_ok := true
	var highest := INF
	var lowest := -INF
	for gy in [336.0, 500.0, 700.0, 900.0, 1100.0, 1312.0]:
		for gx in [200.0, 800.0, 1400.0, 1920.0, 2500.0, 3100.0, 3640.0]:
			player.global_position = Vector2(gx, gy)
			await _step(1)
			# 头顶 / 脚底在屏幕上的 y(镜头不放大: 屏幕坐标 = 世界坐标 - 画面的左上角)
			var top := player.global_position.y - GameData.CHAR_TALL - (camera.global_position.y - half.y)
			var feet := player.global_position.y - (camera.global_position.y - half.y)
			heads_ok = heads_ok and top >= 0.0 and feet <= Dungeon.ROOM_SIZE.y
			highest = minf(highest, top)
			lowest = maxf(lowest, feet)
			views_ok = views_ok and a.frame().grow(0.01).encloses(Rect2(camera.global_position - half, Dungeon.ROOM_SIZE))
			framed_ok = framed_ok and zone.grow(0.01).has_point(player.global_position - d.camera.focus)
	_check(heads_ok and views_ok and framed_ok,
		"DEAD ZONE: wherever the player is put in a 3 x 2 room, the camera keeps his whole 288 px on screen (his head at best %.0f px below the top, his feet at lowest %.0f px down), keeps him inside the zone and the view inside the room" % [highest, lowest])
	# 人物被直接挪走: 没有 focus_on 的话镜头只挪到把他框回死区的边上(镜头原来在 (2500, 900): 人物到了它的右上, 落在死区的右上角)
	d.focus_on(Vector2(2500.0, 900.0))
	player.global_position = Vector2(3000.0, 700.0)
	await _step(1)
	_check(d.camera.focus.distance_to(Vector2(2760.0, 740.0)) < 0.01 and camera.global_position.distance_to(Vector2(2760.0, 740.0)) < 0.01,
		"DEAD ZONE: moving the player somewhere else by hand only drags the camera to the zone's edge nearest him (he lands on the zone's corner: 240 left / 40 above)  %s" % str(d.camera.focus))
	# 镜头被房间的范围夹住的时候(人物贴着房间的右边): 跟着的点照样是人物左边 240, 往回走先不动、过了才接着跟, 不跳
	player.global_position = Vector2(3700.0, 824.0)
	await _step(1)
	_check(absf(camera.global_position.x - 3200.0) < 0.01 and absf(d.camera.focus.x - 3460.0) < 0.01,
		"DEAD ZONE: the player at the room's far right - the view is pinned half a screen inside the room's edge while the focus is still 240 px behind him")
	await _walk(main, "move_left", int(ceil(300.0 / px)))
	_check(absf(camera.global_position.x - 3200.0) < 0.01 and absf(d.camera.focus.x - 3460.0) < 0.01, "DEAD ZONE: walking back 300 px moves nothing yet (he is inside the zone again)")
	await _walk(main, "move_left", int(ceil(260.0 / px)))
	_check(absf(camera.global_position.x - 3200.0) < 0.01 and absf(d.camera.focus.x - (player.global_position.x + 240.0)) <= 0.01 and d.camera.focus.x > 3200.0,
		"DEAD ZONE: past the zone's far edge the focus follows him while the view stays pinned to the room")
	await _walk(main, "move_left", int(ceil(200.0 / px)))
	_check(absf(camera.global_position.x - (player.global_position.x + 240.0)) <= 0.01 and camera.global_position.x < 3200.0,
		"DEAD ZONE: ...and once the focus is back inside the clamp the view moves with it - it never jumps")
	# focus_on: 截图 / 测试直接把镜头对到某一点
	d.focus_on(Vector2(1000.0, 900.0))
	_check(d.camera.focus == Vector2(1000.0, 900.0) and camera.global_position == Vector2(1000.0, 900.0), "DEAD ZONE: focus_on snaps the camera and its focus to a point at once")
	# 死区写成空的 = 没有死区, 一步不差地跟着; 换了大小下一帧就管用
	d.dead_zone = Rect2()
	player.global_position = Vector2(1200.0, 700.0)
	await _step(1)
	_check(camera.global_position.distance_to(player.global_position) < 0.01 and d.camera.focus.distance_to(player.global_position) < 0.01, "DEAD ZONE: with an empty zone the camera sits on the player again, as before task 61")
	d.dead_zone = Rect2(-100.0, -50.0, 200.0, 100.0)
	player.global_position = Vector2(1200.0, 1200.0)
	await _step(1)
	_check(d.camera.focus.distance_to(Vector2(1200.0, 1150.0)) < 0.01 and camera.global_position.distance_to(Vector2(1200.0, 1080.0)) < 0.01,
		"DEAD ZONE: another zone size takes effect on the very next frame (100 x 50: the focus 50 px above the feet, the view stopped at the room's front)  %s" % str(d.camera.focus))
	d.dead_zone = zone

	# --- 换房间: 跟着的点对到落点, 镜头落在它夹在房间范围里的位置(和原来一样)
	player.global_position = Vector2(2000.0, 824.0)
	d.focus_on(player.global_position)
	var unit := DungeonLayout.UNIT
	var went: bool = await _walk_into_door(main, DungeonLayout.Dir.RIGHT, Vector2(unit.x * 3.0 - Room.MARGIN_X - 120.0, 1197.0))
	_pacify(main)
	await _step(30)
	_check(went and d.cell == Vector2i(3, 1) and not d.transitioning and d.camera.focus == player.global_position
		and camera.global_position == CameraRig.clamp_center(d.room.frame(), player.global_position, Dungeon.ROOM_SIZE * 0.5) and camera.global_position == Vector2(unit.x * 3.5, 1197.0),
		"DEAD ZONE: after a room change the focus sits on the player's landing spot and the camera where it always landed  %s" % str(camera.global_position))
	# 这个房间一屏宽: 横向照旧不动(死区的横向用不上), 竖向隔着死区
	var boss_cam := camera.global_position
	await _walk(main, "move_right", int(floor(200.0 / px)))
	_check(camera.global_position == boss_cam, "DEAD ZONE: in a room one screen wide walking 200 px sideways still moves nothing - the view is pinned there")
	d.jump_to(Vector2i(2, 1))
	await _step(2)
	_check(d.cell == Vector2i(0, 0) and d.camera.focus == player.global_position and camera.global_position == Vector2(unit.x * 3.0 - unit.x * 0.5, unit.y * 2.0 - unit.y * 0.5),
		"DEAD ZONE: jump_to puts the focus on the landing spot as well, the camera on the clamp of it")
	# jump_to 之后死区照旧管用
	player.global_position = d.room.center
	d.focus_on(d.room.center)
	await _step(1)
	var back := camera.global_position
	await _walk(main, "move_left", int(floor(200.0 / px)))
	_check(camera.global_position == back and back == d.room.center, "DEAD ZONE: after jump_to the zone is still in force - walking 200 px does not move the camera")
	# 重新生成布局: 跟着的点回到起点房的正中
	d.build(_wide_layout())
	await _step(2)
	_check(d.cell == Vector2i(0, 0) and d.camera.focus == d.room.center and camera.global_position == d.room.center, "DEAD ZONE: rebuilding the dungeon starts the focus over on the start room's centre")
	await _drop(main)

	# --- 一屏大的房间: 镜头固定在正中, 死区用不上
	main = await _spawn_main()
	d = _dungeon(main)
	camera = d.camera
	player = _player(main)
	var centre := camera.global_position
	var still := true
	for p in [Vector2(150.0, 350.0), Vector2(1100.0, 580.0), Vector2(640.0, 464.0)]:
		player.global_position = _at(main, p)
		await _step(1)
		still = still and camera.global_position == centre
	_check(still and centre == Dungeon.ROOM_SIZE * 0.5, "DEAD ZONE: a one-screen room keeps its camera fixed in the middle of the screen whatever the player does  %s" % str(centre))
	await _drop(main)

	# --- 城镇: 每个街区正好一屏, 镜头固定在街区正中(死区是地牢的)
	main = await _spawn()
	var town := _game(main).place as PlaceMap
	_mouse_move(Vector2(-200.0, -200.0))
	centre = _game(main).camera.global_position
	await _walk(main, "move_right", 20)
	_check(_game(main).camera.global_position == centre and centre == town.current.center and not town.transitioning, "DEAD ZONE: in town the camera stays on the district's centre while the player walks")
	await _drop(main)

## 按住 action 走 frames 帧, 松开再走一帧(镜头在每个物理帧里跟, 量"走多远 / 镜头动没动")
func _walk(main: Node2D, action: String, frames: int) -> void:
	Input.action_press(action)
	await _step(frames)
	Input.action_release(action)
	await _step(1)

# ---------------------------------------------------------------- 碰撞管理器的登记表
## 换房间时旧房间整个被释放。BattleSpace 的实体 / 障碍列表里不能留下已经释放的节点:
## 调试绘制和地形查询都直接遍历这两个列表, 碰到已释放的节点在编辑器里报错, 脱离编辑器运行时直接崩溃。
## 时机: queue_free() 的节点要到"下一帧物理步末尾"才真正释放, 所以在那一帧的 process_frame 之后检查。
func _test_registry() -> void:
	var main := await _spawn_main()
	var d := _dungeon(main)
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	# 下面那个房间在这个种子下有 1 块障碍: 最后要比"登记表里的障碍 = 新房间里的障碍", 得有障碍可比
	var cross := DungeonLayout.from_cells(CROSS, START, BOSS)
	cross.rng_seed = 2
	d.build(cross)
	await _step(2)
	# 起点房里放一块石头和一只怪物, 然后从下面的前门离开(下面的房间里有障碍和怪物): 它们会随旧房间一起释放
	var old_room := d.room
	var block := Obstacle.new()
	block.size = Vector2(80, 40)
	block.position = _at(main, Vector2(420, 380))
	old_room.world.add_child(block)
	var slime := _spawn_monster(main, "slime", Vector2(700, 470))
	_check(battle.obstacles.has(block) and battle.entities.has(slime) and battle.entities.has(player), "REGISTRY: the player, the monster and the obstacle in the room are listed")
	var went: bool = await _walk_into_door(main, DungeonLayout.Dir.DOWN, Vector2(640, 520))
	_pacify(main)
	_check(went and d.cell == Vector2i(0, 1), "REGISTRY: walking into the open front door starts a room change")
	# 切换在某一帧的处理阶段结束, 旧房间要到下一帧物理步末尾才真正释放。
	# 那一帧的 process_frame 之后, 调试绘制和下一帧开头的地形查询就会遍历列表
	while d.transitioning:
		await get_tree().physics_frame
	await get_tree().process_frame
	_check(not is_instance_valid(old_room), "REGISTRY: the old room is freed")
	_check(_all_alive(battle.obstacles) and _all_alive(battle.entities), "REGISTRY: nothing from the freed room is left in the obstacle / entity lists")
	_check(battle.first_obstacle(player.footprint_at(player.global_position)) == null, "REGISTRY: a terrain query right after the room change finds no stale obstacle")
	await _step(2)
	_check(battle.entities.has(player), "REGISTRY: the player stays registered after being moved into the new room")
	var monsters_listed := true
	for m in d.room.monsters:
		monsters_listed = monsters_listed and battle.entities.has(m)
	_check(monsters_listed and battle.entities.size() == d.room.monsters.size() + 1, "REGISTRY: the entity list is exactly the player + the new room's monsters (%d)" % battle.entities.size())
	_check(battle.obstacles.size() == _obstacles_in(d.room).size() and battle.obstacles.size() > 0 and battle.obstacles.all(func(o: Obstacle) -> bool: return o.get_parent() == d.room.world),
		"REGISTRY: the obstacle list is exactly the new room's obstacles (%d)" % battle.obstacles.size())
	await _drop(main)

# ---------------------------------------------------------------- 纵轴判定的收尾(任务 75): 配置和校验
## 怪物表: 不写 attack_range 的怪按自己最长的近身那一招算(打人的头一段在地上的范围的远端 + 人物表的受击圆; 矩形 / 圆 / 椭圆都认), 写了的用写的;
## 飞行物 / 持续区域不算, 一招近身的都没有是 165; 技能不写 range 的默认值 [0, attack_range] 跟着算出来的走, 不打人的照旧不限距离; 写坏了的各报一条。
## 职业表: 每一档的 hurt_radius(受击圆的半径)——沿链继承、最近的管用、一直没写 = 人物表的 combat.area.hurt_radius; 写坏了报一条、当没写
func _test_reach_config() -> void:
	MonsterDB.ensure_loaded()
	# 只跑这几个测试的时候别的表还没读过: 先让会对着怪物表读的那几份对着真的读一遍(同 _test_ai_config)
	WorldDB.ensure_loaded()
	SkillDB.ensure_loaded()
	QuestDB.ensure_loaded()
	AchievementDB.ensure_loaded()
	CharacterDB.ensure_loaded()
	JobDB.ensure_loaded()
	var r := CharacterDB.hurt_radius()
	_check(is_equal_approx(r, 32.0) and is_equal_approx(MonsterDef.new().attack_range, 165.0) and MonsterDB.RANGE_UNSET.x < 0.0,
		"REACH CONFIG: the character table's hurt circle is 32 px and a monster definition outside any table keeps the old default attack_range 165  [%.0f]" % r)

	# 一份探针的怪物表。返回报了几条
	var feed := func(rows: Array) -> int:
		MonsterDB._reset()
		MonsterDB._parse({"monsters": rows})
		MonsterDB._loaded = true
		return MonsterDB.errors.size()
	var scene := "res://scenes/slime.tscn"
	var cut := {"box": [5, 0, 126, 71]}   # 单段的近身判定: 向前 5 + 126, 远端 131
	var short := {"box": [0, 0, 100, 80]}   # 远端 100
	var n0: int = feed.call([
		{"id": "t_plain", "name": "T Plain", "scene": scene, "hp": 30, "cost": 10, "attack": cut.duplicate(true)},
		{"id": "t_written", "name": "T Written", "scene": scene, "hp": 30, "cost": 10, "attack_range": 181, "attack": cut.duplicate(true)},
		{"id": "t_round", "name": "T Round", "scene": scene, "hp": 30, "cost": 10, "attack": {"box": [0, 0, 200, 80], "area": {"circle": [100, 0, 40]}}},
		{"id": "t_oval", "name": "T Oval", "scene": scene, "hp": 30, "cost": 10, "attack": {"box": [0, 0, 420, 300], "area": {"ellipse": [120, 0, 220, 60]}}},
		{"id": "t_back", "name": "T Back", "scene": scene, "hp": 30, "cost": 10, "attack": {"box": [-137, 0, 357, 516]}},
		{"id": "t_far", "name": "T Far", "scene": scene, "hp": 30, "cost": 10, "attack": short.duplicate(true),
			"skills": [{"name": "Far Cut", "hits": [{"from": 0.1, "to": 0.2, "box": [26, 0, 300, 260], "damage": 3}]},
				{"name": "Far Bolt", "hits": [{"kind": "shot", "from": 0.1, "speed": 600, "range": 600, "box": [0, 0, 50, 60], "damage": 3}]},
				{"name": "Call", "hits": [{"kind": "summon", "from": 0.2, "monster": "t_minion", "time": 6}]},
				{"name": "Drums", "hits": [{"kind": "buff", "from": 0.1, "buff": {"name": "T Drums", "time": 5, "stats": {"atk": 10}}}]}]},
		{"id": "t_archer", "name": "T Archer", "scene": scene, "hp": 30, "cost": 10,
			"skills": [{"name": "Bolt", "hits": [{"kind": "shot", "from": 0.1, "speed": 600, "range": 600, "box": [0, 0, 50, 60], "damage": 3}]}]},
		{"id": "t_meek", "name": "T Meek", "scene": scene, "hp": 30, "cost": 10},
		{"id": "t_minion", "name": "T Minion", "scene": "res://scenes/underling.tscn", "underling": true, "hp": 40, "attack": cut.duplicate(true)},
		{"id": "t_zero", "name": "T Zero", "scene": scene, "hp": 30, "cost": 10, "attack_range": 0, "attack": short.duplicate(true)},
	])
	var plain := MonsterDB.monster("t_plain")
	var zero := MonsterDB.monster("t_zero")
	var written := MonsterDB.monster("t_written")
	var round := MonsterDB.monster("t_round")
	var oval := MonsterDB.monster("t_oval")
	var back := MonsterDB.monster("t_back")
	var far := MonsterDB.monster("t_far")
	var archer := MonsterDB.monster("t_archer")
	var meek := MonsterDB.monster("t_meek")
	var minion := MonsterDB.monster("t_minion")
	var ok := n0 == 0 and plain != null and written != null and round != null and oval != null and back != null and far != null and archer != null and meek != null and minion != null and zero != null
	if not ok:
		_check(false, "REACH CONFIG: the probe monsters parse (setup)  [%d errors: %s]" % [n0, str(MonsterDB.errors)])
		MonsterDB._reset()
		MonsterDB.ensure_loaded()
		return
	_check(is_equal_approx(plain.attack_range, 163.0) and written.attack_range == 181.0 and is_equal_approx(minion.attack_range, 163.0) and zero.attack_range == 0.0,
		"REACH CONFIG: a monster that does not write attack_range gets the reach of its longest move - 131 ahead + the hurt circle 32 = 163 (an underling likewise); a written one is kept as written (181, or 0 - never the basic attack by distance)  [%.0f %.0f %.0f]" % [plain.attack_range, minion.attack_range, zero.attack_range])
	_check(is_equal_approx(round.attack_range, 172.0) and is_equal_approx(oval.attack_range, 372.0) and is_equal_approx(back.attack_range, 252.0),
		"REACH CONFIG: the far end is that of the move's area on the ground, whatever its shape - a circle 100 ahead with radius 40 gives 172 (not the 232 of its box), an ellipse 120 ahead 220 wide gives 372 (not 452), a box reaching back (-137 + 357) gives 252  [%.0f %.0f %.0f]"
		% [round.attack_range, oval.attack_range, back.attack_range])
	var ranges: Array = []
	for s in far.skills:
		ranges.append(s.range)
	var far_ok: bool = (is_equal_approx(far.attack_range, 358.0) and ranges.size() == 4 and ranges[0] == Vector2(0.0, 358.0) and ranges[1] == Vector2(0.0, 358.0)
		and ranges[2] == Vector2(0.0, INF) and ranges[3] == Vector2(0.0, INF))
	_check(far_ok, "REACH CONFIG: the longest move may be a skill - the basic reaches 132, the skill 326 + 32, so attack_range is 358; skills without a range take [0, attack_range] once it is settled (the cut and the bolt), the ones that hit nobody stay unlimited (the summon, the buff)  [%.0f %s]" % [far.attack_range, ranges])
	_check(archer.attack_range == 165.0 and meek.attack_range == 165.0 and archer.skills[0].range == Vector2(0.0, 165.0),
		"REACH CONFIG: nothing melee to go by - a monster with only a shot, or no move at all - keeps 165, and its shot's default range is [0, 165]  [%.0f %.0f %s]" % [archer.attack_range, meek.attack_range, archer.skills[0].range])
	var spawned := MonsterDB.spawn("t_far")
	var spawned_ok: bool = spawned != null and is_equal_approx(spawned.attack_range, 358.0)
	if spawned != null:
		spawned.free()
	_check(spawned_ok, "REACH CONFIG: a spawned monster carries the derived distance (Monster.apply_def)")

	# 写坏了的: 每处只报一条, 当没写——按最长的一招算 / 用默认的 range
	var n1: int = feed.call([
		{"id": "t_minus", "name": "T Minus", "scene": scene, "hp": 30, "cost": 10, "attack_range": -5, "attack": cut.duplicate(true)},
		{"id": "t_text", "name": "T Text", "scene": scene, "hp": 30, "cost": 10, "attack_range": "far", "attack": cut.duplicate(true)},
		{"id": "t_bare", "name": "T Bare", "scene": scene, "hp": 30, "cost": 10, "attack_range": -1},
		{"id": "t_bad_range", "name": "T Bad Range", "scene": scene, "hp": 30, "cost": 10, "attack": short.duplicate(true),
			"skills": [{"name": "Cut", "range": [300, 100], "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 100, 80], "damage": 3}]}]},
	])
	var minus := MonsterDB.monster("t_minus")
	var text := MonsterDB.monster("t_text")
	var bare := MonsterDB.monster("t_bare")
	var bad_range := MonsterDB.monster("t_bad_range")
	var notes := "%s" % str(MonsterDB.errors)
	_check(n1 == 4 and _reports(MonsterDB.errors, "attack_range 要是一个 >= 0 的数") and MonsterDB.errors.size() > 0
		and str(MonsterDB.errors).count("attack_range") == 3 and str(MonsterDB.errors).count("的 range 要是 [最近, 最远]") == 1
		and minus != null and text != null and bare != null and bad_range != null
		and is_equal_approx(minus.attack_range, 163.0) and is_equal_approx(text.attack_range, 163.0) and bare.attack_range == 165.0
		and is_equal_approx(bad_range.attack_range, 132.0) and bad_range.skills.size() == 1 and bad_range.skills[0].range == Vector2(0.0, 132.0),
		"REACH CONFIG: a broken attack_range reports one line and counts as not written - derived like above (163), or 165 with no melee move; a skill's broken range reports one line and gets the default [0, the derived distance]  [%d errors: %s]" % [n1, notes])

	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	var real: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	var kept := true
	var written_rows := 0
	for row: Dictionary in real["monsters"]:
		var d := MonsterDB.monster(str(row["id"]))
		if row.has("attack_range"):
			written_rows += 1
			kept = kept and d != null and d.attack_range == float(row["attack_range"])
	_check(MonsterDB.errors.is_empty() and real["monsters"].size() == 49 and written_rows == real["monsters"].size() and kept,
		"REACH CONFIG: the real monster table is back - all 49 rows write attack_range by hand and every one is kept exactly as written (none is derived yet)  %s" % str(MonsterDB.errors))

	# --- 职业表: 每一档的受击圆。沿链继承, 最近的管用, 一直没写 = 人物表的
	_use_classes({"classes": [{"id": "base", "name": "Base"}, {"id": "mid", "name": "Mid", "from": "base", "hurt_radius": 64}, {"id": "top", "name": "Top", "from": "mid"},
		{"id": "side", "name": "Side", "from": "base"}]})
	_check(JobDB.errors.is_empty() and JobDB.def("mid").hurt_radius == 64.0 and JobDB.def("top").hurt_radius == -1.0 and JobDB.hurt_radius("base") == r and JobDB.hurt_radius("mid") == 64.0
		and JobDB.hurt_radius("top") == 64.0 and JobDB.hurt_radius("side") == r and JobDB.hurt_radius("nope") == r,
		"JOBS CONFIG: a class's hurt_radius is read and handed down the line - Base writes nothing and gets the character table's %.0f, Mid writes 64, Top (below Mid) inherits 64, Side (off Base) does not  [%.0f %.0f %.0f]"
		% [r, JobDB.hurt_radius("base"), JobDB.hurt_radius("top"), JobDB.hurt_radius("side")])
	_use_classes({"classes": [{"id": "base", "name": "Base", "hurt_radius": 40}, {"id": "mid", "name": "Mid", "from": "base"}, {"id": "top", "name": "Top", "from": "mid", "hurt_radius": 24.5}]})
	_check(JobDB.errors.is_empty() and JobDB.hurt_radius("base") == 40.0 and JobDB.hurt_radius("mid") == 40.0 and JobDB.hurt_radius("top") == 24.5,
		"JOBS CONFIG: the nearest class on the line that writes it wins - 40 from Base, 40 for Mid (nothing written), 24.5 once Top writes its own  [%.0f %.0f %.1f]"
		% [JobDB.hurt_radius("base"), JobDB.hurt_radius("mid"), JobDB.hurt_radius("top")])
	_use_classes({"classes": [{"id": "b1", "name": "B1", "hurt_radius": 0}, {"id": "b2", "name": "B2", "hurt_radius": -3}, {"id": "b3", "name": "B3", "hurt_radius": "64"},
		{"id": "b4", "name": "B4", "hurt_radius": true}, {"id": "b5", "name": "B5", "hurt_radius": [64]}]})
	var unset := true
	var falls := true
	for id in ["b1", "b2", "b3", "b4", "b5"]:
		unset = unset and JobDB.def(id) != null and JobDB.def(id).hurt_radius == -1.0 and JobDB.hurt_radius(id) == r
		falls = falls and _reports(JobDB.errors, "'%s' 的 hurt_radius 要是一个大于 0 的数(受击圆的半径, 像素)" % id)
	_check(JobDB.errors.size() == 5 and unset and falls, "JOBS VALIDATION: a hurt_radius of 0 / negative / text / true / a list is reported once each and counts as not written (the character table's %.0f)  [%d errors: %s]" % [r, JobDB.errors.size(), str(JobDB.errors)])
	JobDB._reset()
	JobDB.ensure_loaded()
	var nobody := JobDB.errors.is_empty() and JobDB.classes().size() == 10
	for c in JobDB.classes():
		nobody = nobody and c.hurt_radius == -1.0 and JobDB.hurt_radius(c.id) == r
	_check(nobody, "REACH CONFIG: the real class table is back - none of the ten test classes writes hurt_radius, so every class gets the character table's %.0f" % r)

# ---------------------------------------------------------------- 纵轴判定的收尾(任务 75): 规则
## 前冲不算进出招条件(近身判定放出去就不动: 单段带前冲的招、带前冲的两段招都是头一段够得着才出手; 后几段确实是在冲了一段之后放出去的、够得更远, 头一段够得着的地方起手两下都打得中)、
## 按最长的一招算出来的 attack_range 管用(站位的距离、出普攻的上限、技能不写 range 的默认值; 人物的职业圆大一点不改它)、
## 人物的受击圆按职业来(选基础职业 / 转职沿链继承 / 读档), 怪按它出手; 陷阱碰到受击圆就算(边上、角上、召唤物自己的圆、怪不踩)
func _test_reach_rules() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var world: Node2D = _room(main).world
	var arena: Arena = _room(main).arena
	var lane := 416.0
	## 人物挪回 (400, lane) 站好: 这一段里它只挨打不还手(招写了不击退), 挨了也不挪窝
	var park := func() -> void:
		player.global_position = _at(main, Vector2(400.0, lane))
		player.knockback = Vector2.ZERO
		player.velocity = Vector2.ZERO
		player._enter_state(Entity.State.IDLE)
	park.call()
	player.facing = 1
	player.max_hp = 5000
	player.hp = 5000
	await _step(2)
	var scene := "res://scenes/slime.tscn"
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "t_lunger", "name": "T Lunger", "scene": scene, "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 300,
			"attack": {"box": [0, 0, 100, 80], "lunge": 600, "damage": 4, "knockback": 0, "stun": 0.0, "hitstop": 0.0}},
		{"id": "t_twocut", "name": "T Two Cut", "scene": scene, "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 300,
			"attack": {"duration": 0.6, "lunge": 600, "hits": [{"from": 0.12, "to": 0.2, "box": [0, 0, 100, 80], "damage": 4, "knockback": 0, "stun": 0.0, "hitstop": 0.0},
				{"from": 0.34, "to": 0.44, "box": [0, 0, 130, 80], "damage": 4, "knockback": 0, "stun": 0.0, "hitstop": 0.0}]}},
		{"id": "t_auto", "name": "T Auto", "scene": scene, "hp": 300, "cost": 10, "move_speed": 240,
			"attack": {"box": [0, 0, 100, 80], "damage": 4, "knockback": 0, "stun": 0.0, "hitstop": 0.0}},
		{"id": "t_auto_far", "name": "T Auto Far", "scene": scene, "hp": 300, "cost": 10, "move_speed": 240,
			"attack": {"box": [0, 0, 100, 80], "damage": 4, "knockback": 0, "stun": 0.0, "hitstop": 0.0},
			"skills": [{"name": "Far Cut", "weight": 5, "hits": [{"from": 0.1, "to": 0.2, "box": [26, 0, 300, 260], "damage": 4, "knockback": 0, "stun": 0.0, "hitstop": 0.0}]}]},
	]})
	MonsterDB._loaded = true
	var errors_ok := MonsterDB.errors.is_empty()

	# ---- 前冲不算: 单段的招(判定段向前 100 + 受击圆 32 = 132 够得着; 窗口 0.1 s、前冲 600 = 冲 60 像素)。站在 144 远: 在 attack_range 300 里,
	#      前冲要是算进去这儿就该出手了——它接着走近, 到 132 以内才出。出手之后判定落在出手那一刻的站位上, 冲的是后面的身子(60 像素), 判定一动不动
	var lunger := MonsterDB.spawn("t_lunger") as Monster
	lunger.position = _at(main, Vector2(544.0, lane))
	world.add_child(lunger)
	var strikes: Array = []
	var let_out: Array = []   # 每一段放出去的那一刻: [判定落在哪儿, 出招的这时候站在哪儿]
	var watch := func(m: Monster) -> void:
		m.attack_active.connect(func(_e: Entity, box: Hitbox) -> void:
			strikes.append(box.carrier)
			let_out.append([box.carrier.global_position.x, m.global_position.x]))
	watch.call(lunger)
	await _step(2)
	var a1 := lunger.state != Entity.State.ATTACK and lunger.velocity.x < 0.0
	var lunged_dx := await _reach_first_dx(lunger, player, 60)
	var got := await _until(func() -> bool: return let_out.size() == 1, 20)
	var a2: bool = got and absf(let_out[0][0] - let_out[0][1]) < 0.01
	await _step(5)
	var a3: bool = (got and lunger.state == Entity.State.ATTACK and lunger.global_position.x < let_out[0][1] - 40.0 and is_instance_valid(strikes[0])
		and absf((strikes[0] as Node2D).global_position.x - let_out[0][0]) < 0.01 and player.hp == 5000 - 4)
	_check(errors_ok and a1 and lunged_dx <= 132.5 and lunged_dx > 120.0 and a2 and a3,
		"LUNGE: a single lunge move is not started any further out - 144 px off, inside attack_range, the monster keeps closing and swings at 132 or less (%.1f); the strike is let out where it stood at that moment and stays there while the body lunges on 40+ px (60 = 600 x 0.1 s); the strike, not the body, is what hits  [%s %s %s]"
		% [lunged_dx, a1, a2, a3])
	await _until(func() -> bool: return lunger.state != Entity.State.ATTACK, 90)
	lunger.queue_free()
	await _step(1)

	# ---- 带前冲的两段招: 头一段够得着 132, 第二段是在冲了 600 x 0.08 = 48 之后放出去的、够得着 130 + 48 + 32 = 210。
	#      站在 144 / 200 远(头一段够不着、第二段够得着): 照样不出手——头一下会空挥; 走近到 132 以内才出, 这时候起手两下都打得中(第二段落在头一段前面 40 ~ 50 处)
	park.call()
	player.hp = 5000
	var two := MonsterDB.spawn("t_twocut") as Monster
	two.position = _at(main, Vector2(544.0, lane))
	world.add_child(two)
	watch.call(two)
	await _step(2)
	var b1 := two.state != Entity.State.ATTACK and not two._move_reaches(two.attack, player) and two._pick_move(144.0, player) == Monster.NO_MOVE
	two.global_position = _at(main, Vector2(600.0, lane))
	await _step(1)
	var b2 := two.state != Entity.State.ATTACK and two._pick_move(200.0, player) == Monster.NO_MOVE
	two.global_position = _at(main, Vector2(544.0, lane))
	await _step(1)
	let_out.clear()
	strikes.clear()
	var taken0: int = battle.hits_taken
	var two_dx := await _reach_first_dx(two, player, 60)
	got = await _until(func() -> bool: return let_out.size() == 2, 60)
	await _step(6)
	var lead: float = let_out[1][0] - let_out[0][0] if got else 0.0
	_check(b1 and b2 and two_dx <= 132.5 and two_dx > 120.0 and got and lead <= -36.0 and lead >= -50.0 and battle.hits_taken - taken0 == 2,
		"LUNGE: a two-hit move with a lunge is used only once its first hit reaches too - 144 and 200 px off (the second hit, let out after the lunge, would reach from 200) it does not start; it closes to 132 or less (%.1f), then both hits land - the second strike is let out %.0f px ahead of the first  [%s %s %s %d hits]"
		% [two_dx, lead, b1, b2, got, battle.hits_taken - taken0])
	await _until(func() -> bool: return two.state != Entity.State.ATTACK, 90)
	two.queue_free()
	await _step(1)

	# ---- 不写 attack_range 的怪(普攻向前 100 + 32 = 132): 站位的距离是算出来的 132 的 7 成半 = 99(老默认 165 的是 123.75);
	#      间隔没到的走到 99 就站着等; 间隔到了、站在 120(够得着, 也在上限 132 里)马上出、一步不走; 站在 140(够不着, 也出了上限)不出, 走到 132 以内才出
	park.call()
	player.hp = 5000
	var auto := MonsterDB.spawn("t_auto") as Monster
	auto.position = _at(main, Vector2(570.0, lane))
	auto._cooldown = 5.0
	world.add_child(auto)
	await _step(2)
	var held := await _until(func() -> bool: return auto.velocity == Vector2.ZERO, 120)
	var hold_dx := absf(auto.global_position.x - player.global_position.x)
	_check(is_equal_approx(auto.attack_range, 132.0) and held and hold_dx >= 95.0 and hold_dx <= 103.0 and auto.state != Entity.State.ATTACK,
		"REACH RULES: a monster without attack_range stands off by three quarters of the derived 132 - it walks up to 99 and waits there with the pause between moves still running (the old default 165 would have had it stop at 124)  [%.0f %.1f %s]" % [auto.attack_range, hold_dx, held])
	auto.global_position = _at(main, Vector2(520.0, lane))
	auto._cooldown = 0.0
	await _step(2)
	var c1 := auto.state == Entity.State.ATTACK and absf(auto.global_position.x - player.global_position.x) < 0.01 + 120.0
	await _until(func() -> bool: return auto.state != Entity.State.ATTACK, 90)
	park.call()
	auto._cooldown = 0.0
	auto.global_position = _at(main, Vector2(540.0, lane))
	auto.velocity = Vector2.ZERO
	await _step(2)
	var c2 := auto.state != Entity.State.ATTACK
	var auto_dx := await _reach_first_dx(auto, player, 60)
	_check(c1 and c2 and auto_dx <= 132.5 and auto_dx > 120.0, "REACH RULES: the derived distance is the basic attack's ceiling as well - 120 px off it swings on the spot, 140 px off (out of reach and past 132) it closes in first and swings at 132 or less (%.1f)  [%s %s]" % [auto_dx, c1, c2])
	await _until(func() -> bool: return auto.state != Entity.State.ATTACK, 90)
	auto.queue_free()

	# ---- 技能不写 range: 默认值 [0, 算出来的 attack_range]。这一只普攻够到 132、技能够到 358, 所以 attack_range 是 358: 站在 340 远(普攻够不着)当场出技能, 一步不走
	park.call()
	var far := MonsterDB.spawn("t_auto_far") as Monster
	far.position = _at(main, Vector2(740.0, lane))
	world.add_child(far)
	var used: Array = []
	battle.monster_skill.connect(func(m: Monster, s: MonsterDef.Skill) -> void: used.append([m, s.display_name]))
	await _step(3)
	var d1: bool = used.size() == 1 and used[0][0] == far and used[0][1] == "Far Cut" and far.global_position.distance_to(_at(main, Vector2(740.0, lane))) < 0.01
	_check(is_equal_approx(far.attack_range, 358.0) and far.def.skills[0].range == Vector2(0.0, 358.0) and d1,
		"REACH RULES: a skill without a range can be used up to the derived attack_range - 340 px off, past its basic attack's reach, it uses Far Cut at once where it stands  [%.0f %s %s]" % [far.attack_range, far.def.skills[0].range, d1])
	await _until(func() -> bool: return far.state != Entity.State.ATTACK, 90)
	far.queue_free()
	await _step(1)

	# --- 人物的受击圆按职业来: 在真的职业表上加四档探针——基础职业 Bulwark(圆 64)、它的下一档 Bastion(自己写 48)、基础职业 Dart(圆 16)、它的下一档 Keeper(不写, 沿用 16)
	var jd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JobDB.PATH))
	jd["classes"].append_array([{"id": "v_bulwark", "name": "V Bulwark", "hurt_radius": 64}, {"id": "v_bastion", "name": "V Bastion", "from": "v_bulwark", "level": 5, "hurt_radius": 48},
		{"id": "v_dart", "name": "V Dart", "hurt_radius": 16}, {"id": "v_keeper", "name": "V Keeper", "from": "v_dart", "level": 5}])
	_use_classes(jd)
	var class_errors := JobDB.errors.is_empty()
	var e1 := player.class_id == "swordsman" and player.hurt_radius == 32.0 and player.circle_radius() == 32.0
	player.level = 6
	var e2 := player.set_base_class("v_bulwark") and player.class_id == "v_bulwark" and player.circle_radius() == 64.0
	var e3 := player.advance_to("v_bastion") == "" and player.class_id == "v_bastion" and player.circle_radius() == 48.0
	var saved := player.to_save()
	var e4 := str(saved["class"]) == "v_bastion"
	player.apply_save(saved.duplicate(true))
	var e5 := player.class_id == "v_bastion" and player.circle_radius() == 48.0
	saved["class"] = "swordsman"
	player.apply_save(saved)
	var e6 := player.class_id == "swordsman" and player.circle_radius() == 32.0
	var e7 := player.set_base_class("v_dart") and player.circle_radius() == 16.0
	var e7b := player.advance_to("v_keeper") == "" and player.class_id == "v_keeper" and player.circle_radius() == 16.0
	player.apply_save(saved)   # 回到剑士(基础职业), 下面才好再选别的
	_check(class_errors and e1 and e2 and e3 and e4 and e5 and e6 and e7 and e7b,
		"JOB CIRCLE: the player's hurt circle follows the class - 32 as a Swordsman (nothing written), 64 as the Bulwark, 48 after advancing to the Bastion (its own), 48 again from a save of that class, 32 from a save of a Swordsman, 16 as the Dart, 16 after advancing to the Keeper (inherited)  [%s %s %s %s %s %s %s %s]"
		% [class_errors, e1, e2, e3, e5, e6, e7, e7b])

	# 怪按人物现在的圆出手: 隔着纵深 90、横向 100——普攻的纵深 +-32 够到 32 + 32 = 64, 够不着; Bulwark 的圆 64: 够到 96, 当场出手, 纵深一步不挪。
	# 换回剑士: 同一个位置先凑纵深
	var to_bulwark := player.set_base_class("v_bulwark")
	park.call()
	player.hp = 5000
	var deep := MonsterDB.spawn("t_auto") as Monster
	deep.position = _at(main, Vector2(500.0, lane + 90.0))
	world.add_child(deep)
	await _step(3)
	var f1 := deep.state == Entity.State.ATTACK and absf(deep.global_position.y - (lane + 90.0)) < 0.01 and deep._move_reaches(deep.attack, player) and deep._depth_reaches(player)
	await _until(func() -> bool: return deep.state != Entity.State.ATTACK, 90)
	deep.queue_free()
	await _step(1)
	park.call()
	var e8 := player.set_base_class("swordsman") and player.circle_radius() == 32.0
	var shy := MonsterDB.spawn("t_auto") as Monster
	shy.position = _at(main, Vector2(500.0, lane + 90.0))
	shy._cooldown = 5.0
	world.add_child(shy)
	await _step(6)
	var f2 := shy.state != Entity.State.ATTACK and shy.velocity.y < 0.0 and not shy._depth_reaches(player) and not shy._move_reaches(shy.attack, player)
	# 职业的圆大, 怪的距离不跟着变: attack_range 是按人物表的圆算的(132)。人物是 Bulwark、怪站在 150 远: 判定段碰得到(100 + 64 = 164), 可上限还是 132——照样走近到 132 以内才出
	player.set_base_class("v_bulwark")
	park.call()
	shy._cooldown = 0.0
	shy.global_position = _at(main, Vector2(550.0, lane))
	shy.velocity = Vector2.ZERO
	await _step(2)
	var f3 := shy.state != Entity.State.ATTACK and shy._move_reaches(shy.attack, player)
	var shy_dx := await _reach_first_dx(shy, player, 60)
	_check(to_bulwark and e8 and f1 and f2 and f3 and shy_dx <= 132.5 and shy_dx > 120.0,
		"JOB CIRCLE: monsters go by the circle the player has now - 90 px off the player's line a monster with a 32-deep swing strikes the Bulwark at once (its 64 px circle reaches 96), while it first closes in depth against a Swordsman; the derived distance does not grow with the class's circle - 150 px off it still closes to 132 or less first (%.1f)  [%s %s %s %s %s]"
		% [shy_dx, to_bulwark, e8, f1, f2, f3])
	await _until(func() -> bool: return shy.state != Entity.State.ATTACK, 90)
	shy.queue_free()
	await _step(1)
	JobDB._reset()
	JobDB.ensure_loaded()
	MonsterDB._reset()
	MonsterDB.ensure_loaded()

	# --- 陷阱碰到受击圆就算: 人物的圆 32, 脚底在范围的边外 30 像素——圆压着边。踩上去才弹的: 弹了、伤了一下; 挪到边外 34(圆够不着): 待机不动
	WorldDB.ensure_loaded()   # 先让世界地图对着真的陷阱表读一遍(同 _test_traps)
	TrapDB._reset()
	TrapDB._parse({"traps": [
		{"id": "t_edge", "trigger": "pressure", "interval": 0.4, "warn": 0.1, "active": 0.1, "size": [329, 165], "damage": 20, "stun": 0.0},
		{"id": "t_tick", "interval": 0.3, "warn": 0.1, "active": 0.1, "size": [329, 165], "damage": 20, "stun": 0.0}]})
	TrapDB._loaded = true
	var tables_ok: bool = TrapDB.errors.is_empty() and JobDB.errors.is_empty() and MonsterDB.errors.is_empty()
	player.set_base_class("swordsman")
	player._regen_carry = -1000.0
	park.call()
	var hurts: Array = []
	battle.trap_hit.connect(func(target: Entity, t: Trap, damage: int) -> void: hurts.append([target, t, damage]))
	player.hp = 5000
	var trap := _spawn_trap(main, "t_edge", Vector2(329.0 * 0.5 + 30.0, 0.0))
	var expected := trap.damage_on(player)
	var g1 := (not trap.area().has_point(player.global_position)) and trap._touches(player) and trap.area().grow(40.0).has_point(player.global_position) and trap.ground().same_as(HitArea.rect(-164.5, 0.0, 329.0, 165.0))
	var fired := await _until(func() -> bool: return hurts.size() > 0, 60)
	var g2: bool = fired and hurts.size() == 1 and hurts[0][0] == player and hurts[0][1] == trap and hurts[0][2] == expected and player.hp == 5000 - expected
	trap.position += Vector2(4.0, 0.0)   # 脚底在边外 34: 圆够不着
	var g3 := not trap._touches(player)
	var back_to_armed := await _until(func() -> bool: return trap.state == Trap.State.ARMED, 120)
	await _step(90)
	_check(tables_ok and g1 and g2 and g3 and back_to_armed and trap.state == Trap.State.ARMED and hurts.size() == 1,
		"TRAP CIRCLE: a trap goes off once the hurt circle touches its ground - the foot 30 px outside the edge (the 32 px circle overlaps it) sets a pressure trap off and takes the damage; 4 px further out the circle no longer reaches and the trap, back to armed, stays armed  [%s %s %s %s %s]"
		% [tables_ok, g1, g2, g3, back_to_armed])
	trap.queue_free()
	await _step(2)
	hurts.clear()
	# 前沿也一样; 角上按圆和矩形算(脚底离两个边各 20: 圆心到角 28 < 32 碰得到; 各 30: 42 > 32 碰不到)——同一个陷阱挪一挪直接问它
	var front := _spawn_trap(main, "t_edge", Vector2(0.0, 165.0 * 0.5 + 30.0))
	var h1 := (not front.area().has_point(player.global_position)) and front._touches(player)
	front.position = player.global_position - _room(main).world.global_position + Vector2(-329.0 * 0.5 - 20.0, -165.0 - 20.0)   # 范围的右下角离脚底 (20, 20)
	var h2 := (not front.area().has_point(player.global_position)) and front._touches(player)
	front.position += Vector2(-10.0, -10.0)
	var h3 := not front.area().has_point(player.global_position) and not front._touches(player)
	_check(h1 and h2 and h3, "TRAP CIRCLE: any edge will do - the foot 30 px behind the front edge touches; at a corner it is circle against rectangle: 20 px off both edges still touches (28 to the corner), 30 px off both does not (42)  [%s %s %s]" % [h1, h2, h3])
	front.queue_free()
	await _step(2)
	# 弹着的时候伤人走同一条: 到时候就弹的摆在人物脚底边外 30 处, 弹着伤了一下; 人物挪开 100(圆够不着)之后再弹就不伤
	var tick := _spawn_trap(main, "t_tick", Vector2(329.0 * 0.5 + 30.0, 0.0))
	# 伤人只认同一块场地: 再摆一个到时候就弹的, 它记着的场地换成一块谁也不在的(Arena.new(), 和谁的都比不上)——人物的圆照样压着它, 弹归弹, 一下也伤不着
	var tick2 := _spawn_trap(main, "t_tick", Vector2(329.0 * 0.5 + 30.0, 0.0))
	tick2.arena = Arena.new()
	var i0 := tick2._touches(player)
	var bursts: Array = []
	battle.trap_triggered.connect(func(t: Trap) -> void: bursts.append(t))
	var hp_before: int = player.hp
	var burst := await _until(func() -> bool: return hurts.size() > 0, 120)
	var i1: bool = burst and hurts.size() == 1 and hurts[0][0] == player and hurts[0][1] == tick and player.hp == hp_before - expected
	park.call()
	player.global_position = _at(main, Vector2(400.0 - 100.0, lane))
	await _until(func() -> bool: return tick.state == Trap.State.ARMED, 120)
	var fired0 := battle.traps.size() > 0
	await _step(70)
	var i2: bool = i0 and bursts.count(tick2) >= 2 and hurts.all(func(h) -> bool: return h[1] != tick2)
	_check(i1 and hurts.size() == 1 and player.hp == hp_before - expected and fired0 and i2,
		"TRAP CIRCLE: a periodic trap hurts by the same rule while it is out - standing 30 px off its edge the character is caught once; 100 px away the next bursts catch nobody; a trap whose arena is another one bursts all the same but hurts nobody  [%s %d %s %d]"
		% [i1, hurts.size(), i2, bursts.count(tick2)])
	tick2.arena.free()   # 手动 new 出来的场地不在场景树里, 得自己放掉
	tick.queue_free()
	tick2.queue_free()
	await _step(2)
	hurts.clear()
	park.call()
	# 召唤物按它自己的圆(怪物表那一行写了 60): 脚底在边外 50 也算踩上, 弹着伤的是它; 人物的圆够不着, 不伤
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [{"id": "t_fat_ally", "name": "T Fat Ally", "ally": true, "scene": "res://scenes/summon.tscn", "hp": 500, "hurt_radius": 60}]})
	MonsterDB._loaded = true
	var ally_ok := MonsterDB.errors.is_empty()
	var ally := MonsterDB.spawn("t_fat_ally") as Summon
	ally.master = player
	ally.team = Entity.Team.PLAYER
	ally.arena = arena
	ally.ai_enabled = false
	world.add_child(ally)
	ally.global_position = player.global_position
	await _step(1)
	var press := _spawn_trap(main, "t_edge", Vector2(329.0 * 0.5 + 50.0, 0.0))   # 以人物脚下摆: 中心在人物右边 164.5 + 50, 左沿离人物(和召唤物)的脚底 50
	# 别的场地里的不算踩: 同一个地方再摆一个压力陷阱, 它记着的场地换成一块谁也不在的(Arena.new(), 和谁的都比不上)——召唤物的圆照样压着它, 可它一直待机
	var elsewhere := _spawn_trap(main, "t_edge", Vector2(329.0 * 0.5 + 50.0, 0.0))
	elsewhere.arena = Arena.new()
	var j1 := not press._touches(player) and press._touches(ally) and ally.circle_radius() == 60.0
	var jfired := await _until(func() -> bool: return hurts.size() > 0, 60)
	var j1b: bool = hurts.size() == 1 and hurts[0][0] == ally and hurts[0][1] == press and player.hp == hp_before - expected
	await _step(40)   # 要是算踩, 这一个早弹过了(踩上 0.1 秒要弹了 + 0.1 秒弹着); 这会儿 press 自己隔了 0.4 秒又弹了一回
	var j2: bool = elsewhere._touches(ally) and not elsewhere._pressed() and elsewhere.state == Trap.State.ARMED and hurts.all(func(h) -> bool: return h[1] != elsewhere)
	_check(ally_ok and j1 and jfired and j1b and j2,
		"TRAP CIRCLE: a summon is judged by its own circle - one written with a 60 px radius, its foot 50 px outside the edge, sets the trap off and takes the hit while the player (32 px, out of reach) does not; a trap lying in another arena is not set off by it  [%s %s %s %s]" % [ally_ok, j1, jfired, j2])
	elsewhere.arena.free()   # 手动 new 出来的场地不在场景树里, 得自己放掉
	elsewhere.queue_free()
	await _drop(main)
	TrapDB._reset()
	TrapDB.ensure_loaded()
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(TrapDB.errors.is_empty() and MonsterDB.errors.is_empty() and JobDB.errors.is_empty() and TrapDB.ids() == ["spike_trap", "needle_trap", "poison_pool", "lava_pool", "oil_slick", "burning_oil", "barrel_blast"] and MonsterDB.monster("slime") != null,
		"REACH RULES: the real trap / monster / class tables load again after the probes  %s" % str(TrapDB.errors))

## 等怪物 m 出手(最多 max_frames 帧), 返回它出手那一刻离人物多远(没出手 = -1)
func _reach_first_dx(m: Monster, player: Player, max_frames: int) -> float:
	var struck := await _until(func() -> bool: return m.state == Entity.State.ATTACK, max_frames)
	return absf(m.global_position.x - player.global_position.x) if struck else -1.0
