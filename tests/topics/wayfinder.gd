extends "res://tests/harness.gd"
## 游戏与调试面板都用场景裁区，小房间也不改回色块。切房逐帧看遮罩、构图和解锁。

func _test_chart_rules() -> void:
	var good := true
	var streets := TownDB.start_town().places
	for place in streets:
		var original := RealmArt.find("town", place.id)
		var image := QuestChart.landmark(original)
		if image == null:
			good = false
			break
		var box := RealmArt.crop(original).region
		good = good and box.encloses(image.region) and image.region.size.x == image.region.size.y and image.region.position.y == box.position.y
	_check(good and streets.size() == 9, "CHART: nine town landmarks use square cuts from the skyline, leaving the source untouched")
	var map := Minimap.new()
	var dungeon := Dungeon.new()
	map.dungeon = dungeon
	var count := 0
	var art_ok := true
	var cached := true
	for area in WorldDB.areas():
		for def in area.dungeons:
			dungeon.def = def
			count += 1
			for kind: String in RoomDef.KIND_NAMES:
				var image := map.picture(kind)
				var src := RealmArt.crop(RealmArt.room(area.id, kind, def.id))
				art_ok = art_ok and image != null and src != null and image.atlas == src.atlas and src.region.encloses(image.region)
				cached = cached and image == map.picture(kind)
	_check(art_ok and count == 56, "CHART: all five room types in all 56 dungeons reference their own backdrop or their region")
	_check(cached and map.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "CHART: repeated tiles share filtered thumbnails")
	dungeon.def = WorldDB.dungeon("forest_trail")
	var a := map.picture("normal", 0)
	var b := map.picture("normal", 2)
	_check(a != null and b != null and a.atlas == b.atlas and a.region.position.x < b.region.position.x,
		"CHART: neighbours can show different landmarks of the same room scene")
	dungeon.def = null
	_check(map.picture("normal") == null, "CHART: a custom dungeon never inherits art from a previous visit")
	map.free()
	dungeon.free()

	const HUD = preload("res://scripts/hud.gd")
	var panel := Rect2(970, 16, 290, 130)
	var figure := Rect2(1060, 95, 150, 345)
	var outside := Vector2(300, 200)
	var overlap := HUD.map_opacity(panel, figure, outside)
	var near := HUD.map_opacity(panel, Rect2(1060, 177, 150, 345), outside)
	_check(overlap < 0.2 and near > overlap and near < 1.0 and HUD.map_opacity(panel, Rect2(10, 90, 150, 345), outside) == 1.0,
		"CHART: the panel fades over the hero and returns to full opacity away from the edge")
	_check(HUD.map_opacity(panel, Rect2(780, 95, 250, 345), outside) == 1.0, "CHART: the edge of a cape does not hide the map while running")
	_check(HUD.map_opacity(panel, figure, panel.get_center()) == 1.0, "CHART: pointing at an obscured map restores full detail")
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn_main()
	var d := _dungeon(main)
	var hud := main.get_node("HUD")
	var mini: Minimap = hud._minimap
	await _mouse_move(Vector2(360, 420))
	await _step(4)
	var resting: Rect2 = hud.status_panel().get_global_rect()
	await _mouse_move(mini.get_global_rect().get_center())
	await _step(6)
	var large: Rect2 = hud.status_panel().get_global_rect()
	_check(large.size.y > resting.size.y + 50.0 and absf(large.end.x - resting.end.x) < 0.01 and mini.size == Vector2(220, 150),
		"CHART: hovering enlarges the map in place without moving its right edge (%s, %s)" % [resting, large])
	await _mouse_move(Vector2(360, 420))
	await _step(6)
	var small: Rect2 = hud.status_panel().get_global_rect()
	_check(resting == small and small.end.y <= 115 and mini.size == Vector2(128, 78),
		"CHART: leaving restores the compact battle footprint (%s)" % small)
	var enemy := _spawn_monster(main, "ogre", Vector2(960, 418))
	enemy.rank = Monster.Rank.BOSS
	d.room.monsters.append(enemy)
	await _step(4)
	await _mouse_move(mini.get_global_rect().get_center())
	await _step(8)
	var boss_panel: Rect2 = hud.status_panel().get_global_rect()
	var hp: Rect2 = hud.big_bar().get_global_rect()
	_check(hud.big_bar().visible and boss_panel.position.x > hp.end.x and boss_panel.size.y == large.size.y,
		"CHART: the expanded view leaves room for the boss health bar (%s, %s)" % [boss_panel, hp])
	await _mouse_move(Vector2(360, 420))
	await _step(6)
	var boss := Vector2i(2, 1)
	var plan := DungeonLayout.from_rooms([RoomDef.new(START, Vector2i(2, 2)), RoomDef.new(Vector2i(2, 0)),
		RoomDef.new(boss, Vector2i.ONE, RoomDef.Kind.BOSS)], START, boss)
	var right := DungeonLayout.Dir.RIGHT
	plan.add_door(START, right, Vector2i(2, 0), 464.0 / 720.0)
	plan.add_door(START, right, boss, 1184.0 / 720.0)
	d.build(plan)
	await _step(2)
	_check(mini.onward() == boss and d.room.arena.guided(right, 1), "CHART: the lower gate, not the first gate on that wall, leads onward")
	d.room.arena.doors_locked = true
	_check(mini.onward() == START, "CHART: no active bearing through a locked door")
	d.room.arena.doors_locked = false
	d.transitioning = true
	_check(mini.onward() == START, "CHART: hide the bearing during the crossing")
	d.transitioning = false
	await _drop(main)
	Game.dev_mode = dev

func _test_camera_crossing() -> void:
	var main := await _spawn()
	var game := _game(main)
	var town := game.place as PlaceMap
	var cam := game.camera
	await _settle(main)
	var old := cam.global_position
	var street := town.current.world
	var count := street.get_child_count()
	town._travel(DungeonLayout.Dir.RIGHT)
	await _step(3)
	_check(town.transitioning and game.player.input_locked and cam.global_position == old and cam._veil != null
		and cam._veil.visible and cam._veil.modulate.a > 0.0 and cam._veil.modulate.a < 1.0, "CROSSING: outgoing street holds still as the world fades")
	_check(street.get_child_count() == count and game.player.get_parent() == town.current.world,
		"CROSSING: only the portrait stays behind at the old door while the live player has already arrived")
	await _step(10)
	_check(town.transitioning and cam.global_position == cam.target_center() and cam.global_position != old
		and cam._veil != null and cam._veil.modulate.a > 0.0 and cam._veil.modulate.a < 1.0, "CROSSING: incoming street already framed during reveal")
	await _step(14)
	_check(not town.transitioning and not game.player.input_locked and not cam.sliding and cam._veil != null and not cam._veil.visible,
		"CROSSING: no extra input delay, veil or lock after the street change")
	_check(street.get_child_count() == count - 1, "CROSSING: no old portrait is left behind after arrival")
	await _drop(main)

	cam = CameraRig.new()
	add_child(cam)
	var unit := CameraRig.UNIT
	cam.set_frame(Rect2(Vector2.ZERO, unit * 2.0))
	cam.unpin()
	cam.set_mode(CameraRig.Mode.SWARM)
	await _step(30)
	cam.focus_on(unit)
	var start := cam.global_position
	var far := Rect2(unit * 3.0, unit)
	cam.set_frame(far)
	var foot := far.position + Vector2(180, 464)
	var zone := PlaceMap.DEAD_ZONE
	var results: Array[int] = []
	cam.slide_done.connect(func() -> void: results.append(1))
	cam.cross_door(foot, zone, 0.3)
	var still := true
	var covered := false
	var landed := Vector2.ZERO
	for i in 24:
		await _step(1)
		if cam.global_position != start and landed == Vector2.ZERO:
			landed = cam.global_position
			covered = cam._veil != null and cam._veil.visible and cam._veil.modulate.a >= 0.999
		still = still and (cam.global_position == start or cam.global_position == landed)
	_check(still and covered and landed != Vector2.ZERO, "CROSSING: a distant door changes camera centre exactly once, under full cover")
	_check(cam.mode == CameraRig.Mode.EXPLORE and is_equal_approx(cam.zoom.x, CameraRig.ZOOM[CameraRig.Mode.EXPLORE])
		and far.encloses(cam.view_rect().grow(-0.1)) and cam.view_rect().has_point(foot) and results.size() == 1,
		"CROSSING: a single-screen destination immediately fits both feet and floor after swarm zoom")
	cam.cross_door(far.get_center(), zone, 0.3)
	await _step(3)
	cam.focus_on(foot)
	await _step(22)
	_check(results.size() == 2 and not cam.sliding and cam._veil != null and not cam._veil.visible and cam.focus == foot,
		"CROSSING: interruption wakes the waiter once and cancels the old landing")
	cam.pin(1.0)
	cam.cross_door(far.get_center(), zone, 0.0)
	_check(cam.global_position == far.get_center() and cam.zoom == Vector2.ONE and not cam.sliding and results.size() == 2,
		"CROSSING: zero duration honours a pinned zoom and skips the transition")
	cam.queue_free()
	await _step(2)
