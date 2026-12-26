extends "res://tests/harness.gd"
## 在真实场地验证贴图范围、格子、纵向延展、相机独立和旧场景回退。着色器观感另看 paving 镜头。
func _test_stage_floor() -> void:
	var scenes: Array[Dictionary] = []
	for place in TownDB.start_town().places:
		scenes.append(RealmArt.find("town", place.id))
	for a in WorldDB.areas():
		for kind: String in ["normal", "boss"]:
			scenes.append(RealmArt.room(a.id, kind))
	scenes.append(RealmArt.room("zephyr", "normal", "echo_gorge"))
	scenes.append(RealmArt.room("zephyr", "boss", "echo_gorge"))
	var single := Rect2(-96, -336, 1280, 720)
	var valid := true
	var styles := {}
	var medallions := 0
	var shared: TileSet
	for entry in scenes:
		var board := StageFloor.new()
		var built := board.build(entry, single)
		if built:
			var shader := board.material as ShaderMaterial
			var piece := RealmArt.crop(entry)
			var lit: Vector4 = shader.get_shader_parameter("light_rect")
			var lower := piece.region.grow_individual(0, -float(entry.wall), 0, 0)
			valid = valid and shader.get_shader_parameter("plate") == piece.atlas and lit == Vector4(lower.position.x, lower.position.y, lower.size.x, lower.size.y)
			styles[entry.floor] = true
			if shader.get_shader_parameter("compass"):
				medallions += 1
			if shared == null:
				shared = board.tile_set
			valid = valid and board.tile_set == shared and board.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		else:
			valid = false
		board.free()
	_check(valid and scenes.size() == 25 and styles.size() >= 7 and medallions == 2, "PAVING: all nine streets and sixteen dungeon sets share stones, keep their own light and reserve the compass for two stages")
	var hall := scenes[-1]
	var short := StageFloor.new()
	var deep := StageFloor.new()
	var wide := StageFloor.new()
	short.build(hall, single)
	deep.build(hall, Rect2(-96, -336, 1280, 2160))
	wide.build(hall, Rect2(-96, -336, 3840, 1440))
	var covered := true
	var legal := true
	var varied := true
	for floor_map: StageFloor in [short, deep, wide]:
		var bounds := floor_map.get_used_rect()
		var dim := Vector2i((floor_map.surface.size / Vector2(48.0, 20.0)).ceil())
		var ids := floor_map.get_used_cells()
		covered = covered and bounds == Rect2i(Vector2i.ZERO, dim) and ids.size() == dim.x * dim.y
		covered = covered and floor_map.position == Vector2(-96, 0) and floor_map.scale == Vector2(0.5, 0.5)
		covered = covered and floor_map.tile_set.tile_size == Vector2i(96, 40) and floor_map.material.get_shader_parameter("extent") == floor_map.surface.size
		var variants := {}
		for row in dim.y:
			var x := 0
			while x < dim.x:
				var a := floor_map.get_cell_atlas_coords(Vector2i(x, row))
				var length := 3 if a.x == 3 else (2 if a.x == 1 else 1)
				variants[a.y] = true
				legal = legal and a.x in [0, 1, 3] and a.y >= 0 and a.y < 16
				for dx in length:
					legal = legal and floor_map.get_cell_atlas_coords(Vector2i(x + dx, row)) == a + Vector2i(dx, 0)
				x += length
		varied = varied and variants.size() >= 10
	_check(covered and short.get_used_rect().size == Vector2i(27, 20) and wide.get_used_rect().size == Vector2i(80, 56) and deep.get_used_rect().size == Vector2i(27, 92),
		"PAVING: increasing room depth or width adds cells instead of stretching one panel, including partial edge rows")
	_check(legal and varied and not (shared.get_source(0) as TileSetAtlasSource).use_texture_padding,
		"PAVING: each stone has one variant and all its contiguous atlas pieces, with unchanged shader UVs")
	var again := StageFloor.new()
	seed(917)
	var expected := randi()
	seed(917)
	again.build(hall, single)
	var same := randi() == expected
	for pos in short.get_used_cells():
		same = same and short.get_cell_atlas_coords(pos) == again.get_cell_atlas_coords(pos)
	_check(same and short.material != again.material, "PAVING: rebuilding the same room gives identical tiles without consuming gameplay randomness or sharing light uniforms")
	for floor_map: StageFloor in [short, deep, wide, again]:
		floor_map.free()
	var missing := StageFloor.new()
	var bad := hall.duplicate()
	bad.floor = "missing"
	var refused := not missing.build(bad, single)
	bad = hall.duplicate()
	bad.wall = bad.rect[3]
	_check(refused and not missing.build(bad, single), "PAVING: unsupported floors and invalid cuts fall back without an empty layer")
	missing.free()

	var main := await _spawn()
	var game := _game(main)
	await _step(4)
	var square := (game.place as PlaceMap).current.arena
	var tiles := square._floor
	_check(tiles != null and tiles.show_behind_parent and not tiles.collision_enabled and not tiles.navigation_enabled and tiles.global_position == Vector2(0, 336),
		"PAVING: town uses an independent floor below door indicators, with no collision or navigation")
	var layout := DungeonLayout.from_rooms([RoomDef.new(Vector2i.ZERO), RoomDef.new(Vector2i(1, 0), Vector2i(3, 2), RoomDef.Kind.BOSS)], Vector2i.ZERO, Vector2i(1, 0))
	await game.enter_dungeon(WorldDB.dungeon("forest_trail"), layout)
	await _settle(main)
	var d := _dungeon(main)
	d.jump_to(Vector2i(1, 0))
	_pacify(main)
	await _step(4)
	var arena := d.room.arena
	var board := arena._floor
	_check(board != null and board.surface == Rect2(-96, 0, 3840, 1104) and board.global_position == d.room.to_global(Vector2(0, 336)) and board.material.get_shader_parameter("origin") == board.global_position,
		"PAVING: a displaced multi-screen room keeps the rear seam and all margins in room space")
	if board == null:
		await _drop(main)
		return
	var foot := arena.ground_rect()
	var origin := board.global_position
	var land := arena._panorama_screen
	var cell := board.get_cell_atlas_coords(Vector2i(31, 19))
	game.player.global_position = d.room.to_global(Vector2(2160, 680))
	d.camera.pin(1.4)
	d.focus_on(game.player.global_position)
	await _step(5)
	_check(arena._floor == board and board.global_position == origin and board.get_cell_atlas_coords(Vector2i(31, 19)) == cell and arena._panorama_screen != land and arena.ground_rect() == foot,
		"PAVING: camera moves and zooms update the scroll view but never rebuild or move tiles or change playable depth")
	var scroll := arena._scroll
	var was_on := Settings.option("background_parallax")
	Settings.set_option("background_parallax", true)
	await _step(2)
	var drift: Vector2 = scroll.material.get_shader_parameter("shift")
	Settings.set_option("background_parallax", false)
	await _step(2)
	var stopped: Vector2 = scroll.material.get_shader_parameter("shift")
	Settings.set_option("background_parallax", true)
	await _step(2)
	_check(scroll == arena._scroll and drift.x != 0 and stopped == Vector2.ZERO and scroll.material.get_shader_parameter("shift") == drift \
		and arena._floor == board and board.global_position == origin, "PAVING: the saved switch immediately locks and restores the stationary view without moving or rebuilding tiles")
	Settings.set_option("background_parallax", was_on)
	var bg := arena.bg
	arena.bg = {"layers": [{}, {}]}
	arena._refresh_floor()
	var off := arena._floor == null and arena._scroll == null and board.is_queued_for_deletion() and scroll.is_queued_for_deletion()
	arena.bg = bg
	await _step(3)
	_check(off and arena._floor != null and arena._scroll != null and not is_instance_valid(board) and not is_instance_valid(scroll), "PAVING: authored backgrounds keep priority and changing scenes releases obsolete tiles")
	await _drop(main)
