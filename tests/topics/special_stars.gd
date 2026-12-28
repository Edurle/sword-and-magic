extends "res://tests/harness.gd"
## 五颗特殊星的校验、资源、施放和重置。星蚀与蔓星的战斗测试见 star_impact.gd。

func _trial(job := "sorceress") -> Node2D:
	var old := Game.new_class
	Game.new_class = job
	var main := await _spawn()
	Game.new_class = old
	var g := _game(main)
	g.player.level = 30
	g.enter_training()
	(g.place as TrainingGround).lend_skills()
	await _step(3)
	return main

func _test_special_table() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ConstellationDB.FILE))
	var b := StarBook.new()
	var valid := 0
	for entry: Dictionary in data.special:
		if b.cost(b.path(entry.id)) == 4 and b.light(entry.id,1) and b.left(1) == 0 and b.rule(entry.id) == entry.rule:
			valid += 1
		b.reset()
	_check(valid == 5 and b.rule("ward").is_empty() and b.rule("missing").is_empty(),"SPECIAL: five reachable keystones at four points each")
	var rejected := 0
	for i in 11:
		var copy := data.duplicate(true)
		var s: Array = copy.special
		match i:
			0: s[0].id = "pulse"
			1: s[2].sector = s[1].sector
			2: s[0].rule.percent = 0
			3: s[1].rule.cap = 51
			4: s[2].rule.seconds = 0.5
			5: s[3].rule.skills = ["thunder_strike"]
			6: s[3].rule.skills = ["thunder_orbit"]
			7: s[3].rule.skills.append("magnet_core")
			8: s[4].rule.targets = 7
			9: s[0].rule.ignore = true
			10: s.pop_back()
		if ConstellationDB._validate(copy) != "":
			rejected += 1
	_check(rejected == 11,"SPECIAL: reject unknown or duplicate keys, overlapping positions, out of range rules and invalid fields")
	b.light("blood",1)
	_check(b.path("echo") == ["echo"] and b.light("echo",5) and b.assign("echo","thunder_strike","sorceress"),"SPECIAL: share a path with a skill form")
	var errors := PackedStringArray()
	var safe := StarBook.sanitize(b.to_save(),5,"sorceress",errors)
	_check(errors.is_empty() and safe == b.to_save() and safe.lit.has("blood"),"SPECIAL: existing save schema carries the new nodes")
	_check(b.refund("blood") and b.form_for("thunder_strike") == "echo" and b.rule("blood").is_empty(),"SPECIAL: refund preserves connected form")
	b.light("blood",5)
	_check(b.refund("pulse") and b.lit.is_empty() and b.bindings.is_empty(),"SPECIAL: source removal reclaims special and form together")

func _test_special_blood() -> void:
	var main := await _trial()
	var p := _game(main).player
	var spell := SkillDB.skill("thunder_strike")
	var other := SkillDB.skill("spark_bolt")
	p.skills.set_slot(0,spell.id)
	p.stars.light("blood",p.level)
	_check(p.mp_cost(spell) == 20 and p.hp_cost(spell) == 0,"SPECIAL: unbound skills still consume mana")
	p.stars.light("echo",p.level)
	p.stars.assign("echo",spell.id,p.class_id)
	_check(p.mp_cost(spell) == 0 and p.hp_cost(spell) == 10 and p.mp_cost(other) > 0 and p.hp_cost(other) == 0,"SPECIAL: only the bound spell trades MP for HP")
	p.mp = 0.0
	p.hp = 10
	_check(not p._is_ready(spell) and not p.try_cast(0) and p.hp == 10 and p.skills.cooldown_left(spell.id) == 0 and p.sigil_count() == 0,"SPECIAL: never spend the last HP or start an invalid cooldown")
	p.hp = 11
	var paid := []
	p.star_paid.connect(func(value: int) -> void: paid.append(value))
	_check(p._is_ready(spell) and p._cast_skill(spell,false,true) and p.hp == 1 and p.mp == 0 and paid == [10],"SPECIAL: zero mana command casts once without MP refund")
	_check(p._segments.size() == 3 and p.sigil_count() == 1 and p.skills.cooldown_left(spell.id) > 0 and p.hp_cost(spell) == ceili(p.mana_price(spell)*0.5),"SPECIAL: keep original resources and per-cast pricing across echoes")
	_check(not p.try_cast(0) and paid == [10],"SPECIAL: no payment for failed repeats")
	p.stars.refund("blood")
	_check(p.mp_cost(spell) == p.mana_price(spell) and p.hp_cost(spell) == 0 and p.stars.form_for(spell.id) == "echo","SPECIAL: refund returns the skill to ordinary payment")
	await _drop(main)

func _test_special_resource() -> void:
	var main := await _trial("archer")
	var p := _game(main).player
	var skill := SkillDB.skill("sunshaft")
	p.stars.light("blood",p.level)
	p.stars.light("focus",p.level)
	p.stars.assign("focus",skill.id,p.class_id)
	p.skills.set_slot(0,skill.id)
	p.special = 39
	p.mp = 0.0
	var before := p.hp
	var cost := p.hp_cost(skill)
	_check(cost > 0 and not p.try_cast(0) and p.hp == before and p.special == 39,"SPECIAL: pact does not bypass aim or charge HP on failure")
	p.special = 40
	_check(p.try_cast(0) and p.special == 0 and p.hp == before-cost and p.mp == 0,"SPECIAL: pay class resource and health exactly once")
	await _drop(main)

func _test_special_ward() -> void:
	var main := await _trial()
	var p := _game(main).player
	var physical := CharacterDB.Shield.PHYSICAL
	p.shields.clear()
	p.hp = p.max_hp
	_check(p.recover(200).is_empty() and p.shields.is_empty(),"SPECIAL: no free protection without ward")
	p.stars.light("ward",p.level)
	p.hp = p.max_hp-15
	_check(p.recover(5) == {"hp":5} and p.shields.is_empty(),"SPECIAL: missing health first")
	var result := p.recover(50)
	_check(result == {"hp":10,"ward":24} and p.hp == p.max_hp and p.shields.get(physical,{}).get("amount") == 24,"SPECIAL: only the excess converts at sixty percent")
	p._tick_shields(1.0)
	_check(p.recover(10).get("ward") == 6 and p.shields.get(physical,{}).get("amount") == 30 and p.shields[physical].left == 5.0,"SPECIAL: new excess adds to the remaining ward and refreshes duration")
	var cap := floori(p.max_hp*0.12)
	_check(p.recover(99999).get("ward") == cap-30 and p.shields.get(physical,{}).get("amount") == cap,"SPECIAL: hard cap follows max health")
	p._tick_shields(2.0)
	_check(p.recover(50).is_empty() and p.shields.get(physical,{}).get("left") == 3.0,"SPECIAL: cannot refresh a full ward with wasted healing")
	p._tick_shields(3.1)
	_check(p.shields.is_empty(),"SPECIAL: timed ward expires normally")
	p.recover(100)
	p.stars.refund("ward")
	_check(p.shields.is_empty(),"SPECIAL: no residual shield after respec")
	await _drop(main)

func _test_special_items() -> void:
	var main := await _trial("warrioress")
	var p := _game(main).player
	var inv := p.inventory
	var id := "potion_hp_small"
	var physical := CharacterDB.Shield.PHYSICAL
	p.stars.light("ward",p.level)
	p.hp = p.max_hp
	p.shields.clear()
	inv.add(ItemDB.item(id),2)
	var count := inv.count_of(id)
	_check(p.use_consumable(_ref_of(inv,id)) and inv.count_of(id) == count-1 and p.shields.get(physical,{}).get("overflow",false),"SPECIAL: full HP potion is consumed only when ward actually grows")
	inv._cooldowns.clear()
	_check(not p.use_consumable(_ref_of(inv,id)) and inv.count_of(id) == count-1 and inv.cooldown_left(id) == 0,"SPECIAL: no potion loss or cooldown at full shield")
	p.gain_shield(physical,2.0,-1,2)
	var kept := p.shields.duplicate(true)
	_check(not kept[physical].has("overflow") and kept[physical].hits == 2 and kept[physical].left == 2.0,"SPECIAL: ordinary shield replaces temporary ward cleanly")
	_check(p.recover(500).is_empty() and kept == p.shields,"SPECIAL: ward never overwrites or refills another shield")
	p.shields.clear()
	p.gain_special(100)
	p._check_bloodthirst()
	p._drink(500)
	_check(p.is_bloodthirsty() and p.shields.get(physical,{}).get("overflow",false),"SPECIAL: bloodthirst life steal works at full health")
	p.stars.reset()
	_check(not p.has_shield(physical),"SPECIAL: resetting clears only the temporary shield")
	await _drop(main)

func _test_special_drift() -> void:
	var b := StarBook.new()
	b.light("drift",1)
	var rule := b.rule("drift")
	var count := 0
	for id: String in ["void_rift","astral_seed","magnet_core","canopy_rain","wind_snare","searing_ground"]:
		var def := SkillDB.skill(id)
		var changed := SkillDB.attack(def,1)
		StarMotion.drift(changed,rule)
		var normal := SkillDB.attack(def,1)
		if changed.follow and changed.reach == 0.0 and changed.damage == maxi(1,roundi(normal.damage*0.8)) and not normal.follow and normal.reach > 0.0:
			count += 1
		_check(changed.radius == normal.radius and changed.interval == normal.interval and changed.field_time == normal.field_time and changed.pull == normal.pull,"SPECIAL: preserve radius, cadence, timing and attraction on "+id)
	_check(count == 6,"SPECIAL: six fixed fields turn mobile, each with a power trade")
	var rift := SkillDB.attack(SkillDB.skill("void_rift"),1)
	StarMotion.drift(rift,rule)
	StarMotion.drift(rift,rule)
	_check(rift.damage == 36 and rift.follow and rift.reach == 0,"SPECIAL: no duplicate power penalty")
	var quick := SkillDB.attack(SkillDB.skill("falling_sun"),1)
	var orbit := SkillDB.attack(SkillDB.skill("thunder_orbit"),1)
	var untouched := [quick.damage,quick.reach,orbit.damage]
	for move: AttackDef in [quick,orbit]:
		StarMotion.drift(move,rule)
	_check([quick.damage,quick.reach,orbit.damage] == untouched and orbit.follow and not quick.follow,"SPECIAL: no change to single impacts or existing mobile attacks")
	var field := SkillDB.attack(SkillDB.skill("void_rift"),1)
	field.field_time = field.interval
	StarMotion.drift(field,rule)
	_check(not field.follow,"SPECIAL: a single tick is never converted")

func _test_special_live() -> void:
	var main := await _trial()
	var g := _game(main)
	var p := g.player
	var hall := g.place as TrainingGround
	p.stars.light("drift",p.level)
	p.skills.set_slot(0,"void_rift")
	p.accuracy = 500
	var m := hall.room.monsters[0]
	m.global_position = p.global_position+Vector2(395,0)
	_check(p.try_cast(0),"SPECIAL: cast a real moving field")
	await _step(22)
	var field: Field
	for h in p.battle.hazards:
		if h is Field and h.caster == p:
			field = h
	_check(is_instance_valid(field) and field.global_position == p.global_position and field.shows_visual() and hall.report.hits == 0,"SPECIAL: art and damage start under the caster")
	p.global_position += Vector2(220,34)
	p.facing = -1
	await _step(29)
	_check(is_instance_valid(field) and field.global_position == p.global_position and field._visual.global_position == p.global_position and hall.report.hits > 0,"SPECIAL: moving both axes carries the next damaging tick")
	hall.restart()
	await _step(3)
	_check(not is_instance_valid(field) and p.battle.hazards.is_empty() and hall.report.hits == 0,"SPECIAL: restart during an active field removes visuals and hits")
	p.stars.refund("drift")
	p.skills.set_slot(0,"void_rift")
	_check(p.try_cast(0) and not p._segments[0].follow and p._segments[0].reach == 384.0,"SPECIAL: the next cast returns to stationary placement")
	await _drop(main)

func _test_special_sandbox() -> void:
	var old := Game.new_class
	Game.new_class = "sorceress"
	var main := await _spawn()
	Game.new_class = old
	var g := _game(main)
	var p := g.player
	p.stars.light("ward",1)
	p.hp = p.max_hp
	p.shields.clear()
	p.recover(50)
	var before := p.stars.to_save()
	var amount: int = p.shields.get(CharacterDB.Shield.PHYSICAL,{}).get("amount",0)
	_check(amount > 0 and g.save_game() and SaveDB.read().player.get("stars",{}) == before,"SPECIAL: permanent ward node saved without a temporary shield")
	g.enter_training()
	p.stars.reset()
	for id: String in ["blood","echo","wound","drift"]:
		p.stars.light(id,p.level)
	p.stars.assign("echo","thunder_strike",p.class_id)
	_check(p.stars.left(1) == 3 and g.progress().player.get("stars",{}) == before,"SPECIAL: trial keeps its bonus points out of the slot")
	g.enter_town()
	await _step(3)
	_check(p.stars.to_save() == before and p.shields.get(CharacterDB.Shield.PHYSICAL,{}).get("amount") == amount,"SPECIAL: trial exit restores original node and shield")
	await _drop(main)
	main = await _spawn_saved()
	p = _game(main).player
	_check(p.stars.to_save() == before and not p.has_shield(CharacterDB.Shield.PHYSICAL) and SaveDB.errors.is_empty(),"SPECIAL: actual reload does not grant free ward")
	await _drop(main)

func _click_seal(button: Button) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(3)

func _test_special_panel() -> void:
	var dev := Game.dev_mode
	var lang := I18n.current()
	Game.dev_mode = false
	I18n.set_locale("zh_CN")
	var main := await _trial()
	var p := _game(main).player
	var ui: CanvasLayer = main.get_node("SkillUI")
	var panel: ConstellationUI = ui._atlas
	await _press("toggle_skills")
	await _step(5)
	await _click_seal(ui._sky)
	await _click_seal(panel._special)
	_check(panel.visible and panel._seals.size() == 5 and panel.selected == "blood" and panel._preview.contains("10 HP"),"SPECIAL: discover the special tab and show the current cost")
	await _click_seal(panel._action)
	_check(p.stars.left(1) == 13 and panel._special.text.ends_with("1 / 5") and panel._tiles.all(func(btn: Button) -> bool: return not btn.visible),"SPECIAL: light a special without a binding")
	await _click_seal(panel._seals[3])
	_check(panel.selected == "drift" and panel._preview.contains(I18n.t(SkillDB.skill("void_rift").display_name)) and not panel._preview.contains(I18n.t(SkillDB.skill("magnet_core").display_name)),"SPECIAL: field preview names only the current class")
	await _press("switch_language")
	_check(panel._sample == "Fields for this class" and panel._preview.contains("Void Rift"),"SPECIAL: language switches in place")
	await _mouse_click(panel.chart.global_position+panel.chart.point("wound"))
	_check(panel.selected == "wound" and panel._preview.contains("160"),"SPECIAL: select a diamond directly")
	await _click_seal(panel._seals[0])
	await _click_seal(panel._action)
	_check(p.stars.rule("blood").is_empty() and p.stars.left(1) == 15,"SPECIAL: refund the special alone, retain the route")
	await _click_seal(panel._close)
	await _drop(main)
	I18n.set_locale(lang)
	Game.dev_mode = dev
