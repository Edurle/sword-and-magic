extends "res://tests/capture_base.gd"
## 截图的一组: cooldown。只拍这一组: 命令后面加 -- --part=clear
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 61 / 61b. 通关重置技能冷却。只重拍这一组的时候在命令后面加 -- --part=clear。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_cooldown() -> void:
	# 61. Boss 房里刚放了战吼和升龙斩: 技能栏的两格盖着冷却(暗色的遮罩 + 剩几秒), 法力值条少了一截
	var main: Node2D = await _spawn()
	var game := _game(main)
	var player := game.player
	player.level = 10   # 清完这一房不升级: 通关做的事里不掺着升级
	var d := await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	d.jump_to(d.layout.boss_cell)
	# 进房就先关 AI 再等: 等 40 帧的这段时间里怪在游走(方向是没设种子的随机数), 等完再关它们停在哪每遍不一样——
	# 房里那只史莱姆有的那一遍游走到升龙斩够得着的地方(Hits dealt 1、连击数那块挂着 1 hit)、有的那一遍够不着(Hits dealt 0), 61 两遍拍出来不一样。
	# 现在它停在刷出来的位置, 这一刀够不着: Hits dealt 0, 连击数那块不显示
	_pacify(main)
	await _step(40)
	# 和 15c 一样的站位: Boss 在人物斜前方的一格(不同格, 升龙斩够不着它), 它头顶的信息不被右上的面板挡住
	var boss_mon: Monster = d.room.monsters[0]
	var mid: Vector2 = d.room.center
	boss_mon.global_position = mid + Vector2(-80.0, 165.0)
	_move_to(d, mid + Vector2(-290.0, 0.0))
	player.facing = 1
	player.skills.learn("war_cry", 1)
	player.skills.set_slot(0, "war_cry")
	player.skills.learn("rising_slash", 1)
	player.skills.set_slot(1, "rising_slash")
	main.get_node("Battle").debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(170)   # 等出场横幅淡掉
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(30)   # 战吼的施放动作播完
	Input.action_press("skill_2")
	await _step(1)
	Input.action_release("skill_2")
	await _step(12)   # 升龙斩的判定生效中: 橙色的弧光刚出来
	await _shot("61_cooldown_running")
	# 61b. 清空 Boss 房 = 通关: 通关横幅和结算画面, 技能栏两格的遮罩没了, 法力值条满了(通关回满)
	_kill_all(main)
	await _step(40)
	await _shot("61b_cooldown_reset_on_clear")
	await _drop(main)
