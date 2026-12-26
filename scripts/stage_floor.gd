class_name StageFloor
extends TileMapLayer
## 静态场景的地面。半尺寸排砖，一格 48 × 20；短、中、长三种石板分别占 1、2、3 格。
## data/realm_art.json 的 paving 给出取样四角、材质和装饰；场景的 floor 选择配方。
## 由房间建立时填入格子，不参与寻路和碰撞，不随视口移动。图集只建一次，光照和格子属于各自房间。

const STONE := preload("res://assets/shaders/stage_floor.gdshader")
const CELL := Vector2i(96, 40)
const VARIANTS := 16
const SCALE := 0.5
static var _stone_set: TileSet
static var _template: ShaderMaterial
var surface := Rect2()

## 校验一整张石板表，避免纹理外取样。读不到时保留原始背景。
static func _bake(spec: Dictionary) -> bool:
	if _stone_set != null:
		return true
	var texture := RealmArt.sheet(spec.get("sheet", ""))
	var quads: Array = spec.get("slabs", [])
	if texture == null or texture.get_width() < CELL.x * 6 or texture.get_height() < CELL.y * VARIANTS or quads.size() != VARIANTS:
		return false
	var north := PackedVector4Array()
	var south := PackedVector4Array()
	for q: Variant in quads:
		if not q is Array or q.size() != 8:
			return false
		for i in 8:
			if not (q[i] is float or q[i] is int) or q[i] < 0 or q[i] >= texture.get_size()[i % 2]:
				return false
		north.append(Vector4(q[0], q[1], q[2], q[3]))
		south.append(Vector4(q[4], q[5], q[6], q[7]))
	var source := TileSetAtlasSource.new()
	source.use_texture_padding = false
	source.texture = texture
	source.texture_region_size = CELL
	# UV 的列号表示石板长度和本格在石板上的位置，行号表示原图中的哪一块。
	for y in VARIANTS:
		for x in 6:
			source.create_tile(Vector2i(x, y))
	_stone_set = TileSet.new()
	_stone_set.tile_size = CELL
	_stone_set.add_source(source, 0)
	_template = ShaderMaterial.new()
	_template.shader = STONE
	_template.set_shader_parameter("cell_pixels", Vector2(CELL))
	_template.set_shader_parameter("north", north)
	_template.set_shader_parameter("south", south)
	return true

## 从场地后沿左端排到最前。单独的随机流不影响掉落、怪物位置或战斗结果。
func _lay(seed_value: int) -> void:
	var cells := Vector2i((surface.size / (Vector2(CELL) * SCALE)).ceil())
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var above := {}
	for row in cells.y:
		var x := 0
		var previous := -1
		var joints := {}
		while x < cells.x:
			var length := 3 if rng.randf() < 0.34 else 2
			if x == 0 and row % 2 == 1:
				length = 1
			if above.has(x + length):
				length = 2 if length != 2 else 3
				if above.has(x + length):
					length = 1 if not above.has(x + 1) else 3
			length = mini(length, cells.x - x)
			joints[x + length] = true
			# 10、11、13、14 号有明显弧线，仅偶尔出现。相邻的整砖不复用同一片。
			var variant := rng.randi_range(0, VARIANTS - 1)
			if variant in [10, 11, 13, 14] and rng.randf() < 0.86:
				variant = rng.randi_range(0, 9)
			if variant == previous:
				variant = (variant + 4) % 10
			previous = variant
			var column: int = [0, 0, 1, 3][length]
			for i in length:
				set_cell(Vector2i(x + i, row), 0, Vector2i(column + i, variant))
			x += length
		above = joints

## 局部坐标 y=0 为墙脚。光照贴图是场景原画下半部分，永远不拿它做砖的纹理。
func build(entry: Dictionary, frame: Rect2) -> bool:
	var style := RealmArt.find("paving", entry.get("floor", ""))
	var piece := RealmArt.crop(entry)
	var wall := float(entry.get("wall", 0))
	if style.is_empty() or piece == null or wall <= 0 or wall >= piece.region.size.y or frame.position.y >= 0 or frame.end.y <= 0:
		return false
	var book := RealmArt.find("paving", "atlas")
	if not _bake(book):
		return false
	var decoration := RealmArt.sheet(entry.get("pavement", book.get("ornament", "")))
	if decoration == null:
		return false
	surface = Rect2(frame.position.x, 0, frame.size.x, frame.end.y)
	name = "StoneFloor"
	position = surface.position
	scale = Vector2.ONE * SCALE
	show_behind_parent = true
	collision_enabled = false
	navigation_enabled = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tile_set = _stone_set
	var shader := _template.duplicate() as ShaderMaterial
	var swatch := piece.region.grow_individual(0, -wall, 0, 0)
	shader.set_shader_parameter("plate", piece.atlas)
	shader.set_shader_parameter("light_rect", Vector4(swatch.position.x, swatch.position.y, swatch.size.x, swatch.size.y))
	shader.set_shader_parameter("light_period", Vector2(DungeonLayout.UNIT.x, surface.size.y))
	shader.set_shader_parameter("contrast", float(style.get("contrast", 1.0)))
	shader.set_shader_parameter("moss", float(style.get("moss", 0.0)))
	shader.set_shader_parameter("leaves", float(style.get("leaves", 0.0)))
	shader.set_shader_parameter("ornament", decoration)
	shader.set_shader_parameter("compass", bool(style.get("compass", false)))
	var seal: Array = book.get("seal", [])
	if seal.size() != 4:
		return false
	shader.set_shader_parameter("seal", Vector4(seal[0], seal[1], seal[2], seal[3]))
	shader.set_shader_parameter("border", Color.from_string(style.get("border", ""), Color.TRANSPARENT))
	shader.set_shader_parameter("extent", surface.size)
	var tint: Color = entry.get("light", Color.WHITE)
	shader.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	material = shader
	_lay(hash([entry.get("sheet"), piece.region.position, surface.size]))
	return true

func _ready() -> void:
	if material is ShaderMaterial:
		material.set_shader_parameter("origin", global_position)
