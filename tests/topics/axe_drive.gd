extends "res://tests/harness.gd"
## 真按键、真实房间判定。命中不等于造成伤害，打中多个敌人也只发一次回报。
func _test_axe_drive() -> void:
	var old_dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	var main := await _spawn_main()
	_pacify(main)
	var p := _player(main)
	var ui: CanvasLayer = main.get_node("SkillUI")
	var battle: BattleSpace = main.get_node("Battle")
	var start := _at(main, Vector2(610, 460))
	var first := _spawn_monster(main, "slime", Vector2.ZERO)
	var second := _spawn_monster(main, "slime", Vector2.ZERO)
	first.max_hp = 5000
	second.max_hp = 5000
	var kit := ["shoulder_check", "flame_slash", "axe_wheel", "sky_splitter", "mountain_fall", "plant_axe"]
	var pay: Array[Array] = []
	var hits: Array[String] = []
	var air: Array[bool] = []
	var damage: Array[int] = []
	p.drive_landed.connect(func(phase: Player.Phase, value: float, reserve: bool) -> void:
		pay.append([phase, value, reserve]))
	battle.hit_landed.connect(func(a: Entity, target: Entity, h: Hitbox, loss: int) -> void:
		if a == p and target in [first, second]:
			hits.append(h.def.skill)
			damage.append(loss)
			if h.def.skill == "mountain_fall":
				air.append(target.is_airborne()))
	var ready := p.skills.rank("flame_slash") == 1 and p.skills.learn("shoulder_check", p.level)
	_check(ready and p.skills.sp_left() == 0, "DRIVE: the first 35 SP cover the starting pair")
	p.level = 6
	p.skills.add_sp(300)
	for i in kit.size():
		if not p.skills.is_learned(kit[i]):
			p.skills.learn(kit[i], p.level)
		p.skills.set_slot(i, kit[i])
	var physical := true
	var count := 0
	for def in SkillDB.skills_for("warrioress"):
		if def.owner_class == "warrioress":
			count += 1
			physical = physical and def.elements.is_empty() and not def.magic and def.req_level <= 6
			for hit in def.hits:
				physical = physical and not hit.has("ailment")
	_check(count == 14 and physical, "DRIVE: all fourteen axe moves use physical damage with no innate element or ailments")
	var stage := func(dx := 110, other := 138) -> void:
		p.reset(start)
		p.facing = 1
		p.skills.reset_cooldowns()
		p.accuracy = 100
		p.crit_rate = -100
		first.reset(start + Vector2(dx, 0))
		second.reset(start + Vector2(other, -20))
		first.facing = -1
		second.facing = -1
		pay.clear()
		air.clear()
		damage.clear()
		hits.clear()
	stage.call(215, 246)
	await _tap("skill_1")
	var slash := SkillDB.skill("flame_slash")
	await _until(func() -> bool: return p.can_link(slash), 22)
	await _tap("skill_2")
	await _step(52)
	_check(hits == ["shoulder_check", "shoulder_check", "flame_slash", "flame_slash"] and p.special == 25 and pay.size() == 2,
		"DRIVE: close from outside the starter reach and earn 15 + 10 Will across two enemies, once per move " + str([hits, pay]))
	var remaining := first.hp
	await _step(180)
	_check(remaining == first.hp and not first.has_ailment("burn") and first.poise_lost() == 2,
		"DRIVE: no damage ticks after stepping away and a heavy can still break the target")
	stage.call(46, 390)
	await _tap("skill_1")
	await _step(30)
	_check(hits == ["shoulder_check"] and p.global_position.x < first.global_position.x,
		"DRIVE: at point blank the shoulder stops short of crossing the victim")
	stage.call(105, 380)
	first.gain_shield(CharacterDB.Shield.PHYSICAL, 4.0, 1.0)
	await _tap("skill_2")
	await _step(40)
	_check(first.hp < first.max_hp and pay.is_empty() and p.special == 0, "DRIVE: shield overflow is not a clean hit")
	stage.call(300, 400)
	await _tap("skill_2")
	await _step(44)
	_check(hits.is_empty() and pay.is_empty() and p.special == 0, "DRIVE: no payout from a whiff")
	stage.call()
	p.gain_special(95)
	await _tap("skill_2")
	await _step(36)
	_check(pay == [[Player.Phase.NONE, 5.0, false]] and p.is_bloodthirsty() and damage.size() == 2 and damage[0] == damage[1],
		"DRIVE: all targets take pre-rage damage on the hit that fills the gauge, and only five Will are credited")
	stage.call(-164, 231)
	p.gain_special(100)
	p._tick_special(3.0)
	await _tap("skill_3")
	await _step(12)
	_check(pay.is_empty() and hits == ["axe_wheel"] and ui.bar_slot(2).raging and not ui.bar_slot(5).raging, "DRIVE: rear sweep hits first without extending rage")
	await _step(35)
	_check(pay == [[Player.Phase.BLOODTHIRST, 1.5, false]] and hits.size() == 3 and p.bloodthirst_left() > 5.55
		and second.global_position.x < start.x + 231, "DRIVE: the wide return pulls and extends once " + str([hits, pay, p.bloodthirst_left()]))
	stage.call(-185, 390)
	p.gain_special(100)
	p._tick_special(2.0)
	await _tap("skill_3")
	await _step(13)
	first.global_position.y += 180
	await _step(41)
	_check(hits.size() == 1 and pay.is_empty(), "DRIVE: missing the return gives no extension")
	stage.call()
	p.gain_special(100)
	await _tap("skill_4")
	var drop := SkillDB.skill("mountain_fall")
	await _until(func() -> bool: return p.can_link(drop), 22)
	await _tap("skill_5")
	await _step(68)
	_check(air == [true, true] and damage.size() == 4 and pay == [[Player.Phase.BLOODTHIRST, 2.0, true]],
		"DRIVE: launcher into overhead catches both targets in the air and banks recovery once " + str([hits, air, pay]))
	p._tick_special(9)
	_check(p.is_weakened() and is_equal_approx(p.weakened_left(), 3.0) and p.weakened_total() == 3.0, "DRIVE: banked recovery is deducted before Weakness starts")
	p._tick_special(4)
	p.gain_special(100)
	p._tick_special(9)
	_check(p.weakened_total() == 5.0, "DRIVE: banked recovery expires after one cycle")
	stage.call()
	p.gain_special(100)
	p._tick_special(7.94)
	await _tap("skill_5")
	await _step(34)
	_check(hits.size() == 2 and p.is_weakened() and pay.is_empty(), "DRIVE: an overhead landing after the phase expires cannot bank time")
	stage.call()
	p.gain_special(100)
	await _tap("skill_5")
	await _step(55)
	p.skills.reset_cooldowns()
	await _tap("skill_5")
	await _step(55)
	p._tick_special(10)
	_check(hits.size() == 4 and pay.size() == 1 and p.weakened_total() == 3.0, "DRIVE: cooldown resets cannot stack recovery")
	stage.call()
	p.gain_special(100)
	p._tick_special(7.96)
	await _tap("skill_6")
	await _step(35)
	_check(hits.size() == 2 and p.is_weakened() and p.weakened_left() > 4 and pay.is_empty(),
		"DRIVE: a brace begun before Weakness earns no late recovery even if the hit lands in Weakness")
	stage.call()
	p.gain_special(100)
	await _tap("skill_5")
	await _step(48)
	p.reset(start)
	p.gain_special(100)
	p._tick_special(8.2)
	_check(pay.size() == 1 and p.weakened_total() == 5.0, "DRIVE: respawn discards the previous life’s bank")
	stage.call(108, -108)
	p.gain_special(100)
	p._tick_special(8.1)
	await _step(2)
	_check(ui.bar_slot(5).recovering and not ui.bar_slot(4).recovering and not ui.bar_slot(4).raging, "DRIVE: only recovery skills light up in Weakness")
	await _tap("skill_6")
	_check(p.has_super_armor() and p.attack_def != null and p.attack_def.speed > p.attack_speed * 1.9, "DRIVE: brace keeps armor and skips the Weakness slowdown")
	await _step(38)
	_check(hits.size() == 2 and pay == [[Player.Phase.WEAKENED, 2.0, false]] and p.weakened_left() > 2.1 and p.weakened_left() < 2.5
		and first.global_position.x > start.x + 108 and second.global_position.x < start.x - 108,
		"DRIVE: brace scatters foes on both sides and recovers two seconds once " + str([pay, hits, p.weakened_left(), first.global_position.x, second.global_position.x]))
	p.skills.learn("parting_cut", p.level)
	p.skills.set_slot(5, "parting_cut")
	first.reset(p.global_position + Vector2(99, 0))
	p._tick_special(1.2)
	await _tap("skill_6")
	await _step(39)
	_check(pay.size() == 2 and pay[1][1] > 0.0 and pay[1][1] < 1.5 and not p.is_weakened() and not ui.bar_slot(5).recovering,
		"DRIVE: a retreating hit clears only the remaining time and removes the blue hint")
	stage.call()
	p.gain_special(100)
	await _tap("skill_5")
	p.take_hit(first, Hitbox.new(first, AttackDef.make({"damage": 10, "stun": 0.3})))
	await _step(48)
	p._tick_special(10)
	_check(pay.is_empty() and p.weakened_total() == 5.0, "DRIVE: interrupting the exposed overhead prevents banking")
	var locale := I18n.current()
	await _press("toggle_skills")
	for language: String in ["zh_CN", "en"]:
		I18n.set_locale(language)
		var ok := true
		for id: String in kit + ["parting_cut", "searing_ground"]:
			await _mouse_move(Vector2(1180, 555))
			await _mouse_move(ui.tree_slot(id).get_global_rect().get_center())
			await _step(3)
			var tip: Rect2 = ui._tooltip.get_global_rect()
			var rows := _tooltip_rows(ui)
			var shown: bool = ui._tooltip.visible and tip.position.y >= 0 and tip.end.y <= 720 and tip.position.x >= 0 and tip.end.x <= 1280
			if id == "plant_axe":
				shown = shown and rows.get(I18n.t("Weakened")) == I18n.f("Full speed · hit to recover %s s", ["2"])
			if id == "mountain_fall":
				shown = shown and rows.has(I18n.t("Enraged hit"))
			if not shown:
				print("drive tooltip ", id, " ", tip)
			ok = ok and shown
		_check(ok, "DRIVE: all drive and zone tooltips fit in " + language)
	I18n.set_locale(locale)
	await _drop(main)
	Game.dev_mode = old_dev
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	for row: Dictionary in table.skills:
		match row.id:
			"plant_axe": row.drive.recover = -3
			"mountain_fall": row.drive.extend = 1
			"searing_ground": row.drive = {"will": 10}
			"axe_wheel": row.drive.willl = 1
	_use_skills(table)
	_check(SkillDB.skill("plant_axe").drive.is_empty() and SkillDB.skill("mountain_fall").drive.is_empty()
		and SkillDB.skill("searing_ground").drive.is_empty() and SkillDB.skill("axe_wheel").drive.is_empty() and _reports(SkillDB.errors, ".drive"),
		"DRIVE: reject nonpositive, ambiguous, indirect and unknown payouts without losing skills")
	SkillDB._reset()
	SkillDB.ensure_loaded()
