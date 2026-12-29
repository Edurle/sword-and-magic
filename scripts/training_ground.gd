class_name TrainingGround
extends Node2D
## 取消信号只在训练期间订阅，独立于施放与伤害，失手也能定位到预按的动作。
## 物理事件只记录本次练习敌人的名称和当时高度，重开后不保留实体引用。
## 榆渡城的独立练习房。只复用 Room 的场地和正式 BattleSpace，不进入地牢通关、任务或战利品流程。
## 整场只留一个入场快照。换装、学招和消耗品都在当前人物上实算，退出时一起还原。
const ROOM := preload("res://scenes/room.tscn")
var game: Game
var p: Player
var room: Room
var cfg: Dictionary
var origin: Dictionary
var _entry: Dictionary
var _respawn: Array[float] = []
var _revive := 0.0
var target := 0
var formation := 0
var active := false
## 读招练习只让第一名对手出手，每次起手后预备下一招，重置或重生后从头开始。
var drill := false
var volley := false
var _lesson := 0
var armor := false
var durable := true
## 空串为普通训练。首领一对一，难度和等级走关卡，重开后仍从选中的血条起步。
var boss_id := ""
var tier := 0
var phase := 1
var _watched: Monster
## 限时实测独立于自由对练，重开保留本次进场内的完整 A、B 两轮。
var bench := TrialBench.new()
var report := TrainingReport.new()
var previous := TrainingReport.new()

func start(host: Game) -> void:
	game = host
	p = game.player
	cfg = TrainingDB.config()
	_entry = p.practice_state()
	# 训练中的星点借至上限。离场用入场快照还原，不占用角色的永久预算。
	p.stars.loan = true
	p.battle.hit_landed.connect(_hit)
	p.battle.ailment_ticked.connect(_tick)
	_listen(true)
	bench.prepare(p)
	restart()

func restore_character() -> void:
	p.battle.hit_landed.disconnect(_hit)
	p.battle.ailment_ticked.disconnect(_tick)
	bench.cancel()
	_listen(false)
	game.judge.begin(null)
	p.leave_practice(origin.player, _entry)

func _listen(enable: bool) -> void:
	for pair: Array in [[p.resource_paid,bench.paid],[p.inventory.changed,_check_trial],[p.traits.changed,_check_trial],
			[p.skills.changed,_check_trial],[p.stars.changed,_check_trial],
			[p.attack_started, _attack], [p.skill_cast, _cast], [p.arts.triggered, _gear],
			[p.battle.ailment_applied, _applied], [p.battle.monster_skill, _boss_move],
			[p.battle.hit_motion, _motion], [p.flow.resolved, _transition], [p.aerial.pursued, _pursued], [p.reversal.noted, _defended],
			[p.counter.noted, _counter_event], [p.relic_triggered, _relic], [p.bond_triggered, _bond]]:
		var event: Signal = pair[0]
		if enable:
			event.connect(pair[1])
		else:
			event.disconnect(pair[1])

func _check_trial() -> void:
	bench.check(self)

func _transition(source: String, target: String, saved: float, mode: String) -> void:
	report.journal.record("cancel", {"source": source, "target": target, "saved": roundi(saved * 1000.0), "mode": mode})

func _counter_event(key: String, _at: Vector2, target: String, bonus: int, ms: int) -> void:
	report.journal.record("counter", {"key":key,"target":target,"bonus":bonus,"ms":ms})

func _defended(action: String) -> void:
	var info := {"action":action}
	if action in ["Perfect guard", "Perfect dodge", "Guarded", "Evasion"]:
		info.delay = roundi(p.reversal.age * 1000.0)
	report.journal.record("defense", info)

func _pursued(target: Monster) -> void:
	report.journal.record("air", {"action":"Pursuit", "target":target.display_name})

func _attack(_actor: Entity, move: AttackDef) -> void:
	bench.trigger()
	if move.riposte:
		return
	if move.skill.is_empty() and not move.branch:
		if move.plunge:
			report.journal.record("air", {"action":"Dive", "target":""})
			return
		if p.is_airborne() and p.aerial.count > 0:
			report.journal.record("air", {"action":"Basic strike", "target":"", "step":p.aerial.count})
			return
		report.journal.record("cast", {"key":"heavy" if move.heavy else "basic"})

func _cast(def: SkillDef, _rank: int, _healed: int) -> void:
	bench.trigger()
	if p.is_airborne() and not def.air_form.is_empty():
		report.journal.record("air", {"action":"Aerial form", "target":def.display_name})
		return
	report.journal.record("cast", {"key":"skill/" + def.id})

## 只保存触发时的数值，换星路、取下珠宝或切换语言后仍可回看。
func _bond(kind: String, value: int) -> void:
	report.journal.record("bond", {"kind":kind,"value":value})

func _relic(id: String) -> void:
	var rule := p.stars.legend(id)
	if not rule.is_empty():
		report.journal.record("relic", {"id":id, "rule":rule})

func _gear(effect: String, detail: Dictionary) -> void:
	report.journal.proc(p, effect, detail)

func _applied(victim: Entity, key: String, _source: Entity) -> void:
	if victim is Monster and victim.team != p.team and victim.arena == p.arena:
		_watched = victim as Monster
		report.journal.record("status", {"key":key, "target":_watched.display_name})

func _motion(m: Monster, event: HitPhysics.Event) -> void:
	if m.arena == p.arena and m.team != p.team:
		report.journal.record("motion", {"event": event, "target": m.display_name, "height": roundi(m.height)})

func _boss_move(m: Monster, skill: MonsterDef.Skill) -> void:
	if m == boss():
		report.journal.record("boss", {"name":skill.display_name})

func _hit(attacker: Entity, victim: Entity, box: Hitbox, damage: int) -> void:
	report.hit(p, attacker, victim, box, damage)
	if damage > 0 and victim is Monster and victim.arena == p.arena and victim.team != p.team:
		_watched = victim as Monster

func _tick(victim: Entity, kind: String, source: Entity, damage: int) -> void:
	report.tick(p, victim, kind, source, damage)

## 重建 World 使上一轮的飞行物、地面技、召唤、迟到的追击与旧受击框全部离场。
func restart() -> void:
	bench.cancel()
	if report.total > 0 or report.rating.started():
		previous = report
	report = TrainingReport.new()
	report.scored.connect(bench.strike)
	game.judge.begin(report.rating)
	_watched = null
	if room != null:
		p.reparent(self)
		room.queue_free()
		remove_child(room)
	room = ROOM.instantiate() as Room
	room.def = WorldDB.dungeon(cfg.stage if boss_id.is_empty() else boss_id)
	room.difficulty = null if boss_id.is_empty() else WorldDB.difficulty(tier)
	room.level = p.level if boss_id.is_empty() else room.def.monster_level(room.difficulty)
	add_child(room)
	room.arena.training = true
	var cell := Vector2i.ZERO
	var layout := DungeonLayout.from_cells([cell], cell, cell)
	if not boss_id.is_empty():
		layout.room(cell).kind = RoomDef.Kind.BOSS
	room.build(layout, cell, 182, false)
	p.reparent(room.world)
	p.arena = room.arena
	p.reset_practice(_start_point())
	p.facing = 1
	p.battle.combo.reset()
	game.camera.set_frame(room.frame())
	game.camera.focus_on(room.center)
	_revive = 0
	_respawn.clear()
	if not boss_id.is_empty():
		_spawn_boss()
		return
	_respawn.resize(cfg.formations[formation].size())
	room.monsters.resize(_respawn.size())
	for i in _respawn.size():
		_spawn_target(i)
	report.journal.opponent = room.monsters[0].display_name

func duel(stage: String, difficulty: int, start_phase: int) -> bool:
	var d := WorldDB.dungeon(stage)
	if d == null or not MonsterDB.has(d.boss) or difficulty < 0 or difficulty >= WorldDB.difficulty_count() or start_phase < 1 or start_phase > 3:
		return false
	boss_id = stage
	tier = difficulty
	phase = start_phase
	restart()
	return true

func end_duel() -> void:
	boss_id = ""
	restart()

func _spawn_boss() -> void:
	var m := MonsterDB.spawn(room.def.boss)
	m.rank = Monster.Rank.BOSS
	room.prepare_enemy(m)
	m.arena = room.arena
	m.facing = -1
	m.position = room.center + Vector2(cfg.offset, 0)
	room.monsters.append(m)
	m.poise_eroded.connect(bench.erode)
	room.world.add_child(m)
	m.died.connect(room._on_boss_died)
	# 进树会自动回满。只调起始生命，由 MonsterRite.stage_of 正常触发招式、切阶段。
	m.hp = maxi(1, floori(m.max_hp * (4 - phase) / 3.0))
	report.journal.opponent = m.display_name
	report.journal.stage = boss_id
	report.journal.phase = phase
	report.journal.tier = tier

func boss() -> Monster:
	if boss_id.is_empty() or room == null or room.monsters.is_empty():
		return null
	var m := room.monsters[0]
	return m if is_instance_valid(m) and not m.is_dead() else null

func _watchable(m: Monster, include_motion: bool) -> bool:
	if m.arena != p.arena or m.is_dead():
		return false
	return not m.ailments.is_empty() or (include_motion and m.motion.tracking(m))

func watched(include_motion := false) -> Monster:
	if not boss_id.is_empty():
		return boss()
	# 补位前槽中可能还是已释放的对象，传入带类型的函数之前就要判活。
	if is_instance_valid(_watched) and _watchable(_watched, include_motion):
		return _watched
	for m in room.monsters:
		if is_instance_valid(m) and _watchable(m, include_motion):
			return m
	return null

func _start_point() -> Vector2:
	if boss_id.is_empty() and formation == TrainingDB.WALL:
		return Vector2(room.arena.ground_rect().end.x - cfg.offset, room.center.y)
	return room.center - Vector2(cfg.offset, 0)

func _spawn_target(i: int) -> void:
	var point: Array = cfg.formations[formation][i]
	var m := MonsterDB.spawn(cfg.targets[target])
	m.arena = room.arena
	m.level = p.level
	m.illustration = RealmArt.enemy(room._art_area, m.def.id, "")
	Room.scale_monster(m, p.level, null)
	if durable:
		m.max_hp = int(cfg.endurance)
	m.position = _start_point() + Vector2(point[0], point[1])
	m.facing = -1
	# 练截弹时射手站在队尾，前排留下来承接击返。单靶拉开距离，墙边保留近身站位。
	var lead: int = cfg.formations[formation].size()-1 if volley else 0
	m.ai_enabled = active and (not (drill or volley) or i == lead)
	if volley and m.ai_enabled:
		m.skills.clear()
		m._skill_cooldowns.clear()
		m.attack = TrainingDB.lesson(cfg.intercept,true).copy_all()
		m.attack_range = minf(715,m.attack.range)
		m.keep_distance = m.attack_range*0.7
		m.attack_cooldown = 1.3
		m._cooldown = 0.8
		m.position.y = _start_point().y
		if formation != TrainingDB.WALL:
			var back := maxf(m.position.x,_start_point().x+m.attack_range*0.82)
			m.position.x = minf(back,room.arena.ground_rect().end.x-Arena.SIDE_INSET)
	elif drill and m.ai_enabled:
		_lesson = 0
		m.keep_distance = 0.0
		m.skills.clear()
		m._skill_cooldowns.clear()
		m._cooldown = 0.9
		m.attack_cooldown = 0.95
		_prepare_lesson(m)
		m.attack_started.connect(_next_lesson)
	m.super_armor = armor
	room.monsters[i] = m
	m.poise_eroded.connect(bench.erode)
	room.world.add_child(m)
	_respawn[i] = cfg.respawn

func _prepare_lesson(m: Monster) -> void:
	m.attack = TrainingDB.lesson(cfg.drill[_lesson]).copy_all()
	m.attack_range = 250.0

func _next_lesson(unit: Entity, _current: AttackDef) -> void:
	_lesson = (_lesson+1) % cfg.drill.size()
	_prepare_lesson(unit as Monster)

func _physics_process(delta: float) -> void:
	if game.transitioning:
		return
	game.camera.watch_air(p)
	report.advance(delta)
	bench.advance(self,delta)
	report.journal.check_combo(p.battle.combo)
	if p.is_dead():
		_revive += delta
		if _revive >= cfg.respawn:
			restart()
		return
	for i in _respawn.size():
		if not is_instance_valid(room.monsters[i]) or room.monsters[i].is_dead():
			_respawn[i] -= delta
			if _respawn[i] <= 0:
				_spawn_target(i)

## 只试穿本职业和通用装备。直接借用全新白板实例，跳过等级和背包容量限制，不改模板。
func _fits(def: ItemDef, slot: String) -> bool:
	return def != null and def.type == ItemDef.Type.EQUIPMENT and def.slot == slot and (def.attune == "" or JobDB.owns(p.class_id, def.attune))

func rack(slot: String) -> Array[ItemDef]:
	var result: Array[ItemDef] = []
	for id: String in ItemDB.ids():
		var def := ItemDB.item(id)
		if _fits(def, slot):
			result.append(def)
	return result

func try_on(slot: String, def: ItemDef) -> void:
	if not _fits(def, slot):
		return
	p.inventory.equipped[slot] = ItemStack.new(def)
	p.inventory.changed.emit()
	restart()

func restore_gear() -> void:
	p.inventory.apply_save(origin.player.inventory)
	p.inventory.changed.emit()
	restart()

## 保留已学等级和技能栏。只补齐未学的可施放技能，并补对应的一级 SP，方便在原技能面板编排。
func lend_skills() -> void:
	for def: SkillDef in SkillDB.skills_for(p.class_id):
		if def.type in [SkillDef.Type.ATTACK, SkillDef.Type.BUFF] and not p.skills.is_learned(def.id):
			p.skills.sp_total += SkillBook.sp_spent(def, 1)
			p.skills.grant(def.id)
	restart()

## 暂停节点时引擎的物理帧号仍会增长。只校正同一轮的绝对帧时间戳，按 delta 计时的状态不动。
## 在窗口内切换了房间就丢弃原轮次，避免把旧冷却加到新装备上。
func resume_round(room_id: int, frames: int) -> void:
	if frames <= 0 or room.get_instance_id() != room_id:
		return
	for timers: Dictionary in [p.skills._cooldowns, p.inventory._cooldowns]:
		for timer: Dictionary in timers.values():
			timer.start += frames
	p._special_gained_at += frames
	p._combo_ended_at += frames
	for input: Dictionary in p._presses + [p._pending, p._dash_tap]:
		if input.has("time"):
			input.time += frames
	p.necklace._armed_at += frames
	p.necklace._tremor_at += frames
	for star in p.necklace._stars:
		star.at += frames
	for timers: Dictionary in [p.arts.ailments._ready, p.arts.trophies._ready_at]:
		for id: String in timers:
			timers[id] += frames
	p.arts._first_until += frames
	p.arts._seed_until += frames
	p.arts._charged_until += frames
	p.arts.links._ready += frames
	p.arts.trophies._until += frames
	for m in room.monsters:
		if is_instance_valid(m):
			for mark: Dictionary in m.gear_window.get("sources", {}).values():
				mark.until += frames
