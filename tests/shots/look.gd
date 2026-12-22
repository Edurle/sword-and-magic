extends "res://tests/capture_base.gd"
## 截图的一组: look。只拍这一组: 命令后面加 -- --part=look
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 70 ~ 70d. 主角的立绘顶替人物(画面高度的 40%), 看它和街区 / 房间 / 怪的比例。只重拍这一组的时候在命令后面加 -- --part=look。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_look() -> void:
	if _look_source().is_empty():
		return
	# 70 / 70b. 集市广场: 人物站在开局的落点上, 导师和守卫在两旁(说明面板是开发时才有的, 这里不开; 70b 把右上的面板也收起来)
	Game.dev_mode = false
	var main: Node2D = await _spawn()
	var game := _game(main)
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 40.0)))
	await _step(170)   # 等地名横幅淡掉
	_wear_look(game.player)
	game.player.global_position = game.place.current.to_global(game.place.current.def.spawn)
	game.player.velocity = Vector2.ZERO
	game.player.facing = 1
	await _step(4)
	_wear_look(game.player)
	await _shot("70_town_player_40")
	main.get_node("HUD").set_panels_hidden(true)
	await _step(2)
	await _shot("70b_town_player_40_nohud")
	await _drop(main)

	# 70c / 70d. 孢子温室一屏大的房间: 人物(立绘)右边站着食人魔首领, 右前方一只史莱姆, 左边两个可破坏物。70d 开着调试绘制(格线 / 包围盒), 面板收起来
	main = await _spawn()
	game = _game(main)
	battle = main.get_node("Battle")
	battle.debug_draw = false
	var d := await _enter_dungeon(main, WorldDB.dungeon("forest_trail"), _art_layout())
	d.jump_to(Vector2i(1, 0))
	_pacify(main)
	_hold_still(main)
	await _step(170)   # 等换房间的横幅淡掉
	# 这一间自己刷的怪和障碍物收掉(收怪会弹 ROOM CLEARED 的横幅, 等它淡掉再拍), 换成摆好的几只
	for node in d.room.world.get_children():
		if node is Monster or node is Obstacle:
			node.queue_free()
	await _step(170)
	# _spawn_monster_at 给的是地牢节点上的坐标, 这一间在第 (1, 0) 格: 生成以后改成这一间的场地坐标
	var slime := _spawn_monster_at(main, "slime", Vector2(720.0, 560.0))
	var boss := _spawn_monster_at(main, "ogre_boss", Vector2(970.0, 430.0))
	slime.global_position = d.room.to_global(Vector2(720.0, 560.0))
	boss.global_position = d.room.to_global(Vector2(970.0, 430.0))
	boss.facing = -1
	for m in [slime, boss]:
		m.anim.pause()
		m.anim.sprite.frame = 0
	_put_breakable(main, "syl_jar", Vector2(400.0, 440.0))
	_put_breakable(main, "syl_crate", Vector2(380.0, 570.0))
	_wear_look(game.player)
	game.player.global_position = d.room.to_global(Vector2(560.0, 480.0))
	game.player.velocity = Vector2.ZERO
	game.player.facing = 1
	await _step(4)
	_wear_look(game.player)
	await _shot("70c_dungeon_player_40")
	main.get_node("HUD").set_panels_hidden(true)
	battle.debug_draw = true
	await _step(2)
	await _shot("70d_dungeon_player_40_debug")
	await _drop(main)
	Game.dev_mode = true
