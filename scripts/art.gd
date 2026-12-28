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
## 特效设置 facing 时左右翻也镜像横向 offset，出手点始终在角色面前。
## 宿主的原点 = 落脚点(摆设 / 可破坏物 / 陷阱这一类)或者特效爆开的那一点。场景(scene)的锚点由场景自己定(它的原点就是锚点)。
##
## 校验出错(文件不存在 / 键写错 / 序列帧的格子和图的大小对不上 / 没装 Spine 的运行库却写了 Spine)由调用的一方报进它自己的 errors,
## 这一个 visual 当没写(游戏照跑, 退回程序画的占位)。
## Spine: 项目里没装 Spine 的运行库(spine-godot 的 GDExtension)时这里照样解析得过——代码里不出现 SpineSprite 这个类型名
##        (没有运行库时那是解析错误), 用 ClassDB 问有没有、用 instantiate 建、用 set() / call() 调。
##        运行库装在 addons/spine_godot/(不入库, python3 tools/install_spine.py 装); 版本对应 / API / 坑见 Obsidian 的「调研-Spine骨骼动画接入」。
##        spine 那一种写法的路径(任务 53 起有两种): 编辑器里建的 SpineSkeletonDataResource(.tres); 或者 Spine 导出的骨架(.skel / .spine-json),
##        这时图集写在 atlas 里(不写 = 同一个文件夹里同名的 .atlas), 数据资源由 spine_data 现建、全游戏共用一份。
##        手写的 .spine-json 交给运行库之前先自己对一遍结构(_spine_json_problem): 写错了运行库不报错、整个进程崩掉。
## 画进 _draw 的只有"一张图"那种(draw; 背景 / 界面的底图), 别的用 build 生成节点。
##
## 整副骨架(人物 / 怪物, 任务 53): monsters.json 的一行 / classes.json 的一档职业里写 spine, 这里只管校验和整理(parse_body),
## 播放 / 朝向 / 换武器在 SpineAnim, 包围盒在 SpineBoundsProvider。写法(只有 file 必写):
##   {"file": "res://assets/spine/hero/hero.spine-json",        骨架(.skel / .spine-json = Spine 导出的, 或者 .tres 数据资源)
##    "atlas": "res://assets/spine/hero/hero.atlas",              图集(骨架是 .skel / .spine-json 时用; 不写 = 同文件夹同名的 .atlas)
##    "anims": {"hurt": "hit"},                                  游戏里的动作名 -> 骨架里的动画名(没写的动作同名: idle / move / jump / fall / attack ... / hurt / down / get_up / dead)
##    "loop": ["idle", "move", "jump", "fall", "dash"],          循环的动作(不写就是这五个); 别的播一遍停在末尾
##    "scale": 0.5  "offset": [0, 0]  "flip": true,               画面放大几倍 / 挪多少像素 / 先左右翻(和 visual 的那三个一个意思)
##    "bounds": [-66, -219, 132, 219]}                           受击框固定成这一块([x, y, 宽, 高], 脚底为原点、朝右时的样子; 不写 = 跟着骨架上挂着的图走)
##   约定: 骨架的原点在脚底、朝右, 骨架里的像素和游戏里的一样大。要有的动作(怪物 idle / move / hurt / dead / down / get_up + 每一招的 anim;
##   人物另有 jump / fall)不在骨架里、文件读不出来、没装运行库: 报一条、这一块当没写(退回占位精灵图)。
##   时间轴上的事件 sfx:<音效名> = 播到那一刻放 audio.json 里叫这个名的一段音效(骨架里声明了、表里却没有的报一条, 播到了不放)

## 四种写法各自的键(决定是哪一种的键 + 只有它能写的键)
const KIND_KEYS := {
	"image": ["image", "region"],
	"sheet": ["sheet", "frame", "fps", "loop"],
	"spine": ["spine", "anim", "loop", "atlas"],
	"scene": ["scene"],
}
## 哪一种写法的键
const KINDS := ["image", "sheet", "spine", "scene"]
## 都能写的键
const COMMON_KEYS := ["offset", "scale", "flip", "tint", "alpha", "z", "anchor"]
## 特效比 visual 多的键(见 ArtFx): time 活几秒, facing 跟着朝向翻
const FX_KEYS := ["time", "facing"]
## 整副骨架(spine 那一块, 见 parse_body)能写的键 / 循环的动作不写时是哪几个
const BODY_KEYS := ["file", "atlas", "anims", "loop", "scale", "offset", "flip", "bounds"]
const LOOP_ACTIONS := ["idle", "move", "jump", "fall", "dash"]
## 骨架文件是 Spine 导出的(不是 .tres)时的扩展名(小写); 事件名 sfx:<音效名> 的前缀
const SKELETON_EXTS := ["skel", "spine-json", "spjson"]
const SFX_PREFIX := "sfx:"
## 背景图的铺法(见 draw)
const FITS := ["stretch", "cover", "tile"]
const ANCHORS := ["bottom", "center"]
## 背景图(配置里的 bg)比 visual 多的键: fit 铺法(FITS 里的一个)/ parts 换掉了场地的哪几块(BG_PARTS)/ lanes 地面的隔格加深还画不画/
## layers 多层视差的几层(任务 120, 每层一个 visual 再加 depth)
const BG_KEYS := ["fit", "parts", "lanes", "layers"]
## 背景的一层(layers 里的每一项)比 visual 多的键: depth 远近(0 ~ 1)
const BG_LAYER_KEYS := ["depth"]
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
## "骨架路径|图集路径" -> 数据资源(SpineSkeletonDataResource); 读不出来的也记着(null), 不每次都重读
static var _spine_data: Dictionary = {}
## 手写的骨架 JSON 自己先看出来的毛病("骨架|图集" -> 一句话), 报配置错误的时候带上(见 spine_problem)
static var _spine_problems: Dictionary = {}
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
## #atlas=x,y,宽,高 直接共用图集纹理。其余带 # 的键(icon_key)= 掉落图上裁一块、最长的一边缩到 ICON_SIZE(裁不出来是 null)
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
	if parts.size() == 2 and parts[1].begins_with("atlas="):
		var coords := parts[1].trim_prefix("atlas=").split(",")
		for value in coords:
			if not value.is_valid_int():
				return null
		var region = _rect(Array(parts[1].trim_prefix("atlas=").split_floats(",")))
		if region == null or not (region as Rect2).has_area() or not Rect2(Vector2.ZERO, tex.get_size()).encloses(region):
			return null
		var piece := AtlasTexture.new()
		piece.atlas = tex
		piece.region = region
		piece.filter_clip = true
		return piece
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

## 一份骨架的数据(SpineSkeletonDataResource), 按 "骨架|图集" 缓存、全游戏共用一份。没装运行库 / 读不出来是 null(调用的一方报)。
## path 是 .tres: 编辑器里建好的数据资源, 直接读。是 .skel / .spine-json(Spine 导出的骨架): 配上图集现建一个——
## atlas 不写 = 同一个文件夹里同名的 .atlas。引擎认得这两种文件(运行库登记了读取器), 不用编辑器导入
static func spine_data(path: String, atlas := "") -> Resource:
	if atlas == "" and SKELETON_EXTS.has(path.get_extension().to_lower()):
		atlas = path.get_basename() + ".atlas"
	var key := "%s|%s" % [path, atlas]
	if _spine_data.has(key):
		return _spine_data[key]
	var data: Resource = null
	if spine_available():
		if SKELETON_EXTS.has(path.get_extension().to_lower()):
			var atlas_res: Resource = load(atlas) if atlas != "" and exists(atlas) else null
			var skeleton_res: Resource = load(path) if exists(path) else null
			if atlas_res != null and atlas_res.has_method("get_textures") and skeleton_res != null:
				# 手写的 JSON 先自己对一遍结构: 写错了交给运行库不是报错, 是整个进程崩掉(见 _spine_json_problem)
				var readable := true
				if path.get_extension().to_lower() != "skel":
					var problem := _spine_json_problem(path, atlas)
					readable = problem == ""
					if not readable:
						_spine_problems[key] = problem
				var made = ClassDB.instantiate("SpineSkeletonDataResource")
				if made != null and readable:
					made.set("atlas_res", atlas_res)
					made.set("skeleton_file_res", skeleton_res)
					if made.call("is_skeleton_data_loaded"):
						data = made
		elif exists(path):
			var loaded := load(path)
			if loaded != null and loaded.has_method("find_animation"):
				data = loaded
	_spine_data[key] = data
	return data

## 这份骨架为什么读不出来(spine_data 返回 null 的时候问): 手写的 JSON 自己看出来的那一句话, 别的原因是空串
static func spine_problem(path: String, atlas := "") -> String:
	if atlas == "" and SKELETON_EXTS.has(path.get_extension().to_lower()):
		atlas = path.get_basename() + ".atlas"
	return str(_spine_problems.get("%s|%s" % [path, atlas], ""))

## 手写的骨架(.spine-json)交给运行库之前自己先对一遍。只看两种写错——运行库遇上它们不报错、直接崩(探针上撞过, 整个进程没了,
## GDScript 这边拦不住): 动画里 bones / slots 底下的时间轴不是"{名字: {时间轴: [帧]}}"的形状; 附件(普通的那一种和网格)的名字 / path 在图集里
## 没有对应的那一块。返回 "" = 没看出问题。.skel(二进制)和 .tres 不查, 交给运行库
static func _spine_json_problem(path: String, atlas_path: String) -> String:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary):
		return "不是 JSON"
	var d: Dictionary = data
	var anims = d.get("animations", {})
	if not (anims is Dictionary):
		return "animations 不是一个对象"
	for name in (anims as Dictionary):
		var a = anims[name]
		if not (a is Dictionary):
			return "动画 '%s' 不是一个对象" % str(name)
		for group in ["bones", "slots"]:
			var g = (a as Dictionary).get(group, {})
			if not (g is Dictionary):
				return "动画 '%s' 的 %s 不是一个对象 {名字: {时间轴: [帧]}}" % [str(name), group]
			for owner in (g as Dictionary):
				var timelines = g[owner]
				if not (timelines is Dictionary):
					return "动画 '%s' 的 %s '%s' 要是 {时间轴: [帧]}(bones 里面是 rotate / translate / scale, slots 里面是 attachment / color)" % [str(name), group, str(owner)]
				for timeline in (timelines as Dictionary):
					if not (timelines[timeline] is Array):
						return "动画 '%s' 的 %s '%s' 的时间轴 '%s' 不是帧的数组" % [str(name), group, str(owner), str(timeline)]
	var regions := _atlas_regions(atlas_path)
	if regions.is_empty():
		return ""   # 图集读不出名字来就不查附件了(读不读得出来交给运行库说)
	var skins = d.get("skins", [])
	if not (skins is Array):
		return ""
	for skin in (skins as Array):
		if not (skin is Dictionary) or not ((skin as Dictionary).get("attachments", {}) is Dictionary):
			continue
		var attachments: Dictionary = skin["attachments"]
		for slot in attachments:
			if not (attachments[slot] is Dictionary):
				continue
			for attachment in (attachments[slot] as Dictionary):
				var one = attachments[slot][attachment]
				if not (one is Dictionary) or (one.has("type") and str(one["type"]) != "mesh"):
					continue   # 链接网格 / 包围盒 / 裁剪这些自己不带图
				var region := str(one["path"]) if one.has("path") else str(attachment)
				if not regions.has(region):
					return "皮肤 '%s' 的附件 '%s'(槽位 '%s')在图集里没有叫 '%s' 的那一块(附件的名字就是图集里那一块的名字, 不一样的话要写 path)" % [str(skin.get("name", "")), str(attachment), str(slot), region]
	return ""

## 图集(.atlas)里每一块图的名字: 不缩进的行里, 页的图片名后面紧跟 size:, 别的不缩进的行就是一块图的名字。读不出来是空的
static func _atlas_regions(path: String) -> PackedStringArray:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return []
	var lines: PackedStringArray = []
	while not f.eof_reached():
		var raw := f.get_line()
		if not raw.begins_with(" ") and not raw.begins_with("\t") and not raw.strip_edges().is_empty():
			lines.append(raw.strip_edges(false))
	var out: PackedStringArray = []
	for i in lines.size():
		var line := lines[i]
		if line.contains(":") or line.begins_with("#"):
			continue
		var next := lines[i + 1].strip_edges() if i + 1 < lines.size() else ""
		if next.begins_with("size:"):
			continue   # 页的图片名
		out.append(line)
	return out

## 整副骨架(人物 / 怪物)的 spine 那一块整理成 {"data", "path", "atlas", "anims", "loop", "sounds", "offset", "scale", "flip"[, "bounds"]}
## (写法见文件头)。raw 是 null 返回 {} = 没写; 写错了由 fail 报(调用的一方记进它的 errors), 返回 {} = 当没写。
## required = 这个骨架要有的动作(游戏里的名字); sound_exists = audio.json 里有没有这个音效(事件 sfx:<音效名> 用)
static func parse_body(raw: Variant, where: String, fail: Callable, required: Array, sound_exists: Callable) -> Dictionary:
	if raw == null:
		return {}
	if not (raw is Dictionary):
		fail.call("%s 要是一个对象(写法见 Art 的文件头): '%s', 当没写" % [where, str(raw)])
		return {}
	var d: Dictionary = raw
	_check_keys(d, BODY_KEYS, where, fail)
	if not spine_available():
		fail.call("%s: 写了 Spine, 但项目里没装 Spine 的运行库(python3 tools/install_spine.py 装), 当没写" % where)
		return {}
	var path = d.get("file")
	if not (path is String) or not exists(path):
		fail.call("%s 的 file 要是一段存在的路径(Spine 导出的骨架 .skel / .spine-json, 或者数据资源的 .tres): '%s', 当没写" % [where, str(path)])
		return {}
	var atlas = d.get("atlas", "")
	if not (atlas is String):
		fail.call("%s 的 atlas 要是一段路径(图集 .atlas; 不写 = 和骨架同一个文件夹里同名的): '%s', 当没写" % [where, str(atlas)])
		atlas = ""
	var atlas_path := str(atlas)
	if atlas_path == "" and SKELETON_EXTS.has(str(path).get_extension().to_lower()):
		atlas_path = str(path).get_basename() + ".atlas"
	var data := spine_data(str(path), atlas_path)
	if data == null:
		var why := spine_problem(str(path), atlas_path)
		fail.call("%s: 骨架读不出来: '%s'(图集 '%s')——%s" % [where, str(path), atlas_path, why if why != "" else "运行库只认 Spine 4.3 导出的数据, 版本要和它一样"])
		return {}
	# 游戏里的动作名 -> 骨架里的动画名(写了的这一条查得到才收)
	var anims: Dictionary = {}
	var raw_anims = d.get("anims", {})
	if not (raw_anims is Dictionary):
		fail.call("%s 的 anims 要是一个对象 {动作名: 骨架里的动画名}: '%s', 当没写" % [where, str(raw_anims)])
	else:
		for k in (raw_anims as Dictionary):
			var target = raw_anims[k]
			if k is String and target is String and data.call("find_animation", target) != null:
				anims[str(k)] = str(target)
			else:
				fail.call("%s 的 anims 里 '%s' 要对到骨架里的一个动画: '%s', 这一条不收" % [where, str(k), str(target)])
	var missing: Array = []
	for action in required:
		if not body_has({"data": data, "anims": anims}, str(action)):
			missing.append("%s%s" % [str(action), "" if not anims.has(str(action)) else "(对过去的 '%s')" % anims[str(action)]])
	if not missing.is_empty():
		fail.call("%s: 骨架里没有这些动画(要有它们): %s" % [where, ", ".join(missing)])
		return {}
	var loop: Array = []
	var raw_loop = d.get("loop", LOOP_ACTIONS)
	if not (raw_loop is Array):
		fail.call("%s 的 loop 要是循环的动作名的数组: '%s', 先按 %s 算" % [where, str(raw_loop), str(LOOP_ACTIONS)])
		raw_loop = LOOP_ACTIONS
	for action in (raw_loop as Array):
		if action is String:
			loop.append(str(action))
		else:
			fail.call("%s 的 loop 里只能是动作名: '%s'" % [where, str(action)])
	# 时间轴上的事件 sfx:<音效名>: 骨架里声明了、audio.json 里却没有的报一条(SpineAnim 播到了不放)
	var sounds: Array = []
	for ev in data.call("get_events"):
		var event_name := str(ev.call("get_event_name"))
		if event_name.begins_with(SFX_PREFIX):
			var id := event_name.substr(SFX_PREFIX.length())
			if id != "" and sound_exists.call(id):
				sounds.append(id)
			else:
				fail.call("%s: 骨架里的事件 '%s' 要放一段音效, 但 audio.json 的 sounds 里没有 '%s'(播到了不放)" % [where, event_name, id])
	var spec := _finish({"kind": "spine_body", "path": str(path), "atlas": atlas_path, "data": data, "anims": anims, "loop": loop, "sounds": sounds}, d, where, fail, "bottom")
	if d.has("bounds"):
		var fixed = _rect(d["bounds"])
		if fixed == null or (fixed as Rect2).size.x <= 0.0 or (fixed as Rect2).size.y <= 0.0:
			fail.call("%s 的 bounds 要是 [x, y, 宽, 高](受击框, 脚底为原点、朝右时的样子, 宽高 > 0): '%s', 当没写(跟着骨架走)" % [where, str(d["bounds"])])
		else:
			spec["bounds"] = fixed
	return spec

## 整副骨架里有没有这个动作(游戏里的名字; parse_body 整理过的 spec, 或者临时拼的 {"data", "anims"})
static func body_has(spec: Dictionary, action: String) -> bool:
	var data: Resource = spec.get("data")
	if data == null:
		return false
	var target: String = (spec.get("anims", {}) as Dictionary).get(action, action)
	return data.call("find_animation", target) != null

## 接上 SpineSprite 的事件(animation_event: spine_sprite, animation_state, track_entry, event): 每到一个事件调 handler(事件名)
static func spine_on_event(node: Node, handler: Callable) -> void:
	if node.has_signal("animation_event"):
		node.connect("animation_event", func(_sprite, _state, _entry, ev): handler.call(str(ev.call("get_data").call("get_event_name"))))

## 接上 SpineSprite 的"姿势套到骨架上之前"(before_world_transforms_change: spine_sprite): 每帧调一次 handler
## (动画里给槽位打了关键帧的, 每帧会改回去; 要钉住一张图就在这里再设一遍, 见 SpineAnim)
static func spine_on_before_world(node: Node, handler: Callable) -> void:
	if node.has_signal("before_world_transforms_change"):
		node.connect("before_world_transforms_change", func(_sprite): handler.call())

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
			var atlas = d.get("atlas", "")
			if not (atlas is String):
				fail.call("%s 的 atlas 要是一段路径(图集 .atlas; 不写 = 和骨架同一个文件夹里同名的): '%s'" % [where, str(atlas)])
				atlas = ""
			var data = spine_data(path, atlas)
			if data == null:
				fail.call("%s 的 spine 读不出骨架: '%s'——要是一个 Spine 的数据资源(SpineSkeletonDataResource, .tres), 或者 Spine 导出的骨架(.skel / .spine-json)+ 图集(atlas): '%s'%s"
					% [where, path, str(atlas), "" if str(path).get_extension().to_lower() == "tres" else ";  " + spine_problem(path, str(atlas))])
				return {}
			spec["atlas"] = atlas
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
			var data = spine_data(spec.path, str(spec.get("atlas", "")))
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
	if spec.get("facing", false):
		node.position.x = -spec.offset.x if facing < 0 else spec.offset.x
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

## 一张图按 fit 铺在 rect 里时实际画在哪儿: cover 要填满 rect, 图比 rect 大一圈(居中, 多的裁掉); 别的铺法就是 rect
static func placed(ts: Vector2, rect: Rect2, fit := "stretch") -> Rect2:
	if fit == "cover" and ts.x > 0.0 and ts.y > 0.0 and rect.size.x > 0.0 and rect.size.y > 0.0:
		var k := maxf(rect.size.x / ts.x, rect.size.y / ts.y)
		return Rect2(rect.get_center() - ts * k * 0.5, ts * k)
	return rect

## 背景的一层(任务 120): 一张图按 fit 铺在 rect 上(一块"一屏"), 横着一块一块地接着铺(每块 rect 那么宽, 从 rect 的左边起), 铺满 cover 的左右;
## 上下盖不住 cover 的地方(镜头往上跟的时候越过场地上沿露出来的那一块 / 层挪开了)把它最上面 / 最下面一行像素拉出去接着画。
## 画哪几块见 layer_tiles。图读不出来什么都不画
static func draw_layer(canvas: CanvasItem, p_spec: Dictionary, rect: Rect2, cover: Rect2, fit := "stretch") -> void:
	var spec := p_spec
	if spec.is_empty() or str(spec.kind) != "image" or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var tex := texture(spec.path)
	if tex == null:
		return
	var region := Rect2(Vector2.ZERO, tex.get_size())
	if spec.has("region"):
		region = spec.region
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = region
		tex = atlas
	var tint := Color(spec.tint, spec.alpha)
	for tile: Dictionary in layer_tiles(tex.get_size(), region, rect, cover, fit):
		var r: Rect2 = tile.rect
		draw_texture(canvas, tex, r, fit, tint)
		if tile.above > 0.5:
			canvas.draw_texture_rect_region(tex, Rect2(r.position.x, r.position.y - tile.above, r.size.x, tile.above), Rect2(region.position.x, tile.row_top, region.size.x, 1.0), tint)
		if tile.below > 0.5:
			canvas.draw_texture_rect_region(tex, Rect2(r.position.x, r.end.y, r.size.x, tile.below), Rect2(region.position.x, tile.row_bottom, region.size.x, 1.0), tint)

## 背景的一层要画成哪几块(每块一个字典: rect 这一块铺在哪儿、above 它上面拉出去多高、below 它下面拉出去多高——不到半个像素的算 0——
## row_top / row_bottom 拉出去的那两条取图里的哪一行: 纹理里的像素, 已经算上 cover 的裁切和 region)。ts 是纹理的大小、region 是用它的哪一块。
## 不挪不放大的时候(cover 就是 rect)只有一块、上下都不拉
static func layer_tiles(ts: Vector2, region: Rect2, rect: Rect2, cover: Rect2, fit := "stretch") -> Array:
	var tiles: Array = []
	if ts.x <= 0.0 or ts.y <= 0.0 or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return tiles
	# cover 的时候图比 rect 大一圈: rect 里露出来的只是中间那一条, 最上 / 最下面一行取露出来的那一段的头尾
	var scale := ts.y / maxf(placed(ts, rect, fit).size.y, 0.001)
	var row_top := region.position.y + (rect.position.y - placed(ts, rect, fit).position.y) * scale
	var row_bottom := region.end.y - (placed(ts, rect, fit).end.y - rect.end.y) * scale - 1.0
	var w := rect.size.x
	var first := floorf((cover.position.x - rect.position.x) / w)
	var last := ceili((cover.end.x - rect.position.x) / w - 0.0001) - 1   # 右沿正好接上一块的边时那一块不算(差一点点也算上, 宁多勿缺)
	for i in range(int(first), int(last) + 1):
		tiles.append({
			"rect": Rect2(Vector2(rect.position.x + w * float(i), rect.position.y), rect.size),
			"above": clampf(rect.position.y - cover.position.y, 0.0, cover.size.y),
			"below": clampf(cover.end.y - rect.end.y, 0.0, cover.size.y),
			"row_top": row_top, "row_bottom": row_bottom,
		})
	return tiles

# ---------------------------------------------------------------- 背景 / 地牢里按房间挑
## 配置里的 bg(城镇的街区 / 地牢, 见 TownDB / WorldDB): 一张图的 visual, 再加 fit(铺法, 不写 stretch)/ parts(换掉了场地的哪几块,
## BG_PARTS 里的几个; 不写 = sky / ground / front 全换)/ lanes(地面的隔格加深还画不画, 不写 true)。
## 只有"一张图"能当背景(它要画进场地的 _draw 里)。写错了由 fail 报, 返回 {} = 没有背景图
## 多层视差(任务 120): 不写 image, 写 layers —— 一个数组, 每一项是一层(一个 visual: 一张图, 写法同上)再加 depth(远近, 0 ~ 1):
## 0 = 钉在屏幕上(天空那种), 1 = 钉在世界里(和地面一起走的), 中间的按比例: 镜头挪开 / 推近的时候各层挪得 / 放大得不一样(见 CameraRig)。
##   "layers": [{"image": "res://.../sky.png", "depth": 0.1}, {"image": "res://.../far.png", "depth": 0.4}, {"image": "res://.../wall.png", "depth": 1}]
## 每一层都按"一屏"画(和单张的背景图一样对在场地上), 从后面的画到前面的; fit / parts / lanes 是整叠共用的。镜头挪出这一屏的部分
## 由每一层自己接着画(Arena._draw_layer: 横着一块一块地重复, 竖着把最上 / 最下面一行拉出去)。image 和 layers 只能写一个
## layered = false 的地方(大陆地图的底图 / 地牢的图片, 画在界面里)不认 layers: 写了报一条、当没写
static func parse_backdrop(raw: Variant, where: String, fail: Callable, layered := true) -> Dictionary:
	var d: Dictionary = raw if raw is Dictionary else {}
	if layered and d.has("layers"):
		var stack := _parse_layers(d, where, fail)
		if stack.is_empty():
			return {}
		# 最前面的那一层当"这张图"(path / 图那些): 只认单张的地方照着画它
		var layered_spec: Dictionary = stack.back().duplicate()
		_parse_bg_options(d, where, fail, layered_spec)
		layered_spec["layers"] = stack
		return layered_spec
	var spec := parse(raw, where, fail, BG_KEYS)
	if spec.is_empty():
		return {}
	if str(spec.kind) != "image":
		fail.call("%s: 背景只能是一张图(image), 现在是 %s, 当没写" % [where, spec.kind])
		return {}
	if d.has("depth"):
		fail.call("%s: depth 只有 layers 里的每一层能写, 单张的背景图就是钉在世界里的那一层, 当没写" % where)
	_parse_bg_options(d, where, fail, spec)
	# 这一张自己就是一层(depth 1, 钉在世界里)。抄一份放进去, 不让它指着自己(比两个 bg 的时候会一圈套一圈地比)
	var single: Dictionary = spec.duplicate()
	single["depth"] = 1.0
	spec["layers"] = [single]
	return spec

## 背景的 fit / parts / lanes(见 parse_backdrop), 记进 spec
static func _parse_bg_options(d: Dictionary, where: String, fail: Callable, spec: Dictionary) -> void:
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

## 背景写成了 layers 的时候的几层(见 parse_backdrop; 单张的不走这里): 每一项是一个 visual + depth(不写 1; 不是 0 ~ 1 的数报一条、按 1 算),
## 同时又写了图(image / sheet / ... 这些键)报一条。一层都剩不下返回空的(当没写背景)
static func _parse_layers(d: Dictionary, where: String, fail: Callable) -> Array:
	if KINDS.any(func(k: String) -> bool: return d.has(k)):
		fail.call("%s: 背景写了一张图(image ...)就不能再写 layers(多层视差), 只用 layers" % where)
	var raw = d["layers"]
	if not (raw is Array) or (raw as Array).is_empty():
		fail.call("%s 的 layers 要是一个数组(多层视差的几层, 至少一层): '%s', 当没写背景" % [where, str(raw)])
		return []
	var layers: Array = []
	var items: Array = raw
	for i in items.size():
		var item = items[i]
		var lw := "%s 的 layers[%d]" % [where, i]
		var layer := parse(item, lw, fail, BG_LAYER_KEYS)
		if layer.is_empty():
			continue
		var depth := 1.0
		if item is Dictionary and item.has("depth"):
			var v = item["depth"]
			if v is bool or not (v is int or v is float) or not is_finite(float(v)) or float(v) < 0.0 or float(v) > 1.0:
				fail.call("%s 的 depth 要是 0 ~ 1 的数(0 = 钉在屏幕上, 1 = 钉在世界里): '%s', 按 1 算" % [lw, str(v)])
			else:
				depth = float(v)
		layer["depth"] = depth
		layers.append(layer)
	return layers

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
