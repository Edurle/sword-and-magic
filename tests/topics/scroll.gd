extends "res://tests/harness.gd"
## 检查真实场景的墙脚覆盖、卷动差速和关闭视差。着色器的采样和交界另看 paving 实机镜头。
func _test_stage_scroll() -> void:
	var scenes: Array[Dictionary] = []
	for place in TownDB.start_town().places:
		scenes.append(RealmArt.find("town", place.id))
	for area: GameData.AreaDef in WorldDB.areas():
		for kind in ["normal", "boss"]:
			scenes.append(RealmArt.room(area.id, kind))
	for kind in ["normal", "boss"]:
		scenes.append(RealmArt.room("zephyr", kind, "echo_gorge"))
	var street := Rect2(-96, -336, 3840, 1440)
	var frame := Rect2(-96, -336, 1280, 720)
	var visible := Rect2(-96, -480.25, 3840, 1584.25)
	var valid := true
	var windows := 0
	var arms := 0
	var arches := 0
	var joins := true
	var bounded := true
	var anchored := true
	var cuts := true
	for scene in scenes:
		var piece := RealmArt.crop(scene)
		var spec: Dictionary = scene.get("scroll", {})
		var wall := StageScroll.new()
		if spec.is_empty() or piece == null or not wall.build(scene, street):
			valid = false
			wall.free()
			continue
		wall.follow(frame, visible, true)
		var area := piece.region
		var source: Vector4 = wall.material.get_shader_parameter("wall")
		var base: Vector2 = wall.material.get_shader_parameter("apron")
		joins = joins and wall.show_behind_parent and source == Vector4(area.position.x, area.position.y, area.size.x, scene.wall) \
			and wall._panel.position == visible.position and wall._panel.size.x == street.size.x and wall._panel.end.y == base.x \
			and base.x >= 8 and base.y == area.size.y - scene.wall
		if spec.has("wings"):
			arms += 1
			if wall.material.get_shader_parameter("arcade"):
				arches += 1
			var edges: Vector4 = wall.material.get_shader_parameter("wings")
			cuts = cuts and 0 <= edges.x and edges.x < edges.y and edges.y < 0.5 and edges.z > 0.5 and edges.z < edges.w and edges.w <= 1
		if spec.has("vista"):
			windows += 1
			var v: Vector4 = wall.material.get_shader_parameter("vista")
			cuts = cuts and v.z > 0 and v.w > 0 and v.x > v.z and v.x + v.z <= 1 and v.y > v.w and v.y + v.w <= 1
		var left := StageScroll.layout(street, frame, spec, true)
		var right := StageScroll.layout(street, Rect2(2464, -336, 1280, 720), spec, true)
		var mid := StageScroll.layout(street, Rect2(1184, -336, 1280, 720), spec, true)
		bounded = bounded and spec.speed >= 0.82 and spec.speed <= 0.9 and left.is_equal_approx(-right) and mid == Vector2.ZERO \
			and is_equal_approx(right.x, 1280.0 * (1.0 - float(spec.speed))) and right.x <= 231 and (right.y == 12.0 if spec.has("vista") else right.y == 0.0)
		for width: float in [800.0, 1066.7, 1280.0, 1505.9, 4100.0]:
			var x := street.end.x - width
			var edge := StageScroll.layout(street, Rect2(x, -396, width, 720), spec, true)
			var past := StageScroll.layout(street, Rect2(x + 500, -200, width, 720), spec, true)
			anchored = anchored and edge.is_equal_approx(past) and StageScroll.layout(street, Rect2(x, -200, width, 720), spec, false) == Vector2.ZERO
		wall.free()
	_check(valid and scenes.size() == 25, "SCROLL: all streets and area variants build one uninterrupted wall including the rail")
	_check(joins, "SCROLL: the same atlas covers the raised ceiling, the full room width and an overlapping strip below the floor line")
	_check(cuts and windows == 3 and arms == 16 and arches == 2, "SCROLL: architectural wings stay on their own side of each landmark and each vista fits its frame")
	_check(bounded, "SCROLL: lateral motion is symmetrical, within 18 percent of the floor, with at most twelve extra units of distant drift")
	_check(anchored, "SCROLL: motion clamps at both ends and disabling parallax locks all layers even while zoomed")
	var hall := RealmArt.room("zephyr", "boss", "echo_gorge")
	var board := StageScroll.new()
	var built := board.build(hall, frame)
	board.follow(Rect2(204, -190, 980, 540), frame, true)
	var shift: Vector2 = board.material.get_shader_parameter("shift")
	var span: Vector2 = board.material.get_shader_parameter("span")
	var zoomed := StageScroll.layout(frame, Rect2(204, -336, 980, 540), hall.scroll, true)
	var clamp_extreme := StageScroll.layout(frame, Rect2(204, -336, 980, 540), {"speed": -1}, true)
	_check(built and shift == zoomed and is_equal_approx(shift.x, 150.0 * (1.0 - float(hall.scroll.speed))) and is_equal_approx(shift.y, 6.75) \
		and span == Vector2(1280, 336) and is_equal_approx(clamp_extreme.x, 27.0),
		"SCROLL: single-screen zoom changes only the horizontal sample with capped depth and no second scale")
	board.free()
	var bad := StageScroll.new()
	var wrong := hall.duplicate(true)
	wrong.scroll.wings = [1, 2]
	_check(not bad.build(wrong, frame), "SCROLL: malformed side bands fall back to the old wall without suppressing the floor")
	wrong.scroll.wings = [72, 72, 1098, 1415]
	_check(not bad.build(wrong, street), "SCROLL: a zero-width repeat cannot reach the wall shader")
	bad.free()
	_check_sylvana_art(street, frame)

## 翠郁大陆每座地牢有两幅主景。侧景随宽度选用，首领镶纹以可走区为准。
func _check_sylvana_art(street: Rect2, frame: Rect2) -> void:
	var paintings := {}
	var annexes := {}
	var piers := {}
	var crests := {}
	var plain := true
	var stone := true
	var roofs := true
	for def: GameData.DungeonDef in WorldDB.area("sylvana").dungeons:
		for kind: String in ["normal", "boss"]:
			var scene := RealmArt.room("sylvana", kind, def.id)
			var wall := StageScroll.new()
			var floor_map := StageFloor.new()
			var piece := RealmArt.crop(scene)
			if piece != null and wall.build(scene, street) and floor_map.build(scene, street):
				roofs = roofs and wall.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				var swatch: Vector4 = floor_map.material.get_shader_parameter("light_rect")
				if swatch.w >= 20 and wall.material.get_shader_parameter("haze") > 0.0:
					paintings[[piece.atlas, piece.region]] = true
				stone = stone and floor_map.material.get_shader_parameter("stone_tone") == Color.from_string(scene.get("stone", ""), Color.BLACK) \
					and floor_map.material.get_shader_parameter("foliage") == Color.from_string(scene.get("litter", ""), Color.BLACK)
				if kind == "normal":
					for key: String in ["annex", "pier"]:
						var panel := RealmArt.crop(scene.scroll.get(key, {}))
						if panel == null:
							continue
						var box := panel.region
						if wall.material.get_shader_parameter(key) == panel.atlas and wall.material.get_shader_parameter(key + "_rect") == Vector4(box.position.x, box.position.y, box.size.x, box.size.y):
							var parts := annexes if key == "annex" else piers
							parts[[panel.atlas, box]] = true
					plain = plain and floor_map.material.get_shader_parameter("mosaic") == null
				else:
					var crest := RealmArt.crop(scene.get("crest", {}))
					if crest != null and floor_map.material.get_shader_parameter("mosaic") == crest.atlas \
							and floor_map.material.get_shader_parameter("seal") == Vector3(1920, 488, 752):
						var box := crest.region
						if floor_map.material.get_shader_parameter("inset") == Vector4(box.position.x, box.position.y, box.size.x, box.size.y):
							crests[box] = true
			wall.free()
			floor_map.free()
	_check(roofs, "SYLVANA: panorama ceilings use mip filtering on both path and boss walls")
	_check(paintings.size() == 16 and stone, "SYLVANA: distinct path and boss paintings leave room for matching stone light and litter")
	_check(annexes.size() == 8 and piers.size() == 8, "SYLVANA: each long path binds its own side view and matching pillar")
	_check(plain and crests.size() == 8, "SYLVANA: only bosses have inlays and each sits in the middle of the playable floor")
	var lake := RealmArt.room("sylvana", "normal", "still_lake").duplicate(true)
	var short_wall := StageScroll.new()
	var skip := short_wall.build(lake, frame) and short_wall.material.get_shader_parameter("annex") == null
	lake.scroll.erase("pier")
	var incomplete := StageScroll.new()
	_check(skip and incomplete.build(lake, street) and incomplete.material.get_shader_parameter("annex") == null,
		"SYLVANA: single screens and missing pillars keep the original continuous wall")
	short_wall.free()
	incomplete.free()
