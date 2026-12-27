extends "res://tests/capture_base.gd"
## 游玩面板和未钉住的实机镜头。固定房间、按键和物理帧，含从长房进入单屏的过渡。
func _capture_wayfinder() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	seed(160)
	var main := await _spawn(true)
	var game := _game(main)
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	I18n.set_locale("zh_CN")
	await _mouse_move(Vector2(1220, 674))
	game.camera.unpin()
	await _step(175)
	await _shot("135_streets")
	var rooms := DungeonLayout.from_rooms([
		RoomDef.new(Vector2i.ZERO, Vector2i(3, 1), RoomDef.Kind.START, Vector2i(2, 0)),
		RoomDef.new(Vector2i(3, 0)),
		RoomDef.new(Vector2i(4, 0), Vector2i.ONE, RoomDef.Kind.BOSS),
		RoomDef.new(Vector2i(3, 1), Vector2i.ONE, RoomDef.Kind.EVENT),
		RoomDef.new(Vector2i(3, -1), Vector2i.ONE, RoomDef.Kind.ELITE),
	], Vector2i.ZERO, Vector2i(4, 0))
	var d := await _enter_dungeon(main, WorldDB.dungeon("forest_trail"), rooms)
	d.camera.unpin()
	var p := game.player
	var right := DungeonLayout.Dir.RIGHT
	var gate := d.room.arena.door_anchor(right)
	p.global_position = gate - Vector2(1600, 0)
	d.focus_on(p.global_position)
	d.visited[Vector2i(3, 0)] = true
	await _step(173)
	Input.action_press("move_right")
	await _step(58)
	await _shot("135_running")
	Input.action_release("move_right")
	Input.action_press("move_left")
	await _step(13)
	Input.action_release("move_left")
	await _step(20)
	await _shot("135_reverse")
	p.global_position = gate - Vector2(15, 0)
	d.focus_on(p.global_position)
	await _step(8)
	await _shot("135_door")
	p.global_position = gate
	d._travel(right)
	_pacify(main)
	await _step(3)
	await _shot("135_leaving")
	await _step(9)
	await _shot("135_arriving")
	await _step(27)
	await _shot("135_landed")
	var ruins := WorldDB.dungeon("ancient_ruins")
	d = await _enter_dungeon(main, ruins, _layout(ruins))
	d.camera.unpin()
	for cell in d.layout.cells:
		d.visited[cell] = true
	await _step(165)
	var hud := main.get_node("HUD")
	await _shot("135_rest")
	var mini: Minimap = hud._minimap
	Input.warp_mouse(_to_window(mini.get_global_rect().get_center()))
	await _step(12)
	if mini.size.y < 140.0:
		push_error("Map did not open on hover: %s at %s with pointer %s" % [mini.size, mini.get_global_rect(), mini.get_global_mouse_position()])
	await _shot_zoom("135_dense", hud._status.get_global_rect().grow(8), 3)
	await _drop(main)
	I18n.set_locale("en")
	Game.dev_mode = dev
