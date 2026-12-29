extends "res://tests/harness.gd"
## 对比整套装备与真实的换装、技能预览和靶子受击结果。投影中的临时状态不借用实战角色。

func _insight_hero(job: String) -> Player:
	var p := Player.new()
	p.class_id = job
	p.level = 30
	p.inventory = Inventory.new()
	p.inventory.level = p.level
	p.skills = SkillBook.new()
	p.skills.class_id = job
	p.traits = TraitBook.new()
	p.traits.class_id = job
	p.stars = StarBook.new()
	p.stars.set_class(job)
	p.skills.stars = p.stars
	p._sync_gauge()
	return p

func _insight_gear(id: String) -> ItemStack:
	return ItemStack.new(ItemDB.item(id))

func _insight_equip(p: Player, piece: ItemStack) -> void:
	p.inventory.equipped[piece.def.slot] = piece
	p._refresh_stats()

func _test_insight_panel() -> void:
	var main := await _spawn()
	var p := _player(main)
	var candidate := _insight_gear("knight_blade")
	candidate.quality = 110
	candidate.plus = 3
	candidate.amplify = "str"
	var invalid := GearInsight.compare(p, _insight_gear("slime_jelly"))
	_check(invalid.is_empty() and GearInsight.compare(p, null).is_empty() and GearInsight.compare(null, candidate).is_empty(),
		"INSIGHT: only a real player and an equipment instance can produce a projection")
	var d := GearInsight.compare(p, candidate)
	_check(not d.eligible and not d.notes.is_empty() and d.before.atk == p.attack_power and d.before.matk == p.magic_power
		and d.before.hp == p.max_hp and d.before.mp == p.max_mp and d.before.def == p.defense and d.before.mdef == p.magic_defense,
		"INSIGHT: a level-gated item is previewed against the actual permanent stats with an explicit warning")
	p.level = 15
	d = GearInsight.compare(p, candidate)
	_insight_equip(p, candidate)
	_check(d.eligible and d.after.atk == p.attack_power and d.after.hp == p.max_hp and d.after.atk > d.before.atk
		and d.after.basic > d.before.basic and d.after.matk == p.magic_power,
		"INSIGHT: quality, reinforcement, amplification and level scaling match actual equipment and the opening basic hit")
	var same := GearInsight.compare(p, candidate)
	_check(same.before == same.after and same.skills.is_empty() and same.gains.is_empty() and same.losses.is_empty(),
		"INSIGHT: comparing the currently equipped instance against itself shows no changes")
	_insight_equip(p, _insight_gear("dusk_mantle"))
	d = GearInsight.compare(p, _insight_gear("dusk_boots"))
	_check(d.before.reduction == 0.0 and d.after.reduction == 7.0 and d.after.physical_ehp == roundi(d.after.hp * (200.0 + d.after.def) / 186.0)
		and d.after.magic_ehp == roundi(d.after.hp * (200.0 + d.after.mdef) / 186.0) and not d.gains.is_empty(),
		"INSIGHT: the second set piece grants seven percent reduction in both effective health calculations")
	_insight_equip(p, _insight_gear("dusk_boots"))
	var broken := _insight_gear("dusk_boots")
	broken.durability = 0.0
	var gone := GearInsight.compare(p, broken)
	_check(not gone.notes.is_empty() and gone.after.reduction == 0.0 and gone.after.def < gone.before.def and gone.losses == d.gains,
		"INSIGHT: a broken replacement removes its stats and the same set threshold it previously activated")
	_insight_equip(p, _insight_gear("dawn_mantle"))
	_insight_equip(p, _insight_gear("dawn_boots"))
	var cuff := _insight_gear("dawn_cuff")
	d = GearInsight.compare(p, cuff)
	_check(d.after.crit - d.before.crit == 7.0 and d.after.mcrit - d.before.mcrit == 7.0,
		"INSIGHT: the third set piece changes both crit rates in percentage points")
	_insight_equip(p, cuff)
	var steady := candidate.split(1)
	steady.affixes.append({"id":"pact_steady", "value":20, "locked":false})
	d = GearInsight.compare(p, steady)
	_check(d.before.crit > 0.0 and d.after.crit == 0.0 and d.after.mcrit == 0.0 and d.after.basic > d.before.basic
		and d.gains.has(PactText.line("pact_steady", "20")), "INSIGHT: a direct-damage pact disables crits and explicitly states its trade-off")
	await _drop(main)

func _test_insight_skills() -> void:
	for job: String in ["warrioress", "archer", "steamwright", "sorceress"]:
		var p := _insight_hero(job)
		var skill := ArtAffixes.target("art_edge", job)
		p.skills.ranks[skill] = 2
		var ring := _insight_gear("falcon_ring")
		ring.affixes = [{"id":"art_edge", "value":2, "locked":true}]
		_insight_equip(p, ring)
		var weapon := _insight_gear("wolf_fang_dagger")
		weapon.affixes = [{"id":"art_edge", "value":2, "locked":false}]
		var d := GearInsight.compare(p, weapon)
		_check(d.skills.size() == 1 and d.skills[0].id == skill and d.skills[0].rank_before == 4 and d.skills[0].rank_after == 5
			and d.skills[0].after > d.skills[0].before and p.skills.rank(skill) == 2,
			"INSIGHT: real class mapping and the outfit-wide rank cap apply to " + job)
		p.free()
	var caster := _insight_hero("sorceress")
	var thunder := SkillDB.skill("thunder_strike")
	caster.skills.ranks[thunder.id] = 3
	caster.skills.runes[thunder.id] = "haste"
	caster.skills.ranks["moon_hook"] = 1
	caster.stars.loan = true
	caster.stars.light("echo", caster.level)
	caster.stars.assign("echo", thunder.id, caster.class_id)
	caster._refresh_stats()
	var power := _insight_gear("knight_blade")
	power.affixes = [{"id":"art_edge", "value":1, "locked":false}, {"id":"pact_slow", "value":20, "locked":false}]
	var result := GearInsight.compare(caster, power)
	_insight_equip(caster, power)
	var motion: AttackDef = StarText.project(caster, thunder, "echo", caster.stars.mods(caster.stat_bonuses)).motion
	var target := Entity.new()
	target.facing = -1
	var direct := target.damage_taken(Hitbox.new(caster, motion))
	_check(result.skills.size() == 1 and result.skills[0].id == thunder.id and result.skills[0].hits_before == 3 and result.skills[0].hits_after == 3
		and result.skills[0].after == direct and direct > 0, "INSIGHT: Echo compares a real first hit without tripling it or exposing a foreign skill")
	_check(not result.skills.is_empty() and result.skills[0].cd_after > result.skills[0].cd_before
		and is_equal_approx(result.skills[0].cd_after, caster.skills.cooldown_time(thunder)) and result.skills[0].cd_before < thunder.cooldown,
		"INSIGHT: a cooldown trade-off uses the skill book calculation after equipping the item")
	target.free()
	caster.free()

func _test_insight_rules() -> void:
	var p := _insight_hero("warrioress")
	p.skills.ranks["moon_hook"] = 1
	_insight_equip(p, _insight_gear("trophy_forest_trail"))
	var boots := _insight_gear("launch_boots")
	var joined := GearInsight.compare(p, boots)
	_check(joined.gains.has(GearAilmentDB.boost("bleed")) and joined.gains.has(ItemDB.stat_name("rush_lift") + " +665")
		and " ".join(joined.gains).contains(GearLinkDB.title("rise")),
		"INSIGHT: a boss opener and an ordinary launcher form a real link")
	_insight_equip(p, boots)
	var donor := _insight_gear("trophy_ashen_plain")
	var broken := GearInsight.compare(p, donor)
	_check(" ".join(broken.losses).contains(GearLinkDB.title("rise")), "INSIGHT: a same-slot replacement removes that link")
	p.inventory.imprints["trophy_forest_trail"] = true
	donor.imprint_effect = "trophy_forest_trail"
	var imprint := GearInsight.compare(p, donor)
	_check(" ".join(imprint.gains).contains(GearLinkDB.title("rise")), "INSIGHT: an unlocked imprint restores the link on its new host")
	var focus := _insight_gear("fault_focus")
	var art := GearInsight.compare(p, focus)
	_check(art.notes.is_empty() and " ".join(art.gains).contains(I18n.t(focus.def.desc)) and art.gains.size() >= 2,
		"INSIGHT: a matching class shows both skill modifications and the item technique")
	var archer := _insight_hero("archer")
	var other := GearInsight.compare(archer, focus)
	_check(other.eligible and not other.notes.is_empty() and not " ".join(other.gains).contains(I18n.t(focus.def.desc))
		and other.after.atk > other.before.atk, "INSIGHT: a foreign class retains base attributes without claiming the technique")
	var white := _insight_gear("training_sword")
	white.sockets.assign(RuneWords.order("cleave"))
	var word := GearInsight.compare(p, white)
	_check(word.gains.has(I18n.f("Rune word · %s", [RuneWords.title("cleave")]) + " · " + RuneWords.description("cleave"))
		and " ".join(word.gains).contains(BaseTraits.describe(white)), "INSIGHT: an active word and its base bonus are separate mechanical gains")
	archer.free()
	p.free()

func _test_insight_safety() -> void:
	var main := await _spawn()
	var p := _player(main)
	var piece := _insight_gear("knight_blade")
	piece.ensure_uid()
	piece.favorite = true
	piece.affixes = [{"id":"art_edge","value":1,"locked":true}]
	p.inventory.add_stack(piece)
	p.skills.ranks["wave_slash"] = 1
	p.skills.set_cooldown("wave_slash", 9.0, 4.0)
	var before := p.inventory.to_save()
	var revision := p.inventory.revision
	var skills := p.skills.to_save()
	var cd := p.skills._cooldowns.duplicate(true)
	var stars := p.stars.to_save()
	var hp := p.hp
	var power := p.attack_power
	var logbook := p.quests.to_save()
	var signal_log := []
	var watch := func() -> void: signal_log.append(true)
	p.inventory.changed.connect(watch)
	seed(101)
	var next := randi()
	seed(101)
	var first := GearInsight.compare(p, piece)
	var again := GearInsight.compare(p, piece)
	var got := randi()
	p._buffs["trial_buff"] = {"stats":{"atk":500, "hp":100, "crit":40}}
	p._refresh_stats()
	_check(p.attack_power > first.before.atk and GearInsight.compare(p, piece) == first,
		"INSIGHT: a temporary attack and health buff never enters the permanent comparison")
	p._buffs.erase("trial_buff")
	p._refresh_stats()
	p.inventory.changed.disconnect(watch)
	_check(first == again and next == got and signal_log.is_empty() and p.inventory.revision == revision,
		"INSIGHT: hovering twice leaves the combat random sequence and inventory revision unchanged")
	_check(p.inventory.to_save() == before and p.inventory.stack_at(_ref_of(p.inventory, piece.def.id)) == piece and p.hp == hp
		and p.attack_power == power and p.skills.to_save() == skills and p.skills._cooldowns == cd and p.stars.to_save() == stars and p.quests.to_save() == logbook,
		"INSIGHT: a comparison cannot equip, spend, heal, roll, change locks, edit cooldowns or alter progression")
	await _drop(main)
