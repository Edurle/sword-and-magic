class_name GroundItem
extends GroundDrop
## 地上的一个物品: 怪物掉下来的, 或者从物品栏里扔出来的。
## 弹出落地、落点怎么挑在基类 GroundDrop 里; 这里管画面和从物品栏扔出来。
## 节点原点 = 物品在地上的落点(和人物 / 怪物一样, 放在房间 / 场地的 World 里参与 Y 排序),
## 画面上从落点往上画图标, 名字(稀有度的颜色)写在下面, 史诗 / 传说再画一道光柱。
## 拾取由 Player 负责(nearest_item / try_pick_up), 这里只管显示。

## 图标画多大(没配掉落图的摆它), 名字的字号。图标跟着人物放大(占位的图标是按人物 105 高的时候定的), 名字是界面的字
const ICON := 77.0
const NAME_SIZE := 14
## 掉落图 / 图标下面的影子和高亮圈(占位画法那一套坐标): 画的时候乘 PLACEHOLDER_SCALE
const SHADOW := Vector2(11.0, 4.5)
const HALO := Vector2(17.0, 7.0)
## 名字上面的 X 键帽多大(跟着图标一起大)
const BADGE := Rect2(-22.0, 0.0, 44.0, 44.0)
## 从手里扔出来的落在脚前多远
const TOSS_DISTANCE := 126.0

## 这一堆是什么、有几个
var stack: ItemStack = null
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

# ---------------------------------------------------------------- 生成
## 把 stacks 从 from(怪物的脚底, 世界坐标)撒到地上: 绕着一圈均匀散开(基准角随机, 纵深方向散得比横向近)。
## 落点之间、和地上已有的东西之间都留开距离。world = 房间 / 场地的 World; rng 不传就用全局的随机数。返回生成出来的节点
static func scatter(world: Node2D, arena: Arena, from: Vector2, stacks: Array[ItemStack], rng: RandomNumberGenerator = null) -> Array[GroundItem]:
	var result: Array[GroundItem] = []
	var n := stacks.size()
	if n == 0 or world == null:
		return result
	var taken := taken_spots(world)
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
	var want := from + Vector2(float(facing) * TOSS_DISTANCE, 22.0)
	return _make(world, arena, from, landing_spot(world, arena, from, want, taken_spots(world)), stack, true, 121.0)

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
	item.settle_at(from, target, fly, start_height)
	return item

## 从这一堆里拿走 n 个; 拿光了就把自己释放
func take(n: int) -> void:
	stack.count -= n
	if stack.count <= 0:
		queue_free()
	queue_redraw()

## 整个被捡起来了, 而且是这一格的对象原样进了物品栏(见 Inventory.add_stack): 这里不能再碰它(物品栏里的是同一个对象), 只把自己从地上收走
func remove() -> void:
	stack = null
	queue_free()

# ---------------------------------------------------------------- 每帧
func _rest() -> void:
	if _beam() or highlighted:
		queue_redraw()   # 光柱 / 高亮在呼吸

# ---------------------------------------------------------------- 绘制

## 地上摆的是哪张图(任务 44): 道具配了掉落图的就是它(按原尺寸), 没配的是图标; 都没有 = null
func picture() -> Texture2D:
	var drop_tex: Texture2D = Art.texture(stack.def.drop) if stack.def.drop != "" else null
	return drop_tex if drop_tex != null else UiKit.icon(stack.def.icon)

func _draw() -> void:
	if stack == null or stack.def == null:
		return
	var def := stack.def
	var tint := ItemDB.rarity_color(def.rarity)
	var font := UiKit.font()
	if _beam():
		_draw_beam(tint)
	# 影子: 飞得越高越小越淡
	var k := clampf(1.0 - height / GroundDrop.FLY_HEIGHT, 0.4, 1.0) * GameData.PLACEHOLDER_SCALE
	_ellipse(Vector2.ZERO, SHADOW * k, Color(0.0, 0.0, 0.0, 0.32 * k))
	if highlighted and settled:
		var pulse := 1.0 + 0.08 * sin(_time * 6.0)
		_ellipse_line(Vector2.ZERO, HALO * pulse * GameData.PLACEHOLDER_SCALE, UiKit.KEY)
	# 掉落图(任务 44, 配置里的 drop): 按 drop 的 scale、底边对着脚底; 没配的还是图标(缩成一格大小)
	var tex := picture()
	var drop_pic: Texture2D = tex if def.drop != "" else null
	var pic_h := float(drop_pic.get_height()) * def.drop_scale.y if drop_pic != null else ICON
	var pic_w := float(drop_pic.get_width()) * def.drop_scale.x if drop_pic != null else ICON
	var top := -height - pic_h
	if drop_pic != null:
		draw_texture_rect(drop_pic, Rect2(Vector2(-pic_w * 0.5, top), Vector2(pic_w, pic_h)), false)
	elif tex != null:
		draw_texture_rect(tex, Rect2(Vector2(-ICON * 0.5, top), Vector2(ICON, ICON)), false)
	if stack.count > 1:
		var text := str(stack.count)
		draw_string_outline(font, Vector2(pic_w * 0.5 - 1.0, -height - 3.0), text, HORIZONTAL_ALIGNMENT_RIGHT, pic_w + 2.0, 18, 4, Color(0, 0, 0, 0.9))
		draw_string(font, Vector2(pic_w * 0.5 - 1.0, -height - 3.0), text, HORIZONTAL_ALIGNMENT_RIGHT, pic_w + 2.0, 18, UiKit.TEXT)
	# 名字(稀有度的颜色; 强化过的前面带等级): 落地之后才写 —— 刚弹出来的时候几件东西还挨在一起, 写了会叠
	if settled:
		var label_y := top - 5.0 if label_above else 16.0
		var name := stack.prefix() + I18n.t(def.display_name)
		var half := maxf(150.0, font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x * 0.5 + 10.0)
		draw_string_outline(font, Vector2(-half, label_y), name, HORIZONTAL_ALIGNMENT_CENTER, half * 2.0, NAME_SIZE, 4, Color(0, 0, 0, 0.85))
		draw_string(font, Vector2(-half, label_y), name, HORIZONTAL_ALIGNMENT_CENTER, half * 2.0, NAME_SIZE, tint)
		if highlighted:
			UiKit.draw_key_badge(self, Rect2(BADGE.position + Vector2(0.0, label_y - 96.0 if label_above else top - 60.0), BADGE.size), SkillDB.action_key("pick_up"))

## 史诗 / 传说: 一道往上淡出的光柱, 轻轻呼吸(DNF 的"闪光")
func _beam() -> bool:
	return stack != null and ItemDB.rarity_rank(stack.def.rarity) >= ItemDB.RANK_EPIC

func _draw_beam(tint: Color) -> void:
	var breath := 0.5 + 0.5 * sin(_time * 2.4)
	var half := (7.0 + 2.0 * breath) * GameData.PLACEHOLDER_SCALE
	var top := -210.0 * GameData.PLACEHOLDER_SCALE
	draw_polygon(PackedVector2Array([Vector2(-half, -3.0), Vector2(half, -3.0), Vector2(half * 0.3, top), Vector2(-half * 0.3, top)]),
		PackedColorArray([Color(tint, 0.55 + 0.15 * breath), Color(tint, 0.55 + 0.15 * breath), Color(tint, 0.0), Color(tint, 0.0)]))
	draw_circle(Vector2.ZERO, 26.0 * GameData.PLACEHOLDER_SCALE, Color(tint, 0.14 + 0.06 * breath))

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
