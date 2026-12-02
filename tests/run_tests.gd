extends Node
## 碰撞规则的自动化测试(无头运行, 不需要窗口):
##   godot --headless --path . --fixed-fps 60 res://tests/run_tests.tscn
## 作为普通场景启动, 这样编辑器 / 游戏环境与正常运行时完全一致。

var _checks := 0
var _failures := 0
## 重生出来的怪物(见 _on_world_child_entered)
var _respawned: Array[Monster] = []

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

func _spawn_main() -> Node2D:
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	await get_tree().process_frame
	for node in main.get_node("World").get_children():
		if node is Monster:
			node.ai_enabled = false
	return main

func _drop(main: Node2D) -> void:
	_release_all()
	main.queue_free()
	await get_tree().process_frame

## 重生出来的怪物关闭 AI, 否则它会离开出生点去找玩家; 顺便记录下来
func _on_world_child_entered(node: Node) -> void:
	var monster := node as Monster
	if monster != null:
		monster.ai_enabled = false
		_respawned.append(monster)

func _count_monsters(world: Node2D) -> int:
	var n := 0
	for node in world.get_children():
		if node is Monster:
			n += 1
	return n

func _monster_at(world: Node2D, pos: Vector2) -> Monster:
	for node in world.get_children():
		if node is Monster and node.global_position.distance_to(pos) < 0.5:
			return node
	return null

func _run() -> void:
	print("=== lane config ===")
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
	print("=== %d checks, %d failures ===" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)

func _test_lanes() -> void:
	var main := await _spawn_main()
	var arena: Arena = main.get_node("Arena")
	var player: Player = main.get_node("World/Player")
	var slime: Monster = main.get_node("World/Slime1")
	# 按固定格数
	arena.lane_mode = Arena.LaneMode.FIXED_COUNT
	arena.lane_count = 8
	_check(arena.get_lane_count() == 8 and is_equal_approx(arena.get_lane_height(), 32.0), "FIXED_COUNT 8: 8 lanes x 32px  [%s]" % arena.describe_lanes())
	arena.lane_count = 4
	_check(arena.get_lane_count() == 4 and is_equal_approx(arena.get_lane_height(), 64.0), "FIXED_COUNT 4: 4 lanes x 64px  [%s]" % arena.describe_lanes())
	_check(arena.lane_of(336.0) == 0 and arena.lane_of(399.9) == 0 and arena.lane_of(400.0) == 1 and arena.lane_of(591.9) == 3, "FIXED_COUNT 4: lane boundaries follow")
	player.global_position.y = 396.0
	slime.global_position.y = 404.0
	_check(not arena.same_lane(player, slime), "same_lane uses the configured lanes (different)")
	slime.global_position.y = 398.0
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

func _test_bounds() -> void:
	var main := await _spawn_main()
	var player: Player = main.get_node("World/Player")
	player.global_position = Vector2(400, 416)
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

func _test_terrain() -> void:
	var main := await _spawn_main()
	var player: Player = main.get_node("World/Player")
	var slime: Monster = main.get_node("World/Slime1")
	var arena: Arena = main.get_node("Arena")
	var battle: BattleSpace = main.get_node("Battle")
	# 人物与怪物之间不卡位: 同格直接穿过
	player.global_position = Vector2(400, 416)
	player.facing = 1
	slime.global_position = Vector2(560, 416)
	await _step(2)
	Input.action_press("move_right")
	await _step(90)
	Input.action_release("move_right")
	_check(player.global_position.x > slime.global_position.x + 60.0, "PLAYER vs MONSTER: walks straight through a same-lane slime (x=%.1f vs %.1f)" % [player.global_position.x, slime.global_position.x])
	_check(absf(slime.global_position.x - 560.0) < 0.01, "PLAYER vs MONSTER: the slime is not pushed")
	# 地形卡位
	var obstacle := Obstacle.new()
	obstacle.size = Vector2(80, 64)
	obstacle.position = Vector2(600, 384)
	main.get_node("World").add_child(obstacle)
	await _step(1)
	_check(battle.obstacles.has(obstacle), "obstacle is registered")
	player.global_position = Vector2(400, 416)
	await _step(2)
	Input.action_press("move_right")
	await _step(60)
	Input.action_release("move_right")
	_check(absf((player.global_position.x + player.footprint.x * 0.5) - 600.0) <= 1.0, "TERRAIN: stops at the obstacle's left edge (footprint right=%.1f, obstacle left=600)" % (player.global_position.x + player.footprint.x * 0.5))
	_check(not player.footprint_at(player.global_position).intersects(obstacle.footprint()), "TERRAIN: footprint stays outside the obstacle")
	# 斜着撞上去: 被挡住的那一轴停下, 另一轴继续 -> 沿边缘滑动并绕过拐角
	player.global_position = Vector2(640, 360)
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
	# 场地边界也是地形: 包围盒不会跑出地面区域
	Input.action_press("move_left")
	await _step(150)
	Input.action_release("move_left")
	var r := arena.ground_rect()
	_check(player.bounds.position.x >= r.position.x - 0.01, "TERRAIN: arena border stops the player (bbox left=%.1f, arena left=%.1f)" % [player.bounds.position.x, r.position.x])
	# 一开始就站在障碍里(出生点 / 被击退进来): 允许移动出去, 不会卡死
	player.global_position = Vector2(640, 416)
	await _step(2)
	Input.action_press("move_up")
	await _step(40)
	Input.action_release("move_up")
	_check(player.global_position.y <= 336.01, "TERRAIN: can walk out when starting inside an obstacle (y=%.1f)" % player.global_position.y)
	await _drop(main)

func _test_hit_rule() -> void:
	var main := await _spawn_main()
	var player: Player = main.get_node("World/Player")
	var slime: Monster = main.get_node("World/Slime1")
	var ogre: Monster = main.get_node("World/Ogre1")
	var battle: BattleSpace = main.get_node("Battle")
	player.global_position = Vector2(400, 416)
	player.facing = 1
	slime.global_position = Vector2(470, 416)
	ogre.global_position = Vector2(1200, 416)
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
	slime.global_position = Vector2(1200, 416)   # 史莱姆挪开
	ogre.global_position = Vector2(470, 448)
	ogre.facing = -1
	await _step(2)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(30)
	_check(ogre.hp == ogre_hp and slime.hp == hp0, "OTHER LANE: slash passes through the sprite without hitting (ogre %d->%d, slime %d->%d)" % [ogre_hp, ogre.hp, hp0, slime.hp])
	_check(battle.lane_miss_count == misses0 + 1, "lane-miss was recorded for debugging (%d -> %d)" % [misses0, battle.lane_miss_count])
	await _drop(main)

func _test_jump() -> void:
	var main := await _spawn_main()
	var player: Player = main.get_node("World/Player")
	var slime: Monster = main.get_node("World/Slime1")
	var ogre: Monster = main.get_node("World/Ogre1")
	var arena: Arena = main.get_node("Arena")
	player.global_position = Vector2(400, 416)
	slime.global_position = Vector2(455, 416)
	slime.facing = -1
	ogre.global_position = Vector2(1200, 416)   # 先挪开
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
	slime.global_position = Vector2(455, player.global_position.y)
	slime.facing = -1
	slime.start_attack(slime.attack)
	await _step(30)
	_check(player.hp == hp0 - slime.attack.damage, "LOW ATTACK hits a grounded player (hp=%d)" % player.hp)
	# 食人魔的高位攻击: 跳起来也躲不掉
	player.hp = hp0
	player.knockback = Vector2.ZERO
	player.global_position = Vector2(400, 416)
	player.velocity = Vector2.ZERO
	slime.global_position = Vector2(1200, 416)   # 史莱姆挪开
	ogre.global_position = Vector2(500, 416)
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
	player = main.get_node("World/Player")
	slime = main.get_node("World/Slime1")
	player.global_position = Vector2(400, 416)
	player.facing = 1
	slime.global_position = Vector2(450, 416)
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

## 死亡 -> died 信号 -> main.gd 里的重生逻辑。
## 这条路径必须有东西真的死掉才会执行, 其它测试里 HP 都会复原, 所以单独覆盖。
func _test_death_respawn() -> void:
	var main := await _spawn_main()
	var world: Node2D = main.get_node("World")
	var player: Player = main.get_node("World/Player")
	var slime: Monster = main.get_node("World/Slime1")
	world.child_entered_tree.connect(_on_world_child_entered)
	_respawned.clear()
	player.global_position = Vector2(400, 416)
	player.facing = 1
	slime.global_position = Vector2(470, 416)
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
	# 2 秒后在出生点(520, 416, 不是倒下的地方)重新出现, 旧节点被释放
	await _step(130)
	var fresh := _monster_at(world, Vector2(520, 416))
	_check(not is_instance_valid(slime), "RESPAWN: the dead slime node is freed")
	_check(_respawned.size() == 1 and fresh != null and fresh.hp == fresh.max_hp and not fresh.is_dead(),
		"RESPAWN: the slime reappears at its spawn point with full HP (spawned=%d)" % _respawned.size())
	_check(_count_monsters(world) == 5, "RESPAWN: no duplicate spawn (%d monsters)" % _count_monsters(world))
	if fresh == null:
		await _drop(main)
		return
	# 再打死一次重生出来的那只
	deaths[0] = 0
	fresh.died.connect(func(_entity: Entity) -> void: deaths[0] += 1)
	fresh.global_position = Vector2(470, 416)
	fresh.hp = 1
	await _step(2)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(20)
	_check(fresh.is_dead() and deaths[0] == 1, "DEATH: the respawned slime can be killed again")
	await _step(130)
	var again := _monster_at(world, Vector2(520, 416))
	_check(_respawned.size() == 2 and again != null and again.hp == again.max_hp,
		"RESPAWN: it reappears a second time (spawned=%d)" % _respawned.size())
	# 玩家死亡 -> 1.6 秒后在出生点(240, 416)满血复活
	var player_deaths := [0]
	player.died.connect(func(_entity: Entity) -> void: player_deaths[0] += 1)
	again.global_position = Vector2(455, 416)
	again.facing = -1
	player.hp = 1
	await _step(2)
	again.start_attack(again.attack)
	await _step(30)
	_check(player.is_dead() and player_deaths[0] == 1, "DEATH: the player dies and 'died' fires once (hp=%d)" % player.hp)
	await _step(110)
	_check(not player.is_dead() and player.hp == player.max_hp, "RESPAWN: the player revives with full HP 1.6s later (hp=%d)" % player.hp)
	_check(player.global_position.distance_to(Vector2(240, 416)) < 0.01,
		"RESPAWN: the player revives at its spawn point (%.0f, %.0f)" % [player.global_position.x, player.global_position.y])
	await _drop(main)
