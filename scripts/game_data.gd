class_name GameData
extends RefCounted
## 游戏数据: 城镇(街区 / 出口 / 门)、区域、地牢、难度的数据类。只放数据, 不依赖场景节点, 自己不读配置。
##
##   城镇(PlaceMap) --(后墙脚下的门)--> 大陆地图 --(选地牢和难度)--> 地牢(Dungeon)
##                                              ^
##                                     世界地图(WorldMapUI, 按 N / 城里各处): 七个大陆围着城镇, 点一个大陆进它的大陆地图
##
## 城镇是一张地图(MapDef): 若干块连通的场地(PlaceDef), 按格子坐标排在世界里, 每块正好一屏。
## 走到一块场地的边缘就换到相邻的一块; 后墙脚下立着门(PortalDef), 走进去打开世界地图, 选中它通向的区域。
## 城镇的数据在 data/towns.json 里, 由 TownDB 读进来: 想加一个街区、挪一个摆设、给区域立一扇门, 改配置文件。
## 区域(AreaDef) / 地牢(DungeonDef) / 难度(DifficultyDef)的数据在 data/world.json 里, 由 WorldDB 读进来。
## 区域和地牢可以带解锁条件(UnlockDef: 到了等级、通关了前面的地牢才开, 和 DNF 一样), 开没开问 Game。
## 测试 / 固定关卡也可以自己用这些类拼一张地图(PlaceMap.build 收 MapDef)。
## 这里的名字 / 说明都写英文(英文原文就是翻译键, 别的语言写在 data/i18n/world.csv, 见 I18n): display_name / blurb / desc /
## NPC 的 label 是原文, 显示的时候界面才翻译; describe() 系列是拼好的显示文字, 已经翻译过。
## 地牢刷什么怪也写在地牢的配置里(monsters / elites / boss / boss_minions), 填的是怪物表(data/monsters.json, 见 MonsterDB)里的 id,
## 每一条还可以写从多深起出(from)、抽签的权重(weight)和一个房间里最多几只(max); 精英房固定几只精英(elite_count)。
## 房间里具体怎么刷见 DungeonDef.roll_room / roll_elites / roll_boss_room: 小怪刷几只按怪物值算, 不是每种怪各配一个数量
## 地牢里摆哪些可破坏物也写在地牢的配置里(breakables / breakable_count, 见 WorldDB 和 DungeonDef.roll_breakables);
## 奇遇房里出哪些事件同理(events, 见 EventDB 和 DungeonDef.roll_event_room)
##
## 摆设的坐标是"场地局部坐标": 一块场地正好一屏(1280 x 720), 地面横向铺满整屏, 前沿在 y = 592,
## 上沿 = 592 - depth(每块场地的纵深可以不同, 宽度都是一屏), 越靠上(y 越小)越远。
## 摆设的 at 是它在地面上的落脚点(格式见 Prop.make)。

## 人物看得见的高度(场地坐标): 画面高度(1280 x 720)的 40%, 1080p 的窗口里 432 像素。
## 怪物 / 门 / 摆设 / 格 / 速度 / 判定范围都是照着它定的(2026-12-08 从 105 高改成 288 高, 街区和房间还是一屏); 占位的人物精灵图也按它出
## (tools/gen_placeholder_sprites.py)
const CHAR_TALL := 288.0
## 程序画的占位画面(摆设 / 可破坏物 / 障碍 / 陷阱 / 奇遇房的事件)还是按最早那一套坐标写的(那时候人物看得见的高是 105):
## 画的时候整体放大这么多倍, 配置里的尺寸先换回那一套坐标
const PLACEHOLDER_SCALE := CHAR_TALL / 105.0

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
	## 有独立首领倍率的档位用地牢基础等级算战斗成长，等级奖励仍算在经验和掉落里。
	var boss_hp := 0.0
	var tactics: Dictionary = {}
	var hint := ""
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

## 解锁条件(和 DNF 一样: 区域 / 地牢到了等级、通关了前面的才开)。写在区域 / 地牢的 unlock 里(格式见 WorldDB), 不写 = 一开始就开着。
## 地牢开没开 = 它所属的区域开着, 并且它自己的条件也满足: 两份条件合起来看(merge)。
## 这里只放数据; 现在开没开、还差什么问 Game(area_unlocked / dungeon_unlocked / unlock_state)
class UnlockDef:
	## 人物至少几级(0 = 不看等级)
	var level := 0
	## 通关过哪些地牢(地牢的 id; 任意一档难度通关过就算), 顺序 = 配置里的顺序
	var cleared: Array[String] = []
	## 完成过哪些任务(任务表里的 id), 顺序 = 配置里的顺序
	var quests: Array[String] = []

	## 一个条件都没有(和没写一样)
	func is_empty() -> bool:
		return level <= 0 and cleared.is_empty() and quests.is_empty()

	## 两份条件合起来(区域的和它里面一个地牢的): 等级取高的, 要通关的地牢并起来(先前一份的、后后一份的, 重复的只留一个)。
	## a / b 都可以是 null; 合起来一个条件都没有时返回 null
	static func merge(a: UnlockDef, b: UnlockDef) -> UnlockDef:
		var out := UnlockDef.new()
		for u: UnlockDef in [a, b]:
			if u == null:
				continue
			out.level = maxi(out.level, u.level)
			for id in u.cleared:
				if not out.cleared.has(id):
					out.cleared.append(id)
			for id in u.quests:
				if not out.quests.has(id):
					out.quests.append(id)
		return null if out.is_empty() else out

## 一个地牢: 推荐等级, 房间数和网格大小, 刷什么怪。布局由 DungeonLayout 按 room_count / grid_size 随机生成。
## 网格是按单元算的(一个单元 = 一屏, 见 DungeonLayout.UNIT): 房间占 1 ~ 9 个单元, 网格要比房间数大不少
##
## 一个房间刷几只按怪物值算: 房间的怪物值 = monster_budget x 房间的单元数; 从这个房间允许的怪里按权重抽,
## 每次一只、扣掉它的怪物值(MonsterDef.cost), 直到剩下的怪物值连一种放得下的都没有, 或者放得下的都到了一个房间里的上限(不会超出)。
## 所以房间越大怪越多, 怪越强同一个房间里刷出来的只数越少。
## 精英房例外(和 DNF 的绿名房一样): 固定几只精英(elite_count, 不看怪物值) + 照普通房间取的小怪
## 可破坏物(和 DNF 地牢里的木桶 / 罐子一样): 每个单元掷 breakable_count 个, 从 breakables 里按权重抽(roll_breakables), 不看怪物值;
## 它们不是怪, 不占怪物值(表在 data/breakables.json, 见 BreakableDB)
## 奇遇房里出哪些事件(和 DNF 的歇脚点 / 宝箱一样): 一个奇遇房按权重抽一件摆在房间正中(roll_event_room, 见 Room._place_event);
## 它不是怪, 不计入清房(表在 data/events.json, 见 EventDB)
class DungeonDef:
	## 不配 monster_budget 时每个单元的怪物值
	const BUDGET_PER_UNIT := 100
	## 怪物表里没有的怪: 怪物值当成放不下的数(配置校验过, 走不到这里)
	const UNAFFORDABLE := 1 << 30
	## 地牢不写 breakable_count 时, 每个单元摆几个可破坏物 [最少, 最多]
	const DEFAULT_BREAKABLE_COUNT := Vector2i(0, 2)
	## 地牢写了 traps、没写 trap_count 时, 每个单元摆几个陷阱 [最少, 最多]
	const DEFAULT_TRAP_COUNT := Vector2i(0, 1)

	var id := ""
	var display_name := ""
	## 推荐等级 = 第一档难度里怪物的等级; 更高的难度再加几级(见 monster_level)
	var level := 1
	var room_count := 9
	var grid_size := Vector2i(8, 6)
	## 世界地图的面板里的一句说明(可以不写)
	var desc := ""
	## 在所属大陆的大陆地图上的位置(0 ~ 1, 地图的宽 / 高各算一份; 是地牢那张图片的中心)。配置里的 map_at, 不写 = 按它在大陆里
	## 排第几个摆在一条之字形的路上(WorldDB.map_slot)
	var map_at := Vector2(0.5, 0.5)
	## 大陆地图上这个地牢的图片(配置里的 picture, Art.parse 整理过的 visual; 一张图); 空 = 程序画的占位(见 MapView)
	var picture: Dictionary = {}
	## 解锁条件(配置里的 unlock): null = 没有条件, 所属的区域开着就能进; 有条件的话和区域的合起来看(见 UnlockDef)
	var unlock: UnlockDef = null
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
	## 普通房间允许的可破坏物(见 SpawnDef 的 id / weight; 表在 data/breakables.json, 见 BreakableDB); 空 = 这个地牢没有可破坏物
	var breakables: Array[SpawnDef] = []
	## 每个单元(一屏的地面)摆几个可破坏物: x = 最少, y = 最多(配置里的 breakable_count, 不写 DEFAULT_BREAKABLE_COUNT)
	var breakable_count := DEFAULT_BREAKABLE_COUNT
	## 奇遇房里允许出的事件(见 SpawnDef 的 id / weight; 表在 data/events.json, 见 EventDB); 空 = 这个地牢的奇遇房里什么都没有
	var events: Array[SpawnDef] = []
	## 普通温室的开场编排，只能从这个地牢已配置的怪物和事件中选。空时照常生成。
	var opening: Dictionary = {}
	## 按战斗房结算时使用的经验和装备参数，留空仍按单只怪物结算。
	var room_rewards: Dictionary = {}

	## 背景图(配置里的 bg, 按房间的类型 / 大小挑, Art.parse_room_choice 整理过的; 见 Room.build / Arena._draw); 空 = 程序画的
	var bg: Dictionary = {}
	## 背景音乐(配置里的 bgm, 同样能按房间挑, AudioDB.parse_music 整理过的; 见 Room.bgm); 空 = audio.json 里 dungeon 那一段
	var bgm: Dictionary = {}
	## 普通房间里的障碍用障碍物表的哪几种(见 SpawnDef 的 id / weight; 表在 data/obstacles.json, 见 ObstacleDB);
	## 空 = 随机尺寸的方块(Room._populate)
	var obstacles: Array[SpawnDef] = []
	## 普通房间允许的陷阱(见 SpawnDef 的 id / weight; 表在 data/traps.json, 见 TrapDB); 空 = 这个地牢没有陷阱
	var traps: Array[SpawnDef] = []
	## 每个单元摆几个陷阱: x = 最少, y = 最多(配置里的 trap_count, 不写 DEFAULT_TRAP_COUNT)
	var trap_count := DEFAULT_TRAP_COUNT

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

	## 奇遇房里出哪一个事件: 从 events 里按权重抽一个(事件表 data/events.json 里的 id), 一个奇遇房只出一件, 摆在房间正中(Room._place_event)。
	## 没配事件的地牢返回 ""(奇遇房里什么都没有)。奇遇房不刷怪
	func roll_event_room(rng: RandomNumberGenerator) -> String:
		var pick := _draw(events, rng)
		return pick.id if pick != null else ""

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

	## 一个房间(units 个单元)摆哪些可破坏物: 每个单元掷一次 breakable_count(最少 ~ 最多)个, 每个从 breakables 里按权重抽(和刷怪一样,
	## 见 _draw)。没配可破坏物的地牢是空的。返回种类 id 的列表, 顺序 = 抽出来的顺序; 摆在哪儿由 Room 决定
	func roll_breakables(units: int, rng: RandomNumberGenerator) -> Array[String]:
		var result: Array[String] = []
		if breakables.is_empty():
			return result
		for i in maxi(units, 0):
			for j in rng.randi_range(breakable_count.x, breakable_count.y):
				var pick := _draw(breakables, rng)
				if pick != null:
					result.append(pick.id)
		return result

	## 普通房间里的障碍用障碍物表的哪几种: 每一块从 obstacles 里按权重抽一个(data/obstacles.json 里的 id)。
	## 没配的地牢返回空的(房间自己摆随机尺寸的方块, 见 Room._populate)。返回种类 id 的列表, 顺序 = 抽出来的顺序
	func roll_obstacles(count: int, rng: RandomNumberGenerator) -> Array[String]:
		var result: Array[String] = []
		for i in maxi(count, 0):
			var pick := _draw(obstacles, rng)
			if pick == null:
				break
			result.append(pick.id)
		return result

	## 一个房间(units 个单元)摆哪些陷阱: 每个单元掷一次 trap_count(最少 ~ 最多)个, 每个从 traps 里按权重抽(同 roll_breakables)。
	## 没配陷阱的地牢是空的。返回种类 id 的列表, 顺序 = 抽出来的顺序; 摆在哪儿由 Room 决定
	func roll_traps(units: int, rng: RandomNumberGenerator) -> Array[String]:
		var result: Array[String] = []
		if traps.is_empty():
			return result
		for i in maxi(units, 0):
			for j in rng.randi_range(trap_count.x, trap_count.y):
				var pick := _draw(traps, rng)
				if pick != null:
					result.append(pick.id)
		return result

	## 怪物表里 id 这种怪的怪物值
	static func monster_cost(id: String) -> int:
		var def := MonsterDB.monster(id)
		return def.cost if def != null else UNAFFORDABLE

	## 每个有敌人的房间结算一次，不按房间面积或增援数量放大。
	func room_exp(kind: String, player_level: int, difficulty: DifficultyDef) -> int:
		var base := int(room_rewards.get(kind, 0))
		if base <= 0:
			return 0
		var rate := CharacterDB.exp_factor(player_level - monster_level(difficulty))
		return maxi(1, roundi(base * rate * (difficulty.exp if difficulty != null else 1.0)))

	## difficulty 这一档里怪物的等级(不传 = 不加)
	func monster_level(difficulty: DifficultyDef) -> int:
		return level + (difficulty.level_bonus if difficulty != null else 0)

	## 门牌 / 过渡画面 / HUD 上的简短说明(已翻译)。difficulty 不为空时带上它的名字
	func describe(difficulty: DifficultyDef = null) -> String:
		var text := I18n.n("Lv.%d  ·  %d room", "Lv.%d  ·  %d rooms", room_count, [level, room_count])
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
	## 不写 depth 时地面的纵深
	const DEFAULT_DEPTH := 256.0
	## 不写 spawn 时人物站的位置(场地局部坐标)
	const DEFAULT_SPAWN := Vector2(640.0, 548.0)

	var id := ""
	var display_name := ""
	## 在地图上的格子
	var cell := Vector2i.ZERO
	## 地面的纵深: 场地的大小各不相同(宽度都是一屏)
	var depth := DEFAULT_DEPTH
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
	var spawn := DEFAULT_SPAWN
	## 背景图(配置里的 bg, Art.parse_backdrop 整理过的): 这块场地的后墙 / 天空、地面、前立面换成它; 空 = 程序画的(任务 44)
	var bg: Dictionary = {}
	## 这块街区的背景音乐(配置里的 bgm, AudioDB.parse_music 整理过的); 空 = 用城镇的(MapDef.bgm)
	var bgm: Dictionary = {}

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
	## 这张地图的配色, 键见 Place.PALETTE_KEYS
	var palette: Dictionary = {}
	var places: Array[PlaceDef] = []
	## 城镇的背景音乐(配置里城镇的 bgm); 街区自己写了的用它自己的(PlaceDef.bgm); 都没有用 audio.json 里 town 那一首
	var bgm: Dictionary = {}
	## 城镇里通向区域的门的画面(配置里城镇的 portal, Art.parse 整理过的); 空 = 程序画的拱门
	var portal: Dictionary = {}
	## 场地的格子和它们之间的相邻关系; start_cell = 开局所在的场地
	var layout: DungeonLayout = null
	var start_cell := Vector2i.ZERO

	func _init(p_id: String, p_name: String) -> void:
		id = p_id
		display_name = p_name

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

	## 从 c 这块场地朝 dir 走, 走不走得到相邻的场地: 那边得有场地, 而且**两边**的场地上都有这个方向的出口
	## (只有一边有的走不过去 / 走不回来)。小地图按它连线(PlaceMap.can_walk), 读城镇配置时也按它检查
	func can_walk(c: Vector2i, dir: int) -> bool:
		var p := place_at(c)
		var n := place_at(DungeonLayout.step(c, dir))
		return p != null and n != null and p.has_exit(dir) and n.has_exit(DungeonLayout.opposite(dir))

	## 有通向 target_id(区域的 id)的那扇门的场地, 没有返回 null
	func place_of_portal(target_id: String) -> PlaceDef:
		for p in places:
			if p.portal_to(target_id) != null:
				return p
		return null

## 一个区域 = 一个大陆: 世界地图上的一块地, 里面有几个地牢(它的八个区域)。从 data/world.json 读进来(见 WorldDB)。
## 选中它之后地图放大成它的大陆地图: 底图是 map_bg, 上面每个地牢一张图片(picture)摆在 map_at
class AreaDef:
	var id := ""
	var display_name := ""
	## 世界地图 / 大陆地图的面板里的说明
	var blurb := ""
	## 在世界地图上的位置(0 ~ 1, 地图的宽 / 高各算一份; 城镇在正中)
	var at := Vector2(0.5, 0.5)
	## 这个大陆的大陆地图的底图(配置里的 map, Art.parse 整理过的 visual; 一张图, 按比例裁到铺满地图); 空 = 程序画的
	var map_bg: Dictionary = {}
	## 地图上这块地的颜色
	var color := Color("6f7b9c")
	## 区域混编和场地配置。只在启用了对应玩法的难度下使用。
	var shooter := ""
	var encounters: Array[Dictionary] = []
	## 地图上画的景物(见 WorldDB.TERRAINS)
	var terrain := "woods"
	## 解锁条件(配置里的 unlock): null = 没有条件, 一开始就开着; 锁着的区域里每个地牢都进不去(见 UnlockDef)
	var unlock: UnlockDef = null
	var dungeons: Array[DungeonDef] = []
	## 城镇里通向这个区域的门配上什么画面(Art.parse 整理过的 visual; 见 TownDB 的 portal / Place.build): 盖过城镇给所有门配的那一个
	var portal: Dictionary = {}
	## 推荐等级范围: x = 最低, y = 最高(按地牢的等级算出来, 读配置的时候设上)
	var levels := Vector2i(1, 1)

	func _init(p_id: String, p_name: String) -> void:
		id = p_id
		display_name = p_name

	## 门牌 / 世界地图上的简短说明(已翻译)
	func describe() -> String:
		return I18n.n("Lv.%d ~ %d  ·  %d dungeon", "Lv.%d ~ %d  ·  %d dungeons", dungeons.size(), [levels.x, levels.y, dungeons.size()])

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
