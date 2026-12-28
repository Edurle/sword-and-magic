class_name CameraRig
extends Camera2D
## 镜头(任务 120: 大角色 + 动态镜头): 推拉 + 跟着人物(死区) + 画面不出所在的房间 / 街区 + 特写。挂在 Game 下面(Game.camera),
## 城镇(PlaceMap)和地牢(Dungeon)共用同一个。规则都在这里; 那两个每帧只报三件事(调下面的函数):
##   set_frame   画面不能出去的范围(房间占的几屏 / 街区那一屏)
##   follow      人物的脚底(和离地高度): 镜头跟着他, 隔着一块死区
##   set_mode    现在是哪一种局面(下面几档)，是否因敌人暂时退远而降档
## 换房间 / 换街区: focus_on(不滑动)或者 cross_door(门内短转场)。视差层问 layer_offset / layer_scale(Arena 画背景的时候用)。
##
## 推拉(按局面分档; 人物占画面高度多少 = 40% x 放大倍数, GameData.CHAR_TALL 是 40% 时的 288):
##   EXPLORE  探索    x1.2  (48%)  城镇里; 地牢里人物跟前没有怪的房间; 进房间头 Dungeon.entry_hold 秒也是这一档(进来的时候稍近, 走近了 / 开打了再拉远)
##   COMBAT   战斗    x1.0  (40%)  有怪在人物跟前(进入 ENGAGE_RANGE，退到 RELEASE_RANGE 才移出计数)
##   SWARM    围攻    x0.9  (36%)  跟前 >= SWARM_AT 只; 少到 SWARM_UNTIL 只以下才退回去(缓冲区: 中间的只数不来回推拉)
##   BOSS     Boss 战 x0.85 (34%)  跟前有 Boss
##   一屏的房间里不拉远: 画面不出房间 / 街区, 放大倍数不低于 min_zoom(画面刚好装下它)——一屏的房间横向已经装满, 所以围攻 / Boss 两档
##   只在比一屏大的房间里有(Boss 房固定 3 x 2)。横向长房拉远时下沿紧贴地面，超过房高的部分全部使用上方延伸背景。
##   换档平滑(ZOOM_TIME 秒)，威胁增加立刻拉远。敌人暂时退远时延迟 RELEASE_HOLD 秒再推近，期间折返不重复推拉。
##   怪物被消灭、切换场地、钉住和特写不等。逻辑档位 mode 始终即时更新，延迟只影响画面。
## 命中(kick): 画面沿打击方向推再回弹。横向铺满一屏时借上方的背景余量轻抬，幅度按屏幕像素。
##   不改跟踪点 / 死区 / 倍数。一次未完只让更重的一下接手; 切房清掉, 钉住 / 滑动 / 特写(包括回程)期间不接。
## 特写(盖在档上面, 优先级从高到低):
##   KILL      精英 / Boss 被人物这一边打死的这一下(kill_cam): 慢动作(Engine.time_scale = KILL_SLOW, KILL_HOLD 秒真实时间)+ 推到 x1.3,
##             对着人物和它中间的那一点; 完了慢动作停, 镜头 RETURN_TIME 秒滑回人物身上。慢动作期间的推拉 / 停留都按真实的时间走
##   ULTIMATE  必杀技(closeup, 技能表里 camera: "closeup" 的那一些): 放的时候推到 x1.6(64%), 对着人物, 放完回到档上的倍数
## 钉住(pin / 外面直接改了 zoom——截图脚本、测试要看某个倍数): 推拉和特写都不再动它, 到 unpin 为止。外面直接改的那一种(adopted)
##   还按老规矩来: 画面按 zoom 1 的半屏不出范围(镜头不放大的时候的规矩), 跳起来 / 浮空不往上跟——老的镜头都是这么构的图
##
## 跟法(任务 61 的死区, 这里接过来): focus 是镜头跟着的点; 人物的脚底(算上下面两个偏移)落在以 focus 为原点的死区里时镜头不动,
## 走出了才跟，focus 挪到刚好把他框回死区的边上(follow_target)。地面镜位隔着一小段缓动追向限位内的目标，折返不追旧点。
##   跟随分别计算两轴，不吃震屏、抬镜和视差的位移。换房、瞬移、空死区、钉住、特写时直接对准原目标。
##   死区按 zoom 1 写(Dungeon.dead_zone), 放大的时候按倍数缩小(人物在屏幕上的活动范围不变); 拉远的时候不放大
##   往上看(look_up): 放大的时候跟着的点比脚底高一些(推到 x1.2 时高 LOOK_UP), 人物在画面里偏下、脚下留得出地面; zoom 1 以下没有
##   跳起来 / 浮空: 先用头顶现有的留白。接近上沿时逐渐抬镜，头顶至少留出 HEAD_MARGIN。前排小跳和轻微浮空不推走地面。
##   在人物移动和本帧推拉都完成后再量头顶；回落限速，靠近原位时减速。地面死区、缩放和命中冲击独立。
##   画面最多越过范围的上沿 TOP_BLEED(一个人物高)——跳到最高点(约 300)时贴着后墙头也不出屏幕; 露出来的那一块由场地接着画
##   (Arena: 背景图 / 后墙 / 天空往外延)。只有上方可借用这块余量，地面和两侧始终限位。
##
## 慢动作(击杀特写): Engine.time_scale 让每个物理帧的 delta 变小、帧数不变(4.7.2 量的: 每秒还是 60 帧), 所以 _step(n) 那种按帧数的测试
## 只走了 n x time_scale / 60 秒的游戏时间——测试里默认关着(test_mode), 考它的自己打开。击杀的那一帧 time_scale 是这一帧中途改的:
## 那一帧的 delta 还是按 1 算的, 镜头那一帧不计时(_fresh_kill)。

signal slide_done

## 推拉的几档(按局面)
enum Mode { EXPLORE, COMBAT, SWARM, BOSS }
## 盖在档上面的特写; NONE = 没有特写
enum Override { NONE, KILL, ULTIMATE }

## 每一档的名字(调试绘制写出来用, 下标是 Mode)
const MODE_NAMES := ["explore", "combat", "swarm", "boss"]
## 每一档的放大倍数
const ZOOM := {Mode.EXPLORE: 1.2, Mode.COMBAT: 1.0, Mode.SWARM: 0.9, Mode.BOSS: 0.85}
const ULTIMATE_ZOOM := 1.6
const KILL_ZOOM := 1.3
## 换档推拉用多久 / 击杀特写完了滑回人物身上用多久(秒)
const ZOOM_TIME := 0.4
const RETURN_TIME := 0.35
## 画面可以越过范围上沿多少(一个人物高: 跳起来的时候头不出屏幕)
const TOP_BLEED := GameData.CHAR_TALL
## 推到最大(探索那一档)时跟着的点比脚底高多少
const LOOK_UP := 96.0
## 头顶的安全距离、镜头开始柔和抬升的过渡带半宽（世界像素）
const HEAD_MARGIN := 24.0
const AIR_BLEND := 96.0
## 回落速度上限（像素 / 秒）及收尾减速度（像素 / 秒²），落地时不硬切回原位
const AIR_RETURN_SPEED := 840.0
const AIR_BRAKE := 6800.0
## 怪离人物多近(脚底之间的距离)算"在跟前": 进了战斗 / 围攻 / Boss 那几档
const ENGAGE_RANGE := 520.0
## 进出战斗分用两条边界。贴着怪物的索敌距离来回走时，不反复触发 1.2 ↔ 1.0 的推拉。
const RELEASE_RANGE := 648.0
const RELEASE_HOLD := 0.65
## 地面跟随的临界阻尼频率(1/秒)。横向约 0.2 秒跟完一个台阶的 98%，纵向更紧。最大滞后按屏幕像素。
const PAN_RATE := Vector2(30.0, 38.0)
const PAN_LIMIT := Vector2(84.0, 32.0)
const FOOT_MARGIN := 16.0
## 一步跨过这么远视作传送，直接重新构图。
const WARP_STEP := 240.0
## 围攻: 跟前的怪到了这么多只进这一档, 少到这么多只以下才退出去
const SWARM_AT := 6
const SWARM_UNTIL := 4
## 击杀特写: 慢动作放多慢、停多久(真实时间), 对着人物和它中间的那一点、离人物最远多远(人物一定还在画面里)
const KILL_SLOW := 0.3
const KILL_HOLD := 0.45
const KILL_REACH := 380.0
## 一屏
const UNIT := DungeonLayout.UNIT
## 排在地牢 / 城镇的后面: 它们每帧报完范围和人物的位置, 镜头这一帧才落位(不然慢一帧)
const PRIORITY := 100

## 画面不能出去的范围(世界坐标; 房间占的几屏 / 街区那一屏)。空 = 不夹
var frame := Rect2()
## 跟着的点(没夹在范围内的镜头中心)。人物在死区里走它不动, 走出了才追(见 follow); 进房间 / 换街区之后对到落点(focus_on)
var focus := Vector2.ZERO
## 现在是哪一档(见文件头)
var mode := Mode.EXPLORE
## 整套测试和整套截图把它设成 true(tests/run_tests.gd、tests/capture.gd 开头; 游戏里是 false): 每个镜头一建出来就钉在 zoom 1、击杀特写关着——
## 老的断言 / 老的镜头都是按镜头不放大、每帧 1 / 60 秒写的。考镜头的测试、拍推拉的镜头自己解开(unpin / kill_cam = true)
static var test_mode := false
## 精英 / Boss 被打死的时候慢动作 + 推进。默认开着; 测试里关着(见 test_mode), 考它的自己打开
var kill_cam := true
## 钉在某个倍数上了(pin / 外面直接改了 zoom): 推拉和特写都不动它, 到 unpin 为止。_pinned_zoom 是钉在几倍
var pinned := false
## 是外面直接改的 zoom(截图脚本), 不是 pin: 画面按 zoom 1 的半屏夹(见文件头)
var adopted := false
var _pinned_zoom := 1.0
## 最近一次 follow 报上来的那个点(脚底往上look_up): 特写对着人物的时候看它, 不隔着死区
var _tracked := Vector2.ZERO
## 正在两块场地之间滑(换房间 / 换街区): 这期间位置由滑动管, 镜头只管推拉
var sliding := false

## 现在的放大倍数 / 从几推到几、推到第几分了(1 = 推完)
var _zoom := 1.0
var _zoom_from := 1.0
var _zoom_to := 1.0
var _zoom_t := 1.0
var _override := Override.NONE
## 特写还要停多久: 击杀特写按物理帧数(慢动作的时候帧率不变, 帧数就是真实时间), 必杀技按游戏时间的秒
var _hold := 0.0
var _fresh_kill := false
## 击杀特写对着的那一点
var _aim := Vector2.ZERO
## 地面跟随在场地报位置时更新；跳起时要用角色本帧的高度，等到镜头自己的物理帧再取。
var _air := 0.0
var _subject: Player
var _zone := Rect2()
## 理想中心单独由 focus 给出，地面镜位不含空中抬升与命中偏移。
var _ground := Vector2.INF
var _pan_speed := Vector2.ZERO
var _feet := Vector2.INF
var _release_left := 0.0
var _slide: Tween = null
var _veil: ColorRect
## 击杀特写完了滑回人物身上: 从哪儿滑、滑到第几分了
var _returning := false
var _return_from := Vector2.ZERO
var _return_t := 1.0
## 命中的有向振幅(逻辑屏幕像素)、时长(秒)、下一帧走到哪儿(0 到 1)
var _kick_pixels := 0.0
var _kick_duration := 0.0
var _kick_t := 1.0

func _init() -> void:
	process_physics_priority = PRIORITY

func _ready() -> void:
	# 上一个主场景是在击杀特写里没的也把时间流速摆正(_exit_tree 会收, 这里再保一道)
	Engine.time_scale = 1.0
	if test_mode:
		kill_cam = false
		pin(1.0)

## 这个主场景没了: 慢动作不能留给别人
func _exit_tree() -> void:
	_clear_kick()
	if _override == Override.KILL:
		Engine.time_scale = 1.0
	_override = Override.NONE

func _physics_process(scaled: float) -> void:
	_adopt_external()
	if sliding and _veil != null and _veil.visible:
		return
	_tick(scaled)
	if sliding:
		return
	if _returning:
		_return_t = minf(_return_t + scaled / RETURN_TIME, 1.0)
		var k := 1.0 - (1.0 - _return_t) * (1.0 - _return_t)
		global_position = _return_from.lerp(target_center(), k)
		_returning = _return_t < 1.0
		return
	global_position = _lifted(_ground) if _ground.is_finite() and _override == Override.NONE else target_center()
	_tick_kick(scaled)

## 沿命中方向推一下(正数向右), 取最重的一击, 群攻 / 连续命中不累加、不反复重置。
func kick(direction: float, pixels: float, seconds: float) -> void:
	if pinned or sliding or _returning or _override != Override.NONE:
		return
	if direction == 0.0 or pixels <= 0.0 or seconds <= 0.0:
		return
	if _kick_t < 1.0 and pixels <= absf(_kick_pixels):
		return
	_kick_pixels = signf(direction) * pixels
	_kick_duration = seconds
	_kick_t = 0.0

func _tick_kick(scaled: float) -> void:
	if _kick_pixels == 0.0:
		return
	if _kick_t >= 1.0:
		_clear_kick()
		return
	var left := 1.0 - _kick_t
	var dx := _kick_pixels * cos(TAU * _kick_t) * left * left / zoom.x
	# Camera2D.offset 会越过相机限位。窄房间复用跳跃时向上延伸的墙面，绝不越过地面下沿。
	if frame.size.x <= view_half().x * 2.0:
		var lift := roundf(absf(_kick_pixels) * 0.7 * left * left / zoom.y)
		offset = Vector2(0, -clampf(lift, 0.0, maxf(0.0, TOP_BLEED - roundf(_air))))
	else:
		var center := clamp_center(frame, global_position + Vector2(dx, 0.0), view_half())
		offset = Vector2(center.x - global_position.x, 0.0)
	_kick_t += scaled / _kick_duration

func _clear_kick() -> void:
	_kick_pixels = 0.0
	_kick_t = 1.0
	offset = Vector2.ZERO

# ---------------------------------------------------------------- 报上来的三件事
## 画面不能出去的范围(换房间 / 换街区的时候调; 每帧调也行, 没变就什么都不做)。放大倍数按新范围重新算(一屏的房间不拉远)
func set_frame(p_frame: Rect2) -> void:
	if p_frame == frame:
		return
	_clear_kick()
	_subject = null
	_reset_pan()
	_air = 0.0
	frame = p_frame
	_retarget()

## 地面跟随保持原来的死区，离地不改变 focus。镜头在人物之后更新，届时再看实际脚点和离地高度。
func follow(zone: Rect2, player: Player) -> void:
	if _override == Override.KILL:
		return
	_subject = player
	_zone = zone.abs()
	_track(player.global_position)

## 训练场保持原先的水平构图。只给跳跃和滞空预留头顶空间。
func watch_air(player: Player) -> void:
	if _override != Override.KILL:
		_subject = player
		_zone = Rect2()

func _track(feet: Vector2) -> void:
	var k := maxf(_zoom, 1.0)
	_tracked = feet - Vector2(0.0, look_up())
	focus = follow_target(focus, _tracked, Rect2(_zone.position / k, _zone.size / k))

func _reset_pan() -> void:
	_ground = Vector2.INF
	_feet = Vector2.INF
	_pan_speed = Vector2.ZERO

## 地牢先报坐标，人物可能在后面才走完这帧。按最新脚点收紧死区，不能把转身、击退或镜头震动当作前进意图。
func _tick_ground(real: float, zooming: bool) -> void:
	if pinned or sliding or _returning or _override != Override.NONE or not is_instance_valid(_subject) or _zone.size == Vector2.ZERO:
		_reset_pan()
		return
	var feet := _subject.global_position
	var step := feet - _feet
	_feet = feet
	var snap := not _ground.is_finite() or step.length_squared() > WARP_STEP * WARP_STEP
	if not snap:
		# 折返时从当前镜位重算这一轴最近的死区边，避免追向转身前的旧点。
		for axis in 2:
			if step[axis] * _pan_speed[axis] < 0.0:
				focus[axis] = _ground[axis]
	_track(feet)
	var half := _clamp_half()
	var goal := _ground_center(focus)
	if snap:
		_ground = goal
		_pan_speed = Vector2.ZERO
		return
	for axis in 2:
		if zooming and is_zero_approx(step[axis]) and is_zero_approx(_pan_speed[axis]):
			# 静止时的构图变化已由缩放曲线平滑，避免推拉结束后再滑一段。
			_ground[axis] = goal[axis]
		else:
			_pan_axis(axis, goal[axis], real)
	# 冲刺或击飞也不能把人甩出屏幕。只压缩追镜滞后，不改死区、可走区域或人物大小。
	var limit := PAN_LIMIT / zoom
	_ground = _ground.clamp(goal - limit, goal + limit)
	var bottom := minf(goal.y, feet.y + FOOT_MARGIN - half.y)
	var top := maxf(goal.y, feet.y - GameData.CHAR_TALL - HEAD_MARGIN + half.y)
	_ground.y = clampf(_ground.y, bottom, top)
	_ground = _ground_center(_ground)

## 临界阻尼的解析步进，速度独立于物理帧率。目标回到镜位或反超时就停，不从另一边弹回来。
func _pan_axis(axis: int, goal: float, dt: float) -> void:
	var gap := goal - _ground[axis]
	var rate := PAN_RATE[axis]
	var speed := _pan_speed[axis] if _pan_speed[axis] * gap > 0.0 else 0.0
	var factor := exp(-rate * dt)
	var c := speed - gap * rate
	var left := (gap - c * dt) * factor
	if absf(left) < 0.08 or left * gap <= 0.0:
		_ground[axis] = goal
		_pan_speed[axis] = 0.0
	else:
		_ground[axis] = goal - left
		_pan_speed[axis] = (speed - rate * c * dt) * factor

## 头顶够宽时镜头静止。用一段抛物线连接水平段和必须跟随的斜线，两端斜率连续。
## 后排的过渡带不能比剩余留白宽，否则站着也会抬镜。最高只用已绘制的上沿余量。
static func air_lift(height: float, headroom: float) -> float:
	var free_space := headroom - HEAD_MARGIN
	var band := clampf(free_space, 0.0, AIR_BLEND)
	var excess := maxf(0.0, height) - free_space
	if absf(excess) < band:
		excess = (excess + band) * (excess + band) / (4.0 * band)
	return clampf(excess, 0.0, TOP_BLEED)

func _tick_air(real: float) -> void:
	if adopted:
		_air = 0.0
		return
	var target := 0.0
	if is_instance_valid(_subject):
		# 用不含上次抬升和打击震动的上沿，否则镜头会反复追自己的位移。
		var base := _ground if _ground.is_finite() else _ground_center(_target_point())
		var top := base.y - view_half().y
		var headroom := _subject.global_position.y - GameData.CHAR_TALL - top
		if _subject.arena != null and _subject.arena.training:
			# 顶栏下沿在 100。离地渐进让出空间，落地时仍回到原来的固定镜位。
			var extra := maxf(0.0, 122.0 / _zoom - HEAD_MARGIN)
			headroom = maxf(HEAD_MARGIN, headroom - minf(extra, _subject.height * 0.5))
		target = air_lift(_subject.height, headroom)
	if target >= _air:
		_air = target
	else:
		# 按剩余距离计算能刹住的速度。急坠时不追着脚点猛拉，连跳也从当前镜位接上。
		var speed := minf(AIR_RETURN_SPEED, sqrt(2.0 * AIR_BRAKE * (_air - target)))
		_air = move_toward(_air, target, speed * real)

## 把镜头钉在 z 倍上(截图 / 测试要看某个倍数): 推拉和特写都不再动它, 到 unpin 为止
func pin(z: float) -> void:
	_clear_kick()
	_reset_pan()
	_release_left = 0.0
	if _override != Override.NONE:
		_end_override()
	pinned = true
	adopted = false
	_pinned_zoom = z
	_zoom = z
	_zoom_to = z
	_zoom_t = 1.0
	zoom = Vector2(z, z)

## 不钉了: 回到档上的倍数(推过去)
func unpin() -> void:
	pinned = false
	adopted = false
	_retarget()

## 换一档(见文件头): 档没变就什么都不做——人物走动、怪一只一只地进出跟前都不推拉, 换档了才推
func set_mode(p_mode: int, retreated := false) -> void:
	if p_mode == mode:
		return
	mode = p_mode
	if retreated and not pinned and _override == Override.NONE and _wanted() > _zoom_to:
		_release_left = RELEASE_HOLD
		return
	_retarget()

## 立刻对准 pos(不滑动), 跟着的点也挪过去: 进房间 / 换街区 / 重新生成的时候用。正滑着的滑动 / 滑回人物的那一段都收掉
func focus_on(pos: Vector2) -> void:
	_clear_kick()
	_reset_pan()
	if _release_left > 0.0:
		_retarget()
	_cancel_slide()
	_returning = false
	_air = 0.0
	_subject = null
	_aim = pos
	_tracked = pos
	focus = pos
	global_position = target_center()

## 场景和街区切换只在全遮住时换镜位。幕布在世界最上层，HUD 仍然可见。
## 完全沿用门的输入锁时间，短于一帧或被重开打断也不留遮罩。
func cross_door(foot: Vector2, zone: Rect2, time: float) -> void:
	_clear_kick()
	_cancel_slide()
	if _override != Override.NONE:
		_end_override()
		_hold = 0.0
		_fresh_kill = false
	_returning = false
	if time <= 0.0:
		_land(foot, zone)
		return
	if _veil == null:
		_veil = ColorRect.new()
		_veil.color = Color("161622")
		_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_veil.z_as_relative = false
		_veil.z_index = RenderingServer.CANVAS_ITEM_Z_MAX
		_veil.position = -UNIT
		_veil.size = UNIT * 2.0
		add_child(_veil)
	_veil.modulate.a = 0.0
	_veil.show()
	sliding = true
	_slide = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_slide.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_slide.tween_property(_veil, "modulate:a", 1.0, time * 0.36)
	_slide.tween_callback(_land.bind(foot, zone))
	_slide.tween_interval(time * 0.09)
	_slide.tween_property(_veil, "modulate:a", 0.0, time * 0.55)
	_slide.finished.connect(_on_slid)
	await slide_done

## 新房按探索镜位和门内实际脚点构图，避免上一间的围攻广角露出单屏外缘，或解锁后又追一次。
func _land(foot: Vector2, zone: Rect2) -> void:
	_reset_pan()
	set_mode(Mode.EXPLORE)
	_zoom = _wanted()
	_zoom_to = _zoom
	_zoom_t = 1.0
	zoom = Vector2.ONE * _zoom
	_zone = zone.abs()
	focus = foot
	_track(foot)
	global_position = target_center()
	force_update_scroll()

## 同一场景内滑到 target。滑动中 follow 照收(记着跟着的点), 位置由滑动管; 滑完(或者被 focus_on / 下一段滑动收掉)
## 发 slide_done。time <= 0 = 不滑, 直接落位
func slide_to(target: Vector2, time: float) -> void:
	_clear_kick()
	_cancel_slide()
	if time <= 0.0:
		global_position = target
		return
	sliding = true
	_slide = create_tween()
	_slide.finished.connect(_on_slid)
	_slide.tween_property(self, "global_position", target, time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await slide_done

## 按现在的放大倍数和范围, 镜头中心该落在哪儿(跟着的点夹在范围内; 击杀特写对着它那一点)
func target_center() -> Vector2:
	return _lifted(_ground_center(_target_point()))

## 长房拉远后，视口高度可能超过场地。地面下方没有绘制内容，多出来的部分只能向上借。
func _ground_center(pos: Vector2) -> Vector2:
	var half := _clamp_half()
	var center := clamp_center(frame, pos, half)
	if not pinned and frame != Rect2():
		center.y = minf(center.y, frame.end.y - half.y)
	return center

func _lifted(center: Vector2) -> Vector2:
	var half := _clamp_half()
	# 跳起来 / 浮空: 再往上跟 _air, 最多越过范围的上沿 TOP_BLEED。跟的量取整到整像素: 受击击飞的头一帧离地只有 0.01 像素那种, 镜头不动
	# (差一点点的小数位置会让抗锯齿的线变一个灰阶)
	if _air > 0.0 and frame != Rect2():
		center.y = clampf(center.y - roundf(_air), frame.position.y + half.y - TOP_BLEED, frame.end.y - half.y)
	return center

## 镜头对着的那一点: 平时是跟着的点(隔着死区); 击杀特写对着挨打的那一点(比脚底高 look_up); 必杀技特写直接对着人物——推得这么近, 不隔死区
func _target_point() -> Vector2:
	if _override == Override.KILL:
		return _aim - Vector2(0.0, look_up())
	if _override == Override.ULTIMATE:
		return _tracked
	return focus

## 夹镜头中心用的半屏: 按现在的倍数; 外面直接改了倍数的(截图脚本)按 zoom 1 的——老的镜头都是这么构的图(见文件头"钉住")
func _clamp_half() -> Vector2:
	return UNIT * 0.5 if adopted else view_half()

## 镜头这会儿往上跟了多少(整像素; 外面直接改了倍数的不跟, 见 follow): 画面越过范围上沿的就是这一块, 场地往外画这么多(Arena._visible_rect_local)
func applied_lift() -> float:
	if adopted:
		return 0.0
	var extra := maxf(0.0, view_half().y * 2.0 - frame.size.y) if not pinned and frame != Rect2() else 0.0
	return minf(TOP_BLEED, extra + roundf(_air) - offset.y)

## 现在画面的一半有多大(世界坐标)
func view_half() -> Vector2:
	return UNIT * 0.5 / zoom

## 现在画面盖住的哪一块(世界坐标)
func view_rect() -> Rect2:
	return Rect2(global_position + offset - view_half(), view_half() * 2.0)

## 死区现在在世界上的哪一块(以镜头中心为原点; 调试绘制用)
func zone_at(zone: Rect2) -> Rect2:
	var box := zone.abs()
	var k := maxf(_zoom, 1.0)
	return Rect2(global_position + box.position / k, box.size / k)

## 往上看: 跟着的点比脚底高多少(推到 EXPLORE 那一档的倍数时是 LOOK_UP, zoom 1 以下是 0)
func look_up() -> float:
	return LOOK_UP * clampf((_zoom - 1.0) / (float(ZOOM[Mode.EXPLORE]) - 1.0), 0.0, 1.0)

# ---------------------------------------------------------------- 特写
## 必杀技: 推到 ULTIMATE_ZOOM 对着人物, 停 hold 秒(技能放完的时间), 再回到档上的倍数。击杀特写正在进行的时候不抢它
func closeup(hold: float) -> void:
	if _override == Override.KILL:
		return
	_clear_kick()
	_override = Override.ULTIMATE
	_hold = maxf(hold, 0.0)
	_retarget()

## 精英 / Boss 被人物这一边打死了(它在 victim): 慢动作 + 推到 KILL_ZOOM, 对着人物(from 的脚底)和它中间的那一点(离人物最多 KILL_REACH;
## 推近了跟着的点比脚底高 look_up, 人物的头不出画面),
## 停 KILL_HOLD 秒真实时间, 再停慢动作、滑回人物身上。kill_cam 关着 / 已经在击杀特写里 = 什么都不做
func kill_shot(from: Vector2, victim: Vector2) -> void:
	if not kill_cam or _override == Override.KILL:
		return
	_clear_kick()
	_override = Override.KILL
	_aim = from + ((victim - from) * 0.5).limit_length(KILL_REACH)
	_cancel_slide()
	_returning = false
	_subject = null
	Engine.time_scale = KILL_SLOW
	_hold = KILL_HOLD * float(Engine.physics_ticks_per_second)
	_fresh_kill = true
	_retarget()

## 特写停了: 慢动作停, 镜头滑回人物身上, 放大倍数回到档上的
func _end_override() -> void:
	_override = Override.NONE
	if Engine.time_scale != 1.0:
		Engine.time_scale = 1.0
		_returning = true
		_return_from = global_position
		_return_t = 0.0
	_retarget()

func _tick(scaled: float) -> void:
	if _fresh_kill:
		_fresh_kill = false
		return
	# 慢动作(击杀特写)的时候每帧的 delta 是缩小了的, 镜头自己的推拉按真实的时间走(换算回去); 停留按帧数数
	var real := scaled / KILL_SLOW if _override == Override.KILL else scaled
	if _release_left > 0.0:
		_release_left = maxf(0.0, _release_left - real)
		if _release_left <= 0.0:
			_retarget()
	var zooming := _zoom != _zoom_to
	if zooming:
		_zoom_t = minf(_zoom_t + real / ZOOM_TIME, 1.0)
		_zoom = lerpf(_zoom_from, _zoom_to, smoothstep(0.0, 1.0, _zoom_t))
		zoom = Vector2(_zoom, _zoom)
	_tick_ground(real, zooming)
	_tick_air(real)
	if _hold > 0.0:
		_hold -= 1.0 if _override == Override.KILL else scaled
		if _hold <= 0.0:
			_end_override()

## 现在该推到几: 特写优先, 不然是档上的倍数, 一屏的房间不拉远(min_zoom)
func _wanted() -> float:
	match _override:
		Override.ULTIMATE:
			return ULTIMATE_ZOOM
		Override.KILL:
			return KILL_ZOOM
	if pinned:
		return _pinned_zoom
	return maxf(float(ZOOM[mode]), min_zoom(frame))

## 换了档 / 换了范围: 从现在的倍数推到该推的(钉着的时候该推的还是钉着的那个倍数)
func _retarget() -> void:
	_release_left = 0.0
	var wanted := _wanted()
	if _zoom_to == wanted:
		return
	_zoom_to = wanted
	_zoom_from = _zoom
	_zoom_t = 0.0 if _zoom != _zoom_to else 1.0

## 外面直接改了 zoom(截图脚本): 跟着用它, 不抢回来(钉在这个倍数上; 画面按老规矩夹, 见 adopted)
func _adopt_external() -> void:
	if is_equal_approx(zoom.x, _zoom) and is_equal_approx(zoom.y, _zoom):
		return
	pin((zoom.x + zoom.y) * 0.5)
	adopted = true

func _on_slid() -> void:
	if _veil != null:
		_veil.hide()
	sliding = false
	slide_done.emit()

## 收掉正滑着的那一段(等它的人照样往下走)
func _cancel_slide() -> void:
	if sliding and _slide != null and _slide.is_valid():
		_slide.kill()
		_on_slid()
	sliding = false

# ---------------------------------------------------------------- 算式(不依赖场景)
## 死区的跟法(任务 61): focus 是镜头现在跟着的点, 人物的脚底在 pos。脚底相对 focus 只待在 zone 这一块里——
## 人物还在里面 focus 不动; 走出了哪一边, focus 就沿着那一边挪到刚好把他框回边上(另一边不动)。zone 是空的 = 一步不差地跟着(pos)
static func follow_target(p_focus: Vector2, pos: Vector2, zone: Rect2) -> Vector2:
	var box := zone.abs()   # 宽 / 高写成了负的 = 同一块, 从对面那个角读
	var off := pos - p_focus   # 人物的脚底相对镜头中心
	var caught := Vector2(clampf(off.x, box.position.x, box.end.x), clampf(off.y, box.position.y, box.end.y))
	return p_focus + (off - caught)   # 还在死区里的时候差是 0, focus 原样不动

## 镜头中心该对准的位置: aim(跟着的点 / 特写对着的那一点)夹在范围 frame 里——一屏的画面(half 是它的一半)不出 frame。
## frame 某一边不到一屏时, 那一边就取正中。frame 是空的 = 不夹
static func clamp_center(p_frame: Rect2, aim: Vector2, half: Vector2) -> Vector2:
	if p_frame == Rect2():
		return aim
	var low := p_frame.position + half
	var high := p_frame.end - half
	return Vector2(
		clampf(aim.x, low.x, high.x) if high.x > low.x else p_frame.get_center().x,
		clampf(aim.y, low.y, high.y) if high.y > low.y else p_frame.get_center().y)

## 画面刚好装下 frame 的放大倍数(再小就出范围了): 横向要装得下宽度, 竖向要装得下高度加上上沿能越出去的那一块(TOP_BLEED)。
## 一屏的范围是 1(横向刚好装满); frame 是空的 = 不限
static func min_zoom(p_frame: Rect2) -> float:
	if p_frame == Rect2():
		return 0.0
	return maxf(UNIT.x / p_frame.size.x, UNIT.y / (p_frame.size.y + TOP_BLEED))

## 现在该是哪一档: 跟前有 Boss 是 Boss 战; 怪到了 SWARM_AT 只是围攻, 已经在围攻里的少到 SWARM_UNTIL 只以下才退出去(缓冲区);
## 有怪是战斗; 没有是探索。current 是现在的档(缓冲区只认它)
static func mode_of(boss: bool, near: int, current: int) -> int:
	if boss:
		return Mode.BOSS
	if near >= SWARM_AT or (current == Mode.SWARM and near >= SWARM_UNTIL):
		return Mode.SWARM
	return Mode.COMBAT if near > 0 else Mode.EXPLORE

## 视差: depth 这一层(0 = 钉在屏幕上, 1 = 钉在世界里)在镜头中心从 anchor 挪开之后该挪多少(世界坐标, 和镜头挪的方向相反)
static func layer_offset(depth: float, cam: Vector2, anchor: Vector2) -> Vector2:
	return (anchor - cam) * (1.0 - depth)

## 视差: 镜头放大 z 倍的时候这一层在世界里画成多大(1 = 原样)——远的东西跟着放大的少: 屏幕上放大成 1 + (z - 1) x depth 倍
static func layer_scale(depth: float, z: float) -> float:
	return (1.0 + (z - 1.0) * depth) / maxf(z, 0.01)

## 视差层画之前先换算成"层自己的坐标"里该盖住的范围: 层按 off 挪、绕 anchor 放大 s 之后, 要正好盖住 view(世界坐标)——
## 返回没挪没放大的时候的范围(Arena 拿它定画到哪儿; 天空 / 远山铺满它, 背景图一层一层地重复到它)
static func layer_cover(view: Rect2, off: Vector2, s: float, anchor: Vector2) -> Rect2:
	var a := anchor + (view.position - anchor - off) / s
	var b := anchor + (view.end - anchor - off) / s
	return Rect2(a, b - a)
