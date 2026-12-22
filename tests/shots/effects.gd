extends "res://tests/capture_base.gd"
## 截图的一组: effects。只拍这一组: 命令后面加 -- --part=effects
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 89 那一组的一个场景: 单房间、人物站在 FX_P(场地偏左下: 怪从左边来, 人物和它头顶的字躲开左上角的说明面板和右上角的状态面板)、5000 血、朝左。
## play = 真正玩的时候的样子(没有说明面板; 右上角的状态面板照旧); bare = 三块面板整个收起来(近看的那两张)。不开调试绘制(这一组拍的不是一个范围)
const FX_P := Vector2(600.0, 520.0)   # 横向 600: 人物头顶飘的字在左上角说明面板(到 x = 527)和右上角状态面板(从 x = 667 起)之间

## 89 那一组的表(任务 77; 只在内存里, 拍完读回真的): 给真的三招写上 element_effects——blast_beetle 的普攻(火)、lake_wraith 的 Water Bolt(冰)、glow_beetle 的普攻(光);
## 再加三种探针(都抄现成的一行): Shade / Shade Plain = 湖泊幽魂的那一行改成暗属性(真的表里没有暗属性的招), 水弹改叫 Shadow Bolt、去掉它自己的减速——
## Shade 写了开关、Shade Plain 没写(穿透魔法护盾那两张的对照); Dim Beetle = 荧光虫的那一行, Glow Dart(光 + 段上写着眩晕)写了开关、段上的眩晕改成 0%(同一种的不再掷)
func _effects_tables() -> void:
	MonsterDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	var wraith: Dictionary = {}
	var glow: Dictionary = {}
	for m in data["monsters"]:
		if m["id"] == "blast_beetle":
			m["attack"]["element_effects"] = true
		elif m["id"] == "lake_wraith":
			m["skills"][0]["element_effects"] = true
			wraith = m
		elif m["id"] == "glow_beetle":
			m["attack"]["element_effects"] = true
			glow = m
	var shades: Array = []
	for flagged: bool in [false, true]:
		var shade: Dictionary = wraith.duplicate(true)
		var bolt: Dictionary = wraith["skills"][0].duplicate(true)
		bolt["name"] = "Shadow Bolt"
		bolt["element"] = "dark"
		bolt["fx"] = {"color": "#b39ddb", "size": 0.9}
		bolt["hits"][0].erase("debuff")
		bolt.erase("element_effects")   # 抄来的这一招已经带着上面给真的幽魂写的开关: 没写开关的那只要擦掉
		if flagged:
			bolt["element_effects"] = true
		shade["id"] = "v_shade" if flagged else "v_shade_plain"
		shade["name"] = "Shade" if flagged else "Shade Plain"
		shade["skills"] = [bolt]
		shades.append(shade)
	var dim: Dictionary = glow.duplicate(true)
	dim["id"] = "v_dim"
	dim["name"] = "Dim Beetle"
	dim["skills"][0]["name"] = "Dim Dart"
	dim["skills"][0]["element_effects"] = true
	dim["skills"][0]["hits"][0]["ailment"]["chance"] = 0
	data["monsters"].append_array(shades + [dim])
	MonsterDB._reset()
	MonsterDB._parse(data)
	MonsterDB._loaded = true

func _effects_scene(play: bool, bare: bool) -> Node2D:
	Game.dev_mode = not play
	var main := await _spawn_single()
	var player := _game(main).player
	await _cast_park(player, FX_P)
	player.facing = -1
	player.max_hp = 5000
	player.hp = 5000
	main.get_node("Battle").debug_draw = false
	if bare:
		main.get_node("HUD").set_panels_hidden(true)
	_pin_random(770176)   # 定住随机数: 这几张几遍拍得一样
	await _step(2)
	return main

## 89 ~ 89i. 怪物的招自带属性的附加效果(任务 77): 怪的招写了 element_effects 的, 打中人物掷这种属性的那一块——火灼烧 / 冰霜冻和冻结 / 光眩晕 / 暗穿透魔法护盾;
## 段上自己写了同一种异常状态的不再掷。只重拍这一组的时候在命令后面加 -- --part=effects。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_effects() -> void:
	CharacterDB.ensure_loaded()   # 只拍这一段的时候人物表还没读过: 记下的要是真的那一份
	var kept: Dictionary = CharacterDB._element_effects.duplicate(true)
	_effects_tables()
	# 鼠标挪到屏幕最底下(同 86 ~ 88 那几组): 鼠标停在怪的包围盒里它的名字会冒出来, 看运气
	Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
	await _step(4)
	var near := Rect2(FX_P.x - 170.0, FX_P.y - 430.0, 400.0, 460.0)   # 近看的那一块: 人物 + 头顶的字(名字飘上去还有一截)
	_force_effect(AttackDef.Element.FIRE, "burn", 100.0)
	_force_effect(AttackDef.Element.ICE, "frost", 100.0)
	_force_effect(AttackDef.Element.ICE, "freeze", 0.0)
	_force_effect(AttackDef.Element.LIGHT, "stun", 100.0)
	CharacterDB._element_effects["dark"]["pierce"] = 100.0
	var struck := [false]   # 这一场里"灼烧掉了一跳" / "打中了人物": 信号把它置起来
	var on_tick := func(_t: Entity, _k: String, _s: Entity, _n: int) -> void: struck[0] = true
	var on_hit := func(_a: Entity, t: Entity, _h: Hitbox, _n: int) -> void: struck[0] = struck[0] or (t is Player)
	var main: Node2D
	var player: Player
	var battle: BattleSpace
	var foe: Monster

	# 89. 火(说明面板开着 = 开发时的样子): 爆炸甲虫(探针给普攻写了开关)扑上来一下——人物被灼烧: 头顶飘 Burn 和掉了一跳的数字、身上染灼烧的颜色、状态条上灼烧的图标
	main = await _effects_scene(false, false)
	player = _game(main).player
	battle = main.get_node("Battle")
	struck[0] = false
	battle.ailment_ticked.connect(on_tick)
	foe = _spawn_monster_at(main, "blast_beetle", FX_P + Vector2(-160.0, 0.0), 500)
	foe.facing = 1
	foe.start_attack(foe.attack)
	if not await _until(func() -> bool: return struck[0], 80):
		print("89: 没等到灼烧掉一跳 ", player.ailments.keys())
	await _step(3)
	await _shot("89_fire_burn")
	battle.ailment_ticked.disconnect(on_tick)
	await _drop(main)

	# 89b. 近看(放大 2 倍, 三块面板收起来): 身上染着灼烧的颜色, 头顶 Burn 和刚掉的一跳
	main = await _effects_scene(false, true)
	player = _game(main).player
	battle = main.get_node("Battle")
	struck[0] = false
	battle.ailment_ticked.connect(on_tick)
	foe = _spawn_monster_at(main, "blast_beetle", FX_P + Vector2(-160.0, 0.0), 500)
	foe.facing = 1
	foe.start_attack(foe.attack)
	if not await _until(func() -> bool: return struck[0], 80):
		print("89b: 没等到灼烧掉一跳 ", player.ailments.keys())
	await _step(3)
	await _shot_zoom("89b_fire_burn_zoom", near, 2)
	battle.ailment_ticked.disconnect(on_tick)
	await _drop(main)

	# 89c. 冰(真正玩的时候的样子): 湖泊幽魂(探针给 Water Bolt 写了开关)从左边打来一发水弹——人物被霜冻: 头顶飘 Frost、状态条上霜冻的图标(它自己的减速也上了)
	main = await _effects_scene(true, false)
	player = _game(main).player
	foe = _spawn_monster_at(main, "lake_wraith", FX_P + Vector2(-300.0, -6.0), 500)
	foe.facing = 1
	foe.start_attack(foe.skills[0])
	if not await _until(func() -> bool: return player.has_ailment("frost"), 90):
		print("89c: 没等到霜冻 ", player.ailments.keys())
	await _step(4)
	await _shot("89c_ice_frost_play")
	await _drop(main)

	# 89d. 光(真正玩的时候的样子): 荧光虫(探针给普攻写了开关)啄一下——人物眩晕: 头顶转星星、名字的字更大(控制类)、状态面板的姿势一行写着 (stunned)
	main = await _effects_scene(true, false)
	player = _game(main).player
	foe = _spawn_monster_at(main, "glow_beetle", FX_P + Vector2(-150.0, 0.0), 500)
	foe.facing = 1
	foe.start_attack(foe.attack)
	if not await _until(func() -> bool: return player.is_stunned(), 60):
		print("89d: 没等到眩晕 ", player.ailments.keys())
	await _step(4)
	await _shot("89d_light_stun_play")
	# 89i. 中文的它
	I18n.set_locale("zh_CN")
	await _step(6)
	await _shot("89i_light_stun_play_zh")
	I18n.set_locale("en")
	await _drop(main)

	# 89e / 89f. 暗(真正玩的时候的样子): 人物带着魔法护盾(直接给的, 和魔法护盾技能一个样子)。
	#      89e: 没写开关的那只(Shade Plain)的暗影弹——和普通魔法那一下一样被盾吸收: 白的一套数字、盾值的图标被吃掉一截、人物没有受击反应;
	#      89f: 写了开关的那只(Shade)掷中了穿透——伤害直接掉血(橙的一套)、盾值一点没少、人物是挨打的姿势
	for pair: Array in [["89e_dark_shield_held", "v_shade_plain"], ["89f_dark_shield_pierced", "v_shade"]]:
		main = await _effects_scene(true, false)
		player = _game(main).player
		player.gain_shield(CharacterDB.Shield.MAGIC, 60.0, 300)
		struck[0] = false
		main.get_node("Battle").hit_landed.connect(on_hit)
		foe = _spawn_monster_at(main, pair[1], FX_P + Vector2(-300.0, -6.0), 500)
		foe.facing = 1
		foe.start_attack(foe.skills[0])
		if not await _until(func() -> bool: return struck[0], 90):
			print("%s: 没等到暗影弹打中" % pair[0])
		await _step(4)
		await _shot(pair[0])
		await _drop(main)

	# 89g. 段上自己写了同一种的不再掷(真正玩的时候的样子): Dim Beetle 的 Dim Dart——光属性、招写了开关、段上写着眩晕(这里改成 0%):
	#      光的眩晕不再掷第二遍, 人物挨了一下(伤害数字)却没有晕、状态条上什么都没有(同 89d 对照)
	main = await _effects_scene(true, false)
	player = _game(main).player
	struck[0] = false
	main.get_node("Battle").hit_landed.connect(on_hit)
	foe = _spawn_monster_at(main, "v_dim", FX_P + Vector2(-280.0, 0.0), 500)
	foe.facing = 1
	foe.start_attack(foe.skills[0])
	if not await _until(func() -> bool: return struck[0], 90):
		print("89g: 没等到 Dim Dart 打中")
	await _step(4)
	await _shot("89g_same_kind_play")
	await _drop(main)

	# 89h. 冻结(近看, 放大 2 倍, 三块面板收起来): 冰的那一小几率冻结这里定成必中——人物冻住: 染冰蓝色、动画停在这一帧, 头顶 Freeze 的大字
	_force_effect(AttackDef.Element.ICE, "freeze", 100.0)
	main = await _effects_scene(false, true)
	player = _game(main).player
	foe = _spawn_monster_at(main, "lake_wraith", FX_P + Vector2(-300.0, -6.0), 500)
	foe.facing = 1
	foe.start_attack(foe.skills[0])
	if not await _until(func() -> bool: return player.is_frozen(), 90):
		print("89h: 没等到冻结 ", player.ailments.keys())
	await _step(6)
	await _shot_zoom("89h_ice_freeze_zoom", near, 2)
	await _drop(main)

	CharacterDB._element_effects = kept
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	Game.dev_mode = true
	await _step(2)
