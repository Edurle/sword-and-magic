class_name Player
extends Entity
## 玩家: 键盘输入驱动。身上的装备、物品栏和快捷栏也归它管(ItemUI 是界面)。
##
## 能力 = 场景里的基础值 + 身上装备的属性加成: HP MAX / 移速 / 攻击力 / 防御 / 攻速(见 _refresh_stats)。
## 物品栏任何改动都会刷新一遍; 消耗品用 use_consumable()。
## 地上的物品(怪物掉的 / 自己扔的)走过来按 X 捡起来(try_pick_up); 从物品栏扔到地上用 drop_from_inventory。

## 用了一个消耗品, 实际回了 restored 点 HP(飘字用)
signal item_used(def: ItemDef, restored: int)
## 捡起了一堆东西: taken = 实际拿走几个, left = 物品栏放不下、留在地上的个数
signal item_picked(def: ItemDef, taken: int, left: int)

## 拾取范围: 物品的落点离脚底横向 / 纵深各不超过多少(和 DNF 一样不要求严格同格)
const PICKUP_RANGE := Vector2(70.0, 40.0)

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

## 现在用的两把攻击数据: 攻速加成变了会按原版重新算(_slash_*_base)
var ground_slash: AttackDef = AttackDef.make(GROUND_SLASH)
var air_slash: AttackDef = AttackDef.make(AIR_SLASH)

var inventory: Inventory = null
## 身上装备的属性合计(键见 ItemDB.STAT_INFO), 界面上显示用
var stat_bonuses: Dictionary = {}
## 现在高亮着的那个地上的物品(拾取范围内最近的一件)
var _pick_target: GroundItem = null

## 场景里设置的 HP MAX / 移速, 装备的加成叠在这上面
var _base_max_hp := 100
var _base_move_speed := 200.0
var _slash_ground_base: AttackDef
var _slash_air_base: AttackDef

func _ready() -> void:
	add_to_group("player")
	_base_max_hp = max_hp
	_base_move_speed = move_speed
	_slash_ground_base = ground_slash
	_slash_air_base = air_slash
	inventory = Inventory.new()
	inventory.changed.connect(_refresh_stats)
	# 先发开局礼包再交给 Entity._ready: 那里按(已经加了装备的)最大 HP 满血
	inventory.apply_starter(ItemDB.starter())
	super()

func _physics_process(delta: float) -> void:
	super(delta)
	_update_pick_target()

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
	if Input.is_action_just_pressed("pick_up"):
		try_pick_up()
	if Input.is_action_just_pressed("attack"):
		start_attack(air_slash if is_airborne() else ground_slash)
		return
	if is_airborne():
		_set_state_if_changed(State.JUMP)
	else:
		_set_state_if_changed(State.MOVE if dir != Vector2.ZERO else State.IDLE)

# ---------------------------------------------------------------- 装备
## 身上的装备变了: 重新合计属性, 改写自己的能力。
## HP MAX 变多少, 当前 HP 就跟着变多少(穿上有 HP 加成的装备等于回一点血; 脱下来不会低于 1)。
func _refresh_stats() -> void:
	var s := inventory.stat_totals()
	stat_bonuses = s
	var new_max := _base_max_hp + int(s.get("hp", 0))
	if state != State.DEAD:
		hp = clampi(hp + (new_max - max_hp), 1, new_max)
	max_hp = new_max
	move_speed = _base_move_speed * (1.0 + float(s.get("move_speed", 0.0)) / 100.0)
	attack_power = 100 + int(s.get("atk", 0))
	defense = int(s.get("def", 0))
	# 攻速加成: 动作的时间轴整体变快变慢, 动画播放速度跟着(Entity._enter_state)
	var speed := 1.0 + float(s.get("attack_speed", 0.0)) / 100.0
	if not is_equal_approx(speed, attack_speed):
		attack_speed = speed
		ground_slash = _timed(_slash_ground_base)
		air_slash = _timed(_slash_air_base)

## 按现在的攻速重算一份攻击数据: 时长和判定的起止时间都除以攻速, 其余不变
func _timed(base: AttackDef) -> AttackDef:
	var def := base.duplicate()
	def.duration = base.duration / attack_speed
	def.active_from = base.active_from / attack_speed
	def.active_to = base.active_to / attack_speed
	return def

# ---------------------------------------------------------------- 消耗品
## 使用 ref(物品栏 / 快捷栏)里的一格消耗品, 用掉一个。
## 要有效果(HP 满了喝药不算)、不在冷却中、人活着且能操作(切换房间的时候不行); 不满足就什么都不改, 返回 false。
func use_consumable(ref: Inventory.Ref) -> bool:
	if is_dead() or input_locked:
		return false
	var stack := inventory.stack_at(ref)
	if stack == null or stack.def.type != ItemDef.Type.CONSUMABLE:
		return false
	var def := stack.def
	if inventory.cooldown_left(def.id) > 0.0:
		return false
	var restored := _apply_effect(def.effect)
	if restored <= 0:
		return false
	inventory.consume(ref)
	if def.cooldown > 0.0:
		inventory.start_cooldown(def)
	item_used.emit(def, restored)
	return true

## 使用消耗品的效果, 返回实际回了多少 HP(0 = 没有效果)
func _apply_effect(effect: Dictionary) -> int:
	var amount := int(effect.get("hp", 0)) + roundi(float(effect.get("hp_pct", 0.0)) * max_hp / 100.0)
	var restored := mini(amount, max_hp - hp)
	if restored > 0:
		hp += restored
	return restored

# ---------------------------------------------------------------- 地上的物品
## 脚边(拾取范围内)最近的、已经落地的一件物品; 没有返回 null。
## 只找和自己在同一个 World 里的(同一个房间 / 场地), 相邻房间里屏幕外的不会隔着墙捡到
func nearest_item() -> GroundItem:
	var world := get_parent()
	if world == null:
		return null
	var best: GroundItem = null
	var best_d := INF
	for node in world.get_children():
		var item := node as GroundItem
		if item == null or not item.settled or item.is_queued_for_deletion():
			continue
		var d := item.global_position - global_position
		if absf(d.x) > PICKUP_RANGE.x or absf(d.y) > PICKUP_RANGE.y:
			continue
		var dist := d.length()
		if dist < best_d:
			best_d = dist
			best = item
	return best

## 按了 X: 捡起脚边最近的一件。物品栏放不下的部分留在地上。返回有没有捡到东西。
## 只要脚边有东西就会发一次 item_picked(哪怕一个都放不下, 界面要提示"物品栏满")
func try_pick_up() -> bool:
	if is_dead():
		return false
	var item := nearest_item()
	if item == null:
		return false
	var def := item.stack.def
	var count: int = item.stack.count
	var left := inventory.add(def, count)
	var taken := count - left
	item_picked.emit(def, taken, left)
	if taken > 0:
		item.take(taken)
	return taken > 0

## 最近的可拾取的物品变了: 脚下的高亮跟着换
func _update_pick_target() -> void:
	var target := null if is_dead() else nearest_item()
	if target == _pick_target:
		return
	if is_instance_valid(_pick_target):
		_pick_target.highlighted = false
	_pick_target = target
	if _pick_target != null:
		_pick_target.highlighted = true

## 把 ref 这一格里的东西整个扔到地上, 落在脚前。返回有没有扔(空格返回 false)
func drop_from_inventory(ref: Inventory.Ref) -> bool:
	var stack := inventory.take(ref)
	if stack == null:
		return false
	GroundItem.toss(get_parent(), arena, global_position, facing, stack)
	return true
