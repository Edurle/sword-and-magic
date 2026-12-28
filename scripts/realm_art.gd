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
	# 同一套战斗模板在不同副本可以对应不同首领。图集索引跟随静态素材，保留区域回退。
	for area: String in ["ignis","strum","nordheim","zephyr","absus","terra"]:
		var path := "res://assets/monsters/%s/atlas.json" % area
		if not FileAccess.file_exists(path):
			continue
		var atlas: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if atlas is Dictionary:
			parsed.sheets.merge(atlas.get("sheets", {}))
			parsed["artifacts_" + area] = atlas.get("artifacts", {})
			parsed["bosses_" + area] = atlas.get("bosses", {})
			parsed["panoramas_" + area] = atlas.get("panoramas", {})
	return parsed

static func sheet(key: String) -> Texture2D:
	var path: String = _book.get("sheets", {}).get(key, "")
	return Art.texture(path) if path != "" else null

static func world() -> Texture2D:
	return sheet(_book.get("world", ""))

static func find(group: String, id: String) -> Dictionary:
	return _book.get(group, {}).get(id, {})

## 技能树、战斗栏和计时增益共用同一图标。缓存裁区，缺配置时沿用技能定义里的原图。
static var _skills: Dictionary = {}

static func skill_icon(id: String, fallback: String) -> Texture2D:
	if not _skills.has(id):
		_skills[id] = crop(find("ability_icons", id))
	return _skills[id] if _skills[id] != null else UiKit.icon(fallback)

## 背包、穿戴、快捷栏和商店共用。自带裁区的掉落图优先，缺图保留物品原有图标。
static var _loot: Dictionary = {}

static func item_icon(item: ItemDef) -> Texture2D:
	if item.icon.contains("#"):
		return UiKit.icon(item.icon)
	if not _loot.has(item.id):
		_loot[item.id] = crop(find("loot_icons", item.id))
	return _loot[item.id] if _loot[item.id] != null else UiKit.icon(item.icon)

static func enemy(area_id: String, monster_id: String, dungeon_id := "") -> Dictionary:
	if dungeon_id != "":
		var spec := find("bosses_" + area_id, dungeon_id)
		if spec.get("monster", "") == monster_id:
			return spec
	return find("enemies", area_id).get(monster_id, {})

## 有独立场景的地牢整套覆盖区域默认图，未配置的地牢沿用原区域。
static func room(area_id: String, kind: String, dungeon_id := "") -> Dictionary:
	var art := find("dungeons", dungeon_id)
	if art.is_empty():
		art = find("areas", area_id)
	if art.is_empty():
		return {}
	var scene := art.duplicate()
	scene.merge(art.get(kind, {}), true)
	if kind == "boss" and dungeon_id != "":
		var vista := find("panoramas_" + area_id,dungeon_id)
		if not vista.is_empty():
			scene["wall_art"] = vista
			scene["compact_tag"] = true
	scene["light"] = Color.from_string(_book.get("light", {}).get(kind, "ffffff"), Color.WHITE)
	# 地牢可用独立的墙面、石色和首领镶纹。章节光色只影响环境，敌人不染色。
	var palette := find("chapter_light", dungeon_id)
	if not palette.is_empty():
		scene["light"] *= Color.from_string(palette.get(kind, palette.get("base", "ffffff")), Color.WHITE)
		if kind == "boss":
			scene["compact_tag"] = true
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

## 同一摆设可在静态美术层换皮，复用原来的锚点和所有碰撞参数。区域、骨架与自定义画面不覆盖。
static func furnish(spec: Dictionary) -> Dictionary:
	var path := str(spec.get("path", ""))
	if spec.get("kind") != "image" or spec.has("region") or path.get_base_dir() != "res://assets/props/town":
		return spec
	var style := find("furnishings", path.get_file())
	if style.is_empty() or float(style.get("scale", 0)) <= 0:
		return spec
	var result := spec.duplicate()
	if style.has("sheet"):
		var tile := crop(style)
		if tile == null:
			return spec
		result.path = tile.atlas.resource_path
		result.region = tile.region
		result["contact"] = true
	result.scale = Vector2.ONE * float(style.scale)
	return result

## 远景只出现一次。横移镜头只看见长卷的一部分，左右各留出一段景深。
## 宽屏、拉远与房间切换时屏幕可以比房间宽，长卷始终止于房间边界。
static func panorama_span(frame: Rect2, screen: Rect2) -> Vector2:
	var visible := minf(frame.size.x, screen.size.x)
	var travel := frame.size.x - visible
	var left := clampf(screen.position.x - frame.position.x, 0.0, travel)
	var bleed := minf(visible * 0.16, travel)
	var scroll := left * bleed / travel if travel > 0 else 0.0
	return Vector2(frame.position.x + left - scroll, visible + bleed)

## 星纹留在地面正中，只延展外圈的素砖。中心图等比绘制，最外侧最多借用 1/4 张图。
static func paving_rect(texture_size: Vector2, ground: Rect2) -> Rect2:
	var ratio := ground.size / texture_size
	var span := texture_size * maxf(1.0, maxf(ratio.x, ratio.y) * 0.7)
	return Rect2(ground.get_center() - span * 0.5, span)

## 内圈左右各借一小段素砖。前后缺口接回廊底图的石阶，避免金叶上下对折。
static func _draw_paving(canvas: CanvasItem, paving: Texture2D, ground: Rect2, tint: Color, plate: Texture2D, stones: Rect2) -> void:
	var center := paving_rect(paving.get_size(), ground)
	var scale := center.size / paving.get_size()
	for i in range(-1, 2):
		var tile := Rect2(center.position + Vector2(i * center.size.x, 0), center.size)
		var shown := ground.intersection(tile)
		if not shown.has_area():
			continue
		var start := shown.position - tile.position
		var pos := shown.position
		if i != 0:
			start.x = tile.end.x - shown.end.x
			pos.x = shown.end.x
		canvas.draw_set_transform(pos, 0.0, Vector2(1 if i == 0 else -1, 1))
		canvas.draw_texture_rect_region(paving, Rect2(Vector2.ZERO, shown.size), Rect2(start / scale, shown.size / scale), tint)
	canvas.draw_set_transform(Vector2.ZERO)
	var border := center.position.y - ground.position.y
	if border <= 0:
		return
	var columns := maxi(1, roundi(ground.size.x / 1280.0))
	var w := ground.size.x / columns
	var sample_h := minf(stones.size.y, border * stones.size.x / w)
	for i in columns:
		var x := ground.position.x + w * i
		var sample_size := Vector2(stones.size.x, sample_h)
		canvas.draw_texture_rect_region(plate, Rect2(x, ground.position.y, w, border), Rect2(stones.position, sample_size), tint)
		canvas.draw_texture_rect_region(plate, Rect2(x, center.end.y, w, border), Rect2(stones.end - sample_size, sample_size), tint)
	# 压缝的铜条分出中庭和沿墙的两排石阶
	for y in [center.position.y, center.end.y]:
		var line := Rect2(ground.position.x, y - 1.5, ground.size.x, 3.0)
		canvas.draw_rect(line, Color("57483f", 0.60))
		canvas.draw_rect(Rect2(line.position, Vector2(line.size.x, 1)), Color("fbe5b0", 0.90))

## 人物、摆设与残墙的接地阴影。外缘较亮，贴着脚的部分收窄。
static func draw_contact(canvas: CanvasItem, at: Vector2, width: float, alpha: float) -> void:
	for i in 5:
		var r := float(i) / 4.0
		var center := at + Vector2(width * 0.075 * (1 - r), 0.0)
		var half := Vector2(width * lerpf(0.65, 0.38, r), minf(width * 0.102, 17.0) * lerpf(1.0, 0.42, r))
		var pts := PackedVector2Array()
		for j in 32:
			pts.append(center + Vector2.from_angle(TAU * j / 32.0) * half)
		canvas.draw_colored_polygon(pts, Color("211b32", alpha * lerpf(0.13, 0.55, r)))

## 跳跃抬镜时沿墙顶镜像延续树冠和拱顶，向高处压暗。固定取样比例，镜头升降只改变可见范围。
static func overhead_source(wall: Rect2, lift: float) -> Rect2:
	var ratio := clampf(lift / CameraRig.TOP_BLEED, 0.0, 1.0)
	return Rect2(wall.position, Vector2(wall.size.x, wall.size.y * 0.42 * ratio))

static func _draw_overhead(canvas: CanvasItem, atlas: Texture2D, wall: Rect2, dest: Rect2, tint: Color) -> void:
	var src := overhead_source(wall, dest.size.y)
	if not src.has_area():
		return
	canvas.draw_texture_rect_region(atlas, Rect2(dest.position, Vector2(dest.size.x, -dest.size.y)), src, tint)
	var shade := Color("172239", minf(0.88, dest.size.y / CameraRig.TOP_BLEED * 1.2))
	var edge := Color(shade, 0.0)
	canvas.draw_polygon(PackedVector2Array([dest.position, Vector2(dest.end.x, dest.position.y), dest.end, Vector2(dest.position.x, dest.end.y)]),
		PackedColorArray([shade, shade, edge, edge]))

## y = 0 是可走区的后沿。没有独立 StageScroll 时沿用旧画法；tiled 表示已独立铺砖。
## 镜头上抬时仅延展画面顶端，不移动脚下的地砖。
static func draw_stage(canvas: CanvasItem, entry: Dictionary, frame: Rect2, view: Rect2, screen := Rect2(), tiled := false) -> bool:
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
	var paving := sheet(entry.get("pavement", ""))
	if entry.get("panorama", false) and paving != null:
		var span := panorama_span(frame, screen if screen.has_area() else frame)
		var top := frame.position.y
		_draw_overhead(canvas, piece.atlas, wall, Rect2(span.x, view.position.y, span.y, top - view.position.y), tint)
		canvas.draw_texture_rect_region(piece.atlas, Rect2(span.x, top, span.y, -top), wall, tint)
		var ground := Rect2(frame.position.x, 0, frame.size.x, frame.end.y)
		if not tiled:
			_draw_paving(canvas, paving, ground, tint, piece.atlas, floor_tile)
		return true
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
		_draw_overhead(canvas, piece.atlas, wall, Rect2(0, -extra, w, extra), tint)
		canvas.draw_texture_rect_region(piece.atlas, Rect2(0, 0, w, -frame.position.y), wall, tint)
		if tiled:
			continue
		for j in rows:
			var back := j % 2 != 0
			canvas.draw_set_transform(Vector2(x, h * (j + int(back))), 0.0, Vector2(sx, -1 if back else 1))
			canvas.draw_texture_rect_region(piece.atlas, Rect2(0, 0, w, h), floor_tile, tint)
	canvas.draw_set_transform(Vector2.ZERO)
	return true
