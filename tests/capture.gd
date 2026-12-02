extends Node
## 截图脚本(需要显示环境), 用于人工检查画面:
##   godot --path . --fixed-fps 60 --disable-vsync res://tests/capture.tscn -- --out=/tmp/sam_shots
## (--disable-vsync: 窗口被遮挡时垂直同步会阻塞主循环, 导致截图卡住)
## 会依次摆好几个场景并各截一张图, 然后自动退出。
##
## 1~5 是地城(固定种子, 布局可复现), 6 以后是碰撞规则的场景(单房间布局, 没有门)。

## 固定布局种子, 这样每次截图的地城都一样
const SEED := 2024
const DIR_ACTION := {
	DungeonLayout.Dir.LEFT: "move_left",
	DungeonLayout.Dir.RIGHT: "move_right",
	DungeonLayout.Dir.UP: "move_up",
	DungeonLayout.Dir.DOWN: "move_down",
}

var _out := "/tmp/sam_shots"
var _lethal: AttackDef = null

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()

func _step(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
	await get_tree().process_frame

func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, shot_name])
	print("saved ", shot_name)

# ---------------------------------------------------------------- 场景辅助
func _spawn_main() -> Node2D:
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	main.get_node("Dungeon").rng_seed = SEED
	get_tree().root.add_child(main)
	await get_tree().process_frame
	return main

## 单房间布局(没有门), 用来拍碰撞规则的场景。
## 单房间里起点就是 Boss 房, 一进来就会弹出通关横幅, 这里把它收掉。
func _spawn_single() -> Node2D:
	var main := await _spawn_main()
	_dungeon(main).build(DungeonLayout.from_cells([Vector2i.ZERO], Vector2i.ZERO, Vector2i.ZERO))
	await _step(2)
	main.get_node("HUD").hide_banner()
	await _step(1)
	return main

func _drop(main: Node2D) -> void:
	for action in DIR_ACTION.values():
		Input.action_release(action)
	Input.action_release("attack")
	Input.action_release("jump")
	main.queue_free()
	await get_tree().process_frame

func _dungeon(main: Node2D) -> Dungeon:
	return main.get_node("Dungeon")

func _spawn_monster(main: Node2D, scene_path: String, local: Vector2) -> Monster:
	var m: Monster = load(scene_path).instantiate()
	m.position = _dungeon(main).room.to_global(local)
	m.ai_enabled = false
	_dungeon(main).room.world.add_child(m)
	return m

func _kill_all(main: Node2D) -> void:
	if _lethal == null:
		_lethal = AttackDef.make({"damage": 9999, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var player: Player = _dungeon(main).player
	for m in _dungeon(main).room.monsters:
		if is_instance_valid(m) and not m.is_dead():
			m.take_hit(player, Hitbox.new(player, _lethal))

func _run() -> void:
	var main: Node2D
	var d: Dungeon
	var player: Player
	var slime: Monster
	var ogre: Monster

	# 1. 起点房: 四周有门(都开着), 右上角是小地图
	main = await _spawn_main()
	await _step(6)
	await _shot("1_overview")
	await _drop(main)

	# 2. 有怪物的房间: 门上锁(红色栅栏 + 锁), 怪物朝玩家过来
	main = await _spawn_main()
	d = _dungeon(main)
	d.jump_to(d.layout.neighbors(d.layout.start_cell)[0])
	await _step(70)
	main.get_node("Battle").debug_draw = false
	await _shot("2_locked_room_clean")
	main.get_node("Battle").debug_draw = true
	await _step(1)
	await _shot("3_locked_room_debug")
	await _drop(main)

	# 4. 切换房间途中: 镜头朝行进方向滑动, 两个房间各占半屏
	main = await _spawn_main()
	d = _dungeon(main)
	player = d.player
	var start := d.layout.start_cell
	var dir := -1
	for cand: int in DungeonLayout.DIRS:
		if dir < 0 and d.layout.has_door(start, cand):
			dir = cand
	# 玩家站在这扇门的落点上, 朝门里走
	player.global_position = d.room.arena.door_arrival(dir)
	Input.action_press(DIR_ACTION[dir])
	for i in 60:
		await _step(1)
		if d.transitioning:
			break
	await _step(4)
	await _shot("4_room_slide")
	Input.action_release(DIR_ACTION[dir])
	await _step(30)
	await _drop(main)

	# 5. Boss 房
	main = await _spawn_main()
	d = _dungeon(main)
	d.jump_to(d.layout.boss_cell)
	await _step(40)
	await _shot("5_boss_room")
	# 6. 通关: 清空 Boss 房
	_kill_all(main)
	await _step(50)
	await _shot("6_dungeon_clear")
	await _drop(main)

	# 7. 同格攻击命中: 判定框 + 包围盒 + 伤害飘字
	main = await _spawn_single()
	player = _dungeon(main).player
	slime = _spawn_monster(main, "res://scenes/slime.tscn", Vector2(470, 416))
	player.global_position = Vector2(400, 416)
	player.facing = 1
	slime.facing = -1
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(10)   # 剑伸出去的那一帧, 判定框生效中, 已经命中
	await _shot("7_same_lane_hit")
	await _drop(main)

	# 8. 跳跃躲开低位攻击: 包围盒随精灵升高, 史莱姆的咬击打空
	main = await _spawn_single()
	player = _dungeon(main).player
	slime = _spawn_monster(main, "res://scenes/slime.tscn", Vector2(455, 416))
	player.global_position = Vector2(400, 416)
	slime.facing = -1
	await _step(4)
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(9)
	slime.start_attack(slime.attack)
	await _step(7)
	await _shot("8_jump_over_low_attack")
	await _drop(main)

	# 9. 异格穿透: 剑扫过食人魔的精灵, 但不在同一格 -> 不命中(灰色标记)
	main = await _spawn_single()
	player = _dungeon(main).player
	ogre = _spawn_monster(main, "res://scenes/ogre.tscn", Vector2(470, 448))
	player.global_position = Vector2(400, 416)
	player.facing = 1
	ogre.facing = -1
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(10)
	await _shot("9_other_lane_miss")
	await _drop(main)

	# 10. 关闭调试绘制的正常画面, 玩家朝左(检查翻转后包围盒仍然贴着精灵)
	main = await _spawn_single()
	player = _dungeon(main).player
	slime = _spawn_monster(main, "res://scenes/slime.tscn", Vector2(760, 480))
	_spawn_monster(main, "res://scenes/ogre.tscn", Vector2(900, 560))
	_spawn_monster(main, "res://scenes/ogre.tscn", Vector2(1100, 576))
	player.global_position = Vector2(640, 480)
	slime.facing = -1
	main.get_node("Battle").debug_draw = false
	await _step(4)
	Input.action_press("move_left")
	await _step(12)
	Input.action_release("move_left")
	await _shot("10_clean_facing_left")
	main.get_node("Battle").debug_draw = true
	await _step(1)
	await _shot("11_debug_facing_left")
	await _drop(main)

	# 12. 地形卡位: 斜着撞向石块, 纵深那一轴被挡住, 横向那一轴沿边缘继续滑动
	main = await _spawn_single()
	player = _dungeon(main).player
	var block := Obstacle.new()
	block.size = Vector2(96, 48)
	block.block_height = 56.0
	block.position = Vector2(584, 520)
	_dungeon(main).room.world.add_child(block)
	player.global_position = Vector2(620, 470)
	await _step(4)
	Input.action_press("move_right")
	Input.action_press("move_down")
	await _step(14)
	Input.action_release("move_right")
	Input.action_release("move_down")
	await _shot("12_terrain_slide")
	await _drop(main)

	# 13. 分格方式: 按固定格高 64px -> 自动分成 4 格
	main = await _spawn_single()
	main.get_node("Battle").debug_draw = false
	var arena: Arena = _dungeon(main).room.arena
	arena.lane_mode = Arena.LaneMode.FIXED_HEIGHT
	arena.lane_height = 64.0
	await _step(4)
	await _shot("13_lanes_by_size")
	await _drop(main)

	get_tree().quit(0)
