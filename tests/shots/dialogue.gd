extends "res://tests/capture_base.gd"

## 榆渡城对话。用隔离存档布置计数、职业与背包，接取、交付、购物入口都走玩家的点击。
func _capture_dialogue() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn(true)
	var game := _game(main)
	var player := game.player
	var q: QuestUI = main.get_node("QuestUI")
	var log := player.quests
	var town := game.place as PlaceMap
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	I18n.set_locale("zh_CN")
	player.set_base_class("warrioress")
	var away := Vector2(1200, 144)
	Input.warp_mouse(_to_window(away))
	await _visit(town, player, Vector2i.DOWN, "Merchant", 152)
	await _shot("107_offer")
	await _choose(q)
	await _shot("107_taken")
	log.note("kill:slime", 2, player)
	await _step(160)
	await _shot("107_progress")
	await _mouse_click(q.talk_leave_button().get_global_rect().get_center())
	await _press("toggle_quests")
	await _step(6)
	await _shot("107_journal")
	await _mouse_click(q.abandon_button().get_global_rect().get_center())
	await _step(4)
	await _shot("107_abandon")
	q.cancel_confirm()
	await _mouse_click(q.tab_button(1).get_global_rect().get_center())
	await _step(5)
	await _shot("107_map")
	await _mouse_click(q.tab_button(3).get_global_rect().get_center())
	await _step(6)
	await _shot("107_achievements")
	await _press("toggle_quests")
	log.note("kill:slime", 1, player)
	await _step(90)
	await _press("pick_up")
	await _mouse_move(away)
	await _step(6)
	await _shot("107_ready")
	await _choose(q)
	await _shot("107_next")
	await _choose(q)
	await _step(160)
	await _shot("107_route")
	await _mouse_click(q.talk_shop_button().get_global_rect().get_center())
	await _step(6)
	await _shot("107_shop")
	await _press("ui_cancel")
	await _step(30)
	await _shot("107_tracker")
	player.gain_exp(60)   # 省略的温室清房经验
	log.note("clear:forest_trail", 1, player)
	await _visit(town, player, Vector2i.ZERO, "Guard", 156)
	await _shot("107_guard")
	var inv := player.inventory
	var tonic := ItemDB.item("potion_hp_small")
	inv.add(tonic,1000000)
	await _step(6)
	await _shot("107_full")
	await _choose(q)
	await _shot("107_reward")
	await _step(164)
	if q.talk_open():
		await _press("ui_cancel")
	await _press("toggle_quests")
	await _step(4)
	await _mouse_click(q.tab_button(2).get_global_rect().get_center())
	await _step(5)
	await _shot("107_done")
	await _press("toggle_quests")
	player.level = 3
	await _visit(town, player, Vector2i.LEFT, "Blacksmith", 174)
	await _shot("107_smith")
	await _choose(q)
	await _step(164)
	await _shot("107_turnin")
	await _drop(main)
	I18n.set_locale("en")
	main = await _spawn(true)
	game = _game(main)
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	game.player.level = 5
	await _visit(game.place as PlaceMap, game.player, Vector2i.ZERO, "Instructor", -139)
	await _shot("107_instructor")
	await _drop(main)
	Game.dev_mode = dev

func _visit(town: PlaceMap, player: Player, cell: Vector2i, role: String, dx: int) -> void:
	town.jump_to(cell)
	await _step(148)
	player.global_position = _npc_of(town.place_at(cell), role).global_position + Vector2(dx, 26)
	player.facing = -signi(dx)
	await _step(8)
	await _press("pick_up")
	await _mouse_move(Vector2(1200, 144))
	await _step(6)

func _choose(q: QuestUI) -> void:
	await _mouse_click(q.talk_action(0).get_global_rect().get_center())
	await _mouse_move(Vector2(1200, 144))
	await _step(10)
