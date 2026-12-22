class_name GroundGold
extends GroundDrop
## 地上的一堆金币: 怪物掉下来的。弹出落地、落点怎么挑在基类 GroundDrop 里(和物品共用一套规则, 互相不压着)。
## 和物品不一样的是捡法(和 DNF 一样): 人物走过去自动捡, 不用按 X(见 Player._collect_gold)。
## 画一小堆金币(配置了图的——shops.json 里 gold 的 image, 任务 44——摆那张图), 下面写多少钱。换房间时收走再放回(Dungeon._stash / _put_back)。
## 程序画的那一堆是按人物 105 高的时候画的: 画的时候整体放大(GameData.PLACEHOLDER_SCALE, 人物现在 288 高); 配了图的按 visual 的 scale

## 这一堆有多少
var amount := 0
## 金币的两种颜色(一枚隔一枚)
const COIN_A := Color("ffd96a")
const COIN_B := Color("f0b43a")
const COIN_EDGE := Color("8a6a1c")

# ---------------------------------------------------------------- 生成
## 从 from(怪物的脚底, 世界坐标)撒到地上: 绕着怪物落一点(基准角随机)。amount <= 0 返回 null
static func scatter(world: Node2D, arena: Arena, from: Vector2, p_amount: int, rng: RandomNumberGenerator = null) -> GroundGold:
	if p_amount <= 0 or world == null:
		return null
	var angle := _randf(rng) * TAU
	var dist := _randf_range(rng, SCATTER_MIN, SCATTER_MAX)
	var want := from + Vector2(cos(angle) * dist, sin(angle) * dist * 0.45)
	return _make(world, arena, from, landing_spot(world, arena, from, want, taken_spots(world)), p_amount, true)

## 直接摆在地上, 不播弹出动画(Dungeon 把离开的房间里没捡的金币放回来时用)
static func place(world: Node2D, arena: Arena, at: Vector2, p_amount: int) -> GroundGold:
	return _make(world, arena, at, at, p_amount, false)

static func _make(world: Node2D, arena: Arena, from: Vector2, target: Vector2, p_amount: int, fly: bool) -> GroundGold:
	var pile := GroundGold.new()
	pile.amount = p_amount
	pile.arena = arena
	world.add_child(pile)
	pile.settle_at(from, target, fly, 0.0)
	return pile

## 拿走 n 个(捡了); 拿光了就把自己释放。没拿光的还剩多少要重画(钱包快满的时候只捡得走一部分, 同 GroundItem.take)
func take(n: int) -> void:
	amount -= n
	if amount <= 0:
		queue_free()
	queue_redraw()

# ---------------------------------------------------------------- 绘制

## 地上摆的是哪张图(任务 44): shops.json 里 gold 的 image; 没配 / 读不出来 = null(程序画的一小堆)
func picture() -> Texture2D:
	return Art.texture(ShopDB.gold_image()) if ShopDB.gold_image() != "" else null

## 配了图的话它画多大(visual 的 scale); 程序画的 / 没写 scale 是 1
func picture_scale() -> Vector2:
	var spec := ShopDB.gold_visual()
	return spec.get("scale", Vector2.ONE) if not spec.is_empty() else Vector2.ONE

## 图(或者程序画的那一堆)立起来多高: 测试 / 截图用
func picture_height() -> float:
	var image := picture()
	return float(image.get_height()) * picture_scale().y if image != null else 10.0 * GameData.PLACEHOLDER_SCALE

func _draw() -> void:
	var font := UiKit.font()
	var k := clampf(1.0 - height / GroundDrop.FLY_HEIGHT, 0.4, 1.0)
	_ellipse(Vector2.ZERO, Vector2(11.0, 4.2) * k * GameData.PLACEHOLDER_SCALE, Color(0.0, 0.0, 0.0, 0.3 * k))
	# 配了图的摆图(按 visual 的 scale, 底边对着脚底), 不画程序画的那一堆
	var image := picture()
	if image != null:
		var s := picture_scale()
		draw_texture_rect(image, Rect2(Vector2(-image.get_width() * s.x * 0.5, -height - image.get_height() * s.y), Vector2(image.get_width(), image.get_height()) * s), false)
	else:
		# 一小堆金币: 底下一排三枚, 上面叠两枚(占位画法那一套坐标, 见文件开头)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(GameData.PLACEHOLDER_SCALE, GameData.PLACEHOLDER_SCALE))
		var base := -height / GameData.PLACEHOLDER_SCALE
		_coin(Vector2(-8.0, base - 3.0), COIN_B)
		_coin(Vector2(8.0, base - 3.0), COIN_B)
		_coin(Vector2(0.0, base - 2.0), COIN_A)
		_coin(Vector2(-4.0, base - 7.0), COIN_A)
		_coin(Vector2(4.0, base - 8.0), COIN_B)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if settled:
		var label := text()
		draw_string_outline(font, Vector2(-60.0, 16.0), label, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 12, 4, Color(0, 0, 0, 0.85))
		draw_string(font, Vector2(-60.0, 16.0), label, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 12, UiKit.KEY)

## 画在金币堆下面的数(测试 / 截图用): 多少钱, 按当前语言的写法(I18n.num)
func text() -> String:
	return "%s G" % I18n.num(amount)

## 一枚(斜着看的)金币: 深色的边 + 本体
func _coin(center: Vector2, color: Color) -> void:
	var r := Vector2(6.0, 3.2)
	draw_colored_polygon(_ellipse_points(center, r), COIN_EDGE)
	draw_colored_polygon(_ellipse_points(center, r - Vector2(1.2, 1.0)), color)

func _ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	draw_colored_polygon(_ellipse_points(center, radius), color)

static func _ellipse_points(center: Vector2, radius: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * float(i) / 16.0
		pts.append(center + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	return pts
