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
	_check(found.get(str(["poison_jar"])) == 12 and found.get(str(["poison_pool"])) == 12 and found.get(str(["lava_pool"])) == 12 and found.get(str(["oil_barrel", "blast_barrel"])) == 12, "DIFFICULTY: greenhouse and forge rooms really place all four groups %s" % str(found))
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
