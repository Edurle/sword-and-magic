extends "res://tests/harness.gd"
## 苍穹首领用真实怪物和攻击时钟。单屏对照只清掉其他怪物和障碍，房间测试再检查地牢与名单。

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
		_check(false,"SKY: expected an active beat")
		return
	await _step(maxi(1,ceili((r._beats[r._next]-r._time)*60.0) + 3 - lead))

func _reach(p: Player, r: SkyRite) -> void:
	p.global_position = r.global_position + r.goal.world_rect(Vector2.ZERO,1).get_center()

func _test_sky_chain() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"chainway",2)
	var r := m.tactics.rite as SkyRite
	_check(r.task == SkyRite.Task.RUN and r.warnings().size() == 2 and m.has_super_armor(),"HOOK: the chain and anchor are both telegraphed")
	var a := r.current
	_reach(p,r)
	await _step(3)
	p.global_position += Vector2(98,0)
	await _beat(r)
	_check(not is_instance_valid(a) and r.current.flow.x < 0 and p.hp == p.max_hp,"HOOK: crossing is enough and the second chain reverses the draft")
	_reach(p,r)
	await _beat(r)
	_check(_broken(m) and m.hurt_timer > 2,"HOOK: two anchors earn the full opening")
	m = await _fight(main,"chainway",3)
	r = m.tactics.rite
	await _beat(r)
	var hurt := p.hp
	await _beat(r)
	_check(hurt < p.max_hp and p.hp == hurt and r.task == SkyRite.Task.CROSS,"HOOK: one hit per sequence and a final lane switch")
	_reach(p,r)
	await _beat(r)
	_check(not _broken(m),"HOOK: one success cannot erase a miss")
	await _drop(main)

func _test_sky_bell() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"echo_gorge",3)
	var r := m.tactics.rite as BellKeeper
	var home := p.global_position
	await _beat(r,35)
	p.global_position.x += 238
	await _beat(r)
	await _beat(r)
	_check(is_instance_valid(r.draft) and r.draft.flow.x < 0 and r.prompt() == "Tailwind · Leap into the eye","BELL: missed lock opens a return current after the echo")
	var wind := r.draft
	await _beat(r,28)
	Input.action_press("jump")
	Input.action_press("move_left")
	await _step(22)
	Input.action_release("jump")
	Input.action_release("move_left")
	_check(p.height > 44 and p.global_position.distance_to(home) < 92,"BELL: the jump can ride the draft back to the center")
	await _beat(r)
	_check(_broken(m) and m.hurt_timer < BellKeeper.STAGGER and not is_instance_valid(wind) and p.hp == p.max_hp,"BELL: an airborne return gives a shorter opening and clears the draft")
	m = await _fight(main,"echo_gorge",3)
	r = m.tactics.rite
	await _beat(r)
	await _beat(r)
	await _beat(r,23)
	p.jump()
	await _beat(r)
	_check(not _broken(m),"BELL: jumping in place after tanking the hammer does not count as returning")
	await _drop(main)

func _test_sky_talon() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"birdfolk_ruins",1)
	var r := m.tactics.rite as SkyRite
	_reach(p,r)
	await _step(7)
	_check(not r.primed and not r.lifted,"TALON: a grounded arrival cannot take the feather")
	p.global_position = r.global_position+r.vent.offset
	await _step(12)
	_check(r.lifted and p.height > SkyRite.HIGH and p.height < 142,"TALON: the vent launches a low arc")
	_reach(p,r)
	await _step(3)
	_check(r.primed and r.notice_color() == MonsterRite.MINT,"TALON: airborne interception latches")
	await _beat(r)
	_check(_broken(m) and not p.is_airborne(),"TALON: no need to stay airborne")
	m = await _fight(main,"birdfolk_ruins",1)
	r = m.tactics.rite
	await _beat(r,20)
	p.jump()
	await _beat(r)
	_check(not _broken(m) and p.hp == p.max_hp,"TALON: a normal jump can dodge without taking the feather")
	await _drop(main)

func _test_sky_mine() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"floating_mine",2)
	var r := m.tactics.rite as SkyRite
	_reach(p,r)
	await _beat(r,29)
	_check(not r.lifted and not p.is_airborne(),"MINE: wait for the shock before lifting")
	await _beat(r)
	_check(p.height > SkyRite.HIGH and r.task == SkyRite.Task.LAND and p.hp == p.max_hp,"MINE: the updraft carries the player above the shock")
	_reach(p,r)
	await _beat(r)
	_check(_broken(m),"MINE: touch down on the crystal")
	m = await _fight(main,"floating_mine",2)
	r = m.tactics.rite
	_reach(p,r)
	await _beat(r)
	_reach(p,r)
	await _beat(r,20)
	p.jump()
	await _beat(r)
	_check(not _broken(m),"MINE: airborne feet cannot close the second beat")
	await _drop(main)

func _test_sky_ewer() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"skyfall",3)
	var r := m.tactics.rite as SkyRite
	var draft := r.current
	p.state = Entity.State.MOVE
	p.velocity = Vector2(300,31)
	var walk := p.battle.floor_velocity(p,0.016)
	p.velocity.x = -300
	var back := p.battle.floor_velocity(p,0.016)
	_check(walk.x > 160 and walk.x < 250 and walk.y == 31 and back.x < -360,"EWER: walk upstream more slowly and faster downstream without changing depth")
	p.state = Entity.State.ATTACK
	_check(p.battle.floor_velocity(p,0.016) == p.velocity,"EWER: skill travel is unchanged")
	p.state = Entity.State.IDLE
	p.velocity = Vector2.ZERO
	_reach(p,r)
	await _beat(r)
	_check(not is_instance_valid(draft) and r.task == SkyRite.Task.CROSS and absf(r.current.flow.y) > 0.9,"EWER: depth current replaces the headwind")
	_reach(p,r)
	await _beat(r)
	_check(r.task == SkyRite.Task.RUN,"EWER: ride the outflow after crossing")
	_reach(p,r)
	await _beat(r)
	_check(_broken(m) and p.hp == p.max_hp,"EWER: three changes of course")
	await _drop(main)

func _test_sky_garden() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"cloud_garden",1)
	var r := m.tactics.rite as SkyRite
	_reach(p,r)
	await _beat(r,44)
	_check(not r.locked and not r.primed,"GARDEN: the wall waits for the seed")
	await _step(17)
	_check(r.locked and r.primed and not _broken(m),"GARDEN: the reflected seed flies back before staggering")
	p.global_position.x -= 163
	await _beat(r)
	_check(_broken(m) and p.hp == p.max_hp,"GARDEN: free to leave once reflected")
	m = await _fight(main,"cloud_garden",1)
	r = m.tactics.rite
	await _beat(r,23)
	_reach(p,r)
	await _beat(r)
	_check(not _broken(m) and p.hp < p.max_hp,"GARDEN: late entry takes the seed blast")
	m = await _fight(main,"cloud_garden",1)
	r = m.tactics.rite
	_reach(p,r)
	await _beat(r,51)
	p.jump()
	await _beat(r,18)
	_check(r.locked and not r.primed,"GARDEN: jumping over the pressure plate cannot raise the wall")
	m = await _fight(main,"cloud_garden",2)
	r = m.tactics.rite
	_reach(p,r)
	await _beat(r)
	_check(r.task == SkyRite.Task.DIVE and r.prompt() == "Bait the seed onto the flower","GARDEN: the second stage adds a flower bait")
	await _drop(main)

func _test_sky_eye() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for stage in [1,2,3]:
		var m := await _fight(main,"storm_eye",stage)
		var r := m.tactics.rite as SkyRite
		_check(r._beats.size() == stage,"EYE: additional beats on each bar")
		if stage == 3:
			_check(r.task == SkyRite.Task.RUN,"EYE: approach the anchor")
			_reach(p,r)
			await _beat(r)
		if stage >= 2:
			_check(r.task == SkyRite.Task.CHASE,"EYE: pursue the feather")
			_reach(p,r)
			p.jump()
			await _beat(r)
		_check(r.task == SkyRite.Task.WALL,"EYE: always ends in reflection")
		_reach(p,r)
		await _beat(r)
		_check(_broken(m) and p.hp == p.max_hp,"EYE: complete the whole pattern")
	await _drop(main)

func _test_sky_eagle() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for action: String in ["bait","stay","dodge"]:
		var m := await _fight(main,"sunset_terrace",1)
		var r := m.tactics.rite as SkyRite
		if action != "dodge":
			_reach(p,r)
		await _step(84)
		var pos := p.global_position
		_check(r.locked and r.primed == (action != "dodge") and r.global_position+r.warnings()[0].offset == pos,"EAGLE: dive locks at the feet and samples the sun")
		if action != "stay":
			p.global_position.x -= 253
		await _beat(r)
		_check(_broken(m) == (action == "bait") and (p.hp < p.max_hp) == (action == "stay"),"EAGLE: a lure must be followed by an escape " + action)
	await _drop(main)

func _test_sky_classes() -> void:
	for job: String in ["warrioress","archer","steamwright","sorceress"]:
		Game.new_class = job
		var main := await _spawn_main()
		var p := _player(main)
		var m := await _fight(main,"birdfolk_ruins",1)
		var r := m.tactics.rite as SkyRite
		var dir := r.goal.offset-r.focus
		var action := "move_right" if dir.x > 0 else "move_left"
		if dir.y != 0:
			action = "move_down" if dir.y > 0 else "move_up"
		Input.action_press(action)
		await _step(roundi(dir.length()*60/p.move_speed))
		Input.action_release(action)
		_check(p.class_id == job and r.primed and r.lifted,"SKY: catch the feather with movement alone as " + job)
		await _beat(r)
		_check(_broken(m),"SKY: no special air attack required as " + job)
		await _drop(main)

func _test_sky_edges() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"chainway",1)
	m.cancel_attack()
	m._enter_state(Entity.State.IDLE)
	m._cooldown = 0.0
	m.tactics.rite_ready = 0.0
	p.global_position.x = p.arena.ground_rect().position.x+66
	m.global_position.x = p.global_position.x-8
	_check(m.tactics.try_special(p),"SKY: start next to the wall")
	var r := m.tactics.rite as SkyRite
	_check(r.goal.offset.x > r.focus.x and r._clear(r.focus,r.goal.offset),"SKY: choose the open side of the wall")
	var a := r.current
	p.state = Entity.State.MOVE
	p.velocity = Vector2(309,0)
	p.global_position.y += 78
	_check(p.battle.floor_velocity(p,0.016) == p.velocity,"SKY: wind is limited to the marked lane")
	p.global_position.y -= 78
	m.cancel_attack()
	_check(a.is_queued_for_deletion() and p.battle.floor_velocity(p,0.016) == p.velocity,"SKY: no movement bonus on the cancellation frame")
	await _drop(main)

func _test_sky_phases() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"chainway",1,0)
	var r := m.tactics.rite as SkyRite
	_check(r.phase == 1 and m.cast_left() > 2.0,"SKY: longer warning on normal")
	var clock := r._time
	m.apply_hitstop(0.26)
	m.hp = roundi(m.max_hp * 0.18)
	await _step(9)
	_check(is_equal_approx(r._time,clock) and r.phase == 1,"SKY: hitstop and burst do not replace a live move")
	m.cancel_attack()
	m._enter_state(Entity.State.IDLE)
	m._cooldown = 0.0
	_check(m.tactics.try_special(p) and m.tactics.boss_phase == 3,"SKY: skipping a bar bypasses the old special cooldown")
	m.cancel_attack()
	m._enter_state(Entity.State.IDLE)
	m._cooldown = 0.0
	_check(not m.tactics.try_special(p),"SKY: same stage cannot immediately repeat")
	for stop: String in ["dead","disable","exit"]:
		m = await _fight(main,"storm_eye",3,3)
		r = m.tactics.rite
		match stop:
			"dead": m.die()
			"disable": m.ai_enabled = false
			"exit": p.input_locked = true
		await _step(5)
		p.input_locked = false
		_check(not is_instance_valid(r) and m.tactics.rite == null and p.hp == p.max_hp,"SKY: no leftover pulses on " + stop)
	await _drop(main)

func _test_sky_fire() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for id: String in ["chainway","echo_gorge","birdfolk_ruins","floating_mine","skyfall","cloud_garden","storm_eye","sunset_terrace"]:
		var m := await _fight(main,id,1)
		var r := m.tactics.rite
		var box := Hitbox.new(m,r.def,r)
		var normal := p.damage_taken(box)
		var base := p.element_resist.duplicate()
		p.element_resist["fire"] = 110
		var cool := p.damage_taken(box)
		p.element_resist = base
		var fire := id == "sunset_terrace"
		_check((cool < normal) == fire and not r.def.element_effects,"SKY: only the eagle uses fire and no attack adds burn in " + id)
	await _drop(main)

func _test_sky_rooms() -> void:
	var main := await _spawn()
	var game := _game(main)
	var p := game.player
	p.level = CharacterDB.max_level()
	for region in WorldDB.areas():
		for dungeon in region.dungeons:
			game.cleared[dungeon.id] = 1
	for quest in QuestDB.quests():
		p.quests.done[quest.id] = 1
	var names := ["Captain Hookhand","The Bell Keeper","Sky Talon","The Hanged Miner","The Pourer","Cloudbrocade","Storm Axis","Sunset Plume"]
	var ids := ["chainway","echo_gorge","birdfolk_ruins","floating_mine","skyfall","cloud_garden","storm_eye","sunset_terrace"]
	var views := {}
	_check(RealmArt.crop(RealmArt.find("artifacts_zephyr","wind_mirror")) != null,"SKY: wind mirror uses an independent atlas region")
	var faces := {}
	for i in ids.size():
		var d := WorldDB.dungeon(ids[i])
		var layout := DungeonLayout.generate(d.room_count,d.grid_size,175+i,d.elite_rooms,d.event_rooms)
		var entered := game.enter_dungeon(d,layout,WorldDB.difficulty(i%4))
		if not entered:
			_check(false,"SKY: enter " + ids[i])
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
		_check(prep and m.display_name == names[i],"SKY: identity assigned to the actual boss only in " + ids[i])
		var card := RealmArt.enemy("zephyr",d.boss,d.id)
		var wall := RealmArt.crop(room.arena.painting.get("wall_art",room.arena.painting))
		var portrait := RealmArt.crop(card)
		if wall != null and portrait != null:
			views[[wall.atlas.resource_path,wall.region]] = true
			faces[[portrait.atlas.resource_path,portrait.region]] = true
		_check(card == m.illustration and wall != null and room.arena._scroll != null and room.arena._floor != null,"SKY: map, room, wall and tiles agree in " + ids[i])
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
		_check(((cue is BellKeeper and i == 1 and cue.phase == 2) or (cue is SkyRite and cue.kind == SkyRite.TRIALS.get(ids[i],-1) and cue.phase == 2)) and cue.def.damage == m.attack.damage and bar.caster == m,"SKY: scaled attack and live HUD in " + ids[i])
		if i == 0 and cue is SkyRite:
			_reach(p,cue)
			await _beat(cue)
			_check(bar.notice and bar.caster == m,"SKY: next beat updates the HUD")
			_reach(p,cue)
			await _beat(cue)
			_check(_broken(m) and bar.notice and bar.color == MonsterRite.MINT,"SKY: show the counter window")
		game.enter_town()
		await _step(3)
	_check(views.size() == 8 and faces.size() == 8,"SKY: eight different portraits and panoramas")
	_check(not RealmArt.room("zephyr","normal","storm_eye").has("wall_art") and RealmArt.enemy("zephyr","slime","chainway") == RealmArt.enemy("zephyr","slime"),"SKY: guards and normal rooms retain regional art")
	await _drop(main)
