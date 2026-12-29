extends "res://tests/harness.gd"
## 用真实带词白武器触发追击。命中走战斗空间，按拍观察落点、伤害类型、受击物理与取消。
const SKILL := "sunshaft"

func _scene() -> Node2D:
	var old := Game.new_class
	Game.new_class = "archer"
	var main := await _spawn_main()
	Game.new_class = old
	await _clear_field(main)
	var p := _player(main)
	p.inventory.equipped.clear()
	p.reset(_at(main,Vector2(360,461)))
	p.facing = 1
	return main

func _weapon(p: Player, id: String, quality := 100) -> ItemStack:
	var piece := ItemStack.new(ItemDB.item(id))
	piece.quality = quality
	piece.sockets = RuneWords.order("spring")
	p.inventory.equipped.weapon = piece
	p.inventory.changed.emit()
	p.accuracy = 500
	p.crit_rate = -500
	p.magic_crit_rate = -500
	p.attack_power = 100
	p.magic_power = 400
	p.attack_elements = [AttackDef.Element.FIRE]
	p.mp = 0
	return piece

func _foe(main: Node2D, x: int, y := 461) -> Monster:
	var m := _spawn_monster(main,"slime",Vector2(x,y))
	m.arena = _room(main).arena
	m.max_hp = 99000
	m.hp = m.max_hp
	m.facing = -1
	m.hurt_radius = 10
	m.defense = 0
	m.magic_defense = 0
	m.ailment_resist = 0
	return m

func _watch(p: Player) -> Array:
	var hits := []
	p.battle.hit_landed.connect(func(actor: Entity, target: Entity, box: Hitbox, amount: int) -> void:
		if actor == p:
			hits.append({"target":target,"box":box,"amount":amount}))
	return hits

func _tick(proc: BaseAttack, p: Player, seconds: float) -> void:
	proc.advance(p,seconds)
	p.battle._resolve_hits()
	p.battle._resolve_hits()

func _test_base_attack_forms() -> void:
	var main := await _scene()
	var p := _player(main)
	var proc := p.base_proc.attack
	var hits := _watch(p)
	var first := _foe(main,560)
	var near := _foe(main,620)
	var far := _foe(main,850)
	var beyond := _foe(main,916)
	var lane := _foe(main,600,570)
	var center := first.global_position
	_weapon(p,"training_sword",110)
	near.apply_ailment({"kind":"frost","time":3},p)
	var armed := p.base_proc.fire(p,"spring",SKILL,center,first)
	first.global_position.x -= 250
	p.facing = -1
	_tick(proc,p,0.119)
	_check(armed and hits.is_empty() and not p.base_proc.fire(p,"spring",SKILL,center,first),"BASE: a training cut waits for its configured delay and cannot be queued twice")
	_tick(proc,p,0.001)
	_check(hits.size() == 1 and hits[0].target == near and hits[0].amount == 29 and lane.hp == lane.max_hp,"BASE: the quality-scaled cut locks the contact point and hits a small footprint once")
	var cut: Hitbox = hits[0].box if not hits.is_empty() else null
	_check(cut != null and cut.def.radius == Vector2(160,72) and cut.carrier.global_position == center and cut.carrier.facing == 1 and cut.carrier.shows_visual(),"BASE: a visible slash keeps the original direction when the player turns")
	_check(cut != null and cut.once and cut.area and cut.def.branch and cut.def.affix_hit and cut.def.pulse_only and cut.def.skill == SKILL and not cut.def.magic and cut.elements().is_empty() and p.mp == 0,"BASE: one neutral physical hit preserves the skill credit without triggering a word")
	var bow := _weapon(p,"hunting_sword")
	var rule := BaseTraits.rule(bow.def)
	var offset: Vector2 = FxDB.effect("pierce").offset
	first.global_position = center
	var behind := _foe(main,505)
	hits.clear()
	proc.fire(p,rule,32,SKILL,center,null,"spring")
	p.global_position.x = center.x+280
	_tick(proc,p,0.100)
	_check(hits.size() == 3 and hits[0].target == first and hits[1].target == near and hits[2].target == far,"BASE: the hunting line pierces from impact toward the far side even after crossing the target")
	_check(beyond.hp == beyond.max_hp and lane.hp == lane.max_hp and behind.hp == behind.max_hp,"BASE: the 320px line never hits behind, in another lane or beyond its tip")
	var line: Hitbox = hits[0].box if not hits.is_empty() else null
	_check(line != null and line.def.area != null and line.def.area.size == Vector2(320,140) and line.def.visual.offset.x == 160 and FxDB.effect("pierce").offset == offset,"BASE: the line and local art patch agree without changing the shared effect")
	hits.clear()
	p.facing = 1
	proc.fire(p,rule,32,SKILL,center,null,"spring")
	_tick(proc,p,0.1)
	_check(hits.size() == 2 and hits[0].target == first and hits[1].target == behind and hits[0].box.carrier.facing == -1,"BASE: a leftward line follows the impact side rather than the current facing")
	await _drop(main)

func _test_base_attack_control() -> void:
	var main := await _scene()
	var p := _player(main)
	var proc := p.base_proc.attack
	var center := _at(main,Vector2(560,461))
	var light := _foe(main,640)
	var armored := _foe(main,615)
	var shielded := _foe(main,600)
	var far := _foe(main,750)
	armored.super_armor = true
	shielded.gain_shield(CharacterDB.Shield.PHYSICAL,3,600)
	var lift := _weapon(p,"tower_guard_sword")
	proc.fire(p,BaseTraits.rule(lift.def),22,SKILL,center,null,"spring")
	_tick(proc,p,0.160)
	_check(light.vz == 520 and light.hp < light.max_hp and far.hp == far.max_hp,"BASE: the tower pulse launches a grounded foe in range")
	_check(not armored.is_airborne() and not shielded.is_airborne() and shielded.hp == shielded.max_hp,"BASE: the launch respects armor and shield absorption")
	var gather := _weapon(p,"summit_blade")
	var hits := _watch(p)
	proc.fire(p,BaseTraits.rule(gather.def),26,SKILL,center,null,"spring")
	_tick(proc,p,0.140)
	_check(far.knockback == Vector2(-390,0) and not far.is_airborne(),"BASE: wind pulls a grounded enemy toward the contact point")
	_check(light.knockback == Vector2.ZERO and armored.knockback == Vector2.ZERO and shielded.knockback == Vector2.ZERO,"BASE: wind skips airborne and protected foes")
	_check(not hits.is_empty() and hits[0].box.def.visual.offset.x == 0 and FxDB.effect("briar").offset.x != 0,"BASE: a cast offset is removed only for the local wind pulse")
	var blade := _weapon(p,"crypt_blade")
	var rule := BaseTraits.rule(blade.def)
	far.ailment_resist = CharacterDB.ailment_immune_resist()
	_check(not proc.fire(p,rule,18,SKILL,center,far,"spring") and not far.has_ailment("bleed"),"BASE: immunity rejects the crypt effect")
	far.ailment_resist = 0
	var applied := proc.fire(p,rule,18,SKILL,center,far,"spring")
	var layer := _layer(far,"bleed")
	_check(applied and layer.get("source") == p and layer.get("total") == 2.5 and layer.get("per_tick") == 9 and not light.has_ailment("bleed"),"BASE: a 2.5 second physical bleed belongs only to the original target")
	_check(not proc.fire(p,rule,18,SKILL,center,far,"spring") and not proc.fire(p,rule,18,SKILL,center,shielded,"spring"),"BASE: no replacing an existing wound or bypassing a physical shield")
	var dead := _foe(main,850)
	dead.die()
	_check(not proc.fire(p,rule,18,SKILL,center,null,"spring") and not proc.fire(p,rule,18,SKILL,center,dead,"spring"),"BASE: no bleed and no success credit on missing or dead targets")
	await _drop(main)

func _test_base_attack_cancel() -> void:
	var main := await _scene()
	var p := _player(main)
	var proc := p.base_proc.attack
	var hits := _watch(p)
	var first := _foe(main,560)
	var next := _foe(main,855)
	var center := first.global_position
	var blade := _weapon(p,"ancient_blade")
	proc.fire(p,BaseTraits.rule(blade.def),27,SKILL,center,null,"spring")
	_tick(proc,p,0.18)
	_check(hits.size() == 1 and hits[0].target == first and hits[0].amount == 27,"BASE: first ancient tremor lands on the anchor")
	first.global_position.x -= 240
	next.global_position = center
	_tick(proc,p,0.179)
	_check(hits.size() == 1,"BASE: the second tremor waits its full interval")
	_tick(proc,p,0.001)
	_tick(proc,p,1.0)
	_check(hits.size() == 2 and hits[1].target == next and hits[1].amount == 27 and hits[0].box != hits[1].box,"BASE: the second beat finds the new occupant, with no third pulse")
	for reason: String in ["unequip","replace","word","broken","room","reset","lock","death"]:
		var arena := p.arena
		blade = _weapon(p,"training_sword")
		var armed := proc.fire(p,BaseTraits.rule(blade.def),24,SKILL,center,null,"spring")
		hits.clear()
		match reason:
			"unequip": p.inventory.equipped.erase("weapon")
			"replace": _weapon(p,"training_sword")
			"word": blade.sockets = RuneWords.order("cleave")
			"broken": blade.durability = 0
			"room": p.arena = null
			"reset": p.reset_practice(p.global_position)
			"lock": p.input_locked = true
			"death": p._enter_state(Entity.State.DEAD)
		p.inventory.changed.emit()
		_tick(proc,p,0.05)
		p.arena = arena
		p.input_locked = false
		_tick(proc,p,0.20)
		_check(armed and hits.is_empty() and proc._pending.is_empty(),"BASE: cancel delayed weapon strikes on "+reason)
	await _drop(main)
