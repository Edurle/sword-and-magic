extends "res://tests/capture_base.gd"
## 截图的一组: still。只拍这一组: 命令后面加 -- --part=still
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 88 那一组的一个场景: 单房间、人物站在 STILL_P(场地纵深的正中、横向偏左: 右边留出一只怪; 真正玩的时候右上角的状态面板从 x = 667 起,
## 怪和它头顶的信息要躲开它)。
## play = 真正玩的时候的样子(没有说明面板; 右上角的状态面板照旧); debug = 开着调试绘制(受击框是黄绿色的框、受击圆是白圈), 三块面板收起来
## (悬空的怪受击框的顶在离地 245, 站在纵深的正中就探进左边的说明面板和右上角的状态面板后面, 同 86 那一组)
const STILL_P := Vector2(260.0, 480.0)

## 88 那一组的表(任务 76; 只在内存里, 拍完读回真的): 怪物表加两种探针, 都拿捕人藤的图(motion = plant, 扎在地上的样子)——
## Rooted 不走(ai.walk = false)、Creeper 会走(对照)。毒粉蝶是真的那一行(悬 110)。返回给中文那张用的翻译(拍完摘掉)
func _still_tables() -> Translation:
	MonsterDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	var md: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	var vine := func(walks: bool) -> Dictionary:
		var row := {"id": "v_creeper" if walks else "v_rooted", "name": "Creeper" if walks else "Rooted", "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 200,
			"picture": {"image": "res://assets/monsters/sylvana/snare_vine.png", "scale": 0.5, "motion": "plant"},
			"attack": {"active_from": 0.2, "active_to": 0.3, "duration": 0.6, "box": [0, 0, 160, 120], "damage": 4, "knockback": 0}}
		if not walks:
			row["ai"] = {"walk": false}
		return row
	md["monsters"].append_array([vine.call(false), vine.call(true)])
	MonsterDB._reset()
	MonsterDB._parse(md)
	MonsterDB._loaded = true
	var zh := Translation.new()
	zh.locale = "zh_CN"
	for pair in [["Rooted", "不走的"], ["Creeper", "会走的"]]:
		zh.add_message(pair[0], pair[1])
	TranslationServer.add_translation(zh)
	return zh

func _still_scene(play: bool, debug: bool) -> Node2D:
	Game.dev_mode = not play
	var main := await _spawn_single()
	var player := _game(main).player
	await _cast_park(player, STILL_P)
	player.facing = 1
	player.hp_regen = 0.0
	main.get_node("Battle").debug_draw = debug
	if debug:
		main.get_node("HUD").set_panels_hidden(true)
	_pin_random(760176)   # 定住随机数: 这几张几遍拍得一样
	await _step(2)
	return main

## 88 那一组打的两下(直接 take_hit): 不挑飞、躺 4 秒的打倒 / 挑到半空(落地躺 0.8 秒)
func _still_knock(launch: float) -> AttackDef:
	return AttackDef.make({"damage": 3, "launch": launch, "down": 0.8 if launch > 0.0 else 4.0, "stun": 0.2, "knockback": 0.0, "hitstop": 0.0})

## 88 那一组扫脚边的那一招(人物直接 start_attack): 0 ~ 60 高, 悬着的怪够不着、躺在地上的够得着
func _still_sweep() -> AttackDef:
	return AttackDef.make({"box": Rect2(0.0, 0.0, 340.0, 60.0), "active_from": 0.05, "active_to": 0.15, "duration": 0.3, "damage": 7, "knockback": 0.0, "launch": 0.0, "down": 0.0, "hitstop": 0.0, "stun": 0.0})

## 88 ~ 88i. 一张图的怪物的两条规则(任务 76): 悬空的怪被打倒 / 死了掉到地上、不走的怪。只重拍这一组的时候在命令后面加 -- --part=still。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_still() -> void:
	var zh := _still_tables()
	# 鼠标挪到屏幕最底下(同 86 / 87 那两组): 鼠标停在怪的包围盒里它的名字会冒出来, 看运气
	Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
	await _step(4)
	var near := Rect2(STILL_P.x - 10.0, STILL_P.y - 300.0, 420.0, 340.0)   # 近看的那一块: 人物右边那只怪 + 它脚下的地

	# 88. 毒粉蝶悬在半空(调试绘制开着, 三块面板收起来): 黄绿色的框 = 受击框, 悬在离地 110 ~ 245; 白圈(受击圆)/ 影子在脚底
	var main: Node2D = await _still_scene(false, true)
	var player: Player = _game(main).player
	var moth := _spawn_monster_at(main, "spore_moth", STILL_P + Vector2(200.0, 0.0), 500)
	await _step(3)
	await _shot("88_flyer_hovering")
	# 88b. 打倒了(不挑飞), 掉到一半(近看放大 2 倍): 姿势转到一半、画面离地还有一截; 受击框已经从地面盖到悬空时的上沿
	moth.take_hit(player, Hitbox.new(player, _still_knock(0.0)))
	await _step(10)
	await _shot_zoom("88b_flyer_dropping_zoom", near, 2)
	# 88c. 躺在地上(近看放大 2 倍): 画面躺在地面上(底角不沉到地面以下), 受击框从地面到 245——悬着时够得着它的照旧, 只扫脚边的矮招也够得着了
	await _step(32)
	await _shot_zoom("88c_flyer_down_zoom", near, 2)
	await _drop(main)

	# 88d. 真正玩的时候的样子(没有说明面板、不开调试绘制): 躺在地上的毒粉蝶挨了人物扫脚边的一下(悬着的时候这一下从它底下过去)
	main = await _still_scene(true, false)
	player = _game(main).player
	moth = _spawn_monster_at(main, "spore_moth", STILL_P + Vector2(200.0, 0.0), 500)
	await _step(3)
	moth.take_hit(player, Hitbox.new(player, _still_knock(0.0)))
	await _step(42)
	var hits: Array = []
	main.get_node("Battle").hit_landed.connect(func(_a: Entity, t: Entity, _h: Hitbox, _n: int) -> void: hits.append(t))
	player.start_attack(_still_sweep())
	await _until(func() -> bool: return hits.size() > 0, 30)
	await _step(3)
	await _shot("88d_flyer_down_sweep_play")
	await _drop(main)

	# 88e. 被挑飞(调试绘制开着, 三块面板收起来): 在半空翻滚着的时候就不悬了——挑上去 24 帧(还在半空), 画面离脚底的高度就是身子被挑起来的高度,
	#      受击框贴着画面; 白圈 / 影子照旧在脚底
	main = await _still_scene(false, true)
	player = _game(main).player
	moth = _spawn_monster_at(main, "spore_moth", STILL_P + Vector2(200.0, 0.0), 500)
	await _step(3)
	moth.take_hit(player, Hitbox.new(player, _still_knock(1646.0)))
	await _step(24)
	await _shot("88e_flyer_thrown")
	await _drop(main)

	# 88f. 死了也掉在地上(真正玩的时候的样子, 近看放大 2 倍): 死亡动作走完了, 画面躺在地上(它掉的金币在旁边); 人物先站到场地最左边
	main = await _still_scene(true, false)
	player = _game(main).player
	moth = _spawn_monster_at(main, "spore_moth", STILL_P + Vector2(200.0, 0.0), 500)
	await _cast_park(player, Vector2(130.0, 480.0))   # 人物站远一点: 它掉的金币不在脚边, 头顶不冒 X 的键帽
	moth.die()
	await _step(40)
	await _shot_zoom("88f_flyer_dead_play_zoom", near, 2)
	await _drop(main)

	# 88g. 不走的怪(调试绘制开着, 三块面板收起来): 右下那只(Rooted, 探针)站在刷出来的地方不动、朝着人物, 没有站位的蓝圆;
	#      会走的同一张图(Creeper)从右上过来, 贴着人物的行站定
	main = await _still_scene(false, true)
	player = _game(main).player
	player.max_hp = 5000
	player.hp = 5000
	var rooted := _ai_spawn(main, "v_rooted", STILL_P + Vector2(300.0, 60.0))
	var creeper := _ai_spawn(main, "v_creeper", STILL_P + Vector2(300.0, -110.0))
	await _ai_settled(creeper)
	await _step(3)
	await _shot("88g_rooted_plant")
	await _drop(main)

	# 88h. 真正玩的时候的样子: 人物站进它的招够得着的地方(它的左上: 横向 150、纵深 60), 它站在原地抽过来
	main = await _still_scene(true, false)
	player = _game(main).player
	player.max_hp = 5000
	player.hp = 5000
	rooted = _ai_spawn(main, "v_rooted", STILL_P + Vector2(300.0, 60.0))
	await _step(2)
	_ai_park(player, STILL_P + Vector2(150.0, 0.0))
	rooted._cooldown = 0.0
	var lashing := await _until(func() -> bool: return rooted.state == Entity.State.ATTACK and rooted.attack_time >= 0.4, 30)
	if not lashing:
		print("88h: 没等到它出手 ", rooted.global_position, " ", rooted.state)
	await _step(3)
	await _shot("88h_rooted_plant_play")
	# 88i. 中文的它
	I18n.set_locale("zh_CN")
	await _step(6)
	await _shot("88i_rooted_plant_play_zh")
	I18n.set_locale("en")
	await _drop(main)

	TranslationServer.remove_translation(zh)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	Game.dev_mode = true
	await _step(2)
