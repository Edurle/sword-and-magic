class_name EntityAnim
extends RefCounted
## 人物 / 怪物的画面和 Entity 之间的那一层(任务 53): Entity 只跟它打交道, 不认识底下是精灵图(场景里的 AnimatedSprite2D, SpriteAnim)
## 还是 Spine 骨骼动画(SpineAnim)。两份的规矩一样:
##   play(动作, 从头播)     和 AnimatedSprite2D.play 一样会解除暂停; 正在播的同一个动作不从头播(restart = true 才从头)
##   pause() / resume()     顿帧 / 冰冻的时候停, 完了接着播
##   speed_scale            播放速度的倍率(攻击动作按攻速 / 施放速度, 见 Entity._enter_state)
##   step(delta)            推进这么多个秒(Entity 每个物理帧在画面位置同步之后调一次; 精灵图自己会走, 这里什么都不做)
##   animation              正在播的动作(游戏里的名字)
##   length(动作)           按原速播完要多久;  progress() 播到哪儿了(0 ~ 1)/ set_progress() 直接跳到哪儿(倒地直接躺在地上)
##   set_facing(朝向)       1 朝右 / -1 朝左
##   set_flash_material()   受击闪白 / 霸体黄光 / 冰冻染色的材质(Entity 的那份)
##   preview_texture()      站立的样子(纸娃娃窗口里那张); 没有的是 null
## 什么画面都没有的实体(测试里手搭的)用的就是这一份基类: 什么都记下来、什么都不画。

## 时间轴上的事件到了(只有 Spine 有: 动画里打的事件, 见 SpineAnim); name 是音效名(事件 sfx:<音效名> 的那一段)
signal event(name: String)

## 正在播的动作(游戏里的名字)
var _current: StringName = &""
## 停没停(顿帧 / 冰冻)
var _paused := false
## 播放速度的倍率
var speed_scale := 1.0:
	set(v):
		speed_scale = v
		_speed_changed()

var animation: StringName:
	get:
		return _animation_name()

## 播一个动作。restart = true 从头播; 不写时正在播的同一个动作接着播(精灵图播完了的再播一遍是从头, 和 AnimatedSprite2D 一样)。
## 都会解除暂停
func play(action: StringName, restart := false) -> void:
	_current = action
	_paused = false

func pause() -> void:
	_paused = true

func resume() -> void:
	_paused = false

func step(_delta: float) -> void:
	pass

func is_paused() -> bool:
	return _paused

func is_playing() -> bool:
	return not _paused

## 画面里有没有这个动作(游戏里的名字)
func has_animation(_action: StringName) -> bool:
	return false

## 一个动作按原速播完要多久(秒); 没有时是 0
func length(_action: String) -> float:
	return 0.0

## 现在的动作播到哪儿了: 0 开头 ~ 1 末尾
func progress() -> float:
	return 0.0

func set_progress(_p: float) -> void:
	pass

func set_facing(_facing: int) -> void:
	pass

func set_flash_material(_mat: Material) -> void:
	pass

func preview_texture() -> Texture2D:
	return null

func is_spine() -> bool:
	return false

## 是不是一张图当画面(PictureAnim, 任务 65): 别的都不是
func is_picture() -> bool:
	return false

## 受击框的底悬在脚底之上多高(像素; 一张图的 fly 悬空的 lift, 见 PictureAnim): 倒地时包围盒要从地面盖到它的上沿(Entity._enter_down)。
## 站在地上的画面(精灵图 / Spine / 不悬空的一张图)是 0; 一张图写了 bounds 的框不跟着悬, 也是 0
func hover_height() -> float:
	return 0.0

func _animation_name() -> StringName:
	return _current

func _speed_changed() -> void:
	pass
