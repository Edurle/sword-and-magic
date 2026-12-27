extends "res://tests/harness.gd"
## 常规跟随按地面位置验每帧，战斗档位用真实房间内的敌人驱动。钉住时保持原有精确构图。

const DT := 1.0 / 60.0
const ZONE := Rect2(-240, -40, 480, 256)

## 地牢报坐标后角色才动，镜头应在同一帧读到最终脚点。
func _walk_frame(cam: CameraRig, p: Player, step: Vector2) -> Vector2:
	var before := cam.global_position
	cam.follow(ZONE, p)
	p.global_position += step
	cam._physics_process(DT)
	return cam.global_position - before

func _test_camera_motion() -> void:
	var main := await _spawn()
	var game := _game(main)
	await game.enter_dungeon(_test_dungeon_def(), _wide_layout())
	await _step(2)
	var d := _dungeon(main)
	var cam := game.camera
	var p := _player(main)
	var origin := d.room.frame().get_center()
	cam.set_mode(CameraRig.Mode.COMBAT)
	cam.unpin()
	p.reset(origin)
	cam.focus_on(origin)
	_walk_frame(cam, p, Vector2.ZERO)
	for i in 24:
		_walk_frame(cam, p, Vector2(10, 0))
	_check(cam.global_position == origin and cam.focus == origin, "MOTION: all 240 pixels inside the dead zone stay still")
	var first := _walk_frame(cam, p, Vector2(10, 0))
	var second := _walk_frame(cam, p, Vector2(10, 0))
	_check(first.x > 0 and first.x < 2 and second.x > first.x and second.x < 5 and cam.focus.x == origin.x + 20,
		"MOTION: late player movement is visible this frame with a gentle start, independent of the hard target")
	for i in 34:
		_walk_frame(cam, p, Vector2(10, 0))
	var lag := cam.focus.x - cam.global_position.x
	var target := cam.focus
	_check(lag > 24 and lag < 40 and is_equal_approx(cam.global_position.y, origin.y),
		"MOTION: sustained run keeps limited lag and never drifts sideways (%.2f px)" % lag)
	var coast := true
	var previous := 10.01
	for i in 25:
		var dx := _walk_frame(cam, p, Vector2.ZERO).x
		coast = coast and dx >= 0 and dx <= previous + 0.1 and (i != 0 or dx > 5.0) and cam.global_position.x <= target.x
		previous = dx
	_check(coast and cam.global_position == target, "MOTION: a hard stop coasts to the exact target without a bounce or an asymptotic drift")

	# 横向疾跑折返，允许短刹车，不追转身前的位置。横向与纵深分别制动。
	for i in 25:
		_walk_frame(cam, p, Vector2(12, 0))
	var turn := cam.global_position.x
	for i in 7:
		_walk_frame(cam, p, Vector2(-12, 0))
	var brake := cam.global_position.x - turn
	var resting := cam.global_position
	for i in 20:
		_walk_frame(cam, p, Vector2(-12, 0))
	_check(brake > 0 and brake < 19 and cam.global_position == resting,
		"MOTION: reversal brakes in place before the other edge instead of chasing the old point (%.2f px)" % brake)
	for i in 32:
		_walk_frame(cam, p, Vector2(-12, 0))
	_check(cam.global_position.x < resting.x - 100 and cam.global_position.x > cam.focus.x,
		"MOTION: continuous movement in the new direction starts a fresh leftward pan")
	_walk_frame(cam, p, Vector2(-792, 0))
	_check(cam.global_position == cam.target_center(), "MOTION: a teleport snaps to the nearest legal view, never slowly crossing the room")
	cam.pin(1.0)
	_walk_frame(cam, p, Vector2(-12, 0))
	cam.follow(ZONE, p)
	cam._physics_process(DT)
	_check(cam.global_position == cam.target_center() and cam.zoom == Vector2.ONE, "MOTION: pinned screenshots retain exact dead-zone composition")
	cam.unpin()

	# 逐帧疾跑、换线和反向。纵深不改变人高，脚底和头顶都留白，跑到墙边时不露底。
	for mode: int in [CameraRig.Mode.COMBAT, CameraRig.Mode.EXPLORE]:
		cam.set_mode(mode)
		cam._physics_process(CameraRig.ZOOM_TIME)
		p.reset(origin)
		cam.focus_on(origin)
		_walk_frame(cam, p, Vector2.ZERO)
		var fixed := cam.zoom
		var safe := true
		var lag_ok := true
		var depth_eased := false
		for point: Vector2 in [Vector2(3590, 1272), Vector2(155, 352), Vector2(1920, 1260)]:
			while p.global_position != point:
				var step := (point - p.global_position).clamp(Vector2(-38, -14), Vector2(38, 14))
				_walk_frame(cam, p, step)
				var rect := cam.view_rect()
				var top := p.global_position.y - GameData.CHAR_TALL - rect.position.y
				var bottom := rect.end.y - p.global_position.y
				safe = safe and fixed == cam.zoom and d.room.frame().grow(0.01).encloses(rect) and rect.has_point(p.global_position) \
					and top >= CameraRig.HEAD_MARGIN - 0.1 and bottom >= CameraRig.FOOT_MARGIN - 0.1
				var gap := (cam.target_center() - cam.global_position).abs() * fixed
				lag_ok = lag_ok and gap.x <= 84.01 and gap.y <= 32.01
				depth_eased = depth_eased or gap.y > 2.0
		_check(safe, "MOTION: the full lane keeps feet and head visible at constant size through walls and reversals x%.1f" % fixed.x)
		_check(lag_ok and depth_eased, "MOTION: both axes ease, screen-space lag is capped even during a fast dash x%.1f" % fixed.x)

	var strip := Rect2(Vector2(-1280, 720), CameraRig.UNIT * Vector2(2, 1))
	cam.set_frame(strip)
	cam.focus_on(strip.get_center())
	cam.set_mode(CameraRig.Mode.SWARM)
	var covered := true
	for i in 26:
		cam._physics_process(DT)
		var rect := cam.view_rect()
		covered = covered and rect.end.y <= strip.end.y + 0.01 and rect.position.y >= strip.position.y - cam.applied_lift() - 0.01
	_check(covered and is_equal_approx(cam.zoom.x, 0.9) and is_equal_approx(cam.applied_lift(), 80.0) and is_equal_approx(cam.view_rect().end.y, strip.end.y)
		and is_equal_approx(d.room.arena._visible_rect_local().size.y - d.room.arena._view_rect_local().size.y, 80.0),
		"MOTION: a long one-lane swarm room borrows all 80 extra pixels from the painted sky, never below the floor")

	# 反复跨过接敌和退出两道距离，确认真实 Dungeon 的威胁档立即变，画面留给撤步再进场的时间。
	cam.set_frame(d.room.frame())
	p.reset(origin)
	cam.focus_on(origin)
	d.entry_hold = 0.0
	var foe := _spawn_monster(main, "slime", origin + Vector2(494, 0))
	d.room.monsters.append(foe)
	await _step(27)
	var steady := cam.mode == CameraRig.Mode.COMBAT and cam.zoom == Vector2.ONE
	for i in 2:
		foe.global_position = origin + Vector2(678, 0)
		await _step(22)
		steady = steady and cam.mode == CameraRig.Mode.EXPLORE and cam.zoom == Vector2.ONE
		foe.global_position = origin + Vector2(494, 0)
		await _step(8)
		steady = steady and cam.mode == CameraRig.Mode.COMBAT and cam.zoom == Vector2.ONE
	_check(steady, "MOTION: repeatedly withdrawing and re-entering combat does not pulse the zoom")
	foe.global_position = origin + Vector2(678, 0)
	await _step(37)
	var waiting := cam.zoom == Vector2.ONE
	await _step(5)
	var resumed := cam.zoom.x > 1.0 and cam.zoom.x < 1.04
	await _step(24)
	_check(waiting and resumed and is_equal_approx(cam.zoom.x, 1.2), "MOTION: a sustained disengage waits 0.65 seconds, then smoothly returns to explore")
	foe.global_position = origin + Vector2(494, 0)
	await _step(8)
	var entering := cam.zoom.x < 1.18
	foe.global_position = origin + Vector2(678, 0)
	await _step(4)
	foe.global_position = origin + Vector2(494, 0)
	await _step(13)
	_check(entering and cam.zoom == Vector2.ONE, "MOTION: a brief retreat during entry does not restart the ongoing zoom")
	foe.take_hit(p, Hitbox.new(p, _lethal_def()))
	await _step(25)
	_check(is_equal_approx(cam.zoom.x, 1.2), "MOTION: killing the last foe still returns to explore without a retreat delay")
	await _drop(main)
