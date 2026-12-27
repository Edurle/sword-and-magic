extends "res://tests/harness.gd"
## 在相同的世界坐标上检查触线、沿墙移动、出门方向和玩家真正落入的房间。
func _test_exit_rules() -> void:
	var main := await _spawn_main()
	var d := _dungeon(main)
	d.build(DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(2)
	var a := d.room.arena
	var player := _player(main)
	var ground := a.ground_rect()
	_check(a.guide_dir == DungeonLayout.Dir.UP and a.guided(DungeonLayout.Dir.UP, 0), "EXITS: the open start room points to the boss")
	for dir: int in DungeonLayout.DIRS:
		var p := a.door_anchor(dir)
		var axis := Vector2(DungeonLayout.step(START, dir))
		var along := axis.orthogonal()
		var half := a.door_span * 0.5
		var path := a.door_zone(dir)
		_check(path.has_point(p) and a.exit_dir(p, axis) == dir and a.exit_dir(p - axis, axis) == -1, "EXITS: threshold and trigger agree " + str(dir))
		_check(a.exit_dir(p, along) == -1 and a.exit_dir(p, Vector2.ZERO) == -1 and a.exit_dir(p, -axis) == -1, "EXITS: tangential, idle and inward motion stay inside " + str(dir))
		for side: int in [-1, 1]:
			var end := p + along * (side * half)
			_check(a.exit_dir(end, axis) == dir and a.exit_dir(end + along * side, axis) == -1, "EXITS: use full visible span without extending the jamb %s %s" % [dir, side])
		a.doors_locked = true
		_check(a.exit_dir(p, axis) == -1 and not a.guided(dir, 0), "EXITS: sealed path cannot be used " + str(dir))
		a.doors_locked = false
		var beyond := p + axis * 500
		var limit := Vector2(player._clamp_x(beyond.x, beyond.y), player._clamp_y(beyond.x, beyond.y))
		_check(limit.distance_to(p) < 0.02 and ground.has_point(limit) and a.exit_dir(limit, axis) == dir, "EXITS: even a large step ends on the visible threshold " + str(dir))
	player.global_position = a.door_anchor(DungeonLayout.Dir.LEFT)
	player.knockback = Vector2(-950, 0)
	await _step(5)
	_check(d.cell == START and player.global_position.x == ground.position.x + Arena.SIDE_INSET, "EXITS: forced movement cannot send a standing player through")
	var view := Vector2(1280,720)
	var hero := Rect2(570, 201, 140, 290)
	var point := Vector2(640,336)
	var sign := ExitSigns.position_for(point, Vector2.UP, false, view, 88, 84, hero)
	_check(not sign.off and not Rect2(sign.point - Vector2(42,16), Vector2(84,32)).intersects(hero), "EXITS: district name stays clear of the player's face")
	var far := Vector2(1950, 1220)
	var marker := ExitSigns.position_for(far, Vector2.RIGHT, true, view, 88, 94, hero)
	_check(marker.off and Rect2(0,0,1280,610).encloses(Rect2(marker.point - Vector2(47,16), Vector2(94,32)))
		and marker.arrow.y > 0.4 and ExitSigns.position_for(far, Vector2.RIGHT, false, view, 88, 94, hero).is_empty(),
		"EXITS: only the suggested gate gets an offscreen bearing, above the skill bar")
	await _drop(main)

func _test_exit_walk() -> void:
	var main := await _spawn_main()
	var d := _dungeon(main)
	var p := _player(main)
	var left := DungeonLayout.Dir.LEFT
	var right := DungeonLayout.Dir.RIGHT
	d.build(DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(2)
	var a := d.room.arena
	var side := a.door_anchor(left)
	p.global_position = side + Vector2(0, -110)
	Input.action_press("move_down")
	await _step(32)
	Input.action_release("move_down")
	_check(d.cell == START and not d.transitioning and is_equal_approx(p.global_position.x, side.x) and p.global_position.y > side.y + 88, "EXITS: walk past both jambs without getting stuck or changing room")
	p.global_position = side + Vector2(0, 110)
	Input.action_press("move_left")
	await _step(2)
	Input.action_release("move_left")
	await _step(2)
	Input.action_press("move_left")
	await _step(2)
	_check(p.is_dashing() and d.cell == START, "EXITS: running towards a solid section of the wall stays in this room")
	Input.action_press("move_up")
	await _step(2)
	var slid := p.global_position.y < side.y + 110 and not p.is_dashing()
	var changed := await _until(func() -> bool: return d.transitioning, 15)
	_release_all()
	_check(slid and changed and d.cell == Vector2i.LEFT and d.player_entry.y > side.y + 60, "EXITS: diagonal input breaks a blocked dash and takes the near lip")
	_pacify(main)
	await _step(28)
	_check(d.cell == Vector2i.LEFT and not d.transitioning, "EXITS: a landing never immediately bounces back")
	var layout := DungeonLayout.from_rooms([
		RoomDef.new(Vector2i.ZERO, Vector2i(2,2)),
		RoomDef.new(Vector2i(2,0)),
		RoomDef.new(Vector2i(2,1), Vector2i.ONE, RoomDef.Kind.BOSS),
	], START, Vector2i(2,1))
	layout.add_door(START, right, Vector2i(2,0), 464.0 / 720.0)
	layout.add_door(START, right, Vector2i(2,1), 1184.0 / 720.0)
	for index in 2:
		d.build(layout)
		await _step(3)
		var hall := d.room.arena
		var gate := hall.door_anchor(right, index)
		_check(hall.door_count(right) == 2 and hall.guided(right, 1) and not hall.guided(right, 0)
			and hall.exit_dir(Vector2(gate.x, 810), Vector2.RIGHT) == -1, "EXITS: two gates on one wall keep distinct guidance and a solid gap")
		var went := await _walk_into_door(main, right, gate + Vector2(-68, 47), 20)
		_check(went and d.cell == Vector2i(2,index) and absf(d.player_entry.y - gate.y - 47) < 0.1, "EXITS: nearest doorway keeps its offset " + str(index))
		_pacify(main)
		await _step(28)
	await _drop(main)
