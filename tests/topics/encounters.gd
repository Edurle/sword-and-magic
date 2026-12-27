extends "res://tests/harness.gd"
## 同一路径按难度实际建房，检查怪物、地形、首领、清房，不能只看配置。
func _preview_room(main: Node2D, layout: DungeonLayout, name: String, grade: int, number: int, key: int, populate := true) -> Room:
	var r: Room = load("res://scenes/room.tscn").instantiate()
	r.def = WorldDB.dungeon(name)
	r.difficulty = WorldDB.difficulty(grade)
	r.level = r.def.monster_level(r.difficulty)
	main.add_child(r)
	r.build(layout, Vector2i(number, 0), key, populate)
	return r

func _interactive(room: Room) -> Array[String]:
	var ids: Array[String] = []
	for b in room.breakables:
		if b.def.spill != null:
			ids.append(b.def.id)
	for t in room.traps:
		ids.append(t.def.id)
	return ids

func _test_encounters() -> void:
	var main := await _spawn()
	var path: Array[Vector2i] = []
	for i in 6:
		path.append(Vector2i(i, 0))
	var layout := DungeonLayout.from_cells(path, path[0], path[-1])
	layout.room(path[4]).kind = RoomDef.Kind.ELITE
	var valid := WorldDB.errors.is_empty()
	for area in WorldDB.areas():
		valid = valid and MonsterDB.has(area.shooter) and area.encounters.size() >= 2 and not RealmArt.enemy(area.id, area.shooter).is_empty()
	_check(valid, "DIFFICULTY: each region supplies encounter choices and an illustrated ranged unit")
	var profiles := true
	var values := true
	var squad := true
	var clear := true
	for grade in 4:
		var d := WorldDB.difficulty(grade)
		profiles = profiles and not d.hint.is_empty() and d.tactics.get("environment") == (grade > 0) and d.tactics.get("team") == (grade >= 2) and d.tactics.get("orders") == (grade == 3)
		var r := _preview_room(main, layout, "forest_trail", grade, 4, 412)
		var ranged := 0
		for m in r.monsters:
			if m.keep_distance > 0.0:
				ranged += 1
		squad = squad and ranged == (1 if grade >= 2 else 0) and (grade != 3 or r.monsters.size() >= 3)
		clear = clear and _interactive(r).is_empty()
		r.free()
		r = _preview_room(main, layout, "forest_trail", grade, 5, 412)
		var boss := r.monsters[0]
		values = values and boss.rank == Monster.Rank.BOSS and boss.max_hp == roundi(boss.def.hp * [1.0, 1.15, 1.35, 1.6][grade])
		clear = clear and _interactive(r).is_empty()
		r.free()
		var slime := MonsterDB.spawn("slime")
		Room.scale_monster(slime, 1 + d.level_bonus, d)
		values = values and slime.max_hp == [30, 32, 35, 36][grade] and slime.attack.damage == [6, 6, 7, 8][grade]
		slime.free()
	_check(profiles, "DIFFICULTY: terrain starts on Expert, teamwork on Master and orders only on King")
	_check(values, "DIFFICULTY: bosses and troops scale separately without double-counting the reward level")
	_check(squad, "DIFFICULTY: elite rooms keep the leader and mix a shooter into the two highest grades")
	_check(clear, "DIFFICULTY: no extra terrain under bosses or during elite orders")
	var found := {}
	var safe := true
	var repeatable := true
	var old := true
	for key in 12:
		for id: String in ["forest_trail", "ashen_plain", "sunken_crypt"]:
			for step in [1, 2, 3]:
				var room := _preview_room(main, layout, id, 0, step, key)
				safe = safe and _interactive(room).is_empty()
				room.free()
				room = _preview_room(main, layout, id, 1, step, key)
				var list := _interactive(room)
				if id == "sunken_crypt":
					for entry in list:
						old = old and entry in ["spike_trap", "needle_trap"]
				elif step == 3:
					safe = safe and list.is_empty()
				if not list.is_empty():
					found[str(list)] = found.get(str(list), 0) + 1
				var gates := room.door_keep_outs()
				var zones: Array[Rect2] = []
				for b in room.breakables:
					if b.def.spill != null:
						var size := b.def.spill.size
						zones.append(Rect2(b.foot() - 0.5 * size, size))
				for t in room.traps:
					if t is EnvironmentTrap:
						zones.append(t.area())
				for zone in zones:
					safe = safe and room.arena.ground_rect().encloses(zone)
					for door in gates:
						safe = safe and not zone.intersects(door)
				room.free()
				if key == 1:
					room = _preview_room(main, layout, id, 1, step, key)
					repeatable = repeatable and list == _interactive(room)
					room.free()
	_check(safe and repeatable, "DIFFICULTY: repeatable groups, free door landings, no Normal hazards and a plain third room")
	_check(old and (found.has(str(["spike_trap"])) or found.has(str(["needle_trap"]))), "DIFFICULTY: the crypt uses only its authored spike traps on Expert")
	_check(found.get(str(["poison_jar"])) == 12 and found.get(str(["briar_snare"])) == 12 and found.get(str(["lava_pool"])) == 12 and found.get(str(["steam_vent"])) == 12, "DIFFICULTY: greenhouse and forge rooms really place all four groups %s" % str(found))
	var revisit := _preview_room(main, layout, "ashen_plain", 3, 2, 412, false)
	_check(_interactive(revisit).is_empty() and revisit.monsters.is_empty(), "DIFFICULTY: cleared rooms never regenerate hazards or their rewards")
	revisit.free()
	var invalid := WorldDB.difficulty(2).tactics.duplicate(true)
	invalid.first = [-1.0, 1.0]
	var before := WorldDB.errors.size()
	var rejected := WorldDB._parse_tactics(invalid, "probe").is_empty()
	invalid.first = "fast"
	rejected = rejected and WorldDB._parse_tactics(invalid, "probe").is_empty()
	var bad := WorldDB._parse_encounters([{"trap": "missing"}, {"props": ["blast_barrel", "missing"]}], "probe")
	_check(rejected and bad.is_empty() and WorldDB.errors.size() == before + 4, "DIFFICULTY: reject malformed timing and incomplete terrain without spawning partial groups")
	WorldDB._reset()
	WorldDB.ensure_loaded()
	await _drop(main)
	# 四个职业都从新档入场，按实际普攻键。近战和不穿透的飞行物都能用罐子。
	for job: String in ["warrioress", "sorceress", "archer", "steamwright"]:
		Game.new_class = job
		main = await _spawn_main()
		await _clear_field(main)
		var hero := _player(main)
		var at := _at(main, Vector2(665, 440))
		hero.reset(at - Vector2(145, 0))
		hero.facing = 1
		var jar := _spawn_breakable(main, "poison_jar", at)
		await _press("attack")
		await _step(41)
		var traps := hero.battle.traps
		_check(hero.class_id == job and not is_instance_valid(jar) and traps.size() == 1 and traps[0].def.id == "poison_pool", "DIFFICULTY: %s breaks a jar using the real attack key" % job)
		await _drop(main)

## 七种地形随实体的脚底判定。直接推进战斗层时钟，检验脉冲、位移和跳出的边界。
func _test_region_surfaces() -> void:
	var main := await _spawn_main()
	await _clear_field(main)
	var p := _player(main)
	var field := p.battle
	var at := _at(main, Vector2(645, 482))
	p.reset(at)
	var foe := _spawn_monster(main, "slime", Vector2(645, 482))
	foe.max_hp = 1000
	foe.hp = 1000
	var vine := _spawn_trap(main, "briar_snare")
	p.global_position.x += 310
	foe.height = 50
	field._tick_traps(9)
	_check(vine.state == Trap.State.ARMED, "TERRAIN: no timer or airborne contact can spring the pressure snare")
	foe.height = 0
	field._tick_traps(0.01)
	_check(vine.state == Trap.State.WARN and foe.hp == 1000 and field.ground_speed(foe) == 1, "TERRAIN: an enemy alone trips the vines without an early hit")
	field._tick_traps(vine.def.warn)
	_check(foe.hp == 960 and is_equal_approx(field.ground_speed(foe), 0.45) and p.hp == p.max_hp, "TERRAIN: thorns bind and hurt only the occupied side")
	foe.height = 40
	_check(field.ground_speed(foe) == 1, "TERRAIN: jumping clears the bramble snare")
	foe.height = 0
	field._tick_traps(vine.def.active)
	field._tick_traps(vine.def.interval - 0.02)
	_check(vine.state == Trap.State.COOLDOWN and field.ground_speed(foe) == 1, "TERRAIN: snare releases its victim before rearming")
	field._tick_traps(0.03)
	_check(vine.state == Trap.State.ARMED, "TERRAIN: a stepped snare fully rearms")
	vine.free()

	p.reset(at)
	var steam := _spawn_trap(main, "steam_vent")
	p.height = 34
	steam._enter(Trap.State.WARN)
	field._tick_traps(steam.def.warn)
	_check(p.hp == p.max_hp and foe.vz == steam.def.launch and foe.hp == 820,
		"TERRAIN: a jumping hero avoids the pressure vent while the grounded target is launched")
	steam.free()
	p.reset(at)
	foe.reset(at - Vector2(135, 0))
	var rail := _spawn_trap(main, "tesla_rail") as RegionalTerrain
	rail._enter(Trap.State.WARN)
	field._tick_traps(rail.def.warn)
	_check(rail.live_cell() == 0 and foe.hp == 840 and p.hp == p.max_hp, "TERRAIN: lightning starts on the left and the central panel is safe")
	foe.global_position = at
	field._tick_traps(rail.def.pulse)
	_check(rail.live_cell() == 1 and foe.hp == 840 and p.hp < p.max_hp, "TERRAIN: the middle panel fires once and a moving target cannot be hit twice")
	p.reset(at)
	var last := _spawn_monster(main, "slime", Vector2(786, 482))
	field._tick_traps(rail.def.pulse)
	_check(rail.live_cell() == 2 and last.hp < last.max_hp and p.hp == p.max_hp, "TERRAIN: the right panel fires after the middle is safe")
	field._tick_traps(rail.def.pulse)
	_check(rail.state == Trap.State.ARMED and rail.live_cell() == -1, "TERRAIN: the rail stops after its three beats")
	rail.free()

	var ice := _spawn_trap(main, "glaze_ice")
	p.velocity = Vector2(360, 0)
	p._move(0.02)
	var start := p.global_position
	p.velocity = Vector2(0, -85)
	p._move(0.05)
	_check(p.global_position.x > start.x + 10 and is_equal_approx(p.global_position.y, start.y - 4.25), "TERRAIN: ice carries horizontal momentum but leaves depth steering precise")
	p.height = 20
	_check(field.floor_velocity(p, 0.02) == p.velocity, "TERRAIN: an ice jump sheds drift")
	p.height = 0
	_check(field.floor_velocity(p, 0.02) == p.velocity, "TERRAIN: landing does not revive lost momentum")
	p.velocity = Vector2(-300, 0)
	var run := field.floor_velocity(p, 0.22)
	p.velocity = Vector2.ZERO
	p.state = Entity.State.ATTACK
	_check(run.x == -300 and field.floor_velocity(p, 0.03) == Vector2.ZERO, "TERRAIN: attacking brakes from a full stride on ice")
	ice.free()
	p.reset(at)
	var gust := _spawn_trap(main, "crosswind")
	gust._enter(Trap.State.WARN)
	field._tick_traps(gust.def.warn)
	p._move(0.05)
	_check(p.global_position.x > at.x and p.hp == p.max_hp, "TERRAIN: a tailwind carries the player without damage")
	p.super_armor = true
	_check(field.floor_velocity(p, 0.05) == Vector2.ZERO, "TERRAIN: armor braces against wind")
	p.super_armor = false
	field._tick_traps(gust.def.active)
	gust._enter(Trap.State.WARN)
	field._tick_traps(gust.def.warn)
	_check(field.floor_velocity(p, 0.05).x < 0 and field.floor_velocity(foe, 0.05).x < 0, "TERRAIN: the next gust reverses for both factions")
	gust.free()

	p.reset(at)
	var eye := _spawn_trap(main, "tide_eye")
	p.global_position.x += 140
	eye._enter(Trap.State.WARN)
	var before := p.global_position
	p._move(0.05)
	_check(p.global_position.x < before.x and p.hp == p.max_hp and p.knockback == Vector2.ZERO, "TERRAIN: the warning pulls towards the eye without damage or leftover knockback")
	p.super_armor = true
	_check(field.floor_velocity(p, 0.05) == Vector2.ZERO, "TERRAIN: armor anchors against the current")
	p.super_armor = false
	foe.reset(at)
	field._tick_traps(eye.def.warn)
	_check(foe.hp == 800 and p.hp == p.max_hp, "TERRAIN: only the marked inner eye deals damage")
	eye.free()

	p.reset(at)
	var sand := _spawn_trap(main, "sinking_sand")
	_check(field.ground_speed(p) == 1, "TERRAIN: sand starts at full speed")
	field.floor_velocity(p, 0.675)
	_check(is_equal_approx(field.ground_speed(p), 0.71) and field.ground_speed(foe) == 1, "TERRAIN: partial sinking is per occupant")
	field.floor_velocity(p, 3)
	_check(is_equal_approx(field.ground_speed(p), 0.42), "TERRAIN: deep sand never immobilizes")
	p.height = 1
	field.floor_velocity(p, 0.01)
	p.height = 0
	_check(field.ground_speed(p) == 1, "TERRAIN: leaping out releases sand immediately")
	field.floor_velocity(p, 1)
	p.global_position.x += 305
	field.floor_velocity(p, 0.01)
	p.global_position = at
	_check(field.ground_speed(p) == 1, "TERRAIN: sand forgets a runner who leaves its edge")
	field.floor_velocity(p, 1)
	field.clear_environment(p.arena)
	_check(sand.is_queued_for_deletion() and field.ground_speed(p) == 1, "TERRAIN: room clear releases even a permanent surface before deletion")
	var errors := TrapDB.errors.size()
	var bad := TrapDB._parse_trap({"id":"broken", "size":[90,34], "environment":"relay", "active":2, "pulse":0.4})
	_check(bad == null and TrapDB.errors.size() == errors + 1, "TERRAIN: reject a lightning cycle that does not match three pulses")
	TrapDB._reset()
	TrapDB.ensure_loaded()
	await _drop(main)

func _test_terrain_rooms() -> void:
	var main := await _spawn()
	var path: Array[Vector2i] = []
	for n in 7:
		path.append(Vector2i(n, 0))
	var layout := DungeonLayout.from_cells(path, path[0], path[-1])
	var signatures: Array[String] = []
	var zones := 0
	var lanes := true
	var unique := true
	var quiet := true
	var rotation := true
	for a in WorldDB.areas():
		var name: String = a.dungeons[1].id
		var id: String = a.encounters[0].trap
		unique = unique and id not in signatures and not TrapDB.trap(id).hint.is_empty()
		signatures.append(id)
		var spare := {}
		for key in 6:
			layout.rng_seed = key
			var grade := 1 + key % 3
			var room := _preview_room(main, layout, name, grade, 1, key)
			if room.traps.size() == 1 and room.traps[0] is RegionalTerrain and room.traps[0].def.id == id:
				zones += 1
				var r := room.traps[0].area()
				lanes = lanes and room.arena.ground_rect().encloses(r) and r.size.y + 106 <= room.arena.size.y
				for door in room.door_keep_outs():
					lanes = lanes and not r.intersects(door)
			room.free()
			room = _preview_room(main, layout, name, grade, 2, key)
			var second := _interactive(room)
			spare[str(second)] = true
			room.free()
			var fourth := _preview_room(main, layout, name, grade, 4, key)
			var fifth := _preview_room(main, layout, name, grade, 5, key)
			var later := [_interactive(fourth), _interactive(fifth)]
			rotation = rotation and later.has([id]) and not later.has(second) and not later.has([])
			fourth.free()
			fifth.free()
			room = _preview_room(main, layout, name, grade, 3, key)
			quiet = quiet and _interactive(room).is_empty()
			room.free()
			room = _preview_room(main, layout, name, 0, 1, key)
			quiet = quiet and _interactive(room).is_empty()
			room.free()
		rotation = rotation and spare.size() == a.encounters.size() - 1 and not spare.has("[]")
	_check(unique and signatures.size() == 7 and zones == 42, "TERRAIN ROOMS: seven signature surfaces are reachable on all three higher difficulties [%d]" % zones)
	_check(lanes, "TERRAIN ROOMS: full footprint fits, clear of doors with an escape lane")
	_check(rotation and quiet, "TERRAIN ROOMS: secondary groups vary by seed and every third encounter stays plain, as does Normal")
	var game := _game(main)
	var map := _world_map(main)
	var tower := WorldDB.dungeon("tower_base")
	game.open_world_map("strum")
	map._select_dungeon(tower)
	_check(map._terrain.text.is_empty(), "TERRAIN ROOMS: no terrain tip for Normal")
	game.cleared[tower.id] = 1
	map._select_dungeon(tower)
	await _step(2)
	_check(map._terrain.is_visible_in_tree() and map._terrain.text.begins_with("Thunder Rail") and Rect2(0,0,1280,720).encloses(map._terrain.get_global_rect()), "TERRAIN ROOMS: Expert shows a localized counterplay tip for the selected zone")
	I18n.set_locale("zh_CN")
	await _step(2)
	_check(map._terrain.text.begins_with("逐格雷轨"), "TERRAIN ROOMS: changing languages updates the special terrain")
	await _mouse_click(map.back_button().get_global_rect().get_center())
	_check(not map._terrain.is_visible_in_tree(), "TERRAIN ROOMS: no stale advice on the world overview")
	I18n.set_locale("en")
	map.close()
	await _drop(main)

## 用真实布局种子挑第二间普通战斗房。允许狭小房间整组略过，但不能留下半组或让怪物卡在实体里。
func _test_collapse_routes() -> void:
	var main := await _spawn()
	var found := {}
	var kinds := {}
	var samples := 0
	var safe := true
	var paired := true
	var clear := true
	for area in WorldDB.areas():
		var dungeon: GameData.DungeonDef = area.dungeons[1]
		for key in range(2, 12):
			var layout := DungeonLayout.generate(dungeon.room_count, dungeon.grid_size, key, dungeon.elite_rooms, dungeon.event_rooms)
			var slot := 0
			for cell: Vector2i in layout.distances_from(layout.start_cell):
				if cell == layout.start_cell or cell == layout.boss_cell or layout.room(cell).kind != RoomDef.Kind.NORMAL:
					continue
				slot += 1
				if slot != 2:
					continue
				var r: Room = load("res://scenes/room.tscn").instantiate()
				r.def = dungeon
				r.difficulty = WorldDB.difficulty(1 + key % 3)
				r.level = dungeon.monster_level(r.difficulty)
				main.add_child(r)
				r.build(layout, cell, hash([key,cell.x,cell.y]), true)
				var props: Array[Breakable] = []
				var special := false
				for b in r.breakables:
					if b.def.spill != null:
						props.append(b)
						if b.def.spill.environment in TrapDef.COLLAPSES:
							kinds[b.def.spill.environment] = true
							special = true
				if special:
					samples += 1
					found[area.id] = true
					paired = paired and props.size() == 2
					for b in props:
						var size := b.def.spill.size
						var zone := Rect2(b.foot() - size * 0.5, size)
						safe = safe and r.arena.ground_rect().encloses(zone) and size.y + 106.0 <= r.arena.size.y
						for door in r.door_keep_outs():
							safe = safe and not zone.intersects(door)
						if b.def.blocking:
							for m in r.monsters:
								clear = clear and not b.footprint().intersects(m.footprint_at(m.global_position))
						if b.def.spill.environment not in ["bell", "blast", "rubble", "shards"]:
							continue
						var wave := HitArea.ellipse(0, 0, size.x / 2, size.y / 2)
						for other in props:
							if b != other:
								paired = paired and not b.footprint().intersects(other.footprint()) and wave.meets_circle(b.foot(), 1, other.foot(), other.circle_radius())
				r.free()
				break
	_check(found.size() == 7 and kinds.size() == 3, "COLLAPSE ROOMS: all regions and three structures appear in generated layouts [%d rooms, %s]" % [samples, str(found)])
	_check(safe and clear, "COLLAPSE ROOMS: no monster stuck in a solid prop, door zones and bypass lane clear")
	_check(paired, "COLLAPSE ROOMS: each shock reaches its partner without the two props overlapping")
	await _drop(main)

## 在实际地牢配置中找完整组合。怪物造价、纵深、难度和物件组均由房间生成器决定。
func _test_scenery_pairs() -> void:
	var main := await _spawn()
	var path: Array[Vector2i] = [Vector2i.ZERO, Vector2i.RIGHT, Vector2i(2,0), Vector2i(3,0)]
	var layout := DungeonLayout.from_cells(path, path[0], path[3])
	for row: Array in [["quicksand_ruins",1,"ogre","weak_wall"], ["tower_base",2,"backliner","blast_barrel"], ["ashen_plain",2,"ember_slime","oil_barrel"]]:
		var matched := -1
		for seed_id in range(1, 50):
			layout.rng_seed = seed_id
			var r := _preview_room(main,layout,row[0],row[1],2,hash([seed_id,2,0]))
			var ids := _interactive(r)
			if not ids.is_empty() and ids[0] == row[3]:
				for m in r.monsters:
					if m.def.id == row[2] and m.tactics != null:
						matched = seed_id
			r.free()
			if matched >= 0:
				break
		_check(matched >= 0, "SCENERY PAIR: %s naturally places %s near %s [seed %d]" % [row[0],row[2],row[3],matched])
	await _drop(main)

func _test_squad_rooms() -> void:
	var main := await _spawn()
	var path: Array[Vector2i] = [Vector2i.ZERO,Vector2i.RIGHT,Vector2i(2,0),Vector2i(3,0)]
	var layout := DungeonLayout.from_cells(path,path[0],path[3])
	for row: Array in [["chainway","mirage_slime"],["crystal_roots","bark_cantor"],["quicksand_ruins","ogre"]]:
		var matched := -1
		for seed_id in range(1, 80):
			layout.rng_seed = seed_id
			var room := _preview_room(main,layout,row[0],2,2,hash([seed_id,2,0]))
			var ids: Array[String] = []
			for m in room.monsters:
				if m.tactics != null and m.tactics.squad != null:
					ids.append(m.def.id)
			if row[1] in ids and "backliner" in ids:
				matched = seed_id
			room.free()
			if matched >= 0:
				break
		_check(matched >= 0, "SQUAD ROOMS: %s can spawn %s with a shooter [seed %d]" % [row[0],row[1],matched])
	await _drop(main)

## 由真实的地牢和身份挑专招，不修改名单。森林有八种精英，其他六区的食人魔也应有当地招式。
func _test_elite_regions() -> void:
	var main := await _spawn()
	var path: Array[Vector2i] = [Vector2i.ZERO,Vector2i.RIGHT,Vector2i(2,0),Vector2i(3,0)]
	var layout := DungeonLayout.from_cells(path,path[0],path[3])
	layout.room(path[2]).kind = RoomDef.Kind.ELITE
	var cases := {"forest_trail":"thorn","bloomway":"thorn","elder_canopy":"sand","thunder_ruins":"chime","crystal_roots":"thorn","still_lake":"soul","root_labyrinth":"chime","poison_marsh":"sand",
		"ashen_plain":"kiln","tower_base":"storm","frostwhisper_wood":"rime","chainway":"chime","sunken_crypt":"soul","quicksand_ruins":"sand"}
	for id: String in cases:
		var valid := true
		for grade in 4:
			var room := _preview_room(main,layout,id,grade,2,412)
			var found := false
			for m in room.monsters:
				var elite := m.rank == Monster.Rank.ELITE
				found = found or elite
				valid = valid and m.tactics != null and m.tactics.specialty == (cases[id] if elite and grade > 0 else "")
			valid = valid and found
			room.free()
		_check(valid,"ELITE REGION: %s assigns the regional technique only to elites above Normal" % id)
	await _drop(main)
