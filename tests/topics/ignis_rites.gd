extends "res://tests/harness.gd"
## 焦热首领用真实怪物和攻击时钟。单屏对照只清掉其他怪物和障碍，房间测试再检查地牢与名单。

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
func _beat(r: IgnisRite, lead := 0) -> void:
	if not is_instance_valid(r) or r._next >= r._beats.size():
		_check(false,"IGNIS: expected an active beat")
		return
	await _step(maxi(1,ceili((r._beats[r._next]-r._time)*60.0) + 3 - lead))

func _reach(p: Player, r: IgnisRite) -> void:
	p.global_position = r.global_position + r.goal.world_rect(Vector2.ZERO,1).get_center()

func _test_ignis_wing() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["gap","stop","stay","out"]:
		var m := await _fight(main,"ashen_plain")
		var r := m.tactics.rite as IgnisRite
		var origin := p.global_position
		_check(is_instance_valid(r) and r.warnings().size() == 2 and not r._grounded(),"WING: parallel fire leaves a new lane")
		if route == "out":
			p.global_position.x += 655
		elif route != "stay":
			_reach(p,r)
		await _beat(r)
		var hp := p.hp
		_check((hp < p.max_hp) == (route == "stay"),"WING: safe gap at first impact")
		_check(r.following() and r.goal.meets_circle(r.global_position,1,Vector2(p.global_position.x,origin.y),0),"WING: the second lane returns to the origin")
		if route == "gap":
			_reach(p,r)
		await _beat(r)
		_check(_broken(m) == (route == "gap") and (p.hp < hp) == (route == "stop"),"WING: follow both gaps to stagger, leaving avoids the attack")
	await _drop(main)

func _test_ignis_tree() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["return","stay","miss"]:
		var m := await _fight(main,"charred_wood",3)
		var r := m.tactics.rite as IgnisRite
		var origin := p.global_position
		var edge := origin+Vector2(277,0)
		if route != "miss":
			p.global_position = edge
		await _beat(r)
		var hp := p.hp
		_check(r.task == IgnisRite.Task.IN and (hp < p.max_hp) == (route == "miss"),"TREE: outer ring protects against the initial burst")
		if route == "return":
			p.global_position = origin
		else:
			p.global_position = edge
		await _beat(r)
		_check(r.task == IgnisRite.Task.OUT and (p.hp < hp) == (route == "stay"),"TREE: invert the ring, one hit per sequence")
		p.global_position = edge
		await _beat(r)
		_check(_broken(m) == (route == "return"),"TREE: all three alternations required")
	await _drop(main)

func _test_ignis_lamp() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["cover","jump","stop"]:
		var m := await _fight(main,"sulfur_pits")
		var r := m.tactics.rite as IgnisRite
		var ore := r.goal.offset
		_reach(p,r)
		await _beat(r)
		_check(p.hp == p.max_hp and r.goal.offset != ore,"LAMP: shelter moves between illuminations")
		if route != "stop":
			_reach(p,r)
		await _beat(r,22)
		if route == "jump":
			p.jump()
		await _beat(r)
		_check((p.hp == p.max_hp) == (route == "cover") and _broken(m) == (route == "cover"),"LAMP: cover requires feet on the ground")
	await _drop(main)

func _hit() -> AttackDef:
	return AttackDef.make({"damage":2,"active_from":0.0,"active_to":0.08,"box":Rect2(0,0,538,345),"hitstop":0.0})

func _test_ignis_anvil() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"forge_remains",3)
	var r := m.tactics.rite as IgnisRite
	await _land_hit(main,p,m,_hit())
	_check(is_instance_valid(r) and not r.primed and m.is_casting(),"ANVIL: early damage cannot break the guard")
	await _step(100)
	_check(is_instance_valid(r) and r.primed and r.prompt() == "Anvil · Strike now","ANVIL: gold opens before impact")
	var field := AttackDef.make({"kind":AttackDef.Kind.FIELD,"damage":2})
	m.battle.hit_landed.emit(p,m,Hitbox.new(p,field),2)
	m.battle.hit_landed.emit(p,m,Hitbox.new(p,_hit()),0)
	m.battle.hit_landed.emit(m,m,Hitbox.new(m,_hit()),2)
	_check(is_instance_valid(r) and not _broken(m),"ANVIL: no field, miss or ally shortcut")
	await _land_hit(main,p,m,_hit())
	_check(_broken(m) and m.hurt_timer > 2.1,"ANVIL: a real timed hit wins the punish")
	m = await _fight(main,"forge_remains",1)
	r = m.tactics.rite
	await _beat(r)
	_check(p.hp < p.max_hp and not _broken(m),"ANVIL: timeout lands a smash")
	await _drop(main)

func _test_ignis_shell() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["jump","stay","miss","land"]:
		var m := await _fight(main,"lava_rift")
		var r := m.tactics.rite as IgnisRite
		var spot := r.goal.offset
		if route != "miss":
			_reach(p,r)
		await _beat(r,53)
		_check(r.locked and r.primed == (route != "miss"),"SHELL: bait sampled at lock time")
		var aim := r._shapes[0].offset
		if route != "stay":
			p.global_position.x += 255
		await _step(6)
		_check(aim == r._shapes[0].offset and (aim == spot) == (route != "miss"),"SHELL: locked eruption stops tracking")
		await _beat(r)
		_check(r.task == IgnisRite.Task.JUMP and (p.hp < p.max_hp) == (route == "stay"),"SHELL: dodge after baiting")
		await _beat(r,20)
		if route != "land":
			p.jump()
		await _beat(r)
		_check(_broken(m) == (route == "jump") and (p.hp < p.max_hp) == (route in ["stay","land"]),"SHELL: airborne on the shock, bait needed for counter")
	await _drop(main)

func _test_ignis_glass() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["real","decoy","idle"]:
		var m := await _fight(main,"obsidian_spires")
		var r := m.tactics.rite as IgnisRite
		_check(r.decoy != null and r.warnings().size() == 3 and r.decoy.offset != r.goal.offset,"GLASS: separate false image")
		_reach(p,r)
		if route == "decoy" and r.decoy != null:
			p.global_position = r.global_position + r.decoy.offset
		if route != "idle":
			p.start_attack(_hit())
		await _step(10 if route == "real" else 148)
		_check(_broken(m) == (route == "real") and (p.hp < p.max_hp) == (route != "real"),"GLASS: attack on the true image, standing is insufficient")
	var last := await _fight(main,"obsidian_spires",3)
	var mirror := last.tactics.rite as IgnisRite
	_reach(p,mirror)
	p.start_attack(_hit())
	await _step(7)
	_check(is_instance_valid(mirror) and mirror.primed and not _broken(last),"GLASS: first mirror only primes phase three")
	await _step(138)
	_check(is_instance_valid(mirror) and mirror.following() and not mirror.primed and not mirror._grounded(),"GLASS: second image requires a new position")
	if is_instance_valid(mirror):
		_reach(p,mirror)
		p.start_attack(_hit())
	await _step(7)
	_check(_broken(last),"GLASS: two mirrors can be shattered")
	await _drop(main)

func _test_ignis_raft() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["follow","late","hold"]:
		var m := await _fight(main,"boiling_lake",2)
		var r := m.tactics.rite as IgnisRite
		var start := r.goal.offset
		if route == "late":
			p.global_position.x -= 201
		for i in 2:
			for frame in 90:
				if not is_instance_valid(r) or r._next != i:
					break
				if i == 0 and frame == 32:
					var walked := r.goal.offset.distance_to(start)
					_check(walked > 45 and walked < 150,"RAFT: glides through the midpoint before impact")
				if route == "follow" or (route == "late" and r._beats[i]-r._time < 0.26):
					_reach(p,r)
				await _step(2)
			if i == 0:
				_check(is_instance_valid(r) and r.goal.offset.distance_to(start) > 140,"RAFT: a moving safe zone turns back at the far end")
				if route == "late":
					p.global_position.x += 245
		await _step(4)
		_check((p.hp == p.max_hp) == (route != "hold") and _broken(m) == (route == "follow"),"RAFT: board at impact for safety, keep pace to stagger")
	await _drop(main)

func _test_ignis_dragon() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["perfect","skip","miss"]:
		var m := await _fight(main,"caldera",3)
		var r := m.tactics.rite as IgnisRite
		_check(r.task == IgnisRite.Task.GAP and r._beats.size() == 3 and r.conflicts(m.cast_left()+3.83,0.08),"DRAGON: guards respect the last heartbeat")
		var start := p.global_position
		if route != "skip":
			_reach(p,r)
		await _beat(r)
		_check(r.task == IgnisRite.Task.JUMP and (p.hp < p.max_hp) == (route == "skip"),"DRAGON: gap precedes shock")
		await _beat(r,20)
		p.jump()
		await _beat(r)
		_check(r.task == IgnisRite.Task.STRIKE and not r.primed,"DRAGON: heart starts sealed")
		await _step(52)
		p.global_position = start
		p.facing = 1
		await _land_hit(main,p,m,_hit())
		_check(is_instance_valid(r) and not r.primed,"DRAGON: premature hit during recovery does not count")
		await _step(54)
		if route != "miss":
			await _land_hit(main,p,m,_hit())
		else:
			await _beat(r)
		_check(_broken(m) == (route == "perfect") and (p.hp == p.max_hp) == (route == "perfect"),"DRAGON: earn a counter only for the entire sequence")
		_check(route != "skip" or m.tactics.rite == null,"DRAGON: striking after a mistake still cancels the final blast")
	for stage in [1,2]:
		var dragon := await _fight(main,"caldera",stage)
		var heart := dragon.tactics.rite as IgnisRite
		_check(heart._order.size() == stage and heart._order.back() == IgnisRite.Task.STRIKE,"DRAGON: each stage ends with a chance to strike")
	await _drop(main)

func _test_ignis_phases() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"ashen_plain",1,0)
	var r := m.tactics.rite as IgnisRite
	_check(r.phase == 1 and m.cast_left() > 1.7,"IGNIS: longer warning on normal")
	var clock := r._time
	m.apply_hitstop(0.26)
	m.hp = roundi(m.max_hp * 0.18)
	await _step(9)
	_check(is_equal_approx(r._time,clock) and r.phase == 1,"IGNIS: hitstop and burst do not replace a live move")
	m.cancel_attack()
	m._enter_state(Entity.State.IDLE)
	m._cooldown = 0.0
	_check(m.tactics.try_special(p) and m.tactics.boss_phase == 3,"IGNIS: skipping a bar bypasses the old special cooldown")
	m.cancel_attack()
	m._enter_state(Entity.State.IDLE)
	m._cooldown = 0.0
	_check(not m.tactics.try_special(p),"IGNIS: same stage cannot immediately repeat")
	for stop: String in ["dead","disable","exit"]:
		m = await _fight(main,"caldera",3,3)
		r = m.tactics.rite
		match stop:
			"dead": m.die()
			"disable": m.ai_enabled = false
			"exit": p.input_locked = true
		await _step(5)
		p.input_locked = false
		_check(not is_instance_valid(r) and m.tactics.rite == null and p.hp == p.max_hp,"IGNIS: no leftover pulses on " + stop)
	await _drop(main)

func _test_ignis_classes() -> void:
	for job: String in ["warrioress","archer","steamwright","sorceress"]:
		Game.new_class = job
		var main := await _spawn_main()
		var p := _player(main)
		var m := await _fight(main,"obsidian_spires",2)
		var mirror := m.tactics.rite as IgnisRite
		_reach(p,mirror)
		Input.action_press("attack")
		await _step(6)
		Input.action_release("attack")
		_check(p.class_id == job and _broken(m),"IGNIS: normal attack can shatter a mirror as " + job)
		m = await _fight(main,"forge_remains",3)
		var anvil := m.tactics.rite as IgnisRite
		p.global_position = m.global_position - Vector2(155,0)
		await _beat(anvil,59)
		Input.action_press("attack")
		await _step(7)
		Input.action_release("attack")
		await _step(46)
		_check(_broken(m),"IGNIS: a basic attack fits the shortest gold window as " + job)
		await _drop(main)

func _test_ignis_heat() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for id: String in ["ashen_plain","charred_wood","sulfur_pits","forge_remains","lava_rift","obsidian_spires","boiling_lake","caldera"]:
		var m := await _fight(main,id,1)
		var r := m.tactics.rite as IgnisRite
		var box := Hitbox.new(m,r.def,r)
		var normal := p.damage_taken(box)
		var base := p.element_resist.duplicate()
		p.element_resist["fire"] = 110
		var cool := p.damage_taken(box)
		p.element_resist = base
		var heat := id not in ["forge_remains","lava_rift","obsidian_spires"]
		_check((cool < normal) == heat and not r.def.element_effects,"IGNIS: fire resistance counters only heat attacks without adding a burn in " + id)
	await _drop(main)

func _test_ignis_rooms() -> void:
	var main := await _spawn()
	var game := _game(main)
	var p := game.player
	p.level = CharacterDB.max_level()
	for region in WorldDB.areas():
		for dungeon in region.dungeons:
			game.cleared[dungeon.id] = 1
	var names := ["Ashplume","Blackring","Ironmask","The Anvil","Rivenhide","Shadeglass","Pyretide","Flame of Ignis"]
	var ids := ["ashen_plain","charred_wood","sulfur_pits","forge_remains","lava_rift","obsidian_spires","boiling_lake","caldera"]
	var views := {}
	var faces := {}
	for i in ids.size():
		var d := WorldDB.dungeon(ids[i])
		var layout := DungeonLayout.generate(d.room_count,d.grid_size,172+i,d.elite_rooms,d.event_rooms)
		var entered := game.enter_dungeon(d,layout,WorldDB.difficulty(i%4))
		if not entered:
			_check(false,"IGNIS: enter " + ids[i])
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
		_check(prep and m.display_name == names[i],"IGNIS: identity assigned to the actual boss only in " + ids[i])
		var card := RealmArt.enemy("ignis",d.boss,d.id)
		var wall := RealmArt.crop(room.arena.painting.get("wall_art",{}))
		var portrait := RealmArt.crop(card)
		if wall != null and portrait != null:
			views[[wall.atlas.resource_path,wall.region]] = true
			faces[[portrait.atlas.resource_path,portrait.region]] = true
		_check(card == m.illustration and wall != null and room.arena._scroll != null and room.arena._floor != null,"IGNIS: map, room, wall and tiles agree in " + ids[i])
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
		var cue := m.tactics.rite as IgnisRite
		var bar: CastBar = main.get_node("HUD").cast_bar()
		_check(is_instance_valid(cue) and cue.kind == i and cue.phase == 2 and cue.def.damage == m.attack.damage and bar.caster == m,"IGNIS: scaled attack and live HUD in " + ids[i])
		if i == 0 and cue != null:
			_reach(p,cue)
			await _beat(cue)
			_check(bar.notice and bar.caster == m,"IGNIS: next beat updates the HUD")
			_reach(p,cue)
			await _beat(cue)
			_check(_broken(m) and bar.notice and bar.color == MonsterRite.MINT,"IGNIS: show the counter window")
		game.enter_town()
		await _step(3)
	_check(views.size() == 8 and faces.size() == 8,"IGNIS: eight different portraits and panoramas")
	_check(not RealmArt.room("ignis","normal","caldera").has("wall_art") and RealmArt.enemy("ignis","slime","ashen_plain") == RealmArt.enemy("ignis","slime"),"IGNIS: guards and normal rooms retain regional art")
	await _drop(main)
