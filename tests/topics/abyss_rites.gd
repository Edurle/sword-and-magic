extends "res://tests/harness.gd"
## 深渊首领用真实怪物和攻击时钟。单屏对照只清掉其他怪物和障碍，房间测试再检查地牢与名单。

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
		_check(false,"ABYSS: expected an active beat")
		return
	await _step(maxi(1,ceili((r._beats[r._next]-r._time)*60.0) + 3 - lead))

func _reach(p: Player, r: AbyssRite) -> void:
	p.global_position = r.global_position + r.goal.world_rect(Vector2.ZERO,1).get_center()


func _smash(main: Node2D, p: Player, r: AbyssRite) -> void:
	var hit := AttackDef.make({"damage":2,"active_from":0.0,"active_to":0.08,"box":Rect2(0,0,360,255),"hitstop":0.0})
	hit.area = HitArea.rect(0,-78,360,156)
	p.facing = 1 if r.goal.offset.x > r._feet().x else -1
	Strike.open(_room(main).world,p.arena,p,hit)
	await _step(6)

func _test_abyss_gaze() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["turn","glance","back","leave"]:
		var m := await _fight(main,"sunken_crypt",1)
		var r := m.tactics.rite as AbyssRite
		_check(m.has_super_armor() and r.task == AbyssRite.Task.GAZE,"GAZE: armored eye")
		p.facing = -1
		await _step(10 if route == "glance" else 22)
		_check(r.primed == (route != "glance"),"GAZE: hold your back to the eye")
		if route != "back":
			p.facing = 1
		if route == "leave":
			p.global_position.x += 589
		await _beat(r)
		_check(_broken(m) == (route == "turn") and (p.hp < p.max_hp) == (route in ["back","glance"]),"GAZE: turn back inside the field " + route)
	await _drop(main)

func _test_abyss_acid() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"acid_river",3)
	var r := m.tactics.rite as AbyssRite
	var origin := p.global_position
	_reach(p,r)
	await _beat(r)
	_check(r._pools.size() == 1 and r._tainted(origin-r.global_position) and not r._tainted(r.goal.offset),"RIVER: previous pool remains dangerous but the next stone is accessible")
	_reach(p,r)
	await _beat(r)
	_check(r._pools.size() == 2 and r.warnings().size() >= 4 and r._clear(r.focus,r.goal.offset) and not r._tainted(r.goal.offset),"RIVER: three distinct pools are visible")
	_reach(p,r)
	await _beat(r)
	_check(_broken(m) and p.hp == p.max_hp and is_equal_approx(m.tactics.break_span,2.2),"RIVER: three clean steps work without corruption")
	m = await _fight(main,"acid_river",3)
	r = m.tactics.rite
	origin = p.global_position
	_reach(p,r)
	await _beat(r)
	p.global_position = origin
	await _beat(r)
	var remaining := p.hp
	_check(remaining < p.max_hp and not r._perfect,"RIVER: the old pool pulses again")
	await _beat(r)
	_check(p.hp == remaining and not _broken(m),"RIVER: all pools share one victim record")
	m = await _fight(main,"acid_river",3)
	_beat_cancel(m)
	p.global_position.x = p._clamp_x(p.arena.ground_rect().position.x,p.global_position.y)
	var box := _spawn_breakable(main,"crate",p.global_position+Vector2(156,0))
	m.tactics.rite_ready = 0
	_check(m.tactics.try_special(p),"RIVER: cast against the edge")
	r = m.tactics.rite
	_check(box.def.blocking and absf(r.goal.offset.y-r.focus.y) > 90.0 and r._clear(r.focus,r.goal.offset),"RIVER: choose a free lane when a crate blocks the horizontal exit")
	for i in 3:
		_check(not r._tainted(r.goal.offset) and r._clear(r.focus,r.goal.offset),"RIVER: reachable stone in a narrow corner")
		_reach(p,r)
		await _beat(r)
	_check(_broken(m),"RIVER: no unavoidable damage from stacked pools")
	await _drop(main)

func _test_abyss_price() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var strikes: Array[int] = []
	p.hit_taken.connect(func(_victim: Entity, _owner: Entity, h: Hitbox) -> void: strikes.append(h.def.damage))
	for level in 3:
		for take in [false,true]:
			var m := await _fight(main,"acid_river",1)
			var r := m.tactics.rite as AbyssRite
			strikes.clear()
			var power := m.attack.damage
			var start := p.global_position
			_check(r.offer != null and not r._touch(r.offer),"DEBT: optional side detour")
			if level > 0:
				p.global_position = r.global_position+r.offer.offset
				await _step(24*level)
			_check(r.debt == level and (r.offer == null) == (level == 2),"DEBT: pay only for a full step with a two stack cap")
			if take:
				p.global_position = start
			else:
				_reach(p,r)
			await _beat(r)
			if take:
				_check(strikes == [roundi(power*(1.0+0.25*level))] and m.attack.damage == power and p.hp < p.max_hp,"DEBT: one pulse scales without rewriting base damage")
			else:
				_check(_broken(m) and is_equal_approx(m.tactics.break_span,2.2+0.60*level),"DEBT: the opening grows by 0.6 seconds per stack")
	await _drop(main)

func _test_abyss_hunt() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for lead in [true,false]:
		var m := await _fight(main,"fungal_wood",1)
		var r := m.tactics.rite as AbyssRite
		var start := p.global_position
		await _step(46)
		_reach(p,r)
		await _step(23)
		_check(r.warnings()[0].offset == r.focus,"HUNT: shadow is behind the current footprint")
		if not lead:
			p.global_position = start
		await _step(26)
		_check(r.warnings()[0].offset == r.goal.offset,"HUNT: the shadow really visits the lure")
		p.global_position = start
		await _step(25)
		_check(r.locked and r.primed == lead,"HUNT: the delayed point at lock matters")
		await _beat(r)
		_check(_broken(m) == lead and (p.hp == p.max_hp) == lead,"HUNT: leave the locked shadow behind")
	await _drop(main)

func _test_abyss_prism() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"stalactite_caves",3)
	var r := m.tactics.rite as AbyssRite
	var crystal := r.seal
	await _smash(main,p,r)
	_check(is_instance_valid(crystal) and crystal.left == 1 and not crystal.exposed and not crystal.def.blocking,"PRISM: the closed crystal is protected and does not block travel")
	await _step(44)
	_check(is_instance_valid(crystal) and crystal.exposed,"PRISM: gold opens the crystal")
	if is_instance_valid(crystal):
		await _smash(main,p,r)
	_check(not is_instance_valid(crystal) and r.following() and r.task == AbyssRite.Task.GAZE and r.progress() > 0.0,"PRISM: the break starts the next warning immediately")
	p.facing = -1
	await _step(24)
	p.facing = 1
	await _beat(r)
	await _step(56)
	_check(r.seal != null and r.seal.exposed and r.seal.left == 2,"PRISM: the final prism needs two hits")
	await _smash(main,p,r)
	_check(is_instance_valid(r) and r.seal != null and r.seal.left == 1,"PRISM: one real strike counts once")
	if is_instance_valid(r):
		await _smash(main,p,r)
	_check(_broken(m) and p.hp == p.max_hp,"PRISM: all three beats counter")
	await _drop(main)

func _test_abyss_soul() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["home","stay","late","outside"]:
		var m := await _fight(main,"witch_lab",1)
		var r := m.tactics.rite as AbyssRite
		var start := r.soul()
		await _step(32)
		_check(not r.primed and start.distance_to(r.soul()) > 47.0,"SOUL: first separate from the body")
		await _step(41)
		if route in ["home","stay"]:
			p.global_position = r.global_position+r.soul()
			await _step(5)
			_check(r.primed and r.prompt() == "Carry your soul home","SOUL: catch the moving soul")
		if route == "home":
			_reach(p,r)
		if route == "outside":
			p.global_position.x += 614
		await _beat(r)
		_check(_broken(m) == (route == "home") and (p.hp < p.max_hp) == (route in ["stay","late"]),"SOUL: recover and return or evade " + route)
	await _drop(main)

func _test_abyss_leap() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["walk","jump","late"]:
		var m := await _fight(main,"magma_fissure",1)
		var r := m.tactics.rite as AbyssRite
		if route == "jump":
			Input.action_press("jump")
		var dir := r.goal.offset-r.focus
		var action := "move_right" if dir.x > 0 else "move_left"
		if dir.y != 0:
			action = "move_down" if dir.y > 0 else "move_up"
		Input.action_press(action)
		await _step(roundi(dir.length()*60.0/p.move_speed))
		Input.action_release(action)
		Input.action_release("jump")
		_check(r.primed == (route == "jump"),"FISSURE: only crossing above the flame counts")
		await _beat(r,22)
		if route == "late":
			p.jump()
		await _beat(r)
		_check(_broken(m) == (route == "jump") and (p.hp < p.max_hp) == (route == "walk"),"FISSURE: jump across and land or jump to dodge " + route)
	await _drop(main)

func _test_abyss_listen() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for route: String in ["quiet","step","attack"]:
		var m := await _fight(main,"blind_mine",1)
		var r := m.tactics.rite as AbyssRite
		await _step(78)
		var spot := r.warnings()[0].offset
		p.global_position.x += 247
		await _step(44)
		_check(r.locked and r.primed and r.warnings()[0].offset == spot,"LISTEN: slip away while the mole is underground")
		if route == "step":
			p.global_position.x -= 16
		if route == "attack":
			Input.action_press("attack")
		await _step(4)
		Input.action_release("attack")
		_check((r.warnings()[0].offset == spot) == (route == "quiet"),"LISTEN: late steps and attacks draw the strike")
		await _beat(r)
		_check(_broken(m) == (route == "quiet") and (p.hp < p.max_hp) == (route != "quiet"),"LISTEN: remain quiet to counter " + route)
	await _drop(main)

func _test_abyss_prison() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for stage in [1,2,3]:
		var m := await _fight(main,"ancient_ruins",stage)
		var r := m.tactics.rite as AbyssRite
		_check(r._beats.size() == stage,"PRISON: stronger patterns each bar")
		var start := p.global_position
		if stage == 3:
			_check(r.task == AbyssRite.Task.SOUL,"PRISON: take back the soul first")
			await _step(72)
			p.global_position = r.global_position+r.soul()
			await _step(6)
			p.global_position = start
			await _beat(r)
		if stage >= 2:
			_check(r.task == AbyssRite.Task.HUNT,"PRISON: lure the shadow")
			_reach(p,r)
			await _step(92)
			p.global_position = start
			await _beat(r)
		_check(r.task == AbyssRite.Task.LOCK and r.seal != null and r.seal.prison,"PRISON: the lock always ends the sequence")
		await _step(77)
		await _smash(main,p,r)
		_check(r.primed and r.prompt() == "Step into the breach","PRISON: direct hit opens the gate")
		if stage != 1:
			_reach(p,r)
		await _beat(r)
		_check(_broken(m) == (stage != 1) and (p.hp < p.max_hp) == (stage == 1),"PRISON: step into the opened lock")
	await _drop(main)

func _test_abyss_classes() -> void:
	for job: String in ["warrioress","archer","steamwright","sorceress"]:
		Game.new_class = job
		var main := await _spawn_main()
		var p := _player(main)
		var m := await _fight(main,"ancient_ruins",1)
		var r := m.tactics.rite as AbyssRite
		await _step(76)
		Input.action_press("attack")
		await _step(7)
		Input.action_release("attack")
		await _step(44)
		_check(p.class_id == job and r.primed,"PRISON: basic attack can break the lock as "+job)
		var delta := r.goal.offset.x-r._feet().x
		var key := "move_right" if delta > 0 else "move_left"
		Input.action_press(key)
		await _step(maxi(1,roundi(absf(delta)*60/p.move_speed)))
		Input.action_release(key)
		await _beat(r)
		_check(_broken(m),"PRISON: reach the open gate as "+job)
		await _drop(main)

func _test_abyss_cleanup() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"ancient_ruins",1)
	var r := m.tactics.rite as AbyssRite
	var gate := r.seal
	var start := p.global_position
	var mark := r.global_position+r.offer.offset
	p.global_position = mark
	await _step(15)
	p.global_position = start
	await _step(3)
	p.global_position = mark
	await _step(15)
	_check(r.debt == 0 and r.charge > 0,"DEBT: interrupted contact cannot bank a partial stack")
	await _step(12)
	_check(r.debt == 1,"DEBT: uninterrupted contact pays")
	_beat_cancel(m)
	await _step(3)
	_check(not is_instance_valid(r) and not is_instance_valid(gate),"PRISON: no orphaned locks")
	m.tactics.rite_ready = 0
	_check(m.tactics.try_special(p),"PRISON: reopen after cancellation")
	r = m.tactics.rite
	_check(r.debt == 0,"DEBT: start the next cast clean")
	await _step(75)
	var field := AttackDef.make({"damage":10,"active_from":0.0,"active_to":0.1})
	field.kind = AttackDef.Kind.FIELD
	r.seal.strike(Hitbox.new(p,field))
	r.seal.take_hit(m,10)
	_check(not r.seal.is_broken(),"PRISON: no field or environmental auto-break")
	await _drop(main)

func _beat_cancel(m: Monster) -> void:
	m.cancel_attack()
	m._enter_state(Entity.State.IDLE)
	m._cooldown = 0.0

func _test_abyss_phases() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var m := await _fight(main,"sunken_crypt",1,0)
	var r := m.tactics.rite as AbyssRite
	_check(r.phase == 1 and m.cast_left() > 2.59,"ABYSS: longer warning on normal")
	var clock := r._time
	m.apply_hitstop(0.26)
	m.hp = roundi(m.max_hp * 0.18)
	await _step(9)
	_check(is_equal_approx(r._time,clock) and r.phase == 1,"ABYSS: hitstop and burst do not replace a live move")
	_beat_cancel(m)
	_check(m.tactics.try_special(p) and m.tactics.boss_phase == 3,"ABYSS: skipping a bar bypasses the old special cooldown")
	_beat_cancel(m)
	_check(not m.tactics.try_special(p),"ABYSS: same stage cannot immediately repeat")
	for stop: String in ["dead","disable","exit"]:
		m = await _fight(main,"ancient_ruins",3,3)
		r = m.tactics.rite
		match stop:
			"dead": m.die()
			"disable": m.ai_enabled = false
			"exit": p.input_locked = true
		await _step(5)
		p.input_locked = false
		_check(not is_instance_valid(r) and m.tactics.rite == null and p.hp == p.max_hp,"ABYSS: no leftover pulses on " + stop)
	await _drop(main)

func _test_abyss_fire() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	for id: String in ["sunken_crypt","acid_river","fungal_wood","stalactite_caves","witch_lab","magma_fissure","blind_mine","ancient_ruins"]:
		var m := await _fight(main,id,1)
		var r := m.tactics.rite
		var box := Hitbox.new(m,r.def,r)
		var normal := p.damage_taken(box)
		var base := p.element_resist.duplicate()
		p.element_resist["fire"] = 110
		var cool := p.damage_taken(box)
		p.element_resist["fire"] = 0
		p.element_resist["dark"] = 110
		var dark := p.damage_taken(box)
		p.element_resist = base
		_check((dark < normal) == (id in ["sunken_crypt","witch_lab","ancient_ruins"]),"ABYSS: dark resistance matches " + id)
		var fire := id == "magma_fissure"
		_check((cool < normal) == fire and not r.def.element_effects,"ABYSS: only the newt uses fire and no attack adds burn in " + id)
	await _drop(main)

func _test_abyss_rooms() -> void:
	var main := await _spawn()
	var game := _game(main)
	var p := game.player
	p.level = CharacterDB.max_level()
	for region in WorldDB.areas():
		for dungeon in region.dungeons:
			game.cleared[dungeon.id] = 1
	for quest in QuestDB.quests():
		p.quests.done[quest.id] = 1
	var names := ["Casket Sentinel","Caustic Scale","Whitethroat","Prismback","The Celebrant","Cindertail","Deep Listener","The Stitcher"]
	var ids := ["sunken_crypt","acid_river","fungal_wood","stalactite_caves","witch_lab","magma_fissure","blind_mine","ancient_ruins"]
	var views := {}
	var faces := {}
	for i in ids.size():
		var d := WorldDB.dungeon(ids[i])
		var layout := DungeonLayout.generate(d.room_count,d.grid_size,176+i,d.elite_rooms,d.event_rooms)
		var entered := game.enter_dungeon(d,layout,WorldDB.difficulty(i%4))
		if not entered:
			_check(false,"ABYSS: enter " + ids[i])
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
		_check(prep and m.display_name == names[i],"ABYSS: identity assigned to the actual boss only in " + ids[i])
		var card := RealmArt.enemy("absus",d.boss,d.id)
		var wall := RealmArt.crop(room.arena.painting.get("wall_art",room.arena.painting))
		var portrait := RealmArt.crop(card)
		if wall != null and portrait != null:
			views[[wall.atlas.resource_path,wall.region]] = true
			faces[[portrait.atlas.resource_path,portrait.region]] = true
		_check(card == m.illustration and wall != null and room.arena._scroll != null and room.arena._floor != null,"ABYSS: map, room, wall and tiles agree in " + ids[i])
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
		_check(cue is AbyssRite and cue.kind == i and cue.phase == 2 and cue.def.damage == m.attack.damage and bar.caster == m,"ABYSS: scaled attack and live HUD in " + ids[i])
		if i == 1 and cue is AbyssRite:
			_reach(p,cue)
			await _beat(cue)
			_check(bar.notice and bar.caster == m,"ABYSS: next beat updates the HUD")
			_reach(p,cue)
			await _beat(cue)
			_check(_broken(m) and bar.notice and bar.color == MonsterRite.MINT,"ABYSS: show the counter window")
		game.enter_town()
		await _step(3)
	_check(views.size() == 8 and faces.size() == 8,"ABYSS: eight different portraits and panoramas")
	_check(not RealmArt.room("absus","normal","ancient_ruins").has("wall_art") and RealmArt.enemy("absus","slime","sunken_crypt") == RealmArt.enemy("absus","slime"),"ABYSS: guards and normal rooms retain regional art")
	await _drop(main)
