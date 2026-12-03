class_name Room
extends Node2D
## 一个房间: 地面(带门的 Arena) + 世界(地形障碍、怪物、玩家)。
## 由 Dungeon 按布局生成: 第一次进入时按种子随机摆放障碍和怪物, 清空后再进来就是空的。
## 本节点的 position = 房间在屏幕上的左上角, 一个房间正好一屏; World 的原点就是房间原点。
##
## 摆放规则:
##   - 门内侧留空: 障碍不堵门, 怪物不刷在进出落点旁边
##   - 障碍每块纵深 <= 56, 每个房间最多 MAX_OBSTACLES 块: 一定留得出绕行的路, 不会把门封死
##   - 怪物按地牢的配置来(GameData.DungeonDef): 普通房间刷 monsters 里 from 够深的每种怪各 count 只,
##     越靠近 Boss 房出场的怪越多; Boss 房刷 boss 和 boss_minions。
##     哪种怪物是什么样在怪物表里(MonsterDB), 这里不认识任何具体的怪物
##   - 整个房间按地牢的难度加强: 怪物的等级 = 推荐等级 + 难度加的几级, 每高一级, 生命 +25%, 攻击 +15%;
##     之后生命 / 攻击再乘难度给的倍率

## 每个房间最多几块障碍
const MAX_OBSTACLES := 2
## 障碍 footprint 的纵深上限
const MAX_BLOCK_DEPTH := 56.0
## 怪物出生点离每个门的进出落点至少多远
const SPAWN_CLEARANCE := 170.0
## 怪物每高一级, 生命 / 攻击各加多少(等级 = DungeonDef.level + 难度加的几级)
const HP_PER_LEVEL := 0.25
const DAMAGE_PER_LEVEL := 0.15

@onready var arena: Arena = $Arena
@onready var world: Node2D = $World

var layout: DungeonLayout
var cell := Vector2i.ZERO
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
	center = to_global(arena.position + arena.size * 0.5)
	var dirs: Array[int] = []
	for dir: int in DungeonLayout.DIRS:
		if layout.has_door(cell, dir):
			dirs.append(dir)
	arena.doors = dirs
	arena.doors_locked = populate
	if populate:
		var rng := RandomNumberGenerator.new()
		rng.seed = content_seed
		_populate(rng)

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

# ---------------------------------------------------------------- 随机摆放
func _populate(rng: RandomNumberGenerator) -> void:
	# 起点房是干净的大厅: 不放障碍也不刷怪, 玩家一进来四扇门都是开着的
	if cell == layout.start_cell:
		return
	# 地面区域(房间局部坐标, World 的原点就是房间原点)
	var r := Rect2(arena.position, arena.size)
	var keep_out: Array[Rect2] = []
	var entries: Array[Vector2] = []
	for dir: int in DungeonLayout.DIRS:
		if layout.has_door(cell, dir):
			keep_out.append(_door_keep_out(dir, r))
			entries.append(to_local(arena.door_arrival(dir)))

	var blocks: Array[Rect2] = []
	for i in rng.randi_range(0, MAX_OBSTACLES):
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

	# 怪物: 按地牢的配置掷出这个房间的组成(普通房间看离起点房多深, Boss 房是 Boss + 跟班)。没有地牢定义就不刷
	var lineup: Array[String] = []
	if def != null:
		if cell == layout.boss_cell:
			lineup = def.roll_boss_room(rng)
		else:
			lineup = def.roll_room(layout.depth_of(cell), rng)

	var placed: Array[Vector2] = []
	for id in lineup:
		var m := MonsterDB.spawn(id)
		if m == null:
			continue   # 配置校验过, 走不到这里; 真走到了就少刷一只, 不卡住游戏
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

## 门内侧不准放东西的区域(房间局部坐标): 进出的落点周围要留空
func _door_keep_out(dir: int, r: Rect2) -> Rect2:
	match dir:
		DungeonLayout.Dir.LEFT:
			return Rect2(r.position.x, r.get_center().y - 100.0, 240.0, 200.0)
		DungeonLayout.Dir.RIGHT:
			return Rect2(r.end.x - 240.0, r.get_center().y - 100.0, 240.0, 200.0)
		DungeonLayout.Dir.UP:
			return Rect2(r.get_center().x - 120.0, r.position.y, 240.0, 128.0)
		_:
			return Rect2(r.get_center().x - 120.0, r.end.y - 128.0, 240.0, 128.0)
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
## 实在找不到就放宽对落点距离的要求, 再不行就站在房间中央。
func _pick_point(rng: RandomNumberGenerator, r: Rect2, foot: Vector2, blocks: Array[Rect2], entries: Array[Vector2], placed: Array[Vector2]) -> Vector2:
	for attempt in 80:
		var p := Vector2(rng.randf_range(r.position.x + 60.0, r.end.x - 60.0), rng.randf_range(r.position.y + 24.0, r.end.y - 24.0))
		if _free_of_blocks(p, foot, blocks) and _far_from(p, entries, SPAWN_CLEARANCE) and _far_from(p, placed, 64.0):
			return p
	for attempt in 80:
		var p := Vector2(rng.randf_range(r.position.x + 60.0, r.end.x - 60.0), rng.randf_range(r.position.y + 24.0, r.end.y - 24.0))
		if _free_of_blocks(p, foot, blocks):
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
