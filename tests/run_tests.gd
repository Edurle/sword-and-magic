extends Node
## 碰撞规则 + 地城房间系统 + 多街区的城镇 + 游戏流程(城镇 -> 区域 -> 地牢)的自动化测试(无头运行, 不需要窗口):
##   godot --headless --path . --fixed-fps 60 res://tests/run_tests.tscn
## 作为普通场景启动, 这样编辑器 / 游戏环境与正常运行时完全一致。

## 单房间布局: 没有门, 碰撞规则的测试只关心规则本身
const SINGLE := [Vector2i.ZERO]
## 十字形布局: 中间的起点房四个方向都有门, 上面是 Boss 房
const CROSS := [Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]
const START := Vector2i.ZERO
const BOSS := Vector2i(0, -1)

var _checks := 0
var _failures := 0
var _test_def: GameData.DungeonDef = null

func _ready() -> void:
	_run.call_deferred()

func _check(cond: bool, what: String) -> void:
	_checks += 1
	if cond:
		print("  PASS  ", what)
	else:
		_failures += 1
		print("  FAIL  ", what)

## 推进 frames 个物理帧
func _step(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
	await get_tree().process_frame

func _release_all() -> void:
	for action in ["move_left", "move_right", "move_up", "move_down", "jump", "attack"]:
		Input.action_release(action)

# ---------------------------------------------------------------- 场景辅助
## 测试用的地牢定义: 1 级(怪物不加强), 房间数 / 网格由传进去的布局决定
func _test_dungeon_def() -> GameData.DungeonDef:
	if _test_def == null:
		_test_def = GameData.DungeonDef.new("test", "Test Dungeon", 1, 1)
	return _test_def

## 生成主场景。黑屏过渡设为 0: 要在加进场景树之前设, Game._ready 开局就会从黑屏渐显
func _spawn() -> Node2D:
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	(main.get_node("Game") as Game).fade_time = 0.0
	get_tree().root.add_child(main)
	await get_tree().process_frame
	return main

## 生成主场景, 并直接进入一个单房间布局的地牢(起点房在原点, 所以世界坐标 = 屏幕坐标)
func _spawn_main() -> Node2D:
	var main := await _spawn()
	await _game(main).enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	await _step(2)
	return main

func _drop(main: Node2D) -> void:
	_release_all()
	main.queue_free()
	await get_tree().process_frame

func _game(main: Node2D) -> Game:
	return main.get_node("Game")

## 当前所在的地牢(不在地城里时为 null)
func _dungeon(main: Node2D) -> Dungeon:
	return _game(main).place as Dungeon

func _room(main: Node2D) -> Room:
	return _dungeon(main).room

func _player(main: Node2D) -> Player:
	return _game(main).player

## 当前房间 / 场地内坐标 -> 世界坐标(房间按格子摆在世界里, 不能直接用屏幕坐标)
func _at(main: Node2D, local: Vector2) -> Vector2:
	var place := _game(main).place
	if place is PlaceMap:
		return (place as PlaceMap).current.to_global(local)
	return (place as Node2D).to_global(local)

## 在当前房间里放一只怪物(AI 关闭)
func _spawn_monster(main: Node2D, scene_path: String, local: Vector2) -> Monster:
	var m: Monster = load(scene_path).instantiate()
	m.position = _at(main, local)
	m.ai_enabled = false
	_room(main).world.add_child(m)
	return m

func _count_monsters(world: Node) -> int:
	var n := 0
	for node in world.get_children():
		if node is Monster:
			n += 1
	return n

func _monster_at(world: Node, pos: Vector2) -> Monster:
	for node in world.get_children():
		if node is Monster and node.global_position.distance_to(pos) < 0.5:
			return node
	return null

## 关掉当前房间里所有怪物的 AI
func _pacify(main: Node2D) -> void:
	for m in _room(main).monsters:
		m.ai_enabled = false

var _lethal: AttackDef = null

## 杀死当前房间里的全部怪物
func _kill_all(main: Node2D) -> void:
	if _lethal == null:
		_lethal = AttackDef.make({"damage": 9999, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var player := _player(main)
	for m in _room(main).monsters:
		if is_instance_valid(m) and not m.is_dead():
			m.take_hit(player, Hitbox.new(player, _lethal))

const DIR_ACTION := {
	DungeonLayout.Dir.LEFT: "move_left",
	DungeonLayout.Dir.RIGHT: "move_right",
	DungeonLayout.Dir.UP: "move_up",
	DungeonLayout.Dir.DOWN: "move_down",
}

## 把玩家摆到当前房间的 local 处, 朝 dir 方向一直走, 直到开始切换(地城里切换房间, 城镇里换街区, 区域里从前门走出去回城;
## 或走满 max_frames 帧)。返回是否触发了切换。
func _walk_into_door(main: Node2D, dir: int, local: Vector2, max_frames := 60) -> bool:
	var game := _game(main)
	var player := game.player
	player.global_position = _at(main, local)
	player.velocity = Vector2.ZERO
	var action: String = DIR_ACTION[dir]
	Input.action_press(action)
	var started := false
	for i in max_frames:
		await _step(1)
		var m := game.place as PlaceMap
		var d := game.place as Dungeon
		if game.transitioning or (d != null and d.transitioning) or (m != null and m.transitioning):
			started = true
			break
	Input.action_release(action)
	return started

## 把玩家摆到 portal 前面, 朝门里一直走, 直到开始切换地点(或走满 max_frames 帧)。返回是否触发了切换。
func _walk_into_portal(main: Node2D, portal: Portal, max_frames := 60) -> bool:
	var game := _game(main)
	var player := game.player
	player.global_position = Vector2(portal.global_position.x, portal.base_y() + 72.0)
	player.velocity = Vector2.ZERO
	Input.action_press("move_up")
	var started := false
	for i in max_frames:
		await _step(1)
		if game.transitioning:
			started = true
			break
	Input.action_release("move_up")
	return started

## 等黑屏过渡结束(最多等 max_frames 帧), 再多走 2 帧
func _settle(main: Node2D, max_frames := 300) -> void:
	var game := _game(main)
	for i in max_frames:
		if not game.transitioning:
			break
		await _step(1)
	await _step(2)

## 按一下某个按键动作(通过输入事件, 走 _unhandled_input), 再走 2 帧
func _press(action: String) -> void:
	var down := InputEventAction.new()
	down.action = action
	down.pressed = true
	Input.parse_input_event(down)
	await _step(1)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)
	await _step(1)

## 房间内容是否摆放合法: 怪物不压障碍, 而且离每个门的进出落点都有距离
func _content_is_valid(r: Room) -> bool:
	var blocks: Array[Rect2] = []
	for node in r.world.get_children():
		if node is Obstacle:
			blocks.append(node.footprint())
	var entries: Array[Vector2] = []
	for dir: int in DungeonLayout.DIRS:
		if r.arena.has_door(dir):
			entries.append(r.arena.door_arrival(dir))
	for m in r.monsters:
		var area := Rect2(m.global_position - m.footprint * 0.5, m.footprint).grow(8.0)
		for b in blocks:
			if area.intersects(b):
				return false
		for e in entries:
			if m.global_position.distance_to(e) < 150.0:
				return false
	return true

func _run() -> void:
	print("=== dungeon layout generation ===")
	await _test_layout()
	print("=== lanes config ===")
	await _test_lanes()
	print("=== sprite bbox ===")
	await _test_bounds()
	print("=== movement: characters pass through, terrain blocks ===")
	await _test_terrain()
	print("=== hit rule ===")
	await _test_hit_rule()
	print("=== jump vs low / tall attacks ===")
	await _test_jump()
	print("=== death & respawn ===")
	await _test_death_respawn()
	print("=== dungeon: doors, room change, locked doors, clear ===")
	await _test_dungeon()
	print("=== battle registry: a freed room leaves no stale entries ===")
	await _test_registry()
	print("=== game flow: town -> area -> dungeon -> back to town ===")
	await _test_flow()
	print("=== town with several districts ===")
	await _test_town()
	print("=== dungeon level: monsters get stronger with the dungeon's level ===")
	await _test_monster_level()
	print("=== leaving a dungeon while dead ===")
	await _test_dead_return()
	print("=== %d checks, %d failures ===" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)

# ---------------------------------------------------------------- 布局生成(纯数据)
func _test_layout() -> void:
	var connected := true
	var count_ok := true
	var cells_ok := true
	var boss_ok := true
	var start_ok := true
	var ends_ok := true
	var dir_seen := {}
	var total := 0
	for seed_value in range(1, 301):
		for spec in [[9, Vector2i(5, 5)], [14, Vector2i(6, 4)], [25, Vector2i(7, 7)]]:
			var L := DungeonLayout.generate(spec[0], spec[1], seed_value)
			total += 1
			if not L.is_fully_connected():
				connected = false
			if L.cells.size() != spec[0]:
				count_ok = false
			var seen := {}
			for c in L.cells:
				if seen.has(c) or not L.in_grid(c):
					cells_ok = false
				seen[c] = true
			if not L.farthest_from(L.start_cell).has(L.boss_cell):
				boss_ok = false
			if L.start_cell == L.boss_cell:
				start_ok = false
			# 只要布局里有尽头(只有一扇门的房间), 起点房就应该是尽头
			var has_end := false
			for c in L.cells:
				if L.neighbor_count(c) <= 1:
					has_end = true
			if has_end and L.neighbor_count(L.start_cell) != 1:
				ends_ok = false
			for n in L.neighbors(L.start_cell):
				dir_seen[n - L.start_cell] = true
	_check(connected, "LAYOUT: %d random layouts (9 / 14 / 25 rooms) are all connected - every room reachable from the start" % total)
	_check(count_ok, "LAYOUT: the requested room count is produced when the grid has room for it")
	_check(cells_ok, "LAYOUT: no duplicate cells, every cell inside the grid")
	_check(boss_ok and start_ok, "LAYOUT: the boss room is always the farthest room from the start (and never the start itself)")
	_check(ends_ok, "LAYOUT: the start room is a dead end whenever the layout has one")
	_check(dir_seen.size() == 4, "LAYOUT: random layouts leave the start room in all four directions (%d seen)" % dir_seen.size())
	# 确定性
	var a := DungeonLayout.generate(9, Vector2i(5, 5), 42)
	var b := DungeonLayout.generate(9, Vector2i(5, 5), 42)
	_check(a.to_ascii() == b.to_ascii() and a.start_cell == b.start_cell and a.boss_cell == b.boss_cell, "LAYOUT: the same seed reproduces the same layout")
	_check(DungeonLayout.generate(9, Vector2i(5, 5), 42).to_ascii() != DungeonLayout.generate(9, Vector2i(5, 5), 43).to_ascii(), "LAYOUT: different seeds give different layouts")
	# 网格放不满
	var small := DungeonLayout.generate(9, Vector2i(2, 2), 5)
	_check(small.cells.size() == 4 and small.is_fully_connected(), "LAYOUT: a grid too small for the room count stops when full (%d rooms) and stays connected" % small.cells.size())
	# 单房间
	var one := DungeonLayout.generate(1, Vector2i(5, 5), 3)
	_check(one.cells.size() == 1 and one.start_cell == one.boss_cell and one.neighbors(one.start_cell).is_empty(), "LAYOUT: a single-room dungeon has no doors")
	# 手工布局
	var hand := DungeonLayout.from_cells([Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)], Vector2i(0, 0), Vector2i(1, 1))
	_check(hand.is_fully_connected() and hand.neighbors(Vector2i(1, 0)).size() == 2 and hand.has_door(Vector2i(0, 0), DungeonLayout.Dir.RIGHT) and not hand.has_door(Vector2i(0, 0), DungeonLayout.Dir.LEFT), "LAYOUT: from_cells builds a hand-made layout with doors by adjacency")
	_check(not DungeonLayout.from_cells([Vector2i(0, 0), Vector2i(2, 0)], Vector2i(0, 0), Vector2i(2, 0)).is_fully_connected(), "LAYOUT: a disconnected hand-made layout is reported as not connected")
	var dist: Dictionary = hand.distances_from(Vector2i(0, 0))
	_check(dist[Vector2i(1, 0)] == 1 and dist[Vector2i(1, 1)] == 2 and dist.size() == 3, "LAYOUT: distances follow the doors")
	print("seed 42:\n", DungeonLayout.generate(9, Vector2i(5, 5), 42).to_ascii())

# ---------------------------------------------------------------- 分格配置
func _test_lanes() -> void:
	var main := await _spawn_main()
	var arena: Arena = _room(main).arena
	var player := _player(main)
	var slime := _spawn_monster(main, "res://scenes/slime.tscn", Vector2(520, 416))
	# 按固定格数
	arena.lane_mode = Arena.LaneMode.FIXED_COUNT
	arena.lane_count = 8
	_check(arena.get_lane_count() == 8 and is_equal_approx(arena.get_lane_height(), 32.0), "FIXED_COUNT 8: 8 lanes x 32px  [%s]" % arena.describe_lanes())
	arena.lane_count = 4
	_check(arena.get_lane_count() == 4 and is_equal_approx(arena.get_lane_height(), 64.0), "FIXED_COUNT 4: 4 lanes x 64px  [%s]" % arena.describe_lanes())
	_check(arena.lane_of(336.0) == 0 and arena.lane_of(399.9) == 0 and arena.lane_of(400.0) == 1 and arena.lane_of(591.9) == 3, "FIXED_COUNT 4: lane boundaries follow")
	player.global_position = _at(main, Vector2(240, 396.0))
	slime.global_position = _at(main, Vector2(520, 404.0))
	_check(not arena.same_lane(player, slime), "same_lane uses the configured lanes (different)")
	slime.global_position = _at(main, Vector2(520, 398.0))
	_check(arena.same_lane(player, slime), "same_lane uses the configured lanes (same)")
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
	player.anim.frame = 0
	await _step(2)
	var b := player.bounds
	var foot := player.global_position
	_check(absf(b.end.y - foot.y) <= 1.0, "bbox bottom sits on the ground point (bottom=%.1f foot=%.1f)" % [b.end.y, foot.y])
	_check(b.size.y > 60.0 and b.size.y < 110.0, "bbox height follows the sprite (%.1f px)" % b.size.y)
	var left_gap := foot.x - b.position.x
	var right_gap := b.end.x - foot.x
	_check(absf(left_gap - right_gap) > 2.0, "idle frame is asymmetric (sword on the front side)")
	player.facing = -1
	await _step(2)
	var b2 := player.bounds
	_check(absf((foot.x - b2.position.x) - right_gap) <= 1.0 and absf((b2.end.x - foot.x) - left_gap) <= 1.0,
		"flip_h mirrors the bbox around the feet (before %.1f/%.1f, after %.1f/%.1f)" % [left_gap, right_gap, b2.end.x - foot.x, foot.x - b2.position.x])
	_check(absf(b2.size.x - b.size.x) <= 1.0, "mirrored bbox keeps the same size")
	# 攻击帧: 剑伸出去, 包围盒应该变宽
	player.facing = 1
	player.start_attack(player.ground_slash)
	await _step(11)   # 进入剑伸出去的那一帧
	var b3 := player.bounds
	_check(b3.end.x - foot.x > right_gap + 15.0, "attack frame extends the bbox forward (%.1f -> %.1f)" % [right_gap, b3.end.x - foot.x])
	await _drop(main)

# ---------------------------------------------------------------- 地形卡位
func _test_terrain() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var world: Node2D = _room(main).world
	var arena: Arena = _room(main).arena
	var battle: BattleSpace = main.get_node("Battle")
	# 人物与怪物之间不卡位: 同格直接穿过
	var slime := _spawn_monster(main, "res://scenes/slime.tscn", Vector2(560, 416))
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
	obstacle.size = Vector2(80, 64)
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
	for i in 8:
		await _step(1)
		if player.footprint_at(player.global_position).intersects(obstacle.footprint()):
			clean = false
	# 纵深那一轴已经贴在障碍后边缘停住, 横向那一轴还在继续走
	_check(clean and absf(player.global_position.y - 377.5) <= 1.0 and player.global_position.x > 660.0 and player.global_position.x < 692.5,
		"TERRAIN: slides along the obstacle's back edge (x=%.1f y=%.1f)" % [player.global_position.x, player.global_position.y])
	for i in 32:
		await _step(1)
		if player.footprint_at(player.global_position).intersects(obstacle.footprint()):
			clean = false
	Input.action_release("move_right")
	Input.action_release("move_down")
	_check(clean, "TERRAIN: footprint never enters the obstacle while sliding")
	_check(player.global_position.x > 692.0 and player.global_position.y > 384.0, "TERRAIN: rounds the corner and keeps going (x=%.1f y=%.1f)" % [player.global_position.x, player.global_position.y])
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

# ---------------------------------------------------------------- 命中规则
func _test_hit_rule() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var slime := _spawn_monster(main, "res://scenes/slime.tscn", Vector2(470, 416))
	var ogre := _spawn_monster(main, "res://scenes/ogre.tscn", Vector2(1200, 416))
	var battle: BattleSpace = main.get_node("Battle")
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	await _step(2)
	var hp0: int = slime.hp
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(30)
	_check(slime.hp == hp0 - player.ground_slash.damage, "SAME LANE: slash hits the slime (hp %d -> %d)" % [hp0, slime.hp])
	_check(battle.hits_dealt == 1, "hit counted once")
	await _step(30)
	slime.hp = hp0
	# 食人魔放到相邻格: 身体很高, 屏幕上仍然会被剑扫到
	var ogre_hp: int = ogre.hp
	var misses0: int = battle.lane_miss_count
	slime.global_position = _at(main, Vector2(1200, 416))   # 史莱姆挪开
	ogre.global_position = _at(main, Vector2(470, 448))
	ogre.facing = -1
	await _step(2)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(30)
	_check(ogre.hp == ogre_hp and slime.hp == hp0, "OTHER LANE: slash passes through the sprite without hitting (ogre %d->%d, slime %d->%d)" % [ogre_hp, ogre.hp, hp0, slime.hp])
	_check(battle.lane_miss_count == misses0 + 1, "lane-miss was recorded for debugging (%d -> %d)" % [misses0, battle.lane_miss_count])
	await _drop(main)

# ---------------------------------------------------------------- 跳跃
func _test_jump() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var slime := _spawn_monster(main, "res://scenes/slime.tscn", Vector2(455, 416))
	var ogre := _spawn_monster(main, "res://scenes/ogre.tscn", Vector2(1200, 416))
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
	_check(arena.lane_of(player.global_position.y) == 2, "jumping does not change the lane")
	slime.start_attack(slime.attack)
	await _step(30)
	_check(player.hp == hp0, "LOW ATTACK misses an airborne player (hp=%d)" % player.hp)
	await _step(60)
	_check(not player.is_airborne(), "player landed")
	slime.global_position = _at(main, Vector2(455, player.global_position.y))
	slime.facing = -1
	slime.start_attack(slime.attack)
	await _step(30)
	_check(player.hp == hp0 - slime.attack.damage, "LOW ATTACK hits a grounded player (hp=%d)" % player.hp)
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
	_check(player.hp == hp0 - ogre.attack.damage, "TALL ATTACK still hits an airborne player (hp=%d)" % player.hp)
	# 空中攻击: 低空时向下砍能打到地面的矮怪
	await _drop(main)
	main = await _spawn_main()
	player = _player(main)
	slime = _spawn_monster(main, "res://scenes/slime.tscn", Vector2(450, 416))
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
	_check(slime.hp == hp0 - player.air_slash.damage, "AIR ATTACK hits a short slime while low in the air (hp %d -> %d)" % [hp0, slime.hp])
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
	var slime := _spawn_monster(main, "res://scenes/slime.tscn", Vector2(470, 416))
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
	var biter := _spawn_monster(main, "res://scenes/slime.tscn", Vector2(455, 416))
	biter.facing = -1
	player.hp = 1
	await _step(2)
	biter.start_attack(biter.attack)
	await _step(30)
	_check(player.is_dead() and player_deaths[0] == 1, "DEATH: the player dies and 'died' fires once (hp=%d)" % player.hp)
	await _step(110)
	_check(not player.is_dead() and player.hp == player.max_hp, "RESPAWN: the player revives with full HP 1.6s later (hp=%d)" % player.hp)
	_check(player.global_position.distance_to(_at(main, Vector2(640, 464))) < 0.01,
		"RESPAWN: the player revives where it entered the room, i.e. the room centre (%.1f, %.1f)" % [player.global_position.x, player.global_position.y])
	await _drop(main)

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
	player.global_position = _at(main, Vector2(120, 410))
	Input.action_press("move_left")
	await _step(16)
	Input.action_release("move_left")
	var x_edge := player.global_position.x
	Input.action_press("move_down")
	await _step(30)
	Input.action_release("move_down")
	_check(d.cell == START and not d.transitioning and player.global_position.y > 500.0 and absf(player.global_position.x - x_edge) < 12.0,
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
	_check(local.distance_to(Vector2(1216.0 - 72.0, 484.0)) <= 1.0, "TRAVEL: the player arrives at the opposite door, keeping its offset inside the doorway (%.1f, %.1f)" % [local.x, local.y])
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
		if m.display_name == "Ogre Boss":
			boss = m
	_check(boss != null and boss.max_hp == 320 and boss.attack.damage > 18, "BOSS: the boss room contains a stronger ogre boss")
	local = d.room.to_local(player.global_position)
	_check(local.distance_to(Vector2(640.0, 592.0 - 72.0)) <= 1.0, "BOSS: the player arrives at the front door of the room above (%.1f, %.1f)" % [local.x, local.y])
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
	_check(local.distance_to(Vector2(640.0, 336.0 + 72.0)) <= 1.0, "TRAVEL: the player arrives at the back door of the room below (%.1f, %.1f)" % [local.x, local.y])
	_check(_content_is_valid(d.room), "ROOM: monsters keep clear of obstacles and of the door landing spots")

	# 怪物不能穿门: 把怪往开着的门里撞
	d.jump_to(START)
	await _step(2)
	var slime := _spawn_monster(main, "res://scenes/slime.tscn", Vector2(90, 464))
	slime.knockback = Vector2(-900, 0)
	await _step(30)
	_check(not d.transitioning and d.cell == START and slime.bounds.position.x >= d.room.arena.ground_rect().position.x - 0.01, "DOOR: monsters cannot pass through an open door (x=%.1f)" % slime.global_position.x)
	await _drop(main)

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

## 城镇 / 区域里通往 target_id(区域 / 地牢的 id)的那扇门所在的场地, 没有返回 null
func _district_of_gate(m: PlaceMap, target_id: String) -> Place:
	var d := m.def.place_of_portal(target_id)
	return m.place_at(d.cell) if d != null else null

## world 下面所有挡路的东西(Prop 里只有 blocking 的才算)
func _obstacles_under(world: Node) -> Array:
	var result: Array = []
	for node in world.get_children():
		var prop := node as Prop
		if node is Obstacle and (prop == null or prop.blocking):
			result.append(node)
	return result

# ---------------------------------------------------------------- 游戏流程: 城镇 -> 区域 -> 地牢
## 开局在城镇; 城镇后墙脚下的门通向区域; 区域后墙脚下的门通向地牢, 从前门走出去回城;
## 地牢里 B 回城, 通关后 R 再来一次。
## 这一段用真实的黑屏过渡(不把 fade_time 设成 0), 顺便检查过渡期间输入是锁着的。
func _test_flow() -> void:
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	var game := main.get_node("Game") as Game
	get_tree().root.add_child(main)
	await get_tree().process_frame
	var battle: BattleSpace = main.get_node("Battle")
	var player := game.player
	var areas := GameData.areas()

	# --- 开局: 城镇的开局街区(街区之间怎么走见 _test_town)
	var town := game.place as PlaceMap
	var square := town.current
	_check(town != null and town.def.is_town and game.area == null, "TOWN: the game starts in town")
	_check(game.transitioning and player.input_locked, "TOWN: the first screen fades in from black, input locked meanwhile")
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
	# 门: 每个区域一扇, 在某个街区的后墙脚下, 触发区贴着后墙
	var gates_ok := true
	for a in areas:
		var district := _district_of_gate(town, a.id)
		gates_ok = gates_ok and district != null and district.portals.size() == 1
		if district != null and district.portals.size() == 1:
			var portal := district.portals[0]
			var zone := portal.trigger_rect()
			var top := district.arena.ground_rect().position.y
			gates_ok = gates_ok and portal.target == Portal.Target.AREA and portal.target_id == a.id and portal.title == a.display_name
			gates_ok = gates_ok and zone.position.y >= top and zone.end.y <= top + 40.0
	_check(gates_ok, "TOWN: one gate per area along the back wall of a district, each leading to that area")
	# 跳到第一个区域的那扇门所在的街区: 站在门前不动不会触发; 城镇里 R / B 没有用
	var first := areas[0]
	var gate_district := _district_of_gate(town, first.id)
	town.jump_to(gate_district.cell)
	await _step(2)
	_check(town.cell == gate_district.cell and game.camera.global_position.distance_to(gate_district.center) < 0.01,
		"TOWN: jump_to moves the player to another district and the camera follows")
	player.global_position = gate_district.portals[0].arrival()
	await _step(10)
	_check(game.place == town and not game.transitioning and town.cell == gate_district.cell, "TOWN: standing in front of a gate does not trigger it")
	await _press("reset")
	await _press("back_to_town")
	await _step(3)
	_check(game.place == town and not game.transitioning, "TOWN: R / B do nothing outside a dungeon")

	# --- 走进这扇门 -> 第一个区域
	var went: bool = await _walk_into_portal(main, gate_district.portals[0])
	_check(went and game.transitioning and player.input_locked and game.place == town, "TRAVEL: walking into a gate starts the transition, input locked while the screen fades out")
	await _settle(main)
	var woods := game.place as PlaceMap
	var field := woods.current
	_check(woods != null and woods.def.id == first.id and not woods.def.is_town, "AREA: the gate leads to its area")
	_check(game.area != null and game.area.id == first.id, "AREA: the game remembers which area was entered")
	_check(not is_instance_valid(town), "AREA: the town is freed")
	_check(player.get_parent() == field.world and player.arena == field.arena and player.global_position.distance_to(field.front_arrival()) <= 0.01 and not player.input_locked,
		"AREA: the player arrives at the area's front door, input unlocked")
	_check(game.camera.global_position.distance_to(field.center) < 0.01, "AREA: the camera is centred on the area")
	_check(field.arena.ground_rect() == Rect2(0.0, Place.FRONT_Y - 256.0, Place.SIZE.x, 256.0), "AREA: the field is one screen wide, its ground fills the whole width")
	_check(battle.entities.size() == 1 and _all_alive(battle.obstacles) and battle.obstacles.size() == _map_obstacles(woods).size(),
		"AREA: nothing from the town is left in the registry (%d obstacles)" % battle.obstacles.size())
	_check(field.arena.outdoor and field.arena.doors == [DungeonLayout.Dir.DOWN] and field.arena.door_open(DungeonLayout.Dir.DOWN) and not field.arena.is_open_edge(DungeonLayout.Dir.DOWN),
		"AREA: an outdoor field with an open front door leading back to town")
	var doorways_ok := field.portals.size() == first.dungeons.size()
	for i in field.portals.size():
		var portal := field.portals[i]
		doorways_ok = doorways_ok and portal.target == Portal.Target.DUNGEON and portal.target_id == first.dungeons[i].id and portal.title == first.dungeons[i].display_name and not portal.cleared
	_check(doorways_ok, "AREA: one doorway per dungeon of the area, each leading to that dungeon")
	_check(_place_is_valid(field, player.footprint), "AREA: nothing blocks a doorway, its landing spot or the front door")

	# --- 走进第二个地牢入口 -> 那个地牢
	var target := first.dungeons[1]
	went = await _walk_into_portal(main, field.portals[1])
	_check(went, "DUNGEON: walking into a doorway starts the transition")
	await _settle(main)
	var d := _dungeon(main)
	_check(d != null and d.def == target, "DUNGEON: the doorway leads to its dungeon")
	_check(d.layout.room_count() == target.room_count and d.layout.is_fully_connected() and d.grid_size == target.grid_size,
		"DUNGEON: the layout is generated from the dungeon's definition (%d rooms)" % d.layout.room_count())
	_check(d.player == player and d.camera == game.camera and game.camera.is_current(), "DUNGEON: the dungeon uses the shared player and camera")
	_check(player.get_parent() == d.room.world and player.arena == d.room.arena and d.cell == d.layout.start_cell, "DUNGEON: the player starts in the dungeon's start room")
	_check(not is_instance_valid(woods) and battle.entities.size() == d.room.monsters.size() + 1, "DUNGEON: the area is freed, the registry holds the player + the start room's monsters (%d)" % battle.entities.size())
	_check(game.area != null and game.area.id == first.id and game.current_dungeon == target, "DUNGEON: the game remembers the area and the dungeon")
	_check(game.camera.global_position.distance_to(d.room.position + Dungeon.ROOM_SIZE * 0.5) < 0.01, "DUNGEON: the camera is centred on the start room")

	# --- 通关: 清掉 Boss 房
	var won := [0]
	d.dungeon_cleared.connect(func() -> void: won[0] += 1)
	d.jump_to(d.layout.boss_cell)
	await _step(2)
	_pacify(main)
	_kill_all(main)
	await _step(5)
	_check(won[0] == 1 and game.cleared.has(target.id), "CLEAR: clearing the dungeon records it as cleared")

	# --- R: 再来一次(新的地牢, 同一个定义)
	var old := d
	await _press("reset")
	_check(game.transitioning, "RETRY: R in a dungeon starts a new run")
	await _settle(main)
	d = _dungeon(main)
	_check(d != null and d != old and d.def == target and d.layout.room_count() == target.room_count, "RETRY: R rebuilds the same dungeon from a new layout")
	_check(not is_instance_valid(old) and battle.entities.size() == d.room.monsters.size() + 1 and _all_alive(battle.entities), "RETRY: the old dungeon is freed and leaves nothing in the registry")

	# --- B: 回城, 站在城镇里通往这个区域的那扇门前(那扇门所在的街区)
	old = d
	await _press("back_to_town")
	_check(game.transitioning, "RETURN: B in a dungeon starts the trip back to town")
	await _settle(main)
	town = game.place as PlaceMap
	var back := town.current
	_check(town != null and town.def.is_town and town.cell == _district_of_gate(town, first.id).cell,
		"RETURN: B brings the player back to town, into the district the area's gate is in")
	_check(not is_instance_valid(old) and _all_alive(battle.entities) and _all_alive(battle.obstacles), "RETURN: the dungeon is freed and leaves nothing in the registry")
	_check(player.get_parent() == back.world and player.arena == back.arena and player.global_position.distance_to(back.arrival_at_portal(first.id)) <= 0.01,
		"RETURN: the player stands in front of the gate leading to that area")
	_check(battle.entities.size() == 1 and battle.obstacles.size() == _map_obstacles(town).size(), "RETURN: only the player and the town's terrain are left")
	_check(game.camera.global_position.distance_to(back.center) < 0.01 and game.cleared.has(target.id), "RETURN: the camera is centred on that district, the clear record survives")
	await _step(20)
	_check(game.place == town and not game.transitioning, "RETURN: standing in front of the gate does not bounce the player back")

	# --- 再进这个区域: 通关过的地牢入口上有标记; 从前门走出去回城
	await game.enter_area(first.id)
	await _settle(main)
	woods = game.place as PlaceMap
	field = woods.current
	var marked_ok := field.portals[1].cleared and not field.portals[0].cleared and not field.portals[2].cleared
	for portal in field.portals:
		marked_ok = marked_ok and portal.cleared == game.cleared.has(portal.target_id)
	_check(marked_ok, "AREA: the cleared dungeon's doorway is marked, the others are not")
	_check(player.global_position.distance_to(field.front_arrival()) <= 0.01, "AREA: entering an area through the API lands the player at its front door too")
	went = await _walk_into_door(main, DungeonLayout.Dir.DOWN, Vector2(640, 520))
	_check(went and game.transitioning, "FRONT DOOR: walking down the front steps starts the trip back to town")
	await _settle(main)
	town = game.place as PlaceMap
	back = town.current
	_check(town != null and town.def.is_town and not is_instance_valid(woods) and town.cell == _district_of_gate(town, first.id).cell,
		"FRONT DOOR: the front door leads back to the gate's district in town")
	_check(player.global_position.distance_to(back.arrival_at_portal(first.id)) <= 0.01, "FRONT DOOR: the player stands in front of the gate leading to that area")
	_check(battle.entities.size() == 1 and _all_alive(battle.obstacles), "FRONT DOOR: nothing from the area is left in the registry")

	# --- 其它区域: 门通向自己的地牢, 内容摆放合法
	var others_ok := true
	for i in range(1, areas.size()):
		await game.enter_area(areas[i].id)
		await _settle(main)
		var p := game.place as PlaceMap
		others_ok = others_ok and p != null
		if p != null:
			var f := p.current
			others_ok = others_ok and p.def.id == areas[i].id and game.area.id == areas[i].id and f.portals.size() == areas[i].dungeons.size()
			for j in f.portals.size():
				others_ok = others_ok and f.portals[j].target == Portal.Target.DUNGEON and f.portals[j].target_id == areas[i].dungeons[j].id
			others_ok = others_ok and _place_is_valid(f, player.footprint) and battle.entities.size() == 1
	_check(others_ok, "AREAS: every area has a doorway for each of its dungeons, laid out legally")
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
	var def := GameData.town()
	var changes: Array = []
	town.place_changed.connect(func(c: Vector2i, _p: Place) -> void: changes.append(c))
	var went := false

	# --- 布局: 连通; 每块一屏宽、前沿同高、纵深按定义各不相同; 出口成对
	_check(town.def == def and def.is_town and def.layout.is_fully_connected(), "DISTRICTS: the town is a connected map of districts (%d)" % def.places.size())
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
			exits_ok = exits_ok and not e.to_town and n != null and n.def.has_exit(DungeonLayout.opposite(e.dir))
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
	_check(east != null and player.get_parent() == east.world and player.arena == east.arena and player.global_position.distance_to(east.to_global(Vector2(72.0, 450.0))) <= 0.01,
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
	_check(went and town.cell == start.cell and player.global_position.distance_to(start.to_global(Vector2(Place.SIZE.x - 72.0, 500.0))) <= 0.01,
		"BACK: walking off the left edge returns to the start district, just inside its right edge")
	while town.transitioning:
		await get_tree().physics_frame
	await _step(2)

	# --- 深度不同: 左边那个街区比广场浅。贴着广场上沿走出去, 落点夹在它的地面里(离上沿 EDGE_MARGIN)
	var west_top := west.arena.ground_rect().position.y
	went = await _walk_into_door(main, DungeonLayout.Dir.LEFT, Vector2(60, start.arena.ground_rect().position.y + 10.0))
	_check(went and town.cell == west.cell and player.global_position.distance_to(west.to_global(Vector2(Place.SIZE.x - 72.0, west_top + Place.EDGE_MARGIN))) <= 0.01,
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
	_check(player.global_position.distance_to(south.arena.ground_rect().position + Vector2(640.0, 72.0)) <= 0.01,
		"STEPS: the player lands just inside that district's back doorway, at the same lateral position")
	while town.transitioning:
		await get_tree().physics_frame
	await _step(2)
	went = await _walk_into_door(main, DungeonLayout.Dir.UP, Vector2(640, 440))
	_check(went and town.cell == start.cell and player.global_position.distance_to(start.to_global(Vector2(640.0, Place.FRONT_Y - 72.0))) <= 0.01,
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

# ---------------------------------------------------------------- 地牢的等级
## 地牢定义里的推荐等级会加强房间里的怪物; 1 级的地牢和原来一样。
func _test_monster_level() -> void:
	var main := await _spawn()
	var game := _game(main)
	await game.enter_dungeon(GameData.DungeonDef.new("t1", "Lv1", 1, 9, Vector2i(4, 4)), DungeonLayout.from_cells(CROSS, START, BOSS))
	var weak := await _monsters_of_a_room(main)
	var weak_ok := not weak.is_empty()
	for m in weak:
		weak_ok = weak_ok and (m.max_hp == 30 or m.max_hp == 100 or m.max_hp == 320) and (m.attack.damage == 6 or m.attack.damage == 18 or m.attack.damage == 24)
	_check(weak_ok, "LEVEL: a Lv.1 dungeon keeps the monsters' base stats")
	await game.enter_dungeon(GameData.DungeonDef.new("t5", "Lv5", 5, 9, Vector2i(4, 4)), DungeonLayout.from_cells(CROSS, START, BOSS))
	var strong := await _monsters_of_a_room(main)
	var strong_ok := not strong.is_empty()
	var sample := ""
	for m in strong:
		strong_ok = strong_ok and m.max_hp >= 60 and m.attack.damage >= 10
		sample += "%s hp %d dmg %d; " % [m.display_name, m.max_hp, m.attack.damage]
	_check(strong_ok, "LEVEL: a Lv.5 dungeon doubles the monsters' HP and raises their damage  [%s]" % sample)
	# 场景里的原数据没有被改
	var fresh: Monster = load("res://scenes/slime.tscn").instantiate()
	var base_ok: bool = fresh.max_hp == 30 and fresh.attack.damage == 6
	fresh.free()
	_check(base_ok, "LEVEL: the monster scenes' own data is untouched")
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

# ---------------------------------------------------------------- 碰撞管理器的登记表
## 换房间时旧房间整个被释放。BattleSpace 的实体 / 障碍列表里不能留下已经释放的节点:
## 调试绘制和地形查询都直接遍历这两个列表, 碰到已释放的节点在编辑器里报错, 脱离编辑器运行时直接崩溃。
## 时机: queue_free() 的节点要到"下一帧物理步末尾"才真正释放, 所以在那一帧的 process_frame 之后检查。
func _test_registry() -> void:
	var main := await _spawn_main()
	var d := _dungeon(main)
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	d.build(DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(2)
	# 起点房里放一块石头和一只怪物, 然后从下面的前门离开(下面的房间里有 1 块石头和怪物): 它们会随旧房间一起释放
	var old_room := d.room
	var block := Obstacle.new()
	block.size = Vector2(80, 40)
	block.position = _at(main, Vector2(420, 380))
	old_room.world.add_child(block)
	var slime := _spawn_monster(main, "res://scenes/slime.tscn", Vector2(700, 470))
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

## 列表里是否全是活着的节点(遍历用非类型化的 Array: 已释放的节点不能进类型化的参数)
func _all_alive(list: Array) -> bool:
	for node in list:
		if not is_instance_valid(node):
			return false
	return true

## 房间 World 里的全部障碍
func _obstacles_in(r: Room) -> Array:
	var result: Array = []
	for node in r.world.get_children():
		if node is Obstacle:
			result.append(node)
	return result
