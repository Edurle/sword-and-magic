extends "res://tests/harness.gd"
## 雷霆首领用真实怪物和攻击时钟。单屏对照只清掉其他怪物和障碍，房间测试再检查地牢与名单。

func _fight(main: Node2D, id: String, stage := 2, grade := 1) -> Monster:
	var field: BattleSpace = main.get_node("Battle")
	field.clear_environment(_room(main).arena)
	for ob in field.obstacles:
		ob.queue_free()
	await _clear_breakables(main)
	await _clear_field(main)
	var p := _player(main)
	p.reset(_at(main,Vector2(391,451)))
	p.accuracy = 100
	p.hp_regen = 0.0
	p.facing = 1
	var m := _spawn_monster(main,WorldDB.dungeon(id).boss,Vector2(741,457))
	m.rank = Monster.Rank.BOSS
	m.hunt_dungeon = id
	m.arena = p.arena
	m.difficulty = WorldDB.difficulty(grade)
	m.tactics.boss_phase = 0
	m.hp = roundi(m.max_hp * (1.1 - stage * 0.30))
	m.accuracy = 100
	m.ai_enabled = true
	m.tactics.observe(p,2.0)
	await _step(9)
	return m

func _broken(m: Monster) -> bool:
	return m.tactics.rite == null and m.state == Entity.State.HURT and m.hurt_timer > 0.0

## 让正式的攻击时钟走到这一拍之后，测试不直接调用伤害或破招逻辑。
func _beat(r: StrumRite, lead := 0) -> void:
	if not is_instance_valid(r) or r._next >= r._beats.size():
		_check(false,"STRUM: expected an active beat")
		return
	await _step(maxi(1,ceili((r._beats[r._next]-r._time)*60.0) + 3 - lead))

func _reach(p: Player, r: StrumRite) -> void:
	p.global_position = r.global_position + r.goal.world_rect(Vector2.ZERO,1).get_center()

func _rod(p: Player, r: StrumRite) -> void:
	_reach(p,r)
	await _step(22)
	p.global_position = r.to_global(r.focus)
	await _beat(r)

func _test_strum_rod() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["charge","stay","leave","short"]:
		var m := await _fight(main,"tower_base",1)
		var r := m.tactics.rite as StrumRite
		_check(r.task == StrumRite.Task.ROD and r.warnings().size() == 2 and not r._grounded(r.goal),"ROD: separate danger and conductor")
		_reach(p,r)
		await _step(9 if route == "short" else 21)
		_check(r.primed == (route != "short") and r.prompt() == m._cast_skill.display_name,"ROD: uninterrupted charging time and live hint")
		if route != "stay":
			p.global_position.x += 264
		if route == "short":
			await _step(3)
			_reach(p,r)
			await _step(11)
			p.global_position.x += 264
		if route == "leave":
			_reach(p,r)
			p.global_position.x += 148
		await _beat(r)
		_check(_broken(m) == (route == "charge") and (p.hp == p.max_hp) == (route in ["charge","short"]),"ROD: exit the full ring after charging, or simply dodge")
	await _drop(main)

func _jump_wire(p: Player, r: StrumRite) -> void:
	p.jump()
	await _step(11)
	_reach(p,r)
	await _step(50)

func _test_strum_wire() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["jump","walk","late","around","back"]:
		var m := await _fight(main,"arc_plain",1)
		var r := m.tactics.rite as StrumRite
		if route in ["walk","late"]:
			_reach(p,r)
			await _step(3)
			if route == "late":
				p.jump()
		elif route == "around":
			p.jump()
			await _step(11)
			_reach(p,r)
			p.global_position.y += 128
			await _step(3)
			_reach(p,r)
		else:
			await _jump_wire(p,r)
			if route == "back":
				p.global_position = r.to_global(r.focus)
		await _step(4)
		_check(r.crossed == (route == "jump"),"WIRE: clear the actual fence in the air and keep the far side")
		await _beat(r)
		_check(_broken(m) == (route == "jump") and (p.hp == p.max_hp) == (route == "jump"),"WIRE: a grounded landing earns the counter")
	await _drop(main)

func _test_strum_echo() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["join","one","air","out"]:
		var m := await _fight(main,"thunder_gorge",1)
		var r := m.tactics.rite as StrumRite
		var a := r._shapes[0]
		var b := r._shapes[1]
		_check(a.offset != b.offset and r.warnings().size() == 2,"ECHO: separate sound sources")
		p.global_position = r.to_global(a.offset.lerp(b.offset,0.5))
		if route == "one":
			p.global_position = r.to_global(a.offset)
		if route == "out":
			p.global_position.x += 529
		await _beat(r,16)
		if route == "air":
			p.jump()
		await _beat(r)
		_check(_broken(m) == (route == "join") and (p.hp == p.max_hp) == (route in ["join","out"]),"ECHO: standing in both cancels, leaving both evades")
	await _drop(main)

func _test_strum_pole() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["match","wrong","late"]:
		var m := await _fight(main,"stormsand_sea",3)
		var r := m.tactics.rite as StrumRite
		var hp := p.hp
		for i in 3:
			_check(r.positive == (i%2 == 0) and r.other != null and r.goal.offset != r.other.offset,"POLE: polarity alternates and plates do not overlap")
			if route == "match" or (route == "late" and i > 0):
				_reach(p,r)
			elif r.other != null:
				p.global_position = r.to_global(r.other.offset)
			await _beat(r)
			if i == 0:
				hp = p.hp
		_check((p.hp == p.max_hp) == (route == "match") and _broken(m) == (route == "match"),"POLE: every sign matters")
		_check(p.hp == hp,"POLE: a sequence never damages twice")
	await _drop(main)

func _hit() -> AttackDef:
	return AttackDef.make({"damage":2,"active_from":0.0,"active_to":0.08,"box":Rect2(0,0,538,345),"hitstop":0.0})

func _link(p: Player, r: StrumRite) -> void:
	_reach(p,r)
	await _step(3)
	if not r.primed:
		_reach(p,r)
		await _step(3)

func _test_strum_core() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"sealed_hall",3)
	var r := m.tactics.rite as StrumRite
	await _land_hit(main,p,m,_hit())
	_check(not r.primed and r.strikes == 2 and r.other != null,"CORE: no shortcut from attacking early")
	_reach(p,r)
	await _step(4)
	_check(not r.primed and r.terminals == 1 and r.other == null,"CORE: first spark activates a separate socket")
	_reach(p,r)
	await _step(4)
	var field := AttackDef.make({"kind":AttackDef.Kind.FIELD,"damage":2})
	m.battle.hit_landed.emit(p,m,Hitbox.new(p,field),2)
	m.battle.hit_landed.emit(p,m,Hitbox.new(p,_hit()),0)
	m.battle.hit_landed.emit(m,m,Hitbox.new(m,_hit()),2)
	_check(r.primed and r.terminals == 2 and r.strikes == 2,"CORE: fields, misses and allies cannot discharge the coil")
	await _land_hit(main,p,m,_hit())
	_check(is_instance_valid(r) and r.strikes == 1 and not _broken(m),"CORE: first hit strips insulation")
	await _land_hit(main,p,m,_hit())
	_check(_broken(m) and m.hurt_timer > 2.1,"CORE: second real hit opens a counter")
	m = await _fight(main,"sealed_hall",1)
	r = m.tactics.rite
	await _link(p,r)
	await _beat(r)
	_check(p.hp < p.max_hp and not _broken(m),"CORE: missing the strike still hurts")
	await _drop(main)

func _test_strum_rail() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["pull","short","air","idle"]:
		var m := await _fight(main,"rail_graveyard",1)
		var r := m.tactics.rite as StrumRite
		if route != "idle":
			if route == "air":
				p.jump()
			p.global_position.x += 264
			await _step(9 if route == "short" else 18)
			if route != "pull":
				p.global_position.x -= 264
		if is_instance_valid(r):
			await _beat(r)
		_check(_broken(m) == (route == "pull") and (p.hp == p.max_hp) == (route == "pull"),"RAIL: pull beyond the anchor for a full grounded interval")
	await _drop(main)

func _test_strum_land() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["leap","walk","outside"]:
		var m := await _fight(main,"static_ruins",1)
		var r := m.tactics.rite as StrumRite
		if route != "walk":
			p.jump()
		await _step(16)
		if route != "outside":
			_reach(p,r)
		await _step(3)
		_check(is_instance_valid(r) and not _broken(m),"LAND: neither hovering nor walking completes the seal")
		await _step(47)
		if route == "outside" and is_instance_valid(r):
			_reach(p,r)
		if is_instance_valid(r):
			await _beat(r)
		_check(_broken(m) == (route == "leap") and (p.hp == p.max_hp) == (route == "leap"),"LAND: only landing on the seal works")
	await _drop(main)

func _test_strum_storm() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for stage in [1,2,3]:
		var m := await _fight(main,"tower_summit",stage)
		var r := m.tactics.rite as StrumRite
		_check(r._beats.size() == stage,"STORM: a new step at each threshold")
		if stage >= 2:
			_check(r.task == StrumRite.Task.ROD,"STORM: charge the rod")
			await _rod(p,r)
		if stage == 3:
			_check(r.task == StrumRite.Task.WIRE,"STORM: jump the fence")
			await _jump_wire(p,r)
			await _beat(r)
		_check(r.task == StrumRite.Task.CORE,"STORM: ground the heart last")
		await _link(p,r)
		_check(r.primed and r.terminals == 1 and r.strikes == 1,"STORM: one live final spark after the approach")
		p.global_position = m.global_position - Vector2(136,0)
		await _land_hit(main,p,m,_hit())
		_check(_broken(m) and p.hp == p.max_hp,"STORM: flawless discharge")
	var drake := await _fight(main,"tower_summit",2)
	var trial := drake.tactics.rite as StrumRite
	p.global_position.x -= 122
	await _beat(trial)
	await _link(p,trial)
	await _land_hit(main,p,drake,_hit())
	_check(not _broken(drake) and drake.tactics.rite == null and p.hp == p.max_hp,"STORM: dodging the rod then hitting the heart evades damage but grants no stagger")
	await _drop(main)

func _test_strum_classes() -> void:
	for job: String in ["warrioress","archer","steamwright","sorceress"]:
		Game.new_class = job
		var main := await _spawn_main()
		var p := _player(main)
		var m := await _fight(main,"sealed_hall",2)
		var r := m.tactics.rite as StrumRite
		await _link(p,r)
		p.global_position = m.global_position - Vector2(155,0)
		Input.action_press("attack")
		await _step(7)
		Input.action_release("attack")
		await _step(46)
		_check(p.class_id == job and _broken(m),"STRUM: a basic attack discharges the generator as " + job)
		m = await _fight(main,"arc_plain",1)
		r = m.tactics.rite
		Input.action_press("move_right")
		Input.action_press("jump")
		await _step(30)
		Input.action_release("jump")
		Input.action_release("move_right")
		await _beat(r)
		_check(_broken(m),"STRUM: jump and run reach the fence landing as " + job)
		await _drop(main)

func _test_strum_current() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"thunder_gorge",1)
	var r := m.tactics.rite as StrumRite
	var guards: Array[Monster] = []
	for i in 5:
		var guard := _spawn_monster(main,"slime",Vector2(653,454))
		guard.arena = m.arena
		guard.ailment_resist = 0.0
		guards.append(guard)
	guards[1].global_position.y += 178
	guards[2].rank = Monster.Rank.BOSS
	guards[3].team = p.team
	guards[4].super_armor = true
	p.global_position = r.to_global((r._shapes[0].offset+r._shapes[1].offset)*0.5)
	await _beat(r)
	_check(_broken(m) and guards[0].has_ailment("stun") and guards[0].hp == guards[0].max_hp,"CURRENT: stun only, no free guard damage")
	for i in range(1,guards.size()):
		_check(not guards[i].has_ailment("stun"),"CURRENT: respect distance, boss rank, team and armor")
	await _drop(main)

func _test_strum_phases() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"tower_base",1,0)
	var r := m.tactics.rite as StrumRite
	_check(r.phase == 1 and m.cast_left() > 2.38,"STRUM: longer warning on normal")
	var clock := r._time
	m.apply_hitstop(0.26)
	m.hp = roundi(m.max_hp * 0.18)
	await _step(9)
	_check(is_equal_approx(r._time,clock) and r.phase == 1,"STRUM: hitstop and burst do not replace a live move")
	m.cancel_attack()
	m._enter_state(Entity.State.IDLE)
	m._cooldown = 0.0
	_check(m.tactics.try_special(p) and m.tactics.boss_phase == 3,"STRUM: skipping a bar bypasses the old special cooldown")
	m.cancel_attack()
	m._enter_state(Entity.State.IDLE)
	m._cooldown = 0.0
	_check(not m.tactics.try_special(p),"STRUM: same stage cannot immediately repeat")
	for stop: String in ["dead","disable","exit"]:
		m = await _fight(main,"tower_summit",3,3)
		r = m.tactics.rite
		match stop:
			"dead": m.die()
			"disable": m.ai_enabled = false
			"exit": p.input_locked = true
		await _step(5)
		p.input_locked = false
		_check(not is_instance_valid(r) and m.tactics.rite == null and p.hp == p.max_hp,"STRUM: no leftover pulses on " + stop)
	await _drop(main)

func _test_strum_light() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for id: String in ["tower_base","arc_plain","thunder_gorge","stormsand_sea","sealed_hall","rail_graveyard","static_ruins","tower_summit"]:
		var m := await _fight(main,id,1)
		var r := m.tactics.rite as StrumRite
		var box := Hitbox.new(m,r.def,r)
		var normal := p.damage_taken(box)
		var base := p.element_resist.duplicate()
		p.element_resist["light"] = 110
		var cool := p.damage_taken(box)
		p.element_resist = base
		var light := id not in ["thunder_gorge","stormsand_sea"]
		_check((cool < normal) == light and not r.def.element_effects,"STRUM: light resistance counters electricity without extra shock in " + id)
	await _drop(main)

func _test_strum_rooms() -> void:
	var main := await _spawn()
	var game := _game(main)
	var p := game.player
	p.level = CharacterDB.max_level()
	for region in WorldDB.areas():
		for dungeon in region.dungeons:
			game.cleared[dungeon.id] = 1
	for quest in QuestDB.quests():
		p.quests.done[quest.id] = 1
	var names := ["Copperwhisker","Fluxfang","Riftsail","Bladethief","Prime Coil","Cable Matriarch","Sparklight","Stormling"]
	var ids := ["tower_base","arc_plain","thunder_gorge","stormsand_sea","sealed_hall","rail_graveyard","static_ruins","tower_summit"]
	var views := {}
	var faces := {}
	for i in ids.size():
		var d := WorldDB.dungeon(ids[i])
		var layout := DungeonLayout.generate(d.room_count,d.grid_size,173+i,d.elite_rooms,d.event_rooms)
		var entered := game.enter_dungeon(d,layout,WorldDB.difficulty(i%4))
		if not entered:
			_check(false,"STRUM: enter " + ids[i])
			continue
		await _step(3)
		_dungeon(main).jump_to(layout.boss_cell)
		_pacify(main)
		var room := _room(main)
		await _step(3)
		var m := room.monsters[0]
		var prep := m.rank == Monster.Rank.BOSS and m.tactics.boss_phase == 0
		for guard in room.monsters:
			if guard != m:
				prep = prep and guard.tactics.boss_phase < 0 and guard.illustration != m.illustration
		_check(prep and m.display_name == names[i],"STRUM: identity assigned to the actual boss only in " + ids[i])
		var card := RealmArt.enemy("strum",d.boss,d.id)
		var wall := RealmArt.crop(room.arena.painting.get("wall_art",{}))
		var portrait := RealmArt.crop(card)
		if wall != null and portrait != null:
			views[[wall.atlas.resource_path,wall.region]] = true
			faces[[portrait.atlas.resource_path,portrait.region]] = true
		_check(card == m.illustration and wall != null and room.arena._scroll != null and room.arena._floor != null,"STRUM: map, room, wall and tiles agree in " + ids[i])
		for child in room.world.get_children():
			if child is Obstacle:
				child.position = Vector2(-1900,-1900)
		m.reset(room.center + Vector2(172,0))
		m.hp = roundi(0.48*m.max_hp)
		p.reset(room.center - Vector2(172,0))
		_dungeon(main).focus_on(room.center)
		await _step(4)
		m.ai_enabled = true
		m.tactics.observe(p,2.0)
		await _step(8)
		var cue := m.tactics.rite as StrumRite
		var bar: CastBar = main.get_node("HUD").cast_bar()
		_check(is_instance_valid(cue) and cue.kind == i and cue.phase == 2 and cue.def.damage == m.attack.damage and bar.caster == m,"STRUM: scaled attack and live HUD in " + ids[i])
		if i == 0 and cue != null:
			await _rod(p,cue)
			_check(bar.notice and bar.caster == m,"STRUM: next beat updates the HUD")
			await _rod(p,cue)
			_check(_broken(m) and bar.notice and bar.color == MonsterRite.MINT,"STRUM: show the counter window")
		game.enter_town()
		await _step(3)
	_check(views.size() == 8 and faces.size() == 8,"STRUM: eight different portraits and panoramas")
	_check(not RealmArt.room("strum","normal","tower_summit").has("wall_art") and RealmArt.enemy("strum","slime","tower_base") == RealmArt.enemy("strum","slime"),"STRUM: guards and normal rooms retain regional art")
	await _drop(main)
