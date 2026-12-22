extends "res://tests/capture_base.gd"
## 截图的一组: ai。只拍这一组: 命令后面加 -- --part=ai
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 86 那一组的一个场景: 单房间、剑士站在 AI_P(偏左、场地纵深的正中——右边留出两个站位的宽度还躲得开右上角的状态面板)。
## play = 真正玩的时候的样子(没有说明面板; 右上角的状态面板照旧); debug = 开着调试绘制(受击圆 / 判定在地上的范围 / 站位的蓝线和蓝圆),
## 开着调试绘制的几张三块面板都收起来(个头大的怪站在上面那一排, 头都藏在面板后面)
const AI_P := Vector2(380.0, 464.0)

## 86 那一组用的表(探针, 只在内存里; 在真的那一份上加七种, 拍完读回真的): 都拿一张图的怪物当画面, 走位的规矩用真表顶层的 ai 块
## (排离人物的行 56、上下各两排、包抄开着、远程怪斜着退)——近身的四种(Grunt 孢子小妖: 第一个到的, 贴着人物的行; Stalker 花灵刺客、Hawk 风鹰、Wisp 花粉精:
## 后来的, 各站一个站位; 另有 Toad 沼泽蟾蜍, 和小兵一样是近身的)、远程的 Archer(毒粉蝶: keep_distance 300, 只有飞行物 Bolt)、招窄的 Fencer(沼泽蟾蜍: 普攻在地上的范围纵深只有 +-8, 站在排上够不着,
## 出得了手才凑回人物的行上)。真的怪物表里没有专门为走位写的怪(站位是所有怪共用的规矩)。
## 返回给中文那几张用的翻译(探针的名字翻译表里没有, 临时挂上; 拍完摘掉)
func _ai_tables() -> Translation:
	MonsterDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	var md: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	var slash := {"active_from": 0.15, "active_to": 0.25, "box": [0, 0, 160, 80], "damage": 4, "knockback": 0}
	var pic := func(name: String, extra := {}) -> Dictionary:
		var d := {"image": "res://assets/monsters/sylvana/%s.png" % name, "scale": 0.5}
		d.merge(extra)
		return d
	var melee := func(id: String, name: String, picture: Dictionary) -> Dictionary:
		return {"id": id, "name": name, "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 220, "attack": slash.duplicate(true), "picture": picture}
	md["monsters"].append_array([
		melee.call("v_grunt", "Grunt", pic.call("sporeling")),
		melee.call("v_stalker", "Stalker", pic.call("petal_assassin")),
		melee.call("v_hawk", "Hawk", pic.call("wind_hawk", {"motion": "fly", "lift": 130})),
		melee.call("v_wisp", "Wisp", pic.call("pollen_wisp", {"motion": "fly", "lift": 110})),
		melee.call("v_toad", "Toad", pic.call("marsh_toad")),
		{"id": "v_archer", "name": "Archer", "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 300, "keep_distance": 300, "picture": pic.call("spore_moth", {"motion": "fly", "lift": 110}),
			"skills": [{"name": "Bolt", "cooldown": 5, "range": [0, 900], "weight": 5, "hits": [{"kind": "shot", "from": 0.1, "speed": 600, "range": 900, "box": [0, 0, 50, 60], "damage": 3}]}]},
		{"id": "v_fencer", "name": "Fencer", "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 220, "picture": pic.call("marsh_toad"),
			"attack": {"active_from": 0.15, "active_to": 0.25, "box": [0, 0, 160, 80], "area": {"rect": [0, -4, 160, 8]}, "damage": 4, "knockback": 0}}])
	MonsterDB._reset()
	MonsterDB._parse(md)
	MonsterDB._loaded = true
	var zh := Translation.new()
	zh.locale = "zh_CN"
	for pair in [["Stalker", "潜行者"], ["Grunt", "小兵"], ["Archer", "射手"], ["Fencer", "剑客"], ["Hawk", "风鹰"], ["Wisp", "花粉精"], ["Toad", "沼泽蟾蜍"]]:
		zh.add_message(pair[0], pair[1])
	TranslationServer.add_translation(zh)
	return zh

func _ai_scene(play: bool, debug: bool) -> Node2D:
	Game.dev_mode = not play
	var main := await _spawn_single()
	var player := _game(main).player
	await _cast_park(player, AI_P)
	player.hp_regen = 0.0
	main.get_node("Battle").debug_draw = debug
	if debug:
		main.get_node("HUD").set_panels_hidden(true)
	return main

## 86 那一组的阵形: 五只近身怪都从右边一只一只地来(等上一只站定了再放), 站定之后各自把名字叫出来——第一只贴着人物的行,
## 后来的两侧均衡: 左上(花灵刺客)/ 右上(沼泽蟾蜍)/ 左下(花粉精), 最后一只去右边第二排的上面(风鹰)。
## 头一排的上下两个挑离自己近的(按放进来的纵深), 所以花灵刺客放在人物行的上面一点: 个子小的花粉精排在前面这一排才不被它挡着; 会飞的风鹰排在后排也不挡着前排
func _ai_formation(main: Node2D) -> Array[Monster]:
	var pack: Array[Monster] = []
	var ids := ["v_grunt", "v_stalker", "v_toad", "v_wisp", "v_hawk"]
	var spots := [Vector2(360.0, 100.0), Vector2(410.0, -16.0), Vector2(360.0, -16.0), Vector2(420.0, -16.0), Vector2(480.0, -16.0)]
	for i in ids.size():
		var m := _ai_spawn(main, ids[i], AI_P + (spots[i] as Vector2))
		pack.append(m)
		await _ai_settled(m)
	for m in pack:
		m.tag.poke()   # 普通怪的名字平时不显示(打了才出来几秒): 这里都叫出来
	await _step(1)
	return pack

## 86 ~ 86k. 怪物的走位 / 站位(任务 74)。只重拍这一组的时候在命令后面加 -- --part=ai(这一组和 monsters 一样用真的刷怪表: 86k 拍的是游戏自己刷出来的怪)。每张说的是什么见入口 tests/capture.gd 的文件头。
func _capture_ai() -> void:
	var zh := _ai_tables()
	var p := AI_P
	# 鼠标挪到屏幕最底下(生命值 / 法力值条那一带, 没有怪): 鼠标停在怪的包围盒(放宽 22)里它的名字就冒出来——窗口正中(640, 360)正好在 86e 那只小兵的边上,
	# 引擎还没收到过鼠标事件之前算不算悬停看运气(同一棵树两遍拍得不一样)
	Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
	await _step(4)

	# 86. 站位(调试绘制开着、三块面板收起来): 五只近身怪都从右边来——第一只贴着人物的行(它的招够得着就不再往前凑, 停在人物的行下面 60 多),
	#      后来的两侧均衡: 左上 / 右上 / 左下, 最后一只去右边第二排的上面(这一侧头一排的下面那个离贴着人物行的那只只有几像素, 算挤; 远一排的上 / 下两个里挑离它远的);
	#      偏掉的站位离人物的行各 56 / 112, 横向站在自己攻击距离的 7 成半 = 165; 每个站位点上有一个蓝圆(都站在点上), 白色的圆是受击圆
	var main: Node2D = await _ai_scene(false, true)
	var player: Player = _game(main).player
	await _ai_formation(main)
	await _shot("86_ai_posts")

	# 86b. 近看(放大 2 倍): 人物和左边那一侧的两个站位——人物的行上面 56 一个(花灵刺客)、下面 56 一个(花粉精); 蓝圆是站位点, 白圆是受击圆, 青框是包围盒
	await _shot_zoom("86b_ai_posts_zoom", Rect2(100.0, 150.0, 440.0, 450.0), 2)
	await _drop(main)

	# 86c. 真正玩的时候的样子(没有说明面板、不开调试绘制; 状态面板开着): 同样五只站定——背后(左边)两只、右边三只, 没有两只站在同一行上
	main = await _ai_scene(true, false)
	player = _game(main).player
	await _ai_formation(main)
	await _shot("86c_ai_posts_play")

	# 86d. 中文的它
	I18n.set_locale("zh_CN")
	await _step(6)
	await _shot("86d_ai_posts_play_zh")
	I18n.set_locale("en")
	await _drop(main)

	# 86e. 绕后的路上(调试绘制开着): 第一只贴着人物的行站着; 第二只(花粉精, 个子小, 不挡着人物)从右边来, 先换到人物行下面 56 的那一排(横向一步不动),
	#      再沿着这一排往左、从人物身边绕过去。拍的是它走到人物正下方的那一刻(蓝线连到左边那个还没到的站位点)
	main = await _ai_scene(false, true)
	player = _game(main).player
	var first := _ai_spawn(main, "v_grunt", p + Vector2(360.0, 100.0))
	await _ai_settled(first)
	var flanker := _ai_spawn(main, "v_wisp", p + Vector2(410.0, 16.0))
	await _until(func() -> bool: return absf(flanker.global_position.x - p.x) <= 4.01, 320)
	flanker.set_physics_process(false)   # 姿势和动作停在这一刻
	flanker.tag.poke()
	await _step(1)
	await _shot("86e_ai_flank_way")
	await _drop(main)

	# 86f. 远程怪斜着退(调试绘制开着): Archer(毒粉蝶)本来和人物同一行、离人物 300; 人物贴到 100 以内、只在横向上追(一直在原来那一行)——
	#      它横向 + 纵深一起让(往下面让: 下面的纵深空得多), 让到自己的飞行物只差一点够不着人物为止(离人物的行 65), 之后只横向退。拍的是退开 26 帧的时候
	main = await _ai_scene(false, true)
	player = _game(main).player
	var archer := _ai_spawn(main, "v_archer", p + Vector2(300.0, 0.0))
	await _ai_settled(archer)
	for i in 26:
		_ai_park(player, Vector2(archer.global_position.x - 100.0, p.y))
		await _step(1)
	archer.tag.poke()
	await _step(1)
	await _shot("86f_ai_ranger_retreat")
	await _drop(main)

	# 86g. 被逼到角上: 人物一路贴着它追(横向和纵深都跟), 它斜着退到地面的下沿, 贴着下沿只横向退, 到了右下角被墙挡住就顺着墙往上让——
	#      人物跟着走到角上那一行就停住不再跟纵深(每帧都摆在它的行上就看不出它往上让了), 拍的是它贴着右墙让出小半格的时候
	main = await _ai_scene(false, true)
	player = _game(main).player
	archer = _ai_spawn(main, "v_archer", p + Vector2(300.0, 0.0))
	await _ai_settled(archer)
	var corner_y := 0.0   # 人物把它逼到角上的那一行
	var climbing := false
	for i in 600:
		_ai_park(player, Vector2(archer.global_position.x - 100.0, corner_y) if climbing else archer.global_position + Vector2(-100.0, 0.0))
		await _step(1)
		if not climbing:
			if archer._cornered and archer.velocity.y < -1.0:
				climbing = true
				corner_y = player.global_position.y
		elif archer.global_position.y < corner_y - 56.0 or archer.velocity.y > -1.0:
			break
	if not climbing:
		print("86g: 没等到贴着右墙往上让 ", archer.global_position, " ", archer.velocity)
	archer.tag.poke()
	archer.set_physics_process(false)   # 姿势和动作停在这一刻
	await _step(1)
	await _shot("86g_ai_ranger_corner")
	await _drop(main)

	# 86h. 招窄的(Fencer 沼泽蟾蜍: 普攻在地上的范围纵深只有 +-8): 和上面一样从右边来, 绕到左边、站到人物行下面 56 的那一排上——够不着人物, 出不了手,
	#      就站在排上等(两次出手的间隔没到)。近看(放大 2 倍): 蓝圆是它的站位点(它站在上面)
	main = await _ai_scene(false, true)
	player = _game(main).player
	first = _ai_spawn(main, "v_grunt", p + Vector2(360.0, 100.0))
	await _ai_settled(first)
	var fencer := _ai_spawn(main, "v_fencer", p + Vector2(410.0, 16.0))
	var fencer_settled := await _ai_settled(fencer)
	var fencer_post := fencer._post
	fencer.tag.poke()
	await _step(1)
	await _shot_zoom("86h_ai_narrow_wait", Rect2(100.0, 150.0, 440.0, 450.0), 2)
	if not fencer_settled or fencer_post != 3:
		print("86h: 站位 ", fencer_post, " 站定 ", fencer_settled)

	# 86i. 间隔到了: 它离开站位朝人物的行凑过去(只走纵深, 横向一步不动)。拍的是凑到一半
	fencer._cooldown = 0.0
	var closing := await _until(func() -> bool: return absf(fencer.global_position.y - (p.y + 36.0)) <= 4.5, 40)
	if not closing:
		print("86i: 没等到它凑回来 ", fencer.global_position)
	fencer.set_physics_process(false)
	await _step(1)
	await _shot_zoom("86i_ai_narrow_close", Rect2(100.0, 150.0, 440.0, 450.0), 2)

	# 86j. 凑到够得着(离人物的行 36)就出手: 橙色的轮廓是它这一招在地上的范围(薄薄一条), 碰到人物的受击圆(白)
	fencer.set_physics_process(true)
	var struck := await _until(func() -> bool: return fencer.state == Entity.State.ATTACK and fencer.attack_time >= 0.15, 60)
	if not struck:
		print("86j: 没等到它出手 ", fencer.global_position, " ", fencer.state)
	await _step(3)
	await _shot_zoom("86j_ai_narrow_strike", Rect2(100.0, 150.0, 440.0, 450.0), 2)
	await _drop(main)

	# 86k. 真的刷怪表: 孢子温室的第一个普通房间里游戏自己刷出来的怪, 人物站到这块场地的正中——它们各站各的站位围着人物(只走位不出手); 站位只有 9 个(人物的行 + 8 个偏掉的),
	#      这个房间刷到 12 只, 多出来的照老规矩贴着人物的行; 真正玩的时候的样子。坐标是这块场地的(房间按格子摆在世界里, 不能直接当屏幕坐标用: 加上房间的位置)
	TranslationServer.remove_translation(zh)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_real_spawns()
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	var trail := WorldDB.dungeon("forest_trail")
	main = await _spawn()
	var d := await _enter_dungeon(main, trail, _layout(trail))
	main.get_node("HUD").hide_banner()
	d.jump_to(_monster_room(d))
	# 地上的可破坏物先清掉(这一组拍的是走位): 挨着人物的那一个会挡住没占到站位、照老规矩直着朝人物走的怪——撞上去"卡住就绕一下"往哪边绕是随机的, 这一帧就定不下来。
	# 怪也先定住, 等可破坏物没了、人物站好了再走(不然头几帧它们朝着门口的落点走)
	for b in d.room.breakables:
		b.queue_free()
	for m in d.room.monsters:
		m.set_physics_process(false)
	Game.dev_mode = false
	main.get_node("Battle").debug_draw = false
	await _step(4)
	player = _game(main).player
	var at := d.room.global_position + Vector2(d.room.frame().size.x * 0.5, 464.0)
	await _cast_park(player, at)
	player.hp_regen = 0.0
	d.focus_on(at + Vector2(310.0, 0.0))   # 镜头对准人物右边 310: 人物落在屏幕 x = 400(再往左出了镜头的死区它又跟过来), 右边那一列站位上的怪躲得开右上角的状态面板
	for m in d.room.monsters:
		m._cooldown = 99.0
		for i in m._skill_cooldowns.size():
			m._skill_cooldowns[i] = 99.0
		m.set_physics_process(true)
	# 放开了先走一阵再等(它们刚放开的时候都还没动, 一查"都站着"当场就成立——拍到的是刷出来的原样); 之后等它们都站定(速度是零), 最多 600 帧。
	# 出了追击范围的那种不追人、在原地游走(老规矩), 不等它们
	await _step(30)
	var hunting: Array[Monster] = d.room.monsters.filter(func(m: Monster) -> bool: return absf(m.global_position.x - player.global_position.x) <= m.aggro_range)
	var all_still := await _until(func() -> bool: return hunting.all(func(m: Monster) -> bool: return m.velocity == Vector2.ZERO), 600)
	if not all_still:
		print("86k: 没都站定 ", hunting.map(func(m: Monster) -> String: return "%s %s post %d %s" % [m.def.id, m.global_position - d.room.global_position, m._post, m.velocity]))
	for m in d.room.monsters:
		m.tag.poke()   # 普通怪的名字平时不显示(打了才出来几秒): 这里都叫出来
	await _step(1)
	await _shot("86k_ai_real_room")
	await _drop(main)
	Game.dev_mode = true
	await _step(2)
