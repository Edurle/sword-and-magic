extends "res://tests/harness.gd"
## 真实掉落与存档、候选孔序、施放和实际命中。底材单项效果另见 base_attack 和 base_support。
const SKILL := "sundering_dusk"

func _piece(id: String, word := "cleave", grade := 100) -> ItemStack:
	var piece := ItemStack.new(ItemDB.item(id))
	piece.quality = grade
	piece.sockets = RuneWords.order(word)
	return piece

func _test_base_schema() -> void:
	var raw: Array = JSON.parse_string(FileAccess.get_file_as_string(BaseTraits.PATH))
	var issues: Array[String] = []
	var rules := BaseTraits.parse(raw,issues)
	var effects := {}
	var count := 0
	for id: String in ItemDB.ids():
		var def := ItemDB.item(id)
		var row := BaseTraits.rule(def)
		if WhiteSockets.accepts(def) and rules.has(id) and not row.is_empty():
			count += 1
			effects[row.effect] = true
	_check(count == 20 and effects.size() == 20 and rules.size() == 20 and issues.is_empty() and BaseTraits.errors.is_empty(), "BASE: all twenty white bases have distinct valid traits")
	_check(BaseTraits.rule(ItemDB.item("scout_jacket")).is_empty() and BaseTraits.title(ItemDB.item("iron_sword")).is_empty(), "BASE: sets and colored pieces do not qualify")
	for patch: Dictionary in [{"id":"bogus"},{"id":"scout_jacket"},{"id":"leather_coat"},{"name":""},{"fx":"none_known"},{"effect":"none_known"},{"delay_ms":0},{"power":0.2},{"depth":410},{"cooldown_ms":0},{"extra":true}]:
		issues.clear()
		_check(BaseTraits.parse([raw[0].merged(patch,true)],issues).is_empty() and not issues.is_empty(), "BASE: reject malformed field " + str(patch))
	for field: String in ["id","name"]:
		issues.clear()
		var duplicate: Dictionary = raw[1].duplicate()
		duplicate[field] = raw[0][field]
		_check(BaseTraits.parse([raw[0],duplicate],issues).is_empty() and not issues.is_empty(), "BASE: reject duplicated " + field)

func _test_base_quality() -> void:
	var grades: Array[int] = []
	for n: int in [0,90,95,100,105,110,111]:
		var blade := _piece("training_sword","cleave",n)
		grades.append(BaseTraits.power(blade))
	_check(grades == [24,19,22,24,26,29,24], "BASE: quality spans eighty to one hundred twenty percent with a neutral legacy fallback")
	var ok := true
	for id: String in ItemDB.ids():
		var def := ItemDB.item(id)
		if not WhiteSockets.accepts(def):
			continue
		var weak := _piece(id,"spring",90)
		var strong := _piece(id,"spring",110)
		ok = ok and BaseTraits.power(strong) > BaseTraits.power(weak) and BaseTraits.describe(weak) != BaseTraits.describe(strong) and not "{" in BaseTraits.describe(weak)
	_check(ok,"BASE: every white base has visible low and high effects with resolved tokens")
	_check(BaseTraits.describe(_piece("training_sword","cleave",110)).contains("29%"),"BASE: actual rounded percentage is visible")
	var armor := _piece("stone_pauldron","spring",110)
	_check(BaseTraits.power(armor) == 840 and BaseTraits.describe(armor).contains(I18n.num(0.84,2)), "BASE: super armor scales in milliseconds and displays seconds")

func _test_base_priority() -> void:
	var inv := Inventory.new()
	var low := _piece("training_sword","cleave",90)
	var high := _piece("leather_coat","cleave",110)
	var ring := _piece("plain_ring","spring")
	inv.equipped = {"ring":ring,"top":high,"weapon":low}
	_check(BaseTraits.bindings(inv.equipped) == {"leather_coat":"cleave","plain_ring":"spring"}, "BASE: highest quality per word, distinct words coexist")
	_check(BaseTraits.status(inv,low,low.sockets) == I18n.t("Outranked") and BaseTraits.status(inv,high,high.sockets) == I18n.t("Active"), "BASE: winning and suppressed states agree")
	high.quality = 90
	_check(BaseTraits.winners(inv.equipped).cleave == low,"BASE: equal grades resolve in equipment order independent of insert order")
	low.durability = 0
	_check(BaseTraits.winners(inv.equipped).cleave == high and BaseTraits.status(inv,low,low.sockets) == I18n.t("Repair first"),"BASE: broken winner yields to the intact runner up")
	var bag := _piece("ruin_raiment","cleave",90)
	high.quality = 110
	_check(BaseTraits.status(inv,bag,bag.sockets) == I18n.t("Equip to activate"),"BASE: comparing a bag piece excludes the incumbent in that slot")
	_check(BaseTraits.status(inv,high,RuneWords.order("spring")) == I18n.t("Will activate") and BaseTraits.status(inv,high,["","",""]) == I18n.t("Incomplete") and high.sockets == RuneWords.order("cleave") and inv.words.is_empty(), "BASE: projected final and empty sockets never mutate or discover")
	inv.words.append("cleave")
	low.durability = 20
	var stronger := _piece("training_sword","cleave",110)
	_check(BaseTraits.priority(inv,low,low.sockets) == I18n.f("Priority goes to %s (%d%%).",[I18n.t(high.def.display_name),110])
		and BaseTraits.priority(inv,stronger,stronger.sockets) == I18n.f("Will replace the trait on %s (%d%%).",[I18n.t(high.def.display_name),110]),"BASE: forecast identifies both a dominant piece and a displaced incumbent")
	low.durability = 0
	high.legacy_roll = true
	_check(not BaseTraits.winners(inv.equipped).has("cleave"),"BASE: legacy affixes cannot activate a trait")

func _test_base_jewelry() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 211
	var bundle := _sample_save()
	for id: String in ["plain_chain","plain_ring","plain_earring"]:
		var def := ItemDB.item(id)
		var drop := GearDB.generate(def,rng)
		_check(def in DropDB.gear_pool(def.level) and drop.sockets.size() in [3,4,5] and drop.affixes.is_empty() and drop.quality >= 90,"BASE: normal monster pool rolls socketed " + id)
		bundle.player.inventory.bag.equipment.append(_piece(id,"briar",107).to_save())
	var clean := _clean_save(bundle)
	var inv := Inventory.new()
	inv.apply_save(clean.player.inventory)
	var found := 0
	for ref in inv.equipment_refs(true):
		var piece := inv.stack_at(ref)
		if piece != null and piece.quality == 107 and RuneWords.on_piece(piece) == "briar" and BaseTraits.title(piece.def) != "":
			found += 1
	_check(found == 3 and "briar" in inv.words and clean.version == 21 and SaveDB.errors.is_empty(),"BASE: new jewelry round trips using the existing save format")
	var main := await _spawn()
	var book := GearCatalog.new()
	book.prepare(_game(main))
	var chain := ItemDB.item("plain_chain")
	book.filter(I18n.t("Gear trait"),"",0)
	_check(book.results.size() == 20,"BASE: the catalog can show every gear trait together")
	book.filter(BaseTraits.title(chain),"",0)
	book.choose(chain)
	var notes := "\n".join(book.notes(1))
	_check(chain in book.results and not book.sources.is_empty() and notes.contains(BaseTraits.title(chain)) and notes.contains("11%") and notes.contains("17%"),"BASE: searchable source and both quality endpoints")
	_check(not notes.contains(RuneWords.title("briar")), "BASE: no unknown recipe leaks into the catalog")
	await _drop(main)

func _scene(pieces: Array) -> Node2D:
	var old := Game.new_class
	Game.new_class = "warrioress"
	var main := await _spawn_main()
	Game.new_class = old
	await _clear_field(main)
	var p := _player(main)
	p.inventory.equipped.clear()
	for piece: ItemStack in pieces:
		p.inventory.equipped[piece.def.slot] = piece
	p.inventory.changed.emit()
	p.reset(_at(main,Vector2(360,461)))
	p.facing = 1
	p.accuracy = 500
	p.crit_rate = -500
	var m := _spawn_monster(main,"slime",Vector2(520,461))
	m.arena = _room(main).arena
	m.max_hp = 90000
	m.hp = m.max_hp
	m.ailment_resist = 0
	return main

func _foe(p: Player) -> Monster:
	for e in p.battle.entities:
		if e is Monster and not e.is_dead() and e.arena == p.arena:
			return e
	return null

func _journal(p: Player) -> TrainingJournal:
	var journal := TrainingJournal.new()
	p.arts.triggered.connect(func(key: String, info: Dictionary) -> void:
		if key == "base":
			journal.proc(p,key,info))
	return journal

func _hit(skill := SKILL) -> AttackDef:
	return AttackDef.make({"skill":skill,"damage":70,"knockback":0,"stun":0,"hitstop":0,
		"box":Rect2(0,0,190,250),"area":HitArea.rect(0,-40,190,80)})

func _swing(p: Player, move: AttackDef) -> void:
	var boxes: Array[Hitbox] = [Hitbox.new(p,move)]
	p.battle._resolve(boxes,p.arena,false)

func _test_base_contact() -> void:
	var coat := _piece("leather_coat","cleave",110)
	var main := await _scene([coat,_piece("training_sword","cleave",90)])
	var p := _player(main)
	var m := _foe(p)
	var logbook := _journal(p)
	var preview := _hit()
	WordMotion.apply(p,preview,false)
	var slash := _hit()
	slash.segments.append(_hit())
	WordMotion.apply(p,slash)
	_check(preview.base_words.is_empty() and slash.base_words.has("cleave") and logbook.gear.is_empty() and p.base_proc._ready.is_empty(),"BASE: preview and windup cannot pay a trait")
	m.gain_shield(CharacterDB.Shield.PHYSICAL,2,1)
	_swing(p,slash)
	_check(logbook.gear.is_empty() and not slash.base_words.cleave.spent,"BASE: shield overflow keeps the shared chance")
	_swing(p,slash.segments[0])
	_check(p.has_shield(CharacterDB.Shield.PHYSICAL) and logbook.gear_count == 1 and slash.base_words.cleave.spent and p.base_proc.attack._pending.is_empty(), "BASE: real second segment pays one shield and suppresses the weaker sword")
	var saved := logbook.gear.front().info as Dictionary
	coat.quality = 90
	p.inventory.changed.emit()
	_check(saved.item == "leather_coat" and saved.power == 7 and TrainingJournal._gear(saved) == [BaseTraits.title(coat.def)+" · "+RuneWords.title("cleave"),BaseTraits.describe_value(coat.def,7)],"BASE: journal remembers the original winner and power")
	p.base_proc.clear()
	coat.quality = 110
	p.inventory.changed.emit()
	p.shields.clear()
	_swing(p,slash)
	_check(logbook.gear_count == 1 and not p.has_shield(CharacterDB.Shield.PHYSICAL), "BASE: later hits still cannot repeat once the timer has elapsed")
	await _drop(main)

func _test_base_segments() -> void:
	var main := await _scene([_piece("leather_boots","raptor"),_piece("plain_ring","crush"),_piece("leather_pauldron","undertow")])
	var p := _player(main)
	var shot := _hit()
	shot.kind = AttackDef.Kind.SHOT
	shot.returning = true
	var second := _hit()
	second.kind = AttackDef.Kind.SHOT
	shot.segments.append(second)
	var words := WordMotion.apply(p,shot)
	_check(words.get("raptor",false) and shot.base_words.is_empty() and second.base_words.has("raptor"), "BASE: only the converted shot carries a return trigger")
	var slash := _hit()
	slash.segments.append(_hit())
	WordMotion.apply(p,slash)
	_check(slash.base_words.is_empty() and slash.segments[0].base_words.has("crush"),"BASE: a finishing trait cannot trigger on the opener")
	var field := _hit()
	field.kind = AttackDef.Kind.FIELD
	field.interval = 0.2
	field.field_time = 1.0
	WordMotion.apply(p,field)
	var m := _foe(p)
	var logbook := _journal(p)
	p.base_proc.contact(p,m,field)
	p.base_proc.clear()
	p.base_proc.contact(p,m,field)
	_check(logbook.gear_count == 1 and p._buffs.has("base/leather_pauldron"),"BASE: repeated field pulses share one charge")
	p.inventory.equipped.shoes = _piece("leather_boots","raptor",110)
	p.inventory.changed.emit()
	p.base_proc.contact(p,m,second)
	_check(logbook.gear_count == 1 and not p._buffs.has("base/leather_boots"),"BASE: a replacement copy cannot inherit a projectile in flight")
	await _drop(main)

func _test_base_timers() -> void:
	var boots := _piece("leather_boots")
	var main := await _scene([boots])
	var p := _player(main)
	var m := _foe(p)
	var proc := p.base_proc
	var logbook := _journal(p)
	_check(proc.fire(p,"cleave",SKILL,m.global_position,m) and proc._ready.cleave == Engine.get_physics_frames()+ceili(4.5*Engine.physics_ticks_per_second), "BASE: the configured cooldown starts on success")
	boots.sockets = RuneWords.order("spring")
	p.inventory.changed.emit()
	_check(not p._buffs.has("base/leather_boots") and not proc.fire(p,"spring",SKILL,m.global_position,m),"BASE: changing words clears the old buff without resetting the item timer")
	var ring := _piece("plain_ring")
	p.inventory.equipped.ring = ring
	p.inventory.changed.emit()
	_check(not proc.fire(p,"cleave",SKILL,m.global_position,m) and logbook.gear_count == 1,"BASE: changing items does not reset a word timer")
	proc._ready.cleave = Engine.get_physics_frames()
	_check(proc.fire(p,"cleave",SKILL,m.global_position,m) and p._buffs.has("base/plain_ring"),"BASE: an independent base is ready on the exact timer boundary")
	p.reset(p.global_position)
	_check(proc._ready.is_empty() and not p._buffs.has("base/plain_ring"),"BASE: training reset clears transient cooldowns and buffs")
	await _drop(main)

func _test_base_strike() -> void:
	var belt := _piece("cloth_belt","briar")
	var main := await _scene([belt])
	var p := _player(main)
	var m := _foe(p)
	var logbook := _journal(p)
	p.mp = 0
	_swing(p,_hit())
	_check(logbook.gear.is_empty() and p.mp == 0,"BASE: no trait when the strike word condition is missing")
	m.apply_ailment({"kind":"poison","time":3.0,"damage":12},p)
	_swing(p,_hit(""))
	_check(m.has_ailment("root") and p.mp == ceili(p.max_mp*0.05) and logbook.gear_count == 1, "BASE: a successful conditional word on a basic attack can restore MP")
	p.base_proc.clear()
	p.mp = p.max_mp
	_check(not p.base_proc.fire(p,"briar",SKILL,m.global_position,m) and p.base_proc._ready.is_empty(),"BASE: no cooldown for an unneeded recovery")
	await _drop(main)
