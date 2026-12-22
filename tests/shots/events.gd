extends "res://tests/capture_base.gd"
## 截图的一组: events。只拍这一组: 命令后面加 -- --part=events
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 一个只允许一种事件的测试地牢(拍奇遇房用): 名字 / 等级 / 房间数照 like, 奇遇房抽到的一定是 event 这一种。
## 不直接改配置里的地牢: 房间里是哪一件事件由房间自己的种子定, 真正的地牢里三种轮着来
func _event_dungeon(like: GameData.DungeonDef, event: String) -> GameData.DungeonDef:
	var def := GameData.DungeonDef.new(like.id, like.display_name, like.level, like.room_count, like.grid_size)
	var one := GameData.SpawnDef.new()
	one.id = event
	def.events.append(one)
	return def

## 62 ~ 62k. 奇遇房的事件。只重拍这一组的时候在命令后面加 -- --part=events。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_events() -> void:
	var main: Node2D = await _spawn()
	var player: Player = _game(main).player
	main.get_node("Battle").debug_draw = false   # 这一组拍的是事件和飘字, 不要调试绘制
	# 起点房在原点, Boss 房在它上面(锚格在左下角, 挨着起点房), 左 / 右 / 下各一个奇遇房(都只挨着起点房); 拍的都是右边那一间
	var layout := DungeonLayout.from_rooms([
		RoomDef.new(Vector2i.ZERO), RoomDef.new(Vector2i(0, -1), Vector2i(3, 2), RoomDef.Kind.BOSS, Vector2i.ZERO),
		RoomDef.new(Vector2i(-1, 0), Vector2i.ONE, RoomDef.Kind.EVENT), RoomDef.new(Vector2i(1, 0), Vector2i.ONE, RoomDef.Kind.EVENT),
		RoomDef.new(Vector2i(0, 1), Vector2i.ONE, RoomDef.Kind.EVENT)], Vector2i.ZERO, Vector2i(0, -1))
	var trail := WorldDB.dungeon("forest_trail")
	# 进右边那间奇遇房; 等多少帧: banner = 进房间时的横幅还在(2 秒多)的时候拍, 不然等它淡掉再拍飘字
	var enter_event_room = func(show_banner: bool) -> Dungeon:
		var here: Dungeon = _dungeon(main)
		here.jump_to(Vector2i(1, 0))
		await _step(30 if show_banner else 170)
		return here
	# 62. 歇脚点(商人): 人物站在旁边(不挡着名字), 头顶的 X 键帽, 进房间时的横幅
	var d := await _enter_dungeon(main, _event_dungeon(trail, "rest_stop"), layout)
	d = await enter_event_room.call(true)
	player.global_position = d.room.center + Vector2(96.0, 48.0)
	player.velocity = Vector2.ZERO
	player.facing = -1
	await _step(12)
	await _shot("62_event_merchant")
	# 62b. 按 X 开的商店(地牢里)
	await _press("pick_up")
	await _step(12)
	await _shot("62b_event_shop")
	await _press("ui_cancel")
	await _step(4)
	# 62c. 宝箱: 奇遇房的正中
	d = await _enter_dungeon(main, _event_dungeon(trail, "buried_chest"), layout)
	d = await enter_event_room.call(true)
	player.global_position = d.room.center + Vector2(-150.0, 30.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(12)
	await _shot("62c_event_chest")
	# 62d. 两招打碎 = 开了: 碎片、掉一地的东西和金币
	var smash := AttackDef.make({"damage": 1, "duration": 0.6, "active_from": 0.05, "active_to": 0.1, "box": Rect2(-300.0, 0.0, 600.0, 60.0),
		"hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "lunge": 0.0})
	player.start_attack(smash)
	await _step(45)
	seed(5)   # 宝箱掉什么、掉在哪儿是随机的: 固定种子, 每次拍到的一样
	player.start_attack(smash)
	await _step(34)
	await _shot("62d_event_chest_opened")
	# 62e. 治疗之泉: 人物缺着一截血和蓝, 按 X: 头顶飘 +N HP / +N MP, 泉暗下去(这一趟用过了)
	d = await _enter_dungeon(main, _event_dungeon(trail, "healing_spring"), layout)
	d = await enter_event_room.call(false)
	player.global_position = d.room.center + Vector2(-96.0, 48.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	player.hp = int(player.max_hp * 0.3)
	player.mp = player.max_mp * 0.2
	await _step(12)
	await _press("pick_up")
	await _step(10)
	await _shot("62e_event_spring")
	# 62f ~ 62i. 赌一把(幸运罐): 62f 是它自己(横幅 + X 键帽); 结果本来是按权重抽的, 这里把这一个罐子的事件换成只有一种结果的
	d = await _enter_dungeon(main, _event_dungeon(trail, "lucky_pot"), layout)
	d = await enter_event_room.call(true)
	var pot := d.room.event_object as RoomEvent
	player.global_position = d.room.center + Vector2(-96.0, 48.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	player.inventory.gold = 500
	await _step(12)
	await _shot("62f_event_gamble")
	var only = func(outcome: Dictionary) -> void:
		var one := EventDef.new()
		one.id = pot.def.id
		one.display_name = pot.def.display_name
		one.kind = EventDef.Kind.GAMBLE
		one.price = pot.def.price
		one.per_level = pot.def.per_level
		one.uses = 0   # 不限次(EventDef 的默认是 1: 不写的话赌一次就不能再赌了)
		one.outcomes = [outcome]
		pot.def = one
	only.call({"weight": 1.0, "drop_table": "lucky_pot"})   # 62g. 赢: 掉落表里的东西和金币撒在脚边, 头顶飘花掉的(-N G)
	await _step(135)   # 等横幅淡掉
	seed(3)   # 掉什么、撒在哪儿是随机的: 固定种子, 每次拍到的一样
	await _press("pick_up")
	await _step(18)
	await _shot("62g_event_gamble_loot")
	for g in _ground(main):   # 赢来的东西就在脚边: 不收走的话下一次按 X 是捡东西
		g.remove()
	for pile in _piles(main):
		pile.take(pile.amount)
	await _step(6)
	only.call({"weight": 1.0, "damage_pct": 15.0})   # 62h. 输: 掉了最大 HP 的 15%
	await _press("pick_up")
	await _step(10)
	await _shot("62h_event_gamble_damage")
	only.call({"weight": 1.0})   # 62i. 什么都没有
	await _step(40)   # 等上一句飘字没了
	await _press("pick_up")
	await _step(10)
	await _shot("62i_event_gamble_nothing")
	# 62j / 62k. 中文: 商人(横幅 + 名字 + X 键帽)、用了之后的治疗之泉
	I18n.set_locale("zh_CN")
	d = await _enter_dungeon(main, _event_dungeon(trail, "rest_stop"), layout)
	d = await enter_event_room.call(true)
	player.global_position = d.room.center + Vector2(96.0, 48.0)
	player.velocity = Vector2.ZERO
	player.facing = -1
	await _step(12)
	await _shot("62j_event_merchant_zh")
	d = await _enter_dungeon(main, _event_dungeon(trail, "healing_spring"), layout)
	d = await enter_event_room.call(false)
	player.global_position = d.room.center + Vector2(-96.0, 48.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	player.hp = int(player.max_hp * 0.3)
	player.mp = player.max_mp * 0.2
	await _step(12)
	await _press("pick_up")
	await _step(10)
	await _shot("62k_event_spring_zh")
	I18n.set_locale("en")
	await _step(2)
	await _drop(main)
