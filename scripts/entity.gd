class_name Entity
extends Node2D
## 人物 / 怪物的基类。
##
##  - 节点原点 = 脚底落点(地面平面上的位置), 纵深分格按这里的 y 计算
##  - Visual 子节点向上偏移 height 来表现跳跃; 碰撞体(包围盒)始终跟随实际显示的精灵,
##    所以跳起来后低处的攻击会打空, 而所处分格保持不变
##  - 包围盒由 BoundsProvider 提供(精灵图 / Spine 都可以), 用于攻击判定, 碰撞逻辑不关心具体来源
##  - 人物 / 怪物之间不卡位; 只有地形(Obstacle)会卡位, 用脚底的一小块占地区域(footprint)判定
##
## 子类实现 _tick_behavior() 来决定移动、跳跃、攻击。

signal died(entity: Entity)
signal hit_taken(target: Entity, attacker: Entity, hitbox: Hitbox)
signal attack_started(entity: Entity, def: AttackDef)
signal attack_active(entity: Entity, hitbox: Hitbox)

enum Team { PLAYER, MONSTER }
enum State { IDLE, MOVE, JUMP, ATTACK, HURT, DEAD }

const GRAVITY := 1700.0
const KNOCKBACK_DECAY := 1400.0
## 贴到障碍边缘时留的缝隙, 避免浮点误差导致一直处于"重叠"状态
const CONTACT_GAP := 0.5
const FLASH_SHADER := preload("res://assets/shaders/hit_flash.gdshader")

@export var team: Team = Team.MONSTER
@export var display_name := "Entity"
@export var max_hp := 100
@export var move_speed := 200.0
@export var jump_vz := 600.0
@export var auto_free_on_death := true
@export var idle_animation := "idle"
@export var move_animation := "move"
## 脚底占地区域(宽 × 纵深), 只用于地形卡位
@export var footprint := Vector2(24, 12)

@onready var visual: Node2D = $Visual
@onready var anim: AnimatedSprite2D = $Visual/Anim
@onready var bounds_provider: BoundsProvider = $Visual/Bounds

var hp := 100
var facing := 1                      ## 1 朝右, -1 朝左
var velocity := Vector2.ZERO         ## 地面平面上的速度 (x, 纵深), 由子类的行为决定
var knockback := Vector2.ZERO        ## 受击击退速度, 自动衰减
var vz := 0.0                        ## 垂直速度, 向上为正
var height := 0.0                    ## 离地高度
var state: State = State.IDLE
var bounds := Rect2()                ## 世界坐标包围盒 = 碰撞体
var hitboxes: Array[Hitbox] = []     ## 当前生效的攻击判定框
var hitstop := 0.0                   ## 顿帧剩余时间
var hurt_timer := 0.0
var attack_def: AttackDef = null
var attack_time := 0.0

var _active_hitbox: Hitbox = null
var _flash := 0.0
var _flash_mat: ShaderMaterial
var arena: Arena = null
var battle: BattleSpace = null

func _ready() -> void:
	add_to_group("entities")
	arena = get_tree().get_first_node_in_group("arena") as Arena
	battle = get_tree().get_first_node_in_group("battle_space") as BattleSpace
	if arena == null or battle == null:
		push_warning("%s: 场景里缺少 Arena 或 BattleSpace 节点" % name)
	hp = max_hp
	_flash_mat = ShaderMaterial.new()
	_flash_mat.shader = FLASH_SHADER
	anim.material = _flash_mat
	_enter_state(State.IDLE)
	_sync_visual()
	_update_bounds()

func _physics_process(delta: float) -> void:
	if hitstop > 0.0:
		hitstop -= delta
		if hitstop <= 0.0:
			hitstop = 0.0
			anim.play()
		return
	_tick_state(delta)
	_tick_vertical(delta)
	_move(delta)
	# 先同步显示位置, 再计算包围盒, 保证碰撞体与这一帧实际显示的精灵一致
	_sync_visual()
	_update_bounds()

func _process(delta: float) -> void:
	if _flash > 0.0 and hitstop <= 0.0:
		_flash = move_toward(_flash, 0.0, delta * 5.0)
		_flash_mat.set_shader_parameter("flash", _flash)

func is_airborne() -> bool:
	return height > 0.0 or vz != 0.0

func is_dead() -> bool:
	return state == State.DEAD

# ---------------------------------------------------------------- 状态
func _tick_state(delta: float) -> void:
	match state:
		State.ATTACK:
			_tick_attack(delta)
		State.HURT:
			hurt_timer -= delta
			velocity = Vector2.ZERO
			if hurt_timer <= 0.0 and not is_airborne():
				_enter_state(State.IDLE)
		State.DEAD:
			velocity = Vector2.ZERO
		_:
			_tick_behavior(delta)

## 子类实现: 此时处于 IDLE / MOVE / JUMP 状态, 设置 velocity、调用 jump() / start_attack()
func _tick_behavior(_delta: float) -> void:
	pass

func _set_state_if_changed(new_state: State) -> void:
	if state != new_state:
		_enter_state(new_state)

func _enter_state(new_state: State) -> void:
	state = new_state
	match state:
		State.IDLE:
			anim.play(idle_animation)
		State.MOVE:
			anim.play(move_animation)
		State.JUMP:
			anim.play("jump" if vz > 0.0 else "fall")
		State.ATTACK:
			anim.play(attack_def.anim)
		State.HURT:
			anim.play("hurt")
		State.DEAD:
			anim.play("dead")

# ---------------------------------------------------------------- 跳跃
func jump() -> void:
	if is_airborne() or state == State.DEAD or state == State.HURT:
		return
	vz = jump_vz
	height = 0.01
	_enter_state(State.JUMP)

func _tick_vertical(delta: float) -> void:
	if not is_airborne():
		return
	vz -= GRAVITY * delta
	height += vz * delta
	if height <= 0.0:
		height = 0.0
		vz = 0.0
		if state == State.JUMP:
			_enter_state(State.IDLE)

# ---------------------------------------------------------------- 攻击
func start_attack(def: AttackDef) -> bool:
	if state == State.ATTACK or state == State.HURT or state == State.DEAD:
		return false
	attack_def = def
	attack_time = 0.0
	_active_hitbox = null
	_enter_state(State.ATTACK)
	attack_started.emit(self, def)
	return true

func cancel_attack() -> void:
	hitboxes.clear()
	_active_hitbox = null
	attack_def = null

func _tick_attack(delta: float) -> void:
	attack_time += delta
	if _active_hitbox == null and attack_time >= attack_def.active_from:
		_active_hitbox = Hitbox.new(self, attack_def)
		hitboxes.append(_active_hitbox)
		attack_active.emit(self, _active_hitbox)
	if _active_hitbox != null and attack_time >= attack_def.active_to:
		hitboxes.erase(_active_hitbox)
		_active_hitbox = null
	if not is_airborne():
		velocity = Vector2(attack_def.lunge * facing, 0.0) if _active_hitbox != null else Vector2.ZERO
	if attack_time >= attack_def.duration:
		attack_def = null
		_enter_state(State.JUMP if is_airborne() else State.IDLE)

## 顿帧: 暂停移动与动画
func apply_hitstop(duration: float) -> void:
	hitstop = maxf(hitstop, duration)
	anim.pause()

# ---------------------------------------------------------------- 受击
func take_hit(attacker: Entity, hitbox: Hitbox) -> void:
	if state == State.DEAD:
		return
	var def := hitbox.def
	hp -= def.damage
	apply_hitstop(def.hitstop)
	var dir := signf(global_position.x - attacker.global_position.x)
	if dir == 0.0:
		dir = attacker.facing
	knockback = Vector2(dir * def.knockback, 0.0)
	if def.launch > 0.0:
		# 击飞: 空中再被击飞会重新弹起(浮空连)
		vz = def.launch
		height = maxf(height, 0.01)
	if state == State.ATTACK:
		cancel_attack()
	hurt_timer = def.stun
	_enter_state(State.HURT)
	_flash = 1.0
	_flash_mat.set_shader_parameter("flash", 1.0)
	hit_taken.emit(self, attacker, hitbox)
	if hp <= 0:
		die()

func die() -> void:
	cancel_attack()
	velocity = Vector2.ZERO
	knockback = Vector2.ZERO
	_enter_state(State.DEAD)
	died.emit(self)
	if auto_free_on_death:
		var tw := create_tween()
		tw.tween_interval(0.8)
		tw.tween_property(visual, "modulate:a", 0.0, 0.5)
		tw.tween_callback(queue_free)

## 玩家重生
func reset(pos: Vector2) -> void:
	global_position = pos
	hp = max_hp
	height = 0.0
	vz = 0.0
	velocity = Vector2.ZERO
	knockback = Vector2.ZERO
	hitstop = 0.0
	hurt_timer = 0.0
	_flash = 0.0
	_flash_mat.set_shader_parameter("flash", 0.0)
	visual.modulate = Color.WHITE
	cancel_attack()
	anim.play()
	_enter_state(State.IDLE)
	_sync_visual()
	_update_bounds()

# ---------------------------------------------------------------- 移动: 只有地形卡位
## 分轴移动, 被地形挡住时贴到障碍边缘(斜着撞上去会沿着边缘滑动)。
## 只阻止"新产生"的重叠: 如果一开始就站在障碍里(出生点 / 被击退进来), 允许移动出去。
func _move(delta: float) -> void:
	var step := (velocity + knockback) * delta
	knockback = knockback.move_toward(Vector2.ZERO, KNOCKBACK_DECAY * delta)
	if arena == null:
		return
	var start := global_position
	var pos := start
	pos.x = _clamp_x(start.x + step.x)
	if step.x != 0.0 and _blocked(pos) and not _blocked(start):
		pos.x = _contact_x(start, pos.x)
	pos.y = arena.clamp_depth(start.y + step.y)
	if step.y != 0.0 and _blocked(pos) and not _blocked(Vector2(pos.x, start.y)):
		pos.y = _contact_y(Vector2(pos.x, start.y), pos.y)
	global_position = pos

## 脚底占地区域(世界坐标)
func footprint_at(pos: Vector2) -> Rect2:
	return Rect2(pos - footprint * 0.5, footprint)

func _blocked(at: Vector2) -> bool:
	return battle != null and battle.first_obstacle(footprint_at(at)) != null

## 沿 x 轴移动被挡住时, 贴到障碍的左 / 右边缘
func _contact_x(from: Vector2, to_x: float) -> float:
	var obstacle := battle.first_obstacle(footprint_at(Vector2(to_x, from.y)))
	if obstacle == null:
		return to_x
	var r := obstacle.footprint()
	var x := r.position.x - footprint.x * 0.5 - CONTACT_GAP if to_x > from.x else r.end.x + footprint.x * 0.5 + CONTACT_GAP
	if _blocked(Vector2(x, from.y)):
		x = from.x
	return x

## 沿纵深移动被挡住时, 贴到障碍的后 / 前边缘
func _contact_y(from: Vector2, to_y: float) -> float:
	var obstacle := battle.first_obstacle(footprint_at(Vector2(from.x, to_y)))
	if obstacle == null:
		return to_y
	var r := obstacle.footprint()
	var y := r.position.y - footprint.y * 0.5 - CONTACT_GAP if to_y > from.y else r.end.y + footprint.y * 0.5 + CONTACT_GAP
	if _blocked(Vector2(from.x, y)):
		y = from.y
	return y

## 让精灵包围盒留在场地内
func _clamp_x(x: float) -> float:
	var r := arena.ground_rect()
	return clampf(x, r.position.x - (bounds.position.x - global_position.x), r.end.x - (bounds.end.x - global_position.x))

# ---------------------------------------------------------------- 包围盒 / 显示同步
func _update_bounds() -> void:
	if bounds_provider != null:
		bounds = bounds_provider.get_world_rect()

func _sync_visual() -> void:
	visual.position = Vector2(0.0, -height)
	anim.flip_h = facing < 0
	if state == State.JUMP:
		var want := "jump" if vz > 0.0 else "fall"
		if anim.animation != want:
			anim.play(want)
