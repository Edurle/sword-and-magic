class_name GroundItem
extends GroundDrop
## 地上的一个物品: 怪物掉下来的, 或者从物品栏里扔出来的。
## 弹出落地、落点怎么挑在基类 GroundDrop 里; 这里管画面和从物品栏扔出来。
## 节点原点 = 物品在地上的落点(和人物 / 怪物一样, 放在房间 / 场地的 World 里参与 Y 排序),
## 实图上限按类别控制，史诗 / 传说保留光柱。名牌、拾取键和数量在 GroundLabels 里统一避让。
## 首次落地、换职业、切语言和改设置时更新关注理由。隐藏只屏蔽显示与拾取，不影响弹落、位置与跨房间保存。

## 武器和自定义图的最长边。
const ICON := 77.0
## 从手里扔出来的落在脚前多远
const TOSS_DISTANCE := 126.0

## 这一堆是什么、有几个
var stack: ItemStack:
	set(value):
		stack = value
		_caption_count = 0
		_revision = -1
		watch_reason = ""
		wish_name = ""
		_hidden = false
		visible = true
## 在玩家的拾取范围内而且是最近的一件: 脚下高亮，名牌显示实际绑定的拾取键
var highlighted := false:
	set(value):
		if highlighted != value:
			highlighted = value
			refresh_label()
			queue_redraw()
## 名字写在图标的上面而不是下面(同一批掉落物里隔一件换一边, 免得名字叠在一起)
var label_above := false:
	set(value):
		if label_above != value:
			label_above = value
			refresh_label()
			queue_redraw()
## 是不是怪物掉的: 是的话捡起来记进这一趟的战利品(见 Player.loot_picked / RunLog)。
## 人物从物品栏扔出来的不是; 换房间时收走再放回, 来路不变(Dungeon._stash / _put_back 带着它)
var dropped := false
var watch_reason := ""
var wish_name := ""
var _filter: LootFilter
var _revision := -1
var _job := ""
var _locale := ""
var _hidden := false
var _caption_locale := ""
var _caption_count := 0
var _name := ""
var _suffix := ""

## 名牌、脚下拾取与首领结算共用。地上装备的词条在拾取前不变，移动时只检查修订号。
func filtered_out(p: Player) -> bool:
	if p == null or not dropped or stack == null or stack.def == null or stack.def.type != ItemDef.Type.EQUIPMENT:
		return false
	if _filter != p.loot_filter or _revision != p.loot_filter.revision or _job != p.class_id or _locale != I18n.current():
		_filter = p.loot_filter
		_revision = _filter.revision
		_job = p.class_id
		_locale = I18n.current()
		var mark := _filter.mark(stack,_job)
		watch_reason = mark.reason
		wish_name = mark.wish
		_hidden = _filter.hiding() and watch_reason.is_empty()
		visible = not _hidden
		if _hidden:
			highlighted = false
		refresh_label()
		queue_redraw()
	return _hidden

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
		var item := _make(world, arena, from, target, stacks[i], true, 0.0, true)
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
	return _make(world, arena, at, at, stack, false, 0.0, dropped)

static func _make(world: Node2D, arena: Arena, from: Vector2, target: Vector2, stack: ItemStack, fly: bool, start_height: float, from_loot := false) -> GroundItem:
	var item := GroundItem.new()
	item.stack = stack
	item.dropped = from_loot
	item.arena = arena
	world.add_child(item)
	item.settle_at(from, target, fly, start_height)
	item.mount(item.picture(), item.picture_size())
	return item

## 从这一堆里拿走 n 个; 拿光了就把自己释放
func take(n: int) -> void:
	stack.count -= n
	refresh_label()
	if stack.count <= 0:
		queue_free()
	queue_redraw()

## 整个被捡起来了, 而且是这一格的对象原样进了物品栏(见 Inventory.add_stack): 这里不能再碰它(物品栏里的是同一个对象), 只把自己从地上收走
func remove() -> void:
	stack = null
	queue_free()

# ---------------------------------------------------------------- 每帧
func _rest() -> void:
	if visible and (_beam() or highlighted):
		queue_redraw()   # 光柱 / 高亮在呼吸

# ---------------------------------------------------------------- 绘制

## 地面实物保留专门配置的大图；其它道具直接取背包、商店同一块精绘图集。
func picture() -> Texture2D:
	if stack == null or stack.def == null:
		return null
	var custom := Art.texture(stack.def.drop) if stack.def.drop != "" else null
	return custom if custom != null else RealmArt.item_icon(stack.def)

func picture_size() -> Vector2:
	var pic := picture()
	if pic == null:
		return Vector2(40, 40)
	var def := stack.def
	if def.drop != "" and pic == Art.texture(def.drop):
		return fit_size(pic.get_size() * def.drop_scale, ICON)
	var limit := 50.0
	if def.type == ItemDef.Type.EQUIPMENT:
		limit = ICON if def.slot == "weapon" else 62.0
	return fit_size(pic.get_size(), limit, true)

## 秘技、代价和触发散件在地面就能辨认，保留稀有度色和装备原名。
func _caption_suffix() -> String:
	if stack.count > 1:
		return " ×" + I18n.num(stack.count)
	var tags := PackedStringArray()
	if stack.sockets.size() > 0:
		tags.append(I18n.f("%d sockets", [stack.sockets.size()]))
	if stack.epic_roll > 0:
		tags.append(EpicMarks.title(stack.def))
	elif stack.def.rarity == "uncommon" and not stack.legacy_roll and not stack.affixes.is_empty():
		tags.append(I18n.f("Affixes %s", [str(stack.affixes.size())]))
	for line in stack.affixes:
		var key := str(GearDB.affix_entry(str(line.get("id",""))).get("stat",""))
		var tag := ""
		if key in SurgeRules.KEYS:
			tag = I18n.t("Triggered")
		elif key in PactAffixes.KEYS:
			tag = I18n.t("Pact")
		elif ArtAffixes.special(key):
			tag = I18n.t("Rare technique")
		if tag != "" and not tags.has(tag):
			tags.append(tag)
	return "" if tags.is_empty() else "  · " + " · ".join(tags)

func caption() -> Dictionary:
	var def := stack.def
	if _caption_count != stack.count or _caption_locale != I18n.current():
		_caption_count = stack.count
		_caption_locale = I18n.current()
		_name = stack.prefix() + GearDB.rolled_name(stack)
		_suffix = _caption_suffix()
	var rank := ItemDB.rarity_rank(def.rarity) + (75 if not wish_name.is_empty() else (50 if not watch_reason.is_empty() else 0))
	return {"name": _name, "suffix": _suffix, "reason":watch_reason,"tracked":not wish_name.is_empty(),
		"tint": ItemDB.rarity_color(def.rarity), "rank": 100 if highlighted else rank,
		"above": label_above, "focus": highlighted, "key": SkillDB.action_key("pick_up") if highlighted else ""}

func _draw() -> void:
	if stack == null or stack.def == null:
		return
	draw_shadow()
	if not settled:
		return
	var tint := ItemDB.rarity_color(stack.def.rarity)
	if _beam():
		_draw_beam(tint)
	var rank := ItemDB.rarity_rank(stack.def.rarity)
	if rank >= ItemDB.RANK_RARE or highlighted:
		var radius := Vector2(_size.x * 0.54 + 3.0, 10.0)
		draw_colored_polygon(_ellipse_points(Vector2.ZERO, radius), Color(tint, 0.27))
		var points := _ellipse_points(Vector2.ZERO, radius)
		points.append(points[0])
		draw_polyline(points, Color(tint, 0.88), 1.5, true)
	if highlighted:
		var pulse := 1.0 + 0.05 * sin(_time * 5.0)
		var ring := _ellipse_points(Vector2.ZERO, Vector2(_size.x * 0.6 + 8.0, 14.0) * pulse)
		ring.append(ring[0])
		draw_polyline(ring, UiKit.KEY, 2.0, true)

## 史诗和传说保留两层收尖的光柱，亮度随呼吸变化。高度低于人物胸口，避免挡住出招提示。
func _beam() -> bool:
	return stack != null and ItemDB.rarity_rank(stack.def.rarity) >= ItemDB.RANK_EPIC

func _draw_beam(tint: Color) -> void:
	var breath := 0.5 + 0.5 * sin(_time * 2.4)
	var top := -156.0 - breath * 8.0
	for half: float in [22.0, 8.0]:
		var base := Color(tint, (0.32 if half > 10 else 0.74) + 0.08 * breath)
		var tip := Color(tint, 0.0)
		draw_polygon(PackedVector2Array([Vector2(-half, 0), Vector2(half, 0), Vector2(half * 0.2, top), Vector2(-half * 0.2, top)]),
			PackedColorArray([base, base, tip, tip]))
	var at := Vector2(0.0, top * 0.74)
	draw_colored_polygon(PackedVector2Array([at + Vector2.UP * 13, at + Vector2.RIGHT * 4, at + Vector2.DOWN * 13, at + Vector2.LEFT * 4]),
		tint.lightened(0.5))
