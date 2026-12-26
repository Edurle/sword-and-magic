extends "res://tests/harness.gd"

## 用实际房间、立绘和技能核对送到画面层的几何。像素效果在 sightlines、sylvana 镜头对照。
func _test_readability() -> void:
	var main := await _spawn_main()
	await _clear_field(main)
	var room := _room(main)
	var p := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	for other in battle.obstacles:
		other.position = Vector2(-2000, -2000)
	var logs := Obstacle.new()
	logs.size = Vector2(374, 80)
	logs.position = Vector2(198, 460)
	logs.set_masonry("hive_logs")
	room.world.add_child(logs)
	var stone := logs.footprint()
	var start := room.to_global(Vector2(415, 418))
	p.reset(start)
	var m := _spawn_monster(main, "bog_mauler", Vector2(845, 416))
	m.arena = room.arena
	p._show_still(RealmArt.find("actors", "warrioress"))
	m._show_still(RealmArt.enemy("sylvana", m.def.id))
	await _step(3)
	var mat := logs.material as ShaderMaterial
	_check(mat != null and mat.get_shader_parameter("count") == 1 and stone == logs.footprint() and battle.obstacles.has(logs) \
		and p.global_position == start, "SIGHT: a real foreground block reveals a hero without moving either body or changing collision")
	_check(p._rim == Entity.Rim.HERO and m._rim == Entity.Rim.FOE and p._flash_mat.get_shader_parameter("rim") == Entity.Rim.HERO,
		"SIGHT: the two sides have distinct dungeon rims")
	var atlas := m._still.texture as AtlasTexture
	var pixel: Vector2 = m._flash_mat.get_shader_parameter("ink_step")
	var uv: Vector4 = m._flash_mat.get_shader_parameter("ink_uv")
	var span := atlas.atlas.get_size()
	_check((pixel * span * m._still.scale).is_equal_approx(Vector2.ONE) and (Vector2(uv.x, uv.y) * span).is_equal_approx(atlas.region.position) \
		and (Vector2(uv.z, uv.w) * span).is_equal_approx(atlas.region.end), "SIGHT: rim width uses world pixels and the current illustration crop")
	var original := m.cover_body().get_center().x - m.global_position.x
	m.facing *= -1
	m._align_still()
	_check(not is_zero_approx(original) and is_equal_approx(m.global_position.x - m.cover_body().get_center().x, original),
		"SIGHT: flipping an off-center creature mirrors its visible center")
	p.height = 190
	p._sync_visual()
	logs.update_cover(battle.entities)
	_check(logs.material == null and is_equal_approx(p.cover_body().end.y, start.y - 190), "SIGHT: a jump clear of the prop restores it before landing")
	p.reset(room.to_global(Vector2(415, 580)))
	await _step(3)
	_check(logs.material == null, "SIGHT: a hero standing in front does not fade the prop behind their torso")
	p.reset(start)
	m.reset(room.to_global(Vector2(329, 413)))
	await _step(3)
	_check(mat != null and logs.material == mat and mat.get_shader_parameter("count") == 2, "SIGHT: two overlapping actors open independent windows in a shared prop")
	var crowded: Array[Entity] = []
	crowded.resize(Obstacle.MAX_COVERS)
	crowded.fill(m)
	crowded.append(p)
	logs.update_cover(crowded)
	var bodies: PackedVector4Array = mat.get_shader_parameter("bodies") if mat != null else PackedVector4Array()
	_check(bodies.size() == Obstacle.MAX_COVERS and bodies[-1].x == logs.to_local(p.cover_body().get_center()).x,
		"SIGHT: the player keeps a window even when the prop is crowded")
	m.hide()
	logs.update_cover(battle.entities)
	_check(mat != null and mat.get_shader_parameter("count") == 1, "SIGHT: hidden actors do not cut holes")
	m.show()
	m.reset(room.to_global(Vector2(845, 416)))
	m.facing = -1
	var began := m._use_move(p)
	await _step(4)
	var mark := m._warning
	_check(began and m._rim == Entity.Rim.CAST and mat != null and mat.get_shader_parameter("danger_count") == 1,
		"SIGHT: a timed rush exposes the part of the warning behind a prop")
	if is_instance_valid(mark):
		var area := mark._shape
		var box := area.world_rect(mark.global_position, -1)
		var strip := mark.sweep(0.25)
		var zones: PackedVector4Array = mat.get_shader_parameter("dangers") if mat != null else PackedVector4Array()
		_check(not zones.is_empty() and zones[0].z > 0 and mark.danger_rect() == box and is_equal_approx(strip.size.x, box.size.x * 0.25) \
			and is_equal_approx(strip.end.x + mark.global_position.x, box.end.x), "SIGHT: a left-facing sweep starts at the right edge of the real rectangle")
		m.facing = 1
		_check(mark.sweep(0.25).position == area.world_rect(Vector2.ZERO, 1).position, "SIGHT: a right-facing sweep starts at the left edge")
	m.cancel_attack()
	await _step(3)
	_check(m._rim == Entity.Rim.FOE and mat != null and mat.get_shader_parameter("danger_count") == 0,
		"SIGHT: interrupting a cast clears its accent and window while the hero still stands behind cover")
	await _clear_field(main)
	var moth := _spawn_monster(main, "spore_moth", Vector2(960, 418))
	moth.arena = room.arena
	began = moth._use_move(p)
	p.reset(room.to_global(Vector2(715, 580)))
	await _step(4)
	var circles: PackedVector4Array = mat.get_shader_parameter("dangers") if mat != null else PackedVector4Array()
	_check(began and logs.material == mat and not circles.is_empty() and circles[0].z < 0 and circles[0].w > 0 \
		and logs.to_global(Vector2(circles[0].x, circles[0].y)).is_equal_approx(start),
		"SIGHT: an elliptical cast opens at the locked point even after the target walks away")
	await _clear_field(main)
	var bard := _spawn_monster(main, "bark_cantor", Vector2(415, 418))
	bard.arena = room.arena
	bard._show_still(RealmArt.enemy("sylvana", bard.def.id))
	began = bard._use_move(p)
	await _step(4)
	_check(began and bard._rim == Entity.Rim.WARD and is_instance_valid(bard._warning) and not bard._warning.danger_rect().has_area(),
		"SIGHT: a friendly ward gets a distinct accent and does not clear cover as a hostile area")
	bard._show_still({})
	_check(bard._rim == Entity.Rim.NONE and bard.cover_body() == bard.bounds, "SIGHT: leaving illustration mode restores the normal bounds and shader")
	p.arena = null
	p._process(0.0)
	_check(p._rim == Entity.Rim.NONE, "SIGHT: leaving the dungeon turns off the hero rim")
	p.arena = room.arena
	logs.set_masonry("")
	_check(logs.material == null, "SIGHT: changing to plain scenery discards the cover material")
	await _drop(main)
