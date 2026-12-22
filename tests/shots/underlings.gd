extends "res://tests/capture_base.gd"
## 截图的一组: underlings。只拍这一组: 命令后面加 -- --part=underlings
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 84 那一组用的表(探针, 只在内存里): 怪物表加三种——Herder(会召小弟的怪: 拿一张图的怪物当画面, 个子矮, 面板挡不着)和两种小弟
## (写了 underling 的 Hatchling / Brood Keeper, 也是一张图的怪物, 不用做场景), 另有一种 Drone 当 84f 那个房间自己的怪。Herder 三招: 呼小弟(最多 3 只)/ 呼守巢者(写了 stay 的, 最多 2 只)/ 呼一窝(最多 6 只)。
## 真的配置里还没有小弟和召小弟的招(只做机制), 拍完读回真的。返回给中文那一张用的翻译(探针的名字翻译表里没有, 临时挂上; 拍完摘掉)
func _underling_tables() -> Translation:
	MonsterDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	var md: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	var bite := {"active_from": 0.1, "active_to": 0.2, "box": [5, 0, 126, 71], "damage": 4, "knockback": 200}
	md["monsters"].append_array([
		{"id": "v_herder", "name": "Herder", "hp": 600, "cost": 10, "move_speed": 180, "attack_range": 150, "attack": bite,
			"picture": {"image": "res://assets/monsters/sylvana/spore_moth.png", "scale": 0.5},
			"skills": [
				{"name": "Call for Help", "duration": 0.5, "cooldown": 8, "range": [0, 1200],
					"hits": [{"kind": "summon", "from": 0.2, "monster": "v_hatchling", "time": 20, "max": 3, "hp": 0.5}]},
				{"name": "Call the Keeper", "duration": 0.5, "cooldown": 8, "range": [0, 1200],
					"hits": [{"kind": "summon", "from": 0.2, "monster": "v_keeper", "max": 2, "stay": true}]},
				{"name": "Rouse the Nest", "duration": 0.5, "cooldown": 8, "range": [0, 1200],
					"hits": [{"kind": "summon", "from": 0.2, "monster": "v_hatchling", "time": 20, "max": 6, "hp": 0.5}]},
			]},
		{"id": "v_drone", "name": "Drone", "hp": 30, "cost": 5, "picture": {"image": "res://assets/monsters/sylvana/pollen_wisp.png", "scale": 0.5}},   # 84f: 房间原来的怪(不给经验、不掉东西)
		{"id": "v_hatchling", "name": "Hatchling", "underling": true, "hp": 40, "move_speed": 260, "attack_range": 150, "attack": bite,
			"picture": {"image": "res://assets/monsters/sylvana/sporeling.png", "scale": 0.38}},
		{"id": "v_keeper", "name": "Brood Keeper", "underling": true, "hp": 120, "move_speed": 200, "attack_range": 170, "attack": bite,
			"picture": {"image": "res://assets/monsters/sylvana/petal_assassin.png", "scale": 0.4}},
	])
	MonsterDB._reset()
	MonsterDB._parse(md)
	MonsterDB._loaded = true
	var zh := Translation.new()
	zh.locale = "zh_CN"
	for pair: Array in [["Hatchling", "幼崽"], ["Brood Keeper", "守巢者"], ["Herder", "牧兽者"], ["Drone", "傀儡虫"]]:
		zh.add_message(pair[0], pair[1])
	TranslationServer.add_translation(zh)
	return zh

## 84 那一组的一个场景: 单房间、剑士。play = 真正玩的时候的样子(没有说明面板; 右上角的状态面板照旧)
func _underling_scene(play: bool) -> Node2D:
	Game.dev_mode = not play
	var main := await _spawn_single()
	_game(main).player.hp_regen = 0.0   # 84c 里挨了小弟一下, 看得出生命值少了一截
	main.get_node("Battle").debug_draw = false
	await _step(2)
	return main

## 84 那一组的主人: 一只 Herder 摆在 local、朝 facing(1 右 / -1 左), 当它是这个房间刷出来的(手摆的不登记, 状态面板的怪物数就数不到它)
func _underling_lord(main: Node2D, local: Vector2, facing: int) -> Monster:
	var lord := _spawn_monster_at(main, "v_herder", local, 600)
	var room: Room = _dungeon(main).room
	room.monsters.append(lord)
	room.pack_of.append(-1)
	lord.facing = facing
	return lord

## 正在淡出的小弟停在半透明(淡出按物理帧走, 见 Summoned._physics_process): 关掉它的物理帧, 定成 alpha
func _hold_fading(u: Underling, alpha: float) -> void:
	u.set_physics_process(false)
	u.visual.modulate.a = alpha

## 84 ~ 84h. 怪物的技能召小弟(任务 72)。只重拍这一组的时候在命令后面加 -- --part=underlings。每张说的是什么见入口 tests/capture.gd 的文件头。
func _capture_underlings() -> void:
	var zh := _underling_tables()
	var lethal := AttackDef.make({"damage": 9999, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var main: Node2D = await _underling_scene(false)
	var player: Player = _game(main).player
	var room: Room = _dungeon(main).room

	# 84. Herder 刚召出三只小弟(面板开着 = 开发时的样子): 两只站在它身后(左边)一排、一只在另一侧, 都朝着人物; 右上角状态面板的怪物数是 4
	await _cast_park(player, Vector2(700.0, 572.0))
	var lord := _underling_lord(main, Vector2(400.0, 520.0), 1)
	for i in 3:
		lord._release(lord.skills[0])
	var pack := lord.underlings_of("v_hatchling")
	_underling_hold(pack)
	_hold_still(main)
	await _mouse_away()
	await _shot("84_underling_pack")

	# 84b. 近看(放大 2 倍): 鼠标停在一只小弟身上——头顶挂着它的等级和名字、一层血条(和普通怪一样, 平时不显示); 精英 / Boss 的大血条不跟它
	var u: Underling = pack[1]
	Input.warp_mouse(_to_window(u.global_position + Vector2(30.0, -40.0)))   # 停在它身上、别碰到主人(主人挨得近, 停在中间两个都算)
	await _step(6)
	await _shot_zoom("84b_underling_tag_zoom", Rect2(230.0, 300.0, 430.0, 300.0), 2)
	await _mouse_away()
	await _drop(main)

	# 84c 起: 真正玩的时候的样子(没有说明面板; 状态面板开着)
	main = await _underling_scene(true)
	player = _game(main).player
	room = _dungeon(main).room

	# 84c. 小弟扑上来咬人物: 一只贴着人物、咬中了(人物头顶红色的伤害数字), 另外两只在半路上, 主人站在后头
	lord = _underling_lord(main, Vector2(980.0, 520.0), -1)
	for i in 3:
		lord._release(lord.skills[0])
	pack = lord.underlings_of("v_hatchling")
	_underling_hold(pack)
	await _cast_park(player, Vector2(300.0, 480.0))
	pack[0].global_position = player.global_position + Vector2(110.0, 6.0)
	pack[1].global_position = Vector2(560.0, 440.0)
	pack[2].global_position = Vector2(760.0, 540.0)
	for s in pack:
		s.facing = -1
	var hp0 := player.hp
	pack[0].start_attack(pack[0].attack)
	await _until(func() -> bool: return player.hp < hp0, 40)
	await _step(5)
	await _mouse_away()
	await _shot("84c_underling_fight")
	await _until(func() -> bool: return player.state == Entity.State.IDLE, 120)
	await _step(80)   # 伤害数字落掉

	# 84d. 到时间了: 半路上那只小弟淡出(半透明; 不算被打死——头顶不挂信息、什么都不掉), 别的照旧; 怪物数是 3
	pack[1].life = 0.05
	await _step(4)
	_hold_fading(pack[1], 0.45)
	await _shot("84d_underling_fading")
	await _drop(main)

	# 84e. 主人被打死了(尸体留着): 没写 stay 的两只跟着淡出(半透明, 不算被打死、什么都不掉), 写了 stay 的 Brood Keeper 留着; 怪物数是 1
	main = await _underling_scene(true)
	player = _game(main).player
	room = _dungeon(main).room
	await _cast_park(player, Vector2(180.0, 570.0))
	lord = _underling_lord(main, Vector2(450.0, 520.0), -1)
	lord.auto_free_on_death = false
	for i in 2:
		lord._release(lord.skills[0])
	lord._release(lord.skills[1])
	pack = lord.underlings_of("v_hatchling")
	var keeper: Underling = lord.underlings_of("v_keeper")[0]
	_underling_hold(pack)
	_underling_hold([keeper])
	lord.take_hit(player, Hitbox.new(player, lethal))
	await _step(4)
	for s in pack:
		_hold_fading(s, 0.45)
	await _step(50)   # 主人倒下(一张图的画面按物理帧走), 白光退掉
	lord.anim.pause()
	await _mouse_away()
	await _shot("84e_underling_master_dies")
	await _drop(main)

	# 84f. 两间房的地牢(右边是 Boss 房, 里面原有三只 Drone): 原来的怪都死了(尸体留着)、召小弟的主人也死了, 门还锁着——
	#      两只写了 stay 的小弟还活着, 要打死它们房间才算清
	main = await _spawn()
	Game.dev_mode = false
	var two := GameData.DungeonDef.new("capture", "Capture", 1, 2)
	two.boss = "v_drone"   # 头目 + 两只跟班: 都是这个房间自己的怪(不给经验、不掉东西)
	two.boss_minions = [GameData.SpawnDef.new(), GameData.SpawnDef.new()]
	for minion: GameData.SpawnDef in two.boss_minions:
		minion.id = "v_drone"
	await _enter_dungeon(main, two, DungeonLayout.from_cells([Vector2i.ZERO, Vector2i.RIGHT], Vector2i.ZERO, Vector2i.RIGHT))
	main.get_node("Battle").debug_draw = false
	var d := _dungeon(main)
	d.jump_to(Vector2i.RIGHT)
	room = d.room
	for m in room.monsters:
		m.auto_free_on_death = false
	_kill_all(main)   # 原来的怪死在这一帧里; 赶在房间数怪之前(下一帧)把会召的摆进去
	player = _game(main).player
	player.hp_regen = 0.0
	lord = _underling_lord(main, Vector2(700.0, 520.0), -1)
	lord.auto_free_on_death = false
	for i in 2:
		lord._release(lord.skills[1])
	var guards := lord.underlings_of("v_keeper")
	_underling_hold(guards)
	lord.take_hit(player, Hitbox.new(player, lethal))
	await _step(50)
	lord.anim.pause()
	await _mouse_away()
	await _shot("84f_underling_room_locked")
	await _drop(main)

	# 84g. 首领召出一窝(这里拿 Herder 当 Boss; 真正玩的时候的样子): 六只小弟围着它, 底下挂着 Boss 的大血条, 状态面板的怪物数是 7
	main = await _underling_scene(true)
	player = _game(main).player
	room = _dungeon(main).room
	await _cast_park(player, Vector2(900.0, 520.0))
	var boss := _spawn_monster_at(main, "v_herder", Vector2(400.0, 470.0), 5000)
	boss.rank = Monster.Rank.BOSS
	room.monsters.append(boss)
	room.pack_of.append(-1)
	boss.facing = 1
	for i in 6:
		boss._release(boss.skills[2])
	var nest := boss.underlings_of("v_hatchling")
	_underling_hold(nest)
	_hold_still(main)
	await _mouse_away()
	await _shot("84g_underling_boss")

	# 84h. 中文的近看(放大 2 倍): 鼠标停在一只小弟身上——Lv.1  幼崽
	I18n.set_locale("zh_CN")
	u = nest[0]
	Input.warp_mouse(_to_window(u.global_position + Vector2(0.0, -50.0)))
	await _step(6)
	await _shot_zoom("84h_underling_tag_zoom_zh", Rect2(190.0, 190.0, 420.0, 400.0), 2)
	await _mouse_away()
	await _drop(main)
	I18n.set_locale("en")
	TranslationServer.remove_translation(zh)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	Game.dev_mode = true
	await _step(2)
