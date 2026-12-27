class_name GroundGold
extends GroundDrop
## 地上的一堆金币: 怪物掉下来的。弹出落地、落点怎么挑在基类 GroundDrop 里(和物品共用一套规则, 互相不压着)。
## 和物品不一样的是捡法(和 DNF 一样): 人物走过去自动捡, 不用按 X(见 Player._collect_gold)。
## 优先自定义大图，默认使用商店实物图集。金额随所在场地的其它名牌自动避让。

var amount := 0
static var _coins: AtlasTexture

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
	pile.mount(pile.picture(), pile.picture_size())
	return pile

## 拿走 n 个(捡了); 拿光了就把自己释放。没拿光的还剩多少要重画(钱包快满的时候只捡得走一部分, 同 GroundItem.take)
func take(n: int) -> void:
	amount -= n
	refresh_label()
	if amount <= 0:
		queue_free()
	queue_redraw()

# ---------------------------------------------------------------- 绘制

## 历史默认金币图换成背包和商店同一枚星纹金币。显式指定的新图仍然优先。
func picture() -> Texture2D:
	var path := ShopDB.gold_image()
	if path != "" and path != "res://assets/drops/gold.png":
		return Art.texture(path)
	if _coins == null:
		_coins = RealmArt.crop(RealmArt.find("loot_icons", "_coins"))
	return _coins if _coins != null else Art.texture(path)

func picture_scale() -> Vector2:
	var pic := picture()
	if pic == null:
		return Vector2.ONE
	var s: Vector2 = ShopDB.gold_visual().get("scale", Vector2.ONE)
	return fit_size(pic.get_size() * s, 54.0) / pic.get_size()

func picture_size() -> Vector2:
	var pic := picture()
	return pic.get_size() * picture_scale() if pic != null else Vector2(38, 26)

func picture_height() -> float:
	return picture_size().y

func caption() -> Dictionary:
	return {"name": text(), "suffix": "", "tint": ShopDB.gold_color(), "rank": -1, "focus": false, "above": false, "key": ""}

func _draw() -> void:
	draw_shadow()
	if image == null:
		# 自定义工程关掉图集且没有金币图时，仍需能辨认这堆钱。
		for i in 4:
			var center := Vector2(0.0, -height - 5.0 * (i + 1))
			draw_colored_polygon(_ellipse_points(center, Vector2(18, 6)), Color("9e581a"))
			draw_colored_polygon(_ellipse_points(center - Vector2(0, 2), Vector2(17, 5)), UiKit.KEY)

## 数额随当前语言分组。自动拾取的金币没有按键提示。
func text() -> String:
	return "%s G" % I18n.num(amount)
