extends Node
## 截图脚本的底座: tests/shots/ 里的每组镜头一个文件, 都继承它(extends "res://tests/capture_base.gd"), 入口 tests/capture.gd 也是。
## 这里放各组共用的东西: 被两个以上的组用到的辅助函数、常量、共用的状态(static var: 各个实例看到的是同一份——输出目录、换回老刷怪表之前记下的真表……)。
## 只伺候一个组的辅助函数跟着那一组走, 在 tests/shots/ 的那个文件里。镜头的说明见入口的文件头。

## 固定布局种子, 这样每次截图的地城都一样
const SEED := 2024

const DIR_ACTION := {
	DungeonLayout.Dir.LEFT: "move_left",
	DungeonLayout.Dir.RIGHT: "move_right",
	DungeonLayout.Dir.UP: "move_up",
	DungeonLayout.Dir.DOWN: "move_down",
}

## 物品栏窗口(右下角)外面的一个点
const OUTSIDE := Vector2(400.0, 250.0)

## 任务 65 起翠郁大陆的八个地牢刷的是生成的怪物(怪物表的 picture, 见 _capture_monsters)。78 之前的老镜头是按史莱姆 / 食人魔那一套摆的
## (站位 / 几刀打死 / 出手的时刻), 所以开局先把八个地牢的刷怪表换回老的(_classic_rosters: 只在内存里, 不写盘; 房间是走进去才刷怪的, 进地牢之前换好就行),
## --part=monsters 那一组拍之前读回真的(_real_spawns)。写法同 data/world.json 的 monsters / elites / boss / boss_minions(任务 65 之前的样子)
const OLD_ROSTERS := {
	"forest_trail": [[{"id": "slime"}, {"id": "ogre", "from": 0.35}], [{"id": "ogre"}], "ogre_boss", [{"id": "slime"}]],
	"bloomway": [[{"id": "spore_slime"}, {"id": "ogre", "from": 0.35}], [{"id": "ogre"}], "ogre_boss", [{"id": "slime"}]],
	"elder_canopy": [[{"id": "spore_slime"}, {"id": "ogre", "from": 0.35}], [{"id": "ogre"}], "ogre_boss", [{"id": "slime"}]],
	"thunder_ruins": [[{"id": "slime", "weight": 2}, {"id": "ogre", "from": 0.35, "max": 2}], [{"id": "ogre"}], "ogre_boss", [{"id": "slime"}]],
	"crystal_roots": [[{"id": "spore_slime"}, {"id": "ogre", "from": 0.35}], [{"id": "ogre"}], "ogre_boss", [{"id": "slime"}]],
	"still_lake": [[{"id": "spore_slime"}, {"id": "ogre", "from": 0.35}], [{"id": "ogre"}], "ogre_boss", [{"id": "slime"}]],
	"root_labyrinth": [[{"id": "spore_slime"}, {"id": "ogre", "from": 0.35}], [{"id": "ogre"}], "ogre_warlord", [{"id": "slime"}]],
	"poison_marsh": [[{"id": "slime"}, {"id": "ogre", "from": 0.35}], [{"id": "ogre"}], "ogre_boss", [{"id": "slime"}]],
}

## 换回老的之前记下的真刷怪表: 地牢 id -> [monsters, elites, boss, boss_minions]
static var _saved_rosters := {}

## 80 那一组的六个技能(任务 66, 女巫师搓招放的): 顺序 = 技能栏上的格子
const SORCERESS_SKILLS := ["heavy_strike", "fire_ball", "ice_blades", "thunder_strike", "void_rift", "magic_shield"]

## 拍系统菜单 / 选项窗口的时候鼠标放的地方: 窗口里不在任何按钮上的一点(页签那一行的右边)。
## 以前用的是 (640, 200): 选项窗口加高到 512 之后(任务 60 多了一个开关)那一点落在 Game 页第一行的语言按钮上, 会拍出悬停的样子
const MENU_IDLE := Vector2(640.0, 163.0)

static var _out := "/tmp/sam_shots"

## 只拍哪一组(-- --part=...); "" = 从头拍到尾
static var _part := ""

static var _lethal: AttackDef = null

## 80 那一组拍过几个场景了(每换一个场景随机数换一个定死的种子)
static var _sorceress_scenes := 0

## 96 那一组拍过几个场景了(同上)
static var _kinds_scenes := 0

## ---------------------------------------------------------------- 主角的立绘顶替人物(70 ~ 70d)
## 用户给的立绘: 1584 x 2816 的透明底图(人物 1027 x 2775, 约九头身)。这一组让它顶替人物, 看人物(画面高度的 40%)和街区 / 房间 / 怪的比例
const LOOK_PICTURE := "res://assets/sprites/magic_girl/magic_main.png"

## 人物站着多高(场地坐标) = 画面高度的 40%: 1080p 的窗口里 432 像素。和占位的人物一样高
const LOOK_TALL := 288.0

## 立绘先缩成屏幕上这么多倍大的一张图, 画的时候再缩回去(见 _look)
const LOOK_TIMES := 2.0

## 立绘读过一次之后的结果: [整张图(人物框以外抹成透明), 人物框, 脚底那一点]。空 = 文件不在
static var _look_source_cache: Array = []

## 90 那一组的一个场景: 单房间、剑士站在 CRIT_P(场地偏左下, 同 89 那一组: 怪从左边来, 人物和它头顶的字躲开左上角的说明面板和右上角的状态面板)、5000 血。
## learn = 10 级、学了 V Crit / 升龙斩放在技能栏前两格(拍提示框的那几张); play = 真正玩的时候的样子(没有说明面板; 右上角的状态面板照旧);
## bare = 三块面板整个收起来(近看的那两张)。不开调试绘制(这一组拍的不是一个范围)
const CRIT_P := Vector2(600.0, 520.0)

## 69 那一组用的布局(手摆的): 起点房 (0, 0) 一屏大, 普通房 (1, 0) 一屏大, 普通房 (2, 0) 两屏宽, Boss 房 (0, 1) 起 3 x 2。
## 门按锚格算: 起点 → (1, 0) → (2, 0) → Boss 房(Boss 房的锚格写在左上角, 挨着两屏宽的那间的锚格)
func _art_layout() -> DungeonLayout:
	return DungeonLayout.from_rooms([RoomDef.new(Vector2i.ZERO), RoomDef.new(Vector2i(1, 0)), RoomDef.new(Vector2i(2, 0), Vector2i(2, 1)),
		RoomDef.new(Vector2i(0, 1), Vector2i(3, 2), RoomDef.Kind.BOSS, Vector2i.ZERO)], Vector2i.ZERO, Vector2i(0, 1))

## 一列 / 一行里有没有不透明度过半的像素(给 _look_source 找人物的边用)
static func _opaque_in(img: Image, fixed: int, from: int, to: int, column: bool) -> bool:
	for other in range(maxi(from, 0), mini(to, img.get_height() if column else img.get_width()), 2):
		var a := img.get_pixel(fixed, other).a if column else img.get_pixel(other, fixed).a
		if a > 0.5:
			return true
	return false

## 立绘的原图: 读进来, 量出人物(不透明度过半的像素)的边框和两脚之间的那一点, 人物框以外抹成透明的。
## 要抹: 右下角有一块"AI生成"的标识(不透明度最大 46 / 255), 人物四周还有一圈很淡的杂点,
## 不抹的话边框一直拉到画面的边上。只读一次、量一次。量不到返回 []
static func _look_source() -> Array:
	if not _look_source_cache.is_empty():
		return _look_source_cache
	if not ResourceLoader.exists(LOOK_PICTURE):
		push_error("70: 找不到立绘 %s" % LOOK_PICTURE)
		return []
	var img: Image = (load(LOOK_PICTURE) as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	# 先隔着 4 个像素粗量一个框(一定在人物里面), 四条边再往外出到头
	var x0 := img.get_width()
	var y0 := img.get_height()
	var x1 := -1
	var y1 := -1
	for y in range(0, img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			if img.get_pixel(x, y).a > 0.5:
				x0 = mini(x0, x)
				y0 = mini(y0, y)
				x1 = maxi(x1, x)
				y1 = maxi(y1, y)
	while x0 > 0 and _opaque_in(img, x0 - 1, y0 - 4, y1 + 5, true):
		x0 -= 1
	while x1 < img.get_width() - 1 and _opaque_in(img, x1 + 1, y0 - 4, y1 + 5, true):
		x1 += 1
	while y0 > 0 and _opaque_in(img, y0 - 1, x0, x1 + 1, false):
		y0 -= 1
	while y1 < img.get_height() - 1 and _opaque_in(img, y1 + 1, x0, x1 + 1, false):
		y1 += 1
	var box := Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)
	# 脚底那一点: 两只靴子(最下面 7% 那一段)的横向正中、最下面一行(这张图是两脚分开站的, 取两脚之间; 右脚的鞋底最低)
	var fx0 := box.end.x
	var fx1 := box.position.x
	for y in range(maxi(box.position.y, box.end.y - int(ceil(box.size.y * 0.07))), box.end.y, 2):
		for x in range(box.position.x, box.end.x, 2):
			if img.get_pixel(x, y).a > 0.5:
				fx0 = mini(fx0, x)
				fx1 = maxi(fx1, x)
	var foot := Vector2((fx0 + fx1) * 0.5, box.end.y - 1)
	img.fill_rect(Rect2i(0, 0, img.get_width(), box.position.y), Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(0, box.end.y, img.get_width(), img.get_height() - box.end.y), Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(0, box.position.y, box.position.x, box.size.y), Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(box.end.x, box.position.y, img.get_width() - box.end.x, box.size.y), Color(0, 0, 0, 0))
	_look_source_cache = [img, box, foot]
	return _look_source_cache

## 人物在场地上 LOOK_TALL 高的一套帧: 人物的每一套动画都只有这一帧(动作不比, 只比大小 / 比例)。
## 图先用 Lanczos 缩成 LOOK_TIMES 倍大的、画的时候缩回去: 2775 像素高的原图直接交给显卡缩(默认导入的图不带 mipmap), 帽檐和发丝缩成一行一行的碎点。
## 返回 {frames, foot(图上脚底那一点), scale(图上的像素 -> 场地像素)}, 空 = 没有立绘
static func _look() -> Dictionary:
	var src := _look_source()
	if src.is_empty():
		return {}
	var box: Rect2i = src[1]
	var crop := box.grow(2)
	var s := LOOK_TIMES * LOOK_TALL / float(box.size.y)
	var img: Image = (src[0] as Image).get_region(crop)
	img.resize(maxi(1, roundi(crop.size.x * s)), maxi(1, roundi(crop.size.y * s)), Image.INTERPOLATE_LANCZOS)
	var base: SpriteFrames = load("res://assets/sprites/player/player_frames.tres")
	var frames := SpriteFrames.new()
	for anim in base.get_animation_names():
		if not frames.has_animation(anim):
			frames.add_animation(anim)
		frames.set_animation_speed(anim, base.get_animation_speed(anim))
		frames.set_animation_loop(anim, base.get_animation_loop(anim))
		frames.add_frame(anim, ImageTexture.create_from_image(img))
	return {"frames": frames, "foot": (src[2] as Vector2 - Vector2(crop.position)) * s, "scale": 1.0 / LOOK_TIMES}

## 让人物自己顶着一帧立绘站着, 脚底那一点对在人物的脚底上, 转身的时候围着它镜像。
## player.tscn 里 Anim 自己垫高半个帧(帧的底边对在人物的脚底), 换成立绘要归零, 不然人物悬在影子上面。
## 待机的动画停在第一帧(两遍拍出来才一样); 镜头 / 别的东西再让它播起来的时候再调一次
func _wear_look(player: Player) -> void:
	_look_apply(player.anim.sprite, _look())
	player.anim.sprite.position = Vector2.ZERO
	player.anim.pause()
	player.anim.sprite.frame = 0

static func _look_apply(sprite: AnimatedSprite2D, look: Dictionary) -> void:
	sprite.sprite_frames = look.frames
	sprite.centered = false
	sprite.offset = -look.foot
	sprite.scale = Vector2(look.scale, look.scale)
	sprite.animation = &"idle"
	sprite.stop()
	sprite.frame = 0

## 近看界面上的某一块: 把这一帧画面里 rect(界面的坐标)那一块裁出来, 放大 times 倍另存(最近邻, 看得出像素)。记得 await 它
func _shot_zoom(shot_name: String, rect: Rect2, times: int) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var k := float(img.get_width()) / get_viewport().get_visible_rect().size.x
	var region := Rect2i((rect.position * k).floor(), (rect.size * k).ceil())
	region = region.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var crop := img.get_region(region)
	crop.resize(crop.get_width() * times, crop.get_height() * times, Image.INTERPOLATE_NEAREST)
	crop.save_png("%s/%s.png" % [_out, shot_name])
	print("saved ", shot_name)

## node 底下挂着的特效场景(SkillFx)里样子是 look 的有几个
func _fx_count(node: Node, look: String) -> int:
	var n := 1 if node is SkillFx and (node as SkillFx).look == look else 0
	for c in node.get_children():
		n += _fx_count(c, look)
	return n

## 80 那一组用的女巫师(单房间): 人物 20 级、六个技能都学了、技能栏就是这六个, 站在 at 朝右。三块面板 / 说明面板 / 调试绘制先都开着, 要收的镜头自己收(见 _clear_view)。
## 每换一个场景把随机数重新定住: 伤害数字的浮动 / 暴击这些两遍拍出来一样(粒子之外; 粒子的种子写死在场景里)。
## 学技能花的是加进来的 SP, 头上会飘一句 SP +200: 等它淡掉
func _sorceress_scene(at: Vector2) -> Node2D:
	Game.new_name = "Ada"
	Game.new_class = "sorceress"
	Game.dev_mode = true
	var main := await _spawn_single()
	seed(6600 + _sorceress_scenes)
	_sorceress_scenes += 1
	var player := _game(main).player
	player.level = 20
	player.skills.add_sp(200)
	for id in SORCERESS_SKILLS:
		_learn(player, id, 1)
	for i in SORCERESS_SKILLS.size():
		player.skills.set_slot(i, SORCERESS_SKILLS[i])
	player.mp = float(player.max_mp)
	main.get_node("Battle").debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	player.global_position = (_game(main).place as Node2D).to_global(at)
	player.facing = 1
	await _step(100)
	return main

## 收掉右上角的三块面板和左上角的说明面板(真正玩的时候的样子), 调试绘制关着; 多走几帧让说明面板收干净
func _clear_view(main: Node2D) -> void:
	main.get_node("HUD").set_panels_hidden(true)
	Game.dev_mode = false
	main.get_node("Battle").debug_draw = false
	await _step(4)

## 点一下动作键(按下走一帧, 松开再走一帧): 搓招用
func _tap_action(action: String) -> void:
	Input.action_press(action)
	await _step(1)
	Input.action_release(action)
	await _step(1)

## 定住全局的随机数(任务 66): 人物带着属性的攻击打中怪, 结算时要掷属性自带的附加效果(火有几率灼烧、冰有几率霜冻……)。前面的场景受真实时间影响,
## 两遍消耗的随机数不一样多, 这几个老场景里掷中掷不中会变——场景建好、马上要出手之前定一下, 这一张才两遍拍得一样。别处的老镜头要么没有这一掷,
## 要么本来就不稳(有会走的怪 / 掉落的位置 / 世界地图的呼吸框), 不用管
func _pin_random(tag: int) -> void:
	seed(tag)

## 一种属性的附加效果里叫 kind 的那种异常状态, 发动几率改成 chance(80 那一组要结果一定: 拍完把 _capture_sorceress 开头记下的那份读回去)
func _force_effect(element: AttackDef.Element, kind: String, chance: float) -> void:
	for spec: Dictionary in CharacterDB.element_effect(element).get("ails", []):
		if str(spec["kind"]) == kind:
			spec["chance"] = chance

## 人物摆到 at 朝右, 停下, 技能都就绪, 生命值 / 法力值回满、关掉自然回复(读条被打断之后看得出法力值照扣)
func _cast_park(player: Player, at: Vector2) -> void:
	for action in ["move_left", "move_right", "move_up", "move_down", "attack", "jump"]:
		Input.action_release(action)
	player.reset(at)
	player.skills.reset_cooldowns()
	player.mp_regen = 0.0
	await _step(4)

## 小弟不出手、站着不动(这一组拍的都是摆好的阵形)
func _underling_hold(pack: Array) -> void:
	for s in pack:
		s.ai_enabled = false
		s.anim.play(s.anim.animation, true)   # 一张图的画面: 姿势按动作的进度算, 从头播起马上停住(同 _hold_still)
		s.anim.pause()

## 鼠标真的挪开(怪物头顶的悬停看的是鼠标的真实位置): 挪到两块状态条之间什么都没有的地方, 等系统把这次移动送回来
func _mouse_away() -> void:
	Input.warp_mouse(_to_window(Vector2(640.0, 650.0)))
	await _step(6)

## 86 那一组的怪: 摆在 local, AI 开着, 两次出手的间隔和技能的冷却先拉满(这一组拍的是走位; 要它出手的自己把冷却归零);
## 当它是这个房间刷出来的(状态面板的怪物数数得到它)
func _ai_spawn(main: Node2D, id: String, local: Vector2) -> Monster:
	var m := _spawn_monster_at(main, id, local, 300)
	m.ai_enabled = true
	m._cooldown = 99.0
	for i in m._skill_cooldowns.size():
		m._skill_cooldowns[i] = 99.0
	var room: Room = _dungeon(main).room
	room.monsters.append(m)
	room.pack_of.append(-1)
	return m

## 等这一只站定(速度是零; 最多 max_frames 帧), 返回有没有等到。放下去的头两帧它可能还没动, 先走两帧再等
func _ai_settled(m: Monster, max_frames := 320) -> bool:
	await _step(2)
	return await _until(func() -> bool: return m.velocity == Vector2.ZERO, max_frames)

## 把人物摆到 at 站着(每帧都摆: 人物"追着"怪走)
func _ai_park(player: Player, at: Vector2) -> void:
	player.global_position = at
	player.knockback = Vector2.ZERO
	player.velocity = Vector2.ZERO
	player._enter_state(Entity.State.IDLE)

## 物品栏窗口里 ref 这一格在屏幕上的中点(97 那一组用; 不写成 lambda 是因为 lambda 捕获的是创建那一刻的节点, 换了一个场景就不对了)
func _slot_center(items, ref: Inventory.Ref) -> Vector2:
	return items.slot_view(ref).get_global_rect().get_center()   # items 是 ItemUI 节点(它没有 class_name)

## 点 shop_ui 的第 i 页的页签, 走 2 帧确认真的换过去了; 没换就再点(最多 5 次)。
## 97r 在整套的第二遍里落空过一次: 页签没换, 货单还是货品, 按装备找行找到 -1, 后面取矩形就报错了。走 2 帧和原来点完等的那 2 帧一样多
func _click_shop_tab(shop_ui: ShopUI, i: int) -> void:
	for tries in 5:
		await _mouse_click(shop_ui.tab_button(i).get_global_rect().get_center())
		await _step(2)
		if shop_ui.is_open() and shop_ui.tab() == i:
			return
	push_error("shop tab %d did not switch" % i)

## 铁匠铺货单里 id 这件东西在第几行(没有 -1)
func _shop_row_of(shop_ui: ShopUI, id: String) -> int:
	for i in shop_ui.row_count():
		if shop_ui.row(i).def.id == id:
			return i
	return -1

## 八个地牢读回真的刷怪表(_classic_rosters 之前记下的; 没换过就什么都不动)
func _real_spawns() -> void:
	WorldDB.ensure_loaded()
	for id in _saved_rosters:
		var def := WorldDB.dungeon(id)
		var real: Array = _saved_rosters[id]
		def.monsters = real[0]
		def.elites = real[1]
		def.boss = str(real[2])
		def.boss_minions = real[3]
	_saved_rosters.clear()

func _step(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
	await get_tree().process_frame

## 一帧一帧地走, 直到 cond 为真(最多 max_frames 帧)。返回有没有等到
func _until(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await _step(1)
	return cond.call()

func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, shot_name])
	print("saved ", shot_name)

# ---------------------------------------------------------------- 场景辅助
## 生成主场景: 开局在城镇, 等黑屏过渡结束。每次都是新人物: 先清掉上一个场景留下的存档
## (它可能记着测试地牢的通关记录, 读的时候会被当成坏数据报出来)。
## fresh = false(拍老镜头): 成就都算早就达成了(见 _attain_all); 拍任务和成就的那一组传 true, 从头开始
func _spawn(fresh: bool = false) -> Node2D:
	SaveDB.erase()
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	# 击杀特写的慢动作会把按帧数摆的镜头搅乱(Engine.time_scale 让每帧的 delta 变小): 默认关着, 拍它的那个镜头自己打开(见 CameraRig)。
	# 镜头的推拉照真正的规矩来(不钉倍数); 要看某个倍数的镜头自己改 camera.zoom(钉在那个倍数上, 见 CameraRig.pin)
	(main.get_node("Game/Camera") as CameraRig).kill_cam = false
	await get_tree().process_frame
	await _settle(main)
	# 首领掉落词缀独立于战斗随机流。固定截图角色的珠宝随机种子。
	if _game(main).player != null:
		_game(main).player.stars.jewels.rng.seed = 197
	if not fresh:
		_attain_all(main)
	return main

## 成就都算早就达成了(不发信号: 不飘字、称号不换、不出横幅)。老镜头里人物的等级 / 装备 / 击杀是脚本直接给的, 一换装备、一打中,
## "达到 Lv.10"这类成就就会在拍的那一刻冒出来, 横幅正好盖在画面中央(8d 的解锁飘字被它挡住); 老镜头不是拍成就的, 成就在 59 那一组里看
func _attain_all(main: Node2D) -> void:
	var quests: QuestLog = _game(main).player.quests
	for a in AchievementDB.achievements():
		if not quests.achieved.has(a.id):
			quests.achieved[a.id] = true
			quests.points += a.points

## 等黑屏过渡结束, 再多走 2 帧
func _settle(main: Node2D) -> void:
	var game := _game(main)
	for i in 300:
		if not game.transitioning:
			break
		await _step(1)
	await _step(2)

## 进入一个地牢并等过渡结束。layout = null 时按定义随机生成。
## 配置里锁着的地牢(没到等级 / 要通关的地牢还没通关, 见 Game.dungeon_unlocked)新人物进不去: 进去的那一下临时把人物的等级和通关记录
## 给够, 进去之后改回来——这里要拍的是地牢里的画面, 人物还是原来的等级(怪物头顶名字的颜色是按等级差画的)
func _enter_dungeon(main: Node2D, def: GameData.DungeonDef, layout: DungeonLayout = null) -> Dungeon:
	var game := _game(main)
	var locked := not game.dungeon_unlocked(def)
	var level := game.player.level
	var cleared := game.cleared.duplicate()
	var done: Dictionary = game.player.quests.done.duplicate()
	if locked:
		_unlock_all(main)
	await game.enter_dungeon(def, layout)
	if locked:
		game.player.level = level
		game.cleared = cleared
		game.player.quests.done = done
		game.player.quests.changed.emit()
	await _settle(main)
	return _dungeon(main)

## 让配置里的地牢现在都能进: 人物满级、每个地牢都算通关过、每个任务都算完成过(拍镜头前临时用, 见 _enter_dungeon)
func _unlock_all(main: Node2D) -> void:
	var game := _game(main)
	game.player.level = CharacterDB.max_level()
	game.cleared = {}
	for a in WorldDB.areas():
		for d in a.dungeons:
			game.cleared[d.id] = 1
	# 区域 / 地牢的条件里要完成的任务(unlock.quests)也一样
	_finish_all_quests(main)

## 配置里的任务全都算完成过(拍"全都开了"的大地图用: 区域 / 地牢的条件里可以要完成的任务, 见 world.json 的 unlock.quests)
func _finish_all_quests(main: Node2D) -> void:
	for q in QuestDB.quests():
		_game(main).player.quests.done[q.id] = 1
	_game(main).player.quests.changed.emit()

## 按地牢的定义生成布局(固定种子): 房间数 / 网格 / 精英房和奇遇房的个数都读配置
func _layout(def: GameData.DungeonDef) -> DungeonLayout:
	return DungeonLayout.generate(def.room_count, def.grid_size, SEED, def.elite_rooms, def.event_rooms)

## 从起点房沿着门走, 碰到的第一个普通房间(有怪物的)。起点房旁边可能就是奇遇房(里面没有怪), 不能直接拿隔壁
func _monster_room(d: Dungeon) -> Vector2i:
	var first := d.layout.start_cell
	var queue: Array[Vector2i] = [first]
	var seen := {first: true}
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if d.layout.room(c).kind == RoomDef.Kind.NORMAL:
			return c
		for n in d.layout.neighbors(c):
			if not seen.has(n):
				seen[n] = true
				queue.append(n)
	return first

## 单房间布局(没有门), 用来拍碰撞规则的场景。
## 单房间里起点就是 Boss 房, 一进来就会弹出通关横幅, 这里把它收掉。
func _spawn_single() -> Node2D:
	var main := await _spawn()
	await _enter_dungeon(main, GameData.DungeonDef.new("capture", "Capture", 1, 1), DungeonLayout.from_cells([Vector2i.ZERO], Vector2i.ZERO, Vector2i.ZERO))
	main.get_node("HUD").hide_banner()
	await _step(1)
	return main

func _drop(main: Node2D) -> void:
	for action in DIR_ACTION.values():
		Input.action_release(action)
	Input.action_release("attack")
	Input.action_release("jump")
	main.queue_free()
	await get_tree().process_frame

func _game(main: Node2D) -> Game:
	return main.get_node("Game")

func _dungeon(main: Node2D) -> Dungeon:
	return _game(main).place as Dungeon

## 在当前房间里放一只怪物(AI 关闭), id 是怪物表里的 id
func _spawn_monster(main: Node2D, id: String, local: Vector2) -> Monster:
	var m: Monster = MonsterDB.spawn(id)
	m.position = (_game(main).place as Node2D).to_global(local)
	m.ai_enabled = false
	_dungeon(main).room.world.add_child(m)
	return m

## 在店员旁边按 X 开它的商店(拍商店的那几张用)。这个人物在这儿有任务上的事的话(新人物在商人那儿总是这样), 按下 X 先开出的是说话的面板:
## 点面板里的 Shop 进商店(和玩家一样); 没有就直接是商店
func _open_shop_by_talk(main: Node2D) -> void:
	var quest_ui: QuestUI = main.get_node("QuestUI")
	await _press("pick_up")
	await _step(4)
	if quest_ui.talk_open():
		await _mouse_click(quest_ui.talk_shop_button().get_global_rect().get_center())
		await _step(4)

## 按一下某个按键动作, 再走 2 帧
func _press(action: String) -> void:
	var down := InputEventAction.new()
	down.action = action
	down.pressed = true
	Input.parse_input_event(down)
	await _step(1)
	var up := InputEventAction.new()
	up.action = action
	Input.parse_input_event(up)
	await _step(1)

## 按一下键盘上的 code 这个键(和测试里的同名函数一样): 真的按键事件, 键码和物理键码都写上, 再走 2 帧
func _key_tap(code: Key) -> void:
	var down := InputEventKey.new()
	down.keycode = code
	down.physical_keycode = code
	down.pressed = true
	Input.parse_input_event(down)
	await _step(1)
	var up: InputEventKey = down.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await _step(1)

## 冲刺的输入(和测试里的同名函数一样): 双击 action(两下之间松开一帧), 第二下按住不放
func _double_tap(action: String) -> void:
	Input.action_press(action)
	await _step(1)
	Input.action_release(action)
	await _step(1)
	Input.action_press(action)
	await _step(1)

## 界面坐标 -> 窗口坐标(输入事件按窗口坐标发; 窗口大小和视口不一样时会被拉伸变换)
func _to_window(pos: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * pos

## 把鼠标挪到界面坐标 pos 处
func _mouse_move(pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = _to_window(pos)
	ev.global_position = ev.position
	Input.parse_input_event(ev)
	await _step(1)

## 在界面坐标 pos 处点一下鼠标
func _mouse_click(pos: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	await _mouse_move(pos)
	var down := InputEventMouseButton.new()
	down.position = _to_window(pos)
	down.global_position = down.position
	down.button_index = button
	down.pressed = true
	down.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	Input.parse_input_event(down)
	await _step(1)
	var up := InputEventMouseButton.new()
	up.position = down.position
	up.global_position = down.position
	up.button_index = button
	Input.parse_input_event(up)
	await _step(1)

## 在界面坐标 pos 处滚一下鼠标滚轮(down = 往下)。按下、松开发一对: 只发按下的话引擎认为那个键一直按着, 后面的点击会交给滚轮时鼠标下面的那个控件
func _mouse_wheel(pos: Vector2, down := true) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = _to_window(pos)
	ev.global_position = ev.position
	ev.button_index = MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP
	ev.pressed = true
	Input.parse_input_event(ev)
	await _step(1)
	var up: InputEventMouseButton = ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await _step(1)

## 某个街区里 label 这个 NPC(摆设)
func _npc_of(place: Place, label: String) -> Prop:
	for node in place.world.get_children():
		var npc := node as Prop
		if npc != null and npc.kind == Prop.Kind.NPC and npc.label == label:
			return npc
	return null

## 用滚轮把商店货单的第 i 行滚进可见范围(已经在里面就不动)
func _scroll_shop_row(shop_ui: ShopUI, i: int) -> void:
	var list := shop_ui._scroll.get_global_rect()
	for n in 12:
		if list.encloses(shop_ui.row(i).get_global_rect()):
			break
		await _mouse_wheel(list.get_center(), shop_ui.row(i).get_global_rect().position.y >= list.position.y)

## 当前房间的 World 里地上的金币堆
func _piles(main: Node2D) -> Array[GroundGold]:
	var result: Array[GroundGold] = []
	for node in _dungeon(main).room.world.get_children():
		if node is GroundGold:
			result.append(node)
	return result

func _kill_all(main: Node2D) -> void:
	if _lethal == null:
		_lethal = AttackDef.make({"damage": 9999, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var player: Player = _game(main).player
	for m in _dungeon(main).room.monsters:
		if is_instance_valid(m) and not m.is_dead():
			m.take_hit(player, Hitbox.new(player, _lethal))

## 在当前房间里放一个可破坏物(和房间摆的一样: 等级 / 难度 / 场地都套上), 落脚点给的是房间内坐标
func _put_breakable(main: Node2D, id: String, local: Vector2) -> Breakable:
	var room: Room = _dungeon(main).room
	var b: Breakable = BreakableDB.spawn(id)
	b.position = local - b.size * 0.5
	b.arena = room.arena
	b.level = room.level
	b.difficulty = room.difficulty
	room.world.add_child(b)
	return b

## 在当前房间里摆一个陷阱: 伤人范围的中心摆在 local(这个房间的位置)上。id 是陷阱表里的
func _put_trap(main: Node2D, id: String, local: Vector2) -> Trap:
	var t: Trap = TrapDB.spawn(id)
	var room: Room = _dungeon(main).room
	t.position = local + Vector2(0.0, -t.def.size.y * 0.5)   # 陷阱的原点 = 范围的后沿中点(见 Trap)
	t.arena = room.arena
	t.level = room.level
	t.difficulty = room.difficulty
	room.world.add_child(t)
	return t

## 关掉当前房间里所有怪物的 AI
func _pacify(main: Node2D) -> void:
	for m in _dungeon(main).room.monsters:
		m.ai_enabled = false

## 当前房间里的怪待机的动画停在第一帧(动画按真实时间走, 不停住两遍拍出来不一样)。要先用 _pacify 关掉 AI: 它们一换状态动画就重新播了
func _hold_still(main: Node2D) -> void:
	for m in _dungeon(main).room.monsters:
		if m.anim.is_picture():
			# 一张图的画面(PictureAnim, 任务 65): 姿势是按动作的进度算的——从这个动作的开头播起、马上停住, 两遍拍出来一样
			m.anim.play(m.anim.animation, true)
			m.anim.pause()
			continue
		var anim: AnimatedSprite2D = m.anim.sprite
		anim.pause()
		anim.frame = 0

## 当前房间的 World 里地上的物品
func _ground(main: Node2D) -> Array[GroundItem]:
	var result: Array[GroundItem] = []
	for node in _dungeon(main).room.world.get_children():
		if node is GroundItem:
			result.append(node)
	return result

## 把当前房间地上已经落地的东西挨个捡起来(结算画面的战利品 / 金币那一行里要有数): 走到每一件旁边按 X; 金币堆走过去就自动捡
func _pick_up_loot(main: Node2D) -> void:
	var player: Player = _game(main).player
	for pile in _piles(main):
		if not is_instance_valid(pile) or not pile.settled:
			continue
		player.global_position = pile.landing_point()
		player.velocity = Vector2.ZERO
		_dungeon(main).focus_on(player.global_position)   # 镜头跟过来(同 _move_to)
		await _step(2)
	for item in _ground(main):
		if not is_instance_valid(item) or not item.settled:
			continue
		player.global_position = item.landing_point() + Vector2(-30.0, 0.0)
		player.velocity = Vector2.ZERO
		_dungeon(main).focus_on(player.global_position)   # 镜头跟过来(同 _move_to)
		await _step(2)
		await _press("pick_up")
	await _step(2)

## 把人物直接挪到房间里的 at, 镜头跟着对过去(截图脚本自己挪人物的地方用)。任务 61 起人物被挪到近处的时候镜头只挪到把他框回死区的边上
## (CameraRig.follow_target), 不一定对着他——这些镜头原来都是按"镜头对着人物"拍的。一屏大的房间 / 城镇的街区里镜头固定在正中, 调不调一样
func _move_to(d: Dungeon, at: Vector2) -> void:
	d.player.global_position = at
	d.focus_on(at)

## 学 n 级技能(截图里把等级和 SP 调高之后用)
func _learn(player: Player, id: String, n: int) -> void:
	for i in n:
		player.skills.learn(id, player.level)

## 一份"玩了一会儿"的存档(SaveDB 的格式): 7 级、学了几个技能、带了一套装备, 通关过两个地牢。选人界面的截图用
func _capture_save() -> Dictionary:
	var ranks := {"basic_mastery": 3, "rising_slash": 4, "war_cry": 2, "triple_slash": 1}
	var spent := 0
	for id in ranks:
		spent += SkillDB.sp_spent(SkillDB.skill(id), int(ranks[id]))
	return {
		"version": 1, "created": 1761300000, "saved": 1761900000,
		"player": {
			"level": 7, "exp": 96,
			"skills": {"sp": spent + 150, "ranks": ranks, "hotbar": ["rising_slash", "war_cry", "triple_slash", "", "", ""]},
			"inventory": {
				"gold": 2470,
				"bag": {
					"equipment": [{"id": "iron_sword"}, {"id": "hunter_vest"}, {"id": "swift_boots"}, {"id": "falcon_ring"}, {"id": "scout_badge"}],
					"consumable": [{"id": "potion_hp_small", "count": 5}, {"id": "potion_hp_large", "count": 2}],
					"material": [{"id": "slime_jelly", "count": 12}, {"id": "ogre_tusk", "count": 3}],
				},
				"equipped": {"weapon": {"id": "knight_blade", "count": 1}, "top": {"id": "chain_mail", "count": 1}, "bottom": {"id": "cloth_trousers", "count": 1},
					"shoulder": {"id": "stone_pauldron", "count": 1}, "belt": {"id": "cloth_belt", "count": 1}, "shoes": {"id": "leather_boots", "count": 1},
					"necklace": {"id": "amber_pendant", "count": 1}, "bracelet": {"id": "iron_bracer", "count": 1}, "ring": {"id": "copper_ring", "count": 1}},
				"quick": [{"id": "potion_hp_small", "count": 5}, {"id": "potion_hp_large", "count": 2}],
				"buyback": {},
			},
		},
		"cleared": {"forest_trail": 2, "thunder_ruins": 1},
	}

## 物品栏里放着 id 这个物品的第一个格子
func _ref_of(inv: Inventory, id: String) -> Inventory.Ref:
	for tab in inv.bag:
		for i in inv.bag[tab].size():
			var s: ItemStack = inv.bag[tab][i]
			if s != null and s.def.id == id:
				return Inventory.Ref.bag(tab, i)
	return null

## 往物品栏里放一件装备并穿上
func _wear(player: Player, id: String) -> void:
	player.inventory.add(ItemDB.item(id))
	player.inventory.equip_from(_ref_of(player.inventory, id))

## 在当前房间里放一只怪物(AI 关闭), 返回它
func _spawn_monster_at(main: Node2D, id: String, local: Vector2, max_hp := 0) -> Monster:
	var m := _spawn_monster(main, id, local)
	if max_hp > 0:
		m.max_hp = max_hp
		m.hp = max_hp
	return m

## 拍掉落用的掉落表: 每种怪物必掉几样东西(其中夹着稀有 / 史诗 / 传说), 这样每张图里地上的东西都一样;
## 可破坏物的那几张(30d ~ 30f)也用它: 木桶 / 罐子 / 木箱各有必掉的东西
func _capture_drop_tables() -> void:
	DropDB._reset()
	DropDB._parse({
		"gold": {"chance": 1.0, "amount": [3, 7], "per_level": 2, "elite": 4.0, "boss": 12.0},   # 和真正的配置一样(不写 = 不掉金币)
		"gear": {"chance": 1.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]},
		"monsters": [
			{"id": "slime", "gear_chance": 0.0, "drops": [
				{"item": "slime_jelly", "chance": 1.0, "count": 2},
				{"item": "hunting_sword", "chance": 1.0},
			]},
			{"id": "ogre", "gear_chance": 0.0, "drops": [
				{"item": "ogre_tusk", "chance": 1.0},
				{"item": "sky_cloak", "chance": 1.0},
				{"item": "knight_blade", "chance": 1.0},
			]},
			{"id": "ogre_boss", "gear_chance": 0.0, "drops": [
				{"item": "ogre_tusk", "chance": 1.0, "count": 2},
				{"item": "potion_hp_large", "chance": 1.0},
				{"item": "ember_blade", "chance": 1.0},
				{"item": "moonlit_sabre", "chance": 1.0},
				{"item": "wolf_fang_dagger", "chance": 1.0},
			]},
			{"id": "pot", "gear_chance": 0.0, "drops": [{"item": "slime_jelly", "chance": 1.0}], "gold": {"chance": 1.0, "amount": [3, 7], "per_level": 2}},
			{"id": "barrel", "gear_chance": 0.0, "drops": [{"item": "iron_scrap", "chance": 1.0, "count": 2}]},
			{"id": "crate", "gear_chance": 0.0, "drops": [{"item": "potion_hp_small", "chance": 1.0}]},
		],
	})
	DropDB._loaded = true

## 城镇里通往 target_id(区域 / 地牢的 id)的那扇门所在的街区
func _district_of_gate(m: PlaceMap, target_id: String) -> Place:
	return m.place_at(m.def.place_of_portal(target_id).cell)

## 拍一个街区: 跳过去, 等街区名的横幅淡掉, 关掉调试绘制
func _shoot_district(main: Node2D, cell: Vector2i, shot_name: String) -> void:
	var town := _game(main).place as PlaceMap
	var battle: BattleSpace = main.get_node("Battle")
	town.jump_to(cell)
	await _step(130)
	battle.debug_draw = false
	await _step(2)
	await _shot(shot_name)
	battle.debug_draw = true

## 一排带着异常状态的怪(40m / 51d): 灼烧 / 中毒 / 出血 / 眩晕 / 束缚 + 减益, 鼠标停在最后一只上。hurt_player = true 时人物也中一记眩晕
## (右上角的状态面板跟着写出来)。飘字和图标都是每帧画的: 摆好之后当场拍
func _ailment_row(main: Node2D, hurt_player := false) -> void:
	var player := _game(main).player
	var battle: BattleSpace = main.get_node("Battle")
	var lane := 580.0
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(640.0, 400.0)
	var row := [
		["ember_slime", 150.0, {"kind": "burn", "chance": 100.0, "time": 8.0, "damage": 10.0}],
		["slime", 380.0, {"kind": "poison", "chance": 100.0, "time": 8.0, "damage": 10.0}],
		["ogre", 610.0, {"kind": "bleed", "chance": 100.0, "time": 8.0, "damage": 10.0}],
		["slime", 840.0, {"kind": "stun", "chance": 100.0, "time": 8.0}],
		["frost_slime", 1070.0, {"kind": "root", "chance": 100.0, "time": 8.0}],
	]
	var last: Monster = null
	for s in row:
		var m := _spawn_monster_at(main, s[0], Vector2(s[1], lane), 5000)
		m.apply_ailment(s[2], player)
		if s[2]["kind"] == "root":
			m.apply_debuff({"name": "Hexed", "time": 8.0, "stats": {"move_speed": -30.0}}, player)
			last = m
		battle.ailment_applied.emit(m, str(s[2]["kind"]), player)   # 直接上的不走结算: 补发一次, 头顶飘中招的名字
	await _step(26)
	if hurt_player:
		var ember := _spawn_monster_at(main, "ember_slime", Vector2(700.0, 400.0))
		ember.facing = -1
		_land_on_player(battle, player, ember, ember.skills[1])
	await _step(6)   # 到了持续伤害的第一跳(0.5 秒): 头顶飘着它颜色的小数字; 怪物中招时飘的名字已经淡得快没了(鼠标停上去看名字)
	# 怪物头顶的悬停看的是鼠标的真实位置(get_global_mouse_position), 合成的移动事件不算: 把鼠标真的挪过去(同 12b)
	Input.warp_mouse(_to_window(Vector2(last.global_position.x, last.global_position.y - 10.0)))
	await _step(6)   # 系统把这次移动送回来要一两帧

## monster 的一招(直接拿它的判定框结算一次, 不走出招的动作)打在人物身上, 人物不被击退
func _land_on_player(battle: BattleSpace, player: Player, monster: Monster, move: AttackDef) -> void:
	var boxes: Array[Hitbox] = [Hitbox.new(monster, move)]
	battle._resolve(boxes, monster.arena, true)
	player.knockback = Vector2.ZERO

## 这个房间里摆了几块障碍
func _obstacles_of(room: Room) -> int:
	var n := 0
	for node in room.world.get_children():
		if node is Obstacle:
			n += 1
	return n
