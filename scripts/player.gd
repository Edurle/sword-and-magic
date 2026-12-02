class_name Player
extends Entity
## 玩家: 键盘输入驱动。

const GROUND_SLASH := {
	"anim": "attack",
	"duration": 0.42,
	"active_from": 0.1,
	"active_to": 0.22,
	# 向前 6~86 像素, 离地 14~106 像素: 覆盖身体高度, 但不含脚底
	"box": Rect2(6, 14, 80, 92),
	"damage": 12,
	"knockback": 260.0,
	"hitstop": 0.06,
	"stun": 0.3,
	"lunge": 60.0,
}
const AIR_SLASH := {
	"anim": "attack_air",
	"duration": 0.36,
	"active_from": 0.05,
	"active_to": 0.22,
	# 跟随身体高度, 并向下延伸 44 像素, 所以低空时也能砍到地面的矮怪
	"box": Rect2(4, -44, 74, 116),
	"damage": 10,
	"knockback": 200.0,
	"launch": 420.0,
	"hitstop": 0.06,
	"stun": 0.3,
}

var ground_slash: AttackDef = AttackDef.make(GROUND_SLASH)
var air_slash: AttackDef = AttackDef.make(AIR_SLASH)

func _ready() -> void:
	add_to_group("player")
	super()

func _tick_behavior(_delta: float) -> void:
	if input_locked:
		# 切换房间的过程中: 忽略输入, 原地站着
		velocity = Vector2.ZERO
		_set_state_if_changed(State.JUMP if is_airborne() else State.IDLE)
		return
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = dir * move_speed
	if dir.x != 0.0:
		facing = 1 if dir.x > 0.0 else -1
	if Input.is_action_just_pressed("jump"):
		jump()
	if Input.is_action_just_pressed("attack"):
		start_attack(air_slash if is_airborne() else ground_slash)
		return
	if is_airborne():
		_set_state_if_changed(State.JUMP)
	else:
		_set_state_if_changed(State.MOVE if dir != Vector2.ZERO else State.IDLE)
