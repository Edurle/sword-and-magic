extends "res://tests/harness.gd"
## 在实战快捷栏里对照散件、成套、换装与读档，检查命中而非只核对配置。
func _test_gear_arts() -> void:
	var original := Game.dev_mode
	Game.dev_mode = false
	var roster := {
		"warrioress": ["bell_axe", "fault", "fervor", ["flame_slash", "searing_ground", "axe_wheel", "plant_axe", "moon_hook", "sky_splitter"]],
		"archer": ["grove_bow", "kestrel", "quiver", ["flying_blade", "whistling_arrow", "twin_fang", "hawk_rise", "wind_hunt", "reed_step"]],
		"steamwright": ["brass_gauntlet", "governor", "furnace", ["steam_bolt", "rivet_salvo", "magnet_core", "stoke", "emergency_brake", "arc_welder"]],
		"sorceress": ["moon_staff", "inkwell", "orrery", ["fire_ball", "rune_lance", "ink_skip", "rimefire", "eclipse_pair", "sigil_burst"]]
	}
	var count := 0
	var valid := true
	for id: String in ItemDB.ids():
		var item := ItemDB.item(id)
		if item.attune != "":
			count += 1
			valid = valid and not item.technique.is_empty() and GearArts.accepts(item.technique, item.attune)
	for group in ItemDB.sets():
		if group.id not in ["scout", "dawn", "dusk"]:
			valid = valid and group.items.size() == 2 and not group.technique.is_empty() and GearArts.accepts(group.technique, group.items[0].attune)
	_check(valid and count == 40, "BUILD: 40 compatible techniques and eight complete two-piece sets")
	_check(not GearArts.accepts({"kind":"power","skills":["moon_hook"]}, "archer") and not GearArts.accepts({"kind":"pierce","skills":["moon_hook"]}, "warrioress")
		and not GearArts.accepts({"kind":"mana","skills":["missing"]}, "steamwright"), "BUILD: reject foreign, incompatible and unknown skills")
	for job: String in roster:
		Game.new_class = job
		var main := await _spawn_main()
		await _clear_field(main)
		var p := _player(main)
		var book := p.skills
		var bag := p.inventory
		var ui: CanvasLayer = main.get_node("SkillUI")
		var items: CanvasLayer = main.get_node("ItemUI")
		var battle: BattleSpace = main.get_node("Battle")
		var start := _at(main, Vector2(486, 442))
		var front := _spawn_monster(main, "slime", Vector2.ZERO)
		var back := _spawn_monster(main, "slime", Vector2.ZERO)
		front.max_hp = 12000
		back.max_hp = 12000
		var hits: Array[String] = []
		var finishes: Array[String] = []
		var drive: Array[float] = []
		battle.hit_landed.connect(func(a: Entity, m: Entity, h: Hitbox, _d: int) -> void:
			if a == p:
				hits.append(h.def.skill)
				if h.finishes.has(m):
					finishes.append(h.def.skill))
		p.drive_landed.connect(func(_phase: Player.Phase, amount: float, _reserve: bool) -> void: drive.append(amount))
		var stage := func(a := 126, b := 364) -> void:
			p.reset(start)
			p.facing = 1
			p.accuracy = 100
			p.crit_rate = -100
			p.magic_crit_rate = -100
			book.reset_cooldowns()
			front.reset(start + Vector2(a,0))
			back.reset(start + Vector2(b,-18))
			front.facing = -1
			back.facing = -1
			hits.clear()
			finishes.clear()
			drive.clear()
		var gear: Array = roster[job]
		var kit: Array = gear[3]
		p.level = 6
		book.add_sp(480)
		for i in kit.size():
			if not book.is_learned(kit[i]):
				book.learn(kit[i], p.level)
			book.set_slot(i, kit[i])
		var weapon: String = gear[0]
		var a: String = gear[1]
		var b: String = gear[2]
		_wear(p, weapon)
		var blade: ItemStack = bag.equipped.weapon
		var first: String = kit[0]
		_check(p.arts.linked(first) and ui.bar_slot(0).attuned and ui.tree_slot(first).attuned, "BUILD: starter gets a visible weapon link for " + job)
		blade.durability = 0
		bag.changed.emit()
		_check(not p.arts.linked(first) and not ui.bar_slot(0).attuned, "BUILD: worn out weapon loses its technique for " + job)
		blade.durability = blade.def.durability
		bag.changed.emit()
		_wear(p, a + "_focus")
		var group := ItemDB.item_set(a)
		var effect: Dictionary = group.technique
		var target: String = effect.skills[0]
		_check(p.arts.linked(first) and p.arts.value(target, effect.kind) == 0, "BUILD: repaired weapon works but one piece cannot activate " + a)
		items.show_item_tooltip(group.items[0], "", "", bag.equipped.support)
		_check(items._tt_set.visible and items._tt_set.get_child(-1).text.contains(I18n.t(WorldDB.dungeon("elder_canopy").display_name)), "BUILD: missing ring points to guaranteed dungeon for " + job)
		items.hide_item_tooltip()
		_wear(p, b + "_ring")
		_check(p.arts.value(target, effect.kind) == 0 and p.arts.linked(bag.equipped.ring.def.technique.skills[0]), "BUILD: mixing sets activates only individual perks for " + job)
		var ring := ItemDB.item(a + "_ring")
		items.show_item_tooltip(ring, "", "", ItemStack.new(ring), PackedStringArray(), true)
		var rows: GridContainer = items._compare_rows
		_check(rows.get_child_count() >= 2 and rows.get_child(-2).text == I18n.t("Activates") and rows.get_child(-1).text == I18n.t(group.display_name), "BUILD: preview completing " + a)
		items.hide_item_tooltip()
		_wear(p, a + "_ring")
		var focus := ItemDB.item(b + "_focus")
		items.show_item_tooltip(focus, "", "", ItemStack.new(focus), PackedStringArray(), true)
		_check(rows.get_child_count() >= 2 and rows.get_child(-2).text == I18n.t("Disables") and rows.get_child(-1).text == I18n.t(group.display_name), "BUILD: preview breaking " + a)
		items.hide_item_tooltip()
		_check(p.arts.value(target, effect.kind) == effect.value, "BUILD: pair enables " + a)
		await _check_tooltips(p, ui, kit, a)
		stage.call()
		await _step(3)
		if job == "warrioress":
			ui._show_tooltip(ui.bar_slot(0))
			var values: Array = ui._tt_rows.get_children().map(func(c: Label) -> String: return c.text)
			_check(values.has(I18n.f("Will +%s", ["20"])) and values.has("2"), "BUILD: Axe Butt shows actual Will and poise")
			ui.hide_tooltip()
			await _tap("skill_1")
			_check(p.attack_def != null and p.attack_def.poise == 2, "BUILD: anvil adds one poise on the actual swing")
			await _step(45)
			_check(drive == [20.0] and p.special == 20, "BUILD: bell axe adds Will once on contact " + str(drive))
			stage.call(146, 535)
			await _tap("skill_2")
			_check(p.attack_def != null and p.attack_def.pull == 425 and is_equal_approx(p.skill_damage_scale("searing_ground"), 1.2), "BUILD: ring damage and Faultbreaker suction")
			await _step(18)
			bag.unequip("ring")
			await _step(38)
			_check(front.global_position.x > start.x + 165 and back.global_position.x < start.x + 520 and p.arts.value("searing_ground", "pull") == 0 and p.arts.variant("searing_ground").get("pattern") == "basin", "BUILD: deployed fault keeps pulling from both sides after a swap")
			await _step(160)
		elif job == "archer":
			_check(ui.bar_slot(5).resource_hint == "+20", "BUILD: the bow skill bar includes the first-hit bonus")
			await _tap("skill_1")
			await _step(52)
			_check(p.special == 10 and hits.size() == 2, "BUILD: the longbow pays once for a two-target blade")
			stage.call(240, 485)
			p.gain_special(20)
			await _tap("skill_2")
			await _step(39)
			_check(front.debuffs.has("Whistle Mark") and back.debuffs.has("Whistle Mark"), "BUILD: whistling ring marks the back row")
			await _tap("skill_3")
			await _step(19)
			bag.unequip("support")
			await _step(39)
			_check(hits.count("twin_fang") == 4 and finishes == ["twin_fang", "twin_fang"], "BUILD: both in-flight fangs pass through and cash both marks " + str([hits, finishes]))
			stage.call()
			p.gain_special(20)
			await _tap("skill_3")
			await _step(48)
			_check(hits.count("twin_fang") == 4 and front.hp < front.max_hp and back.hp < back.max_hp and p.arts.value("twin_fang", "pierce") == 0 and p.arts.variant("twin_fang").get("pattern") == "fan", "GEAR: side arrows still cover nearby lanes after losing set pierce")
			bag.unequip("ring")
			stage.call()
			p.gain_special(20)
			await _tap("skill_3")
			await _step(48)
			_check(hits.size() == 2 and back.hp == back.max_hp and not SkillDB.attack(SkillDB.skill("twin_fang"), 1).pierce, "GEAR: removing the ring restores two non-piercing straight shots")
		elif job == "steamwright":
			p.gain_special(70)
			await _tap("skill_1")
			await _step(40)
			_check(p.special == 80 and ui.bar_slot(1).resource_hint == "+0" and is_equal_approx(p.skill_damage_scale("steam_bolt"), 1.15), "BUILD: dial adds only ten and gauntlet boosts power")
			await _tap("skill_2")
			await _step(50)
			_check(p.special == 80 and p.cast_gain(SkillDB.skill("magnet_core")) == 0 and not p.is_overheated(), "BUILD: pressure set holds 80 across a salvo")
		else:
			stage.call(105, 229)
			await _tap("skill_1")
			await _step(70)
			_check(hits.count("fire_ball") == 2, "BUILD: staff lets Fireball hit the second target")
			stage.call()
			await _tap("skill_4")
			await _step(55)
			var lance := SkillDB.skill("rune_lance")
			var ice := I18n.t("Ice")
			_check(p.oldest_sigil() == AttackDef.Element.FIRE and ui.bar_slot(1).resource_hint == ice and ui.bar_slot(2).resource_hint == ice, "BUILD: mirror previews the end of the queue")
			var price := p.sigil_rules().mp_cost(7, 2) - 3
			_check(p.mp_cost(lance) == price and is_equal_approx(p.skill_damage_scale(lance.id), 1.2), "BUILD: ink discount follows the surcharge and lance power applies")
			p.mp = price
			_check(p.try_cast(1) and p.mp == 0 and p.attack_def.elements == [AttackDef.Element.ICE] and p.sigil_mix() == {"fire":1}, "BUILD: exact discounted MP launches ice leaving fire")
			await _step(42)
			p.gain_sigil(3)
			bag.unequip("ring")
			await _step(2)
			_check(ui.bar_slot(1).resource_hint == I18n.t("Fire") and p.mp_cost(lance) == price + 3, "BUILD: removing ring restores FIFO and price")
		_wear(p, b + "_focus")
		_wear(p, b + "_ring")
		stage.call(124, 158)
		var second := ItemDB.item_set(b).technique
		_check(p.arts.value(second.skills[0], second.kind) == second.value and p.arts.value(target, effect.kind) == 0, "BUILD: switching sets leaves only " + b)
		if job == "warrioress":
			await _tap("skill_3")
			_check(not p.has_super_armor(), "BUILD: banner does not grant guard outside Bloodthirst")
			await _step(64)
			stage.call()
			p.gain_special(100)
			p._tick_special(4.0)
			await _tap("skill_3")
			_check(p.has_super_armor(), "BUILD: banner wheel gains guard while raging")
			await _step(50)
			_check(drive == [2.5], "BUILD: wheel extends by an extra second " + str(drive))
			p._tick_special(9.0)
			await _tap("skill_4")
			await _step(39)
			_check(drive.has(3.0), "BUILD: ring cuts weakness by three seconds " + str(drive))
		elif job == "archer":
			await _tap("skill_4")
			await _until(func() -> bool: return p.can_link(SkillDB.skill("wind_hunt")), 30)
			_check(p.special == 20, "BUILD: quiver funds a follow-up from zero")
			await _tap("skill_5")
			await _step(48)
			_check(hits.count("wind_hunt") == 2 and p.special == 20, "BUILD: two airborne targets return one cost " + str([hits,p.special]))
			stage.call()
			p.gain_special(20)
			await _tap("skill_5")
			await _step(45)
			_check(p.special == 0 and hits.has("wind_hunt"), "BUILD: no refund for grounded hits")
		elif job == "steamwright":
			p.gain_special(40)
			await _tap("skill_4")
			await _step(43)
			_check(p.is_overheated(), "BUILD: heart adds sixty to reach Overheat")
			await _tap("skill_5")
			await _step(39)
			_check(not p.is_overheated() and p.special == 40, "BUILD: manual vent restarts at forty")
			p.gain_special(60)
			p._tick_special(6.0)
			_check(p.special == 0, "BUILD: natural cooling gives no restart")
			stage.call()
			await _tap("skill_6")
			await _step(40)
			_check(front.debuffs.has("Hot Rivet") and back.debuffs.has("Hot Rivet"), "BUILD: welding ring places a rivet on each target")
		else:
			_check(p.mp_cost(SkillDB.skill("rimefire")) == 13, "BUILD: orrery discount is real")
			for element in [3,2,0,1]:
				p.gain_sigil(element)
			var bursts: Array[Dictionary] = []
			p.sigils_burst.connect(func(_def: SkillDef, mix: Dictionary) -> void: bursts.append(mix))
			await _tap("skill_6")
			_check(bursts.size() == 1 and bursts[0].size() == 4 and p.sigil_mix() == {"dark":1} and is_equal_approx(p.skill_damage_scale("sigil_burst"), 1.15), "BUILD: four elements fire before the oldest is renewed")
			await _step(66)
			stage.call()
			p.gain_sigil(0)
			p.gain_sigil(1)
			await _tap("skill_6")
			_check(p.sigil_count() == 0, "BUILD: two-element blast leaves no free sigil")
			await _step(60)
		await _check_tooltips(p, ui, kit, b)
		var snapshot := p.to_save()
		bag.unequip("support")
		p.apply_save(snapshot)
		_check(p.arts.value(second.skills[0], second.kind) == second.value, "BUILD: save round trip rebuilds " + b)
		if job == "archer":
			var ok := true
			p.mp = 0
			var speed := p.attack_speed
			for id in ["ironroot", "windfruit", "spark_salt", "moon_dew"]:
				bag.add(ItemDB.item(id), 2)
				var ref := _ref_of(bag, id)
				ok = ok and p.use_consumable(ref) and not p.use_consumable(ref) and bag.count_of(id) == 1 and bag.cooldown_left(id) > 0
			_check(ok and p.has_super_armor() and p.attack_speed > speed and p.stat_bonuses.get("skill") == 6 and p.mp == roundi(p.max_mp * 0.2),
				"BUILD: four supplies apply their own effects and enforce cooldowns")
		var alt := "sorceress" if job != "sorceress" else "archer"
		p.set_base_class(alt)
		_check(not p.arts.linked(first) and not p.arts.linked(second.skills[0]), "BUILD: foreign gear cannot grant techniques after switching from " + job)
		await _drop(main)
	Game.dev_mode = original
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ItemDB.PATH))
	for row: Dictionary in raw.items:
		match row.id:
			"bell_axe": row.technique.value = 0
			"grove_bow": row.technique.skills = ["reed_step", "reed_step"]
			"moon_staff": row.attune = "unknown"
			"brass_gauntlet": row.technique.kind = "oops"
			"kestrel_ring": row.slot = "support"
	ItemDB._reset()
	ItemDB._parse(raw)
	ItemDB._loaded = true
	_check(ItemDB.errors.size() == 5 and ItemDB.item("bell_axe").technique.is_empty() and ItemDB.item("grove_bow").technique.is_empty()
		and ItemDB.item("moon_staff").attune.is_empty() and ItemDB.item("brass_gauntlet").technique.is_empty()
		and ItemDB.item_set("kestrel").technique.is_empty(), "BUILD: invalid values, repeated skills, unknown job, effect and duplicate set slots are rejected " + str(ItemDB.errors))
	ItemDB._reset()
	ItemDB.ensure_loaded()

func _check_tooltips(p: Player, ui: CanvasLayer, kit: Array, group: String) -> void:
	var fits := true
	var lang := I18n.current()
	for language: String in ["zh_CN", "en"]:
		I18n.set_locale(language)
		for id: String in kit:
			if not p.arts.linked(id):
				continue
			ui._show_tooltip(ui.tree_slot(id))
			await _step(2)
			var box: Rect2 = ui._tooltip.get_global_rect()
			fits = fits and ui._tt_arts.visible and not ui._tt_arts.text.is_empty() and box.position.y >= 0 and box.end.y <= 720 and box.end.x <= 1280
			var skill := SkillDB.skill(id)
			var alternative: String = p.arts.variant(id).get("attuned_desc", "")
			if not alternative.is_empty():
				fits = fits and ui._tt_desc.text.contains(I18n.t(alternative))
			elif not skill.attuned_desc.is_empty():
				var modified := p.arts.value(id, "pierce") > 0 or p.arts.value(id, "newest") > 0 or p.arts.value(id, "heat") != 0
				fits = fits and ui._tt_desc.text.contains(I18n.t(skill.attuned_desc if modified else skill.desc))
			if box.end.y > 720:
				print("too tall ", id, box)
	I18n.set_locale(lang)
	ui.hide_tooltip()
	_check(fits, "BUILD: bilingual technique labels fit the viewport for " + group)
