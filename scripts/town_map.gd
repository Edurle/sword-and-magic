class_name TownMap
extends Control
## 城镇小地图(画在右上角的面板里, 见 HUD._build_town_panel): 城镇的每个街区画成一个方块, 按它在地图上的格子摆
## (位置和真实布局对得上: 上面一排的街区在上面, 左边的在左边); 走得通的两个街区之间连一条线——两边都有出口才连得上
## (见 PlaceMap.can_walk): 开放的街道是粗线, 门洞 / 台阶是细线。
## 城镇是安全区, 一开始就全画出来(没有地城小地图那种"走过的才亮"); 当前的街区涂金色。
## 街区里有什么用记号标在方块上, 横向位置和它在街区里的真实位置成比例:
##   - 通向区域的门(立在街区的后墙脚下): 方块的上沿, 一个朝上的箭头, 颜色 = 那个区域在世界地图上的颜色
##   - 开店的 NPC: 方块的下沿, 深色的圆 + 金色的 $
##   - 有任务上的事的 NPC(头顶带着任务记号的, 见 Prop.quest_mark): 方块的正中那一行, 一个任务记号(能接的金色 ! / 能交的金色 ? / 接着还没够的灰 ?)
## 都读 entries(place): 它是"街区里有什么"的唯一出处, 面板下面写的那几行也读它。
## 鼠标停在哪个街区上, 那个方块描一圈白边。焦点(停着的那个街区, 没停 = 当前的街区)变了就发 focus_changed,
## 面板下面写它的名字和里面有什么。不接鼠标: 鼠标位置每帧轮询(和怪物头顶的信息一个做法)。
## 方块里不写字, 所以换语言不用重画。

## 一个街区的方块最多画多大(像素), 和地城小地图一样大(Minimap.CELL_MAX)。3 行的城镇 124 高:
## 面板(标题 + 小地图 + 街区名 + 至少 3 行)的底边留在 280, 不压右下角的物品栏窗口(顶在 y = 294)
const CELL_MAX := 36.0
## 方块之间隔多少: 连线只在这一段里露出来
const GAP := 8.0
const FILL := Color("3a4154")
const CURRENT := Color("ffd96a")
const CURRENT_EDGE := Color("fff2c2")
const HOVER_EDGE := Color("e8ecf6")
const LINK := Color("4c5570")
## 开放的街道 / 门洞(台阶)的连线多粗
const LINK_OPEN := 5.0
const LINK_DOOR := 2.5
## 记号的中心离方块的边多远; 门的箭头是宽 MARK、高 MARK 的三角形, 商店的圆半径是 MARK 的一半, 任务记号是 UiKit.draw_quest_mark 的 QUEST_MARK_K 倍
const MARK_INSET := 7.0
const MARK := 11.0
const QUEST_MARK_K := 0.8
const SHOP_DISC := Color("2a2013")
const SHOP_COIN := Color("ffd96a")

enum EntryKind {
	GATE,   ## 通向区域的门
	SHOP,   ## 开店的 NPC
	QUEST,  ## 有任务上的事的 NPC(头顶带着任务记号)
}

## 焦点换了(鼠标停到别的街区上 / 从街区上移开 / 换了街区 / 换了地图): 参数是新的焦点街区
signal focus_changed(place: Place)

## 画的是哪个城镇; null = 不在城镇里
var map: PlaceMap = null:
	set(value):
		map = value
		_hovered = null
		_current = null
## 鼠标停着的街区(null = 没停在街区上) / 上一次发信号时的当前街区
var steps: Array[Vector2i] = []
var _hovered: Place = null
var _current: Place = null

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_delta: float) -> void:
	queue_redraw()
	# 换了地图 / 换了地点之后, 记着的那个街区已经释放了
	if not is_instance_valid(_hovered):
		_hovered = null
	if not is_instance_valid(_current):
		_current = null
	# 小地图被开着的窗口盖住的时候(HUD 让位把它藏了起来)鼠标停的是那个窗口, 不算停在街区上
	var hovered := place_at(get_local_mouse_position()) if is_visible_in_tree() else null
	var current := current_place()
	if hovered == _hovered and current == _current:
		return
	_hovered = hovered
	_current = current
	focus_changed.emit(focus())

## 现在有没有一个画得出来的城镇
func has_map() -> bool:
	return map != null and is_instance_valid(map) and map.def != null and map.def.layout != null

## 人物现在所在的街区(不在城镇里为 null)
func current_place() -> Place:
	if not has_map() or not is_instance_valid(map.current):
		return null
	return map.current

## 鼠标停着的街区(没停在街区上为 null)
func hovered() -> Place:
	return _hovered

## 小地图现在说的是哪个街区: 鼠标停着的那个, 没停 = 当前的街区(不在城镇里为 null)
func focus() -> Place:
	return _hovered if _hovered != null else current_place()

## pos(这个控件的坐标)落在哪个街区的方块上, 没有返回 null
func place_at(pos: Vector2) -> Place:
	if not has_map():
		return null
	for p in map.places:
		if cell_rect(p.cell).has_point(pos):
			return p
	return null

## 方块多大、整个城镇从哪里画起: {"cell": 方块的边长, "pitch": 方块 + 缝, "origin": 左上角那一格的方块的位置, "bounds": 城镇占的格子}。
## 城镇比控件大的时候方块跟着缩小; 不大的时候(方块最大 CELL_MAX)整个城镇在控件里居中
func layout() -> Dictionary:
	var b: Rect2i = map.def.layout.bounds() if has_map() else Rect2i(0, 0, 1, 1)
	var cols := maxi(b.size.x, 1)
	var rows := maxi(b.size.y, 1)
	var cs := minf(CELL_MAX, minf((size.x - GAP * float(cols - 1)) / float(cols), (size.y - GAP * float(rows - 1)) / float(rows)))
	cs = maxf(cs, 1.0)
	var origin := (size - Vector2(cols, rows) * cs - Vector2(cols - 1, rows - 1) * GAP) * 0.5
	return {"cell": cs, "pitch": cs + GAP, "origin": origin, "bounds": b}

## cell 这个格子的方块(这个控件的坐标)
func cell_rect(c: Vector2i) -> Rect2:
	var l := layout()
	var b: Rect2i = l["bounds"]
	var at: Vector2 = l["origin"] + (Vector2(c) - Vector2(b.position)) * float(l["pitch"])
	return Rect2(at, Vector2(l["cell"], l["cell"]))

## 画出来的连线, 每一对街区只算一次: [{"from": 这边的格子, "to": 那头的格子, "dir": 方向, "open": 是不是开放的街道}]。
## 相邻但走不过去的(有一边没有出口)不在里面
func links() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not has_map():
		return result
	for c in map.def.layout.cells:
		for dir: int in [DungeonLayout.Dir.RIGHT, DungeonLayout.Dir.DOWN]:
			if map.can_walk(c, dir):
				result.append({"from": c, "to": DungeonLayout.step(c, dir), "dir": dir, "open": map.def.place_at(c).exit_in(dir).is_open()})
	return result

## 街区 place 里有什么, 先是门(按从左到右)、再是商店(按店员摆放的顺序)、最后是有任务上的事的 NPC(按摆放的顺序):
## [{"kind": GATE, "portal": 门, "area": 它通向的区域}, {"kind": SHOP, "npc": 店员, "shop": 它开的商店},
##  {"kind": QUEST, "npc": 这个 NPC, "mark": 它头顶的任务记号(QuestLog.Mark)}]。
## 只列有用途的: 通向世界地图里没有的区域的门不列(走进去也没反应), 没有功能的 NPC 不列。
## 任务记号由 Game 在人物所在的街区里每帧刷(别的街区里的 NPC 等人物走过去的第一帧才有), 这里只照着画
func entries(place: Place) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if place == null:
		return result
	for portal in place.portals:
		var area := WorldDB.area(portal.target_id)
		if area != null:
			result.append({"kind": EntryKind.GATE, "portal": portal, "area": area})
	for npc in place.keepers():
		var shop := ShopDB.shop(npc.shop)
		if shop != null:
			result.append({"kind": EntryKind.SHOP, "npc": npc, "shop": shop})
	for npc in place.npcs():
		if npc.quest_mark != QuestLog.Mark.NONE:
			result.append({"kind": EntryKind.QUEST, "npc": npc, "mark": npc.quest_mark})
	return result

## 街区里的某一样在面板下面写成的一行(已翻译): "Gate   Grand Woods" / "Shop   Forge" / "Quest   Guard"
static func entry_text(e: Dictionary) -> String:
	if e["kind"] == EntryKind.GATE:
		return I18n.f("Gate   %s", [I18n.t((e["area"] as GameData.AreaDef).display_name)])
	if e["kind"] == EntryKind.QUEST:
		return I18n.f("Quest   %s", [TownDB.npc_name((e["npc"] as Prop).npc)])
	return I18n.f("Shop   %s", [I18n.t((e["shop"] as ShopDB.Shop).display_name)])

## 某一样的记号画在方块的哪里(这个控件的坐标): 门在方块的上沿(后墙脚下), 商店在下沿, 任务记号在正中那一行(上下两沿都留给门和商店);
## 横向位置 = 它在街区里的真实位置
func marker_at(place: Place, e: Dictionary) -> Vector2:
	var r := cell_rect(place.cell)
	var thing: Node2D = e["portal"] if e["kind"] == EntryKind.GATE else e["npc"]
	var across := clampf((thing.global_position.x - place.arena.global_position.x) / maxf(place.arena.size.x, 1.0), 0.0, 1.0)
	var x := r.position.x + r.size.x * across
	if e["kind"] == EntryKind.GATE:
		return Vector2(x, r.position.y + MARK_INSET)
	if e["kind"] == EntryKind.QUEST:
		return Vector2(x, r.get_center().y)
	return Vector2(x, r.end.y - MARK_INSET)

func _draw() -> void:
	if not has_map():
		return
	# 连线先画, 被方块盖住, 只在方块之间的缝里露出来
	for link in links():
		draw_line(cell_rect(link["from"]).get_center(), cell_rect(link["to"]).get_center(), LINK, LINK_OPEN if link["open"] else LINK_DOOR)
	for i in range(1, steps.size()):
		draw_line(cell_rect(steps[i - 1]).get_center(), cell_rect(steps[i]).get_center(), QuestChart.SEA, 4)
	var font := UiKit.font()
	var current := current_place()
	for p in map.places:
		var r := cell_rect(p.cell)
		var is_current := p == current
		var art := RealmArt.crop(RealmArt.find("town", p.def.id))
		if art != null:
			var box := art.region
			box.position.x += (box.size.x - box.size.y) * 0.5
			box.size.x = box.size.y
			draw_texture_rect_region(art.atlas, r.grow(-1.5), box, Color.WHITE if is_current else Color("a6adb7"))
			draw_rect(r.grow(-1), CURRENT if is_current else Color("967e55"), false, 1)
		else:
			draw_rect(r.grow(-1.5), CURRENT if is_current else FILL)
		if is_current:
			draw_rect(r.grow(1.5), CURRENT_EDGE, false, 2.0)
		elif p == _hovered:
			draw_rect(r.grow(1.5), HOVER_EDGE, false, 2.0)
		for e in entries(p):
			var at := marker_at(p, e)
			if e["kind"] == EntryKind.GATE:
				# 朝上的箭头: 门通向外面
				var color: Color = (e["area"] as GameData.AreaDef).color
				var half := MARK * 0.5
				var pts := PackedVector2Array([at + Vector2(0.0, -half), at + Vector2(half, half), at + Vector2(-half, half)])
				draw_colored_polygon(pts, color)
				pts.append(pts[0])
				draw_polyline(pts, Color(0, 0, 0, 0.7), 1.0)
			elif e["kind"] == EntryKind.SHOP:
				draw_circle(at, MARK * 0.5, SHOP_DISC)
				draw_arc(at, MARK * 0.5, 0.0, TAU, 20, SHOP_COIN, 1.5)
				draw_string(font, at + Vector2(-MARK * 0.5, 4.0), "$", HORIZONTAL_ALIGNMENT_CENTER, MARK, 11, SHOP_COIN)
			else:
				UiKit.draw_quest_mark(self, at, int(e["mark"]), QUEST_MARK_K)
		if not steps.is_empty() and p.cell in steps:
			draw_rect(r.grow(1), QuestChart.SEA, false, 1.5)
			if p.cell == steps.back():
				QuestChart.pin(self, r.position + Vector2(5, 5), 7)
