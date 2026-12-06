class_name Art
extends RefCounted
## 画面资源的接入(任务 44): 配置里写的一段 visual —— 一张图 / 序列帧 / Spine 骨骼动画 / 一个场景 —— 在这里校验(parse)、
## 生成节点(build)、画进 _draw(draw)。摆设 / 障碍 / 可破坏物 / 陷阱 / 特效 / 地上的东西 / 背景都是这一套, 各自的表里写 visual 字段
## (写法见各个 DB 的文件头)。只放数据和造节点的函数, 不依赖某个场景; 读进来的图和序列帧按路径缓存。
##
## 配置里的写法(一个字符串 / 一个对象):
##   "res://assets/x.png"                                         一张图
##   {"image": "res://assets/x.png", "region": [x, y, 宽, 高]}    一张图里的一块
##   {"sheet": "res://assets/x.png", "frame": [宽, 高], "fps": 8, "loop": true}
##                                                                 序列帧: 图按 宽 x 高 一格切开(一行放不下换行), 每秒播 fps 格; fps 不写 8, loop 不写 true
##   {"spine": "res://assets/spine/x/x-data.tres", "anim": "idle", "loop": true}
##                                                                 Spine: 数据资源(SpineSkeletonDataResource)里叫 anim 的动画; loop 不写 true
##   {"scene": "res://assets/fx/sparks.tscn"}                     一个场景, 生成时实例化它(粒子效果 = 根节点是 CPUParticles2D / GPUParticles2D 的场景)
## 都能再写: offset [x, y](画面相对锚点挪多少像素)/ scale(一个数或 [x, y], > 0)/ flip(左右翻)/ tint(#rrggbb)/ alpha(0 ~ 1)/
##            z(画在宿主的第几层, 整数)/ anchor("bottom" 画面的底边中点对在宿主的原点上——立在地上的东西, 默认; "center" 画面的正中对在原点上——特效那种)
## 宿主的原点 = 落脚点(摆设 / 可破坏物 / 陷阱这一类)或者特效爆开的那一点。场景(scene)的锚点由场景自己定(它的原点就是锚点)。
##
## 校验出错(文件不存在 / 键写错 / 序列帧的格子和图的大小对不上 / 没装 Spine 的运行库却写了 Spine)由调用的一方报进它自己的 errors,
## 这一个 visual 当没写(游戏照跑, 退回程序画的占位)。
## Spine: 项目里没装 Spine 的运行库(spine-godot 的 GDExtension)时这里照样解析得过——代码里不出现 SpineSprite 这个类型名
##        (没有运行库时那是解析错误), 用 ClassDB 问有没有、用 instantiate 建、用 set() / call() 调。
##        版本对应 / API / 坑见 Obsidian 的「调研-Spine骨骼动画接入」。
## 画进 _draw 的只有"一张图"那种(draw; 背景 / 界面的底图), 别的用 build 生成节点。

## 四种写法各自的键(决定是哪一种的键 + 只有它能写的键)
const KIND_KEYS := {
	"image": ["image", "region"],
	"sheet": ["sheet", "frame", "fps", "loop"],
	"spine": ["spine", "anim", "loop"],
	"scene": ["scene"],
}
## 哪一种写法的键
const KINDS := ["image", "sheet", "spine", "scene"]
## 都能写的键
const COMMON_KEYS := ["offset", "scale", "flip", "tint", "alpha", "z", "anchor"]
## 特效比 visual 多的键(见 ArtFx): time 活几秒, facing 跟着朝向翻
const FX_KEYS := ["time", "facing"]
## 背景图的铺法(见 draw)
const FITS := ["stretch", "cover", "tile"]
const ANCHORS := ["bottom", "center"]
## 背景图(配置里的 bg)比 visual 多的键: fit 铺法(FITS 里的一个)/ parts 换掉了场地的哪几块(BG_PARTS)/ lanes 地面的隔格加深还画不画
const BG_KEYS := ["fit", "parts", "lanes"]
## 场地的画面由三块组成(见 Arena._draw): sky 后墙(地牢)/ 天空和远山(城镇)、ground 地面砖、front 前立面
const BG_PARTS := ["sky", "ground", "front"]
## 地牢里按房间挑(见 parse_room_choice)时能写的房间的类型
const ROOM_KINDS := ["normal", "start", "elite", "event", "boss"]

## 路径 -> 纹理(读不出来是 null)
static var _textures: Dictionary = {}
## 序列帧的键 -> SpriteFrames
static var _sheets: Dictionary = {}
## 从掉落图上裁出来的图标(键见 icon_key)-> 纹理
static var _icons: Dictionary = {}
static var _spine_checked := false
static var _spine_ok := false

# ---------------------------------------------------------------- 查询
## 这个路径上有没有东西(导入过的资源, 或者 Godot 能直接读的文件)
static func exists(path: String) -> bool:
	return path != "" and (ResourceLoader.exists(path) or FileAccess.file_exists(path))

## 一张图的纹理(按路径缓存); 读不出来是 null(先问存在不存在: 直接 load 一个没有的路径引擎会打一行 ERROR)
static func texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = load(path) as Texture2D if exists(path) else null
	return _textures[path]

## 图标一格的边长(ItemSlot.SIZE): 从掉落图上裁出来的图标最长的一边缩到这么长
const ICON_SIZE := 48

## "从掉落图上裁一块当图标"的键(items.json 的道具没写 icon、写了 drop 时 ItemDB 拼的): 文件的路径 + # + [x, y, 宽, 高];
## crop 没有 size 的只写 # = 整张缩成图标。UiKit.icon 认得这种键(Art.icon)
static func icon_key(path: String, crop := Rect2()) -> String:
	if crop.size.x > 0.0 and crop.size.y > 0.0:
		return "%s#%d,%d,%d,%d" % [path, int(crop.position.x), int(crop.position.y), int(crop.size.x), int(crop.size.y)]
	return path + "#"

## 道具 / 技能图标的纹理(物品栏的格子、地上的物品、技能栏共用): 普通的路径 = 那张图;
## 带 # 的键(icon_key)= 掉落图上裁一块、最长的一边缩到 ICON_SIZE(裁不出来是 null)
static func icon(path: String) -> Texture2D:
	if not path.contains("#"):
		return texture(path)
	if not _icons.has(path):
		_icons[path] = _crop_icon(path)
	return _icons[path]

## 按 icon_key 的写法从图上裁一块、缩成图标的大小
static func _crop_icon(key: String) -> Texture2D:
	var parts := key.split("#")
	var tex := texture(parts[0])
	if tex == null:
		return null
	var img: Image = tex.get_image()
	if img == null:
		return null
	if parts.size() > 1 and parts[1] != "":
		var crop = _rect(Array(parts[1].split_floats(",")))
		if crop == null:
			return null
		var r: Rect2 = (crop as Rect2).intersection(Rect2(Vector2.ZERO, Vector2(img.get_size())))
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			return null
		img = img.get_region(r)
	var k := minf(float(ICON_SIZE) / float(maxi(img.get_width(), 1)), float(ICON_SIZE) / float(maxi(img.get_height(), 1)))
	img.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(img)

## 项目里装没装 Spine 的运行库(没装时配置里写了 Spine 的 visual 报错、当没写)
static func spine_available() -> bool:
	if not _spine_checked:
		_spine_checked = true
		_spine_ok = ClassDB.class_exists("SpineSprite")
	return _spine_ok

# ---------------------------------------------------------------- 校验用的小工具
static func _is_number(v) -> bool:
	return not (v is bool) and (v is int or v is float) and is_finite(float(v))

## [x, y] -> Vector2: 两项都要是数; 不是返回 null(不记错误, 由调用的一方报)
static func vec2_of(v) -> Variant:
	if v is Array and v.size() == 2 and _is_number(v[0]) and _is_number(v[1]):
		return Vector2(float(v[0]), float(v[1]))
	return null

## [x, y, 宽, 高] -> Rect2: 四项都是数; 不是返回 null
static func _rect(v) -> Variant:
	if v is Array and v.size() == 4:
		for i in 4:
			if not _is_number(v[i]):
				return null
		return Rect2(float(v[0]), float(v[1]), float(v[2]), float(v[3]))
	return null

## "#rrggbb" -> Color; 写的不像颜色返回 null
static func color_of(v) -> Variant:
	return Color(v) if v is String and Color.html_is_valid(v) else null

## 字典里有没有不认识的键(和各个 DB 的一样: 拼错字段名时不会被悄悄忽略)
static func _check_keys(raw: Dictionary, allowed: Array, where: String, fail: Callable) -> void:
	for k in raw:
		if not allowed.has(k):
			fail.call("%s 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(allowed)])

# ---------------------------------------------------------------- 解析
## 把配置里的写法整理成统一的字典: {"kind", "path", ...各写法自己的键, "offset", "scale", "flip", "tint", "alpha", "z", "anchor"}。
## 写错了由 fail 报(调用的一方把它记进自己的 errors), 返回 {} = 当没写。raw 是 null 也返回 {}。
## extra = 这一处比通用的 visual 多认的键(ArtFx 用它认 time / facing); anchor = 没写 anchor 时按哪种(立在地上的 "bottom", 特效 "center")
static func parse(raw: Variant, where: String, fail: Callable, extra: Array = [], anchor := "bottom") -> Dictionary:
	if raw == null:
		return {}
	if raw is String:
		if not exists(raw):
			fail.call("%s: 画面的路径不存在: '%s'" % [where, raw])
			return {}
		return _finish({"kind": "image", "path": raw}, {}, where, fail, anchor)
	if not (raw is Dictionary):
		fail.call("%s 要是一段路径, 或者一个对象(image / sheet / spine / scene 里的一个, 见 Art 的文件头): '%s'" % [where, str(raw)])
		return {}
	var d: Dictionary = raw
	var kind := ""
	for k in KINDS:
		if d.has(k):
			if kind != "":
				fail.call("%s: image / sheet / spine / scene 正好写一个(现在既有 %s 又有 %s), 当没写" % [where, kind, k])
				return {}
			kind = k
	if kind == "":
		fail.call("%s: 少了 image / sheet / spine / scene 中的一个(画面是什么), 当没写" % where)
		return {}
	var allowed: Array = []
	allowed.append_array(KIND_KEYS[kind])
	allowed.append_array(COMMON_KEYS)
	allowed.append_array(extra)
	_check_keys(d, allowed, "%s 的 %s" % [where, kind], fail)
	var path = d[kind]
	if not (path is String) or not exists(path):
		fail.call("%s 的 %s 要是一段存在的路径: '%s'" % [where, kind, str(path)])
		return {}
	var spec := {"kind": kind, "path": path}
	var tex: Texture2D = null
	if kind == "image" or kind == "sheet":
		tex = texture(path)
		if tex == null:
			fail.call("%s 的 %s 读不出图: '%s'" % [where, kind, path])
			return {}
	match kind:
		"image":
			if d.has("region"):
				var region = _rect(d["region"])
				if region == null or region.size.x <= 0.0 or region.size.y <= 0.0 or region.end.x > tex.get_width() or region.end.y > tex.get_height():
					fail.call("%s 的 region 要是 [x, y, 宽, 高]: 图(宽 %d x 高 %d)里的一块, 宽高都 > 0: '%s'"
						% [where, tex.get_width(), tex.get_height(), str(d["region"])])
					return {}
				spec["region"] = region
		"sheet":
			var frame = vec2_of(d.get("frame"))
			if frame == null or frame.x <= 0.0 or frame.y <= 0.0 or frame.x != floorf(frame.x) or frame.y != floorf(frame.y) \
					or int(tex.get_width()) % int(frame.x) != 0 or int(tex.get_height()) % int(frame.y) != 0:
				fail.call("%s 的 frame 要是 [宽, 高] 两个整数像素(序列帧一格多大): 图(宽 %d x 高 %d)要正好切成整数格: '%s'"
					% [where, tex.get_width(), tex.get_height(), str(d.get("frame"))])
				return {}
			var cols := int(tex.get_width() / frame.x)
			spec["frame"] = frame
			spec["frames"] = cols * int(tex.get_height() / frame.y)
			var fps = d.get("fps", 8.0)
			if _is_number(fps) and float(fps) > 0.0:
				spec["fps"] = float(fps)
			else:
				fail.call("%s 的 fps 要是大于 0 的数(每秒播几格): '%s', 先按 8 算" % [where, str(fps)])
				spec["fps"] = 8.0
		"spine":
			if not spine_available():
				fail.call("%s: 写了 Spine, 但项目里没装 Spine 的运行库(spine-godot 的 GDExtension, 见 调研-Spine骨骼动画接入), 当没写" % where)
				return {}
			var anim = d.get("anim")
			if not (anim is String) or anim == "":
				fail.call("%s 的 anim 要是 Spine 数据资源里一个动画的名字(不能为空)" % where)
				return {}
			# 装了运行库的时候数据资源读得出来: 读配置时就查它是不是 Spine 的数据资源、里面有没有这个动画
			# (名字写错了在这里报, 不用等到放的时候运行库才报)。没装运行库的上面已经当没写了, 走不到这里
			var data = load(path)
			if data == null or not data.has_method("find_animation"):
				fail.call("%s 的 spine 要是一个 Spine 的数据资源(SpineSkeletonDataResource, 编辑里存出来的 .tres): '%s'" % [where, path])
				return {}
			if data.call("find_animation", anim) == null:
				fail.call("%s 的 anim '%s' 不是这个 Spine 数据资源里的动画" % [where, anim])
				return {}
			spec["anim"] = anim
	if kind == "sheet" or kind == "spine":
		var loop = d.get("loop", true)
		if loop is bool:
			spec["loop"] = loop
		else:
			fail.call("%s 的 loop 要是 true(循环)/ false(播一遍): '%s', 先按循环算" % [where, str(loop)])
			spec["loop"] = true
	return _finish(spec, d, where, fail, anchor)

## 共用的键(offset / scale / flip / tint / alpha / z / anchor)从原文 d 里读进 spec: 写错了由 fail 报、这一项当没写(别的键照收)
static func _finish(p_spec: Dictionary, d: Dictionary, where: String, fail: Callable, anchor: String) -> Dictionary:
	var spec := p_spec
	var offset := Vector2.ZERO
	if d.has("offset"):
		var at = vec2_of(d["offset"])
		if at == null:
			fail.call("%s 的 offset 要是 [x, y] 两个数(画面挪多少像素), 当没写" % where)
		else:
			offset = at
	var scale := Vector2.ONE
	if d.has("scale"):
		var s = d["scale"]
		if _is_number(s) and float(s) > 0.0:
			scale = Vector2(float(s), float(s))
		elif vec2_of(s) != null:
			scale = vec2_of(s)
			if scale.x <= 0.0 or scale.y <= 0.0:
				fail.call("%s 的 scale 要是大于 0 的数, 或者 [x, y] 两个都大于 0: '%s', 当没写" % [where, str(s)])
				scale = Vector2.ONE
		else:
			fail.call("%s 的 scale 要是大于 0 的数, 或者 [x, y] 两个都大于 0: '%s', 当没写" % [where, str(s)])
	var flip := false
	if d.has("flip"):
		if d["flip"] is bool:
			flip = d["flip"]
		else:
			fail.call("%s 的 flip 要是 true(左右翻)/ false: '%s', 当没写" % [where, str(d["flip"])])
	var tint := Color.WHITE
	if d.has("tint"):
		var color = color_of(d["tint"])
		if color == null:
			fail.call("%s 的 tint 要是一个颜色(#rrggbb): '%s', 当没写" % [where, str(d["tint"])])
		else:
			tint = color
	var alpha := 1.0
	if d.has("alpha"):
		if _is_number(d["alpha"]) and float(d["alpha"]) >= 0.0 and float(d["alpha"]) <= 1.0:
			alpha = float(d["alpha"])
		else:
			fail.call("%s 的 alpha 要是 0 ~ 1 的数: '%s', 当没写" % [where, str(d["alpha"])])
	var z := 0
	if d.has("z"):
		var zv = d["z"]
		if _is_number(zv) and float(zv) == floorf(float(zv)):
			z = int(zv)
		else:
			fail.call("%s 的 z 要是一个整数(画在宿主的第几层): '%s', 当没写" % [where, str(zv)])
	var picked := anchor
	if d.has("anchor"):
		if d["anchor"] is String and ANCHORS.has(d["anchor"]):
			picked = d["anchor"]
		else:
			fail.call("%s 的 anchor 只能是 bottom(底边中点对在原点上)/ center(正中对在原点上): '%s', 先按 %s 算" % [where, str(d["anchor"]), anchor])
	spec["offset"] = offset
	spec["scale"] = scale
	spec["flip"] = flip
	spec["tint"] = tint
	spec["alpha"] = alpha
	spec["z"] = z
	spec["anchor"] = picked
	return spec

# ---------------------------------------------------------------- 生成
## 按整理过的 visual 生成一个节点(Sprite2D / AnimatedSprite2D / SpineSprite / 场景的根节点), 原点 = 锚点(见文件头的 anchor)。
## Spine 的运行库没装 / 场景的根节点不是 Node2D 时返回 null。序列帧建好就在播; Spine 的动画等节点进了场景树再设(ArtNode 做)
static func build(p_spec: Dictionary) -> Node2D:
	if p_spec.is_empty():
		return null
	var spec := p_spec
	var kind := str(spec.kind)
	var node: Node2D = null
	match kind:
		"image", "sheet":
			var size := Vector2.ZERO
			if kind == "image":
				var sprite := Sprite2D.new()
				var tex := texture(spec.path)
				if spec.has("region"):
					var atlas := AtlasTexture.new()
					atlas.atlas = tex
					atlas.region = spec.region
					tex = atlas
				sprite.texture = tex
				sprite.centered = false
				size = tex.get_size()
				sprite.offset = Vector2(-size.x * 0.5, -size.y) if spec.anchor == "bottom" else -size * 0.5
				sprite.flip_h = spec.flip
				node = sprite
			else:
				var anim := AnimatedSprite2D.new()
				anim.sprite_frames = _sheet_frames(spec)
				anim.centered = false
				size = spec.frame
				anim.offset = Vector2(-size.x * 0.5, -size.y) if spec.anchor == "bottom" else -size * 0.5
				anim.flip_h = spec.flip
				anim.play(&"default")
				node = anim
		"spine":
			if not spine_available():
				return null
			var data = load(spec.path)
			if data == null:
				return null
			node = ClassDB.instantiate("SpineSprite") as Node2D
			if node == null:
				return null
			node.set("skeleton_data_res", data)
		"scene":
			var packed := load(spec.path) as PackedScene
			if packed == null:
				return null
			var made = packed.instantiate()
			if not (made is Node2D):
				if made is Node:
					(made as Node).free()
				push_warning("Art: 场景 %s 的根节点不是 Node2D, 当不了画面" % spec.path)
				return null
			node = made
			# 场景的锚点由场景自己做(它的原点就是锚点), 这里不挪
	if node == null:
		return null
	node.name = "Art"
	node.position = spec.offset
	node.scale = Vector2(-spec.scale.x if spec.flip else spec.scale.x, spec.scale.y) if kind == "spine" or kind == "scene" else spec.scale
	node.modulate = Color(spec.tint, spec.alpha)
	node.z_index = spec.z
	return node

## 序列帧的 SpriteFrames(只有一个动画 default; 按路径 + 格子 + 帧率 + 循不循环缓存)
static func _sheet_frames(p_spec: Dictionary) -> SpriteFrames:
	var spec := p_spec
	var key := "%s|%s|%s|%s" % [spec.path, spec.frame, spec.fps, spec.loop]
	if not _sheets.has(key):
		var frames := SpriteFrames.new()
		frames.set_animation_speed(&"default", spec.fps)
		frames.set_animation_loop(&"default", spec.loop)
		var tex := texture(spec.path)
		var cols := int(tex.get_width() / spec.frame.x)
		for i in int(spec.frames):
			var atlas := AtlasTexture.new()
			atlas.atlas = tex
			atlas.region = Rect2(float(i % cols) * spec.frame.x, floorf(float(i) / float(cols)) * spec.frame.y, spec.frame.x, spec.frame.y)
			frames.add_frame(&"default", atlas)
		_sheets[key] = frames
	return _sheets[key]

## 这个 visual 是不是"只播一遍就有头"的(序列帧 / Spine 不循环): ArtNode 在它播完的时候发 finished
static func is_one_shot(p_spec: Dictionary) -> bool:
	var spec := p_spec
	return (str(spec.kind) == "sheet" or str(spec.kind) == "spine") and not bool(spec.get("loop", true))

## 只播一遍的话要播多久(秒): 序列帧 = 帧数 / 帧率; 别的不知道, 是 0
static func length(p_spec: Dictionary) -> float:
	var spec := p_spec
	if str(spec.kind) != "sheet":
		return 0.0
	return float(spec.frames) / float(spec.fps)

## 给一个进了场景树的 SpineSprite 从头播 spec 的那个动画(轨迹 0)。交叉淡化之类配在数据资源上
static func spine_play(node: Node, p_spec: Dictionary) -> void:
	var state = node.call("get_animation_state")
	if state == null:
		return
	state.call("set_animation", str(p_spec.anim), bool(p_spec.get("loop", true)), 0)

## 接上 SpineSprite 的"播完了"(animation_completed: spine_sprite, animation_state, track_entry); 循环的每循环完一次也发一次, 听的人自己看 loop
static func spine_on_finished(node: Node, handler: Callable) -> void:
	if node.has_signal("animation_completed"):
		node.connect("animation_completed", handler)

## 朝向套到一个已经生成的节点上(见 ArtNode.set_facing): 图 / 序列帧是左右翻, Spine / 场景是把 x 轴反过来
static func apply_facing(node: Node2D, p_spec: Dictionary, facing: int) -> void:
	var spec := p_spec
	if str(spec.kind) == "spine" or str(spec.kind) == "scene":
		node.scale = Vector2(-spec.scale.x if spec.flip != (facing < 0) else spec.scale.x, spec.scale.y)
	else:
		node.set("flip_h", spec.flip != (facing < 0))

# ---------------------------------------------------------------- 画进 _draw
## 把"一张图"那种 visual 画在 canvas 的 rect 里(背景 / 界面的底图)。fit: stretch 拉伸到整个 rect / cover 填满 rect(多出来的两边裁掉,
## 比例不变)/ tile 按图原来的大小一块一块铺满。不是一张图(画不进 _draw)/ 图读不出来返回 false, 什么都不画
static func draw(canvas: CanvasItem, p_spec: Dictionary, rect: Rect2, fit := "stretch") -> bool:
	var spec := p_spec
	if spec.is_empty() or str(spec.kind) != "image":
		return false
	var tex := texture(spec.path)
	if tex == null:
		return false
	if spec.has("region"):
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = spec.region
		tex = atlas
	draw_texture(canvas, tex, rect, fit, Color(spec.tint, spec.alpha))
	return true

## 把一张图画在 rect 里(铺法见 draw)
static func draw_texture(canvas: CanvasItem, tex: Texture2D, rect: Rect2, fit := "stretch", tint := Color.WHITE) -> void:
	if tex == null or tex.get_width() <= 0 or tex.get_height() <= 0 or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var ts := tex.get_size()
	match fit:
		"cover":
			var k := maxf(rect.size.x / ts.x, rect.size.y / ts.y)
			var shown := rect.size / k
			canvas.draw_texture_rect_region(tex, rect, Rect2((ts - shown) * 0.5, shown), tint)
		"tile":
			var y := rect.position.y
			while y < rect.end.y:
				var h := minf(ts.y, rect.end.y - y)
				var x := rect.position.x
				while x < rect.end.x:
					var w := minf(ts.x, rect.end.x - x)
					canvas.draw_texture_rect_region(tex, Rect2(x, y, w, h), Rect2(0.0, 0.0, w, h), tint)
					x += ts.x
				y += ts.y
		_:
			canvas.draw_texture_rect(tex, rect, false, tint)

# ---------------------------------------------------------------- 背景 / 地牢里按房间挑
## 配置里的 bg(城镇的街区 / 地牢, 见 TownDB / WorldDB): 一张图的 visual, 再加 fit(铺法, 不写 stretch)/ parts(换掉了场地的哪几块,
## BG_PARTS 里的几个; 不写 = sky / ground / front 全换)/ lanes(地面的隔格加深还画不画, 不写 true)。
## 只有"一张图"能当背景(它要画进场地的 _draw 里)。写错了由 fail 报, 返回 {} = 没有背景图
static func parse_backdrop(raw: Variant, where: String, fail: Callable) -> Dictionary:
	var spec := parse(raw, where, fail, BG_KEYS)
	if spec.is_empty():
		return {}
	if str(spec.kind) != "image":
		fail.call("%s: 背景只能是一张图(image), 现在是 %s, 当没写" % [where, spec.kind])
		return {}
	var d: Dictionary = raw if raw is Dictionary else {}
	var fit := "stretch"
	if d.has("fit"):
		if d["fit"] is String and FITS.has(d["fit"]):
			fit = d["fit"]
		else:
			fail.call("%s 的 fit 只能是 stretch(拉伸)/ cover(填满, 多的裁掉)/ tile(按原尺寸铺)里的一个: '%s', 先按 stretch 算" % [where, str(d["fit"])])
	var parts: Array = []
	if d.has("parts"):
		var ok := d["parts"] is Array and not (d["parts"] as Array).is_empty()
		if ok:
			for p in d["parts"]:
				if p is String and BG_PARTS.has(p):
					parts.append(p)
				else:
					ok = false
		if not ok:
			fail.call("%s 的 parts 要是 %s 里的几个(背景图换掉了哪几块, 至少一个): '%s', 先按全换算" % [where, str(BG_PARTS), str(d["parts"])])
			parts.clear()   # 报的是"按全换算": 前面已经收下的那几个也放回去, 不然报的和做的不一样
	if parts.is_empty():
		parts = BG_PARTS.duplicate()
	var lanes := true
	if d.has("lanes"):
		if d["lanes"] is bool:
			lanes = d["lanes"]
		else:
			fail.call("%s 的 lanes 要是 true(地面照旧隔格加深)/ false(背景图自己画了地面, 不再加深): '%s', 先按 true 算" % [where, str(d["lanes"])])
	spec["fit"] = fit
	spec["parts"] = parts
	spec["lanes"] = lanes
	return spec

## 键是不是房间的大小(几个单元: 宽x高, 比如 1x1 / 3x2)
static func _is_room_size(key: String) -> bool:
	var halves := key.split("x")
	if halves.size() != 2 or not halves[0].is_valid_int() or not halves[1].is_valid_int():
		return false
	return int(halves[0]) >= 1 and int(halves[0]) <= 3 and int(halves[1]) >= 1 and int(halves[1]) <= 3

## 地牢里"按房间挑一个"的写法(地牢的 bg / bgm 都是):
##   一个值                                  所有的房间都用它
##   [值, 值, ...]                           几个里随机抽一个(每个房间抽一次, 再进来还是它)
##   {"boss": 值, "1x1": 值, "default": 值}   按房间挑: 键是房间的类型(ROOM_KINDS 里的)或者大小(几个单元, 宽x高), default 是都没写到时用的;
##                                            先看大小、再看类型、最后 default; 每一个值还能再是这三种写法
## parse_one 把"一个值"整理成它自己那种字典(背景用 parse_backdrop, 音乐用 AudioDB.parse_music)。
## 一个对象里每一个键都是房间的类型 / 大小 / default 的才是"按房间挑", 其余的(带着 image / files ... 这些键的)是"一个值"。
## 整理成 {"form": "one" / "pick" / "by", ...}(见 room_pick); 写错了由 fail 报, 返回 {} = 没得挑
static func parse_room_choice(raw: Variant, where: String, fail: Callable, parse_one: Callable) -> Dictionary:
	if raw is Array:
		var list: Array = raw
		if list.is_empty():
			fail.call("%s: 写成数组的话至少写一个" % where)
			return {}
		var items: Array = []
		for i in list.size():
			var item := parse_room_choice(list[i], "%s[%d]" % [where, i], fail, parse_one)
			if not item.is_empty():
				items.append(item)
		return {} if items.is_empty() else {"form": "pick", "items": items}
	if raw is Dictionary:
		var d: Dictionary = raw
		var by_form := not d.is_empty()
		for k in d:
			by_form = by_form and (ROOM_KINDS.has(str(k)) or str(k) == "default" or _is_room_size(str(k)))
		if by_form:
			var by: Dictionary = {}
			for k in d:
				var item := parse_room_choice(d[k], "%s 的 %s" % [where, str(k)], fail, parse_one)
				if not item.is_empty():
					by[str(k)] = item
			return {} if by.is_empty() else {"form": "by", "by": by}
	var one: Dictionary = parse_one.call(raw, where, fail)
	return {} if one.is_empty() else {"form": "one", "spec": one}

## 按房间挑出来的是哪一个(choice 是 parse_room_choice 整理过的; kind = 房间类型的名字, size = 几个单元, rng = 抽签用的)。
## 挑不到(没配 / 这个房间的大小和类型都没写到、也没有 default)返回 {}
static func room_pick(choice: Dictionary, kind: String, size: Vector2i, rng: RandomNumberGenerator) -> Dictionary:
	if choice.is_empty():
		return {}
	match str(choice.form):
		"one":
			return choice.spec
		"pick":
			var items: Array = choice.items
			return room_pick(items[rng.randi_range(0, items.size() - 1)], kind, size, rng)
	var by: Dictionary = choice.by
	for key in ["%dx%d" % [size.x, size.y], kind, "default"]:
		if by.has(key):
			return room_pick(by[key], kind, size, rng)
	return {}
