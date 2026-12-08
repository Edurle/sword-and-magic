class_name SpineAnim
extends EntityAnim
## Spine 骨骼动画的 EntityAnim(任务 53): 管一个 SpineSprite(挂在实体的 Visual 下面, 原点 = 脚底)。
##   更新是手动的(运行库的 update_mode = Manual): Entity 每个物理帧在画面位置同步之后 step 一次——顿帧 / 冰冻 = 不 step(暂停),
##   攻速 = 每一步多推一点(delta x speed_scale, 动作的时间轴按攻速压缩过, 和精灵图同一个规矩)。
##   游戏里的动作名经 spec.anims 对到骨架里的动画; 循环的只有 spec.loop 里的(不写 idle / move / jump / fall / dash), 别的播一遍停在末尾。
##   朝向是节点自己的 scale.x 取负(骨架本身不动); 闪白 / 染色的材质设给运行库的 normal_material。
##   钉图(pin): 武器那一类槽位上的图由装备说了算, 动画里给它打了关键帧也改不走(每帧在 before_world_transforms_change 里再设一遍)。
##   事件: 动画里打的 sfx:<音效名> 到了发 event(音效名), 读配置时对过 audio.json 的才发。
## 代码里不出现 SpineSprite / SpineSkeleton 这些类型名(没装运行库时脚本也要解析得过, 见 Art 的文件头): 节点用 Node2D 接着, 全部 call() / set()。
## 包围盒在 SpineBoundsProvider

## 运行库 SpineSprite.update_mode 的 Manual
const UPDATE_MANUAL := 2
## 判断"播到末尾了"的容差(秒)
const END_EPSILON := 0.0001

## SpineSprite 节点(在实体的 Visual 下面)
var node: Node2D = null
## Art.parse_body 整理过的那一份配置
var spec: Dictionary = {}
## 量包围盒的(SpineBoundsProvider, 也在 Visual 下面); null = 还没建
var bounds: SpineBoundsProvider = null

## 这个动作播完了(不循环的到了末尾, 停在那儿); 再播它是从头
var _finished := false
## 槽位 -> 钉在上面的图
var _pins: Dictionary = {}
## 跳到某一帧的那一下不发事件(中间跳过去的事件不算播到了)
var _mute := false

## 建一个: 在 host(实体的 Visual)下面建 SpineSprite 和量包围盒的节点, 包成 SpineAnim。spec 是空的 / 没装运行库 / 建不出节点返回 null
static func create(host: Node2D, p_spec: Dictionary) -> SpineAnim:
	if p_spec.is_empty() or host == null or not Art.spine_available():
		return null
	var node = ClassDB.instantiate("SpineSprite") as Node2D
	if node == null:
		return null
	node.name = "Spine"
	node.set("update_mode", UPDATE_MANUAL)
	node.set("skeleton_data_res", p_spec.data)
	var made := SpineAnim.new()
	made.node = node
	made.spec = p_spec
	var bounds := SpineBoundsProvider.new()
	bounds.name = "SpineBounds"
	bounds.spine = made
	if p_spec.has("bounds"):
		bounds.fixed_rect = p_spec.bounds
	host.add_child(node)
	host.add_child(bounds)
	made.bounds = bounds
	made.set_facing(1)
	Art.spine_on_event(node, made._on_event)
	Art.spine_on_before_world(node, made._repin)
	made._repin()
	node.call("update_skeleton", 0.0)   # 先把骨架自己的姿势套上去, 不然第一帧什么都没画
	return made

## 释放节点(换成另一份骨架 / 退回精灵图的时候)。之后这一个不能再用了
func dispose() -> void:
	if node != null and is_instance_valid(node):
		node.queue_free()
	if bounds != null and is_instance_valid(bounds):
		bounds.queue_free()
	node = null
	bounds = null

func play(action: StringName, restart := false) -> void:
	var state = _state()
	if state == null:
		return
	if action != _current or restart or _finished:
		if not Art.body_has(spec, str(action)):
			return   # 骨架里没有这个动作: 画面留着原来的(要有的动作读配置时就查过了, 走到这儿的都是可有可无的)
		state.call("set_animation", _target(str(action)), _is_loop(str(action)), 0)
		_current = action
		_finished = false
	_paused = false

func step(delta: float) -> void:
	if _paused or _finished or node == null or not is_instance_valid(node):
		return
	var d := delta * speed_scale
	if d > 0.0:
		node.call("update_skeleton", d)
	var entry = _entry()
	var anim = entry.call("get_animation") if entry != null else null
	if anim == null:
		return
	var duration := float(anim.call("get_duration"))
	if not _is_loop(str(_current)) and duration > 0.0 and float(entry.call("get_track_time")) >= duration - END_EPSILON:
		_finished = true   # 播一遍的停在末尾, 不再推

func has_animation(action: StringName) -> bool:
	return Art.body_has(spec, str(action))

func length(action: String) -> float:
	var anim = (spec.data as Resource).call("find_animation", _target(str(action))) if spec.data != null else null
	return float(anim.call("get_duration")) if anim != null else 0.0

## 现在的动作播到哪儿了: 0 开头 ~ 1 末尾; 循环的按这一圈算(每绕一圈从 0 重新来)
func progress() -> float:
	var entry = _entry()
	if entry == null:
		return 0.0
	var anim = entry.call("get_animation")
	var duration := float(anim.call("get_duration")) if anim != null else 0.0
	if duration <= 0.0:
		return 0.0
	var time := float(entry.call("get_track_time"))
	if _is_loop(str(_current)):
		time = fmod(time, duration)
	return clampf(time / duration, 0.0, 1.0)

## 直接跳到这个动作的 p 处(倒地被挑飞落地的 = 1, 直接躺在地上); 停着的时候也套姿势(跳不算往前播)
func set_progress(p: float) -> void:
	var entry = _entry()
	if entry == null or node == null:
		return
	var anim = entry.call("get_animation")
	var duration := float(anim.call("get_duration")) if anim != null else 0.0
	if duration <= 0.0:
		return
	_mute = true
	entry.call("set_track_time", clampf(p, 0.0, 1.0) * duration)
	node.call("update_skeleton", 0.0)
	_mute = false
	if p >= 1.0:
		_finished = true

func set_facing(facing: int) -> void:
	if node == null:
		return
	var flip: bool = spec.flip
	var scale: Vector2 = spec.scale
	node.position = spec.offset
	node.scale = Vector2(-scale.x if flip != (facing < 0) else scale.x, scale.y)

func set_flash_material(mat: Material) -> void:
	if node != null:
		node.set("normal_material", mat)

func is_spine() -> bool:
	return true

## 调试绘制(F1): 画出骨架(运行库的 set_debug_bones), 对着动画摆判定框用。真画不画还看场景树的"显示碰撞形状"(BattleSpace._sync_debug_draw)。
## 换了之后重画一次: 停着不推的(顿帧 / 播完停在末尾的)不会自己重画
func set_debug_bones(on: bool) -> void:
	if node != null:
		node.call("set_debug_bones", on)
		node.call("queue_redraw")

func debug_bones() -> bool:
	return node != null and bool(node.call("get_debug_bones"))

## 把一张图钉在槽位上(武器: items.json 里武器的 spine {"slot", "attachment"}); attachment 是空串 = 取下来, 换回骨架摆好的姿势里那张
## (现在是哪套皮肤就用哪套里的)。骨架里没有这个槽位 / 这张图返回 false、什么都不换。
## 骨架的约定: 同一个槽位在不同皮肤里的那张图用同一个名字(每套皮肤里各是一张图), 换皮肤 + 槽位重设 = 整身一起换
func pin(slot: String, attachment: String) -> bool:
	if attachment != "" and not _has_attachment(slot, attachment):
		return false
	if attachment == "":
		_pins.erase(slot)
		_restore(slot)
	else:
		_pins[slot] = attachment
	_repin()
	return true

## 把钉着的图都取下来、皮肤换回 default(换外观之前先回到骨架自己的样子, 见 Player._sync_spine_look)
func clear_looks() -> void:
	var slots := _pins.keys()
	_pins.clear()
	for slot in slots:
		_restore(slot)
	var skeleton = _skeleton()
	if skeleton != null:
		skeleton.call("set_skin_by_name", "default")
		skeleton.call("set_slots_to_setup_pose")

## 换整套皮肤(items.json 里武器的 spine {"skin"}; 空串 = 换回骨架自己的 default)。骨架里没有这套皮肤返回 false、什么都不换
func set_skin(skin: String) -> bool:
	var data: Resource = spec.data
	if skin != "" and (data == null or data.call("find_skin", skin) == null):
		return false
	var skeleton = _skeleton()
	if skeleton != null:
		skeleton.call("set_skin_by_name", skin if skin != "" else "default")
		skeleton.call("set_slots_to_setup_pose")
	_repin()
	return true

## 骨架上现在挂着的图的外包矩形, 换算到实体的 Visual 里(朝向翻转 / 放大 / 挪位置都算上); 一个图都没挂时是空的矩形(SpineBoundsProvider 退回默认的那块)
func raw_bounds() -> Rect2:
	var skeleton = _skeleton()
	if skeleton == null or node == null:
		return Rect2()
	var b: Rect2 = skeleton.call("get_bounds")
	if not is_finite(b.position.x) or not is_finite(b.position.y) or not is_finite(b.size.x) or not is_finite(b.size.y) or b.size.x <= 0.0 or b.size.y <= 0.0:
		return Rect2()
	return node.transform * b

func _skeleton() -> Variant:
	return node.call("get_skeleton") if node != null and is_instance_valid(node) else null

func _state() -> Variant:
	return node.call("get_animation_state") if node != null and is_instance_valid(node) else null

func _entry() -> Variant:
	var state = _state()
	if state == null:
		return null
	return state.call("get_track", 0)

func _target(action: String) -> String:
	return str((spec.anims as Dictionary).get(action, action))

func _is_loop(action: String) -> bool:
	return (spec.loop as Array).has(action)

func _has_attachment(slot: String, attachment: String) -> bool:
	var skeleton = _skeleton()
	return skeleton != null and skeleton.call("get_attachment_by_slot_name", slot, attachment) != null

## 把钉住的图再设一遍: 每帧姿势套上去之前调一次(动画里给槽位打了关键帧的会改回去), 换图 / 换皮肤之后也调
func _repin() -> void:
	var skeleton = _skeleton()
	if skeleton == null:
		return
	for slot in _pins:
		skeleton.call("set_attachment", slot, _pins[slot])

## 槽位回到骨架摆好的姿势里挂着的那张图(取下钉图的时候用, 运行库的 set_to_setup_pose): 现在是哪套皮肤就取哪套里的
func _restore(slot: String) -> void:
	var skeleton = _skeleton()
	if skeleton == null:
		return
	var slot_ref = skeleton.call("find_slot", slot)
	if slot_ref != null:
		slot_ref.call("set_to_setup_pose")

func _on_event(event_name: String) -> void:
	if _mute or not event_name.begins_with(Art.SFX_PREFIX):
		return
	var id := event_name.substr(Art.SFX_PREFIX.length())
	if (spec.sounds as Array).has(id):
		event.emit(id)
