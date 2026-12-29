extends "res://tests/harness.gd"
## 补上散件生成、真实按键、掠影消耗、训练记录与提示。连锋爆震和背水几何另有专项测试。

func _roll(id: String, number: int) -> ItemStack:
	var rng := RandomNumberGenerator.new()
	rng.seed = number
	return GearDB.generate(ItemDB.item(id),rng)

func _test_surge_rules() -> void:
	var cfg := {"dodge_ms":3000,"hp_pct":35,"hits":5,"chain_ms":2000}
	var errors := []
	var fail := func(msg: String) -> void: errors.append(msg)
	_check(SurgeRules.parse(cfg,fail) == cfg and errors.is_empty(), "SURGE: parse complete conditions")
	var valid := true
	for key: String in cfg:
		valid = valid and GearDB.surge_rule(key) == cfg[key]
		for bad in [0,1.5,false,"4",SurgeRules.LIMITS[key][1]+1]:
			var data := cfg.duplicate()
			data[key] = bad
			errors.clear()
			valid = valid and SurgeRules.parse(data,fail).is_empty() and errors.size() == 1
	_check(valid,"SURGE: each rule matches live data and rejects invalid thresholds")
	errors.clear()
	_check(SurgeRules.parse(null,fail).is_empty() and SurgeRules.parse({},fail).is_empty() and SurgeRules.parse(cfg.merged({"x":3}),fail).is_empty() and errors.size() == 3, "SURGE: missing and extra configuration fields cannot grant a trigger")
	var slots := {"surge_dodge":["weapon","shoes","belt","earring","title"],"surge_area":["weapon","shoulder","top","bottom","magic_stone"],"surge_chain":["weapon","ring","necklace","bracelet","support"]}
	var limits := {"surge_dodge":Vector2i(45,70),"surge_area":Vector2i(30,50),"surge_chain":Vector2i(55,90)}
	for key: String in slots:
		var entry := GearDB.affix_entry(key)
		valid = valid and entry.slots == slots[key] and entry.variable_only and is_equal_approx(entry.weight,1.6) and entry.stat == key
		valid = valid and GearDB.affix_range(entry,60) == limits[key] and GearDB.affix_range(entry,1) == limits[key]
	_check(valid,"SURGE: static bounds, slot matrix and low weights")
	for id in ItemDB.ids():
		var def := ItemDB.item(id)
		if def.type != ItemDef.Type.EQUIPMENT:
			continue
		var pool := GearDB.affix_pool_for(def)
		for key: String in slots:
			var allowed: bool = def.rarity in ["rare","unique","legendary"] and def.set_id == "" and def.slot in slots[key]
			valid = valid and pool.has(GearDB.affix_entry(key)) == allowed
	_check(valid,"SURGE: triggers follow slot restrictions on rare, unique and legendary loose gear only")

func _test_surge_roll() -> void:
	var low := _roll("wolf_fang_dagger",3050)
	var pair := _roll("knight_blade",2168)
	_check(low.affix_stats().get("surge_area") == 50 and pair.affix_stats() == {"surge_dodge":46.0,"surge_chain":90.0},"SURGE: a max roll from a level-one rare weapon and two triggers sharing one rare item")
	var inv := Inventory.new()
	inv.equipped.weapon = pair
	inv.equipped.ring = _roll("falcon_ring",4172)
	inv.equipped.necklace = _roll("constellation_chain",879)
	_check(inv.stat_totals().get("surge_chain") == 90 and inv.equip_delta(low).get("surge_chain") == -3.0,"SURGE: strongest single trigger and next strongest on swap")
	pair.durability = 0
	_check(inv.stat_totals().get("surge_chain") == 87 and not inv.stat_totals().has("surge_dodge"),"SURGE: broken gear cannot arm a window")
	var item := _roll("knight_blade",2168)
	for line in item.affixes:
		line.locked = line.id == "surge_chain"
	var saved := item.to_save()
	var loaded := ItemStack.from_save(SaveDB._stack(saved,"surge"))
	_check(loaded.to_save() == saved and loaded.locked_affixes() == 1,"SURGE: real affixes keep their values and lock in a save")
	var rng := RandomNumberGenerator.new()
	rng.seed = 207
	var held := true
	for i in 60:
		var fresh := GearDB.reroll_affixes(loaded,rng)
		loaded.affixes = fresh.lines
		held = held and fresh.changed == 1 and loaded.affix_stats().get("surge_chain") == 90 and loaded.locked_affixes() == 1
	_check(held,"SURGE: reforging preserves the locked trigger")
	var errors := []
	var clean := GearDB.fix_affixes(ItemDB.item("falcon_ring"),[{"id":"surge_area","value":40},{"id":"surge_chain","value":999}],"test",func(msg: String): errors.append(msg))
	_check(errors.size() == 2 and clean.size() == 1 and clean[0].value == 90,"SURGE: illegal slot rejected and high value clamped")

func _dojo() -> Node2D:
	var old := Game.new_class
	Game.new_class = "warrioress"
	var main := await _spawn()
	Game.new_class = old
	var g := _game(main)
	g.enter_training()
	var hall := g.place as TrainingGround
	hall.lend_skills()
	var p := hall.p
	p.inventory.equipped.weapon = _roll("wolf_fang_dagger",18)
	p.inventory.changed.emit()
	p.attack_speed = 1
	p.facing = 1
	p.accuracy = 500
	p.crit_rate = -100
	var m := hall.room.monsters[0]
	m.global_position = p.global_position + Vector2(128,0)
	m.facing = -1
	m.accuracy = 500
	await _step(3)
	return main

func _avoid(hall: TrainingGround, step: bool, delay := 0) -> void:
	if step:
		Input.action_press("move_left")
	await _tap("defend")
	Input.action_release("move_left")
	if delay > 0:
		await _step(delay)
	var move := AttackDef.make({"box":Rect2(-30,0,600,315),"damage":41,"hitstop":0.0})
	hall.p.battle._resolve([Hitbox.new(hall.room.monsters[0],move)],hall.p.arena,false)

func _test_surge_dodge() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	await _avoid(hall,true)
	_check(p.reversal.cue == "Perfect dodge" and p.surge_dodge.left == 3.0 and p.surge_dodge.power == 56,"SURGE: directional perfect dodge arms the live roll")
	p.surge_dodge.advance(p,1.0)
	p.inventory.changed.emit()
	_check(p.surge_dodge.left == 2 and hall.report.journal.gear.is_empty(),"SURGE: refresh and elapsed time neither extend nor spend a window")
	p.surge_dodge.advance(p,2.0)
	_check(p.surge_dodge.power == 0 and p.surge_dodge.left == 0,"SURGE: ready for only three seconds")
	hall.restart()
	await _step(4)
	hall.room.monsters[0].global_position = p.global_position + Vector2(128,0)
	hall.room.monsters[0].facing = -1
	p.facing = 1
	await _avoid(hall,false)
	_check(p.reversal.cue == "Perfect guard" and p.surge_dodge.power == 0,"SURGE: perfect guard is not a dodge")
	hall.restart()
	await _step(4)
	hall.room.monsters[0].global_position = p.global_position + Vector2(128,0)
	hall.room.monsters[0].facing = -1
	await _avoid(hall,true,6)
	_check(p.reversal.cue == "Evasion" and p.surge_dodge.left == 0,"SURGE: a late evasive step is not a perfect dodge")
	await _drop(main)

func _test_surge_strike() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var m := hall.room.monsters[0]
	var move := AttackDef.make({"damage":100,"knockback":0,"stun":0,"hitstop":0.0,"box":Rect2(0,0,300,260)})
	var hit := Hitbox.new(p,move)
	var raw := m.damage_taken(hit)
	p.surge_dodge.ready(p,false)
	var boosted := roundi(raw*1.56)
	_check(raw > 1 and m.damage_taken(hit) == boosted and p.surge_dodge.power == 56,"SURGE: melee preview includes the bonus without consuming it")
	m.gain_shield(CharacterDB.Shield.PHYSICAL,2.0,1)
	_check(m.damage_taken(hit) == raw and m.take_hit(p,hit) == raw-1 and p.surge_dodge.left == 3.0,"SURGE: shield overflow leaves the charge intact")
	_check(m.take_hit(p,hit) == boosted and m.damage_taken(hit) == raw and p.surge_dodge.left == 0,"SURGE: one unshielded target takes the real bonus, not the rest of a sweep")
	var log := hall.report.journal
	_check(log.gear_count == 1 and log.gear[0].info.key == "surge_dodge" and log.gear[0].info.power == 56,"SURGE: only the spent effect appears in the equipment log")
	p.inventory.equipped.erase("weapon")
	p.inventory.changed.emit()
	_check(log.gear_count == 1 and TrainingJournal.describe(log.gear[0])[2].contains("56%"),"SURGE: removing the weapon leaves the recorded power unchanged")
	await _drop(main)

func _test_surge_gates() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var m := hall.room.monsters[0]
	var move := AttackDef.make({"damage":91,"magic":true,"kind":AttackDef.Kind.SHOT})
	var hit := Hitbox.new(p,move)
	p.surge_dodge.ready(p,false)
	var skip := true
	for key: String in ["branch","returned","pulse_only","affix_hit"]:
		move.set(key,true)
		skip = skip and SurgeDodge.bonus(m,hit,false) == 0
		move.set(key,false)
	hit.area = true
	skip = skip and SurgeDodge.bonus(m,hit,false) == 0
	hit.area = false
	move.kind = AttackDef.Kind.FIELD
	_check(skip and SurgeDodge.bonus(m,hit,false) == 0,"SURGE: no charge for fields, secondary, reflected and pulsing attacks")
	move.kind = AttackDef.Kind.SHOT
	m.gain_shield(CharacterDB.Shield.MAGIC,1.0,1)
	_check(SurgeDodge.bonus(m,hit,false) == 0 and SurgeDodge.bonus(m,hit,true) == 56,"SURGE: piercing a magic shield allows a direct shot")
	p.inventory.equipped.weapon = _roll("wolf_fang_dagger",2101)
	p.inventory.changed.emit()
	_check(p.surge_dodge.left == 0,"SURGE: swapping to a higher roll does not inherit readiness")
	p.surge_dodge.ready(p,false)
	p.input_locked = true
	p.surge_dodge.advance(p,0.1)
	p.input_locked = false
	_check(p.surge_dodge.left == 0,"SURGE: locked input clears the window")
	p.surge_dodge.ready(p,false)
	hall.restart()
	_check(p.surge_dodge.power == 0 and p.surge_dodge.left == 0,"SURGE: training restarts without charges")
	await _drop(main)

func _test_surge_text() -> void:
	var item := _roll("knight_blade",2168)
	var pool := " ".join(CatalogInfo.affixes(item.def,3,"single","archer"))
	_check(pool.contains("Perfect dodge → hit +45–70%") and pool.contains("HP ≤35% → depth +30–50%") and pool.contains("5 hits → burst 55–90%") and pool.contains("First affix 90%"),"SURGE: catalog lists the three conditions and first affix floor")
	var lookup := ArtText.search_terms(ItemDB.item("falcon_ring"),"archer")
	_check(lookup.contains("Triggered") and lookup.contains("Onslaught") and not lookup.contains("Slipstream"),"SURGE: search terms follow slot exclusions")
	var ground := GroundItem.new()
	ground.stack = item
	_check(ground.caption().suffix == "  · Triggered","SURGE: two conditional stats share a single marker")
	ground.stack = _roll("bell_axe",241)
	_check(ground.caption().suffix.contains("Triggered") and ground.caption().suffix.contains("Pact"),"SURGE: trigger and pact coexist on a real axe")
	ground.free()
	var lines := " ".join(SurgeText.notes(item))
	_check(lines.contains("3 s") and lines.contains("2 s") and lines.contains("strongest") and SurgeText.notes(item).size() == 3,"SURGE: inspection shows both windows and the maximum rule once")
	_check(GearDB.affix_caption({"id":"surge_chain","value":90},item.def) == "T3 · Onslaught · 5 hits → burst 90%  [55–90]","SURGE: the smith quotes the exact damage and limits")

func _test_surge_cue() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var cue := SurgeCue.new()
	cue.sync(p,false)
	_check(not cue.visible and cue.rows.is_empty(),"SURGE: inactive gear does not crowd combat")
	p.stat_bonuses.surge_area = 40
	p.stat_bonuses.surge_chain = 60
	p.hp = floori(p.max_hp*0.35)
	p.surge_dodge.ready(p,false)
	p.surge_dodge.advance(p,1.5)
	var hit := Hitbox.new(p,AttackDef.make({"damage":55}))
	p.surge_chain.landed(p,hall.room.monsters[0],hit)
	cue.sync(p,false)
	_check(cue.visible and cue.rows.size() == 3 and cue.rows[0].fraction == 0.5 and cue.rows[0].label.contains("1.5") and cue.rows[1].label.ends_with("+40%") and cue.rows[2].label.ends_with("1/5"),"SURGE: all three effects display actual remaining time, depth and count")
	cue.sync(p,true)
	_check(not cue.visible and cue.rows.is_empty(),"SURGE: hidden panels leave no stale HUD")
	p.hp = p.max_hp
	p.surge_dodge.advance(p,2)
	p.surge_chain.advance(p,1)
	cue.sync(p,false)
	_check(cue.rows.size() == 1 and cue.rows[0].key == "surge_chain" and cue.rows[0].fraction == 0.5,"SURGE: recovery and timeout leave only the active chain meter")
	cue.free()
	await _drop(main)

func _test_surge_preview() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	p.level = 30
	p.inventory.equipped.weapon = _roll("bell_axe",241)
	p.inventory.changed.emit()
	p.hp = p.max_hp
	p.skills.set_slot(0,"moon_hook")
	var ui: CanvasLayer = main.get_node("SkillUI")
	ui.toggle_window()
	ui._show_tooltip(ui.tree_slot("moon_hook"))
	var cap := floori(p.max_hp*0.35)
	_check(_tooltip_rows(ui).get("Last Stand") == "After cost ≤%d HP" % cap,"SURGE: inactive skills show the health threshold")
	p.hp = floori(p.max_hp*0.38)
	ui._show_tooltip(ui.tree_slot("moon_hook"))
	_check(_tooltip_rows(ui).get("Last Stand") == "Depth +42% after cost" and p.hp > cap, "SURGE: lifeburn crosses the threshold and the tooltip anticipates it")
	ui.toggle_window()
	_check(p.try_cast(0) and p.hp <= cap and hall.report.journal.gear.any(func(r: Dictionary) -> bool: return r.info.get("key") == "surge_area" and r.info.power == 42 and r.info.skill == "moon_hook"), "SURGE: committed skill depth reaches the equipment history")
	await _drop(main)
