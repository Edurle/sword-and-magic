extends "res://tests/harness.gd"
## 代价词缀用真实散件和存档路径。定心同时验证暴击标识、追技、普通伤害、异常快照和换装恢复。

func _roll(id: String, roll: int) -> ItemStack:
	var rng := RandomNumberGenerator.new()
	rng.seed = roll
	return GearDB.generate(ItemDB.item(id),rng)

func _test_pact_rules() -> void:
	var cfg := {"cooldown_pct":35,"life_pct":4,"slope_milli":220}
	var errors := []
	var report := func(msg: String) -> void: errors.append(msg)
	_check(PactAffixes.parse(cfg,report) == cfg and errors.is_empty(), "PACT: load the three prices from the variable pool")
	var rejects := true
	for field: String in cfg:
		for value in [0, -1, 0.5, PactAffixes.LIMITS[field]+1, "2", null]:
			var bad := cfg.duplicate()
			bad[field] = value
			errors.clear()
			rejects = rejects and PactAffixes.parse(bad,report).is_empty() and errors.size() == 1
	_check(rejects, "PACT: no free, fractional or unsafe costs")
	_check(PactAffixes.parse(null,report).is_empty() and PactAffixes.parse(cfg.merged({"unknown":1}),report).is_empty() and PactAffixes.parse({},report).is_empty() and errors.size() == 4, "PACT: malformed, unknown and missing rules are errors")
	var valid := true
	var slots := {"pact_slow":["weapon","shoulder","top","title"], "pact_life":["weapon","belt","shoes","ring","support"], "pact_steady":["weapon","necklace","bracelet","bottom"], "pact_split":["weapon","ring","earring","support","magic_stone"]}
	var bounds := {"pact_slow":Vector2i(20,30),"pact_life":Vector2i(18,28),"pact_steady":Vector2i(19,28),"pact_split":Vector2i(55,70)}
	for key: String in slots:
		var entry := GearDB.affix_entry(key)
		valid = valid and entry.stat == key and entry.slots == slots[key] and entry.variable_only and is_equal_approx(entry.weight,1.6)
		valid = valid and GearDB.affix_range(entry,60) == bounds[key] and GearDB.affix_range(entry,1) == bounds[key]
	_check(valid, "PACT: weighted, slot-specific rolls are equally strong on level one weapons")
	for id in ItemDB.ids():
		var def := ItemDB.item(id)
		if def.type != ItemDef.Type.EQUIPMENT:
			continue
		var pool := GearDB.affix_pool_for(def)
		for key: String in slots:
			var eligible: bool = def.rarity in ["rare","unique","legendary"] and def.set_id == "" and def.slot in slots[key]
			valid = valid and pool.has(GearDB.affix_entry(key)) == eligible
	_check(valid, "PACT: pacts follow slot restrictions on rare, unique and legendary loose gear only")

func _test_pact_roll() -> void:
	var saw := {}
	var blocked := true
	var low := _roll("wolf_fang_dagger",853)
	_check(low.affix_stats() == {"pact_slow":30.0,"cast_speed":6.0} and GearDB.affix_perfect(low.affixes[0],low.def), "PACT: a level-one rare weapon rolls a perfect damage pact")
	for i in 400:
		var stats := _roll("moonlit_sabre",i).affix_stats()
		for key: String in PactAffixes.KEYS:
			if stats.has(key):
				saw[key] = true
		if stats.has("pact_steady"):
			for bad: String in ["crit","crit_dmg","mcrit","art_crit"]:
				blocked = blocked and not stats.has(bad)
	_check(saw.size() == 4 and blocked, "PACT: each pact drops, with no dead critical rolls beside Evenhanded")
	for key: String in ["crit","crit_dmg","mcrit","art_crit"]:
		blocked = blocked and PactAffixes.conflicts("pact_steady",{key:true}) and PactAffixes.conflicts(key,{"pact_steady":true})
	_check(blocked and not PactAffixes.conflicts("art_echo",{"pact_steady":true}) and not PactAffixes.conflicts("crit",{"pact_life":true}), "PACT: exclusions work in either roll order and spare compatible triggers")
	var pair := _roll("knight_blade",1579)
	_check(pair.affix_stats().get("pact_slow") == 29 and pair.affix_stats().get("pact_life") == 22, "PACT: different costs can coexist on a real weapon")

func _test_pact_lock() -> void:
	var piece := _roll("wolf_fang_dagger",44804)
	_check(piece.affix_stats() == {"pact_steady":28.0,"pact_split":70.0}, "PACT: compatible prefix and suffix roll together")
	for line in piece.affixes:
		line.locked = line.id == "pact_steady"
	var data := piece.to_save()
	var restored := ItemStack.from_save(SaveDB._stack(data,"pact"))
	_check(restored.to_save() == data and restored.locked_affixes() == 1, "PACT: save round trip preserves both prices, powers and the lock")
	var held := true
	var rng := RandomNumberGenerator.new()
	rng.seed = 206
	for i in 160:
		var next := GearDB.reroll_affixes(restored,rng)
		restored.affixes = next.lines
		var stats := restored.affix_stats()
		held = held and next.changed == 1 and restored.locked_affixes() == 1 and stats.get("pact_steady") == 28
		for key: String in ["crit","mcrit","crit_dmg","art_crit"]:
			held = held and not stats.has(key)
	_check(held, "PACT: locks retain a complete pact and block incompatible rerolls")
	var warnings := []
	var fixed := GearDB.fix_affixes(ItemDB.item("falcon_ring"),[{"id":"pact_slow","value":21},{"id":"pact_split","value":999},{"id":"pact_life","value":3}],"test",func(msg: String): warnings.append(msg))
	_check(warnings.size() == 3 and fixed.size() == 2 and fixed[0].value == 70 and fixed[1].value == 18, "PACT: save validation drops wrong slots and clamps both endpoints")

func _test_pact_totals() -> void:
	var inv := Inventory.new()
	var ring := _roll("falcon_ring",1634)
	var weapon := _roll("wolf_fang_dagger",44804)
	inv.equipped.ring = ring
	inv.equipped.weapon = weapon
	_check(inv.stat_totals().get("pact_split") == 70 and inv.stat_totals().get("pact_steady") == 28, "PACT: highest value wins instead of stacking power")
	_check(not inv.equip_delta(_roll("falcon_ring",9)).has("pact_split") and inv.equip_delta(_roll("wolf_fang_dagger",203)).get("pact_split") == -5.0, "PACT: comparison uses the best remaining source after swapping")
	weapon.durability = 0
	_check(inv.stat_totals().get("pact_split") == 65 and not inv.stat_totals().has("pact_steady"), "PACT: a broken weapon loses the benefit and the penalty")
	_check(PactText.split_change(0,65) == "— → 65%" and PactText.split_change(70,-5) == "70% → 65%" and PactText.split_change(65,-65) == "65% → —", "PACT: retained shot strength is not shown as a damage bonus")

func _test_pact_direct() -> void:
	var main := await _spawn_main()
	await _clear_field(main)
	var p := _player(main)
	var m := _spawn_monster(main,"slime",Vector2.ZERO)
	m.max_hp = 50000
	m.reset(p.global_position+Vector2(110,0))
	var swing := AttackDef.make({"kind":AttackDef.Kind.MELEE,"damage":100})
	var box := Hitbox.new(p,swing)
	var raw := m.damage_taken(box)
	p.stat_bonuses.pact_steady = 28
	var real := roundi(raw * 1.28)
	_check(raw > 1 and m.damage_taken(box) == real and m.damage_taken(box,true) == real, "PACT: real melee damage benefits once, even on forced crit preview")
	_check(m.take_hit(p,box,true) == real, "PACT: a forced critical cannot bypass the price on a real hit")
	swing.kind = AttackDef.Kind.SHOT
	swing.magic = true
	_check(PactAffixes.direct(box,101) == 129 and PactAffixes.direct(Hitbox.new(m,swing),101) == 101, "PACT: rounded magic projectiles, no change for hostile sources")
	var skip := true
	for flag: String in ["branch","returned","pulse_only"]:
		swing.set(flag,true)
		skip = skip and PactAffixes.direct(box,101) == 101
		swing.set(flag,false)
	box.area = true
	skip = skip and PactAffixes.direct(box,101) == 101
	box.area = false
	swing.kind = AttackDef.Kind.FIELD
	_check(skip and PactAffixes.direct(box,101) == 101, "PACT: no extra power for branches, returns, pulses, areas or fields")
	await _drop(main)

func _test_pact_steady() -> void:
	var job := Game.new_class
	Game.new_class = "warrioress"
	var main := await _spawn_main()
	Game.new_class = job
	await _clear_field(main)
	var p := _player(main)
	p.skills.grant("moon_hook")
	p.skills.grant("flame_slash")
	p.skills.set_slot(0,"moon_hook")
	p.inventory.equipped.weapon = _roll("wolf_fang_dagger",111802)
	p.inventory.equipped.necklace = _roll("constellation_chain",678)
	p.inventory.changed.emit()
	p.reset(_at(main,Vector2(360,461)))
	p.facing = 1
	_check(p.crit_rate == 0 and p.magic_crit_rate == 0 and not PactAffixes.allows_crit(p), "PACT: physical and magic crit sheets both drop to zero")
	var foe := _spawn_monster(main,"slime",Vector2.ZERO)
	foe.arena = p.arena
	foe.max_hp = 50000
	foe.reset(p.global_position+Vector2(128,0))
	foe.facing = -1
	p.accuracy = 500
	p.crit_rate = 500
	p.magic_crit_rate = 500
	var hits := []
	p.battle.hit_landed.connect(func(a: Entity, target: Entity, box: Hitbox, amount: int) -> void:
		if a == p and amount > 0:
			hits.append([box.def.skill,box.is_crit(target)]))
	_check(p.try_cast(0), "PACT: cast the opener with a learned on-crit technique")
	await _step(65)
	_check(hits == [["moon_hook",false]] and p.affix_strike._left == 0 and p.affix_strike._pending.is_empty(), "PACT: even guaranteed crit chance does not arm a pursuit")
	p.inventory.equipped.erase("necklace")
	p.inventory.changed.emit()
	_check(PactAffixes.allows_crit(p) and p.crit_rate == CharacterDB.base_crit() and p.magic_crit_rate == CharacterDB.base_crit(true),"PACT: unequipping restores both ordinary critical chances")
	await _drop(main)

func _test_pact_dot() -> void:
	var main := await _spawn_main()
	await _clear_field(main)
	var p := _player(main)
	var foe := _spawn_monster(main,"slime",Vector2.ZERO)
	foe.max_hp = 50000
	foe.reset(p.global_position+Vector2(160,0))
	p.crit_rate = 500
	var def := AilmentDB.ailment("bleed")
	var layer := foe._dot_layer(def,{"damage":100},p,3.0,true)
	_check(layer.has("crit") and layer.per_tick > 0, "PACT: begin with a guaranteed critical bleed")
	p.stat_bonuses.pact_steady = 21
	var current := foe._dot_layer(def,{"damage":100},p,3.0,true)
	_check(not current.has("crit") and current.per_tick == layer.per_tick, "PACT: new bleeds never snapshot a crit or gain the direct bonus")
	var hp := foe.hp
	foe._dot_tick("bleed",def,layer)
	_check(hp - foe.hp == layer.per_tick, "PACT: already ticking ailments lose crit while the pact is worn")
	p.stat_bonuses.erase("pact_steady")
	hp = foe.hp
	foe._dot_tick("bleed",def,layer)
	_check(hp - foe.hp > layer.per_tick, "PACT: critical snapshots resume when the pact is removed")
	await _drop(main)

func _test_pact_catalog() -> void:
	var weapon := ItemDB.item("knight_blade")
	var preview := " ".join(CatalogInfo.affixes(weapon,3,"single","archer"))
	_check(preview.contains("Pact · Heavy Edge · Skill +20–30% / CD +35%") and preview.contains("Lifeburn · Skill +18–28% / −4% HP"), "PACT: catalog lists both skill rolls with their exact prices")
	_check(preview.contains("Direct +19–28% / no crit") and preview.contains("3 lanes / 55–70% each") and preview.contains("First affix 70%"), "PACT: keep the per-shot range and target floor distinct")
	var ring := ArtText.search_terms(ItemDB.item("falcon_ring"),"archer")
	_check(ring.contains("Pact") and ring.contains("Scatter") and not ring.contains("Evenhanded"), "PACT: searches show only pacts that can drop on the item")
	var mixed := _roll("wolf_fang_dagger",6042)
	var ground := GroundItem.new()
	ground.stack = mixed
	_check(ground.caption().suffix.contains("Pact") and ground.caption().suffix.contains("Rare technique"), "PACT: mixed loot keeps both ground markers")
	ground.stack = _roll("knight_blade",1579)
	_check(ground.caption().suffix == "  · Pact", "PACT: two pacts share one marker")
	ground.free()
	var caption := GearDB.affix_caption({"id":"pact_split","value":69},weapon)
	_check(caption == "T3 · Scatter · 3 lanes / 69% each  [55–70]" and GearDB.affix_line_text({"id":"pact_life","value":21}) == "Lifeburn · Skill +21% / −4% HP", "PACT: forge and history include the retained percentage and real price")

func _test_pact_view() -> void:
	var job := Game.new_class
	Game.new_class = "archer"
	var main := await _spawn()
	Game.new_class = job
	var g := _game(main)
	var p := g.player
	var inv := p.inventory
	p.level = 30
	p.skills.grant("pin_feather")
	var def := SkillDB.skill("pin_feather")
	var gear := _roll("knight_blade",2857)
	inv.equipped.weapon = gear
	inv.changed.emit()
	var ui: CanvasLayer = main.get_node("SkillUI")
	ui.toggle_window()
	ui._show_tooltip(ui.tree_slot(def.id))
	var rows := _tooltip_rows(ui)
	var life := ceili(p.max_hp * 0.04)
	_check(rows.get("Lifeburn") == "%d HP" % life and rows.get("MP") == "7", "PACT: explicit HP and MP are both visible on the same tooltip")
	_check(rows.get("Scatter") == "3 lanes / 70% each" and rows.get("Cast power") == "47%", "PACT: combined shot preview reports a single hit after both pacts")
	var sample := RuneText.sample(p,def,"")
	_check(sample.cost == "%d HP + 7 MP" % life and sample.power == "47%" and sample.reach.contains("3 lanes"), "PACT: rune comparison agrees on both prices, lanes and power")
	var note := " ".join(PactText.notes(gear,p))
	_check(note.contains("4% of max HP") and note.contains("once per pass") and note.contains("strongest"), "PACT: an inspection explains the per-pass rule, max HP basis and duplication")
	var steady := _roll("constellation_chain",678)
	inv.equipped.weapon = _roll("wolf_fang_dagger",111802)
	inv.changed.emit()
	_check(PactText.notes(steady,p)[0] == "Evenhanded disables your on-crit technique." and not " ".join(PactText.notes(_roll("wolf_fang_dagger",43),p)).contains("disables your"), "PACT: the warning uses only the outfit after replacing the selected slot")
	inv.equipped.necklace = steady
	inv.changed.emit()
	p.skills.grant("flying_blade")
	ui._show_tooltip(ui.tree_slot("flying_blade"))
	rows = _tooltip_rows(ui)
	_check(rows.get(ItemDB.stat_name("art_crit")) == "Blocked by Evenhanded" and rows.get("Evenhanded") == "Direct +21% / no crit", "PACT: the skill page explains a disabled pursuit and its tradeoff")
	ui.toggle_window()
	var book := GearCatalog.new()
	book.prepare(g)
	book.filter("Pact Scatter","weapon",0)
	_check(gear.def in book.results and not ItemDB.item("ember_blade") in book.results, "PACT: catalog filters match real weapons and spare the fixed pool")
	await _drop(main)
