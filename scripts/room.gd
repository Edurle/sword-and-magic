class_name Room
extends Node2D
## 一个房间: 地面(带门的 Arena) + 世界(地形障碍、怪物、玩家)。
## 由 Dungeon 按布局生成: 第一次进入时按种子随机摆放障碍和怪物, 清空后再进来就是空的。
## 本节点的 position = 房间在屏幕上的左上角; World 的原点就是房间原点。
##
## 大小: 一个房间占 plan(RoomDef)那么多个单元, 一个单元 = 一屏(DungeonLayout.UNIT)。
##   多个单元合并成一块地面, 中间的墙拆掉: 四周的留白和一屏的房间一样(左右 MARGIN_X、后墙 WALL_DEPTH、
##   前立面 FRONT_DEPTH), 格高不变, 所以每深一个单元就多出一屏的格。
## 门: 两个房间共一条单元边就在那段边的正中间开一扇门, 一条边上可以有好几扇(DungeonLayout._link)。
##
## 摆放规则:
##   - 门内侧留空: 障碍不堵门, 怪物不刷在进出落点旁边
##   - 障碍每块纵深 <= 56, 每个单元最多 MAX_OBSTACLES 块: 一定留得出绕行的路, 不会把门封死
##   - 怪物按地牢的配置来(GameData.DungeonDef), 刷几只按怪物值算: 房间的怪物值 = 每个单元的怪物值 x 房间的单元数,
##     从这个房间允许的怪里循环随机取、每次一只, 直到放不下(所以房间越大怪越多, 怪越强只数越少);
##     普通房取 monsters 里 from 够深的, 越靠近 Boss 房允许的怪越多; 精英房取 elites(没配的地牢按普通房间刷);
##     Boss 房 = Boss + 用剩下的怪物值取的 boss_minions; 奇遇房不刷怪(里面放什么事件以后再做)。
##     哪种怪物是什么样在怪物表里(MonsterDB), 这里不认识任何具体的怪物。
##     怪物的身份(Monster.rank)在这里定: Boss 房排最前面的是 Boss, 精英房里刷出来的都是精英, 决定头顶的名字 / 血条和 HUD 的大血条
##   - 整个房间按地牢的难度加强: 怪物的等级 = 推荐等级 + 难度加的几级, 每高一级, 生命 +25%, 攻击 +15%;
##     之后生命 / 攻击再乘难度给的倍率

## 一个单元(一屏)的像素
const UNIT := DungeonLayout.UNIT
## 地面四周的留白(和 DungeonLayout 里的是同一组数: 门的位置按它算)
const MARGIN_X := DungeonLayout.MARGIN_X
const WALL_DEPTH := DungeonLayout.WALL_DEPTH
const FRONT_DEPTH := DungeonLayout.FRONT_DEPTH
## 每个单元最多几块障碍
const MAX_OBSTACLES := 2
## 障碍 footprint 的纵深上限
const MAX_BLOCK_DEPTH := 56.0
## 怪物出生点离每个门的进出落点至少多远。房间里的怪多到找不到这样的点时按顺序放宽(最后一档 0 = 不管离门多近)
const SPAWN_CLEARANCES := [170.0, 150.0, 120.0, 0.0]
## 怪物出生点之间至少隔多远。落点距离的每一档里再按顺序放宽(最后一档 0 = 可以挨着)
const SPAWN_GAPS := [64.0, 48.0, 0.0]
## 怪物每高一级, 生命 / 攻击各加多少(等级 = DungeonDef.level + 难度加的几级)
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
## 这个地牢的定义(刷什么怪), 由 Dungeon 在 build() 之前设置; null = 不刷怪(单独测试布局的时候)
var def: GameData.DungeonDef = null
## 这个房间是否刷了怪(用来区分"本来就没怪物的房间"和"打空的房间")
var had_monsters := false
## 房间中央(世界坐标)
var center := Vector2.ZERO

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
	if populate:
		var rng := RandomNumberGenerator.new()
		rng.seed = content_seed
		_populate(rng)
		# 没刷怪的房间(起点房 / 奇遇房)门从一开始就是开的
		arena.doors_locked = had_monsters

## 这个房间占了几个单元
func units() -> int:
	return plan.units() if plan != null else 1

## 这个房间在世界上占的整块区域(几个单元拼成的矩形)
func frame() -> Rect2:
	return Rect2(global_position, Vector2(plan.size if plan != null else Vector2i.ONE) * UNIT)

## 一扇门的门洞中心沿墙方向的世界坐标(左右门是 y, 上下门是 x)。
## 门的 at 是按网格算的, 这个房间的原点在网格的 cell * UNIT 处
func door_along(door: DungeonLayout.Door) -> float:
	if DungeonLayout.is_horizontal(door.dir):
		return global_position.y + (door.at - float(cell.y)) * UNIT.y
	return global_position.x + (door.at - float(cell.x)) * UNIT.x

## 还活着的怪物数(已经死掉的、已经释放的不算)
func live_monster_count() -> int:
	var n := 0
	for m in monsters:
		if is_instance_valid(m) and not m.is_dead():
			n += 1
	return n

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
	# 奇遇房现在也不刷怪(里面放什么事件以后再做)
	if cell == layout.start_cell:
		return
	if plan != null and plan.kind == RoomDef.Kind.EVENT:
		return
	# 地面区域(房间局部坐标, World 的原点就是房间原点)
	var r := Rect2(arena.position, arena.size)
	var keep_out: Array[Rect2] = []
	var entries: Array[Vector2] = []
	for door in layout.doors_from(cell):
		var at := to_local(arena.door_arrival(door.dir, door_along(door)))
		keep_out.append(_door_keep_out(door.dir, r, at))
		entries.append(at)

	var blocks: Array[Rect2] = []
	for i in rng.randi_range(0, MAX_OBSTACLES * units()):
		var depth := rng.randf_range(32.0, MAX_BLOCK_DEPTH)
		var fp := _pick_rect(rng, r, Vector2(rng.randf_range(64.0, 144.0), depth), keep_out, blocks)
		if fp == Rect2():
			continue
		var ob := Obstacle.new()
		ob.position = fp.position
		ob.size = fp.size
		ob.block_height = rng.randf_range(36.0, 60.0)
		world.add_child(ob)
		blocks.append(fp)

	# 怪物: 按地牢的配置取这个房间的组成, 刷几只看房间的怪物值。普通房 / 精英房看离起点房多深, Boss 房是 Boss + 跟班。
	# 没有地牢定义就不刷
	var lineup: Array[String] = []
	if def != null:
		if cell == layout.boss_cell:
			lineup = def.roll_boss_room(units(), rng)
		elif plan != null and plan.kind == RoomDef.Kind.ELITE:
			lineup = def.roll_elite_room(layout.depth_of(cell), units(), rng)
		else:
			lineup = def.roll_room(layout.depth_of(cell), units(), rng)

	# 身份(Monster.rank): Boss 房里排最前面的那只是 Boss; 精英房里刷出来的都是精英(地牢没配 elites 时精英房按普通房间刷,
	# 那些就是普通怪); 其它是普通怪
	var elite_room := def != null and plan != null and plan.kind == RoomDef.Kind.ELITE and not def.elites.is_empty()
	var placed: Array[Vector2] = []
	for i in lineup.size():
		var m := MonsterDB.spawn(lineup[i])
		if m == null:
			continue   # 配置校验过, 走不到这里; 真走到了就少刷一只, 不卡住游戏
		if cell == layout.boss_cell and i == 0 and lineup[0] == def.boss:
			m.rank = Monster.Rank.BOSS
		elif elite_room:
			m.rank = Monster.Rank.ELITE
		# 怪物的等级 = 这个地牢这一档难度下的等级: 掉落按它配装备的等级, 经验按它算
		m.level = level
		_scale_monster(m)
		m.position = _pick_point(rng, r, m.footprint, blocks, entries, placed)
		m.arena = arena
		world.add_child(m)
		monsters.append(m)
		placed.append(m.position)
	had_monsters = not monsters.is_empty()

## 按这个地牢的难度加强怪物: 先按等级(每级 生命 +HP_PER_LEVEL, 攻击 +DAMAGE_PER_LEVEL), 再乘难度给的倍率。
## 两个倍率乘在一起之后才取整。攻击数据先复制一份再改, 不影响怪物表里的原数据。
## 难度也交给怪物自己带着: 它死的时候按难度给经验和掉落的加成(见 Monster.die)
func _scale_monster(m: Monster) -> void:
	var d := difficulty
	var hp_scale := 1.0 + HP_PER_LEVEL * float(level - 1)
	var damage_scale := 1.0 + DAMAGE_PER_LEVEL * float(level - 1)
	if d != null:
		hp_scale *= d.hp
		damage_scale *= d.damage
	m.max_hp = roundi(m.max_hp * hp_scale)
	if m.attack != null:
		m.attack = m.attack.duplicate()
		m.attack.damage = roundi(m.attack.damage * damage_scale)
	m.difficulty = d

## 门内侧不准放东西的区域(房间局部坐标): 落点 at(房间局部坐标)周围要留空。
## 地面区域 r 的左右 / 上下边缘不一样长(大房间), 所以落点跟着每扇门走
func _door_keep_out(dir: int, r: Rect2, at: Vector2) -> Rect2:
	match dir:
		DungeonLayout.Dir.LEFT:
			return Rect2(r.position.x, at.y - 100.0, 240.0, 200.0)
		DungeonLayout.Dir.RIGHT:
			return Rect2(r.end.x - 240.0, at.y - 100.0, 240.0, 200.0)
		DungeonLayout.Dir.UP:
			return Rect2(at.x - 120.0, r.position.y, 240.0, 128.0)
		DungeonLayout.Dir.DOWN:
			return Rect2(at.x - 120.0, r.end.y - 128.0, 240.0, 128.0)
	return r

## 在地面里随机找一块矩形(房间局部坐标): 离地面边缘留边, 不压门, 不压已有的障碍。找不到返回空矩形。
func _pick_rect(rng: RandomNumberGenerator, r: Rect2, sz: Vector2, keep_out: Array[Rect2], others: Array[Rect2]) -> Rect2:
	var inner := r.grow_individual(-48.0, -24.0, -48.0, -24.0)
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
				if fp.grow(24.0).intersects(o):
					ok = false
					break
		if ok:
			return fp
	return Rect2()

## 怪物出生点(脚底位置, 房间局部坐标): 不压障碍, 离每个门的进出落点和别的怪物都有距离。
## 房间里的怪多到找不到这样的点时(房间的怪物值大)一步步放宽: 每一档落点距离里先放宽怪物之间的距离, 再放宽离落点的距离,
## 始终不压障碍; 都不行就站在房间中央
func _pick_point(rng: RandomNumberGenerator, r: Rect2, foot: Vector2, blocks: Array[Rect2], entries: Array[Vector2], placed: Array[Vector2]) -> Vector2:
	for clearance in SPAWN_CLEARANCES:
		for gap in SPAWN_GAPS:
			for attempt in 80:
				var p := Vector2(rng.randf_range(r.position.x + 60.0, r.end.x - 60.0), rng.randf_range(r.position.y + 24.0, r.end.y - 24.0))
				if _free_of_blocks(p, foot, blocks) and _far_from(p, entries, clearance) and _far_from(p, placed, gap):
					return p
	return r.get_center()

func _free_of_blocks(p: Vector2, foot: Vector2, blocks: Array[Rect2]) -> bool:
	var area := Rect2(p - foot * 0.5, foot).grow(12.0)
	for b in blocks:
		if area.intersects(b):
			return false
	return true

func _far_from(p: Vector2, others: Array[Vector2], distance: float) -> bool:
	for o in others:
		if p.distance_to(o) < distance:
			return false
	return true
