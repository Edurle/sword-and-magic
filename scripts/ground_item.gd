class_name GroundItem
extends Node2D
## 地上的一个物品: 怪物掉下来的, 或者从物品栏里扔出来的。
## 节点原点 = 物品在地上的落点(和人物 / 怪物一样, 放在房间 / 场地的 World 里参与 Y 排序),
## 画面上从落点往上画图标, 名字(稀有度的颜色)写在下面, 史诗 / 传说再画一道光柱。
## 拾取由 Player 负责(nearest_item / try_pick_up), 这里只管显示和弹出落地的动画。
##
## 弹出是参数化的: 从起点沿抛物线飞到落点(落点先算好: 在地面里、避开障碍和已有的落点), 落地小弹一下后停住。
## 不用物理速度也不用 Tween: 节点随时可以释放, Dungeon 换房间时能把地上的东西收走、回来再原样摆下。

## 飞到落点用多久 / 最高飞多高; 落地后小弹一下用多久 / 弹多高(秒 / 像素)
const FLY_TIME := 0.42
const FLY_HEIGHT := 46.0
const BOUNCE_TIME := 0.18
const BOUNCE_HEIGHT := 9.0
## 图标画多大, 名字的字号
const ICON := 28.0
const NAME_SIZE := 12
## 怪物掉的东西撒多远(离怪物的脚底); 从手里扔出来的落在脚前多远
const SCATTER_MIN := 55.0
const SCATTER_MAX := 95.0
const TOSS_DISTANCE := 46.0
## 落点离地面边缘至少留多少(横向, 纵深)
const EDGE_MARGIN := Vector2(24.0, 10.0)
## 落点附近这一小块里不能有障碍(宽 x 纵深), 否则人走不进去
const CLEAR_SPOT := Vector2(20.0, 12.0)
## 几件东西的落点之间至少离多远: 名字写在物品下面, 离得太近名字会叠在一起
const MIN_GAP := 46.0
## 兜底细找落点时, 每一档距离绕一圈分几步
const SEARCH_STEPS := 24

## 这一堆是什么、有几个
var stack: ItemStack = null
## 所在的房间 / 场地: 弹出时把落点夹在它的地面里
var arena: Arena = null
## 离地高度(弹出动画用)
var height := 0.0
## 已经落地停稳, 可以捡了
var settled := true:
	set(value):
		settled = value
		queue_redraw()
## 在玩家的拾取范围内而且是最近的一件: 脚下高亮 + 头顶的 X 键帽
var highlighted := false:
	set(value):
		if highlighted != value:
			highlighted = value
			queue_redraw()
## 名字写在图标的上面而不是下面(同一批掉落物里隔一件换一边, 免得名字叠在一起)
var label_above := false:
	set(value):
		if label_above != value:
			label_above = value
			queue_redraw()
## 是不是怪物掉的: 是的话捡起来记进这一趟的战利品(见 Player.loot_picked / RunLog)。
## 人物从物品栏扔出来的不是; 换房间时收走再放回, 来路不变(Dungeon._stash / _put_back 带着它)
var dropped := false

## 弹出动画: 起点 / 落点(都是世界坐标)/ 起点的高度 / 已经飞了多久; _flight < 0 = 没在飞
var _from := Vector2.ZERO
var _target := Vector2.ZERO
var _start_height := 0.0
var _flight := -1.0
## 光柱和高亮呼吸用的时间
var _time := 0.0

# ---------------------------------------------------------------- 生成
## 把 stacks 从 from(怪物的脚底, 世界坐标)撒到地上: 绕着一圈均匀散开(基准角随机, 纵深方向散得比横向近)。
## 落点之间、和地上已有的东西之间都留开距离。world = 房间 / 场地的 World; rng 不传就用全局的随机数。返回生成出来的节点
static func scatter(world: Node2D, arena: Arena, from: Vector2, stacks: Array[ItemStack], rng: RandomNumberGenerator = null) -> Array[GroundItem]:
	var result: Array[GroundItem] = []
	var n := stacks.size()
	if n == 0 or world == null:
		return result
	var taken := _taken_spots(world)
	var base := _randf(rng) * TAU
	for i in n:
		var angle := base + TAU * float(i) / float(n)
		var dist := _randf_range(rng, SCATTER_MIN, SCATTER_MAX)
		var want := from + Vector2(cos(angle) * dist, sin(angle) * dist * 0.45)
		var target := landing_spot(world, arena, from, want, taken)
		taken.append(target)
		var item := _make(world, arena, from, target, stacks[i], true, 0.0)
		item.dropped = true
		# 同一批里隔一件把名字写到图标上面: 东西挨得近的时候名字不至于叠在一起
		item.label_above = i % 2 == 1
		result.append(item)
	return result

## 从手里扔出来: 从人物的高度落到脚前一点(面朝的方向)
static func toss(world: Node2D, arena: Arena, from: Vector2, facing: int, stack: ItemStack) -> GroundItem:
	var want := from + Vector2(float(facing) * TOSS_DISTANCE, 8.0)
	return _make(world, arena, from, landing_spot(world, arena, from, want, _taken_spots(world)), stack, true, 44.0)

## 直接摆在地上, 不播弹出动画(Dungeon 把离开的房间里没捡的东西放回来时用)。dropped = 它原来是不是怪物掉的
static func place(world: Node2D, arena: Arena, at: Vector2, stack: ItemStack, dropped := false) -> GroundItem:
	var item := _make(world, arena, at, at, stack, false, 0.0)
	item.dropped = dropped
	return item

static func _make(world: Node2D, arena: Arena, from: Vector2, target: Vector2, stack: ItemStack, fly: bool, start_height: float) -> GroundItem:
	var item := GroundItem.new()
	item.stack = stack
	item.arena = arena
	world.add_child(item)
	item.global_position = from
	if fly:
		item.settled = false
		item._from = from
		item._target = target
		item._start_height = start_height
		item._flight = 0.0
	return item

## 这一堆的落点(世界坐标)。还在飞的时候是将要落到的地方
func landing_point() -> Vector2:
	return _target if not settled else global_position

## 这个 World 里地上的东西已经占了哪些落点(还在飞的算它将要落到的地方)
static func _taken_spots(world: Node2D) -> Array[Vector2]:
	var taken: Array[Vector2] = []
	for node in world.get_children():
		if node is GroundItem:
			taken.append(node.landing_point())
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
		var p := _clamp_to_ground(arena, from + Vector2(CLEAR_SPOT.x + 6.0, 0.0).rotated(PI * 0.25 * float(i)))
		if _fits(arena, battle, p, taken):
			return p
	for dist: float in [46.0, 62.0, 78.0, 95.0, 115.0, 140.0]:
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

## 从这一堆里拿走 n 个; 拿光了就把自己释放
func take(n: int) -> void:
	stack.count -= n
	if stack.count <= 0:
		queue_free()
	queue_redraw()

# ---------------------------------------------------------------- 每帧
func _process(delta: float) -> void:
	_time += delta
	if _flight >= 0.0:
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
	elif _beam() or highlighted:
		queue_redraw()   # 光柱 / 高亮在呼吸

# ---------------------------------------------------------------- 绘制
func _draw() -> void:
	if stack == null or stack.def == null:
		return
	var def := stack.def
	var tint := ItemDB.rarity_color(def.rarity)
	var font := ThemeDB.fallback_font
	if _beam():
		_draw_beam(tint)
	# 影子: 飞得越高越小越淡
	var k := clampf(1.0 - height / 160.0, 0.4, 1.0)
	_ellipse(Vector2.ZERO, Vector2(11.0, 4.5) * k, Color(0.0, 0.0, 0.0, 0.32 * k))
	if highlighted and settled:
		var pulse := 1.0 + 0.08 * sin(_time * 6.0)
		_ellipse_line(Vector2.ZERO, Vector2(17.0, 7.0) * pulse, UiKit.KEY)
	# 图标
	var top := -height - ICON
	var tex := UiKit.icon(def.icon)
	if tex != null:
		draw_texture_rect(tex, Rect2(Vector2(-ICON * 0.5, top), Vector2(ICON, ICON)), false)
	if stack.count > 1:
		var text := str(stack.count)
		draw_string_outline(font, Vector2(-ICON * 0.5 - 1.0, -height - 3.0), text, HORIZONTAL_ALIGNMENT_RIGHT, ICON + 2.0, 13, 4, Color(0, 0, 0, 0.9))
		draw_string(font, Vector2(-ICON * 0.5 - 1.0, -height - 3.0), text, HORIZONTAL_ALIGNMENT_RIGHT, ICON + 2.0, 13, UiKit.TEXT)
	# 名字(稀有度的颜色): 落地之后才写 —— 刚弹出来的时候几件东西还挨在一起, 写了会叠
	if settled:
		var label_y := top - 5.0 if label_above else 16.0
		var name := I18n.t(def.display_name)
		draw_string_outline(font, Vector2(-90.0, label_y), name, HORIZONTAL_ALIGNMENT_CENTER, 180.0, NAME_SIZE, 4, Color(0, 0, 0, 0.85))
		draw_string(font, Vector2(-90.0, label_y), name, HORIZONTAL_ALIGNMENT_CENTER, 180.0, NAME_SIZE, tint)
		if highlighted:
			_draw_key_badge(font, label_y - 22.0 if label_above else top - 6.0)

## 史诗 / 传说: 一道往上淡出的光柱, 轻轻呼吸(DNF 的"闪光")
func _beam() -> bool:
	return stack != null and ItemDB.rarity_rank(stack.def.rarity) >= ItemDB.RANK_EPIC

func _draw_beam(tint: Color) -> void:
	var breath := 0.5 + 0.5 * sin(_time * 2.4)
	var half := 7.0 + 2.0 * breath
	var top := -210.0
	draw_polygon(PackedVector2Array([Vector2(-half, -3.0), Vector2(half, -3.0), Vector2(half * 0.3, top), Vector2(-half * 0.3, top)]),
		PackedColorArray([Color(tint, 0.55 + 0.15 * breath), Color(tint, 0.55 + 0.15 * breath), Color(tint, 0.0), Color(tint, 0.0)]))
	draw_circle(Vector2.ZERO, 26.0, Color(tint, 0.14 + 0.06 * breath))

## 头顶上的 X 键帽: 按 X 拾取。y = 键帽的底边
func _draw_key_badge(font: Font, y: float) -> void:
	var r := Rect2(-8.0, y - 16.0, 16.0, 16.0)
	draw_rect(r, Color(0.07, 0.08, 0.12, 0.92))
	draw_rect(r, UiKit.KEY, false, 1.0)
	draw_string(font, Vector2(r.position.x, r.position.y + 12.0), "X", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, UiKit.KEY)

func _ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	draw_colored_polygon(_ellipse_points(center, radius), color)

func _ellipse_line(center: Vector2, radius: Vector2, color: Color) -> void:
	var pts := _ellipse_points(center, radius)
	pts.append(pts[0])
	draw_polyline(pts, color, 1.5, true)

static func _ellipse_points(center: Vector2, radius: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 24:
		var a := TAU * float(i) / 24.0
		pts.append(center + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	return pts
