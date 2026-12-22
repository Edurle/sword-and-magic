class_name SpriteAnim
extends EntityAnim
## 精灵图的 EntityAnim: 包着场景里的那个 AnimatedSprite2D(Visual/Anim)。规矩都是它自己的, 这里只是转一手;
## 要直接看它的帧(截图脚本 / 测试)用 sprite
## 进攻击状态时 speed_scale 是这一招的速度(AttackDef.speed): 动作的时间轴是按攻速 / 施放速度压缩过的, 画面按同一个倍率快放
## pause() / resume(): 精灵图的 play() 对播完了的动作是从头再播(和 AnimatedSprite2D 一样), 所以 resume() 只让"停的时候正在播、
## 还没播到末尾"的动作接着播——躺着的(播完的 down)顿帧之后才不会重新摔倒一遍; 别的两种画面(一张图 / Spine)本来就是停在原姿势

var sprite: AnimatedSprite2D
## pause() 的时候精灵正在播: 记下来, resume() 才让它接着播。冰冻 / 读条是每帧 pause 一遍的, 所以记下了就留着, 到 resume() / play() 才清
var _held := false

func _init(node: AnimatedSprite2D) -> void:
	sprite = node

func play(action: StringName, restart := false) -> void:
	_current = action
	_held = false   # 播新的动作 = 解除暂停(同基类)
	# 精灵里没有这个动作就什么都不播(要有的动作读配置时就查过了, 见 MonsterDB._check_scene / SkillDB)
	if not has_animation(action):
		return
	if restart:
		sprite.stop()
	sprite.play(action)

func pause() -> void:
	_held = _held or sprite.is_playing()
	sprite.pause()

func resume() -> void:
	if _held and not _at_end():
		sprite.play()
	_held = false

## 现在的动作是不是停在末尾(不循环的播完了, 或者 set_progress 跳到了末尾): 这种的 resume() 不让它接着播——接着播就是从头再播
func _at_end() -> bool:
	var frames := sprite.sprite_frames
	if frames == null or not frames.has_animation(sprite.animation):
		return false
	return not sprite.is_playing() and not frames.get_animation_loop(sprite.animation) and sprite.frame >= _count() - 1

func step(_delta: float) -> void:
	pass   # 精灵图自己会走

func is_paused() -> bool:
	return not sprite.is_playing()

func is_playing() -> bool:
	return sprite.is_playing()

func has_animation(action: StringName) -> bool:
	var frames := sprite.sprite_frames
	return frames != null and frames.has_animation(action)

## 一个动作按原速播完要多久(秒); 精灵里没有它时是 0
func length(action: String) -> float:
	var frames := sprite.sprite_frames
	if frames == null or not frames.has_animation(action):
		return 0.0
	var speed := frames.get_animation_speed(action)
	return float(frames.get_frame_count(action)) / speed if speed > 0.0 else 0.0

func progress() -> float:
	var count := _count()
	return 0.0 if count <= 1 else float(sprite.frame) / float(count - 1)

func set_progress(p: float) -> void:
	var count := _count()
	if count > 0:
		sprite.frame = clampi(roundi(p * float(count - 1)), 0, count - 1)

func set_facing(facing: int) -> void:
	sprite.flip_h = facing < 0

func set_flash_material(mat: Material) -> void:
	sprite.material = mat

func preview_texture() -> Texture2D:
	var frames := sprite.sprite_frames
	return frames.get_frame_texture(&"idle", 0) if frames != null and frames.has_animation(&"idle") else null

func _animation_name() -> StringName:
	return sprite.animation

func _speed_changed() -> void:
	if sprite != null:
		sprite.speed_scale = speed_scale

func _count() -> int:
	var frames := sprite.sprite_frames
	return frames.get_frame_count(sprite.animation) if frames != null and frames.has_animation(sprite.animation) else 0
