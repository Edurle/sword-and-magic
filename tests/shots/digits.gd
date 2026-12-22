extends "res://tests/capture_base.gd"
## 截图的一组: digits。只拍这一组: 命令后面加 -- --part=digits
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 74 ~ 74h. 数字字库(任务 59): 伤害数字和连击数用 0 ~ 9 的图拼(data/digits.json, 占位的图是 tools/gen_placeholder_digits.py 生成的)。
## 只重拍这一组的时候在命令后面加 -- --part=digits
func _capture_digits() -> void:
	# 74 ~ 74c. 单房间, 三块面板收起来; 食人魔个子高、名字和血条在头顶上(离数字远): 数字落在它胸口(同 72d / 72e)。
	#     74 物理的一下(红的一套, 48 px)、74b 魔法的一下(橙的一套)、74c 人物带着护盾挨食人魔的一下(被盾吸收的在人物头顶上飘白的一套)
	var main: Node2D = await _spawn_single()
	var game := _game(main)
	var player: Player = game.player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	var hud: CanvasLayer = main.get_node("HUD")
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(停在快捷栏上会画出悬停的框)
	hud.set_panels_hidden(true)
	var ogre := _spawn_monster_at(main, "ogre", Vector2(660.0, 528.0), 4000)
	await _step(20)
	var plain := AttackDef.make({"duration": 0.4, "active_from": 0.1, "active_to": 0.2, "box": Rect2(4, 0, 300, 400), "damage": 12, "hitstop": 0.05, "stun": 0.3, "knockback": 0.0})
	var spell := AttackDef.make({"duration": 0.4, "active_from": 0.1, "active_to": 0.2, "box": Rect2(4, 0, 300, 400), "damage": 40, "magic": true, "hitstop": 0.05, "stun": 0.3, "knockback": 0.0})
	for pair in [[plain, "74_hit_physical"], [spell, "74b_hit_magic"]]:
		var def: AttackDef = pair[0]
		var shot_name: String = pair[1]
		ogre.global_position = Vector2(660.0, 528.0)
		ogre.hp = ogre.max_hp
		player.global_position = Vector2(560.0, 528.0)
		player.velocity = Vector2.ZERO
		player.facing = 1
		await _step(60)   # 等上一个数字飘没
		player.start_attack(def)
		await _step(16)   # 第 7 帧命中, 顿帧 4 帧; 再过几帧白光退了一大半、数字升起来还浓
		await _shot(shot_name)
		await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)

	# 74c. 人物带着护盾(100 点)挨食人魔一下: 被盾吸收的在人物头顶上飘白的一套; 人物不掉血、不硬直(物理护盾 = 霸体), 身上泛黄光
	player.global_position = Vector2(880.0, 528.0)
	player.velocity = Vector2.ZERO
	player.hp = player.max_hp
	player.gain_shield(CharacterDB.Shield.PHYSICAL, Entity.SHIELD_FOREVER, 100)
	ogre.global_position = Vector2(600.0, 528.0)   # 食人魔站左边朝右打, 隔开一点(举着狼牙棒的那一边名字条更宽): 人物头顶的白字不压它头顶的名字条
	ogre.facing = 1
	await _step(60)
	ogre.start_attack(plain)
	await _step(16)
	await _shot("74c_shield_white")
	await _until(func() -> bool: return ogre.state != Entity.State.ATTACK, 90)
	player.shields.clear()

	# 74d ~ 74f. 连击数每多打中一下弹一下(探针: 直接记一下): 面板开着, 镜头不动。弹一下 0.22 秒 = 13 帧多一点——
	#     74d 刚弹起(约六成大)、74e 弹到最大(1.2 倍)、74f 落回原大
	hud.set_panels_hidden(false)
	battle.combo.reset()
	await _step(70)   # 等头顶的白字和前面的数字都飘没
	battle.combo.add()
	await _step(2)
	await _shot("74d_combo_pop_start")
	await _step(5)
	await _shot("74e_combo_pop_peak")
	await _step(12)
	await _shot("74f_combo_pop_settled")

	# 74g. 镜头放大 2 倍近看暴击的数字(红的一套 72 px + 上面一行 CRITICAL); 面板收起来。一屏大的房间镜头对着正中, 放大后看得见的是正中的 640 x 360
	hud.set_panels_hidden(true)
	var d: Dungeon = _dungeon(main)
	d.camera.zoom = Vector2(2.0, 2.0)
	ogre.global_position = Vector2(660.0, 528.0)
	ogre.hp = ogre.max_hp
	player.global_position = Vector2(560.0, 528.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	player.crit_rate = 100.0
	await _step(10)
	player.start_attack(plain)
	await _step(16)
	await _shot("74g_critical_zoom")
	player.crit_rate = 0.0
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	d.camera.zoom = Vector2.ONE

	# 74h. 没配数字的图的时候(探针: 把数字字库换成空的): 伤害数字退回字体画(没写 color 的那一套是白字)、连击数的数字和单位也用字体画。
	#     面板开着; 拍完读回真的
	DigitDB._reset()
	DigitDB._parse({})
	DigitDB._loaded = true
	hud.set_panels_hidden(false)
	ogre.global_position = Vector2(660.0, 528.0)
	ogre.hp = ogre.max_hp
	player.global_position = Vector2(560.0, 528.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(70)
	player.start_attack(plain)
	await _step(16)
	await _shot("74h_no_pictures_font")
	DigitDB._reset()
	DigitDB.ensure_loaded()
	await _drop(main)
