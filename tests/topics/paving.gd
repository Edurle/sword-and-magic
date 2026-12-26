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
	var regional := 0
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
			valid = valid and board.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			if entry.floor in ["glacier", "foundry", "woodland"]:
				regional += 1
				valid = valid and board.tile_set != shared
			else:
				if shader.get_shader_parameter("compass"):
					medallions += 1
				if shared == null:
					shared = board.tile_set
				valid = valid and board.tile_set == shared
		else:
			valid = false
		board.free()
	_check(valid and scenes.size() == 25 and styles.size() == 11 and regional == 6 and medallions == 2, "PAVING: six regional floors and nineteen standard floors keep their own light and reserve the compass for two stages")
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

## 专属图集只在指定三个区域使用。检查换房、首领大房和边缘半格，不在无头模式推断像素观感。
func _test_stage_materials() -> void:
	var regions := [
		["nordheim", "glacier", Vector2i(144,112), "town/frost_gate"],
		["ignis", "foundry", Vector2i(138,100), "town/ember_gate"],
		["sylvana", "woodland", Vector2i(86,66), "sylvana/forest_trail"],
	]
	var sets := {}
	var shaders := {}
	var correct := true
	var coverage := true
	var sampling := true
	var stable := true
	var bonds := true
	var exposed := true
	var stone_sizes := {}
	var variants := {}
	for row: Array in regions:
		var key: String = row[1]
		var size: Vector2i = row[2]
		var room := RealmArt.room(row[0], "normal")
		var boss := RealmArt.room(row[0], "boss")
		var a := StageFloor.new()
		var b := StageFloor.new()
		var c := StageFloor.new()
		var narrow := Rect2(-96, -336, 1280, 720)
		var wide := Rect2(-96, -336, 3840, 1440)
		seed(144)
		var expected := randi()
		var ready := a.build(room, narrow) and b.build(boss, wide)
		seed(144)
		ready = ready and c.build(room, narrow)
		var unaffected := randi() == expected
		if not ready:
			correct = false
			a.free()
			b.free()
			c.free()
			continue
		var shader := a.material as ShaderMaterial
		var src := a.tile_set.get_source(0) as TileSetAtlasSource
		correct = correct and room.get("floor") == key and boss.get("floor") == key and a.tile_set.tile_size == size \
			and a.tile_set == b.tile_set and a.tile_set == c.tile_set and shader.shader == (b.material as ShaderMaterial).shader \
			and shader.shader.resource_path == "res://assets/shaders/" + key + ".gdshader"
		sets[a.tile_set] = true
		shaders[shader.shader] = true
		exposed = exposed and a.material != b.material and shader.get_shader_parameter("plate") == RealmArt.crop(room).atlas \
			and b.material.get_shader_parameter("plate") == RealmArt.crop(boss).atlas and b.material.get_shader_parameter("extent") == Vector2(3840,1104)
		var north: PackedVector4Array = shader.get_shader_parameter("north")
		var south: PackedVector4Array = shader.get_shader_parameter("south")
		sampling = sampling and src.texture.resource_path == "res://assets/backgrounds/" + str(row[3]) + ".png" \
			and not src.use_texture_padding and src.texture_region_size == size and shader.get_shader_parameter("cell_pixels") == Vector2(size) \
			and north.size() == 16 and south.size() == 16
		for i in mini(north.size(), south.size()):
			sampling = sampling and north[i].x < north[i].z and south[i].x < south[i].z and north[i].y < south[i].y and north[i].w < south[i].w
		stable = stable and unaffected
		for pos in a.get_used_cells():
			stable = stable and a.get_cell_atlas_coords(pos) == c.get_cell_atlas_coords(pos)
		var chosen := {}
		for board: StageFloor in [a,b]:
			var dim := Vector2i((board.surface.size * 2.0 / Vector2(size)).ceil())
			coverage = coverage and board.get_used_rect() == Rect2i(Vector2i.ZERO, dim) and board.get_used_cells().size() == dim.x * dim.y \
				and board.scale == Vector2.ONE * 0.5 and not board.collision_enabled and not board.navigation_enabled
			for y in dim.y:
				var x := 0
				while x < dim.x:
					var coord := board.get_cell_atlas_coords(Vector2i(x, y))
					bonds = bonds and src.has_tile(coord)
					if key == "woodland":
						var length := 3 if coord.x == 3 else (2 if coord.x == 1 else 1)
						stone_sizes[length] = true
						chosen[coord.y] = true
						bonds = bonds and coord.x in [0,1,3]
						for k in length:
							bonds = bonds and board.get_cell_atlas_coords(Vector2i(x+k,y)) == coord + Vector2i(k,0)
						x += length
					else:
						var offset := (y >> 1) % 2 if key == "foundry" else 0
						chosen[Vector2i(coord.x >> 1, coord.y)] = true
						bonds = bonds and coord.x % 2 == (x + offset) % 2
						if coord.x % 2 == 0 and x + 1 < dim.x:
							bonds = bonds and board.get_cell_atlas_coords(Vector2i(x+1,y)) == coord + Vector2i.RIGHT
						x += 1
		variants[key] = chosen.size()
		a.free()
		b.free()
		c.free()
	_check(correct and sets.size() == 3 and shaders.size() == 3, "MATERIALS: three dedicated tile sets and programs, each shared by regular and boss rooms within its own region")
	_check(sampling, "MATERIALS: sixteen perspective-corrected samples from each region's own texture, with matching atlas pitch")
	_check(exposed, "MATERIALS: the normal and boss rooms retain their own illumination and independent room-space bounds")
	_check(coverage, "MATERIALS: all three pitches cover single and multi-screen areas, including partial edges, without gameplay geometry")
	_check(bonds and stone_sizes.size() == 3, "MATERIALS: continuous paired ice cells, two-course metal bond and three lengths of woodland stone")
	_check(variants == {"glacier": 16, "foundry": 16, "woodland": 16}, "MATERIALS: each regional atlas uses its full range of variants")
	_check(stable, "MATERIALS: revisiting a region reproduces its cells and leaves gameplay random numbers intact")
	var unknown := StageFloor._bake("other", RealmArt.find("paving", "glacier"))
	_check(unknown == null, "MATERIALS: an unrecognised material cannot substitute a cached tile set")
	_check_dungeon_surfaces()

## 同一座地牢的普通房和首领房共享铺地原画，分别采样墙脚。摆件的底座必须贴合占地。
func _check_dungeon_surfaces() -> void:
	var frame := Rect2(-96, -336, 1280, 720)
	var paints := {}
	var trims := {}
	var props := {}
	var vessels := {}
	var grounded := true
	var effects := true
	for def: GameData.DungeonDef in WorldDB.area("sylvana").dungeons:
		var entry := RealmArt.room("sylvana", "normal", def.id)
		var spec: Dictionary = entry.get("surface", {})
		var art := RealmArt.crop(spec)
		var debris := RealmArt.crop(spec.get("scatter", {}))
		for kind: String in ["normal", "boss"]:
			var floor_map := StageFloor.new()
			if art != null and debris != null and floor_map.build(RealmArt.room("sylvana", kind, def.id), frame):
				var mat := floor_map.material as ShaderMaterial
				var a := art.region
				var b := debris.region
				if mat.get_shader_parameter("ground_paint") == art.atlas and mat.get_shader_parameter("paint_rect") == Vector4(a.position.x, a.position.y, a.size.x, a.size.y) \
						and mat.get_shader_parameter("paint_span") == Vector2(spec.span[0], spec.span[1]):
					paints[[kind, art.atlas, a]] = true
				if mat.get_shader_parameter("debris") == debris.atlas and mat.get_shader_parameter("debris_rect") == Vector4(b.position.x, b.position.y, b.size.x, b.size.y):
					trims[[kind, b]] = true
				effects = effects and mat.get_shader_parameter("organic") == (def.id in ["crystal_roots", "root_labyrinth"]) \
					and (float(mat.get_shader_parameter("wet")) > 0) == (def.id in ["still_lake", "poison_marsh"])
			floor_map.free()
		for key: String in entry.get("blocks", []):
			var block := Obstacle.new()
			var previous := block.footprint()
			block.set_masonry(key)
			if block.masonry is AtlasTexture:
				var rect := block.masonry_rect()
				var spec_prop := RealmArt.find("props", key)
				var row := float(spec_prop.get("base", 0)) / block.masonry.get_height()
				grounded = grounded and block.footprint() == previous and rect.size.x == previous.size.x \
					and is_equal_approx(rect.position.y + row * rect.size.y, previous.size.y)
				props[[block.masonry.atlas, block.masonry.region]] = true
			block.free()
		for spawn: GameData.SpawnDef in def.breakables:
			var item := BreakableDB.breakable(spawn.id)
			if item != null and item.visual.is_empty():
				var skin := RealmArt.crop(RealmArt.find("props", entry.get("breakables", {}).get(item.shape, "")))
				if skin != null:
					vessels[[skin.atlas, skin.region]] = true
	_check(paints.size() == 16 and trims.size() == 16, "SURFACE: eight distinct ground and verge crops reach both room materials")
	_check(effects, "SURFACE: irregular rock joins and wet reflections are limited to their intended dungeons")
	_check(grounded and props.size() == 16, "SURFACE: both props in each dungeon sit on the solid base while keeping the original footprint")
	_check(vessels.size() == 12, "SURFACE: all unillustrated breakables use distinct local skins")
	var bad := RealmArt.room("sylvana", "normal", "still_lake").duplicate(true)
	bad.surface.span = [1280, 0]
	var fallback := StageFloor.new()
	_check(fallback.build(bad, frame) and (fallback.material as ShaderMaterial).shader == StageFloor.PATTERNS.woodland,
		"SURFACE: zero tile period keeps a valid woodland floor")
	fallback.free()
