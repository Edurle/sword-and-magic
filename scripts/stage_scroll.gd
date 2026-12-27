class_name StageScroll
extends Node2D
## 一间房一个连续的墙面。拱廊、栏杆和藤蔓用同一套坐标；只给窗内的远山留少量独立位移。
## scroll.speed 是墙面相对地面的速度，wings 是左右可延续的范围（两对原画像素坐标，选在柱心等自然折返点），vista 是窗内的椭圆（中心、半径，按墙面比例）。
## arcade 用相邻柱心间的拱窗同向延续，其他墙面在两侧选取自然折返点。
## 长房间可用 annex 配两端的侧景，pier 配遮住画幅交接的独立立柱。两者与主景共用同一偏移。haze 降低远墙在角色身后的对比。
## 墙面从房间左端一直画到右端，横移只更新采样中心。关掉视差时所有层固定在世界坐标上。

const WALL := preload("res://assets/shaders/stage_scroll.gdshader")
const PANORAMA := preload("res://assets/shaders/stage_panorama.gdshader")
const UNIT := DungeonLayout.UNIT.x
const APRON := 14.0
const MAX_DRIFT := 0.18
var _frame: Rect2
var _texture: Texture2D
var _spec: Dictionary
var _shader: ShaderMaterial
var _panel: Rect2
var _tint: Color

## 取景只决定横向偏移。推拉不再二次缩放背景，也不按上下走位改变墙脚。
static func layout(frame: Rect2, screen: Rect2, spec: Dictionary, enabled: bool) -> Vector2:
	if not enabled or not screen.has_area():
		return Vector2.ZERO
	var travel := maxf(0.0, (frame.size.x - screen.size.x) * 0.5)
	var dx := clampf(screen.get_center().x - frame.get_center().x, -travel, travel)
	var drift := clampf(1.0 - float(spec.get("speed", 1.0)), 0.0, MAX_DRIFT)
	# 第二个分量只用于窗内，原画四周不动，防止窗框和悬链随远山游移。
	var vista := clampf(dx * 0.045, -12.0, 12.0) if spec.has("vista") else 0.0
	return Vector2(dx * drift, vista)

func build(entry: Dictionary, frame: Rect2) -> bool:
	# 独立远景只接管墙面采样。地砖、前沿和走位仍由原房间定义。
	var image: Dictionary = entry.get("wall_art",entry)
	var piece := RealmArt.crop(image)
	var cut := float(image.get("wall", 0))
	_spec = image.get("scroll", {})
	if piece == null or cut <= 0 or cut >= piece.region.size.y or _spec.is_empty():
		return false
	var wings: Array = _spec.get("wings", [])
	var window: Array = _spec.get("vista", [0, 0, 0, 0])
	if (not wings.is_empty() and wings.size() != 4) or window.size() != 4:
		return false
	if not wings.is_empty():
		var width := piece.region.size.x
		# 两侧折返区留出柱心的羽化余量；零宽度会导致着色器取模失败。
		if wings[0] < width * 0.012 or wings[1] - wings[0] < width * 0.04 or wings[1] >= width * 0.5 \
				or wings[2] <= width * 0.5 or wings[3] - wings[2] < width * 0.04 or wings[3] > width * 0.988:
			return false
	name = "Architecture"
	show_behind_parent = true
	_frame = frame
	_texture = piece.atlas
	_tint = entry.get("light", Color.WHITE)
	_shader = ShaderMaterial.new()
	var panorama := _spec.has("annex") or _spec.has("haze")
	_shader.shader = PANORAMA if panorama else WALL
	var area := piece.region
	_shader.set_shader_parameter("wall", Vector4(area.position.x, area.position.y, area.size.x, cut))
	_shader.set_shader_parameter("apron", Vector2(APRON, area.size.y - cut))
	_shader.set_shader_parameter("span", Vector2(minf(UNIT * 1.12, frame.size.x), -frame.position.y))
	_shader.set_shader_parameter("center", frame.get_center().x)
	if frame.size.x > UNIT and wings.size() == 4:
		_shader.set_shader_parameter("wings", Vector4(wings[0], wings[1], wings[2], wings[3]) / area.size.x)
		_shader.set_shader_parameter("arcade", bool(_spec.get("arcade", false)))
	else:
		_shader.set_shader_parameter("wings", Vector4(0, 0.4, 0.6, 1))
	if panorama:
		# 兼容渲染器要在绘制节点上启用多级过滤，才能在抬镜时逐渐虚化原画上沿。
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_shader.set_shader_parameter("haze", clampf(float(_spec.get("haze", 0.0)), 0.0, 0.4))
	# 单屏只用主景，不加载两端素材。侧景和立柱必须成对到齐，否则仍按 wings 延展。
	if frame.size.x > UNIT and _spec.has("annex"):
		var side := RealmArt.crop(_spec.annex)
		var pier := RealmArt.crop(_spec.get("pier", {}))
		if side != null and pier != null:
			_set_panel("annex", side)
			_set_panel("pier", pier)
	_shader.set_shader_parameter("vista", Vector4(window[0], window[1], window[2], window[3]))
	material = _shader
	return true

func _set_panel(key: String, piece: AtlasTexture) -> void:
	var r := piece.region
	_shader.set_shader_parameter(key, piece.atlas)
	_shader.set_shader_parameter(key + "_rect", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))

func follow(screen: Rect2, view: Rect2, enabled: bool) -> void:
	var panel := Rect2(view.position, Vector2(view.size.x, APRON - view.position.y))
	if panel != _panel:
		_panel = panel
		queue_redraw()
	_shader.set_shader_parameter("shift", layout(_frame, screen, _spec, enabled))

func _draw() -> void:
	if _panel.has_area():
		draw_texture_rect(_texture, _panel, false, _tint)
