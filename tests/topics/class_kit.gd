extends "res://tests/harness.gd"
## 三个职业用实际快捷栏施放，核对不命中、护盾、跨目标和单枚纹章的顺序。
func _test_class_kit() -> void:
	var old_dev := Game.dev_mode
	Game.dev_mode = false
	var kits := {
		"archer": ["reed_step", "pin_feather", "twin_fang", "hawk_rise", "wind_hunt", "wild_hunt"],
		"steamwright": ["stoke", "bleed_step", "arc_welder", "piston_lift", "flywheel", "emergency_brake"],
		"sorceress": ["rune_lance", "ink_skip", "rimefire", "eclipse_pair", "sigil_burst", "ember_bolt"]
	}
	for job: String in kits:
		Game.new_class = job
		var main := await _spawn_main()
		await _clear_field(main)
		var p := _player(main)
		var battle: BattleSpace = main.get_node("Battle")
		var ui: CanvasLayer = main.get_node("SkillUI")
		var kit: Array = kits[job]
		var start := _at(main, Vector2(480, 444))
		var first := _spawn_monster(main, "slime", Vector2.ZERO)
		var second := _spawn_monster(main, "slime", Vector2.ZERO)
		first.max_hp = 9000
		second.max_hp = 9000
		_check(p.level == 1 and p.skills.learn(kit[0], p.level), "KIT+: a new " + job + " can learn the first technique with starting SP")
		p.level = 6
		p.skills.add_sp(350)
		for slot in SkillBook.SLOT_COUNT:
			p.skills.set_slot(slot, "")
		var icons := {}
		for i in kit.size():
			var id: String = kit[i]
			if not p.skills.is_learned(id):
				p.skills.learn(id, p.level)
			p.skills.set_slot(i, id)
			var icon := RealmArt.skill_icon(id, SkillDB.skill(id).icon)
			if icon != null and p.skills.slot_skill(i) == id:
				icons[icon] = true
		_check(icons.size() == 6, "KIT+: independent icons, slots and ranks for " + job)
		var hits: Array[String] = []
		var payout: Array[String] = []
		var air: Array[bool] = []
		battle.hit_landed.connect(func(a: Entity, foe: Entity, h: Hitbox, _damage: int) -> void:
			if a == p:
				hits.append(h.def.skill)
				if h.finishes.has(foe):
					payout.append(h.def.skill)
				if h.def.skill == "wind_hunt":
					air.append(foe.is_airborne()))
		var stage := func(x := 122, other := 353) -> void:
			p.reset(start)
			p.facing = 1
			p.skills.reset_cooldowns()
			p.accuracy = 100
			p.crit_rate = -100
			p.magic_crit_rate = -100
			first.reset(start + Vector2(x, 0))
			second.reset(start + Vector2(other, 0))
			first.facing = -1
			second.facing = -1
			hits.clear()
			air.clear()
			payout.clear()
		stage.call()
		await _step(3)
		if job == "archer":
			_check(ui.bar_slot(0).resource_hint == "+15" and ui.bar_slot(5).resource_hint == "−60", "KIT+: bar distinguishes first-hit rewards from full Aim cost")
			await _tap("skill_1")
			await _until(func() -> bool: return p.can_link(SkillDB.skill("pin_feather")), 20)
			await _tap("skill_2")
			await _step(68)
			_check(p.global_position.x < start.x - 60 and hits == ["reed_step", "pin_feather", "pin_feather"] and p.special == 25,
				"KIT+: step into piercing shot earns 15 + 10 Aim across two targets " + str([hits, p.special]))
			stage.call(-250, -395)
			await _tap("skill_2")
			await _step(59)
			_check(hits.is_empty() and p.special == 0, "KIT+: shooting into an empty lane does not grant Aim")
			stage.call()
			first.gain_shield(CharacterDB.Shield.PHYSICAL, 4.0, 1.0)
			await _tap("skill_1")
			await _step(41)
			_check(hits.size() == 1 and first.hp < first.max_hp and p.special == 0, "KIT+: no Aim for shield overflow")
			stage.call()
			p.gain_special(10)
			await _tap("skill_4")
			await _until(func() -> bool: return p.can_link(SkillDB.skill("wind_hunt")), 24)
			await _tap("skill_5")
			await _step(48)
			_check(hits.has("wind_hunt") and air.has(true) and p.special == 0,
				"KIT+: launch supplies the missing Aim before an aerial follow-up " + str([hits, air, p.special]))
			stage.call()
			p.skills.learn("whistling_arrow", p.level)
			p.skills.set_slot(0, "whistling_arrow")
			p.gain_special(20)
			await _tap("skill_1")
			await _step(38)
			await _tap("skill_3")
			await _step(43)
			_check(hits.count("twin_fang") == 2 and payout == ["twin_fang"] and p.special == 0 and second.hp == second.max_hp,
				"KIT+: two arrows stop on the marked front foe and spend the mark once")
			stage.call()
			p.gain_special(59)
			var mp := p.mp
			_check(not p.try_cast(5) and p.mp == mp and p.special == 59 and p.skills.cooldown_left("wild_hunt") == 0, "KIT+: the volley needs full Aim and never part-pays")
			p.gain_special(1)
			await _tap("skill_6")
			await _step(90)
			_check(p.special == 0 and hits.count("wild_hunt") == 6, "KIT+: full Aim fires three piercing arrows " + str(hits))
		elif job == "steamwright":
			_check(ui.bar_slot(0).resource_hint == "+40" and ui.bar_slot(1).resource_hint == "−20" and ui.bar_slot(4).resource_hint == "+0"
				and ui._resource_hint(SkillDB.skill("steam_bolt"), 1, AttackDef.Element.NONE) == "+20", "KIT+: bar previews overrides, recoil, steady saw and standard heat")
			var mp := p.mp
			_check(ui.bar_slot(5).dimmed and not p.try_cast(5) and p.mp == mp and p.skills.cooldown_left("emergency_brake") == 0, "KIT+: Emergency Vent is unavailable when cold")
			await _tap("skill_1")
			await _step(44)
			_check(p.special == 40 and hits.count("stoke") == 2, "KIT+: two punches add 40 heat once")
			await _tap("skill_3")
			await _step(34)
			_check(p.special == 50 and first.debuffs.has("Hot Rivet"), "KIT+: welding adds 10 heat and marks the nearest target")
			await _tap("skill_4")
			await _step(54)
			_check(p.special == 20 and payout == ["piston_lift"], "KIT+: lift spends 30 heat and the rivet without cast gain " + str([p.special, payout]))
			stage.call()
			p.gain_special(80)
			await _tap("skill_5")
			await _step(125)
			_check(p.special == 80 and not p.is_overheated() and hits.count("flywheel") == 5, "KIT+: five saw beats stay in the high band " + str([hits, p.special]))
			await _tap("skill_2")
			await _step(43)
			_check(p.special == 60 and p.global_position.x < start.x - 90, "KIT+: recoil keeps 60 heat and opens distance")
			stage.call(120, -110)
			p.gain_special(65)
			await _tap("skill_1")
			await _step(41)
			_check(ui.bar_slot(5).resource_hint == I18n.t("Vent"), "KIT+: the available vent advertises the exit from Overheat")
			_check(p.is_overheated() and ui.bar_slot(1).dimmed and not ui.bar_slot(5).dimmed and not p.try_cast(1) and p.special == 100, "KIT+: the vent alone remains available while overheated")
			p.mp = 0
			_check(not p.try_cast(5) and p.is_overheated() and p.skills.cooldown_left("emergency_brake") == 0, "KIT+: declining an unaffordable vent keeps Overheat")
			p.mp = float(p.max_mp)
			await _tap("skill_6")
			_check(p.has_super_armor() and not p.is_overheated() and p.special == 0 and p.overheat_left() == 0 and p.damage_scale(p.basic_combo[0]) < 1, "KIT+: immediate cooling ends the basic attack bonus")
			await _step(40)
			_check(hits.count("emergency_brake") == 2 and p.try_cast(2), "KIT+: vent repels both sides and unlocks other skills " + str(hits))
		else:
			var cost := p.mp
			_check(ui.bar_slot(0).dimmed and not p.try_cast(0) and p.mp == cost and p.skills.cooldown_left("rune_lance") == 0, "KIT+: empty book cannot fire a lance")
			await _tap("skill_3")
			await _step(52)
			var lance := SkillDB.skill("rune_lance")
			var original := SkillDB.attack(lance, 1)
			var clock := float(p.sigils().back().left) if not p.sigils().is_empty() else 0.0
			_check(p.sigil_mix() == {"fire":1,"ice":1} and p.oldest_sigil() == AttackDef.Element.FIRE and not ui.bar_slot(0).dimmed and ui.bar_slot(0).resource_hint == I18n.t("Fire"), "KIT+: two free slots take fire then ice and preview the first")
			cost = p.mp
			var due := p.mp_cost(lance)
			_check(p.try_cast(0) and p.mp == cost-due and p.sigil_mix() == {"ice":1} and is_equal_approx(p.sigils()[0].left, clock), "KIT+: charge at the original cost, pop only the first sigil, preserve the second clock")
			var spell := p.attack_def
			_check(spell != null and spell.elements == [AttackDef.Element.FIRE] and spell.visual.get("tint") == ItemDB.ELEMENT_COLORS[0]
				and original.elements.is_empty() and SkillDB.attack(lance, 1).visual == original.visual and original.visual.get("tint") == Color.WHITE, "KIT+: lance snapshots fire including its tint without mutating the database")
			await _step(40)
			_check(hits.count("rune_lance") == 2 and p.sigil_mix() == {"ice":1} and ui.bar_slot(1).resource_hint == I18n.t("Ice"), "KIT+: piercing does not create another sigil")
			await _tap("skill_2")
			_check(p.attack_def != null and p.attack_def.fx.get("tint") == ItemDB.ELEMENT_COLORS[1], "KIT+: close shockwave inherits the second element's color")
			_check(p.attack_def != null and p.attack_def.elements == [AttackDef.Element.ICE] and p.sigil_count() == 0, "KIT+: retreat spends the last ice sigil")
			await _step(38)
			_check(p.global_position.x < start.x - 55 and ui.bar_slot(1).dimmed, "KIT+: retreat opens distance and deactivates both single draws")
			stage.call()
			await _tap("skill_3")
			await _until(func() -> bool: return p.can_link(SkillDB.skill("eclipse_pair")), 34)
			await _tap("skill_4")
			await _step(48)
			_check(p.sigil_mix() == {"fire":1,"ice":1,"light":1,"dark":1} and SkillDB.weave_key(p.sigil_mix()) == "all"
				and ui.bar_slot(4).weave_label == I18n.t("Eighth Star"), "KIT+: two pairs prime the four-element burst " + str(p.sigil_mix()))
			p.mp = float(p.max_mp)
			await _tap("skill_5")
			await _step(12)
			_check(p.skills.cooldown_left("sigil_burst") > 0 and p.sigil_count() == 0, "KIT+: the existing burst still spends the entire book " + str([p.state,p.sigil_mix(),p.max_mp]))
			await _step(50)
			stage.call()
			for e in [2,3,3]:
				p.gain_sigil(e)
			_check(p.try_cast(2) and p.sigil_mix() == {"light":1,"dark":2,"fire":1} and p.oldest_sigil() == AttackDef.Element.LIGHT,
				"KIT+: one free slot takes only fire without evicting a prior sigil")
			await _step(51)
			p.mp = 0
			_check(not p.try_cast(1) and p.sigil_count() == 4, "KIT+: failing the MP check cannot remove a sigil")
			p.mp = float(p.max_mp)
			_check(p.try_cast(1) and p.oldest_sigil() == AttackDef.Element.DARK, "KIT+: the next preview advances with the real order")
			await _step(49)
		var locale := I18n.current()
		await _press("toggle_skills")
		for language: String in ["en", "zh_CN"]:
			I18n.set_locale(language)
			var fits := true
			for id: String in kit:
				await _mouse_move(Vector2(1200, 615))
				ui._show_tooltip(ui.tree_slot(id))
				await _step(2)
				var tip: Rect2 = ui._tooltip.get_global_rect()
				fits = fits and ui._tooltip.visible and tip.position.y >= 0 and tip.end.y <= 720 and tip.end.x <= 1280
				if tip.end.y > 720:
					print("overflow ", id, tip)
			_check(fits, "KIT+: class hints fit " + language + " for " + job)
		I18n.set_locale(locale)
		await _drop(main)
	Game.dev_mode = old_dev
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	for row: Dictionary in table.skills:
		match row.id:
			"pin_feather": row.aim_gain = -2
			"wild_hunt": row.aim_gain = 8
			"emergency_brake": row.heat = 20
			"rune_lance": row.element = "dark"
			"stoke": row.heat = 150
			"sunshaft": row.quench = true
	_use_skills(table)
	_check(SkillDB.skill("pin_feather").aim_gain == 0 and SkillDB.skill("wild_hunt").aim_gain == 0 and _reports(SkillDB.errors, ".aim_gain"),
		"KIT+: reject negative or multi-hit Aim rewards")
	_check(not SkillDB.skill("emergency_brake").quench and not SkillDB.skill("sunshaft").quench and SkillDB.skill("stoke").heat == -1 and _reports(SkillDB.errors, ".heat"),
		"KIT+: reject mixed, misplaced or oversized heat rules")
	_check(not SkillDB.skill("rune_lance").spend_sigil and _reports(SkillDB.errors, ".spend_sigil"), "KIT+: no fixed element on a sigil draw")
	SkillDB._reset()
	SkillDB.ensure_loaded()
