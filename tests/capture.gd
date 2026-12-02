extends Node
## 截图脚本(需要显示环境), 用于人工检查画面:
##   godot --path . --fixed-fps 60 --disable-vsync res://tests/capture.tscn -- --out=/tmp/sam_shots
## (--disable-vsync: 窗口被遮挡时垂直同步会阻塞主循环, 导致截图卡住)
## 会依次摆好几个场景并各截一张图, 然后自动退出。
##
## 1~5 是城镇的几个街区(广场 / 西巷 / 北区 / 南街, 纵深各不相同), 6~7 是换街区途中镜头滑动
## (去一样深的东门 / 去更浅的西巷), 8~9 是区域(Grand Woods), 10 是切换地点时的黑屏过渡,
## 11~16 是地城(固定种子, 布局可复现), 17 以后是碰撞规则的场景(单房间布局, 没有门)。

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
## 生成主场景: 开局在城镇, 等黑屏过渡结束
func _spawn() -> Node2D:
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	await get_tree().process_frame
	await _settle(main)
	return main

## 等黑屏过渡结束, 再多走 2 帧
func _settle(main: Node2D) -> void:
	var game := _game(main)
	for i in 300:
		if not game.transitioning:
			break
		await _step(1)
	await _step(2)

## 进入一个地牢并等过渡结束。layout = null 时按定义随机生成
func _enter_dungeon(main: Node2D, def: GameData.DungeonDef, layout: DungeonLayout = null) -> Dungeon:
	await _game(main).enter_dungeon(def, layout)
	await _settle(main)
	return _dungeon(main)

## 单房间布局(没有门), 用来拍碰撞规则的场景。
## 单房间里起点就是 Boss 房, 一进来就会弹出通关横幅, 这里把它收掉。
func _spawn_single() -> Node2D:
	var main := await _spawn()
	await _enter_dungeon(main, GameData.DungeonDef.new("capture", "Capture", 1, 1), DungeonLayout.from_cells([Vector2i.ZERO], Vector2i.ZERO, Vector2i.ZERO))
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

func _game(main: Node2D) -> Game:
	return main.get_node("Game")

func _dungeon(main: Node2D) -> Dungeon:
	return _game(main).place as Dungeon

func _spawn_monster(main: Node2D, scene_path: String, local: Vector2) -> Monster:
	var m: Monster = load(scene_path).instantiate()
	m.position = (_game(main).place as Node2D).to_global(local)
	m.ai_enabled = false
	_dungeon(main).room.world.add_child(m)
	return m

func _kill_all(main: Node2D) -> void:
	if _lethal == null:
		_lethal = AttackDef.make({"damage": 9999, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var player: Player = _game(main).player
	for m in _dungeon(main).room.monsters:
		if is_instance_valid(m) and not m.is_dead():
			m.take_hit(player, Hitbox.new(player, _lethal))

## 城镇里通往 target_id(区域 / 地牢的 id)的那扇门所在的街区
func _district_of_gate(m: PlaceMap, target_id: String) -> Place:
	return m.place_at(m.def.place_of_portal(target_id).cell)

## 拍一个街区: 跳过去, 等街区名的横幅淡掉, 关掉调试绘制
func _shoot_district(main: Node2D, cell: Vector2i, shot_name: String) -> void:
	var town := _game(main).place as PlaceMap
	var battle: BattleSpace = main.get_node("Battle")
	town.jump_to(cell)
	await _step(130)
	battle.debug_draw = false
	await _step(2)
	await _shot(shot_name)
	battle.debug_draw = true

## 从开局的广场朝 action 方向走出屏幕边, 镜头滑到一半时截图(关掉调试绘制), 然后等滑动结束
func _slide_shot(main: Node2D, town: PlaceMap, action: String, shot_name: String) -> void:
	var battle: BattleSpace = main.get_node("Battle")
	var player := _game(main).player
	town.jump_to(Vector2i.ZERO)
	await _step(130)
	player.global_position = town.current.to_global(Vector2(1200.0 if action == "move_right" else 80.0, 450.0))
	Input.action_press(action)
	for i in 60:
		await _step(1)
		if town.transitioning:
			break
	await _step(4)
	battle.debug_draw = false
	await _shot(shot_name)
	battle.debug_draw = true
	Input.action_release(action)
	for i in 60:
		if not town.transitioning:
			break
		await _step(1)
	await _step(2)

func _run() -> void:
	var main: Node2D
	var game: Game
	var d: Dungeon
	var player: Player
	var slime: Monster
	var ogre: Monster
	var battle: BattleSpace
	var town: PlaceMap

	# 1. 开局: 城镇的广场。左右是开放的街道(边上三个箭头), 北门是拱门, 南边下台阶; 右上角只留着血条
	main = await _spawn()
	game = _game(main)
	town = game.place as PlaceMap
	battle = main.get_node("Battle")
	await _step(20)   # 等地名的横幅显示出来
	await _shot("1_town_debug")
	# 2. 广场, 关掉调试绘制
	battle.debug_draw = false
	await _step(2)
	await _shot("2_town_square")
	battle.debug_draw = true
	# 3. 西巷(纵深 192): 站在通往 Grand Woods 的门前
	var west := _district_of_gate(town, "grand_woods")
	town.jump_to(west.cell)
	await _step(130)
	game.player.global_position = west.arrival_at_portal("grand_woods")
	game.player.facing = -1
	battle.debug_draw = false
	await _step(4)
	await _shot("3_town_west_lane")
	battle.debug_draw = true
	# 4. 北区(纵深 320, 最大的一块)
	await _shoot_district(main, town.def.place_of_portal("black_marsh").cell, "4_town_north_quarter")
	# 5. 南街(纵深 224, 最浅的一块)
	await _shoot_district(main, Vector2i(0, 1), "5_town_south_street")
	# 6. 换街区途中(去东门, 和广场一样深): 镜头朝行进方向滑动, 两个街区各占半屏, 远山接得上
	await _slide_shot(main, town, "move_right", "6_district_slide")
	# 7. 换街区途中(去西巷, 比广场浅): 交界处两边各自落到自己的地平线
	await _slide_shot(main, town, "move_left", "7_district_slide_depth")
	await _drop(main)

	# 8. 区域: Grand Woods。后墙脚下是三个地牢的入口, 前门的台阶通回城镇
	main = await _spawn()
	game = _game(main)
	battle = main.get_node("Battle")
	await game.enter_area("grand_woods")
	await _settle(main)
	await _step(20)
	battle.debug_draw = false
	await _step(2)
	await _shot("8_area")
	battle.debug_draw = true
	await _step(1)
	await _shot("9_area_debug")

	# 10. 切换地点: 黑屏, 中间写着要去的地牢。过渡进行到全黑停留的那一段时截图
	game.enter_dungeon(GameData.dungeon("thunder_ruins"))   # 不等待
	await _step(22)
	await _shot("10_travel")
	await _settle(main)
	await _drop(main)

	# 11. 地城起点房: 四周有门(都开着), 右上角是小地图
	main = await _spawn()
	d = await _enter_dungeon(main, GameData.dungeon("thunder_ruins"), DungeonLayout.generate(9, Vector2i(5, 5), SEED))
	await _step(6)
	await _shot("11_dungeon_overview")
	await _drop(main)

	# 12~13. 有怪物的房间: 门上锁(红色栅栏 + 锁), 怪物朝玩家过来
	main = await _spawn()
	d = await _enter_dungeon(main, GameData.dungeon("thunder_ruins"), DungeonLayout.generate(9, Vector2i(5, 5), SEED))
	d.jump_to(d.layout.neighbors(d.layout.start_cell)[0])
	await _step(70)
	main.get_node("Battle").debug_draw = false
	await _shot("12_locked_room_clean")
	main.get_node("Battle").debug_draw = true
	await _step(1)
	await _shot("13_locked_room_debug")
	await _drop(main)

	# 14. 切换房间途中: 镜头朝行进方向滑动, 两个房间各占半屏
	main = await _spawn()
	d = await _enter_dungeon(main, GameData.dungeon("thunder_ruins"), DungeonLayout.generate(9, Vector2i(5, 5), SEED))
	game = _game(main)
	player = game.player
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
	await _shot("14_room_slide")
	Input.action_release(DIR_ACTION[dir])
	await _step(30)
	await _drop(main)

	# 15. Boss 房
	main = await _spawn()
	d = await _enter_dungeon(main, GameData.dungeon("thunder_ruins"), DungeonLayout.generate(9, Vector2i(5, 5), SEED))
	d.jump_to(d.layout.boss_cell)
	await _step(40)
	await _shot("15_boss_room")
	# 16. 通关: 清空 Boss 房
	_kill_all(main)
	await _step(50)
	await _shot("16_dungeon_clear")
	await _drop(main)

	# 17. 同格攻击命中: 判定框 + 包围盒 + 伤害飘字
	main = await _spawn_single()
	player = _game(main).player
	slime = _spawn_monster(main, "res://scenes/slime.tscn", Vector2(470, 416))
	player.global_position = Vector2(400, 416)
	player.facing = 1
	slime.facing = -1
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(10)   # 剑伸出去的那一帧, 判定框生效中, 已经命中
	await _shot("17_same_lane_hit")
	await _drop(main)

	# 18. 跳跃躲开低位攻击: 包围盒随精灵升高, 史莱姆的咬击打空
	main = await _spawn_single()
	player = _game(main).player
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
	await _shot("18_jump_over_low_attack")
	await _drop(main)

	# 19. 异格穿透: 剑扫过食人魔的精灵, 但不在同一格 -> 不命中(灰色标记)
	main = await _spawn_single()
	player = _game(main).player
	ogre = _spawn_monster(main, "res://scenes/ogre.tscn", Vector2(470, 448))
	player.global_position = Vector2(400, 416)
	player.facing = 1
	ogre.facing = -1
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(10)
	await _shot("19_other_lane_miss")
	await _drop(main)

	# 20. 关闭调试绘制的正常画面, 玩家朝左(检查翻转后包围盒仍然贴着精灵)
	main = await _spawn_single()
	player = _game(main).player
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
	await _shot("20_clean_facing_left")
	main.get_node("Battle").debug_draw = true
	await _step(1)
	await _shot("21_debug_facing_left")
	await _drop(main)

	# 22. 地形卡位: 斜着撞向石块, 纵深那一轴被挡住, 横向那一轴沿边缘继续滑动
	main = await _spawn_single()
	player = _game(main).player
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
	await _shot("22_terrain_slide")
	await _drop(main)

	# 23. 分格方式: 按固定格高 64px -> 自动分成 4 格
	main = await _spawn_single()
	main.get_node("Battle").debug_draw = false
	var arena: Arena = _dungeon(main).room.arena
	arena.lane_mode = Arena.LaneMode.FIXED_HEIGHT
	arena.lane_height = 64.0
	await _step(4)
	await _shot("23_lanes_by_size")
	await _drop(main)

	get_tree().quit(0)
