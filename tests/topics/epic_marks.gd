extends "res://tests/harness.gd"
## 独有印记按物品身份解析。打击走真实碰撞、施加异常、训练日志与属性重算；逐件验证触发条件。

func _test_epic_marks_catalog() -> void:
	EpicMarks.ensure_loaded()
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EpicMarks.PATH))
	_check(EpicMarks.errors.is_empty() and EpicMarks._rules.size() == 62, "MARK: all 62 signatures load without errors")
	var names := {}
	var pairs := {}
	var valid := true
	var localized := true
	var locale := I18n.current()
	TranslationServer.set_locale("zh_CN")
	for id: String in ItemDB.ids():
		var def := ItemDB.item(id)
		var span := EpicMarks.bounds(def)
		var piece := ItemStack.new(def)
		if def.type != ItemDef.Type.EQUIPMENT or def.rarity != "epic" or def.set_id != "":
			piece.epic_roll = 20
			valid = valid and span == Vector2i.ZERO and EpicMarks.stats(piece).is_empty() and EpicMarks.title(def) == ""
			continue
		if not EpicMarks._rules.has(id):
			valid = false
			continue
		var r: Dictionary = EpicMarks._rules[id]
		names[EpicMarks.title(def)] = true
		pairs[r.when + "/" + r.effect] = true
		valid = valid and span.x > 0 and span.y > span.x and EpicMarks.stats(piece).is_empty()
		piece.epic_roll = span.y + 1
		valid = valid and EpicMarks.stats(piece) == {"epic/"+id:span.y}
		localized = localized and EpicMarks.title(def) != r.name and not EpicMarks.title(def).is_empty()
		var low := EpicMarks.describe(def,span.x)
		var high := EpicMarks.describe(def,span.y)
		localized = localized and low != high and high.contains("冷却3秒") and not high.contains("%s")
	_check(valid and names.size() == 62 and pairs.size() == 62, "MARK: one distinct condition and reward per epic, no marks on ordinary gear or empty rolls")
	_check(localized, "MARK: every name is localized and every variable affects its text")
	_check(EpicMarks.range_text(ItemDB.item("flame_stone")) == "3–6%" and EpicMarks.range_text(ItemDB.item("sun_disk")) == "1.9–3.0 秒", "MARK: ranges distinguish percent from tenths of a second")
	TranslationServer.set_locale(locale)
	var invalid := true
	for key: String in ["item","name","when","effect","min","max"]:
		var bad := raw.duplicate(true)
		bad.marks[0][key] = {"item":"iron_sword","name":"","when":"x","effect":"x","min":1.5,"max":0}[key]
		EpicMarks._parse(bad)
		invalid = invalid and not EpicMarks.errors.is_empty() and not EpicMarks._rules.has("drop_art_blade")
	_check(invalid,"MARK: malformed and ineligible signatures are discarded")
	for variant: String in ["item","name","pair"]:
		var bad := raw.duplicate(true)
		for field: String in (["when","effect"] if variant == "pair" else [variant]):
			bad.marks[1][field] = bad.marks[0][field]
		EpicMarks._parse(bad)
		_check(not EpicMarks.errors.is_empty() and not EpicMarks._rules.has("flame_stone"),"MARK: duplicate "+variant+" rejected")
	EpicMarks._parse(raw)

func _scene() -> Node2D:
	var previous := Game.new_class
	Game.new_class = "archer"
	var main := await _spawn_main()
	Game.new_class = previous
	await _clear_field(main)
	var p := _player(main)
	p.reset(_at(main,Vector2(360,461)))
	p.facing = 1
	p.inventory.equipped.clear()
	p.inventory.changed.emit()
	return main

func _foe(main: Node2D, x := 520) -> Monster:
	var m := _spawn_monster(main,"slime",Vector2(x,461))
	m.arena = _room(main).arena
	m.max_hp = 90000
	m.hp = m.max_hp
	m.facing = -1
	m.hurt_radius = 10
	m.defense = 0
	m.magic_defense = 0
	m.ailment_resist = 0
	return m

func _equip_mark(p: Player, id: String) -> ItemStack:
	var piece := ItemStack.new(ItemDB.item(id))
	piece.epic_roll = EpicMarks.bounds(piece.def).y
	p.inventory.equipped[piece.def.slot] = piece
	p.inventory.changed.emit()
	return piece

func _hit(p: Player) -> Hitbox:
	return Hitbox.new(p,AttackDef.make({"damage":80,"knockback":0,"stun":0,"hitstop":0,
		"box":Rect2(0,0,260,250),"area":HitArea.rect(0,-40,260,80)}))

func _swing(p: Player) -> void:
	p.accuracy = 500
	p.crit_rate = -500
	var boxes: Array[Hitbox] = [_hit(p)]
	p.battle._resolve(boxes,p.arena,false)

func _test_epic_marks_hits() -> void:
	var main := await _scene()
	var p := _player(main)
	var m := _foe(main)
	var journal := TrainingJournal.new()
	p.arts.triggered.connect(func(key: String, info: Dictionary) -> void:
		if key == "epic":
			journal.proc(p,key,info))
	var vine := _equip_mark(p,"trophy_forest_trail")
	_equip_mark(p,"trophy_bloomway")
	p.hp = 10
	m.gain_shield(CharacterDB.Shield.PHYSICAL,2,1)
	_swing(p)
	_check(m.hp < m.max_hp and journal.gear_count == 0 and not m.has_ailment("poison"),"MARK: shield overflow damage cannot proc signatures")
	for key: String in ["branch","returned","pulse_only","affix_hit"]:
		var box := _hit(p)
		box.def.set(key,true)
		_check(p.epic_marks.before_hit(p,m,box,false,false,false).is_empty(),"MARK: no proc on "+key)
	_swing(p)
	_check(m.has_ailment("poison") and journal.gear_count == 1 and p.hp == 10,"MARK: a basic hit inflicts poison but the same hit cannot spend its own poison")
	var report := TrainingJournal._gear(journal.gear[0].info) if not journal.gear.is_empty() else []
	_check(report == [I18n.t(vine.def.display_name),EpicMarks.describe(vine.def,24)],"MARK: training records the actual source and roll")
	_swing(p)
	_check(p.hp == 10 + ceili(p.max_hp*4/100.0) and journal.gear_count == 2,"MARK: a second epic heals against a previously poisoned target")
	m.cure_ailments()
	var ready := int(p.epic_marks._ready.get(vine.def.id,0))
	p.inventory.equipped.erase(vine.def.slot)
	p.inventory.changed.emit()
	_check(not p.epic_marks._worn.has(vine.def.id),"MARK: removal immediately disables the equipped mark")
	_equip_mark(p,vine.def.id)
	_swing(p)
	_check(ready == Engine.get_physics_frames() + 3 * Engine.physics_ticks_per_second and not m.has_ailment("poison"),"MARK: three second cooldown survives unequip and replacement")
	p.reset_practice(p.global_position)
	m.ailment_resist = CharacterDB.ailment_immune_resist()
	_swing(p)
	_check(not m.has_ailment("poison") and p.epic_marks._ready.has(vine.def.id),"MARK: resistance applies and consumes the attempt")
	p.reset_practice(p.global_position)
	m.ailment_resist = 0
	var other := _foe(main,560)
	_swing(p)
	_check(m.has_ailment("poison") != other.has_ailment("poison"),"MARK: practice reset clears the timer and a sweep can only grant one copy")
	_equip_mark(p,"soul_lantern")
	p.hp = 10
	_swing(p)
	_check(not p.epic_marks._ready.has("soul_lantern"),"MARK: soul wick waits for a kill")
	m.hp = 1
	var before := p.hp
	_swing(p)
	_check(m.is_dead() and p.hp == before + ceili(p.max_hp*6/100.0),"MARK: the killing blow returns exactly the rolled health")
	await _drop(main)

func _test_epic_marks_effects() -> void:
	EpicMarks.ensure_loaded()
	var main := await _scene()
	var p := _player(main)
	var m := _foe(main)
	var move := _hit(p).def
	move.skill = "sunshaft"
	var job := p.class_id
	var origin := m.global_position
	var failures := []
	for id: String in EpicMarks._rules:
		var r: Dictionary = EpicMarks._rules[id]
		var box := _hit(p)
		p.hp = p.max_hp
		m.global_position = origin
		m.facing = -1
		m.cure_ailments()
		var gate: String = r.when
		if gate == "kill":
			continue # 真正的击杀在上一组测试
		var air := false
		var broken := false
		var crit := false
		match gate:
			"basic": box.def.skill = "sunshaft"
			"close": m.global_position.x = p.global_position.x + 181
			"far": m.global_position.x = p.global_position.x + 419
			"melee": box.def.kind = AttackDef.Kind.SHOT
		if EpicMarks._matches(r,p,m,box,air,broken,crit):
			failures.append("early:"+id)
		match gate:
			"basic": box.def.skill = ""
			"close": m.global_position.x = p.global_position.x + 180
			"far": m.global_position.x = p.global_position.x + 420
			"melee": box.def.kind = AttackDef.Kind.MELEE
			"shot": box.def.kind = AttackDef.Kind.SHOT
			"heavy": box.def.heavy = true
			"attuned":
				var def := ItemDB.item(id)
				p.class_id = def.attune
				box.def.skill = def.technique.skills[1]
			"air": air = true
			"crowd": box.landed_count = 2
			"crit": crit = true
			"back": m.facing = 1
			"broken": broken = true
			"wounded": p.hp = floori(p.max_hp*0.4)
			"launch": box.def.launch = 100
			_: m.apply_ailment({"kind":gate,"time":1,"damage":10},p)
		if not EpicMarks._matches(r,p,m,box,air,broken,crit):
			failures.append("missed:"+id)
		p.class_id = job
	_check(EpicMarks._rules.size() == 62 and failures.is_empty(),"MARK: every gate rejects a non-match and accepts its own trigger "+str(failures))
	var field := _hit(p)
	field.area = true
	field.def.kind = AttackDef.Kind.FIELD
	field.def.skill = "void_rift"
	_equip_mark(p,"moon_shard")
	_check(p.epic_marks.before_hit(p,m,field,false,false,false).is_empty(),"MARK: the wrong class cannot trigger an attuned earring")
	p.class_id = "sorceress"
	_check(p.epic_marks.before_hit(p,m,field,false,false,false) == ["moon_shard"],"MARK: native skill fields can activate their own signatures")
	p.class_id = job
	p.magic_power = 100
	p.attack_power = 100
	m.cure_ailments()
	for kind: String in ["poison","bleed","shock","burn"]:
		var applied := EpicMarks._grant(p,m,move,kind,26)
		var layer: Dictionary = m.ailments[kind].layers[0] if applied else {}
		_check(layer.get("total") == 2.0 and layer.get("per_tick") == 13 and layer.get("source") == p, "MARK: "+kind+" uses attack percent per second, not per tick")
	for kind: String in ["blind","curse","frost","armor_break"]:
		_check(EpicMarks._grant(p,m,move,kind,17) and is_equal_approx(m.ailments[kind].layers[0].total,1.7),"MARK: "+kind+" uses the rolled duration")
	for kind: String in ["physical","magic"]:
		var shield := CharacterDB.Shield.PHYSICAL if kind == "physical" else CharacterDB.Shield.MAGIC
		_check(EpicMarks._grant(p,m,move,kind,7) and p.shields[shield].amount == ceili(p.max_hp*7/100.0) and p.shields[shield].left == 2.0, "MARK: "+kind+" barrier uses max health")
		_check(not EpicMarks._grant(p,m,move,kind,12) and p.shields[shield].amount == ceili(p.max_hp*7/100.0), "MARK: "+kind+" barrier cannot overwrite existing protection")
	p.mp = 1
	_check(EpicMarks._grant(p,m,move,"mana",6) and p.mp == 1 + ceili(p.max_mp*6/100.0),"MARK: mana refund uses maximum MP")
	p.skills.set_cooldown(move.skill,12,7)
	_check(EpicMarks._grant(p,m,move,"refund",10) and is_equal_approx(p.skills.cooldown_left(move.skill),5.8),"MARK: refund uses the hitting skill's original cooldown")
	await _drop(main)
