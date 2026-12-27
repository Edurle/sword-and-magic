extends "res://tests/harness.gd"
## 地图、掉落、拾取、分解和兑换共用同一份定义。验证职业继承与带词条的实例。
func _test_hunt_tables() -> void:
	HuntDB.ensure_loaded()
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HuntDB.PATH))
	var bad := raw.duplicate(true)
	bad.stones.war_echo.skill = "gale_nock"
	bad.regions.ignis.tables.slime = "nothing"
	bad.regions.sylvana.targets.forest_trail = "iron_sword"
	bad.outfits.dusk.unknown = 1
	HuntDB._parse(bad)
	_check(HuntDB.errors.size() >= 4 and HuntDB.finisher("war_echo").is_empty() and HuntDB.price("iron_sword") == 0
		and HuntDB.base_table("ashen_plain", "slime", "slime") == "slime", "HUNT TABLES: invalid bonuses, drops and techniques cannot leak in")
	HuntDB._parse({"other": true})
	_check(not HuntDB.errors.is_empty() and HuntDB.roll("forest_trail", "archer", Monster.Rank.BOSS, null).is_empty(), "HUNT TABLES: unrecognized config disables additional drops")
	HuntDB._parse(raw)
	_check(HuntDB.errors.is_empty(), "HUNT TABLES: valid referenced data after retry")
	var roster := {"warrioress":"war", "archer":"hunt", "steamwright":"steam", "sorceress":"moon"}
	var supplies := {}
	var relics := {}
	var rooms := 0
	for area in WorldDB.areas():
		var info := HuntDB.room_info(area.dungeons[0].id)
		var valid := ItemDB.item(info.supply).type == ItemDef.Type.CONSUMABLE and ItemDB.item(info.relic).type == ItemDef.Type.EQUIPMENT
		supplies[info.supply] = true
		relics[info.relic] = true
		for job: String in roster:
			var ids := {}
			for dungeon in area.dungeons:
				var id := HuntDB.target(dungeon.id, job)
				var item := ItemDB.item(id)
				var details := HuntDB.room_info(dungeon.id)
				valid = valid and details.supply == info.supply and details.relic == info.relic and item != null and not item.monster_drop \
					and JobDB.owns(job, item.attune) and HuntDB.price(id) == (8 if item.slot == "magic_stone" else 6)
				ids[id] = true
			valid = valid and ids.size() == 8 and ids.has(roster[job] + "_echo") and ids.has(roster[job] + "_guard")
		rooms += area.dungeons.size()
		_check(valid, "HUNT TABLES: six armor pieces plus two class stones in " + area.id)
	_check(rooms == 56 and supplies.size() == 7 and relics.size() == 7 and HuntDB.target("thunder_ruins", "hawk_eye") == "hunt_echo"
		and HuntDB.target("thunder_ruins", "missing").is_empty() and HuntDB.roll("missing", "archer", Monster.Rank.BOSS, null).is_empty(),
		"HUNT TABLES: 56 unique routes, seven provisions and relics, inherited professions and no phantom rooms")
	var valid := not ItemDB.item("training_sword").monster_drop
	for id: String in MonsterDB.ids():
		var table := MonsterDB.monster(id).drop_table
		if table == "slime":
			valid = valid and id.ends_with("slime")
		if table in ["ogre", "ogre_boss"]:
			valid = valid and id.begins_with("ogre")
	_check(valid and MonsterDB.monster("crystal_mite").drop_table == "shell" and MonsterDB.monster("strangler").drop_table == "thorn_lord",
		"HUNT TABLES: no more slime tables on flowers, ogre tables on forest bosses or starter swords in rolls")
	var gel := QuestDB.quest("gel_for_the_smith").goals[0]
	_check(QuestRoute.matches(gel, WorldDB.dungeon("forest_trail")) and not QuestRoute.matches(gel, WorldDB.dungeon("root_labyrinth"))
		and not QuestRoute.matches(gel, WorldDB.dungeon("ashen_plain")) and HuntDB.base_table("ashen_plain", "slime", "slime") == "shell"
		and HuntDB.base_table("sunken_crypt", "ogre_boss", "ogre_boss") == "realm_lord" and HuntDB.base_table("ashen_plain", "slime", "") == "",
		"HUNT TABLES: guidance honors actual regional identities and disabled tables")
	var rng := RandomNumberGenerator.new()
	rng.seed = 161
	for tier in 4:
		var diff := WorldDB.difficulty(tier)
		var good := true
		var counts := [0,0,0]
		for rank: int in [Monster.Rank.BOSS, Monster.Rank.ELITE, Monster.Rank.NORMAL]:
			for n in 1200:
				var seals := 0
				for stack in HuntDB.roll("thunder_ruins","archer",rank,diff,rng):
					match stack.def.id:
						"hunt_seal":
							seals += stack.count
						"hunt_echo":
							good = good and not stack.affixes.is_empty() and rank != Monster.Rank.NORMAL
							var line: Dictionary = stack.affixes[0]
							var bounds := GearDB.affix_range(GearDB.affix_entry(line.id), stack.def.level)
							good = good and (tier < 2 or line.value * 2 >= bounds.x + bounds.y) and (tier < 3 or line.value == bounds.y)
							counts[0 if rank == Monster.Rank.BOSS else 1] += 1
						"thorn_ring":
							good = good and rank == Monster.Rank.BOSS and not stack.affixes.is_empty()
							counts[2] += 1
						_:
							good = good and stack.def.id == "grove_tea"
				good = good and seals == (tier + 1 if rank == Monster.Rank.BOSS else 0)
		_check(good and absi(counts[0] - [15,21,30,40][tier]*12) < 50 and absi(counts[1] - [3,5,7,9][tier]*12) < 34
			and absi(counts[2] - [4,6,9,12][tier]*12) < 38, "HUNT TABLES: boss, elite and relic rolls at tier %d %s" % [tier, counts])

func _test_hunt_exchange() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	var main := await _spawn()
	var game := _game(main)
	var map := _world_map(main)
	var inv := game.player.inventory
	var room := WorldDB.dungeon("forest_trail")
	var locked := WorldDB.dungeon("poison_marsh")
	var id := HuntDB.target(room.id, "warrioress")
	var seal := ItemDB.item(HuntDB.SEAL)
	inv.add(seal, 5)
	_check(not inv.redeem_hunt(game, room, id) and inv.count_of(HuntDB.SEAL) == 5, "HUNT EXCHANGE: short one seal, no credit")
	inv.add(seal, 3)
	_check(not inv.redeem_hunt(game, locked, "war_guard") and not inv.redeem_hunt(game, room, "war_echo")
		and inv.count_of(HuntDB.SEAL) == 8, "HUNT EXCHANGE: locked or mismatched target cannot spend")
	game.open_world_map("sylvana")
	map._select_dungeon(room)
	await _step(5)
	_check(not map._redeem.disabled and map._hunt_row.get_child(0).stack.def.id == id and map._hunt_row.is_visible_in_tree(),
		"HUNT EXCHANGE: target and live controls present")
	await _mouse_click(map._redeem.get_global_rect().get_center())
	_check(inv.count_of(id) == 0 and inv.count_of(HuntDB.SEAL) == 8 and map._hunt_confirm > 0.0, "HUNT EXCHANGE: one click only confirms")
	map._select_dungeon(locked)
	_check(map._redeem.disabled and map._hunt_confirm == 0 and map._hunt_row.get_child(0).stack.def.id == "war_guard", "HUNT EXCHANGE: changing room cancels, locked stone preview only")
	map._select_dungeon(room)
	await _step(4)
	for i in 2:
		await _mouse_click(map._redeem.get_global_rect().get_center())
		await _step(2)
	var stack := inv.stack_at(_ref_of(inv, id))
	_check(stack != null and not stack.affixes.is_empty() and inv.count_of(id) == 1 and inv.count_of(HuntDB.SEAL) == 2 and map._redeem.disabled, "HUNT EXCHANGE: two clicks spend exactly six, issue random affixes")
	map.close()
	var dis := inv.disassemble(_ref_of(inv, id))
	_check(dis.got.get(HuntDB.SEAL) == 1 and inv.count_of(HuntDB.SEAL) == 3 and inv.count_of(id) == 0, "HUNT EXCHANGE: salvage refunds a single seal with the regular yield")
	inv.add(seal, 3)
	inv.add(ItemDB.item("iron_sword"), inv.room_for(ItemDB.item(id)))
	_check(not inv.redeem_hunt(game, room, id) and inv.count_of(HuntDB.SEAL) == 6 and inv.count_of(id) == 0, "HUNT EXCHANGE: a full bag does not burn seals")
	await _drop(main)
	main = await _spawn()
	game = _game(main)
	await game.enter_dungeon(room, FirstChapter.greenhouse(room), WorldDB.difficulty(0))
	var d := _dungeon(main)
	d.jump_to(d.layout.boss_cell)
	_pacify(main)
	var boss := d.room.monsters[0]
	var source := boss.hunt_dungeon
	boss.hp = 0
	boss.die()
	await _step(55)
	var drops := d.room.ground_items().filter(func(it: GroundItem) -> bool: return it.stack.def.id == HuntDB.SEAL)
	_check(drops.size() == 1 and source == room.id and game.player.inventory.count_of(HuntDB.SEAL) == 0, "HUNT EXCHANGE: only the real boss drops one physical seal after the sweep")
	if not drops.is_empty():
		game.player.global_position = drops[0].global_position
		game.player.try_pick_up()
	_check(game.run.loot.get(HuntDB.SEAL) == 1 and game.player.inventory.count_of(HuntDB.SEAL) == 1 and game.save_game(), "HUNT EXCHANGE: pickup credits results and inventory")
	await _drop(main)
	main = await _spawn_saved()
	_check(_player(main).inventory.count_of(HuntDB.SEAL) == 1, "HUNT EXCHANGE: banked seal survives reload")
	await _drop(main)
	Game.dev_mode = dev

func _press_move(p: Player, id: String) -> AttackDef:
	var move := SkillDB.attack(SkillDB.skill(id), 1)
	p.arts.apply(move, false)
	p.arts.prepare(move, p)
	return move

func _charge(p: Player) -> void:
	for id: String in ["rising_slash", "triple_slash"]:
		p.arts.contact(p, _press_move(p, id))

func _test_hunt_chains() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	for slot in range(5, 9):
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/builds/character_%d.json" % slot))
		var save := SaveDB.sanitize(raw)
		var job: String = save.player["class"]
		Game.new_class = job
		var main := await _spawn_main()
		var p := _player(main)
		p.apply_save(save.player)
		var inv := p.inventory
		inv.unequip("support")
		inv.unequip("ring")
		for room in ["thunder_ruins", "poison_marsh"]:
			var id := HuntDB.target(room, job)
			var rule := HuntDB.finisher(id)
			inv.add(ItemDB.item(id))
			_check(inv.equip_from(_ref_of(inv, id)) and p.arts.finisher == rule, "HUNT CHAIN: attuned to " + id)
			for pair: Array in [["rising_slash", "triple_slash"], ["triple_slash", "rising_slash"]]:
				var skill: String = rule.skill
				var neutral := _press_move(p, skill)
				var first := _press_move(p, pair[0])
				p.arts.contact(p, first)
				p.arts.contact(p, first)
				p.arts.contact(p, _press_move(p, pair[0]))
				var single: bool = p.arts._moves.is_empty() and p.arts.charge_window(p) == 0 and not neutral.gear_cast.get("charged", false)
				var follow := _press_move(p, pair[1])
				p.arts.contact(p, follow)
				var armed := p.arts.charge_window(p) > 0.0 and p.arts.can_link(follow, skill, p)
				var expiry := p.arts._charged_until
				p.arts.rebuild(inv, job)
				p.arts.contact(p, _press_move(p, pair[0]))
				_check(p.arts._charged_until == expiry and expiry > Engine.get_physics_frames(), "STONE: unrelated casts and bag updates do not consume or extend charge " + id)
				var third := _press_move(p, skill)
				var last: AttackDef = third if third.segments.is_empty() else third.segments.back()
				var changed := last.afterwave == rule
				if rule.pattern == "fan":
					changed = third.spread > 0 and third.pierce and neutral.spread == 0
				elif rule.pattern == "return":
					changed = third.returning and not neutral.returning
				p.arts.contact(p, third)
				_check(single and armed and changed and third.gear_cast.get("charged", false) and p.arts.charge_window(p) == 0.0
					and not _press_move(p, skill).gear_cast.get("charged", false) and p.arts._seed.is_empty(), "STONE: one enhanced cast, free order and no other gear " + id)
			var stale := _press_move(p, "rising_slash")
			inv.unequip("magic_stone")
			inv.equip_from(_ref_of(inv, id))
			_press_move(p, "triple_slash") # 同房间的新攻击已起手，仍不能让旧弹触发充能。
			p.arts.contact(p, stale)
			_check(p.arts._seed.is_empty(), "STONE: no carryover from a projectile cast before a swap " + id)
			var branch := _press_move(p, "triple_slash")
			branch.branch = true
			p.arts.contact(p, branch)
			_check(p.arts._seed.is_empty(), "STONE: no charge from derived hits " + id)
			p.arts.contact(p, _press_move(p, "rising_slash"))
			p.arts._seed_until = Engine.get_physics_frames()
			p.arts.contact(p, _press_move(p, "triple_slash"))
			_check(p.arts.charge_window(p) == 0, "STONE: no charge on exact timeout " + id)
			p.arts.clear_chain()
			_charge(p)
			p.arts._charged_until = Engine.get_physics_frames()
			_check(not _press_move(p, rule.skill).gear_cast.get("charged", false), "STONE: deadline expires on " + id)
			_charge(p)
			inv.unequip("magic_stone")
			_check(p.arts.charge_window(p) == 0 and p.arts.finisher.is_empty(), "STONE: removing stone resets " + id)
		if job == "warrioress":
			inv.equip_from(_ref_of(inv, "war_echo"))
			for group: String in ["dawn","dusk"]:
				for piece in ItemDB.item_set(group).items:
					inv.add(piece)
					inv.equip_from(_ref_of(inv, piece.id))
				var active: bool = inv.set_counts().get(group) == 3
				_charge(p)
				p.skills.set_cooldown("bell_cleave", 10, 10)
				p.hp = 1
				p.mp = 0
				var move := _press_move(p,"bell_cleave")
				p.arts.contact(p, move)
				p.arts.contact(p, move.segments.back())
				var dawn := group == "dawn"
				_check(active and is_equal_approx(p.skills.cooldown_left("bell_cleave"), 7.0 if dawn else 10.0)
					and p.hp == (1 if dawn else 1 + ceili(p.max_hp * 0.06)) and p.mp == (0.0 if dawn else float(ceili(p.max_mp * 0.1))),
					"HUNT CHAIN: three piece perk exactly once across two segments " + group)
				_charge(p)
				inv.unequip("bracelet")
				_check(p.arts.charge_window(p) == 0 and p.arts._armor.is_empty(), "HUNT CHAIN: losing third piece clears bonus " + group)
		await _drop(main)
	Game.dev_mode = dev

func _test_hunt_claim() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	var main := await _spawn()
	var game := _game(main)
	var results: ClearUI = main.get_node("ClearUI")
	var p := game.player
	var inv := p.inventory
	var first := WorldDB.dungeon("forest_trail")
	await game.enter_dungeon(first, FirstChapter.greenhouse(first), WorldDB.difficulty(0))
	var d := _dungeon(main)
	d.jump_to(d.layout.boss_cell)
	_pacify(main)
	var room := d.room
	var own := GroundItem.place(room.world, room.arena, room.center, ItemStack.new(ItemDB.item("sky_wine")))
	var reward := HuntDB.gear("war_echo")
	var actual := GroundItem.place(room.world, room.arena, room.center, reward, true)
	var coins := GroundGold.place(room.world, room.arena, room.center + Vector2(303, 0), 517)
	game.collect_boss_spoils()
	_check(game.boss_spoils().is_empty() and inv.count_of("war_echo") == 0 and not coins.is_queued_for_deletion(), "HUNT CLAIM: no vacuum while the fight is still active")
	p.global_position = room.center + Vector2(-280, 0)
	var boss := room.monsters[0]
	boss.hp = 0
	boss.die()
	await _step(65)
	var pending := game.boss_spoils()
	_check(results.is_open() and not results._pick_all.disabled and actual in pending and coins in pending and own not in pending
		and game.run.loot_count("war_echo") == 0, "HUNT CLAIM: show actual drops separate from already received items, exclude player discards")
	var sword := ItemDB.item("iron_sword")
	inv.add(sword, inv.room_for(sword) - 1)
	var gold := inv.gold
	var amount := 0
	for drop in pending:
		if drop is GroundGold:
			amount += drop.amount
	await _mouse_click(results._pick_all.get_global_rect().get_center())
	await _step(3)
	_check(inv.stack_at(_ref_of(inv, "war_echo")) == reward and game.run.loot_count("war_echo") == 1 and game.run.loot_count("bell_axe") == 0
		and game.run.loot_count("hunt_seal") == 1 and inv.gold == gold + amount, "HUNT CLAIM: one free slot takes the exact hunt reward first and credits all remaining currency")
	_check(results._left_behind and not game.boss_spoils().is_empty() and is_instance_valid(own) and own in room.ground_items() and inv.count_of("sky_wine") == 0,
		"HUNT CLAIM: partial claim leaves excess loot on the floor without touching discarded food")
	inv.take_items("iron_sword", inv.count_of("iron_sword"))
	await _mouse_click(results._pick_all.get_global_rect().get_center())
	game.collect_boss_spoils()
	await _step(2)
	_check(results._pick_all.disabled and game.boss_spoils().is_empty() and game.run.loot_count("bell_axe") == 1
		and inv.gold == gold + amount and game.run.loot_count("hunt_seal") == 1 and is_instance_valid(own) and room.ground_items() == [own], "HUNT CLAIM: repeat completes only the uncollected part with no duplicates")
	await _drop(main)
	Game.dev_mode = dev
