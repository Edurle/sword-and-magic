extends "res://tests/harness.gd"
## 训练场实测施放、扣费、资源上限及传奇珠宝的顺序。逆时砂给瞬发技能加上可打断的读条。

func _trial(job: String, skill: String, rune: String, stone := "") -> Node2D:
	var old := Game.new_class
	Game.new_class = job
	var main := await _spawn()
	Game.new_class = old
	var g := _game(main)
	var p := g.player
	p.level = 30
	g.enter_training()
	(g.place as TrainingGround).lend_skills()
	p.skills.set_slot(0, skill)
	p.skills.inscribe(skill, rune)
	if stone != "":
		p.stars.light("echo" if stone == "hour" else "pulse", 30)
		p.stars.jewels.set_stone("pulse", stone, p.stars.lit)
		if stone == "hour":
			p.stars.assign("echo", skill, p.class_id)
	await _step(4)
	return main

func _colors(p: Player) -> Array:
	return p.sigils().map(func(s: Dictionary) -> int: return s.element)

func _test_rune_kiln() -> void:
	var main := await _trial("steamwright", "stoke", "kiln")
	var p := _game(main).player
	var def := SkillDB.skill("stoke")
	_wear(p, "furnace_focus")
	p.mp = 0
	p.special = 20
	_check(p.cast_gain(def) == 80 and not p.try_cast(0) and p.special == 20, "Kiln adds heat after equipment only on a paid cast")
	p.mp = 30
	_check(p.try_cast(0) and p.special == 100 and p.overheat_left() == 5 and p._segments.size() == 2
		and p._segments[0].damage == 28 and p._segments[1].damage == 46, "Kiln scales both hits and crosses the overheat threshold once")
	p.skills.reset_cooldowns()
	_check(not p.class_ready(def) and not p._is_ready(def), "Kiln cannot bypass the overheat lock")
	p.reset_practice(p.global_position)
	p.skills.inscribe(def.id, "")
	_check(p.cast_gain(def) == 60 and p.try_cast(0) and p.special == 60, "Clearing Kiln restores equipped heat")
	p.reset_practice(p.global_position)
	p.skills.set_slot(0, "flywheel")
	_check(p.skills.inscribe("flywheel", "kiln") and p.try_cast(0) and p.special == 20, "Kiln works on a free attack with zero base heat")
	await _drop(main)

func _test_rune_vent() -> void:
	var main := await _trial("steamwright", "piston_lift", "vent", "redline")
	var p := _game(main).player
	p.special = 29
	var mp := p.mp
	_check(not p.try_cast(0) and p.special == 29 and p.mp == mp, "Vent preserves the original heat requirement")
	p.special = 85
	_check(p.try_cast(0) and p.special == 35, "Vent spends the original 30 heat before cooling by 20")
	p.reset_practice(p.global_position)
	p.special = 43
	_check(p.try_cast(0) and p.special == 0, "Vent can drain the last fraction of its cooling allowance")
	p.reset_practice(p.global_position)
	p.skills.set_slot(0, "stoke")
	p.skills.inscribe("stoke", "vent")
	p.special = 60
	_check(p.cast_gain(SkillDB.skill("stoke")) == 0 and p.try_cast(0) and p.special == 40, "Vent suppresses the entire base gain and cools once for two hits")
	p.reset_practice(p.global_position)
	p.special = p.max_special
	_check(p.try_cast(0) and p.special == p.max_special and p.overheat_left() == 3.75
		and p.attack_def != null and p.attack_def.damage == 18, "Red furnace burns time and keeps the full heat lock during Vent")
	await _drop(main)

func _test_rune_bank() -> void:
	var main := await _trial("steamwright", "emergency_brake", "bank")
	var p := _game(main).player
	_check(not p.try_cast(0) and p.special == 0, "Bank cannot activate a vent while cool")
	p.special = p.max_special
	_check(p.try_cast(0) and not p.is_overheated() and p.special == 35, "Bank keeps a heat reserve after quenching")
	p.reset_practice(p.global_position)
	_wear(p, "steam_guard")
	p.skills.set_slot(0, "piston_dump")
	p.skills.inscribe("piston_dump", "bank")
	p.special = p.max_special
	_check(p.try_cast(0) and p.special == 40, "A hotter equipment restart replaces the Bank floor")
	p.reset_practice(p.global_position)
	p.skills.set_slot(0, "pressure_cannon")
	p.skills.inscribe("pressure_cannon", "bank")
	p.special = 59
	_check(not p.try_cast(0) and p.special == 59, "Bank cannot prepay the discharge threshold")
	p.special = 88
	_check(p.try_cast(0) and p.special == 35, "Bank sets a floor after spending the whole gauge")
	p.reset_practice(p.global_position)
	p.stars.light("pulse", 30)
	p.stars.jewels.set_stone("pulse", "backfire", p.stars.lit)
	p.special = 60
	_check(p.try_cast(0) and p.special == p.max_special and p.overheat_left() == 5
		and p.attack_def != null and p.attack_def.damage == 129, "Backfire fills the gauge after Bank and applies its own penalty")
	await _drop(main)

func _test_rune_spectrum() -> void:
	var main := await _trial("sorceress", "rimefire", "spectrum", "twins")
	var p := _game(main).player
	p.gain_sigil(3)
	p._tick_sigils(1)
	var first := p.sigils()
	_check(p.try_cast(0) and _colors(p) == [3, 0, 1, 0] and p.sigils().slice(0, 1) == first, "Twin ink fills the last slot before Spectrum without refreshing old sigils")
	p.reset_practice(p.global_position)
	p.stars.jewels.set_stone("pulse", "", p.stars.lit)
	_check(p.try_cast(0) and _colors(p) == [0, 1, 1] and p._segments.size() == 2
		and p._segments[0].damage == 42 and p._segments[1].damage == 62, "Spectrum adds only the opposite of the first element once per cast")
	var pairs := {"ember_bolt":[0, 1], "frost_bolt":[1, 0], "spark_bolt":[2, 3], "shadow_bolt":[3, 2]}
	for id: String in pairs:
		p.reset_practice(p.global_position)
		p.skills.set_slot(0, id)
		_check(p.skills.inscribe(id, "spectrum") and p.try_cast(0) and _colors(p) == pairs[id], "Spectrum pairs colors for " + id)
	await _drop(main)

func _test_rune_cycle_draw() -> void:
	var main := await _trial("sorceress", "rune_lance", "cycle", "prismink")
	var p := _game(main).player
	_wear(p, "inkwell_focus")
	_wear(p, "inkwell_ring")
	ArtisanRunes.release(p, SkillDB.skill("rune_lance"), RuneDB.rule("cycle"), AttackDef.Element.NONE)
	_check(p.sigil_count() == 0 and not p.try_cast(0), "Cycle needs an actual draw")
	for e in [0, 2, 1, 2]:
		p.gain_sigil(e)
	p._tick_sigils(1.5)
	var before := p.sigils()
	p.mp = 0
	_check(not p.try_cast(0) and p.sigils() == before, "A failed draw keeps every sigil and clock")
	p.mp = p.max_mp
	_check(p.try_cast(0) and _colors(p) == [0, 1, 2] and p.attack_def != null
		and p.attack_def.elements == [AttackDef.Element.LIGHT], "Cycle returns one newest light after Mirror and Prism ink consume two")
	_check(p.sigils().slice(0, 2) == [before[0], before[2]] and p.sigils().size() == 3
		and p.sigils()[2].left == p.sigil_rules().time, "Only the returned sigil starts a fresh timer")
	p.reset_practice(p.global_position)
	p.skills.inscribe("rune_lance", "")
	p.gain_sigil(1)
	_check(p.try_cast(0) and p.sigil_count() == 0, "Clearing Cycle restores normal consumption")
	await _drop(main)

func _test_rune_cycle_burst() -> void:
	var main := await _trial("sorceress", "sigil_burst", "cycle", "archive")
	var p := _game(main).player
	var bursts := []
	p.sigils_burst.connect(func(_def: SkillDef, mix: Dictionary) -> void: bursts.append(mix))
	for e in [3, 1, 0, 2]:
		p.gain_sigil(e)
	p._tick_sigils(1)
	var rest := p.sigils().slice(2)
	_check(p.try_cast(0) and bursts == [{"dark":1, "ice":1}] and _colors(p) == [0, 2, 3]
		and p.sigils().slice(0, 2) == rest and p.attack_def != null and p.attack_def.damage == 137, "Archive keeps the unspent pair and Cycle appends the first spent color")
	p.reset_practice(p.global_position)
	p.stars.jewels.set_stone("pulse", "", p.stars.lit)
	_wear(p, "orrery_focus")
	_wear(p, "orrery_ring")
	for e in [1, 2, 3, 0]:
		p.gain_sigil(e)
	_check(p.try_cast(0) and bursts.size() == 2 and SkillDB.weave_key(bursts[1]) == "all"
		and _colors(p) == [1, 1], "Orrery and Cycle each return one first color from the four-color burst")
	await _drop(main)

func _test_rune_primer() -> void:
	var main := await _trial("sorceress", "sigil_burst", "primer")
	var p := _game(main).player
	var def := SkillDB.skill("sigil_burst")
	var other := SkillDB.skill("astral_collapse")
	var bursts := []
	p.sigils_burst.connect(func(_def: SkillDef, mix: Dictionary) -> void: bursts.append(mix))
	var mp := p.mp
	_check(p.burst_need(def) == 1 and p.burst_need() == 2 and not p.try_cast(0) and p.mp == mp
		and ArtisanRunes.need(p, {"id":"primer", "amount":2}) == 1, "Primer cannot allow an empty burst")
	p.gain_sigil(3)
	_check(p.burst_ready(def) and p._is_ready(def) and not p.burst_ready() and not p.class_ready(other), "Primer changes readiness only for its own spell")
	_check(p.try_cast(0) and p.mp == mp - 60 and bursts == [{"dark":1}] and p.sigil_count() == 0
		and p.attack_def != null and p.attack_def.damage == 120, "A single sigil pays full mana and uses the base burst without a fabricated pair")
	p.reset_practice(p.global_position)
	for e in [0, 2, 2]:
		p.gain_sigil(e)
	_check(p.try_cast(0) and bursts.size() == 2 and bursts[1] == {"fire":1, "light":2} and p.sigil_count() == 0, "Primer still spends every available sigil")
	p.reset_practice(p.global_position)
	p.stars.light("pulse", 30)
	p.stars.jewels.set_stone("pulse", "archive", p.stars.lit)
	for e in [1, 0, 3]:
		p.gain_sigil(e)
	_check(p.try_cast(0) and bursts.size() == 3 and bursts[2] == {"ice":1, "fire":1} and _colors(p) == [3]
		and p.attack_def != null and p.attack_def.damage == 128, "Archive spends the original two and scales the actual mixed weave after Primer")
	p.reset_practice(p.global_position)
	p.skills.inscribe(def.id, "")
	p.gain_sigil(2)
	_check(not p.try_cast(0) and p.burst_need(def) == 2 and _colors(p) == [2], "Removing Primer restores the original threshold")
	await _drop(main)

func _test_rune_windup() -> void:
	var main := await _trial("sorceress", "rune_lance", "cycle", "hour")
	var p := _game(main).player
	var target := (_game(main).place as TrainingGround).room.monsters[0]
	p.gain_sigil(3)
	_check(p.try_cast(0) and p.is_casting() and p.sigil_count() == 0, "Cycle spends on press and waits for release")
	p.apply_ailment({"kind":"stun", "time":0.5}, target)
	await _step(28)
	_check(not p.is_casting() and p.sigil_count() == 0 and p.skills.cooldown_left("rune_lance") > 0, "Stun cancels the refund while preserving cooldown")
	p.reset_practice(p.global_position)
	p.gain_sigil(1)
	p.gain_sigil(0)
	_check(p.try_cast(0) and p.is_casting() and _colors(p) == [0], "A new cast consumes a different color")
	p.skills.inscribe("rune_lance", "")
	await _until(func() -> bool: return not p.is_casting(), 40)
	_check(_colors(p) == [0, 1], "The committed rune returns its actual draw once after all echoes finish winding up")
	await _drop(main)
	main = await _trial("steamwright", "steam_bolt", "vent", "hour")
	p = _game(main).player
	p.gain_special(45)
	_check(p.try_cast(0) and p.is_casting() and p.special == 45, "Vent waits for the projectile windup")
	p.skills.inscribe("steam_bolt", "")
	await _until(func() -> bool: return not p.is_casting(), 30)
	_check(p.special == 25, "Vent suppresses normal heat and cools once using the committed rune")
	await _drop(main)
