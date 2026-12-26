extends "res://tests/harness.gd"
## 测试的主题之一: Spine 骨架 / 一张图当怪物的画面。
## 共用的辅助函数在 tests/harness.gd(这个文件继承它); 新加的测试写在这里, 再到 tests/run_tests.gd 的 SUITE 里登记。

# ---------------------------------------------------------------- Spine 骨骼动画(任务 53)
## 校验的测试收报错用(Art.parse_body 的 fail)
var _spine_errs: PackedStringArray = []

## 人物 / 怪物的画面换成 Spine 骨架: 配置的校验(怪物表 / 职业表 / 装备的 spine)、规则(适配层 EntityAnim: 状态机对到动作上、攻速、顿帧、冰冻、
## 朝向、倒地、包围盒、换武器、转职换骨架、事件放音效)。需要 Spine 的运行库(项目里没装时这些跳过, 见 Art.spine_available);
## 真的配置里没有写 Spine(占位精灵图照旧), 这里临时把人物 / 怪换成 tools/gen_placeholder_spine.py 生成的两份占位骨架, 用完读回真的
const SPINE_HERO := "res://assets/spine/hero/hero.spine-json"

const SPINE_SLIME := "res://assets/spine/slime/slime.spine-json"

## 任务 65 的 32 种怪: 怪物表里写了 picture(一张图当画面)的就是这一些——希尔瓦娜的八个地牢每个四种(两种普通怪 + 精英 + 头目)
const PICTURE_KINDS := ["spore_moth", "sporeling", "snare_vine", "strangler", "pollen_wisp", "petal_assassin", "bloom_maw", "crimson_jaw",
	"orchid_drake", "wind_hawk", "canopy_ape", "longcry", "blast_beetle", "web_weaver", "scythe_mantis", "steelrender",
	"crystal_mite", "crystal_scorpion", "root_lurker", "prism_sting", "marsh_toad", "lily_snake", "lake_wraith", "sunken_song",
	"glow_beetle", "myconid", "root_guard", "coilroot", "mud_eel", "mud_sludge", "marsh_croc", "mud_king"]

## 五个新战斗角色沿用的判定底图。游戏画面由区域图集单独配置。
const SYL_PICTURES := {"spindle_cap": "sporeling", "needle_wasp": "steelrender", "briar_maw": "strangler", "bark_cantor": "root_guard", "bog_mauler": "mud_king"}
## 希尔瓦娜的八个地牢(大陆设定里第一个大陆; 上面那 32 种各在一个里出)
const SYLVANA := ["forest_trail", "bloomway", "elder_canopy", "thunder_ruins", "crystal_roots", "still_lake", "root_labyrinth", "poison_marsh"]

var _pic_errs: PackedStringArray = []

## 一份骨架的配置(Art.parse_body 整理过的): extra 并进 spine 那一块, 不该有报错
func _spine_body(path: String, extra: Dictionary = {}) -> Dictionary:
	var raw := {"file": path}
	raw.merge(extra)
	var errs: PackedStringArray = []
	var spec := Art.parse_body(raw, "spine", func(msg: String) -> void: errs.append(msg), [], AudioDB.has_sound)
	_check(not spec.is_empty() and errs.is_empty(), "SPINE: the generated skeleton %s parses into a body  %s" % [path.get_file(), str(errs)])
	return spec

## 现在这个实体的骨架上, 槽位 slot 挂的是哪张图(没挂是 <none>)
func _spine_attachment(e: Entity, slot: String) -> String:
	if not e.anim.is_spine():
		return "<not spine>"
	var pose = e._spine._skeleton().call("find_slot", slot).call("get_pose")
	var a = pose.call("get_attachment")
	return str(a.call("get_attachment_name")) if a != null else "<none>"

func _spine_skin(e: Entity) -> String:
	var skin = e._spine._skeleton().call("get_skin")
	return str(skin.call("get_name")) if skin != null else "<none>"

## 往 user://tests_spine/ 里写一份最小的骨架(一根骨头、一块图、每个动作一帧), 给校验的测试用:
## anims = 有哪几个动作, events = 声明的事件名, version = Spine 的版本(运行库只认同一个 4.3), atlas = 写不写图集。返回骨架文件的绝对路径
func _write_skeleton(name: String, anims: Array, events: Array = [], version := "4.3.00", atlas := true) -> String:
	var dir := "user://tests_spine"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var frames := {}
	for a in anims:
		frames[a] = {"bones": {"body": {"rotate": [{"time": 0.5, "value": 10.0}]}}}
	var declared := {}
	for e in events:
		declared[e] = {}
	var data := {
		"skeleton": {"hash": "", "spine": version, "x": -2.0, "y": 0.0, "width": 4.0, "height": 4.0, "images": "./", "audio": "./", "fps": 30},
		"bones": [{"name": "root", "length": 4.0}, {"name": "body", "parent": "root", "y": 2.0}],
		"slots": [{"name": "body", "bone": "body", "attachment": "body"}],
		"skins": [{"name": "default", "attachments": {"body": {"body": {"x": 0.0, "y": 0.0, "width": 4.0, "height": 4.0}}}}],
		"events": declared,
		"animations": frames,
	}
	var base := "%s/%s" % [dir, name]
	var f := FileAccess.open(base + ".spine-json", FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	if atlas:
		var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		img.save_png(ProjectSettings.globalize_path(base + ".png"))
		f = FileAccess.open(base + ".atlas", FileAccess.WRITE)
		f.store_string("%s.png\nsize: 4,4\nformat: RGBA8888\nfilter: Linear,Linear\nrepeat: none\nbody\n  bounds: 0,0,4,4\n" % name)
		f.close()
	return ProjectSettings.globalize_path(base + ".spine-json")

## 改一份 _write_skeleton 写出来的骨架 JSON(bend 拿到整份, 随便改), 给"写坏了"的测试用。返回骨架文件的绝对路径
func _bend_skeleton(name: String, bend: Callable) -> String:
	var base := "user://tests_spine/" + name
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(base + ".spine-json"))
	bend.call(data)
	var f := FileAccess.open(base + ".spine-json", FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	return ProjectSettings.globalize_path(base + ".spine-json")

## 把职业表重读一遍: class_id 这一档写上 spine(erase = true = 全都不写), 再让技能表对着它把人物的动作查一遍。用完 _real_jobs() 读回真的
func _use_class_spine(spine: Variant, class_id := "swordsman", erase := false) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JobDB.PATH))
	for c in data["classes"]:
		c.erase("spine")
		if c["id"] == class_id and not erase:
			c["spine"] = spine
	JobDB._reset()
	JobDB._loaded = true   # 先标上再解析(和 ensure_loaded 一个顺序): 解析中途的查询不会把真表读回来
	JobDB._parse(data)
	SkillDB._reset()
	SkillDB.ensure_loaded()

func _real_jobs() -> void:
	JobDB._reset()
	JobDB.ensure_loaded()
	SkillDB._reset()
	SkillDB.ensure_loaded()

## 怪物表重读一遍: id 这一行的 spine 换成 spine(不写 spine = 全都不写); add = 追加一种怪(抄史莱姆那一行, 改 id / 名字, 并上 extra)。
## 用完 _real_monsters() 读回真的
func _use_monster_spine(id: String, spine: Variant, add: Dictionary = {}) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	for m in data["monsters"]:
		m.erase("spine")
		if m["id"] == id and spine != null:
			m["spine"] = spine
	if not add.is_empty():
		var row: Dictionary = (data["monsters"][0] as Dictionary).duplicate(true)
		row["id"] = add["id"]
		row["name"] = add.get("name", "Spine Slime")
		if add.has("spine"):
			row["spine"] = add["spine"]
		if add.get("no_scene", false):
			row.erase("scene")
		if add.has("scene"):
			row["scene"] = add["scene"]
		if add.has("ally"):
			row["ally"] = add["ally"]
		if add.has("extra"):
			row.merge(add["extra"], true)   # 别的字段并上去(比如一招技能)
		data["monsters"].append(row)
	MonsterDB._reset()
	MonsterDB._loaded = true
	MonsterDB._parse(data)

## 生成一个能把人打倒的判定(挑飞 + 击倒), 测试里直接 take_hit 用
func _spine_launch() -> AttackDef:
	var a := AttackDef.new()
	a.damage = 5
	a.launch = 900.0
	a.down = 0.8
	a.stun = 0.3
	return a

func _test_spine_config() -> void:
	MonsterDB.ensure_loaded()
	JobDB.ensure_loaded()
	SkillDB.ensure_loaded()
	ItemDB.ensure_loaded()
	var fail := func(msg: String) -> void: _spine_errs.append(msg)
	if not Art.spine_available():
		# 没装运行库: 写了 Spine 的报一条、当没写, 游戏照跑(任务 44 的老规矩)
		_spine_errs = []
		var spec := Art.parse_body({"file": SPINE_HERO}, "x 的 spine", fail, [], AudioDB.has_sound)
		_check(spec.is_empty() and _spine_errs.size() == 1 and (_spine_errs[0] as String).contains("没装 Spine 的运行库") and (_spine_errs[0] as String).contains("install_spine"),
			"SPINE CONFIG: without the runtime a spine block is reported (with how to install it) and counts as not written")
		_use_class_spine({"file": SPINE_HERO})
		_use_monster_spine("slime", {"file": SPINE_SLIME})
		_check(JobDB.def("swordsman").spine.is_empty() and JobDB.body("blade_saint").is_empty() and _reports(JobDB.errors, "没装 Spine 的运行库") and SkillDB.errors.is_empty()
			and MonsterDB.monster("slime").spine.is_empty() and _reports(MonsterDB.errors, "没装 Spine 的运行库") and MonsterDB.monster("slime").scene == "res://scenes/slime.tscn",
			"SPINE CONFIG: without the runtime a class / monster with a spine block keeps its sprite (the monster keeps its scene) and the error is recorded once")
		_real_jobs()
		_real_monsters()
		var main := await _spawn_main()
		var player := _player(main)
		var slime := MonsterDB.spawn("slime")
		_check(not player.anim.is_spine() and player.anim is SpriteAnim and player.anim.sprite == player.get_node("Visual/Anim") and slime.anim == null,
			"SPINE CONFIG: without the runtime the player is a plain SpriteAnim wrapping the scene's sprite")
		slime.free()
		await _drop(main)
		return

	# --- Art.parse_body: 一份骨架的配置
	var hero := _spine_body(SPINE_HERO)
	_check(hero.data != null and hero.anims.is_empty() and hero.loop == Art.LOOP_ACTIONS and hero.sounds == ["swing"] and hero.scale == Vector2.ONE
		and hero.offset == Vector2.ZERO and not hero.flip and not hero.has("bounds") and str(hero.kind) == "spine_body" and str(hero.atlas) == SPINE_HERO.get_basename() + ".atlas",
		"SPINE CONFIG: the generated hero parses - loop defaults to idle / move / jump / fall / dash, the atlas defaults to the same-named .atlas, sfx:swing is a known sound")
	_check(Art.spine_data(SPINE_HERO) == hero.data and Art.spine_data(SPINE_HERO, SPINE_HERO.get_basename() + ".atlas") == hero.data,
		"SPINE CONFIG: the skeleton data is cached - the same resource for the whole game, with or without the atlas spelled out")
	_spine_errs = []
	var atlas_path := SPINE_HERO.get_basename() + ".atlas"
	var with_atlas := Art.parse_body({"file": SPINE_HERO, "atlas": atlas_path}, "x", fail, [], AudioDB.has_sound)
	_check(not with_atlas.is_empty() and _spine_errs.is_empty() and str(with_atlas.atlas) == atlas_path, "SPINE CONFIG: an atlas path may be spelled out")
	_spine_errs = []
	var b := Art.parse_body({"file": SPINE_HERO, "atlas": "res://assets/spine/hero/nope.atlas"}, "x", fail, [], AudioDB.has_sound)
	_check(b.is_empty() and _spine_errs.size() == 1 and (_spine_errs[0] as String).contains("骨架读不出来"), "SPINE CONFIG: an atlas that does not exist - the skeleton cannot be read, one error")
	_spine_errs = []
	b = Art.parse_body({"file": SPINE_HERO, "atlas": 5}, "x", fail, [], AudioDB.has_sound)
	_check(not b.is_empty() and _spine_errs.size() == 1 and (_spine_errs[0] as String).contains("atlas 要是一段路径") and str(b.atlas) == atlas_path,
		"SPINE CONFIG: an atlas that is not a string is reported and the same-named one is used")
	_spine_errs = []
	b = Art.parse_body({"file": "res://assets/spine/hero/nope.spine-json"}, "x", fail, [], AudioDB.has_sound)
	_check(b.is_empty() and _spine_errs.size() == 1 and (_spine_errs[0] as String).contains("file 要是一段存在的路径"), "SPINE CONFIG: a skeleton file that does not exist is reported")
	_spine_errs = []
	b = Art.parse_body({"file": 5}, "x", fail, [], AudioDB.has_sound)
	_check(b.is_empty() and _spine_errs.size() == 1, "SPINE CONFIG: a file that is not a string is reported")
	_spine_errs = []
	b = Art.parse_body({"file": "res://icon.svg"}, "x", fail, [], AudioDB.has_sound)
	_check(b.is_empty() and _spine_errs.size() == 1 and (_spine_errs[0] as String).contains("读不出"), "SPINE CONFIG: a file that is neither Spine data nor a .tres skeleton resource is reported")
	_spine_errs = []
	b = Art.parse_body("hero", "x", fail, [], AudioDB.has_sound)
	_check(b.is_empty() and _spine_errs.size() == 1 and (_spine_errs[0] as String).contains("要是一个对象"), "SPINE CONFIG: a spine block that is not an object is reported")
	_spine_errs = []
	b = Art.parse_body({"file": SPINE_HERO, "nope": 1}, "x", fail, [], AudioDB.has_sound)
	_check(not b.is_empty() and _spine_errs.size() == 1 and (_spine_errs[0] as String).contains("不认识的字段 'nope'"), "SPINE CONFIG: an unknown key is reported, the rest is kept")
	_spine_errs = []
	b = Art.parse_body({"file": SPINE_HERO}, "x", fail, [], AudioDB.has_sound)
	_check(not b.is_empty() and _spine_errs.is_empty(), "SPINE CONFIG: no required actions - nothing to check")
	_spine_errs = []
	b = Art.parse_body({"file": SPINE_HERO}, "x", fail, ["idle", "nope", "attack_9"], AudioDB.has_sound)
	_check(b.is_empty() and _spine_errs.size() == 1 and (_spine_errs[0] as String).contains("nope") and (_spine_errs[0] as String).contains("attack_9") and not (_spine_errs[0] as String).contains("idle"),
		"SPINE CONFIG: actions the skeleton lacks are all listed in one error and the block counts as not written")
	_spine_errs = []
	b = Art.parse_body({"file": SPINE_HERO, "anims": {"hurt": "hit", "dead": "dead"}}, "x", fail, ["hurt"], AudioDB.has_sound)
	_check(not b.is_empty() and _spine_errs.size() == 1 and (_spine_errs[0] as String).contains("'hurt'") and (_spine_errs[0] as String).contains("'hit'") and b.anims == {"dead": "dead"},
		"SPINE CONFIG: a mapping that leads nowhere is reported by both names and left out - the action then means the animation of the same name")
	_spine_errs = []
	b = Art.parse_body({"file": SPINE_HERO, "anims": {"hurt": "attack_2", "dead": "nope"}}, "x", fail, ["hurt"], AudioDB.has_sound)
	_check(not b.is_empty() and _spine_errs.size() == 1 and (_spine_errs[0] as String).contains("dead") and b.anims == {"hurt": "attack_2"} and Art.body_has(b, "hurt") and Art.body_has(b, "idle") and not Art.body_has({"data": b.data}, "hit"),
		"SPINE CONFIG: anims maps game actions onto the skeleton's animations; an entry that leads nowhere is reported and left out")
	_spine_errs = []
	b = Art.parse_body({"file": SPINE_HERO, "anims": "idle"}, "x", fail, [], AudioDB.has_sound)
	_check(not b.is_empty() and _spine_errs.size() == 1 and b.anims.is_empty(), "SPINE CONFIG: anims that is not an object is reported and counts as not written")
	_spine_errs = []
	b = Art.parse_body({"file": SPINE_HERO, "anims": {"hurt": 5}}, "x", fail, [], AudioDB.has_sound)
	_check(not b.is_empty() and _spine_errs.size() == 1 and b.anims.is_empty(), "SPINE CONFIG: an anims entry whose target is not a string is reported and left out")
	_spine_errs = []
	b = Art.parse_body({"file": SPINE_HERO, "loop": "idle"}, "x", fail, [], AudioDB.has_sound)
	_check(not b.is_empty() and _spine_errs.size() == 1 and b.loop == Art.LOOP_ACTIONS, "SPINE CONFIG: loop that is not an array is reported and the default five are used")
	_spine_errs = []
	b = Art.parse_body({"file": SPINE_HERO, "loop": ["idle", 5]}, "x", fail, [], AudioDB.has_sound)
	_check(not b.is_empty() and _spine_errs.size() == 1 and b.loop == ["idle"], "SPINE CONFIG: a loop entry that is not a name is reported and skipped")
	_spine_errs = []
	b = Art.parse_body({"file": SPINE_HERO, "bounds": [1, 2, 0, 5]}, "x", fail, [], AudioDB.has_sound)
	_check(not b.is_empty() and _spine_errs.size() == 1 and not b.has("bounds"), "SPINE CONFIG: bounds with a zero width is reported and counts as not written")
	_spine_errs = []
	b = Art.parse_body({"file": SPINE_HERO, "bounds": [1, 2, 3]}, "x", fail, [], AudioDB.has_sound)
	_check(not b.is_empty() and _spine_errs.size() == 1 and not b.has("bounds"), "SPINE CONFIG: bounds with three numbers is reported and counts as not written")
	_spine_errs = []
	b = Art.parse_body({"file": SPINE_HERO, "bounds": [-66, -219, 132, 219], "scale": 0.5, "offset": [3, 4], "flip": true}, "x", fail, [], AudioDB.has_sound)
	_check(not b.is_empty() and _spine_errs.is_empty() and b.bounds == Rect2(-66, -219, 132, 219) and b.scale == Vector2(0.5, 0.5) and b.offset == Vector2(3, 4) and b.flip,
		"SPINE CONFIG: bounds / scale / offset / flip are read in")
	_spine_errs = []
	b = Art.parse_body({"file": SPINE_HERO, "scale": 0}, "x", fail, [], AudioDB.has_sound)
	_check(not b.is_empty() and _spine_errs.size() == 1 and b.scale == Vector2.ONE, "SPINE CONFIG: a scale of zero is reported and left at 1")
	_spine_errs = []
	b = Art.parse_body({"file": SPINE_HERO}, "x", fail, [], func(_id: String) -> bool: return false)
	_check(not b.is_empty() and _spine_errs.size() == 1 and (_spine_errs[0] as String).contains("sfx:swing") and (_spine_errs[0] as String).contains("'swing'") and b.sounds.is_empty(),
		"SPINE CONFIG: an sfx event whose sound is not in audio.json is reported - the skeleton is kept, that one event stays silent  %s" % str(_spine_errs))
	var slime_body := _spine_body(SPINE_SLIME)
	_check(slime_body.sounds == ["hit"] and slime_body.data != hero.data, "SPINE CONFIG: the generated slime parses too - its sfx:hit event is a known sound")

	# --- 自己写的骨架(不在 res:// 下): 版本不对的读不出来; 图集缺了读不出来; 动作少的就是少
	var dir := ProjectSettings.globalize_path("user://tests_spine")
	DirAccess.make_dir_recursive_absolute(dir)
	var small := _write_skeleton("small", ["idle", "move", "hurt", "dead", "down", "get_up"], ["sfx:nope"])
	_spine_errs = []
	b = Art.parse_body({"file": small}, "x", fail, ["idle", "get_up"], AudioDB.has_sound)
	_check(not b.is_empty() and _spine_errs.size() == 1 and (_spine_errs[0] as String).contains("sfx:nope") and b.loop == Art.LOOP_ACTIONS and not Art.body_has(b, "attack"),
		"SPINE CONFIG: a hand-written skeleton outside res:// loads (its atlas page read from the file) - an unknown sfx event is reported, actions it lacks are simply absent")
	_spine_errs = []
	b = Art.parse_body({"file": _write_skeleton("noattack2", ["idle", "move", "hurt", "dead", "down", "get_up"])}, "x", fail, ["idle", "move", "attack"], AudioDB.has_sound)
	_check(b.is_empty() and _spine_errs.size() == 1 and (_spine_errs[0] as String).contains("attack"), "SPINE CONFIG: a skeleton without an action the block requires is reported and dropped")
	# 别的 Spine 版本导出的数据运行库读不出来(会报一条、这一块当没写)。这里不试: 运行库自己往日志里打一行 ERROR, 测试的日志就不干净了
	_spine_errs = []
	b = Art.parse_body({"file": _write_skeleton("noatlas", ["idle"], [], "4.3.00", false)}, "x", fail, [], AudioDB.has_sound)
	_check(b.is_empty() and _spine_errs.size() == 1 and (_spine_errs[0] as String).contains("骨架读不出来"), "SPINE CONFIG: a skeleton whose atlas is missing cannot be read")
	_spine_errs = []
	b = Art.parse_body({"file": "user://tests_spine/nothing.tres"}, "x", fail, [], AudioDB.has_sound)
	_check(b.is_empty() and _spine_errs.size() == 1, "SPINE CONFIG: a .tres that does not exist is reported")
	# --- 手写的 JSON 写错了的两种(运行库遇上它们不报错、直接崩): 自己先看出来、报一条, 不交给运行库
	var regions := Art._atlas_regions(atlas_path)
	_check(regions.size() == 11 and regions.has("sword") and regions.has("head") and not regions.has("hero.png") and Art._atlas_regions("user://tests_spine/nothing.atlas").is_empty(),
		"SPINE CONFIG: the atlas's region names can be read (11 in the hero's; the page's image name is not one of them)")
	var bent := _write_skeleton("bent", ["idle"])
	_bend_skeleton("bent", func(d: Dictionary) -> void: d["animations"]["idle"]["slots"] = {"body": [{"time": 0.5, "name": "x"}]})
	_spine_errs = []
	b = Art.parse_body({"file": bent}, "x", fail, [], AudioDB.has_sound)
	_check(b.is_empty() and _spine_errs.size() == 1 and (_spine_errs[0] as String).contains("动画 'idle' 的 slots 'body' 要是 {时间轴: [帧]}"),
		"SPINE CONFIG: a hand-written skeleton whose slot timeline is a bare list is reported before the runtime sees it - the runtime would crash the whole process  %s" % str(_spine_errs))
	var lost := _write_skeleton("lost", ["idle"])
	_bend_skeleton("lost", func(d: Dictionary) -> void: d["skins"][0]["attachments"]["body"]["body"]["path"] = "nope")
	_spine_errs = []
	b = Art.parse_body({"file": lost}, "x", fail, [], AudioDB.has_sound)
	_check(b.is_empty() and _spine_errs.size() == 1 and (_spine_errs[0] as String).contains("在图集里没有叫 'nope' 的那一块"),
		"SPINE CONFIG: an attachment whose atlas piece does not exist is reported before the runtime sees it - the runtime would crash on the first frame  %s" % str(_spine_errs))
	var other := _write_skeleton("other", ["idle"])
	_bend_skeleton("other", func(d: Dictionary) -> void: d["skins"][0]["attachments"]["body"]["shadow"] = {"type": "boundingbox", "vertexCount": 2, "vertices": [0.0, 0.0, 1.0, 1.0]})
	_check(Art._spine_json_problem(other, other.get_basename() + ".atlas") == "", "SPINE CONFIG: attachments that carry no picture of their own (bounding boxes, linked meshes) are not looked up in the atlas")
	_bend_skeleton("other", func(d: Dictionary) -> void: d["animations"]["idle"]["bones"]["body"]["rotate"] = {"time": 0.5, "value": 10.0})
	_check(Art._spine_json_problem(other, other.get_basename() + ".atlas").contains("时间轴 'rotate' 不是帧的数组"), "SPINE CONFIG: a bone timeline that is an object instead of an array of frames is caught too")

	# --- 任务 44 的那一种 visual(spine: 一段画面): 认导出的骨架 + 图集
	var visual_errs: Array = []
	var v := _art_of({"spine": SPINE_HERO, "anim": "idle"}, visual_errs)
	_check(str(v.kind) == "spine" and str(v.path) == SPINE_HERO and str(v.get("atlas", "")) == "" and v.anim == "idle" and v.loop == true and visual_errs.is_empty(),
		"SPINE CONFIG: a visual can point at an exported skeleton (.spine-json / .skel) - no .tres needed")
	visual_errs = []
	v = _art_of({"spine": SPINE_HERO, "anim": "idle", "atlas": atlas_path, "loop": false}, visual_errs)
	_check(str(v.kind) == "spine" and str(v.atlas) == atlas_path and not v.loop and visual_errs.is_empty(), "SPINE CONFIG: a visual's spine may carry its atlas and loop: false")
	visual_errs = []
	v = _art_of({"spine": SPINE_HERO, "anim": "nope"}, visual_errs)
	_check(v.is_empty() and visual_errs.size() == 1 and (visual_errs[0] as String).contains("nope"), "SPINE CONFIG: a visual whose animation is not in the skeleton is reported")
	visual_errs = []
	v = _art_of({"spine": "res://assets/spine/hero/nope.spine-json", "anim": "idle"}, visual_errs)
	_check(v.is_empty() and visual_errs.size() == 1 and (visual_errs[0] as String).contains("存在的路径"), "SPINE CONFIG: a visual whose skeleton file does not exist is reported")
	visual_errs = []
	v = _art_of({"spine": SPINE_HERO, "anim": "idle", "atlas": 7}, visual_errs)
	_check(not v.is_empty() and visual_errs.size() == 1 and str(v.atlas) == "" and str(Art.KIND_KEYS.spine) == '["spine", "anim", "loop", "atlas"]', "SPINE CONFIG: a visual's atlas must be a string - reported, the same-named one is used")
	var built := Art.build(_art_of({"spine": SPINE_HERO, "anim": "move"}, visual_errs))
	_check(built != null and built.get_class() == "SpineSprite" and built.get("skeleton_data_res") == hero.data and int(built.get("update_mode")) != SpineAnim.UPDATE_MANUAL,
		"SPINE CONFIG: Art.build makes a Spine node for a visual (its own update mode - only the player / monster bodies are stepped by hand)")
	Art.spine_play(built, {"anim": "move", "loop": true})
	_check(str(built.call("get_animation_state").call("get_track", 0).call("get_animation").call("get_name")) == "move", "SPINE CONFIG: spine_play starts the visual's animation")
	built.free()
	var again := Art.build(_art_of({"spine": SPINE_HERO, "anim": "idle"}, visual_errs))
	_check(again != null and again.get("skeleton_data_res") == hero.data, "SPINE CONFIG: Art.build works again after the node was freed - the data resource is shared, not owned by the node")
	again.free()

	# --- 怪物表: 真的配置里没有写 Spine 的怪
	var plain := MonsterDB.errors.is_empty() and JobDB.errors.is_empty() and SkillDB.errors.is_empty() and ItemDB.errors.is_empty()
	for id in MonsterDB.ids():
		plain = plain and MonsterDB.monster(id).spine.is_empty() and (not MonsterDB.monster(id).scene.is_empty() or not MonsterDB.monster(id).picture.is_empty())
	for job in JobDB.classes():
		plain = plain and job.spine.is_empty() and JobDB.body(job.id).is_empty()
	_check(plain, "SPINE CONFIG: the real tables carry no spine blocks yet - every monster has its scene or its picture (task 65), every class its sprite")
	# 写了 Spine 的怪: 场景留着当退路
	_use_monster_spine("slime", {"file": SPINE_SLIME})
	var sdef := MonsterDB.monster("slime")
	_check(MonsterDB.errors.is_empty() and not sdef.spine.is_empty() and sdef.scene == "res://scenes/slime.tscn" and MonsterDB.monster("ogre").spine.is_empty(),
		"SPINE CONFIG: a monster with a spine block keeps its scene as the fallback; other monsters are untouched")
	# 不做场景的怪: 默认路径上没有文件 -> scene 清空, 生成光杆节点
	_use_monster_spine("slime", null, {"id": "spine_slime", "spine": {"file": SPINE_SLIME}, "no_scene": true})
	_check(MonsterDB.errors.is_empty() and MonsterDB.has("spine_slime") and MonsterDB.monster("spine_slime").scene == "" and not MonsterDB.monster("spine_slime").spine.is_empty()
		and MonsterDB.monster("slime").spine.is_empty(), "SPINE CONFIG: a monster with a spine block and no scene file needs no scene - it is spawned as a bare node")
	var bare := MonsterDB.spawn("spine_slime")
	_check(bare != null and not (bare is Summon) and bare.get_node_or_null("Visual") == null, "SPINE CONFIG: a scene-less monster spawns as a bare Monster node (built when it enters the tree)")
	if bare != null:
		bare.free()
	_use_monster_spine("slime", null, {"id": "spine_clone", "spine": {"file": SPINE_HERO}, "no_scene": true, "ally": true})
	_check(MonsterDB.errors.is_empty() and MonsterDB.has("spine_clone"), "SPINE CONFIG: a scene-less summon (ally) is accepted too")
	var ally := MonsterDB.spawn("spine_clone")
	_check(ally != null and ally is Summon, "SPINE CONFIG: a scene-less ally spawns with the Summon script")
	if ally != null:
		ally.free()
	# 写了场景、场景却不存在: 照旧报错(它是退回精灵图用的那一份, 不因为写了 Spine 就不查)
	_use_monster_spine("slime", null, {"id": "spine_gone", "spine": {"file": SPINE_SLIME}, "scene": "res://scenes/nope.tscn"})
	_check(MonsterDB.errors.size() == 1 and _reports(MonsterDB.errors, "场景不存在") and not MonsterDB.monster("spine_gone").spine.is_empty()
		and MonsterDB.monster("spine_gone").scene == "res://scenes/nope.tscn", "SPINE CONFIG: a scene that is written down but missing is still reported next to a valid spine block")
	# 骨架里少了要有的动作: 报一条、这一块当没写
	_use_monster_spine("slime", {"file": _write_skeleton("noattack", ["idle", "move", "hurt", "dead", "down", "get_up"])})
	_check(MonsterDB.errors.size() == 1 and _reports(MonsterDB.errors, "怪物 'slime' 的 spine: 骨架里没有这些动画") and _reports(MonsterDB.errors, "attack")
		and MonsterDB.monster("slime").spine.is_empty() and MonsterDB.monster("slime").scene == "res://scenes/slime.tscn",
		"SPINE CONFIG: a monster skeleton without the attack's animation is reported - the monster falls back to its scene")
	# 招的动作不在骨架里: 一样报(和精灵图的场景一个要求)
	var noskill := _write_skeleton("noskill", ["idle", "move", "hurt", "dead", "down", "get_up", "attack"])
	_use_monster_spine("slime", null, {"id": "spine_caster", "spine": {"file": noskill}, "no_scene": true, "extra": {"skills": [{"name": "Probe Bolt", "anim": "cast", "duration": 0.5, "cooldown": 3.0,
		"hits": [{"from": 0.2, "to": 0.3, "box": [5, 0, 126, 71], "damage": 5}]}]}})
	_check(MonsterDB.errors.size() == 2 and _reports(MonsterDB.errors, "怪物 'spine_caster' 的 spine: 骨架里没有这些动画") and _reports(MonsterDB.errors, "cast")
		and MonsterDB.monster("spine_caster").spine.is_empty() and _reports(MonsterDB.errors, "场景不存在"),
		"SPINE CONFIG: a move's animation missing from the skeleton is reported like the basic attack's (and with the block dropped, a scene-less monster has nothing left to show)  %s" % str(MonsterDB.errors))
	# 骨架里的事件对不上音效: 报一条, 骨架照收
	_use_monster_spine("slime", {"file": _write_skeleton("badsfx", ["idle", "move", "hurt", "dead", "down", "get_up", "attack"], ["sfx:nope"])})
	_check(MonsterDB.errors.size() == 1 and _reports(MonsterDB.errors, "sfx:nope") and not MonsterDB.monster("slime").spine.is_empty() and MonsterDB.monster("slime").spine.sounds.is_empty(),
		"SPINE CONFIG: a monster skeleton with an unknown sfx event is kept with that event silent - one error")
	# anims 把招的动作对到骨架里的别的名字上
	_use_monster_spine("slime", {"file": SPINE_SLIME, "anims": {"attack": "cast"}})
	_check(MonsterDB.errors.is_empty() and MonsterDB.monster("slime").spine.anims == {"attack": "cast"}, "SPINE CONFIG: a monster's moves can be mapped onto other animations (attack -> cast)")
	# 不认识的键 / 写坏的
	_use_monster_spine("slime", "hero")
	_check(MonsterDB.errors.size() == 1 and _reports(MonsterDB.errors, "要是一个对象") and MonsterDB.monster("slime").spine.is_empty(), "SPINE CONFIG: a monster spine block that is not an object is reported")
	_use_monster_spine("slime", {"file": SPINE_SLIME, "nope": 1})
	_check(MonsterDB.errors.size() == 1 and _reports(MonsterDB.errors, "不认识的字段 'nope'") and not MonsterDB.monster("slime").spine.is_empty(), "SPINE CONFIG: an unknown key in a monster's spine block is reported, the block is kept")
	_check(MonsterDB.KEYS.has("spine") and JobDB.BODY_ACTIONS == ["idle", "move", "jump", "fall", "hurt", "dead", "down", "get_up"] and ItemDB.SPINE_LOOK_KEYS == ["slot", "attachment", "skin"],
		"SPINE CONFIG: spine is an allowed key of a monster row; the player's body always needs the eight state animations; equipment looks take slot / attachment / skin")
	_real_monsters()
	_check(MonsterDB.errors.is_empty() and not MonsterDB.has("spine_slime") and not MonsterDB.has("spine_clone") and MonsterDB.monster("slime").spine.is_empty(),
		"SPINE CONFIG: the real monster table is back after the test one")

	# --- 职业表: 这一档写, 下面各档沿用(故意写坏的几处让技能表别往日志里打警告: 错误记在 errors 里就够了)
	SkillDB.quiet = true
	_use_class_spine({"file": SPINE_HERO})
	_check(JobDB.errors.is_empty() and SkillDB.errors.is_empty() and not JobDB.def("swordsman").spine.is_empty() and JobDB.body("swordsman") == JobDB.def("swordsman").spine
		and JobDB.body("blade_saint") == JobDB.def("swordsman").spine and JobDB.body("blade_god") == JobDB.def("swordsman").spine and JobDB.body("berserker").get("path", "") == SPINE_HERO
		and JobDB.body("archer").is_empty() and JobDB.body("sorceress").is_empty() and JobDB.def("archer").spine.is_empty(),
		"SPINE CONFIG: a spine block on the base class is inherited by every stage of its line; other classes are untouched")
	_use_class_spine({"file": SPINE_SLIME})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "'swordsman' 的 spine: 骨架里没有这些动画") and _reports(JobDB.errors, "jump") and JobDB.body("swordsman").is_empty()
		and _reports(JobDB.errors, "fall") and SkillDB.errors.is_empty(),
		"SPINE CONFIG: a player skeleton without jump / fall is reported and the class keeps its sprite")
	_use_class_spine({"file": SPINE_HERO}, "blade_saint")
	_check(JobDB.errors.is_empty() and SkillDB.errors.is_empty() and JobDB.body("swordsman").is_empty() and JobDB.body("blade_saint").get("path", "") == SPINE_HERO
		and JobDB.body("blade_god").get("path", "") == SPINE_HERO and JobDB.body("berserker").is_empty(),
		"SPINE CONFIG: a spine block on an advanced stage covers that stage and the ones after it, not the stages before")
	# 人物用得上的攻击动作不在骨架里: 技能表报(按职业各查各的)
	var states := _write_skeleton("states", ["idle", "move", "jump", "fall", "hurt", "dead", "down", "get_up"])
	_use_class_spine({"file": states}, "swordsman")
	_check(JobDB.errors.is_empty() and SkillDB.errors.size() == 5 and _reports(SkillDB.errors, "职业 'swordsman' 的 Spine 骨架里没有这些动画") and _reports(SkillDB.errors, "attack")
		and _reports(SkillDB.errors, "attack_air") and _reports(SkillDB.errors, "dash") and _reports(SkillDB.errors, "'blood_lord'") and not _reports(SkillDB.errors, "'archer'"),
		"SPINE CONFIG: with only the eight state animations the skills table reports the attack animations this class uses - basic combo, air attack, dash - once for each stage that inherits the skeleton")
	_use_class_spine({"file": states}, "archer")
	_check(JobDB.errors.is_empty() and SkillDB.errors.size() == 2 and _reports(SkillDB.errors, "职业 'archer'") and _reports(SkillDB.errors, "'hawk_eye'") and not _reports(SkillDB.errors, "'swordsman'"),
		"SPINE CONFIG: the check is per class line - the archer's skeleton is reported for the archer and the hawk eye, not for the swordsmen")
	# 别的职业学不了的技能不查: 给弓手添一个施放动作是 cast_probe 的技能(人物精灵图里也没有它: 技能表自己报那一条)——
	# 剑士一系的骨架里没有它不报, 弓手一系的骨架里没有才报
	var sdata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var probe: Dictionary = {}
	for r in sdata["skills"]:
		if str(r.get("id", "")) == "war_cry":
			probe = (r as Dictionary).duplicate(true)
	probe["id"] = "probe_cast"
	probe["name"] = "Probe Cast"
	probe["class"] = "archer"
	probe["icon"] = "res://assets/icons/skills/war_cry.png"
	probe["pos"] = [0, 5]
	(probe["cast"] as Dictionary)["anim"] = "cast_probe"
	sdata["skills"].append(probe)
	_use_class_spine({"file": SPINE_HERO}, "swordsman")
	SkillDB._reset()
	SkillDB._parse(sdata)
	SkillDB._loaded = true
	_check(not _reports(SkillDB.errors, "Spine 骨架里没有") and _reports(SkillDB.errors, "cast_probe") and JobDB.errors.is_empty(),
		"SPINE CONFIG: a skill this class line cannot learn is not asked of its skeleton (the skill table still reports that the sprite frames lack it)  %s" % str(SkillDB.errors))
	_use_class_spine({"file": SPINE_HERO}, "archer")
	SkillDB._reset()
	SkillDB._parse(sdata)
	SkillDB._loaded = true
	_check(SkillDB.errors.size() == 3 and _reports(SkillDB.errors, "职业 'archer' 的 Spine 骨架里没有这些动画") and _reports(SkillDB.errors, "cast_probe")
		and _reports(SkillDB.errors, "'hawk_eye'") and not _reports(SkillDB.errors, "'swordsman'"),
		"SPINE CONFIG: … while the line that can learn it is: the archer and the hawk eye are each reported once for cast_probe  %s" % str(SkillDB.errors))
	_use_class_spine("hero")
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "要是一个对象") and SkillDB.errors.is_empty(), "SPINE CONFIG: a class spine block that is not an object is reported")
	_use_class_spine({"file": SPINE_HERO, "nope": 1})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "不认识的字段 'nope'") and not JobDB.body("swordsman").is_empty(), "SPINE CONFIG: an unknown key in a class spine block is reported, the block is kept")
	_use_class_spine(null, "swordsman", true)
	SkillDB.quiet = false
	_check(JobDB.errors.is_empty() and SkillDB.errors.is_empty() and JobDB.body("swordsman").is_empty() and JobDB.classes().size() == 10, "SPINE CONFIG: the real class table is back after the test one")

	# --- 装备的外观
	var look := func(raw: Variant) -> Dictionary: return ItemDB._parse_spine_look(raw, "道具 'x'")
	_check(ItemDB.errors.is_empty(), "SPINE CONFIG: the item table is clean before the look checks")
	_check(look.call({"slot": "weapon", "attachment": "axe"}) == {"slot": "weapon", "attachment": "axe"}, "SPINE CONFIG: equipment look - slot + attachment swaps one picture")
	_check(look.call({"skin": "axe"}) == {"skin": "axe"}, "SPINE CONFIG: equipment look - skin swaps the whole skin")
	_check(look.call({"slot": "weapon", "attachment": "axe", "skin": "spear"}) == {"slot": "weapon", "attachment": "axe", "skin": "spear"}, "SPINE CONFIG: equipment look - both at once")
	_check(look.call({}) == {} and ItemDB.errors.size() == 1 and _reports(ItemDB.errors, "什么都没写"), "SPINE CONFIG: an empty look is reported")
	_check(look.call({"slot": "weapon"}) == {} and ItemDB.errors.size() == 2 and _reports(ItemDB.errors, "slot 和 attachment 要一起写"), "SPINE CONFIG: a slot without an attachment is reported")
	_check(look.call({"attachment": "axe"}) == {} and ItemDB.errors.size() == 3, "SPINE CONFIG: an attachment without a slot is reported")
	_check(look.call({"skin": ""}) == {} and ItemDB.errors.size() == 4 and _reports(ItemDB.errors, "spine.skin"), "SPINE CONFIG: an empty skin name is reported")
	_check(look.call({"skin": 5}) == {} and ItemDB.errors.size() == 5, "SPINE CONFIG: a skin that is not a string is reported")
	_check(look.call({"nope": 1}) == {} and ItemDB.errors.size() == 6 and _reports(ItemDB.errors, "不认识的字段 'nope'"), "SPINE CONFIG: an unknown look key is reported")
	_check(look.call("axe") == {} and ItemDB.errors.size() == 7 and _reports(ItemDB.errors, "要是一个对象"), "SPINE CONFIG: a look that is not an object is reported")
	ItemDB._reset()
	ItemDB.ensure_loaded()
	var raw_items: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ItemDB.PATH))
	var iron := ItemDB.item("iron_sword")
	_check(iron != null and iron.spine.is_empty(), "SPINE CONFIG: the real iron sword carries no look")
	var row: Dictionary = {}
	for r in raw_items["items"]:
		if r.get("id", "") == "iron_sword":
			row = r
	row["spine"] = {"slot": "weapon", "attachment": "axe"}
	ItemDB._reset()
	ItemDB._parse(raw_items)
	ItemDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	_check(ItemDB.errors.is_empty() and ItemDB.item("iron_sword").spine == {"slot": "weapon", "attachment": "axe"}, "SPINE CONFIG: an equipment row's spine block reads into the item")
	row.erase("spine")
	ItemDB._reset()
	ItemDB.ensure_loaded()
	_check(ItemDB.errors.is_empty() and ItemDB.item("iron_sword").spine.is_empty(), "SPINE CONFIG: the real item table is back after the test one")

	# --- 人物出生时就是 Spine: 职业表里写了, Player._ready 就按它建
	_use_class_spine({"file": SPINE_HERO})
	var main := await _spawn_main()
	var player := _player(main)
	_check(player.anim.is_spine() and player.anim == player._spine and player._spine.spec == JobDB.body("swordsman") and not player._sprite_anim.sprite.visible,
		"SPINE CONFIG: a player whose class has a skeleton is a Spine character from the start - the scene's sprite is hidden")
	await _drop(main)
	_real_jobs()
	_check(JobDB.errors.is_empty() and SkillDB.errors.is_empty() and JobDB.body("swordsman").is_empty(), "SPINE CONFIG: the real class table is back after the spawn")
	for name in ["small", "noatlas", "states", "noattack", "noattack2", "noskill", "badsfx", "bent", "lost", "other"]:
		for ext in [".spine-json", ".atlas", ".png"]:
			DirAccess.remove_absolute("%s/%s%s" % [dir, name, ext])

## EntityAnim 的基类(什么画面都没有的实体用的那一份): 什么都记下来、什么都不画——每个口子都能调。装没装 Spine 的运行库都跑
func _test_anim_base() -> void:
	var bare := EntityAnim.new()
	bare.speed_scale = 2.0
	bare.play(&"idle")
	bare.pause()
	bare.step(0.5)
	bare.set_progress(0.5)
	bare.set_facing(-1)
	bare.set_flash_material(null)
	_check(bare.animation == &"idle" and bare.is_paused() and not bare.is_playing() and not bare.is_spine() and not bare.has_animation(&"idle")
		and bare.length("idle") == 0.0 and bare.progress() == 0.0 and bare.preview_texture() == null and bare.speed_scale == 2.0,
		"ANIM BASE: the bare EntityAnim remembers the action and the pause, draws nothing, measures nothing - every entry point can be called")
	bare.play(&"move")
	var lifted := not bare.is_paused()
	bare.pause()
	bare.resume()
	_check(lifted and bare.animation == &"move" and not bare.is_paused() and bare.is_playing(), "ANIM BASE: … play() lifts the pause and switches the action; resume() lifts it too")
	_check(not EntityAnim.new().is_paused() and EntityAnim.new().animation == &"" and EntityAnim.new().speed_scale == 1.0, "ANIM BASE: a new one is playing, on no action, at normal speed")
	# 精灵图那一层: 闪白的材质交给精灵图自己(挨打闪白 / 霸体的光 / 冰冻的染色都是它在画)
	var sprite := AnimatedSprite2D.new()
	var wrap := SpriteAnim.new(sprite)
	var mat := ShaderMaterial.new()
	wrap.set_flash_material(mat)
	_check(sprite.material == mat, "ANIM BASE: the sprite layer hands the flash material to its sprite")
	sprite.free()
	# 精灵图那一层的 pause / resume: 播到一半停下的接着播; 播完了停在末帧的(倒地躺着的 down)顿帧之后不重播——精灵图的 play() 对播完的动作
	# 是从头再播, 不这样的话躺着的每挨一下(顿帧)就重新摔倒一遍。冰冻 / 读条那种每帧 pause 一遍的只算一次
	var frames := SpriteFrames.new()
	frames.add_animation(&"down")
	frames.set_animation_loop(&"down", false)
	frames.set_animation_speed(&"down", 10.0)
	var tex := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	frames.add_frame(&"down", tex)
	frames.add_frame(&"down", tex)
	var body := AnimatedSprite2D.new()
	body.sprite_frames = frames
	add_child(body)   # 要在场景树里它才会走
	var sheet := SpriteAnim.new(body)
	sheet.play(&"down")
	await _step(20)   # 2 帧 @10fps = 0.2 秒: 早播完了
	var lay_frame := body.frame
	_check(not body.is_playing() and lay_frame == 1, "ANIM SPRITE: setup - a non-looping action that has played out stops on its last frame")
	sheet.pause()
	sheet.resume()
	_check(not body.is_playing() and body.frame == lay_frame, "ANIM SPRITE: a played-out action (lying there) is not started over by resume() after a hitstop - the engine's play() would rewind it to frame 0")
	sheet.play(&"down", true)
	await _step(3)   # 0.05 秒: 还在第 1 帧上
	sheet.pause()
	sheet.pause()   # 冰冻那种: 每帧再 pause 一遍
	sheet.resume()
	_check(body.is_playing() and body.frame == 0, "ANIM SPRITE: an action paused half-way plays on after resume(), even when pause() came every frame (a freeze)")
	sheet.play(&"down", true)
	sheet.pause()
	sheet.set_progress(1.0)   # 倒地直接躺在地上
	sheet.resume()
	_check(not body.is_playing() and body.frame == lay_frame, "ANIM SPRITE: paused and set to the last frame (lying down at once) - resume() leaves it there")
	body.queue_free()

## 人物 / 怪物的画面换成 Spine 之后的规则(适配层 EntityAnim): 状态机对到动作上、攻速、顿帧、冰冻、朝向、倒地、包围盒、换武器、转职换骨架、事件放音效。
## 真的配置里没有写 Spine, 这里临时把职业表里的人物换成占位的骨架
func _test_spine_rules() -> void:
	if not Art.spine_available():
		_check(true, "SPINE RULES: skipped - the Spine runtime is not installed (python3 tools/install_spine.py)")
		return
	_use_class_spine({"file": SPINE_HERO})
	var main := await _spawn_main()
	var battle: BattleSpace = main.get_node("Battle")
	var player := _player(main)
	var events: Array = []
	battle.anim_event.connect(func(e: Entity, name: String) -> void: events.append([e, name]))
	player.global_position = _at(main, Vector2(400.0, 464.0))
	await _step(3)
	if not player.anim.is_spine():
		_check(false, "SPINE RULES: the swordsman wears his class's skeleton from the start - the rest of this test needs it")
		await _drop(main)
		_real_jobs()
		return
	var anim: SpineAnim = player._spine
	var node: Node2D = anim.node
	var hero := JobDB.body("swordsman")
	var feet: Vector2 = player.global_position
	# 画面: 节点挂在 Visual 下面, 精灵图藏起来, 闪白的材质给了运行库的 normal_material
	_check(player.anim == anim and player.anim.is_spine() and player.bounds_provider is SpineBoundsProvider and player.bounds_provider == anim.bounds
		and node.get_parent() == player.visual and node.name == "Spine" and not player._sprite_anim.sprite.visible,
		"SPINE RULES: the player's anim and bounds are the Spine ones; the node sits under Visual and the scene's sprite is hidden")
	_check(player.anim.animation == &"idle" and node.get("normal_material") == player._flash_mat and int(node.get("update_mode")) == SpineAnim.UPDATE_MANUAL
		and player.anim.speed_scale == 1.0, "SPINE RULES: entering the tree plays idle on a hand-stepped node at normal speed; the flash material is the node's normal_material")
	_check(player.get_node_or_null("Shadow") != null and player.get_node("Shadow").get_script() == Entity.SHADOW_SCRIPT and player.get_child(0).name == "Shadow",
		"SPINE RULES: the scene's shadow is still there in front of the picture")
	# 刚建出来的骨架就带着摆好的姿势(第一步还没推, 包围盒已经量得出来); 骨架上什么都量不到的时候退回默认的那一块
	var fresh := SpineAnim.create(player.visual, hero)
	_check(fresh != null and fresh.raw_bounds().size.y > 240.0, "SPINE RULES: a freshly built skeleton already wears its setup pose - its bounds can be read before the first step (%s)"
		% (str(fresh.raw_bounds()) if fresh != null else "none"))
	if fresh != null:
		fresh.dispose()
	var probe := SpineBoundsProvider.new()
	_check(probe.get_local_rect() == probe.fallback_rect, "SPINE RULES: a bounds node without any skeleton uses the default box")
	probe.spine = SpineAnim.new()   # 没有节点: 骨架上什么都量不到
	_check(probe.spine.raw_bounds() == Rect2() and probe.get_local_rect() == probe.fallback_rect, "SPINE RULES: a skeleton with nothing to measure falls back to the default box")
	probe.fixed_rect = Rect2(-66, -219, 132, 219)
	_check(probe.get_local_rect() == Rect2(-66, -219, 132, 219), "SPINE RULES: a written bounds box is used as it is")
	probe.free()
	await _step(2)
	# 包围盒: 跟着骨架上挂着的图走, 底边在脚底
	var standing: Rect2 = player.bounds
	_check(standing.size.y > 240.0 and standing.size.y <= 292.0 and standing.end.y <= feet.y + 1.0 and standing.end.y > feet.y - 3.0
		and standing.position.x - 30.0 <= feet.x and standing.end.x + 30.0 >= feet.x,
		"SPINE RULES: the standing bounds follow the skeleton - %.0f tall, standing on the feet (%s)" % [standing.size.y, str(standing)])
	_check(anim.raw_bounds().size.y > 240.0 and is_equal_approx(anim.raw_bounds().size.y, standing.size.y), "SPINE RULES: the bounds are the skeleton's own box moved into the Visual's space")
	# 骨架上挂着的图全取下来: 量不出外包矩形(运行库给的是 FLT_MAX / -inf), 退回默认的那一块; 挂回去接着量
	var skeleton = anim._skeleton()
	var slot_names: Array = []
	for slot in skeleton.call("get_slots"):
		slot_names.append(str(slot.call("get_data").call("get_name")))
		skeleton.call("set_attachment", slot_names[-1], "")
	await _step(2)
	_check(slot_names.size() == 11 and anim.raw_bounds() == Rect2() and player.bounds_provider.get_local_rect() == player.bounds_provider.fallback_rect and player.bounds.size == Vector2(132, 219),
		"SPINE RULES: with every picture taken off the skeleton nothing can be measured - the default box is used (%s)" % str(anim.raw_bounds()))
	skeleton.call("set_slots_to_setup_pose")
	await _step(2)
	_check(anim.raw_bounds().size.y > 240.0 and player.bounds.size.y > 240.0, "SPINE RULES: … and with the pictures back on, the skeleton's own box again")
	var t0: float = player.anim.progress()
	await _step(20)
	_check(player.anim.progress() != t0 and player.anim.animation == &"idle", "SPINE RULES: idle loops on its own (progress %.3f -> %.3f)" % [t0, player.anim.progress()])
	# 循环的进度按这一圈算: 走过一圈(1.2 秒)从头来
	var lap := player.anim.progress()
	await _step(70)
	_check(is_equal_approx(player.anim.progress(), fmod(lap * 1.2 + 70.0 / 60.0, 1.2) / 1.2) and player.anim.progress() < lap + 0.1,
		"SPINE RULES: a looping action's progress wraps with the loop (idle is 1.2 s; 70 frames on it reads %.3f, started at %.3f)" % [player.anim.progress(), lap])
	# 朝向: 节点的 scale.x 取负, 包围盒围着脚底镜像
	player.facing = -1
	await _step(2)
	var flipped: Rect2 = player.bounds
	_check(node.scale.x < 0.0 and absf(flipped.size.y - standing.size.y) < 8.0 and absf((flipped.get_center().x - feet.x) + (standing.get_center().x - feet.x)) < 8.0 and flipped.end.y <= feet.y + 1.0 and flipped.end.y > feet.y - 8.0,
		"SPINE RULES: facing left mirrors the node (scale.x < 0) and the bounds around the feet  %s -> %s (feet %s)" % [str(standing), str(flipped), str(feet)])
	player.facing = 1
	await _step(2)
	# 跑 / 跳
	Input.action_press("move_right")
	await _step(6)
	_check(player.state == Entity.State.MOVE and player.anim.animation == &"move", "SPINE RULES: running plays move (%s)" % player.anim.animation)
	Input.action_release("move_right")
	await _step(3)
	_check(player.anim.animation == &"idle", "SPINE RULES: stopping goes back to idle")
	Input.action_press("jump")
	await _step(2)
	Input.action_release("jump")
	var saw_jump: bool = player.anim.animation == &"jump"
	var fell := false
	for i in 150:
		await _step(1)
		fell = fell or player.anim.animation == &"fall"
		if not player.is_airborne():
			break
	_check(saw_jump and fell and not player.is_airborne() and player.anim.animation == &"idle" and absf(player.visual.position.y) < 0.01,
		"SPINE RULES: jumping plays jump then fall, landing returns to idle with Visual back on the feet")
	# 普攻: 动作按攻速播, 长度 = 这一招的基准时长; 播完回站立; 动作里的事件到了放音效(规则这边不再另放挥砍声)
	var first: AttackDef = player.basic_combo[0]
	var base: AttackDef = SkillDB.basic_steps()[0]
	_check(is_equal_approx(player.anim.length(first.anim), base.duration) and is_equal_approx(player.anim.length("get_up"), 0.4) and player.anim.length("nope") == 0.0
		and player.anim.has_animation(&"attack") and not player.anim.has_animation(&"nope"),
		"SPINE RULES: the skeleton's attack is as long as the move's base duration (%.2f s); length() of a missing action is 0" % player.anim.length(first.anim))
	events.clear()
	player.anim.play(&"attack", true)
	player.anim.set_progress(1.0)   # 直接跳到末尾: 中间跳过去的事件不算播到了
	_check(events.is_empty(), "SPINE RULES: jumping to a frame fires none of the events in between (%s)" % [events])
	player.anim.play(&"idle", true)
	await _step(2)
	events.clear()
	# 攻速不是 1 的时候量(新人物的攻速正好是 1.0, 量不出"每一步多推 / 少推一点"): 身上带着 -40 攻速的减益
	player.apply_debuff({"name": "spine_slow", "time": 30.0, "stats": {"attack_speed": -40}}, player)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	var speed: float = player.anim.speed_scale
	_check(player.state == Entity.State.ATTACK and player.anim.animation == &"attack" and is_equal_approx(speed, player.attack_def.speed) and is_equal_approx(speed, 0.6),
		"SPINE RULES: attacking plays attack at the move's own speed (%.2f here: slowed by 40%%)" % speed)
	var swung := await _until(func() -> bool: return not events.is_empty(), 30)   # 事件打在动作的 0.14 秒上(攻速 0.6 的时候第 14 帧才到)
	_check(swung and _heard("swing") and events == [[player, "swing"]], "SPINE RULES: the animation's sfx:swing event reaches BattleSpace.anim_event and the swing sound plays from it  %s" % [events])
	var p0: float = player.anim.progress()
	await _step(6)
	var p1: float = player.anim.progress()
	_check(absf((p1 - p0) - 6.0 / 60.0 * speed / base.duration) < 0.02, "SPINE RULES: six frames advance the action by 6/60 x speed / length (%.3f, expected %.3f)" % [p1 - p0, 6.0 / 60.0 * speed / base.duration])
	await _step(40)
	_check(player.state != Entity.State.ATTACK and player.anim.animation == &"idle" and player.anim.speed_scale == 1.0, "SPINE RULES: the attack ends and idle comes back at normal speed")
	_check(events.size() == 1, "SPINE RULES: one attack - one event")
	# 出招到一半换了画面(那一档职业的骨架换了 / 读档): 新的画面按这一招的速度播, 不回原速
	player.chain_attack(player.basic_combo[0])
	await _step(2)
	player.set_spine(_spine_body(SPINE_HERO, {"scale": 0.9}))
	_check(player.state == Entity.State.ATTACK and player._spine != anim and player.anim.speed_scale == speed and is_equal_approx(player.anim.speed_scale, player.attack_def.speed),
		"SPINE RULES: swapping the skeleton in mid-attack keeps the move's speed on the new picture (%.2f)" % player.anim.speed_scale)
	player.set_spine(hero)
	await _step(1)
	_check(player.state == Entity.State.ATTACK and player.anim.speed_scale == speed, "SPINE RULES: … and back on the plain block the same")
	player._enter_state(Entity.State.IDLE)
	player.debuffs.erase("spine_slow")
	player._on_debuffs_changed()
	await Sound.silence(get_tree())
	main._on_attack_active(player, Hitbox.new(player, first))
	_check(not _heard("swing"), "SPINE RULES: the rule side does not add its default swing for a Spine character - the timeline's sound is the one")
	# 读配置时 audio.json 里没有的 sfx 事件: 骨架照收、sounds 是空的, 播到了不放
	var silent := Art.parse_body({"file": SPINE_HERO}, "x", func(_msg: String) -> void: pass, [], func(_id: String) -> bool: return false)
	_check(not silent.is_empty() and silent.sounds.is_empty(), "SPINE RULES: a block whose sfx event is not in audio.json is kept, with an empty sounds list")
	events.clear()
	player.set_spine(silent)
	player.chain_attack(player.basic_combo[0])
	await _step(50)
	_check(events.is_empty(), "SPINE RULES: … so that event stays silent when the animation reaches it (%s)" % [events])
	player.set_spine(hero)
	await _step(2)
	anim = player._spine
	node = anim.node
	# 同名接着播 / restart / 播完了停在末尾
	player.anim.play(&"attack")
	await _step(10)
	var mid: float = player.anim.progress()
	player.anim.play(&"attack")
	await _step(1)
	_check(player.anim.progress() > mid and player.anim.progress() < mid + 0.08, "SPINE RULES: play() on the action already playing keeps going (%.3f -> %.3f)" % [mid, player.anim.progress()])
	player.anim.play(&"attack", true)
	_check(player.anim.progress() < 0.05, "SPINE RULES: play(…, true) restarts from the beginning (%.3f)" % player.anim.progress())
	await _step(30)
	_check(is_equal_approx(player.anim.progress(), 1.0) and player.anim.animation == &"attack", "SPINE RULES: a non-looping action holds on its last frame (%.2f)" % player.anim.progress())
	player.anim.play(&"attack")
	_check(player.anim.progress() < 0.05, "SPINE RULES: playing a finished action again starts it over - like AnimatedSprite2D")
	await _step(5)
	# 顿帧: 停住不动, 完了接着播
	player.apply_hitstop(0.2)
	await _step(4)
	var held: float = player.anim.progress()
	await _step(6)
	_check(player.hitstop > 0.0 and absf(player.anim.progress() - held) < 0.0005 and player.anim.is_paused(), "SPINE RULES: hitstop pauses the picture - nothing moves while hitstop lasts")
	await _step(12)
	var after: float = player.anim.progress()
	_check(player.hitstop == 0.0 and after > held + 0.01 and not player.anim.is_paused(), "SPINE RULES: when hitstop ends the action goes on")
	player.anim.pause()
	await _step(6)
	_check(player.anim.is_paused() and not player.anim.is_playing() and absf(player.anim.progress() - after) < 0.0005, "SPINE RULES: pause() holds the picture")
	player.anim.resume()
	await _step(6)
	_check(not player.anim.is_paused() and player.anim.is_playing() and player.anim.progress() > after + 0.01, "SPINE RULES: resume() goes on from where it stopped")
	# 冰冻: 停在这一帧; 化冻接着播
	player._enter_state(Entity.State.IDLE)
	await _step(2)
	var frozen_at: float = player.anim.progress()
	player.apply_ailment({"kind": "freeze", "chance": 100.0, "time": 1.5, "damage": 0.0}, player)
	await _step(10)
	_check(player.is_frozen() and player.anim.is_paused() and absf(player.anim.progress() - frozen_at) < 0.0005 and player.anim.animation == &"idle",
		"SPINE RULES: frozen - the picture holds on its frame although the state machine re-plays idle every frame")
	_check(float(player._flash_mat.get_shader_parameter("ailment_mix")) > 0.5 and node.get("normal_material") == player._flash_mat, "SPINE RULES: the freeze tint goes through the material the Spine node draws with")
	player.cure_ailments("all")
	await _step(10)
	_check(not player.anim.is_paused() and player.anim.animation == &"idle", "SPINE RULES: thawed - idle goes on")
	# 倒地(被挑飞落地的): 直接躺在动作的末尾; 包围盒不比倒下之前矮
	player._pending_down = 1.2
	player._enter_down(true)
	# 跳到末尾 = 这个动作播完了(推都没推就再看): 再播它的名字是从头——和播完停在末尾的是同一个规矩
	player.anim.play(&"down")
	_check(player.anim.progress() < 0.05, "SPINE RULES: an action jumped to its end counts as finished - playing its name again starts it over (%.2f)" % player.anim.progress())
	player.anim.set_progress(1.0)   # 躺回去
	await _step(1)
	var lying: Rect2 = player.bounds
	_check(player.state == Entity.State.DOWN and player.anim.animation == &"down" and is_equal_approx(player.anim.progress(), 1.0) and lying.size.x > standing.size.x * 2.0
		and anim.raw_bounds().size.x > standing.size.x * 2.0 and anim.raw_bounds().size.y < 120.0,
		"SPINE RULES: landing from a knock-down lies straight on the end of down (progress %.2f) - the skeleton's box lies wide and flat (%.0f x %.0f)" % [player.anim.progress(), anim.raw_bounds().size.x, anim.raw_bounds().size.y])
	_check(absf(lying.size.y - standing.size.y) < 1.0, "SPINE RULES: while down the bounds are stretched to the standing height (%.0f -> %.0f)" % [standing.size.y, lying.size.y])
	player._enter_get_up()
	_check(is_equal_approx(player.hurt_timer, 0.4), "SPINE RULES: getting up lasts as long as the get_up animation (%.2f s)" % player.hurt_timer)
	await _step(40)
	_check(player.state == Entity.State.IDLE and player.anim.animation == &"idle", "SPINE RULES: up - back to idle")
	# 死亡: 播一遍停在末尾
	player.die()
	await _step(60)
	_check(player.state == Entity.State.DEAD and player.anim.animation == &"dead" and is_equal_approx(player.anim.progress(), 1.0), "SPINE RULES: dying plays dead once and holds (%.2f)" % player.anim.progress())
	player.reset(player.global_position)
	await _step(2)
	_check(player.state == Entity.State.IDLE and player.anim.animation == &"idle" and not player.anim.is_paused(), "SPINE RULES: respawning goes back to a running idle")
	# 换武器: 钉图 / 换皮肤
	_check(_spine_attachment(player, "weapon") == "weapon" and anim.pin("weapon", "axe") and _spine_attachment(player, "weapon") == "axe", "SPINE RULES: pin() swaps the weapon slot's picture (the skin's own `weapon`) -> axe")
	await _step(90)
	_check(_spine_attachment(player, "weapon") == "axe", "SPINE RULES: the pinned picture survives 90 frames of animation timelines")
	_check(not anim.pin("weapon", "nope") and not anim.pin("nope", "axe") and _spine_attachment(player, "weapon") == "axe", "SPINE RULES: a picture / slot the skeleton does not have is refused - nothing changes")
	_check(anim.pin("weapon", "") and _spine_attachment(player, "weapon") == "weapon", "SPINE RULES: an empty attachment takes the pin off - the pose's own picture is back")
	# 换皮肤: 每套皮肤里武器那一块都叫 weapon、各是一张图(默认皮肤是剑, spear 是矛: 举着武器, 骨架的外包矩形跟着变高)
	var sword_reach: float = anim.raw_bounds().size.y
	_check(anim.set_skin("spear") and _spine_attachment(player, "weapon") == "weapon" and _spine_skin(player) == "spear" and anim.raw_bounds().size.y > sword_reach + 10.0,
		"SPINE RULES: set_skin() swaps the whole skin - the weapon slot shows that skin's own picture (the spear held up reaches %.0f px higher than the sword)" % (anim.raw_bounds().size.y - sword_reach))
	_check(not anim.set_skin("nope") and _spine_skin(player) == "spear", "SPINE RULES: a skin the skeleton does not have is refused")
	_check(anim.set_skin("") and _spine_skin(player) == "default" and absf(anim.raw_bounds().size.y - sword_reach) < 2.0, "SPINE RULES: an empty name goes back to the default skin (the sword again)")
	anim.set_skin("spear")
	anim.clear_looks()
	_check(_spine_skin(player) == "default" and _spine_attachment(player, "weapon") == "weapon", "SPINE RULES: clear_looks() takes the whole look off - the default skin and its own picture again")
	_check(anim.set_skin("spear") and anim.pin("weapon", "axe") and _spine_attachment(player, "weapon") == "axe" and anim.set_skin("") and _spine_attachment(player, "weapon") == "axe",
		"SPINE RULES: a pinned picture outranks the skin - it stays through a skin change")
	_check(anim.pin("weapon", "") and _spine_skin(player) == "default" and _spine_attachment(player, "weapon") == "weapon", "SPINE RULES: … until the pin comes off")
	# 动画自己给武器槽位打了关键帧的(第三段挥到一半换成矛): 没钉的照动画走、挥完换回来; 钉着的改不走
	player.anim.play(&"attack_3", true)
	await _step(14)
	_check(_spine_attachment(player, "weapon") == "spear", "SPINE RULES: an animation may key the weapon slot itself - mid-swing of the third hit the spear shows (%s)" % _spine_attachment(player, "weapon"))
	await _step(10)
	_check(_spine_attachment(player, "weapon") == "weapon", "SPINE RULES: … and the skin's own weapon is back for the rest of the swing")
	anim.pin("weapon", "axe")
	player.anim.play(&"attack_3", true)
	await _step(14)
	_check(_spine_attachment(player, "weapon") == "axe", "SPINE RULES: a pinned picture outranks the animation's own keyframes (%s)" % _spine_attachment(player, "weapon"))
	anim.pin("weapon", "")
	player._enter_state(Entity.State.IDLE)
	await _step(2)
	# 闪白 / 调试骨骼
	player._flash_hit(Color.WHITE)
	var drawn: Material = node.get("normal_material")   # 节点上没挂材质(哪一路没给)就是空的: 不在它上面取值
	_check(drawn != null and drawn.get_shader_parameter("flash") == 1.0, "SPINE RULES: a hit sets flash = 1 on the material the Spine node draws with")
	await _step(30)
	player.set_debug_bones(true)
	_check(anim.debug_bones(), "SPINE RULES: set_debug_bones() switches the runtime's bone drawing on")
	player.set_debug_bones(false)
	_check(not anim.debug_bones(), "SPINE RULES: … and off again")
	# 写了 bounds 的: 一直是那一块
	player.set_spine(_spine_body(SPINE_HERO, {"bounds": [-66, -219, 132, 219]}))
	await _step(2)
	_check(player.bounds.size == Vector2(132, 219) and absf(player.bounds.get_center().x - player.global_position.x) < 0.5 and absf(player.bounds.end.y - player.global_position.y) < 0.01,
		"SPINE RULES: with bounds written the box is that fixed rect (%s)" % str(player.bounds))
	player._pending_down = 1.2
	player._enter_down(true)
	await _step(1)
	_check(player.bounds.size == Vector2(132, 219), "SPINE RULES: the fixed box stays the same while down: %s" % str(player.bounds))
	player._enter_state(Entity.State.IDLE)
	# scale / offset / flip 写在节点上, 包围盒跟着变
	player.set_spine(_spine_body(SPINE_HERO, {"scale": 0.5, "offset": [20, 0], "flip": true}))
	await _step(2)
	_check(node != player._spine.node and player._spine.node.scale.x < 0.0 and player._spine.node.scale.y == 0.5 and player._spine.node.position == Vector2(20, 0)
		and absf(player.bounds.size.y - standing.size.y * 0.5) < 4.0 and player.bounds.end.y <= feet.y + 0.5 and player.bounds.end.y > feet.y - 2.0,
		"SPINE RULES: scale / offset / flip sit on the node and the bounds follow (half height, shifted, pre-flipped): %s" % str(player.bounds))
	player.set_spine(hero)
	await _step(2)
	node = player._spine.node
	anim = player._spine
	_check(player._spine.node.scale == Vector2.ONE and player._spine.node.position == Vector2.ZERO, "SPINE RULES: the plain block is back - no scale, no offset")
	# 换一份骨架 / 换回精灵图
	var old_node: Node2D = node
	var old_bounds: Node = anim.bounds
	var slime_body := _spine_body(SPINE_SLIME)
	player.set_spine(slime_body)
	await _step(2)
	_check(player._spine != anim and player.anim.node != old_node and not is_instance_valid(old_node) and not is_instance_valid(old_bounds) and player.anim.animation == &"idle",
		"SPINE RULES: swapping to another skeleton frees the old nodes and replays the current state on the new one")
	_check(player.set_spine(slime_body) and player._spine.node == player.anim.node, "SPINE RULES: setting the same skeleton again changes nothing")
	player.set_spine({})
	await _step(2)
	_check(not player.set_spine({}) and not player.anim.is_spine() and player.anim == player._sprite_anim and player.anim is SpriteAnim and player.bounds_provider == player._sprite_bounds
		and player._sprite_anim.sprite.visible and player._sprite_anim.sprite.is_playing() and player._spine == null and player.anim.animation == &"idle",
		"SPINE RULES: an empty block goes back to the sprite (set_spine then says false) - the same SpriteAnim and bounds as before, the sprite shown and playing")
	_check(player._sprite_anim.sprite.material == player._flash_mat, "SPINE RULES: … and the sprite still draws with the flash material although this character was born on Spine")
	var sprite_box: Rect2 = player.bounds
	_check(sprite_box.size.y > 200.0 and sprite_box.size.y < standing.size.y and player.anim.preview_texture() != null, "SPINE RULES: the sprite's bounds are the alpha-tight ones again (%.0f tall) and the paper doll has its picture" % sprite_box.size.y)
	player.set_spine(hero)
	await _step(2)
	_check(player.anim.is_spine() and player.anim.preview_texture() == null and player.anim.animation == &"idle" and player.anim.speed_scale == 1.0, "SPINE RULES: back on Spine - no paper-doll picture, idle at normal speed")
	# 装备的外观跟着物品栏
	var iron := ItemDB.item("iron_sword")
	var iron_spine: Dictionary = iron.spine
	iron.spine = {"slot": "weapon", "attachment": "axe"}
	_check(player.inventory.add(iron) == 0 and _spine_attachment(player, "weapon") == "weapon", "SPINE RULES: the iron sword with a look goes into the bag - nothing changes while it is not worn")
	var sword_ref := func():
		for ref in player.inventory.equipment_refs(true):
			if player.inventory.stack_at(ref).def == iron:
				return ref
		return null
	_check(sword_ref.call() != null and player.inventory.equip_from(sword_ref.call()), "SPINE RULES: the iron sword goes on")
	_check(_spine_attachment(player, "weapon") == "axe", "SPINE RULES: equipping a weapon with a spine look swaps the picture in the hand (%s)" % _spine_attachment(player, "weapon"))
	iron.spine = {"skin": "spear"}
	player.inventory.unequip("weapon")
	_check(_spine_skin(player) == "default" and _spine_attachment(player, "weapon") == "weapon", "SPINE RULES: taking it off restores the skeleton's own skin and picture")
	player.inventory.equip_from(sword_ref.call())
	_check(_spine_skin(player) == "spear" and _spine_attachment(player, "weapon") == "weapon", "SPINE RULES: putting on one with a skin look swaps the whole skin")
	iron.spine = {"slot": "weapon", "attachment": "nope"}
	player.inventory.unequip("weapon")
	player.inventory.equip_from(sword_ref.call())
	_check(_spine_skin(player) == "default" and _spine_attachment(player, "weapon") == "weapon", "SPINE RULES: a look the skeleton cannot show changes nothing")
	# 换了一副骨架: 穿在身上的外观重新套上去
	iron.spine = {"slot": "weapon", "attachment": "axe"}
	player.inventory.unequip("weapon")
	player.inventory.equip_from(sword_ref.call())
	player.set_spine(_spine_body(SPINE_HERO, {"bounds": [-66, -219, 132, 219]}))
	_check(_spine_attachment(player, "weapon") == "axe" and player._spine != anim, "SPINE RULES: a rebuilt skeleton gets the worn weapon's look again")
	player.set_spine(hero)
	anim = player._spine
	iron.spine = iron_spine
	player.inventory.unequip("weapon")
	_check(_spine_attachment(player, "weapon") == "weapon", "SPINE RULES: taking the weapon off after a swap restores the skeleton's own picture")
	# 转职: 那一档没写骨架 = 沿用(不换); 写了自己的 = 当场换
	player.level = 99
	var same: SpineAnim = player._spine
	_check(player.advance_to("blade_saint") == "" and player._spine == same and player.anim.is_spine() and _spine_attachment(player, "weapon") == "weapon", "SPINE RULES: advancing to a stage without its own skeleton keeps the inherited one - the node is not touched")
	var god := JobDB.def("blade_god")
	god.spine = slime_body
	_check(player.advance_to("blade_god") == "" and player._spine != same and str(player._spine.spec.path) == SPINE_SLIME and player.anim.animation == &"idle",
		"SPINE RULES: advancing to a stage with its own skeleton swaps it on the spot")
	god.spine = {}
	# 纸娃娃
	var items = main.get_node("ItemUI")
	items._doll_preview.texture = player.anim.preview_texture()
	_check(items._doll_preview.texture == null, "SPINE RULES: the paper doll has no picture while the player is a Spine character")
	await _drop(main)
	# 选基础职业: 那一档没有骨架就回精灵图, 有就换上(要是还能选的话: 转过了的不能再换)
	main = await _spawn_main()
	player = _player(main)
	battle = main.get_node("Battle")
	_check(player.set_base_class("archer") and not player.anim.is_spine() and player._spine == null, "SPINE RULES: choosing a base class without a skeleton goes back to the sprite")
	_check(player.set_base_class("swordsman") and player.anim.is_spine() and player._spine.spec == hero, "SPINE RULES: … and one with a skeleton puts it on")
	player.apply_save({"name": "Probe", "class": "archer"})
	_check(not player.anim.is_spine() and player.class_id == "archer", "SPINE RULES: loading a save of another class sets that class's picture (the archer: sprite)")
	player.apply_save({"name": "Probe", "class": "blade_saint"})
	_check(player.anim.is_spine() and player._spine.spec == hero, "SPINE RULES: … and one whose class line has a skeleton puts it on")
	# 换地点: 人物被挪进新的地点, Spine 的节点跟着走——接着播, 钉着的图不丢
	if player._spine == null:
		_check(false, "SPINE RULES: the loaded character is on Spine - the rest of this test needs it")
		await _drop(main)
		_real_jobs()
		return
	anim = player._spine
	anim.pin("weapon", "axe")
	await _game(main).enter_town()
	await _step(3)
	t0 = player.anim.progress()
	await _step(10)
	_check(player.anim.is_spine() and player._spine == anim and anim.node.is_inside_tree() and anim.node.get_parent() == player.visual and player.anim.animation == &"idle"
		and player.anim.progress() != t0 and player.bounds.size.y > 240.0, "SPINE RULES: entering town carries the Spine node along with the player - it goes on animating and the bounds are measured (%s)" % str(player.bounds.size))
	_check(_spine_attachment(player, "weapon") == "axe", "SPINE RULES: … and the pinned picture is still there")
	await _game(main).enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	await _step(3)
	t0 = player.anim.progress()
	await _step(10)
	_check(player.anim.is_spine() and player._spine == anim and anim.node.is_inside_tree() and player.anim.progress() != t0 and _spine_attachment(player, "weapon") == "axe",
		"SPINE RULES: and back into a dungeon the same")
	anim.pin("weapon", "")

	# --- 怪: 用场景的(Spine 顶替精灵图)/ 不做场景的 / 召唤物
	_use_monster_spine("slime", {"file": SPINE_SLIME})
	# 调试绘制: 怎么开的都一样(F1 / 直接写 debug_draw)——每个实体跟着换, 场景树的"显示碰撞形状"跟着开关:
	# 运行库只在它开着的时候才画骨架(光设节点的 debug_bones 不画, 见 BattleSpace._sync_debug_draw)
	var tree: SceneTree = main.get_tree()
	_check(battle.debug_draw and tree.debug_collisions_hint and player._spine.debug_bones(), "SPINE RULES: debug draw is on from the start - the tree's hint too, and a Spine entity shows its bones from birth")
	battle.debug_draw = false
	_check(not tree.debug_collisions_hint and not player._spine.debug_bones(), "SPINE RULES: debug draw off - the tree's collision-shape hint the runtime needs to draw bones is off too")
	battle.debug_draw = true
	_check(tree.debug_collisions_hint and player._spine.debug_bones(), "SPINE RULES: writing debug_draw directly switches the bones of the entities already there, and the tree's hint")
	battle.debug_draw = false
	_check(not tree.debug_collisions_hint and not player._spine.debug_bones(), "SPINE RULES: … and back off the same way")
	battle.debug_draw = true   # 开着的时候新生成的 Spine 实体一进场景树就画骨架
	var slime := _spawn_monster(main, "slime", Vector2(700.0, 464.0))
	await _step(3)
	if not slime.anim.is_spine():
		_check(false, "SPINE RULES: a monster whose row has a skeleton wears it - the rest of this test needs it")
		await _drop(main)
		_real_monsters()
		_real_jobs()
		return
	_check(slime.anim.is_spine() and slime.anim.animation == &"idle" and slime.get_node_or_null("Visual/Anim") is AnimatedSprite2D and not slime._sprite_anim.sprite.visible
		and slime.bounds.size.y < standing.size.y and slime.tag != null, "SPINE RULES: a monster with a scene and a skeleton - the Spine replaces the scene's sprite, the tag stays (%s)" % str(slime.bounds.size))
	_check(slime._spine.debug_bones() and player._spine.debug_bones() and tree.debug_collisions_hint, "SPINE RULES: an entity born while debug draw is on shows its bones from the start, like the others")
	_check(slime._spine.node.get("normal_material") == slime._flash_mat, "SPINE RULES: a monster born on a skeleton draws with its own flash material (hit flash / freeze tint go through it)")
	battle.debug_draw = false
	_check(not slime._spine.debug_bones() and not player._spine.debug_bones() and not tree.debug_collisions_hint, "SPINE RULES: turning it off reaches the new entity as well - no entity is left behind")
	var toggle := InputEventAction.new()
	toggle.action = "toggle_debug"
	toggle.pressed = true
	main._unhandled_input(toggle)
	_check(battle.debug_draw and tree.debug_collisions_hint and player._spine.debug_bones() and slime._spine.debug_bones(), "SPINE RULES: F1 turns the bones on for every Spine entity - and the tree's hint with them")
	main._unhandled_input(toggle)
	_check(not battle.debug_draw and not tree.debug_collisions_hint and not player._spine.debug_bones() and not slime._spine.debug_bones(), "SPINE RULES: … and off again")
	events.clear()
	slime.take_hit(player, Hitbox.new(player, _spine_launch()))
	await _step(1)
	var hurt: StringName = slime.anim.animation
	var landed := await _until(func() -> bool: return slime.state == Entity.State.DOWN, 120)
	_check(hurt == &"hurt" and landed and slime.anim.animation == &"down" and is_equal_approx(slime.anim.progress(), 1.0),
		"SPINE RULES: a monster knocked down plays hurt, then holds on the end of down when it lands (%s %.2f)" % [slime.anim.animation, slime.anim.progress()])
	_check(slime.bounds.size.y >= 90.0 and slime._spine.raw_bounds().size.y < 60.0, "SPINE RULES: the lying slime's bounds are stretched to its standing height (%.0f; the flattened skeleton is only %.0f)" % [slime.bounds.size.y, slime._spine.raw_bounds().size.y])
	var up := await _until(func() -> bool: return slime.state == Entity.State.GET_UP, 90)
	_check(up and slime.anim.animation == &"get_up" and is_equal_approx(slime.hurt_timer, 0.35), "SPINE RULES: it gets up for the length of its get_up animation")
	slime.ai_enabled = true
	var casted := false
	for i in 900:
		await _step(1)
		if slime.state == Entity.State.ATTACK:
			casted = true
			break
	_check(casted and slime.anim.animation == &"attack", "SPINE RULES: the monster AI attacking plays its attack (%s)" % slime.anim.animation)
	slime.ai_enabled = false
	slime.die()
	var gone := await _until_freed(slime, 240)
	_check(gone, "SPINE RULES: a Spine monster dies and is freed like any other")
	# 不做场景的怪: 出招的动作对到 cast 上, 它的 sfx:hit 事件到了放音效
	_use_monster_spine("slime", null, {"id": "spine_slime", "spine": {"file": SPINE_SLIME, "anims": {"attack": "cast"}}, "no_scene": true})
	var bare := MonsterDB.spawn("spine_slime")
	if bare == null:
		_check(false, "SPINE RULES: a scene-less monster with a skeleton can be spawned - the rest of this test needs it")
		await _drop(main)
		_real_monsters()
		_real_jobs()
		return
	bare.ai_enabled = false
	_room(main).world.add_child(bare)
	bare.position = _at(main, Vector2(560.0, 464.0))
	await _step(3)
	_check(bare.anim.is_spine() and bare.get_node_or_null("Visual/Spine") != null and bare.get_node_or_null("Visual/Anim") is AnimatedSprite2D
		and bare.get_child(0).name == "Shadow" and bare.get_child(0).get_script() == Entity.SHADOW_SCRIPT and bare.get_child(1).name == "Visual" and bare.tag != null,
		"SPINE RULES: a scene-less monster builds its own picture when it enters the tree - the shadow first, then Visual with the Spine node")
	_check(bare.bounds.size.x > 10.0 and bare.bounds.size.y > 10.0, "SPINE RULES: the bare monster's bounds are measured (%s)" % str(bare.bounds.size))
	_check(bare._spine.node.get("normal_material") == bare._flash_mat and bare._sprite_anim.sprite.material == bare._flash_mat,
		"SPINE RULES: … and both of its pictures (the skeleton, the sprite it would fall back to) carry its flash material")
	events.clear()
	battle.anim_event.connect(func(e: Entity, name: String) -> void: events.append([e, name]))   # 这是第二次生成的主场景, 重新接上
	bare.start_attack(bare.attack)
	await _step(2)
	_check(events.is_empty() and bare.anim.animation == &"attack", "SPINE RULES: the cast animation starts (its event is at 0.3 s - not yet)")
	await _step(20)
	_check(events == [[bare, "hit"]] and _heard("hit"), "SPINE RULES: a move mapped onto cast fires the cast animation's sfx:hit event and the sound plays (%s)" % [events])
	bare.queue_free()
	_use_monster_spine("slime", null, {"id": "spine_clone", "spine": {"file": SPINE_HERO}, "no_scene": true, "ally": true})
	var ally := MonsterDB.spawn("spine_clone")
	ally.ai_enabled = false
	_room(main).world.add_child(ally)
	ally.position = _at(main, Vector2(300.0, 464.0))
	await _step(3)
	_check(ally is Summon and ally.anim.is_spine() and ally.tag == null, "SPINE RULES: a scene-less summon is a Spine character with no tag (Summon.call_ gives it its team, as for any summon)")
	ally.queue_free()
	_real_monsters()
	await _step(2)
	_check(MonsterDB.errors.is_empty() and not MonsterDB.has("spine_slime") and MonsterDB.monster("slime").spine.is_empty(), "SPINE RULES: the real monster table is back after the test one")
	await _drop(main)
	_real_jobs()
	_check(JobDB.errors.is_empty() and SkillDB.errors.is_empty() and JobDB.body("swordsman").is_empty(), "SPINE RULES: the real class table is back after the test one")
	# 真的配置: 人物还是精灵图(别的测试都靠它)
	main = await _spawn_main()
	player = _player(main)
	_check(not player.anim.is_spine() and player.anim is SpriteAnim and player.anim.sprite.sprite_frames != null and player._spine == null, "SPINE RULES: with the real tables the player is the sprite character again")
	await _drop(main)

## 一张图当怪物的画面(任务 65): 配置——picture 的写法和校验(PictureAnim.parse)、怪物表怎么读它
## (不用做场景 / 做了场景的留着当退路 / 图坏了 / 和 Spine 都写了只用 Spine)。装没装 Spine 的运行库都跑
func _test_picture_config() -> void:
	MonsterDB.ensure_loaded()
	var fail := func(msg: String) -> void: _pic_errs.append(msg)
	# --- 一段路径 = 只有 image 的对象, 别的键都按不写算
	_pic_errs = []
	var spec := PictureAnim.parse(MOTH_PNG, "x 的 picture", fail)
	_check(not spec.is_empty() and _pic_errs.is_empty() and spec.path == MOTH_PNG and spec.texture is Texture2D and (spec.texture as Texture2D).get_size() == Vector2(440, 330)
		and spec.scale == Vector2.ONE and spec.offset == Vector2.ZERO and not spec.flip and spec.motion == "ground" and spec.lift == 0.0 and not spec.has("bounds") and spec.size() == 7,
		"PICTURE CONFIG: a bare path is a block with only image - the picture loads (440 x 330), scale 1, no offset / flip, on the ground, no lift, no fixed box")
	_pic_errs = []
	spec = PictureAnim.parse({"image": MOTH_PNG, "scale": 0.5, "offset": [3, 4], "flip": true, "motion": "fly", "lift": 110, "bounds": [-66, -219, 132, 219]}, "x 的 picture", fail)
	_check(not spec.is_empty() and _pic_errs.is_empty() and spec.scale == Vector2(0.5, 0.5) and spec.offset == Vector2(3, 4) and spec.flip and spec.motion == "fly"
		and spec.lift == 110.0 and spec.bounds == Rect2(-66, -219, 132, 219) and spec.size() == 8, "PICTURE CONFIG: every key reads in - scale / offset / flip / motion / lift / a fixed box")
	# --- 读不出图: 各报一条, 这一块当没写
	var fatal := [[5, "要是一段路径, 或者一个对象"], [{"image": "res://assets/monsters/sylvana/nope.png"}, "存在的路径"], [{"image": 5}, "存在的路径"],
		[{"image": "res://scripts/entity.gd"}, "读不出一张图"]]
	for row: Array in fatal:
		_pic_errs = []
		var got := PictureAnim.parse(row[0], "x 的 picture", fail)
		_check(got.is_empty() and _pic_errs.size() == 1 and (_pic_errs[0] as String).contains(row[1]),
			"PICTURE CONFIG: a block without a readable picture counts as not written, one error - %s" % str(row[0]))
	# --- 别的键写坏了: 报一条, 这一个键当没写, 图和别的键都留着
	var bent := [
		["scale", 0, "scale 要是大于 0 的数", "scale", Vector2.ONE],
		["scale", "0.5", "scale 要是大于 0 的数", "scale", Vector2.ONE],
		["offset", [1], "offset 要是", "offset", Vector2.ZERO],
		["offset", "x", "offset 要是", "offset", Vector2.ZERO],
		["flip", 1, "flip 要是", "flip", false],
		["motion", "swim", "motion 只能是", "motion", "ground"],
		["motion", 3, "motion 只能是", "motion", "ground"],
		["lift", -5, "lift 要是", "lift", 0.0],
		["lift", "5", "lift 要是", "lift", 0.0],
		["bounds", [1, 2, 0, 5], "bounds 要是", "bounds", null],
		["bounds", [1, 2, 3], "bounds 要是", "bounds", null],
		["bounds", "x", "bounds 要是", "bounds", null],
	]
	var bent_ok := true
	var bent_detail := ""
	for row: Array in bent:
		_pic_errs = []
		var raw := {"image": MOTH_PNG}
		raw[row[0]] = row[1]
		spec = PictureAnim.parse(raw, "x 的 picture", fail)
		var one: bool = not spec.is_empty() and spec.path == MOTH_PNG and _pic_errs.size() == 1 and (_pic_errs[0] as String).contains(row[2]) \
			and (not spec.has(row[3]) if row[4] == null else spec[row[3]] == row[4])
		if not one:
			bent_detail = "  %s = %s: %d errors %s, now %s" % [row[0], str(row[1]), _pic_errs.size(), str(_pic_errs), str(spec.get(row[3], "<none>"))]
		bent_ok = bent_ok and one
	_check(bent_ok, "PICTURE CONFIG: a key written wrong is reported once and counts as not written - the picture and the other keys stay%s" % bent_detail)
	_pic_errs = []
	spec = PictureAnim.parse({"image": MOTH_PNG, "nope": 1}, "x 的 picture", fail)
	_check(not spec.is_empty() and _pic_errs.size() == 1 and (_pic_errs[0] as String).contains("不认识的字段 'nope'"), "PICTURE CONFIG: an unknown key is reported, the block is kept")
	_pic_errs = []
	spec = PictureAnim.parse({"image": MOTH_PNG, "scale": 0, "offset": [1], "flip": 1, "motion": "swim", "lift": -1, "bounds": [0, 0, 0, 1], "nope": 1}, "x 的 picture", fail)
	_check(not spec.is_empty() and _pic_errs.size() == 7 and spec.scale == Vector2.ONE and spec.offset == Vector2.ZERO and not spec.flip and spec.motion == "ground"
		and spec.lift == 0.0 and not spec.has("bounds"), "PICTURE CONFIG: seven keys wrong at once - seven errors, each of them counts as not written")
	_pic_errs = []
	spec = PictureAnim.parse({"image": MOTH_PNG, "lift": 0, "flip": false, "scale": 1}, "x 的 picture", fail)
	_check(not spec.is_empty() and _pic_errs.is_empty(), "PICTURE CONFIG: lift 0 / flip false / scale 1 written out are fine")

	# --- 真的怪物表: 任务 65 的 32 种和射手变体（缺省复用 sporeling）, 图是 assets/monsters/sylvana/<id>.png 的 2 倍图(scale 0.5), 都不做场景; 悬空的才写了 lift
	var pictured: Array = []
	var real_ok := MonsterDB.errors.is_empty() and MonsterDB.KEYS.has("picture")
	for id in MonsterDB.ids():
		var def := MonsterDB.monster(id)
		if def.picture.is_empty():
			real_ok = real_ok and def.scene.begins_with("res://scenes/")
			continue
		pictured.append(id)
		var picture_id: String = "sporeling" if id == "backliner" else SYL_PICTURES.get(id, id)
		real_ok = real_ok and def.scene == "" and def.spine.is_empty() and str(def.picture.path) == "res://assets/monsters/sylvana/%s.png" % picture_id and def.picture.texture != null \
			and def.picture.scale == Vector2(0.5, 0.5) and def.picture.offset == Vector2.ZERO and not def.picture.flip and not def.picture.has("bounds") \
			and PictureAnim.MOTIONS.has(def.picture.motion) and ((def.picture.motion == "fly") == (def.picture.lift > 0.0))
	pictured.sort()
	var want: Array = PICTURE_KINDS.duplicate()
	want.append("backliner")
	want.append_array(SYL_PICTURES.keys())
	want.sort()
	_check(real_ok and pictured == want, "PICTURE CONFIG: in the real table the 32 originals, five specialists and the shooter variant use pictures (2x, scale 0.5, no scene) and only the flyers have a lift; the old kinds keep their scenes  %d pictured" % pictured.size())

	# --- 做了场景的怪写了 picture: 场景留着当退路
	_use_monster_picture("slime", MOTH_PNG)
	_check(MonsterDB.errors.is_empty() and str(MonsterDB.monster("slime").picture.path) == MOTH_PNG and MonsterDB.monster("slime").scene == "res://scenes/slime.tscn"
		and MonsterDB.monster("ogre").picture.is_empty(), "PICTURE CONFIG: a monster with a scene and a picture keeps the scene as the fallback; other monsters are untouched")
	# 不做场景的怪: 默认路径上没有文件 -> scene 清空, 生成光杆节点
	_use_monster_picture("slime", null, {"id": "pic_slime", "picture": MOTH_PNG, "no_scene": true})
	_check(MonsterDB.errors.is_empty() and MonsterDB.has("pic_slime") and MonsterDB.monster("pic_slime").scene == "" and str(MonsterDB.monster("pic_slime").picture.path) == MOTH_PNG,
		"PICTURE CONFIG: a monster with a picture and no scene file needs no scene - it is spawned as a bare node")
	var bare := MonsterDB.spawn("pic_slime")
	_check(bare != null and not (bare is Summon) and bare.get_node_or_null("Visual") == null, "PICTURE CONFIG: a scene-less picture monster spawns as a bare Monster node (built when it enters the tree)")
	if bare != null:
		bare.free()
	_use_monster_picture("slime", null, {"id": "pic_clone", "picture": MOTH_PNG, "no_scene": true, "ally": true})
	var ally := MonsterDB.spawn("pic_clone")
	_check(ally != null and ally is Summon and MonsterDB.has("pic_clone"), "PICTURE CONFIG: a scene-less summon (ally) with a picture is accepted too - it spawns with the Summon script")
	if ally != null:
		ally.free()
	# 写了场景、场景却不存在: 照旧报错(它是退回精灵图用的那一份, 不因为写了 picture 就不查)
	_use_monster_picture("slime", null, {"id": "pic_gone", "picture": MOTH_PNG, "scene": "res://scenes/nope.tscn"})
	_check(MonsterDB.errors.size() == 1 and _reports(MonsterDB.errors, "场景不存在") and str(MonsterDB.monster("pic_gone").picture.path) == MOTH_PNG,
		"PICTURE CONFIG: a scene that is written down but missing is still reported next to a valid picture block")
	# 图读不出来: 报一条、当没写 -> 不做场景的怪什么画面都没了(和 Spine 一样再报一条)
	_use_monster_picture("slime", null, {"id": "pic_broken", "picture": "res://assets/monsters/sylvana/nope.png", "no_scene": true})
	_check(MonsterDB.errors.size() == 2 and _reports(MonsterDB.errors, "存在的路径") and _reports(MonsterDB.errors, "场景不存在") and MonsterDB.monster("pic_broken").picture.is_empty(),
		"PICTURE CONFIG: a picture that does not exist is reported and dropped - and with the block gone, a scene-less monster has nothing left to show  %s" % str(MonsterDB.errors))
	# spine 和 picture 都写了
	if Art.spine_available():
		_use_monster_picture("slime", null, {"id": "pic_both", "picture": MOTH_PNG, "no_scene": true, "extra": {"spine": {"file": SPINE_SLIME}}})
		_check(MonsterDB.errors.size() == 1 and _reports(MonsterDB.errors, "spine 和 picture 都写了") and MonsterDB.monster("pic_both").picture.is_empty()
			and not MonsterDB.monster("pic_both").spine.is_empty() and MonsterDB.monster("pic_both").scene == "",
			"PICTURE CONFIG: a row with both a skeleton and a picture shows the skeleton only - reported once  %s" % str(MonsterDB.errors))
	else:
		_use_monster_picture("slime", null, {"id": "pic_both", "picture": MOTH_PNG, "no_scene": true, "extra": {"spine": {"file": SPINE_SLIME}}})
		_check(MonsterDB.errors.size() == 1 and _reports(MonsterDB.errors, "没装 Spine 的运行库") and str(MonsterDB.monster("pic_both").picture.path) == MOTH_PNG
			and MonsterDB.monster("pic_both").spine.is_empty() and MonsterDB.monster("pic_both").scene == "",
			"PICTURE CONFIG: without the runtime the spine block of such a row is what gets dropped - the picture stays  %s" % str(MonsterDB.errors))
	# 这一块写坏了
	_use_monster_picture("slime", 5)
	_check(MonsterDB.errors.size() == 1 and _reports(MonsterDB.errors, "要是一段路径, 或者一个对象") and MonsterDB.monster("slime").picture.is_empty() and MonsterDB.monster("slime").scene == "res://scenes/slime.tscn",
		"PICTURE CONFIG: a picture block that is neither a path nor an object is reported - the monster keeps its scene")
	_use_monster_picture("slime", {"image": MOTH_PNG, "nope": 1})
	_check(MonsterDB.errors.size() == 1 and _reports(MonsterDB.errors, "不认识的字段 'nope'") and str(MonsterDB.monster("slime").picture.path) == MOTH_PNG,
		"PICTURE CONFIG: an unknown key in a monster's picture block is reported, the block is kept")
	_real_monsters()
	_check(MonsterDB.errors.is_empty() and not MonsterDB.has("pic_slime") and not MonsterDB.has("pic_clone") and not MonsterDB.has("pic_both") and MonsterDB.monster("slime").picture.is_empty()
		and not MonsterDB.monster("spore_moth").picture.is_empty(), "PICTURE CONFIG: the real monster table is back after the test one")

## 一张图当怪物的画面(任务 65): 规则——节点怎么搭、动作多长 / 循环 / 停在末尾、姿势(呼吸 / 蹦跳 / 前扑 / 往后甩 / 倒下)、朝向镜像、攻速、
## 包围盒(图里非透明的那一块, 底边中点站在脚底上, 悬空的抬高 lift, 不跟着姿势走), 真的怪进了场景树 / 挨打 / 倒地 / 起身 / 出手 / 死亡 / 换画面
func _test_picture_anim() -> void:
	# --- 手搭的一个(不在场景里): 600 x 400 的图上只有左边一半(x 0 ~ 300)、整个高度是不透明的一块(左右不对称: 翻没翻看得出), 画成一半大(整幅 300 x 200, 不透明的一块 150 x 200)
	var img := Image.create(600, 400, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(0, 0, 300, 400), Color(1.0, 1.0, 1.0, 1.0))
	var tex := ImageTexture.create_from_image(img)
	var spec := {"path": "probe", "texture": tex, "scale": Vector2(0.5, 0.5), "offset": Vector2.ZERO, "flip": false, "motion": "ground", "lift": 0.0}
	var host := Node2D.new()
	add_child(host)
	_check(PictureAnim.create(host, {}) == null and PictureAnim.create(null, spec) == null and PictureAnim.create(host, {"path": "probe"}) == null,
		"PICTURE ANIM: nothing comes of an empty block, no host or a block without a picture")
	var pic := PictureAnim.create(host, spec)
	if pic == null:
		_check(false, "PICTURE ANIM: a picture block builds its nodes - the rest of this test needs it")
		host.free()
		return
	_check(pic.mirror.get_parent() == host and pic.mirror.name == "Picture" and pic.pose.get_parent() == pic.mirror and pic.pose.name == "Pose"
		and pic.sprite.get_parent() == pic.pose and pic.sprite.name == "Image" and pic.bounds.get_parent() == host and pic.bounds.get_space_node() == host,
		"PICTURE ANIM: under the Visual: a mirror node (facing) -> a pose node (moved / turned / stretched) -> the image, plus the node that measures the box")
	_check(pic.sprite.texture == tex and not pic.sprite.centered and pic.sprite.scale == Vector2(0.5, 0.5) and pic.sprite.position == Vector2(-150.0, -200.0),
		"PICTURE ANIM: the image is drawn at half its size with its bottom centre on the pivot (the foot): - half width / - full height")
	_check(pic.mirror.position == Vector2.ZERO and pic.mirror.scale == Vector2.ONE and pic.pose.position == Vector2.ZERO and pic.pose.rotation == 0.0 and pic.pose.scale == Vector2.ONE,
		"PICTURE ANIM: fresh from the box nothing is moved, turned or stretched")
	_check(pic.rest_bounds() == Rect2(-150, -200, 150, 200) and pic.bounds.get_local_rect() == Rect2(-150, -200, 150, 200),
		"PICTURE ANIM: the hurt box is the opaque part of the picture, in the Visual's space (origin = foot): 150 x 200, standing to the left of the pivot")
	_check(pic.is_picture() and not pic.is_spine() and pic.has_animation(&"attack") and pic.has_animation(&"nope") and pic.preview_texture() == tex and not EntityAnim.new().is_picture(),
		"PICTURE ANIM: a picture can draw any action; its preview is the picture itself; the bare EntityAnim is no picture")
	# --- 时长: 循环的 / 播一遍的
	_check(is_equal_approx(pic.length("idle"), 1.8) and is_equal_approx(pic.length("jump"), 1.8) and is_equal_approx(pic.length("fall"), 1.8) and is_equal_approx(pic.length("dash"), 1.8)
		and is_equal_approx(pic.length("move"), 0.5) and is_equal_approx(pic.length("hurt"), 0.3) and is_equal_approx(pic.length("down"), 0.5) and is_equal_approx(pic.length("get_up"), 0.45)
		and is_equal_approx(pic.length("dead"), 0.6) and is_equal_approx(pic.length("attack"), 0.4) and is_equal_approx(pic.length("cast"), 0.4),
		"PICTURE ANIM: lengths - idle / jump / fall / dash breathe for 1.8 s, a step bounces for 0.5 s, hurt 0.3 / down 0.5 / get up 0.45 / dead 0.6, a move 0.4 when there is no entity to ask")
	pic.play(&"idle")
	_check(pic.animation == &"idle" and pic.progress() == 0.0 and pic.is_playing() and not pic.is_paused(), "PICTURE ANIM: play() starts the action at its head, running")
	pic.step(0.45)
	_check(is_equal_approx(pic.progress(), 0.25) and pic.pose.scale.is_equal_approx(Vector2(0.991996, 1.012)) and pic.pose.position == Vector2.ZERO and pic.pose.rotation == 0.0,
		"PICTURE ANIM: idle a quarter of the way: breathing - 1.2% taller, a little narrower, nothing moved or turned")
	pic.step(0.9)
	_check(is_equal_approx(pic.progress(), 0.75) and pic.pose.scale.is_equal_approx(Vector2(1.008, 0.988)), "PICTURE ANIM: … three quarters of the way the other way round")
	pic.step(0.45)
	var lapped: bool = is_equal_approx(pic.progress(), 0.0) and pic.is_playing()
	pic.step(0.45)
	_check(lapped and is_equal_approx(pic.progress(), 0.25) and pic.pose.scale.is_equal_approx(Vector2(0.991996, 1.012)),
		"PICTURE ANIM: … a looping action never stops - a whole lap is back at the head, and the lap after that is the same again (%.3f)" % pic.progress())
	# 播一遍的: 停在末尾
	pic.play(&"hurt")
	pic.step(0.15)
	_check(is_equal_approx(pic.progress(), 0.5) and pic.pose.position.x == -5.0 and absf(pic.pose.position.y + 150.0 * sin(deg_to_rad(3.5))) < 0.001 and is_equal_approx(pic.pose.rotation, -deg_to_rad(3.5)),
		"PICTURE ANIM: hurt half way: pushed back 5 (of 10) and leaning back 3.5 degrees (of 7), lifted so the low corner stays on the ground")
	pic.step(1.0)
	_check(is_equal_approx(pic.progress(), 1.0) and pic.pose.position == Vector2.ZERO and pic.pose.rotation == 0.0 and pic.is_playing(),
		"PICTURE ANIM: played once it holds on the end - nothing left of the recoil - and still counts as playing")
	pic.step(1.0)
	_check(is_equal_approx(pic.progress(), 1.0), "PICTURE ANIM: … stepping a finished action does not move it")
	pic.play(&"hurt")
	_check(pic.progress() == 0.0 and pic.pose.position.x == -10.0, "PICTURE ANIM: … play() of the finished action starts it over (full recoil at the head)")
	pic.step(0.03)
	var before: float = pic.progress()
	pic.play(&"hurt")
	_check(is_equal_approx(pic.progress(), before), "PICTURE ANIM: … while it is still running, play() of the same action does not restart it")
	pic.pause()
	pic.step(0.2)
	_check(pic.is_paused() and not pic.is_playing() and is_equal_approx(pic.progress(), before), "PICTURE ANIM: pause() freezes it")
	pic.resume()
	pic.speed_scale = 2.0
	pic.step(0.1)
	_check(not pic.is_paused() and is_equal_approx(pic.progress(), (0.03 + 0.2) / 0.3), "PICTURE ANIM: resume() thaws it; at speed_scale 2 a step advances the action twice as far")
	pic.speed_scale = 1.0
	pic.pause()
	pic.play(&"move")
	_check(not pic.is_paused(), "PICTURE ANIM: play() lifts the pause too, as for every EntityAnim")
	# --- 姿势(朝右: 正的 = 向前 / 向前倾)
	pic.set_progress(0.25)
	_check(pic.pose.position.x == 0.0 and absf(pic.pose.position.y + 7.0 + 150.0 * sin(deg_to_rad(3.0))) < 0.001 and is_equal_approx(pic.pose.rotation, deg_to_rad(3.0))
		and pic.pose.scale.is_equal_approx(Vector2.ONE), "PICTURE ANIM: walking bounces - 3.5% of the picture's height (7 here) at the top of each step, tipped 3 degrees forward; a tipped picture is lifted by half its width x sin(lean) so its low corner stays on the ground")
	pic.set_progress(0.5)
	_check(pic.pose.position.x == 0.0 and absf(pic.pose.position.y + 150.0 * sin(deg_to_rad(3.0))) < 0.001 and pic.pose.scale.is_equal_approx(Vector2(1.04, 0.95)),
		"PICTURE ANIM: … landing (half way): squashed 5% / stretched 4% sideways, on the ground, tipped as before")
	pic.set_progress(0.75)
	var top_again: bool = pic.pose.position.x == 0.0 and absf(pic.pose.position.y + 7.0 + 150.0 * sin(deg_to_rad(3.0))) < 0.001 and pic.pose.scale.is_equal_approx(Vector2.ONE)
	_check(top_again, "PICTURE ANIM: … and three quarters of the way it is at the top of the next hop again")
	pic.play(&"attack")
	pic.set_progress(0.0)
	_check(pic.pose.position == Vector2.ZERO and pic.pose.rotation == 0.0 and pic.pose.scale.is_equal_approx(Vector2.ONE), "PICTURE ANIM: at the head of a move nothing has happened yet")
	pic.set_progress(0.5)
	_check(pic.pose.position.x == 24.0 and absf(pic.pose.position.y + 150.0 * sin(deg_to_rad(9.0))) < 0.001 and is_equal_approx(pic.pose.rotation, deg_to_rad(9.0))
		and pic.pose.scale.is_equal_approx(Vector2(1.04, 0.97)), "PICTURE ANIM: mid-move a walker lunges 8% of the picture's width forward (24 here), tipped 9 degrees, a little squashed")
	pic.play(&"down")
	pic.set_progress(0.5)
	_check(is_equal_approx(pic.progress(), 0.5) and is_equal_approx(pic.pose.rotation, -deg_to_rad(63.75)), "PICTURE ANIM: down half way it has fallen 63.75 of the 85 degrees - fast at first")
	pic.set_progress(1.0)
	_check(is_equal_approx(pic.progress(), 1.0) and is_equal_approx(pic.pose.rotation, -deg_to_rad(85.0)) and pic.rest_bounds() == Rect2(-150, -200, 150, 200),
		"PICTURE ANIM: … the end of down (where a knocked-down body is put at once) is lying almost flat - and the box is still the standing one")
	pic.play(&"get_up")
	pic.set_progress(0.0)
	var at_foot: bool = is_equal_approx(pic.pose.rotation, -deg_to_rad(85.0))
	pic.set_progress(0.5)
	var halfway: bool = absf(pic.pose.rotation + deg_to_rad(85.0) * 0.25) < 0.0001
	pic.set_progress(1.0)
	_check(at_foot and halfway and pic.pose.rotation == 0.0, "PICTURE ANIM: get up runs the other way - upright at the end, a quarter of the lean left half way")
	# --- plant(扎在地上): 走的时候左右摆, 出招先往后甩再往前抽, 倒下没那么平
	var plant_spec: Dictionary = spec.duplicate(true)
	plant_spec["motion"] = "plant"
	var plant := PictureAnim.create(host, plant_spec)
	plant.play(&"idle")
	plant.set_progress(0.25)
	_check(is_equal_approx(plant.pose.rotation, deg_to_rad(2.0)) and plant.pose.scale.is_equal_approx(Vector2(1.0, 1.012)) and plant.pose.position.x == 0.0,
		"PICTURE ANIM: a plant standing sways 2 degrees and breathes taller (a quarter of the way)")
	plant.play(&"move")
	plant.set_progress(0.25)
	_check(plant.pose.position.x == 2.0 and absf(plant.pose.position.y + 3.0 + 150.0 * sin(deg_to_rad(7.0))) < 0.001 and is_equal_approx(plant.pose.rotation, deg_to_rad(7.0)),
		"PICTURE ANIM: a plant sways as it creeps - 7 degrees, 2 forward and 3 up at the top of the sway")
	plant.play(&"attack")
	plant.set_progress(0.15)
	_check(is_equal_approx(plant.pose.rotation, -deg_to_rad(6.0)) and absf(plant.pose.position.x - 7.2 * sin(PI * 0.15)) < 0.001,
		"PICTURE ANIM: a plant's move whips back first - 6 degrees back 15 hundredths in (the first 30 hundredths are the wind-up)")
	plant.set_progress(0.65)
	_check(is_equal_approx(plant.pose.rotation, deg_to_rad(16.0)) and absf(plant.pose.position.x - 7.2 * sin(PI * 0.65)) < 0.001,
		"PICTURE ANIM: … then lashes forward - 16 degrees at its height (65 hundredths in); it only creeps 3 tenths of the lunge")
	plant.play(&"down")
	plant.set_progress(1.0)
	_check(is_equal_approx(plant.pose.rotation, -deg_to_rad(70.0)), "PICTURE ANIM: a plant topples to 70 degrees, not flat like a walker")
	# --- fly(悬在半空): 上下浮 / 前倾着飞 / 俯冲, 整幅抬高 lift
	var fly_spec: Dictionary = spec.duplicate(true)
	fly_spec["motion"] = "fly"
	fly_spec["lift"] = 110.0
	var fly := PictureAnim.create(host, fly_spec)
	_check(fly.mirror.position == Vector2(0.0, -110.0) and fly.rest_bounds() == Rect2(-150, -310, 150, 200) and fly.bounds.get_local_rect() == Rect2(-150, -310, 150, 200),
		"PICTURE ANIM: a flyer hangs lift above the ground - the picture and its hurt box both, measured from the foot that stays on the ground")
	fly.play(&"idle")
	fly.set_progress(0.25)
	_check(fly.pose.position == Vector2(0.0, -5.0) and is_equal_approx(fly.pose.rotation, 0.0), "PICTURE ANIM: hovering: 5 up a quarter of the way, not turning there")
	fly.set_progress(0.5)
	_check(fly.pose.position.is_equal_approx(Vector2(0.0, 0.0)) and is_equal_approx(fly.pose.rotation, -deg_to_rad(2.0)), "PICTURE ANIM: … level half way, tipped 2 degrees back")
	fly.set_progress(0.75)
	_check(fly.pose.position == Vector2(0.0, 5.0), "PICTURE ANIM: … 5 down three quarters of the way")
	fly.play(&"move")
	fly.set_progress(0.25)
	_check(fly.pose.position == Vector2(0.0, -9.0) and is_equal_approx(fly.pose.rotation, deg_to_rad(9.0)), "PICTURE ANIM: flying on: bobbing nearly twice as far (9) and tipped 5 + 4 degrees forward")
	fly.set_progress(0.75)
	_check(fly.pose.position == Vector2(0.0, 9.0) and is_equal_approx(fly.pose.rotation, deg_to_rad(1.0)), "PICTURE ANIM: … and back: 9 down, 5 - 4 degrees")
	fly.play(&"attack")
	fly.set_progress(0.5)
	_check(fly.pose.position.is_equal_approx(Vector2(33.6, 0.0)) and is_equal_approx(fly.pose.rotation, deg_to_rad(12.0)) and fly.pose.scale.is_equal_approx(Vector2.ONE),
		"PICTURE ANIM: a flyer's move darts 1.4 times as far (33.6), tipped 12 degrees - never lifted to keep a corner off the ground, never squashed")
	# --- 蹦跳 / 前扑按图的大小算, 有下限 / 上限
	var small_spec: Dictionary = spec.duplicate(true)
	small_spec["scale"] = Vector2(0.1, 0.1)
	var small := PictureAnim.create(host, small_spec)
	small.play(&"move")
	small.set_progress(0.25)
	var small_hop: float = small.pose.position.y
	small.play(&"attack")
	small.set_progress(0.5)
	_check(absf(small_hop + 4.0 + 30.0 * sin(deg_to_rad(3.0))) < 0.001 and small.pose.position.x == 8.0 and small.rest_bounds() == Rect2(-30, -40, 30, 40),
		"PICTURE ANIM: a tiny picture (60 x 40, its block 30 x 40) still hops 4 and lunges 8 - the floor")
	var big_spec: Dictionary = spec.duplicate(true)
	big_spec["scale"] = Vector2(2.0, 2.0)
	var big := PictureAnim.create(host, big_spec)
	big.play(&"move")
	big.set_progress(0.25)
	var big_hop: float = big.pose.position.y
	big.play(&"attack")
	big.set_progress(0.5)
	_check(absf(big_hop + 14.0 + 600.0 * sin(deg_to_rad(3.0))) < 0.001 and big.pose.position.x == 48.0 and big.rest_bounds() == Rect2(-600, -800, 600, 800),
		"PICTURE ANIM: a huge one (1200 x 800) hops no more than 14 and lunges no more than 48 - the ceiling")
	# --- 朝向: 镜像节点取负 = 翻过去, 包围盒以脚底为轴跟着镜像
	pic.play(&"idle")
	pic.set_facing(-1)
	_check(pic.mirror.scale.x == -1.0 and pic.is_flipped() and pic.rest_bounds() == Rect2(0, -200, 150, 200) and pic.bounds.get_local_rect() == Rect2(0, -200, 150, 200),
		"PICTURE ANIM: facing left turns the picture node over (scale.x = -1) - the box mirrors with it around the foot")
	pic.set_facing(1)
	_check(pic.mirror.scale.x == 1.0 and not pic.is_flipped() and pic.rest_bounds() == Rect2(-150, -200, 150, 200), "PICTURE ANIM: … facing right is the picture as drawn")
	# flip(图本来朝左)/ offset(朝右时 x 向前, 翻过去跟着反)
	var flipped_spec: Dictionary = spec.duplicate(true)
	flipped_spec["flip"] = true
	flipped_spec["offset"] = Vector2(3, 4)
	var flipped := PictureAnim.create(host, flipped_spec)
	_check(flipped.mirror.scale.x == -1.0 and flipped.is_flipped() and flipped.mirror.position == Vector2(-3.0, 4.0) and flipped.rest_bounds() == Rect2(-3.0, -196.0, 150.0, 200.0),
		"PICTURE ANIM: flip: true = the picture was drawn facing left - it is shown turned over, facing right; the offset is in facing space (3 forward = 3 to the left now)")
	flipped.set_facing(-1)
	_check(flipped.mirror.scale.x == 1.0 and not flipped.is_flipped() and flipped.mirror.position == Vector2(3.0, 4.0) and flipped.rest_bounds() == Rect2(-147.0, -196.0, 150.0, 200.0),
		"PICTURE ANIM: … and told to face left it is drawn as it is, its forward offset to the right")
	# 写了 bounds 的: 一直是那一块(姿势不碰它, 转身镜像)
	var fixed_spec: Dictionary = spec.duplicate(true)
	fixed_spec["bounds"] = Rect2(-30, -219, 132, 219)
	var fixed := PictureAnim.create(host, fixed_spec)
	_check(fixed.bounds.fixed_rect == Rect2(-30, -219, 132, 219) and fixed.bounds.get_local_rect() == Rect2(-30, -219, 132, 219),
		"PICTURE ANIM: with bounds written the box is that rect, not the picture's (the picture's own box can still be read: %s)" % str(fixed.rest_bounds()))
	fixed.play(&"move")
	fixed.set_progress(0.25)
	fixed.set_facing(-1)
	_check(fixed.bounds.get_local_rect() == Rect2(-102.0, -219.0, 132.0, 219.0) and fixed.rest_bounds() == Rect2(0, -200, 150, 200),
		"PICTURE ANIM: … the written box ignores the pose; facing left mirrors it around the foot like any box")
	# 没有图可量的: 退回默认的那一块
	var probe := PictureBoundsProvider.new()
	var no_image: bool = probe.get_local_rect() == probe.fallback_rect
	probe.picture = PictureAnim.new()
	no_image = no_image and probe.picture.rest_bounds() == Rect2() and probe.get_local_rect() == probe.fallback_rect
	_check(no_image, "PICTURE ANIM: a bounds node with no picture - or a PictureAnim that holds none - falls back to the default box")
	probe.free()
	# 放掉: 节点没了, 这一个不能再用了
	var old_mirror: Node2D = pic.mirror
	pic.dispose()
	var freed: bool = pic.mirror == null and pic.pose == null and pic.sprite == null and pic.bounds == null
	await get_tree().process_frame
	_check(freed and not is_instance_valid(old_mirror) and host.get_node_or_null("Picture") == null, "PICTURE ANIM: dispose() frees its nodes - the mirror node is gone from the host")
	host.free()

	# --- 真的怪(不做场景的那种)进了场景树
	var main := await _spawn_main()
	var battle: BattleSpace = main.get_node("Battle")
	var player := _player(main)
	_pacify(main)
	var moth := _spawn_monster(main, "spore_moth", Vector2(560.0, 464.0))
	await _step(3)
	if not moth.anim.is_picture():
		_check(false, "PICTURE RULES: a monster whose row has a picture wears it - the rest of this test needs it")
		await _drop(main)
		return
	var m: PictureAnim = moth.anim
	var foot: Vector2 = moth.global_position
	_check(m == moth._picture and m.owner_entity == moth and moth.bounds_provider is PictureBoundsProvider and moth.bounds_provider == m.bounds
		and moth.get_node_or_null("Visual/Picture/Pose/Image") == m.sprite and moth.get_node_or_null("Visual/Anim") is AnimatedSprite2D and not moth._sprite_anim.sprite.visible
		and moth.get_child(0).name == "Shadow" and moth.get_child(1).name == "Visual" and moth.tag != null,
		"PICTURE RULES: a scene-less monster builds its own picture when it enters the tree - the shadow first, then Visual with the picture nodes; the sprite it would fall back on is hidden")
	_check(m.sprite.texture == MonsterDB.monster("spore_moth").picture.texture and m.sprite.material == moth._flash_mat and moth._sprite_anim.sprite.material == moth._flash_mat
		and m.animation == &"idle" and m.speed_scale == 1.0, "PICTURE RULES: … it draws with its own picture and its flash material (hit flash / freeze tint go through it), standing idle at normal speed")
	_check(m.mirror.position == Vector2(0.0, -110.0) and absf(moth.bounds.size.x - 220.0) < 2.0 and absf(moth.bounds.size.y - 135.0) < 2.0
		and absf(moth.bounds.end.y - (foot.y - 110.0)) < 0.5 and absf(moth.bounds.get_center().x - foot.x) < 1.0 and moth.body_band().is_equal_approx(Vector2(110.0, 245.0))
		and moth.visual.global_position.y == foot.y, "PICTURE RULES: the moth's box is its picture's opaque part (220 x 135) hanging 110 above its foot - body band 110 ~ 245, the pivot itself on the ground")
	var local: Rect2 = moth.bounds_provider.get_local_rect()
	m.play(&"move")
	m.set_progress(0.25)
	var still: bool = moth.bounds_provider.get_local_rect() == local
	m.play(&"down")
	m.set_progress(1.0)
	still = still and moth.bounds_provider.get_local_rect() == local
	m.play(&"idle")
	await _step(2)
	_check(still and local == Rect2(-110.0, -245.0, 220.0, 135.0) and moth.bounds.size == Vector2(220.0, 135.0), "PICTURE RULES: bouncing or lying does not move the box - it is always the standing picture's (%s)" % str(moth.bounds.size))
	moth.facing = -1
	await _step(2)
	_check(m.mirror.scale.x == -1.0 and absf(moth.bounds.size.y - 135.0) < 2.0 and absf(moth.bounds.end.y - (foot.y - 110.0)) < 0.5 and absf(moth.bounds.get_center().x - foot.x) < 1.0,
		"PICTURE RULES: facing left turns the picture over; the box stays where it was (the moth is drawn symmetrical)")
	moth.facing = 1
	# 出招: 动作 = 这一招的 anim, 长度 = 这一招的时长, 快慢 = 这一招的攻速; 出招中身体冻在出招那一刻
	var stand_box: Rect2 = moth.bounds
	moth.start_attack(moth.attack)
	_check(moth.state == Entity.State.ATTACK and m.animation == StringName(moth.attack.anim) and is_equal_approx(m.length(moth.attack.anim), moth.attack.duration) and m.speed_scale == moth.attack.speed,
		"PICTURE RULES: attacking plays the move's own action for the move's own duration (%.2f s) at its speed" % m.length(moth.attack.anim))
	await _step(9)
	_check(moth.state == Entity.State.ATTACK and moth.bounds.size == stand_box.size and moth.bounds.position == stand_box.position and m.progress() > 0.0,
		"PICTURE RULES: … the picture lunges (%.0f forward), the box does not budge" % m.pose.position.x)
	moth._enter_state(Entity.State.IDLE)
	await _step(2)
	_check(m.animation == &"idle" and m.speed_scale == 1.0 and is_equal_approx(m.length("attack"), 0.4),
		"PICTURE RULES: … back to idle at normal speed; outside the move the action is the plain 0.4 again (asked of the entity only while it attacks)")
	# 人物的第一刀够得着悬空的它(受击框 110 ~ 245, 刀的判定 38 ~ 290); 只扫脚边的矮招够不着
	moth.global_position = _at(main, Vector2(560.0, 464.0))
	player.global_position = _at(main, Vector2(400.0, 464.0))
	player.facing = 1
	player.velocity = Vector2.ZERO
	await _step(2)
	var low := Hitbox.new(player, AttackDef.make({"box": Rect2(0.0, 0.0, 340.0, 60.0)}))
	_check(not low.reaches(moth) and not low.overlaps_height(moth.body_band()) and low.ground.meets_circle(player.global_position, 1, moth.global_position, moth.circle_radius()),
		"PICTURE RULES: a low sweep (0 ~ 60 high) reaches the moth's circle on the ground but not its body - the flyer hangs above it")
	var slash := Hitbox.new(player, player.basic_combo[0])
	_check(slash.reaches(moth) and slash.overlaps_height(moth.body_band()), "PICTURE RULES: … while the first slash (38 ~ 290) reaches it")
	var hits: Array = []
	battle.hit_landed.connect(func(_a: Entity, t: Entity, _h: Hitbox, _n: int) -> void: hits.append(t))
	var hp_before: int = moth.hp
	player.start_attack(player.basic_combo[0])
	await _until(func() -> bool: return hits.size() > 0, 40)
	_check(hits == [moth] and moth.hp < hp_before and moth.state == Entity.State.HURT and m.animation == &"hurt"
		and is_equal_approx(m.sprite.material.get_shader_parameter("flash"), 0.36), "PICTURE RULES: the player's slash lands on the hovering moth - it flashes, recoils (hurt) and loses HP")
	# 打倒: 受击 -> 倒在末尾 -> 起身(起身多久 = get_up 的长度 0.45) ; 倒地的受击框不比站着矮
	moth.hp = 500
	hits.clear()
	moth.take_hit(player, Hitbox.new(player, _spine_launch()))
	await _step(1)
	var hurt: StringName = moth.anim.animation
	var landed := await _until(func() -> bool: return moth.state == Entity.State.DOWN, 120)
	_check(hurt == &"hurt" and landed and m.animation == &"down" and is_equal_approx(m.progress(), 1.0) and is_equal_approx(m.pose.rotation, -deg_to_rad(85.0))
		and moth.bounds.size.y >= 135.0 - 0.5, "PICTURE RULES: knocked down it plays hurt, then lies flat on the end of down when it lands (%s %.2f); the box is no flatter than standing" % [m.animation, m.progress()])
	var up := await _until(func() -> bool: return moth.state == Entity.State.GET_UP, 90)
	_check(up and m.animation == &"get_up" and is_equal_approx(moth.hurt_timer, 0.45), "PICTURE RULES: it gets up for the length of its get_up action (0.45 s)")
	# AI 出手 / 死亡
	moth.ai_enabled = true
	var casted := false
	for i in 900:
		await _step(1)
		if moth.state == Entity.State.ATTACK:
			casted = true
			break
	_check(casted and m.animation == StringName(moth.attack_def.anim) and is_equal_approx(m.length(String(moth.attack_def.anim)), moth.attack_def.duration),
		"PICTURE RULES: the monster AI attacking plays that move's action (%s)" % m.animation)
	moth.ai_enabled = false
	moth.die()
	await _step(1)
	var dead_action: StringName = moth.anim.animation
	var gone := await _until_freed(moth, 240)
	_check(dead_action == &"dead" and gone, "PICTURE RULES: a picture monster plays dead and is freed like any other")

	# --- 换画面(同一张什么都不动 / 空 = 退回精灵图 / 再换回来是新的节点)
	moth = _spawn_monster(main, "spore_moth", Vector2(900.0, 464.0))
	await _step(3)
	moth.facing = -1
	var m2: PictureAnim = moth.anim
	var mirror_node: Node2D = m2.mirror
	var bounds_node: Node = m2.bounds
	_check(moth.set_picture(MonsterDB.monster("spore_moth").picture) and moth._picture == m2 and m2.mirror == mirror_node, "PICTURE RULES: setting the same picture again changes nothing")
	_check(not moth.set_picture({}) and moth._picture == null and moth.anim == moth._sprite_anim and moth.anim is SpriteAnim and moth.bounds_provider == moth._sprite_bounds
		and moth._sprite_anim.sprite.visible, "PICTURE RULES: an empty block goes back to the sprite - the placeholder it was born with, shown")
	await _step(2)
	_check(not is_instance_valid(mirror_node) and not is_instance_valid(bounds_node) and moth.get_node_or_null("Visual/Picture") == null, "PICTURE RULES: … the picture's nodes are gone")
	_check(moth.set_picture(MonsterDB.monster("spore_moth").picture) and moth._picture != null and moth._picture != m2 and moth.anim == moth._picture and moth.anim.is_picture()
		and moth.bounds_provider == moth._picture.bounds and not moth._sprite_anim.sprite.visible and moth.anim.animation == &"idle" and moth._picture.sprite.material == moth._flash_mat
		and moth._picture.mirror.scale.x == -1.0,
		"PICTURE RULES: … and setting it again builds new nodes - anim and bounds are the new ones, idle from the head, the flash material handed over, already turned the way the monster faces")
	# 做了场景的怪也能换成一张图(怪物表里写了就是这样: 精灵图那一层藏起来), 再换回精灵图时那一层照旧能播
	var slime := _spawn_monster(main, "slime", Vector2(300.0, 464.0))
	await _step(3)
	var old_anim: SpriteAnim = slime.anim
	_check(slime.set_picture(MonsterDB.monster("spore_moth").picture) and slime.anim is PictureAnim and not slime._sprite_anim.sprite.visible and slime.tag != null,
		"PICTURE RULES: a monster with a scene can wear a picture too - its scene's sprite is hidden, the tag stays")
	_check(not slime.set_picture({}) and slime.anim == old_anim and slime._sprite_anim.sprite.visible and slime._sprite_anim.sprite.is_playing() and slime._sprite_anim.sprite.material == slime._flash_mat,
		"PICTURE RULES: … and an empty block gives it its scene's sprite back - the same SpriteAnim, shown, playing, with its flash material")
	_check(moth._picture_spec() == MonsterDB.monster("spore_moth").picture and not player.anim.is_picture() and player._picture == null and not player.set_picture({}),
		"PICTURE RULES: what a monster wears comes from its row (Monster._picture_spec); the player never is a picture")
	if Art.spine_available():
		# 骨架优先: 现在是 Spine 的不换成一张图(怪物表里两种都写了读配置时就报了, 这里直接调)
		_use_monster_spine("slime", {"file": SPINE_SLIME})
		var boned := _spawn_monster(main, "slime", Vector2(300.0, 464.0))
		await _step(3)
		if boned.anim.is_spine():
			var bones: SpineAnim = boned._spine
			_check(not boned.set_picture(MonsterDB.monster("spore_moth").picture) and boned._picture == null and boned.anim == bones and boned.anim.is_spine(),
				"PICTURE RULES: a monster on a skeleton is not switched to a picture - the skeleton has priority")
		else:
			_check(false, "PICTURE RULES: the slime wears its skeleton - the check after it needs that")
		boned.queue_free()
		_real_monsters()
		await _step(2)
	await _drop(main)

## 一张图当怪物的画面(任务 65): 希尔瓦娜的八个地牢接上了那 32 种——刷怪表 / 精英 / 头目 / 跟班都认得, 每个地牢四种都用上了(孢子温室留着史莱姆 / 食人魔给任务用),
## 都有中文名; 真的走进去, 游戏自己刷出来的怪就是一张图的怪(不用做场景), 头目房刷的是各自的头目
func _test_picture_world() -> void:
	WorldDB.ensure_loaded()
	MonsterDB.ensure_loaded()
	I18n.ensure_loaded()
	var ok := WorldDB.errors.is_empty()
	var where := {}
	var detail := ""
	for id in SYLVANA:
		var d: GameData.DungeonDef = WorldDB.dungeon(id)
		var mine: Array = []
		var classics: Array = []
		for s in d.monsters:
			if SYL_PICTURES.has(s.id):
				continue   # 新增种类的分布、上限和预算由 sylvana 测试验证
			if PICTURE_KINDS.has(s.id):
				mine.append(s.id)
			else:
				classics.append(s.id)
		# 普通房的三种: 两种从头就出 + 精英那一种到了房间的后半段(from 0.3 / 0.35)也出; 精英房就是它
		var one: bool = mine.size() == 3 and d.elites.size() == 1 and d.elites[0].id == mine[2] and not d.boss_minions.is_empty()
		for s in d.elites:
			one = one and PICTURE_KINDS.has(s.id)
			mine.append(s.id)
		for s in d.boss_minions:
			if s.id == "spindle_cap" and id == "forest_trail":
				continue
			one = one and PICTURE_KINDS.has(s.id)
			mine.append(s.id)
		mine.append(d.boss)
		one = one and PICTURE_KINDS.has(d.boss)
		if id == "forest_trail":
			one = one and classics == ["slime", "ogre"]   # Slime Hunt 数史莱姆、Lv.3 的主线要两只食人魔
		else:
			one = one and classics.is_empty()
		for kid in mine:
			one = one and MonsterDB.has(kid) and not MonsterDB.monster(kid).picture.is_empty() and MonsterDB.monster(kid).scene == ""
			one = one and (not where.has(kid) or where[kid] == id)
			where[kid] = id
		if not one:
			detail = "  %s: kinds %s, elites %s, boss %s, other %s" % [id, str(mine), str(d.elites), str(d.boss), str(classics)]
		ok = ok and one
	_check(ok and where.size() == PICTURE_KINDS.size(), "PICTURE WORLD: each of the eight Sylvana dungeons keeps its three original picture kinds in its rooms (the third from 30 ~ 35%% of the way in - it is the elite), a picture boss and picture minions - all 32 kinds, each in one dungeon (the Greenhouse also keeps the slime and the ogre for the quests)%s" % detail)
	# 名字: 每一种都有中文
	var before: String = I18n.current()
	TranslationServer.set_locale("zh_CN")
	var named := true
	var unnamed := ""
	for kid in PICTURE_KINDS:
		var en: String = MonsterDB.monster(kid).display_name
		if I18n.t(en) == en:
			named = false
			unnamed = " " + en
	TranslationServer.set_locale(before)
	_check(named, "PICTURE WORLD: every picture kind's name is translated into Chinese%s" % unnamed)

	# --- 真的走进孢子温室: 游戏自己刷出来的怪就戴着图
	var main := await _spawn()
	var trail := WorldDB.dungeon("forest_trail")
	var real: Array = trail.monsters
	# 普通房的刷怪表临时收成两种一张图的怪(真表里还有史莱姆 / 食人魔, 抽几只不保证都有图), 进了普通房再读回去
	trail.monsters = WorldDB._parse_spawns([{"id": "spore_moth"}, {"id": "sporeling"}], "probe")
	var layout := DungeonLayout.from_cells([Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, -1)], Vector2i(1, 0), BOSS)
	var entered: bool = await _game(main).enter_dungeon(trail, layout, WorldDB.difficulty(0))
	await _settle(main)
	_dungeon(main).jump_to(Vector2i.ZERO)
	await _step(2)
	trail.monsters = real
	_pacify(main)
	var worn := true
	var count := 0
	for m in _room(main).monsters:
		if not is_instance_valid(m):
			continue
		count += 1
		worn = worn and m.anim is PictureAnim and m.anim.is_picture() and m.get_node_or_null("Visual/Anim") != null and not m._sprite_anim.sprite.visible
	_check(entered and count >= 3 and worn, "PICTURE WORLD: walking into a normal room of the Greenhouse - every one of the %d monsters the game spawned on its own wears its picture" % count)
	_dungeon(main).jump_to(BOSS)
	await _step(2)
	_pacify(main)
	var boss: Monster = null
	for m in _room(main).monsters:
		if is_instance_valid(m) and m.rank == Monster.Rank.BOSS:
			boss = m
	# (头目见人就出手: 两帧之后多半已经在出招了——站着 / 走着 / 出招着都算)
	_check(boss != null and boss.def.id == "strangler" and boss.anim is PictureAnim and (boss.anim.animation in [&"idle", &"move"] or boss.state == Entity.State.ATTACK)
		and boss.get_node_or_null("Visual/Picture/Pose/Image") != null,
		"PICTURE WORLD: … the boss room spawns the Greenhouse's boss on its picture (%s)" % (boss.def.id if boss != null else "none"))
	_check(trail.monsters == real and trail.monsters.size() == 6 and trail.boss == "strangler", "PICTURE WORLD: … the dungeon's real table is back afterwards (6 kinds in the Greenhouse)")
	await _drop(main)
