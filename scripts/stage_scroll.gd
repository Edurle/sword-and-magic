class_name StageScroll
extends RefCounted
## 相机驱动的分景。scroll 的 far / near 是相对地面的卷动速度。整幅主体只出现一次，
## 护栏按地面的一屏宽度镜像延续。两层始终接在固定高度，不跟镜头升降挪动地平线。
## rail 为原图底部栏杆高度，trim 是上方要遮掉的柱头高度；caps 按 [左边, 宽, 高, 可选取样左边] 单列。
## vista 可选。在窗洞的 mask（本图局部坐标）里看 sheet 的 rect，travel 限制左右借景量。

const UNIT := DungeonLayout.UNIT.x
const BLEED := 0.16
const PAD := 64.0

## 与镜头相交的水平范围。相邻街区、超宽屏和切房期间不能画到别的房间。
static func _focus(frame: Rect2, screen: Rect2) -> Rect2:
	if not screen.has_area():
		return frame
	var width := minf(screen.size.x, frame.size.x)
	var left := clampf(screen.position.x, frame.position.x, frame.end.x - width)
	return Rect2(left, frame.position.y, width, frame.size.y)

## 柱廊 / 大钟 / 母树保留原构图。长房只多借一小段画幅，拉近时继续露出细节。
## 在入口到尽头之间分配余量，避免先走到画的边缘、后半段远景停住。
static func layout(wall: Rect2, frame: Rect2, screen: Rect2, spec: Dictionary) -> Dictionary:
	var focus := _focus(frame, screen)
	var travel := maxf(0.0, frame.size.x - focus.size.x)
	var dx := focus.get_center().x - frame.get_center().x
	var near := clampf(float(spec.get("near", 0.65)), 0.0, 1.0)
	var far := clampf(float(spec.get("far", 0.12)), 0.0, near)
	var rail := clampf(float(spec.get("rail", 0)), 0.0, wall.size.y - 1.0)
	var trim := clampf(float(spec.get("trim", 0)), 0.0, wall.size.y - rail - 1.0)
	var depth := near if rail == 0.0 else far
	var base := clampf(UNIT, focus.size.x, frame.size.x)
	var width := base + minf(base * BLEED, (frame.size.x - base) * depth)
	var speed := minf(depth, (width - focus.size.x) / travel) if travel > 0.0 else 0.0
	var mid := frame.get_center().x + dx * (1.0 - speed)
	var foot := frame.position.y * rail / wall.size.y
	var source := Rect2(wall.position, wall.size - Vector2(0, rail + trim))
	var height := (foot - frame.position.y) * width / base
	var body := Rect2(mid - width * 0.5, foot - height, width, height)
	var rail_mid := frame.get_center().x + dx * (1.0 - near)
	var bar := Rect2(rail_mid - UNIT * 0.5, foot, UNIT, -foot)
	# 窗外远景比窗框更慢；长房在窗内可取样的范围用尽时，按整段路程等比分摊。
	var vista: Dictionary = spec.get("vista", {})
	var extra := maxf(0.0, float(vista.get("travel", 0)))
	var drift := minf(speed * 0.66 * source.size.x / width, 2.0 * extra / travel) if travel > 0.0 else 0.0
	# 栏杆的裁边留在镜头外，吸收小数位移、镜头抖动和物理帧间的时间差。
	var cover := focus.grow_individual(PAD, 0.0, PAD, 0.0).intersection(frame)
	return {"body": body, "source": source, "bar": bar, "cover": cover, "vista_dx": -dx * drift}

## 主体等比多画出的上沿只在跳跃时露出。更高的区域沿用原先的拱顶延展。
static func draw_wall(canvas: CanvasItem, piece: AtlasTexture, wall: Rect2, frame: Rect2, view: Rect2, screen: Rect2, tint: Color, spec: Dictionary) -> void:
	var plan := layout(wall, frame, screen, spec)
	var body: Rect2 = plan.body
	var src: Rect2 = plan.source
	var dest := body.intersection(view)
	if not dest.has_area():
		return
	var scale := src.size / body.size
	var cut := Rect2(src.position + (dest.position - body.position) * scale, dest.size * scale)
	if view.position.y < body.position.y:
		RealmArt._draw_overhead(canvas, piece.atlas, cut, Rect2(dest.position.x, view.position.y, dest.size.x, body.position.y - view.position.y), tint)
	canvas.draw_texture_rect_region(piece.atlas, dest, cut, tint)
	if spec.has("vista"):
		_draw_vista(canvas, spec.vista, body, src, plan.vista_dx, dest, tint)
	if plan.bar.has_area():
		_draw_rail(canvas, piece.atlas, wall, plan, spec, tint)

## 窗框、灯和锁链留在主体层。遮罩与主体同一坐标系，窗外风景只改变 UV。
static func _draw_vista(canvas: CanvasItem, vista: Dictionary, body: Rect2, src: Rect2, dx: float, clip: Rect2, tint: Color) -> void:
	var picture := RealmArt.crop(vista)
	var raw: Array = vista.get("mask", [])
	if picture == null or raw.size() < 6 or raw.size() % 2 != 0:
		return
	var points := PackedVector2Array()
	for i in range(0, raw.size(), 2):
		points.append(body.position + Vector2(raw[i], raw[i + 1]) * body.size / src.size)
	var bounds := Rect2(points[0], Vector2.ZERO)
	for p in points:
		bounds = bounds.expand(p)
	if not bounds.has_area():
		return
	var box := picture.region
	box.position.x = clampf(box.position.x + dx, 0.0, picture.atlas.get_width() - box.size.x)
	# 房顶被裁去时，窗口外不能溢出其他街区。
	if not clip.encloses(bounds):
		var border := PackedVector2Array([clip.position, Vector2(clip.end.x, clip.position.y), clip.end, Vector2(clip.position.x, clip.end.y)])
		var parts := Geometry2D.intersect_polygons(points, border)
		if parts.is_empty():
			return
		points = parts[0]
	var uv := PackedVector2Array()
	for p in points:
		uv.append((box.position + (p - bounds.position) * box.size / bounds.size) / picture.atlas.get_size())
	canvas.draw_polygon(points, PackedColorArray([tint]), uv, picture.atlas)

## 按镜头选中间这块及左右延续块。镜像块从右往左取样。
static func _draw_rail(canvas: CanvasItem, atlas: Texture2D, wall: Rect2, plan: Dictionary, spec: Dictionary, tint: Color) -> void:
	var bar: Rect2 = plan.bar
	var focus: Rect2 = plan.cover
	var rail := float(spec.rail)
	var seam := wall.end.y - rail
	var scale := Vector2(UNIT / wall.size.x, bar.size.y / rail)
	var first := floori((focus.position.x - bar.position.x) / UNIT)
	var last := ceili((focus.end.x - bar.position.x) / UNIT)
	for i in range(first, last):
		var flip := i % 2 != 0
		var x := bar.position.x + UNIT * (i + int(flip))
		var left := maxf(0.0, x - focus.end.x if flip else focus.position.x - x) / scale.x
		var right := minf(UNIT, x - focus.position.x if flip else focus.end.x - x) / scale.x
		canvas.draw_set_transform(Vector2(x, bar.position.y), 0, Vector2(-1 if flip else 1, 1))
		var strip := Rect2(wall.position.x + left, seam, right - left, rail)
		canvas.draw_texture_rect_region(atlas, Rect2(left * scale.x, 0, strip.size.x * scale.x, bar.size.y), strip, tint)
		for cap: Array in spec.get("caps", []):
			var a := maxf(left, cap[0])
			var b := minf(right, cap[0] + cap[1])
			if b <= a:
				continue
			# 被藤蔓挡住的柱帽可借同一栏杆上未遮挡的一块石料。
			var sample_x: float = cap[3] + (a - cap[0]) if cap.size() > 3 else a
			var top := Rect2(wall.position.x + sample_x, seam - cap[2], b - a, cap[2])
			var size := top.size * scale
			canvas.draw_texture_rect_region(atlas, Rect2(a * scale.x, -size.y, size.x, size.y), top, tint)
	canvas.draw_set_transform(Vector2.ZERO)
