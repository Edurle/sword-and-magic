extends "res://tests/capture_base.gd"
## 截图的一组: town。只拍这一组: 命令后面加 -- --part=town
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

func _capture_town() -> void:
	if _look_source().is_empty():
		return
	Game.dev_mode = false
	var main: Node2D = await _spawn()
	var game := _game(main)
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 40.0)))
	var town := game.place as PlaceMap
	var hud: CanvasLayer = main.get_node("HUD")
	hud.set_panels_hidden(true)
	var shots := [
		[Vector2i(0, 0), "73_town_art_market_square"], [Vector2i(-1, 0), "73b_town_art_west_lane"], [Vector2i(1, 0), "73c_town_art_east_gate"],
		[Vector2i(0, -1), "73d_town_art_north_quarter"], [Vector2i(0, 1), "73e_town_art_south_street"],
		[Vector2i(-1, -1), "73f_town_art_frost_gate"], [Vector2i(1, -1), "73g_town_art_sky_gate"],
		[Vector2i(-1, 1), "73h_town_art_ember_gate"], [Vector2i(1, 1), "73i_town_art_barren_gate"]]
	for s: Array in shots:
		town.jump_to(s[0])
		await _step(170)   # 等地名横幅淡掉
		_wear_look(game.player)
		game.player.global_position = town.current.to_global(Vector2(640.0, 560.0))
		game.player.velocity = Vector2.ZERO
		game.player.facing = 1
		await _step(4)
		_wear_look(game.player)
		await _shot(s[1])
	# 73j. 集市广场, 面板都开着(开发时的样子): 人物站在开局的落点上, 导师和守卫在两旁
	town.jump_to(Vector2i.ZERO)
	await _step(130)
	Game.dev_mode = true
	hud.set_panels_hidden(false)
	_wear_look(game.player)
	game.player.global_position = town.current.to_global(town.current.def.spawn)
	game.player.velocity = Vector2.ZERO
	game.player.facing = 1
	await _step(4)
	_wear_look(game.player)
	await _step(170)   # 等地名横幅淡掉
	await _shot("73j_town_art_market_square_hud")
	# 73k. 中文的霜门坊
	hud.set_panels_hidden(true)
	town.jump_to(Vector2i(-1, -1))
	await _step(130)
	I18n.set_locale("zh_CN")
	_wear_look(game.player)
	game.player.global_position = town.current.to_global(Vector2(640.0, 570.0))
	game.player.velocity = Vector2.ZERO
	await _step(4)
	_wear_look(game.player)
	await _step(170)
	await _shot("73k_town_art_frost_gate_zh")
	I18n.set_locale("en")
	await _step(4)
	await _drop(main)
	Game.dev_mode = true
