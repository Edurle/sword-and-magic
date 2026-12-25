class_name MapView
extends Control
## WorldMapUI 的零件: WorldMapUI._ready 建, 点了大陆 / 地牢报 area_picked / dungeon_picked, _refresh 每次同步选中的大陆 / 地牢; 测试 / 截图从 WorldMapUI 的 _map 拿到它
## 大地图左边那一块, 两层(任务 47)。**世界地图**(focus 为空): 海、每个大陆一块陆地、城镇和通往各大陆的路, 没有地牢的标记;
## **大陆地图**(放大到 focus 那个大陆): 它的底图(AreaDef.map_bg, 没配 = 按大陆的颜色程序铺一块)、一条按顺序串起地牢的虚线的路、
## 每个地牢一张图片(DungeonDef.picture 摆在 map_at, 没配图 = 程序画的占位)。自己画, 自己管鼠标(世界地图上点大陆 / 大陆地图上点地牢的图片, 悬停高亮)。
## 画成什么样看 GameData.AreaDef(at / color / terrain / map_bg)和 DungeonDef(map_at / picture); 哪个通关过、哪个还没解锁问 Game:
## 没解锁的大陆陆地蒙一层暗色、名字变灰、等级范围前面一把锁; 没解锁的地牢图片边框是暗的、写等级的地方是一把锁。都照样能点

signal town_picked
signal area_picked(area)
signal dungeon_picked(def)

## 城镇在地图正中
const TOWN_AT := Vector2(0.5, 0.5)
## 一块陆地 / 城镇占多大(半宽, 半高)
const LAND := Vector2(104.0, 68.0)
const TOWN_LAND := Vector2(62.0, 44.0)
## 大陆地图上一张地牢的图片多大(宽, 高): 上面是画面(CARD_PICTURE 那么高), 下面一条写名字
const CARD := Vector2(120.0, 98.0)
const CARD_PICTURE := 68.0
## 陆地轮廓上的点数
const COAST := 40
## 景物画在区域名字的两边(相对陆地半宽 / 半高的比例)
const FLANK := Vector2(0.80, -0.44)
const WAVE_STEP_X := 72.0
const WAVE_STEP_Y := 46.0

const SEA_TOP := Color("121e35")
const SEA_BOTTOM := Color("1e3255")
const SAND := Color("cdbf93")
const ROAD := Color("e3d4a4", 0.45)
const TOWN_COLOR := Color("a39574")
## 没通关过的地牢, 标记的圈是这个颜色
const UNCLEAR := Color("7f889c")
const NAME := Color("f6f1e4")
## 还没解锁的区域 / 地牢: 名字 / 锁 / 标记的圈是这个颜色, 陆地上再蒙一层 LOCKED_VEIL
const LOCKED_TEXT := Color("8d93a6")
const LOCKED_VEIL := Color(0.14, 0.15, 0.2, 0.58)

## 通关记录 / 人物等级在这里
var game: Game = null
var areas: Array = []
## 城镇的名字: 英文原文(翻译键), 画的时候才翻译
var town_name := "TOWN"
var quest_route: QuestRoute
var selected_area: GameData.AreaDef = null
var selected_dungeon: GameData.DungeonDef = null
## 放大看着的那个大陆的大陆地图; null = 看的是世界地图。由 WorldMapUI._zoom 设
var focus: GameData.AreaDef = null
var _hover_area: GameData.AreaDef = null
var _hover_dungeon: GameData.DungeonDef = null
## 区域的 id -> 单位轮廓(半径 0.8 ~ 1.2 的起伏, 按区域的 id 定, 每次画出来都一样)
var _coasts: Dictionary = {}

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP

func _ready() -> void:
	mouse_exited.connect(_set_hover.bind(null, null))

func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()   # 选中的标记一闪一闪, 海浪慢慢漂

## 区域的中心(本控件的坐标): 配置里的 at 是 0 ~ 1, 乘上地图的大小
func center_of(a: GameData.AreaDef) -> Vector2:
	return Vector2(a.at.x * size.x, a.at.y * size.y)

## 地牢那张图片的中心(本控件的坐标): 放大到它所属的大陆时 = 配置里的 map_at 乘上地图的大小;
## 看世界地图时 = 那块大陆陆地的中心(那里没有图片, 点下去放大到那个大陆)
func marker_of(d: GameData.DungeonDef) -> Vector2:
	var owner := area_of(d)
	if owner == null:
		return Vector2.ZERO
	if owner == focus:
		return Vector2(d.map_at.x * size.x, d.map_at.y * size.y)
	return center_of(owner)

## 地牢的图片占的那一块
func card_rect(d: GameData.DungeonDef) -> Rect2:
	return Rect2(marker_of(d) - CARD * 0.5, CARD)

## d 在哪个区域里, 没有返回 null
func area_of(d: GameData.DungeonDef) -> GameData.AreaDef:
	for a in areas:
		if a.dungeons.has(d):
			return a
	return null

## a 这个区域现在锁着吗(没到等级 / 要通关的地牢还没通关, 见 Game.area_unlocked)。还没接上 Game 时按开着算
func is_locked(a: GameData.AreaDef) -> bool:
	return game != null and not game.area_unlocked(a)

## d 这个地牢现在锁着吗: 它所属的区域或者它自己的解锁条件没满足(见 Game.dungeon_unlocked)。还没接上 Game 时按开着算
func dungeon_locked(d: GameData.DungeonDef) -> bool:
	return game != null and not game.dungeon_unlocked(d)

# ---------------------------------------------------------------- 鼠标
func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		if focus == null and quest_route != null and quest_route.district != null:
			var target := Rect2(_town() - Vector2(55, 36), Vector2(110, 74))
			if target.has_point(mb.position):
				accept_event()
				town_picked.emit()
				return
		var d := _dungeon_at(mb.position)
		var a := _area_at(mb.position)
		if d != null:
			accept_event()
			dungeon_picked.emit(d)
		elif a != null:
			accept_event()
			area_picked.emit(a)
	var mm := event as InputEventMouseMotion
	if mm != null:
		_set_hover(_dungeon_at(mm.position), _area_at(mm.position))

## pos 处的地牢图片, 没有返回 null(看世界地图的时候没有图片)
func _dungeon_at(pos: Vector2) -> GameData.DungeonDef:
	if focus == null:
		return null
	for d in focus.dungeons:
		if card_rect(d).has_point(pos):
			return d
	return null

## pos 处是哪个大陆(世界地图上, 陆地轮廓里; 几块重叠时后画的优先), 没有返回 null。放大着的时候地图上没有陆地
func _area_at(pos: Vector2) -> GameData.AreaDef:
	if focus != null:
		return null
	for i in range(areas.size() - 1, -1, -1):
		var a: GameData.AreaDef = areas[i]
		if ((pos - center_of(a)) / LAND).length() <= 1.08:
			return a
	return null

func _set_hover(d: GameData.DungeonDef, a: GameData.AreaDef) -> void:
	if d == _hover_dungeon and a == _hover_area:
		return
	_hover_dungeon = d
	_hover_area = a
	queue_redraw()

# ---------------------------------------------------------------- 画
func _draw() -> void:
	_draw_base()
	if quest_route == null or size.x < 100:
		return
	if focus == null:
		var at := _town()
		if quest_route.area != null:
			at = center_of(quest_route.area)
		QuestChart.pin(self, at + Vector2(0, -10), 17)
	elif quest_route.area == focus and quest_route.dungeon != null:
		var r := card_rect(quest_route.dungeon)
		draw_rect(r.grow(1), QuestChart.SEA, false, 2.5)
		QuestChart.pin(self, r.position + Vector2(r.size.x - 14, 14), 14)

func _draw_base() -> void:
	var font := UiKit.font()
	if focus != null:
		_draw_continent(font)
		return
	# 世界地图。背景图(world.json 顶上的 map, 任务 44): 换掉程序画的海——按比例裁到盖住; 陆地 / 路 / 名字照旧画在它上面
	var backdrop := WorldDB.map_bg()
	var atlas := RealmArt.world() if backdrop.is_empty() else null
	if atlas != null:
		draw_texture_rect(atlas, Rect2(Vector2.ZERO, size), false)
		_plate(font, _town(), null)
		for a in areas:
			_plate(font, center_of(a), a)
		draw_rect(Rect2(Vector2.ZERO, size).grow(-1), Color("c6a668"), false, 2)
		return
	if not Art.draw(self, backdrop, Rect2(Vector2.ZERO, size), "cover"):
		_draw_sea()
	# 先画路, 再画陆地(路从陆地底下穿过), 最后是景物和字。地牢不画在这里: 它们在各自大陆的大陆地图上
	for a in areas:
		draw_dashed_line(_town(), center_of(a), ROAD, 2.0, 9.0)
	for a in areas:
		_draw_land(a)
	_draw_town(font)
	for a in areas:
		_draw_names(a, font)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.45), false, 1.0)

## 铭牌和原本的点击热区共用锚点。只把文字压暗，保留未解锁大陆的地标。
func _plate(font: Font, c: Vector2, a: GameData.AreaDef) -> void:
	var label := I18n.t(a.display_name if a != null else town_name)
	var active := a != null and (a == selected_area or a == _hover_area)
	var locked := a != null and is_locked(a)
	var w := maxf(95, font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 26)
	var r := Rect2(c.x - w/2, c.y + 10, w, 42 if a != null else 26)
	r.position.y = minf(size.y - r.size.y - 8, r.position.y)
	var gold := Color("ffe199") if active or a == null else Color("c7a879")
	draw_rect(r.grow(2), Color("100f1c", 0.66))
	draw_rect(r, Color("493021", 0.97) if active else Color("101f30", 0.94))
	draw_rect(r, gold, false, 2.0 if active else 1.0)
	for end in [r.position.x, r.end.x]:
		var p := Vector2(end, r.get_center().y)
		draw_colored_polygon(PackedVector2Array([p+Vector2(0,-6),p+Vector2(4,0),p+Vector2(0,6),p+Vector2(-4,0)]), gold)
	_text(font, Vector2(c.x, r.position.y + 18), label, 15, Color("c2cbd5") if locked else Color("fff1cb"))
	if a != null:
		var line := "Lv. %d – %d" % [a.levels.x, a.levels.y]
		_text(font, Vector2(c.x + (6 if locked else 0), r.position.y + 34), line, 11, Color("e5ddc8"))
		if locked:
			UiKit.draw_lock(self, Vector2(c.x - 31, r.position.y + 30), gold, 0.7)

func _town() -> Vector2:
	return TOWN_AT * size

## 上深下浅的海, 上面一排排慢慢往右漂的小波纹
func _draw_sea() -> void:
	var bands := 8
	for i in bands:
		var y := size.y * float(i) / float(bands)
		draw_rect(Rect2(0.0, y, size.x, size.y / float(bands) + 1.0), SEA_TOP.lerp(SEA_BOTTOM, float(i) / float(bands - 1)))
	var drift := fmod(Time.get_ticks_msec() * 0.004, WAVE_STEP_X)
	var n := 0
	var y := 26.0
	while y < size.y - 8.0:
		var x := drift - WAVE_STEP_X + (WAVE_STEP_X * 0.5 if n % 2 == 1 else 0.0)
		while x < size.x + WAVE_STEP_X:
			draw_arc(Vector2(x, y), 8.0, PI + 0.4, TAU - 0.4, 10, Color(1, 1, 1, 0.08), 1.5, true)
			draw_arc(Vector2(x - 9.0, y + 5.0), 5.0, PI + 0.5, TAU - 0.5, 8, Color(1, 1, 1, 0.05), 1.2, true)
			x += WAVE_STEP_X
		y += WAVE_STEP_Y
		n += 1

## 一块陆地: 底下的影子 -> 一圈沙滩 -> 地面 -> 海岸线。选中的提亮、描金边; 鼠标停在上面的描白边; 还没解锁的蒙一层暗色
func _draw_land(a: GameData.AreaDef) -> void:
	var c := center_of(a)
	var coast := _coast_of(a.id)
	var chosen := a == selected_area
	draw_colored_polygon(_scaled(c + Vector2(0.0, 6.0), LAND, coast), Color(0, 0, 0, 0.28))
	draw_colored_polygon(_scaled(c, LAND * 1.08, coast), SAND)
	var fill := a.color.lightened(0.14) if chosen else (a.color.lightened(0.06) if a == _hover_area else a.color)
	var ground := _scaled(c, LAND, coast)
	draw_colored_polygon(ground, fill)
	if is_locked(a):
		draw_colored_polygon(ground, LOCKED_VEIL)
	var edge := a.color.darkened(0.45)
	var width := 2.0
	if chosen:
		edge = UiKit.KEY
		width = 2.5
	elif a == _hover_area:
		edge = Color(1, 1, 1, 0.6)
	draw_polyline(_closed(_scaled(c, LAND, coast)), edge, width, true)

## 城镇: 中间一块小陆地, 上面几间房子
func _draw_town(font: Font) -> void:
	var c := _town()
	var coast := _coast_of("town")
	draw_colored_polygon(_scaled(c + Vector2(0.0, 5.0), TOWN_LAND, coast), Color(0, 0, 0, 0.28))
	draw_colored_polygon(_scaled(c, TOWN_LAND * 1.1, coast), SAND)
	draw_colored_polygon(_scaled(c, TOWN_LAND, coast), TOWN_COLOR)
	draw_polyline(_closed(_scaled(c, TOWN_LAND, coast)), TOWN_COLOR.darkened(0.45), 2.0, true)
	_house(c + Vector2(-21.0, 6.0), 15.0, 11.0, 9.0, Color("c9bca0"), Color("9a4a3c"))
	_house(c + Vector2(21.0, 6.0), 15.0, 11.0, 9.0, Color("c9bca0"), Color("4a6a9a"))
	_house(c + Vector2(0.0, 8.0), 22.0, 17.0, 13.0, Color("ddd2b8"), Color("7c5a3c"))
	_text(font, c + Vector2(0.0, 33.0), I18n.t(town_name).to_upper(), 13, UiKit.KEY)

## 区域名(选中的是金色)、等级范围, 名字两边各一个景物。还没解锁的区域名字和等级是灰的, 等级范围前面一把锁
func _draw_names(a: GameData.AreaDef, font: Font) -> void:
	var c := center_of(a)
	var locked := is_locked(a)
	var color: Color = UiKit.KEY if a == selected_area else (LOCKED_TEXT if locked else NAME)
	_text(font, c + Vector2(0.0, -38.0), I18n.t(a.display_name).to_upper(), 16, color)
	if not a.dungeons.is_empty():
		var range_text := "Lv.%d ~ %d" % [a.levels.x, a.levels.y]
		_text(font, c + Vector2(0.0, -22.0), range_text, 11, LOCKED_TEXT if locked else Color("f2ead6"))
		if locked:
			var w := font.get_string_size(range_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			UiKit.draw_lock(self, c + Vector2(-w * 0.5 - 13.0, -19.0), LOCKED_TEXT)
	var off := Vector2(FLANK.x * LAND.x, FLANK.y * LAND.y)
	for side in [-1.0, 1.0]:
		_scenery(c + Vector2(off.x * side, off.y), a.terrain)

# ---------------------------------------------------------------- 大陆地图
## 大陆地图: 这个大陆的底图(没配 = 按大陆的颜色程序铺一块, 上深下浅), 一条按配置里的顺序串起地牢的虚线的路, 每个地牢一张图片
func _draw_continent(font: Font) -> void:
	var whole := Rect2(Vector2.ZERO, size)
	var artwork := RealmArt.crop(RealmArt.find("areas", focus.id))
	if artwork != null:
		draw_texture_rect(artwork, whole, false, Color("9da3ad"))
		draw_rect(whole, Color("0e1d31", 0.30))
	elif not Art.draw(self, focus.map_bg, whole, "cover"):
		draw_rect(whole, focus.color.darkened(0.74))
		draw_rect(Rect2(0.0, size.y * 0.5, size.x, size.y * 0.5), focus.color.darkened(0.6))
	if focus.dungeons.size() > 1:
		var previous := marker_of(focus.dungeons[0])
		for i in range(1, focus.dungeons.size()):
			var next := marker_of(focus.dungeons[i])
			draw_dashed_line(previous, next, ROAD, 2.0, 9.0)
			previous = next
	for d in focus.dungeons:
		_draw_card(d, font)
	draw_rect(whole, Color(0.0, 0.0, 0.0, 0.45), false, 1.0)

## 地牢的图片: 上面是画面(配了的图, 不然程序画的占位), 下面一条写名字。边框 = 已经通关的最高难度的颜色(没通关过是灰的);
## 选中的外面一圈金框, 鼠标停在上面的描白框。还没解锁的: 边框是暗的, 画面左上角一把锁
## (开了的这里写推荐等级, 比人物等级高是红的)
func _draw_card(d: GameData.DungeonDef, font: Font) -> void:
	var r := card_rect(d)
	var pic := Rect2(r.position, Vector2(CARD.x, CARD_PICTURE))
	var strip := Rect2(r.position + Vector2(0.0, CARD_PICTURE), Vector2(CARD.x, r.size.y - CARD_PICTURE))
	var cleared: GameData.DifficultyDef = game.highest_cleared(d) if game != null else null
	var locked := dungeon_locked(d)
	var ring := UNCLEAR
	if locked:
		ring = LOCKED_TEXT
	elif cleared != null:
		ring = cleared.color
	draw_rect(Rect2(r.position + Vector2(0.0, 3.0), r.size), Color(0, 0, 0, 0.35))
	var artwork := RealmArt.crop(RealmArt.find("cards", d.id))
	if artwork != null:
		draw_texture_rect(artwork, pic, false)
		if locked:
			draw_rect(pic, Color("0b1020", 0.42))
			draw_circle(pic.position + Vector2(15, 19), 12, Color("111b2a", 0.87))
	elif not Art.draw(self, d.picture, pic, "cover"):
		_draw_picture_placeholder(d, pic)
	draw_rect(strip, Color("112333"))
	if locked:
		UiKit.draw_lock(self, pic.position + Vector2(15.0, 21.0), LOCKED_TEXT)
	else:
		var lv := "Lv.%d" % d.level
		var too_high := game != null and d.level > game.player.level
		var w := font.get_string_size(lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_rect(Rect2(pic.position + Vector2(5.0, 5.0), Vector2(w + 10.0, 17.0)), Color(0.07, 0.08, 0.12, 0.9))
		draw_string(font, pic.position + Vector2(10.0, 18.0), lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UiKit.BAD if too_high else Color("f2ead6"))
	_name_in(font, I18n.t(d.display_name), strip, LOCKED_TEXT if locked else Color("f2ead6"))
	if d == selected_dungeon:
		var strength := 1.0 if artwork != null else 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.005)
		draw_rect(r.grow(4.0), Color(UiKit.KEY, strength), false, 2.0)
	elif d == _hover_dungeon:
		draw_rect(r.grow(4.0), Color(1, 1, 1, 0.4), false, 1.5)
	draw_rect(r, ring, false, 2.5 if d == selected_dungeon else 2.0)

## 没配图片的地牢: 按大陆的颜色铺一块(上深下浅), 正中一个景物(同世界地图上陆地名字旁边的那个, 放大一点)
func _draw_picture_placeholder(d: GameData.DungeonDef, pic: Rect2) -> void:
	var owner := area_of(d)
	var base: Color = owner.color if owner != null else TOWN_COLOR
	draw_rect(pic, base.darkened(0.66))
	draw_rect(Rect2(pic.position + Vector2(0.0, pic.size.y * 0.45), Vector2(pic.size.x, pic.size.y * 0.55)), base.darkened(0.5))
	_scenery(pic.get_center() + Vector2(0.0, 10.0), owner.terrain if owner != null else "woods", 1.6)

## 在 r 里居中写一句(11 号字): 放得下写一行; 放不下从最靠近中间的空格处折成两行
func _name_in(font: Font, text: String, r: Rect2, color: Color) -> void:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x <= r.size.x - 6.0:
		draw_string(font, r.position + Vector2(0.0, r.size.y * 0.5 + 4.0), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 11, color)
		return
	var words := text.split(" ")
	var cut := 1
	var closest := INF
	for i in range(1, words.size()):
		var top := font.get_string_size(" ".join(words.slice(0, i)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		var bottom := font.get_string_size(" ".join(words.slice(i)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		if absf(top - bottom) < closest:
			closest = absf(top - bottom)
			cut = i
	draw_string(font, r.position + Vector2(0.0, 12.0), " ".join(words.slice(0, cut)), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 11, color)
	draw_string(font, r.position + Vector2(0.0, 24.0), " ".join(words.slice(cut)), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 11, color)

## 陆地名字旁边 / 没配图片的地牢的正中画的景物, 按大陆的 terrain; k = 放大几倍
func _scenery(at: Vector2, terrain: String, k := 1.0) -> void:
	match terrain:
		"tower", "sky":
			_cloud(at, k)
		"marsh", "abyss":
			_dead_tree(at, k)
		"volcano":
			_volcano(at, k)
		"snow":
			_pine(at, k)
		"waste":
			_dune(at, k)
		_:
			_tree(at, k)

## 一座火山: 深褐的锥形山, 山口烧红的一圈
func _volcano(at: Vector2, k := 1.0) -> void:
	draw_colored_polygon(PackedVector2Array([
		at + Vector2(-14.0, 5.0) * k, at + Vector2(-4.0, -16.0) * k, at + Vector2(4.0, -16.0) * k, at + Vector2(14.0, 5.0) * k,
	]), Color("3a2a26"))
	draw_circle(at + Vector2(0.0, -16.0) * k, 3.5 * k, Color("f0a030"))

## 一棵雪松: 墨绿的松树, 顶上压着雪
func _pine(at: Vector2, k := 1.0) -> void:
	draw_colored_polygon(PackedVector2Array([
		at + Vector2(-9.0, 5.0) * k, at + Vector2(0.0, -19.0) * k, at + Vector2(9.0, 5.0) * k,
	]), Color("2c4a4a"))
	draw_circle(at + Vector2(0.0, -15.0) * k, 3.5 * k, Color("eef4fa"))

## 一道沙丘: 两弯沙金色的弧
func _dune(at: Vector2, k := 1.0) -> void:
	draw_arc(at + Vector2(-6.0, 4.0) * k, 10.0 * k, PI, TAU, 16, Color("d9b56a"), 2.0 * k, true)
	draw_arc(at + Vector2(8.0, 4.0) * k, 6.0 * k, PI, TAU, 12, Color("d9b56a"), 2.0 * k, true)

## 一棵树: 树干 + 深绿的树冠 + 受光的一面
func _tree(at: Vector2, k := 1.0) -> void:
	draw_rect(Rect2(at.x - 1.5 * k, at.y - 2.0 * k, 3.0 * k, 8.0 * k), Color("4a3526"))
	draw_circle(at + Vector2(0.0, -9.0 * k), 11.0 * k, Color("3c6630"))
	draw_circle(at + Vector2(-3.0 * k, -12.0 * k), 7.0 * k, Color("7aa858"))

## 一朵云: 三个连在一起的圆
func _cloud(at: Vector2, k := 1.0) -> void:
	var c := Color(1, 1, 1, 0.7)
	draw_circle(at + Vector2(-8.0, 0.0) * k, 6.0 * k, c)
	draw_circle(at + Vector2(8.0, 0.0) * k, 6.0 * k, c)
	draw_circle(at + Vector2(0.0, -3.0) * k, 8.0 * k, c)

## 一棵枯树: 光秃秃的树干和两根枝
func _dead_tree(at: Vector2, k := 1.0) -> void:
	var c := Color("1f2622")
	draw_line(at + Vector2(0.0, 5.0) * k, at + Vector2(0.0, -19.0) * k, c, 2.5 * k, true)
	draw_line(at + Vector2(0.0, -9.0) * k, at + Vector2(-9.0, -19.0) * k, c, 2.0 * k, true)
	draw_line(at + Vector2(0.0, -13.0) * k, at + Vector2(8.0, -23.0) * k, c, 2.0 * k, true)

## 一间房子: 墙 + 三角形的屋顶。at = 墙底边的正中间往上一点的落脚处
func _house(at: Vector2, w: float, h: float, roof_h: float, wall: Color, roof: Color) -> void:
	draw_rect(Rect2(at.x - w * 0.5, at.y - h, w, h), wall)
	draw_colored_polygon(PackedVector2Array([
		Vector2(at.x - w * 0.5 - 2.0, at.y - h), Vector2(at.x + w * 0.5 + 2.0, at.y - h), Vector2(at.x, at.y - h - roof_h),
	]), roof)

## 居中的一行带黑边的字: 基线在 at, 在 at.x 两侧各 half 宽的范围里居中
func _text(font: Font, at: Vector2, text: String, px: int, color: Color, half := 400.0) -> void:
	var pos := Vector2(at.x - half, at.y)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, half * 2.0, px, 3, Color(0, 0, 0, 0.85))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, half * 2.0, px, color)

## 单位轮廓摊到以 c 为中心、半宽半高是 r 的椭圆上
func _scaled(c: Vector2, r: Vector2, coast: PackedVector2Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for p in coast:
		points.append(c + Vector2(p.x * r.x, p.y * r.y))
	return points

func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var line := points.duplicate()
	line.append(points[0])
	return line

## 一块地的单位轮廓: 几个不同频率的正弦波叠在圆上(首尾相接, 每次算出来都一样)
func _coast_of(id: String) -> PackedVector2Array:
	if _coasts.has(id):
		return _coasts[id]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var p1 := rng.randf_range(0.0, TAU)
	var p2 := rng.randf_range(0.0, TAU)
	var p3 := rng.randf_range(0.0, TAU)
	var points := PackedVector2Array()
	for i in COAST:
		var t := TAU * float(i) / float(COAST)
		var radius := 1.0 + 0.11 * sin(3.0 * t + p1) + 0.07 * sin(5.0 * t + p2) + 0.04 * sin(7.0 * t + p3)
		points.append(Vector2(cos(t), sin(t)) * radius)
	_coasts[id] = points
	return points
