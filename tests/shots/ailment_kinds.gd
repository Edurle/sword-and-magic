extends "res://tests/capture_base.gd"
## 截图的一组: ailment_kinds。只拍这一组: 命令后面加 -- --part=kinds
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 96 那一组的表(任务 83; 只在内存里, 拍完读回真的): 异常表里的灼烧改成最多叠 3 层(真的表里没有叠层的; 这一组要看图标角上的层数和怪头顶的 x3);
## 技能表加两个探针——Lullaby(睡眠 / 失明 / 石化三段的攻击技能)、Hex Bolt(诅咒 + 破甲 + 霜冻三段)。返回给中文那张用的翻译(拍完摘掉)
func _ailment_kinds_tables() -> Translation:
	AilmentDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	SkillDB.ensure_loaded()
	var ad: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AilmentDB.PATH))
	for a: Dictionary in ad["ailments"]:
		if str(a["id"]) == "burn":
			a["stack"] = 3
	AilmentDB._reset()
	AilmentDB._parse(ad)
	AilmentDB._loaded = true
	var sd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	sd["skills"].append_array([
		{"id": "k_lullaby", "name": "Lullaby", "type": "attack", "icon": "res://assets/icons/skills/flame_slash.png", "pos": [3, 6], "cast": {"anim": "attack", "duration": 1.0},
			"desc": "A probe: sleep, blind and petrify.", "hits": [
				{"from": 0.1, "to": 0.2, "box": [0, 0, 197, 241], "damage": 20, "ailment": {"kind": "sleep", "chance": 50, "time": 2}},
				{"from": 0.3, "to": 0.4, "box": [0, 0, 197, 241], "damage": 10, "ailment": {"kind": "blind", "chance": 60, "time": 4}},
				{"from": 0.5, "to": 0.6, "box": [0, 0, 197, 241], "damage": 10, "ailment": {"kind": "petrify", "chance": 30, "time": 1.5}}]},
		{"id": "k_hex_bolt", "name": "Hex Bolt", "type": "attack", "icon": "res://assets/icons/skills/basic_mastery.png", "pos": [4, 6], "cast": {"anim": "attack", "duration": 1.0},
			"desc": "A probe: a curse, an armor break and a chill.", "hits": [
				{"from": 0.1, "to": 0.2, "box": [0, 0, 197, 241], "damage": 80, "ailment": {"kind": "curse", "chance": 30, "time": 5}},
				{"from": 0.3, "to": 0.4, "box": [0, 0, 197, 241], "damage": 40, "ailment": {"kind": "armor_break", "chance": 40, "time": 3}},
				{"from": 0.5, "to": 0.6, "box": [0, 0, 197, 241], "damage": 40, "ailment": {"kind": "frost", "time": 3}}]},
	])
	SkillDB._reset()
	SkillDB._parse(sd)
	SkillDB._loaded = true
	var zh := Translation.new()
	zh.locale = "zh_CN"
	for pair in [["Lullaby", "催眠曲"], ["Hex Bolt", "诅咒箭"], ["A probe: sleep, blind and petrify.", "探针: 睡眠 / 失明 / 石化。"],
		["A probe: a curse, an armor break and a chill.", "探针: 诅咒 / 破甲 / 霜冻。"]]:
		zh.add_message(pair[0], pair[1])
	TranslationServer.add_translation(zh)
	return zh

## 96 那一组用的剑士(单房间): 10 级, 站在 at 朝右; 说明面板 / 状态面板 / 调试绘制先都开着(这一组要看状态面板里的姿势一行), 要收的镜头自己收(见 _clear_view)。
## 每换一个场景把随机数重新定住(同 80 那一组)
func _kinds_scene(at: Vector2) -> Node2D:
	Game.dev_mode = true
	var main := await _spawn_single()
	seed(8300 + _kinds_scenes)
	_kinds_scenes += 1
	var player := _game(main).player
	player.level = 10
	main.get_node("Battle").debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
	player.global_position = (_game(main).place as Node2D).to_global(at)
	player.facing = 1
	await _step(60)
	return main

## 96 ~ 96l. 异常状态的更多种类和叠加层数(任务 83): 一排带着新种类的怪、人物中睡眠 / 石化 / 混乱 / 失明 / 破甲 + 诅咒、解冻的那一下、提示框里的几行、中文的它、状态条的近看。
## 只重拍这一组的时候在命令后面加 -- --part=kinds。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_ailment_kinds() -> void:
	var zh := _ailment_kinds_tables()
	Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
	await _step(4)
	var lane := 560.0
	var main: Node2D
	var player: Player
	var battle: BattleSpace
	var of := func(kind: String, time: float) -> Dictionary:
		return {"kind": kind, "chance": 100.0, "time": time}

	# 96. 两排怪, 每只带着一种新的异常: 上排睡眠 / 石化 / 混乱 / 失明, 下排诅咒 / 破甲 / 叠了三层的灼烧(名字后面写着 x3)——头顶的状态图标和名字;
	#     睡眠的那只不让名字条出来(名字条正好画在 zzz 的地方, 盖住了), 只看它头顶飘的 zzz; 石化染得重(动画停住)、别种各染自己的颜色
	main = await _kinds_scene(Vector2(130.0, 600.0))
	player = _game(main).player
	await _clear_view(main)
	var spots := [[420.0, 440.0, "sleep"], [660.0, 440.0, "petrify"], [900.0, 440.0, "confuse"], [1140.0, 440.0, "blind"],
		[520.0, 640.0, "curse"], [760.0, 640.0, "armor_break"]]
	for i in spots.size():
		var m := _spawn_monster_at(main, "slime", Vector2(spots[i][0], spots[i][1]), 5000)
		m.hp = 3200
		m.facing = -1
		m.apply_ailment(of.call(spots[i][2], 30.0), player)
		if str(spots[i][2]) != "sleep":
			m.tag.poke()
	await _step(44)
	var burning := _spawn_monster_at(main, "slime", Vector2(1000.0, 640.0), 5000)   # 刚上上去: 不到半个节点, 还没开始跳
	burning.hp = 3200
	burning.facing = -1
	for i in 3:
		burning.apply_ailment({"kind": "burn", "chance": 100.0, "time": 30.0, "damage": 1.0}, player)
	burning.tag.poke()
	await _step(6)
	# 名字和秒数是鼠标停在上面才写出来的: 停在叠层的那只身上, 看它名字后面的 x3
	Input.warp_mouse(_to_window(burning.get_global_transform_with_canvas().origin))
	await _step(6)
	await _shot("96_kinds_monsters_row")
	Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
	await _drop(main)

	# 96b ~ 96f. 人物中了新的几种(右上角状态面板的姿势一行、物品栏上方的状态条): 睡眠(头顶飘 zzz)/ 石化(动画停在这一帧、染得重)/ 混乱(按着右、人往左走)/
	#      失明(画面上盖着遮罩: 身边一圈看得见)/ 破甲 + 诅咒(不减姿势、染最早上的那一种的颜色); 施加的是右边那只史莱姆。
	#      说明面板收掉(真正玩的时候的样子), 睡眠的 zzz 才不被它盖住; 状态面板留着——姿势那一行在它里面
	main = await _kinds_scene(Vector2(420.0, lane))
	Game.dev_mode = false
	player = _game(main).player
	battle = main.get_node("Battle")
	var hexer: Monster = _spawn_monster_at(main, "slime", Vector2(820.0, lane), 5000)
	hexer.facing = -1
	await _step(10)
	player.apply_ailment(of.call("sleep", 30.0), hexer)
	await _step(40)
	await _shot("96b_kinds_player_sleep")
	player.apply_ailment(of.call("petrify", 30.0), hexer)
	await _step(6)
	await _shot("96c_kinds_player_petrified")
	player.apply_ailment(of.call("confuse", 30.0), hexer)
	await _step(4)
	Input.action_press("move_right")
	await _step(14)
	await _shot("96d_kinds_player_confused")
	Input.action_release("move_right")
	player.ailments.clear()
	player._on_ailments_changed()
	player.global_position = (_game(main).place as Node2D).to_global(Vector2(360.0, lane))
	player.facing = 1
	await _step(4)
	player.apply_ailment(of.call("blind", 30.0), hexer)
	await _step(6)
	await _shot("96e_kinds_player_blind")
	player.ailments.clear()
	player._on_ailments_changed()
	player.apply_ailment(of.call("armor_break", 30.0), hexer)
	player.apply_ailment(of.call("curse", 30.0), hexer)
	await _step(40)   # 诅咒的属性变了, 人物重新算能力: 血条跟着上限走的那几帧过去
	await _shot("96f_kinds_player_armor_break_curse")
	await _drop(main)

	# 96g / 96h. 解冻: 冻着的史莱姆(染冰蓝色、动画停住)、人物的火焰斩带着灼烧打在它身上——冰解掉, 剩下的灼烧一次性结算: 飘上来的 Burn 和 -63
	main = await _kinds_scene(Vector2(420.0, lane))
	player = _game(main).player
	battle = main.get_node("Battle")
	var frozen := _spawn_monster_at(main, "slime", Vector2(640.0, lane), 5000)
	frozen.facing = -1
	await _step(6)
	frozen.apply_ailment(of.call("freeze", 30.0), player)
	frozen.tag.poke()
	await _step(10)
	await _shot("96g_kinds_frozen_before_thaw")
	var burn_hit := AttackDef.make({"damage": 10, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 400.0, 240.0),
		"ailment": {"kind": "burn", "chance": 100.0, "time": 3.0, "damage": 20.0}})
	_pin_random(8315)
	battle._resolve([Hitbox.new(player, burn_hit)], player.arena, true)
	await _step(10)
	await _shot("96h_kinds_thaw_burst")
	await _drop(main)

	# 96i / 96j. 技能窗口里的提示框: Hex Bolt(诅咒那一行列着它减的六样、破甲那一行 Defense -70%、霜冻那一行两个减速)、Lullaby(睡眠 / 失明 / 石化三行); 96k 是中文的 Hex Bolt
	main = await _kinds_scene(Vector2(360.0, lane))
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	hexer = _spawn_monster_at(main, "slime", Vector2(820.0, lane), 5000)   # 96l 那一张的施加者
	hexer.facing = -1
	await _step(10)
	await _press("toggle_skills")
	await _step(4)
	skills_ui.reveal("k_hex_bolt")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("k_hex_bolt").get_global_rect().get_center())
	await _step(6)
	await _shot("96i_kinds_hex_bolt_tooltip")
	skills_ui.reveal("k_lullaby")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("k_lullaby").get_global_rect().get_center())
	await _step(6)
	await _shot("96j_kinds_lullaby_tooltip")
	I18n.set_locale("zh_CN")
	await _step(4)
	# 换了语言技能窗口重画一遍, 停在格子上的提示框不一定自己回来(同 80b / 94b / 95b 的拍法): 把鼠标挪开再停回去
	await _mouse_move(OUTSIDE)
	skills_ui.reveal("k_hex_bolt")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("k_hex_bolt").get_global_rect().get_center())
	await _step(6)
	await _shot("96k_kinds_hex_bolt_tooltip_zh")
	I18n.set_locale("en")
	await _step(4)
	await _mouse_move(OUTSIDE)
	await _press("toggle_skills")
	await _step(2)

	# 96l. 状态条的近看(放大 4 倍): 人物身上叠了两层的灼烧(图标左上角写着 2)、破甲、失明
	player = _game(main).player
	for i in 2:
		player.apply_ailment({"kind": "burn", "chance": 100.0, "time": 30.0, "damage": 1.0}, hexer)
	player.apply_ailment(of.call("armor_break", 30.0), hexer)
	player.apply_ailment(of.call("blind", 12.0), hexer)
	await _step(6)
	var strip: Control = skills_ui._buff_strip
	await _shot_zoom("96l_kinds_status_strip_zoom", (strip.get_global_rect() as Rect2).grow(6.0), 4)
	await _drop(main)

	TranslationServer.remove_translation(zh)
	AilmentDB._reset()
	AilmentDB.ensure_loaded()
	SkillDB._reset()
	SkillDB.ensure_loaded()
	Game.dev_mode = true
	await _step(2)
