class_name TrainingGround
extends Node2D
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
var armor := false
var durable := true
var report := TrainingReport.new()
var previous := TrainingReport.new()

func start(host: Game) -> void:
	game = host
	p = game.player
	cfg = TrainingDB.config()
	_entry = p.practice_state()
	p.battle.hit_landed.connect(_hit)
	p.battle.ailment_ticked.connect(_tick)
	restart()

func restore_character() -> void:
	p.battle.hit_landed.disconnect(_hit)
	p.battle.ailment_ticked.disconnect(_tick)
	p.leave_practice(origin.player, _entry)

func _hit(attacker: Entity, victim: Entity, box: Hitbox, damage: int) -> void:
	report.hit(p, attacker, victim, box, damage)

func _tick(victim: Entity, kind: String, source: Entity, damage: int) -> void:
	report.tick(p, victim, kind, source, damage)

## 重建 World 使上一轮的飞行物、地面技、召唤、迟到的追击与旧受击框全部离场。
func restart() -> void:
	if report.total > 0:
		previous = report
		report = TrainingReport.new()
	if room != null:
		p.reparent(self)
		room.queue_free()
		remove_child(room)
	room = ROOM.instantiate() as Room
	room.def = WorldDB.dungeon(cfg.stage)
	room.level = p.level
	add_child(room)
	room.arena.training = true
	var cell := Vector2i.ZERO
	room.build(DungeonLayout.from_cells([cell], cell, cell), cell, 182, false)
	p.reparent(room.world)
	p.arena = room.arena
	p.reset_practice(_start_point())
	p.facing = 1
	p.battle.combo.reset()
	game.camera.set_frame(room.frame())
	game.camera.focus_on(room.center)
	_revive = 0
	_respawn.resize(cfg.formations[formation].size())
	room.monsters.resize(_respawn.size())
	for i in _respawn.size():
		_spawn_target(i)

func _start_point() -> Vector2:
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
	m.ai_enabled = active
	m.super_armor = armor
	m.position = _start_point() + Vector2(point[0], point[1])
	m.facing = -1
	room.monsters[i] = m
	room.world.add_child(m)
	_respawn[i] = cfg.respawn

func _physics_process(delta: float) -> void:
	if game.transitioning:
		return
	report.advance(delta)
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
