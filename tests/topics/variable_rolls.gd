extends "res://tests/harness.gd"
## 各种来源共用一份散件规则。只在发新件时掷点，已有实例的品质与词条不能被别人覆盖。

func _rng_for(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng

func _test_variable_rules() -> void:
	var weights := {"common": [], "uncommon": [0,0,35,45,20], "rare": [0,65,35], "unique": [0,0,75,25], "legendary": [0,0,0,80,20]}
	var good := true
	var tally := 0
	var fixed := 0
	for id: String in ItemDB.ids():
		var d := ItemDB.item(id)
		var eligible := d.type == ItemDef.Type.EQUIPMENT and d.rarity != "epic" and d.set_id.is_empty()
		good = good and GearDB.variable(d) == eligible
		if eligible:
			tally += 1
			var span := GearDB.line_range(d)
			good = good and span.x == ({"common":0,"uncommon":3,"rare":2,"unique":3,"legendary":4})[d.rarity] and span.y == weights[d.rarity].size()
		elif d.type == ItemDef.Type.EQUIPMENT:
			fixed += 1
	_check(good and tally == 88 and fixed == 86 and not GearDB.variable(null), "ROLL: exactly 88 non-epic non-set prototypes including legendaries")
	_check(GearDB._variation.lines == weights, "ROLL: weighted budgets are data-driven")
	var rules := VariableAffixes.new()
	var errors := []
	rules.parse({"lines": {"common": [0,0], "rare": [1,0,2], "epic": [1], "broken": [2], "legendary": [1,1,1,1,1,1]}, "prefixes":{"hp":"Stout"}, "suffixes":{"hp":"Duplicate"}},func(e: String): errors.append(e))
	_check(errors.size() == 6 and rules.lines.is_empty() and rules.suffixes.is_empty(), "ROLL: invalid budgets and duplicate sides rejected")

func _test_variable_exclusions() -> void:
	var rng := _rng_for(101)
	for id: String in ["fault_focus","scout_jacket"]:
		var def := ItemDB.item(id)
		var state := rng.state
		var base := GearDB.generate(def, rng)
		_check(base.affixes.is_empty() and base.quality == 0 and not GearDB.can_roll_blank(base) and rng.state == state, "ROLL: fixed grants of " + id + " are unchanged")
		var actual := GearDB.generate(def, rng, true)
		var end := rng.state
		rng.state = state
		var expected := GearDB.roll_affixes(def, rng)
		_check(actual.quality == 0 and actual.affixes == expected and expected.size() == GearDB.affix_count(def.rarity) and rng.state == end, "ROLL: original random source draws identical excluded gear " + id)
		var additions := GearDB.affix_pool_for(def).filter(func(e: Dictionary) -> bool: return e.get("variable_only", false))
		_check(additions.is_empty(), "ROLL: no new modifiers for " + id)

func _test_variable_distribution() -> void:
	var rng := _rng_for(204)
	for id: String in ["iron_sword","knight_blade","bell_axe","moonlit_sabre"]:
		var d := ItemDB.item(id)
		var span := GearDB.line_range(d)
		var extra := 0
		var valid := true
		var values := {}
		var combinations := {}
		for i in 300:
			var stack := GearDB.generate(d,rng)
			var seen := {}
			var names := PackedStringArray()
			var diff := 0
			valid = valid and stack.affixes.size() >= span.x and stack.affixes.size() <= span.y and stack.quality >= 90 and stack.quality <= 110
			if stack.affixes.size() == span.y:
				extra += 1
			for line in stack.affixes:
				var entry := GearDB.affix_entry(line.id)
				var range_ := GearDB.roll_range(entry,d)
				valid = valid and not seen.has(entry.stat) and line.value >= range_.x and line.value <= range_.y
				valid = valid and (GearDB._variation.prefixes.has(entry.stat) != GearDB._variation.suffixes.has(entry.stat))
				seen[entry.stat] = true
				names.append(line.id)
				diff += 1 if GearDB._variation.prefixes.has(entry.stat) else -1
				if entry.stat == "hp":
					values[line.value] = true
			valid = valid and absi(diff) <= 1
			combinations[",".join(names)] = true
		var chance := int(GearDB._variation.lines[d.rarity].back())
		_check(valid and absi(extra - chance * 3) <= 32, "ROLL: weighted line count, alternating prefix/suffix, legal distinct stats for %s (%d extra)" % [id,extra])
		_check(values.size() > 1 and combinations.size() > 30, "ROLL: independent stat selection and values for " + id)

func _test_variable_specialty() -> void:
	var sword := ItemDB.item("iron_sword")
	var blade := ItemDB.item("knight_blade")
	var speed := GearDB.affix_entry("windsteel")
	_check(GearDB.affix_pool_for(sword).has(speed) and not GearDB.affix_pool_for(blade).has(speed) and not GearDB.affix_pool_for(ItemDB.item("leather_boots")).has(speed), "ROLL: the fast speed roll is reserved for low-rarity weapons and matching jewelry")
	_check(GearDB.affix_range(speed,1) == Vector2i(4,10) and GearDB.affix_range(GearDB.affix_entry("sword_dance"),6).y == 5, "ROLL: a starter-level speed roll can exceed a rarer weapon's affix")
	var rng := _rng_for(301)
	var reached := false
	var named := false
	for i in 250:
		var stack := GearDB.generate(sword,rng)
		var title := GearDB.rolled_name(stack)
		if stack.affixes.size() >= 3 and stack.affix_stats().get("attack_speed",0) == 8 and title.contains(I18n.t("of Haste")):
			reached = true
			named = title.contains(I18n.t("of Haste")) and title.split(" · ").size() == 3 and title.split(" · ")[1] == I18n.t(sword.display_name)
	_check(reached and named, "ROLL: low-level iron swords can actually reach the signature maximum and receive a two-sided title")
	_check(GearDB.rolled_name(GearDB.generate(blade,rng)) == I18n.t(blade.display_name), "ROLL: rare item identity remains readable")

func _test_variable_hunt() -> void:
	var rng := _rng_for(74)
	var valid := true
	var lower := false
	var ordinary := false
	for i in 48:
		for tier in [0,2,3]:
			var gear := HuntDB.gear("gatebreaker",rng,tier)
			valid = valid and gear.quality > 0 and gear.affixes.size() in [3,4]
			for j in gear.affixes.size():
				var line := gear.affixes[j]
				var bounds := GearDB.affix_range(GearDB.affix_entry(line.id),gear.def.level)
				if j == 0:
					if tier == 3:
						valid = valid and line.value == bounds.y
					elif tier == 2:
						valid = valid and line.value >= ceili((bounds.x+bounds.y)*0.5)
					else:
						ordinary = ordinary or line.value < bounds.y
				elif tier == 3:
					lower = lower or line.value < bounds.y
	_check(valid and lower and ordinary, "ROLL: hunt minimums apply only to the first stat, never to quality or extra slots")
	var job := DropDB.roll_hunt(WorldDB.dungeon("forest_trail").boss,"warrioress",Monster.Rank.BOSS,rng)
	_check(job.size() > 0 and job[0].def.id == "bell_axe" and job[0].quality > 0 and job[0].affixes.size() in [3,4], "ROLL: real class boss grants use the new generator")
	var replay := _rng_for(932)
	var copy := _rng_for(932)
	var same := true
	var found := false
	for i in 50:
		var a := DropDB.roll_gear(1,replay)
		var b := DropDB.roll_gear(1,copy)
		same = same and a.to_save() == b.to_save()
		found = found or a.quality > 0 and not a.affixes.is_empty()
	_check(found and same and replay.state == copy.state, "ROLL: normal loot rolls and quality use the supplied RNG")

func _test_variable_fixed_drop() -> void:
	DropDB._reset()
	DropDB._parse({"gear":{"chance":0.0,"level_window":2,"rarities":[{"rarity":"common","weight":1}]},"monsters": [{"id":"slime", "gear_chance":0.0, "drops":[{"item":"iron_sword","chance":1.0},{"item":"fault_focus","chance":1.0},{"item":"trophy_forest_trail","chance":1.0}]}]})
	DropDB._loaded = true
	var result := DropDB.roll("slime", 1, _rng_for(215))
	DropDB._reset()
	DropDB.ensure_loaded()
	_check(result.size() == 3 and result[0].def.id == "iron_sword" and not result[0].affixes.is_empty() and result[0].quality > 0, "ROLL: guaranteed monster gear receives an independent roll")
	_check(result.size() == 3 and result[1].affixes.is_empty() and result[2].affixes.size() == 2 and result[2].epic_roll > 0 and result[1].quality + result[2].quality == 0, "ROLL: fixed set excludes affixes, fixed epic gets its mark and pair")

func _test_variable_purchase() -> void:
	var inv := Inventory.new()
	inv.apply_starter(ItemDB.starter())
	var first := inv.equipped.weapon as ItemStack
	_check(first.quality == 0 and first.affixes.is_empty() and first.sockets.size() == 3 and not GearDB.can_roll_blank(first), "ROLL: white starter has three sockets without a charge")
	inv.gold = 0
	var before := inv.to_save()
	_check(inv.buy("forge",0,2) == Inventory.Trade.NO_GOLD and inv.to_save() == before, "ROLL: rejected purchase cannot create any gear")
	inv.add_gold(2000)
	seed(204)
	var ok := inv.buy("forge",0,2)
	var bought: Array[ItemStack] = []
	for ref in inv.equipment_refs(true):
		var item := inv.stack_at(ref)
		if item.def == first.def:
			bought.append(item)
	_check(ok == Inventory.Trade.OK and bought.size() == 2 and bought[0].quality > 0 and bought[1].quality > 0 and bought[0].affixes.is_empty() and bought[1].affixes.is_empty() and bought[0].sockets.size() >= 3 and bought[1].sockets.size() >= 3 and bought[0].to_save() != bought[1].to_save(), "ROLL: buying two copies makes two different instances")
	var ref := _ref_of(inv,"training_sword")
	var saved := inv.stack_at(ref).to_save()
	var sold := inv.sell("forge",ref)
	var recovered := inv.buy_back("forge",0)
	_check(sold == Inventory.Trade.OK and recovered == Inventory.Trade.OK and inv.stack_at(ref).to_save() == saved, "ROLL: exact sold item returns, never another roll")

func _test_variable_rewards() -> void:
	var main := await _spawn()
	var p := _player(main)
	var pack := [{"id":"knight_blade","count":1},{"id":"fault_focus","count":1},{"id":"ember_blade","count":1}]
	QuestLog._grant({"items":pack},p)
	var inv := p.inventory
	var blade := inv.stack_at(_ref_of(inv,"knight_blade"))
	var focus := inv.stack_at(_ref_of(inv,"fault_focus"))
	var epic := inv.stack_at(_ref_of(inv,"ember_blade"))
	_check(blade != null and blade.quality > 0 and blade.affixes.size() in [2,3], "ROLL: quest and achievement grants generate real equipment")
	_check(focus != null and epic != null and focus.quality == 0 and epic.quality == 0 and focus.affixes.is_empty() and epic.affixes.size() == 2 and epic.epic_roll > 0, "ROLL: rewards distinguish sets and epics")
	var fresh := _clean_save(_game(main).progress())
	var loaded := Inventory.new()
	loaded.apply_save(fresh.player.inventory)
	_check(loaded.stack_at(_ref_of(loaded,"knight_blade")).to_save() == blade.to_save(), "ROLL: quest loot survives JSON with its full modifier list")
	await _drop(main)

func _test_variable_first_roll() -> void:
	var inv := Inventory.new()
	inv.apply_starter(ItemDB.starter())
	var ref := _ref_of(inv,"iron_sword")
	var s := inv.stack_at(ref)
	s.plus = 2
	s.durability -= 4
	var original := s.to_save()
	var gold := inv.gold
	var rng := _rng_for(762)
	var state := rng.state
	var denied := inv.reroll_affixes(ref,rng)
	_check(denied.result == Inventory.Forge.NO_MATERIAL and rng.state == state and inv.gold == gold and s.to_save() == original, "ROLL: a failed first roll cannot advance the RNG or consume a paid resource")
	var price := GearDB.affix_reroll_cost(s.def)
	inv.add(ItemDB.item("element_shard"),20)
	var result := inv.reroll_affixes(ref,rng)
	_check(result.result == Inventory.Forge.OK and result.changed == s.affixes.size() and s.quality > 0 and s.quality <= 110 and not GearDB.can_roll_blank(s), "ROLL: a blank can be activated only once")
	_check(inv.gold == gold-price.gold and inv.count_of("element_shard") == 20-price.materials.element_shard and s.plus == 2 and s.durability == original.durability, "ROLL: first roll charges exactly once and leaves durability and upgrades intact")
	var snapshot := s.to_save()
	inv.add_gold(5000)
	var again := inv.reroll_affixes(ref,rng)
	_check(again.result == Inventory.Forge.OK and s.quality == snapshot.get("quality") and s.affixes.size() == snapshot.get("affixes",[]).size(), "ROLL: subsequent rerolls cannot replace the base or change the number of slots")

func _test_variable_locks() -> void:
	var inv := Inventory.new()
	inv.apply_starter(ItemDB.starter())
	inv.add_gold(500000)
	inv.add(ItemDB.item("element_shard"),350)
	var rng := _rng_for(415)
	var gear := GearDB.generate(ItemDB.item("moonlit_sabre"),rng)
	inv.add_stack(gear)
	var ref := _ref_of(inv,gear.def.id)
	gear = inv.stack_at(ref)
	var count := gear.affixes.size()
	var quality := gear.quality
	inv.set_affix_lock(ref, 0, true)
	inv.set_affix_lock(ref, 2, true)
	var first := gear.affixes[0].duplicate()
	var third := gear.affixes[2].duplicate()
	var valid := true
	var changed := {}
	for i in 24:
		var result := inv.reroll_affixes(ref,rng)
		valid = valid and result.result == Inventory.Forge.OK and result.changed == count-2 and gear.quality == quality
		valid = valid and gear.affixes.size() == count and gear.affixes[0] == first and gear.affixes[2] == third
		var injected := gear.affix_stats()
		valid = valid and injected.size() == count
		var diff := 0
		for key: String in injected:
			diff += 1 if GearDB._variation.prefixes.has(key) else -1
		valid = valid and absi(diff) <= 1
		changed[gear.affixes[1].id] = true
	_check(valid and changed.size() > 2, "ROLL: locked identity, value, total budget, quality, uniqueness and prefix balance survive repeated reforges")
	var errors := []
	var corrected := GearDB.fix_affixes(gear.def,gear.affixes,"valid",func(msg: String): errors.append(msg))
	_check(errors.is_empty() and corrected == gear.affixes, "ROLL: maximum length and locks are accepted by save validation")

func _test_variable_preview() -> void:
	var d := ItemDB.item("iron_sword")
	var notes := CatalogInfo.roll_notes(d,"warrioress")
	var pool := CatalogInfo.affixes(d,0,"random")
	_check(notes[0] == I18n.f("Affixes %d–%d  ·  T1–T2  ·  Basic stats",[3,5]) and notes[1].contains("+20–+24") and notes[1].contains("90–110%"),"ROLL: catalog states both variable line counts and base limits")
	_check(notes.size() == 3 and notes[2].contains(I18n.t("Can be rolled at the forge.")) and pool.has(I18n.t("Suffix")+"  ·  "+ItemDB.stat_name("attack_speed")+" +4%–+8%"), "ROLL: starter note and low-rarity speed maximum match the pool")
	var gear := ItemDB.item("knight_blade")
	_check(GearDB.affix_perfect({"id":"vigor","value":50},gear) and not GearDB.affix_perfect({"id":"vigor","value":49},gear), "ROLL: exact level-adjusted maximum is highlighted")
	_check(CatalogInfo.roll_notes(ItemDB.item("ember_blade"),"warrioress").is_empty() and CatalogInfo.roll_notes(ItemDB.item("fault_focus"),"warrioress").is_empty(), "ROLL: no variable claims for epic and set gear")
