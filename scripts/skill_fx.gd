class_name SkillFx
extends Node2D
## 女巫师技能的特效(任务 66 搭的架子, 任务 113 换成 V3 画风的特效; 第三轮改成"形状是生成的图、动是 Godot 做的"): assets/fx/sorceress/ 下每个场景的根节点都是它,
## 一个场景 = 一种样子(look)。根节点只管时间和收尾, 画面是场景里挂着的东西:
##   - FxLayer(Sprite2D): 画好的形状(assets/fx/sorceress/painted/——任务 113 第三轮起是生成的图: 每个特效的主形状和关键帧序列、法阵、粒子的小图,
##     生成的图和提示词在 Obsidian 附件/任务113-女巫师技能特效的生成图/), 挂着 fx_sprite.gdshader 做沸腾 / 升出来 / 碎掉 / 闪 / 剪影帧;
##     位置 / 缩放 / 颜色 / 换帧(逐帧的节奏)是 FxLayer 自己按岁数动的(根节点每个物理帧叫它一下 tick)——生图只管画出来的形状, 动是这里做
##   - MeshInstance2D(一块四边形)+ ShaderMaterial: 程序画的"线和光"(fx_marks.gdshader: 光斑 / 冲击环 / 转着的弧 / 横闪 / 集中线), 从坐标和时间算出来;
##     热浪(fx_haze.gdshader)也挂在这种四边形上——把屏幕上它底下那一块扭一扭
##   - CPUParticles2D: 火星 / 冰屑 / 光点 / 烟, 贴的是画好的小图(painted/p_*.png): 横着好几格的拼图挂一份 fx_atlas.gdshader、每一粒按自己的随机数取一格,
##     一格的就直接贴(不挂材质)。种子写死在场景里
##   - 每份材质每个实例各一份(三根冰柱共用一个场景, 各走各的时间)
##
##   - 时间按物理帧走(_physics_process), 画什么样只看活了几秒: 根节点每个物理帧把自己活了几秒写进每份材质的 t、收尾退到几成写进 k、
##     离上一次宿主叫 beat() 过了几秒写进 since_beat(没有是 -1), 再叫每个 FxLayer 按同样的三个数动。截图脚本是 --fixed-fps 60, 两遍拍出来一样
##   - 挂在判定段放出去的东西上(AttackDef.visual → Hazard.mount_visual): 坐标原点 = 摆放的位置, y 向上为负; 朝向是节点的 scale.x 取负(Art.apply_facing)
##   - 两种: 一次性的(impact / explosion / thunder / shield_ring)播完就藏起来, 不用等宿主; 一直播的(fireball / pillar / rift)宿主在它就在,
##     宿主没了放开它(release): 收一下(RELEASE_TIME 秒)再没——一直喷的粒子先停下, k 从 1 退到 0, 画面按它收(火球缩没 / 冰柱换成碎掉的那一段 / 裂缝横着合上)
##   - 当一段特效放(ArtFx.spawn, 技能的 fx.cast / fx.hit)的只能是一次性的那种: 没人放开它, ArtFx 给的时限到了跟着没
##   - beat(): 持续区域(Field)每一下打的时候叫一次——画面里跟着节拍闪的东西(空间裂缝每一拍亮一下)看 since_beat

## 宿主放开之后收尾这么久(秒)
const RELEASE_TIME := 0.25
## 几种一直立着的离开宿主之后多留一会儿再没(秒): 冰柱在判定没了之后还立在地上化一阵, 裂缝收得快一点
const RELEASE_TIMES := {"pillar": 0.6, "rift": 0.35}
## 一次性的播完之后粒子还能飞多久(ArtFx 到 total_time() 放掉它)
const TAIL := 0.45
## 每一种样子自己活几秒(<= 0 = 一直播, 等宿主放开)
const LIFETIMES := {"impact": 0.34, "explosion": 0.5, "thunder": 0.5, "shield_ring": 0.55, "fireball": 0.0, "pillar": 0.0, "rift": 0.0}
## 写进材质的三个参数(着色器里没声明的名字不写): 活了几秒 / 收尾退到几成(1 = 完整)/ 离上一次节拍几秒
const UNIFORM_AGE := "t"
const UNIFORM_SHRINK := "k"
const UNIFORM_BEAT := "since_beat"
const UNIFORMS := [UNIFORM_AGE, UNIFORM_SHRINK, UNIFORM_BEAT]

## 这个场景是哪一种样子(场景文件里设)
@export var look := "impact"
## 一次性的播完之后还留多久(秒): 留在地上的痕迹(FxLayer 的 linger)在这段时间里淡掉; 0 = 播完就藏
@export var linger := 0.0

var _t := 0.0                          ## 活了几秒
var _released_at := -1.0               ## 宿主放开它的那一刻(-1 = 还没)
var _beat_at := -1.0                   ## 上一次宿主叫 beat() 的时候活了几秒(-1 = 还没有)
var _mats: Array[ShaderMaterial] = []  ## 挂在下面的材质(每个实例自己的一份)
var _takes: Array = []                 ## 和 _mats 对着: 这一份材质认哪几个参数(名字的数组)
var _looping: Array[CPUParticles2D] = []   ## 一直喷的粒子(放开的时候先停下)
var _layers: Array[FxLayer] = []          ## 画好的那几层(每个物理帧按岁数动一下)

func _ready() -> void:
	_collect(self)
	_tick_layers()

func _physics_process(delta: float) -> void:
	_t += delta
	if _released_at >= 0.0:
		_push()
		_tick_layers()
		if _t - _released_at >= _release_time():
			# 放开之后它挂在一个空了的 ArtNode 下面(见 Hazard.release_visual): 一起放掉
			if get_parent() is ArtNode:
				get_parent().queue_free()
			queue_free()
		return
	if life() > 0.0 and _t >= life() + linger:
		# 播完了(留下来的痕迹也淡完了): 叫各层最后动一下(不留的都藏起来), 自己藏起来、不走时间, 等宿主没(宿主靠 ArtNode 判断画不画占位,
		# 见 Hazard.shows_visual——它自己没了宿主就回去画占位了)
		_tick_layers()
		visible = false
		set_physics_process(false)
		return
	_push()
	_tick_layers()

## 这一种样子活几秒(<= 0 = 一直播, 等宿主放开)
func life() -> float:
	return float(LIFETIMES.get(look, 0.0))

## 一次性的从头到尾多久: 播完 + 留着的 + 粒子散完的尾巴(ArtFx 到这个时刻放掉它); 一直播的是 0
func total_time() -> float:
	return 0.0 if life() <= 0.0 else life() + linger + TAIL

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

## 叫每个画好的层按岁数动一下(收尾退到几成一起给它)
func _tick_layers() -> void:
	var k := _shrink()
	var over := life() > 0.0 and _t >= life()
	for layer in _layers:
		layer.tick(_t, k, since_beat(), over)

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

## 收集挂在 node 下面的画好的层 / 材质 / 粒子(连着挂在空节点下的也收——法阵压扁用的那个空节点下面): 材质每个实例复制一份
## (场景里的材质是共用的, 不复制的话三根冰柱走同一个岁数); 一直喷的粒子记下来(放开的时候先停下)
func _collect(node: Node) -> void:
	for child in node.get_children():
		if child is FxLayer:
			_layers.append(child as FxLayer)
		if child is CanvasItem and (child as CanvasItem).material is ShaderMaterial:
			var mat := (child as CanvasItem).material as ShaderMaterial
			var copy := mat.duplicate() as ShaderMaterial
			(child as CanvasItem).material = copy
			_mats.append(copy)
			_takes.append(_taken(mat.shader))
		if child is CPUParticles2D and not (child as CPUParticles2D).one_shot:
			_looping.append(child as CPUParticles2D)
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
