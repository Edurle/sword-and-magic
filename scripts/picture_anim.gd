class_name PictureAnim
extends EntityAnim
## 一张图的 EntityAnim(任务 65): 怪物表的一行写 picture(data/monsters.json, 写法见 MonsterDB 的文件头)——一张透明底的图当这只怪的画面,
## 不用做场景、也不用切序列帧: 站 / 走 / 出招 / 受击 / 倒地 / 起身 / 死亡都是程序动出来的。
##   节点: 实体的 Visual 下面挂一层镜像节点(scale.x 取负 = 朝左, 同 Spine: 姿势都按朝右算, 转身自动翻过去)-> 姿势节点(挪 / 转 / 压扁拉长都套在它上面)
##        -> Sprite2D(图的底边中点对在脚底上; motion 是 fly 的整幅抬高 lift, 悬在半空)
##   step(delta)   每个物理帧推一次(顿帧 / 冰冻 = 不推); speed_scale 是攻速时每一步多推一点, 一招的动作和它的判定段是同一条时间轴
##   play(动作)    动作名和精灵图 / Spine 一样(见 Entity._play_state): 循环的只有 idle / move / jump / fall / dash, 别的播一遍停在末尾。
##                 length(动作): 一招按那一招自己的时长(实体的 attack_def), 受击 / 倒地 / 起身 / 死亡是固定的几秒(LENGTHS);
##                 cast(读条, 任务 70)按那一招的读条时间——往后仰着蓄力, 越到后头越厉害(见 _apply)
##   motion        这只怪怎么动(怪物表 picture 的 motion): ground 在地上走(呼吸 / 蹦跳着走 / 向前一扑)、fly 悬在半空(上下浮 / 前倾着飞 / 俯冲)、
##                 plant 扎在地上(摇摆 / 蜿蜒 / 先往后甩再抽过去)。距离按图的大小算(见 create)
##   lift           悬空的怪现在悬多高(lift_now, 任务 76): 站着 / 走 / 出招是配置的 lift, 被打倒 / 死了的动作里、被挑飞在半空的时候掉到地上(0), 起身升回去——
##                 画面和受击框一起挪(rest_bounds 读的是现在这个数)。掉 / 升各用 DROP_TIME / RISE_TIME 秒, 先快后慢(见 _tick_lift)
## 配置的校验在 parse; 包围盒在 PictureBoundsProvider(不跟着姿势走: 站直时那一块——画面晃动不影响打得着打不着)

## picture 里能写的键
const KEYS := ["image", "scale", "offset", "flip", "motion", "lift", "bounds"]
## motion 的三种(不写是 ground)
const MOTIONS := ["ground", "fly", "plant"]
## 循环的动作(同 Spine): 站 / 走、跳跃 / 下落、冲刺
const LOOP_ACTIONS := ["idle", "move", "jump", "fall", "dash"]
## 不循环的动作各多长(秒)。一招(别的动作名)不在这里: 按那一招自己的时长, 问不到时是 ATTACK_LENGTH
const LENGTHS := {"hurt": 0.3, "down": 0.5, "get_up": 0.45, "dead": 0.6}
const ATTACK_LENGTH := 0.4
## 循环的动作一圈多长(秒): 站着(和跳跃 / 下落 / 冲刺)呼吸一圈、走着蹦一下
const IDLE_PERIOD := 1.8
const MOVE_PERIOD := 0.5
## plant 出招: 前三成的时间往后甩, 后面往前抽
const WHIP_WINDUP := 0.3

# 姿势的几个数。角度是度、挪动是像素, 都按朝右算(正的 = 向前 / 向前倾); 标了"按图"的按图在游戏里的大小算, 见 create
const BREATH := 0.012            # 站着呼吸: 高度上下这么多(宽度反着来一点)
const LEAN_IDLE := 2.0           # 站着轻轻摇摆(fly / plant)
const BOB_IDLE := 5.0            # 悬着上下浮多少
const HOP_OF_HEIGHT := 0.035     # 蹦跳: 图高的这么多, 至少 HOP_MIN、至多 HOP_MAX
const HOP_MIN := 4.0
const HOP_MAX := 14.0
const SQUASH := 0.05             # 落地的那一下压扁(高度减这么多, 宽度加 SQUASH * 0.8)
const LEAN_MOVE := 3.0           # 走路 / 出招的时候往前倾
const SWAY_MOVE := 7.0           # plant 走的时候左右摆的幅度
const TILT_MOVE := 5.0           # fly 往前倾
const LUNGE_OF_WIDTH := 0.08     # 出招往前扑: 图宽的这么多, 至少 LUNGE_MIN、至多 LUNGE_MAX
const LUNGE_MIN := 8.0
const LUNGE_MAX := 48.0
const LUNGE_LEAN := 9.0          # 出招往前倾
const LUNGE_LEAN_FLY := 12.0
const LUNGE_LEAN_PLANT := 16.0
const WHIP_BACK := 6.0           # plant 出招先往后甩这么多
const RECOIL := 10.0             # 受击往后退
const RECOIL_LEAN := 7.0         # 受击往后仰
const FALL_ANGLE := 85.0         # 倒地 / 死亡: 转到快躺平
const FALL_ANGLE_PLANT := 70.0
const CAST_LEAN := 16.0          # 读条: 往后仰着蓄力, 读完了仰到这么多(读条时间走完)
const DROP_TIME := 0.5           # 悬空的掉到地上用多久(秒) = 倒地动作的时长: 转到躺平和落到地上一起走完
const RISE_TIME := 0.45          # 升回原高度用多久(秒) = 起身动作的时长

## 整理过的配置(parse 的返回; 和 SpineAnim 的 spec 一样按值比较, 同一份就什么都不换)
var spec: Dictionary = {}
## 实体的 Visual 下面三层节点: 镜像(朝向)/ 姿势 / 图
var mirror: Node2D = null
var pose: Node2D = null
var sprite: Sprite2D = null
## 量包围盒的(PictureBoundsProvider, 也在 Visual 下面); null = 还没建
var bounds: PictureBoundsProvider = null
## 挂它的实体: 一招的时长问它(attack_def); 没有时(测试里手搭的)用 ATTACK_LENGTH
var owner_entity: Entity = null

## 1 朝右 / -1 朝左
var _facing := 1
## 这个动作播到第几秒(已经乘过 speed_scale)
var _time := 0.0
## 这个动作多长(秒; 循环的是一圈)
var _duration := 0.0
## 这个动作播完了(不循环的到了末尾, 停在那儿); 再播它是从头
var _finished := false
## 蹦跳多高 / 出招往前扑多远 / 图一半多宽(都按图在游戏里的大小算, 见 create)
var _hop := HOP_MIN
var _lunge := LUNGE_MIN
var _half_width := 0.0
## 画面现在悬多高(像素, 任务 76): 配置的 lift ~ 0 之间。从 _lift_from 挪到要去的那一头, 已经挪了 _lift_time 秒(一共 _lift_total 秒);
## _lift_grounded = 现在要去的是地上(倒地 / 死亡 / 被挑飞), 不然是原高度。见 _tick_lift
var _lift := 0.0
var _lift_from := 0.0
var _lift_time := 0.0
var _lift_total := RISE_TIME
var _lift_grounded := false

## 配置里的 picture 整理成 spec。raw 是一段路径, 或者一个对象(键见 KEYS, 只有 image 必写):
##   {"image": "res://assets/monsters/sylvana/spore_moth.png", "scale": 0.5, "motion": "fly", "lift": 110}
## 写错了由调用的一方报进它自己的 errors, 这一块当没写(空字典)。写法见 MonsterDB 的文件头
static func parse(raw: Variant, where: String, fail: Callable) -> Dictionary:
	if raw is String:
		raw = {"image": raw}
	if not (raw is Dictionary):
		fail.call("%s 要是一段路径, 或者一个对象(写法见 MonsterDB 的文件头): '%s', 当没写" % [where, str(raw)])
		return {}
	var d: Dictionary = raw
	Art._check_keys(d, KEYS, where, fail)
	var path = d.get("image")
	if not (path is String) or not Art.exists(path):
		fail.call("%s 的 image 要是一段存在的路径(一张透明底的图): '%s', 当没写" % [where, str(path)])
		return {}
	var tex := Art.texture(str(path)) as Texture2D
	if tex == null:
		fail.call("%s 的 image 读不出一张图: '%s', 当没写" % [where, str(path)])
		return {}
	var spec := {"path": str(path), "texture": tex}
	var scale := Vector2.ONE
	if d.has("scale"):
		var s = d["scale"]
		if Art._is_number(s) and float(s) > 0.0:
			scale = Vector2(float(s), float(s))
		else:
			fail.call("%s 的 scale 要是大于 0 的数(图是游戏里的几倍就写几分之一: 2 倍的图写 0.5): '%s', 先按 1 算" % [where, str(s)])
	var offset := Vector2.ZERO
	if d.has("offset"):
		var at = Art.vec2_of(d["offset"])
		if at == null:
			fail.call("%s 的 offset 要是 [x, y] 两个数(画面挪多少像素, 朝右时 x 向前): '%s', 当没写" % [where, str(d["offset"])])
		else:
			offset = at
	var flip := false
	if d.has("flip"):
		if d["flip"] is bool:
			flip = d["flip"]
		else:
			fail.call("%s 的 flip 要是 true(图本来朝左, 先左右翻)/ false: '%s', 先按 false 算" % [where, str(d["flip"])])
	var motion := "ground"
	if d.has("motion"):
		if d["motion"] is String and MOTIONS.has(d["motion"]):
			motion = str(d["motion"])
		else:
			fail.call("%s 的 motion 只能是 ground / fly / plant: '%s', 先按 ground 算" % [where, str(d["motion"])])
	var lift := 0.0
	if d.has("lift"):
		if Art._is_number(d["lift"]) and float(d["lift"]) >= 0.0:
			lift = float(d["lift"])
		else:
			fail.call("%s 的 lift 要是 >= 0 的数(画面悬在半空时, 图的底边离地多高, 像素): '%s', 先按 0 算" % [where, str(d["lift"])])
	spec["scale"] = scale
	spec["offset"] = offset
	spec["flip"] = flip
	spec["motion"] = motion
	spec["lift"] = lift
	if d.has("bounds"):
		var fixed = Art._rect(d["bounds"])
		if fixed == null or (fixed as Rect2).size.x <= 0.0 or (fixed as Rect2).size.y <= 0.0:
			fail.call("%s 的 bounds 要是 [x, y, 宽, 高](受击框, 脚底为原点、朝右时的样子, 宽高 > 0): '%s', 当没写(跟着图走)" % [where, str(d["bounds"])])
		else:
			spec["bounds"] = fixed
	return spec

## 建一个: 在 host(实体的 Visual)下面建镜像 / 姿势 / 图和量包围盒的节点, 包成 PictureAnim。spec 是空的 / 图读不出来返回 null
static func create(host: Node2D, p_spec: Dictionary) -> PictureAnim:
	var tex: Texture2D = p_spec.get("texture")
	if p_spec.is_empty() or host == null or tex == null:
		return null
	var mirror_node := Node2D.new()
	mirror_node.name = "Picture"
	var pose_node := Node2D.new()
	pose_node.name = "Pose"
	var sprite_node := Sprite2D.new()
	sprite_node.name = "Image"
	var size := tex.get_size()
	var scale: Vector2 = p_spec.scale
	sprite_node.texture = tex
	sprite_node.centered = false
	sprite_node.scale = scale
	sprite_node.position = Vector2(-size.x * scale.x * 0.5, -size.y * scale.y)   # 图的底边中点对在支点(脚底)上
	mirror_node.add_child(pose_node)
	pose_node.add_child(sprite_node)
	host.add_child(mirror_node)
	var made := PictureAnim.new()
	made.spec = p_spec
	made.mirror = mirror_node
	made.pose = pose_node
	made.sprite = sprite_node
	# 蹦跳 / 前扑按图在游戏里的大小算(放大之后的)
	made._hop = clampf(size.y * scale.y * HOP_OF_HEIGHT, HOP_MIN, HOP_MAX)
	made._lunge = clampf(size.x * scale.x * LUNGE_OF_WIDTH, LUNGE_MIN, LUNGE_MAX)
	made._half_width = size.x * scale.x * 0.5
	made._lift = float(p_spec.get("lift", 0.0))   # 生下来悬在原高度
	made._lift_from = made._lift
	var bounds_node := PictureBoundsProvider.new()
	bounds_node.name = "PictureBounds"
	bounds_node.picture = made
	if p_spec.has("bounds"):
		bounds_node.fixed_rect = p_spec.bounds
	host.add_child(bounds_node)
	made.bounds = bounds_node
	made.set_facing(1)
	made._duration = ATTACK_LENGTH
	return made

## 释放节点(换成别的画面的时候)。之后这一个不能再用了
func dispose() -> void:
	for n in [mirror, bounds]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	mirror = null
	pose = null
	sprite = null
	bounds = null

func play(action: StringName, restart := false) -> void:
	if action != _current or restart or _finished:
		_current = action
		_time = 0.0
		_duration = _length_of(str(action))
		_finished = false
	_apply()
	_paused = false

func step(delta: float) -> void:
	if _paused or pose == null or not is_instance_valid(pose):
		return
	# 画面悬多高有自己的钟(任务 76, 见 _tick_lift): 不乘 speed_scale, 动作播完了(被挑飞落地的直接躺在末尾)也接着挪
	_tick_lift(delta)
	if not _finished:
		_time += delta * speed_scale
		if not _is_loop(str(_current)) and _duration > 0.0 and _time >= _duration:
			_time = _duration
			_finished = true   # 播一遍的停在末尾, 不再推
	_apply()

func pause() -> void:
	_paused = true

func resume() -> void:
	_paused = false

func is_paused() -> bool:
	return _paused

func is_playing() -> bool:
	return not _paused

## 一张图什么动作都画得出来(都是程序动的)
func has_animation(_action: StringName) -> bool:
	return true

func length(action: String) -> float:
	return _period(str(action)) if _is_loop(str(action)) else _length_of(str(action))

## 现在的动作播到哪儿了: 0 开头 ~ 1 末尾; 循环的按这一圈算
func progress() -> float:
	if _is_loop(str(_current)):
		var period := _period(str(_current))
		return fposmod(_time, period) / period if period > 0.0 else 0.0
	return clampf(_time / _duration, 0.0, 1.0) if _duration > 0.0 else 1.0

## 直接跳到这个动作的 p 处(倒地被挑飞落地的 = 1, 直接躺在地上)
func set_progress(p: float) -> void:
	var k := clampf(p, 0.0, 1.0)
	_time = k * (_period(str(_current)) if _is_loop(str(_current)) else _duration)
	_finished = not _is_loop(str(_current)) and p >= 1.0
	_apply()

func set_facing(facing: int) -> void:
	_facing = -1 if facing < 0 else 1
	if mirror != null:
		# 镜像节点取负 = 翻过去; flip 是图本来朝左
		mirror.scale.x = -1.0 if (_facing < 0) != bool(spec.get("flip", false)) else 1.0
		_place()

func set_flash_material(mat: Material) -> void:
	if sprite != null:
		sprite.material = mat

func preview_texture() -> Texture2D:
	return spec.get("texture") as Texture2D

func is_spine() -> bool:
	return false

## 是不是一张图的画面
func is_picture() -> bool:
	return true

## 配置的悬空高度(怪物表 picture 的 lift, 像素): EntityAnim.hover_height。倒地时包围盒从地面盖到悬空时的上沿(Entity._enter_down)。
## 写了 bounds 的框不跟着悬(一直是写的那一块, 见 PictureBoundsProvider), 所以是 0
func hover_height() -> float:
	return 0.0 if spec.has("bounds") else float(spec.get("lift", 0.0))

## 画面现在悬多高(像素, 任务 76): 悬着的 = 配置的 lift, 躺在地上 / 被挑飞在半空 = 0, 挪到一半的在两者之间(见 _tick_lift)
func lift_now() -> float:
	return _lift

## 站直时的包围盒, 在实体的 Visual 里(原点 = 脚底): 图里非透明的那一块, 底边中点在原点上; 图的放大 / 挪动、转身镜像、悬空抬高都算上。
## 姿势的挪动和转动不算(见 PictureBoundsProvider)
func rest_bounds() -> Rect2:
	var tex: Texture2D = spec.get("texture")
	if tex == null:
		return Rect2()
	var size := tex.get_size()
	var used := Rect2(SpriteBoundsProvider._used_rect(tex, Rect2i(Vector2i.ZERO, Vector2i(size))))
	var s: Vector2 = spec.scale
	var r := Rect2((Vector2(-size.x * 0.5, -size.y) + used.position) * s, used.size * s)
	if is_flipped():
		r.position.x = -(r.position.x + r.size.x)   # 以底边中点为轴镜像
	# 悬空的高度也算上: 受击框跟着图悬在半空([lift, lift + 高]), 矮的招够不着; 掉到地上之后就是 [0, 高]。受击圆 / 影子还在脚底
	return Rect2(r.position + _offset() + Vector2(0.0, -_lift), r.size)

## 这个动作多长(秒, 没乘 speed_scale): 一招按实体身上那一招的时长
func _length_of(action: String) -> float:
	if LENGTHS.has(action):
		return float(LENGTHS[action])
	if action == "cast":
		# 读条(任务 70): 姿势走完正好是读完的那一刻。这里的时间是乘 speed_scale 之前的(step 里每帧乘它), 读条时间是已经按速度算过的秒数
		return owner_entity.cast_total() * speed_scale if owner_entity != null and owner_entity.is_casting() else ATTACK_LENGTH
	var attack: AttackDef = owner_entity.attack_def if owner_entity != null else null
	if owner_entity != null and owner_entity.state == Entity.State.ATTACK and attack != null and attack.anim == StringName(action):
		return maxf(attack.duration, 0.01)
	return ATTACK_LENGTH

func _period(action: String) -> float:
	return MOVE_PERIOD if action == "move" else IDLE_PERIOD

func _is_loop(action: String) -> bool:
	return LOOP_ACTIONS.has(action)

## 图现在是不是左右翻着(朝左, 或者配置里 flip 过)
func is_flipped() -> bool:
	return (_facing < 0) != bool(spec.get("flip", false))

## 配置的 offset 换到 Visual 里(朝左 / 翻过的图 x 反过来)
func _offset() -> Vector2:
	var at: Vector2 = spec.get("offset", Vector2.ZERO)
	return Vector2(-at.x, at.y) if is_flipped() else at

## 图的挪动: 悬空的高度(现在是多少见 lift_now, 任务 76)+ 配置的 offset
func _place() -> void:
	if mirror != null:
		mirror.position = Vector2(0.0, -_lift) + _offset()

## 现在画面该不该在地上(任务 76): 倒地 / 死亡的动作里, 或者被挑飞在半空翻滚着(受击的动作 + 实体不在地上)。别的时候悬回配置的高度
func _wants_ground() -> bool:
	if _current == &"down" or _current == &"dead":
		return true
	return _current == &"hurt" and owner_entity != null and owner_entity.is_airborne()

## 画面悬多高往前挪一步(任务 76): 要去的那一头换了(悬着 <-> 地上)就从现在这个数重新起头, 在 DROP_TIME / RISE_TIME 里挪到头——先快后慢(同倒地的角度:
## 1 - (1 - t)^2), 到头了记成正好那一个数。半路换了主意的不跳: 从停下的地方接着挪。顿帧 / 冰冻的时候 step 不进来, 钟跟着停
func _tick_lift(delta: float) -> void:
	var grounded := _wants_ground()
	if grounded != _lift_grounded:
		_lift_grounded = grounded
		_lift_from = _lift
		_lift_time = 0.0
		_lift_total = DROP_TIME if grounded else RISE_TIME
	var want := 0.0 if grounded else float(spec.get("lift", 0.0))   # 画面要悬多高: 配置的 lift(写了 bounds 的框不跟着悬是框的事, 见 hover_height)
	if _lift == want:
		return
	_lift_time = minf(_lift_time + delta, _lift_total)
	if _lift_time >= _lift_total:
		_lift = want
	else:
		var t := _lift_time / _lift_total
		_lift = lerpf(_lift_from, want, 1.0 - (1.0 - t) * (1.0 - t))

func _fall_angle() -> float:
	return FALL_ANGLE_PLANT if str(spec.get("motion", "ground")) == "plant" else FALL_ANGLE

## 按现在的动作和进度摆姿势(见文件头的 motion)
func _apply() -> void:
	if pose == null or not is_instance_valid(pose):
		return
	var p := progress()
	var motion := str(spec.get("motion", "ground"))
	var pos := Vector2.ZERO
	var rot := 0.0
	var sx := 1.0
	var sy := 1.0
	var wave := sin(TAU * p)        # 循环的: 一圈里的相位
	var bump := sin(PI * p)         # 播一遍的: 起手 0 -> 中间 1 -> 收招 0
	match _current:
		&"hurt":
			pos.x = -RECOIL * (1.0 - p)
			rot = -deg_to_rad(RECOIL_LEAN) * (1.0 - p)
		&"down", &"dead":
			rot = -deg_to_rad(_fall_angle()) * (1.0 - (1.0 - p) * (1.0 - p))   # 越倒越慢, 最后一顿
		&"get_up":
			rot = -deg_to_rad(_fall_angle()) * (1.0 - p) * (1.0 - p)
		&"cast":
			# 读条(任务 70): 站着不动, 往后仰着蓄力(和出招的前倾反过来), 身子压低一点; 读条时间走完仰到头
			rot = -deg_to_rad(CAST_LEAN) * p
			sx = 1.0 + SQUASH * 0.8 * p
			sy = 1.0 - SQUASH * 0.6 * p
		&"move":
			match motion:
				"fly":
					pos.y = -BOB_IDLE * 1.8 * wave
					rot = deg_to_rad(TILT_MOVE + TILT_MOVE * 0.8 * wave)
				"plant":
					pos.y = -3.0 * absf(wave)
					pos.x = 2.0 * wave
					rot = deg_to_rad(SWAY_MOVE) * wave
				_:
					pos.y = -_hop * absf(wave)
					var landed := 1.0 - absf(wave)   # 落地的那一下压扁、跳起来的时候拉长
					sy = 1.0 - SQUASH * landed
					sx = 1.0 + SQUASH * 0.8 * landed
					rot = deg_to_rad(LEAN_MOVE)
		&"idle", &"jump", &"fall", &"dash":
			match motion:
				"fly":
					pos.y = -BOB_IDLE * wave
					rot = deg_to_rad(LEAN_IDLE) * cos(TAU * p)
				"plant":
					rot = deg_to_rad(LEAN_IDLE) * wave
					sy = 1.0 + BREATH * wave
				_:
					sy = 1.0 + BREATH * wave
					sx = 1.0 - BREATH * 0.667 * wave
		_:
			# 一招: 往前一扑。plant 是先往后甩、再往前抽
			if motion == "plant":
				if p < WHIP_WINDUP:
					rot = -deg_to_rad(WHIP_BACK) * sin(PI * p / WHIP_WINDUP)
				else:
					rot = deg_to_rad(LUNGE_LEAN_PLANT) * sin(PI * (p - WHIP_WINDUP) / (1.0 - WHIP_WINDUP))
				pos.x = _lunge * 0.3 * bump
			else:
				pos.x = _lunge * (1.4 if motion == "fly" else 1.0) * bump
				rot = deg_to_rad(LUNGE_LEAN_FLY if motion == "fly" else LUNGE_LEAN) * bump
				if motion == "ground":
					sx = 1.0 + SQUASH * 0.8 * bump
					sy = 1.0 - SQUASH * 0.6 * bump
	# 图是绕着底边的中点转的: 转开之后靠前的那只底角会沉到地面以下, 把它抬回地面上。悬空的先拿自己悬着的那一截垫着, 垫不够的才抬——
	# 掉到地上之后(任务 76, lift_now 到了 0)同别的怪一样, 躺平了底角也在地面上
	if motion == "fly":
		pos.y -= maxf(0.0, _half_width * absf(sin(rot)) - _lift)
	else:
		pos.y -= _half_width * absf(sin(rot))
	pose.position = pos
	pose.rotation = rot
	pose.scale = Vector2(sx, sy)
	_place()   # 悬空的高度(任务 76): 每一步都摆一遍, 动作播完了、只剩画面在挪的时候也跟着

func _animation_name() -> StringName:
	return _current
