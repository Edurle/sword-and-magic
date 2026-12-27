class_name QuestChart
extends Control
## 城内分图。街区以原场景取景，连线取双向出口；金色标出起点，青色标出路线及目的地。
## 小地图复用取景、切角外框与引导箭头。
## 不改变地图和人物状态，底部操作由 WorldMapUI 处理。

const SEA := Color("78f3dc")
const INK := Color("171420")
const GOLD := BattleTrim.GOLD
const TEXT := WardrobeTrim.TEXT
const MUTED := CounterTrim.MUTED
const BOARD := 724.0

var game: Game
var route: QuestRoute
var town: GameData.MapDef
var steps: Array[Vector2i] = []
var tiles: Dictionary = {}

func _init() -> void:
	custom_minimum_size = Vector2(1134, 456)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func show_route(current: Game, guide: QuestRoute) -> void:
	game = current
	route = guide
	town = (game.place as PlaceMap).def if game.place is PlaceMap else TownDB.start_town()
	steps = route.road(game)
	tiles.clear()
	for district in town.places:
		tiles[district.id] = RealmArt.crop(RealmArt.find("town", district.id))
	queue_redraw()

static func pin(c: CanvasItem, at: Vector2, r := 14.0, tint := SEA) -> void:
	var edge := PackedVector2Array([at + Vector2.UP * r, at + Vector2.RIGHT * r, at + Vector2.DOWN * r, at + Vector2.LEFT * r])
	c.draw_colored_polygon(edge, INK)
	BattleTrim.line(c, edge, tint, 1.6)
	UiKit.draw_compass(c, at, r * 0.72, tint)

static func line(c: CanvasItem, a: Vector2, b: Vector2, width := 4.0) -> void:
	c.draw_line(a, b, INK, width + 4, true)
	c.draw_line(a, b, SEA, width, true)
	arrow(c, a, b, width)

static func arrow(c: CanvasItem, a: Vector2, b: Vector2, width: float) -> void:
	var v := (b - a).normalized()
	var mid := (a + b) * 0.5
	var wing := v.orthogonal() * (width + 2)
	var tip := PackedVector2Array([mid - v * width + wing, mid + v * width, mid - v * width - wing])
	c.draw_polyline(tip, INK, width + 3, true)
	c.draw_polyline(tip, SEA, width, true)

## 小地图取场景上部的地标，略过同质的地板。只改本次新建的裁区，原场景和任务大图不变。
static func landmark(scene: Dictionary, across := 0.5) -> AtlasTexture:
	var art := RealmArt.crop(scene)
	if art != null:
		var region := art.region
		var side := minf(region.size.x, clampf(scene.get("wall", region.size.y), region.size.y * 0.62, region.size.y))
		art.region = Rect2(region.position.x + (region.size.x - side) * across, region.position.y, side, side)
	return art

static func medallion(c: CanvasItem, art: Texture2D, box: Rect2, tint: Color, rim: Color, here: bool) -> void:
	var cut := minf(6.0, box.size.x * 0.2)
	var edge := BattleTrim.bevel(box, cut)
	photo(c, art, box, tint)
	BattleTrim.line(c, edge, INK, 2.2)
	BattleTrim.line(c, edge, GOLD if here else rim, 1.0)
	if here:
		BattleTrim.line(c, BattleTrim.bevel(box.grow(1.25), cut + 0.6), Minimap.CURRENT_EDGE, 1.6)

## 等比例取景，窄条只取横幅中央的一段。
static func photo(c: CanvasItem, image: Texture2D, box: Rect2, tint: Color) -> void:
	var rim := BattleTrim.bevel(box, minf(6.0, box.size.x * 0.2))
	if image == null:
		c.draw_colored_polygon(rim, Color("262134"))
		UiKit.draw_compass(c, box.get_center(), minf(box.size.x, box.size.y) * 0.38, GOLD)
		return
	var cover := image.get_size() * maxf(box.size.x / image.get_width(), box.size.y / image.get_height())
	BattleTrim.picture(c, image, Rect2(box.get_center() - cover / 2, cover), rim, tint)

func _tile(cell: Vector2i) -> Rect2:
	var bounds := town.layout.bounds()
	var stride := Vector2(BOARD - 10, size.y - 2) / Vector2(bounds.size)
	var center := Vector2(5, 1) + (Vector2(cell - bounds.position) + Vector2.ONE * 0.5) * stride
	var extent := stride - Vector2(38, 34)
	return Rect2((center - extent * 0.5).round(), extent.floor())

func _draw() -> void:
	if route == null or size.y < 400:
		return
	var board := Rect2(0, 0, BOARD, size.y)
	var border := BattleTrim.bevel(board, 10)
	draw_colored_polygon(border, INK)
	BattleTrim.line(self, border, WardrobeTrim.EDGE)
	for place in town.places:
		for dir: int in [DungeonLayout.Dir.DOWN, DungeonLayout.Dir.RIGHT]:
			if town.can_walk(place.cell, dir):
				var dst := DungeonLayout.step(place.cell, dir)
				draw_line(_tile(place.cell).get_center(), _tile(dst).get_center(), Color("806344"), 3)
	for i in range(1, steps.size()):
		line(self, _tile(steps[i - 1]).get_center(), _tile(steps[i]).get_center(), 5)
	for place in town.places:
		var box := _tile(place.cell)
		var first: bool = not steps.is_empty() and steps.front() == place.cell
		var last := route.district.id == place.id
		var on_path := place.cell in steps
		photo(self, tiles[place.id], box, Color.WHITE if on_path else Color("9091a0"))
		var strip := Rect2(box.position.x, box.end.y - 28, box.size.x, 28)
		draw_rect(strip, Color("181421ee"))
		var color := SEA if last else (BattleTrim.BRIGHT if first else (TEXT if on_path else MUTED))
		BattleTrim.line(self, BattleTrim.bevel(box, 6), color if on_path else WardrobeTrim.EDGE, 2 if on_path else 1)
		BattleTrim.text(self, strip.grow(-3), I18n.t(place.display_name), 16, color)
		if first:
			var mark := I18n.t("Return point") if game.place is Dungeon else I18n.t("You are here")
			var badge := Rect2(box.position + Vector2(5, 5), Vector2(102, 22))
			draw_colored_polygon(BattleTrim.bevel(badge, 4), Color("35212aec"))
			BattleTrim.text(self, badge, mark, 13, BattleTrim.BRIGHT)
		if last:
			pin(self, Vector2(box.end.x - 19, box.position.y + 20), 17)
	_detail()

func _detail() -> void:
	var left := BOARD + 20
	var w := size.x - left
	var view := Rect2(left, 0, w, 146)
	photo(self, tiles.get(route.district.id), view, Color("f2ede2"))
	# 找人时直接展示街上看到的角色；出城取目标大陆城门的原画。
	var subject: Texture2D
	if route.npc != "":
		subject = RealmArt.crop(RealmArt.find("props", TownDB.npc_label(route.npc)))
	elif route.area != null and route.area.portal.get("kind") == "image":
		subject = Art.texture(route.area.portal.path)
	if subject != null:
		var h := 131.0
		var pos := Vector2(left + w * 0.63, 139)
		var extent := subject.get_size() * (h / subject.get_height())
		draw_set_transform(pos, 0, Vector2(1, 0.2))
		draw_circle(Vector2.ZERO, 43, Color("23182593"), true, -1, true)
		draw_set_transform(Vector2.ZERO)
		draw_texture_rect(subject, Rect2(pos - Vector2(extent.x / 2, h), extent), false)
	BattleTrim.line(self, BattleTrim.bevel(view, 6), GOLD)
	var place := I18n.t(route.district.display_name)
	var dest := I18n.t(route.area.display_name) if route.npc == "" else TownDB.npc_name(route.npc)
	var title := I18n.t("City gate") if route.npc == "" else (I18n.t("Quest giver") if route.offer else I18n.t("Quest contact"))
	BattleTrim.text(self, Rect2(left, 158, w, 24), title, 16, BattleTrim.BRIGHT, HORIZONTAL_ALIGNMENT_LEFT)
	BattleTrim.text(self, Rect2(left, 186, w, 30), place + "   ·   " + dest, 21, SEA, HORIZONTAL_ALIGNMENT_LEFT)
	var action := I18n.f("Approach and press %s", [SkillDB.action_key("pick_up")]) if route.npc != "" else I18n.t("Walk through the gate to choose a dungeon.")
	BattleTrim.text(self, Rect2(left, 220, w, 22), action, 14, MUTED, HORIZONTAL_ALIGNMENT_LEFT)
	draw_line(Vector2(left, 257), Vector2(left + w, 257), WardrobeTrim.EDGE)
	if steps.is_empty():
		BattleTrim.text(self, Rect2(left, 275, w, 35), I18n.t("No walking route"), 15, UiKit.BAD)
		return
	var first := I18n.t(town.place_at(steps.front()).display_name)
	var start := I18n.f("Return to %s", [first]) if game.place is Dungeon else I18n.f("From %s", [first])
	if steps.size() == 1 and game.place is PlaceMap:
		start = I18n.t("Already in this district")
	var lines := PackedStringArray([start, route.instruction(game, steps)])
	if steps.size() == 2:
		lines.append(I18n.f("Meet %s", [dest]) if route.npc != "" else I18n.f("Gate   %s", [dest]))
	elif steps.size() > 2:
		var tail := steps.slice(1)
		lines.append(route.instruction(game, tail) if steps.size() == 3 else I18n.f("Destination · %s", [place]))
	for i in lines.size():
		var y := 289 + i * 39
		if i > 0:
			draw_line(Vector2(left + 13, y - 39), Vector2(left + 13, y), WardrobeTrim.EDGE, 2)
		pin(self, Vector2(left + 13, y), 10, SEA if i == 1 else GOLD)
		BattleTrim.text(self, Rect2(left + 36, y - 14, w - 40, 28), lines[i], 16, SEA if i == 1 else TEXT, HORIZONTAL_ALIGNMENT_LEFT)
