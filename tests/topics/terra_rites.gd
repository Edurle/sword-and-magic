extends "res://tests/harness.gd"
## 荒芜首领用真实怪物和攻击时钟。单屏对照只清掉其他怪物和障碍，房间测试再检查地牢与名单。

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
func _beat(r: MonsterRite, lead := 0) -> void:
	if not is_instance_valid(r) or r._next >= r._beats.size():
		_check(false,"TERRA: expected an active beat")
		return
	await _step(maxi(1,ceili((r._beats[r._next]-r._time)*60.0) + 3 - lead))

func _reach(p: Player, r: TerraRite) -> void:
	p.global_position = r.global_position + r.goal.world_rect(Vector2.ZERO,1).get_center()

func _test_terra_rewind() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["stay","bait","late","evade"]:
		var m := await _fight(main,"quicksand_ruins",1)
		var r := m.tactics.rite as TerraRite
		if route in ["bait","evade"]:
			p.global_position.x += 232
		await _step(81)
		_check(r.locked and r._shapes[0].offset == r._feet(),"SAND: follows the runner before locking")
		if route == "bait":
			_reach(p,r)
		elif route in ["late","evade"]:
			p.global_position.x -= 341
		await _beat(r)
		_check(_broken(m) == (route == "bait") and (p.hp < p.max_hp) == (route == "stay"),"SAND: lure then return " + route)
	await _drop(main)

func _test_terra_beam() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["both","none","first","second"]:
		var m := await _fight(main,"bone_sands",1)
		var r := m.tactics.rite as TerraRite
		var original := r.focus
		var lane := r.goal.offset
		_check(lane.y != original.y and not r._touch(r.goal),"BONE: change depth to the marked lane")
		if route in ["both","first"]:
			_reach(p,r)
		await _beat(r)
		_check(r.task == TerraRite.Task.AFTER and r.goal.offset == original and r._shapes[0].world_rect(Vector2.ZERO,1).has_point(lane),"BONE: afterglow hits the previous refuge")
		if route in ["both","second"]:
			_reach(p,r)
		else:
			p.global_position = r.global_position+lane
		var hp := p.hp
		await _beat(r)
		_check(_broken(m) == (route == "both") and (p.hp < hp) == (route == "first"),"BONE: only one hit per sequence " + route)
	await _drop(main)

func _test_terra_claws() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["stand","follow","jump","away"]:
		var m := await _fight(main,"dry_riverbed",2)
		var r := m.tactics.rite as TerraRite
		var x := r._shapes[0].offset.x
		await _step(44)
		_check(r._shapes.size() == 2 and r._shapes[0].offset.x > x+47,"CRAB: two jaws actually track the moving gap")
		if route != "stand":
			_reach(p,r)
		await _beat(r)
		_check((p.hp < p.max_hp) == (route == "stand") and r.task == TerraRite.Task.LEAP,"CRAB: missed opening hurts " + route)
		await _beat(r,23)
		if route == "jump":
			Input.action_press("jump")
			await _step(2)
			Input.action_release("jump")
		if route == "away":
			p.global_position.x -= 500
		await _beat(r)
		_check(_broken(m) == (route == "jump") and (p.hp < p.max_hp) == (route in ["stand","follow"]),"CRAB: jump over the sweep " + route)
	await _drop(main)

func _test_terra_gate() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["walk","skip","jump","blocked","still"]:
		var m := await _fight(main,"windcarve_spires",1)
		var r := m.tactics.rite as TerraRite
		var exit := r.global_position+r.goal.offset
		var entry := r.global_position+r.gate.offset
		_check(exit.distance_to(entry) > 99 and r._clear(r.focus,r.goal.offset),"GATE: distinct reachable ends")
		if route == "blocked":
			r.goal.offset = Vector2(-9000,0)
		if route == "jump":
			Input.action_press("jump")
			await _step(4)
			Input.action_release("jump")
		if route == "skip":
			_reach(p,r)
		elif route != "still":
			p.global_position = entry
		await _step(3)
		_check(r.primed == (route == "walk") and (p.global_position == exit) == (route in ["walk","skip"]),"GATE: recheck exit and ground " + route)
		if route == "walk":
			p.global_position = entry
			await _step(4)
			_check(p.global_position == entry,"GATE: no repeated transfer")
			p.global_position = exit
		elif route == "jump":
			p.global_position = exit
		await _beat(r)
		_check(_broken(m) == (route == "walk") and (p.hp < p.max_hp) == (route in ["still","blocked"]),"GATE: only passage earns a counter " + route)
	var giant := await _fight(main,"windcarve_spires",1)
	var cue := giant.tactics.rite as TerraRite
	for dir: Vector2 in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
		var block := Obstacle.new()
		block.size = Vector2(34,34)
		_room(main).world.add_child(block)
		block.global_position = p.global_position+dir*87-block.size*0.5
	cue._set_beat()
	_check(cue.task == TerraRite.Task.LEAP and cue.gate == null and cue.goal == null,"GATE: no overlapping portals when all four paths are blocked")
	await _beat(cue,22)
	Input.action_press("jump")
	await _step(2)
	Input.action_release("jump")
	await _beat(cue)
	_check(_broken(giant),"GATE: the fallback can be countered on the spot")
	await _drop(main)

func _test_terra_cut() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["cross","stop","stay"]:
		var m := await _fight(main,"abandoned_outpost",2)
		var r := m.tactics.rite as TerraRite
		_check(not r.locked and r.goal == null,"FOX: no early lock")
		p.global_position.x -= 100
		await _step(69)
		var mark := r._feet()
		_check(r.locked and r.focus == mark and r._touch(r._shapes[0]),"FOX: delay fixes the shade where the player was")
		if route != "stay":
			_reach(p,r)
		await _beat(r)
		_check(r.task == TerraRite.Task.BACK and r.goal.offset == mark and r._touch(r._shapes[0]) == (route != "stay"),"FOX: reversed second cut")
		if route == "cross":
			_reach(p,r)
		await _beat(r)
		_check(_broken(m) == (route == "cross") and (p.hp < p.max_hp) == (route != "cross"),"FOX: cross twice " + route)
	await _drop(main)

func _test_terra_dial() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["charge","short","greed","stay"]:
		var m := await _fight(main,"eclipse_altar",1)
		var r := m.tactics.rite as TerraRite
		p.skills.set_cooldown("sample",6.0,6.0)
		if route != "stay":
			p.global_position = r.global_position + r.sun.offset
		await _step(15)
		var left := p.skills.cooldown_left("sample")
		_check(is_equal_approx(left,5.75 if route == "stay" else 5.5) and not r.primed,"DIAL: local recovery and partial charge " + route)
		if route == "short":
			_reach(p,r)
		await _step(22)
		if route == "charge":
			_reach(p,r)
		left = p.skills.cooldown_left("sample")
		await _step(12)
		var recovered := left-p.skills.cooldown_left("sample")
		_check(is_equal_approx(recovered,0.4 if route == "greed" else 0.2) and p.skills.cooldown_total("sample") == 6.0,"DIAL: no permanent cooldown change " + route)
		await _beat(r)
		_check(_broken(m) == (route == "charge") and (p.hp < p.max_hp) == (route == "greed"),"DIAL: charge and return to shade " + route)
	await _drop(main)

func _test_terra_record() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for kind: int in [AttackDef.Kind.MELEE,AttackDef.Kind.SHOT,AttackDef.Kind.FIELD]:
		var m := await _fight(main,"mirage_oasis",1)
		var r := m.tactics.rite as TerraRite
		var e := r.echo
		var origin := r._feet()
		p.global_position.x -= 128
		p.facing = -1
		var move := AttackDef.make({"kind":kind,"damage":500,"range":632.0,"radius":Vector2(125,77),"reach":130.0,"box":Rect2(0,0,214,178)})
		p.fx_released.emit(p,AttackDef.make({"kind":AttackDef.Kind.BUFF}))
		_check(e.release == -1,"MIRROR: ignore buffs")
		p.fx_released.emit(p,move)
		var strike := e.strike_area
		p.facing = 1
		p.fx_released.emit(p,AttackDef.make({"damage":1}))
		p.global_position.x += 110
		await _step(109)
		_check(e.trace[0] == origin and e.strike_area == strike and r.def.damage == m.attack.damage and not e.exposed,"MIRROR: first release only and no copied damage")
		var area := strike.world_rect(Vector2.ZERO,1)
		var lengths := [214.0,632.0,250.0]
		_check(area.end.x <= origin.x-128 and area.size.x == lengths[kind] and (strike.shape == HitArea.Shape.ELLIPSE) == (kind == AttackDef.Kind.FIELD),"MIRROR: attack geometry and original facing " + str(kind))
		await _step(57)
		_check(e.exposed and e.foot() == r.global_position+origin-Vector2(128,0) and r._shapes[0] == strike,"MIRROR: stop at release and warn at the actual strike")
		p.global_position = r.global_position+area.get_center()
		await _beat(r)
		_check(p.hp < p.max_hp and not _broken(m),"MIRROR: standing in the replay hurts")
	await _drop(main)

func _test_terra_replay() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["empty","dodge","break","ignore"]:
		var m := await _fight(main,"mirage_oasis",1)
		var r := m.tactics.rite as TerraRite
		var e := r.echo
		var hit := AttackDef.make({"damage":2,"box":Rect2(0,0,220,180)})
		if route in ["break","ignore"]:
			p.fx_released.emit(p,hit)
		e.strike(Hitbox.new(p,hit))
		_check(not e.is_broken() and e not in p.battle.breakables,"REPLAY: no projectile interception before exposure")
		await _step(168)
		e.take_hit(p,1)
		e.strike(Hitbox.new(m,hit))
		e.strike(Hitbox.new(p,AttackDef.make({"kind":AttackDef.Kind.FIELD,"damage":55})))
		_check(not e.is_broken() and e.exposed == (route in ["break","ignore"]) and (e in p.battle.breakables) == e.exposed,"REPLAY: empty record and passive attacks cannot shatter")
		if route == "break":
			e.strike(Hitbox.new(p,hit))
			_check(e not in p.battle.breakables,"REPLAY: a shattered mirror cannot consume another projectile")
		elif route == "dodge":
			p.global_position.x -= 289
		await _beat(r)
		_check(_broken(m) == (route == "break") and (p.hp < p.max_hp) == (route in ["empty","ignore"]),"REPLAY: counter or evade " + route)
		_check(not is_instance_valid(e),"REPLAY: no shard left behind")
	await _drop(main)

func _test_terra_classes() -> void:
	for job: String in ["warrioress","archer","steamwright","sorceress"]:
		Game.new_class = job
		var main := await _spawn_main()
		var p := _player(main)
		var m := await _fight(main,"spacetime_rift",1)
		var r := m.tactics.rite as TerraRite
		Input.action_press("attack")
		await _step(7)
		Input.action_release("attack")
		await _step(56)
		_check(p.class_id == job and r.echo.release >= 0,"FIRST: live release as " + job)
		Input.action_press("move_left")
		await _step(roundi(120*60/p.move_speed))
		Input.action_release("move_left")
		await _beat(r,74)
		Input.action_press("move_right")
		await _step(3)
		Input.action_release("move_right")
		Input.action_press("attack")
		await _step(8)
		Input.action_release("attack")
		await _beat(r)
		_check(_broken(m) and p.hp == p.max_hp,"FIRST: live mirror counter as " + job)
		await _drop(main)

func _test_terra_cleanup() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var before := p.fx_released.get_connections().size()
	for stage in [1,2,3]:
		var m := await _fight(main,"spacetime_rift",stage)
		var r := m.tactics.rite as TerraRite
		if stage == 3:
			_check(r.task == TerraRite.Task.DIAL,"FIRST: final stage opens with the dial")
			p.global_position = r.global_position + r.sun.offset
			await _step(34)
			_reach(p,r)
			await _beat(r)
		if stage >= 2:
			_check(r.task == TerraRite.Task.WARP,"FIRST: gate before the mirror")
			p.global_position = r.global_position+r.gate.offset
			await _beat(r)
		_check(r.task == TerraRite.Task.REPLAY and r._perfect,"FIRST: every stage ends in a replay")
		var e := r.echo
		_check(p.fx_released.get_connections().size() == before+1,"FIRST: a single listener")
		if stage == 2:
			await _step(115)
			_check(p.fx_released.get_connections().size() == before,"FIRST: recording detaches before replay")
		m.cancel_attack()
		m._enter_state(Entity.State.IDLE)
		await _step(4)
		_check(p.fx_released.get_connections().size() == before and not is_instance_valid(e) and m.tactics.rite == null,"FIRST: cancellation removes the mirror and listener")
	await _drop(main)

func _test_terra_phases() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"quicksand_ruins",1,0)
	var r := m.tactics.rite as TerraRite
	_check(r.phase == 1 and m.cast_left() > 2.58,"TERRA: longer warning on normal")
	var clock := r._time
	m.apply_hitstop(0.26)
	m.hp = roundi(m.max_hp * 0.18)
	await _step(9)
	_check(is_equal_approx(r._time,clock) and r.phase == 1,"TERRA: hitstop and burst do not replace a live move")
	m.cancel_attack()
	m._enter_state(Entity.State.IDLE)
	m._cooldown = 0.0
	_check(m.tactics.try_special(p) and m.tactics.boss_phase == 3,"TERRA: skipping a bar bypasses the old special cooldown")
	m.cancel_attack()
	m._enter_state(Entity.State.IDLE)
	m._cooldown = 0.0
	_check(not m.tactics.try_special(p),"TERRA: same stage cannot immediately repeat")
	for stop: String in ["dead","disable","exit"]:
		m = await _fight(main,"spacetime_rift",1,3)
		r = m.tactics.rite
		match stop:
			"dead": m.die()
			"disable": m.ai_enabled = false
			"exit": p.input_locked = true
		await _step(5)
		p.input_locked = false
		_check(not is_instance_valid(r) and m.tactics.rite == null and p.hp == p.max_hp,"TERRA: no leftover pulses on " + stop)
	await _drop(main)

func _test_terra_light() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for id: String in ["quicksand_ruins","bone_sands","dry_riverbed","windcarve_spires","abandoned_outpost","eclipse_altar","mirage_oasis","spacetime_rift"]:
		var m := await _fight(main,id,1)
		var r := m.tactics.rite
		var box := Hitbox.new(m,r.def,r)
		var normal := p.damage_taken(box)
		var base := p.element_resist.duplicate()
		p.element_resist["light"] = 110
		var cool := p.damage_taken(box)
		p.element_resist["light"] = 0
		p.element_resist["dark"] = 110
		var dark := p.damage_taken(box)
		p.element_resist = base
		_check((dark < normal) == (id in ["bone_sands"]),"TERRA: dark resistance matches " + id)
		var light := id == "eclipse_altar"
		_check((cool < normal) == light and not r.def.element_effects,"TERRA: only the knight uses light and no attack adds status effects in " + id)
	await _drop(main)

func _test_terra_rooms() -> void:
	var main := await _spawn()
	var game := _game(main)
	var p := game.player
	p.level = CharacterDB.max_level()
	for region in WorldDB.areas():
		for dungeon in region.dungeons:
			game.cleared[dungeon.id] = 1
	for quest in QuestDB.quests():
		p.quests.done[quest.id] = 1
	var names := ["City Eater","Deadlight","Parched Carapace","Windcarved","Sand Fox","Eclipse Crown","Oasis Phantasm","The First Touch"]
	var ids := ["quicksand_ruins","bone_sands","dry_riverbed","windcarve_spires","abandoned_outpost","eclipse_altar","mirage_oasis","spacetime_rift"]
	var views := {}
	var faces := {}
	for i in ids.size():
		var d := WorldDB.dungeon(ids[i])
		var layout := DungeonLayout.generate(d.room_count,d.grid_size,177+i,d.elite_rooms,d.event_rooms)
		var entered := game.enter_dungeon(d,layout,WorldDB.difficulty(i%4))
		if not entered:
			_check(false,"TERRA: enter " + ids[i])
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
		_check(prep and m.display_name == names[i],"TERRA: identity assigned to the actual boss only in " + ids[i])
		var card := RealmArt.enemy("terra",d.boss,d.id)
		var wall := RealmArt.crop(room.arena.painting.get("wall_art",room.arena.painting))
		var portrait := RealmArt.crop(card)
		if wall != null and portrait != null:
			views[[wall.atlas.resource_path,wall.region]] = true
			faces[[portrait.atlas.resource_path,portrait.region]] = true
		_check(card == m.illustration and wall != null and room.arena._scroll != null and room.arena._floor != null,"TERRA: map, room, wall and tiles agree in " + ids[i])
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
		var cue := m.tactics.rite
		var bar: CastBar = main.get_node("HUD").cast_bar()
		_check(cue is TerraRite and cue.kind == i and cue.phase == 2 and cue.def.damage == m.attack.damage and bar.caster == m,"TERRA: scaled attack and live HUD in " + ids[i])
		if i == 4 and cue is TerraRite:
			await _step(78)
			_reach(p,cue)
			await _beat(cue)
			_check(bar.notice and bar.caster == m,"TERRA: next beat updates the HUD")
			_reach(p,cue)
			await _beat(cue)
			_check(_broken(m) and bar.notice and bar.color == MonsterRite.MINT,"TERRA: show the counter window")
		game.enter_town()
		await _step(3)
	_check(views.size() == 8 and faces.size() == 8,"TERRA: eight different portraits and panoramas")
	_check(not RealmArt.room("terra","normal","spacetime_rift").has("wall_art") and RealmArt.enemy("terra","slime","quicksand_ruins") == RealmArt.enemy("terra","slime"),"TERRA: guards and normal rooms retain regional art")
	await _drop(main)
