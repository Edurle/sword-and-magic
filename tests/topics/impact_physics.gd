extends "res://tests/harness.gd"
## 真房间对练。受击单测固定触发时机，撞墙、碰撞和追击另走正式判定和逐帧移动。
func _dojo() -> Node2D:
	var job := Game.new_class
	Game.new_class = "warrioress"
	var main := await _spawn()
	Game.new_class = job
	_game(main).enter_training()
	await _step(3)
	return main

func _blow(m: Monster, p: Player, props: Dictionary) -> void:
	var data := {"damage": 5, "hitstop": 0.0, "stun": 0.25, "knockback": 0}
	data.merge(props, true)
	m.take_hit(p, Hitbox.new(p, AttackDef.make(data)))

func _connect_move(p: Player, key: String) -> void:
	var move := SkillDB.attack(SkillDB.skill(key), 1)
	var boxes: Array[Hitbox] = [Hitbox.new(p, move)]
	p.battle._resolve(boxes, p.arena, false)

func _motions(hall: TrainingGround, event: HitPhysics.Event) -> Array:
	return hall.report.journal.events.filter(func(r: Dictionary) -> bool: return r.kind == "motion" and r.info.event == event)

func _test_kinetic_rules() -> void:
	var raw := ImpactDB.config().duplicate(true)
	_check(ImpactDB.errors.is_empty() and raw.size() == 16 and raw.max_air_hits < raw.max_hits, "IMPACT: full data and separate limits")
	var rejected := 0
	for extra: Dictionary in [{"unknown":1}, {"pickup":true}, {"pause":"0.2"}, {"max_hits":5.5}, {"contact":990}, {"falloff":1}, {"rebound":1.3}, {"lift":0}, {"max_air_hits":12}, {"slam":INF}]:
		var bad := raw.duplicate()
		bad.merge(extra, true)
		ImpactDB._parse(bad)
		if not ImpactDB.errors.is_empty() and ImpactDB.config().is_empty():
			rejected += 1
	_check(rejected == 10, "IMPACT: malformed values and inconsistent limits fail closed")
	ImpactDB._parse(raw)
	raw.max_hits = 0
	_check(ImpactDB.config().max_hits > 0 and ImpactDB.errors.is_empty(), "IMPACT: loaded independently of caller")
	var src := TrainingDB.config().duplicate(true)
	var room := src.duplicate(true)
	room.formations[TrainingDB.WALL][0][0] = room.offset
	TrainingDB._parse(room)
	_check(TrainingDB.config().is_empty(), "IMPACT: room keeps a safe margin at the wall")
	room = src.duplicate(true)
	room.formations[TrainingDB.PAIR][1][1] = 20
	TrainingDB._parse(room)
	_check(TrainingDB.config().is_empty(), "IMPACT: collision drill starts in one lane")
	TrainingDB._parse(src)

func _test_kinetic_juggle() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var m := hall.room.monsters[0]
	var cfg := ImpactDB.config()
	var move := SkillDB.attack(SkillDB.skill("sky_splitter"), 1)
	var original := move.launch
	_connect_move(p, "sky_splitter")
	_check(m.vz == original and m.motion.hits == 1 and _motions(hall, HitPhysics.Event.LAUNCH).size() == 1, "IMPACT: real sky splitter launches at full speed")
	var falling := await _until(func() -> bool: return m.vz < -50 and m.height > 20, 40)
	var high := m.height
	_blow(m, p, {})
	var first := m.vz
	_check(falling and first > 0 and first <= cfg.lift and m.motion.air_hits == 1 and m.height == high, "IMPACT: catch a falling target without teleporting it")
	m.vz = -30
	_blow(m, p, {"knockback":400})
	_check(m.vz > 0 and m.vz < first and m.knockback.x < 400 and _motions(hall, HitPhysics.Event.JUGGLE).size() == 2, "IMPACT: repeated catches give less lift and lateral push")
	m.height = cfg.ceiling - 1
	m.take_hit(p, Hitbox.new(p, move))
	_check(m.vz > 0 and m.vz <= sqrt(2*Entity.GRAVITY) + 0.01 and move.launch == original, "IMPACT: follow-up lift respects the ceiling without mutating the move")
	m.height = 12
	m.take_hit(p, Hitbox.new(p, move))
	_check(is_equal_approx(m.vz, original * pow(float(cfg.falloff), 4)), "IMPACT: repeat launcher also loses strength")
	_blow(m,p,{"down":0.45})
	_check(m.vz <= -cfg.slam and m._slam_pending and _motions(hall, HitPhysics.Event.SLAM).size() == 1, "IMPACT: downward finisher spikes the victim")
	var landed := await _until(func() -> bool: return m.state == Entity.State.DOWN, 30)
	_check(landed and m.hurt_timer > 0 and not m.motion.guarded, "IMPACT: spike lands through normal down state")
	await _drop(main)

func _test_kinetic_pickup() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var m := hall.room.monsters[0]
	var cfg := ImpactDB.config()
	_blow(m,p,{"down":0.48})
	await _step(6)
	var left := m.hurt_timer
	var hp := m.hp
	_blow(m,p,{})
	_check(m.hp < hp and m.hurt_timer == left and not m.is_airborne(), "IMPACT: ordinary ground hits do not lift or extend down")
	_blow(m,p,{"launch":1000})
	_check(m.motion.picked and is_equal_approx(m.vz, 1000*cfg.pickup) and _motions(hall, HitPhysics.Event.PICKUP).size() == 1, "IMPACT: one weaker pickup")
	var down := await _until(func() -> bool: return m.state == Entity.State.DOWN, 45)
	hp = m.hp
	_blow(m,p,{"launch":1000})
	_check(down and m.hp < hp and m.motion.guarded and m.hurt_timer <= cfg.recovery and not m.is_airborne(), "IMPACT: second pickup spends no extra time on the floor")
	var timer := m.hurt_timer
	hp = m.hp
	_blow(m,p,{"hitstop":1.0,"knockback":900})
	_check(m.hp < hp and m.hurt_timer == timer and m.knockback.is_zero_approx() and m.hitstop == 0 and _motions(hall, HitPhysics.Event.GUARD).size() == 1, "IMPACT: protection still takes damage but prevents freeze, drift and duplicate events")
	var rise := await _until(func() -> bool: return m.state == Entity.State.GET_UP, 25)
	hp = m.hp
	_blow(m,p,{"launch":800})
	_check(rise and hp == m.hp and m.is_invincible(), "IMPACT: normal get-up invulnerability remains")
	await _step(60)
	_blow(m,p,{"launch":1000})
	_check(not m.motion.guarded and not m.motion.picked and m.motion.hits == 1 and m.vz == 1000, "IMPACT: a fresh combo has full lift again")
	await _drop(main)

func _test_kinetic_guard() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var m := hall.room.monsters[0]
	var cfg := ImpactDB.config()
	_blow(m,p,{"launch":1000})
	for i in int(cfg.max_air_hits):
		_blow(m,p,{})
	_check(m.motion.air_hits == cfg.max_air_hits and not m.motion.guarded, "IMPACT: full air budget is usable")
	_blow(m,p,{"launch":900})
	_check(m.motion.guarded and m.vz < 0 and m._pending_down == cfg.recovery, "IMPACT: air limit forces recovery instead of a new launcher")
	var home := m.global_position
	m.reset(home)
	_check(not m.motion.guarded and m.motion.hits == 0, "IMPACT: reset clears protection")
	for i in int(cfg.max_hits):
		_blow(m,p,{})
	_check(not m.motion.guarded, "IMPACT: ground string has its own limit")
	_blow(m,p,{})
	_check(m.motion.guarded and m.hurt_timer <= cfg.recovery and m.control_protected(p), "IMPACT: long string ends even without lift")
	m.reset(home)
	_blow(m,p,{"hitstop":0.3,"stun":0.5})
	m.motion.elapsed = cfg.max_seconds - 0.03
	await _step(4)
	_check(m.motion.guarded and m.hitstop > 0, "IMPACT: real elapsed time includes hitstop")
	m.die()
	_check(m.motion.hits == 0 and not m.motion.guarded, "IMPACT: death clears motion")
	await _drop(main)

func _test_kinetic_wall() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var ui := main.get_node("TrainingUI") as TrainingUI
	ui.open(0)
	await _step(2)
	await _mouse_click(_find_button(ui._page, I18n.t("Wall drill")).get_global_rect().get_center())
	ui.close()
	await _step(4)
	var m := hall.room.monsters[0]
	var start := m.global_position
	var right := m._clamp_x(start.x+500,start.y)
	_connect_move(p, "plant_axe")
	var sent := m.motion.pushing and m.knockback.x > 0
	var bounced := await _until(func() -> bool: return m.motion.bounced, 34)
	_check(sent and bounced and m.is_airborne() and m.knockback.x < 0 and m.vz > 0 and m.hitstop > 0 and absf(m.global_position.x-m._clamp_x(start.x+500,start.y)) < 1, "IMPACT: real stand fast reaches and rebounds at the closed edge [%s %s %.1f %.1f]" % [sent,bounced,right,start.x])
	var events := _motions(hall, HitPhysics.Event.WALL)
	_check(events.size() == 1 and TrainingJournal.describe(events[0])[1] == HitPhysics.title(HitPhysics.Event.WALL), "IMPACT: wall reaction recorded in the journal")
	await _step(7)
	ui._refresh_watch()
	_check(m.global_position.x < right and ui._motion.visible and not ui._motion.text.is_empty(), "IMPACT: rebound travels inward, watch panel shows the follow-up budget")
	_blow(m,p,{"knockback":1200})
	await _step(10)
	_check(m.knockback.x > 0 and _motions(hall, HitPhysics.Event.WALL).size() == 1, "IMPACT: one bounce per string")
	m.reset(start)
	m.global_position.x = right - 3
	_blow(m,p,{"knockback":600})
	await _step(3)
	_check(not m.motion.bounced and m.knockback.x > 0, "IMPACT: ordinary pushes stop without bouncing")
	m.reset(start)
	m.arena.add_door(DungeonLayout.Dir.RIGHT)
	m.arena.doors_locked = false
	_blow(m,p,{"knockback":1400})
	await _step(15)
	_check(m.arena.door_open(DungeonLayout.Dir.RIGHT) and not m.motion.bounced, "IMPACT: an open doorway is not a wall")
	m.arena.clear_doors()
	m.reset(start)
	m.global_position.x = m._clamp_x(-500, start.y) + 10
	_blow(m,p,{"knockback":1050})
	await _step(3)
	_check(m.motion.bounced and m.knockback.x > 0, "IMPACT: left wall mirrors the rebound")
	hall.restart()
	_check(_motions(hall, HitPhysics.Event.WALL).is_empty() and hall.previous.total > 0, "IMPACT: restart keeps an isolated prior round")
	await _drop(main)

func _test_kinetic_collision() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	hall.formation = TrainingDB.PAIR
	hall.restart()
	await _step(4)
	var front := hall.room.monsters[0]
	var back := hall.room.monsters[1]
	var a := front.global_position
	var b := back.global_position
	var hp := back.hp
	var count := p.battle.hits_dealt
	_connect_move(p, "plant_axe")
	var hit := await _until(func() -> bool: return front.motion.collided, 32)
	_check(hit and back.knockback.x > front.knockback.x and back.state == Entity.State.HURT and back.hitstop > 0, "IMPACT: stand fast drives front target into rear [%.1f %.1f %.1f %.1f]" % [a.x,b.x,front.global_position.x,back.global_position.x])
	_check(back.hp == hp and p.battle.hits_dealt == count+1 and not back.motion.pushing and _motions(hall, HitPhysics.Event.CRASH).size() == 1, "IMPACT: transferred momentum creates no damage, proc, extra combo or chain")
	await _step(10)
	_check(back.global_position.x > b.x and not front.motion.pushing, "IMPACT: both bodies move after impact")
	front.reset(a)
	back.reset(b)
	back.global_position.y += 110
	_blow(front,p,{"knockback":1520})
	await _step(16)
	_check(not front.motion.collided and back.state != Entity.State.HURT, "IMPACT: different lanes do not collide")
	front.reset(a)
	back.reset(b)
	front.height = 340
	front._sync_visual()
	front._update_bounds()
	_blow(front,p,{"knockback":1520})
	await _step(12)
	_check(not front.motion.collided and back.state != Entity.State.HURT, "IMPACT: a high target passes overhead")
	front.reset(a)
	back.reset(b)
	back.super_armor = true
	_blow(front,p,{"knockback":1520})
	await _step(16)
	_check(not front.motion.collided and back.global_position == b, "IMPACT: armor stops the transfer")
	back.super_armor = false
	front.reset(a)
	back.reset(b)
	front.global_position.x = b.x + 150
	_check(p.battle.first_body(front,a) == back and p.battle.first_body(front,b) == null, "IMPACT: swept contact detects crossing but not an initial overlap")
	front.reset(a)
	back.reset(b)
	_blow(back,p,{"knockback":780})
	front.global_position.x = b.x
	_check(p.battle.first_body(front,a) == null, "IMPACT: targets of the same swing cannot push each other")
	await _drop(main)

func _test_kinetic_exclusions() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var p := hall.p
	var m := hall.room.monsters[0]
	var home := m.global_position
	m.super_armor = true
	var hp := m.hp
	_blow(m,p,{"knockback":1700,"launch":990})
	_check(m.hp < hp and m.motion.hits == 0 and not m.is_airborne() and m.knockback.is_zero_approx(), "IMPACT: armor bypasses all motion")
	m.super_armor = false
	m.rank = Monster.Rank.BOSS
	_blow(m,p,{"launch":990})
	_check(m.vz == 990 and m.motion.hits == 0, "IMPACT: boss keeps its native hit rules")
	m.rank = Monster.Rank.NORMAL
	m.reset(home)
	_blow(m,p,{"launch":980})
	m.vz = -100
	var area := AttackDef.make({"damage":10, "kind":AttackDef.Kind.FIELD, "knockback":1300})
	m.take_hit(p,Hitbox.new(p,area))
	_check(m.vz < 0 and m.motion.air_hits == 0 and not m.motion.pushing, "IMPACT: periodic field cannot carry or relaunch")
	var pull := AttackDef.make({"damage":10, "knockback":1120, "hook":true})
	m.take_hit(p,Hitbox.new(p,pull))
	_check(m.knockback.x < 0 and not m.motion.pushing and m.vz < 0, "IMPACT: hooks pull without wall or air assist")
	m.reset(home)
	_blow(m,p,{"knockback":1000})
	m.drag(home+Vector2.RIGHT*100, 990)
	_check(not m.motion.pushing, "IMPACT: suction replaces the push without inheriting collision")
	var wall := Obstacle.new()
	wall.size = Vector2(40,80)
	hall.room.world.add_child(wall)
	wall.global_position = home + Vector2(110,0)
	_blow(m,p,{"knockback":1060})
	await _step(14)
	_check(m.motion.bounced and m.global_position.x < wall.global_position.x, "IMPACT: solid scenery can rebound a fast push")
	await _drop(main)

func _test_kinetic_drills() -> void:
	var main := await _dojo()
	var hall := _game(main).place as TrainingGround
	var walls := 0
	var pairs := 0
	for drill in [TrainingDB.WALL, TrainingDB.PAIR]:
		for i in hall.cfg.targets.size():
			hall.target = i
			hall.formation = drill
			hall.restart()
			await _step(4)
			var m := hall.room.monsters[0]
			_connect_move(hall.p, "plant_axe")
			await _step(21)
			if drill == TrainingDB.WALL and m.motion.bounced:
				walls += 1
			if drill == TrainingDB.PAIR and m.motion.collided:
				pairs += 1
	_check(walls == hall.cfg.targets.size(), "IMPACT: every target can bounce straight from wall drill spawn [%d]" % walls)
	_check(pairs == hall.cfg.targets.size(), "IMPACT: all six body sizes can collide from drill spawn [%d]" % pairs)
	await _drop(main)
	var dungeon := await _spawn_main()
	_clear_field(dungeon)
	var p := _player(dungeon)
	var mob := _spawn_monster(dungeon, "slime", Vector2(580, 440))
	p.global_position = _at(dungeon, Vector2(400,440))
	mob.global_position.x = mob._clamp_x(99999, mob.global_position.y) - 10
	mob.max_hp = 30000
	mob.hp = mob.max_hp
	mob.arena.doors_locked = true
	_blow(mob,p,{"knockback":1200, "down":1.2})
	await _step(5)
	_check(not mob.arena.training and mob.motion.bounced and mob.knockback.x < 0 and mob._pending_down > 1.1 and mob._pending_down < 1.2, "IMPACT: dungeon wall preserves remaining knockdown time [%s]" % [[mob.global_position, mob.motion.bounced, mob.knockback, mob._pending_down]])
	await _drop(dungeon)
