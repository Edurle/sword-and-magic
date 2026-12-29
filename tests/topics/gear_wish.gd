extends "res://tests/harness.gd"
## 跟踪的每条条件必须由同一件实物证明。掉落反查与实物匹配走相同的数值和职业约束。

const HERO := "warrioress"

func _wish_piece(id: String, rolls: Dictionary = {}) -> ItemStack:
	var piece := ItemStack.new(ItemDB.item(id))
	for key: String in rolls:
		piece.affixes.append({"id":key, "value":rolls[key], "locked":false})
	return piece

func _wish_rule(stats: Array) -> Dictionary:
	var lines: Array[Dictionary] = []
	for stat: String in stats:
		lines.append({"stat":stat})
	return {"lines":lines}

func _test_wish_match() -> void:
	var sword := _wish_piece("knight_blade", {"art_edge":2, "hawk_eye":3, "art_echo":40})
	sword.quality = 108
	var rule := {"item":"knight_blade", "slot":"weapon", "rarity":"rare", "quality":107, "skill":"moon_hook", "rank":2,
		"lines":[{"stat":"art_edge", "min":2, "tier":3, "perfect":true}, {"stat":"crit", "min":2}]}
	_check(GearWish.matches(sword, rule, HERO) and GearWish.possible(sword.def, rule, HERO),
		"WISH: the same real target can deliver both a perfect signature rank and a critical chance roll")
	var text := GearWish.describe(sword, rule, HERO)
	_check(text.contains(I18n.t(SkillDB.skill("moon_hook").display_name)) and text.contains("T3") and text.contains("108%")
		and text.contains(ItemDB.stat_name("crit")) and text.contains("+3%") and not text.contains("40"),
		"WISH: the summary contains actual values of the requested affixes, tier and stock only")
	_check(not GearWish.matches(null, rule, HERO) and not GearWish.possible(null, rule, HERO)
		and not GearWish.matches(_wish_piece("slime_jelly"), {}, HERO) and not GearWish.possible(ItemDB.item("slime_jelly"), {}, HERO),
		"WISH: missing items and materials never count as gear")
	var changed := rule.duplicate(true)
	changed.item = "iron_sword"
	_check(not GearWish.matches(sword, changed, HERO) and not GearWish.possible(sword.def, changed, HERO) and GearWish.describe(sword, changed, HERO) == "",
		"WISH: an exact item id cannot be replaced with a similar weapon")
	_check(not GearWish.matches(sword, {"slot":"ring"}, HERO) and not GearWish.possible(sword.def, {"rarity":"epic"}, HERO),
		"WISH: slot and rarity are independent restrictions")
	_check(not GearWish.matches(sword, {"quality":109}, HERO) and GearWish.matches(sword, {"quality":108}, HERO)
		and not GearWish.matches(_wish_piece("knight_blade"), {"quality":90}, HERO),
		"WISH: stock is an inclusive threshold and a blank item has no stock roll")
	_check(not GearWish.matches(sword, _wish_rule(["str"]), HERO) and not GearWish.matches(sword, _wish_rule(["crit","hp"]), HERO),
		"WISH: base strength and HP never complete a roll requirement")
	var low := _wish_piece("knight_blade", {"art_edge":1, "hawk_eye":2})
	_check(not GearWish.matches(low, {"lines":[{"stat":"crit","min":3}]}, HERO)
		and not GearWish.matches(low, {"lines":[{"stat":"crit","tier":3}]}, HERO)
		and not GearWish.matches(low, {"lines":[{"stat":"crit","perfect":true}]}, HERO)
		and GearWish.matches(low, {"lines":[{"stat":"crit","min":2,"tier":2}]}, HERO),
		"WISH: minimum, tier and perfect are checked against the actual same line")
	var old := _wish_piece("iron_sword", {"vigor":24})
	old.legacy_roll = true
	_check(GearWish.matches(old, {"lines":[{"stat":"hp","min":24}]}, HERO)
		and not GearWish.matches(old, {"lines":[{"stat":"hp","tier":2}]}, HERO)
		and not GearWish.matches(old, {"lines":[{"stat":"hp","perfect":true}]}, HERO),
		"WISH: legacy affixes retain their actual value without modern tier or perfect labels")
	var base := _wish_piece("training_sword")
	base.sockets.assign(["","",""])
	base.socket_capacity = 5
	var sealed := {"holes":5}
	_check(GearWish.matches(base, sealed, HERO) and GearWish.describe(base, sealed, HERO).contains("5")
		and not GearWish.matches(sword, sealed, HERO) and not GearWish.matches(_wish_piece("training_sword"), sealed, HERO),
		"WISH: sealed sockets count by real capacity but an unrolled blank is not a five socket base")
	_check(not GearWish.describe(base, {"item":"training_sword"}, HERO).is_empty(),
		"WISH: a name-only search still supplies a short translated gear summary")

func _test_wish_pool() -> void:
	var white := ItemDB.item("training_sword")
	var blue := ItemDB.item("iron_sword")
	var rare := ItemDB.item("knight_blade")
	var set_piece := ItemDB.item("fault_focus")
	var epic := ItemDB.item("drop_art_blade")
	_check(GearWish.possible(white, {"holes":5, "quality":110}, HERO) and not GearWish.possible(white, _wish_rule(["hp"]), HERO)
		and not GearWish.possible(blue, {"holes":3}, HERO) and not GearWish.possible(rare, {"holes":3}, HERO),
		"WISH: only white bases can roll socket capacity and they do not also roll affixes")
	_check(not GearWish.possible(epic, {"quality":90}, HERO) and not GearWish.possible(set_piece, {"quality":90}, HERO),
		"WISH: fixed and paired gear never promise a stock roll")
	var capped := {"lines":[{"stat":"hp","min":24,"perfect":true,"tier":2}]}
	var high := _wish_piece("iron_sword", {"blue_heartwood":24})
	_check(GearWish.possible(blue, capped, HERO) and GearWish.matches(high, capped, HERO)
		and not GearWish.possible(blue, {"lines":[{"stat":"hp","min":25}]}, HERO)
		and not GearWish.possible(blue, {"lines":[{"stat":"hp","tier":3}]}, HERO),
		"WISH: a blue perfect HP roll is 24 at level one and does not have tier three")
	_check(not GearWish.possible(blue, _wish_rule(["art_edge"]), HERO)
		and not GearWish.possible(blue, _wish_rule(["pact_slow"]), HERO) and GearWish.possible(blue, _wish_rule(["str","hp","mp"]), HERO),
		"WISH: blue gear has room for three prefixes among five rolls, but no advanced mechanics")
	_check(GearWish.possible(rare, {"lines":[{"stat":"str","min":11}]}, HERO)
		and not GearWish.possible(rare, {"lines":[{"stat":"str","min":12}]}, HERO),
		"WISH: the actual equipment level shifts both ends of the stat range")
	_check(GearWish.possible(set_piece, _wish_rule(["crit"]), HERO)
		and not GearWish.possible(set_piece, _wish_rule(["crit","hp"]), HERO)
		and not GearWish.possible(set_piece, _wish_rule(["art_edge"]), HERO),
		"WISH: a targeted set drop keeps its one original affix without gaining a loose-piece mechanic")
	_check(not GearWish.possible(set_piece, {"lines":[{"stat":"crit","perfect":true}]}, HERO)
		and not GearWish.possible(set_piece, {"lines":[{"stat":"crit","tier":1}]}, HERO),
		"WISH: an original set roll has neither perfect nor tier validation")
	var paired := {"lines":[{"stat":"str","perfect":true},{"stat":"attack_speed","min":2}]}
	_check(GearWish.possible(epic, paired, HERO) and not GearWish.possible(epic, _wish_rule(["hp"]), HERO)
		and not GearWish.possible(epic, {"lines":[{"stat":"str","tier":1}]}, HERO),
		"WISH: epic weapons use their exact strength and haste pair, including perfect but not tier")
	_check(GearWish.possible(ItemDB.item("moonlit_sabre"), _wish_rule(["str","art_point","pact_slow"]), HERO)
		and not GearWish.possible(ItemDB.item("moonlit_sabre"), {"lines":[{"stat":"art_edge","tier":1}]}, HERO),
		"WISH: non-epic high rarities roll mechanics with their own count and no blue or purple tier")
	_check(DropDB.gear_pool(6).has(rare) and not GearWish.possible(ItemDB.item("falcon_ring"), _wish_rule(["art_finish"]), HERO),
		"WISH: the example blade is in the regular drop table and slot-specific affix pools still matter")

func _test_wish_skills() -> void:
	var blade := _wish_piece("knight_blade", {"art_edge":2,"hawk_eye":3,"art_echo":40})
	var echo := _wish_piece("knight_blade", {"art_echo":40,"vigor":39})
	for job: String in ["warrioress","archer","steamwright","sorceress","hawk_eye"]:
		var target := ArtAffixes.target("art_edge", job)
		var rule := {"skill":target, "rank":2}
		_check(GearWish.matches(blade, rule, job) and GearWish.possible(blade.def, rule, job)
			and GearWish.stat_title("art_edge", job).contains(I18n.t(SkillDB.skill(target).display_name))
			and GearWish.describe(blade, rule, job).contains("+2"),
			"WISH: the same rank roll resolves for the viewing class or its advancement " + job)
	var lightning := {"skill":"thunder_strike", "rank":0}
	_check(not GearWish.matches(blade, lightning, HERO) and not GearWish.possible(blade.def, lightning, HERO),
		"WISH: a foreign skill cannot be satisfied by the same internal rank key")
	_check(GearWish.matches(echo, lightning, "sorceress") and GearWish.describe(echo, lightning, "sorceress").contains("40%")
		and not GearWish.matches(echo, {"skill":"thunder_strike","rank":1}, "sorceress"),
		"WISH: an Echo associates its spell but its percentage cannot substitute for a bonus level")
	var focus := _wish_piece("fault_focus", {"hawk_eye":3})
	var skills := {"skill":"flame_slash"}
	var variant := {"skill":"searing_ground"}
	_check(GearWish.matches(focus, skills, HERO) and GearWish.possible(focus.def, variant, HERO)
		and GearWish.describe(focus, variant, HERO).contains(I18n.t(SkillDB.skill("searing_ground").display_name)),
		"WISH: both innate techniques and move variants expose their actual class skill")
	_check(not GearWish.matches(focus, skills, "archer") and not GearWish.possible(focus.def, variant, "archer")
		and not GearWish.matches(focus, {"skill":"flame_slash","rank":1}, HERO),
		"WISH: only the owner gets the innate link and the link supplies no bonus levels")
	var overlap := _wish_rule(["art_edge","crit","art_echo"])
	overlap.skill = "moon_hook"
	overlap.rank = 2
	_check(GearWish.possible(blade.def, overlap, HERO) and GearWish.matches(blade, overlap, HERO)
		and not GearWish.possible(blade.def, {"skill":"moon_hook","rank":3}, HERO),
		"WISH: a skill and a named affix share one real line with a per-piece maximum of two")
	var full := _wish_rule(["str","crit","art_echo"])
	full.skill = "moon_hook"
	_check(GearWish.possible(blade.def, full, HERO), "WISH: a matching trigger can fit when the rank alternative cannot")
	full.rank = 1
	_check(not GearWish.possible(blade.def, full, HERO),
		"WISH: a real rank needs an extra roll if the only related requested line is a trigger")
	var trigger := {"skill":"flame_slash"}
	var ring := _wish_piece("falcon_ring", {"art_crit":33,"might":4})
	_check(GearWish.matches(ring, trigger, HERO) and GearWish.possible(ring.def, trigger, HERO)
		and not GearWish.possible(ring.def, {"skill":"flame_slash","rank":1}, HERO),
		"WISH: the on-crit technique works on a slot where its linked rank cannot roll")
	_check(GearWish.stat_title("art_crit", HERO).contains(I18n.t(SkillDB.skill("flame_slash").display_name))
		and GearWish.stat_title("pact_steady", HERO).contains(ItemDB.stat_name("pact_steady"))
		and GearWish.stat_title("surge_dodge", HERO).contains(ItemDB.stat_name("surge_dodge")),
		"WISH: localized skill and mechanic labels are searchable")
	var split := GearWish.describe(_wish_piece("falcon_ring", {"pact_split":64}), _wish_rule(["pact_split"]), HERO)
	_check(split.contains("64%") and not split.contains("+64%"), "WISH: scatter reports retained shot power, not bonus damage")

func _test_wish_rules() -> void:
	var blade := ItemDB.item("knight_blade")
	for crit: String in ["crit","mcrit","crit_dmg","art_crit"]:
		_check(not GearWish.possible(blade, _wish_rule([crit,"pact_steady"]), HERO)
			and not GearWish.possible(blade, _wish_rule(["pact_steady",crit]), HERO),
			"WISH: the no-crit pact blocks either order with " + crit)
	_check(GearWish.possible(blade, _wish_rule(["pact_steady","hit"]), HERO),
		"WISH: a non-critical combat roll can accompany the direct hit pact")
	_check(not GearWish.possible(blade, _wish_rule(["hp","crit","str"]), HERO)
		and GearWish.possible(blade, _wish_rule(["hp","crit","art_edge"]), HERO),
		"WISH: a full purple roll needs a mechanic even if the prefix and suffix count is valid")
	_check(not GearWish.possible(blade, _wish_rule(["hp","str","art_edge"]), HERO)
		and not GearWish.possible(blade, _wish_rule(["crit","hit","art_echo"]), HERO),
		"WISH: three purple rolls cannot all be prefixes or all suffixes")
	_check(not GearWish.possible(ItemDB.item("hunter_vest"), _wish_rule(["hp","str"]), HERO)
		and GearWish.possible(blade, _wish_rule(["hp","str"]), HERO),
		"WISH: two basic prefixes require a legal suffix mechanic from that exact slot")
	var demand := _wish_rule(["str","hp"])
	demand.skill = "moon_hook"
	_check(GearWish.possible(blade, demand, HERO), "WISH: a linked Echo can fill the missing suffix")
	demand.rank = 1
	_check(not GearWish.possible(blade, demand, HERO),
		"WISH: a demanded skill rank cannot occupy a third prefix on a purple weapon")
	var rng := RandomNumberGenerator.new()
	rng.seed = 217
	var rejected := PackedStringArray()
	for id: String in ItemDB.ids():
		var def := ItemDB.item(id)
		if def.type != ItemDef.Type.EQUIPMENT:
			continue
		var piece := GearDB.generate(def, rng, true)
		var lines: Array[Dictionary] = []
		for row: Dictionary in piece.affixes.slice(0,3):
			var entry := GearDB.affix_entry(row.id)
			lines.append({"stat":entry.stat,"min":row.value,"perfect":GearDB.affix_perfect(row, def)})
		var target := {"item":id,"lines":lines,"quality":piece.quality,"holes":piece.max_sockets()}
		if not GearWish.matches(piece, target, HERO) or not GearWish.possible(def, target, HERO):
			rejected.append(id)
	_check(rejected.is_empty(), "WISH: a seeded real drop from every equipment definition is feasible " + ", ".join(rejected))
	var sample := _wish_piece("knight_blade", {"art_echo":41,"hawk_eye":3})
	var rule := _wish_rule(["crit","art_echo"])
	var before := sample.to_save()
	var original := rule.duplicate(true)
	seed(217)
	var expected := randi()
	seed(217)
	var feasible := GearWish.possible(blade, rule, HERO)
	var text := GearWish.describe(sample, rule, HERO)
	_check(feasible and not text.is_empty() and randi() == expected and sample.to_save() == before and rule == original,
		"WISH: preview, matching and descriptions never advance loot randomness or modify gear and criteria")
