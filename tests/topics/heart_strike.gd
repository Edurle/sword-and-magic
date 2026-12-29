extends "res://tests/harness.gd"
## 进阶符文走实装孔序和真实的命中结算。横扫分别检验同一段命中和连续多段命中的差别。
const PARTS := {"briar":"leather_coat","relay":"cloth_belt","hail":"iron_bracer","rime":"leather_boots","rift":"leather_pauldron"}

func _scene(words: Array[String]) -> Node2D:
	var old := Game.new_class
	Game.new_class = "warrioress"
	var main := await _spawn_main()
	Game.new_class = old
	await _clear_field(main)
	var p := _player(main)
	p.inventory.equipped.clear()
	for id in words:
		var piece := ItemStack.new(ItemDB.item(PARTS[id]))
		piece.sockets = RuneWords.order(id)
		p.inventory.equipped[piece.def.slot] = piece
	p.inventory.changed.emit()
	p.reset(_at(main,Vector2(360,461)))
	p.facing = 1
	p.accuracy = 500
	p.crit_rate = -500
	p.magic_crit_rate = -500
	p.magic_power = 100
	p.attack_power = 200
	return main

func _foe(main: Node2D, x := 520, y := 461) -> Monster:
	var m := _spawn_monster(main,"slime",Vector2(x,y))
	m.arena = _room(main).arena
	m.max_hp = 90000
	m.hp = m.max_hp
	m.facing = -1
	m.hurt_radius = 10
	m.defense = 0
	m.magic_defense = 0
	m.ailment_resist = 0
	return m

func _hit(p: Player, props := {}) -> void:
	var move := AttackDef.make({"damage":70,"knockback":0,"stun":0,"hitstop":0,
		"box":Rect2(0,0,190,250),"area":HitArea.rect(0,-40,190,80)}.merged(props,true))
	var boxes: Array[Hitbox] = [Hitbox.new(p,move)]
	p.battle._resolve(boxes,p.arena,false)

func _watch(p: Player) -> Array[String]:
	var ids: Array[String] = []
	p.arts.triggered.connect(func(key: String, info: Dictionary) -> void:
		if key == "word":
			ids.append(info.id))
	return ids

func _cooling(p: Player, key: String, seconds: float) -> bool:
	return p.word_strike._ready.get(key) == Engine.get_physics_frames()+ceili(seconds*Engine.physics_ticks_per_second)

func _test_heart_strike_briar() -> void:
	var main := await _scene(["briar"])
	var p := _player(main)
	var m := _foe(main)
	var fired := _watch(p)
	_hit(p,{"ailment":{"kind":"poison","time":3.0,"damage":12,"chance":100.0}})
	_check(m.has_ailment("poison") and not m.has_ailment("root") and fired.is_empty(),"HEART: the strike that poisons cannot also root")
	m.gain_shield(CharacterDB.Shield.PHYSICAL,2,1)
	_hit(p)
	_hit(p,{"branch":true})
	_check(not m.has_ailment("root") and p.word_strike._ready.is_empty(),"HEART: neither shield overflow nor a secondary hit can root")
	_hit(p)
	_check(_layer(m,"root").get("total") == 1.2 and fired == ["briar"] and _cooling(p,"briar",4.5),"HEART: poison opens 1.2 seconds of root once per 4.5 seconds")
	m.cure_ailments()
	m.apply_ailment({"kind":"bleed","time":3.0,"damage":8},p)
	_hit(p)
	_check(not m.has_ailment("root"),"HEART: a different ailment does not reset the briar timer")
	p.word_strike.clear()
	m.super_armor = true
	_hit(p)
	_check(not m.has_ailment("root") and _cooling(p,"briar",4.5) and fired.size() == 1,"HEART: armor resists a control attempt without a success event")
	p.word_strike.clear()
	m.super_armor = false
	_hit(p)
	_check(m.has_ailment("root") and fired.size() == 2,"HEART: bleeding alone enables briar")
	p.word_strike.clear()
	_hit(p)
	_check(fired.size() == 2 and not p.word_strike._ready.has("briar"),"HEART: do not spend or refresh on an existing root")
	m.cure_ailments()
	m.apply_ailment({"kind":"burn","time":3.0,"damage":12},p)
	_hit(p)
	_check(not m.has_ailment("root"),"HEART: burn is not a briar trigger")
	await _drop(main)

func _test_heart_strike_chain() -> void:
	var main := await _scene(["relay","hail","rime"])
	var p := _player(main)
	var source := _foe(main)
	var near := _foe(main,540)
	var far := _foe(main,720)
	var fired := _watch(p)
	_hit(p)
	var layer := _layer(near,"shock")
	_check(layer.get("total") == 2.5 and layer.get("per_tick") == 11 and layer.get("source") == p and _cooling(p,"relay",3.0),"HEART: relay shocks the nearest other foe for 22 percent per second")
	_check(fired == ["relay"] and not near.has_ailment("frost") and far.ailments.is_empty(),"HEART: spreading shock within a sweep does not prime that same sweep")
	_hit(p)
	_check(fired == ["relay","hail"] and _layer(near,"frost").get("total") == 2.3 and not near.has_ailment("freeze") and _cooling(p,"hail",3.2),"HEART: a second hit chills the shocked foe but cannot spend fresh frost")
	_hit(p)
	_check(fired == ["relay","hail","rime"] and _layer(near,"freeze").get("total") == 0.9 and _cooling(p,"rime",5.0),"HEART: the third hit freezes for 900 milliseconds on its own timer")
	p.word_strike._ready.erase("rime")
	p.word_strike._ready.erase("hail")
	_hit(p)
	_check(fired.size() == 3 and not p.word_strike._ready.has("rime") and not p.word_strike._ready.has("hail"),"HEART: existing frost and freeze are not refreshed")
	near.cure_ailments()
	near.apply_ailment({"kind":"frost","time":4.0},p)
	near.ailment_resist = CharacterDB.ailment_immune_resist()
	_hit(p)
	_check(not near.has_ailment("freeze") and _cooling(p,"rime",5.0) and fired.size() == 3,"HEART: immunity absorbs the freeze attempt without an event")
	far.gain_shield(CharacterDB.Shield.MAGIC,2,300)
	var occupied := _foe(main,760)
	occupied.apply_ailment({"kind":"shock","time":8,"damage":8},p)
	var outside := _foe(main,981)
	var edge := _foe(main,980)
	p.word_strike.clear()
	source.hp = 1
	_hit(p)
	_check(source.is_dead() and edge.has_ailment("shock") and not outside.has_ailment("shock"),"HEART: lethal contact still relays within 460 pixels of the original target")
	_check(not far.has_ailment("shock") and not near.has_ailment("shock") and _layer(occupied,"shock").get("total") == 8.0,"HEART: relay skips protected, immune and already shocked enemies")
	await _drop(main)

func _test_heart_strike_rift() -> void:
	var main := await _scene(["rift"])
	var p := _player(main)
	var m := _foe(main)
	var neighbor := _foe(main,640)
	var far := _foe(main,725)
	var lane := _foe(main,520,590)
	var fired := _watch(p)
	var proc := []
	p.battle.hit_landed.connect(func(actor: Entity, target: Entity, box: Hitbox, amount: int) -> void:
		if actor == p and box.def.affix_hit:
			proc.append([box,target,amount]))
	_hit(p,{"poise":3})
	_check(m.break_left() > 0.0 and fired.is_empty(),"HEART: the blow that breaks poise cannot open its own rift")
	var center := m.global_position
	m.hp = 1
	p.attack_elements = [AttackDef.Element.FIRE]
	_hit(p,{"magic":true,"skill":"sundering_dusk"})
	_check(m.is_dead() and fired == ["rift"] and _cooling(p,"rift",2.2) and p.word_strike._pending.is_empty(),"HEART: killing a broken foe opens the rift immediately with an independent cooldown")
	p.battle._resolve_hits()
	p.battle._resolve_hits()
	_check(proc.size() == 1 and proc[0][1] == neighbor and proc[0][2] == 110 and far.hp == far.max_hp and lane.hp == lane.max_hp,"HEART: one magic pulse hits only nearby enemies in the right lane")
	var burst: Hitbox = proc[0][0] if not proc.is_empty() else null
	_check(burst != null and burst.def.radius == Vector2(150,78) and burst.carrier.global_position == center and not burst.def.visual.is_empty(),"HEART: immediate rift uses its own footprint and art")
	_check(burst != null and burst.once and burst.area and burst.def.branch and burst.def.pulse_only and burst.elements().is_empty() and burst.def.skill == "sundering_dusk","HEART: neutral attributed blast does not become a fresh skill or word trigger")
	# 物理段可以在破韧追空时，同时保留地裂和另一件装备的延迟爆震。
	p.reset_practice(p.global_position)
	var piece := ItemStack.new(ItemDB.item("cloth_belt"))
	piece.sockets = RuneWords.order("comet")
	p.inventory.equipped[piece.def.slot] = piece
	p.inventory.changed.emit()
	p.accuracy = 500
	neighbor.global_position = center
	neighbor.height = 42
	neighbor.apply_debuff({"name":SkillDB.Axe.MARK,"time":3.0,"stats":{}},p)
	_hit(p)
	_check(fired == ["rift","rift"] and p.word_strike._pending.get("center") == center,"HEART: a broken airborne target opens a rift and still queues a comet")
	p.word_strike.advance(p,0.18)
	_check(fired == ["rift","rift","comet"],"HEART: delayed comet keeps its own training attribution after a rift")
	await _drop(main)
