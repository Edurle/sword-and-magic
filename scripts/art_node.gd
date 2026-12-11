class_name ArtNode
extends Node2D
## 挂在一个东西上的画面(节点由 Art.build 生成): 一个东西可以有好几个状态(idle / hit / break ...), show_state 切过去。
## 用它的是摆设 / 障碍 / 可破坏物 / 陷阱 / 门(奇遇房的事件和地上的东西还是自己 _draw 里的程序画法): 宿主只管 setup(每个状态的 visual)和 show_state(名字),
## 画面是图还是序列帧还是 Spine 它不用管。配置里没写的状态 show_state 返回 false, 宿主自己退回占位的画法。
##
##   - 宿主的原点 = 落脚点; 每个 visual 的锚点见 Art(默认底边中点对在它上)
##   - 只播一遍的(序列帧 / Spine 不循环)播完发 finished(状态名): 宿主接着换下一个状态, 或者把自己放掉(ArtFx)
##   - set_facing: 朝左 / 朝右(图是左右翻, Spine / 场景是把 x 轴反过来)
##   - 每个状态的节点用到的时候才建, 建过的一直留着(切回来不重载; 场景那种的每次重新实例化一遍)
##   - Spine 的动画在节点进了场景树之后才设(数据资源是在那之后才建出骨架的): 所以 setup 在进场景树之前调也行
## 配置里没写 visual 的东西(没调 setup / setup 的是空的)什么都不画, 宿主照旧走自己的 _draw

## 一个只播一遍的状态播完了(名字 = 哪个状态)
signal finished(state: String)

var _specs: Dictionary = {}   ## 状态名 -> visual(Art.parse 整理过的)
var _nodes: Dictionary = {}   ## 状态名 -> 节点
var _state := ""
var _facing := 1

func _ready() -> void:
	# 进场景树之前就 show_state 过的: Spine 这时才建得出骨架, 再起一遍
	if _state != "":
		_start(_nodes[_state], _specs[_state])
	elif not _specs.is_empty():
		show_state(_specs.keys()[0])

## 定下每个状态的画面(状态名 -> visual)。进场景树之前 / 之后调都行; 重复调是整个换掉。空的字典 = 什么都不画
func setup(states: Dictionary) -> void:
	for name in _nodes:
		(_nodes[name] as Node2D).queue_free()
	_specs = states.duplicate()
	_nodes.clear()
	_state = ""
	if is_inside_tree() and not _specs.is_empty():
		show_state(_specs.keys()[0])

## 只有一个画面的东西: spec 当 "" 这一个状态
static func one(spec: Dictionary) -> ArtNode:
	var art := ArtNode.new()
	art.setup({"": spec})
	return art

## 配置里写没写这个状态的画面
func has_state(name: String) -> bool:
	return _specs.has(name)

## 现在显示着的状态("" = 还没有 / 什么都不画)
func current() -> String:
	return _state

## 现在有没有画面画出来(配置里写了、节点也建出来了的)。宿主拿它决定还要不要画自己程序画的占位:
## 写了 visual 但建不出节点的(场景的根节点不是 Node2D 那种)是 false
func is_showing() -> bool:
	# 只有一个画面的(ArtNode.one)状态名就是 "": 只看这个状态的节点建没建出来、还在不在画
	# (挂着的女巫师特效播完会把自己藏起来, 见 SkillFx: 藏起来了宿主就回去画程序画的占位)
	if not _nodes.has(_state):
		return false
	return (_nodes[_state] as CanvasItem).is_visible_in_tree()

## 切到 name 这个状态。没写的返回 false、什么都不变; 只播一遍的从头播(序列帧 / Spine; 场景的重新实例化)
func show_state(name: String) -> bool:
	if not _specs.has(name):
		return false
	var spec: Dictionary = _specs[name]
	var node: Node2D = _nodes.get(name)
	if node != null and str(spec.kind) == "scene":
		node.visible = false
		node.queue_free()
		_nodes.erase(name)
		node = null
	if node == null:
		node = _make(name)
		if node == null:
			return false
	for other in _nodes:
		(_nodes[other] as Node2D).visible = other == name
	_state = name
	_start(node, spec)
	return true

## 朝左(-1)/ 朝右(1): 图左右翻, Spine / 场景把 x 轴反过来
func set_facing(facing: int) -> void:
	_facing = -1 if facing < 0 else 1
	for name in _nodes:
		Art.apply_facing(_nodes[name], _specs[name], _facing)

## 建出 name 这个状态的节点并挂上(只播一遍的接上"播完了")
func _make(name: String) -> Node2D:
	var spec: Dictionary = _specs[name]
	var node := Art.build(spec)
	if node == null:
		return null
	_nodes[name] = node
	add_child(node)
	Art.apply_facing(node, spec, _facing)
	match str(spec.kind):
		"sheet":
			if Art.is_one_shot(spec):
				(node as AnimatedSprite2D).animation_finished.connect(_on_sheet_finished.bind(name))
		"spine":
			Art.spine_on_finished(node, _on_spine_finished.bind(name))
	return node

## 从头播: 序列帧停了再播(Spine 的在场景树里才起得来)
func _start(node: Node2D, spec: Dictionary) -> void:
	match str(spec.kind):
		"sheet":
			var anim := node as AnimatedSprite2D
			anim.stop()
			anim.play(&"default")
		"spine":
			if is_inside_tree():
				Art.spine_play(node, spec)

func _on_sheet_finished(name: String) -> void:
	_finished(name)

## Spine 的 animation_completed(三个参数) + 绑上去的状态名; 循环的每循环完一次也来一次, 只播一遍的才算播完
func _on_spine_finished(_sprite, _anim_state, _entry, name: String) -> void:
	_finished(name)

## 一个状态播完了(序列帧 / Spine 都走到这里): 现在正显示着、又只播一遍的才发 finished——切走了的那个状态在后面播完不算
## (它的节点留着、还在播)
func _finished(name: String) -> void:
	if name == _state and _specs.has(name) and Art.is_one_shot(_specs[name]):
		finished.emit(name)
