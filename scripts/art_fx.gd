class_name ArtFx
extends ArtNode
## 放一次就没了的特效(挥砍 / 打中 / 可破坏物碎了 / 升级 ...): 一个 visual, 还能写 time / facing(写法见 FxDB 的文件头)。
## 挂在 FX 层(main.tscn), 原点 = 特效爆开的那一点(visual 的锚点默认是 center)。
##   - 序列帧 / Spine 不循环的: 播完自己没
##   - 图 / 循环的序列帧: 活 time 秒(不写 0.4), 最后一段淡出
##   - 场景(粒子效果那种): time 写了就活那么久(0 = 不自己没, 场景里自己放掉自己); 不写 = 根节点是一次性的粒子就等它喷完, 不然 1 秒
## 生成走 spawn, 不要直接实例化

## 图 / 循环的序列帧不写 time 时活几秒
const DEFAULT_TIME := 0.4
## 场景的根节点不是一次性的粒子、又没写 time 时活几秒
const SCENE_TIME := 1.0
## 只播一遍的(序列帧 / Spine)最多等这么久: Spine 的动画多长这里不知道, 防止它永远不放掉
const MAX_TIME := 10.0

## 最多活多久(<= 0 = 不按时间没, 等场景自己没); 到时间前 FADE 秒开始淡出(只有图)
var _limit := 0.0
var _fade := 0.0
var _t := 0.0

## 只有本段的近战刀光随挥击一同停。火花、投射物、法阵和其它人的特效独立走时。
var _source: Entity
var _move: AttackDef
var _blade: AnimatedSprite2D

func follow_strike(entity: Entity, move: AttackDef) -> void:
	if move.kind != AttackDef.Kind.MELEE or move.impact.is_empty() or not Art.is_one_shot(move.fx):
		return
	_blade = _nodes.get("") as AnimatedSprite2D
	if _blade != null:
		_source = entity
		_move = move

func _hold_strike() -> bool:
	if _blade == null:
		return false
	if is_instance_valid(_source) and _source.attack_def == _move and _source.hitstop > 0.0:
		# 贴身判定在出手的同一帧就会命中。先亮出刃面，再把这一帧留住。
		if _blade.frame < 2:
			_blade.frame = mini(2, _blade.sprite_frames.get_frame_count(_blade.animation) - 1)
		_blade.speed_scale = 0.0
		return true
	_blade.speed_scale = 1.0
	return false

## 把配置里写的一段特效整理好: 比 visual 多认 time / facing, 锚点默认 center。写错了由 fail 报, 返回 {} = 当没写
static func parse(raw: Variant, where: String, fail: Callable) -> Dictionary:
	var spec := Art.parse(raw, where, fail, Art.FX_KEYS, "center")
	if spec.is_empty():
		return spec
	# time / facing 一定在字典里(没写 = -1 = 用默认的 / false): 用的人不用再分"写了没有"
	spec["time"] = -1.0
	spec["facing"] = false
	if not (raw is Dictionary):
		return spec
	var d: Dictionary = raw
	var time := -1.0
	if d.has("time"):
		var t = d["time"]
		if Art._is_number(t) and float(t) >= 0.0:
			time = float(t)
		else:
			fail.call("%s 的 time 要是 >= 0 的数(活几秒): '%s', 当没写" % [where, str(t)])
	var facing := false
	if d.has("facing"):
		if d["facing"] is bool:
			facing = d["facing"]
		else:
			fail.call("%s 的 facing 要是 true(跟着放它的人的朝向左右翻)/ false: '%s', 当没写" % [where, str(d["facing"])])
	spec["time"] = time
	spec["facing"] = facing
	return spec

## 在 layer 里 pos 处放一个。facing = 放它的人朝哪边(1 右 / -1 左; visual 写了 facing 才跟着翻)
static func spawn(layer: Node, pos: Vector2, spec: Dictionary, facing := 1) -> ArtFx:
	var fx := ArtFx.new()
	fx.position = pos
	fx.setup({"": spec})
	if bool(spec.get("facing", false)):
		fx.set_facing(facing)
	layer.add_child(fx)
	return fx

func _ready() -> void:
	super()
	var spec: Dictionary = _specs.get("", {})
	finished.connect(_on_finished)
	if Art.is_one_shot(spec):
		_limit = Art.length(spec) + 0.5 if str(spec.kind) == "sheet" else MAX_TIME
		return
	var time := float(spec.get("time", -1.0))
	if time < 0.0:
		if str(spec.kind) != "scene":
			time = DEFAULT_TIME
		else:
			var node: Node2D = _nodes.get("")
			time = _particle_time(node)
	if time > 0.0 and str(spec.kind) == "image":
		_fade = minf(0.25, time * 0.5)
	_limit = time

## 一次性的粒子喷完要多久; 不是粒子(或者循环喷的)是 SCENE_TIME。根节点是 SkillFx 的场景(女巫师技能的特效)按它自己的: 播完 + 留下的痕迹 + 粒子的尾巴
static func _particle_time(node: Node) -> float:
	if node is SkillFx:
		return (node as SkillFx).total_time()
	if node is CPUParticles2D:
		var p := (node as CPUParticles2D)
		return p.lifetime + 0.5 if p.one_shot else SCENE_TIME
	if node is GPUParticles2D:
		var g := (node as GPUParticles2D)
		return g.lifetime + 0.5 if g.one_shot else SCENE_TIME
	return SCENE_TIME

func _process(delta: float) -> void:
	if _blade != null and _move.follow and is_instance_valid(_source) and _source.attack_def == _move:
		global_position = _source.global_position - Vector2(0, _source.height)
	if _hold_strike():
		return
	if _limit <= 0.0:
		return
	_t += delta
	if _t >= _limit:
		queue_free()
		return
	if _fade > 0.0 and _t > _limit - _fade:
		modulate.a = clampf((_limit - _t) / _fade, 0.0, 1.0)

func _on_finished(_name: String) -> void:
	queue_free()
