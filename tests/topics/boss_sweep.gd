extends "res://tests/harness.gd"
## 首领阵亡时同房的敌人各走一次死亡流程。分别核对按怪物付经验、按房间付经验的两种地牢。

func _call_guard(master: Monster, stay := false) -> Underling:
	master._release(AttackDef.make({"kind": AttackDef.Kind.SUMMON, "monster": "t_guard", "summon_stay": stay, "summon_max": 4}))
	return master.living_underlings().back()

func _test_boss_sweep() -> void:
	var main := await _spawn()
	var game := _game(main)
	var p := game.player
	var layout := DungeonLayout.from_cells(CROSS, START, BOSS)
	layout.room(Vector2i.LEFT).lineup = ["ogre_boss", "slime"]
	layout.room(BOSS).lineup = ["ogre_boss", "slime", "slime"]
	await game.enter_dungeon(_make_dungeon("sweep", "Sweep", 1, 5), layout)
	await _step(2)
	var d := _dungeon(main)
	d.jump_to(Vector2i.LEFT)
	_pacify(main)
	var ordinary := d.room.monsters[0]
	var other := d.room.monsters[1]
	ordinary.exp = 0
	ordinary.drop_table = ""
	ordinary.die()
	_check(not other.is_dead() and d.room.live_monster_count() == 1, "SWEEP: a normal monster using the boss species does not clear a room")
	var zone := AttackDef.make({"kind": AttackDef.Kind.FIELD, "field_time": 0.5})
	var previous_zone := Field.open(d.room.arena, other, zone)
	d.jump_to(BOSS)
	var room := d.room
	var boss := room.monsters[0]
	var first := room.monsters[1]
	var guard := room.monsters[2]
	# 真正的召唤判定。首领和杂兵都能召，其中一只小弟又召一只，另有一只已经到期。
	MonsterDB._parse_monster({"id": "t_guard", "name": "Guard", "underling": true, "scene": "res://scenes/underling.tscn", "hp": 40,
		"attack": {"box": [5, 0, 126, 71], "damage": 4}})
	DropDB._parse_table({"id": "t_guard", "gear_chance": 0.0, "drops": [{"item": "slime_jelly", "chance": 1.0}],
		"gold": {"chance": 1.0, "amount": [2, 2]}}, DropDB.GoldRule.new())
	var child := _call_guard(boss)
	var grandchild := _call_guard(child)
	var stayer := _call_guard(guard, true)
	var expired := _call_guard(boss)
	expired.expire()
	var ally := Summon.call_(room.world, room.arena, p, AttackDef.make({"monster": "shadow_clone", "summon_time": 10.0}))
	_pacify(main)
	_check(MonsterDB.errors.is_empty() and DropDB.errors.is_empty() and room.live_monster_count() == 6 and boss.rank == Monster.Rank.BOSS,
		"SWEEP: six live enemies, including three summons")
	p.global_position = room.center
	p.facing = 1
	p.accuracy = 100.0
	for m in room.monsters:
		m.exp = 2
		m.drop_table = "t_guard"
		m.global_position = room.center + Vector2(95, 0)
	boss.exp = 5
	boss.drop_table = ""
	var deaths: Array[Entity] = []
	var results: Array[int] = []
	p.battle.entity_died.connect(func(e: Entity) -> void: deaths.append(e))
	game.dungeon_results.connect(func(log: RunLog) -> void: results.append(log.exp))
	first.take_hit(p, Hitbox.new(p, _lethal_def()))
	var previous_hp := first.hp
	_check(not boss.is_dead() and not guard.is_dead() and p.exp == 2 and room.arena.doors_locked, "SWEEP: killing a guard alone does not trigger the sweep")
	var arrow := Projectile.launch(room.world, room.arena, guard, AttackDef.make({"kind": AttackDef.Kind.SHOT, "range": 500.0}))
	var danger := Field.open(room.arena, boss, zone)
	var friendly := Field.open(room.arena, p, zone)
	var hit := Hitbox.new(p, _lethal_def())
	# 即使换房时留下失效的名单项，也只结算本房敌人。
	room.monsters.append_array([ally, other])
	p.battle._resolve([hit], room.arena, true)
	room.monsters.resize(room.monsters.size() - 2)
	_check(boss.is_dead() and guard.is_dead() and guard.hp == 0 and first.hp == previous_hp and room.live_monster_count() == 0 and hit.landed_count == 1,
		"SWEEP: boss dies inside an area hit, same-frame guards die without extra hits")
	_check(arrow.hitboxes.is_empty() and arrow.is_queued_for_deletion() and danger.hitboxes.is_empty() and danger.is_queued_for_deletion()
		and not friendly.hitboxes.is_empty() and not previous_zone.hitboxes.is_empty(),
		"SWEEP: only enemy projectiles and fields in the boss room disappear immediately")
	_check(child.is_dead() and grandchild.is_dead() and stayer.is_dead() and not expired.is_dead() and expired.is_gone(),
		"SWEEP: even nested followers die before dismissal, expired followers stay expired")
	_check(not other.is_dead() and not ally.is_dead() and not p.is_dead(), "SWEEP: the previous room, player and allied summon are untouched")
	_check(p.exp == 15 and game.run.exp == 15 and deaths.size() == 6 and p.quests.count("kill:t_guard") == 3 and p.quests.count("kill:slime") == 2,
		"SWEEP: ordinary per-kill XP, quest credit and one death per enemy")
	var loot := room.ground_items()
	var coins := room.ground_gold()
	_check(loot.size() == 5 and loot.all(func(it: GroundItem) -> bool: return it.dropped and it.stack.def.id == "slime_jelly")
		and coins.size() == 5 and coins.all(func(g: GroundGold) -> bool: return g.amount == 2),
		"SWEEP: each guard leaves its own material and gold in the room")
	boss.die()
	await _step(4)
	_check(results == [15] and d.is_cleared() and not room.arena.doors_locked and deaths.size() == 6 and room.ground_items().size() == 5,
		"SWEEP: one clear after all rewards, no duplicate loot on a repeated death")
	await _drop(main)
	DropDB._reset()
	DropDB.ensure_loaded()
	MonsterDB._reset()
	MonsterDB.ensure_loaded()

	# 首次温室走清房经验。只打首领，未碰过的随从照样记击杀，既不另付单怪经验也不漏结算。
	main = await _spawn()
	game = _game(main)
	p = game.player
	var garden := WorldDB.dungeon("forest_trail")
	await game.enter_dungeon(garden, FirstChapter.greenhouse(garden), WorldDB.difficulty(0))
	await _step(2)
	d = _dungeon(main)
	d.jump_to(d.layout.boss_cell)
	_pacify(main)
	room = d.room
	results.clear()
	game.dungeon_results.connect(func(log: RunLog) -> void: results.append(log.exp))
	room.monsters[0].die()
	_check(room.monsters.size() == 2 and room.monsters[1].is_dead() and p.exp == 0 and p.quests.count("kill:") == 2,
		"SWEEP: a boss death outside the hit loop still kills the untouched greenhouse guard, with no per-kill XP")
	await _step(4)
	_check(results == [32] and game.run.exp == 32 and p.exp == 32 and room.earned_exp == 32 and p.quests.count("clear:forest_trail") == 1,
		"SWEEP: real opening boss room pays its room budget exactly once before results")
	await _drop(main)
