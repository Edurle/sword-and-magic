class_name SoundPlayer
extends Node
## 声音(任务 44): 背景音乐 / 音效 / 配音。autoload(名字 Sound, 见 project.godot 的 [autoload]), 游戏一开局就在场景树里。
## 配置: 默认的背景音乐和按事件名的音效在 data/audio.json(AudioDB), 配音在 data/voices.json(VoiceDB), 别的表里也能自己写一段
## (城镇 / 地牢的 bgm, 技能 / 普攻的段 / 怪物一招 / 道具 / 奇遇房事件 / 陷阱的 sound); 三条总线的音量在 Settings([volume]), 选项窗口里拖。
##
##   背景音乐  play_music(一段 music): 和现在放的是同一首(按它的全部文件认)就不动、不从头放; 换的时候旧的淡出、新的淡进来(fade 秒)。
##             一律循环。stop_music() 淡出后停
##   音效      play(事件名)/ play_sound(一段 sound): 每次从文件里随机挑一个, 播放的速度(pitch)在配的范围里随机; 同一个文件两次之间至少隔 gap 秒;
##             给了位置(at)的按离镜头中心多远变轻(HEAR_RANGE 以外听不见)。没配的事件名不放(返回 false)
##   配音      voice(台词 id): 按人物的职业 / 现在的语言找那句(VoiceDB), 走 Voice 总线, 不变调
## 每个声音一个 AudioStreamPlayer: 放完回收, 同时最多 MAX_VOICES 个(都在响的时候抢最早响的那个)。
## 用自己的随机数(挑文件 / 播放的速度), 不动全局的种子。谁在什么时候放见 main.gd(打斗 / 动作 / 界面)和 Game(背景音乐)

## 同时最多几个音效 / 配音
const MAX_VOICES := 24
## 离镜头中心多远(像素)就听不见了: 有位置的声音在这段距离里按远近变轻。差不多一屏宽
const HEAR_RANGE := 960.0
## 淡出 / 淡进拉开的分贝(40 dB = 听不见了)
const FADE_RANGE := 40.0

## 背景音乐的两个播放器: 轮流放(换曲子的时候一个淡出、一个淡进)
var _music: Array[AudioStreamPlayer] = []
## 现在放着的那个(正在淡进 / 已经放着; null = 没在放)和正在淡出去的那个(前一首, 淡完停)
var _now: AudioStreamPlayer = null
var _was: AudioStreamPlayer = null
## 现在放的这一段的全部文件(按它认"还是同一首": 换地点 / 换房间的时候曲子没变就不从头放)
var _files: Array = []
## 交叉淡化: 一共几秒、走到第几秒(>= 一共的 = 完了)、新的那首的音量、旧的那首开始淡出时的音量
var _fade_time := 0.0
var _fade_t := 0.0
var _target_db := 0.0
var _leaving_db := 0.0

var _voices: Array[AudioStreamPlayer] = []
## 一个音频文件上一次是什么时候放的(秒, Time.get_ticks_msec): 同一个声音两次之间至少隔 gap 秒
var _last: Dictionary = {}
## 听的人在哪(世界坐标 = 镜头看着的那一点); INF = 还没有镜头
var _hearing := Vector2.INF
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	# 三条总线: 工程里没有就建出来(新建的总线默认不接到任何地方, 要指到 Master 上才响)
	for bus in Settings.BUSES:
		var idx := AudioServer.get_bus_index(bus)
		if idx < 0:
			AudioServer.add_bus()
			idx = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus)
			AudioServer.set_bus_send(idx, "Master")
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "bgm"
		add_child(p)
		_music.append(p)
	apply_volumes()

func _physics_process(delta: float) -> void:
	var cam := get_viewport().get_camera_2d()
	if cam != null:
		_hearing = cam.get_screen_center_position()
	if _fade_t >= _fade_time:
		return
	_fade_t += delta
	var k := clampf(_fade_t / _fade_time, 0.0, 1.0) if _fade_time > 0.0 else 1.0
	if _now != null:
		_now.volume_db = lerpf(_target_db - FADE_RANGE, _target_db, k)
	if _was != null:
		_was.volume_db = lerpf(_leaving_db, _leaving_db - FADE_RANGE, k)
		if k >= 1.0:
			_was.stop()
			_was = null

# ---------------------------------------------------------------- 音量
## 三条总线各自多少响(0 ~ 100)。写在设置里(Settings 的 [volume]), 改了设置之后调它套到总线上
func apply_volumes() -> void:
	for bus in Settings.BUSES:
		set_volume(bus, Settings.volume(bus))

## 一条总线多少响(0 ~ 100): 0 = 静音, 100 = 原来多大就多大, 中间按线性换算成分贝
func set_volume(bus: String, percent: float) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0:
		return
	percent = clampf(percent, 0.0, 100.0)
	AudioServer.set_bus_mute(idx, percent <= 0.0)
	if percent > 0.0:
		AudioServer.set_bus_volume_db(idx, linear_to_db(percent / 100.0))

## 一条总线现在多少响(0 ~ 100; 测试用): 按总线上的分贝换算回来
func volume_of(bus: String) -> float:
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0 or AudioServer.is_bus_mute(idx):
		return 0.0
	return clampf(db_to_linear(AudioServer.get_bus_volume_db(idx)) * 100.0, 0.0, 100.0)

# ---------------------------------------------------------------- 背景音乐
## 换背景音乐。music = 一段 music(AudioDB.parse_music 整理过的; {} = 停)。和现在放的是同一首(全部文件一样)就不动;
## 不然从它的文件里随机挑一个, 旧的 fade 秒淡出、这个 fade 秒淡进来(fade 不写 1 秒)
func play_music(music: Dictionary) -> void:
	var files: Array = music.get("files", [])
	if files.is_empty():
		stop_music()
		return
	if files == _files and _now != null:
		return   # 还是这一首: 不从头放
	var path: String = files[_rng.randi_range(0, files.size() - 1)]
	var stream := AudioDB.stream(path)
	if stream == null:
		stop_music()
		return
	# 背景音乐一律循环(导入的时候没打开的在这里打开)
	if stream is AudioStreamOggVorbis or stream is AudioStreamMP3:
		stream.set("loop", true)
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		if wav.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = wav.data.size() / _bytes_per_frame(wav)
	# 空着的那个播放器放新的(前一首还在淡出、没有空着的就把那个停了拿来用)。上一首 = 还在响的 _now;
	# _now 是空的(停了之后)而淡出还没完的时候, 淡出的那个还记在 _was 里: 新曲子不落在它身上, 它就接着淡完——
	# 以前这里一句 _was = _now 把它抹掉了, 它没人管, 循环着一直在后台响
	var next := _music[1] if _now == _music[0] else _music[0]
	if next == _was:
		_was = null   # 没有空着的: 正在淡出的那个拿来用(它当场停, 淡出断了)
	var leaving := _was
	_was = _now if _now != null and _now.playing else (leaving if leaving != null and leaving.playing else null)
	_leaving_db = _was.volume_db if _was != null else -FADE_RANGE
	_files = files.duplicate()
	_target_db = float(music.get("volume", 0.0))
	_fade_time = maxf(float(music.get("fade", AudioDB.DEFAULT_FADE)), 0.0)
	_fade_t = 0.0
	next.stop()
	next.stream = stream
	next.volume_db = _target_db - FADE_RANGE
	next.play()
	_now = next
	if _fade_time <= 0.0:
		_fade_t = _fade_time
		_now.volume_db = _target_db
		if _was != null:
			_was.stop()
			_was = null

## 停背景音乐: 现在放的这一首淡出(上次换曲子用的那么多秒, 没换过是 1 秒)之后停
func stop_music() -> void:
	if _now == null:
		return
	if _now.playing:
		if _was != null and _was != _now:
			_was.stop()   # 上一首还在淡出: 淡出的位置让给现在这首, 它当场停(它本来就在走)
		_was = _now
		_leaving_db = _now.volume_db
		if _fade_time <= 0.0:
			_fade_time = AudioDB.DEFAULT_FADE
		_fade_t = 0.0
	_now = null
	_files = []

## 现在放的背景音乐是哪个文件(没在放 / 正在淡出是 ""; 测试 / 截图用)
func current_music() -> String:
	if _now == null or _now.stream == null:
		return ""
	return _now.stream.resource_path

## 背景音乐放没放在响(含正在淡入 / 淡出的)
func music_playing() -> bool:
	return (_now != null and _now.playing) or (_was != null and _was.playing)

## WAV 一帧几个字节(立体声 / 16 位各翻一倍): 循环到末尾用
static func _bytes_per_frame(wav: AudioStreamWAV) -> int:
	var bytes := 1
	if wav.format == AudioStreamWAV.FORMAT_16_BITS:
		bytes = 2
	if wav.stereo:
		bytes *= 2
	return maxi(bytes, 1)

# ---------------------------------------------------------------- 音效
## 放事件名这一段音效(data/audio.json 的 sounds; 没配返回 false)。at = 声音从哪儿发出来(世界坐标, 不传 = 不按远近变轻)
func play(id: String, at := Vector2.INF) -> bool:
	var spec := AudioDB.sound(id)
	if spec.is_empty():
		return false
	return play_sound(spec, at)

## 放一段 sound(AudioDB.parse_sound 整理过的: 别的表里自己写的那种)。规则见文件头; 没放成返回 false
func play_sound(spec: Dictionary, at := Vector2.INF) -> bool:
	var files: Array = spec.get("files", [])
	if files.is_empty():
		return false
	var path: String = files[_rng.randi_range(0, files.size() - 1)]
	var now := float(Time.get_ticks_msec()) / 1000.0
	if now - float(_last.get(path, -1000.0)) < float(spec.get("gap", 0.0)):
		return false   # 上一次太近了
	var gain := _attenuation(at)
	if gain <= 0.02:
		return false   # 太远了, 听不见
	var stream := AudioDB.stream(path)
	if stream == null:
		return false
	var p := _grab()
	_last[path] = now
	p.stop()
	p.stream = stream
	p.bus = str(spec.get("bus", "sfx"))
	p.pitch_scale = _rng.randf_range((spec.pitch as Vector2).x, (spec.pitch as Vector2).y)
	p.volume_db = float(spec.get("volume", 0.0)) + linear_to_db(gain)
	p.play()
	return true

## 离听的人多远剩几成(0 ~ 1): 没给位置 / 还没有镜头的是 1
func _attenuation(at: Vector2) -> float:
	if at == Vector2.INF or _hearing == Vector2.INF:
		return 1.0
	return clampf(1.0 - at.distance_to(_hearing) / HEAR_RANGE, 0.0, 1.0)

## 拿一个没在响的播放器; 都在响就新建一个(到了上限抢最早开始响的那个)
func _grab() -> AudioStreamPlayer:
	for p in _voices:
		if not p.playing:
			return p
	if _voices.size() < MAX_VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
		return p
	var oldest := _voices[0]
	_voices.pop_front()
	oldest.stop()
	_voices.append(oldest)
	return oldest

## 正在响的音效 / 配音有几个(测试用)
func voices_busy() -> int:
	var n := 0
	for p in _voices:
		if p.playing:
			n += 1
	return n

# ---------------------------------------------------------------- 配音
## 放一句配音(台词 id 见 VoiceDB 的文件头): class_id = 人物现在的职业(带 @职业 的台词优先), 语言用现在的。
## 没有这句 / 当前语言和退回的语言都没有返回 false
func voice(id: String, class_id := "") -> bool:
	var path := VoiceDB.line(id, class_id, I18n.current())
	if path == "" or voice_busy():
		return false
	var stream := AudioDB.stream(path)
	if stream == null:
		return false
	var p := _grab()
	p.stop()
	p.stream = stream
	p.bus = "voice"
	p.pitch_scale = 1.0
	p.volume_db = VoiceDB.volume()
	p.play()
	return true

## 有没有一句配音还在响: 配音一次只放一句, 上一句没完不放新的(免得挨了两下叠着喊)
func voice_busy() -> bool:
	for p in _voices:
		if p.playing and p.bus == "voice":
			return true
	return false

## 退出去掉停着的几个声音要等音频线程走几步: 真实时间(无头运行里帧跑得飞快, 按帧数等不够——换过几次曲子之后要 100 毫秒上下)
const QUIT_WAIT_MS := 300

## 退出游戏: 先把声音都停了, 等音频线程把停掉的几个收走再退(还在响 / 刚停就退, 退出时会报音频对象泄漏——无头运行也是);
## 鼠标指针也换回引擎默认的(皮肤里的那张图, 见 UiKit.install_skin)。
## 游戏里退出(Game.quit_game / 选人界面关窗口)和测试 / 截图脚本收尾都走这里
static func quit(tree: SceneTree, code := 0) -> void:
	UiKit.drop_cursor()
	await silence(tree)
	tree.quit(code)

## 把声音都停了, 等音频线程收走(QUIT_WAIT_MS 毫秒真实时间)。不退: 测试收尾要把总结留在日志的最后一行
static func silence(tree: SceneTree) -> void:
	var sound := tree.root.get_node_or_null("Sound")
	if sound != null:
		sound.reset()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < QUIT_WAIT_MS:
		await tree.process_frame

## 全停(测试里换场景之前): 音乐 / 音效 / 配音都停, "上一次什么时候放的"也忘掉
func reset() -> void:
	for p in _music:
		p.stop()
	for p in _voices:
		p.stop()
	_now = null
	_was = null
	_files = []
	_fade_t = 0.0
	_last = {}
