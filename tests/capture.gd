extends Node
## 截图脚本(需要显示环境), 用于人工检查画面:
##   godot --path . --fixed-fps 60 --disable-vsync res://tests/capture.tscn -- --out=/tmp/sam_shots
## (--disable-vsync: 窗口被遮挡时垂直同步会阻塞主循环, 导致截图卡住)
## 会依次摆好几个场景并各截一张图, 然后自动退出。

var _out := "/tmp/sam_shots"
## 重生出来的怪物(见 _on_world_child_entered)
var _respawned: Array[Monster] = []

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

func _spawn_main(ai: bool) -> Node2D:
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	await get_tree().process_frame
	for node in main.get_node("World").get_children():
		if node is Monster:
			node.ai_enabled = ai
	return main

func _drop(main: Node2D) -> void:
	main.queue_free()
	await get_tree().process_frame

## 重生出来的怪物关闭 AI, 否则它会离开出生点去找玩家
func _on_world_child_entered(node: Node) -> void:
	var monster := node as Monster
	if monster != null:
		monster.ai_enabled = false
		_respawned.append(monster)

func _run() -> void:
	# 1. 开场全景(AI 开着, 怪物会自己找玩家)
	var main := await _spawn_main(true)
	await _step(110)
	await _shot("1_overview")
	await _drop(main)

	# 2. 同格攻击命中: 判定框 + 包围盒 + 伤害飘字
	main = await _spawn_main(false)
	var player: Player = main.get_node("World/Player")
	var slime: Monster = main.get_node("World/Slime1")
	player.global_position = Vector2(400, 416)
	player.facing = 1
	slime.global_position = Vector2(470, 416)
	slime.facing = -1
	main.get_node("World/Ogre2").global_position = Vector2(1100, 576)
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(10)   # 剑伸出去的那一帧, 判定框生效中, 已经命中
	await _shot("2_same_lane_hit")
	await _drop(main)

	# 3. 跳跃躲开低位攻击: 包围盒随精灵升高, 史莱姆的咬击打空
	main = await _spawn_main(false)
	player = main.get_node("World/Player")
	slime = main.get_node("World/Slime1")
	player.global_position = Vector2(400, 416)
	slime.global_position = Vector2(455, 416)
	slime.facing = -1
	main.get_node("World/Ogre2").global_position = Vector2(1100, 576)
	await _step(4)
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(9)
	slime.start_attack(slime.attack)
	await _step(7)
	await _shot("3_jump_over_low_attack")
	await _drop(main)

	# 4. 异格穿透: 剑扫过食人魔的精灵, 但不在同一格 -> 不命中(灰色标记)
	main = await _spawn_main(false)
	player = main.get_node("World/Player")
	var ogre: Monster = main.get_node("World/Ogre1")
	player.global_position = Vector2(400, 416)
	player.facing = 1
	ogre.global_position = Vector2(470, 448)
	ogre.facing = -1
	for name in ["Slime1", "Slime2", "Slime3", "Ogre2"]:
		main.get_node("World/" + name).global_position += Vector2(600, 0)
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(10)
	await _shot("4_other_lane_miss")
	await _drop(main)

	# 5. 关闭调试绘制的正常画面, 玩家朝左(检查翻转后包围盒仍然贴着精灵)
	main = await _spawn_main(false)
	player = main.get_node("World/Player")
	slime = main.get_node("World/Slime1")
	player.global_position = Vector2(640, 480)
	slime.global_position = Vector2(760, 480)
	slime.facing = -1
	main.get_node("World/Ogre2").global_position = Vector2(1100, 576)
	main.get_node("World/Slime2").global_position = Vector2(300, 384)
	main.get_node("World/Slime3").global_position = Vector2(980, 384)
	main.get_node("World/Ogre1").global_position = Vector2(900, 560)
	main.get_node("Battle").debug_draw = false
	await _step(4)
	Input.action_press("move_left")
	await _step(12)
	Input.action_release("move_left")
	await _shot("5_clean_facing_left")
	main.get_node("Battle").debug_draw = true
	await _step(1)
	await _shot("6_debug_facing_left")
	await _drop(main)

	# 7. 地形卡位: 斜着撞向石块, 纵深那一轴被挡住, 横向那一轴沿边缘继续滑动
	main = await _spawn_main(false)
	player = main.get_node("World/Player")
	for node in main.get_node("World").get_children():
		if node is Monster:
			node.global_position += Vector2(700, 0)
	player.global_position = Vector2(620, 470)
	await _step(4)
	Input.action_press("move_right")
	Input.action_press("move_down")
	await _step(14)
	Input.action_release("move_right")
	Input.action_release("move_down")
	await _shot("7_terrain_slide")
	await _drop(main)

	# 8. 分格方式: 按固定格高 64px -> 自动分成 4 格
	main = await _spawn_main(false)
	main.get_node("Battle").debug_draw = false
	main.get_node("Arena").lane_mode = Arena.LaneMode.FIXED_HEIGHT
	main.get_node("Arena").lane_height = 64.0
	await _step(4)
	await _shot("8_lanes_by_size")
	await _drop(main)

	# 9. 死亡与重生: 史莱姆被打死(倒地帧, 调试绘制不再画它的包围盒) -> 2 秒后在出生点满血重新出现
	main = await _spawn_main(false)
	var world: Node2D = main.get_node("World")
	world.child_entered_tree.connect(_on_world_child_entered)
	_respawned.clear()
	player = main.get_node("World/Player")
	slime = main.get_node("World/Slime1")
	main.get_node("World/Ogre2").global_position = Vector2(1100, 576)
	player.global_position = Vector2(400, 416)
	player.facing = 1
	slime.global_position = Vector2(470, 416)
	slime.facing = -1
	slime.hp = 1
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(10)
	await _shot("9_monster_killed")
	await _step(140)
	print("respawned: ", _respawned)
	await _shot("10_monster_respawned")
	# 玩家死亡 -> 1.6 秒后在出生点满血复活
	player.global_position = Vector2(400, 416)
	player.hp = 1
	_respawned[0].global_position = Vector2(455, 416)
	_respawned[0].facing = -1
	await _step(2)
	_respawned[0].start_attack(_respawned[0].attack)
	await _step(10)
	await _shot("11_player_killed")
	await _step(100)
	await _shot("12_player_revived")
	await _drop(main)

	get_tree().quit(0)
