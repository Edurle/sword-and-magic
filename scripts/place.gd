class_name Place
extends Node2D
## 一块场地: 一屏大小的安全区(地面 Arena + 世界 World), 没有怪物。城镇的一个街区。
## 由 PlaceMap 按 GameData.PlaceDef 生成(配置里的写法见 TownDB), 摆在地图的格子上。本节点的 position = 场地在屏幕上的左上角
## (= cell * SIZE), World 的原点就是场地原点:
##   - 房子, 摊位, 树 ... 摆在 World 里, 挡路的那些同时也是地形
##   - 后墙脚下立着门(Portal), 走进去打开世界地图, 选中它通向的区域
##   - 边缘上有出口(ExitDef): 走出去换到相邻的场地
## 每块场地正好一屏宽(1280), 地面横向铺满整屏; 纵深可以各不相同(PlaceDef.depth), 前沿都在 FRONT_Y。
##
## 玩家的落点: 从某个出口过来时站在对面那条边的里面(arrival_from), 从门过来时站在那扇门的前方(arrival_at_portal)。

## 门的脚线离后墙脚(地面上沿)多远
const GATE_INSET := 40.0

## 一块场地正好一屏
const SIZE := Vector2(1280, 720)
## 地面前沿的 y: 所有场地都一样, 纵深不同只改上沿
const FRONT_Y := 592.0
## 从开放的边缘进来时, 落点离地面两端(上沿 / 下沿)至少留这么多
const EDGE_MARGIN := 48.0
## 从门洞进来时, 落点离门洞两端至少留这么多
const DOOR_MARGIN := 24.0
## 一张地图的配色(MapDef.palette)可以写的键, 值是颜色: 地面砖的两种颜色、天空、远山、地台前立面(见 _apply_palette)。
## 没写的键用场地自己的默认颜色; 读配置时按它认键(TownDB)
const PALETTE_KEYS := ["ground_a", "ground_b", "sky_top", "sky_horizon", "hills_far", "hills_near", "front_top", "front_bottom"]

@onready var arena: Arena = $Arena
@onready var world: Node2D = $World

## 这块场地的定义, 进场景树之前由 PlaceMap 设置
var def: GameData.PlaceDef = null
## 所在地图的配色, 进场景树之前由 PlaceMap 设置
var palette: Dictionary = {}
## 所在地图(城镇)给门配的画面(MapDef.portal), 进场景树之前由 PlaceMap 设置(区域的 portal 盖过它)
var gate_visual: Dictionary = {}
## 在地图上的格子
var cell := Vector2i.ZERO
var portals: Array[Portal] = []
## 这个街区里开店的 NPC, 第一次有人问 keepers() 的时候数一遍记下(见 keepers)
var _keepers: Array[Prop] = []
var _keepers_listed := false
## 这个街区里写了 npc 的 NPC, 第一次有人问 npcs() 的时候数一遍记下(见 npcs)
var _npcs: Array[Prop] = []
var _npcs_listed := false
## 场地在屏幕上的中心(世界坐标), 镜头对准这里
var center := Vector2.ZERO

func _ready() -> void:
	build(def if def != null else GameData.PlaceDef.new("empty", "Empty"))

## 按 PlaceDef 生成这块场地。定义里的 cell 决定它在地图上的位置。
func build(p_def: GameData.PlaceDef) -> void:
	def = p_def
	cell = def.cell
	position = Vector2(cell) * SIZE
	center = to_global(SIZE * 0.5)
	# 地面铺满整屏宽, 前沿固定, 纵深由定义决定
	arena.position = Vector2(0.0, FRONT_Y - def.depth)
	arena.size = Vector2(SIZE.x, def.depth)
	_apply_palette(palette)
	# 边缘上的出口: 开放的边缘(街道通到屏幕边)整条边都能走, 门洞开在正中
	var dirs: Array[int] = []
	var open: Array[int] = []
	for e in def.exits:
		dirs.append(e.dir)
		if e.is_open():
			open.append(e.dir)
	arena.doors = dirs
	arena.open_edges = open
	arena.doors_locked = false
	arena.bg = def.bg
	arena.painting = RealmArt.find("town", def.id)
	for b in def.blocks:
		var ob := Obstacle.new()
		ob.position = b["rect"].position
		ob.size = b["rect"].size
		ob.block_height = b["height"]
		ob.top_color = b["top"]
		ob.front_color = b["front"]
		ob.visual = RealmArt.furnish(b.get("visual", {}))
		world.add_child(ob)
	for p in def.props:
		var prop := Prop.make(p)
		prop.visual = RealmArt.furnish(prop.visual)
		world.add_child(prop)
	# 门在后墙脚下从左到右均匀排开。画面: 区域自己写的优先, 不然城镇的, 都没有 = 程序画的拱门
	var count := def.portals.size()
	for p in def.portals:
		var portal := Portal.new()
		portal.setup(p)
		var area := WorldDB.area(p.target_id)
		if area != null and not area.portal.is_empty():
			portal.set_visual(area.portal)
		elif not gate_visual.is_empty():
			portal.set_visual(gate_visual)
		portal.stand_at(arena.size.x * float(p.slot + 1) / float(count + 1), arena.position.y + GATE_INSET)
		world.add_child(portal)
		portals.append(portal)

## 场地的配色: 地面砖的两种颜色, 天空和远山(键见 PALETTE_KEYS)。没写的键保留场地原来的颜色。
## 地台前立面没有单独指定时, 用地面颜色加深。
func _apply_palette(p: Dictionary) -> void:
	arena.outdoor = true
	arena.tile_color_a = p.get("ground_a", arena.tile_color_a)
	arena.tile_color_b = p.get("ground_b", arena.tile_color_b)
	arena.sky_top = p.get("sky_top", arena.sky_top)
	arena.sky_horizon = p.get("sky_horizon", arena.sky_horizon)
	arena.hills_far = p.get("hills_far", arena.hills_far)
	arena.hills_near = p.get("hills_near", arena.hills_near)
	arena.front_top = p.get("front_top", arena.tile_color_b.darkened(0.62))
	arena.front_bottom = p.get("front_bottom", arena.tile_color_b.darkened(0.8))
	arena.queue_redraw()

## 玩家的脚底是否走出了场地边缘上的出口(向外走到门槛)。返回方向(DungeonLayout.Dir), 没有返回 -1。
func exit_dir(feet: Vector2, motion: Vector2) -> int:
	return arena.exit_dir(feet, motion)

## dir 方向上的出口, 没有返回 null
func exit_in(dir: int) -> GameData.ExitDef:
	return def.exit_in(dir)

## 从 dir 那条边(出口 / 门洞)走进场地时站的位置(世界坐标)。
## across = 沿边方向的坐标(左右边用脚底的 y, 上下边用脚底的 x), 尽量保留, 但要落在那条边的范围里:
## 开放的边缘 = 整条边, 离地面两端留 EDGE_MARGIN; 门洞离两端留 DOOR_MARGIN
func arrival_from(dir: int, across: float) -> Vector2:
	var r := arena.ground_rect()
	var margin := EDGE_MARGIN if arena.is_open_edge(dir) else DOOR_MARGIN
	across = arena.clamp_to_range(dir, across, margin)
	var inset := arena.door_arrive_inset
	match dir:
		DungeonLayout.Dir.LEFT: return Vector2(r.position.x + inset, across)
		DungeonLayout.Dir.RIGHT: return Vector2(r.end.x - inset, across)
		DungeonLayout.Dir.UP: return Vector2(across, r.position.y + inset)
	return Vector2(across, r.end.y - inset)

## 这块场地的开局位置(世界坐标)
func spawn_point() -> Vector2:
	return to_global(def.spawn)

## 这个街区里开店的 NPC(摆设里写了 shop 的, 见 Prop.is_keeper), 按摆放的顺序。小地图上标出来用。
## 摆设建好之后不变, 所以第一次问的时候数一遍就记下
func keepers() -> Array[Prop]:
	if not _keepers_listed:
		_keepers_listed = true
		_keepers.clear()
		for node in world.get_children():
			var npc := node as Prop
			if npc != null and npc.is_keeper():
				_keepers.append(npc)
	return _keepers

## 这个街区里写了 npc 的 NPC(能给任务的那种), 按摆放的顺序。摆设建好之后不变, 第一次问的时候数一遍就记下
func npcs() -> Array[Prop]:
	if not _npcs_listed:
		_npcs_listed = true
		_npcs.clear()
		for node in world.get_children():
			var npc := node as Prop
			if npc != null and npc.npc != "":
				_npcs.append(npc)
	return _npcs

## 从 target_id(区域的 id)那扇门过来时站的位置: 那扇门的正前方。找不到这扇门时站在场地中央附近。
func arrival_at_portal(target_id: String) -> Vector2:
	for portal in portals:
		if portal.target_id == target_id:
			return portal.arrival()
	return def.spawn
