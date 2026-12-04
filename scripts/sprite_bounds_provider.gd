class_name SpriteBoundsProvider
extends BoundsProvider
## Sprite2D / AnimatedSprite2D 的包围盒计算。
## 默认取"非透明像素的紧密包围盒"(每个纹理帧只计算一次并缓存), 跳跃、受击等姿势也各自有对应的包围盒。
## 攻击状态里 Entity 不问它: 包围盒冻在出招那一刻的身体(Entity._freeze_body), 所以挥剑时剑伸出去、碰撞体不会跟着变宽

enum Mode { ALPHA_TIGHT, FRAME_RECT }

@export var target: NodePath
@export var mode: Mode = Mode.ALPHA_TIGHT

## 纹理 id -> Image(避免对同一张图集反复解压)
static var _image_cache: Dictionary = {}
## "纹理id|裁剪区" -> 紧密包围盒(相对裁剪区左上角)
static var _used_cache: Dictionary = {}

func get_local_rect() -> Rect2:
	var node := get_node_or_null(target)
	if node is AnimatedSprite2D:
		return _rect_for_animated(node)
	if node is Sprite2D:
		return _rect_for_sprite(node)
	return fallback_rect

func get_space_node() -> Node2D:
	var node := get_node_or_null(target)
	if node is Node2D:
		return node
	return get_parent() as Node2D

func _rect_for_animated(a: AnimatedSprite2D) -> Rect2:
	var frames := a.sprite_frames
	if frames == null or not frames.has_animation(a.animation):
		return fallback_rect
	var tex := frames.get_frame_texture(a.animation, a.frame)
	if tex == null:
		return fallback_rect
	var size := tex.get_size()
	var rect := Rect2(Vector2.ZERO, size)
	if mode == Mode.ALPHA_TIGHT:
		var used := _used_rect(tex, Rect2i(Vector2i.ZERO, Vector2i(size)))
		rect = Rect2(used)
	if a.centered:
		rect.position -= size * 0.5
	rect.position += a.offset
	# AnimatedSprite2D 的 flip 是围绕节点原点镜像
	if a.flip_h:
		rect.position.x = -(rect.position.x + rect.size.x)
	if a.flip_v:
		rect.position.y = -(rect.position.y + rect.size.y)
	return rect

func _rect_for_sprite(s: Sprite2D) -> Rect2:
	var tex := s.texture
	if tex == null:
		return fallback_rect
	var dst := s.get_rect()
	var rect := Rect2(Vector2.ZERO, dst.size)
	if mode == Mode.ALPHA_TIGHT:
		rect = Rect2(_used_rect(tex, _frame_region(s, tex)))
	# Sprite2D 的 flip 是在绘制矩形内部镜像
	if s.flip_h:
		rect.position.x = dst.size.x - rect.position.x - rect.size.x
	if s.flip_v:
		rect.position.y = dst.size.y - rect.position.y - rect.size.y
	rect.position += dst.position
	return rect

func _frame_region(s: Sprite2D, tex: Texture2D) -> Rect2i:
	if s.region_enabled:
		return Rect2i(s.region_rect)
	var size := tex.get_size()
	var cell := Vector2i(size / Vector2(s.hframes, s.vframes))
	return Rect2i(Vector2i(s.frame % s.hframes, s.frame / s.hframes) * cell, cell)

## crop: 在"帧纹理"坐标系中的裁剪区(AtlasTexture 时为其 region 内部的坐标)。
## 返回 crop 之内的紧密包围盒, 原点为 crop 左上角。
static func _used_rect(tex: Texture2D, crop: Rect2i) -> Rect2i:
	var key := "%d|%d|%d|%d|%d" % [tex.get_instance_id(), crop.position.x, crop.position.y, crop.size.x, crop.size.y]
	if _used_cache.has(key):
		return _used_cache[key]
	var full := Rect2i(Vector2i.ZERO, crop.size)
	var result := full
	if tex is AtlasTexture:
		var at := tex as AtlasTexture
		if at.atlas != null:
			var img := _texture_image(at.atlas)
			if img != null:
				result = _scan_used(img.get_region(Rect2i(Rect2i(at.region).position + crop.position, crop.size)))
	else:
		var img := _texture_image(tex)
		if img != null:
			result = _scan_used(img.get_region(crop))
	if result.size.x <= 0 or result.size.y <= 0:
		result = full
	_used_cache[key] = result
	return result

static func _texture_image(tex: Texture2D) -> Image:
	var id := tex.get_instance_id()
	if _image_cache.has(id):
		return _image_cache[id]
	var img := tex.get_image()
	if img != null and img.is_compressed():
		img.decompress()
	_image_cache[id] = img
	return img

static func _scan_used(img: Image) -> Rect2i:
	if img.has_method("get_used_rect"):
		return img.get_used_rect()
	# 旧版本没有 get_used_rect 时的手动扫描
	img.convert(Image.FORMAT_RGBA8)
	var min_x := img.get_width()
	var min_y := img.get_height()
	var max_x := -1
	var max_y := -1
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.0:
				min_x = mini(min_x, x)
				min_y = mini(min_y, y)
				max_x = maxi(max_x, x)
				max_y = maxi(max_y, y)
	if max_x < 0:
		return Rect2i()
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)
