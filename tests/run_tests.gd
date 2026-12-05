extends Node
## 碰撞规则 + 地城房间系统 + 多街区的城镇 + 游戏流程(城镇 -> 大地图 -> 地牢) + 道具 / 物品栏 / 纸娃娃
## + 怪物掉落 / 地上的物品 / 拾取 + 技能树 / 技能栏 / 施放 + 人物属性 / 经验 / 等级
## + 生命值 / 法力值 / 特殊能力条的 HUD 和特殊能力条的规则 / 配置 + 怪物头顶的等级 / 名字 / 分层血条、精英 / Boss 的大血条和出场提示
## + 世界地图的配置 / 难度 / 在大地图上选地牢 + 怪物表 / 地牢刷什么怪 + 倒地 / 起身(击飞落地倒地、起身无敌)
## + 暴击 / 命中 / 回避(等级压制) / 施放速度 + 金币 / 商店(掉在地上的金币、买 / 卖 / 回购、商店窗口)
## + 存档(存档文件和它的校验、改动自动存、开局读档、选人界面)
## + 窗口的位置(拖动、贴角记进设置文件、提到最前; 面板按行让位; 技能树的视口滚动)
## + 怪物的招(多段普攻、按冷却 / 距离 / 权重出的技能、飞行物 / 持续区域 / 减益打人物、远程怪、魔法型怪、经验写在怪物表里)
## + 刷怪的进阶(权重 / 一个房间里的上限、精英房 = 固定几只精英 + 小怪、写坏的配置和放不下的刷怪表、大房间按单元分堆、远程怪的站位、HUD 上的怪物值)
## + 属性强化 / 抗性、异常状态(属强进伤害; 异常状态的发动几率 / 异常抗性 / 持续伤害 / 眩晕 / 冰冻 / 束缚, 状态图标; 配置、规则、界面)
## + 近身判定 = 放出去的一个不动的判定区(静止的弹幕: 判定窗口一到出现在施放者脚边、之后不跟着人走, 自己会没, 打断了跟着没; 出招中身体的包围盒不变)
## + 地城生成的改进(带着回溯的搜索: 小地城不兜底、Boss 房比别的每一间都深、够得着的距离、随机性; 大房间里先定怪物的堆再摆障碍、障碍按地面的面积、门内侧的留空放大)
## + 城镇小地图(右上角的面板: 街区的方块、走得通才连线、门 / 商店的记号、悬停看街区的名字和里面有什么)
## + 城镇的配置(towns.json: 城镇 / 街区 / 出口 / 门 / 大方块 / 摆设 / 配色的读取和校验、补的空城镇、写死的布局数据外置之后逐字段等价)
## + 可破坏物(breakables.json 和地牢配置里的 breakables: 木桶 / 罐子挨人物这边的打会碎、碎了掉东西; 配置、房间里的摆放、同格 / 一下算一下 / 飞行物 / 区域 / 召唤物、碎了之后)
## + 设置(开关和按键: 能改键的动作、冲突交换、至少留一个键、设置文件)、系统菜单 / 选项窗口(Esc、两页、改键的流程、键帽跟着换、返回角色选择 / 退出游戏)、指令的奖励和开关
## + 多语言的细节(可数的话按数量挑形式: 英文单 / 复数、中文一种、按语言的复数规则; 数字的写法: 千分位 / 小数点配在语言列表里、数字的字形由引擎换、金币 / 经验 / 小数跟着走)
## + 区域 / 地牢的解锁(到了等级、通关了前面的地牢才开: 配置的读取和校验、成了一圈的条件、开没开的查询、升级 / 通关之后开了的报一声、大地图上锁着的样子、锁着的进不去)
## + 多语言的自动化测试(无头运行, 不需要窗口):
##   godot --headless --path . --fixed-fps 60 res://tests/run_tests.tscn
## 作为普通场景启动, 这样编辑器 / 游戏环境与正常运行时完全一致。

## 单房间布局: 没有门, 碰撞规则的测试只关心规则本身
const SINGLE := [Vector2i.ZERO]
## 十字形布局: 中间的起点房四个方向都有门, 上面是 Boss 房
const CROSS := [Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]
const START := Vector2i.ZERO
const BOSS := Vector2i(0, -1)

var _checks := 0
var _failures := 0
var _test_def: GameData.DungeonDef = null
## 物品栏窗口(右下角)外面的一个点: 左上角说明面板的下面
const OUTSIDE := Vector2(400.0, 250.0)

func _ready() -> void:
	_run.call_deferred()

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

func _count_monsters(world: Node) -> int:
	var n := 0
	for node in world.get_children():
		if node is Monster:
			n += 1
	return n

func _monster_at(world: Node, pos: Vector2) -> Monster:
	for node in world.get_children():
		if node is Monster and node.global_position.distance_to(pos) < 0.5:
			return node
	return null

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

var _lethal: AttackDef = null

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

const DIR_ACTION := {
	DungeonLayout.Dir.LEFT: "move_left",
	DungeonLayout.Dir.RIGHT: "move_right",
	DungeonLayout.Dir.UP: "move_up",
	DungeonLayout.Dir.DOWN: "move_down",
}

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

## 把玩家摆到 portal 前面, 朝门里一直走, 直到走进门洞(城镇里的门: 大地图打开; 或走满 max_frames 帧)。返回是否触发了。
func _walk_into_portal(main: Node2D, portal: Portal, max_frames := 60) -> bool:
	var game := _game(main)
	var player := game.player
	player.global_position = Vector2(portal.global_position.x, portal.base_y() + 72.0)
	player.velocity = Vector2.ZERO
	Input.action_press("move_up")
	var started := false
	for i in max_frames:
		await _step(1)
		if game.transitioning or game.world_map_open:
			started = true
			break
	Input.action_release("move_up")
	return started

## 世界地图的界面
func _world_map(main: Node2D) -> WorldMapUI:
	return main.get_node("WorldMapUI")

## 黑屏过渡全黑时中间的两行字
func _fade_text(main: Node2D) -> Array:
	var game := _game(main)
	return [game._fade_title.text, game._fade_sub.text]

## 城镇的定义里通向 area_id 这个区域的门一共几扇
func _gates_to(town: GameData.MapDef, area_id: String) -> int:
	var n := 0
	for p in town.places:
		for portal in p.portals:
			if portal.target_id == area_id:
				n += 1
	return n

## 一种怪的全部招(普攻 + 技能)的动作数据, 怪物表里的原版
func _moves_of(def: MonsterDef) -> Array[AttackDef]:
	var result: Array[AttackDef] = []
	if def.attack != null:
		result.append(def.attack)
	for s in def.skills:
		result.append(s.attack)
	return result

## 怪物在怪物表里的原始数值 [生命, 攻击](还没有按地牢的等级 / 难度加强)
func _base_stats(m: Monster) -> Vector2i:
	return Vector2i(m.def.hp, m.def.attack.damage)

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

## FX 层里飘着这句字的那个飘字(颜色 / 字号), 没有返回 null
func _floating_node(main: Node2D, text: String) -> FloatingText:
	for f in main.get_node("FX").get_children():
		if f is FloatingText and f.text == text:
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
		var area := Rect2(m.global_position - m.footprint * 0.5, m.footprint).grow(8.0)
		for b in blocks:
			if area.intersects(b):
				return false
		for e in entries:
			if m.global_position.distance_to(e) < 150.0:
				return false
	return true

# ---------------------------------------------------------------- 多语言
## I18n.t("...") / I18n.f("...") / I18n.n("...") 的第一份原文
var _re_key := RegEx.create_from_string(r'I18n\.[tf]\("((?:[^"\\]|\\.)*)"')
## I18n.n("单数", "复数", ...): 两份原文(要写在同一行)
var _re_plural := RegEx.create_from_string(r'I18n\.n\("((?:[^"\\]|\\.)*)",\s*"((?:[^"\\]|\\.)*)"')
var _re_literal := RegEx.create_from_string(r'"((?:[^"\\]|\\.)*)"')
var _re_word := RegEx.create_from_string(r"[A-Za-z][A-Za-z0-9_]+")
var _re_placeholder := RegEx.create_from_string(r"%[-+ 0#]*[0-9]*(?:\.[0-9]+)?[dfgs%]")
var _re_subscript := RegEx.create_from_string(r'\[\s*"(?:[^"\\]|\\.)*"\s*\]')
var _re_i18n_call := RegEx.create_from_string(r"I18n\.[tfn]\(")
var _re_text_assign := RegEx.create_from_string(r"\.text\s*=\s*")
var _re_reason_emit := RegEx.create_from_string(r"\.emit\(def,\s*")
var _site_res: Array = []   # [调用的名字, 匹配它的 RegEx], 第一次扫描的时候建
## 哪些调用的第几个参数是给人看的文字(漏翻扫描按位置找, 别的参数里的键名 / 颜色值不算)
const TEXT_ARGS := {
	"UiKit.label": [0], "UiKit.button": [0], "show_banner": [0], "_flash_status": [0], "_row": [0, 1],
	"_label": [2], "_title": [1], "draw_string": [2], "draw_string_outline": [2], "FloatingText.spawn": [2],
}
## 不用翻译的词: 缩写, 属性的键(ItemDB.STAT_INFO 的键), 几个会出现在 .text = 右边的调用里的字典键, 战斗里的 "CRITICAL" / "Miss"(和 DNF 一样是英文)
const NEUTRAL_WORDS := ["HP", "MP", "SP", "EXP", "MAX", "Lv", "CRITICAL", "Miss",
	"atk", "matk", "def", "mdef", "hp", "mp", "str", "int", "vit", "spi", "move_speed", "attack_speed", "cast_speed", "basic", "skill",
	"crit", "mcrit", "crit_dmg", "hit", "evasion",
	"label", "text", "value", "bonus", "color"]
## 只画调试信息的脚本不在扫描范围里
const SKIP_SCRIPTS := ["debug_overlay.gd", "battle_space.gd"]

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

## 一种语言的复数规则里有几种形式(复数的句子里这种语言要给满这么多种): 表里 ?pluralrule 行写了就用它的,
## 不然用引擎自带的; 引擎也不认识的(源语言 en 不走规则)按英文算, 和引擎的兜底一样
func _nplurals(locale: String, table: Dictionary) -> int:
	var rule: String = table["rules"].get(locale, TranslationServer.get_plural_rules(locale))
	if rule == "":
		return 2
	return int(rule.get_slice("nplurals=", 1).get_slice(";", 0))

## 一句话里的占位符(%d / %s / %.0f / %% ...), 排好序。翻译前后的要一样
func _placeholders(text: String) -> PackedStringArray:
	var found: PackedStringArray = []
	for m in _re_placeholder.search_all(text):
		found.append(m.get_string())
	found.sort()
	return found

## 给模板里的占位符备好参数(按出现的顺序): 都填 n, %s 填它的字符串。复数的句子按数量取出来之后和表里对得上时用
func _fill(template: String, n: int) -> Array:
	var args: Array = []
	for m in _re_placeholder.search_all(template):
		var p: String = m.get_string()
		if not p.ends_with("%"):   # %% 是百分号本身, 不吃参数
			args.append(str(n) if p.ends_with("s") else n)
	return args

## arr 里的字和 texts 一不一样(资源里 Translation.messages 的值是 StringName 的数组; 装在数组里的 String 和 StringName 比相等是 false, 得先都变成 String)
func _same_text(arr: Variant, texts: Array) -> bool:
	if not (arr is Array) or (arr as Array).size() != texts.size():
		return false
	for i in texts.size():
		if str((arr as Array)[i]) != str(texts[i]):
			return false
	return true

func _script_files() -> PackedStringArray:
	var files: PackedStringArray = []
	for file in DirAccess.get_files_at("res://scripts"):
		if file.ends_with(".gd") and not SKIP_SCRIPTS.has(file):
			files.append(file)
	files.sort()
	return files

## data/*.json 里 name / desc / blurb / label 的值(配置里给人看的文字; label 是 NPC 的名字)
func _json_text_values() -> PackedStringArray:
	var values: PackedStringArray = []
	var stack: Array = []
	for file in DirAccess.get_files_at("res://data"):
		if file.ends_with(".json"):
			stack.append(JSON.parse_string(FileAccess.get_file_as_string("res://data/" + file)))
	while not stack.is_empty():
		var v = stack.pop_back()
		if v is Dictionary:
			for k in v:
				if v[k] is String and (k == "name" or k == "desc" or k == "blurb" or k == "label"):
					values.append(v[k])
				else:
					stack.append(v[k])
		elif v is Array:
			stack.append_array(v)
	return values

## line[at] 是一个 "(": 把这个调用的实参按最外层的逗号切开(括号 / 方括号 / 字符串里的逗号不算)。
## 只在这一行里找。返回 {"args": [实参, ...], "end": 右括号之后的位置}
func _split_args(line: String, at: int) -> Dictionary:
	var args: Array = []
	var depth := 1
	var current := ""
	var in_string := false
	var i := at + 1
	while i < line.length():
		var c := line[i]
		if in_string:
			current += c
			if c == "\\":
				current += line[i + 1]
				i += 2
				continue
			if c == '"':
				in_string = false
		elif c == '"':
			in_string = true
			current += c
		elif c == "(" or c == "[" or c == "{":
			depth += 1
			current += c
		elif c == ")" or c == "]" or c == "}":
			depth -= 1
			if depth == 0:
				args.append(current)
				return {"args": args, "end": i + 1}
			current += c
		elif c == "," and depth == 1:
			args.append(current)
			current = ""
		else:
			current += c
		i += 1
	args.append(current)
	return {"args": args, "end": i}

## 去掉一段代码里的 I18n.t(...) / I18n.f(...): 剩下的字面量才是要检查的
func _strip_i18n(code: String) -> String:
	var result := ""
	var from := 0
	var m := _re_i18n_call.search(code, from)
	while m != null:
		result += code.substr(from, m.get_start() - from)
		from = _split_args(code, m.get_end() - 1)["end"]
		m = _re_i18n_call.search(code, from)
	return result + code.substr(from)

## 一段代码(某个文字参数 / .text = 的右边)里没翻译的文字: 去掉 I18n.t(...) 和 ["键"] 之后,
## 剩下的字面量里只能有数字、符号和 NEUTRAL_WORDS 里的词
func _untranslated_in(code: String) -> PackedStringArray:
	var rest := _re_subscript.sub(_strip_i18n(code), "", true)
	var found: PackedStringArray = []
	for m in _re_literal.search_all(rest):
		var literal := m.get_string(1)
		for w in _re_word.search_all(literal):
			if not NEUTRAL_WORDS.has(w.get_string()):
				found.append(literal)
				break
	return found

## 一行代码里没翻译的界面文字: TEXT_ARGS 里那几个调用按位置找, 加上 .text = 的右边和 .emit(def, 原因) 的原因。
## 注释和 push_warning / _fail / print(给开发者看的)不看
func _scan_line(line: String) -> PackedStringArray:
	if line.strip_edges().begins_with("#") or line.find("push_warning") != -1 or line.find("_fail(") != -1 or line.find("print(") != -1:
		return PackedStringArray()
	if _site_res.is_empty():
		for site_name: String in TEXT_ARGS:
			_site_res.append([site_name, RegEx.create_from_string("(?<![A-Za-z0-9_])" + site_name.replace(".", "\\.") + "\\(")])
	var found: PackedStringArray = []
	for site: Array in _site_res:
		var re: RegEx = site[1]
		var from := 0
		var m := re.search(line, from)
		while m != null:
			var args: Array = _split_args(line, m.get_end() - 1)["args"]
			for index: int in TEXT_ARGS[site[0]]:
				if index < args.size():
					found.append_array(_untranslated_in(args[index]))
			from = m.get_end()
			m = re.search(line, from)
	for re: RegEx in [_re_text_assign, _re_reason_emit]:
		var from := 0
		var m := re.search(line, from)
		while m != null:
			found.append_array(_untranslated_in(line.substr(m.get_end())))
			from = m.get_end()
			m = re.search(line, from)
	return found

## 多语言(一): 语言列表、翻译表本身、代码里有没有漏翻、配置里的文字是不是都翻译了
func _test_i18n_tables() -> void:
	var locales := I18n.locales()
	_check(locales == PackedStringArray(["en", "zh_CN"]) and I18n.locale_name("zh_CN") == "简体中文" and I18n.locale_name("en") == "English" and I18n.locale_name("xx") == "xx",
		"I18N: the language list comes from languages.json; each language is named in its own words")
	_check(I18n.errors.is_empty(), "I18N: the language list loads without errors  [%s]" % str(I18n.errors))
	var loaded := TranslationServer.get_loaded_locales()
	var fallback := str(ProjectSettings.get_setting("internationalization/locale/fallback", ""))
	_check(fallback == locales[0] and loaded.has("zh_CN") and not loaded.has("en"),
		"I18N: the first language is the source language (the project's fallback), every other one has imported translation resources  [%s]" % str(loaded))

	# 写坏的语言列表: 每一处都报出来; 清掉重读, 真正的配置照常
	I18n._reset()
	I18n._parse([
		{"id": "zh_CN", "name": "简体中文", "rtl": false},
		{"id": "zh_CN", "name": "写重了"},
		{"id": "fr"},
		"not a language",
		{"id": "en", "name": "English"},
	])
	var broken := I18n.errors.size()
	I18n._reset()
	I18n._parse([{"id": "en", "name": "English"}, {"id": "xx", "name": "No Such"}])
	var no_resource := I18n.errors.size()
	I18n._reset()
	I18n._parse([])
	var empty := I18n.errors.size()
	I18n._reset()
	I18n.ensure_loaded()
	_check(broken == 6 and no_resource == 1 and empty == 1 and I18n.errors.is_empty() and I18n.locales() == PackedStringArray(["en", "zh_CN"]),
		"I18N: a broken language list reports every problem (unknown field, duplicate, no name, not an object, wrong source language, a language without translations, an empty list)  [%d %d %d]" % [broken, no_resource, empty])

	# 读全部翻译表: 表头 = 语言列表; 原文不重复; 每种语言都翻了; 占位符和原文一致; 复数的句子每种语言给满它的种数
	var catalog: Dictionary = {}   # 原文 -> {语言: 翻译, "_file": 哪份表}
	var files: PackedStringArray = []
	for file in DirAccess.get_files_at("res://data/i18n"):
		if file.ends_with(".csv"):
			files.append(file)
	files.sort()
	var header_ok := not files.is_empty()
	var dup_ok := true
	var empty_ok := true
	var placeholders_ok := true
	var forms_ok := true
	var sample := ""
	var forms_sample := ""
	for file in files:
		var table := _read_table("res://data/i18n/" + file)
		if table["locales"] != locales:
			header_ok = false
		for row: Dictionary in table["rows"]:
			var key: String = row[locales[0]]
			if catalog.has(key):
				dup_ok = false
			catalog[key] = row
			row["_file"] = file.get_basename()
			for i in range(1, locales.size()):
				if row.has("forms"):
					# 复数的句子: 形式数要等于这种语言复数规则里的种数(少了引擎会报错、退回英文的复数; 多了永远用不上);
					# 每一式的占位符和单数 / 复数的原文之一一致
					var forms: Array = (row["forms"] as Dictionary).get(locales[i], [])
					var wanted := _nplurals(locales[i], table)
					if forms.size() != wanted:
						forms_ok = false
						forms_sample += "%s: '%s' gives %d forms for %s, its rule has %d; " % [file, key, forms.size(), locales[i], wanted]
					for form: String in forms:
						if _placeholders(form) != _placeholders(key) and _placeholders(form) != _placeholders(row["plural"]):
							placeholders_ok = false
							sample += "%s: '%s' -> '%s'; " % [file, key, form]
				else:
					var text: String = row.get(locales[i], "")
					if text == "":
						empty_ok = false
					if _placeholders(key) != _placeholders(text):
						placeholders_ok = false
						sample += "%s: '%s' -> '%s'; " % [file, key, text]
	_check(header_ok, "I18N: every table in data/i18n/ has the languages as its header, the source language first  [%s]" % str(files))
	_check(dup_ok and catalog.size() > 300, "I18N: no string appears twice across the tables  [%d rows]" % catalog.size())
	_check(empty_ok, "I18N: every string is translated into every language")
	_check(placeholders_ok, "I18N: a translation keeps the placeholders of its string  [%s]" % sample)
	_check(forms_ok, "I18N: a plural string gives every language exactly as many forms as its plural rule has (English 2, Chinese 1)  [%s]" % forms_sample)

	# 导入好的翻译资源和 CSV 一致: 改了 CSV 没有 --import, 或者生成的 .translation 没登记进 project.godot, 这里就不一样
	var before := I18n.current()
	var imported_ok := true
	var bad := ""
	var plural_rows: Array = []
	for key in catalog:
		if (catalog[key] as Dictionary).has("forms"):
			plural_rows.append(key)
	TranslationServer.set_locale("zh_CN")
	for key in catalog:
		if I18n.t(key) != catalog[key]["zh_CN"]:
			imported_ok = false
			if bad == "":
				bad = "'%s' -> '%s' (table says '%s')" % [key, I18n.t(key), catalog[key]["zh_CN"]]
	TranslationServer.set_locale("en")
	for key in catalog:
		if I18n.t(key) != key:
			imported_ok = false
	TranslationServer.set_locale(before)
	_check(imported_ok, "I18N: the imported translation resources match the CSV files, English shows the original  [%s]" % bad)

	# 复数的句子: 导入好的资源里存着表里的各种形式(用了复数的表导入后不压缩, 才拿得到); 按数量取出来的是对的那一式。
	# 中文只有一种形式, 0 / 1 / 2 都是它; 英文 1 是单数, 0 / 2 是复数
	var stored_ok := true
	var picked_ok := true
	var plural_bad := ""
	TranslationServer.set_locale("zh_CN")
	for key in plural_rows:
		var row: Dictionary = catalog[key]
		var forms: Array = (row["forms"] as Dictionary).get("zh_CN", [])
		var res := load("res://data/i18n/%s.zh_CN.translation" % row["_file"]) as Translation
		var stored: Variant = res.messages.get([&"", StringName(key)]) if res != null and res.get_class() == "Translation" else null
		if not _same_text(stored, forms):
			stored_ok = false
			plural_bad += "'%s' stores %s, the table says %s; " % [key, str(stored), str(forms)]
		if not forms.is_empty():
			for n in 3:
				if I18n.n(key, row["plural"], n, _fill(key, n)) != forms[0] % _fill(str(forms[0]), n):
					picked_ok = false
					plural_bad += "'%s' n=%d -> '%s'; " % [key, n, I18n.n(key, row["plural"], n, _fill(key, n))]
	TranslationServer.set_locale("en")
	for key in plural_rows:
		var row: Dictionary = catalog[key]
		for n in 3:
			var source: String = key if n == 1 else row["plural"]
			if I18n.n(key, row["plural"], n, _fill(source, n)) != source % _fill(source, n):
				picked_ok = false
				plural_bad += "'%s' n=%d -> '%s'; " % [key, n, I18n.n(key, row["plural"], n, _fill(source, n))]
	TranslationServer.set_locale(before)
	_check(stored_ok, "I18N: the imported resources store a plural string's forms as the table lists them  [%s]" % plural_bad)
	_check(picked_ok and plural_rows.size() == 4, "I18N: a plural string picks its form by the count - 1 is singular, 0 / 2 are plural in English; Chinese has the one form for all  [%d plural strings, %s]" % [plural_rows.size(), plural_bad])

	# 代码里每个 I18n.t("...") / I18n.f("...") / I18n.n("...") 的原文都在表里; I18n.n 的两份原文是表里的一对; 也没有哪句界面文字忘了过 I18n
	var source := ""
	for file in _script_files():
		source += FileAccess.get_file_as_string("res://scripts/" + file)
	var data_texts := _json_text_values()
	var missing: PackedStringArray = []
	var leaked: PackedStringArray = []
	var unpaired: PackedStringArray = []
	var key_count := 0
	var pair_count := 0
	for file in _script_files():
		var lines := FileAccess.get_file_as_string("res://scripts/" + file).split("\n")
		for n in lines.size():
			if not lines[n].strip_edges().begins_with("#"):   # 注释里的 I18n.t("...") 是文档里的示例
				for m in _re_key.search_all(lines[n]):
					key_count += 1
					if not catalog.has(m.get_string(1)):
						missing.append("%s:%d '%s'" % [file, n + 1, m.get_string(1)])
				for m in _re_plural.search_all(lines[n]):
					pair_count += 1
					var one: String = m.get_string(1)
					# 单数那一行要带着这个复数原文(?plural 那一格); 单数、复数各写一行普通的行引擎不当成一组
					if not (catalog.has(one) and (catalog[one] as Dictionary).has("forms") and catalog[one]["plural"] == m.get_string(2)):
						unpaired.append("%s:%d '%s' / '%s'" % [file, n + 1, one, m.get_string(2)])
			for text in _scan_line(lines[n]):
				leaked.append("%s:%d '%s'" % [file, n + 1, text])
	_check(missing.is_empty(), "I18N: every string the code asks I18n to translate is in the tables  [%d keys, %s]" % [key_count, str(missing)])
	_check(unpaired.is_empty() and pair_count == 4, "I18N: every plural string the code asks for is a pair in the tables - the singular is a row whose ?plural cell holds the plural text  [%d pairs, %s]" % [pair_count, str(unpaired)])
	_check(leaked.is_empty(), "I18N: no UI string in the scripts skips I18n (every label / button / drawn text / banner / floating text / reason is translated)  [%s]" % str(leaked))

	# 扫描规则自己也要靠得住: 故意漏翻的几句都抓得到, 正常写法(包了 I18n、只有数字和缩写、键名)不会误报
	var planted := [
		'UiKit.label("Forgot this one", UiKit.TEXT)',
		'label.text = "And this %d" % 3',
		'show_banner("Later, " + "alligator")',
		'_row("Based on", "Attack", UiKit.TEXT)',
		'draw_string(font, Vector2(0, 1), I18n.t("x") + " right?", 12)',
		'item_blocked.emit(def, "Requires Lv.%d" % def.level)',
	]
	var clean := [
		'UiKit.label(I18n.t("EQUIPMENT"), UiKit.KEY, 18, box)',
		'_tt_kind.text = "%s · %s" % [I18n.t(ItemDB.rarity_name(def.rarity)), _kind_of(def)]',
		'_row("MP", "%d" % int(def.mp.at(now)), UiKit.TEXT)',
		'_row("SP", I18n.f("%d for the next rank", [def.sp_cost(rank + 1)]), UiKit.TEXT)',
		'_row(line["label"], line["text"], UiKit.GOOD)',
		'draw_string(font, Vector2(0.0, y + ASCENT), I18n.t(r["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, UiKit.HINT)',
		'_stat_labels["move_speed"].text = ItemDB.format_stat("move_speed", float(player.stat_bonuses.get("move_speed", 0.0)))',
		'FloatingText.spawn(fx_layer, pos, "+%d HP" % restored, Color("7cf29a"), 20)',
		'hud.show_banner(I18n.f("Language: %s", [I18n.locale_name(I18n.next_locale())]), UiKit.KEY, 1.5)',
		'# UiKit.label("only a comment", UiKit.TEXT)',
		'push_warning("for the developer %s" % x)',
		'_label(_stats, "lane", I18n.f("Lane   Y%d / %d", [lane, count]), Color("ffd96a"), 22)',
		'_row(I18n.t("Rooms"), I18n.n("%d room", "%d rooms", n, [n]), UiKit.TEXT)',
	]
	var scan_ok := true
	for line: String in planted:
		scan_ok = scan_ok and not _scan_line(line).is_empty()
	for line: String in clean:
		scan_ok = scan_ok and _scan_line(line).is_empty()
	_check(scan_ok, "I18N: the leak scan itself catches untranslated strings and leaves the normal ways of writing alone")

	# 表里没有死掉的行: 每一行的原文都有人用(代码里的 I18n.t / f, 脚本里别的字面量比如属性名表, 或者配置里的 name / desc / blurb)。
	# 键名(空格 / 回车 / Esc)是运行时按按键翻译的(Settings.key_text), 脚本里没有它的字面量: 是个键名就算有人用
	var unused: PackedStringArray = []
	for key in catalog:
		if source.find('"%s"' % key) == -1 and not data_texts.has(key) and OS.find_keycode_from_string(key) == KEY_NONE:
			unused.append(key)
	_check(unused.is_empty(), "I18N: every row of the tables is used somewhere, no dead rows  [%s]" % str(unused))

	# 配置里和城镇里的每一段文字都在表里(它们本身就是键)
	var texts: PackedStringArray = []
	for r in ItemDB.rarities() + ItemDB.slots() + ItemDB.tabs():
		texts.append(r["name"])
	texts.append_array(PackedStringArray(ItemDB.TYPE_NAMES))
	for key in ItemDB.STAT_INFO:
		texts.append(ItemDB.STAT_INFO[key]["name"])
	for id in ItemDB.ids():
		var def := ItemDB.item(id)
		texts.append(def.display_name)
		if def.desc != "":
			texts.append(def.desc)
	texts.append_array(PackedStringArray(SkillDB.TYPE_NAMES))
	for def in SkillDB.skills():
		texts.append(def.display_name)
		texts.append(def.desc)
		for hit in def.hits:
			if hit.has("debuff"):
				texts.append(str(hit["debuff"]["name"]))
	for id in MonsterDB.ids():
		texts.append(MonsterDB.monster(id).display_name)
		for skill in MonsterDB.monster(id).skills:
			if skill.display_name != "":
				texts.append(skill.display_name)   # 招的名字(出招时飘)
	for id in AilmentDB.ids():
		texts.append(AilmentDB.ailment(id).display_name)   # 异常状态的名字(中招时飘 / 状态图标里)
	texts.append_array(PackedStringArray(ItemDB.ELEMENT_NAMES))
	for d in WorldDB.difficulties():
		texts.append(d.display_name)
	for a in WorldDB.areas():
		texts.append(a.display_name)
		texts.append(a.blurb)
		for d in a.dungeons:
			texts.append(d.display_name)
			texts.append(d.desc)
	var town := TownDB.start_town()
	texts.append(town.display_name)
	for p in town.places:
		texts.append(p.display_name)
		for prop in p.props:
			if prop.has("label"):
				texts.append(prop["label"])
	if CharacterDB.has_special():
		texts.append(CharacterDB.special().name)
	var untranslated: PackedStringArray = []
	for text in texts:
		if not catalog.has(text):
			untranslated.append(text)
	_check(not texts.is_empty() and untranslated.is_empty(), "I18N: every name / description in the config and in the town is in the tables  [%d texts, %s]" % [texts.size(), str(untranslated)])

## 多语言(二): 切换语言, 各界面就地跟着换; F2; 记住选择; 开局挑哪种语言
func _test_i18n_switch() -> void:
	_check(I18n.current() == "en" and I18n.t("PLAYER") == "PLAYER", "I18N: the tests run in English")
	_check(not I18n.set_locale("ja") and I18n.current() == "en", "I18N: a language that is not in the list is refused, nothing changes")
	var pick_ok := I18n._pick_locale("zh_CN", "en_US") == "zh_CN" and I18n._pick_locale("", "zh_CN") == "zh_CN" and I18n._pick_locale("", "zh_TW") == "zh_CN" \
		and I18n._pick_locale("", "en_GB") == "en" and I18n._pick_locale("", "ja_JP") == "en" and I18n._pick_locale("xx", "ja_JP") == "en"
	_check(pick_ok, "I18N: at startup the saved language wins, then the one closest to the system's (zh_TW -> zh_CN, en_GB -> en, ja -> English)")

	# 城镇里切到中文: HUD 就地重写
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var hud: CanvasLayer = main.get_node("HUD")
	var items: CanvasLayer = main.get_node("ItemUI")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var character_ui: CanvasLayer = main.get_node("CharacterUI")
	var world_map: CanvasLayer = main.get_node("WorldMapUI")
	_check(hud._player_title.text == "PLAYER" and hud.current_subtitle() == "TOWN  ·  Market Square", "I18N: the HUD starts in English")
	_check(I18n.set_locale("zh_CN") and I18n.current() == "zh_CN" and TranslationServer.get_locale() == "zh_CN", "I18N: switching sets the language everywhere")
	await _step(2)
	var help_has_items := false
	var help_has_f2 := false
	for label in hud._help.get_children():
		if label is Label and not label.is_queued_for_deletion():
			help_has_items = help_has_items or label.text.contains("物品栏")
			help_has_f2 = help_has_f2 or label.text.contains("F2  切换语言")
	_check(hud._player_title.text == "玩家" and hud._dungeon_title.text == "地下城" and hud.current_subtitle() == "城镇  ·  集市广场" and hud._rule_label.text.begins_with("命中规则"),
		"I18N: the HUD rewrites its texts in place")
	_check(help_has_items and help_has_f2, "I18N: the help panel is rebuilt in the new language and lists the language key")

	# 开着的窗口跟着换: 标题 / 按钮 / 提示 / 提示框
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _press("toggle_character")
	await _step(4)
	var tabs_ok: bool = items._tab_buttons.size() == 3
	for i in mini(3, items._tab_buttons.size()):
		tabs_ok = tabs_ok and items._tab_buttons[i].text == ["装备", "消耗品", "材料"][i]
	_check(tabs_ok and items._title.text == "装备" and items._sort.text == "整理" and items._hints[0].text == "右键: 穿上 / 使用" and items._hints[1].text == "Shift + 左键: 快速移动",
		"I18N: the inventory window follows the language")
	_check(skills_ui._title.text == "技能" and skills_ui._reset.text == "重置" and skills_ui._hints[0].text.begins_with("点 + / −") and skills_ui._hints[1].text.ends_with("拿下来"),
		"I18N: the skill window follows the language")
	_check(character_ui._title.text == "人物", "I18N: the character window follows the language")
	await _mouse_move(items.slot_view(Inventory.Ref.bag("equipment", 0)).get_global_rect().get_center())
	var stat_name: String = items._tt_stats.get_child(0).text if items._tt_stats.get_child_count() > 0 else ""
	_check(items._tt_name.text == "铁剑" and items._tt_kind.text == "高级 · Lv.1 · 武器" and stat_name == "物理攻击力" and items._tt_desc.text == "镇上铁匠铺打的剑, 重心很稳, 手里轻快。" and items._tt_hint.text == "右键穿上  ·  拖出窗口 = 扔掉",
		"I18N: an item's tooltip is translated, names and stats included")
	await _mouse_move(skills_ui.tree_slot("rising_slash").get_global_rect().get_center())
	_check(skills_ui._tt_name.text == "升龙斩" and skills_ui._tt_kind.text == "主动攻击 · Lv.0/10" and skills_ui._tt_desc.text == "自下而上的一击, 把目标挑离地面。",
		"I18N: a skill's tooltip is translated")
	_check(ItemDB.slot_name("ring") == "Ring" and items.slot_view(Inventory.Ref.equip("ring")).caption == "Ring" and MonsterDB.monster("slime").display_name == "Slime" and I18n.t("Slime") == "史莱姆",
		"I18N: names in the config stay as written (they are the keys); they are translated when shown")
	var gate: Portal = _district_of_gate(game.place as PlaceMap, "grand_woods").portals[0]
	_check(gate.sign_text() == PackedStringArray(["大森林", "Lv.1 ~ 6  ·  3 个地下城"]), "I18N: a gate's sign is built when it is drawn, so it follows too")

	# 大地图
	await _press("toggle_world_map")
	await _step(2)
	_check(world_map._title.text == "世界地图" and world_map._area_name.text == "大森林" and world_map._dungeon_name.text == "幽暗林径" and world_map._enter.text == "进入地下城" and world_map._level_label.text == "你  ·  Lv.1",
		"I18N: the world map follows the language")
	await _mouse_click(world_map.chip(1).get_global_rect().get_center())
	_check(world_map.status_text() == "没解锁  ·  先通关「普通」", "I18N: the reason a difficulty is locked is translated")

	# F2: 大地图开着的时候也能换(它不拦这个键); 开着的窗口、HUD 都跟着换回英文, 横幅报一下新语言
	await _press("switch_language")
	_check(I18n.current() == "en" and hud._banner.text == "Language: English" and world_map._title.text == "WORLD MAP" and hud._player_title.text == "PLAYER" and hud.current_subtitle() == "TOWN  ·  Market Square"
		and items._tab_buttons[0].text == "Gear" and items._sort.text == "Sort" and skills_ui._title.text == "SKILLS" and character_ui._title.text == "CHARACTER",
		"I18N: F2 switches back while the windows and the world map are open; a banner names the new language")
	await _step(60 * 3)
	_check(world_map.status_text() == "", "I18N: the locked-difficulty note expires and the status line is English again")
	await _press("toggle_world_map")
	await _drop(main)

	# 轮换: en -> zh_CN -> en
	main = await _spawn()
	await _press("switch_language")
	var first := I18n.current()
	await _press("switch_language")
	var second := I18n.current()
	_check(first == "zh_CN" and second == "en", "I18N: the language key cycles through the list  [%s -> %s]" % [first, second])

	# 记住选择: 存档文件里记下语言, 重新加载(= 下次开局)直接用它; 没有存档就按系统语言挑
	I18n.set_locale("zh_CN")
	var saved := FileAccess.file_exists(I18n.save_path)
	I18n._reset()
	I18n.ensure_loaded()
	var restored := I18n.current()
	DirAccess.remove_absolute(I18n.save_path)
	I18n._reset()
	I18n.ensure_loaded()
	var by_system := I18n.current()
	I18n.set_locale("en")
	_check(saved and restored == "zh_CN" and by_system == I18n._pick_locale("", OS.get_locale()),
		"I18N: the choice is written to the settings file and used on the next start; with no file the game follows the system language  [%s / %s]" % [restored, by_system])
	await _drop(main)

	# 地牢里: 黑屏过渡上的字、HUD 跟着换; 没有翻译的名字(测试地牢)原样显示; 飘字和学不了技能的原因
	I18n.set_locale("zh_CN")
	main = await _spawn()
	hud = main.get_node("HUD")
	game = _game(main)
	game.fade_time = 0.2   # 用真的黑屏过渡: 过渡设成 0 的话, 黑屏上的字写下后同一帧就被渐显清掉了
	game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))   # 不等它: 渐隐的时候黑屏上已经写着字了
	var fade := _fade_text(main)
	_check(fade == ["Test Dungeon", "地下城  ·  Lv.1  ·  1 个房间"],
		"I18N: the black screen names the place in the current language; a name with no translation stays as written  [%s]" % str(fade))
	await _settle(main)
	player = _player(main)
	_check(_hud_label(main, "sub") == "Lv.1  ·  1 个房间" and _hud_label(main, "lane").begins_with("纵深格") and hud._rule_label.text.begins_with("命中规则") and hud._dungeon_title.text == "地下城",
		"I18N: in a dungeon the HUD follows")
	var inv := player.inventory
	inv.equip_from(_ref_of(inv, "swift_boots"))
	_check(_floating(main, "需要 Lv.6"), "I18N: the reason an item cannot be equipped floats above the player in the current language")
	var book := player.skills
	var broke := SkillBook.new()   # 一点 SP 都没有的技能书
	var reasons: Array = [book.why_not_learn("triple_slash", 1), book.why_not_learn("triple_slash", 5), book.why_not_forget("rising_slash"), book.why_not_learn("focus", 30), broke.why_not_learn("basic_mastery", 1)]
	_check(reasons == ["需要 Lv.5", "需要升龙斩 Lv.3", "还没学", "需要基础精通 Lv.3", "SP 不够"],
		"I18N: why a skill cannot be learned / forgotten is translated  [%s]" % str(reasons))
	_check(WorldDB.dungeon("forest_trail").describe(WorldDB.difficulty(1)) == "Lv.1  ·  6 个房间  ·  冒险" and WorldDB.area("grand_woods").describe() == "Lv.1 ~ 6  ·  3 个地下城"
		and ItemDB.describe_effect({"hp_pct": 30}) == "回复最大HP的 30%" and ItemDB.stat_name("atk") == "物理攻击力" and ItemDB.type_name(ItemDB.item("iron_sword")) == "装备"
		and SkillDB.type_name(SkillDB.skill("rising_slash")) == "主动攻击" and SkillDB.value_lines(SkillDB.skill("rising_slash"), 1)[0]["label"] == "伤害",
		"I18N: what the data layer builds (descriptions, effect text, stat names, tooltip rows) comes out in the current language")
	I18n.set_locale("en")
	_check(I18n.current() == "en" and I18n.t("PLAYER") == "PLAYER" and _hud_label(main, "sub") == "Lv.1  ·  1 room" and hud._rule_label.text.begins_with("Hit rule:"),
		"I18N: back to English (the dungeon HUD follows), ready for anything that runs later")
	await _drop(main)
	DirAccess.remove_absolute(I18n.save_path)

## 多语言(三): 可数的话按数量挑形式(I18n.n)。英文(源语言)1 是单数、其余是复数; 中文只有一种形式; 有三种形式的语言(临时注册的一份俄语资源)
## 按引擎自带的规则挑; 写到这几句的地方(HUD 的状态面板、选人界面)跟着对
func _test_i18n_plural() -> void:
	# 英文: 地牢 / 区域的说明
	var probe := GameData.DungeonDef.new("probe", "Probe", 3, 1)
	var one_room := probe.describe() == "Lv.3  ·  1 room"
	probe.room_count = 9
	var many_rooms := probe.describe() == "Lv.3  ·  9 rooms"
	var area := GameData.AreaDef.new("probe", "Probe")
	area.levels = Vector2i(1, 6)
	area.dungeons.append(probe)
	var one_dungeon := area.describe() == "Lv.1 ~ 6  ·  1 dungeon"
	area.dungeons.append(GameData.DungeonDef.new("probe2", "Probe 2", 6, 5))
	var many_dungeons := area.describe() == "Lv.1 ~ 6  ·  2 dungeons" and WorldDB.dungeon("forest_trail").describe() == "Lv.1  ·  6 rooms" and WorldDB.area("grand_woods").describe() == "Lv.1 ~ 6  ·  3 dungeons"
	_check(one_room and many_rooms and one_dungeon and many_dungeons, "PLURAL: in English a count of 1 is singular and any other count is plural (rooms, dungeons); the config's own dungeons and areas read the same way")

	# 分格的说明(HUD 的状态面板)
	var main := await _spawn_main()
	var arena: Arena = _room(main).arena
	arena.lane_mode = Arena.LaneMode.FIXED_COUNT
	arena.lane_count = 1
	await _step(2)
	var one_lane := arena.describe_lanes() == "1 lane x 256px (by count)" and _hud_label(main, "lanes") == "1 lane x 256px (by count)"
	arena.lane_count = 3
	await _step(2)
	var many_lanes := arena.describe_lanes() == "3 lanes x 85px (by count)" and _hud_label(main, "lanes") == "3 lanes x 85px (by count)"
	await _drop(main)
	_check(one_lane and many_lanes, "PLURAL: the lane line of the status panel says '1 lane', but '3 lanes'")

	# 选人界面: 通关过几个地牢
	var save := _sample_save()
	save["cleared"] = {"forest_trail": 1}
	SaveDB.write(save)
	var title := await _spawn_title()
	var title_one := title.slot_detail_text().ends_with("1 dungeon cleared")
	save["cleared"] = {}
	SaveDB.write(save)
	title.refresh()
	await _step(2)
	var title_zero := title.slot_detail_text().ends_with("0 dungeons cleared")
	SaveDB.write(_sample_save())
	title.refresh()
	await _step(2)
	var title_two := title.slot_detail_text().ends_with("2 dungeons cleared")
	_check(title_one and title_zero and title_two, "TITLE: the character slot says '1 dungeon cleared', but '0 / 2 dungeons cleared'")

	# 中文只有一种形式: 什么数量都是同一句
	I18n.set_locale("zh_CN")
	probe.room_count = 1
	var zh_one := probe.describe() == "Lv.3  ·  1 个房间" and WorldDB.dungeon("forest_trail").describe() == "Lv.1  ·  6 个房间"
	probe.room_count = 9
	var zh_many := probe.describe() == "Lv.3  ·  9 个房间" and area.describe() == "Lv.1 ~ 6  ·  2 个地下城" and WorldDB.area("grand_woods").describe() == "Lv.1 ~ 6  ·  3 个地下城"
	save["cleared"] = {"forest_trail": 1}
	SaveDB.write(save)
	title.refresh()
	await _step(2)
	var zh_title := title.slot_detail_text().ends_with("通关过 1 个地下城")
	I18n.set_locale("en")
	title.queue_free()
	await get_tree().process_frame
	_check(zh_one and zh_many and zh_title, "PLURAL: Chinese has one form for every count (个房间 / 个地下城), on the character select too")

	# 有多种形式的语言按它自己的规则挑: 临时注册一份俄语的资源。引擎的规则: 以 1 结尾但不以 11 结尾是第 1 种,
	# 以 2 ~ 4 结尾(不是 12 ~ 14)是第 2 种, 其余是第 3 种
	var ru := Translation.new()
	ru.locale = "ru"
	ru.add_plural_message("probe apple", ["%d яблоко", "%d яблока", "%d яблок"])
	TranslationServer.add_translation(ru)
	TranslationServer.set_locale("ru")
	var forms: Array = ["%d яблоко", "%d яблока", "%d яблок"]
	var ru_ok := true
	for n in [1, 21, 101, 1001]:
		ru_ok = ru_ok and I18n.n("probe apple", "probe apples", n, [n]) == forms[0] % n
	for n in [2, 3, 4, 22, 24, 102]:
		ru_ok = ru_ok and I18n.n("probe apple", "probe apples", n, [n]) == forms[1] % n
	for n in [0, 5, 11, 14, 25, 100]:
		ru_ok = ru_ok and I18n.n("probe apple", "probe apples", n, [n]) == forms[2] % n
	# 这种语言里没有的话退回英文: 1 是单数, 其余是复数
	ru_ok = ru_ok and I18n.n("probe pear", "probe pears", 1, []) == "probe pear" and I18n.n("probe pear", "probe pears", 3, []) == "probe pears"
	TranslationServer.remove_translation(ru)
	TranslationServer.set_locale("en")
	_check(ru_ok, "PLURAL: a language with several forms gets the one its own rule picks (a Russian resource added at run time: 1 / 21 / 101, 2 ~ 4 / 22 ~ 24 / 102, everything else); a string it lacks falls back to the English singular / plural")
	_wipe_save()
	DirAccess.remove_absolute(I18n.save_path)

## 多语言(四): 数字的写法(I18n.num)。千分位 / 小数点配在语言列表的 numbers 里, 没写的语言按英文的写法; 数字的字形由引擎按 locale 换;
## 写坏的 numbers 报出来、当没写; 金币 / 经验 / 小数的调用点跟着语言走
func _test_i18n_numbers() -> void:
	# 真正的配置: 英文和中文都是千分位 , 小数点 .; 语言列表里没有的语言按英文的写法
	var style_ok := I18n.number_format() == {"group": ",", "decimal": "."} and I18n.number_format("zh_CN") == {"group": ",", "decimal": "."} and I18n.number_format("xx") == {"group": ",", "decimal": "."}
	var whole_ok := I18n.num(0) == "0" and I18n.num(7) == "7" and I18n.num(999) == "999" and I18n.num(1000) == "1,000" and I18n.num(1234) == "1,234" and I18n.num(1000000) == "1,000,000" \
		and I18n.num(1234567) == "1,234,567" and I18n.num(-1500) == "-1,500" and I18n.num(-1234567) == "-1,234,567"
	var decimals_ok := I18n.num(1.4) == "1" and I18n.num(1.6) == "2" and I18n.num(2.5, 1) == "2.5" and I18n.num(2.0, 1) == "2.0" and I18n.num(2.456, 2) == "2.46" \
		and I18n.num(1234.567, 2) == "1,234.57" and I18n.num(1234567.0, 3) == "1,234,567.000" and I18n.num(2.5) == "2" and I18n.num(3.5) == "4"
	var zero_ok := I18n.num(-0.2) == "0" and I18n.num(-0.2, 1) == "-0.2" and I18n.num(-0.004, 2) == "0.00" and I18n.num(-0.006, 2) == "-0.01"
	TranslationServer.set_locale("zh_CN")
	var zh_ok := I18n.num(1234567) == "1,234,567" and I18n.num(1234.5, 1) == "1,234.5"
	TranslationServer.set_locale("en")
	_check(style_ok and whole_ok and decimals_ok and zero_ok and zh_ok,
		"NUMBERS: I18n.num groups the thousands and keeps as many decimals as asked for (exactly half rounds to even, as the engine's % does); English and Chinese both use , and . in languages.json, a language without an entry uses the English way; a value that rounds to zero carries no minus")

	# 别的写法(直接喂一份语言列表): 千分位 . 小数点 , / 千分位是空格; 千分位是空串 = 不分组; 没写 numbers = 英文的写法
	I18n._reset()
	I18n._parse([{"id": "en", "name": "English", "numbers": {"group": ".", "decimal": ","}}, {"id": "zh_CN", "name": "简体中文", "numbers": {"group": " ", "decimal": ","}}])
	I18n._loaded = true   # 用喂进去的这一份, 不去读真正的配置
	var dotted := I18n.errors.is_empty() and I18n.number_format() == {"group": ".", "decimal": ","} and I18n.num(1234567) == "1.234.567" and I18n.num(1234567.5, 1) == "1.234.567,5" \
		and I18n.num(-1234567.25, 2) == "-1.234.567,25" and I18n.num(999) == "999"
	# 问别的语言的写法不用先切过去; 表里没有的语言按英文的写法
	var asked := I18n.number_format("zh_CN") == {"group": " ", "decimal": ","} and I18n.number_format("xx") == {"group": ",", "decimal": "."}
	TranslationServer.set_locale("zh_CN")
	var spaced := I18n.number_format() == {"group": " ", "decimal": ","} and I18n.num(1234567) == "1 234 567" and I18n.num(1000.5, 1) == "1 000,5" \
		and I18n.number_format("en") == {"group": ".", "decimal": ","}
	TranslationServer.set_locale("en")
	_check(dotted and spaced and asked, "NUMBERS: the thousands separator and the decimal point come from the language's numbers entry (dot / comma, a space / comma); number_format asks for any language without switching to it")
	I18n._reset()
	I18n._parse([{"id": "en", "name": "English", "numbers": {"group": ""}}, {"id": "zh_CN", "name": "简体中文"}])
	I18n._loaded = true
	TranslationServer.set_locale("zh_CN")
	var other_default := I18n.errors.is_empty() and I18n.number_format() == {"group": ",", "decimal": "."}
	TranslationServer.set_locale("en")
	_check(I18n.num(1234567) == "1234567" and I18n.num(1234.5, 1) == "1234.5" and I18n.number_format() == {"group": "", "decimal": "."} and other_default,
		"NUMBERS: an empty group means no grouping; a language without numbers uses the English way (its neighbour in the list may still set one)")

	# 写坏的 numbers: 每一处都报出来, 那一项当没写
	I18n._reset()
	I18n._parse([{"id": "en", "name": "English", "numbers": "1.234,56"}, {"id": "zh_CN", "name": "简体中文", "numbers": {"group": ".", "decimal": ".", "thousands": ","}}])
	I18n._loaded = true
	var broken: int = I18n.errors.size()
	var said := str(I18n.errors)
	var recovered := I18n.number_format("en") == {"group": ",", "decimal": "."} and I18n.number_format("zh_CN") == {"group": ",", "decimal": "."}
	I18n._reset()
	I18n._parse([{"id": "en", "name": "English", "numbers": {"group": 5, "decimal": ""}}, {"id": "zh_CN", "name": "简体中文", "numbers": {"decimal": 7}}])
	I18n._loaded = true
	var mistyped: int = I18n.errors.size()
	var defaulted := I18n.number_format("en") == {"group": ",", "decimal": "."} and I18n.number_format("zh_CN") == {"group": ",", "decimal": "."}
	I18n._reset()
	I18n.ensure_loaded()
	_check(broken == 3 and recovered and said.contains("不是一个对象") and said.contains("thousands") and said.contains("同一个字") and mistyped == 3 and defaulted \
		and I18n.errors.is_empty() and I18n.number_format("zh_CN") == {"group": ",", "decimal": "."},
		"NUMBERS: a broken numbers entry is reported (not an object, an unknown field, the same character for both separators, a separator that is not a string or is empty) and that entry falls back to the English way; the real list reloads clean")

	# 数字的字形由引擎按 locale 换(en / zh_CN 不在它的表里, 还是 0 ~ 9): 阿拉伯文是阿拉伯文数字, 千分位 / 小数点照这种语言的写法(没配 = 英文的写法)
	TranslationServer.set_locale("ar")
	var arabic_digit := func(digits: String) -> String: return TranslationServer.format_number(digits, "ar")
	var arabic: bool = I18n.num(1234567.5, 1) == "%s,%s,%s.%s" % [arabic_digit.call("1"), arabic_digit.call("234"), arabic_digit.call("567"), arabic_digit.call("5")] \
		and I18n.num(999) == arabic_digit.call("999") and I18n.num(-1234) == "-" + arabic_digit.call("1") + "," + arabic_digit.call("234")
	TranslationServer.set_locale("zh_CN")
	var same_digits := I18n.num(1234.5, 1) == "1,234.5"
	TranslationServer.set_locale("en")
	_check(arabic and same_digits, "NUMBERS: the shape of the digits is the engine's business (TranslationServer.format_number by the locale) - Arabic gets its own digits around our separators, Chinese keeps 0-9")

	# 调用点跟着写法走: 喂一份"英文千分位 . 小数点 , 简体中文千分位是空格"的列表, 给人物 20 级 1234 点经验(升到 21 级要 1915)、1234 金币, 通关过一个地牢
	I18n._reset()
	I18n._parse([{"id": "en", "name": "English", "numbers": {"group": ".", "decimal": ","}}, {"id": "zh_CN", "name": "简体中文", "numbers": {"group": " ", "decimal": ","}}])
	I18n._loaded = true
	I18n.set_locale("zh_CN")
	var save := _sample_save()
	save["player"]["level"] = 20
	save["player"]["exp"] = 1234
	save["cleared"] = {"forest_trail": 1}
	SaveDB.write(save)
	var title := await _spawn_title()
	var title_ok := title.slot_detail_text() == "EXP 1 234 / 1 915      ·      通关过 1 个地下城"
	title.queue_free()
	await get_tree().process_frame

	var main := await _spawn_saved()
	var game := _game(main)
	var player := _player(main)
	var character_ui: CanvasLayer = main.get_node("CharacterUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	await _press("toggle_character")
	await _step(2)
	var exp_ok: bool = character_ui._exp_label.text == "1 234 / 1 915  ·  64,44%" and items._sell_text(ItemDB.item("worldbreaker")) == "出售价  6 500 G" \
		and character_ui.exp_bar().count_text() == "1 234 / 1 915" and character_ui.exp_bar().percent_text() == "64,44%" and items.gold_text() == "1 234 G"
	await _press("toggle_character")
	await _step(2)

	# 商店的金币、地上的金币堆和捡起来时飘的字
	var shop_ui: ShopUI = main.get_node("ShopUI")
	var town := game.place as PlaceMap
	var south := town.place_at(Vector2i(0, 1))
	town.jump_to(south.cell)
	await _step(2)
	var merchant := _npc_of(south, "Merchant")
	player.global_position = merchant.global_position + Vector2(60.0, 40.0)
	await _step(2)
	game.open_shop("general_store")
	await _step(2)
	var gold_ok := shop_ui.gold_text() == "1 234 G"
	shop_ui.close()

	# 商店里上了七位数的数(喂一家测试用的商店, 店员还是那个商人: 没有店员的商店下一帧就被 Game 关掉): 货单每一行的价钱、
	# 货单的提示框(买 / 卖 / 回购)、状态行、卖东西的确认框、右上角的金币。
	# 卖的页里"每个 / 一共"要出现大数, 得有一种叠堆的东西卖出大价钱(装备不叠堆, 每行只有一个): 把小药的定价临时改成 2000000(每个 500 000 G),
	# 拍完恢复。传说的世界破灭者(每个 6 500 G)卖的时候先弹确认框
	ShopDB._reset()
	ShopDB._parse({"gold": {"name": "Gold", "color": "#ffd96a", "max": 200000000}, "sell_ratio": 0.25, "buyback_max": 24,
		"shops": [{"id": "probe", "name": "Probe Shop", "goods": [{"id": "potion_hp_small", "price": 1234567}, {"id": "potion_hp_large", "price": 2345678}]}]})
	ShopDB._loaded = true
	player.inventory.add_gold(9876543)
	player.inventory.add(ItemDB.item("worldbreaker"), 3)
	game.open_shop("probe", merchant)
	await _step(2)
	var shop_ok := shop_ui.gold_text() == "9 877 777 G" and shop_ui.row(0).price_text() == "1 234 567 G"
	await _mouse_move(shop_ui.row(0).get_global_rect().get_center())
	await _step(2)
	shop_ok = shop_ok and items._tt_price.text == "价格  1 234 567 G"
	await _mouse_click(shop_ui.row(0).get_global_rect().get_center())
	await _step(2)
	shop_ok = shop_ok and shop_ui.status_text() == "买了  -1 234 567 G" and shop_ui.gold_text() == "8 643 210 G"
	var potion := ItemDB.item("potion_hp_small")
	var real_price := potion.price
	potion.price = 2000000
	await _mouse_click(shop_ui.tab_button(1).get_global_rect().get_center())
	await _step(2)
	var stack_row := -1
	for i in shop_ui.row_count():
		if shop_ui.row(i).def != null and shop_ui.row(i).def.id == "potion_hp_small" and shop_ui.row(i).count > 1:
			stack_row = i
			break
	if stack_row >= 0 and shop_ui.row(stack_row).count == 6:
		await _mouse_move(shop_ui.row(stack_row).get_global_rect().get_center())
		await _step(2)
		shop_ok = shop_ok and items._tt_price.text == "出售价  每个 500 000 G（一共 3 000 000 G）"
		await _mouse_click(shop_ui.row(stack_row).get_global_rect().get_center())
		await _step(2)
		shop_ok = shop_ok and shop_ui.status_text() == "卖了  +3 000 000 G"
	else:
		shop_ok = false
	var legend_row := -1
	for i in shop_ui.row_count():
		if shop_ui.row(i).def != null and shop_ui.row(i).def.id == "worldbreaker":
			legend_row = i
			break
	if legend_row >= 0:
		await _mouse_move(shop_ui.row(legend_row).get_global_rect().get_center())
		await _step(2)
		shop_ok = shop_ok and items._tt_price.text == "出售价  6 500 G"
		await _mouse_click(shop_ui.row(legend_row).get_global_rect().get_center())
		await _step(2)
		shop_ok = shop_ok and shop_ui.confirm_hint_text() == "卖掉能得到 6 500 G。之后可以在这家商店回购。"
		await _mouse_click(shop_ui.confirm_yes().get_global_rect().get_center())
		await _step(2)
		shop_ok = shop_ok and shop_ui.status_text() == "卖了  +6 500 G"
	else:
		shop_ok = false
	await _mouse_click(shop_ui.tab_button(2).get_global_rect().get_center())
	await _step(2)
	shop_ok = shop_ok and shop_ui.row_count() == 2 and shop_ui.row(0).price_text() == "6 500 G" and shop_ui.row(1).price_text() == "3 000 000 G"
	await _mouse_move(shop_ui.row(1).get_global_rect().get_center())
	await _step(2)
	shop_ok = shop_ok and items._tt_price.text == "价格  3 000 000 G"
	await _mouse_click(shop_ui.row(1).get_global_rect().get_center())
	await _step(2)
	shop_ok = shop_ok and shop_ui.status_text() == "回购了  -3 000 000 G" and shop_ui.gold_text() == "8 649 710 G"
	shop_ui.close()
	potion.price = real_price
	ShopDB._reset()
	ShopDB.ensure_loaded()
	await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	await _step(2)
	var spot := _at(main, Vector2(600, 464))
	player.global_position = _at(main, Vector2(300, 464))
	await _step(2)
	var pile := GroundGold.place(_room(main).world, _room(main).arena, spot, 1234567)
	await _step(2)
	gold_ok = gold_ok and pile.text() == "1 234 567 G"
	player.global_position = spot + Vector2(30.0, 0.0)
	await _step(2)
	gold_ok = gold_ok and not is_instance_valid(pile) and _floating(main, "+1 234 567 G")

	# 技能提示框里的秒数、大地图的难度倍率、结算画面的经验和金币
	var searing := SkillDB.value_lines(SkillDB.skill("searing_ground"), 1)
	var seconds_ok := false
	var duration_ok := false
	for line: Dictionary in searing:
		if line["label"] == I18n.t("Interval"):
			seconds_ok = line["text"] == "0,5 秒"
		if line["label"] == I18n.t("Duration"):
			duration_ok = line["text"] == "3 秒  (3,5 秒)"
	var clear_ui: ClearUI = main.get_node("ClearUI")
	var run := RunLog.new(_test_dungeon_def(), WorldDB.difficulty(1), 20)
	run.add_exp(45678)
	run.add_gold(1234567)
	clear_ui.show_results(run)
	await _step(2)
	var results_ok: bool = clear_ui.rows()[I18n.t("EXP gained")] == "+45 678" and clear_ui.rows()[I18n.t("Gold")] == "+1 234 567 G"
	clear_ui.hide_results()
	await _drop(main)
	_check(title_ok and exp_ok and gold_ok, "NUMBERS: exp and gold follow the language's way of writing numbers wherever they are shown - the character select, the character window and its exp bar, the sell line of a tooltip, the inventory window's gold tag, the shop's gold, the pile on the ground, '+N G' over a picked-up pile")
	_check(shop_ok, "NUMBERS: in a shop every amount follows the language - a row's price, the tooltip on the Buy / Sell / Buy back pages (each and all), the gold in the window, the status line of buying / selling / buying back, the confirmation before selling")
	_check(seconds_ok and duration_ok and WorldMapUI._mult(1.5) == "1,5" and WorldMapUI._mult(2.0) == "2" and results_ok,
		"NUMBERS: decimals use the language's decimal point (seconds in a skill tooltip, the difficulty multipliers on the world map, the exp percentage); the results screen groups exp and gold")

	# 收尾: 语言回英文, 真正的语言列表重新读一遍; 设置和存档是测试自己的文件, 清掉
	I18n._reset()
	I18n.ensure_loaded()
	I18n.set_locale("en")
	_wipe_save()
	DirAccess.remove_absolute(I18n.save_path)

## HUD 上 key 那一行的字(sub = 名字下面的一行, lane = 当前格 ...)
func _hud_label(main: Node2D, key: String) -> String:
	var labels: Dictionary = main.get_node("HUD")._labels
	return labels[key].text if labels.has(key) else "<no label %s>" % key

## 把 character.json 读出来, 把其中的 special 换成传进来的那一块(erase = true 时去掉这一块), 直接喂给 CharacterDB。
## 用完要 CharacterDB._reset() 再 ensure_loaded(), 不然污染后面的测试
func _use_special(special: Variant, erase := false) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CharacterDB.PATH))
	if erase:
		data.erase("special")
	else:
		data["special"] = special
	CharacterDB._reset()
	CharacterDB._parse(data)
	CharacterDB._loaded = true

func _run() -> void:
	# 测试里的断言都是英文: 语言定成英文, 存档换成测试自己的文件(不动玩家真正的设置)。多语言的测试见 _test_i18n_*
	I18n.save_path = "user://tests_settings.cfg"
	I18n._reset()
	I18n.set_locale("en")
	# 存档也在测试自己的目录里: 不动玩家真正的进度, 开头和结尾都清空。读坏存档是测试里故意干的, 不往日志里打警告
	SaveDB.dir = "user://tests_save"
	SaveDB.slot = "1"
	SaveDB.quiet = true
	SaveDB.erase()
	# 窗口拖到哪儿了记在设置文件里(UiWindow): 也换成测试自己的文件, 开头和结尾都清掉, 上一次跑测试拖过的位置不带进来
	UiWindow.save_path = "user://tests_window.cfg"
	_wipe_window_layout()
	# 设置的开关和按键(Settings, 记在设置文件里)也换成测试自己的文件: 开头和结尾都清掉, 上一次跑测试改过的开关 / 按键不带进来
	Settings.save_path = "user://tests_options.cfg"
	Settings._reset()
	_wipe_options()
	print("=== dungeon layout generation ===")
	await _test_layout()
	print("=== lanes config ===")
	await _test_lanes()
	print("=== sprite bbox ===")
	await _test_bounds()
	print("=== movement: characters pass through, terrain blocks ===")
	await _test_terrain()
	print("=== hit rule ===")
	await _test_hit_rule()
	print("=== jump vs low / tall attacks ===")
	await _test_jump()
	print("=== death & respawn ===")
	await _test_death_respawn()
	print("=== dungeon: doors, room change, locked doors, clear ===")
	await _test_dungeon()
	print("=== rooms of different sizes: merged ground, camera follow, several doors per side, elite / event rooms ===")
	await _test_room_sizes()
	print("=== battle registry: a freed room leaves no stale entries ===")
	await _test_registry()
	print("=== game flow: town -> area -> dungeon -> back to town ===")
	await _test_flow()
	print("=== town with several districts ===")
	await _test_town()
	print("=== town minimap: the top-right panel in town - district boxes, links that can be walked, gate / shop markers, hovering, following the player and the language ===")
	await _test_town_map()
	print("=== dungeon level: monsters get stronger with the dungeon's level ===")
	await _test_monster_level()
	print("=== leaving a dungeon while dead ===")
	await _test_dead_return()
	print("=== world map: its config, what a difficulty does to monsters / exp / drops, choosing a dungeon on it ===")
	await _test_world_config()
	await _test_unlock_config()
	await _test_difficulty()
	await _test_world_map()
	await _test_unlock()
	print("=== town config: the town and its districts read from towns.json, its validation, the fallback town ===")
	await _test_town_config()
	print("=== monsters: the monster table, which monsters a dungeon spawns, what the rooms really contain ===")
	await _test_monsters_config()
	await _test_monster_spawns()
	await _test_spawn_rules()
	await _test_spawn_config()
	await _test_monster_rooms()
	await _test_spawn_layout()
	print("=== items: config, inventory rules, gear and consumables, the inventory UI ===")
	await _test_items_config()
	await _test_inventory()
	await _test_items_player()
	await _test_item_ui()
	print("=== drops: config, rolling, loot on the ground, picking up, throwing items away, loot left in a room ===")
	await _test_drops_config()
	await _test_drops_roll()
	await _test_drops_ground()
	await _test_drops_pickup()
	await _test_drops_ui()
	await _test_drops_rooms()
	print("=== breakables: the config, what rooms place, who can break them, what they drop ===")
	await _test_breakables_config()
	await _test_breakables()
	print("=== skills: config, the skill book, casting / passives / buffs, the skill UI ===")
	await _test_skills_config()
	await _test_skill_book()
	await _test_skills_player()
	await _test_skills_ui()
	print("=== combo & commands: chaining the basic attacks by mashing the attack key, casting skills by tapping directions ===")
	await _test_combo()
	await _test_commands()
	await _test_command_options()
	print("=== dash: double-tapping a direction to run, the dash attack (J while dashing), the running jump ===")
	await _test_dash()
	print("=== force cancel & super armor: cutting a basic attack short with a skill, hits that do not interrupt ===")
	await _test_cancel_armor()
	print("=== knockdown: getting launched ends in lying on the ground, getting up is invincible, hitting a downed target ===")
	await _test_knockdown()
	print("=== crit / accuracy / evasion / casting speed: Miss, critical hits, level suppression, motions following attack speed or casting speed ===")
	await _test_crit_accuracy()
	print("=== skill objects: projectiles, fields, summons, debuffs left on enemies, air skills (config, rules, tooltips) ===")
	await _test_objects_config()
	await _test_strike()
	await _test_projectile_field()
	await _test_debuffs()
	await _test_summons()
	await _test_air_skills()
	await _test_objects_ui()
	print("=== elements & ailments: elemental strengthening / resistance, status ailments - burn / poison, stun, freeze, root (config, rules, UI) ===")
	await _test_elements_config()
	await _test_ailments_config()
	await _test_elements()
	await _test_ailments()
	await _test_ailments_ui()
	print("=== monster moves: multi-hit attacks, skills chosen by cooldown / range / weight, ranged monsters, magic monsters, exp in the monster table ===")
	await _test_monster_moves_config()
	await _test_monster_moves()
	print("=== character: config, exp & levels, attributes, the character UI ===")
	await _test_character_config()
	await _test_character_levels()
	await _test_character_stats()
	await _test_character_ui()
	print("=== vitals HUD: the bottom row with HP / MP / special ability bars, the special ability gauge and its config ===")
	await _test_special_config()
	await _test_vitals_hud()
	print("=== monster tags: name / level / layered HP bar above a monster, the elite / boss big bar, the entry banner ===")
	await _test_monster_tags()
	print("=== clear results: the run log (exp / loot / time), the results window, its three ways out, the world map after a clear ===")
	await _test_clear_screen()
	print("=== gold & shops: the config, the wallet, buying / selling / buying back, gold on the ground, the shop window ===")
	await _test_shop_data()
	await _test_gold_ground()
	await _test_shop_ui()
	print("=== windows: dragging, raising, panels yielding to them, tooltips; the skill tree scrolling; remembered placements")
	await _test_windows()
	await _test_skill_tree_scroll()
	await _test_window_settings()
	print("=== save: the save file and its checks, autosaving, starting from a save, the character select screen ===")
	await _test_save_data()
	await _test_save_game()
	await _test_title_screen()
	print("=== settings: the switches and the key bindings (what can be rebound, swapping keys, every action keeps a key, the settings file); the system menu (Esc) and the options window ===")
	await _test_settings()
	await _test_system_menu()
	print("=== i18n: the language list and the translation tables, no untranslated UI string, switching language, remembering the choice ===")
	await _test_i18n_tables()
	await _test_i18n_switch()
	print("=== i18n: plural strings pick their form by the count; the way numbers are written follows the language ===")
	await _test_i18n_plural()
	await _test_i18n_numbers()
	SaveDB.erase()
	_wipe_window_layout()
	Settings.reset_options()
	Settings.reset_keys()
	Settings._reset()
	_wipe_options()
	print("=== %d checks, %d failures ===" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)

## 清掉记着窗口位置的设置文件(和测试的存档一样是测试自己的文件)
func _wipe_window_layout() -> void:
	if FileAccess.file_exists(UiWindow.save_path):
		DirAccess.remove_absolute(UiWindow.save_path)

## 清掉测试自己的设置文件(开关和按键, Settings): 文件删掉, 按键套回 project.godot 的那一套
func _wipe_options() -> void:
	if FileAccess.file_exists(Settings.save_path):
		DirAccess.remove_absolute(Settings.save_path)
	InputMap.load_from_project_settings()

# ---------------------------------------------------------------- 属性强化 / 抗性、异常状态: 配置
## data/ailments.json、character.json 的 combat.element / combat.ailment、属性键 el_* / res_* / ailment_resist: 读出来的值;
## 写坏了每一处都报出来、换成能用的; 几条公式(发动几率、免疫、控制类的持续时间、持续伤害每一跳)
func _test_elements_config() -> void:
	AilmentDB.ensure_loaded()
	CharacterDB.ensure_loaded()
	ItemDB.ensure_loaded()
	_check(AilmentDB.errors.is_empty(), "AILMENT CONFIG: ailments.json loads without errors  %s" % str(AilmentDB.errors))
	var burn := AilmentDB.ailment("burn")
	var stun := AilmentDB.ailment("stun")
	var freeze := AilmentDB.ailment("freeze")
	var root := AilmentDB.ailment("root")
	_check(AilmentDB.ids() == ["bleed", "poison", "burn", "shock", "stun", "freeze", "root"] and burn != null and burn.display_name == "Burn" and burn.type == AilmentDef.Type.DOT and burn.magic
		and burn.color == Color("ff9a3d") and not burn.controls() and not burn.stops(),
		"AILMENT CONFIG: the table lists its ailments in order; Burn is a magic damage-over-time ailment with a color of its own")
	_check(AilmentDB.ailment("bleed").type == AilmentDef.Type.DOT and not AilmentDB.ailment("bleed").magic and AilmentDB.ailment("poison").magic and AilmentDB.ailment("shock").magic
		and stun != null and stun.type == AilmentDef.Type.STUN and stun.controls() and stun.stops() and not stun.magic
		and freeze != null and freeze.type == AilmentDef.Type.FREEZE and freeze.controls() and freeze.stops()
		and root != null and root.type == AilmentDef.Type.ROOT and root.controls() and not root.stops(),
		"AILMENT CONFIG: Bleed goes by physical attack, the other damage-over-time ones by magic; Stun and Freeze stop their target, Root only stops it from walking")
	_check(is_equal_approx(AilmentDB.interval(), 0.5) and AilmentDB.has("burn") and not AilmentDB.has("nope") and AilmentDB.ailment("nope") == null
		and AilmentDB.controls("stun") and AilmentDB.controls("root") and not AilmentDB.controls("burn") and not AilmentDB.controls("nope"),
		"AILMENT CONFIG: damage over time ticks every 0.5 s; a kind that is not in the table is nothing")

	# 写坏的表: 每一处各报一条, 能用的留下、坏值换成能用的
	AilmentDB._reset()
	AilmentDB._parse({"interval": 0, "ailments": ["junk", {"name": "No Id"}, {"id": "noid"}, {"id": "dup", "name": "Dup", "type": "stun"},
		{"id": "dup", "name": "Dup", "type": "stun"}, {"id": "odd", "name": "Odd", "type": "sleep", "extra": 1}, {"id": "c", "name": "C", "magic": "yes", "color": "red"}]})
	AilmentDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := AilmentDB.errors
	_check(bad.size() == 10 and _reports(bad, "interval 要 > 0") and _reports(bad, "不是一个对象") and _reports(bad, "要有 id 和 name") and _reports(bad, "id 重复")
		and _reports(bad, "type 只能是") and _reports(bad, "不认识的字段") and _reports(bad, "magic 只能是") and _reports(bad, "color 不是"),
		"AILMENT VALIDATION: every problem in a broken table is reported - a bad beat, junk, a missing id or name, a duplicate id, an unknown type / field, a missing type, a bad magic flag / color (%d)  %s" % [bad.size(), str(bad)])
	_check(AilmentDB.ids() == ["dup", "odd", "c"] and is_equal_approx(AilmentDB.interval(), 0.5) and AilmentDB.ailment("odd").type == AilmentDef.Type.DOT
		and AilmentDB.ailment("c").type == AilmentDef.Type.DOT and not AilmentDB.ailment("c").magic and AilmentDB.ailment("c").color == Color.WHITE and AilmentDB.ailment("dup").type == AilmentDef.Type.STUN,
		"AILMENT VALIDATION: the usable entries are kept and broken values replaced (the default beat, damage over time, physical, white)")
	AilmentDB._reset()
	AilmentDB._parse({"ailments": [{"id": "only"}]})
	AilmentDB._loaded = true
	_check(AilmentDB.errors.size() == 2 and _reports(AilmentDB.errors, "要有 id 和 name") and _reports(AilmentDB.errors, "一种异常状态都没有") and AilmentDB.ids().is_empty(),
		"AILMENT VALIDATION: an entry without a name is dropped - a table left without a single ailment is reported")
	AilmentDB._reset()
	AilmentDB.ensure_loaded()
	_check(AilmentDB.errors.is_empty() and AilmentDB.ids().size() == 7, "AILMENT VALIDATION: the real table loads again after the broken one")

	# 判定段上那一块的共同检查(SkillDB / MonsterDB 都走它): 种类要在表里, 持续伤害要写伤害(1 级和最高级都 > 0), 控制类的不带伤害
	var problems: Array = []
	_check(not AilmentDB.check_spec({"kind": "nope", "chance": 100.0, "time": 1.0}, 1, "x", problems) and problems.size() == 1 and str(problems[0]).contains("不存在"),
		"AILMENT SPEC: a kind that is not in the table is reported and the block is not taken")
	problems.clear()
	var fading := SkillDef.Scaled.new()
	fading.base = 10.0
	fading.step = -2.0
	_check(not AilmentDB.check_spec({"kind": "burn", "chance": 100.0, "time": 1.0}, 1, "x", problems) and problems.size() == 1 and str(problems[0]).contains("要写 damage")
		and not AilmentDB.check_spec({"kind": "burn", "chance": 100.0, "time": 1.0, "damage": fading}, 10, "x", problems) and problems.size() == 2,
		"AILMENT SPEC: damage over time needs a damage that is above 0 at the first rank and at the top rank")
	problems.clear()
	var control := {"kind": "stun", "chance": 100.0, "time": 1.0, "damage": 5.0}
	_check(AilmentDB.check_spec(control, 1, "x", problems) and problems.size() == 1 and str(problems[0]).contains("不用写 damage") and not control.has("damage")
		and AilmentDB.check_spec({"kind": "burn", "chance": 100.0, "time": 1.0, "damage": 5.0}, 1, "x", problems) and problems.size() == 1,
		"AILMENT SPEC: a control ailment does not damage - a damage written on it is reported and dropped; a well-formed block passes")

	# character.json 的 combat.element / combat.ailment
	_check(CharacterDB.element_divisor() == 220.0 and is_equal_approx(CharacterDB.element_scale(22.0, 0.0), 1.1) and is_equal_approx(CharacterDB.element_scale(0.0, 22.0), 0.9)
		and is_equal_approx(CharacterDB.element_scale(10.0, 10.0), 1.0) and is_equal_approx(CharacterDB.element_scale(-22.0, 22.0), 0.8)
		and CharacterDB.ailment_immune_resist() == 200.0 and CharacterDB.ailment_chance_per_level() == 2.0 and CharacterDB.ailment_immune_gap() == 50 and CharacterDB.ailment_time_per_level() == 1.0,
		"ELEMENT CONFIG: 22 Strengthening over the target's Resistance make an elemental hit 10% harder (22 under: 10% softer); the ailment rules are DNF's 200 / 2% / 50 levels / 1%")
	CharacterDB._reset()
	CharacterDB._parse({"combat": {"element": 5, "ailment": "nope", "extra": 1}})
	CharacterDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	bad = CharacterDB.errors
	_check(bad.size() == 5 and str(bad).count("不能都是 0") == 2 and _reports(bad, "combat 里有不认识的字段 'extra'") and _reports(bad, "缺少 element") and _reports(bad, "缺少 ailment")
		and is_equal_approx(CharacterDB.element_divisor(), 220.0) and CharacterDB.ailment_immune_gap() == 50,
		"ELEMENT VALIDATION: an unknown field and a rule block that is not an object are reported (the other two come from the bare-bones config); the rules keep their defaults (%d)  %s" % [bad.size(), str(bad)])
	CharacterDB._reset()
	CharacterDB._parse({"combat": {"element": {"divisor": 0}, "ailment": {"immune": -5, "level_chance": -1, "immune_gap": 0, "level_time": -2, "extra": 1}}})
	CharacterDB._loaded = true
	bad = CharacterDB.errors
	_check(bad.size() == 8 and _reports(bad, "combat.element.divisor 要 > 0") and _reports(bad, "combat.ailment.immune 要 > 0") and _reports(bad, "combat.ailment.level_chance")
		and _reports(bad, "combat.ailment.immune_gap") and _reports(bad, "combat.ailment.level_time") and _reports(bad, "不认识的字段 'extra'")
		and is_equal_approx(CharacterDB.element_divisor(), 220.0) and CharacterDB.ailment_immune_resist() == 200.0 and CharacterDB.ailment_chance_per_level() == 2.0
		and CharacterDB.ailment_immune_gap() == 50 and CharacterDB.ailment_time_per_level() == 1.0,
		"ELEMENT VALIDATION: a divisor / immunity of 0 or less, negative per-level numbers and a gap under 1 are reported and fall back to the defaults (%d)  %s" % [bad.size(), str(bad)])
	CharacterDB._reset()
	CharacterDB._parse({"combat": {"element": {"divisor": 100}, "ailment": {"immune": 150, "level_chance": 5, "immune_gap": 10, "level_time": 3}}})
	CharacterDB._loaded = true
	_check(CharacterDB.errors.size() == 2 and str(CharacterDB.errors).count("不能都是 0") == 2 and is_equal_approx(CharacterDB.element_divisor(), 100.0) and is_equal_approx(CharacterDB.element_scale(10.0, 0.0), 1.1)
		and CharacterDB.ailment_immune_resist() == 150.0 and CharacterDB.ailment_chance_per_level() == 5.0 and CharacterDB.ailment_immune_gap() == 10 and CharacterDB.ailment_time_per_level() == 3.0,
		"ELEMENT VALIDATION: the rules can be tuned in the config - a divisor of 100 makes 10 points 10%%, and the ailment numbers follow suit (the two errors are the bare-bones config's)  %s" % str(CharacterDB.errors))
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	_check(CharacterDB.errors.is_empty(), "ELEMENT VALIDATION: the real config loads again after the broken one")

	# 属性键: 四种属性、编号、el_<id> / res_<id>
	_check(ItemDB.ELEMENTS == ["fire", "ice", "light", "dark"] and ItemDB.element_index("light") == 2 and ItemDB.element_index("nope") == -1 and ItemDB.element_name(1) == "Ice"
		and AttackDef.element_of("dark") == AttackDef.Element.DARK and AttackDef.element_of("nope") == AttackDef.Element.NONE and AttackDef.element_id(AttackDef.Element.FIRE) == "fire"
		and AttackDef.element_id(AttackDef.Element.NONE) == "" and ItemDB.element_stat({"el_fire": 12.0, "res_fire": 3.0}, 0) == 12.0
		and ItemDB.element_stat({"el_fire": 12.0, "res_fire": 3.0}, 0, true) == 3.0 and ItemDB.element_stat({"el_fire": 12.0}, 3) == 0.0,
		"ELEMENT CONFIG: the four elements are fire / ice / light / dark, numbered like AttackDef.Element, with the stat keys el_<id> (Strengthening) / res_<id> (Resistance)")
	_check(ItemDB.STAT_INFO["el_fire"]["name"] == "Fire Strengthening" and ItemDB.STAT_INFO["res_ice"]["kind"] == "int" and ItemDB.STAT_INFO["ailment_resist"]["name"] == "Status Ailment Resistance"
		and ItemDB.ELEMENT_NAMES == ["Fire", "Ice", "Light", "Dark"] and ItemDB.ELEMENT_COLORS.size() == 4,
		"ELEMENT CONFIG: Strengthening, Resistance and ailment resistance are ordinary integer stats, so gear / passives / buffs / debuffs all use them the same way")
	_check(ItemDB.item("flame_stone").stats["el_fire"] == 15.0 and ItemDB.item("ember_blade").stats["el_fire"] == 10.0 and ItemDB.item("star_sapphire").stats["el_ice"] == 12.0
		and ItemDB.item("star_sapphire").stats["res_fire"] == 10.0 and ItemDB.item("relic_band").stats["ailment_resist"] == 20.0 and ItemDB.item("tempered_chain").stats["res_ice"] == 15.0
		and ItemDB.item("training_sword").stats.keys() == ["atk"],
		"ELEMENT CONFIG: some of the test gear carries them (Flame Stone Fire +15, Star Sapphire Ice +12 / Fire Resistance 10, Relic Band ailment resistance 20); ordinary gear is unchanged")

	# 几率 / 持续时间 / 每一跳: 纯公式
	var burn_spec := {"kind": "burn", "chance": 50.0, "time": 3.0, "damage": 6.0}
	_check(is_equal_approx(AilmentDB.chance(burn_spec, 1, 0.0, 1, false), 50.0) and is_equal_approx(AilmentDB.chance(burn_spec, 1, 100.0, 1, false), 25.0)
		and is_equal_approx(AilmentDB.chance(burn_spec, 1, 50.0, 1, false), 37.5) and is_equal_approx(AilmentDB.chance(burn_spec, 11, 0.0, 1, false), 60.0)
		and is_equal_approx(AilmentDB.chance(burn_spec, 1, 0.0, 11, false), 40.0) and is_equal_approx(AilmentDB.chance(burn_spec, 1, -100.0, 1, false), 75.0),
		"AILMENT CHANCE: chance x (1 - ailment resistance / 200) x (1 + level difference x 2%) - 100 resistance halves it, 10 levels up add a fifth, 10 levels down take a fifth")
	_check(AilmentDB.chance(burn_spec, 1, 200.0, 1, false) == 0.0 and AilmentDB.chance(burn_spec, 1, 250.0, 1, false) == 0.0 and AilmentDB.chance(burn_spec, 1, 0.0, 1, true) == 0.0
		and AilmentDB.chance(burn_spec, 1, 0.0, 51, false) == 0.0 and is_equal_approx(AilmentDB.chance(burn_spec, 1, 0.0, 50, false), 1.0)
		and AilmentDB.chance({"kind": "burn", "chance": 100.0, "time": 3.0, "damage": 6.0}, 30, 0.0, 1, false) == 100.0,
		"AILMENT CHANCE: 200 resistance, an immune target or one 50 levels above the ailment's level make it 0; it never goes past 100")
	_check(not AilmentDB.roll(burn_spec, 1, 200.0, 1, false) and AilmentDB.roll({"kind": "burn", "chance": 100.0, "time": 3.0, "damage": 6.0}, 1, 0.0, 1, false), "AILMENT CHANCE: the roll follows the chance (never at 200 resistance, always at 100%)")
	var stun_spec := {"kind": "stun", "chance": 100.0, "time": 2.0}
	_check(is_equal_approx(AilmentDB.duration(stun_spec, 1, 1), 2.0) and is_equal_approx(AilmentDB.duration(stun_spec, 11, 1), 2.2) and is_equal_approx(AilmentDB.duration(stun_spec, 1, 11), 1.8)
		and is_equal_approx(AilmentDB.duration(stun_spec, 1, 300), 0.0) and is_equal_approx(AilmentDB.duration(burn_spec, 11, 1), 3.0),
		"AILMENT DURATION: a control lasts x (1 + level difference x 1%) - 2 s is 2.2 s ten levels up and 1.8 s ten levels down, never under 0; damage over time keeps its time")
	_check(AilmentDB.level_of(burn_spec, 7) == 7 and AilmentDB.level_of({"kind": "stun", "chance": 100.0, "time": 2.0, "level": 3}, 7) == 3, "AILMENT LEVEL: an ailment without a level of its own is cast at its source's level")
	_check(AilmentDB.tick_count(3.0) == 6 and AilmentDB.tick_count(0.4) == 0 and AilmentDB.tick_count(1.2) == 2 and AilmentDB.tick_count(0.0) == 0,
		"AILMENT TICKS: 3 s of damage over time is 6 ticks; a remainder under half a second is nothing")
	_check(AilmentDB.tick_damage(6.0, 134.0, 0.0, 0.0) == 4 and AilmentDB.tick_damage(0.4, 100.0, 0.0, 0.0) == 0 and AilmentDB.tick_damage(40.0, 100.0, 200.0, 0.0) == 10
		and AilmentDB.tick_damage(40.0, 100.0, 200.0, 100.0) == 5 and AilmentDB.tick_damage(10.0, 100.0, 0.0, 199.0) == 1 and AilmentDB.tick_damage(10.0, 100.0, 0.0, 500.0) == 1,
		"AILMENT TICK DAMAGE: per tick = 6% of 134 attack a second is 8, so 4 a tick; 200 defense halves it, 100 ailment resistance halves it again; never under 1 (nothing at all when the per-second damage rounds to 0)")

# ---------------------------------------------------------------- 技能 / 怪物表里的属性和异常状态: 配置
## skills.json 的 element / 判定段的 ailment、怪物表的 res / ailment_resist / immune、招上的 element / ailment: 读出来的值(技能按等级线性)、按等级拼出来的攻击数据、
## 提示框里的那一行; 写坏了每一处都报出来、换成能用的
func _test_ailments_config() -> void:
	SkillDB.ensure_loaded()
	MonsterDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and MonsterDB.errors.is_empty(), "ELEMENT / AILMENT CONFIG: skills.json and monsters.json load without errors  %s %s" % [str(SkillDB.errors), str(MonsterDB.errors)])
	var slash := SkillDB.skill("flame_slash")
	var sting := SkillDB.skill("frost_sting")
	var ail: Dictionary = slash.hits[0]["ailment"]
	_check(slash.element == AttackDef.Element.FIRE and sting.element == AttackDef.Element.ICE and SkillDB.skill("searing_ground").element == AttackDef.Element.FIRE
		and SkillDB.skill("rising_slash").element == AttackDef.Element.NONE and str(ail["kind"]) == "burn" and ail["chance"].base == 50.0
		and ail["time"].base == 3.0 and ail["time"].step == 0.3 and ail["damage"].base == 6.0 and ail["damage"].step == 1.0 and not ail.has("level"),
		"ELEMENT / AILMENT CONFIG: a skill reads its element (none without one); a hit segment reads its ailment with a value per rank (Burn: 50% chance, 3 s, 6% per second)")
	var data := SkillDB.attack(slash, 3)
	_check(not data.ailment.is_empty() and data.element == AttackDef.Element.FIRE and is_equal_approx(float(data.ailment["chance"]), 50.0) and is_equal_approx(float(data.ailment["time"]), 3.6)
		and is_equal_approx(float(data.ailment["damage"]), 8.0) and not data.ailment.has("level") and str(data.ailment["kind"]) == "burn"
		and SkillDB.attack(SkillDB.skill("rising_slash"), 1).ailment.is_empty(),
		"ELEMENT / AILMENT CONFIG: the attack data of rank 3 carries the element and the ailment at that rank (3.6 s, 8% per second); an ordinary skill carries no ailment")
	_check(not sting.hits[0]["ailment"].has("damage") and not SkillDB.attack(sting, 1).ailment.has("damage") and SkillDB.attack(sting, 1).ailment.has("chance")
		and is_equal_approx(float(SkillDB.attack(sting, 1).ailment["chance"]), 40.0),
		"ELEMENT / AILMENT CONFIG: a control ailment has no damage at all, just its chance and time")
	_check(SkillDB.value_lines(slash, 1) == [{"label": "Damage", "text": "60%  (70%)"}, {"label": "Burn", "text": "50%  (50%)  ·  3 s  (3.3 s)  ·  6% / s  (7% / s)"}]
		and SkillDB.value_lines(sting, 10) == [{"label": "Damage", "text": "117%"}, {"label": "Freeze", "text": "67%  ·  3.3 s"}],
		"ELEMENT / AILMENT CONFIG: the tooltip lists an ailment under its own name - chance (left out only when it is 100%%), time and damage per second, the next rank in brackets until the top rank  %s %s" % [str(SkillDB.value_lines(slash, 1)), str(SkillDB.value_lines(sting, 10))])
	_check(SkillDB.value_lines(sting, 1) == [{"label": "Damage", "text": "45%  (53%)"}, {"label": "Freeze", "text": "40%  (43%)  ·  1.5 s  (1.7 s)"}],
		"ELEMENT / AILMENT CONFIG: at rank 1 Frost Sting shows the next rank in brackets (43% next to 40%, 1.7 s next to 1.5 s)")

	# 真正的怪物表: 属抗 / 异常抗性 / 免疫, 招上的属性和异常状态
	var ember_def := MonsterDB.monster("ember_slime")
	var frost_def := MonsterDB.monster("frost_slime")
	var warlord := MonsterDB.monster("ogre_warlord")
	_check(ember_def.res == {"fire": 50.0, "ice": -25.0} and ember_def.ailment_resist == 0.0 and ember_def.immune.is_empty() and MonsterDB.monster("slime").res.is_empty()
		and ember_def.attack.element == AttackDef.Element.FIRE and str(ember_def.attack.ailment["kind"]) == "burn" and ember_def.attack.ailment["chance"] == 100.0 and ember_def.attack.ailment["damage"] == 4.0
		and ember_def.skills[0].attack.element == AttackDef.Element.FIRE and ember_def.skills[0].attack.ailment["time"] == 3.0 and str(ember_def.skills[1].attack.ailment["kind"]) == "stun"
		and not ember_def.skills[1].attack.ailment.has("damage"),
		"ELEMENT / AILMENT CONFIG: a monster reads its Resistances (negative = weak), ailment resistance and immunity; each of its moves carries its element and its ailment with plain numbers")
	_check(frost_def.res == {"ice": 60.0} and frost_def.ailment_resist == 30.0 and frost_def.immune == PackedStringArray(["freeze"]) and str(frost_def.skills[0].attack.ailment["kind"]) == "freeze"
		and str(frost_def.skills[1].attack.ailment["kind"]) == "root" and warlord.res == {"fire": 30.0, "light": -20.0} and warlord.ailment_resist == 50.0
		and warlord.immune == PackedStringArray(["freeze", "stun", "burn"]) and MonsterDB.monster("slime").immune.is_empty() and MonsterDB.monster("slime").ailment_resist == 0.0,
		"ELEMENT / AILMENT CONFIG: a Frost Slime resists ice and ailments and is immune to Freeze; the Ogre Warlord resists fire, is weak to light and is immune to Freeze / Stun / Burn")
	var ember: Monster = MonsterDB.spawn("ember_slime")
	var carried: bool = (ember != null and is_equal_approx(float(ember.element_resist["fire"]), 50.0) and is_equal_approx(float(ember.element_resist["ice"]), -25.0)
		and is_equal_approx(float(ember.element_resist["light"]), 0.0) and is_equal_approx(float(ember.element_power["dark"]), 0.0) and ember.ailment_resist == 0.0
		and not ember.is_immune_to("stun") and ember.attack.element == AttackDef.Element.FIRE and str(ember.attack.ailment["kind"]) == "burn")
	if ember != null:
		var doubled := ember.attack.copy_all()
		doubled.scale_damage(2.0)
		carried = carried and doubled.damage == 12 and is_equal_approx(float(doubled.ailment["damage"]), 8.0)
		ember.free()
	var frost: Monster = MonsterDB.spawn("frost_slime")
	var chilled: bool = frost != null and frost.ailment_resist == 30.0 and frost.is_immune_to("freeze") and not frost.is_immune_to("stun") and not frost.is_immune_to("nope")
	if frost != null:
		frost.free()
	_check(carried and chilled, "ELEMENT / AILMENT CONFIG: a spawned monster carries all of it; scaling a dungeon's damage scales the per-second damage of its ailment too")

	# 写坏的技能: 每一处各报一条, 坏值换成能用的
	SkillDB._reset()
	SkillDB._parse({"basic": {"ground": [{}], "air": {}}, "skills": [
		{"id": "e_elem", "name": "E Elem", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "element": "water",
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "ailment": {"kind": "nope", "time": 2}}]},
		{"id": "e_kind", "name": "E Kind", "type": "attack", "icon": "res://icon.svg", "pos": [1, 0],
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "ailment": {"time": 2}}]},
		{"id": "e_nodmg", "name": "E Nodmg", "type": "attack", "icon": "res://icon.svg", "pos": [2, 0],
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "ailment": {"kind": "burn", "time": 2}}]},
		{"id": "e_zero", "name": "E Zero", "type": "attack", "icon": "res://icon.svg", "pos": [3, 0], "max_rank": 10,
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "ailment": {"kind": "poison", "time": 2, "damage": [5, -1]}}]},
		{"id": "e_ctrl", "name": "E Ctrl", "type": "attack", "icon": "res://icon.svg", "pos": [4, 0],
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "ailment": {"kind": "stun", "time": 2, "damage": 5}}]},
		{"id": "e_chance", "name": "E Chance", "type": "attack", "icon": "res://icon.svg", "pos": [0, 1],
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "ailment": {"kind": "stun", "chance": 150, "time": 0, "extra": 1}}]},
		{"id": "e_junk", "name": "E Junk", "type": "attack", "icon": "res://icon.svg", "pos": [1, 1],
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "ailment": "slow"}]},
		{"id": "e_level", "name": "E Level", "type": "attack", "icon": "res://icon.svg", "pos": [2, 1],
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "ailment": {"kind": "stun", "time": 2, "level": [1, 1]}}]},
		{"id": "e_buff", "name": "E Buff", "type": "buff", "icon": "res://icon.svg", "pos": [3, 1], "element": "fire", "time": 3, "stats": {"atk": 1}},
		{"id": "e_shot", "name": "E Shot", "type": "attack", "icon": "res://icon.svg", "pos": [4, 1], "max_rank": 10,
			"hits": [{"kind": "shot", "from": 0.1, "speed": 300, "range": 300, "box": [0, 0, 50, 60], "damage": 10, "ailment": {"kind": "bleed", "chance": 30, "time": [2, 0.5], "damage": [4, 1], "level": 3}}]},
	]})
	SkillDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := SkillDB.errors
	_check(bad.size() == 12 and _reports(bad, "e_elem' 的 element 只能是") and _reports(bad, "e_elem' 的 hits[0] 的 ailment: 异常状态 'nope' 在 ailments.json 里不存在")
		and _reports(bad, "e_kind' 的 hits[0] 的 ailment: 异常状态要有 kind") and _reports(bad, "e_nodmg' 的 hits[0] 的 ailment: 持续伤害类('burn')的异常要写 damage")
		and _reports(bad, "e_zero' 的 hits[0] 的 ailment 的 damage 在 10 级的值") and _reports(bad, "e_ctrl' 的 hits[0] 的 ailment: 控制类('stun')的异常不扣血")
		and _reports(bad, "e_chance' 的 hits[0] 的 ailment 的 chance 不能超过 100") and _reports(bad, "e_chance' 的 hits[0] 的 ailment 的 time 在 1 级的值")
		and _reports(bad, "e_chance' 的 hits[0] 的 ailment 里有不认识的字段 'extra'") and _reports(bad, "e_junk' 的 hits[0] 的 ailment 不是一个对象")
		and _reports(bad, "e_buff' 里有不认识的字段 'element'"),
		"ELEMENT / AILMENT VALIDATION: every broken element / ailment on a skill is reported once - an unknown element or kind, no kind, no damage, damage that fades below 0, damage on a control, a chance over 100, no time, an unknown field, junk, an element on a buff (%d)  %s" % [bad.size(), str(bad)])
	_check(SkillDB.skill("e_elem").element == AttackDef.Element.NONE and not SkillDB.skill("e_elem").hits[0].has("ailment") and not SkillDB.skill("e_kind").hits[0].has("ailment")
		and not SkillDB.skill("e_nodmg").hits[0].has("ailment") and not SkillDB.skill("e_zero").hits[0].has("ailment") and not SkillDB.skill("e_junk").hits[0].has("ailment")
		and SkillDB.skill("e_buff").element == AttackDef.Element.NONE,
		"ELEMENT / AILMENT VALIDATION: an ailment with nothing usable in it leaves nothing; a bad element reads as no element")
	var fixed_stun: Dictionary = SkillDB.skill("e_ctrl").hits[0]["ailment"]
	var fixed_chance: Dictionary = SkillDB.skill("e_chance").hits[0]["ailment"]
	_check(str(fixed_stun["kind"]) == "stun" and not fixed_stun.has("damage") and fixed_stun["chance"].base == 100.0 and fixed_chance["chance"].base == 100.0 and fixed_chance["time"].base == 1.0,
		"ELEMENT / AILMENT VALIDATION: a damage on a control is dropped and the rest kept; a chance over 100 and a missing time become 100% and 1 s")
	_check(SkillDB.attack(SkillDB.skill("e_shot"), 1).ailment == {"kind": "bleed", "chance": 30.0, "time": 2.0, "damage": 4.0, "level": 3.0}
		and SkillDB.attack(SkillDB.skill("e_shot"), 3).ailment == {"kind": "bleed", "chance": 30.0, "time": 3.0, "damage": 6.0, "level": 3.0}
		and SkillDB.ailment(SkillDB.skill("e_level").hits[0], 5) == {"kind": "stun", "chance": 100.0, "time": 2.0, "level": 5.0},
		"ELEMENT / AILMENT CONFIG: attack() resolves every number for the rank - chance, time, damage per second and the ailment's level; a shot can carry one too")
	_check(SkillDB.value_lines(SkillDB.skill("e_shot"), 1) == [{"label": "Damage", "text": "10%  (10%)"}, {"label": "Bleed", "text": "30%  (30%)  ·  2 s  (2.5 s)  ·  4% / s  (5% / s)"}]
		and SkillDB.value_lines(SkillDB.skill("e_level"), 1) == [{"label": "Damage", "text": "10%"}, {"label": "Stun", "text": "2 s"}],
		"ELEMENT / AILMENT CONFIG: a 100%% control lists only its time; damage over time lists chance, time and damage per second  %s" % str(SkillDB.value_lines(SkillDB.skill("e_shot"), 1)))

	# 写坏的怪物表
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "m_ok", "scene": "res://scenes/slime.tscn", "name": "M Ok", "hp": 10, "cost": 10, "res": {"fire": 20, "ice": -10}, "ailment_resist": 30, "immune": ["freeze", "stun"],
			"attack": {"duration": 0.36, "active_to": 0.24, "box": [2, 0, 46, 26], "element": "ice", "ailment": {"kind": "freeze", "chance": 100, "time": 1.5}},
			"skills": [{"name": "M Skill", "duration": 0.4, "cooldown": 3, "element": "dark",
				"hits": [{"kind": "shot", "from": 0.1, "speed": 300, "range": 300, "box": [0, 0, 50, 60], "damage": 5, "ailment": {"kind": "poison", "chance": 50, "time": 3, "damage": 4, "level": 2}}]}]},
		{"id": "m_bad", "scene": "res://scenes/slime.tscn", "name": "M Bad", "hp": 10, "cost": 10, "res": "nope", "ailment_resist": "high", "immune": "all", "extra": 1},
		{"id": "m_res", "scene": "res://scenes/slime.tscn", "name": "M Res", "hp": 10, "cost": 10, "res": {"water": 5, "fire": "hot"}, "immune": ["nope", "stun", "stun"]},
		{"id": "m_move", "scene": "res://scenes/slime.tscn", "name": "M Move", "hp": 10, "cost": 10,
			"attack": {"duration": 0.36, "active_to": 0.24, "box": [2, 0, 46, 26], "element": "wind", "ailment": {"kind": "stun", "time": 2, "damage": 3}},
			"skills": [{"name": "M Skill", "duration": 0.4, "cooldown": 3, "element": 5,
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 5, "ailment": "slow"}]},
			{"name": "M Skill2", "duration": 0.4, "cooldown": 3,
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 5, "ailment": {"kind": "burn", "time": 2}}]}]},
	]})
	MonsterDB._loaded = true
	bad = MonsterDB.errors
	_check(bad.size() == 12 and _reports(bad, "m_bad' 的 res 不是一个对象") and _reports(bad, "m_bad' 的 ailment_resist(异常抗性)") and _reports(bad, "m_bad' 的 immune 不是一个数组")
		and _reports(bad, "m_bad' 里有不认识的字段 'extra'") and _reports(bad, "m_res' 的 res 里有不认识的属性 'water'") and _reports(bad, "m_res' 的 res.fire 要是一个数")
		and _reports(bad, "m_res' 的 immune 里有不认识的异常状态 'nope'") and _reports(bad, "m_move' 的 attack 的 element 只能是") and _reports(bad, "m_move' 的 attack 的 ailment: 控制类('stun')的异常不扣血")
		and _reports(bad, "m_move' 的 skills[0] 的 element 只能是") and _reports(bad, "m_move' 的 skills[0] 的 hits[0] 的 ailment 不是一个对象")
		and _reports(bad, "m_move' 的 skills[1] 的 hits[0] 的 ailment: 持续伤害类('burn')的异常要写 damage"),
		"ELEMENT / AILMENT VALIDATION: every broken resistance / immunity / element / ailment in the monster table is reported once (%d)  %s" % [bad.size(), str(bad)])
	var m_ok := MonsterDB.monster("m_ok")
	var m_attack: AttackDef = m_ok.skills[0].attack
	_check(m_ok.res == {"fire": 20.0, "ice": -10.0} and m_ok.ailment_resist == 30.0 and m_ok.immune == PackedStringArray(["freeze", "stun"]) and m_ok.attack.element == AttackDef.Element.ICE
		and m_ok.attack.ailment == {"kind": "freeze", "chance": 100.0, "time": 1.5} and m_attack.element == AttackDef.Element.DARK
		and m_attack.ailment == {"kind": "poison", "chance": 50.0, "time": 3.0, "damage": 4.0, "level": 2.0},
		"ELEMENT / AILMENT VALIDATION: a well-formed monster keeps everything - Resistances, ailment resistance, immunity, the element and ailment of its attack and of its skill")
	_check(MonsterDB.monster("m_bad").res.is_empty() and MonsterDB.monster("m_bad").ailment_resist == 0.0 and MonsterDB.monster("m_bad").immune.is_empty()
		and MonsterDB.monster("m_res").res.is_empty() and MonsterDB.monster("m_res").immune == PackedStringArray(["stun"])
		and MonsterDB.monster("m_move").attack.element == AttackDef.Element.NONE and MonsterDB.monster("m_move").attack.ailment == {"kind": "stun", "chance": 100.0, "time": 2.0}
		and MonsterDB.monster("m_move").skills[0].attack.element == AttackDef.Element.NONE and MonsterDB.monster("m_move").skills[0].attack.ailment.is_empty()
		and MonsterDB.monster("m_move").skills[1].attack.ailment.is_empty(),
		"ELEMENT / AILMENT VALIDATION: broken values fall back - no resistance / immunity, no element, no ailment; a damage on a control is dropped; a kind named twice is kept once")
	# 重新读真正的配置(怪物表先读: 技能表读完要查召唤物在不在怪物表里)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and MonsterDB.errors.is_empty() and SkillDB.skill("flame_slash").element == AttackDef.Element.FIRE and MonsterDB.monster("frost_slime").immune == PackedStringArray(["freeze"]),
		"ELEMENT / AILMENT VALIDATION: the real configs load again after the broken ones  %s %s" % [str(SkillDB.errors), str(MonsterDB.errors)])

# ---------------------------------------------------------------- 属性强化 / 抗性的规则
## 属强 / 属抗从装备并进人物的能力、从怪物表并进怪物的(减抗的减益加在上面); 带属性的攻击在伤害的最后一步按(攻方属强 - 目标属抗)放大 / 减免, 无属性的不动;
## 先减防御、再乘暴击、最后乘属强; 人物的技能和怪物的招带着配置里的属性
func _test_elements() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	_pacify(main)
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var dummy := _spawn_monster(main, "ogre", Vector2(700.0, lane))
	var target := _spawn_monster(main, "slime", Vector2(900.0, lane))
	target.max_hp = 5000
	target.hp = 5000
	var fire := AttackDef.make({"damage": 100, "element": AttackDef.Element.FIRE, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var ice := AttackDef.make({"damage": 100, "element": AttackDef.Element.ICE, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var plain := AttackDef.make({"damage": 100, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	_check(dummy.attack_power == 100 and _damage(dummy, target, plain) == 100 and _damage(dummy, target, fire) == 100, "ELEMENT: an elemental hit with no Strengthening against no Resistance deals what a plain hit does (100)")
	dummy.element_power["fire"] = 22.0
	_check(_damage(dummy, target, plain) == 100 and _damage(dummy, target, ice) == 100 and _damage(dummy, target, fire) == 110, "ELEMENT: 22 Fire Strengthening make the fire hit 10% harder (110); a plain hit and other elements are untouched")
	target.element_resist["fire"] = 22.0
	_check(_damage(dummy, target, fire) == 100, "ELEMENT: 22 Fire Resistance on the target cancels 22 Strengthening on the attacker (back to 100)")
	dummy.element_power["fire"] = 44.0
	target.element_resist["fire"] = -22.0
	_check(_damage(dummy, target, fire) == 130 and _damage(dummy, target, plain) == 100, "ELEMENT: only the difference counts - 44 against -22 is 66 points, +30% (130)")
	dummy.element_power["fire"] = -22.0
	target.element_resist["fire"] = 0.0
	_check(_damage(dummy, target, fire) == 90, "ELEMENT: negative Strengthening (from a debuff) makes the hit softer (90)")
	dummy.element_power["fire"] = -1000.0
	_check(_damage(dummy, target, fire) == 1, "ELEMENT: an elemental hit never drops under 1")
	dummy.element_power["fire"] = 44.0
	target.defense = 200
	var fire_hit := Hitbox.new(dummy, fire)
	_check(_damage(dummy, target, plain) == 50 and _damage(dummy, target, fire) == 60 and target.damage_taken(fire_hit, true) == 90 and target.damage_taken(Hitbox.new(dummy, plain), true) == 75,
		"ELEMENT: defense comes first (200: 100 -> 50), the critical multiplier next (75), Strengthening last (50 -> 60, a critical 75 -> 90)")
	target.magic_defense = 200
	var frost := AttackDef.make({"damage": 100, "magic": true, "element": AttackDef.Element.ICE, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	dummy.element_power["ice"] = 22.0
	_check(_damage(dummy, target, frost) == 55 and _damage(dummy, target, fire) == 60, "ELEMENT: a magic hit is the same by Magic Defense and Magic Strengthening (50 -> 55)")

	# 人物: 装备的属强 / 属抗 / 异常抗性并进能力
	var inv := player.inventory
	player.level = 26
	var wear := func(id: String) -> void:
		inv.add(ItemDB.item(id))
		inv.equip_from(_ref_of(inv, id))
	wear.call("ember_blade")
	_check(is_equal_approx(float(player.element_power["fire"]), 10.0) and is_equal_approx(float(player.element_power["ice"]), 0.0) and is_equal_approx(float(player.element_resist["fire"]), 0.0)
		and is_equal_approx(float(player.ailment_resist), 0.0) and is_equal_approx(float(player.stat_bonuses["el_fire"]), 10.0),
		"ELEMENT: gear's Strengthening goes into the player's stats (Ember Blade: Fire +10); Resistances stay at 0")
	wear.call("star_sapphire")
	wear.call("relic_band")
	_check(is_equal_approx(float(player.element_power["fire"]), 10.0) and is_equal_approx(float(player.element_power["ice"]), 12.0) and is_equal_approx(float(player.element_resist["fire"]), 10.0)
		and is_equal_approx(float(player.element_resist["ice"]), 0.0) and is_equal_approx(float(player.ailment_resist), 20.0),
		"ELEMENT: more gear adds up - Ice Strengthening 12, Fire Resistance 10, ailment resistance 20")
	# 带属性的技能: 火焰斩(60%, 火)打在没有属抗的怪身上(异常抗性拉满, 灼烧必不上: 这里只考伤害)
	target.defense = 0
	target.magic_defense = 0
	target.ailment_resist = 200.0
	target.global_position = _at(main, Vector2(440.0, lane))
	var slash := SkillDB.attack(SkillDB.skill("flame_slash"), 1)
	var before := target.hp
	if await _cast_now(main, slash):
		await _until(func() -> bool: return target.hp < before, 30)
	_check(target.hp == before - 163 and player.attack_power == 260 and target.ailments.is_empty(),
		"ELEMENT: Flame Slash (60%%, Fire) from a Lv.26 character with Fire +10 deals 60%% x 260 attack (Ember Blade 30 + Star Sapphire 40, x 1.532 by Strength) = 156, x 1.045 = 163  [hp %d, attack %d]" % [target.hp, player.attack_power])

	# 怪物: 属抗在怪物表里, 减抗的减益加在这上面; 怪物的招带着属性, 人物的属抗减免它
	var ember := _spawn_monster(main, "ember_slime", Vector2(700.0, 560.0))
	dummy.element_power["fire"] = 0.0
	dummy.element_power["ice"] = 0.0
	_check(is_equal_approx(float(ember.element_resist["fire"]), 50.0) and is_equal_approx(float(ember.element_resist["ice"]), -25.0) and is_equal_approx(float(ember.element_power["fire"]), 0.0)
		and _damage(dummy, ember, plain) == 100 and _damage(dummy, ember, fire) == 77 and _damage(dummy, ember, ice) == 111,
		"ELEMENT: an Ember Slime resists fire (50: 100 -> 77) and is weak to ice (-25: 100 -> 111); a plain hit is unaffected")
	ember.apply_debuff({"name": "Test Chill", "time": 5.0, "stats": {"res_fire": -50.0, "res_ice": 10.0}}, player)
	_check(_damage(dummy, ember, fire) == 100 and _damage(dummy, ember, ice) == 107, "ELEMENT: a resistance-lowering debuff adds to the table's Resistances (fire 50 - 50 = 0; ice -25 + 10 = -15: 107)")
	ember._tick_debuffs(6.0)
	_check(_damage(dummy, ember, fire) == 77, "ELEMENT: ...and when the debuff is gone so is its effect")
	var big := AttackDef.make({"damage": 100, "element": AttackDef.Element.FIRE})
	var geared := player.damage_taken(Hitbox.new(ember, big))
	player.element_resist["fire"] = 0.0
	var bare := player.damage_taken(Hitbox.new(ember, big))
	player.element_resist["fire"] = 210.0
	var proof := player.damage_taken(Hitbox.new(ember, big))
	_check(ember.attack.element == AttackDef.Element.FIRE and ember.skills[0].element == AttackDef.Element.FIRE and geared < bare and proof < geared and proof == maxi(1, roundi(float(bare) * CharacterDB.element_scale(0.0, 210.0))),
		"ELEMENT: a monster's elemental move is softened by the player's Fire Resistance (100 from an Ember Slime: %d geared, %d with none, %d at 210)" % [geared, bare, proof])
	await _drop(main)

# ---------------------------------------------------------------- 异常状态的规则
## 持续伤害: 每隔 0.5 秒掉一跳, 伤害是上的时候算好的, 同一种不叠加、不同种的叠在一起; 发动几率看异常抗性和等级, 200 抗性 / 高 50 级 / 免疫的不上;
## 控制(眩晕 / 冰冻 / 束缚): 动不了 / 走不了, 霸体 / 浮空 / 倒地的不上, 同时只挂一种, 被挑飞 / 击倒会解掉; 死了 / 重生清掉; 结算里打中了才上; 持续伤害把怪打死算人物的
func _test_ailments() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var hud: CanvasLayer = main.get_node("HUD")
	_pacify(main)
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var dummy := _spawn_monster(main, "slime", Vector2(700.0, lane))
	dummy.max_hp = 5000
	dummy.hp = 5000
	var burn := {"kind": "burn", "chance": 100.0, "time": 3.0, "damage": 10.0}
	var poison := {"kind": "poison", "chance": 100.0, "time": 3.0, "damage": 10.0}
	var stun := {"kind": "stun", "chance": 100.0, "time": 2.0}
	var freeze := {"kind": "freeze", "chance": 100.0, "time": 1.0}
	var root := {"kind": "root", "chance": 100.0, "time": 2.0}
	var ticks: Array = []
	var taken := [0]
	battle.ailment_ticked.connect(func(target: Entity, _kind: String, _source: Entity, dmg: int) -> void: ticks.append([target, dmg, target.is_dead()]))
	dummy.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: taken[0] += 1)

	# ---- 持续伤害
	_check(player.magic_power == 100 and dummy.apply_ailment(burn, player) and dummy.ailments.has("burn") and is_equal_approx(float(dummy.ailments["burn"]["left"]), 3.0)
		and int(dummy.ailments["burn"]["per_tick"]) == 5 and is_equal_approx(float(dummy.ailments["burn"]["tick"]), 0.5) and dummy.ailments["burn"]["source"] == player
		and dummy.state == Entity.State.IDLE and dummy.hp == 5000 and not dummy.is_disabled(),
		"AILMENT: a damage-over-time ailment goes on without any hit reaction (nothing off at once); its tick is fixed when it is applied - 10% of 100 magic attack a second is 5 a tick")
	await _step(29)
	_check(dummy.hp == 5000 and ticks.is_empty(), "AILMENT: nothing happens before the first beat (0.5 s)")
	await _step(1)
	_check(dummy.hp == 4995 and ticks.size() == 1 and ticks[0][0] == dummy and ticks[0][1] == 5 and taken[0] == 0 and dummy.state == Entity.State.IDLE and player.hitstop == 0.0 and battle.hits_dealt == 0,
		"AILMENT: the first tick takes 5 HP half a second in; a tick is not a hit (no hit_taken, no flinch, not counted as a hit dealt)")
	await _step(150)
	_check(dummy.hp == 4970 and ticks.size() == 6 and dummy.ailments.is_empty() and taken[0] == 0, "AILMENT: 3 s is 6 ticks of 5 (30 HP), then it is over by itself")

	# 伤害是上的时候算好的: 之后施放者变强 / 变弱、目标的防御变了都不改; 再上同一种不叠加(时间取长的、数值换成新的、节拍照走)
	dummy.apply_ailment({"kind": "burn", "chance": 100.0, "time": 3.0, "damage": 40.0}, player)
	var was := player.magic_power
	player.magic_power = 999.0
	_check(int(dummy.ailments["burn"]["per_tick"]) == 20, "AILMENT: the per-tick damage is settled when the ailment lands - the source growing stronger afterwards changes nothing (still 20)")
	player.magic_power = was
	await _step(20)
	var beat := float(dummy.ailments["burn"]["tick"])
	var left := float(dummy.ailments["burn"]["left"])
	_check(dummy.apply_ailment({"kind": "burn", "chance": 100.0, "time": 1.0, "damage": 10.0}, player) and dummy.ailments.size() == 1 and is_equal_approx(float(dummy.ailments["burn"]["left"]), left)
		and int(dummy.ailments["burn"]["per_tick"]) == 5 and float(dummy.ailments["burn"]["tick"]) == beat,
		"AILMENT: the same ailment applied again does not stack - a shorter time does not cut what is left, the new numbers replace the old, the beat goes on from where it was")
	var hp0 := dummy.hp
	await _step(10)
	_check(dummy.hp == hp0 - 5 and ticks.size() == 7, "AILMENT: ...so the next tick lands on the old beat, for the new damage (5)")
	dummy.ailments.clear()
	dummy.apply_ailment({"kind": "burn", "chance": 100.0, "time": 1.0, "damage": 10.0}, player)
	_check(is_equal_approx(float(dummy.ailments["burn"]["left"]), 1.0) and dummy.apply_ailment({"kind": "burn", "chance": 100.0, "time": 5.0, "damage": 10.0}, player)
		and is_equal_approx(float(dummy.ailments["burn"]["left"]), 5.0) and dummy.ailments.size() == 1,
		"AILMENT: a longer reapplication does stretch the time (1 s -> 5 s); still only one Burn")
	dummy.defense = 200
	dummy.magic_defense = 200
	dummy.ailment_resist = 100.0
	dummy.ailments.clear()
	_check(dummy.apply_ailment({"kind": "burn", "chance": 100.0, "time": 3.0, "damage": 40.0}, player) and int(dummy.ailments["burn"]["per_tick"]) == 5,
		"AILMENT: each tick is softened by the target's defenses (200: half) and its ailment resistance (100: half again) - 40 a second comes to 5 a tick")
	dummy.defense = 0
	_check(int(dummy.ailments["burn"]["per_tick"]) == 5, "AILMENT: the target's defense changing afterwards does not touch a tick that was already settled")
	dummy.ailments.clear()
	dummy.magic_defense = 0
	dummy.ailment_resist = 199.0
	_check(dummy.apply_ailment(burn, player) and int(dummy.ailments["burn"]["per_tick"]) == 1, "AILMENT: a tick never drops under 1")
	dummy.ailments.clear()

	# ---- 发动几率: 异常抗性到了 200、目标比异常等级高 50 级及以上、免疫的, 不掷就是不上
	dummy.ailment_resist = 200.0
	_check(not dummy.try_ailment(burn, player) and dummy.ailments.is_empty(), "AILMENT CHANCE: a target with 200 ailment resistance never takes one")
	dummy.ailment_resist = 0.0
	dummy.level = 60
	_check(not dummy.try_ailment(burn, player) and dummy.ailments.is_empty(), "AILMENT CHANCE: a target 50 levels above the ailment's level (its caster's) is immune")
	dummy.level = 1
	_check(dummy.try_ailment(burn, player) and dummy.ailments.has("burn"), "AILMENT CHANCE: a 100% ailment on a target without resistance always goes on")
	dummy.ailments.clear()

	# ---- 控制类的持续时间按等级差放大 / 缩小
	player.level = 11
	_check(dummy.apply_ailment(stun, player) and is_equal_approx(float(dummy.ailments["stun"]["left"]), 2.2), "AILMENT DURATION: a control cast 10 levels above the target lasts 10% longer (2 s -> 2.2 s)")
	player.level = 1
	dummy.ailments.clear()
	dummy._on_ailments_changed()

	# ---- 眩晕: 和受击硬直 / 倒地一样动不了
	var x0 := player.global_position.x
	_check(player.apply_ailment(stun, dummy) and player.is_stunned() and player.is_disabled() and not player.is_rooted() and not player.is_frozen() and player.state == Entity.State.IDLE,
		"CONTROL: Stun on the player - disabled like a flinch or a knockdown")
	Input.action_press("move_right")
	await _step(10)
	Input.action_release("move_right")
	await _tap("attack")
	await _tap("jump")
	_check(is_equal_approx(player.global_position.x, x0) and player.state == Entity.State.IDLE and not player.is_airborne() and player.attack_def == null,
		"CONTROL: a stunned player can't walk, attack or jump")
	_check(hud._stance() == "(stunned)" and player._stars != null and player._stars.visible and is_equal_approx(float(player._flash_mat.get_shader_parameter("ailment_mix")), 0.2)
		and player._flash_mat.get_shader_parameter("ailment_color") == AilmentDB.ailment("stun").color,
		"CONTROL: the status panel says so; stars circle above the player's head and the sprite is tinted a little")
	await _until(func() -> bool: return not player.is_stunned(), 150)
	_check(not player.is_stunned() and not player.is_disabled() and player.ailments.is_empty() and not player._stars.visible and is_equal_approx(float(player._flash_mat.get_shader_parameter("ailment_mix")), 0.0),
		"CONTROL: when the time is up the player is free again - the stars and the tint go with it")

	# ---- 冰冻: 动画停在当前这一帧
	_check(player.apply_ailment(freeze, dummy) and player.is_frozen() and player.is_stunned() and not player.is_rooted(), "CONTROL: Freeze is a Stun that also freezes")
	await _step(1)
	_check(not player.anim.is_playing() and is_equal_approx(float(player._flash_mat.get_shader_parameter("ailment_mix")), 0.6) and hud._stance() == "(frozen)",
		"CONTROL: a frozen player's animation stops on its frame; the sprite is tinted strongly")
	Input.action_press("move_right")
	await _step(10)
	Input.action_release("move_right")
	_check(is_equal_approx(player.global_position.x, x0), "CONTROL: a frozen player can't walk")
	await _until(func() -> bool: return not player.is_frozen(), 90)
	_check(not player.is_stunned() and player.anim.is_playing() and hud._stance() == "(grounded)", "CONTROL: thawed - the animation plays on and the player moves again")

	# ---- 束缚: 走不了, 照样能出手
	_check(player.apply_ailment(root, dummy) and player.is_rooted() and not player.is_stunned() and not player.is_disabled() and hud._stance() == "(rooted)",
		"CONTROL: Root only stops walking - the player is not disabled")
	Input.action_press("move_right")
	await _step(10)
	Input.action_release("move_right")
	await _tap("jump")
	_check(is_equal_approx(player.global_position.x, x0) and not player.is_airborne(), "CONTROL: a rooted player can't walk or jump")
	await _tap("attack")
	_check(player.state == Entity.State.ATTACK, "CONTROL: ...but attacks as usual")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK and not player.is_disabled(), 60)
	await _step(2)
	var x1 := player.global_position.x   # 普攻自己会往前冲一点: 冲刺之前的位置打完再量
	await _double_tap("move_right")
	await _step(5)
	Input.action_release("move_right")
	_check(not player.is_dashing() and is_equal_approx(player.global_position.x, x1), "CONTROL: ...and can't start a dash")
	dummy.apply_ailment(root, player)
	dummy.velocity = Vector2(100.0, 0.0)
	dummy._apply_velocity()
	_check(dummy.velocity == Vector2.ZERO and dummy.state == Entity.State.IDLE, "CONTROL: a rooted monster doesn't walk either")

	# ---- 同时只挂一种控制, 再上一种就换掉; 持续伤害不同种的叠在一起、和控制也叠; statuses() 是界面的那份
	dummy.ailments.clear()
	dummy._on_ailments_changed()
	_check(dummy.apply_ailment(burn, player) and dummy.apply_ailment(poison, player) and dummy.apply_ailment(stun, player) and dummy.ailments.size() == 3 and dummy.is_stunned(),
		"AILMENT: damage over time of different kinds stacks, and with a control")
	_check(dummy.apply_ailment(root, player) and dummy.ailments.size() == 3 and not dummy.ailments.has("stun") and dummy.ailments.has("root") and dummy.is_rooted() and not dummy.is_stunned(),
		"CONTROL: only one control at a time - a new one replaces the old (as in DNF); the damage over time stays")
	dummy.apply_debuff({"name": "Test Slow", "time": 4.0, "stats": {"move_speed": -30.0}}, player)
	var listed := dummy.statuses()
	_check(listed.size() == 4 and str(listed[0]["name"]) == "Burn" and str(listed[1]["name"]) == "Poison" and str(listed[2]["name"]) == "Root" and str(listed[3]["name"]) == "Test Slow"
		and listed[2]["color"] == AilmentDB.ailment("root").color and bool(listed[2]["control"]) and not bool(listed[0]["control"]) and listed[3]["color"] == AilmentDB.DEBUFF_COLOR
		and is_equal_approx(float(listed[2]["total"]), 2.0),
		"AILMENT: statuses() lists the ailments first and the debuffs after, each with its name, color, time and whether it is a control")
	dummy.debuffs.clear()

	# ---- 哪些目标上不了控制: 霸体(一直的 / 出招时的)、浮空的、倒地的; 持续伤害不受这几条限制
	dummy.ailments.clear()
	dummy._on_ailments_changed()
	var stun_def := AilmentDB.ailment("stun")
	var burn_def := AilmentDB.ailment("burn")
	_check(dummy.start_attack(AttackDef.make({"duration": 1.0, "super_armor": true})) and dummy.has_super_armor() and not dummy.can_take_ailment(stun_def) and dummy.can_take_ailment(burn_def)
		and not dummy.apply_ailment(stun, player) and dummy.apply_ailment(burn, player) and dummy.state == Entity.State.ATTACK,
		"CONTROL: a target in super armor (while swinging an armored move) can't be controlled - it takes damage over time all the same, and its swing goes on")
	dummy.cancel_attack()
	dummy._enter_state(Entity.State.IDLE)
	dummy.ailments.clear()
	dummy.height = 50.0
	_check(not dummy.can_take_ailment(stun_def) and not dummy.apply_ailment(stun, player) and dummy.apply_ailment(burn, player) and dummy.ailments.size() == 1, "CONTROL: an airborne target can't be controlled either")
	dummy.height = 0.0
	dummy.ailments.clear()
	dummy._enter_state(Entity.State.DOWN)
	_check(not dummy.can_take_ailment(stun_def) and not dummy.apply_ailment(stun, player), "CONTROL: ...nor one lying on the ground")
	dummy.reset(dummy.global_position)
	var boss := _spawn_monster(main, "ogre_boss", Vector2(700.0, 600.0))
	_check(boss.has_super_armor() and not boss.can_take_ailment(stun_def) and boss.can_take_ailment(burn_def) and not boss.try_ailment(stun, player) and boss.ailments.is_empty()
		and boss.apply_ailment(burn, player) and boss.ailments.has("burn") and boss.ailment_resist == 0.0,
		"CONTROL: a monster armored for good (the Ogre Boss) shakes controls off but still burns")

	# ---- 免疫(怪物表): 掷几率之前就不掷, 持续伤害也一样
	var warlord := _spawn_monster(main, "ogre_warlord", Vector2(900.0, 600.0))
	var immune: bool = (warlord.ailment_resist == 50.0 and warlord.is_immune_to("freeze") and warlord.is_immune_to("stun") and warlord.is_immune_to("burn") and not warlord.is_immune_to("poison")
		and not warlord.try_ailment(burn, player) and not player.is_immune_to("burn"))
	warlord.ailment_resist = 200.0
	immune = immune and not warlord.try_ailment(poison, player) and warlord.ailments.is_empty()
	warlord.ailment_resist = 0.0
	immune = immune and warlord.try_ailment(poison, player) and warlord.ailments.has("poison") and not warlord.try_ailment(burn, player) and warlord.ailments.size() == 1
	_check(immune, "AILMENT CHANCE: a monster's immunity in the table blocks that kind outright whatever the resistance (Ogre Warlord: never Burn); Poison goes on once the resistance is gone")

	# ---- 上上去的这一下手里的攻击作废; 受击硬直里的照旧走完硬直再被控住
	dummy.ailments.clear()
	_check(dummy.start_attack(AttackDef.make({"duration": 1.0})) and dummy.state == Entity.State.ATTACK and dummy.apply_ailment(stun, player) and dummy.state == Entity.State.IDLE
		and dummy.attack_def == null and _strikes_of(dummy).is_empty() and dummy.is_stunned(), "CONTROL: a control landing on a monster mid-swing cancels the swing")
	dummy.ailments.clear()
	dummy._on_ailments_changed()
	player.ailments.clear()
	player._on_ailments_changed()
	player.hp = player.max_hp
	player.take_hit(dummy, Hitbox.new(dummy, AttackDef.make({"damage": 1, "knockback": 0.0, "hitstop": 0.0, "stun": 0.5})))
	_check(player.state == Entity.State.HURT and player.apply_ailment(stun, dummy) and player.is_stunned() and player.state == Entity.State.HURT,
		"CONTROL: a control can land on a target in hit stun - the stun plays out first, the control's clock is already running")
	await _until(func() -> bool: return player.state == Entity.State.IDLE, 60)
	_check(player.is_stunned() and not player.is_frozen() and player.anim.is_playing() and float(player.ailments["stun"]["left"]) < 1.6, "CONTROL: ...and once the hit stun is over the target is held (a Stun is not a Freeze: its animation keeps playing)")

	# ---- 被挑飞 / 击倒: 控制解了(倒地顶替了控制), 持续伤害留着
	player.ailments.clear()
	player._on_ailments_changed()
	player.hp = player.max_hp
	player.apply_ailment(stun, dummy)
	player.apply_ailment(burn, dummy)
	player.take_hit(dummy, Hitbox.new(dummy, AttackDef.make({"damage": 1, "knockback": 0.0, "hitstop": 0.0, "stun": 0.3, "launch": 400.0})))
	_check(player.is_airborne() and player.ailments.size() == 1 and player.ailments.has("burn") and not player.is_stunned(), "CONTROL: getting launched shakes a control off (the knockdown takes over); damage over time stays on")
	await _until(func() -> bool: return player.state == Entity.State.IDLE, 240)
	player.apply_ailment(root, dummy)
	player.take_hit(dummy, Hitbox.new(dummy, AttackDef.make({"damage": 1, "knockback": 0.0, "hitstop": 0.0, "stun": 0.3, "down": 1.0})))
	_check(player.state == Entity.State.DOWN and not player.is_rooted() and player.ailments.size() == 1 and player.ailments.has("burn"), "CONTROL: so does a knockdown")
	await _until(func() -> bool: return player.state == Entity.State.IDLE, 240)

	# ---- 重生 / 死了: 身上的清掉
	player.apply_ailment(stun, dummy)
	player.reset(player.global_position)
	_check(player.ailments.is_empty() and not player.is_stunned() and not player._stars.visible and is_equal_approx(float(player._flash_mat.get_shader_parameter("ailment_mix")), 0.0),
		"AILMENT: respawning clears every ailment - control, tint and stars")
	dummy.apply_ailment(stun, player)
	dummy.apply_ailment(burn, player)
	dummy.die()
	_check(dummy.ailments.is_empty() and not dummy.is_stunned() and not dummy.apply_ailment(burn, player) and not dummy.try_ailment(burn, player), "AILMENT: a dead target loses its ailments and takes none")

	# ---- 结算里: 打中了才掷, 没打中(被回避)不上, 这一下把目标打死的不上, 起身无敌的不上
	await _clear_field(main)
	var slime := _spawn_monster(main, "slime", Vector2(440.0, lane))
	slime.max_hp = 5000
	slime.hp = 5000
	var applied: Array = []
	battle.ailment_applied.connect(func(target: Entity, kind: String, source: Entity) -> void: applied.append([target, kind, source]))
	var tagged := AttackDef.make({"damage": 10, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 120.0, 80.0), "ailment": burn})
	var boxes: Array[Hitbox] = [Hitbox.new(player, tagged)]
	battle._resolve(boxes, player.arena, true)
	_check(slime.hp == 4989 and slime.ailments.has("burn") and int(slime.ailments["burn"]["per_tick"]) == 5 and applied == [[slime, "burn", player]],
		"AILMENT IN BATTLE: a landed hit with an ailment on it applies the ailment (a 100% one) and announces it - Burn from the starter gear: 10% of 100 magic attack against 28 defense is 5 a tick")
	var missed: Array = []
	battle.hit_missed.connect(func(_a: Entity, target: Entity, _h: Hitbox) -> void: missed.append(target))
	slime.evasion = 1000.0
	slime.ailments.clear()
	var hp_before := slime.hp
	var swing: Array[Hitbox] = [Hitbox.new(player, tagged)]
	battle._resolve(swing, player.arena, true)
	_check(slime.hp == hp_before and slime.ailments.is_empty() and missed == [slime] and applied.size() == 1, "AILMENT IN BATTLE: a hit that was dodged applies nothing")
	slime.evasion = 0.0
	slime.hp = 5
	var kill: Array[Hitbox] = [Hitbox.new(player, tagged)]
	battle._resolve(kill, player.arena, true)
	_check(slime.is_dead() and slime.ailments.is_empty() and applied.size() == 1, "AILMENT IN BATTLE: a hit that kills outright applies nothing - the target is already dead")
	var rising := _spawn_monster(main, "slime", Vector2(440.0, lane))
	rising.max_hp = 5000
	rising.hp = 5000
	rising._enter_state(Entity.State.GET_UP)
	var safe: Array[Hitbox] = [Hitbox.new(player, tagged)]
	battle._resolve(safe, player.arena, true)
	_check(rising.ailments.is_empty() and rising.hp == 5000 and applied.size() == 1, "AILMENT IN BATTLE: an invincible target (getting up) is skipped like a dead one")
	rising._enter_state(Entity.State.IDLE)
	rising.ailment_resist = 200.0
	var proof2: Array[Hitbox] = [Hitbox.new(player, tagged)]
	battle._resolve(proof2, player.arena, true)
	_check(rising.hp == 4989 and rising.ailments.is_empty() and applied.size() == 1, "AILMENT IN BATTLE: a landed hit on a target with 200 ailment resistance does not apply the ailment")
	var ward := _spawn_monster(main, "ogre_warlord", Vector2(470.0, lane))
	ward.hp = 5000
	ward.max_hp = 5000
	ward.ailment_resist = 0.0
	var burning: Array[Hitbox] = [Hitbox.new(player, AttackDef.make({"damage": 10, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 200.0, 220.0), "ailment": burn}))]
	var hp_ward := ward.hp
	battle._resolve(burning, player.arena, true)
	_check(ward.hp < hp_ward and ward.ailments.is_empty() and applied.size() == 1, "AILMENT IN BATTLE: ...nor does one on a monster that is immune to that kind, however high the chance")

	# ---- 怪物表里的招给人物上: 余烬史莱姆(火, 普攻灼烧 / 烈焰冲撞眩晕)、霜冻史莱姆(冰冻弹冰冻 / 寒冰束缚束缚)
	player.ailments.clear()
	player._on_ailments_changed()
	var ember := _spawn_monster(main, "ember_slime", Vector2(380.0, lane))
	ember.facing = 1
	var from_monster: Array[Hitbox] = [Hitbox.new(ember, ember.attack)]
	battle._resolve(from_monster, ember.arena, true)
	_check(player.ailments.has("burn") and int(player.ailments["burn"]["per_tick"]) == 2 and applied.size() == 2 and applied[1] == [player, "burn", ember] and player.hp < player.max_hp,
		"AILMENT IN BATTLE: an Ember Slime's attack burns the player - 4% of its attack a second against 28 defense is 2 a tick")
	player.knockback = Vector2.ZERO
	player.ailments.clear()
	player._on_ailments_changed()
	player.hp = player.max_hp
	player.global_position = _at(main, Vector2(400.0, lane))
	var bump: Array[Hitbox] = [Hitbox.new(ember, ember.skills[1])]
	battle._resolve(bump, ember.arena, true)
	_check(player.is_stunned() and is_equal_approx(float(player.ailments["stun"]["left"]), 1.2) and applied.size() == 3, "AILMENT IN BATTLE: its Blazing Bump stuns the player for 1.2 s")
	player.knockback = Vector2.ZERO
	player.ailments.clear()
	player._on_ailments_changed()
	player.hp = player.max_hp
	player.global_position = _at(main, Vector2(400.0, lane))
	var frost := _spawn_monster(main, "frost_slime", Vector2(380.0, lane))
	frost.facing = 1
	var bolt: Array[Hitbox] = [Hitbox.new(frost, frost.skills[0])]
	battle._resolve(bolt, frost.arena, true)
	_check(player.is_frozen() and player.ailments.has("freeze"), "AILMENT IN BATTLE: a Frost Slime's Freezing Bolt freezes the player")
	player.knockback = Vector2.ZERO
	player.ailments.clear()
	player._on_ailments_changed()
	player.global_position = _at(main, Vector2(400.0, lane))
	var bind: Array[Hitbox] = [Hitbox.new(frost, frost.skills[1])]
	battle._resolve(bind, frost.arena, true)
	_check(player.is_rooted() and not player.is_stunned() and player.ailments.has("root") and applied.size() == 5, "AILMENT IN BATTLE: its Ice Bind roots the player")

	# ---- 持续伤害把怪打死: 经验照给、特殊能力条涨 kill; 听到信号时目标已经是死的
	await _clear_field(main)
	player.reset(player.global_position)
	var weak := _spawn_monster(main, "slime", Vector2(700.0, lane))
	weak.max_hp = 5
	weak.hp = 5
	var tank := _spawn_monster(main, "slime", Vector2(760.0, lane))
	tank.max_hp = 5000
	tank.hp = 5000
	var box := [weak]
	var exp0 := player.exp
	var gauge0 := player.special
	ticks.clear()
	tank.apply_ailment(burn, player)
	weak.apply_ailment(burn, player)
	var died := await _until(func() -> bool: return (box[0] as Monster).is_dead(), 60)
	_check(died and (box[0] as Monster).ailments.is_empty() and ticks.size() == 2 and bool(ticks[0][2]) and not bool(ticks[1][2]) and tank.hp == 4995
		and player.exp == exp0 + CharacterDB.monster_exp(5, 1, 1) and is_equal_approx(player.special, gauge0 + float(CharacterDB.special().gain["kill"])),
		"AILMENT KILL: a monster burned to death counts as the player's kill - the exp is given, the special gauge gets its kill share (once: the same tick on a monster it did not kill gives nothing), and the tick is announced after the death (listeners see it dead)  [exp +%d, gauge %s -> %s]" % [player.exp - exp0, str(gauge0), str(player.special)])
	# 读档也清掉(和增益 / 冷却一样不存)
	player.apply_ailment(stun, tank)
	player.apply_save(player.to_save())
	_check(player.ailments.is_empty() and not player.is_stunned(), "AILMENT: loading a save clears what is on the player (ailments are not saved)")
	await _drop(main)

# ---------------------------------------------------------------- 异常状态 / 属性在界面上
## 怪物头顶的状态图标和名字、人物状态条上的图标、中招 / 掉血的飘字、状态面板里的姿势、技能提示框里的属性和异常状态两行、人物窗口里的属强 / 属抗 / 异常抗性; 换语言
func _test_ailments_ui() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var hud: CanvasLayer = main.get_node("HUD")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var ui: CanvasLayer = main.get_node("CharacterUI")
	var inv := player.inventory
	_pacify(main)
	await _mouse_move(Vector2(-200.0, -200.0))
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var dummy := _spawn_monster(main, "slime", Vector2(700.0, lane))
	dummy.max_hp = 5000
	dummy.hp = 5000
	await _step(2)
	_check(not dummy.tag.visible, "AILMENT UI: setup - an ordinary monster that was never hit shows nothing above its head")
	dummy.apply_ailment({"kind": "burn", "chance": 100.0, "time": 10.0, "damage": 10.0}, player)
	await _step(2)
	_check(dummy.tag.visible and dummy.tag.status_text() == "Burn 10", "AILMENT UI: a monster carrying an ailment shows its tag even though it was never hit - names and seconds sit under the status icons")
	dummy.apply_debuff({"name": "Hexed", "time": 4.0, "stats": {"move_speed": -30.0}}, player)
	await _step(2)
	_check(dummy.tag.status_text() == "Burn 10  ·  Hexed 4", "AILMENT UI: debuffs are listed after the ailments")
	dummy._tick_debuffs(5.0)
	dummy._tick_ailments(11.0)
	await _step(2)
	_check(not dummy.tag.visible and dummy.tag.status_text() == "", "AILMENT UI: when everything has run out, the tag of an ordinary monster is gone again")

	# 飘字: 中招飘名字(这一种异常的颜色), 持续伤害的每一跳飘一个小一点的数字
	var tagged := AttackDef.make({"damage": 10, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 400.0, 80.0), "ailment": {"kind": "burn", "chance": 100.0, "time": 1.0, "damage": 10.0}})
	var boxes: Array[Hitbox] = [Hitbox.new(player, tagged)]
	battle._resolve(boxes, player.arena, true)
	await _step(1)
	var name_text := _floating_node(main, "Burn")
	_check(name_text != null and name_text.color == AilmentDB.ailment("burn").color and name_text.font_size == 15, "AILMENT UI: an ailment landing on a monster floats its name above it, in the ailment's color")
	await _until(func() -> bool: return _floating(main, "-5"), 40)
	var tick_text := _floating_node(main, "-5")
	_check(tick_text != null and tick_text.color == AilmentDB.ailment("burn").color and tick_text.font_size == 14, "AILMENT UI: every damage-over-time tick floats a smaller number in the same color")

	# 人物中了控制: 名字字更大, 状态面板写出来, 状态条上列出
	var ember := _spawn_monster(main, "ember_slime", Vector2(380.0, lane))
	ember.facing = 1
	var bump: Array[Hitbox] = [Hitbox.new(ember, ember.skills[1])]
	battle._resolve(bump, ember.arena, true)
	await _step(2)
	var shout := _floating_node(main, "Stun")
	_check(shout != null and shout.font_size == 20 and shout.color == AilmentDB.ailment("stun").color and hud._stance() == "(stunned)"
		and skills_ui._buff_strip.statuses.size() == 1 and str(skills_ui._buff_strip.statuses[0]["name"]) == "Stun",
		"AILMENT UI: a control landing on the player floats its name in big letters; the status panel and the player's status strip show it")

	# 换语言: 画出来的字跟着换
	player.ailments.clear()
	player._on_ailments_changed()
	player.apply_ailment({"kind": "stun", "chance": 100.0, "time": 30.0}, ember)
	dummy.apply_ailment({"kind": "burn", "chance": 100.0, "time": 10.0, "damage": 10.0}, player)
	await _press("switch_language")
	await _step(2)
	_check(I18n.current() == "zh_CN" and hud._stance() == "(眩晕)" and dummy.tag.status_text() == "灼烧 10", "AILMENT UI: after F2 the status panel and the names above a monster are in Chinese")
	await _press("switch_language")
	await _step(2)
	_check(I18n.current() == "en" and hud._stance() == "(stunned)" and dummy.tag.status_text() == "Burn 10", "AILMENT UI: ...and back in English")
	player.ailments.clear()
	player._on_ailments_changed()

	# 技能提示框: 属性一行, 异常状态一行
	player.level = 30
	var book := player.skills
	book.add_sp(1000)
	for i in 10:
		book.learn("flame_slash", 30)
		book.learn("frost_sting", 30)
		book.learn("rising_slash", 30)
	book.set_slot(0, "flame_slash")
	book.set_slot(1, "frost_sting")
	book.set_slot(2, "rising_slash")
	await _step(2)
	var center := func(i: int) -> Vector2:
		return skills_ui.bar_slot(i).get_global_rect().get_center()
	await _mouse_move(center.call(0))
	var rows := _tooltip_rows(skills_ui)
	_check(rows.get("Element") == "Fire" and rows.get("Damage") == "150%" and rows.get("Burn") == "50%  ·  5.7 s  ·  15% / s",
		"AILMENT UI: the tooltip of an elemental skill names its element and its ailment - chance, time and damage per second (here at the top rank)  %s" % str(rows.get("Burn")))
	await _mouse_move(center.call(1))
	rows = _tooltip_rows(skills_ui)
	_check(rows.get("Element") == "Ice" and rows.get("Freeze") == "67%  ·  3.3 s", "AILMENT UI: ...at the top rank without the brackets")
	await _mouse_move(center.call(2))
	rows = _tooltip_rows(skills_ui)
	_check(not rows.has("Element") and not rows.has("Burn") and not rows.has("Freeze"), "AILMENT UI: an ordinary skill has neither row")
	await _mouse_move(Vector2(-200.0, -200.0))

	# 人物窗口: 属强 / 属抗两列 + 异常抗性一行
	await _press("toggle_character")
	await _step(4)
	var win: Rect2 = ui._window.get_global_rect()
	var table: Rect2 = ui._table.get_global_rect()
	var block: Rect2 = ui._elements.get_global_rect()
	_check(ui.is_open() and win.encloses(block) and block.position.y >= table.end.y and is_equal_approx(block.size.y, 75.0) and is_equal_approx(win.end.y, 720.0 - UiKit.WINDOW_BOTTOM)
		and win.position.y > 0.0 and is_equal_approx(win.position.x, 372.0),
		"CHARACTER UI: under the stat table the window carries the element block - a header row and one row per Fire / Ice / Light / Dark, inside the window  [window top y = %.0f, block %s]" % [win.position.y, str(block)])
	_check(ui._rows["el_fire"]["value"] == "0" and ui._rows["el_fire"]["bonus"] == "" and ui._rows["res_ice"]["value"] == "0" and ui._rows["res_ice"]["bonus"] == ""
		and ui._rows["ailment_resist"]["value"] == "0" and ui._rows["ailment_resist"]["bonus"] == "",
		"CHARACTER UI: without gear every Strengthening / Resistance is 0 with nothing in brackets")
	player.level = 26
	var wear := func(id: String) -> void:
		inv.add(ItemDB.item(id))
		inv.equip_from(_ref_of(inv, id))
	wear.call("ember_blade")
	wear.call("star_sapphire")
	wear.call("relic_band")
	await _step(2)
	_check(ui._rows["el_fire"]["value"] == "10" and ui._rows["el_fire"]["bonus"] == "(+10)" and ui._rows["el_fire"]["color"] == UiKit.GOOD and ui._rows["el_ice"]["value"] == "12"
		and ui._rows["res_fire"]["value"] == "10" and ui._rows["res_fire"]["bonus"] == "(+10)" and ui._rows["res_light"]["value"] == "0" and ui._rows["res_light"]["bonus"] == ""
		and ui._rows["ailment_resist"]["value"] == "20" and ui._rows["ailment_resist"]["bonus"] == "(+20)",
		"CHARACTER UI: gear's Strengthening, Resistance and ailment resistance show as totals with the bonus in green brackets")
	player.apply_debuff({"name": "Test Chill", "time": 30.0, "stats": {"res_ice": -15.0, "ailment_resist": -5.0}}, dummy)
	await _step(2)
	_check(ui._rows["res_ice"]["value"] == "-15" and ui._rows["res_ice"]["bonus"] == "(-15)" and ui._rows["res_ice"]["color"] == UiKit.BAD
		and ui._rows["ailment_resist"]["value"] == "15" and ui._rows["ailment_resist"]["bonus"] == "(+15)" and ui._rows["ailment_resist"]["color"] == UiKit.GOOD,
		"CHARACTER UI: the brackets hold the whole bonus, debuffs included - a net loss is red (Ice Resistance -15), 20 from gear less 5 is still a green +15  [%s %s]" % [ui._rows["res_ice"], ui._rows["ailment_resist"]])
	player._tick_debuffs(31.0)
	await _step(2)
	_check(ui._rows["res_ice"]["value"] == "0" and ui._rows["res_ice"]["bonus"] == "" and ui._rows["ailment_resist"]["value"] == "20", "CHARACTER UI: the rows follow the player live (debuff over)")
	await _drop(main)

# ---------------------------------------------------------------- 布局生成(纯数据)
func _test_layout() -> void:
	var connected := true
	var count_ok := true
	var cells_ok := true
	var shapes_ok := true
	var ends_ok := true
	var boss_ok := true
	var kinds_ok := true
	var doors_ok := true
	var no_fallback := true
	var edges_ok := true
	var deepest_ok := true
	var ties := 0
	var dir_seen := {}
	var total := 0
	var elites := 2
	var events := 2
	for seed_value in range(1, 301):
		for spec in [[9, Vector2i(8, 6)], [16, Vector2i(10, 8)], [25, Vector2i(14, 10)]]:
			var L := DungeonLayout.generate(spec[0], spec[1], seed_value, elites, events)
			total += 1
			if not L.is_fully_connected():
				connected = false
			if L.room_count() != spec[0]:
				count_ok = false
			if L.fell_back:
				no_fallback = false
			var seen := {}
			var units := 0
			var n_elite := 0
			var n_event := 0
			for c in L.cells:
				if seen.has(c) or not L.in_grid(c):
					cells_ok = false
				seen[c] = true
				var r := L.room(c)
				units += r.units()
				# 都是矩形(这里只能是矩形), 1 ~ 9 个单元, 每边最多 3 个, 整个落在网格里
				if r.cell != c or r.units() < 1 or r.units() > 9 or r.size.x > 3 or r.size.y > 3 or r.size.x < 1 or r.size.y < 1:
					shapes_ok = false
				if not L.in_grid(r.rect().position) or not L.in_grid(r.rect().end - Vector2i.ONE):
					shapes_ok = false
				if r.kind == RoomDef.Kind.ELITE:
					n_elite += 1
				if r.kind == RoomDef.Kind.EVENT:
					n_event += 1
					if r.size != Vector2i.ONE:
						shapes_ok = false
				if L.room_at(c) != r or L.has_room(c) != true:
					cells_ok = false
				# 每一扇门对面都有回程的门, 开在同一段公共边的正中间、两边的地面都够得着
				for door in L.doors_from(c):
					var back: DungeonLayout.Door = null
					for other in L.doors_from(door.to):
						if other.dir == DungeonLayout.opposite(door.dir) and other.to == c and is_equal_approx(other.at, door.at):
							back = other
					if back == null or not _door_on_ground(L, door):
						doors_ok = false
			# 单元不重叠: 各个房间的单元数加起来 = 占掉的单元数
			if units != L.unit_count():
				cells_ok = false
			# 起点房和 Boss 房都是尽头: 各只有一扇门; Boss 房固定 3 x 2
			if L.start_cell == L.boss_cell or L.neighbor_count(L.start_cell) != 1 or L.neighbor_count(L.boss_cell) != 1:
				ends_ok = false
			# (实现坏了的时候起点房 / Boss 房可能不在布局里: 先判空, 要的是一项红不是脚本错误)
			var boss := L.room(L.boss_cell)
			var start_room := L.room(L.start_cell)
			if boss == null or start_room == null:
				boss_ok = false
			elif boss.size != DungeonLayout.BOSS_SIZE or boss.kind != RoomDef.Kind.BOSS or start_room.kind != RoomDef.Kind.START:
				boss_ok = false
			# 精英房 / 奇遇房的个数: 要多少有多少(房间够多), 奇遇房都是一格
			if n_elite != elites or n_event != events:
				kinds_ok = false
			# Boss 房比别的每一间都深(旁边的分支再深也深不过它)。它的邻居(最后一个名额的房间)和别的房间并列是可以的:
			# Boss 房比它再深一步。这样的地城很常见, 挑最后一个名额的时候别把并列的也否了
			# (实现坏了的时候可能有房间连不上: distances_from 里没有它, 先判有再取, 要的是一项红不是脚本错误)
			var depth: Dictionary = L.distances_from(L.start_cell)
			var near_boss: Array[Vector2i] = L.neighbors(L.boss_cell)
			if not depth.has(L.boss_cell) or near_boss.size() != 1:
				deepest_ok = false
			else:
				var last: Vector2i = near_boss[0]
				var others := 0
				for c in L.cells:
					if c == L.boss_cell:
						continue
					if not depth.has(c) or int(depth[c]) >= int(depth[L.boss_cell]):
						deepest_ok = false
					if c != last:
						others = maxi(others, int(depth.get(c, 0)))
				if int(depth[last]) == others:
					ties += 1
			# 起点房贴着网格的一条边, Boss 房贴着对面那条边
			var s := L.start_cell
			var b := boss.rect() if boss != null else Rect2i()
			var on_top := s.y == 0
			var on_bottom := s.y == L.grid_size.y - 1
			var on_left := s.x == 0
			var on_right := s.x == L.grid_size.x - 1
			var across := (on_top and b.end.y == L.grid_size.y) or (on_bottom and b.position.y == 0) \
				or (on_left and b.end.x == L.grid_size.x) or (on_right and b.position.x == 0)
			if not across:
				edges_ok = false
			# (实现坏了的时候起点房可能没有门: 先判空, 要的是一项红不是脚本错误)
			var out: Array[DungeonLayout.Door] = L.doors_from(L.start_cell)
			if not out.is_empty():
				dir_seen[out[0].dir] = true
	_check(connected, "LAYOUT: %d random layouts (9 / 16 / 25 rooms) are all connected - every room reachable from the start" % total)
	_check(count_ok and no_fallback, "LAYOUT: the requested room count is produced when the grid has room for it (no fallback to free growth)")
	_check(cells_ok, "LAYOUT: no duplicate ids, every room inside the grid, no two rooms share a unit")
	_check(shapes_ok, "LAYOUT: every room is a rectangle of 1 ~ 9 units with sides of at most 3; event rooms are 1 x 1")
	_check(ends_ok and boss_ok, "LAYOUT: the start room and the boss room are both dead ends (one door each); the boss room is 3 x 2")
	_check(kinds_ok, "LAYOUT: as many elite / event rooms as requested are marked")
	_check(doors_ok, "LAYOUT: every door has its counterpart on the other side, at the same spot, over both rooms' ground")
	_check(edges_ok, "LAYOUT: the start room sits on one edge of the grid and the boss room on the opposite edge")
	_check(deepest_ok, "LAYOUT: the boss room is deeper than every other room in every layout (side branches never run past it)")
	_check(dir_seen.size() == 4, "LAYOUT: random layouts leave the start room in all four directions (%d seen)" % dir_seen.size())
	_check(ties >= 200, "LAYOUT: the boss room's neighbour may tie in depth with another room (the boss is one step deeper still) - such layouts are common, so the last slot only has to be no shallower than the deepest room  [%d of %d tie]" % [ties, total])
	_test_layout_search()
	# 超出的个数有多少放多少: 5 个房间的地城(起点 / Boss 之外只有 3 个普通房)放不下 3 + 3
	var few := DungeonLayout.generate(5, Vector2i(7, 6), 9, 3, 3)
	var few_kinds := 0
	for c in few.cells:
		if few.room(c).kind == RoomDef.Kind.ELITE or few.room(c).kind == RoomDef.Kind.EVENT:
			few_kinds += 1
	_check(few.room_count() == 5 and few_kinds == 3, "LAYOUT: a 5-room dungeon has room for only three elite / event rooms when six are asked for (%d)" % few_kinds)
	# 确定性
	var a := DungeonLayout.generate(9, Vector2i(8, 6), 42, 1, 1)
	var b := DungeonLayout.generate(9, Vector2i(8, 6), 42, 1, 1)
	_check(a.to_ascii() == b.to_ascii() and a.start_cell == b.start_cell and a.boss_cell == b.boss_cell, "LAYOUT: the same seed reproduces the same layout")
	_check(DungeonLayout.generate(9, Vector2i(8, 6), 42).to_ascii() != DungeonLayout.generate(9, Vector2i(8, 6), 43).to_ascii(), "LAYOUT: different seeds give different layouts")
	# 网格太小: 放不下就提前停下, 仍然连通(不走留位置的长法, fell_back)
	var small := DungeonLayout.generate(9, Vector2i(2, 2), 5)
	_check(small.room_count() < 9 and small.is_fully_connected() and small.fell_back, "LAYOUT: a grid too small for the room count stops when full (%d rooms) and stays connected" % small.room_count())
	var two := DungeonLayout.generate(2, Vector2i(6, 4), 5)
	_check(two.room_count() == 2 and not two.fell_back and two.neighbors(two.start_cell).has(two.boss_cell) and two.room(two.boss_cell).size == DungeonLayout.BOSS_SIZE, "LAYOUT: a 2-room dungeon is the start room next to a 3 x 2 boss room")
	# 单房间: 既是起点也是 Boss 房(3 x 2), 没有门
	var one := DungeonLayout.generate(1, Vector2i(5, 5), 3)
	_check(one.room_count() == 1 and one.start_cell == one.boss_cell and one.room(one.boss_cell).kind == RoomDef.Kind.BOSS and one.room(one.boss_cell).size == DungeonLayout.BOSS_SIZE and one.neighbors(one.start_cell).is_empty(), "LAYOUT: a single-room dungeon is a 3 x 2 boss room with no doors")
	# 手工布局(一格一个房间)
	var hand := DungeonLayout.from_cells([Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)], Vector2i(0, 0), Vector2i(1, 1))
	_check(hand.is_fully_connected() and hand.neighbors(Vector2i(1, 0)).size() == 2 and hand.has_door(Vector2i(0, 0), DungeonLayout.Dir.RIGHT) and not hand.has_door(Vector2i(0, 0), DungeonLayout.Dir.LEFT), "LAYOUT: from_cells builds a hand-made layout with doors by adjacency")
	_check(not DungeonLayout.from_cells([Vector2i(0, 0), Vector2i(2, 0)], Vector2i(0, 0), Vector2i(2, 0)).is_fully_connected(), "LAYOUT: a disconnected hand-made layout is reported as not connected")
	var dist: Dictionary = hand.distances_from(Vector2i(0, 0))
	_check(dist[Vector2i(1, 0)] == 1 and dist[Vector2i(1, 1)] == 2 and dist.size() == 3, "LAYOUT: distances follow the doors")
	# 手工摆不同大小的房间(_patch_layout):
	#   SSS 1
	#   .2BB
	var big := _patch_layout()
	var pa := big.room(Vector2i(0, 0))
	_check(pa.size == Vector2i(3, 1) and pa.units() == 3 and pa.marker() == "S" and pa.kind_name() == "START" and big.room_at(Vector2i(2, 0)) == pa and big.room_at(Vector2i(1, 2)) == null, "LAYOUT: from_rooms keeps each room's size; room_at finds the room from any of its units")
	_check(big.unit_count() == 7 and big.room_count() == 4 and big.bounds() == Rect2i(0, 0, 4, 2) and big.to_ascii() == "SSS1\n.2BB", "LAYOUT: unit_count / room_count / bounds / to_ascii for rooms of different sizes  [%s]" % big.to_ascii().replace("\n", " / "))
	# 一条边上好几扇门: A 的下边一扇通 B(x = 1.5)、一扇通 D(x = 3); 门开在地面上: 左右门在 y = 464
	_check(big.door_count(Vector2i(0, 0), DungeonLayout.Dir.DOWN) == 2 and big.door_count(Vector2i(2, 1), DungeonLayout.Dir.UP) == 2 and big.neighbor_count(Vector2i(0, 0)) == 3, "LAYOUT: one side of a room can carry several doors, one per shared edge segment")
	_check(big.door_through(Vector2i(0, 0), DungeonLayout.Dir.DOWN, 1.6) != null and big.door_through(Vector2i(0, 0), DungeonLayout.Dir.DOWN, 1.6).to == Vector2i(1, 1) and big.door_through(Vector2i(0, 0), DungeonLayout.Dir.DOWN, 3.2).to == Vector2i(2, 1) and big.door_through(Vector2i(0, 0), DungeonLayout.Dir.UP, 0.5) == null, "LAYOUT: door_through picks the door on that side nearest to a position")
	var right: DungeonLayout.Door = big.door_through(Vector2i(0, 0), DungeonLayout.Dir.RIGHT, 0.5)
	var side: DungeonLayout.Door = big.door_through(Vector2i(1, 1), DungeonLayout.Dir.RIGHT, 1.5)
	_check(is_equal_approx(right.at, 464.0 / 720.0) and is_equal_approx(side.at, 1.0 + 464.0 / 720.0), "LAYOUT: doors on the left / right sides sit at the ground's middle (y = 464 within a unit row)  [%.4f / %.4f]" % [right.at, side.at])
	_check(big.is_fully_connected() and big.depth_of(Vector2i(3, 0)) > big.depth_of(Vector2i(0, 0)), "LAYOUT: distances and depth work through doors between rooms of different sizes")
	print("seed 42:\n", DungeonLayout.generate(9, Vector2i(8, 6), 42, 1, 1).to_ascii())

## 生成的布局是不是一个"正常"的地城(没兜底的时候每次都得是): 房间数够、连通、起点房和 Boss 房各只有一扇门、
## Boss 房是网格放得下的形状、Boss 房比别的每一间都深、奇遇房都是一格、精英房 / 奇遇房有多少放多少
func _layout_is_sound(L: DungeonLayout, want: int, elites: int, events: int) -> bool:
	# 起点房和 Boss 房之外的房间里放奇遇房, 剩下的普通房里放精英房: 个数不够就有多少放多少
	var want_events := mini(events, want - 2)
	var want_elites := mini(elites, want - 2 - want_events)
	if L.room_count() != want or not L.is_fully_connected():
		return false
	if L.neighbor_count(L.start_cell) != 1 or L.neighbor_count(L.boss_cell) != 1:
		return false
	if L.room(L.boss_cell).size != DungeonLayout._boss_shape_in(L.grid_size) or L.room(L.boss_cell).kind != RoomDef.Kind.BOSS:
		return false
	if L.room(L.start_cell).kind != RoomDef.Kind.START:
		return false
	var depth: Dictionary = L.distances_from(L.start_cell)
	var n_elite := 0
	var n_event := 0
	for c in L.cells:
		if c != L.boss_cell and int(depth[c]) >= int(depth[L.boss_cell]):
			return false
		match L.room(c).kind:
			RoomDef.Kind.ELITE:
				n_elite += 1
			RoomDef.Kind.EVENT:
				n_event += 1
				if L.room(c).size != Vector2i.ONE:
					return false
	return n_elite == want_elites and n_event == want_events

## 一批生成的布局: 兜底的有几个、不正常的有几个(没兜底的逐个按 _layout_is_sound 查)、最慢的一个用了几毫秒
func _audit_layouts(rooms: int, grid: Vector2i, elites: int, events: int, seeds: int) -> Array:
	var fell := 0
	var bad: Array[int] = []
	var worst_ms := 0
	for seed_value in range(1, seeds + 1):
		var t := Time.get_ticks_usec()
		var L := DungeonLayout.generate(rooms, grid, seed_value, elites, events)
		worst_ms = maxi(worst_ms, (Time.get_ticks_usec() - t) / 1000)
		if L.fell_back:
			fell += 1
		elif not _layout_is_sound(L, rooms, elites, events):
			bad.append(seed_value)
	return [fell, bad, worst_ms]

## 小地城不再兜底(长不到就退一步重长; 对面那条边跨不到就试别处够得着的位置), Boss 房比别的每一间都深;
## 网格连地城都装不下的时候照旧兜底。纯数据, 不开场景
func _test_layout_search() -> void:
	# 2 ~ 9 个房间的地城在 5 x 5 ~ 8 x 6 的网格里, 带一个精英房和一个奇遇房(和测试数据一样): 40 个种子一个都不兜底,
	# 每个都是正常的地城。以前 8 x 6 里 3 个房间的地城有 16% 兜底、5 x 5 里 9 个房间的地城有一多半兜底
	var specs := [[5, 5], [6, 5], [7, 6], [8, 6]]
	var fell := 0
	var bad: Array[String] = []
	var worst := 0
	for rooms in range(2, 10):
		for g in specs:
			var a: Array = _audit_layouts(rooms, Vector2i(g[0], g[1]), 1, 1, 40)
			fell += a[0]
			worst = maxi(worst, a[2])
			if not (a[1] as Array).is_empty():
				bad.append("%dr %dx%d seeds %s" % [rooms, g[0], g[1], a[1]])
	_check(fell == 0 and bad.is_empty(), "LAYOUT SEARCH: dungeons of 2 ~ 9 rooms in 5 x 5 ~ 8 x 6 grids never fall back over 40 seeds each, and every one is sound (one door on each end, the boss room deepest)  [fell back %d, unsound %s, slowest %d ms]" % [fell, bad, worst])
	# 不带精英房 / 奇遇房(房间都是随机的大小): 5 个房间以内的一样一个都不兜底; 9 个房间的在 5 x 5 里偶尔还兜底(网格太挤), 但很少
	var few_fell := 0
	var few_bad := true
	for rooms in [2, 3, 4, 5, 7]:
		for g in specs:
			var a: Array = _audit_layouts(rooms, Vector2i(g[0], g[1]), 0, 0, 20)
			if rooms < 7:
				few_fell += a[0]
			few_bad = few_bad and (a[1] as Array).is_empty()
	var tight: Array = _audit_layouts(9, Vector2i(5, 5), 0, 0, 40)
	_check(few_fell == 0 and few_bad and tight[0] <= 3 and (tight[1] as Array).is_empty(), "LAYOUT SEARCH: without elite / event rooms small dungeons never fall back either; nine rooms in a 5 x 5 grid (nine big rooms in 25 units) still give way now and then but rarely  [nine rooms: %d of 40 fell back]" % tight[0])
	# 地城太小、跨不到对面那条边: 3 ~ 4 个房间的地城在 10 x 8 / 14 x 10 里以前必然兜底(中间的房间够不着对面那条边),
	# 现在把留给 Boss 房的位置挪到够得着的地方, 一样是正常的地城
	var tiny_fell := 0
	var tiny_bad: Array[String] = []
	for rooms in [3, 4]:
		for g in [[10, 8], [14, 10]]:
			for e in [0, 1]:
				var a: Array = _audit_layouts(rooms, Vector2i(g[0], g[1]), e, e, 12)
				tiny_fell += a[0]
				if not (a[1] as Array).is_empty():
					tiny_bad.append("%dr %dx%d e%d seeds %s" % [rooms, g[0], g[1], e, a[1]])
	_check(tiny_fell == 0 and tiny_bad.is_empty(), "LAYOUT SEARCH: 3 ~ 4 room dungeons in 10 x 8 / 14 x 10 grids are generated without falling back - the boss room is reserved somewhere the rooms can reach  [fell back %d, unsound %s]" % [tiny_fell, tiny_bad])
	# 随机挑的都是真的随机: 3 个房间的地城在 8 x 6 里 200 个种子有 60 多种不同的布局(留给 Boss 房的位置总挑第一个是 15 种、
	# 起点房总挑第一个是 6 种); 9 个房间的地城里普通房的大小 9 种都有, 挑到大的放不下才换小的, 所以 3 x 3 的反而比 1 x 1 的少
	# (总挑最大的: 3 x 3 占三成、1 x 1 占 3%)
	var seen := {}
	for seed_value in range(1, 201):
		var L := DungeonLayout.generate(3, Vector2i(8, 6), seed_value, 1, 1)
		seen["%s|S%s|B%s" % [L.to_ascii(), L.start_cell, L.boss_cell]] = true
	_check(seen.size() >= 40, "LAYOUT SEARCH: different seeds give different dungeons - three rooms in an 8 x 6 grid come in %d different layouts over 200 seeds" % seen.size())
	var sizes := {}
	for seed_value in range(1, 201):
		var L := DungeonLayout.generate(9, Vector2i(8, 6), seed_value, 1, 1)
		for c in L.cells:
			var r := L.room(c)
			if r.kind == RoomDef.Kind.NORMAL or r.kind == RoomDef.Kind.ELITE:
				sizes[r.size] = int(sizes.get(r.size, 0)) + 1
	_check(sizes.size() == DungeonLayout.SHAPES.size() and int(sizes[Vector2i(3, 3)]) < int(sizes[Vector2i.ONE]),
		"LAYOUT SEARCH: room shapes are picked at random and only shrink when they do not fit - all nine sizes show up, and 3 x 3 rooms are fewer than 1 x 1 ones  [3 x 3: %d, 1 x 1: %d of %d]" % [
		int(sizes.get(Vector2i(3, 3), 0)), int(sizes.get(Vector2i.ONE, 0)), sizes.values().reduce(func(a: int, b: int) -> int: return a + b, 0)])
	# 能长的地方按权重随机排次序(_order): 池子里一个单元重复几次就是权重几。a 重复 3 次、b 1 次: 每次各出现一次, 1000 次里 a 排在前面
	# 的占七成五左右(不打乱就是 100%)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var a := Vector2i(1, 1)
	var b := Vector2i(2, 2)
	var pool: Array[Vector2i] = [a, a, a, b]
	var first := 0
	var once_ok := true
	for i in 1000:
		var order := DungeonLayout._order(pool, rng)
		once_ok = once_ok and order.size() == 2 and order.has(a) and order.has(b)
		if not order.is_empty() and order[0] == a:
			first += 1
	_check(once_ok and first >= 650 and first <= 850, "LAYOUT SEARCH: _order shuffles the frontier by weight - each cell once, a cell repeated three times against one leads the order about three times in four  [%d of 1000]" % first)
	# 够得着的距离(_reach: 从挨着已有房间的一格出发, 剩下的名额最多够得着多远; x = 两个方向加起来的间隔, y = 沿一条轴的)。
	# 普通房间(最大 3 x 3)在链的中间一步最多让间隔缩短 5 个单元、沿一条轴 3 个; 轮到它接目标的时候只有 3 / 2(目标得贴着它
	# 的一整条边)。奇遇房(1 x 1): 中间 1 / 1, 接目标 0 / 0
	var reach_ok := DungeonLayout._reach({}, 0, 1) == Vector2i(3, 2) and DungeonLayout._reach({}, 0, 2) == Vector2i(8, 5) and DungeonLayout._reach({}, 0, 3) == Vector2i(13, 8) \
		and DungeonLayout._reach({}, 1, 2) == Vector2i(8, 5) and DungeonLayout._reach({ 1: true }, 0, 2) == Vector2i(5, 3) \
		and DungeonLayout._reach({ 0: true }, 0, 3) == Vector2i(9, 6) and DungeonLayout._reach({ 0: true, 1: true }, 0, 2) == Vector2i(1, 1)
	_check(reach_ok, "LAYOUT REACH: how far the remaining rooms can reach - a normal room closes 5 units of gap in the middle of the chain and 3 as the last one (2 along one axis), an event room 1 and none  [%s / %s / %s]" % [
		DungeonLayout._reach({}, 0, 1), DungeonLayout._reach({}, 0, 2), DungeonLayout._reach({ 0: true }, 0, 3)])
	# _in_reach 按它判: 从 (0, 0) 出发, 一间普通房间够得着斜着隔 (2, 1) 的目标, 够不着正对着隔 3 个的、也够不着斜着隔 (2, 2) 的
	# (两个方向加起来 4 个); 两间沿着一条轴最远 5 个, 斜着隔 (4, 2) 的够得着、隔 (6, 3) 的够不着。间隔在四个方向上都一样算
	var from := Vector2i.ZERO
	var one := Vector2i(3, 2)
	var two := Vector2i(8, 5)
	var corner := Rect2i(Vector2i.ZERO, Vector2i(3, 2))
	_check(DungeonLayout._in_reach(from, Rect2i(Vector2i(3, 2), Vector2i(3, 2)), one) and not DungeonLayout._in_reach(from, Rect2i(Vector2i(4, 0), Vector2i(3, 2)), one) \
		and not DungeonLayout._in_reach(from, Rect2i(Vector2i(4, 2), Vector2i(3, 2)), one) and not DungeonLayout._in_reach(from, Rect2i(Vector2i(3, 3), Vector2i(3, 2)), one) \
		and not DungeonLayout._in_reach(Vector2i(6, 0), corner, one) and not DungeonLayout._in_reach(Vector2i(0, 5), corner, one) and not DungeonLayout._in_reach(Vector2i(0, -4), corner, one) \
		and DungeonLayout._in_reach(Vector2i(5, 0), corner, one) and DungeonLayout._in_reach(Vector2i(0, -3), corner, one) \
		and DungeonLayout._in_reach(from, Rect2i(Vector2i(6, 0), Vector2i(3, 2)), two) and not DungeonLayout._in_reach(from, Rect2i(Vector2i(7, 0), Vector2i(3, 2)), two) \
		and DungeonLayout._in_reach(from, Rect2i(Vector2i(5, 3), Vector2i(3, 2)), two) and not DungeonLayout._in_reach(from, Rect2i(Vector2i(7, 3), Vector2i(3, 2)), two),
		"LAYOUT REACH: _in_reach bounds the gap along each axis as well as in total, the same way in all four directions (one room reaches (2, 1) but not (3, 0) or (2, 2); two rooms reach 5 along an axis, or (4, 2) but not (6, 3))")
	# 网格连地城都装不下: 照旧兜底(连 3 x 2 的 Boss 房都留不出位置来)
	var stuck := 0
	for g in [[2, 2], [3, 3], [2, 5]]:
		for seed_value in range(1, 11):
			if DungeonLayout.generate(9, Vector2i(g[0], g[1]), seed_value, 1, 1).fell_back:
				stuck += 1
	_check(stuck == 30, "LAYOUT SEARCH: a grid far too small for the room count still falls back to free growth (%d of 30)" % stuck)

## 这扇门是不是开在两边的地面上: 在 from 的那条边之内, 离两头的距离够一个单元的留白
func _door_on_ground(L: DungeonLayout, door: DungeonLayout.Door) -> bool:
	var a: Rect2i = L.room(door.from).rect()
	var b: Rect2i = L.room(door.to).rect()
	var horizontal := DungeonLayout.is_horizontal(door.dir)
	var lo := maxi(a.position.y, b.position.y) if horizontal else maxi(a.position.x, b.position.x)
	var hi := mini(a.end.y, b.end.y) if horizontal else mini(a.end.x, b.end.x)
	var span := DungeonLayout.UNIT.y if horizontal else DungeonLayout.UNIT.x
	var px := door.at * span
	# 左右门: 上下留 WALL_DEPTH / FRONT_DEPTH; 上下门: 左右留 MARGIN_X
	var top := DungeonLayout.WALL_DEPTH if horizontal else DungeonLayout.MARGIN_X
	var bottom := DungeonLayout.FRONT_DEPTH if horizontal else DungeonLayout.MARGIN_X
	return px >= lo * span + top - 0.01 and px <= hi * span - bottom + 0.01

# ---------------------------------------------------------------- 分格配置
func _test_lanes() -> void:
	var main := await _spawn_main()
	var arena: Arena = _room(main).arena
	var player := _player(main)
	var slime := _spawn_monster(main, "slime", Vector2(520, 416))
	# 按固定格数
	arena.lane_mode = Arena.LaneMode.FIXED_COUNT
	arena.lane_count = 8
	_check(arena.get_lane_count() == 8 and is_equal_approx(arena.get_lane_height(), 32.0), "FIXED_COUNT 8: 8 lanes x 32px  [%s]" % arena.describe_lanes())
	arena.lane_count = 4
	_check(arena.get_lane_count() == 4 and is_equal_approx(arena.get_lane_height(), 64.0), "FIXED_COUNT 4: 4 lanes x 64px  [%s]" % arena.describe_lanes())
	_check(arena.lane_of(336.0) == 0 and arena.lane_of(399.9) == 0 and arena.lane_of(400.0) == 1 and arena.lane_of(591.9) == 3, "FIXED_COUNT 4: lane boundaries follow")
	player.global_position = _at(main, Vector2(240, 396.0))
	slime.global_position = _at(main, Vector2(520, 404.0))
	_check(not arena.same_lane(player, slime), "same_lane uses the configured lanes (different)")
	slime.global_position = _at(main, Vector2(520, 398.0))
	_check(arena.same_lane(player, slime), "same_lane uses the configured lanes (same)")
	# 按固定格高
	arena.lane_mode = Arena.LaneMode.FIXED_HEIGHT
	arena.lane_height = 40.0
	_check(arena.get_lane_count() == 7 and is_equal_approx(arena.get_lane_height(), 40.0), "FIXED_HEIGHT 40px: 7 lanes, last one partial  [%s]" % arena.describe_lanes())
	_check(arena.lane_of(336.0) == 0 and arena.lane_of(375.9) == 0 and arena.lane_of(376.0) == 1 and arena.lane_of(416.0) == 2, "FIXED_HEIGHT: lane boundaries every 40px")
	_check(arena.lane_of(576.0) == 6 and arena.lane_of(591.9) == 6, "FIXED_HEIGHT: the last partial lane covers y 576~592")
	_check(is_equal_approx(arena.lane_rect(6).size.y, 16.0), "FIXED_HEIGHT: last lane is 16px deep")
	_check(arena.lane_of(1000.0) == 6 and arena.lane_of(-100.0) == 0, "out of range is clamped")
	arena.lane_height = 32.0
	_check(arena.get_lane_count() == 8, "FIXED_HEIGHT 32px: 8 lanes")
	# 恢复默认配置
	arena.lane_mode = Arena.LaneMode.FIXED_COUNT
	arena.lane_count = 8
	await _drop(main)

# ---------------------------------------------------------------- 精灵包围盒
func _test_bounds() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	player.global_position = _at(main, Vector2(400, 416))
	player.anim.pause()
	player.anim.frame = 0
	await _step(2)
	var b := player.bounds
	var foot := player.global_position
	_check(absf(b.end.y - foot.y) <= 1.0, "bbox bottom sits on the ground point (bottom=%.1f foot=%.1f)" % [b.end.y, foot.y])
	_check(b.size.y > 60.0 and b.size.y < 110.0, "bbox height follows the sprite (%.1f px)" % b.size.y)
	var left_gap := foot.x - b.position.x
	var right_gap := b.end.x - foot.x
	_check(absf(left_gap - right_gap) > 2.0, "idle frame is asymmetric (sword on the front side)")
	player.facing = -1
	await _step(2)
	var b2 := player.bounds
	_check(absf((foot.x - b2.position.x) - right_gap) <= 1.0 and absf((b2.end.x - foot.x) - left_gap) <= 1.0,
		"flip_h mirrors the bbox around the feet (before %.1f/%.1f, after %.1f/%.1f)" % [left_gap, right_gap, b2.end.x - foot.x, foot.x - b2.position.x])
	_check(absf(b2.size.x - b.size.x) <= 1.0, "mirrored bbox keeps the same size")
	# 攻击帧: 剑伸出去, 画面自己的框变宽了, 包围盒也不变——出招那一刻冻住的是身体(近战的判定区是另外放出去的 Strike, 不算包围盒)
	player.facing = 1
	await _step(2)
	var at_feet := func(r: Rect2) -> Rect2:   # 包围盒相对脚底(前冲会带着脚底往前走)
		return Rect2(r.position - player.global_position, r.size)
	var before: Rect2 = at_feet.call(player.bounds)
	player.start_attack(player.basic_combo[0])
	var drift := 0.0
	var live := before
	for i in 14:   # 0.1 ~ 0.22 秒是第一段的判定窗口
		await _step(1)
		var now: Rect2 = at_feet.call(player.bounds)
		for d in [now.position.x - before.position.x, now.end.x - before.end.x, now.position.y - before.position.y, now.end.y - before.end.y]:
			drift = maxf(drift, absf(d))
		live = at_feet.call(player.bounds_provider.get_world_rect())   # 画面自己的紧密框(没冻住的话包围盒会是它)
	_check(player.state == Entity.State.ATTACK and live.end.x > before.end.x + 15.0 and drift <= 0.01,
		"ATTACK: swinging does not change the bbox - it stays the body it was when the attack began, even while the sprite's own box reaches %.0f px further (moved %.1f px)" % [live.end.x - before.end.x, drift])
	await _step(20)   # 0.42 秒的动作播完, 回到站立
	player.anim.pause()
	player.anim.frame = 1   # 站立的第 2 帧: 身子高 1 像素——站立 4 帧里有 2 帧和出招前那帧形状一样, 得停在一帧不一样的上量
	await _step(1)
	var after: Rect2 = at_feet.call(player.bounds)
	var sprite_now: Rect2 = at_feet.call(player.bounds_provider.get_world_rect())
	_check(player.state != Entity.State.ATTACK and sprite_now != before and after == sprite_now,
		"ATTACK: once the attack is over the bbox follows the sprite again (idle frame 2: %s; still frozen would be %s)" % [sprite_now, before])

	# 连击接下一段的时候转身: 冻住的那块跟着镜像, 不重新量(那时候画面已经是攻击动作了)
	player.start_attack(player.basic_combo[0])
	await _step(8)
	var body_r: Rect2 = at_feet.call(player.bounds)
	player.facing = -1
	player.chain_attack(player.basic_combo[1])
	await _step(1)
	var body_l: Rect2 = at_feet.call(player.bounds)
	_check(player.state == Entity.State.ATTACK and is_equal_approx(body_l.position.x, -body_r.end.x) and is_equal_approx(body_l.end.x, -body_r.position.x)
		and body_l.size == body_r.size,
		"ATTACK: turning around while chaining mirrors the frozen body with the player (%.1f..%.1f -> %.1f..%.1f from the feet)" % [body_r.position.x, body_r.end.x, body_l.position.x, body_l.end.x])
	await _step(30)   # 第二段播完
	player.facing = -1
	await _step(2)
	var left_before: Rect2 = at_feet.call(player.bounds)
	player.start_attack(player.basic_combo[0])
	var left_drift := 0.0
	for i in 10:
		await _step(1)
		var now_l: Rect2 = at_feet.call(player.bounds)
		left_drift = maxf(left_drift, maxf(absf(now_l.position.x - left_before.position.x), absf(now_l.end.x - left_before.end.x)))
	_check(player.state == Entity.State.ATTACK and left_drift <= 0.01,
		"ATTACK: attacking facing left the bbox stays put too (%.1f..%.1f from the feet; moved %.1f px)" % [left_before.position.x, left_before.end.x, left_drift])
	await _drop(main)

# ---------------------------------------------------------------- 地形卡位
func _test_terrain() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var world: Node2D = _room(main).world
	var arena: Arena = _room(main).arena
	var battle: BattleSpace = main.get_node("Battle")
	# 人物与怪物之间不卡位: 同格直接穿过
	var slime := _spawn_monster(main, "slime", Vector2(560, 416))
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	await _step(2)
	Input.action_press("move_right")
	await _step(90)
	Input.action_release("move_right")
	_check(player.global_position.x > slime.global_position.x + 60.0, "PLAYER vs MONSTER: walks straight through a same-lane slime (x=%.1f vs %.1f)" % [player.global_position.x, slime.global_position.x])
	_check(absf(slime.global_position.x - 560.0) < 0.01, "PLAYER vs MONSTER: the slime is not pushed")
	# 地形卡位
	var obstacle := Obstacle.new()
	obstacle.size = Vector2(80, 64)
	obstacle.position = _at(main, Vector2(600, 384))
	world.add_child(obstacle)
	await _step(1)
	_check(battle.obstacles.has(obstacle), "obstacle is registered")
	player.global_position = _at(main, Vector2(400, 416))
	await _step(2)
	Input.action_press("move_right")
	await _step(60)
	Input.action_release("move_right")
	_check(absf((player.global_position.x + player.footprint.x * 0.5) - 600.0) <= 1.0, "TERRAIN: stops at the obstacle's left edge (footprint right=%.1f, obstacle left=600)" % (player.global_position.x + player.footprint.x * 0.5))
	_check(not player.footprint_at(player.global_position).intersects(obstacle.footprint()), "TERRAIN: footprint stays outside the obstacle")
	# 斜着撞上去: 被挡住的那一轴停下, 另一轴继续 -> 沿边缘滑动并绕过拐角
	player.global_position = _at(main, Vector2(640, 360))
	await _step(2)
	var clean := true
	Input.action_press("move_right")
	Input.action_press("move_down")
	for i in 8:
		await _step(1)
		if player.footprint_at(player.global_position).intersects(obstacle.footprint()):
			clean = false
	# 纵深那一轴已经贴在障碍后边缘停住, 横向那一轴还在继续走
	_check(clean and absf(player.global_position.y - 377.5) <= 1.0 and player.global_position.x > 660.0 and player.global_position.x < 692.5,
		"TERRAIN: slides along the obstacle's back edge (x=%.1f y=%.1f)" % [player.global_position.x, player.global_position.y])
	for i in 32:
		await _step(1)
		if player.footprint_at(player.global_position).intersects(obstacle.footprint()):
			clean = false
	Input.action_release("move_right")
	Input.action_release("move_down")
	_check(clean, "TERRAIN: footprint never enters the obstacle while sliding")
	_check(player.global_position.x > 692.0 and player.global_position.y > 384.0, "TERRAIN: rounds the corner and keeps going (x=%.1f y=%.1f)" % [player.global_position.x, player.global_position.y])
	# 场地边界也是地形: 包围盒不会跑出地面区域(单房间布局没有门, 四边都是墙)
	Input.action_press("move_left")
	await _step(150)
	Input.action_release("move_left")
	var r := arena.ground_rect()
	_check(player.bounds.position.x >= r.position.x - 0.01, "TERRAIN: arena border stops the player (bbox left=%.1f, arena left=%.1f)" % [player.bounds.position.x, r.position.x])
	# 一开始就站在障碍里(出生点 / 被击退进来): 允许移动出去, 不会卡死
	player.global_position = _at(main, Vector2(640, 416))
	await _step(2)
	Input.action_press("move_up")
	await _step(40)
	Input.action_release("move_up")
	_check(player.global_position.y <= 336.01, "TERRAIN: can walk out when starting inside an obstacle (y=%.1f)" % player.global_position.y)
	await _drop(main)

# ---------------------------------------------------------------- 命中规则
func _test_hit_rule() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var slime := _spawn_monster(main, "slime", Vector2(470, 416))
	var ogre := _spawn_monster(main, "ogre", Vector2(1200, 416))
	var battle: BattleSpace = main.get_node("Battle")
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	await _step(2)
	var hp0: int = slime.hp
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(30)
	_check(slime.hp == hp0 - _damage(player, slime, player.basic_combo[0]), "SAME LANE: slash hits the slime (hp %d -> %d)" % [hp0, slime.hp])
	_check(battle.hits_dealt == 1, "hit counted once")
	await _step(30)
	slime.hp = hp0
	# 食人魔放到相邻格: 身体很高, 屏幕上仍然会被剑扫到
	var ogre_hp: int = ogre.hp
	var misses0: int = battle.lane_miss_count
	slime.global_position = _at(main, Vector2(1200, 416))   # 史莱姆挪开
	ogre.global_position = _at(main, Vector2(470, 448))
	ogre.facing = -1
	await _step(2)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(30)
	_check(ogre.hp == ogre_hp and slime.hp == hp0, "OTHER LANE: slash passes through the sprite without hitting (ogre %d->%d, slime %d->%d)" % [ogre_hp, ogre.hp, hp0, slime.hp])
	_check(battle.lane_miss_count == misses0 + 1, "lane-miss was recorded for debugging (%d -> %d)" % [misses0, battle.lane_miss_count])
	await _drop(main)

# ---------------------------------------------------------------- 跳跃
func _test_jump() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var slime := _spawn_monster(main, "slime", Vector2(455, 416))
	var ogre := _spawn_monster(main, "ogre", Vector2(1200, 416))
	var arena: Arena = _room(main).arena
	player.global_position = _at(main, Vector2(400, 416))
	slime.global_position = _at(main, Vector2(455, 416))
	slime.facing = -1
	ogre.global_position = _at(main, Vector2(1200, 416))   # 先挪开
	await _step(2)
	var hp0: int = player.hp
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(10)
	_check(player.is_airborne() and player.height > 30.0, "player is airborne (height=%.0f)" % player.height)
	_check(player.bounds.end.y <= player.global_position.y - player.height + 1.0 and player.bounds.end.y >= player.global_position.y - player.height - 20.0,
		"bbox rises with the sprite while jumping (bbox bottom=%.1f, feet-visual=%.1f)" % [player.bounds.end.y, player.global_position.y - player.height])
	_check(arena.lane_of(player.global_position.y) == 2, "jumping does not change the lane")
	slime.start_attack(slime.attack)
	await _step(30)
	_check(player.hp == hp0, "LOW ATTACK misses an airborne player (hp=%d)" % player.hp)
	await _step(60)
	_check(not player.is_airborne(), "player landed")
	slime.global_position = _at(main, Vector2(455, player.global_position.y))
	slime.facing = -1
	slime.start_attack(slime.attack)
	await _step(30)
	_check(player.hp == hp0 - _damage(slime, player, slime.attack), "LOW ATTACK hits a grounded player (hp=%d)" % player.hp)
	# 食人魔的高位攻击: 跳起来也躲不掉
	player.hp = hp0
	player.knockback = Vector2.ZERO
	player.global_position = _at(main, Vector2(400, 416))
	player.velocity = Vector2.ZERO
	slime.global_position = _at(main, Vector2(1200, 416))   # 史莱姆挪开
	ogre.global_position = _at(main, Vector2(500, 416))
	ogre.facing = -1
	await _step(2)
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(10)
	ogre.start_attack(ogre.attack)
	await _step(22)
	_check(player.is_airborne(), "player is still in the air when the smash lands (height=%.0f)" % player.height)
	_check(player.hp == hp0 - _damage(ogre, player, ogre.attack), "TALL ATTACK still hits an airborne player (hp=%d)" % player.hp)
	# 空中攻击: 低空时向下砍能打到地面的矮怪
	await _drop(main)
	main = await _spawn_main()
	player = _player(main)
	slime = _spawn_monster(main, "slime", Vector2(450, 416))
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	await _step(2)
	hp0 = slime.hp
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(3)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(20)
	_check(slime.hp == hp0 - _damage(player, slime, player.air_slash), "AIR ATTACK hits a short slime while low in the air (hp %d -> %d)" % [hp0, slime.hp])
	_check(slime.is_airborne(), "air slash launches the slime")
	await _drop(main)

# ---------------------------------------------------------------- 死亡与复活
## 地城里打空的房间保持清空: 怪物死了不再重生; 玩家死后在进入房间时的位置复活。
func _test_death_respawn() -> void:
	var main := await _spawn_main()
	var d := _dungeon(main)
	var player := _player(main)
	var world: Node2D = d.room.world
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	var slime := _spawn_monster(main, "slime", Vector2(470, 416))
	await _step(2)
	# 打死史莱姆
	var deaths := [0]
	slime.died.connect(func(_entity: Entity) -> void: deaths[0] += 1)
	slime.hp = 1
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(20)
	_check(slime.is_dead() and deaths[0] == 1, "DEATH: the slime dies and 'died' fires once (hp=%d)" % slime.hp)
	await _step(150)
	_check(not is_instance_valid(slime), "DEATH: the dead slime node is freed")
	_check(_count_monsters(world) == 0, "DUNGEON: a cleared room stays cleared - the monster does not respawn")
	# 玩家死亡 -> 1.6 秒后在进入这个房间时的位置(起点房中央)满血复活
	var player_deaths := [0]
	player.died.connect(func(_entity: Entity) -> void: player_deaths[0] += 1)
	var biter := _spawn_monster(main, "slime", Vector2(455, 416))
	biter.facing = -1
	player.hp = 1
	await _step(2)
	biter.start_attack(biter.attack)
	await _step(30)
	_check(player.is_dead() and player_deaths[0] == 1, "DEATH: the player dies and 'died' fires once (hp=%d)" % player.hp)
	await _step(110)
	_check(not player.is_dead() and player.hp == player.max_hp, "RESPAWN: the player revives with full HP 1.6s later (hp=%d)" % player.hp)
	_check(player.global_position.distance_to(_at(main, Vector2(640, 464))) < 0.01,
		"RESPAWN: the player revives where it entered the room, i.e. the room centre (%.1f, %.1f)" % [player.global_position.x, player.global_position.y])
	await _drop(main)

# ---------------------------------------------------------------- 地城: 门 / 切换 / 上锁 / 通关
func _test_dungeon() -> void:
	var main := await _spawn_main()
	var d := _dungeon(main)
	var player := _player(main)
	d.build(DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(2)
	var arena: Arena = d.room.arena
	_check(d.cell == START and d.layout.room_count() == 5 and d.layout.is_fully_connected(), "START: the dungeon is built from the layout (5 rooms, all connected)")
	_check(arena.doors.size() == 4, "START: the start room has a door in every direction where the layout has a room")
	_check(not arena.doors_locked and d.cleared.has(START), "START: the start room is empty, so its doors are open")
	_check(d.room.live_monster_count() == 0 and not d.room.had_monsters, "START: the start room spawns no monsters")
	_check(player.get_parent() == d.room.world and player.arena == arena and player.can_use_doors, "START: the player lives in the start room's world and may use doors")
	_check(d.camera.is_current() and d.camera.global_position.distance_to(d.room.position + Dungeon.ROOM_SIZE * 0.5) < 0.01, "START: the camera is centred on the start room")
	_check(d.room.monsters.all(func(m: Monster) -> bool: return not m.can_use_doors), "START: monsters may not use doors")

	# 擦着边缘走, 但不在门洞范围里: 不会切换房间(边缘卡位按包围盒算, 脚底可以探出边缘一点)
	player.global_position = _at(main, Vector2(120, 380))
	Input.action_press("move_left")
	await _step(30)
	Input.action_release("move_left")
	_check(d.cell == START and not d.transitioning and player.bounds.position.x >= arena.ground_rect().position.x - 0.01, "DOOR: walking along the left edge outside the door's range does not change room (x=%.1f)" % player.global_position.x)
	player.global_position = _at(main, Vector2(200, 400))
	Input.action_press("move_up")
	await _step(30)
	Input.action_release("move_up")
	_check(d.cell == START and player.global_position.y >= arena.ground_rect().position.y, "DOOR: walking along the back edge outside the door's range does not change room (y=%.1f)" % player.global_position.y)
	# 只贴着墙边纵向走过门洞范围(不往门里推): 不会被门洞粘住, 也不会切换房间
	player.global_position = _at(main, Vector2(120, 410))
	Input.action_press("move_left")
	await _step(16)
	Input.action_release("move_left")
	var x_edge := player.global_position.x
	Input.action_press("move_down")
	await _step(30)
	Input.action_release("move_down")
	_check(d.cell == START and not d.transitioning and player.global_position.y > 500.0 and absf(player.global_position.x - x_edge) < 12.0,
		"DOOR: sliding along the edge through the door's range without pushing into it does not change room (x=%.1f y=%.1f)" % [player.global_position.x, player.global_position.y])

	# 走进左门 -> 左边的房间
	var old_room := d.room
	var went: bool = await _walk_into_door(main, DungeonLayout.Dir.LEFT, Vector2(130, 484))
	_check(went, "TRAVEL: walking into an open door starts a room change")
	_check(d.cell == Vector2i(-1, 0) and d.transitioning and player.input_locked, "TRAVEL: the target is the room behind that door, input is locked while sliding")
	_pacify(main)
	await _step(30)
	var local := d.room.to_local(player.global_position)
	_check(not d.transitioning and not player.input_locked, "TRAVEL: the room change ends after the camera slide")
	_check(local.distance_to(Vector2(1216.0 - 72.0, 484.0)) <= 1.0, "TRAVEL: the player arrives at the opposite door, keeping its offset inside the doorway (%.1f, %.1f)" % [local.x, local.y])
	_check(player.facing == -1, "TRAVEL: the player faces the direction of travel")
	_check(d.visited.has(Vector2i(-1, 0)) and d.visited.size() == 2, "TRAVEL: the new room is marked visited")
	_check(not is_instance_valid(old_room), "TRAVEL: the old room is freed")
	_check(d.camera.global_position.distance_to(d.room.position + Dungeon.ROOM_SIZE * 0.5) < 0.01, "TRAVEL: the camera ends centred on the new room")
	_check(d.room.arena.doors_locked and d.room.live_monster_count() > 0 and not d.cleared.has(d.cell), "LOCK: a room with monsters (%d) starts with locked doors" % d.room.live_monster_count())
	_check(_content_is_valid(d.room), "ROOM: monsters keep clear of obstacles and of the door landing spots")

	# 上锁时走进门: 不切换, 也出不去
	var locked: bool = await _walk_into_door(main, DungeonLayout.Dir.RIGHT, Vector2(1216.0 - 120.0, 464), 40)
	await _step(5)
	_check(not locked and d.cell == Vector2i(-1, 0) and player.bounds.end.x <= d.room.arena.ground_rect().end.x + 0.01, "LOCK: walking into a locked door does nothing (x=%.1f)" % player.global_position.x)
	_check(d.room.arena.doors_locked, "LOCK: the doors stay locked while monsters are alive")

	# 打空 -> 开门
	var cleared_count := [0]
	d.room_cleared.connect(func(_c: Vector2i, _r: Room) -> void: cleared_count[0] += 1)
	_kill_all(main)
	await _step(5)
	_check(cleared_count[0] == 1 and d.cleared.has(d.cell) and not d.room.arena.doors_locked, "CLEAR: clearing the room opens its doors")

	# 走回起点房: 已经清空的房间保持清空
	old_room = d.room
	went = await _walk_into_door(main, DungeonLayout.Dir.RIGHT, Vector2(1216.0 - 120.0, 464))
	_check(went and d.cell == START, "RETURN: the now-open door leads back to the start room")
	await _step(30)
	_check(not d.transitioning and d.room.live_monster_count() == 0 and not d.room.arena.doors_locked, "RETURN: a cleared room stays empty with its doors open")
	_check(not is_instance_valid(old_room) and d.visited.size() == 2, "RETURN: the left room is freed, the visited count is unchanged")

	# 后墙上的门 -> 上面的 Boss 房
	went = await _walk_into_door(main, DungeonLayout.Dir.UP, Vector2(640, 360))
	_pacify(main)
	await _step(30)
	_check(went and d.cell == BOSS, "BOSS: the back door leads to the boss room")
	var boss: Monster = null
	for m in d.room.monsters:
		if m.def.id == "ogre_boss":
			boss = m
	_check(boss != null and boss.max_hp == 320 and boss.attack.damage > 18, "BOSS: the boss room contains the dungeon's boss (a stronger ogre boss)")
	local = d.room.to_local(player.global_position)
	_check(local.distance_to(Vector2(640.0, 592.0 - 72.0)) <= 1.0, "BOSS: the player arrives at the front door of the room above (%.1f, %.1f)" % [local.x, local.y])
	_check(d.room.arena.doors_locked and _content_is_valid(d.room), "BOSS: the boss room is locked until the boss dies, content placed legally")

	# 通关
	var won := [0]
	d.dungeon_cleared.connect(func() -> void: won[0] += 1)
	_kill_all(main)
	await _step(5)
	_check(won[0] == 1 and d.cleared.has(BOSS) and not d.room.arena.doors_locked, "CLEAR: clearing the boss room clears the dungeon")

	# 前立面上的门 -> 下面的房间
	d.jump_to(START)
	await _step(2)
	_check(d.cell == START and d.room.live_monster_count() == 0, "JUMP: jump_to re-enters a cleared room without monsters")
	went = await _walk_into_door(main, DungeonLayout.Dir.DOWN, Vector2(640, 520))
	_pacify(main)
	await _step(30)
	_check(went and d.cell == Vector2i(0, 1), "TRAVEL: the front door leads to the room below")
	local = d.room.to_local(player.global_position)
	_check(local.distance_to(Vector2(640.0, 336.0 + 72.0)) <= 1.0, "TRAVEL: the player arrives at the back door of the room below (%.1f, %.1f)" % [local.x, local.y])
	_check(_content_is_valid(d.room), "ROOM: monsters keep clear of obstacles and of the door landing spots")

	# 怪物不能穿门: 把怪往开着的门里撞
	d.jump_to(START)
	await _step(2)
	var slime := _spawn_monster(main, "slime", Vector2(90, 464))
	slime.knockback = Vector2(-900, 0)
	await _step(30)
	_check(not d.transitioning and d.cell == START and slime.bounds.position.x >= d.room.arena.ground_rect().position.x - 0.01, "DOOR: monsters cannot pass through an open door (x=%.1f)" % slime.global_position.x)
	await _drop(main)

# ---------------------------------------------------------------- 大小不一的房间
## 手工摆的不同大小的房间(纯数据的测试用):
##   SSS 1     起点 3 x 1, 右边一格, 下面一格 + 2 x 1 的 Boss 房
##   .2BB
func _patch_layout() -> DungeonLayout:
	return DungeonLayout.from_rooms([
		RoomDef.new(Vector2i(0, 0), Vector2i(3, 1)),
		RoomDef.new(Vector2i(3, 0), Vector2i.ONE),
		RoomDef.new(Vector2i(1, 1), Vector2i.ONE),
		RoomDef.new(Vector2i(2, 1), Vector2i(2, 1)),
	], Vector2i(0, 0), Vector2i(2, 1))

## 手工摆的三个大房间(场景里的测试 / 截图用):
##   SSS.      起点 3 x 2; 右边一格宽、两格深的 Boss 房(左边上两扇门); 起点房下面一个 2 x 1 的房间
##   SSSB      起点房的右门在 y = 1184, 下门在 x = 2560; Boss 房通向下面那个房间的门在 y = 1904
##   .CCB
func _wide_layout() -> DungeonLayout:
	return DungeonLayout.from_rooms([
		RoomDef.new(Vector2i(0, 0), Vector2i(3, 2)),
		RoomDef.new(Vector2i(3, 1), Vector2i(1, 2)),
		RoomDef.new(Vector2i(1, 2), Vector2i(2, 1)),
	], Vector2i(0, 0), Vector2i(3, 1))

## 大小不一的房间: 地面按单元数拼起来、格高不变、镜头跟着人走但画面不出房间、一条边上的好几扇门各自通向不同的房间;
## 精英房 / 奇遇房在场景里的样子(HUD 上的类型、刷不刷怪、门锁不锁)
func _test_room_sizes() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	await game.enter_dungeon(_make_dungeon("wide", "Wide", 1, 3), _wide_layout())
	await _step(2)
	var d := _dungeon(main)
	var a := d.room
	var arena: Arena = a.arena
	var unit := DungeonLayout.UNIT
	var inset: float = arena.door_arrive_inset
	_check(d.cell == Vector2i(0, 0) and a.plan != null and a.plan.size == Vector2i(3, 2) and a.units() == 6 and a.plan.kind == RoomDef.Kind.START,
		"ROOM SIZE: the start room is the 3 x 2 room of the layout (6 units)")
	# 地面 = 3 个单元宽 x 2 个单元深, 四周的留白和一屏的房间一样; 格高不变(每格 32 px)
	_check(arena.position == Vector2(Room.MARGIN_X, Room.WALL_DEPTH) and arena.size == Vector2(unit.x * 3.0, unit.y * 2.0) - Vector2(Room.MARGIN_X * 2.0, Room.WALL_DEPTH + Room.FRONT_DEPTH) and is_equal_approx(arena.size.y, 976.0),
		"ROOM SIZE: the ground of a 3 x 2 room spans the merged units minus the usual margins (%s x %s)" % [arena.size.x, arena.size.y])
	_check(arena.lane_mode == Arena.LaneMode.FIXED_HEIGHT and is_equal_approx(arena.get_lane_height(), 32.0) and arena.get_lane_count() == 31 and arena.lane_of(336.0) == 0 and arena.lane_of(1311.9) == 30,
		"ROOM SIZE: the lane height stays 32 px, so a room two units deep has %d lanes" % arena.get_lane_count())
	_check(a.frame() == Rect2(Vector2.ZERO, unit * Vector2(3, 2)) and arena.frame == a.frame() and a.center == arena.position + arena.size * 0.5,
		"ROOM SIZE: the room's frame is the whole 3 x 2 block of screen units, and the arena's back wall covers it")
	# 门: 右边一扇(y = 1184)、下面一扇(x = 2560), 都开在地面上
	_check(arena.doors.size() == 2 and arena.door_count(DungeonLayout.Dir.RIGHT) == 1 and arena.door_count(DungeonLayout.Dir.DOWN) == 1
		and arena.door_count(DungeonLayout.Dir.LEFT) == 0 and arena.door_count(DungeonLayout.Dir.UP) == 0,
		"ROOM SIZE: a 3 x 2 room has the two doors of the layout, one on its right side and one on its front")
	_check(is_equal_approx(arena.door_center(DungeonLayout.Dir.RIGHT), 1184.0) and is_equal_approx(arena.door_center(DungeonLayout.Dir.DOWN), 2560.0)
		and is_equal_approx(arena.door_arrival(DungeonLayout.Dir.RIGHT).distance_to(Vector2(unit.x * 3.0 - Room.MARGIN_X - inset, 1184.0)), 0.0),
		"ROOM SIZE: the doors sit where the shared edge segments are (y = 1184, x = 2560), not at the unit's middle")
	_check(not arena.doors_locked, "ROOM SIZE: the start room's doors are open")
	# 镜头: 一屏大的房间固定在正中; 大房间里跟着人走, 画面不出房间
	var camera: Camera2D = d.camera
	_check(camera.global_position.distance_to(a.center) < 0.01, "CAMERA: the camera starts on the player in the middle of the big room")
	var inside := true
	var follows := true
	for p in [Vector2(100.0, 400.0), Vector2(900.0, 700.0), Vector2(3700.0, 1250.0), Vector2(2000.0, 1290.0)]:
		player.global_position = p
		await _step(1)
		var view := Rect2(camera.global_position - Dungeon.ROOM_SIZE * 0.5, Dungeon.ROOM_SIZE)
		inside = inside and view.position.x >= a.frame().position.x - 0.01 and view.position.y >= a.frame().position.y - 0.01 \
			and view.end.x <= a.frame().end.x + 0.01 and view.end.y <= a.frame().end.y + 0.01
		follows = follows and camera.global_position.distance_to(Dungeon.camera_target(a.frame(), player.global_position)) < 0.01
	_check(follows and camera.global_position == Vector2(2000.0, 1080.0), "CAMERA: in a big room the camera follows the player, but stops at the room's front (%.1f, %.1f)" % [camera.global_position.x, camera.global_position.y])
	_check(inside, "CAMERA: the view never leaves the room (the camera is clamped to the room's frame)")
	_check(Dungeon.camera_target(Rect2(Vector2.ZERO, unit), Vector2(900.0, 100.0)) == unit * 0.5, "CAMERA: a one-screen room keeps the camera fixed at its centre")
	_check(is_equal_approx(Dungeon.camera_target(a.frame(), Vector2(10.0, 10.0)).x, unit.x * 0.5), "CAMERA: clamped to the room's edge, the camera sits half a screen inside it")
	# 人物只是被挪到了房间外面(不在任何门洞里): 不算走出房门, 不换房间
	player.global_position = Vector2(2000.0, 1400.0)
	await _step(1)
	_check(d.cell == Vector2i(0, 0) and not d.transitioning and player.input_locked == false, "DOOR: standing outside the room but not in a doorway does not change rooms")
	player.global_position = a.center
	await _step(1)

	# 走进右门 -> Boss 房(1 x 2): 从它左边两扇门里靠上的那扇进来
	var went: bool = await _walk_into_door(main, DungeonLayout.Dir.RIGHT, Vector2(unit.x * 3.0 - Room.MARGIN_X - 120.0, 1197.0))
	_check(went and d.cell == Vector2i(3, 1), "ROOM SIZE: walking into the 3 x 2 room's right door leads to the room behind that door")
	_pacify(main)
	await _step(30)
	var b := d.room
	var local := b.to_local(player.global_position)
	_check(not d.transitioning and local.distance_to(Vector2(Room.MARGIN_X + inset, 1197.0 - unit.y)) <= 1.0,
		"ROOM SIZE: the player arrives through the matching door of the 1 x 2 room, keeping the offset (%.1f, %.1f)" % [local.x, local.y])
	_check(b.plan != null and b.plan.size == Vector2i(1, 2) and b.frame() == Rect2(Vector2(3, 1) * unit, Vector2(1, 2) * unit)
		and b.arena.size == Vector2(unit.x - Room.MARGIN_X * 2.0, unit.y * 2.0 - Room.WALL_DEPTH - Room.FRONT_DEPTH),
		"ROOM SIZE: the boss room is 1 x 2: one screen wide, two units deep")
	_check(b.arena.door_count(DungeonLayout.Dir.LEFT) == 2 and is_equal_approx(b.arena.door_center(DungeonLayout.Dir.LEFT, 0), 1184.0) and is_equal_approx(b.arena.door_center(DungeonLayout.Dir.LEFT, 1), 1904.0),
		"ROOM SIZE: the 1 x 2 room has two doors on its left side, one per room next to it")
	_check(b.arena.door_index(DungeonLayout.Dir.LEFT, 1200.0) == 0 and b.arena.door_index(DungeonLayout.Dir.LEFT, 1894.0) == 1 and b.arena.door_index(DungeonLayout.Dir.UP, 0.0) == -1
		and not b.arena.door_passes(DungeonLayout.Dir.LEFT, 1894.0, 20.0) and not b.arena.door_passes(DungeonLayout.Dir.LEFT, 1544.0, 20.0),
		"ROOM SIZE: door_index picks the door on that side nearest to a position; the boss room's locked doors let nobody through")
	d.room.arena.doors_locked = false
	_check(b.arena.door_passes(DungeonLayout.Dir.LEFT, 1894.0, 20.0) and not b.arena.door_passes(DungeonLayout.Dir.LEFT, 1544.0, 20.0)
		and is_equal_approx(b.arena.clamp_to_range(DungeonLayout.Dir.LEFT, 1950.0, 24.0), 1912.0) and is_equal_approx(b.arena.clamp_to_range(DungeonLayout.Dir.LEFT, 1190.0, 24.0), 1190.0),
		"ROOM SIZE: once open, each doorway passes and clamps on its own (the player is held in the doorway they are standing in)")
	d.room.arena.doors_locked = true
	_check(b.arena.doors_locked and b.live_monster_count() > 0 and _ids_of(b).count("ogre_boss") == 1, "ROOM SIZE: the boss room holds the dungeon's boss behind locked doors")

	_check(camera.global_position.distance_to(Vector2(unit.x * 3.5, 1197.0)) < 0.01, "CAMERA: in a room one screen wide the camera only moves up and down (%.1f, %.1f)" % [camera.global_position.x, camera.global_position.y])
	_check(_hud_label(main, "kind") == "1 x 2      BOSS", "ROOM SIZE: the HUD shows the room's size and kind  [%s]" % _hud_label(main, "kind"))

	# jump_to 认房间里的任何一个格子; 镜头不滑动
	d.jump_to(Vector2i(2, 1))
	await _step(2)
	_check(d.cell == Vector2i(0, 0) and _room(main).units() == 6 and camera.global_position == Vector2(unit.x * 3.0 - unit.x * 0.5, unit.y * 2.0 - unit.y * 0.5),
		"ROOM SIZE: jump_to accepts any unit of a big room and puts the camera on its first door's landing spot")
	# 起点房的下门 -> 下面的 2 x 1 房间; 从它右边的门进 Boss 房左边的第二扇门
	went = await _walk_into_door(main, DungeonLayout.Dir.DOWN, Vector2(2572.0, 1250.0))
	_pacify(main)
	await _step(30)
	_check(went and d.cell == Vector2i(1, 2) and d.room.plan != null and d.room.plan.size == Vector2i(2, 1) and d.room.units() == 2, "ROOM SIZE: the 3 x 2 room's front door leads down into the 2 x 1 room")
	local = d.room.to_local(player.global_position)
	_check(local.distance_to(Vector2(2560.0 + 12.0 - unit.x, Room.WALL_DEPTH + inset)) <= 1.0,
		"ROOM SIZE: the player arrives at the 2 x 1 room's back door, keeping the offset (%.1f, %.1f)" % [local.x, local.y])
	# 这个房间里有怪, 门锁着: 清空以后才走得出去
	_kill_all(main)
	await _step(5)
	_check(not d.room.arena.doors_locked, "ROOM SIZE: clearing the 2 x 1 room opens its doors")
	# (_walk_into_door 的坐标是世界坐标: 这个房间在 (1280, 1440), 右门在 x = 3840 - 64、y = 1904)
	went = await _walk_into_door(main, DungeonLayout.Dir.RIGHT, Vector2(unit.x * 3.0 - Room.MARGIN_X - 120.0, 1904.0))
	_pacify(main)
	await _step(30)
	_check(went and d.cell == Vector2i(3, 1), "ROOM SIZE: the 2 x 1 room's right door leads into the boss room's second left door")
	local = d.room.to_local(player.global_position)
	_check(local.distance_to(Vector2(Room.MARGIN_X + inset, 1904.0 - unit.y)) <= 1.0, "ROOM SIZE: the player comes out of that second door (%.1f, %.1f)" % [local.x, local.y])
	_check(_content_is_valid(d.room), "ROOM SIZE: in the big rooms the monsters keep clear of the obstacles and of every door's landing spot")

	# 精英房 / 奇遇房: 按配置生成一个地牢, 逐个房间看
	var def := _make_dungeon("kinds", "Kinds", 1, 6)
	def.elites = [_allow("ogre")]
	def.elite_rooms = 1
	def.event_rooms = 1
	d.def = def
	d.build(DungeonLayout.generate(6, Vector2i(7, 6), 2024, 1, 1))
	await _step(2)
	var kinds := {}
	var elite_ok := true
	var event_ok := true
	var obstacle_ok := true
	var polite_ok := true
	for c in d.layout.cells:
		var room_def := d.layout.room(c)
		kinds[room_def.kind] = true
		d.jump_to(c)
		await _step(2)
		_pacify(main)
		var r := d.room
		obstacle_ok = obstacle_ok and _obstacles_in(r).size() <= Room._obstacle_budget(r.arena.size)
		polite_ok = polite_ok and _obstacles_are_polite(r)
		match room_def.kind:
			RoomDef.Kind.ELITE:
				# 精英房 = 固定 1 只精英(elite_count 不写 1; 这里的精英是食人魔, 排在最前面、是精英身份)+ 照普通房间取的小怪(普通身份)。
				# HUD 上"用了的怪物值"比房间的怪物值多出精英的那 50
				var lead_ok := r.monsters.size() >= 2 and r.monsters[0].rank == Monster.Rank.ELITE and r.monsters[0].def.id == "ogre" \
					and r.monsters.slice(1).all(func(m: Monster) -> bool: return m.rank == Monster.Rank.NORMAL) and r.arena.doors_locked and _content_is_valid(r) \
					and r.points_used == 50 + _cost_of(_ids_of(r).slice(1)) and _hud_label(main, "points") == "Points  %d / %d" % [r.points_used, r.points_budget()]
				elite_ok = lead_ok and _hud_label(main, "kind").ends_with("      ELITE")
			RoomDef.Kind.EVENT:
				event_ok = _hud_label(main, "kind").ends_with("      EVENT") and r.plan.size == Vector2i.ONE and r.monsters.is_empty() and _obstacles_in(r).is_empty() \
					and not r.arena.doors_locked and not r.had_monsters and d.cleared.has(c)
	_check(kinds.size() == 5, "ROOM KINDS: a generated dungeon has all five kinds of room (start, boss, elite, event, normal)")
	_check(elite_ok, "ROOM KINDS: an elite room leads with its fixed elite (one ogre) and fills up with normal monsters, behind locked doors; the HUD names it ELITE and shows the points spent (the elite's on top of the room's)")
	_check(event_ok, "ROOM KINDS: an event room is 1 x 1, holds no monsters or obstacles, its doors are open from the start, and the HUD names it EVENT")
	_check(obstacle_ok and polite_ok, "ROOM SIZE: no room holds more obstacles than its ground's budget (the one-screen room's density), and every obstacle keeps clear of the door keep-outs and of the monster packs")
	await _drop(main)

# ---------------------------------------------------------------- 场地的内容
## 城镇 / 区域里一块场地的内容是否摆放合法: 挡路的东西都在地面里, 而且不挡门 / 出口的触发区和落点、开局站的位置。
## 开放的边缘整条边都能走, 落点沿着整条边都有可能, 所以靠边的一条都要空着。foot = 玩家脚底占地区域的大小
func _place_is_valid(p: Place, foot: Vector2) -> bool:
	var ground := p.arena.ground_rect()
	var obstacles := _obstacles_under(p.world)
	for ob in obstacles:
		if not ground.encloses(ob.footprint()):
			return false
	# 要保持畅通的位置: 开局站的地方, 每个出口和每扇门的触发区(地面里的那一段)与落点
	var spots: Array[Rect2] = [Rect2(p.def.spawn - foot * 0.5, foot)]
	for e in p.def.exits:
		spots.append(p.arena.door_zone(e.dir).intersection(ground))
		if p.arena.is_open_edge(e.dir):
			# 开放的边缘: 从这条边的一端到另一端的落点连成的一条
			var rg := p.arena.door_range(e.dir)
			var a := p.arrival_from(e.dir, rg.x + Place.EDGE_MARGIN)
			var b := p.arrival_from(e.dir, rg.y - Place.EDGE_MARGIN)
			spots.append(Rect2(a, b - a).abs().grow(foot.x * 0.5))
		else:
			spots.append(Rect2(p.arrival_from(e.dir, p.arena.door_center(e.dir)) - foot * 0.5, foot))
	for portal in p.portals:
		var zone := portal.trigger_rect()
		if not ground.encloses(zone):
			return false
		spots.append(zone)
		spots.append(Rect2(portal.arrival() - foot * 0.5, foot))
	for spot in spots:
		for ob in obstacles:
			if spot.intersects(ob.footprint()):
				return false
	return true

## 一张地图里所有场地上的挡路的东西
func _map_obstacles(m: PlaceMap) -> Array:
	var result: Array = []
	for p in m.places:
		result.append_array(_obstacles_under(p.world))
	return result

## 城镇 / 区域里通往 target_id(区域 / 地牢的 id)的那扇门所在的场地, 没有返回 null
func _district_of_gate(m: PlaceMap, target_id: String) -> Place:
	var d := m.def.place_of_portal(target_id)
	return m.place_at(d.cell) if d != null else null

## world 下面所有挡路的东西(Prop 里只有 blocking 的才算)
func _obstacles_under(world: Node) -> Array:
	var result: Array = []
	for node in world.get_children():
		var prop := node as Prop
		if node is Obstacle and (prop == null or prop.blocking):
			result.append(node)
	return result

# ---------------------------------------------------------------- 游戏流程: 城镇 -> 大地图 -> 地牢
## 开局在城镇; 按 N, 或者走进城镇后墙脚下通往某个区域的门, 打开世界地图; 在上面选地牢和难度, Enter 进地牢;
## 地牢里 R 再来一次(同一个难度), B 回城。这一段用真实的黑屏过渡(不把 fade_time 设成 0), 顺便检查过渡期间输入是锁着的。
## 街区之间怎么走见 _test_town, 怎么选 / 难度怎么解锁见 _test_world_map
func _test_flow() -> void:
	_wipe_save()   # 用真的黑屏过渡, 所以没走 _spawn: 存档要自己清(开局是新人物)
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	var game := main.get_node("Game") as Game
	get_tree().root.add_child(main)
	await get_tree().process_frame
	var battle: BattleSpace = main.get_node("Battle")
	var player := game.player
	var map := _world_map(main)
	var hud := main.get_node("HUD")
	var areas := WorldDB.areas()
	var first: GameData.AreaDef = areas[0]
	var normal := WorldDB.difficulty(0)
	var expert := WorldDB.difficulty(1)

	# --- 开局: 城镇的开局街区。大地图没开, 黑屏过渡的中途也打不开
	var town := game.place as PlaceMap
	var square := town.current
	_check(town != null and town.def == TownDB.start_town() and game.area == null, "TOWN: the game starts in town")
	_check(game.transitioning and player.input_locked, "TOWN: the first screen fades in from black, input locked meanwhile")
	_check(not game.world_map_open and not map.is_open() and not game.open_world_map(), "MAP: the world map starts closed and cannot be opened during a transition")
	await _settle(main)
	_check(not game.transitioning and not player.input_locked and game.place == town, "TOWN: input is unlocked once the fade is over")
	_check(player.get_parent() == square.world and player.arena == square.arena and player.global_position.distance_to(square.def.spawn) <= 0.01,
		"TOWN: the player walks around in the start district, at its spawn point")
	_check(battle.entities.size() == 1 and battle.entities.has(player), "TOWN: no monsters in town, the player is the only entity")
	_check(battle.obstacles.size() == _map_obstacles(town).size() and battle.obstacles.size() > 0,
		"TOWN: the houses / trees / fountain of every district are registered as terrain (%d)" % battle.obstacles.size())
	var districts_ok := true
	for p in town.places:
		districts_ok = districts_ok and _place_is_valid(p, player.footprint)
	_check(districts_ok, "TOWN: in every district nothing blocks a gate, an exit, its landing spot or the spawn point")
	_check(game.camera.is_current() and game.camera.global_position.distance_to(square.center) < 0.01, "TOWN: the camera is centred on the start district")
	# 门: 每个区域一扇, 在某个街区的后墙脚下, 门牌写着区域的名字, 触发区贴着后墙
	var gates_ok := true
	for a in areas:
		var district := _district_of_gate(town, a.id)
		gates_ok = gates_ok and district != null and district.portals.size() == 1
		if district != null and district.portals.size() == 1:
			var portal := district.portals[0]
			var zone := portal.trigger_rect()
			var top := district.arena.ground_rect().position.y
			gates_ok = gates_ok and portal.target_id == a.id and portal.sign_text() == PackedStringArray([a.display_name, a.describe()])
			gates_ok = gates_ok and zone.position.y >= top and zone.end.y <= top + 40.0
	_check(gates_ok, "TOWN: one gate per area along the back wall of a district, signed with that area")

	# 跳到第一个区域的那扇门所在的街区: 站在门前不动不会触发; 城镇里 R / B 没有用
	var gate_district := _district_of_gate(town, first.id)
	town.jump_to(gate_district.cell)
	await _step(2)
	_check(town.cell == gate_district.cell and game.camera.global_position.distance_to(gate_district.center) < 0.01,
		"TOWN: jump_to moves the player to another district and the camera follows")
	player.global_position = gate_district.portals[0].arrival()
	await _step(10)
	_check(game.place == town and not game.transitioning and not game.world_map_open and town.cell == gate_district.cell, "TOWN: standing in front of a gate does not trigger it")
	await _press("reset")
	await _press("back_to_town")
	await _step(3)
	_check(game.place == town and not game.transitioning, "TOWN: R / B do nothing outside a dungeon")

	# --- 走进这扇门 -> 打开大地图(不切换地点), 选中它通向的区域; 人物停下, 还站在这个街区里
	var went: bool = await _walk_into_portal(main, gate_district.portals[0])
	_check(went and game.world_map_open and player.input_locked and map.is_open(), "GATE: walking into a gate opens the world map, input locked meanwhile")
	_check(game.place == town and not game.transitioning and town.cell == gate_district.cell, "GATE: opening the map is not a change of place: the player is still in that district")
	_check(map.selected_area() == first and map.selected_dungeon() == first.dungeons[0], "GATE: the map opens on the area the gate leads to, its first dungeon selected")
	# N 关掉: 人物恢复控制。还站在门洞里, 不会再触发一次
	await _press("toggle_world_map")
	_check(not map.is_open() and not game.world_map_open and not player.input_locked and game.place == town, "MAP: N closes it and gives the player control back")
	await _step(10)
	_check(game.place == town and not game.world_map_open and not game.transitioning, "GATE: standing in the doorway after closing the map does not open it again")

	# --- 在城镇里随便哪儿按 N 都打得开; 开着的时候人物不能动, 别的窗口也收不到按键
	town.jump_to(square.cell)
	await _step(2)
	await _press("toggle_world_map")
	_check(map.is_open() and game.world_map_open and player.input_locked and game.place == town, "MAP: N opens it anywhere in town")
	var stood := _at(main, Vector2(600, 500))
	player.global_position = stood
	Input.action_press("move_right")
	await _step(10)
	Input.action_release("move_right")
	_check(player.global_position.distance_to(stood) < 0.01, "MAP: the player cannot move while the map is open")
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _press("toggle_character")
	_check(not main.get_node("ItemUI").is_open() and not main.get_node("SkillUI").is_open() and not main.get_node("CharacterUI").is_open(),
		"MAP: I / K / P do not reach the other windows while the map is open")
	await _press("ui_cancel")
	_check(not map.is_open() and not game.world_map_open and not player.input_locked, "MAP: Esc closes it too")

	# --- 在大地图上选一个地牢进去: 点地牢行, 点 Enter -> 黑屏过渡 -> 那个地牢的第一档难度
	await _press("toggle_world_map")
	await _step(2)
	var target: GameData.DungeonDef = first.dungeons[1]
	await _mouse_click(map.row(1).get_global_rect().get_center())
	_check(map.selected_dungeon() == target and map.selected_area() == first and map.selected_difficulty() == normal,
		"MAP: clicking a dungeon row selects it; a dungeon never cleared starts on the lowest difficulty")
	var old_town := town
	await _mouse_click(map.enter_button().get_global_rect().get_center())
	_check(not map.is_open() and game.transitioning and player.input_locked and game.place == old_town,
		"ENTER: Enter dungeon closes the map and starts the transition, input locked while the screen fades out")
	_check(_fade_text(main) == [target.display_name, "DUNGEON  ·  " + target.describe(normal)], "ENTER: the black screen names the dungeon and its difficulty")
	await _settle(main)
	var d := _dungeon(main)
	_check(d != null and d.def == target and d.difficulty == normal, "DUNGEON: Enter leads to that dungeon on the chosen difficulty")
	_check(d.layout.room_count() == target.room_count and d.layout.is_fully_connected() and d.grid_size == target.grid_size,
		"DUNGEON: the layout is generated from the dungeon's definition (%d rooms)" % d.layout.room_count())
	_check(d.player == player and d.camera == game.camera and game.camera.is_current(), "DUNGEON: the dungeon uses the shared player and camera")
	_check(player.get_parent() == d.room.world and player.arena == d.room.arena and d.cell == d.layout.start_cell, "DUNGEON: the player starts in the dungeon's start room")
	_check(not is_instance_valid(old_town) and battle.entities.size() == d.room.monsters.size() + 1, "DUNGEON: the town is freed, the registry holds the player + the start room's monsters (%d)" % battle.entities.size())
	_check(game.area == first and game.current_dungeon == target and not game.world_map_open and not player.input_locked,
		"DUNGEON: the game remembers the area and the dungeon; the map is closed and the player is in control")
	_check(game.camera.global_position.distance_to(d.room.position + Dungeon.ROOM_SIZE * 0.5) < 0.01, "DUNGEON: the camera is centred on the start room")
	_check(hud.current_subtitle() == target.describe(normal), "DUNGEON: the HUD's help panel names the difficulty under the dungeon's name")
	await _press("toggle_world_map")
	_check(not map.is_open() and not game.world_map_open and game.place == d, "DUNGEON: N does not open the map inside a dungeon")

	# --- 通关: 清掉 Boss 房 -> 记下"第一档通关了", 第二档解锁, 在人物头顶报一下
	var won := [0]
	var unlocked: Array[GameData.DifficultyDef] = []
	game.difficulty_unlocked.connect(func(_def: GameData.DungeonDef, diff: GameData.DifficultyDef) -> void: unlocked.append(diff))
	d.dungeon_cleared.connect(func() -> void: won[0] += 1)
	await _clear_boss_room(main)
	_check(won[0] == 1 and game.cleared_rank(target.id) == 1 and unlocked == [expert], "CLEAR: clearing the dungeon on its lowest difficulty records it and unlocks the next one")
	_check(_floating(main, "%s difficulty unlocked" % expert.display_name), "CLEAR: the new difficulty is announced above the player's head")

	# --- R: 再来一次(新的地牢, 同一个定义, 同一个难度)
	var old := d
	await _press("reset")
	_check(game.transitioning, "RETRY: R in a dungeon starts a new run")
	await _settle(main)
	d = _dungeon(main)
	_check(d != null and d != old and d.def == target and d.difficulty == normal and d.layout.room_count() == target.room_count,
		"RETRY: R rebuilds the same dungeon from a new layout, on the same difficulty")
	_check(not is_instance_valid(old) and battle.entities.size() == d.room.monsters.size() + 1 and _all_alive(battle.entities),
		"RETRY: the old dungeon is freed and leaves nothing in the registry")

	# --- B: 回城, 站在城镇里通往这个区域的那扇门前(那扇门所在的街区)
	old = d
	await _press("back_to_town")
	_check(game.transitioning, "RETURN: B in a dungeon starts the trip back to town")
	await _settle(main)
	town = game.place as PlaceMap
	var back := town.current
	_check(town != null and town.def == TownDB.start_town() and town.cell == _district_of_gate(town, first.id).cell,
		"RETURN: B brings the player back to town, into the district the area's gate is in")
	_check(not is_instance_valid(old) and _all_alive(battle.entities) and _all_alive(battle.obstacles), "RETURN: the dungeon is freed and leaves nothing in the registry")
	_check(player.get_parent() == back.world and player.arena == back.arena and player.global_position.distance_to(back.arrival_at_portal(first.id)) <= 0.01,
		"RETURN: the player stands in front of the gate leading to that area")
	_check(battle.entities.size() == 1 and battle.obstacles.size() == _map_obstacles(town).size(), "RETURN: only the player and the town's terrain are left")
	_check(game.camera.global_position.distance_to(back.center) < 0.01 and game.cleared_rank(target.id) == 1, "RETURN: the camera is centred on that district, the clear record survives")
	await _step(20)
	_check(game.place == town and not game.transitioning and not game.world_map_open, "RETURN: standing in front of the gate does not bounce the player back")

	# --- 再按 N: 还记着上次的地牢, 难度默认停在刚解锁的第二档; Enter 进去就是它
	await _press("toggle_world_map")
	_check(map.is_open() and map.selected_dungeon() == target and map.selected_difficulty() == expert,
		"MAP: reopened, the map remembers the dungeon and defaults to the difficulty just unlocked")
	await _mouse_click(map.enter_button().get_global_rect().get_center())
	await _settle(main)
	d = _dungeon(main)
	_check(d != null and d.def == target and d.difficulty == expert and game.area == first, "DUNGEON: Enter goes in on the unlocked difficulty")
	await game.enter_town()
	await _settle(main)
	_check(not is_instance_valid(d) and game.place is PlaceMap and not player.input_locked, "RETURN: enter_town works from a dungeon entered on any difficulty")

	# --- 其它区域的门: 各自打开大地图并选中自己(不算进了那个区域); Esc 关掉之后站在门洞里不会再触发
	var others_ok := true
	for i in range(1, areas.size()):
		var district := _district_of_gate(game.place as PlaceMap, areas[i].id)
		(game.place as PlaceMap).jump_to(district.cell)
		await _step(2)
		var entered: bool = await _walk_into_portal(main, district.portals[0])
		others_ok = others_ok and entered and map.is_open() and map.selected_area() == areas[i] and map.selected_dungeon() == areas[i].dungeons[0]
		others_ok = others_ok and game.area == first and game.place is PlaceMap
		await _press("ui_cancel")
		others_ok = others_ok and not map.is_open() and not game.world_map_open and not player.input_locked
		await _step(10)
		others_ok = others_ok and not map.is_open() and not game.transitioning
	_check(others_ok, "GATES: every other area's gate opens the map on that area; Esc closes it without re-triggering")
	await _drop(main)

# ---------------------------------------------------------------- 多街区的城镇
## 城镇由几个街区组成, 街区之间像地牢的房间一样相通, 但不一定要有门:
##   - 每块场地正好一屏宽, 纵深各不相同(前沿都在同一高度)
##   - 走出开放的边缘 -> 换到相邻的街区, 镜头滑过去; 横向保留纵深, 纵向保留横向位置, 新场地更浅时落点夹在它的地面里
##   - 没有出口的边缘走不出去; 街区一直都在, 换街区不会在登记表里留下东西
## 黑屏过渡和门通向哪里见 _test_flow, 这一段只管街区之间。
func _test_town() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var battle: BattleSpace = main.get_node("Battle")
	var hud := main.get_node("HUD")
	var town := game.place as PlaceMap
	var def := TownDB.start_town()
	var changes: Array = []
	town.place_changed.connect(func(c: Vector2i, _p: Place) -> void: changes.append(c))
	var went := false

	# --- 布局: 连通; 每块一屏宽、前沿同高、纵深按定义各不相同; 出口成对
	_check(town.def == def and def.layout.is_fully_connected(), "DISTRICTS: the town is a connected map of districts (%d)" % def.places.size())
	_check(town.places.size() == def.places.size() and town.places.size() >= 3, "DISTRICTS: every district of the definition is built")
	var geometry_ok := true
	var depths := {}
	for p in town.places:
		var r := p.arena.ground_rect()
		# 前沿按场地局部坐标比(不在第 0 行的场地整体上下错开一屏的整数倍)
		geometry_ok = geometry_ok and r.size.x == Place.SIZE.x and r.end.y == p.position.y + Place.FRONT_Y and r.size.y == p.def.depth
		geometry_ok = geometry_ok and p.position == Vector2(p.cell) * Place.SIZE and p.cell == p.def.cell
		depths[p.def.depth] = true
	_check(geometry_ok, "DISTRICTS: every district is one screen wide with its front edge at the same height, and as deep as defined")
	_check(depths.size() >= 2, "DISTRICTS: the districts differ in depth  %s" % [depths.keys()])
	var exits_ok := true
	var open_edges := 0
	for p in town.places:
		for e in p.def.exits:
			var n := town.place_at(DungeonLayout.step(p.cell, e.dir))
			exits_ok = exits_ok and n != null and n.def.has_exit(DungeonLayout.opposite(e.dir))
			exits_ok = exits_ok and p.arena.has_door(e.dir) and p.arena.door_open(e.dir) and p.arena.is_open_edge(e.dir) == e.is_open()
			if n != null:
				exits_ok = exits_ok and n.arena.is_open_edge(DungeonLayout.opposite(e.dir)) == e.is_open()
		for dir: int in DungeonLayout.DIRS:
			if p.arena.is_open_edge(dir):
				open_edges += 1
	_check(exits_ok, "DISTRICTS: every exit leads to a neighbour with the matching exit back")
	_check(open_edges > 0, "DISTRICTS: %d edges are open streets without a doorway" % open_edges)
	# 远山衔接: 一样深的相邻场地之间互相延伸(镜头滑过去时交界处接得上); 深度不同的不延伸(会盖住对方的地面)
	var east := town.place_at(DungeonLayout.step(town.cell, DungeonLayout.Dir.RIGHT))
	var west := town.place_at(DungeonLayout.step(town.cell, DungeonLayout.Dir.LEFT))
	_check(east.arena.position.y == town.current.arena.position.y and west.arena.position.y > town.current.arena.position.y
		and town.current.arena.hills_bleed_right == Arena.HILLS_BLEED and east.arena.hills_bleed_left == Arena.HILLS_BLEED
		and town.current.arena.hills_bleed_left == 0.0 and west.arena.hills_bleed_right == 0.0,
		"DISTRICTS: the hills run on into the equally deep neighbour, not into the shallower one")

	# --- 开局: 在开局的街区; 登记表里是所有街区的东西
	var start := town.current
	_check(town.cell == def.layout.start_cell and start.def.cell == town.cell and town.visited == {town.cell: true}, "START: the player begins in the town's start district")
	_check(player.get_parent() == start.world and player.arena == start.arena and game.camera.global_position.distance_to(start.center) < 0.01, "START: the player and the camera are in the start district")
	_check(battle.entities.size() == 1 and battle.obstacles.size() == _map_obstacles(town).size(), "START: all the town's terrain is registered, the player is the only entity")
	_check(hud.current_subtitle() == "TOWN  ·  " + start.def.display_name, "START: the HUD names the start district")

	# --- 走出右边的开放边缘 -> 右边那个街区: 落点在左边里侧, 纵深保留; 滑动期间锁输入; 旧的街区还在
	went = await _walk_into_door(main, DungeonLayout.Dir.RIGHT, Vector2(1200, 450))
	_check(went and east != null and town.transitioning and player.input_locked and town.cell == east.cell and town.current == east,
		"SLIDE: walking off the open right edge starts the change to the district on the right, input locked meanwhile")
	_check(east != null and player.get_parent() == east.world and player.arena == east.arena and player.global_position.distance_to(east.to_global(Vector2(72.0, 450.0))) <= 0.01,
		"SLIDE: the player lands just inside the new district's left edge, at the same depth")
	var mid_x := game.camera.global_position.x
	_check(mid_x >= start.center.x - 0.01 and mid_x <= east.center.x, "SLIDE: the camera is on its way to the new district")
	while town.transitioning:
		await get_tree().physics_frame
	await _step(2)
	_check(not town.transitioning and not player.input_locked and game.camera.global_position.distance_to(east.center) < 0.01, "SLIDE: the camera settles on the new district and input is unlocked")
	_check(changes == [east.cell] and town.visited == {start.cell: true, east.cell: true}, "SLIDE: place_changed fired once, both districts count as visited")
	_check(is_instance_valid(start) and _all_alive(battle.obstacles) and battle.obstacles.size() == _map_obstacles(town).size(), "SLIDE: the old district stays alive, nothing in the registry went stale")
	_check(hud.current_subtitle() == "TOWN  ·  " + east.def.display_name, "SLIDE: the HUD names the new district")

	# --- 走回左边 -> 回到开局的街区: 落点在它右边里侧
	went = await _walk_into_door(main, DungeonLayout.Dir.LEFT, Vector2(60, 500))
	_check(went and town.cell == start.cell and player.global_position.distance_to(start.to_global(Vector2(Place.SIZE.x - 72.0, 500.0))) <= 0.01,
		"BACK: walking off the left edge returns to the start district, just inside its right edge")
	while town.transitioning:
		await get_tree().physics_frame
	await _step(2)

	# --- 深度不同: 左边那个街区比广场浅。贴着广场上沿走出去, 落点夹在它的地面里(离上沿 EDGE_MARGIN)
	var west_top := west.arena.ground_rect().position.y
	went = await _walk_into_door(main, DungeonLayout.Dir.LEFT, Vector2(60, start.arena.ground_rect().position.y + 10.0))
	_check(went and town.cell == west.cell and player.global_position.distance_to(west.to_global(Vector2(Place.SIZE.x - 72.0, west_top + Place.EDGE_MARGIN))) <= 0.01,
		"DEPTH: arriving in a shallower district, the landing spot is clamped into its ground")
	while town.transitioning:
		await get_tree().physics_frame
	await _step(2)
	_check(west.arena.ground_rect().has_point(player.global_position) and not town.transitioning and not player.input_locked, "DEPTH: the player stands on the shallower district's ground, in control")

	# --- 纵向: 从广场南边的台阶下去 -> 南边的街区, 再从它的北门(拱门)走回来
	var south := town.place_at(DungeonLayout.step(start.cell, DungeonLayout.Dir.DOWN))
	town.jump_to(start.cell)
	await _step(2)
	went = await _walk_into_door(main, DungeonLayout.Dir.DOWN, Vector2(640, 540))
	_check(went and town.cell == south.cell and south.arena.has_door(DungeonLayout.Dir.UP) and not south.arena.is_open_edge(DungeonLayout.Dir.UP),
		"STEPS: walking down the front steps leads to the district below, whose way back is a doorway")
	_check(player.global_position.distance_to(south.arena.ground_rect().position + Vector2(640.0, 72.0)) <= 0.01,
		"STEPS: the player lands just inside that district's back doorway, at the same lateral position")
	while town.transitioning:
		await get_tree().physics_frame
	await _step(2)
	went = await _walk_into_door(main, DungeonLayout.Dir.UP, Vector2(640, 440))
	_check(went and town.cell == start.cell and player.global_position.distance_to(start.to_global(Vector2(640.0, Place.FRONT_Y - 72.0))) <= 0.01,
		"STEPS: walking up through the back doorway returns to the steps of the district above")
	while town.transitioning:
		await get_tree().physics_frame
	await _step(2)

	# --- 没有出口的边缘: 在左边的街区朝左走, 走不出地面
	town.jump_to(west.cell)
	await _step(2)
	went = await _walk_into_door(main, DungeonLayout.Dir.LEFT, Vector2(60, 500))
	_check(not went and town.cell == west.cell and not town.transitioning and west.arena.ground_rect().has_point(player.global_position),
		"CLOSED EDGE: an edge without an exit cannot be walked through")
	await _step(2)

	# --- jump_to: 玩家 / 镜头 / HUD 一起过去
	var north := town.place_at(start.cell + Vector2i(0, -1))
	town.jump_to(north.cell)
	await _step(2)
	_check(town.cell == north.cell and player.get_parent() == north.world and player.global_position.distance_to(north.spawn_point()) <= 0.01
		and game.camera.global_position.distance_to(north.center) < 0.01, "JUMP: jump_to moves the player and the camera to a district")
	_check(town.visited.has(north.cell) and hud.current_subtitle() == "TOWN  ·  " + north.def.display_name, "JUMP: the district counts as visited, the HUD follows")
	await _drop(main)

# ---------------------------------------------------------------- 城镇小地图
## 小地图的连线里有没有 a <-> b 这一条(open = 它该不该是开放的街道)
func _has_link(links: Array, a: Vector2i, b: Vector2i, open: bool) -> bool:
	for l: Dictionary in links:
		if (l["from"] == a and l["to"] == b) or (l["from"] == b and l["to"] == a):
			return l["open"] == open
	return false

## 右上角的城镇小地图(TownMap, 画在 HUD 的面板里): 和地牢的状态面板互斥; 街区的方块按格子摆、连线 = 两边都有出口才走得通、
## 当前的高亮、门 / 商店的记号、鼠标停上去看名字和里面有什么; 换街区 / 换语言 / 换地点的时候跟着换
func _test_town_map() -> void:
	var main := await _spawn()
	var game := _game(main)
	var hud := main.get_node("HUD")
	var town := game.place as PlaceMap
	var town_id := town.get_instance_id()
	var tm: TownMap = hud.town_map()
	var items: CanvasLayer = main.get_node("ItemUI")
	# 鼠标先挪到屏幕外面: 前面的测试停在哪儿它就还在哪儿
	await _mouse_move(Vector2(-200.0, -200.0))
	await _step(2)
	var square := town.place_at(Vector2i.ZERO)
	var square_def: GameData.PlaceDef = TownDB.start_town().place_at(Vector2i.ZERO)
	var west := town.place_at(Vector2i(-1, 0))
	var east := town.place_at(Vector2i(1, 0))
	var north := town.place_at(Vector2i(0, -1))
	var south := town.place_at(Vector2i(0, 1))
	var square_info := PackedStringArray(["Market Square"])
	var west_info := PackedStringArray(["West Lane", "Gate   Grand Woods", "Shop   Forge"])

	# --- 面板: 城镇里右上角是它, 地牢的状态面板藏着; 贴着右上角; 底边在物品栏窗口(顶在 y = 294)的上面; 不压左上角的说明面板
	var panel: Rect2 = hud.town_panel().get_global_rect()
	var help: Rect2 = hud._help.get_parent().get_global_rect()
	_check(hud.town_panel().visible and not hud.status_panel().visible and tm.map == town and tm.focus() == square,
		"TOWN MAP: in town the top-right corner shows the town map panel in place of the dungeon status panel, focused on the player's district")
	_check(is_equal_approx(panel.end.x, 1264.0) and is_equal_approx(panel.position.y, 16.0) and is_equal_approx(panel.size.x, 220.0),
		"TOWN MAP: the panel sits in the top-right corner, 16 px from the right edge and from the top, 220 wide  [%s]" % str(panel))
	_check(panel.end.y <= 282.0 and not panel.intersects(help), "TOWN MAP: the panel ends above the inventory window's top edge (y = 294), clear of the help panel  [bottom %.0f]" % panel.end.y)
	await _press("toggle_inventory")
	var inventory: Rect2 = items._window.get_global_rect()
	_check(items.is_open() and is_equal_approx(inventory.position.y, 294.0) and not panel.intersects(inventory), "TOWN MAP: with the inventory window open the two do not overlap  [panel %s, inventory %s]" % [str(panel), str(inventory)])
	await _press("toggle_inventory")
	await _step(1)
	_check(not items.is_open(), "TOWN MAP: the inventory window is closed again")

	# --- 标题 = 城镇的名字; 小地图下面写当前街区的名字, 再写它里面有什么(广场既没有门也没有商店: 只有名字)
	_check(hud._town_title.text == "ELMSFORD" and hud.town_info_texts() == square_info,
		"TOWN MAP: the panel is titled after the town; under the map it names the current district, which has neither a gate nor a shop  [%s]" % str(hud.town_info_texts()))

	# --- 方块: 一个街区一个, 一样大的正方形, 按格子摆(上下的街区在上下的行里, 左右的在左右); 全在小地图的范围内、互不重叠;
	#      人物只到过广场, 五个街区却都有方块(城镇小地图没有"走过才亮")
	var rs: Rect2 = tm.cell_rect(square.cell)
	var rw: Rect2 = tm.cell_rect(west.cell)
	var boxes_ok := rs.size.is_equal_approx(Vector2(36.0, 36.0)) and town.visited.size() == 1
	var inside := true
	var apart := true
	var rects: Array[Rect2] = []
	for p in town.places:
		var r: Rect2 = tm.cell_rect(p.cell)
		boxes_ok = boxes_ok and r.size.is_equal_approx(rs.size)
		inside = inside and Rect2(Vector2.ZERO, tm.size).encloses(r)
		for other in rects:
			apart = apart and not other.intersects(r)
		rects.append(r)
	_check(boxes_ok and inside and apart and rects.size() == 5, "TOWN MAP: from the start every district (5) has a square box (36 px), all inside the map and none overlapping  [%s]" % str(rects))
	_check(tm.cell_rect(north.cell).end.y <= rs.position.y and tm.cell_rect(south.cell).position.y >= rs.end.y and rw.end.x <= rs.position.x
		and tm.cell_rect(east.cell).position.x >= rs.end.x and is_equal_approx(rw.get_center().y, rs.get_center().y) and is_equal_approx(tm.cell_rect(north.cell).get_center().x, rs.get_center().x),
		"TOWN MAP: the boxes are laid out like the districts themselves - north above the square, south below it, west and east beside it")
	# 整个城镇在小地图里居中: 192 宽里放 3 x 36 + 2 x 8 = 124, 两边各留 34; 124 高正好填满
	_check(absf(rw.position.x - 34.0) <= 0.5 and absf(tm.size.x - tm.cell_rect(east.cell).end.x - 34.0) <= 0.5 and absf(tm.cell_rect(north.cell).position.y) <= 0.5
		and absf(tm.size.y - tm.cell_rect(south.cell).end.y) <= 0.5,
		"TOWN MAP: the whole town sits centred in the map (34 px to spare on either side, the rows filling its height)  [left %.0f, right %.0f, map %s]" % [rw.position.x, tm.size.x - tm.cell_rect(east.cell).end.x, str(tm.size)])

	# --- 连线 = 走得通: 两边都有出口才连。广场和四个街区都通(左右是开放的街道 = 粗线, 上下的门洞 / 台阶 = 细线);
	#      每一个方向上"走得通"和"画了连线"说的是同一回事
	var links := tm.links()
	_check(links.size() == 4 and _has_link(links, square.cell, west.cell, true) and _has_link(links, square.cell, east.cell, true)
		and _has_link(links, square.cell, north.cell, false) and _has_link(links, square.cell, south.cell, false),
		"TOWN MAP: the five districts are linked the way they can be walked - open streets to the west and east, doorways north and south  [%s]" % str(links))
	var walk_ok := not town.can_walk(west.cell, DungeonLayout.Dir.UP) and not town.can_walk(east.cell, DungeonLayout.Dir.RIGHT) and not town.can_walk(north.cell, DungeonLayout.Dir.LEFT)
	for p in town.places:
		for dir: int in DungeonLayout.DIRS:
			var n := town.place_at(DungeonLayout.step(p.cell, dir))
			var both := n != null and p.def.has_exit(dir) and n.def.has_exit(DungeonLayout.opposite(dir))
			walk_ok = walk_ok and town.can_walk(p.cell, dir) == both
			walk_ok = walk_ok and town.can_walk(p.cell, dir) == _has_link(links, p.cell, DungeonLayout.step(p.cell, dir), p.arena.is_open_edge(dir))
	_check(walk_ok, "TOWN MAP: can_walk needs a district on the far side AND exits on both sides, and every walkable pair is drawn as a link (no others)")

	# --- 街区里有什么: 门(和它通向的区域)、商店(和店员开的哪家店); 没有功能的 NPC(卫兵)不算
	var we := tm.entries(west)
	var ee := tm.entries(east)
	var ne := tm.entries(north)
	var se := tm.entries(south)
	_check(we.size() == 2 and we[0]["kind"] == TownMap.EntryKind.GATE and we[0]["area"].id == "grand_woods"
		and we[1]["kind"] == TownMap.EntryKind.SHOP and we[1]["shop"].id == "forge" and west.keepers().size() == 1 and west.keepers()[0].label == "Blacksmith",
		"TOWN MAP: West Lane holds the gate to Grand Woods and the blacksmith's forge, in that order  [%d]" % we.size())
	var others_ok := tm.entries(square).is_empty() and square.keepers().is_empty()
	others_ok = others_ok and ee.size() == 1 and ee[0]["kind"] == TownMap.EntryKind.GATE and ee[0]["area"].id == "sky_tower"
	others_ok = others_ok and ne.size() == 1 and ne[0]["kind"] == TownMap.EntryKind.GATE and ne[0]["area"].id == "black_marsh"
	others_ok = others_ok and se.size() == 1 and se[0]["kind"] == TownMap.EntryKind.SHOP and se[0]["shop"].display_name == "General Store"
	_check(others_ok, "TOWN MAP: the East Gate and the North Quarter each hold a gate, the South Street the general store, the Market Square nothing (its guard NPC is no keeper)")
	_check(TownMap.entry_text({"kind": TownMap.EntryKind.GATE, "area": WorldDB.area("grand_woods")}) == "Gate   Grand Woods"
		and TownMap.entry_text({"kind": TownMap.EntryKind.SHOP, "shop": ShopDB.shop("forge")}) == "Shop   Forge",
		"TOWN MAP: each entry reads as one line - 'Gate   <region>' / 'Shop   <shop>'")

	# --- 记号的位置: 门在方块的上沿(后墙脚下)、商店在下沿, 都在方块里; 横向位置和它在街区里的真实位置成比例
	#      (西巷的门在街区正中, 铁匠站在离左边 250 / 1280 的地方)
	if we.size() == 2:
		var gate_at: Vector2 = tm.marker_at(west, we[0])
		var shop_at: Vector2 = tm.marker_at(west, we[1])
		var gate_x: float = (gate_at.x - rw.position.x) / rw.size.x
		var shop_x: float = (shop_at.x - rw.position.x) / rw.size.x
		_check(absf(gate_at.y - (rw.position.y + 7.0)) <= 0.01 and absf(shop_at.y - (rw.end.y - 7.0)) <= 0.01 and rw.has_point(gate_at) and rw.has_point(shop_at)
			and shop_at.y - gate_at.y >= 20.0,
			"TOWN MAP: the gate's marker sits on the top edge of its box, the shop's on the bottom edge  [gate y %.0f, shop y %.0f, box %s]" % [gate_at.y, shop_at.y, str(rw)])
		_check(absf(gate_x - 0.5) <= 0.01 and absf(shop_x - 250.0 / 1280.0) <= 0.01, "TOWN MAP: a marker is drawn at the same lateral spot as the thing it stands for  [gate %.2f, shop %.3f]" % [gate_x, shop_x])
	else:
		_check(false, "TOWN MAP: West Lane's entries are exactly its gate and its shop, so the markers can be checked  [%d]" % we.size())

	# --- 鼠标停在西巷的方块上: 它成了焦点, 面板下面写它的名字和里面有什么; 人物没动。停在方块之间的缝里 = 没停在街区上:
	#      焦点回到人物所在的街区。鼠标在街区之间挪的时候面板的高度不变
	var h0: float = panel.size.y
	await _mouse_move(tm.global_position + rw.get_center())
	await _step(2)
	_check(tm.hovered() == west and tm.focus() == west and town.cell == square.cell and hud.town_info_texts() == west_info,
		"TOWN MAP: hovering a district's box makes it the map's focus - its name and what it holds are written under the map - without moving the player  [%s]" % str(hud.town_info_texts()))
	# 那几行的颜色: 门的一行用门的颜色, 商店的一行金色
	var rows: Array = hud._town_info.get_children()
	_check(rows.size() == 2 and rows[0].get_theme_color("font_color") == Portal.COLOR and rows[1].get_theme_color("font_color") == UiKit.KEY,
		"TOWN MAP: the gate's line is written in the gate's colour, the shop's line in gold")
	# 重写那几行的时候旧的几行马上挪走, 不等到帧末: 同一帧里数, 容器里只有新的几行(不然这一帧的排版里新旧两套都在, 面板闪一下)
	hud._set_town_info(north)
	hud._set_town_info(west)
	_check(hud._town_info.get_child_count() == 2 and hud.town_info_texts() == west_info, "TOWN MAP: rewriting the lines leaves no stale rows in their container in that same frame")
	var h_west: float = hud.town_panel().size.y
	await _mouse_move(tm.global_position + tm.cell_rect(north.cell).get_center())
	await _step(2)
	_check(tm.hovered() == north and hud.town_info_texts() == PackedStringArray(["North Quarter", "Gate   Black Marsh"])
		and is_equal_approx(h_west, h0) and is_equal_approx(hud.town_panel().size.y, h0),
		"TOWN MAP: hovering another district swaps the text to it, and the panel keeps its height  [%s]" % str(hud.town_info_texts()))
	await _mouse_move(tm.global_position + rs.end + Vector2(4.0, 4.0))
	await _step(2)
	_check(tm.hovered() == null and tm.focus() == square and hud.town_info_texts() == square_info,
		"TOWN MAP: the mouse off every box (in the gap between four) leaves the focus on the player's district")

	# --- 换街区: 鼠标不在小地图上, 人物到了哪个街区, 焦点 / 文字就是哪个街区的
	await _mouse_move(Vector2(-200.0, -200.0))
	town.jump_to(west.cell)
	await _step(2)
	_check(tm.hovered() == null and tm.focus() == west and hud.town_info_texts() == west_info and town.visited.size() == 2, "TOWN MAP: moving to a district makes it the focus while the mouse is off the map")
	town.jump_to(square.cell)
	await _step(2)
	_check(tm.focus() == square and hud.town_info_texts() == square_info, "TOWN MAP: ...and moving back swaps the text back")

	# --- 换语言: 标题 / 街区名 / 那几行都跟着换
	await _mouse_move(tm.global_position + rw.get_center())
	I18n.set_locale("zh_CN")
	await _step(2)
	var zh: bool = hud._town_title.text == "榆渡镇" and hud.town_info_texts() == PackedStringArray(["西巷", "城门   大森林", "商店   铁匠铺"])
	I18n.set_locale("en")
	await _step(2)
	_check(zh and hud.town_info_texts() == west_info, "TOWN MAP: the panel follows a language switch - title, district name and the lines - and back")
	await _mouse_move(Vector2(-200.0, -200.0))
	await _step(2)

	# --- 进地牢: 面板藏起来, 换成状态面板; 回城: 面板回来, 接的是新的城镇(Game 每次换地点都整个换掉 PlaceMap)
	await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	await _step(2)
	_check(not hud.town_panel().visible and hud.status_panel().visible and tm.map == null and tm.focus() == null and tm.links().is_empty(),
		"TOWN MAP: in a dungeon the town map panel hides and the status panel takes the corner back")
	await game.enter_town()
	await _step(2)
	var back := game.place as PlaceMap
	_check(back.get_instance_id() != town_id and hud.town_panel().visible and not hud.status_panel().visible and tm.map == back
		and hud.town_info_texts() == PackedStringArray([back.current.def.display_name]) and back.current.def == square_def,
		"TOWN MAP: back in town the panel returns, bound to the new town  [%s]" % str(hud.town_info_texts()))

	# --- 另摆一张地图: 相邻的街区不一定走得通, 只有一边有出口的不连线, 对角的更不算
	#      a(0,0)  b(1,0)     a -> b: 只有 a 有右边的出口, 走不过去     a <-> c: 两边都有(门洞), 细线
	#      c(0,1)  d(1,1)     d -> b: 只有 d 有上的出口, 走不过去     c <-> d: 两边都有(开放的街道), 粗线
	var a := GameData.PlaceDef.new("probe_a", "A")
	a.exits = [GameData.ExitDef.new(DungeonLayout.Dir.RIGHT), GameData.ExitDef.new(DungeonLayout.Dir.DOWN)]
	var b := GameData.PlaceDef.new("probe_b", "B", Vector2i(1, 0))
	var c := GameData.PlaceDef.new("probe_c", "C", Vector2i(0, 1))
	c.exits = [GameData.ExitDef.new(DungeonLayout.Dir.UP), GameData.ExitDef.new(DungeonLayout.Dir.RIGHT, GameData.ExitDef.Style.OPEN)]
	var d := GameData.PlaceDef.new("probe_d", "D", Vector2i(1, 1))
	d.exits = [GameData.ExitDef.new(DungeonLayout.Dir.UP), GameData.ExitDef.new(DungeonLayout.Dir.LEFT, GameData.ExitDef.Style.OPEN)]
	# 配坏的东西不列: 通向世界地图里没有的区域的门、开着配置里没有的商店的 NPC(算不上店员)
	b.portals = [GameData.PortalDef.new(0, "nowhere")]
	d.props = [{"kind": "npc", "at": Vector2(640.0, 548.0), "label": "Ghost", "shop": "no_such_shop"}]
	var probe_places: Array[GameData.PlaceDef] = [a, b, c, d]
	var custom := GameData.MapDef.new("probe_town", "Probe Town")
	custom.set_places(probe_places, a.cell)
	back.build(custom, a.cell)
	await _step(2)
	var pb := back.place_at(b.cell)
	var pc := back.place_at(c.cell)
	var pd := back.place_at(d.cell)
	var cl := tm.links()
	_check(cl.size() == 2 and _has_link(cl, a.cell, c.cell, false) and _has_link(cl, c.cell, d.cell, true),
		"TOWN MAP: on a map whose districts touch without being walkable, only the pairs joined from both sides are linked  [%s]" % str(cl))
	_check(not back.can_walk(a.cell, DungeonLayout.Dir.RIGHT) and not back.can_walk(b.cell, DungeonLayout.Dir.LEFT) and not back.can_walk(b.cell, DungeonLayout.Dir.DOWN)
		and not back.can_walk(d.cell, DungeonLayout.Dir.UP) and back.can_walk(a.cell, DungeonLayout.Dir.DOWN) and back.can_walk(c.cell, DungeonLayout.Dir.UP)
		and back.can_walk(c.cell, DungeonLayout.Dir.RIGHT) and back.can_walk(d.cell, DungeonLayout.Dir.LEFT),
		"TOWN MAP: an exit with none on the other side leads nowhere - from either end of the pair")
	_check(not back.can_walk(a.cell, DungeonLayout.Dir.LEFT) and not back.can_walk(a.cell, DungeonLayout.Dir.UP) and not back.can_walk(b.cell, DungeonLayout.Dir.RIGHT),
		"TOWN MAP: an edge with no district beyond it cannot be walked through either")
	# 左边那格外还有一个街区: 只看那边的话会去读一个不存在的街区的定义。
	# (规则坏在这里时是一个脚本错误: bool 函数出了错, 调用的一方拿到的还是 false, 这条检查照常过——变异检查按日志里的 SCRIPT ERROR 算红)
	_check(not back.can_walk(Vector2i(-1, 0), DungeonLayout.Dir.RIGHT) and not back.can_walk(Vector2i(5, 5), DungeonLayout.Dir.RIGHT),
		"TOWN MAP: a cell that is no district at all leads nowhere, even with a district beyond it")
	_check(tm.map == back and tm.focus() == back.place_at(a.cell) and hud.town_info_texts() == PackedStringArray(["A"]) and hud._town_title.text == "PROBE TOWN"
		and tm.entries(pb).is_empty() and tm.entries(pd).is_empty() and pb.keepers().is_empty() and pd.keepers().is_empty(),
		"TOWN MAP: the rebuilt map shows its new districts; a gate to a region the world map does not know and an NPC whose shop is not in the config are not listed")
	# 走进 c: 镜头还在滑, 方块的高亮和文字已经是 c 的了
	var went := await _walk_into_door(main, DungeonLayout.Dir.DOWN, Vector2(640.0, 540.0))
	await _step(1)   # 小地图在 _process 里发现换了街区: 等它跑过这一帧(镜头滑完要 0.3 秒)
	_check(went and back.transitioning and tm.focus() == pc and hud.town_info_texts() == PackedStringArray(["C"]),
		"TOWN MAP: stepping into the next district switches the highlight and the text at once, before the camera finishes sliding")
	while back.transitioning:
		await get_tree().physics_frame
	await _step(2)

	# --- 比小地图还大的城镇(4 x 4): 方块跟着缩小((192 - 3 x 8) / 4 和 (124 - 3 x 8) / 4 里小的那个 = 25), 还是全在范围内
	var big_places: Array[GameData.PlaceDef] = []
	for y in 4:
		for x in 4:
			big_places.append(GameData.PlaceDef.new("big_%d_%d" % [x, y], "B", Vector2i(x, y)))
	var big := GameData.MapDef.new("big_town", "Big Town")
	big.set_places(big_places, Vector2i.ZERO)
	back.build(big, Vector2i.ZERO)
	await _step(2)
	var big_ok := is_equal_approx(tm.cell_rect(Vector2i.ZERO).size.x, 25.0) and back.places.size() == 16
	for p in back.places:
		var r: Rect2 = tm.cell_rect(p.cell)
		big_ok = big_ok and r.size.is_equal_approx(Vector2(25.0, 25.0)) and Rect2(Vector2.ZERO, tm.size).encloses(r)
	var last: Rect2 = tm.cell_rect(Vector2i(3, 3))
	_check(big_ok and last.position.x >= 30.0 and last.end.x <= 162.0 and absf(last.end.y - 124.0) <= 0.5,
		"TOWN MAP: a town bigger than the map shrinks its boxes (4 x 4 -> 25 px): 124 tall fills the height, 124 wide sits centred  [last %s, map %s]" % [str(last), str(tm.size)])
	await _drop(main)

# ---------------------------------------------------------------- 地牢的等级
## 地牢定义里的推荐等级会加强房间里的怪物; 1 级的地牢和原来一样。
func _test_monster_level() -> void:
	var main := await _spawn()
	var game := _game(main)
	await game.enter_dungeon(_make_dungeon("t1", "Lv1", 1, 9, Vector2i(4, 4)), DungeonLayout.from_cells(CROSS, START, BOSS))
	var weak := await _monsters_of_a_room(main)
	var weak_ok := not weak.is_empty()
	for m in weak:
		weak_ok = weak_ok and (m.max_hp == 30 or m.max_hp == 100 or m.max_hp == 320) and (m.attack.damage == 6 or m.attack.damage == 18 or m.attack.damage == 24)
	_check(weak_ok, "LEVEL: a Lv.1 dungeon keeps the monsters' base stats")
	await game.enter_dungeon(_make_dungeon("t5", "Lv5", 5, 9, Vector2i(4, 4)), DungeonLayout.from_cells(CROSS, START, BOSS))
	var strong := await _monsters_of_a_room(main)
	var strong_ok := not strong.is_empty()
	var sample := ""
	for m in strong:
		strong_ok = strong_ok and m.max_hp >= 60 and m.attack.damage >= 10
		sample += "%s hp %d dmg %d; " % [m.display_name, m.max_hp, m.attack.damage]
	_check(strong_ok, "LEVEL: a Lv.5 dungeon doubles the monsters' HP and raises their damage  [%s]" % sample)
	# 怪物表里的原数据没有被改: 现在重新生成一只, 还是表里的数值
	var fresh := MonsterDB.spawn("slime")
	var base_ok: bool = fresh.max_hp == 30 and fresh.attack.damage == 6 and MonsterDB.monster("slime").hp == 30
	fresh.free()
	_check(base_ok, "LEVEL: the monster table's own data is untouched")
	await _drop(main)

## 找当前地牢里第一个有怪物的房间(跳过去), 返回房间里的怪物
func _monsters_of_a_room(main: Node2D) -> Array[Monster]:
	var d := _dungeon(main)
	for c in d.layout.cells:
		if c == d.layout.start_cell:
			continue
		d.jump_to(c)
		await _step(2)
		if d.room.live_monster_count() > 0:
			return d.room.monsters
	var none: Array[Monster] = []
	return none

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

# ---------------------------------------------------------------- 死着换地点
## 死在地牢里的时候换地点(再来一次 / 回城): 过来时立刻满血复活;
## 1.6 秒之后原本的"在进入房间的位置复活"不会再触发一次(不会把玩家拽回去)。
func _test_dead_return() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	# 死了 -> 再来一次: 在新地牢的起点房里复活
	await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	player.die()
	await _step(5)
	_check(player.is_dead(), "DEAD RETURN: the player dies in the dungeon")
	await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	_check(not player.is_dead() and player.hp == player.max_hp and player.global_position.distance_to(_at(main, Vector2(640, 464))) <= 0.01,
		"DEAD RETURN: starting a new run revives the player in its start room")
	player.global_position = _at(main, Vector2(400, 416))
	await _step(110)
	_check(not player.is_dead() and player.global_position.distance_to(_at(main, Vector2(400, 416))) <= 0.01,
		"DEAD RETURN: the delayed respawn does not fire a second time (the player is not pulled back)")
	# 死了 -> 回城
	player.die()
	await _step(5)
	await game.enter_town()
	var town := game.place as PlaceMap
	_check(town != null and not player.is_dead() and player.hp == player.max_hp and player.get_parent() == town.current.world, "DEAD RETURN: arriving in town revives the player")
	await _step(110)
	_check(not player.is_dead() and game.place == town, "DEAD RETURN: nothing else happens afterwards")
	await _drop(main)

# ---------------------------------------------------------------- 世界地图配置
## data/world.json 能读出来, 而且每一项都写得对; 城镇里每个区域正好一扇门; 写错的地方 WorldDB 会报出来
func _test_world_config() -> void:
	WorldDB.ensure_loaded()
	_check(WorldDB.errors.is_empty(), "WORLD CONFIG: world.json loads without errors  %s" % str(WorldDB.errors))
	# 难度: 至少两档, 从 0 往上编号, id 不重复; 越往后越难(等级 / 生命 / 攻击都不比前一档低); 第一档什么都不加
	var diffs := WorldDB.difficulties()
	var count_ok := diffs.size() >= 2 and WorldDB.difficulty_count() == diffs.size()
	var fields_ok := true
	var ids := {}
	for i in diffs.size():
		var d: GameData.DifficultyDef = diffs[i]
		count_ok = count_ok and d == WorldDB.difficulty(i) and d.index == i and not ids.has(d.id)
		ids[d.id] = true
		fields_ok = fields_ok and d.id != "" and d.display_name != "" and d.level_bonus >= 0 and d.hp > 0.0 and d.damage > 0.0 and d.exp > 0.0 and d.drops > 0.0
		if i > 0:
			var prev: GameData.DifficultyDef = diffs[i - 1]
			fields_ok = fields_ok and d.level_bonus >= prev.level_bonus and d.hp >= prev.hp and d.damage >= prev.damage
	_check(count_ok, "WORLD CONFIG: at least two difficulties, numbered from 0 up, with unique ids (%d)" % diffs.size())
	_check(fields_ok, "WORLD CONFIG: every difficulty has a name, and each is at least as hard as the one before it")
	_check(WorldDB.difficulty(-1) == null and WorldDB.difficulty(diffs.size()) == null, "WORLD CONFIG: there is no difficulty outside the list")
	_check(WorldDB.dungeon("forest_trail").elite_rooms == 1 and WorldDB.dungeon("forest_trail").event_rooms == 1 and WorldDB.dungeon("forest_trail").elites.size() == 1
		and WorldDB.dungeon("ancient_ruins").grid_size == Vector2i(14, 10),
		"WORLD CONFIG: elite / event room counts and elite spawns are read from the config, and so is a dungeon's grid")
	var lowest: GameData.DifficultyDef = diffs[0]
	_check(lowest.level_bonus == 0 and lowest.hp == 1.0 and lowest.damage == 1.0 and lowest.exp == 1.0 and lowest.drops == 1.0,
		"WORLD CONFIG: the lowest difficulty leaves the monsters, the exp and the drops as they are")

	# 区域: 画在地图里, 景物是认识的, 至少有一个地牢; 等级范围 = 它的地牢里最低 ~ 最高的等级; 城镇里正好一扇门通向它。
	# 地牢的 id 在所有区域里不能重, 按 id 找得到它和它所属的区域
	var areas := WorldDB.areas()
	var town := TownDB.start_town()
	var same := true
	var regions_ok := areas.size() >= 2
	var dungeon_count := 0
	ids = {}
	for a in areas:
		same = same and WorldDB.area(a.id) == a and a.display_name != ""
		regions_ok = regions_ok and a.at.x >= 0.0 and a.at.x <= 1.0 and a.at.y >= 0.0 and a.at.y <= 1.0 and WorldDB.TERRAINS.has(a.terrain)
		regions_ok = regions_ok and not a.dungeons.is_empty() and _gates_to(town, a.id) == 1
		var lo := -1
		var hi := -1
		for d in a.dungeons:
			dungeon_count += 1
			same = same and WorldDB.dungeon(d.id) == d and WorldDB.area_of(d.id) == a and not ids.has(d.id)
			same = same and d.display_name != "" and d.level >= 1 and d.room_count >= 1 and d.grid_size.x >= 1 and d.grid_size.y >= 1
			same = same and d.elite_rooms >= 0 and d.event_rooms >= 0 and d.elite_rooms + d.event_rooms <= d.room_count - 2
			for sp in d.elites:
				same = same and MonsterDB.has(sp.id)
			ids[d.id] = true
			lo = d.level if lo < 0 else mini(lo, d.level)
			hi = d.level if hi < 0 else maxi(hi, d.level)
		regions_ok = regions_ok and a.levels == Vector2i(lo, hi)
	_check(same and dungeon_count >= 6, "WORLD CONFIG: every area and dungeon is found by its id, dungeon ids are unique across areas, each with a name / level / room count (%d dungeons)" % dungeon_count)
	_check(regions_ok, "WORLD CONFIG: every area sits on the map with a known terrain and at least one dungeon; its level range covers its dungeons; the town has exactly one gate to it")
	var gates_ok := true
	for p in town.places:
		for portal in p.portals:
			gates_ok = gates_ok and WorldDB.area(portal.target_id) != null
	_check(gates_ok, "WORLD CONFIG: every gate in town leads to an area of the config")
	var d0: GameData.DungeonDef = areas[0].dungeons[0]
	_check(d0.monster_level(null) == d0.level and d0.monster_level(diffs[1]) == d0.level + diffs[1].level_bonus,
		"WORLD CONFIG: a dungeon's monster level is its level plus the difficulty's bonus")
	var room_word := "room" if d0.room_count == 1 else "rooms"   # 名词跟着数量变(I18n.n)
	_check(d0.describe() == "Lv.%d  ·  %d %s" % [d0.level, d0.room_count, room_word] and d0.describe(diffs[1]) == "Lv.%d  ·  %d %s  ·  %s" % [d0.level, d0.room_count, room_word, diffs[1].display_name.to_upper()],
		"WORLD CONFIG: a dungeon describes itself, with the difficulty's name when there is one")
	var dungeon_word := "dungeon" if areas[0].dungeons.size() == 1 else "dungeons"
	_check(areas[0].describe() == "Lv.%d ~ %d  ·  %d %s" % [areas[0].levels.x, areas[0].levels.y, areas[0].dungeons.size(), dungeon_word], "WORLD CONFIG: an area describes its level range and dungeon count")

	# 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	WorldDB._reset()
	WorldDB._parse({
		"difficulties": [
			{"id": "normal", "name": "Normal", "color": "#ffffff", "level": 0, "hp": 1.0, "damage": 1.0, "exp": 1.0, "drops": 1.0},
			{"id": "normal", "name": "Twice", "color": "blue", "level": -1, "hp": 0.0, "damage": -2.0, "exp": "x", "drops": true, "extra": 1},
			{"name": "No Id", "color": "#ffffff"},
			"junk",
		],
			"regions": [
				{"id": "woods", "name": "Woods", "at": [0.2, 1.4], "color": "#00ff00", "terrain": "desert", "dungeons": [
					{"id": "trail", "name": "Trail", "level": 1, "rooms": 6, "grid": [4, 3], "at": [-72, 4], "monsters": [{"id": "slime"}], "boss": "ogre_boss"},
					{"id": "trail", "name": "Twice", "level": 2, "rooms": 9},
					{"id": "bad_level", "name": "Bad", "level": 0, "rooms": 2.5, "grid": [0, 5], "at": "left", "monsters": [{"id": "slime"}], "boss": "ogre_boss",
						"elite_rooms": 2.5, "event_rooms": 8, "elites": "nope"},
				{"name": "No Id"},
				"junk",
			]},
			{"id": "woods", "name": "Twice", "dungeons": [{"id": "crypt", "name": "Crypt", "level": 3}]},
			{"id": "empty", "name": "Empty"},
			42,
		],
	})
	WorldDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := WorldDB.errors
	_check(WorldDB.difficulty_count() == 3 and WorldDB.difficulty(2).id == "difficulty_2" and WorldDB.difficulty(1).level_bonus == 0 and WorldDB.difficulty(1).hp == 1.0,
		"VALIDATION: a broken difficulty still counts, with usable values put in")
	var woods := WorldDB.area("woods")
	var fixed := WorldDB.dungeon("bad_level")
	_check(WorldDB.areas().size() == 2 and woods.at == Vector2(0.2, 1.0) and woods.terrain == "woods" and woods.dungeons.size() == 2
		and WorldDB.area("empty").dungeons.is_empty(),
		"VALIDATION: an area off the map is pulled back onto it, an unknown terrain falls back, an area without dungeons stays empty")
	_check(fixed != null and fixed.level == 1 and fixed.room_count == 9 and fixed.grid_size == WorldDB.DEFAULT_GRID and fixed.at == Vector2.ZERO
		and fixed.elite_rooms == 0 and fixed.event_rooms == 7 and fixed.elites.is_empty(),
		"VALIDATION: a dungeon with broken fields is kept, with usable values put in (a broken elite room count is 0, too many event rooms are cut to rooms - 2)")
	_check(WorldDB.dungeon("trail") != null and WorldDB.dungeon("crypt") == null and WorldDB.area_of("trail") == woods and WorldDB.area_of("bad_level") == woods,
		"VALIDATION: a dungeon without an id or with a duplicate one is left out; the others are found by id, together with the area they belong to")
	_check(bad.size() == 25 and str(bad).contains("id 重复") and str(bad).contains("terrain") and str(bad).contains("elite_rooms") and str(bad).contains("不能超过") and str(bad).contains("elites 不是一个数组"),
		"VALIDATION: all %d problems in the broken config are reported (expected 25)  %s" % [bad.size(), str(bad)])
	# 一档难度都没有: 补一档什么都不加的, 游戏还能跑(记一条错误)
	WorldDB._reset()
	WorldDB._parse({"difficulties": [], "regions": []})
	WorldDB._loaded = true
	_check(WorldDB.difficulty_count() == 1 and WorldDB.difficulty(0).id == WorldDB.FALLBACK_DIFFICULTY and WorldDB.errors.size() == 1,
		"VALIDATION: with no difficulty at all a plain one is put in")
	# 重新读真正的配置
	WorldDB._reset()
	WorldDB.ensure_loaded()
	_check(WorldDB.errors.is_empty() and WorldDB.areas().size() == areas.size() and WorldDB.difficulty_count() == diffs.size(), "VALIDATION: the real config loads again after the broken one")

# ---------------------------------------------------------------- 区域 / 地牢解锁的配置
## 一份解锁条件里的等级(没有条件 = 0)。测试里取它之前不用再判空
func _unlock_level(u: GameData.UnlockDef) -> int:
	return u.level if u != null else 0

## 配置里一个区域 / 地牢的 unlock 和读出来的 UnlockDef 是不是一回事(没写 / 写了空的都是 null; cleared 里重复的只留一个)
func _unlock_matches(raw: Dictionary, u: GameData.UnlockDef) -> bool:
	var block = raw.get("unlock", null)
	if not (block is Dictionary) or (block as Dictionary).is_empty():
		return u == null
	if u == null or u.level != int(block.get("level", 0)):
		return false
	var ids: Array[String] = []
	for id in block.get("cleared", []):
		if not ids.has(str(id)):
			ids.append(str(id))
	return u.cleared == ids

## 区域 / 地牢的解锁条件(world.json 里的 unlock: 到了等级、通关了前面的地牢才开)读出来的值和文件里写的一致;
## 写坏了每一处都报出来; 要通关的地牢互相等着的报出来; 读完坏的再读真的没问题
func _test_unlock_config() -> void:
	WorldDB.ensure_loaded()
	var area_count := WorldDB.areas().size()
	# --- 真正的配置: 没有错误; 每个区域 / 地牢的 unlock 和文件里写的一致(不写死内容: 文件改了这个测试照样成立)。
	#     测试数据把几种写法都用上了: 区域按等级锁的, 地牢只按等级 / 只按通关 / 两样都要求的
	var raw: Dictionary = JSON.parse_string(FileAccess.open(WorldDB.PATH, FileAccess.READ).get_as_text())
	var same := true
	var region_level := 0
	var level_only := 0
	var clear_only := 0
	var both := 0
	for r in raw["regions"]:
		var a: GameData.AreaDef = WorldDB.area(str(r["id"]))
		same = same and a != null and _unlock_matches(r, a.unlock)
		if a != null and a.unlock != null and a.unlock.level > 0:
			region_level += 1
		for rd in r["dungeons"]:
			var d: GameData.DungeonDef = WorldDB.dungeon(str(rd["id"]))
			same = same and d != null and _unlock_matches(rd, d.unlock)
			if d == null or d.unlock == null:
				continue
			var has_level := d.unlock.level > 0
			var has_clear := not d.unlock.cleared.is_empty()
			level_only += 1 if has_level and not has_clear else 0
			clear_only += 1 if has_clear and not has_level else 0
			both += 1 if has_level and has_clear else 0
	_check(WorldDB.errors.is_empty() and same, "UNLOCK CONFIG: world.json loads without errors and every region's / dungeon's unlock matches the file  %s" % str(WorldDB.errors))
	_check(region_level > 0 and level_only > 0 and clear_only > 0 and both > 0,
		"UNLOCK CONFIG: the test data locks a region by level, and has dungeons locked by level only, by clearing only and by both (%d / %d / %d / %d)"
		% [region_level, level_only, clear_only, both])

	# --- 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	WorldDB._reset()
	WorldDB._parse({
		"difficulties": [{"id": "normal", "name": "Normal"}],
		"regions": [
			{"id": "a", "name": "A", "unlock": "nope", "dungeons": [
				# a0 要通关排在它后面的 a1: 顺序无所谓, 不是成圈
				{"id": "a0", "name": "A0", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {"cleared": ["a1"]}},
				{"id": "a1", "name": "A1", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {"level": 3, "extra": 1}},
				{"id": "a2", "name": "A2", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {"level": 2.5, "cleared": "a1"}},
				{"id": "a3", "name": "A3", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {"level": 0, "cleared": ["a1", "nope", 7, "a1"]}},
				{"id": "a4", "name": "A4", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {}},
				{"id": "a5", "name": "A5", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {"level": true}},
			]},
			# 区域要通关它自己里面的地牢: 那个地牢永远开不了; 条件里还混了一个不认识的地牢
			{"id": "b", "name": "B", "unlock": {"cleared": ["b1", "ghost"]}, "dungeons": [
				{"id": "b1", "name": "B1", "monsters": [{"id": "slime"}], "boss": "ogre_boss"},
			]},
			# c1 / c2 互相等着, 两个都开不了; c3 指着前面一个区域里的地牢, 没问题
			{"id": "c", "name": "C", "dungeons": [
				{"id": "c1", "name": "C1", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {"cleared": ["c2"]}},
				{"id": "c2", "name": "C2", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {"cleared": ["c1"]}},
				{"id": "c3", "name": "C3", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {"cleared": ["a1"]}},
			]},
		],
	})
	WorldDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := WorldDB.errors
	var area_a := WorldDB.area("a")
	var area_b := WorldDB.area("b")
	var a0 := WorldDB.dungeon("a0")
	var a1 := WorldDB.dungeon("a1")
	var a2 := WorldDB.dungeon("a2")
	var a3 := WorldDB.dungeon("a3")
	var a4 := WorldDB.dungeon("a4")
	var a5 := WorldDB.dungeon("a5")
	var c3 := WorldDB.dungeon("c3")
	# 一个个先判空再取: 读坏了是这一项干净的红, 不是脚本错误
	var kept := (area_a != null and area_a.unlock == null and a0 != null and a0.unlock != null and a0.unlock.cleared == ["a1"]
		and a1 != null and a1.unlock != null and a1.unlock.level == 3 and a2 != null and a2.unlock == null
		and a3 != null and a3.unlock != null and a3.unlock.level == 0 and a3.unlock.cleared == ["a1"] and a4 != null and a4.unlock == null
		and a5 != null and a5.unlock == null and area_b != null and area_b.unlock != null and area_b.unlock.cleared == ["b1"]
		and c3 != null and c3.unlock != null and c3.unlock.cleared == ["a1"])
	_check(kept, "VALIDATION: a broken unlock counts as not written; an unknown key is reported while the rest is kept; a bad level / id / unknown dungeon is dropped, duplicates merged; a condition may point into an earlier region")
	var parts := ["区域 'a' 的 unlock 要是一个对象", "地牢 'a1' 的 unlock 里有不认识的字段 'extra'", "地牢 'a2' 的 unlock.level 要是一个 >= 1 的整数",
		"地牢 'a2' 的 unlock.cleared 要是一个数组", "地牢 'a3' 的 unlock.level 要是一个 >= 1 的整数", "地牢 'a3' 的 unlock.cleared 里的一项要是地牢的 id: '7'",
		"地牢 'a3' 的 unlock.cleared 里有不认识的地牢 'nope'", "地牢 'a5' 的 unlock.level 要是一个 >= 1 的整数: 'true'",
		"区域 'b' 的 unlock.cleared 里有不认识的地牢 'ghost'",
		"地牢 'b1' 的解锁条件成了一圈", "地牢 'c1' 的解锁条件成了一圈", "地牢 'c2' 的解锁条件成了一圈"]
	_check(bad.size() == parts.size() and _missing(bad, parts) == "",
		"VALIDATION: all %d problems in the broken unlock config are reported (expected %d), each waiting dungeon named  %s" % [bad.size(), parts.size(), str(bad)])
	_check(not _says(bad, "a0"), "VALIDATION: a dungeon that waits for one listed after it is not mistaken for a cycle")

	# --- 两份条件合起来(区域的和地牢的): 等级取高的, 要通关的地牢并起来(前面的在前, 重复的只留一个); 一边是空的也行
	var x := GameData.UnlockDef.new()
	x.level = 3
	x.cleared = ["p", "q"]
	var y := GameData.UnlockDef.new()
	y.level = 5
	y.cleared = ["q", "r"]
	var merged := GameData.UnlockDef.merge(x, y)
	var swapped := GameData.UnlockDef.merge(y, x)
	var only_y := GameData.UnlockDef.merge(null, y)
	var bare := GameData.UnlockDef.new()
	var nothing := GameData.UnlockDef.merge(null, null)
	var only_bare := GameData.UnlockDef.merge(bare, null)
	_check(merged != null and swapped != null and merged != swapped and merged.level == 5 and merged.cleared == ["p", "q", "r"] and swapped.level == 5
		and swapped.cleared == ["q", "r", "p"] and only_y != null and only_y.level == 5 and only_y.cleared == ["q", "r"]
		and only_y != y and only_bare == null and nothing == null and bare.is_empty() and not only_y.is_empty() and x.cleared == ["p", "q"],
		"UNLOCK DEF: merging a region's conditions and a dungeon's takes the higher level and the union of the dungeons in order, without touching either; nothing on one side is fine; empty is null")
	x.cleared = []
	y.level = 0
	_check(not x.is_empty() and not y.is_empty(), "UNLOCK DEF: a condition with only a level, or only a dungeon to clear, is not empty")
	x.level = 0
	y.cleared = []
	_check(x.is_empty() and y.is_empty() and GameData.UnlockDef.merge(x, y) == null, "UNLOCK DEF: empty means neither a level nor a dungeon to clear, and two empty ones merge to null")
	# 重新读真正的配置
	WorldDB._reset()
	WorldDB.ensure_loaded()
	_check(WorldDB.errors.is_empty() and WorldDB.areas().size() == area_count and WorldDB.dungeon("forest_trail").unlock == null,
		"VALIDATION: the real config loads again after the broken one")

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

## 配置里写的一个值和读出来的值是不是一回事([x, y] -> Vector2, "#rrggbb" -> Color, 数字按 float 比)
func _same_value(raw, value) -> bool:
	if raw is Array:
		return value is Vector2 and value == Vector2(float(raw[0]), float(raw[1]))
	if value is Color:
		return raw is String and value == Color(raw)
	if value is Vector2:
		return false
	if raw is String:
		return value == raw
	if raw is float or raw is int:
		return float(raw) == float(value)
	return false

## 配置文件里写的一个城镇和读出来的 MapDef 是不是一回事: 每个字段都比(不写的几项按默认值)。是返回 "", 不是返回第一处对不上的地方
func _town_mismatch(raw: Dictionary, t: GameData.MapDef) -> String:
	var label := "town '%s'" % t.id
	if str(raw.get("id", "")) != t.id or str(raw.get("name", raw.get("id", ""))) != t.display_name:
		return label + ": id / name"
	var palette = raw.get("palette", {})
	if not (palette is Dictionary) or palette.size() != t.palette.size():
		return label + ": palette"
	for k in palette:
		if not t.palette.has(k) or t.palette[k] != Color(str(palette[k])):
			return "%s: palette '%s'" % [label, str(k)]
	var raw_places: Array = raw.get("places", [])
	if raw_places.size() != t.places.size():
		return "%s: %d places in the file, %d read" % [label, raw_places.size(), t.places.size()]
	for i in raw_places.size():
		var rp: Dictionary = raw_places[i]
		var p := t.places[i]
		var where := "%s place '%s'" % [label, p.id]
		if str(rp.get("id", "")) != p.id or str(rp.get("name", rp.get("id", ""))) != p.display_name:
			return where + ": id / name"
		var cell: Array = rp.get("cell", [0, 0])
		if p.cell != Vector2i(int(cell[0]), int(cell[1])) or p.depth != float(rp.get("depth", GameData.PlaceDef.DEFAULT_DEPTH)):
			return where + ": cell / depth"
		var spawn := GameData.PlaceDef.DEFAULT_SPAWN
		if rp.has("spawn"):
			spawn = Vector2(float(rp["spawn"][0]), float(rp["spawn"][1]))
		if p.spawn != spawn:
			return where + ": spawn"
		var raw_exits: Array = rp.get("exits", [])
		if raw_exits.size() != p.exits.size():
			return where + ": exits"
		for j in raw_exits.size():
			var name: String = raw_exits[j] if raw_exits[j] is String else str(raw_exits[j].get("dir", ""))
			var dir := TownDB.DIR_NAMES.find(name)
			if p.exits[j].dir != dir:
				return "%s: exit %d (%s, direction %d read)" % [where, j, name, p.exits[j].dir]
			if raw_exits[j] is String:
				# 只写方向: 样式不存, 按方向取默认(左右是开放的边缘, 上下是门洞)
				if p.exits[j].style != GameData.ExitDef.DEFAULT or p.exits[j].is_open() != DungeonLayout.is_horizontal(dir):
					return "%s: exit %d (%s, style %d read, the default for its direction expected)" % [where, j, name, p.exits[j].style]
			else:
				var style := int(TownDB.STYLES[str(raw_exits[j]["style"])])
				if p.exits[j].style != style:
					return "%s: exit %d (%s, style %d read / %d expected)" % [where, j, name, p.exits[j].style, style]
		var raw_portals: Array = rp.get("portals", [])
		var raw_blocks: Array = rp.get("blocks", [])
		var raw_props: Array = rp.get("props", [])
		if raw_portals.size() != p.portals.size() or raw_blocks.size() != p.blocks.size() or raw_props.size() != p.props.size():
			return "%s: gates / blocks / props (%d / %d / %d in the file, %d / %d / %d read)" % [where, raw_portals.size(), raw_blocks.size(), raw_props.size(), p.portals.size(), p.blocks.size(), p.props.size()]
		for j in raw_portals.size():
			if p.portals[j].target_id != str(raw_portals[j]) or p.portals[j].slot != j:
				return "%s: gate %d" % [where, j]
		for j in raw_blocks.size():
			var rb: Dictionary = raw_blocks[j]
			var b: Dictionary = p.blocks[j]
			var block_bad: bool = b.size() != 4 or b["rect"] != Rect2(float(rb["rect"][0]), float(rb["rect"][1]), float(rb["rect"][2]), float(rb["rect"][3]))
			block_bad = block_bad or b["height"] != float(rb["height"]) or b["top"] != Color(str(rb["top"])) or b["front"] != Color(str(rb["front"]))
			if block_bad:
				return "%s: block %d" % [where, j]
		for j in raw_props.size():
			var keys: Array = raw_props[j].keys()
			keys.sort()
			var prop: Dictionary = p.props[j]
			if prop.size() != keys.size():
				return "%s: prop %d (%d keys in the file, %d read)" % [where, j, keys.size(), prop.size()]
			for k in keys:
				if not prop.has(k) or not _same_value(raw_props[j][k], prop[k]):
					return "%s: prop %d key '%s' (%s in the file, %s read)" % [where, j, str(k), str(raw_props[j][k]), str(prop.get(k))]
	# 开局所在的街区: 写了 start 的是那一块, 没写 = 第一块
	var start_id := str(raw.get("start", ""))
	if start_id == "" and not raw_places.is_empty():
		start_id = str(raw_places[0].get("id", ""))
	if t.place_at(t.start_cell) == null or t.place_at(t.start_cell).id != start_id:
		return label + ": start"
	return ""

## 城镇的配置(data/towns.json): 城镇和它的街区(格子 / 纵深 / 落点 / 出口 / 门 / 大方块 / 摆设)、配色、开局街区读出来的值;
## 写坏了每一处都报出来、换成能用的值; 出口通不到 / 走不回来 / 走不到的布局报错; 一个合格的城镇都没有时补一块空场地;
## 游戏开局 / 世界地图用的就是配置里的城镇
func _test_town_config() -> void:
	# --- 真正的配置: 读进来没有错误; 读出来的每个字段都和文件里写的一致(不写死内容: 文件改了这个测试照样成立)
	TownDB.ensure_loaded()
	var file = JSON.parse_string(FileAccess.get_file_as_string(TownDB.PATH))
	var towns := TownDB.towns()
	# towns() 给的是 TownDB 自己的那份列表(别处 _reset() 会把它清空), 个数要先记下来
	var town_count := towns.size()
	_check(TownDB.errors.is_empty(), "TOWN CONFIG: towns.json loads without errors  %s" % str(TownDB.errors))
	var listed: bool = file is Dictionary and file.get("towns") is Array and (file["towns"] as Array).size() == towns.size() and towns.size() >= 1
	var same := ""
	if listed:
		for i in towns.size():
			same = _town_mismatch(file["towns"][i], towns[i])
			if same != "":
				break
	_check(listed and same == "", "TOWN CONFIG: one town is read for each one in the file, every field matching what it says - names, palette, cells, depth, spawn, exits with their styles, gates, blocks, every key of every prop (%d towns)  [%s]" % [towns.size(), same])
	var start := TownDB.start_town()
	var start_place := start.place_at(start.layout.start_cell)
	_check(TownDB.towns()[0] == start and TownDB.town(start.id) == start and TownDB.has(start.id) and not TownDB.has("no_such_town") and TownDB.town("no_such_town") == null,
		"TOWN CONFIG: the first town of the file is the one the game uses; a town is found by its id")
	var defaults_ok := start_place != null and start.layout.is_fully_connected() and not start.palette.is_empty()
	var gates := 0
	for p in start.places:
		for e in p.exits:
			defaults_ok = defaults_ok and e.is_open() == DungeonLayout.is_horizontal(e.dir)
		for g in p.portals:
			gates += 1
			defaults_ok = defaults_ok and g.slot < p.portals.size() and WorldDB.area(g.target_id) != null
		for prop in p.props:
			if prop.has("shop"):
				defaults_ok = defaults_ok and ShopDB.has(prop["shop"])
	_check(defaults_ok and gates >= 1, "TOWN CONFIG: in the real town a way left / right is an open street and a way up / down a doorway, every gate leads to a region of the world map, every shopkeeper opens a shop of the config (%d gates)" % gates)
	_check(TownDB.DIR_NAMES.size() == 4 and TownDB._parse_exit("left", "probe").dir == DungeonLayout.Dir.LEFT and TownDB._parse_exit("right", "probe").dir == DungeonLayout.Dir.RIGHT
		and TownDB._parse_exit("up", "probe").dir == DungeonLayout.Dir.UP and TownDB._parse_exit("down", "probe").dir == DungeonLayout.Dir.DOWN,
		"TOWN CONFIG: the direction names of the config are the four ways, in the engine's order")

	# --- 允许写的键和代码里真读的键是同一份: Prop.make / Place._apply_palette 的源码里读了哪些键, Prop.KEYS / Place.PALETTE_KEYS 就是哪些
	#      (少一个: 配置里写了这个键会被当成不认识的; 多一个: 写了也没人读)
	var read_keys := {}
	for m in RegEx.create_from_string('\\bp(?:\\.get\\(|\\[)"(\\w+)"').search_all(FileAccess.get_file_as_string("res://scripts/prop.gd")):
		read_keys[m.get_string(1)] = true
	var keys_ok: bool = read_keys.size() == Prop.KEYS.size() and not Prop.KEYS.is_empty()
	for k in Prop.KEYS:
		keys_ok = keys_ok and read_keys.has(k)
	_check(keys_ok, "TOWN CONFIG: the keys a prop may be given are exactly the ones Prop.make reads (%d)" % Prop.KEYS.size())
	var palette_keys := {}
	for m in RegEx.create_from_string('\\bp\\.get\\("(\\w+)"').search_all(FileAccess.get_file_as_string("res://scripts/place.gd")):
		palette_keys[m.get_string(1)] = true
	var palette_ok: bool = palette_keys.size() == Place.PALETTE_KEYS.size()
	for k in Place.PALETTE_KEYS:
		palette_ok = palette_ok and palette_keys.has(k)
	_check(palette_ok, "TOWN CONFIG: the palette keys a map may use are exactly the ones a place reads (%d)" % Place.PALETTE_KEYS.size())
	var kinds_ok := Prop.KIND_NAMES.size() == Prop.Kind.size()
	for i in Prop.KIND_NAMES.size():
		kinds_ok = kinds_ok and Prop.kind_of(Prop.KIND_NAMES[i]) == i
	_check(kinds_ok and Prop.kind_of("sofa") == Prop.Kind.TREE, "TOWN CONFIG: every kind a prop may be named maps to its own Kind (%d); an unknown name is a tree" % Prop.KIND_NAMES.size())
	# 每一个配色键都真的落到场地上
	var probe: Place = load("res://scenes/place.tscn").instantiate()
	probe.def = GameData.PlaceDef.new("probe", "Probe")
	var colors: Dictionary = {}
	for i in Place.PALETTE_KEYS.size():
		colors[Place.PALETTE_KEYS[i]] = Color.from_hsv(float(i) / float(Place.PALETTE_KEYS.size()), 1.0, 1.0)
	probe.palette = colors
	get_tree().root.add_child(probe)
	var ground := probe.arena
	_check(ground.tile_color_a == colors["ground_a"] and ground.tile_color_b == colors["ground_b"] and ground.sky_top == colors["sky_top"] and ground.sky_horizon == colors["sky_horizon"]
		and ground.hills_far == colors["hills_far"] and ground.hills_near == colors["hills_near"] and ground.front_top == colors["front_top"] and ground.front_bottom == colors["front_bottom"],
		"TOWN CONFIG: each palette key of the config reaches its own colour of the place's ground")
	probe.queue_free()
	await get_tree().process_frame

	# --- 游戏开局用的就是配置里的城镇, 世界地图正中写的是它的名字
	var main := await _spawn()
	var game := _game(main)
	_check((game.place as PlaceMap).def == TownDB.start_town() and _world_map(main)._map.town_name == start.display_name,
		"TOWN CONFIG: the game starts in the town of the config, and the world map names it at its centre")
	await _drop(main)

	# --- 配置里可以有几个城镇: 排最前面的那个是开局用的, 别的按 id 取得到; 没给定义的 PlaceMap 按配置里的城镇生成
	var e := _town_errors({"towns": [
		{"id": "first", "places": [{"id": "a", "name": "A", "exits": ["right"]}, {"id": "b", "name": "B", "cell": [1, 0], "exits": ["left"]}]},
		{"id": "second", "name": "Second Town", "start": "b", "places": [{"id": "a", "spawn": [300, 400], "exits": ["down"]}, {"id": "b", "cell": [0, 1], "exits": ["up"]}]},
	]})
	var second := TownDB.town("second")
	_check(e.is_empty() and TownDB.towns().size() == 2 and TownDB.start_town().id == "first" and TownDB.has("second") and second.display_name == "Second Town"
		and second.start_cell == Vector2i(0, 1) and second.place_at(second.start_cell).id == "b" and second.can_walk(Vector2i.ZERO, DungeonLayout.Dir.DOWN)
		and second.place_at(Vector2i.ZERO).spawn == Vector2(300.0, 400.0) and TownDB.towns()[0].place_at(Vector2i.ZERO).id == "a" and TownDB.towns()[0].place_at(Vector2i(0, 1)) == null
		and TownDB.towns()[0].layout.start_cell == Vector2i.ZERO,
		"TOWN CONFIG: a config may hold several towns - the first is the one the game uses, the others are found by id, each with its own start district and spawn spot  [%s]" % str(e))
	var pm: PlaceMap = load("res://scenes/place_map.tscn").instantiate()
	pm.camera = Camera2D.new()
	get_tree().root.add_child(pm.camera)
	get_tree().root.add_child(pm)
	await _step(1)
	var by_default: bool = pm.def == TownDB.start_town() and pm.places.size() == 2 and pm.current.def.id == "a"
	pm.build(second, second.layout.start_cell)
	await _step(1)
	_check(by_default and pm.def == second and pm.places.size() == 2 and pm.current.def.id == "b" and pm.can_walk(pm.cell, DungeonLayout.Dir.UP)
		and not pm.can_walk(pm.cell, DungeonLayout.Dir.DOWN) and is_equal_approx(pm.camera.global_position.x, pm.current.center.x),
		"TOWN CONFIG: a place map built without a definition shows the config's town, and any town of the config can be built from its definition")
	pm.queue_free()
	pm.camera.queue_free()
	await get_tree().process_frame

	# --- 写错的配置会被报出来(直接喂坏数据, 不动真正的配置文件)。城镇这一级: 没有 id / id 重复 / 不认识的键 / start 指向不存在的街区 /
	#      配色不是一个对象 / places 不是一个数组 / 一个合格的街区都没有
	e = _town_errors({
		"surprise": 1,
		"towns": [
			"junk",
			{"name": "No Id", "places": [{"id": "only", "name": 5}], "extra": 1},
			{"id": "no places", "places": "none"},
			{"id": "no place", "places": [{"name": "anonymous"}]},
			{"id": "dup", "places": [{"id": "x"}]},
			{"id": "dup", "places": [{"id": "y"}]},
			{"id": "no palette", "start": "gone", "palette": "blue", "places": [{"id": "first", "exits": ["right"]}, {"id": "second", "cell": [1, 0], "exits": ["left"]}]},
			{"id": "ok", "palette": {"ground_a": "blue", "sky_top": "#112233", "ceiling": "#ffffff"}, "places": [{"id": "first", "exits": ["right"]}, {"id": "second", "cell": [1, 0], "exits": ["left"]}]},
			{"id": "blank", "name": "", "places": [{"id": "p", "name": ""}]},
		],
	})
	var gap := _missing(e, [
		"配置文件 里有不认识的字段 'surprise'", "towns 里的一项不是一个对象", "要有 id, 先叫它 'town_0'", "城镇 'town_0' 里有不认识的字段 'extra'",
		"街区 'only' 的 name 要是一段文字", "城镇 'no places' 的 places 不是一个数组", "城镇 'no places': 一个合格的街区都没有",
		"城镇 'no place' 的 places 里: 街区要有 id", "城镇 'no place': 一个合格的街区都没有", "城镇 'dup': id 重复了",
		"城镇 'no palette' 的 start 指向街区 'gone'", "城镇 'no palette' 的 palette 不是一个对象",
		"城镇 'ok' 的 palette 里的 ground_a 要是一个颜色(#rrggbb): 'blue'", "城镇 'ok' 的 palette 里有不认识的字段 'ceiling'",
		"城镇 'blank' 的 name 不能是空的, 先叫它 'blank'", "街区 'p' 的 name 不能是空的, 先叫它 'p'",
	])
	var ids: Array = []
	for t in TownDB.towns():
		ids.append(t.id)
	var no_id := TownDB.town("town_0")
	_check(e.size() == 16 and gap == "", "VALIDATION: every problem at the town level is reported (expected 16, %d reported)  %s" % [e.size(), gap])
	_check(ids == ["town_0", "dup", "no palette", "ok", "blank"] and no_id != null and no_id.places.size() == 1 and no_id.places[0].display_name == "only" and no_id.places[0].id == "only"
		and TownDB.town("dup").places[0].id == "x" and TownDB.town("no palette").start_cell == Vector2i.ZERO and TownDB.town("no palette").places.size() == 2
		and TownDB.town("no palette").palette.is_empty() and TownDB.town("ok").start_cell == Vector2i.ZERO and TownDB.town("ok").can_walk(Vector2i.ZERO, DungeonLayout.Dir.RIGHT)
		and TownDB.town("ok").palette.size() == 1 and TownDB.town("ok").palette["sky_top"] == Color("112233")
		and TownDB.town("blank").display_name == "blank" and TownDB.town("blank").places[0].display_name == "p",
		"VALIDATION: a town without an id gets a made-up one and a place without a name is named after its id; a duplicate town is dropped, a town without places is not kept, a start that points nowhere falls back to the first place, a palette that is no object gives no colours and a broken one only its good keys, an empty name falls back to the id  [%s]" % str(ids))

	# --- 街区这一级: 没有 id / id 重复 / 格子重复 / cell、depth、spawn 写坏 / 四个列表不是数组 / 不认识的键
	e = _town_errors({"towns": [{"id": "t", "places": [
		"junk",
		{"id": "a", "cell": [0.5, 0], "depth": -1, "spawn": "left", "zzz": 1, "exits": "left", "portals": 5, "blocks": {}, "props": 7},
		{"id": "a", "cell": [2, 0]},
		{"id": "dupcell", "cell": [0, 0]},
		{"id": "deep", "cell": [0, 5], "depth": 700, "spawn": [1, 2, 3]},
	]}]})
	gap = _missing(e, [
		"城镇 't' 的 places 里的一项不是一个对象", "街区 'a' 里有不认识的字段 'zzz'", "街区 'a' 的 cell 要是 [x, y]",
		"街区 'a' 的 depth 要是 0 ~ 592 之间的数", "街区 'a' 的 spawn 要是 [x, y] 两个数", "街区 'a' 的 exits 不是一个数组",
		"街区 'a' 的 portals 不是一个数组", "街区 'a' 的 blocks 不是一个数组", "街区 'a' 的 props 不是一个数组",
		"街区 'a': id 重复了", "街区 'dupcell': 格子 [0, 0] 上已经有街区 'a' 了", "街区 'deep' 的 depth 要是 0 ~ 592 之间的数(地面的纵深, 像素; 前沿在 y = 592): '700', 先按 256 算",
		"街区 'deep' 的 spawn 要是 [x, y] 两个数(开局站在哪儿, 场地局部坐标): '[1, 2, 3]', 先按 [640, 548] 算",
		"城镇 't': 从开局的街区 'a' 走不到这些街区(看看它们的格子和两边的出口): deep",
	])
	var pa := TownDB.town("t").place_at(Vector2i.ZERO)
	_check(e.size() == 14 and gap == "", "VALIDATION: every problem of a place is reported (expected 14 - the last one because the deep place is cut off), %d reported)  %s" % [e.size(), gap])
	_check(TownDB.town("t").places.size() == 2 and TownDB.town("t").place_at(Vector2i(0, 5)) != null and TownDB.town("t").place_at(Vector2i(0, 5)).depth == 256.0
		and TownDB.town("t").place_at(Vector2i(0, 5)).spawn == GameData.PlaceDef.DEFAULT_SPAWN and pa != null and pa.cell == Vector2i.ZERO and pa.depth == GameData.PlaceDef.DEFAULT_DEPTH
		and pa.spawn == GameData.PlaceDef.DEFAULT_SPAWN and pa.exits.is_empty() and pa.portals.is_empty() and pa.blocks.is_empty() and pa.props.is_empty()
		and TownDB.town("t").place_at(Vector2i(2, 0)) == null,
		"VALIDATION: a place with a broken cell / depth / spawn keeps the defaults; one without an id, with a duplicate id or on a taken cell is dropped")

	# --- 出口和门: 方向不认识 / 没有方向 / 同一个方向写两遍 / 样式不认识 / 不认识的键; 门通向不存在的区域 / 不是文字
	e = _town_errors({"towns": [{"id": "t", "places": [
		{"id": "a", "exits": ["sideways", {"dir": "right", "style": "open", "w": 1}, "right", {"dir": "up", "style": "hole"}, {"dir": "down", "style": "door"}, {"dir": "down"}, {"style": "open"}],
			"portals": ["grand_woods", "nowhere", 42, "sky_tower"]},
		{"id": "b", "cell": [1, 0], "exits": ["left", {"dir": "up", "style": "open"}]},
	]}]})
	gap = _missing(e, [
		"街区 'b': up 这条边上有出口, 但那里没有相邻的街区",
		"exits 里的一项不是方向 left / right / up / down: 'sideways'", "exits 里的一项不是方向 left / right / up / down: ''",
		"的一项出口 里有不认识的字段 'w'", "exits 里 right 这个方向写了两遍", "exits 里 down 这个方向写了两遍",
		"up 出口的 style 只能是 open(开放的边缘)/ door(门洞): 'hole'",
		"门 'nowhere': world.json 的 regions 里没有这个区域", "portals 里的一项不是一个区域的 id: 42",
		"街区 'a': up 这条边上有出口, 但那里没有相邻的街区", "街区 'a': down 这条边上有出口, 但那里没有相邻的街区",
	])
	var ea := TownDB.town("t").place_at(Vector2i.ZERO).exits
	var ga := TownDB.town("t").place_at(Vector2i.ZERO).portals
	var eb := TownDB.town("t").place_at(Vector2i(1, 0)).exits
	_check(e.size() == 11 and gap == "", "VALIDATION: every problem of an exit or a gate is reported (expected 11, %d reported)  %s" % [e.size(), gap])
	_check(ea.size() == 3 and ea[0].dir == DungeonLayout.Dir.RIGHT and ea[0].style == GameData.ExitDef.Style.OPEN
		and ea[1].dir == DungeonLayout.Dir.UP and ea[1].style == GameData.ExitDef.DEFAULT and ea[2].dir == DungeonLayout.Dir.DOWN and ea[2].style == GameData.ExitDef.Style.DOOR
		and not ea[1].is_open() and not ea[2].is_open()
		and ga.size() == 2 and ga[0].target_id == "grand_woods" and ga[0].slot == 0 and ga[1].target_id == "sky_tower" and ga[1].slot == 1
		and eb.size() == 2 and eb[1].dir == DungeonLayout.Dir.UP and eb[1].style == GameData.ExitDef.Style.OPEN and eb[1].is_open(),
		"VALIDATION: an unknown exit or a repeated direction is left out, an unknown style falls back to the default, a written style overrides the direction's default; a gate to a region that does not exist is left out and the rest keep their order")

	# --- 大方块: 不是对象 / rect、height、top、front 写坏 -> 这个方块不要; 不认识的键报错、方块照收
	e = _town_errors({"towns": [{"id": "t", "places": [{"id": "a", "blocks": [
		"junk",
		{"rect": [0, 0, 0, 10], "height": 1, "top": "#ffffff", "front": "#000000"},
		{"rect": [0, 0, 10], "height": 1, "top": "#ffffff", "front": "#000000"},
		{"rect": [0, 0, true, 10], "height": 1, "top": "#ffffff", "front": "#000000"},
		{"rect": [0, 0, 10, 10], "height": -1, "top": "#ffffff", "front": "#000000"},
		{"rect": [0, 0, 10, 10], "height": 1, "top": "blue", "front": "#000000"},
		{"rect": [0, 0, 10, 10], "height": 1, "top": "#ffffff", "front": 7},
		{"rect": [0, 0, 10, 10], "height": 1, "top": "#ffffff", "front": "#000000", "zzz": 1},
		{"rect": [10, 20, 30, 40], "height": 0, "top": "#112233", "front": "#445566"},
	]}]}]})
	gap = _missing(e, [
		"大方块[0] 不是一个对象", "大方块[1] 的 rect 要是 [x, y, 宽, 纵深]", "大方块[2] 的 rect 要是 [x, y, 宽, 纵深]", "大方块[3] 的 rect 要是 [x, y, 宽, 纵深]",
		"大方块[4] 的 height 要是 >= 0 的数", "大方块[5] 的 top 要是一个颜色",
		"大方块[6] 的 front 要是一个颜色", "大方块[7] 里有不认识的字段 'zzz'",
	])
	var blocks := TownDB.town("t").place_at(Vector2i.ZERO).blocks
	var read_ok := blocks.size() == 2
	if read_ok:
		read_ok = blocks[0].size() == 4 and blocks[0]["rect"] == Rect2(0, 0, 10, 10) and blocks[0]["height"] == 1.0 and blocks[0]["top"] == Color.WHITE and blocks[0]["front"] == Color.BLACK
		read_ok = read_ok and blocks[1]["rect"] == Rect2(10, 20, 30, 40) and blocks[1]["height"] == 0.0 and blocks[1]["top"] == Color("112233") and blocks[1]["front"] == Color("445566")
	_check(e.size() == 8 and gap == "", "VALIDATION: every problem of a block is reported (expected 8, %d reported)  %s" % [e.size(), gap])
	_check(read_ok, "VALIDATION: a block with any of its four fields broken is dropped; the others are read as a rect, a height and two colours (height 0 is fine)")

	# --- 摆设: 不是对象 / kind 不认识 / 没有 at -> 这个摆设不要; w、d、h、颜色、label 写坏 -> 当没写; 不认识的键报错、摆设照收;
	#      店员的商店配置里没有 -> 不算店员; kind 不写 = 树
	e = _town_errors({"towns": [{"id": "t", "places": [{"id": "a", "props": [
		"junk",
		{"kind": "sofa", "at": [1, 2]},
		{"kind": "tree"},
		{"kind": "house", "at": "here", "w": 10},
		{"kind": "house", "at": [100, 200], "w": -5, "d": 0, "roof": "red", "h": 12.5, "zzz": 1},
		{"kind": "npc", "at": [5, 6], "label": 7, "shop": "no_such_shop"},
		{"kind": "npc", "at": [5, 6], "label": "Smith", "shop": "forge"},
		{"kind": "lamp", "at": [1, 1], "tint": 3},
		{"kind": "pillar", "at": [1, 1], "h": "tall"},
		{"kind": "tree", "at": [1]},
		{"at": [3, 3]},
	]}]}]})
	gap = _missing(e, [
		"摆设[0] 不是一个对象", "摆设[1]: kind 要是 [", "里的一个: 'sofa'",
		"摆设[2](tree): at 要是 [x, y] 两个数", "摆设[3](house): at 要是 [x, y] 两个数", "摆设[4](house): w 要是大于 0 的数: '-5'",
		"摆设[4](house): d 要是大于 0 的数: '0'", "摆设[4](house): roof 要是一个颜色(#rrggbb): 'red'", "摆设[4] 里有不认识的字段 'zzz'",
		"摆设[5](npc): label 要是一段文字: '7'", "摆设[5](npc): shops.json 里没有商店 'no_such_shop', 这个 NPC 不算店员", "摆设[7](lamp): tint 要是一个颜色(#rrggbb): '3'",
		"摆设[8](pillar): h 要是大于 0 的数: 'tall'", "摆设[9](tree): at 要是 [x, y] 两个数(落脚点, 场地局部坐标): '[1]'",
	])
	var props := TownDB.town("t").place_at(Vector2i.ZERO).props
	var made: Array[Prop] = []
	for prop in props:
		made.append(Prop.make(prop))
	var made_ok: bool = (made.size() == 6 and made[0].kind == Prop.Kind.HOUSE and made[0].position == Vector2(100.0, 200.0) and made[0].height == 12.5
		and made[0].width == 120.0 and made[0].depth == 56.0 and made[0].roof_color == Color("8a3b32") and props[0].size() == 3
		and made[1].kind == Prop.Kind.NPC and made[1].label == "" and made[1].shop == "" and not made[1].is_keeper()
		and made[2].label == "Smith" and made[2].shop == "forge" and made[2].is_keeper()
		and made[3].kind == Prop.Kind.LAMP and not props[3].has("tint") and made[4].kind == Prop.Kind.PILLAR and made[4].height == 96.0
		and made[5].kind == Prop.Kind.TREE and props[5]["kind"] == "tree" and props[5]["at"] == Vector2(3.0, 3.0) and props[5].size() == 2)
	for node in made:
		node.free()   # 没进场景树的节点用完自己释放, 不然进程退出时报泄漏
	_check(e.size() == 13 and gap == "", "VALIDATION: every problem of a prop is reported (expected 13, %d reported)  %s" % [e.size(), gap])
	_check(made_ok, "VALIDATION: a prop with an unknown kind or without a usable spot is dropped; a broken optional field counts as not written (Prop.make's own defaults), a keeper whose shop is missing opens nothing; no kind means a tree")

	# --- 读完之后的检查: 出口那一边没有街区 / 对面没有对着回来的出口(走得过去、走不回来) / 从开局的街区走不到
	e = _town_errors({"towns": [{"id": "t", "places": [
		{"id": "a", "exits": ["right", "down"]},
		{"id": "b", "cell": [1, 0], "exits": ["left", "up"]},
		{"id": "c", "cell": [0, 1]},
		{"id": "d", "cell": [2, 0]},
	]}]})
	gap = _missing(e, [
		"街区 'a': down 这条边上有出口, 对面的街区 'c' 却没有 up 的出口(人物走得过去、走不回来)",
		"街区 'b': up 这条边上有出口, 但那里没有相邻的街区",
		"城镇 't': 从开局的街区 'a' 走不到这些街区(看看它们的格子和两边的出口): c, d",
	])
	_check(e.size() == 3 and gap == "", "VALIDATION: an exit with no place beyond it, an exit the place across does not answer, and places the start cannot reach are all reported (expected 3, %d reported)  %s" % [e.size(), gap])
	_check(TownDB.towns().size() == 1 and TownDB.town("t").places.size() == 4, "VALIDATION: a layout that cannot be walked is reported, its places are still read")

	# --- 一个合格的城镇都没有: 补一个只有一块空场地的城镇, 游戏照样开局
	var none: PackedStringArray = _town_errors({"towns": []})
	var plain := TownDB.start_town()
	_check(none.size() == 1 and _says(none, "towns 里一个合格的城镇都没有") and TownDB.towns().size() == 1 and plain.id == TownDB.FALLBACK_ID and plain.display_name == "TOWN"
		and plain.places.size() == 1 and plain.places[0].cell == Vector2i.ZERO and plain.layout.start_cell == Vector2i.ZERO and plain.palette.is_empty()
		and plain.places[0].id == "square" and plain.places[0].display_name == "TOWN"
		and plain.places[0].exits.is_empty() and plain.places[0].portals.is_empty() and plain.places[0].props.is_empty() and plain.places[0].blocks.is_empty(),
		"VALIDATION: with no town at all one empty district is put in (no ways out, gates or props), starting there")
	none = _town_errors({"towns": "junk"})
	var two: bool = none.size() == 2 and _says(none, "towns 不是一个数组")
	none = _town_errors({"towns": [{"name": "x"}, "junk"]})
	_check(two and none.size() == 4 and _says(none, "要有 id") and _says(none, "一个合格的街区都没有") and _says(none, "不是一个对象") and _says(none, "towns 里一个合格的城镇都没有"),
		"VALIDATION: a towns entry that is no array, a town without places and junk in the list are each reported, on top of having no town (expected 2 and 4)")
	main = await _spawn()
	game = _game(main)
	var plain_map := game.place as PlaceMap
	var hud := main.get_node("HUD")
	await _step(2)
	_check(plain_map.def == TownDB.start_town() and plain_map.places.size() == 1 and not game.transitioning and not game.player.input_locked
		and game.player.get_parent() == plain_map.current.world and is_equal_approx(game.camera.global_position.x, plain_map.current.center.x)
		and hud.town_panel().visible,
		"VALIDATION: even with no town in the config the game starts without a script error, on the one empty district")
	await _drop(main)

	# 重新读真正的配置: 每个查询函数自己会去读(懒加载), 不用先 ensure_loaded
	TownDB._reset()
	var lazy_ok: bool = TownDB.towns().size() == town_count
	TownDB._reset()
	lazy_ok = lazy_ok and TownDB.start_town().id == start.id and TownDB.towns().size() == town_count
	TownDB._reset()
	lazy_ok = lazy_ok and TownDB.town(start.id) != null and TownDB.towns().size() == town_count
	TownDB._reset()
	lazy_ok = lazy_ok and TownDB.has(start.id) and TownDB.towns().size() == town_count and TownDB.errors.is_empty()
	_check(lazy_ok, "VALIDATION: the real config loads again after the broken ones - each query of TownDB loads it on its own")

# ---------------------------------------------------------------- 难度
## 地牢的难度: 怪物的等级 = 推荐等级 + 难度加的几级, 生命 / 攻击先按等级加强、再乘难度的倍率;
## 经验和掉落率乘难度的倍率。不传难度的地牢和原来一样
func _test_difficulty() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var expert := WorldDB.difficulty(1)
	var king := WorldDB.difficulty(WorldDB.difficulty_count() - 1)
	var def := _test_dungeon_def()
	var gained: Array[int] = []
	player.exp_gained.connect(func(amount: int) -> void: gained.append(amount))

	# 不传难度: 不加强; 打死一只史莱姆给的就是怪物表里的经验
	await game.enter_dungeon(def, DungeonLayout.from_cells(CROSS, START, BOSS))
	var d := _dungeon(main)
	_check(d.difficulty == null and d.room.level == 1 and d.room.difficulty == null, "DIFFICULTY: a dungeon entered without a difficulty hands none down to its rooms")
	var plain := await _monsters_with(main, "slime")   # 房间里刷出什么有随机: 找一个有史莱姆的房间
	var plain_ok := not plain.is_empty()
	for m in plain:
		var s := _base_stats(m)
		plain_ok = plain_ok and m.level == 1 and m.difficulty == null and m.max_hp == s.x and m.attack.damage == s.y
	_check(plain_ok, "DIFFICULTY: without a difficulty the monsters keep their base stats")
	var plain_slime: Monster = null
	for m in plain:
		if m.def.id == "slime":
			plain_slime = m
	var plain_exp := CharacterDB.monster_exp(5, 1, player.level)
	plain_slime.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(2)
	_check(gained == [plain_exp], "DIFFICULTY: without a difficulty a slime gives what the monster table says (%d)" % plain_exp)

	# 第二档: 等级 +配置的级数, 生命 / 攻击 = 原值 x 按等级的加强 x 难度的倍率
	await game.enter_dungeon(def, DungeonLayout.from_cells(CROSS, START, BOSS), expert)
	d = _dungeon(main)
	_check(d.difficulty == expert and d.room.level == def.monster_level(expert) and d.room.difficulty == expert,
		"DIFFICULTY: the dungeon hands its difficulty down to the rooms (monster level %d)" % def.monster_level(expert))
	var strong := await _monsters_with(main, "slime")
	var strong_ok := not strong.is_empty()
	var sample := ""
	for m in strong:
		var s := _base_stats(m)
		strong_ok = strong_ok and m.level == def.monster_level(expert) and m.difficulty == expert
		strong_ok = strong_ok and m.max_hp == roundi(float(s.x) * (1.0 + Room.HP_PER_LEVEL * float(m.level - 1)) * expert.hp)
		strong_ok = strong_ok and m.attack.damage == roundi(float(s.y) * (1.0 + Room.DAMAGE_PER_LEVEL * float(m.level - 1)) * expert.damage)
		sample += "%s Lv.%d hp %d dmg %d; " % [m.display_name, m.level, m.max_hp, m.attack.damage]
	_check(strong_ok, "DIFFICULTY: on the 2nd difficulty monsters are higher level, then multiplied by its HP / damage factors  [%s]" % sample)
	var slime: Monster = null
	for m in strong:
		if m.def.id == "slime":
			slime = m
	var slime_level := 1 + expert.level_bonus
	var slime_hp := roundi(30.0 * (1.0 + Room.HP_PER_LEVEL * float(expert.level_bonus)) * expert.hp)
	var slime_damage := roundi(6.0 * (1.0 + Room.DAMAGE_PER_LEVEL * float(expert.level_bonus)) * expert.damage)
	_check(slime != null and slime.level == slime_level and slime.max_hp == slime_hp and slime.attack.damage == slime_damage,
		"DIFFICULTY: a slime in a Lv.1 dungeon on the 2nd difficulty: Lv.%d, %d HP, %d damage" % [slime_level, slime_hp, slime_damage])
	# 经验: 怪物表里的经验按怪物等级算, 再乘难度的倍率
	var expert_exp := roundi(CharacterDB.monster_exp(5, slime_level, player.level) * expert.exp)
	slime.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(2)
	_check(gained == [plain_exp, expert_exp] and expert_exp == roundi(roundi(CharacterDB.monster_exp(5, slime_level, player.level)) * expert.exp),
		"DIFFICULTY: the slime now gives the exp for its level times the difficulty's factor (%d)" % expert_exp)

	# 掉落率: DropDB.roll 的 bonus 把随机装备和固定掉落的概率都乘上去, 最大 1。同一个种子下倍率越大掉得越多, x4 把两个 25% 都顶成必掉
	DropDB._reset()
	DropDB._parse({
		"gear": {"chance": 1.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]},
		"monsters": [{"id": "t_quarter", "gear_chance": 0.25, "drops": [{"item": "slime_jelly", "chance": 0.25}]}],
	})
	DropDB._loaded = true
	var rng := RandomNumberGenerator.new()
	var totals := []
	for bonus in [0.5, 1.0, 4.0]:
		rng.seed = 20241203
		var n := 0
		for i in 200:
			n += DropDB.roll("t_quarter", 1, rng, bonus).size()
		totals.append(n)
	_check(totals[2] == 400 and totals[0] < totals[1] and totals[1] < 400,
		"DIFFICULTY: the drop bonus scales every chance, capped at 1 (stacks out of 200 rolls at x0.5 / x1 / x4: %s)" % str(totals))
	# 怪物死的时候带的是自己所在难度的倍率: drops x4 的地牢里每只史莱姆必掉 装备 + 果冻 两件
	var generous := GameData.DifficultyDef.new()
	generous.drops = 4.0
	await game.enter_dungeon(def, DungeonLayout.from_cells(CROSS, START, BOSS), generous)
	d = _dungeon(main)
	var room_monsters := await _monsters_with(main, "slime")
	var slimes: Array[Monster] = []
	for m in room_monsters:
		if m.def.id == "slime":
			slimes.append(m)
	var before := _ground(d.room.world).size()
	for m in slimes:
		m.drop_table = "t_quarter"
		m.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(3)
	_check(not slimes.is_empty() and _ground(d.room.world).size() == before + slimes.size() * 2,
		"DIFFICULTY: a monster's drops go through its dungeon's difficulty (%d slimes -> %d stacks on the ground)" % [slimes.size(), _ground(d.room.world).size()])
	DropDB._reset()
	DropDB.ensure_loaded()
	_check(DropDB.errors.is_empty(), "DIFFICULTY: the real drop config is back in place")

	# 最高一档: 等级和倍率同样来自配置
	var kdef := _make_dungeon("t3", "Lv3 Top", 3, 9, Vector2i(4, 4))
	await game.enter_dungeon(kdef, DungeonLayout.from_cells(CROSS, START, BOSS), king)
	var top := await _monsters_of_a_room(main)
	var top_ok := not top.is_empty()
	sample = ""
	for m in top:
		var s := _base_stats(m)
		top_ok = top_ok and m.level == kdef.monster_level(king) and m.max_hp == roundi(float(s.x) * (1.0 + Room.HP_PER_LEVEL * float(m.level - 1)) * king.hp)
		top_ok = top_ok and m.attack.damage == roundi(float(s.y) * (1.0 + Room.DAMAGE_PER_LEVEL * float(m.level - 1)) * king.damage)
		sample += "%s Lv.%d hp %d dmg %d; " % [m.display_name, m.level, m.max_hp, m.attack.damage]
	_check(top_ok, "DIFFICULTY: the same on the highest difficulty  [%s]" % sample)
	# 怪物表里的原数据没有被改: 现在重新生成一只, 还是表里的数值
	var fresh := MonsterDB.spawn("slime")
	var base_ok := fresh.max_hp == 30 and fresh.attack.damage == 6 and fresh.difficulty == null
	fresh.free()
	_check(base_ok, "DIFFICULTY: the monster table's own data is untouched")
	await _drop(main)

# ---------------------------------------------------------------- 大地图
## 哪一档难度能进(通关前一档才解锁, 按地牢分别记), 在大地图上怎么选(点地牢标记 / 区域 / 难度块 / 地牢行), 面板上显示什么
func _test_world_map() -> void:
	var main := await _spawn()
	var game := _game(main)
	var map := _world_map(main)
	var player := _player(main)
	var hud := main.get_node("HUD")
	var areas := WorldDB.areas()
	var first: GameData.AreaDef = areas[0]
	var other: GameData.AreaDef = areas[1]
	var target: GameData.DungeonDef = first.dungeons[1]
	var count := WorldDB.difficulty_count()

	# --- 解锁: 一开始只有第一档; 记录是"连续通关到第几档", 各个地牢各记各的
	_check(game.cleared.is_empty() and game.cleared_rank(target.id) == 0 and game.highest_cleared(target) == null, "UNLOCK: a dungeon starts uncleared")
	var open_ok := true
	for i in count:
		open_ok = open_ok and game.is_unlocked(target, WorldDB.difficulty(i)) == (i == 0)
	_check(open_ok and game.highest_unlocked(target) == WorldDB.difficulty(0), "UNLOCK: at first only the lowest difficulty can be entered")
	game.cleared[target.id] = 2
	open_ok = game.is_unlocked(target, WorldDB.difficulty(0)) and game.is_unlocked(target, WorldDB.difficulty(1)) and game.is_unlocked(target, WorldDB.difficulty(2))
	if count > 3:
		open_ok = open_ok and not game.is_unlocked(target, WorldDB.difficulty(3))
	_check(open_ok and game.highest_cleared(target) == WorldDB.difficulty(1) and game.highest_unlocked(target) == WorldDB.difficulty(2)
		and not game.is_unlocked(first.dungeons[0], WorldDB.difficulty(1)),
		"UNLOCK: cleared up to the 2nd difficulty -> the 3rd is open and the 4th is not, and only for that dungeon")
	game.cleared.clear()

	# --- 按 N 打开: 默认选第一个区域、它的第一个地牢、已经解锁的最高一档; 难度块除了第一档都锁着
	await _press("toggle_world_map")
	await _step(2)
	_check(map.is_open() and map.selected_area() == first and map.selected_dungeon() == first.dungeons[0] and map.selected_difficulty() == WorldDB.difficulty(0),
		"MAP: N opens it on the first area, its first dungeon, the lowest difficulty")
	var listed := false
	for child in hud._help.get_children():
		listed = listed or (child is Label and child.text.contains("N  ->"))
	_check(listed, "MAP: the town's help panel lists the N key")
	var chips_ok := map.chip(0) != null and map.chip(count - 1) != null and map.chip(count) == null
	for i in count:
		chips_ok = chips_ok and map.chip(i).locked == (i > 0) and map.chip(i).level == first.dungeons[0].monster_level(WorldDB.difficulty(i))
	_check(chips_ok, "MAP: one chip per difficulty, each showing its monster level; all but the lowest start locked")
	# 点锁着的难度: 选不过去, 红字写要先通关哪一档
	await _mouse_click(map.chip(1).get_global_rect().get_center())
	_check(map.selected_difficulty() == WorldDB.difficulty(0) and map.status_text() == "Locked  ·  clear %s first" % WorldDB.difficulty(0).display_name,
		"MAP: clicking a locked difficulty keeps the selection and says what to clear first")
	# 地图上点地牢标记 = 选中它(和它所在的区域); 点区域 = 选中它和它的第一个地牢。
	# 锁着的区域 / 地牢也选得中(为了看它还差什么, 见 _test_unlock), 所以"比人物等级高"要挑一个开着的、等级比人物高的地牢
	var far: GameData.DungeonDef = other.dungeons[other.dungeons.size() - 1]
	await _mouse_click(map.marker_center(far))
	_check(map.selected_area() == other and map.selected_dungeon() == far and map.selected_difficulty() == WorldDB.difficulty(0),
		"MAP: clicking a dungeon's marker on the map selects it and its area, locked or not")
	var high: GameData.DungeonDef = null   # 开着的、推荐等级比新人物高的第一个地牢
	for a in areas:
		for d in a.dungeons:
			if high == null and game.dungeon_unlocked(d) and d.level > player.level:
				high = d
	_check(high != null, "MAP: setup - the config has a dungeon that is open to a new character and above its level")
	if high != null:
		await _mouse_click(map.marker_center(high))
	_check(map.chip(0).too_high and map.status_text() == "Above your level  ·  you are Lv.%d" % player.level,
		"MAP: a dungeon above the character's level says so (its levels are red)")
	await _mouse_click(map.area_center(first))
	_check(map.selected_area() == first and map.selected_dungeon() == first.dungeons[0] and not map.chip(0).too_high and map.status_text() == "",
		"MAP: clicking a region selects it and its first dungeon")
	# 地牢行: 每个地牢一行, 通关过的写着最高的一档; N 关了再开, 选中的还在
	var rows_ok := map.row(first.dungeons.size() - 1) != null and map.row(first.dungeons.size()) == null and map.row(1).cleared == null
	game.cleared[target.id] = 1
	await _press("toggle_world_map")
	await _press("toggle_world_map")
	await _step(2)
	rows_ok = rows_ok and map.is_open() and map.selected_dungeon() == first.dungeons[0] and map.row(1).cleared == WorldDB.difficulty(0) and map.row(0).cleared == null
	_check(rows_ok, "MAP: one row per dungeon showing the highest difficulty cleared; N closed and reopened it with the selection kept")

	# --- 选好难度进去: 通关到第二档的地牢默认选第三档; 点能进的难度块换成第二档, Enter 进去
	game.cleared[target.id] = 2
	await _mouse_click(map.row(1).get_global_rect().get_center())
	_check(map.selected_dungeon() == target and map.selected_difficulty() == WorldDB.difficulty(2) and not map.chip(2).locked
		and (count <= 3 or map.chip(3).locked),
		"MAP: selecting a dungeon defaults to its highest unlocked difficulty; the one after stays locked")
	game.cleared[target.id] = 1   # 其实只通关过第一档: 这次去打第二档
	await _mouse_click(map.chip(1).get_global_rect().get_center())
	_check(map.selected_difficulty() == WorldDB.difficulty(1) and map.chip(1).selected and not map.chip(2).selected and map.chip(2).locked,
		"MAP: clicking an unlocked difficulty selects it")
	await _mouse_click(map.enter_button().get_global_rect().get_center())
	await _settle(main)
	var d := _dungeon(main)
	_check(not map.is_open() and d != null and d.def == target and d.difficulty == WorldDB.difficulty(1) and game.area == first,
		"MAP: Enter goes into the selected dungeon on the selected difficulty")

	# --- 通关记录按"这一趟进的难度"记: 第二档通关 -> 第三档解锁, 报一次; 同一档再通关, 记录不涨也不报
	var unlocked: Array[GameData.DifficultyDef] = []
	game.difficulty_unlocked.connect(func(_def: GameData.DungeonDef, diff: GameData.DifficultyDef) -> void: unlocked.append(diff))
	await _clear_boss_room(main)
	_check(game.cleared_rank(target.id) == 2 and unlocked == [WorldDB.difficulty(2)], "CLEAR: clearing the 2nd difficulty records it (cleared through the 2nd), unlocks the 3rd and announces it once")
	await _press("reset")
	await _settle(main)
	d = _dungeon(main)
	_check(d != null and d.difficulty == WorldDB.difficulty(1), "RETRY: R keeps the difficulty the run was on")
	await _clear_boss_room(main)
	_check(game.cleared_rank(target.id) == 2 and unlocked.size() == 1, "CLEAR: clearing the same difficulty again neither raises the record nor announces anything")
	# 最高一档通关: 记录停在最后一档, 后面没有可解锁的, 什么都不报
	game.cleared[target.id] = count - 1
	await game.enter_dungeon(target, null, WorldDB.difficulty(count - 1))
	await _settle(main)
	await _clear_boss_room(main)
	_check(game.cleared_rank(target.id) == count and game.highest_cleared(target) == WorldDB.difficulty(count - 1) and unlocked.size() == 1,
		"CLEAR: clearing the top difficulty fills the record and announces nothing")
	await _drop(main)

## 按几份解锁条件另算一遍现在满不满足: 人物到了里面最高的那个等级, 并且要通关的地牢每一个都通关过。
## cleared 是通关记录(地牢 id -> 通关到第几档)。测试里拿它和 Game 的查询比, 期望值不靠 Game 自己算
func _conditions_met(conds: Array, level: int, cleared: Dictionary) -> bool:
	var need := 0
	for u: GameData.UnlockDef in conds:
		if u == null:
			continue
		need = maxi(need, u.level)
		for id in u.cleared:
			if int(cleared.get(id, 0)) <= 0:
				return false
	return level >= need

## 状态从 before 变成 after(各是 [等级, 通关记录])的时候, 哪些区域 / 地牢是新开的: [区域, 地牢], 按配置里的顺序。
## 区域第一次开的算区域(它里面跟着一起开的地牢不单独算); 区域原来就开着、里面的地牢这时才开的算地牢
func _newly_opened(before: Array, after: Array) -> Array:
	var areas: Array[GameData.AreaDef] = []
	var dungeons: Array[GameData.DungeonDef] = []
	for a in WorldDB.areas():
		var was := _conditions_met([a.unlock], before[0], before[1])
		if not was and _conditions_met([a.unlock], after[0], after[1]):
			areas.append(a)
		elif was:
			for d in a.dungeons:
				if not _conditions_met([a.unlock, d.unlock], before[0], before[1]) and _conditions_met([a.unlock, d.unlock], after[0], after[1]):
					dungeons.append(d)
	return [areas, dungeons]

## d 要通关哪些地牢才开(它自己的条件和它所属区域的), 一路往前追到头(那些地牢自己要的也算): 地牢 id -> 1
func _prerequisites_of(d: GameData.DungeonDef) -> Dictionary:
	var result := {}
	var queue: Array[String] = []
	var owner := WorldDB.area_of(d.id)
	for u: GameData.UnlockDef in [owner.unlock, d.unlock]:
		if u != null:
			queue.append_array(u.cleared)
	while not queue.is_empty():
		var id: String = queue.pop_back()
		if result.has(id):
			continue
		result[id] = 1
		var next := WorldDB.dungeon(id)
		var o := WorldDB.area_of(id)
		for u: GameData.UnlockDef in [o.unlock, next.unlock]:
			if u != null:
				queue.append_array(u.cleared)
	return result

## FX 层里有没有一行字里带着 part 的飘字
func _floating_with(main: Node2D, part: String) -> bool:
	for f in main.get_node("FX").get_children():
		if f is FloatingText and (f as FloatingText).text.contains(part):
			return true
	return false

# ---------------------------------------------------------------- 区域 / 地牢的解锁
## 哪些区域 / 地牢开得开(到了等级、通关了前面的地牢)和配置里的条件一致; 升级 / 通关之后开了的报一声(头顶飘字);
## 锁着的地牢进不去(大地图上的 Enter、直接调 enter_dungeon); 大地图上锁着的样子和写着的原因(英文 / 中文);
## 通往锁着区域的门; 存档不用多存、读档回来不重报
func _test_unlock() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var map := _world_map(main)
	var areas := WorldDB.areas()
	var first: GameData.AreaDef = areas[0]
	var normal := WorldDB.difficulty(0)
	var top := CharacterDB.max_level()
	var everyone := {}   # 每个地牢都通关过的记录
	for a in areas:
		for d in a.dungeons:
			everyone[d.id] = 1

	# --- 规则: 几种状态下 Game 说开没开, 和按配置里的条件另算的一致。
	#     新人物有锁着的; 满级 + 全通关的全开着; 1 级就算全通关了, 按等级锁的还锁着
	var audit := func(level: int, cleared: Dictionary) -> Dictionary:   # 数出锁着的区域 / 地牢各几个, 并记下和另算的是不是一致
		player.level = level
		game.cleared = cleared.duplicate()
		var result := {"areas": 0, "dungeons": 0, "same": true}
		for a in areas:
			var open := game.area_unlocked(a)
			result["same"] = result["same"] and open == _conditions_met([a.unlock], level, cleared)
			result["areas"] += 0 if open else 1
			for d in a.dungeons:
				open = game.dungeon_unlocked(d)
				result["same"] = result["same"] and open == _conditions_met([a.unlock, d.unlock], level, cleared)
				result["dungeons"] += 0 if open else 1
		return result
	var half := {}   # 排在双数的地牢都通关过(通关到最高一档)
	var n := 0
	for a in areas:
		for d in a.dungeons:
			n += 1
			if n % 2 == 0:
				half[d.id] = WorldDB.difficulty_count()
	var fresh: Dictionary = audit.call(1, {})
	var half_way: Dictionary = audit.call(top / 2, half)
	var all_open: Dictionary = audit.call(top, everyone)
	var low_clear: Dictionary = audit.call(1, everyone)
	_check(fresh["same"] and half_way["same"] and all_open["same"] and low_clear["same"],
		"UNLOCK: a new character, half cleared at Lv.%d, everything cleared at max level, level 1 with everything cleared: Game agrees with the conditions in the config" % (top / 2))
	_check(fresh["areas"] > 0 and fresh["dungeons"] > 0 and all_open["areas"] == 0 and all_open["dungeons"] == 0,
		"UNLOCK: a new character finds %d locked regions and %d locked dungeons; at max level with everything cleared they are all open" % [fresh["areas"], fresh["dungeons"]])
	_check(low_clear["dungeons"] > 0, "UNLOCK: clearing everything at level 1 still leaves the dungeons locked by level locked (%d)" % low_clear["dungeons"])

	# --- 还差什么: 地牢自己的条件和它所属区域的合起来; 等级已经够了的写 0, 通关过了的不列
	player.level = 1
	game.cleared = {}
	var both: GameData.DungeonDef = null   # 自己的条件里既要等级又要通关别的地牢的地牢
	for a in areas:
		for d in a.dungeons:
			if both == null and d.unlock != null and d.unlock.level > 0 and not d.unlock.cleared.is_empty():
				both = d
	_check(both != null, "UNLOCK: setup - the config has a dungeon that needs both a level and a cleared dungeon")
	if both == null:
		await _drop(main)
		return
	var owner: GameData.AreaDef = WorldDB.area_of(both.id)
	var state: Dictionary = game.unlock_state(both)
	var wants: Array[String] = []
	for u: GameData.UnlockDef in [owner.unlock, both.unlock]:
		if u != null:
			for id in u.cleared:
				if not wants.has(id):
					wants.append(id)
	var missing_ok := (state["missing"] as Array).size() == wants.size()
	for i in wants.size():
		missing_ok = missing_ok and (state["missing"] as Array)[i] == WorldDB.dungeon(wants[i])
	_check(not state["ok"] and state["level"] == maxi(_unlock_level(owner.unlock), _unlock_level(both.unlock)) and missing_ok,
		"UNLOCK: unlock_state lists the level still needed and the dungeons still to clear (the dungeon's own and its region's together)")
	var plain: Dictionary = game.unlock_state(WorldDB.dungeon("forest_trail"))
	_check(plain["ok"] and plain["level"] == 0 and (plain["missing"] as Array).is_empty() and game.unlock_state(_test_dungeon_def())["ok"],
		"UNLOCK: a dungeon without conditions - in the config or not - has nothing left to ask for")
	var none: Dictionary = game.unlock_state(null)
	_check(none.has("ok") and not none["ok"] and none.has("level") and none["level"] == 0, "UNLOCK: no dungeon at all is never open, and asks for nothing")
	player.level = top
	game.cleared = {}
	var level_met: Dictionary = game.unlock_state(both)
	game.cleared = {wants[0]: 1}
	var partial: Dictionary = game.unlock_state(both)
	player.level = 1
	game.cleared = {}
	_check(level_met["level"] == 0 and (level_met["missing"] as Array).size() == wants.size() and not level_met["ok"]
		and (partial["missing"] as Array).size() == maxi(wants.size() - 1, 0) and partial["ok"] == (wants.size() <= 1),
		"UNLOCK: a level that is reached is no longer listed, a dungeon that was cleared drops off the list")

	# --- 升级开出东西: 到了第一个有等级条件的等级, 新开的区域 / 地牢报上去(unlocks_announced), 头顶飘字; 再升一级什么都没开就不报
	var lift := 0   # 最小的 > 1 的等级条件
	for a in areas:
		if a.unlock != null and a.unlock.level > 1:
			lift = mini(lift, a.unlock.level) if lift > 0 else a.unlock.level
		for d in a.dungeons:
			if d.unlock != null and d.unlock.level > 1:
				lift = mini(lift, d.unlock.level) if lift > 0 else d.unlock.level
	_check(lift > 1, "UNLOCK: setup - the test data locks something by a level above 1 (Lv.%d)" % lift)
	# 这一段不手动对快照(直接改等级 / 通关记录不会重算): 第一次升级靠的是开局记下的那一份——一直开着的那几个不算"刚开的"
	player.level = lift - 1
	game.cleared = {}
	var announced: Array = []   # 每一回的 [新开的区域, 新开的地牢]
	game.unlocks_announced.connect(func(a: Array, d: Array) -> void: announced.append([a, d]))
	player.gain_exp(CharacterDB.exp_to_next(lift - 1))
	await _step(2)
	var want: Array = _newly_opened([lift - 1, {}], [lift, {}])
	_check(player.level == lift and announced.size() == 1 and announced[0][0] == want[0] and announced[0][1] == want[1]
		and (not (want[0] as Array).is_empty() or not (want[1] as Array).is_empty()),
		"UNLOCK: the level-up that reaches a locked region / dungeon announces exactly what opened: a region opening for the first time, and dungeons opening in regions that were already open  [%d regions / %d dungeons]"
		% [(want[0] as Array).size(), (want[1] as Array).size()])
	var floated := _floating(main, "LEVEL UP!  Lv.%d" % lift)
	for a in want[0]:
		floated = floated and _floating(main, "%s unlocked" % (a as GameData.AreaDef).display_name)
	for d in want[1]:
		floated = floated and _floating(main, "%s unlocked" % (d as GameData.DungeonDef).display_name)
	_check(floated, "UNLOCK: what opened is announced above the player's head, each by name, next to the level-up text")
	player.gain_exp(CharacterDB.exp_to_next(lift))
	await _step(2)
	var quiet: Array = _newly_opened([lift, {}], [lift + 1, {}])
	var quiet_count: int = 0 if (quiet[0] as Array).is_empty() and (quiet[1] as Array).is_empty() else 1
	_check(player.level == lift + 1 and announced.size() == 1 + quiet_count, "UNLOCK: a level-up that opens nothing announces nothing (one more level here opens %d things)" % [quiet_count])
	# 区域靠等级开的: 升到它的等级, 报的是区域自己, 它里面跟着一起开的地牢不单独报(也不飘字)
	var region_lift := 0   # 区域的等级条件里最小的那个(> 1)
	for a in areas:
		if a.unlock != null and a.unlock.level > 1:
			region_lift = mini(region_lift, a.unlock.level) if region_lift > 0 else a.unlock.level
	_check(region_lift > 1, "UNLOCK: setup - the test data locks a region by a level above 1 (Lv.%d)" % region_lift)
	player.level = region_lift - 1
	game.cleared = {}
	game._rescan_unlocks()
	var told := announced.size()   # 这之前报过几回
	player.gain_exp(CharacterDB.exp_to_next(region_lift - 1))
	await _step(2)
	want = _newly_opened([region_lift - 1, {}], [region_lift, {}])
	_check(player.level == region_lift and not (want[0] as Array).is_empty() and announced.size() == told + 1 and announced[told][0] == want[0] and announced[told][1] == want[1],
		"UNLOCK: the level-up that reaches a locked region's level announces the region itself and nothing else  [%d regions / %d dungeons]" % [(want[0] as Array).size(), (want[1] as Array).size()])
	floated = not (want[0] as Array).is_empty()
	for a in want[0]:
		var opened: GameData.AreaDef = a
		floated = floated and _floating(main, "%s unlocked" % opened.display_name)
		for d in opened.dungeons:
			if game.dungeon_unlocked(d):
				floated = floated and not _floating(main, "%s unlocked" % d.display_name)
	_check(floated, "UNLOCK: the region's name floats above the player's head; the dungeons that opened with it are not announced on their own")

	# --- 通关开出东西: 等级够了(满级), 通关了被别的条件等着的那一个地牢 -> 等着它的开了, 报一声; 同一个再通关一次不报
	player.level = top
	game.cleared = {}
	game._rescan_unlocks()
	var feeder: GameData.DungeonDef = null   # 被别的解锁条件指着的地牢
	for a in areas:
		for u: GameData.UnlockDef in [a.unlock]:
			if feeder == null and u != null and not u.cleared.is_empty():
				feeder = WorldDB.dungeon(u.cleared[0])
		for d in a.dungeons:
			if feeder == null and d.unlock != null and not d.unlock.cleared.is_empty():
				feeder = WorldDB.dungeon(d.unlock.cleared[0])
	_check(feeder != null and game.dungeon_unlocked(feeder), "UNLOCK: setup - a dungeon that other unlock conditions wait for is itself open at max level")
	if feeder == null:
		await _drop(main)
		return
	var count := announced.size()
	await game.enter_dungeon(feeder, DungeonLayout.from_cells(SINGLE, START, START), normal)
	await _step(2)
	_pacify(main)
	_kill_all(main)
	await _step(5)
	want = _newly_opened([top, {}], [top, {feeder.id: 1}])
	_check(game.cleared_rank(feeder.id) == 1 and announced.size() == count + 1 and announced[count][0] == want[0] and announced[count][1] == want[1],
		"UNLOCK: clearing the dungeon others wait for opens them and announces exactly those (%d regions / %d dungeons); ones that still wait for something else are not"
		% [(want[0] as Array).size(), (want[1] as Array).size()])
	floated = not (want[1] as Array).is_empty()
	for d in want[1]:
		floated = floated and _floating(main, "%s unlocked" % (d as GameData.DungeonDef).display_name)
	_check(floated, "UNLOCK: a dungeon that opened is announced above the player's head")
	count = announced.size()
	await _press("reset")
	await _settle(main)
	await _clear_boss_room(main)
	_check(game.cleared_rank(feeder.id) == 1 and announced.size() == count, "UNLOCK: clearing the same dungeon again announces nothing")
	# 区域靠通关开的(等级早就够了): 它往前要的地牢都当作通关过了, 只把最后那一个真的打一遍 -> 区域开了, 报的是区域;
	# 跟着区域一起开的地牢不单独报, 区域里还在等别的地牢的不报
	var late: GameData.AreaDef = null   # 第一个"要通关别的地牢才开"的区域
	for a in areas:
		if late == null and a.unlock != null and not a.unlock.cleared.is_empty():
			late = a
	_check(late != null, "UNLOCK: setup - the test data has a region that waits for a cleared dungeon")
	if late != null:
		var last: GameData.DungeonDef = WorldDB.dungeon(late.unlock.cleared[0])
		var pretend := _prerequisites_of(last)
		player.level = top
		game.cleared = pretend.duplicate()
		game._rescan_unlocks()
		count = announced.size()
		var entered_ok: bool = await game.enter_dungeon(last, DungeonLayout.from_cells(SINGLE, START, START), normal)
		await _step(2)
		_pacify(main)
		_kill_all(main)
		await _step(5)
		var after: Dictionary = pretend.duplicate()
		after[last.id] = 1
		want = _newly_opened([top, pretend], [top, after])
		var named: Array = []
		for a in want[0]:
			named.append((a as GameData.AreaDef).id)
		_check(entered_ok and game.cleared_rank(last.id) == 1 and announced.size() == count + 1 and announced[count][0] == want[0] and announced[count][1] == want[1]
			and (want[0] as Array).has(late) and not game.dungeon_unlocked(WorldDB.dungeon(late.dungeons[1].id) if late.dungeons.size() > 1 else last),
			"UNLOCK: clearing the dungeon a region waits for opens that region and announces it [%s]; dungeons opening with it are not announced on their own, and ones still waiting for their own cleared dungeon stay locked"
			% str(named))
		floated = _floating(main, "%s unlocked" % late.display_name)
		for d in late.dungeons:
			if game.dungeon_unlocked(d):
				floated = floated and not _floating(main, "%s unlocked" % d.display_name)
		_check(floated, "UNLOCK: the region's name floats above the player's head, the dungeons that opened with it do not")

	# --- 锁着的地牢进不去: 直接调 enter_dungeon 也不进; 测试里自己拼的、不在配置里的地牢没有条件, 照旧能进
	await game.enter_town()
	await _settle(main)
	player.level = 1
	game.cleared = {}
	var shut: GameData.DungeonDef = null
	for a in areas:
		for d in a.dungeons:
			if shut == null and not game.dungeon_unlocked(d):
				shut = d
	var last_entered := game.current_dungeon
	var refused: bool = await game.enter_dungeon(shut, DungeonLayout.from_cells(SINGLE, START, START), normal)
	_check(shut != null and not refused and game.place is PlaceMap and not game.transitioning and game.current_dungeon == last_entered,
		"UNLOCK: enter_dungeon refuses a locked dungeon even when called directly: nothing happens (still the last dungeon entered)")
	var own: bool = await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START), normal)
	_check(own and game.place is Dungeon, "UNLOCK: a dungeon of the test's own (not in the config) has no conditions and can be entered")
	await game.enter_town()
	await _settle(main)

	# --- 大地图(新人物): 开在第一个区域的第一个地牢上(测试数据里它不锁着); 地牢列表里锁着的行是灰的
	player.level = 1
	game.cleared = {}
	await _press("toggle_world_map")
	await _step(2)
	var rows_ok := map.is_open() and not map.dungeon_locked() and not map.enter_button().disabled and map.selected_dungeon() == first.dungeons[0]
	var greyed := 0
	for i in first.dungeons.size():
		rows_ok = rows_ok and map.row(i).locked == (not game.dungeon_unlocked(first.dungeons[i]))
		greyed += 1 if map.row(i).locked else 0
	_check(rows_ok and greyed > 0 and greyed < first.dungeons.size(), "MAP: the map opens on an unlocked dungeon; each row of the list shows whether its dungeon is still locked (%d of %d are)" % [greyed, first.dungeons.size()])
	# 只差等级的地牢: 点标记选得中, Enter 是灰的, 难度块全锁着, 面板下面一直红字写着要到几级(不是闪一下的); 直接调 _on_enter 也不进
	var by_level: GameData.DungeonDef = null
	for a in areas:
		for d in a.dungeons:
			var st: Dictionary = game.unlock_state(d)
			if by_level == null and not st["ok"] and st["level"] > 0 and (st["missing"] as Array).is_empty():
				by_level = d
	_check(by_level != null, "MAP: setup - at level 1 the config has a dungeon that only lacks a level")
	if by_level == null:
		await _drop(main)
		return
	var reason := "Locked  ·  reach Lv.%d" % game.unlock_state(by_level)["level"]
	await _mouse_click(map.marker_center(by_level))
	_check(map.selected_dungeon() == by_level and map.selected_area() == WorldDB.area_of(by_level.id) and map.dungeon_locked()
		and map.enter_button().disabled and map.status_text() == reason,
		"MAP: clicking a locked dungeon's marker selects it, Enter is disabled and the panel says what level it needs  [%s]" % map.status_text())
	var chips_locked := true
	for i in WorldDB.difficulty_count():
		chips_locked = chips_locked and map.chip(i).locked and not map.chip(i).selected
	_check(chips_locked, "MAP: every difficulty chip is locked while the dungeon itself is locked")
	await _step(200)   # 不是闪一下就换回去的提示: 过了闪的时间还在
	_check(map.status_text() == reason, "MAP: the reason stays (it is not a message that fades)")
	map._on_enter()
	_check(map.is_open() and game.place is PlaceMap and not game.transitioning, "MAP: Enter on a locked dungeon does nothing, even called directly")
	await _mouse_click(map.chip(1).get_global_rect().get_center())   # 难度上也没解锁的第二档: 写的是地牢的原因, 不是"先通关普通"
	_check(map.status_text() == reason, "MAP: clicking a difficulty chip of a locked dungeon repeats the dungeon's reason  [%s]" % map.status_text())
	# 两样都差的: 锁着的区域也点得中(选中它的第一个地牢), 再点它那一行 -> 等级和要通关的地牢都写出来
	await _mouse_click(map.area_center(owner))
	_check(map.selected_area() == owner and map.selected_dungeon() == owner.dungeons[0] and map.dungeon_locked() and map.row(0).locked,
		"MAP: a locked region can be selected too, on its first dungeon (which is locked with it)")
	var k := owner.dungeons.find(both)
	await _mouse_click(map.row(k).get_global_rect().get_center())
	var names: PackedStringArray = []
	for d in game.unlock_state(both)["missing"]:
		names.append((d as GameData.DungeonDef).display_name)
	_check(k >= 0 and map.selected_dungeon() == both and map.row(k).locked and map.enter_button().disabled
		and map.status_text() == "Locked  ·  reach Lv.%d  ·  clear %s first" % [game.unlock_state(both)["level"], ", ".join(names)],
		"MAP: clicking the row of a dungeon that needs both a level and a cleared dungeon says so  [%s]" % map.status_text())
	# 中文: 同一句原因跟着语言走
	I18n.set_locale("zh_CN")
	await _step(2)
	var names_zh: PackedStringArray = []
	for d in game.unlock_state(both)["missing"]:
		names_zh.append(I18n.t((d as GameData.DungeonDef).display_name))
	_check(map.status_text() == "没解锁  ·  需要达到 Lv.%d  ·  先通关「%s」" % [game.unlock_state(both)["level"], ", ".join(names_zh)],
		"MAP: in Chinese the reason reads the same way  [%s]" % map.status_text())
	await _mouse_click(map.marker_center(by_level))
	_check(map.status_text() == "没解锁  ·  需要达到 Lv.%d" % game.unlock_state(by_level)["level"], "MAP: in Chinese the level-only reason too  [%s]" % map.status_text())
	I18n.set_locale("en")
	await _step(2)
	_check(map.status_text() == reason, "MAP: back in English the reason follows")

	# --- 等级够了(满级, 什么都没通关过): 只差等级的开了(Enter 能用, 难度块回到各档自己的锁); 只差通关的写着要先通关谁
	await _press("toggle_world_map")
	player.level = top
	await _press("toggle_world_map")
	await _step(2)
	await _mouse_click(map.marker_center(by_level))
	_check(not map.dungeon_locked() and not map.enter_button().disabled and not map.chip(0).locked and map.chip(1).locked
		and not map.status_text().begins_with("Locked"),
		"MAP: the dungeon that only needed a level is open now: Enter works and the difficulties are back to their own locks  [%s]" % map.status_text())
	var by_clear: GameData.DungeonDef = null   # 等级已经够了、只差通关别的地牢
	for a in areas:
		for d in a.dungeons:
			var st: Dictionary = game.unlock_state(d)
			if by_clear == null and not st["ok"] and st["level"] == 0 and not (st["missing"] as Array).is_empty():
				by_clear = d
	_check(by_clear != null, "MAP: setup - at max level with nothing cleared the config has a dungeon that only lacks a cleared dungeon")
	if by_clear == null:
		await _drop(main)
		return
	await _mouse_click(map.marker_center(by_clear))
	var owes: PackedStringArray = []
	for d in game.unlock_state(by_clear)["missing"]:
		owes.append((d as GameData.DungeonDef).display_name)
	_check(map.dungeon_locked() and map.enter_button().disabled and map.status_text() == "Locked  ·  clear %s first" % ", ".join(owes),
		"MAP: a dungeon whose level is reached but that waits for a cleared dungeon names only that dungeon  [%s]" % map.status_text())
	# 通关了它等的地牢之后(等级早就够了): 这一行不再是灰的, Enter 能用, 点进去就是它
	game.cleared = {}
	for d in game.unlock_state(by_clear)["missing"]:
		game.cleared[(d as GameData.DungeonDef).id] = 1
	await _press("toggle_world_map")
	await _press("toggle_world_map")
	await _step(2)
	var k2: int = WorldDB.area_of(by_clear.id).dungeons.find(by_clear)
	_check(map.selected_dungeon() == by_clear and not map.dungeon_locked() and not map.row(k2).locked and not map.enter_button().disabled
		and not map.status_text().begins_with("Locked"), "MAP: once the dungeon it waits for is cleared it is open too, and its row is no longer greyed")
	await _mouse_click(map.enter_button().get_global_rect().get_center())
	await _settle(main)
	_check(game.place is Dungeon and (game.place as Dungeon).def == by_clear, "MAP: Enter now goes into the dungeon that was locked")
	await game.enter_town()
	await _settle(main)

	# --- 城镇里通往锁着区域的门: 照样打开大地图并选中那个区域(看得到它为什么锁着)
	player.level = 1
	game.cleared = {}
	var town := game.place as PlaceMap
	var shut_area: GameData.AreaDef = null
	for a in areas:
		if shut_area == null and not game.area_unlocked(a):
			shut_area = a
	_check(shut_area != null and _district_of_gate(town, shut_area.id) != null, "GATE: setup - at level 1 the config has a locked region, with a gate in town")
	if shut_area != null and _district_of_gate(town, shut_area.id) != null:
		var district := _district_of_gate(town, shut_area.id)
		town.jump_to(district.cell)
		await _step(2)
		var entered: bool = await _walk_into_portal(main, district.portals[0])
		_check(entered and map.is_open() and map.selected_area() == shut_area and map.dungeon_locked() and map.enter_button().disabled
			and map.status_text().begins_with("Locked"), "GATE: walking into the gate of a locked region opens the map on that region, its first dungeon locked with the reason below")
		await _press("ui_cancel")
	else:
		await _press("toggle_world_map")   # 大地图还开着: 关掉, 后面的段落从城镇里开始

	# --- 存档: 开没开不用多存(等级和通关记录本来就在存档里); 读档回来开着的还开着, 也不算"刚开的"(不飘字)
	player.level = lift
	game.cleared = {feeder.id: 1}
	game.save_game()
	var keys: Array = game.progress().keys()
	keys.sort()
	_check(keys == ["cleared", "created", "player", "saved", "version"], "UNLOCK SAVE: the save holds nothing extra for unlocks (the level and the clear record already say it)  %s" % str(keys))
	await _drop(main)
	main = await _spawn_saved()
	game = _game(main)
	player = _player(main)
	await _step(3)
	var restored := player.level == lift and game.cleared_rank(feeder.id) == 1
	for a in areas:
		restored = restored and game.area_unlocked(a) == _conditions_met([a.unlock], lift, {feeder.id: 1})
		for d in a.dungeons:
			restored = restored and game.dungeon_unlocked(d) == _conditions_met([a.unlock, d.unlock], lift, {feeder.id: 1})
	_check(restored and not _floating_with(main, "unlocked"), "UNLOCK SAVE: after loading the save the same regions / dungeons are open, and nothing is announced as newly opened")
	await _drop(main)

# ---------------------------------------------------------------- 碰撞管理器的登记表
## 换房间时旧房间整个被释放。BattleSpace 的实体 / 障碍列表里不能留下已经释放的节点:
## 调试绘制和地形查询都直接遍历这两个列表, 碰到已释放的节点在编辑器里报错, 脱离编辑器运行时直接崩溃。
## 时机: queue_free() 的节点要到"下一帧物理步末尾"才真正释放, 所以在那一帧的 process_frame 之后检查。
func _test_registry() -> void:
	var main := await _spawn_main()
	var d := _dungeon(main)
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	# 下面那个房间在这个种子下有 2 块障碍: 最后要比"登记表里的障碍 = 新房间里的障碍", 得有障碍可比
	var cross := DungeonLayout.from_cells(CROSS, START, BOSS)
	cross.rng_seed = 1
	d.build(cross)
	await _step(2)
	# 起点房里放一块石头和一只怪物, 然后从下面的前门离开(下面的房间里有障碍和怪物): 它们会随旧房间一起释放
	var old_room := d.room
	var block := Obstacle.new()
	block.size = Vector2(80, 40)
	block.position = _at(main, Vector2(420, 380))
	old_room.world.add_child(block)
	var slime := _spawn_monster(main, "slime", Vector2(700, 470))
	_check(battle.obstacles.has(block) and battle.entities.has(slime) and battle.entities.has(player), "REGISTRY: the player, the monster and the obstacle in the room are listed")
	var went: bool = await _walk_into_door(main, DungeonLayout.Dir.DOWN, Vector2(640, 520))
	_pacify(main)
	_check(went and d.cell == Vector2i(0, 1), "REGISTRY: walking into the open front door starts a room change")
	# 切换在某一帧的处理阶段结束, 旧房间要到下一帧物理步末尾才真正释放。
	# 那一帧的 process_frame 之后, 调试绘制和下一帧开头的地形查询就会遍历列表
	while d.transitioning:
		await get_tree().physics_frame
	await get_tree().process_frame
	_check(not is_instance_valid(old_room), "REGISTRY: the old room is freed")
	_check(_all_alive(battle.obstacles) and _all_alive(battle.entities), "REGISTRY: nothing from the freed room is left in the obstacle / entity lists")
	_check(battle.first_obstacle(player.footprint_at(player.global_position)) == null, "REGISTRY: a terrain query right after the room change finds no stale obstacle")
	await _step(2)
	_check(battle.entities.has(player), "REGISTRY: the player stays registered after being moved into the new room")
	var monsters_listed := true
	for m in d.room.monsters:
		monsters_listed = monsters_listed and battle.entities.has(m)
	_check(monsters_listed and battle.entities.size() == d.room.monsters.size() + 1, "REGISTRY: the entity list is exactly the player + the new room's monsters (%d)" % battle.entities.size())
	_check(battle.obstacles.size() == _obstacles_in(d.room).size() and battle.obstacles.size() > 0 and battle.obstacles.all(func(o: Obstacle) -> bool: return o.get_parent() == d.room.world),
		"REGISTRY: the obstacle list is exactly the new room's obstacles (%d)" % battle.obstacles.size())
	await _drop(main)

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

## 房间里的障碍离怪物的堆最近多远(按"往外放这么大一圈刚好碰上"算; 没有障碍或者没有堆时是一个很大的数)。
## 障碍的占地区域是世界坐标, 堆的范围是房间内坐标: 先换到房间里再比
func _pack_clearance(r: Room) -> float:
	var best := 1.0e9
	for ob in _obstacles_in(r):
		var fp := Rect2(r.to_local(ob.global_position), ob.size)
		for p in r.packs:
			var dx := maxf(0.0, maxf(p.position.x - fp.end.x, fp.position.x - p.end.x))
			var dy := maxf(0.0, maxf(p.position.y - fp.end.y, fp.position.y - p.end.y))
			best = minf(best, maxf(dx, dy))
	return best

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

# ---------------------------------------------------------------- 怪物表
## data/monsters.json 能读出来, 而且每一项都写得对(数值合理、引用的掉落表都在、经验不小于 0);
## spawn 出来的怪物带着表里的数据、攻击数据是各自的一份; 写错的地方 MonsterDB 会报出来
func _test_monsters_config() -> void:
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "MONSTER CONFIG: monsters.json loads without errors  %s" % str(MonsterDB.errors))
	var ids := MonsterDB.ids()
	var fields_ok := ids.size() >= 3
	var refs_ok := true
	var sample := ""
	for id in ids:
		var def := MonsterDB.monster(id)
		fields_ok = fields_ok and MonsterDB.has(id) and def.id == id and def.display_name != "" and def.scene.begins_with("res://scenes/")
		fields_ok = fields_ok and def.hp >= 1 and def.cost >= 1 and def.move_speed > 0.0 and def.footprint.x > 0.0 and def.footprint.y > 0.0
		fields_ok = fields_ok and def.attack_range >= 0.0 and def.aggro_range >= 0.0 and def.attack_cooldown >= 0.0 and def.scale > 0.0
		# 普攻和每个技能的每一段判定都要能用: 动作有时长、判定不超出动作, 近身 / 飞行物的判定框有大小
		for a in _moves_of(def):
			for s in ([a] as Array) + a.segments:
				var seg := s as AttackDef
				fields_ok = fields_ok and seg.duration > 0.0 and seg.active_from <= seg.duration and seg.damage >= 0
				if seg.kind != AttackDef.Kind.FIELD:
					fields_ok = fields_ok and seg.box.size.x > 0.0 and seg.box.size.y > 0.0
				if seg.kind == AttackDef.Kind.MELEE:
					fields_ok = fields_ok and seg.active_to > seg.active_from and seg.active_to <= seg.duration
				else:
					fields_ok = fields_ok and seg.active_to == seg.active_from
		fields_ok = fields_ok and (def.attack != null or not def.skills.is_empty())
		refs_ok = refs_ok and (def.drop_table == "" or DropDB.has_table(def.drop_table)) and def.exp >= 0
		sample += "%s hp %d dmg %d; " % [id, def.hp, def.attack.damage if def.attack != null else -1]
	_check(fields_ok, "MONSTER CONFIG: every monster has a name and a scene, a cost in monster points, positive HP / speed / footprint and a usable attack or skill  [%s]" % sample)
	_check(refs_ok, "MONSTER CONFIG: every monster names a drop table that exists and carries an exp of 0 or more")
	var slime_def := MonsterDB.monster("slime")
	var ogre_def := MonsterDB.monster("ogre")
	var boss_def := MonsterDB.monster("ogre_boss")
	_check(slime_def != null and slime_def.cost == 20 and ogre_def != null and ogre_def.cost == 50 and boss_def != null and boss_def.cost == 500,
		"MONSTER CONFIG: every test monster carries a cost in monster points (slime 20, ogre 50, boss 500): the stronger it is, the more room it takes")
	_check(slime_def != null and slime_def.hp == 30 and slime_def.attack.damage == 6 and ogre_def != null and ogre_def.hp == 100 and ogre_def.attack.damage == 18
		and boss_def != null and boss_def.hp == 320 and boss_def.attack.damage == 24,
		"MONSTER CONFIG: the test monsters keep the numbers the scenes used to carry (slime 30 / 6, ogre 100 / 18, boss 320 / 24)")
	_check(boss_def != null and boss_def.scene == ogre_def.scene and boss_def.scale > 1.0 and boss_def.tint != Color.WHITE
		and DropDB.table(boss_def.drop_table) != null and boss_def.exp == 75,
		"MONSTER CONFIG: the boss is the ogre's scene with other numbers: scaled up, tinted, its own drop table and exp")
	_check(not MonsterDB.has("no_such") and MonsterDB.monster("no_such") == null, "MONSTER CONFIG: there is no monster outside the table")

	# spawn: 表里的数据套到了生成的怪物上; 攻击数据是复制的一份, 改一只怪不碰表
	var slime := MonsterDB.spawn("slime")
	var applied: bool = slime != null and slime.def == slime_def and slime.display_name == slime_def.display_name
	if slime != null:
		applied = applied and slime.max_hp == slime_def.hp and slime.move_speed == slime_def.move_speed and slime.footprint == slime_def.footprint
		applied = applied and slime.attack != null and slime.attack != slime_def.attack
		if slime.attack != null:
			var a := slime.attack
			var b := slime_def.attack
			applied = applied and a.anim == b.anim and a.duration == b.duration and a.active_from == b.active_from and a.active_to == b.active_to and a.box == b.box
			applied = applied and a.damage == b.damage and a.knockback == b.knockback and a.launch == b.launch and a.hitstop == b.hitstop and a.stun == b.stun and a.lunge == b.lunge
			a.damage = 999
		applied = applied and slime.attack_range == slime_def.attack_range and slime.aggro_range == slime_def.aggro_range and slime.attack_cooldown == slime_def.attack_cooldown
		applied = applied and slime.visual_scale == slime_def.scale and slime.tint == slime_def.tint and slime.drop_table == slime_def.drop_table and slime.exp == slime_def.exp
		slime.free()
	_check(applied, "MONSTER CONFIG: spawn builds a monster that carries its table entry's data, the attack as its own copy")
	_check(slime_def.attack.damage == 6 and slime_def.hp == 30, "MONSTER CONFIG: changing a spawned monster never touches the table")

	# 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "slime", "name": "Slime", "hp": 30, "cost": 20, "attack": {"duration": 0.36, "active_to": 0.24, "box": [2, 0, 46, 26]}, "drop_table": "slime", "exp": 5},
		{"id": "slime", "name": "Twice", "hp": 5, "cost": 20},
		{"name": "No Id", "hp": 5, "cost": 20},
		{"id": "bad", "name": "Bad", "scene": "res://scenes/nope.tscn", "hp": 0, "move_speed": -1, "footprint": [0, 12], "attack": "nope",
			"attack_range": -5, "aggro_range": "far", "attack_cooldown": -1, "scale": 0, "tint": "red", "drop_table": "no_such_table", "exp": -3, "extra": 1},
		{"id": "bad_hit", "name": "Bad Hit", "hp": 10, "cost": 10, "attack": {"active_from": 0.5, "active_to": 0.3, "box": [1, 2, 0], "damage": -1, "magic": true}},
		{"id": "bad_anim", "name": "Bad Anim", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10, "attack": {"anim": "smash", "box": [10, 0, 92, 150]}},
		{"id": "late_hit", "name": "Late Hit", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10, "attack": {"duration": 0.3, "active_from": 0.2, "active_to": 0.5, "box": [10, 0, 92, 150]}},
		{"id": "no_cost", "name": "No Cost", "scene": "res://scenes/ogre.tscn", "hp": 10},
		{"id": "bad_cost", "name": "Bad Cost", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 0},
		{"id": "frac_cost", "name": "Frac Cost", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 1.5},
		"junk",
		42,
	]})
	MonsterDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := MonsterDB.errors
	_check(MonsterDB.ids() == ["slime", "bad", "bad_hit", "bad_anim", "late_hit", "no_cost", "bad_cost", "frac_cost"], "MONSTER VALIDATION: broken monsters are reported instead of crashing (%d kept)" % MonsterDB.ids().size())
	_check(bad.size() == 27 and str(bad).contains("id 重复") and str(bad).contains("场景不存在") and str(bad).contains("没有掉落表") and str(bad).contains("exp(1 级时的经验)")
		and str(bad).contains("active_to") and str(bad).contains("smash") and str(bad).contains("不认识的字段") and str(bad).count("要有 cost") == 4,
		"MONSTER VALIDATION: all %d problems in the broken config are reported, a missing / zero / fractional cost among them (expected 27: magic on an attack is legal now)  %s" % [bad.size(), str(bad)])
	var fixed := MonsterDB.monster("bad")
	_check(fixed.hp == 1 and fixed.cost == 1 and fixed.move_speed == 0.0 and fixed.footprint == MonsterDB.DEFAULT_FOOTPRINT and fixed.attack == null and fixed.attack_range == 60.0
		and fixed.scale == 1.0 and fixed.tint == Color.WHITE and fixed.exp == 0 and MonsterDB.monster("bad_cost").cost == 1 and MonsterDB.monster("frac_cost").cost == 1,
		"MONSTER VALIDATION: broken numbers fall back to usable ones (cost 1, exp 0, no attack, default ranges, normal look)")
	var hit := MonsterDB.monster("bad_hit").attack
	_check(hit != null and hit.active_to == hit.active_from and hit.box == AttackDef.new().box and hit.damage == 10
		and MonsterDB.monster("late_hit").attack.active_to == 0.3,
		"MONSTER VALIDATION: a broken attack never strikes outside its own animation (window closed, box / damage put back, end pulled to the duration)")
	# 不写 scene 的怪用 res://scenes/<id>.tscn
	var plain := MonsterDB.spawn("slime")
	var default_scene: bool = plain != null and plain.get_node_or_null("Visual/Anim") != null and MonsterDB.monster("slime").scene == "res://scenes/slime.tscn"
	if plain != null:
		plain.free()
	_check(default_scene, "MONSTER VALIDATION: a monster without a scene is built from res://scenes/<id>.tscn")
	# 重新读真正的配置
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and MonsterDB.ids() == ids, "MONSTER VALIDATION: the real config loads again after the broken one")

# ---------------------------------------------------------------- 地牢刷什么怪
## data/world.json 里每个地牢的刷怪配置都写得对(怪物都在怪物表里、深度在范围内、每个单元的怪物值 >= 1、至少一种怪、有 Boss);
## 按房间取怪物组成的规则是对的(怪物值、单元数、深度、Boss 房、精英房); 写错的地方 WorldDB 会报出来
func _test_monster_spawns() -> void:
	WorldDB.ensure_loaded()
	var spawn_ok := true
	for a in WorldDB.areas():
		for d in a.dungeons:
			spawn_ok = spawn_ok and not d.monsters.is_empty() and d.boss != "" and MonsterDB.has(d.boss) and d.monster_budget >= 1
			for s in d.monsters + d.boss_minions + d.elites:
				spawn_ok = spawn_ok and MonsterDB.has(s.id) and s.from >= 0.0 and s.from <= 1.0
	_check(spawn_ok, "SPAWN CONFIG: every dungeon allows at least one monster and has a boss, all of them (elite spawns included) in the monster table, with depths in range and a positive monster budget")

	# 掷组成的规则(纯数据)。深度: 到起点房的距离 ÷ 到 Boss 房的距离
	var line := DungeonLayout.from_cells([Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)], Vector2i(0, 0), Vector2i(3, 0))
	_check(line.depth_of(Vector2i(0, 0)) == 0.0 and is_equal_approx(line.depth_of(Vector2i(1, 0)), 1.0 / 3.0) and is_equal_approx(line.depth_of(Vector2i(2, 0)), 2.0 / 3.0)
		and line.depth_of(Vector2i(3, 0)) == 1.0 and line.depth_of(Vector2i(9, 9)) == 0.0,
		"SPAWN RULE: a room's depth is its distance from the start room relative to the boss room (0 ... 1; a cell outside the layout is 0)")
	_check(not _allow("ogre", 0.35).appears_at(0.349) and _allow("ogre", 0.35).appears_at(0.35) and _allow("slime").appears_at(0.0),
		"SPAWN RULE: a monster appears from its depth on (one without a depth anywhere)")
	# 取组成的规则(纯数据)。怪物表: 史莱姆 20、食人魔 50、食人魔 Boss 500; 不配 monster_budget 时一个单元 100。
	# 一个单元的房间: 离起点近的只允许史莱姆, 正好 5 只(100); 过了一半两种都允许, 一只一只取到放不下为止
	var def := GameData.DungeonDef.new("t", "T", 1, 1)
	def.monsters = [_allow("slime"), _allow("ogre", 0.5)]
	def.boss = "ogre_boss"
	def.boss_minions = [_allow("slime")]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var near_ok := true
	var deep_ok := true
	var boss_ok := true
	var slime_least := 9
	var slime_most := 0
	var ogre_least := 9
	var ogre_most := 0
	var ogre_after_slime := false
	var ogre_before_slime := false
	var is_slime := func(id: String) -> bool: return id == "slime"
	var is_allowed := func(id: String) -> bool: return id == "slime" or id == "ogre"
	for i in 300:
		var near := def.roll_room(0.49, 1, rng)
		var deep := def.roll_room(0.5, 1, rng)
		var lineup := def.roll_boss_room(6, rng)
		near_ok = near_ok and near.size() == 5 and near.all(is_slime) and _cost_of(near) == 100
		# 只在允许的怪里取; 怪物值之和不超过 100; 剩下的连最便宜的一种(史莱姆 20)都放不下 = 取完了
		deep_ok = deep_ok and deep.all(is_allowed) and _cost_of(deep) <= 100 and 100 - _cost_of(deep) < GameData.DungeonDef.monster_cost("slime")
		# Boss 房 3 x 2 = 600: 扣掉 Boss 的 500 剩 100, 正好 5 只史莱姆跟班; Boss 在最前面
		boss_ok = boss_ok and lineup[0] == "ogre_boss" and lineup.count("ogre_boss") == 1 and lineup.size() == 6 and _cost_of(lineup) == 600
		var n_ogre := deep.count("ogre")
		var n_slime := deep.count("slime")
		slime_least = mini(slime_least, n_slime)
		slime_most = maxi(slime_most, n_slime)
		ogre_least = mini(ogre_least, n_ogre)
		ogre_most = maxi(ogre_most, n_ogre)
		if n_ogre > 0 and n_slime > 0:
			# 顺序 = 取出来的顺序: 食人魔可能排在史莱姆前面, 也可能排在后面
			ogre_after_slime = ogre_after_slime or deep.find("ogre") > deep.find("slime")
			ogre_before_slime = ogre_before_slime or deep.find("ogre") < deep.find("slime")
	_check(near_ok and deep_ok and boss_ok, "SPAWN RULE: a room has 100 monster points per unit and monsters are drawn one at a time from those allowed at its depth until none fits, never past the points; the boss leads its room and its own cost leaves the points for the minions")
	_check(slime_least == 0 and slime_most == 5 and ogre_least == 0 and ogre_most == 2 and ogre_after_slime and ogre_before_slime,
		"SPAWN RULE: over 300 rooms the draw brings up every mix, from five slimes to two ogres, the kinds interleaved in the order they were drawn (slimes %d~%d, ogres %d~%d)" % [slime_least, slime_most, ogre_least, ogre_most])
	# 怪物值跟着房间走: 4 个单元 = 400, 离起点近(只允许史莱姆)正好 20 只; 没有单元的房间什么都不刷
	var four := def.roll_room(0.49, 4, rng)
	_check(four.size() == 20 and _cost_of(four) == 400 and def.budget(4) == 400 and def.budget(1) == 100 and def.budget(0) == 0 and def.roll_room(0.49, 0, rng).is_empty() and def.roll_room(0.49, -3, rng).is_empty(),
		"SPAWN RULE: the points follow the room's size (4 units = 400 = twenty slimes); a room without units draws nothing")
	# 同一个种子取出来的一样(不同次、不同的随机数发生器)
	var rng_a := RandomNumberGenerator.new()
	var rng_b := RandomNumberGenerator.new()
	rng_a.seed = 99
	rng_b.seed = 99
	var first := []
	var second := []
	for i in 20:
		first.append(def.roll_room(0.5, 2, rng_a))
		second.append(def.roll_room(0.5, 2, rng_b))
	_check(first == second, "SPAWN RULE: the same seed draws the same rooms")
	# 每个单元的怪物值可以配: 30 -> 一只史莱姆(20)以后剩 10, 放不下; 10 -> 一个单元什么都不刷, 两个单元一只史莱姆
	def.monster_budget = 30
	var thin := def.roll_room(0.5, 1, rng)
	def.monster_budget = 10
	_check(thin.size() == 1 and thin[0] == "slime" and def.roll_room(0.5, 1, rng).is_empty() and def.roll_room(0.5, 2, rng) == ["slime"],
		"SPAWN RULE: a dungeon's points per unit are configurable (30: one slime, 10 left unused; 10: nothing in one unit, one slime in two)")
	def.monster_budget = GameData.DungeonDef.BUDGET_PER_UNIT
	# Boss 房: Boss 的怪物值(500)比房间还大的时候只有 Boss(3 个单元 300); 没配 Boss 的地牢跟班用整个房间的怪物值(2 个单元 200 = 10 只史莱姆)
	var small := GameData.DungeonDef.new("small", "Small", 1, 1)
	small.monsters = def.monsters
	small.boss = "ogre_boss"
	small.boss_minions = [_allow("slime")]
	var only_boss := small.roll_boss_room(3, rng)
	small.boss = ""
	_check(only_boss == ["ogre_boss"] and small.roll_boss_room(2, rng).size() == 10 and _cost_of(small.roll_boss_room(2, rng)) == 200,
		"SPAWN RULE: a boss dearer than its room comes alone; without a boss the minions use the whole room")
	# 精英房 = 固定几只精英 + 照普通房间取的小怪(def 现在配了 elites = 食人魔 from 0.5 / 史莱姆, 不写 elite_count = 1 只):
	# 那 1 只从 elites 里抽, 不看深度和怪物值; 后面是普通房间的那一份(近处 5 只史莱姆, 深处取到放不下)。奇遇房: 不刷怪
	def.elites = [_allow("ogre", 0.5), _allow("slime")]
	var is_elite := func(id: String) -> bool: return id == "ogre" or id == "slime"
	var elite_near := _elite_room(def, 0.49, 1, rng)
	var elite_deep := _elite_room(def, 0.5, 1, rng)
	_check(elite_near.size() == 6 and is_elite.call(elite_near[0]) and elite_near.slice(1) == ["slime", "slime", "slime", "slime", "slime"]
		and is_elite.call(elite_deep[0]) and elite_deep.slice(1).all(is_allowed) and _cost_of(elite_deep.slice(1)) <= 100 and 100 - _cost_of(elite_deep.slice(1)) < 20 and def.roll_event_room(rng).is_empty(),
		"SPAWN RULE: an elite room is its fixed elite plus a normal room's draw (the minions follow depth and points); an event room draws nothing  %s / %s" % [str(elite_near), str(elite_deep)])
	var fixed := GameData.DungeonDef.new("f", "F", 1, 1)
	fixed.monsters = [_allow("slime")]
	fixed.elites = []
	_check(_elite_room(fixed, 1.0, 2, rng).size() == 10 and fixed.elite_rooms == 0 and fixed.event_rooms == 0 and fixed.roll_boss_room(6, rng).is_empty(),
		"SPAWN RULE: a dungeon without elite spawns draws its elite rooms like normal rooms; the room counts default to 0; no boss / minions = an empty boss room")
	# 怪物表里没有的怪不会被取到(配置校验会报出来; 万一漏到这里也不卡住)
	var stray := GameData.DungeonDef.new("s", "S", 1, 1)
	stray.monsters = [_allow("no_such_monster"), _allow("slime")]
	_check(stray.roll_room(1.0, 1, rng).size() == 5, "SPAWN RULE: a monster that is not in the table is never drawn")

	# 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	WorldDB._reset()
	WorldDB._parse({
		"difficulties": [{"id": "normal", "name": "Normal"}],
		"regions": [{"id": "r", "name": "R", "dungeons": [
			{"id": "d_ok", "name": "OK", "monsters": [{"id": "slime"}, {"id": "ogre", "from": 0.5}], "boss": "ogre_boss", "boss_minions": [{"id": "slime"}],
				"elites": [{"id": "ogre"}], "elite_rooms": 1, "event_rooms": 1, "monster_budget": 250},
			{"id": "d_none", "name": "None"},
			{"id": "d_bad", "name": "Bad", "elites": [{"id": "no_such_monster"}, {"id": "ogre", "count": 1}], "monsters": [
				{"id": "no_such_monster"},
				{"id": "slime", "count": 2},
				{"id": "slime", "from": 1.5},
				{"id": "slime", "from": "deep"},
				{"id": "slime", "extra": 1},
				{"count": 1},
				"junk",
			], "boss": "no_such_boss", "boss_minions": "nope", "monster_budget": 0},
			{"id": "d_allbad", "name": "AllBad", "monsters": [{"id": "no_such"}], "boss": "ogre_boss"},
			{"id": "d_str", "name": "Str", "monsters": "slime", "elites": "nope", "boss": "ogre_boss"},
		]}],
	})
	WorldDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := WorldDB.errors
	# 还写着 count 的条目(普通房 2 条、精英房 1 条): 每条报一个"不认识的字段"(str() 里引号是转义过的, 所以一条一条看)
	var leftover_counts := 0
	for e in bad:
		if e.contains("不认识的字段 'count'"):
			leftover_counts += 1
	_check(bad.size() == 20 and str(bad).contains("怪物表里没有这种怪物") and str(bad).contains("至少") and str(bad).contains("要有 boss")
		and str(bad).contains("elites") and str(bad).contains("monster_budget") and leftover_counts == 3,
		"SPAWN VALIDATION: all %d problems in the broken config are reported, a leftover count (%d entries) and a zero monster budget among them (expected 20)  %s" % [bad.size(), leftover_counts, str(bad)])
	var ok := WorldDB.dungeon("d_ok")
	_check(ok != null and ok.monsters.size() == 2 and ok.monsters[0].id == "slime" and ok.monsters[0].from == 0.0
		and ok.monsters[1].id == "ogre" and ok.monsters[1].from == 0.5
		and ok.boss == "ogre_boss" and ok.boss_minions.size() == 1 and ok.boss_minions[0].id == "slime" and ok.boss_minions[0].from == 0.0
		and ok.elites.size() == 1 and ok.elites[0].id == "ogre" and ok.elite_rooms == 1 and ok.event_rooms == 1 and ok.monster_budget == 250 and ok.budget(2) == 500,
		"SPAWN VALIDATION: a well-formed dungeon keeps its spawns, its boss and its minions, its elite spawns, its room counts and its points per unit")
	var broken := WorldDB.dungeon("d_bad")
	_check(broken != null and broken.monsters.size() == 4 and broken.boss == "" and broken.boss_minions.is_empty() and broken.roll_boss_room(6, rng).is_empty()
		and broken.elites.size() == 1 and broken.elites[0].id == "ogre" and WorldDB.dungeon("d_str").elites.is_empty(),
		"SPAWN VALIDATION: a dungeon with broken spawns keeps only the usable entries (a leftover count is reported, the entry stays; elite spawns too); a boss that does not exist is dropped")
	_check(broken != null and broken.monsters[0].from == 0.0 and broken.monsters[1].from == 1.0 and broken.monsters[2].from == 0.0 and broken.monsters[3].from == 0.0 and broken.monster_budget == 100,
		"SPAWN VALIDATION: a depth out of range is pulled back (too deep = as deep as possible, not a number = anywhere), a broken monster budget falls back to 100")
	_check(WorldDB.dungeon("d_none") != null and WorldDB.dungeon("d_none").monsters.is_empty() and WorldDB.dungeon("d_none").boss == "", "SPAWN VALIDATION: a dungeon that spawns nothing is kept (the errors are on record)")
	# 重新读真正的配置
	WorldDB._reset()
	WorldDB.ensure_loaded()
	_check(WorldDB.errors.is_empty() and WorldDB.dungeon("forest_trail") != null and not WorldDB.dungeon("forest_trail").monsters.is_empty()
		and WorldDB.dungeon("forest_trail").monster_budget == 100, "SPAWN VALIDATION: the real config loads again after the broken one (100 points per unit unless a dungeon says otherwise)")

# ---------------------------------------------------------------- 抽怪的规则(纯数据)
## 地牢允许的怪各带权重(weight)和一个房间里的上限(max); 精英房 = 固定几只精英(elite_count, 一个数或范围; 精英按权重抽、不看怪物值和深度)
## + 照普通房间取的小怪。规则都在 GameData.DungeonDef 里, 这里按怪物表里的怪物值算(史莱姆 20、食人魔 50 ...)
func _test_spawn_rules() -> void:
	WorldDB.ensure_loaded()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	# 权重: 一个房间第一次抽中谁只看权重(深度 1.0 时史莱姆 20 / 食人魔 50 都放得下 100)。
	# 不写权重 = 等概率; 3 : 1 = 四分之三; 同一种怪写两遍 = 两个候选 = 三分之二。各 400 次, 留了 4 个标准差以上
	var first_slime := func(def: GameData.DungeonDef) -> int:
		var n := 0
		for i in 400:
			if def.roll_room(1.0, 1, rng)[0] == "slime":
				n += 1
		return n
	var even := GameData.DungeonDef.new("even", "Even", 1, 1)
	even.monsters = [_allow("slime"), _allow("ogre", 0.5)]
	var heavy := GameData.DungeonDef.new("heavy", "Heavy", 1, 1)
	heavy.monsters = [_allow("slime", 0.0, 3.0), _allow("ogre", 0.5)]
	var twice := GameData.DungeonDef.new("twice", "Twice", 1, 1)
	twice.monsters = [_allow("slime"), _allow("slime"), _allow("ogre", 0.5)]
	var n_even: int = first_slime.call(even)
	var n_heavy: int = first_slime.call(heavy)
	var n_twice: int = first_slime.call(twice)
	_check(absi(n_even - 200) <= 45 and absi(n_heavy - 300) <= 40 and absi(n_twice - 267) <= 45,
		"SPAWN WEIGHT: the first draw of a room follows the weights - equal by default (%d of 400), 3 : 1 draws the heavy kind three times as often (%d), a kind listed twice twice as often (%d)" % [n_even, n_heavy, n_twice])

	# 上限: 食人魔一个房间最多 1 只(上限不是保底: 抽不到就一只都没有, 5 只史莱姆), 抽到了其余的怪物值用史莱姆填到放不下
	# (50 + 20 + 20 = 90, 剩 10 放不下); 200 个房间里只有这两种样子, 两种都出现过
	var capped := GameData.DungeonDef.new("capped", "Capped", 1, 1)
	capped.monsters = [_allow("slime"), _allow("ogre", 0.0, 1.0, 1)]
	var capped_ok := true
	var with_ogre := 0
	for i in 200:
		var lineup := capped.roll_room(1.0, 1, rng)
		var ogres := lineup.count("ogre")
		with_ogre += 1 if ogres == 1 else 0
		capped_ok = capped_ok and ((ogres == 0 and lineup.count("slime") == 5) or (ogres == 1 and lineup.count("slime") == 2))
	# 只有史莱姆、一个房间最多 2 只: 怪物值还放得下也不出(取完了 = 每种都放不下或者都到了上限), 大房间也一样
	var few := GameData.DungeonDef.new("few", "Few", 1, 1)
	few.monsters = [_allow("slime", 0.0, 1.0, 2)]
	# 上限按怪物 id 数: 同一种怪写了两条、都写 2, 一个房间一共还是 2 只; 只有一条写了上限, 另一条照出(到不了上限)
	var both := GameData.DungeonDef.new("both", "Both", 1, 1)
	both.monsters = [_allow("slime", 0.0, 1.0, 2), _allow("slime", 0.0, 1.0, 2)]
	var one := GameData.DungeonDef.new("one", "One", 1, 1)
	one.monsters = [_allow("slime", 0.0, 1.0, 2), _allow("slime")]
	# 上限比怪物值放得下的还大: 还是怪物值说了算(100 放得下 2 只食人魔)
	var plenty := GameData.DungeonDef.new("plenty", "Plenty", 1, 1)
	plenty.monsters = [_allow("ogre", 0.0, 1.0, 9)]
	_check(capped_ok and with_ogre > 50 and few.roll_room(1.0, 1, rng).size() == 2 and few.roll_room(1.0, 4, rng).size() == 2
		and both.roll_room(1.0, 1, rng).size() == 2 and one.roll_room(1.0, 1, rng).size() == 5 and plenty.roll_room(1.0, 1, rng).size() == 2,
		"SPAWN CAP: max limits a kind per room - at most one ogre (%d rooms of 200 had him; a cap is no guarantee), the points left go to the others; a kind alone stops at its cap with points to spare (two in a one-unit room, and in a four-unit one); the cap counts the kind (two capped entries still give two); an uncapped twin entry keeps spawning; a cap above what the points allow changes nothing" % with_ogre)
	# 跟班也看上限(Boss 房 3 x 2 = 600, 扣掉 Boss 的 500 本来放得下 5 只史莱姆, 最多 1 只就只有 1 只); 上限是一个房间一份
	capped.boss = "ogre_boss"
	capped.boss_minions = [_allow("slime", 0.0, 1.0, 1)]
	var beside := capped.roll_boss_room(6, rng)
	_check(beside == ["ogre_boss", "slime"] and few.roll_room(1.0, 1, rng).size() == 2 and few.roll_room(1.0, 1, rng).size() == 2,
		"SPAWN CAP: the cap holds for the boss's minions too (one slime beside the boss), and it is counted per room  %s" % str(beside))

	# 精英: 不写 elite_count = 1 只, 从 elites 里抽, 不看怪物值(一个单元只有 10 怪物值也照抽)和深度(from 0.9 的也抽得到)
	var led := GameData.DungeonDef.new("led", "Led", 1, 1)
	led.monsters = [_allow("slime")]
	led.elites = [_allow("ogre", 0.9)]
	led.monster_budget = 10
	var one_always := true
	for i in 100:
		one_always = one_always and led.roll_elites(rng) == ["ogre"]
	# 写一个数 = 就是这么多只; 写范围 = 每个房间在最少 ~ 最多里抽定(300 次里两头都抽得到);
	# 小怪放不下(10 怪物值放不下史莱姆)时精英房里只有精英
	led.elite_count = Vector2i(2, 2)
	var two_always := true
	for i in 100:
		two_always = two_always and led.roll_elites(rng) == ["ogre", "ogre"]
	led.elite_count = Vector2i(1, 3)
	var least := 99
	var most := 0
	var only_elites := true
	for i in 300:
		var picks := led.roll_elites(rng)
		least = mini(least, picks.size())
		most = maxi(most, picks.size())
		var n := _elite_room(led, 0.0, 1, rng).size()
		only_elites = only_elites and n >= 1 and n <= 3
	_check(one_always and two_always and least == 1 and most == 3 and only_elites,
		"SPAWN ELITE: an elite room holds a fixed number of elites drawn from the elite spawns whatever the points or the depth (one by default, two when set to 2, 1 ~ 3 when set to a range: both ends drawn); with no room for minions it holds the elites alone")
	# 精英按权重抽(食人魔 1 : 咒术史莱姆 3: 300 次里咒术史莱姆 225 次上下); 也看上限: 要 2 只精英、食人魔一个房间最多 1 只, 就不会出两只食人魔;
	# 候选都到上限了有几只算几只
	led.elite_count = Vector2i.ONE
	led.elites = [_allow("ogre"), _allow("hex_slime", 0.0, 3.0)]
	var n_hex := 0
	for i in 300:
		if led.roll_elites(rng)[0] == "hex_slime":
			n_hex += 1
	led.elite_count = Vector2i(2, 2)
	led.elites[0].room_max = 1
	var pair_ok := true
	for i in 300:
		var picks := led.roll_elites(rng)
		pair_ok = pair_ok and picks.size() == 2 and picks.count("ogre") <= 1 and picks.count("hex_slime") >= 1
	led.elites = [_allow("ogre", 0.0, 1.0, 1)]
	var short_ok := true
	for i in 50:
		short_ok = short_ok and led.roll_elites(rng) == ["ogre"]
	_check(absi(n_hex - 225) <= 35 and pair_ok and short_ok,
		"SPAWN ELITE: elites are drawn by weight (%d of 300 took the weight-3 kind), a capped kind is not drawn past its cap, and when every candidate is capped there are only as many elites as the caps allow" % n_hex)
	# 没配 elites: 一只精英都没有, 精英房就是普通房间
	led.monster_budget = 100
	led.elites = []
	_check(led.roll_elites(rng).is_empty() and _elite_room(led, 1.0, 2, rng).size() == 10, "SPAWN ELITE: a dungeon without elite spawns draws no elites - its elite room is just a normal room")
	# 精英房 = 精英 + 照普通房间取的小怪: 小怪看深度(食人魔 from 0.5), 用房间的全部怪物值(精英是另加的: 食人魔精英 50 + 5 只史莱姆 100)
	var mixed := GameData.DungeonDef.new("mixed", "Mixed", 1, 1)
	mixed.monsters = [_allow("slime"), _allow("ogre", 0.5)]
	mixed.elites = [_allow("ogre", 0.5)]
	var near := _elite_room(mixed, 0.49, 1, rng)
	var deep_ok := true
	for i in 200:
		var deep := _elite_room(mixed, 0.5, 1, rng)
		deep_ok = deep_ok and deep[0] == "ogre" and deep.size() >= 2 and deep.slice(1).all(func(id: String) -> bool: return id == "slime" or id == "ogre") \
			and _cost_of(deep.slice(1)) <= 100 and 100 - _cost_of(deep.slice(1)) < 20
	_check(near == ["ogre", "slime", "slime", "slime", "slime", "slime"] and deep_ok,
		"SPAWN ELITE: the elite room is the elite plus a normal room's draw - the minions follow depth (five slimes near the start, ogres possible deeper) and get the room's whole points, the elite's own cost on top  %s" % str(near))

	# 真正的配置: 新键都读得出来, 不写的还是默认(权重 1、不限、1 只精英)
	var trail := WorldDB.dungeon("forest_trail")
	var ruins := WorldDB.dungeon("thunder_ruins")
	var lab := WorldDB.dungeon("witch_lab")
	_check(trail != null and trail.monsters[0].weight == 1.0 and trail.monsters[0].room_max == 0 and trail.elites[0].weight == 1.0 and trail.elite_count == Vector2i.ONE
		and ruins.monsters[0].weight == 2.0 and ruins.monsters[0].room_max == 0 and ruins.monsters[1].room_max == 2 and ruins.monsters[1].weight == 1.0
		and lab.monsters[0].weight == 3.0 and WorldDB.dungeon("tower_base").elite_count == Vector2i(1, 2) and WorldDB.dungeon("sealed_hall").elite_count == Vector2i(2, 2),
		"SPAWN CONFIG: the real config carries the new keys - a weight of 2 and a cap of 2 per room (Thunder Ruins), a weight of 3 (Witch's Laboratory), 1 ~ 2 elites (Tower Base), 2 elites (Sealed Hall) - and dungeons that leave them out keep the defaults")

## 精英房刷哪些怪: 和 Room._populate 一样分两次问地牢定义 —— 前面是固定几只精英, 后面是照普通房间取的小怪
func _elite_room(def: GameData.DungeonDef, depth: float, units: int, rng: RandomNumberGenerator) -> Array[String]:
	var result := def.roll_elites(rng)
	result.append_array(def.roll_room(depth, units, rng))
	return result

# ---------------------------------------------------------------- 刷怪配置的校验
## 刷怪表里写坏的权重 / 上限 / 精英只数会被报出来并换成能用的; 离起点房最近的那一段(from 最小的那些怪)全都比一个单元的怪物值贵
## (那种深度上一格的普通房间会是空的)时报错
func _test_spawn_config() -> void:
	WorldDB.ensure_loaded()
	WorldDB._reset()
	WorldDB._parse({
		"difficulties": [{"id": "normal", "name": "Normal"}],
		"regions": [{"id": "r", "name": "R", "dungeons": [
			{"id": "d_weight", "monsters": [{"id": "slime", "weight": 0}, {"id": "ogre", "weight": -2}, {"id": "hex_slime", "weight": "lots"}, {"id": "blade_slime", "weight": true}], "boss": "ogre_boss"},
			{"id": "d_cap", "monsters": [{"id": "slime", "max": 0}, {"id": "ogre", "max": 1.5}, {"id": "hex_slime", "max": "two"}, {"id": "blade_slime", "max": 3}],
				"boss": "ogre_boss", "boss_minions": [{"id": "slime", "max": -1}], "elites": [{"id": "ogre", "max": 0}], "elite_rooms": 1},
			{"id": "d_zero", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "elite_count": 0},
			{"id": "d_upside", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "elite_count": [2, 1]},
			{"id": "d_from0", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "elite_count": [0, 2]},
			{"id": "d_single", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "elite_count": [1]},
			{"id": "d_text", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "elite_count": "two"},
			{"id": "d_okay", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "elite_count": [2, 3], "elite_rooms": 1, "elites": [{"id": "ogre", "weight": 2.5, "max": 1}]},
			{"id": "d_dear", "monsters": [{"id": "ogre_boss"}], "boss": "ogre_boss"},
			{"id": "d_band", "monsters": [{"id": "ogre"}, {"id": "slime", "from": 0.5}], "boss": "ogre_boss", "monster_budget": 30},
			{"id": "d_late", "monsters": [{"id": "ogre", "from": 0.5}], "boss": "ogre_boss", "monster_budget": 30},
			{"id": "d_fit", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "monster_budget": 20},
			{"id": "d_guards", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "boss_minions": [{"id": "ogre_warlord"}], "elites": [{"id": "ogre_warlord"}], "elite_rooms": 1},
			{"id": "d_latest", "monsters": [{"id": "ogre_boss", "from": 1.0}], "boss": "ogre_boss"},
		]}],
	})
	WorldDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := WorldDB.errors
	var n_weight := 0
	var n_max := 0
	var n_count := 0
	var n_empty := 0
	for e in bad:
		n_weight += 1 if e.contains("的 weight") else 0
		n_max += 1 if e.contains("的 max") else 0
		n_count += 1 if e.contains("的 elite_count") else 0
		n_empty += 1 if e.contains("普通房间会是空的") else 0
	_check(bad.size() == 17 and n_weight == 4 and n_max == 5 and n_count == 5 and n_empty == 3,
		"SPAWN VALIDATION: every broken weight (%d), cap (%d), elite count (%d) and unaffordable pool (%d) is reported (expected 4 / 5 / 5 / 3 of %d)  %s" % [n_weight, n_max, n_count, n_empty, bad.size(), str(bad)])
	var w := WorldDB.dungeon("d_weight")
	var c := WorldDB.dungeon("d_cap")
	var okay := WorldDB.dungeon("d_okay")
	_check(w != null and w.monsters.size() == 4 and w.monsters[0].weight == 1.0 and w.monsters[1].weight == 1.0 and w.monsters[2].weight == 1.0 and w.monsters[3].weight == 1.0 and w.monsters[3].id == "blade_slime",
		"SPAWN VALIDATION: a zero / negative / non-numeric weight is reported and falls back to 1, the entry stays")
	_check(c != null and c.monsters.size() == 4 and c.monsters[0].room_max == 0 and c.monsters[1].room_max == 0 and c.monsters[2].room_max == 0 and c.monsters[3].room_max == 3 \
		and c.boss_minions[0].room_max == 0 and c.elites[0].room_max == 0,
		"SPAWN VALIDATION: a cap below 1 / fractional / non-numeric is reported and falls back to no cap, a good one is kept (minions and elites too)")
	_check(WorldDB.dungeon("d_zero").elite_count == Vector2i.ONE and WorldDB.dungeon("d_upside").elite_count == Vector2i.ONE and WorldDB.dungeon("d_from0").elite_count == Vector2i.ONE \
		and WorldDB.dungeon("d_single").elite_count == Vector2i.ONE and WorldDB.dungeon("d_text").elite_count == Vector2i.ONE,
		"SPAWN VALIDATION: an elite count of zero, an upside-down / zero-based / one-element range or text is reported and falls back to one")
	_check(okay != null and okay.elite_count == Vector2i(2, 3) and okay.elites[0].weight == 2.5 and okay.elites[0].room_max == 1 and okay.elite_rooms == 1,
		"SPAWN VALIDATION: a well-formed elite count (a range), a fractional weight and a cap on an elite are kept")
	# 放不下: 报错里写着哪个地牢、从多深起、最便宜的多少。只查离起点房最近的那一段: 食人魔 + 从一半起才出的史莱姆配 30 怪物值, 报的是前一半;
	# 没有 from 为 0 的怪时最靠前的一段是 from 最小的那几种(食人魔 from 0.5 配 30 怪物值: 从 0.5 起放不下, 照样报)。
	# 正好放得下(20 的史莱姆 / 20 的怪物值)、贵的跟班和精英、只在 Boss 房的深度(from 1)才出的条目都不算
	var named := 0
	var fine := 0
	var band_text := ""
	var late_text := ""
	for e in bad:
		if e.contains("普通房间会是空的"):
			named += 1 if (e.contains("d_dear") or e.contains("d_band") or e.contains("d_late")) else 0
		fine += 1 if (e.contains("d_fit") or e.contains("d_guards") or e.contains("d_latest")) else 0
		if e.contains("d_band"):
			band_text = e
		if e.contains("d_late"):
			late_text = e
	_check(named == 3 and fine == 0 and band_text.contains("从深度 0 ") and not band_text.contains("从深度 0.5 ") and band_text.contains("50") and band_text.contains("30")
		and late_text.contains("从深度 0.5 "),
		"SPAWN VALIDATION: a pool whose cheapest monster is dearer than one unit's points is reported by dungeon and depth - the stretch nearest the start is the one checked (ogres plus a slime from halfway on, with 30 points: the first half is flagged; ogres that only show up from halfway on are flagged for that depth too); a pool that fits exactly, dear minions / elites and an entry that only shows up at the boss room's depth are not  %s / %s" % [band_text, late_text])
	# 重新读真正的配置
	WorldDB._reset()
	WorldDB.ensure_loaded()
	_check(WorldDB.errors.is_empty() and WorldDB.dungeon("forest_trail") != null, "SPAWN VALIDATION: the real config loads again after the broken one")

## 这个房间每扇门的进出落点(房间内坐标)
func _landings_of(r: Room) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for dir: int in DungeonLayout.DIRS:
		for i in r.arena.door_count(dir):
			result.append(r.to_local(r.arena.door_arrival(dir, r.arena.door_center(dir, i))))
	return result

## 房间里的怪物各是怪物表里的哪一种(按顺序)
func _ids_of(r: Room) -> Array:
	var result := []
	for m in r.monsters:
		result.append(m.def.id if m.def != null else "")
	return result

# ---------------------------------------------------------------- 房间里的怪物
## 房间按地牢的配置和自己的大小刷怪: 起点房不刷; 普通房间里只有允许的怪、from 不够深的不出、怪物值之和不超过房间的怪物值
## 而且已经取完了(放不下任何一种); 大房间比小房间刷得多; Boss 房是 Boss(+ 放得下的跟班); Boss 的放大 / 染色来自怪物表;
## 没有地牢定义的地牢不刷怪; 没有攻击数据的怪不出手
func _test_monster_rooms() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	# 一条直线(每个房间一个单元): 起点 -> 两个普通房间 -> Boss 房, 深度 1/3、2/3、1
	var line := DungeonLayout.from_cells([Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)], Vector2i(0, 0), Vector2i(3, 0))
	var def := GameData.DungeonDef.new("t_line", "Line", 1, 1)
	def.monsters = [_allow("slime"), _allow("ogre", 0.5)]
	def.boss = "ogre_boss"
	await game.enter_dungeon(def, line)
	await _settle(main)
	var d := _dungeon(main)
	_check(_room(main).monsters.is_empty() and not _room(main).had_monsters, "SPAWN ROOMS: the start room spawns nothing")

	# 没有攻击数据的怪: 和玩家同格、就在攻击距离里也不出手
	var pacifist := _spawn_monster(main, "slime", Vector2(640, 464))
	pacifist.attack = null
	pacifist.ai_enabled = true
	player.global_position = _at(main, Vector2(680, 464))
	var hp0 := player.hp
	await _step(120)
	var calm: bool = is_instance_valid(pacifist) and pacifist.state != Entity.State.ATTACK and player.hp == hp0
	if is_instance_valid(pacifist):
		pacifist.queue_free()
	_check(calm, "SPAWN ROOMS: a monster without attack data never strikes, even right next to the player")

	# 食人魔的深度之前只允许史莱姆(20): 一个单元 100, 正好 5 只, 而且都不挤在门的落点上
	d.jump_to(Vector2i(1, 0))
	await _step(2)
	_pacify(main)
	var near := _ids_of(_room(main))
	_check(near.size() == 5 and near.all(func(id: String) -> bool: return id == "slime") and _content_is_valid(_room(main)),
		"SPAWN ROOMS: before a monster's depth only the others appear: one unit holds 100 points = five slimes, clear of the obstacles and the door landings  %s" % str(near))
	# 过了食人魔的深度: 两种怪都在候选里, 一只一只取到放不下为止。取出来什么有随机: 换种子重建, 直到这个房间里两种都有
	var deep := []
	for seed_value in range(1, 80):
		line.rng_seed = seed_value
		d.build(line)
		d.jump_to(Vector2i(2, 0))
		await _step(2)
		deep = _ids_of(_room(main))
		if deep.has("ogre") and deep.has("slime"):
			break
	_pacify(main)
	_check(deep.has("ogre") and deep.has("slime") and deep.all(func(id: String) -> bool: return id == "slime" or id == "ogre")
		and _cost_of(deep) <= 100 and 100 - _cost_of(deep) < GameData.DungeonDef.monster_cost("slime") and _content_is_valid(_room(main)),
		"SPAWN ROOMS: from its depth on the monster joins the pool: monsters are drawn one at a time until none fits (%d monsters, %d of 100 points)  %s" % [deep.size(), _cost_of(deep), str(deep)])
	var ogre: Monster = null
	for m in _room(main).monsters:
		if m.def != null and m.def.id == "ogre":
			ogre = m
	_check(ogre != null and ogre.attack != MonsterDB.monster("ogre").attack and ogre.level == 1 and ogre.difficulty == null,
		"SPAWN ROOMS: a room's monster is built from its table entry (its own copy of the attack), unscaled in a Lv.1 dungeon")
	# 这个地牢没配跟班: Boss 房里只有 Boss(一个单元的 100 也放不下 Boss 的 500: Boss 一定有, 不看怪物值)
	d.jump_to(Vector2i(3, 0))
	await _step(2)
	_pacify(main)
	var room := _room(main)
	var boss: Monster = room.monsters[0] if not room.monsters.is_empty() else null
	_check(boss != null and room.monsters.size() == 1 and boss.def.id == "ogre_boss" and room.had_monsters, "SPAWN ROOMS: the boss room holds the dungeon's boss (no minions configured)")
	_check(boss != null and boss.display_name == "Ogre Boss" and boss.max_hp == 320 and boss.attack.damage == 24 and boss.footprint == Vector2(55, 25)
		and boss.exp == 75 and boss.drop_table == "ogre_boss", "SPAWN ROOMS: the boss carries its table entry (name, HP, damage, footprint, exp / drop table)")
	_check(boss != null and boss.visual.scale == Vector2(1.25, 1.25) and boss.visual.modulate == Color("#ffa8a8"), "SPAWN ROOMS: the boss is drawn enlarged and tinted")
	if boss != null:
		boss.reset(boss.global_position)
	_check(boss != null and boss.visual.scale == Vector2(1.25, 1.25) and boss.visual.modulate == Color("#ffa8a8"), "SPAWN ROOMS: a respawn keeps the scale and the tint")

	# 大房间刷得多: 2 x 1 的房间(两个单元 = 200 怪物值)里的怪物值之和一定比一个单元的房间(最多 100)多。
	# 1 x 2 的 Boss 房(200): 除了 Boss(500)什么都放不下, 只有 Boss
	var wide := _make_dungeon("wide", "Wide", 1)
	d.def = wide
	d.build(_wide_layout())
	d.jump_to(Vector2i(1, 2))
	await _step(2)
	_pacify(main)
	var wide_ids := _ids_of(_room(main))
	_check(_room(main).units() == 2 and _cost_of(wide_ids) > 100 and _cost_of(wide_ids) <= 200 and 200 - _cost_of(wide_ids) < 20 and _content_is_valid(_room(main)),
		"SPAWN ROOMS: a room of two units is drawn for 200 points, more than any one-unit room can hold (%d monsters, %d points)" % [wide_ids.size(), _cost_of(wide_ids)])
	d.jump_to(Vector2i(3, 1))
	await _step(2)
	_pacify(main)
	_check(_ids_of(_room(main)) == ["ogre_boss"], "SPAWN ROOMS: a boss room too small for anything beside its boss (2 units = 200 < the boss's 500) holds the boss alone")

	# 真正的配置: 按它生成一个地牢, 每个房间刷出来的都是它那个类型允许的怪(from 不够深的不出), 怪物值之和不超过房间的怪物值,
	# 而且已经取完了(剩下的连一种都放不下, 或者到了它在一个房间里的上限); Boss 房 = Boss 一个(排最前面) + 跟班;
	# 精英房 = 排在前面的几只精英(thunder_ruins 不写 elite_count = 1 只, 按身份数) + 照普通房间取的小怪
	var real := WorldDB.dungeon("thunder_ruins")
	await game.enter_dungeon(real, DungeonLayout.generate(real.room_count, real.grid_size, 2024, real.elite_rooms, real.event_rooms))
	await _settle(main)
	d = _dungeon(main)
	var audit := func(r: Room) -> bool:
		var lineup := _ids_of(r)
		var is_boss: bool = r.cell == d.layout.boss_cell
		var depth := d.layout.depth_of(r.cell)
		# 排在最前面的几只是精英(按身份数), Boss 房里再往后一只是 Boss, 其余是小怪 / 跟班
		var lead := 0
		for m in r.monsters:
			if is_instance_valid(m) and m.rank == Monster.Rank.ELITE:
				lead += 1
		var rest := 1 if is_boss else lead
		var ranks_ok := r.monsters.slice(0, lead).all(func(m: Monster) -> bool: return is_instance_valid(m) and m.rank == Monster.Rank.ELITE) \
			and (not is_boss or (r.monsters[0].rank == Monster.Rank.BOSS and lead == 0)) \
			and r.monsters.slice(rest).all(func(m: Monster) -> bool: return is_instance_valid(m) and m.rank == Monster.Rank.NORMAL)
		var guards := lineup.slice(0, lead)
		var pack := lineup.slice(lead)
		var spawns: Array[GameData.SpawnDef] = real.boss_minions if is_boss else real.monsters
		# 精英房里精英的只数在 elite_count 的范围里(别的房间没有精英)
		var is_elite_room: bool = r.plan != null and r.plan.kind == RoomDef.Kind.ELITE
		var ok := ranks_ok and (lead == 0 if not is_elite_room else (lead >= real.elite_count.x and lead <= real.elite_count.y))
		ok = ok and (not is_boss or (lineup.size() >= 1 and lineup[0] == real.boss and lineup.count(real.boss) == 1))
		# 精英都在 elites 里, 每种没超过它在一个房间里的上限(数的时候不算正在核对的这一只: 抽它的时候房间里还没有它)
		for id in guards:
			var allowed := false
			for s in real.elites:
				allowed = allowed or (s.id == id and s.room_for(guards.count(id) - 1))
			ok = ok and allowed
		# 小怪 / 跟班的每只都是这个房间允许的(from 够深)、没超过上限; Boss 以外
		for id in pack:
			if is_boss and id == real.boss:
				continue
			var allowed := false
			for s in spawns:
				allowed = allowed or (s.id == id and s.appears_at(depth) and s.room_for(pack.count(id) - 1))
			ok = ok and allowed
		# 怪物值之和不超过房间的怪物值; 取完了(每种 from 够深的怪现在都放不下, 或者已经到了上限)
		var left := real.monster_budget * r.units() - _cost_of(pack)
		ok = ok and left >= 0
		for s in spawns:
			if s.appears_at(depth):
				ok = ok and (GameData.DungeonDef.monster_cost(s.id) > left or not s.room_for(pack.count(s.id)))
		# HUD 上"用了的怪物值" = 房间里每一只的怪物值(精英 / Boss 算在内)
		ok = ok and r.points_used == _cost_of(lineup) and r.points_budget() == real.monster_budget * r.units()
		return ok
	var all_ok := d.layout.room_count() == real.room_count
	var locked_ok := true
	var boss_rooms := 0
	var elites := 0
	var events := 0
	var spread := ""
	for c in d.layout.cells:
		d.jump_to(c)
		await _step(2)
		var here := _room(main)
		if c == d.layout.start_cell:
			all_ok = all_ok and here.monsters.is_empty()
		elif here.plan != null and here.plan.kind == RoomDef.Kind.EVENT:
			# 奇遇房: 不刷怪, 门从一进来就是开的
			events += 1
			all_ok = all_ok and here.monsters.is_empty() and not here.arena.doors_locked and not here.had_monsters
		else:
			all_ok = all_ok and audit.call(here) and _content_is_valid(here)
			locked_ok = locked_ok and here.live_monster_count() > 0 and here.arena.doors_locked
			if here.plan != null and here.plan.kind == RoomDef.Kind.ELITE:
				elites += 1
			else:
				spread += "%du:%d/%d  " % [here.units(), _ids_of(here).size(), _cost_of(_ids_of(here))]
		if c == d.layout.boss_cell:
			boss_rooms = _ids_of(here).count(real.boss)
		_pacify(main)
	_check(all_ok and boss_rooms == 1 and elites == real.elite_rooms and events == real.event_rooms,
		"SPAWN ROOMS: in a dungeon from the real config every room is drawn only from the monsters it allows at its depth, up to its points and until nothing fits or hits its cap; an elite room is its fixed elite(s) on top of a normal draw (%d of them; %d empty event rooms)  units:monsters/points  %s" % [elites, events, spread])
	_check(locked_ok, "SPAWN ROOMS: every room past the start (event rooms excepted) has at least one monster, so its doors start locked")

	# 没有地牢定义的地牢(单独测试布局的时候): 房间里不刷怪
	d.def = null
	d.build(line)
	await _step(2)
	d.jump_to(Vector2i(3, 0))
	await _step(2)
	_check(_room(main).monsters.is_empty() and not _room(main).had_monsters, "SPAWN ROOMS: a dungeon without a definition spawns nothing")
	await _drop(main)

# ---------------------------------------------------------------- 房间里怪怎么站
## 两个单元以上的房间里怪按单元分堆(一个单元一堆、每堆的只数相差不超过 1、都站在自己那一堆里, 堆离门落点远、不压障碍), 一个单元的房间不分堆;
## 远程怪站在堆的后半边、不刷在门边上; 精英房 = 精英 + 小怪(1 ~ 2 只精英都抽得到); HUD 上写着房间的怪物值, 清空以后再进来还在
func _test_spawn_layout() -> void:
	# 规则本身(不在场景里): 一个只设了 plan 的 Room 直接问。3 x 2 的房间: 地面 (64, 336, 3712 x 976), 四周收掉出生点的留白 = 能站人的范围
	var bare := Room.new()
	bare.plan = RoomDef.new(Vector2i.ZERO, Vector2i(3, 2))
	var inner := Rect2(64.0 + Room.SPAWN_MARGIN.x, 336.0 + Room.SPAWN_MARGIN.y, 3712.0 - Room.SPAWN_MARGIN.x * 2.0, 976.0 - Room.SPAWN_MARGIN.y * 2.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var no_blocks: Array[Rect2] = []
	var no_doors: Array[Vector2] = []
	var unit_of := func(i: int) -> Rect2:   # 第 i 堆所在的单元(第 i % 3 列、第 i / 3 行)里能站人的部分
		return Rect2(Vector2(i % 3, int(i / 3.0)) * DungeonLayout.UNIT, DungeonLayout.UNIT).intersection(inner)
	var packs := bare._make_packs(rng, inner, no_doors)
	var inside := packs.size() == 6
	var apart := true
	for i in packs.size():
		var unit: Rect2 = unit_of.call(i)
		inside = inside and unit.encloses(packs[i]) and packs[i].size == Room.PACK_SPREAD * 2.0
		for j in i:
			apart = apart and not packs[i].intersects(packs[j])
	_check(inside and apart and bare._make_packs(rng, inner, no_doors).size() == 6, "PACK RULE: a room of six units gets six packs, one inside each unit's walkable ground, each PACK_SPREAD x PACK_SPREAD and none overlapping another")
	# 门落点排在前立面的边上: 每一堆都躲到离门远的地方去(16 个候选里挑离门最远的: 堆心落在自己那个单元的上一半)
	var doors: Array[Vector2] = []
	for x in range(300, 3500, 250):
		doors.append(Vector2(x, inner.end.y))
	packs = bare._make_packs(rng, inner, doors)
	var away := packs.size() == 6
	for i in packs.size():
		away = away and packs[i].get_center().y < unit_of.call(i).get_center().y
	_check(away, "PACK RULE: pack centres are picked away from the door landings (all six upwind of the doors along the front)")
	# 门内侧的留空: 一屏的房间还是固定的一套尺寸(左右门 240 x 200、上下门 240 x 128), 大房间里按房间在各个方向上的单元数放大
	var ground := Rect2(64.0, 336.0, 3712.0, 976.0)
	var small_ground := Rect2(64.0, 336.0, 1152.0, 256.0)
	bare.plan = RoomDef.new(Vector2i.ZERO)
	var keep_ok := is_equal_approx(Room._keep_scale(1), 1.0) and is_equal_approx(Room._keep_scale(2), 1.5) and is_equal_approx(Room._keep_scale(3), 2.0) \
		and bare._door_keep_out(DungeonLayout.Dir.LEFT, small_ground, Vector2(94.0, 464.0)) == Rect2(64.0, 364.0, 240.0, 200.0) \
		and bare._door_keep_out(DungeonLayout.Dir.DOWN, small_ground, Vector2(640.0, 562.0)) == Rect2(520.0, 464.0, 240.0, 128.0)
	bare.plan = RoomDef.new(Vector2i.ZERO, Vector2i(3, 2))
	keep_ok = keep_ok and bare._door_keep_out(DungeonLayout.Dir.LEFT, ground, Vector2(94.0, 464.0)) == Rect2(64.0, 314.0, 480.0, 300.0) \
		and bare._door_keep_out(DungeonLayout.Dir.DOWN, ground, Vector2(2560.0, 1282.0)) == Rect2(2320.0, 1120.0, 480.0, 192.0)
	bare.plan = RoomDef.new(Vector2i.ZERO, Vector2i(3, 1))
	keep_ok = keep_ok and bare._door_keep_out(DungeonLayout.Dir.UP, Rect2(64.0, 336.0, 3712.0, 256.0), Vector2(640.0, 366.0)) == Rect2(400.0, 336.0, 480.0, 128.0) \
		and bare._door_keep_out(DungeonLayout.Dir.RIGHT, Rect2(64.0, 336.0, 3712.0, 256.0), Vector2(3742.0, 464.0)) == Rect2(3296.0, 364.0, 480.0, 200.0)
	_check(keep_ok, "KEEP OUT: the clear ground inside a door keeps its size in a one-screen room and grows with the room (x by the room's width in units, y by its depth) in bigger ones")
	# 障碍的数量按地面的面积算: 密度和一屏的房间一样(一个单元的房间最多 2 块)
	var budgets_ok := true
	for spec in [[Vector2i(1, 1), 2], [Vector2i(2, 1), 4], [Vector2i(1, 2), 7], [Vector2i(3, 2), 24], [Vector2i(3, 3), 42]]:
		var ground_of := Vector2(spec[0]) * DungeonLayout.UNIT - Vector2(Room.MARGIN_X * 2.0, Room.WALL_DEPTH + Room.FRONT_DEPTH)
		budgets_ok = budgets_ok and Room._obstacle_budget(ground_of) == spec[1]
	_check(budgets_ok, "OBSTACLES: the obstacle budget follows the ground's area at the one-screen room's density (1 x 1: 2, 2 x 1: 4, 1 x 2: 7, 3 x 2: 24, 3 x 3: 42)")
	# 出生点: 有堆的站在自己那一堆里; 远程怪站在堆的后半边(靠后墙), 没有堆就站房间的后半边; 堆被障碍占了才站到堆外面
	var foot := Vector2(28.0, 12.0)
	var none: Array[Vector2] = []
	var home := Rect2(600.0, 600.0, 340.0, 140.0)
	var in_pack := bare._pick_point(rng, inner, foot, no_blocks, no_doors, none, home, false)
	var in_back := bare._pick_point(rng, inner, foot, no_blocks, no_doors, none, home, true)
	var room_back := bare._pick_point(rng, inner, foot, no_blocks, no_doors, none, Rect2(), true)
	var over: Array[Rect2] = [home.grow(20.0)]
	var pushed_out := bare._pick_point(rng, inner, foot, over, no_doors, none, home, false)
	_check(home.has_point(in_pack) and home.has_point(in_back) and in_back.y < home.get_center().y and inner.has_point(room_back) and room_back.y < inner.get_center().y
		and inner.has_point(pushed_out) and not home.grow(20.0).has_point(pushed_out),
		"SPOT: a monster with a pack is placed inside it; a ranged one in the pack's back half (the room's when there is no pack); a pack buried under an obstacle sends its monsters outside it")
	# 远程怪不刷在门边上: 门落点在正中时它离落点至少 120(远程怪不放宽到"不管离门多近"那一档); 落点密到 120 以外站不了人时不站房间正中,
	# 挑一个离落点最远的点
	var mid: Array[Vector2] = [inner.get_center()]
	var kept_away := bare._pick_point(rng, inner, foot, no_blocks, mid, none, Rect2(), true)
	var everywhere: Array[Vector2] = []
	for x in range(int(inner.position.x) + 50, int(inner.end.x), 100):
		for y in range(int(inner.position.y) + 50, int(inner.end.y), 100):
			everywhere.append(Vector2(x, y))
	var farthest := bare._pick_point(rng, inner, foot, no_blocks, everywhere, none, Rect2(), true)
	_check(inner.has_point(kept_away) and kept_away.distance_to(inner.get_center()) >= 120.0 and farthest != inner.get_center() and bare._nearest(farthest, everywhere) >= 50.0,
		"SPOT: a ranged monster keeps 120 px from a door landing in the middle of the room, and when landings cover the room it takes the farthest spot there is rather than the centre  [%.0f of a possible 71]" % bare._nearest(farthest, everywhere))
	bare.free()

	# 场景里(两行, 每行一个字符是一个单元): 起点(0, 0) 右边是 3 x 2 的大房间、上面是 2 x 2 的精英房、下面是一格的普通房, 大房间再往右是 3 x 2 的 Boss 房
	#   EE S 111222333 BBB
	#   EE X 111222333 BBB
	var layout := DungeonLayout.from_rooms([
		RoomDef.new(START), RoomDef.new(Vector2i(1, 0), Vector2i(3, 2)), RoomDef.new(Vector2i(4, 0), Vector2i(3, 2), RoomDef.Kind.BOSS),
		RoomDef.new(Vector2i(0, -2), Vector2i(2, 2), RoomDef.Kind.ELITE), RoomDef.new(Vector2i(0, 1)),
	], START, Vector2i(4, 0))
	var def := _make_dungeon("packs", "Packs", 1)
	def.monsters = [_allow("slime"), _allow("spore_slime"), _allow("ogre", 0.35)]
	def.elites = [_allow("ogre")]
	def.elite_count = Vector2i(1, 2)
	layout.rng_seed = 7
	var main := await _spawn()
	var game := _game(main)
	var hud: CanvasLayer = main.get_node("HUD")
	await game.enter_dungeon(def, layout)
	await _settle(main)
	var d := _dungeon(main)

	# 大房间(3 x 2 = 600 怪物值): 6 堆、每堆的只数相差不超过 1、都站在自己那一堆里; 远程怪(孢子史莱姆)站在自己那一堆的后半边、
	# 离每个门的落点至少 120。换 8 个种子都是这样
	var shape_ok := true
	var split_ok := true
	var inside_ok := true
	var back_ok := true
	var away_ok := true
	var valid_ok := true
	var points_ok := true
	var hud_ok := true
	var seen_ranged := 0
	var ranged_bad: Array[String] = []
	var clear_min := 1.0e9   # 这几个种子里障碍离怪物的堆最近多远
	var near_seeds := 0      # 最近的一块离一堆不到 40 px 的种子
	for seed_value in range(1, 9):
		layout.rng_seed = seed_value
		d.build(layout)
		d.jump_to(Vector2i(2, 0))
		_pacify(main)   # 先按住怪再推帧: 出生点要比的是刷出来那一刻的位置(怪一进场景树就按全局随机数瞎逛, 推两帧能挪出好几像素)
		await _step(2)
		var r := d.room
		shape_ok = shape_ok and r.packs.size() == 6 and r.pack_of.size() == r.monsters.size()
		var per_pack: Array[int] = []
		per_pack.resize(r.packs.size())
		per_pack.fill(0)
		var landings := _landings_of(r)
		for i in r.monsters.size():
			var m := r.monsters[i]
			var local := r.to_local(m.global_position)
			var k: int = r.pack_of[i]
			per_pack[k] += 1
			inside_ok = inside_ok and r.packs[k].grow(1.0).has_point(local)
			if m.def.id == "spore_slime":
				seen_ranged += 1
				var back: bool = local.y < r.packs[k].get_center().y
				var door_d: float = Room._nearest(local, landings)
				back_ok = back_ok and back
				away_ok = away_ok and door_d >= 120.0
				if not (back and door_d >= 120.0):
					ranged_bad.append("seed %d: No.%d at (%.0f, %.0f), pack centre y %.0f, %.0f from a landing" % [seed_value, i, local.x, local.y, r.packs[k].get_center().y, door_d])
		split_ok = split_ok and per_pack.max() - per_pack.min() <= 1
		valid_ok = valid_ok and _content_is_valid(r)
		points_ok = points_ok and r.points_used == _cost_of(_ids_of(r)) and r.points_budget() == 600
		hud_ok = hud_ok and _hud_label(main, "points") == "Points  %d / %d" % [r.points_used, 600]
		var clear_now := _pack_clearance(r)
		clear_min = minf(clear_min, clear_now)
		if clear_now < 40.0:
			near_seeds += 1
	_check(clear_min >= 12.0 and near_seeds > 0,
		"PACKS: obstacles keep at least 12 px clear of every monster pack, and still come right up to that margin (closest %d px; %d of eight seeds have an obstacle within 40 px of a pack)" % [roundi(clear_min), near_seeds])
	_check(shape_ok and split_ok and inside_ok and valid_ok and points_ok and hud_ok,
		"PACKS: in a room of six units the monsters are split into six packs (counts differing by at most one), each standing inside its pack, clear of the obstacles and the door landings; the room's points spent show on the HUD (used / 600)  %s" % _hud_label(main, "points"))
	_check(seen_ranged >= 8 and back_ok and away_ok, "PACKS: every ranged monster stands in the back half of its pack and at least 120 px from every door landing (%d ranged over eight seeds)  %s" % [seen_ranged, "; ".join(ranged_bad)])

	# 一格的普通房(下面): 不分堆, 怪在整个房间里散开
	d.jump_to(Vector2i(0, 1))
	await _step(2)
	_pacify(main)
	var small := d.room
	_check(small.units() == 1 and small.packs.is_empty() and not small.monsters.is_empty() and small.pack_of.all(func(k: int) -> bool: return k == -1) \
		and _content_is_valid(small) and small.points_budget() == 100, "PACKS: a one-unit room has no packs - its monsters scatter over the whole room as before")
	# HUD 上的怪物值: 清空以后再进来还写着当初刷了多少; 重打(新布局)从头算
	var used: int = small.points_used
	_kill_all(main)
	await _step(5)
	d.jump_to(START)
	d.jump_to(Vector2i(0, 1))
	await _step(2)
	var kept: bool = d.room.monsters.is_empty() and d.room.points_used == used and _hud_label(main, "points") == "Points  %d / 100" % used
	d.jump_to(START)
	await _step(2)
	var fresh: bool = _hud_label(main, "points") == "Points  0 / 100" and d.room.points_used == 0
	_check(used > 0 and kept and fresh, "POINTS: the HUD shows what a room was drawn for (used / the room's points); a cleared room keeps its number when re-entered, the start room shows none  [%s]" % _hud_label(main, "points"))
	# 重新开始(新的布局): 从头算 —— 换成一个什么都不刷的地牢定义, 刚才有怪的那个格子不再留着上一趟的怪物值
	d.def = GameData.DungeonDef.new("empty", "Empty", 1, 1)
	d.build(layout)
	d.jump_to(Vector2i(0, 1))
	await _step(2)
	var wiped: bool = d.room.monsters.is_empty() and d.room.points_used == 0 and _hud_label(main, "points") == "Points  0 / 100"
	d.def = def
	d.build(layout)
	_check(wiped, "POINTS: starting over clears the count - a room that spawns nothing shows none, even where a monster room used to be  [%s]" % _hud_label(main, "points"))

	# 精英房(2 x 2 = 400 怪物值): 排在最前面的是精英(1 ~ 2 只, 换种子两头都抽得到), 后面是照普通房间取的小怪(普通身份);
	# 用了的怪物值 = 精英的 + 小怪的(小怪取到放不下: 比 400 只少一点)
	await _mouse_move(Vector2(-200.0, -200.0))   # 鼠标挪到屏幕外面: 别悬在哪只白名怪身上
	var lead_least := 99
	var lead_most := 0
	var elite_ok := true
	var elite_hud := true
	for seed_value in range(1, 11):
		layout.rng_seed = seed_value
		d.build(layout)
		d.jump_to(Vector2i(0, -2))
		await _step(2)
		_pacify(main)
		var r := d.room
		var lead := 0
		for m in r.monsters:
			if m.rank == Monster.Rank.ELITE:
				lead += 1
		lead_least = mini(lead_least, lead)
		lead_most = maxi(lead_most, lead)
		elite_ok = elite_ok and r.packs.size() == 4 and r.monsters.size() > lead \
			and r.monsters.slice(0, lead).all(func(m: Monster) -> bool: return m.def.id == "ogre" and m.tag.visible) \
			and r.monsters.slice(lead).all(func(m: Monster) -> bool: return m.rank == Monster.Rank.NORMAL and not m.tag.visible) and _content_is_valid(r)
		var minions: int = r.points_used - 50 * lead
		elite_hud = elite_hud and minions <= 400 and minions > 380 and _hud_label(main, "points") == "Points  %d / 400" % r.points_used and hud._banner.text.begins_with("ELITE")
	_check(lead_least == 1 and lead_most == 2 and elite_ok and elite_hud,
		"ELITE ROOM: the room leads with its elites (1 ~ 2 over ten seeds: %d ~ %d), green names always shown, and fills up with normal monsters drawn for the room's points; the HUD counts the elites' cost on top  %s" % [lead_least, lead_most, _hud_label(main, "points")])
	# Boss 房(3 x 2): Boss 的 500 也算在用了的怪物值里(500 + 5 只史莱姆跟班 = 600)
	d.jump_to(Vector2i(4, 0))
	await _step(2)
	_pacify(main)
	var boss_room := d.room
	_check(boss_room.monsters[0].rank == Monster.Rank.BOSS and boss_room.points_used == 600 and boss_room.points_budget() == 600 and boss_room.packs.size() == 6 \
		and _hud_label(main, "points") == "Points  600 / 600", "POINTS: the boss's own cost counts too (500 + five slime minions = the room's 600)  [%s]" % _hud_label(main, "points"))
	# 没配 elites 的地牢: 精英房里没有精英, 按普通房间刷
	d.def = _make_dungeon("plain", "Plain", 1)
	d.build(layout)
	d.jump_to(Vector2i(0, -2))
	await _step(2)
	_pacify(main)
	_check(not d.room.monsters.is_empty() and d.room.monsters.all(func(m: Monster) -> bool: return m.rank == Monster.Rank.NORMAL) and d.room.points_used <= 400,
		"ELITE ROOM: without elite spawns the elite room is a normal room - no elite, no elite cost  [%s]" % _hud_label(main, "points"))
	# 状态面板多了一行: 底边还在地面(y = 336)上面, 不挡场地
	await _step(2)
	var panel: Rect2 = (hud._status as Control).get_global_rect()
	_check(hud._status.visible and panel.end.y <= 336.0 and panel.position.x >= 640.0, "HUD: with the points row added the status panel still ends above the ground (y <= 336)  [bottom %.0f]" % panel.end.y)
	await _drop(main)

# ---------------------------------------------------------------- 道具配置
## data/items.json 能读出来, 而且每一项都写得对; 写错的地方 ItemDB 会报出来
func _test_items_config() -> void:
	ItemDB.ensure_loaded()
	_check(ItemDB.errors.is_empty(), "CONFIG: items.json loads without errors  %s" % str(ItemDB.errors))
	var ids := ItemDB.ids()
	_check(ids.size() >= 20, "CONFIG: the database holds the configured items (%d)" % ids.size())
	var same := true
	var fields_ok := true
	var slots_used := {}
	var rarities_used := {}
	for id in ids:
		var def := ItemDB.item(id)
		same = same and ItemDB.item(def.id) == def
		fields_ok = fields_ok and def.display_name != "" and ItemDB.has_rarity(def.rarity) and load(def.icon) is Texture2D
		rarities_used[def.rarity] = true
		for k in def.stats:
			fields_ok = fields_ok and ItemDB.STAT_INFO.has(k)
		match def.type:
			ItemDef.Type.EQUIPMENT:
				fields_ok = fields_ok and ItemDB.has_slot(def.slot) and def.max_stack == 1 and not def.stats.is_empty()
				slots_used[def.slot] = true
			ItemDef.Type.CONSUMABLE:
				fields_ok = fields_ok and not def.effect.is_empty() and def.max_stack > 1
			ItemDef.Type.MATERIAL:
				fields_ok = fields_ok and def.effect.is_empty() and def.stats.is_empty() and def.max_stack > 1
	_check(same, "CONFIG: item ids are unique (an id always returns the same item)")
	_check(fields_ok, "CONFIG: every item has a name, a rarity, a loadable icon and the fields its type needs")
	_check(slots_used.size() == ItemDB.slots().size(), "CONFIG: there is gear for every slot (%d of %d)" % [slots_used.size(), ItemDB.slots().size()])
	_check(rarities_used.size() == ItemDB.rarities().size(), "CONFIG: every rarity is used at least once (%d of %d)" % [rarities_used.size(), ItemDB.rarities().size()])
	_check(ItemDB.tabs().size() == ItemDB.TYPE_NAMES.size(), "CONFIG: the inventory has one tab per item type")
	_check(ItemDB.format_stat("atk", 12.0) == "+12" and ItemDB.format_stat("move_speed", -2.0) == "-2%", "CONFIG: stats print as +12 / -2%")
	_check(ItemDB.describe_effect({"hp_pct": 30.0}) == "Restores 30% of HP MAX"
		and ItemDB.describe_effect({"hp": 50.0, "hp_pct": 10.0}) == "Restores 50 HP · Restores 10% of HP MAX", "CONFIG: effects have display text")
	# 纸娃娃的布局: 配置里的每个部位在纸上正好有一个格子
	var ui_script: GDScript = load("res://scripts/item_ui.gd")
	var layout: Array = []
	for group: Array in [ui_script.DOLL_LEFT, ui_script.DOLL_TOP, ui_script.DOLL_RIGHT, ui_script.DOLL_BOTTOM]:
		layout.append_array(group)
	var placed := {}
	for slot in ItemDB.slots():
		placed[slot["id"]] = 0
	var once := layout.size() == ItemDB.slots().size()
	for id in layout:
		if placed.has(id):
			placed[id] += 1
		else:
			once = false
	for n in placed.values():
		once = once and n == 1
	_check(once, "PAPER DOLL: every slot of the config has exactly one slot on the paper doll")
	# 开局礼包
	var kit := ItemDB.starter()
	var kit_ok: bool = not kit.get("equipped", {}).is_empty() and not kit.get("bag", []).is_empty() and not kit.get("quick", []).is_empty()
	for slot in kit.get("equipped", {}):
		var def := ItemDB.item(str(kit.equipped[slot]))
		kit_ok = kit_ok and def != null and def.slot == slot
	for entry in kit.get("bag", []):
		kit_ok = kit_ok and ItemDB.has(str(entry.get("id", ""))) and int(entry.get("count", 1)) > 0
	for entry in kit.get("quick", []):
		kit_ok = kit_ok and ItemDB.item(str(entry.get("id", ""))).type == ItemDef.Type.CONSUMABLE
	_check(kit_ok, "CONFIG: the starter kit refers to real items (gear on its own slot, only consumables on the quick bar)")

	# 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	ItemDB._reset()
	ItemDB._parse({
		"slots": [{"id": "weapon", "name": "Weapon"}],
		"rarities": [{"id": "common", "name": "Common", "color": "#ffffff"}],
		"tabs": [{"id": "equipment", "name": "Gear"}, {"id": "consumable", "name": "Potions"}, {"id": "material", "name": "Materials"}],
		"items": [
			{"id": "ok_sword", "name": "OK Sword", "type": "equipment", "slot": "weapon", "level": 1, "rarity": "common", "icon": "res://icon.svg", "stats": {"atk": 3}},
			{"id": "ok_sword", "name": "Duplicate", "type": "material", "rarity": "common", "icon": "res://icon.svg"},
			{"id": "no_icon", "name": "No Icon", "type": "material", "rarity": "common", "icon": "res://assets/icons/missing.png"},
			{"id": "bad_slot", "name": "Bad Slot", "type": "equipment", "slot": "hat", "level": 1, "rarity": "common", "icon": "res://icon.svg"},
			{"id": "bad_stat", "name": "Bad Stat", "type": "equipment", "slot": "weapon", "level": 1, "rarity": "common", "icon": "res://icon.svg", "stats": {"luck": 1}},
			{"id": "no_level", "name": "No Level", "type": "equipment", "slot": "weapon", "rarity": "common", "icon": "res://icon.svg", "stats": {"atk": 3}},
			{"id": "no_effect", "name": "No Effect", "type": "consumable", "rarity": "epic", "icon": "res://icon.svg"},
			{"id": "bad_type", "name": "Bad Type", "type": "potion", "rarity": "common", "icon": "res://icon.svg"},
		],
		"starter": {"equipped": {"weapon": "no_icon"}, "bag": [{"id": "missing", "count": 2}], "quick": [{"id": "ok_sword"}]},
	})
	ItemDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := ItemDB.errors
	_check(ItemDB.ids().size() == 6 and ItemDB.has("ok_sword") and not ItemDB.has("bad_type"), "VALIDATION: a broken config is reported instead of crashing")
	_check(bad.size() == 11 and str(bad).contains("重复") and str(bad).contains("level"), "VALIDATION: all %d problems in the broken config are reported (expected 11)  %s" % [bad.size(), str(bad)])
	_check(ItemDB.item("no_level").level == 1, "VALIDATION: gear without a level still gets a usable level (1)")
	# 重新读真正的配置
	ItemDB._reset()
	ItemDB.ensure_loaded()
	_check(ItemDB.errors.is_empty() and ItemDB.ids().size() == ids.size(), "VALIDATION: the real config loads again after the broken one")

# ---------------------------------------------------------------- 物品栏的规则
## Inventory 是纯数据: 分页 / 堆叠 / 两个格子之间挪动 / 穿脱 / 消耗 / 冷却 / 整理, 不依赖场景
func _test_inventory() -> void:
	var potion := ItemDB.item("potion_hp_small")
	var large := ItemDB.item("potion_hp_large")
	var sword := ItemDB.item("iron_sword")
	var training := ItemDB.item("training_sword")
	var ring := ItemDB.item("copper_ring")
	var jelly := ItemDB.item("slime_jelly")

	# 堆叠: 同种物品并成一格, 到了上限另开一格; 放不下的返回剩下的个数
	potion.max_stack = 3
	var inv := Inventory.new()
	_check(inv.add(potion, 7) == 0 and _counts(inv, "consumable") == [3, 3, 1], "ADD: stackable items share a slot and split at max_stack  %s" % [_counts(inv, "consumable")])
	potion.max_stack = ItemDB.DEFAULT_STACK
	_check(inv.add(potion, 5) == 0 and _counts(inv, "consumable") == [8, 3, 1], "ADD: more of the same go into the stacks that have room")
	inv = Inventory.new()
	_check(inv.add(jelly, 24 * 999 + 5) == 5 and inv.count_of("slime_jelly") == 24 * 999, "ADD: what does not fit stays out (the leftover is returned)")
	_check(inv.add(jelly, 1) == 1 and inv.add(sword) == 0 and inv.count_of("iron_sword") == 1, "ADD: a full tab refuses more, each type has its own tab")

	# 能放什么
	_check(not inv.accepts(Inventory.Ref.bag("material", 0), potion) and inv.accepts(Inventory.Ref.bag("consumable", 0), potion), "ACCEPT: each tab takes only its own type")
	_check(inv.accepts(Inventory.Ref.equip("ring"), ring) and not inv.accepts(Inventory.Ref.equip("weapon"), ring) and not inv.accepts(Inventory.Ref.equip("ring"), potion), "ACCEPT: an equipment slot takes only gear for that slot")
	_check(inv.accepts(Inventory.Ref.quick(0), potion) and not inv.accepts(Inventory.Ref.quick(0), sword), "ACCEPT: the quick bar takes only consumables")
	_check(not inv.accepts(Inventory.Ref.bag("equipment", 99), sword) and not inv.accepts(Inventory.Ref.equip("nose"), sword) and inv.stack_at(Inventory.Ref.bag("equipment", 99)) == null, "ACCEPT: slots that do not exist take nothing")

	# 两个格子之间: 挪到空格 / 合并 / 挪一部分 / 互换 / 拒绝
	inv = Inventory.new()
	inv.add(sword)
	inv.add(training)
	_check(inv.transfer(Inventory.Ref.bag("equipment", 0), Inventory.Ref.bag("equipment", 7)) and inv.stack_at(Inventory.Ref.bag("equipment", 7)).def == sword
		and inv.stack_at(Inventory.Ref.bag("equipment", 0)) == null, "MOVE: to an empty slot")
	potion.max_stack = 5
	inv = Inventory.new()
	inv.add(potion, 8)
	_check(inv.transfer(Inventory.Ref.bag("consumable", 1), Inventory.Ref.quick(0)) and inv.quick[0].count == 3, "MOVE: onto the quick bar")
	_check(inv.transfer(Inventory.Ref.bag("consumable", 0), Inventory.Ref.quick(0)) and inv.quick[0].count == 5 and inv.stack_at(Inventory.Ref.bag("consumable", 0)).count == 3,
		"MOVE: merging onto a stack stops at max_stack and leaves the rest where it was")
	potion.max_stack = ItemDB.DEFAULT_STACK
	_check(inv.transfer(Inventory.Ref.bag("consumable", 0), Inventory.Ref.quick(1), 2) and inv.quick[1].count == 2 and inv.stack_at(Inventory.Ref.bag("consumable", 0)).count == 1,
		"MOVE: a given amount moves part of a stack")
	inv = Inventory.new()
	inv.add(sword)
	inv.add(training)
	inv.add(ring)
	_check(inv.transfer(Inventory.Ref.bag("equipment", 0), Inventory.Ref.equip("weapon")) and inv.equipped["weapon"].def == sword, "MOVE: gear moves onto its slot")
	_check(inv.transfer(Inventory.Ref.bag("equipment", 1), Inventory.Ref.equip("weapon")) and inv.equipped["weapon"].def == training
		and inv.stack_at(Inventory.Ref.bag("equipment", 1)).def == sword, "SWAP: new gear on an occupied slot swaps the old one back into the bag")
	_check(not inv.transfer(Inventory.Ref.equip("weapon"), Inventory.Ref.bag("consumable", 0)) and inv.equipped["weapon"].def == training
		and inv.stack_at(Inventory.Ref.bag("consumable", 0)) == null, "SWAP: nothing changes when the other slot cannot take what is here")
	_check(not inv.transfer(Inventory.Ref.bag("equipment", 2), Inventory.Ref.equip("weapon")) and inv.stack_at(Inventory.Ref.bag("equipment", 2)).def == ring
		and inv.equipped["weapon"].def == training, "SWAP: a ring cannot be put on the weapon slot")
	inv = Inventory.new()
	inv.add(potion, 4)
	inv.add(large, 2)
	inv.transfer(Inventory.Ref.bag("consumable", 0), Inventory.Ref.quick(0))
	_check(inv.transfer(Inventory.Ref.quick(0), Inventory.Ref.bag("consumable", 1)) and inv.quick[0].def == large and inv.quick[0].count == 2
		and inv.stack_at(Inventory.Ref.bag("consumable", 1)).def == potion and inv.stack_at(Inventory.Ref.bag("consumable", 1)).count == 4, "SWAP: two different consumables trade places")
	_check(not inv.transfer(Inventory.Ref.quick(0), Inventory.Ref.quick(0)) and not inv.transfer(Inventory.Ref.quick(0), Inventory.Ref.quick(9)) and inv.quick[0].count == 2,
		"MOVE: a slot cannot move to itself or to a slot that does not exist")

	# 右键穿 / 脱
	inv = Inventory.new()
	inv.add(ring)
	inv.add(sword)
	_check(inv.equip_from(Inventory.Ref.bag("equipment", 0)) and inv.equipped["ring"].def == ring and inv.stack_at(Inventory.Ref.bag("equipment", 0)) == null, "EQUIP: equip_from puts gear on and empties the bag slot")
	_check(not inv.equip_from(Inventory.Ref.equip("ring")) and not inv.equip_from(Inventory.Ref.bag("consumable", 0)), "EQUIP: nothing to equip -> false")
	_check(inv.unequip("ring") and not inv.equipped.has("ring") and inv.stack_at(Inventory.Ref.bag("equipment", 0)).def == ring, "UNEQUIP: comes off into the first free bag slot")
	_check(not inv.unequip("ring"), "UNEQUIP: nothing on that slot -> false")
	while inv.add(sword) == 0:
		pass   # 把装备页填满
	_check(inv.count_of("iron_sword") == 23, "SETUP: the equipment tab is full (23 swords)")
	_check(inv.equip_from(Inventory.Ref.bag("equipment", 0)), "UNEQUIP: setup - the ring goes back on, freeing one bag slot")
	inv.add(sword)
	_check(not inv.unequip("ring") and inv.equipped.has("ring") and inv.count_of("iron_sword") == 24 and inv.count_of("copper_ring") == 1,
		"UNEQUIP: with a full bag the gear stays on (nothing is lost)")

	# 消耗一个
	inv = Inventory.new()
	inv.add(potion, 3)
	inv.consume(Inventory.Ref.bag("consumable", 0))
	inv.consume(Inventory.Ref.bag("consumable", 0))
	_check(inv.stack_at(Inventory.Ref.bag("consumable", 0)).count == 1, "CONSUME: one at a time")
	inv.consume(Inventory.Ref.bag("consumable", 0))
	_check(inv.stack_at(Inventory.Ref.bag("consumable", 0)) == null and inv.count_of("potion_hp_small") == 0, "CONSUME: the slot is empty once they are gone")

	# 冷却按物品记, 到时间就好了
	inv.start_cooldown(large)
	_check(inv.cooldown_left("potion_hp_large") > 7.5 and inv.cooldown_left("potion_hp_small") == 0.0, "COOLDOWN: tracked per item")
	await _step(60 * 8 + 3)
	_check(inv.cooldown_left("potion_hp_large") == 0.0, "COOLDOWN: it runs out")

	# 整理: 按稀有度从高到低, 再按名字, 往左上角靠; 别的页不动
	inv = Inventory.new()
	inv.add(jelly, 3)
	inv.add(ItemDB.item("ogre_tusk"))
	inv.add(ItemDB.item("iron_scrap"), 2)
	inv.add(sword)
	inv.add(training)
	inv.transfer(Inventory.Ref.bag("material", 0), Inventory.Ref.bag("material", 11))
	_check(_ids(inv, "material") == ["ogre_tusk", "iron_scrap", "slime_jelly"], "SETUP: the materials page is out of order  %s" % [_ids(inv, "material")])
	var changes := [0]
	inv.changed.connect(func() -> void: changes[0] += 1)
	inv.sort_tab("material")
	_check(_ids(inv, "material") == ["ogre_tusk", "iron_scrap", "slime_jelly"] and inv.stack_at(Inventory.Ref.bag("material", 0)).def.id == "ogre_tusk"
		and _ids(inv, "equipment") == ["iron_sword", "training_sword"], "SORT: by rarity first, then name, packed to the top")
	# changed: 真的改了才发, 被拒绝的移动不发
	inv.transfer(Inventory.Ref.bag("material", 0), Inventory.Ref.bag("material", 5))
	inv.transfer(Inventory.Ref.bag("material", 0), Inventory.Ref.bag("equipment", 0))
	inv.sort_tab("material")
	_check(changes[0] == 3, "CHANGED: emitted once per real change, never for a refused move (%d)" % changes[0])

## 这一页里每格的数量(空格是 0), 从左上角排下来
func _counts(inv: Inventory, tab: String) -> Array:
	var result: Array = []
	for s in inv.bag[tab]:
		result.append(s.count if s != null else 0)
	while not result.is_empty() and result.back() == 0:
		result.pop_back()   # 末尾的空格不列
	return result

## 这一页里有东西的格子的物品 id, 从左上角排下来
func _ids(inv: Inventory, tab: String) -> Array:
	var result: Array = []
	for s in inv.bag[tab]:
		if s != null:
			result.append(s.def.id)
	return result

## 物品栏里放着 id 这个物品的第一个格子, 没有返回 null
func _ref_of(inv: Inventory, id: String) -> Inventory.Ref:
	for tab in inv.bag:
		for i in inv.bag[tab].size():
			var s: ItemStack = inv.bag[tab][i]
			if s != null and s.def.id == id:
				return Inventory.Ref.bag(tab, i)
	return null

# ---------------------------------------------------------------- 装备与消耗品对人物的影响
## 穿戴改变人物的能力; 伤害按攻击力放大、按防御减免; 消耗品回血, 有冷却, 快捷键可用
func _test_items_player() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var inv := player.inventory
	var kit := ItemDB.starter()
	var kit_ok := true
	for slot in kit.get("equipped", {}):
		kit_ok = kit_ok and inv.equipped.has(slot) and inv.equipped[slot].def.id == kit.equipped[slot]
	for entry in kit.get("bag", []):
		kit_ok = kit_ok and inv.count_of(str(entry["id"])) >= int(entry.get("count", 1))
	_check(kit_ok and battle_has_player_only(main), "KIT: a new player starts with the starter kit on and in the bag")

	# 能力 = 基础值 + 身上装备的合计
	var t := inv.stat_totals()
	_check(player.max_hp == 100 + int(t.get("hp", 0)) and player.hp == player.max_hp, "GEAR: HP MAX = base + gear (%d)" % player.max_hp)
	_check(player.attack_power == 100 + int(t.get("atk", 0)) and player.defense == int(t.get("def", 0)), "GEAR: attack power / defense come from the gear (%d / %d)" % [player.attack_power, player.defense])
	_check(is_equal_approx(player.move_speed, 330.0 * (1.0 + float(t.get("move_speed", 0.0)) / 100.0)), "GEAR: move speed = base x (1 + bonus %%) (%.1f)" % player.move_speed)
	_check(is_equal_approx(player.attack_speed, 1.0 + float(t.get("attack_speed", 0.0)) / 100.0) and is_equal_approx(player.basic_combo[0].duration, 0.42 / player.attack_speed),
		"GEAR: attack speed scales the attack's timeline")

	# 伤害: 按攻击者的攻击力放大, 再按自己的防御减免
	var hundred := AttackDef.make({"damage": 100, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	_check(Hitbox.new(player, hundred).damage() == player.attack_power, "DAMAGE: a hit deals AttackDef.damage x attack power / 100")
	var expected := roundi(float(player.attack_power) * 200.0 / (200.0 + float(player.defense)))
	_check(player.damage_taken(Hitbox.new(player, hundred)) == expected, "DAMAGE: what the player takes is reduced by defense (%d from %d)" % [expected, player.attack_power])

	# 换装备 -> 能力跟着变
	var power0: int = player.attack_power
	_check(inv.equip_from(Inventory.Ref.bag("equipment", 0)), "GEAR: equipping from the bag")
	_check(player.attack_power == power0 + 10 and is_equal_approx(player.attack_speed, 1.05), "GEAR: the iron sword adds attack power and +5% attack speed")
	_check(is_equal_approx(player.basic_combo[0].active_from, 0.1 / 1.05) and is_equal_approx(player.air_slash.duration, 0.36 / 1.05) and is_equal_approx(player.basic_combo[2].cancel_from, 0.28 / 1.05),
		"GEAR: every hit of the combo and the air attack follow the new speed (cancel_from included)")
	for slot in inv.equipped.keys().duplicate():
		inv.unequip(slot)
	_check(player.max_hp == 100 and player.attack_power == 100 and player.defense == 0 and is_equal_approx(player.move_speed, 330.0) and is_equal_approx(player.attack_speed, 1.0),
		"GEAR: with nothing equipped the player is back to base stats")
	_check(player.hp == 100, "GEAR: current HP is clamped to the new maximum")

	# HP MAX 变多少, 当前 HP 跟着变多少; 脱下来不会低于 1
	player.hp = 40
	var coat := _ref_of(inv, "leather_coat")
	_check(inv.equip_from(coat) and player.max_hp == 120 and player.hp == 60, "GEAR: putting on +HP gear raises current HP by the same amount")
	_check(inv.unequip("top") and player.max_hp == 100 and player.hp == 40, "GEAR: taking it off lowers it again")
	inv.equip_from(coat)
	player.hp = 10
	inv.unequip("top")
	_check(player.hp == 1 and player.max_hp == 100, "GEAR: current HP never drops below 1 by taking gear off")

	# 防御再高也至少掉 1 点; 没有防御就是原伤害
	player.defense = 100000
	_check(player.damage_taken(Hitbox.new(player, hundred)) == 1, "DAMAGE: defense never makes the player immune (at least 1)")
	player.defense = 0
	_check(player.damage_taken(Hitbox.new(player, hundred)) == 100 and player.damage_taken(Hitbox.new(player, AttackDef.make({"damage": 0}))) == 0,
		"DAMAGE: no defense = full damage; a zero-damage hit deals nothing")
	# 怪物没有加成也没有防御
	var slime := MonsterDB.spawn("slime")
	var slime_takes: int = slime.damage_taken(Hitbox.new(player, hundred))
	var base_ok := slime.attack_power == 100 and slime.defense == 0 and slime_takes == 100 and Hitbox.new(slime, hundred).damage() == 100
	slime.free()
	_check(base_ok, "DAMAGE: monsters have no attack bonus and no defense")

	# 消耗品: 回血, 用掉一个, 冷却, 数字键, 没效果就不消耗
	player.hp = 30
	var used: Array = []
	player.item_used.connect(func(def: ItemDef, restored: int) -> void: used.append([def.id, restored]))
	_check(player.use_consumable(Inventory.Ref.quick(0)) and player.hp == 60 and inv.quick[0].count == 2, "USE: a potion from the quick bar restores 30%% of HP MAX, one is consumed (hp %d)" % player.hp)
	_check(used == [["potion_hp_small", 30]], "USE: item_used reports what was restored")
	_check(not player.use_consumable(Inventory.Ref.quick(0)) and inv.quick[0].count == 2 and inv.cooldown_left("potion_hp_small") > 4.0, "USE: the same potion is blocked while it cools down")
	_check(not player.use_consumable(Inventory.Ref.bag("equipment", 0)), "USE: gear cannot be used")
	await _step(60 * 5 + 3)
	_check(inv.cooldown_left("potion_hp_small") == 0.0, "USE: the cooldown runs out")
	await _press("quick_1")
	_check(player.hp == 90 and inv.quick[0].count == 1, "USE: number key 1 uses the first quick slot")
	player.hp = player.max_hp
	await _press("quick_1")
	_check(player.hp == player.max_hp and inv.quick[0].count == 1, "USE: not consumed when it would have no effect (HP already full)")
	# 用光了格子就空了
	var large := ItemDB.item("potion_hp_large")
	large.cooldown = 0.0
	inv.add(large, 2)
	var large_ref := _ref_of(inv, "potion_hp_large")
	_check(inv.transfer(large_ref, Inventory.Ref.quick(2)), "USE: setup - two large potions onto quick slot 3")
	player.hp = 10
	await _press("quick_3")
	await _press("quick_3")
	_check(player.hp == player.max_hp and inv.quick[2] == null and inv.count_of("potion_hp_large") == 0, "USE: potions are used until the slot is empty")
	large.cooldown = 8.0
	await _press("quick_3")
	_check(player.hp == player.max_hp, "USE: an empty quick slot does nothing")
	# 死了不能用; 锁着输入(切换房间)的时候也不能用
	inv.transfer(Inventory.Ref.bag("consumable", 0), Inventory.Ref.quick(3))
	player.input_locked = true
	_check(not player.use_consumable(Inventory.Ref.quick(3)) and player.hp == player.max_hp, "USE: locked input blocks it")
	player.input_locked = false
	player.hp = 20
	player.die()
	_check(not player.use_consumable(Inventory.Ref.quick(3)) and player.hp == 20, "USE: the dead cannot drink potions")
	await _step(105)   # 等 Game 的复活计时器到点, 免得它等一会儿去碰已经释放的玩家
	await _drop(main)

func battle_has_player_only(main: Node2D) -> bool:
	var battle: BattleSpace = main.get_node("Battle")
	return battle.entities.size() == 1 and battle.entities.has(_game(main).player)

# ---------------------------------------------------------------- 物品栏的界面
## 用鼠标和键盘走一遍界面: 开关窗口, 悬停提示, 右键穿 / 用 / 脱, 左键拿起放下, 拖动, Shift 快速移动, 分页, 整理, 快捷栏的数字键和冷却
func _test_item_ui() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var inv := player.inventory
	var ui := main.get_node("ItemUI")
	var tooltip: PanelContainer = ui._tooltip
	# at: 某个格子中心的界面坐标     id_at: 某个格子里物品的 id(空格是 "")
	var at := func(ref: Inventory.Ref) -> Vector2:
		return ui.slot_view(ref).get_global_rect().get_center()
	var id_at := func(ref: Inventory.Ref) -> String:
		var s := inv.stack_at(ref)
		return s.def.id if s != null else ""
	var gear := Inventory.Ref.bag("equipment", 0)   # 开局礼包: 铁剑
	var free := Inventory.Ref.bag("equipment", 4)   # 空格
	var weapon := Inventory.Ref.equip("weapon")
	var ring := Inventory.Ref.equip("ring")
	var quick0 := Inventory.Ref.quick(0)

	# 窗口开局是关着的; 快捷栏一直在
	_check(not ui.is_open() and ui.slot_view(gear) != null and ui.slot_view(quick0).is_visible_in_tree() and not ui.slot_view(gear).is_visible_in_tree(), "UI: the window starts closed, the quick bar is always on screen")
	_check(ui.slot_view(quick0).key_label == "1" and ui.slot_view(ring).caption == "Ring", "UI: quick slots are numbered, empty equipment slots name their slot")
	await _press("toggle_inventory")
	_check(ui.is_open() and ui.slot_view(gear).is_visible_in_tree(), "UI: I opens the window")
	await _press("ui_cancel")
	_check(not ui.is_open(), "UI: Esc closes it")
	await _press("toggle_inventory")
	await _press("toggle_inventory")
	_check(not ui.is_open(), "UI: I toggles it closed")
	await _press("toggle_inventory")
	_check(ui.is_open(), "UI: and open again")

	# 纸娃娃和物品栏显示物品栏里的东西
	var views_ok := true
	for view: ItemSlot in ui._slots.values():
		views_ok = views_ok and view.stack == inv.stack_at(view.get_meta("ref"))
	_check(views_ok, "UI: every slot shows what the inventory holds in it")
	_check(ui._stat_labels["atk"].text == str(player.attack_power) and ui._stat_labels["hp"].text == str(player.max_hp) and ui._stat_labels["move_speed"].text == "+3%",
		"UI: the paper doll lists the player's attack power, HP MAX and bonuses")
	_check(ui._doll_preview.texture != null, "UI: the paper doll shows the character")

	# 悬停 -> 提示框
	await _mouse_move(at.call(gear))
	_check(tooltip.visible and ui._tt_name.text == "Iron Sword" and ui._tt_kind.text == "Uncommon · Lv.1 · Weapon"
		and ui._tt_hint.text == "Right-click to equip  ·  drag out of the window to drop",
		"UI: hovering a slot shows its name, rarity, level, type and how to use it")
	_check(ui._tt_stats.get_child_count() == 4 and ui._tt_stats.get_child(1).text == "+22" and ui._tt_stats.get_child(3).text == "+5%", "UI: the tooltip lists the item's stats")
	await _mouse_move(at.call(ring))
	_check(tooltip.visible and ui._tt_name.text == "Ring" and ui._tt_kind.text == "Nothing equipped", "UI: hovering an empty equipment slot names the slot")
	await _mouse_move(at.call(quick0))
	_check(tooltip.visible and ui._tt_name.text == "Small HP Potion" and ui._tt_effect.text == "Use: Restores 30% of HP MAX" and ui._tt_hint.text.begins_with("Press 1 to use"),
		"UI: hovering a quick slot explains the consumable and its key")
	await _mouse_move(OUTSIDE)
	_check(not tooltip.visible, "UI: the tooltip goes away when the mouse leaves")

	# 右键: 物品栏里的装备穿上(部位上原来的换回这一格)
	var power0: int = player.attack_power
	await _mouse_click(at.call(gear), MOUSE_BUTTON_RIGHT)
	_check(inv.equipped["weapon"].def.id == "iron_sword" and id_at.call(gear) == "training_sword" and ui.hand() == null, "UI: right-click equips gear from the bag, swapping the old one back")
	_check(player.attack_power == power0 + 10 and tooltip.visible and ui._tt_name.text == "Training Sword", "UI: the player got stronger and the tooltip now shows the swapped-in item")
	await _mouse_click(at.call(weapon), MOUSE_BUTTON_RIGHT)
	_check(not inv.equipped.has("weapon") and id_at.call(free) == "iron_sword" and player.attack_power == power0 - 12, "UI: right-click on an equipment slot takes the gear off into the first free bag slot")

	# 左键拿起 / 放下
	await _mouse_click(at.call(free))
	_check(ui.hand() != null and ui.hand().is_same(free) and ui._held_view.visible and ui.slot_view(free).held, "UI: left-click picks an item up, it follows the mouse; its slot shows it dimmed")
	var hand_at: Vector2 = at.call(weapon)
	await _mouse_move(hand_at)
	_check(ui._held_view.position.distance_to(hand_at - Vector2(ItemSlot.SIZE, ItemSlot.SIZE) * 0.5) < 0.01, "UI: the held item follows the mouse")
	await _mouse_click(hand_at)
	_check(ui.hand() == null and inv.equipped["weapon"].def.id == "iron_sword" and not ui._held_view.visible, "UI: clicking a slot puts the held item down")
	await _mouse_click(at.call(weapon))
	_check(ui.hand() != null and inv.equipped["weapon"].def.id == "iron_sword", "UI: picking up keeps the item in its slot until it is placed")
	await _mouse_click(at.call(weapon))
	_check(ui.hand() == null and inv.equipped["weapon"].def.id == "iron_sword", "UI: clicking the source slot puts it back")
	# 拖动: 在武器格按下, 拖到空格上松开
	await _mouse_drag(at.call(weapon), at.call(free))
	_check(ui.hand() == null and not inv.equipped.has("weapon") and id_at.call(free) == "iron_sword", "UI: press, drag onto another slot and release moves the item")
	# 放不下的格子: 东西还拿在手里, 什么都不变
	await _mouse_click(at.call(free))
	await _mouse_click(at.call(ring))
	_check(ui.hand() != null and not inv.equipped.has("ring") and id_at.call(free) == "iron_sword", "UI: a slot that cannot take the item refuses it; it stays in hand")
	# 左键点窗口外面 = 扔到地上(高级装备不用确认); 落在脚前, 走过去按 X 捡回来
	await _mouse_click(OUTSIDE)
	var world: Node2D = player.get_parent()
	var dropped := _ground(world)
	_check(ui.hand() == null and id_at.call(free) == "" and dropped.size() == 1 and dropped[0].stack.def.id == "iron_sword", "UI: left-clicking outside the window drops the held item on the ground")
	await _step(45)
	player.global_position = dropped[0].global_position + Vector2(-30.0, 0.0)
	await _press("pick_up")
	_check(_ground(world).is_empty() and id_at.call(free) == "iron_sword", "UI: the dropped item lies in front of the player and X picks it back up")
	await _mouse_click(at.call(free))
	await _press("toggle_inventory")
	_check(ui.hand() == null and not ui.is_open() and id_at.call(free) == "iron_sword", "UI: closing the window returns the held item")
	await _press("toggle_inventory")

	# Shift + 左键: 物品栏里的装备 -> 部位; 部位 -> 物品栏
	await _mouse_click(at.call(free), MOUSE_BUTTON_LEFT, true)
	_check(inv.equipped["weapon"].def.id == "iron_sword" and id_at.call(free) == "" and ui.hand() == null, "UI: Shift + click equips gear straight from the bag")
	await _mouse_click(at.call(weapon), MOUSE_BUTTON_LEFT, true)
	_check(not inv.equipped.has("weapon") and id_at.call(free) == "iron_sword", "UI: Shift + click on an equipment slot takes it off")

	# 分页
	var potion := Inventory.Ref.bag("consumable", 0)
	_check(ui.slot_view(potion) == null, "UI: only the selected tab has slots")
	await _mouse_click(ui._tab_buttons[1].get_global_rect().get_center())
	_check(ui.slot_view(potion) != null and ui.slot_view(potion).is_visible_in_tree() and ui.slot_view(gear) == null and id_at.call(potion) == "potion_hp_small",
		"UI: clicking a tab shows that page (its slots are rebuilt, the old ones are gone)")
	# Shift + 左键: 消耗品 <-> 快捷栏(同种物品并堆)
	await _mouse_click(at.call(potion), MOUSE_BUTTON_LEFT, true)
	_check(inv.quick[0].count == 8 and id_at.call(potion) == "", "UI: Shift + click moves a consumable to the quick bar, merging with the stack there")
	await _mouse_click(at.call(quick0), MOUSE_BUTTON_LEFT, true)
	_check(inv.quick[0] == null and id_at.call(potion) == "potion_hp_small" and inv.stack_at(potion).count == 8, "UI: Shift + click on a quick slot moves it back to the bag")

	# 右键消耗品用一个; 数字键用快捷栏的; 冷却显示在格子上
	var quick2 := Inventory.Ref.quick(2)
	inv.transfer(potion, quick2)
	player.hp = 40
	var healed := 40 + roundi(0.3 * player.max_hp)
	await _mouse_click(at.call(quick2), MOUSE_BUTTON_RIGHT)
	_check(player.hp == healed and inv.quick[2].count == 7, "UI: right-click on a consumable uses one (hp %d)" % player.hp)
	_check(ui._quick_views[2].cooldown > 4.0 and ui._quick_views[2].cooldown_total == 5.0, "UI: a cooling quick slot shows its cooldown")
	await _press("quick_3")
	_check(player.hp == healed and inv.quick[2].count == 7, "UI: pressing the key during the cooldown does nothing")
	await _mouse_move(at.call(quick2))
	_check(tooltip.visible and ui._tt_cooldown.text.begins_with("Cooldown"), "UI: the tooltip shows the cooldown")

	# 整理
	inv.add(ItemDB.item("slime_jelly"), 2)
	inv.add(ItemDB.item("ogre_tusk"))
	inv.add(ItemDB.item("iron_scrap"))
	inv.transfer(Inventory.Ref.bag("material", 0), Inventory.Ref.bag("material", 11))
	await _mouse_click(ui._tab_buttons[2].get_global_rect().get_center())
	var sort := _find_button(ui, "Sort")
	await _mouse_click(sort.get_global_rect().get_center())
	var ids: Array = []
	for i in 4:
		ids.append(id_at.call(Inventory.Ref.bag("material", i)))
	_check(ids == ["ogre_tusk", "iron_scrap", "slime_jelly", ""], "UI: Sort orders the page by rarity, then name  %s" % [ids])
	_check(ui.slot_view(Inventory.Ref.bag("material", 0)).stack.def.id == "ogre_tusk", "UI: the slots follow the sort")

	# 窗口开着游戏不停: 键盘照常操作人物
	var x0: float = player.global_position.x
	Input.action_press("move_right")
	await _step(10)
	Input.action_release("move_right")
	_check(player.global_position.x > x0 + 20.0, "UI: with the window open the keyboard still moves the player")
	await _drop(main)

## 按文字找一个按钮
func _find_button(node: Node, text: String) -> Button:
	if node is Button and node.text == text:
		return node
	for child in node.get_children():
		var found := _find_button(child, text)
		if found != null:
			return found
	return null

# ---------------------------------------------------------------- 怪物掉落: 配置
## data/drops.json 能读出来, 怪物表里每种怪引用的掉落表都在, 装备按等级分成一池一池的; 写错的地方 DropDB 会报出来
func _test_drops_config() -> void:
	DropDB.ensure_loaded()
	_check(DropDB.errors.is_empty(), "DROP CONFIG: drops.json loads without errors  %s" % str(DropDB.errors))
	var ids := DropDB.ids()
	var monsters_ok := true
	var monster_tables := {}
	for id in MonsterDB.ids():
		var table_id: String = MonsterDB.monster(id).drop_table
		monsters_ok = monsters_ok and (table_id == "" or DropDB.has_table(table_id))
		monster_tables[table_id] = true
	_check(ids.size() >= 3 and monsters_ok, "DROP CONFIG: every monster in the monster table names an existing drop table (%d tables)" % ids.size())
	var breakables_ok := true
	for id in BreakableDB.ids():
		var table_id: String = BreakableDB.breakable(id).drop_table
		breakables_ok = breakables_ok and (table_id == "" or DropDB.has_table(table_id))
	_check(breakables_ok, "DROP CONFIG: every breakable in the breakable table names an existing drop table too")
	var tables_ok := true
	for id in ids:
		var t := DropDB.table(id)
		if monster_tables.has(id):
			tables_ok = tables_ok and t.gear_chance > 0.0 and t.gear_rolls >= 1   # 怪物的表都掷装备; 可破坏物的不一定(罐子里不出装备)
		for e in t.drops:
			tables_ok = tables_ok and ItemDB.has(str(e["id"])) and float(e["chance"]) > 0.0 and int(e["min"]) >= 1 and int(e["max"]) >= int(e["min"])
	_check(tables_ok, "DROP CONFIG: every monster's table rolls for gear, and every table lists real items with chances and counts")
	var boss := DropDB.table("ogre_boss")
	_check(boss != null and boss.gear_chance == 1.0 and boss.gear_rolls >= 2, "DROP CONFIG: the boss always drops several pieces of gear")
	var gear_ok := true
	var max_level := 0
	for id in ItemDB.ids():
		var def := ItemDB.item(id)
		if def.type == ItemDef.Type.EQUIPMENT:
			gear_ok = gear_ok and def.level >= 1
			max_level = maxi(max_level, def.level)
	_check(gear_ok and not ItemDB.item("novice_medal").monster_drop, "DROP CONFIG: every piece of gear has a level; the title is not dropped by monsters")
	# 等级窗口: 每个地牢等级都有一池等级相近的装备, 而且每一档稀有度都有货
	var window := DropDB.level_window()
	var bands_ok := true
	var rarities_ok := true
	var sample := ""
	for level in [1, 3, 6, 10, 13, 16, 20, 23, 26]:
		var pool := DropDB.gear_pool(level)
		var used := {}
		bands_ok = bands_ok and not pool.is_empty()
		for def in pool:
			bands_ok = bands_ok and absi(def.level - level) <= window and def.monster_drop
			used[def.rarity] = true
		for r in ItemDB.rarities():
			rarities_ok = rarities_ok and used.has(r["id"])
		sample += "Lv.%d: %d  " % [level, pool.size()]
	_check(bands_ok, "DROP CONFIG: every dungeon level has a pool of gear near its own level  [%s]" % sample)
	_check(rarities_ok, "DROP CONFIG: every rarity can drop at every dungeon level")
	var far := DropDB.gear_pool(100)
	_check(not far.is_empty() and far.all(func(d: ItemDef) -> bool: return d.level == max_level), "DROP CONFIG: a level with no gear nearby falls back to the closest level")
	_check(DropDB.gear_pool(1).all(func(d: ItemDef) -> bool: return d.id != "novice_medal"), "DROP CONFIG: gear marked monster_drop: false stays out of the pool")
	var chances := DropDB.rarity_chances()
	var total := 0.0
	var falling := true
	var prev := INF
	for c in chances:
		total += float(c["chance"])
		falling = falling and float(c["chance"]) <= prev
		prev = float(c["chance"])
	_check(is_equal_approx(total, 1.0) and falling and str(chances[0]["id"]) == "common", "DROP CONFIG: the rarity weights add up to 1, higher rarities rarer")

	# 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	DropDB._reset()
	DropDB._parse({
		"gear": {"chance": 1.5, "level_window": 2, "rarities": [
			{"rarity": "common", "weight": 100},
			{"rarity": "no_such_rarity", "weight": 5},
			{"rarity": "uncommon", "weight": -3},
			{"rarity": "rare"},
			"bogus",
		]},
		"monsters": [
			{"id": "t_slime", "drops": [
				{"item": "slime_jelly", "chance": 0.5, "count": [1, 2]},
				{"item": "no_such_item", "chance": 0.5},
				{"item": "slime_jelly", "chance": 60},
				{"item": "slime_jelly", "chance": 0.5, "count": [3, 1]},
				{"item": "slime_jelly", "chance": 0.5, "count": [0, 2]},
				{"item": "slime_jelly", "chance": 0.5, "count": "two"},
				{"item": "iron_sword", "chance": 0.5, "count": 2},
				"not a dict",
			]},
			{"id": "t_slime", "drops": []},
			{"drops": []},
			{"id": "t_bad", "gear_chance": 1.5, "gear_rolls": 0},
			{"id": "t_nodrops", "drops": "nope"},
			"not a dict",
		],
	})
	DropDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := DropDB.errors
	_check(DropDB.ids() == ["t_slime", "t_bad", "t_nodrops"], "DROP VALIDATION: a broken config is reported instead of crashing (%d tables kept)" % DropDB.ids().size())
	_check(bad.size() == 18 and str(bad).contains("no_such_item") and str(bad).contains("堆叠上限") and str(bad).contains("重复"),
		"DROP VALIDATION: all %d problems in the broken config are reported (expected 18)  %s" % [bad.size(), str(bad)])
	# 坏掉的条目不会掷出不可能的东西
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var safe := true
	for i in 100:
		for s in DropDB.roll("t_slime", 1, rng):
			safe = safe and (s.def.id == "slime_jelly" or s.def.id == "iron_sword") and s.count >= 1 and s.count <= s.def.max_stack
		safe = safe and DropDB.roll("t_bad", 1, rng).is_empty()
	_check(safe and DropDB.table("t_bad").gear_chance == 0.0 and DropDB.table("t_bad").gear_rolls == 1, "DROP VALIDATION: broken entries never roll something impossible")
	# 重新读真正的配置
	DropDB._reset()
	DropDB.ensure_loaded()
	_check(DropDB.errors.is_empty() and DropDB.ids() == ids, "DROP VALIDATION: the real config loads again after the broken one")

# ---------------------------------------------------------------- 怪物掉落: 掷点(纯数据)
## 掉落表的每一条按自己的概率独立掷; 随机装备按等级配池、按权重掷稀有度
func _test_drops_roll() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	DropDB._reset()
	DropDB._parse({
		"gear": {"chance": 0.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]},
		"monsters": [
			{"id": "r_fixed", "drops": [
				{"item": "slime_jelly", "chance": 1.0, "count": [2, 3]},
				{"item": "ogre_tusk", "chance": 0.0},
				{"item": "iron_scrap", "chance": 0.5},
			]},
			{"id": "r_gear", "gear_chance": 1.0, "gear_rolls": 2, "drops": [{"item": "potion_hp_small", "chance": 1.0}]},
			{"id": "r_never", "gear_chance": 0.0},
		],
	})
	DropDB._loaded = true
	var always := true
	var never := true
	var some := false
	var not_always := false
	for i in 200:
		var got := {}
		for s in DropDB.roll("r_fixed", 1, rng):
			got[s.def.id] = int(got.get(s.def.id, 0)) + s.count
		var jelly: int = int(got.get("slime_jelly", 0))
		always = always and jelly >= 2 and jelly <= 3 and got.size() <= 2
		never = never and not got.has("ogre_tusk")
		some = some or got.has("iron_scrap")
		not_always = not_always or not got.has("iron_scrap")
	_check(always and never, "ROLL: a 100% entry always drops inside its count range, a 0% entry never")
	_check(some and not_always, "ROLL: a 50% entry drops some of the time (200 rolls)")
	var gear_ok := true
	for i in 60:
		var gear := 0
		var potions := 0
		for s in DropDB.roll("r_gear", 1, rng):
			if s.def.type == ItemDef.Type.EQUIPMENT:
				gear += 1
				gear_ok = gear_ok and absi(s.def.level - 1) <= 2 and s.count == 1 and s.def.rarity == "common"
			elif s.def.id == "potion_hp_small":
				potions += 1
			else:
				gear_ok = false
		gear_ok = gear_ok and gear == 2 and potions == 1
	_check(gear_ok, "ROLL: gear_chance 1 with 2 rolls gives exactly two pieces of gear near the monster's level, rolled by rarity weight")
	_check(DropDB.roll("r_never", 1, rng).is_empty() and DropDB.roll("no_such_table", 1, rng).is_empty(), "ROLL: no roll or no table -> nothing")
	# 真配置: 怪物几级就掉几级的装备
	DropDB._reset()
	DropDB.ensure_loaded()
	var high := DropDB.roll_gear(26, rng)
	var low := DropDB.roll_gear(1, rng)
	_check(high != null and high.def.level == 26 and low != null and low.def.level == 1, "ROLL: a Lv.26 monster drops Lv.26 gear, a Lv.1 monster Lv.1 gear")
	# 池里没有掷中的那一档 -> 往下找最近的有货的一档(把 1 级的传说和史诗暂时改成普通, 1 级就没有这两档了)
	var sabre := ItemDB.item("moonlit_sabre")
	var ember := ItemDB.item("ember_blade")
	var sabre_rarity := sabre.rarity
	var ember_rarity := ember.rarity
	sabre.rarity = "common"
	ember.rarity = "common"
	DropDB._reset()
	DropDB._parse({"gear": {"chance": 1.0, "level_window": 2, "rarities": [{"rarity": "legendary", "weight": 1}]}, "monsters": [{"id": "x", "gear_chance": 1.0}]})
	DropDB._loaded = true
	var stepped := true
	for i in 20:
		var s := DropDB.roll_gear(1, rng)
		stepped = stepped and s != null and s.def.id == "silver_earring"
	sabre.rarity = sabre_rarity
	ember.rarity = ember_rarity
	_check(stepped, "ROLL: a rarity with no gear at that level steps down to the next one that has (legendary -> unique)")
	# 真配置的权重: 稀有度越高越少见
	DropDB._reset()
	DropDB.ensure_loaded()
	var counts := {}
	for i in 4000:
		var s := DropDB.roll_gear(13, rng)
		counts[s.def.rarity] = int(counts.get(s.def.rarity, 0)) + 1
	var ranks := ItemDB.rarities()
	var falling := true
	for i in range(1, ranks.size() - 1):
		falling = falling and int(counts.get(ranks[i - 1]["id"], 0)) > int(counts.get(ranks[i]["id"], 0))
	falling = falling and int(counts.get("legendary", 0)) <= int(counts.get("epic", 0))
	_check(falling, "ROLL: with the real weights higher rarities are rarer (4000 rolls at Lv.13)  %s" % str(counts))

# ---------------------------------------------------------------- 怪物掉落: 掉在地上
## 怪物死的那一刻按掉落表掉东西: 从脚底弹出来、散开、落在地面里; 再死一次不掉两次; 没有掉落表的不掉
func _test_drops_ground() -> void:
	# 测试用的掉落表: 必掉 2 个果冻 + 1 块碎铁; 或者必掉 1 件随机装备
	DropDB._reset()
	DropDB._parse({
		"gear": {"chance": 1.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]},
		"monsters": [
			{"id": "t_fixed", "gear_chance": 0.0, "drops": [
				{"item": "slime_jelly", "chance": 1.0},
				{"item": "slime_jelly", "chance": 1.0},
				{"item": "iron_scrap", "chance": 1.0},
			]},
			{"id": "t_gear", "gear_chance": 1.0},
		],
	})
	DropDB._loaded = true
	var main := await _spawn_main()
	# 怪物掷掉落用的是全局随机数: 固定种子, 这一段可以复现。种子要设在生成主场景之后: main._ready 会 randomize()
	seed(20241203)
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var world: Node2D = _room(main).world
	var arena: Arena = _room(main).arena
	player.global_position = _at(main, Vector2(400, 464))
	player.facing = 1
	var slime := _spawn_monster(main, "slime", Vector2(640, 464))
	slime.drop_table = "t_fixed"
	var from := slime.global_position
	var deaths := [0]
	slime.died.connect(func(_entity: Entity) -> void: deaths[0] += 1)
	slime.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(1)
	var items := _ground(world)
	var ids := []
	for it in items:
		ids.append(it.stack.def.id)
	ids.sort()
	_check(deaths[0] == 1 and ids == ["iron_scrap", "slime_jelly", "slime_jelly"], "LOOT: a monster drops what its table says, exactly once  %s" % [ids])
	_check(items.size() == 3 and items.all(func(it: GroundItem) -> bool: return not it.settled and it.global_position.distance_to(from) < 12.0 and it.get_parent() == world),
		"LOOT: the loot pops out of the monster's feet into the same room, still in the air")
	await _step(50)
	var landed := true
	var spread := true
	var ground := arena.ground_rect().grow(-1.0)
	for i in items.size():
		var it := items[i]
		landed = landed and it.settled and it.height == 0.0 and ground.has_point(it.global_position)
		landed = landed and battle.first_obstacle(Rect2(it.global_position - Vector2(10.0, 6.0), Vector2(20.0, 12.0))) == null
		landed = landed and it.global_position.distance_to(from) <= GroundItem.SCATTER_MAX + 1.0
		for j in i:
			spread = spread and items[j].global_position.distance_to(it.global_position) > GroundItem.MIN_GAP - 1.0
	_check(landed and spread, "LOOT: it lands scattered around the monster, inside the ground, clear of obstacles and of each other")
	_check(_room(main).ground_items().size() == 3, "LOOT: the room lists what lies on its ground")
	# 再死一次不掉两次; 没有掉落表的怪物什么都不掉
	slime.die()
	var ogre := _spawn_monster(main, "ogre", Vector2(1000, 560))
	ogre.drop_table = ""
	ogre.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(2)
	_check(_ground(world).size() == 3, "LOOT: a monster without a drop table drops nothing; dying twice does not drop twice")
	# 怪物几级就掉几级的装备
	var veteran := _spawn_monster(main, "ogre", Vector2(900, 400))
	veteran.drop_table = "t_gear"
	veteran.level = 26
	veteran.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(2)
	var gear := _ground(world)
	_check(gear.size() == 4 and gear[3].stack.def.type == ItemDef.Type.EQUIPMENT and gear[3].stack.def.level == 26 and gear[3].stack.count == 1,
		"LOOT: a Lv.26 monster drops one piece of Lv.26 gear (%s)" % (gear[3].stack.def.display_name if gear.size() == 4 else "-"))
	# 死在墙角: 东西朝屋里散开, 不会被全挤到角落里; 前后几批掉落互相也不叠
	var corner := _spawn_monster(main, "slime", Vector2(100, 350))
	corner.drop_table = "t_fixed"
	corner.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(50)
	var all := _ground(world)
	var inner := Rect2(arena.ground_rect().position + GroundItem.EDGE_MARGIN, arena.ground_rect().size - GroundItem.EDGE_MARGIN * 2.0)
	var spread_ok := all.size() == 7
	for i in all.size():
		var one := all[i]
		spread_ok = spread_ok and one.settled and inner.has_point(one.global_position)
		spread_ok = spread_ok and battle.first_obstacle(Rect2(one.global_position - Vector2(10.0, 6.0), Vector2(20.0, 12.0))) == null
		for j in i:
			spread_ok = spread_ok and all[j].global_position.distance_to(one.global_position) > GroundItem.MIN_GAP - 1.0
	_check(spread_ok, "LOOT: a monster dying in a corner still spills its loot into the room, and no two items anywhere land on top of each other (%d items)" % all.size())
	# 死在墙角、随机数各种各样(150 个种子): 每次掉 3 件, 落点都要在地面里、彼此不叠在一起。
	# 以前在墙角里只有两圈粗候选位, 第三件有五分之一的概率退回怪物脚下, 和兄弟物品叠在一起
	var rng := RandomNumberGenerator.new()
	var corner_ok := true
	var crowd_ok := true
	var jelly := ItemDB.item("slime_jelly")
	var batch: Array[ItemStack] = []
	var many: Array[ItemStack] = []
	for i in 3:
		batch.append(ItemStack.new(jelly))
	for i in 8:
		many.append(ItemStack.new(jelly))
	for i in 150:
		rng.seed = i
		for spot: Vector2 in [Vector2(100, 350), Vector2(1180, 350), Vector2(100, 580), Vector2(1180, 580)]:
			for it in _ground(world):
				it.free()
			GroundItem.scatter(world, arena, spot, batch, rng)
			var lying := _ground(world)
			corner_ok = corner_ok and lying.size() == 3
			for a in lying.size():
				corner_ok = corner_ok and inner.has_point(lying[a].landing_point())   # 刚撒出来还在飞: 看将要落到的地方
				for b in a:
					corner_ok = corner_ok and lying[b].landing_point().distance_to(lying[a].landing_point()) > GroundItem.MIN_GAP - 1.0
		# 屋子中间一次掉 8 件(Boss 那样): 也要散得开
		for it in _ground(world):
			it.free()
		GroundItem.scatter(world, arena, Vector2(640, 464), many, rng)
		var pile := _ground(world)
		crowd_ok = crowd_ok and pile.size() == 8
		for a in pile.size():
			for b in a:
				crowd_ok = crowd_ok and pile[b].landing_point().distance_to(pile[a].landing_point()) > GroundItem.MIN_GAP - 1.0
	for it in _ground(world):
		it.free()
	_check(corner_ok, "LOOT: dying in any of the four corners never stacks the loot (150 seeds x 4 corners)")
	_check(crowd_ok, "LOOT: eight drops in the middle of a room never stack either (150 seeds)")
	await _drop(main)

# ---------------------------------------------------------------- 拾取
## 走到物品旁边: 拾取范围内最近的一件高亮, 按 X 捡起来; 范围外 / 锁输入 / 死了不行; 物品栏满了能拿多少拿多少
func _test_drops_pickup() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var inv := player.inventory
	var fx: Node2D = main.get_node("FX")
	var world: Node2D = _room(main).world
	var arena: Arena = _room(main).arena
	var jelly := ItemDB.item("slime_jelly")
	# 头上飘着的字里有没有 text
	var floats := func(text: String) -> bool:
		for f in fx.get_children():
			if f is FloatingText and f.text == text:
				return true
		return false
	var a := GroundItem.place(world, arena, _at(main, Vector2(600, 464)), ItemStack.new(jelly, 2))
	var b := GroundItem.place(world, arena, _at(main, Vector2(660, 464)), ItemStack.new(ItemDB.item("iron_scrap")))
	player.global_position = _at(main, Vector2(300, 464))
	await _step(2)
	_check(player.nearest_item() == null and not a.highlighted and not b.highlighted, "PICKUP: from far away nothing is in reach")
	player.global_position = _at(main, Vector2(610, 464))
	await _step(2)
	_check(player.nearest_item() == a and a.highlighted and not b.highlighted, "PICKUP: the nearest item in reach is highlighted")
	player.global_position = _at(main, Vector2(600, 464 + Player.PICKUP_RANGE.y + 12.0))
	await _step(2)
	_check(player.nearest_item() == null and not a.highlighted, "PICKUP: outside the range in depth nothing is highlighted")
	player.global_position = _at(main, Vector2(600 - Player.PICKUP_RANGE.x - 12.0, 464))
	await _step(2)
	_check(player.nearest_item() == null and not a.highlighted, "PICKUP: outside the range sideways nothing is highlighted")
	# 锁着输入(切换房间)/ 死了的时候不捡
	player.global_position = _at(main, Vector2(610, 464))
	await _step(2)
	player.input_locked = true
	await _press("pick_up")
	var locked_out := is_instance_valid(a) and a.stack.count == 2
	player.input_locked = false
	player.die()
	var dead_out := not player.try_pick_up() and a.stack.count == 2
	player.reset(_at(main, Vector2(610, 464)))
	_check(locked_out and dead_out, "PICKUP: locked input (changing rooms) or being dead blocks it")
	# X: 捡最近的一件; 再按一次捡下一件; 没有了就什么都不发生
	var events: Array = []
	player.item_picked.connect(func(def: ItemDef, taken: int, left: int) -> void: events.append([def.id, taken, left]))
	var jelly0: int = inv.count_of("slime_jelly")
	var scrap0: int = inv.count_of("iron_scrap")
	await _step(2)
	await _press("pick_up")
	_check(events == [["slime_jelly", 2, 0]] and inv.count_of("slime_jelly") == jelly0 + 2 and not is_instance_valid(a) and b.highlighted,
		"PICKUP: X takes the highlighted stack into the bag and it leaves the ground; the highlight moves on")
	await _press("pick_up")
	_check(events.size() == 2 and events[1] == ["iron_scrap", 1, 0] and inv.count_of("iron_scrap") == scrap0 + 1 and player.nearest_item() == null,
		"PICKUP: the next press takes the next item until nothing is left")
	await _press("pick_up")
	_check(events.size() == 2 and _ground(world).is_empty(), "PICKUP: nothing in reach -> nothing happens")
	# 稀有及以上捡起来时在头上报名字(和 DNF 一样), 普通的不报
	GroundItem.place(world, arena, _at(main, Vector2(640, 464)), ItemStack.new(ItemDB.item("knight_blade")))
	await _press("pick_up")
	_check(inv.count_of("knight_blade") == 1 and floats.call("Knight's Blade"), "PICKUP: picking up a rare item names it above the player")
	GroundItem.place(world, arena, _at(main, Vector2(640, 464)), ItemStack.new(jelly))
	await _press("pick_up")
	_check(not floats.call("Slime Jelly"), "PICKUP: common loot goes into the bag silently")
	# 物品栏满了: 能放多少拿多少, 剩下的留在地上, 提示物品栏满
	jelly.max_stack = 2
	while inv.add(jelly, 2) == 0:
		pass   # 把材料页塞满
	var full: int = inv.count_of("slime_jelly")
	var pile := GroundItem.place(world, arena, _at(main, Vector2(640, 464)), ItemStack.new(jelly, 5))
	await _press("pick_up")
	_check(is_instance_valid(pile) and pile.stack.count == 5 and events.back() == ["slime_jelly", 0, 5] and floats.call("Inventory full"),
		"PICKUP: with a full bag nothing is taken, the pile stays and the player is told the bag is full")
	inv.take(Inventory.Ref.bag("material", 1))   # 腾出一格(能放 2 个)
	await _press("pick_up")
	_check(pile.stack.count == 3 and events.back() == ["slime_jelly", 2, 3] and inv.count_of("slime_jelly") == full + 2,
		"PICKUP: with room for some, that much is taken and the rest stays on the ground")
	inv.take(Inventory.Ref.bag("material", 2))   # 再腾出两格(能放 4 个)
	inv.take(Inventory.Ref.bag("material", 3))
	var before: int = inv.count_of("slime_jelly")
	await _press("pick_up")
	_check(not is_instance_valid(pile) and events.back() == ["slime_jelly", 3, 0] and inv.count_of("slime_jelly") == before + 3 and _ground(world).is_empty(),
		"PICKUP: once everything fits the pile is gone for good")
	jelly.max_stack = ItemDB.DEFAULT_STACK
	await _step(105)   # 等 Game 的复活计时器到点(上面死过一次), 免得它等一会儿去碰已经释放的玩家
	await _drop(main)

# ---------------------------------------------------------------- 从物品栏扔到地上
## 手里的物品点窗口外面 / 拖出窗口松开 = 扔到地上; 稀有及以上先弹确认框(Esc / Cancel 留下, Drop 才扔)
func _test_drops_ui() -> void:
	var main := await _spawn()
	var player := _game(main).player
	var inv := player.inventory
	var ui := main.get_node("ItemUI")
	var world: Node2D = player.get_parent()
	# at: 某个格子中心的界面坐标     id_at: 某个格子里物品的 id(空格是 "")
	var at := func(ref: Inventory.Ref) -> Vector2:
		return ui.slot_view(ref).get_global_rect().get_center()
	var id_at := func(ref: Inventory.Ref) -> String:
		var s := inv.stack_at(ref)
		return s.def.id if s != null else ""
	var boots := Inventory.Ref.bag("equipment", 1)   # 开局礼包: 疾行之靴(稀有)
	var sword := Inventory.Ref.bag("equipment", 0)   # 铁剑(高级)
	## 等地上的东西落稳, 再按 X 把它捡回来
	var pick_back := func() -> bool:
		await _step(45)
		var lying := _ground(world)
		if lying.size() != 1:
			return false
		player.global_position = lying[0].global_position + Vector2(-30.0, 0.0)
		await _press("pick_up")
		return _ground(world).is_empty()
	await _press("toggle_inventory")
	_check(_ground(world).is_empty() and not ui.confirm_open(), "DROP: setup - nothing on the ground, no dialog")
	# 稀有: 先确认, 东西还在原来的格子里
	await _mouse_click(at.call(boots))
	await _mouse_click(OUTSIDE)
	_check(ui.confirm_open() and ui._confirm_name.text == "Swift Boots" and ui.hand() == null and id_at.call(boots) == "swift_boots" and _ground(world).is_empty(),
		"DROP: dropping a rare item asks first; nothing has moved yet")
	# 确认框开着: 后面的物品栏点不动, Esc / I 只关确认框
	await _mouse_click(at.call(sword))
	await _press("toggle_inventory")
	_check(ui.hand() == null and id_at.call(sword) == "iron_sword" and not ui.confirm_open() and ui.is_open(), "DROP: while the dialog is open the inventory behind it does not react; I only closes the dialog")
	await _mouse_click(at.call(boots))
	await _mouse_click(OUTSIDE)
	await _press("ui_cancel")
	_check(not ui.confirm_open() and ui.is_open() and id_at.call(boots) == "swift_boots", "DROP: Esc keeps the item and leaves the inventory open")
	await _mouse_click(at.call(boots))
	await _mouse_click(OUTSIDE)
	await _mouse_click(_find_button(ui, "Cancel").get_global_rect().get_center())
	_check(not ui.confirm_open() and id_at.call(boots) == "swift_boots" and _ground(world).is_empty(), "DROP: Cancel keeps the item")
	# Drop: 扔到脚前, 落地后走过去按 X 捡回来
	var boots0: int = inv.count_of("swift_boots")
	await _mouse_click(at.call(boots))
	await _mouse_click(OUTSIDE)
	await _mouse_click(_find_button(ui, "Drop").get_global_rect().get_center())
	var dropped := _ground(world)
	_check(not ui.confirm_open() and id_at.call(boots) == "" and dropped.size() == 1 and dropped[0].stack.def.id == "swift_boots", "DROP: Drop puts the item on the ground and empties the slot")
	var thrown_out := dropped.size() == 1 and not dropped[0].settled and dropped[0].global_position.distance_to(player.global_position) < 12.0
	await _step(45)
	var ahead := dropped.size() == 1 and dropped[0].settled and dropped[0].global_position.x - player.global_position.x > 20.0 and dropped[0].global_position.x - player.global_position.x <= Player.PICKUP_RANGE.x
	var dx: float = dropped[0].global_position.x - player.global_position.x if dropped.size() == 1 else -999.0
	var came_back: bool = await pick_back.call()
	_check(thrown_out and ahead and came_back and inv.count_of("swift_boots") == boots0,
		"DROP: it is tossed from where the player stands, lands in front of them and can be picked back up with X  [tossed %s ahead %s back %s dx %.0f boots %d -> %d]"
			% [thrown_out, ahead, came_back, dx, boots0, inv.count_of("swift_boots")])
	# 高级 / 普通: 不问, 直接扔
	await _mouse_click(at.call(sword))
	await _mouse_click(OUTSIDE)
	var straight: bool = not ui.confirm_open() and id_at.call(sword) == "" and _ground(world).size() == 1 and _ground(world)[0].stack.def.id == "iron_sword"
	came_back = await pick_back.call()
	_check(straight and came_back and id_at.call(sword) == "iron_sword", "DROP: an uncommon item is dropped right away, and comes back into the first free slot")
	# 拖出窗口松开 = 扔; 在窗口里面的空当上松开 = 还拿在手里; 右键点窗口外面 = 收回
	await _mouse_drag(at.call(sword), OUTSIDE)
	var dragged: bool = ui.hand() == null and id_at.call(sword) == "" and _ground(world).size() == 1
	came_back = await pick_back.call()
	_check(dragged and came_back and id_at.call(sword) == "iron_sword", "DROP: dragging an item out of the window and releasing drops it")
	var inside: Vector2 = ui._window.get_global_rect().position + Vector2(10.0, 10.0)
	await _mouse_down(at.call(sword))
	await _mouse_up(inside)
	_check(ui.hand() != null and id_at.call(sword) == "iron_sword" and _ground(world).is_empty(), "DROP: releasing inside the window (not on a slot) keeps the item in hand")
	await _mouse_click(OUTSIDE, MOUSE_BUTTON_RIGHT)
	_check(ui.hand() == null and id_at.call(sword) == "iron_sword" and _ground(world).is_empty(), "DROP: right-clicking outside puts it back instead")
	await _drop(main)

# ---------------------------------------------------------------- 换房间时地上的东西
## 没捡的掉落物留在原来的房间, 回去还在原来的位置(走回去 / jump_to 都一样); 重新开始地牢就清掉
func _test_drops_rooms() -> void:
	DropDB._reset()
	DropDB.ensure_loaded()
	var main := await _spawn_main()
	var d := _dungeon(main)
	var player := _player(main)
	d.build(DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(2)
	var jelly := ItemDB.item("slime_jelly")
	var spot := _at(main, Vector2(500, 464))
	GroundItem.place(d.room.world, d.room.arena, spot, ItemStack.new(jelly, 4))
	# 走进左边的房间: 东西留在身后的房间里
	var went: bool = await _walk_into_door(main, DungeonLayout.Dir.LEFT, Vector2(130, 484))
	_pacify(main)
	await _step(30)
	_check(went and d.cell == Vector2i(-1, 0) and _ground(d.room.world).is_empty() and player.nearest_item() == null, "LOOT: items stay behind in the room you left")
	# 清空这个房间, 走回起点房: 东西还在原来的位置
	_kill_all(main)
	await _step(5)
	went = await _walk_into_door(main, DungeonLayout.Dir.RIGHT, Vector2(1216.0 - 120.0, 464))
	_pacify(main)
	await _step(30)
	var back := _ground(d.room.world)
	_check(went and d.cell == START and back.size() == 1 and back[0].stack.count == 4 and back[0].settled and back[0].global_position.distance_to(spot) <= 0.01,
		"LOOT: coming back on foot, it is still lying where it was")
	var jelly0: int = player.inventory.count_of("slime_jelly")
	player.global_position = spot + Vector2(-20.0, 0.0)
	await _press("pick_up")
	_check(player.inventory.count_of("slime_jelly") == jelly0 + 4 and _ground(d.room.world).is_empty(), "LOOT: it can be picked up as usual")
	# 调试用的 jump_to 也一样
	GroundItem.place(d.room.world, d.room.arena, spot, ItemStack.new(jelly))
	d.jump_to(BOSS)
	_pacify(main)
	await _step(2)
	_check(d.cell == BOSS and _ground(d.room.world).is_empty(), "LOOT: jump_to leaves the item in the room you jumped out of")
	d.jump_to(START)
	await _step(2)
	back = _ground(d.room.world)
	_check(d.cell == START and back.size() == 1 and back[0].global_position.distance_to(spot) <= 0.01, "LOOT: and jumping back brings it back")
	# 重新开始: 地上的东西清掉
	GroundItem.place(d.room.world, d.room.arena, spot, ItemStack.new(jelly))
	d.build(DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(2)
	_check(_ground(d.room.world).is_empty() and d._leftovers.is_empty(), "LOOT: starting the dungeon over clears what was lying around")
	await _drop(main)


# ---------------------------------------------------------------- 可破坏物
## 配了可破坏物的测试地牢: kinds = [{"id": 种类, "weight": 权重(不写 1)}], count = 每个单元摆几个 [最少, 最多](不写正好 1 个)。
## 怪物和 _test_dungeon_def 一样
func _breakable_dungeon(id: String, kinds: Array, count := Vector2i(1, 1), level := 1) -> GameData.DungeonDef:
	var def := _make_dungeon(id, id, level)
	for k in kinds:
		def.breakables.append(_allow(k["id"], 0.0, float(k.get("weight", 1.0))))
	def.breakable_count = count
	return def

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

## 人物手里没有动作、场上没有放出去的东西(判定框都没了)。再摆下一批可破坏物之前先等这个:
## 上一招还没到期的判定框(横向 +-300)会打到新摆的, 下一个 start_attack 也放不出来(攻击状态里不放行)
func _idle_field(main: Node2D, player: Entity, max_frames := 60) -> bool:
	var battle: BattleSpace = main.get_node("Battle")
	return await _until(func() -> bool: return player.state != Entity.State.ATTACK and battle.hazards.is_empty(), max_frames)

## 可破坏物还活着、还剩 n 下才碎。等的过程中它可能已经碎了(节点到帧末就释放): lambda 里直接读 crate.left 会碰到已释放的节点,
## 测试会就地中断、后面的成片失败
func _left_is(b, n: int) -> bool:
	return is_instance_valid(b) and not b.is_broken() and b.left == n

## 可破坏物还剩几下碎; 已经碎了(节点释放了)返回 -1
func _left_int(b) -> int:
	return b.left if is_instance_valid(b) else -1

## 可破坏物已经碎了(节点释放了, 或者 left 到了 0、还没到帧末)
func _is_smashed(b) -> bool:
	return not is_instance_valid(b) or b.is_broken()

## 房间里的障碍(算上可破坏物)有没有两块占地区域互相压着的
func _obstacles_overlap(r: Room) -> bool:
	var found: Array = _obstacles_in(r)
	for i in found.size():
		for j in range(i + 1, found.size()):
			if (found[i] as Obstacle).footprint().intersects((found[j] as Obstacle).footprint()):
				return true
	return false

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

## 地上的东西(金币堆 + 物品)都落地停稳了
func _all_settled(world: Node) -> bool:
	var piles := _piles(world).all(func(p: GroundGold) -> bool: return p.settled)
	var items := _ground(world).all(func(g: GroundItem) -> bool: return g.settled)
	return piles and items

## FX 层里飘着的碎片(可破坏物碎了放的那个)有几个
func _debris_count(fx: Node) -> int:
	var n := 0
	for f in fx.get_children():
		if f is DebrisFx:
			n += 1
	return n

## 房间里障碍(不算可破坏物)的占地区域和活着的怪, 按先后: 比"摆不摆可破坏物, 怪和障碍的位置一样不一样"
func _furniture_of(r: Room) -> Array:
	var result: Array = []
	for node in r.world.get_children():
		if node is Breakable:
			continue
		if node is Obstacle:
			result.append(["obstacle", r.to_local(node.global_position), node.size])
		elif node is Monster and not node.is_dead():
			result.append(["monster", r.to_local(node.global_position), node.def.id])
	return result

# ---------------------------------------------------------------- 可破坏物: 配置
## data/breakables.json 能读出来、不写的就是默认值; 地牢配置里的 breakables / breakable_count、按权重和数量抽;
## 写错的地方两边的 DB 都报出来并换成能用的
func _test_breakables_config() -> void:
	BreakableDB.ensure_loaded()
	_check(BreakableDB.errors.is_empty(), "BREAKABLE CONFIG: breakables.json loads without errors  %s" % str(BreakableDB.errors))
	var ids := BreakableDB.ids()
	var barrel := BreakableDB.breakable("barrel")
	var pot := BreakableDB.breakable("pot")
	var crate := BreakableDB.breakable("crate")
	var boulder := BreakableDB.breakable("boulder")
	var pile := BreakableDB.breakable("bone_pile")
	_check(ids == ["barrel", "pot", "crate", "boulder", "bone_pile"] and BreakableDB.has("boulder") and not BreakableDB.has("nope") and BreakableDB.breakable("nope") == null,
		"BREAKABLE CONFIG: the kinds come in the file's order and are found by id")
	_check(barrel != null and barrel.shape == "barrel" and barrel.hits == 1 and barrel.size == Vector2(28, 20) and barrel.height == 46.0
		and barrel.body == Color("7a5a36") and barrel.accent == Color("3a3f4c") and barrel.blocking and barrel.drop_table == "barrel",
		"BREAKABLE CONFIG: a Barrel reads its shape, the hits it takes, its footprint, height, colors and drop table")
	_check(pot != null and pot.shape == "pot" and pot.hits == 1 and pot.size == Vector2(26, 18) and pot.height == 40.0 and pot.blocking
		and pot.body == Color("a07a4c") and pot.accent == Color("3a3f4c") and pot.drop_table == "pot",
		"BREAKABLE CONFIG: a kind that only names its drop table gets every default (a pot, 1 hit, 26 x 18, 40 high, blocking, default colors)")
	_check(crate != null and crate.hits == 2 and crate.shape == "crate" and boulder != null and boulder.hits == 3
		and pile != null and not pile.blocking and pile.drop_table == "" and pile.height == 14.0,
		"BREAKABLE CONFIG: a Crate takes 2 and a Boulder 3; a Bone Pile does not block and drops nothing")
	_check(Breakable.SHAPES == ["barrel", "pot", "crate", "rock"], "BREAKABLE CONFIG: the placeholder shapes a kind may name")
	var spawned: Breakable = BreakableDB.spawn("crate")
	var carries: bool = spawned != null and crate != null and spawned.def == crate and spawned.size == crate.size and spawned.left == 2
	if spawned != null:
		spawned.free()
	_check(carries and BreakableDB.spawn("nope") == null, "BREAKABLE CONFIG: spawn() builds one that carries its kind (footprint, hits left); an unknown id gives null")

	# 地牢的配置: 允许哪几种(带权重)、每个单元几个; 什么都不写的没有
	var trail := WorldDB.dungeon("forest_trail")
	var ruins := WorldDB.dungeon("thunder_ruins")
	var crypt := WorldDB.dungeon("sunken_crypt")
	_check(trail != null and trail.breakables.size() == 2 and trail.breakables[0].id == "barrel" and trail.breakables[0].weight == 1.0
		and trail.breakables[1].id == "pot" and trail.breakables[1].weight == 2.0 and trail.breakable_count == Vector2i(0, 3)
		and ruins != null and ruins.breakables.is_empty() and ruins.breakable_count == Vector2i(0, 2)
		and crypt != null and crypt.breakables.size() == 2 and crypt.breakables[1].id == "bone_pile" and crypt.breakables[1].weight == 3.0,
		"BREAKABLE CONFIG: a dungeon names the kinds it may place (with weights) and how many per screen; one that says nothing gets none, with the default 0 ~ 2")

	# 抽: 每个单元掷一次数量, 每个按权重抽种类
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var heavy := _breakable_dungeon("heavy", [{"id": "barrel"}, {"id": "pot", "weight": 99.0}], Vector2i(20, 20))
	var roll := heavy.roll_breakables(3, rng)
	var pots := 0
	var allowed := true
	for id in roll:
		pots += 1 if id == "pot" else 0
		allowed = allowed and (id == "barrel" or id == "pot")
	_check(roll.size() == 60 and allowed and pots >= 50, "BREAKABLE CONFIG: [20, 20] on 3 screens gives 60, nearly all of the 99-weighted kind (%d pots)" % pots)
	var ranged := _breakable_dungeon("ranged", [{"id": "crate"}], Vector2i(1, 3))
	var lowest := 99
	var highest := -1
	var within := true
	for i in 200:
		var n := ranged.roll_breakables(2, rng).size()
		lowest = mini(lowest, n)
		highest = maxi(highest, n)
		within = within and n >= 2 and n <= 6
	_check(within and lowest == 2 and highest == 6, "BREAKABLE CONFIG: [1, 3] per screen gives 2 ~ 6 in a 2-screen room, and both ends come up (%d ~ %d)" % [lowest, highest])
	var loose := _breakable_dungeon("loose", [{"id": "barrel"}], GameData.DungeonDef.DEFAULT_BREAKABLE_COUNT)
	var none := _make_dungeon("none", "None", 1)
	var quiet := _breakable_dungeon("quiet", [{"id": "barrel"}], Vector2i(0, 0))
	var loose_ok := true
	for i in 100:
		loose_ok = loose_ok and loose.roll_breakables(1, rng).size() <= 2
	_check(loose_ok and none.roll_breakables(3, rng).is_empty() and quiet.roll_breakables(3, rng).is_empty(),
		"BREAKABLE CONFIG: the default is 0 ~ 2 per screen; no kinds at all (or a count of 0) rolls nothing")

	# 写坏的可破坏物表: 每一处各报一条, 没法的不要、别的换成能用的
	BreakableDB._reset()
	BreakableDB._parse({"breakables": [
		{"id": "b_ok"},
		{"shape": "crate"},
		{"id": "b_ok"},
		"junk",
		{"id": "b_shape", "shape": "blob"},
		{"id": "b_hits", "hits": 0},
		{"id": "b_hits2", "hits": 1.5},
		{"id": "b_size", "size": [20, 0]},
		{"id": "b_size2", "size": [20]},
		{"id": "b_h", "height": -3},
		{"id": "b_blk", "blocking": "no"},
		{"id": "b_body", "body": "red"},
		{"id": "b_acc", "accent": 5},
		{"id": "b_drop", "drop_table": "no_such"},
		{"id": "b_keys", "colour": 1},
	], "extra": 1})
	BreakableDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := BreakableDB.errors
	_check(BreakableDB.ids() == ["b_ok", "b_shape", "b_hits", "b_hits2", "b_size", "b_size2", "b_h", "b_blk", "b_body", "b_acc", "b_drop", "b_keys"],
		"BREAKABLE VALIDATION: a broken table is reported instead of crashing (%d kinds kept)" % BreakableDB.ids().size())
	var want := ["breakables 里的一项要有 id", "id 重复了", "不是一个对象: junk", "shape 只能是", "hits 要是", "size 要是", "height 要是",
		"blocking 要是", "body 要是", "accent 要是", "没有掉落表 'no_such'", "里有不认识的字段 'colour'", "配置文件 里有不认识的字段 'extra'"]
	_check(bad.size() == 15 and _missing(bad, want) == "", "BREAKABLE VALIDATION: all 15 problems in the broken table are reported (expected 15)  %s" % _missing(bad, want))
	var fixed_up := true
	for id in ["b_shape", "b_hits", "b_hits2", "b_size", "b_size2", "b_h", "b_blk", "b_body", "b_acc", "b_drop", "b_keys"]:
		var d := BreakableDB.breakable(id)
		fixed_up = fixed_up and d != null
		if d != null:
			fixed_up = fixed_up and d.shape == "pot" and d.hits == 1 and d.size == Vector2(26, 18) and d.height == 40.0
			fixed_up = fixed_up and d.blocking and d.body == Color("a07a4c") and d.accent == Color("3a3f4c") and d.drop_table == ""
	_check(fixed_up, "BREAKABLE VALIDATION: what could be kept was kept with something usable in place of the broken value - the default shape, 1 hit, the default size / height / colors, blocking, no drop table")
	BreakableDB._reset()
	BreakableDB._parse({"breakables": "nope"})
	BreakableDB._loaded = true
	_check(BreakableDB.ids().is_empty() and BreakableDB.errors.size() == 1 and _says(BreakableDB.errors, "不是一个数组"),
		"BREAKABLE VALIDATION: a table that is not an array is one error and no kinds")
	BreakableDB._reset()
	BreakableDB._parse({"breakables": []})
	BreakableDB._loaded = true
	_check(BreakableDB.ids().is_empty() and BreakableDB.errors.is_empty(), "BREAKABLE VALIDATION: an empty table is not an error (no dungeon can place anything, that is all)")

	# 写坏的地牢配置: 种类那一条坏一条丢一条(权重写坏了换成 1), 数量写坏了按 0。校验要认得真正的种类: 先把表恢复成真的
	BreakableDB._reset()
	BreakableDB.ensure_loaded()
	WorldDB._reset()
	WorldDB._parse({"difficulties": [{"id": "normal", "name": "Normal", "color": "#ffffff"}], "regions": [{"id": "r", "dungeons": [
		{"id": "d_ok", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "breakables": [{"id": "barrel"}, {"id": "pot", "weight": 2}], "breakable_count": [1, 3]},
		{"id": "d_bad", "monsters": [{"id": "slime"}], "boss": "ogre_boss",
			"breakables": [{"id": "nope"}, {"weight": 2}, {"id": "barrel", "weight": 0}, {"id": "crate", "weight": -1}, "junk", {"id": "pot", "extra": 1}], "breakable_count": [3, 1]},
		{"id": "d_bad2", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "breakables": "barrel", "breakable_count": -1},
		{"id": "d_count", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "breakable_count": 2},
	]}]})
	WorldDB._loaded = true
	var wbad := WorldDB.errors
	var okay := WorldDB.dungeon("d_ok")
	var broken := WorldDB.dungeon("d_bad")
	var worse := WorldDB.dungeon("d_bad2")
	var counted := WorldDB.dungeon("d_count")
	var wanted := ["'nope': 可破坏物表里没有这一种", "breakables 里的一项要有 id", "weight 要是一个大于 0 的倍率", "不是一个对象: junk",
		"里有不认识的字段 'extra'", "breakable_count 要是一个 >= 0 的整数或者 [最少, 最多]", "breakables 不是一个数组"]
	_check(wbad.size() == 9 and _missing(wbad, wanted) == "", "BREAKABLE VALIDATION: all 9 problems in the dungeon configs are reported (expected 9)  %s" % _missing(wbad, wanted))
	_check(okay != null and okay.breakables.size() == 2 and okay.breakables[0].id == "barrel" and okay.breakables[0].weight == 1.0
		and okay.breakables[1].id == "pot" and okay.breakables[1].weight == 2.0 and okay.breakable_count == Vector2i(1, 3),
		"BREAKABLE VALIDATION: a well-formed dungeon keeps its kinds and weights and its count")
	_check(broken != null and broken.breakables.size() == 3 and broken.breakables[0].id == "barrel" and broken.breakables[0].weight == 1.0
		and broken.breakables[1].id == "crate" and broken.breakables[1].weight == 1.0 and broken.breakables[2].id == "pot" and broken.breakables[2].weight == 1.0
		and broken.breakable_count == Vector2i.ZERO,
		"BREAKABLE VALIDATION: entries with no id / an unknown kind / junk are dropped, the rest stay with a weight of 1 (one with an unknown key is reported but stays); an upside-down count gives 0")
	_check(worse != null and worse.breakables.is_empty() and worse.breakable_count == Vector2i.ZERO and counted != null and counted.breakables.is_empty()
		and counted.breakable_count == Vector2i(2, 2) and counted.roll_breakables(2, rng).is_empty(),
		"BREAKABLE VALIDATION: breakables that are not an array give none and a bad count gives 0; a count without kinds still rolls nothing")

	# 重新读真正的配置
	BreakableDB._reset()
	BreakableDB.ensure_loaded()
	WorldDB._reset()
	WorldDB.ensure_loaded()
	_check(BreakableDB.errors.is_empty() and BreakableDB.ids() == ids and WorldDB.errors.is_empty() and WorldDB.dungeon("forest_trail") != null,
		"BREAKABLE VALIDATION: the real tables load again after the broken ones")

# ---------------------------------------------------------------- 可破坏物: 规则
## 房间里怎么摆、谁能打得碎、一下怎么算、碎了之后(不挡路 / 掉东西 / 碎片 / 登记表)
func _test_breakables() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var arena := _room(main).arena
	var world := _room(main).world
	var fx: Node2D = main.get_node("FX")
	var lane := 416.0
	await _clear_field(main)
	var acc0 := player.accuracy
	player.crit_rate = 0.0
	player.magic_crit_rate = 0.0
	player.accuracy = -1000.0   # 对怪必 Miss: 可破坏物不掷命中, 照样打得中
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(2)
	var landed := [0]            # hit_landed 发了几次
	var hit_by: Array = []       # 谁的判定框打中了一下可破坏物(每一下记一个)
	var smashed: Array = []      # 碎的时候的样子(那一刻抄下来: 节点到帧末就释放了)
	battle.hit_landed.connect(func(_a: Entity, _t: Entity, _h: Hitbox, _n: int) -> void: landed[0] += 1)
	battle.breakable_hit.connect(func(a: Entity, _h: Hitbox, _b: Breakable) -> void: hit_by.append(a))
	battle.breakable_broken.connect(func(b: Breakable, a: Entity) -> void: smashed.append({
		"left": b.left, "obstacle": battle.obstacles.has(b), "listed": battle.breakables.has(b), "queued": b.is_queued_for_deletion(), "by_player": a == player}))

	# ---- 没碎的时候挡路(和障碍一样): 人物走到它跟前就停
	var crate := _spawn_breakable(main, "crate", Vector2(540.0, lane))
	await _step(1)
	var foot := crate.foot()
	_check(battle.breakables.size() == 1 and battle.breakables.has(crate) and battle.obstacles.has(crate) and crate.left == 2 and not crate.is_broken()
		and crate.level == _room(main).level and crate.difficulty == _dungeon(main).difficulty
		and crate.hurt_box() == Rect2(foot.x - 20.0, foot.y - 13.0 - 38.0, 40.0, 26.0 + 38.0),
		"BREAKABLE: an intact crate is listed as a breakable and as terrain, carrying the room's level; its hurt box is its 40 x 26 footprint grown 38 px upwards")
	Input.action_press("move_right")
	await _step(60)
	Input.action_release("move_right")
	_check(player.global_position.x > 440.0 and player.global_position.x < foot.x - 20.0 - 12.0, "BREAKABLE: the player walking at it stops short, as at any obstacle (%.0f)" % player.global_position.x)

	# ---- 一个判定框算一下: 挨了一下没碎; 不掷命中、不算打中、人物不顿帧
	var misses0 := battle.misses_dealt
	player.global_position = _at(main, Vector2(400.0, lane))
	player.velocity = Vector2.ZERO
	var beyond := _spawn_breakable(main, "crate", Vector2(900.0, lane))   # 同一格, 但在判定框外面(框只到 700)
	await _step(2)
	player.start_attack(_smash_def())
	var cracked := await _until(func() -> bool: return _left_is(crate, 1), 12)
	var at_hit := player.hitstop
	await _step(40)   # 动作 0.6 秒(36 帧)早播完了: 要是顿了 0.3 秒的帧, 这会儿还在出招
	_check(cracked and at_hit == 0.0 and player.state != Entity.State.ATTACK and _left_is(crate, 1) and _left_is(beyond, 2)
		and battle.breakables.has(crate) and battle.obstacles.has(crate) and hit_by == [player] and smashed.is_empty(),
		"BREAKABLE: one swing counts as one hit - a crate that takes 2 is only cracked and still blocks; a box that stays out for several frames does not hit it twice, and the player does not freeze for it; one on the same lane but beyond the box is not touched")
	_check(landed[0] == 0 and battle.hits_dealt == 0 and battle.misses_dealt == misses0 and battle.lane_miss_count == 0,
		"BREAKABLE: hitting it is not a hit on a fighter - no hit_landed, nothing in the hit / miss statistics, and 0% accuracy does not matter")

	# ---- 再挨一下就碎了: 当场不挡路、从两份登记表里注销、发信号、放一滩碎片、到帧末释放; 人物能从它站的地方走过去
	player.start_attack(_smash_def())
	var broke := await _until(func() -> bool: return smashed.size() == 1, 12)
	_check(broke and smashed == [{"left": 0, "obstacle": false, "listed": false, "queued": true, "by_player": true}] and hit_by == [player, player] and landed[0] == 0,
		"BREAKABLE: the hit that uses up its last point breaks it - it is taken off both lists first, then announced with the player as the attacker")
	_check(not is_instance_valid(crate) and battle.breakables == [beyond] and battle.obstacles == [beyond] and _debris_count(fx) == 1
		and battle.first_obstacle(Rect2(foot - Vector2(20.0, 13.0), Vector2(40.0, 26.0))) == null,
		"BREAKABLE: ...the node is gone by the end of the frame, nothing of it stays in the lists, its old footprint no longer blocks, and a debris burst sits on the FX layer")
	var faded := await _until(func() -> bool: return _debris_count(fx) == 0, 60)
	_check(faded, "BREAKABLE: the debris fades out on its own")
	Input.action_press("move_right")
	await _step(70)
	Input.action_release("move_right")
	_check(player.global_position.x > foot.x + 20.0 + 12.0, "BREAKABLE: ...and the player now walks straight through where it stood (%.0f)" % player.global_position.x)

	# ---- 同格才打得中(分格照旧): 判定框碰到了受击框、但人物在另一格 -> 从它身上穿过去。
	# 它的格按占地区域的中心算: 一个跨在格线上的木箱(上沿在第 2 格、中心在第 3 格)算第 3 格的
	crate = _spawn_breakable(main, "crate", Vector2(540.0, lane))
	var straddle := _spawn_breakable(main, "crate", Vector2(640.0, lane + 27.0))
	var other := lane + 40.0
	player.global_position = _at(main, Vector2(400.0, other))
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(2)
	var hits0 := hit_by.size()
	player.start_attack(_smash_def())
	await _step(45)
	_check(arena.lane_of(lane) != arena.lane_of(other) and arena.lane_of(straddle.global_position.y) == arena.lane_of(lane)
		and arena.lane_of(straddle.foot().y) == arena.lane_of(other) and _left_is(crate, 2) and _left_is(straddle, 1) and hit_by.size() == hits0 + 1,
		"BREAKABLE: a box that overlaps it but comes from the next lane passes through - lanes count for breakables as for fighters; one straddling the lane line (top edge in lane 2, centre in lane 3) belongs to the lane of its footprint's centre and takes the hit from there")
	player.global_position = _at(main, Vector2(400.0, lane))
	player.velocity = Vector2.ZERO
	await _step(2)
	player.start_attack(_smash_def())
	var same := await _until(func() -> bool: return _left_is(crate, 1), 12)
	await _step(40)
	_check(same and _left_is(straddle, 1) and hit_by.size() == hits0 + 2,
		"BREAKABLE: ...the same swing from the crate's own lane cracks that one and leaves the straddling one alone")
	await _idle_field(main, player)   # 这一下的判定框还在场上(活 3 帧), 等它没
	await _clear_breakables(main)

	# ---- 怪物的招打不碎它: 近身判定 / 飞行物 / 持续区域都从它身上穿过去(只有人物这一边的打得碎)。
	# 人物挪到下面一格的角落里: 不然怪的这些招会先打中他
	player.global_position = _at(main, Vector2(300.0, lane + 144.0))
	player.velocity = Vector2.ZERO
	crate = _spawn_breakable(main, "crate", Vector2(540.0, lane))
	hits0 = hit_by.size()
	var slime := _spawn_monster(main, "slime", Vector2(640.0, lane))
	slime.facing = -1
	slime.start_attack(_smash_def())
	await _step(45)
	_check(_left_is(crate, 2) and hit_by.size() == hits0, "BREAKABLE: a monster's melee swing goes right through it")
	await _clear_field(main)
	var spore := _spawn_monster(main, "spore_slime", Vector2(700.0, lane))
	spore.facing = -1
	spore.start_attack(spore.skills[0])
	var flown := await _until(func() -> bool: return battle.hazards.size() == 1 and battle.hazards[0] is Projectile, 30)
	await _step(35)   # 飞了约 0.6 秒 / 226 像素: 早从它(524 ~ 556)身上穿过去了
	var shot: Projectile = battle.hazards[0] if not battle.hazards.is_empty() and battle.hazards[0] is Projectile else null
	_check(flown and shot != null and is_instance_valid(shot) and shot.global_position.x < foot.x - 20.0 and _left_is(crate, 2) and hit_by.size() == hits0,
		"BREAKABLE: a monster's shot passes a crate standing right in its path without touching it - and is not stopped by it")
	await _clear_field(main)
	var burster := _spawn_monster(main, "spore_slime", Vector2(560.0, lane + 10.0))
	burster.start_attack(burster.skills[1])
	await _step(50)   # 开出来那一下 + 0.6 秒的那一下, 椭圆正罩着它
	_check(not battle.hazards.is_empty() and _left_is(crate, 2) and hit_by.size() == hits0, "BREAKABLE: a monster's field ticking right on top of it leaves it alone")
	await _clear_field(main)

	# ---- 召唤物是人物这一边的: 它出手照样打得碎
	var seg := SkillDB.attack(SkillDB.skill("phantom_double"), 1)
	player._release(seg)
	var called := player.summons_of("phantom_double")
	var clone: Summon = called[0] if not called.is_empty() else null
	hits0 = hit_by.size()
	var clone_ok := clone != null and clone.team == Entity.Team.PLAYER
	if clone != null:
		clone.ai_enabled = false
		clone.global_position = _at(main, Vector2(450.0, lane))
		clone.facing = 1
		clone.start_attack(clone.attack)
	var by_clone := await _until(func() -> bool: return _left_is(crate, 1), 20)
	_check(clone_ok and by_clone and hit_by.size() == hits0 + 1 and hit_by[hit_by.size() - 1] == clone,
		"BREAKABLE: a summon is on the player's side - its own swing cracks the crate")
	await _clear_field(main)
	await _clear_breakables(main)

	# ---- 多段的技能: 每一段各算一下; 一下扫到两个也各算各的
	player.global_position = _at(main, Vector2(400.0, lane))
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(2)
	crate = _spawn_breakable(main, "crate", Vector2(540.0, lane))
	var rock := _spawn_breakable(main, "boulder", Vector2(640.0, lane))
	hits0 = hit_by.size()
	var smashed0 := smashed.size()
	player.start_attack(_smash_def(0.05, 0.1, [[0.2, 0.25], [0.4, 0.45]]))
	await _step(14)   # 第一段(0.05 秒)和第二段(0.2 秒)都放过了
	_check(_left_is(rock, 1) and smashed.size() == smashed0 + 1 and hit_by.size() == hits0 + 4,
		"BREAKABLE: a 3-segment swing hits everything in reach once per segment: after two segments the crate (2) is gone and the boulder (3) has one point left")
	await _step(12)   # 第三段(0.4 秒)
	_check(not is_instance_valid(rock) and smashed.size() == smashed0 + 2 and hit_by.size() == hits0 + 5 and hit_by.slice(hits0).all(func(a: Entity) -> bool: return a == player),
		"BREAKABLE: ...and the third segment finishes the boulder - five hits in all, one per box, nothing once they are gone")
	await _idle_field(main, player)   # 第三段的判定框还能活一两帧: 等它没, 不然它会打到下一块新摆的

	# ---- 人物放的飞行物: 不穿透的打中它就没(它后面的怪挨不着); 穿透的穿过去、一路每个各算一下
	player.accuracy = acc0
	crate = _spawn_breakable(main, "crate", Vector2(560.0, lane))
	var target := _spawn_monster(main, "slime", Vector2(700.0, lane))
	target.max_hp = 5000
	target.hp = 5000
	var blade: AttackDef = SkillDB.attack(SkillDB.skill("flying_blade"), 1)
	var dmg := _damage(player, target, blade)
	var stuck: AttackDef = blade.duplicate()
	stuck.pierce = false
	hits0 = hit_by.size()
	Projectile.launch(world, arena, player, stuck)
	var stopped := await _until(func() -> bool: return battle.hazards.is_empty(), 90)
	_check(stopped and _left_is(crate, 1) and target.hp == 5000 and hit_by.size() == hits0 + 1,
		"BREAKABLE: the player's non-piercing shot is used up on the crate it reaches - it never gets to the monster behind it")
	hits0 = hit_by.size()
	Projectile.launch(world, arena, player, blade)
	await _step(40)
	_check(not is_instance_valid(crate) and target.hp == 5000 - dmg and hit_by.size() == hits0 + 1 and landed[0] == 1,
		"BREAKABLE: a piercing blade goes through the crate (breaking it with its last point) and on into the monster behind - one hit each, and only the monster's counts as a hit")
	await _clear_field(main)   # 被打飞到 716 的那只还在判定框(到 700)的边上看得到: 先清场

	# ---- 一个判定框先碰可破坏物、再碰人(BattleSpace._resolve 里可破坏物排在实体前面)。要在同一帧里两样都够着才看得出来:
	#      放一个不会飞的不穿透飞行物(速度 0, 停在放出来的地方), 受击框和怪的包围盒从第一帧起就都在它的判定框里——平局。
	#      木箱先挨: 这一下被它用掉, 怪一下都不挨。近身的判定框没有"打中就没了"这一说: 同一下里两样都打
	await _idle_field(main, player)
	await _clear_breakables(main)
	var still: AttackDef = blade.duplicate()
	still.pierce = false
	still.shot_speed = 0.0
	Projectile.launch(world, arena, player, still)
	var shot_box: Rect2 = battle.hazards[battle.hazards.size() - 1].hitboxes[0].world_rect()
	# 木箱立在判定框的右沿上(受击框压着判定框最后 20 像素), 怪紧挨在它右边(包围盒的左沿比受击框的左沿靠右 4 像素)
	crate = _spawn_breakable(main, "crate", Vector2(shot_box.end.x, lane))
	var crowd := _spawn_monster(main, "slime", Vector2(crate.hurt_box().position.x + 4.0 + 14.0, lane))
	crowd.max_hp = 5000
	crowd.hp = 5000
	crowd.global_position.x += (crate.hurt_box().position.x + 4.0) - crowd.bounds.position.x
	crowd.velocity = Vector2.ZERO
	hits0 = hit_by.size()
	var landed0: int = landed[0]
	var crate_box: Rect2 = crate.hurt_box()
	var crowd_box: Rect2 = crowd.bounds
	var tie := await _until(func() -> bool: return battle.hazards.is_empty(), 12)
	await _step(2)
	_check(tie and _left_is(crate, 1) and crowd.hp == 5000 and hit_by.size() == hits0 + 1 and landed[0] == landed0,
		"BREAKABLE: a box meets breakables before it meets fighters - a non-piercing shot whose box holds a crate and a monster crowding it at once is spent on the crate, and the monster takes nothing"
			+ "  [tie %s, crate %d, hp %s, hits +%d, landed %d -> %d, box %s, crate box %s, crowd box %s]" % [str(tie), _left_int(crate), str(crowd.hp), hit_by.size() - hits0,
			landed0, landed[0], str(shot_box), str(crate_box), str(crowd_box)])
	hits0 = hit_by.size()
	var smashed0b := smashed.size()
	player.global_position = _at(main, Vector2(400.0, lane))
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(2)
	player.start_attack(_smash_def())
	var both := await _until(func() -> bool: return smashed.size() == smashed0b + 1 and landed[0] == landed0 + 1, 12)
	_check(both and _is_smashed(crate) and crowd.hp < 5000 and hit_by.size() == hits0 + 1,
		"BREAKABLE: ...a strike is never spent - the same swing breaks the crate and lands on the monster crowding it")
	await _clear_field(main)

	# ---- 持续区域: 每个节拍各算一下, 不看格; 脚在椭圆里的才算
	player.global_position = _at(main, Vector2(400.0, lane))
	player.velocity = Vector2.ZERO
	player.facing = 1
	crate = _spawn_breakable(main, "boulder", Vector2(520.0, lane - 20.0))   # 离人物 20 像素, 可能在另一格里: 区域不看格
	var far := _spawn_breakable(main, "boulder", Vector2(520.0, lane + 130.0))   # 同一列, 但在椭圆外面
	hits0 = hit_by.size()
	Field.open(arena, player, SkillDB.attack(SkillDB.skill("searing_ground"), 1))   # 中心在人物前面 120: (520, lane), 横向 100 / 纵深 40
	var ticked := await _until(func() -> bool: return hit_by.size() >= hits0 + 3, 80)
	_check(ticked and hit_by.size() == hits0 + 3 and _is_smashed(crate) and _left_is(far, 3),
		"BREAKABLE: a field ticks a boulder inside its ellipse once per beat until it breaks (3 beats), whatever lane it is in; one 130 px deeper is outside and never touched")
	await _clear_field(main)
	await _clear_breakables(main)

	# ---- 碎了掉东西: 按自己的掉落表掷(和怪物共用那一套), 吃等级和难度的倍率; 算怪物掉的, 捡起来记进这一趟
	var run := _game(main).run
	_sweep_ground(world)   # 前面几块碎的木箱 / 石头按真正的掉落表掉了东西: 先清场, 下面只数这一块的
	await _step(2)
	DropDB._reset()
	DropDB._parse({"gear": {"chance": 1.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]}, "monsters": [
		{"id": "t_box", "gear_chance": 0.0, "drops": [{"item": "slime_jelly", "chance": 0.5}], "gold": {"chance": 1.0, "amount": [10, 10], "per_level": 2}},
		{"id": "t_gear", "gear_chance": 1.0, "drops": []}]})
	DropDB._loaded = true
	BreakableDB._reset()
	BreakableDB._parse({"breakables": [{"id": "t_box", "shape": "crate", "hits": 1, "drop_table": "t_box"},
		{"id": "t_gear", "shape": "crate", "hits": 1, "drop_table": "t_gear"}]})
	BreakableDB._loaded = true
	var hard := GameData.DifficultyDef.new()
	hard.gold = 2.0
	hard.drops = 4.0
	# 箱子离人物 240 像素起: 掉下来的金币落在人物脚边(PICKUP_RANGE)会被走过去自动捡走, 下面要先数地上有几堆
	for i in 6:
		_spawn_breakable(main, "t_box", Vector2(640.0 + 44.0 * float(i), lane), 1)                      # 1 级、没有难度
		_spawn_breakable(main, "t_box", Vector2(640.0 + 44.0 * float(i), lane + 80.0), 5, hard)   # 5 级、金币 x2 掉落率 x4
	# 3 级、必掉装备的三个箱子摆在更深的一格(下面两招都在第 2 / 第 6 格, 够不着它): 最后直接打碎, 看掉出来的装备是哪一档
	for i in 3:
		_spawn_breakable(main, "t_gear", Vector2(700.0 + 50.0 * float(i), lane + 64.0), 3)
	var items0 := _ground(world).size()
	var piles0 := _piles(world).size()
	var gold0 := run.gold
	var loot0 := run.loot_count("slime_jelly")
	seed(2901)   # 掷掉落用的是全局随机数: 固定下来(下面"每个都掉"靠的是倍率把 50% 顶到 100%, 不是运气)
	player.start_attack(_smash_def(0.05, 0.1, [], 600.0))
	var gone := await _until(func() -> bool: return battle.breakables.size() == 9, 12)   # 第一排的 6 个都没了: 剩第二排的 6 个 + 更深一格里的 3 个装备箱
	var settled := await _until(func() -> bool: return _all_settled(world), 60)
	var jelly := 0
	var dropped_ok := true
	for g in _ground(world):
		dropped_ok = dropped_ok and g.dropped and g.stack.def.id == "slime_jelly" and g.stack.count == 1
		jelly += 1
	var tens := true
	for p in _piles(world):
		tens = tens and p.amount == 10
	_check(gone and settled and _piles(world).size() == piles0 + 6 and tens and dropped_ok and jelly <= 6,
		"BREAKABLE: six 1st-level boxes with no difficulty break into six piles of 10 gold and up to six jellies (a 50%% roll each) - all of it marked as dropped loot (%d jellies)"
			% jelly + "  [gone %s settled %s piles %d -> %d tens %s items_ok %s]" % [str(gone), str(settled), piles0, _piles(world).size(), str(tens), str(dropped_ok)])
	# 捡东西: 地上还有就捡第一个(捡掉的节点到帧末就释放了, 不能拿着一份旧列表挨个走)。金币走过去自动捡, 物品站在旁边按 X
	var tries := 0
	while not _piles(world).is_empty() and tries < 30:
		player.global_position = _piles(world)[0].landing_point()
		player.velocity = Vector2.ZERO
		await _step(2)
		tries += 1
	tries = 0
	while not _ground(world).is_empty() and tries < 30:
		player.global_position = _ground(world)[0].landing_point() + Vector2(-30.0, 0.0)
		player.velocity = Vector2.ZERO
		await _step(2)
		await _press("pick_up")
		tries += 1
	await _step(2)
	_check(run.gold == gold0 + 60 and run.loot_count("slime_jelly") == loot0 + jelly and _piles(world).is_empty() and _ground(world).is_empty(),
		"BREAKABLE: picking it up goes to the run's log like any loot - the gold by walking over it, the items with X")
	await _idle_field(main, player)   # 捡东西用不了 36 帧: 上一下的动作可能还没播完(攻击状态里 start_attack 不放行)
	player.global_position = _at(main, Vector2(400.0, lane + 80.0))
	player.velocity = Vector2.ZERO
	await _step(2)
	player.start_attack(_smash_def(0.05, 0.1, [], 600.0))
	var gone2 := await _until(func() -> bool: return battle.breakables.size() == 3, 12)   # 第二排也没了, 只剩 3 个装备箱
	var settled2 := await _until(func() -> bool: return _all_settled(world), 60)
	var six := true
	for p in _piles(world):
		six = six and p.amount == 36   # (10 + 2 x 4) x 难度的 2
	_check(gone2 and settled2 and _piles(world).size() == 6 and six and _ground(world).size() == 6,
		"BREAKABLE: the same boxes at the 5th level under a 2x gold / 4x drop-rate difficulty give 36 gold each, and every one of the six drops its jelly")
	# 碎了掉的装备按房间的等级掷: 3 级的箱子里只会出 1 级那一档的装备(窗口是 +-2; 按别的等级掷就换了一档)
	var tier1 := true
	var gear_n := 0
	for b in battle.breakables.duplicate():   # 碎一个就从登记表里去掉一个: 拿一份副本挨个走
		b.take_hit(player)
	await _step(40)
	for g in _ground(world):
		if g.stack.def.type == ItemDef.Type.EQUIPMENT:
			gear_n += 1
			tier1 = tier1 and g.stack.def.level == 1
	_check(gear_n == 3 and tier1 and battle.breakables.is_empty(), "BREAKABLE: gear out of a box is rolled for the room's level - a 3rd-level box gives the 1st-level tier and nothing else (%d pieces)" % gear_n)
	for pile in _piles(world):
		pile.take(pile.amount)
	for g in _ground(world):
		g.take(g.stack.count)
	await _step(2)
	# 先把掉落表换回真正的, 再重读可破坏物表(它校验掉落表)
	DropDB._reset()
	DropDB.ensure_loaded()
	BreakableDB._reset()
	BreakableDB.ensure_loaded()

	# ---- 不挡路的那种: 不是地形, 人物从它身上走过去; 照样打得碎; 没写掉落表的什么都不掉
	await _idle_field(main, player)   # 等上一招的判定框没了再摆
	player.global_position = _at(main, Vector2(480.0, lane))
	player.velocity = Vector2.ZERO
	await _step(2)
	var pile := _spawn_breakable(main, "bone_pile", Vector2(540.0, lane))
	await _step(1)
	_check(battle.breakables.has(pile) and not battle.obstacles.has(pile), "BREAKABLE: a kind marked blocking: false is a breakable but not terrain")
	Input.action_press("move_right")
	await _step(40)
	Input.action_release("move_right")
	_check(player.global_position.x > 540.0 + 30.0, "BREAKABLE: ...so the player walks right over where it lies (%.0f)" % player.global_position.x)
	var left_behind := _ground(world).size() + _piles(world).size()
	pile.take_hit(player)
	await _step(2)
	_check(not is_instance_valid(pile) and _ground(world).size() + _piles(world).size() == left_behind,
		"BREAKABLE: ...it breaks like the rest, and a kind with no drop table leaves nothing behind")
	_check(DropDB.errors.is_empty() and BreakableDB.errors.is_empty() and BreakableDB.ids() == ["barrel", "pot", "crate", "boulder", "bone_pile"],
		"BREAKABLE: the real drop tables and the real breakable table load again after the test ones")
	await _drop(main)

	# ---- 房间里怎么摆: 地牢的配置说种类和数量; 和障碍一样让开门口 / 堆 / 障碍, 怪不刷在它里面; 起点 / 奇遇房没有;
	#      用另一条随机数流(摆不摆它, 怪和障碍的位置一样); 没清空的房间再进来是重建的, 清空过的再进来是空的
	main = await _spawn()
	player = _player(main)
	battle = main.get_node("Battle")
	var full := _breakable_dungeon("full", [{"id": "barrel"}, {"id": "pot", "weight": 3.0}, {"id": "bone_pile"}], Vector2i(1, 2), 3)
	var tough := GameData.DifficultyDef.new()
	var layout := DungeonLayout.from_rooms([
		RoomDef.new(START, Vector2i.ONE, RoomDef.Kind.START), RoomDef.new(Vector2i(-1, 0)), RoomDef.new(Vector2i(1, 0)),
		RoomDef.new(Vector2i(0, 1), Vector2i.ONE, RoomDef.Kind.EVENT), RoomDef.new(BOSS, Vector2i.ONE, RoomDef.Kind.BOSS),
	], START, BOSS)
	await _game(main).enter_dungeon(full, layout, tough)
	await _step(2)
	var d := _dungeon(main)
	var placed_ok := d.room.breakables.is_empty()
	var listed_ok := true
	var why := ""
	for c: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), BOSS, Vector2i(0, 1)]:
		d.jump_to(c)
		_pacify(main)
		var r := d.room
		# 怪站在哪儿看刚刷出来的那一刻(还没走物理帧): 贴着侧墙刷的怪第一帧会被自己的画面包围盒推离墙(Entity._clamp_x, 旧规矩, 对障碍也一样),
		# 推完可能正好站在一个不挡路的摆设上
		var spawned_ok := _content_is_valid(r)
		await _step(2)
		var room_ok := spawned_ok and r.breakables.size() >= 1 and r.breakables.size() <= 2 * r.units() and _obstacles_are_polite(r) and not _obstacles_overlap(r)
		why += "[%s: %d units, %d breakables, polite %s, spawned %s] " % [str(c), r.units(), r.breakables.size(), str(_obstacles_are_polite(r)), str(spawned_ok)]
		for b in r.breakables:
			room_ok = room_ok and (b.def.id == "barrel" or b.def.id == "pot" or b.def.id == "bone_pile") and b.get_parent() == r.world
			room_ok = room_ok and b.arena == r.arena and b.level == 3 and b.difficulty == tough
			listed_ok = listed_ok and battle.breakables.has(b) and battle.obstacles.has(b) == b.def.blocking
		if c == Vector2i(0, 1):
			room_ok = r.breakables.is_empty()   # 奇遇房什么都不摆
		placed_ok = placed_ok and room_ok
		var here := _all_alive(battle.breakables) and battle.breakables.all(func(b: Breakable) -> bool: return b.get_parent() == d.room.world)
		here = here and battle.obstacles.all(func(o: Obstacle) -> bool: return o.get_parent() == d.room.world)
		listed_ok = listed_ok and here
	_check(placed_ok and listed_ok,
		"BREAKABLE: rooms place 1 ~ 2 of the dungeon's kinds, carrying the room's level and difficulty; as polite as obstacles (clear of doors, packs, each other and the other obstacles, no monster inside); the start room and the event room place none; blocking kinds are terrain, the rest are not; the lists hold only the current room's  %s" % why)

	# 同一个房间: 打碎全部、出去再回来 -> 重建得和原来一模一样(打碎的也回来了, 怪也是, 房间没清空);
	# 换成没配可破坏物的地牢定义、同一个布局 -> 怪和障碍还在原来的位置(它们用的是另一条随机数流)
	var side := Vector2i(-1, 0)
	d.jump_to(side)
	_pacify(main)
	await _step(2)
	var before: Array = _furniture_of(d.room)
	var count0 := d.room.breakables.size()
	for b in d.room.breakables:
		b.take_hit(player)
	d.jump_to(Vector2i(1, 0))
	_pacify(main)
	await _step(2)
	d.jump_to(side)
	_pacify(main)
	await _step(2)
	var again := count0 > 0 and d.room.breakables.size() == count0 and _furniture_of(d.room) == before
	d.def = _make_dungeon("plain", "Plain", 1)
	d.build(layout)
	await _step(2)
	d.jump_to(side)
	_pacify(main)
	await _step(2)
	_check(again and d.room.breakables.is_empty() and _furniture_of(d.room) == before,
		"BREAKABLE: leaving a room that is not cleared and coming back rebuilds it whole - breakables back, monsters and obstacles where they were; and without breakables in the dungeon's def they all sit exactly there too")

	# 清空过的房间再进来是空的: 障碍和可破坏物都不重建
	d.def = full
	d.build(layout)
	await _step(2)
	d.jump_to(side)
	_pacify(main)
	await _step(2)
	var had := d.room.breakables.size()
	_kill_all(main)
	await _step(5)
	d.jump_to(Vector2i(1, 0))
	_pacify(main)
	await _step(2)
	d.jump_to(side)
	await _step(2)
	_check(had > 0 and d.cleared.has(side) and d.room.breakables.is_empty() and _obstacles_in(d.room).is_empty(),
		"BREAKABLE: a room that was cleared comes back empty - obstacles and breakables alike")

	# 摆放考得刁一点: 怪多、可破坏物也多(每个单元 8 个)的房间换 8 个内容种子重建——一个单元的房间和 3 x 2 的大房间(怪按单元分堆)各一个——
	# 每次刷出来的怪(刚刷出来、还没走物理帧)都不压着可破坏物, 障碍(算上可破坏物)都不压门口的留空和怪物的堆, 两两不互相压
	var busy := _breakable_dungeon("busy", [{"id": "barrel"}, {"id": "crate"}, {"id": "bone_pile"}], Vector2i(8, 8))
	busy.monsters = [_allow("slime")]
	busy.monster_budget = 600
	var roomy := _breakable_dungeon("roomy", [{"id": "barrel"}, {"id": "crate"}, {"id": "bone_pile"}], Vector2i(8, 8))
	roomy.monsters = [_allow("slime")]
	roomy.monster_budget = 50
	var wide := DungeonLayout.from_rooms([
		RoomDef.new(START, Vector2i.ONE, RoomDef.Kind.START), RoomDef.new(Vector2i(1, 0), Vector2i(3, 2), RoomDef.Kind.NORMAL),
		RoomDef.new(side, Vector2i.ONE), RoomDef.new(BOSS, Vector2i.ONE, RoomDef.Kind.BOSS),
	], START, BOSS)
	var inside := ""
	var rude := ""
	var crowds := ""
	for k in 8:
		for which in 2:
			var cell := side if which == 0 else Vector2i(1, 0)
			if which == 0:
				wide.rng_seed = k + 1
				d.def = busy
				d.build(wide)   # 从起点房重新开始: 下一次跳进去的房间按当时的定义重建
			else:
				d.def = roomy
			d.jump_to(cell)
			var r: Room = d.room
			crowds += "%d/%d " % [r.breakables.size(), r.monsters.size()]
			if not _obstacles_are_polite(r) or _obstacles_overlap(r):
				rude += "[seed %d, %s] " % [k + 1, str(cell)]
			for m in r.monsters:
				if not is_instance_valid(m):
					continue
				var area := Rect2(m.global_position - m.footprint * 0.5, m.footprint).grow(8.0)
				for b in r.breakables:
					if area.intersects(b.footprint()):
						inside += "[seed %d: %s stands in %s] " % [k + 1, m.def.id, b.def.id]
	_check(inside == "", "BREAKABLE: monsters are never spawned inside a breakable (crowded rooms, 1-unit and 3 x 2, rebuilt from 8 seeds; breakables/monsters each time: %s)  %s" % [crowds, inside])
	_check(rude == "", "BREAKABLE: ...and wherever they land, nothing sits in a door's keep-out or on a pack, and no two obstacles (breakables included) overlap - 8 seeds of two crowded rooms  %s" % rude)
	await _drop(main)

# ---------------------------------------------------------------- 技能配置
## data/skills.json 能读出来, 而且每一项都写得对(技能树连通、前置在旁边的格子里、数值按等级在涨);
## 按等级拼出来的攻击数据 / 增益 / 提示框里的数值行是对的; 写错的地方 SkillDB 会报出来
func _test_skills_config() -> void:
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty(), "SKILL CONFIG: skills.json loads without errors  %s" % str(SkillDB.errors))
	var ids := SkillDB.ids()
	_check(ids.size() >= 12, "SKILL CONFIG: the database holds the configured skills (%d)" % ids.size())
	var same := true
	var fields_ok := true
	var growth_ok := true
	var types_used := {}
	var cells := {}
	for id in ids:
		var def := SkillDB.skill(id)
		same = same and SkillDB.skill(def.id) == def
		fields_ok = fields_ok and def.display_name != "" and def.desc != "" and load(def.icon) is Texture2D
		fields_ok = fields_ok and def.max_rank >= 1 and def.req_level >= 1 and def.sp_cost(1) > 0
		for key in def.stats:
			fields_ok = fields_ok and ItemDB.STAT_INFO.has(key)
		match def.type:
			SkillDef.Type.ATTACK:
				fields_ok = fields_ok and not def.hits.is_empty() and def.mp.at(1) > 0.0 and def.cooldown > 0.0
				# 最后一段不比第一段轻; 伤害按等级在涨(召唤物那一段拿自己的攻击打, 没有伤害, 不算在内; 只召怪的技能也没有)
				var strikes: Array = def.hits.filter(func(h: Dictionary) -> bool: return h["kind"] != AttackDef.Kind.SUMMON)
				if strikes.is_empty():
					fields_ok = fields_ok and def.hits.size() == 1 and def.hits[0]["kind"] == AttackDef.Kind.SUMMON
				else:
					var first: SkillDef.Scaled = strikes[0]["damage"]
					var last: SkillDef.Scaled = strikes[strikes.size() - 1]["damage"]
					growth_ok = growth_ok and last.at(1) >= first.at(1) and last.at(def.max_rank) > last.at(1)
			SkillDef.Type.BUFF:
				fields_ok = fields_ok and (not def.stats.is_empty() or def.heals)
			SkillDef.Type.PASSIVE:
				fields_ok = fields_ok and not def.stats.is_empty() and not def.heals
		types_used[def.type] = true
		cells[def.pos] = true
	_check(same, "SKILL CONFIG: skill ids are unique (an id always returns the same skill)")
	_check(fields_ok, "SKILL CONFIG: every skill has a name, a description, a loadable icon and the fields its type needs")
	_check(growth_ok, "SKILL CONFIG: attack skills hit harder with every rank")
	_check(types_used.size() == 4, "SKILL CONFIG: there are attack, buff, passive and force skills")
	_check(cells.size() == ids.size(), "SKILL CONFIG: every skill has a cell of its own in the tree")
	var size := SkillDB.tree_size()
	_check(size.x <= SkillDB.TREE_COLS and size.y <= SkillDB.TREE_ROWS, "SKILL CONFIG: the tree fits the skill window (%d x %d)" % [size.x, size.y])
	# 前置: 都在相邻的格子里(连线才看得清), 等级要求不比后面的技能高
	var links_ok := true
	for def in SkillDB.skills():
		for r in def.requires:
			var other := SkillDB.skill(str(r["id"]))
			var step := other.pos - def.pos
			links_ok = links_ok and absi(step.x) <= 1 and absi(step.y) <= 1 and other.req_level <= def.req_level
	_check(links_ok, "SKILL CONFIG: every prerequisite sits in a neighbouring cell and needs no higher level than the skill itself")
	_check(SkillDB.start_sp() >= SkillDB.skill("rising_slash").sp_cost(1) + SkillDB.skill("war_cry").sp_cost(1), "SKILL CONFIG: the starting SP buys one attack skill and one buff at rank 1")
	# 魔法技能: 百分比按魔法攻击力算
	var wave := SkillDB.skill("wave_slash")
	_check(wave.magic and not SkillDB.skill("rising_slash").magic and SkillDB.attack(wave, 2).magic and not SkillDB.attack(SkillDB.skill("rising_slash"), 2).magic,
		"SKILL CONFIG: a skill with \"magic\": true is flagged as magic damage on every hit; the others stay physical")

	# 按等级拼出来的数据
	var triple := SkillDB.skill("triple_slash")
	var a := SkillDB.attack(triple, 4, 1.5)
	_check(a.damage == 24 and a.segments.size() == 2 and a.segments[0].damage == 24 and a.segments[1].damage == 38, "SKILL CONFIG: attack() scales every hit with the rank and the damage bonus (rank 4 x 1.5: 24, 24, 38)")
	_check(is_equal_approx(a.active_to, 0.16) and is_equal_approx(a.segments[0].active_from, 0.2) and is_equal_approx(a.segments[1].active_to, 0.48) and is_equal_approx(a.duration, 0.5)
		and is_equal_approx(a.lunge, 140.0) and a.skill == "triple_slash" and a.segments[1].skill == "triple_slash", "SKILL CONFIG: the attack carries the hit windows, the cast's timing, the lunge and the skill id")
	_check(SkillDB.sp_spent(triple, 3) == 75 and SkillDB.sp_spent(SkillDB.skill("frenzy"), 3) == 105, "SKILL CONFIG: SP spent adds up rank by rank (30 + 35 + 40 = 105)")
	var cry := SkillDB.buff(SkillDB.skill("war_cry"), 2)
	_check(cry["time"] == 11.0 and cry["stats"] == {"atk": 20.0} and cry["heal"] == 0.0, "SKILL CONFIG: buff() gives the duration and the stat bonuses of a rank")
	var wind := SkillDB.buff(SkillDB.skill("second_wind"), 3)
	_check(wind["time"] == 0.0 and wind["heal"] == 36.0 and (wind["stats"] as Dictionary).is_empty(), "SKILL CONFIG: a heal-only buff has no duration and no stat bonuses")
	_check(SkillDB.passive_stats(SkillDB.skill("iron_body"), 4) == {"hp": 17.0, "def": 5.0}, "SKILL CONFIG: passive_stats() gives a passive's bonuses at a rank")
	_check(SkillDB.value_lines(SkillDB.skill("rising_slash"), 3) == [{"label": "Damage", "text": "38%  (43%)"}], "SKILL CONFIG: value lines show the current rank and the next one")
	_check(SkillDB.value_lines(SkillDB.skill("rising_slash"), 0)[0]["text"] == "28%  (33%)" and SkillDB.value_lines(SkillDB.skill("rising_slash"), 10)[0]["text"] == "73%",
		"SKILL CONFIG: an unlearned skill shows ranks 1 and 2, a maxed one only its value")
	_check(SkillDB.value_lines(SkillDB.skill("frenzy"), 1).size() == 4, "SKILL CONFIG: a buff lists its duration and every stat it changes")
	var keys_ok := true
	for i in SkillBook.SLOT_COUNT:
		keys_ok = keys_ok and InputMap.has_action("skill_%d" % (i + 1)) and SkillDB.slot_key(i) != ""
	for i in SkillBook.SLOT_COUNT - 1:
		keys_ok = keys_ok and SkillDB.slot_key(i) != SkillDB.slot_key(i + 1)
	_check(keys_ok, "SKILL CONFIG: every bar slot has a key of its own, read from the input map (%s)" % SkillDB.slot_key(0))

	# 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	SkillDB._reset()
	SkillDB._parse({
		"sp": {"start": -5, "bonus": 1},
		"commands": {"window": 0, "extra": true},
		"basic": {
			"hold": 0.5,
			"combo_hold": -1,
			"ground": [
				{"anim": "moonwalk", "from": 0.3, "to": 0.2, "box": [1, 2, 0, 10], "damage": -5, "knockback": "far", "cancel_from": 0.1},
				"not a dict",
				{"from": 0.5, "to": 0.6},
				{"duration": 0, "cancel_from": -3},
				{},
			],
			"air": "nope",
		},
		"skills": [
			{"id": "ok_slash", "name": "OK Slash", "type": "attack", "icon": "res://icon.svg", "pos": [2, 0], "max_rank": 5, "req_sp": 10, "mp": 5, "cooldown": 2, "command": "↓→+attack",
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": [30, 5]}]},
			{"id": "ok_slash", "name": "Duplicate", "type": "passive", "icon": "res://icon.svg", "stats": {"atk": 1}},
			{"id": "", "name": "No Id", "type": "passive", "icon": "res://icon.svg", "stats": {"atk": 1}},
			{"id": "bad_type", "name": "Bad Type", "type": "spell", "icon": "res://icon.svg"},
			{"id": "no_icon", "name": "No Icon", "type": "passive", "pos": [0, 1], "stats": {"atk": 1}},
			{"id": "typo_field", "name": "Typo", "type": "passive", "icon": "res://icon.svg", "pos": [1, 1], "stats": {"atk": 1}, "colddown": 3},
			{"id": "bad_stats", "name": "Bad Stats", "type": "passive", "icon": "res://icon.svg", "pos": [2, 1], "stats": {"luck": 1}},
			{"id": "empty_stats", "name": "Empty Stats", "type": "passive", "icon": "res://icon.svg", "pos": [3, 1]},
			{"id": "bad_sp", "name": "Bad SP", "type": "passive", "icon": "res://icon.svg", "pos": [4, 1], "stats": {"atk": 1}, "max_rank": 5, "req_sp": [10, -4]},
			{"id": "bad_rank", "name": "Bad Rank", "type": "passive", "icon": "res://icon.svg", "pos": [0, 2], "stats": {"atk": 1}, "max_rank": 0, "req_level": 0},
			{"id": "bad_pos", "name": "Bad Pos", "type": "passive", "icon": "res://icon.svg", "stats": {"atk": 1}, "pos": [9, 1], "command": "↓+skill_1"},
			{"id": "no_hits", "name": "No Hits", "type": "attack", "icon": "res://icon.svg", "pos": [1, 2]},
			{"id": "bad_hits", "name": "Bad Hits", "type": "attack", "icon": "res://icon.svg", "pos": [2, 2], "mp": -3, "cooldown": -1, "command": "→↓+attack",
				"magic": "yes", "cast": {"anim": "moonwalk", "duration": 0}, "fx": {"color": "blue", "size": 0},
				"hits": [
					{"from": 0.3, "to": 0.2, "box": [0, 0, 50], "damage": [-5]},
					{"from": 0.2, "to": 0.6, "box": "nope", "damage": 10},
					{"from": 0.1, "to": 0.2, "damage": 10, "pow": 3},
					"not a dict",
				]},
			{"id": "bad_buff", "name": "Bad Buff", "type": "buff", "icon": "res://icon.svg", "pos": [3, 2], "time": 0, "command": "↑+jump"},
			{"id": "ok_heal", "name": "OK Heal", "type": "buff", "icon": "res://icon.svg", "pos": [4, 2], "heal": 20},
			{"id": "ok_cry", "name": "OK Cry", "type": "buff", "icon": "res://icon.svg", "pos": [0, 3], "time": 5, "stats": {"atk": 3}},
			{"id": "bad_req", "name": "Bad Req", "type": "passive", "icon": "res://icon.svg", "pos": [1, 3], "stats": {"atk": 1},
				"requires": [{"id": "no_such", "rank": 1}, {"id": "ok_cry", "rank": 9}, "nope"]},
			{"id": "self_req", "name": "Self Req", "type": "passive", "icon": "res://icon.svg", "pos": [2, 3], "stats": {"atk": 1}, "requires": [{"id": "self_req", "rank": 1}]},
			{"id": "loop_a", "name": "Loop A", "type": "passive", "icon": "res://icon.svg", "pos": [3, 3], "stats": {"atk": 1}, "requires": [{"id": "loop_b", "rank": 1}]},
			{"id": "loop_b", "name": "Loop B", "type": "passive", "icon": "res://icon.svg", "pos": [4, 3], "stats": {"atk": 1}, "requires": [{"id": "loop_a", "rank": 1}]},
			{"id": "upside", "name": "Upside", "type": "passive", "icon": "res://icon.svg", "stats": {"atk": 1}, "req_level": 3,
				"requires": [{"id": "ok_cry", "rank": 1, "level": 2}], "pos": [0, 0]},
			{"id": "crowded", "name": "Crowded", "type": "passive", "icon": "res://icon.svg", "stats": {"atk": 1}, "pos": [0, 0]},
			"not a dict",
		],
	})
	SkillDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := SkillDB.errors
	_check(SkillDB.ids().size() == 19 and SkillDB.has("ok_slash") and SkillDB.has("ok_heal") and not SkillDB.has("bad_type"), "SKILL VALIDATION: a broken config is reported instead of crashing (%d skills kept)" % SkillDB.ids().size())
	_check(bad.size() == 56 and str(bad).contains("重复") and str(bad).contains("colddown") and str(bad).contains("绕成了一个圈") and str(bad).contains("moonwalk")
		and str(bad).contains("\\'crowded\\': pos (0, 0) 和技能 \\'upside\\'") and str(bad).contains("增益技能要有 stats") and str(bad).contains("magic 只能是 true / false")
		and str(bad).contains("cancel_from(0.10) 不能早于 to(0.30)") and str(bad).contains("basic.air 不是一个对象") and str(bad).contains("commands 里有不认识的字段 \\'extra\\")
		and str(bad).contains("被动技能放不出来, 不能配指令"),
		"SKILL VALIDATION: all %d problems in the broken config are reported (expected 56)  %s" % [bad.size(), str(bad)])
	_check(SkillDB.skill("bad_rank").max_rank == 1 and SkillDB.skill("bad_rank").req_level == 1 and is_equal_approx(SkillDB.skill("bad_sp").req_sp.at(5), -6.0),
		"SKILL VALIDATION: a rank count below 1 falls back to 1; a cost that goes negative is reported, not quietly changed")
	# 普通攻击和指令写坏了: 段照样留着(坏值换成能用的), 没有指令的技能就是没有指令
	var junk_steps := SkillDB.basic_steps()
	_check(junk_steps.size() == 4 and is_equal_approx(junk_steps[0].active_to, 0.3) and junk_steps[0].damage == 10 and is_equal_approx(junk_steps[0].cancel_from, 0.3)
		and is_equal_approx(junk_steps[1].active_to, 0.4) and is_equal_approx(junk_steps[2].duration, 0.4) and SkillDB.basic_air() != null and SkillDB.basic_air().anim == "attack_air"
		and is_equal_approx(SkillDB.combo_hold(), 0.0) and is_equal_approx(SkillDB.command_window(), 0.3),
		"SKILL VALIDATION: broken basic attacks still produce usable steps (a closed hit window, the default damage, duration 0 -> 0.4), a bad window falls back to the default")
	_check(SkillDB.skill("ok_slash").command_dirs == PackedStringArray(["move_down", "move_right"]) and SkillDB.skill("ok_slash").command_key == "attack"
		and SkillDB.skill("bad_hits").command_dirs == PackedStringArray(["move_right", "move_down"]) and SkillDB.skill("bad_buff").command_key == "jump"
		and not SkillDB.skill("bad_pos").has_command(),
		"SKILL VALIDATION: a well-formed command is kept even on a broken skill; a passive keeps none")
	var junk_ok := true
	for id in SkillDB.ids():
		var def := SkillDB.skill(id)
		if def.type == SkillDef.Type.ATTACK and not def.hits.is_empty():
			junk_ok = junk_ok and SkillDB.attack(def, 1) != null
		elif def.type == SkillDef.Type.BUFF:
			junk_ok = junk_ok and SkillDB.buff(def, 1) != null
	_check(junk_ok and SkillDB.start_sp() == 0 and not SkillDB.skill("bad_hits").magic, "SKILL VALIDATION: broken skills still produce usable data; a broken sp block falls back to 0, a bad magic flag to false")
	# 重新读真正的配置
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and SkillDB.ids() == ids and SkillDB.basic_steps().size() == 3, "SKILL VALIDATION: the real config loads again after the broken one")

	# 指令写错了: 每一种写法各报一条, 写错的技能就没有指令; 重复的指令、被动技能上的指令也报
	var cmd_skill := func(id: String, pos: Array, command, kind := "attack") -> Dictionary:
		var raw := {"id": id, "name": id.capitalize(), "type": kind, "icon": "res://icon.svg", "pos": pos}
		if command != null:
			raw["command"] = command
		if kind == "attack":
			raw["hits"] = [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10}]
		else:
			raw["stats"] = {"atk": 1}
		return raw
	SkillDB._reset()
	SkillDB._parse({
		"basic": {"ground": [{}], "air": {}},
		"skills": [
			cmd_skill.call("c_no_plus", [0, 0], "↓attack"),
			cmd_skill.call("c_arrow", [1, 0], "x+attack"),
			cmd_skill.call("c_none", [2, 0], "+attack"),
			cmd_skill.call("c_long", [3, 0], "←↑→↓←+attack"),
			cmd_skill.call("c_key", [4, 0], "↓+kick"),
			cmd_skill.call("c_type", [0, 1], 5),
			cmd_skill.call("c_passive", [1, 1], "↓+attack", "passive"),
			cmd_skill.call("c_dup_a", [2, 1], "↓+skill_1"),
			cmd_skill.call("c_dup_b", [3, 1], "↓+skill_1"),
			cmd_skill.call("c_ok", [4, 1], "↓→+skill_2"),
			cmd_skill.call("c_same", [0, 2], "↑↑+attack"),
			cmd_skill.call("c_dash", [1, 2], "→→+attack"),
			cmd_skill.call("c_dash_left", [2, 2], "←←+attack"),
			cmd_skill.call("c_dash_jump", [3, 2], "→→+jump"),
		],
	})
	SkillDB._loaded = true
	var cmd_errors := SkillDB.errors
	var broken_ok := true
	for id in ["c_no_plus", "c_arrow", "c_none", "c_long", "c_key", "c_type", "c_passive"]:
		broken_ok = broken_ok and SkillDB.has(id) and not SkillDB.skill(id).has_command()
	_check(bad.size() == 56 and SkillDB.basic_steps().size() == 1 and SkillDB.basic_air() != null and SkillDB.basic_steps()[0].box == AttackDef.new().box,
		"SKILL VALIDATION: a basic step may leave every field out (then AttackDef's defaults apply)")
	_check(cmd_errors.size() == 10 and str(cmd_errors).contains("方向+按键") and str(cmd_errors).contains("只能是 ← ↑ → ↓") and str(cmd_errors).contains("至少要有一个方向")
		and str(cmd_errors).contains("最多 4 个") and str(cmd_errors).contains("kick") and str(cmd_errors).contains("不是一个字符串") and str(cmd_errors).contains("被动技能放不出来")
		and str(cmd_errors).contains("指令 \\'↓+skill_1\\' 和技能 \\'c_dup_a\\' 的重复了") and str(cmd_errors).count("攻击键是跑攻") == 2,
		"SKILL VALIDATION: every malformed command is reported (no +, unknown arrow, no direction, too long, unknown key, not a string), so is a duplicate, one on a passive, or a double left / right + attack (that is the dash attack) (%d)" % cmd_errors.size())
	_check(broken_ok and not SkillDB.skill("c_dash").has_command() and not SkillDB.skill("c_dash_left").has_command()
		and SkillDB.skill("c_dup_a").has_command() and SkillDB.skill("c_dup_b").command_key == "skill_1" and SkillDB.skill("c_ok").command_dirs == PackedStringArray(["move_down", "move_right"])
		and SkillDB.skill("c_same").command_dirs == PackedStringArray(["move_up", "move_up"])
		and SkillDB.skill("c_dash_jump").command_dirs == PackedStringArray(["move_right", "move_right"]) and SkillDB.skill("c_dash_jump").command_key == "jump"
		and SkillDB.command_text(SkillDB.skill("c_ok")) == "↓→ + E",
		"SKILL VALIDATION: a malformed command leaves its skill without one; well-formed ones (duplicates included, the same arrow twice, double right + jump) are kept")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and SkillDB.ids() == ids, "SKILL VALIDATION: the real config loads again after the broken commands")

# ---------------------------------------------------------------- 技能书的规则(纯数据)
## SkillBook 是纯数据: SP、学 / 退的条件、重置、技能栏、冷却, 不依赖场景
func _test_skill_book() -> void:
	var book := SkillBook.new()
	book.sp_total = 35
	_check(book.sp_left() == 35 and book.rank("rising_slash") == 0 and not book.is_learned("rising_slash") and book.hotbar.size() == SkillBook.SLOT_COUNT, "BOOK: a new book starts with its SP, nothing learned, an empty bar")
	_check(book.learn("rising_slash", 1) and book.rank("rising_slash") == 1 and book.sp_left() == 20, "BOOK: learning a rank spends its SP (35 -> 20)")
	_check(not book.learn("triple_slash", 1) and book.why_not_learn("triple_slash", 1) == "Requires Lv.5", "BOOK: a skill needs the character's level")
	_check(not book.learn("triple_slash", 5) and book.why_not_learn("triple_slash", 5) == "Requires Rising Slash Lv.3", "BOOK: ...and its prerequisites")
	_check(not book.learn("focus", 30) and book.why_not_learn("focus", 30) == "Requires Basic Mastery Lv.3", "BOOK: a passive is learned under the same rules")
	_check(book.learn("war_cry", 1) and book.sp_left() == 0, "BOOK: a buff is learned like an attack (35 -> 0)")
	_check(not book.learn("basic_mastery", 1) and book.why_not_learn("basic_mastery", 1) == "Not enough SP", "BOOK: no SP left -> no learning")
	_check(book.forget("war_cry") and book.sp_left() == 20 and not book.is_learned("war_cry"), "BOOK: forgetting the last rank refunds it")
	book.add_sp(200)
	_check(book.sp_left() == 220 and book.learn("rising_slash", 1) and book.learn("rising_slash", 1) and book.rank("rising_slash") == 3, "BOOK: add_sp raises the budget; Rising Slash goes to Lv.3")
	_check(book.learn("triple_slash", 5) and book.sp_left() == 165, "BOOK: with Rising Slash Lv.3, Triple Slash can be learned")
	# 退: 别的已学技能把它当前置时, 不能退到那个前置要求的等级以下
	_check(book.why_not_forget("rising_slash") == "Needed by Triple Slash" and not book.forget("rising_slash") and book.rank("rising_slash") == 3, "BOOK: a skill others depend on cannot be forgotten below their requirement")
	_check(book.forget("triple_slash") and not book.is_learned("triple_slash"), "BOOK: the dependent skill can be forgotten first")
	_check(book.forget("rising_slash") and book.rank("rising_slash") == 2, "BOOK: ...and then the prerequisite can come down")
	_check(book.why_not_forget("rising_slash") == "" and book.forget("rising_slash") and book.forget("rising_slash") and book.why_not_forget("rising_slash") == "Not learned" and not book.forget("rising_slash"),
		"BOOK: ranks come off one at a time down to 0; nothing to forget after that")
	# 满级
	for i in 12:
		book.learn("war_cry", 30)
	_check(book.rank("war_cry") == 10 and book.why_not_learn("war_cry", 30) == "Already at max rank" and not book.learn("war_cry", 30), "BOOK: a skill stops at its max rank")
	_check(book.sp_left() == book.sp_total - SkillDB.sp_spent(SkillDB.skill("war_cry"), 10), "BOOK: SP left = SP gained - what every learned rank cost")
	# 技能栏
	_check(book.set_slot(0, "rising_slash") and book.set_slot(2, "war_cry") and book.slot_skill(0) == "rising_slash" and book.slot_of("war_cry") == 2, "BAR: an active skill goes onto the bar")
	_check(not book.set_slot(1, "basic_mastery") and book.slot_skill(1) == "", "BAR: passives cannot go on the bar")
	_check(not book.set_slot(1, "no_such_skill") and not book.set_slot(99, "war_cry") and not book.set_slot(-1, "war_cry"), "BAR: unknown skills and slots are refused")
	_check(book.set_slot(3, "war_cry") and book.slot_of("war_cry") == 3 and book.slot_skill(2) == "", "BAR: a skill lives in one slot: putting it elsewhere moves it")
	book.set_slot(1, "rising_slash")
	_check(book.slot_skill(1) == "rising_slash" and book.slot_skill(0) == "", "BAR: putting a skill that is already on the bar moves it instead of duplicating it")
	book.swap_slots(0, 3)
	_check(book.slot_skill(0) == "war_cry" and book.slot_skill(3) == "", "BAR: swapping a filled slot with an empty one moves the skill")
	book.swap_slots(0, 0)
	_check(book.slot_skill(0) == "war_cry" and not book.set_slot(0, "war_cry") and book.set_slot(1, "") and book.slot_skill(1) == "" and book.slot_of("rising_slash") == -1, "BAR: clearing a slot, and putting the same skill back where it is changes nothing")
	# 重置: 全部退到 0 级, SP 回来, 技能栏不动
	book.set_slot(1, "rising_slash")
	var total: int = book.sp_total
	book.reset_all()
	_check(book.rank("war_cry") == 0 and book.rank("rising_slash") == 0 and book.sp_left() == total and book.slot_skill(0) == "war_cry" and book.slot_skill(1) == "rising_slash",
		"RESET: everything back to Lv.0, all SP refunded, the bar keeps its skills")
	# changed: 真的改了才发, 被拒绝的不发
	var changes := [0]
	book.changed.connect(func() -> void: changes[0] += 1)
	book.set_slot(0, "")
	book.learn("rising_slash", 1)
	book.forget("rising_slash")
	book.learn("triple_slash", 1)
	book.forget("war_cry")
	book.set_slot(1, "basic_mastery")
	book.add_sp(0)
	book.swap_slots(0, 0)
	_check(changes[0] == 3, "CHANGED: emitted once per real change, never for a refused one (%d)" % changes[0])
	# 被动的属性合计
	book.learn("basic_mastery", 1)
	book.learn("basic_mastery", 1)
	book.learn("iron_body", 1)
	_check(book.passive_stats() == {"basic": 5.0, "hp": 8.0, "def": 2.0}, "PASSIVE: the totals come from the learned passives at their rank")
	book.reset_all()
	_check(book.passive_stats().is_empty(), "PASSIVE: nothing learned -> no passive bonuses")
	# 冷却按技能记, 到时间就好了
	book.start_cooldown(SkillDB.skill("rising_slash"))
	_check(book.cooldown_left("rising_slash") > 3.8 and book.cooldown_left("war_cry") == 0.0, "COOLDOWN: tracked per skill")
	await _step(60 * 4 + 3)
	_check(book.cooldown_left("rising_slash") == 0.0, "COOLDOWN: it runs out")

# ---------------------------------------------------------------- 技能对人物的影响 / 施放
## 被动技能和增益叠进人物的能力; 放技能: 耗 MP、冷却、伤害按攻击力的百分比、击飞、多段; MP 回复; 什么时候不能放
func _test_skills_player() -> void:
	var main := await _spawn_main()
	var game := _game(main)
	var player := game.player
	var book := player.skills
	_check(book.sp_left() == SkillDB.start_sp() and player.level == 1 and player.max_mp == CharacterDB.base_stat("mp", 1) and is_equal_approx(player.mp, float(player.max_mp)),
		"SKILLS: a new player starts at Lv.1 with the starting SP (%d) and a full MP bar (%d)" % [book.sp_left(), player.max_mp])
	player.level = 30
	book.add_sp(1000)
	# 下面的期望值按 Lv.30 的四维(力量 145 / 体力 87 / 精神 87, 见 character.json)手算: 能力 = (基础值 + 加成) x (1 + 属性 / 250)
	var str30 := 1.0 + 145.0 / 250.0
	var vit30 := 1.0 + 87.0 / 250.0
	var spi30 := 1.0 + 87.0 / 250.0
	var power0: int = player.attack_power
	var def0: int = player.defense
	var hp_max0: int = player.max_hp
	var mp_max0: int = player.max_mp
	_check(power0 == roundi(112.0 * str30) and def0 == roundi(28.0 * vit30) and hp_max0 == roundi(585.0 * vit30) and mp_max0 == roundi(254.0 * spi30),
		"LEVELS: at Lv.30 the starter kit is scaled by the attributes (attack 112 -> %d, defense 28 -> %d, HP MAX 585 -> %d, MP MAX 254 -> %d)" % [power0, def0, hp_max0, mp_max0])
	_check(book.sp_left() == SkillDB.start_sp() + 1000, "SKILLS: add_sp raises the SP to spend")

	# 被动: 属性跟着变, 和装备的加成加在一起
	book.learn("basic_mastery", 30)
	book.learn("basic_mastery", 30)
	_check(player.basic_combo[0].damage == 13 and player.basic_combo[1].damage == 15 and player.basic_combo[2].damage == 19 and player.air_slash.damage == 11,
		"PASSIVE: Basic Mastery raises every hit of the basic combo (12 -> 13, 14 -> 15, 18 -> 19) and the air attack (10 -> 11) at +5%")
	book.learn("iron_body", 30)
	_check(player.max_hp == roundi(593.0 * vit30) and player.max_hp > hp_max0 and player.defense == roundi(30.0 * vit30) and player.defense > def0,
		"PASSIVE: Iron Body's HP MAX and Defense are added to the gear's, then scaled by Vitality (%d -> %d, %d -> %d)" % [hp_max0, player.max_hp, def0, player.defense])
	book.learn("swift_step", 30)
	book.learn("swift_step", 30)
	var gear_speed := float(player.inventory.stat_totals().get("move_speed", 0.0))
	_check(book.rank("swift_step") == 2 and is_equal_approx(player.move_speed, 330.0 * (1.0 + (gear_speed + 1.0) / 100.0)), "PASSIVE: Swift Step adds its move speed bonus on top of the gear's")
	book.learn("clear_mind", 30)
	_check(player.max_mp == roundi(264.0 * spi30) and player.max_mp > mp_max0 and is_equal_approx(player.mp, float(player.max_mp)), "PASSIVE: Clear Mind raises MP MAX (scaled by Spirit), and MP fills the new part")
	_check(player.stat_bonuses.get("basic") == 5.0 and player.stat_bonuses.get("mp") == 10.0 and player.stat_bonuses.get("hp", 0.0) >= 58.0, "PASSIVE: passives are summed into the stat bonuses together with the gear")
	book.forget("clear_mind")
	_check(player.max_mp == mp_max0 and is_equal_approx(player.mp, float(player.max_mp)), "PASSIVE: forgetting one takes its bonus away")

	# 增益: 攻击力涨, 扣 MP, 播一个没有判定的动作; 冷却中不能再放
	book.learn("war_cry", 30)
	book.set_slot(0, "war_cry")
	_check(player.try_cast(0) and player.attack_power == roundi(127.0 * str30) and player.attack_power > power0 and player.buffs().has("war_cry") and is_equal_approx(player.mp, float(player.max_mp) - 15.0),
		"BUFF: War Cry adds its Attack bonus at once (15, scaled by Strength: %d -> %d) and costs 15 MP" % [power0, player.attack_power])
	var cast_def: AttackDef = player._segments[0]
	_check(player.state == Entity.State.ATTACK and cast_def.active_to <= cast_def.active_from, "BUFF: casting plays the cast motion, which has no hit segment")
	_check(not player.try_cast(0) and player.buffs().size() == 1 and is_equal_approx(player.mp, float(player.max_mp) - 15.0), "CAST: the same skill is blocked while it cools down")
	var opened := false   # 整个施放动作里有没有出过判定框
	for i in 40:
		await _step(1)
		opened = opened or not _strikes_of(player).is_empty()
	_check(not opened and player.state != Entity.State.ATTACK, "CAST: the cast motion ends by itself and never opens a hitbox")
	# 狂暴: 要战吼 5 级; 加攻加攻速, 防御往下掉
	for i in 4:
		book.learn("war_cry", 30)
	_check(book.rank("war_cry") == 5 and book.learn("frenzy", 30), "BUFF: Frenzy can be learned once War Cry is Lv.5")
	book.set_slot(1, "frenzy")
	var def1: int = player.defense
	_check(player.try_cast(1) and player.attack_power == roundi(167.0 * str30) and is_equal_approx(player.attack_speed, 1.06) and player.defense == roundi(25.0 * vit30) and player.defense < def1 and player.buffs().size() == 2,
		"BUFF: Frenzy adds Attack and Attack Speed but lowers Defense (scaled by Vitality: %d -> %d), and stacks with War Cry" % [def1, player.defense])
	# 等两个增益到时间(战吼 5 级 14 秒, 狂暴 8 秒): 属性回去
	await _step(60 * 14)
	_check(player.buffs().is_empty() and player.attack_power == power0 and player.defense == def1 and is_equal_approx(player.attack_speed, 1.0), "BUFF: when the time is up every bonus is gone")
	# 回血的增益
	for i in 2:
		book.learn("iron_body", 30)
	player.hp = 30
	var hp_max: int = player.max_hp
	book.set_slot(2, "second_wind")
	_check(book.learn("second_wind", 30) and player.try_cast(2) and player.hp == 30 + roundi(0.2 * hp_max) and player.buffs().is_empty(), "BUFF: Second Wind restores 20% of HP MAX at once and leaves nothing running")
	await _step(40)

	# 攻击技能: MP 不够 -> 不放, 不进冷却, 报原因; MP 自己回
	for i in 3:
		book.learn("rising_slash", 30)   # 3 级: 38%, 耗 10
	book.set_slot(1, "rising_slash")
	var reason: Array = []
	player.skill_failed.connect(func(def: SkillDef, why: String) -> void: reason.append([def.id, why]))
	player.mp = 0.0
	_check(not player.try_cast(1) and reason == [["rising_slash", "Not enough MP"]] and book.cooldown_left("rising_slash") == 0.0 and player.state != Entity.State.ATTACK,
		"CAST: not enough MP -> no cast, no cooldown, skill_failed says why")
	var before: float = player.mp
	await _step(60)
	_check(player.mp - before > 1.9 and player.mp - before < 2.1, "MP: regenerates over time (%.2f in a second)" % (player.mp - before))
	# 放出去: 伤害 = 配置的百分比 x 攻击力, 击飞, 冷却, 耗蓝
	player.mp = float(player.max_mp)
	var slime := _spawn_monster(main, "slime", Vector2(700, 464))
	slime.max_hp = 500
	slime.hp = 500
	player.global_position = _at(main, Vector2(620, 464))
	player.facing = 1
	await _step(3)
	var hp0 := slime.hp
	var mp0: float = player.mp
	_check(player.try_cast(1) and player.state == Entity.State.ATTACK and player._segments.size() == 1 and player.battle.hazards.is_empty(), "CAST: Rising Slash starts the attack state with one hit segment (nothing released yet)")
	await _step(14)   # 判定窗口(0.12 ~ 0.24 秒)里, 已经命中
	var expected := roundi(38.0 * float(player.attack_power) / 100.0)
	_check(slime.hp == hp0 - expected and slime.height > 0.0 and slime.vz > 0.0, "CAST: Rising Slash deals its %% of the attack power (%d) and launches the target" % expected)
	_check(book.cooldown_left("rising_slash") > 3.0 and player.mp < mp0 - 9.0 and player.mp > mp0 - 11.0, "CAST: the cooldown runs and MP went down by the skill's cost (10, plus a little regen)")
	await _step(60)
	_check(slime.hp == hp0 - expected and player.battle.hazards.is_empty(), "CAST: a one-segment skill hits a target once")
	slime.free()
	# 多段: 三连斩 3 段各命中一次; 判定生效期间前冲
	book.learn("triple_slash", 30)
	book.set_slot(2, "triple_slash")
	var ogre := _spawn_monster(main, "ogre", Vector2(705, 464))
	ogre.max_hp = 2000
	ogre.hp = 2000
	player.global_position = _at(main, Vector2(600, 464))
	await _step(3)
	hp0 = ogre.hp
	var x0 := player.global_position.x
	var hits := [0]
	ogre.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: hits[0] += 1)
	_check(player.try_cast(2) and player._segments.size() == 3, "CAST: Triple Slash queues three hit segments")
	await _step(90)
	var ap := float(player.attack_power)
	var each := roundi(10.0 * ap / 100.0)
	var last := roundi(16.0 * ap / 100.0)
	_check(hits[0] == 3 and ogre.hp == hp0 - (each * 2 + last), "CAST: a multi-hit skill hits once per segment (%d + %d + %d)" % [each, each, last])
	_check(player.global_position.x > x0 + 30.0 and player.state != Entity.State.ATTACK and player.battle.hazards.is_empty(), "CAST: the skill's lunge carries the player forward while the hits are active; then the attack ends")
	# 技能伤害加成: 剑术大师要剑刃风暴 5 级 + 专注 5 级(它们又各有前置); 之后的升龙斩多打 2%
	for i in 4:
		book.learn("triple_slash", 30)
	for i in 5:
		book.learn("shockwave", 30)
	for i in 5:
		book.learn("blade_storm", 30)
	for i in 3:
		book.learn("basic_mastery", 30)
	for i in 5:
		book.learn("focus", 30)
	_check(book.rank("blade_storm") == 5 and book.rank("focus") == 5 and book.learn("blade_master", 30) and is_equal_approx(player.skill_damage_scale(), 1.02),
		"PASSIVE: Blade Master (after its prerequisites) raises skill damage by 2%")
	await _step(60 * 4)
	var dummy := _spawn_monster(main, "ogre", Vector2(700, 464))
	dummy.max_hp = 2000
	dummy.hp = 2000
	hp0 = dummy.hp
	player.mp = float(player.max_mp)
	_check(player.try_cast(1), "CAST: setup - Rising Slash is off its cooldown")
	await _step(14)
	var boosted := roundi(38.0 * 1.02)
	_check(player._segments[0].damage == boosted and dummy.hp == hp0 - roundi(float(boosted) * float(player.attack_power) / 100.0) and roundi(float(boosted) * float(player.attack_power) / 100.0) != expected,
		"PASSIVE: the skill damage bonus is applied to the skill (38%% -> 39%%, so %d instead of %d)" % [roundi(float(boosted) * float(player.attack_power) / 100.0), expected])
	# 什么时候不能放: 空格子、被动、没学的; 锁输入; 空中; 攻击动作里; 死了
	await _step(60)
	var count: Array = []
	player.skill_cast.connect(func(_d: SkillDef, _r: int, _h: int) -> void: count.append(1))
	_check(not book.set_slot(3, "basic_mastery") and not player.try_cast(3) and not player.try_cast(5), "CAST: an empty slot does nothing, and a passive cannot be put on the bar")
	book.set_slot(3, "execution")
	_check(not player.try_cast(3) and count.is_empty(), "CAST: a skill on the bar that is not learned does nothing")
	player.input_locked = true
	_check(not player.try_cast(1) and count.is_empty(), "CAST: locked input blocks it")
	player.input_locked = false
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(3)
	_check(player.is_airborne() and not player.try_cast(1) and count.is_empty(), "CAST: skills cannot be used in the air")
	await _step(50)
	player.start_attack(player.basic_combo[0])
	_check(not player.try_cast(1) and count.is_empty(), "CAST: ...or in the middle of an attack")
	await _step(40)
	player.die()
	_check(not player.try_cast(1) and count.is_empty(), "CAST: ...or when dead")
	await _step(105)   # 等 Game 的复活计时器到点, 免得它等一会儿去碰已经释放的玩家
	await _drop(main)

# ---------------------------------------------------------------- 技能的界面
## 用鼠标和键盘走一遍: 技能栏的位置, K 开关窗口, 点 + / −, 提示框, 拖到技能栏 / 互换 / 拿下, Esc, 放技能时的冷却盖和变暗, 重置确认框
func _test_skills_ui() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var book := player.skills
	var ui: CanvasLayer = main.get_node("SkillUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	var center := func(view: Control) -> Vector2:
		return view.get_global_rect().get_center()
	# 布局: 底部一排是 物品快捷栏 | 状态条 | 技能栏(整体居中, 见 _test_vitals_hud): 技能栏是最右边那一块, 和快捷栏同一排、一样大; 技能窗口关着
	var hud: CanvasLayer = main.get_node("HUD")
	var quick: Rect2 = items.quick_bar().get_global_rect()
	var bar: Rect2 = ui._hotbar.get_global_rect()
	var vitals: Rect2 = hud.vitals_panel().get_global_rect()
	_check(quick.end.x <= vitals.position.x and vitals.end.x <= bar.position.x and is_equal_approx(bar.position.y, quick.position.y) and is_equal_approx(bar.size.y, quick.size.y) and bar.size.x == quick.size.x,
		"SKILL UI: the skill bar is the right-hand block of the bottom row, right of the vitals block, same row and size as the item bar")
	_check(not ui.is_open() and ui.bar_slot(0).skill == null and ui.bar_slot(0).key_label == SkillDB.slot_key(0), "SKILL UI: the bar starts empty; the key caps come from the input map")
	_check(ui.tree_slot("rising_slash").look == SkillSlot.Look.READY and ui.tree_slot("triple_slash").look == SkillSlot.Look.LEVEL and ui.tree_slot("focus").look == SkillSlot.Look.LEVEL,
		"SKILL UI: at Lv.1 the root skills are ready to learn, the rest shows the level they need")
	var rs: SkillSlot = ui.tree_slot("rising_slash")
	var wc: SkillSlot = ui.tree_slot("war_cry")
	var bm: SkillSlot = ui.tree_slot("basic_mastery")
	_check(rs.can_plus and not rs.can_minus and rs.show_buttons, "SKILL UI: a ready skill offers + (and no −)")
	# K: 开窗口, 写着剩余 SP
	await _press("toggle_skills")
	await _step(4)
	_check(ui.is_open() and ui._sp_label.text == "SP %d" % book.sp_left(), "SKILL UI: K opens the window and shows the SP left")
	var win: Rect2 = ui._window.get_global_rect()
	_check(is_equal_approx(win.position.x, 16.0) and is_equal_approx(win.end.y, 720.0 - UiKit.WINDOW_BOTTOM) and win.end.x <= 400.0, "SKILL UI: the window sits at the left edge, above the bottom row, no wider than the help panel")
	_check(not win.intersects(quick) and not win.intersects(bar) and not win.intersects(vitals), "SKILL UI: the window stays clear of the whole bottom row")
	# 物品栏和技能窗口可以同时开着, 互不遮挡
	await _press("toggle_inventory")
	await _step(4)
	var inv: Rect2 = items._window.get_global_rect()
	_check(items.is_open() and ui.is_open() and not inv.intersects(win) and not inv.intersects(bar), "SKILL UI: the inventory window and the skill window can be open together without covering each other")
	await _press("toggle_inventory")
	await _step(4)
	_check(not items.is_open(), "SKILL UI: setup - the inventory is closed again")
	# 点 + 学升龙斩
	var plus := func(view: SkillSlot) -> Vector2:
		return view.get_global_rect().position + SkillSlot.PLUS.get_center()
	var minus := func(view: SkillSlot) -> Vector2:
		return view.get_global_rect().position + SkillSlot.MINUS.get_center()
	await _mouse_click(plus.call(rs))
	_check(book.rank("rising_slash") == 1 and book.sp_left() == 20 and rs.look == SkillSlot.Look.LEARNED and ui._sp_label.text == "SP 20" and rs.can_minus and rs.can_plus,
		"SKILL UI: clicking + learns a rank; the slot, the + / − and the SP label follow")
	await _mouse_click(plus.call(wc))
	_check(book.rank("war_cry") == 1 and book.sp_left() == 0, "SKILL UI: ...and the buff too (SP 0)")
	# SP 不够时点 +: 不学, 窗口下面写出原因, 过一会儿消失
	await _mouse_click(plus.call(bm))
	_check(book.rank("basic_mastery") == 0 and ui._hints[0].text == "Not enough SP", "SKILL UI: a refused + leaves the skill alone and says why")
	await _step(60 * 3)
	_check(ui._hints[0].text == ui._hint_texts[0], "SKILL UI: the reason goes away after a moment")
	# 提示框: 停在升龙斩上
	await _mouse_move(center.call(rs))
	_check(ui._tooltip.visible and ui._tt_name.text == "Rising Slash" and ui._tt_kind.text == "Active Attack · Lv.1/10", "SKILL UI: hovering a skill shows its tooltip")
	await _mouse_move(Vector2(900.0, 400.0))
	_check(not ui._tooltip.visible, "SKILL UI: ...and it goes away when the mouse leaves")
	# 拖到技能栏: 学了的主动技能能放上去; 没学的 / 被动不能
	await _mouse_drag(center.call(rs), center.call(ui.bar_slot(0)))
	_check(book.slot_skill(0) == "rising_slash" and ui.bar_slot(0).skill == rs.skill, "SKILL UI: dragging a learned skill onto the bar puts it there")
	await _mouse_drag(center.call(bm), center.call(ui.bar_slot(1)))
	_check(book.slot_skill(1) == "", "SKILL UI: a skill that is not learned cannot be dragged onto the bar")
	await _mouse_drag(center.call(wc), center.call(ui.bar_slot(1)))
	_check(book.slot_skill(1) == "war_cry", "SKILL UI: dragging the buff onto the second slot")
	# 技能栏里: 拖到另一格 = 互换; 右键 = 拿下; 拖出去 = 拿下
	await _mouse_drag(center.call(ui.bar_slot(0)), center.call(ui.bar_slot(1)))
	_check(book.slot_skill(0) == "war_cry" and book.slot_skill(1) == "rising_slash", "SKILL UI: dragging between two bar slots swaps them")
	await _mouse_click(center.call(ui.bar_slot(0)), MOUSE_BUTTON_RIGHT)
	_check(book.slot_skill(0) == "", "SKILL UI: right-click takes a skill off the bar")
	await _mouse_drag(center.call(ui.bar_slot(1)), center.call(rs))
	_check(book.slot_skill(1) == "", "SKILL UI: dragging out of the bar takes it off")
	book.set_slot(0, "rising_slash")
	# 点 − 退: 返还 SP
	await _mouse_click(minus.call(wc))
	_check(book.rank("war_cry") == 0 and book.sp_left() == 20 and not wc.can_minus, "SKILL UI: clicking − gives the rank back")
	# 前置保护: 升龙斩 3 级 + 三连斩 1 级之后, 升龙斩的 − 点了不退, 写出被谁用着
	player.level = 30
	book.add_sp(500)
	book.learn("rising_slash", 30)
	book.learn("rising_slash", 30)
	book.learn("triple_slash", 30)
	await _step(2)
	_check(rs.rank == 3 and not rs.can_minus and ui.tree_slot("triple_slash").look == SkillSlot.Look.LEARNED, "SKILL UI: setup - Triple Slash learned on top of Rising Slash Lv.3")
	await _mouse_click(minus.call(rs))
	_check(book.rank("rising_slash") == 3 and ui._hints[0].text == "Needed by Triple Slash", "SKILL UI: a − that would break a prerequisite is refused, and says who needs it")
	var links: Array = ui._tree._links
	_check(links.has({"from": "rising_slash", "to": "triple_slash", "met": true}) and links.has({"from": "war_cry", "to": "frenzy", "met": false}) and links.has({"from": "triple_slash", "to": "shockwave", "met": false}),
		"SKILL UI: the links are drawn gold where the prerequisite is met, grey where it is not")
	_check(ui.tree_slot("frenzy").look == SkillSlot.Look.LOCKED and ui.tree_slot("focus").look == SkillSlot.Look.LOCKED and ui.tree_slot("shockwave").look == SkillSlot.Look.LOCKED
		and ui.tree_slot("war_cry").look == SkillSlot.Look.READY,
		"SKILL UI: an unmet prerequisite shows ?, a skill whose prerequisites are met lights up")
	# Esc 一次只关一个窗口
	await _press("toggle_inventory")
	await _step(2)
	_check(items.is_open() and ui.is_open(), "SKILL UI: setup - both windows open")
	await _press("ui_cancel")
	await _step(2)
	_check(items.is_open() != ui.is_open(), "SKILL UI: Esc closes one window at a time")
	await _press("ui_cancel")
	await _step(2)
	_check(not items.is_open() and not ui.is_open(), "SKILL UI: ...and the second Esc closes the other")
	# 放技能: 按键 -> 进入攻击状态, 格子上盖着冷却; MP 不够时格子变暗
	book.set_slot(0, "rising_slash")
	player.mp = float(player.max_mp)
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(2)
	_check(player.state == Entity.State.ATTACK and ui.bar_slot(0).cooldown > 3.0 and ui.bar_slot(0).rank == 3 and not ui.bar_slot(0).dimmed, "SKILL UI: the skill key casts the skill, the slot shows the cooldown")
	await _step(40)
	player.mp = 0.0
	await _step(2)
	_check(ui.bar_slot(0).dimmed, "SKILL UI: the slot dims when there is not enough MP for it")
	book.set_slot(1, "triple_slash")
	book.forget("triple_slash")
	await _step(2)   # 变暗是每帧按 MP / 等级算的
	_check(ui.bar_slot(1).rank == 0 and ui.bar_slot(1).dimmed and ui.bar_slot(1).skill == SkillDB.skill("triple_slash"), "SKILL UI: a skill taken off the book stays on its slot, greyed out")
	# 重置: Reset -> 确认框; 确认框开着时后面的格子点不动; Cancel 留着; Reset all 全退
	await _press("toggle_skills")
	await _step(4)
	await _mouse_click(_find_button(ui, "Reset").get_global_rect().get_center())
	await _step(2)
	_check(ui.confirm_open(), "SKILL UI: Reset asks first")
	var sp_before: int = book.sp_left()
	await _mouse_click(plus.call(bm))
	_check(book.rank("basic_mastery") == 0 and book.sp_left() == sp_before and ui.confirm_open(), "SKILL UI: while the confirm box is open nothing behind it responds")
	await _mouse_click(_find_button(ui, "Cancel").get_global_rect().get_center())
	_check(not ui.confirm_open() and book.rank("rising_slash") == 3, "SKILL UI: Cancel keeps every skill")
	await _mouse_click(_find_button(ui, "Reset").get_global_rect().get_center())
	await _press("ui_cancel")
	_check(not ui.confirm_open() and ui.is_open(), "SKILL UI: Esc dismisses the confirm box and leaves the window")
	await _mouse_click(_find_button(ui, "Reset").get_global_rect().get_center())
	await _mouse_click(_find_button(ui, "Reset all").get_global_rect().get_center())
	await _step(2)
	_check(not ui.confirm_open() and book.rank("rising_slash") == 0 and book.sp_left() == book.sp_total and ui._sp_label.text == "SP %d" % book.sp_total, "SKILL UI: Reset all puts every skill back to Lv.0 and refunds all SP")
	await _drop(main)

# ---------------------------------------------------------------- 指令的奖励和开关
## skills.json 的 commands.refund: 用指令放的技能(直接搓出来的、普攻里按指令强制接的)回 MP 消耗的百分之几, 技能栏放的不回, 不超过 MP 上限, 写坏了会被报出来;
## 设置里的开关 commands 关掉之后指令对不上号, 那几个键退回原本的功能
func _test_command_options() -> void:
	# ---- 配置(真正的表)
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and is_equal_approx(SkillDB.command_refund(), 20.0) and SkillDB.command_refund_text() == "20",
		"REFUND CONFIG: skills.json says a skill cast by its command gives back 20% of its MP cost")

	# ---- 写坏了会被报出来(直接喂数据, 不动真正的配置文件): 负数 / 不是数当成 0, 不认识的键报错; 带小数的照收; 不写 = 不回
	var ok_skill := {"id": "r_ok", "name": "Ok", "type": "passive", "icon": "res://icon.svg", "stats": {"atk": 1}}
	var fed := func(commands: Dictionary) -> void:
		SkillDB._reset()
		var data := {"basic": {"ground": [{}], "air": {}}, "skills": [ok_skill]}
		if not commands.is_empty():
			data["commands"] = commands
		SkillDB._parse(data)
		SkillDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	fed.call({"refund": -5, "bonus": 1})
	var bad := SkillDB.errors
	_check(bad.size() == 2 and _reports(bad, "commands.refund 要是一个 >= 0 的数: '-5'") and _reports(bad, "commands 里有不认识的字段 'bonus'")
		and SkillDB.command_refund() == 0.0 and SkillDB.command_refund_text() == "0",
		"REFUND VALIDATION: a negative refund and an unknown key in commands are reported, and the refund is then 0 (%d problems)" % bad.size())
	fed.call({"refund": "20"})
	bad = SkillDB.errors
	_check(bad.size() == 1 and _reports(bad, "commands.refund 要是一个 >= 0 的数: '20'") and SkillDB.command_refund() == 0.0, "REFUND VALIDATION: a refund that is not a number is reported the same way")
	fed.call({"refund": 12.5})
	_check(SkillDB.errors.is_empty() and is_equal_approx(SkillDB.command_refund(), 12.5) and SkillDB.command_refund_text() == "12.5", "REFUND VALIDATION: a fraction is kept as it is and shown with its decimal")
	fed.call({"window": 0.3})
	_check(SkillDB.errors.is_empty() and is_equal_approx(SkillDB.command_window(), 0.3) and SkillDB.command_refund() == 0.0, "REFUND VALIDATION: a commands block without refund gives nothing back")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and is_equal_approx(SkillDB.command_refund(), 20.0), "REFUND VALIDATION: the real config loads again after the broken ones")

	# ---- 游戏里(真正的配置): 升龙斩 3 级要 10 MP, 震地波 3 级要 18。MP 回复关掉, 好一步一步对数
	var main := await _spawn_main()
	_pacify(main)
	var player := _player(main)
	var book := player.skills
	var up := SkillDB.skill("rising_slash")
	var wave := SkillDB.skill("shockwave")
	var up_cost := int(up.mp.at(3))
	var wave_cost := int(wave.mp.at(3))
	_check(up_cost == 10 and wave_cost == 18, "REFUND: setup - Rising Slash Lv.3 costs 10 MP, Shockwave Lv.3 costs 18")
	var casts: Array = []
	var fails: Array = []
	var refunds: Array = []
	player.skill_cast.connect(func(def: SkillDef, _r: int, _h: int) -> void: casts.append(def.id))
	player.skill_failed.connect(func(def: SkillDef, why: String) -> void: fails.append([def.id, why]))
	player.mp_refunded.connect(func(amount: int) -> void: refunds.append(amount))
	player.level = 30
	book.add_sp(1000)
	for id in ["rising_slash", "rising_slash", "rising_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash",
			"shockwave", "shockwave", "shockwave"]:
		book.learn(id, player.level)
	book.set_slot(0, "rising_slash")
	book.set_slot(1, "shockwave")
	player.global_position = _at(main, Vector2(640, 464))
	player.facing = 1
	player.mp_regen = 0.0
	var full := float(player.max_mp)
	await _step(2)

	# 技能栏放的: 照常扣, 不回
	await _tap("skill_1")
	_check(casts == ["rising_slash"] and is_equal_approx(player.mp, full - float(up_cost)) and refunds.is_empty() and not _floating(main, "+2 MP"),
		"REFUND: a skill cast from the skill bar costs its full MP - nothing comes back")
	await _step(40)
	# 指令放的: 扣完回 20%(向下取整), 头上飘一行蓝字
	book._cooldowns.clear()
	player.mp = full
	casts.clear()
	await _command(["move_up"], "attack")
	var note := _floating_node(main, "+2 MP")
	_check(casts == ["rising_slash"] and is_equal_approx(player.mp, full - float(up_cost) + 2.0) and refunds == [2] and note != null and note.color == UiKit.MP_COLOR,
		"REFUND: the same skill cast by its command gives back 20% of its cost (10 -> 2), shown as a blue +2 MP over the player's head")
	await _step(40)
	# 消耗多的技能回得多
	player.mp = full
	casts.clear()
	await _command(["move_down"], "jump")
	_check(casts == ["shockwave"] and is_equal_approx(player.mp, full - float(wave_cost) + 3.0) and refunds == [2, 3] and _floating(main, "+3 MP"),
		"REFUND: a costlier skill gets more back (18 -> 3.6, rounded down to 3)")
	await _step(60)
	# MP 不够全额消耗: 回的那一点不能拿来垫, 照样放不出来
	book._cooldowns.clear()
	player.mp = float(up_cost - 1)
	casts.clear()
	fails.clear()
	refunds.clear()
	await _command(["move_up"], "attack")
	_check(casts.is_empty() and fails == [["rising_slash", "Not enough MP"]] and is_equal_approx(player.mp, float(up_cost - 1)) and refunds.is_empty()
		and player.state == Entity.State.ATTACK and player._segments[0].skill == "",
		"REFUND: the refund does not lower the bar - one MP short of the full cost the command fails as usual and the attack key does the basic attack")
	await _step(40)

	# 普攻里强制接出来的: 技能栏的键接的不回, 按指令接的回
	book.learn("force_shockwave", player.level)
	_check(book.is_forced("shockwave"), "REFUND: setup - Shockwave can now cancel a basic hit")
	player.mp = full
	casts.clear()
	refunds.clear()
	await _tap("attack")                                  # 第 0 帧: 第一段开始
	Input.action_press("skill_2")                         # 第 2 帧: 还在挥, 先缓冲
	await _step(1)
	Input.action_release("skill_2")
	await _until(func() -> bool: return not casts.is_empty(), 60)
	_check(casts == ["shockwave"] and player._segments[0].skill == "shockwave" and refunds.is_empty() and is_equal_approx(player.mp, full - float(wave_cost)),
		"REFUND: a skill forced out of a basic hit by its skill-bar key is an ordinary cast - full cost")
	await _step(70)
	player.mp = full
	book._cooldowns.clear()
	casts.clear()
	await _tap("attack")
	await _tap("move_down")
	await _tap("jump")
	await _until(func() -> bool: return not casts.is_empty(), 60)
	_check(casts == ["shockwave"] and player._segments[0].skill == "shockwave" and refunds == [3] and is_equal_approx(player.mp, full - float(wave_cost) + 3.0),
		"REFUND: the same skill forced out of a basic hit by its command (down, then the jump key) counts as cast by the command - 3 MP back")
	await _step(70)

	# ---- 开关关掉: 指令对不上号, 那几个键退回原本的功能
	Settings.set_option("commands", false)
	book._cooldowns.clear()
	player.mp = full
	casts.clear()
	fails.clear()
	refunds.clear()
	await _command(["move_up"], "attack")
	var no_skill: bool = casts.is_empty() and fails.is_empty() and player.state == Entity.State.ATTACK and player._segments[0].skill == "" and player._combo_step == 0
	var help := _help_texts(main.get_node("HUD"))
	await _step(40)
	await _command(["move_right"], "jump")
	var jumps: bool = casts.is_empty() and player.is_airborne()
	await _step(60)
	book._cooldowns.clear()
	await _command(["move_down"], "skill_1")
	var bar_skill: bool = casts == ["rising_slash"]
	await _step(40)
	_check(no_skill and jumps and bar_skill and refunds.is_empty() and help.has("Command    commands are off  ·  Escape > Options turns them on"),
		"COMMAND SWITCH: with command input off nothing matches - direction + attack is the basic attack, direction + jump is a jump, direction + a skill key casts what is in that bar slot; the help panel says commands are off")
	book._cooldowns.clear()
	player.mp = full
	casts.clear()
	await _tap("attack")
	await _tap("move_down")
	await _tap("jump")
	await _step(80)
	_check(casts.is_empty() and is_equal_approx(player.mp, full) and refunds.is_empty(), "COMMAND SWITCH: a command cannot force its skill out of a basic hit either")
	# 开回去: 又能搓了
	Settings.set_option("commands", true)
	book._cooldowns.clear()
	await _command(["move_up"], "attack")
	_check(casts == ["rising_slash"] and refunds == [2]
		and _help_texts(main.get_node("HUD")).has("Command    tap a direction, then J / Space / Q / E: casts the skill, 20% MP back"),
		"COMMAND SWITCH: switched back on, the commands work again and the help panel explains them again")
	await _step(40)
	await _drop(main)

	# ---- 回的比消耗还多(refund 150): 不超过 MP 上限(扣完再回, 所以是"扣完之后离上限差的那一截")
	var skill := {"id": "r_big", "name": "Big", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "req_sp": 10, "mp": 10, "cooldown": 1, "command": "↑+attack",
		"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 30}]}
	SkillDB._reset()
	SkillDB._parse({"commands": {"refund": 150}, "basic": {"ground": [{}], "air": {}}, "skills": [skill]})
	SkillDB._loaded = true
	_check(SkillDB.errors.is_empty() and SkillDB.command_refund_text() == "150", "REFUND: setup - a config that gives back 150%% of the cost  [%s]" % str(SkillDB.errors))
	main = await _spawn_main()
	_pacify(main)
	player = _player(main)
	book = player.skills
	book.sp_total = 100
	book.learn("r_big", 1)
	casts = []
	refunds = []
	player.skill_cast.connect(func(def: SkillDef, _r: int, _h: int) -> void: casts.append(def.id))
	player.mp_refunded.connect(func(amount: int) -> void: refunds.append(amount))
	player.mp_regen = 0.0
	full = float(player.max_mp)
	player.mp = full - 1.0
	await _command(["move_up"], "attack")
	_check(casts == ["r_big"] and refunds == [11] and is_equal_approx(player.mp, full) and _floating(main, "+11 MP"),
		"REFUND: the refund is capped at the MP maximum - starting 1 below it, a 10 MP skill with 150% back gives 11 and fills the bar exactly")
	await _step(40)
	book._cooldowns.clear()
	player.mp = full
	await _command(["move_up"], "attack")
	_check(casts == ["r_big", "r_big"] and refunds == [11, 10] and is_equal_approx(player.mp, full), "REFUND: from a full bar it ends full again (10 of the 15)")
	await _step(40)
	await _drop(main)

	# ---- 不写 refund: 指令放的也照常扣, 说明面板讲指令时不提奖励
	SkillDB._reset()
	SkillDB._parse({"basic": {"ground": [{}], "air": {}}, "skills": [skill]})
	SkillDB._loaded = true
	main = await _spawn_main()
	_pacify(main)
	player = _player(main)
	book = player.skills
	book.sp_total = 100
	book.learn("r_big", 1)
	casts = []
	refunds = []
	player.skill_cast.connect(func(def: SkillDef, _r: int, _h: int) -> void: casts.append(def.id))
	player.mp_refunded.connect(func(amount: int) -> void: refunds.append(amount))
	player.mp_regen = 0.0
	full = float(player.max_mp)
	player.mp = full
	await _command(["move_up"], "attack")
	_check(casts == ["r_big"] and refunds.is_empty() and is_equal_approx(player.mp, full - 10.0)
		and _help_texts(main.get_node("HUD")).has("Command    tap a direction, then J / Space / Q / E: casts the skill with that command")
		and (main.get_node("SystemUI") as SystemUI).description_text("commands") == "Tap a skill's command to cast it without using the skill bar.",
		"REFUND: a config without a refund gives nothing back, and the help panel / the options window explain the commands without the reward")
	await _step(40)
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()

# ---------------------------------------------------------------- 普通攻击连击
## 连按攻击键: 地面连击一段接一段(攻击中按下的键缓冲着, 到了 cancel_from 才接), 最后一段把目标挑飞;
## 一段播完之后 combo_hold 秒之内再按接着连, 超时从头来; 被打断 / 放技能 / 空中攻击之后连击归零; 技能动作里的按键不缓冲
func _test_combo() -> void:
	var steps := SkillDB.basic_steps()
	_check(steps.size() == 3 and steps[0].anim == "attack" and steps[1].anim == "attack_2" and steps[2].anim == "attack_3" and steps[2].launch > 0.0 and SkillDB.basic_air().anim == "attack_air",
		"COMBO: the basic attacks come from skills.json (%d ground steps, the last one launches, + the air attack)" % steps.size())
	_check(is_equal_approx(steps[0].cancel_from, steps[0].active_to) and is_equal_approx(steps[1].cancel_from, steps[1].active_to) and is_equal_approx(steps[2].cancel_from, 0.28)
		and is_equal_approx(SkillDB.combo_hold(), 0.4), "COMBO: a step may chain into the next one once its hit window has closed (cancel_from, default = to); combo_hold is configured")

	var main := await _spawn_main()
	_pacify(main)
	var player := _player(main)
	var ogre := _spawn_monster(main, "ogre", Vector2(450, 416))
	ogre.max_hp = 5000
	ogre.hp = 5000
	## 把靶子摆回玩家面前(每一段都会把它推开一点)
	var reset_dummy := func() -> void:
		ogre.global_position = _at(main, Vector2(450.0, 416.0))
		ogre.knockback = Vector2.ZERO
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	await _step(2)
	var combo: Array[AttackDef] = player.basic_combo
	var dmg := [_damage(player, ogre, combo[0]), _damage(player, ogre, combo[1]), _damage(player, ogre, combo[2])]

	# 一下: 第一段
	var hp0 := ogre.hp
	await _tap("attack")
	_check(player.state == Entity.State.ATTACK and player.anim.animation == "attack" and player._combo_step == 0, "COMBO: the first press plays the first hit")
	await _step(30)
	_check(ogre.hp == hp0 - dmg[0] and player.state != Entity.State.ATTACK and player._combo_step == 0, "COMBO: it lands, then the attack ends (hp %d -> %d)" % [hp0, ogre.hp])
	# 播完之后马上再按: 接着打下一段
	reset_dummy.call()
	hp0 = ogre.hp
	await _tap("attack")
	_check(player.state == Entity.State.ATTACK and player.anim.animation == "attack_2" and player._combo_step == 1, "COMBO: pressing again within combo_hold after a hit ended carries on with the next hit (attack_2)")
	await _step(40)
	_check(ogre.hp == hp0 - dmg[1] and player.state != Entity.State.ATTACK, "COMBO: the second hit deals its own damage (hp %d -> %d)" % [hp0, ogre.hp])
	# 隔久了再按: 从第一段重来
	await _step(30)
	reset_dummy.call()
	await _tap("attack")
	_check(player.anim.animation == "attack" and player._combo_step == 0, "COMBO: waiting longer than combo_hold starts over from the first hit")

	# 攻击中按下的键缓冲着: 到了 cancel_from 就接下一段, 中间不回到站立(先等上一段播完、连击也过了期)
	await _step(60)
	ogre.global_position = _at(main, Vector2(440.0, 416.0))
	ogre.knockback = Vector2.ZERO
	hp0 = ogre.hp
	await _tap("attack")                # 第一段开始
	Input.action_press("attack")        # 判定还没结束就又按了一下: 先缓冲着
	await _step(1)
	Input.action_release("attack")
	var stayed := true
	for i in 60:
		await _step(1)
		stayed = stayed and player.state == Entity.State.ATTACK
		if player._combo_step == 1:
			break
	_check(player._combo_step == 1 and stayed and player.anim.animation == "attack_2" and player.attack_time < 0.05,
		"COMBO: a press during a hit is buffered and chains into the next hit at cancel_from, without ever leaving the attack state (attack_time %.3f)" % player.attack_time)
	await _step(40)
	_check(ogre.hp == hp0 - dmg[0] - dmg[1] and player.state != Entity.State.ATTACK, "COMBO: the chained hit lands too (hp %d -> %d)" % [hp0, ogre.hp])
	await _step(30)   # 等这一段播完、连击过期

	# 一直连按: 整套按顺序各出一下, 最后一下把靶子挑飞; 最后一段里按的不算新的一轮
	reset_dummy.call()
	hp0 = ogre.hp
	var order: Array = []
	var on_hit := func(_t: Entity, _a: Entity, h: Hitbox) -> void: order.append(h.def.anim)
	ogre.hit_taken.connect(on_hit)
	var launched := false
	for i in 14:   # 每 3 帧按一下(按到最后一段的中段), 不等动作播完
		Input.action_press("attack")
		await _step(1)
		Input.action_release("attack")
		await _step(2)
		launched = launched or ogre.is_airborne()
	await _step(60)
	ogre.hit_taken.disconnect(on_hit)
	_check(order == ["attack", "attack_2", "attack_3"] and ogre.hp == hp0 - dmg[0] - dmg[1] - dmg[2],
		"COMBO: mashing the attack key plays the whole chain once, hit by hit (%s; hp %d -> %d)" % [str(order), hp0, ogre.hp])
	_check(launched and player.state != Entity.State.ATTACK and player._combo_step == 2, "COMBO: the last hit knocks the target down (launches it) and ends the chain - presses during it do not start a new one")

	# 接下一段的时候可以转身
	await _tap("attack")                # 第一段, 朝右
	Input.action_press("move_left")
	Input.action_press("attack")        # 按着左键再按攻击
	await _step(1)
	Input.action_release("attack")
	var chained := await _until(func() -> bool: return player._combo_step == 1, 60)
	var opened := await _until(func() -> bool: return not _strikes_of(player).is_empty(), 20)
	Input.action_release("move_left")
	var turned: Strike = _strikes_of(player)[0] if not _strikes_of(player).is_empty() else null
	_check(chained and opened and player.facing == -1 and turned != null and turned.facing == -1
		and turned.hitboxes[0].world_rect().end.x <= player.global_position.x,
		"COMBO: holding a direction while chaining turns the player around - the next hit opens on that side (facing %d)" % player.facing)
	await _step(60)

	# 被打断: 连击归零
	var weak := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.2, "knockback": 0.0})
	await _tap("attack")
	player.take_hit(ogre, Hitbox.new(ogre, weak))
	await _step(1)   # 连击归零是在这一帧走完的时候记的(_attack_over)
	_check(player.state == Entity.State.HURT and player._combo_step == -1, "COMBO: getting hit interrupts the chain and resets it")
	await _step(20)
	await _tap("attack")
	_check(player.anim.animation == "attack" and player._combo_step == 0, "COMBO: ...so the next press starts over from the first hit")
	await _step(60)
	# 两段之间(上一段播完了、还在 combo_hold 里)被打中: 连击照样归零, 硬直里按的攻击键不留到恢复之后
	await _tap("attack")
	await _step(40)   # 播完了(还在 combo_hold 里)
	_check(player._combo_step == 0, "COMBO: setup - a hit ended and the chain is still alive (within combo_hold)")
	player.take_hit(ogre, Hitbox.new(ogre, weak))
	Input.action_press("attack")   # 硬直中按的
	await _step(1)
	Input.action_release("attack")
	await _step(30)   # 硬直(0.2 秒)早就过去了
	_check(player.state != Entity.State.ATTACK and player.anim.animation == "idle" and player._combo_step == -1, "COMBO: getting hit between two hits still kills the chain, and a press during the stun is not saved for after it")
	await _tap("attack")
	_check(player.anim.animation == "attack" and player._combo_step == 0, "COMBO: the next press after a stun starts from the first hit")
	await _step(40)

	# 空中攻击不算连击
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(3)
	await _tap("attack")
	_check(player.anim.animation == "attack_air" and player._combo_step == -1, "COMBO: the air attack is not part of the chain")
	await _step(70)
	await _tap("attack")
	_check(player.anim.animation == "attack" and player._combo_step == 0, "COMBO: after the air attack the next ground attack is the first hit again")
	await _step(40)

	# 放技能: 连击归零; 技能动作里按的攻击键不缓冲
	var book := player.skills
	book.learn("rising_slash", 1)
	book.set_slot(0, "rising_slash")
	await _tap("attack")                # 第一段
	await _step(40)                     # 播完了(还在 combo_hold 里)
	_check(player.try_cast(0) and player._segments[0].skill == "rising_slash" and player._combo_step == -1, "COMBO: casting a skill resets the chain")
	Input.action_press("attack")        # 技能动作里按攻击键
	await _step(1)
	Input.action_release("attack")
	await _step(80)
	_check(player.state != Entity.State.ATTACK and player.anim.animation == "idle" and player._combo_step == -1, "COMBO: a press during a skill is not buffered - nothing comes out by itself when the skill ends")
	await _tap("attack")
	_check(player.anim.animation == "attack" and player._combo_step == 0, "COMBO: after a skill the next ground attack is the first hit again")

	# 锁输入(切换房间)时什么都不缓冲; 重生把连击和缓冲清掉
	await _step(40)   # 等这一段播完
	player.input_locked = true
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	_check(not player._attack_queued and player.state != Entity.State.ATTACK, "COMBO: locked input (changing room) buffers nothing")
	player.input_locked = false
	await _tap("attack")
	player.reset(player.global_position)
	_check(player._combo_step == -1 and not player._attack_queued and player._dir_presses.is_empty(), "COMBO: respawning clears the chain and the buffered inputs")
	await _drop(main)

# ---------------------------------------------------------------- 指令(搓招)
## 点按方向键、再按攻击 / 跳跃 / 技能栏的键 = 放出配了这条指令的技能(不用放上技能栏)。方向只认点按、有时限、是屏幕上的绝对方向;
## 没学 / 冷却中 / 没蓝 / 空中 / 攻击中的时候按键退回原本的功能; 几条都对得上取最长的
func _test_commands() -> void:
	var up := SkillDB.skill("rising_slash")
	_check(is_equal_approx(SkillDB.command_window(), 0.3) and up.command == "↑+attack" and up.command_dirs == PackedStringArray(["move_up"]) and up.command_key == "attack"
		and SkillDB.skill("charge_strike").command_dirs == PackedStringArray(["move_right"]) and SkillDB.skill("charge_strike").command_key == "jump"
		and SkillDB.skill("shockwave").command_dirs == PackedStringArray(["move_down"]) and SkillDB.skill("shockwave").command_key == "jump"
		and SkillDB.skill("blade_storm").command_dirs == PackedStringArray(["move_down"]) and SkillDB.skill("blade_storm").command_key == "skill_1"
		and SkillDB.skill("execution").command_dirs == PackedStringArray(["move_down", "move_right"]) and SkillDB.skill("execution").command_key == "skill_2"
		and not SkillDB.skill("triple_slash").has_command(),
		"COMMAND CONFIG: a skill's command is split into its direction taps and its final key (attack / jump / skill keys)")
	_check(SkillDB.command_text(up) == "↑ + J" and SkillDB.command_text(SkillDB.skill("execution")) == "↓→ + E" and SkillDB.command_text(SkillDB.skill("triple_slash")) == ""
		and SkillDB.action_key("attack") == "J" and SkillDB.action_key("jump") == "Space" and SkillDB.action_key("no_such_action") == "" and SkillDB.slot_key(1) == "E",
		"COMMAND CONFIG: a command is shown with its arrows and the key caps from the input map")

	var main := await _spawn_main()
	_pacify(main)
	var player := _player(main)
	var book := player.skills
	var casts: Array = []
	var fails: Array = []
	player.skill_cast.connect(func(def: SkillDef, _r: int, _h: int) -> void: casts.append(def.id))
	player.skill_failed.connect(func(def: SkillDef, why: String) -> void: fails.append([def.id, why]))
	player.global_position = _at(main, Vector2(640, 464))
	player.facing = 1
	await _step(2)

	# 没学的技能: 指令对得上也不放, 按键照原本的功能来
	await _command(["move_up"], "attack")
	_check(casts.is_empty() and player.state == Entity.State.ATTACK and player._combo_step == 0 and player._segments[0].skill == "", "COMMAND: a command only casts a learned skill - otherwise the key does its normal job (the basic attack)")
	await _step(40)
	var help := _help_texts(main.get_node("HUD"))
	_check(help.has("Combo      J x3: the last hit knocks down          Dash attack      J while dashing") and help.has("Command    tap a direction, then J / Space / Q / E: casts the skill, 20% MP back"),
		"COMMAND: the dungeon's help panel explains the combo and the commands (key caps read from the input map)")
	player.level = 30
	book.add_sp(1000)

	for id in ["rising_slash", "rising_slash", "rising_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash",
			"shockwave", "shockwave", "shockwave", "charge_strike", "charge_strike", "charge_strike", "blade_storm", "blade_storm", "blade_storm", "execution"]:
		book.learn(id, player.level)
	book.set_slot(0, "rising_slash")
	_check(book.is_learned("rising_slash") and book.is_learned("charge_strike") and book.is_learned("shockwave") and book.is_learned("blade_storm") and book.is_learned("execution"),
		"COMMAND: setup - the five skills with a command are learned (Rising Slash is in bar slot 1, the others are not on the bar)")

	# 方向 + 攻击键: 小技能
	var mp0: float = player.mp
	await _command(["move_up"], "attack")
	_check(casts == ["rising_slash"] and player.state == Entity.State.ATTACK and player._segments[0].skill == "rising_slash" and player._combo_step == -1 and player.mp < mp0,
		"COMMAND: tap up, then the attack key casts Rising Slash (direction + attack = a small skill), costs MP and starts the attack state")
	await _step(40)
	# 同一帧按下也算
	book._cooldowns.clear()
	casts.clear()
	Input.action_press("move_up")
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	Input.action_release("move_up")
	_check(casts == ["rising_slash"], "COMMAND: pressing the direction and the key in the same frame counts as well")
	await _step(40)
	# 时限: 隔 0.2 秒还行, 隔 0.33 秒就晚了
	book._cooldowns.clear()
	casts.clear()
	await _tap("move_up")
	await _step(10)
	await _tap("attack")
	_check(casts == ["rising_slash"], "COMMAND: the key may follow the direction tap by up to 0.3 s")
	await _step(40)
	book._cooldowns.clear()
	casts.clear()
	await _tap("move_up")
	await _step(20)
	await _tap("attack")
	_check(casts.is_empty() and player._segments[0].skill == "", "COMMAND: ...but not by 0.33 s - past the window the attack key does the basic attack")
	await _step(40)
	# 一直按着方向不算: 点按才算
	book._cooldowns.clear()
	casts.clear()
	Input.action_press("move_up")
	await _step(30)   # 按住 0.5 秒, 早过了时限
	await _tap("attack")
	Input.action_release("move_up")
	_check(casts.is_empty() and player._segments[0].skill == "", "COMMAND: holding a direction is not a command - after half a second the attack key still does the basic attack")
	await _step(40)

	# 方向 + 跳跃键: 小技能, 不是跳
	player.mp = float(player.max_mp)
	book._cooldowns.clear()
	casts.clear()
	await _command(["move_right"], "jump")
	_check(casts == ["charge_strike"] and player.state == Entity.State.ATTACK and not player.is_airborne(), "COMMAND: tap right, then the jump key casts Charge Strike instead of jumping (direction + jump = a small skill)")
	await _step(50)
	player.mp = float(player.max_mp)
	casts.clear()
	await _command(["move_down"], "jump")
	_check(casts == ["shockwave"] and not player.is_airborne(), "COMMAND: tap down, then the jump key casts Shockwave - another skill on the same key, another direction")
	await _step(50)
	# 方向是屏幕上的绝对方向: 左 + 跳跃不是"右 + 跳跃", 照常跳
	book._cooldowns.clear()
	casts.clear()
	await _command(["move_left"], "jump")
	_check(casts.is_empty() and player.is_airborne(), "COMMAND: directions are absolute - left + jump is not the right + jump command, so the player just jumps")
	await _step(60)
	# 冷却中: 不放、不报, 按键退回原本的功能
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	await _command(["move_right"], "jump")
	await _step(50)
	casts.clear()
	fails.clear()
	await _command(["move_right"], "jump")
	_check(casts.is_empty() and fails.is_empty() and player.is_airborne(), "COMMAND: while the skill cools down the key falls back to its normal job (a jump), without a message")
	await _step(60)
	# MP 不够: 报原因, 按键退回原本的功能
	book._cooldowns.clear()
	casts.clear()
	fails.clear()
	player.mp = 0.0
	await _command(["move_up"], "attack")
	_check(casts.is_empty() and fails == [["rising_slash", "Not enough MP"]] and player.state == Entity.State.ATTACK and player._segments[0].skill == "",
		"COMMAND: not enough MP -> skill_failed says why, and the attack key still does the basic attack")
	await _step(40)

	# 方向 + 技能键 1: 强力技能(不是技能栏第 1 格里的那个); 不带方向按还是技能栏那一格
	player.mp = float(player.max_mp)
	book._cooldowns.clear()
	casts.clear()
	await _command(["move_down"], "skill_1")
	_check(casts == ["blade_storm"] and player._segments.size() == 5, "COMMAND: tap down, then skill key 1 casts Blade Storm (direction + skill key = a powerful skill), not the skill in bar slot 1")
	await _step(70)
	await _tap("skill_1")
	_check(casts == ["blade_storm", "rising_slash"], "COMMAND: without a direction tap the same key still casts the skill in bar slot 1")
	await _step(40)
	# 方向 + 技能键 2: 两步的指令; 顺序反了不算
	player.mp = float(player.max_mp)
	book._cooldowns.clear()
	casts.clear()
	await _command(["move_down", "move_right"], "skill_2")
	_check(casts == ["execution"] and player.facing == 1, "COMMAND: tap down, then right, then skill key 2 casts Execution (a two-step command, facing the way it was entered)")
	await _step(60)
	casts.clear()
	await _command(["move_right", "move_down"], "skill_2")
	_check(casts.is_empty() and player.state != Entity.State.ATTACK, "COMMAND: the taps must come in the command's order (right, down is not down, right)")

	# 空中: 技能放不出来, 攻击键还是空中攻击(先等上一下点按的方向过了时限, 免得这一下跳被当成指令)
	await _step(20)
	book._cooldowns.clear()
	casts.clear()
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(5)
	await _command(["move_up"], "attack")
	_check(casts.is_empty() and player.anim.animation == "attack_air", "COMMAND: in the air the skill cannot come out - the attack key does the air attack")
	await _step(70)
	# 攻击动作里: 技能也放不出来, 缓冲的攻击键接着连击
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	casts.clear()
	await _tap("attack")
	await _command(["move_up"], "attack")
	var chained := await _until(func() -> bool: return player._combo_step == 1, 60)
	_check(chained and casts.is_empty(), "COMMAND: in the middle of an attack the skill cannot come out either - the buffered attack key carries the combo on instead")
	await _step(40)
	# 锁输入(切换房间): 什么都不记
	player.input_locked = true
	await _command(["move_up"], "attack")
	_check(casts.is_empty() and player.state != Entity.State.ATTACK and not player._attack_queued and player._dir_presses.is_empty(), "COMMAND: locked input (changing room) takes no commands and buffers nothing")
	player.input_locked = false
	await _drop(main)

	# 几条指令都对得上时取最长的; 最长的那条放不出来时也不退而求其次, 按键退回原本的功能
	SkillDB._reset()
	SkillDB._parse({
		"commands": {"window": 0.3},
		"basic": {"ground": [{}], "air": {}},
		"skills": [
			{"id": "cmd_short", "name": "Short", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "req_sp": 10, "mp": 1, "cooldown": 1, "command": "→+attack",
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 30}]},
			{"id": "cmd_long", "name": "Long", "type": "attack", "icon": "res://icon.svg", "pos": [1, 0], "req_sp": 10, "mp": 1, "cooldown": 1, "command": "↓→+attack",
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 60}]},
		],
	})
	SkillDB._loaded = true
	_check(SkillDB.errors.is_empty() and SkillDB.basic_steps().size() == 1 and SkillDB.basic_air() != null, "COMMAND: a config with two overlapping commands and nameless default basic attacks loads  [%s]" % str(SkillDB.errors))
	main = await _spawn_main()
	_pacify(main)
	player = _player(main)
	book = player.skills
	book.sp_total = 100
	book.learn("cmd_short", 1)
	book.learn("cmd_long", 1)
	casts = []
	player.skill_cast.connect(func(def: SkillDef, _r: int, _h: int) -> void: casts.append(def.id))
	player.mp = float(player.max_mp)
	await _command(["move_right"], "attack")
	await _step(40)
	await _command(["move_down", "move_right"], "attack")
	await _step(40)
	book._cooldowns.clear()
	book.start_cooldown(SkillDB.skill("cmd_long"))
	await _command(["move_down", "move_right"], "attack")
	_check(casts == ["cmd_short", "cmd_long"] and player.state == Entity.State.ATTACK and player._segments[0].skill == "",
		"COMMAND: when two commands match the longer one wins (right -> Short, down-right -> Long); with Long cooling down nothing shorter is cast, the attack key does the basic attack")
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()

	# 提示框里写着指令(跟着语言换); 说明面板讲连击和指令; 城镇里多出来的两行不压到门牌
	main = await _spawn()
	var hud: CanvasLayer = main.get_node("HUD")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var texts := _help_texts(hud)
	_check(texts.has("Move      WASD / ↑←↓→ (x2 = dash)        Jump  Space        Attack  J  (x3 = combo)") and texts.has("Command    tap a direction, then J / Space / Q / E: casts the skill, 20% MP back"),
		"COMMAND: the town's help panel mentions the combo and explains the commands too")
	await _press("toggle_skills")
	await _mouse_move(skills_ui.tree_slot("rising_slash").get_global_rect().get_center())
	var rows := _tooltip_rows(skills_ui)
	await _mouse_move(skills_ui.tree_slot("execution").get_global_rect().get_center())
	var rows2 := _tooltip_rows(skills_ui)
	await _mouse_move(skills_ui.tree_slot("triple_slash").get_global_rect().get_center())
	_check(rows.get("Command") == "↑ + J" and rows.get("Cooldown") == "4 s" and rows2.get("Command") == "↓→ + E" and not _tooltip_rows(skills_ui).has("Command"),
		"COMMAND: a skill's tooltip lists its command next to MP and cooldown; a skill without one lists none")
	I18n.set_locale("zh_CN")
	await _step(2)
	texts = _help_texts(hud)
	await _mouse_move(skills_ui.tree_slot("rising_slash").get_global_rect().get_center())
	rows = _tooltip_rows(skills_ui)
	_check(texts.has("移动      WASD / ↑←↓→ (连按 2 下 = 冲刺)        跳跃  空格        攻击  J  (连按 3 下 = 连击)") and texts.has("指令    点一下方向键, 再按 J / 空格 / Q / E: 放出配了这条指令的技能 (回复 20% MP)") and rows.get("指令") == "↑ + J",
		"COMMAND: the help lines and the tooltip's command row follow the language")
	I18n.set_locale("en")
	await _step(2)
	var panel: Control = hud._help.get_parent()
	_check(is_equal_approx(panel.global_position.x, 16.0) and panel.get_global_rect().end.y <= 256.0,
		"COMMAND: with the two extra lines the town's help panel still clears the gate signs (bottom y = %.0f)" % panel.get_global_rect().end.y)
	await _drop(main)

# ---------------------------------------------------------------- 冲刺 / 跑攻
## 双击并按住左 / 右方向键 = 冲刺(比走路快、纵深不能改); 冲刺中按攻击键 = 跑攻(连击之外的一段基本攻击, 能强制接技能), 按跳跃键 = 前冲跳跃;
## 出手 / 受击 / 锁输入结束冲刺。配置在 skills.json 的 basic.dash, 不写 = 人物不会冲刺
func _test_dash() -> void:
	# ---- 配置(真正的表)
	SkillDB.ensure_loaded()
	var dash := SkillDB.basic_dash()
	_check(SkillDB.errors.is_empty() and SkillDB.has_dash() and dash != null and dash.anim == "attack_dash" and dash.damage == 16 and is_equal_approx(dash.lunge, 420.0)
		and is_equal_approx(dash.duration, 0.45) and is_equal_approx(dash.active_from, 0.08) and is_equal_approx(dash.active_to, 0.2) and is_equal_approx(dash.cancel_from, 0.2) and dash.skill == "",
		"DASH CONFIG: the dash attack is a basic attack of its own in skills.json (basic.dash.attack: its own animation, hit window, damage, lunge; cancel_from defaults to the end of the hit window)")
	_check(is_equal_approx(SkillDB.dash_speed(), 1.6) and is_equal_approx(SkillDB.dash_window(), 0.3) and SkillDB.dash_anim() == "dash"
		and SkillDB.DASH_ACTIONS == ["move_left", "move_right"],
		"DASH CONFIG: how much faster than walking a dash is, how close together the two taps must be, which keys dash, and the animation looped while dashing")
	var frames: SpriteFrames = load(SkillDB.PLAYER_FRAMES)
	_check(frames.has_animation("dash") and frames.get_animation_loop("dash") and frames.has_animation("attack_dash") and not frames.get_animation_loop("attack_dash"),
		"DASH CONFIG: the player has a looping dash animation and a non-looping dash attack animation")

	# ---- 写坏的 basic.dash 会被报出来, 坏值换成能用的(直接喂数据, 不动真正的配置文件)
	var ok_skill := {"id": "d_ok", "name": "Ok", "type": "passive", "icon": "res://icon.svg", "stats": {"atk": 1}}
	SkillDB._reset()
	SkillDB._parse({
		"basic": {"ground": [{}], "air": {}, "dash": {"speed": 0, "window": -1, "anim": "moonwalk", "bonus": 1, "attack": {"to": 0.9, "knockback": -5}}},
		"skills": [ok_skill],
	})
	SkillDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := SkillDB.errors
	_check(bad.size() == 6 and _reports(bad, "basic.dash 里有不认识的字段 'bonus'") and _reports(bad, "basic.dash 的 speed 要 > 0") and _reports(bad, "basic.dash 的 window 要 > 0")
		and _reports(bad, "basic.dash 的 anim: 人物没有 'moonwalk' 这个动画") and _reports(bad, "basic.dash 的 attack: to(0.90) 超过了动作的时长")
		and _reports(bad, "basic.dash 的 attack 的 knockback 要是一个 >= 0 的数"),
		"DASH VALIDATION: every broken value in basic.dash is reported (an unknown key, a speed / window that is not > 0, a missing animation, a dash attack whose hit window outlasts its motion, a negative knockback) (%d)" % bad.size())
	var junk := SkillDB.basic_dash()
	_check(SkillDB.has_dash() and is_equal_approx(SkillDB.dash_speed(), SkillDB.DEFAULT_DASH_SPEED) and is_equal_approx(SkillDB.dash_window(), SkillDB.DEFAULT_DASH_WINDOW)
		and junk != null and junk.anim == "attack_dash" and is_equal_approx(junk.active_to, 0.4) and is_equal_approx(junk.knockback, 240.0) and is_equal_approx(junk.cancel_from, 0.4),
		"DASH VALIDATION: broken values fall back to usable ones (the default speed and tap window; the dash attack keeps its default knockback, its hit window is cut to the motion's length, cancel_from follows)")
	SkillDB._reset()
	SkillDB._parse({"basic": {"ground": [{}], "air": {}, "dash": "run"}, "skills": [ok_skill]})
	SkillDB._loaded = true
	bad = SkillDB.errors
	_check(bad.size() == 1 and _reports(bad, "basic.dash 不是一个对象") and not SkillDB.has_dash() and SkillDB.basic_dash() == null,
		"DASH VALIDATION: basic.dash has to be an object - anything else means no dash")
	SkillDB._reset()
	SkillDB._parse({"basic": {"ground": [{}], "air": {}}, "skills": [ok_skill]})
	SkillDB._loaded = true
	_check(SkillDB.errors.is_empty() and not SkillDB.has_dash() and SkillDB.basic_dash() == null and SkillDB.dash_anim() == "dash",
		"DASH VALIDATION: a config without basic.dash simply has no dash (nothing to report)")
	SkillDB._reset()
	SkillDB._parse({"basic": {"ground": [{}], "air": {}, "dash": {}}, "skills": [ok_skill]})
	SkillDB._loaded = true
	junk = SkillDB.basic_dash()
	_check(SkillDB.errors.is_empty() and SkillDB.has_dash() and is_equal_approx(SkillDB.dash_speed(), 1.5) and is_equal_approx(SkillDB.dash_window(), 0.3) and junk != null
		and junk.anim == "attack_dash" and junk.box == AttackDef.new().box and junk.damage == AttackDef.new().damage and is_equal_approx(junk.cancel_from, junk.active_to),
		"DASH VALIDATION: an empty basic.dash switches the dash on with everything at its default (the dash attack is AttackDef's defaults with the attack_dash animation)")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and SkillDB.has_dash(), "DASH VALIDATION: the real config loads again after the broken ones")

	# ---- 游戏里: 冲刺
	var main := await _spawn_main()
	_pacify(main)
	var player := _player(main)
	player.global_position = _at(main, Vector2(400.0, 416.0))
	player.facing = 1
	await _step(2)
	_check(player.dash_attack != null and is_equal_approx(player.dash_attack.duration, 0.45) and player.dash_attack.anim == "attack_dash" and not player.is_dashing(),
		"DASH: setup - the player is able to dash and starts out standing still")
	var walk: float = player.move_speed
	var run: float = walk * SkillDB.dash_speed()

	# 只按住方向键: 走路
	Input.action_press("move_right")
	await _step(3)
	_check(not player.is_dashing() and player.state == Entity.State.MOVE and player.anim.animation == "move" and is_equal_approx(player.velocity.x, walk),
		"DASH: just holding a direction key is walking, not dashing")
	Input.action_release("move_right")
	await _step(2)
	# 隔得太久的两下: 也是走路
	await _tap("move_right")
	await _step(20)   # 0.33 秒 > window(0.3)
	Input.action_press("move_right")
	await _step(2)
	_check(not player.is_dashing() and player.anim.animation == "move", "DASH: two taps further apart than the window (0.33 s) are just walking")
	Input.action_release("move_right")
	await _step(2)
	# 双击上下: 不算
	for action in ["move_up", "move_down"]:
		await _double_tap(action)
		_check(not player.is_dashing() and player.anim.animation == "move", "DASH: double-tapping %s does not dash (only left / right dash)" % action)
		Input.action_release(action)
		await _step(2)
	player.global_position = _at(main, Vector2(400.0, 416.0))
	await _step(2)

	# 双击并按住右: 往右冲
	await _double_tap("move_right")
	var x0 := player.global_position.x
	var y0 := player.global_position.y
	var stayed := true
	for i in 10:
		stayed = stayed and player.is_dashing() and player.state == Entity.State.MOVE and player.anim.animation == "dash"
		await _step(1)
	var ran := player.global_position.x - x0
	_check(stayed and player.facing == 1 and is_equal_approx(player.velocity.x, run) and is_equal_approx(player.velocity.y, 0.0) and ran > walk * 10.0 / 60.0 * 1.4,
		"DASH: double-tapping a direction and holding it makes the player dash that way - still the MOVE state, but with the dash animation and faster than walking (%.0f px in 10 frames vs %.0f walking)" % [ran, walk * 10.0 / 60.0])
	var hud: CanvasLayer = main.get_node("HUD")
	var height_label: Label = hud._labels["height"]
	_check(height_label.text.ends_with(I18n.t("(dashing)")), "DASH: the status panel shows the stance as dashing (%s)" % height_label.text)
	# 冲刺中按上下: 纵深不变
	Input.action_press("move_up")
	await _step(5)
	var straight := is_equal_approx(player.global_position.y, y0)
	Input.action_release("move_up")
	_check(straight and player.is_dashing() and player.facing == 1, "DASH: holding up / down while dashing changes nothing - a dash runs in a straight line")
	# 松开: 冲刺结束
	Input.action_release("move_right")
	await _step(2)
	_check(not player.is_dashing() and player.state == Entity.State.IDLE and player.anim.animation == "idle", "DASH: releasing the key ends the dash")
	# 反方向
	await _double_tap("move_left")
	x0 = player.global_position.x
	await _step(6)
	_check(player.is_dashing() and player.facing == -1 and is_equal_approx(player.velocity.x, -run) and player.global_position.x < x0 - 40.0, "DASH: double-tapping the other direction dashes that way")
	Input.action_press("move_right")   # 冲刺中按了反方向
	await _step(2)
	_check(not player.is_dashing() and player.state == Entity.State.IDLE, "DASH: pressing the opposite direction ends the dash (both held: standing still)")
	Input.action_release("move_left")
	await _step(2)
	_check(not player.is_dashing() and player.state == Entity.State.MOVE and player.anim.animation == "move" and is_equal_approx(player.velocity.x, walk),
		"DASH: ...and still holding that one key afterwards is just walking - the dash does not come back by itself")
	# 冲刺中直接双击反方向: 第一下结束现在的冲刺, 第二下起跑; 旧的那个键还按着的话不冲(先松开)
	await _double_tap("move_right")
	await _double_tap("move_left")
	_check(not player.is_dashing(), "DASH: double-tapping the opposite way while the first key is still held does not dash - let go of the old key first")
	Input.action_release("move_right")
	await _double_tap("move_left")
	_check(player.is_dashing() and player.facing == -1, "DASH: ...with only the new key held the double-tap dashes that way")
	Input.action_release("move_left")
	await _step(2)
	player.global_position = _at(main, Vector2(300.0, 416.0))
	await _step(2)

	# 冲刺中按跳跃: 前冲跳跃, 冲刺不断
	await _double_tap("move_right")
	Input.action_press("jump")
	await _step(4)
	Input.action_release("jump")
	_check(player.is_airborne() and player.is_dashing() and player.state == Entity.State.JUMP and is_equal_approx(player.velocity.x, run),
		"DASH: the jump key while dashing is a running jump - airborne, still dashing at dash speed")
	var landed := await _until(func() -> bool: return not player.is_airborne(), 90)
	await _step(2)
	_check(landed and player.is_dashing() and player.state == Entity.State.MOVE and player.anim.animation == "dash" and is_equal_approx(player.velocity.x, run),
		"DASH: ...the dash survives the jump and carries on after landing while the key is held")
	# 前冲跳跃的空中按攻击: 还是空中攻击, 冲刺到此为止
	Input.action_press("jump")
	await _step(3)
	Input.action_release("jump")
	await _tap("attack")
	_check(player.anim.animation == "attack_air" and not player.is_dashing(), "DASH ATTACK: in the air, even while dashing, the attack key is the air attack - and it ends the dash")
	await _until(func() -> bool: return not player.is_airborne(), 90)
	Input.action_release("move_right")
	await _step(2)
	# 空中双击: 不起跑
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(3)
	await _double_tap("move_right")
	_check(player.is_airborne() and not player.is_dashing() and is_equal_approx(player.velocity.x, walk), "DASH: a double-tap in mid-air starts no dash")
	await _until(func() -> bool: return not player.is_airborne(), 90)
	Input.action_release("move_right")
	await _step(2)

	# ---- 跑攻
	player.global_position = _at(main, Vector2(400.0, 416.0))
	player.facing = 1
	var ogre := _spawn_monster(main, "ogre", Vector2(520, 416))
	ogre.max_hp = 5000
	ogre.hp = 5000
	await _step(2)
	var dmg := _damage(player, ogre, player.dash_attack)
	var hp0 := ogre.hp
	await _double_tap("move_right")
	var x_start := player.global_position.x
	await _tap("attack")
	_check(player.state == Entity.State.ATTACK and player.anim.animation == "attack_dash" and player._dash_hit and player._combo_step == -1 and not player.is_dashing() and player.battle.hazards.is_empty(),
		"DASH ATTACK: the attack key while dashing is the dash attack - its own animation, outside the combo, and the dash is over")
	var hit := await _until(func() -> bool: return ogre.hp < hp0, 20)
	_check(hit and ogre.hp == hp0 - dmg, "DASH ATTACK: it deals its own damage (hp %d -> %d)" % [hp0, ogre.hp])
	var over := await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)
	await _step(1)
	var lunged := player.global_position.x - x_start
	_check(over and player.state == Entity.State.MOVE and not player.is_dashing() and not player._dash_hit and player.anim.animation == "move" and is_equal_approx(player.velocity.x, walk)
		and lunged > 30.0 and lunged < 80.0,
		"DASH ATTACK: it lunges forward (%.0f px) and, once over, the player is merely walking although the key is still held - no new dash without a double-tap" % lunged)
	await _tap("attack")
	_check(player.anim.animation == "attack" and player._combo_step == 0 and not player._dash_hit, "DASH ATTACK: the next press after a dash attack starts the combo from hit 1 (the dash attack is not part of the chain)")
	await _step(40)
	Input.action_release("move_right")
	await _step(2)
	# 跑攻里按的攻击键: 缓冲着, 到了 cancel_from 从第一段打起(中间不回站立)
	player.global_position = _at(main, Vector2(400.0, 416.0))
	ogre.global_position = _at(main, Vector2(900.0, 416.0))   # 挪远: 这一下不挨打, 没有顿帧
	ogre.knockback = Vector2.ZERO
	await _step(2)
	await _double_tap("move_right")
	await _tap("attack")                 # 跑攻开始
	await _step(2)
	Input.action_press("attack")         # 跑攻还在播: 缓冲
	await _step(1)
	Input.action_release("attack")
	_check(player._attack_queued and player._dash_hit and player.state == Entity.State.ATTACK, "DASH ATTACK: an attack key pressed during the dash attack is buffered")
	var chained := await _until(func() -> bool: return player._combo_step == 0, 30)
	_check(chained and player.state == Entity.State.ATTACK and player.anim.animation == "attack" and not player._dash_hit and not player._attack_queued,
		"DASH ATTACK: ...and at cancel_from the combo starts from hit 1 without ever standing around")
	await _step(60)
	Input.action_release("move_right")
	await _step(2)

	# 跑攻里也能强制接技能
	var book := player.skills
	player.level = 30
	book.add_sp(600)
	var learned := true
	for id in ["rising_slash", "rising_slash", "rising_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash",
			"shockwave", "shockwave", "shockwave", "force_shockwave"]:
		learned = learned and book.learn(id, player.level)
	book.set_slot(0, "shockwave")
	_check(learned and book.is_forced("shockwave"), "DASH ATTACK: setup - Shockwave is learned together with its Force skill (bar slot 1)")
	player.global_position = _at(main, Vector2(400.0, 416.0))
	player.facing = 1
	player.mp = float(player.max_mp)
	var casts: Array = []
	player.skill_cast.connect(func(def: SkillDef, _rank: int, _healed: int) -> void: casts.append(def.id))
	await _step(80)   # 等 "SP +600" 飘走、上一段播完
	await _double_tap("move_right")
	await _tap("attack")                 # 跑攻开始
	await _step(2)
	Input.action_press("skill_1")        # 跑攻里按技能键: 缓冲
	await _step(1)
	Input.action_release("skill_1")
	_check(player._queued_skill != null and player._queued_skill.id == "shockwave" and casts.is_empty(), "DASH ATTACK: a skill key with Force learned, pressed during the dash attack, is buffered just like in the combo")
	var forced := true
	var waited := 0
	while waited < 40 and casts.is_empty():
		await _step(1)
		waited += 1
		forced = forced and player.state == Entity.State.ATTACK
	_check(casts == ["shockwave"] and forced and player._segments[0].skill == "shockwave" and not player._dash_hit and player._combo_step == -1 and player._queued_skill == null,
		"DASH ATTACK: at cancel_from the dash attack is cut short and the forced skill starts in that same frame (came out after %d more frames)" % waited)
	await _step(70)
	Input.action_release("move_right")
	await _step(2)

	# 冲刺中按攻击键不看指令: 学了升龙斩(↑ + 攻击键), 冲刺中点 ↑ 再按 J 出来的还是跑攻
	player.global_position = _at(main, Vector2(400.0, 416.0))
	player.mp = float(player.max_mp)
	casts.clear()
	await _step(20)
	await _double_tap("move_right")
	await _tap("move_up")
	await _tap("attack")
	_check(player._dash_hit and player.anim.animation == "attack_dash" and casts.is_empty(),
		"DASH ATTACK: the attack key while dashing is always the dash attack - a matching command (up + attack = Rising Slash) is not even checked")
	await _step(50)
	Input.action_release("move_right")
	await _step(2)

	# 冲刺中按跳跃键: 照旧先对指令。学了冲锋斩(→ + 跳跃键): 双击之后马上按空格是冲锋斩, 不是前冲跳跃
	_check(book.learn("charge_strike", player.level), "DASH: setup - Charge Strike (right + the jump key) is learned")
	await _step(80)
	player.global_position = _at(main, Vector2(400.0, 416.0))
	player.mp = float(player.max_mp)
	book._cooldowns.clear()
	casts.clear()
	await _double_tap("move_right")
	await _tap("jump")
	_check(casts == ["charge_strike"] and not player.is_airborne(), "DASH: the jump key during a dash still checks commands first - tap right twice, then Space is Charge Strike, not a running jump")
	await _step(60)
	Input.action_release("move_right")
	await _step(2)
	book.start_cooldown(SkillDB.skill("charge_strike"))
	player.mp = float(player.max_mp)
	await _double_tap("move_right")
	Input.action_press("jump")
	await _step(4)
	Input.action_release("jump")
	_check(casts.size() == 1 and player.is_airborne() and player.is_dashing(), "DASH: ...with that skill cooling down the jump key falls back to its job during a dash: the running jump")
	await _until(func() -> bool: return not player.is_airborne(), 90)
	Input.action_release("move_right")
	await _step(2)

	# 冲刺中照常能放技能; 放完不再冲刺
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	casts.clear()
	await _step(70)
	await _double_tap("move_right")
	_check(player.try_cast(0) and casts == ["shockwave"], "DASH: a skill can be cast while dashing as while walking")
	await _step(1)
	_check(player.state == Entity.State.ATTACK and not player.is_dashing(), "DASH: ...and the dash ends with the skill")
	await _step(70)
	Input.action_release("move_right")
	await _step(2)

	# 被打中: 冲刺结束; 硬直过了还按着方向也只是走路
	var weak := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.2, "knockback": 0.0})
	await _step(20)
	await _double_tap("move_right")
	player.take_hit(ogre, Hitbox.new(ogre, weak))
	await _step(1)
	_check(player.state == Entity.State.HURT and not player.is_dashing(), "DASH: getting hit ends the dash")
	await _step(20)   # 硬直 0.2 秒过去了
	_check(player.state == Entity.State.MOVE and not player.is_dashing() and is_equal_approx(player.velocity.x, walk), "DASH: ...and once the stun is over, the still-held key is just walking again")
	# 锁输入(切换房间): 冲刺结束
	await _double_tap("move_right")
	player.input_locked = true
	await _step(1)
	_check(not player.is_dashing() and player.state == Entity.State.IDLE, "DASH: locked input (changing room) ends the dash")
	player.input_locked = false
	Input.action_release("move_right")
	await _step(2)
	# 攻击动作里双击的不算: 动作完了还按着也只是走路
	await _tap("attack")                 # 第一段开始
	await _step(2)
	Input.action_press("move_right")     # 动作里的第一下
	await _step(1)
	Input.action_release("move_right")
	await _step(1)
	Input.action_press("move_right")     # 第二下, 按住
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 40)
	await _step(2)
	_check(player.state == Entity.State.MOVE and not player.is_dashing() and player.anim.animation == "move", "DASH: a double-tap made during an attack motion does not count - once the motion is over the held key is just walking")
	Input.action_release("move_right")
	await _step(2)
	# 重生把冲刺清掉
	await _double_tap("move_right")
	player.reset(player.global_position)
	_check(not player.is_dashing() and player._dash_tap.is_empty() and not player._dash_hit and player.state == Entity.State.IDLE, "DASH: respawning clears the dash and the tap record")
	Input.action_release("move_right")
	await _step(2)

	# 跑攻跟攻速、吃普攻加成(和连击 / 空中攻击一样): 基础精通 3 级(+7%)、专注 2 级(+2% 攻速)
	var plain: AttackDef = player.dash_attack
	for i in 3:
		book.learn("basic_mastery", player.level)
	for i in 2:
		book.learn("focus", player.level)
	var boosted: AttackDef = player.dash_attack
	_check(plain.damage == 16 and boosted != plain and boosted.damage == 17 and is_equal_approx(boosted.duration, 0.45 / 1.02) and is_equal_approx(boosted.active_from, 0.08 / 1.02)
		and is_equal_approx(boosted.cancel_from, 0.2 / 1.02) and is_equal_approx(boosted.lunge, 420.0 * 1.02) and is_equal_approx(boosted.speed, 1.02),
		"DASH ATTACK: like the other basic attacks the dash attack follows attack speed (a shorter motion, a faster lunge) and the basic attack bonus (damage %d -> %d)" % [plain.damage, boosted.damage])
	await _drop(main)

	# ---- 地牢里的说明面板: 跑攻并在连击那一行(不加行: 面板本来就已经挨到横幅了, 也不变宽)
	main = await _spawn_main()
	hud = main.get_node("HUD")
	var help := _help_texts(hud)
	var help_panel: Control = hud._help.get_parent()
	await _step(1)
	_check(help.has("Combo      J x3: the last hit knocks down          Dash attack      J while dashing") and help.size() == 11 and help_panel.get_global_rect().end.y <= 306.0
		and help_panel.get_global_rect().end.x <= 606.0,
		"DASH: the dungeon's help panel explains the dash attack on the combo line - title + subtitle + 9 lines as before, and no wider (bottom y %.0f, right x %.0f)" % [help_panel.get_global_rect().end.y, help_panel.get_global_rect().end.x])
	await _drop(main)

	# ---- 人物不会冲刺(配置里没有 basic.dash): 双击只是走路, 说明面板不提
	SkillDB._reset()
	SkillDB._parse({"basic": {"ground": [{}], "air": {}}, "skills": [ok_skill]})
	SkillDB._loaded = true
	main = await _spawn_main()
	_pacify(main)
	player = _player(main)
	player.global_position = _at(main, Vector2(400.0, 416.0))
	await _step(2)
	await _double_tap("move_right")
	await _step(4)
	_check(player.dash_attack == null and not player.is_dashing() and player.anim.animation == "move" and is_equal_approx(player.velocity.x, player.move_speed),
		"DASH: with no basic.dash in the config a double-tap is just walking")
	Input.action_release("move_right")
	help = _help_texts(main.get_node("HUD"))
	_check(help.has("Combo      J x1: the last hit knocks down"), "DASH: ...and the help panel then says nothing about a dash attack")
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()

	# ---- 城镇: 第一行写着连按两下 = 冲刺(中文也是), 面板还是 6 行、不压门牌、不变宽; 城镇里也能冲刺
	main = await _spawn()
	hud = main.get_node("HUD")
	player = _player(main)
	var texts := _help_texts(hud)
	var panel: Control = hud._help.get_parent()
	_check(texts.has("Move      WASD / ↑←↓→ (x2 = dash)        Jump  Space        Attack  J  (x3 = combo)") and texts.size() == 8, "DASH: the town's help panel mentions the dash on its first line and still has only 6 lines (title + subtitle + 6)")
	_check(is_equal_approx(panel.global_position.x, 16.0) and panel.get_global_rect().end.y <= 256.0 and panel.get_global_rect().end.x <= 612.0,
		"DASH: the town's help panel with the dash note still clears the gate signs and is no wider than before (bottom y %.0f, right x %.0f)" % [panel.get_global_rect().end.y, panel.get_global_rect().end.x])
	await _double_tap("move_right")
	await _step(3)
	_check(player.is_dashing() and player.anim.animation == "dash", "DASH: the player can dash in town as well (attacks work there too)")
	Input.action_release("move_right")
	I18n.set_locale("zh_CN")
	await _step(2)
	texts = _help_texts(hud)
	await _step(1)
	_check(texts.has("移动      WASD / ↑←↓→ (连按 2 下 = 冲刺)        跳跃  空格        攻击  J  (连按 3 下 = 连击)") and texts.size() == 8
		and panel.get_global_rect().end.y <= 256.0 and panel.get_global_rect().end.x <= 598.0,
		"DASH: the line follows the language (zh_CN: 连按 2 下 = 冲刺) and the panel still clears the gate signs (bottom y %.0f, right x %.0f)" % [panel.get_global_rect().end.y, panel.get_global_rect().end.x])
	I18n.set_locale("en")
	await _step(2)
	await _drop(main)

# ---------------------------------------------------------------- 强制取消 / 霸体
## 强制是技能树里的一种技能(type 是 force): 学了它, 被强制的技能就能在普攻的一段后面直接接出来(取消普攻);
## 霸体在技能表和怪物表里(armor): 挨打照样掉血, 但动作不停——不顿帧、不硬直、不击退、不击飞
func _test_cancel_armor() -> void:
	# ---- 配置(真正的表)
	SkillDB.ensure_loaded()
	MonsterDB.ensure_loaded()
	var force := SkillDB.skill("force_shockwave")
	var wave := SkillDB.skill("shockwave")
	_check(SkillDB.errors.is_empty() and force != null and force.type == SkillDef.Type.FORCE and force.force_skill == "shockwave" and force.max_rank == 1
		and force.requires == [{"id": "shockwave", "rank": 3}] and SkillDB.force_of("shockwave") == force and SkillDB.force_of("rising_slash") == null
		and SkillDB.type_name(force) == "Force Cancel",
		"FORCE CONFIG: a force skill is a skill of its own in the tree: it names the skill it forces and requires that skill at a rank")
	_check(wave.super_armor and SkillDB.skill("war_cry").super_armor and not SkillDB.skill("rising_slash").super_armor and not SkillDB.skill("frenzy").super_armor
		and SkillDB.attack(wave, 1).super_armor and not SkillDB.attack(SkillDB.skill("rising_slash"), 1).super_armor,
		"ARMOR CONFIG: a skill's \"armor\": true reaches the skill and the attack built from it; the others carry none")
	_check(MonsterDB.errors.is_empty() and MonsterDB.monster("ogre_boss").super_armor and MonsterDB.monster("ogre").attack.super_armor
		and not MonsterDB.monster("ogre").super_armor and not MonsterDB.monster("ogre_boss").attack.super_armor and not MonsterDB.monster("slime").super_armor,
		"ARMOR CONFIG: a monster is armored for good with \"armor\" on its entry, or only while it swings with \"armor\" on its attack")

	# ---- 写坏的强制 / 霸体会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	var atk := func(id: String, pos: Array, extra := {}) -> Dictionary:
		var raw := {"id": id, "name": id.capitalize(), "type": "attack", "icon": "res://icon.svg", "pos": pos,
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10}]}
		for k in extra:
			raw[k] = extra[k]
		return raw
	var frc := func(id: String, pos: Array, extra := {}) -> Dictionary:
		var raw := {"id": id, "name": id.capitalize(), "type": "force", "icon": "res://icon.svg", "pos": pos}
		for k in extra:
			raw[k] = extra[k]
		return raw
	SkillDB._reset()
	SkillDB._parse({
		"basic": {"ground": [{}], "air": {}},
		"skills": [
			atk.call("v_slash", [0, 0]),
			atk.call("v_badflag", [1, 0], {"armor": "yes"}),
			{"id": "v_cry", "name": "Cry", "type": "buff", "icon": "res://icon.svg", "pos": [2, 0], "time": 5, "stats": {"atk": 3}, "armor": true},
			{"id": "v_heal", "name": "Heal", "type": "buff", "icon": "res://icon.svg", "pos": [3, 0], "heal": 20, "armor": true},
			{"id": "v_iron", "name": "Iron", "type": "passive", "icon": "res://icon.svg", "pos": [4, 0], "stats": {"atk": 1}, "armor": true},
			frc.call("v_ok", [0, 1], {"skill": "v_slash", "requires": [{"id": "v_slash", "rank": 1}]}),
			frc.call("v_ok_buff", [1, 1], {"skill": "v_cry", "requires": [{"id": "v_cry", "rank": 1}]}),
			frc.call("v_nosuch", [2, 1], {"skill": "no_such"}),
			frc.call("v_nokey", [3, 1], {"requires": [{"id": "v_slash", "rank": 1}]}),
			frc.call("v_passive", [4, 1], {"skill": "v_iron", "requires": [{"id": "v_iron", "rank": 1}]}),
			frc.call("v_force", [0, 2], {"skill": "v_ok"}),
			frc.call("v_noreq", [1, 2], {"skill": "v_slash"}),
			frc.call("v_twice", [2, 2], {"skill": "v_slash", "max_rank": 2, "requires": [{"id": "v_slash", "rank": 1}], "command": "↓+attack"}),
		],
	})
	SkillDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := SkillDB.errors
	# str(报错列表) 里的引号是转义过的, 带引号的字样要一条一条数
	var tally := func(fragment: String) -> int:
		var n := 0
		for e in bad:
			n += 1 if e.contains(fragment) else 0
		return n
	_check(bad.size() == 11 and _reports(bad, "v_badflag' 的 armor 只能是 true / false") and _reports(bad, "带 armor(霸体)的增益要有 stats 和 time") and not _reports(bad, "v_iron' 里有不认识的字段")
		and _reports(bad, "要强制的技能 'no_such' 不存在") and str(bad).count("强制技能要有 skill") == 1 and not _reports(bad, "要强制的技能 '' 不存在")
		and str(bad).count("只能强制主动技能") == 2 and _reports(bad, "强制技能要把 'v_slash' 写进 requires") and _reports(bad, "强制技能只有 1 级")
		and _reports(bad, "强制技能自己放不出来, 不能配指令") and tally.call("强制的是同一个技能 'v_slash'") == 2,
		"FORCE / ARMOR VALIDATION: every broken force skill is reported once (no skill named, unknown / non-active skill, not in its own prerequisites, more than one rank, a command, two sharing a skill), so is a bad armor flag (%d)" % bad.size())
	_check(not SkillDB.skill("v_badflag").super_armor and not SkillDB.skill("v_heal").super_armor and SkillDB.skill("v_cry").super_armor
		and SkillDB.skill("v_twice").max_rank == 1 and not SkillDB.skill("v_twice").has_command() and SkillDB.force_of("v_slash") != null
		and SkillDB.force_of("v_cry") != null and SkillDB.force_of("v_cry").id == "v_ok_buff",
		"FORCE / ARMOR VALIDATION: broken values fall back to usable ones (no armor, one rank, no command); well-formed force skills are kept")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and SkillDB.ids().has("force_shockwave"), "FORCE VALIDATION: the real config loads again after the broken one")
	force = SkillDB.skill("force_shockwave")   # 重读之后是新的对象
	wave = SkillDB.skill("shockwave")
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "m_ok", "name": "Ok", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10, "armor": true, "attack": {"box": [10, 0, 92, 150], "armor": true}},
		{"id": "m_bad", "name": "Bad", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10, "armor": "yes", "attack": {"box": [10, 0, 92, 150], "armor": 1}},
	]})
	MonsterDB._loaded = true
	var mbad := MonsterDB.errors
	_check(mbad.size() == 2 and _reports(mbad, "怪物 'm_bad' 的 armor 只能是 true / false") and _reports(mbad, "m_bad' 的 attack 的 armor 只能是 true / false")
		and not MonsterDB.monster("m_bad").super_armor and not MonsterDB.monster("m_bad").attack.super_armor
		and MonsterDB.monster("m_ok").super_armor and MonsterDB.monster("m_ok").attack.super_armor,
		"ARMOR VALIDATION: a monster's armor flags must be true / false (%d reported); good ones are kept" % mbad.size())
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and MonsterDB.ids().has("ogre_boss"), "ARMOR VALIDATION: the real table loads again after the broken one")

	# ---- 技能书: 强制技能和被动一样, 学了就生效、放不上技能栏
	var book := SkillBook.new()
	book.sp_total = 300
	for id in ["rising_slash", "rising_slash", "rising_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "shockwave", "shockwave", "shockwave"]:
		book.learn(id, 30)
	_check(book.rank("shockwave") == 3 and not book.is_forced("shockwave") and not book.set_slot(0, "force_shockwave"),
		"FORCE BOOK: a force skill cannot go on the skill bar, and its skill is not forced until the force skill is learned")
	_check(not book.learn("force_shockwave", 9) and book.learn("force_shockwave", 10) and book.is_forced("shockwave") and not book.is_forced("rising_slash")
		and not book.learn("force_shockwave", 30) and book.why_not_learn("force_shockwave", 30) == "Already at max rank",
		"FORCE BOOK: learning it (it needs the character's level) makes its skill forced; it has a single rank")
	_check(book.why_not_forget("shockwave") == "Needed by Force - Shockwave" and not book.forget("shockwave"),
		"FORCE BOOK: while the force skill is learned, the forced skill cannot drop below its requirement")
	_check(book.forget("force_shockwave") and not book.is_forced("shockwave") and book.forget("shockwave") and book.rank("shockwave") == 2,
		"FORCE BOOK: forgetting the force skill gives that freedom back")

	# ---- 人物: 普攻的一段里按键 -> 到了 cancel_from 强制取消普攻、同一帧接出技能
	var main := await _spawn_main()
	_pacify(main)
	var player := _player(main)
	player.level = 30
	book = player.skills
	book.add_sp(600)
	for id in ["rising_slash", "rising_slash", "rising_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "shockwave", "shockwave", "shockwave"]:
		book.learn(id, player.level)
	book.set_slot(0, "shockwave")
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	await _step(2)
	var casts: Array = []
	player.skill_cast.connect(func(def: SkillDef, _rank: int, _healed: int) -> void: casts.append(def.id))

	# 没学强制: 普攻里按技能键什么都不发生(老样子)
	await _tap("attack")                                  # 第 0 帧: 第一段开始
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(40)
	_check(casts.is_empty() and player.state != Entity.State.ATTACK and player._queued_skill == null,
		"FORCE: until the force skill is learned, a skill key pressed during a basic hit still does nothing")
	await _step(40)   # 等连击过期
	# 学了强制: 按下的键先缓冲, 这一段到了 cancel_from(0.22 秒 = 第 14 帧)同一帧换成技能
	book.learn("force_shockwave", player.level)
	player.mp = float(player.max_mp)
	var mp0: float = player.mp
	await _tap("attack")                                  # 第 0 帧: 第一段开始
	Input.action_press("skill_1")                         # 第 2 帧: 还在挥, 先缓冲
	await _step(1)
	Input.action_release("skill_1")
	_check(player._queued_skill == wave and not player._attack_queued and player._segments[0].skill == "" and casts.is_empty(),
		"FORCE: the skill key pressed mid-swing is buffered - nothing comes out yet")
	var stayed := true
	var frames := 0
	while frames < 60 and player._segments[0].skill == "":
		await _step(1)
		frames += 1
		stayed = stayed and player.state == Entity.State.ATTACK
	_check(casts == ["shockwave"] and stayed and frames == 12 and is_equal_approx(player.attack_time, 0.0) and player._queued_skill == null
		and player._combo_step == -1 and player.anim.frame == 0 and player.mp < mp0 and book.cooldown_left("shockwave") > 8.0,
		"FORCE: at cancel_from (0.22 s = the 14th frame) the basic hit is cut short and the skill starts in that same frame - never a frame of standing around, the motion restarts, MP and cooldown as usual (came out after %d more frames)" % frames)
	await _step(70)   # 震地波 0.55 秒
	# 面前有靶子: 普攻这一下先打中, 然后是技能; 连击的第二段不会出来
	var ogre := _spawn_monster(main, "ogre", Vector2(450, 416))
	ogre.max_hp = 3000
	ogre.hp = 3000
	var order: Array = []
	ogre.hit_taken.connect(func(_t: Entity, _a: Entity, h: Hitbox) -> void: order.append(h.def.skill))
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	await _step(3)
	var hp0 := ogre.hp
	var dmg0 := _damage(player, ogre, player.basic_combo[0])
	var dmg_wave := _damage(player, ogre, SkillDB.attack(wave, 3, player.skill_damage_scale()))
	await _tap("attack")
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(120)
	_check(order == ["", "shockwave"] and casts == ["shockwave", "shockwave"] and ogre.hp == hp0 - dmg0 - dmg_wave,
		"FORCE: with a target in reach the basic hit lands first, then the skill follows - hit 2 of the combo never comes out (hp %d -> %d)" % [hp0, ogre.hp])
	# 技能在冷却: 不缓冲, 缓冲的攻击键照常接下一段
	book._cooldowns.clear()
	book.start_cooldown(wave)
	var n0 := casts.size()
	await _tap("attack")
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	_check(player._queued_skill == null and player._attack_queued, "FORCE: a skill that cannot come out right now (cooling down) is not buffered - the attack key keeps its normal job")
	var chained := await _until(func() -> bool: return player._combo_step == 1, 60)
	_check(chained and casts.size() == n0 and player.anim.animation == "attack_2", "FORCE: ...so the buffered attack key still chains into hit 2")
	await _step(90)
	# 最近的按下优先: 先按了技能又按攻击键 -> 接下一段
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	await _tap("attack")
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	_check(player._queued_skill == null and player._attack_queued, "FORCE: the newest press wins - an attack key after the skill key replaces the buffered skill")
	chained = await _until(func() -> bool: return player._combo_step == 1, 60)
	_check(chained and casts.size() == n0, "FORCE: ...and the combo carries on with hit 2")
	await _step(90)
	# 指令 + 强制: 普攻里点 ↓ 再按跳跃键 = 震地波(平时普攻里按跳跃什么都不发生)
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	n0 = casts.size()
	await _tap("attack")
	await _tap("move_down")
	await _tap("jump")
	var casted := await _until(func() -> bool: return casts.size() > n0, 60)
	_check(casted and casts.back() == "shockwave" and not player.is_airborne() and player._combo_step == -1,
		"FORCE: a command works the same way - tap down, then the jump key in the middle of a basic hit brings out Shockwave")
	await _step(70)
	# 连击的最后一段里也能接
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	n0 = casts.size()
	var pressed := 0
	while player._combo_step < 2 and pressed < 20:
		Input.action_press("attack")
		await _step(1)
		Input.action_release("attack")
		await _step(2)
		pressed += 1
	_check(player._combo_step == 2 and player.state == Entity.State.ATTACK and player.anim.animation == "attack_3", "FORCE: setup - the third hit of the combo is swinging")
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	casted = await _until(func() -> bool: return casts.size() > n0, 60)
	_check(casted and player._segments[0].skill == "shockwave" and player._combo_step == -1, "FORCE: the last hit of the combo can be cut short the same way, at its own cancel_from")
	await _step(70)
	# 还没到 cancel_from 就被打中: 缓冲扔掉
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	n0 = casts.size()
	var weak := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.2, "knockback": 0.0})
	await _tap("attack")
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	_check(player._queued_skill == wave, "FORCE: setup - the skill is buffered")
	player.take_hit(ogre, Hitbox.new(ogre, weak))
	await _step(1)
	_check(player.state == Entity.State.HURT and player._queued_skill == null, "FORCE: getting hit before the cancel moment throws the buffered skill away")
	await _step(40)
	_check(casts.size() == n0 and player.state != Entity.State.ATTACK, "FORCE: ...nothing comes out after the stun")
	# 锁输入 / 重生: 缓冲清掉
	await _tap("attack")
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	player.input_locked = true
	await _step(1)
	var locked_clear: bool = player._queued_skill == null
	player.input_locked = false
	await _step(70)
	await _tap("attack")
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	var buffered: bool = player._queued_skill == wave
	player.reset(player.global_position)
	_check(locked_clear and buffered and player._queued_skill == null and casts.size() == n0,
		"FORCE: locked input (changing room) and respawning both throw the buffered skill away (%d casts so far)" % casts.size())
	# 接技能的时候按着方向: 转过身再放
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	n0 = casts.size()
	player.facing = 1
	await _tap("attack")
	Input.action_press("move_left")
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	casted = await _until(func() -> bool: return casts.size() > n0, 60)
	Input.action_release("move_left")
	_check(casted and player.facing == -1, "FORCE: holding a direction when the skill comes out turns the player around first, like chaining does")
	await _step(70)
	# try_cast 还是"现在放": 攻击动作里照样拒绝; 技能自己的动作里按的键不缓冲
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	n0 = casts.size()
	player.start_attack(player.basic_combo[0])
	_check(not player.try_cast(0) and player.state == Entity.State.ATTACK and player._segments[0].skill == "",
		"FORCE: try_cast() still means \"cast now\" - it refuses in the middle of an attack; only the buffered key press force-cancels")
	await _step(70)
	player.try_cast(0)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	_check(player._segments[0].skill == "shockwave" and not player._attack_queued and player._queued_skill == null,
		"FORCE: nothing is buffered during a skill's own motion - one skill does not cancel into another")
	await _step(80)
	_check(player.state != Entity.State.ATTACK and player.anim.animation == "idle" and casts.size() == n0 + 1, "FORCE: ...so nothing else comes out when the skill ends")
	await _drop(main)

	# ---- 指令的最后一键是攻击键(换一份配置): 没学强制 / 放不出来时退回"接下一段"
	SkillDB._reset()
	SkillDB._parse({
		"basic": {"ground": [{}, {}, {}], "air": {}},
		"skills": [
			{"id": "c_slash", "name": "Slash", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "mp": 1, "cooldown": 2, "command": "↑+attack",
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 30}]},
			{"id": "c_force", "name": "Force", "type": "force", "icon": "res://icon.svg", "pos": [1, 0], "req_sp": 1, "skill": "c_slash", "requires": [{"id": "c_slash", "rank": 1}]},
		],
	})
	SkillDB._loaded = true
	_check(SkillDB.errors.is_empty() and SkillDB.basic_steps().size() == 3, "FORCE: setup - a config with a skill whose command ends in the attack key, and a force skill for it  [%s]" % str(SkillDB.errors))
	main = await _spawn_main()
	_pacify(main)
	player = _player(main)
	book = player.skills
	book.sp_total = 10
	book.learn("c_slash", 1)
	casts = []
	var fails: Array = []
	player.skill_cast.connect(func(def: SkillDef, _rank: int, _healed: int) -> void: casts.append(def.id))
	player.skill_failed.connect(func(def: SkillDef, why: String) -> void: fails.append([def.id, why]))
	# 没学强制: 普攻里 ↑ + 攻击键 = 接下一段
	await _tap("attack")
	await _tap("move_up")
	await _tap("attack")
	chained = await _until(func() -> bool: return player._combo_step == 1, 60)
	_check(chained and casts.is_empty(), "FORCE: without the force skill learned, up + attack during a basic hit just chains into hit 2 (the key keeps its normal job)")
	await _step(80)
	# 学了强制: 同样的输入 = 取消普攻接技能
	book.learn("c_force", 1)
	await _tap("attack")
	await _tap("move_up")
	await _tap("attack")
	casted = await _until(func() -> bool: return not casts.is_empty(), 60)
	_check(casted and casts == ["c_slash"] and player._segments[0].skill == "c_slash" and player._combo_step == -1,
		"FORCE: with it learned the same input cuts the basic hit short and brings out the skill")
	await _step(60)
	# 冷却中: 退回接下一段, 不报
	await _tap("attack")
	await _tap("move_up")
	await _tap("attack")
	chained = await _until(func() -> bool: return player._combo_step == 1, 60)
	_check(chained and casts == ["c_slash"] and fails.is_empty(), "FORCE: while the skill cools down the command key falls back to the combo chain, without a message")
	await _step(80)
	# MP 不够: 也一样
	player.mp = 0.0
	book._cooldowns.clear()
	await _tap("attack")
	await _tap("move_up")
	await _tap("attack")
	chained = await _until(func() -> bool: return player._combo_step == 1, 60)
	_check(chained and casts == ["c_slash"] and fails.is_empty(), "FORCE: without the MP for it the key falls back too - the basic hit is not cut short for nothing")
	await _step(60)
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	wave = SkillDB.skill("shockwave")

	# ---- 霸体: 怪物
	main = await _spawn_main()
	_pacify(main)
	player = _player(main)
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	await _step(2)
	var boss := _spawn_monster(main, "ogre_boss", Vector2(450, 416))
	boss.max_hp = 3000
	boss.hp = 3000
	boss.drop_table = ""
	boss.exp = 0
	await _step(3)
	var taken := [0]
	boss.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: taken[0] += 1)
	hp0 = boss.hp
	var x0 := boss.global_position.x
	var dmg := _damage(player, boss, player.basic_combo[2])   # 第三段, 平时把目标挑飞
	boss.take_hit(player, Hitbox.new(player, player.basic_combo[2]))
	_check(boss.has_super_armor() and boss.hp == hp0 - dmg and taken[0] == 1 and boss.state != Entity.State.HURT and boss.anim.animation != "hurt"
		and not boss.is_airborne() and boss.knockback == Vector2.ZERO and boss.hitstop == 0.0,
		"ARMOR: a super-armored monster (the boss) takes the launching hit's damage and reports it, but is not stunned, knocked back or launched")
	_check(boss._flash == 1.0 and boss._flash_mat.get_shader_parameter("flash_color") == Entity.ARMOR_COLOR and float(boss._flash_mat.get_shader_parameter("glow")) > 0.1,
		"ARMOR: it flashes yellow instead of white, and wears a yellow glow while armored")
	await _step(30)
	_check(is_equal_approx(boss.global_position.x, x0) and boss.state != Entity.State.HURT and taken[0] == 1, "ARMOR: ...and it does not budge afterwards")
	# 出招时才霸体的怪: 挥到一半挨打, 这一招照常打出来; 出完招就恢复成能被打断
	var swing := _spawn_monster(main, "ogre", Vector2(1000, 560))
	swing.max_hp = 3000
	swing.hp = 3000
	await _step(2)
	_check(not swing.has_super_armor() and swing.start_attack(swing.attack) and swing.has_super_armor(),
		"ARMOR: a monster whose attack carries armor is armored only while that attack is running")
	var hp1 := swing.hp
	var dmg1 := _damage(player, swing, player.basic_combo[0])
	swing.take_hit(player, Hitbox.new(player, player.basic_combo[0]))
	_check(swing.hp == hp1 - dmg1 and swing.state == Entity.State.ATTACK and swing.attack_def != null and swing.hitstop == 0.0 and swing.knockback == Vector2.ZERO,
		"ARMOR: a hit in the middle of its armored swing costs HP and nothing else")
	var opened := await _until(func() -> bool: return not _strikes_of(swing).is_empty(), 40)
	_check(opened and swing.state == Entity.State.ATTACK and float(swing._flash_mat.get_shader_parameter("glow")) > 0.1,
		"ARMOR: ...the swing goes on, its hitbox opens on time, and the glow shows while it lasts")
	await _step(50)   # 0.7 秒的动作播完
	_check(not swing.has_super_armor() and swing.state != Entity.State.ATTACK and float(swing._flash_mat.get_shader_parameter("glow")) == 0.0, "ARMOR: when the swing is over the armor and the glow go with it")
	swing.take_hit(player, Hitbox.new(player, player.basic_combo[0]))
	_check(swing.state == Entity.State.HURT and swing.knockback != Vector2.ZERO and swing.hitstop > 0.0 and swing._flash_mat.get_shader_parameter("flash_color") == Color.WHITE,
		"ARMOR: outside its attack the same hit stuns it again, with a white flash")
	await _step(30)
	# 霸体挡不住致命的一下
	boss.hp = 1
	boss.take_hit(player, Hitbox.new(player, _lethal_def()))
	_check(boss.is_dead(), "ARMOR: super armor does not save it from a killing blow")
	await _step(80)   # 等尸体淡掉

	# ---- 霸体: 人物(带霸体的技能 / 增益)
	book = player.skills
	player.level = 30
	book.add_sp(600)
	for id in ["rising_slash", "rising_slash", "rising_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "shockwave", "shockwave", "shockwave", "war_cry"]:
		book.learn(id, player.level)
	book.set_slot(0, "shockwave")
	book.set_slot(1, "war_cry")
	var slime := _spawn_monster(main, "slime", Vector2(440, 416))
	slime.max_hp = 500
	slime.hp = 500
	slime.facing = -1
	var sturdy := AttackDef.make({"damage": 1, "hitstop": 0.05, "stun": 0.3, "knockback": 200, "launch": 300})
	var sdmg := _damage(slime, player, sturdy)
	player.mp = float(player.max_mp)
	var php := player.hp
	_check(not player.has_super_armor() and player.try_cast(0) and player.has_super_armor(), "ARMOR: casting a skill with armor arms the player for the cast")
	player.take_hit(slime, Hitbox.new(slime, sturdy))
	_check(player.state == Entity.State.ATTACK and player._segments[0].skill == "shockwave" and player.hp == php - sdmg and player.knockback == Vector2.ZERO
		and not player.is_airborne() and player.hitstop == 0.0 and player._flash_mat.get_shader_parameter("flash_color") == Entity.ARMOR_COLOR,
		"ARMOR: ...a hit during the cast costs HP and nothing else - no stun, no knockback, no launch, the skill is not cancelled")
	var shp := slime.hp
	await _step(40)
	_check(slime.hp == shp - _damage(player, slime, SkillDB.attack(wave, 3, player.skill_damage_scale())) and player.state != Entity.State.ATTACK and not player.has_super_armor(),
		"ARMOR: ...the skill still lands, and the armor is over with the cast")
	player.take_hit(slime, Hitbox.new(slime, sturdy))
	_check(player.state == Entity.State.HURT and player.knockback != Vector2.ZERO and player.is_airborne(), "ARMOR: outside the cast the same hit stuns and launches the player as before")
	# 被挑飞的落地之后要倒地、起身才恢复(见 _test_knockdown): 等他站起来
	await _until(func() -> bool: return player.state == Entity.State.IDLE, 150)
	player.global_position = _at(main, Vector2(400, 416))
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	php = player.hp
	_check(player.try_cast(1) and player.buffs()["war_cry"]["armor"] == true and player.has_super_armor(), "ARMOR: a buff with armor arms the player as soon as it is cast")
	await _step(30)   # 施放动作播完
	_check(player.state != Entity.State.ATTACK and player.has_super_armor() and float(player._flash_mat.get_shader_parameter("glow")) > 0.1,
		"ARMOR: ...and keeps him armored, glowing, for as long as the buff runs")
	player.take_hit(slime, Hitbox.new(slime, sturdy))
	_check(player.state != Entity.State.HURT and player.hp == php - sdmg and player.knockback == Vector2.ZERO, "ARMOR: under the buff a hit costs HP and nothing else")
	# 霸体里挨打, 普攻连击不归零
	await _step(5)
	await _tap("attack")                                  # 第一段
	player.take_hit(slime, Hitbox.new(slime, sturdy))
	await _step(1)
	_check(player.state == Entity.State.ATTACK and player._combo_step == 0 and player.anim.animation == "attack",
		"ARMOR: a hit taken through super armor does not interrupt the basic combo or reset it")
	await _step(40)
	# 增益到时间: 霸体跟着没了
	player._buffs["war_cry"]["left"] = 0.05
	await _step(6)
	_check(player.buffs().is_empty() and not player.has_super_armor(), "ARMOR: when the buff runs out the armor goes with it")
	player.take_hit(slime, Hitbox.new(slime, sturdy))
	_check(player.state == Entity.State.HURT and player.knockback != Vector2.ZERO, "ARMOR: ...and the same hit stuns again")
	await _step(60)
	await _drop(main)

	# ---- 界面: 技能树里的强制技能、提示框里的强制和霸体
	main = await _spawn()
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	player = _player(main)
	player.level = 30
	book = player.skills
	book.add_sp(600)
	for id in ["rising_slash", "rising_slash", "rising_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "shockwave", "shockwave", "shockwave", "war_cry"]:
		book.learn(id, player.level)
	await _press("toggle_skills")
	await _step(4)
	var fs: SkillSlot = skills_ui.tree_slot("force_shockwave")
	var center := func(view: Control) -> Vector2:
		return view.get_global_rect().get_center()
	_check(fs.look == SkillSlot.Look.READY and fs.can_plus, "FORCE UI: with its skill at the required rank the force skill lights up, ready to learn")
	await _mouse_move(center.call(skills_ui.tree_slot("shockwave")))
	var rows := _tooltip_rows(skills_ui)
	_check(rows.get("Force Cancel") == "Not learned" and rows.get("Super Armor") == "while casting" and skills_ui._tt_kind.text == "Active Attack · Lv.3/10",
		"FORCE UI: the forced skill's tooltip says whether its force skill is learned, and that it is armored while casting")
	await _mouse_click(fs.get_global_rect().position + SkillSlot.PLUS.get_center())
	await _mouse_move(center.call(skills_ui.tree_slot("shockwave")))
	rows = _tooltip_rows(skills_ui)
	_check(book.rank("force_shockwave") == 1 and book.is_forced("shockwave") and fs.look == SkillSlot.Look.LEARNED and not fs.can_plus
		and rows.get("Force Cancel") == "Learned" and skills_ui._tree._links.has({"from": "shockwave", "to": "force_shockwave", "met": true}),
		"FORCE UI: clicking + learns it (one rank, then MAX); the slot, the tooltip and the link to its skill follow")
	await _mouse_move(center.call(fs))
	rows = _tooltip_rows(skills_ui)
	_check(skills_ui._tt_name.text == "Force - Shockwave" and skills_ui._tt_kind.text == "Force Cancel · Lv.MAX" and rows.get("Cancels into") == "Shockwave"
		and skills_ui._tt_hint.text == "Force: works as soon as you learn it", "FORCE UI: the force skill's own tooltip names the skill it cancels into")
	await _mouse_drag(center.call(fs), center.call(skills_ui.bar_slot(5)))
	_check(book.slot_skill(5) == "", "FORCE UI: a force skill cannot be dragged onto the skill bar")
	await _mouse_move(center.call(skills_ui.tree_slot("war_cry")))
	rows = _tooltip_rows(skills_ui)
	_check(rows.get("Super Armor") == "while it lasts", "ARMOR UI: an armored buff's tooltip says the armor lasts as long as the buff")
	I18n.set_locale("zh_CN")
	await _step(2)
	await _mouse_move(center.call(fs))
	rows = _tooltip_rows(skills_ui)
	var kind_zh: String = skills_ui._tt_kind.text
	await _mouse_move(center.call(skills_ui.tree_slot("shockwave")))
	var rows_zh := _tooltip_rows(skills_ui)
	_check(kind_zh == "强制 · Lv.MAX" and rows.get("强制接出") == "震地波" and rows_zh.get("强制") == "已学" and rows_zh.get("霸体") == "施放期间",
		"FORCE / ARMOR UI: the tooltips follow the language")
	I18n.set_locale("en")
	await _step(2)
	await _drop(main)

# ---------------------------------------------------------------- 倒地 / 起身
## 被挑飞的落地之后倒地、被击倒的当场倒下(攻击段的 down; 击飞又没写 down 的按默认时间); 倒地时照样能被打, 挑飞的重新挑起;
## 躺够了起来, 起身期间无敌; 倒地 / 起身里动不了手; 配置的 down 会校验; HUD 和技能提示框写出来
func _test_knockdown() -> void:
	# ---- 配置(真正的表)
	SkillDB.ensure_loaded()
	MonsterDB.ensure_loaded()
	var steps := SkillDB.basic_steps()
	var rising := SkillDB.skill("rising_slash")
	var exec := SkillDB.skill("execution")
	_check(is_equal_approx(AttackDef.DEFAULT_DOWN, 0.8) and steps[0].down == 0.0 and steps[0].down_time() == 0.0 and steps[1].down_time() == 0.0
		and is_equal_approx(steps[2].down, 0.8) and is_equal_approx(steps[2].down_time(), 0.8)
		and SkillDB.basic_air().down == 0.0 and is_equal_approx(SkillDB.basic_air().down_time(), AttackDef.DEFAULT_DOWN),
		"DOWN CONFIG: a hit's down time is configured per hit; a launching hit without one knocks down for the default time, a plain hit never knocks down")
	_check(SkillDB.attack(rising, 1).down == 0.0 and is_equal_approx(SkillDB.attack(rising, 1).down_time(), AttackDef.DEFAULT_DOWN)
		and SkillDB.attack(exec, 1).launch == 0.0 and is_equal_approx(SkillDB.attack(exec, 1).down, 1.2) and is_equal_approx(SkillDB.attack(exec, 1).down_time(), 1.2),
		"DOWN CONFIG: a skill's hit reaches the attack it builds: Rising Slash launches (default down time), Execution fells without launching")
	_check(is_equal_approx(MonsterDB.monster("ogre_boss").attack.down, 1.0) and MonsterDB.monster("ogre").attack.down == 0.0
		and is_equal_approx(MonsterDB.monster("ogre").attack.down_time(), AttackDef.DEFAULT_DOWN) and MonsterDB.monster("slime").attack.down_time() == 0.0,
		"DOWN CONFIG: a monster's attack carries a down time the same way")
	_check(SkillDB.knockdown_text(rising) == "Launches" and SkillDB.knockdown_text(exec) == "Knocks down"
		and SkillDB.knockdown_text(SkillDB.skill("triple_slash")) == "" and SkillDB.knockdown_text(SkillDB.skill("shockwave")) == "",
		"DOWN CONFIG: the tooltip's knockdown line says whether a skill launches or fells; one that does neither gets no line")

	# ---- 写坏的 down 会被报出来, 写对的留着(直接喂一份坏数据, 不动真正的配置文件)
	var hit := func(extra: Dictionary) -> Dictionary:
		var h := {"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10}
		for k in extra:
			h[k] = extra[k]
		return h
	var atk := func(id: String, pos: Array, hits: Array, extra := {}) -> Dictionary:
		var raw := {"id": id, "name": id.capitalize(), "type": "attack", "icon": "res://icon.svg", "pos": pos, "hits": hits}
		for k in extra:
			raw[k] = extra[k]
		return raw
	SkillDB._reset()
	SkillDB._parse({
		"basic": {"ground": [{"down": "long"}, {"down": 0.5, "launch": 100}], "air": {"down": -1}},
		"skills": [
			atk.call("d_bad", [0, 0], [hit.call({"down": "x"})]),
			atk.call("d_neg", [1, 0], [hit.call({"down": [0.5, -1]})], {"max_rank": 3}),
			atk.call("d_ok", [2, 0], [hit.call({"down": [0.5, 0.25]})]),
		],
	})
	SkillDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := SkillDB.errors
	var ground := SkillDB.basic_steps()
	_check(bad.size() == 4 and _reports(bad, "basic.ground[0] 的 down 要是一个 >= 0 的数") and _reports(bad, "basic.air 的 down 要是一个 >= 0 的数")
		and _reports(bad, "技能 'd_bad' 的 hits[0] 的 down 要是一个数") and _reports(bad, "技能 'd_neg' 的 hits[0] 的 down 在 3 级的值 要是一个 >= 0 的数"),
		"DOWN VALIDATION: a down time that is not a non-negative number is reported wherever it is written (basic steps, the air attack, skill hits, a value going negative at a higher rank)  [%d] %s" % [bad.size(), str(bad)])
	_check(ground.size() == 2 and ground[0].down == 0.0 and is_equal_approx(ground[1].down, 0.5) and is_equal_approx(ground[1].down_time(), 0.5)
		and SkillDB.basic_air().down == 0.0 and SkillDB.skill("d_bad").hits[0]["down"].at(1) == 0.0 and is_equal_approx(SkillDB.attack(SkillDB.skill("d_ok"), 3).down, 1.0),
		"DOWN VALIDATION: a broken down time falls back to 0, well-formed ones are kept (rank by rank too)")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty(), "DOWN VALIDATION: the real config loads again after the broken one")
	exec = SkillDB.skill("execution")   # 重读之后是新的对象
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "m_down", "name": "Down", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10, "attack": {"box": [10, 0, 92, 150], "down": 0.75}},
		{"id": "m_bad", "name": "Bad", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10, "attack": {"box": [10, 0, 92, 150], "down": -0.5}},
	]})
	MonsterDB._loaded = true
	var mbad := MonsterDB.errors
	_check(mbad.size() == 1 and _reports(mbad, "怪物 'm_bad' 的 attack 的 down 要是一个 >= 0 的数") and is_equal_approx(MonsterDB.monster("m_down").attack.down, 0.75)
		and MonsterDB.monster("m_bad").attack.down == 0.0, "DOWN VALIDATION: so for a monster's attack  [%d] %s" % [mbad.size(), str(mbad)])
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "DOWN VALIDATION: the real monster table loads again after the broken one")
	# 怪物的场景要带着受击 / 死亡 / 倒地 / 起身的动画: 少了会报出来。现拼一个少了 get_up 的场景, 存到 user:// 下
	var frames := SpriteFrames.new()
	for animation in ["idle", "move", "attack", "hurt", "dead", "down"]:
		frames.add_animation(animation)
		frames.add_frame(animation, PlaceholderTexture2D.new())
	var root := Node2D.new()
	root.set_script(load("res://scripts/monster.gd"))
	var visual := Node2D.new()
	visual.name = "Visual"
	root.add_child(visual)
	visual.owner = root
	var sprite := AnimatedSprite2D.new()
	sprite.name = "Anim"
	sprite.sprite_frames = frames
	visual.add_child(sprite)
	sprite.owner = root
	var packed := PackedScene.new()
	packed.pack(root)
	root.free()
	var path := "user://tests_no_get_up.tscn"
	ResourceSaver.save(packed, path)
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [{"id": "m_scene", "name": "Scene", "scene": path, "hp": 10, "cost": 10}]})
	MonsterDB._loaded = true
	var mscene := MonsterDB.errors
	DirAccess.remove_absolute(path)
	_check(mscene.size() == 1 and _reports(mscene, "怪物 'm_scene': 场景 %s 里没有 'get_up' 这个动画" % path),
		"DOWN VALIDATION: a monster scene without the get-up animation is reported (hurt / dead / down are checked the same way)  [%d] %s" % [mscene.size(), str(mscene)])
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and MonsterDB.ids().has("ogre_boss"), "DOWN VALIDATION: the real monster table loads again after the broken scene")

	# ---- 击飞 -> 落地倒地 -> 起身(无敌) -> 站立
	var main := await _spawn_main()
	_pacify(main)
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var slime := _spawn_monster(main, "slime", Vector2(450, 416))
	slime.max_hp = 500
	slime.hp = 500
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	await _step(2)
	var taken := [0]
	slime.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: taken[0] += 1)
	var hp0 := slime.hp
	var dmg := _damage(player, slime, player.basic_combo[2])
	player.start_attack(player.basic_combo[2])            # 第三段(挑飞, 倒地 0.8 秒): 0.1 秒后判定生效
	var flew := await _until(func() -> bool: return slime.is_airborne(), 30)
	_check(flew and taken[0] == 1 and slime.hp == hp0 - dmg and slime.state == Entity.State.HURT and slime.anim.animation == "hurt"
		and is_equal_approx(slime._pending_down, 0.8) and not slime.is_invincible(),
		"DOWN: a launching hit sends the target flying (hurt in the air), remembering how long it will stay down")
	var lay := await _until(func() -> bool: return slime.state == Entity.State.DOWN, 90)
	_check(lay and not slime.is_airborne() and slime.anim.animation == "down" and slime.anim.frame == slime.anim.sprite_frames.get_frame_count("down") - 1
		and slime.is_disabled() and not slime.is_invincible() and slime.hurt_timer <= 0.8 and slime.hurt_timer > 0.6 and slime.knockback == Vector2.ZERO,
		"DOWN: when it lands it lies down (straight on the lying frame) for its down time, instead of getting right back up")
	_check(slime.bounds.size.y > 25.0 and is_equal_approx(slime.bounds.position.y, slime.global_position.y - slime._down_height),
		"DOWN: the box of a downed target stays as tall as it was before it fell (a lying body is too low to be hit otherwise)  [box %.0f px, lying sprite 17 px]" % slime.bounds.size.y)
	var rise := await _until(func() -> bool: return slime.state == Entity.State.GET_UP, 90)
	var rise_time := slime.hurt_timer
	await _step(5)
	_check(rise and is_equal_approx(rise_time, 0.4) and slime.is_invincible() and slime.is_disabled() and slime.anim.animation == "get_up"
		and float(slime._flash_mat.get_shader_parameter("alpha")) < 1.0,
		"DOWN: after its down time it gets up - invincible for exactly the get-up animation (4 frames at 10 fps = 0.4 s), blinking")
	var stood := await _until(func() -> bool: return slime.state == Entity.State.IDLE, 60)
	await _step(1)
	_check(stood and not slime.is_invincible() and not slime.is_disabled() and slime.anim.animation == "idle"
		and float(slime._flash_mat.get_shader_parameter("alpha")) == 1.0 and slime._pending_down == 0.0 and taken[0] == 1,
		"DOWN: once it is up the target stands normally again - no invincibility, no blink")
	# 不挑飞也不击倒的一下: 老样子, 硬直完就恢复, 中途不会倒地
	slime.take_hit(player, Hitbox.new(player, player.basic_combo[0]))
	var lay_again := [false]
	var up2 := await _until(func() -> bool:
		lay_again[0] = lay_again[0] or slime.state == Entity.State.DOWN
		return slime.state == Entity.State.IDLE, 40)
	_check(slime.state != Entity.State.DOWN and up2 and not lay_again[0], "DOWN: a hit that neither launches nor fells never puts the target down - it just recovers from the stun")

	# ---- 不挑飞、直接击倒(处刑): 当场躺下
	var fell := SkillDB.attack(exec, 1)
	slime.global_position = _at(main, Vector2(450, 416))
	slime.knockback = Vector2.ZERO
	await _step(2)
	hp0 = slime.hp
	slime.take_hit(player, Hitbox.new(player, fell))
	_check(slime.hp == hp0 - _damage(player, slime, fell) and slime.state == Entity.State.DOWN and not slime.is_airborne()
		and slime.anim.animation == "down" and slime.anim.frame == 0 and is_equal_approx(slime.hurt_timer, 1.2)
		and slime.knockback.length() > 0.0 and slime.hitstop > 0.0,
		"DOWN: a hit that fells without launching knocks the target down on the spot - the fall animation, its own down time, sliding with the knockback")
	# 倒地的目标照样能被打: 不挑飞的一下只掉血、在地上滑, 还躺着; 倒计时照走
	var n0: int = taken[0]
	await _step(8)   # 顿帧过去
	slime.global_position = _at(main, Vector2(450, 416))
	var left := slime.hurt_timer
	hp0 = slime.hp
	slime.take_hit(player, Hitbox.new(player, player.basic_combo[0]))
	_check(slime.state == Entity.State.DOWN and slime.hp == hp0 - _damage(player, slime, player.basic_combo[0]) and taken[0] == n0 + 1
		and slime.anim.animation == "down" and slime.knockback.length() > 0.0 and slime._flash_mat.get_shader_parameter("flash_color") == Color.WHITE,
		"DOWN: a plain hit on a downed target still deals damage, flashes white, reports the hit and slides it along the ground - but it stays down")
	await _step(8)   # 顿帧(4 帧)过去, 再走 4 帧
	_check(slime.state == Entity.State.DOWN and slime.hurt_timer <= left and slime.hurt_timer > left - 0.15,
		"DOWN: ...and the down timer keeps counting where it was (being hit does not restart it)  [%.2f -> %.2f]" % [left, slime.hurt_timer])
	var long_down := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.2, "knockback": 0.0, "down": 2.5})
	var short_down := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.2, "knockback": 0.0, "down": 0.3})
	slime.take_hit(player, Hitbox.new(player, long_down))
	var extended := is_equal_approx(slime.hurt_timer, 2.5) and slime.state == Entity.State.DOWN
	slime.take_hit(player, Hitbox.new(player, short_down))
	_check(extended and is_equal_approx(slime.hurt_timer, 2.5), "DOWN: a hit that fells for longer than the time left keeps the target down that long; one that fells for less does not shorten it")
	# 挑飞的一下: 倒地的目标重新被挑起, 落地再倒地
	slime.global_position = _at(main, Vector2(450, 416))
	slime.knockback = Vector2.ZERO
	await _step(2)
	slime.take_hit(player, Hitbox.new(player, player.basic_combo[2]))
	var picked_up := slime.state == Entity.State.HURT and slime.is_airborne() and slime.vz > 0.0 and is_equal_approx(slime._pending_down, 0.8)
	lay = await _until(func() -> bool: return slime.state == Entity.State.DOWN, 90)
	_check(picked_up and lay and slime.hurt_timer <= 0.8 and slime.hurt_timer > 0.6, "DOWN: a launching hit picks a downed target up again - it flies, lands and lies down for the full down time")
	# 倒地的史莱姆只有十几像素高, 普攻第一段的判定框从离地 14 像素开始: 包围盒不缩, 真打出去照样打得中
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	await _step(2)
	hp0 = slime.hp
	var dealt0 := battle.hits_dealt
	player.start_attack(player.basic_combo[0])
	var lying_hit := await _until(func() -> bool: return slime.hp < hp0, 30)
	_check(lying_hit and battle.hits_dealt == dealt0 + 1 and slime.state == Entity.State.DOWN, "DOWN: the player's real attack lands on a downed slime - its box is still tall enough to reach")
	# 起身期间无敌: 判定框正好压在它身上也打不着(血不掉、不算命中、不发 hit_taken), 致命的一下也穿过去
	n0 = taken[0]
	hp0 = slime.hp
	dealt0 = battle.hits_dealt
	var soon := await _until(func() -> bool: return slime.state == Entity.State.DOWN and slime.hurt_timer <= 0.1, 90)   # 还有 6 帧起身
	player.global_position = _at(main, Vector2(400, 416))
	await _step(1)
	player.start_attack(player.basic_combo[0])
	var opening := await _until(func() -> bool: return slime.state == Entity.State.GET_UP, 20)
	var open := await _until(func() -> bool: return not _strikes_of(player).is_empty(), 20)
	var ghost := slime.take_hit(player, Hitbox.new(player, _lethal_def()))
	var safe := ghost == 0 and slime.hp == hp0 and not slime.is_dead() and slime.is_invincible()
	var over := await _until(func() -> bool: return slime.state == Entity.State.IDLE, 60)
	_check(soon and opening and open and safe and over and slime.hp == hp0 and battle.hits_dealt == dealt0 and taken[0] == n0,
		"DOWN: while it gets up nothing hits it - an attack passing right through it deals no damage, is not counted and reports no hit, not even a killing blow")
	hp0 = slime.hp
	player.global_position = _at(main, Vector2(slime.global_position.x - 50.0, 416))
	await _step(40)   # 等上一段普攻播完
	player.start_attack(player.basic_combo[0])
	var hit_again := await _until(func() -> bool: return slime.hp < hp0, 30)
	_check(hit_again, "DOWN: once it is back on its feet it can be hit again")
	up2 = await _until(func() -> bool: return slime.state == Entity.State.IDLE, 60)
	# 浮空: 半空中又挨了一下不挑飞的, 落地照样倒地
	_check(up2, "DOWN: setup - the slime is back on its feet")
	slime.global_position = _at(main, Vector2(450, 416))
	slime.knockback = Vector2.ZERO
	await _step(2)
	slime.take_hit(player, Hitbox.new(player, player.basic_combo[2]))
	await _step(8)
	var midair := slime.is_airborne() and slime.state == Entity.State.HURT
	slime.take_hit(player, Hitbox.new(player, player.basic_combo[0]))
	var kept := midair and slime.is_airborne() and slime.state == Entity.State.HURT and is_equal_approx(slime._pending_down, 0.8)
	lay = await _until(func() -> bool: return slime.state == Entity.State.DOWN, 90)
	_check(kept and lay, "DOWN: a plain hit on a target that is already flying does not cancel the knockdown - it still lands and lies down")
	# 霸体不会被击倒, 击倒的一下也不行
	var boss := _spawn_monster(main, "ogre_boss", Vector2(1000, 560))
	boss.take_hit(player, Hitbox.new(player, player.basic_combo[2]))
	boss.take_hit(player, Hitbox.new(player, fell))
	var boss_hp := boss.hp
	boss.take_hit(player, Hitbox.new(player, player.basic_combo[2]))
	boss.take_hit(player, Hitbox.new(player, fell))
	_check(boss.hp < boss_hp and boss.state != Entity.State.DOWN and not boss.is_airborne() and boss._pending_down == 0.0 and boss.hitstop == 0.0,
		"DOWN: super armor cannot be knocked down, not by a felling hit either")
	await _step(80)   # 等 Boss 的顿帧过去

	# ---- 人物: 跳在半空挨了一下击倒的, 落地之后才倒
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	await _step(2)
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(3)
	var sweep := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.3, "knockback": 100, "down": 0.5})
	player.take_hit(slime, Hitbox.new(slime, sweep))
	var swept := player.state == Entity.State.HURT and player.is_airborne() and is_equal_approx(player._pending_down, 0.5)
	var p_lay := await _until(func() -> bool: return player.state == Entity.State.DOWN, 120)
	_check(swept and p_lay and is_equal_approx(player.hurt_timer, 0.5) and player.anim.animation == "down", "PLAYER DOWN: felled while still in the air (from a jump), the player goes down after landing")
	var p_up := await _until(func() -> bool: return player.state == Entity.State.IDLE, 90)
	# ---- 人物被食人魔打倒: 倒地 / 起身里动不了手, 按键不留到起来之后; 起身无敌; HUD 写着
	_check(p_up, "PLAYER DOWN: setup - the player is up again")
	var book := player.skills
	book.learn("rising_slash", 30)
	book.set_slot(0, "rising_slash")
	var ogre := _spawn_monster(main, "ogre", Vector2(1000, 560))
	ogre.max_hp = 3000
	ogre.hp = 3000
	await _step(2)
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	ogre.global_position = _at(main, Vector2(480, 416))
	ogre.facing = -1
	await _step(2)
	var php := player.hp
	var pdmg := _damage(ogre, player, ogre.attack)
	ogre.start_attack(ogre.attack)                     # 食人魔的棒子: 挑飞, 没写 down -> 默认 0.8 秒
	var hit_player := await _until(func() -> bool: return player.is_airborne(), 40)
	p_lay = await _until(func() -> bool: return player.state == Entity.State.DOWN, 90)
	_check(hit_player and player.hp == php - pdmg and p_lay and player.anim.animation == "down" and player.is_disabled()
		and player.hurt_timer <= 0.8 and player.hurt_timer > 0.6, "PLAYER DOWN: the ogre's launching smash sends the player flying and then lying for the default down time")
	var px := player.global_position
	await _tap("attack")
	await _tap("jump")
	await _press("skill_1")
	Input.action_press("move_right")
	await _step(5)
	Input.action_release("move_right")
	_check(player.state == Entity.State.DOWN and player._combo_step == -1 and not player._attack_queued and player._queued_skill == null
		and not player.is_airborne() and player.global_position.distance_to(px) < 0.01,
		"PLAYER DOWN: while down the player cannot attack, jump, cast or move - and the presses are not saved for later")
	_check(not player.try_cast(0) and not player.start_attack(player.basic_combo[0]) and player.state == Entity.State.DOWN,
		"PLAYER DOWN: try_cast() / start_attack() refuse while down as well")
	_check(_hud_label(main, "height") == "Height above ground   0 px (downed)", "PLAYER DOWN: the status panel says the player is down  [%s]" % _hud_label(main, "height"))
	var p_rise := await _until(func() -> bool: return player.state == Entity.State.GET_UP, 90)
	await _step(3)
	ghost = player.take_hit(ogre, Hitbox.new(ogre, _lethal_def()))
	_check(p_rise and player.is_invincible() and ghost == 0 and not player.is_dead() and float(player._flash_mat.get_shader_parameter("alpha")) < 1.0
		and _hud_label(main, "height") == "Height above ground   0 px (getting up · invincible)",
		"PLAYER DOWN: getting up is invincible - the player blinks, the panel says so, a killing blow does nothing")
	p_up = await _until(func() -> bool: return player.state == Entity.State.IDLE, 60)
	await _step(1)
	_check(p_up and player.anim.animation == "idle" and not player._attack_queued and float(player._flash_mat.get_shader_parameter("alpha")) == 1.0
		and _hud_label(main, "height").ends_with("(grounded)"), "PLAYER DOWN: back on the feet the player stands normally, and nothing pressed while down comes out by itself")
	await _tap("attack")
	_check(player.state == Entity.State.ATTACK and player.anim.animation == "attack", "PLAYER DOWN: ...and the next press attacks as usual")
	await _step(30)
	# 普攻打到一半被打倒: 连击归零; 起来之后再按从第一段打起(人物被棒子打退到了左边, 先摆回食人魔面前)
	player.global_position = _at(main, Vector2(420, 416))
	player.facing = 1
	ogre.global_position = _at(main, Vector2(480, 416))
	ogre.facing = -1
	await _step(2)
	await _tap("attack")
	ogre.start_attack(ogre.attack)
	var combo_broken := await _until(func() -> bool: return player.state == Entity.State.HURT, 40)
	await _step(1)
	_check(combo_broken and player._combo_step == -1 and player._segments.is_empty(), "PLAYER DOWN: being knocked down mid-combo resets the chain")
	p_up = await _until(func() -> bool: return player.state == Entity.State.IDLE, 150)
	await _step(1)
	await _tap("attack")
	_check(p_up and player._combo_step == 0 and player.anim.animation == "attack", "PLAYER DOWN: after getting up the next press starts the combo over from hit 1")
	await _step(30)
	# 倒地里被打死照样死; 重生把倒地的记录清掉
	var low := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.3, "knockback": 0.0, "down": 5.0})
	player.take_hit(ogre, Hitbox.new(ogre, low))
	var down_long := player.state == Entity.State.DOWN and player._down_height > 0.0
	player.hp = 1
	player.take_hit(ogre, Hitbox.new(ogre, low))
	var died_down := player.is_dead() and player.anim.animation == "dead" and player._pending_down == 0.0
	player.reset(player.global_position)
	await _step(1)
	_check(down_long and died_down and not player.is_dead() and player.state == Entity.State.IDLE and player._down_height == 0.0 and not player.is_invincible()
		and float(player._flash_mat.get_shader_parameter("alpha")) == 1.0 and player.bounds.size.y > 80.0,
		"PLAYER DOWN: a hit that runs the HP out while down still kills; resetting while downed clears the knockdown - standing, opaque, the normal box")
	# 换了语言, 面板跟着换
	I18n.set_locale("zh_CN")
	player.take_hit(ogre, Hitbox.new(ogre, sweep))
	await _step(2)
	var zh_down := _hud_label(main, "height")
	var zh_rise := await _until(func() -> bool: return player.state == Entity.State.GET_UP, 90)
	await _step(2)
	var zh_up := _hud_label(main, "height")
	I18n.set_locale("en")
	_check(zh_down == "离地高度   0 px (倒地)" and zh_rise and zh_up == "离地高度   0 px (起身中 · 无敌)", "PLAYER DOWN: the panel follows the language  [%s / %s]" % [zh_down, zh_up])
	# 怪被打倒: 躺着的时候不动, 起来之后接着追
	var chasing := _spawn_monster(main, "ogre", Vector2(470, 416))
	chasing.max_hp = 3000
	chasing.hp = 3000
	chasing.take_hit(player, Hitbox.new(player, player.basic_combo[2]))
	var m_lay := await _until(func() -> bool: return chasing.state == Entity.State.DOWN, 90)
	chasing.ai_enabled = true
	var cx := chasing.global_position
	await _step(6)
	var still := chasing.state == Entity.State.DOWN and chasing.velocity == Vector2.ZERO and chasing.global_position.distance_to(cx) < 0.01
	var resumes := await _until(func() -> bool: return chasing.state == Entity.State.MOVE or chasing.state == Entity.State.ATTACK, 150)
	_check(m_lay and still and resumes, "MONSTER DOWN: a downed monster does not act; once it is up it goes back to chasing")
	await _drop(main)

	# ---- 界面: 技能提示框里的"击倒"
	main = await _spawn()
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(4)
	var center := func(view: Control) -> Vector2:
		return view.get_global_rect().get_center()
	await _mouse_move(center.call(skills_ui.tree_slot("rising_slash")))
	var rows := _tooltip_rows(skills_ui)
	var launch_row: String = rows.get("Knockdown", "<no row>")
	await _mouse_move(center.call(skills_ui.tree_slot("execution")))
	rows = _tooltip_rows(skills_ui)
	var fell_row: String = rows.get("Knockdown", "<no row>")
	await _mouse_move(center.call(skills_ui.tree_slot("triple_slash")))
	rows = _tooltip_rows(skills_ui)
	_check(launch_row == "Launches" and fell_row == "Knocks down" and not rows.has("Knockdown"),
		"DOWN UI: a launching skill's tooltip says so, a felling skill's too; one that does neither gets no knockdown row  [%s / %s]" % [launch_row, fell_row])
	I18n.set_locale("zh_CN")
	await _step(2)
	await _mouse_move(center.call(skills_ui.tree_slot("rising_slash")))
	rows = _tooltip_rows(skills_ui)
	var zh_launch: String = rows.get("击倒", "<no row>")
	await _mouse_move(center.call(skills_ui.tree_slot("execution")))
	rows = _tooltip_rows(skills_ui)
	_check(zh_launch == "击飞" and rows.get("击倒", "<no row>") == "放倒", "DOWN UI: the row follows the language")
	I18n.set_locale("en")
	await _step(2)
	await _drop(main)

# ---------------------------------------------------------------- 技能放出去的东西(飞行物 / 持续区域 / 召唤物)、减益、空中技能: 配置
## data/skills.json 里判定段的 kind(shot / field / summon)、减益(debuff)、空中技能(air), 和怪物表里的召唤物(ally)都读得出来;
## 按等级拼出来的数据、提示框里的几行是对的; 写坏的地方各报一条并换成能用的; 召唤物不能刷在地牢里
func _test_objects_config() -> void:
	SkillDB.ensure_loaded()
	MonsterDB.ensure_loaded()
	WorldDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and MonsterDB.errors.is_empty(), "OBJECT CONFIG: skills.json and monsters.json load without errors  %s %s" % [str(SkillDB.errors), str(MonsterDB.errors)])
	var blade := SkillDB.skill("flying_blade")
	var ground := SkillDB.skill("searing_ground")
	var double_ := SkillDB.skill("phantom_double")
	var hit: Dictionary = blade.hits[0]
	_check(hit["kind"] == AttackDef.Kind.SHOT and is_equal_approx(hit["speed"], 560.0) and is_equal_approx(hit["range"], 480.0) and hit["pierce"]
		and blade.air == SkillDef.AIR_HOVER and blade.usable_in_air() and not SkillDB.skill("rising_slash").usable_in_air(),
		"OBJECT CONFIG: a shot segment reads its speed / range / pierce (piercing by default); the skill's air says it can be cast in the air, hanging there, while an ordinary skill cannot")
	hit = ground.hits[0]
	var slow: Dictionary = hit["debuff"]
	_check(hit["kind"] == AttackDef.Kind.FIELD and (hit["time"] as SkillDef.Scaled).base == 3.0 and is_equal_approx((hit["time"] as SkillDef.Scaled).step, 0.5)
		and is_equal_approx(hit["interval"], 0.5) and hit["radius"] == Vector2(100.0, 40.0) and is_equal_approx(hit["reach"], 120.0) and not hit["follow"]
		and is_equal_approx(hit["knockback"].base, 0.0) and slow["name"] == "Searing Slow" and (slow["time"] as SkillDef.Scaled).step == 0.2
		and slow["stats"].keys() == ["move_speed", "atk"] and (slow["stats"]["move_speed"] as SkillDef.Scaled).step == -2.0,
		"OBJECT CONFIG: a field segment reads how long it lasts, its beat, the ellipse, how far ahead it opens, and the debuff it leaves (a value per rank)")
	hit = double_.hits[0]
	_check(hit["kind"] == AttackDef.Kind.SUMMON and hit["monster"] == "shadow_clone" and (hit["time"] as SkillDef.Scaled).step == 2.0 and hit["max"] == 2
		and is_equal_approx((hit["hp"] as SkillDef.Scaled).step, 0.1) and not hit.has("damage") and not double_.usable_in_air(),
		"OBJECT CONFIG: a summon segment names the creature, its life span, how many may be out and the HP multiplier; it has no damage of its own")
	var clone := MonsterDB.monster("shadow_clone")
	_check(clone != null and clone.ally and clone.cost == 1 and clone.scene == "res://scenes/summon.tscn" and clone.drop_table == "" and clone.exp == 0
		and not MonsterDB.monster("slime").ally and clone.hp == 80 and clone.move_speed == 260.0,
		"OBJECT CONFIG: the summoned creature is an ally in the monster table (no cost needed, no drops or exp of its own, a scene of its own); ordinary monsters are not allies")

	# 按等级拼出来的数据
	var a := SkillDB.attack(blade, 3)
	_check(a.kind == AttackDef.Kind.SHOT and is_equal_approx(a.shot_speed, 560.0) and is_equal_approx(a.range, 480.0) and a.pierce and a.hover and not a.land
		and a.damage == 61 and is_equal_approx(a.active_from, 0.14) and a.active_to == a.active_from and a.debuff.is_empty(),
		"OBJECT CONFIG: attack() builds the shot of a rank (45 + 2 x 8 = 61%%, released at 0.14 s, hovering)")
	a = SkillDB.attack(ground, 3)
	var d: Dictionary = a.debuff
	_check(a.kind == AttackDef.Kind.FIELD and is_equal_approx(a.field_time, 4.0) and is_equal_approx(a.interval, 0.5) and a.radius == Vector2(100.0, 40.0) and is_equal_approx(a.reach, 120.0)
		and not a.follow and a.damage == 20 and a.knockback == 0.0 and a.hitstop == 0.0 and is_equal_approx(a.stun, 0.2)
		and str(d["name"]) == "Searing Slow" and is_equal_approx(float(d["time"]), 2.4) and is_equal_approx(float(d["stats"]["move_speed"]), -44.0) and is_equal_approx(float(d["stats"]["atk"]), -12.0),
		"OBJECT CONFIG: attack() builds the field of a rank (14 + 2 x 3 = 20%%, 3 + 2 x 0.5 = 4 s) with its debuff resolved for that rank (2.4 s, -44%%, -12)")
	a = SkillDB.attack(double_, 2)
	_check(a.kind == AttackDef.Kind.SUMMON and a.monster == "shadow_clone" and is_equal_approx(a.summon_time, 14.0) and a.summon_max == 2 and is_equal_approx(a.summon_hp, 1.1)
		and not a.hover and a.damage == 0, "OBJECT CONFIG: attack() builds the summon of a rank (12 + 2 = 14 s, at most 2, 110% of the creature's HP)")
	_check(SkillDB.debuff(ground.hits[0], 4) == SkillDB.debuff(ground.hits[0], 4) and SkillDB.debuff(blade.hits[0], 4).is_empty(), "OBJECT CONFIG: debuff() gives a rank's debuff twice the same, and nothing for a segment without one")

	# 提示框里的几行
	_check(SkillDB.value_lines(blade, 1) == [{"label": "Damage", "text": "45%  (53%)"}], "OBJECT CONFIG: a shot lists its damage like any hit")
	var lines: Array = SkillDB.value_lines(ground, 2)
	_check(lines == [
		{"label": "Damage", "text": "17%  (20%)"},
		{"label": "Duration", "text": "3.5 s  (4 s)"},
		{"label": "Interval", "text": "0.5 s"},
		{"label": "Debuff", "text": "Searing Slow: Physical Attack -11  (-12), Move Speed -42%  (-44%)  ·  2.2 s  (2.4 s)"},
	], "OBJECT CONFIG: a field lists its damage per strike, how long it lasts, how often it strikes, and its debuff with the next rank in brackets (seconds to one decimal when they are not whole)  %s" % str(lines))
	_check(SkillDB.value_lines(double_, 0) == [{"label": "Summons", "text": "Shadow Clone"}, {"label": "Duration", "text": "12 s  (14 s)"}, {"label": "At most", "text": "2 at once"}],
		"OBJECT CONFIG: a summon lists the creature, its life span and how many may be out; a max of 1 would not be listed")
	_check(SkillDB.knockdown_text(double_) == "" and SkillDB.knockdown_text(SkillDB.skill("rising_slash")) == "Launches", "OBJECT CONFIG: a summon never knocks anything down by itself; other skills still say whether they do")
	_check(SkillDB.air_line(blade) == [{"label": "Usable in the air", "text": "hangs in the air while casting"}] and SkillDB.air_line(ground).is_empty(), "OBJECT CONFIG: the tooltip row of an air skill; a ground skill has none")
	blade.air = SkillDef.AIR_CAST
	var how: String = SkillDB.air_line(blade)[0]["text"]
	blade.air = SkillDef.AIR_LAND
	var land: String = SkillDB.air_line(blade)[0]["text"]
	blade.air = SkillDef.AIR_ONLY
	var only: Array = SkillDB.air_line(blade)
	blade.air = SkillDef.AIR_HOVER
	_check(how == "falls as usual while casting" and land == "drops to the ground while casting" and only == [{"label": "Only usable in the air", "text": "cannot be cast on the ground"}],
		"OBJECT CONFIG: the other ways to write air each get their wording (cast / land / only)")

	# 写错的配置: 每一处各报一条, 坏值换成能用的
	SkillDB._reset()
	SkillDB._parse({
		"basic": {"ground": [{}], "air": {}},
		"skills": [
			{"id": "k_kind", "name": "K Kind", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "air": "jump",
				"hits": [{"kind": "bolt", "from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10}]},
			{"id": "k_shot", "name": "K Shot", "type": "attack", "icon": "res://icon.svg", "pos": [1, 0],
				"hits": [{"kind": "shot", "from": 0.1, "speed": 0, "range": -5, "pierce": "yes", "to": 0.2, "box": [0, 0, 50], "damage": 10, "debuff": "slow"}]},
			{"id": "k_field", "name": "K Field", "type": "attack", "icon": "res://icon.svg", "pos": [2, 0],
				"hits": [{"kind": "field", "from": 0.9, "time": 0, "interval": 0, "radius": [0, 10], "reach": -4, "follow": "yes", "damage": 10,
					"debuff": {"name": "Bad", "time": 0, "stats": {"luck": 1}}}]},
			{"id": "k_summon", "name": "K Summon", "type": "attack", "icon": "res://icon.svg", "pos": [3, 0],
				"hits": [{"kind": "summon", "from": 0.1, "max": 0, "hp": 0, "damage": 10}]},
			{"id": "k_summon2", "name": "K Summon2", "type": "attack", "icon": "res://icon.svg", "pos": [4, 0],
				"hits": [{"kind": "summon", "from": 0.1, "monster": "slime", "time": 5}]},
			{"id": "k_summon3", "name": "K Summon3", "type": "attack", "icon": "res://icon.svg", "pos": [0, 1],
				"hits": [{"kind": "summon", "from": 0.1, "monster": "no_such_monster", "time": 5}]},
			{"id": "k_slow", "name": "K Slow", "type": "attack", "icon": "res://icon.svg", "pos": [1, 1],
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "debuff": {"name": "Weak", "time": [2, -1], "stats": {"atk": -10}}}]},
			{"id": "k_noname", "name": "K Noname", "type": "attack", "icon": "res://icon.svg", "pos": [2, 1],
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "debuff": {"time": 2, "stats": {"atk": -10}}}]},
			{"id": "k_nostats", "name": "K Nostats", "type": "attack", "icon": "res://icon.svg", "pos": [3, 1],
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "debuff": {"name": "Weak", "time": 2}}]},
			{"id": "k_overlap", "name": "K Overlap", "type": "attack", "icon": "res://icon.svg", "pos": [4, 1],
				"hits": [{"from": 0.1, "to": 0.3, "box": [0, 0, 50, 60], "damage": 10}, {"kind": "shot", "from": 0.2, "speed": 300, "range": 300, "box": [0, 0, 50, 60], "damage": 10}]},
		],
	})
	SkillDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := SkillDB.errors
	_check(bad.size() == 27 and _reports(bad, "k_kind' 的 air 只能是 cast / hover / land / only") and _reports(bad, "k_kind' 的 hits[0] 的 kind 只能是 [\"melee\", \"shot\", \"field\", \"summon\"]")
		and _reports(bad, "k_shot' 的 hits[0] 的 speed 要 > 0") and _reports(bad, "k_shot' 的 hits[0] 的 range 要是一个 >= 0 的数") and _reports(bad, "k_shot' 的 hits[0] 的 pierce 只能是 true / false")
		and _reports(bad, "k_shot' 的 hits[0] 里有不认识的字段 'to'") and _reports(bad, "k_shot' 的 hits[0] 的 debuff 不是一个对象")
		and _reports(bad, "k_field' 的 hits[0]: from(0.90) 超过了动作的时长 cast.duration(0.40), 这一段永远放不出来") and _reports(bad, "k_field' 的 hits[0] 的 radius 要是 [横向半径, 纵深半径]")
		and _reports(bad, "k_field' 的 hits[0] 的 debuff 的 stats 里有不认识的属性 'luck'")
		and _reports(bad, "k_summon': 召唤的怪物 '' 在怪物表里不存在") and _reports(bad, "k_summon2': 召唤的怪物 'slime' 在怪物表里没有写")
		and _reports(bad, "k_summon3': 召唤的怪物 'no_such_monster' 在怪物表里不存在") and _reports(bad, "k_summon' 的 hits[0] 里有不认识的字段 'damage'")
		and _reports(bad, "k_noname' 的 hits[0] 的 debuff: 减益要有 name") and _reports(bad, "k_nostats' 的 hits[0] 的 debuff 的 stats 是空的")
		and _reports(bad, "k_overlap' 的 hits[1]: 和上一段判定在时间上重叠了"),
		"OBJECT VALIDATION: every broken shot / field / summon / debuff / air is reported once (a bad kind, a release after the cast, a shot in the middle of a hit, an unknown creature) (%d)  %s" % [bad.size(), str(bad)])
	var k_shot: Dictionary = SkillDB.skill("k_shot").hits[0]
	var k_field: Dictionary = SkillDB.skill("k_field").hits[0]
	var k_summon: Dictionary = SkillDB.skill("k_summon").hits[0]
	_check(SkillDB.skill("k_kind").air == SkillDef.AIR_NONE and SkillDB.skill("k_kind").hits[0]["kind"] == AttackDef.Kind.MELEE and not SkillDB.skill("k_shot").usable_in_air()
		and is_equal_approx(k_shot["speed"], 300.0) and is_equal_approx(k_shot["range"], 300.0) and k_shot["pierce"] and not k_shot.has("debuff"),
		"OBJECT VALIDATION: a bad kind falls back to a melee hit and a bad air to a ground skill; a shot with nothing usable flies at 300 px/s for 300 px, piercing; a debuff that is not an object leaves nothing")
	_check(is_equal_approx(k_field["interval"], 0.5) and k_field["radius"] == SkillDB.DEFAULT_FIELD_RADIUS and is_equal_approx(k_field["reach"], 0.0) and not k_field["follow"]
		and not k_field.has("debuff") and k_summon["max"] == 1 and SkillDB.skill("k_slow").hits[0].has("debuff"),
		"OBJECT VALIDATION: a broken field falls back to the default beat and ellipse, right under the player, not following; a broken max is 1; a well-formed debuff is kept")
	# 召唤物: 怪物表里 ally 的那一种要带 Summon 脚本、不用写 cost; 普通的怪还是要有 cost
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "m_plain", "name": "M Plain", "hp": 10},
		{"id": "m_ghost", "name": "M Ghost", "ally": true, "hp": 10},
		{"id": "m_ogre", "name": "M Ogre", "ally": true, "scene": "res://scenes/ogre.tscn", "hp": 10},
		{"id": "m_clone", "name": "M Clone", "ally": "yes", "scene": "res://scenes/summon.tscn", "hp": 10},
	]})
	MonsterDB._loaded = true
	bad = MonsterDB.errors
	_check(bad.size() == 6 and str(bad).count("要有 cost") == 2 and str(bad).count("场景不存在") == 2 and _reports(bad, "m_ghost': 场景不存在") and _reports(bad, "召唤物(ally)的场景 res://scenes/ogre.tscn 的根节点要带 Summon 脚本")
		and _reports(bad, "m_clone' 的 ally 只能是 true / false"),
		"ALLY VALIDATION: an ally needs a scene that exists and whose root is a Summon; an ordinary monster still needs a cost; a bad ally flag counts as no ally (%d)  %s" % [bad.size(), str(bad)])
	_check(MonsterDB.monster("m_ogre").ally and MonsterDB.monster("m_ogre").cost == 1 and not MonsterDB.monster("m_clone").ally, "ALLY VALIDATION: a well-formed ally is kept with cost 1; a broken flag reads as false")
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	var spawned: Monster = MonsterDB.spawn("shadow_clone")
	var is_clone: bool = spawned is Summon and spawned.get_node_or_null("Visual/Anim") != null and spawned.team == Entity.Team.MONSTER
	if spawned != null:
		spawned.free()
	_check(is_clone and MonsterDB.errors.is_empty(), "ALLY VALIDATION: spawning the ally from the table gives a Summon built from its own scene (the team is switched over when it is called)")
	# 地牢的刷怪表 / Boss 写了召唤物: 报错, 那一条不收
	WorldDB._reset()
	WorldDB._parse({
		"difficulties": [{"id": "normal", "name": "Normal", "color": "#ffffff", "level": 0, "hp": 1.0, "damage": 1.0, "exp": 1.0, "drops": 1.0}],
		"regions": [{"id": "woods", "name": "Woods", "at": [0.5, 0.5], "color": "#00ff00", "terrain": "woods", "dungeons": [
			{"id": "trail", "name": "Trail", "level": 1, "rooms": 3, "monsters": [{"id": "shadow_clone"}, {"id": "slime"}], "boss": "shadow_clone", "boss_minions": [{"id": "shadow_clone"}],
				"elites": [{"id": "shadow_clone"}]},
		]}],
	})
	WorldDB._loaded = true
	bad = WorldDB.errors
	_check(bad.size() == 4 and str(bad).count("是召唤物(怪物表里的 ally), 不能刷在地牢里") == 3 and _reports(bad, "'shadow_clone' 是召唤物(怪物表里的 ally), 不能当 Boss")
		and WorldDB.dungeon("trail").monsters.size() == 1 and WorldDB.dungeon("trail").monsters[0].id == "slime" and WorldDB.dungeon("trail").boss == "",
		"ALLY VALIDATION: a dungeon may not list an ally among its monsters, elites or boss minions, nor make it the boss (%d)  %s" % [bad.size(), str(bad)])
	# 重新读真正的配置
	WorldDB._reset()
	WorldDB.ensure_loaded()
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and MonsterDB.errors.is_empty() and WorldDB.errors.is_empty() and SkillDB.skill("flying_blade").air == SkillDef.AIR_HOVER,
		"OBJECT VALIDATION: the real configs load again after the broken ones, Flying Blade back to hovering")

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

# ---------------------------------------------------------------- 近身判定: 静止的弹幕
## 近身判定(普攻 / 技能 / 怪物的招的普通判定段): 判定窗口一到放出去一个不动的 Strike——挂在房间的 World 里, 判定框挂在它自己身上、攻击者还是施放者;
## 放出去那一刻抄下施放者的脚底位置 / 朝向 / 离地高度, 之后人前冲 / 转身 / 换格 / 往下落它都留在原地, 格也是那一刻的那一格;
## 窗口一到自己没(放它的人顿帧时它停着), 每个目标只结算一次; 打中了让施放者顿帧; 施放者的攻击作废 / 它离开场景树, 它当场没
func _test_strike() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var lane := 416.0
	await _clear_field(main)
	player.crit_rate = 0.0   # 伤害要能逐点对上: 不出暴击
	player.magic_crit_rate = 0.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(2)

	# ---- 第一段普攻: 0.1 秒那一下放出一个 Strike, 站在人物当时的脚底上、朝着人物朝的方向, 判定框挂在它自己身上、攻击者还是人物;
	# 人物往前冲了, 它留在原地
	var first: AttackDef = player.basic_combo[0]
	var x0 := player.global_position.x
	var announced: Array = []   # attack_active 发出来的时候, 判定框挂在谁身上
	player.attack_active.connect(func(_e: Entity, hb: Hitbox) -> void: announced.append(hb.carrier))
	_check(player.start_attack(first) and _strikes_of(player).is_empty() and battle.hazards.is_empty(), "STRIKE: the swing starts with nothing out yet")
	await _step(5)
	_check(_strikes_of(player).is_empty(), "STRIKE: ...nothing comes out before the window opens (0.1 s)")
	var opened := await _until(func() -> bool: return not _strikes_of(player).is_empty(), 3)
	var s: Strike = _strikes_of(player)[0] if not _strikes_of(player).is_empty() else null
	var b := first.box
	var rect := Rect2(x0 + b.position.x, lane - b.position.y - b.size.y, b.size.x, b.size.y)
	_check(opened and s != null and s in battle.hazards and s.get_parent() == player.get_parent() and s.arena == _room(main).arena and s.caster == player
		and s.facing == 1 and s.height == 0.0 and s.global_position == Vector2(x0, lane) and s.def == first and s.freezes_caster
		and s.hitboxes.size() == 1 and s.hitboxes[0].attacker == player and s.hitboxes[0].carrier == s and announced.size() == 1 and announced[0] == s,
		"STRIKE: when the window opens a strike appears where the player stands, facing their way, in the room's World, carrying the hitbox; its attacker is still the player")
	_check(s != null and s.hitboxes[0].world_rect() == rect, "STRIKE: its box is the move's box, measured from where the player stood when it came out")
	await _step(3)
	_check(is_instance_valid(s) and player.global_position.x > x0 + 1.0 and s.global_position == Vector2(x0, lane) and s.hitboxes[0].world_rect() == rect,
		"STRIKE: the player lunges forward (x %.0f -> %.0f), the strike stays where it was let out" % [x0, player.global_position.x])
	var rest := 0
	var box := [s]
	while is_instance_valid(box[0]) and rest < 30:
		await _step(1)
		rest += 1
	_check(rest >= 4 and rest <= 6 and _strikes_of(player).is_empty() and battle.hazards.is_empty(),
		"STRIKE: it lives exactly its window (0.12 s) and is then gone by itself, unregistered (%d frames in all)" % (rest + 3))
	await _step(20)

	# ---- 打中: 站在判定区里的目标挨一下(伤害按人物算), 人物照旧顿帧; 同一个目标只吃一下
	var slime := _spawn_monster(main, "slime", Vector2(x0 + 60.0, lane))
	slime.max_hp = 5000
	slime.hp = 5000
	slime.crit_rate = 0.0
	slime.magic_crit_rate = 0.0
	var hp0 := slime.hp
	var dealt0 := battle.hits_dealt
	var dmg := _damage(player, slime, first)
	player.global_position = _at(main, Vector2(400.0, lane))
	player.start_attack(first)
	var bit := await _until(func() -> bool: return slime.hp < hp0, 15)
	_check(bit and slime.hp == hp0 - dmg and player.hitstop > 0.0 and player.state == Entity.State.ATTACK and battle.hits_dealt == dealt0 + 1,
		"STRIKE: a target standing in the box is struck for the move's damage (%d); the player freezes for the hitstop, as with any melee hit" % dmg)
	await _step(40)
	_check(slime.hp == hp0 - dmg and battle.hits_dealt == dealt0 + 1 and _strikes_of(player).is_empty(), "STRIKE: ...and no more than once: the same box does not strike the same target twice")
	slime.global_position = Vector2(1000.0, lane)

	# ---- 格和朝向都是放出去那一刻的: 判定区放出来的时候前面没有目标; 人接着换了格、转了身, 它还在原来那一格、还朝原来那边——
	# 这时摆进去的: 原来那一格里的挨打, 人换过去的那一格里的不挨打(哪怕个子高、够得着判定框)
	var long := AttackDef.make({"duration": 1.0, "active_from": 0.1, "active_to": 0.5, "box": Rect2(4, 0, 120, 120), "damage": 10, "knockback": 0.0,
		"hitstop": 0.0, "stun": 0.0, "lunge": 0.0})
	var x_long := player.global_position.x
	player.start_attack(long)
	var out := await _until(func() -> bool: return not _strikes_of(player).is_empty(), 12)
	var wall: Strike = _strikes_of(player)[0] if not _strikes_of(player).is_empty() else null
	var wall_rect: Rect2 = wall.hitboxes[0].world_rect() if wall != null else Rect2()
	player.global_position = _at(main, Vector2(400.0, lane + 64.0))
	player.facing = -1
	var near := _spawn_monster(main, "slime", Vector2(460.0, lane))        # 判定区所在的那一格
	var tall := _spawn_monster(main, "ogre", Vector2(460.0, lane + 64.0))  # 人物换到的那一格(隔两格): 个子高, 身子够进了判定框
	for m in [near, tall]:
		m.max_hp = 5000
		m.hp = 5000
	await _step(2)
	_check(out and wall != null and wall.hitboxes[0].world_rect() == wall_rect and wall.global_position == Vector2(x_long, lane) and wall.facing == 1,
		"STRIKE: after its owner moves two lanes down and turns around, the strike is still in the old lane, still facing the old way")
	var struck := await _until(func() -> bool: return near.hp < 5000, 10)
	_check(struck and near.hp == 5000 - _damage(player, near, long) and tall.hp == 5000,
		"STRIKE: ...so it strikes what now stands in the lane (and the box) it was let out in, and not the tall monster in the lane its owner went to, though that one reaches into the box")
	await _until_freed(wall, 60)
	near.free()
	tall.free()
	await _step(70)   # 这一招播完

	# ---- 攻击作废, 判定区当场没
	var weak := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.2, "knockback": 0.0})
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(2)
	player.start_attack(long)
	await _until(func() -> bool: return not _strikes_of(player).is_empty(), 12)
	var live: Strike = _strikes_of(player)[0] if not _strikes_of(player).is_empty() else null
	player.take_hit(slime, Hitbox.new(slime, weak))
	_check(live != null and live.hitboxes.is_empty() and live.is_queued_for_deletion() and _strikes_of(player).is_empty() and player.state == Entity.State.HURT,
		"STRIKE: a hit that interrupts the swing takes the strike off the spot at once")
	await _step(20)
	player.start_attack(long)
	await _until(func() -> bool: return not _strikes_of(player).is_empty(), 12)
	live = _strikes_of(player)[0] if not _strikes_of(player).is_empty() else null
	player.chain_attack(long)
	_check(live != null and live.hitboxes.is_empty() and _strikes_of(player).is_empty() and player.state == Entity.State.ATTACK,
		"STRIKE: chaining into the next hit withdraws the old strike; nothing is out until the next window opens")
	await _until(func() -> bool: return not _strikes_of(player).is_empty(), 12)
	_check(_strikes_of(player).size() == 1 and not is_instance_valid(live), "STRIKE: ...and the next hit lets out a strike of its own (one is out at a time)")
	live = _strikes_of(player)[0] if not _strikes_of(player).is_empty() else null
	_check(player.apply_ailment({"kind": "stun", "chance": 100.0, "time": 1.0}, slime) and live != null and live.hitboxes.is_empty() and player.state == Entity.State.IDLE,
		"STRIKE: a control landing on the caster mid-swing cancels the swing, and its strike with it")
	player.ailments.clear()
	player._on_ailments_changed()
	await _step(2)

	# ---- 放它的人在顿帧: 判定窗口是它动作时间上的一段, 跟着停
	var heavy := AttackDef.make({"duration": 1.2, "active_from": 0.1, "active_to": 0.3, "box": Rect2(4, 0, 120, 120), "damage": 10, "knockback": 0.0,
		"hitstop": 0.2, "stun": 0.0, "lunge": 0.0})
	var block := _spawn_monster(main, "slime", Vector2(460.0, lane))
	block.max_hp = 5000
	block.hp = 5000
	player.start_attack(heavy)
	await _until(func() -> bool: return not _strikes_of(player).is_empty(), 12)
	var held := 0
	var froze := false
	box = _strikes_of(player)   # 什么都没放出来的话(实现坏了)循环一次都不走: 下面是一项红, 不是脚本错误
	while not box.is_empty() and is_instance_valid(box[0]) and held < 60:
		await _step(1)
		held += 1
		froze = froze or player.hitstop > 0.0
	_check(froze and held >= 22 and block.hp == 5000 - _damage(player, block, heavy),
		"STRIKE: while its owner is frozen by the hitstop (0.2 s) the strike waits - it outlives its 0.2 s window by that much (%d frames), and still strikes once" % held)
	block.free()
	await _step(90)

	# ---- 空中攻击: 判定区停在放出去那一刻的高度, 人物往下落它不跟
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(2)
	player.jump()
	await _step(24)   # 过了最高点, 正在往下掉
	var h0 := player.height
	player.start_attack(player.air_slash)
	var aloft := await _until(func() -> bool: return not _strikes_of(player).is_empty(), 8)
	var air: Strike = _strikes_of(player)[0] if not _strikes_of(player).is_empty() else null
	var air_rect: Rect2 = air.hitboxes[0].world_rect() if air != null else Rect2()
	await _step(4)
	_check(aloft and air != null and is_instance_valid(air) and player.height < h0 - 1.0 and air.height <= h0 + 0.5 and air.height >= player.height + 10.0
		and air.hitboxes[0].world_rect() == air_rect and air_rect.end.y > lane - player.height,
		"STRIKE: an air strike stays at the height it was let out at while the player falls on (strike %.0f px up, player %.0f -> %.0f)" % [air.height if air != null else -1.0, h0, player.height])
	await _step(70)

	# ---- 多段技能: 每一段各放一个, 站在放出它那一刻人物站的地方(段和段之间人物在前冲, 一个比一个靠前)
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(2)
	var spots: Array = []   # [判定区的 x, 放出它那一刻人物的 x]
	var on_active := func(_e: Entity, hb: Hitbox) -> void: spots.append([hb.carrier.global_position.x, player.global_position.x])
	player.attack_active.connect(on_active)
	var x_start := player.global_position.x
	player.start_attack(SkillDB.attack(SkillDB.skill("triple_slash"), 1))
	await _step(50)   # 0.5 秒的动作
	player.attack_active.disconnect(on_active)
	var apart := spots.size() == 3
	for pair in spots:
		apart = apart and pair[0] == pair[1]
	_check(apart and spots[0][0] == x_start and spots[0][0] < spots[1][0] and spots[1][0] < spots[2][0] and player.global_position.x > spots[2][0]
		and _strikes_of(player).is_empty() and battle.hazards.is_empty(),
		"STRIKE: a three-hit skill lets out three strikes, each where the player stands at that moment - further and further forward as the lunge goes on (%s)" % str(spots))

	# ---- 怪物的一招也是它: 打中人物让怪物顿帧; 怪出招时身体的包围盒不变; 怪死了 / 被拿掉, 它的判定区当场没
	slime.global_position = Vector2(700.0, lane)
	slime.facing = -1
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = _at(main, Vector2(670.0, lane))
	await _step(2)
	var slime_body := Rect2(slime.bounds.position - slime.global_position, slime.bounds.size)
	var php0 := player.hp
	var sdmg := _damage(slime, player, slime.attack)
	_check(slime.start_attack(slime.attack) and _strikes_of(slime).is_empty(), "STRIKE: a monster's move starts with nothing out yet")
	var stung := await _until(func() -> bool: return player.hp < php0, 20)
	var stings := _strikes_of(slime)
	_check(stung and player.hp == php0 - sdmg and stings.size() == 1 and stings[0].freezes_caster and stings[0].global_position == Vector2(700.0, lane) and slime.hitstop > 0.0,
		"STRIKE: a monster's basic attack lets out a strike of its own at its feet; landing it freezes the monster (%d damage)" % sdmg)
	await _step(4)
	var slime_body_now := Rect2(slime.bounds.position - slime.global_position, slime.bounds.size)
	_check(slime.state == Entity.State.ATTACK and slime_body_now == slime_body, "STRIKE: a monster's bbox does not change while it swings either (stays the body it had when the move began)")
	await _step(50)
	slime.hitstop = 0.0
	slime.start_attack(slime.attack)
	await _until(func() -> bool: return not _strikes_of(slime).is_empty(), 12)
	var dying: Strike = _strikes_of(slime)[0] if not _strikes_of(slime).is_empty() else null
	slime.die()
	_check(dying != null and dying.hitboxes.is_empty() and _strikes_of(slime).is_empty(), "STRIKE: the moment the monster dies its strike is gone")
	var second := _spawn_monster(main, "slime", Vector2(900.0, lane))
	second.start_attack(second.attack)
	await _until(func() -> bool: return not _strikes_of(second).is_empty(), 12)
	var taken: Strike = _strikes_of(second)[0] if not _strikes_of(second).is_empty() else null
	second.get_parent().remove_child(second)
	_check(taken != null and taken.hitboxes.is_empty() and _strikes_of(second).is_empty(), "STRIKE: a caster taken out of the tree takes its strike with it")
	second.free()
	await _drop(main)

# ---------------------------------------------------------------- 飞行物 / 持续区域
## 飞行物: 到了时刻从人物身上飞出去, 判定挂在它自己身上而攻击者还是人物(伤害 / 命中按人物算), 每个目标只吃一下, 默认穿透,
## 飞到头 / 出了地面就没, 朝着人物的朝向飞; 持续区域: 落在人物前面, 开出来先结算一次, 之后按节拍, 不看格, 能跟着人物走;
## 两种都不让人物顿帧, 换房间跟着旧房间一起没了
func _test_projectile_field() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var book := player.skills
	player.level = 30
	book.add_sp(1000)
	book.learn("flying_blade", 30)
	book.set_slot(0, "flying_blade")
	_pacify(main)
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var blade := SkillDB.skill("flying_blade")
	var ground := SkillDB.skill("searing_ground")
	var dmg := roundi(45.0 * float(player.attack_power) / 100.0)
	var carriers: Array = []
	battle.hit_landed.connect(func(_a: Entity, _t: Entity, hb: Hitbox, _n: int) -> void: carriers.append(hb.carrier))
	var slime := _spawn_monster(main, "slime", Vector2(700.0, lane))
	slime.max_hp = 5000
	slime.hp = 5000

	# 放出去: 施放动作里人物身上始终没有判定框; 0.14 秒那一下 World 里多出一个飞行物
	var mp0: float = player.mp
	_check(player.try_cast(0) and player.state == Entity.State.ATTACK and battle.hazards.is_empty(), "SHOT: casting Flying Blade starts its cast motion; nothing is in the air yet")
	await _step(7)
	_check(battle.hazards.is_empty(), "SHOT: before the release moment (0.14 s) there is nothing in the air and no hitbox anywhere")
	var released := await _until(func() -> bool: return not battle.hazards.is_empty(), 8)
	var shot: Projectile = battle.hazards[0] if not battle.hazards.is_empty() else null
	_check(released and shot != null and shot is Projectile and shot.get_parent() == player.get_parent() and shot.caster == player and shot.facing == 1 and shot.height == 0.0
		and shot.hitboxes.size() == 1 and shot.hitboxes[0].attacker == player and shot.hitboxes[0].carrier == shot and shot.def.skill == "flying_blade"
		and shot.global_position.x >= player.global_position.x - 0.5 and shot.global_position.x <= player.global_position.x + 20.0,
		"SHOT: at the release moment a projectile appears just in front of the player, in the room's World, carrying its own hitbox; its attacker is still the player")
	_check(player.mp < mp0 - 17.0 and book.cooldown_left("flying_blade") > 5.0, "SHOT: the cast cost its MP and started its cooldown like any skill")
	var dealt0 := battle.hits_dealt
	var hp0 := slime.hp
	var landed := await _until(func() -> bool: return slime.hp < hp0, 60)
	_check(landed and slime.hp == hp0 - dmg and battle.hits_dealt == dealt0 + 1 and player.hitstop == 0.0 and carriers == [shot],
		"SHOT: it flies straight ahead and hits what it meets for the skill's 45%% of the attack power (%d); the player far behind gets no hitstop" % dmg)
	await _step(70)
	_check(slime.hp == hp0 - dmg and battle.hazards.is_empty() and not is_instance_valid(shot) and player.state != Entity.State.ATTACK,
		"SHOT: a target is hit once; the blade flies on and is gone after its 480 px range (unregistered from the battle)")

	# 穿过一排怪: 各挨一下, 隔着格的不打
	await _clear_field(main)
	var row: Array[Monster] = []
	for x in [520.0, 600.0, 680.0]:
		var m := _spawn_monster(main, "slime", Vector2(x, lane))
		m.max_hp = 5000
		m.hp = 5000
		row.append(m)
	# 隔一格的高个子: 判定框够得着它, 挡住它的只有"不同格"(矮的史莱姆本来就从刀底下过, 考不到分格)
	var off := _spawn_monster(main, "ogre", Vector2(600.0, 448.0))
	off.max_hp = 5000
	off.hp = 5000
	carriers.clear()
	_check(await _cast_now(main, SkillDB.attack(blade, 1)), "SHOT: setup - another blade is thrown straight from its attack data, bypassing MP and cooldown")
	await _step(80)
	var row_ok := true
	for m in row:
		row_ok = row_ok and m.hp == 5000 - dmg
	_check(row_ok and off.hp == 5000 and carriers.size() == 3 and battle.hazards.is_empty(),
		"SHOT: one blade passes through a row of three monsters and hits each of them once; a tall monster one lane over is untouched (lanes still rule for shots)")

	# 朝左
	await _clear_field(main)
	player.facing = -1
	var left := _spawn_monster(main, "slime", Vector2(150.0, lane))
	left.max_hp = 5000
	left.hp = 5000
	carriers.clear()
	await _cast_now(main, SkillDB.attack(blade, 1))
	var out := await _until(func() -> bool: return not battle.hazards.is_empty(), 12)
	var back: Projectile = battle.hazards[0] if not battle.hazards.is_empty() else null
	_check(out and back != null and back.facing == -1, "SHOT: facing left throws the blade to the left (it starts at the player's feet)")
	await _step(3)
	_check(back != null and back.global_position.x < player.global_position.x - 5.0, "SHOT: ...and it moves away to the left")
	await _step(60)
	_check(left.hp == 5000 - dmg and carriers.size() == 1 and battle.hazards.is_empty(), "SHOT: ...and it hits what stands there")

	# 不穿透的: 打中第一个就没
	await _clear_field(main)
	player.facing = 1
	var twins: Array[Monster] = []
	for x in [620.0, 626.0]:
		var m := _spawn_monster(main, "slime", Vector2(x, lane))
		m.max_hp = 5000
		m.hp = 5000
		twins.append(m)
	var stop := SkillDB.attack(blade, 1)
	stop.pierce = false
	carriers.clear()
	await _cast_now(main, stop)
	await _until(func() -> bool: return twins[0].hp < 5000 or twins[1].hp < 5000, 60)
	await _step(2)
	var spent: bool = (twins[0].hp == 5000 - dmg and twins[1].hp == 5000) or (twins[1].hp == 5000 - dmg and twins[0].hp == 5000)
	_check(spent and carriers.size() == 1 and battle.hazards.is_empty(),
		"SHOT: with pierce false the blade is spent on the first target it hits (one of two overlapping monsters) instead of going through both")

	# 没掷中: Miss, 目标不掉血, 飞行物照旧往前飞, 后面那只照样挨
	await _clear_field(main)
	var misses0 := battle.misses_dealt
	var ghost := _spawn_monster(main, "mirage_slime", Vector2(560.0, lane))
	ghost.max_hp = 5000
	ghost.hp = 5000
	ghost.evasion = 1000.0
	var behind := _spawn_monster(main, "slime", Vector2(660.0, lane))
	behind.max_hp = 5000
	behind.hp = 5000
	carriers.clear()
	await _cast_now(main, SkillDB.attack(blade, 1))
	var through := await _until(func() -> bool: return behind.hp < 5000, 60)
	_check(through and ghost.hp == 5000 and behind.hp == 5000 - dmg and battle.misses_dealt == misses0 + 1 and _floating(main, "Miss") and carriers.size() == 1,
		"SHOT: a blade that fails its hit roll on the first target (Miss) keeps flying and hits the next one")

	# 出了地面就没
	await _clear_field(main)
	player.global_position = _at(main, Vector2(1215.0, lane))
	await _cast_now(main, SkillDB.attack(blade, 1))
	var edge_x := player.global_position.x
	var thrown := await _until(func() -> bool: return not battle.hazards.is_empty(), 12)
	var lost := await _until(func() -> bool: return battle.hazards.is_empty(), 10)
	_check(thrown and lost and edge_x > 1100.0, "SHOT: a blade thrown at the edge of the ground is gone as soon as it leaves it")

	# 还没放出去就被打中: 那一段作废, 什么都不会飞出来
	await _clear_field(main)
	player.global_position = _at(main, Vector2(400.0, lane))
	await _cast_now(main, SkillDB.attack(blade, 1))
	var bully := _spawn_monster(main, "slime", Vector2(900.0, lane))
	player.take_hit(bully, Hitbox.new(bully, AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.2, "knockback": 0.0})))
	await _step(20)
	_check(player.state != Entity.State.ATTACK and battle.hazards.is_empty(), "SHOT: getting hit before the release moment cancels the cast - nothing is thrown")

	# 持续区域(Searing Ground): 0.2 秒那一下在人物前面 120 像素开出来, 开出来先结算一次
	await _clear_field(main)
	var tick := roundi(14.0 * float(player.attack_power) / 100.0)
	var slows := [0]
	battle.debuff_applied.connect(func(_t: Entity, _d: Dictionary, _s: Entity) -> void: slows[0] += 1)
	var dummy := _spawn_monster(main, "slime", Vector2(520.0, lane))
	dummy.max_hp = 5000
	dummy.hp = 5000
	var taken := [0]
	dummy.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: taken[0] += 1)
	var pos0 := dummy.global_position
	_check(await _cast_now(main, SkillDB.attack(ground, 1)), "FIELD: setup - Searing Ground cast from its attack data")
	var opened := await _until(func() -> bool: return not battle.hazards.is_empty(), 20)
	var field: Field = battle.hazards[0] if not battle.hazards.is_empty() else null
	_check(opened and field != null and field is Field and field.global_position == player.global_position + Vector2(120.0, 0.0) and field.get_parent() == _room(main).arena and field.hitboxes.is_empty()
		and taken[0] == 1 and dummy.hp == 5000 - tick,
		"FIELD: at 0.2 s a patch opens 120 px in front of the player (under the arena, above the ground drawing) and strikes at once (14%% of the attack power = %d); its per-beat hitbox is spent in that same frame" % tick)
	var slow: Dictionary = dummy.debuffs.get("Searing Slow", {})
	_check(dummy.debuffs.size() == 1 and is_equal_approx(float(slow.get("left", 0.0)), 2.0) and is_equal_approx(dummy.move_speed, 66.0) and dummy.attack_power == 90
		and slows[0] == 1 and _floating(main, "Searing Slow"),
		"FIELD DEBUFF: the strike leaves the monster slowed by 40%% (110 -> 66) with 10 less attack for 2 s; the name floats over it")
	await _step(26)
	_check(taken[0] == 1, "FIELD: the patch strikes on a beat (0.5 s), not every frame")
	await _step(6)
	_check(taken[0] == 2 and dummy.hp == 5000 - tick * 2 and absf(float(dummy.debuffs["Searing Slow"]["left"]) - 2.0) < 0.1,
		"FIELD: half a second after it opened it strikes again, and the debuff's clock starts over")
	_check(dummy.global_position.distance_to(pos0) < 0.5 and player.hitstop == 0.0 and player.state != Entity.State.ATTACK,
		"FIELD: knockback 0 leaves the target where it stood, and the beats never freeze the player")
	var closed := await _until(func() -> bool: return battle.hazards.is_empty(), 200)
	_check(closed and taken[0] == 6 and dummy.hp == 5000 - tick * 6 and not is_instance_valid(field) and slows[0] == 6,
		"FIELD: 3 s on a 0.5 s beat is six strikes (the first at once), then the patch is gone")
	_check(dummy.debuffs.size() == 1, "FIELD DEBUFF: the slow outlasts the patch (2 s from its last strike)")
	await _step(125)
	_check(dummy.debuffs.is_empty() and is_equal_approx(dummy.move_speed, 110.0) and dummy.attack_power == 100,
		"FIELD DEBUFF: ...and when its time is up the monster is back to its own speed and attack")

	# 不看格: 脚底落在椭圆里的都算, 哪怕和人物不在同一格; 出了椭圆的不打
	await _clear_field(main)
	var near := _spawn_monster(main, "slime", Vector2(520.0, 448.0))
	var far := _spawn_monster(main, "slime", Vector2(520.0, 480.0))
	var side := _spawn_monster(main, "slime", Vector2(640.0, lane))
	for m in [near, far, side]:
		m.max_hp = 5000
		m.hp = 5000
	slows[0] = 0
	await _cast_now(main, SkillDB.attack(ground, 1))
	var wide := await _until(func() -> bool: return not battle.hazards.is_empty(), 20)
	_check(wide and near.hp == 5000 - tick and far.hp == 5000 and side.hp == 5000 and near.debuffs.has("Searing Slow") and slows[0] == 1,
		"FIELD: a patch ignores lanes - anything whose feet are inside the ellipse is struck, one lane over or not; outside the ellipse nothing is touched")

	# 跟着人物走的
	await _clear_field(main)
	var aura := SkillDB.attack(ground, 1)
	aura.follow = true
	aura.reach = 0.0
	await _cast_now(main, aura)
	var under := await _until(func() -> bool: return not battle.hazards.is_empty(), 20)
	var halo: Field = battle.hazards[0] if not battle.hazards.is_empty() else null
	var here: bool = halo != null and halo.global_position.distance_to(player.global_position) < 1.0
	player.global_position = _at(main, Vector2(300.0, 480.0))
	await _step(1)
	_check(under and here and halo != null and halo.global_position.distance_to(player.global_position) < 1.0, "FIELD: a patch with follow on stays under the player as they move")

	# Miss 的一下不上减益; 霸体的怪照样上(不进受击状态)
	await _clear_field(main)
	player.global_position = _at(main, Vector2(400.0, lane))
	var ghost2 := _spawn_monster(main, "mirage_slime", Vector2(520.0, lane))
	ghost2.max_hp = 5000
	ghost2.hp = 5000
	ghost2.evasion = 1000.0
	await _cast_now(main, SkillDB.attack(ground, 1))
	await _step(20)
	_check(ghost2.hp == 5000 and ghost2.debuffs.is_empty(), "FIELD DEBUFF: a strike that misses leaves no debuff")
	await _clear_field(main)
	var boss := _spawn_monster(main, "ogre_boss", Vector2(520.0, lane))
	boss.max_hp = 5000
	boss.hp = 5000
	await _cast_now(main, SkillDB.attack(ground, 1))
	await _step(20)
	_check(boss.debuffs.has("Searing Slow") and is_equal_approx(boss.move_speed, 51.0) and boss.state != Entity.State.HURT and boss.hp == 5000 - tick,
		"FIELD DEBUFF: a super-armored monster takes the debuff too (85 -> 51) without ever flinching")
	await _drop(main)

	# 换房间: 飞行物 / 持续区域挂在旧房间的 World 里, 跟着旧房间一起没了
	main = await _spawn()
	await _game(main).enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells([Vector2i.ZERO, Vector2i.RIGHT], START, Vector2i.RIGHT))
	await _step(2)
	player = _player(main)
	battle = main.get_node("Battle")
	_pacify(main)
	player.global_position = _at(main, Vector2(400.0, lane))
	await _cast_now(main, SkillDB.attack(blade, 1))
	var thrown2 := await _until(func() -> bool: return not battle.hazards.is_empty(), 12)
	player._release(SkillDB.attack(ground, 1))
	_check(thrown2 and battle.hazards.size() == 2, "ROOM CHANGE: setup - a blade in the air and a patch on the ground in the starting room")
	_dungeon(main).jump_to(Vector2i.RIGHT)
	_pacify(main)
	await _step(3)
	_check(battle.hazards.is_empty(), "ROOM CHANGE: changing rooms takes the old room away, and with it everything a skill left in it")
	await _drop(main)

# ---------------------------------------------------------------- 减益的规则
## 同名的减益不叠加(剩下的时间取长的, 属性换成新的), 不同名的叠在一起、各走各的钟; 无敌 / 死了的上不了, 死了清掉;
## 人物身上的减益和增益一个算法(并进能力, 到时间回去, 重生清掉)
func _test_debuffs() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	_pacify(main)
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	await _step(3)
	var dummy := _spawn_monster(main, "ogre", Vector2(700.0, lane))
	dummy.max_hp = 5000
	dummy.hp = 5000
	var slow := {"name": "Test Slow", "time": 1.0, "stats": {"move_speed": -50.0}}
	var weak := {"name": "Test Weak", "time": 3.0, "stats": {"atk": -20.0}}
	_check(dummy.apply_debuff(slow, player) and dummy.apply_debuff(weak, player) and dummy.debuffs.size() == 2 and is_equal_approx(dummy.move_speed, 37.5)
		and dummy.attack_power == 80 and dummy.debuffs["Test Slow"]["source"] == player,
		"DEBUFF: two differently named debuffs stack (an ogre at 75 speed goes to 37.5, attack 100 goes to 80)")
	var again := {"name": "Test Slow", "time": 5.0, "stats": {"move_speed": -10.0}}
	_check(dummy.apply_debuff(again, player) and dummy.debuffs.size() == 2 and is_equal_approx(float(dummy.debuffs["Test Slow"]["left"]), 5.0) and is_equal_approx(dummy.move_speed, 67.5),
		"DEBUFF: the same debuff applied again does not stack - its clock starts over and the new numbers replace the old (5 s, slowed 10%)")
	await _step(70)
	var left0 := float(dummy.debuffs["Test Slow"]["left"])
	_check(dummy.apply_debuff(slow, player) and absf(float(dummy.debuffs["Test Slow"]["left"]) - left0) < 0.001 and is_equal_approx(dummy.move_speed, 37.5),
		"DEBUFF: a shorter reapplication does not cut the time left, but its numbers do replace the old ones (slowed 50% again)")
	await _step(130)
	_check(dummy.debuffs.size() == 1 and dummy.debuffs.has("Test Slow") and dummy.attack_power == 100 and is_equal_approx(dummy.move_speed, 37.5),
		"DEBUFF: each debuff keeps its own clock - the 3 s one is gone, the longer one is still on")
	await _step(140)
	_check(dummy.debuffs.is_empty() and is_equal_approx(dummy.move_speed, 75.0), "DEBUFF: ...and the last one comes off by itself")

	# 无敌的(起身期间)上不了; 死了的上不了、身上的也清掉
	dummy._enter_state(Entity.State.GET_UP)
	_check(not dummy.apply_debuff(weak, player), "DEBUFF: an invincible target (getting up) can't be debuffed")
	dummy.reset(dummy.global_position)
	dummy.apply_debuff(weak, player)
	dummy.die()
	_check(dummy.debuffs.is_empty() and not dummy.apply_debuff(slow, player), "DEBUFF: a dead target loses its debuffs and takes none")

	# 人物: 和增益一个算法, 并进能力; 到时间回去; 重生清掉
	await _clear_field(main)
	var source := _spawn_monster(main, "slime", Vector2(900.0, lane))
	var ap0 := player.attack_power
	var speed0 := player.move_speed
	var acc0 := player.accuracy
	var gear_speed := float(player.inventory.stat_totals().get("move_speed", 0.0))
	var gear_atk := int(player.inventory.stat_totals().get("atk", 0))
	_check(player.apply_debuff({"name": "Test Weakness", "time": 2.0, "stats": {"atk": -50, "move_speed": -50, "hit": 12}}, source)
		and player.attack_power == CharacterDB.scaled(CharacterDB.base_stat("attack", player.level) + gear_atk - 50, player.strength, "attack") and player.attack_power < ap0
		and is_equal_approx(player.move_speed, player._base_move_speed * (1.0 + (gear_speed - 50.0) / 100.0)) and player.move_speed < speed0
		and is_equal_approx(player.accuracy, acc0 + 12.0) and is_equal_approx(float(player.stat_bonuses["move_speed"]), gear_speed - 50.0),
		"PLAYER DEBUFF: on the player a debuff works like a buff with negative numbers - attack, move speed and hit rate go into the stats (slower by half, hit rate +12)")
	await _step(125)
	_check(player.debuffs.is_empty() and player.attack_power == ap0 and is_equal_approx(player.move_speed, speed0) and is_equal_approx(player.accuracy, acc0),
		"PLAYER DEBUFF: when the time is up everything is back")
	player.apply_debuff({"name": "Test Weakness", "time": 30.0, "stats": {"atk": -50}}, source)
	_check(player.attack_power < ap0, "PLAYER DEBUFF: setup - weakened again, for 30 s")
	player.reset(player.global_position)
	_check(player.debuffs.is_empty() and player.attack_power == ap0, "PLAYER DEBUFF: respawning clears it at once")
	await _drop(main)

# ---------------------------------------------------------------- 召唤物
## 召出来站在人物这边, 照抄施放那一下的人物的攻击 / 暴击 / 命中 / 等级; 自己找怪打, 打死怪的经验照常给人物; 会被怪打中、会死,
## 死了不留东西; 同时最多两只, 超了最早的消失; 到时间消失, 人物死了跟着消失, 换房间跟着走; 没有目标就跟着人物
func _test_summons() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var book := player.skills
	player.level = 20   # 满级(30)拿不到经验, 这里要能拿到
	book.add_sp(1000)
	book.learn("phantom_double", 20)
	book.set_slot(0, "phantom_double")
	_pacify(main)
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var exp0 := player.exp
	var slime := _spawn_monster(main, "slime", Vector2(700.0, lane))
	slime.max_hp = 5000
	slime.hp = 5000
	var dmg := roundi(12.0 * float(player.attack_power) / 100.0)
	var taken := [0]
	slime.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: taken[0] += 1)
	var hits: Array = []
	battle.hit_landed.connect(func(a: Entity, _t: Entity, _h: Hitbox, _n: int) -> void: hits.append(a))

	# 召出来: 0.2 秒那一下, 人物身后多出一个队伍 = 人物的怪
	_check(player.try_cast(0) and player.summons_of("phantom_double").is_empty(), "SUMMON: casting Phantom Double starts the cast motion; nothing is called yet")
	var called := await _until(func() -> bool: return not player.summons_of("phantom_double").is_empty(), 20)
	var living := player.summons_of("phantom_double")
	var s: Summon = living[0] if not living.is_empty() else null
	_check(called and s != null and s is Summon and s.get_parent() == player.get_parent() and s.team == Entity.Team.PLAYER and s.master == player and s.skill == "phantom_double"
		and s.def.id == "shadow_clone" and s.tag == null and s.level == player.level and s.max_hp == 80 and s.hp == 80 and s.attack_power == player.attack_power
		and s.crit_rate == player.crit_rate and s.accuracy == player.accuracy and s.life > 11.5 and battle.entities.has(s)
		and s.global_position.x < player.global_position.x and is_equal_approx(s.global_position.y, player.global_position.y + 12.0),
		"SUMMON: at 0.2 s a Shadow Clone appears behind the player, on the player's team, registered like any fighter - with the player's level / attack / crit / accuracy and 12 s of life")

	# 它自己找怪打: 走过去、同格了出手, 伤害按人物的攻击力算(12%); 打中了是人物这边打的(黄字), 不涨人物的特殊能力条
	var aura0 := player.special
	var fought := await _until(func() -> bool: return taken[0] > 0, 150)
	var number := _floating_node(main, "-%d" % dmg)
	_check(fought and slime.hp == 5000 - dmg and hits == [s] and is_equal_approx(player.special, aura0) and number != null and number.color == Color("ffd96a"),
		"SUMMON: the clone walks up to the monster, lines up with its lane and strikes it for 12%% of the player's attack power (%d); the number is the player side's yellow, the gauge does not move" % dmg)
	var power0 := s.attack_power
	player.attack_power += 100
	_check(s.attack_power == power0, "SUMMON: the clone keeps the attack it was called with - the player's stats changing later do not reach it")
	player.attack_power -= 100

	# 打死了怪: 经验照常给人物
	slime.hp = 1
	var killed := await _until(func() -> bool: return slime.is_dead(), 150)
	_check(killed and player.exp == exp0 + CharacterDB.monster_exp(5, 1, 20), "SUMMON: a monster the clone kills gives the player its exp as usual")

	# 它会被怪打中、会死; 死了不留东西
	s.ai_enabled = false
	s.global_position = _at(main, Vector2(600.0, lane))
	var ogre := _spawn_monster(main, "ogre", Vector2(660.0, lane))
	ogre.facing = -1
	var hp0 := s.hp
	ogre.start_attack(ogre.attack)
	var hurt := await _until(func() -> bool: return s.hp < hp0, 40)
	_check(hurt and s.hp == hp0 - 18 and s.state == Entity.State.HURT, "SUMMON: a monster's attack can hit a clone - it has HP like anyone else")
	var exp1 := player.exp
	var drops0 := _ground(s.get_parent()).size() + _piles(s.get_parent()).size()
	s.take_hit(player, Hitbox.new(player, _lethal_def()))
	_check(s.is_dead() and not player.summons_of("phantom_double").has(s), "SUMMON: a beaten clone dies like anything else and no longer counts as out")
	var gone := await _until_freed(s, 200)
	_check(gone and player.exp == exp1 and _ground(ogre.get_parent()).size() + _piles(ogre.get_parent()).size() == drops0,
		"SUMMON: a clone that dies leaves nothing behind - no exp, no loot")

	# 同时最多两只: 第三只出来时最早的那只消失
	await _clear_field(main)
	var seg := SkillDB.attack(SkillDB.skill("phantom_double"), 1)
	player._release(seg)
	player._release(seg)
	var pair := player.summons_of("phantom_double")
	var first: Summon = pair[0]
	_check(pair.size() == 2 and pair[1] != first, "SUMMON: two clones can be out at once (the skill's max)")
	player._release(seg)
	pair = player.summons_of("phantom_double")
	_check(pair.size() == 2 and not pair.has(first) and first.is_gone() and is_instance_valid(first), "SUMMON: calling a third one sends the oldest away")
	var faded := await _until_freed(first, 60)
	_check(faded and player.summons_of("phantom_double").size() == 2, "SUMMON: the one sent away fades out and is freed")

	# 到时间消失
	var two := player.summons_of("phantom_double")
	var timed: Summon = two[0]
	timed.life = 0.05
	await _step(6)
	var expiring: bool = timed.is_gone() and timed.life <= 0.0
	var vanished := await _until_freed(timed, 60)
	_check(expiring and vanished and player.summons_of("phantom_double").size() == 1, "SUMMON: when its time is up a clone fades away on its own")

	# 没有要打的: 走回人物身边, 离得近就站着
	var lone: Summon = player.summons_of("phantom_double")[0]
	lone.global_position = player.global_position + Vector2(300.0, 0.0)
	await _step(2)
	_check(lone.state == Entity.State.MOVE and lone.velocity.x < 0.0, "SUMMON: with nothing to fight a clone walks back to its master")
	var close := await _until(func() -> bool: return lone.velocity == Vector2.ZERO, 200)
	_check(close and lone.global_position.distance_to(player.global_position) <= Summon.FOLLOW_GAP + 1.0, "SUMMON: ...and waits nearby")

	# 人物死了: 跟着消失
	player.die()
	await _step(2)
	_check(lone.is_gone(), "SUMMON: when the player dies the clones go with them")
	await _step(105)   # 等 Game 的复活计时器到点, 免得它等一会儿去碰已经释放的场景
	_check(not player.is_dead() and player.summons_of("phantom_double").is_empty(), "SUMMON: the player comes back without them")
	await _drop(main)

	# 换房间: 召唤物跟着人物过去
	main = await _spawn()
	await _game(main).enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells([Vector2i.ZERO, Vector2i.RIGHT], START, Vector2i.RIGHT))
	await _step(2)
	player = _player(main)
	battle = main.get_node("Battle")
	_pacify(main)
	player._release(seg)
	var follow: Summon = player.summons_of("phantom_double")[0]
	follow.ai_enabled = false
	_dungeon(main).jump_to(Vector2i.RIGHT)
	_pacify(main)
	await _step(3)
	_check(follow.get_parent() == player.get_parent() and follow.arena == player.arena and follow.global_position.distance_to(player.global_position) < 80.0,
		"SUMMON: a clone follows its master into the next room")
	await _drop(main)

# ---------------------------------------------------------------- 空中技能
## 配了 air 的技能空中能放(没配的和原来一样不放): hover 的施放期间停在空中、动作播完接着落, 空中放出来的飞行物飞在空中;
## cast 照常下落, land 很快落地, only 只能在空中放; 悬停的时候挨了一下照常掉下去
func _test_air_skills() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var book := player.skills
	player.level = 30
	book.add_sp(1000)
	book.learn("flying_blade", 30)
	book.learn("rising_slash", 30)
	book.set_slot(0, "flying_blade")
	book.set_slot(1, "rising_slash")
	_pacify(main)
	var lane := 480.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var blade := SkillDB.skill("flying_blade")
	var weak := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.2, "knockback": 0.0})
	var jump := func() -> void:
		Input.action_press("jump")
		await _step(1)
		Input.action_release("jump")

	# 没配 air 的(升龙斩)空中还是不放, 资源不动; 配了 hover 的(飞刃)空中能放
	await jump.call()
	await _step(3)
	_check(player.is_airborne() and not player.try_cast(1) and player.state != Entity.State.ATTACK and book.cooldown_left("rising_slash") == 0.0,
		"AIR: in mid-air a skill without air (Rising Slash) still cannot be cast - no cooldown starts")
	var h0 := player.height
	_check(player.try_cast(0) and player.state == Entity.State.ATTACK and player.anim.animation == "attack_air" and player._hover, "AIR: a skill with \"air\": \"hover\" can be cast in mid-air")
	await _step(12)
	_check(is_equal_approx(player.height, h0) and player.vz == 0.0 and player.is_airborne() and player.state == Entity.State.ATTACK,
		"AIR: while casting it the player hangs at the height the cast began at (%.0f px) instead of falling" % h0)
	var thrown := await _until(func() -> bool: return not battle.hazards.is_empty(), 6)
	var high: Projectile = battle.hazards[0] if not battle.hazards.is_empty() else null
	_check(thrown and high != null and is_equal_approx(high.height, h0) and h0 > 20.0 and high.hitboxes[0].world_rect().end.y < player.global_position.y - h0,
		"AIR: the blade thrown in mid-air flies at the player's height, above the ground")
	_check(high != null and is_equal_approx(high._draw_y(), -h0 - 34.0),
		"AIR: ...and it is drawn up there too (the picture follows the hit box's height, not the ground)")

	# 落回地面之后再来一遍: 这回跳到半空放, 让刀从矮的史莱姆头上越过、砍在后面高个子的食人魔身上
	await _until(func() -> bool: return battle.hazards.is_empty(), 90)
	await _until(func() -> bool: return not player.is_airborne() and player.state != Entity.State.ATTACK, 90)
	await _step(20)
	var low := _spawn_monster(main, "slime", Vector2(640.0, lane))
	low.max_hp = 5000
	low.hp = 5000
	var tall := _spawn_monster(main, "ogre", Vector2(760.0, lane))
	tall.max_hp = 5000
	tall.hp = 5000
	var dmg := roundi(45.0 * float(player.attack_power) / 100.0)
	book._cooldowns.clear()
	await jump.call()
	var rising := await _until(func() -> bool: return player.height >= 70.0, 30)
	var h1 := player.height
	_check(rising and player.try_cast(0) and h1 >= 70.0 and h1 < 100.0, "AIR: setup - cast again part-way up a jump (%.0f px)" % h1)
	var cut := await _until(func() -> bool: return tall.hp < 5000, 80)
	_check(cut and low.hp == 5000 and tall.hp == 5000 - dmg, "AIR: a blade thrown from up high sails over a low slime and cuts the tall ogre behind it")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 40)
	_check(player.is_airborne() and player.state == Entity.State.JUMP and player.height < h1 and not player._hover, "AIR: once the motion has played out the player falls again")
	var landed := await _until(func() -> bool: return not player.is_airborne(), 120)
	_check(landed and player.height == 0.0 and player.state != Entity.State.JUMP, "AIR: ...and lands as usual")

	# 地面上放: 和普通的技能一样
	await _step(20)
	book._cooldowns.clear()
	_check(player.try_cast(0) and not player.is_airborne(), "AIR: on the ground the same skill is cast like any other")
	var low_thrown := await _until(func() -> bool: return not battle.hazards.is_empty(), 12)
	_check(low_thrown and player.height == 0.0 and player.vz == 0.0 and battle.hazards[0].height == 0.0, "AIR: nothing lifts the player - the blade flies low")

	# cast: 空中能放, 施放期间照常往下落
	await _until(func() -> bool: return battle.hazards.is_empty() and player.state != Entity.State.ATTACK, 90)
	blade.air = SkillDef.AIR_CAST
	await jump.call()
	await _step(22)   # 过了最高点、正在往下掉的时候
	var h2 := player.height
	player.start_attack(SkillDB.attack(blade, 1))
	await _step(6)
	_check(player.state == Entity.State.ATTACK and player.height < h2 - 5.0 and not player._hover, "AIR: with \"air\": \"cast\" the skill goes off in the air and the player keeps falling while casting")
	await _until(func() -> bool: return not player.is_airborne() and player.state != Entity.State.ATTACK, 120)

	# land: 一放就很快落地, 落地之后动作接着播完
	blade.air = SkillDef.AIR_LAND
	await _step(10)
	await jump.call()
	await _step(10)
	_check(player.height > 60.0, "AIR: setup - high up again")
	player.start_attack(SkillDB.attack(blade, 1))
	var quick := await _until(func() -> bool: return not player.is_airborne(), 12)
	_check(quick and player.vz == 0.0 and player.state == Entity.State.ATTACK and player.attack_time < 0.4, "AIR: with \"air\": \"land\" the player drops to the ground in a few frames while the motion is still playing")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 40)
	_check(not player.is_airborne() and player.state != Entity.State.JUMP, "AIR: ...and the cast ends on the ground")

	# only: 只能在空中放——地面上不放(不扣蓝、不进冷却), 空中放得出来
	blade.air = SkillDef.AIR_ONLY
	await _step(10)
	book._cooldowns.clear()
	var mp0: float = player.mp
	_check(not player.try_cast(0) and player.state != Entity.State.ATTACK and book.cooldown_left("flying_blade") == 0.0 and player.mp >= mp0,
		"AIR: with \"air\": \"only\" the skill is refused on the ground (no MP, no cooldown)")
	await jump.call()
	await _step(3)
	_check(player.try_cast(0) and player.state == Entity.State.ATTACK and book.cooldown_left("flying_blade") > 5.0, "AIR: ...and goes off in the air")

	# 悬停的动作里挨了一下: 照常掉下去
	blade.air = SkillDef.AIR_HOVER
	await _until(func() -> bool: return not player.is_airborne() and player.state != Entity.State.ATTACK, 150)
	await _step(30)
	var bully := _spawn_monster(main, "slime", Vector2(900.0, lane))
	book._cooldowns.clear()
	await jump.call()
	await _step(10)
	_check(player.try_cast(0) and player._hover, "AIR: setup - hanging in a cast again")
	await _step(6)
	var h3 := player.height
	player.take_hit(bully, Hitbox.new(bully, weak))
	await _step(6)
	_check(player.state == Entity.State.HURT and player.height < h3 and not player._hover, "AIR: getting hit out of a hanging cast drops the player as usual")
	await _until(func() -> bool: return player.state == Entity.State.IDLE, 150)

	# 还原成真正的配置(上面改过它的 air)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and SkillDB.skill("flying_blade").air == SkillDef.AIR_HOVER, "AIR: the real skill table is back, Flying Blade hovering")
	await _drop(main)

# ---------------------------------------------------------------- 放出去的东西在提示框里
## 技能栏上放出去的东西: 飞行物只有伤害, 持续区域多出持续时间 / 节拍 / 减益, 召唤物是召唤的是谁 / 存在多久 / 同时几只;
## 空中技能多一行说空中能放
func _test_objects_ui() -> void:
	var main := await _spawn()
	var player := _player(main)
	var book := player.skills
	var ui: CanvasLayer = main.get_node("SkillUI")
	var ids := ["flying_blade", "searing_ground", "phantom_double", "rising_slash"]
	player.level = 30
	book.add_sp(1000)
	for id in ids:
		book.learn(id, 30)
	for i in ids.size():
		book.set_slot(i, ids[i])
	await _step(2)
	var center := func(i: int) -> Vector2:
		return ui.bar_slot(i).get_global_rect().get_center()
	await _mouse_move(center.call(0))
	var rows := _tooltip_rows(ui)
	_check(rows.get("Usable in the air") == "hangs in the air while casting" and rows.get("Damage") == "45%  (53%)" and not rows.has("Debuff") and not rows.has("Interval"),
		"OBJECT UI: the tooltip of an air skill says it can be cast in the air and hangs there; a shot has no duration or debuff rows")
	await _mouse_move(center.call(1))
	rows = _tooltip_rows(ui)
	_check(rows.get("Debuff") == "Searing Slow: Physical Attack -10  (-11), Move Speed -40%  (-42%)  ·  2 s  (2.2 s)" and rows.get("Interval") == "0.5 s"
		and rows.get("Duration") == "3 s  (3.5 s)" and rows.get("Damage") == "14%  (17%)",
		"OBJECT UI: the tooltip of a field shows its damage per strike, how long it lasts, its beat and the debuff it leaves")
	await _mouse_move(center.call(2))
	rows = _tooltip_rows(ui)
	_check(rows.get("Summons") == "Shadow Clone" and rows.get("Duration") == "12 s  (14 s)" and rows.get("At most") == "2 at once" and not rows.has("Damage")
		and not rows.has("Knockdown") and not rows.has("Usable in the air"),
		"OBJECT UI: the tooltip of a summon names the creature, its life span and how many may be out - no damage, knockdown or air rows")
	await _mouse_move(center.call(3))
	rows = _tooltip_rows(ui)
	_check(not rows.has("Usable in the air") and not rows.has("Only usable in the air") and not rows.has("Debuff"), "OBJECT UI: an ordinary ground skill says nothing about the air")
	await _mouse_move(OUTSIDE)
	await _drop(main)

# ---------------------------------------------------------------- 怪物的招: 多段普攻 / 技能 / 魔法型 / 经验
## 怪物表里的招: 普攻能写多段、技能带冷却 / 距离 / 权重, 判定段同 skills.json(近身 / 飞行物 / 持续区域 + 减益);
## 魔法型(magic)、防御、经验写在怪物表里; spawn 出来的怪带着自己的一份; 写错的地方 MonsterDB 会报出来
func _test_monster_moves_config() -> void:
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "MONSTER MOVES CONFIG: monsters.json loads without errors  %s" % str(MonsterDB.errors))
	var slime := MonsterDB.monster("slime")
	var blade := MonsterDB.monster("blade_slime")
	var hex_ := MonsterDB.monster("hex_slime")
	var spore := MonsterDB.monster("spore_slime")
	var warlord := MonsterDB.monster("ogre_warlord")
	_check(slime != null and slime.attack != null and slime.attack.segments.is_empty() and slime.skills.is_empty() and slime.exp == 5
		and slime.defense == 0.0 and slime.magic_defense == 0.0 and not slime.attack.magic and slime.keep_distance == 0.0,
		"MONSTER MOVES CONFIG: the old single-segment attack still reads as one move with no skills; the old monsters have no defenses, no distance to keep, physical attacks")
	var a: AttackDef = blade.attack if blade != null else null
	var second: AttackDef = a.segments[0] if a != null and not a.segments.is_empty() else null
	_check(a != null and a.kind == AttackDef.Kind.MELEE and a.damage == 5 and is_equal_approx(a.active_from, 0.12) and is_equal_approx(a.active_to, 0.2)
		and is_equal_approx(a.duration, 0.7) and a.lunge == 90.0 and a.segments.size() == 1 and second != null and second.damage == 7
		and is_equal_approx(second.active_from, 0.34) and is_equal_approx(second.active_to, 0.44) and second.duration == a.duration
		and second.anim == a.anim and second.lunge == a.lunge and second.knockback == 180.0 and a.knockback == 60.0 and not a.magic,
		"MONSTER MOVES CONFIG: a basic attack written with hits is two segments in a row (5, then 7); each segment carries the motion's animation / length / lunge and its own numbers")
	_check(hex_ != null and hex_.attack != null and hex_.attack.magic and hex_.defense == 20.0 and hex_.magic_defense == 60.0 and hex_.exp == 8
		and hex_.skills.size() == 1 and hex_.skills[0].display_name == "Hex Bolt" and hex_.skills[0].cooldown == 5.0 and hex_.skills[0].range == Vector2(0.0, 200.0)
		and hex_.skills[0].weight == 1.0 and hex_.skills[0].attack.kind == AttackDef.Kind.SHOT and hex_.skills[0].attack.magic
		and hex_.skills[0].attack.shot_speed == 260.0 and hex_.skills[0].attack.range == 360.0 and not hex_.skills[0].attack.pierce
		and hex_.skills[0].attack.debuff == {"name": "Hexed", "time": 4.0, "stats": {"move_speed": -30.0}}
		and hex_.skills[0].attack.fx_color == Color("c07cf0") and is_equal_approx(hex_.skills[0].attack.fx_size, 0.8) and hex_.attack.fx_color == Color("c07cf0"),
		"MONSTER MOVES CONFIG: a magic monster: a magic basic attack, defenses and exp of its own, and a skill that throws a non-piercing magic bolt that reaches 200 px and leaves a slow")
	_check(spore != null and spore.attack == null and spore.keep_distance == 240.0 and spore.skills.size() == 2
		and spore.skills[0].display_name == "Spore Shot" and spore.skills[0].cooldown == 2.5 and spore.skills[0].range == Vector2(120.0, 520.0)
		and spore.skills[0].attack.kind == AttackDef.Kind.SHOT and not spore.skills[0].attack.pierce and not spore.skills[0].attack.super_armor
		and spore.skills[1].display_name == "Spore Burst" and spore.skills[1].cooldown == 8.0 and spore.skills[1].range == Vector2(0.0, 130.0) and spore.skills[1].attack.super_armor
		and spore.skills[1].attack.kind == AttackDef.Kind.FIELD and spore.skills[1].attack.field_time == 3.0 and is_equal_approx(spore.skills[1].attack.interval, 0.6)
		and spore.skills[1].attack.radius == Vector2(110.0, 44.0) and spore.skills[1].attack.reach == 0.0 and not spore.skills[1].attack.follow
		and str(spore.skills[1].attack.debuff["name"]) == "Spored" and spore.skills[1].attack.debuff["stats"] == {"atk": -20.0, "matk": -20.0},
		"MONSTER MOVES CONFIG: a ranged monster: no basic attack, a distance to keep, a projectile skill with a minimum range and an armoured field skill that opens under its own feet")
	var spin: AttackDef = warlord.skills[0].attack if warlord != null and not warlord.skills.is_empty() else null
	_check(warlord != null and warlord.attack != null and warlord.attack.segments.size() == 1 and warlord.skills.size() == 3 and spin != null
		and warlord.skills[0].display_name == "Whirlwind" and warlord.skills[0].weight == 2.0 and warlord.skills[0].cooldown == 7.0 and warlord.skills[0].range == Vector2(0.0, 150.0)
		and spin.segments.size() == 2 and spin.super_armor and spin.launch == 0.0 and (spin.segments[1] as AttackDef).launch == 380.0
		and warlord.skills[1].display_name == "Ground Slam" and warlord.skills[1].attack.kind == AttackDef.Kind.FIELD and warlord.skills[1].attack.reach == 90.0
		and warlord.skills[1].attack.field_time == 2.5 and str(warlord.skills[1].attack.debuff["name"]) == "Slowed"
		and warlord.skills[2].display_name == "Rock Throw" and warlord.skills[2].range == Vector2(200.0, 640.0) and warlord.skills[2].attack.kind == AttackDef.Kind.SHOT
		and warlord.skills[2].attack.shot_speed == 520.0 and warlord.exp == 220 and warlord.keep_distance == 0.0,
		"MONSTER MOVES CONFIG: a boss with a two-hit basic attack and three skills of every kind (a three-hit combo, a field in front, a long-range rock), each with its own cooldown / range / weight")

	# spawn: 每一招(连同后面几段)都是这只怪自己的一份, 防御 / 经验 / 保持距离也套上来; 改一只怪不碰表
	var w := MonsterDB.spawn("ogre_warlord")
	var copies: bool = w != null and w.skills.size() == 3 and w.exp == 220 and w.keep_distance == 0.0 and w._skill_cooldowns.size() == 3 and float(w._skill_cooldowns[2]) == 0.0
	if w != null:
		copies = copies and w.attack != warlord.attack and w.attack.segments[0] != warlord.attack.segments[0]
		for i in 3:
			copies = copies and w.skills[i] != warlord.skills[i].attack
			for seg in w.skills[i].segments:
				copies = copies and not warlord.skills[i].attack.segments.has(seg)
		w.attack.damage = 999
		w.skills[2].damage = 999
		w.free()
	var h := MonsterDB.spawn("hex_slime")
	var plain := MonsterDB.spawn("slime")
	_check(copies and warlord.attack.damage == 14 and warlord.skills[2].attack.damage == 20
		and h != null and h.defense == 20 and h.magic_defense == 60 and h.exp == 8 and h.attack != hex_.attack
		and plain != null and plain.skills.is_empty() and plain.exp == 5,
		"MONSTER MOVES CONFIG: spawn hands the monster its own copy of every move (the later segments too), its defenses, its exp; changing a copy never touches the table")
	if h != null:
		h.free()
	if plain != null:
		plain.free()

	# 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "m_both", "name": "Both", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10,
			"attack": {"hits": [{"from": 0.1, "to": 0.2, "box": [1, 0, 20, 20], "lunge": 5}], "damage": 5, "active_to": 0.3, "magic": "yes", "fx": {"color": "blue", "size": 0}}},
		{"id": "m_summon", "name": "Summoner", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10, "exp": 1.5, "def": -1,
			"skills": [
				{"name": "Pet", "hits": [{"kind": "summon", "from": 0.1, "monster": "shadow_clone", "time": 3}]},
				{"name": "No Hits"},
				{"name": "Late", "hits": [{"kind": "shot", "from": 0.9, "box": [0, 0, 20, 20]}]},
				"junk",
			]},
		{"id": "m_badskill", "name": "Bad Skill", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10,
			"skills": [
				{"name": "Overlap", "duration": 0.5, "range": [5, 2], "cooldown": -1, "weight": 0, "extra": 1,
					"hits": [{"from": 0.1, "to": 0.3, "box": [1, 0, 20, 20]}, {"from": 0.2, "to": 0.4, "box": [1, 0, 20, 20]}, {"from": 0.3, "to": 0.6, "box": [1, 0, 20, 20]}]},
				{"name": "Bad Shot", "hits": [{"kind": "shot", "from": 0.1, "box": [0, 0, 0, 20], "speed": 0, "range": -5, "pierce": "yes", "debuff": {"name": "", "time": 0, "stats": {"luck": -1}}}]},
				{"name": "Bad Field", "hits": [{"kind": "field", "from": 0.1, "time": 0, "interval": -1, "radius": [0, 30], "reach": -3, "follow": 1}]},
				{"name": "Weak Hex", "hits": [{"from": 0.1, "to": 0.2, "box": [1, 0, 20, 20], "debuff": {"name": "Test Weak", "time": -2, "stats": {"atk": "low", "def": -5}}}]},
			]},
		{"id": "m_old", "name": "Old", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10, "exp_table": "slime"},
	]})
	MonsterDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := MonsterDB.errors
	var keep := MonsterDB.ids()
	_check(keep == ["m_both", "m_summon", "m_badskill", "m_old"], "MONSTER MOVE VALIDATION: broken moves are reported instead of crashing (every monster is kept, %d)  %s" % [keep.size(), str(keep)])
	_check(bad.size() == 36
		and _reports(bad, "hits[0] 里有不认识的字段 'lunge'") and _reports(bad, "写了 hits(多段判定)就不能再写单段的 damage") and _reports(bad, "就不能再写单段的 active_to")
		and _reports(bad, "的 magic 只能是 true / false") and _reports(bad, "fx.color 要是一个颜色") and _reports(bad, "fx.size 要 > 0")
		and _reports(bad, "exp(1 级时的经验) 要是一个 >= 0 的整数") and _reports(bad, "的 def(物理防御) 要是一个 >= 0 的数")
		and _reports(bad, "怪物的招里不能放召唤物") and _reports(bad, "技能的判定段要写在 hits 里") and _reports(bad, "from(0.90) 超过了动作的时长 duration(0.40)") and _reports(bad, "skills[3] 不是一个对象")
		and _reports(bad, "skills[2] 的 hits[0] 的 speed 要 > 0") and str(bad).count("的 range 要 > 0") == 2 and str(bad).count("extra") == 1
		and _reports(bad, "range 要是 [最近, 最远]") and _reports(bad, "skills[0] 的 cooldown 要是一个 >= 0 的数") and _reports(bad, "skills[0] 的 weight 要 > 0") and _reports(bad, "skills[0] 里有不认识的字段 'extra'")
		and str(bad).count("和上一段判定在时间上重叠了") == 2 and _reports(bad, "to(0.60) 超过了动作的时长 duration(0.50)")
		and _reports(bad, "向前长度和高度要 > 0") and _reports(bad, "的 speed 要 > 0") and _reports(bad, "的 range 要 > 0") and _reports(bad, "pierce 只能是 true / false")
		and _reports(bad, "减益要有 name") and _reports(bad, "里有不认识的属性 'luck'") and _reports(bad, "debuff 的 time 要 > 0") and _reports(bad, "stats.atk 要是一个数")
		and _reports(bad, "的 time 要 > 0") and _reports(bad, "的 interval 要 > 0") and _reports(bad, "radius 要是 [x, y]") and _reports(bad, "的 reach 要是一个 >= 0 的数") and _reports(bad, "follow 只能是 true / false")
		and _reports(bad, "里有不认识的字段 'exp_table'"),
		"MONSTER MOVE VALIDATION: all %d problems in the broken moves are reported (expected 36, each once): single-segment keys next to hits, a summon, a late release, a bad range / cooldown / weight, overlapping hits and a window past the motion, bad boxes / speeds / debuffs / fields, the old exp_table  %s" % [bad.size(), str(bad)])
	var both := MonsterDB.monster("m_both")
	var summoner := MonsterDB.monster("m_summon")
	var badskill := MonsterDB.monster("m_badskill")
	_check(both != null and both.attack != null and both.attack.segments.is_empty() and both.attack.damage == 10 and not both.attack.magic and both.attack.fx_size == 1.0
		and both.attack.fx_color == AttackDef.new().fx_color,
		"MONSTER MOVE VALIDATION: an attack that mixes both writings keeps only its hits with the default numbers (damage 10, physical, plain fx)")
	_check(summoner != null and summoner.skills.size() == 1 and summoner.skills[0].display_name == "Late" and is_equal_approx(summoner.skills[0].attack.active_from, 0.4)
		and summoner.skills[0].attack.active_to == summoner.skills[0].attack.active_from and summoner.skills[0].attack.shot_speed == MonsterDB.DEFAULT_SHOT_SPEED
		and summoner.exp == 0 and summoner.defense == 0.0,
		"MONSTER MOVE VALIDATION: a skill with no usable hit is dropped (the summoner keeps one skill); a release later than the motion is pulled back to its end; a fractional exp and a negative defense become 0")
	_check(badskill != null and badskill.skills.size() == 4 and badskill.skills[0].range == Vector2(0.0, 60.0) and badskill.skills[0].cooldown == 5.0 and badskill.skills[0].weight == 1.0
		and badskill.skills[0].attack.segments.size() == 2,
		"MONSTER MOVE VALIDATION: a broken skill range / cooldown / weight fall back to the attack range, 5 s and a weight of 1; overlapping hits are still all read")
	var poor: AttackDef = badskill.skills[1].attack if badskill != null and badskill.skills.size() > 1 else null
	var swamp: AttackDef = badskill.skills[2].attack if badskill != null and badskill.skills.size() > 2 else null
	var weak: AttackDef = badskill.skills[3].attack if badskill != null and badskill.skills.size() > 3 else null
	_check(poor != null and poor.kind == AttackDef.Kind.SHOT and poor.shot_speed == MonsterDB.DEFAULT_SHOT_SPEED and poor.range == MonsterDB.DEFAULT_SHOT_RANGE and poor.pierce
		and poor.box == AttackDef.new().box and poor.debuff.is_empty(),
		"MONSTER MOVE VALIDATION: a broken shot gets the default speed / range / box, pierces, and loses a debuff without a name")
	_check(swamp != null and swamp.kind == AttackDef.Kind.FIELD and swamp.field_time == 1.0 and swamp.interval == MonsterDB.DEFAULT_FIELD_INTERVAL
		and swamp.radius == MonsterDB.DEFAULT_FIELD_RADIUS and swamp.reach == 0.0 and not swamp.follow,
		"MONSTER MOVE VALIDATION: a broken field lasts 1 s with the default interval / radius, opens under the monster and stays put")
	_check(weak != null and weak.debuff == {"name": "Test Weak", "time": 1.0, "stats": {"def": -5.0}},
		"MONSTER MOVE VALIDATION: a debuff with a bad time keeps its good stats and lasts 1 s; an unknown stat is dropped")
	_check(MonsterDB.has("m_old") and MonsterDB.monster("m_old").exp == 0,
		"MONSTER MOVE VALIDATION: the old exp_table is no longer a field of the monster table (reported; the monster's exp stays 0)")
	# 重新读真正的配置
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and MonsterDB.monster("spore_slime").skills.size() == 2, "MONSTER MOVE VALIDATION: the real table loads again after the broken one")

## 怪物出招(和 DNF 的怪物一样按冷却和距离): 两段的普攻挨两下; 技能按距离 / 冷却 / 权重抽; 远程怪放飞行物、脚下放区域、
## 给人物上减益, 都和人物的同一套规则(攻击者是那只怪、打中了它不顿帧); 远程怪保持距离; 魔法型的攻击吃人物的魔法防御
func _test_monster_moves() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	_pacify(main)
	var lane := 416.0
	player.max_hp = 5000
	player.hp = 5000
	var hits := [0]
	var total := [0]
	var attackers: Array = []
	var casts: Array = []
	var on_hit := func(attacker: Entity, target: Entity, _hitbox: Hitbox, damage: int) -> void:
		if target == player:
			hits[0] += 1
			total[0] += damage
			attackers.append(attacker)
	var on_cast := func(m: Monster, s: MonsterDef.Skill) -> void:
		casts.append([m, s.display_name])
	battle.hit_landed.connect(on_hit)
	battle.monster_skill.connect(on_cast)

	# 两段的普攻(利刃史莱姆): 一招里先后两下, 每一下是新的判定框、各掷各的命中; 播完没有第三下
	var blade := _spawn_monster(main, "blade_slime", Vector2(700.0, lane))
	player.global_position = _at(main, Vector2(660.0, lane))
	await _step(2)
	blade.facing = -1
	var first: AttackDef = blade.attack
	var second: AttackDef = blade.attack.segments[0]
	var both_hits := _damage(blade, player, first) + _damage(blade, player, second)
	var hp0 := player.hp
	_check(blade.start_attack(blade.attack) and _strikes_of(blade).is_empty() and blade.state == Entity.State.ATTACK,
		"MULTI-HIT: the two-hit basic attack starts like any move; nothing is active before the first window")
	var landed := await _until(func() -> bool: return hits[0] >= 2, 90)
	_check(landed and hits[0] == 2 and player.hp == hp0 - both_hits and attackers == [blade, blade],
		"MULTI-HIT: the player in front of it is struck twice by one move, 5 and then 7 (%d in all)" % both_hits)
	await _step(30)
	_check(hits[0] == 2 and _strikes_of(blade).is_empty() and blade.state != Entity.State.ATTACK, "MULTI-HIT: ...and that is the whole move: nothing further comes out of it")

	# 出哪一招: 同格时在"间隔过了、冷却好了、距离合适"的招里按权重抽(战争领主: 普攻 0 ~ 125, 旋风斩 0 ~ 150 权重 2, 震地 0 ~ 220, 投石 200 ~ 640)
	await _clear_field(main)
	var lord := _spawn_monster(main, "ogre_warlord", Vector2(900.0, lane))
	var tally := func(dist: float) -> Dictionary:
		var c := {}
		for i in 400:
			var pick: int = lord._pick_move(dist)
			c[pick] = int(c.get(pick, 0)) + 1
		return c
	var close: Dictionary = tally.call(100.0)
	_check(close.size() == 3 and close.has(Monster.BASIC) and close.has(0) and close.has(1) and absi(int(close[0]) - 200) < 45
		and absi(int(close[1]) - 100) < 40 and absi(int(close[Monster.BASIC]) - 100) < 40,
		"MONSTER SKILLS: up close the warlord rolls a die between its basic attack, Whirlwind and Ground Slam by weight (1 : 2 : 1)  %s" % str(close))
	var mid: Dictionary = tally.call(130.0)
	_check(tally.call(180.0) == {1: 400} and tally.call(300.0) == {2: 400} and tally.call(700.0) == {Monster.NO_MOVE: 400}
		and mid.size() == 2 and mid.has(0) and mid.has(1),
		"MONSTER SKILLS: the distance picks the skill: 180 px only Ground Slam reaches, 300 px only Rock Throw, past every range nothing; at 130 px the basic attack is out but Whirlwind and Ground Slam are in")
	lord._cooldown = 0.5
	_check(lord._pick_move(100.0) == Monster.NO_MOVE, "MONSTER SKILLS: right after a move the interval between moves (attack_cooldown) blocks every move, skills included")
	lord._cooldown = 0.0
	lord._skill_cooldowns = PackedFloat32Array([0.0, 3.0, 0.0])
	var resting: Dictionary = tally.call(100.0)
	_check(resting.size() == 2 and resting.has(Monster.BASIC) and resting.has(0) and lord._pick_move(180.0) == Monster.NO_MOVE,
		"MONSTER SKILLS: a skill on cooldown leaves the die (Ground Slam cooling: up close only the basic attack and Whirlwind, at 180 px nothing)")
	lord.global_position = _at(main, Vector2(1100.0, 300.0))
	lord.aggro_range = 10.0
	lord._cooldown = 2.0
	lord._skill_cooldowns = PackedFloat32Array([1.0, 0.0, 5.0])
	lord.ai_enabled = true
	await _step(60)
	_check(absf(lord._cooldown - 1.0) < 0.05 and lord._skill_cooldowns[0] < 0.01 and lord._skill_cooldowns[1] < 0.01 and absf(lord._skill_cooldowns[2] - 4.0) < 0.05,
		"MONSTER SKILLS: the move interval and every skill's cooldown run down with time (1 s later: 2 -> 1, 1 -> 0, 5 -> 4)")
	lord.ai_enabled = false

	# 真的出招: 人物在跟前, 候选里只有旋风斩(其余的技能压着冷却、普攻的距离调成 0): 出招、报技能名、冷却开始走、三下都打在人物身上
	lord.aggro_range = 520.0
	lord.global_position = _at(main, Vector2(760.0, lane))
	lord.attack_range = 0.0
	lord._cooldown = 0.0
	lord._skill_cooldowns = PackedFloat32Array([0.0, 99.0, 99.0])
	player.reset(_at(main, Vector2(690.0, lane)))
	player.max_hp = 5000
	player.hp = 5000
	await _step(2)
	var whirl: AttackDef = lord.skills[0]
	var spin_damage := _damage(lord, player, whirl) + _damage(lord, player, whirl.segments[0]) + _damage(lord, player, whirl.segments[1])
	var n0: int = hits[0]
	var sum0: int = total[0]
	lord.ai_enabled = true
	await _step(1)
	_check(lord.state == Entity.State.ATTACK and lord.attack_def == whirl and lord.facing == -1 and casts == [[lord, "Whirlwind"]]
		and is_equal_approx(lord._skill_cooldowns[0], 8.0) and is_equal_approx(lord._cooldown, 2.8) and _floating(main, "Whirlwind"),
		"MONSTER SKILLS: the AI casts Whirlwind when it is the skill in range: its own cooldown (7 s) and the move interval (1.8 s) start with the motion's length added, and its name floats over the monster")
	lord.ai_enabled = false
	var spun := await _until(func() -> bool: return hits[0] >= n0 + 3, 90)
	_check(spun and total[0] == sum0 + spin_damage and player.is_airborne() and attackers.slice(-3) == [lord, lord, lord],
		"MONSTER SKILLS: Whirlwind is a three-hit combo (10 + 10 + 16 before defense, %d in all) and the last hit launches the player" % spin_damage)
	await _until(func() -> bool: return lord.state != Entity.State.ATTACK, 40)
	_check(hits[0] == n0 + 3 and lord._skill_cooldowns[0] > 4.0, "MONSTER SKILLS: ...and Whirlwind is then out of the running for a while (cooling)")

	# 投石: 人物在 300 px 外(只有投石够得着): 到了时刻从怪物身上飞出去一块石头, 朝它面对的方向飞, 打中人物挑飞, 不穿透, 怪物不顿帧
	await _clear_field(main)
	player.reset(_at(main, Vector2(460.0, lane)))
	player.max_hp = 5000
	player.hp = 5000
	lord = _spawn_monster(main, "ogre_warlord", Vector2(760.0, lane))
	lord.attack_range = 0.0
	lord._skill_cooldowns = PackedFloat32Array([99.0, 99.0, 0.0])
	await _step(2)
	var rock: AttackDef = lord.skills[2]
	n0 = hits[0]
	sum0 = total[0]
	lord.ai_enabled = true
	var flying := await _until(func() -> bool: return not battle.hazards.is_empty(), 25)
	var stone: Projectile = battle.hazards[0] if not battle.hazards.is_empty() else null
	lord.ai_enabled = false
	_check(flying and stone != null and stone is Projectile and stone.caster == lord and stone.get_parent() == lord.get_parent() and stone.facing == -1
		and stone.hitboxes.size() == 1 and stone.hitboxes[0].attacker == lord and stone.def == rock and casts.slice(-1) == [[lord, "Rock Throw"]],
		"MONSTER SKILLS: Rock Throw puts a stone into the room at its release moment, flying the way the monster faces; the attacker on the stone's hitbox is the monster")
	var stoned := await _until(func() -> bool: return hits[0] > n0, 90)
	_check(stoned and total[0] == sum0 + _damage(lord, player, rock) and player.is_airborne() and battle.hazards.is_empty() and lord.hitstop == 0.0
		and attackers.slice(-1) == [lord],
		"MONSTER SKILLS: the stone flies the 300 px, hits the player for the rock's damage, launches him and is spent (no piercing); the monster behind gets no hitstop")

	# 远程怪(孢子史莱姆, 没有普攻): 人物在 400 px 外, 同格就吐孢子弹
	await _clear_field(main)
	player.reset(_at(main, Vector2(300.0, lane)))
	player.max_hp = 5000
	player.hp = 5000
	var spore := _spawn_monster(main, "spore_slime", Vector2(700.0, lane))
	await _step(2)
	var puff_skill: AttackDef = spore.skills[0]
	n0 = hits[0]
	sum0 = total[0]
	spore.ai_enabled = true
	flying = await _until(func() -> bool: return not battle.hazards.is_empty(), 16)
	var puff: Projectile = battle.hazards[0] if not battle.hazards.is_empty() else null
	spore.ai_enabled = false
	_check(flying and puff != null and puff is Projectile and puff.caster == spore and puff.def == puff_skill and casts.slice(-1) == [[spore, "Spore Shot"]],
		"MONSTER SKILLS: a ranged monster with no basic attack fights with its skills: 400 px away on the same lane it shoots a Spore Shot")
	var puffed := await _until(func() -> bool: return hits[0] > n0, 90)
	_check(puffed and total[0] == sum0 + _damage(spore, player, puff_skill) and battle.hazards.is_empty()
		and spore._skill_cooldowns[0] > 1.0 and spore._skill_cooldowns[0] < 2.95 and spore._skill_cooldowns[1] <= 0.0,
		"MONSTER SKILLS: the spore hits the player for the shot's damage and is spent; that skill is cooling while the other one is still ready")

	# 孢子爆发: 人物贴着它(100 px, 孢子弹要至少 120 px): 脚下开一片区域, 开出来先结算一下, 人物被减弱; 这边的怪不挨打
	spore._cooldown = 0.0
	spore._skill_cooldowns = PackedFloat32Array([99.0, 0.0])
	player.reset(_at(main, Vector2(600.0, lane)))
	player.max_hp = 5000
	player.hp = 5000
	var bystander := _spawn_monster(main, "slime", Vector2(740.0, lane))
	var burst: AttackDef = spore.skills[1]
	var burst_damage := _damage(spore, player, burst)
	var gear_atk := int(player.inventory.stat_totals().get("atk", 0))
	var gear_matk := int(player.inventory.stat_totals().get("matk", 0))
	var spore_hp0 := bystander.hp
	n0 = hits[0]
	sum0 = total[0]
	spore.ai_enabled = true
	await _step(1)
	_check(spore.state == Entity.State.ATTACK and spore.attack_def == burst and casts.slice(-1) == [[spore, "Spore Burst"]],
		"MONSTER SKILLS: the player standing right next to it brings out Spore Burst (the shot needs at least 120 px)")
	spore.ai_enabled = false
	var opened := await _until(func() -> bool: return not battle.hazards.is_empty(), 20)
	var cloud: Hazard = battle.hazards[0] if not battle.hazards.is_empty() else null
	var ticked := await _until(func() -> bool: return hits[0] > n0, 4)
	_check(opened and ticked and cloud != null and cloud is Field and cloud.caster == spore and cloud.get_parent() == _room(main).arena
		and cloud.global_position.distance_to(spore.global_position) < 0.5 and player.debuffs.has("Spored") and player.debuffs["Spored"]["source"] == spore and _floating(main, "Spored")
		and player.attack_power == CharacterDB.scaled(CharacterDB.base_stat("attack", player.level) + gear_atk - 20, player.strength, "attack")
		and player.magic_power == CharacterDB.scaled(CharacterDB.base_stat("magic_attack", player.level) + gear_matk - 20, player.intelligence, "magic_attack")
		and spore.hitstop == 0.0,
		"MONSTER SKILLS: Spore Burst opens a field under the monster's own feet (on the arena) and ticks at once: the player inside is hit and left Spored (-20 physical / magic attack); the monster gets no hitstop")
	await _step(200)
	_check(hits[0] == n0 + 5 and total[0] == sum0 + 5 * burst_damage and battle.hazards.is_empty() and bystander.hp == spore_hp0
		and attackers.slice(-5) == [spore, spore, spore, spore, spore],
		"MONSTER SKILLS: the field ticks every 0.6 s for 3 s (five hits in all, no sixth one at the end), never touches a monster on its own side, then disappears")

	# 远程怪保持距离: 招都在冷却时, 逼到 240 的 6 成(144)以内它往后退(朝着人物), 144 ~ 240 之间站着, 再远了跟上来
	spore._skill_cooldowns = PackedFloat32Array([99.0, 99.0])
	spore._cooldown = 0.0
	spore.ai_enabled = true
	player.global_position = _at(main, Vector2(spore.global_position.x - 100.0, lane))
	await _step(1)
	var backs: bool = spore.state == Entity.State.MOVE and spore.velocity.x > 0.0 and spore.velocity.y == 0.0 and spore.facing == -1
	player.global_position = _at(main, Vector2(spore.global_position.x - 200.0, lane))
	await _step(1)
	var stands: bool = spore.state == Entity.State.IDLE and spore.velocity == Vector2.ZERO
	player.global_position = _at(main, Vector2(spore.global_position.x - 320.0, lane))
	await _step(1)
	var follows: bool = spore.state == Entity.State.MOVE and spore.velocity.x < 0.0 and spore.velocity.y == 0.0
	_check(backs and stands and follows and casts.size() == 4, "MONSTER SKILLS: a ranged monster keeps its distance while its skills cool: too close it backs away facing the player, at home ground it stands, too far it follows")
	spore.ai_enabled = false

	# 魔法型的怪(咒术史莱姆): 咒术弹是魔法的飞行物, 打中了留一个减速 4 秒的减益
	await _clear_field(main)
	player.reset(_at(main, Vector2(610.0, lane)))
	player.max_hp = 5000
	player.hp = 5000
	var hex_ := _spawn_monster(main, "hex_slime", Vector2(760.0, lane))
	hex_.attack_range = 0.0
	await _step(2)
	var bolt: AttackDef = hex_.skills[0]
	var speed0 := player.move_speed
	var gear_speed := float(player.inventory.stat_totals().get("move_speed", 0.0))
	n0 = hits[0]
	sum0 = total[0]
	hex_.ai_enabled = true
	flying = await _until(func() -> bool: return not battle.hazards.is_empty(), 16)
	var orb: Projectile = battle.hazards[0] if not battle.hazards.is_empty() else null
	hex_.ai_enabled = false
	_check(flying and orb != null and orb.caster == hex_ and orb.def == bolt and orb.def.magic and casts.slice(-1) == [[hex_, "Hex Bolt"]],
		"MAGIC MONSTER: a magic monster throws Hex Bolt, a magic projectile")
	var hexed := await _until(func() -> bool: return hits[0] > n0, 90)
	_check(hexed and total[0] == sum0 + _damage(hex_, player, bolt) and player.debuffs.has("Hexed") and player.debuffs["Hexed"]["source"] == hex_
		and is_equal_approx(player.move_speed, player._base_move_speed * (1.0 + (gear_speed - 30.0) / 100.0)) and player.move_speed < speed0 and _floating(main, "Hexed"),
		"MAGIC MONSTER: the bolt hits for magic damage and leaves Hexed on the player (30% slower for 4 s)")
	await _step(250)
	_check(not player.debuffs.has("Hexed") and is_equal_approx(player.move_speed, speed0), "MAGIC MONSTER: when Hexed wears off the player's speed is back")

	# 魔法防御有用了: 魔法的攻击按人物的魔法防御减免(物理防御再高也没用), 物理的攻击反过来
	var zap := _damage(hex_, player, hex_.attack)
	var bite_def := MonsterDB.monster("slime").attack
	var bite := _damage(hex_, player, bite_def)
	player.apply_debuff({"name": "Test Ward", "time": 20.0, "stats": {"mdef": 200, "def": 1000}}, hex_)
	var zap2 := _damage(hex_, player, hex_.attack)
	var bite2 := _damage(hex_, player, bite_def)
	_check(zap == 8 and bite > 1 and player.magic_defense >= 200 and player.defense > 1000 and zap2 == 4 and bite2 == 1 and hex_.attack.magic and not bite_def.magic,
		"MAGIC MONSTER: with 200 magic defense the magic bite drops from 8 to 4 while 1000 physical defense does nothing for it - and the other way round for a physical attack (6 -> 1)  [%d -> %d, %d -> %d; mdef %d def %d]" % [zap, zap2, bite, bite2, player.magic_defense, player.defense])
	player.reset(player.global_position)
	# 怪物自己的防御: 20 / 60, 人物打它按防御减免; 减防的减益对它有意义了
	var raw_phys := roundi(float(player.attack_power))      # 人物 100% 的一下: 物理按攻击力
	var raw_magic := roundi(float(player.magic_power))      # 魔法按魔法攻击力
	var phys := AttackDef.make({"damage": 100})
	var spell := AttackDef.make({"damage": 100, "magic": true})
	var soft := _spawn_monster(main, "slime", Vector2(300.0, lane))
	_check(hex_.defense == 20 and hex_.magic_defense == 60 and raw_phys != raw_magic
		and hex_.damage_taken(Hitbox.new(player, phys)) == roundi(raw_phys * 200.0 / 220.0) and hex_.damage_taken(Hitbox.new(player, phys)) < raw_phys
		and hex_.damage_taken(Hitbox.new(player, spell)) == roundi(raw_magic * 200.0 / 260.0) and hex_.damage_taken(Hitbox.new(player, spell)) < raw_magic
		and soft.damage_taken(Hitbox.new(player, spell)) == raw_magic and soft.damage_taken(Hitbox.new(player, phys)) == raw_phys,
		"MAGIC MONSTER: the monster's own defenses are read too: 20 physical / 60 magic defense soften the player's blows each on its own side; a monster without them takes it all")
	hex_.apply_debuff({"name": "Test Break", "time": 5.0, "stats": {"def": -20, "mdef": -60}}, player)
	_check(hex_.defense == 0 and hex_.magic_defense == 0 and hex_.damage_taken(Hitbox.new(player, spell)) == raw_magic and hex_.damage_taken(Hitbox.new(player, phys)) == raw_phys,
		"MAGIC MONSTER: a defense-breaking debuff now means something on a monster (both defenses stripped, the blows land in full)")

	# 放出去的东西不比放出它的实体活得久: 怪死了, 尸体淡出那 1.3 秒里区域照常结算; 尸体一释放(攻击者不在了, 没法再按它结算)区域跟着没了
	await _clear_field(main)
	player.reset(_at(main, Vector2(800.0, lane)))
	player.max_hp = 5000
	player.hp = 5000
	spore = _spawn_monster(main, "spore_slime", Vector2(860.0, lane))
	spore._skill_cooldowns = PackedFloat32Array([99.0, 0.0])
	spore.ai_enabled = true
	await _step(1)
	spore.ai_enabled = false
	opened = await _until(func() -> bool: return not battle.hazards.is_empty(), 20)
	cloud = battle.hazards[0] if not battle.hazards.is_empty() else null
	_check(opened and cloud != null and cloud.caster == spore and cloud.def.field_time == 3.0, "MONSTER SKILLS: setup - the spore's 3-second field is open under the player")
	n0 = hits[0]
	spore.take_hit(player, Hitbox.new(player, _lethal_def()))
	_check(spore.is_dead() and is_instance_valid(cloud) and not battle.hazards.is_empty(), "MONSTER SKILLS: the monster dies, its field stays for the moment")
	var gone := await _until_freed(spore, 150)
	var hits_when_gone: int = hits[0]
	_check(gone and battle.hazards.is_empty() and hits_when_gone > n0,
		"MONSTER SKILLS: while the corpse is still there the field keeps ticking; once the monster is freed its field is gone with it")
	await _step(120)
	_check(hits[0] == hits_when_gone, "MONSTER SKILLS: ...and nothing strikes from a field whose caster no longer exists")
	# 飞行中的石头同理: 扔石头的怪被删掉, 石头跟着没(人物站得远, 石头本来还要再飞一会儿)
	lord = _spawn_monster(main, "ogre_warlord", Vector2(900.0, 580.0))
	lord.facing = -1
	player.global_position = _at(main, Vector2(150.0, lane))
	lord._release(lord.skills[2])
	await _step(6)
	var stone2: Projectile = battle.hazards[0] if not battle.hazards.is_empty() else null
	var aloft: bool = stone2 != null and stone2 is Projectile and stone2.caster == lord and stone2.hitboxes.size() == 1
	stone2.vanish()
	_check(aloft and stone2.hitboxes.is_empty(), "MONSTER SKILLS: a projectile that vanishes withdraws its hitbox on the spot (no last-gasp strike)")
	await _step(2)
	lord._release(lord.skills[2])   # 再扔一块
	await _step(6)
	stone2 = battle.hazards[0] if not battle.hazards.is_empty() else null
	aloft = stone2 != null and stone2 is Projectile and stone2.caster == lord
	lord.queue_free()
	await _step(2)
	_check(aloft and battle.hazards.is_empty() and not is_instance_valid(stone2), "MONSTER SKILLS: a stone still in the air is gone the moment the monster that threw it is removed")
	await _drop(main)

	# 地牢按等级 / 难度加强: 普攻和每个技能的每一段伤害都乘上倍率, 怪物表不动; 经验按怪物表里的值给
	main = await _spawn()
	var game := _game(main)
	player = _player(main)
	var expert := WorldDB.difficulty(1)
	var d3 := GameData.DungeonDef.new("t_boss", "Boss Hall", 3, 1)
	d3.boss = "ogre_warlord"
	await game.enter_dungeon(d3, DungeonLayout.from_cells(CROSS, START, BOSS), expert)
	await _settle(main)
	_dungeon(main).jump_to(BOSS)
	await _step(2)
	_pacify(main)
	var room := _room(main)
	var boss: Monster = room.monsters[0] if not room.monsters.is_empty() else null
	var k := (1.0 + Room.DAMAGE_PER_LEVEL * 4.0) * expert.damage
	_check(boss != null and boss.def.id == "ogre_warlord" and boss.rank == Monster.Rank.BOSS and boss.level == 5 and boss.max_hp == roundi(400.0 * 2.0 * expert.hp)
		and boss.attack.damage == roundi(14.0 * k) and boss.attack.segments[0].damage == roundi(18.0 * k) and boss.skills[0].damage == roundi(10.0 * k)
		and boss.skills[0].segments[1].damage == roundi(16.0 * k) and boss.skills[1].damage == roundi(8.0 * k) and boss.skills[2].damage == roundi(20.0 * k)
		and boss.skills[2].shot_speed == 520.0 and boss.skills[1].field_time == 2.5,
		"DUNGEON SCALING: a Lv.3 dungeon on Expert (monster level 5, damage x1.3) scales every segment of the boss's basic attack and skills alike (x2.08: 14 -> 29, 20 -> 42); timing is untouched")
	_check(MonsterDB.monster("ogre_warlord").attack.damage == 14 and MonsterDB.monster("ogre_warlord").skills[2].attack.damage == 20,
		"DUNGEON SCALING: the monster table keeps its own numbers")
	var gains: Array = []
	player.exp_gained.connect(func(n: int) -> void: gains.append(n))
	if boss != null:
		boss.take_hit(player, Hitbox.new(player, _lethal_def()))
	_check(gains == [roundi(220.0 * 3.0 * expert.exp)] and player.level == 7 and player.exp == 131,
		"EXP: the boss's exp comes from the monster table (220 at Lv.1, x3 at level 5, x1.1 on Expert = 726: the player shoots to Lv.7)")
	await _drop(main)

# ---------------------------------------------------------------- 人物成长的配置
## data/character.json 能读出来, 而且每一项都写得对(经验表盖满整个等级范围并且一级比一级多、基础属性按等级在涨);
## 公式 / 经验的算法 / 等级差是对的(怪物 1 级时的经验在怪物表里); 写错的地方 CharacterDB 会报出来
func _test_character_config() -> void:
	CharacterDB.ensure_loaded()
	_check(CharacterDB.errors.is_empty(), "CHARACTER CONFIG: character.json loads without errors  %s" % str(CharacterDB.errors))
	var top := CharacterDB.max_level()
	# 1 级 = 所有数值配的时候用的基准(攻击 100 / HP 100 / MP 80), 四维从 0 起
	var base_ok := CharacterDB.base_stat("hp", 1) == 100 and CharacterDB.base_stat("mp", 1) == 80
	base_ok = base_ok and CharacterDB.base_stat("attack", 1) == 100 and CharacterDB.base_stat("magic_attack", 1) == 100
	for key in ["str", "int", "vit", "spi"]:
		base_ok = base_ok and CharacterDB.base_stat(key, 1) == 0
	_check(top > WorldDB.dungeon("ancient_ruins").level and base_ok, "CHARACTER CONFIG: the cap (Lv.%d) is above the hardest dungeon; a Lv.1 character is exactly the base every number was tuned around (HP 100, MP 80, attack 100, no attributes)" % top)
	# 经验表
	var table_ok := CharacterDB.exp_to_next(1) == 60 and CharacterDB.exp_to_next(2) == 70 and CharacterDB.exp_to_next(top - 1) == 9890
	for level in range(1, top):
		table_ok = table_ok and CharacterDB.exp_to_next(level) >= 1 and (level == 1 or CharacterDB.exp_to_next(level) > CharacterDB.exp_to_next(level - 1))
	table_ok = table_ok and CharacterDB.exp_to_next(top) == 0 and CharacterDB.exp_to_next(top + 3) == 0 and CharacterDB.exp_to_next(0) == 0 and CharacterDB.exp_to_next(-2) == 0
	_check(table_ok, "CHARACTER CONFIG: the exp table rises at every level (60, 70 ... 9890) and ends at the cap")
	# 基础属性按等级长
	var growth_ok := CharacterDB.base_stat("hp", 10) == 235 and CharacterDB.base_stat("mp", 10) == 134 and CharacterDB.base_stat("str", 30) == 145
	growth_ok = growth_ok and CharacterDB.base_stat("int", 30) == 58 and CharacterDB.base_stat("vit", 30) == 87 and CharacterDB.base_stat("spi", 30) == 87
	for key in ["hp", "mp", "str", "int", "vit", "spi"]:
		growth_ok = growth_ok and CharacterDB.base_stat(key, 2) > CharacterDB.base_stat(key, 1)
	_check(growth_ok and CharacterDB.base_stat("attack", top) == 100 and CharacterDB.base_stat("magic_attack", top) == 100,
		"CHARACTER CONFIG: base stats grow with the level (HP 100 -> 235 at Lv.10, Strength 145 at Lv.30); attack does not, it grows through Strength")
	_check(CharacterDB.sp_per_level() == 100 and CharacterDB.restores_on_level_up() and CharacterDB.mp_regen() == 2.0, "CHARACTER CONFIG: a level-up hands out 100 SP and restores HP / MP; MP regenerates")
	# 公式: 哪一项跟着哪个属性涨, 除数, 换算
	_check(CharacterDB.DERIVED == {"attack": "str", "magic_attack": "int", "hp": "vit", "mp": "spi", "defense": "vit", "magic_defense": "spi"},
		"CHARACTER CONFIG: Strength drives physical attack, Intelligence magic attack, Vitality HP MAX and physical defense, Spirit MP MAX and magic defense")
	var divisors_ok := true
	for key in CharacterDB.DERIVED:
		divisors_ok = divisors_ok and CharacterDB.divisor(key) == 250.0
	_check(divisors_ok and CharacterDB.scaled(100.0, 0.0, "attack") == 100 and CharacterDB.scaled(100.0, 250.0, "attack") == 200 and CharacterDB.scaled(115.0, 50.0, "attack") == 138
		and CharacterDB.scaled(0.0, 300.0, "defense") == 0, "CHARACTER CONFIG: value x (1 + attribute / 250) - 250 points double it, 50 add a fifth (115 -> 138), nothing stays nothing")
	# 怪物的经验: 数值写在怪物表里(exp), 这里只有规则: 按怪物等级涨, 按等级差打折
	_check(MonsterDB.monster("slime").exp == 5 and MonsterDB.monster("ogre").exp == 12 and MonsterDB.monster("ogre_boss").exp == 75
		and CharacterDB.monster_exp(0.0, 1, 1) == 0 and CharacterDB.monster_exp(-3.0, 1, 1) == 0,
		"EXP: the monsters carry their exp in the monster table; a monster whose exp is not above 0 gives nothing")
	_check(CharacterDB.monster_exp(5, 1, 1) == 5 and CharacterDB.monster_exp(5, 3, 3) == 10 and CharacterDB.monster_exp(12, 1, 1) == 12
		and CharacterDB.monster_exp(75, 3, 5) == 150 and CharacterDB.monster_exp(75, 26, 26) == 1013,
		"EXP: a monster gives its exp, +50% per monster level (slime 5 -> 10 at Lv.3, the boss 75 -> 150 -> 1013)")
	_check(CharacterDB.monster_exp(5, 1, 1) == 5 and CharacterDB.monster_exp(5, 1, 6) == 5 and CharacterDB.monster_exp(12, 10, 15) == 66
		and CharacterDB.monster_exp(12, 10, 3) == 66 and CharacterDB.exp_factor(5) == 1.0 and CharacterDB.exp_factor(-7) == 1.0,
		"EXP: up to 5 levels above the monster the exp is still full, and monsters above the character are never discounted")
	_check(CharacterDB.monster_exp(12, 1, 7) == 11 and CharacterDB.monster_exp(12, 1, 8) == 10 and CharacterDB.monster_exp(12, 1, 11) == 6
		and CharacterDB.monster_exp(12, 1, 14) == 2 and CharacterDB.monster_exp(12, 1, 15) == 1 and CharacterDB.monster_exp(12, 1, 60) == 1
		and is_equal_approx(CharacterDB.exp_factor(14), 0.1) and is_equal_approx(CharacterDB.exp_factor(15), 0.1),
		"EXP: every level further below costs 10% (12 -> 11 -> 10 -> 6 -> 2), and it never drops under 10% (1)")
	# 怪物表里的经验都不小于 0; 技能 / 装备的等级要求都在上限之内
	var monsters_ok := true
	for id in MonsterDB.ids():
		monsters_ok = monsters_ok and MonsterDB.monster(id).exp >= 0
	var reach_ok := true
	for id in SkillDB.ids():
		reach_ok = reach_ok and SkillDB.skill(id).req_level <= top
	for id in ItemDB.ids():
		var def := ItemDB.item(id)
		reach_ok = reach_ok and (def.type != ItemDef.Type.EQUIPMENT or def.level <= top)
	_check(monsters_ok and reach_ok, "CHARACTER CONFIG: every monster in the monster table has an exp of 0 or more; every skill's and every piece of gear's level is within the cap (so everything can be reached)")

	# 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	CharacterDB._reset()
	CharacterDB._parse({
		"max_level": 0,
		"bonus": 1,
		"exp": {"to_next": [50, 0, 30.5, "x", 20, 10], "gap": {"free": -1, "per_level": 1.5, "floor": -0.5, "extra": 1}},
		"level_up": {"sp": -5, "restore": "yes"},
		"stats": {"hp": {"base": -1, "per_level": "two"}, "attack": {"base": 0, "per_level": 0}, "str": "strong", "luck": {"base": 1}},
		"mp_regen": -1,
		"divisors": {"attack": 0, "hp": -5, "mana": 250},
		"monster_exp_per_level": "half",
	})
	CharacterDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := CharacterDB.errors
	_check(bad.size() == 23 and str(bad).contains("max_level") and str(bad).contains("exp.to_next 要有 max_level - 1") and str(bad).contains("exp.gap.per_level")
		and str(bad).contains("level_up.restore") and str(bad).contains("不能都是 0") and str(bad).contains("divisors.attack"),
		"CHARACTER VALIDATION: all %d problems in the broken config are reported (expected 23)  %s" % [bad.size(), str(bad)])
	_check(CharacterDB.max_level() == 1 and CharacterDB.exp_to_next(1) == 0 and CharacterDB.sp_per_level() == 0 and CharacterDB.restores_on_level_up() and CharacterDB.mp_regen() == 0.0,
		"CHARACTER VALIDATION: a broken cap falls back to Lv.1, broken rewards to nothing")
	_check(CharacterDB.base_stat("hp", 1) == 0 and CharacterDB.base_stat("hp", 5) == 0 and CharacterDB.base_stat("str", 3) == 0 and CharacterDB.base_stat("no_such", 3) == 0,
		"CHARACTER VALIDATION: broken growth falls back to 0 at every level (unknown keys too)")
	_check(is_equal_approx(CharacterDB.divisor("attack"), 250.0) and is_equal_approx(CharacterDB.divisor("hp"), 250.0) and is_equal_approx(CharacterDB.divisor("mp"), 250.0),
		"CHARACTER VALIDATION: a broken or missing divisor falls back to 250")
	_check(CharacterDB.monster_exp(5.0, 1, 1) == 5 and CharacterDB.monster_exp(5.0, 1, 50) == 5 and CharacterDB.monster_exp(0.0, 1, 1) == 0
		and CharacterDB.exp_factor(10) == 1.0 and CharacterDB.exp_factor(0) == 1.0,
		"CHARACTER VALIDATION: broken data still answers queries without crashing (no growth per level, no level gap discount, a monster with 0 exp gives nothing)")
	# 重新读真正的配置
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	_check(CharacterDB.errors.is_empty() and CharacterDB.max_level() == top and CharacterDB.exp_to_next(1) == 60, "CHARACTER VALIDATION: the real config loads again after the broken one")

# ---------------------------------------------------------------- 经验和等级
## 杀怪得经验、攒够升级、升级回满 HP / MP 并给 SP、剩下的经验留给下一级、等级差、满级、死亡不扣经验、直接改等级也刷新能力
func _test_character_levels() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var book := player.skills
	var events: Array = []
	player.exp_gained.connect(func(n: int) -> void: events.append(["exp", n]))
	player.leveled_up.connect(func(to: int, gained: int, sp: int) -> void: events.append(["up", to, gained, sp]))
	var sp0: int = book.sp_left()
	_check(player.level == 1 and player.exp == 0 and is_equal_approx(player.exp_ratio(), 0.0) and player.inventory.level == 1, "EXP: a new player starts at Lv.1 with no exp")
	## 在房间里放一只 level 级的史莱姆(ogre = true 时是食人魔), 让玩家一击打死
	var kill := func(level: int, ogre := false) -> void:
		var m := _spawn_monster(main, "ogre" if ogre else "slime", Vector2(760, 464))
		m.level = level
		m.take_hit(player, Hitbox.new(player, _lethal_def()))
	kill.call(1)
	_check(player.exp == 5 and player.level == 1 and events == [["exp", 5]], "EXP: killing a Lv.1 slime gives its 5 exp (a twelfth of the way to Lv.2)")
	player.gain_exp(0)
	player.gain_exp(-50)
	_check(player.exp == 5 and events.size() == 1, "EXP: nothing, or a negative amount, changes nothing")
	# 差 5 点到经验表的第一个数(60): 再杀一只就升级。升级: HP / MP 回满, 给 SP, 四维按配置长
	player.gain_exp(50)
	_check(player.level == 1 and player.exp == 55 and events.size() == 2, "EXP: exp that does not reach the next step is simply kept (55 of 60)")
	player.hp = 40
	player.mp = 5.0
	var hp_max0: int = player.max_hp
	var mp_max0: int = player.max_mp
	kill.call(1)
	_check(player.level == 2 and player.exp == 0 and events.slice(2) == [["exp", 5], ["up", 2, 1, 100]], "LEVELS: when the exp reaches the table's first step (60) the character levels up")
	_check(player.max_hp > hp_max0 and player.hp == player.max_hp and player.max_mp > mp_max0 and is_equal_approx(player.mp, float(player.max_mp)), "LEVELS: leveling up fills HP and MP to the new, higher maximum")
	_check(player.strength == 5 and player.intelligence == 2 and player.vitality == 3 and player.spirit == 3 and player.attack_power == 114 and player.max_hp == 167
		and player.max_mp == 87 and player.magic_power == 101 and player.inventory.level == 2,
		"LEVELS: Lv.2 stats come from the config (Strength 5, Intelligence 2, Vitality 3, Spirit 3): attack 112 -> 114, HP MAX 150 -> 167, MP MAX 80 -> 87, Magic Attack 100 -> 101")
	_check(book.sp_left() == sp0 + 100, "LEVELS: a level-up hands out the configured SP (100)")
	# 多的经验留给下一级; 一次够升两级就连着升: 2 -> 3 要 70, 3 -> 4 要 85
	player.gain_exp(200)
	_check(player.level == 4 and player.exp == 45 and events.slice(4) == [["exp", 200], ["up", 4, 2, 200]] and book.sp_left() == sp0 + 300,
		"LEVELS: exp left over carries into the next level; enough for two levels goes up twice at once (2 -> 4, 45 left, 200 SP)")
	# 怪物的等级: 3 级的史莱姆给 10
	kill.call(3)
	_check(player.exp == 55, "EXP: a Lv.3 slime gives 10 (a monster's level raises its exp)")
	# 等级差: 人物比怪高 5 级以内全额, 再每级少一成, 最低一成
	player.level = 11
	kill.call(3)
	_check(player.exp == 62, "EXP: eight levels above a monster it gives 70% (10 -> 7)")
	player.level = 12
	kill.call(3)
	_check(player.exp == 68, "EXP: one level further down it is 60% (10 -> 6)")
	player.level = 20
	kill.call(3)
	kill.call(3)
	_check(player.exp == 70, "EXP: the discount bottoms out at 10% (10 -> 1)")
	player.level = 10
	kill.call(10, true)
	_check(player.exp == 136, "EXP: a monster of the character's own level gives full exp (Lv.10 ogre: 66)")
	# 经验是 0 的怪不给经验
	var n := events.size()
	var stray := _spawn_monster(main, "ogre", Vector2(760, 464))
	stray.exp = 0
	stray.take_hit(player, Hitbox.new(player, _lethal_def()))
	_check(player.exp == 136 and events.size() == n, "EXP: a monster whose exp is 0 gives nothing")
	# 死了不扣经验; 死着的时候升级不回血(复活的时候才回满)。10 -> 11 要 310, 11 -> 12 要 370, 12 -> 13 要 445: 1136 点经验升到 13 级剩 11
	player.hp = 77
	player.die()
	player.gain_exp(1000)
	_check(player.is_dead() and player.level == 13 and player.exp == 11 and player.hp == 77, "EXP: dying costs no exp, and a level-up while dead does not heal")
	player.reset(_at(main, Vector2(640, 464)))
	_check(not player.is_dead() and player.hp == player.max_hp and player.exp == 11, "EXP: the respawn comes back with full HP")
	# 直接改等级(测试 / 截图里用)和升级走同一条路: 能力按新等级重算, 穿戴等级跟着放开
	player.level = 30
	_check(player.strength == 145 and player.attack_power == 177 and player.max_hp == 789 and player.defense == 38 and player.max_mp == 342 and player.magic_power == 123
		and player.inventory.level == 30,
		"LEVELS: setting the level directly recomputes everything (Lv.30 in the starter kit: Strength 145 -> attack 177, HP MAX 789, defense 38, MP MAX 342, Magic Attack 123)")
	player.level = 999
	player.level = -4
	_check(player.level == 1 and player.inventory.level == 1 and player.attack_power == 112, "LEVELS: the level stays within 1 ~ max_level")
	# 满级: 经验不再进来, 进度是满的
	n = events.size()
	player.level = CharacterDB.max_level()
	player.gain_exp(999999)
	kill.call(1)
	_check(player.exp == 0 and player.level == CharacterDB.max_level() and is_equal_approx(player.exp_ratio(), 1.0) and events.size() == n, "LEVELS: at the cap no more exp comes in; the progress reads full")
	# Boss 用自己的经验(和掉落表一样, 写在怪物表里)。跟班刷不刷得出来看 Boss 房多大: Boss 的怪物值 500, 起点房上面摆一个
	# 3 x 2 的 Boss 房(600), 剩下的 100 正好 5 只史莱姆
	var d := _dungeon(main)
	var boss_cell := Vector2i(0, -2)
	d.build(DungeonLayout.from_rooms([RoomDef.new(START), RoomDef.new(boss_cell, Vector2i(3, 2))], START, boss_cell))
	d.jump_to(boss_cell)
	var boss_room := _room(main)
	var tables_ok: bool = boss_room.monsters.size() == 6 and _ids_of(boss_room)[0] == "ogre_boss"
	for m in boss_room.monsters:
		tables_ok = tables_ok and m.exp == (75 if m.def.id == "ogre_boss" else 5)
	_check(tables_ok, "EXP: the boss in a dungeon carries the boss's exp, the five slimes drawn in behind it the slime's")
	await _step(105)   # 等 Game 的复活计时器到点(上面死过一次), 免得它等一会儿去碰已经释放的玩家
	await _drop(main)

# ---------------------------------------------------------------- 人物属性
## 四维 -> 攻防 / HP MAX / MP MAX 的换算(装备的四维、增益的四维); 魔法伤害按魔法攻击力 / 魔法防御力; 穿戴等级
func _test_character_stats() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var inv := player.inventory
	var hundred := AttackDef.make({"damage": 100, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var spell := AttackDef.make({"damage": 100, "magic": true, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})

	# 穿戴等级: 开局礼包里 6 级的疾行之靴, 1 级穿不上(什么都没动), 报出原因; 到了 6 级就能穿; 脱下来不受限
	var boots := _ref_of(inv, "swift_boots")
	var blocked: Array = []
	player.item_blocked.connect(func(def: ItemDef, why: String) -> void: blocked.append([def.id, why]))
	_check(not inv.equip_from(boots) and inv.equipped["shoes"].def.id == "leather_boots" and inv.stack_at(boots).def.id == "swift_boots" and blocked == [["swift_boots", "Requires Lv.6"]]
		and not inv.transfer(boots, Inventory.Ref.equip("shoes")) and blocked.size() == 2, "EQUIP LEVEL: gear above the character's level cannot be equipped, nothing moves, and the reason is reported")
	player.level = 6
	_check(inv.equip_from(boots) and inv.equipped["shoes"].def.id == "swift_boots" and inv.stack_at(boots).def.id == "leather_boots", "EQUIP LEVEL: once the character reaches the gear's level it goes on (the old boots go back to the bag)")
	player.level = 1
	_check(inv.unequip("shoes") and not inv.equipped.has("shoes"), "EQUIP LEVEL: taking gear off is never blocked, even below its level")

	# 1 级裸装 = 配置里的原值
	for slot in inv.equipped.keys().duplicate():
		inv.unequip(slot)
	_check(player.strength == 0 and player.intelligence == 0 and player.vitality == 0 and player.spirit == 0 and player.attack_power == 100 and player.magic_power == 100
		and player.max_hp == 100 and player.max_mp == 80 and player.defense == 0 and player.magic_defense == 0,
		"STATS: a naked Lv.1 character is exactly the configured base (attack 100, HP 100, MP 80, no defense, no attributes)")
	# 装备的四维: 余烬之刃(攻击 30, 力量 8)+ 猎手背心(防御 12, HP 25, 体力 3)+ 银耳环(攻击 6, HP 20, 精神 3)
	var wear := func(id: String) -> void:
		inv.add(ItemDB.item(id))
		inv.equip_from(_ref_of(inv, id))
	wear.call("ember_blade")
	wear.call("hunter_vest")
	wear.call("silver_earring")
	_check(player.strength == 8 and player.intelligence == 0 and player.vitality == 3 and player.spirit == 3 and player.stat_bonuses.get("str") == 8.0,
		"STATS: gear's attributes are summed into the four attributes (Strength 8, Vitality 3, Spirit 3)")
	_check(player.attack_power == roundi(136.0 * 1.032) and player.attack_power > 136 and player.magic_power == 100 and player.max_hp == roundi(165.0 * 1.012)
		and player.max_mp == roundi(80.0 * 1.012) and player.defense == roundi(12.0 * 1.012) and player.magic_defense == 0,
		"STATS: attributes scale the stats they drive: attack (100 + 36) x 1.032 = 140, HP MAX (100 + 65) x 1.012 = 167, MP MAX 80 x 1.012 = 81, defense 12 x 1.012 = 12; nothing drives Magic Attack yet")
	# 换一把力量更高的武器(月影军刀: 攻击 40, 力量 12): 整个攻击力都按新的力量放大
	inv.unequip("weapon")
	wear.call("moonlit_sabre")
	_check(player.strength == 12 and player.attack_power == roundi(146.0 * 1.048) and player.attack_power > 146, "STATS: more Strength scales the whole attack, not only the weapon's own numbers ((100 + 46) x 1.048 = 153)")
	# 增益给的四维和装备的加在一起; 到时间消失
	var rage := SkillDef.new()
	rage.id = "test_rage"
	rage.display_name = "Test Rage"
	rage.type = SkillDef.Type.BUFF
	rage.buff_time.base = 10.0
	var plus := SkillDef.Scaled.new()
	plus.base = 38.0
	rage.stats = {"str": plus}
	player._apply_buff(rage, 1)
	_check(player.strength == 50 and player.attack_power == roundi(146.0 * 1.2) and player.buffs().has("test_rage"), "STATS: a buff's attribute adds to the gear's (Strength 12 + 38 = 50: attack 146 x 1.2 = 175)")
	player._tick_buffs(11.0)
	_check(player.strength == 12 and player.attack_power == roundi(146.0 * 1.048) and player.buffs().is_empty(), "STATS: when the buff runs out its attribute goes with it")
	# 魔法: 智力 -> 魔法攻击, 精神 -> MP MAX 和魔法防御。26 级, 再穿上星蓝宝石(攻击 40, HP 60, 智力 16, 精神 12)和精炼锁甲(防御 62, HP 130, 体力 16, 魔法防御 12)
	player.level = 26   # 这两件是 16 / 26 级的装备(穿戴等级的要求是真的)
	inv.unequip("top")
	wear.call("tempered_chain")
	wear.call("star_sapphire")
	var str26 := 1.0 + 137.0 / 250.0
	var int26 := 1.0 + 66.0 / 250.0
	var vit26 := 1.0 + 91.0 / 250.0
	var spi26 := 1.0 + 90.0 / 250.0
	_check(player.strength == 137 and player.intelligence == 66 and player.vitality == 91 and player.spirit == 90
		and player.attack_power == roundi(186.0 * str26) and player.magic_power == roundi(100.0 * int26) and player.max_hp == roundi(715.0 * vit26)
		and player.max_mp == roundi(230.0 * spi26) and player.defense == roundi(62.0 * vit26) and player.magic_defense == roundi(12.0 * spi26),
		"STATS: at Lv.26 in attribute gear: Strength 137 -> attack 288, Intelligence 66 -> Magic Attack 126, Vitality 91 -> HP MAX 974 and defense 85, Spirit 90 -> MP MAX 313 and Magic Defense 16")
	_check(Hitbox.new(player, spell).damage() == player.magic_power and Hitbox.new(player, hundred).damage() == player.attack_power, "DAMAGE: a magic hit is scaled by Magic Attack, a physical one by Attack")
	_check(player.damage_taken(Hitbox.new(player, spell)) == roundi(float(player.magic_power) * 200.0 / (200.0 + float(player.magic_defense)))
		and player.damage_taken(Hitbox.new(player, hundred)) == roundi(float(player.attack_power) * 200.0 / (200.0 + float(player.defense))),
		"DAMAGE: magic damage taken is reduced by Magic Defense, physical damage by Defense")
	# 魔法攻击打到怪身上: 怪物没有魔法防御, 伤害 = 百分比 x 魔法攻击力
	var ogre := _spawn_monster(main, "ogre", Vector2(720, 464))
	ogre.max_hp = 5000
	ogre.hp = 5000
	player.global_position = _at(main, Vector2(620, 464))
	player.facing = 1
	await _step(3)
	var hp0 := ogre.hp
	_check(ogre.magic_defense == 0 and ogre.magic_power == 100 and ogre.damage_taken(Hitbox.new(player, spell)) == player.magic_power, "DAMAGE: monsters have no Magic Defense")
	player.start_attack(AttackDef.make({"duration": 0.4, "active_from": 0.1, "active_to": 0.2, "box": Rect2(6, 14, 80, 92), "damage": 50, "magic": true, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0}))
	await _step(14)
	_check(ogre.hp == hp0 - roundi(50.0 * float(player.magic_power) / 100.0), "DAMAGE: a magic attack hits a monster for its %% of the caster's Magic Attack (%d)" % (hp0 - ogre.hp))
	await _step(30)
	ogre.free()
	await _drop(main)

# ---------------------------------------------------------------- 人物的界面
## 底部的经验条; P 开关人物属性窗口; 三个窗口并排不遮挡; 窗口里的等级 / 经验 / 四维 / 能力跟着变;
## 装备等级不够时的提示; 手里拿着物品点人物窗口不扔; Esc 一次关一个; 满级
func _test_character_ui() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var inv := player.inventory
	var ui: CanvasLayer = main.get_node("CharacterUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var hud: CanvasLayer = main.get_node("HUD")
	var tooltip: PanelContainer = items._tooltip
	# 经验条: 屏幕最底下通着的一条, 在底部那一排(快捷栏 / 状态条 / 技能栏)的下面, 不接鼠标
	var bar: Rect2 = ui.exp_bar().get_global_rect()
	var quick: Rect2 = items.quick_bar().get_global_rect()
	var skill_bar: Rect2 = skills_ui._hotbar.get_global_rect()
	var vitals: Rect2 = hud.vitals_panel().get_global_rect()
	_check(bar.position.y >= 700.0 and bar.end.y <= 720.0 and bar.size.x >= 1200.0 and bar.position.y >= quick.end.y and not bar.intersects(quick) and not bar.intersects(skill_bar) and not bar.intersects(vitals),
		"EXP BAR: a thin bar along the very bottom of the screen, below the whole bottom row  [%s]" % str(bar))
	_check(ui.exp_bar().mouse_filter == Control.MOUSE_FILTER_IGNORE, "EXP BAR: it never takes the mouse")
	_check(ui.exp_bar().level == 1 and ui.exp_bar().exp == 0 and ui.exp_bar().needed == CharacterDB.exp_to_next(1), "EXP BAR: it shows the level and the exp toward the next one")
	# 底部那一排在经验条上面, 离屏幕底 22
	_check(is_equal_approx(quick.end.y, 720.0 - UiKit.BOTTOM) and is_equal_approx(skill_bar.end.y, quick.end.y) and is_equal_approx(vitals.end.y, quick.end.y) and quick.end.y < bar.position.y,
		"EXP BAR: the bottom row sits right above it, 22 px above the screen's bottom edge")
	# 升级: 经验条跟着跳到下一级; 头上报升级和 SP
	player.gain_exp(CharacterDB.exp_to_next(1) + 5)
	await _step(2)
	_check(player.level == 2 and ui.exp_bar().level == 2 and ui.exp_bar().exp == 5 and ui.exp_bar().needed == CharacterDB.exp_to_next(2), "EXP BAR: on a level-up it moves on to the next level's exp")
	_check(_floating(main, "LEVEL UP!  Lv.2") and _floating(main, "SP +100"), "LEVEL UP: the level-up and the SP that came with it are announced above the player")
	# 窗口: 开局关着, P 打开
	_check(not ui.is_open(), "CHARACTER UI: the window starts closed")
	await _press("toggle_character")
	await _step(4)
	_check(ui.is_open() and ui._level_label.text == "Lv.2" and ui._exp_label.text == "5 / 70  ·  7.14%", "CHARACTER UI: P opens the window; it shows the level and the exp numbers")
	var win: Rect2 = ui._window.get_global_rect()
	_check(is_equal_approx(win.position.x, 372.0) and win.end.x <= 628.0 and win.size.x <= 260.0 and is_equal_approx(win.end.y, 720.0 - UiKit.WINDOW_BOTTOM),
		"CHARACTER UI: the window sits in the column between the skill window and the inventory window, bottom aligned with the skill window  [%s]" % str(win))
	_check(ui._rows["str"]["value"] == "5" and ui._rows["int"]["value"] == "2" and ui._rows["vit"]["value"] == "3" and ui._rows["spi"]["value"] == "3" and ui._rows["str"]["bonus"] == "",
		"CHARACTER UI: the four attributes show the character's values, with no bonus in brackets when nothing adds to them")
	_check(ui._rows["attack"]["value"] == str(player.attack_power) and ui._rows["magic_attack"]["value"] == str(player.magic_power) and ui._rows["defense"]["value"] == str(player.defense)
		and ui._rows["hp"]["value"] == str(player.max_hp) and ui._rows["mp"]["value"] == str(player.max_mp), "CHARACTER UI: the derived stats show what the player actually has")
	_check(ui._rows["move_speed"]["bonus"] == "+3%" and ui._rows["attack_speed"]["bonus"] == "+0%" and ui._rows["basic"]["bonus"] == "+0%", "CHARACTER UI: percentage bonuses are listed as +3% / +0% / +0%")
	# 三个窗口同时开着: 一列一个, 互不遮挡
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _step(4)
	var inv_win: Rect2 = items._window.get_global_rect()
	var skill_win: Rect2 = skills_ui._window.get_global_rect()
	_check(items.is_open() and skills_ui.is_open() and ui.is_open() and skill_win.end.x <= win.position.x and win.end.x <= inv_win.position.x
		and not win.intersects(skill_win) and not win.intersects(inv_win) and not skill_win.intersects(inv_win), "CHARACTER UI: the skill, character and inventory windows can be open together, one column each, without covering each other")
	# 装备的四维和增益的四维: 括号里是加成, 正的绿、负的红; 脱下来 / 到时间就没了
	var wear := func(id: String) -> void:
		inv.add(ItemDB.item(id))
		inv.equip_from(_ref_of(inv, id))
	wear.call("ember_blade")
	await _step(2)
	_check(ui._rows["str"]["value"] == "13" and ui._rows["str"]["bonus"] == "(+8)" and ui._rows["str"]["color"] == UiKit.GOOD,
		"CHARACTER UI: attribute gear shows up as a green bonus in brackets (5 (+8))")
	var rage := SkillDef.new()
	rage.id = "test_rage"
	rage.display_name = "Test Rage"
	rage.type = SkillDef.Type.BUFF
	rage.buff_time.base = 10.0
	var less := SkillDef.Scaled.new()
	less.base = -2.0
	rage.stats = {"vit": less}
	player._apply_buff(rage, 1)
	await _step(2)
	_check(ui._rows["vit"]["value"] == "1" and ui._rows["vit"]["bonus"] == "(-2)" and ui._rows["vit"]["color"] == UiKit.BAD,
		"CHARACTER UI: a negative bonus shows in red (3 (-2))")
	player._tick_buffs(11.0)
	inv.unequip("weapon")
	await _step(2)
	_check(ui._rows["str"]["value"] == "5" and ui._rows["str"]["bonus"] == "" and ui._rows["vit"]["value"] == "3" and ui._rows["vit"]["bonus"] == "",
		"CHARACTER UI: the rows follow the player live (gear off, buff expired)")
	# 装备等级不够: 提示框里红字写明要几级; 右键穿不上, 头上飘原因; 到了等级就能穿
	var at := func(ref: Inventory.Ref) -> Vector2:
		return items.slot_view(ref).get_global_rect().get_center()
	var boots := _ref_of(inv, "swift_boots")
	await _mouse_move(at.call(boots))
	_check(tooltip.visible and items._tt_req.visible and items._tt_req.text == "Requires character Lv.6  (you are Lv.2)"
		and items._tt_hint.text == "Too high a level to equip yet  ·  drag out of the window to drop", "EQUIP LEVEL: the tooltip of gear above the character's level says so in red")
	await _mouse_click(at.call(boots), MOUSE_BUTTON_RIGHT)
	_check(inv.equipped["shoes"].def.id == "leather_boots" and _floating(main, "Requires Lv.6") and items.hand() == null, "EQUIP LEVEL: right-clicking it does not equip it; the reason floats above the player")
	player.level = 6
	await _mouse_move(Vector2(640.0, 150.0))
	await _mouse_move(at.call(boots))
	_check(not items._tt_req.visible and items._tt_hint.text == "Right-click to equip  ·  drag out of the window to drop", "EQUIP LEVEL: once the character is high enough the warning is gone")
	await _mouse_click(at.call(boots), MOUSE_BUTTON_RIGHT)
	_check(inv.equipped["shoes"].def.id == "swift_boots", "EQUIP LEVEL: ...and the gear goes on")
	# 手里拿着物品点人物属性窗口: 不算点到窗口外面, 不扔
	var free := Inventory.Ref.bag("equipment", 1)
	await _mouse_click(at.call(free))
	await _mouse_click(Vector2(win.position.x + 20.0, win.end.y - 20.0))
	var ground: Array[GroundItem] = _ground(player.get_parent())
	_check(items.hand() != null and ground.is_empty(), "CHARACTER UI: holding an item and clicking the character window does not throw the item away")
	await _mouse_click(Vector2(640.0, 150.0), MOUSE_BUTTON_RIGHT)
	_check(items.hand() == null and inv.equipped["shoes"].def.id == "swift_boots", "CHARACTER UI: setup - the item is back in its slot")
	# Esc 一次只关一个窗口: 物品栏、技能窗口、人物窗口
	await _press("ui_cancel")
	await _step(2)
	_check(not items.is_open() and skills_ui.is_open() and ui.is_open(), "CHARACTER UI: Esc closes the inventory first")
	await _press("ui_cancel")
	await _step(2)
	_check(not items.is_open() and not skills_ui.is_open() and ui.is_open(), "CHARACTER UI: ...then the skill window")
	await _press("ui_cancel")
	await _step(2)
	_check(not ui.is_open(), "CHARACTER UI: ...then the character window")
	await _press("toggle_character")
	await _press("toggle_character")
	_check(not ui.is_open(), "CHARACTER UI: P toggles it closed as well")
	# 说明面板里写了 P
	var listed := false
	for child in hud._help.get_children():
		listed = listed or (child is Label and child.text.contains("P  character"))
	_check(listed, "CHARACTER UI: the help panel lists the P key")
	# 满级: 经验写 MAX, 条是满的
	player.level = CharacterDB.max_level()
	await _press("toggle_character")
	await _step(4)
	_check(ui.is_open() and ui._exp_label.text == "MAX level" and ui.exp_bar().needed == 0 and ui._level_label.text == "Lv.%d" % CharacterDB.max_level() \
		and ui.exp_bar().percent_text() == "MAX" and ui.exp_bar().count_text() == "", "CHARACTER UI: at the cap the exp reads MAX (in the window, and in the bar at the bottom of the screen)")
	await _drop(main)

# ---------------------------------------------------------------- 特殊能力的配置
## character.json 的 special 和 skills.json 里技能的 special: 读出来的值; special 写坏了每一处都报出来、换成能用的值;
## 技能的消耗和人物的配置要对得上(人物得有特殊能力, 消耗不能超过上限), 被动技能不能写
func _test_special_config() -> void:
	var gauge := CharacterDB.special()
	_check(CharacterDB.has_special() and gauge.name == "Battle Aura" and gauge.max == 100.0 and gauge.color == Color("7cf2d8")
		and gauge.gain == {"hit": 4.0, "kill": 12.0, "hurt": 0.0, "cast": 6.0, "per_second": 0.0} and gauge.decay_after == 8.0 and gauge.decay_per_second == 5.0,
		"SPECIAL CONFIG: the character's special ability loads (Battle Aura, cap 100, +4 a hit, +12 a kill, +6 a cast, drains 5 a second after 8 s without a gain)")
	var burst := SkillDB.skill("aura_burst")
	_check(burst.special.at(1) == 50.0 and burst.special.at(5) == 50.0 and SkillDB.skill("rising_slash").special.at(1) == 0.0 and SkillDB.errors.is_empty(),
		"SPECIAL CONFIG: a skill's special cost is read like its MP cost, rank by rank; a skill without one costs nothing")

	# special 写坏了: 每一处都报出来(9 处), 换成能用的值
	_use_special({"name": "", "max": 0, "color": "blue", "gain": "lots", "decay": {"after": -1, "per_second": "x", "soon": 1}, "extra": 1})
	var bad := CharacterDB.errors
	_check(bad.size() == 9 and _reports(bad, "special 要有 name") and _reports(bad, "special.max 要 > 0") and _reports(bad, "special.color 不是 #rrggbb")
		and _reports(bad, "special.gain 不是一个对象") and _reports(bad, "special.gain 里至少要有一项 > 0") and _reports(bad, "special.decay.after")
		and _reports(bad, "special.decay.per_second") and _reports(bad, "不认识的字段") and CharacterDB.has_special(),
		"SPECIAL VALIDATION: all %d problems in a broken special are reported (expected 9)  %s" % [bad.size(), str(bad)])
	var fixed := CharacterDB.special()
	var no_gain := true
	for amount in fixed.gain.values():
		no_gain = no_gain and float(amount) == 0.0
	_check(fixed.max == 100.0 and fixed.color == Color.WHITE and fixed.decay_after == 0.0 and fixed.decay_per_second == 0.0 and fixed.gain.size() == CharacterDB.GAIN_SOURCES.size() and no_gain,
		"SPECIAL VALIDATION: broken values fall back to usable ones (cap 100, white, nothing gained from any source, no decay)")
	_use_special({"name": "No Gain", "max": 10})
	_check(CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "至少要有一项 > 0"), "SPECIAL VALIDATION: a gauge that could never fill is reported")
	_use_special("nope")
	_check(CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "special 不是一个对象") and CharacterDB.special() == null and not CharacterDB.has_special(),
		"SPECIAL VALIDATION: a special that is not an object counts as no special ability")

	# 技能的 special: 超过上限 / 写成负数 / 写在被动技能上, 各报一处; 写对了的原样留着
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var hit := {"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 30}
	data["skills"] = [
		{"id": "pays", "name": "Pays", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "special": 50, "hits": [hit]},
		{"id": "ranks", "name": "Ranks", "type": "attack", "icon": "res://icon.svg", "pos": [1, 0], "max_rank": 5, "special": [50, 20], "hits": [hit]},
		{"id": "negative", "name": "Negative", "type": "attack", "icon": "res://icon.svg", "pos": [2, 0], "special": -5, "hits": [hit]},
		{"id": "on_passive", "name": "On Passive", "type": "passive", "icon": "res://icon.svg", "pos": [3, 0], "special": 10, "stats": {"atk": 1}},
		{"id": "cheers", "name": "Cheers", "type": "buff", "icon": "res://icon.svg", "pos": [4, 0], "special": 30, "heal": 10},
	]
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	SkillDB._reset()
	SkillDB._parse(data)
	SkillDB._loaded = true
	var bad_skills := SkillDB.errors
	_check(bad_skills.size() == 2 and _reports(bad_skills, "技能 'ranks' 的 special(最多 130) 超过了特殊能力条的上限 100")
		and _reports(bad_skills, "技能 'negative' 的 special 在 1 级的值 要是一个 >= 0 的数"),
		"SKILL VALIDATION: a cost above the gauge's cap (Ranks needs 130 at its top rank) and a negative cost are each reported  %s" % str(bad_skills))
	_check(SkillDB.skill("pays").special.at(1) == 50.0 and SkillDB.skill("ranks").special.at(5) == 130.0 and SkillDB.skill("cheers").special.at(1) == 30.0
		and SkillDB.skill("negative").special.at(1) == -5.0 and SkillDB.skill("on_passive").special.at(1) == 0.0,
		"SKILL VALIDATION: well-formed costs are kept as written (a negative one is reported, not quietly changed); like mp / cooldown, special on a passive is ignored and leaves no cost")
	# 人物没有特殊能力, 却有技能要消耗它: 那些技能永远放不出来, 报出来
	_use_special({}, true)
	SkillDB._reset()
	SkillDB._parse(data)
	SkillDB._loaded = true
	var no_gauge := 0
	for e in SkillDB.errors:
		no_gauge += 1 if e.contains("没有配置特殊能力") else 0
	_check(SkillDB.errors.size() == 4 and no_gauge == 3 and SkillDB.skill("pays").special.at(1) == 50.0,
		"SKILL VALIDATION: every skill that costs special ability (Pays, Ranks, Cheers) is reported when the character has none  %s" % str(SkillDB.errors))
	# 先把人物配置换回来, 再重读技能表(反过来读的话, 真正的技能表会对着"没有特殊能力的人物"报一遍)
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	SkillDB._reset()
	SkillDB.ensure_loaded()

## 报错列表里有没有哪一条包含 fragment(一条一条找: str() 里整份列表的引号是转义过的, 不能对整体做)
func _reports(errors: PackedStringArray, fragment: String) -> bool:
	for e in errors:
		if e.contains(fragment):
			return true
	return false

# ---------------------------------------------------------------- 生命值 / 法力值 / 特殊能力条
## 底部一排的布局(物品快捷栏 | 状态条 | 技能栏, 整体居中), 三条状态条显示的值, 右上角的状态面板只在城里显示;
## 特殊能力条怎么涨(打中 / 打死 / 被打中 / 放技能 / 每秒)、怎么衰减、怎么花(技能的消耗), 没有特殊能力的角色没有那一条
func _test_vitals_hud() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var hud: CanvasLayer = main.get_node("HUD")
	var items: CanvasLayer = main.get_node("ItemUI")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var ch: CanvasLayer = main.get_node("CharacterUI")
	await _step(2)
	# 底部一排: 三块一样高、底边离屏幕底 22, 整排居中, 状态条在快捷栏和技能栏的正中间; 经验条在整排的下面
	var quick: Rect2 = items.quick_bar().get_global_rect()
	var vitals: Rect2 = hud.vitals_panel().get_global_rect()
	var bar: Rect2 = skills_ui._hotbar.get_global_rect()
	var exp: Rect2 = ch.exp_bar().get_global_rect()
	_check(quick.end.x < vitals.position.x and vitals.end.x < bar.position.x and is_equal_approx(vitals.position.x - quick.end.x, UiKit.ROW_GAP) and is_equal_approx(bar.position.x - vitals.end.x, UiKit.ROW_GAP),
		"VITALS: the vitals block sits between the item quick bar and the skill bar with equal gaps on both sides  [%s | %s | %s]" % [str(quick), str(vitals), str(bar)])
	_check(is_equal_approx(quick.position.y, vitals.position.y) and is_equal_approx(bar.position.y, quick.position.y) and is_equal_approx(quick.size.y, vitals.size.y)
		and is_equal_approx(bar.size.y, quick.size.y) and is_equal_approx(quick.size.y, UiKit.ROW_HEIGHT) and is_equal_approx(quick.end.y, 720.0 - UiKit.BOTTOM),
		"VITALS: the three blocks form one row of equal height, its bottom edge 22 px above the screen's bottom")
	_check(is_equal_approx((quick.position.x + bar.end.x) * 0.5, 640.0) and is_equal_approx(vitals.get_center().x, 640.0) and quick.position.x >= 16.0 and bar.end.x <= 1264.0,
		"VITALS: the row is centred on the screen with the vitals block dead in the middle, clear of both screen edges")
	_check(exp.position.y >= quick.end.y and not exp.intersects(quick) and not exp.intersects(vitals) and not exp.intersects(bar) and exp.end.y <= 720.0,
		"VITALS: the exp bar runs along under the whole row without touching it")
	# 三条: 生命值在上、法力值在中、特殊能力条在最下面, 一样宽、上下排着、在那一块里居中, 不接鼠标
	var hp = hud.hp_bar()
	var mp = hud.mp_bar()
	var sp = hud.special_bar()
	var r_hp: Rect2 = hp.get_global_rect()
	var r_mp: Rect2 = mp.get_global_rect()
	var r_sp: Rect2 = sp.get_global_rect()
	var inside := vitals.grow(-1.0)
	_check(sp != null and r_hp.end.y <= r_mp.position.y and r_mp.end.y <= r_sp.position.y and is_equal_approx(r_mp.position.y - r_hp.end.y, r_sp.position.y - r_mp.end.y)
		and r_hp.size.x == UiKit.VITALS_WIDTH and r_mp.size == r_hp.size and r_sp.size == r_hp.size and r_hp.position.x == r_mp.position.x and r_hp.position.x == r_sp.position.x
		and inside.encloses(r_hp) and inside.encloses(r_mp) and inside.encloses(r_sp) and is_equal_approx(r_hp.position.y - vitals.position.y, UiKit.PANEL_TOP) and is_equal_approx(vitals.end.y - r_sp.end.y, UiKit.PANEL_BOTTOM),
		"VITALS: HP on top, MP under it, the special ability bar at the bottom - equal width, stacked vertically, filling the block  [%s %s %s]" % [str(r_hp), str(r_mp), str(r_sp)])
	_check(hp.mouse_filter == Control.MOUSE_FILTER_IGNORE and mp.mouse_filter == Control.MOUSE_FILTER_IGNORE and sp.mouse_filter == Control.MOUSE_FILTER_IGNORE, "VITALS: the bars never take the mouse")
	_check(hp.caption == "HP" and not hp.translated and mp.caption == "MP" and not mp.translated and sp.caption == "Battle Aura" and sp.translated and sp.color == Color("7cf2d8"),
		"VITALS: HP / MP are plain abbreviations, the third bar carries the special ability's name (a translation key) and its colour")
	_check(hp.value == player.hp and hp.max_value == player.max_hp and hp.ratio() == 1.0 and mp.value == int(player.mp) and mp.max_value == player.max_mp
		and sp.value == 0 and sp.max_value == 100 and sp.ratio() == 0.0, "VITALS: the bars show what the player has - full HP / MP, the special ability empty at the start")
	_check(not hud.status_panel().visible, "VITALS: in town the top-right status panel (lane / hit stats, hit rule, minimap) is hidden")
	# 跟着人物走
	player.hp = 62
	player.mp = 10.5
	player.gain_special(60.0)
	await _step(2)
	_check(hp.value == 62 and is_equal_approx(hp.ratio(), 62.0 / float(player.max_hp)) and mp.value == 10 and sp.value == 60 and is_equal_approx(sp.ratio(), 0.6),
		"VITALS: the bars follow the player live (HP 62, MP shown as a whole number, the special ability at 60 / 100)")
	player.hp = -5
	await _step(2)
	_check(hp.value == 0 and hp.ratio() == 0.0, "VITALS: HP never shows below zero")
	player.hp = player.max_hp

	# 放一个技能 +6(测试数据)。斗气爆发要消耗 50: 不够时放不出来, 报原因, MP / 冷却都不动; 技能栏的格子变暗, 提示框写着消耗
	player.skills.add_sp(1000)
	player.level = 20
	for step: Array in [["rising_slash", 3], ["triple_slash", 3], ["charge_strike", 1], ["aura_burst", 1]]:
		for i in int(step[1]):
			player.skills.learn(step[0], player.level)
	player.skills.set_slot(0, "rising_slash")
	player.skills.set_slot(1, "aura_burst")
	var s0 := player.special
	var cast_ok := player.try_cast(0)
	_check(player.skills.is_learned("aura_burst") and cast_ok and is_equal_approx(player.special, s0 + 6.0), "SPECIAL: casting a skill raises the gauge by 6")
	await _step(40)
	var fails: Array = []
	player.skill_failed.connect(func(def: SkillDef, why: String) -> void: fails.append([def.id, why]))
	player.special = 0.0
	var mp0 := player.mp
	_check(not player.try_cast(1) and fails == [["aura_burst", "Not enough Battle Aura"]] and player.mp == mp0 and player.skills.cooldown_left("aura_burst") == 0.0
		and player.state != Entity.State.ATTACK, "SPECIAL COST: with an empty gauge the skill is not cast; MP and cooldown stay put, skill_failed names the gauge")
	player.special = 49.0
	_check(not player.try_cast(1) and fails.size() == 2 and player.special == 49.0, "SPECIAL COST: one point short is still not enough, and nothing is spent")
	await _step(1)
	_check(skills_ui.bar_slot(1).dimmed and not skills_ui.bar_slot(0).dimmed and _floating(main, "Not enough Battle Aura"), "SPECIAL COST: the bar slot dims while the gauge is too low, and the reason floats above the player")
	player.special = 50.0
	await _step(1)
	_check(not skills_ui.bar_slot(1).dimmed, "SPECIAL COST: ...and lights up again once the gauge can pay for it")
	mp0 = player.mp
	var before := player.special
	_check(player.try_cast(1) and player.state == Entity.State.ATTACK and player.skills.cooldown_left("aura_burst") > 11.0, "SPECIAL COST: with 50 in the gauge the skill goes off and starts its cooldown")
	_check(player.special == before - 50.0 + 6.0 and player.mp == mp0 - 5.0, "SPECIAL COST: the cast pays 50 from the gauge (the +6 for casting comes back at once: 50 -> 6) and 5 MP")
	await _drop(main)

	# 打中 +4、打死再 +12(测试数据): 一剑砍死一只史莱姆
	main = await _spawn_main()
	player = _player(main)
	hud = main.get_node("HUD")
	skills_ui = main.get_node("SkillUI")
	sp = hud.special_bar()
	var status: Rect2 = hud.status_panel().get_global_rect()
	var rule: Rect2 = hud._rule_label.get_global_rect()
	var minimap_column: Rect2 = hud._dungeon_column.get_global_rect()
	_check(hud.status_panel().visible and hud._rule_label.is_visible_in_tree() and status.encloses(rule) and not rule.intersects(minimap_column) and status.end.y <= 336.0,
		"VITALS: in a dungeon the status panel shows with the hit rule inside its left column, clear of the minimap column, ending above the ground (y <= 336)  [%s]" % str(status))
	var slime := _spawn_monster(main, "slime", Vector2(455, 416))
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	slime.hp = 1
	await _step(2)
	await _tap("attack")
	var landed := await _until(func() -> bool: return slime.is_dead(), 30)
	await _step(1)   # 条每帧由 HUD 写: 等一帧再读
	_check(landed and is_equal_approx(player.special, 16.0) and sp.value == 16, "SPECIAL: landing a hit raises the gauge by 4, killing with it by another 12 (16)  [landed %s, special %.2f, bar %d, slime hp %d]" % [str(landed), player.special, sp.value, slime.hp])
	await _drop(main)

	# 每秒涨、到上限就停(换一份配置: 每秒 +10, 上限 50)
	_use_special({"name": "Test Gauge", "max": 50, "color": "#ffffff", "gain": {"per_second": 10}})
	_check(CharacterDB.errors.is_empty(), "SPECIAL: setup - the test gauges below are valid configs")
	main = await _spawn()
	player = _player(main)
	sp = main.get_node("HUD").special_bar()
	await _step(90)
	_check(sp != null and sp.caption == "Test Gauge" and player.max_special == 50.0 and absf(player.special - 15.0) < 0.2 and absi(sp.value - floori(player.special)) <= 1 and sp.max_value == 50,
		"SPECIAL: per_second adds to the gauge every second (15 after one and a half, give or take a frame), and the bar follows  [%.3f, bar %d]" % [player.special, sp.value])
	player.gain_special(1000.0)
	await _step(1)
	_check(is_equal_approx(player.special, 50.0) and player.special_ratio() == 1.0 and sp.value == 50 and sp.ratio() == 1.0, "SPECIAL: the gauge never goes past its cap")
	_check(not player.spend_special(60.0) and is_equal_approx(player.special, 50.0) and player.spend_special(50.0) and player.special == 0.0 and not player.spend_special(1.0) and player.spend_special(0.0),
		"SPECIAL: spending more than there is changes nothing and returns false; spending everything empties it; spending nothing is fine")
	await _drop(main)

	# 衰减(换一份配置: 1 秒不涨每秒掉 20)
	_use_special({"name": "Test Gauge", "max": 100, "color": "#ffffff", "gain": {"hit": 5}, "decay": {"after": 1.0, "per_second": 20}})
	main = await _spawn()
	player = _player(main)
	player.gain_special(30.0)
	await _step(30)
	_check(absf(player.special - 30.0) < 0.01, "SPECIAL: the gauge holds for the configured second after a gain")
	await _step(60)
	_check(absf(player.special - 20.0) < 0.5, "SPECIAL: after that it drains 20 a second (30 -> about 20 half a second later)")
	var drained: float = player.special
	player.gain_special(5.0)
	await _step(30)
	_check(absf(player.special - drained - 5.0) < 0.001, "SPECIAL: any gain restarts the decay timer (no drain for a second after it)")
	await _step(120)
	_check(player.special == 0.0 and player.special_ratio() == 0.0, "SPECIAL: it never drops below zero")
	# 重生清空
	player.gain_special(40.0)
	player.reset(player.global_position)
	_check(player.special == 0.0, "SPECIAL: respawning empties the gauge")
	await _drop(main)

	# 被打中 +3(换一份配置): 史莱姆砍中人物
	_use_special({"name": "Test Gauge", "max": 40, "color": "#ffffff", "gain": {"hurt": 3}})
	main = await _spawn_main()
	player = _player(main)
	slime = _spawn_monster(main, "slime", Vector2(455, 416))
	player.global_position = _at(main, Vector2(400, 416))
	slime.global_position = _at(main, Vector2(455, 416))
	slime.facing = -1
	await _step(2)
	var hp0: int = player.hp
	slime.start_attack(slime.attack)
	await _step(30)
	_check(player.hp < hp0 and is_equal_approx(player.special, 3.0), "SPECIAL: being hit raises the gauge by 3")
	await _drop(main)

	# 没有特殊能力的角色: 没有那一条, 生命值 / 法力值两条上下居中; 涨 / 花都不动
	_use_special({}, true)
	main = await _spawn()
	player = _player(main)
	hud = main.get_node("HUD")
	await _step(2)
	var block: Rect2 = hud.vitals_panel().get_global_rect()
	var only_hp: Rect2 = hud.hp_bar().get_global_rect()
	var only_mp: Rect2 = hud.mp_bar().get_global_rect()
	_check(not CharacterDB.has_special() and not player.has_special() and player.max_special == 0.0 and hud.special_bar() == null,
		"VITALS: a character without a special ability gets no third bar")
	_check(only_hp.end.y < only_mp.position.y and absf((only_hp.position.y - block.position.y - UiKit.PANEL_TOP) - (block.end.y - only_mp.end.y - UiKit.PANEL_BOTTOM)) <= 1.0
		and only_hp.position.y > block.position.y + UiKit.PANEL_TOP and hud.hp_bar().value == player.hp and hud.mp_bar().value == int(player.mp),
		"VITALS: ...and its HP and MP bars stack vertically, centred in the block  [%s %s]" % [str(only_hp), str(only_mp)])
	player.gain_special(30.0)
	_check(player.special == 0.0 and player.special_ratio() == 0.0 and not player.spend_special(1.0), "SPECIAL: a character without a special ability can neither gain nor spend any")
	await _drop(main)
	CharacterDB._reset()
	CharacterDB.ensure_loaded()

# ---------------------------------------------------------------- 怪物头顶的信息 / 大血条
## 怪物表里的 hp_bars(生命条分几层)读得对、写坏了报得出来; 生命分层的算法; 名字按等级差上色的规则; 房间刷怪时定下身份(普通 / 精英 / Boss);
## 头顶的等级 / 名字 / 生命条: 什么时候显示、画什么字、跟着包围盒走; HUD 上精英 / Boss 的大血条和进房间的出场提示; 换了语言跟着换
func _test_monster_tags() -> void:
	# 配置: 真正的表
	MonsterDB.ensure_loaded()
	var slime_def := MonsterDB.monster("slime")
	var boss_def := MonsterDB.monster("ogre_boss")
	_check(MonsterDB.errors.is_empty() and slime_def.hp_bars == 1 and MonsterDB.monster("ogre").hp_bars == 1 and boss_def.hp_bars == 3,
		"TAG CONFIG: hp_bars is read from the monster table - the test boss has three layers, a monster without the field has one")
	var lone := MonsterDB.spawn("ogre_boss")
	var small := MonsterDB.spawn("slime")
	var spawned: bool = lone != null and small != null and lone.hp_bars() == 3 and small.hp_bars() == 1
	if lone != null:
		lone.free()
	if small != null:
		small.free()
	_check(spawned, "TAG CONFIG: a spawned monster knows how many layers its HP bar has")

	# 写坏的 hp_bars: 每处都报出来, 换成 1; 旁边的未知字段照样报
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "slime", "name": "Slime", "hp": 30, "cost": 20, "hp_bars": 0},
		{"id": "ogre", "name": "Ogre", "hp": 100, "cost": 50, "hp_bars": 2.5},
		{"id": "ogre_boss", "name": "Ogre Boss", "scene": "res://scenes/ogre.tscn", "hp": 320, "cost": 500, "hp_bars": "three"},
		{"id": "ghost", "name": "Ghost", "scene": "res://scenes/slime.tscn", "hp": 10, "cost": 10, "hp_bars": 4, "hp_layers": 2},
	]})
	MonsterDB._loaded = true
	var bad := MonsterDB.errors
	var bar_errors := 0
	var unknown := false
	for e in bad:
		bar_errors += 1 if e.contains("的 hp_bars 要是") else 0
		unknown = unknown or e.contains("不认识的字段 'hp_layers'")
	_check(bad.size() == 4 and bar_errors == 3 and unknown
		and MonsterDB.monster("slime").hp_bars == 1 and MonsterDB.monster("ogre").hp_bars == 1 and MonsterDB.monster("ogre_boss").hp_bars == 1 and MonsterDB.monster("ghost").hp_bars == 4,
		"TAG VALIDATION: a zero / fractional / non-numeric hp_bars is reported and falls back to one layer, an unknown field beside it is still reported  [%d errors]" % bad.size())
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and MonsterDB.ids().has("ogre_boss"), "TAG VALIDATION: the real table loads again after the broken one")

	# 生命分几层: 每层 上限 / 层数, 上面几层先掉
	var probe := MonsterDB.spawn("ogre_boss")
	var layers_ok := probe != null
	if probe != null:
		var fills := func() -> Array:
			return [probe.hp_row_fill(0), probe.hp_row_fill(1), probe.hp_row_fill(2)]
		probe.max_hp = 300
		probe.hp = 300
		layers_ok = fills.call() == [1.0, 1.0, 1.0]
		probe.hp = 200
		layers_ok = layers_ok and fills.call() == [1.0, 1.0, 0.0]
		probe.hp = 150
		layers_ok = layers_ok and fills.call() == [1.0, 0.5, 0.0]
		probe.hp = 100
		layers_ok = layers_ok and fills.call() == [1.0, 0.0, 0.0]
		probe.hp = 1
		layers_ok = layers_ok and is_equal_approx(probe.hp_row_fill(0), 0.01) and fills.call().slice(1) == [0.0, 0.0]
		probe.hp = -20
		layers_ok = layers_ok and fills.call() == [0.0, 0.0, 0.0]
		# 上限不是层数的整数倍(300 / 3 = 100 一层; 这里 320 / 3)和上限比分层还小: 都按比例算
		probe.max_hp = 320
		probe.hp = 320
		layers_ok = layers_ok and fills.call() == [1.0, 1.0, 1.0]
		probe.hp = 100
		layers_ok = layers_ok and is_equal_approx(probe.hp_row_fill(0), 100.0 / 320.0 * 3.0) and fills.call().slice(1) == [0.0, 0.0]
		probe.max_hp = 2
		probe.hp = 1
		layers_ok = layers_ok and is_equal_approx(probe.hp_row_fill(0), 1.0) and is_equal_approx(probe.hp_row_fill(1), 0.5) and probe.hp_row_fill(2) == 0.0
		probe.free()
	_check(layers_ok, "TAG LAYERS: each layer holds max HP / layers and the top layers drain first (300 HP in 3 layers: 200 left = full / full / empty, 150 = full / half / empty, 1 = a sliver of the bottom one; 320 splits by ratio)")

	# 名字按和人物的等级差上色(真正的经验配置: 比人物低 5 级以内经验不打折)
	_check(MonsterTag.name_color(10, 10) == MonsterTag.WHITE and MonsterTag.name_color(13, 10) == MonsterTag.WHITE and MonsterTag.name_color(14, 10) == MonsterTag.YELLOW
		and MonsterTag.name_color(19, 10) == MonsterTag.YELLOW and MonsterTag.name_color(20, 10) == MonsterTag.RED and MonsterTag.name_color(40, 10) == MonsterTag.RED
		and MonsterTag.name_color(5, 10) == MonsterTag.WHITE and MonsterTag.name_color(4, 10) == MonsterTag.GRAY and MonsterTag.name_color(1, 10) == MonsterTag.GRAY
		and MonsterTag.rank_color(Monster.Rank.ELITE) == MonsterTag.ELITE and MonsterTag.rank_color(Monster.Rank.BOSS) == MonsterTag.BOSS,
		"TAG COLOUR: a monster's name is white within 3 levels either way, yellow from 4 levels above, red from 10 above, grey once it is low enough for reduced exp; elites and bosses have their own colours")
	_check(MonsterTag.BAR_WIDTH[Monster.Rank.ELITE] > MonsterTag.BAR_WIDTH[Monster.Rank.NORMAL] and MonsterTag.BAR_WIDTH[Monster.Rank.BOSS] > MonsterTag.BAR_WIDTH[Monster.Rank.ELITE]
		and MonsterTag.bar_height(Monster.Rank.NORMAL, 1) < MonsterTag.bar_height(Monster.Rank.ELITE, 1) and MonsterTag.bar_height(Monster.Rank.BOSS, 3) > MonsterTag.bar_height(Monster.Rank.BOSS, 1),
		"TAG SIZE: elites and bosses get a wider bar than normal monsters, and every extra HP layer makes it taller")

	# 进一个手工摆的地牢: 起点 -> 普通房(5 只史莱姆) -> 精英房(2 只食人魔) -> 3 x 2 的 Boss 房(Boss 500 + 5 只史莱姆跟班)
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var hud: CanvasLayer = main.get_node("HUD")
	var def := _make_dungeon("tags", "Tags", 1)
	def.elites = [_allow("ogre")]
	var layout := DungeonLayout.from_rooms([
		RoomDef.new(START), RoomDef.new(Vector2i(1, 0)), RoomDef.new(Vector2i(2, 0), Vector2i.ONE, RoomDef.Kind.ELITE),
		RoomDef.new(Vector2i(3, 0), Vector2i(3, 2), RoomDef.Kind.BOSS)], START, Vector2i(3, 0))
	await game.enter_dungeon(def, layout)
	await _settle(main)
	var d := _dungeon(main)
	var bar: Control = hud.big_bar()
	await _step(2)
	_check(not bar.visible and not hud._banner.text.begins_with("BOSS") and not hud._banner.text.begins_with("ELITE") and bar.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"BIG BAR: the start room shows neither a big bar nor an entry banner, and the bar never takes the mouse")
	_check((main.get_node("Battle") as BattleSpace).hit_landed.is_connected(hud._on_hit_landed) and main.get_node("FX").z_index > Monster.TAG_Z_INDEX,
		"TAG: the HUD listens to landed hits for the big bar, and the effects layer draws above the tags")

	# 普通房: 都是普通怪; 鼠标停在屏幕上方(不在任何怪身上)
	d.jump_to(Vector2i(1, 0))
	await _step(2)
	_pacify(main)
	await _mouse_move(Vector2(640.0, 40.0))
	var room := d.room
	_check(room.monsters.size() == 5 and room.monsters.all(func(m: Monster) -> bool: return m.rank == Monster.Rank.NORMAL and m.tag != null and m.tag.get_parent() == m),
		"TAG RANK: every monster of a normal room is a normal monster, each carrying its own tag  [%d monsters]" % room.monsters.size())
	_check(room.monsters.all(func(m: Monster) -> bool: return not m.tag.visible) and not bar.visible
		and not hud._banner.text.begins_with("ELITE") and not hud._banner.text.begins_with("BOSS"),
		"TAG: a normal monster's name and HP bar stay hidden until it is hit or hovered, and a normal room shows no big bar or banner")
	var slime := _spawn_monster(main, "slime", Vector2(560, 464))
	player.global_position = _at(main, Vector2(400, 464))
	player.facing = 1
	await _step(3)
	_check(slime.tag != null and not slime.tag.visible and slime.tag.text() == "Lv.1  Slime" and slime.tag.color_of(slime) == MonsterTag.WHITE,
		"TAG: a normal monster's tag reads out its level and translated name, white at the player's own level  [%s]" % (slime.tag.text() if slime.tag != null else "no tag"))
	slime.level = player.level + 4
	var yellow: bool = slime.tag.text() == "Lv.5  Slime" and slime.tag.color_of(slime) == MonsterTag.YELLOW
	slime.level = player.level + 10
	var red: bool = slime.tag.color_of(slime) == MonsterTag.RED
	slime.level = player.level
	_check(yellow and red and slime.tag.color_of(slime) == MonsterTag.WHITE, "TAG: four levels above the player the same monster's name turns yellow, ten above red, back to white in between")
	_check(slime.tag.global_position.y <= slime.bounds.position.y and absf(slime.tag.global_position.x - slime.bounds.get_center().x) <= 1.0
		and MonsterTag.hovered(slime, slime.bounds.get_center()) and not MonsterTag.hovered(slime, slime.bounds.get_center() + Vector2(400.0, 300.0)),
		"TAG: the tag floats above the sprite's bounding box, centred on it; the hover test is the bounding box grown a little")
	# 鼠标停在它身上: 显示; 挪开: 收起
	await _mouse_move(get_viewport().get_canvas_transform() * slime.bounds.get_center())
	var hovered: bool = slime.tag.visible
	await _mouse_move(Vector2(640.0, 40.0))
	_check(hovered and not slime.tag.visible, "TAG: hovering a monster shows its name and HP bar; moving the mouse away hides it again")
	# 被打中: 显示 LINGER 秒
	var weak := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	slime.take_hit(player, Hitbox.new(player, weak))
	await _step(1)
	var shown: bool = slime.tag.visible and slime.tag.linger() > MonsterTag.LINGER - 0.1
	await _step(60)
	_check(shown and slime.tag.visible and absf(slime.tag.linger() - (MonsterTag.LINGER - 1.0)) < 0.1, "TAG: being hit shows the tag for LINGER seconds (about 4 left after one second)  [%.2f]" % slime.tag.linger())
	await _step(300)
	_check(not slime.tag.visible, "TAG: ...and once that time has passed without another hit it hides again")
	slime.take_hit(player, Hitbox.new(player, weak))
	slime.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(1)
	_check(slime.is_dead() and is_instance_valid(slime.tag) and not slime.tag.visible, "TAG: a dead monster's tag goes away at once")

	# 精英房(地牢配了 elites): 固定 1 只精英排最前面(elite_count 不写 1), 绿名、头顶的信息一直显示; 后面是照普通房间取的小怪(白名)。
	# 大血条要打中一只精英才出来, 进房间时报一下精英的名字
	d.jump_to(Vector2i(2, 0))
	await _step(2)
	_pacify(main)
	await _mouse_move(Vector2(640.0, 40.0))
	room = d.room
	var ogre: Monster = room.monsters[0] if not room.monsters.is_empty() else null
	_check(room.monsters.size() >= 3 and room.monsters[0].rank == Monster.Rank.ELITE and room.monsters[0].def.id == "ogre" and room.monsters[0].tag.visible \
		and room.monsters[0].tag.color_of(room.monsters[0]) == MonsterTag.ELITE and room.monsters.slice(1).all(func(m: Monster) -> bool: return m.rank == Monster.Rank.NORMAL and not m.tag.visible),
		"TAG RANK: an elite room leads with its fixed elite - a green name, always shown - and fills the rest with normal monsters  [%d monsters]" % room.monsters.size())
	_check(hud._banner.text == "ELITE   ·   Ogre" and not bar.visible, "BIG BAR: entering the elite room announces its elites, but the big bar waits until one is hit  [%s]" % hud._banner.text)
	# 打中一只精英: 大血条跟着它
	player.global_position = _at(main, Vector2(460, 464))
	player.facing = 1
	ogre.global_position = _at(main, Vector2(560, 464))
	ogre.hp = ogre.max_hp - 40
	await _step(3)
	await _tap("attack")
	var landed := await _until(func() -> bool: return hud._elite == ogre, 40)
	await _step(1)
	_check(landed and bar.visible and bar.monster == ogre and bar.label() == "ELITE" and bar.title() == "  Lv.1  Ogre" and bar.count_text() == "%d / %d" % [ogre.hp, ogre.max_hp],
		"BIG BAR: hitting an elite puts it in the big bar - rank, level, name and HP numbers  [%s%s  %s]" % [bar.label(), bar.title(), bar.count_text()])
	_check(bar.get_global_rect().size.y == hud.BigBar.height(1), "BIG BAR: an elite with a single HP layer gets the one-layer bar")
	ogre.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(2)
	_check(ogre.is_dead() and not bar.visible, "BIG BAR: when that elite dies the bar goes away until another one is hit")

	# Boss 房(3 x 2): 排最前面的是 Boss, 跟班是普通怪; 大血条一进房间就跟着 Boss, 横幅报 Boss
	d.jump_to(Vector2i(3, 0))
	await _step(2)
	_pacify(main)
	room = d.room
	var boss: Monster = room.monsters[0] if not room.monsters.is_empty() else null
	_check(boss != null and boss.rank == Monster.Rank.BOSS and boss.def.id == "ogre_boss" and boss.tag.visible and boss.tag.color_of(boss) == MonsterTag.BOSS and room.monsters.size() == 6
		and room.monsters.slice(1).all(func(m: Monster) -> bool: return m.rank == Monster.Rank.NORMAL and not m.tag.visible),
		"TAG RANK: in the boss room the first monster is the boss (orange name, always shown), the minions behind it are normal monsters  [%d monsters]" % room.monsters.size())
	var rect: Rect2 = bar.get_global_rect()
	var bottom_row: Rect2 = hud.vitals_panel().get_global_rect()
	_check(bar.visible and bar.monster == boss and bar.label() == "BOSS" and bar.title() == "  Lv.1  Ogre Boss" and bar.count_text() == "320 / 320" and hud._banner.text == "BOSS   ·   Ogre Boss",
		"BIG BAR: entering the boss room shows the boss in the big bar right away and announces it  [%s%s  %s]" % [bar.label(), bar.title(), bar.count_text()])
	_check(is_equal_approx(rect.get_center().x, 640.0) and is_equal_approx(rect.size.x, bar.WIDTH) and is_equal_approx(rect.end.y, bottom_row.position.y - bar.GAP_ABOVE_ROW)
		and is_equal_approx(rect.size.y, bar.height(3)) and not rect.intersects(bottom_row),
		"BIG BAR: the bar is centred above the bottom row, as tall as three HP layers, clear of the row  [%s]" % str(rect))
	boss.hp = 100
	await _step(2)
	_check(bar.count_text() == "100 / 320" and is_equal_approx(boss.hp_row_fill(0), 100.0 / 320.0 * 3.0) and boss.hp_row_fill(1) == 0.0 and boss.hp_row_fill(2) == 0.0,
		"BIG BAR: the bar follows the boss's HP - 100 of 320 is most of the bottom layer, the two above it empty  [%s]" % bar.count_text())
	boss.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(2)
	_check(boss.is_dead() and not bar.visible and not boss.tag.visible, "BIG BAR: when the boss dies its bar and its tag go away")
	d.jump_to(Vector2i(1, 0))
	await _step(2)
	_check(not bar.visible, "BIG BAR: leaving a room puts the bar away")

	# 没配 elites 的地牢: 精英房按普通房间刷, 刷出来的也是普通怪, 也不报精英
	d.def = _make_dungeon("plain", "Plain", 1)
	d.build(layout)
	d.jump_to(Vector2i(2, 0))
	await _step(2)
	_pacify(main)
	room = d.room
	_check(not room.monsters.is_empty() and room.monsters.all(func(m: Monster) -> bool: return m.rank == Monster.Rank.NORMAL and not m.tag.visible)
		and not hud._banner.text.begins_with("ELITE") and not bar.visible,
		"TAG RANK: in a dungeon without elite spawns the elite room is filled like a normal room - normal monsters, no elite banner  [%d monsters]" % room.monsters.size())

	# 换语言: 头顶的字和大血条里的字画的时候才翻译, 当场跟着换
	d.def = def
	d.build(layout)
	d.jump_to(Vector2i(3, 0))
	await _step(2)
	_pacify(main)
	boss = d.room.monsters[0]
	I18n.set_locale("zh_CN")
	var zh_boss: bool = boss.tag.text() == "Lv.1  食人魔首领" and bar.title() == "  Lv.1  食人魔首领" and bar.label() == "BOSS"
	d.jump_to(Vector2i(2, 0))
	await _step(2)
	_pacify(main)
	var zh_elite: bool = hud._banner.text == "精英   ·   食人魔" and d.room.monsters[0].tag.text() == "Lv.1  食人魔"
	I18n.set_locale("en")
	# 头顶的字每帧重画, 当场换回来; 已经报出来的横幅留着原来的字, 下一次进房间才用新语言
	var back: bool = d.room.monsters[0].tag.text() == "Lv.1  Ogre"
	d.jump_to(Vector2i(1, 0))
	await _step(2)
	d.jump_to(Vector2i(2, 0))
	await _step(2)
	_pacify(main)
	_check(zh_boss and zh_elite and back and hud._banner.text == "ELITE   ·   Ogre",
		"TAG I18N: switching the language renames the monsters on the spot (tags, the big bar, the next entry banner)")
	await _drop(main)

# ---------------------------------------------------------------- 暴击 / 命中 / 回避 / 施放速度
## character.json 的 combat、怪物表的 crit / hit / evasion、装备的暴击 / 命中 / 回避 / 施放速度、技能的 speed: 读出来的值; 写坏了会报出来;
## 命中率的算法(命中率 - 回避率 - 等级压制)、Miss、暴击(物理 / 魔法分开、伤害 x 1.5 起)、动作跟攻速还是施放速度; 界面上跟着变的几处
func _test_crit_accuracy() -> void:
	# ---- 配置(真正的表)
	CharacterDB.ensure_loaded()
	MonsterDB.ensure_loaded()
	SkillDB.ensure_loaded()
	ItemDB.ensure_loaded()
	var clean := CharacterDB.errors.is_empty() and MonsterDB.errors.is_empty() and SkillDB.errors.is_empty() and ItemDB.errors.is_empty()
	_check(clean and CharacterDB.base_crit() == 0.0 and CharacterDB.base_crit(true) == 0.0 and CharacterDB.crit_damage() == 150.0,
		"COMBAT CONFIG: the character's base critical rates are 0 (physical and magic alike), a critical hit deals 150%% of the damage  %s" % str(CharacterDB.errors))
	_check(CharacterDB.hit_suppression(-3) == 0.0 and CharacterDB.hit_suppression(0) == 0.0 and CharacterDB.hit_suppression(5) == 0.0 and CharacterDB.hit_suppression(6) == 1.0
		and CharacterDB.hit_suppression(15) == 10.0 and CharacterDB.hit_suppression(35) == 30.0 and CharacterDB.hit_suppression(60) == 30.0,
		"COMBAT CONFIG: a monster up to 5 levels above the character costs no accuracy, beyond that 1 per level (6 levels: 1, 15 levels: 10), never more than 30")
	var mirage := MonsterDB.monster("mirage_slime")
	var slime_def := MonsterDB.monster("slime")
	_check(mirage != null and mirage.crit == 20.0 and mirage.evasion == 30.0 and mirage.accuracy == 0.0 and slime_def.evasion == 0.0 and slime_def.crit == 0.0
		and MonsterDB.monster("ogre_boss").accuracy == 0.0, "MONSTER CONFIG: crit / evasion / hit are read from a monster's entry (the mirage slime: 20% crit, 30% evasion); the other monsters have none")
	var spawned := MonsterDB.spawn("mirage_slime")
	var applied: bool = spawned != null and spawned.crit_rate == 20.0 and spawned.magic_crit_rate == 20.0 and spawned.evasion == 30.0 and spawned.accuracy == 0.0
	if spawned != null:
		spawned.free()
	_check(applied, "MONSTER CONFIG: a spawned monster carries its entry's crit (physical and magic alike), evasion and hit rate")
	_check(SkillDB.skill("wave_slash").speed == SkillDef.SPEED_CAST and SkillDB.skill("war_cry").speed == SkillDef.SPEED_CAST
		and SkillDB.skill("rising_slash").speed == SkillDef.SPEED_ATTACK and SkillDB.skill("second_wind").speed == SkillDef.SPEED_ATTACK,
		"SKILL CONFIG: a skill's \"speed\": \"cast\" makes it follow Casting Speed (Wave Slash, War Cry); without it a skill follows Attack Speed")
	var ring := ItemDB.item("falcon_ring")
	_check(ring != null and ring.stats == {"crit": 5.0, "mcrit": 3.0, "crit_dmg": 10.0, "hit": 4.0, "evasion": 2.0, "cast_speed": 5.0} and not ring.monster_drop,
		"ITEM CONFIG: gear can carry crit / mcrit / crit_dmg / hit / evasion / cast_speed (the test ring has a little of each and never drops)")
	_check(ItemDB.format_stat("crit", 5.0) == "+5%" and ItemDB.format_stat("evasion", -2.0) == "-2%" and ItemDB.format_stat("cast_speed", 25.0) == "+25%",
		"ITEM CONFIG: the new stats print like the other percentage stats (+5% / -2%)")

	# 写坏的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CharacterDB.PATH))
	data["combat"] = {
		"crit": {"physical": -1, "magic": "lots", "damage": 0, "luck": 1},
		"accuracy": {"gap": {"free": -2, "per_level": -1, "max": "lots"}, "extra": 1},
		"bonus": 1,
	}
	CharacterDB._reset()
	CharacterDB._parse(data)
	CharacterDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := CharacterDB.errors
	_check(bad.size() == 9 and _reports(bad, "combat.crit.physical") and _reports(bad, "combat.crit.magic") and _reports(bad, "combat.crit.damage 要 > 0")
		and _reports(bad, "combat.crit 里有不认识的字段 'luck'") and _reports(bad, "combat.accuracy.gap.free") and _reports(bad, "combat.accuracy.gap.per_level")
		and _reports(bad, "combat.accuracy.gap.max") and _reports(bad, "combat.accuracy 里有不认识的字段 'extra'") and _reports(bad, "里有不认识的字段 'bonus'"),
		"COMBAT VALIDATION: every problem in a broken combat block is reported (negative / non-numeric rates, a zero damage base, unknown fields; expected 9)  %s" % str(bad))
	_check(CharacterDB.base_crit() == 0.0 and CharacterDB.base_crit(true) == 0.0 and CharacterDB.crit_damage() == 150.0 and CharacterDB.hit_suppression(40) == 0.0,
		"COMBAT VALIDATION: broken values fall back to usable ones (no base crit, 150% critical damage, no level suppression)")
	data["combat"] = "nope"
	CharacterDB._reset()
	CharacterDB._parse(data)
	CharacterDB._loaded = true
	_check(CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "combat 不是一个对象") and CharacterDB.crit_damage() == 150.0, "COMBAT VALIDATION: a combat block that is not an object counts as no rules at all")
	data.erase("combat")
	CharacterDB._reset()
	CharacterDB._parse(data)
	CharacterDB._loaded = true
	_check(CharacterDB.errors.is_empty() and CharacterDB.base_crit() == 0.0 and CharacterDB.crit_damage() == 150.0 and CharacterDB.hit_suppression(30) == 0.0, "COMBAT VALIDATION: leaving the block out is fine - the same defaults")
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [{"id": "v_slime", "name": "V Slime", "scene": "res://scenes/slime.tscn", "hp": 10, "cost": 10, "crit": -5, "hit": "x", "evasion": true}]})
	MonsterDB._loaded = true
	bad = MonsterDB.errors
	_check(bad.size() == 3 and _reports(bad, "的 crit(暴击率)") and _reports(bad, "的 hit(命中率)") and _reports(bad, "的 evasion(回避率)")
		and MonsterDB.monster("v_slime").crit == 0.0 and MonsterDB.monster("v_slime").accuracy == 0.0 and MonsterDB.monster("v_slime").evasion == 0.0,
		"MONSTER VALIDATION: a negative crit, a non-numeric hit rate and a boolean evasion are each reported and become 0  %s" % str(bad))
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	SkillDB._reset()
	SkillDB._parse({
		"basic": {"ground": [{}], "air": {}},
		"skills": [
			{"id": "v_fast", "name": "Fast", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "speed": "fast", "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10}]},
			{"id": "v_slow", "name": "Slow", "type": "buff", "icon": "res://icon.svg", "pos": [1, 0], "speed": "cast", "time": 5, "stats": {"atk": 3}},
		],
	})
	SkillDB._loaded = true
	_check(SkillDB.errors.size() == 1 and _reports(SkillDB.errors, "技能 'v_fast' 的 speed 只能是 attack") and SkillDB.skill("v_fast").speed == SkillDef.SPEED_ATTACK
		and SkillDB.skill("v_slow").speed == SkillDef.SPEED_CAST, "SKILL VALIDATION: a speed other than attack / cast is reported and falls back to attack speed  %s" % str(SkillDB.errors))
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and MonsterDB.errors.is_empty() and CharacterDB.errors.is_empty(), "VALIDATION: the real tables load again after the broken ones")

	# ---- 命中率: 100 + 自己的命中率 - 目标的回避率, 夹在 0 ~ 100
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var slime := _spawn_monster(main, "slime", Vector2(700, 464))
	player.global_position = _at(main, Vector2(620, 464))
	player.facing = 1
	var chance := player.hit_chance(slime) == 100.0 and slime.hit_chance(player) == 100.0
	slime.evasion = 30.0
	chance = chance and player.hit_chance(slime) == 70.0
	player.accuracy = 25.0
	chance = chance and player.hit_chance(slime) == 95.0
	player.accuracy = 500.0
	chance = chance and player.hit_chance(slime) == 100.0
	player.accuracy = 0.0
	slime.evasion = 150.0
	chance = chance and player.hit_chance(slime) == 0.0
	_check(chance, "ACCURACY: chance to hit = 100 + hit rate - evasion (nothing added: 100; 30 evasion: 70; 25 hit rate: 95), kept within 0 ~ 100")
	# 等级压制: 怪比人物高 5 级以内不扣, 再每级扣 1, 最多 30; 堆命中率抵得回来
	slime.evasion = 0.0
	player.level = 10
	slime.level = 15
	var suppressed := player.hit_chance(slime) == 100.0
	slime.level = 18
	suppressed = suppressed and player.hit_chance(slime) == 97.0
	slime.level = 60
	suppressed = suppressed and player.hit_chance(slime) == 70.0
	player.accuracy = 30.0
	suppressed = suppressed and player.hit_chance(slime) == 100.0
	player.accuracy = 12.0
	suppressed = suppressed and player.hit_chance(slime) == 82.0
	player.accuracy = 0.0
	slime.level = 4
	suppressed = suppressed and player.hit_chance(slime) == 100.0
	# 怪打人物不吃等级压制: 只看人物的回避率
	player.level = 1
	slime.level = 60
	suppressed = suppressed and slime.hit_chance(player) == 100.0
	player.evasion = 12.0
	suppressed = suppressed and slime.hit_chance(player) == 88.0
	player.evasion = 0.0
	slime.level = 1
	_check(suppressed, "ACCURACY: fighting a monster above your level costs accuracy (5 levels: none, 8: 3, 50: the cap of 30) and hit rate buys it back; a monster attacking the character is never suppressed - only the character's evasion counts")
	# 装备给的: 猎鹰之戒(暴击 5 / 魔法暴击 3 / 暴击伤害 10 / 命中 4 / 回避 2 / 施放速度 5)
	slime.evasion = 30.0
	player.inventory.add(ring)
	player.inventory.equip_from(_ref_of(player.inventory, "falcon_ring"))
	var geared := player.crit_rate == 5.0 and player.magic_crit_rate == 3.0 and player.crit_damage == 10.0 and player.accuracy == 4.0 and player.evasion == 2.0
	geared = geared and is_equal_approx(player.cast_speed, 1.05) and is_equal_approx(player.attack_speed, 1.0) and player.hit_chance(slime) == 74.0
	geared = geared and player.inventory.stat_totals().get("crit") == 5.0 and player.stat_bonuses.get("cast_speed") == 5.0
	_check(geared, "GEAR: the ring's crit / mcrit / crit_dmg / hit / evasion land on the character, its Casting Speed goes up 5% while Attack Speed stays (so the hit chance against 30% evasion is 74)")
	# 增益给的(可以带小数、可以是负的); 到时间就没了
	var focus := SkillDef.new()
	focus.id = "test_focus"
	focus.display_name = "Test Focus"
	focus.type = SkillDef.Type.BUFF
	focus.buff_time.base = 10.0
	var plus := SkillDef.Scaled.new()
	plus.base = 7.5
	var minus := SkillDef.Scaled.new()
	minus.base = -2.0
	var haste := SkillDef.Scaled.new()
	haste.base = 20.0
	focus.stats = {"crit": plus, "evasion": minus, "cast_speed": haste}
	player._apply_buff(focus, 1)
	_check(player.crit_rate == 12.5 and player.evasion == 0.0 and is_equal_approx(player.cast_speed, 1.25) and is_equal_approx(player.attack_speed, 1.0),
		"BUFF: a buff's crit (+7.5), evasion (-2) and casting speed (+20) are added the same way (Casting Speed 1.25, Attack Speed still untouched)")
	player._tick_buffs(11.0)
	_check(player.crit_rate == 5.0 and player.evasion == 2.0 and is_equal_approx(player.cast_speed, 1.05), "BUFF: when it runs out every one of those goes with it")
	# 配置里的基础暴击率 / 基数是刷新能力的时候读的
	data["combat"] = {"crit": {"physical": 3, "magic": 7, "damage": 200}}
	CharacterDB._reset()
	CharacterDB._parse(data)
	CharacterDB._loaded = true
	player._refresh_stats()
	var bases := player.crit_rate == 8.0 and player.magic_crit_rate == 10.0 and is_equal_approx(player.crit_multiplier(), 2.1)
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	player._refresh_stats()
	bases = bases and player.crit_rate == 5.0 and player.magic_crit_rate == 3.0 and is_equal_approx(player.crit_multiplier(), 1.6) and CharacterDB.errors.is_empty()
	_check(bases, "CRIT: base critical rates and the damage base come from the config and are read whenever the stats are refreshed (3 / 7 / 200% -> back to 0 / 0 / 150%)")

	# ---- Miss: 判定框碰到了, 命中率没掷过
	slime.evasion = 1000.0
	slime.max_hp = 2000
	slime.hp = 2000
	player.global_position = _at(main, Vector2(620, 464))
	player.facing = 1
	var misses: Array = []
	var lands: Array = []
	var slime_hurts: Array = []
	var player_hurts: Array = []
	battle.hit_missed.connect(func(a: Entity, t: Entity, hb: Hitbox) -> void: misses.append([a, t, hb]))
	battle.hit_landed.connect(func(a: Entity, t: Entity, hb: Hitbox, d: int) -> void: lands.append([a, t, hb, d]))
	slime.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: slime_hurts.append(1))
	player.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: player_hurts.append(1))
	var hp0 := slime.hp
	var sp0 := player.special
	await _step(2)
	player.start_attack(player.basic_combo[0])
	await _step(8)   # 判定第 6 帧起生效
	var gray := _floating_node(main, "Miss")
	_check(slime.hp == hp0 and slime.state != Entity.State.HURT and player.hitstop == 0.0 and slime_hurts.is_empty() and lands.is_empty(), "MISS: a hit box touching a target it cannot hit does nothing - no damage, no hurt state, no hitstop, no hit_landed / hit_taken")
	_check(misses.size() == 1 and misses[0][0] == player and misses[0][1] == slime and battle.misses_dealt == 1 and battle.hits_dealt == 0 and gray != null and gray.color == Color("c8d0e0")
		and player.special == sp0, "MISS: it is reported once (hit_missed), a grey Miss floats over the target, the battle space counts it, and the attacker's special gauge does not rise")
	await _step(1)   # 面板每帧写: 等一帧再读
	var counted := _hud_label(main, "dodge") == "Missed  1      dodged  0"
	await _step(24)  # 判定窗口剩下的几帧 + 动作播完
	_check(counted and battle.misses_dealt == 1 and battle.hits_dealt == 0 and player.state != Entity.State.ATTACK, "MISS: the status panel counts it (Missed 1), and the same hit box does not roll again on its next frames against the same target")
	# 多段: 每一段是新判定框, 各掷各的; 直接调 take_hit 不掷骰, 必中
	var two := AttackDef.make({"duration": 0.5, "active_from": 0.05, "active_to": 0.1, "box": Rect2(4, 0, 104, 124), "damage": 5, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	two.segments.append(AttackDef.make({"active_from": 0.2, "active_to": 0.25, "box": Rect2(4, 0, 104, 124), "damage": 5, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0}))
	player.start_attack(two)
	await _step(20)
	var per_segment := battle.misses_dealt == 3 and battle.hits_dealt == 0 and misses.size() == 3
	var direct := slime.damage_taken(Hitbox.new(player, two))
	slime.take_hit(player, Hitbox.new(player, two))
	_check(per_segment and slime.hp == hp0 - direct and battle.misses_dealt == 3, "MISS: every segment of a multi-hit attack rolls on its own (two more misses); take_hit called directly never misses and is never counted")
	await _step(15)
	# 掷骰跟着命中率走
	seed(2024)
	slime.evasion = 54.0
	var won := 0
	for i in 400:
		won += 1 if battle.roll_hit(player, slime) else 0
	slime.evasion = 0.0
	var every := true
	for i in 50:
		every = every and battle.roll_hit(player, slime)
	slime.evasion = 1000.0
	var never := true
	for i in 50:
		never = never and not battle.roll_hit(player, slime)
	randomize()
	slime.evasion = 0.0
	_check(won > 150 and won < 250 and every and never, "ACCURACY: the roll follows the chance (50%% against 54%% evasion: %d of 400 rolls), a sure hit always hits, a hopeless one never does" % won)

	# ---- 暴击: 打中了再掷; 物理 / 魔法分开; 伤害 = 减完防御的 x 1.5(+暴击伤害的加成)
	slime.hp = hp0
	var phys := Hitbox.new(player, player.basic_combo[0])
	var spell := Hitbox.new(player, AttackDef.make({"damage": 40, "magic": true}))
	player.crit_rate = 0.0
	player.magic_crit_rate = 0.0
	player.crit_damage = 0.0
	var plain := slime.damage_taken(phys)
	var crit_ok := player.crit_chance(phys) == 0.0 and player.crit_chance(spell) == 0.0 and slime.crit_chance(Hitbox.new(slime, slime.attack)) == 0.0
	player.crit_rate = 15.0
	player.magic_crit_rate = 7.0
	crit_ok = crit_ok and player.crit_chance(phys) == 15.0 and player.crit_chance(spell) == 7.0
	player.crit_damage = 10.0
	crit_ok = crit_ok and slime.damage_taken(phys, true) == roundi(float(plain) * 1.6) and slime.damage_taken(phys) == plain
	_check(crit_ok, "CRIT: physical and magic damage each roll on their own critical rate; a critical hit deals (150 + the critical damage bonus)% of what is left after defense (x1.6 with +10)")
	player.crit_rate = 100.0
	player.crit_damage = 0.0
	lands.clear()
	player.start_attack(player.basic_combo[0])
	await _step(8)
	var dealt := roundi(float(plain) * 1.5)
	var hitbox: Hitbox = lands[0][2] if lands.size() == 1 else null
	var big := _floating_node(main, "-%d" % dealt)
	var tag := _floating_node(main, "CRITICAL")
	_check(lands.size() == 1 and slime.hp == hp0 - dealt and hitbox != null and hitbox.is_crit(slime) and tag != null and tag.font_size == 13
		and big != null and big.color == Color("ff9f2e") and big.font_size == 28, "CRIT: in battle a critical hit deals x1.5, the hit box remembers that target was crit, and the damage number is bigger and orange with CRITICAL above it  [hp %d, want %d]" % [slime.hp, hp0 - dealt])
	await _step(40)
	# 霸体的目标挨暴击一样算
	slime.global_position = _at(main, Vector2(980, 464))
	var boss := _spawn_monster(main, "ogre_boss", Vector2(700, 464))
	boss.max_hp = 2000
	boss.hp = 2000
	var boss_plain := boss.damage_taken(Hitbox.new(player, player.basic_combo[0]))
	lands.clear()
	player.start_attack(player.basic_combo[0])
	await _step(8)
	_check(lands.size() == 1 and boss.hp == 2000 - roundi(float(boss_plain) * 1.5) and boss.state != Entity.State.HURT and lands[0][2].is_crit(boss), "CRIT: a super-armored target takes the critical damage all the same and keeps acting")
	await _step(40)
	boss.free()
	# 怪物打人物: 怪物表的暴击率; 挨了暴击是更大的红字 + CRITICAL; 人物的回避率让它落空(绿色的 Miss, 计在 dodged 里)
	var wisp := _spawn_monster(main, "mirage_slime", Vector2(672, 464))
	var from_table := wisp.crit_rate == 20.0 and wisp.magic_crit_rate == 20.0 and wisp.evasion == 30.0
	wisp.crit_rate = 100.0
	wisp.facing = -1
	player.hp = player.max_hp
	player.evasion = 0.0   # 猎鹰之戒给了 2% 回避: 这一刀必须挨实了
	var taken := player.damage_taken(Hitbox.new(wisp, wisp.attack), true)
	lands.clear()
	wisp.start_attack(wisp.attack)
	await _step(8)
	var red := _floating_node(main, "-%d" % taken)
	_check(from_table and lands.size() == 1 and player.hp == player.max_hp - taken and lands[0][2].is_crit(player) and _floating(main, "CRITICAL")
		and red != null and red.color == Color("ff5a4a") and red.font_size == 28, "CRIT: a monster's crit comes from its entry (the mirage slime's 20%) and hits physical and magic alike; a critical hit on the character is a bigger, brighter red number")
	var keep := player.defense
	player.defense = 1000000
	var never_zero := player.damage_taken(Hitbox.new(wisp, wisp.attack)) == 1 and player.damage_taken(Hitbox.new(wisp, wisp.attack), true) == 2
	player.defense = keep
	_check(never_zero, "CRIT: damage never drops to zero - a hit that defense reduces to 1 still crits for 2")
	await _step(25)
	player.evasion = 1000.0
	var php := player.hp
	var taken_before := battle.hits_taken
	lands.clear()
	misses.clear()
	player_hurts.clear()
	wisp.start_attack(wisp.attack)
	await _step(8)
	var green := _floating_node(main, "Miss")
	var dodged := player.hp == php and player_hurts.is_empty() and lands.is_empty() and misses.size() == 1 and battle.misses_dodged == 1 and battle.hits_taken == taken_before
	dodged = dodged and green != null and green.color == Color("9fe36a")
	await _step(1)
	_check(dodged and _hud_label(main, "dodge") == "Missed  %d      dodged  1" % battle.misses_dealt, "DODGE: with evasion the monster's attack passes the character by - no damage, no hit_taken, a green Miss, and the panel counts a dodge")
	player.evasion = 0.0
	wisp.free()

	# ---- 动作跟攻速还是施放速度
	player.level = 30
	player.skills.add_sp(1000)
	for step: Array in [["rising_slash", 3], ["triple_slash", 3], ["charge_strike", 3], ["wave_slash", 1], ["war_cry", 1]]:
		for i in int(step[1]):
			player.skills.learn(step[0], player.level)
	for i in 4:
		player.skills.set_slot(i, ["rising_slash", "wave_slash", "war_cry", "triple_slash"][i])
	player.mp = float(player.max_mp)
	var ogre := _spawn_monster(main, "ogre", Vector2(700, 464))
	ogre.max_hp = 5000
	ogre.hp = 5000
	player.crit_rate = 0.0
	player.magic_crit_rate = 0.0
	player.global_position = _at(main, Vector2(620, 464))
	player.facing = 1
	await _step(3)
	_check(player.try_cast(0) and is_equal_approx(player.cast_speed, 1.05) and is_equal_approx(player._segments[0].duration, 0.46) and is_equal_approx(player.anim.speed_scale, 1.0),
		"SPEED: a skill without \"speed\": \"cast\" ignores Casting Speed (Rising Slash keeps its 0.46 s motion at +5% casting speed)")
	await _step(40)
	player.inventory.equip_from(_ref_of(player.inventory, "iron_sword"))
	var asp: float = player.attack_speed
	var motion := SkillDB.attack(SkillDB.skill("rising_slash"), 3, 1.0, asp)
	var dash := SkillDB.attack(SkillDB.skill("charge_strike"), 3, 1.0, 1.25)
	_check(is_equal_approx(asp, 1.05) and is_equal_approx(motion.duration, 0.46 / 1.05) and is_equal_approx(motion.active_from, 0.12 / 1.05) and is_equal_approx(motion.active_to, 0.24 / 1.05)
		and is_equal_approx(motion.speed, 1.05), "SPEED: SkillDB.attack squeezes the whole timeline into the speed it is given and remembers the speed for the animation")
	_check(is_equal_approx(dash.lunge, 460.0 * 1.25) and is_equal_approx(SkillDB.skill("charge_strike").lunge, 460.0) and is_equal_approx(SkillDB.attack(SkillDB.skill("charge_strike"), 1).lunge, 460.0),
		"SPEED: the lunge speeds up with the motion, so a dash covers the same distance; the skill's own data is never touched")
	player.skills._cooldowns.clear()
	player.mp = float(player.max_mp)
	var basic := player.basic_combo
	var tuned := is_equal_approx(basic[0].duration, 0.42 / 1.05) and is_equal_approx(basic[0].speed, 1.05) and is_equal_approx(basic[0].lunge, 60.0 * 1.05) and is_equal_approx(basic[2].cancel_from, 0.28 / 1.05)
	_check(player.try_cast(0) and tuned and is_equal_approx(player._segments[0].duration, 0.46 / 1.05) and is_equal_approx(player.anim.speed_scale, 1.05) and player.state == Entity.State.ATTACK,
		"SPEED: with +5% Attack Speed (the iron sword) Rising Slash's motion is 5% shorter and its animation plays 5% faster; the basic attacks follow as before, their lunge now 5% faster too")
	var ohp := ogre.hp
	await _step(7)   # 0.12 / 1.05 = 0.114 秒: 第 7 帧就生效(原速是第 8 帧)
	var early := ogre.hp < ohp
	await _step(40)
	_check(early and is_equal_approx(player.anim.speed_scale, 1.0), "SPEED: the hit lands earlier (frame 7 instead of 8); the animation speed goes back to normal once the attack is over")
	# 跟施放速度的: 攻速再高也不动它。加上 +20% 施放速度的增益 -> 1.25
	player._apply_buff(focus, 1)
	player.magic_crit_rate = 0.0
	player.skills._cooldowns.clear()
	player.mp = float(player.max_mp)
	ohp = ogre.hp
	_check(is_equal_approx(player.cast_speed, 1.25) and player.try_cast(1) and is_equal_approx(player._segments[0].duration, 0.5 / 1.25) and is_equal_approx(player._segments[0].active_from, 0.14 / 1.25)
		and is_equal_approx(player.anim.speed_scale, 1.25), "SPEED: a \"speed\": \"cast\" skill follows Casting Speed whatever the Attack Speed - Wave Slash's motion is 20% shorter at 1.25 and its animation plays 25% faster")
	await _step(7)   # 0.14 / 1.25 = 0.112 秒: 第 7 帧生效(原速是第 9 帧)
	var cast_hit := ogre.hp == ohp - roundi(70.0 * float(player.magic_power) / 100.0)
	await _step(40)
	player.skills._cooldowns.clear()
	player.mp = float(player.max_mp)
	player.try_cast(2)
	var cry: AttackDef = player._segments[0]
	var buff_motion := is_equal_approx(cry.duration, 0.4 / 1.25) and cry.active_to <= cry.active_from and is_equal_approx(player.anim.speed_scale, 1.25)
	await _step(30)
	_check(cast_hit and buff_motion and is_equal_approx(player.basic_combo[0].speed, 1.05) and player.buffs().has("war_cry"), "SPEED: Wave Slash hits on frame 7 for its usual damage; a buff's cast motion follows its speed too (War Cry: 0.4 s -> 0.32 s); basic attacks still follow Attack Speed")
	# 强制取消接出来的技能是同一份数据; 怪物的动作永远是原速
	player._tick_buffs(11.0)
	player.skills._cooldowns.clear()
	player.mp = float(player.max_mp)
	player.start_attack(player.basic_combo[0])
	player.chain_attack(SkillDB.attack(SkillDB.skill("wave_slash"), 1, 1.0, player.cast_speed))
	var chained := is_equal_approx(player.attack_def.speed, player.cast_speed) and is_equal_approx(player.anim.speed_scale, player.cast_speed)
	await _step(40)
	var monster_speed: bool = is_equal_approx(ogre.attack.speed, 1.0) and is_equal_approx(ogre.attack.duration, 0.7)
	await _until(func() -> bool: return ogre.state == Entity.State.IDLE, 300)   # 被挑飞过: 等它落地、躺够、起来
	monster_speed = monster_speed and ogre.start_attack(ogre.attack)
	monster_speed = monster_speed and is_equal_approx(ogre.anim.speed_scale, 1.0) and is_equal_approx(ogre._segments[0].duration, 0.7)
	await _step(50)
	_check(chained and monster_speed and is_equal_approx(ogre.anim.speed_scale, 1.0), "SPEED: a skill chained in through a force cancel carries its speed like any other; a monster's motion always plays at its own pace")

	# ---- 界面
	var hud: CanvasLayer = main.get_node("HUD")
	var ui: CanvasLayer = main.get_node("CharacterUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	await _mouse_move(Vector2(640.0, 40.0))
	await _press("toggle_character")
	await _step(2)
	var rows: Dictionary = ui._rows
	_check(rows["crit"]["value"] == "5%" and rows["crit"]["bonus"] == "(+5%)" and rows["mcrit"]["value"] == "3%" and rows["mcrit"]["bonus"] == "(+3%)" and rows["crit_dmg"]["value"] == "160%"
		and rows["crit_dmg"]["bonus"] == "(+10%)" and rows["hit"]["value"] == "4%" and rows["hit"]["bonus"] == "(+4%)" and rows["evasion"]["value"] == "2%" and rows["evasion"]["bonus"] == "(+2%)"
		and rows["evasion"]["color"] == UiKit.GOOD and rows["cast_speed"]["value"] == "" and rows["cast_speed"]["bonus"] == "+5%" and rows["attack_speed"]["bonus"] == "+5%",
		"CHARACTER UI: critical rates, critical damage, hit rate and evasion are listed as totals with the gear's bonus in brackets; casting speed is listed as a bonus like attack speed")
	player.inventory.unequip("ring")
	await _step(2)
	var naked: bool = rows["crit"]["value"] == "0%" and rows["crit"]["bonus"] == "" and rows["crit_dmg"]["value"] == "150%" and rows["crit_dmg"]["bonus"] == "" and rows["evasion"]["value"] == "0%" and rows["cast_speed"]["bonus"] == "+0%"
	player._apply_buff(focus, 1)
	await _step(2)
	_check(naked and rows["crit"]["value"] == "8%" and rows["crit"]["bonus"] == "(+8%)" and rows["evasion"]["value"] == "-2%" and rows["evasion"]["bonus"] == "(-2%)" and rows["evasion"]["color"] == UiKit.BAD,
		"CHARACTER UI: with nothing on they show the base values and no bonus; a buff's +7.5% crit shows green, its -2% evasion red")
	player._tick_buffs(11.0)
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _step(2)
	var ring_slot := _ref_of(player.inventory, "falcon_ring")
	var listed := items.slot_view(ring_slot) != null
	if listed:
		await _mouse_move(items.slot_view(ring_slot).get_global_rect().get_center())
	var stat_texts: PackedStringArray = []
	for label in items._tt_stats.get_children():
		stat_texts.append(label.text)
	_check(listed and items._tooltip.visible and items._tt_name.text == "Falcon Ring" and stat_texts == PackedStringArray(["Casting Speed", "+5%", "Physical Critical Rate", "+5%", "Magic Critical Rate", "+3%",
		"Critical Damage", "+10%", "Hit Rate", "+4%", "Evasion Rate", "+2%"]), "ITEM UI: the ring's tooltip lists every new bonus  %s" % str(stat_texts))
	await _mouse_move(skills_ui.tree_slot("wave_slash").get_global_rect().get_center())
	var cast_rows := _tooltip_rows(skills_ui)
	await _mouse_move(skills_ui.tree_slot("rising_slash").get_global_rect().get_center())
	var attack_rows := _tooltip_rows(skills_ui)
	await _mouse_move(skills_ui.tree_slot("basic_mastery").get_global_rect().get_center())
	var passive_rows := _tooltip_rows(skills_ui)
	_check(cast_rows.get("Speed") == "Casting Speed" and cast_rows.get("Based on") == "Magic attack" and attack_rows.get("Speed") == "Attack Speed" and not passive_rows.has("Speed"),
		"SKILL UI: an active skill's tooltip says which speed its motion follows; a passive has no such row")
	await _press("ui_cancel")
	await _press("ui_cancel")
	await _press("ui_cancel")
	var counted_ok := battle.misses_dealt == 3 and battle.misses_dodged == 1 and _hud_label(main, "dodge") == "Missed  3      dodged  1"
	I18n.set_locale("zh_CN")
	await _step(2)
	var zh := _hud_label(main, "dodge") == "打空  3      回避  1" and ItemDB.stat_name("crit") == "物理暴击率" and ItemDB.stat_name("cast_speed") == "施放速度"
	zh = zh and I18n.t("Speed") == "速度" and I18n.t("Casting Speed") == "施放速度" and I18n.t("Hit Rate") == "命中率"
	I18n.set_locale("en")
	await _step(2)
	_check(counted_ok and zh and _hud_label(main, "dodge") == "Missed  3      dodged  1", "HUD: the status panel counts the player's misses and dodges in the dungeon, in both languages")
	await _drop(main)

# ---------------------------------------------------------------- 通关结算画面
## 这一趟的记录(RunLog)和通关结算画面: 进地牢开一份, 记经验和捡起来的怪物掉落; 通关时弹出来(不锁人物, 之后接着捡的也记进去);
## 三个去向(再打一次 / 选择地下城 / 回城); 通关以后地牢里能开大地图; Esc 的次序; 没打过的地牢不弹; 换语言跟着换
func _test_clear_screen() -> void:
	# 测试用的地牢要有一个以上的房间: 再打一次(R)是按地牢的定义随机生成布局的, 只有一个房间的地牢一进来就通关, 不会弹结算
	var def := _make_dungeon("t_results", "Results Dungeon", 1, 3, Vector2i(6, 5))
	var expert := WorldDB.difficulty(1)
	var log := RunLog.new(def, expert, 3)
	var changes := [0]
	log.changed.connect(func() -> void: changes[0] += 1)
	_check(log.def == def and log.difficulty == expert and log.level_from == 3 and log.exp == 0 and log.loot_ids().is_empty() and not log.finished() and changes[0] == 0,
		"RUN: a new run is empty (no exp, no loot, not finished) and remembers its dungeon, its difficulty and the level it began at")
	await _step(120)
	_check(is_equal_approx(log.seconds(), 2.0) and log.time_text() == "0:02", "RUN: the clock starts when the run begins  [%s]" % log.time_text())
	log.add_exp(0)
	log.add_loot("slime_jelly", 0)
	_check(log.exp == 0 and log.loot_ids().is_empty() and changes[0] == 0, "RUN: gaining nothing changes nothing")
	log.add_exp(12)
	log.add_loot("slime_jelly", 2)
	log.add_loot("iron_scrap", 1)
	log.add_loot("slime_jelly", 3)
	_check(log.exp == 12 and log.loot_ids() == ["slime_jelly", "iron_scrap"] and log.loot_count("slime_jelly") == 5 and log.loot_count("iron_scrap") == 1 and log.loot_count("no_such_item") == 0 and changes[0] == 4,
		"RUN: exp adds up; loot of one kind merges into one line, the lines keep the order of first picking")
	_check(log.finish() and log.finished() and not log.finish(), "RUN: the clear finishes a run once")
	var frozen: float = log.seconds()
	await _step(60)
	log.add_exp(5)
	log.add_loot("iron_scrap", 1)
	_check(is_equal_approx(log.seconds(), frozen) and log.exp == 17 and log.loot_count("iron_scrap") == 2,
		"RUN: after the clear the clock has stopped, but exp and loot gained later are still recorded")

	# --- 进地牢开一份; 没通关什么都不弹, 大地图也开不了
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var hud: CanvasLayer = main.get_node("HUD")
	var items: CanvasLayer = main.get_node("ItemUI")
	var map := _world_map(main)
	var clear_ui: ClearUI = main.get_node("ClearUI")
	_check(game.run == null and not clear_ui.is_open(), "RESULTS: in town there is no run and no results window")
	var results := [0]
	game.dungeon_results.connect(func(_run: RunLog) -> void: results[0] += 1)
	await game.enter_dungeon(def, DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(2)
	var run := game.run
	_check(run != null and run.def == def and run.difficulty == null and run.level_from == player.level and run.exp == 0 and run.loot_ids().is_empty() and not run.finished()
		and not clear_ui.is_open() and results[0] == 0,
		"RESULTS: entering a dungeon starts a run (the dungeon, the level the player came in at, nothing gained yet); nothing pops up")
	await _press("toggle_world_map")
	_check(not map.is_open() and not game.world_map_open and not clear_ui.is_open(), "RESULTS: before the clear the world map still cannot be opened inside a dungeon")

	# --- 经验和战利品: 怪死了, 得到的经验(等级差 / 难度算完之后的数)记进去; 它掉的东西捡起来才算战利品
	var gained := [0]
	player.exp_gained.connect(func(amount: int) -> void: gained[0] += amount)
	var loot_events: Array = []
	player.loot_picked.connect(func(d: ItemDef, n: int) -> void: loot_events.append([d.id, n]))
	DropDB._reset()
	DropDB._parse({
		"gear": {"chance": 1.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]},
		"monsters": [{"id": "t_results", "gear_chance": 1.0, "drops": [{"item": "slime_jelly", "chance": 1.0}]}],
	})
	DropDB._loaded = true
	var monsters := await _monsters_with(main, "slime")
	_check(not monsters.is_empty() and game.run == run, "RESULTS: setup - in a room with slimes, still the same run")
	var slime: Monster = null
	for m in monsters:
		if m.def != null and m.def.id == "slime":
			slime = m
	slime.drop_table = "t_results"
	slime.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(45)
	var world: Node2D = _room(main).world
	var lying := _ground(world)
	_check(run.exp == gained[0] and gained[0] > 0 and run.loot_ids().is_empty() and loot_events.is_empty() and lying.size() == 2
		and lying.all(func(g: GroundItem) -> bool: return g.dropped),
		"RESULTS: the killed monster's exp goes into the run; its two drops lie on the ground as monster drops but are not loot until picked up")
	## 等地上的东西落稳, 走到 item 旁边按 X 捡起来。返回捡没捡到。
	## 按 X 捡的是脚边最近的一件: 两件掉得近的时候站在它左边 30 px, 比它近的可能是另一件(偶发: 捡走的是另一件, 这一件还在)。
	## 所以挑一个站过去 item 最近的位置
	var pick := func(item: GroundItem) -> bool:
		await _step(2)
		if not is_instance_valid(item):
			return false
		player.velocity = Vector2.ZERO
		var beside := false
		for offset: Vector2 in [Vector2(-30.0, 0.0), Vector2(30.0, 0.0), Vector2(0.0, 30.0), Vector2(0.0, -30.0), Vector2(-55.0, 0.0), Vector2(55.0, 0.0), Vector2.ZERO]:
			player.global_position = item.landing_point() + offset
			if player.nearest_item() == item:
				beside = true
				break
		await _step(2)
		await _press("pick_up")
		return beside and not is_instance_valid(item)
	var gear: GroundItem = null
	var jelly: GroundItem = null
	for g in lying:
		if g.stack.def.id == "slime_jelly":
			jelly = g
		else:
			gear = g
	var gear_id: String = gear.stack.def.id if gear != null else ""
	var picked_gear: bool = await pick.call(gear)
	var picked_jelly: bool = await pick.call(jelly)
	_check(picked_gear and picked_jelly and loot_events == [[gear_id, 1], ["slime_jelly", 1]] and run.loot_ids() == [gear_id, "slime_jelly"],
		"RESULTS: picking up a monster's drops records them as loot, in the order picked")
	# 自己从物品栏扔出去的: 不是怪物掉的, 捡回来不记
	var jelly_before: int = run.loot_count("slime_jelly")
	var events_before: int = loot_events.size()
	player.drop_from_inventory(_ref_of(player.inventory, "slime_jelly"))
	await _step(45)
	var tossed := _ground(world)
	var tossed_ok := tossed.size() == 1 and not tossed[0].dropped
	var picked_tossed: bool = await pick.call(tossed[0])
	_check(tossed_ok and picked_tossed and loot_events.size() == events_before and run.loot_count("slime_jelly") == jelly_before and _ground(world).is_empty(),
		"RESULTS: an item thrown out of the inventory is not a monster drop; picking it back up is not loot")
	# 留在房间里的掉落, 换房间时收走、回来再放回: 还是怪物掉的, 那时捡起来照样算
	var cell: Vector2i = _dungeon(main).cell
	GroundItem.scatter(world, _room(main).arena, player.global_position, [ItemStack.new(ItemDB.item("slime_jelly"))])
	await _step(45)
	_dungeon(main).jump_to(START)
	await _step(2)
	_dungeon(main).jump_to(cell)
	_pacify(main)
	await _step(2)
	var back := _ground(_room(main).world)
	var back_ok := back.size() == 1 and back[0].dropped
	jelly_before = run.loot_count("slime_jelly")
	events_before = loot_events.size()
	var picked_back: bool = await pick.call(back[0])
	_check(back_ok and picked_back and loot_events.size() == events_before + 1 and run.loot_count("slime_jelly") == jelly_before + 1,
		"RESULTS: a drop left behind in a room is still a monster drop when the room is re-entered; picking it up then counts")
	DropDB._reset()
	DropDB.ensure_loaded()
	_check(DropDB.errors.is_empty(), "RESULTS: the real drop config is back in place")

	# --- 通关: 这一份记录收尾, 结算画面弹出来, 写的是这一趟的数
	await _clear_boss_room(main)
	_check(results[0] == 1 and clear_ui.is_open() and clear_ui.run() == run and run.finished() and _dungeon(main).is_cleared(),
		"RESULTS: clearing the boss room finishes the run and pops up the results window showing it")
	_check(hud._banner.text == "DUNGEON CLEAR", "RESULTS: the banner at that moment only says DUNGEON CLEAR - the ways out are on the results window")
	_check(clear_ui.title_text() == "DUNGEON CLEAR" and clear_ui.subtitle_text() == "Results Dungeon  ·  " + def.describe(),
		"RESULTS: the title names the clear, the line under it the dungeon  [%s]" % clear_ui.subtitle_text())
	var rows := clear_ui.rows()
	var level_line := "Lv.%d" % player.level if player.level == run.level_from else "Lv.%d  ->  Lv.%d" % [run.level_from, player.level]
	_check(rows["Time"] == run.time_text() and rows["EXP gained"] == "+%d" % gained[0] and run.exp == gained[0] and rows["Level"] == level_line,
		"RESULTS: the three lines show this run's time, exp and level  [%s | %s | %s]" % [rows["Time"], rows["EXP gained"], rows["Level"]])
	var first := clear_ui.loot_row(0)
	var second := clear_ui.loot_row(1)
	_check(clear_ui.loot_rows() == 2 and first["id"] == gear_id and first["name"] == ItemDB.item(gear_id).display_name and first["count"] == ""
		and second["id"] == "slime_jelly" and second["name"] == "Slime Jelly" and second["count"] == "x2" and second["color"] == ItemDB.rarity_color("common") and clear_ui.empty_text() == "",
		"RESULTS: the loot list shows what was picked up: the name in its rarity colour, the count when there is more than one")
	_check(clear_ui.retry_button().text == "R  play again" and clear_ui.choose_button().text == "Choose dungeon" and clear_ui.town_button().text == "B  back to town",
		"RESULTS: the buttons are the three ways out, with their keys read from the input map")
	_check(SkillDB.action_key("ui_cancel") == "Escape" and SkillDB.action_key("reset") == "R" and SkillDB.action_key("toggle_world_map") == "N"
		and clear_ui.hint_text() == "Escape  close      N  world map",
		"RESULTS: the hint line names the Esc key too - a built-in action (ui_cancel) only stores a key code, a project action a physical one  [%s]" % clear_ui.hint_text())
	_check(not player.input_locked and not game.transitioning, "RESULTS: the results window does not lock the player")
	var stood: Vector2 = player.global_position
	Input.action_press("move_right")
	await _step(10)
	Input.action_release("move_right")
	_check(player.global_position.x > stood.x + 20.0 and clear_ui.is_open(), "RESULTS: the player keeps walking while it is open")
	# 通关以后接着捡的也记进去, 画面跟着变(Boss 房里本来就有 Boss 掉的东西, 所以认准自己摆的那一件)
	var extra: GroundItem = GroundItem.scatter(_room(main).world, _room(main).arena, player.global_position, [ItemStack.new(ItemDB.item("iron_scrap"))])[0]
	await _step(45)
	var picked_more: bool = await pick.call(extra)
	_check(picked_more and clear_ui.is_open() and clear_ui.loot_rows() == 3 and clear_ui.loot_row(2)["name"] == "Iron Scrap" and run.loot_count("iron_scrap") == 1,
		"RESULTS: loot picked up after the clear joins the list while the window is open  [picked %s, %d rows, loot %s]" % [picked_more, clear_ui.loot_rows(), str(run.loot_ids())])
	await _step(60 * 3)
	_check(hud._banner.modulate.a < 0.01 and clear_ui.is_open(), "RESULTS: the banner fades after a moment; the results window stays")

	# --- Esc 一次只关一个窗口: 结算画面排在最后, 别的窗口开着时先关那些
	await _press("toggle_inventory")
	await _press("ui_cancel")
	_check(not items.is_open() and clear_ui.is_open(), "RESULTS: with the inventory open, Esc closes that first")
	await _press("ui_cancel")
	_check(not clear_ui.is_open() and clear_ui.run() == null and game.run == run and run.finished() and not game.menu_open, "RESULTS: the next Esc closes the results window (and does not open the system menu behind it); the finished run itself is still there")

	# --- 通关以后地牢里能开大地图(N); 关掉恢复控制
	await _press("toggle_world_map")
	_check(map.is_open() and game.world_map_open and player.input_locked and game.place is Dungeon and not game.transitioning, "RESULTS: after the clear N opens the world map inside the dungeon")
	await _press("ui_cancel")
	_check(not map.is_open() and not player.input_locked and game.run == run and not clear_ui.is_open(), "RESULTS: closing the map gives control back; no results window comes back")

	# --- R / 再打一次: 新的一趟, 记录从零开始; 结算画面开着的时候 R 照样管用(画面当场收起来)。
	# 这一段的黑屏过渡是 0(_spawn), 切换地点当场就做完了, 所以看的是结果
	var old: RunLog = run
	await _press("reset")
	await _settle(main)
	run = game.run
	_check(run != null and run != old and run.def == def and run.exp == 0 and run.loot_ids().is_empty() and not run.finished() and not clear_ui.is_open(),
		"RESULTS: the new run starts from zero, for the same dungeon")
	await _clear_boss_room(main)
	_check(clear_ui.is_open(), "RESULTS: setup - cleared again after R, the window is up (a random multi-room layout)")
	old = run
	await _press("reset")
	_check(not clear_ui.is_open() and game.run != old and game.run.exp == 0, "RESULTS: R works with the results window open: the window goes away and a new run starts from zero")
	await _settle(main)
	_check(not clear_ui.is_open() and not game.transitioning and not player.input_locked, "RESULTS: setup - the new run has settled, no window up")

	# --- 选择地下城: 结算画面上的按钮在地牢里打开大地图; Esc 关掉大地图, 结算画面还在; 再开一次, Enter 进另一个地牢
	await _clear_boss_room(main)
	run = game.run
	var here := _dungeon(main)
	await _mouse_click(clear_ui.choose_button().get_global_rect().get_center())
	_check(map.is_open() and game.world_map_open and player.input_locked and game.place == here and not game.transitioning and clear_ui.is_open(),
		"RESULTS: Choose dungeon opens the world map right inside the dungeon, input locked meanwhile")
	var target: GameData.DungeonDef = map.selected_dungeon()
	await _press("ui_cancel")
	_check(not map.is_open() and not player.input_locked and clear_ui.is_open() and game.run == run, "RESULTS: Esc closes the map; the results window is still up underneath")
	await _mouse_click(clear_ui.choose_button().get_global_rect().get_center())
	_check(map.is_open() and map.selected_dungeon() == target, "RESULTS: it opens again, still on the dungeon it had selected")
	await _mouse_click(map.enter_button().get_global_rect().get_center())
	await _settle(main)
	var next := _dungeon(main)
	_check(not map.is_open() and not clear_ui.is_open(), "RESULTS: Enter dungeon: the map and the results window are gone")
	_check(next != here and next.def == target and game.run != null and game.run.def == target and game.run.exp == 0 and game.area == WorldDB.area_of(target.id),
		"RESULTS: it goes straight into the chosen dungeon, with a new run for it")

	# --- 回城: 结算画面上的按钮 = B; 回到城镇, 这一带的记录不要了
	await _clear_boss_room(main)
	_check(clear_ui.is_open() and game.run != null and game.run.def == target, "RESULTS: setup - the chosen dungeon is cleared, its own results are up")
	await _mouse_click(clear_ui.town_button().get_global_rect().get_center())
	await _settle(main)
	_check(game.place is PlaceMap and not player.input_locked and not clear_ui.is_open() and game.run == null, "RESULTS: Back to town brings the player to town; the window and the run are gone")
	await game.enter_dungeon(target, null, WorldDB.difficulty(0))
	await _settle(main)
	await _press("back_to_town")
	await _settle(main)
	_check(game.place is PlaceMap and game.run == null, "RESULTS: B after a clear still works too")

	# --- 没打过的地牢不弹结算: 只有一个房间的布局一进来就通关(Boss 房里没刷过怪), 横幅照旧
	await _drop(main)
	main = await _spawn_main()
	game = _game(main)
	player = _player(main)
	hud = main.get_node("HUD")
	items = main.get_node("ItemUI")
	clear_ui = main.get_node("ClearUI")
	_check(_dungeon(main).is_cleared() and hud._banner.text == "DUNGEON CLEAR" and not clear_ui.is_open() and game.run != null and not game.run.finished(),
		"RESULTS: a dungeon that is cleared the moment it is entered (no monsters ever in the boss room) gets the banner but no results window")
	# 地牢原地重新 build = 新的一趟: 记录从零开始
	run = game.run
	run.add_exp(7)
	_dungeon(main).build(DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(2)
	_check(game.run != run and game.run.exp == 0 and not clear_ui.is_open(), "RESULTS: rebuilding the dungeon in place starts a fresh run")

	# --- 手里拿着物品点结算画面: 不算点到窗口外面, 不扔
	await _clear_boss_room(main)
	_check(clear_ui.is_open(), "RESULTS: setup - the results window is up")
	await _press("toggle_inventory")
	var free := Inventory.Ref.bag("equipment", 1)
	await _mouse_click(items.slot_view(free).get_global_rect().get_center())
	var panel: Control = clear_ui.panels()[0]
	var r := panel.get_global_rect()
	var lying_before: int = _ground(player.get_parent()).size()
	await _mouse_click(Vector2(r.position.x + 40.0, r.position.y + 30.0))
	var lying_after: Array[GroundItem] = _ground(player.get_parent())
	_check(items.hand() != null and lying_after.size() == lying_before and not items.confirm_open(),
		"RESULTS: holding an item and clicking the results window does not throw the item away  [%d -> %d on the ground]" % [lying_before, lying_after.size()])
	await _mouse_click(items.slot_view(free).get_global_rect().get_center())
	_check(items.hand() == null and items.is_open(), "RESULTS: setup - the item is back in its slot")

	# --- 换语言: 开着的结算画面跟着换
	I18n.set_locale("zh_CN")
	await _step(2)
	var zh_rows := clear_ui.rows()
	var zh: bool = clear_ui.title_text() == "地下城通关" and zh_rows.has("获得经验") and zh_rows["获得经验"] == "+%d" % game.run.exp and clear_ui.empty_text() == "没有捡到东西"
	zh = zh and clear_ui.retry_button().text == "%s  再打一次" % SkillDB.action_key("reset") and clear_ui.choose_button().text == "选择地下城" and clear_ui.town_button().text == "%s  回城" % SkillDB.action_key("back_to_town")
	I18n.set_locale("en")
	await _step(2)
	_check(zh and clear_ui.title_text() == "DUNGEON CLEAR" and clear_ui.empty_text() == "Nothing picked up" and clear_ui.choose_button().text == "Choose dungeon",
		"RESULTS: the open results window follows a language switch, and back")
	await _drop(main)


# ---------------------------------------------------------------- 金币与商店: 配置和规则(纯数据)
## shops.json / 掉落表的金币 / 难度的金币倍率能读出来而且每一项都写得对; 掷金币; Inventory 的钱包(上限)和买 / 卖 / 回购;
## 写错的地方 ShopDB / DropDB / ItemDB 会报出来
func _test_shop_data() -> void:
	ShopDB.ensure_loaded()
	var ids := ShopDB.ids()
	_check(ShopDB.errors.is_empty(), "SHOP CONFIG: shops.json loads without errors  %s" % str(ShopDB.errors))
	_check(ids == ["general_store", "forge"], "SHOP CONFIG: the shops come from the config, in its order  %s" % str(ids))
	var store := ShopDB.shop("general_store")
	var potion := ItemDB.item("potion_hp_small")
	var large := ItemDB.item("potion_hp_large")
	_check(store != null and store.display_name == "General Store" and store.goods.size() == 2 and store.item(0) == potion and int(store.goods[0]["price"]) == potion.price
		and store.item(1) == large and int(store.goods[1]["price"]) == large.price and store.item(9) == null and ShopDB.has("forge") and not ShopDB.has("no_such"),
		"SHOP CONFIG: a shop lists its goods; goods without a price of their own sell at the item's price")
	_check(ShopDB.sell_price(potion) == 5 and ShopDB.sell_price(ItemDB.item("slime_jelly")) == 1 and ShopDB.sell_price(ItemDB.item("moonlit_sabre")) == 1500,
		"SHOP CONFIG: selling pays the price times sell_ratio, rounded down (20 -> 5, 5 -> 1, 6000 -> 1500)")
	_check(ShopDB.gold_name() == "Gold" and ShopDB.gold_color() == Color("ffd96a") and ShopDB.gold_max() == 200000000 and ShopDB.buyback_max() == 24,
		"SHOP CONFIG: gold has a name, a colour and a cap; a shop remembers a limited number of sold stacks")
	# 城镇里的店员: 摆设里写了 shop 的 NPC 开的都是配置里有的商店, 别的摆设不是店员
	var keepers := 0
	var keepers_ok := true
	for p in TownDB.start_town().places:
		for raw in p.props:
			var prop := Prop.make(raw)
			if raw.has("shop"):
				keepers += 1
				keepers_ok = keepers_ok and prop.kind == Prop.Kind.NPC and ShopDB.has(prop.shop)
			else:
				keepers_ok = keepers_ok and not prop.is_keeper()
			prop.free()   # 没进场景树的节点用完自己释放, 不然进程退出时报泄漏
	_check(keepers == 2 and keepers_ok, "SHOP CONFIG: the town's shopkeepers (%d) are NPCs that open shops the config knows; other props are not keepers" % keepers)
	var gold_by_difficulty: Array = []
	for d in WorldDB.difficulties():
		gold_by_difficulty.append(d.gold)
	_check(gold_by_difficulty == [1.0, 1.2, 1.5, 2.0], "GOLD CONFIG: every difficulty has a gold multiplier  %s" % str(gold_by_difficulty))

	# 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	ShopDB._reset()
	ShopDB._parse({
		"gold": {"name": "", "color": "nope", "max": 0, "bogus": 1},
		"sell_ratio": 1.5,
		"buyback_max": 0,
		"extra": 1,
		"shops": [
			{"name": "No Id"},
			{"id": "a", "name": "A", "goods": [{"id": "potion_hp_small"}, {"id": "no_such"}, {"id": "potion_hp_small"}, {"id": "iron_sword", "price": -1}, "bogus"]},
			{"id": "a"},
			{"id": "b", "goods": "nope"},
			"not a dict",
			{"id": "c", "goods": [{"id": "slime_jelly", "prce": 3}]},
		],
	})
	ShopDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := ShopDB.errors
	var kept: Array[String] = ShopDB.ids()
	_check(kept == ["a", "c"] and bad.size() == 17 and str(bad).contains("不认识的字段") and str(bad).contains("重复") and str(bad).contains("no_such") and str(bad).contains("一件货都没有"),
		"SHOP VALIDATION: a broken config is reported instead of crashing; broken shops are dropped, broken goods skipped (%d problems, expected 17)  %s" % [bad.size(), str(bad)])
	_check(ShopDB.shop("a").goods.size() == 1 and int(ShopDB.shop("a").goods[0]["price"]) == 20 and int(ShopDB.shop("c").goods[0]["price"]) == 5
		and ShopDB.sell_price(potion) == 0 and ShopDB.gold_max() == ShopDB.DEFAULT_GOLD_MAX,
		"SHOP VALIDATION: a bad price / an unknown field costs only that good; a bad sell_ratio means shops pay nothing, a bad cap falls back to the default")
	ShopDB._reset()
	ShopDB.ensure_loaded()
	_check(ShopDB.errors.is_empty() and ShopDB.ids() == ids, "SHOP VALIDATION: the real config loads again after the broken one")

	# 掷金币: 按掉落表的金币规则和等级; 精英 / Boss 的倍率; 掉落表可以覆盖一部分
	DropDB.ensure_loaded()
	var slime_rule := DropDB.table("slime").gold
	var boss_rule := DropDB.table("ogre_boss").gold
	_check(slime_rule.chance == 1.0 and slime_rule.min_amount == 3 and slime_rule.max_amount == 7 and slime_rule.per_level == 2
		and boss_rule.min_amount == 30 and boss_rule.max_amount == 60 and boss_rule.chance == 1.0 and boss_rule.per_level == 2,
		"GOLD CONFIG: every drop table rolls gold by the shared rule; a table can override part of it (the boss drops more)")
	_check(DropDB.gold_scale(Monster.Rank.NORMAL) == 1.0 and DropDB.gold_scale(Monster.Rank.ELITE) == 4.0 and DropDB.gold_scale(Monster.Rank.BOSS) == 12.0, "GOLD CONFIG: elites and bosses drop more gold")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var in_range := true
	for i in 100:
		var g := DropDB.roll_gold("slime", 4, 1.0, rng)
		in_range = in_range and g >= 9 and g <= 13   # [3, 7] + 2 x (4 - 1)
	_check(in_range, "GOLD CONFIG: with the real rule a Lv.4 slime drops 9 ~ 13 gold")
	DropDB._reset()
	DropDB._parse({
		"gear": {"chance": 0.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]},
		"gold": {"chance": 1.0, "amount": [10, 10], "per_level": 5, "elite": 4.0, "boss": 12.0},
		"monsters": [{"id": "g_always"}, {"id": "g_never", "gold": {"chance": 0.0}}, {"id": "g_fixed", "gold": {"amount": [3, 3], "per_level": 0}}, {"id": "g_rare", "gold": {"chance": 0.5}}],
	})
	DropDB._loaded = true
	var rolled := true
	var seen_rare := false
	for i in 60:
		var r := DropDB.roll_gold("g_rare", 1, 1.0, rng)
		seen_rare = seen_rare or r > 0
		rolled = rolled and (r == 10 or r == 0) and DropDB.roll_gold("g_always", 1, 1.0, rng) == 10 and DropDB.roll_gold("g_always", 5, 1.0, rng) == 30 \
			and DropDB.roll_gold("g_always", 1, 4.0, rng) == 40 and DropDB.roll_gold("g_never", 1, 1.0, rng) == 0 \
			and DropDB.roll_gold("g_fixed", 9, 1.0, rng) == 3 and DropDB.roll_gold("no_such", 1, 1.0, rng) == 0
	_check(rolled and seen_rare, "GOLD ROLL: gold follows the table's rule and the monster's level, times the scale passed in; chance 0 or no table -> none, chance 0.5 -> some of the time")
	DropDB._reset()
	DropDB._parse({
		"gear": {"chance": 0.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]},
		"gold": "nope",
		"monsters": [{"id": "g_bad", "gold": {"chance": 2, "amount": [3, 1], "per_level": -1, "elite": 3}}],
	})
	DropDB._loaded = true
	var bad_gold := DropDB.errors
	DropDB._reset()
	DropDB._parse({
		"gear": {"chance": 0.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]},
		"gold": {"elite": 0},
		"monsters": [{"id": "g_bad2", "gold": "x"}],
	})
	DropDB._loaded = true
	var bad_gold2: int = DropDB.errors.size()
	var rolls_nothing := DropDB.roll_gold("g_bad", 1, 1.0, rng) == 0 and DropDB.roll_gold("g_bad2", 1, 1.0, rng) == 0
	DropDB._reset()
	DropDB.ensure_loaded()
	_check(bad_gold.size() == 5 and str(bad_gold).contains("不是一个对象") and str(bad_gold).contains("elite") and bad_gold2 == 2 and rolls_nothing and DropDB.errors.is_empty(),
		"GOLD VALIDATION: a broken gold rule is reported (not an object, chance out of range, min above max, negative per level, elite only on the shared rule, elite must be above 0) and rolls nothing  %d / %d" % [bad_gold.size(), bad_gold2])
	# 配置里没写 gold: 谁都不掉金币
	DropDB._reset()
	DropDB._parse({"gear": {"chance": 0.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]}, "monsters": [{"id": "g_none"}]})
	DropDB._loaded = true
	var none := DropDB.roll_gold("g_none", 5, 1.0, rng) == 0 and DropDB.errors.is_empty()
	DropDB._reset()
	DropDB.ensure_loaded()
	_check(none, "GOLD ROLL: a config without a gold rule drops no gold")

	# 钱包: 上限; 得到 / 花掉
	var inv := Inventory.new()
	var deltas: Array = []
	inv.gold_changed.connect(func(delta: int) -> void: deltas.append(delta))
	_check(inv.gold == 0 and inv.add_gold(50) == 50 and inv.gold == 50 and deltas == [50], "GOLD: gold is a number on the character, not an item; adding reports the change")
	_check(inv.add_gold(0) == 0 and inv.add_gold(-5) == 0 and deltas.size() == 1 and inv.spend_gold(0) and deltas.size() == 1, "GOLD: zero or negative amounts change nothing")
	inv.gold = ShopDB.gold_max() - 30
	_check(inv.add_gold(100) == 30 and inv.gold == ShopDB.gold_max() and deltas.back() == 30 and inv.add_gold(1) == 0, "GOLD: gold is capped at the config's max; what does not fit is not taken")
	_check(not inv.spend_gold(ShopDB.gold_max() + 1) and inv.gold == ShopDB.gold_max() and not inv.spend_gold(-1) and inv.spend_gold(25)
		and inv.gold == ShopDB.gold_max() - 25 and deltas.back() == -25, "GOLD: spending needs enough gold; a failed spend changes nothing")
	_check(I18n.num(0) == "0" and I18n.num(999) == "999" and I18n.num(1000) == "1,000" and I18n.num(1234567) == "1,234,567" and I18n.num(-1500) == "-1,500",
		"GOLD: amounts are written with thousands separators (I18n.num; how it follows the language is in _test_i18n_numbers)")
	_check(Inventory.new().gold == 0, "GOLD: a fresh inventory has no gold")
	var fresh := Inventory.new()
	fresh.apply_starter(ItemDB.starter())
	_check(fresh.gold == 150, "GOLD: the starter kit's gold is handed out with its items")

	inv.apply_starter(ItemDB.starter())   # 后面的买卖用带着开局礼包的物品栏
	# 买: 钱够、放得下才成交
	inv.gold = 0
	var shop_id := "general_store"
	var potions: int = inv.count_of("potion_hp_small")
	var gold_events0: int = deltas.size()
	_check(inv.buy(shop_id, 0) == Inventory.Trade.NO_GOLD and inv.count_of("potion_hp_small") == potions, "BUY: without gold nothing is sold")
	inv.gold = 19
	_check(inv.buy(shop_id, 0) == Inventory.Trade.NO_GOLD and inv.gold == 19, "BUY: one gold short is still not enough")
	inv.gold = 100
	_check(inv.buy(shop_id, 0) == Inventory.Trade.OK and inv.gold == 80 and inv.count_of("potion_hp_small") == potions + 1 and deltas.slice(gold_events0) == [-20],
		"BUY: buying pays the price and puts the item into the bag")
	_check(inv.buy(shop_id, 0, 3) == Inventory.Trade.OK and inv.gold == 20 and inv.count_of("potion_hp_small") == potions + 4, "BUY: buying several at once pays several times")
	_check(inv.buy(shop_id, 0, 2) == Inventory.Trade.NO_GOLD and inv.buy(shop_id, 7) == Inventory.Trade.NO_SUCH_THING and inv.buy("no_such", 0) == Inventory.Trade.NO_SUCH_THING
		and inv.buy(shop_id, 0, 0) == Inventory.Trade.NO_SUCH_THING and inv.buy(shop_id, -1) == Inventory.Trade.NO_SUCH_THING and inv.gold == 20 and inv.count_of("potion_hp_small") == potions + 4,
		"BUY: not enough gold for the whole lot, or no such goods / shop / count -> nothing happens")
	var tight := Inventory.new()
	tight.gold = 100000
	var stack_max := potion.max_stack
	potion.max_stack = 2
	while tight.add(potion, 2) == 0:
		pass   # 把消耗品页塞满(每格 2 个)
	var room: int = tight.room_for(potion)
	var full_buys: bool = tight.buy(shop_id, 0) == Inventory.Trade.NO_ROOM and tight.buy(shop_id, 0, 5) == Inventory.Trade.NO_ROOM and tight.gold == 100000
	potion.max_stack = stack_max
	_check(room == 0 and full_buys and tight.room_for(potion) > 0, "BUY: with a full bag nothing is sold, not even part of it")
	# 卖: 只收物品栏 / 快捷栏里的, 整堆一起卖, 得 定价 x sell_ratio x 个数, 记进这家商店的回购列表
	inv.gold = 0
	var jelly_ref := _ref_of(inv, "slime_jelly")
	_check(inv.sell(shop_id, jelly_ref) == Inventory.Trade.OK and inv.gold == 3 and inv.count_of("slime_jelly") == 0
		and inv.buyback_of(shop_id) == [{"id": "slime_jelly", "count": 3, "total": 3}] and inv.buyback_of("forge").is_empty(),
		"SELL: a whole stack goes for sell price x count and is remembered by that shop for buying back")
	_check(inv.sell(shop_id, jelly_ref) == Inventory.Trade.CANNOT_SELL and inv.sell(shop_id, Inventory.Ref.equip("weapon")) == Inventory.Trade.CANNOT_SELL
		and inv.sell(shop_id, Inventory.Ref.bag("equipment", 23)) == Inventory.Trade.CANNOT_SELL and inv.sell("no_such", _ref_of(inv, "iron_sword")) == Inventory.Trade.NO_SUCH_THING
		and inv.count_of("iron_sword") == 1, "SELL: an empty slot, something worn, or a shop that does not exist -> nothing is sold")
	var medal := ItemDB.item("novice_medal")
	var price := medal.price
	medal.price = 0
	var unsold: bool = ShopDB.sell_price(medal) == 0 and inv.sell(shop_id, _ref_of(inv, "novice_medal")) == Inventory.Trade.CANNOT_SELL and inv.count_of("novice_medal") == 1
	medal.price = price
	_check(unsold, "SELL: something with no price is not bought by shops")
	# 回购: 按卖价整条买回; 钱不够 / 放不下时那条还在
	inv.gold = 2
	_check(inv.buy_back(shop_id, 0) == Inventory.Trade.NO_GOLD and inv.count_of("slime_jelly") == 0 and inv.buyback_of(shop_id).size() == 1,
		"BUY BACK: without the gold it cost nothing comes back; the offer stays")
	var jelly := ItemDB.item("slime_jelly")
	var jelly_max := jelly.max_stack
	jelly.max_stack = 1
	while inv.add(jelly, 1) == 0:
		pass   # 把材料页塞满(每格 1 个)
	inv.gold = 100
	_check(inv.buy_back(shop_id, 0) == Inventory.Trade.NO_ROOM and inv.buyback_of(shop_id).size() == 1, "BUY BACK: with a full bag it stays in the list")
	jelly.max_stack = jelly_max
	while true:
		var left_ref := _ref_of(inv, "slime_jelly")
		if left_ref == null:
			break
		inv.take(left_ref)
	_check(inv.gold == 100 and inv.buy_back(shop_id, 0) == Inventory.Trade.OK and inv.gold == 97 and inv.count_of("slime_jelly") == 3 and inv.buyback_of(shop_id).is_empty(),
		"BUY BACK: the sold stack comes back for what it sold for")
	_check(inv.buy_back(shop_id, 0) == Inventory.Trade.NO_SUCH_THING and inv.buy_back("forge", 0) == Inventory.Trade.NO_SUCH_THING and inv.buy_back(shop_id, -1) == Inventory.Trade.NO_SUCH_THING,
		"BUY BACK: nothing left to buy back")
	# 超了 buyback_max 条: 最早卖的挤掉
	_check(inv.sell(shop_id, _ref_of(inv, "slime_jelly")) == Inventory.Trade.OK and inv.gold == 100 and inv.buyback_of(shop_id).size() == 1, "SELL: setup - the jelly is sold again")
	var limit := ShopDB._buyback_max
	ShopDB._buyback_max = 2
	for id in ["iron_sword", "copper_ring", "swift_boots"]:
		inv.sell(shop_id, _ref_of(inv, id))
	var remembered: Array = inv.buyback_of(shop_id)
	ShopDB._buyback_max = limit
	_check(remembered.size() == 2 and remembered[0]["id"] == "swift_boots" and remembered[1]["id"] == "copper_ring" and inv.buyback_of("forge").is_empty(),
		"SELL: a shop remembers at most buyback_max sold stacks - the oldest are dropped; other shops keep their own lists")

	# 开局带的钱写坏了会报出来
	ItemDB._reset()
	ItemDB._parse({
		"slots": [{"id": "weapon", "name": "Weapon"}],
		"rarities": [{"id": "common", "name": "Common", "color": "#ffffff"}],
		"tabs": [{"id": "equipment", "name": "Gear"}, {"id": "consumable", "name": "Potions"}, {"id": "material", "name": "Materials"}],
		"items": [],
		"starter": {"gold": -3},
	})
	var bad_starter: int = ItemDB.errors.size()
	ItemDB._reset()
	ItemDB.ensure_loaded()
	ShopDB._reset()
	ShopDB.ensure_loaded()
	_check(bad_starter == 1 and ItemDB.errors.is_empty() and ShopDB.errors.is_empty() and ItemDB.item("potion_hp_small").price == 20,
		"GOLD VALIDATION: a starter gold that is not a non-negative whole number is reported; the real items and shops load again")


# ---------------------------------------------------------------- 地上的金币
## 怪物死了掉金币(按掉落表和等级, 精英 / Boss / 难度乘倍率); 走过去自动捡(不用按 X); 没落地 / 死了 / 钱包满了不捡;
## 和物品不压着; 换房间收走再放回; 结算画面的金币一行
func _test_gold_ground() -> void:
	var main := await _spawn_main()
	var game := _game(main)
	var player := _player(main)
	var inv := player.inventory
	var world: Node2D = _room(main).world
	var arena: Arena = _room(main).arena
	_check(inv.gold == 150 and game.run != null and game.run.gold == 0, "GOLD: the character starts with the starter kit's gold; a run's gold count starts at 0")
	var picked: Array = []
	player.gold_picked.connect(func(amount: int, at: Vector2) -> void: picked.append([amount, at]))
	var g0: int = inv.gold
	var spot := _at(main, Vector2(600, 464))
	var pile := GroundGold.place(world, arena, spot, 25)
	player.global_position = _at(main, Vector2(300, 464))
	await _step(2)
	var as_drop: GroundDrop = pile   # 按基类看它: 地上的金币不是物品(_ground 不收它)
	_check(is_instance_valid(pile) and pile.settled and pile.amount == 25 and not (as_drop is GroundItem) and player.nearest_gold() == null and inv.gold == g0,
		"GOLD: a pile of gold lies on the ground (it is not an item); from far away it is not picked up")
	player.global_position = spot + Vector2(30.0, 0.0)
	await _step(2)
	_check(not is_instance_valid(pile) and inv.gold == g0 + 25 and picked == [[25, spot]] and _floating(main, "+25 G") and game.run.gold == 25,
		"GOLD: walking up to it picks it up without pressing anything; '+25 G' floats where it lay; the run counts it")
	# 没落稳不捡
	player.global_position = _at(main, Vector2(300, 464))
	await _step(2)
	var bounced := GroundGold.scatter(world, arena, _at(main, Vector2(640, 464)), 9, RandomNumberGenerator.new())
	player.global_position = bounced.landing_point()
	await _step(2)
	var still_bouncing: bool = is_instance_valid(bounced) and not bounced.settled and inv.gold == g0 + 25
	await _step(45)
	_check(still_bouncing and not is_instance_valid(bounced) and inv.gold == g0 + 34 and picked.back()[0] == 9, "GOLD: a pile still bouncing cannot be picked up; once it has settled it is")
	# 死了不捡
	var dead_pile := GroundGold.place(world, arena, player.global_position, 5)
	player.die()
	await _step(3)
	var dead_keeps: bool = is_instance_valid(dead_pile) and inv.gold == g0 + 34
	player.reset(player.global_position)
	await _step(2)
	_check(dead_keeps and not is_instance_valid(dead_pile) and inv.gold == g0 + 39, "GOLD: a dead character picks nothing up; back on their feet it is collected")
	# 钱包满了捡不动; 差多少捡多少, 剩下的留在地上
	inv.gold = ShopDB.gold_max()
	var at_cap := GroundGold.place(world, arena, player.global_position, 7)
	await _step(2)
	var capped: bool = is_instance_valid(at_cap) and at_cap.amount == 7 and inv.gold == ShopDB.gold_max()
	inv.gold = ShopDB.gold_max() - 3
	await _step(2)
	_check(capped and is_instance_valid(at_cap) and at_cap.amount == 4 and inv.gold == ShopDB.gold_max() and picked.back()[0] == 3,
		"GOLD: at the cap nothing is taken; 3 short of it, 3 are taken and the rest stays on the ground")
	at_cap.take(4)
	inv.gold = g0 + 39
	_check(game.run.gold == 42 and picked.size() == 4, "GOLD: the run counts exactly the gold picked up  [%d]" % game.run.gold)
	# 和物品不压着(共用一套落点规则); 物品照旧要按 X, 金币不用
	var goods := GroundItem.place(world, arena, _at(main, Vector2(900, 464)), ItemStack.new(ItemDB.item("slime_jelly")))
	var beside := GroundGold.scatter(world, arena, _at(main, Vector2(880, 464)), 5, RandomNumberGenerator.new())
	await _step(45)
	_check(is_instance_valid(beside) and beside.landing_point().distance_to(goods.global_position) >= GroundDrop.MIN_GAP and is_instance_valid(goods)
		and not _ground(world).is_empty() and _piles(world).size() == 1, "GOLD: gold and items share one rule for landing spots, so they do not land on each other")

	# 怪物死了掉金币
	for node in world.get_children():
		if node is GroundGold or node is GroundItem:
			node.queue_free()
	player.global_position = _at(main, Vector2(200, 464))
	DropDB._reset()
	DropDB._parse({
		"gear": {"chance": 0.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]},
		"gold": {"chance": 1.0, "amount": [8, 8], "per_level": 0, "elite": 4.0, "boss": 12.0},
		"monsters": [{"id": "slime", "gold": {"chance": 0.0}}, {"id": "ogre"}, {"id": "ogre_boss"}],
	})
	DropDB._loaded = true
	await _step(2)
	var slime := _spawn_monster(main, "slime", Vector2(500, 300))
	var ogre := _spawn_monster(main, "ogre", Vector2(620, 300))
	var elite := _spawn_monster(main, "ogre", Vector2(740, 300))
	elite.rank = Monster.Rank.ELITE
	var boss := _spawn_monster(main, "ogre_boss", Vector2(860, 300))
	boss.rank = Monster.Rank.BOSS
	var hard := GameData.DifficultyDef.new()
	hard.gold = 2.0
	hard.drops = 1.0
	hard.exp = 1.0
	boss.difficulty = hard
	slime.die()
	ogre.die()
	elite.die()
	boss.die()
	await _step(2)
	var amounts: Array = []
	for p in _piles(world):
		amounts.append(p.amount)
	amounts.sort()
	_check(amounts == [8, 32, 192] and slime.is_dead() and game.run.gold == 42,
		"GOLD: a dying monster drops gold by its table and level; an elite x4, a boss x12, times the difficulty's gold multiplier; a table with chance 0 drops none  %s" % str(amounts))
	DropDB._reset()
	DropDB.ensure_loaded()

	# 结算画面的金币一行(这里直接把这一份记录交给结算画面; 通关时怎么交给它在 _test_clear_screen 里)
	var run: RunLog = game.run
	var clear_ui: ClearUI = main.get_node("ClearUI")
	clear_ui.show_results(run)
	await _step(1)
	var gold_line: String = clear_ui.rows()["Gold"]
	run.add_gold(0)
	run.add_gold(8)
	var gold_line2: String = clear_ui.rows()["Gold"]
	clear_ui.hide_results()
	_check(gold_line == "+42 G" and gold_line2 == "+50 G" and not clear_ui.is_open(),
		"GOLD: the results window has a Gold line with what was picked up during the run, and it keeps counting after the clear  [%s -> %s]" % [gold_line, gold_line2])

	# 换房间: 没捡的金币留在原来的房间, 回来还在原来的位置; 重新开始就清掉
	var d := _dungeon(main)
	d.build(DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(2)
	var lying := GroundGold.place(d.room.world, d.room.arena, spot, 21)
	player.global_position = spot + Vector2(-400.0, 0.0)
	_check(game.run != run and game.run.gold == 0 and _piles(d.room.world).size() == 1, "GOLD: a new run starts its gold count at 0")
	var went: bool = await _walk_into_door(main, DungeonLayout.Dir.LEFT, Vector2(130, 484))
	_pacify(main)
	await _step(30)
	_check(went and d.cell == Vector2i(-1, 0) and _piles(d.room.world).is_empty() and game.run.gold == 0, "GOLD: gold stays behind in the room you left")
	_kill_all(main)
	await _step(5)
	went = await _walk_into_door(main, DungeonLayout.Dir.RIGHT, Vector2(1216.0 - 120.0, 464))
	_pacify(main)
	await _step(30)
	var back := _piles(d.room.world)
	_check(went and d.cell == START and back.size() == 1 and back[0].amount == 21 and back[0].settled and back[0].global_position.distance_to(spot) <= 0.01,
		"GOLD: coming back on foot, the pile is still lying where it was")
	GroundGold.place(d.room.world, d.room.arena, spot, 3)
	d.build(DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(2)
	_check(d._leftovers.is_empty() and _piles(d.room.world).is_empty() and game.run.gold == 0, "GOLD: starting the dungeon over clears the gold that was lying around")
	await _step(105)   # 等 Game 的复活计时器到点(上面死过一次), 免得它等一会儿去碰已经释放的玩家
	await _drop(main)


# ---------------------------------------------------------------- 窗口: 拖动、记住、提到最前、面板让位
## 每个窗口的标题是把子: 拖得动、松开贴到最近的角并记进设置文件、始终留在屏幕里、右键回默认; 点到的 / 打开的窗口提到最前,
## 手里拿着物品 / 确认框开着的时候那个界面钉在最前面; 说明 / 状态 / 小地图面板被窗口压到的行收起来; 横幅在面板下面;
## 提示框不压窗口带的最下面。记进设置文件的摆法(重开还在、写坏的当没写、读进来 / 变长之后夹回屏幕里)见 _test_window_settings,
## 技能树的滚动见 _test_skill_tree_scroll
func _test_windows() -> void:
	# 前面的测试开过窗口, 那些场景早就释放了: 登记表里只剩这些已经没有了的条目, 查的时候一个都不算
	_check(UiWindow._all.size() >= 5 and UiWindow.windows().is_empty() and UiWindow.find("skills") == null and UiWindow.open_rects().is_empty(),
		"WINDOWS: windows freed with their scenes are not listed any more - the registry only counts live ones")
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var inv := player.inventory
	var hud: CanvasLayer = main.get_node("HUD")
	var items: CanvasLayer = main.get_node("ItemUI")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var ch: CanvasLayer = main.get_node("CharacterUI")
	var shop: ShopUI = main.get_node("ShopUI")
	var clear_ui: ClearUI = main.get_node("ClearUI")
	var skills := UiWindow.find("skills")
	var bag := UiWindow.find("inventory")
	var charac := UiWindow.find("character")
	var shop_w := UiWindow.find("shop")
	var results := UiWindow.find("results")

	# --- 五个窗口都挂上了(大地图不挂); 把手 = 标题那一行: 接鼠标、贴着窗口的上沿、停上去是移动的光标
	_check(skills != null and bag != null and charac != null and shop_w != null and results != null and UiWindow.windows().size() == 5
		and skills.base_layer == 1 and charac.base_layer == 1 and results.base_layer == 1 and bag.base_layer == 2 and shop_w.base_layer == 3 and UiWindow.top() == null and UiWindow.pinned() == null,
		"WINDOWS: the skill, character, inventory, shop and results windows are draggable windows (the world map is not); nothing is raised or pinned at first")
	shop.open("general_store")
	clear_ui.show_results(RunLog.new(_test_dungeon_def(), null, 1))
	await _press("toggle_skills")
	await _press("toggle_character")
	await _press("toggle_inventory")
	await _step(4)
	var handles_ok := true
	for w in UiWindow.windows():
		var win: Rect2 = w.panel.get_global_rect()
		var r: Rect2 = w.handle.get_global_rect()
		handles_ok = handles_ok and w.ui == w.panel.get_parent() and w.panel.is_ancestor_of(w.handle) and w.handle.mouse_filter == Control.MOUSE_FILTER_STOP \
			and is_equal_approx(r.position.y, win.position.y + UiKit.PANEL_TOP) and r.end.y <= win.position.y + 42.0 and r.position.x >= win.position.x and r.end.x <= win.end.x \
			and w.handle.mouse_default_cursor_shape == Control.CURSOR_MOVE and w.is_home()
	_check(handles_ok, "WINDOWS: each window's title row takes the mouse at the top of the window (the node that drags it hangs off that row) and shows a move cursor")
	# 按在标题上: 窗口开始跟着鼠标, 同时被提到最前面(上一个被提的回到自己的图层)
	await _mouse_move(_grab_point("skills"))
	await _mouse_down(_grab_point("skills"))
	var raised_on_press: bool = skills.dragging() and skills_ui.layer == UiWindow.TOP_LAYER and items.layer == bag.base_layer and ch.layer == charac.base_layer and UiWindow.top() == skills
	await _mouse_up(_grab_point("skills"))
	_check(raised_on_press and not skills.dragging() and skills.is_home(), "WINDOWS: pressing a title starts a drag and raises that window to the front - the window raised before goes back to its own layer")
	shop.closed_by_game()
	clear_ui.hide_results()
	await _press("toggle_character")
	await _press("toggle_inventory")
	await _step(3)

	# --- 默认摆法: 技能窗口的顶在 277(树的视口固定 4 行), 城镇里在说明面板(到 236)的下面——每一行说明都看得见
	var help_full: Rect2 = hud._help.get_parent().get_global_rect()
	var home := _win_rect("skills")
	_check(home.position.is_equal_approx(Vector2(16.0, 277.0)) and is_equal_approx(home.end.y, 720.0 - UiKit.WINDOW_BOTTOM) and is_equal_approx(home.size.x, 348.0)
		and skills.corner() == Vector2i(0, 1) and help_full.end.y < home.position.y and _help_visible(hud) == _help_texts(hud) and is_equal_approx(help_full.end.y, 236.0),
		"WINDOWS: by default the skill window sits at the left above the bottom row, its top at 277, clear of the town's help panel - every help line is on show  [window %s, help %s]"
			% [str(home), str(help_full)])
	await _press("toggle_character")
	await _step(4)
	_check(_win_rect("character").position.is_equal_approx(Vector2(372.0, 136.0)) and is_equal_approx(_win_rect("character").end.x, 620.0) and charac.corner() == Vector2i(0, 1)
		and not _win_rect("character").intersects(home), "WINDOWS: ...the character window between it and the inventory window, top at 136  [%s]" % str(_win_rect("character")))
	await _press("toggle_character")
	await _press("toggle_inventory")
	await _step(4)
	_check(_win_rect("inventory").position.is_equal_approx(Vector2(622.0, 294.0)) and bag.corner() == Vector2i(1, 1) and not _win_rect("inventory").intersects(home)
		and _win_rect("inventory").position.x - _win_rect("character").end.x > 0.0, "WINDOWS: ...and the inventory window at the bottom right, top at 294 - the three fit in a row without covering each other  [%s]" % str(_win_rect("inventory")))
	await _press("toggle_inventory")
	await _step(2)

	# --- 只是点了一下标题(按下就松开): 窗口不动、不记
	await _mouse_click(_grab_point("skills"))
	_check(skills.is_home() and _win_rect("skills") == home and UiWindow.saved_of("skills").is_empty() and not skills.dragging(), "WINDOWS: clicking a title without moving the mouse leaves the window where it is and remembers nothing")
	# 手只抖了 2 像素(不到 UiWindow.DRAG_MIN)就松开: 也算没拖——窗口不动、不贴角、不记
	var g0: Vector2 = _grab_point("skills")
	await _mouse_move(g0)
	await _mouse_down(g0)
	await _mouse_move(g0 + Vector2(2.0, 1.0))
	await _step(1)
	var still: bool = skills.dragging() and _win_rect("skills") == home   # 按着 = 在拖(哪怕没挪), 窗口还没动
	await _mouse_up(g0 + Vector2(2.0, 1.0))
	await _step(2)
	_check(still and _win_rect("skills") == home and skills.is_home() and UiWindow.saved_of("skills").is_empty(), "WINDOWS: a press that only trembles by a couple of pixels is not a drag either - nothing moves, nothing is anchored or remembered")
	# 标题中间(两段文字中间的弹簧那儿)也归标题这一行: 按下照样是在拖
	var mid: Vector2 = skills.handle.get_global_rect().get_center()
	await _mouse_move(mid)
	await _mouse_down(mid)
	var mid_ok: bool = skills.dragging() and skills_ui.layer == UiWindow.TOP_LAYER
	await _mouse_up(mid)
	_check(mid_ok and skills.is_home(), "WINDOWS: the whole title row is the handle - the gap between its texts takes the press too")

	# --- 拖: 抓着标题挪 (100, -60), 整扇窗口跟着走
	var g: Vector2 = _grab_point("skills")
	await _mouse_move(g)
	await _mouse_down(g)
	await _mouse_move(g + Vector2(100.0, -60.0))
	await _step(1)
	var during := _win_rect("skills")
	_check(skills.dragging() and during.position.is_equal_approx(home.position + Vector2(100.0, -60.0)) and during.size == home.size, "WINDOWS: dragging the title moves the whole window with the mouse  [%s]" % str(during))
	await _mouse_up(g + Vector2(100.0, -60.0))
	await _step(3)
	var moved := _win_rect("skills")
	_check(not skills.dragging() and moved == during and not skills.is_home() and skills.corner() == Vector2i(0, 1) and is_equal_approx(skills_ui._window.anchor_left, 0.0)
		and is_equal_approx(skills_ui._window.anchor_top, 1.0) and skills_ui._window.grow_horizontal == Control.GROW_DIRECTION_END and skills_ui._window.grow_vertical == Control.GROW_DIRECTION_BEGIN,
		"WINDOWS: on release the window anchors itself to the nearest corner of the screen (bottom-left here: its centre is still in the lower half), so that later it grows away from that corner")
	var saved := UiWindow.saved_of("skills")
	_check(saved.size() == 8 and saved[0] == 0.0 and saved[1] == 1.0 and saved[2] == 0.0 and saved[3] == 1.0 and UiWindow.rect_of(saved, Vector2(1280.0, 720.0)).is_equal_approx(moved),
		"WINDOWS: where it was left is written to the settings file - anchors and offsets that add up to the same rectangle  [%s]" % str(saved))
	# 让位: 拖过来的窗口压住了说明面板的最后一行, 那一行收起来, 别的都在
	_check(_help_visible(hud).size() == _help_texts(hud).size() - 1 and not _help_visible(hud).has("1 2 3 4 5 6  quick items      Q E F G H C  cast skills      F1  debug draw      F2  language")
		and _rows_uncovered(hud._help) and hud._help.get_parent().get_global_rect().end.y <= moved.position.y,
		"WINDOWS: a window dragged onto the help panel hides the lines it covers; the other lines stay and the panel shrinks clear of the window")
	await _press("toggle_skills")
	await _step(3)
	_check(not skills_ui.is_open() and _help_visible(hud) == _help_texts(hud) and hud._help.get_parent().get_global_rect().is_equal_approx(help_full), "WINDOWS: closing the window brings every help line back")
	await _press("toggle_skills")
	await _step(3)
	_check(skills_ui.is_open() and _win_rect("skills").position.is_equal_approx(moved.position), "WINDOWS: reopening it finds it where it was dragged to")

	# --- 右键点标题: 回默认的地方, 记着的抹掉
	await _mouse_click(_grab_point("skills"), MOUSE_BUTTON_RIGHT)
	await _step(3)
	_check(skills.is_home() and _win_rect("skills").position.is_equal_approx(home.position) and skills.corner() == Vector2i(0, 1) and UiWindow.saved_of("skills").is_empty()
		and _help_visible(hud) == _help_texts(hud), "WINDOWS: right-clicking the title puts the window back to its default place and drops what was remembered")
	# 拖过之后再只是点一下标题(不挪): 不重新贴角、不记
	await _mouse_click(_grab_point("skills"))
	_check(skills.is_home() and _win_rect("skills").position.is_equal_approx(home.position) and UiWindow.saved_of("skills").is_empty() and skills.corner() == Vector2i(0, 1),
		"WINDOWS: after a drag a plain click on the title anchors nothing and remembers nothing")

	# --- 拖出屏幕: 整扇窗口留在屏幕里
	await _press("toggle_inventory")
	await _step(4)
	var inv_home := _win_rect("inventory")
	await _mouse_move(_grab_point("inventory"))
	await _mouse_down(_grab_point("inventory"))
	await _mouse_move(_grab_point("inventory") + Vector2(-1300.0, -800.0))
	await _step(1)
	var clamped: bool = _win_rect("inventory").position.is_equal_approx(Vector2.ZERO) and _win_rect("inventory").size == inv_home.size
	await _mouse_up(_grab_point("inventory") + Vector2(-1300.0, -800.0))
	await _step(2)
	_check(clamped and _win_rect("inventory").position.is_equal_approx(Vector2.ZERO) and bag.corner() == Vector2i.ZERO and not bag.dragging() and UiWindow.saved_of("inventory").size() == 8,
		"WINDOWS: a window cannot be dragged off the screen - it stops with its top-left at the screen's corner and stays there  [%s]" % str(_win_rect("inventory")))
	await _mouse_click(_grab_point("inventory"), MOUSE_BUTTON_RIGHT)
	await _step(2)
	_check(bag.is_home() and _win_rect("inventory").position.is_equal_approx(inv_home.position) and UiWindow.saved_of("inventory").is_empty(), "WINDOWS: right-click puts the inventory window back to the bottom-right corner")

	# --- 提到最前: 两个窗口叠着的时候, 鼠标按在哪个上哪个就到前面, 这一下也落在它身上。
	#     把技能窗口的标题拖到物品栏窗口自己的标题上: 两个把手叠在同一点, 右键点它是谁的就看谁在上面(右键点标题 = 回默认, 看得出是谁收到的)
	var under: Vector2 = _grab_point("inventory")
	await _drag_window("skills", under - _grab_point("skills"))
	await _step(2)
	var skill_rect := _win_rect("skills")
	_check(skill_rect.intersects(_win_rect("inventory")) and skills_ui.layer == UiWindow.TOP_LAYER and items.layer == bag.base_layer and _grab_point("skills").is_equal_approx(under)
		and _grab_point("inventory").is_equal_approx(under) and skills.corner() == Vector2i(1, 1) and is_equal_approx(skills_ui._window.anchor_left, 1.0)
		and is_equal_approx(skills_ui._window.anchor_right, 1.0) and is_equal_approx(skills_ui._window.anchor_top, 1.0) and is_equal_approx(skills_ui._window.anchor_bottom, 1.0),
		"WINDOWS: a window can be dragged onto another one - the one last touched is on top; released in the lower-right quarter of the screen it anchors to that corner  [skills %s, inventory %s]" % [str(skill_rect), str(_win_rect("inventory"))])
	await _mouse_click(under, MOUSE_BUTTON_RIGHT)
	_check(skills.is_home() and items.hand() == null, "WINDOWS: with the skill window on top, a click where the two overlap goes to the skill window (a right-click on its title sends it home)")
	await _drag_window("skills", under - _grab_point("skills"))
	await _step(2)
	await _mouse_down(inv_home.position + Vector2(600.0, 300.0))   # 物品栏窗口右下角: 没被技能窗口盖住的地方
	await _mouse_up(inv_home.position + Vector2(600.0, 300.0))
	var inv_on_top: bool = items.layer == UiWindow.TOP_LAYER and skills_ui.layer == skills.base_layer and UiWindow.top() == bag
	await _mouse_click(under, MOUSE_BUTTON_RIGHT)
	_check(inv_on_top and not skills.is_home() and bag.is_home() and UiWindow.saved_of("skills").size() == 8 and not UiWindow.saved_of("inventory").is_empty() == false,
		"WINDOWS: pressing the covered window's visible part brings it to the front - now a click where they overlap goes to the inventory (its own title: it is already home), not to the skill window's title underneath")
	skills.go_home()
	await _step(2)
	# 两个窗口在同一个图层里叠着(技能 / 人物属性界面的图层都是 1; 先开一下物品栏把"最前"让给它, 再关掉):
	# 按在技能窗口和人物属性窗口重叠的地方, 画在上面、真正收到这一下的是场景树里排在后面的技能界面——提上去的也得是它
	var was_open: bool = items.is_open()
	if was_open:   # 上一段开着物品栏: 先关掉, 下面的步骤按"关着"算
		await _press("toggle_inventory")
		await _step(2)
	await _press("toggle_character")
	await _step(3)
	await _drag_window("skills", Vector2(300.0, -100.0))
	await _press("toggle_inventory")
	await _step(3)
	var both_base: bool = skills_ui.layer == skills.base_layer and ch.layer == charac.base_layer and items.layer == UiWindow.TOP_LAYER
	await _press("toggle_inventory")
	await _step(3)
	both_base = both_base and skills_ui.layer == skills.base_layer and ch.layer == charac.base_layer
	await _mouse_move(Vector2(500.0, 480.0))
	await _mouse_down(Vector2(500.0, 480.0))
	var later_raised: bool = UiWindow.top() == skills and skills_ui.layer == UiWindow.TOP_LAYER and ch.layer == charac.base_layer
	await _mouse_up(Vector2(500.0, 480.0))
	_check(both_base and _win_rect("skills").intersects(_win_rect("character")) and skills.later_than(charac) and later_raised and not skills.dragging(),
		"WINDOWS: two windows on the same layer overlap - a press where they overlap goes to the one drawn on top (later in the scene tree: the skill window) and raises that one  [skills %s, character %s]" % [str(_win_rect("skills")), str(_win_rect("character"))])
	skills.go_home()
	# 窗口都关着的时候按在它们原来在的地方: 什么也不提(图层不变)
	if skills_ui.is_open():
		await _press("toggle_skills")
	if ch.is_open():
		await _press("toggle_character")
	await _step(3)
	var none_open: bool = not skills_ui.is_open() and not ch.is_open() and not items.is_open()
	var layers0: Array[int] = [skills_ui.layer, ch.layer]
	await _mouse_move(Vector2(500.0, 300.0))
	await _mouse_down(Vector2(500.0, 300.0))
	await _step(1)
	none_open = none_open and skills_ui.layer == layers0[0] and ch.layer == layers0[1]
	await _mouse_up(Vector2(500.0, 300.0))
	_check(none_open, "WINDOWS: a press where a closed window sits raises nothing - only open windows take a press")
	await _press("toggle_skills")   # 后面几段要用开着的技能窗口 / 物品栏窗口
	if was_open:
		await _press("toggle_inventory")
	await _step(3)

	# --- 手里拿着物品: 物品栏界面钉在最前面(它铺满屏幕、接"点到窗口外面"的那一层得在所有窗口上面), 别的窗口提不上去
	var sword := _ref_of(inv, "iron_sword")
	await _mouse_click(items.slot_view(sword).get_global_rect().get_center())
	_check(items.hand() != null and UiWindow.pinned() == bag and items.layer == UiWindow.TOP_LAYER and UiWindow.top() == bag, "WINDOWS: picking up an item pins the inventory UI on top")
	await _mouse_down(_grab_point("skills"))
	await _step(1)
	await _mouse_up(_grab_point("skills"))
	_check(not skills.dragging() and skills_ui.layer == skills.base_layer and skills.is_home() and items.hand() != null and _ground(player.get_parent()).is_empty(),
		"WINDOWS: while an item is held, pressing another window's title neither raises nor drags it - and the item is not dropped")
	await _mouse_click(Vector2(640.0, 80.0), MOUSE_BUTTON_RIGHT)
	_check(items.hand() == null and UiWindow.pinned() == null, "WINDOWS: putting the item back unpins it")
	await _mouse_down(_grab_point("skills"))
	await _step(1)
	var again: bool = skills.dragging() and skills_ui.layer == UiWindow.TOP_LAYER and UiWindow.pinned() == null
	await _mouse_up(_grab_point("skills"))
	_check(again, "WINDOWS: with nothing in hand the same press raises the skill window and starts a drag again")
	skills.go_home()
	# 丢弃确认框开着的时候也一样(确认框的压暗要盖住所有窗口)
	inv.add(ItemDB.item("swift_boots"))
	var boots := Inventory.Ref.bag("equipment", 1)
	for i in Inventory.TAB_GRID.x * Inventory.TAB_GRID.y:
		var s := inv.stack_at(Inventory.Ref.bag("equipment", i))
		if s != null and s.def.id == "swift_boots":
			boots = Inventory.Ref.bag("equipment", i)
	await _mouse_click(items.slot_view(boots).get_global_rect().get_center())
	await _mouse_click(OUTSIDE)
	var confirm_ok: bool = items.confirm_open() and UiWindow.pinned() == bag and items.layer == UiWindow.TOP_LAYER
	await _mouse_down(_grab_point("skills"))
	await _mouse_up(_grab_point("skills"))
	confirm_ok = confirm_ok and not skills.dragging() and skills_ui.layer == skills.base_layer and items.confirm_open()
	items.cancel_confirm()
	_check(confirm_ok and items.hand() == null and UiWindow.pinned() == null, "WINDOWS: with the drop confirmation open the inventory UI stays pinned on top - other windows cannot be raised over it")
	await _press("toggle_inventory")
	await _step(2)
	# 商店的确认框(卖稀有装备先问一句)开着的时候反过来: 商店界面钉在最前面, 开着的物品栏窗口提不上去——
	# 确认框的 Cancel 正好落在物品栏窗口的格子上, 物品栏要是被提上去, 这一下就落在格子上(把东西拿起来), 确认框关不掉
	inv.add(ItemDB.item("swift_boots"))
	shop.open("general_store")
	await _press("toggle_inventory")
	await _step(4)
	shop._select_tab(1)
	await _step(3)
	var listed := {}
	for i in shop.row_count():
		listed[shop.row(i).def.id] = i
	var bi: int = listed.get("swift_boots", -1)
	while bi >= 0 and not shop._scroll.get_global_rect().encloses(shop.row(bi).get_global_rect()):
		await _mouse_wheel(shop._scroll.get_global_rect().get_center())
	var boots_left: int = inv.count_of("swift_boots")
	await _mouse_click(shop.row(bi).get_global_rect().get_center())
	var shop_pin: bool = bi >= 0 and shop.confirm_open() and UiWindow.pinned() == shop_w and shop.layer == UiWindow.TOP_LAYER and items.layer == bag.base_layer \
		and bag.is_home() and items.hand() == null
	await _mouse_down(_grab_point("inventory"))
	await _step(1)
	await _mouse_up(_grab_point("inventory"))
	shop_pin = shop_pin and not bag.dragging() and items.layer == bag.base_layer and bag.is_home() and shop.confirm_open()
	await _mouse_click(shop.confirm_cancel().get_global_rect().get_center())
	_check(shop_pin and not shop.confirm_open() and items.hand() == null and inv.count_of("swift_boots") == boots_left and shop.is_open() and UiWindow.pinned() == null,
		"WINDOWS: with the shop's confirmation open it is the shop UI that is pinned on top - the inventory window under its buttons cannot be raised, so a click on Cancel cancels and picks up nothing")
	# 商店的窗口也拖得动: 抓着标题挪 (40, -30); 右键回默认的地方
	var shop_home: Rect2 = shop.window().get_global_rect()
	await _drag_window("shop", Vector2(40.0, -30.0))
	await _step(2)
	var shop_moved: Rect2 = shop.window().get_global_rect()
	await _mouse_click(_grab_point("shop"), MOUSE_BUTTON_RIGHT)
	await _step(2)
	_check(shop_moved.position.is_equal_approx(shop_home.position + Vector2(40.0, -30.0)) and shop_moved.size == shop_home.size and shop.window().get_global_rect().is_equal_approx(shop_home)
		and UiWindow.saved_of("shop").is_empty(), "WINDOWS: the shop window drags by its title like the others - a right-click puts it back  [moved %s]" % str(shop_moved))
	shop.closed_by_game()
	await _press("toggle_inventory")
	await _step(2)
	# 人物属性窗口标题的中间(名字和等级之间的弹簧)也归标题这一行
	await _press("toggle_character")
	await _step(4)
	mid = charac.handle.get_global_rect().get_center()
	await _mouse_move(mid)
	await _mouse_down(mid)
	mid_ok = charac.dragging()
	await _mouse_up(mid)
	_check(mid_ok and charac.is_home(), "WINDOWS: ...and the character window's title too")
	await _press("toggle_character")
	await _step(3)

	# --- 让位(默认摆法): 人物属性窗口 480 高、顶在 136, 压进说明面板——被它压到的那几行收起来, 标题和头两行说明还在, 留下的行没有被压着
	await _press("toggle_character")
	await _step(4)
	var vis := _help_visible(hud)
	_check(vis.size() == 4 and vis[0] == "ELMSFORD" and vis[3].begins_with("Command") and _rows_uncovered(hud._help)
		and hud._help.get_parent().get_global_rect().end.y <= _win_rect("character").position.y + UiKit.PANEL_BOTTOM and _help_texts(hud).size() == 8 and _help_texts(hud) == PackedStringArray([
			"ELMSFORD", "TOWN  ·  Market Square", "Move      WASD / ↑←↓→ (x2 = dash)        Jump  Space        Attack  J  (x3 = combo)",
			"Command    tap a direction, then J / Space / Q / E: casts the skill, 20% MP back", "World map     N  ->  pick a region, a dungeon and a difficulty",
			"Travel     street's edge  ->  next district        back-wall gates  ->  that region's map", "I  inventory      K  skills      P  character      X  pick up / shop      Escape  menu",
			"1 2 3 4 5 6  quick items      Q E F G H C  cast skills      F1  debug draw      F2  language"]),
		"WINDOWS: the character window cannot help covering the help panel - the lines it covers are hidden, the title and the first two lines stay on show  [%s]" % str(vis))
	await _press("toggle_character")
	await _step(3)
	_check(hud._help.get_parent().get_global_rect().is_equal_approx(help_full) and _help_visible(hud).size() == 8, "WINDOWS: closing it brings the whole help panel back")
	# 城镇小地图的面板也一样
	var town_panel_full: Rect2 = hud.town_panel().get_global_rect()
	await _press("toggle_inventory")
	await _step(2)
	await _drag_window("inventory", Vector2(16.0, -294.0))
	await _step(3)
	_check(bag.corner() == Vector2i(1, 0) and not hud.town_panel().visible and not hud.town_map().is_visible_in_tree() and not hud._town_title.is_visible_in_tree()
		and _rows_uncovered(hud._town_panel) and not hud._labels["town_place"].is_visible_in_tree() and hud.town_map().map != null,
		"WINDOWS: a window dragged over the whole town map panel hides all of its rows the same way - and with no row left, the panel itself  [panel %s, window %s]" % [str(hud.town_panel().get_global_rect()), str(_win_rect("inventory"))])
	# 小地图藏着的时候鼠标停在它原来在的地方(现在是那个窗口上面): 不算停在街区上, 焦点不变
	var tm: TownMap = hud.town_map()
	var focus0: Place = tm.focus()
	await _mouse_move(tm.global_position + tm.cell_rect(Vector2i(-1, 0)).get_center())
	await _step(2)
	_check(tm.focus() == focus0 and tm.hovered() == null and not hud.town_panel().visible, "WINDOWS: with the town map hidden under a window the mouse over where it was hovers no district - the focus stays")
	await _mouse_click(_grab_point("inventory"), MOUSE_BUTTON_RIGHT)
	await _step(3)
	_check(hud.town_panel().get_global_rect().is_equal_approx(town_panel_full) and hud.town_map().is_visible_in_tree() and hud._town_title.is_visible_in_tree(), "WINDOWS: moving the window away brings the panel back")

	# --- 提示框不压窗口带的最下面: 停在纸娃娃最下面一排的格子上, 提示框翻到鼠标上面
	await _mouse_move(items.slot_view(Inventory.Ref.equip("belt")).get_global_rect().get_center())
	var tip: Rect2 = items._tooltip.get_global_rect()
	_check(items._tooltip.visible and tip.end.y <= 720.0 - UiKit.WINDOW_BOTTOM and tip.end.y <= items._mouse.y - 17.9 and tip.size.y > 60.0,
		"WINDOWS: a tooltip near the bottom of a window flips above the mouse instead of covering the bottom of the window band  [%s]" % str(tip))
	# 右边放不下翻到左边: 把铁剑挪到装备页第一行最右边那一格(离屏幕右边只有几十像素)再停上去
	inv.transfer(Inventory.Ref.bag("equipment", 0), Inventory.Ref.bag("equipment", 5))
	await _step(2)
	await _mouse_move(items.slot_view(Inventory.Ref.bag("equipment", 5)).get_global_rect().get_center())
	await _step(2)
	var tip_r: Rect2 = items._tooltip.get_global_rect()
	_check(items._tooltip.visible and items._tt_name.text == "Iron Sword" and tip_r.end.x <= 1280.0 and tip_r.end.x <= items._mouse.x - 17.9 and tip_r.size.x > 200.0,
		"WINDOWS: a tooltip that would run off the right edge of the screen flips to the left of the mouse  [tooltip %s, mouse %s, name %s]" % [str(tip_r), str(items._mouse), items._tt_name.text])
	inv.transfer(Inventory.Ref.bag("equipment", 5), Inventory.Ref.bag("equipment", 0))
	await _mouse_move(Vector2(640.0, 150.0))

	# --- 地牢里: 技能窗口还压着说明面板的最后一行(273 ~ 293)、物品栏窗口压着状态面板的底下三行——都让位; 横幅在两块面板的下面
	await _drop(main)
	main = await _spawn_main()
	hud = main.get_node("HUD")
	items = main.get_node("ItemUI")
	skills_ui = main.get_node("SkillUI")
	ch = main.get_node("CharacterUI")
	clear_ui = main.get_node("ClearUI")
	skills = UiWindow.find("skills")
	bag = UiWindow.find("inventory")
	charac = UiWindow.find("character")
	results = UiWindow.find("results")
	var status_full: Rect2 = hud.status_panel().get_global_rect()
	help_full = hud._help.get_parent().get_global_rect()
	_check(_help_texts(hud).size() == 11 and is_equal_approx(help_full.end.y, 305.0) and is_equal_approx(status_full.end.y, 332.0), "WINDOWS: in a dungeon the help panel reaches down to 305 and the status panel to 332 (no window open)")
	await _press("toggle_skills")
	await _step(4)
	vis = _help_visible(hud)
	_check(vis.size() == 10 and not vis.has("R  play again (new layout)        B  back to town        F1  debug draw      F2  language") and vis.has("1 2 3 4 5 6  quick items      Q E F G H C  cast skills")
		and _rows_uncovered(hud._help) and skills.is_home(), "WINDOWS: the skill window (top 277) still reaches over the dungeon help panel's last line - that one line hides, the other ten stay on show")
	await _press("toggle_inventory")
	await _step(4)
	_check(hud._rule_label.is_visible_in_tree() == false and not hud._labels["monsters"].is_visible_in_tree() and not hud._labels["points"].is_visible_in_tree()
		and hud._labels["room"].is_visible_in_tree() and hud._labels["kind"].is_visible_in_tree() and hud._labels["explored"].is_visible_in_tree() and hud._minimap.is_visible_in_tree()
		and hud._player_title.is_visible_in_tree() and hud._dungeon_title.is_visible_in_tree() and _rows_uncovered(hud._status),
		"WINDOWS: the inventory window (top 294) covers the bottom of the status panel - the hit rule and the last two rows hide; the minimap and the other rows stay")
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _step(4)
	_check(hud._rule_label.is_visible_in_tree() and hud._labels["points"].is_visible_in_tree() and hud.status_panel().get_global_rect().is_equal_approx(status_full)
		and hud._help.get_parent().get_global_rect().is_equal_approx(help_full), "WINDOWS: with the windows closed both panels are whole again")
	# 结算画面弹出来的时候提到最前面: 开着的物品栏 / 人物属性窗口盖不住它
	await _press("toggle_inventory")
	await _press("toggle_character")
	await _step(3)
	clear_ui.show_results(RunLog.new(_test_dungeon_def(), null, 1))
	_check(clear_ui.is_open() and clear_ui.layer == UiWindow.TOP_LAYER and items.layer == bag.base_layer and ch.layer == charac.base_layer and UiWindow.top() == results
		and _win_rect("results").intersects(_win_rect("inventory")) and _win_rect("results").intersects(_win_rect("character")),
		"WINDOWS: the results window pops up in front of the open inventory and character windows (it overlaps both at its place above the bottom row)")
	# 横幅夹在左上角的说明面板和结算画面之间(结算画面要开着才量得出它摆出来的矩形: 没显示过的时候是收起来的), 画在所有窗口的上面、提示框的下面
	_check(hud._banner.get_global_rect().position.y > help_full.end.y and hud._banner.get_global_rect().end.y <= _win_rect("results").position.y
		and is_equal_approx(hud._banner.get_global_rect().position.y, hud.BANNER_TOP) and is_equal_approx(hud._banner.size.y, hud.BANNER_HEIGHT)
		and (hud._banner.get_parent() as CanvasLayer).layer == hud.BANNER_LAYER
		and hud.BANNER_LAYER > UiWindow.TOP_LAYER and hud.BANNER_LAYER < 10,   # 物品栏界面的提示框在 10, 技能界面的在 11
		"WINDOWS: the banner sits between the top-left help panel and the results window - below the one (it used to rest on the panel's bottom edge), clear of the other - on a layer above every window, under the tooltips  [banner %s, help %s, results %s]"
			% [str(hud._banner.get_global_rect()), str(help_full), str(_win_rect("results"))])
	# 结算画面也拖得动(抓着标题); 右键回默认的地方
	var results_home: Rect2 = _win_rect("results")
	await _drag_window("results", Vector2(-30.0, -20.0))
	await _step(2)
	var results_moved: Rect2 = _win_rect("results")
	await _mouse_click(_grab_point("results"), MOUSE_BUTTON_RIGHT)
	await _step(2)
	_check(results_moved.position.is_equal_approx(results_home.position + Vector2(-30.0, -20.0)) and _win_rect("results").is_equal_approx(results_home)
		and UiWindow.saved_of("results").is_empty(), "WINDOWS: the results window drags by its title too - a right-click puts it back  [moved %s]" % str(results_moved))
	# 截图用的开关: 三块面板整个收起来 / 放回来
	clear_ui.hide_results()
	await _press("toggle_inventory")
	await _press("toggle_character")
	await _step(4)
	hud.set_panels_hidden(true)
	var stashed: bool = not hud._help.get_parent().visible and not hud.status_panel().visible
	hud.set_panels_hidden(false)
	_check(stashed and hud._help.get_parent().visible and hud.status_panel().visible and _help_visible(hud).size() == 11, "WINDOWS: set_panels_hidden takes both top panels away for a shot (the zoomed-out room captures) and brings them back")
	await _drop(main)

# ---------------------------------------------------------------- 技能树的滚动
## 技能窗口里露出来的那一块(视口)固定 5 列 x 4 行: 树比它大就滚(滚轮 / 滚动条), 窗口的高度不跟着树的行数长;
## 滚出视口的格子鼠标够不着(引擎裁掉了输入, _slot_at 也不认); reveal() 把一个技能滚进视口
func _test_skill_tree_scroll() -> void:
	var main := await _spawn()
	var player := _player(main)
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(4)
	var scroll: ScrollContainer = skills_ui._tree_scroll
	var tree: Control = skills_ui._tree
	var win: Rect2 = skills_ui._window.get_global_rect()
	var phantom: SkillSlot = skills_ui.tree_slot("phantom_double")
	var flame: SkillSlot = skills_ui.tree_slot("flame_slash")
	var focus: SkillSlot = skills_ui.tree_slot("focus")
	_check(SkillDB.tree_size() == Vector2i(5, 5) and scroll.get_global_rect().size.is_equal_approx(skills_ui.TREE_VIEW) and tree.size.is_equal_approx(Vector2(304.0, 304.0))
		and scroll.get_v_scroll_bar().visible and not scroll.get_h_scroll_bar().visible,
		"SKILL TREE: the 5 x 5 tree (304 x 304, 16 px between slots) is taller than the window's 320 x 240 viewport - a vertical scrollbar shows, no horizontal one")
	_check(is_equal_approx(win.size.x, 348.0) and win.position.is_equal_approx(Vector2(16.0, 277.0)) and is_equal_approx(win.end.y, 720.0 - UiKit.WINDOW_BOTTOM)
		and is_equal_approx(win.size.y, 339.0), "SKILL TREE: the window stays 348 wide with the scrollbar on show, and 80 px shorter than with all five rows on show  [%s]" % str(win))
	_check(scroll.scroll_vertical == 0 and skills_ui._shown(focus) and not skills_ui._shown(phantom) and phantom.get_global_rect().position.y >= scroll.get_global_rect().end.y
		and skills_ui._slot_at(phantom.get_global_rect().get_center()) == null and skills_ui._slot_at(focus.get_global_rect().get_center()) == focus,
		"SKILL TREE: scrolled to the top, the fifth row is out of the viewport - the mouse cannot hit it; the rows in view can be hit as usual")
	# 滚出视口的格子上真的点不到: 引擎不把鼠标给被裁掉的控件。鼠标停在第 5 行所在的位置(视口外面, 是窗口下面的提示行)不出提示框
	await _mouse_move(phantom.get_global_rect().get_center())
	_check(not skills_ui._tooltip.visible and skills_ui.is_open(), "SKILL TREE: hovering where a scrolled-out slot sits shows no tooltip")
	# 滚轮: 停在格子上面滚(格子自己吃鼠标, 事件冒泡到视口)
	await _mouse_wheel(focus.get_global_rect().get_center())
	_check(scroll.scroll_vertical > 0 and skills_ui._shown(focus), "SKILL TREE: the mouse wheel over the tree scrolls it (%d px)" % scroll.scroll_vertical)
	# 滚到一半、只露出来一截的格子: 露出来的那一截也不接鼠标
	scroll.scroll_vertical = 32
	await _step(2)
	var top_slot: SkillSlot = skills_ui.tree_slot("basic_mastery")
	var strip: Rect2 = top_slot.get_global_rect().intersection(scroll.get_global_rect())
	_check(strip.size.y > 8.0 and strip.size.y < ItemSlot.SIZE and not skills_ui._shown(top_slot) and skills_ui._slot_at(strip.get_center()) == null,
		"SKILL TREE: a slot that is only half scrolled into view does not count as shown either - the strip of it that peeks in takes no clicks  [strip %s]" % str(strip))
	# reveal: 把第 5 行的技能滚进视口(第 5 行比视口放得下的多 64 px); 滚进来之后提示框、+ 都点得到
	skills_ui.reveal("flame_slash")
	await _step(2)
	_check(scroll.scroll_vertical == 64 and skills_ui._shown(flame) and skills_ui._shown(phantom) and not skills_ui._shown(skills_ui.tree_slot("basic_mastery"))
		and skills_ui._slot_at(phantom.get_global_rect().get_center()) == phantom and scroll.get_global_rect().encloses(flame.get_global_rect()),
		"SKILL TREE: reveal() scrolls a skill into the viewport - the fifth row sits 64 px below what the viewport can show; its slots can be hit now")
	await _mouse_move(phantom.get_global_rect().get_center())
	_check(skills_ui._tooltip.visible and skills_ui._tt_name.text == "Phantom Double", "SKILL TREE: hovering a skill scrolled into view shows its tooltip")
	var sp0: int = player.skills.sp_left()
	await _mouse_click(flame.get_global_rect().position + SkillSlot.PLUS.get_center())
	_check(player.skills.rank("flame_slash") == 1 and player.skills.sp_left() == sp0 - SkillDB.skill("flame_slash").sp_cost(1), "SKILL TREE: clicking + on a skill that was scrolled into view learns it")
	# 滚动之后从树里拖到技能栏: 按格子在屏幕上的位置算
	await _mouse_drag(flame.get_global_rect().get_center(), skills_ui.bar_slot(3).get_global_rect().get_center())
	_check(player.skills.slot_skill(3) == "flame_slash", "SKILL TREE: dragging a skill from the scrolled tree onto the bar still works")
	# 已经整个露在视口里的不滚; 关了再开还停在滚到的地方
	skills_ui.reveal("phantom_double")
	await _step(2)
	_check(scroll.scroll_vertical == 64, "SKILL TREE: reveal() leaves the viewport alone when the skill is already in view")
	await _press("toggle_skills")
	await _press("toggle_skills")
	await _step(3)
	_check(skills_ui.is_open() and scroll.scroll_vertical == 64 and skills_ui._window.get_global_rect().size.is_equal_approx(Vector2(348.0, 339.0)), "SKILL TREE: closing and reopening the window keeps the tree where it was scrolled to")
	skills_ui.reveal("basic_mastery")
	await _step(2)
	_check(scroll.scroll_vertical == 0 and skills_ui._shown(focus) and not skills_ui._shown(phantom), "SKILL TREE: reveal() scrolls back up for a skill that is scrolled out above the viewport")
	await _drop(main)

# ---------------------------------------------------------------- 记着的窗口位置: 设置文件
## 拖过之后的位置记在设置文件里: 重开一份场景还在; 写坏的条目当没写; 读进来 / 窗口内容变长之后跑到屏幕外面的那一截挪回来;
## 这个文件里别的段(语言选择)和别的条目不动
func _test_window_settings() -> void:
	# 各种写坏的摆法都不收
	var bad := [null, "left", [0, 1, 0, 1, -348, -104, -16, -104, 0], [0, 1, 0, 1, -348, "x", -16, -104], [0, 1, 0, 1, -348, NAN, -16, -104], [0, 1, 0, 1, -348, INF, -16, -104],
		[0, 1, 0, 1, true, -104, -16, -104], [0.5, 1, 0.5, 1, -320, -252, 320, 0], [0, 1, 1, 1, -348, -104, -16, -104], [1, 1, 1, 1, -642, -322]]
	var bad_ok := true
	for p in bad:
		bad_ok = bad_ok and not UiWindow.valid(p)
	var good := PackedFloat32Array([1, 0, 1, 0, -400, 16, -152, 496])
	_check(bad_ok and UiWindow.valid([0, 1, 0, 1, -348.0, -339.0, -16.0, -104.0]) and UiWindow.valid(good) and UiWindow.rect_of(good, Vector2(1280.0, 720.0)).is_equal_approx(Rect2(880.0, 16.0, 248.0, 480.0)),
		"WINDOW SETTINGS: a remembered placement has to be 8 finite numbers anchored to one corner of the screen - anything else is ignored")
	# 文件里记着: 人物属性窗口贴着右上角; 商店窗口贴着左上角、顶在 450(货单 2 行的时候底边在 665); 结算画面记的地方有一截在屏幕外面;
	# 技能窗口 / 物品栏窗口的条目是写坏的
	var cfg := ConfigFile.new()
	cfg.set_value("locale", "locale", "en")
	cfg.set_value(UiWindow.SECTION, "character", [1, 0, 1, 0, -400, 16, -152, 496])
	cfg.set_value(UiWindow.SECTION, "shop", [0, 0, 0, 0, 16, 450, 476, 665])
	cfg.set_value(UiWindow.SECTION, "results", [0, 0, 0, 0, 1100, 600, 1740, 852])
	cfg.set_value(UiWindow.SECTION, "skills", "nonsense")
	cfg.set_value(UiWindow.SECTION, "inventory", [1, 1, 1, 1, -642, -322])
	cfg.save(UiWindow.save_path)
	var main := await _spawn()
	var inv := _player(main).inventory
	var ch: CanvasLayer = main.get_node("CharacterUI")
	var shop: ShopUI = main.get_node("ShopUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var clear_ui: ClearUI = main.get_node("ClearUI")
	await _press("toggle_character")
	await _press("toggle_skills")
	await _press("toggle_inventory")
	shop.open("general_store")
	clear_ui.show_results(RunLog.new(_test_dungeon_def(), null, 1))
	await _step(6)
	_check(_win_rect("character").is_equal_approx(Rect2(880.0, 16.0, 248.0, 480.0)) and UiWindow.find("character").corner() == Vector2i(1, 0) and not UiWindow.find("character").is_home()
		and ch.is_open(), "WINDOW SETTINGS: a window with a remembered placement opens where it was left - here the character window anchored to the top right  [%s]" % str(_win_rect("character")))
	_check(skills_ui.is_open() and UiWindow.find("skills").is_home() and _win_rect("skills").position.is_equal_approx(Vector2(16.0, 277.0)) and items.is_open()
		and UiWindow.find("inventory").is_home() and _win_rect("inventory").position.is_equal_approx(Vector2(622.0, 294.0)),
		"WINDOW SETTINGS: entries that cannot be used (a string, a list of six numbers) are ignored - those windows open at their default places")
	_check(_win_rect("results").is_equal_approx(Rect2(640.0, 468.0, 640.0, 252.0)) and UiWindow.find("results").corner() == Vector2i.ZERO,
		"WINDOW SETTINGS: a remembered placement that reaches off the screen is pulled back onto it  [%s]" % str(_win_rect("results")))
	clear_ui.hide_results()
	_check(shop.window().get_global_rect().is_equal_approx(Rect2(16.0, 450.0, 460.0, 215.0)) and UiWindow.find("shop").corner() == Vector2i.ZERO and shop.row_count() == 2,
		"WINDOW SETTINGS: the shop window opens where it was remembered, anchored to the top left  [%s]" % str(shop.window().get_global_rect()))
	# 货单变长(换到卖东西的那一页, 行多): 贴着上边往下长, 底边要跑出屏幕——被挪回屏幕里
	var potion := ItemDB.item("potion_hp_small")
	for i in 9:
		inv.add(potion, potion.max_stack)
	shop._select_tab(1)
	await _step(5)
	var r: Rect2 = shop.window().get_global_rect()
	_check(shop.row_count() >= 9 and is_equal_approx(r.size.y, 347.0) and r.position.is_equal_approx(Vector2(16.0, 373.0)) and is_equal_approx(r.end.y, 720.0)
		and UiWindow.find("shop").corner() == Vector2i.ZERO, "WINDOW SETTINGS: anchored to the top, the window grows downward when its list gets longer - and is shifted back so that it stays on the screen  [%s]" % str(r))
	shop.closed_by_game()

	# --- 拖出来的位置写进文件: 挪了技能窗口之后, 语言那一段和别的条目都还在; 重开一份场景, 窗口还在拖到的地方
	await _drag_window("skills", Vector2(184.0, 23.0))
	await _step(3)
	var left := _win_rect("skills")
	var cfg2 := ConfigFile.new()
	cfg2.load(UiWindow.save_path)
	var kept: bool = cfg2.get_value("locale", "locale", "") == "en" and cfg2.get_value(UiWindow.SECTION, "character", []) == [1, 0, 1, 0, -400, 16, -152, 496] \
		and cfg2.get_value(UiWindow.SECTION, "inventory", []) == [1, 1, 1, 1, -642, -322]
	_check(kept and left.position.is_equal_approx(Vector2(200.0, 300.0)) and UiWindow.saved_of("skills").size() == 8, "WINDOW SETTINGS: dragging writes that window's placement to the file and leaves the rest of the file alone")
	I18n.set_locale("zh_CN")
	I18n.set_locale("en")
	_check(UiWindow.saved_of("skills").size() == 8 and UiWindow.saved_of("character").size() == 8, "WINDOW SETTINGS: switching the language (it is remembered in the same file) leaves the window placements alone")
	await _drop(main)
	main = await _spawn()
	skills_ui = main.get_node("SkillUI")
	var hud: CanvasLayer = main.get_node("HUD")
	await _press("toggle_skills")
	await _step(4)
	_check(skills_ui.is_open() and _win_rect("skills").position.is_equal_approx(Vector2(200.0, 300.0)) and UiWindow.find("skills").corner() == Vector2i(0, 1) and not UiWindow.find("skills").is_home()
		and hud._help.get_parent().get_global_rect().end.y < 300.0, "WINDOW SETTINGS: a fresh scene starts with the window where it was dragged to (anchored bottom-left: its centre is in the lower half)")
	await _mouse_click(_grab_point("skills"), MOUSE_BUTTON_RIGHT)
	await _step(3)
	var cfg3 := ConfigFile.new()
	cfg3.load(UiWindow.save_path)
	_check(UiWindow.find("skills").is_home() and _win_rect("skills").position.is_equal_approx(Vector2(16.0, 277.0)) and not cfg3.has_section_key(UiWindow.SECTION, "skills")
		and cfg3.has_section_key(UiWindow.SECTION, "character") and cfg3.get_value("locale", "locale", "") == "en",
		"WINDOW SETTINGS: right-clicking the title drops only that window's entry from the file - the others and the language stay")
	# 人物属性窗口记在 (880, 16), 重开之后还在那儿; 右键点它的标题回默认的地方、抹掉这一条(套过记着的摆法之后, 默认的那一份还在)
	await _press("toggle_character")
	await _step(4)
	var back: bool = _win_rect("character").position.is_equal_approx(Vector2(880.0, 16.0)) and not UiWindow.find("character").is_home()
	await _mouse_click(_grab_point("character"), MOUSE_BUTTON_RIGHT)
	await _step(4)
	var cfg4 := ConfigFile.new()
	cfg4.load(UiWindow.save_path)
	_check(back and _win_rect("character").position.is_equal_approx(Vector2(372.0, 136.0)) and UiWindow.find("character").is_home() and not cfg4.has_section_key(UiWindow.SECTION, "character"),
		"WINDOW SETTINGS: ...the other remembered window is back where it was left too - and right-clicking its title takes it to the default place even then")
	UiWindow.forget("character")
	UiWindow.forget("shop")
	UiWindow.forget("results")
	UiWindow.forget("inventory")
	_check(UiWindow.saved().is_empty(), "WINDOW SETTINGS: forget() clears the entries")
	await _drop(main)

## key 这个窗口在屏幕上的矩形
func _win_rect(key: String) -> Rect2:
	return UiWindow.find(key).panel.get_global_rect()

## 抓着 key 这个窗口的标题时按下的那个点: 标题行靠左的地方(右边可能有按钮)
func _grab_point(key: String) -> Vector2:
	return UiWindow.find(key).handle.get_global_rect().position + Vector2(30.0, 12.0)

## 抓着 key 这个窗口的标题拖动 by 这么远(按下 -> 挪过去 -> 松开)
func _drag_window(key: String, by: Vector2) -> void:
	await _mouse_drag(_grab_point(key), _grab_point(key) + by)

## 说明面板里现在看得见的几行字(被开着的窗口压住的行收起来了, 见 HUD._yield_to_windows)
func _help_visible(hud: CanvasLayer) -> PackedStringArray:
	var texts: PackedStringArray = []
	for label in hud._help.get_children():
		if label is Label and not label.is_queued_for_deletion() and label.is_visible_in_tree():
			texts.append(label.text)
	return texts

## box 里看得见的行都没有被开着的窗口压着(让位的保证: 被压到的行收起来, 留下的整行露在外面; 嵌着的一列也一行一行看)
func _rows_uncovered(box: Node) -> bool:
	var covers := UiWindow.open_rects()
	for child in box.get_children():
		if child is BoxContainer:
			if not _rows_uncovered(child):
				return false
			continue
		var c := child as Control
		if c == null or not c.is_visible_in_tree():
			continue
		for r in covers:
			if c.get_global_rect().intersects(r):
				return false
	return true

# ---------------------------------------------------------------- 商店窗口
## 在店员旁边按 X 开商店(脚边有东西先捡); 不锁人物; 走出范围 / Esc / 开大地图 / 换地点时关; 地牢里没有;
## 买(左键 1 个, Shift + 左键 10 个; 钱不够 / 物品栏满); 卖(整堆, 稀有先确认, 定价 0 的不列); 回购;
## 从物品栏拖进来卖; 停在一行上的提示框; 换语言
func _test_shop_ui() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var inv := player.inventory
	var shop_ui: ShopUI = main.get_node("ShopUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	var hud: CanvasLayer = main.get_node("HUD")
	var requested: Array = []
	var closes := [0]
	game.shop_requested.connect(func(id: String) -> void: requested.append(id))
	game.shop_closed.connect(func() -> void: closes[0] += 1)
	var town := game.place as PlaceMap
	_check(game.shop == null and not shop_ui.is_open() and game.can_open_shop() and player.nearest_npc() == null, "SHOP: in town no shop is open at first")
	# 广场上的卫兵不是店员: 站到它旁边按 X 什么都不发生
	var guard := _npc_of(town.current, "Guard")
	player.global_position = guard.global_position + Vector2(40.0, 30.0)
	await _step(2)
	var near_guard: bool = player.nearest_npc() == null and not guard.highlighted
	await _press("pick_up")
	_check(near_guard and not shop_ui.is_open() and requested.is_empty(), "SHOP: a guard is not a shopkeeper - X next to them does nothing")

	# 南街的商人开杂货铺
	var south := town.place_at(Vector2i(0, 1))
	town.jump_to(south.cell)
	await _step(2)
	var merchant := _npc_of(south, "Merchant")
	player.global_position = merchant.global_position + Vector2(-300.0, 0.0)
	await _step(2)
	var far_ok: bool = player.nearest_npc() == null and not merchant.highlighted
	player.global_position = merchant.global_position + Vector2(Prop.TALK_RANGE.x + 1.0, 0.0)
	await _step(2)
	var edge_ok: bool = player.nearest_npc() == null
	player.global_position = merchant.global_position + Vector2(Prop.TALK_RANGE.x, Prop.TALK_RANGE.y)
	await _step(2)
	_check(merchant.is_keeper() and merchant.shop == "general_store" and far_ok and edge_ok and player.nearest_npc() == merchant and merchant.highlighted,
		"SHOP: the merchant of South Street is a shopkeeper; within arm's reach (exactly on the edge counts) they are marked with the X key badge, further away not")
	# 脚边有东西时 X 先捡东西
	var jelly0: int = inv.count_of("slime_jelly")
	GroundItem.place(south.world, south.arena, player.global_position + Vector2(20.0, 0.0), ItemStack.new(ItemDB.item("slime_jelly")))
	await _press("pick_up")
	_check(inv.count_of("slime_jelly") == jelly0 + 1 and not shop_ui.is_open() and requested.is_empty(), "SHOP: with something to pick up at their feet, X picks it up first and leaves the shop closed")
	await _press("pick_up")
	await _step(2)
	_check(requested == ["general_store"] and game.shop != null and game.shop.id == "general_store" and shop_ui.is_open() and shop_ui.title_text() == "General Store"
		and shop_ui.gold_text() == "150 G" and shop_ui.tab() == ShopUI.Tab.BUY and not player.input_locked,
		"SHOP: X next to the shopkeeper opens their shop: the window names the shop and shows the character's gold; the player is not locked")
	var tabs_ok: bool = shop_ui.tab_button(0).text == "Buy" and shop_ui.tab_button(1).text == "Sell" and shop_ui.tab_button(2).text == "Buy back" and shop_ui.tab_button(0).button_pressed and not shop_ui.tab_button(1).button_pressed
	_check(tabs_ok and shop_ui.row_count() == 2 and shop_ui.row(0).def.id == "potion_hp_small" and shop_ui.row(0).price == 20 and shop_ui.row(0).name_text() == "Small HP Potion"
		and shop_ui.row(0).count_text() == "" and shop_ui.row(0).price_text() == "20 G" and shop_ui.row(1).def.id == "potion_hp_large" and shop_ui.row(1).price == 90
		and shop_ui.hint_text() == "Click: buy 1      Shift + click: buy 10" and shop_ui.status_text() == "",
		"SHOP: three pages - Buy, Sell, Buy back - starting on Buy, which lists the goods with their name and price and says how to buy")
	# 不锁人物: 开着也能走; 走出店员的范围自动关
	var x0: float = player.global_position.x
	Input.action_press("move_left")
	await _step(10)
	Input.action_release("move_left")
	await _step(2)
	var walked: bool = player.global_position.x < x0 - 20.0 and shop_ui.is_open() and game.shop != null
	player.global_position = merchant.global_position + Vector2(Game.SHOP_RANGE.x + 20.0, 0.0)
	await _step(2)
	_check(walked and game.shop == null and not shop_ui.is_open() and closes[0] == 1 and not merchant.highlighted,
		"SHOP: the window stays open while the player walks about, and closes by itself once they leave the shopkeeper's range")
	# 再开; 开着的时候再按 X 不动; Esc 关
	player.global_position = merchant.global_position + Vector2(60.0, 40.0)
	await _step(2)
	await _press("pick_up")
	await _mouse_click(shop_ui.tab_button(1).get_global_rect().get_center())
	await _step(1)
	var on_sell: bool = shop_ui.is_open() and shop_ui.tab() == ShopUI.Tab.SELL
	await _press("pick_up")
	_check(on_sell and shop_ui.tab() == ShopUI.Tab.SELL and requested.size() == 2, "SHOP: pressing X while the shop is open changes nothing (the page stays)")
	await _press("ui_cancel")
	_check(game.shop == null and not shop_ui.is_open() and closes[0] == 2, "SHOP: Esc closes the shop")
	# Esc 一次只关一个窗口: 商店排在物品栏前面
	await _press("pick_up")
	await _press("toggle_inventory")
	var both: bool = shop_ui.is_open() and items.is_open()
	await _press("ui_cancel")
	var shop_first: bool = not shop_ui.is_open() and items.is_open()
	await _press("ui_cancel")
	_check(both and shop_first and not items.is_open(), "SHOP: the inventory can be open at the same time; Esc closes the shop first, the inventory only on the next press")
	# 开大地图 / 锁着输入 / 换地点 / 地牢里
	await _press("pick_up")
	await _press("toggle_world_map")
	await _step(2)
	var map_open: bool = game.world_map_open and game.shop == null and not shop_ui.is_open()
	await _press("toggle_world_map")
	await _step(2)
	_check(map_open and not game.world_map_open and not shop_ui.is_open(), "SHOP: opening the world map closes the shop; closing the map does not bring it back")
	var refused: bool = not game.open_shop("no_such") and game.shop == null
	player.input_locked = true
	refused = refused and not game.open_shop("general_store") and not game.can_open_shop()
	player.input_locked = false
	_check(refused, "SHOP: a shop the config does not know cannot be opened; nor can any while the player's input is locked")
	await _press("pick_up")
	await game.enter_town()
	await _settle(main)
	_check(game.shop == null and not shop_ui.is_open(), "SHOP: changing place closes the shop")
	await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	await _step(2)
	var dungeon_help := _help_texts(hud)
	_check(not game.can_open_shop() and not game.open_shop("general_store") and player.nearest_npc() == null, "SHOP: there are no shops in a dungeon")
	await game.enter_town()
	await _settle(main)

	# --- 买
	town = game.place as PlaceMap
	south = town.place_at(Vector2i(0, 1))
	town.jump_to(south.cell)
	await _step(2)
	merchant = _npc_of(south, "Merchant")
	player.global_position = merchant.global_position + Vector2(60.0, 40.0)
	await _step(2)
	_check(game.open_shop("general_store") and shop_ui.is_open() and shop_ui.tab() == ShopUI.Tab.BUY, "SHOP: opening it again starts on the Buy page")
	var click_row := func(i: int, shift := false) -> void:
		await _mouse_click(shop_ui.row(i).get_global_rect().get_center(), MOUSE_BUTTON_LEFT, shift)
		await _step(1)
	var potions: int = inv.count_of("potion_hp_small")
	await click_row.call(0)
	_check(inv.gold == 130 and inv.count_of("potion_hp_small") == potions + 1 and shop_ui.status_text() == "Bought  -20 G" and shop_ui.gold_text() == "130 G",
		"BUY: clicking a good buys one - the gold goes down, the item goes into the bag, the window shows both")
	await click_row.call(1, true)
	_check(inv.gold == 130 and inv.count_of("potion_hp_large") == 0 and shop_ui.status_text() == "Not enough gold" and not shop_ui.row(1).too_dear and not shop_ui.row(0).too_dear,
		"BUY: ten large potions cost more than the character carries - nothing is sold and the window says the gold is not enough")
	inv.spend_gold(inv.gold - 15)
	await _step(1)
	var dear: bool = shop_ui.row(0).too_dear and shop_ui.row(1).too_dear
	inv.add_gold(4985)
	await _step(1)
	await click_row.call(1, true)
	_check(dear and not shop_ui.row(0).too_dear and inv.gold == 4100 and inv.count_of("potion_hp_large") == 10 and shop_ui.status_text() == "Bought  -900 G",
		"BUY: goods the character cannot afford are marked; Shift + click buys ten at once")
	# 物品栏放不下: 一个都不卖
	var potion := ItemDB.item("potion_hp_small")
	var stack_max := potion.max_stack
	potion.max_stack = 1
	while inv.add(potion, 1) == 0:
		pass   # 把消耗品页的空格都占上(每格 1 个)
	var full: int = inv.count_of("potion_hp_small")
	var gold_before: int = inv.gold
	await click_row.call(0)
	potion.max_stack = stack_max
	_check(inv.gold == gold_before and inv.count_of("potion_hp_small") == full and shop_ui.status_text() == "Inventory full",
		"BUY: with a full bag nothing is sold, not even part of it - the window says the bag is full")
	var loose := 0   # 收拾: 散成一格一个的药水并回一格
	while true:
		var one := _ref_of(inv, "potion_hp_small")
		if one == null:
			break
		loose += inv.stack_at(one).count
		inv.take(one)
	inv.add(potion, loose)
	await _step(1)

	# --- 卖: 物品栏 + 快捷栏里的东西(穿在身上的不列), 整堆的卖价
	await _mouse_click(shop_ui.tab_button(1).get_global_rect().get_center())
	await _step(1)
	var sellable: Array = []
	for tab in inv.bag:
		for s: ItemStack in inv.bag[tab]:
			if s != null and ShopDB.sell_price(s.def) > 0:
				sellable.append(s.def.id)
	for s in inv.quick:
		if s != null and ShopDB.sell_price(s.def) > 0:
			sellable.append(s.def.id)
	var listed: Array = []
	for i in shop_ui.row_count():
		listed.append(shop_ui.row(i).def.id)
	var ji := listed.find("slime_jelly")
	_check(shop_ui.tab() == ShopUI.Tab.SELL and listed == sellable and not listed.has("training_sword") and not listed.has("leather_coat") and ji >= 0
		and shop_ui.row(ji).count == 4 and shop_ui.row(ji).price == 4 and shop_ui.row(ji).count_text() == "x4" and shop_ui.row(ji).price_text() == "4 G"
		and shop_ui.hint_text() == "Click: sell the whole stack      rare or better asks first",
		"SELL: the Sell page lists the bag and the quick bar (worn gear is not), each line a whole stack with what it sells for")
	# 货单比窗口长: 鼠标放在货单上滚滚轮, 露在外面看不见的那一行滚进来
	var list := shop_ui._scroll.get_global_rect()
	var off_view: bool = not list.intersects(shop_ui.row(ji).get_global_rect())
	var notches := 0
	while notches < 12 and not list.encloses(shop_ui.row(ji).get_global_rect()):
		notches += 1
		await _mouse_wheel(list.position + Vector2(list.size.x * 0.5, list.size.y * 0.5))
	_check(off_view and notches > 0 and notches < 12 and list.encloses(shop_ui.row(ji).get_global_rect()) and shop_ui.row(0).get_global_rect().position.y < list.position.y,
		"SHOP: a list longer than the window scrolls with the mouse wheel - the row out of view comes into view")
	await _mouse_move(shop_ui.row(ji).get_global_rect().get_center())
	var tip_ok: bool = items._tooltip.visible and items._tt_name.text == "Slime Jelly" and items._tt_price.text == "Sell price  1 G each  (4 G for all)" \
		and items._tt_hint.text == "Click: sell the whole stack      rare or better asks first"
	await _mouse_move(Vector2(640.0, 80.0))
	_check(tip_ok and not items._tooltip.visible, "SHOP: hovering a line shows the item's tooltip with its price here and how to act; moving off hides it")
	var gold0: int = inv.gold
	await click_row.call(ji)
	_check(inv.gold == gold0 + 4 and inv.count_of("slime_jelly") == 0 and shop_ui.status_text() == "Sold  +4 G" and inv.buyback_of("general_store") == [{"id": "slime_jelly", "count": 4, "total": 4}],
		"SELL: clicking a stack sells all of it for sell price x count, and the shop remembers it")
	# 稀有及以上: 先确认
	listed.clear()
	for i in shop_ui.row_count():
		listed.append(shop_ui.row(i).def.id)
	var bi := listed.find("swift_boots")
	var boots: int = inv.count_of("swift_boots")
	gold0 = inv.gold
	while shop_ui.row(bi).get_global_rect().position.y < shop_ui._scroll.get_global_rect().position.y:
		await _mouse_wheel(shop_ui._scroll.get_global_rect().get_center(), false)   # 滚回顶上
	await click_row.call(bi)
	var asked: bool = shop_ui.confirm_open() and shop_ui.confirm_name_text() == "Swift Boots" \
		and shop_ui.confirm_hint_text() == "You get 130 G for it. You can buy it back at this shop." and inv.count_of("swift_boots") == boots and inv.gold == gold0
	await click_row.call(0)
	var blocked: bool = inv.gold == gold0 and shop_ui.confirm_open()
	await _press("ui_cancel")
	_check(asked and blocked and not shop_ui.confirm_open() and shop_ui.is_open() and inv.count_of("swift_boots") == boots,
		"SELL: something rare or better asks first - nothing moves until confirmed; while it asks the list behind does not react; Esc keeps the item and the shop open")
	await click_row.call(bi)
	await _mouse_click(shop_ui.confirm_cancel().get_global_rect().get_center())
	_check(not shop_ui.confirm_open() and inv.count_of("swift_boots") == boots and inv.gold == gold0, "SELL: Cancel keeps the item")
	await click_row.call(bi)
	await _mouse_click(shop_ui.confirm_yes().get_global_rect().get_center())
	await _step(1)
	_check(not shop_ui.confirm_open() and inv.count_of("swift_boots") == 0 and inv.gold == gold0 + 130 and shop_ui.status_text() == "Sold  +130 G"
		and inv.buyback_of("general_store")[0]["id"] == "swift_boots", "SELL: Sell does it - the item is gone, the gold is in, and it can be bought back")
	# 定价 0 的东西商店不收: 卖的那一页不列它, 物品栏的提示框里写明
	var medal := ItemDB.item("novice_medal")
	var price := medal.price
	medal.price = 0
	shop_ui._refresh()
	var gone := true
	for i in shop_ui.row_count():
		gone = gone and shop_ui.row(i).def.id != "novice_medal"
	await _press("toggle_inventory")
	await _mouse_move(items.slot_view(_ref_of(inv, "novice_medal")).get_global_rect().get_center())
	var noted: bool = items._tt_price.text == "Not bought by shops"
	medal.price = price
	shop_ui._refresh()
	_check(gone and noted, "SELL: something with no price is not listed, and its tooltip in the inventory says shops do not buy it")

	# --- 回购: 最后卖的在前, 按卖价整条买回
	await _press("toggle_inventory")
	await _mouse_click(shop_ui.tab_button(2).get_global_rect().get_center())
	await _step(1)
	_check(shop_ui.tab() == ShopUI.Tab.BUYBACK and shop_ui.row_count() == 2 and shop_ui.row(0).def.id == "swift_boots" and shop_ui.row(0).price == 130 and shop_ui.row(0).price_text() == "130 G"
		and shop_ui.row(1).def.id == "slime_jelly" and shop_ui.row(1).count == 4 and shop_ui.row(1).price_text() == "4 G" and shop_ui.hint_text() == "Click: buy it back",
		"BUY BACK: the Buy back page lists what was sold here, newest first, at the price it sold for")
	gold0 = inv.gold
	await click_row.call(1)
	_check(inv.gold == gold0 - 4 and inv.count_of("slime_jelly") == 4 and shop_ui.row_count() == 1 and shop_ui.row(0).def.id == "swift_boots" and shop_ui.status_text() == "Bought back  -4 G",
		"BUY BACK: clicking a line brings the sold stack back for what it sold")
	inv.spend_gold(inv.gold)
	await _step(1)
	await click_row.call(0)
	_check(inv.gold == 0 and inv.count_of("swift_boots") == 0 and shop_ui.row_count() == 1 and shop_ui.status_text() == "Not enough gold",
		"BUY BACK: without the gold it stays in the list")

	# 换一家: 西巷的铁匠开铁匠铺, 卖的是铁匠的货。离南街的商人远了, 那家商店已经关了
	game.close_shop()
	var west := town.place_at(Vector2i(-1, 0))
	town.jump_to(west.cell)
	await _step(2)
	var smith := _npc_of(west, "Blacksmith")
	player.global_position = smith.global_position + Vector2(70.0, 50.0)
	await _step(2)
	_check(smith.is_keeper() and game.open_shop("forge") and shop_ui.title_text() == "Forge" and shop_ui.row_count() == 7 and shop_ui.row(0).def.id == "training_sword",
		"SHOP: the blacksmith of West Lane keeps the forge, which sells the blacksmith's gear")
	await _step(2)
	_check(shop_ui.is_open() and game.shop != null and game.shop.id == "forge", "SHOP: it stays open next to its own shopkeeper")
	await _mouse_click(shop_ui.tab_button(2).get_global_rect().get_center())
	await _step(1)
	var nothing_sold: bool = shop_ui.empty_text() == "Nothing sold yet" and shop_ui.row_count() == 0
	var held: Array[ItemStack] = []
	for tab in inv.bag:
		for i in inv.bag[tab].size():
			var taken := inv.take(Inventory.Ref.bag(tab, i))
			if taken != null:
				held.append(taken)
	for i in Inventory.QUICK_SIZE:
		var taken := inv.take(Inventory.Ref.quick(i))
		if taken != null:
			held.append(taken)
	await _mouse_click(shop_ui.tab_button(1).get_global_rect().get_center())
	await _step(1)
	var nothing_to_sell: bool = shop_ui.empty_text() == "Nothing to sell" and shop_ui.row_count() == 0
	for s in held:
		inv.add(s.def, s.count)
	await _step(1)
	_check(nothing_sold and nothing_to_sell and shop_ui.row_count() > 0, "SHOP: an empty list says so - nothing sold yet on Buy back, nothing to sell on Sell - and refills when the bag changes")

	# --- 回南街的商人这里: 把物品从物品栏拖到商店窗口上松开 = 卖; 拿着物品点商店窗口不扔也不卖
	game.close_shop()
	town.jump_to(south.cell)
	await _step(2)
	player.global_position = merchant.global_position + Vector2(60.0, 40.0)
	await _step(2)
	game.open_shop("general_store")
	await _step(2)
	await _press("toggle_inventory")
	inv.add_gold(1000)
	gold0 = inv.gold
	var over := shop_ui.window().get_global_rect().position + Vector2(240.0, 60.0)
	var sword := _ref_of(inv, "iron_sword")
	await _mouse_drag(items.slot_view(sword).get_global_rect().get_center(), over)
	await _step(1)
	_check(items.hand() == null and _ref_of(inv, "iron_sword") == null and inv.gold == gold0 + 30 and shop_ui.status_text() == "Sold  +30 G" and shop_ui.is_open() and items.is_open(),
		"SELL: dragging an item from the inventory window onto the shop window sells it")
	# 稀有的拖进来也要先确认(先把刚卖掉的疾行之靴回购回来)
	await _mouse_click(shop_ui.tab_button(2).get_global_rect().get_center())
	await _step(1)
	var newest := 0
	for i in shop_ui.row_count():
		if shop_ui.row(i).def.id == "swift_boots":
			newest = i
	await click_row.call(newest)
	var boots_ref := _ref_of(inv, "swift_boots")
	var boots0: int = inv.count_of("swift_boots")
	gold0 = inv.gold
	await _mouse_drag(items.slot_view(boots_ref).get_global_rect().get_center(), over)
	await _step(1)
	_check(boots0 == 1 and items.hand() == null and shop_ui.confirm_open() and shop_ui.confirm_name_text() == "Swift Boots" and inv.count_of("swift_boots") == 1 and inv.gold == gold0,
		"SELL: dragging something rare onto the shop asks first, like clicking it in the list")
	await _mouse_click(shop_ui.confirm_cancel().get_global_rect().get_center())
	await _mouse_click(items.slot_view(boots_ref).get_global_rect().get_center())
	var lying: int = _ground(player.get_parent()).size()
	await _mouse_click(over)
	var kept: bool = items.hand() != null and _ground(player.get_parent()).size() == lying and inv.count_of("swift_boots") == 1
	await _mouse_click(Vector2(640.0, 80.0), MOUSE_BUTTON_RIGHT)
	_check(kept and items.hand() == null and inv.count_of("swift_boots") == 1 and _ground(player.get_parent()).size() == lying,
		"SELL: holding an item and clicking the shop window neither drops it nor sells it; a right-click elsewhere puts it back")
	await _press("toggle_inventory")
	_check(not items.is_open() and shop_ui.is_open(), "SELL: setup - the inventory window is closed, the shop still open")

	# 停在"买"的一行上: 物品的说明 + 这里的价钱和操作
	await _mouse_click(shop_ui.tab_button(0).get_global_rect().get_center())
	await _step(1)
	await _mouse_move(shop_ui.row(0).get_global_rect().get_center())
	var buy_tip: bool = items._tooltip.visible and items._tt_name.text == "Small HP Potion" and items._tt_price.text == "Price  20 G" and items._tt_hint.text == "Click: buy 1      Shift + click: buy 10" \
		and items._tt_effect.text == "Use: Restores 30% of HP MAX"
	await _mouse_move(Vector2(640.0, 80.0))
	_check(buy_tip and not items._tooltip.visible, "SHOP: hovering a good shows its tooltip - stats and all - with the shop's price and how to buy")
	var town_help := _help_texts(hud)

	# --- 换语言: 开着的商店窗口跟着换
	I18n.set_locale("zh_CN")
	await _step(2)
	var zh: bool = shop_ui.title_text() == "杂货铺" and shop_ui.tab_button(0).text == "购买" and shop_ui.tab_button(1).text == "出售" and shop_ui.tab_button(2).text == "回购" \
		and shop_ui.close_button().text == "关闭" and shop_ui.row(0).name_text() == "小HP药水" and shop_ui.row(0).price_text() == "20 G" and shop_ui.hint_text() == "左键: 买 1 个      Shift + 左键: 买 10 个"
	I18n.set_locale("en")
	await _step(2)
	_check(zh and shop_ui.title_text() == "General Store" and shop_ui.tab_button(2).text == "Buy back" and shop_ui.hint_text() == "Click: buy 1      Shift + click: buy 10",
		"SHOP: the open shop window follows a language switch, and back")
	# 说明面板: 城镇里写着 X 也能开商店; 地牢里还是只写拾取
	await _press("ui_cancel")
	_check(town_help.has("I  inventory      K  skills      P  character      X  pick up / shop      Escape  menu") and dungeon_help.has("I  inventory      K  skills      P  character      X  pick up      Escape  menu")
		and not dungeon_help.has("I  inventory      K  skills      P  character      X  pick up / shop      Escape  menu") and game.shop == null,
		"SHOP: the town's help panel mentions that X opens shops too; in a dungeon the line is still just 'pick up'")
	var world_map: WorldMapUI = main.get_node("WorldMapUI")
	await _press("toggle_world_map")
	await _step(2)
	_check(world_map.is_open() and world_map._rewards_line.text == "Rewards      EXP x1      drops x1      gold x1", "SHOP: the world map's rewards line includes the difficulty's gold multiplier")
	await _press("toggle_world_map")
	await _step(2)
	_check(I18n.current() == "en" and not world_map.is_open() and not shop_ui.is_open(), "SHOP: back to English with everything closed, ready for the i18n tests")
	await _drop(main)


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
		"version": 1, "created": 1700000000, "saved": 1700000100,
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

## 直接往存档文件里写一段文字(把文件弄坏用)
func _write_raw_save(text: String) -> void:
	var f := FileAccess.open(SaveDB.path(), FileAccess.WRITE)
	f.store_string(text)
	f.close()

## arr 的第 from 格起是不是都是空格
func _empty_from(arr: Array, from: int) -> bool:
	for i in range(from, arr.size()):
		if arr[i] != null:
			return false
	return true

## 存档(数据层): 文件的读 / 写 / 删, 校验(好的原样、坏的修到能玩、整份坏了当作没有), 物品栏和技能书的 to_save / apply_save
func _test_save_data() -> void:
	var slots := Inventory.TAB_GRID.x * Inventory.TAB_GRID.y
	# ---- 好的存档: 校验之后原样(短的那几段补齐), 数都是整数, 不报错
	var clean := _clean_save(_sample_save())
	_check(SaveDB.errors.is_empty(), "SAVE FILE: a well-formed save passes the checks without complaints  [%s]" % str(SaveDB.errors))
	var p: Dictionary = clean["player"]
	_check(clean.size() == 5 and int(clean["version"]) == SaveDB.VERSION and int(clean["created"]) == 1700000000 and int(clean["saved"]) == 1700000100,
		"SAVE FILE: the top level is version / created / saved / player / cleared")
	_check(p["level"] == 5 and typeof(p["level"]) == TYPE_INT and p["exp"] == 45 and typeof(p["exp"]) == TYPE_INT,
		"SAVE FILE: level and exp come back as integers (JSON turns every number into a float)")
	var spent: int = _sample_save()["player"]["skills"]["sp"]
	_check(p["skills"]["sp"] == spent and typeof(p["skills"]["sp"]) == TYPE_INT and p["skills"]["ranks"] == {"basic_mastery": 2, "rising_slash": 3},
		"SAVE FILE: SP and the learned ranks")
	_check(p["skills"]["hotbar"] == PackedStringArray(["rising_slash", "war_cry", "", "", "", ""]), "SAVE FILE: a short hotbar is padded with empty slots  [%s]" % str(p["skills"]["hotbar"]))
	var inv: Dictionary = p["inventory"]
	_check(inv["gold"] == 1234 and typeof(inv["gold"]) == TYPE_INT and inv["equipped"] == {"weapon": {"id": "training_sword", "count": 1}, "top": {"id": "leather_coat", "count": 1}},
		"SAVE FILE: gold and the equipped gear")
	_check(inv["bag"]["equipment"].slice(0, 3) == [{"id": "iron_sword", "count": 1}, {"id": "swift_boots", "count": 1}, null] and (inv["bag"]["equipment"] as Array).size() == slots \
		and _empty_from(inv["bag"]["equipment"], 2), "SAVE FILE: a bag page is filled up to the tab's size with empty slots (a count left out is 1)")
	_check(inv["bag"].size() == 3 and inv["bag"]["consumable"][0] == {"id": "potion_hp_small", "count": 5} and (inv["bag"]["consumable"] as Array).size() == slots and _empty_from(inv["bag"]["consumable"], 1) \
		and inv["bag"]["material"][0] == {"id": "slime_jelly", "count": 3} and _empty_from(inv["bag"]["material"], 1), "SAVE FILE: the other bag pages")
	_check(inv["quick"].slice(0, 2) == [{"id": "potion_hp_small", "count": 3}, null] and (inv["quick"] as Array).size() == Inventory.QUICK_SIZE and _empty_from(inv["quick"], 1),
		"SAVE FILE: the quick bar")
	_check(inv["buyback"] == {"general_store": [{"id": "copper_ring", "count": 1, "total": 45}]} and clean["cleared"] == {"forest_trail": 2, "thunder_ruins": 1},
		"SAVE FILE: the buy-back lists and the dungeon clears")

	# ---- 坏了的存档: 每一处都修到能玩, 并且报出来
	var bad := _sample_save()
	var bp: Dictionary = bad["player"]
	bp["level"] = 99                                   # 等级上限 30: 夹回来, 满级经验清零
	bp["exp"] = -5                                     # 负数: 0
	bp["skills"]["sp"] = 10                            # 比学掉的少: 补到够
	bp["skills"]["ranks"]["no_such_skill"] = 1         # 不认识的: 丢掉
	bp["skills"]["ranks"]["rising_slash"] = 99         # 超过最高级: 夹回来
	bp["skills"]["ranks"]["war_cry"] = 2.5             # 不是整数: 丢掉
	bp["skills"]["hotbar"] = ["rising_slash", "rising_slash", "basic_mastery", "force_shockwave", "no_such_skill", 7, "war_cry"]
	var bi: Dictionary = bp["inventory"]
	bi["gold"] = 999999999999
	bi["bag"]["equipment"] = [{"id": "no_such_item"}, {"id": "potion_hp_small"}, {"id": "iron_sword", "count": 5}, {"id": "slime_jelly", "count": 2.5}]
	bi["bag"]["consumable"] = "oops"
	bi["bag"]["no_such_tab"] = [{"id": "iron_sword"}]
	bi["equipped"] = {"weapon": {"id": "leather_coat"}, "ring": {"id": "iron_sword"}, "no_slot": {"id": "iron_sword"}, "top": "junk"}
	bi["quick"] = [{"id": "iron_sword"}, {"id": "potion_hp_small", "count": 0}, {"id": "potion_hp_large", "count": 5000}]
	bi["buyback"] = {"general_store": [{"id": "no_such_item"}, {"id": "copper_ring", "count": 0, "total": -3}], "no_such_shop": [], "forge": "junk"}
	bad["cleared"] = {"forest_trail": 9, "no_such_dungeon": 1, "thunder_ruins": 1.5}
	var fixed := SaveDB.sanitize(bad)
	var fp: Dictionary = fixed["player"]
	_check(not fixed.is_empty() and fp["level"] == CharacterDB.max_level() and fp["exp"] == 0,
		"SAVE FILE: a level above the cap is clamped to it, a max-level character's exp is 0, a negative exp is 0")
	_check(fp["skills"]["ranks"] == {"basic_mastery": 2, "rising_slash": 10} \
		and fp["skills"]["sp"] == SkillDB.sp_spent(SkillDB.skill("basic_mastery"), 2) + SkillDB.sp_spent(SkillDB.skill("rising_slash"), 10),
		"SAVE FILE: unknown skills and non-integer ranks are dropped, a rank above the max is clamped, SP below what was spent is raised")
	_check(fp["skills"]["hotbar"] == PackedStringArray(["rising_slash", "", "", "", "", ""]),
		"SAVE FILE: a hotbar keeps only the first copy of a skill and only active skills; junk slots and extra slots go  [%s]" % str(fp["skills"]["hotbar"]))
	var fi: Dictionary = fp["inventory"]
	_check(fi["gold"] == ShopDB.gold_max() and fi["equipped"] == {}, "SAVE FILE: gold is clamped to the wallet's cap; gear on a wrong slot / an unknown slot / not a stack is dropped")
	_check(fi["bag"]["equipment"].slice(0, 4) == [null, null, {"id": "iron_sword", "count": 1}, null] and _empty_from(fi["bag"]["equipment"], 3),
		"SAVE FILE: unknown items and items on the wrong page become empty slots, counts are clamped to the stack size / set to 1")
	_check((fi["bag"]["consumable"] as Array).size() == slots and _empty_from(fi["bag"]["consumable"], 0) and fi["bag"].size() == 3 and fi["bag"]["material"][0] == {"id": "slime_jelly", "count": 3},
		"SAVE FILE: a page that is not an array is emptied, an unknown page is dropped")
	_check(fi["quick"].slice(0, 3) == [null, {"id": "potion_hp_small", "count": 1}, {"id": "potion_hp_large", "count": 999}] and _empty_from(fi["quick"], 3),
		"SAVE FILE: the quick bar only takes consumables, with sane counts")
	_check(fi["buyback"] == {"general_store": [{"id": "copper_ring", "count": 1, "total": 0}]}, "SAVE FILE: buy-back lists lose unknown shops / items and get sane counts")
	_check(fixed["cleared"] == {"forest_trail": 4}, "SAVE FILE: a clear above the last difficulty is clamped, unknown dungeons and non-integers go")
	_check(SaveDB.errors.size() == 35 and _reports(SaveDB.errors, "技能 'no_such_skill' 不认识了, 丢掉") and _reports(SaveDB.errors, "'potion_hp_small' 不属于这一页") \
		and _reports(SaveDB.errors, "回购列表里的商店 'no_such_shop'") and _reports(SaveDB.errors, "地牢 'no_such_dungeon' 不认识了, 丢掉"),
		"SAVE FILE: every repair is reported  [%d] %s" % [SaveDB.errors.size(), str(SaveDB.errors)])

	# ---- 整份坏了: 版本不认识 / 没写版本 → 当作没有存档
	var newer := _sample_save()
	newer["version"] = 2
	_check(SaveDB.sanitize(newer).is_empty() and SaveDB.errors.size() == 1 and _reports(SaveDB.errors, "只认识 1"), "SAVE FILE: a save written by a newer version is not trusted")
	var no_version := _sample_save()
	no_version.erase("version")
	_check(SaveDB.sanitize(no_version).is_empty() and SaveDB.sanitize({}).is_empty(), "SAVE FILE: a file without a version counts as no save")
	var bare := SaveDB.sanitize({"version": 1.0})
	_check(not bare.is_empty() and bare["player"]["level"] == 1 and bare["player"]["skills"]["ranks"] == {} and bare["player"]["inventory"]["gold"] == 0 and bare["cleared"] == {} \
		and SaveDB.errors.size() == 6, "SAVE FILE: a save with nothing but a version is a bare level 1 character, every missing number reported  [%d] %s" % [SaveDB.errors.size(), str(SaveDB.errors)])

	# ---- 文件: 写(先写临时文件再改名)、读、摘要、删; 目录不存在就建
	_wipe_save()
	_check(not SaveDB.exists() and SaveDB.read().is_empty() and SaveDB.summary().is_empty() and SaveDB.errors.is_empty(), "SAVE FILE: with no file there is no save and nothing to report")
	_check(SaveDB.write(_sample_save()) and SaveDB.exists() and not FileAccess.file_exists(SaveDB.path() + ".tmp"), "SAVE FILE: writing leaves the finished file and no temporary one behind")
	var writes := SaveDB.writes
	SaveDB.write(_sample_save())
	_check(SaveDB.writes == writes + 1 and int(SaveDB.read()["player"]["level"]) == 5 and SaveDB.errors.is_empty(), "SAVE FILE: what was written reads back")
	var sum: Dictionary = SaveDB.summary()
	_check(sum == {"level": 5, "exp": 45, "next": CharacterDB.exp_to_next(5), "cleared": 2, "saved": 1700000100}, "SAVE FILE: the summary the character select shows  [%s]" % str(sum))
	var top := _sample_save()
	top["player"]["level"] = CharacterDB.max_level()
	SaveDB.write(top)
	_check(int(SaveDB.summary()["next"]) == 0, "SAVE FILE: a max-level character needs no exp")
	_write_raw_save("{ this is not json")
	_check(SaveDB.read().is_empty() and SaveDB.summary().is_empty() and SaveDB.errors.size() == 1, "SAVE FILE: a file that is not JSON counts as no save and is reported")
	_write_raw_save("[1, 2, 3]")
	_check(SaveDB.read().is_empty() and _reports(SaveDB.errors, "不是一个 JSON 对象"), "SAVE FILE: so does a file that is not an object")
	SaveDB.erase()
	_check(not SaveDB.exists(), "SAVE FILE: erase removes the file")
	var keep := SaveDB.dir
	SaveDB.dir = "user://tests_save/deeper/nested"
	_check(SaveDB.write(_sample_save()) and SaveDB.exists() and int(SaveDB.read()["player"]["level"]) == 5, "SAVE FILE: the folder is created on the way")
	SaveDB.erase()
	DirAccess.remove_absolute("user://tests_save/deeper/nested")
	DirAccess.remove_absolute("user://tests_save/deeper")
	SaveDB.dir = keep

	# ---- 物品栏 / 技能书: 自己存的自己读得回来(先塞满别的东西再套: 原来的不能留)
	var source := Inventory.new()
	source.add(ItemDB.item("iron_sword"))
	source.add(ItemDB.item("potion_hp_small"), 5)
	source.add(ItemDB.item("slime_jelly"), 3)
	source.equip_from(_ref_of(source, "iron_sword"))
	source.quick[0] = ItemStack.new(ItemDB.item("potion_hp_small"), 3)
	source.gold = 777
	source.buyback["general_store"] = [{"id": "copper_ring", "count": 1, "total": 45}]
	var raw := _sample_save()
	raw["player"]["inventory"] = source.to_save()
	var back := Inventory.new()
	back.apply_starter(ItemDB.starter())
	back.apply_save(_clean_save(raw)["player"]["inventory"])
	_check(SaveDB.errors.is_empty() and back.to_save() == source.to_save() and back.count_of("potion_hp_small") == 8 and back.count_of("training_sword") == 0 \
		and str(back.equipped["weapon"].def.id) == "iron_sword" and back.gold == 777 and back.stack_at(Inventory.Ref.quick(0)).count == 3,
		"INVENTORY SAVE: what to_save writes apply_save restores, replacing whatever was there before (bag pages, equipment, quick bar, gold, buy-back)")
	var book := SkillBook.new()
	book.sp_total = 400
	book.ranks = {"basic_mastery": 2, "rising_slash": 3}
	book.set_slot(0, "rising_slash")
	book.set_slot(1, "war_cry")
	var other := SkillBook.new()
	other.learn("basic_mastery", 1)
	var fired := [0]
	other.changed.connect(func() -> void: fired[0] += 1)
	raw = _sample_save()
	raw["player"]["skills"] = book.to_save()
	other.apply_save(_clean_save(raw)["player"]["skills"])
	_check(SaveDB.errors.is_empty() and fired[0] == 0 and other.to_save() == book.to_save() and other.rank("rising_slash") == 3 and other.slot_skill(1) == "war_cry" \
		and other.sp_left() == book.sp_left(), "SKILL BOOK SAVE: SP, ranks and the hotbar round-trip; applying a save emits no signal (nothing floats up at startup)")

## 存档(游戏里): 没有存档就新建人物并存一份; 改了什么自动存、没改不存; 关窗口之前兜底; 关了再开进度都在; 坏档新建人物
func _test_save_game() -> void:
	# ---- 新开一局: 没有存档 → 新建人物, 立刻存一份(1 级、开局礼包)
	_wipe_save()
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var starter := ItemDB.starter()
	_check(SaveDB.exists() and not game._save_dirty, "SAVE: starting with no save file creates a new character and writes it at once")
	var data := SaveDB.read()
	_check(SaveDB.errors.is_empty() and int(data["player"]["level"]) == 1 and int(data["player"]["exp"]) == 0 and data["cleared"] == {} and int(data["created"]) > 0 \
		and int(data["saved"]) >= int(data["created"]), "SAVE: the new character's file holds a level 1 character with no clears  [%s]" % str(data))
	_check(int(data["player"]["skills"]["sp"]) == SkillDB.start_sp() and int(data["player"]["inventory"]["gold"]) == int(starter["gold"]) \
		and str(data["player"]["inventory"]["equipped"]["weapon"]["id"]) == "training_sword" and int(data["player"]["inventory"]["quick"][0]["count"]) == 3,
		"SAVE: the starter kit is in it (SP, gold, worn gear, quick bar)")

	# ---- 没改东西不写盘
	await _step(3)
	var writes := SaveDB.writes
	await _step(60)
	_check(SaveDB.writes == writes and not game._save_dirty, "SAVE: while nothing changes nothing is written")

	# ---- 得了经验: 这一帧的末尾写一次
	player.gain_exp(10)
	_check(game._save_dirty and int(SaveDB.read()["player"]["exp"]) == 0, "SAVE: gaining exp marks the save dirty; the file is still the old one until the end of the frame")
	await _step(1)
	_check(SaveDB.writes == writes + 1 and not game._save_dirty and int(SaveDB.read()["player"]["exp"]) == 10, "SAVE: the change is written at the end of the frame")

	# ---- 升级 + 学技能 + 技能栏 + 换装备 + 捡钱: 连着改, 一帧只写一次
	writes = SaveDB.writes
	player.gain_exp(CharacterDB.exp_to_next(1) - 10)
	player.skills.learn("basic_mastery", player.level)
	player.skills.set_slot(0, "rising_slash")
	player.inventory.equip_from(_ref_of(player.inventory, "iron_sword"))
	player.inventory.add_gold(100)
	await _step(1)
	data = SaveDB.read()
	_check(SaveDB.writes == writes + 1 and int(data["player"]["level"]) == 2 and int(data["player"]["skills"]["ranks"]["basic_mastery"]) == 1 \
		and str(data["player"]["skills"]["hotbar"][0]) == "rising_slash" and str(data["player"]["inventory"]["equipped"]["weapon"]["id"]) == "iron_sword" \
		and int(data["player"]["inventory"]["gold"]) == int(starter["gold"]) + 100,
		"SAVE: several changes in one frame are written once, all of them  [%d writes]" % (SaveDB.writes - writes))
	_check(JSON.stringify(data["player"]) == JSON.stringify(player.to_save()),
		"SAVE: the file is exactly the character (level, exp, SP, ranks, hotbar, bag pages, equipment, quick bar, gold, buy-back)")

	# ---- 卖给商店: 回购列表进存档
	writes = SaveDB.writes
	_check(player.inventory.sell("general_store", _ref_of(player.inventory, "slime_jelly")) == Inventory.Trade.OK, "SAVE: selling the jelly to the general store works")
	await _step(1)
	data = SaveDB.read()
	_check(SaveDB.writes == writes + 1 and int(data["player"]["inventory"]["buyback"]["general_store"][0]["count"]) == 3, "SAVE: what was sold to a shop is in the file's buy-back list")

	# ---- 通关: 通关记录进存档, 下一档难度解锁
	var trail := WorldDB.dungeon("forest_trail")
	await game.enter_dungeon(trail, DungeonLayout.from_cells(SINGLE, START, START), WorldDB.difficulty(0))
	await _step(2)
	_pacify(main)
	_kill_all(main)
	await _step(2)
	data = SaveDB.read()
	_check(int(data["cleared"].get("forest_trail", 0)) == 1 and game.is_unlocked(trail, WorldDB.difficulty(1)) and not game.is_unlocked(trail, WorldDB.difficulty(2)),
		"SAVE: clearing the boss room on Normal records the clear, which unlocks the next difficulty")

	# ---- 关窗口: 还有没写的先写
	player.gain_exp(1)
	game.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	data = SaveDB.read()
	_check(not game._save_dirty and int(data["player"]["exp"]) == player.exp and int(data["player"]["level"]) == player.level,
		"SAVE: a close request flushes what was not written yet")

	# ---- 关了游戏再开: 人物和通关记录都是存档里的; 站在城镇里, HP / MP 回满(位置和 HP / MP 不存)
	player.hp = 3
	player.mp = 1.0
	var file := SaveDB.read()
	var lv := player.level
	var gained := player.exp
	await _drop(main)
	writes = SaveDB.writes
	var again := await _spawn_saved()
	var loaded := _player(again)
	_check(SaveDB.errors.is_empty() and SaveDB.writes == writes and loaded.level == lv and loaded.exp == gained and JSON.stringify(loaded.to_save()) == JSON.stringify(file["player"]),
		"SAVE: on the next start the character is exactly what the file holds (level, exp, skills, hotbar, bag, equipment, quick bar, gold, buy-back), and loading is not a change")
	_check(loaded.hp == loaded.max_hp and int(loaded.mp) == loaded.max_mp and _game(again).place is PlaceMap and not loaded.is_dead(),
		"SAVE: the loaded character stands in town with full HP / MP (the place, HP and MP are not saved)")
	_check(_game(again).cleared == file["cleared"] and _game(again).is_unlocked(trail, WorldDB.difficulty(1)), "SAVE: the dungeon clears come back, so do the unlocked difficulties")
	var s := loaded.inventory.stat_totals()
	var expect := CharacterDB.scaled(CharacterDB.base_stat("attack", loaded.level) + int(s.get("atk", 0)), CharacterDB.base_stat("str", loaded.level) + int(s.get("str", 0)), "attack")
	_check(loaded.attack_power == expect and expect > CharacterDB.base_stat("attack", loaded.level) and loaded.inventory.level == loaded.level \
		and loaded.skills.rank("basic_mastery") == 1 and loaded.skills.slot_skill(0) == "rising_slash" and loaded.skills.sp_left() >= 0,
		"SAVE: the attributes were refreshed from the loaded gear and skills (the iron sword's attack is in there)")
	# 读了档的人物再存: 还是那一份
	loaded.gain_exp(1)
	await _step(1)
	_check(int(SaveDB.read()["player"]["exp"]) == loaded.exp and int(SaveDB.read()["player"]["level"]) == loaded.level, "SAVE: the loaded character keeps saving as it plays")

	# ---- 存档整份坏了: 当作没有 → 新建人物, 第一份新的把坏的换掉
	await _drop(again)
	_write_raw_save("{ this is not json")
	var fresh := await _spawn_saved()
	_check(SaveDB.errors.size() == 1 and _player(fresh).level == 1 and _player(fresh).exp == 0 and _player(fresh).skills.rank("basic_mastery") == 0 \
		and _game(fresh).cleared.is_empty() and _player(fresh).inventory.count_of("iron_sword") == 1, "SAVE: a file that is not JSON counts as no save: a new character starts")
	data = SaveDB.read()
	_check(SaveDB.errors.is_empty() and int(data["player"]["level"]) == 1 and str(data["player"]["inventory"]["equipped"]["weapon"]["id"]) == "training_sword",
		"SAVE: the new character's file replaces the broken one")
	await _drop(fresh)
	var newer := _sample_save()
	newer["version"] = 99
	_write_raw_save(JSON.stringify(newer))
	fresh = await _spawn_saved()
	_check(SaveDB.errors.size() == 1 and _player(fresh).level == 1 and not _game(fresh).is_unlocked(trail, WorldDB.difficulty(1)), "SAVE: a save of an unknown version counts as no save too")

	# ---- 存档坏了几处: 能读的读, 坏的丢掉; 再存回去就是干净的
	await _drop(fresh)
	var part := _sample_save()
	part["player"]["inventory"]["bag"]["equipment"] = [{"id": "no_such_item"}, {"id": "swift_boots"}]
	part["player"]["skills"]["ranks"]["no_such_skill"] = 1
	_write_raw_save(JSON.stringify(part))
	var part_main := await _spawn_saved()
	var pp := _player(part_main)
	_check(SaveDB.errors.size() == 2 and pp.level == 5 and pp.inventory.count_of("swift_boots") == 1 and pp.inventory.count_of("no_such_item") == 0 \
		and pp.skills.rank("basic_mastery") == 2 and pp.skills.rank("no_such_skill") == 0 and _game(part_main).cleared_rank("forest_trail") == 2 \
		and _game(part_main).is_unlocked(trail, WorldDB.difficulty(2)),
		"SAVE: a file with a few broken spots loads the rest; the unknown item and skill are gone  [%s]" % str(SaveDB.errors))
	pp.gain_exp(1)
	await _step(1)
	data = SaveDB.read()
	_check(SaveDB.errors.is_empty() and int(data["player"]["exp"]) == 46, "SAVE: once the loaded character saves, the file is clean")
	await _drop(part_main)
	_wipe_save()

## 生成选人界面(不真的进游戏: launches 关着, 只收 play_requested); 鼠标挪开, 别停在按钮上
func _spawn_title() -> TitleScreen:
	var title: TitleScreen = load("res://scenes/title.tscn").instantiate()
	title.launches = false
	get_tree().root.add_child(title)
	await get_tree().process_frame
	await _mouse_move(Vector2(30.0, 700.0))
	return title

## 选人界面: 没有角色 / 有角色两种样子, 键盘和鼠标, 删除角色的确认框, 换语言
func _test_title_screen() -> void:
	_check(str(ProjectSettings.get_setting("application/run/main_scene", "")) == "res://scenes/title.tscn" and TitleScreen.MAIN_SCENE == "res://scenes/main.tscn",
		"TITLE: the game starts on the character select, which hands over to the main scene")
	var plain: TitleScreen = load("res://scenes/title.tscn").instantiate()
	_check(plain.launches, "TITLE: by default choosing Start / Create switches to the game (the tests switch it off)")
	plain.free()
	var hint_keys := [SkillDB.action_key("move_up"), SkillDB.action_key("move_down"), SkillDB.action_key("ui_accept"), SkillDB.action_key("ui_cancel"), SkillDB.action_key("switch_language")]

	# ---- 没有角色: 创建角色 / 退出游戏
	_wipe_save()
	var title := await _spawn_title()
	_check(title.title_text() == "Sword and Magic" and title.heading_text() == "SELECT CHARACTER" and title.slot_name_text() == "EMPTY SLOT" \
		and title.slot_level_text() == "" and title.slot_detail_text() == "Create a character to start playing.", "TITLE: with no save the slot is empty")
	_check(title.start_text() == "CREATE CHARACTER" and not title.delete_button().visible and title.quit_text() == "QUIT" and title._shown().size() == 2 and title.selected() == 0,
		"TITLE: with no save the buttons are Create Character and Quit, the first one selected")
	_check(title.hint_text() == "%s / %s  select      %s  confirm      %s  quit      %s  language" % hint_keys, "TITLE: the hint line names the keys of the input map  [%s]" % title.hint_text())
	var played := [0]
	title.play_requested.connect(func() -> void: played[0] += 1)
	await _press("move_down")
	_check(title.selected() == 1, "TITLE: S / down moves the selection down")
	await _press("move_down")
	_check(title.selected() == 0, "TITLE: the selection wraps around")
	await _press("ui_accept")
	_check(played[0] == 1 and not SaveDB.exists(), "TITLE: Enter on Create Character asks for the game (the game itself creates and saves the character)")
	await _press("attack")
	_check(played[0] == 2, "TITLE: J confirms too")

	# ---- 有角色: 游戏开始 / 删除角色 / 退出游戏; 鼠标停上去就选中, 点一下就按。
	# refresh() 之后要等容器排完版(下一帧)再去量按钮的位置
	SaveDB.write(_sample_save())
	title.refresh()
	await _step(2)
	_check(title.start_text() == "GAME START" and title.delete_button().visible and title.delete_text() == "DELETE CHARACTER" and title._shown().size() == 3,
		"TITLE: with a save the buttons are Game Start, Delete Character and Quit")
	_check(title.slot_name_text() == "PLAYER" and title.slot_level_text() == "Lv.5" \
		and title.slot_detail_text() == "EXP 45 / %d      ·      2 dungeons cleared" % CharacterDB.exp_to_next(5), "TITLE: the slot shows the character's level, exp and clears")
	await _mouse_move(title.quit_button().get_global_rect().get_center())
	_check(title.selected() == 2, "TITLE: the mouse hovering a button selects it")
	await _mouse_click(title.start_button().get_global_rect().get_center())
	_check(played[0] == 3 and title.selected() == 0, "TITLE: clicking Game Start asks for the game")

	# ---- 删除角色(键盘): 先弹确认框; Esc 取消, 角色还在; Enter 真的删, 角色栏变空
	await _mouse_move(Vector2(30.0, 700.0))
	await _press("move_down")
	_check(title.selected() == 1 and title.delete_button().visible, "TITLE: down from Game Start selects Delete Character")
	await _press("ui_accept")
	_check(title.confirm_open() and title.confirm_title_text() == "Delete this character?" and title.confirm_line_text() == "PLAYER  ·  Lv.5" \
		and title.confirm_note_text() == "The save file is deleted for good. This cannot be undone." and SaveDB.exists(), "TITLE: Delete Character asks first, naming the character; nothing is deleted yet")
	var asked: int = played[0]
	await _press("ui_cancel")
	_check(not title.confirm_open() and SaveDB.exists() and title.start_text() == "GAME START" and played[0] == asked, "TITLE: Esc on the confirmation keeps the character")
	await _press("ui_accept")
	await _press("ui_accept")
	_check(played[0] == asked and not title.confirm_open() and not SaveDB.exists() and not title.delete_button().visible \
		and title.start_text() == "CREATE CHARACTER" and title.slot_name_text() == "EMPTY SLOT" and title.selected() == 0,
		"TITLE: confirming deletes the save for good: the slot is empty again and Create Character is selected")

	# ---- 删除角色(鼠标): 点确认框的 Cancel / Delete
	SaveDB.write(_sample_save())
	title.refresh()
	await _step(2)
	await _mouse_click(title.delete_button().get_global_rect().get_center())
	await _step(2)
	_check(title.confirm_open(), "TITLE: clicking Delete Character opens the confirmation")
	await _mouse_click(title.confirm_cancel().get_global_rect().get_center())
	_check(not title.confirm_open() and SaveDB.exists(), "TITLE: the confirmation's Cancel button keeps the character")
	await _mouse_click(title.delete_button().get_global_rect().get_center())
	await _step(2)
	await _mouse_click(title.confirm_delete().get_global_rect().get_center())
	_check(not title.confirm_open() and not SaveDB.exists() and title.start_text() == "CREATE CHARACTER", "TITLE: the confirmation's Delete button deletes the save")

	# ---- 换语言: 所有的字跟着换
	SaveDB.write(_sample_save())
	title.refresh()
	await _step(2)
	_check(hint_keys == ["W", "S", "Enter", "Escape", "F2"] and title.hint_text() == "%s / %s  select      %s  confirm      %s  quit      %s  language" % hint_keys,
		"TITLE: the hint line names the keys from the input map (move keys, Enter, Escape, F2)")
	await _press("switch_language")
	_check(I18n.current() == "zh_CN" and title.heading_text() == "选择角色" and title.start_text() == "游戏开始" and title.delete_text() == "删除角色" \
		and title.quit_text() == "退出游戏" and title.slot_name_text() == "玩家" and title.slot_level_text() == "Lv.5" \
		and title.slot_detail_text() == "EXP 45 / %d      ·      通关过 2 个地下城" % CharacterDB.exp_to_next(5), "TITLE: F2 switches the language and every text follows")
	var zh_keys := [SkillDB.action_key("move_up"), SkillDB.action_key("move_down"), SkillDB.action_key("ui_accept"), SkillDB.action_key("ui_cancel"), SkillDB.action_key("switch_language")]
	_check(zh_keys == ["W", "S", "回车", "Esc", "F2"] and title.hint_text() == "%s / %s  选择      %s  确认      %s  退出      %s  切换语言" % zh_keys,
		"TITLE: the hint line follows, key caps included (Enter and Escape have Chinese names)")
	await _mouse_click(title.delete_button().get_global_rect().get_center())
	_check(title.confirm_title_text() == "删除这个角色？" and title.confirm_line_text() == "玩家  ·  Lv.5" and title.confirm_note_text() == "存档会被彻底删除。删除之后无法恢复。" \
		and title.confirm_delete().text == "删除" and title.confirm_cancel().text == "取消" \
		and title.confirm_hint_text() == "%s  删除      %s  取消" % [SkillDB.action_key("ui_accept"), SkillDB.action_key("ui_cancel")], "TITLE: the confirmation is translated too")
	await _press("ui_cancel")
	await _press("switch_language")
	_check(I18n.current() == "en" and title.start_text() == "GAME START" and title.confirm_title_text() == "Delete this character?" and SaveDB.exists(),
		"TITLE: back to English with the character still there")
	title.queue_free()
	await get_tree().process_frame
	_wipe_save()

# ---------------------------------------------------------------- 设置: 开关和按键
## project.godot 的 [input] 里自己的动作 -> 绑的键(物理键码), 直接读 ProjectSettings、不经过 InputMap(改过键之后 InputMap 里已经不是 project.godot 的那一套了)。引擎内置的 ui_* 不算
func _project_keys() -> Dictionary:
	var out := {}
	for prop in ProjectSettings.get_property_list():
		var setting := str(prop.name)
		if not setting.begins_with("input/") or setting.begins_with("input/ui_"):
			continue
		var codes := PackedInt32Array()
		for e in ProjectSettings.get_setting(setting)["events"]:
			if e is InputEventKey:
				codes.append((e as InputEventKey).physical_keycode if (e as InputEventKey).physical_keycode != KEY_NONE else (e as InputEventKey).keycode)
		out[setting.trim_prefix("input/")] = codes
	return out

## InputMap 里一个动作现在绑的键
## InputMap 里一个动作现在绑的键: 只看物理键码(project.godot 的键和玩家改的键都按物理键码绑——按的是键的位置, 不跟输入法的布局走)
func _map_keys(action: String) -> PackedInt32Array:
	var codes := PackedInt32Array()
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			codes.append((e as InputEventKey).physical_keycode)
	return codes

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

## 设置的数据层(Settings): 能改键的动作 = project.godot 里自己的动作, 默认 = 那一套绑定; 改键的规则(两格、冲突交换、每个动作至少留一个键);
## 记在设置文件里(和语言 / 窗口位置是同一个文件, 各写各的段)、写坏的当没写、恢复默认; 键帽的显示名
func _test_settings() -> void:
	Settings.ensure_loaded()
	var own := _project_keys()
	var listed: Array = []
	for entry: Array in Settings.ACTIONS:
		listed.append(entry[0])
	var same := listed.size() == own.size()
	var defaults := true
	var applied := true
	for action in own:
		same = same and listed.has(action)
		var want: PackedInt32Array = (own[action] as PackedInt32Array).duplicate()   # 补空格位: 先复制, 压缩数组是按引用传的
		while want.size() < Settings.SLOTS:
			want.append(KEY_NONE)
		defaults = defaults and own[action].size() <= Settings.SLOTS and Settings.keys_of(action).size() == Settings.SLOTS and Settings.keys_of(action) == want
		applied = applied and _map_keys(action) == own[action] and is_equal_approx(InputMap.action_get_deadzone(action), 0.2)
	_check(same and defaults, "SETTINGS: the actions whose keys can be changed are exactly project.godot's own actions (%d; the built-in ui_* ones are not among them), and each starts with project.godot's keys in its %d slots" % [own.size(), Settings.SLOTS])
	_check(applied, "SETTINGS: those keys are what the InputMap holds, and each action keeps the project's dead zone")
	var labels: Array = []
	for entry: Array in Settings.ACTIONS:
		labels.append(entry[1])
	var en: Array = []
	for row in _read_table("res://data/i18n/ui.csv")["rows"]:
		en.append(row["en"])
	var unique := {}
	for label in labels:
		unique[label] = true
	var named := unique.size() == labels.size()
	for label in labels:
		named = named and en.has(label)
	_check(named and en.has("Space") and en.has("Enter") and en.has("Escape"),
		"SETTINGS: every action has a name of its own in the translation table, and so do the key names that need one (Space / Enter / Escape)")

	# 开关: 默认都开着; 不认识的名字什么都不做
	Settings.set_option("no_such", true)
	var cfg := ConfigFile.new()
	cfg.load(Settings.save_path)
	_check(Settings.option("commands") and Settings.option("confirm_sell") and not Settings.option("no_such") and Settings.keys_of("no_such").is_empty()
		and Settings.primary_key("no_such") == KEY_NONE and Settings.primary_key("ui_cancel") == KEY_ESCAPE and not cfg.has_section_key(Settings.SECTION_OPTIONS, "no_such"),
		"SETTINGS: both switches are on by default; an unknown option / action is off / empty, and writing to it changes nothing")

	# 键的显示名
	var names: Array = [Settings.key_text(KEY_SPACE), Settings.key_text(KEY_ENTER), Settings.key_text(KEY_ESCAPE), Settings.key_text(KEY_UP), Settings.key_text(KEY_LEFT),
		Settings.key_text(KEY_J), Settings.key_text(KEY_F1), Settings.key_text(KEY_NONE), Settings.key_text(1 << 30)]
	var codes_ok: bool = Settings.valid_code(KEY_NONE) and Settings.valid_code(KEY_SPACE) and not Settings.valid_code(1 << 30) and not Settings.valid_code(-1)
	_check(names == ["Space", "Enter", "Escape", "↑", "←", "J", "F1", "", ""] and codes_ok,
		"SETTINGS: a key's display name - Space / Enter / Escape, arrows as arrows, letters and F-keys as they are; nothing for an empty slot or an unknown code (which valid_code tells apart)")
	I18n.set_locale("zh_CN")
	_check(Settings.key_text(KEY_SPACE) == "空格" and Settings.key_text(KEY_ENTER) == "回车" and Settings.key_text(KEY_ESCAPE) == "Esc" and Settings.key_text(KEY_UP) == "↑" and Settings.key_text(KEY_J) == "J",
		"SETTINGS: the names that have a translation follow the language (空格 / 回车 / Esc); arrows and letters need none")
	I18n.set_locale("en")

	# ---- 改键的规则
	# 冲突 = 交换: K 原本是技能窗口仅有的键 -> 技能窗口那一格换成攻击原来的 J; InputMap 当场就换
	var swap: Dictionary = Settings.bind("attack", 0, KEY_K)
	var swap_ok: bool = (swap == {"ok": true, "taken": "toggle_skills"} and Settings.keys_of("attack") == PackedInt32Array([KEY_K, KEY_NONE]) and Settings.keys_of("toggle_skills") == PackedInt32Array([KEY_J, KEY_NONE])
		and _map_keys("attack") == PackedInt32Array([KEY_K]) and _map_keys("toggle_skills") == PackedInt32Array([KEY_J]))
	swap = Settings.bind("attack", 0, KEY_K)
	# 同一个动作的两格对调: "回城"的 B 挪到第二格, 第一格空着
	swap_ok = swap_ok and swap == {"ok": true, "taken": ""} and Settings.keys_of("attack") == PackedInt32Array([KEY_K, KEY_NONE])
	swap = Settings.bind("back_to_town", 1, KEY_B)
	_check(swap_ok and swap == {"ok": true, "taken": ""} and Settings.keys_of("back_to_town") == PackedInt32Array([KEY_NONE, KEY_B]) and _map_keys("back_to_town") == PackedInt32Array([KEY_B])
		and Settings.primary_key("back_to_town") == KEY_B and SkillDB.action_key("back_to_town") == "B",
		"SETTINGS: binding a key another action uses swaps the two (K: Attack <-> Skills) and the InputMap changes at once; binding the key a slot already has changes nothing; a key can move to its action's other slot (the first slot empty, the key cap still reads B)")
	# 每个动作至少留一个键: 最后一个键清不掉; 别的动作仅剩的键不能绑到空格位上
	var kept: bool = not Settings.clear_slot("back_to_town", 1) and Settings.keys_of("back_to_town") == PackedInt32Array([KEY_NONE, KEY_B])
	swap = Settings.bind("attack", 1, KEY_P)
	_check(kept and swap == {"ok": false, "taken": ""} and Settings.keys_of("attack") == PackedInt32Array([KEY_K, KEY_NONE]) and Settings.keys_of("toggle_character") == PackedInt32Array([KEY_P, KEY_NONE])
		and _map_keys("toggle_character") == PackedInt32Array([KEY_P]),
		"SETTINGS: every action keeps at least one key - the last key cannot be cleared, and another action's only key (P: Character) cannot be taken for an empty slot; nothing changes")
	# 别的动作多余的键可以拿走(S 是"往下"的第二格); 自己多余的键可以清掉; 不认识的动作 / 格 / 键码不做
	swap = Settings.bind("reset", 1, KEY_S)
	var spare: bool = (swap == {"ok": true, "taken": "move_down"} and Settings.keys_of("reset") == PackedInt32Array([KEY_R, KEY_S]) and Settings.keys_of("move_down") == PackedInt32Array([KEY_NONE, KEY_DOWN])
		and Settings.primary_key("reset") == KEY_R and SkillDB.action_key("reset") == "R")
	spare = (spare and Settings.clear_slot("move_up", 1) and Settings.keys_of("move_up") == PackedInt32Array([KEY_W, KEY_NONE]) and _map_keys("move_up") == PackedInt32Array([KEY_W])
		and not Settings.clear_slot("move_up", 0) and Settings.keys_of("move_up") == PackedInt32Array([KEY_W, KEY_NONE]) and _map_keys("move_up") == PackedInt32Array([KEY_W])
		and Settings.clear_slot("back_to_town", 0) and Settings.keys_of("back_to_town") == PackedInt32Array([KEY_NONE, KEY_B]))
	_check(spare, "SETTINGS: a spare key of another action can be taken (S: Down's second slot -> Play again's second slot; Down keeps its arrow) and a spare key can be cleared (Up's arrow); clearing an already empty slot simply counts as done")
	swap = Settings.bind("no_such", 0, KEY_U)
	var junk: bool = swap == {"ok": false, "taken": ""}
	swap = Settings.bind("attack", 2, KEY_U)
	junk = junk and swap == {"ok": false, "taken": ""}
	swap = Settings.bind("attack", 0, 1 << 30)
	_check(junk and swap == {"ok": false, "taken": ""} and Settings.keys_of("attack") == PackedInt32Array([KEY_K, KEY_NONE]) and not Settings.clear_slot("no_such", 0) and not Settings.clear_slot("attack", 5)
		and _map_keys("attack") == PackedInt32Array([KEY_K]),
		"SETTINGS: an unknown action, a slot out of range and an unknown key code are refused")

	# ---- 记进设置文件: 重新读一遍还在(开关也是); 默认的那一套只记一次, 不会被改过的键换掉
	Settings.set_option("commands", false)
	Settings._reset()
	Settings.ensure_loaded()
	cfg = ConfigFile.new()
	var kept_file: bool = (cfg.load(Settings.save_path) == OK and Settings.keys_of("attack") == PackedInt32Array([KEY_K, KEY_NONE]) and Settings.keys_of("reset") == PackedInt32Array([KEY_R, KEY_S])
		and Settings.keys_of("move_up") == PackedInt32Array([KEY_W, KEY_NONE]) and Settings.keys_of("back_to_town") == PackedInt32Array([KEY_NONE, KEY_B]) and not Settings.option("commands") and Settings.option("confirm_sell")
		and cfg.get_value("keys", "attack") == [KEY_K, 0] and cfg.get_value("options", "commands") == false and _map_keys("attack") == PackedInt32Array([KEY_K])
		and Settings._defaults["attack"] == PackedInt32Array([KEY_J, KEY_NONE]) and Settings._defaults["move_up"] == PackedInt32Array([KEY_W, KEY_UP]))
	_check(kept_file, "SETTINGS: the keys and switches are written to the settings file and read back after a restart; the remembered defaults stay project.godot's")
	Settings.reset_keys()
	var restored: bool = (Settings.keys_of("attack") == PackedInt32Array([KEY_J, KEY_NONE]) and Settings.keys_of("toggle_skills") == PackedInt32Array([KEY_K, KEY_NONE]) and Settings.keys_of("reset") == PackedInt32Array([KEY_R, KEY_NONE])
		and Settings.keys_of("move_up") == PackedInt32Array([KEY_W, KEY_UP]) and Settings.keys_of("back_to_town") == PackedInt32Array([KEY_B, KEY_NONE]) and _map_keys("attack") == PackedInt32Array([KEY_J]))
	Settings._reset()
	Settings.ensure_loaded()
	_check(restored and Settings.keys_of("attack") == PackedInt32Array([KEY_J, KEY_NONE]) and Settings.keys_of("move_down") == PackedInt32Array([KEY_S, KEY_DOWN]) and _map_keys("reset") == PackedInt32Array([KEY_R]),
		"SETTINGS: reset_keys puts every key back to project.godot's set, and that is what is saved")
	Settings.reset_options()
	cfg = ConfigFile.new()
	_check(Settings.option("commands") and cfg.load(Settings.save_path) == OK and cfg.get_value("options", "commands") == true, "SETTINGS: reset_options puts the switches back to their defaults, in the file too")

	# ---- 和语言 / 窗口位置是同一个文件: 各写各的段, 互不覆盖
	var shared := "user://tests_shared.cfg"
	Settings.save_path = shared
	I18n.save_path = shared
	UiWindow.save_path = shared
	Settings._reset()
	Settings.set_option("confirm_sell", false)
	Settings.bind("attack", 0, KEY_K)
	I18n.set_locale("zh_CN")
	I18n.set_locale("en")
	Settings.save_path = "user://tests_options.cfg"
	I18n.save_path = "user://tests_settings.cfg"
	UiWindow.save_path = "user://tests_window.cfg"
	cfg = ConfigFile.new()
	var together: bool = (cfg.load(shared) == OK and cfg.get_value("options", "confirm_sell") == false and cfg.get_value("keys", "attack") == [KEY_K, KEY_NONE] and cfg.get_value("locale", "locale") == "en"
		and not cfg.has_section("windows"))
	DirAccess.remove_absolute(shared)
	Settings._reset()
	Settings.ensure_loaded()
	_check(together and Settings.option("confirm_sell"), "SETTINGS: the switches, the keys and the language share one settings file, each in its own section, without overwriting each other")

	# ---- 写坏的当没写(不往日志里打警告): 不是布尔的开关; 不是两个合法键码的、两格都空的、两格同一个键的、不是数组的、表里没有的动作
	cfg = ConfigFile.new()
	cfg.set_value("options", "commands", 0)
	cfg.set_value("options", "confirm_sell", false)
	cfg.set_value("options", "no_such", true)
	cfg.set_value("keys", "attack", [KEY_K])
	cfg.set_value("keys", "jump", [KEY_G, "x"])
	cfg.set_value("keys", "reset", [KEY_NONE, KEY_NONE])
	cfg.set_value("keys", "pick_up", [KEY_T, KEY_T])
	cfg.set_value("keys", "toggle_debug", [-5, 1 << 30])
	cfg.set_value("keys", "back_to_town", 5)
	cfg.set_value("keys", "no_such_action", [KEY_U])
	cfg.set_value("keys", "toggle_skills", [KEY_L, KEY_NONE])
	cfg.save(Settings.save_path)
	Settings._reset()
	Settings.ensure_loaded()
	var broken: bool = (Settings.option("commands") and not Settings.option("confirm_sell") and Settings.keys_of("attack") == PackedInt32Array([KEY_J, KEY_NONE]) and Settings.keys_of("jump") == PackedInt32Array([KEY_SPACE, KEY_NONE])
		and Settings.keys_of("reset") == PackedInt32Array([KEY_R, KEY_NONE]) and Settings.keys_of("pick_up") == PackedInt32Array([KEY_X, KEY_NONE]) and Settings.keys_of("toggle_debug") == PackedInt32Array([KEY_F1, KEY_NONE])
		and Settings.keys_of("back_to_town") == PackedInt32Array([KEY_B, KEY_NONE]) and Settings.keys_of("toggle_skills") == PackedInt32Array([KEY_L, KEY_NONE]) and Settings.keys_of("no_such_action").is_empty()
		and _map_keys("toggle_skills") == PackedInt32Array([KEY_L]))
	_check(broken, "SETTINGS: a broken entry in the file is ignored without a warning (its action / switch keeps the default); the well-formed ones still count")
	# 收拾: 回默认, 文件删掉, 按键套回 project.godot 的那一套
	Settings.reset_options()
	Settings.reset_keys()
	Settings._reset()
	_wipe_options()

# ---------------------------------------------------------------- 系统菜单 / 选项窗口
## Esc 开系统菜单(开着别的窗口时先一个一个关它们)、开着的时候人物锁着、别的按键截住(换语言的除外)、鼠标挡住;
## 选项窗口的两页: 开关 / 语言 / 改键的整条流程(点格子 -> 等按键 -> 冲突交换 / 清掉 / 恢复默认), 键帽跟着换(说明面板 / 技能栏 / 快捷栏);
## 返回角色选择 / 退出游戏先确认、先存盘; 大地图和切换地点的时候开不了; 商店里"卖稀有及以上先确认"的开关
func _test_system_menu() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var inv := player.inventory
	var sys: SystemUI = main.get_node("SystemUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var char_ui: CanvasLayer = main.get_node("CharacterUI")
	var hud: CanvasLayer = main.get_node("HUD")
	var battle: BattleSpace = main.get_node("Battle")
	game.leaves = false
	var left := [0]
	var quits := [0]
	game.returning_to_title.connect(func() -> void: left[0] += 1)
	game.quitting.connect(func() -> void: quits[0] += 1)
	# at: 一个按钮中心的界面坐标     centered: 这块面板是不是在屏幕正中     help_has: 说明面板里有没有这一行
	var at := func(control: Control) -> Vector2:
		return control.get_global_rect().get_center()
	var centered := func(rect: Rect2) -> bool:
		return rect.get_center().distance_to(Vector2(640.0, 360.0)) < 1.0
	var help_has := func(text: String) -> bool:
		return _help_texts(hud).has(text)
	_check(not sys.is_open() and not game.menu_open and not player.input_locked and game.can_open_system_menu() and sys.get_index() == main.get_child_count() - 1
		and sys.layer == 15 and sys.layer > UiWindow.TOP_LAYER and sys.layer > hud.BANNER_LAYER and sys.layer < (main.get_node("WorldMapUI") as CanvasLayer).layer,
		"MENU: the system menu comes last in the scene tree (every window gets Esc before it) on a layer of its own (above windows and the banner, below the world map), closed to begin with")

	# Esc 开: 人物锁着(走 / 跳 / 攻击都不动), 别的按键截住(动作事件和真的按键都一样), 换语言的键照旧放过去; 鼠标够不着后面的东西
	player.skills.learn("rising_slash", player.level)
	player.skills.set_slot(0, "rising_slash")
	var debug0: bool = battle.debug_draw
	# 鼠标停在技能栏的格子上(提示框开着)按 Esc: 提示框收掉
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	var skill_tip: bool = skills_ui._tooltip.visible
	await _press("ui_cancel")
	await _step(2)
	var skill_tip_hidden: bool = sys.is_open() and not skills_ui._tooltip.visible
	await _press("ui_cancel")
	await _step(2)
	# 鼠标停在快捷栏的格子上(提示框开着)按 Esc: 也收掉(两处的提示框开着的话会留在压暗层的上面)
	await _mouse_move(items.slot_view(Inventory.Ref.quick(0)).get_global_rect().get_center())
	var tip_shown: bool = items._tooltip.visible
	await _press("ui_cancel")
	await _step(2)
	var opened: bool = sys.is_open() and sys.menu_visible() and not sys.options_visible() and not sys.confirm_visible() and game.menu_open and player.input_locked and not items._tooltip.visible \
		and not skills_ui._tooltip.visible
	var pos := player.global_position
	Input.action_press("move_right")
	await _step(10)
	Input.action_release("move_right")
	await _tap("jump")
	await _tap("attack")
	for action in ["toggle_inventory", "toggle_skills", "toggle_character", "toggle_world_map", "toggle_debug"]:
		await _press(action)
	await _key_tap(KEY_I)
	await _key_tap(KEY_K)
	var swallowed: bool = not items.is_open() and not skills_ui.is_open() and not char_ui.is_open() and not game.world_map_open and battle.debug_draw == debug0 and sys.menu_visible()
	# 先挪开再停回快捷栏的格子上: 鼠标一直停在那儿的话不会再"进入"一次, 考不出压暗的一层挡没挡
	await _mouse_move(Vector2(640.0, 200.0))
	await _mouse_move(items.slot_view(Inventory.Ref.quick(0)).get_global_rect().get_center())
	var no_tooltip: bool = not items._tooltip.visible
	await _press("switch_language")
	var zh: bool = I18n.current() == "zh_CN" and sys.menu_title_text() == "系统菜单" and sys.menu_button(1).text == "返回角色选择" and sys.menu_hint_text() == "Esc  返回"
	await _press("switch_language")
	_check(tip_shown and skill_tip and skill_tip_hidden and opened and sys.menu_title_text() == "SYSTEM" and sys.menu_button(0).text == "Options" and sys.menu_button(1).text == "Character Select"
		and sys.menu_button(2).text == "Quit Game" and sys.menu_hint_text() == "Escape  back" and centered.call(sys.menu_rect())
		and player.global_position.is_equal_approx(pos) and not player.is_airborne() and player.state != Entity.State.ATTACK,
		"MENU: Esc with no other window open brings up the system menu in the middle of the screen (Options / Character Select / Quit Game), locks the player and hides the tooltips that were showing over the bottom row")
	_check(swallowed and no_tooltip and zh and I18n.current() == "en" and sys.menu_title_text() == "SYSTEM" and sys.is_open(),
		"MENU: while it is open the other hotkeys are swallowed (windows, the world map, the debug draw; action events and real keys alike) and the mouse cannot reach the bottom row; the language key still goes through and the menu follows")
	await _press("ui_cancel")
	await _step(2)
	_check(not sys.is_open() and not game.menu_open and not player.input_locked and player.state != Entity.State.ATTACK, "MENU: the next Esc closes it and hands control back (nothing pressed meanwhile comes out late)")

	# 开着别的窗口: Esc 先一个一个关它们(物品栏 -> 技能 -> 人物), 都关了才轮到系统菜单
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _press("toggle_character")
	var all_open: bool = items.is_open() and skills_ui.is_open() and char_ui.is_open()
	await _press("ui_cancel")
	var one: bool = not items.is_open() and skills_ui.is_open() and char_ui.is_open() and not sys.is_open()
	await _press("ui_cancel")
	var two: bool = not skills_ui.is_open() and char_ui.is_open() and not sys.is_open()
	await _press("ui_cancel")
	var three: bool = not char_ui.is_open() and not sys.is_open()
	await _press("ui_cancel")
	_check(all_open and one and two and three and sys.is_open() and sys.menu_visible(), "MENU: with windows open Esc closes them one by one first (inventory, skills, character); only when none is left does the next Esc open the menu")
	await _press("ui_cancel")

	# 确认框开着的时候 Esc 只关确认框, 不开系统菜单: 扔稀有物品的 / 重置技能的
	await _press("toggle_inventory")
	await _mouse_click(items.slot_view(Inventory.Ref.bag("equipment", 1)).get_global_rect().get_center())
	await _mouse_click(OUTSIDE)
	var asking: bool = items.confirm_open()
	await _press("ui_cancel")
	var still_bag: bool = not items.confirm_open() and items.is_open() and not sys.is_open() and not game.menu_open
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _mouse_click(_find_button(skills_ui, "Reset").get_global_rect().get_center())
	var reset_ask: bool = skills_ui.confirm_open()
	await _press("ui_cancel")
	_check(asking and still_bag and reset_ask and not skills_ui.confirm_open() and skills_ui.is_open() and not sys.is_open() and not game.menu_open,
		"MENU: Esc on a confirmation box (dropping a rare item, resetting the skills) only dismisses that box - it does not open the menu behind it")
	await _press("ui_cancel")

	# ---- 选项窗口: Game 页
	await _press("ui_cancel")
	await _mouse_click(at.call(sys.menu_button(0)))
	var page: bool = sys.is_open() and sys.options_visible() and not sys.menu_visible() and sys.page() == 0 and game.menu_open and player.input_locked
	_check(page and sys.options_rect().size.is_equal_approx(SystemUI.OPTIONS_SIZE) and centered.call(sys.options_rect()) and sys.options_title_text() == "Options"
		and sys.tab_button(0).text == "Game" and sys.tab_button(1).text == "Keys" and sys.back_button().text == "Back" and sys.reset_button().text == "Reset to defaults"
		and sys.status_text() == "",
		"OPTIONS: Options opens the options window in the middle of the screen (title, the Game and Keys tabs, Back, Reset to defaults) and keeps the player locked")
	var langs: Array = []
	for i in I18n.locales().size():
		langs.append(sys.language_button(i).text)
	_check(langs == ["English", "简体中文"] and sys.switch_button("commands").text == "ON" and sys.switch_button("confirm_sell").text == "ON"
		and sys.description_text("commands") == "Tap a skill's command to cast it: 20% of its MP cost comes back."
		and sys.description_text("confirm_sell") == "The shop asks before selling rare, epic or legendary gear.",
		"OPTIONS: the Game page - a button per language and the two switches (skill commands, confirming rare sales), both ON, each with a line of explanation")
	await _mouse_click(at.call(sys.language_button(1)))
	var zh_page: bool = (I18n.current() == "zh_CN" and sys.options_title_text() == "选项" and sys.back_button().text == "返回" and sys.reset_button().text == "恢复默认"
		and sys.tab_button(1).text == "按键" and sys.switch_button("commands").text == "开" and sys.description_text("confirm_sell") == "商店卖掉稀有 / 史诗 / 传说装备之前会先问一声。")
	await _mouse_click(at.call(sys.language_button(0)))
	_check(zh_page and I18n.current() == "en" and sys.options_title_text() == "Options", "OPTIONS: the language buttons switch the language and the whole window follows (back to English afterwards)")
	# 开关: 点一下关、再点一下开, 立刻生效、写进设置文件; 说明面板里讲指令的那一行跟着变
	await _mouse_click(at.call(sys.switch_button("commands")))
	var cfg := ConfigFile.new()
	var off: bool = (not Settings.option("commands") and sys.switch_button("commands").text == "OFF" and cfg.load(Settings.save_path) == OK and cfg.get_value("options", "commands") == false
		and help_has.call("Command    commands are off  ·  Escape > Options turns them on"))
	await _mouse_click(at.call(sys.switch_button("commands")))
	_check(off and Settings.option("commands") and sys.switch_button("commands").text == "ON"
		and help_has.call("Command    tap a direction, then J / Space / Q / E: casts the skill, 20% MP back"),
		"OPTIONS: a click turns a switch off and on again - it takes effect at once (the help panel's command line), and is written to the settings file")

	# ---- Keys 页: 每个动作两格键位, 一排三个
	await _mouse_click(at.call(sys.tab_button(1)))
	var caps: bool = (sys.key_button("attack", 0).text == "J" and sys.key_button("attack", 1).text == "—" and sys.key_button("move_up", 0).text == "W" and sys.key_button("move_up", 1).text == "↑"
		and sys.key_button("switch_language", 0).text == "F2" and sys.key_button("jump", 0).text == "Space" and sys.key_label_text("attack") == "Attack" and sys.key_label_text("quick_1") == "Quick item 1")
	var r_up: Rect2 = sys.key_button("move_up", 0).get_global_rect()
	var r_down: Rect2 = sys.key_button("move_down", 0).get_global_rect()
	var r_right: Rect2 = sys.key_button("move_right", 0).get_global_rect()
	_check(sys.page() == 1 and caps and is_equal_approx(r_up.position.y, r_down.position.y) and r_down.position.x > r_up.position.x
		and r_right.position.y > r_up.position.y and is_equal_approx(r_right.position.x, r_up.position.x)
		and sys.keys_hint_text() == "Click a key to change it  ·  right-click: clear  ·  Escape: cancel",
		"KEYS: the Keys page lists every action by name with its keys (two slots, an empty one shows a dash), three per row in Settings.ACTIONS' order, and says how to change them")
	# 这一页跟着语言换: 动作的名字、空格 / Esc 的键名
	await _press("switch_language")
	var zh_keys: bool = I18n.current() == "zh_CN" and sys.key_label_text("attack") == "攻击" and sys.key_label_text("quick_1") == "快捷栏道具 1" and sys.key_button("move_up", 1).text == "↑" \
		and sys.key_button("jump", 0).text == "空格" and sys.keys_hint_text() == "点一下键位 = 改  ·  右键 = 清掉  ·  Esc = 取消"
	await _press("switch_language")
	_check(zh_keys and sys.key_label_text("attack") == "Attack" and sys.keys_hint_text() == "Click a key to change it  ·  right-click: clear  ·  Escape: cancel",
		"KEYS: the Keys page follows the language (the actions' names, Space / Esc as key names, the hint)")
	# 点一格 = 等着按键; Esc 取消这一下(不退回上一页); 单按 Shift 不算; 按 I = 攻击和物品栏的键交换, 这一下按键本身不干别的
	await _mouse_click(at.call(sys.key_button("attack", 0)))
	var waiting: bool = sys.capturing() == {"action": "attack", "slot": 0} and sys.key_button("attack", 0).text == "..." and sys.status_text() == "Press a key for Attack  ·  Escape: cancel"
	await _key_tap(KEY_ESCAPE)
	var cancelled: bool = sys.capturing()["action"] == "" and sys.key_button("attack", 0).text == "J" and sys.status_text() == "" and sys.options_visible() and sys.page() == 1 and game.menu_open
	await _mouse_click(at.call(sys.key_button("attack", 1)))     # 空格位: 取消之后恢复成 —
	await _key_tap(KEY_ESCAPE)
	var empty_again: bool = sys.key_button("attack", 1).text == "—" and sys.status_text() == ""
	await _mouse_click(at.call(sys.key_button("attack", 0)))
	await _key_tap(KEY_SHIFT)
	var modifier: bool = sys.capturing()["action"] == "attack" and sys.key_button("attack", 0).text == "..."
	await _key_tap(KEY_I)
	await _step(2)
	_check(waiting and cancelled and empty_again and modifier and Settings.keys_of("attack") == PackedInt32Array([KEY_I, KEY_NONE]) and Settings.keys_of("toggle_inventory") == PackedInt32Array([KEY_J, KEY_NONE])
		and sys.key_button("attack", 0).text == "I" and sys.key_button("toggle_inventory", 0).text == "J" and sys.status_text() == "Swapped with Inventory"
		and sys.capturing()["action"] == "" and not items.is_open() and player.state != Entity.State.ATTACK,
		"KEYS: clicking a slot waits for a key (Esc cancels, a bare Shift does not count); pressing I binds it to Attack, swapping with Inventory - the key press itself does nothing else")
	# 没人用的键直接绑上
	await _mouse_click(at.call(sys.key_button("skill_1", 0)))
	await _key_tap(KEY_Z)
	await _mouse_click(at.call(sys.key_button("quick_1", 0)))
	await _key_tap(KEY_7)
	await _step(2)
	var quick_caps: Array = []
	for i in Inventory.QUICK_SIZE:
		quick_caps.append(items.slot_view(Inventory.Ref.quick(i)).key_label)
	_check(Settings.keys_of("skill_1") == PackedInt32Array([KEY_Z, KEY_NONE]) and Settings.keys_of("quick_1") == PackedInt32Array([KEY_7, KEY_NONE]) and sys.status_text() == ""
		and SkillDB.action_key("attack") == "I" and SkillDB.action_key("toggle_inventory") == "J" and SkillDB.slot_key(0) == "Z" and skills_ui.bar_slot(0).key_label == "Z"
		and quick_caps == ["7", "2", "3", "4", "5", "6"]
		and help_has.call("Move      WASD / ↑←↓→ (x2 = dash)        Jump  Space        Attack  I  (x3 = combo)")
		and help_has.call("J  inventory      K  skills      P  character      X  pick up / shop      Escape  menu")
		and help_has.call("7 2 3 4 5 6  quick items      Z E F G H C  cast skills      F1  debug draw      F2  language")
		and help_has.call("Command    tap a direction, then I / Space / Z / E: casts the skill, 20% MP back"),
		"KEYS: a key nobody uses is bound straight away; the key caps follow everywhere - the help panel's lines, the skill bar, the quick bar, SkillDB.action_key")
	# 按下的就是这一格原来的键(Space 在跳跃上): 什么都不变; 这一下按键也不会传给正有焦点的那个按钮(不然又等着按键)
	await _mouse_click(at.call(sys.key_button("jump", 0)))
	await _key_tap(KEY_SPACE)
	_check(sys.capturing()["action"] == "" and Settings.keys_of("jump") == PackedInt32Array([KEY_SPACE, KEY_NONE]) and sys.status_text() == "" and not player.is_airborne(),
		"KEYS: pressing the key the slot already has changes nothing - the key press neither reaches the focused button (it would wait for a key again) nor the player")
	# 换页 / 回系统菜单: 不再等按键, 状态行清空
	await _mouse_click(at.call(sys.key_button("attack", 0)))
	await _mouse_click(at.call(sys.tab_button(0)))
	var tab_ends: bool = sys.capturing()["action"] == "" and sys.status_text() == "" and sys.page() == 0
	await _mouse_click(at.call(sys.tab_button(1)))
	await _mouse_click(at.call(sys.key_button("attack", 0)))
	await _mouse_click(at.call(sys.back_button()))
	var back_ends: bool = sys.capturing()["action"] == "" and sys.menu_visible() and not sys.options_visible()
	await _mouse_click(at.call(sys.menu_button(0)))
	var back_clears: bool = sys.options_visible() and sys.status_text() == ""
	await _press("ui_cancel")
	await _press("ui_cancel")
	_check(tab_ends and back_ends and back_clears and not sys.is_open() and not game.menu_open,
		"OPTIONS: changing the page or going back stops waiting for a key and clears the status line; Back returns to the menu, the next Esc to the game")
	# 用新的键真的玩: J 开物品栏(不再是攻击), I 普攻
	await _key_tap(KEY_J)
	var j_opens: bool = items.is_open() and player.state != Entity.State.ATTACK
	await _key_tap(KEY_I)
	var i_attacks: bool = player.state == Entity.State.ATTACK and player._segments[0].skill == ""
	await _key_tap(KEY_J)
	_check(j_opens and i_attacks and not items.is_open(), "KEYS: the new keys drive the game - J opens the inventory (it no longer attacks), I does the basic attack")
	await _step(45)
	# 别处的键帽也跟着换: 扔东西的确认框里写的是捡东西的键, 大地图的提示里是开大地图的键
	Settings.bind("pick_up", 0, KEY_Y)
	Settings.bind("toggle_world_map", 0, KEY_M)
	Settings.bind("jump", 0, KEY_V)
	await _key_tap(KEY_J)
	await _mouse_click(items.slot_view(Inventory.Ref.bag("equipment", 1)).get_global_rect().get_center())
	await _mouse_click(OUTSIDE)
	var hint_ok: bool = items.confirm_open() and items._confirm_hint.text == "It lands on the ground here. Walk up to it and press Y to pick it up again."
	await _press("ui_cancel")
	await _key_tap(KEY_J)
	_check(hint_ok and not items.is_open() and _world_map(main)._hint.text == "M / Esc  close      click a region, then a dungeon, then a difficulty"
		and help_has.call("Move      WASD / ↑←↓→ (x2 = dash)        Jump  V        Attack  I  (x3 = combo)")
		and help_has.call("J  inventory      K  skills      P  character      Y  pick up / shop      Escape  menu")
		and help_has.call("World map     M  ->  pick a region, a dungeon and a difficulty"),
		"KEYS: the key caps in other places follow too - the drop confirmation names the new pick-up key, the world map's hint the new map key, the help panel's lines")

	# 右键一格 = 清掉; 最后一个键不清, 状态行写原因; 说明面板里方向键跟着少一个
	await _press("ui_cancel")
	await _mouse_click(at.call(sys.menu_button(0)))
	await _mouse_click(at.call(sys.tab_button(1)))
	# 等着按键的时候右键 = 取消这次改键, 不清那一格
	await _mouse_click(at.call(sys.key_button("attack", 0)))
	await _mouse_click(at.call(sys.key_button("move_down", 1)), MOUSE_BUTTON_RIGHT)
	var rc_cancels: bool = sys.capturing()["action"] == "" and Settings.keys_of("move_down") == PackedInt32Array([KEY_S, KEY_DOWN]) and sys.status_text() == ""
	await _mouse_click(at.call(sys.key_button("attack", 0)), MOUSE_BUTTON_RIGHT)
	var last_key: bool = Settings.keys_of("attack") == PackedInt32Array([KEY_I, KEY_NONE]) and sys.status_text() == "Every action keeps at least one key."
	await _mouse_click(at.call(sys.key_button("move_up", 1)), MOUSE_BUTTON_RIGHT)
	_check(rc_cancels and last_key and Settings.keys_of("move_up") == PackedInt32Array([KEY_W, KEY_NONE]) and sys.key_button("move_up", 1).text == "—" and sys.status_text() == ""
		and help_has.call("Move      WASD / ←↓→ (x2 = dash)        Jump  V        Attack  I  (x3 = combo)"),
		"KEYS: right-click clears a slot (the help panel shows the keys that remain) and cancels a key change without clearing; an action's last key is kept and the status line says why")
	# 只重置开关(Settings.reset_options)也刷新界面: 按钮的文字跟着回去
	Settings.set_option("confirm_sell", false)
	Settings.reset_options()
	_check(Settings.option("confirm_sell") and sys.switch_button("confirm_sell").text == "ON", "OPTIONS: resetting just the switches refreshes the window as well (the switch reads ON again)")
	# 恢复默认: 开关和按键都回去; Back / Esc 回到系统菜单, 再一次 Esc 才回到游戏
	Settings.set_option("confirm_sell", false)
	await _mouse_click(at.call(sys.reset_button()))
	var restored: bool = (Settings.keys_of("attack") == PackedInt32Array([KEY_J, KEY_NONE]) and Settings.keys_of("toggle_inventory") == PackedInt32Array([KEY_I, KEY_NONE]) and Settings.keys_of("skill_1") == PackedInt32Array([KEY_Q, KEY_NONE])
		and Settings.keys_of("move_up") == PackedInt32Array([KEY_W, KEY_UP]) and Settings.option("confirm_sell") and sys.switch_button("confirm_sell").text == "ON"
		and sys.status_text() == "Everything is back to the defaults.")
	await _mouse_click(at.call(sys.back_button()))
	var to_menu: bool = sys.menu_visible() and not sys.options_visible() and sys.is_open() and game.menu_open
	await _mouse_click(at.call(sys.menu_button(0)))
	await _press("ui_cancel")
	_check(restored and sys.key_button("attack", 0).text == "J" and help_has.call("Move      WASD / ↑←↓→ (x2 = dash)        Jump  Space        Attack  J  (x3 = combo)")
		and to_menu and sys.menu_visible() and not sys.options_visible() and sys.is_open(),
		"OPTIONS: Reset to defaults puts every key and switch back (the key caps follow); Back and Esc return to the system menu, not to the game")

	# ---- 返回角色选择 / 退出游戏: 先确认; Cancel / Esc 留在菜单里
	await _mouse_click(at.call(sys.menu_button(1)))
	var ask_title: bool = (sys.confirm_visible() and not sys.menu_visible() and sys.confirm_title_text() == "Return to character select?"
		and sys.confirm_note_texts() == PackedStringArray(["Your progress is saved first."])
		and sys.confirm_yes().text == "Character Select" and sys.confirm_no().text == "Cancel" and centered.call(sys.confirm_rect()))
	await _mouse_click(at.call(sys.confirm_no()))
	var stayed: bool = not sys.confirm_visible() and sys.menu_visible() and sys.is_open() and left[0] == 0
	await _mouse_click(at.call(sys.menu_button(1)))
	await _press("ui_cancel")
	var esc_stays: bool = not sys.confirm_visible() and sys.menu_visible() and sys.is_open() and left[0] == 0
	await _mouse_click(at.call(sys.menu_button(2)))
	var ask_quit: bool = sys.confirm_visible() and sys.confirm_title_text() == "Quit the game?" and sys.confirm_note_texts() == PackedStringArray(["Your progress is saved first."]) and sys.confirm_yes().text == "Quit"
	await _mouse_click(at.call(sys.confirm_no()))
	_check(ask_title and stayed and esc_stays and ask_quit and not sys.confirm_visible() and quits[0] == 0, "LEAVE: Character Select and Quit Game ask first (the menu hides behind the smaller box); Cancel or Esc stays in the menu")
	# 确认了: 先存盘(改动的自动存已经落盘, 这儿是它自己写的那一次), 再走; 人物先恢复控制
	inv.add_gold(7)
	await _step(3)
	var writes: int = SaveDB.writes
	var gold_now: int = inv.gold
	await _mouse_click(at.call(sys.menu_button(1)))
	await _mouse_click(at.call(sys.confirm_yes()))
	var saved: bool = (left[0] == 1 and quits[0] == 0 and SaveDB.writes == writes + 1 and int(SaveDB.read()["player"]["inventory"]["gold"]) == gold_now
		and not sys.is_open() and not game.menu_open and not player.input_locked)
	await _press("ui_cancel")
	writes = SaveDB.writes
	await _mouse_click(at.call(sys.menu_button(2)))
	await _mouse_click(at.call(sys.confirm_yes()))
	_check(saved and quits[0] == 1 and left[0] == 1 and SaveDB.writes == writes + 1 and not sys.is_open() and not player.input_locked,
		"LEAVE: confirming saves first (the menu's own write, even though nothing was pending) and then leaves for the character select / quits; the player is unlocked either way")

	# ---- 大地图排在前面: 它开着的时候 Esc 关它, 不开菜单; 菜单开着开不了大地图; 切换地点的时候开不了
	_check(game.open_world_map() and game.world_map_open, "MENU: setup - the world map opens from town")
	await _press("ui_cancel")
	var map_first: bool = not game.world_map_open and not sys.is_open()
	await _press("ui_cancel")
	var refused: bool = sys.is_open() and not game.open_world_map() and not game.world_map_open and not game.open_system_menu()
	await _press("ui_cancel")
	var map_blocks: bool = game.open_world_map() and not game.open_system_menu() and not game.menu_open and game.world_map_open
	await _press("ui_cancel")
	_check(map_first and refused and map_blocks and game.can_open_system_menu() and not game.world_map_open,
		"MENU: Esc closes the world map first without opening the menu; the menu cannot open while it is already open or the world map is showing")
	# 人物锁着输入的时候开不了: 别的原因锁的(换房间), 和切换地点的黑屏期间(这一段用真的过渡)
	player.input_locked = true
	await _press("ui_cancel")
	var no_menu_locked: bool = not sys.is_open() and not game.menu_open and not game.open_system_menu()
	player.input_locked = false
	game.fade_time = 0.2
	game.enter_town()                   # 不等它做完: 趁黑屏还没退按 Esc
	await _step(3)
	var fading: bool = game.transitioning and player.input_locked
	await _press("ui_cancel")
	var no_menu_in_fade: bool = fading and not sys.is_open() and not game.menu_open and not game.open_system_menu()
	await _settle(main, 600)
	game.fade_time = 0.0
	_check(no_menu_locked and no_menu_in_fade and game.can_open_system_menu() and not game.transitioning and game.place is PlaceMap,
		"MENU: the menu cannot open while the player is locked - by a room change, or during a place change's fade (a real fade here)")

	# ---- 商店里"卖稀有及以上先确认"的开关
	var town := game.place as PlaceMap
	var south := town.place_at(Vector2i(0, 1))
	town.jump_to(south.cell)
	await _step(2)
	var merchant := _npc_of(south, "Merchant")
	player.global_position = merchant.global_position + Vector2(60.0, 40.0)
	await _step(2)
	var shop_ui: ShopUI = main.get_node("ShopUI")
	# 菜单开着的时候开不了商店(人物锁着)
	await _press("ui_cancel")
	var no_shop: bool = sys.is_open() and not game.open_shop("general_store") and not shop_ui.is_open()
	await _press("ui_cancel")
	await _press("pick_up")
	await _step(2)
	## 把卖的那一页第 i 行滚进可见范围, 再点它
	var sell_row := func(i: int) -> void:
		var list: Rect2 = shop_ui._scroll.get_global_rect()
		var notches := 0
		while notches < 12 and not list.encloses(shop_ui.row(i).get_global_rect()):
			notches += 1
			await _mouse_wheel(list.get_center(), shop_ui.row(i).get_global_rect().position.y > list.end.y)
		await _mouse_click(shop_ui.row(i).get_global_rect().get_center())
		await _step(1)
	var boots_price := ShopDB.sell_price(ItemDB.item("swift_boots"))
	await _mouse_click(shop_ui.tab_button(1).get_global_rect().get_center())
	await _step(1)
	var listed: Array = []
	for i in shop_ui.row_count():
		listed.append(shop_ui.row(i).def.id)
	var bi := listed.find("swift_boots")
	var boots: int = inv.count_of("swift_boots")
	var gold0: int = inv.gold
	await sell_row.call(bi)
	var asks: bool = (bi >= 0 and boots_price == 130 and shop_ui.confirm_open() and inv.count_of("swift_boots") == boots and inv.gold == gold0
		and shop_ui.hint_text() == "Click: sell the whole stack      rare or better asks first")
	await _mouse_click(shop_ui.confirm_cancel().get_global_rect().get_center())
	await _press("ui_cancel")          # 商店排在菜单前面: 这一下关的是商店
	await _press("ui_cancel")          # 再一下才开菜单
	await _mouse_click(at.call(sys.menu_button(0)))
	await _mouse_click(at.call(sys.tab_button(0)))
	await _mouse_click(at.call(sys.switch_button("confirm_sell")))
	var switched: bool = not Settings.option("confirm_sell") and sys.switch_button("confirm_sell").text == "OFF" and not shop_ui.is_open()
	await _press("ui_cancel")
	await _press("ui_cancel")
	await _press("pick_up")
	await _step(2)
	await _mouse_click(shop_ui.tab_button(1).get_global_rect().get_center())
	await _step(1)
	var short_hint: bool = shop_ui.hint_text() == "Click: sell the whole stack"
	await sell_row.call(bi)
	_check(no_shop and asks and switched and short_hint and not shop_ui.confirm_open() and inv.count_of("swift_boots") == 0 and inv.gold == gold0 + 130 and shop_ui.status_text() == "Sold  +130 G",
		"OPTIONS: the shop cannot open under the menu; it asks before selling rare gear while the switch is on; switched off in the menu (Esc closes the shop first - it is ahead in the line) it sells at once and the hint drops the note")
	await _press("ui_cancel")
	Settings.set_option("confirm_sell", true)

	# ---- 菜单开着的时候换了地点: 菜单还在, 人物照样锁着(流程收尾时解开的输入, 下一帧又锁上)
	await _press("ui_cancel")
	player.input_locked = false
	await _step(2)
	var relocked: bool = player.input_locked
	await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	await _settle(main)
	_check(relocked and sys.is_open() and game.menu_open and player.input_locked and game.place is Dungeon, "MENU: the menu survives a change of place, and the player stays locked for as long as it is open")
	await _drop(main)

	# ---- 地牢里: B / F1 也截住; 返回角色选择多说一句"这一趟不要了"
	# 按键先改好再进游戏: 界面建的时候读的键帽就是改过之后的(快捷栏 / 技能栏的格子、地牢里的说明面板)
	Settings.bind("reset", 0, KEY_T)
	Settings.bind("toggle_debug", 0, KEY_F3)
	Settings.bind("quick_1", 0, KEY_8)
	Settings.bind("skill_1", 0, KEY_Z)
	Settings.bind("toggle_world_map", 0, KEY_M)
	main = await _spawn_main()
	_pacify(main)
	game = _game(main)
	game.leaves = false
	player = game.player
	sys = main.get_node("SystemUI")
	left = [0]
	quits = [0]
	game.returning_to_title.connect(func() -> void: left[0] += 1)
	game.quitting.connect(func() -> void: quits[0] += 1)
	battle = main.get_node("Battle")
	debug0 = battle.debug_draw
	var lines := _help_texts(main.get_node("HUD"))
	var items_now = main.get_node("ItemUI")     # 没有类型(ItemUI / SkillUI 没有 class_name)
	var skills_now = main.get_node("SkillUI")
	var built_caps: bool = (lines.has("T  play again (new layout)        B  back to town        F3  debug draw      F2  language")
		and lines.has("Jump         Space        Attack     J        (air attack: J while jumping)")
		and lines.has("I  inventory      K  skills      P  character      X  pick up      Escape  menu") and lines.has("8 2 3 4 5 6  quick items      Z E F G H C  cast skills")
		and items_now.slot_view(Inventory.Ref.quick(0)).key_label == "8" and skills_now.bar_slot(0).key_label == "Z"
		and SkillDB.slot_key(0) == "Z" and _world_map(main)._hint.text == "M / Esc  close      click a region, then a dungeon, then a difficulty")
	Settings.reset_keys()
	_check(built_caps, "KEYS: with keys changed beforehand the game comes up showing them - the dungeon's help panel (R / B / F1, jump / attack, the windows, the bars), the quick bar, the skill bar, the world map's hint")
	await _press("ui_cancel")
	await _press("back_to_town")
	await _press("toggle_debug")
	var kept_in: bool = sys.is_open() and game.place is Dungeon and battle.debug_draw == debug0
	await _mouse_click(at.call(sys.menu_button(1)))
	var run_note: bool = sys.confirm_visible() and sys.confirm_note_texts() == PackedStringArray(["Your progress is saved first.", "The current dungeon run is left behind."])
	await _mouse_click(at.call(sys.confirm_no()))
	await _mouse_click(at.call(sys.menu_button(2)))
	var quit_note: bool = sys.confirm_visible() and sys.confirm_note_texts() == PackedStringArray(["Your progress is saved first."])
	_check(kept_in and run_note and quit_note, "LEAVE: in a dungeon B and F1 are swallowed too; leaving for the character select adds that the current run is left behind, quitting does not")
	await _drop(main)
	# 选人界面的提示也读改过的键
	Settings.bind("move_up", 0, KEY_T)
	var title := await _spawn_title()
	var title_caps: bool = title.hint_text() == "T / S  select      Enter  confirm      Escape  quit      F2  language"
	title.queue_free()
	await get_tree().process_frame
	Settings.reset_keys()
	_check(title_caps, "KEYS: the character select's hint line reads the rebound keys as well")
