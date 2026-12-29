extends "res://tests/harness.gd"
## 在训练场实测女巫师的产印、爆发与取色，覆盖装备和星盘改型后的施放快照。

func _sigil_trial(id: String, skill: String) -> Node2D:
	var old := Game.new_class
	Game.new_class = "sorceress"
	var main := await _spawn()
	Game.new_class = old
	var g := _game(main)
	var p := g.player
	p.level = 30
	g.enter_training()
	(g.place as TrainingGround).lend_skills()
	p.skills.set_slot(0, skill)
	p.stars.light("pulse", p.level)
	p.stars.jewels.set_stone("pulse", id, p.stars.lit)
	await _step(3)
	return main

func _colors(p: Player) -> Array:
	return p.sigils().map(func(s: Dictionary) -> int: return s.element)

func _test_twins_price() -> void:
	var main := await _sigil_trial("twins", "rimefire")
	var p := _game(main).player
	var spell := SkillDB.skill("rimefire")
	_wear(p, "orrery_focus")
	var triggers := []
	p.relic_triggered.connect(func(id: String) -> void: triggers.append(id))
	_check(p.mp_cost(spell) == 18 and p.mp_cost(SkillDB.skill("sigil_burst")) == 60 and p.mp_cost(SkillDB.skill("ink_skip")) == 6, "TWINS: surcharge after the 4 MP discount, only on generators")
	p.mp = 17
	_check(not p.try_cast(0) and p.mp == 17 and p.sigil_count() == 0 and triggers.is_empty(), "TWINS: unaffordable casts do not generate sigils")
	p.mp = 18
	_check(p.try_cast(0) and p.mp == 0 and _colors(p) == [0, 1, 0, 1] and triggers == ["twins"], "TWINS: one payment and one proc per cast, one copy per color")
	p.reset_practice(p.global_position)
	p.stars.light("spark", p.level)
	for e in [3, 2]:
		p.gain_sigil(e)
	_check(p.mp_cost(spell) == 21 and p.try_cast(0) and _colors(p) == [3, 2, 0, 1] and triggers == ["twins"], "TWINS: 29 percent after sigil and equipment costs, both base colors take priority at the cap")
	await _drop(main)

func _test_twins_echo() -> void:
	var main := await _sigil_trial("twins", "thunder_strike")
	var p := _game(main).player
	p.stars.light("echo", p.level)
	p.stars.assign("echo", "thunder_strike", p.class_id)
	_check(p.try_cast(0) and p._segments.size() == 3 and _colors(p) == [2, 2], "TWINS: three echoes still generate exactly two light sigils")
	p.reset_practice(p.global_position)
	p.stars.jewels.set_stone("pulse", "", p.stars.lit)
	_check(p.mp_cost(SkillDB.skill("thunder_strike")) == 20 and p.try_cast(0) and _colors(p) == [2], "TWINS: unsocket restores original price and gain")
	await _drop(main)

func _test_archive_weave() -> void:
	var main := await _sigil_trial("archive", "sigil_burst")
	var p := _game(main).player
	_wear(p, "orrery_focus")
	_wear(p, "orrery_ring")
	var bursts := []
	p.sigils_burst.connect(func(_def: SkillDef, mix: Dictionary) -> void: bursts.append(mix))
	for e in [0, 1, 3]:
		p.gain_sigil(e)
	p._tick_sigils(1.25)
	p.gain_sigil(2)
	var rest := p.sigils().slice(2)
	var pair := {"fire":1, "ice":1}
	var spell := SkillDB.skill("sigil_burst")
	var base := SkillDB.attack(spell, 1, p.skill_damage_scale(spell.id), 1.0, pair)
	_check(p.sigil_mix() == pair and p.sigil_count() == 4 and p.burst_ready(), "ARCHIVE: preview reads only the first two, without spending")
	_check(p.try_cast(0) and bursts == [pair] and p.sigils() == rest and p.burst_ready(), "ARCHIVE: no four-color refund, next pair retains both clocks")
	_check(p.attack_def != null and p.attack_def.elements == base.elements and p.attack_def.damage == roundi(base.damage * 0.73), "ARCHIVE: apply penalty to the equipped two-color weave")
	p.reset_practice(p.global_position)
	p.stars.jewels.set_stone("pulse", "", p.stars.lit)
	for e in [0, 1, 3, 2]:
		p.gain_sigil(e)
	_check(p.try_cast(0) and bursts.size() == 2 and SkillDB.weave_key(bursts[1]) == "all" and _colors(p) == [0], "ARCHIVE: removing jewel restores full weave and Orrery refund")
	await _drop(main)

func _test_archive_collapse() -> void:
	var main := await _sigil_trial("archive", "astral_collapse")
	var p := _game(main).player
	p.stars.light("echo", p.level)
	p.gain_sigil(2)
	_check(not p.try_cast(0) and _colors(p) == [2], "ARCHIVE: minimum cost still applies")
	p.gain_sigil(2)
	p.gain_sigil(0)
	_check(p.try_cast(0) and _colors(p) == [0] and p._segments.size() == 2 and p._segments[0].damage == 12 and p._segments[1].damage == 111 and p._segments[0].pull == 1020, "ARCHIVE: 79 percent on both fields without reducing pull")
	await _drop(main)

func _test_prismink_draw() -> void:
	var main := await _sigil_trial("prismink", "ink_skip")
	var p := _game(main).player
	var spell := SkillDB.skill("ink_skip")
	var triggers := []
	p.relic_triggered.connect(func(id: String) -> void: triggers.append(id))
	for e in [1, 0, 1, 1]:
		p.gain_sigil(e)
	p._tick_sigils(0.5)
	var rest := p.sigils().slice(1, 2)
	p.mp = 7
	_check(SigilRelics.draw_count(p, spell) == 3 and not p.try_cast(0) and _colors(p) == [1, 0, 1, 1], "PRISM: failed draw leaves the entire book")
	p.mp = 8
	_check(p.try_cast(0) and p.mp == 0 and p.sigils() == rest and triggers == ["prismink"], "PRISM: pay for original four, preserve the other color and its clock")
	_check(p.attack_def != null and p.attack_def.elements == [AttackDef.Element.ICE] and p.attack_def.damage == 97, "PRISM: two extra ice sigils add 52 percent to Ink Retreat")
	p.reset_practice(p.global_position)
	p.gain_sigil(0)
	p.gain_sigil(1)
	_check(p.try_cast(0) and p.attack_def != null and p.attack_def.damage == 64 and _colors(p) == [1] and triggers == ["prismink"], "PRISM: a single matching sigil grants no extra damage or proc")
	await _drop(main)

func _test_prismink_mirror() -> void:
	var main := await _sigil_trial("prismink", "rune_lance")
	var p := _game(main).player
	_wear(p, "inkwell_focus")
	_wear(p, "inkwell_ring")
	p.stars.light("echo", p.level)
	p.stars.assign("echo", "rune_lance", p.class_id)
	var spell := SkillDB.skill("rune_lance")
	var base := SkillDB.attack(spell, 1, p.skill_damage_scale(spell.id))
	BuildMotion.apply(base, p.arts.variant(spell.id), {})
	StarMotion.apply(base, "echo", p.stars.mods(p.stat_bonuses))
	for e in [0, 2, 1, 2]:
		p.gain_sigil(e)
	_check(SigilRelics.draw_count(p, spell) == 2 and p.try_cast(0) and _colors(p) == [0, 1], "PRISM: Mirror selects newest light instead of oldest fire")
	var damage := roundi(base.damage * 1.34)
	_check(p._segments.size() == 3 and p._segments.all(func(part: AttackDef) -> bool:
		return part.damage == damage and part.elements == [AttackDef.Element.LIGHT] and part.visual.get("tint") == ItemDB.ELEMENT_COLORS[2]), "PRISM: equipment and echoes apply before the 34 percent bonus on each lance")
	p.reset_practice(p.global_position)
	p.stars.jewels.set_stone("pulse", "", p.stars.lit)
	for e in [0, 2, 1, 2]:
		p.gain_sigil(e)
	_check(SigilRelics.draw_count(p, spell) == 1 and p.try_cast(0) and _colors(p) == [0, 2, 1] and p.attack_def != null and p.attack_def.damage == base.damage, "PRISM: removing jewel restores single newest draw and normal echo damage")
	await _drop(main)
