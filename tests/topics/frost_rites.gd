extends "res://tests/harness.gd"
## 凛冬首领用真实怪物和攻击时钟。单屏对照只清掉其他怪物和障碍，房间测试再检查地牢与名单。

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
func _beat(r: FrostRite, lead := 0) -> void:
	if not is_instance_valid(r) or r._next >= r._beats.size():
		_check(false,"NORD: expected an active beat")
		return
	await _step(maxi(1,ceili((r._beats[r._next]-r._time)*60.0) + 3 - lead))

func _reach(p: Player, r: FrostRite) -> void:
	p.global_position = r.global_position + r.goal.world_rect(Vector2.ZERO,1).get_center()

func _hit() -> AttackDef:
	return AttackDef.make({"damage":2,"active_from":0.0,"active_to":0.08,"box":Rect2(0,0,538,345),"hitstop":0.0})

func _smash(main: Node2D, player: Player) -> void:
	var hit := _hit()
	hit.area = HitArea.rect(0,-78,538,156)
	Strike.open(_room(main).world,player.arena,player,hit)
	await _step(5)

func _test_frost_wolf() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["brake","late","air","out"]:
		var m := await _fight(main,"frostwhisper_wood",1)
		var r := m.tactics.rite as FrostRite
		var ice := r.sheet
		_check(ice in p.battle.traps and ice.def.environment == "ice" and r.warnings().size() == 2,"WOLF: real slick ice and marker")
		if route == "out":
			p.global_position.x += 618
		elif route == "late":
			await _beat(r,9)
			_reach(p,r)
		else:
			_reach(p,r)
			await _beat(r,19)
			_check(r.primed and r.prompt() == m._cast_skill.display_name,"WOLF: braking changes the live cast")
			if route == "air":
				p.jump()
		await _beat(r)
		_check(_broken(m) == (route == "brake") and (p.hp == p.max_hp) == (route in ["brake","out"]),"WOLF: settle on the snowflake, or evade without a stagger")
		_check(not is_instance_valid(ice),"WOLF: remove the temporary surface")
	await _drop(main)

func _test_frost_mine() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["two","one","miss"]:
		var m := await _fight(main,"everfrost_mine",3)
		var r := m.tactics.rite as FrostRite
		var post := r.pillar
		_check(post in p.battle.breakables and post not in p.battle.obstacles and not post.exposed,"MINE: cover never blocks walking")
		if route != "miss":
			_reach(p,r)
		await _smash(main,p)
		_check(not post.is_broken(),"MINE: blue ice survives attacks")
		await _beat(r)
		_check(r.following() and not is_instance_valid(post) and r.task == FrostRite.Task.COVER,"MINE: second lantern moves shelter before release")
		post = r.pillar
		await _step(22)
		if is_instance_valid(r) and r.goal != null:
			_reach(p,r)
		await _beat(r)
		_check(r.following() and r.pillar == post and post.exposed and post.left == 2,"MINE: same pillar turns gold")
		_check((p.hp < p.max_hp) == (route == "miss"),"MINE: the lantern checks the sheltered side")
		# 没有站在阴影里仍然可以消掉第二次爆发。
		p.global_position = post.foot()-Vector2(132,0)
		await _step(22)
		await _smash(main,p)
		_check(is_instance_valid(post) and post.left == 1 and not _broken(m),"MINE: one hit only chips the last bar")
		if route != "one":
			await _smash(main,p)
		if is_instance_valid(r):
			await _beat(r)
		_check(_broken(m) == (route == "two") and (p.hp == p.max_hp) == (route == "two"),"MINE: two safe beats then two hits")
		_check(not is_instance_valid(post),"MINE: no pillar left after the attack")
	await _drop(main)

func _test_frost_orca() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["lure","stay","early","air"]:
		var m := await _fight(main,"wailing_sea",1)
		var r := m.tactics.rite as FrostRite
		_reach(p,r)
		await _step(48)
		_check(not r.locked and not r.primed,"ORCA: first enter the floe")
		if route == "early":
			p.global_position.x -= 258
		elif route == "air":
			p.jump()
		await _step(28)
		var point := r._shapes[0].offset
		_check(r.locked and r.primed == (route in ["lure","stay"]) and r.goal == null,"ORCA: only grounded bait at lock time counts")
		if route != "stay":
			p.global_position.x += 262
		await _step(10)
		_check(r._shapes[0].offset == point,"ORCA: trapped breach stops following")
		await _beat(r)
		_check(_broken(m) == (route == "lure") and (p.hp < p.max_hp) == (route == "stay"),"ORCA: leave after the lock")
	await _drop(main)

func _test_frost_mirror() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["left","right","idle","front"]:
		var m := await _fight(main,"mirror_lake",1)
		p.global_position.x += 170
		var r := m.tactics.rite as FrostRite
		p.facing = -1 if route == "left" else 1
		var side := p.facing
		if route == "idle":
			await _step(100)
		else:
			p.start_attack(_hit())
			await _step(8)
		_check(r.locked and r.primed == (route != "idle") and r.side == side,"MIRROR: copies a fresh attack and its facing")
		if route in ["left","right"] and r.goal != null:
			_check((r.goal.offset.x-r.focus.x)*side < 0,"MIRROR: safe side is behind the copied attack")
			_reach(p,r)
		await _beat(r)
		_check(_broken(m) == (route in ["left","right"]) and (p.hp == p.max_hp) == _broken(m),"MIRROR: avoid the recorded blade")
	await _drop(main)

func _test_frost_count() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["flank","away","wait"]:
		var m := await _fight(main,"coldiron_keep",1)
		var r := m.tactics.rite as FrostRite
		p.global_position.y += 44
		await _step(14)
		_check(not r.locked and is_equal_approx(r.focus.y,r._feet().y),"COUNT: track the approach")
		await _step(47)
		var line := r.focus
		_check(r.locked and r.goal != null and absf(r.goal.offset.y-line.y) > 80,"COUNT: choose a reachable flank after lock")
		if route == "flank":
			_reach(p,r)
		elif route == "away":
			p.global_position.y -= 140
			p.global_position.x -= 98
		await _step(8)
		_check(r.focus == line,"COUNT: committed lane stays put")
		await _beat(r)
		_check(_broken(m) == (route == "flank") and (p.hp < p.max_hp) == (route == "wait"),"COUNT: a sidestep avoids the lance but only the marked flank counters")
	await _drop(main)

func _test_frost_wing() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["bridge","early","ground","side"]:
		var m := await _fight(main,"ice_rift_gorge",1)
		var r := m.tactics.rite as FrostRite
		if route == "side":
			p.global_position.y += 112
		if route == "early":
			p.jump()
		await _beat(r,19)
		if route in ["bridge","side"]:
			p.jump()
		await _beat(r)
		_check(_broken(m) == (route == "bridge") and (p.hp == p.max_hp) == (route in ["bridge","side"]),"WING: jump the wave on the bridge for a counter, elsewhere for safety")
	await _drop(main)

func _test_frost_bone() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["late","early","field"]:
		var m := await _fight(main,"bonefield",1)
		var r := m.tactics.rite as FrostRite
		var post := r.pillar
		_check(not post.exposed and not r.locked,"BONE: wait for the amber core")
		if route == "early":
			await _smash(main,p)
		await _step(72)
		_check(is_instance_valid(post) and post.exposed and post.left == 1,"BONE: early attacks cannot dislodge the flame")
		if route == "late":
			await _smash(main,p)
		elif route == "field" and is_instance_valid(post):
			var field := _hit()
			field.kind = AttackDef.Kind.FIELD
			post.strike(Hitbox.new(p,field))
			post.strike(Hitbox.new(m,_hit()))
			post.strike(Hitbox.new(p,AttackDef.make({"damage":0})))
			post.take_hit(p,5)
		if is_instance_valid(r):
			await _beat(r)
		_check(_broken(m) == (route == "late") and (p.hp == p.max_hp) == (route == "late"),"BONE: require a direct player swing on the live core")
	await _drop(main)

func _test_frost_aurora() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for stage in [1,2,3]:
		var m := await _fight(main,"aurora_summit",stage)
		var r := m.tactics.rite as FrostRite
		_check(r._beats.size() == stage+1,"AURORA: add one beat per threshold")
		if stage >= 2:
			_check(r.task == FrostRite.Task.BRAKE,"AURORA: control the slide first")
			_reach(p,r)
			await _beat(r)
		if stage == 3:
			_check(r.task == FrostRite.Task.LEAP,"AURORA: broken ice after braking")
			await _beat(r,17)
			p.jump()
			await _beat(r)
			await _step(40)
		_check(r.task == FrostRite.Task.COVER and r.sheet == null,"AURORA: brake surface gone before cover")
		_reach(p,r)
		await _beat(r)
		_check(r.task == FrostRite.Task.BREAK and r.pillar.left == (2 if stage == 3 else 1),"AURORA: shelter becomes a weapon")
		p.facing = 1 if r.pillar.foot().x > p.global_position.x else -1
		await _smash(main,p)
		if stage == 3:
			await _smash(main,p)
		_check(_broken(m) and m.hurt_timer > 2.0 and p.hp == p.max_hp,"AURORA: finish the full sequence for a counter")
	await _drop(main)

func _test_frost_classes() -> void:
	for job: String in ["warrioress","archer","steamwright","sorceress"]:
		Game.new_class = job
		var main := await _spawn_main()
		var p := _player(main)
		var m := await _fight(main,"everfrost_mine",1)
		var r := m.tactics.rite as FrostRite
		_reach(p,r)
		await _beat(r)
		Input.action_press("attack")
		await _step(8)
		Input.action_release("attack")
		await _step(45)
		_check(p.class_id == job and _broken(m),"NORD: a basic attack can chip the ice as " + job)
		m = await _fight(main,"frostwhisper_wood",1)
		r = m.tactics.rite
		var dx := signf(r.goal.offset.x - r.focus.x)
		var key := "move_right" if dx > 0 else "move_left"
		Input.action_press(key)
		await _step(28)
		Input.action_release(key)
		var x := p.global_position.x
		await _step(9)
		_check((p.global_position.x-x)*dx > 12 and not r.primed,"NORD: horizontal momentum continues after release as " + job)
		await _beat(r)
		_check(_broken(m),"NORD: room to brake on the flake as " + job)
		await _drop(main)

func _test_frost_scatter() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"bonefield",1)
	var r := m.tactics.rite as FrostRite
	var guards: Array[Monster] = []
	for i in 5:
		var guard := _spawn_monster(main,"slime",Vector2(645,454))
		guard.arena = m.arena
		guard.ailment_resist = 0
		guards.append(guard)
	guards[1].global_position.x += 425
	guards[2].rank = Monster.Rank.BOSS
	guards[3].team = p.team
	guards[4].super_armor = true
	await _step(77)
	var hit := _hit()
	hit.area = HitArea.rect(0,-52,155,104)
	Strike.open(_room(main).world,p.arena,p,hit)
	await _step(8)
	_check(_broken(m) and guards[0].has_ailment("freeze") and guards[0].hp == guards[0].max_hp,"SHARDS: only freeze the guard, no free damage")
	for i in range(1,guards.size()):
		_check(not guards[i].has_ailment("freeze"),"SHARDS: respect range, boss rank, team and armor")
	await _drop(main)

func _test_frost_edges() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	# 背贴左墙，镜刃的正后方没有空间，应当能改从纵深闪开。
	var m := await _fight(main,"mirror_lake",1)
	var r := m.tactics.rite as FrostRite
	p.global_position.x = p.arena.ground_rect().position.x+60
	p.facing = 1
	p.start_attack(_hit())
	await _step(8)
	_check(r.goal != null and r._clear(r.focus,r.goal.offset) and absf(r.goal.offset.y-r.focus.y) > 85,"EDGE: mirror leaves a reachable depth escape")
	if r.goal != null:
		_reach(p,r)
	await _beat(r)
	_check(_broken(m),"EDGE: escape still counters")
	m = await _fight(main,"bonefield",2)
	r = m.tactics.rite
	await _step(76)
	await _smash(main,p)
	_check(is_instance_valid(r) and r.following() and not r.locked and r.progress() > 0.0,"EDGE: early shatter advances the next warning immediately")
	await _step(25)
	_check(is_instance_valid(r) and not r.pillar.exposed,"EDGE: new core cannot be shattered immediately")
	await _drop(main)

func _test_frost_phases() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"frostwhisper_wood",1,0)
	var r := m.tactics.rite as FrostRite
	_check(r.phase == 1 and m.cast_left() > 2.38,"NORD: longer warning on normal")
	var clock := r._time
	m.apply_hitstop(0.26)
	m.hp = roundi(m.max_hp * 0.18)
	await _step(9)
	_check(is_equal_approx(r._time,clock) and r.phase == 1,"NORD: hitstop and burst do not replace a live move")
	m.cancel_attack()
	m._enter_state(Entity.State.IDLE)
	m._cooldown = 0.0
	_check(m.tactics.try_special(p) and m.tactics.boss_phase == 3,"NORD: skipping a bar bypasses the old special cooldown")
	m.cancel_attack()
	m._enter_state(Entity.State.IDLE)
	m._cooldown = 0.0
	_check(not m.tactics.try_special(p),"NORD: same stage cannot immediately repeat")
	m = await _fight(main,"everfrost_mine",2)
	r = m.tactics.rite
	r.pillar.queue_free()
	await _step(3)
	_check(not is_instance_valid(r) and m.tactics.rite == null,"NORD: losing the prop cancels the attack")
	for stop: String in ["dead","disable","exit"]:
		m = await _fight(main,"aurora_summit",3,3)
		r = m.tactics.rite
		match stop:
			"dead": m.die()
			"disable": m.ai_enabled = false
			"exit": p.input_locked = true
		await _step(5)
		p.input_locked = false
		_check(not is_instance_valid(r) and m.tactics.rite == null and p.hp == p.max_hp,"NORD: no leftover pulses on " + stop)
	await _drop(main)

func _test_frost_ice() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for id: String in ["frostwhisper_wood","everfrost_mine","wailing_sea","mirror_lake","coldiron_keep","ice_rift_gorge","bonefield","aurora_summit"]:
		var m := await _fight(main,id,1)
		var r := m.tactics.rite as FrostRite
		var box := Hitbox.new(m,r.def,r)
		var normal := p.damage_taken(box)
		var base := p.element_resist.duplicate()
		p.element_resist["ice"] = 110
		var cool := p.damage_taken(box)
		p.element_resist = base
		var ice := id not in ["wailing_sea","coldiron_keep"]
		_check((cool < normal) == ice and not r.def.element_effects,"NORD: ice resistance reduces only the matching hits without added freeze in " + id)
	await _drop(main)

func _test_frost_rooms() -> void:
	var main := await _spawn()
	var game := _game(main)
	var p := game.player
	p.level = CharacterDB.max_level()
	for region in WorldDB.areas():
		for dungeon in region.dungeons:
			game.cleared[dungeon.id] = 1
	for quest in QuestDB.quests():
		p.quests.done[quest.id] = 1
	var names := ["Winterfang","Old Foreman","Icebreaker","Myriad Mirrors","Headless Count","Frostwing","Bone Mother","Aurora Sovereign"]
	var ids := ["frostwhisper_wood","everfrost_mine","wailing_sea","mirror_lake","coldiron_keep","ice_rift_gorge","bonefield","aurora_summit"]
	var views := {}
	var faces := {}
	for i in ids.size():
		var d := WorldDB.dungeon(ids[i])
		var layout := DungeonLayout.generate(d.room_count,d.grid_size,174+i,d.elite_rooms,d.event_rooms)
		var entered := game.enter_dungeon(d,layout,WorldDB.difficulty(i%4))
		if not entered:
			_check(false,"NORD: enter " + ids[i])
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
		_check(prep and m.display_name == names[i],"NORD: identity assigned to the actual boss only in " + ids[i])
		var card := RealmArt.enemy("nordheim",d.boss,d.id)
		var wall := RealmArt.crop(room.arena.painting.get("wall_art",{}))
		var portrait := RealmArt.crop(card)
		if wall != null and portrait != null:
			views[[wall.atlas.resource_path,wall.region]] = true
			faces[[portrait.atlas.resource_path,portrait.region]] = true
		_check(card == m.illustration and wall != null and room.arena._scroll != null and room.arena._floor != null,"NORD: map, room, wall and tiles agree in " + ids[i])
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
		var cue := m.tactics.rite as FrostRite
		var bar: CastBar = main.get_node("HUD").cast_bar()
		_check(is_instance_valid(cue) and cue.kind == i and cue.phase == 2 and cue.def.damage == m.attack.damage and bar.caster == m,"NORD: scaled attack and live HUD in " + ids[i])
		if i == 0 and cue != null:
			_reach(p,cue)
			await _beat(cue)
			_check(bar.notice and bar.caster == m,"NORD: next beat updates the HUD")
			_reach(p,cue)
			await _beat(cue)
			_check(_broken(m) and bar.notice and bar.color == MonsterRite.MINT,"NORD: show the counter window")
		game.enter_town()
		await _step(3)
	_check(views.size() == 8 and faces.size() == 8,"NORD: eight different portraits and panoramas")
	_check(not RealmArt.room("nordheim","normal","aurora_summit").has("wall_art") and RealmArt.enemy("nordheim","slime","frostwhisper_wood") == RealmArt.enemy("nordheim","slime"),"NORD: guards and normal rooms retain regional art")
	await _drop(main)
