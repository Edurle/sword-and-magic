extends Node

## 真实机关表顺序。各主题做完临时配置探针后按同一份名单确认恢复。
const TRAP_IDS := ["spike_trap", "needle_trap", "poison_pool", "lava_pool", "oil_slick", "burning_oil", "barrel_blast", "briar_snare", "steam_vent", "tesla_rail", "glaze_ice", "crosswind", "tide_eye", "sinking_sand", "bell_strike", "frost_shards", "wall_collapse"]
## 测试的底座: tests/topics/ 里的每个主题文件都继承它(extends "res://tests/harness.gd"), 入口 tests/run_tests.gd 也是。
## 这里放所有主题共用的东西: 常量、成员变量、被两个以上主题的测试用到的辅助函数。只伺候一个主题的辅助函数跟着测试走, 在那个主题文件里。
## 每个函数头上的 ## 是它的用法; 分节的 # ---- 注释按原来的次序留着。怎么跑整套见 run_tests.gd 的文件头。

## 单房间布局: 没有门, 碰撞规则的测试只关心规则本身
const SINGLE := [Vector2i.ZERO]

## 十字形布局: 中间的起点房四个方向都有门, 上面是 Boss 房
const CROSS := [Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]

const START := Vector2i.ZERO

const BOSS := Vector2i(0, -1)

var _checks := 0

var _failures := 0

## 这一次跑过的测试各用了几秒([测试名, 秒], 按跑的次序)
var _times: Array = []

## 按改动选测试的追踪器(tests/test_trace.gd): 只在 tools/test_map.py 拷出来的那一份工程里注册成了自动加载, 真的工程里是 null
var _trace: Node = null

var _test_def: GameData.DungeonDef = null

## 物品栏窗口(右下角)外面的一个点: 左上角说明面板的下面
const OUTSIDE := Vector2(400.0, 250.0)

var _lethal: AttackDef = null

const DIR_ACTION := {
	DungeonLayout.Dir.LEFT: "move_left",
	DungeonLayout.Dir.RIGHT: "move_right",
	DungeonLayout.Dir.UP: "move_up",
	DungeonLayout.Dir.DOWN: "move_down",
}

## 毒粉蝶的图(任务 65 生成的, 2 倍的图, 画布 440 x 330): 测试里当样本
const MOTH_PNG := "res://assets/monsters/sylvana/spore_moth.png"

# ---------------------------------------------------------------- 女巫师的技能(任务 66)
## 任务 66 给女巫师的六个技能(都是 class: sorceress): 重击 / 火球术 / 冰刃 / 雷击 / 空间裂缝 / 魔法护盾
const SORCERESS_SKILLS := ["heavy_strike", "fire_ball", "ice_blades", "thunder_strike", "void_rift", "magic_shield"]

func _check(cond: bool, what: String) -> void:
	_checks += 1
	if cond:
		print("  PASS  ", what)
	else:
		_failures += 1
		print("  FAIL  ", what)

## 推进 frames 个物理帧
func _step(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
	await get_tree().process_frame

func _release_all() -> void:
	for action in ["move_left", "move_right", "move_up", "move_down", "jump", "attack"]:
		Input.action_release(action)

# ---------------------------------------------------------------- 场景辅助
## 地牢允许的一种怪: id 这种怪从 from 这么深(0 ~ 1)开始出, 抽签的权重是 weight, 一个房间里最多 room_max 只(0 = 不限)。
## 刷几只不在这里: 按房间的怪物值和怪物表里的 cost 算
func _allow(id: String, from := 0.0, weight := 1.0, room_max := 0) -> GameData.SpawnDef:
	var s := GameData.SpawnDef.new()
	s.id = id
	s.from = from
	s.weight = weight
	s.room_max = room_max
	return s

## 一份怪物组成(怪物 id 的列表)一共占了多少怪物值(怪物表里的 cost 之和)
func _cost_of(ids: Array) -> int:
	var total := 0
	for id in ids:
		total += GameData.DungeonDef.monster_cost(id)
	return total

## 测试用的地牢: 普通房间允许史莱姆和食人魔(食人魔从 0.35 的深度起), Boss 房 = 食人魔 Boss + 史莱姆跟班。
## 刷几只按怪物值算(怪物表: 史莱姆 20、食人魔 50、Boss 500): 一个单元 100。房间数 / 网格由传进去的布局决定
func _make_dungeon(id: String, name: String, level: int, rooms := 1, grid := Vector2i(5, 5)) -> GameData.DungeonDef:
	var def := GameData.DungeonDef.new(id, name, level, rooms, grid)
	def.monsters = [_allow("slime"), _allow("ogre", 0.35)]
	def.boss = "ogre_boss"
	def.boss_minions = [_allow("slime")]
	return def

## 测试用的地牢定义: 1 级(怪物不加强)
func _test_dungeon_def() -> GameData.DungeonDef:
	if _test_def == null:
		_test_def = _make_dungeon("test", "Test Dungeon", 1)
	return _test_def

## 生成主场景。黑屏过渡设为 0: 要在加进场景树之前设, Game._ready 开局就会从黑屏渐显。
## 开局是新人物: 先清掉测试用的存档, 上一个测试存下来的进度不带进来(要带着存档开局的用 _spawn_saved)
func _spawn() -> Node2D:
	_wipe_save()
	return await _spawn_saved()

## 生成主场景, 不动硬盘上的存档: 开局有存档就读(测"关了游戏再开, 进度还在"), 没有就新建人物并存一份
func _spawn_saved() -> Node2D:
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	(main.get_node("Game") as Game).fade_time = 0.0
	get_tree().root.add_child(main)
	await get_tree().process_frame
	return main

## 让镜头按真正的规矩推拉(整套测试里它钉在 zoom 1, 见 CameraRig.test_mode): 考镜头的测试开头调, 之后走够 CameraRig.ZOOM_TIME 的帧数让它推完
func _unpin_camera(main: Node2D) -> void:
	(_game(main).camera).unpin()

## 清掉测试用的存档(SaveDB.dir 在 _run 里指到了测试自己的目录)
func _wipe_save() -> void:
	SaveDB.erase()

## 生成主场景, 并直接进入一个单房间布局的地牢(起点房在原点, 所以世界坐标 = 屏幕坐标)
func _spawn_main() -> Node2D:
	var main := await _spawn()
	await _game(main).enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	await _step(2)
	return main

func _drop(main: Node2D) -> void:
	_release_all()
	main.queue_free()
	await get_tree().process_frame

func _game(main: Node2D) -> Game:
	return main.get_node("Game")

## 当前所在的地牢(不在地城里时为 null)
func _dungeon(main: Node2D) -> Dungeon:
	return _game(main).place as Dungeon

func _room(main: Node2D) -> Room:
	return _dungeon(main).room

func _player(main: Node2D) -> Player:
	return _game(main).player

## 当前房间 / 场地内坐标 -> 世界坐标(房间按格子摆在世界里, 不能直接用屏幕坐标)
func _at(main: Node2D, local: Vector2) -> Vector2:
	var place := _game(main).place
	if place is PlaceMap:
		return (place as PlaceMap).current.to_global(local)
	return (place as Node2D).to_global(local)

## 在当前房间里放一只怪物(AI 关闭, 没有按等级加强)。id 是怪物表里的 id
func _spawn_monster(main: Node2D, id: String, local: Vector2) -> Monster:
	var m: Monster = MonsterDB.spawn(id)
	m.position = _at(main, local)
	m.ai_enabled = false
	_room(main).world.add_child(m)
	return m

## e 身上 kind 这一种异常状态的第 i 层(任务 83 起一种是一串层, 见 Entity.ailments): 没有这一种 / 没有这一层是空字典
func _layer(e: Entity, kind: String, i := 0) -> Dictionary:
	var layers: Array = e.ailments.get(kind, {}).get("layers", [])
	return layers[i] if i < layers.size() else {}

## world(房间 / 场地的 World)里地上的物品
func _ground(world: Node) -> Array[GroundItem]:
	var result: Array[GroundItem] = []
	for node in world.get_children():
		if node is GroundItem and not node.is_queued_for_deletion():
			result.append(node)
	return result

## 关掉当前房间里所有怪物的 AI
func _pacify(main: Node2D) -> void:
	for m in _room(main).monsters:
		m.ai_enabled = false

## 一击必杀的攻击数据(测试用)
func _lethal_def() -> AttackDef:
	if _lethal == null:
		_lethal = AttackDef.make({"damage": 9999, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	return _lethal

## 杀死当前房间里的全部怪物
func _kill_all(main: Node2D) -> void:
	var player := _player(main)
	for m in _room(main).monsters:
		if is_instance_valid(m) and not m.is_dead():
			m.take_hit(player, Hitbox.new(player, _lethal_def()))

## 把玩家摆到当前房间的 local 处, 朝 dir 方向一直走, 直到开始切换(地城里切换房间, 城镇里换街区, 区域里从前门走出去回城;
## 或走满 max_frames 帧)。返回是否触发了切换。
func _walk_into_door(main: Node2D, dir: int, local: Vector2, max_frames := 60) -> bool:
	var game := _game(main)
	var player := game.player
	player.global_position = _at(main, local)
	player.velocity = Vector2.ZERO
	var action: String = DIR_ACTION[dir]
	Input.action_press(action)
	var started := false
	for i in max_frames:
		await _step(1)
		var m := game.place as PlaceMap
		var d := game.place as Dungeon
		if game.transitioning or (d != null and d.transitioning) or (m != null and m.transitioning):
			started = true
			break
	Input.action_release(action)
	return started

## 世界地图的界面
func _world_map(main: Node2D) -> WorldMapUI:
	return main.get_node("WorldMapUI")

## 黑屏过渡全黑时中间的两行字
func _fade_text(main: Node2D) -> Array:
	var game := _game(main)
	return [game._fade_title.text, game._fade_sub.text]

## 一种怪的全部招(普攻 + 技能)的动作数据, 怪物表里的原版
func _moves_of(def: MonsterDef) -> Array[AttackDef]:
	var result: Array[AttackDef] = []
	if def.attack != null:
		result.append(def.attack)
	for s in def.skills:
		result.append(s.attack)
	return result

## 跳到 Boss 房, 把里面的怪都杀掉(= 通关)
func _clear_boss_room(main: Node2D) -> void:
	_dungeon(main).jump_to(_dungeon(main).layout.boss_cell)
	await _step(2)
	_pacify(main)
	_kill_all(main)
	await _step(5)

## 等黑屏过渡结束(最多等 max_frames 帧), 再多走 2 帧
func _settle(main: Node2D, max_frames := 300) -> void:
	var game := _game(main)
	for i in max_frames:
		if not game.transitioning:
			break
		await _step(1)
	await _step(2)

## attacker 用 def 打 target 一下, target 实际掉多少 HP(攻击力放大、防御减免都算进去)
func _damage(attacker: Entity, target: Entity, def: AttackDef) -> int:
	return target.damage_taken(Hitbox.new(attacker, def))

## 界面坐标 -> 窗口坐标。输入事件按窗口坐标发, 进到视口时会被拉伸变换(无头运行时窗口很小, 倍率很大)
func _to_window(pos: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * pos

## 把鼠标挪到界面坐标 pos 处。鼠标移动事件是攒到下一帧开头才发出去的, 而 process_frame 信号在那一步的 _process 之前发出,
## 所以要等两帧: 第二帧的信号时, 跟着鼠标走的东西(手里的物品 / 提示框)已经按新位置更新过了
## 敲一下真实的按键(InputEventKey, 和键盘按下的一样走全套: 输入框先吃——_press 发的动作事件不进输入框)。
## ch 是这个键打出来的字(字母), 不是字的键给 ""
func _tap_key(code: Key, ch: String) -> void:
	var down := InputEventKey.new()
	down.keycode = code
	down.physical_keycode = code
	down.unicode = ch.unicode_at(0) if not ch.is_empty() else 0
	down.pressed = true
	Input.parse_input_event(down)
	await _step(1)
	var up: InputEventKey = down.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await _step(1)
	_release_all()

func _mouse_move(pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = _to_window(pos)
	ev.global_position = ev.position
	Input.parse_input_event(ev)
	await get_tree().process_frame
	await get_tree().process_frame

## 按下鼠标(button, 可带 Shift), 不松开
func _mouse_down(pos: Vector2, button := MOUSE_BUTTON_LEFT, shift := false) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = _to_window(pos)
	ev.global_position = ev.position
	ev.button_index = button
	ev.pressed = true
	ev.shift_pressed = shift
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	Input.parse_input_event(ev)
	await get_tree().process_frame

func _mouse_up(pos: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = _to_window(pos)
	ev.global_position = ev.position
	ev.button_index = button
	ev.pressed = false
	Input.parse_input_event(ev)
	await get_tree().process_frame

## 在界面坐标 pos 处点一下鼠标(可带 Shift)
func _mouse_click(pos: Vector2, button := MOUSE_BUTTON_LEFT, shift := false) -> void:
	await _mouse_move(pos)
	await _mouse_down(pos, button, shift)
	await _mouse_up(pos, button)

## 从 from 按下、拖到 to 松开
func _mouse_drag(from: Vector2, to: Vector2) -> void:
	await _mouse_move(from)
	await _mouse_down(from)
	await _mouse_move(to)
	await _mouse_up(to)

## 在界面坐标 pos 处滚一下鼠标滚轮(down = 往下), 再走 2 帧(滚动条跟着事件走, 排版在下一帧)。
## 和真的滚轮一样按下、松开发一对: 只发按下的话引擎认为那个键一直按着, 后面的点击会交给滚轮时鼠标下面的那个控件, 不是点在哪个控件上就是哪个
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

## 按一下某个按键动作(通过输入事件, 走 _unhandled_input), 再走 2 帧
func _press(action: String) -> void:
	var down := InputEventAction.new()
	down.action = action
	down.pressed = true
	Input.parse_input_event(down)
	await _step(1)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)
	await _step(1)

## 点一下某个按键动作(按下走 1 帧, 松开再走 1 帧), 直接走 Input 的动作状态: 人物每帧开头轮询的就是它
func _tap(action: String) -> void:
	Input.action_press(action)
	await _step(1)
	Input.action_release(action)
	await _step(1)

## 搓一条指令: 依次点按 dirs 里的方向键, 再按 button
func _command(dirs: Array, button: String) -> void:
	for action: String in dirs:
		await _tap(action)
	await _tap(button)

## 冲刺的输入: 双击 action(两下之间松开一帧), 第二下按住不放
func _double_tap(action: String) -> void:
	Input.action_press(action)
	await _step(1)
	Input.action_release(action)
	await _step(1)
	Input.action_press(action)
	await _step(1)

## 一帧一帧地走, 直到 cond 为真(最多 max_frames 帧)。返回有没有等到
func _until(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await _step(1)
	return cond.call()

## 技能提示框里的数值行: 标签 -> 内容
func _tooltip_rows(skills_ui: CanvasLayer) -> Dictionary:
	var rows := {}
	var labels: Array = skills_ui._tt_rows.get_children()
	for i in range(0, labels.size() - 1, 2):
		rows[labels[i].text] = labels[i + 1].text
	return rows

## 说明面板里现在显示着的几行字(刚重建的时候, 旧的 Label 要到帧末才释放, 不算)
func _help_texts(hud: CanvasLayer) -> PackedStringArray:
	var texts: PackedStringArray = []
	for label in hud._help.get_children():
		if label is Label and not label.is_queued_for_deletion():
			texts.append(label.text)
	return texts

## FX 层里有没有飘着这句字
func _floating(main: Node2D, text: String) -> bool:
	for f in main.get_node("FX").get_children():
		if f is FloatingText and f.text == text:
			return true
	return false

## FX 层里飘着这句字的那个飘字(颜色 / 字号), 没有返回 null。飘着好几个一样的(最早的那个)时见 _floating_newest
func _floating_node(main: Node2D, text: String) -> FloatingText:
	for f in main.get_node("FX").get_children():
		if f is FloatingText and f.text == text:
			return f
	return null

## FX 层里飘着这句字的飘字里最新的那一个(同一句话前面还飘着一个的时候用它), 没有返回 null
func _floating_newest(main: Node2D, text: String) -> FloatingText:
	var fx: Node = main.get_node("FX")
	for i in range(fx.get_child_count() - 1, -1, -1):
		var f: Node = fx.get_child(i)
		if f is FloatingText and (f as FloatingText).text == text:
			return f
	return null

## 房间内容是否摆放合法: 怪物不压障碍, 而且离每个门的进出落点都有距离
func _content_is_valid(r: Room) -> bool:
	var blocks: Array[Rect2] = []
	for node in r.world.get_children():
		if node is Obstacle:
			blocks.append(node.footprint())
	var entries: Array[Vector2] = []
	for dir: int in DungeonLayout.DIRS:
		for i in r.arena.door_count(dir):   # 一条边上可能有好几扇门
			entries.append(r.arena.door_arrival(dir, r.arena.door_center(dir, i)))
	for m in r.monsters:
		if not is_instance_valid(m):   # 已经打死、释放掉的
			continue
		var area := Rect2(m.global_position - m.footprint * 0.5, m.footprint).grow(22.0)
		for b in blocks:
			if area.intersects(b):
				return false
		for e in entries:
			if m.global_position.distance_to(e) < 150.0:
				return false
	return true

## 读一份翻译表(CSV): {"header": 表头, "locales": 表头里的语言(第一列是源语言; ?plural 这种特殊的列不算), "rules": 表里 ?pluralrule 行给的语言 -> 复数规则,
## "rows": [...]}。普通的一行: {语言: 这一格}。
## 复数的句子(第一格 = 单数原文, ?plural 那一格 = 复数原文, 见 i18n.gd 的文件头)连同它下面第一格空着的行并成一行, 多两项:
## "plural" 是复数原文, "forms" 是 {语言: [第 1 种形式, 第 2 种 ...]}(和导入器的读法一样)
func _read_table(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	var header: PackedStringArray = []
	var locales: PackedStringArray = []
	var rules: Dictionary = {}
	var rows: Array = []
	var block: Dictionary = {}   # 正在读的复数块(没在读 = 空)
	while not f.eof_reached():
		var cells := f.get_csv_line()
		if cells.size() == 1 and cells[0] == "":
			continue   # 末尾的空行
		if header.is_empty():
			header = cells
			locales.append(cells[0])   # 第一列是源语言
			for i in range(1, cells.size()):
				if not cells[i].begins_with("?") and not cells[i].begins_with("_"):
					locales.append(cells[i])   # ?plural / ?context 这些特殊的列和 _ 开头的列(注释)不是语言
			continue
		var key: String = cells[0]
		var plural: String = cells[header.find("?plural")] if header.has("?plural") and header.find("?plural") < cells.size() else ""
		if key.to_lower() == "?pluralrule":
			for i in range(1, mini(cells.size(), header.size())):
				if cells[i] != "" and locales.has(header[i]):
					rules[header[i]] = cells[i]
			continue
		# 复数块被下一条有内容的句子结束(和导入器一样)
		if not block.is_empty() and (key != "" or plural != ""):
			rows.append(block)
			block = {}
		if plural != "":
			block = {locales[0]: key, "plural": plural, "forms": {}}
		elif block.is_empty():
			if key != "":
				var row := {}
				for i in mini(cells.size(), header.size()):
					row[header[i]] = cells[i]
				rows.append(row)
			continue
		# 复数块的第一行 / 后面第一格空着的行: 不是空的格子是这种语言的下一种形式
		for i in range(1, mini(cells.size(), header.size())):
			if locales.has(header[i]) and cells[i] != "":
				var forms: Array = (block["forms"] as Dictionary).get(header[i], [])
				if forms.is_empty():
					block[header[i]] = cells[i]   # 第 1 种形式也是这种语言"这一格"的译文
				forms.append(cells[i])
				block["forms"][header[i]] = forms
	if not block.is_empty():
		rows.append(block)
	return {"header": header, "locales": locales, "rules": rules, "rows": rows}

## HUD 上 key 那一行的字(sub = 名字下面的一行, lane = 当前格 ...)
func _hud_label(main: Node2D, key: String) -> String:
	var labels: Dictionary = main.get_node("HUD")._labels
	return labels[key].text if labels.has(key) else "<no label %s>" % key

## 把职业表里基础职业(排最前面的那一档)的 special 换成这一块(erase = true 时哪一档都不写), 重读一遍:
## 测特殊能力条写坏了 / 没有的时候的样子。别的档都拿掉, 沿链继承基础职业的那一条
func _use_class_special(special: Variant, erase := false) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JobDB.PATH))
	var first := true
	for c in data["classes"]:
		c.erase("special")
		if first and not erase:
			c["special"] = special
		first = false
	JobDB._reset()
	JobDB._loaded = true   # 先标上再解析(和 ensure_loaded 一个顺序): 解析中途的查询不会把真表读回来
	JobDB._parse(data)

# ---------------------------------------------------------------- 画面: Art / ArtNode / ArtFx
## 把配置读进来时的报错收进 errs 的那个 Callable(喂给各个表的 parse)
func _collect(errs: Array) -> Callable:
	return func(msg: String) -> void: errs.append(msg)

## 什么都不报的 Callable
func _quiet() -> Callable:
	return func(_msg: String) -> void: pass

## 配置里写的一段 visual 整理一遍, 错误收进 errs
func _art_of(raw: Variant, errs: Array, extra: Array = [], anchor := "bottom") -> Dictionary:
	return Art.parse(raw, "probe", _collect(errs), extra, anchor)

## 在当前房间里人物脚下摆一个陷阱(away = 伤人范围的中心离人物脚底多远)。id 是陷阱表里的
func _spawn_trap(main: Node2D, id: String, away := Vector2.ZERO) -> Trap:
	var t: Trap = TrapDB.spawn(id)
	var room := _room(main)
	var foot: Vector2 = room.world.to_local(_player(main).global_position) + away
	t.position = foot + Vector2(0.0, -t.def.size.y * 0.5)   # 陷阱的原点 = 范围的后沿中点: 范围的中心对着 foot
	t.arena = room.arena
	t.level = room.level
	room.world.add_child(t)
	return t

## Sound 里正在放 path 这个文件的播放器(没有 = null)
func _voice_playing(path: String) -> AudioStreamPlayer:
	for p in get_tree().root.get_node("Sound")._voices:
		if p.playing and p.stream != null and p.stream.resource_path == path:
			return p
	return null

## audio.json 里叫 id 的那一段音效正在响(它的任何一个文件); 没配的 id 永远是 false
func _heard(id: String) -> bool:
	for path in AudioDB.sound(id).get("files", []):
		if _voice_playing(str(path)) != null:
			return true
	return false

## 清掉测试自己的设置文件(开关和按键, Settings): 文件删掉, 按键套回 project.godot 的那一套
func _wipe_options() -> void:
	if FileAccess.file_exists(Settings.save_path):
		DirAccess.remove_absolute(Settings.save_path)
	InputMap.load_from_project_settings()

## 手工摆的三个大房间(场景里的测试 / 截图用)。门按锚格算: 起点 3 x 2 的锚格在右下角, 右边一格宽、两格深的房间的锚格是它自己,
## 下面 2 x 1 的房间的锚格在右上角——
##   SSS.      起点 ↔ 右边的房间(右门 y = 1184)、起点 ↔ 下面的房间(下门 x = 2560); 下面那间的右门是手工加的(add_door, y = 1904),
##   SSSB      通右边的房间——所以右边的房间左边有两扇门, 一扇通起点房、一扇通下面的房间(生成的布局每个方向最多一扇, 固定关卡才这样摆)
##   .CCB
func _wide_layout() -> DungeonLayout:
	var layout := DungeonLayout.from_rooms([
		RoomDef.new(Vector2i(0, 0), Vector2i(3, 2), RoomDef.Kind.NORMAL, Vector2i(2, 1)),
		RoomDef.new(Vector2i(3, 1), Vector2i(1, 2), RoomDef.Kind.NORMAL),
		RoomDef.new(Vector2i(1, 2), Vector2i(2, 1), RoomDef.Kind.NORMAL, Vector2i(1, 0)),
	], Vector2i(0, 0), Vector2i(3, 1))
	layout.add_door(Vector2i(1, 2), DungeonLayout.Dir.RIGHT, Vector2i(3, 1), 2.0 + 464.0 / 720.0)
	return layout

## 城镇 / 区域里通往 target_id(区域 / 地牢的 id)的那扇门所在的场地, 没有返回 null
func _district_of_gate(m: PlaceMap, target_id: String) -> Place:
	var d := m.def.place_of_portal(target_id)
	return m.place_at(d.cell) if d != null else null

## 找当前地牢里第一个有 id 这种怪的房间(跳过去, 顺手关掉那个房间里怪物的 AI), 返回房间里的怪物; 都没有返回空数组
func _monsters_with(main: Node2D, id: String) -> Array[Monster]:
	var d := _dungeon(main)
	for c in d.layout.cells:
		if c == d.layout.start_cell:
			continue
		d.jump_to(c)
		await _step(2)
		_pacify(main)
		for m in d.room.monsters:
			if m.def != null and m.def.id == id:
				return d.room.monsters
	var none: Array[Monster] = []
	return none

# ---------------------------------------------------------------- 城镇配置
## 喂 TownDB 一份配置(不动真正的配置文件), 返回它报出来的错误。之后要 _reset() + ensure_loaded() 重新读真正的配置
func _town_errors(data: Dictionary) -> PackedStringArray:
	TownDB._reset()
	TownDB._parse(data)
	TownDB._loaded = true   # 不然下面第一次查询会去读真正的配置文件
	return TownDB.errors

## 报错列表里有没有含这句话的一条(str(整个列表)里的引号是转义的, 所以一条一条找)
func _says(errors: PackedStringArray, part: String) -> bool:
	for e in errors:
		if e.contains(part):
			return true
	return false

## 报错列表里每一句都有一份吗: 都有返回 "", 不然返回缺的那几句
func _missing(errors: PackedStringArray, parts: Array) -> String:
	var missed: PackedStringArray = []
	for part in parts:
		if not _says(errors, str(part)):
			missed.append(str(part))
	return "" if missed.is_empty() else "missing: %s" % str(missed)

## 列表里是否全是活着的节点(遍历用非类型化的 Array: 已释放的节点不能进类型化的参数)
func _all_alive(list: Array) -> bool:
	for node in list:
		if not is_instance_valid(node):
			return false
	return true

## 房间 World 里的全部障碍
func _obstacles_in(r: Room) -> Array:
	var result: Array = []
	for node in r.world.get_children():
		if node is Obstacle:
			result.append(node)
	return result

## 房间里的障碍是不是都让开了: 每扇门内侧的留空(Room._door_keep_out, 大房间里按房间的大小放大)和怪物的堆
## (两个单元以上的房间里先定堆再摆障碍, 障碍离堆至少 PACK_CLEAR)
func _obstacles_are_polite(r: Room) -> bool:
	var ground := Rect2(r.arena.position, r.arena.size)
	for ob in _obstacles_in(r):
		var fp := Rect2(r.to_local(ob.global_position), ob.size)   # 世界坐标 -> 房间内坐标(留空和堆都是房间内坐标)
		for door in r.layout.doors_from(r.cell):
			var at := r.to_local(r.arena.door_arrival(door.dir, r.door_along(door)))
			if fp.intersects(r._door_keep_out(door.dir, ground, at)):
				return false
		for p in r.packs:
			if fp.intersects(p.grow(Room.PACK_CLEAR)):
				return false
	return true

## 房间里的怪物各是怪物表里的哪一种(按顺序)
func _ids_of(r: Room) -> Array:
	var result := []
	for m in r.monsters:
		result.append(m.def.id if m.def != null else "")
	return result

## 物品栏里放着 id 这个物品的第一个格子, 没有返回 null
func _ref_of(inv: Inventory, id: String) -> Inventory.Ref:
	for tab in inv.bag:
		for i in inv.bag[tab].size():
			var s: ItemStack = inv.bag[tab][i]
			if s != null and s.def.id == id:
				return Inventory.Ref.bag(tab, i)
	return null

## 测试用的一种消耗品(不走配置文件): id / 效果 / 冷却
func _make_potion(id: String, effect: Dictionary, cooldown := 0.0) -> ItemDef:
	var def := ItemDef.new()
	def.id = id
	def.display_name = id.capitalize()
	def.type = ItemDef.Type.CONSUMABLE
	def.rarity = "common"
	def.max_stack = 9
	def.effect = effect
	def.cooldown = cooldown
	return def

## 按文字找一个按钮
func _find_button(node: Node, text: String) -> Button:
	if node is Button and node.text == text:
		return node
	for child in node.get_children():
		var found := _find_button(child, text)
		if found != null:
			return found
	return null

## 在当前房间里放一个可破坏物: foot(世界坐标)= 它的落脚点(占地区域的中心)。
## 等级 / 难度不传就用这个房间的(和怪一样); 传了等级(level >= 0)就用传的, 难度是 diff
func _spawn_breakable(main: Node2D, id: String, foot: Vector2, level := -1, diff: GameData.DifficultyDef = null) -> Breakable:
	var b: Breakable = BreakableDB.spawn(id)
	var room := _room(main)
	b.position = room.world.to_local(foot) - b.size * 0.5
	b.arena = room.arena
	b.level = room.level if level < 0 else level
	b.difficulty = room.difficulty if level < 0 else diff
	room.world.add_child(b)
	return b

## 房间里还活着的可破坏物当场删掉(不走碎的那一套, 不掉东西), 等一帧让它们从登记表里注销
func _clear_breakables(main: Node2D) -> void:
	var battle: BattleSpace = main.get_node("Battle")
	for b in battle.breakables:
		b.queue_free()
	await _step(1)

## 可破坏物还活着、还剩 n 下才碎。等的过程中它可能已经碎了(节点到帧末就释放): lambda 里直接读 crate.left 会碰到已释放的节点,
## 测试会就地中断、后面的成片失败
func _left_is(b, n: int) -> bool:
	return is_instance_valid(b) and not b.is_broken() and b.left == n

## 可破坏物已经碎了(节点释放了, 或者 left 到了 0、还没到帧末)
func _is_smashed(b) -> bool:
	return not is_instance_valid(b) or b.is_broken()

## 地上的东西(金币堆 + 物品)全收走: 不算捡(不进这一趟的记录), 只清场
func _sweep_ground(world: Node) -> void:
	for p in _piles(world):
		p.take(p.amount)
	for g in _ground(world):
		g.take(g.stack.count)

## 测试用的一招(近身判定): 判定框横向 +-reach(不写 300)、贴着地面往上 60, 第 from 秒生效到第 to 秒, 整个动作 0.6 秒。
## hitstop 特意写大(0.3 秒): 打中怪人物要顿帧, 打中可破坏物不该顿。segments = 后面几段的 [[from, to], ...], 每一段各放一个判定框
func _smash_def(from := 0.05, to := 0.1, segments: Array = [], reach := 300.0) -> AttackDef:
	var def := AttackDef.make({"damage": 1, "duration": 0.6, "active_from": from, "active_to": to, "box": Rect2(-reach, 0.0, reach * 2.0, 60.0),
		"hitstop": 0.3, "stun": 0.0, "knockback": 0.0, "lunge": 0.0})
	for span: Array in segments:
		def.segments.append(AttackDef.make({"damage": 1, "active_from": span[0], "active_to": span[1], "box": Rect2(-300.0, 0.0, 600.0, 60.0),
			"hitstop": 0.3, "stun": 0.0, "knockback": 0.0}))
	return def

## caster 现在放出去的近身判定(Strike), 按放出来的先后: 判定窗口开着的才算(实体自己身上不挂判定框, 见 Entity._release);
## 作废掉了的当场撤掉判定框, 节点要到帧末才释放——那段时间里它还在登记表上, 但不算"放出去的"
func _strikes_of(caster: Entity) -> Array[Strike]:
	var found: Array[Strike] = []
	if caster.battle == null:
		return found
	for h in caster.battle.hazards:
		if h is Strike and h.caster == caster and not h.hitboxes.is_empty():
			found.append(h)
	return found

## 清场(放出去的东西那几组测试用): 技能留在场上的飞行物 / 区域、场上的怪当场删掉——不走 die(), 不掉东西、不给经验; 等一帧让它们从登记表里注销
func _clear_field(main: Node2D) -> void:
	var battle: BattleSpace = main.get_node("Battle")
	for h in battle.hazards:
		h.queue_free()
	for e in battle.entities:
		if e is Monster:
			e.queue_free()
	await _step(1)

## 等 node 真的释放掉(最多 max_frames 帧), 返回有没有等到。node 释放之后不能让 lambda 直接捕它(引擎每次调用都会报一行
## "Lambda capture ... was freed"): 它包在数组里, 读出来的是一个已经失效的引用, 只拿来问 is_instance_valid
func _until_freed(node: Node, max_frames: int) -> bool:
	var box := [node]
	return await _until(func() -> bool: return not is_instance_valid(box[0]), max_frames)

## 人物手上的动作播完、能动手了之后(最多等 90 帧)直接按 def 出手: 不走 MP / 冷却, 测试里连着放同一个技能用
func _cast_now(main: Node2D, def: AttackDef) -> bool:
	var player := _player(main)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK and not player.is_disabled(), 90)
	return player.start_attack(def)

## 报错列表里有没有哪一条包含 fragment(一条一条找: str() 里整份列表的引号是转义过的, 不能对整体做)
func _reports(errors: PackedStringArray, fragment: String) -> bool:
	for e in errors:
		if e.contains(fragment):
			return true
	return false

# ---------------------------------------------------------------- 魔法纹章(女巫师)
## 生成主场景并进单房间的地牢, 新人物是女巫师(和选人界面定职业走的是同一个口子: Game.new_class)
func _spawn_sorceress() -> Node2D:
	Game.new_class = "sorceress"
	return await _spawn_main()

## 技能提示框里 label 那一行后面那个字的颜色(没有这一行返回全透明)
func _tooltip_color(skills_ui: CanvasLayer, label: String) -> Color:
	var kids: Array = skills_ui._tt_rows.get_children()
	for i in range(0, kids.size() - 1, 2):
		if kids[i].text == label:
			return kids[i + 1].get_theme_color("font_color")
	return Color(0.0, 0.0, 0.0, 0.0)

## 一个带属性加成的增益技能(测试用): stats 是 {属性的键: Scaled}
func _test_buff(id: String, stats: Dictionary) -> SkillDef:
	var def := SkillDef.new()
	def.id = id
	def.display_name = id.capitalize()
	def.type = SkillDef.Type.BUFF
	def.buff_time.base = 10.0
	def.stats = stats
	return def

## key 这个窗口在屏幕上的矩形
func _win_rect(key: String) -> Rect2:
	return UiWindow.find(key).panel.get_global_rect()

## 说明面板里现在看得见的几行字(被开着的窗口压住的行收起来了, 见 HUD._yield_to_windows)
func _help_visible(hud: CanvasLayer) -> PackedStringArray:
	var texts: PackedStringArray = []
	for label in hud._help.get_children():
		if label is Label and not label.is_queued_for_deletion() and label.is_visible_in_tree():
			texts.append(label.text)
	return texts

## world(房间 / 场地的 World)里地上的金币堆
func _piles(world: Node) -> Array[GroundGold]:
	var result: Array[GroundGold] = []
	for node in world.get_children():
		if node is GroundGold and not node.is_queued_for_deletion():
			result.append(node)
	return result

## place 这块场地里名字叫 label 的 NPC 摆设; 没有返回 null
func _npc_of(place: Place, label: String) -> Prop:
	for node in place.world.get_children():
		var npc := node as Prop
		if npc != null and npc.kind == Prop.Kind.NPC and npc.label == label:
			return npc
	return null

# ---------------------------------------------------------------- 存档
## 一份"玩了一会儿"的存档(SaveDB 的格式): 5 级、学了两个技能、技能栏(只写了前两格)、
## 物品栏 / 装备 / 快捷栏 / 金币 / 回购、通关记录。测试里拿它喂校验、写进文件、给选人界面看
func _sample_save() -> Dictionary:
	var spent := SkillDB.sp_spent(SkillDB.skill("basic_mastery"), 2) + SkillDB.sp_spent(SkillDB.skill("rising_slash"), 3)
	return {
		"version": SaveDB.VERSION, "created": 1700000000, "saved": 1700000100,
		"player": {
			"level": 5, "exp": 45,
			"skills": {"sp": spent + 123, "ranks": {"basic_mastery": 2, "rising_slash": 3}, "hotbar": ["rising_slash", "war_cry"]},
			"inventory": {
				"gold": 1234,
				"bag": {"equipment": [{"id": "iron_sword"}, {"id": "swift_boots"}], "consumable": [{"id": "potion_hp_small", "count": 5}], "material": [{"id": "slime_jelly", "count": 3}]},
				"equipped": {"weapon": {"id": "training_sword", "count": 1}, "top": {"id": "leather_coat", "count": 1}},
				"quick": [{"id": "potion_hp_small", "count": 3}],
				"buyback": {"general_store": [{"id": "copper_ring", "count": 1, "total": 45}]},
			},
		},
		"cleared": {"forest_trail": 2, "thunder_ruins": 1},
	}

## 一份存档过一遍 JSON(数字读回来都是 float, 和真读文件一样)再校验
func _clean_save(raw: Dictionary) -> Dictionary:
	return SaveDB.sanitize(JSON.parse_string(JSON.stringify(raw)))

## 生成选人界面(不真的进游戏: launches 关着, 只收 play_requested); 鼠标挪开, 别停在按钮上
func _spawn_title() -> TitleScreen:
	var title: TitleScreen = load("res://scenes/title.tscn").instantiate()
	title.launches = false
	get_tree().root.add_child(title)
	await get_tree().process_frame
	await _mouse_move(Vector2(30.0, 700.0))
	return title

## 按一下键盘上的 code 这个键: 真的按键事件(键码和物理键码都写上, 按物理键码的 / 按键码的绑定都对得上; InputEventAction 对不上), 再走 2 帧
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

# ---------------------------------------------------------------- 职业: 配置
## 把一份改过的职业表喂给 JobDB 重读一遍(不走 ensure_loaded: 不读文件)。之后要 JobDB._reset() + ensure_loaded() 换回真表
func _use_classes(data: Dictionary) -> void:
	JobDB._reset()
	JobDB._loaded = true
	JobDB._parse(data)

## 把一份改过的特性表喂给 TraitDB 重读一遍(同 _use_classes; 特性表读的时候要对着技能表查, 所以先把技能表读进来)
func _use_traits(data: Dictionary) -> void:
	SkillDB.ensure_loaded()
	TraitDB._reset()
	TraitDB._loaded = true
	TraitDB._parse(data)

## 把一份改过的技能表喂给 SkillDB 重读一遍(同 _use_classes)
func _use_skills(data: Dictionary) -> void:
	JobDB.ensure_loaded()
	SkillDB._reset()
	SkillDB._loaded = true
	SkillDB._parse(data)

## 一串职业 def 的 id(_test_jobs_config 用; _ids_of 是房间刷怪那个)
func _class_ids(list: Array[JobDef]) -> PackedStringArray:
	var out := PackedStringArray()
	for c in list:
		out.append(c.id)
	return out

## 只在刻意把不同职业的机制拼在同一人身上的测试中借招，测试结束后重读技能表。
func _probe_moves(ids: Array) -> void:
	for id: String in ids:
		SkillDB.skill(id).owner_class = ""

## 技能表里 class_id 的人物看得到 / 看不到这几个技能(want 是 [id, 该不该看得到, ...] 成对)
func _shown(class_id: String, want: Array) -> bool:
	var ok := true
	for i in range(0, want.size(), 2):
		var found := false
		for def in SkillDB.skills_for(class_id):
			found = found or def.id == str(want[i])
		ok = ok and found == bool(want[i + 1])
	return ok

## 报错列表的第一条(一条都没有是空串): 断言里直接写 errs[0] 的话, 规则被改坏得一条都不报时就是脚本错误, 这个测试函数就地断掉、后面的检查全没了
func _first_err(errs: Array) -> String:
	return str(errs[0]) if not errs.is_empty() else ""

## 身上 kind 这种护盾的一项(amount / amount_total / left / total); 没有这种护盾、或者没有这一项时是 -1。
## 断言里直接写 shields[kind]["amount"] 的话, 规则被改坏、护盾没了的时候是脚本错误——测试函数就地断掉, 收场(读回真的表)跑不到, 后面的测试跟着出错(任务 54 的变异检查)
func _shield_stat(e: Entity, kind: int, key: String) -> float:
	var s: Dictionary = e.shields.get(kind, {})
	return float(s[key]) if s.has(key) else -1.0

## 提示框里 value_lines 的那几行拼成 标签 -> 内容
func _rows_of(lines: Array) -> Dictionary:
	var rows := {}
	for line in lines:
		rows[str(line["label"])] = str(line["text"])
	return rows

## 把道具表里的一件装备穿到人物身上(先放进物品栏)
func _wear(player: Player, id: String) -> void:
	var inv := player.inventory
	if _ref_of(inv, id) == null:
		inv.add(ItemDB.item(id))   # 物品栏里没有才新添一件: 每穿一次添一件的话装备页会塞满, 后面脱都脱不下来(脱下的没地方放)
	inv.equip_from(_ref_of(inv, id))

func _real_monsters() -> void:
	MonsterDB._reset()
	MonsterDB.ensure_loaded()

## 怪物表重读一遍: id 这一行的 picture 换成 picture(不写 = 这一行不带 picture); add = 追加一种怪(抄史莱姆那一行, 改 id / 名字, 并上 extra)。
## 用完 _real_monsters() 读回真的
func _use_monster_picture(id: String, picture: Variant, add: Dictionary = {}) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	for m in data["monsters"]:
		if m["id"] == id:
			m.erase("picture")
			if picture != null:
				m["picture"] = picture
	if not add.is_empty():
		var row: Dictionary = (data["monsters"][0] as Dictionary).duplicate(true)
		row["id"] = add["id"]
		row["name"] = add.get("name", "Picture Slime")
		if add.has("picture"):
			row["picture"] = add["picture"]
		if add.get("no_scene", false):
			row.erase("scene")
		if add.has("scene"):
			row["scene"] = add["scene"]
		if add.has("ally"):
			row["ally"] = add["ally"]
		if add.has("extra"):
			row.merge(add["extra"], true)   # 别的字段并上去
		data["monsters"].append(row)
	MonsterDB._reset()
	MonsterDB._loaded = true
	MonsterDB._parse(data)

## 女巫师把任务 66 的六个技能都学了(重击天生 1 级, 别的学到 1 级): 技能栏空着, 技能栏的键只能靠指令放。MP 回满、关掉自然回复
func _learn_sorceress(player: Player) -> void:
	player.level = 30
	player._refresh_stats()
	player.skills.add_sp(200)
	for id in SORCERESS_SKILLS:
		if not player.skills.is_learned(id):
			player.skills.learn(id, player.level)
	player.mp = float(player.max_mp)
	player.mp_regen = 0.0

## 属性自带的附加效果(combat.element.effects)读进来的那一块; 测试里把几率改成 0 / 100 好下断言, 用完 _restore_element_effects 放回去
func _element_effects() -> Dictionary:
	CharacterDB.ensure_loaded()
	return CharacterDB._element_effects

func _restore_element_effects(kept: Dictionary) -> void:
	CharacterDB._element_effects = kept.duplicate(true)

## 一种属性的附加效果里叫 kind 的那种异常状态的发动几率改成 chance(没有这一种返回 false)
func _set_effect_chance(element: AttackDef.Element, kind: String, chance: float) -> bool:
	for spec: Dictionary in CharacterDB.element_effect(element).get("ails", []):
		if str(spec["kind"]) == kind:
			spec["chance"] = chance
			return true
	return false

## 一个只罩得住一个人多的判定段: 地上的范围是出招的人前面 away 像素处、宽 60 纵深 40 的一小块——同一纵深处离它 140 像素以外的怪碰不到。
## 伤害 10、不击退不顿帧、硬直 0.2 秒; props 里的字段盖在上面。_land_hit 用它
func _aim(away: float, props: Dictionary) -> AttackDef:
	var d := {"damage": 10, "knockback": 0.0, "hitstop": 0.0, "stun": 0.2, "box": Rect2(0.0, 0.0, 900.0, 400.0),
		"area": HitArea.rect(away - 30.0, -20.0, 60.0, 40.0)}
	for key in props:
		d[key] = props[key]
	return AttackDef.make(d)

## attacker 用 def 打一下(走真的结算 BattleSpace._resolve): 在 attacker 脚下开一个近身判定, 走几帧。
## 返回打中 target 的那个判定框(没打中是 null)
func _land_hit(main: Node2D, attacker: Entity, target: Entity, def: AttackDef) -> Hitbox:
	var battle: BattleSpace = main.get_node("Battle")
	var got: Array = []
	var listen := func(_a: Entity, t: Entity, box: Hitbox, _d: int) -> void:
		if t == target:
			got.append(box)
	battle.hit_landed.connect(listen)
	var room := _room(main)
	Strike.open(room.world, room.arena, attacker, def)
	await _step(4)
	battle.hit_landed.disconnect(listen)
	return got[0] if not got.is_empty() else null

## 一个放技能用的女巫师: 站在 (300, 416) 朝右, 六个技能都学了。返回 [main, player]
func _spawn_witch() -> Array:
	var main := await _spawn_sorceress()
	_pacify(main)
	var player := _player(main)
	_learn_sorceress(player)
	player.global_position = _at(main, Vector2(300.0, 416.0))
	player.facing = 1
	await _step(3)
	return [main, player]

## 一只挨得住的史莱姆(AI 关着, 5000 血), 放在房间坐标 (300 + away, 416)
func _dummy(main: Node2D, away: float) -> Monster:
	var m := _spawn_monster(main, "slime", Vector2(300.0 + away, 416.0))
	m.max_hp = 5000
	m.hp = 5000
	return m

## 任务 74 的测试里放一只怪: AI 开着, 两次出手之间的间隔先拉满(考的是走位, 不让它出手; 要它出手的那些段自己把间隔归零)
func _ai_spawn(main: Node2D, id: String, at: Vector2) -> Monster:
	var m: Monster = MonsterDB.spawn(id)
	m.ai_enabled = true
	m.position = _at(main, at)
	m._cooldown = 99.0
	_room(main).world.add_child(m)
	return m

## 把人物摆到 at 站好(挨过打会硬直 / 击退, 每次都拨回站立)
func _ai_park(player: Player, at: Vector2) -> void:
	player.global_position = at
	player.knockback = Vector2.ZERO
	player.velocity = Vector2.ZERO
	player._enter_state(Entity.State.IDLE)

## 等到 m 站定(速度是零)。放下去的头两帧它可能还没动, 先走两帧再等。返回有没有等到
func _ai_settled(m: Monster, max_frames := 320) -> bool:
	await _step(2)
	return await _until(func() -> bool: return m.velocity == Vector2.ZERO, max_frames)


# ---------------------------------------------------------------- 截图脚本
## 截图脚本的那几个文件是不是都编译得过: 入口 tests/capture.gd、底座 tests/capture_base.gd、tests/shots/ 下每一组的文件。
## 编译不过的返回它的路径, 都能编译返回 ""。测试里带着这一项: 截图脚本哪一组写坏了, 要到下一次拍截图才发现, 太晚
## (它和测试一样是用到哪一组才加载哪一组, 开头不会整个报一遍)
func _capture_compiles() -> String:
	for path in ["res://tests/capture.gd", "res://tests/capture_base.gd"]:
		var script: GDScript = load(path)
		if script == null or not script.can_instantiate():
			return path
	for file in DirAccess.get_files_at("res://tests/shots"):
		if not file.ends_with(".gd"):
			continue
		var script: GDScript = load("res://tests/shots/%s.gd" % file.trim_suffix(".gd"))
		if script == null or not script.can_instantiate():
			return "res://tests/shots/" + file
	return ""
