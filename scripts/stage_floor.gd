class_name StageFloor
extends TileMapLayer
## 静态场景的地面。按原图的半尺寸排砖。普通路面用 48 × 20 的格子；冰原、炉区和森林各有一套瓦片与铺法。
## data/realm_art.json 的 paving 给出取样四角、材质和装饰；场景的 floor 选择配方。
## 森林地牢的 stone 和 litter 分别指定石色与散落物颜色。可选的 crest 取一格圆形镶纹，中心锁在可走区中央。
## 由房间建立时填入格子，不参与寻路和碰撞，不随视口移动。每套瓦片表只建一次，光照和格子属于各自房间。

const SURFACE := preload("res://assets/shaders/sylvana.gdshader")
const PATTERNS := {
	"atlas": preload("res://assets/shaders/stage_floor.gdshader"),
	"glacier": preload("res://assets/shaders/glacier.gdshader"),
	"foundry": preload("res://assets/shaders/foundry.gdshader"),
	"woodland": preload("res://assets/shaders/woodland.gdshader"),
}
const CELL := Vector2i(96, 40)
const VARIANTS := 16
const SCALE := 0.5

class Palette extends RefCounted:
	var tiles := TileSet.new()
	var template := ShaderMaterial.new()

static var _palettes: Dictionary[String, Palette] = {}
var surface := Rect2()

## 校验一整张石板表，避免纹理外取样。读不到时保留原始背景。
static func _bake(pattern: String, spec: Dictionary) -> Palette:
	if _palettes.has(pattern):
		return _palettes[pattern]
	if not PATTERNS.has(pattern):
		return null
	var cell := CELL
	var grid := Vector2i(6, VARIANTS)
	if pattern != "atlas":
		var size: Array = spec.get("cell", [])
		if size.size() != 2 or not ItemDB.whole_number(size[0], 1) or not ItemDB.whole_number(size[1], 1):
			return null
		cell = Vector2i(size[0], size[1])
		if pattern != "woodland":
			grid = Vector2i(8, 4)
	var texture := RealmArt.sheet(spec.get("sheet", ""))
	var quads: Array = spec.get("slabs", [])
	if texture == null or texture.get_width() < cell.x * grid.x or texture.get_height() < cell.y * grid.y or quads.size() != VARIANTS:
		return null
	var north := PackedVector4Array()
	var south := PackedVector4Array()
	for q: Variant in quads:
		if not q is Array or q.size() != 8:
			return null
		for i in 8:
			if not (q[i] is float or q[i] is int) or q[i] < 0 or q[i] >= texture.get_size()[i % 2]:
				return null
		north.append(Vector4(q[0], q[1], q[2], q[3]))
		south.append(Vector4(q[4], q[5], q[6], q[7]))
	var source := TileSetAtlasSource.new()
	source.use_texture_padding = false
	source.texture = texture
	source.texture_region_size = cell
	# 普通石板、苔石用 6 列记录长度和位置。冰面和炉板是 4×4 组，每组左右各一格。
	for y in grid.y:
		for x in grid.x:
			source.create_tile(Vector2i(x, y))
	var palette := Palette.new()
	palette.tiles.tile_size = cell
	palette.tiles.add_source(source, 0)
	palette.template.shader = PATTERNS[pattern]
	palette.template.set_shader_parameter("cell_pixels", Vector2(cell))
	palette.template.set_shader_parameter("north", north)
	palette.template.set_shader_parameter("south", south)
	_palettes[pattern] = palette
	return palette

## 冰面裂纹以地面坐标连续穿过格边；炉板两行一错。末尾的半块由房间边缘裁切。
func _lay_pairs(pattern: String, seed_value: int) -> void:
	var cells := Vector2i((surface.size / (Vector2(tile_set.tile_size) * SCALE)).ceil())
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for row in cells.y:
		var offset := 0
		if pattern == "foundry":
			offset = (row >> 1) % 2
		var prev := -1
		for start in range(-offset, cells.x, 2):
			var index := rng.randi_range(0, VARIANTS - 1)
			if index == prev:
				index = (index + 1) % VARIANTS
			prev = index
			for side in 2:
				var x: int = start + side
				if x >= 0 and x < cells.x:
					set_cell(Vector2i(x, row), 0, Vector2i(2 * (index % 4) + side, index >> 2))

## 从场地后沿左端排到最前。单独的随机流不影响掉落、怪物位置或战斗结果。
func _lay_stones(pattern: String, seed_value: int) -> void:
	var cells := Vector2i((surface.size / (Vector2(tile_set.tile_size) * SCALE)).ceil())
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
			if pattern == "atlas" and variant in [10, 11, 13, 14] and rng.randf() < 0.86:
				variant = rng.randi_range(0, 9)
			if variant == previous:
				variant = (variant + 4) % (10 if pattern == "atlas" else VARIANTS)
			previous = variant
			var column: int = [0, 0, 1, 3][length]
			for i in length:
				set_cell(Vector2i(x + i, row), 0, Vector2i(column + i, variant))
			x += length
		above = joints

## 地牢可配 surface 图集裁区和在地图中的平铺尺寸 span，organic 用于岩层，wet 控制积水反光。
## scatter 图集画面只在墙根和台沿出现，不参与占地。
## 小图缺失或尺寸不合法时继续用原来的苔石。房间的几何铺法、随机数和地面坐标都不变。
static func _surface(spec: Dictionary) -> ShaderMaterial:
	var span: Array = spec.get("span", [])
	if span.size() != 2 or not ItemDB.whole_number(span[0], 1) or not ItemDB.whole_number(span[1], 1):
		return null
	var piece := RealmArt.crop(spec)
	if piece == null:
		return null
	var shader := ShaderMaterial.new()
	shader.shader = SURFACE
	var rect := piece.region
	shader.set_shader_parameter("ground_paint", piece.atlas)
	shader.set_shader_parameter("paint_rect", Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
	shader.set_shader_parameter("paint_span", Vector2(span[0], span[1]))
	var litter := RealmArt.crop(spec.get("scatter", {}))
	if litter != null:
		var box := litter.region
		shader.set_shader_parameter("debris", litter.atlas)
		shader.set_shader_parameter("debris_rect", Vector4(box.position.x, box.position.y, box.size.x, box.size.y))
	shader.set_shader_parameter("organic", bool(spec.get("organic", false)))
	shader.set_shader_parameter("wet", clampf(float(spec.get("wet", 0.0)), 0.0, 1.0))
	return shader


## 局部坐标 y=0 为墙脚。光照贴图是场景原画下半部分，永远不拿它做砖的纹理。
func build(entry: Dictionary, frame: Rect2) -> bool:
	var style := RealmArt.find("paving", entry.get("floor", ""))
	var piece := RealmArt.crop(entry)
	var wall := float(entry.get("wall", 0))
	if style.is_empty() or piece == null or wall <= 0 or wall >= piece.region.size.y or frame.position.y >= 0 or frame.end.y <= 0:
		return false
	var pattern := str(entry.floor) if style.has("sheet") else "atlas"
	var book := RealmArt.find("paving", "atlas") if pattern == "atlas" else style
	var palette := _bake(pattern, book)
	if palette == null:
		return false
	surface = Rect2(frame.position.x, 0, frame.size.x, frame.end.y)
	name = "StoneFloor"
	position = surface.position
	scale = Vector2.ONE * SCALE
	show_behind_parent = true
	collision_enabled = false
	navigation_enabled = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tile_set = palette.tiles
	var shader: ShaderMaterial
	if pattern == "woodland" and entry.has("stone") and entry.has("surface"):
		shader = _surface(entry.surface)
	if shader == null:
		shader = palette.template.duplicate() as ShaderMaterial
	var swatch := piece.region.grow_individual(0, -wall, 0, 0)
	shader.set_shader_parameter("plate", piece.atlas)
	shader.set_shader_parameter("light_rect", Vector4(swatch.position.x, swatch.position.y, swatch.size.x, swatch.size.y))
	shader.set_shader_parameter("light_period", Vector2(DungeonLayout.UNIT.x, surface.size.y))
	if pattern == "woodland" and entry.has("stone"):
		shader.set_shader_parameter("stone_tone", Color.from_string(entry.stone, Color.TRANSPARENT))
		shader.set_shader_parameter("foliage", Color.from_string(entry.get("litter", ""), Color.TRANSPARENT))
		var crest := RealmArt.crop(entry.get("crest", {}))
		if crest != null:
			var box := crest.region
			shader.set_shader_parameter("mosaic", crest.atlas)
			shader.set_shader_parameter("inset", Vector4(box.position.x, box.position.y, box.size.x, box.size.y))
			var width := minf(surface.size.x * 0.56, minf(752.0, (surface.size.y - DungeonLayout.FRONT_DEPTH) * 1.55))
			shader.set_shader_parameter("seal", Vector3(surface.size.x * 0.5, (surface.size.y - DungeonLayout.FRONT_DEPTH) * 0.5, maxf(0.0, width)))
	if pattern == "atlas":
		var decoration := RealmArt.sheet(entry.get("pavement", book.get("ornament", "")))
		if decoration == null:
			return false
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
	var seed_value := hash([entry.get("sheet"), piece.region.position, surface.size])
	if pattern == "atlas" or pattern == "woodland":
		_lay_stones(pattern, seed_value)
	else:
		_lay_pairs(pattern, seed_value)
	return true

func _ready() -> void:
	if material is ShaderMaterial:
		material.set_shader_parameter("origin", global_position)
