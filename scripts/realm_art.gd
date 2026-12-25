class_name RealmArt
extends RefCounted
## 静态美术层。所有索引按原有 id 配置，未知内容留给原来的美术。
## 图集沿用 Art 的纹理缓存，取子图只建视口，不切文件、不改碰撞。

const PATH := "res://data/realm_art.json"
static var _book: Dictionary = _read()

static func _read() -> Dictionary:
	if not FileAccess.file_exists(PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not parsed is Dictionary or not parsed.get("enabled", false):
		return {}
	return parsed

static func sheet(key: String) -> Texture2D:
	var path: String = _book.get("sheets", {}).get(key, "")
	return Art.texture(path) if path != "" else null

static func world() -> Texture2D:
	return sheet(_book.get("world", ""))

static func find(group: String, id: String) -> Dictionary:
	return _book.get(group, {}).get(id, {})

static func enemy(area_id: String, monster_id: String) -> Dictionary:
	return find("enemies", area_id).get(monster_id, {})

static func room(area_id: String, kind: String) -> Dictionary:
	var art := find("areas", area_id)
	if art.is_empty():
		return {}
	var scene := art.duplicate()
	scene.merge(art.get(kind, {}), true)
	scene["light"] = Color.from_string(_book.get("light", {}).get(kind, "ffffff"), Color.WHITE)
	return scene

static func crop(entry: Dictionary) -> AtlasTexture:
	if entry.is_empty():
		return null
	var texture := sheet(entry.get("sheet", ""))
	var box: Array = entry.get("rect", [])
	if texture == null or box.size() != 4:
		return null
	var rect := Rect2(box[0], box[1], box[2], box[3])
	if not rect.has_area() or not Rect2(Vector2.ZERO, texture.get_size()).encloses(rect):
		return null
	var piece := AtlasTexture.new()
	piece.atlas = texture
	piece.region = rect
	piece.filter_clip = true
	return piece

## y = 0 是可走区的后沿。墙与地面独立取样。多屏沿接缝镜像铺设，不拉宽建筑。
## 镜头上抬时仅延展画面顶端，不移动脚下的地砖。
static func draw_stage(canvas: CanvasItem, entry: Dictionary, frame: Rect2, view: Rect2) -> bool:
	var piece := crop(entry)
	if piece == null or frame.position.y >= 0.0 or frame.end.y <= 0.0:
		return false
	var cut := float(entry.get("wall", 0))
	var source := piece.region
	if cut <= 0 or cut >= source.size.y:
		return false
	var tint: Color = entry.get("light", Color.WHITE)
	var wall := Rect2(source.position, Vector2(source.size.x, cut))
	var floor_tile := Rect2(source.position + Vector2(0, cut), Vector2(source.size.x, source.size.y - cut))
	var columns := maxi(1, roundi(frame.size.x / 1280.0))
	var rows := maxi(1, roundi(frame.end.y / 384.0))
	var w := frame.size.x / columns
	var h := frame.end.y / rows
	for i in columns:
		var flip := i % 2 != 0
		var x := frame.position.x + w * (i + int(flip))
		var sx := -1.0 if flip else 1.0
		canvas.draw_set_transform(Vector2(x, frame.position.y), 0.0, Vector2(sx, 1))
		var extra := frame.position.y - view.position.y
		if extra > 0:
			canvas.draw_texture_rect_region(piece.atlas, Rect2(0, -extra, w, extra), Rect2(wall.position, Vector2(wall.size.x, 2)), tint)
		canvas.draw_texture_rect_region(piece.atlas, Rect2(0, 0, w, -frame.position.y), wall, tint)
		for j in rows:
			var back := j % 2 != 0
			canvas.draw_set_transform(Vector2(x, h * (j + int(back))), 0.0, Vector2(sx, -1 if back else 1))
			canvas.draw_texture_rect_region(piece.atlas, Rect2(0, 0, w, h), floor_tile, tint)
	canvas.draw_set_transform(Vector2.ZERO)
	return true
