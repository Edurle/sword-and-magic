extends "res://tests/harness.gd"
## 检查实际房间的远近层、取景和借景范围。无头下的检查与画面共用布局计算。

func _test_stage_scroll() -> void:
	var scenes: Array[Dictionary] = []
	for place in TownDB.start_town().places:
		scenes.append(RealmArt.find("town", place.id))
	for area: GameData.AreaDef in WorldDB.areas():
		for kind in ["normal", "boss"]:
			scenes.append(RealmArt.room(area.id, kind))
	for kind in ["normal", "boss"]:
		scenes.append(RealmArt.room("zephyr", kind, "echo_gorge"))
	var rails := 0
	var views := 0
	var crops := true
	var masks := true
	var frame := Rect2(-96, -336, 1280, 720)
	for scene in scenes:
		var piece := RealmArt.crop(scene)
		var spec: Dictionary = scene.get("scroll", {})
		if piece == null or spec.is_empty() or not (spec.get("near", 0.0) > spec.get("far", 0.0) and spec.get("far", 0.0) > 0.0):
			crops = false
			continue
		var wall := Rect2(piece.region.position, Vector2(piece.region.size.x, scene.wall))
		var plan := StageScroll.layout(wall, frame, frame, spec)
		var bar: Rect2 = plan.bar
		var body: Rect2 = plan.body
		var src: Rect2 = plan.source
		crops = crops and wall.encloses(src) and src.position == wall.position and is_equal_approx(body.end.y, bar.position.y) \
			and is_zero_approx(bar.end.y) and is_equal_approx(body.size.x, frame.size.x) and is_equal_approx(body.position.y, frame.position.y)
		if bar.has_area():
			rails += 1
			crops = crops and src.size.y == wall.size.y - spec.rail - spec.trim and is_equal_approx(bar.size.y, 336 * spec.rail / wall.size.y)
			for cap: Array in spec.get("caps", []):
				crops = crops and cap[0] >= 0 and cap[0] + cap[1] <= wall.size.x and cap[2] <= spec.trim
				if cap.size() > 3:
					crops = crops and cap[3] >= 0 and cap[3] + cap[1] <= wall.size.x
		if spec.has("vista"):
			views += 1
			var picture := RealmArt.crop(spec.vista)
			var mask: Array = spec.vista.mask
			var points := PackedVector2Array()
			for i in range(0, mask.size(), 2):
				var point := Vector2(mask[i], mask[i + 1])
				points.append(point)
				masks = masks and point == point.clamp(Vector2.ZERO, src.size)
			masks = masks and not Geometry2D.triangulate_polygon(points).is_empty() and picture != null \
				and picture.region.position.x >= spec.vista.travel and picture.region.end.x + spec.vista.travel <= picture.atlas.get_width()
	_check(crops and scenes.size() == 25 and rails == 24, "SCROLL: all town and dungeon walls meet the floor at the same horizon and use their own atlas regions")
	_check(masks and views == 3, "SCROLL: all three vistas fit their apertures and their source sheet at both extremes")

	var hall := RealmArt.room("zephyr", "boss", "echo_gorge")
	var roof := Rect2(0, 0, 1672, 434)
	var config: Dictionary = hall.get("scroll", {})
	var street := Rect2(-96, -336, 3840, 1440)
	var stable := true
	var guard := true
	for width in [800.0, 1066.7, 1280.0, 1505.9, 4100.0]:
		for x in range(-300, 3800, 131):
			var screen := Rect2(x, -450, width, 800)
			var actual := screen.intersection(street)
			if not actual.has_area():
				continue
			var plan := StageScroll.layout(roof, street, screen, config)
			var body: Rect2 = plan.body
			var cover: Rect2 = plan.cover
			if screen.end.x > street.end.x:
				var at_edge := Rect2(street.end.x - width, screen.position.y, width, screen.size.y)
				var locked := StageScroll.layout(roof, street, at_edge, config)
				stable = stable and body.is_equal_approx(locked.body)
			stable = stable and body.position.x <= actual.position.x + 0.01 and body.end.x >= actual.end.x - 0.01 \
				and body.position.y <= street.position.y + 0.01 and is_equal_approx(body.end.y, plan.bar.position.y)
			guard = guard and street.grow(0.01).encloses(cover) and cover.grow(0.01).encloses(actual.grow_individual(64, 0, 64, 0).intersection(street))
	_check(stable, "SCROLL: jumps, closeups and wide cameras never uncover the back wall")
	_check(guard, "SCROLL: moving rail has camera shake margins clipped to the current room")
	var first := StageScroll.layout(roof, street, frame, config)
	var last := StageScroll.layout(roof, street, Rect2(2464, -336, 1280, 720), config)
	var mid := StageScroll.layout(roof, street, Rect2(1184, -336, 1280, 720), config)
	_check(is_equal_approx(first.body.position.x, street.position.x) and is_equal_approx(last.body.end.x, street.end.x) \
		and is_equal_approx(mid.body.get_center().x, street.get_center().x) and mid.body.size.x <= 1500,
		"SCROLL: the bell appears once without tiling or stretching to the length of the room")
	_check(first.vista_dx > 0 and last.vista_dx == -first.vista_dx and first.vista_dx <= config.get("vista", {}).get("travel", 0) \
		and is_zero_approx(mid.vista_dx), "SCROLL: the landscape moves behind the window in the correct direction and stays inside the sample")
	var left := StageScroll.layout(roof, frame, Rect2(-96, -336, 980, 720), config)
	var right := StageScroll.layout(roof, frame, Rect2(204, -336, 980, 720), config)
	var rail_move: float = 300 - (right.bar.position.x - left.bar.position.x)
	var wall_move: float = 300 - (right.body.position.x - left.body.position.x)
	_check(is_equal_approx(rail_move, 300 * config.get("near", 0.0)) and is_equal_approx(wall_move, 300 * config.get("far", 0.0)) \
		and rail_move > wall_move and wall_move > 0.0, "SCROLL: zooming into a single room still separates the columns and the rail")
	var plaza: Dictionary = RealmArt.find("town", "market_square").get("scroll", {})
	var gate := StageScroll.layout(Rect2(0, 0, 1672, 455), frame, Rect2(-96, -336, 980, 720), plaza)
	_check(not gate.bar.has_area() and is_equal_approx(gate.body.position.x, -96.0 - 150.0 * (1.0 - float(plaza.get("near", 0.0)))) \
		and gate.vista_dx > 0.0, "SCROLL: the town gate frames its own moving valley without painting a rail over the street")
