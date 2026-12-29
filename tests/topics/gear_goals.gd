extends "res://tests/harness.gd"
## 同一目标跨存档，拾取、结算、兑换三种来源不能相互冒计。
const JOB := "warrioress"
const FIRST := "forest_trail"
const ID := "trophy_forest_trail"

func _test_gear_goals_filter() -> void:
	var g := GearGoals.new()
	var signals := [0]
	g.changed.connect(func(): signals[0] += 1)
	for invalid: String in ["gone", "kestrel_focus", HuntDB.SEAL]:
		g.toggle(invalid, JOB)
	g.track(ID, "ashen_plain", 0, JOB)
	g.track("iron_sword", FIRST, 3, JOB)
	g.track(ID, FIRST, -1, JOB)
	_check(signals[0] == 0 and g.to_save().is_empty(), "GOALS: wrong job, material, wrong stage and impossible tiers all ignored")
	g.toggle("bell_axe", JOB)
	g.track(ID, FIRST, 0, JOB)
	g.note_pickup(ID, FIRST, 1, 3)
	g.note_pickup(ID, "ashen_plain", 0, 1)
	g.note_pickup("bell_axe", FIRST, 0, 4)
	g.note_pickup(ID, FIRST, 0, 0)
	g.note_clear("ashen_plain", 0)
	g.note_clear(FIRST, 1)
	g.note_redeem("bell_axe")
	_check(signals[0] == 2 and g.stars == ["bell_axe"] and g.target.get("clears") == 0 and g.target.get("picked") == 0 and g.target.get("redeemed") == 0, "GOALS: only a matching source and a positive pickup advance counters")
	g.note_pickup(ID, FIRST, 0, 2)
	g.note_clear(FIRST, 0)
	g.track(ID, FIRST, 0, JOB)
	_check(signals[0] == 4 and g.target.get("picked") == 2 and g.target.get("clears") == 1, "GOALS: selecting the same route cannot wipe counters")
	g.track(ID, FIRST, 2, JOB)
	_check(g.matches(ID, FIRST, 2) and g.target.get("picked") == 0 and g.target.get("clears") == 0, "GOALS: different difficulty starts a separate tally")
	g.stop()
	_check(g.to_save() == {"stars": ["bell_axe"]}, "GOALS: stop leaves favorites alone")
	g.toggle("bell_axe", JOB)
	_check(g.to_save().is_empty() and signals[0] == 7, "GOALS: empty data stays optional")

func _test_gear_goals_save() -> void:
	var g := GearGoals.new()
	g.toggle("bell_axe", JOB)
	g.track(ID, FIRST, 3, JOB)
	g.note_clear(FIRST, 3)
	var raw := _sample_save()
	raw.player["class"] = JOB
	raw.goals = g.to_save()
	g.note_pickup(ID, FIRST, 3, 1)
	var clean := _clean_save(raw)
	_check(clean.get("goals") == raw.goals and clean.version == 15 and raw.goals.target.get("picked") == 0 and SaveDB.errors.is_empty(), "GOALS: v14 JSON preserves an independent wishlist and future route")
	var old := raw.duplicate(true)
	old.version = 13
	_check(not _clean_save(old).has("goals"), "GOALS: earlier versions start with no goal")
	var bad := raw.duplicate(true)
	bad.goals.stars = ["bell_axe", 7, ID, "kestrel_focus", ID, HuntDB.SEAL, "removed"]
	bad.goals.target.clears = -1
	bad.goals.target.picked = 2.25
	bad.goals.target.redeemed = "3"
	bad.goals.target.unknown = 999
	clean = SaveDB.sanitize(bad)
	_check(clean.get("goals", {}).get("stars") == ["bell_axe", ID] and SaveDB.errors.size() == 8, "GOALS: valid sibling stars remain after deduplication and validation")
	_check(clean.get("goals", {}).get("target") == {"id": ID, "stage": FIRST, "tier": 3, "clears": 0, "picked": 0, "redeemed": 0}, "GOALS: malformed counters and foreign keys cannot leak through")
	for entry in [true, {"id": ID, "stage": FIRST, "tier": 0.5}, {"id": ID, "stage": "ashen_plain", "tier": 0}, {"id": ID, "stage": "gone", "tier": 1}, {"id": 0}]:
		raw.goals.target = entry
		_check(SaveDB.sanitize(raw).get("goals") == {"stars": ["bell_axe"]}, "GOALS: no fabricated routes")
	SaveDB.sanitize(_sample_save())

func _test_gear_goals_loot() -> void:
	var old := Game.new_class
	Game.new_class = JOB
	var main := await _spawn()
	var game := _game(main)
	var goals := game.goals
	var acquired: Array[String] = []
	goals.acquired.connect(func(id: String): acquired.append(id))
	goals.track("bell_axe", FIRST, 0, JOB)
	goals.toggle(ID, JOB)
	var garden := WorldDB.dungeon(FIRST)
	await game.enter_dungeon(garden, FirstChapter.greenhouse(garden), WorldDB.difficulty(0))
	var d := _dungeon(main)
	d.jump_to(d.layout.boss_cell)
	_pacify(main)
	_kill_all(main)
	await _step(55)
	_check(d.is_cleared() and goals.target.get("clears") == 1 and goals.target.get("picked") == 0, "GOALS: actual boss clear is counted before ground loot")
	game._on_dungeon_cleared()
	_check(goals.target.get("clears") == 1, "GOALS: repeated settlement cannot add another clear")
	var inv := game.player.inventory
	var sword := ItemDB.item("iron_sword")
	for drop in d.room.ground_items():
		if drop.stack.def.id == "bell_axe":
			inv.add(sword, inv.room_for(sword))
			_check(not game.player._store_drop(drop) and goals.target.get("picked") == 0, "GOALS: no credit for full bags")
			inv.take(_ref_of(inv,"iron_sword"))
			game.player._store_drop(drop)
			break
	var tossed := inv.take(_ref_of(inv, "bell_axe"))
	if tossed != null:
		var own := GroundItem.place(d.room.world, d.room.arena, game.player.global_position, tossed)
		game.player._store_drop(own)
	_check(tossed != null and inv.count_of("bell_axe") == 1 and acquired == ["bell_axe"], "GOALS: a thrown item cannot be farmed by repeatedly picking it up")
	_check(goals.target.get("picked") == 1 and acquired == ["bell_axe"] and game.save_game(), "GOALS: collected loot reaches tracking and the save")
	var expected := goals.to_save()
	await _drop(main)
	main = await _spawn_saved()
	_check(_game(main).goals.to_save() == expected and _game(main).goals.stars == [ID], "GOALS: actual reload keeps the exact counters and favorite")
	await _drop(main)
	Game.new_class = old

func _test_gear_goals_redeem() -> void:
	var old := Game.new_class
	Game.new_class = JOB
	var main := await _spawn()
	var game := _game(main)
	var inv := game.player.inventory
	var d := WorldDB.dungeon(FIRST)
	var id := HuntDB.target(FIRST, JOB)
	game.goals.track(id, FIRST, 3, JOB)
	_check(not inv.redeem_hunt(game,d,id) and game.goals.target.get("redeemed") == 0, "GOALS: failed redemption leaves no credit")
	inv.add(ItemDB.item(HuntDB.SEAL), HuntDB.price(id))
	_check(inv.redeem_hunt(game,d,id) and game.goals.target.get("redeemed") == 1 and game.goals.target.get("picked") == 0, "GOALS: one seal exchange independent of chosen tier does not count as a drop")
	_check(inv.count_of(id) == 1 and inv.count_of(HuntDB.SEAL) == 0, "GOALS: tracking never waives cost or duplicates the reward")
	await _drop(main)
	Game.new_class = old
