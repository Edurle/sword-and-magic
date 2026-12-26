@tool
class_name Obstacle
extends Node2D
## 地形障碍: 在地面平面上占据一块矩形区域(宽 × 纵深), 实体脚底的占地区域不能进入。
## 人物 / 怪物之间不卡位, 只有地形会卡位。
##
## 本节点的 position = 占地区域的左上角, size = (宽度, 纵深)。
## 和实体放在同一个开启 Y 排序的容器里, 就能按纵深正确地遮挡 / 被遮挡。
## 画面(任务 44, 配置里的 visual: 城镇大方块的 / 地牢障碍物表 obstacles.json 的): 有了就不再程序画方块,
## 画面的底边中点对在占地区域底边的中点上(见 ArtNode)。占地区域和 block_height 不变, 规则不依赖它

@export var size := Vector2(263, 80):
	set(value):
		size = value.max(Vector2(2.0, 2.0))
		queue_redraw()

## 方块在屏幕上的视觉高度, 只影响绘制
@export_range(8.0, 800.0, 1.0, "suffix:px") var block_height := 132.0:
	set(value):
		block_height = maxf(value, 8.0)
		queue_redraw()

@export_group("Colors")
@export var top_color := Color("707789")
@export var front_color := Color("414656")
@export var edge_color := Color("1c1f29")

## 画面(Art.parse 整理过的 visual); 空 = 程序画的方块
var visual: Dictionary = {}
var masonry: Texture2D = null
var _battle: BattleSpace = null
var _masonry_base := 1.0
var _masonry_shadow := 0.88

## props.base 表示底座在裁区内的像素行，悬垂的枝叶可画到这行以下。shadow 是投影宽度占比。
func set_masonry(id: String) -> void:
	var spec := RealmArt.find("props", id)
	masonry = RealmArt.crop(spec)
	_masonry_base = 1.0
	if masonry != null and spec.has("base"):
		_masonry_base = clampf(float(spec.base) / masonry.get_height(), 0.0, 1.0)
	_masonry_shadow = clampf(float(spec.get("shadow", 0.88)), 0.0, 1.0)
	queue_redraw()

func masonry_rect() -> Rect2:
	if masonry == null:
		return Rect2()
	var h := clampf(size.x * masonry.get_height() / masonry.get_width(), size.y, size.y + block_height)
	return Rect2(0, size.y - h * _masonry_base, size.x, h)

## 登记到碰撞管理器, 离开场景树时注销(列表里不会留下已释放的节点, 见 BattleSpace)
func _enter_tree() -> void:
	# 运行时生成的障碍: 这时 BattleSpace 已经在场景树里
	_battle = get_tree().get_first_node_in_group("battle_space") as BattleSpace
	if _battle != null:
		_battle.register_obstacle(self)

## 场景文件里排在 BattleSpace 前面的障碍: 进场景树时还找不到它, 整棵树就绪后再找一次
func _ready() -> void:
	if _battle == null:
		_battle = get_tree().get_first_node_in_group("battle_space") as BattleSpace
		if _battle != null:
			_battle.register_obstacle(self)
	_add_visual()

## 有画面就挂上(ArtNode): 画面的底边中点对在 _visual_anchor() 上
func _add_visual() -> void:
	if visual.is_empty():
		return
	var art := _make_art()
	if art != null:
		art.position = _visual_anchor()
		add_child(art)

## 画面节点: 一个只有一个状态的 ArtNode。Breakable 的有几个状态(待机 / 挨过打), 换成它自己的
func _make_art() -> ArtNode:
	return ArtNode.one(visual)

## 画面的锚点: 占地区域底边的中点(Obstacle 的原点在占地区域的左上角)。Prop 的在自己的落脚点上
func _visual_anchor() -> Vector2:
	return Vector2(size.x * 0.5, size.y)

## 换了占地区域的大小(障碍物表的那种套上定义的时候): 画面跟着挪到底边的中点上
func set_footprint(p_size: Vector2) -> void:
	size = p_size
	for child in get_children():
		if child is ArtNode:
			child.position = _visual_anchor()

func _exit_tree() -> void:
	if _battle != null and is_instance_valid(_battle):
		_battle.unregister_obstacle(self)

## 世界坐标下的占地区域
func footprint() -> Rect2:
	return Rect2(global_position, size)

## 区域图集里的静态摆设贴地投影，独立原画沿用自身的光影。
func _draw_footing() -> void:
	if visual.get("contact", false) and visual.get("anchor") == "bottom":
		var base: Vector2 = _visual_anchor() + visual.offset
		RealmArt.draw_contact(self, base + Vector2.UP * 4, visual.region.size.x * visual.scale.x * 0.79, 0.3)

func _draw() -> void:
	if masonry != null:
		var inset := _masonry_base < 1.0
		var foot := _visual_anchor()
		if inset:
			foot.y -= 2.0
		RealmArt.draw_contact(self, foot, size.x * _masonry_shadow, 0.52 if inset else 0.34)
		draw_texture_rect(masonry, masonry_rect(), false)
		return
	if not visual.is_empty():
		_draw_footing()
		return   # 有画面: ArtNode 画的, 方块不画了
	# 程序画的占位画面是按人物 105 高的时候写的: 整体放大(GameData.PLACEHOLDER_SCALE), 占地和高度先换回那一套坐标
	var k := GameData.PLACEHOLDER_SCALE
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
	var s := size / k
	var top := Rect2(Vector2(0.0, -block_height / k), s)
	var front := Rect2(Vector2(0.0, s.y - block_height / k), Vector2(s.x, block_height / k))

	# 前立面: 上浅下深 + 交错砖缝
	var light := front_color.lightened(0.10)
	var dark := front_color.darkened(0.18)
	draw_polygon(PackedVector2Array([front.position, Vector2(front.end.x, front.position.y), front.end, Vector2(front.position.x, front.end.y)]), PackedColorArray([light, light, dark, dark]))
	var rows := maxi(1, int(block_height / k / 16.0))
	for i in rows:
		var y0 := front.position.y + front.size.y * i / rows
		var y1 := front.position.y + front.size.y * (i + 1) / rows
		if i > 0:
			draw_line(Vector2(0.0, y0), Vector2(s.x, y0), Color(0, 0, 0, 0.18), 1.0)
		var x := 0.0 if i % 2 == 0 else 16.0
		while x < s.x:
			draw_line(Vector2(x, y0), Vector2(x, y1), Color(0, 0, 0, 0.14), 1.0)
			x += 32.0

	# 顶面
	draw_rect(top, top_color)
	draw_rect(top.grow(-3), top_color.lightened(0.08))
	draw_rect(top, edge_color, false, 2.0)
	draw_rect(front, edge_color, false, 2.0)
