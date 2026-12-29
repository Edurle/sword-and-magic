extends "res://tests/harness.gd"
## 怪物掉落。基础掉落表、首领按职业掉的装备、野外补给分开结算，预览与实物走同一个候选池。

func _test_hunts() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 156
	var bosses := ["strangler", "crimson_jaw", "longcry", "steelrender", "prism_sting", "sunken_song", "coilroot", "mud_king"]
	var kits := {
		"warrioress": ["bell_axe", "fault", "fervor"], "archer": ["grove_bow", "kestrel", "quiver"],
		"steamwright": ["brass_gauntlet", "governor", "furnace"], "sorceress": ["moon_staff", "inkwell", "orrery"],
	}
	for job: String in kits:
		var kit: Array = kits[job]
		var expected := [[kit[0]], [kit[1] + "_focus"], [kit[1] + "_ring"], [kit[2] + "_focus"], [kit[2] + "_ring"],
			[kit[1] + "_focus", kit[2] + "_focus"], [kit[1] + "_ring", kit[2] + "_ring"], [kit[0]]]
		var ok := true
		for i in bosses.size():
			var choices := DropDB.trophies(bosses[i], job)
			ok = ok and choices == expected[i]
			var seen := {}
			for n in 24:
				var rolls := DropDB.roll_hunt(bosses[i], job, Monster.Rank.BOSS, rng, 0.0 if n % 2 == 0 else 5.0)
				if rolls.is_empty():
					ok = false
					continue
				var gear := rolls[0]
				seen[gear.def.id] = true
				ok = ok and gear.count == 1 and choices.has(gear.def.id) and gear.def.attune == job and not gear.def.monster_drop \
					and not gear.affixes.is_empty() and gear.affixes.size() >= GearDB.line_range(gear.def).x and gear.affixes.size() <= GearDB.line_range(gear.def).y
				ok = ok and (rolls.size() == 1 if i < 5 else rolls.size() == 2 and rolls[1].def.id == "element_shard" and rolls[1].count == 1)
			ok = ok and seen.size() == choices.size()
		_check(ok, "HUNTS: all eight bosses match the preview, one class item with affixes at any drop rate, both paths roll and later bosses give a shard - " + job)
	var preview := DropDB.trophies("sunken_song", "hawk_eye")
	preview.clear()
	_check(DropDB.trophies("sunken_song", "hawk_eye") == ["kestrel_focus", "quiver_focus"] and DropDB.trophies("sunken_song", "missing").is_empty()
		and DropDB.roll_hunt("mud_king", "swordsman", Monster.Rank.BOSS, rng).is_empty() and DropDB.roll_hunt("strangler", "archer", Monster.Rank.ELITE, rng).is_empty(),
		"HUNTS: mutable preview copies, inherited path, unknown and unsupported jobs get nothing, only real bosses give trophies")
	var supplied := true
	for id: String in MonsterDB.ids():
		var m := MonsterDB.monster(id)
		if m.ally or m.drop_table == "ogre_boss" or id in bosses:
			continue
		var names := DropDB.provisions(id)
		var got := DropDB.roll_hunt(id, "archer", Monster.Rank.NORMAL, rng, 50.0)
		supplied = supplied and names.size() == 1 and got.size() == 1 and names[0] == got[0].def.id and got[0].def.type == ItemDef.Type.CONSUMABLE
	_check(supplied and DropDB.provisions("glow_beetle") == ["spark_salt"] and DropDB.provisions("slime") == ["moon_dew"]
		and DropDB.provisions("wind_hawk") == ["windfruit"] and DropDB.provisions("snare_vine") == ["ironroot"]
		and DropDB.provisions("shadow_clone").is_empty() and DropDB.provisions("crate").is_empty(),
		"HUNTS: all ordinary enemies including slimes have one ecological supply, not allies or breakables")
	var control := RandomNumberGenerator.new()
	control.seed = 120
	rng.seed = control.seed
	var matches := true
	for i in 256:
		var rank := Monster.Rank.ELITE if i % 2 == 1 else Monster.Rank.NORMAL
		var chance := 0.25 if i % 2 == 1 else 0.09
		var got := DropDB.roll_hunt("ogre", "archer", rank, rng, 1.3)
		matches = matches and got.size() == int(control.randf() < chance * 1.3)
	_check(matches, "HUNTS: normal and elite rates differ and the difficulty bonus is applied once")

	# 只打真正的温室首领。原有装备、掉落与经验照算，追加职业武器。拾取进本次结算，读档不重掷词条。
	Game.new_class = "warrioress"
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var garden := WorldDB.dungeon("forest_trail")
	await game.enter_dungeon(garden, FirstChapter.greenhouse(garden), WorldDB.difficulty(0))
	var d := _dungeon(main)
	d.jump_to(d.layout.boss_cell)
	_pacify(main)
	var room := d.room
	var boss := room.monsters[0]
	boss.take_hit(player, Hitbox.new(player, _lethal_def()))
	boss.die()
	await _step(55)
	var weapons: Array[GroundItem] = []
	var base_gear := 0
	for item in room.ground_items():
		if item.stack.def.id == "bell_axe":
			weapons.append(item)
		elif item.stack.def.type == ItemDef.Type.EQUIPMENT and item.stack.def.monster_drop:
			base_gear += 1
	_check(weapons.size() == 1 and base_gear > 0 and game.run.exp == 32 and d.is_cleared() and not game.run.loot.has("bell_axe"),
		"HUNTS: actual greenhouse kill pays one extra axe alongside base loot, room XP stays intact and an uncollected axe is not counted")
	var saved := {}
	if weapons.size() == 1:
		saved = weapons[0].stack.to_save()
		player.global_position = weapons[0].global_position
		player.try_pick_up()
	_check(saved.has("affixes") and game.run.loot.get("bell_axe") == 1 and game.save_game(), "HUNTS: picking up the class weapon records the drop and saves it")
	await _drop(main)
	main = await _spawn_saved()
	player = _player(main)
	var kept := false
	for ref in player.inventory.equipment_refs():
		var stack := player.inventory.stack_at(ref)
		if stack != null and stack.def.id == "bell_axe":
			kept = stack.to_save() == saved
	_check(kept and player.inventory.count_of("bell_axe") == 1, "HUNTS: exact rolled item survives the save round trip")
	await _drop(main)

	main = await _spawn_main()
	player = _player(main)
	player.set_base_class("archer")
	var silent := _spawn_monster(main, "mud_king", Vector2(600, 450))
	silent.rank = Monster.Rank.BOSS
	silent.drop_table = ""
	silent.die()
	_check(_room(main).ground_items().is_empty(), "HUNTS: disabling a drop table blocks the class item and shard too")
	var boosted := _spawn_monster(main, "ogre", Vector2(650, 450))
	boosted.difficulty = GameData.DifficultyDef.new()
	boosted.difficulty.drops = 20.0
	boosted.die()
	var supplies := _room(main).ground_items().filter(func(it: GroundItem) -> bool: return it.stack.def.id == "ironroot")
	_check(supplies.size() == 1, "HUNTS: an actual monster kill uses its definition and difficulty to add the provision")
	await _drop(main)

	# 校验探针。每个坏首领独立舍弃，合法的单一职业仍可保留。同一只怪不能重复配置补给。
	DropDB._reset()
	DropDB._parse({"gear": {"chance": 0, "level_window": 1, "rarities": [{"rarity": "common", "weight": 1}]}, "monsters": [],
		"trophies": [
			{"boss": "wrong", "slot": "weapon", "jobs": {"archer": ["bell_axe"]}},
			{"boss": "slot", "slot": "ring", "jobs": {"archer": ["grove_bow"]}},
			{"boss": "missing", "slot": "weapon", "jobs": {"archer": ["bogus"]}},
			{"boss": "twice", "slot": "weapon", "jobs": {"archer": ["grove_bow", "grove_bow"]}},
			{"boss": "invalid", "slot": "weapon", "jobs": {"archer": ["grove_bow"]}, "material": "windfruit"},
			{"boss": "strangler", "slot": "weapon", "jobs": {"archer": ["grove_bow"]}},
		],
		"provisions": [
			{"item": "iron_scrap", "chance": 0.1, "monsters": ["ogre"]},
			{"item": "ironroot", "chance": 100, "monsters": ["ogre"]},
			{"item": "moon_dew", "chance": 0.2, "monsters": ["slime", "slime"]},
			{"item": "moon_dew", "chance": 0.2, "typo": 1, "monsters": ["ogre"]},
		]})
	DropDB._loaded = true
	_check(DropDB.errors.size() == 9 and DropDB.hunt_ids() == ["strangler", "slime"] and DropDB.trophies("strangler", "hawk_eye") == ["grove_bow"],
		"HUNTS: bad jobs, slots, material, items, rates, duplicates and keys are rejected and isolated")
	DropDB._reset()
	DropDB.ensure_loaded()
	_check(DropDB.errors.is_empty() and MonsterDB.errors.is_empty() and DropDB.trophies("strangler", "archer") == ["grove_bow"], "HUNTS: real drop data reloads after probes")
	await _step(1)
