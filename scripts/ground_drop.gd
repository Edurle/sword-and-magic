class_name GroundDrop
extends Node2D
## 地上掉下来的一堆东西的公共部分: 物品(GroundItem)和金币(GroundGold)都从它长出来。
## 管的是"从起点沿抛物线弹到落点, 落地小弹一下后停稳"和"落点怎么挑"; 画什么、怎么捡在子类里。
##
## 节点原点 = 落点(和人物 / 怪物一样, 放在房间 / 场地的 World 里参与 Y 排序), 画面从落点往上画。
## 不用物理速度也不用 Tween: 节点随时可以释放, Dungeon 换房间时能把地上的东西收走、回来再原样摆下。
## 落稳之前(settled = false)不能捡。

## 飞到落点用多久 / 最高飞多高; 落地后小弹一下用多久 / 弹多高(秒 / 像素)
const FLY_TIME := 0.42
const FLY_HEIGHT := 126.0
const BOUNCE_TIME := 0.18
const BOUNCE_HEIGHT := 25.0
## 怪物掉的东西撒多远(离怪物的脚底)
const SCATTER_MIN := 151.0
const SCATTER_MAX := 261.0
## 落点离地面边缘至少留多少(横向, 纵深)
const EDGE_MARGIN := Vector2(66.0, 20.0)
## 落点附近这一小块里不能有障碍(宽 x 纵深), 否则人走不进去
const CLEAR_SPOT := Vector2(55.0, 24.0)
## 几堆东西的落点之间至少离多远: 物品的名字写在它下面, 离得太近名字会叠在一起
const MIN_GAP := 126.0
## 兜底细找落点时, 每一档距离绕一圈分几步
const SEARCH_STEPS := 24

## 所在的房间 / 场地: 弹出时把落点夹在它的地面里
var arena: Arena = null
## 离地高度(弹出动画用)
var height := 0.0
## 已经落地停稳, 可以捡了
var settled := true:
	set(value):
		settled = value
		queue_redraw()

## 弹出动画: 起点 / 落点(都是世界坐标)/ 起点的高度 / 已经飞了多久; _flight < 0 = 没在飞
var _from := Vector2.ZERO
var _target := Vector2.ZERO
var _start_height := 0.0
var _flight := -1.0
## 在这个世界上待了多久(呼吸 / 闪动的东西用它)
var _time := 0.0

# ---------------------------------------------------------------- 生成
## 摆好落点。fly = true: 现在在 from、沿抛物线飞到 target(从 start_height 的高度往下掉); false: 直接躺在 target 上。
## 要在加进场景树之后调用(落点是世界坐标)
func settle_at(from: Vector2, target: Vector2, fly: bool, start_height: float) -> void:
	_target = target
	global_position = from if fly else target
	if fly:
		settled = false
		_from = from
		_start_height = start_height
		_flight = 0.0

## 这一堆的落点(世界坐标)。还在飞的时候是将要落到的地方
func landing_point() -> Vector2:
	return _target if not settled else global_position

## 这个 World 里地上的东西(物品 + 金币)已经占了哪些落点(还在飞的算它将要落到的地方)
static func taken_spots(world: Node2D) -> Array[Vector2]:
	var taken: Array[Vector2] = []
	for node in world.get_children():
		if node is GroundDrop:
			taken.append((node as GroundDrop).landing_point())
	return taken

## 落点: 先按想要的方向(want); 落到地面外 / 压着障碍 / 离已有的落点太近, 就每次转 45 度换个方向试一整圈
## (怪物死在墙角时东西会朝屋里散, 而不是全被夹到角落里), 再近一圈重试; 都不行再每隔 15 度、由近到远细找
## (墙角里前两遍的候选位大半在地面外, 剩下几处又被同批的东西占着时, 这里还能找到空位);
## 都不行就落在 from 旁边一点, 再不行就落在 from 上。taken = 要避开的落点
static func landing_spot(world: Node2D, arena: Arena, from: Vector2, want: Vector2, taken: Array[Vector2] = []) -> Vector2:
	var battle: BattleSpace = world.get_tree().get_first_node_in_group("battle_space") as BattleSpace if world.is_inside_tree() else null
	var offset := want - from
	for reach: float in [1.0, 0.6]:
		for i in 8:
			var p := from + offset.rotated(PI * 0.25 * float(i)) * reach
			if _fits(arena, battle, p, taken):
				return p
	for i in 8:
		var p := _clamp_to_ground(arena, from + Vector2(CLEAR_SPOT.x + 16.0, 0.0).rotated(PI * 0.25 * float(i)))
		if _fits(arena, battle, p, taken):
			return p
	for dist: float in [126.0, 170.0, 214.0, 261.0, 315.0, 384.0]:
		for i in SEARCH_STEPS:
			var p := _clamp_to_ground(arena, from + Vector2(dist, 0.0).rotated(TAU * float(i) / float(SEARCH_STEPS)))
			if _fits(arena, battle, p, taken):
				return p
	return _clamp_to_ground(arena, from)

## 落点在地面里(离边缘留 EDGE_MARGIN)、不压障碍、离已有的落点够远
static func _fits(arena: Arena, battle: BattleSpace, p: Vector2, taken: Array[Vector2]) -> bool:
	if arena != null and not _ground_inner(arena).has_point(p):
		return false
	if not _clear(battle, p):
		return false
	for t in taken:
		if t.distance_to(p) < MIN_GAP:
			return false
	return true

## 地面靠里的一圈(离边缘留 EDGE_MARGIN)
static func _ground_inner(arena: Arena) -> Rect2:
	var r := arena.ground_rect()
	return Rect2(r.position + EDGE_MARGIN, r.size - EDGE_MARGIN * 2.0)

## 夹进地面靠里的一圈
static func _clamp_to_ground(arena: Arena, p: Vector2) -> Vector2:
	return p.clamp(_ground_inner(arena).position, _ground_inner(arena).end) if arena != null else p

static func _clear(battle: BattleSpace, p: Vector2) -> bool:
	return battle == null or battle.first_obstacle(Rect2(p - CLEAR_SPOT * 0.5, CLEAR_SPOT)) == null

static func _randf(rng: RandomNumberGenerator) -> float:
	return rng.randf() if rng != null else randf()

static func _randf_range(rng: RandomNumberGenerator, a: float, b: float) -> float:
	return rng.randf_range(a, b) if rng != null else randf_range(a, b)

# ---------------------------------------------------------------- 每帧
func _process(delta: float) -> void:
	_time += delta
	if _flight < 0.0:
		_rest()
		return
	_flight += delta
	if _flight < FLY_TIME:
		var k := _flight / FLY_TIME
		global_position = _from.lerp(_target, k)
		# 抛物线: 高度从起点的高度落下来, 中间拱起 FLY_HEIGHT
		height = lerpf(_start_height, 0.0, k) + FLY_HEIGHT * 4.0 * k * (1.0 - k)
	elif _flight < FLY_TIME + BOUNCE_TIME:
		var k := (_flight - FLY_TIME) / BOUNCE_TIME
		height = BOUNCE_HEIGHT * 4.0 * k * (1.0 - k)
	else:
		global_position = _target
		height = 0.0
		_flight = -1.0
		settled = true
	queue_redraw()

## 落稳之后每一帧: 子类有在呼吸 / 闪动的东西(物品的光柱、高亮)就在这里重画自己
func _rest() -> void:
	pass
