extends "res://tests/harness.gd"
## 镜头(任务 120: 大角色 + 动态镜头)和多层视差。规则在 CameraRig(推拉 / 死区 / 夹在范围里 / 特写), 场地画背景的分层在 Arena / Art。
## 整套测试里镜头钉在 zoom 1、击杀特写关着(CameraRig.test_mode, 不搅乱别的测试): 这里的测试自己解开(_unpin_camera / kill_cam = true)。
##   _test_camera_rules     算式: 一屏的房间不拉远、镜头中心夹在范围里、哪一档(围攻的缓冲区)、视差层的挪 / 放大 / 要盖住的范围
##   _test_camera_zoom      游戏里: 城镇 / 空房间推到 x1.2, 人物一直在画面里、画面不出街区 / 房间; 进房间头 0.5 秒稍近; 怪到了跟前拉回 x1.0;
##                          大房间里围攻 x0.9 / Boss 战 x0.85 和缓冲区, 一屏的房间里不拉远; 怪都没了回到 x1.2; 外面直接改 zoom 就钉在那儿
##   _test_camera_jump      跳起来镜头往上跟(最多越过房间上沿一个人物高), 落地退回来; 在地上走不越; 场地要画的那一块跟着变
##   _test_camera_headroom  不同纵深起跳逐帧看头顶，落地回稳、急坠、连续起跳和切场清理
##   _test_camera_closeup   必杀技特写: 技能表里 camera: "closeup" 的读进来, 放的时候推到 x1.6 对着人物, 放完回去
##   _test_camera_kill_cam  击杀特写: 人物这一边打死精英 / Boss 的那一下慢动作 + 推到 x1.3 对着挨打的那一点, 完了停慢动作、滑回人物;
##                          普通怪 / 怪打死人物 / 关着的时候没有; 慢动作是每帧的 delta 变小
##   _test_backdrop_layers  背景写好几层(各带 depth)的读法, 一层铺成哪几块 / 上下怎么接着画; 场地里视差层的摆法

const UNIT := DungeonLayout.UNIT
## 推完一次要的帧数(ZOOM_TIME), 多走一帧
const ZOOM_FRAMES := int(ceil(CameraRig.ZOOM_TIME * 60.0)) + 1
## 进房间头多少帧停在探索那一档
const HOLD_FRAMES := int(ceil(0.5 * 60.0))


# ---------------------------------------------------------------- 算式
func _test_camera_rules() -> void:
	var half := UNIT * 0.5
	# 一屏的房间 / 街区不拉远: 横向已经装满; 大房间按宽和高(高加上上沿能越出去的)算
	_check(is_equal_approx(CameraRig.min_zoom(Rect2(Vector2.ZERO, UNIT)), 1.0), "CAMERA RULES: a one-screen room cannot zoom out at all - its width already fills the screen")
	_check(is_equal_approx(CameraRig.min_zoom(Rect2(Vector2.ZERO, UNIT * Vector2(3, 2))), 720.0 / 1728.0),
		"CAMERA RULES: a 3 x 2 room can zoom out to %.3f - two screens deep plus the top bleed fit the screen" % (720.0 / 1728.0))
	_check(is_equal_approx(CameraRig.min_zoom(Rect2(Vector2.ZERO, UNIT * Vector2(2, 1))), 720.0 / 1008.0) and is_equal_approx(CameraRig.min_zoom(Rect2(Vector2.ZERO, UNIT * Vector2(1, 2))), 1.0),
		"CAMERA RULES: a room two screens wide but one deep is held by its height, one two screens deep but a single screen wide by its width (1)")
	_check(CameraRig.min_zoom(Rect2()) == 0.0, "CAMERA RULES: with no frame there is no limit")
	# 镜头中心夹在范围里(画面不出范围; 上沿越出去是跳起来才有的, 见 target_center)
	_check(CameraRig.clamp_center(Rect2(Vector2.ZERO, UNIT), Vector2(900.0, 100.0), half) == half, "CAMERA RULES: in a one-screen room at x1 the camera sits at the centre whatever it is asked to look at")
	var zh := UNIT * 0.5 / 1.2
	_check(CameraRig.clamp_center(Rect2(Vector2.ZERO, UNIT), Vector2(100.0, 100.0), zh) == zh and CameraRig.clamp_center(Rect2(Vector2.ZERO, UNIT), Vector2(2000.0, 5000.0), zh) == UNIT - zh,
		"CAMERA RULES: at x1.2 the view is 1067 x 600 and slides inside the one-screen room from its top-left corner to its bottom-right corner")
	_check(CameraRig.clamp_center(Rect2(Vector2.ZERO, UNIT * Vector2(3, 2)), Vector2(10.0, 10.0), half) == half
		and CameraRig.clamp_center(Rect2(Vector2.ZERO, UNIT * Vector2(3, 2)), Vector2(9000.0, 9000.0), half) == UNIT * Vector2(3, 2) - half,
		"CAMERA RULES: in a big room the camera follows but stays half a screen inside the frame")
	_check(CameraRig.clamp_center(Rect2(), Vector2(300.0, -50.0), half) == Vector2(300.0, -50.0), "CAMERA RULES: with no frame nothing is clamped")
	# 哪一档: Boss 战 > 围攻(缓冲区) > 战斗 > 探索
	_check(CameraRig.mode_of(true, 1, CameraRig.Mode.EXPLORE) == CameraRig.Mode.BOSS and CameraRig.mode_of(true, 9, CameraRig.Mode.SWARM) == CameraRig.Mode.BOSS,
		"CAMERA RULES: a Boss near the player makes it a Boss fight whatever else is near")
	_check(CameraRig.mode_of(false, 0, CameraRig.Mode.COMBAT) == CameraRig.Mode.EXPLORE and CameraRig.mode_of(false, 1, CameraRig.Mode.EXPLORE) == CameraRig.Mode.COMBAT
		and CameraRig.mode_of(false, CameraRig.SWARM_AT - 1, CameraRig.Mode.COMBAT) == CameraRig.Mode.COMBAT,
		"CAMERA RULES: nothing near is exploring, one to %d monsters near is a fight" % (CameraRig.SWARM_AT - 1))
	_check(CameraRig.mode_of(false, CameraRig.SWARM_AT, CameraRig.Mode.COMBAT) == CameraRig.Mode.SWARM and CameraRig.mode_of(false, 9, CameraRig.Mode.EXPLORE) == CameraRig.Mode.SWARM,
		"CAMERA RULES: %d or more near is a swarm" % CameraRig.SWARM_AT)
	_check(CameraRig.mode_of(false, CameraRig.SWARM_UNTIL, CameraRig.Mode.SWARM) == CameraRig.Mode.SWARM
		and CameraRig.mode_of(false, CameraRig.SWARM_UNTIL - 1, CameraRig.Mode.SWARM) == CameraRig.Mode.COMBAT,
		"CAMERA RULES: once in a swarm it stays one down to %d monsters and drops out below - the buffer from %d to %d stops the zoom ping-ponging" % [CameraRig.SWARM_UNTIL, CameraRig.SWARM_UNTIL, CameraRig.SWARM_AT - 1])
	# 每一档的倍数(人物占画面高度的 40% x 倍数)
	_check(is_equal_approx(float(CameraRig.ZOOM[CameraRig.Mode.EXPLORE]), 1.2) and is_equal_approx(float(CameraRig.ZOOM[CameraRig.Mode.COMBAT]), 1.0)
		and is_equal_approx(float(CameraRig.ZOOM[CameraRig.Mode.SWARM]), 0.9) and is_equal_approx(float(CameraRig.ZOOM[CameraRig.Mode.BOSS]), 0.85)
		and is_equal_approx(CameraRig.ULTIMATE_ZOOM, 1.6) and is_equal_approx(CameraRig.KILL_ZOOM, 1.3),
		"CAMERA RULES: exploring x1.2 (48%% of the screen), fighting x1.0 (40%%), a swarm x0.9, a Boss x0.85, an ultimate x1.6 (64%%), a kill x1.3")
	_check(is_equal_approx(CameraRig.TOP_BLEED, GameData.CHAR_TALL) and CameraRig.ENGAGE_RANGE > GameData.CHAR_TALL * 1.5 and CameraRig.SWARM_UNTIL < CameraRig.SWARM_AT,
		"CAMERA RULES: the view may rise one character above the room; monsters count as near within %.0f px" % CameraRig.ENGAGE_RANGE)
	# 视差层: 挪多少、放大几倍、要盖住哪儿
	var anchor := Vector2(640.0, 360.0)
	_check(CameraRig.layer_offset(1.0, Vector2(900.0, 500.0), anchor) == Vector2.ZERO, "PARALLAX RULES: a layer pinned to the world (depth 1) never moves")
	_check(CameraRig.layer_offset(0.0, Vector2(900.0, 500.0), anchor) == Vector2(-260.0, -140.0), "PARALLAX RULES: a layer pinned to the screen (depth 0) moves against the camera by the whole distance")
	_check(CameraRig.layer_offset(0.5, Vector2(900.0, 500.0), anchor) == Vector2(-130.0, -70.0)
		and CameraRig.layer_offset(0.3, Vector2(340.0, 360.0), anchor) == Vector2(210.0, 0.0),
		"PARALLAX RULES: a layer halfway back moves half way; a far one moves 70%% of the camera's distance, the other way")
	_check(is_equal_approx(CameraRig.layer_scale(1.0, 1.2), 1.0) and is_equal_approx(CameraRig.layer_scale(0.0, 1.2), 1.0 / 1.2)
		and is_equal_approx(CameraRig.layer_scale(0.5, 1.2), 1.1 / 1.2) and is_equal_approx(CameraRig.layer_scale(0.5, 0.8), 0.9 / 0.8),
		"PARALLAX RULES: zoomed to x1.2 a world-pinned layer is drawn as is, a screen-pinned one at 1 / 1.2 and one halfway back at 1.1 / 1.2 - on screen 1 + (zoom - 1) x depth")
	var view := Rect2(Vector2.ZERO, UNIT)
	_check(CameraRig.layer_cover(view, Vector2.ZERO, 1.0, anchor) == view, "PARALLAX RULES: unmoved and unscaled, a layer covers exactly the view")
	var off := Vector2(-130.0, -70.0)
	var s := 1.1 / 1.2
	var cover := CameraRig.layer_cover(view, off, s, anchor)
	var mapped := Rect2(anchor + off + (cover.position - anchor) * s, cover.size * s)
	_check(mapped.grow(0.01).encloses(view) and view.grow(0.01).encloses(mapped),
		"PARALLAX RULES: the cover is the range that, moved and scaled, lands exactly on the view  [%s]" % str(cover))


# ---------------------------------------------------------------- 推拉
func _test_camera_zoom() -> void:
	var main := await _spawn()
	var game := _game(main)
	var rig := game.camera
	# 整套测试里镜头是钉着的、击杀特写关着(CameraRig.test_mode)
	_check(rig.pinned and rig.zoom == Vector2.ONE and not rig.kill_cam, "CAMERA: in the test suite the camera starts pinned at x1 with the kill cam off")
	_unpin_camera(main)
	await _step(ZOOM_FRAMES)
	var town := game.place as PlaceMap
	var player := game.player
	var district := Rect2(town.current.position, Place.SIZE)
	_check(is_equal_approx(rig.zoom.x, float(CameraRig.ZOOM[CameraRig.Mode.EXPLORE])) and rig.mode == CameraRig.Mode.EXPLORE and not rig.pinned,
		"CAMERA: in town the camera eases in to x%.1f - the character takes %.0f%% of the screen" % [float(CameraRig.ZOOM[CameraRig.Mode.EXPLORE]), 40.0 * float(CameraRig.ZOOM[CameraRig.Mode.EXPLORE])])
	_check(_camera_ok(rig, district, player) and rig.global_position.distance_to(rig.target_center()) < 0.01 and is_equal_approx(rig.look_up(), CameraRig.LOOK_UP),
		"CAMERA: in town the view stays inside the district, the whole character is on screen and the rig looks %.0f px above his feet  %s" % [CameraRig.LOOK_UP, str(rig.global_position)])
	# 镜头没越过的场地不多画: 下面那块相邻街区(场景树里排在后面、画在这一块上面)只画自己那一屏——它要是也往上多画, 背景图就把自己最上面一行
	# 拉出去盖住这一块街区的下半屏(做的时候真出过)
	var below: Place = town.place_at(Vector2i(0, 1))
	_check(below != null and below.arena._visible_rect_local() == below.arena._view_rect_local()
		and float((Art.layer_tiles(Vector2(2560.0, 1440.0), Rect2(0.0, 0.0, 2560.0, 1440.0), below.arena._view_rect_local(), below.arena._visible_rect_local())[0].above as float)) == 0.0,
		"CAMERA: the district below the current one is painted as its own one screen while the camera is not above it - no stretched top row over this district's lower half")
	# 外面直接改了倍数(截图脚本): 镜头钉在这个倍数上, 画面照旧按 zoom 1 的半屏夹——老的镜头都是这么构的图(推近 2 倍还对着街区正中);
	# pin() 钉的 / 游戏里按现在的倍数夹(半屏小了, 镜头在街区里跟)
	rig.zoom = Vector2(2.0, 2.0)
	player.global_position = town.current.to_global(Vector2(1150.0, 560.0))
	await _step(ZOOM_FRAMES + CameraRig.SWARM_AT * 10)   # 开局人物是从上面落下来的: 等他落地、镜头跟着退回来
	_check(rig.pinned and rig.adopted and rig.zoom == Vector2(2.0, 2.0) and rig.global_position == UNIT * 0.5 and rig._air == 0.0,
		"CAMERA: a zoom set from outside is adopted and pinned - the view is still clamped with the x1 half screen and nothing lifts it, so it stays on the district's centre")
	# 倍数是外面改的: 跳起来也不往上跟(老的镜头里人物跳多高画面都不动)
	await _press("jump")
	await _step(12)
	_check(rig._air == 0.0 and rig.global_position == UNIT * 0.5, "CAMERA: with an adopted zoom a jump does not lift the camera either  %s" % str(rig.global_position))
	await _step(70)
	rig.pin(2.0)
	await _step(12)
	# 半屏小了(320 x 180), 镜头在街区里跟到右边上; 人物站在最下面一行、头离画面上沿不到 HEAD_MARGIN, 还往上跟了一点
	_check(rig.pinned and not rig.adopted and rig.global_position.x == UNIT.x - UNIT.x * 0.25
		and rig.global_position.y < CameraRig.clamp_center(district, rig.focus, UNIT * 0.25).y and rig._air > 0.0,
		"CAMERA: pinned through pin() the same x2 view follows the dead zone inside the district - clamped with its own half screen, and lifted for his head  %s" % str(rig.global_position))
	rig.unpin()
	await _step(ZOOM_FRAMES)
	_check(not rig.pinned and not rig.adopted and is_equal_approx(rig.zoom.x, float(CameraRig.ZOOM[CameraRig.Mode.EXPLORE])), "CAMERA: unpinned it eases back to the explore zoom")
	# 在街区里走: 隔着死区(放大了, 按 1 / 1.2 缩成横向 ±200), 镜头在街区里挪
	var zone_x := 240.0 / 1.2
	var spot := town.current.to_global(Vector2(300.0, 464.0))
	player.global_position = spot
	rig.focus_on(spot)
	await _step(1)
	var c0 := rig.global_position
	player.global_position = spot + Vector2(150.0, 0.0)
	await _step(2)
	var stayed := is_equal_approx(rig.focus.x, spot.x) and rig.global_position == c0   # 跟着的点比脚底高 look_up, 只比横向
	player.global_position = town.current.to_global(Vector2(1180.0, 464.0))
	await _step(2)
	var right_ok := is_equal_approx(rig.focus.x, town.current.position.x + 1180.0 - zone_x) \
		and is_equal_approx(rig.global_position.x, district.position.x + UNIT.x - UNIT.x * 0.5 / 1.2) and _camera_ok(rig, district, player)
	player.global_position = town.current.to_global(Vector2(100.0, 464.0))
	await _step(2)
	var left_ok := is_equal_approx(rig.focus.x, town.current.position.x + 100.0 + zone_x) \
		and is_equal_approx(rig.global_position.x, district.position.x + UNIT.x * 0.5 / 1.2) and _camera_ok(rig, district, player)
	_check(stayed and right_ok and left_ok,
		"CAMERA: moved 150 px inside the zone nothing moves; at the district's right edge the camera has slid right (the focus 200 px behind him), at its left edge left - the view never leaves the district and he is always on screen  %s" % str(rig.global_position))
	# 城镇里跳起来也往上跟(PlaceMap 也报离地高度): 人物的全身一直在画面里
	await _press("jump")
	var apex := 0.0
	for i in 22:
		await _step(1)
		apex = maxf(apex, player.height)
	var head := (player.global_position.y - GameData.CHAR_TALL - player.height - rig.view_rect().position.y) * rig.zoom.x
	var view := rig.view_rect()
	_check(apex > 250.0 and rig._air > 0.0 and head >= CameraRig.HEAD_MARGIN * rig.zoom.x - 1.0
		and view.position.y >= district.position.y - CameraRig.TOP_BLEED - 0.01 and view.end.y <= district.end.y + 0.01
		and view.position.x >= district.position.x - 0.01 and view.end.x <= district.end.x + 0.01,
		"CAMERA: jumping in town the camera follows up too - %.0f px up in the air it has risen %.0f px, his head is %.0f px below the top and the view only leaves the district upwards" % [apex, rig._air, head])
	await _step(70)
	await _drop(main)

	# --- 地牢: 一屏的空房间也是 x1.2; 人物在正中时镜头比房间正中低 41: 跟着的点 = 脚底上方 96, 死区的上沿 40 / 1.2
	main = await _spawn_main()
	game = _game(main)
	rig = game.camera
	player = game.player
	_unpin_camera(main)
	await _step(ZOOM_FRAMES)
	var d := _dungeon(main)
	var room := d.room
	_check(is_equal_approx(rig.zoom.x, 1.2) and rig.mode == CameraRig.Mode.EXPLORE and rig.global_position.distance_to(Vector2(640.0, 464.0 - CameraRig.LOOK_UP + 40.0 / 1.2)) < 0.01,
		"CAMERA: an empty one-screen room also eases in to x1.2, the camera 41 px below the room's centre - the character sits low with the ground in front of him  %s" % str(rig.global_position))
	_check(_camera_ok(rig, room.frame(), player), "CAMERA: in the one-screen room the view stays inside it and the whole character is on screen")
	# 进房间头 entry_hold 秒停在探索那一档, 怪就在跟前也不推; 过了才按跟前的怪推到 x1.0
	d.build(DungeonLayout.from_cells(SINGLE, START, START))
	await _step(1)
	room = d.room
	var near := _spawn_monster(main, "slime", Vector2(800.0, 464.0))
	room.monsters.append(near)
	_check(is_equal_approx(d.entry_hold, 0.5), "CAMERA: the entry hold is half a second")
	await _step(HOLD_FRAMES - 2)
	_check(rig.mode == CameraRig.Mode.EXPLORE and is_equal_approx(rig.zoom.x, 1.2),
		"CAMERA: entering a room the camera holds at x1.2 for the first %.2f s even with a monster next to the player  %s" % [d.entry_hold, str(rig.zoom)])
	await _step(2)
	var entered := rig.mode == CameraRig.Mode.COMBAT and rig.zoom.x < 1.2
	await _step(ZOOM_FRAMES)
	_check(entered and is_equal_approx(rig.zoom.x, float(CameraRig.ZOOM[CameraRig.Mode.COMBAT])) and _camera_ok(rig, room.frame(), player),
		"CAMERA: ...then eases back to x1.0 - a fight is on, the character takes 40%% of the screen again  %s" % str(rig.zoom))
	# 怪离得远(出了 ENGAGE_RANGE)不算在跟前: 回到探索那一档
	near.queue_free()
	room.monsters.erase(near)
	player.global_position = _at(main, Vector2(208.0, 464.0))
	var far := _spawn_monster(main, "slime", Vector2(1150.0, 580.0))
	room.monsters.append(far)
	await _step(2 + ZOOM_FRAMES)
	_check(player.global_position.distance_to(far.global_position) > CameraRig.ENGAGE_RANGE and rig.mode == CameraRig.Mode.EXPLORE and is_equal_approx(rig.zoom.x, 1.2),
		"CAMERA: a monster %.0f px away (more than %.0f) is not near - back to x1.2 until it comes closer" % [player.global_position.distance_to(far.global_position), CameraRig.ENGAGE_RANGE])
	far.global_position = player.global_position + Vector2(CameraRig.ENGAGE_RANGE - 1.0, 0.0)
	await _step(2)
	var close_now := rig.mode == CameraRig.Mode.COMBAT
	await _step(ZOOM_FRAMES)
	_check(close_now and is_equal_approx(rig.zoom.x, 1.0), "CAMERA: ...and at %.0f px it is" % (CameraRig.ENGAGE_RANGE - 1.0))
	# 在原本的临界点左右来回走，已进入战斗的怪和还未接近的首领要分开计数。
	var visitor := _spawn_monster(main, "slime", player.global_position + Vector2(570, 0))
	visitor.rank = Monster.Rank.BOSS
	room.monsters.append(visitor)
	var steady := true
	for distance: float in [528.0, 514.0, 548.0, 636.0, 520.0]:
		far.global_position = player.global_position + Vector2(distance, 0)
		steady = steady and d._camera_mode() == CameraRig.Mode.COMBAT
	_check(steady, "CAMERA: passing back and forth across the engagement distance retains combat without admitting a new distant boss")
	far.global_position = player.global_position + Vector2(660, 0)
	var free := d._camera_mode() == CameraRig.Mode.EXPLORE
	far.global_position = player.global_position + Vector2(532, 0)
	_check(free and d._camera_mode() == CameraRig.Mode.EXPLORE, "CAMERA: a retreat past the release distance clears the combat latch until a fresh approach")
	room.monsters.erase(visitor)
	visitor.queue_free()
	far.global_position = player.global_position + Vector2(CameraRig.ENGAGE_RANGE - 1.0, 0.0)
	# 外面直接改 zoom(截图脚本): 钉在那儿, 档变了也不抢; unpin 才回到档上的倍数
	rig.zoom = Vector2(0.75, 0.75)
	await _step(2)
	var pinned := rig.pinned and is_equal_approx(rig.zoom.x, 0.75)
	far.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(2 + ZOOM_FRAMES)
	_check(pinned and rig.pinned and is_equal_approx(rig.zoom.x, 0.75) and rig.mode == CameraRig.Mode.EXPLORE and rig.global_position.distance_to(rig.target_center()) < 0.01,
		"CAMERA: a zoom set from outside pins the camera there - even when the mode changes it is left alone")
	rig.unpin()
	await _step(ZOOM_FRAMES)
	_check(not rig.pinned and is_equal_approx(rig.zoom.x, 1.2), "CAMERA: unpinned it eases back to the mode's zoom")
	await _drop(main)

	# --- 大房间(3 x 2): 围攻 x0.9、Boss 战 x0.85, 中间有缓冲区
	main = await _spawn()
	game = _game(main)
	rig = game.camera
	player = game.player
	await game.enter_dungeon(_test_dungeon_def(), _wide_layout())
	await _step(2)
	_unpin_camera(main)
	await _step(ZOOM_FRAMES + HOLD_FRAMES)   # 推完、进房间的那一段稍近也过完
	d = _dungeon(main)
	room = d.room
	var crowd: Array[Monster] = []
	for i in CameraRig.SWARM_AT:
		var m := _spawn_monster(main, "slime", Vector2(1880.0 + 40.0 * float(i % 3), 820.0 + 30.0 * floorf(float(i) / 3.0)))
		room.monsters.append(m)
		crowd.append(m)
	await _step(2)
	var swarm_now := rig.mode == CameraRig.Mode.SWARM
	await _step(ZOOM_FRAMES)
	_check(swarm_now and is_equal_approx(rig.zoom.x, float(CameraRig.ZOOM[CameraRig.Mode.SWARM])) and _camera_ok(rig, room.frame(), player),
		"CAMERA: %d monsters near in the 3 x 2 room make it a swarm - the camera eases out to x%.2f, the character takes %.0f%%  %s" % [CameraRig.SWARM_AT, float(CameraRig.ZOOM[CameraRig.Mode.SWARM]), 40.0 * float(CameraRig.ZOOM[CameraRig.Mode.SWARM]), str(rig.zoom)])
	_check(rig.view_rect().size.x > UNIT.x and room.frame().grow(0.01).encloses(rig.view_rect()) and CameraRig.min_zoom(room.frame()) < float(CameraRig.ZOOM[CameraRig.Mode.SWARM]),
		"CAMERA: zoomed out the view is wider than one screen and still inside the big room")
	for i in CameraRig.SWARM_AT - CameraRig.SWARM_UNTIL:
		crowd.pop_back().queue_free()
		room.monsters.pop_back()
	await _step(2 + ZOOM_FRAMES)
	var still_swarm := rig.mode == CameraRig.Mode.SWARM and is_equal_approx(rig.zoom.x, float(CameraRig.ZOOM[CameraRig.Mode.SWARM]))
	crowd.pop_back().queue_free()
	room.monsters.pop_back()
	await _step(2)
	var left_swarm := rig.mode == CameraRig.Mode.COMBAT
	await _step(ZOOM_FRAMES)
	_check(still_swarm and left_swarm and is_equal_approx(rig.zoom.x, 1.0),
		"CAMERA: down to %d monsters it is still a swarm, at %d it is a fight again and the camera eases back to x1.0" % [CameraRig.SWARM_UNTIL, CameraRig.SWARM_UNTIL - 1])
	crowd[0].rank = Monster.Rank.BOSS
	await _step(2)
	var boss_now := rig.mode == CameraRig.Mode.BOSS
	await _step(ZOOM_FRAMES)
	_check(boss_now and is_equal_approx(rig.zoom.x, float(CameraRig.ZOOM[CameraRig.Mode.BOSS])) and _camera_ok(rig, room.frame(), player),
		"CAMERA: a Boss near makes it a Boss fight - x%.2f, the character takes %.0f%% - in a room big enough to show more of" % [float(CameraRig.ZOOM[CameraRig.Mode.BOSS]), 40.0 * float(CameraRig.ZOOM[CameraRig.Mode.BOSS])])
	for m in crowd:
		m.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(2)
	var exploring := rig.mode == CameraRig.Mode.EXPLORE
	await _step(ZOOM_FRAMES)
	_check(exploring and is_equal_approx(rig.zoom.x, 1.2) and _camera_ok(rig, room.frame(), player), "CAMERA: with every monster dead the room is explored again at x1.2")
	await _drop(main)

	# --- 一屏的房间里 Boss + 围攻: 档是 Boss 战, 画面拉不出房间, 还是 x1
	main = await _spawn_main()
	game = _game(main)
	rig = game.camera
	player = game.player
	room = _room(main)
	_unpin_camera(main)
	await _step(ZOOM_FRAMES + HOLD_FRAMES)
	for i in CameraRig.SWARM_AT:
		room.monsters.append(_spawn_monster(main, "slime", Vector2(620.0 + 30.0 * float(i % 3), 450.0 + 30.0 * floorf(float(i) / 3.0))))
	room.monsters[0].rank = Monster.Rank.BOSS
	await _step(2 + ZOOM_FRAMES)
	_check(rig.mode == CameraRig.Mode.BOSS and is_equal_approx(rig.zoom.x, 1.0) and rig.view_rect().size.distance_to(UNIT) < 0.01 and _camera_ok(rig, room.frame(), player),
		"CAMERA: a Boss and a swarm in a one-screen room still zoom no further out than x1.0 - the view never leaves the room  %s" % str(rig.zoom))
	await _drop(main)


# ---------------------------------------------------------------- 跳起来
func _test_camera_jump() -> void:
	var main := await _spawn_main()
	var game := _game(main)
	var rig := game.camera
	var player := game.player
	var arena := _room(main).arena
	# 钉在 zoom 1(整套测试的默认): 一屏的房间里镜头在正中
	player.global_position = _at(main, Vector2(640.0, 464.0))
	rig.focus_on(player.global_position)
	await _step(2)
	_check(rig.global_position == UNIT * 0.5 and rig._air == 0.0 and arena._visible_rect_local() == Rect2(-Room.MARGIN_X, -Room.WALL_DEPTH, UNIT.x, UNIT.y),
		"JUMP: on the ground in a one-screen room the camera sits at the centre and the arena paints exactly the room")
	await _press("jump")
	var apex := 0.0
	for i in 20:
		await _step(1)
		apex = maxf(apex, player.height)
	var top := (player.global_position.y - GameData.CHAR_TALL - player.height - rig.view_rect().position.y) * rig.zoom.x
	_check(apex > 290.0 and rig._air > 0.0 and rig._air < 0.5 * apex,
		"JUMP: middle lane gives up less than half a jump of floor (%.1f out of %.1f)" % [rig._air, apex])
	_check(is_equal_approx(rig.global_position.y, UNIT.y * 0.5 - roundf(rig._air)) and top >= CameraRig.HEAD_MARGIN - 1.0 and rig.view_rect().position.y >= -CameraRig.TOP_BLEED - 0.01,
		"JUMP: the actual camera moves by whole pixels, leaving %.1f px above the head" % top)
	var risen := Rect2(-Room.MARGIN_X, rig.view_rect().position.y - arena.global_position.y, UNIT.x, UNIT.y + roundf(rig._air))
	_check(arena._visible_rect_local().grow(0.01).encloses(risen) and risen.grow(0.01).encloses(arena._visible_rect_local()),
		"JUMP: the arena now paints %.0f px above the room too - the backdrop's edge is drawn on over what the risen camera shows" % roundf(rig._air))
	await _step(70)
	_check(player.height == 0.0 and rig._air == 0.0 and rig.global_position == UNIT * 0.5, "JUMP: back on the ground the camera comes down to the centre again")
	# 贴着后墙跳: 最多越过房间上沿一个人物高; 在地上走不越
	player.global_position = _at(main, Vector2(640.0, 352.0))
	await _step(2)
	_check(rig.global_position == UNIT * 0.5 and arena._visible_rect_local() == Rect2(-Room.MARGIN_X, -Room.WALL_DEPTH, UNIT.x, UNIT.y),
		"JUMP: walking along the back wall on the ground does not raise the camera - the view stays inside the room")
	await _press("jump")
	apex = 0.0
	var peak_lift := 0.0
	for i in 22:
		await _step(1)
		apex = maxf(apex, player.height)
		peak_lift = maxf(peak_lift, rig._air)
	top = (player.global_position.y - GameData.CHAR_TALL - player.height - rig.view_rect().position.y) * rig.zoom.x
	# 后排只有 64 像素的留白，需让出头顶安全距离，最高也不越过已画出的墙顶。
	_check(rig.view_rect().position.y >= -CameraRig.TOP_BLEED - 0.01 and top >= CameraRig.HEAD_MARGIN - 1.0,
		"JUMP: at the rear wall the head stays %.1f px inside the screen" % top)
	_check(apex > 290.0 and is_equal_approx(peak_lift, apex - 64.0 + CameraRig.HEAD_MARGIN),
		"JUMP: at the rear the camera uses the available ceiling but no more than the jump needs")
	await _step(70)
	_check(rig._air == 0.0 and rig.global_position == UNIT * 0.5 and arena._visible_rect_local() == Rect2(-Room.MARGIN_X, -Room.WALL_DEPTH, UNIT.x, UNIT.y), "JUMP: landed, everything is back")
	await _drop(main)


## 从真实输入开始记录整个轨迹。后排最快的一段在上升途中，只看最高点会漏掉出屏。
func _test_camera_headroom() -> void:
	var main := await _spawn_main()
	var rig := _game(main).camera
	var player := _player(main)
	_check(CameraRig.air_lift(0.01, 64.0) < 0.5 and CameraRig.air_lift(140.0, 286.0) == 0.0,
		"HEADROOM: a tiny launch and a short hop in the front lane do not displace the floor")
	_check(CameraRig.air_lift(600.0, 64.0) == CameraRig.TOP_BLEED and CameraRig.air_lift(0.0, CameraRig.HEAD_MARGIN) == 0.0,
		"HEADROOM: even an extreme launch stays inside the painted ceiling and zero clearance is finite")
	var edge := 176.0 - CameraRig.HEAD_MARGIN
	var start := edge - CameraRig.AIR_BLEND
	var end := edge + CameraRig.AIR_BLEND
	_check(CameraRig.air_lift(start, 176.0) == 0.0 and CameraRig.air_lift(start + 1.0, 176.0) < 0.01 \
		and is_equal_approx(CameraRig.air_lift(edge, 176.0), CameraRig.AIR_BLEND * 0.25) \
		and is_equal_approx(CameraRig.air_lift(end, 176.0), CameraRig.AIR_BLEND),
		"HEADROOM: lift starts smoothly and joins the required clearance without a step")
	var peaks: Array[float] = []
	var safe := true
	var eased := true
	var returned := true
	var stable := true
	for y: float in [574.0, 464.0, 352.0]:
		player.reset(_at(main, Vector2(640.0, y)))
		rig.focus_on(player.global_position)
		await _step(2)
		var origin := rig.global_position
		var peak := 0.0
		var last := 0.0
		var descending := false
		var steps := PackedFloat32Array()
		Input.action_press("jump")
		for tick in 60:
			await _step(1)
			if tick == 3:
				Input.action_release("jump")
			var lift := origin.y - rig.global_position.y
			var head := player.global_position.y - player.height - GameData.CHAR_TALL - rig.view_rect().position.y
			safe = safe and head >= CameraRig.HEAD_MARGIN - 0.51 and lift <= CameraRig.TOP_BLEED
			stable = stable and rig.global_position.x == origin.x and rig.zoom == Vector2.ONE and lift == roundf(lift)
			peak = maxf(peak, lift)
			if last > lift:
				descending = true
				steps.append(last - lift)
			if descending:
				eased = eased and lift <= last and last - lift <= CameraRig.AIR_RETURN_SPEED / 60.0 + 1.0
			last = lift
		peaks.append(peak)
		# 末帧可能只是匀速移动后剩下的一点余数，连着看最后三帧的减速。
		eased = eased and steps.size() > 4 and steps[-3] <= 9.0 and steps[-2] <= 7.0 and steps[-1] <= 3.0
		returned = returned and not player.is_airborne() and rig._air == 0.0 and rig.global_position == origin
	_check(safe, "HEADROOM: the entire ascent, apex and descent keep the head in view, including the fast early frames at the wall")
	_check(stable, "HEADROOM: a stationary jump neither zooms nor pans sideways, and lifts by whole pixels")
	_check(peaks[0] > 0 and peaks[0] <= 52.0 and peaks[1] < 150.0 and peaks[2] >= 250.0 and peaks[2] <= 260.0,
		"HEADROOM: the same jump uses only the missing headroom in each lane, front to back %s" % str(peaks))
	_check(eased and returned, "HEADROOM: all three descents brake to rest without oscillation or residual drift")

	# 手动推进镜头帧，在场地报完跟随目标后改变高度，模拟急坠、立即再跳和切房。
	var dt := 1.0 / 60.0
	rig.follow(Rect2(), player)
	player.height = 296.0
	rig._physics_process(dt)
	var up := rig._air
	player.height = 0.0
	rig._physics_process(dt)
	var dropping := rig._air
	_check(up >= 255.0 and dropping < up and up - dropping <= 14.01,
		"HEADROOM: a late launch is visible in the same tick and a forced landing cannot snap the camera down")
	player.height = 295.0
	rig._physics_process(dt)
	_check(rig._air > dropping and rig._air <= up, "HEADROOM: a second launch takes over the return without adding the old offset")
	var held := rig.global_position
	for i in 10:
		rig._physics_process(dt)
	_check(rig.global_position == held, "HEADROOM: a hover does not feed the previous lift back into the target")
	var settled := rig._air
	player.height -= 12.0
	rig._physics_process(dt)
	var slowed := settled - rig._air
	_check(slowed > 0.0 and slowed < 8.0, "HEADROOM: a small downward correction starts braking before it reaches the target")
	rig.set_frame(Rect2(UNIT, UNIT))
	rig._physics_process(dt)
	_check(rig.applied_lift() == 0.0, "HEADROOM: a new room cannot inherit the previous room's airborne subject")
	player.height = 0.0
	await _drop(main)


# ---------------------------------------------------------------- 必杀技特写
func _test_camera_closeup() -> void:
	# 技能表: camera 只能是 closeup; 写错了报一条、当没写
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var hit := {"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 30}
	data["skills"] = [
		{"id": "finale", "name": "Finale", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "camera": "closeup", "cast": {"duration": 0.3}, "hits": [hit]},
		{"id": "odd_camera", "name": "Odd Camera", "type": "attack", "icon": "res://icon.svg", "pos": [1, 0], "camera": "zoom", "hits": [hit]},
		{"id": "no_camera", "name": "No Camera", "type": "attack", "icon": "res://icon.svg", "pos": [2, 0], "hits": [hit]},
	]
	_use_skills(data)
	var odd := SkillDB.skill("odd_camera")
	var finale := SkillDB.skill("finale")
	_check(SkillDB.errors.size() == 1 and _says(SkillDB.errors, "camera 只能是") and str(SkillDB.errors[0]).contains("odd_camera")
		and finale != null and finale.camera == SkillDef.CAMERA_CLOSEUP and odd != null and odd.camera == "" and SkillDB.skill("no_camera").camera == "",
		"CLOSEUP: camera: \"closeup\" is read off the skill table; another value is reported and dropped  [%s]" % str(SkillDB.errors))
	SkillDB._reset()
	SkillDB.ensure_loaded()

	# 游戏里: 放一个带特写的技能(探针, 不走表) → 推到 x1.6 对着人物, 停到放完, 回去
	var main := await _spawn_main()
	var game := _game(main)
	var rig := game.camera
	var player := game.player
	_unpin_camera(main)
	await _step(ZOOM_FRAMES)
	player.global_position = _at(main, Vector2(560.0, 464.0))
	await _step(2)
	var probe := SkillDef.new()
	probe.camera = SkillDef.CAMERA_CLOSEUP
	probe.duration = 0.8
	var hold := player.skill_length(probe)
	var hold_frames := int(ceil(hold * 60.0))
	player.skill_cast.emit(probe, 1, 0)
	_check(rig._override == CameraRig.Override.ULTIMATE and is_equal_approx(rig._hold, hold) and hold_frames > ZOOM_FRAMES + 2,
		"CLOSEUP: casting a skill with a closeup starts one for the skill's whole length (%.2f s)" % hold)
	await _step(ZOOM_FRAMES)
	_check(is_equal_approx(rig.zoom.x, CameraRig.ULTIMATE_ZOOM) and _camera_ok(rig, _room(main).frame(), player),
		"CLOSEUP: the camera pushes in to x%.1f - the character takes %.0f%% of the screen - and stays inside the room  %s" % [CameraRig.ULTIMATE_ZOOM, 40.0 * CameraRig.ULTIMATE_ZOOM, str(rig.zoom)])
	var mid := (player.global_position - Vector2(0.0, rig.look_up()) - rig.global_position) * rig.zoom.x + UNIT * 0.5
	_check(mid.distance_to(UNIT * 0.5) < 1.0 and is_equal_approx(rig.look_up(), CameraRig.LOOK_UP), "CLOSEUP: it looks at the character - the point it follows is in the middle of the screen  %s" % str(mid))
	await _step(maxi(hold_frames - ZOOM_FRAMES - 2, 0))
	_check(rig._override == CameraRig.Override.ULTIMATE and is_equal_approx(rig.zoom.x, CameraRig.ULTIMATE_ZOOM), "CLOSEUP: still held while the skill plays (%d frames)" % hold_frames)
	await _step(4)
	var released := rig._override == CameraRig.Override.NONE
	await _step(ZOOM_FRAMES)
	_check(released and is_equal_approx(rig.zoom.x, 1.2), "CLOSEUP: once the skill is over the camera eases back to the mode's zoom (x1.2 here)")
	var plain := SkillDef.new()
	plain.duration = 0.8
	player.skill_cast.emit(plain, 1, 0)
	await _step(2)
	_check(rig._override == CameraRig.Override.NONE and is_equal_approx(rig.zoom.x, 1.2), "CLOSEUP: a skill without camera leaves the camera alone")
	await _drop(main)


# ---------------------------------------------------------------- 击杀特写
func _test_camera_kill_cam() -> void:
	var main := await _spawn_main()
	var game := _game(main)
	var rig := game.camera
	var player := game.player
	var room := _room(main)
	# 默认(整套测试)关着: 打死精英什么都不发生
	var elite := _spawn_monster(main, "ogre", Vector2(760.0, 464.0))
	elite.rank = Monster.Rank.ELITE
	room.monsters.append(elite)
	await _land_hit(main, player, elite, _lethal_def())
	_check(elite.is_dead() and Engine.time_scale == 1.0 and rig._override == CameraRig.Override.NONE, "KILL CAM: switched off (the suite's default) an elite's death does nothing")
	# 打开: 人物这一边打死精英 → 慢动作 + 推到 x1.3 对着人物和它中间的那一点
	rig.kill_cam = true
	player.global_position = _at(main, Vector2(640.0, 464.0))
	rig.focus_on(player.global_position)
	elite = _spawn_monster(main, "ogre", Vector2(760.0, 464.0))
	elite.rank = Monster.Rank.ELITE
	room.monsters.append(elite)
	await _land_hit(main, player, elite, _lethal_def())
	_check(elite.is_dead() and is_equal_approx(Engine.time_scale, CameraRig.KILL_SLOW) and rig._override == CameraRig.Override.KILL,
		"KILL CAM: the player's hit that kills an elite starts slow motion (time x%.1f) and a close-up" % CameraRig.KILL_SLOW)
	# 击杀的那一帧 time_scale 是中途改的(那一帧的 delta 还按 1 算): 镜头那一帧不计时——推拉的进度和停留用的是同一个时钟(过了几帧就是几帧)
	_check(is_equal_approx(rig._zoom_t * CameraRig.ZOOM_TIME * 60.0, CameraRig.KILL_HOLD * 60.0 - rig._hold),
		"KILL CAM: the frame of the kill itself is not counted - %.0f frames in, the push is %.0f frames in" % [CameraRig.KILL_HOLD * 60.0 - rig._hold, rig._zoom_t * CameraRig.ZOOM_TIME * 60.0])
	# 慢动作 = 每帧的 delta 乘了 time_scale, 帧数不变: 顿帧 1 秒的人物走 10 帧只少了 10 x 0.3 / 60 秒
	player.hitstop = 1.0
	await _step(10)
	_check(absf(player.hitstop - (1.0 - 10.0 / 60.0 * CameraRig.KILL_SLOW)) <= 0.0005, "KILL CAM: in slow motion ten physics frames pass, each carrying a delta shrunk by the time scale (hitstop left %.4f)" % player.hitstop)
	await _step(12)
	_check(is_equal_approx(Engine.time_scale, CameraRig.KILL_SLOW) and rig.zoom.x > 1.25 and rig.zoom.x <= CameraRig.KILL_ZOOM + 0.001,
		"KILL CAM: the camera pushes in towards x%.1f while the world is slowed  %s" % [CameraRig.KILL_ZOOM, str(rig.zoom)])
	_check(_camera_ok(rig, room.frame(), player) and is_equal_approx(rig._aim.x, 700.0) and is_equal_approx(rig.global_position.x, 700.0) and is_equal_approx(rig.global_position.y, 464.0 - CameraRig.LOOK_UP),
		"KILL CAM: pushed in towards the spot halfway between him and his victim 120 px away, the view still inside the room, his head on screen  %s" % str(rig.global_position))
	await _step(int(ceil(CameraRig.KILL_HOLD * 60.0)))
	_check(is_equal_approx(Engine.time_scale, 1.0) and rig._override == CameraRig.Override.NONE, "KILL CAM: after %.2f s of real time slow motion is over" % CameraRig.KILL_HOLD)
	player.hitstop = 0.0
	await _step(ZOOM_FRAMES + int(ceil(CameraRig.RETURN_TIME * 60.0)))
	_check(is_equal_approx(rig.zoom.x, 1.0) and not rig._returning and rig.global_position.distance_to(rig.target_center()) < 0.01 and rig._air == 0.0 and rig.global_position == UNIT * 0.5,
		"KILL CAM: the camera eases back to x1 and slides back onto the player  %s" % str(rig.global_position))
	# 普通怪死了没有
	var grunt := _spawn_monster(main, "slime", Vector2(760.0, 464.0))
	room.monsters.append(grunt)
	await _land_hit(main, player, grunt, _lethal_def())
	_check(grunt.is_dead() and Engine.time_scale == 1.0 and rig._override == CameraRig.Override.NONE, "KILL CAM: an ordinary monster's death is just a death")
	# 怪打死人物也没有(怪的一下打在人身上, 结算照 BattleSpace._resolve 的样子发 hit_landed)
	var slayer := _spawn_monster(main, "ogre", Vector2(760.0, 464.0))
	room.monsters.append(slayer)
	var blow := Hitbox.new(slayer, _lethal_def())
	player.take_hit(slayer, blow)
	(main.get_node("Battle") as BattleSpace).hit_landed.emit(slayer, player, blow, 9999)
	await _step(2)
	_check(player.is_dead() and Engine.time_scale == 1.0 and rig._override == CameraRig.Override.NONE, "KILL CAM: a monster killing the player does not trigger it either")
	# 人物这一边的召唤物打死的也算(人物这一边 = 队伍是人物那一边的)
	player.reset(_at(main, Vector2(640.0, 464.0)))
	rig.focus_on(player.global_position)
	var ally := _spawn_monster(main, "slime", Vector2(600.0, 500.0))
	ally.team = Entity.Team.PLAYER
	elite = _spawn_monster(main, "ogre", Vector2(760.0, 464.0))
	elite.rank = Monster.Rank.ELITE
	room.monsters.append(elite)
	var before := rig._override
	await _land_hit(main, ally, elite, _lethal_def())
	_check(before == CameraRig.Override.NONE and elite.is_dead() and is_equal_approx(Engine.time_scale, CameraRig.KILL_SLOW) and rig._override == CameraRig.Override.KILL,
		"KILL CAM: an elite killed by something on the player's side (a summon) counts too")
	await _step(60)
	# 敌方的怪打死精英也没有(结算照 BattleSpace._resolve 的样子发 hit_landed)
	var foe := _spawn_monster(main, "ogre", Vector2(900.0, 464.0))
	room.monsters.append(foe)
	elite = _spawn_monster(main, "ogre", Vector2(1040.0, 464.0))
	elite.rank = Monster.Rank.ELITE
	room.monsters.append(elite)
	var claw := Hitbox.new(foe, _lethal_def())
	elite.take_hit(foe, claw)
	(main.get_node("Battle") as BattleSpace).hit_landed.emit(foe, elite, claw, 9999)
	await _step(2)
	_check(elite.is_dead() and Engine.time_scale == 1.0 and rig._override == CameraRig.Override.NONE, "KILL CAM: an elite killed by another monster does not trigger it - it takes the player's side")
	# 精英挨了一下没死也没有(放最后: 它还活着, 会搅乱前面那几下的落点)
	player.reset(_at(main, Vector2(640.0, 464.0)))
	rig.focus_on(player.global_position)
	var tough := _spawn_monster(main, "ogre", Vector2(760.0, 464.0))
	tough.rank = Monster.Rank.ELITE
	room.monsters.append(tough)
	await _land_hit(main, player, tough, AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0}))
	_check(not tough.is_dead() and Engine.time_scale == 1.0 and rig._override == CameraRig.Override.NONE, "KILL CAM: a hit that leaves the elite alive is no kill")
	await _drop(main)


# ---------------------------------------------------------------- 背景的几层
func _test_backdrop_layers() -> void:
	var errs: Array = []
	var sky := "res://assets/backgrounds/town/market_square.png"
	# 写法: layers 里每一层一张图 + depth; 单张的还是原来那样(它自己就是钉在世界里的那一层)
	var single := Art.parse_backdrop({"image": sky, "parts": ["sky"]}, "probe", _collect(errs))
	_check(errs.is_empty() and not single.is_empty() and (single.layers as Array).size() == 1 and is_equal_approx(float(single.layers[0].depth), 1.0)
		and single.layers[0].path == single.path and (single.parts as Array) == ["sky"] and single.fit == "stretch",
		"BACKDROP LAYERS: a single picture is one layer pinned to the world, read exactly as before  [%s]" % str(errs))
	var layered := Art.parse_backdrop({"layers": [sky, {"image": sky, "depth": 0.4}, {"image": sky, "depth": 0}], "fit": "cover", "parts": ["sky"]}, "probe", _collect(errs))
	var depths: Array = []
	for l: Dictionary in layered.layers:
		depths.append(l.depth)
	_check(errs.is_empty() and depths == [1.0, 0.4, 0.0] and layered.fit == "cover" and (layered.parts as Array) == ["sky"] and layered.path == sky and layered.kind == "image",
		"BACKDROP LAYERS: layers are read back to front with their depth (a bare path is depth 1, a picture plus depth 0 is pinned to the screen), fit / parts shared  [%s]" % str(errs))
	# 写坏了: depth 越界 / 不是数(报一条、按 1 算)
	errs = []
	var bad_depth := Art.parse_backdrop({"layers": [{"image": sky, "depth": 1.5}, {"image": sky, "depth": true}, {"image": sky, "depth": -0.5}]}, "probe", _collect(errs))
	_check(errs.size() == 3 and _says(PackedStringArray(errs), "layers[0] 的 depth") and _says(PackedStringArray(errs), "layers[1] 的 depth") and _says(PackedStringArray(errs), "layers[2] 的 depth")
		and not bad_depth.is_empty() and is_equal_approx(float(bad_depth.layers[0].depth), 1.0) and is_equal_approx(float(bad_depth.layers[2].depth), 1.0),
		"BACKDROP LAYERS: a depth outside 0 ~ 1 (or not a number) is reported and counted as 1  [%s]" % str(errs))
	errs = []
	var both := Art.parse_backdrop({"image": sky, "layers": [sky]}, "probe", _collect(errs))
	_check(errs.size() == 1 and _says(PackedStringArray(errs), "不能再写 layers") and (both.layers as Array).size() == 1, "BACKDROP LAYERS: a picture and layers together are reported - the layers win")
	errs = []
	var none := Art.parse_backdrop({"layers": []}, "probe", _collect(errs))
	var junk := Art.parse_backdrop({"layers": "sky"}, "probe", _collect(errs))
	_check(errs.size() == 2 and _says(PackedStringArray(errs), "layers 要是一个数组") and none.is_empty() and junk.is_empty(), "BACKDROP LAYERS: an empty list or one that is no list is reported and leaves no backdrop")
	errs = []
	var unreadable := Art.parse_backdrop({"layers": [{"image": "res://nope/none.png"}]}, "probe", _collect(errs))
	_check(errs.size() == 1 and _says(PackedStringArray(errs), "nope/none.png") and unreadable.is_empty(), "BACKDROP LAYERS: a layer whose picture cannot be read drops out; with none left there is no backdrop")
	errs = []
	var flat := Art.parse_backdrop({"layers": [sky]}, "probe", _collect(errs), false)
	_check(errs.size() == 1 and _says(PackedStringArray(errs), "少了 image") and flat.is_empty(), "BACKDROP LAYERS: where only a single picture can be drawn (a continent map, a dungeon's picture) layers are refused")
	errs = []
	var depth_on_single := Art.parse_backdrop({"image": sky, "depth": 0.5}, "probe", _collect(errs))
	_check(errs.size() == 2 and _says(PackedStringArray(errs), "depth 只有 layers") and not depth_on_single.is_empty(), "BACKDROP LAYERS: depth on a single picture is reported twice over (an unknown key, and one only a layer may carry) - it is the world-pinned layer anyway")
	_check(Art.BG_KEYS.has("layers") and Art.BG_LAYER_KEYS == ["depth"], "BACKDROP LAYERS: the keys are registered - layers on a backdrop, depth on a layer")

	# 一层铺成哪几块: 不挪不放大 = 一块, 上下不拉; 横着铺满 cover 的左右(每块一屏宽), 上下露出来的拉最上 / 最下面一行
	var rect := Rect2(0.0, 0.0, 1280.0, 720.0)
	var ts := Vector2(2560.0, 1440.0)
	var whole := Rect2(Vector2.ZERO, ts)
	var tiles: Array = Art.layer_tiles(ts, whole, rect, rect)
	_check(tiles.size() == 1 and tiles[0].rect == rect and tiles[0].above == 0.0 and tiles[0].below == 0.0 and is_equal_approx(tiles[0].row_top, 0.0)
		and is_equal_approx(tiles[0].row_bottom, ts.y - 1.0), "BACKDROP LAYERS: unmoved, one screen-wide tile that reaches neither above nor below")
	tiles = Art.layer_tiles(ts, whole, rect, Rect2(-300.0, -200.0, 1880.0, 1000.0))
	_check(tiles.size() == 3 and tiles[0].rect.position.x == -1280.0 and tiles[2].rect.position.x == 1280.0 and tiles[1].rect == rect
		and is_equal_approx(tiles[1].above, 200.0) and is_equal_approx(tiles[1].below, 80.0) and tiles[0].above == 200.0,
		"BACKDROP LAYERS: a cover reaching 300 px left, 200 px up and 80 px below the screen is tiled with a copy on each side and the edge rows drawn on above and below")
	_check(is_equal_approx(tiles[1].row_top, 0.0) and is_equal_approx(tiles[1].row_bottom, ts.y - 1.0), "BACKDROP LAYERS: the strips sample the picture's own top and bottom rows")
	# cover 裁掉上下的(图比屏幕"高"): 取露出来的那一段的头尾
	tiles = Art.layer_tiles(Vector2(1920.0, 1440.0), Rect2(0.0, 0.0, 1920.0, 1440.0), rect, rect, "cover")
	_check(tiles.size() == 1 and is_equal_approx(tiles[0].row_top, 180.0) and is_equal_approx(tiles[0].row_bottom, 1259.0),
		"BACKDROP LAYERS: a 4:3 picture covering a 16:9 screen is cropped top and bottom - the strips continue from the first and last rows actually shown")
	tiles = Art.layer_tiles(ts, Rect2(640.0, 360.0, 1280.0, 720.0), rect, Rect2(-1280.0, 0.0, 3840.0, 720.0))
	_check(tiles.size() == 3 and tiles[0].rect.position.x == -1280.0 and is_equal_approx(tiles[0].row_top, 360.0) and is_equal_approx(tiles[0].row_bottom, 1079.0) and tiles[0].above == 0.0,
		"BACKDROP LAYERS: a region of the picture is laid the same way (the rows are inside the region)")
	_check(Art.layer_tiles(ts, whole, Rect2(), rect).is_empty() and Art.layer_tiles(Vector2.ZERO, whole, rect, rect).is_empty(), "BACKDROP LAYERS: no rect or no picture, no tiles")
	_check(Art.placed(ts, rect) == rect and Art.placed(Vector2(1920.0, 1440.0), rect, "cover") == Rect2(0.0, -120.0, 1280.0, 960.0),
		"BACKDROP LAYERS: a picture covering a rect is drawn bigger than the rect, centred - anything else exactly on it")

	# 游戏里的场地: 视差层的摆法; 背景写了几层的也交到场地上
	var main := await _spawn_main()
	var arena := _room(main).arena
	var rig := _game(main).camera
	var visible: Rect2 = arena._visible_rect_local()
	var l1: Dictionary = arena._layer(1.0, visible)
	var l5: Dictionary = arena._layer(0.5, visible)
	_check(l1.off == Vector2.ZERO and l1.s == 1.0 and l1.cover == visible and l5.off == Vector2.ZERO and l5.s == 1.0 and l5.cover == visible and l1.anchor == visible.get_center(),
		"PARALLAX LAYERS: with the camera on the room's centre every layer is drawn unmoved and unscaled, covering the visible rect")
	rig.pin(1.2)
	rig.focus = Vector2(700.0, 400.0)
	await _step(2)
	visible = arena._visible_rect_local()
	l5 = arena._layer(0.5, visible)
	l1 = arena._layer(1.0, visible)
	var far: Dictionary = arena._layer(0.0, visible)
	_check(rig.global_position == Vector2(700.0, 400.0) and l5.off == Vector2(-30.0, -20.0) and is_equal_approx(l5.s, 1.1 / 1.2) and (l5.cover as Rect2).grow(0.01).encloses(visible)
		and l1.off == Vector2.ZERO and l1.s == 1.0 and l1.cover == visible,
		"PARALLAX LAYERS: the camera 60 right / 40 below the room's centre at x1.2 - a layer halfway back is drawn 30 / 20 px the other way, at 1.1 / 1.2, over a range that still covers the view")
	_check(far.off == Vector2(-60.0, -40.0) and is_equal_approx(far.s, 1.0 / 1.2) and (far.cover as Rect2).size.x > visible.size.x,
		"PARALLAX LAYERS: a screen-pinned layer moves the whole way and is drawn at 1 / 1.2 - it stays put on screen")
	var probe := Art.parse_backdrop({"layers": [{"image": sky, "depth": 0.2}, {"image": sky, "depth": 1}], "parts": ["sky"]}, "probe", _quiet())
	arena.bg = probe
	_check(arena.bg.layers.size() == 2 and arena._bg_replaces("sky") and not arena._bg_replaces("ground"), "PARALLAX LAYERS: a layered backdrop is handed to the arena; parts apply to the whole stack")
	_check(Arena.HILL_FAR_DEPTH < Arena.HILL_NEAR_DEPTH and Arena.HILL_NEAR_DEPTH < 1.0 and Arena.HAZE > 0.0 and Arena.HAZE < 1.0,
		"PARALLAX LAYERS: the program-drawn hills are layered too - far hills behind near ones, haze over the far hills (the dungeon wall stays one pinned plane)")
	await _drop(main)


## 镜头现在合不合规矩: 画面(按现在的倍数)在 frame 里(上沿越过 TOP_BLEED 的不算破)、人物的全身在画面里(头顶离上沿 32、脚底离底边 100——压不着底部那一排界面,
## 左右各留 100)
func _camera_ok(rig: CameraRig, frame: Rect2, player: Entity) -> bool:
	var view := rig.view_rect()
	var inside := view.position.x >= frame.position.x - 0.01 and view.end.x <= frame.end.x + 0.01 and view.end.y <= frame.end.y + 0.01 \
		and view.position.y >= frame.position.y - CameraRig.TOP_BLEED - 0.01
	var top := (player.global_position.y - GameData.CHAR_TALL - player.height - view.position.y) * rig.zoom.x
	var feet := (player.global_position.y - view.position.y) * rig.zoom.x
	var x := (player.global_position.x - view.position.x) * rig.zoom.x
	return inside and top >= 32.0 and feet <= UNIT.y - 100.0 and x >= 100.0 and x <= UNIT.x - 100.0
