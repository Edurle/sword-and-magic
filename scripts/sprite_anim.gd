class_name SpriteAnim
extends EntityAnim
## 精灵图的 EntityAnim: 包着场景里的那个 AnimatedSprite2D(Visual/Anim)。规矩都是它自己的, 这里只是转一手;
## 要直接看它的帧(截图脚本 / 测试)用 sprite
## 进攻击状态时 speed_scale 是这一招的速度(AttackDef.speed): 动作的时间轴是按攻速 / 施放速度压缩过的, 画面按同一个倍率快放

var sprite: AnimatedSprite2D

func _init(node: AnimatedSprite2D) -> void:
	sprite = node

func play(action: StringName, restart := false) -> void:
	_current = action
	# 精灵里没有这个动作就什么都不播(要有的动作读配置时就查过了, 见 MonsterDB._check_scene / SkillDB)
	if not has_animation(action):
		return
	if restart:
		sprite.stop()
	sprite.play(action)

func pause() -> void:
	sprite.pause()

func resume() -> void:
	sprite.play()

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
