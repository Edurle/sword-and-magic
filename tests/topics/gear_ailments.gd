extends "res://tests/harness.gd"
## 异常与装备。首领能力、改刻和收招一律使用实际物品与 BattleSpace 命中流程。
const BLOOD := "trophy_thunder_ruins"
const TOXIN := "trophy_poison_marsh"
const ICE := "trophy_crystal_roots"
const HEX := "trophy_still_lake"
const VOLT := "trophy_sealed_hall"

func _test_reaction_config() -> void:
	GearAilmentDB.ensure_loaded()
	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GearAilmentDB.PATH))
	var bad := original.duplicate(true)
	bad.poison.targets = 2.5
	bad.curse.catalyst = "missing"
	bad.shock.fx = "bad"
	bad.bleed.cooldown = 1
	bad.freeze.chill_power = 99
	GearAilmentDB._parse(bad)
	_check(GearAilmentDB.errors.size() == 5 and GearAilmentDB.kind_for(BLOOD).is_empty(), "REACTION DB: reject fractional counts, unknown gear or art and impossible tuning")
	bad = original.duplicate(true)
	bad.shock.sources.append(BLOOD)
	bad.freeze.sources = ["launch_boots"]
	bad.curse.extra = 0
	bad.poison.sources = ["trophy_quicksand_ruins","trophy_rail_graveyard"]
	bad.poison.catalyst = "trophy_forest_trail"
	GearAilmentDB._parse(bad)
	_check(GearAilmentDB.errors.size() == 4 and GearAilmentDB.kind_for(BLOOD) == "bleed", "REACTION DB: reject duplicate or non-trophy sources and stray keys independently")
	GearAilmentDB._parse({"bleed":original.bleed})
	_check(GearAilmentDB.errors.size() == 1 and GearAilmentDB.rule("bleed").is_empty(), "REACTION DB: invalid root disables the feature")
	GearAilmentDB._parse(original)
	var count := 0
	for kind: String in original:
		var r: Dictionary = GearAilmentDB.rule(kind)
		var inv := Inventory.new()
		var extra := ItemStack.new(ItemDB.item(r.catalyst))
		for id: String in r.sources:
			var s := ItemStack.new(ItemDB.item(id))
			inv.equipped.clear()
			inv.equipped[s.def.slot] = s
			if GearAilmentDB.loadout(inv) != {kind:{"source":true,"boost":false}}:
				continue
			inv.equipped[extra.def.slot] = extra
			var active := GearAilmentDB.loadout(inv)
			if active == {kind:{"source":true,"boost":true}} and not GearAilmentDB.describe(id).is_empty() and not GearAilmentDB.describe(r.catalyst).is_empty():
				count += 1
	_check(GearAilmentDB.errors.is_empty() and count == 15, "REACTION DB: all fifteen sources can pair with their catalysts [%d]" % count)

func _reaction_room(gear: Array) -> Node2D:
	var old := Game.new_class
	Game.new_class = "warrioress"
	var main := await _spawn_main()
	Game.new_class = old
	await _clear_field(main)
	var p := _player(main)
	p.reset(_at(main, Vector2(360,461)))
	p.level = CharacterDB.max_level()
	for id: String in gear:
		p.inventory.add(ItemDB.item(id))
		p.inventory.equip_from(_ref_of(p.inventory, id))
	p.accuracy = 100
	p.crit_rate = -100
	return main

func _reaction_foe(main: Node2D, x := 530) -> Monster:
	var m := _spawn_monster(main, "slime", Vector2(x,461))
	m.arena = _player(main).arena
	m.max_hp = 99999
	m.hp = m.max_hp
	m.ailment_resist = 0
	return m

func _swing(p: Player, id := "searing_ground") -> AttackDef:
	var move := SkillDB.attack(SkillDB.skill(id),1)
	p.arts.prepare(move, p)
	move.kind = AttackDef.Kind.MELEE
	move.damage = 100
	move.box = Rect2(-110,0,720,500)
	move.area = null
	move.knockback = 0
	move.launch = 0
	move.stun = 0
	move.poise = 0
	move.debuff = {}
	move.hitstop = 0
	move.magic = false
	return move

func _resolve_hit(p: Player, move: AttackDef) -> void:
	var boxes: Array[Hitbox] = [Hitbox.new(p, move)]
	p.battle._resolve(boxes, p.arena, false)

func _bursts(p: Player) -> Array:
	return p.battle.hazards.filter(func(h: Hazard) -> bool: return h is TrophyPulse and not h.is_queued_for_deletion())


func _strike_basic(p: Player, step := -1) -> AttackDef:
	var move: AttackDef
	if step < 0:
		move = p._timed(SkillDB.style(p.class_id).heavy)
	else:
		p._start_step(step)
		move = p.attack_def
		p.cancel_attack()
		p.state = Entity.State.IDLE
	move.damage = 100
	move.box = Rect2(-90,0,325,500)
	move.area = null
	move.knockback = 0
	move.launch = 0
	move.stun = 0
	move.poise = 0
	move.hitstop = 0
	move.magic = false
	_resolve_hit(p, move)
	return move

func _waves(p: Player, fx: String) -> Array:
	return _bursts(p).filter(func(h: TrophyPulse) -> bool: return h._fx == fx and h._piece == "")

func _test_reaction_bleed() -> void:
	var main := await _reaction_room([BLOOD,"launch_boots"])
	var p := _player(main)
	var m := _reaction_foe(main)
	var move := _swing(p)
	_resolve_hit(p, move)
	var layer := _layer(m,"bleed")
	_check(not layer.is_empty() and layer.source == p and m.ticks_left(layer) == 6, "REACTION BLEED: a direct cast starts six ticks")
	await _step(38)
	_check(not layer.is_empty() and m.ticks_left(layer) == 5, "REACTION BLEED: one tick is already spent")
	var bursts := []
	p.battle.ailment_ticked.connect(func(e: Entity,k: String,s: Entity,d: int) -> void:
		if e == m and k == "bleed" and s == p:
			bursts.append(d))
	var expected := roundi(layer.get("per_tick",0) * 5 * 1.25)
	_strike_basic(p)
	_check(bursts == [expected] and expected > 0 and not m.ailments.has("bleed"), "REACTION BLEED: cash only the five remaining ticks with original ownership")
	_check(m.ailments.has("armor_break"), "REACTION BLEED: boots add armor break")
	_resolve_hit(p, move)
	_strike_basic(p)
	_check(bursts.size() == 1 and not m.ailments.has("bleed"), "REACTION BLEED: repeating a field or swinging again cannot pay twice")
	await _drop(main)

func _test_reaction_poison() -> void:
	var main := await _reaction_room([TOXIN,"crowd_stride"])
	var p := _player(main)
	var m := _reaction_foe(main)
	_resolve_hit(p,_swing(p))
	await _step(43)
	var first := _reaction_foe(main,810)
	var next := _reaction_foe(main,746)
	var far := _reaction_foe(main,908)
	var deep := _reaction_foe(main,718)
	deep.global_position.y += 158
	var immune := _reaction_foe(main,691)
	immune.ailment_resist = 200
	var layer := _layer(m,"poison")
	_strike_basic(p)
	var a := _layer(first,"poison")
	var b := _layer(next,"poison")
	_check(not a.is_empty() and not b.is_empty() and not far.ailments.has("poison"), "REACTION POISON: only the two nearest eligible enemies receive poison")
	_check(not immune.ailments.has("poison") and not deep.ailments.has("poison"), "REACTION POISON: respect resist and depth")
	_check(not a.is_empty() and a.left == layer.left and a.tick == layer.tick and a.source == p and a.left < 4, "REACTION POISON: carry remaining clock and tick phase, no duration reset")
	_check(m.ailments.has("poison") and layer.get("spent",false) and a.get("spent",false), "REACTION POISON: trousers preserve damage, no secondary spread")
	p.global_position.x += 235
	_strike_basic(p)
	_check(not far.ailments.has("poison"), "REACTION POISON: no runaway infection")
	await _drop(main)

func _test_reaction_curse() -> void:
	var main := await _reaction_room([HEX,"tidal_mantle"])
	var p := _player(main)
	var m := _reaction_foe(main)
	_resolve_hit(p,_swing(p))
	await _step(12)
	var far := _reaction_foe(main,990)
	var other := _reaction_foe(main,802)
	var old := _layer(m,"curse")
	_strike_basic(p)
	_check(m.ailments.has("armor_break") and not m.ailments.has("curse"), "REACTION CURSE: consume the original curse for armor break")
	var sent := _layer(other,"curse")
	_check(not sent.is_empty() and sent.left == old.left and sent.source == p and not far.ailments.has("curse"), "REACTION CURSE: move remaining duration to the nearest eligible enemy")
	_check(other.ailments.has("armor_break"), "REACTION CURSE: mantle also exposes the recipient")
	await _drop(main)

func _test_reaction_frost() -> void:
	for armor in [false,true]:
		var main := await _reaction_room([ICE,"trophy_wailing_sea"])
		var p := _player(main)
		var m := _reaction_foe(main)
		m.super_armor = armor
		_resolve_hit(p,_swing(p))
		var key := "frost" if armor else "freeze"
		_check(m.ailments.has(key) and m.is_frozen() != armor, "REACTION ICE: armored enemies get chill instead of freeze")
		await _step(20)
		_check(m.ailments.has(key) and not m.is_airborne(), "REACTION ICE: the prow's own auto-launch cannot spend the freeze")
		var swing := p._timed(SkillDB.style(p.class_id).heavy)
		swing.damage = 100
		swing.launch = 810
		swing.knockback = 0
		swing.hitstop = 0
		_resolve_hit(p,swing)
		var waves := _waves(p,"glacier")
		_check(not m.ailments.has(key) and waves.size() == 1 and waves[0].def.damage == (28 if armor else 55), "REACTION ICE: sample before launch clears control and scale the blast")
		_check(waves.size() == 1 and waves[0].def.launch == 720 and waves[0].def.branch and waves[0].def.link_seed.is_empty(), "REACTION ICE: prow launches without opening a new link")
		var hp := m.hp
		await _step(10)
		_check(m.hp < hp and m.is_airborne() != armor, "REACTION ICE: shard damage goes through real hits and honors armor")
		await _drop(main)

func _test_reaction_charge() -> void:
	var main := await _reaction_room([VOLT])
	var p := _player(main)
	var m := _reaction_foe(main)
	_resolve_hit(p,_swing(p))
	var hit := _strike_basic(p,0)
	_resolve_hit(p,hit)
	_check(_layer(m,"shock").get("charge",0) == 1, "REACTION ARC: a returning projectile charges once per target")
	_strike_basic(p,1)
	var choice := p.arts.ailments.choice(p,m)
	_check(not choice.is_empty() and GearAilments.charge(choice) == 2, "REACTION ARC: second basic adds one more bolt")
	var last := _strike_basic(p,2)
	_resolve_hit(p,last)
	var arcs := _waves(p,"plasma")
	_check(arcs.size() == 1 and arcs[0]._beats == 3 and arcs[0].def.damage == 24 and not m.ailments.has("shock"), "REACTION ARC: discharge three pulses once on the final basic")
	_check(p.basic_combo[2].reaction.is_empty(), "REACTION ARC: cast stamps never leak to the shared basic template")
	await _drop(main)
	main = await _reaction_room([VOLT,"sky_chime"])
	p = _player(main)
	m = _reaction_foe(main)
	_resolve_hit(p,_swing(p))
	_strike_basic(p)
	arcs = _waves(p,"plasma")
	_check(arcs.size() == 1 and arcs[0]._beats == 2, "REACTION ARC: a heavy can spend the chime's free charge immediately")
	await _drop(main)

func _test_reaction_classes() -> void:
	var main := await _reaction_room(["trophy_wailing_sea"])
	var p := _player(main)
	var m := _reaction_foe(main)
	for job: String in ["archer","warrioress","steamwright","sorceress"]:
		p.set_base_class(job)
		p.accuracy = 100
		m.apply_ailment({"kind":"freeze","time":2},p)
		_strike_basic(p,0)
		_strike_basic(p,1)
		var held := m.is_frozen()
		var hit := _strike_basic(p,2)
		_check(held and hit.reaction.get("used",false) and not m.is_frozen(), "REACTION BASIC: %s can finish its own native freeze with the third basic" % job)
	await _drop(main)

func _test_reaction_safety() -> void:
	var main := await _reaction_room([BLOOD,TOXIN])
	var p := _player(main)
	var m := _reaction_foe(main)
	var other := _reaction_foe(main,566)
	m.gain_shield(CharacterDB.Shield.PHYSICAL, 5, 100000)
	other.gain_shield(CharacterDB.Shield.PHYSICAL, 5, 100000)
	_resolve_hit(p,_swing(p))
	_check(m.ailments.is_empty() and p.arts.ailments._ready.is_empty(), "REACTION GUARD: physical shield blocks the skill without spending the source")
	m.shields.clear()
	other.shields.clear()
	var branch := _swing(p)
	branch.branch = true
	_resolve_hit(p,branch)
	_check(m.ailments.is_empty() and other.ailments.is_empty(), "REACTION GUARD: no proc from a derived attack")
	var move := _swing(p)
	_resolve_hit(p,move)
	_resolve_hit(p,move)
	_check(m.ailments.size() == 1 and m.ailments.has("bleed") and other.ailments.is_empty(), "REACTION GUARD: one application opportunity across a crowd and repeated pulses")
	_resolve_hit(p,_swing(p))
	_check(m.ailments.has("poison") and not other.ailments.has("poison"), "REACTION GUARD: an independent cast can add a second effect")
	m.gain_shield(CharacterDB.Shield.PHYSICAL,5,100000)
	_strike_basic(p)
	_check(m.ailments.size() == 2, "REACTION GUARD: a shielded heavy preserves both resources")
	m.shields.clear()
	_strike_basic(p)
	_check(not m.ailments.has("bleed") and m.ailments.has("poison") and other.ailments.is_empty(), "REACTION GUARD: spend just the displayed reaction")
	_strike_basic(p)
	_check(not m.ailments.has("poison") and other.ailments.has("poison"), "REACTION GUARD: no trousers means the original loses its poison")
	m.apply_ailment({"kind":"bleed","time":3,"damage":10},other)
	_strike_basic(p)
	_check(m.ailments.has("bleed"), "REACTION GUARD: do not steal another source's layer")
	await _drop(main)

func _test_reaction_swap() -> void:
	var main := await _reaction_room([BLOOD])
	var p := _player(main)
	var m := _reaction_foe(main)
	var inv := p.inventory
	m.ailment_resist = 200
	_resolve_hit(p,_swing(p))
	_check(m.ailments.is_empty() and p.arts.ailments._ready.has("bleed"), "REACTION SWAP: even a resisted attempt starts cooldown")
	m.ailment_resist = 0
	var old := _swing(p)
	inv.unequip(ItemDB.item(BLOOD).slot)
	inv.equip_from(_ref_of(inv,BLOOD))
	_resolve_hit(p,_swing(p))
	_check(m.ailments.is_empty(), "REACTION SWAP: re-equipping does not reset the cooldown")
	await _step(244)
	_resolve_hit(p,old)
	_check(m.ailments.is_empty(), "REACTION SWAP: stale hit cannot start a new ailment")
	_resolve_hit(p,_swing(p))
	var released := p._timed(SkillDB.style(p.class_id).heavy)
	p.arts.clear_chain()
	_resolve_hit(p,released)
	_check(m.ailments.has("bleed"), "REACTION SWAP: a pending heavy loses its reaction on room change")
	await _drop(main)

func _test_reaction_imprint() -> void:
	var main := await _reaction_room(["trophy_forge_remains"])
	var p := _player(main)
	var inv := p.inventory
	var m := _reaction_foe(main)
	var donor := ItemStack.new(ItemDB.item(ICE))
	inv.add_stack(donor)
	inv.extract_imprint(_ref_of(inv,ICE),donor)
	inv.add_gold(800)
	var pos := Inventory.Ref.equip("ring")
	var ring := inv.stack_at(pos)
	_check(p.arts.ailments.active.is_empty() and inv.apply_imprint(pos,ring,ICE,ring.def.id), "REACTION IMPRINT: a plain ring accepts a cold power with its native trigger")
	_check(p.arts.ailments.active.has("freeze") and GearAilmentDB.power_id(inv,ring) == ICE, "REACTION IMPRINT: power follows the donor")
	var items: CanvasLayer = main.get_node("ItemUI")
	items.show_item_tooltip(ring.def,"","",ring)
	var hint: Label = items._tt_extra.get_node_or_null("ReactionHint")
	_check(hint != null and hint.text.contains(GearAilmentDB.title("freeze")) and hint.text.contains(I18n.t(ItemDB.item("trophy_wailing_sea").display_name)), "REACTION IMPRINT: explain the reaction and matching catalyst on the host")
	_resolve_hit(p,_swing(p))
	_check(m.is_frozen(), "REACTION IMPRINT: apply the imprinted ailment in combat")
	_check(inv.apply_imprint(pos,ring,ring.def.id,ICE) and p.arts.ailments.active.is_empty(), "REACTION IMPRINT: borrowing only a trigger grants no source")
	items.show_item_tooltip(ring.def,"","",ring)
	_check(not items._tt_extra.has_node("ReactionHint"), "REACTION IMPRINT: no stale hint after reverting power")
	await _drop(main)

func _test_reaction_transfer() -> void:
	var main := await _reaction_room([TOXIN])
	var p := _player(main)
	var m := _reaction_foe(main)
	_resolve_hit(p,_swing(p))
	_strike_basic(p)
	_check(m.ailments.has("poison") and not _layer(m,"poison").get("spent",false), "REACTION TRANSFER: no destination means no lost poison")
	var other := _reaction_foe(main,812)
	m.hp = 1
	_strike_basic(p)
	_check(m.is_dead() and other.ailments.has("poison"), "REACTION TRANSFER: lethal finisher can pass poison from the defeated target")
	await _drop(main)
	main = await _reaction_room([HEX])
	p = _player(main)
	m = _reaction_foe(main)
	_resolve_hit(p,_swing(p))
	_strike_basic(p)
	_check(m.ailments.has("armor_break") and not m.ailments.has("curse"), "REACTION TRANSFER: curse exposes even a lone enemy")
	await _drop(main)

func _test_reaction_order() -> void:
	var main := await _reaction_room([BLOOD])
	var p := _player(main)
	var m := _reaction_foe(main)
	_resolve_hit(p,_swing(p))
	var old := _swing(p)
	_resolve_hit(p,old)
	await _step(250)
	_resolve_hit(p,old)
	_check(not m.ailments.has("bleed"), "REACTION ORDER: a field cast during cooldown cannot claim a later activation")
	_resolve_hit(p,_swing(p))
	var a := _layer(m,"bleed")
	var close := p._timed(SkillDB.style(p.class_id).heavy)
	close.damage = 1
	close.hitstop = 0
	close.knockback = 0
	var boxes: Array[Hitbox] = [Hitbox.new(p,close)]
	var payouts := []
	p.battle.ailment_ticked.connect(func(e: Entity,k: String,s: Entity,_d: int) -> void:
		if e == m and k == "bleed" and s == p and e.is_dead():
			payouts.append(k))
	m.hp = m.damage_taken(boxes[0],false) + 1
	p.battle._resolve(boxes,p.arena,false)
	_check(not a.is_empty() and m.is_dead() and payouts == ["bleed"], "REACTION ORDER: delayed bleed kill belongs to the player exactly once")
	await _drop(main)
