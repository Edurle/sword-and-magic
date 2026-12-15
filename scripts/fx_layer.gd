class_name FxLayer
extends Sprite2D
## 画好的那一层(任务 113 第三轮起——形状是生成的图, 动是 Godot 做的): 一张图、或者几帧换着播, 按 SkillFx 给的岁数动。
## 挂在 SkillFx 根节点下面, 根节点每个物理帧叫它一下 tick()。这里只动节点自己的位置 / 缩放 / 旋转 / 颜色 / 换哪一帧;
## 逐像素的(沸腾 / 切片 / 升出来 / 碎掉 / 闪 / 扫光 / 剪影帧)在它挂的 fx_sprite.gdshader 里, 看的是同样的三个数。
## 全是这三个数的函数(活了几秒 / 收尾退到几成 / 离上一次节拍几秒), 不用随机数: --fixed-fps 60 下两遍画出来一样。
##
##   - delay: 这一层几秒之后才出来(炸开的后半程才换烟); 下面说的"几秒"都从它出来的时候数
##   - 出场: 头 appear 秒从 from_scale 长到原大、过了头再回来(overshoot); appear = 0 是一出来就原大。之后每秒再长大 grow 倍
##   - 呼吸: 两个方向各浮多少(breathe_x / breathe_y), breathe_hz 一秒钟几次; drift 是出来之后每秒挪多少像素(烟往上飘)
##   - 抖: shake 像素以内一帧一跳地抖, 抖到 shake_until 秒(0 = 一直抖); 画面自己抖, 原点不动
##   - 换帧, 三种写法(挑一种):
##       holds  每一帧停几个物理帧([2, 3, 3, 4]: 手绘的节奏——停完停在最后一张; loop = true 才回头)
##       steps  一帧一个字: 数字 = 画第几帧(全亮)、a b c … = 画第 0 / 1 / 2 帧(压到四成亮)、- = 不画; 写到头之后都不画(落雷噼啪)
##       fps     frames 按 fps 一张一张换(循环; 一直播的那种), flicker / mirror 是它的老写法
##   - 颜色: fade_in 秒淡进来; fade_out = (从几秒起, 到几秒)淡出去; late = (颜色, 从几秒起, 到几秒)后半程往那个颜色走(火团压成烟色)
##   - 宿主放开之后(k 从 1 退到 0): on_release——不收 / 缩没 / 压扁 / 横着合上 / 淡掉 / 换一段(PLAY: 放开的那一刻起播 release_frames, 按 release_holds
##     的节奏; release_scale 是这一段对原来的倍率——冰柱碎掉的那三格是另出的一张, 大小要对着调)
##   - linger: 一次性的播完了之后还留着的(地上的痕迹)——根节点播完不藏它, 留到 linger 秒

## 放开之后怎么收
const KEEP := 0
const SHRINK := 1
const SQUASH := 2
const CLOSE := 3
const FADE := 4
const PLAY := 5

## 换着播的几帧(都一样大、锚点一样; 不写就是 texture 这一张)
@export var frames: Array = []
@export var fps := 0.0
@export var loop := true
@export var mirror := 0           ## 几帧左右翻一次(0 = 不翻)
@export var holds: Array = []     ## 每一帧停几个物理帧
@export var steps := ""          ## 一帧一个字(数字 / a b c / -; script 是节点自己的名字, 不能用)
@export var delay := 0.0
@export var appear := 0.0
@export var from_scale := 0.0
@export var overshoot := 0.12
@export var grow := 0.0           ## 出场之后每秒长大多少(0.5 = 一秒之后是 1.5 倍)
@export var breathe_x := 0.0
@export var breathe_y := 0.0
@export var breathe_hz := 2.0
@export var drift := Vector2.ZERO
@export var spin := 0.0           ## 度 / 秒
@export var shake := 0.0          ## 抖多少像素
@export var shake_until := 0.0    ## 抖到这几秒(0 = 一直)
@export var flicker := ""
@export var hide_at := 0.0
@export var fade_in := 0.0
@export var fade_out := Vector2.ZERO
@export var late_color := Color(1.0, 1.0, 1.0, 1.0)
@export var late := Vector2.ZERO
@export var on_release := 0
@export var release_frames: Array = []
@export var holds_on_release: Array = []
@export var release_scale := 1.0
@export var linger := false

var _home := Vector2.ZERO         ## 场景里摆的位置 / 角度 / 大小 / 颜色(动的时候在它们的基础上动)
var _rot := 0.0
var _scale0 := Vector2.ONE
var _tint := Color.WHITE
var _flip0 := false
var _breaking := false            ## 放开之后换的那一段开始了
var _break_age := 0.0             ## 从哪一刻开始

func _ready() -> void:
	_home = position
	_rot = rotation
	_scale0 = scale
	_tint = modulate
	_flip0 = flip_h
	if frames.is_empty() and texture != null:
		frames = [texture]
	tick(0.0, 1.0, -1.0)

## 出场的曲线: 先快后慢、过了头再回来一点(overshoot = 最多过头几成), 0 的时候是 0、1 的时候是 1
func _back(x: float) -> float:
	var u := clampf(x, 0.0, 1.0) - 1.0
	var c1 := overshoot * 17.0
	return 1.0 + (c1 + 1.0) * u * u * u + c1 * u * u

## 这一刻该画第几帧、亮几成(0 = 不画): holds / script / fps 三种写法挑一种; frame = 过了几个物理帧, seq = 这一段播了几秒
func _pick(frame: int, seq: float, stops: Array) -> Vector2i:
	if not steps.is_empty():
		if frame < 0 or frame >= steps.length() or steps[frame] == "-":
			return Vector2i(-1, 0)
		var ch := steps[frame]
		if ch >= "0" and ch <= "9":
			return Vector2i(int(ch), 1000)
		return Vector2i(ch.unicode_at(0) - 97, 400)
	if not stops.is_empty():
		# 第 n 张停 stops[n] 个物理帧; 停完的都数过去, 数到最后(比帧数多出来的是"最后一张一直画"); loop 的按全部停的时间回头
		var n := 0
		var at := frame
		if loop and not _breaking:
			var total := 0
			for h: int in stops:
				total += maxi(1, h)
			if total > 0:
				at = frame % total
		while n < stops.size() and at >= int(stops[n]):
			at -= int(stops[n])
			n += 1
		return Vector2i(n, 1000)
	if frames.size() > 1 and fps > 0.0:
		var k := int(floor(seq * fps + 0.001))
		return Vector2i(k % frames.size() if loop else mini(k, frames.size() - 1), 1000)
	return Vector2i(0, 1000)

## 一帧一跳的抖动: 第 frame 帧挪多少(两个 0 ~ 1 的数按帧号算出来, 同一帧永远一样)
static func _jitter(frame: int, salt: float) -> float:
	return fposmod(sin(float(frame) * 12.9898 + salt) * 43758.5453, 1.0)

## 过了这个岁数(秒)、收尾退到几成(1 = 完整)的时候这一层该是什么样。over = 根节点播完了(一次性的): 只有 linger 的那一层接着画
func tick(age: float, k: float, _since_beat: float, over := false) -> void:
	var t := maxf(0.0, age - delay)
	var born := age >= delay
	if on_release == PLAY and k < 1.0:
		if not _breaking:
			_breaking = true
			_break_age = age
	var seq := age - _break_age if _breaking else t
	var s := Vector2.ONE
	if appear > 0.0 and t < appear:
		s = Vector2.ONE * (from_scale + (1.0 - from_scale) * _back(t / appear))
	s *= 1.0 + grow * maxf(0.0, t - appear)
	s.x *= 1.0 + breathe_x * sin(TAU * breathe_hz * t)
	s.y *= 1.0 + breathe_y * sin(TAU * breathe_hz * t + 0.7)
	var a := 1.0
	if fade_in > 0.0:
		a *= clampf(t / fade_in, 0.0, 1.0)
	if fade_out.y > fade_out.x:
		a *= 1.0 - clampf((t - fade_out.x) / (fade_out.y - fade_out.x), 0.0, 1.0)
	var col := _tint
	if late.y > late.x:
		col = _tint.lerp(Color(late_color.r, late_color.g, late_color.b, _tint.a), clampf((t - late.x) / (late.y - late.x), 0.0, 1.0))
	match on_release:
		SHRINK:
			s *= k
		SQUASH:
			s.y *= k
		CLOSE:
			s.x *= k
		FADE:
			a *= k
	# 闪 / 翻面按物理帧数(一秒钟 60 下), 一帧一帧地跳, 不做过渡(+0.25: 第 n 帧的岁数是 n / 60, 浮点乘出来差一点也落在 n 上)
	var frame := int(floor(t * float(Engine.physics_ticks_per_second) + 0.25))
	var show := born
	if flicker != "":
		show = show and frame < flicker.length() and flicker[frame] != "0"
	if hide_at > 0.0 and t >= hide_at:
		show = false
	# 换哪一帧: 放开之后换一段的按那一段的时刻数、那一段的节奏
	var list := frames
	var pick := _pick(frame, seq, holds)
	if _breaking:
		list = release_frames
		pick = _pick(int(floor(seq * float(Engine.physics_ticks_per_second) + 0.25)), seq, holds_on_release)
		s *= release_scale
	show = show and pick.x >= 0 and (not over or linger)
	visible = show
	scale = _scale0 * s
	rotation = _rot + deg_to_rad(spin * t)
	position = _home + drift * maxf(0.0, t - appear)
	if shake > 0.0 and (shake_until <= 0.0 or t < shake_until):
		position += Vector2(_jitter(frame, 1.7) - 0.5, _jitter(frame, 9.1) - 0.5) * 2.0 * shake
	modulate = Color(col.r, col.g, col.b, col.a * a * float(pick.y) / 1000.0)
	flip_h = _flip0
	if list.size() > 1:
		texture = list[clampi(pick.x, 0, list.size() - 1)]
	if mirror > 0:
		flip_h = (frame / mirror) % 2 == 1
