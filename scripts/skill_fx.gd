class_name SkillFx
extends Node2D
## 女巫师技能的特效(任务 66 搭的架子, 任务 113 换成 V3 画风的着色器特效): assets/fx/sorceress/ 下每个场景的根节点都是它, 一个场景 = 一种样子(look)。
## 根节点只管时间和收尾, 画面是场景里挂着的东西:
##   - MeshInstance2D(一块四边形)+ ShaderMaterial: 着色器在 assets/shaders/fx/ 下, 画面全是从坐标和时间算出来的(不用贴图、不用随机数)——
##     形状是手绘的那种柔和的、有厚度的(成团的火瓣 / 有棱面的冰晶 / 带光晕的闪电), 最亮的地方也留着颜色, 不写纯白(V3 的画风, 防过曝光)
##   - CPUParticles2D: 火星 / 冰屑 / 光点, 小图也画在它的材质里(fx_particle.gdshader), 贴图是一张 2 x 2 的白图(只管让引擎按 UV 画一块四边形);
##     种子写死在场景里
##   - 每份材质每个实例各一份(三根冰柱共用一个场景, 各走各的时间)
##
##   - 时间按物理帧走(_physics_process), 画什么样只看活了几秒: 根节点每个物理帧把自己活了几秒写进每份材质的 t、收尾退到几成写进 k、
##     离上一次宿主叫 beat() 过了几秒写进 since_beat(没有是 -1)。截图脚本是 --fixed-fps 60, 两遍拍出来一样
##   - 挂在判定段放出去的东西上(AttackDef.visual → Hazard.mount_visual): 坐标原点 = 摆放的位置, y 向上为负; 朝向是节点的 scale.x 取负(Art.apply_facing)
##   - 两种: 一次性的(impact / explosion / thunder / shield_ring)播完就藏起来, 不用等宿主; 一直播的(fireball / pillar / rift)宿主在它就在,
##     宿主没了放开它(release): 收一下(RELEASE_TIME 秒)再没——一直喷的粒子先停下, k 从 1 退到 0, 着色器按它收(火球缩没 / 冰柱化掉 / 裂缝合上)
##   - 当一段特效放(ArtFx.spawn, 技能的 fx.cast / fx.hit)的只能是一次性的那种: 没人放开它, ArtFx 给的时限到了跟着没
##   - beat(): 持续区域(Field)每一下打的时候叫一次——画面里跟着节拍闪的东西(空间裂缝每一拍斩一下)看 since_beat

## 宿主放开之后收尾这么久(秒)
const RELEASE_TIME := 0.25
## 几种一直立着的离开宿主之后多留一会儿再没(秒): 冰柱在判定没了之后还立在地上化一阵, 裂缝收得快一点
const RELEASE_TIMES := {"pillar": 0.6, "rift": 0.35}
## 每一种样子自己活几秒(<= 0 = 一直播, 等宿主放开)
const LIFETIMES := {"impact": 0.34, "explosion": 0.5, "thunder": 0.5, "shield_ring": 0.55, "fireball": 0.0, "pillar": 0.0, "rift": 0.0}
## 写进材质的三个参数(着色器里没声明的名字不写): 活了几秒 / 收尾退到几成(1 = 完整)/ 离上一次节拍几秒
const UNIFORM_AGE := "t"
const UNIFORM_SHRINK := "k"
const UNIFORM_BEAT := "since_beat"
const UNIFORMS := [UNIFORM_AGE, UNIFORM_SHRINK, UNIFORM_BEAT]

## 这个场景是哪一种样子(场景文件里设)
@export var look := "impact"

var _t := 0.0                          ## 活了几秒
var _released_at := -1.0               ## 宿主放开它的那一刻(-1 = 还没)
var _beat_at := -1.0                   ## 上一次宿主叫 beat() 的时候活了几秒(-1 = 还没有)
var _mats: Array[ShaderMaterial] = []  ## 挂在下面的材质(每个实例自己的一份)
var _takes: Array = []                 ## 和 _mats 对着: 这一份材质认哪几个参数(名字的数组)
var _looping: Array[CPUParticles2D] = []   ## 一直喷的粒子(放开的时候先停下)
## 粒子那张 2 x 2 的白图(全游戏共用一张)
static var _white: ImageTexture = null

func _ready() -> void:
	_collect(self)

func _physics_process(delta: float) -> void:
	_t += delta
	if _released_at >= 0.0:
		_push()
		if _t - _released_at >= _release_time():
			# 放开之后它挂在一个空了的 ArtNode 下面(见 Hazard.release_visual): 一起放掉
			if get_parent() is ArtNode:
				get_parent().queue_free()
			queue_free()
		return
	var life := float(LIFETIMES.get(look, 0.0))
	if life > 0.0 and _t >= life:
		# 播完了: 藏起来、不走时间, 等宿主没(宿主靠 ArtNode 判断画不画占位, 见 Hazard.shows_visual——它自己没了宿主就回去画占位了)
		visible = false
		set_physics_process(false)
		return
	_push()

## 宿主要没了(Hazard.release_visual): 一直播的收一下再没, 已经播完的到时间跟着没
func release() -> void:
	if _released_at < 0.0:
		_released_at = _t
		visible = true
		set_physics_process(true)
		for p in _looping:
			p.emitting = false

## 宿主打了一下(持续区域的一个节拍): 记下这一刻, 画面里跟着节拍闪的东西从 since_beat 读
func beat() -> void:
	if _released_at < 0.0:
		_beat_at = _t

## 离上一次节拍几秒(没有过是 -1)
func since_beat() -> float:
	return -1.0 if _beat_at < 0.0 else _t - _beat_at

## 这一种离开宿主之后收多久
func _release_time() -> float:
	return float(RELEASE_TIMES.get(look, RELEASE_TIME))

## 一直播的那种收尾时的 shrink: 没放开是 1, 放开之后从 1 退到 0
func _shrink() -> float:
	if _released_at < 0.0:
		return 1.0
	var c := clampf((_t - _released_at) / _release_time(), 0.0, 1.0)
	return 1.0 - c * c

## 把岁数 / 收尾 / 节拍写进每份材质
func _push() -> void:
	var beat := since_beat()
	for i in _mats.size():
		var names: Array = _takes[i]
		for name: String in names:
			match name:
				UNIFORM_AGE:
					_mats[i].set_shader_parameter(name, _t)
				UNIFORM_SHRINK:
					_mats[i].set_shader_parameter(name, _shrink())
				UNIFORM_BEAT:
					_mats[i].set_shader_parameter(name, beat)

## 收集挂在 node 下面的材质和粒子: 材质每个实例复制一份(场景里的材质是共用的, 不复制的话三根冰柱走同一个岁数);
## 没贴图的粒子给那张白图; 一直喷的记下来(放开的时候先停下)
func _collect(node: Node) -> void:
	for child in node.get_children():
		if child is CanvasItem and (child as CanvasItem).material is ShaderMaterial:
			var mat := (child as CanvasItem).material as ShaderMaterial
			var copy := mat.duplicate() as ShaderMaterial
			(child as CanvasItem).material = copy
			_mats.append(copy)
			_takes.append(_taken(mat.shader))
		if child is CPUParticles2D:
			var p := child as CPUParticles2D
			if p.texture == null:
				p.texture = white()
			if not p.one_shot:
				_looping.append(p)
		_collect(child)

## 这份着色器认 UNIFORMS 里的哪几个
static func _taken(shader: Shader) -> Array:
	var out: Array = []
	if shader == null:
		return out
	for u: Dictionary in shader.get_shader_uniform_list():
		if UNIFORMS.has(str(u.get("name", ""))):
			out.append(str(u["name"]))
	return out

## 粒子用的 2 x 2 白图
static func white() -> ImageTexture:
	if _white == null:
		var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(img)
	return _white
