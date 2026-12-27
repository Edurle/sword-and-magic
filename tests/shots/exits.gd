extends "res://tests/capture_base.gd"
## 四向门、封门与清场、长房间视口外的路标，以及同一面墙上的两扇门。
func _capture_exits() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	seed(431)
	var main := await _spawn(true)
	var p := _game(main).player
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	I18n.set_locale("zh_CN")
	await _mouse_move(Vector2(1220, 674))
	await _step(175)
	await _shot("134_square")
	var cross := DungeonLayout.from_cells([Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN], Vector2i.ZERO, Vector2i.RIGHT)
	var d := await _enter_dungeon(main, WorldDB.dungeon("forest_trail"), cross)
	d.focus_on(d.room.center)
	await _step(165)
	await _shot("134_cross")
	p.global_position = d.room.to_global(Vector2(1070, 450))
	d.focus_on(p.global_position)
	await _step(6)
	await _shot("134_approach")
	d.jump_to(Vector2i.UP)
	_pacify(main)
	_hold_still(main)
	d.focus_on(d.room.center)
	await _step(167)
	await _shot("134_lock")
	# 把随机战利品移出门槛对照图，避免盖住路牌。
	seed(1717)
	_kill_all(main)
	await _step(165)
	for node in _ground(main) + _piles(main):
		node.queue_free()
	await _step(15)
	await _shot("134_return")
	var rooms := DungeonLayout.from_rooms([
		RoomDef.new(Vector2i.ZERO, Vector2i(2,2)),
		RoomDef.new(Vector2i(2,0)),
		RoomDef.new(Vector2i(2,1), Vector2i.ONE, RoomDef.Kind.BOSS),
	], Vector2i.ZERO, Vector2i(2,1))
	rooms.add_door(Vector2i.ZERO, DungeonLayout.Dir.RIGHT, Vector2i(2,0), 464.0 / 720.0)
	rooms.add_door(Vector2i.ZERO, DungeonLayout.Dir.RIGHT, Vector2i(2,1), 1184.0 / 720.0)
	d.build(rooms)
	if not d.room.arena.guided(DungeonLayout.Dir.RIGHT, 1):
		push_error("Wrong door in a two-exit hall")
	p.global_position = d.room.to_global(Vector2(540, 435))
	d.focus_on(p.global_position)
	await _step(173)
	await _shot("134_far")
	p.global_position = d.room.to_global(Vector2(2130, 1140))
	d.focus_on(p.global_position)
	await _step(30)
	await _shot("134_boss")
	I18n.set_locale("en")
	p.global_position = d.room.to_global(Vector2(2110, 495))
	d.focus_on(p.global_position)
	await _step(25)
	await _shot("134_fork")
	await _drop(main)
	Game.dev_mode = dev
