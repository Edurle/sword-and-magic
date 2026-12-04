class_name GameData
extends RefCounted
## 游戏数据: 城镇的街区 / 摆设 / 门, 以及区域、地牢、难度的数据类。只放数据, 不依赖场景节点。
##
##   城镇(PlaceMap) --(后墙脚下的门)--> 世界地图(WorldMapUI) --(选地牢和难度)--> 地牢(Dungeon)
##
## 城镇是一张地图(MapDef): 若干块连通的场地(PlaceDef), 按格子坐标排在世界里, 每块正好一屏。
## 走到一块场地的边缘就换到相邻的一块; 后墙脚下立着门(PortalDef), 走进去打开世界地图, 选中它通向的区域。
## 区域(AreaDef) / 地牢(DungeonDef) / 难度(DifficultyDef)的数据在 data/world.json 里, 由 WorldDB 读进来:
## 想加一个地牢, 改配置文件; 想加一个区域, 配置文件里加一份, 再在 _build_town() 里给它一扇门;
## 想给城镇加一个街区, 改 _build_town()。
## 这里的名字 / 说明都写英文(英文原文就是翻译键, 别的语言写在 data/i18n/world.csv, 见 I18n): display_name / blurb / desc /
## subtitle / tag / 门牌的 title / NPC 的 label 是原文, 显示的时候界面才翻译; describe() 系列是拼好的显示文字, 已经翻译过。
## 地牢刷什么怪也写在地牢的配置里(monsters / elites / boss / boss_minions), 填的是怪物表(data/monsters.json, 见 MonsterDB)里的 id,
## 每一条还可以写从多深起出(from)、抽签的权重(weight)和一个房间里最多几只(max); 精英房固定几只精英(elite_count)。
## 房间里具体怎么刷见 DungeonDef.roll_room / roll_elites / roll_boss_room: 小怪刷几只按怪物值算, 不是每种怪各配一个数量
##
## 摆设的坐标是"场地局部坐标": 一块场地正好一屏(1280 x 720), 地面横向铺满整屏, 前沿在 y = 592,
## 上沿 = 592 - depth(每块场地的纵深可以不同, 宽度都是一屏), 越靠上(y 越小)越远。
## 摆设的 at 是它在地面上的落脚点(格式见 Prop.make)。

## 一档难度(和 DNF 一样: 普通 / 冒险 / 勇士 / 王者)。
## 第一档总能进; 第 i 档(i > 0)要这个地牢在第 i-1 档通关过才解锁(记录在 Game.cleared, 查询用 Game.is_unlocked)。
## 怪物怎么按难度加强见 Room._scale_monster, 经验 / 掉落的加成见 Monster.die
class DifficultyDef:
	## 第几档(0 最低)
	var index := 0
	var id := ""
	var display_name := ""
	## 世界地图上这一档的名字 / 选中时填的颜色
	var color := Color.WHITE
	## 怪物等级比地牢的推荐等级高几级
	var level_bonus := 0
	## 怪物生命 / 攻击的倍率(叠在按等级加强的后面)
	var hp := 1.0
	var damage := 1.0
	## 怪物给的经验 / 掉落率的倍率
	var exp := 1.0
	var drops := 1.0
	## 怪物掉的金币的倍率
	var gold := 1.0

## 地牢里"刷什么、从多深起、多常出、一个房间最多几只"的一条: DungeonDef.monsters / elites / boss_minions 里的每一项。
## id 是怪物表(data/monsters.json)里的怪物; 配置里的写法见 WorldDB。
## 刷几只不在这里: 按房间的怪物值和这种怪的怪物值(MonsterDef.cost)算, 见 DungeonDef.roll_room
class SpawnDef:
	var id := ""
	## 离起点房多深(0 ~ 1, 见 DungeonLayout.depth_of)才开始出
	var from := 0.0
	## 抽签的权重(> 0): 和别的候选条目一起抽的时候占多大的份, 不写是 1
	var weight := 1.0
	## 这种怪一个房间里最多几只(配置里的 max; 0 = 不限)。按怪物 id 数: 同一种怪写了几条, 每条都看这个房间里已经有了几只
	var room_max := 0

	## depth 这么深的房间里会不会出这种怪
	func appears_at(depth: float) -> bool:
		return depth >= from

	## 这个房间里已经有了 count 只这种怪: 这一条还能不能再出
	func room_for(count: int) -> bool:
		return room_max <= 0 or count < room_max

## 一个地牢: 推荐等级, 房间数和网格大小, 刷什么怪。布局由 DungeonLayout 按 room_count / grid_size 随机生成。
## 网格是按单元算的(一个单元 = 一屏, 见 DungeonLayout.UNIT): 房间占 1 ~ 9 个单元, 网格要比房间数大不少
##
## 一个房间刷几只按怪物值算: 房间的怪物值 = monster_budget x 房间的单元数; 从这个房间允许的怪里按权重抽,
## 每次一只、扣掉它的怪物值(MonsterDef.cost), 直到剩下的怪物值连一种放得下的都没有, 或者放得下的都到了一个房间里的上限(不会超出)。
## 所以房间越大怪越多, 怪越强同一个房间里刷出来的只数越少。
## 精英房例外(和 DNF 的绿名房一样): 固定几只精英(elite_count, 不看怪物值) + 照普通房间取的小怪
class DungeonDef:
	## 不配 monster_budget 时每个单元的怪物值
	const BUDGET_PER_UNIT := 100
	## 怪物表里没有的怪: 怪物值当成放不下的数(配置校验过, 走不到这里)
	const UNAFFORDABLE := 1 << 30

	var id := ""
	var display_name := ""
	## 推荐等级 = 第一档难度里怪物的等级; 更高的难度再加几级(见 monster_level)
	var level := 1
	var room_count := 9
	var grid_size := Vector2i(8, 6)
	## 世界地图的面板里的一句说明(可以不写)
	var desc := ""
	## 世界地图上的标记相对所属区域中心的偏移(像素)
	var at := Vector2.ZERO
	## 每个单元的怪物值(不写 BUDGET_PER_UNIT): 房间的怪物值 = 它 x 房间的单元数
	var monster_budget := BUDGET_PER_UNIT
	## 普通房间允许的怪(见 SpawnDef); 至少一种
	var monsters: Array[SpawnDef] = []
	## 精英房里的精英从哪些怪里抽; 不配的地牢精英房按普通房间刷
	var elites: Array[SpawnDef] = []
	## 每个精英房固定几只精英(最少 ~ 最多, 都 >= 1; 配置里的 elite_count, 不写 1): 建房间的时候在这个范围里抽定。
	## 精英从 elites 里按权重抽、不看怪物值; 小怪照普通房间的规则取
	var elite_count := Vector2i.ONE
	## 几个精英房 / 奇遇房(不含起点房和 Boss 房; 超出能放的个数时有多少放多少)
	var elite_rooms := 0
	var event_rooms := 0
	## Boss 房的 Boss(怪物表里的 id)
	var boss := ""
	## Boss 房里跟着 Boss 的怪
	var boss_minions: Array[SpawnDef] = []

	func _init(p_id: String, p_name: String, p_level: int, p_rooms: int, p_grid := Vector2i(8, 6)) -> void:
		id = p_id
		display_name = p_name
		level = p_level
		room_count = p_rooms
		grid_size = p_grid

	## 一个房间一共有多少怪物值: 每个单元 monster_budget
	func budget(units: int) -> int:
		return maxi(units, 0) * monster_budget

	## 普通房间(units 个单元, 离起点房 depth 这么深)刷哪些怪: 在 monsters 里 from 够深的条目中按权重抽, 每次一只,
	## 直到一条候选都不剩(见 _fill)。返回怪物 id 的列表, 顺序 = 取出来的顺序
	func roll_room(depth: float, units: int, rng: RandomNumberGenerator) -> Array[String]:
		return _fill(monsters, budget(units), depth, rng)

	## 精英房里的精英: 从 elites 里按权重抽 elite_count 只(最少 ~ 最多里抽定的数), 不看怪物值和深度;
	## (精英房 = 这些 + 照普通房间取的小怪: 房间要先知道抽出来几只精英再定身份, 所以分两次问, 见 Room._populate)
	## 一种怪到了它在一个房间里的上限就不再出, 候选都空了就有几只算几只。
	## 没配 elites 的地牢一只都没有(那种地牢的精英房按普通房间刷)。返回怪物 id 的列表
	func roll_elites(rng: RandomNumberGenerator) -> Array[String]:
		var result: Array[String] = []
		if elites.is_empty():
			return result
		var drawn := {}   # 怪物 id -> 已经抽出来几只
		for i in rng.randi_range(elite_count.x, elite_count.y):
			var pool: Array[SpawnDef] = []
			for s in elites:
				if s.room_for(int(drawn.get(s.id, 0))):
					pool.append(s)
			var pick := _draw(pool, rng)
			if pick == null:
				break
			result.append(pick.id)
			drawn[pick.id] = int(drawn.get(pick.id, 0)) + 1
		return result

	## 奇遇房刷哪些怪: 现在什么都不刷(里面放什么事件以后再做), 留个口子
	func roll_event_room(_rng: RandomNumberGenerator) -> Array[String]:
		return []

	## 从 spawns 里一只一只地取, 用 left 这么多怪物值: 每次在"depth 这么深会出、怪物值还放得下、而且在一个房间里还没出够"的
	## 条目里按权重抽一只, 抽中一只就扣掉它的怪物值。一条候选都不剩时就停, 所以总和不会超出 left, 每种怪也不超过它的上限。
	## 返回怪物 id 的列表, 顺序 = 取出来的顺序
	static func _fill(spawns: Array[SpawnDef], left: int, depth: float, rng: RandomNumberGenerator) -> Array[String]:
		var result: Array[String] = []
		var drawn := {}   # 怪物 id -> 已经取出来几只
		while left > 0:
			var pool: Array[SpawnDef] = []
			for s in spawns:
				if s.appears_at(depth) and monster_cost(s.id) <= left and s.room_for(int(drawn.get(s.id, 0))):
					pool.append(s)
			var pick := _draw(pool, rng)
			if pick == null:
				break
			result.append(pick.id)
			left -= monster_cost(pick.id)
			drawn[pick.id] = int(drawn.get(pick.id, 0)) + 1
		return result

	## 从 pool 里按权重抽一条(每条占它权重那么大的一份), 空的返回 null
	static func _draw(pool: Array[SpawnDef], rng: RandomNumberGenerator) -> SpawnDef:
		if pool.is_empty():
			return null
		var total := 0.0
		for s in pool:
			total += s.weight
		var roll := rng.randf() * total
		for s in pool:
			roll -= s.weight
			if roll < 0.0:
				return s
		return pool[pool.size() - 1]

	## Boss 房(units 个单元)刷哪些怪: Boss 在最前面, 一定有, 不看怪物值; 扣掉它的怪物值以后, 剩下的怪物值用来取 boss_minions
	## (Boss 的怪物值比房间的还大时就只有 Boss)
	func roll_boss_room(units: int, rng: RandomNumberGenerator) -> Array[String]:
		var result: Array[String] = []
		var left := budget(units)
		if boss != "":
			result.append(boss)
			left -= monster_cost(boss)
		result.append_array(_fill(boss_minions, left, 1.0, rng))
		return result

	## 怪物表里 id 这种怪的怪物值
	static func monster_cost(id: String) -> int:
		var def := MonsterDB.monster(id)
		return def.cost if def != null else UNAFFORDABLE

	## difficulty 这一档里怪物的等级(不传 = 不加)
	func monster_level(difficulty: DifficultyDef) -> int:
		return level + (difficulty.level_bonus if difficulty != null else 0)

	## 门牌 / 过渡画面 / HUD 上的简短说明(已翻译)。difficulty 不为空时带上它的名字
	func describe(difficulty: DifficultyDef = null) -> String:
		var text := I18n.f("Lv.%d  ·  %d rooms", [level, room_count])
		if difficulty != null:
			text += "  ·  " + I18n.t(difficulty.display_name).to_upper()
		return text

## 场地边缘上的一个出口: 走出去就到相邻的场地(城镇的街区之间)。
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

	func _init(p_dir: int, p_style := DEFAULT) -> void:
		dir = p_dir
		style = p_style

	## 左右两头默认是开放的边缘, 上下默认是门洞
	func is_open() -> bool:
		if style != DEFAULT:
			return style == Style.OPEN
		return DungeonLayout.is_horizontal(dir)

## 一块场地: 一屏。城镇的一个街区。由 Place 按它生成。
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
	## 后墙脚下的门, 通向区域(走进去打开世界地图)
	var portals: Array[PortalDef] = []
	## 边缘上的出口, 通向相邻的场地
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

	## 通向 target_id(区域的 id)的那扇门, 没有返回 null
	func portal_to(target_id: String) -> PortalDef:
		for p in portals:
			if p.target_id == target_id:
				return p
		return null

## 一张地图: 若干块连通的场地。由 PlaceMap 按它生成(现在只有城镇用它)。
## 哪两块场地相邻由格子坐标决定; 能不能走过去还要看场地自己有没有朝那个方向的出口(PlaceDef.exits)。
class MapDef:
	var id := ""
	var display_name := ""
	## HUD 上名字下面的一行说明
	var subtitle := ""
	## 过渡画面上名字下面的一行说明
	var tag := ""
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

	## 有通向 target_id(区域的 id)的那扇门的场地, 没有返回 null
	func place_of_portal(target_id: String) -> PlaceDef:
		for p in places:
			if p.portal_to(target_id) != null:
				return p
		return null

## 一个区域: 世界地图上的一块地, 里面有几个地牢。从 data/world.json 读进来(见 WorldDB)。
class AreaDef:
	var id := ""
	var display_name := ""
	## 世界地图的面板里的说明
	var blurb := ""
	## 在世界地图上的位置(0 ~ 1, 地图的宽 / 高各算一份; 城镇在正中)
	var at := Vector2(0.5, 0.5)
	## 地图上这块地的颜色
	var color := Color("6f7b9c")
	## 地图上画的景物(见 WorldDB.TERRAINS)
	var terrain := "woods"
	var dungeons: Array[DungeonDef] = []
	## 推荐等级范围: x = 最低, y = 最高(按地牢的等级算出来, 读配置的时候设上)
	var levels := Vector2i(1, 1)

	func _init(p_id: String, p_name: String) -> void:
		id = p_id
		display_name = p_name

	## 门牌 / 世界地图上的简短说明(已翻译)
	func describe() -> String:
		return I18n.f("Lv.%d ~ %d  ·  %d dungeons", [levels.x, levels.y, dungeons.size()])

## 一扇门: 立在场地后墙脚下, 走进去打开世界地图, 选中它通向的区域。
## 门牌上的两行字(区域的名字和简短说明)不存: Portal 画的时候按 target_id 问 WorldDB 现拼,
## 这样换了语言门牌也跟着换(城镇只建一次, 存下来的话就是建它那时候的语言)
class PortalDef:
	## 从左数第几扇(从 0 起)。场地里有几扇门, 就在后墙脚下从左到右均匀排开
	var slot := 0
	## 通向哪个区域(区域的 id)
	var target_id := ""

	func _init(p_slot: int, p_target_id: String) -> void:
		slot = p_slot
		target_id = p_target_id

# ---------------------------------------------------------------- 城镇
static var _town: MapDef = null

## 城镇: 安全区, 由几个街区组成, 街区之间走到屏幕边上就换过去。
## 三个区域的拱门分别在西巷 / 东门 / 北区, 走进去打开世界地图并选中那个区域; 从地牢回城时玩家就站在那个街区。
## 开店的 NPC(摆设里写了 shop 的, 见 ShopDB): 西巷的铁匠开铁匠铺, 南街的商人开杂货铺; 走到店员旁边按 X 打开商店
static func town() -> MapDef:
	if _town == null:
		_town = _build_town()
	return _town

static func _build_town() -> MapDef:
	var def := MapDef.new("town", "Elmsford", "TOWN  ·  A quiet market town. No monsters here.", "TOWN")
	def.palette = {
		"ground_a": Color("7a776f"), "ground_b": Color("716e66"),
		"sky_top": Color("4f8fd0"), "sky_horizon": Color("f1dcb8"),
		"hills_far": Color("a9b8a8"), "hills_near": Color("7c9478"),
	}
	var all := WorldDB.areas()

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
	west.portals = [PortalDef.new(0, all[0].id)]
	west.exits = [ExitDef.new(DungeonLayout.Dir.RIGHT)]
	west.blocks = [
		# 铁匠的铁砧
		{"rect": Rect2(296, 476, 48, 24), "height": 22.0, "top": Color("4a4f60"), "front": Color("2c2f3a")},
	]
	west.props = [
		{"kind": "house", "at": Vector2(110, 520), "w": 152.0, "d": 56.0, "h": 150.0, "wall": Color("b5a48a"), "roof": Color("8a3b32")},
		{"kind": "npc", "at": Vector2(250, 490), "label": "Blacksmith", "tint": Color("a4453c"), "shop": "forge"},
		{"kind": "barrel", "at": Vector2(430, 452)},
		{"kind": "barrel", "at": Vector2(456, 438)},
		{"kind": "lamp", "at": Vector2(880, 450)},
		{"kind": "tree", "at": Vector2(1080, 560)},
	]

	# 东门: 通往 Sky Tower 的拱门在后墙正中
	var east := PlaceDef.new("east_gate", "East Gate", Vector2i(1, 0))
	east.portals = [PortalDef.new(0, all[1].id)]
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
	north.portals = [PortalDef.new(0, all[2].id)]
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
		{"kind": "npc", "at": Vector2(880, 500), "label": "Merchant", "tint": Color("3c6aa4"), "shop": "general_store"},
		{"kind": "barrel", "at": Vector2(380, 470)},
		{"kind": "barrel", "at": Vector2(406, 456)},
		{"kind": "tree", "at": Vector2(200, 520)},
		{"kind": "tree", "at": Vector2(1080, 520)},
		{"kind": "lamp", "at": Vector2(640, 560)},
	]

	var places: Array[PlaceDef] = [square, west, east, north, south]
	def.set_places(places, square.cell)
	return def
