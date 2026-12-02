class_name GameData
extends RefCounted
## 游戏数据: 城镇、区域、地牢的定义, 以及城镇和区域里摆了什么。只放数据, 不依赖场景节点。
##
##   城镇(PlaceMap) --(后墙上的门)--> 区域(PlaceMap) --(后墙上的地牢入口)--> 地牢(Dungeon)
##
## 城镇和区域都是一张地图(MapDef): 若干块连通的场地(PlaceDef), 按格子坐标排在世界里, 每块正好一屏。
## 走到一块场地的边缘就换到相邻的一块; 后墙脚下立着门(PortalDef), 通向别的地点。
## 想加一个区域或地牢, 改 areas() 就行; 想给城镇加一个街区, 改 _build_town()。
##
## 摆设的坐标是"场地局部坐标": 一块场地正好一屏(1280 x 720), 地面横向铺满整屏, 前沿在 y = 592,
## 上沿 = 592 - depth(每块场地的纵深可以不同, 宽度都是一屏), 越靠上(y 越小)越远。
## 摆设的 at 是它在地面上的落脚点(格式见 Prop.make)。

## 一个地牢: 房间数, 网格大小和等级。布局由 DungeonLayout 按 room_count / grid_size 随机生成。
class DungeonDef:
	var id := ""
	var display_name := ""
	## 推荐等级: 这个地牢里的怪物按它变强(见 Room.level)
	var level := 1
	var room_count := 9
	var grid_size := Vector2i(5, 5)

	func _init(p_id: String, p_name: String, p_level: int, p_rooms: int, p_grid := Vector2i(5, 5)) -> void:
		id = p_id
		display_name = p_name
		level = p_level
		room_count = p_rooms
		grid_size = p_grid

	## 门牌 / 过渡画面上的简短说明
	func describe() -> String:
		return "Lv.%d  ·  %d rooms" % [level, room_count]

## 场地边缘上的一个出口: 走出去就到相邻的场地(城镇的街区之间), 或者离开这张地图(区域的前门 -> 回城)。
class ExitDef:
	enum Style {
		OPEN,   ## 开放的边缘: 不画门, 整条边都能走出去(街道一直通到屏幕边)
		DOOR,   ## 门洞: 左右和上是拱门, 下是前立面上的台阶
	}
	## 不指定样式时按方向取默认值
	const DEFAULT := -1

	## DungeonLayout.Dir
	var dir := DungeonLayout.Dir.DOWN
	## Style.OPEN / Style.DOOR / DEFAULT
	var style := DEFAULT
	## true = 通向城镇(区域的前门), 而不是相邻的场地
	var to_town := false
	## 写在门洞里的字(比如 "TO TOWN"), 开放的边缘不写
	var label := ""

	func _init(p_dir: int, p_style := DEFAULT, p_to_town := false, p_label := "") -> void:
		dir = p_dir
		style = p_style
		to_town = p_to_town
		label = p_label

	## 左右两头默认是开放的边缘, 上下默认是门洞
	func is_open() -> bool:
		if style != DEFAULT:
			return style == Style.OPEN
		return DungeonLayout.is_horizontal(dir)

## 一块场地: 一屏。城镇的一个街区, 或者区域里的一块场地。由 Place 按它生成。
class PlaceDef:
	var id := ""
	var display_name := ""
	## 在地图上的格子
	var cell := Vector2i.ZERO
	## 地面的纵深: 场地的大小各不相同(宽度都是一屏)
	var depth := 256.0
	## 大方块(石台, 水池 ...), 每个是一份字典:
	##   {rect: 占地区域(局部坐标, 左上角 + 宽 x 纵深), height: 视觉高度, top: 顶面颜色, front: 正面颜色}
	var blocks: Array[Dictionary] = []
	## 摆设, 格式见 Prop.make
	var props: Array[Dictionary] = []
	## 后墙脚下的门, 通向别的地点(区域 / 地牢)
	var portals: Array[PortalDef] = []
	## 边缘上的出口, 通向相邻的场地 / 回城
	var exits: Array[ExitDef] = []
	## 开局 / 没有指定落点时, 玩家站在哪里
	var spawn := Vector2(640.0, 548.0)

	func _init(p_id: String, p_name: String, p_cell := Vector2i.ZERO, p_depth := 256.0) -> void:
		id = p_id
		display_name = p_name
		cell = p_cell
		depth = p_depth

	## dir 方向上的出口, 没有返回 null
	func exit_in(dir: int) -> ExitDef:
		for e in exits:
			if e.dir == dir:
				return e
		return null

	func has_exit(dir: int) -> bool:
		return exit_in(dir) != null

	## 通向 target_id(区域 / 地牢的 id)的那扇门, 没有返回 null
	func portal_to(target_id: String) -> PortalDef:
		for p in portals:
			if p.target_id == target_id:
				return p
		return null

## 一张地图(城镇 / 区域): 若干块连通的场地。由 PlaceMap 按它生成。
## 哪两块场地相邻由格子坐标决定; 能不能走过去还要看场地自己有没有朝那个方向的出口(PlaceDef.exits)。
class MapDef:
	var id := ""
	var display_name := ""
	## HUD 上名字下面的一行说明
	var subtitle := ""
	## 过渡画面上名字下面的一行说明
	var tag := ""
	var is_town := false
	## 这张地图的配色, 键见 Place._apply_palette
	var palette: Dictionary = {}
	var places: Array[PlaceDef] = []
	## 场地的格子和它们之间的相邻关系; start_cell = 开局所在的场地
	var layout: DungeonLayout = null
	var start_cell := Vector2i.ZERO

	func _init(p_id: String, p_name: String, p_subtitle: String, p_tag: String) -> void:
		id = p_id
		display_name = p_name
		subtitle = p_subtitle
		tag = p_tag

	## 定下这张地图有哪些场地和开局所在的格子。格子之间的相邻关系由格子坐标算出来。
	func set_places(p_places: Array[PlaceDef], p_start: Vector2i) -> void:
		places = p_places
		start_cell = p_start
		var cells: Array[Vector2i] = []
		for p in places:
			cells.append(p.cell)
		layout = DungeonLayout.from_cells(cells, start_cell, start_cell)

	func place_at(c: Vector2i) -> PlaceDef:
		for p in places:
			if p.cell == c:
				return p
		return null

	## 有通向 target_id(区域 / 地牢的 id)的那扇门的场地, 没有返回 null
	func place_of_portal(target_id: String) -> PlaceDef:
		for p in places:
			if p.portal_to(target_id) != null:
				return p
		return null

## 一个区域: 一片地界, 里面有若干地牢。从城镇的门进入, 区域本身是一张地图(默认只有一块场地)。
class AreaDef:
	var id := ""
	var display_name := ""
	var blurb := ""
	## 推荐等级范围: x = 最低, y = 最高
	var levels := Vector2i(1, 1)
	## 这片区域的配色, 键见 Place._apply_palette
	var palette: Dictionary = {}
	## 区域里的场地(每块带着自己的格子), 每块场地的后墙脚下有这个区域的一部分地牢入口, 前门走出去回到城镇
	var places: Array[PlaceDef] = []
	var dungeons: Array[DungeonDef] = []

	func _init(p_id: String, p_name: String, p_blurb: String, p_levels: Vector2i, p_palette: Dictionary) -> void:
		id = p_id
		display_name = p_name
		blurb = p_blurb
		levels = p_levels
		palette = p_palette

	func describe() -> String:
		return "Lv.%d ~ %d  ·  %d dungeons" % [levels.x, levels.y, dungeons.size()]

	func dungeon(p_id: String) -> DungeonDef:
		for d in dungeons:
			if d.id == p_id:
				return d
		return null

	## 这个区域的摆设放在一块场地上(格子原点): 后墙脚下每个地牢一扇门, 前门走出去回到城镇
	func single_screen(props: Array[Dictionary]) -> void:
		var screen := PlaceDef.new(id, display_name)
		screen.props = props
		screen.exits = [ExitDef.new(DungeonLayout.Dir.DOWN, ExitDef.DEFAULT, true, "TO TOWN")]
		var i := 0
		for d in dungeons:
			screen.portals.append(PortalDef.new(i, d.id, true, d.display_name, d.describe()))
			i += 1
		places = [screen]

## 一扇门: 立在场地后墙脚下, 走进去就切换地点。
class PortalDef:
	## 从左数第几扇(从 0 起)。场地里有几扇门, 就在后墙脚下从左到右均匀排开
	var slot := 0
	## 通向哪里: 区域 id 或地牢 id
	var target_id := ""
	## true = 通向地牢, false = 通向区域
	var to_dungeon := false
	## 门牌上的两行字
	var title := ""
	var subtitle := ""

	func _init(p_slot: int, p_target_id: String, p_to_dungeon: bool, p_title: String, p_subtitle: String) -> void:
		slot = p_slot
		target_id = p_target_id
		to_dungeon = p_to_dungeon
		title = p_title
		subtitle = p_subtitle

# ---------------------------------------------------------------- 查询
static var _areas: Array[AreaDef] = []

## 全部的区域。只建一次, 之后每次返回同一份数据(所以可以按引用比较, 也可以按 id 查)。
static func areas() -> Array[AreaDef]:
	if _areas.is_empty():
		_areas = _build_areas()
	return _areas

static func _build_areas() -> Array[AreaDef]:
	# 格兰之森风格的树林: 1 级起步
	var woods := AreaDef.new("grand_woods", "Grand Woods", "Sunlit woods west of town. Slimes and young ogres.", Vector2i(1, 6), {
		"ground_a": Color("5f8f47"), "ground_b": Color("567f40"),
		"sky_top": Color("4a86c8"), "sky_horizon": Color("d8ead2"),
		"hills_far": Color("8fae95"), "hills_near": Color("5c8262"),
	})
	woods.dungeons.append(DungeonDef.new("forest_trail", "Dark Forest Trail", 1, 6, Vector2i(4, 3)))
	woods.dungeons.append(DungeonDef.new("thunder_ruins", "Thunder Ruins", 3, 9))
	woods.dungeons.append(DungeonDef.new("poison_marsh", "Poison Marsh", 6, 12, Vector2i(6, 5)))
	var woods_props: Array[Dictionary] = [
		{"kind": "tree", "at": Vector2(150, 440)},
		{"kind": "tree", "at": Vector2(260, 540)},
		{"kind": "tree", "at": Vector2(480, 470)},
		{"kind": "tree", "at": Vector2(800, 470)},
		{"kind": "tree", "at": Vector2(1020, 440)},
		{"kind": "tree", "at": Vector2(1130, 540)},
		{"kind": "rock", "at": Vector2(200, 575)},
		{"kind": "rock", "at": Vector2(1060, 575)},
	]
	woods.single_screen(woods_props)

	# 天空之城风格的高塔: 石头地, 云上的光
	var tower := AreaDef.new("sky_tower", "Sky Tower", "An ancient tower above the clouds. Ogres guard every hall.", Vector2i(10, 16), {
		"ground_a": Color("8d93a6"), "ground_b": Color("828899"),
		"sky_top": Color("6aa2e0"), "sky_horizon": Color("f2f6ff"),
		"hills_far": Color("c4d4ea"), "hills_near": Color("9db3d2"),
	})
	tower.dungeons.append(DungeonDef.new("tower_base", "Tower Base", 10, 9))
	tower.dungeons.append(DungeonDef.new("sealed_hall", "Sealed Hall", 13, 12, Vector2i(6, 5)))
	tower.dungeons.append(DungeonDef.new("tower_summit", "Tower Summit", 16, 16, Vector2i(7, 6)))
	var tower_props: Array[Dictionary] = [
		{"kind": "pillar", "at": Vector2(170, 450), "h": 108.0},
		{"kind": "pillar", "at": Vector2(1110, 450), "h": 108.0},
		{"kind": "pillar", "at": Vector2(170, 560)},
		{"kind": "pillar", "at": Vector2(1110, 560)},
		{"kind": "lamp", "at": Vector2(440, 470), "glow": Color("9fd8ff")},
		{"kind": "lamp", "at": Vector2(840, 470), "glow": Color("9fd8ff")},
	]
	tower.single_screen(tower_props)

	# 暗黑城风格的沼泽: 高等级
	var marsh := AreaDef.new("black_marsh", "Black Marsh", "A sunken swamp lit by witch-fires. Only veterans come back.", Vector2i(20, 26), {
		"ground_a": Color("3f4a4c"), "ground_b": Color("37413f"),
		"sky_top": Color("1c1730"), "sky_horizon": Color("6d4a6a"),
		"hills_far": Color("4a3b5c"), "hills_near": Color("2c2440"),
	})
	marsh.dungeons.append(DungeonDef.new("sunken_crypt", "Sunken Crypt", 20, 12, Vector2i(6, 5)))
	marsh.dungeons.append(DungeonDef.new("witch_lab", "Witch's Laboratory", 23, 16, Vector2i(7, 6)))
	marsh.dungeons.append(DungeonDef.new("ancient_ruins", "Ancient Ruins", 26, 25, Vector2i(8, 7)))
	var marsh_props: Array[Dictionary] = [
		{"kind": "dead_tree", "at": Vector2(150, 450)},
		{"kind": "dead_tree", "at": Vector2(300, 560)},
		{"kind": "dead_tree", "at": Vector2(980, 560)},
		{"kind": "dead_tree", "at": Vector2(1130, 450)},
		{"kind": "rock", "at": Vector2(480, 480)},
		{"kind": "rock", "at": Vector2(800, 480)},
		{"kind": "lamp", "at": Vector2(640, 575), "glow": Color("b48cff")},
	]
	marsh.single_screen(marsh_props)

	var result: Array[AreaDef] = [woods, tower, marsh]
	return result

static func area(id: String) -> AreaDef:
	for a in areas():
		if a.id == id:
			return a
	return null

## 按 id 找地牢(在所有区域里找)
static func dungeon(id: String) -> DungeonDef:
	for a in areas():
		var d := a.dungeon(id)
		if d != null:
			return d
	return null

# ---------------------------------------------------------------- 城镇
static var _town: MapDef = null

## 城镇: 安全区, 由几个街区组成, 街区之间走到屏幕边上就换过去。
## 三个区域的拱门分别在西巷 / 东门 / 北区, 从区域回城时玩家就站在那个街区。
static func town() -> MapDef:
	if _town == null:
		_town = _build_town()
	return _town

static func _build_town() -> MapDef:
	var def := MapDef.new("town", "Elmsford", "TOWN  ·  A quiet market town. No monsters here.", "TOWN")
	def.is_town = true
	def.palette = {
		"ground_a": Color("7a776f"), "ground_b": Color("716e66"),
		"sky_top": Color("4f8fd0"), "sky_horizon": Color("f1dcb8"),
		"hills_far": Color("a9b8a8"), "hills_near": Color("7c9478"),
	}
	var all := areas()

	# 广场(开局): 四个方向都能走。左右是开放的街道, 北门是拱门, 南边下台阶。两头不摆挡路的东西, 留给换街区时的落点
	var square := PlaceDef.new("market_square", "Market Square")
	square.blocks = [
		# 广场中央的水池
		{"rect": Rect2(592, 440, 96, 56), "height": 34.0, "top": Color("5fa8d0"), "front": Color("7d8598")},
	]
	square.props = [
		{"kind": "stall", "at": Vector2(500, 376), "w": 80.0, "d": 40.0, "roof": Color("c9a24a")},
		{"kind": "stall", "at": Vector2(780, 376), "w": 80.0, "d": 40.0, "roof": Color("4a8fc9")},
		{"kind": "tree", "at": Vector2(250, 470)},
		{"kind": "tree", "at": Vector2(1030, 470)},
		{"kind": "lamp", "at": Vector2(400, 440)},
		{"kind": "lamp", "at": Vector2(880, 440)},
		{"kind": "npc", "at": Vector2(760, 560), "label": "Guard", "tint": Color("55607a")},
	]
	square.exits = [
		ExitDef.new(DungeonLayout.Dir.LEFT), ExitDef.new(DungeonLayout.Dir.RIGHT),
		ExitDef.new(DungeonLayout.Dir.UP), ExitDef.new(DungeonLayout.Dir.DOWN),
	]
	square.spawn = Vector2(640.0, 548.0)

	# 西巷: 比较窄(纵深 192), 铁匠铺在这里, 通往 Grand Woods 的拱门在后墙正中
	var west := PlaceDef.new("west_lane", "West Lane", Vector2i(-1, 0), 192.0)
	west.portals = [PortalDef.new(0, all[0].id, false, all[0].display_name, all[0].describe())]
	west.exits = [ExitDef.new(DungeonLayout.Dir.RIGHT)]
	west.blocks = [
		# 铁匠的铁砧
		{"rect": Rect2(296, 476, 48, 24), "height": 22.0, "top": Color("4a4f60"), "front": Color("2c2f3a")},
	]
	west.props = [
		{"kind": "house", "at": Vector2(110, 520), "w": 152.0, "d": 56.0, "h": 150.0, "wall": Color("b5a48a"), "roof": Color("8a3b32")},
		{"kind": "npc", "at": Vector2(250, 490), "label": "Blacksmith", "tint": Color("a4453c")},
		{"kind": "barrel", "at": Vector2(430, 452)},
		{"kind": "barrel", "at": Vector2(456, 438)},
		{"kind": "lamp", "at": Vector2(880, 450)},
		{"kind": "tree", "at": Vector2(1080, 560)},
	]

	# 东门: 通往 Sky Tower 的拱门在后墙正中
	var east := PlaceDef.new("east_gate", "East Gate", Vector2i(1, 0))
	east.portals = [PortalDef.new(0, all[1].id, false, all[1].display_name, all[1].describe())]
	east.exits = [ExitDef.new(DungeonLayout.Dir.LEFT)]
	east.props = [
		{"kind": "house", "at": Vector2(1170, 520), "w": 152.0, "d": 56.0, "h": 150.0, "wall": Color("a89a88"), "roof": Color("3f5a86")},
		{"kind": "pillar", "at": Vector2(300, 470), "h": 108.0},
		{"kind": "lamp", "at": Vector2(520, 440)},
		{"kind": "lamp", "at": Vector2(760, 440)},
		{"kind": "npc", "at": Vector2(860, 490), "label": "Guard", "tint": Color("55607a")},
		{"kind": "barrel", "at": Vector2(1000, 440)},
		{"kind": "barrel", "at": Vector2(1026, 426)},
	]

	# 北区: 最大的一块(纵深 320), 通往 Black Marsh 的拱门在后墙正中, 南边下台阶回广场。两头是房子
	var north := PlaceDef.new("north_quarter", "North Quarter", Vector2i(0, -1), 320.0)
	north.portals = [PortalDef.new(0, all[2].id, false, all[2].display_name, all[2].describe())]
	north.exits = [ExitDef.new(DungeonLayout.Dir.DOWN)]
	north.props = [
		{"kind": "house", "at": Vector2(100, 420), "w": 152.0, "d": 56.0, "h": 150.0, "wall": Color("b5a48a"), "roof": Color("3f5a86")},
		{"kind": "house", "at": Vector2(1180, 420), "w": 152.0, "d": 56.0, "h": 150.0, "wall": Color("a89a88"), "roof": Color("8a3b32")},
		{"kind": "tree", "at": Vector2(330, 520)},
		{"kind": "tree", "at": Vector2(950, 520)},
		{"kind": "lamp", "at": Vector2(480, 450), "glow": Color("b48cff")},
		{"kind": "lamp", "at": Vector2(800, 450), "glow": Color("b48cff")},
		{"kind": "npc", "at": Vector2(740, 400), "label": "Guard", "tint": Color("55607a")},
	]

	# 南街: 比较浅(纵深 224), 市集的摊位在这里, 北门是回广场的拱门
	var south := PlaceDef.new("south_street", "South Street", Vector2i(0, 1), 224.0)
	south.exits = [ExitDef.new(DungeonLayout.Dir.UP)]
	south.props = [
		{"kind": "stall", "at": Vector2(500, 410), "w": 80.0, "d": 40.0, "roof": Color("c9a24a")},
		{"kind": "stall", "at": Vector2(780, 410), "w": 80.0, "d": 40.0, "roof": Color("4a8fc9")},
		{"kind": "npc", "at": Vector2(880, 500), "label": "Merchant", "tint": Color("3c6aa4")},
		{"kind": "barrel", "at": Vector2(380, 470)},
		{"kind": "barrel", "at": Vector2(406, 456)},
		{"kind": "tree", "at": Vector2(200, 520)},
		{"kind": "tree", "at": Vector2(1080, 520)},
		{"kind": "lamp", "at": Vector2(640, 560)},
	]

	var places: Array[PlaceDef] = [square, west, east, north, south]
	def.set_places(places, square.cell)
	return def

# ---------------------------------------------------------------- 区域
## 一个区域作为一张地图: 场地来自 AreaDef.places(默认一块), 后墙脚下的门通向这个区域的地牢, 前门走出去回到城镇。
static func place_of(a: AreaDef) -> MapDef:
	var def := MapDef.new(a.id, a.display_name, "AREA  ·  " + a.describe(), "AREA  ·  Lv.%d ~ %d" % [a.levels.x, a.levels.y])
	def.palette = a.palette
	def.set_places(a.places, a.places[0].cell)
	return def
