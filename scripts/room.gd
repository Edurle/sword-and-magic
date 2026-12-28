class_name Room
extends Node2D
## 一个房间: 地面(带门的 Arena) + 世界(地形障碍、怪物、玩家)。
## 由 Dungeon 按布局生成: 第一次进入时按种子随机摆放障碍和怪物, 清空后再进来就是空的(奇遇房里的事件除外, 照上一次的样子重建)。
## 本节点的 position = 房间在屏幕上的左上角; World 的原点就是房间原点。
##
## 大小: 一个房间占 plan(RoomDef)那么多个单元, 一个单元 = 一屏(DungeonLayout.UNIT)。
##   多个单元合并成一块地面, 中间的墙拆掉: 四周的留白和一屏的房间一样(左右 MARGIN_X、后墙 WALL_DEPTH、
##   前立面 FRONT_DEPTH), 格高不变, 所以每深一个单元就多出一屏的格。
## 门: 两个房间共一条单元边就在那段边的正中间开一扇门, 一条边上可以有好几扇(DungeonLayout._link)。
##
## 画面 / 配乐(任务 44): 地牢的配置里能按房间的类型 / 大小挑一张背景图(def.bg, Art.room_pick; 铺在 Arena 里, 见 Arena._draw)和一段背景音乐
##   (def.bgm, Room.bgm, 由 Game 放); 挑哪张 / 哪首由这个房间自己的内容种子定, 再进来还是它。没配 = 程序画的 / audio.json 的默认
##
## 摆放规则(顺序: 门内侧留空 -> 怪物的堆 -> 地形机关预留区 -> 障碍 -> 怪物的落点 -> 可破坏物 -> 陷阱):
##   - 门内侧留空: 障碍 / 可破坏物不堵门, 怪物不刷在进出落点旁边。大房间里这块留空按房间的大小放大(_door_keep_out)
##   - 障碍每块纵深 <= 128(一定留得出绕行的路, 不会把门封死), 数量按地面的面积算, 密度和一屏的房间一样(_obstacle_budget)。
##     地牢配了 obstacles 的话每一块是障碍物表(data/obstacles.json, 见 ObstacleDB)里按权重抽的一种——占地和画面都是表里的
##     (ObstacleDB.spawn); 没配 = 随机尺寸的方块。块数不变, 但每块的占地跟着种类走, 怪让着障碍挑的落点会跟着变
##   - 两个单元以上的房间里先定怪物的堆、再摆障碍: 障碍让开每一堆, 一堆怪不会被障碍拆开
##   - 可破坏物(和 DNF 地牢里的木桶 / 罐子一样, 见 Breakable): 地牢的配置说摆哪几种、每个单元几个(GameData.DungeonDef.roll_breakables),
##     位置和障碍同一条规矩、让开每一只怪(怪的落点先定); 用另一条随机数流, 不改怪和障碍的位置; 没碎的时候挡路, 人物这一边的攻击打得碎它, 碎了掉东西(_place_breakables)
##   - 冒险难度起在普通战斗房轮换地形和成对机关(_place_encounter)。先给击碎后的冲击范围和绕行通道留位，再放普通障碍和怪物。
##   - 陷阱(和 DNF 的地刺一样, 见 Trap): 地牢的配置说摆哪几种、每个单元几个(GameData.DungeonDef.roll_traps), 位置和障碍同一条规矩,
##     但不挡路、怪照常站在它上头(怪不踩陷阱); 用另一条随机数流(_place_traps)
##   - 怪物按地牢的配置来(GameData.DungeonDef), 刷几只按怪物值算: 房间的怪物值 = 每个单元的怪物值 x 房间的单元数,
##     从这个房间允许的怪里按权重取、每次一只, 直到放不下或者都到了上限(所以房间越大怪越多, 怪越强只数越少);
##     普通房取 monsters 里 from 够深的, 越靠近 Boss 房允许的怪越多; 精英房 = 固定几只精英(elites 里抽, 不看怪物值)
##     + 照普通房间取的小怪(没配 elites 的地牢按普通房间刷); Boss 房 = Boss + 用剩下的怪物值取的 boss_minions;
##     奇遇房不刷怪: 里面只放一件事件(见下)。哪种怪物是什么样在怪物表里(MonsterDB), 这里不认识任何具体的怪物。
##     怪物的身份(Monster.rank)在这里定: Boss 房排最前面的是 Boss, 精英房里排在前面的那几只是精英,
##     决定头顶的名字 / 血条和 HUD 的大血条。这个房间用了多少怪物值记在 points_used(HUD 上显示)
##     怪召出来的小弟(任务 72, 见 Underling)不在这里刷: 主人出招的时候召, 召出来记进 monsters(take_underling)——也算这个房间里的怪,
##     门要等它也没了才开; 不占怪物值。首领死亡时同房敌人(含小弟)一起阵亡，逐只正常结算，撤掉敌方在场攻击。开门仍由 Dungeon 负责。
##   - 大房间(两个单元以上的)里怪按单元分堆站(和 DNF 的大房间一样, 怪成堆、堆和堆之间是空的): 一个单元一堆,
##     怪按取出来的顺序轮流分给各堆, 站在自己那一堆里; 一个单元的房间不分堆, 整个房间均匀散开。
##     远程怪(怪物表的 keep_distance)站在堆的后半边(靠后墙), 而且不刷在门边上
##   - 地牢配了 room_rewards 时怪物经验改在清房结算，掉落仍在击杀时掷点。
##   - 整个房间按地牢的难度加强: 怪物的等级 = 推荐等级 + 难度加的几级, 每高一级, 生命 +25%, 攻击 +15%;
##     新难度按推荐等级算基础生命 / 攻击，再乘各自倍率。怪物的显示等级、经验和掉落保留难度加成。
##   - 奇遇房里的事件(和 DNF 的歇脚点 / 宝箱一样, 见 EventDB): 地牢的配置说允许哪些(GameData.DungeonDef.roll_event_room 按权重抽一件),
##     摆在房间正中: 宝箱是一种可破坏物(EventChest, 打碎了 = 开了), 别的是按 X 用的东西(RoomEvent: 商人 / 治疗 / 赌一把)。
##     它不是怪, 不计入清房, 门不上锁; 不摆障碍、不刷怪。用没用过记在 event_state 里(和 Dungeon._event_states 是同一个字典),
##     清空过再进来也照它重建(_place_event)

## 一个单元(一屏)的像素
const UNIT := DungeonLayout.UNIT
## 地面四周的留白(和 DungeonLayout 里的是同一组数: 门的位置按它算)
const MARGIN_X := DungeonLayout.MARGIN_X
const WALL_DEPTH := DungeonLayout.WALL_DEPTH
const FRONT_DEPTH := DungeonLayout.FRONT_DEPTH
## 一个单元的房间里的地面(一屏去掉四周的留白)
const UNIT_GROUND := UNIT - Vector2(MARGIN_X * 2.0, WALL_DEPTH + FRONT_DEPTH)
## 每"一屏的地面"(UNIT_GROUND 那么大的地面)上最多几块障碍。大房间的地面比同样多个单元加起来还大, 按面积算
const MAX_OBSTACLES := 2
## 障碍 footprint 的纵深上限
const MAX_BLOCK_DEPTH := 128.0
## 门内侧留空(不准放障碍)在一屏的房间里的尺寸: 左右的门往房间里 x、沿墙 y; 上下的门沿墙 x、往房间里 y。
## 没有按 k 放大(原来是 240 x 200 / 240 x 128): 房间还是一屏, 留空按老的值 x k 的话(440 x 300 / 400 x 200)四扇门的一屏房间整个都是留空,
## 一块障碍、一个可破坏物都摆不下。现在的数: 左右的门留到落点(离墙 112)再进去 188; 上下的门比门洞(176)宽出两侧各 44、往里到第二格的中线
const SIDE_KEEP := Vector2(300.0, 300.0)
const FRONT_KEEP := Vector2(264.0, 128.0)
## 大房间里留空按房间的大小放大: 房间在这个方向上每多一个单元放大 KEEP_PER_UNIT 倍(每边最多 DungeonLayout.MAX_SIDE 个单元, 所以最多 2 倍)
const KEEP_PER_UNIT := 0.5
## 障碍离怪物的堆至少多远(堆的四周再让出来一圈)
const PACK_CLEAR := 44.0
## 怪物出生点离每个门的进出落点至少多远。房间里的怪多到找不到这样的点时按顺序放宽(最后一档 0 = 不管离门多近)。
## 没有按 k 放大(原来是 170 / 150 / 120): 四扇门的一屏房间里能站的范围内离落点最远只有 210 左右, x k 的 466 / 411 / 329 一档都够不着, 等于没有阶梯
## (怪全刷在门边上)。现在: 单门的房间(离门远得很)用第一档 220, 四扇门的房间多半落在 170 / 120
const SPAWN_CLEARANCES := [220.0, 170.0, 120.0, 0.0]
## 怪物出生点之间至少隔多远。落点距离的每一档里再按顺序放宽(最后一档 0 = 可以挨着)
const SPAWN_GAPS := [176.0, 132.0, 0.0]
## 出生点离地面的左右 / 前后边缘至少留多少(左右按 k 放大; 前后留 66 的话一屏的地面只剩 124 深的两条格, 怪都挤在门落点那两格上, 所以是 40)
const SPAWN_MARGIN := Vector2(165.0, 40.0)
## 一堆怪站的范围: 堆心周围这么大(半宽 x 半高)。两个单元以上的房间一个单元一堆, 见 _make_packs
const PACK_SPREAD := Vector2(400.0, 100.0)
## 堆心在它那个单元里试几个位置, 挑离门落点最远、不压障碍的
const PACK_TRIES := 16
## 每级怪物生命与攻击成长。分开配置首领倍率的难度按地牢基础等级计算，见 scale_monster。
const HP_PER_LEVEL := 0.25
const DAMAGE_PER_LEVEL := 0.15

@onready var arena: Arena = $Arena
@onready var world: Node2D = $World

var layout: DungeonLayout
var cell := Vector2i.ZERO
## 这个房间在布局里的定义(几个单元、什么类型), build() 的时候从布局里取
var plan: RoomDef = null
## 怪物等级 = 地牢的推荐等级 + 难度加的几级, 由 Dungeon 在 build() 之前设置
var level := 1
## 地牢的难度, 由 Dungeon 在 build() 之前设置; null = 只按等级加强, 不乘倍率
var difficulty: GameData.DifficultyDef = null
var monsters: Array[Monster] = []
## 这个房间里摆的可破坏物(见 _place_breakables)。打碎了的、已经释放的还留在里面: 遍历时先 is_instance_valid
var breakables: Array[Breakable] = []
## 房间里的陷阱(和 DNF 的地刺一样, 见 Trap): 不挡路、不计入清房
var traps: Array[Trap] = []
## 这个房间的背景音乐(配置里的 bgm 按房间挑出来的, AudioDB.parse_music 整理过的); 空 = audio.json 里 dungeon 那一段。见 bgm()
var _bgm: Dictionary = {}
## 这个地牢的定义(刷什么怪), 由 Dungeon 在 build() 之前设置; null = 不刷怪(单独测试布局的时候)
var def: GameData.DungeonDef = null
var _art_area := ""
## 这个房间是否刷了怪(用来区分"本来就没怪物的房间"和"打空的房间")
var had_monsters := false
## 只认本房实际刷出的首领死亡。通关时尸体可能已被回收，不能靠清场或捡起掉落物反推。
var defeated_boss := false
## 清空时实际收到的房间经验，给开门提示使用。
var earned_exp := 0
## 刷怪的时候用了多少怪物值(房间里每只怪的 MonsterDef.cost 之和, 精英和 Boss 也算)。HUD 上显示; 没刷过是 0
var points_used := 0
## 怪物的堆(房间局部坐标, 能站人的范围里的一块块): 两个单元以上的房间一个单元一堆, 一个单元的房间是空的。见 _make_packs
var packs: Array[Rect2] = []
## monsters 里的每只怪分给了第几堆(packs 的下标; -1 = 没有堆), 和 monsters 一一对应
var pack_of: Array[int] = []
## 房间中央(世界坐标)
var center := Vector2.ZERO
## 奇遇房抽到的事件(事件表 data/events.json 里的 id; "" = 不是奇遇房 / 这个地牢没配事件)。build 的时候定, 再进来还是它(见 _place_event)
var event_id := ""
## 事件在房间里的那个东西: 宝箱是 EventChest, 别的是 RoomEvent; 没有事件 / 宝箱开过了是 null
var event_object: Node2D = null
## 事件的状态({"left": 还能用几次, "opened": 开过了}): 由 Dungeon 在 build() 之前交过来, 和它记着的是同一个字典(Dungeon._event_states)。
## 房间里的东西直接改它, 离开房间以后 Dungeon 还留着, 再进来照它重建
var event_state: Dictionary = {}

## 进入场景树之后调用。
## populate = 是否摆放障碍和怪物(已经清空过的房间传 false, 再进去就是空的)。
func build(p_layout: DungeonLayout, p_cell: Vector2i, content_seed: int, populate: bool) -> void:
	layout = p_layout
	cell = p_cell
	plan = layout.room(cell)
	var units := plan.size if plan != null else Vector2i.ONE
	# 地面: 合并 units 个单元, 拆掉中间的墙
	arena.position = Vector2(MARGIN_X, WALL_DEPTH)
	arena.size = Vector2(units) * UNIT - Vector2(MARGIN_X * 2.0, WALL_DEPTH + FRONT_DEPTH)
	arena.frame = Rect2(global_position, Vector2(units) * UNIT)
	center = to_global(arena.position + arena.size * 0.5)
	# 门: 布局里这个房间的每一扇
	arena.clear_doors()
	for door in layout.doors_from(cell):
		arena.add_door(door.dir, door_along(door))
	arena.doors_locked = populate
	var rng := RandomNumberGenerator.new()
	rng.seed = content_seed
	# 背景图 / 背景音乐: 地牢的配置按房间的类型 / 大小挑(Art.room_pick; 没配 = 程序画的 / 默认的)。
	# 各用另一条随机数流: 挑哪张 / 哪首不改怪和障碍的位置
	var kind := plan.kind_id() if plan != null else "normal"
	var region := WorldDB.area_of(def.id) if def != null else null
	_art_area = region.id if region != null else ""
	arena.painting = RealmArt.room(_art_area, kind, def.id if def != null else "")
	if def != null and not def.bg.is_empty():
		var own := RandomNumberGenerator.new()
		own.seed = hash([content_seed, "bg"])
		arena.bg = Art.room_pick(def.bg, kind, units, own)
	if def != null and not def.bgm.is_empty():
		var own := RandomNumberGenerator.new()
		own.seed = hash([content_seed, "bgm"])
		_bgm = Art.room_pick(def.bgm, kind, units, own)
	if populate:
		_populate(rng)
		# 没刷怪的房间(起点房 / 奇遇房)门从一开始就是开的
		arena.doors_locked = had_monsters
	elif plan != null and plan.kind == RoomDef.Kind.EVENT:
		# 清空过的房间再进来是空的, 奇遇房不行: 它一进来就是清空过的, 事件得照上一次的样子重建(见 _place_event)
		_place_event(rng)

## 这个房间的背景音乐(配置里的 bgm 按房间挑的, build 的时候挑好); 没配返回 {}(放 audio.json 里 dungeon 那一段, 见 Game)
func bgm() -> Dictionary:
	return _bgm

## 这个房间占了几个单元
func units() -> int:
	return plan.units() if plan != null else 1

## 这个房间里的事件还在不在、还能不能用(进房间的横幅按它报, 见 HUD._announce): 宝箱没开、别的不限次或者还剩次数
func event_available() -> bool:
	if not is_instance_valid(event_object):
		return false
	var event := event_object as RoomEvent
	return event == null or event.usable()

## 这个房间在世界上占的整块区域(几个单元拼成的矩形)
func frame() -> Rect2:
	return Rect2(global_position, Vector2(plan.size if plan != null else Vector2i.ONE) * UNIT)

## 一扇门的门洞中心沿墙方向的世界坐标(左右门是 y, 上下门是 x)。
## 门的 at 是按网格算的, 这个房间的原点在网格的 cell * UNIT 处
func door_along(door: DungeonLayout.Door) -> float:
	if DungeonLayout.is_horizontal(door.dir):
		return global_position.y + (door.at - float(cell.y)) * UNIT.y
	return global_position.x + (door.at - float(cell.x)) * UNIT.x

## 还活着的怪物数(已经死掉的、已经释放的不算; 召出来的小弟正在消失的也不算——它们已经不出手了, 见 Summoned.expire)。
## 刷出来的怪和怪召出来的小弟都记在 monsters 里, 所以门要等小弟也没了才开
func live_monster_count() -> int:
	var n := 0
	for m in monsters:
		if is_instance_valid(m) and not m.is_dead() and not m.is_gone():
			n += 1
	return n

## 只监听本房刷出的首领。小弟总是比主人晚入列，倒序击杀才能在主人遣散它之前按它自己的表结算。
## 不伪造命中，直接走正常死亡流程。已经死了、到期消散或正在移除的单位不重复给奖励。
func _on_boss_died(boss: Entity) -> void:
	var leader := boss as Monster
	if leader != null and leader.is_dead() and leader.rank == Monster.Rank.BOSS and leader.arena == arena \
			and not arena.training and def != null and leader.hunt_dungeon == def.id \
			and leader.def != null and leader.def.id == def.boss:
		defeated_boss = true
	for i in range(monsters.size() - 1, -1, -1):
		var m := monsters[i]
		if not is_instance_valid(m) or m.is_queued_for_deletion() or m.is_dead() or m.is_gone():
			continue
		if m.team == Entity.Team.MONSTER and m.arena == arena:
			m.hp = 0
			m.die()
	# 飞行物和地面区域原会留到尸体移除。立刻撤掉判定，以免通关时玩家还会被余波击中。
	if boss.battle != null:
		for h in boss.battle.hazards:
			if h.arena == arena and is_instance_valid(h.caster) and h.caster.team == Entity.Team.MONSTER:
				h.vanish()

## 一只小弟被召进了这个房间(怪物的招召的, 见 Underling.call_): 记进 monsters——它算这个房间里的怪, 清空房间要等它也没了,
## 状态面板上的怪物数也数它。它不属于哪一堆(pack_of 记 -1)
func take_underling(u: Underling) -> void:
	if def != null:
		u.room_rewards = def.room_rewards
	monsters.append(u)
	pack_of.append(-1)

## 地上的物品(怪物掉的 / 扔出来的), 不分落没落地
func ground_items() -> Array[GroundItem]:
	var result: Array[GroundItem] = []
	for node in world.get_children():
		if node is GroundItem:
			result.append(node)
	return result

## 地上的金币(怪物掉的), 不分落没落地
func ground_gold() -> Array[GroundGold]:
	var result: Array[GroundGold] = []
	for node in world.get_children():
		if node is GroundGold:
			result.append(node)
	return result

# ---------------------------------------------------------------- 随机摆放
func _populate(rng: RandomNumberGenerator) -> void:
	# 起点房是干净的大厅: 不放障碍也不刷怪, 门从一开始就是开的(只有一个房间的地城它同时是 Boss 房, 也是空的);
	# 奇遇房里只有一件事件(_place_event), 不摆障碍也不刷怪
	if cell == layout.start_cell:
		return
	if plan != null and plan.kind == RoomDef.Kind.EVENT:
		_place_event(rng)
		return
	# 地面区域(房间局部坐标, World 的原点就是房间原点)
	var r := Rect2(arena.position, arena.size)
	var keep_out := door_keep_outs()   # 不准放障碍的: 每扇门的留空, 后来加上怪物的堆
	var entries: Array[Vector2] = []   # 每扇门的进出落点
	for door in layout.doors_from(cell):
		entries.append(to_local(arena.door_arrival(door.dir, door_along(door))))

	# 怪物: 按地牢的配置取这个房间的组成, 刷几只看房间的怪物值。普通房 / 精英房的小怪看离起点房多深;
	# 精英房 = 固定几只精英(排在最前面, 不看怪物值)+ 小怪; Boss 房是 Boss + 跟班。没有地牢定义就不刷
	var lineup: Array[String] = []
	var lead := 0   # lineup 里排在前面的几只是精英
	if def != null:
		if plan != null and not plan.lineup.is_empty():
			lineup = plan.lineup.duplicate()
			lead = 1 if plan.kind == RoomDef.Kind.ELITE else 0
		elif cell == layout.boss_cell:
			lineup = def.roll_boss_room(units(), rng)
		elif plan != null and plan.kind == RoomDef.Kind.ELITE:
			lineup = def.roll_elites(rng)
			lead = lineup.size()
			lineup.append_array(def.roll_room(layout.depth_of(cell), units(), rng))
		else:
			lineup = def.roll_room(layout.depth_of(cell), units(), rng)

	# 保留指定阵容和首领。战术组最多用一只射手替换杂兵，第一章普通首访不变。
	var region := WorldDB.area_of(def.id) if def != null else null
	if difficulty != null and difficulty.tactics.get("team", false) and region != null and not region.shooter.is_empty() \
			and plan != null and plan.lineup.is_empty() and cell != layout.boss_cell and lineup.size() >= 2:
		_mix_squad(lineup, lead, region.shooter)

	# 身份(Monster.rank): Boss 房里排最前面的那只是 Boss; 精英房里排在前面的 lead 只是精英(地牢没配 elites 时一只都抽不出来,
	# 精英房按普通房间刷, 那些都是普通怪); 其它是普通怪
	var spawned: Array[Monster] = []
	for i in lineup.size():
		var m := MonsterDB.spawn(lineup[i])
		if m == null:
			continue   # 配置校验过, 走不到这里; 真走到了就少刷一只, 不卡住游戏
		if cell == layout.boss_cell and i == 0 and lineup[0] == def.boss:
			m.rank = Monster.Rank.BOSS
		elif i < lead:
			m.rank = Monster.Rank.ELITE
		prepare_enemy(m)
		points_used += m.def.cost
		spawned.append(m)

	# 怪物的堆(两个单元以上的房间按单元分堆): 先定下来, 堆心只躲门的落点。之后摆障碍的时候让开它们,
	# 所以一堆怪不会被障碍拆开、也不会被挤到单元的一角去
	var inner := r.grow_individual(-SPAWN_MARGIN.x, -SPAWN_MARGIN.y, -SPAWN_MARGIN.x, -SPAWN_MARGIN.y)
	packs = _make_packs(rng, inner, entries)
	for p in packs:
		keep_out.append(p.grow(PACK_CLEAR))

	# 障碍: 离地面边缘留边, 不压门内侧的留空和怪物的堆, 不压已有的障碍。地牢配了 obstacles 的话每一块是障碍物表里的一种
	# (占地和画面都是表里的, ObstacleDB.spawn); 没配 = 随机尺寸的方块。几块从 rng 里出(配不配 obstacles 都一样):
	# 配了之后块数不变, 但每块的占地跟着种类走, 让着障碍挑的怪的落点会跟着变
	var blocks: Array[Rect2] = []
	# 先给机关留地。怪物避开危险区，障碍、容器还要让出纵向退路。地刺房沿用原配置。
	var enabled: bool = difficulty == null or difficulty.tactics.get("environment", true)
	if enabled and not spawned.is_empty() and difficulty != null and not difficulty.tactics.is_empty() \
			and region != null and not region.encounters.is_empty() and def.traps.is_empty() \
			and plan != null and plan.kind == RoomDef.Kind.NORMAL and plan.lineup.is_empty():
		_place_encounter(rng, region, r, blocks, keep_out)
	var reserved := blocks.size()   # 只给实际放下的障碍编号，机关占地不改变石柱和断墙的顺序。
	var count := rng.randi_range(0, _obstacle_budget(arena.size))
	var kinds: Array[String] = []   # 这几块各是障碍物表里的哪一种(没配 / 没有地牢定义 = 空: 随机尺寸的方块)
	if def != null:
		kinds = def.roll_obstacles(count, rng)
	var placed_kinds := 0   # 已经摆了几块"表里的"障碍(它们各占 kinds 里的一项)
	for i in count:
		var depth := rng.randf_range(80.0, MAX_BLOCK_DEPTH)
		var width := rng.randf_range(176.0, 394.0)
		# 抽出来的几种比要摆的少(表里一种都抽不出时) or 没配: 剩下的还是随机尺寸的方块
		var odef := ObstacleDB.obstacle(kinds[placed_kinds]) if placed_kinds < kinds.size() else null
		var fp := _pick_rect(rng, r, odef.size if odef != null else Vector2(width, depth), keep_out, blocks)
		if fp == Rect2():
			continue
		var ob: Obstacle
		if odef == null:
			ob = Obstacle.new()
			ob.size = fp.size
			ob.block_height = rng.randf_range(99.0, 165.0)
		else:
			ob = ObstacleDB.spawn(odef.id)   # 配置校验过, 一定拿得到
			placed_kinds += 1
		var materials: Array = arena.painting.get("blocks", [])
		if not materials.is_empty() and ob.visual.is_empty():
			ob.set_masonry(materials[(blocks.size() - reserved) % materials.size()])
		ob.position = fp.position
		world.add_child(ob)
		blocks.append(fp)

	# 摆位置。怪按取出来的顺序轮流分给各堆(从随机的一堆开始, 每堆的只数相差不超过 1)。
	# 远程怪站在自己那一堆的后半边、不刷在门边上(见 _pick_point)
	var first := rng.randi_range(0, packs.size() - 1) if not packs.is_empty() else 0
	monsters.append_array(spawned)
	pack_of.resize(spawned.size())
	pack_of.fill(-1)
	var placed: Array[Vector2] = []
	for i in spawned.size():
		var m := spawned[i]
		var home := Rect2()
		if not packs.is_empty():
			pack_of[i] = (first + i) % packs.size()
			home = packs[pack_of[i]]
		m.position = _pick_point(rng, inner, m.footprint, blocks, entries, placed, home, m.keep_distance > 0.0)
		m.arena = arena
		world.add_child(m)
		if m.rank == Monster.Rank.BOSS:
			m.died.connect(_on_boss_died)
		placed.append(m.position)
	had_monsters = not monsters.is_empty()

	# 可破坏物和陷阱等怪的落点定了再摆: 怪只让障碍, 可破坏物反过来让开每一只怪的占地(四周只让 24: 让宽了一屏的房间里就多半摆不下)。
	# 这样摆不摆可破坏物, 怪和障碍的位置都不变。原来是先摆可破坏物、怪落到它里面再重挑: 人物 288 高之后占地大了,
	# 一屏的房间里怪几乎总要重挑, 位置就跟着可破坏物变了(90 个种子里 89 个不一样)
	var stand: Array[Rect2] = keep_out.duplicate()
	for m in monsters:
		stand.append(Rect2(m.position - m.footprint * 0.5, m.footprint).grow(24.0))
	_place_breakables(rng, r, stand, blocks)
	if enabled:
		_place_traps(rng, r, stand, blocks)

## 只用同价或低价的射手替补。精英队伍里预算不够两名随从时，用两只便宜的小怪拆分原有名额。
func _mix_squad(lineup: Array[String], lead: int, shooter: String) -> void:
	var cost := MonsterDB.monster(shooter).cost
	if lead > 0 and difficulty.tactics.orders and lineup.size() == lead + 1:
		for spawn in def.monsters:
			if spawn.from <= layout.depth_of(cell) and MonsterDB.monster(spawn.id).keep_distance == 0.0 \
					and MonsterDB.monster(spawn.id).cost + cost <= points_budget():
				lineup[lead] = spawn.id
				lineup.append(shooter)
				return
	for i in range(lead, lineup.size()):
		if MonsterDB.monster(lineup[i]).keep_distance > 0.0:
			return
	for i in range(lineup.size() - 1, lead - 1, -1):
		if MonsterDB.monster(lineup[i]).cost >= cost:
			lineup[i] = shooter
			return

## 按从入口起的广度优先顺序，专属地形、轮换机关、纯战斗各一间。
## 固定入口、事件、精英和首领不参与轮换。清房重进不再调用 _populate。
func _place_encounter(rng: RandomNumberGenerator, region: GameData.AreaDef, ground: Rect2, blocks: Array[Rect2], keep_out: Array[Rect2]) -> void:
	var index := 0
	for other: Vector2i in layout.distances_from(layout.start_cell):
		if other == cell:
			break
		var earlier := layout.room(other)
		if other != layout.start_cell and other != layout.boss_cell and earlier.kind == RoomDef.Kind.NORMAL and earlier.lineup.is_empty():
			index += 1
	var groups := region.encounters
	var occupied := mini(2, groups.size())
	var slot := index % (occupied + 1)
	if slot == occupied:
		return
	# 首间教区域地形。后续同一轮里更换机关和顺序，但仍有一间留白。只读取布局种子。
	var cycle := floori(index / 3.0)
	if occupied == 2 and cycle > 0 and posmod(layout.rng_seed + cycle, 2) == 1:
		slot = 1 - slot
	if slot == 1:
		slot += posmod(layout.rng_seed + cycle, groups.size() - 1)
	var group := groups[slot]
	var own := _own_rng(rng, "environment")
	var objects: Array[BreakableDef] = []
	var footprint := Rect2()
	var spacing := 138.0
	if group.has("trap"):
		footprint.size = TrapDB.trap(group.trap).size
	else:
		for id: String in group.props:
			var b := BreakableDB.breakable(id)
			var size := b.spill.size if b.spill != null else b.size
			var area := Rect2(Vector2(objects.size() * spacing, 0.0) - size * 0.5, size)
			footprint = area if objects.is_empty() else footprint.merge(area)
			objects.append(b)
	var spot := _encounter_spot(own, ground, footprint.size, keep_out)
	if spot == Rect2():
		return
	blocks.append(spot)
	if group.has("trap"):
		var t := TrapDB.spawn(group.trap)
		t.position = spot.position + Vector2(spot.size.x * 0.5, 0.0)
		t.arena = arena
		t.level = def.level
		t.difficulty = difficulty
		world.add_child(t)
		traps.append(t)
	else:
		for i in objects.size():
			var b := BreakableDB.spawn(objects[i].id)
			b.position = spot.position - footprint.position + Vector2(i * spacing, 0.0) - b.size * 0.5
			b.arena = arena
			b.level = def.level
			b.difficulty = difficulty
			world.add_child(b)
			breakables.append(b)

## 以破碎后的完整范围试摆。单屏地面仅 256 深，沿上/下沿摆，并留一整条纵向可达的退路。
func _encounter_spot(rng: RandomNumberGenerator, ground: Rect2, size: Vector2, keep_out: Array[Rect2]) -> Rect2:
	const PASSAGE := 106.0
	if size.y + PASSAGE > ground.size.y or size.x > ground.size.x:
		return Rect2()
	var doors := door_keep_outs()
	var steps := ceili((ground.size.x - size.x) / 24.0)
	var start := rng.randi_range(0, steps)
	var edge := rng.randi_range(0, 1)
	for i in steps + 1:
		var x := ground.position.x + (ground.size.x - size.x) * float((start + i) % (steps + 1)) / maxi(1, steps)
		for j in 2:
			var back := j == edge
			var y := ground.position.y if back else ground.end.y - size.y
			var zone := Rect2(Vector2(x, y), size)
			var passage := zone.grow_individual(0.0, 0.0 if back else PASSAGE, 0.0, PASSAGE if back else 0.0)
			if doors.any(func(r: Rect2) -> bool: return r.intersects(zone)):
				continue
			keep_out.append(passage)
			return zone
	return Rect2()

## 一块 ground 这么大的地面上最多摆几块障碍: 按面积算, 密度和一屏的房间一样(每一屏的地面 MAX_OBSTACLES 块)
static func _obstacle_budget(ground: Vector2) -> int:
	return floori(MAX_OBSTACLES * ground.x * ground.y / (UNIT_GROUND.x * UNIT_GROUND.y))

## 摆可破坏物: 地牢的配置说摆哪几种、一共几个(GameData.DungeonDef.roll_breakables), 这里挑位置——和障碍同一条规矩(_pick_rect):
## 不压门内侧的留空、怪物的堆、已有的障碍和别的可破坏物, 也不压怪: keep_out 里带着每一只怪的占地(怪先站定了, 见 _populate)。
## 用另一条随机数流(这个房间的内容种子 + "breakables"): 摆不摆它们、摆几种, 都不改怪和障碍的位置。
## 没有地牢定义 / 起点房 / 奇遇房 / 摆不下了就少摆或不摆(见 _populate 开头)
func _place_breakables(rng: RandomNumberGenerator, ground: Rect2, keep_out: Array[Rect2], blocks: Array[Rect2]) -> void:
	if def == null or def.breakables.is_empty():
		return
	var own := RandomNumberGenerator.new()
	own.seed = hash([rng.seed, "breakables"])
	for id in def.roll_breakables(units(), own):
		var b := BreakableDB.spawn(id)
		if b == null:
			continue   # 配置校验过, 走不到这里; 真走到了就少摆一个, 不卡住游戏
		var fp := _pick_rect(own, ground, b.size, keep_out, blocks)
		if fp == Rect2():
			b.free()   # 这个房间已经摆不下了: 刚生成的这一个当场释放, 不留孤儿节点(人物 288 高之后一屏的房间常常摆不下)
			continue
		b.position = fp.position
		b.arena = arena
		# 碎了掉的东西按房间的等级和难度算(和怪物一样, 见 Breakable._drop_rewards)
		b.level = level
		b.difficulty = difficulty
		world.add_child(b)
		breakables.append(b)
		blocks.append(fp)

## 另一条随机数流(种子 = 这个房间的内容种子 + tag): 用它摆的东西摆不摆、摆成什么样, 都不改用 rng 摆的东西(怪 / 障碍)的位置
static func _own_rng(rng: RandomNumberGenerator, tag: String) -> RandomNumberGenerator:
	var own := RandomNumberGenerator.new()
	own.seed = hash([rng.seed, tag])
	return own

## 摆陷阱(和 DNF 的地刺一样, 见 Trap): 地牢的配置说摆哪几种、每个单元几个(GameData.DungeonDef.roll_traps), 位置和障碍同一条规矩
## (不压门内侧的留空、怪物的堆、障碍和可破坏物)。陷阱不挡路, 不并进 blocks: 怪照常站在它上头(怪不踩陷阱)。
## 用另一条随机数流(内容种子 + "traps"): 摆不摆它, 别的东西的位置不变。每个陷阱有一个随机的起始相位, 同一个房间的不会一起弹。
## 没有地牢定义 / 起点房 / 奇遇房 / 摆不下了就少摆或不摆(见 _populate 开头)
func _place_traps(rng: RandomNumberGenerator, ground: Rect2, keep_out: Array[Rect2], blocks: Array[Rect2]) -> void:
	if def == null or def.traps.is_empty():
		return
	var own := _own_rng(rng, "traps")
	for id in def.roll_traps(units(), own):
		var t := TrapDB.spawn(id)
		if t == null:
			continue   # 配置校验过, 走不到这里; 真走到了就少摆一个, 不卡住游戏
		var fp := _pick_rect(own, ground, t.def.size, keep_out, blocks)
		if fp == Rect2():
			t.free()   # 摆不下的这一个当场释放(同 _place_breakables)
			continue
		t.position = fp.position + Vector2(fp.size.x * 0.5, 0.0)   # 陷阱的原点 = 范围的后沿中点(见 Trap)
		t.arena = arena
		# 伤多少按房间的等级和难度算(和怪物一样, 见 Trap.damage_on)
		t.level = level
		t.difficulty = difficulty
		t.phase = own.randf() * t.def.interval
		world.add_child(t)
		traps.append(t)

## 奇遇房里的事件: 地牢的配置说允许哪些(GameData.DungeonDef.roll_event_room 按权重抽一件), 这里把它摆在房间正中——
## 奇遇房不摆障碍也不刷怪, 正中一定是空的。宝箱(EventChest)的原点在占地区域的左上角, 别的(RoomEvent)在脚底。
## 抽到哪一件由这个房间自己的内容种子定(和别的房间各管各的), 所以第一次进来(populate)和清空过再进来抽到的是同一件。
## 事件的状态在 event_state 里(和 Dungeon._event_states 是同一个字典): 宝箱开过了就不再摆; 治疗 / 赌一把剩的次数、用完的画面都在东西自己身上。
## 所以两种时候都走这里, 摆出来的是同一样的。没有地牢定义 / 没配事件 / 摆不出来就什么都不摆
func _place_event(rng: RandomNumberGenerator) -> void:
	if def == null or def.events.is_empty():
		return
	event_id = plan.event_id if plan != null and plan.event_id != "" else def.roll_event_room(rng)
	if event_id == "":
		return
	var event := EventDB.event(event_id)
	if event == null:
		return   # 配置校验过, 走不到这里; 真走到了就当这个房间没有事件
	# 开过了的宝箱不再摆(opened 是它碎的那一下写进去的, 见 EventChest._break)
	if event.kind == EventDef.Kind.CHEST and bool(event_state.get("opened", false)):
		return
	event_object = EventDB.spawn(event_id, event_state)
	if event_object == null:
		return   # 同上
	var at := arena.position + arena.size * 0.5   # 房间正中(房间局部坐标)
	if event_object is Breakable:
		var chest := event_object as Breakable
		chest.position = at - chest.size * 0.5
		# 碎了掉的东西按房间的等级和难度算(和别的可破坏物一样, 见 Breakable._drop_rewards)
		chest.level = level
		chest.difficulty = difficulty
		chest.arena = arena
	else:
		var thing := event_object as RoomEvent
		thing.position = at
		thing.level = level
		thing.difficulty = difficulty
		thing.arena = arena
	world.add_child(event_object)

## 这个房间的怪物值(每个单元的地牢 monster_budget x 单元数; 没有地牢定义是 0)
func points_budget() -> int:
	return def.budget(units()) if def != null else 0

## 实战房间和训练场首领使用同一套等级、插画、难度战术和分阶段招式。身份由布阵方先确定。
func prepare_enemy(m: Monster) -> void:
	# 怪物的等级 = 这个地牢这一档难度下的等级: 掉落按它配装备的等级, 经验按它算
	m.level = level
	m.illustration = RealmArt.enemy(_art_area, m.def.id, def.id if m.rank == Monster.Rank.BOSS else "")
	m.room_rewards = def.room_rewards
	m.hunt_dungeon = def.id
	_scale_monster(m)
	if m.rank == Monster.Rank.ELITE and m.tactics != null and m.tactics.rules.get("environment", false):
		m.tactics.specialty = EliteRite.profile(_art_area, m.def.id)
	if m.rank == Monster.Rank.BOSS and m.tactics != null:
		if def.id == "echo_gorge" or (_art_area == "sylvana" and m.def.id in ForestRite.PROFILES) \
				or (_art_area == "ignis" and def.id in IgnisRite.TRIALS) \
				or (_art_area == "strum" and def.id in StrumRite.TRIALS) \
				or (_art_area == "nordheim" and def.id in FrostRite.TRIALS) \
				or (_art_area == "zephyr" and def.id in SkyRite.TRIALS) \
				or (_art_area == "absus" and def.id in AbyssRite.TRIALS) \
				or (_art_area == "terra" and def.id in TerraRite.TRIALS):
			m.tactics.boss_phase = 0

## 按这个地牢的难度加强怪物(Room.scale_monster, 传这个房间的等级和难度)
func _scale_monster(m: Monster) -> void:
	scale_monster(m, level, difficulty)

## 按等级(每级 生命 +HP_PER_LEVEL, 攻击 +DAMAGE_PER_LEVEL)再乘难度给的倍率加强一只怪, 两个倍率乘在一起之后才取整。
## 普攻和每个技能的每一段伤害都乘(Monster.scale_damage: 动作数据是每只怪自己的一份, 不碰怪物表); 写成了对的数值([1 级的值, 每级加多少])不乘这一份,
## 按这一招自己的等级算、只乘难度的倍率(Monster.scale_level, 任务 73),
## 怪物表里的护盾盾值乘生命的那个倍率(Monster.scale_shields)。难度也交给怪物自己带着: 它死的时候按难度给经验和掉落的加成(见 Monster.die)。
## 房间刷出来的怪走 _scale_monster(这个房间的等级 / 难度); 怪召出来的小弟拿主人的等级 / 难度走这一条(Underling.call_)
static func scale_monster(m: Monster, p_level: int, d: GameData.DifficultyDef) -> void:
	# 旧档位的倍率叠在怪物等级上。新档位已给出相对同关普通的最终倍率，避免再算一遍难度加级。
	var separate := d != null and d.boss_hp > 0.0
	var base_level := maxi(1, p_level - d.level_bonus) if separate else p_level
	var hp_scale := 1.0 + HP_PER_LEVEL * float(base_level - 1)
	var damage_scale := 1.0 + DAMAGE_PER_LEVEL * float(base_level - 1)
	if d != null:
		hp_scale *= d.boss_hp if separate and m.rank == Monster.Rank.BOSS else d.hp
		damage_scale *= d.damage
	m.max_hp = roundi(m.max_hp * hp_scale)
	m.scale_damage(damage_scale)
	m.scale_level(base_level, 1.0 if d == null else d.damage)   # 写成了对的数值按这一招的等级算(任务 73): 难度的倍率照乘, 按等级加强的那一份它们不吃
	m.scale_shields(hp_scale)
	m.difficulty = d

## 这个房间里每扇门内侧不准放障碍的区域(房间局部坐标, 见 _door_keep_out)。调试绘制(F1)画的就是它
func door_keep_outs() -> Array[Rect2]:
	var result: Array[Rect2] = []
	var ground := Rect2(arena.position, arena.size)
	for door in layout.doors_from(cell):
		var at := to_local(arena.door_arrival(door.dir, door_along(door)))
		result.append(_door_keep_out(door.dir, ground, at))
	return result

## 门内侧不准放障碍的区域(房间局部坐标): 落点 at(房间局部坐标)周围要留空, 尺寸见 SIDE_KEEP / FRONT_KEEP。
## 大房间里按房间在各个方向上有几个单元放大(_keep_scale)。地面区域 r 的左右 / 上下边缘不一样长(大房间),
## 所以落点跟着每扇门走
func _door_keep_out(dir: int, r: Rect2, at: Vector2) -> Rect2:
	var sx := _keep_scale(plan.size.x if plan != null else 1)   # 横向的尺寸放大几倍
	var sy := _keep_scale(plan.size.y if plan != null else 1)   # 纵向的
	match dir:
		DungeonLayout.Dir.LEFT:
			return Rect2(r.position.x, at.y - SIDE_KEEP.y * 0.5 * sy, SIDE_KEEP.x * sx, SIDE_KEEP.y * sy)
		DungeonLayout.Dir.RIGHT:
			return Rect2(r.end.x - SIDE_KEEP.x * sx, at.y - SIDE_KEEP.y * 0.5 * sy, SIDE_KEEP.x * sx, SIDE_KEEP.y * sy)
		DungeonLayout.Dir.UP:
			return Rect2(at.x - FRONT_KEEP.x * 0.5 * sx, r.position.y, FRONT_KEEP.x * sx, FRONT_KEEP.y * sy)
		DungeonLayout.Dir.DOWN:
			return Rect2(at.x - FRONT_KEEP.x * 0.5 * sx, r.end.y - FRONT_KEEP.y * sy, FRONT_KEEP.x * sx, FRONT_KEEP.y * sy)
	return r

## 门内侧的留空在这个方向上放大几倍: 房间在这个方向上有 n 个单元, 每多一个单元放大 KEEP_PER_UNIT 倍
static func _keep_scale(units: int) -> float:
	return 1.0 + KEEP_PER_UNIT * float(units - 1)

## 在地面里随机找一块矩形(房间局部坐标): 离地面边缘留边, 不压门, 不压已有的障碍。找不到返回空矩形。
func _pick_rect(rng: RandomNumberGenerator, r: Rect2, sz: Vector2, keep_out: Array[Rect2], others: Array[Rect2]) -> Rect2:
	var inner := r.grow_individual(-132.0, -48.0, -132.0, -48.0)
	if inner.size.x < sz.x or inner.size.y < sz.y:
		return Rect2()
	for attempt in 40:
		var fp := Rect2(Vector2(
			rng.randf_range(inner.position.x, inner.end.x - sz.x),
			rng.randf_range(inner.position.y, inner.end.y - sz.y)), sz)
		var ok := true
		for k in keep_out:
			if fp.intersects(k):
				ok = false
				break
		if ok:
			for o in others:
				if fp.grow(66.0).intersects(o):
					ok = false
					break
		if ok:
			return fp
	return Rect2()

## 怪物出生点(脚底位置, 房间局部坐标): 不压障碍, 离每个门的进出落点和别的怪物都有距离。inner = 地面上能站人的范围,
## home = 它那一堆的范围(空矩形 = 没有堆, 用整个范围)。
## 房间里的怪多到找不到这样的点时(房间的怪物值大)一步步放宽: 每一档落点距离里先放宽怪物之间的距离, 再放宽离落点的距离,
## 始终不压障碍。先在自己那一堆里找(远程怪先在堆的后半边找, 靠后墙), 一堆里怎么放宽都不行再在整个范围里找; 都不行就站在房间中央。
## 远程怪(ranged)不刷在门边上: 不给它们放宽到"不管离门多近"的那一档, 三档都不行(离门 329 px 以外站不了人)就挑一个离门落点最远的点
func _pick_point(rng: RandomNumberGenerator, inner: Rect2, foot: Vector2, blocks: Array[Rect2], entries: Array[Vector2], placed: Array[Vector2], home := Rect2(), ranged := false) -> Vector2:
	var near := home if home != Rect2() else inner
	var areas: Array[Rect2] = []
	if ranged:
		areas.append(_back_half(near))
	areas.append(near)
	if near != inner:
		areas.append(inner)
	var clearances: Array = SPAWN_CLEARANCES.slice(0, SPAWN_CLEARANCES.size() - 1) if ranged else SPAWN_CLEARANCES
	for area in areas:
		for clearance in clearances:
			for gap in SPAWN_GAPS:
				for attempt in 80:
					var p := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
					if _free_of_blocks(p, foot, blocks) and _far_from(p, entries, clearance) and _far_from(p, placed, gap):
						return p
	if ranged:
		return _farthest(rng, inner, foot, blocks, entries)
	return inner.get_center()

## 能站人的范围里离门的进出落点最远的一个点(不压障碍; 一个都找不到 = 范围里全是障碍, 站正中)
static func _farthest(rng: RandomNumberGenerator, inner: Rect2, foot: Vector2, blocks: Array[Rect2], entries: Array[Vector2]) -> Vector2:
	var best := inner.get_center()
	var best_d := -1.0
	for attempt in 80:
		var p := Vector2(rng.randf_range(inner.position.x, inner.end.x), rng.randf_range(inner.position.y, inner.end.y))
		if _free_of_blocks(p, foot, blocks):
			var d := _nearest(p, entries)
			if d > best_d:
				best_d = d
				best = p
	return best

## 一块地面的后半边(靠后墙的一半, y 小)
static func _back_half(area: Rect2) -> Rect2:
	return Rect2(area.position, Vector2(area.size.x, area.size.y * 0.5))

## 怪物的堆(房间局部坐标): 一个单元一堆, 一堆是堆心周围 PACK_SPREAD 的一块(半宽 x 半高), 整堆都在自己那个单元里、
## 在能站人的范围 inner 里。堆心试 PACK_TRIES 个位置: 挑离门的进出落点最远的(堆离门远了, 堆里的怪也就不在门边上)。
## 这时候障碍还没有摆(障碍摆的时候让开堆), 所以只看门。一个单元的房间不分堆(返回空的)
func _make_packs(rng: RandomNumberGenerator, inner: Rect2, entries: Array[Vector2]) -> Array[Rect2]:
	var result: Array[Rect2] = []
	if units() <= 1:
		return result
	for uy in plan.size.y:
		for ux in plan.size.x:
			# 这个单元里能放堆心的范围: 单元和 inner 的公共部分, 再往里收半个堆
			var core := Rect2(Vector2(ux, uy) * UNIT, UNIT).intersection(inner) \
				.grow_individual(-PACK_SPREAD.x, -PACK_SPREAD.y, -PACK_SPREAD.x, -PACK_SPREAD.y)
			var best := Rect2()
			var best_score := -INF
			for attempt in PACK_TRIES:
				var c := Vector2(rng.randf_range(core.position.x, core.end.x), rng.randf_range(core.position.y, core.end.y))
				var area := Rect2(c - PACK_SPREAD, PACK_SPREAD * 2.0)
				var score := _nearest(c, entries)
				if score > best_score:
					best_score = score
					best = area
			result.append(best)
	return result

## p 离 others 里最近的一个多远(没有别的点时算很远)
static func _nearest(p: Vector2, others: Array[Vector2]) -> float:
	var best := 10000.0
	for o in others:
		best = minf(best, p.distance_to(o))
	return best

static func _free_of_blocks(p: Vector2, foot: Vector2, blocks: Array[Rect2]) -> bool:
	var area := Rect2(p - foot * 0.5, foot).grow(33.0)
	for b in blocks:
		if area.intersects(b):
			return false
	return true

static func _far_from(p: Vector2, others: Array[Vector2], distance: float) -> bool:
	for o in others:
		if p.distance_to(o) < distance:
			return false
	return true
