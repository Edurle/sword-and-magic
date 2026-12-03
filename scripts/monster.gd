class_name Monster
extends Entity
## 怪物 AI: 追踪玩家 -> 先在纵深上对齐到玩家所在的格 -> 横向靠近 -> 同格且进入攻击距离后攻击。
## 玩家不在附近时随机游走。slime / ogre 只是场景里的参数不同。
## 死的时候按自己的掉落表掉东西(见 die 和 DropDB)。

@export var attack: AttackDef
## 与玩家同格且横向距离小于此值时发动攻击
@export var attack_range := 60.0
## 玩家横向距离小于此值时追击
@export var aggro_range := 420.0
@export var attack_cooldown := 1.2
@export var ai_enabled := true
@export var wander_speed_scale := 0.6
## 掉落表的 id(data/drops.json 里 monsters 的 id); 空 = 这种怪物不掉东西
@export var drop_table := ""
## 经验表的 id(data/character.json 里 monsters 的 id); 空 = 这种怪物不给经验
@export var exp_table := ""

## 等级: 决定掉什么等级的装备(见 DropDB)、给多少经验(见 CharacterDB.monster_exp)。由 Room 按地牢这一档难度下的等级设置
var level := 1
## 所在地牢的难度: 死的时候经验和掉落率乘它给的倍率。由 Room 设置; null = 不加
var difficulty: GameData.DifficultyDef = null

var _cooldown := 0.0
var _wander_dir := Vector2.ZERO
var _wander_timer := 0.0
var _sidestep := Vector2.ZERO
var _sidestep_timer := 0.0
var _last_pos := Vector2.ZERO
var _stuck := 0.0

func _tick_behavior(delta: float) -> void:
	_cooldown -= delta
	if not ai_enabled:
		velocity = Vector2.ZERO
		_set_state_if_changed(State.IDLE)
		return

	var player := get_tree().get_first_node_in_group("player") as Entity
	var chasing := player != null and not player.is_dead()

	# 被地形挡住(想动却没动)时先换个方向绕一下
	var moved := global_position - _last_pos
	_last_pos = global_position
	if velocity.length() > 1.0 and moved.length() < 0.05:
		_stuck += delta
	else:
		_stuck = 0.0
	if _stuck > 0.3 and _sidestep_timer <= 0.0:
		_stuck = 0.0
		var away := signf(global_position.x - player.global_position.x) if chasing else (1.0 if randf() < 0.5 else -1.0)
		_sidestep = Vector2(away, 1.0 if randf() < 0.5 else -1.0).normalized()
		_sidestep_timer = 0.6
	if _sidestep_timer > 0.0:
		_sidestep_timer -= delta
		velocity = _sidestep * move_speed
		_apply_velocity()
		return

	if not chasing:
		_wander(delta)
		_apply_velocity()
		return

	var to_player := player.global_position - global_position
	var dist_x := absf(to_player.x)
	if dist_x > aggro_range:
		_wander(delta)
		_apply_velocity()
		return

	var want := Vector2.ZERO
	if arena.same_lane(self, player):
		if dist_x <= attack_range and _cooldown <= 0.0:
			facing = 1 if to_player.x >= 0.0 else -1
			if start_attack(attack):
				_cooldown = attack_cooldown + attack.duration
				return
		# 人物与怪物之间不卡位, 所以走到攻击距离的 7 成半就停下, 等冷却
		if dist_x > attack_range * 0.75:
			want.x = signf(to_player.x)
	else:
		want.y = signf(to_player.y)       # 先在纵深上对齐到玩家所在的格
		if dist_x > attack_range * 0.75:
			want.x = signf(to_player.x)
	velocity = want.normalized() * move_speed if want != Vector2.ZERO else Vector2.ZERO
	_apply_velocity()

func _apply_velocity() -> void:
	if absf(velocity.x) > 1.0:
		facing = 1 if velocity.x > 0.0 else -1
	_set_state_if_changed(State.MOVE if velocity != Vector2.ZERO else State.IDLE)

## 死的时候: 掷掉落、给经验, 进入死亡状态。没有掉落表 / 什么都不掉就什么都不出。
## 经验 = 自己的经验表按怪物等级算, 再按和人物的等级差打折(见 CharacterDB.monster_exp), 给玩家(玩家升级在那边)。
## 经验和掉落率再乘上地牢难度的倍率(见 GameData.DifficultyDef)
func die() -> void:
	if is_dead():
		return
	var bonus := 1.0 if difficulty == null else difficulty.drops
	var loot := DropDB.roll(drop_table, level, null, bonus)
	var player := get_tree().get_first_node_in_group("player") as Player if is_inside_tree() else null
	var exp := CharacterDB.monster_exp(exp_table, level, player.level if player != null else level)
	if difficulty != null:
		exp = roundi(exp * difficulty.exp)
	super()
	if not loot.is_empty():
		GroundItem.scatter(get_parent(), arena, global_position, loot)
	if exp > 0 and player != null:
		player.gain_exp(exp)

func _wander(delta: float) -> void:
	_wander_timer -= delta
	if _wander_timer <= 0.0:
		_wander_timer = randf_range(0.8, 2.2)
		_wander_dir = Vector2.ZERO if randf() < 0.35 else Vector2.from_angle(randf_range(0.0, TAU))
	velocity = _wander_dir * move_speed * wander_speed_scale
