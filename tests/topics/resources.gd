extends "res://tests/harness.gd"
## 测试的主题之一: 资源接入(画面 / 障碍物 / 陷阱 / 特效 / 音频 / 界面皮肤)。
## 共用的辅助函数在 tests/harness.gd(这个文件继承它); 新加的测试写在这里, 再到 tests/run_tests.gd 的 SUITE 里登记。

## 一个画面比例是不是"老的值 x k"(配置里的像素值放大之后写成两位小数, 所以留 0.01 的余量)
func _about_k(value: Vector2, old: float) -> bool:
	var want := old * GameData.PLACEHOLDER_SCALE
	return absf(value.x - want) < 0.01 and absf(value.y - want) < 0.01

## FX 层里的特效(ArtFx)有哪些
func _art_fx(main: Node2D) -> Array:
	var out: Array = []
	for f in main.get_node("FX").get_children():
		if f is ArtFx:
			out.append(f)
	return out

## FX 层里有几个某种程序画的特效(DebrisFx / SlashFx / RingFx)
func _fx_count(main: Node2D, kind: Variant) -> int:
	var n := 0
	for f in main.get_node("FX").get_children():
		if is_instance_of(f, kind):
			n += 1
	return n

func _test_art() -> void:
	var errs: Array = []
	var plain := _art_of("res://assets/props/signboard.png", errs)
	_check(errs.is_empty() and str(plain.kind) == "image" and str(plain.path) == "res://assets/props/signboard.png" and not plain.has("region")
		and plain.offset == Vector2.ZERO and plain.scale == Vector2.ONE and not plain.flip and plain.tint == Color.WHITE and plain.alpha == 1.0 and plain.z == 0
		and str(plain.anchor) == "bottom" and Art.parse(null, "probe", _quiet()).is_empty(),
		"ART: a path is a picture and everything not written takes its default - no offset, scale 1, not flipped, untinted, opaque, standing on the origin; nothing written is an empty visual and no error")
	var full := _art_of({"image": "res://assets/traps/spikes.png", "region": [72, 0, 72, 40], "offset": [3, -4], "scale": [2.0, 0.5], "flip": true,
		"tint": "#ff8000", "alpha": 0.5, "z": 2, "anchor": "center"}, errs)
	_check(errs.is_empty() and full.region == Rect2(72, 0, 72, 40) and full.offset == Vector2(3, -4) and full.scale == Vector2(2.0, 0.5) and full.flip
		and full.tint == Color("ff8000") and full.alpha == 0.5 and full.z == 2 and str(full.anchor) == "center",
		"ART: an object names a region of a picture and carries the keys every visual may have")
	var sheet := _art_of({"sheet": "res://assets/fx/spark.png", "frame": [48, 48], "fps": 20, "loop": false, "scale": 2}, errs)
	_check(errs.is_empty() and str(sheet.kind) == "sheet" and sheet.frame == Vector2(48, 48) and sheet.frames == 6 and sheet.fps == 20.0 and not sheet.loop
		and sheet.scale == Vector2(2, 2) and Art.is_one_shot(sheet) and is_equal_approx(Art.length(sheet), 0.3) and not Art.is_one_shot(plain),
		"ART: a sheet is cut into whole frames (6 of 48 x 48), plays at its fps once or looping, and a one-shot sheet is exactly that long")

	# 写坏了: 没法的整个当没写, 其余的报一条、这一项当没写(别的键照收)
	var dropped := ["res://assets/no_such_picture.png", {"image": "res://assets/props/signboard.png", "sheet": "res://assets/fx/spark.png"}, {"colour": "red"},
		{"image": "res://assets/props/signboard.png", "region": [0, 0, 999, 10]}, {"sheet": "res://assets/fx/spark.png", "frame": [50, 48]}, 42]
	var drop_ok := true
	for raw in dropped:
		drop_ok = drop_ok and _art_of(raw, errs).is_empty()
	_check(drop_ok and errs.size() == dropped.size(), "ART: a missing file, two kinds at once, no kind at all, a region outside the picture, a frame that does not cut the sheet or a number are reported and the whole visual is dropped (%d messages)" % errs.size())
	var errs2: Array = []
	var kept := _art_of({"image": "res://assets/props/signboard.png", "colour": "red"}, errs2)
	var relaxed := _art_of({"sheet": "res://assets/fx/spark.png", "frame": [48, 48], "fps": 0}, errs2)
	var default_fps := _art_of({"sheet": "res://assets/fx/spark.png", "frame": [48, 48]}, errs2)
	var sized := _art_of({"image": "res://assets/props/signboard.png", "scale": 0, "offset": [1], "tint": "red", "flip": "yes", "anchor": "top", "z": 1.5, "alpha": 2}, errs2)
	_check(not kept.is_empty() and relaxed.fps == 8.0 and default_fps.fps == 8.0 and sized.scale == Vector2.ONE and sized.offset == Vector2.ZERO and sized.tint == Color.WHITE and not sized.flip
		and str(sized.anchor) == "bottom" and sized.z == 0 and sized.alpha == 1.0 and errs2.size() == 9,
		"ART: an unknown key, a bad frame rate, scale, offset, tint, flip, anchor, layer or alpha each report one message and fall back to the default while the rest of the visual is kept (%d messages)" % errs2.size())
	var spine_errs: Array = []
	var spine := _art_of({"spine": "res://icon.svg", "anim": "idle"}, spine_errs)   # 文件在(仓库里没有 Spine 的数据), 但不是 Spine 的数据
	# 项目里没装 Spine 的运行库: 报一条、当没写。装了的(仓库里没有 Spine 的数据, 只有临时的探针拷贝里试过)这张图不是 Spine 的数据资源, 同样报一条
	_check(spine.is_empty() and spine_errs.size() == 1 and (spine_errs[0] as String).contains("没装") if not Art.spine_available() else spine.is_empty() and spine_errs.size() == 1,
		"ART: a Spine visual is reported and dropped while the project does not ship the Spine runtime; with the runtime installed, a file that is not Spine data is reported just the same")

	# 生成节点
	var sprite := Art.build(full) as Sprite2D
	_check(sprite != null and sprite.centered == false and sprite.offset == Vector2(-36.0, -20.0) and sprite.position == Vector2(3, -4) and sprite.scale == Vector2(2.0, 0.5)
		and sprite.flip_h and sprite.modulate == Color(Color("ff8000"), 0.5) and sprite.z_index == 2 and (sprite.texture as AtlasTexture).region == Rect2(72, 0, 72, 40),
		"ART: build() makes a sprite for a picture - not centred, shifted so that its anchor sits on the origin, scaled, flipped, tinted, on its layer, showing the region asked for")
	var bottom := Art.build(plain) as Sprite2D
	var tex: Texture2D = Art.texture("res://assets/props/signboard.png")
	_check(bottom != null and bottom.offset == Vector2(-tex.get_width() * 0.5, -float(tex.get_height())), "ART: with the bottom anchor the picture stands on the origin (the middle of its bottom edge); with the centre anchor its middle is the origin")
	var anim := Art.build(sheet) as AnimatedSprite2D
	var default_anim := Art.build(default_fps) as AnimatedSprite2D
	_check(anim != null and anim.sprite_frames.get_frame_count(&"default") == 6 and anim.sprite_frames.get_animation_speed(&"default") == 20.0
		and not anim.sprite_frames.get_animation_loop(&"default") and anim.is_playing() and anim.offset == Vector2(-24.0, -48.0) and Art.build({}) == null
		and default_anim != null and default_anim.sprite_frames.get_animation_speed(&"default") == 8.0 and default_anim.sprite_frames != anim.sprite_frames,
		"ART: build() makes an animated sprite for a sheet - every frame, its frame rate (8 a second when not written), not looping when told so, already playing, standing on the origin")
	if sprite != null:
		sprite.free()
	if default_anim != null:
		default_anim.free()
	if bottom != null:
		bottom.free()
	var looping := _art_of({"sheet": "res://assets/fx/spark.png", "frame": [48, 48], "fps": 20}, errs)
	var badly := _art_of({"sheet": "res://assets/fx/spark.png", "frame": [48, 48], "loop": 1}, errs2)
	var loop_anim := Art.build(looping) as AnimatedSprite2D
	_check(anim != null and errs2.size() == 10 and badly.loop and loop_anim != null and not Art.is_one_shot(looping)
		and loop_anim.sprite_frames != anim.sprite_frames and loop_anim.sprite_frames.get_animation_loop(&"default") and loop_anim.is_playing(),
		"ART: a sheet that says nothing about looping loops, and one written with something other than true / false is reported and loops (%d messages in that batch so far)" % errs2.size())
	if loop_anim != null:
		loop_anim.free()
	if anim != null:
		anim.free()

	# 场景: 根节点是一次性粒子的(特效那种)
	var particles := Node2D.new()
	var emitter := CPUParticles2D.new()
	emitter.one_shot = true
	emitter.lifetime = 0.2
	emitter.emitting = false
	particles.add_child(emitter)
	emitter.owner = particles   # 存进场景文件的是"属于根节点"的那几个(编辑器存的场景也是这样)
	var packed := PackedScene.new()
	packed.pack(particles)
	particles.free()
	var scene_path := "user://tests_particles.tscn"
	_check(ResourceSaver.save(packed, scene_path) == OK, "ART: the probe scene (a one-shot particle emitter on a Node2D) is saved for the next checks")
	var scene_errs: Array = []
	var made := Art.build(_art_of({"scene": scene_path}, scene_errs))
	_check(scene_errs.is_empty() and made is Node2D and made.get_child_count() == 1 and made.get_child(0) is CPUParticles2D, "ART: a scene visual is instantiated with everything in it")

	# ArtNode: 几个状态之间换
	var once := _art_of({"sheet": "res://assets/fx/spark.png", "frame": [48, 48], "fps": 30, "loop": false}, errs)
	var art := ArtNode.new()
	art.setup({"a": plain, "b": sheet, "c": once})
	var layer := Node2D.new()
	get_tree().root.add_child(layer)
	layer.add_child(art)
	var done: Array = []
	art.finished.connect(func(name: String) -> void: done.append(name))
	_check(art.current() == "a" and art.get_child_count() == 1 and art.has_state("b") and not art.has_state("z") and not art.show_state("z") and art.current() == "a",
		"ART NODE: a node with several states shows the first one; a state that was never written cannot be shown and nothing changes")
	_check(art.show_state("b") and art.current() == "b" and art.get_child_count() == 2 and not (art.get_child(0) as Node2D).visible and (art.get_child(1) as Node2D).visible,
		"ART NODE: showing another state builds it and hides the one before")
	art.set_facing(-1)
	_check((art.get_child(0) as Sprite2D).flip_h and (art.get_child(1) as AnimatedSprite2D).flip_h, "ART NODE: facing left mirrors every state")
	art.show_state("c")
	_check((art.get_child(2) as AnimatedSprite2D).flip_h, "ART NODE: a state built after the turn is built already facing that way")
	await _step(14)
	_check(done == ["c"] and art.current() == "c", "ART NODE: a state that plays once reports finished with its name; looping ones never do")
	# 切走了的不算: 只播一遍的 c 刚从头播就切回 b, c 在后面播完了也不发 finished(它的节点留着、还在播)
	art.show_state("c")
	art.show_state("b")
	await _step(16)
	_check(done == ["c"] and art.current() == "b", "ART NODE: a one-shot state switched away from before it ends reports nothing when it ends out of sight - only the state on show counts")

	# ArtFx: 放一次就没了
	var fx_layer := Node2D.new()
	get_tree().root.add_child(fx_layer)
	var one_shot := _art_of({"sheet": "res://assets/fx/spark.png", "frame": [48, 48], "fps": 20, "loop": false}, errs)
	errs = []
	var fx := ArtFx.spawn(fx_layer, Vector2(10, 20), one_shot)
	var flash := ArtFx.spawn(fx_layer, Vector2.ZERO, ArtFx.parse({"image": "res://assets/fx/glow.png", "time": 0.2, "facing": true}, "probe", _collect(errs)), -1)
	var scene_fx := ArtFx.spawn(fx_layer, Vector2.ZERO, ArtFx.parse({"scene": scene_path}, "probe", _quiet()))
	var brief := ArtFx.spawn(fx_layer, Vector2.ZERO, plain)
	# 根节点自己就是一次性粒子的场景
	var root_emitter := CPUParticles2D.new()
	root_emitter.one_shot = true
	root_emitter.lifetime = 0.2
	var root_packed := PackedScene.new()
	root_packed.pack(root_emitter)
	root_emitter.free()
	var root_path := "user://tests_particles_root.tscn"
	ResourceSaver.save(root_packed, root_path)
	var root_fx: ArtFx = ArtFx.spawn(fx_layer, Vector2.ZERO, ArtFx.parse({"scene": root_path}, "probe", _quiet()))
	await _step(4)
	_check(errs.is_empty() and fx_layer.get_child_count() == 5 and root_fx._limit == 0.7 and fx.position == Vector2(10, 20) and (fx.get_child(0) as AnimatedSprite2D).is_playing()
		and (flash.get_child(0) as Sprite2D).flip_h and (flash.get_child(0) as Sprite2D).offset == Vector2(-24.0, -24.0) and scene_fx.get_child(0) is Node2D
		and scene_fx.get_child(0).get_child(0) is CPUParticles2D and (brief.get_child(0) as Sprite2D).offset == Vector2(-22.0, -52.0) and brief._limit == ArtFx.DEFAULT_TIME,
		"ART FX: spawn() puts an effect where asked - a one-shot sheet playing, a picture that follows the facing mirrored and sits centred on the spot, a scene effect holding the scene's root, a plain picture standing on the origin and living the default time")
	await _step(10)
	_check(is_instance_valid(fx) and not is_instance_valid(flash) and is_instance_valid(scene_fx) and is_instance_valid(brief),
		"ART FX: a picture lives exactly the time it was given (0.2 s); the others are still there")
	await _step(30)
	_check(not is_instance_valid(fx) and not is_instance_valid(brief) and not is_instance_valid(root_fx) and is_instance_valid(scene_fx),
		"ART FX: a one-shot sheet frees itself once it has played and a picture when its time is up (0.4 s when not written); a scene whose root is not an emitter lives its own second, one whose root is a one-shot emitter its lifetime and a little (0.7 s)")
	await _step(30)
	_check(not is_instance_valid(scene_fx) and fx_layer.get_child_count() == 0, "ART FX: the scene effect frees itself too; nothing is left in the layer")
	var fx_errs: Array = []
	var fx_spec := ArtFx.parse({"image": "res://assets/fx/glow.png", "time": -1, "facing": "yes", "hour": 1}, "probe", _collect(fx_errs))
	var fx_plain := ArtFx.parse("res://assets/fx/glow.png", "probe", _quiet())
	var fx_nothing := ArtFx.parse({"nope": 1}, "probe", _collect(fx_errs))
	_check(fx_errs.size() == 4 and fx_spec.time == -1.0 and not fx_spec.facing and fx_spec.anchor == "center" and fx_plain.time == -1.0 and not fx_plain.facing and fx_nothing.is_empty(),
		"ART FX: time, facing and unknown keys are checked on top of the visual; nothing written means the default time and no mirroring; an effect without a visual is reported and dropped (%d messages)" % fx_errs.size())
	var scenes := ArtNode.new()
	scenes.setup({"s": _art_of({"scene": scene_path}, errs)})
	layer.add_child(scenes)
	var firstborn := scenes.get_child(0).get_instance_id()
	scenes.show_state("s")
	await get_tree().process_frame   # 旧的实例到帧末才释放
	_check(scenes.get_child_count() == 1 and scenes.get_child(0).get_instance_id() != firstborn, "ART NODE: showing a scene state again instantiates the scene afresh (a one-shot emitter is back at its start)")
	layer.queue_free()
	fx_layer.queue_free()
	if made != null:
		made.free()
	DirAccess.remove_absolute(scene_path)
	DirAccess.remove_absolute(root_path)
	await _step(1)

	# 从掉落图上裁图标
	var key := Art.icon_key("res://assets/drops/ember_blade.png", Rect2(12, 8, 60, 52))
	var icon := Art.icon(key)
	_check(key == "res://assets/drops/ember_blade.png#12,8,60,52" and icon is ImageTexture and icon.get_size() == Vector2(48, 42) and Art.icon(key) == icon
		and Art.icon(Art.icon_key("res://assets/drops/ember_blade.png")).get_size() == Vector2(48, 32)
		and Art.icon("res://assets/props/signboard.png").get_size() == Vector2(44, 52) and Art.icon("") == null
		and Art.icon("res://assets/no_such.png#") == null and Art.icon("res://assets/drops/ember_blade.png#999,0,10,10") == null,
		"ART ICON: an icon key names a drop picture and the piece of it to cut out; the piece is scaled until its longest side is a slot wide and cached; a bare # scales the whole picture; a missing picture or an empty piece gives nothing")

	# 按房间挑: 三种写法, 先看大小、再看类型、最后 default
	var choice_errs: Array = []
	var choice := Art.parse_room_choice({"boss": "res://assets/fx/glow.png", "1x1": "res://assets/props/signboard.png", "default": "res://assets/fx/spark.png"}, "probe", _collect(choice_errs), Art.parse_backdrop)
	var pick := Art.parse_room_choice(["res://assets/fx/glow.png", "res://assets/fx/spark.png"], "probe", _collect(choice_errs), Art.parse_backdrop)
	var single: Dictionary = Art.parse_room_choice({"image": "res://assets/fx/glow.png", "fit": "cover"}, "probe", _collect(choice_errs), Art.parse_backdrop)
	var single_music: Dictionary = Art.parse_room_choice({"boss": "res://assets/audio/bgm/title.ogg"}, "probe", _collect(choice_errs), AudioDB.parse_music)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var both := false
	for i in 40:
		both = both or str(Art.room_pick(pick, "boss", Vector2i.ONE, rng).path) != str(Art.room_pick(pick, "boss", Vector2i.ONE, rng).path)
	_check(choice_errs.is_empty() and str(choice.form) == "by" and choice.by.size() == 3 and str(single.form) == "one" and (single.spec as Dictionary).fit == "cover"
		and str(single_music.form) == "by" and (single_music.by["boss"].spec as Dictionary).get("files", []).size() == 1
		and str(Art.room_pick(choice, "boss", Vector2i(1, 1), rng).path).ends_with("signboard.png") and str(Art.room_pick(choice, "boss", Vector2i(2, 1), rng).path).ends_with("glow.png")
		and str(Art.room_pick(choice, "elite", Vector2i(2, 2), rng).path).ends_with("spark.png") and Art.room_pick({}, "boss", Vector2i.ONE, rng).is_empty() and both,
		"ROOM CHOICE: one value, a list to draw from or a table by room - the room's size is looked up first, then its kind, then default; a room nothing was written for gets nothing; a list really draws both of its values")
	var bad_choice := Art.parse_room_choice({"nonsense": "res://assets/fx/glow.png"}, "probe", _collect(choice_errs), Art.parse_backdrop)
	var empty_list := Art.parse_room_choice([], "probe", _collect(choice_errs), Art.parse_backdrop)
	var not_music := Art.parse_room_choice("res://assets/fx/glow.png", "probe", _collect(choice_errs), AudioDB.parse_music)
	_check(bad_choice.is_empty() and empty_list.is_empty() and not_music.is_empty() and choice_errs.size() == 3,
		"ROOM CHOICE: a table that names no room, an empty list and a value that is not of the expected kind are reported and give nothing (%d messages)" % choice_errs.size())

# ---------------------------------------------------------------- 背景图 / 配乐按房间挑
func _test_backdrop() -> void:
	# 城镇的街区
	var main := await _spawn()
	var game := _game(main)
	var map := game.place as PlaceMap
	var town := map.def
	var north := town.place_at(Vector2i(0, -1))
	var errs: Array = []
	# 九个街区各配了一张生成的背景图(任务 57): 生成多大存多大(一屏的 2 倍), 铺的时候拉伸到一屏; 铺法不写 = 拉伸、换掉整块地面、隔格加深照画
	var street_ok := town.places.size() == 9 and north != null
	var street_bad := PackedStringArray()
	for street: GameData.PlaceDef in town.places:
		var tex: Texture2D = Art.texture(str(street.bg.path)) if not street.bg.is_empty() else null
		var mine := not street.bg.is_empty() and str(street.bg.path) == "res://assets/backgrounds/town/%s.png" % street.id
		var kept: bool = mine and tex != null and tex.get_size() == Vector2(2560, 1440) and street.bg.fit == "stretch" and street.bg.parts == Art.BG_PARTS and street.bg.lanes
		street_ok = street_ok and kept and street.bgm.is_empty()
		if not kept:
			street_bad.append("%s %s" % [street.id, str(street.bg.get("path", "none"))])
	_check(street_ok and not town.bgm.is_empty() and town.bgm == AudioDB.parse_music("res://assets/audio/bgm/town.ogg", "probe", _quiet()),
		"BACKDROP: every one of the nine streets names the backdrop generated for it (a picture plus how it is laid out; the layout defaults to stretching, replacing every part of the ground and keeping the lane shading), kept at the size it was generated at (2560 x 1440, twice the screen) and stretched over the screen; the town names its music and a street's own stays empty%s"
			% ("" if street_ok else "  wrong: " + " | ".join(street_bad)))
	map.jump_to(Vector2i(0, -1))
	await _step(2)
	var place: Place = map.current
	_check(place.def == north and place.arena.bg == north.bg and place.arena._bg_replaces("sky") and place.arena._bg_replaces("ground") and place.arena._bg_replaces("front"),
		"BACKDROP: building the street hands its backdrop to the ground")
	# 没有出口的左右边上那道程序画的矮墙: 背景图换掉了天空的街区不画(画面自己画到了屏幕边); 哪几个街区哪一头是封着的按配置数
	var shut: Array[String] = []
	var walls_ok := true
	for p: Place in map.places:
		for dir: int in DungeonLayout.DIRS:
			walls_ok = walls_ok and not p.arena.draws_edge_wall(dir)
			if DungeonLayout.is_horizontal(dir) and not p.arena.has_door(dir):
				shut.append("%s:%s" % [p.def.id, "L" if dir == DungeonLayout.Dir.LEFT else "R"])
	shut.sort()
	var sealed: Array[String] = ["barren_gate:R", "east_gate:R", "ember_gate:L", "frost_gate:L", "sky_gate:R", "west_lane:L"]
	walls_ok = walls_ok and shut == sealed
	_check(walls_ok, "EDGE WALL: none of the nine streets draws the program-made wall on its closed side - their backdrops paint the sky up to the screen's edge (six sides are closed: %s)" % str(shut))
	# 程序画的街区照旧画: 拿一块没有背景图的空场地试。有门的那头不画; 只换了地面的背景图(地牢的房间那种)天空还是程序画的, 矮墙照旧; 地牢的房间(不是户外)从来不画
	var bare: Place = load("res://scenes/place.tscn").instantiate()
	bare.def = GameData.PlaceDef.new("wall_probe", "Wall Probe")
	get_tree().root.add_child(bare)
	await _step(1)
	var edge_ok: bool = (bare.arena.outdoor and not bare.arena.has_door(DungeonLayout.Dir.LEFT) and bare.arena.draws_edge_wall(DungeonLayout.Dir.LEFT) and bare.arena.draws_edge_wall(DungeonLayout.Dir.RIGHT)
		and not bare.arena.draws_edge_wall(DungeonLayout.Dir.UP) and not bare.arena.draws_edge_wall(DungeonLayout.Dir.DOWN))
	bare.arena.add_door(DungeonLayout.Dir.LEFT)
	edge_ok = edge_ok and not bare.arena.draws_edge_wall(DungeonLayout.Dir.LEFT) and bare.arena.draws_edge_wall(DungeonLayout.Dir.RIGHT)
	bare.arena.bg = Art.parse_backdrop({"image": "res://assets/backgrounds/town_test.png", "parts": ["ground"]}, "probe", _quiet())
	edge_ok = edge_ok and not bare.arena.draws_edge_wall(DungeonLayout.Dir.LEFT) and bare.arena.draws_edge_wall(DungeonLayout.Dir.RIGHT)
	bare.arena.bg = Art.parse_backdrop({"image": "res://assets/backgrounds/town_test.png", "parts": ["sky"]}, "probe", _quiet())
	edge_ok = edge_ok and not bare.arena.draws_edge_wall(DungeonLayout.Dir.RIGHT)
	bare.arena.bg = {}   # 程序画的、又不是户外(地牢的房间): 从来不画
	bare.arena.outdoor = false
	edge_ok = edge_ok and not bare.arena.draws_edge_wall(DungeonLayout.Dir.LEFT) and not bare.arena.draws_edge_wall(DungeonLayout.Dir.RIGHT)
	bare.queue_free()
	await _step(1)
	_check(edge_ok, "EDGE WALL: a street without a backdrop keeps the program-made wall on both closed sides - not on a side that has a door, not above or below; a backdrop that replaces only the ground leaves it, one that replaces the sky takes it away; a dungeon room never draws it")
	place.arena.bg = Art.parse_backdrop({"image": "res://assets/backgrounds/town_test.png", "fit": "cover", "parts": ["sky"], "lanes": false}, "probe", _collect(errs))
	_check(errs.is_empty() and place.arena.bg.fit == "cover" and place.arena._bg_replaces("sky") and not place.arena._bg_replaces("ground")
		and not place.arena._bg_replaces("front") and not place.arena.bg.lanes, "BACKDROP: parts says which parts of the ground the picture replaces and lanes whether the lanes are still shaded")
	var bad_bg := Art.parse_backdrop({"sheet": "res://assets/fx/spark.png", "frame": [48, 48]}, "probe", _collect(errs))
	var one_error := errs.size()
	var bad_fit := Art.parse_backdrop({"image": "res://assets/backgrounds/town_test.png", "fit": "diagonal", "parts": []}, "probe", _collect(errs))
	_check(bad_bg.is_empty() and one_error == 1 and not bad_fit.is_empty() and bad_fit.fit == "stretch" and bad_fit.parts == Art.BG_PARTS and errs.size() == 3,
		"BACKDROP: only a single picture can be a backdrop; a bad layout or an empty parts list is reported and falls back (%d messages)" % errs.size())
	var odd_parts := Art.parse_backdrop({"image": "res://assets/backgrounds/town_test.png", "parts": ["sky", "nonsense"], "lanes": "no"}, "probe", _collect(errs))
	_check(odd_parts.parts == Art.BG_PARTS and odd_parts.lanes and errs.size() == 5, "BACKDROP: a part of the ground the table has no name for and lanes written as something other than true / false are each reported and fall back (%d messages)" % errs.size())
	place.arena.bg = north.bg
	await _drop(main)

	# 地牢: 按房间的类型 / 大小挑背景图和配乐, 再进来还是它
	main = await _spawn()
	game = _game(main)
	var cells: Array = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]
	var line := DungeonLayout.from_cells(cells, Vector2i(0, 0), Vector2i(3, 0))
	var def := _make_dungeon("bg_probe", "Bg Probe", 1)
	def.bg = Art.parse_room_choice({"boss": "res://assets/backgrounds/marsh_boss.png", "default": "res://assets/backgrounds/marsh_hall.png"}, "probe", _quiet(), Art.parse_backdrop)
	def.bgm = Art.parse_room_choice({"boss": "res://assets/audio/bgm/dungeon.ogg", "default": "res://assets/audio/bgm/title.ogg"}, "probe", _quiet(), AudioDB.parse_music)
	line.rng_seed = 21
	await game.enter_dungeon(def, line)
	await _settle(main)
	var d := _dungeon(main)
	var start_bg: Dictionary = _room(main).arena.bg
	var start_music: Dictionary = _room(main).bgm()
	d.jump_to(Vector2i(3, 0))
	await _step(2)
	var boss_bg: Dictionary = _room(main).arena.bg
	var boss_music: Dictionary = _room(main).bgm()
	d.jump_to(Vector2i(1, 0))
	await _step(2)
	var hall_bg: Dictionary = _room(main).arena.bg
	_check(str(start_bg.get("path", "")).ends_with("marsh_hall.png") and str(hall_bg.get("path", "")).ends_with("marsh_hall.png") and start_bg == hall_bg
		and str(boss_bg.get("path", "")).ends_with("marsh_boss.png") and boss_bg != start_bg, "BACKDROP: a dungeon hands every room its backdrop by the room's kind - the hall for a start or normal room, the boss room's own for the boss")
	_check(str(start_music.get("files", [""])[0]).ends_with("title.ogg") and str(boss_music.get("files", [""])[0]).ends_with("dungeon.ogg")
		and Game.dungeon_music(d) == _room(main).bgm(), "BACKDROP: the music is picked the same way, and the game plays whatever the current room picked")
	await _drop(main)

	# 写成列表: 每个房间自己抽一张 / 一首, 重建之后还是它
	main = await _spawn()
	game = _game(main)
	var list_def := _make_dungeon("bg_list", "Bg List", 1)
	list_def.bg = Art.parse_room_choice(["res://assets/backgrounds/marsh_hall.png", "res://assets/backgrounds/marsh_boss.png", "res://assets/backgrounds/town_test.png"],
		"probe", _quiet(), Art.parse_backdrop)
	list_def.bgm = Art.parse_room_choice(["res://assets/audio/bgm/title.ogg", "res://assets/audio/bgm/dungeon.ogg", "res://assets/audio/bgm/town.ogg"],
		"probe", _quiet(), AudioDB.parse_music)
	line.rng_seed = 8
	await game.enter_dungeon(list_def, line)
	await _settle(main)
	d = _dungeon(main)
	var first := {}
	var second := {}
	for trip in 2:
		for c: Vector2i in cells:
			d.jump_to(c)
			await _step(2)
			var drawn := [str(_room(main).arena.bg.get("path", "")), str(_room(main).bgm().get("files", [""])[0])]
			if trip == 0:
				first[c] = drawn
			else:
				second[c] = drawn
	var kinds := {}
	for c: Vector2i in cells:
		kinds[first[c][0]] = true
	_check(first == second and kinds.size() >= 2, "ROOM CHOICE: written as a list every room draws its own backdrop and music, and finds the same ones again when it is rebuilt (%d different backdrops over 4 rooms)" % kinds.size())
	await _drop(main)

	# 真正的配置: 毒沼泽换了背景图和配乐, 世界地图没配底图
	var marsh := WorldDB.dungeon("poison_marsh")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	_check(marsh != null and not marsh.bg.is_empty() and str(marsh.bg.form) == "by" and marsh.bg.by.has("boss") and marsh.bg.by.has("default") and marsh.bg.by.has("1x1")
		and str(Art.room_pick(marsh.bg, "boss", Vector2i(3, 2), rng).get("path", "")).ends_with("marsh_boss.png")
		and str(Art.room_pick(marsh.bg, "normal", Vector2i(2, 1), rng).get("path", "")).ends_with("marsh_hall.png")
		and (marsh.bgm.spec as Dictionary) == AudioDB.parse_music("res://assets/audio/bgm/dungeon.ogg", "probe", _quiet()) and WorldDB.dungeon("thunder_ruins").bg.is_empty()
		and WorldDB.dungeon("thunder_ruins").bgm.is_empty() and WorldDB.map_bg().is_empty(),
		"BACKDROP: in the real config the Poison Marsh names a backdrop for its boss room and one for the rest of its rooms plus its music; dungeons that say nothing have neither and the world map has no backdrop")
	# 一屏大的房间用生成的背景图(任务 52; 生成多大存多大): 毒沼泽换了普通房的那一张, 孢子温室只给一屏大的房间配了, 别的大小的房间和 Boss 房还没有图
	var hall := Art.room_pick(marsh.bg, "normal", Vector2i.ONE, rng)
	var trail_bg: Dictionary = WorldDB.dungeon("forest_trail").bg
	_check(str(hall.get("path", "")).ends_with("sylvana/poison_marsh.png") and Art.texture(str(hall.path)).get_size() == Vector2(2560, 1440)
		and str(trail_bg.get("form", "")) == "by" and (trail_bg.by as Dictionary).size() == 1 and (trail_bg.by as Dictionary).has("1x1")
		and str(Art.room_pick(trail_bg, "normal", Vector2i.ONE, rng).get("path", "")) == "res://assets/backgrounds/sylvana/forest_trail.png"
		and Art.room_pick(trail_bg, "normal", Vector2i(2, 1), rng).is_empty() and Art.room_pick(trail_bg, "boss", Vector2i(3, 2), rng).is_empty()
		and Art.texture("res://assets/backgrounds/sylvana/forest_trail.png").get_size() == Vector2(2560, 1440),
		"BACKDROP: one-screen rooms of the Venom Marsh and the Spore Greenhouse draw the pictures generated in task 52 (2560 x 1440, never scaled on disk); the Greenhouse's bigger rooms and its boss room keep the program-drawn one until their pictures exist")
	# 先看大小、再看类型: 一屏大的精英房 / 奇遇房 / 起点房也用这一张。真的布局里 Boss 房永远是 3 x 2、轮不到"一屏大的 Boss 房", 光考那几种
	# 两种顺序结果一样(任务 52 的变异检查查出来的)——所以拿毒沼泽自己的这一份挑法再问一个 1 x 1 的 Boss 房: 同时写着 boss 和 1x1 的
	# 时候要的是 1x1 那一张; 3 x 2 的房间里只有 Boss 房挑得到 Boss 的那一张
	var by_size := true
	for kind in ["start", "elite", "event", "boss"]:
		by_size = by_size and str(Art.room_pick(marsh.bg, kind, Vector2i.ONE, rng).get("path", "")).ends_with("sylvana/poison_marsh.png")
	by_size = by_size and str(Art.room_pick(marsh.bg, "boss", Vector2i(3, 2), rng).get("path", "")).ends_with("marsh_boss.png")
	for kind in ["start", "elite", "event", "normal"]:
		by_size = by_size and not str(Art.room_pick(marsh.bg, kind, Vector2i(3, 2), rng).get("path", "")).ends_with("marsh_boss.png")
	_check(by_size, "BACKDROP: the one-screen picture goes to every kind of one-screen room, a boss-kind one included (size is looked at before the kind); in a 3 x 2 room only the boss kind gets the boss picture")

# ---------------------------------------------------------------- 障碍物表 / 摆设和门的画面 / 房间里的摆放
func _test_obstacles() -> void:
	ObstacleDB.ensure_loaded()
	var pillar := ObstacleDB.obstacle("ruin_pillar")
	var block := ObstacleDB.obstacle("stone_block")
	_check(ObstacleDB.errors.is_empty() and ObstacleDB.ids() == ["ruin_pillar", "stone_block"] and ObstacleDB.has("stone_block") and not ObstacleDB.has("nope") and ObstacleDB.obstacle("nope") == null,
		"OBSTACLE CONFIG: obstacles.json loads without errors; kinds are found by id in the file's order")
	_check(pillar != null and pillar.size == Vector2(197, 110) and pillar.height == 132.0 and str(pillar.visual.kind) == "image"
		and str(pillar.visual.path) == "res://assets/obstacles/ruin_pillar.png" and pillar.top == Color("707789"),
		"OBSTACLE CONFIG: a kind names how much ground it blocks and the picture that stands on it")
	_check(block != null and block.size == Vector2(263, 121) and block.height == 110.0 and block.visual.is_empty() and block.top == Color("5a6070") and block.front == Color("343948"),
		"OBSTACLE CONFIG: a kind without a picture is still a drawn block - its height and its two colours")
	var ob: Obstacle = ObstacleDB.spawn("ruin_pillar")
	var plain: Obstacle = ObstacleDB.spawn("stone_block")
	_check(ob != null and ob.size == Vector2(197, 110) and ob.visual == pillar.visual and ob.block_height == 132.0 and ob.top_color == Color("707789") and ob.front_color == Color("414656")
		and plain != null and plain.visual.is_empty() and plain.size == Vector2(263, 121) and plain.block_height == 110.0 and plain.top_color == Color("5a6070")
		and ObstacleDB.spawn("nope") == null, "OBSTACLE CONFIG: spawn() builds one that carries its kind - footprint, height, colours and picture")
	if ob != null:
		ob.free()
	if plain != null:
		plain.free()
	ObstacleDB._reset()
	ObstacleDB._parse({"obstacles": [
		{"id": "o_ok", "size": [40, 20]},
		{"size": [10, 10]},
		{"id": "o_ok", "size": [40, 20]},
		"junk",
		{"id": "o_size"},
		{"id": "o_size2", "size": [10]},
		{"id": "o_wide", "size": [800, 10]},
		{"id": "o_deep", "size": [10, 200]},
		{"id": "o_h", "size": [40, 20], "height": 0},
		{"id": "o_top", "size": [40, 20], "top": "red", "front": 5},
		{"id": "o_vis", "size": [40, 20], "visual": "res://assets/no_such.png"},
		{"id": "o_keys", "size": [40, 20], "colour": 1},
	], "extra": 1})
	ObstacleDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var o_ok := ObstacleDB.obstacle("o_ok")
	var o_h := ObstacleDB.obstacle("o_h")
	var o_vis := ObstacleDB.obstacle("o_vis")
	_check(ObstacleDB.ids() == ["o_ok", "o_h", "o_top", "o_vis", "o_keys"] and ObstacleDB.errors.size() == 13 and o_ok != null and o_ok.size == Vector2(40, 20)
		and o_ok.height == 132.0 and o_h != null and o_h.size == Vector2(40, 20) and o_h.height == 132.0 and ObstacleDB.obstacle("o_top").front == Color("414656") and o_vis != null and o_vis.visual.is_empty(),
		"OBSTACLE CONFIG: no id, a doubled id, no footprint or one past the limit (deep enough to wall a room in, or wider than a screen can hold) drop the kind; a bad height, colour or picture is reported and falls back; unknown keys are reported (%d messages)" % ObstacleDB.errors.size())
	ObstacleDB._reset()
	ObstacleDB.ensure_loaded()
	_check(ObstacleDB.errors.is_empty() and ObstacleDB.ids() == ["ruin_pillar", "stone_block"], "OBSTACLE CONFIG: the real table loads again after the broken one")
	# 表里那种的画面: 底边中点对在占地的前沿上, 占地换了跟着挪
	var holder := Node2D.new()
	get_tree().root.add_child(holder)
	var framed: Obstacle = ObstacleDB.spawn("ruin_pillar")
	holder.add_child(framed)
	framed.set_footprint(Vector2(80.0, 50.0))
	var framed_art: ArtNode = null
	for child in framed.get_children():
		if child is ArtNode:
			framed_art = child
	_check(framed_art != null and framed_art.position == Vector2(40.0, 50.0), "OBSTACLE ART: the picture of a table obstacle stands on the middle of its footprint's front edge and follows when the footprint is set")
	holder.queue_free()

	# 摆设的画面: 挂在落脚点上, 挡不挡路 / 能不能说话照旧
	var main := await _spawn_main()
	var battle: BattleSpace = main.get_node("Battle")
	var world := _room(main).world
	var pic := Art.parse("res://assets/props/signboard.png", "probe", _quiet())   # make() 吃的是整理过的 visual(城镇表读进来的样子)
	var sign := Prop.make({"kind": "prop", "at": Vector2(500.0, 460.0), "visual": pic, "w": 40, "d": 16})
	var tree := Prop.make({"kind": "tree", "at": Vector2(700.0, 460.0), "visual": pic})
	var wall := Prop.make({"kind": "prop", "at": Vector2(900.0, 460.0), "visual": pic, "blocking": true})
	var keeper := Prop.make({"kind": "npc", "at": Vector2(1100.0, 460.0), "label": "Guard", "visual": pic})
	var no_pic := Prop.make({"kind": "tree", "at": Vector2.ZERO})   # 没写画面也不进场景树的
	for p in [sign, tree, wall, keeper]:
		world.add_child(p)
	await _step(2)
	var art_of := func(p: Prop) -> ArtNode:
		for child in p.get_children():
			if child is ArtNode:
				return child
		return null
	var sign_art: ArtNode = art_of.call(sign)
	var keeper_art: ArtNode = art_of.call(keeper)
	_check(sign.kind == Prop.Kind.PROP and not sign.blocking and sign.size == Vector2(40, 16) and sign.footprint_offset == Vector2(0.0, -8.0) and sign_art != null
		and sign_art.position == Vector2.ZERO and sign_art.has_state("") and sign_art.get_child(0) is Sprite2D and not (sign_art.get_child(0) as Sprite2D).centered,
		"PROP ART: a prop is nothing but its picture standing on its foot; it does not block unless told to")
	_check(tree.blocking and battle.obstacles.has(tree) and not battle.obstacles.has(sign) and wall.blocking and battle.obstacles.has(wall) and (art_of.call(tree) as ArtNode) != null
		and (art_of.call(wall) as ArtNode) != null, "PROP ART: a kind that blocks still blocks with a picture, a prop blocks when it says so, and neither blocks when it does not")
	_check(keeper.kind == Prop.Kind.NPC and not keeper.blocking and not keeper.talkable and keeper_art != null and keeper_art.has_state("")
		and keeper.get_child_count() == 1 and no_pic.get_child_count() == 0,
		"PROP ART: an NPC with a picture is still an NPC (it talks only if it has something to say); the name and key badge are drawn over the picture; a prop without a picture gets no picture node")
	var bare := Prop.make({"kind": "tree", "at": Vector2.ZERO})
	_check(bare.visual.is_empty() and sign.visual == pic and Prop.KEYS.has("visual") and Prop.KEYS.has("blocking"), "PROP ART: make() reads visual and blocking like every other key")
	for p in [sign, tree, wall, keeper]:
		p.queue_free()
	bare.free()
	no_pic.free()
	await _step(2)
	_check(battle.obstacles.is_empty(), "PROP ART: props taken out of the world unregister like any terrain")

	# 门: 城镇给门配的画面, 区域自己配的盖过它。七座大陆都配了自己的画面(任务 57): "没配"的那一支拿探针试——临时把一座大陆的清空, 试完放回去
	var hall: Place = load("res://scenes/place.tscn").instantiate()
	hall.def = GameData.PlaceDef.new("gate_probe", "Gate Probe")
	var spare := WorldDB.area("sylvana")
	var spare_portal: Dictionary = spare.portal
	spare.portal = {}
	hall.def.portals.append(GameData.PortalDef.new(0, "absus"))
	hall.def.portals.append(GameData.PortalDef.new(1, spare.id))
	hall.gate_visual = Art.parse("res://assets/fx/glow.png", "probe", _quiet())
	get_tree().root.add_child(hall)
	await _step(1)
	var own_ok := (hall.portals.size() == 2 and hall.portals[0].visual == WorldDB.area("absus").portal and not hall.portals[0].visual.is_empty()
		and str(hall.portals[0].visual.get("path", "")).ends_with("props/gates/absus.png")
		and hall.portals[1].visual == hall.gate_visual and (hall.portals[1].get_child(0) as ArtNode).has_state("")
		and (hall.portals[1].get_child(0) as ArtNode).position == Vector2(0.0, Portal.SORT_LIFT))
	spare.portal = spare_portal
	_check(own_ok and TownDB.start_town().portal.is_empty() and not spare.portal.is_empty(),
		"PROP ART: a gate shows the picture of the region it leads to when that region has one, and otherwise the picture the town gives all its gates - lifted to the top of the doorway, like the drawn arch")
	hall.queue_free()
	await _step(1)

	# 真正的城镇(任务 57): 九个街区的摆设和集市广场的水池(大方块)全都换成了生成的图——2 倍的图, 写 scale 0.5; 人物(NPC)没有画面
	var t57_town := TownDB.start_town()
	var half_ok := true
	var half_bad := PackedStringArray()
	var t57_pictured := 0
	var t57_people := 0
	for street: GameData.PlaceDef in t57_town.places:
		for raw: Dictionary in street.props:
			if raw["kind"] == "npc":
				t57_people += 1
				if raw.has("visual"):
					half_ok = false
					half_bad.append("%s: a person carries a picture" % street.id)
				continue
			t57_pictured += 1
			var v: Dictionary = raw.get("visual", {})
			if not (_half(v) and str(v.get("path", "")).begins_with("res://assets/props/town/") and Art.texture(str(v.get("path", ""))) != null):
				half_ok = false
				half_bad.append("%s %s %s" % [street.id, str(raw.get("kind")), str(v.get("path", "(no picture)"))])
		for chunk: Dictionary in street.blocks:
			t57_pictured += 1
			var bv: Dictionary = chunk.get("visual", {})
			if not (_half(bv) and str(bv.get("path", "")).begins_with("res://assets/props/town/") and Art.texture(str(bv.get("path", ""))) != null):
				half_ok = false
				half_bad.append("%s block %s" % [street.id, str(bv.get("path", "(no picture)"))])
	_check(half_ok and t57_pictured == 49 and t57_people == 10,
		"PROP ART: in the real town every one of the 48 props and the Market Square's block carry a generated picture under assets/props/town/, drawn at half its file size (the files are twice the screen's pixels); none of the ten people carries one%s"
			% ("" if half_ok else "  wrong: " + " | ".join(half_bad)))
	# 占地的那些键照旧在, 图是多大的抽查几样: 集市广场的摊位(860 x 1000)/ 榆树(1320 x 1370)/ 路灯(260 x 800)、西巷的民房(1024 x 1344)、北区的木牌(320 x 400)
	var square_props: Array = t57_town.place_at(Vector2i.ZERO).props
	var square_ok: bool = (square_props.size() == 6 and str(square_props[1].get("kind", "")) == "stall" and square_props[1].get("w", 0) == 300 and square_props[1].has("roof")
		and str(square_props[1].get("visual", {}).get("path", "")).ends_with("/stall_gold.png") and _file_size(square_props[1].get("visual", {})) == Vector2(860, 1000)
		and str(square_props[0].get("kind", "")) == "prop" and square_props[0].get("blocking", false) == true and square_props[0].get("visual", {}).get("path", "") == "res://assets/props/town/elm.png"
		and _file_size(square_props[0].get("visual", {})) == Vector2(1320, 1370)
		and str(square_props[2].get("kind", "")) == "lamp" and _file_size(square_props[2].get("visual", {})) == Vector2(260, 800))
	_check(square_ok, "PROP ART: the Market Square's stall keeps its footprint keys next to its picture (860 x 1000 on disk), and its elm is a prop that blocks, under a 1320 x 1370 picture; the lamp's is 260 x 800")
	var lane_props: Array = t57_town.place_at(Vector2i(-1, 0)).props
	var t57_house: Dictionary = lane_props[0] if not lane_props.is_empty() else {}
	var t57_house_art: Dictionary = t57_house.get("visual", {})
	_check(str(t57_house.get("kind", "")) == "house" and t57_house.get("w", 0) == 440 and t57_house.get("h", 0) == 330 and t57_house.has("wall") and t57_house.has("roof")
		and str(t57_house_art.get("path", "")) == "res://assets/props/town/house_red.png" and _file_size(t57_house_art) == Vector2(1024, 1344) and _half(t57_house_art),
		"PROP ART: the first house of the West Lane carries a generated house picture next to its footprint keys, drawn at half its file size (1024 x 1344 on disk)")
	var north_props: Array = t57_town.place_at(Vector2i(0, -1)).props
	var board: Dictionary = north_props[3] if north_props.size() > 3 else {}
	var board_art: Dictionary = board.get("visual", {})
	_check(str(board.get("kind", "")) == "prop" and board.get("blocking", false) == true and board.get("w", 0) == 140 and str(board_art.get("path", "")) == "res://assets/props/town/signboard.png"
		and _file_size(board_art) == Vector2(320, 400) and _half(board_art),
		"PROP ART: the North Quarter's signboard is nothing but its picture - a prop that says it blocks, under a 320 x 400 picture drawn at half its size")
	var square_def: GameData.PlaceDef = t57_town.place_at(Vector2i.ZERO)
	var pool: Dictionary = square_def.blocks[0] if not square_def.blocks.is_empty() else {}
	_check(str(pool.get("visual", {}).get("path", "")).ends_with("/fountain.png") and _half(pool.get("visual", {})) and str(pool.get("rect", "")).contains("730"),
		"PROP ART: the Market Square's pool - a fixed block of the street - carries the generated fountain picture, drawn at half its file size over its footprint")
	# 七座大陆的晶门各有一张生成的图(560 x 590, 画的时候一半大); 城镇自己不给门配画面
	var gates_ok := true
	var gates_bad := PackedStringArray()
	for a in WorldDB.areas():
		if not (_half(a.portal) and _file_size(a.portal) == Vector2(560, 590) and str(a.portal.get("path", "")).contains("/props/gates/")):
			gates_ok = false
			gates_bad.append("%s %s" % [a.id, str(a.portal.get("path", "(no picture)"))])
	_check(gates_ok and WorldDB.areas().size() == 7 and TownDB.start_town().portal.is_empty(), "PROP ART: each of the seven continents gives its crystal gate a generated picture (560 x 590 on disk, drawn at half); the town gives its gates none%s"
		% ("" if gates_ok else "  wrong: " + " | ".join(gates_bad)))

	# 写坏了: 只有画面的摆设没有画面 -> 不要, 报一条
	TownDB._reset()
	# 顺带: 城镇 / 街区的配乐和背景图、带画面的固定方块(没写顶面 / 前立面的颜色不算错)、blocking 不是 true / false
	TownDB._parse({"towns": [{"id": "t_art", "name": "T", "bgm": "res://assets/audio/bgm/dungeon.ogg", "places": [{"id": "p", "cell": [0, 0],
		"bg": "res://assets/backgrounds/town_test.png", "bgm": "res://assets/audio/bgm/title.ogg",
		"blocks": [{"rect": [100, 100, 60, 24], "height": 30, "visual": "res://assets/props/signboard.png"}], "props": [
		{"kind": "prop", "at": [300, 300]}, {"kind": "prop", "at": [400, 300], "visual": "res://assets/props/signboard.png"},
		{"kind": "prop", "at": [450, 300], "visual": "res://assets/props/signboard.png", "blocking": "yes"},
		{"kind": "tree", "at": [500, 300], "visual": "res://assets/no_such.png"}, {"kind": "tree", "at": [600, 300], "blocking": true}]}]}]})
	TownDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var probe_place := TownDB.town("t_art").place_at(Vector2i.ZERO)
	_check(TownDB.errors.size() == 4 and probe_place.props.size() == 4 and probe_place.props[0]["kind"] == "prop" and probe_place.props[0]["visual"].path == "res://assets/props/signboard.png"
		and probe_place.props[1]["kind"] == "prop" and probe_place.props[1].has("visual") and not probe_place.props[1].has("blocking")
		and probe_place.props[2]["kind"] == "tree" and not probe_place.props[2].has("visual") and probe_place.props[3]["kind"] == "tree" and not probe_place.props[3].has("blocking")
		and TownDB.errors[0].contains("visual") and TownDB.errors[1].contains("blocking") and TownDB.errors[3].contains("blocking"),
		"PROP ART: a prop with no picture, a picture that does not exist, blocking written as something other than true / false and blocking on a kind that has no use for it are each reported (%d messages)" % TownDB.errors.size())
	_check(str(probe_place.bg.path) == "res://assets/backgrounds/town_test.png" and probe_place.bgm == AudioDB.parse_music("res://assets/audio/bgm/title.ogg", "probe", _quiet())
		and TownDB.town("t_art").bgm == AudioDB.parse_music("res://assets/audio/bgm/dungeon.ogg", "probe", _quiet())
		and probe_place.blocks.size() == 1 and str(probe_place.blocks[0].get("visual", {}).get("path", "")) == "res://assets/props/signboard.png",
		"PROP ART: a town names its music, a street its backdrop and its own music, and a fixed block of the street may carry a picture (its two colours are then not required)")
	TownDB._reset()
	TownDB.ensure_loaded()
	_check(TownDB.errors.is_empty() and TownDB.towns().size() == 1, "PROP ART: the real town loads again after the broken one")
	await _drop(main)
	await _step(2)

	# 房间里的摆放: 背景图 / 配乐 / 陷阱各用一条随机数流, 摆不摆它们怪和障碍都在原地。障碍换成表里的种类之后块数不变, 但每块的占地
	# 不一样了, 让着障碍挑的怪的落点会跟着变(所以只比怪的组成, 再比"怪不站在障碍里")
	main = await _spawn()
	var game := _game(main)
	var cells: Array = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]
	var line := DungeonLayout.from_cells(cells, Vector2i(0, 0), Vector2i(3, 0))
	var plain_def := _make_dungeon("d_plain", "Plain", 1)
	plain_def.breakables = [_allow("barrel")]
	plain_def.breakable_count = Vector2i(1, 2)
	var dressed := _make_dungeon("d_dressed", "Dressed", 1)   # 再加上背景图 / 配乐 / 陷阱(都不挡路)
	dressed.breakables = plain_def.breakables
	dressed.breakable_count = plain_def.breakable_count
	dressed.traps = [_allow("spike_trap"), _allow("needle_trap", 0.0, 2.0)]
	dressed.trap_count = Vector2i(1, 1)
	dressed.bg = Art.parse_room_choice("res://assets/backgrounds/marsh_hall.png", "probe", _quiet(), Art.parse_backdrop)
	dressed.bgm = Art.parse_room_choice("res://assets/audio/bgm/title.ogg", "probe", _quiet(), AudioDB.parse_music)
	var typed := _make_dungeon("d_typed", "Typed", 1)   # 障碍换成表里的种类
	typed.obstacles = [_allow("ruin_pillar"), _allow("stone_block")]
	line.rng_seed = 41
	await game.enter_dungeon(plain_def, line)
	await _settle(main)
	var before := await _snapshot_rooms(main, cells)
	line.rng_seed = 41
	await game.enter_dungeon(dressed, line)
	await _settle(main)
	var after := await _snapshot_rooms(main, cells)
	line.rng_seed = 41
	await game.enter_dungeon(typed, line)
	await _settle(main)
	var kinds := await _snapshot_rooms(main, cells)
	var still := true
	var trapped := true
	var traps_placed := 0
	for c: Vector2i in cells:
		still = still and before[c]["monsters"] == after[c]["monsters"] and before[c]["obstacles"] == after[c]["obstacles"] and before[c]["breakables"] == after[c]["breakables"]
		trapped = trapped and after[c]["traps"] <= 1 and before[c]["traps"] == 0 and after[c]["inside"] and after[c]["loose"]
		traps_placed += after[c]["traps"]
	_check(still, "OBSTACLE ROOMS: a backdrop, music and traps added to a dungeon leave every monster, every obstacle and every breakable standing exactly where it did")
	_check(trapped and traps_placed > 0, "OBSTACLE ROOMS: the dungeon's traps roll one per screen here and never more, and every placed one sits inside the walkable ground, clear of every obstacle and breakable - a room whose obstacles and breakables claimed the middle strip first may place none (the trap is laid last); a dungeon without traps gets none")
	var same_lineup := true
	var as_many := true
	var typed_ok := true
	var clear := true
	var total := 0
	for c: Vector2i in cells:
		same_lineup = same_lineup and _kinds_of(before[c]["monsters"]) == _kinds_of(kinds[c]["monsters"])
		as_many = as_many and before[c]["obstacles"].size() == kinds[c]["obstacles"].size()
		total += kinds[c]["obstacles"].size()
		for o: Array in kinds[c]["obstacles"]:
			# 一种是带画面的石柱(占地 197 x 110、高 132), 一种是程序画的石块(263 x 121、高 110)
			typed_ok = typed_ok and ((o[0] == 197.0 and o[1] == 110.0 and not o[2] and o[3] == 132.0) or (o[0] == 263.0 and o[1] == 121.0 and o[2] and o[3] == 110.0))
		clear = clear and kinds[c]["clear"]
	_check(same_lineup and as_many and total > 0 and typed_ok,
		"OBSTACLE ROOMS: with kinds named in the obstacle table the dungeon still gets as many obstacles as its floor area allows and rolls the same monsters - but each obstacle is now one of those kinds with its own footprint and picture")
	_check(clear and total > 0, "OBSTACLE ROOMS: wherever the obstacles end up, no monster and no breakable stands inside one")
	var room := _room(main)
	var battle2: BattleSpace = main.get_node("Battle")
	_check(battle2.traps.size() == room.traps.size() and room.arena.bg.is_empty(),
		"OBSTACLE ROOMS: the traps of the room the player is in are the ones registered with the battle; a dungeon without a backdrop keeps the drawn ground")
	var lab := WorldDB.dungeon("witch_lab")
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	_check(lab != null and lab.obstacles.size() == 2 and lab.obstacles[1].id == "stone_block" and lab.obstacles[1].weight == 2.0
		and lab.roll_obstacles(30, rng).size() == 30 and _test_dungeon_def().roll_obstacles(5, rng).is_empty() and lab.traps.is_empty() and lab.trap_count == Vector2i(0, 1),
		"OBSTACLE ROOMS: in the real config the Witch's Laboratory names the kinds of obstacle its rooms use; a dungeon without them rolls none, and one without traps has the default 0 ~ 1 per screen but nothing to roll")
	await _drop(main)

## 一串怪的种类(不管站在哪儿)
func _kinds_of(monsters: Array) -> Array:
	var out: Array = []
	for m: Array in monsters:
		out.append(m[0])
	return out

## 一条线上的几个房间各是什么样(挨个跳进去, 怪还没来得及走的时候记): 每个房间里怪的种类和站位 / 障碍(宽, 纵深, 是不是程序画的方块, 高度)/
## 可破坏物 / 几个陷阱 / 陷阱是不是都在能站的地面里、有没有压着障碍或可破坏物 / 怪和可破坏物有没有站在障碍里
func _snapshot_rooms(main: Node2D, cells: Array) -> Dictionary:
	var out := {}
	var d := _dungeon(main)
	for c: Vector2i in cells:
		d.jump_to(c)   # 房间是当场建好的, 不走帧: 走了帧怪就动起来了
		var r := _room(main)
		var ground := Rect2(r.arena.position, r.arena.size)
		var monsters: Array = []
		for m in r.monsters:
			monsters.append([m.def.id, snappedf(m.position.x, 0.01), snappedf(m.position.y, 0.01)])
		var obstacles: Array = []
		var blocks: Array[Rect2] = []
		var breaks: Array = []
		var taken: Array[Rect2] = []   # 障碍和可破坏物占的地
		for node in r.world.get_children():
			if node is Breakable:
				breaks.append(node.def.id)
				taken.append(Rect2(node.position, node.size))
			elif node is Obstacle:
				obstacles.append([snappedf(node.size.x, 0.01), snappedf(node.size.y, 0.01), node.visual.is_empty(), node.block_height])
				blocks.append(Rect2(node.position, node.size))
		taken.append_array(blocks)
		var inside := true
		var loose := true
		for t in r.traps:
			var area: Rect2 = t.area()
			var local := area
			local.position -= r.global_position
			inside = inside and ground.encloses(local)
			for b in taken:
				loose = loose and not area.intersects(b)
		var clear := true
		for m in r.monsters:
			for b in blocks:
				clear = clear and not m.footprint_at(m.position).intersects(b)
		for node in r.world.get_children():
			if node is Breakable:
				for b in blocks:
					clear = clear and not Rect2(node.position, node.size).intersects(b)
		out[c] = {"monsters": monsters, "obstacles": obstacles, "breakables": breaks, "traps": r.traps.size(), "inside": inside, "loose": loose, "clear": clear}
	return out

# ---------------------------------------------------------------- 陷阱: 配置
func _test_traps_config() -> void:
	TrapDB.ensure_loaded()
	var spike := TrapDB.trap("spike_trap")
	var needle := TrapDB.trap("needle_trap")
	_check(TrapDB.errors.is_empty() and TrapDB.ids() == ["spike_trap", "needle_trap", "poison_pool", "lava_pool", "oil_slick", "burning_oil", "barrel_blast"] and TrapDB.has("needle_trap") and not TrapDB.has("nope") and TrapDB.trap("nope") == null,
		"TRAP CONFIG: traps.json loads without errors; kinds are found by id in the file's order")
	_check(spike != null and spike.display_name == "Spike Trap" and spike.trigger == TrapDef.Trigger.PERIODIC and spike.interval == 3.0 and spike.warn == 0.6 and spike.active == 0.5
		and spike.size == Vector2(197, 71) and spike.damage == 10.0 and spike.per_level == 2.0 and spike.launch == 0.0 and spike.down == 0.0 and spike.stun == 0.4
		and spike.visual.size() == 3 and str(spike.visual["fire"].path).ends_with("spikes.png") and spike.sound.get("files", []).size() == 1
		and spike.hit.launch == 0.0 and spike.hit.down == 0.0 and spike.hit.stun == 0.4 and spike.hit.knockback == 0.0,
		"TRAP CONFIG: a Spike Trap bursts on its own - its cycle, warning and burst lengths, the ground it covers, the damage and how much it grows, the stagger it causes, a picture per state and its own sound; the move it strikes with only carries launch / knock-down / stagger")
	_check(needle != null and needle.trigger == TrapDef.Trigger.PRESSURE and needle.interval == 2.0 and needle.warn == 0.3 and needle.active == 0.4 and needle.size == Vector2(154, 66)
		and needle.damage == 6.0 and needle.per_level == 1.0 and needle.stun == 0.3 and needle.visual.is_empty() and needle.sound.is_empty(),
		"TRAP CONFIG: a Needle Trap bursts when stepped on and, with nothing written for it, has no picture and no sound of its own")
	_check(spike.base_damage(1, 1.0) == 10.0 and spike.base_damage(5, 1.0) == 18.0 and spike.base_damage(5, 1.5) == 27.0 and needle.base_damage(1, 2.0) == 12.0,
		"TRAP CONFIG: the damage is the base plus so much per level of the dungeon, times the difficulty")

	TrapDB._reset()
	TrapDB._parse({"traps": [
		{"id": "t_ok", "size": [40, 20]},
		{"trigger": "periodic"},
		{"id": "t_ok", "size": [40, 20]},
		"junk",
		{"id": "t_trig", "size": [40, 20], "trigger": "tripwire"},
		{"id": "t_time", "size": [40, 20], "interval": 0},
		{"id": "t_long", "size": [40, 20], "interval": 1.0, "warn": 0.8, "active": 0.5},
		{"id": "t_warn", "size": [40, 20], "warn": -1},
		{"id": "t_act", "size": [40, 20], "active": 0},
		{"id": "t_size"},
		{"id": "t_size2", "size": [10]},
		{"id": "t_neg", "size": [40, 20], "damage": -5, "per_level": -1, "launch": -1, "down": -1, "stun": -1, "name": ""},
		{"id": "t_vis", "size": [40, 20], "visual": "res://assets/fx/glow.png"},
		{"id": "t_vis2", "size": [40, 20], "visual": {"idle": "res://assets/fx/glow.png"}},
		{"id": "t_vis3", "size": [40, 20], "visual": {"fire": "res://assets/no_such.png"}},
		{"id": "t_vis4", "size": [40, 20], "visual": {"armed": "res://assets/fx/glow.png", "bogus": "res://assets/fx/glow.png"}},
		{"id": "t_snd", "size": [40, 20], "sound": "res://assets/audio/no_such.wav"},
		{"id": "t_keys", "size": [40, 20], "colour": "red"},
	], "extra": 1})
	TrapDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var t_ok := TrapDB.trap("t_ok")
	var t_long := TrapDB.trap("t_long")
	var t_neg := TrapDB.trap("t_neg")
	_check(TrapDB.ids() == ["t_ok", "t_trig", "t_time", "t_long", "t_warn", "t_act", "t_neg", "t_vis", "t_vis2", "t_vis3", "t_vis4", "t_snd", "t_keys"] and TrapDB.errors.size() == 23
		and t_ok != null and t_ok.trigger == TrapDef.Trigger.PERIODIC and t_ok.interval == 3.0 and t_ok.warn == 0.5 and t_ok.active == 0.5 and t_ok.size == Vector2(40, 20)
		and t_ok.damage == 10.0 and t_ok.stun == 0.3 and t_ok.display_name == "t_ok",
		"TRAP CONFIG: a kind with only an id gets every default; no id, a doubled id, junk or no ground covered drop the kind; a bad trigger falls back to periodic; a warning and burst that do not leave the cycle an armed moment lose part of the warning (%d messages)" % TrapDB.errors.size())
	_check(TrapDB.trap("t_vis4").visual.size() == 1 and TrapDB.trap("t_vis4").visual.has("armed"), "TRAP CONFIG: a picture filed under a state a trap does not have is reported and left out; the states it does have keep theirs")
	_check(TrapDB.trap("t_trig").trigger == TrapDef.Trigger.PERIODIC and TrapDB.trap("t_time").interval == 3.0 and t_long != null and t_long.warn == 0.5 and t_long.active == 0.5
		and TrapDB.trap("t_warn").warn == 0.5 and TrapDB.trap("t_act").active == 0.5,
		"TRAP CONFIG: a cycle of zero or less is the default; a warning and burst longer than the cycle lose part of the warning; negative lengths fall back")
	_check(t_neg != null and t_neg.size == Vector2(40, 20) and t_neg.damage == 10.0 and t_neg.per_level == 0.0 and t_neg.launch == 0.0 and t_neg.down == 0.0 and t_neg.stun == 0.3 and t_neg.display_name == "t_neg"
		and TrapDB.trap("t_vis").visual.is_empty() and TrapDB.trap("t_vis2").visual.is_empty() and TrapDB.trap("t_vis3").visual.is_empty()
		and TrapDB.trap("t_snd").sound.is_empty() and TrapDB.trap("t_keys") != null,
		"TRAP CONFIG: negative numbers, an empty name, a picture that is not an object or names an unknown state or a missing file and a missing sound are each reported and left out")
	var t_spawn: Trap = TrapDB.spawn("t_long")
	_check(t_spawn != null and t_spawn.def == t_long and t_spawn.state == Trap.State.ARMED and TrapDB.spawn("nope") == null, "TRAP CONFIG: spawn() builds an armed trap that carries its kind")
	if t_spawn != null:
		t_spawn.free()
	TrapDB._reset()
	TrapDB.ensure_loaded()
	_check(TrapDB.errors.is_empty() and TrapDB.ids() == ["spike_trap", "needle_trap", "poison_pool", "lava_pool", "oil_slick", "burning_oil", "barrel_blast"], "TRAP CONFIG: the real table loads again after the broken one")

	# 地牢的配置
	WorldDB._reset()
	WorldDB._parse({"difficulties": [{"id": "normal", "name": "Normal"}], "regions": [{"id": "r_tr", "name": "R", "dungeons": [
		{"id": "d_tr", "name": "D", "monsters": [{"id": "slime"}], "boss": "ogre_boss",
			"traps": [{"id": "spike_trap"}, {"id": "needle_trap", "weight": 2.5}, {"id": "no_such"}], "trap_count": [2, 3],
			"obstacles": [{"id": "ruin_pillar"}, {"id": "no_block"}], "bg": "res://assets/backgrounds/marsh_hall.png", "bgm": "res://assets/audio/bgm/title.ogg"},
		{"id": "d_bare", "name": "B", "monsters": [{"id": "slime"}], "boss": "ogre_boss",
			"bg": {"nonsense": 1}, "bgm": "res://assets/audio/no_such.ogg", "trap_count": 3},
		{"id": "d_exact", "name": "Exact", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "traps": [{"id": "spike_trap"}], "trap_count": 3},
		{"id": "d_bad", "name": "Bad", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "traps": [{"id": "spike_trap"}], "trap_count": [3, 1]},
	]}], "map": "res://assets/ui/world_map_test.png"})
	WorldDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var d_tr := WorldDB.dungeon("d_tr")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var rolled: Array = d_tr.roll_traps(2, rng) if d_tr != null else []
	var within := rolled.size() >= 4 and rolled.size() <= 6
	_check(d_tr != null and d_tr.traps.size() == 2 and d_tr.traps[1].id == "needle_trap" and d_tr.traps[1].weight == 2.5 and d_tr.trap_count == Vector2i(2, 3)
		and d_tr.obstacles.size() == 1 and d_tr.obstacles[0].id == "ruin_pillar" and str(d_tr.bg.form) == "one" and (d_tr.bgm.spec as Dictionary).get("files", []).size() == 1 and WorldDB.map_bg().path == "res://assets/ui/world_map_test.png",
		"TRAP CONFIG: a dungeon names the traps its rooms may hold (with weights), how many per screen, its obstacles, backdrop and music; the world map's backdrop sits at the top of the file")
	var exact: Array = WorldDB.dungeon("d_exact").roll_traps(2, rng) if WorldDB.dungeon("d_exact") != null else []
	_check(exact.size() == 6 and d_tr != null and (d_tr.bg.spec as Dictionary).get("parts", []) == Art.BG_PARTS and (d_tr.bg.spec as Dictionary).get("fit", "") == "stretch",
		"TRAP CONFIG: trap_count written as one number means exactly that many per unit (3 per unit, 6 in a two-unit room); a dungeon's backdrop comes with the layout keys like any backdrop")
	_check(within and WorldDB.dungeon("d_bare").traps.is_empty() and WorldDB.dungeon("d_bare").trap_count == Vector2i(3, 3) and WorldDB.dungeon("d_bare").bg.is_empty()
		and WorldDB.dungeon("d_bare").bgm.is_empty() and WorldDB.dungeon("d_bad").trap_count == Vector2i.ZERO and WorldDB.errors.size() == 5
		and _test_dungeon_def().roll_traps(3, rng).is_empty(),
		"TRAP CONFIG: [2, 3] per screen gives 4 ~ 6 in a 2-screen room and a bare number means exactly that many; a trap or obstacle the tables do not know, a bad backdrop or music are reported and left out, and a range whose low end is above its high end means none at all (%d messages)" % WorldDB.errors.size())
	WorldDB._reset()
	WorldDB.ensure_loaded()
	var crypt := WorldDB.dungeon("sunken_crypt")
	_check(WorldDB.errors.is_empty() and WorldDB.map_bg().is_empty() and crypt != null and crypt.traps.size() == 2 and crypt.traps[1].id == "needle_trap"
		and crypt.traps[1].weight == 2.0 and crypt.trap_count == Vector2i(0, 1) and WorldDB.dungeon("thunder_ruins").traps.is_empty(),
		"TRAP CONFIG: the real config loads again: the Sunken Crypt holds spike and needle traps at 0 ~ 1 per screen, dungeons that say nothing hold none")

# ---------------------------------------------------------------- 陷阱: 规则
func _test_traps() -> void:
	WorldDB.ensure_loaded()   # 先让世界地图对着真的陷阱表读一遍(只跑这一个测试的时候它还没读过; 换成探针的表之后读会报陷阱不认识)
	TrapDB._reset()
	var errs: Array = []
	TrapDB._parse({"traps": [
		{"id": "t_fast", "interval": 0.3, "warn": 0.1, "active": 0.1, "size": [329, 165], "damage": 20, "per_level": 5, "stun": 0.2},
		{"id": "t_press", "trigger": "pressure", "interval": 0.4, "warn": 0.1, "active": 0.1, "size": [329, 165], "damage": 20, "per_level": 5, "stun": 0.2},
		{"id": "t_zero", "interval": 0.2, "warn": 0.05, "active": 0.05, "size": [329, 165], "damage": 0},
		{"id": "t_fly", "interval": 0.2, "warn": 0.05, "active": 0.05, "size": [329, 165], "damage": 5, "launch": 300.0},
		{"id": "t_art", "interval": 0.2, "warn": 0.05, "active": 0.05, "size": [329, 165], "damage": 5,
			"visual": {"armed": "res://assets/fx/glow.png", "fire": "res://assets/fx/spark.png"}},
	]})
	TrapDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	_check(errs.is_empty() and TrapDB.errors.is_empty(), "TRAP: the probe traps parse without errors (%d messages)" % TrapDB.errors.size())
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	player._regen_carry = -1000.0   # 这一段里 HP 不自然回复(要逐点比伤害)
	var fired: Array = []
	var hurts: Array = []
	var taken := [0]
	var landed := [0]
	battle.trap_triggered.connect(func(t: Trap) -> void: fired.append(t))
	battle.trap_hit.connect(func(target: Entity, t: Trap, damage: int) -> void: hurts.append([target, t, damage]))
	player.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: taken[0] += 1)
	battle.hit_landed.connect(func(_a: Entity, _t: Entity, _h: Hitbox, _d: int) -> void: landed[0] += 1)
	var trap := _spawn_trap(main, "t_fast")
	var expected := maxi(1, roundi(20.0 * 200.0 / (200.0 + float(maxi(player.defense, 0)))))
	_check(battle.traps.has(trap) and battle.traps.size() == 1 and trap.state == Trap.State.ARMED and trap.phase == 0.0 and trap.area().has_point(player.global_position)
		and trap.get_child_count() == 0 and trap.damage_on(player) == expected,
		"TRAP: a trap set in the room registers with the battle and starts armed; its burst covers whoever stands over it; with no picture it draws itself (%d damage on this character)" % expected)
	await _until(func() -> bool: return trap.state == Trap.State.WARN, 40)
	var hp0 := player.hp
	var warned := fired.size()
	await _until(func() -> bool: return hurts.size() > 0, 40)
	_check(trap.state == Trap.State.FIRE and hurts.size() == 1 and hurts[0][0] == player and hurts[0][1] == trap and hurts[0][2] == expected and player.hp == hp0 - expected
		and fired.size() == warned + 1 and taken[0] == 0 and landed[0] == 0 and player.state == Entity.State.HURT
		and trap.def.hit.stun == 0.2 and player.hurt_timer <= 0.2 and player.hurt_timer > 0.12,
		"TRAP: armed, then a warning, then the burst: whoever stands in it loses the damage (cut by their defence) and staggers for the trap's stun (0.2 s, less the frames the check took) - but it is not a hit: no hit_taken, no hit_landed; trap_triggered then trap_hit report it")
	await _step(4)
	_check(hurts.size() == 1 and player.hp == hp0 - expected, "TRAP: one burst hurts each target once however long it stands in it")
	await _until(func() -> bool: return trap.state == Trap.State.ARMED, 40)
	await _until(func() -> bool: return hurts.size() >= 2, 120)
	_check(hurts.size() == 2 and hurts[1][2] == expected and fired.size() == warned + 2, "TRAP: a periodic trap keeps cycling - armed, warning, burst - and hurts again on its next burst")

	# 没站在上面的不挨: 人物挪开, 等它再弹一次
	hurts.clear()
	player.global_position += Vector2(300.0, 0.0)
	var fired_away := fired.size()
	await _until(func() -> bool: return fired.size() > fired_away, 120)
	await _step(10)
	_check(hurts.is_empty(), "TRAP: a burst reaches only whoever stands over it - the character having stepped aside, the next one hurts nobody")
	player.global_position -= Vector2(300.0, 0.0)
	hurts.clear()

	# 怪不踩陷阱
	hurts.clear()
	var slime := _spawn_monster(main, "slime", Vector2(640.0, 464.0))
	slime.global_position = trap.area().get_center()
	var mhp := slime.hp
	await _until(func() -> bool: return hurts.size() > 0, 120)
	_check(hurts.size() == 1 and hurts[0][0] == player and is_instance_valid(slime) and slime.hp == mhp, "TRAP: a monster standing in the same burst is not touched - traps only hurt the player's side")
	if is_instance_valid(slime):
		slime.queue_free()

	# 起身无敌的不算
	hurts.clear()
	var fired0 := fired.size()
	player._enter_state(Entity.State.GET_UP)
	player.hurt_timer = 5.0
	var hp_up := player.hp
	await _until(func() -> bool: return fired.size() > fired0, 120)
	await _step(10)
	_check(player.is_invincible() and hurts.is_empty() and player.hp == hp_up, "TRAP: someone getting up - invincible, as after a knock-down - is not touched by a burst")
	player.hurt_timer = 0.0
	player._enter_state(Entity.State.IDLE)

	# 霸体: 只掉血
	hurts.clear()
	player._buffs["t_armor"] = {"left": 30.0, "total": 30.0, "stats": {}, "icon": "", "name": "Test Armor", "armor": true}
	var hp_armor := player.hp
	await _until(func() -> bool: return hurts.size() > 0, 120)
	_check(hurts.size() == 1 and player.hp == hp_armor - expected and player.state != Entity.State.HURT and player.state != Entity.State.DOWN, "TRAP: super armour takes the damage but neither staggers nor knocks down")
	player._buffs.erase("t_armor")
	player._refresh_stats()
	await _step(2)

	# 踩上去才弹的
	trap.queue_free()
	await _step(2)
	_check(not is_instance_valid(trap) and battle.traps.is_empty(), "TRAP: a trap taken out of the room unregisters")
	var fired1 := fired.size()
	hurts.clear()
	var press := _spawn_trap(main, "t_press", Vector2(400.0, 0.0))
	var stepper := _spawn_monster(main, "slime", Vector2(640.0, 464.0))
	stepper.global_position = press.area().get_center()   # 一只怪站在上面
	var stepper_hp := stepper.hp
	await _step(90)
	_check(press.state == Trap.State.ARMED and fired.size() == fired1 and stepper_hp == stepper.hp, "TRAP: a pressure trap stays armed while only a monster stands in it")
	stepper.queue_free()
	press.position -= Vector2(400.0, 0.0)
	await _until(func() -> bool: return hurts.size() >= 1, 120)
	var beat0 := Engine.get_physics_frames()
	await _until(func() -> bool: return hurts.size() >= 2, 120)
	var between := Engine.get_physics_frames() - beat0
	_check(hurts.size() == 2 and hurts[0][1] == press and hurts[1][1] == press and fired.size() == fired1 + 2 and between >= 20,
		"TRAP: walked into, a pressure trap bursts; it waits out its interval (0.4 s here) and bursts again while the spot is still occupied (%d frames between the two)" % between)
	var cooled := [false]   # lambda 里改不了外面的局部变量, 用数组带出来
	var cycling := func() -> bool:
		cooled[0] = cooled[0] or press.state == Trap.State.COOLDOWN
		return cooled[0] and press.state == Trap.State.WARN
	await _until(cycling, 240)
	_check(cooled[0], "TRAP: after its burst a pressure trap goes through a quiet stretch before it can fire again")

	# 不伤人的 / 击飞的 / 按等级难度算的
	press.queue_free()
	await _step(2)
	hurts.clear()
	var fired2 := fired.size()
	var zero := _spawn_trap(main, "t_zero")
	await _until(func() -> bool: return fired.size() > fired2, 60)
	await _step(12)
	_check(hurts.is_empty() and zero.def.base_damage(1, 1.0) == 0.0 and zero.damage_on(player) == 0, "TRAP: a trap with no damage still bursts - and reports it - but hurts nobody")
	zero.queue_free()
	await _step(2)
	var fly := _spawn_trap(main, "t_fly")
	await _until(func() -> bool: return player.vz > 200.0 or player.height > 0.0, 60)
	_check(player.vz > 200.0 and player.height > 0.0, "TRAP: a trap written with launch knocks whoever it catches into the air")
	var diff := GameData.DifficultyDef.new()
	diff.damage = 1.5
	fly.level = 5
	fly.difficulty = diff
	_check(fly.def.per_level == 0.0 and fly.damage_on(player) == maxi(1, roundi(7.5 * 200.0 / (200.0 + float(maxi(player.defense, 0)))))
		and TrapDB.trap("t_fast").base_damage(1, 1.0) == 20.0 and TrapDB.trap("t_fast").base_damage(5, 1.0) == 40.0 and TrapDB.trap("t_fast").base_damage(5, 1.5) == 60.0,
		"TRAP: the room's level and difficulty scale the damage (5 at level 1, 7.5 at level 5 on a harder grade; a kind that grows per level would give 20 / 40 / 60)")

	# 有画面的: 按状态换
	var art_trap := _spawn_trap(main, "t_art")
	await _step(1)
	var art := art_trap.get_child(0) as ArtNode
	var art_ok := art != null and art_trap.get_child_count() == 1 and art.current() == "armed" and art.position == Vector2(0.0, art_trap.def.size.y)
	await _until(func() -> bool: return art_trap.state == Trap.State.FIRE, 60)
	art_ok = art_ok and art.current() == "fire"
	await _until(func() -> bool: return art_trap.state == Trap.State.ARMED, 60)
	art_ok = art_ok and art.current() == "armed"
	_check(art_ok, "TRAP: a trap with pictures switches them with its state (a state without a picture falls back to the armed one); the picture's foot sits on the front of the covered ground")
	var lone: Trap = TrapDB.spawn("t_fast")
	var lone_ok := lone.state == Trap.State.ARMED
	lone.tick(0.05)
	lone_ok = lone_ok and lone.state == Trap.State.ARMED
	lone.tick(0.05)
	lone_ok = lone_ok and lone.state == Trap.State.WARN
	lone.tick(0.1)
	lone_ok = lone_ok and lone.state == Trap.State.FIRE
	lone.tick(0.1)
	lone_ok = lone_ok and lone.state == Trap.State.ARMED and lone.area() == Rect2(-164.5, 0.0, 329, 165)
	_check(lone_ok, "TRAP: a trap outside any battle still keeps time - armed, warning, burst, armed - and its burst hurts nobody there; its covered ground runs forward from its origin")
	lone.free()
	# 摆在房间里的(Room._place_traps): 陷阱拿的是挑给它的那块地——给一块正好放得下一个陷阱的地(_pick_rect 四边各留 132 / 48), 摆上去之后
	# 范围和这块地重合、原点(按纵深排序用的)在它的后沿中点上。t_zero 不伤人, 人物站在旁边不受打扰
	var room := _room(main)
	var room_def := room.def
	var had_traps: Array = room_def.traps
	var had_count := room_def.trap_count
	room_def.traps = [_allow("t_zero")]
	room_def.trap_count = Vector2i(1, 1)
	var pick := RandomNumberGenerator.new()
	pick.seed = 7
	room._place_traps(pick, Rect2(400.0, 300.0, 593.0, 261.0), [], [])
	var laid: Rect2 = room.traps[0].area() if room.traps.size() == 1 else Rect2()
	var laid_origin: Vector2 = room.traps[0].global_position if room.traps.size() == 1 else Vector2.INF
	for t in room.traps:
		t.queue_free()
	room.traps.clear()
	room_def.traps = had_traps
	room_def.trap_count = had_count
	var ground := Rect2(room.world.to_global(Vector2(532.0, 348.0)), Vector2(329.0, 165.0))
	_check(laid.is_equal_approx(ground) and laid_origin.is_equal_approx(ground.position + Vector2(164.5, 0.0)),
		"TRAP: a trap laid in a room takes exactly the ground picked for it, its origin on the middle of that ground's back edge (so it sorts behind whoever stands on it)")
	await _drop(main)
	TrapDB._reset()
	TrapDB.ensure_loaded()
	_check(TrapDB.errors.is_empty() and TrapDB.ids() == ["spike_trap", "needle_trap", "poison_pool", "lava_pool", "oil_slick", "burning_oil", "barrel_blast"], "TRAP: the real trap table loads again after the probes")

# ---------------------------------------------------------------- 特效: 配置 + 谁在什么时候放
## FX 层里的特效(ArtFx)各自是哪一段 visual
func _fx_specs(main: Node2D) -> Array:
	var out: Array = []
	for f in _art_fx(main):
		out.append((f as ArtFx)._specs.get("", {}))
	return out

## FX 层里的特效各自放在哪儿
func _fx_spots(main: Node2D) -> Array:
	var out: Array = []
	for f in _art_fx(main):
		out.append(f.position)
	return out

## FX 层里第一个某种程序画的特效(没有 = null)
func _first_fx(main: Node2D, kind) -> Node:
	for f in main.get_node("FX").get_children():
		if is_instance_of(f, kind):
			return f
	return null

## 把 FX 层里的东西都收掉(飘字 / 特效), 等一帧
func _clear_fx(main: Node2D) -> void:
	for f in main.get_node("FX").get_children():
		f.queue_free()
	await get_tree().process_frame

func _test_fx() -> void:
	FxDB.ensure_loaded()
	_check(FxDB.errors.is_empty() and FxDB.ids().size() == 54 and FxDB.has("die") and FxDB.has("hit") and not FxDB.has("swing")
		and FxDB.has("axe_split") and FxDB.has("rage_hook") and FxDB.has("rage_fault")
		and FxDB.effect("nope").is_empty() and str(FxDB.effect("hit").kind) == "sheet" and FxDB.effect("hit").frames == 8 and FxDB.effect("hit").fps == 40.0
		# 占位特效的图跟着人物放大: 配置里的 scale = 老的值 x k(写两位小数)
		and FxDB.effect("hit").time == -1.0 and FxDB.effect("crit").fps == 36.0 and FxDB.effect("crit").scale == Vector2.ONE * 1.16
		and str(FxDB.effect("miss").kind) == "image" and FxDB.effect("miss").time == 0.25 and FxDB.effect("miss").tint == Color("9aa6bf") and not FxDB.effect("miss").facing
		and FxDB.effect("level_up").time == 0.6 and _about_k(FxDB.effect("level_up").scale, 3.0) and str(FxDB.effect("trap_fire").path).ends_with("shock.png") and str(FxDB.effect("die").path).ends_with("dust.png"),
		"FX CONFIG: fx.json loads without errors - a named effect for each moment the code plays one; an effect is a visual plus how long it lives")
	_check(EventDB.event("healing_spring") != null and EventDB.event("healing_spring").sound.get("files", []) == ["res://assets/audio/sfx/potion.wav"], "FX CONFIG: an event may name a sound of its own (the Healing Spring's)")
	FxDB._reset()
	FxDB._parse({"effects": {"ok": "res://assets/fx/glow.png", "": "res://assets/fx/glow.png", "bad": "res://assets/no_such.png",
		"bad2": {"image": "res://assets/fx/glow.png", "time": -1, "hour": 1}}, "extra": 1})
	FxDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	_check(FxDB.ids() == ["ok", "bad2"] and FxDB.errors.size() == 5 and FxDB.effect("bad2").time == -1.0 and not FxDB.effect("bad2").facing,
		"FX CONFIG: an effect without a name and a missing picture are reported and left out; a bad time and an unknown key are reported and fall back, as is an unknown key at the top (%d messages)" % FxDB.errors.size())
	var before_junk := FxDB.errors.size()
	FxDB._parse({"effects": "junk"})
	_check(FxDB.ids().is_empty() and FxDB.errors.size() == before_junk + 1, "FX CONFIG: effects has to be an object of names")
	FxDB._reset()
	FxDB.ensure_loaded()
	var layer := Node2D.new()
	get_tree().root.add_child(layer)
	var none: ArtFx = FxDB.spawn(layer, Vector2(5, 6), "nope")
	var hit: ArtFx = FxDB.spawn(layer, Vector2(5, 6), "hit", -1)
	_check(FxDB.errors.is_empty() and none == null and hit != null and hit.position == Vector2(5, 6) and layer.get_child_count() == 1 and hit.get_child(0) is AnimatedSprite2D
		and not (hit.get_child(0) as AnimatedSprite2D).flip_h and hit._limit > 0.0, "FX: spawn() puts a named effect where asked (one not written to follow the caster's side is not mirrored); a name the table does not have puts nothing")
	layer.queue_free()
	await _step(1)

	# 谁在什么时候放(真的特效表: hit / crit / miss / die / level_up / trap_fire, 没有 swing / cast / break)
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var slime := _spawn_monster(main, "slime", Vector2(720.0, 464.0))
	var plain := AttackDef.make({"duration": 0.3, "from": 0.1, "to": 0.2, "box": Rect2(0, 0, 50, 60), "damage": 1})
	Sound.reset()
	var landed_on := Hitbox.new(player, plain)
	var spot: Vector2 = landed_on.world_rect().intersection(slime.bounds).get_center() + Vector2(0, -18)
	battle.hit_landed.emit(player, slime, landed_on, 3)
	_check(_fx_specs(main) == [FxDB.effect("hit")] and _fx_spots(main) == [spot] and _heard("hit") and not _heard("crit"), "FX: a hit that lands plays the table's hit effect where it landed and the hit sound")
	await _clear_fx(main)
	Sound.reset()
	var crit := Hitbox.new(player, plain)
	crit.crits[slime] = true
	battle.hit_landed.emit(player, slime, crit, 5)
	_check(_fx_specs(main) == [FxDB.effect("crit")] and _heard("crit") and not _heard("hit"), "FX: a critical hit plays the crit effect and the crit sound instead")
	await _clear_fx(main)
	Sound.reset()
	var missed := Hitbox.new(player, plain)
	spot = missed.world_rect().intersection(slime.bounds).get_center() + Vector2(0, -18)
	battle.hit_missed.emit(player, slime, missed)
	_check(_fx_specs(main) == [FxDB.effect("miss")] and _fx_spots(main) == [spot] and _heard("miss"), "FX: a missed swing plays the miss effect on the target - where the swing would have landed - and the miss sound")
	await _clear_fx(main)
	Sound.reset()
	battle.entity_died.emit(slime)
	_check(_fx_specs(main) == [FxDB.effect("die")] and _fx_spots(main) == [slime.global_position] and _heard("die") and not get_tree().root.get_node("Sound").voice_busy(),
		"FX: something dying plays the die effect where it stood and the die sound; a monster has no voice")
	await _clear_fx(main)
	Sound.reset()
	player.leveled_up.emit(2, 1, 3)
	_check(_fx_specs(main) == [FxDB.effect("level_up")] and _fx_spots(main) == [player.global_position] and _heard("level_up")
		and _voice_playing(VoiceDB.line("level_up", player.class_id, "en")) != null and _fx_count(main, RingFx) == 0,
		"FX: levelling up plays the level_up effect at the character's feet, its sound and the character's voice line instead of the drawn ring")

	# 挥砍: 这一段自己没配特效 -> 特效表里没有 swing -> 程序画的挥砍; 声音是 audio.json 的 swing
	await _clear_fx(main)
	Sound.reset()
	player.height = 40.0   # 人在半空: 挥砍跟着离地高度画, 不画在脚底
	player.attack_active.emit(player, Hitbox.new(player, plain))
	_check(_fx_count(main, SlashFx) == 1 and _art_fx(main).is_empty() and _heard("swing") and (_first_fx(main, SlashFx) as SlashFx).position == player.global_position + Vector2(0.0, -40.0),
		"FX: a plain swing, with no effect of its own and none named swing in the table, still draws the slash - at the character's height off the ground - and plays the swing sound")
	player.height = 0.0
	player.vz = 0.0
	# 这一段自己配了: 放出去的时候在出招的人身上放一次(跟着朝向翻), 声音用它自己的; 不再画挥砍
	var own := AttackDef.make({"duration": 0.3, "from": 0.1, "to": 0.2, "box": Rect2(0, 0, 50, 60), "damage": 1})
	own.fx = ArtFx.parse({"image": "res://assets/fx/glow.png", "time": 0.3, "facing": true}, "probe", _quiet())
	own.sound = AudioDB.parse_sound("res://assets/audio/sfx/crit.wav", "probe", _quiet())
	await _clear_fx(main)
	Sound.reset()
	player.facing = -1
	player.attack_active.emit(player, Hitbox.new(player, own))
	_check(_fx_count(main, SlashFx) == 0 and _art_fx(main).is_empty() and _heard("crit") and not _heard("swing"), "FX: a step with an effect of its own draws no slash over it and plays its own sound instead of the swing")
	player.fx_released.emit(player, own)
	battle.fx_released.emit(player, plain)
	_check(_art_fx(main).size() == 1 and _fx_specs(main) == [own.fx] and _fx_spots(main) == [player.global_position]
		and ((_art_fx(main)[0] as ArtFx).get_child(0) as Sprite2D).flip_h, "FX: a step that carries an effect plays it once when the step is released, on the caster, turned to the caster's side; a step without one plays nothing")

	# 技能: 技能表里配了自己的音效 / fx.cast / fx.hit, 判定段自己配了 fx
	SkillDB._reset()
	SkillDB._parse({"basic": {"ground": [{"sound": "res://assets/audio/sfx/swing.wav", "fx": {"image": "res://assets/fx/glow.png", "time": 0.2}}], "air": {}}, "skills": [
		{"id": "p_cast", "name": "P Cast", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0],
			"sound": "res://assets/audio/sfx/hit.wav", "fx": {"cast": "res://assets/fx/glow.png", "hit": {"image": "res://assets/fx/spark.png", "time": 0.3}},
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "fx": {"image": "res://assets/fx/glow.png", "time": 0.2, "facing": true}}]},
		{"id": "p_cast_only", "name": "P Cast Only", "type": "attack", "icon": "res://icon.svg", "pos": [2, 0], "fx": {"cast": "res://assets/fx/glow.png"},
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10}]},
		{"id": "p_broken", "name": "P Broken", "type": "attack", "icon": "res://icon.svg", "pos": [1, 0], "sound": "res://assets/no_such.wav", "fx": "junk", "extra": 1,
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "fx": "res://assets/no_such.png"}]},
	]})
	SkillDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var p_cast := SkillDB.skill("p_cast")
	var p_broken := SkillDB.skill("p_broken")
	var cast_hit := SkillDB.attack(p_cast, 1)
	_check(SkillDB.errors.size() == 4 and p_cast != null and p_cast.sound.get("files", []) == ["res://assets/audio/sfx/hit.wav"] and str(p_cast.fx_cast.kind) == "image"
		and p_cast.fx_hit.time == 0.3 and cast_hit.fx.time == 0.2 and cast_hit.fx.facing and cast_hit.fx_hit == p_cast.fx_hit and cast_hit.sound.is_empty() and cast_hit.skill == "p_cast"
		and SkillDB.basic_steps()[0].sound.get("files", []) == ["res://assets/audio/sfx/swing.wav"] and SkillDB.basic_steps()[0].fx.time == 0.2
		and p_broken != null and p_broken.sound.is_empty() and p_broken.fx_cast.is_empty() and p_broken.fx_hit.is_empty() and SkillDB.attack(p_broken, 1).fx.is_empty(),
		"FX CONFIG: a skill names its own sound, the effect of casting it and the effect of its hits (the sound is the skill's own, played once when cast), and each hit may carry one of its own; a basic step may carry both. A missing file, junk and an unknown key are each reported and left out (%d messages)" % SkillDB.errors.size())
	await _clear_fx(main)
	Sound.reset()
	player.skill_cast.emit(p_cast, 1, 0)
	_check(_fx_specs(main) == [p_cast.fx_cast] and _fx_count(main, RingFx) == 0 and _voice_playing("res://assets/audio/sfx/hit.wav") != null and not _heard("cast"),
		"FX: casting a skill with an effect and a sound of its own plays them instead of the drawn ring and the cast sound")
	await _clear_fx(main)
	Sound.reset()
	battle.hit_landed.emit(player, slime, Hitbox.new(player, cast_hit), 4)
	_check(_fx_specs(main) == [p_cast.fx_hit] and _fx_count(main, SlashFx) == 0, "FX: the hits of that skill play its hit effect instead of the table's")
	await _clear_fx(main)
	Sound.reset()
	player.attack_active.emit(player, Hitbox.new(player, cast_hit))
	_check(_art_fx(main).is_empty() and _fx_count(main, SlashFx) == 0 and _heard("swing"), "FX: the step of a skill that casts with an effect draws no slash; it has no sound of its own, so the swing sound is used")
	player.fx_released.emit(player, cast_hit)
	_check(_fx_specs(main) == [cast_hit.fx], "FX: a hit segment with an effect of its own plays that one when it is released")
	# 技能配了放技能时的特效、判定段自己没配: 放技能的时候已经放过了, 判定放出去的时候不再画挥砍(声音照旧是 swing)
	var cast_only := SkillDB.attack(SkillDB.skill("p_cast_only"), 1)
	await _clear_fx(main)
	Sound.reset()
	player.attack_active.emit(player, Hitbox.new(player, cast_only))
	_check(cast_only.fx.is_empty() and not SkillDB.skill("p_cast_only").fx_cast.is_empty() and _fx_count(main, SlashFx) == 0 and _art_fx(main).is_empty() and _heard("swing"),
		"FX: a hit segment of a skill that casts with an effect draws no slash even when the segment carries no effect of its own - the cast effect already played; its sound is still the swing")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	var flame := SkillDB.skill("flame_slash")
	await _clear_fx(main)
	Sound.reset()
	player.skill_cast.emit(flame, 1, 0)
	_check(SkillDB.errors.is_empty() and flame.sound.get("files", []) == ["res://assets/audio/sfx/swing.wav"] and _fx_count(main, RingFx) == 0 and _art_fx(main).is_empty()
		and _voice_playing("res://assets/voice/en/cast.wav") != null and _voice_playing("res://assets/audio/sfx/swing.wav") != null,
		"FX: in the real table Flame Slash has a sound of its own and a voice line but no cast effect: the arc waits for release and the voice line plays")
	player.facing = 1

	# 怪物的一招: sound / fx.cast 只跟着第一段, 每一段自己还能写 fx; 怪出的招也放声
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "m_fx", "scene": "res://scenes/slime.tscn", "name": "M Fx", "hp": 10, "cost": 10,
			"attack": {"duration": 0.36, "active_to": 0.24, "box": [2, 0, 46, 26], "sound": "res://assets/audio/sfx/crit.wav",
				"fx": {"cast": "res://assets/fx/glow.png", "hit": {"image": "res://assets/fx/spark.png", "time": 0.3}}},
			"skills": [{"name": "M Skill", "duration": 0.4, "cooldown": 3, "sound": "res://assets/audio/sfx/hit.wav", "fx": {"cast": "res://assets/fx/spark.png"},
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 5}, {"from": 0.25, "to": 0.35, "box": [0, 0, 50, 60], "damage": 5, "fx": {"image": "res://assets/fx/glow.png", "time": 0.2}}]}]},
		{"id": "m_bad", "scene": "res://scenes/slime.tscn", "name": "M Bad", "hp": 10, "cost": 10, "attack": {"duration": 0.36, "active_to": 0.24, "box": [2, 0, 46, 26], "sound": "res://assets/audio/no_such.wav", "fx": "junk"}},
	]})
	MonsterDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var m_fx := MonsterDB.monster("m_fx")
	var m_skill: AttackDef = m_fx.skills[0].attack if m_fx != null else null
	_check(MonsterDB.errors.size() == 2 and m_fx != null and m_fx.attack.sound.get("files", []) == ["res://assets/audio/sfx/crit.wav"] and str(m_fx.attack.fx.kind) == "image" and m_fx.attack.fx.time == -1.0
		and m_fx.attack.fx_hit.time == 0.3 and m_skill != null and m_skill.sound.get("files", []) == ["res://assets/audio/sfx/hit.wav"] and str(m_skill.fx.path).ends_with("spark.png")
		and m_skill.segments.size() == 1 and m_skill.segments[0].fx.time == 0.2 and m_skill.segments[0].sound.is_empty()
		and MonsterDB.monster("m_bad").attack.sound.is_empty() and MonsterDB.monster("m_bad").attack.fx.is_empty(),
		"FX CONFIG: a monster's move names a sound and a cast effect that ride on its first hit segment, a hit effect for when it connects, and each segment may carry an effect of its own; junk and a missing file are reported and left out (%d messages)" % MonsterDB.errors.size())
	var m := _spawn_monster(main, "m_fx", Vector2(820.0, 464.0))
	await _clear_fx(main)
	Sound.reset()
	m.attack_active.emit(m, Hitbox.new(m, m.attack))
	_check(_voice_playing("res://assets/audio/sfx/crit.wav") != null and _fx_count(main, SlashFx) == 0, "FX: a monster's move with a sound of its own plays it when the strike is released - and draws no slash")
	Sound.reset()
	slime.attack_active.emit(slime, Hitbox.new(slime, slime.attack))
	_check(not _heard("swing") and get_tree().root.get_node("Sound").voices_busy() == 0 and _fx_count(main, SlashFx) == 0, "FX: a monster's move with no sound of its own is silent (the swing sound is the character's) and draws no slash")
	m.queue_free()
	MonsterDB._reset()
	MonsterDB.ensure_loaded()

	# 可破坏物碎了: 自己配了碎的特效放它, 不然特效表的 break, 再没有才画碎片; 碎的声音总是放
	var crate := _spawn_breakable(main, "supply_crate", Vector2(620.0, 520.0))
	var barrel := _spawn_breakable(main, "barrel", Vector2(560.0, 520.0))
	var crate_art: ArtNode = null
	for child in crate.get_children():
		if child is ArtNode:
			crate_art = child
	crate.take_hit(player)   # 挨了一下还没碎: 换成"挨过打"的画面
	_check(crate_art != null and crate_art.position == crate.size * 0.5 and crate_art.current() == "hit" and crate.left == crate.def.hits - 1,
		"FX: the pictures of a breakable stand on the middle of its footprint, and one struck but left standing switches to its hit picture")
	crate.left = crate.def.hits
	await _clear_fx(main)
	Sound.reset()
	battle.breakable_broken.emit(crate, player)
	_check(_fx_specs(main) == [crate.def.visual["break"]] and _fx_spots(main) == [crate.foot()] and _fx_count(main, DebrisFx) == 0 and _heard("breakable_break"),
		"FX: a breakable with a breaking effect of its own plays it where it stood, instead of the debris - and still sounds like breaking")
	await _clear_fx(main)
	Sound.reset()
	battle.breakable_broken.emit(barrel, player)
	_check(_art_fx(main).is_empty() and _fx_count(main, DebrisFx) == 1 and _heard("breakable_break"), "FX: one without, with no effect named break in the table, still bursts into drawn debris")
	Sound.reset()
	battle.breakable_hit.emit(player, Hitbox.new(player, plain), barrel)
	_check(_heard("breakable_hit"), "FX: hitting a breakable without breaking it has its own sound")

	# 陷阱弹出来 / 伤了人
	var trap := _spawn_trap(main, "spike_trap", Vector2(240.0, 0.0))
	await _clear_fx(main)
	Sound.reset()
	battle.trap_triggered.emit(trap)
	_check(_fx_specs(main) == [FxDB.effect("trap_fire")] and _fx_spots(main) == [trap.area().get_center()] and _voice_playing("res://assets/audio/sfx/spike.wav") != null
		and get_tree().root.get_node("Sound").voices_busy() == 1,
		"FX: a trap going off plays the trap_fire effect over the ground it covers and one sound - its own when it has one")
	# 表里 spike_trap 自己写的那一段和 audio.json 的 trap_fire 是同一个文件, 听不出是谁放的: 换成另一个文件再听
	var trap_sound: Dictionary = trap.def.sound
	trap.def.sound = AudioDB.parse_sound("res://assets/audio/sfx/click.wav", "probe", _quiet())
	await _clear_fx(main)
	Sound.reset()
	battle.trap_triggered.emit(trap)
	var own_trap_sound: bool = _voice_playing("res://assets/audio/sfx/click.wav") != null and _voice_playing("res://assets/audio/sfx/spike.wav") == null \
		and get_tree().root.get_node("Sound").voices_busy() == 1
	trap.def.sound = trap_sound
	_check(own_trap_sound, "FX: a trap's own sound is played instead of the table's trap_fire, not on top of it")
	await _clear_fx(main)
	var bare_trap := _spawn_trap(main, "needle_trap", Vector2(240.0, 120.0))
	Sound.reset()
	battle.trap_triggered.emit(bare_trap)
	_check(_fx_specs(main) == [FxDB.effect("trap_fire")] and _heard("trap_fire") and get_tree().root.get_node("Sound").voices_busy() == 1,
		"FX: ... and the table's trap_fire sound when it does not")
	Sound.reset()
	battle.trap_hit.emit(player, trap, 3)
	_check(_heard("trap_hit"), "FX: a trap hurting someone plays the trap_hit sound")

	# 特效表里配了 swing / cast / break 的时候盖过程序画的
	FxDB._reset()
	FxDB._parse({"effects": {"swing": {"image": "res://assets/fx/glow.png", "time": 0.2, "facing": true}, "cast": {"image": "res://assets/fx/spark.png", "time": 0.3},
		"break": {"image": "res://assets/fx/glow.png", "time": 0.3}}})
	FxDB._loaded = true
	player.facing = 1
	await _clear_fx(main)
	player.attack_active.emit(player, Hitbox.new(player, plain))
	var table_swing: bool = _fx_specs(main) == [FxDB.effect("swing")] and _fx_count(main, SlashFx) == 0 and not ((_art_fx(main)[0] as ArtFx).get_child(0) as Sprite2D).flip_h
	player.facing = -1
	await _clear_fx(main)
	player.attack_active.emit(player, Hitbox.new(player, plain))
	table_swing = table_swing and ((_art_fx(main)[0] as ArtFx).get_child(0) as Sprite2D).flip_h
	await _clear_fx(main)
	player.skill_cast.emit(flame, 1, 0)
	var table_cast: bool = _fx_specs(main) == [FxDB.effect("cast")] and _fx_count(main, RingFx) == 0
	await _clear_fx(main)
	battle.breakable_broken.emit(barrel, player)
	_check(table_swing and table_cast and _fx_specs(main) == [FxDB.effect("break")] and _fx_count(main, DebrisFx) == 0,
		"FX: with swing, cast and break written in the table those replace the drawn slash (turned to the character's side), ring and debris")
	FxDB._reset()
	FxDB.ensure_loaded()
	_check(FxDB.errors.is_empty() and FxDB.ids().size() == 54 and FxDB.has("die"), "FX: the real table loads again after the probes")

	# 其余几处: 人物挨打 / 死了、捡东西 / 捡金币、技能放不出来
	Sound.reset()
	battle.hit_landed.emit(slime, player, Hitbox.new(slime, slime.attack), 3)
	var hurt_ok := _heard("hurt") and not _heard("hit") and not _heard("crit")
	Sound.reset()
	battle.entity_died.emit(player)
	var dead_ok: bool = _heard("player_dead") and get_tree().root.get_node("Sound").voices_busy() == 1   # player_dead 和 die 是同一个文件: 只听得出放没放、放了几声
	Sound.reset()
	player.item_picked.emit(ItemDB.item("iron_scrap"), 1, 0)
	player.gold_picked.emit(25, player.global_position)
	player.skill_failed.emit(flame, "Not enough MP")
	var pocketed: bool = get_tree().root.get_node("Sound").voices_busy() == 3   # pickup 和 gold 是同一个文件: 数有几声
	_check(hurt_ok and dead_ok and pocketed and _heard("pickup") and _heard("gold") and _heard("cast_fail"),
		"FX: the character taking a hit hears hurt instead of hit / crit, the character dying player_dead instead of die; picking something up, pocketing gold and a skill that will not cast each have their sound")
	# 用了消耗品 / 奇遇房的事件: 自己配了的音效盖过通用的; 事件没用成是 ui_error
	Sound.reset()
	var potion := ItemDB.item("potion_hp_small")
	var potion_sound: Dictionary = potion.sound
	potion.sound = AudioDB.parse_sound("res://assets/audio/sfx/click.wav", "probe", _quiet())
	player.item_used.emit(potion, {"hp": 5})
	var own_item := _voice_playing("res://assets/audio/sfx/click.wav") != null and _voice_playing("res://assets/audio/sfx/potion.wav") == null
	potion.sound = potion_sound
	Sound.reset()
	player.item_used.emit(potion, {"hp": 5})
	var table_item := _voice_playing("res://assets/audio/sfx/potion.wav") != null
	var event := RoomEvent.new()
	event.def = EventDef.new()
	event.def.sound = AudioDB.parse_sound("res://assets/audio/sfx/click.wav", "probe", _quiet())
	Sound.reset()
	_game(main).event_used.emit(event, {"hp": 5})
	var own_event := _voice_playing("res://assets/audio/sfx/click.wav") != null and _voice_playing("res://assets/audio/sfx/potion.wav") == null
	event.def.sound = {}
	Sound.reset()
	_game(main).event_used.emit(event, {"hp": 5})
	var table_event := _voice_playing("res://assets/audio/sfx/potion.wav") != null
	Sound.reset()
	_game(main).event_used.emit(event, {"reason": "Not enough gold"})
	var refused := _heard("ui_error") and _voice_playing("res://assets/audio/sfx/potion.wav") == null
	event.free()
	_check(own_item and table_item and own_event and table_event and refused,
		"FX: using a consumable and using a room event each play the sound written on that item / event, or the table's potion / event when none is; an event that will not work plays ui_error and nothing else")
	# 交了任务 / 达成了成就、换了地点、清空了房间 / 通关。清房间和通关的两段在真的表里是同一个文件(通关还可能顺带达成成就、再响一声):
	# 换成探针的表, 三段各用一个文件, 才听得出是谁放的
	Sound.reset()
	player.quests.quest_completed.emit("slime_hunt", {})
	player.quests.achievement_unlocked.emit(AchievementDB.achievement("slayer_1"))
	var quest_ok := _heard("quest")
	Sound.reset()
	_game(main).place_changed.emit(_dungeon(main))
	var door_ok := _heard("door")
	AudioDB._reset()
	AudioDB._parse({"sounds": {"room_clear": "res://assets/audio/sfx/door.wav", "dungeon_clear": "res://assets/audio/sfx/crit.wav", "quest": "res://assets/audio/sfx/fail.wav"}})
	AudioDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	Sound.reset()
	_dungeon(main)._clear_room()
	var room_clear_ok := _voice_playing("res://assets/audio/sfx/door.wav") != null
	var dungeon_clear_ok := _voice_playing("res://assets/audio/sfx/crit.wav") != null
	AudioDB._reset()
	AudioDB.ensure_loaded()
	_check(quest_ok and door_ok and room_clear_ok and dungeon_clear_ok and AudioDB.errors.is_empty(),
		"FX: a quest turned in, an achievement, entering a place, clearing a room and clearing the dungeon each play their sound (the last two checked with files of their own)")
	await _drop(main)
	Sound.reset()

# ---------------------------------------------------------------- 音频: 配置 / 音量 / 放声音 / 配乐
func _test_audio() -> void:
	AudioDB.ensure_loaded()
	_check(AudioDB.errors.is_empty() and AudioDB.bgm("title").get("files", []) == ["res://assets/audio/bgm/title.ogg"] and AudioDB.bgm("town").fade == AudioDB.DEFAULT_FADE
		and AudioDB.bgm("nope").is_empty() and AudioDB.sound_ids().size() == 29 and AudioDB.has_sound("hit") and not AudioDB.has_sound("nope") and AudioDB.sound("nope").is_empty()
		and AudioDB.sound("hit").get("files", []) == ["res://assets/audio/sfx/hit.wav"] and AudioDB.sound("hit").pitch == Vector2(0.9, 1.1) and AudioDB.sound("hit").gap == 0.04
		and AudioDB.sound("hit").volume == 0.0 and AudioDB.sound("hit").bus == "sfx" and AudioDB.sound("miss").get("files", []) == ["res://assets/audio/sfx/fail.wav"]
		and AudioDB.sound("miss").pitch == Vector2.ONE and AudioDB.sound("miss").gap == 0.0 and AudioDB.sound("breakable_break").volume == -3.0 and AudioDB.sound("breakable_break").pitch == Vector2(0.8, 0.9)
		and AudioDB.stream("res://assets/audio/sfx/hit.wav") is AudioStreamWAV and AudioDB.stream("res://assets/audio/bgm/town.ogg") is AudioStreamOggVorbis
		and AudioDB.stream("res://assets/audio/no_such.wav") == null,
		"AUDIO CONFIG: audio.json loads without errors - the default music of each place and one sound per event, carrying the keys it was given; a file that does not exist reads as nothing")
	# 代码里放过的每个事件名都得在表里(名字拼错了不会悄悄没声)
	var played := {}
	var re := RegEx.new()
	re.compile("\"([a-z_]{2,})\"")
	var calls := RegEx.new()
	calls.compile("Sound\\.play\\(|(?<![A-Za-z_])_sound\\(")
	for file in DirAccess.get_files_at("res://scripts"):
		if not file.ends_with(".gd"):
			continue
		for line in FileAccess.get_file_as_string("res://scripts/" + file).split("\n"):
			if calls.search(line) != null:
				for found in re.search_all(line):
					played[found.get_string(1)] = true
	var missing: Array = []
	for id in played:
		if not AudioDB.has_sound(str(id)):
			missing.append(id)
	_check(played.size() >= 20 and missing.is_empty(), "AUDIO CONFIG: every event name the code plays (%d of them) is written in the table  %s" % [played.size(), str(missing)])

	AudioDB._reset()
	AudioDB._parse({"bgm": {"ok": "res://assets/audio/bgm/town.ogg", "bad": "res://assets/audio/no_such.ogg", "list": ["res://assets/audio/bgm/title.ogg"],
		"obj": {"files": ["res://assets/audio/bgm/title.ogg", "res://assets/audio/no_such.ogg"], "volume": "loud", "fade": -1, "hour": 1}},
		"sounds": {"s": {"files": "res://assets/audio/sfx/hit.wav", "pitch": [1.2, 0.8], "gap": -1, "bus": "music"}, "t": ["res://assets/audio/sfx/hit.wav", 5], "u": []}, "extra": 1})
	AudioDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var junk_music: Dictionary = AudioDB.parse_music("junk", "probe", _collect([]))
	_check(AudioDB.errors.size() == 10 and AudioDB.bgm("ok").get("files", []) == ["res://assets/audio/bgm/town.ogg"] and AudioDB.bgm("bad").is_empty()
		and AudioDB.bgm("list").get("files", []) == ["res://assets/audio/bgm/title.ogg"] and AudioDB.bgm("obj").get("files", []) == ["res://assets/audio/bgm/title.ogg"]
		and AudioDB.bgm("obj").volume == 0.0 and AudioDB.bgm("obj").fade == AudioDB.DEFAULT_FADE and AudioDB.sound("s").pitch == Vector2.ONE and AudioDB.sound("s").gap == 0.0
		and AudioDB.sound("s").bus == "sfx" and AudioDB.sound("t").get("files", []) == ["res://assets/audio/sfx/hit.wav"] and AudioDB.sound("u").is_empty() and junk_music.is_empty(),
		"AUDIO CONFIG: an unknown key, a file that is not there, a bad volume, fade, pitch, gap or bus are each reported and fall back while the rest of the sound is kept; a sound left with no file is nothing (%d messages)" % AudioDB.errors.size())
	AudioDB._reset()
	AudioDB.ensure_loaded()

	# 配音
	VoiceDB.ensure_loaded()
	_check(VoiceDB.errors.is_empty() and VoiceDB.has_line("level_up") and VoiceDB.has_line("hurt") and not VoiceDB.has_line("dead") and VoiceDB.has_line("skill.flame_slash")
		and VoiceDB.key_of("hurt", "berserker") == "hurt@berserker" and VoiceDB.key_of("hurt", "swordsman") == "" and VoiceDB.key_of("hurt", "blood_lord") == "hurt@berserker"
		and VoiceDB.key_of("level_up", "blade_god") == "level_up" and VoiceDB.line("level_up", "", "en") == "res://assets/voice/en/level_up.wav"
		and VoiceDB.line("level_up", "", "zh_CN") == "res://assets/voice/zh_CN/level_up.wav" and VoiceDB.line("level_up", "", "fr") == "res://assets/voice/en/level_up.wav"
		and VoiceDB.line("hurt", "berserker", "zh_CN") == "res://assets/voice/en/cast.wav" and VoiceDB.line("hurt", "swordsman") == "" and VoiceDB.line("nope") == "" and VoiceDB.volume() == 0.0,
		"VOICE CONFIG: voices.json loads without errors - a line per language, a line for one class overriding the general one down that class's line, and the fallback language for the rest")
	VoiceDB._reset()
	VoiceDB._parse({"fallback": "fr", "volume": "loud", "voices": {"ok": {"en": "res://assets/voice/en/level_up.wav"}, "bad": {"en": "res://assets/no_such.wav"},
		"lang": {"xx": "res://assets/voice/en/cast.wav"}, "job@nope": {"en": "res://assets/voice/en/cast.wav"}, "@x": {"en": "res://assets/voice/en/cast.wav"},
		"x@": {"en": "res://assets/voice/en/cast.wav"}, "y@@z": {"en": "res://assets/voice/en/cast.wav"}, "junk": "x"}, "extra": 1})
	VoiceDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	_check(VoiceDB.errors.size() == 10 and VoiceDB.key_of("ok") == "ok" and VoiceDB.key_of("bad") == "" and VoiceDB.key_of("lang") == "" and VoiceDB.key_of("hurt", "nope") == ""
		and VoiceDB.line("ok", "", "fr") == "res://assets/voice/en/level_up.wav" and VoiceDB.volume() == 0.0,
		"VOICE CONFIG: an unknown fallback language or key, a bad volume, a file that is not there, an unknown language, an unknown class, a malformed id and junk are each reported and left out (%d messages)" % VoiceDB.errors.size())
	VoiceDB._reset()
	VoiceDB.ensure_loaded()

	# 音量: 记在设置里, 套到三条总线上
	_check(Settings.BUSES == AudioDB.BUSES and Settings.volume("bgm") == 100.0 and Settings.volume("nope") == 100.0, "AUDIO: three buses - music, effects and voice - each at full volume to begin with")
	Settings.set_volume("sfx", 37.5)
	Settings.set_volume("bgm", 0.0)
	Settings.set_volume("nope", 50.0)
	Settings.set_volume("voice", 150.0)
	var capped: bool = Settings.volume("voice") == 100.0   # 设的时候当场夹到 100, 不等下次读文件
	Settings._reset()
	Settings.ensure_loaded()
	_check(capped and Settings.volume("sfx") == 37.5 and Settings.volume("bgm") == 0.0 and Settings.volume("voice") == 100.0, "AUDIO: a volume is remembered in the settings file; above 100 means 100 - at once and after reading the file - and an unknown bus changes nothing")
	# 拖滑块: 只记着不写盘, 松手(store_volumes)才写
	Settings.set_volume("sfx", 12.0, false)
	Settings.store_volumes()
	Settings.set_volume("sfx", 55.0, false)
	Settings._reset()
	Settings.ensure_loaded()
	var dragged: bool = is_equal_approx(Settings.volume("sfx"), 12.0)
	Settings.set_volume("sfx", 37.5)
	_check(dragged, "AUDIO: a volume set without persisting is only written to the settings file when asked for (the slider does that when the drag ends)")
	var sound: SoundPlayer = get_tree().root.get_node("Sound")
	var wired := true
	for bus in Settings.BUSES:
		var idx := AudioServer.get_bus_index(bus)
		wired = wired and idx >= 0 and AudioServer.get_bus_send(idx) == "Master"
	sound.apply_volumes()
	_check(wired and is_equal_approx(sound.volume_of("sfx"), 37.5) and sound.volume_of("bgm") == 0.0 and is_equal_approx(sound.volume_of("voice"), 100.0)
		and AudioServer.is_bus_mute(AudioServer.get_bus_index("bgm")) and not AudioServer.is_bus_mute(AudioServer.get_bus_index("sfx")),
		"AUDIO: the three buses exist and lead to Master; applying the settings sets each bus, muting the one at zero")
	sound.set_volume("bgm", 55.0)
	sound.set_volume("bgm", 500.0)
	var full: bool = is_equal_approx(sound.volume_of("bgm"), 100.0) and not AudioServer.is_bus_mute(AudioServer.get_bus_index("bgm")) \
		and is_zero_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("bgm")))   # 总线上也就是 0 分贝: 超过 100 的夹回 100, 不放大
	sound.set_volume("bgm", 55.0)
	var half: bool = absf(sound.volume_of("bgm") - 55.0) < 0.5
	sound.set_volume("nope", 10.0)
	_check(full and half and sound.volume_of("nope") == 0.0 and Settings.volume("bgm") == 0.0, "AUDIO: a bus can be set straight (0 mutes it, over 100 is 100) without touching the saved setting; an unknown bus is nothing")
	Settings.reset_options()
	sound.apply_volumes()
	Settings._store(Settings.SECTION_VOLUME, "bgm", 150.0)
	Settings._store(Settings.SECTION_VOLUME, "sfx", -5.0)
	Settings._store(Settings.SECTION_VOLUME, "voice", "loud")
	Settings._reset()
	Settings.ensure_loaded()
	_check(Settings.volume("bgm") == 100.0 and Settings.volume("sfx") == 100.0 and Settings.volume("voice") == 100.0, "AUDIO: a volume in the settings file that is not a number from 0 to 100 reads as the default")

	# 放一段音效
	sound.reset()
	_check(not sound.play("nope") and not sound.play_sound({}) and sound.voices_busy() == 0, "AUDIO: an event name the table does not have plays nothing")
	var played_hit: bool = sound.play("hit") and sound.voices_busy() == 1 and _heard("hit")
	var again: bool = sound.play("hurt") and sound.voices_busy() == 2
	sound._last["res://assets/audio/sfx/hit.wav"] = float(Time.get_ticks_msec()) / 1000.0 + 10.0
	var too_soon: bool = not sound.play("hit") and sound.voices_busy() == 2
	sound.reset()
	_check(played_hit and again and too_soon and sound.play("hit") and sound.voices_busy() == 1,
		"AUDIO: playing an event starts one voice; the same file is not started again within its gap, another sound is; reset() forgets what was played")
	var voice: AudioStreamPlayer = _voice_playing("res://assets/audio/sfx/hit.wav")
	_check(voice != null and voice.bus == "sfx" and voice.pitch_scale >= 0.9 and voice.pitch_scale <= 1.1 and is_equal_approx(voice.volume_db, 0.0),
		"AUDIO: a voice plays on the effects bus at its written pitch range and full volume when nothing else is said")
	var exact := AudioDB.parse_sound({"files": ["res://assets/audio/sfx/click.wav"], "pitch": 2, "volume": -6, "bus": "voice"}, "probe", _quiet())
	sound.reset()
	sound.play_sound(exact)
	voice = _voice_playing("res://assets/audio/sfx/click.wav")
	_check(voice != null and voice.bus == "voice" and is_equal_approx(voice.pitch_scale, 2.0) and is_equal_approx(voice.volume_db, -6.0),
		"AUDIO: a fixed pitch, a volume in decibels and the voice bus are honoured as written")
	# 按远近变轻: 离听的人(镜头看着的那一点)960 像素以外听不见
	var near := AudioDB.parse_sound("res://assets/audio/sfx/click.wav", "probe", _quiet())
	sound.reset()
	sound._hearing = Vector2(640.0, 360.0)
	var faded: bool = sound.play_sound(near, Vector2(1120.0, 360.0))
	voice = _voice_playing("res://assets/audio/sfx/click.wav")
	_check(faded and voice != null and is_equal_approx(voice.volume_db, linear_to_db(0.5)) and not sound.play_sound(near, Vector2(2640.0, 360.0)) and sound.voices_busy() == 1,
		"AUDIO: a sound placed halfway to the hearing range is half as loud and one beyond it is not started at all")
	sound.reset()
	sound.play_sound(near, Vector2(2000.0, 2000.0))
	_check(sound.voices_busy() == 0 and sound.play_sound(near) and is_equal_approx((_voice_playing("res://assets/audio/sfx/click.wav") as AudioStreamPlayer).volume_db, 0.0),
		"AUDIO: a sound with no position is not faded")
	# 同时最多 MAX_VOICES 个, 都在响的时候抢最早响的那个
	sound.reset()
	var burst := AudioDB.parse_sound("res://assets/audio/sfx/click.wav", "probe", _quiet())
	for i in 30:
		sound.play_sound(burst)
	_check(sound._voices.size() == SoundPlayer.MAX_VOICES and sound.voices_busy() == SoundPlayer.MAX_VOICES, "AUDIO: at most %d voices at once; a further one takes over the oldest" % SoundPlayer.MAX_VOICES)

	# 配音: 一次只放一句, 按职业 / 语言找那句
	sound.reset()
	_check(not sound.voice("nope"), "AUDIO: a line the table does not have is not played")
	sound.reset()
	var spoke: bool = sound.voice("level_up", "swordsman") and sound.voice_busy()
	var crowded: bool = not sound.voice("level_up", "swordsman")
	voice = _voice_playing("res://assets/voice/en/level_up.wav")
	_check(spoke and crowded and voice != null and voice.bus == "voice" and is_equal_approx(voice.pitch_scale, 1.0), "AUDIO: one voice line plays at a time on the voice bus, never pitched")
	I18n.set_locale("zh_CN")
	sound.reset()
	var chinese: bool = sound.voice("level_up", "swordsman")
	I18n.set_locale("en")
	_check(chinese and _voice_playing("res://assets/voice/zh_CN/level_up.wav") != null and I18n.current() == "en", "AUDIO: the line is picked in the current language")
	sound.reset()
	var berserk: bool = sound.voice("hurt", "berserker") and _voice_playing("res://assets/voice/en/cast.wav") != null
	sound.reset()
	_check(berserk and not sound.voice("hurt", "swordsman") and not sound.voice("dead", "swordsman"), "AUDIO: a class with a line of its own hears it; a class with none, or a line nobody recorded, stays silent")

	# 背景音乐: 同一首不从头放, 换的时候交叉淡化
	sound.reset()
	sound.play_music(AudioDB.bgm("title"))
	var first: AudioStreamPlayer = sound._now
	_check(first != null and sound.current_music().ends_with("title.ogg") and sound.music_playing() and first.bus == "bgm" and first.playing
		and bool(first.stream.get("loop")) and is_equal_approx(first.volume_db, -SoundPlayer.FADE_RANGE), "AUDIO: a piece of music starts on the music bus, looping, fading in from silence")
	await _step(70)
	_check(is_equal_approx(first.volume_db, 0.0), "AUDIO: ... to full volume after a second")
	sound.play_music(AudioDB.bgm("title"))
	_check(sound._now == first and sound.current_music().ends_with("title.ogg"), "AUDIO: asking for the piece already playing does not start it over")
	sound.play_music(AudioDB.bgm("town"))
	var second: AudioStreamPlayer = sound._now
	_check(second != null and second != first and sound.current_music().ends_with("town.ogg") and sound._was == first and first.playing
		and is_equal_approx(second.volume_db, -SoundPlayer.FADE_RANGE), "AUDIO: a different piece starts silent and fades in over a second while the old one is still heard")
	await _step(70)
	_check(sound._was == null and not first.playing and is_equal_approx(second.volume_db, 0.0) and sound.current_music().ends_with("town.ogg"), "AUDIO: after the crossfade only the new piece is left, at full volume")
	sound.play_music({"files": ["res://assets/audio/bgm/title.ogg"], "fade": 0.0, "volume": -6.0})
	_check(sound._was == null and not second.playing and sound._now != null and sound._now != second and is_equal_approx(sound._now.volume_db, -6.0),
		"AUDIO: a fade of zero cuts straight over and the piece's own volume is honoured")
	sound.play_music({"files": ["res://assets/audio/sfx/hit.wav"], "fade": 0.0})
	var wav := sound._now.stream as AudioStreamWAV if sound._now != null else null
	_check(wav != null and wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_begin == 0 and wav.loop_end > 0, "AUDIO: a WAV file used as music is made to loop too")
	sound.play_music({"files": ["res://assets/audio/no_such.ogg"], "fade": 0.0})
	_check(sound._now == null and sound.current_music() == "", "AUDIO: a piece whose file cannot be read stops the music instead")
	sound.play_music(AudioDB.bgm("town"))
	sound.stop_music()
	_check(sound.current_music() == "" and sound.music_playing(), "AUDIO: stopping lets the piece fade out first")
	await _step(70)
	var silent: bool = not sound.music_playing() and sound._now == null and sound._was == null
	for p: AudioStreamPlayer in sound._music:
		silent = silent and not p.playing
	_check(silent, "AUDIO: ... and then it is silent on both players - the piece that was still fading out when the next one started (hit.wav) is not left playing behind it")
	# 停了(淡出中)马上又放别的、新曲子落在另一个播放器上: 淡出的那一首接着淡完、不留在后台一直响(以前它被 _was = _now 抹掉, 没人管了)
	sound.play_music(AudioDB.bgm("town"))
	sound.play_music(AudioDB.bgm("dungeon"))   # 交叉淡入: 这一首在另一个播放器上
	var fading: AudioStreamPlayer = sound._now
	await _step(70)
	sound.stop_music()
	var leaving: AudioStreamPlayer = sound._was
	sound.play_music(AudioDB.bgm("title"))
	var fresh: AudioStreamPlayer = sound._now
	await _step(70)
	_check(fading != null and leaving == fading and fresh != null and fresh != leaving and not leaving.playing and fresh.playing and sound._was == null
		and sound.current_music().ends_with("title.ogg"),
		"AUDIO: a piece that was still fading out when another one starts on the other player fades out and stops - it is not left sounding behind the new one")
	sound.stop_music()
	await _step(70)

	# 谁放配乐: 城镇 = 这条街自己的, 没有用城镇的, 再没有用 audio.json 的; 地牢 = 这个房间挑的, 没有用 audio.json 的
	var main := await _spawn()
	var game := _game(main)
	var map := game.place as PlaceMap
	var street: Place = map.current
	var town_bgm: Dictionary = map.def.bgm
	_check(map.place_changed.is_connected(game._on_town_place_changed) and game.place_changed.is_connected(game._update_music), "AUDIO: the game listens for the place and the district changing to re-think the music")
	_check(sound.current_music().ends_with("town.ogg"), "AUDIO: entering the town starts its music")
	street.def.bgm = AudioDB.parse_music("res://assets/audio/bgm/title.ogg", "probe", _quiet())
	game._update_music()
	var own_street: bool = sound.current_music().ends_with("title.ogg")
	street.def.bgm = {}
	map.def.bgm = AudioDB.parse_music("res://assets/audio/bgm/dungeon.ogg", "probe", _quiet())
	game._update_music()
	var own_town: bool = sound.current_music().ends_with("dungeon.ogg")
	map.def.bgm = {}   # 城镇自己也没写
	game._update_music()
	var table_town: bool = sound.current_music().ends_with("town.ogg") and sound.current_music() != "res://assets/audio/bgm/dungeon.ogg"
	map.def.bgm = town_bgm   # 配置里的那一份还回去(这个 MapDef 是 TownDB 读进来的那一个, 别的测试还要对着文件核)
	game._update_music()
	_check(own_street and own_town and table_town and sound.current_music().ends_with("town.ogg"),
		"AUDIO: a street with music of its own switches to it, a town's music serves its other streets, and audio.json's town piece - not the dungeon's - serves a town without")
	await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	await _settle(main)
	var d := _dungeon(main)
	_check(d.room_entered.is_connected(game._on_room_entered) and sound.current_music().ends_with("dungeon.ogg") and Game.dungeon_music(d) == AudioDB.bgm("dungeon"), "AUDIO: a dungeon without music of its own plays audio.json's dungeon piece; the game listens for rooms changing to re-think it")
	_room(main)._bgm = AudioDB.parse_music("res://assets/audio/bgm/title.ogg", "probe", _quiet())
	game._update_music()
	var room_own: bool = sound.current_music().ends_with("title.ogg") and Game.dungeon_music(d) == _room(main).bgm()
	_room(main)._bgm = {}
	game._update_music()
	_check(room_own and sound.current_music().ends_with("dungeon.ogg"), "AUDIO: a room that picked a piece of its own has it played while the player is in it")
	await _drop(main)

	# 界面上的按钮: 点下去一声
	sound.reset()
	var b := UiKit.button("Go")
	get_tree().root.add_child(b)
	b.pressed.emit()
	_check(_heard("ui_click"), "AUDIO: every button built by UiKit plays the click sound when pressed")
	b.queue_free()
	await _step(1)
	sound.reset()

# ---------------------------------------------------------------- 界面的皮肤
## node 下面的 Label 上的字(递归)
func _labels_under(node: Node) -> PackedStringArray:
	var out := PackedStringArray()
	if node is Label:
		out.append((node as Label).text)
	for child in node.get_children():
		out.append_array(_labels_under(child))
	return out

## node 下面贴着 path 这张图的 TextureRect(没有 = null)
func _picture_showing(node: Node, path: String) -> TextureRect:
	if node is TextureRect and (node as TextureRect).texture != null and (node as TextureRect).texture.resource_path == path:
		return node
	for child in node.get_children():
		var found := _picture_showing(child, path)
		if found != null:
			return found
	return null

## node 下面直接拿着 theme 的控件有几个
func _themed_count(node: Node, theme: Theme) -> int:
	var n := 1 if (node is Control and (node as Control).theme == theme) else 0
	for child in node.get_children():
		n += _themed_count(child, theme)
	return n

func _test_ui_skin() -> void:
	SkinDB.ensure_loaded()
	_check(SkinDB.errors.is_empty() and SkinDB.cursor() == "res://assets/ui/skin/cursor.png" and SkinDB.cursor_hotspot() == Vector2.ZERO
		and SkinDB.title_bg() == "res://assets/atlas/cloister.png" and SkinDB.font() == null and SkinDB.font_size() == SkinDB.DEFAULT_FONT_SIZE
		and SkinDB.patch("panel").is_empty() and SkinDB.patch("button").is_empty() and SkinDB.bar("hp") == null and SkinDB.bar("nope") == null,
		"SKIN CONFIG: ui_skin.json loads without errors - only the mouse cursor and the title screen's backdrop are written in it; everything else stays as the engine draws it")
	SkinDB._reset()
	SkinDB._parse({"font": "res://assets/fonts/placeholder.fnt", "font_size": 18, "cursor": "res://assets/ui/skin/cursor.png", "cursor_hotspot": [3, 2],
		"title_bg": "res://assets/ui/title_bg.png", "panel": {"image": "res://assets/ui/skin/panel.png", "margin": 10}, "button": {"image": "res://assets/ui/skin/button.png"},
		"bars": {"hp": "res://assets/ui/skin/hp_fill.png", "mp": "res://assets/ui/skin/mp_fill.png", "exp": "res://assets/ui/skin/exp_fill.png"}})
	SkinDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var skin_font := SkinDB.font()
	var panel := UiKit.panel_style()
	var patch := panel as StyleBoxTexture
	_check(SkinDB.errors.is_empty() and skin_font is Font and SkinDB.font() == skin_font and (skin_font.get("fallbacks") as Array).size() == 1 and SkinDB.font_size() == 18
		and SkinDB.cursor_hotspot() == Vector2(3, 2) and SkinDB.patch("panel") == {"image": "res://assets/ui/skin/panel.png", "margin": 10.0}
		and SkinDB.patch("button") == {"image": "res://assets/ui/skin/button.png", "margin": SkinDB.DEFAULT_MARGIN}
		and SkinDB.bar("hp").resource_path == "res://assets/ui/skin/hp_fill.png" and SkinDB.bar("mp").resource_path == "res://assets/ui/skin/mp_fill.png"
		and SkinDB.bar("exp").resource_path == "res://assets/ui/skin/exp_fill.png" and UiKit.font() == skin_font and patch != null
		and patch.texture.resource_path == "res://assets/ui/skin/panel.png" and patch.texture_margin_left == 10.0 and patch.texture_margin_bottom == 10.0
		and patch.content_margin_left == UiKit.PANEL_SIDE and patch.content_margin_top == UiKit.PANEL_TOP and is_equal_approx(patch.modulate_color.a, 0.86),
		"SKIN: with everything written a panel takes the nine-patch picture and its margin but keeps the drawn panel's padding (windows stay the same size); the font falls back to the engine's for characters it lacks, the cursor gets its hotspot")
	var opaque := UiKit.panel_style(Color.TRANSPARENT, true) as StyleBoxTexture
	var framed := UiKit.panel_style(Color.RED, false)
	_check(opaque != null and is_equal_approx(opaque.modulate_color.a, 1.0) and framed is StyleBoxFlat and (framed as StyleBoxFlat).border_color == Color.RED,
		"SKIN: an opaque panel shows the picture unclouded; a panel asked for with a coloured border is still drawn flat so the border shows")
	var early := PanelContainer.new()   # 装皮肤之前就在场景树里的控件
	get_tree().root.add_child(early)
	UiKit.install_skin(get_tree())
	var theme := UiKit._theme
	var brightness := {}
	if theme != null:
		for state in ["normal", "hover", "pressed", "disabled"]:
			var sb := theme.get_stylebox(state, "Button")
			brightness[state] = (sb as StyleBoxTexture).modulate_color.r if sb is StyleBoxTexture else -1.0
	var states: bool = is_equal_approx(brightness.get("normal", -1.0), 0.86) and is_equal_approx(brightness.get("hover", -1.0), 1.0) \
		and is_equal_approx(brightness.get("pressed", -1.0), 0.7) and is_equal_approx(brightness.get("disabled", -1.0), 0.5) and brightness.size() == 4
	_check(theme != null and theme.default_font == skin_font and theme.default_font_size == 18 and states
		and theme.get_stylebox("focus", "Button") is StyleBoxEmpty
		and (theme.get_stylebox("normal", "Button") as StyleBoxTexture).content_margin_left == ThemeDB.get_default_theme().get_stylebox("normal", "Button").content_margin_left
		and (theme.get_stylebox("normal", "Button") as StyleBoxTexture).texture.resource_path == "res://assets/ui/skin/button.png",
		"SKIN: the theme gives every button the nine-patch picture - a little dim, as written when pointed at, darker when pressed, darkest when disabled - with the engine's padding (buttons stay the same size)")
	var layer := CanvasLayer.new()
	get_tree().root.add_child(layer)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UiKit.panel_style())
	layer.add_child(box)
	var inner := Control.new()
	box.add_child(inner)
	var btn := UiKit.button("Go")
	box.add_child(btn)
	var label := UiKit.label("Text", UiKit.TEXT, 17)
	box.add_child(label)
	await _step(1)
	_check(UiKit._theme == theme and early.theme == theme and box.theme == theme and inner.theme == null and btn.theme == null and btn.get_theme_font("font") == skin_font
		and label.get_theme_font("font") == skin_font and btn.get_theme_font_size("font_size") == 18 and label.get_theme_font_size("font_size") == 17
		and btn.get_theme_stylebox("normal") is StyleBoxTexture and is_equal_approx((btn.get_theme_stylebox("hover") as StyleBoxTexture).modulate_color.r, 1.0),
		"SKIN: installing the skin hands the theme to every control whose parent is not a control (a theme does not cross a CanvasLayer by itself); nested controls inherit it, and a label keeps its own size")
	# 画: 一张图画进一块矩形的三种铺法; 状态条的填充图
	var drew := [0]
	var canvas := Control.new()
	canvas.size = Vector2(100, 100)
	layer.add_child(canvas)
	var picture := Art.parse_backdrop("res://assets/backgrounds/town_test.png", "probe", _quiet())
	var sheet := Art.parse({"sheet": "res://assets/fx/spark.png", "frame": [48, 48]}, "probe", _quiet())
	var painter := func() -> void:
		var ok: bool = Art.draw(canvas, picture, Rect2(0, 0, 640, 360), "stretch") and Art.draw(canvas, picture, Rect2(0, 0, 640, 360), "cover") and Art.draw(canvas, picture, Rect2(0, 0, 640, 360), "tile")
		ok = ok and not Art.draw(canvas, {}, Rect2(0, 0, 10, 10)) and not Art.draw(canvas, sheet, Rect2(0, 0, 10, 10))
		for key in ["hp", "mp", "exp", ""]:
			UiKit.draw_fill(canvas, key, Rect2(0.0, 0.0, 40.0, 10.0), Color.RED)
		UiKit.draw_fill(canvas, "hp", Rect2(0.0, 0.0, 0.0, 10.0), Color.RED)
		drew[0] = 1 if ok else -1
	canvas.draw.connect(painter)
	canvas.queue_redraw()
	await _step(3)
	_check(drew[0] == 1, "SKIN: a single picture can be drawn into a rectangle stretched, covering or tiled and nothing else can; the bars are filled from their pictures without failing (a special gauge with no picture and an empty bar included)")
	var main := await _spawn_main()
	var hud: CanvasLayer = main.get_node("HUD")
	# 主场景进场景树的时候自己也装了一遍皮肤(主题是重新做的): 数它拿着的那一个
	var live := UiKit._theme
	_check(live != null and live != theme and live.default_font == skin_font and _themed_count(main, live) > 20 and _themed_count(hud, live) > 0
		and _themed_count(main, theme) == 0 and _first_label(main).get_theme_font("font") == skin_font,
		"SKIN: a main scene started after the skin was installed gets it on its own controls too (the character window's title and every other label use the skin's font)")
	# 选项窗口: 三条音量的滑块
	var game := _game(main)
	var sys: SystemUI = main.get_node("SystemUI")
	var sound: SoundPlayer = get_tree().root.get_node("Sound")
	game.open_system_menu()
	sys._on_menu(0)
	var sliders := sys.options_visible()
	for bus in Settings.BUSES:
		var s: HSlider = sys.volume_slider(bus)
		sliders = sliders and s != null and s.min_value == 0.0 and s.max_value == 100.0 and s.step == 1.0 and is_equal_approx(s.value, Settings.volume(bus)) and sys.volume_value(bus) == Settings.volume(bus)
	var texts := _labels_under(sys._game_page)
	_check(sliders and texts.has("BGM Volume") and texts.has("SFX Volume") and texts.has("Voice Volume") and texts.has("100"),
		"SKIN / OPTIONS: the options window's Game page holds a 0 ~ 100 slider for music, effects and voice, each showing the saved volume")
	sys.volume_slider("bgm").value = 20.0
	sys.volume_slider("sfx").value = 0.0
	_check(Settings.volume("bgm") == 20.0 and Settings.volume("sfx") == 0.0 and is_equal_approx(sound.volume_of("bgm"), 20.0) and AudioServer.is_bus_mute(AudioServer.get_bus_index("sfx"))
		and _labels_under(sys._game_page).has("20"), "SKIN / OPTIONS: moving a slider sets the bus on the spot (zero mutes); the number beside it follows")
	for bus in Settings.BUSES:
		sys.volume_slider(bus).drag_ended.emit(true)
	Settings._reset()
	Settings.ensure_loaded()
	_check(Settings.volume("bgm") == 20.0 and Settings.volume("sfx") == 0.0 and Settings.volume("voice") == 100.0,
		"SKIN / OPTIONS: the dragged volumes are saved to the settings file when the drag ends")
	sys._reset_all()
	_check(Settings.volume("bgm") == 100.0 and Settings.volume("sfx") == 100.0 and is_equal_approx(sound.volume_of("sfx"), 100.0) and sys.volume_value("bgm") == 100.0,
		"SKIN / OPTIONS: Reset to defaults puts the three volumes back to 100")
	await _press("ui_cancel")   # 选项窗口 -> 系统菜单
	await _press("ui_cancel")   # 系统菜单 -> 回到游戏
	_check(not sys.is_open() and not game.menu_open, "SKIN / OPTIONS: Esc leaves the options for the menu and then the game")
	await _drop(main)
	early.queue_free()
	layer.queue_free()
	await _step(1)

	# 写坏了: 每一样各报一条、当没写
	SkinDB._reset()
	SkinDB._parse({"font": "res://assets/no_such.fnt", "font_size": 0, "cursor": "res://assets/backgrounds/town_test.png", "cursor_hotspot": "left", "title_bg": 5,
		"panel": "junk", "button": {"image": "res://assets/no_such.png", "margin": 500}, "bars": {"hp": "res://assets/no_such.png", "mp": 5, "mana": "x"}, "extra": 1})
	SkinDB._loaded = true
	theme = UiKit._make_theme()
	_check(SkinDB.errors.size() == 11 and SkinDB.font() == null and SkinDB.font_size() == SkinDB.DEFAULT_FONT_SIZE and SkinDB.cursor() == "" and SkinDB.cursor_hotspot() == Vector2.ZERO
		and SkinDB.title_bg() == "" and SkinDB.patch("panel").is_empty() and SkinDB.patch("button").is_empty() and SkinDB.bar("hp") == null and UiKit.panel_style() is StyleBoxFlat and theme == null,
		"SKIN CONFIG: a font, picture or bar that cannot be read, a cursor picture over 256 px, a bad size, hotspot or margin, junk and unknown keys are each reported and left out, leaving the engine's looks (%d messages)" % SkinDB.errors.size())
	SkinDB._reset()
	SkinDB._parse({"panel": {"image": "res://assets/ui/skin/panel.png", "margin": 500}})
	SkinDB._loaded = true
	_check(SkinDB.errors.size() == 1 and SkinDB.patch("panel") == {"image": "res://assets/ui/skin/panel.png", "margin": SkinDB.DEFAULT_MARGIN},
		"SKIN CONFIG: a margin too wide for its picture is reported and the default margin is used")
	SkinDB._reset()
	SkinDB.ensure_loaded()
	UiKit.install_skin(get_tree())
	_check(SkinDB.errors.is_empty() and UiKit._theme == null and UiKit.font() == ThemeDB.fallback_font, "SKIN: the real skin loads again and takes the theme away")

# ---------------------------------------------------------------- 道具的掉落图 / 图标 / 金币堆 / 头像 / 选人界面的背景图
## node 下面的第一个 Label
func _first_label(node: Node) -> Label:
	if node is Label:
		return node
	for child in node.get_children():
		var found := _first_label(child)
		if found != null:
			return found
	return null

func _test_drops_art() -> void:
	ItemDB.ensure_loaded()
	var blade := ItemDB.item("drop_art_blade")
	var sword := ItemDB.item("iron_sword")
	_check(ItemDB.errors.is_empty() and blade != null and blade.drop == "res://assets/drops/ember_blade.png" and blade.icon_crop == Rect2(12, 8, 60, 52)
		and blade.icon == Art.icon_key(blade.drop, blade.icon_crop) and UiKit.icon(blade.icon).get_size() == Vector2(48, 42) and blade.sound.is_empty()
		and sword != null and sword.drop == "" and sword.icon == "res://assets/icons/iron_sword.png" and sword.icon_crop == Rect2() and UiKit.icon(sword.icon) == Art.texture(sword.icon),
		"ITEM ART: an item may name the picture that lies on the ground; written without an icon, the icon is cut out of that picture (the crop scaled until its longest side is a slot wide). An item that says nothing is as before")
	ItemDB._reset()
	ItemDB._parse({
		"slots": [{"id": "weapon", "name": "Weapon"}],
		"rarities": [{"id": "common", "name": "Common", "color": "#ffffff"}],
		"tabs": [{"id": "equipment", "name": "Gear"}, {"id": "consumable", "name": "Potions"}, {"id": "material", "name": "Materials"}],
		"items": [
			{"id": "p_drop", "name": "P Drop", "type": "material", "rarity": "common", "drop": "res://assets/drops/ember_blade.png"},
			{"id": "p_crop", "name": "P Crop", "type": "material", "rarity": "common", "drop": "res://assets/drops/ember_blade.png", "icon_crop": [12, 8, 60, 52]},
			{"id": "p_icon", "name": "P Icon", "type": "material", "rarity": "common", "drop": "res://assets/drops/ember_blade.png", "icon": "res://assets/icons/iron_sword.png"},
			{"id": "p_bad", "name": "P Bad", "type": "material", "rarity": "common", "drop": "res://assets/no_such.png", "icon_crop": [12, 8]},
			{"id": "p_crop_only", "name": "P Crop Only", "type": "material", "rarity": "common", "icon": "res://assets/icons/iron_sword.png", "icon_crop": [12, 8, 60, 52]},
			{"id": "p_zero_crop", "name": "P Zero Crop", "type": "material", "rarity": "common", "drop": "res://assets/drops/ember_blade.png", "icon_crop": [12, 8, 0, 60]},
			{"id": "p_off_crop", "name": "P Off Crop", "type": "material", "rarity": "common", "drop": "res://assets/drops/ember_blade.png", "icon_crop": [9000, 9000, 10, 10]},
			{"id": "p_sound", "name": "P Sound", "type": "consumable", "rarity": "common", "icon": "res://assets/icons/potion_hp_small.png", "effect": {"hp": 5}, "sound": "res://assets/audio/sfx/potion.wav"},
			{"id": "p_bad_sound", "name": "P Bad Sound", "type": "consumable", "rarity": "common", "icon": "res://assets/icons/potion_hp_small.png", "effect": {"hp": 5}, "sound": "res://assets/audio/no_such.wav"},
		],
	})
	ItemDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	_check(ItemDB.errors.size() == 7 and ItemDB.ids().size() == 9 and ItemDB.item("p_drop").icon == Art.icon_key("res://assets/drops/ember_blade.png")
		and ItemDB.item("p_crop").icon == Art.icon_key("res://assets/drops/ember_blade.png", Rect2(12, 8, 60, 52)) and ItemDB.item("p_icon").icon == "res://assets/icons/iron_sword.png"
		and ItemDB.item("p_bad").drop == "" and ItemDB.item("p_bad").icon == "" and ItemDB.item("p_crop_only").icon_crop == Rect2()
		and ItemDB.item("p_sound").sound.get("files", []) == ["res://assets/audio/sfx/potion.wav"] and ItemDB.item("p_bad_sound").sound.is_empty()
		and ItemDB.item("p_zero_crop").icon_crop == Rect2() and ItemDB.item("p_zero_crop").icon == Art.icon_key("res://assets/drops/ember_blade.png")
		and str(ItemDB.errors[1]).contains("icon_crop") and str(ItemDB.errors[3]).contains("icon_crop") and str(ItemDB.errors[4]).contains("宽高都 > 0")
		and UiKit.icon(ItemDB.item("p_off_crop").icon) == null and str(ItemDB.errors[5]).contains("裁不出图标"),
		"ITEM ART: a drop picture with no crop gives the whole picture as icon, a written icon is left alone; a picture that is not there, a crop without one, a bad crop (one with no width) and a missing sound file are reported and left out (the crop falling back to the whole picture); a crop that lies entirely outside the picture can give no icon and says so (%d messages)" % ItemDB.errors.size())
	ItemDB._reset()
	ItemDB.ensure_loaded()

	# 地上摆的
	var main := await _spawn_main()
	var room := _room(main)
	var at := room.world.to_local(Vector2(420.0, 520.0))
	var on_ground := GroundItem.place(room.world, room.arena, at, ItemStack.new(blade))
	var plain := GroundItem.place(room.world, room.arena, at + Vector2(90.0, 0.0), ItemStack.new(sword))
	var gold := GroundGold.place(room.world, room.arena, at + Vector2(180.0, 0.0), 25)
	_check(on_ground.picture() == Art.texture(blade.drop) and plain.picture() == UiKit.icon(sword.icon) and gold.picture() == Art.texture("res://assets/drops/gold.png")
		and ShopDB.gold_image() == "res://assets/drops/gold.png", "ITEM ART: on the ground an item with a drop picture shows that picture and one without shows its icon; a pile of gold shows the picture the shop table names")
	await _drop(main)
	ShopDB._reset()
	ShopDB._parse({"gold": {"name": "Gold", "color": "#ffd96a", "max": 200000000, "image": "res://assets/no_such.png", "extra": 1}, "sell_ratio": 0.25, "buyback_max": 24, "shops": []})
	ShopDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	_check(ShopDB.errors.size() == 2 and ShopDB.gold_image() == "", "ITEM ART: a gold picture that cannot be read and an unknown key under gold are reported and the drawn pile is used (%d messages)" % ShopDB.errors.size())
	ShopDB._reset()
	ShopDB.ensure_loaded()

	# 头像和选人界面的背景图
	var title := await _spawn_title()
	var base := JobDB.base_classes()
	var portraits := base.size() == 5
	for i in base.size():
		var pic := title.class_portrait(i)
		portraits = portraits and (pic != null and pic.texture == base[i].portrait and pic.custom_minimum_size == TitleScreen.PORTRAIT_SIZE
			and pic.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED and pic.get_parent().get_child(0) is Label)
	var backdrop := _picture_showing(title, SkinDB.title_bg())
	_check(JobDB.errors.is_empty() and portraits and backdrop != null and backdrop.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_COVERED
		and title.class_portrait(9) == null and Sound.current_music().ends_with("title.ogg"),
		"ITEM ART: the character screen prints each base class's portrait under its name on the class cards, keeps its own music playing, and spreads the skin's backdrop over the screen")
	title.queue_free()
	await _step(1)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JobDB.PATH))
	for c in data["classes"]:
		c.erase("portrait")
	data["classes"][1]["portrait"] = "res://assets/no_such.png"
	JobDB._reset()
	JobDB._loaded = true   # 先标上再解析(和 ensure_loaded 一个顺序): 解析中途的查询不会把真表读回来
	JobDB._parse(data)
	var bad_portrait: bool = JobDB.errors.size() == 1 and JobDB.def("blade_saint").portrait == null
	SkinDB._reset()
	SkinDB._parse({})
	SkinDB._loaded = true
	UiKit.install_skin(get_tree())
	title = await _spawn_title()
	_check(bad_portrait and title.class_portrait(0) == null and _picture_showing(title, "res://assets/atlas/cloister.png") == null,
		"ITEM ART: a portrait that cannot be read is reported and the card is left with its name only; with no backdrop in the skin the screen keeps its dark ground")
	title.queue_free()
	await _step(1)
	JobDB._reset()
	JobDB.ensure_loaded()
	SkinDB._reset()
	SkinDB.ensure_loaded()
	UiKit.install_skin(get_tree())
	Sound.reset()

## 一段画面(配置里的 visual 读进来之后的样子)是不是一张 2 倍的图、写的是 scale 0.5(横竖都是); 没有图 / 写的不是 0.5 = false
func _half(v: Dictionary) -> bool:
	if v.get("kind", "") != "image":
		return false
	var s: Variant = v.get("scale", 1.0)
	if s is Vector2:
		return absf(s.x - 0.5) <= 0.001 and absf(s.y - 0.5) <= 0.001
	return absf(float(s) - 0.5) <= 0.001

## 一段画面(读进来之后的样子)的图在盘上多大; 没有图 / 读不出来是 (0, 0)
func _file_size(v: Dictionary) -> Vector2:
	var t: Texture2D = Art.texture(str(v.get("path", ""))) if v.get("kind", "") == "image" else null
	return t.get_size() if t != null else Vector2.ZERO

## 七域新美术。正式配置的索引都要能从图集里取到；不认识的地牢和怪物保持原样。
func _test_realm_art() -> void:
	var town := TownDB.start_town()
	var places := 0
	for place in town.places:
		if RealmArt.crop(RealmArt.find("town", place.id)) != null:
			places += 1
	_check(RealmArt.world() != null and places == 9, "ATLAS: world and nine town backdrops")
	var cards := {}
	var stages := {}
	var foes := true
	for a: GameData.AreaDef in WorldDB.areas():
		for kind in ["normal", "boss"]:
			var art := RealmArt.room(a.id, kind)
			var texture := RealmArt.crop(art)
			if texture != null and art.wall > 0 and art.wall < texture.get_height():
				stages[[texture.atlas.resource_path, texture.region]] = true
		for d: GameData.DungeonDef in a.dungeons:
			var tex := RealmArt.crop(RealmArt.find("cards", d.id))
			if tex != null:
				cards[tex.region] = true
			for mob in d.monsters + d.elites + d.boss_minions:
				var entry := RealmArt.enemy(a.id, mob.id)
				foes = foes and (RealmArt.crop(entry) != null or (entry.is_empty() and not MonsterDB.monster(mob.id).picture.is_empty()))
			var boss := RealmArt.enemy(a.id, d.boss)
			foes = foes and (RealmArt.crop(boss) != null or (boss.is_empty() and not MonsterDB.monster(d.boss).picture.is_empty()))
	_check(stages.size() == 14 and cards.size() == 56, "ATLAS: seven normal and seven boss backdrops plus 56 different thumbnails")
	_check(foes and not RealmArt.enemy("sylvana", "web_weaver").is_empty(), "ATLAS: enemies and boss minions all have regional art or their individual illustrations")
	_check(RealmArt.room("unknown", "normal").is_empty() and RealmArt.enemy("unknown", "slime").is_empty()
		and RealmArt.crop({"sheet":"cards", "rect":[-2,0,40,40]}) == null, "ATLAS: missing regions and invalid crops fall back")
	var main := await _spawn()
	var player := _game(main).player
	var ok := true
	for id in ["archer", "steamwright", "sorceress", "warrioress", "swordsman"]:
		player.set_base_class(id)
		ok = ok and player._still != null and player._still.visible and not player.visual.visible and is_equal_approx(player._still.texture.get_height() * player._still.scale.y, GameData.CHAR_TALL)
	player._show_still({})
	_check(ok and player.visual.visible and not player._still.visible, "ATLAS: five class illustrations at a fixed height and a clean switch back to the original body")
	await _drop(main)

## 地牢单独换场、静态摆件、镜头边界。检查真实配置和运行时，不改变原始镇表。
func _test_cloister_art() -> void:
	var start := RealmArt.room("zephyr", "start", "echo_gorge")
	var boss := RealmArt.room("zephyr", "boss", "echo_gorge")
	var other := RealmArt.room("zephyr", "boss", "chainway")
	_check(start.get("sheet") == "ravine" and RealmArt.crop(start) != null and not start.has("name")
		and other.get("sheet") == "b2" and not other.has("panorama"), "CLOISTER: the bridge is exclusive to Echo Gorge, leaving other dungeons alone")
	_check(boss.get("sheet") == "cloister" and boss.get("name") == "Bell Cloister" and boss.get("panorama", false)
		and RealmArt.crop(boss) != null and RealmArt.sheet(boss.get("pavement", "")) != null, "CLOISTER: one named hall and an independent stone floor")
	var materials: Array = boss.get("blocks", []).duplicate()
	materials.append(boss.get("breakables", {}).get("barrel", ""))
	var all_exist := materials.size() == 3
	for key in materials:
		all_exist = all_exist and RealmArt.crop(RealmArt.find("props", key)) != null
	_check(all_exist, "CLOISTER: the railing, broken bell and cask use valid atlas regions")
	var roof := Rect2(418, 22, 810, 340)
	var high := RealmArt.overhead_source(roof, CameraRig.TOP_BLEED)
	var low := RealmArt.overhead_source(roof, CameraRig.TOP_BLEED * 0.5)
	_check(not RealmArt.overhead_source(roof, -1.0).has_area() and low.position == roof.position and high.position == roof.position
		and high.size.x == roof.size.x and high.size.y > 100 and high.size.y < roof.size.y * 0.5 and is_equal_approx(high.size.y, low.size.y * 2),
		"CLOISTER: extend the ceiling from a stable band inside the wall without reaching paving or adjacent art")
	var frame := Rect2(-96, -336, 3840, 1440)
	var first := RealmArt.panorama_span(frame, Rect2(-96, -336, 1280, 720))
	var mid := RealmArt.panorama_span(frame, Rect2(1184, -336, 1280, 720))
	var last := RealmArt.panorama_span(frame, Rect2(2464, -336, 1280, 720))
	var whole := RealmArt.panorama_span(frame, Rect2(-200, 0, 4100, 1500))
	_check(first.x == -96 and first.y > 1280 and first.y < 1600 and is_equal_approx(last.x + last.y, frame.end.x)
		and is_equal_approx(mid.x + mid.y * 0.5, frame.get_center().x) and whole == Vector2(-96, 3840),
		"CLOISTER: single panorama covers both edges and stays centered when zooming out")
	var stable := true
	for width in [900.0, 1280.0, 1900.0, 3200.0]:
		for x in range(-96, 3744, 211):
			var screen := Rect2(x, -336, width, 720)
			var span := RealmArt.panorama_span(frame, screen)
			var shown := frame.intersection(screen)
			stable = stable and span.x <= shown.position.x + 0.01 and span.x + span.y >= shown.end.x - 0.01
	_check(stable, "CLOISTER: the wall covers the visible slice across camera speeds and zoom levels")
	var centered := true
	for size in [Vector2(1280, 384), Vector2(3840, 1104), Vector2(1280, 1824)]:
		var ground := Rect2(Vector2(-96, 0), size)
		var tile := RealmArt.paving_rect(Vector2(2172, 724), ground)
		centered = centered and tile.get_center().is_equal_approx(ground.get_center()) and is_equal_approx(tile.size.x / tile.size.y, 3.0)
		centered = centered and tile.size.x >= size.x * 0.666 and tile.size.y >= size.y * 0.666
	_check(centered, "CLOISTER: the compass stays centered, undistorted and unique in wide and tall rooms")
	var town := TownDB.start_town()
	var plaza := town.place_at(Vector2i.ZERO)
	var cart: Dictionary = plaza.props[1].get("visual", {})
	var dressed := RealmArt.furnish(cart)
	var pond := RealmArt.furnish(plaza.blocks[0].get("visual", {}))
	var forge := RealmArt.furnish(town.place_at(Vector2i(-1, 0)).props[2].get("visual", {}))
	_check(RealmArt.find("town", plaza.id).get("sheet") == "plaza" and dressed.get("region") == Rect2(576, 59, 414, 407)
		and pond.get("region") == Rect2(34, 49, 474, 406) and forge.get("region") == Rect2(1078, 77, 400, 382)
		and dressed.get("path") == "res://assets/atlas/keepsakes.png" and dressed.get("scale") == Vector2(0.72, 0.72)
		and not cart.has("region") and _half(cart), "CLOISTER: town highlights load from the new atlas without touching the base definitions")
	var custom := cart.duplicate()
	custom.region = Rect2(21, 20, 4, 5)
	var foreign := cart.duplicate()
	foreign.path = "res://assets/props/other/stall_gold.png"
	_check(RealmArt.furnish(custom) == custom and RealmArt.furnish(foreign) == foreign and RealmArt.furnish({}).is_empty(),
		"CLOISTER: custom crops and unrelated assets keep their art")
	var main := await _spawn()
	var map := _game(main).place as PlaceMap
	var real_art := 0
	var separated := true
	for street: Place in map.places:
		for item in street.world.get_children():
			if item is Obstacle and item.visual.get("path") == "res://assets/atlas/keepsakes.png":
				real_art += 1
			if item is Prop and item.kind == Prop.Kind.NPC:
				separated = separated and absf(item.position.x - street.def.spawn.x) >= 145.0
	_check(real_art == 4 and separated, "CLOISTER: fountain, two flower carts and anvil are in the scene and NPCs leave a clear spawn")
	await _drop(main)

## 从实际配置和攻击信号检查生成器烘焙的特效：出手、命中、飞行三个时机保持独立。
func _test_arclight() -> void:
	var errors := []
	var missing := FxDB.resolve("@missing", "probe", _collect(errors))
	_check(missing.is_empty() and errors.size() == 1 and str(errors[0]).contains("@missing"), "ARC: unknown names report an error")
	var sheets := {}
	var once := true
	for key: String in FxDB.ids():
		var spec := FxDB.effect(key)
		if not str(spec.get("path", "")).contains("/arclight/"):
			continue
		sheets[spec.path] = true
		once = once and Art.is_one_shot(spec) and Art.length(spec) > 0.12 and Art.length(spec) < 0.4 and spec.frames >= 8
	_check(once and sheets.size() == 39 and FxDB.errors.is_empty(), "ARC: thirty-nine non-looping atlases across release, impact and defeat")
	_check(FxDB.effect("hit").path.ends_with("impact.png") and FxDB.effect("crit").path.ends_with("critical.png")
		and FxDB.effect("hit").frame.x < FxDB.effect("crit").frame.x, "ARC: distinct quick and critical impacts")
	var wanted := {"archer": "string", "warrioress": "cut", "sorceress": "crescent", "steamwright": "muzzle"}
	for id: String in wanted:
		var style := SkillDB.style(id)
		var armed := style.ground[0].fx == FxDB.effect(wanted[id]) and not style.air.fx.is_empty() and not style.dash.fx.is_empty()
		for part in style.ground:
			armed = armed and not part.fx.is_empty() and part.fx.facing
		_check(armed, "ARC: basic sequence, air and dash for " + id)
	_check(SkillDB.basic_steps()[0].fx == FxDB.effect("edge") and SkillDB.style("archer").charged.fx == FxDB.effect("draw")
		and SkillDB.style("warrioress").finisher.fx == FxDB.effect("lift") and SkillDB.style("steamwright").heavy.fx == FxDB.effect("punch"),
		"ARC: sword, charged arrow, launcher and piston have their own release")
	var skills := {"flying_blade": "draw", "flame_slash": "fire_arc", "steam_bolt": "cannon", "fire_ball": "sigil", "rising_slash": "rise"}
	var ready := SkillDB.errors.is_empty()
	for id: String in skills:
		ready = ready and SkillDB.attack(SkillDB.skill(id), 1).fx == FxDB.effect(skills[id])
	_check(ready, "ARC: all five starting skills use release effects")
	var blade := SkillDB.attack(SkillDB.skill("flying_blade"), 1)
	_check(blade.fx_hit == FxDB.effect("pierce") and blade.visual.get("loop", false) and str(blade.visual.path).ends_with("gale.png"),
		"ARC: the moving crescent loops with the actual projectile and has a separate hit")
	var fire := SkillDB.attack(SkillDB.skill("fire_ball"), 1)
	var captured := true
	for spec: Dictionary in [fire.visual, fire.fx_hit]:
		var scene: Node = load(spec.path).instantiate()
		var src := scene.get_node_or_null("HazeSource") as BackBufferCopy
		var haze := scene.get_node_or_null("Haze") as MeshInstance2D
		captured = captured and src != null and haze != null and src.get_index() < haze.get_index() and src.copy_mode == BackBufferCopy.COPY_MODE_RECT
		if captured:
			var half := (haze.mesh as QuadMesh).size * 0.5
			captured = src.rect.encloses(Rect2(haze.position - half, half * 2).grow(16))
		scene.free()
	_check(captured, "ARC: fireball and explosion sample their own layer including the displacement margin")
	var main := await _spawn_main()
	var p := _player(main)
	_pacify(main)
	var seg := SkillDB.attack(SkillDB.skill("flame_slash"), 1)
	var side_ok := true
	for side: int in [1, -1]:
		await _clear_fx(main)
		p.facing = side
		p.height = 72.0
		p.fx_released.emit(p, seg)
		p.attack_active.emit(p, Hitbox.new(p, seg))
		side_ok = side_ok and _fx_specs(main) == [seg.fx] and _fx_count(main, SlashFx) == 0
		if side_ok:
			var sprite := _art_fx(main)[0].get_child(0) as AnimatedSprite2D
			side_ok = sprite != null and sprite.flip_h == (side < 0) and sprite.position.x * side > 0 and sprite.global_position.is_equal_approx(
				p.global_position + Vector2(side * seg.fx.offset.x, seg.fx.offset.y - p.height))
	_check(side_ok, "ARC: a miss only draws one oriented, height-adjusted swing on either side")
	p.height = 0.0
	await _step(55)
	_check(_art_fx(main).is_empty(), "ARC: one-shot effects finish without a leftover sprite")
	await _clear_fx(main)
	p.attack_active.emit(p, Hitbox.new(p, SkillDB.attack(SkillDB.skill("ice_blades"), 1)))
	_check(_fx_count(main, SlashFx) == 0, "ARC: a hand-authored strike does not also spawn a placeholder slash")
	var slime := _spawn_monster(main, "slime", Vector2(720, 464))
	var box := Hitbox.new(p, blade)
	var battle: BattleSpace = main.get_node("Battle")
	var dev := Game.dev_mode
	Game.dev_mode = false
	battle.hit_landed.emit(p, slime, box, 21)
	Game.dev_mode = dev
	var digit := _floating_node(main, "-21")
	var spot := box.hit_point(slime) - Vector2(0, 18)
	_check(_fx_specs(main) == [blade.fx_hit] and _fx_spots(main) == [spot] and digit != null and digit.z_index > 0 and digit.position.y < spot.y - 60
		and not _floating(main, "L%d" % slime.arena.lane_of(slime.global_position.y)), "ARC: impact at contact, damage above it and debug lane hidden")
	await _drop(main)
